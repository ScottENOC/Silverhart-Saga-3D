"""Pouch-support shape for adult male anatomy (pure Python, no bpy).

Blender axes: Z up, character faces -Y. The map applies a moderate support shape while preserving the attachment edge. Garment clearance is handled by the briefs pouch geometry, not by aggressively deforming anatomy.
"""

DEPTH_SQUASH = 0.32
LIFT = 0.18
SPREAD = 0.06
FALLOFF = 0.35


def _smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def supported_positions(points):
    """points: [(x, y, z)] rest positions of genital vertices. Returns the same order."""
    if not points:
        return []
    back = max(p[1] for p in points)
    depth = max(back - min(p[1] for p in points), 1e-9)
    top = max(p[2] for p in points)
    centre_x = sum(p[0] for p in points) / len(points)
    out = []
    for x, y, z in points:
        w = _smooth((back - y) / (depth * FALLOFF))
        out.append((
            centre_x + (x - centre_x) * (1.0 + SPREAD * w),
            back + (y - back) * (1.0 - DEPTH_SQUASH * w),
            top + (z - top) * (1.0 - LIFT * w),
        ))
    return out
