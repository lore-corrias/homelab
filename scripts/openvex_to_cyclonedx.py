#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["packageurl-python==0.17.5"]
# ///
"""Convert nixos-vex component assessments into Dependency-Track CycloneDX VEX."""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
import uuid
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path

from packageurl import PackageURL

STATES = {
    "fixed": "resolved",
    "not_affected": "not_affected",
    "affected": "exploitable",
    "under_investigation": "in_triage",
}
JUSTIFICATIONS = {
    "vulnerable_code_not_present": "code_not_present",
    "vulnerable_code_not_in_execute_path": "code_not_reachable",
}
SOURCES = (
    "NVD",
    "GITHUB",
    "OSSINDEX",
    "VULNDB",
    "INTERNAL",
    "OSV",
    "SNYK",
    "CX",
    "JVN",
)


def require_string(value, description):
    if not isinstance(value, str) or not value.strip():
        raise ValueError(f"{description} must be a nonempty string")
    return value


def parse_purl(value):
    require_string(value, "PURL")
    try:
        return PackageURL.from_string(value)
    except ValueError as error:
        raise ValueError(f"Invalid PURL {value!r}: {error}") from error


def coordinates(purl):
    return purl.type, purl.namespace, purl.name, purl.version


def matches_selector(selector, candidate):
    """An omitted version/qualifier/subpath imposes no restriction."""
    if candidate is None:
        return False
    if coordinates(selector)[:3] != coordinates(candidate)[:3]:
        return False
    if selector.version is not None and selector.version != candidate.version:
        return False
    if selector.subpath is not None and selector.subpath != candidate.subpath:
        return False
    return all(
        candidate.qualifiers.get(key) == value
        for key, value in selector.qualifiers.items()
    )


def inventory_components(sbom):
    if sbom.get("bomFormat") != "CycloneDX":
        raise ValueError("The SBOM must be a CycloneDX JSON document")
    inventory = {}

    def visit(components):
        if not isinstance(components, list):
            raise ValueError("SBOM components must be an array")
        for component in components:
            if not isinstance(component, dict):
                raise ValueError("Every SBOM component must be an object")
            reference = component.get("bom-ref", f"urn:uuid:{uuid.uuid4()}")
            require_string(reference, "Component bom-ref")
            if reference in inventory:
                raise ValueError(f"Duplicate SBOM bom-ref: {reference}")
            identity = {
                key: component[key]
                for key in ("type", "group", "name", "version", "purl")
                if key in component
            }
            require_string(identity.get("type"), "Component type")
            require_string(identity.get("name"), "Component name")
            purl = parse_purl(identity["purl"]) if "purl" in identity else None
            if purl is not None:
                identity["purl"] = purl.to_string()
            identity["bom-ref"] = reference
            inventory[reference] = {"identity": identity, "purl": purl}
            visit(component.get("components", []))

    visit(sbom.get("components"))
    return inventory


def same_dependency_track_identity(left, right):
    """D-T can match coordinates without qualifiers, or group/name/version."""
    if (
        left["purl"] is not None
        and right["purl"] is not None
        and coordinates(left["purl"]) == coordinates(right["purl"])
    ):
        return True
    return all(
        (left["identity"].get(key) or None) == (right["identity"].get(key) or None)
        for key in ("group", "name", "version")
    )


def system_output(sbom):
    outputs = {
        prop["value"]
        for prop in sbom.get("metadata", {}).get("component", {}).get("properties", [])
        if prop.get("name") == "nix:output_path"
    }
    if len(outputs) > 1:
        raise ValueError("The SBOM root has conflicting nix:output_path properties")
    return next(iter(outputs), None)


def convert(openvex, sbom, *, source, feed_revision=None, expected_system_output=None):
    """Return a CycloneDX 1.6 VEX document and a conversion report.

    This translates assessments; it does not validate their applicability to a
    Nixpkgs release or establish which node was used to evaluate OpenVEX.
    """
    if source not in SOURCES:
        raise ValueError(f"Unsupported Dependency-Track vulnerability source: {source}")
    statements = openvex.get("statements")
    if not isinstance(statements, list):
        raise ValueError("The OpenVEX document must contain a statements array")
    inventory = inventory_components(sbom)
    output = system_output(sbom)
    if expected_system_output is not None and output != expected_system_output:
        raise ValueError(
            f"SBOM system output {output!r} does not match {expected_system_output!r}"
        )

    provenance = {key: value for key, value in openvex.items() if key != "statements"}
    if feed_revision is not None:
        provenance["feed_revision"] = feed_revision
    if output is not None:
        provenance["sbom_system_output"] = output

    assessments = {}
    unmatched = []
    matched_statements = 0
    unmapped_justifications = set()
    for index, statement in enumerate(statements):
        if not isinstance(statement, dict):
            raise ValueError(f"OpenVEX statement {index} must be an object")
        status = statement.get("status")
        if not isinstance(status, str) or status not in STATES:
            raise ValueError(f"Unknown OpenVEX status in statement {index}: {status!r}")
        vulnerability = statement.get("vulnerability")
        if not isinstance(vulnerability, dict):
            raise ValueError(f"Statement {index} must identify a vulnerability")
        vulnerability_id = require_string(
            vulnerability.get("name"), "Vulnerability name"
        )
        products = statement.get("products")
        if not isinstance(products, list) or not products:
            raise ValueError(
                f"Statement {index} must contain a nonempty products array"
            )
        references = set()
        for product in products:
            if not isinstance(product, dict):
                raise ValueError(f"Statement {index} product must be an object")
            if product.get("subcomponents"):
                raise ValueError(
                    "Nested OpenVEX products are unsupported; use component PURLs"
                )
            selector = parse_purl(product.get("@id"))
            selected = {
                reference
                for reference, component in inventory.items()
                if matches_selector(selector, component["purl"])
            }
            references.update(selected)
            if not selected:
                unmatched.append(
                    {
                        "statement": statement.get("@id", f"statement[{index}]"),
                        "vulnerability": vulnerability_id,
                        "product": product["@id"],
                    }
                )
        if not references:
            continue
        matched_statements += 1
        justification = statement.get("justification")
        if justification is not None:
            require_string(justification, "OpenVEX justification")
        mapped_justification = (
            JUSTIFICATIONS.get(justification) if status == "not_affected" else None
        )
        if justification and justification not in JUSTIFICATIONS:
            unmapped_justifications.add(justification)
        for reference in sorted(references):
            key = vulnerability_id, reference
            assessment = assessments.get(key)
            if assessment is None:
                assessments[key] = {
                    "state": STATES[status],
                    "justification": mapped_justification,
                    "statements": [statement],
                }
            else:
                if assessment["state"] != STATES[status]:
                    raise ValueError(
                        f"Conflicting assessments for {vulnerability_id} and {reference}"
                    )
                if assessment["justification"] != mapped_justification:
                    assessment["justification"] = None
                if statement not in assessment["statements"]:
                    assessment["statements"].append(statement)

    # Reject scopes that D-T would broaden beyond the components assessed here.
    # A distinct bom-ref or Nix-output qualifier does not prevent its fallback
    # identity matching from reaching another variant of the same package.
    for (vulnerability_id, reference), assessment in assessments.items():
        for other_reference, component in inventory.items():
            if not same_dependency_track_identity(inventory[reference], component):
                continue
            other = assessments.get((vulnerability_id, other_reference))
            if other is None or other["state"] != assessment["state"]:
                raise ValueError(
                    f"Dependency-Track would broaden {vulnerability_id} on {reference} "
                    f"to {other_reference}, which has no equivalent assessment"
                )

    groups = {}
    for (vulnerability_id, reference), assessment in sorted(assessments.items()):
        analysis = {
            "state": assessment["state"],
            "detail": json.dumps(
                {"openvex": provenance, "statements": assessment["statements"]},
                ensure_ascii=False,
                sort_keys=True,
                indent=2,
            ),
        }
        if assessment["justification"] is not None:
            analysis["justification"] = assessment["justification"]
        key = vulnerability_id, json.dumps(analysis, sort_keys=True)
        if key not in groups:
            groups[key] = {
                "id": vulnerability_id,
                "source": {"name": source},
                "analysis": analysis,
                "affects": [],
            }
        groups[key]["affects"].append({"ref": reference})

    selected_references = {reference for _, reference in assessments}
    properties = [
        {"name": "openvex:metadata", "value": json.dumps(provenance, sort_keys=True)}
    ]
    if output is not None:
        properties.append({"name": "nix:output_path", "value": output})
    document = {
        "$schema": "http://cyclonedx.org/schema/bom-1.6.schema.json",
        "bomFormat": "CycloneDX",
        "specVersion": "1.6",
        "serialNumber": f"urn:uuid:{uuid.uuid4()}",
        "version": 1,
        "metadata": {
            "timestamp": datetime.now(timezone.utc).isoformat().replace("+00:00", "Z"),
            "properties": properties,
        },
        "components": [
            inventory[ref]["identity"] for ref in sorted(selected_references)
        ],
        "vulnerabilities": list(groups.values()),
    }
    report = {
        "source": source,
        "system_output": output,
        "statements": len(statements),
        "matched_statements": matched_statements,
        "components": len(selected_references),
        "vulnerability_entries": len(groups),
        "component_vulnerability_pairs": len(assessments),
        "states": dict(Counter(item["state"] for item in assessments.values())),
        "unmatched_products": unmatched,
        "unmapped_justifications": sorted(unmapped_justifications),
    }
    return document, report


def load_document(path):
    raw = path.read_bytes()
    document = json.loads(raw)
    if not isinstance(document, dict):
        raise ValueError(f"{path} must contain a JSON object")
    return document, hashlib.sha256(raw).hexdigest()


def write_document(path, document):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(document, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--openvex", type=Path, required=True, help="Generated node OpenVEX JSON"
    )
    parser.add_argument(
        "--sbom", type=Path, required=True, help="Matching node CycloneDX SBOM"
    )
    parser.add_argument(
        "--output", type=Path, required=True, help="CycloneDX 1.6 VEX output"
    )
    parser.add_argument(
        "--source", choices=SOURCES, required=True, help="D-T finding source"
    )
    parser.add_argument(
        "--report", type=Path, help="Write conversion counts and unmatched selectors"
    )
    parser.add_argument(
        "--feed-revision", help="Pinned nixos-vex Git revision for provenance"
    )
    parser.add_argument(
        "--expected-system-output", help="Require this SBOM root nix:output_path"
    )
    args = parser.parse_args()
    try:
        inputs = {args.openvex.resolve(), args.sbom.resolve()}
        outputs = [args.output.resolve()] + (
            [args.report.resolve()] if args.report else []
        )
        if inputs.intersection(outputs) or len(outputs) != len(set(outputs)):
            raise ValueError(
                "Output and report paths must be distinct from each other and the inputs"
            )
        openvex, openvex_hash = load_document(args.openvex)
        sbom, sbom_hash = load_document(args.sbom)
        document, report = convert(
            openvex,
            sbom,
            source=args.source,
            feed_revision=args.feed_revision,
            expected_system_output=args.expected_system_output,
        )
        hashes = {"openvex:sha256": openvex_hash, "sbom:sha256": sbom_hash}
        document["metadata"]["properties"].extend(
            {"name": name, "value": value} for name, value in hashes.items()
        )
        report["input_sha256"] = hashes
        write_document(args.output, document)
        if args.report:
            write_document(args.report, report)
    except (OSError, ValueError) as error:
        parser.exit(1, f"error: {error}\n")
    print(
        f"Converted {report['matched_statements']}/{report['statements']} statements into "
        f"{report['component_vulnerability_pairs']} component/vulnerability pairs "
        f"({report['components']} components). "
        f"Unmatched product selectors: {len(report['unmatched_products'])}.",
        file=sys.stderr,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
