#!/usr/bin/env python3
"""Replace missing non-habitat orbital PNG sprites with unused habitat art, then SVG."""

from __future__ import annotations

import argparse
import json
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HABITATS_DIR = ROOT / "assets/world/habitats"
ORBITALS_DIR = ROOT / "assets/world/orbitals"
HABITAT_PREFIX = "res://assets/world/habitats/"
ORBITAL_PREFIX = "res://assets/world/orbitals/"
SVG_CYCLE = [
    "torus.svg",
    "yard.svg",
    "tank_farm.svg",
    "array.svg",
    "tower.svg",
    "platform.svg",
]
def size_of(name: str) -> str:
    """Size token is a path segment: factory_1_m.png or ring_l_10.png."""
    parts = Path(name).stem.lower().split("_")
    for token in ("xl", "l", "m", "s"):
        if token in parts:
            return token
    return "?"


def res_to_path(sprite: str) -> Path:
    return ROOT / sprite.replace("res://", "")


def catalog_used_habitat_names(worlds: dict) -> set[str]:
    used: set[str] = set()
    for data in worlds.values():
        for orbital in (data.get("orbital_ring") or {}).get("orbitals") or []:
            sprite = str(orbital.get("sprite", ""))
            if "/habitats/" in sprite or sprite.endswith("habitat_proxima.png"):
                used.add(Path(sprite).name)
    return used


def unused_habitat_pool(worlds: dict) -> dict[str, list[str]]:
    used = catalog_used_habitat_names(worlds)
    by_size: dict[str, list[str]] = defaultdict(list)
    for path in sorted(HABITATS_DIR.glob("*.png")):
        if path.name in used:
            continue
        by_size[size_of(path.name)].append(path.name)
    return by_size


def load_dock_ids() -> set[str]:
    raw = json.loads((ROOT / "data/catalog/interactables.json").read_text(encoding="utf-8"))
    if isinstance(raw, list):
        rows = raw
    else:
        rows = list(raw.values())
    return {
        str(row.get("id", ""))
        for row in rows
        if str(row.get("kind", "")) == "dock" and str(row.get("id", ""))
    }


def collect_missing(worlds: dict, dock_ids: set[str]) -> list[dict]:
    rows: list[dict] = []
    for sector_id, data in worlds.items():
        for orbital in (data.get("orbital_ring") or {}).get("orbitals") or []:
            if orbital.get("kind") != "orbital":
                continue
            sprite = str(orbital.get("sprite", ""))
            if not sprite.endswith(".png"):
                continue
            path = res_to_path(sprite)
            if path.is_file():
                continue
            interactable = str(orbital.get("interactable", "")).strip()
            label = str(orbital.get("label", "")).strip()
            is_hq = bool(label) or interactable in dock_ids
            rows.append(
                {
                    "sector_id": sector_id,
                    "id": str(orbital.get("id", "")),
                    "label": label or interactable or "(unlabelled)",
                    "old_sprite": sprite,
                    "size": size_of(Path(sprite).name),
                    "is_hq": is_hq,
                }
            )
    return rows


def assign_missing(
    missing: list[dict],
    pools: dict[str, list[str]],
) -> tuple[list[dict], Counter[str], Counter[str]]:
    pools = {size: list(names) for size, names in pools.items()}
    labelled = [row for row in missing if row["is_hq"]]
    ambient = [row for row in missing if not row["is_hq"]]

    # HQ first: L then M preference among labelled missing
    labelled.sort(key=lambda r: ({"l": 0, "m": 1, "s": 2}.get(r["size"], 9), r["sector_id"], r["id"]))
    ambient.sort(key=lambda r: (r["sector_id"], r["id"]))
    ordered = labelled + ambient

    assignments: list[dict] = []
    habitat_by_size: Counter[str] = Counter()
    svg_by_size: Counter[str] = Counter()
    svg_index = 0

    for row in ordered:
        size = row["size"]
        pool = pools.get(size) or []
        if pool:
            filename = pool.pop(0)
            sprite = f"{HABITAT_PREFIX}{filename}"
            kind = "habitat"
            habitat_by_size[size] += 1
        else:
            filename = SVG_CYCLE[svg_index % len(SVG_CYCLE)]
            svg_index += 1
            sprite = f"{ORBITAL_PREFIX}{filename}"
            kind = "svg"
            svg_by_size[size] += 1
        assignments.append({**row, "sprite": sprite, "sprite_file": filename, "kind": kind})

    return assignments, habitat_by_size, svg_by_size


def apply(worlds_path: Path, assignments: list[dict]) -> int:
    worlds = json.loads(worlds_path.read_text(encoding="utf-8"))
    by_key = {(a["sector_id"], a["id"]): a for a in assignments}
    touched = 0
    for sector_id, data in worlds.items():
        for orbital in (data.get("orbital_ring") or {}).get("orbitals") or []:
            if orbital.get("kind") != "orbital":
                continue
            match = by_key.get((sector_id, str(orbital.get("id", ""))))
            if match is None:
                continue
            orbital["sprite"] = match["sprite"]
            if "modulate" in orbital:
                del orbital["modulate"]
            touched += 1
    worlds_path.write_text(json.dumps(worlds, indent="\t") + "\n", encoding="utf-8")
    return touched


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--json-out", type=Path)
    args = parser.parse_args()

    worlds_path = ROOT / "data/catalog/worlds.json"
    worlds = json.loads(worlds_path.read_text(encoding="utf-8"))
    dock_ids = load_dock_ids()
    missing = collect_missing(worlds, dock_ids)
    pools = unused_habitat_pool(worlds)
    assignments, habitat_by_size, svg_by_size = assign_missing(missing, pools)

    surviving = 0
    for data in worlds.values():
        for orbital in (data.get("orbital_ring") or {}).get("orbitals") or []:
            if orbital.get("kind") != "orbital":
                continue
            sprite = str(orbital.get("sprite", ""))
            if sprite.endswith(".png") and res_to_path(sprite).is_file():
                surviving += 1

    if args.json_out:
        args.json_out.parent.mkdir(parents=True, exist_ok=True)
        args.json_out.write_text(json.dumps(assignments, indent=2), encoding="utf-8")

    print(f"missing PNG refs: {len(missing)}")
    print(f"surviving orbital PNGs left alone: {surviving}")
    print(f"unused habitat pool: { {k: len(v) for k, v in sorted(pools.items())} }")
    print("habitat replacements by size:", dict(habitat_by_size))
    print("SVG fallbacks by size:", dict(svg_by_size))
    print(f"SVG fallback total: {sum(svg_by_size.values())}")

    print("\nHabitat replacements:")
    for row in assignments:
        if row["kind"] != "habitat":
            continue
        label = row["label"] or "(unlabelled)"
        print(f"  {row['size']}  {row['sector_id']:16}  {label[:40]:40}  {row['sprite_file']}")

    print("\nSVG fallbacks:")
    for row in assignments:
        if row["kind"] != "svg":
            continue
        label = row["label"] or "(unlabelled)"
        print(f"  {row['size']}  {row['sector_id']:16}  {label[:40]:40}  {row['sprite_file']}")

    if args.apply:
        touched = apply(worlds_path, assignments)
        print(f"\nApplied {touched} orbital sprite paths.")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
