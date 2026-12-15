"""Pure helpers for Ara garment fitting. Kept Blender-independent for unit tests."""
from __future__ import annotations

import hashlib
import json
from typing import Iterable, Mapping, Sequence

BODY_PARAMETER_ALIASES = {
    "muscle": ("muscle", "muscularity", "musclemass", "bodymuscle"),
    "weight": ("weight", "bodyweight", "fat", "bodyfat", "adiposity"),
    "height": ("height", "bodyheight", "stature"),
    "proportions": ("proportion", "proportions", "bodyproportion"),
    "breasts": ("breast", "breasts", "breastsize", "bust", "bustsize", "chestsize"),
    "legs": ("legs", "legsize", "thigh", "thighsize", "calf", "calfsize"),
}


def normalize_name(value: str) -> str:
    return "".join(character for character in str(value).lower() if character.isalnum())


def body_parameter_for_shape_key(name: str) -> str | None:
    normalized = normalize_name(name)
    for parameter, aliases in BODY_PARAMETER_ALIASES.items():
        if any(normalized == alias or normalized.endswith(alias) for alias in aliases):
            return parameter
    return None


def barycentric_coordinates(point, a, b, c, epsilon: float = 1e-12):
    """Return barycentric weights for point projected onto triangle ABC."""
    v0 = tuple(b[i] - a[i] for i in range(3))
    v1 = tuple(c[i] - a[i] for i in range(3))
    v2 = tuple(point[i] - a[i] for i in range(3))
    dot00 = sum(value * value for value in v0)
    dot01 = sum(v0[i] * v1[i] for i in range(3))
    dot11 = sum(value * value for value in v1)
    dot20 = sum(v2[i] * v0[i] for i in range(3))
    dot21 = sum(v2[i] * v1[i] for i in range(3))
    denominator = dot00 * dot11 - dot01 * dot01
    if abs(denominator) <= epsilon:
        raise ValueError("Cannot bind to a degenerate body triangle")
    v = (dot11 * dot20 - dot01 * dot21) / denominator
    w = (dot00 * dot21 - dot01 * dot20) / denominator
    u = 1.0 - v - w
    return (u, v, w)


def blend_vertex_weights(
    vertex_weights: Sequence[Mapping[str, float]],
    barycentric: Sequence[float],
    supported_bones: Iterable[str],
    epsilon: float = 1e-8,
) -> dict[str, float]:
    """Barycentrically blend three source vertices' skin weights and normalise."""
    result: dict[str, float] = {}
    for source_weights, factor in zip(vertex_weights, barycentric):
        for bone, weight in source_weights.items():
            if bone in supported_bones and weight > 0.0:
                result[bone] = result.get(bone, 0.0) + float(weight) * float(factor)
    result = {bone: weight for bone, weight in result.items() if weight > epsilon}
    total = sum(result.values())
    if total <= epsilon:
        raise ValueError("Bound body triangle has no transferable supported skin weights")
    return {bone: weight / total for bone, weight in result.items()}


def correct_surface_clearance(position, closest, normal, clearance: float):
    """Move a point outward only when its signed normal clearance is too small."""
    signed = sum((position[i] - closest[i]) * normal[i] for i in range(3))
    correction = max(0.0, float(clearance) - signed)
    fitted = tuple(position[i] + normal[i] * correction for i in range(3))
    return fitted, signed, correction


def skeleton_signature(bones: Sequence[tuple[str, str, Sequence[float]]]) -> str:
    """Stable hash of ordered bone names, parents and flattened rest matrices."""
    payload = [
        {
            "name": name,
            "parent": parent,
            "rest": [round(float(value), 6) for value in matrix],
        }
        for name, parent, matrix in bones
    ]
    encoded = json.dumps(payload, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(encoded).hexdigest()
