#!/usr/bin/env python3
"""Place corporate liaison offices on habitats that currently have none.

Count scales with sector population (about 1 at 0.01 bn, 4 near 1 bn).
Corporations are chosen for local presence while balancing galaxy-wide desk counts.
Re-running skips habitats that already list a corporate_office.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

TOOLS = Path(__file__).resolve().parent
if str(TOOLS) not in sys.path:
    sys.path.insert(0, str(TOOLS))

from catalog_io import CATALOG, index_by_id, load_array, load_object

OFFICE_PLACEHOLDER_ART = "res://assets/ui/locations/office_placeholder.png"
POP_FLOOR_BN = 0.01
POP_CEIL_BN = 1.0
OFFICE_COUNT_MIN = 1
OFFICE_COUNT_MAX = 4


def write_json_matching(path: Path, data: object) -> None:
    indent: str | int = 2
    if path.exists():
        first = path.read_text(encoding="utf-8").splitlines()
        if len(first) > 1 and first[1].startswith("\t"):
            indent = "\t"
    path.write_text(json.dumps(data, indent=indent) + "\n", encoding="utf-8")


def corporate_building_id(corp_id: str, sector_id: str) -> str:
    return f"corp_{corp_id}_{sector_id}_office"


def office_count_for_population(population_billions: float) -> int:
    pop = max(POP_FLOOR_BN, float(population_billions))
    if pop >= POP_CEIL_BN:
        return OFFICE_COUNT_MAX
    t = math.log(pop / POP_FLOOR_BN) / math.log(POP_CEIL_BN / POP_FLOOR_BN)
    return int(round(OFFICE_COUNT_MIN + (OFFICE_COUNT_MAX - OFFICE_COUNT_MIN) * t))


def habitat_office_count(habitat: dict, buildings_by_id: dict) -> int:
    total = 0
    for building_id in habitat.get("buildings", []):
        building = buildings_by_id.get(str(building_id), {})
        if building.get("type") == "corporate_office":
            total += 1
    return total


def tally_office_counts(buildings: list) -> dict[str, int]:
    """Count corporate_office and corporate_hq desks already in the catalog."""
    counts: dict[str, int] = {}
    for building in buildings:
        if not isinstance(building, dict):
            continue
        if building.get("type") not in ("corporate_office", "corporate_hq"):
            continue
        corp_id = str(building.get("corporation_id", "")).strip()
        if not corp_id:
            continue
        counts[corp_id] = counts.get(corp_id, 0) + 1
    return counts


def pick_corporation(
    presence_row: dict,
    office_counts: dict[str, int],
    used_in_habitat: set[str],
) -> str | None:
    best_id: str | None = None
    best_score = -1.0
    for corp_id_raw, share_raw in presence_row.items():
        corp_id = str(corp_id_raw)
        if corp_id in used_in_habitat:
            continue
        share = float(share_raw)
        held = int(office_counts.get(corp_id, 0))
        score = share / (1.0 + float(held))
        if best_id is None or score > best_score or (
            score == best_score and corp_id < best_id
        ):
            best_id = corp_id
            best_score = score
    return best_id


def build_office_record(corp_id: str, sector_id: str, corp_name: str) -> dict:
    office_id = corporate_building_id(corp_id, sector_id)
    return {
        "art": OFFICE_PLACEHOLDER_ART,
        "corporation_id": corp_id,
        "description": (
            f"Corporate liaison desk for {corp_name}. Posts inspection and "
            "assessment scan work for hulls operating in-system."
        ),
        "id": office_id,
        "kind": "office",
        "name": f"{corp_name} Office",
        "short_desc": f"{corp_name} charter desk.",
        "type": "corporate_office",
    }


def plan_placements(
    habitats: list,
    buildings: list,
    sectors: list,
    presence: dict,
    corporations: list,
) -> list[dict]:
    buildings_by_id = index_by_id(buildings)
    sectors_by_id = index_by_id(sectors)
    corp_names = {
        str(corp.get("id", "")): str(corp.get("name", corp.get("id", "")))
        for corp in corporations
        if isinstance(corp, dict) and corp.get("id")
    }
    office_counts = tally_office_counts(buildings)
    planned: list[dict] = []

    candidates = [
        habitat
        for habitat in habitats
        if isinstance(habitat, dict)
        and str(habitat.get("type", "habitat")) == "habitat"
        and habitat_office_count(habitat, buildings_by_id) == 0
    ]
    candidates.sort(key=lambda habitat: str(habitat.get("id", "")))

    habitat_meta: list[dict] = []
    max_want = 0
    for habitat in candidates:
        habitat_id = str(habitat.get("id", ""))
        sector_id = str(habitat.get("sector_id", ""))
        if not habitat_id or not sector_id:
            continue
        sector = sectors_by_id.get(sector_id, {})
        pop = float(sector.get("population_billions", habitat.get("population_billions", 0.01)))
        want = office_count_for_population(pop)
        row = presence.get(sector_id, {})
        if not isinstance(row, dict) or not row:
            continue
        habitat_meta.append(
            {
                "habitat_id": habitat_id,
                "sector_id": sector_id,
                "want": want,
                "row": row,
                "used": set(),
            }
        )
        max_want = max(max_want, want)

    ## Seat-by-seat across habitats so early fills do not lock the same corps everywhere.
    for seat_index in range(max_want):
        for meta in habitat_meta:
            if seat_index >= int(meta["want"]):
                continue
            corp_id = pick_corporation(meta["row"], office_counts, meta["used"])
            if corp_id is None:
                continue
            meta["used"].add(corp_id)
            office_counts[corp_id] = office_counts.get(corp_id, 0) + 1
            corp_name = corp_names.get(corp_id, corp_id)
            planned.append(
                {
                    "habitat_id": meta["habitat_id"],
                    "sector_id": meta["sector_id"],
                    "corporation_id": corp_id,
                    "building": build_office_record(
                        corp_id, meta["sector_id"], corp_name
                    ),
                }
            )
    return planned


def apply_placements(
    habitats: list,
    buildings: list,
    planned: list[dict],
) -> tuple[int, int]:
    habitats_by_id = index_by_id(habitats)
    buildings_by_id = index_by_id(buildings)
    buildings_added = 0
    habitats_touched = 0
    habitat_ids_touched: set[str] = set()

    for entry in planned:
        habitat_id = str(entry["habitat_id"])
        building = dict(entry["building"])
        office_id = str(building["id"])
        habitat = habitats_by_id.get(habitat_id)
        if habitat is None:
            continue
        listed = [str(item) for item in habitat.get("buildings", [])]
        if office_id not in buildings_by_id:
            buildings.append(building)
            buildings_by_id[office_id] = building
            buildings_added += 1
        if office_id not in listed:
            listed.append(office_id)
            habitat["buildings"] = listed
            habitat_ids_touched.add(habitat_id)

    habitats_touched = len(habitat_ids_touched)
    return buildings_added, habitats_touched


def load_catalog(catalog_dir: Path) -> tuple[list, list, list, dict, list]:
    return (
        load_array(catalog_dir / "habitats.json"),
        load_array(catalog_dir / "buildings.json"),
        load_array(catalog_dir / "sectors.json"),
        load_object(catalog_dir / "corporate_presence.json"),
        load_array(catalog_dir / "corporations.json"),
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--catalog",
        type=Path,
        default=CATALOG,
        help="Catalog directory (default: data/catalog)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Print the plan without writing catalog files",
    )
    args = parser.parse_args()
    catalog_dir = args.catalog

    habitats, buildings, sectors, presence, corporations = load_catalog(catalog_dir)
    planned = plan_placements(habitats, buildings, sectors, presence, corporations)
    by_habitat: dict[str, int] = {}
    for entry in planned:
        habitat_id = str(entry["habitat_id"])
        by_habitat[habitat_id] = by_habitat.get(habitat_id, 0) + 1

    print(f"habitats to fill: {len(by_habitat)}")
    print(f"offices to place: {len(planned)}")
    if by_habitat:
        counts = sorted(by_habitat.values())
        print(f"offices per habitat: min {counts[0]}, max {counts[-1]}")

    if args.dry_run:
        return 0

    buildings_added, habitats_touched = apply_placements(habitats, buildings, planned)
    write_json_matching(catalog_dir / "buildings.json", buildings)
    write_json_matching(catalog_dir / "habitats.json", habitats)
    print(f"buildings added: {buildings_added}")
    print(f"habitats updated: {habitats_touched}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
