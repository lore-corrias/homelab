#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["requests==2.32.5"]
# ///
"""Publish a NixOS node's SBOM and VEX to Dependency-Track as its running version.

Uploads the SBOM and VEX, marks the new version as the latest and running one,
retires the node's other versions, and exits with BLOCKED when the running
version has untriaged findings at or above --fail-on.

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

SEVERITIES = ("CRITICAL", "HIGH", "MEDIUM", "LOW", "INFO", "UNASSIGNED")
# Findings with these analysis states are already triaged and never reported.
TRIAGED_STATES = {"NOT_AFFECTED", "FALSE_POSITIVE", "RESOLVED"}
# Tag carried only by the version that is deployed.
RUNNING_TAG = "running"
# Exit status when the published version has blocking findings; any other
# nonzero status is an error talking to Dependency-Track.
BLOCKED = 3

REQUEST_TIMEOUT = 120
# Shared by the SBOM analysis and the VEX import of one upload.
WAIT_TIMEOUT = 1800
POLL_INTERVAL = 5
PAGE_SIZE = 500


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

    def findings(self, project_uuid):
        """Every unsuppressed finding of a project, across all pages."""
        items, page = [], 1
        while True:
            batch = self.request(
                "GET",
                f"/v1/finding/project/{project_uuid}",
                params={
                    "suppressed": "false",
                    "pageNumber": page,
                    "pageSize": PAGE_SIZE,
                },
            )
            items.extend(batch)
            if len(batch) < PAGE_SIZE:
                return items
            page += 1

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


def blocking_findings(findings, fail_on):
    """Untriaged findings at or above fail_on, most severe first."""
    limit = SEVERITIES.index(fail_on)
    rows = set()
    for finding in findings:
        analysis = finding.get("analysis") or {}
        if analysis.get("isSuppressed") or analysis.get("state") in TRIAGED_STATES:
            continue
        vulnerability = finding["vulnerability"]
        severity = vulnerability.get("severity")
        severity = severity if severity in SEVERITIES else "UNASSIGNED"
        if SEVERITIES.index(severity) > limit:
            continue
        component = finding["component"]
        package = "/".join(p for p in (component.get("group"), component["name"]) if p)
        rows.add((SEVERITIES.index(severity), severity, vulnerability["source"],
                  vulnerability["vulnId"], package))
    return sorted(rows)


def publish(client, args):
    """Return False when the published version has blocking findings."""
    version = system_version(args.sbom)
    project_uuid = upload(client, args, version)
    promote(client, args.project, project_uuid)

    url = args.url.rstrip("/")
    log(f"{args.project} {version} is the running version: {url}/projects/{project_uuid}")

    blocking = blocking_findings(client.findings(project_uuid), args.fail_on)
    for _, severity, source, vuln_id, package in blocking:
        log(f"  {severity} {vuln_id} in {package}: {url}/vulnerabilities/{source}/{vuln_id}")
    if blocking:
        log(f"{args.project} has {len(blocking)} untriaged findings at {args.fail_on} or above.")
        return False
    return True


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
    parser.add_argument(
        "--fail-on",
        choices=SEVERITIES,
        default="CRITICAL",
        help="Lowest severity of an untriaged finding that fails the run",
    )
    args = parser.parse_args()

    api_key = os.environ.get("DTRACK_API_KEY")
    if not api_key:
        parser.exit(1, "error: DTRACK_API_KEY must be set\n")

    try:
        if not publish(Client(args.url, api_key), args):
            return BLOCKED
    except (OSError, ValueError, KeyError, RuntimeError, requests.RequestException) as error:
        parser.exit(1, f"error: {error}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
