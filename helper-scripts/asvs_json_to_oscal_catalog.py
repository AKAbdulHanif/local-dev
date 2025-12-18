#!/usr/bin/env python3
"""
Convert OWASP ASVS 5.0 JSON into an OSCAL Catalog (JSON).

Usage:
    python asvs_json_to_oscal_catalog.py \
        --input OWASP_Application_Security_Verification_Standard_5.0.0_en.json \
        --output asvs-5.0.0-oscal-catalog.json
"""

import argparse
import datetime as dt
import json
import sys
import uuid
from collections import defaultdict
from typing import Any, Dict, List, Iterable, Tuple


# ---- Helpers -----------------------------------------------------------------


def rfc3339_now() -> str:
    # naive → UTC with 'Z' suffix, good enough for catalog metadata
    return dt.datetime.utcnow().replace(microsecond=0).isoformat() + "Z"


def bool_from_value(v: Any) -> bool:
    """Convert ASVS level flags etc. into real booleans."""
    if isinstance(v, bool):
        return v
    if v is None:
        return False
    if isinstance(v, (int, float)):
        return v != 0
    if isinstance(v, str):
        return v.strip().lower() in {"x", "yes", "true", "y", "1"}
    return False


# ---- ASVS Normalization ------------------------------------------------------


def iter_flat_records_from_hierarchical(asvs_root: Dict[str, Any]) -> Iterable[Dict[str, Any]]:
    """
    If the JSON is hierarchical (chapters -> sections -> requirements),
    flatten it into dicts that all look the same.

    You MUST adapt the key names here to whatever the actual structure is
    in OWASP_Application_Security_Verification_Standard_5.0.0_en.json.
    """
    chapters = asvs_root.get("chapters") or asvs_root.get("data") or []
    for ch in chapters:
        ch_id = ch.get("chapter_id") or ch.get("id") or ch.get("code")
        ch_title = ch.get("chapter_name") or ch.get("title") or ch.get("name")

        sections = ch.get("sections") or []
        for sec in sections:
            sec_id = sec.get("section_id") or sec.get("id") or sec.get("code")
            sec_title = sec.get("section_name") or sec.get("title") or sec.get("name")

            requirements = sec.get("requirements") or sec.get("controls") or []
            for req in requirements:
                rec = dict(req)  # shallow copy of requirement data
                rec["_chapter_id"] = ch_id
                rec["_chapter_title"] = ch_title
                rec["_section_id"] = sec_id
                rec["_section_title"] = sec_title
                yield rec


def normalize_asvs_records(raw: Any) -> List[Dict[str, Any]]:
    """
    Normalize whatever ASVS JSON you have into records with a common schema:

    {
      "chapter_id": str,
      "chapter_title": str,
      "section_id": str,
      "section_title": str,
      "req_id": str,
      "req_title": str,
      "req_text": str,
      "levels": {"L1": bool, "L2": bool, "L3": bool},
      "extra": { ... any other fields ... }
    }

    You will likely need to tweak field names in this function once you inspect
    the JSON file locally.
    """

    # 1) Decide if the root is a flat list or hierarchical object
    if isinstance(raw, list):
        raw_records = raw
    elif isinstance(raw, dict):
        # if it looks like a hierarchical docs_en JSON
        if "chapters" in raw or "sections" in raw:
            raw_records = list(iter_flat_records_from_hierarchical(raw))
        # else it might be a flat list under some key
        elif "rows" in raw:
            raw_records = raw["rows"]
        elif "records" in raw:
            raw_records = raw["records"]
        else:
            # Fallback: assume values are rows
            candidate = next(iter(raw.values()))
            if isinstance(candidate, list):
                raw_records = candidate
            else:
                raise RuntimeError(
                    "Could not infer ASVS JSON structure. "
                    "Please adjust normalize_asvs_records()."
                )
    else:
        raise TypeError("Unexpected JSON root type: {}".format(type(raw)))

    normalized: List[Dict[str, Any]] = []

    for r in raw_records:
        # ---- Map / guess key names here ----
        # Example guesses based on ASVS CSV/JSON conventions:
        ch_id = r.get("_chapter_id") or r.get("chapter_id") or r.get("chapter")
        ch_title = r.get("_chapter_title") or r.get("chapter_name") or r.get("chapter_title")

        sec_id = r.get("_section_id") or r.get("section_id") or r.get("section")
        sec_title = r.get("_section_title") or r.get("section_name") or r.get("section_title")

        req_id = (
            r.get("requirement_id")
            or r.get("id")
            or r.get("requirement")
            or r.get("shortcode")
        )
        req_title = r.get("requirement_title") or r.get("title") or r.get("summary")

        # Long-form requirement text
        req_text = (
            r.get("text")
            or r.get("description")
            or r.get("requirement_text")
            or req_title
        )

        # Levels (L1 / L2 / L3) – adjust key names if needed
        level_keys = {
            "L1": r.get("L1") or r.get("l1") or r.get("level1"),
            "L2": r.get("L2") or r.get("l2") or r.get("level2"),
            "L3": r.get("L3") or r.get("l3") or r.get("level3"),
        }
        levels = {k: bool_from_value(v) for k, v in level_keys.items()}

        # Any additional metadata you might want to carry over as props later
        extra = {}
        for k, v in r.items():
            if k in {
                "chapter_id", "chapter_name", "chapter_title",
                "section_id", "section_name", "section_title",
                "requirement_id", "requirement_title",
                "id", "title", "summary", "text", "description",
                "L1", "l1", "L2", "l2", "L3", "l3",
                "level1", "level2", "level3",
                "_chapter_id", "_chapter_title", "_section_id", "_section_title",
            }:
                continue
            extra[k] = v

        if not req_id:
            # skip weird rows like headers / notes if present
            continue

        normalized.append(
            {
                "chapter_id": ch_id or "",
                "chapter_title": ch_title or "",
                "section_id": sec_id or "",
                "section_title": sec_title or "",
                "req_id": str(req_id),
                "req_title": req_title or str(req_id),
                "req_text": req_text or "",
                "levels": levels,
                "extra": extra,
            }
        )

    return normalized


# ---- OSCAL Catalog Construction ---------------------------------------------


def build_oscal_catalog(
    asvs_records: List[Dict[str, Any]],
    version: str = "5.0.0",
    oscal_version: str = "1.1.2",
) -> Dict[str, Any]:
    """
    Produce an OSCAL catalog JSON structure.

    Model: https://pages.nist.gov/OSCAL/learn/tutorials/control/basic-catalog/ :contentReference[oaicite:1]{index=1}
    Spec / version: https://github.com/usnistgov/OSCAL/releases/tag/v1.1.2 :contentReference[oaicite:2]{index=2}
    """
    catalog_uuid = str(uuid.uuid4())
    now = rfc3339_now()

    # group records by chapter
    by_chapter: Dict[Tuple[str, str], List[Dict[str, Any]]] = defaultdict(list)
    for rec in asvs_records:
        key = (rec["chapter_id"], rec["chapter_title"])
        by_chapter[key].append(rec)

    groups: List[Dict[str, Any]] = []

    for (ch_id, ch_title), recs in sorted(
        by_chapter.items(),
        key=lambda kv: kv[0][0] or "",
    ):
        group_id = (ch_id or ch_title or "chapter").replace(" ", "-")

        group_obj: Dict[str, Any] = {
            "id": f"asvs-{group_id}",
            "class": "family",  # OSCAL terminology – family of controls
            "title": ch_title or ch_id or "ASVS Chapter",
            "props": [],
            "controls": [],
        }

        # Keep original chapter label (e.g. "V1")
        if ch_id:
            group_obj["props"].append({"name": "label", "value": str(ch_id)})
            group_obj["props"].append({"name": "asvs-chapter-id", "value": str(ch_id)})

        # Now build controls
        for rec in sorted(recs, key=lambda r: r["req_id"]):
            control_id = f"ASVS-{rec['req_id']}"
            control_uuid_suffix = uuid.uuid5(uuid.NAMESPACE_DNS, control_id).hex[:12]

            control_obj: Dict[str, Any] = {
                "id": control_id,
                "class": "asvs-control",
                "title": rec["req_title"],
                "props": [],
                "parts": [],
            }

            # Label-style alt id for nice display (e.g. "V2.1.3")
            label_value = rec["req_id"]
            control_obj["props"].append({"name": "label", "value": label_value})

            if rec["chapter_id"]:
                control_obj["props"].append(
                    {"name": "asvs-chapter-id", "value": rec["chapter_id"]}
                )
            if rec["chapter_title"]:
                control_obj["props"].append(
                    {"name": "asvs-chapter-title", "value": rec["chapter_title"]}
                )
            if rec["section_id"]:
                control_obj["props"].append(
                    {"name": "asvs-section-id", "value": rec["section_id"]}
                )
            if rec["section_title"]:
                control_obj["props"].append(
                    {"name": "asvs-section-title", "value": rec["section_title"]}
                )

            # Levels as boolean props
            for lvl_name, lvl_value in rec["levels"].items():
                control_obj["props"].append(
                    {
                        "name": f"asvs-{lvl_name.lower()}",
                        "value": "true" if lvl_value else "false",
                    }
                )

            # Extra metadata (e.g. CWE, NIST mappings, tags)
            for k, v in rec["extra"].items():
                if v is None or v == "":
                    continue
                control_obj["props"].append(
                    {"name": f"asvs-{k}", "value": str(v)}
                )

            # Main requirement statement as a part
            statement_id = f"{control_id}-stmt-{control_uuid_suffix}"
            control_obj["parts"].append(
                {
                    "id": statement_id,
                    "name": "statement",  # allowed control part name in OSCAL
                    "prose": rec["req_text"],
                }
            )

            group_obj["controls"].append(control_obj)

        groups.append(group_obj)

    catalog: Dict[str, Any] = {
        "catalog": {
            "uuid": catalog_uuid,
            "metadata": {
                "title": "OWASP Application Security Verification Standard 5.0.0",
                "last-modified": now,
                "version": version,
                "oscal-version": oscal_version,
                # you can add roles/parties/back-matter later if you want
            },
            "groups": groups,
        }
    }

    return catalog


# ---- CLI ---------------------------------------------------------------------


def parse_args(argv: List[str]) -> argparse.Namespace:
    p = argparse.ArgumentParser(
        description="Convert OWASP ASVS 5.0 JSON into OSCAL Catalog JSON."
    )
    p.add_argument("--input", "-i", required=True, help="Path to ASVS JSON file")
    p.add_argument("--output", "-o", required=True, help="Path to OSCAL catalog JSON")
    p.add_argument(
        "--version",
        default="5.0.0",
        help="ASVS version to put in catalog.metadata.version (default: 5.0.0)",
    )
    p.add_argument(
        "--oscal-version",
        default="1.1.2",
        help="OSCAL version to put in catalog.metadata.oscal-version (default: 1.1.2)",
    )
    p.add_argument(
        "--pretty",
        action="store_true",
        help="Pretty-print output JSON (indent=2)",
    )
    return p.parse_args(argv)


def main(argv: List[str]) -> int:
    args = parse_args(argv)

    with open(args.input, "r", encoding="utf-8") as f:
        asvs_raw = json.load(f)

    records = normalize_asvs_records(asvs_raw)
    if not records:
        raise SystemExit("No ASVS requirements found – check normalize_asvs_records().")

    catalog = build_oscal_catalog(
        records,
        version=args.version,
        oscal_version=args.oscal_version,
    )

    with open(args.output, "w", encoding="utf-8") as f:
        if args.pretty:
            json.dump(catalog, f, indent=2, ensure_ascii=False)
        else:
            json.dump(catalog, f, separators=(",", ":"), ensure_ascii=False)

    print(f"Wrote OSCAL catalog with {len(records)} controls to {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
