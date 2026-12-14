from __future__ import annotations

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REGISTER_PATH = ROOT / "data/campaign/campaign2_household_residences.json"
PROFILE_PATH = ROOT / "data/characters/campaign2_named_npc_profiles.json"


class Campaign2HouseholdResidenceRegisterTests(unittest.TestCase):
    def test_register_contains_only_explicitly_authored_residents(self):
        data = json.loads(REGISTER_PATH.read_text(encoding="utf-8"))
        profiles = json.loads(PROFILE_PATH.read_text(encoding="utf-8"))["characters"]
        resident_sources = {
            profile["id"]: profile["source"]
            for profile in profiles
            if "resident" in profile.get("source", "")
        }
        self.assertEqual(data["schema_version"], 1)
        self.assertEqual(data["scope"], "campaign2")
        self.assertEqual(data["policy"]["no_plausible_home_status"], "todo_build_home")
        self.assertTrue(data["policy"]["children_supported"])
        self.assertFalse(data["policy"]["children_currently_authored"])
        self.assertEqual(data["households"], [])
        self.assertEqual(data["relationships"], [])
        self.assertEqual(len(data["residents"]), 22)
        resident_ids = [row["character_id"] for row in data["residents"]]
        self.assertEqual(len(resident_ids), len(set(resident_ids)))
        self.assertEqual(set(resident_ids), set(resident_sources))
        for resident in data["residents"]:
            self.assertEqual(resident["housing_status"], "todo_build_home")
            self.assertNotIn("home_id", resident)
            self.assertEqual(resident["provenance"], resident_sources[resident["character_id"]])

    def test_contract_documents_future_child_and_no_fabricated_assignments(self):
        document = (ROOT / "docs/campaign2_household_residence_register.md").read_text(encoding="utf-8")
        self.assertIn('housing_status: "todo_build_home"', document)
        self.assertIn("life_stage", document)
        self.assertIn("adult", document)
        self.assertIn("child", document)
        self.assertIn("provenance", document)
        self.assertIn("22", document)
        self.assertIn("currently has no authored child NPCs", document)
        self.assertIn("- No child NPCs are added.", document)


if __name__ == "__main__":
    unittest.main()
