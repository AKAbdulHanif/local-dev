#!/usr/bin/env python3
import argparse
import datetime as dt
import json
import uuid
from typing import Any, Dict, List, Optional, Set


def rfc3339_now() -> str:
    return dt.datetime.utcnow().replace(microsecond=0).isoformat() + "Z"


def safe_id(s: str) -> str:
    return s.strip().replace(" ", "-").replace("/", "-")


def node_info(node: Dict[str, Any]) -> Dict[str, str]:
    return {
        "shortcode": str(node.get("Shortcode") or "").strip(),
        "name": str(node.get("Name") or node.get("ShortName") or node.get("Shortcode") or "").strip(),
        "description": str(node.get("Description") or "").strip(),
    }


def build_context_prose(path: List[Dict[str, str]]) -> str:
    lines: List[str] = []
    for p in path:
        sc = p.get("shortcode", "")
        nm = p.get("name", "")
        desc = p.get("description", "")

        header = f"{sc} — {nm}".strip(" —")
        if header:
            lines.append(header)
        if desc:
            lines.append(desc)
        lines.append("")
    while lines and lines[-1] == "":
        lines.pop()
    return "\n".join(lines)


def parse_levels_arg(levels_csv: str) -> Set[int]:
    """
    Accepts:
      "1" or "2,3" or "1,2,3"
    """
    if not levels_csv:
        return {1, 2, 3}
    parts = [p.strip() for p in levels_csv.split(",") if p.strip()]
    out: Set[int] = set()
    for p in parts:
        if p not in {"1", "2", "3"}:
            raise ValueError(f"Invalid level '{p}'. Use 1,2,3 (e.g. --levels 2,3).")
        out.add(int(p))
    return out or {1, 2, 3}


def requirement_applicability_inverted(L: Any) -> Set[int]:
    """
    Inverted logic (as requested):
      L=1 => {1,2,3}
      L=2 => {2,3}
      L=3 => {3}
    """
    try:
        n = int(str(L).strip())
    except Exception:
        n = 0

    if n == 1:
        return {1, 2, 3}
    if n == 2:
        return {2, 3}
    if n == 3:
        return {3}
    return set()


def ensure_group(parent_group: Dict[str, Any], group_id: str, title: str, remarks: str, props: List[Dict[str, str]]) -> Dict[str, Any]:
    parent_group.setdefault("groups", [])
    for g in parent_group["groups"]:
        if g.get("id") == group_id:
            return g

    newg: Dict[str, Any] = {
        "id": group_id,
        "class": "asvs-group",
        "title": title or group_id,
        "props": props[:] if props else [],
        "controls": [],
    }
    if remarks:
        newg["remarks"] = remarks

    parent_group["groups"].append(newg)
    return newg


def asvs_to_oscal(asvs: Dict[str, Any], include_levels: Set[int]) -> Dict[str, Any]:
    if not isinstance(asvs, dict):
        raise RuntimeError("ASVS JSON root must be an object.")
    reqs = asvs.get("Requirements")
    if not isinstance(reqs, list):
        raise RuntimeError('Expected root key "Requirements": [...]')

    meta = {
        "Name": asvs.get("Name", "ASVS"),
        "ShortName": asvs.get("ShortName", "ASVS"),
        "Version": asvs.get("Version", ""),
        "Description": asvs.get("Description", ""),
    }

    chapter_groups: Dict[str, Dict[str, Any]] = {}
    total_controls = 0

    def walk(node: Dict[str, Any], path: List[Dict[str, str]], current_group: Dict[str, Any], chapter_id: str):
        nonlocal total_controls
        info = node_info(node)
        items = node.get("Items")

        new_path = path
        if info["shortcode"]:
            new_path = path + [info]

        if items and isinstance(items, list) and len(items) > 0:
            # Create subgroup for this node (unless already represented)
            if info["shortcode"]:
                gid = f"asvs-{safe_id(info['shortcode'])}"
                current_group = ensure_group(
                    parent_group=current_group,
                    group_id=gid,
                    title=info["name"] or info["shortcode"],
                    remarks=info["description"],
                    props=[
                        {"name": "asvs-shortcode", "value": info["shortcode"]},
                        {"name": "asvs-chapter-id", "value": chapter_id},
                    ],
                )

            for child in items:
                if isinstance(child, dict):
                    walk(child, new_path, current_group, chapter_id)
            return

        # Leaf requirement
        if info["shortcode"] and info["description"]:
            L_raw = node.get("L")
            applies_to = requirement_applicability_inverted(L_raw)

            # Filter: include if it applies to ANY selected level(s)
            if not (applies_to & include_levels):
                return

            req_id = info["shortcode"]
            control_id = f"ASVS-{req_id}"

            # Emit props for applicability booleans under inverted rules
            lvl_props = []
            for lvl in (1, 2, 3):
                lvl_props.append(
                    {"name": f"asvs-l{lvl}", "value": "true" if lvl in applies_to else "false"}
                )

            control_obj: Dict[str, Any] = {
                "id": control_id,
                "class": "asvs-control",
                "title": info["name"] or req_id,
                "props": [
                    {"name": "label", "value": req_id},
                    {"name": "asvs-chapter-id", "value": chapter_id},
                    {"name": "asvs-level", "value": str(L_raw or "")},  # original L marker from ASVS
                    {"name": "asvs-level-logic", "value": "inverted"},  # so consumers know what we did
                    {"name": "asvs-included-levels-filter", "value": ",".join(str(x) for x in sorted(include_levels))},
                    *lvl_props,
                ],
                "parts": [
                    {
                        "id": f"{control_id}-statement",
                        "name": "statement",
                        "prose": info["description"],
                    },
                ],
            }

            # Context parts: include intermediates (chapter/sections), excluding leaf itself
            context_prose = build_context_prose(new_path[:-1])
            if context_prose.strip():
                control_obj["parts"].append(
                    {
                        "id": f"{control_id}-context",
                        "name": "guidance",
                        "title": "Hierarchy context",
                        "prose": context_prose,
                    }
                )

            current_group.setdefault("controls", []).append(control_obj)
            total_controls += 1

    # Build chapters and traverse
    for ch in reqs:
        if not isinstance(ch, dict):
            continue
        ch_info = node_info(ch)
        ch_id = ch_info["shortcode"]
        if not ch_id:
            continue

        chapter_group = chapter_groups.get(ch_id)
        if not chapter_group:
            chapter_group = {
                "id": f"asvs-{safe_id(ch_id)}",
                "class": "family",
                "title": ch_info["name"] or ch_id,
                "props": [
                    {"name": "asvs-shortcode", "value": ch_id},
                    {"name": "asvs-chapter-id", "value": ch_id},
                ],
                "controls": [],
            }
            if ch_info["description"]:
                chapter_group["remarks"] = ch_info["description"]
            chapter_groups[ch_id] = chapter_group

        for child in (ch.get("Items") or []):
            if isinstance(child, dict):
                walk(child, path=[ch_info], current_group=chapter_group, chapter_id=ch_id)

    if total_controls == 0:
        raise RuntimeError(
            f"No leaf requirements matched the selected levels {sorted(include_levels)} "
            f"using inverted logic."
        )

    pruned_chapters = []
    for k in sorted(chapter_groups.keys()):
        kept = prune_empty_groups(chapter_groups[k])
        if kept:
            pruned_chapters.append(kept)

    return {
        "catalog": {
            "uuid": str(uuid.uuid4()),
            "metadata": {
                "title": f'{meta.get("ShortName","ASVS")} {meta.get("Version","")}'.strip(),
                "last-modified": rfc3339_now(),
                "version": meta.get("Version", ""),
                "oscal-version": "1.1.2",
                "remarks": meta.get("Description", ""),
            },
            "groups": pruned_chapters,
        }
    }

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", "-i", required=True, help="ASVS JSON input file")
    ap.add_argument("--output", "-o", required=True, help="OSCAL catalog JSON output file")
    ap.add_argument(
        "--levels",
        default="1,2,3",
        help="Comma-separated ASVS levels to INCLUDE (1,2,3). Example: --levels 2,3",
    )
    ap.add_argument("--pretty", action="store_true", help="Indent JSON output")
    args = ap.parse_args()

    include_levels = parse_levels_arg(args.levels)

    with open(args.input, "r", encoding="utf-8") as f:
        asvs = json.load(f)

    catalog = asvs_to_oscal(asvs, include_levels)

    with open(args.output, "w", encoding="utf-8") as f:
        if args.pretty:
            json.dump(catalog, f, indent=2, ensure_ascii=False)
        else:
            json.dump(catalog, f, separators=(",", ":"), ensure_ascii=False)

    # Count controls
    def count_controls(g: Dict[str, Any]) -> int:
        n = len(g.get("controls", []))
        for sg in g.get("groups", []) or []:
            n += count_controls(sg)
        return n

    total = sum(count_controls(g) for g in catalog["catalog"].get("groups", []))
    print(f"Wrote OSCAL catalog to {args.output} with {total} controls. Included levels: {sorted(include_levels)}")

def prune_empty_groups(group: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    """
    Recursively remove groups that contain:
      - no controls
      - no non-empty subgroups
    Returns the group if it should be kept, otherwise None.
    """
    # Prune children first
    pruned_subgroups = []
    for sg in group.get("groups", []) or []:
        kept = prune_empty_groups(sg)
        if kept:
            pruned_subgroups.append(kept)

    group["groups"] = pruned_subgroups

    has_controls = bool(group.get("controls"))
    has_groups = bool(pruned_subgroups)

    if has_controls or has_groups:
        return group

    # Nothing useful here → drop it
    return None

if __name__ == "__main__":
    main()
