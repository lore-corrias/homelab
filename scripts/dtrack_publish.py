#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["requests==2.32.5"]
# ///
"""Publish a node's CycloneDX SBOM and VEX to Dependency-Track as its running version."""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
from pathlib import Path

import requests

# Matches the length of a Nix store path hash (base32, 160 bits).
STORE_HASH_LENGTH = 32


class DependencyTrackError(Exception):
    pass


def log(message):
    print(message, file=sys.stderr, flush=True)


class Client:
    def __init__(self, url, api_key, request_timeout):
        self.base = url.rstrip("/") + "/api"
        self.session = requests.Session()
        self.session.headers["X-Api-Key"] = api_key
        self.request_timeout = request_timeout

    def request(self, method, path, *, allow_missing=False, **kwargs):
        response = self.session.request(
            method, self.base + path, timeout=self.request_timeout, **kwargs
        )
        if allow_missing and response.status_code == 404:
            return None
        if not response.ok:
            raise DependencyTrackError(
                f"{method} {path} returned {response.status_code}: {response.text[:500]}"
            )
        return response.json() if response.content else None

    def wait(self, token, description, deadline, poll_interval):
        """Poll an event token until Dependency-Track reports no pending work."""
        while True:
            state = self.request("GET", f"/v1/event/token/{token}")
            if state.get("status") == "FAILED":
                raise DependencyTrackError(f"{description} failed (token {token})")
            if not state.get("processing"):
                log(f"{description} finished (status {state.get('status')}).")
                return
            if time.monotonic() > deadline:
                raise DependencyTrackError(
                    f"Timed out waiting for {description} (token {token})"
                )
            time.sleep(poll_interval)


def system_version(sbom_path):
    """Return the store hash of the SBOM root's nix:output_path."""
    sbom = json.loads(sbom_path.read_text(encoding="utf-8"))
    outputs = {
        prop["value"]
        for prop in sbom.get("metadata", {}).get("component", {}).get("properties", [])
        if prop.get("name") == "nix:output_path"
    }
    if len(outputs) != 1:
        raise ValueError(f"{sbom_path} must have exactly one root nix:output_path")
    store_hash = Path(outputs.pop()).name.split("-", 1)[0]
    if len(store_hash) != STORE_HASH_LENGTH:
        raise ValueError(f"Unexpected store path hash {store_hash!r} in {sbom_path}")
    return store_hash


def ensure_parent(client, name):
    project = client.request(
        "GET", "/v1/project/lookup", params={"name": name}, allow_missing=True
    )
    if project is None:
        log(f"Creating parent collection project {name}.")
        project = client.request(
            "PUT",
            "/v1/project",
            json={
                "name": name,
                "classifier": "PLATFORM",
                "collectionLogic": "AGGREGATE_LATEST_VERSION_CHILDREN",
            },
        )
    return project["uuid"]


def tag_payload(names):
    return [{"name": name} for name in sorted(names)]


def project_tags(project):
    return {tag["name"] for tag in project.get("tags") or []}


def promote(client, name, project_uuid, running_tag):
    """Mark a version latest and running; retire every other active version."""
    project = client.request("GET", f"/v1/project/{project_uuid}")
    client.request(
        "PATCH",
        f"/v1/project/{project_uuid}",
        json={
            "isLatest": True,
            "active": True,
            "tags": tag_payload(project_tags(project) | {running_tag}),
        },
    )
    # Retire after promoting so the host always has an active version.
    versions = client.request(
        "GET",
        "/v1/project",
        params={"name": name, "excludeInactive": "true", "pageSize": "1000"},
    )
    for other in versions:
        if other["name"] != name or other["uuid"] == project_uuid:
            continue
        log(f"Retiring {name} version {other.get('version')}.")
        client.request(
            "PATCH",
            f"/v1/project/{other['uuid']}",
            json={
                "active": False,
                "tags": tag_payload(project_tags(other) - {running_tag}),
            },
        )


def publish(client, args):
    version = system_version(args.sbom)
    deadline = time.monotonic() + args.wait_timeout
    parent_uuid = ensure_parent(client, args.parent)

    latest = client.request(
        "GET", f"/v1/project/latest/{args.project}", allow_missing=True
    )
    if latest is not None and latest.get("version") == version:
        log(f"{args.project} {version} is already the latest version; skipping SBOM.")
        project_uuid = latest["uuid"]
    else:
        # Uploaded without the running tag: notification rules scoped to that
        # tag stay quiet while the fresh version's findings appear before VEX.
        with args.sbom.open("rb") as bom:
            upload = client.request(
                "POST",
                "/v1/bom",
                data={
                    "projectName": args.project,
                    "projectVersion": version,
                    "autoCreate": "true",
                    "parentUUID": parent_uuid,
                },
                files={"bom": (args.sbom.name, bom, "application/json")},
            )
        project_uuid = upload["projectUuid"]
        log(f"Uploaded SBOM for {args.project} {version} ({project_uuid}).")
        client.wait(upload["token"], "SBOM analysis", deadline, args.poll_interval)

    # Always re-applied: the feed or local triage may change without the system.
    with args.vex.open("rb") as vex:
        upload = client.request(
            "POST",
            "/v1/vex",
            data={"project": project_uuid},
            files={"vex": (args.vex.name, vex, "application/json")},
        )
    client.wait(upload["token"], "VEX import", deadline, args.poll_interval)

    promote(client, args.project, project_uuid, args.running_tag)
    log(f"{args.project} {version} is the running version.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", required=True, help="Dependency-Track base URL")
    parser.add_argument("--project", required=True, help="Project name (the node)")
    parser.add_argument("--sbom", type=Path, required=True, help="CycloneDX SBOM")
    parser.add_argument("--vex", type=Path, required=True, help="CycloneDX VEX")
    parser.add_argument(
        "--parent", default="nixos-fleet", help="Parent collection project name"
    )
    parser.add_argument(
        "--running-tag",
        default="running",
        help="Tag carried only by the running version of each host",
    )
    parser.add_argument(
        "--wait-timeout",
        type=float,
        default=1800,
        help="Seconds to wait for SBOM analysis and VEX import together",
    )
    parser.add_argument("--poll-interval", type=float, default=5)
    parser.add_argument("--request-timeout", type=float, default=120)
    args = parser.parse_args()

    api_key = os.environ.get("DTRACK_API_KEY")
    if not api_key:
        parser.exit(1, "error: DTRACK_API_KEY must be set\n")
    client = Client(args.url, api_key, args.request_timeout)
    try:
        publish(client, args)
    except (
        OSError,
        ValueError,
        DependencyTrackError,
        requests.RequestException,
    ) as error:
        parser.exit(1, f"error: {error}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
