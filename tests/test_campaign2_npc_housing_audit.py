from __future__ import annotations

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from campaign2_npc_housing_audit import audit_data, build_report  # noqa: E402


class Campaign2NpcHousingAuditTests(unittest.TestCase):
    def test_current_authored_inventory_and_save_boundary(self):
        report = build_report(ROOT)
        self.assertTrue(report["ok"], report["errors"])
        summary = report["summary"]
        self.assertEqual(summary["settlement_npc_rows"], 68)
        self.assertEqual(summary["multistory_actor_rows"], 23)
        self.assertEqual(summary["campaign_actor_rows"], 3)
        self.assertEqual(summary["placement_actor_rows"], 94)
        self.assertEqual(summary["unique_placement_actor_ids"], 83)
        self.assertEqual(summary["cross_source_actor_overlap_count"], 11)
        self.assertEqual(summary["bed_object_count"], 12)
        self.assertEqual(summary["nominal_sleeping_places"], 16)
        self.assertEqual(summary["emberlode_bunkhouse_sleeping_places"], 8)
        self.assertEqual(summary["authored_home_assignment_rows"], 15)
        self.assertEqual(summary["authored_household_assignment_rows"], 8)
        self.assertEqual(summary["authored_family_relationship_record_rows"], 0)
        self.assertEqual(summary["authored_placement_schedule_record_rows"], 0)
        self.assertEqual(summary["authored_bed_assignment_rows"], 0)
        self.assertEqual(summary["residence_register_resident_rows"], 29)
        self.assertEqual(summary["resident_home_assignment_rows"], 15)
        self.assertEqual(summary["resident_household_assignment_rows"], 8)
        self.assertEqual(summary["resident_todo_home_rows"], 14)
        self.assertEqual(summary["household_definition_rows"], 5)
        self.assertEqual(summary["vacant_dwellings_rows"], 0)
        self.assertEqual(summary["resident_runtime_definition_rows"], 26)
        self.assertEqual(summary["resident_legacy_only_rows"], 3)
        self.assertEqual(summary["resident_missing_definition_rows"], 0)
        self.assertEqual(summary["resident_world_placement_rows"], 4)
        self.assertEqual(summary["resident_missing_world_placement_rows"], 25)
        self.assertEqual(summary["resident_profile_only_unplaced_rows"], 22)
        self.assertEqual(summary["resident_legacy_only_unplaced_rows"], 3)
        persistence = report["persistence_boundary"]
        self.assertEqual(persistence["save_schema_version"], 2)
        self.assertFalse(persistence["save_schema_changed"])
        self.assertEqual(persistence["snapshot_section"], "campaign_dwellings")
        self.assertEqual(persistence["simulation_owner"], "WorldSimulation.campaign_dwellings")
        self.assertIn("residents", persistence["existing_persisted_fields"])
        self.assertIn("resident_schedule_for", persistence["schedule_model"])
        self.assertIn("Do not create a parallel", persistence["reason"])

    def test_existing_dwelling_residents_remain_on_the_authoritative_save_path(self):
        dwelling = (ROOT / "scripts/simulation/campaign_dwelling_state.gd").read_text(encoding="utf-8")
        builder = (ROOT / "scripts/campaign/campaign_simulation_snapshot_builder.gd").read_text(encoding="utf-8")
        restorer = (ROOT / "scripts/campaign/campaign_simulation_snapshot_restorer.gd").read_text(encoding="utf-8")
        schema = (ROOT / "scripts/save/campaign_save_schema.gd").read_text(encoding="utf-8")
        dwelling_test = (ROOT / "tests/test_campaign_dwelling_state.gd").read_text(encoding="utf-8")

        self.assertIn("var residents: Dictionary", dwelling)
        self.assertIn('"residents": residents.duplicate(true)', dwelling)
        self.assertIn("func resident_schedule_for(", dwelling)
        self.assertIn("var saved_residents: Variant = data.get(\"residents\", {})", dwelling)
        self.assertIn('"campaign_dwellings": simulation.campaign_dwellings.to_dict()', builder)
        self.assertIn("simulation.campaign_dwellings.from_dict(saved_dwellings)", restorer)
        self.assertIn('"campaign_dwellings"', schema)
        self.assertIn("restored.from_dict(state.to_dict())", dwelling_test)
        self.assertIn("resident schedules should round-trip", dwelling_test)

    def _fixture(self, settlement_npcs=None, interior_actors=None, beds=None):
        return (
            {
                "settlements": [{
                    "id": "test_town",
                    "buildings": [{"id": "test_house"}],
                    "npcs": settlement_npcs or [],
                }]
            },
            {
                "locations": [{
                    "id": "test_house",
                    "floors": [{
                        "floor": 0,
                        "actors": interior_actors or [],
                        "tile_objects": beds or [],
                    }]
                }]
            },
            {"placements": []},
        )


    def test_residence_register_rejects_unknown_home_building(self):
        data = self._fixture()
        residence = {
            "residents": [{
                "character_id": "npc_one",
                "housing_status": "housed",
                "home_id": "missing_house",
            }],
            "households": [],
            "vacant_dwellings": [],
        }
        report = audit_data(*data, residence)
        self.assertFalse(report["ok"])
        self.assertTrue(any("unknown home_id missing_house" in error for error in report["errors"]))

    def test_residence_household_membership_must_match_home(self):
        data = self._fixture()
        data[0]["settlements"][0]["buildings"].append({"id": "test_other_house"})
        residence = {
            "residents": [{
                "character_id": "npc_one",
                "housing_status": "housed",
                "home_id": "test_house",
                "household_id": "household_one",
            }],
            "households": [{
                "id": "household_one",
                "home_id": "test_other_house",
                "resident_ids": ["npc_one"],
            }],
            "vacant_dwellings": [],
        }
        report = audit_data(*data, residence)
        self.assertFalse(report["ok"])
        self.assertTrue(any("different home_ids" in error for error in report["errors"]))

    def test_duplicate_actor_id_within_one_placement_source_fails(self):
        npc = {"id": "npc_one", "name": "NPC One"}
        data = self._fixture(settlement_npcs=[npc, npc.copy()])
        report = audit_data(*data)
        self.assertFalse(report["ok"])
        self.assertTrue(any("duplicates actor id npc_one" in error for error in report["errors"]))

    def test_same_actor_can_appear_in_two_sources_when_identity_matches(self):
        actor = {"id": "npc_one", "name": "NPC One"}
        data = self._fixture(settlement_npcs=[actor], interior_actors=[actor.copy()])
        report = audit_data(*data)
        self.assertTrue(report["ok"], report["errors"])
        self.assertEqual(report["summary"]["unique_placement_actor_ids"], 1)
        self.assertEqual(report["summary"]["cross_source_actor_overlap_count"], 1)

    def test_conflicting_names_for_same_stable_actor_id_fail(self):
        data = self._fixture(
            settlement_npcs=[{"id": "npc_one", "name": "NPC One"}],
            interior_actors=[{"id": "npc_one", "name": "Different Person"}],
        )
        report = audit_data(*data)
        self.assertFalse(report["ok"])
        self.assertTrue(any("conflicting placement names" in error for error in report["errors"]))

    def test_unknown_home_building_fails(self):
        data = self._fixture(settlement_npcs=[{
            "id": "npc_one", "name": "NPC One", "home_id": "missing_house"
        }])
        report = audit_data(*data)
        self.assertFalse(report["ok"])
        self.assertTrue(any("unknown home_id missing_house" in error for error in report["errors"]))

    def test_unknown_bed_and_over_capacity_assignments_fail(self):
        bed = {"id": "single_bed", "type": "bed", "position": {"q": 0, "r": 0}}
        data = self._fixture(
            settlement_npcs=[
                {"id": "npc_one", "name": "NPC One", "bed_id": "single_bed"},
                {"id": "npc_two", "name": "NPC Two", "bed_id": "single_bed"},
            ],
            beds=[bed],
        )
        report = audit_data(*data)
        self.assertFalse(report["ok"])
        self.assertTrue(any("capacity is 1" in error for error in report["errors"]))

        data = self._fixture(settlement_npcs=[{
            "id": "npc_one", "name": "NPC One", "bed_id": "missing_bed"
        }])
        report = audit_data(*data)
        self.assertFalse(report["ok"])
        self.assertTrue(any("unknown bed id missing_bed" in error for error in report["errors"]))

    def test_unsupported_bed_type_fails(self):
        data = self._fixture(beds=[{
            "id": "odd_bed", "type": "bed", "bed_type": "triple",
            "position": {"q": 0, "r": 0},
        }])
        report = audit_data(*data)
        self.assertFalse(report["ok"])
        self.assertTrue(any("unsupported bed_type" in error for error in report["errors"]))


if __name__ == "__main__":
    unittest.main()
