import json
import tempfile
import unittest
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools" / "ara_native"))

from prepare_ara_morph_profiles import BODY_MODIFIERS, SCALAR_PARAMETERS, prepare_profiles


class PrepareAraMorphProfilesTests(unittest.TestCase):
    def test_generates_neutral_base_and_two_variants_per_body_parameter(self):
        source = {
            "kind": "ara-character",
            "params": {
                "name": "Wren",
                "gender": 0,
                "muscle": 0.7,
                "weight": 0.35,
                "height": 0.55,
                "proportions": 0.82,
                "breastSize": 0.86,
                "breastFirmness": 0.6,
                "modifiers": {"hip/hip-scale-horiz": 0.2},
                "hair": "braid01",
            },
            "character_details": {"piercings": ["nipple_left"]},
        }
        with tempfile.TemporaryDirectory() as temporary:
            source_path = Path(temporary) / "source.json"
            output_dir = Path(temporary) / "out"
            source_path.write_text(json.dumps(source), encoding="utf-8")
            manifest = prepare_profiles(source_path, output_dir)

            self.assertEqual(len(manifest["variants"]), 2 * (len(SCALAR_PARAMETERS) + len(BODY_MODIFIERS)))
            base = json.loads(Path(manifest["base_profile"]).read_text(encoding="utf-8"))
            self.assertEqual(base["params"]["age"], 0.5)
            self.assertEqual(base["params"]["muscle"], 0.5)
            self.assertEqual(base["params"]["breastSize"], 0.5)
            self.assertEqual(base["params"]["breastFirmness"], 0.55)
            self.assertTrue(all(value == 0.0 for value in base["params"]["modifiers"].values()))
            self.assertNotIn("character_details", base)

            by_name = {item["name"]: item for item in manifest["variants"]}
            low = json.loads(Path(by_name["ara_mod_hip_hip_scale_horiz_low"]["profile_path"]).read_text(encoding="utf-8"))
            high = json.loads(Path(by_name["ara_mod_hip_hip_scale_horiz_high"]["profile_path"]).read_text(encoding="utf-8"))
            self.assertEqual(low["params"]["modifiers"]["hip/hip-scale-horiz"], -1.0)
            self.assertEqual(high["params"]["modifiers"]["hip/hip-scale-horiz"], 1.0)
            self.assertEqual(low["params"]["modifiers"]["buttocks/buttocks-volume"], 0.0)
            self.assertEqual(high["params"]["muscle"], 0.5)

    def test_rejects_male_source_profile(self):
        with tempfile.TemporaryDirectory() as temporary:
            source_path = Path(temporary) / "source.json"
            source_path.write_text(json.dumps({"params": {"gender": 1}}), encoding="utf-8")
            with self.assertRaises(ValueError):
                prepare_profiles(source_path, Path(temporary) / "out")


if __name__ == "__main__":
    unittest.main()
