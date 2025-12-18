#!/usr/bin/env python3
import argparse
import datetime as dt
import json
import uuid
from typing import Any, Dict, List, Optional


def rfc3339_now() -> str:
    return dt.datetime.utcnow().replace(microsecond=0).isoformat() + "Z"


def as_bool_levels_from_L(L: Any) -> Dict[str, bool]:
    """
    ASVS leaf uses "L": "1" | "2" | "3" (string or int).
    We'll emit props for L1/L2/L3 as booleans:
      L="2" => L1=true, L2=true, L3=false (typical interpretation: higher levels include lower)
    If you want "only this exact level", change logic accordingly.
    """
    try:
        n = int(str(L).strip())
    except Exception:
        n = 0

    return {
        "L1": n >= 1,
        "L2": n >= 2,
        "L3": n >= 3,
    }


def walk_items(
    node: Dict[str, Any],
    chapter: Dict[str, str],
    section: Optional[Dict[str, str]],
    out: List[Dict[str, Any]],
):
    """
    Recursively traverse ASVS nodes.

    - Chapter: top-level entries under root["Requirements"] (e.g. V1)
    - Section: intermediate nodes with Items (e.g. V1.1)
    - Leaf: nodes without Items but with Description and L (e.g. V1.1.1)
    """
    items = node.get("Items")
    shortcode = node.get("Shortcode")
    name = node.get("Name")
    desc = node.get("Description")
    level = node.get("L")

    if items and isinstance(items, list) and len(items) > 0:
        # This is an intermediate grouping node (section/subsection)
        current_section = section
        # If it's not the chapter itself, treat it as "section"
        if shortcode and shortcode != chapter["id"]:
            current_section = {
                "id": str(shortcode),
                "title": str(name or shortcode),
            }

        for child in items:
            if isinstance(child, dict):
                walk_items(child, chapter, current_section, out)
        return

    # Leaf control
    if shortcode and desc:
        out.append(
            {
                "chapter_id": chapter["id"],
                "chapter_title": chapter["title"],
                "section_id": section["id"] if section else "",
                "section_title": section["title"] if section else "",
                "req_id": str(shortcode),
                "req_title": str(name or shortcode),
                "req_text": str(desc),
                "L_raw": level,
                "levels": as_bool_levels_from_L(level),
            }
        )


def normalize_asvs(asvs: Dict[str, Any]) -> Dict[str, Any]:
    if not isinstance(asvs, dict):
        raise RuntimeError("ASVS JSON root must be an object.")

    reqs = asvs.get("Requirements")
    if not isinstance(reqs, list):
        raise RuntimeError('Expected root key "Requirements": [...]')

    records: List[Dict[str, Any]] = []
    for ch in reqs:
        if not isinstance(ch, dict):
            continue
        ch_id = ch.get("Shortcode") or ch.get("ShortName") or ch.get("Name")
        if not ch_id:
            continue

        chapter = {
            "id": str(ch_id),
            "title": str(ch.get("Name") or ch.get("ShortName") or ch_id),
        }

        # Recurse down chapter.Items
        walk_items(ch, chapter, section=None, out=records)

    meta = {
        "Name": asvs.get("Name", "ASVS"),
        "ShortName": asvs.get("ShortName", "ASVS"),
        "Version": asvs.get("Version", ""),
        "Description": asvs.get("Description", ""),
    }

    if not records:
        raise RuntimeError("No leaf requirements found (no items with Description+L).")

    return {"meta": meta, "records": records}


def build_oscal_catalog(meta: Dict[str, Any], records: List[Dict[str, Any]]) -> Dict[str, Any]:
    # group by chapter
    chapters: Dict[str, Dict[str, Any]] = {}
    for r in records:
        ch_key = r["chapter_id"]
        chapters.setdefault(
            ch_key,
            {
                "id": f"asvs-{ch_key}",
                "class": "family",
                "title": r["chapter_title"] or ch_key,
                "props": [{"name": "asvs-chapter-id", "value": ch_key}],
                "controls": [],
            },
        )

        control_id = f"ASVS-{r['req_id']}"
        control_obj = {
            "id": control_id,
            "class": "asvs-control",
            "title": r["req_title"],
            "props": [
                {"name": "label", "value": r["req_id"]},
                {"name": "asvs-level", "value": str(r.get("L_raw", ""))},
            ],
            "parts": [
                {
                    "id": f"{control_id}-statement",
                    "name": "statement",
                    "prose": r["req_text"],
                }
            ],
        }

        if r["section_id"]:
            control_obj["props"].append({"name": "asvs-section-id", "value": r["section_id"]})
        if r["section_title"]:
            control_obj["props"].append({"name": "asvs-section-title", "value": r["section_title"]})

        # boolean level props
        for lvl, enabled in r["levels"].items():
            control_obj["props"].append(
                {"name": f"asvs-{lvl.lower()}", "value": "true" if enabled else "false"}
            )

        chapters[ch_key]["controls"].append(control_obj)

    catalog = {
        "catalog": {
            "uuid": str(uuid.uuid4()),
            "metadata": {
                "title": f'{meta.get("ShortName","ASVS")} {meta.get("Version","")}'.strip(),
                "last-modified": rfc3339_now(),
                "version": meta.get("Version", ""),
                "oscal-version": "1.1.2",
                "remarks": meta.get("Description", ""),
            },
            "groups": [chapters[k] for k in sorted(chapters.keys())],
        }
    }
    return catalog


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", "-i", required=True, help="ASVS JSON input file")
    ap.add_argument("--output", "-o", required=True, help="OSCAL catalog JSON output file")
    ap.add_argument("--pretty", action="store_true", help="Indent JSON output")
    args = ap.parse_args()

    with open(args.input, "r", encoding="utf-8") as f:
        asvs = json.load(f)

    norm = normalize_asvs(asvs)
    catalog = build_oscal_catalog(norm["meta"], norm["records"])

    with open(args.output, "w", encoding="utf-8") as f:
        if args.pretty:
            json.dump(catalog, f, indent=2, ensure_ascii=False)
        else:
            json.dump(catalog, f, separators=(",", ":"), ensure_ascii=False)

    print(f"Wrote OSCAL catalog to {args.output} with {len(norm['records'])} controls.")


if __name__ == "__main__":
    main()
