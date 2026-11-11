#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["requests==2.32.5"]
# ///
"""Publish NixOS SBOMs and VEX to Dependency-Track and report PR vulnerability changes.

publish  uploads a node's SBOM and VEX as its running version.
preview  uploads them as a pull request version and diffs its findings against
         the running version.
comment  renders preview reports into a single, updated PR comment.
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
# Findings with these analysis states are already triaged and never reported.
TRIAGED_STATES = {"NOT_AFFECTED", "FALSE_POSITIVE", "RESOLVED"}
COMMENT_MARKER = "<!-- dtrack-sbom-diff -->"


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

    def findings(self, project_uuid, page_size=500):
        findings = []
        page = 1
        while True:
            batch = self.request(
                "GET",
                f"/v1/finding/project/{project_uuid}",
                params={
                    "suppressed": "false",
                    "pageNumber": str(page),
                    "pageSize": str(page_size),
                },
            )
            findings.extend(batch)
            if len(batch) < page_size:
                return findings
            page += 1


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


def preview(client, args):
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
    running = client.request(
        "GET", f"/v1/project/latest/{args.project}", allow_missing=True
    )
    report = {
        "node": args.project,
        "url": args.url.rstrip("/"),
        "pr_project": project_uuid,
        "running_project": None,
        "running_version": None,
    }
    if running is None:
        report["new_host"] = entries(proposed, proposed)
    else:
        current = open_findings(client.findings(running["uuid"]))
        report.update(
            running_project=running["uuid"],
            running_version=running.get("version"),
            introduced=entries(proposed, proposed.keys() - current.keys()),
            fixed=entries(current, current.keys() - proposed.keys()),
            unchanged=len(proposed.keys() & current.keys()),
        )
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    log(f"Wrote vulnerability diff for {args.project} to {args.output}.")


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


def markdown_cell(value):
    return str(value).replace("|", "\\|")


def finding_table(rows, url):
    lines = ["| Severity | Vulnerability | Package |", "| --- | --- | --- |"]
    for row in rows:
        link = f"[{row['id']}]({url}/vulnerabilities/{row['source']}/{row['id']})"
        package = " ".join([row["package"], *row["versions"]])
        lines.append(f"| {row['severity']} | {link} | {markdown_cell(package)} |")
    return "\n".join(lines)


def collapsed(summary, rows, url):
    if not rows:
        return []
    return [
        f"<details><summary>{summary}</summary>",
        "",
        finding_table(rows, url),
        "",
        "</details>",
    ]


def at_least(rows, threshold):
    limit = SEVERITIES.index(threshold)
    above = [row for row in rows if SEVERITIES.index(row["severity"]) <= limit]
    below = [row for row in rows if SEVERITIES.index(row["severity"]) > limit]
    return above, below


def render_node(report, threshold):
    url = report["url"]
    pr_link = f"[PR version]({url}/projects/{report['pr_project']})"
    lines = [f"### {report['node']}", ""]
    if report["running_project"] is None:
        above, below = at_least(report["new_host"], threshold)
        lines += [
            (
                f"No running version yet: {len(report['new_host'])} open findings, "
                f"{len(above)} {threshold} or above. {pr_link}"
            ),
        ]
        return lines

    running_link = f"[running]({url}/projects/{report['running_project']})"
    introduced, fixed = report["introduced"], report["fixed"]
    if not introduced and not fixed:
        lines.append(
            f"No vulnerability changes ({report['unchanged']} unchanged). "
            f"{pr_link} · {running_link}"
        )
        return lines
    above, below = at_least(introduced, threshold)
    lines += [
        (
            f"**{len(introduced)} introduced** ({len(above)} {threshold} or above) · "
            f"**{len(fixed)} fixed** · {report['unchanged']} unchanged · "
            f"{pr_link} · {running_link}"
        ),
        "",
    ]
    if above:
        lines += [finding_table(above, url), ""]
    lines += collapsed(f"{len(below)} introduced below {threshold}", below, url)
    lines += collapsed(f"{len(fixed)} fixed", fixed, url)
    return lines


def render_comment(reports, threshold):
    lines = [COMMENT_MARKER, "## Dependency-Track vulnerability changes", ""]
    if not reports:
        lines.append("This PR no longer changes any locally built NixOS system.")
        return "\n".join(lines) + "\n"
    lines += [
        (
            "Open findings of each changed host compared with its running version. "
            "Findings triaged as not affected, false positive or resolved are left out."
        ),
        "",
    ]
    for report in sorted(reports, key=lambda report: report["node"]):
        lines += render_node(report, threshold) + [""]
    return "\n".join(lines).rstrip() + "\n"


def comment(args):
    token = os.environ.get("FORGEJO_TOKEN")
    if not token:
        raise ValueError("FORGEJO_TOKEN must be set")
    reports = (
        [
            json.loads(path.read_text(encoding="utf-8"))
            for path in sorted(args.reports.glob("*.json"))
        ]
        if args.reports.is_dir()
        else []
    )

    session = requests.Session()
    session.headers["Authorization"] = f"token {token}"
    api = f"{args.forgejo_url.rstrip('/')}/api/v1/repos/{args.repository}"

    def call(method, path, **kwargs):
        response = session.request(
            method, api + path, timeout=args.request_timeout, **kwargs
        )
        if not response.ok:
            raise DependencyTrackError(
                f"Forgejo {method} {path} returned {response.status_code}: "
                f"{response.text[:500]}"
            )
        return response.json() if response.content else None

    existing = None
    page = 1
    while existing is None:
        batch = call(
            "GET",
            f"/issues/{args.pr}/comments",
            params={"page": page, "limit": 50},
        )
        existing = next(
            (item for item in batch if COMMENT_MARKER in (item.get("body") or "")),
            None,
        )
        if len(batch) < 50:
            break
        page += 1

    if not reports and existing is None:
        log("No changed systems and no earlier comment; nothing to post.")
        return
    body = render_comment(reports, args.threshold)
    if existing is None:
        call("POST", f"/issues/{args.pr}/comments", json={"body": body})
        log("Posted vulnerability comment.")
    elif existing.get("body") != body:
        call("PATCH", f"/issues/comments/{existing['id']}", json={"body": body})
        log("Updated vulnerability comment.")
    else:
        log("Vulnerability comment is already up to date.")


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

    preview_parser = commands.add_parser("preview", help="Diff a pull request version")
    dependency_track_options(preview_parser)
    upload_options(preview_parser)
    preview_parser.add_argument("--pr", type=int, required=True)
    preview_parser.add_argument(
        "--output", type=Path, required=True, help="JSON report to write"
    )

    cleanup_parser = commands.add_parser("cleanup", help="Delete a PR's versions")
    dependency_track_options(cleanup_parser)
    cleanup_parser.add_argument("--pr", type=int, required=True)

    comment_parser = commands.add_parser("comment", help="Upsert the PR comment")
    comment_parser.add_argument(
        "--reports", type=Path, required=True, help="Directory of preview reports"
    )
    comment_parser.add_argument("--forgejo-url", required=True)
    comment_parser.add_argument(
        "--repository", required=True, help="Repository as owner/name"
    )
    comment_parser.add_argument("--pr", type=int, required=True)
    comment_parser.add_argument(
        "--threshold",
        choices=SEVERITIES,
        default="HIGH",
        help="Lowest severity listed outside the collapsed sections",
    )
    comment_parser.add_argument("--request-timeout", type=float, default=120)
    args = parser.parse_args()

    try:
        if args.command == "comment":
            comment(args)
            return 0
        api_key = os.environ.get("DTRACK_API_KEY")
        if not api_key:
            raise ValueError("DTRACK_API_KEY must be set")
        client = Client(args.url, api_key, args.request_timeout)
        {"publish": publish, "preview": preview, "cleanup": cleanup}[args.command](
            client, args
        )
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
