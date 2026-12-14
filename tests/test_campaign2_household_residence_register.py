from __future__ import annotations

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REGISTER_PATH = ROOT / "data/campaign/campaign2_household_residences.json"
PROFILE_PATH = ROOT / "data/characters/campaign2_named_npc_profiles.json"
LEGACY_ROSTER_PATH = ROOT / "data/characters/legacy_named_npcs.json"
SETTLEMENT_LAYOUTS_PATH = ROOT / "data/world/campaign2_settlement_layouts.json"

SILVERHART_HOME_ASSIGNMENTS = {
    "osric_fenn_human_male": ("silverhart_outlying_house_1", "outlyingSpecs[0]"),
    "greta_aldwyn_human_female": ("silverhart_outlying_house_2", "outlyingSpecs[1]"),
    "tomlin_reed_human_male": ("silverhart_outlying_house_3", "outlyingSpecs[2]"),
}


class Campaign2HouseholdResidenceRegisterTests(unittest.TestCase):
    def test_register_contains_only_explicitly_authored_residents(self):
        data = json.loads(REGISTER_PATH.read_text(encoding="utf-8"))
        profiles = json.loads(PROFILE_PATH.read_text(encoding="utf-8"))["characters"]
        legacy_roster = json.loads(LEGACY_ROSTER_PATH.read_text(encoding="utf-8"))["named_npcs"]
        resident_sources = {
            profile["id"]: profile["source"]
            for profile in profiles
            if "resident" in profile.get("source", "")
        }
        resident_sources.update({
            npc["id"]: npc["residence_evidence"]
            for npc in legacy_roster
            if npc.get("residence_evidence")
        })
        self.assertEqual(data["schema_version"], 1)
        self.assertEqual(data["scope"], "campaign2")
        self.assertEqual(data["policy"]["no_plausible_home_status"], "todo_build_home")
        self.assertTrue(data["policy"]["children_supported"])
        self.assertFalse(data["policy"]["children_currently_authored"])
        self.assertEqual(data["households"], [])
        self.assertEqual(data["relationships"], [])
        self.assertEqual(len(data["residents"]), 25)
        resident_ids = [row["character_id"] for row in data["residents"]]
        self.assertEqual(len(resident_ids), len(set(resident_ids)))
        self.assertEqual(set(resident_ids), set(resident_sources))
        for resident in data["residents"]:
            character_id = resident["character_id"]
            self.assertEqual(resident["provenance"], resident_sources[character_id])
            if character_id in SILVERHART_HOME_ASSIGNMENTS:
                self.assertEqual(resident["housing_status"], "housed")
                self.assertEqual(resident["home_id"], SILVERHART_HOME_ASSIGNMENTS[character_id][0])
                self.assertNotIn("household_id", resident)
                self.assertNotIn("bed_id", resident)
                self.assertIn("No household membership or bed is inferred", resident["note"])
            else:
                self.assertEqual(resident["housing_status"], "todo_build_home")
                self.assertNotIn("home_id", resident)

    def test_silverhart_home_assignments_resolve_to_authored_house_buildings(self):
        layouts = json.loads(SETTLEMENT_LAYOUTS_PATH.read_text(encoding="utf-8"))
        buildings = {
            building["id"]: building
            for settlement in layouts["settlements"]
            for building in settlement.get("buildings", [])
        }
        self.assertEqual(len(SILVERHART_HOME_ASSIGNMENTS), 3)
        for home_id, source_suffix in SILVERHART_HOME_ASSIGNMENTS.values():
            self.assertIn(home_id, buildings)
            self.assertEqual(buildings[home_id]["kind"], "house")
            self.assertEqual(
                buildings[home_id]["source"],
                f"Hex-crpg/campaign2World.js:buildSilverhartPalace {source_suffix}",
            )

    def test_contract_documents_future_child_and_no_fabricated_assignments(self):
        document = (ROOT / "docs/campaign2_household_residence_register.md").read_text(encoding="utf-8")
        self.assertIn('housing_status: "todo_build_home"', document)
        self.assertIn("life_stage", document)
        self.assertIn("adult", document)
        self.assertIn("child", document)
        self.assertIn("provenance", document)
        self.assertIn("25", document)
        self.assertIn("currently has no authored child NPCs", document)
        self.assertIn("- No child NPCs are added.", document)


if __name__ == "__main__":
    unittest.main()
