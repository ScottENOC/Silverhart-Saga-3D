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

HOLLOWMERE_HOME_ASSIGNMENTS = {
    "elder_marta_wynfield_human_female": ("hollowmere_elder_marta_house", "houseRegion"),
    "mira_ashbrook_human_female": ("hollowmere_mira_ashbrook_house", "miraHouseRegion"),
    "oskar_vinn_human_male": ("hollowmere_oskar_vinn_house", "oskarHouseRegion"),
}

MILLBROOK_HOME_ASSIGNMENTS = {
    "millbrook_iven_noll": ("millbrook_home_1", "millbrook_noll_household"),
    "millbrook_rilla_noll": ("millbrook_home_1", "millbrook_noll_household"),
    "millbrook_tom_ewer": ("millbrook_home_3", "millbrook_ewer_household"),
    "millbrook_mae_ewer": ("millbrook_home_3", "millbrook_ewer_household"),
    "millbrook_elsin_ward": ("millbrook_home_5", "millbrook_elsin_ward_household"),
    "millbrook_pate_durn": ("millbrook_home_6", "millbrook_durn_household"),
    "millbrook_sella_durn": ("millbrook_home_6", "millbrook_durn_household"),
    "millbrook_nim_orrel": ("millbrook_home_8", "millbrook_nim_orrel_household"),
}

MILLBROOK_HOUSEHOLDS = {
    "millbrook_noll_household": {"home_id": "millbrook_home_1", "resident_ids": {"millbrook_iven_noll", "millbrook_rilla_noll"}},
    "millbrook_ewer_household": {"home_id": "millbrook_home_3", "resident_ids": {"millbrook_tom_ewer", "millbrook_mae_ewer"}},
    "millbrook_durn_household": {"home_id": "millbrook_home_6", "resident_ids": {"millbrook_pate_durn", "millbrook_sella_durn"}},
    "millbrook_elsin_ward_household": {"home_id": "millbrook_home_5", "resident_ids": {"millbrook_elsin_ward"}},
    "millbrook_nim_orrel_household": {"home_id": "millbrook_home_8", "resident_ids": {"millbrook_nim_orrel"}},
}

MILLBROOK_RESIDENT_SOURCES = {
    "millbrook_iven_noll": "Hex-crpg/millbrookContent.js:millbrook_home_1 resident (dialogue ID: millbrook_iven)",
    "millbrook_rilla_noll": "Hex-crpg/millbrookContent.js:millbrook-home-2 resident (dialogue ID: millbrook_rilla)",
    "millbrook_tom_ewer": "Hex-crpg/millbrookContent.js:millbrook_home_3 resident (dialogue ID: millbrook_tom)",
    "millbrook_mae_ewer": "Hex-crpg/millbrookContent.js:millbrook-home-4 resident (dialogue ID: millbrook_mae)",
    "millbrook_elsin_ward": "Hex-crpg/millbrookContent.js:millbrook_home_5 resident (dialogue ID: millbrook_elsin)",
    "millbrook_pate_durn": "Hex-crpg/millbrookContent.js:millbrook_home_6 resident (dialogue ID: millbrook_pate)",
    "millbrook_sella_durn": "Hex-crpg/millbrookContent.js:millbrook-home-7 resident (dialogue ID: millbrook_sella)",
    "millbrook_nim_orrel": "Hex-crpg/millbrookContent.js:millbrook_home_8 resident (dialogue ID: millbrook_nim)",
    "petra_hollis": "Hex-crpg/millbrookExpansion.js:explicitly preserves Petra Hollis's existing house; Hex-crpg/campaign2World.js:buildMillbrook",
}

HOLLOWMERE_RESIDENT_SOURCES = {
    "elder_marta_wynfield_human_female": "Hex-crpg/campaign2Content.js:campaign2Elder; campaign2World.js:setupVillageScene houseRegion; gameEngine.js:getNpcSchedules (home at {q:0,r:-12} overnight)",
    "mira_ashbrook_human_female": "Hex-crpg/campaign2World.js:setupVillageScene miraHouseRegion; gameEngine.js:getNpcSchedules (home at {q:12,r:9} overnight)",
    "oskar_vinn_human_male": "Hex-crpg/campaign2World.js:setupVillageScene oskarHouseRegion; gameEngine.js:getNpcSchedules (home at {q:-6,r:9} overnight)",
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
        resident_sources.update(HOLLOWMERE_RESIDENT_SOURCES)
        resident_sources.update(MILLBROOK_RESIDENT_SOURCES)
        self.assertEqual(data["schema_version"], 1)
        self.assertEqual(data["scope"], "campaign2")
        self.assertEqual(data["policy"]["no_plausible_home_status"], "todo_build_home")
        self.assertTrue(data["policy"]["children_supported"])
        self.assertFalse(data["policy"]["children_currently_authored"])
        self.assertEqual({row["id"] for row in data["households"]}, set(MILLBROOK_HOUSEHOLDS))
        self.assertEqual(data["relationships"], [])
        self.assertEqual(len(data["residents"]), 29)
        resident_ids = [row["character_id"] for row in data["residents"]]
        self.assertEqual(len(resident_ids), len(set(resident_ids)))
        self.assertEqual(set(resident_ids), set(resident_sources))
        for resident in data["residents"]:
            character_id = resident["character_id"]
            self.assertEqual(resident["provenance"], resident_sources[character_id])
            if character_id == "petra_hollis":
                self.assertEqual(resident["housing_status"], "housed")
                self.assertEqual(resident["home_id"], "millbrook_house")
                self.assertNotIn("household_id", resident)
                self.assertNotIn("bed_id", resident)
            elif character_id in SILVERHART_HOME_ASSIGNMENTS or character_id in HOLLOWMERE_HOME_ASSIGNMENTS or character_id in MILLBROOK_HOME_ASSIGNMENTS:
                assignments = SILVERHART_HOME_ASSIGNMENTS if character_id in SILVERHART_HOME_ASSIGNMENTS else (HOLLOWMERE_HOME_ASSIGNMENTS if character_id in HOLLOWMERE_HOME_ASSIGNMENTS else MILLBROOK_HOME_ASSIGNMENTS)
                self.assertEqual(resident["housing_status"], "housed")
                self.assertEqual(resident["home_id"], assignments[character_id][0])
                if character_id in MILLBROOK_HOME_ASSIGNMENTS:
                    self.assertEqual(resident["household_id"], MILLBROOK_HOME_ASSIGNMENTS[character_id][1])
                    self.assertNotIn("bed_id", resident)
                    self.assertIn("Co-residence does not assert a family", resident["note"])
                else:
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


    def test_hollowmere_homes_resolve_to_source_authored_house_buildings(self):
        layouts = json.loads(SETTLEMENT_LAYOUTS_PATH.read_text(encoding="utf-8"))
        hollowmere = next(row for row in layouts["settlements"] if row["id"] == "hollowmere")
        self.assertEqual(hollowmere["location_id"], "hollowmere")
        self.assertEqual(hollowmere["source_builder"], "Hex-crpg/campaign2World.js:setupVillageScene")
        buildings = {row["id"]: row for row in hollowmere["buildings"]}
        expected = {
            "hollowmere_elder_marta_house": ({"q": 0, "r": -12}, {"q": 0, "r": -10}, "houseRegion"),
            "hollowmere_mira_ashbrook_house": ({"q": 12, "r": 9}, {"q": 10, "r": 9}, "miraHouseRegion"),
            "hollowmere_oskar_vinn_house": ({"q": -6, "r": 9}, {"q": -4, "r": 9}, "oskarHouseRegion"),
        }
        for building_id, (centre, door, source_name) in expected.items():
            building = buildings[building_id]
            self.assertEqual(building["kind"], "house")
            self.assertEqual(building["center"], centre)
            self.assertEqual(building["door"], door)
            self.assertFalse(building["render_shell"])
            self.assertIn(f"setupVillageScene {source_name}", building["source"])
        self.assertEqual(len(buildings), 3)
        expected_sources = {
            "elder_marta_wynfield_human_female": "Hex-crpg/campaign2World.js:setupVillageScene houseRegion; carveBuilding(0,-12,3,2)",
            "mira_ashbrook_human_female": "Hex-crpg/campaign2World.js:setupVillageScene miraHouseRegion; carveBuilding(12,9,2,2)",
            "oskar_vinn_human_male": "Hex-crpg/campaign2World.js:setupVillageScene oskarHouseRegion; carveBuilding(-6,9,2,2)",
        }
        for character_id, (home_id, _source_name) in HOLLOWMERE_HOME_ASSIGNMENTS.items():
            self.assertEqual(buildings[home_id]["source"], expected_sources[character_id])

    def test_millbrook_resident_cottages_resolve_to_real_map_homes(self):
        register = json.loads(REGISTER_PATH.read_text(encoding="utf-8"))
        layouts = json.loads(SETTLEMENT_LAYOUTS_PATH.read_text(encoding="utf-8"))
        millbrook = next(row for row in layouts["settlements"] if row["id"] == "millbrook")
        buildings = {row["id"]: row for row in millbrook["buildings"]}
        residents = {row["character_id"]: row for row in register["residents"]}
        households = {row["id"]: row for row in register["households"]}

        self.assertIn("millbrook_house", buildings)
        self.assertEqual(buildings["millbrook_house"]["kind"], "house")
        self.assertEqual(buildings["millbrook_house"]["center"], {"q": 1, "r": -366})
        self.assertEqual(residents["petra_hollis"]["home_id"], "millbrook_house")

        expected_homes = {
            "millbrook_home_1": ({"q": -9, "r": -374}, {"q": -7, "r": -373}),
            "millbrook_home_3": ({"q": 7, "r": -375}, {"q": 6, "r": -372}),
            "millbrook_home_5": ({"q": 14, "r": -360}, {"q": 12, "r": -360}),
            "millbrook_home_6": ({"q": 9, "r": -353}, {"q": 7, "r": -354}),
            "millbrook_home_8": ({"q": -10, "r": -356}, {"q": -8, "r": -357}),
        }
        for home_id, (centre, door) in expected_homes.items():
            self.assertIn(home_id, buildings)
            self.assertEqual(buildings[home_id]["kind"], "house")
            self.assertEqual(buildings[home_id]["center"], centre)
            self.assertEqual(buildings[home_id]["door"], door)
            expected_sources = {
                "millbrook_home_1": "Hex-crpg/millbrookExpansion.js:expand home-1",
                "millbrook_home_3": "Hex-crpg/millbrookExpansion.js:expand home-3",
                "millbrook_home_5": "Hex-crpg/millbrookExpansion.js:expand home-5",
                "millbrook_home_6": "Hex-crpg/millbrookExpansion.js:expand home-6",
                "millbrook_home_8": "Hex-crpg/millbrookExpansion.js:expand home-8",
            }
            self.assertEqual(buildings[home_id]["source"], expected_sources[home_id])
        self.assertEqual(len(expected_homes), 5)

        for character_id, (home_id, household_id) in MILLBROOK_HOME_ASSIGNMENTS.items():
            self.assertEqual(residents[character_id]["housing_status"], "housed")
            self.assertEqual(residents[character_id]["home_id"], home_id)
            self.assertEqual(residents[character_id]["household_id"], household_id)
            self.assertIn(home_id, buildings)
        for household_id, expected in MILLBROOK_HOUSEHOLDS.items():
            self.assertEqual(households[household_id]["home_id"], expected["home_id"])
            self.assertEqual(set(households[household_id]["resident_ids"]), expected["resident_ids"])

        self.assertEqual(register["vacant_dwellings"], [])
        self.assertEqual(len(MILLBROOK_HOME_ASSIGNMENTS), 8)
        self.assertEqual(len(MILLBROOK_HOUSEHOLDS), 5)
        self.assertIn("adds five source-positioned cottages", register["millbrook_dwelling_note"])

    def test_contract_documents_future_child_and_no_fabricated_assignments(self):
        document = (ROOT / "docs/campaign2_household_residence_register.md").read_text(encoding="utf-8")
        self.assertIn('housing_status: "todo_build_home"', document)
        self.assertIn("life_stage", document)
        self.assertIn("adult", document)
        self.assertIn("child", document)
        self.assertIn("provenance", document)
        self.assertIn("29", document)
        self.assertIn("five source-positioned cottages", document)
        self.assertIn("currently has no authored child NPCs", document)
        self.assertIn("- No child NPCs are added.", document)


if __name__ == "__main__":
    unittest.main()
