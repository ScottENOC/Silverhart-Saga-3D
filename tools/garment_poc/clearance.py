"""Clearance pass for a generated garment OBJ (Ara axes, metres).

1. Push every vertex out of the body (hole-capped surface) to a minimum gap.
2. Bridge narrow body features with a bounded, slope-limited lift over the cloth.
3. Weld coincident garment vertices for the computation so seams and gusset joins move together.

Usage: clearance.py GARMENT.obj BODY_SURFACE.json.gz [min_gap_m=0.0015] [tension=0.7]
Requires numpy, scipy, trimesh and rtree.
"""
import gzip
import json
import sys

import numpy as np
import trimesh
from scipy.spatial import cKDTree

from patch_surface_holes import cap_holes

SKIP = ("gusset", "trim", "seam", "piping", "string", "cord")


def clear(obj_path, surface_path, min_gap=0.0015, reach=None, max_lift=None,
          slope=0.35, iters=10, smooth_iters=None, smooth_lambda=0.4, tension=0.7):
    tension = min(1.0, max(0.0, float(tension)))
    reach = 0.013 + 0.02 * tension if reach is None else reach
    max_lift = 0.012 + 0.012 * tension if max_lift is None else max_lift
    smooth_iters = 2 + round(4 * tension) if smooth_iters is None else smooth_iters
    with gzip.open(surface_path, "rt", encoding="utf-8") as stream:
        data = json.load(stream)
    cap_holes(data)
    body = trimesh.Trimesh(
        np.array(data["coords"], float).reshape(-1, 3) * 0.1,
        np.array(data["faceVerts"]).reshape(-1, 3),
        process=False,
    )
    with open(obj_path, encoding="utf-8") as stream:
        lines = stream.read().splitlines()
    vertex_lines = [index for index, line in enumerate(lines) if line.startswith("v ")]
    points = np.array([[float(value) for value in lines[index].split()[1:4]]
                       for index in vertex_lines])
    group = None
    cloth_instances = np.zeros(len(points), bool)
    edges = []
    for line in lines:
        if line.startswith("usemtl"):
            group = line.split(None, 1)[1].strip().lower()
        elif line.startswith("f ") and group:
            ids = [int(token.split("/")[0]) - 1 for token in line.split()[1:]]
            if not any(word in group for word in SKIP):
                cloth_instances[ids] = True
                edges.extend((ids[index], ids[(index + 1) % len(ids)])
                             for index in range(len(ids)))

    key = np.round(points * 1e6).astype(np.int64)
    _, first, inverse = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inverse = inverse.ravel()
    unique_points = points[first].copy()
    unique_count = len(unique_points)
    cloth = np.zeros(unique_count, bool)
    np.logical_or.at(cloth, inverse, cloth_instances)

    proximity = trimesh.proximity.ProximityQuery(body)
    closest, distance, triangle = proximity.on_surface(unique_points)
    normals = body.face_normals[triangle]
    gap = np.einsum("ij,ij->i", unique_points - closest, normals)
    gap = np.where(gap == 0, distance, gap)
    too_close = gap < min_gap
    adjusted = unique_points.copy()
    adjusted[too_close] = closest[too_close] + normals[too_close] * min_gap

    tree = cKDTree(body.vertices)
    _, _, triangle_after = proximity.on_surface(adjusted)
    normals_after = body.face_normals[triangle_after]
    cloth_points = adjusted[cloth] if cloth.any() else adjusted
    centre_z = 0.5 * (cloth_points[:, 2].min() + cloth_points[:, 2].max())
    radial = np.stack([adjusted[:, 0], np.zeros(unique_count),
                       adjusted[:, 2] - centre_z], axis=1)
    radial /= np.maximum(np.linalg.norm(radial, axis=1, keepdims=True), 1e-9)
    need_normal = np.zeros(unique_count)
    need_radial = np.zeros(unique_count)
    for index, neighbours in enumerate(tree.query_ball_point(adjusted, r=reach)):
        if cloth[index] and neighbours:
            relative = body.vertices[neighbours] - adjusted[index]
            need_normal[index] = min(max(0.0, (relative @ normals_after[index]).max() + min_gap), max_lift)
            need_radial[index] = min(max(0.0, (relative @ radial[index]).max() + min_gap), max_lift)

    edge_array = np.array([(inverse[a], inverse[b]) for a, b in edges if inverse[a] != inverse[b]], dtype=int)

    def spread(required):
        result = required.copy()
        if len(edge_array):
            lengths = np.linalg.norm(
                adjusted[edge_array[:, 0]] - adjusted[edge_array[:, 1]], axis=1
            )
            for _ in range(iters):
                np.maximum.at(result, edge_array[:, 0],
                              result[edge_array[:, 1]] - slope * lengths)
                np.maximum.at(result, edge_array[:, 1],
                              result[edge_array[:, 0]] - slope * lengths)
        return np.minimum(np.where(cloth, result, 0.0), max_lift)

    normal_lift = spread(need_normal)
    radial_lift = spread(need_radial)
    radial_lift = np.where(
        np.einsum("ij,ij->i", normals_after, radial) < 0.6, radial_lift, 0.0
    )
    adjusted += normals_after * normal_lift[:, None] + radial * radial_lift[:, None]

    if len(edge_array):
        for _ in range(smooth_iters):
            accumulated = np.zeros_like(adjusted)
            counts = np.zeros(unique_count)
            np.add.at(accumulated, edge_array[:, 0], adjusted[edge_array[:, 1]])
            np.add.at(accumulated, edge_array[:, 1], adjusted[edge_array[:, 0]])
            np.add.at(counts, edge_array[:, 0], 1)
            np.add.at(counts, edge_array[:, 1], 1)
            average = accumulated / np.maximum(counts, 1)[:, None]
            adjusted = np.where(
                (cloth & (counts > 0))[:, None],
                adjusted + smooth_lambda * (average - adjusted),
                adjusted,
            )
        closest_after, distance_after, triangle_final = proximity.on_surface(adjusted)
        normal_final = body.face_normals[triangle_final]
        final_gap = np.einsum("ij,ij->i", adjusted - closest_after, normal_final)
        final_gap = np.where(final_gap == 0, distance_after, final_gap)
        minimum_cloth_gap = 0.003
        violation = cloth & (final_gap < minimum_cloth_gap)
        adjusted[violation] = closest_after[violation] + normal_final[violation] * minimum_cloth_gap

    result = adjusted[inverse]
    moved = np.linalg.norm(result - points, axis=1) > 1e-9
    for index, line_index in enumerate(vertex_lines):
        if moved[index]:
            parts = lines[line_index].split()
            lines[line_index] = "v %.6f %.6f %.6f" % tuple(result[index]) + (
                " " + " ".join(parts[4:]) if len(parts) > 4 else ""
            )
    with open(obj_path, "w", encoding="utf-8") as stream:
        stream.write("\n".join(lines) + "\n")
    return {
        "vertices": len(points),
        "welded": int(unique_count),
        "pushed": int(moved.sum()),
        "max_move_mm": round(float(np.linalg.norm(result - points, axis=1).max() * 1000), 1),
        "max_bridge_lift_mm": round(float(np.maximum(normal_lift, radial_lift).max() * 1000), 1),
    }


if __name__ == "__main__":
    print(json.dumps(clear(
        sys.argv[1], sys.argv[2],
        float(sys.argv[3]) if len(sys.argv) > 3 else 0.0015,
        tension=float(sys.argv[4]) if len(sys.argv) > 4 else 0.7
    )))
