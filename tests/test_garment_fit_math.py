import unittest
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools" / "blender" / "garment_fit"))

from fit_math import (
    barycentric_coordinates,
    blend_vertex_weights,
    body_parameter_for_shape_key,
    correct_surface_clearance,
    normalize_name,
    skeleton_signature,
)


class GarmentFitMathTests(unittest.TestCase):
    def test_barycentric_weights_on_triangle(self):
        weights = barycentric_coordinates((0.25, 0.25, 0.0), (0, 0, 0), (1, 0, 0), (0, 1, 0))
        self.assertAlmostEqual(sum(weights), 1.0)
        self.assertAlmostEqual(weights[0], 0.5)
        self.assertAlmostEqual(weights[1], 0.25)
        self.assertAlmostEqual(weights[2], 0.25)

    def test_degenerate_triangle_is_rejected(self):
        with self.assertRaises(ValueError):
            barycentric_coordinates((0, 0, 0), (0, 0, 0), (1, 0, 0), (2, 0, 0))

    def test_skin_weights_are_barycentrically_blended_and_normalised(self):
        result = blend_vertex_weights(
            [{"Hips": 1.0}, {"Hips": 0.5, "Spine": 0.5}, {"Spine": 1.0}],
            (0.25, 0.5, 0.25),
            {"Hips", "Spine"},
        )
        self.assertAlmostEqual(result["Hips"], 0.5)
        self.assertAlmostEqual(result["Spine"], 0.5)
        self.assertAlmostEqual(sum(result.values()), 1.0)

    def test_unsupported_bones_are_discarded(self):
        result = blend_vertex_weights(
            [{"Hips": 0.5, "Unknown": 0.5}] * 3,
            (1 / 3, 1 / 3, 1 / 3),
            {"Hips"},
        )
        self.assertEqual(result, {"Hips": 1.0})

    def test_empty_supported_weights_fail_closed(self):
        with self.assertRaises(ValueError):
            blend_vertex_weights([{}, {}, {}], (0.2, 0.3, 0.5), {"Hips"})

    def test_clearance_correction_only_moves_points_inward_or_too_close(self):
        fitted, signed, correction = correct_surface_clearance(
            (0.0, 0.0, -0.001), (0.0, 0.0, 0.0), (0.0, 0.0, 1.0), 0.0025
        )
        self.assertAlmostEqual(signed, -0.001)
        self.assertAlmostEqual(correction, 0.0035)
        self.assertAlmostEqual(fitted[2], 0.0025)

    def test_clearance_preserves_existing_garment_offset(self):
        fitted, signed, correction = correct_surface_clearance(
            (0.0, 0.0, 0.006), (0.0, 0.0, 0.0), (0.0, 0.0, 1.0), 0.0025
        )
        self.assertAlmostEqual(signed, 0.006)
        self.assertEqual(correction, 0.0)
        self.assertAlmostEqual(fitted[2], 0.006)

    def test_body_morph_aliases_match_runtime_parameters(self):
        self.assertEqual(body_parameter_for_shape_key("body_muscle"), "muscle")
        self.assertEqual(body_parameter_for_shape_key("BreastSize"), "breasts")
        self.assertEqual(body_parameter_for_shape_key("body_height"), "height")
        self.assertIsNone(body_parameter_for_shape_key("smile"))

    def test_normalise_shape_names(self):
        self.assertEqual(normalize_name("Body-Muscle Low"), "bodymusclelow")

    def test_skeleton_signature_is_stable_and_order_sensitive(self):
        first = [("Hips", "", [1.0, 0.0]), ("Spine", "Hips", [1.0, 0.0])]
        second = [("Hips", "", [1.0, 0.0]), ("Spine", "Hips", [1.0, 0.0])]
        changed = [("Spine", "Hips", [1.0, 0.0]), ("Hips", "", [1.0, 0.0])]
        self.assertEqual(skeleton_signature(first), skeleton_signature(second))
        self.assertNotEqual(skeleton_signature(first), skeleton_signature(changed))


if __name__ == "__main__":
    unittest.main()
