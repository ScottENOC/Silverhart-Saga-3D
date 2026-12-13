import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools" / "blender"))
from male_support_morph import supported_positions


class SupportMorphTest(unittest.TestCase):
    def test_squashes_and_lifts_without_moving_the_attachment(self):
        points = [(0.0, 0.0, 1.0), (0.0, -0.06, 0.92), (0.0, -0.03, 0.90)]
        moved = supported_positions(points)
        self.assertEqual(moved[0], points[0])
        self.assertGreater(moved[1][1], points[1][1])
        self.assertGreater(moved[1][2], points[1][2])

    def test_support_shape_remains_moderate(self):
        points = [(0.0, 0.0, 1.0), (0.0, -0.06, 0.92), (0.0, -0.03, 0.90)]
        moved = supported_positions(points)
        original_depth = max(p[1] for p in points) - min(p[1] for p in points)
        supported_depth = max(p[1] for p in moved) - min(p[1] for p in moved)
        self.assertGreater(supported_depth, original_depth * 0.55)
        self.assertLess(supported_depth, original_depth)

    def test_depth_order_is_preserved(self):
        moved = supported_positions([(0.0, -0.001 * i, 1.0) for i in range(61)])
        depths = [p[1] for p in moved]
        self.assertEqual(depths, sorted(depths, reverse=True))


if __name__ == "__main__":
    unittest.main()
