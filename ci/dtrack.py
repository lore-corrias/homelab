#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["requests==2.32.5"]
# ///
"""Publish a NixOS node's SBOM and VEX to Dependency-Track as its running version.

Uploads the SBOM and VEX, marks the new version as the latest and running one,
and retires the node's other versions. Findings are not checked here: new
vulnerabilities are reported by Dependency-Track's own notification rules.

The parent project (--parent) must already exist in Dependency-Track.
DTRACK_API_KEY must be set in the environment.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
from pathlib import Path

import requests

# Tag carried only by the version that is deployed, so notification rules can
# be limited to running systems.
RUNNING_TAG = "running"

REQUEST_TIMEOUT = 120
# Shared by the SBOM analysis and the VEX import of one upload.
WAIT_TIMEOUT = 1800
POLL_INTERVAL = 5


def log(message):
    print(message, file=sys.stderr, flush=True)


class Client:
    """Thin wrapper over the Dependency-Track REST API."""

    def __init__(self, url, api_key):
        self.base = url.rstrip("/") + "/api"
        self.session = requests.Session()
        self.session.headers["X-Api-Key"] = api_key

    def request(self, method, path, **kwargs):
        response = self.session.request(
            method, self.base + path, timeout=REQUEST_TIMEOUT, **kwargs
        )
        if not response.ok:
            raise RuntimeError(
                f"{method} {path} returned {response.status_code}: {response.text[:500]}"
            )
        return response.json() if response.content else None

    def wait(self, token, description, deadline):
        """Poll an event token until Dependency-Track has finished processing."""
        while True:
            state = self.request("GET", f"/v1/event/token/{token}")
            if state.get("status") == "FAILED":
                raise RuntimeError(f"{description} failed (token {token})")
            if not state.get("processing"):
                log(f"{description} finished.")
                return
            if time.monotonic() > deadline:
                raise RuntimeError(f"Timed out waiting for {description}")
            time.sleep(POLL_INTERVAL)

    def set_tags(self, project_uuid, tags, **fields):
        self.request(
            "PATCH",
            f"/v1/project/{project_uuid}",
            json={"tags": [{"name": tag} for tag in sorted(tags)], **fields},
        )


def tags_of(project):
    return {tag["name"] for tag in project.get("tags") or []}


def system_version(sbom_path):
    """The Nix store hash of the system the SBOM describes, used as the version."""
    sbom = json.loads(sbom_path.read_text(encoding="utf-8"))
    properties = sbom["metadata"]["component"].get("properties", [])
    outputs = [p["value"] for p in properties if p.get("name") == "nix:output_path"]
    if len(outputs) != 1:
        raise ValueError(f"{sbom_path} must have exactly one root nix:output_path")
    # /nix/store/<hash>-<name> -> <hash>
    return Path(outputs[0]).name.split("-", 1)[0]


def upload(client, args, version):
    """Upload the SBOM and then the VEX; return the version's project UUID."""
    deadline = time.monotonic() + WAIT_TIMEOUT
    with args.sbom.open("rb") as bom:
        result = client.request(
            "POST",
            "/v1/bom",
            data={
                "projectName": args.project,
                "projectVersion": version,
                "autoCreate": "true",
                "parentName": args.parent,
            },
            files={"bom": (args.sbom.name, bom, "application/json")},
        )
    project_uuid = result["projectUuid"]
    log(f"Uploaded SBOM for {args.project} {version}.")
    client.wait(result["token"], "SBOM analysis", deadline)

    with args.vex.open("rb") as vex:
        result = client.request(
            "POST",
            "/v1/vex",
            data={"project": project_uuid},
            files={"vex": (args.vex.name, vex, "application/json")},
        )
    client.wait(result["token"], "VEX import", deadline)
    return project_uuid


def promote(client, project_name, project_uuid):
    """Mark a version latest and running; retire the node's other versions."""
    project = client.request("GET", f"/v1/project/{project_uuid}")
    client.set_tags(
        project_uuid, tags_of(project) | {RUNNING_TAG}, isLatest=True, active=True
    )

    # Retire after promoting, so the node always has an active version.
    versions = client.request(
        "GET",
        "/v1/project",
        params={"name": project_name, "excludeInactive": "true", "pageSize": 1000},
    )
    for other in versions:
        if other["name"] != project_name or other["uuid"] == project_uuid:
            continue
        log(f"Retiring {project_name} {other.get('version')}.")
        client.set_tags(other["uuid"], tags_of(other) - {RUNNING_TAG}, active=False)


def publish(client, args):
    version = system_version(args.sbom)
    project_uuid = upload(client, args, version)
    promote(client, args.project, project_uuid)

    url = args.url.rstrip("/")
    log(f"{args.project} {version} is the running version: {url}/projects/{project_uuid}")


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("--url", required=True, help="Dependency-Track base URL")
    parser.add_argument(
        "--parent", default="nixos-fleet", help="Parent collection project name"
    )
    parser.add_argument("--project", required=True, help="Project name (the node)")
    parser.add_argument("--sbom", type=Path, required=True, help="CycloneDX SBOM")
    parser.add_argument("--vex", type=Path, required=True, help="CycloneDX VEX")
    args = parser.parse_args()

    api_key = os.environ.get("DTRACK_API_KEY")
    if not api_key:
        parser.exit(1, "error: DTRACK_API_KEY must be set\n")

    try:
        publish(Client(args.url, api_key), args)
    except (OSError, ValueError, KeyError, RuntimeError, requests.RequestException) as error:
        parser.exit(1, f"error: {error}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
