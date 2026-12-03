#!/usr/bin/env python3
"""Tests for minor-habitat corporate office placement."""

from __future__ import annotations

import copy
import sys
import unittest
from collections import Counter
from pathlib import Path

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parents[1]
if str(TOOLS) not in sys.path:
    sys.path.insert(0, str(TOOLS))

from catalog_io import index_by_id, load_array, load_object
from place_minor_habitat_offices import (
    office_count_for_population,
    pick_corporation,
    plan_placements,
    tally_office_counts,
)


class PlaceMinorHabitatOfficesTests(unittest.TestCase):
    def test_population_scale_clamps(self) -> None:
        self.assertEqual(office_count_for_population(0.01), 1)
        self.assertEqual(office_count_for_population(0.001), 1)
        self.assertEqual(office_count_for_population(1.0), 4)
        self.assertEqual(office_count_for_population(5.0), 4)
        mid = office_count_for_population(0.1)
        self.assertGreaterEqual(mid, 1)
        self.assertLessEqual(mid, 4)

    def test_pick_is_deterministic(self) -> None:
        row = {"zeta": 40.0, "alpha": 40.0, "beta": 20.0}
        counts = {"zeta": 2, "alpha": 2, "beta": 0}
        first = pick_corporation(row, counts, set())
        second = pick_corporation(row, counts, set())
        self.assertEqual(first, second)
        self.assertEqual(first, "beta")

    def test_high_share_loses_to_underrepresented(self) -> None:
        row = {"giant": 90.0, "small": 10.0}
        counts = {"giant": 20, "small": 0}
        chosen = pick_corporation(row, counts, set())
        self.assertEqual(chosen, "small")

    def test_plan_fills_stripped_minor_habitats(self) -> None:
        habitats = load_array(ROOT / "data" / "catalog" / "habitats.json")
        buildings = load_array(ROOT / "data" / "catalog" / "buildings.json")
        sectors = load_array(ROOT / "data" / "catalog" / "sectors.json")
        presence = load_object(ROOT / "data" / "catalog" / "corporate_presence.json")
        corporations = load_array(ROOT / "data" / "catalog" / "corporations.json")

        buildings_by_id = index_by_id(buildings)
        sectors_by_id = index_by_id(sectors)

        ## Strip listed corporate_office rows from habitats that have no peacekeeping.
        stripped_habitats = copy.deepcopy(habitats)
        keep_building_ids: set[str] = set()
        for habitat in stripped_habitats:
            if not isinstance(habitat, dict):
                continue
            listed = [str(item) for item in habitat.get("buildings", [])]
            has_peace = any(
                str(buildings_by_id.get(bid, {}).get("type", "")) == "peacekeeping"
                for bid in listed
            )
            if has_peace or str(habitat.get("type", "habitat")) != "habitat":
                for bid in listed:
                    keep_building_ids.add(bid)
                continue
            kept = [
                bid
                for bid in listed
                if str(buildings_by_id.get(bid, {}).get("type", "")) != "corporate_office"
            ]
            habitat["buildings"] = kept
            for bid in kept:
                keep_building_ids.add(bid)

        for habitat in habitats:
            if not isinstance(habitat, dict):
                continue
            if str(habitat.get("type", "habitat")) != "habitat":
                for bid in habitat.get("buildings", []):
                    keep_building_ids.add(str(bid))

        stripped_buildings = [
            building
            for building in copy.deepcopy(buildings)
            if isinstance(building, dict)
            and (
                str(building.get("type", "")) != "corporate_office"
                or str(building.get("id", "")) in keep_building_ids
            )
        ]

        planned = plan_placements(
            stripped_habitats,
            stripped_buildings,
            sectors,
            presence,
            corporations,
        )
        self.assertGreater(len(planned), 0)

        by_habitat: dict[str, list[str]] = {}
        for entry in planned:
            habitat_id = str(entry["habitat_id"])
            corp_id = str(entry["corporation_id"])
            by_habitat.setdefault(habitat_id, []).append(corp_id)

        for habitat in stripped_habitats:
            if not isinstance(habitat, dict):
                continue
            if str(habitat.get("type", "habitat")) != "habitat":
                continue
            habitat_id = str(habitat.get("id", ""))
            sector_id = str(habitat.get("sector_id", ""))
            listed = [str(item) for item in habitat.get("buildings", [])]
            has_peace = any(
                str(buildings_by_id.get(bid, {}).get("type", "")) == "peacekeeping"
                for bid in listed
            )
            if has_peace:
                self.assertNotIn(habitat_id, by_habitat)
                continue
            row = presence.get(sector_id, {})
            if not isinstance(row, dict) or not row:
                continue
            sector = sectors_by_id.get(sector_id, {})
            pop = float(
                sector.get(
                    "population_billions",
                    habitat.get("population_billions", 0.01),
                )
            )
            want = office_count_for_population(pop)
            corps = by_habitat.get(habitat_id, [])
            self.assertEqual(
                len(corps),
                want,
                msg=f"{habitat_id}: expected {want} offices, got {len(corps)}",
            )
            self.assertEqual(len(corps), len(set(corps)), msg=f"{habitat_id}: duplicate corp")

        office_counts = tally_office_counts(stripped_buildings)
        for entry in planned:
            corp_id = str(entry["corporation_id"])
            office_counts[corp_id] = office_counts.get(corp_id, 0) + 1
        values = list(office_counts.values())
        self.assertGreaterEqual(min(values), 1)
        ## Presence spans about 10×; balance keeps desk counts in a similar band.
        self.assertLessEqual(max(values) / min(values), 15.0)

    def test_live_catalog_minor_habitats_have_offices(self) -> None:
        habitats = load_array(ROOT / "data" / "catalog" / "habitats.json")
        buildings = index_by_id(load_array(ROOT / "data" / "catalog" / "buildings.json"))
        empty = 0
        for habitat in habitats:
            if not isinstance(habitat, dict):
                continue
            if str(habitat.get("type", "habitat")) != "habitat":
                continue
            office_ids = [
                str(bid)
                for bid in habitat.get("buildings", [])
                if str(buildings.get(str(bid), {}).get("type", "")) == "corporate_office"
            ]
            if not office_ids:
                empty += 1
            corps = [
                str(buildings[bid].get("corporation_id", ""))
                for bid in office_ids
                if bid in buildings
            ]
            self.assertEqual(len(corps), len(set(corps)), msg=habitat.get("id"))
        self.assertEqual(empty, 0)

        counts = Counter(
            str(building.get("corporation_id", ""))
            for building in buildings.values()
            if building.get("type") == "corporate_office"
        )
        self.assertGreaterEqual(min(counts.values()), 1)
        self.assertLessEqual(max(counts.values()) / min(counts.values()), 15.0)


if __name__ == "__main__":
    unittest.main()
