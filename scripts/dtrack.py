#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["requests==2.32.5"]
# ///
"""Publish NixOS SBOMs and VEX to Dependency-Track and gate PRs on their changes.

publish  uploads a node's SBOM and VEX as its running version.
preview  uploads them as a pull request version, diffs its findings and policy
         violations against the running version, and exits with BLOCKED when
         the PR introduces findings or violations at or above the thresholds.
cleanup  deletes a pull request's versions.
"""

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
SEVERITIES = ("CRITICAL", "HIGH", "MEDIUM", "LOW", "INFO", "UNASSIGNED")
VIOLATION_STATES = ("FAIL", "WARN", "INFO")
# Findings with these analysis states are already triaged and never reported.
TRIAGED_STATES = {"NOT_AFFECTED", "FALSE_POSITIVE", "RESOLVED"}
# Exit status of preview when the PR introduces blocking findings or violations;
# any other nonzero status is an error talking to Dependency-Track.
BLOCKED = 3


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

    def paged(self, path, params, page_size=500):
        items = []
        page = 1
        while True:
            batch = self.request(
                "GET",
                path,
                params={
                    **params,
                    "pageNumber": str(page),
                    "pageSize": str(page_size),
                },
            )
            items.extend(batch)
            if len(batch) < page_size:
                return items
            page += 1

    def findings(self, project_uuid):
        return self.paged(
            f"/v1/finding/project/{project_uuid}", {"suppressed": "false"}
        )

    def violations(self, project_uuid):
        return self.paged(
            f"/v1/violation/project/{project_uuid}", {"suppressed": "false"}
        )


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


def upload_sbom(client, name, version, parent_uuid, sbom_path, deadline, args):
    with sbom_path.open("rb") as bom:
        upload = client.request(
            "POST",
            "/v1/bom",
            data={
                "projectName": name,
                "projectVersion": version,
                "autoCreate": "true",
                "parentUUID": parent_uuid,
            },
            files={"bom": (sbom_path.name, bom, "application/json")},
        )
    log(f"Uploaded SBOM for {name} {version} ({upload['projectUuid']}).")
    client.wait(upload["token"], "SBOM analysis", deadline, args.poll_interval)
    return upload["projectUuid"]


def import_vex(client, project_uuid, vex_path, deadline, args):
    with vex_path.open("rb") as vex:
        upload = client.request(
            "POST",
            "/v1/vex",
            data={"project": project_uuid},
            files={"vex": (vex_path.name, vex, "application/json")},
        )
    client.wait(upload["token"], "VEX import", deadline, args.poll_interval)


def promote(client, name, project_uuid, running_tag, pr_tag):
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
    # Retire after promoting so the host always has an active version. Pull
    # request versions are left to their own cleanup.
    versions = client.request(
        "GET",
        "/v1/project",
        params={"name": name, "excludeInactive": "true", "pageSize": "1000"},
    )
    for other in versions:
        if other["name"] != name or other["uuid"] == project_uuid:
            continue
        if pr_tag in project_tags(other):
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


def inventory(bom):
    """Component identities of a CycloneDX BOM, ignoring bom-refs and metadata."""
    return {
        # Empty and missing values both mean unknown on either side.
        (
            component.get("name"),
            component.get("version") or None,
            component.get("purl") or None,
        )
        for component in bom.get("components") or []
    }


def published_inventory(client, project_uuid):
    bom = client.request(
        "GET",
        f"/v1/bom/cyclonedx/project/{project_uuid}",
        params={"format": "json", "variant": "inventory"},
    )
    return inventory(bom)


def publish(client, args):
    version = system_version(args.sbom)
    deadline = time.monotonic() + args.wait_timeout
    parent_uuid = ensure_parent(client, args.parent)

    latest = client.request(
        "GET", f"/v1/project/latest/{args.project}", allow_missing=True
    )
    # The same system can yield a different SBOM when the generator changes, so
    # an unchanged version is only skipped when its inventory matches as well.
    if (
        latest is not None
        and latest.get("version") == version
        and published_inventory(client, latest["uuid"])
        == inventory(json.loads(args.sbom.read_text(encoding="utf-8")))
    ):
        log(f"{args.project} {version} already has this inventory; skipping SBOM.")
        project_uuid = latest["uuid"]
    else:
        # Uploaded without the running tag: notification rules scoped to that
        # tag stay quiet while the fresh version's findings appear before VEX.
        project_uuid = upload_sbom(
            client, args.project, version, parent_uuid, args.sbom, deadline, args
        )

    # Always re-applied: the feed or local triage may change without the system.
    import_vex(client, project_uuid, args.vex, deadline, args)

    promote(client, args.project, project_uuid, args.running_tag, args.pr_tag)
    log(f"{args.project} {version} is the running version.")


def pr_version(pr):
    return f"pr-{pr}"


def open_findings(findings):
    """Index untriaged findings by (source, vulnerability, package)."""
    indexed = {}
    for finding in findings:
        analysis = finding.get("analysis") or {}
        if analysis.get("isSuppressed") or analysis.get("state") in TRIAGED_STATES:
            continue
        vulnerability = finding["vulnerability"]
        component = finding["component"]
        package = "/".join(
            part for part in (component.get("group"), component["name"]) if part
        )
        key = (vulnerability["source"], vulnerability["vulnId"], package)
        severity = vulnerability.get("severity")
        entry = indexed.setdefault(
            key,
            {
                "source": vulnerability["source"],
                "id": vulnerability["vulnId"],
                "package": package,
                "severity": severity if severity in SEVERITIES else "UNASSIGNED",
                "versions": set(),
            },
        )
        if component.get("version"):
            entry["versions"].add(component["version"])
    return indexed


def entries(indexed, keys):
    rows = [
        {**indexed[key], "versions": sorted(indexed[key]["versions"])} for key in keys
    ]
    return sorted(
        rows,
        key=lambda row: (SEVERITIES.index(row["severity"]), row["id"], row["package"]),
    )


def open_violations(violations):
    """Index unsuppressed policy violations by (policy, condition, package)."""
    indexed = {}
    for violation in violations:
        if (violation.get("analysis") or {}).get("isSuppressed"):
            continue
        condition = violation["policyCondition"]
        policy = condition["policy"]
        component = violation["component"]
        package = "/".join(
            part for part in (component.get("group"), component["name"]) if part
        )
        state = policy.get("violationState")
        key = (policy["name"], condition["subject"], condition["value"], package)
        entry = indexed.setdefault(
            key,
            {
                "policy": policy["name"],
                "state": state if state in VIOLATION_STATES else "INFO",
                "condition": " ".join(
                    (condition["subject"], condition["operator"], condition["value"])
                ),
                "package": package,
                "versions": set(),
            },
        )
        if component.get("version"):
            entry["versions"].add(component["version"])
    return indexed


def at_least(rows, threshold):
    limit = SEVERITIES.index(threshold)
    above = [row for row in rows if SEVERITIES.index(row["severity"]) <= limit]
    below = [row for row in rows if SEVERITIES.index(row["severity"]) > limit]
    return above, below


def package_label(row):
    return " ".join([row["package"], *sorted(row["versions"])])


def preview(client, args):
    """Return False when the PR introduces findings or violations that block it."""
    version = pr_version(args.pr)
    deadline = time.monotonic() + args.wait_timeout
    parent_uuid = ensure_parent(client, args.parent)

    # Recreated on every push so analyses from an earlier VEX never linger.
    stale = client.request(
        "GET",
        "/v1/project/lookup",
        params={"name": args.project, "version": version},
        allow_missing=True,
    )
    if stale is not None:
        log(f"Deleting previous {args.project} {version}.")
        client.request("DELETE", f"/v1/project/{stale['uuid']}")

    project_uuid = upload_sbom(
        client, args.project, version, parent_uuid, args.sbom, deadline, args
    )
    client.request(
        "PATCH",
        f"/v1/project/{project_uuid}",
        json={"tags": tag_payload({args.pr_tag})},
    )
    import_vex(client, project_uuid, args.vex, deadline, args)

    proposed = open_findings(client.findings(project_uuid))
    proposed_violations = open_violations(client.violations(project_uuid))
    running = client.request(
        "GET", f"/v1/project/latest/{args.project}", allow_missing=True
    )
    if running is None:
        # Nothing to compare against: every open finding counts as introduced.
        log(f"{args.project} has no running version yet.")
        current, current_violations = {}, {}
    else:
        current = open_findings(client.findings(running["uuid"]))
        current_violations = open_violations(client.violations(running["uuid"]))

    introduced = entries(proposed, proposed.keys() - current.keys())
    blocking, _ = at_least(introduced, args.fail_on)
    limit = VIOLATION_STATES.index(args.fail_on_violation)
    new_violations = sorted(
        (
            proposed_violations[key]
            for key in proposed_violations.keys() - current_violations.keys()
            if VIOLATION_STATES.index(proposed_violations[key]["state"]) <= limit
        ),
        key=lambda row: (VIOLATION_STATES.index(row["state"]), row["policy"]),
    )

    url = args.url.rstrip("/")
    log(
        f"{args.project}: {len(introduced)} findings introduced, "
        f"{len(current.keys() - proposed.keys())} fixed, "
        f"{len(proposed.keys() & current.keys())} unchanged; "
        f"PR version {url}/projects/{project_uuid}"
    )
    for row in blocking:
        log(
            f"  {row['severity']} {row['id']} in {package_label(row)}: "
            f"{url}/vulnerabilities/{row['source']}/{row['id']}"
        )
    for row in new_violations:
        log(
            f"  {row['state']} policy {row['policy']!r} ({row['condition']}) "
            f"violated by {package_label(row)}"
        )
    if blocking or new_violations:
        log(
            f"{args.project} is blocked: {len(blocking)} findings at "
            f"{args.fail_on} or above, {len(new_violations)} policy violations at "
            f"{args.fail_on_violation} or above."
        )
        return False
    return True


def cleanup(client, args):
    version = pr_version(args.pr)
    parent = client.request(
        "GET", "/v1/project/lookup", params={"name": args.parent}, allow_missing=True
    )
    if parent is None:
        return
    children = client.request("GET", f"/v1/project/{parent['uuid']}/children")
    for child in children:
        if child.get("version") == version:
            log(f"Deleting {child['name']} {version}.")
            client.request("DELETE", f"/v1/project/{child['uuid']}")


def dependency_track_options(parser):
    parser.add_argument("--url", required=True, help="Dependency-Track base URL")
    parser.add_argument(
        "--parent", default="nixos-fleet", help="Parent collection project name"
    )
    parser.add_argument(
        "--pr-tag", default="pr", help="Tag carried by pull request versions"
    )
    parser.add_argument("--request-timeout", type=float, default=120)


def upload_options(parser):
    parser.add_argument("--project", required=True, help="Project name (the node)")
    parser.add_argument("--sbom", type=Path, required=True, help="CycloneDX SBOM")
    parser.add_argument("--vex", type=Path, required=True, help="CycloneDX VEX")
    parser.add_argument(
        "--wait-timeout",
        type=float,
        default=1800,
        help="Seconds to wait for SBOM analysis and VEX import together",
    )
    parser.add_argument("--poll-interval", type=float, default=5)


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    commands = parser.add_subparsers(dest="command", required=True)

    publish_parser = commands.add_parser("publish", help="Publish a running version")
    dependency_track_options(publish_parser)
    upload_options(publish_parser)
    publish_parser.add_argument(
        "--running-tag",
        default="running",
        help="Tag carried only by the running version of each host",
    )

    preview_parser = commands.add_parser("preview", help="Gate a pull request version")
    dependency_track_options(preview_parser)
    upload_options(preview_parser)
    preview_parser.add_argument("--pr", type=int, required=True)
    preview_parser.add_argument(
        "--fail-on",
        choices=SEVERITIES,
        default="CRITICAL",
        help="Lowest severity of an introduced finding that blocks the PR",
    )
    preview_parser.add_argument(
        "--fail-on-violation",
        choices=VIOLATION_STATES,
        default="INFO",
        help="Lowest state of an introduced policy violation that blocks the PR",
    )

    cleanup_parser = commands.add_parser("cleanup", help="Delete a PR's versions")
    dependency_track_options(cleanup_parser)
    cleanup_parser.add_argument("--pr", type=int, required=True)
    args = parser.parse_args()

    try:
        api_key = os.environ.get("DTRACK_API_KEY")
        if not api_key:
            raise ValueError("DTRACK_API_KEY must be set")
        client = Client(args.url, api_key, args.request_timeout)
        if args.command == "preview":
            if not preview(client, args):
                return BLOCKED
        else:
            {"publish": publish, "cleanup": cleanup}[args.command](client, args)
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
