"""Keep an outer garment clear of another garment worn underneath it (e.g. a skirt over briefs).
Pushes outer-garment vertices outward along the nearest under-garment body normal until they clear the
under-garment by min_clear metres. Pushes are spread over mesh edges to preserve a smooth cloth surface.
Edits OUTER.obj in place.
Usage: clear_over.py OUTER.obj UNDER.obj BODY_SURFACE.json.gz [min_clear_m=0.0015]
"""
import gzip
import json
import sys
from pathlib import Path

import numpy as np
import trimesh
from scipy.spatial import cKDTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
from patch_surface_holes import cap_holes


def read_obj_vertices(path):
    return np.array([[float(x) for x in line.split()[1:4]]
                     for line in Path(path).read_text().splitlines() if line.startswith("v ")])


def clear_over(outer, under, surface, min_clear=0.0015, reach=0.03, max_push=0.025, slope=0.55, iters=20):
    with gzip.open(surface, "rt") as stream:
        data = json.load(stream)
    cap_holes(data)
    body = trimesh.Trimesh(
        np.array(data["coords"], float).reshape(-1, 3) * 0.1,
        np.array(data["faceVerts"]).reshape(-1, 3), process=False,
    )
    under_vertices = read_obj_vertices(under)
    lines = Path(outer).read_text().splitlines()
    vertex_lines = [i for i, line in enumerate(lines) if line.startswith("v ")]
    vertices = np.array([[float(x) for x in lines[i].split()[1:4]] for i in vertex_lines])
    _, _, triangles = trimesh.proximity.ProximityQuery(body).on_surface(under_vertices)
    under_normals = body.face_normals[triangles]
    tree = cKDTree(under_vertices)
    required = np.zeros(len(vertices))
    normals = np.zeros((len(vertices), 3))
    for i, neighbours in enumerate(tree.query_ball_point(vertices, r=reach)):
        if not neighbours:
            continue
        relative = np.einsum("ij,ij->i", vertices[i] - under_vertices[neighbours], under_normals[neighbours])
        nearest = int(np.argmin(relative))
        required[i] = min(max(0.0, min_clear - relative[nearest]), max_push)
        normals[i] = under_normals[neighbours[nearest]]

    edges = []
    for line in lines:
        if line.startswith("f "):
            ids = [int(token.split("/")[0]) - 1 for token in line.split()[1:]]
            edges.extend((ids[j], ids[(j + 1) % len(ids)]) for j in range(len(ids)))
    if edges:
        edge_array = np.asarray(edges, dtype=int)
        lengths = np.linalg.norm(vertices[edge_array[:, 0]] - vertices[edge_array[:, 1]], axis=1)
        spread = required.copy()
        for _ in range(iters):
            np.maximum.at(spread, edge_array[:, 0], spread[edge_array[:, 1]] - slope * lengths)
            np.maximum.at(spread, edge_array[:, 1], spread[edge_array[:, 0]] - slope * lengths)
    else:
        spread = required.copy()
    spread = np.minimum(spread, max_push)

    accum = np.zeros_like(normals)
    counts = np.zeros(len(vertices))
    if edges:
        np.add.at(accum, edge_array[:, 0], normals[edge_array[:, 1]])
        np.add.at(counts, edge_array[:, 0], 1)
        np.add.at(accum, edge_array[:, 1], normals[edge_array[:, 0]])
        np.add.at(counts, edge_array[:, 1], 1)
    directions = np.where((np.linalg.norm(normals, axis=1) > 0)[:, None],
                          normals, accum / np.maximum(counts, 1)[:, None])
    directions /= np.maximum(np.linalg.norm(directions, axis=1, keepdims=True), 1e-9)

    group, waistband = None, np.zeros(len(vertices), dtype=bool)
    for line in lines:
        if line.startswith("usemtl"):
            group = line.split(None, 1)[1].strip().lower()
        elif line.startswith("f ") and group and "waistband" in group:
            for token in line.split()[1:]:
                waistband[int(token.split("/")[0]) - 1] = True
    if waistband.any() and (~waistband).any():
        cloth_indices = np.nonzero(~waistband)[0]
        cloth_tree = cKDTree(vertices[~waistband])
        _, nearest = cloth_tree.query(vertices[waistband])
        spread[waistband] = spread[cloth_indices[nearest]]
        directions[waistband] = directions[cloth_indices[nearest]]

    moved_vertices = vertices + directions * spread[:, None]
    moved = spread > 1e-9
    for j, line_index in enumerate(vertex_lines):
        if moved[j]:
            parts = lines[line_index].split()
            lines[line_index] = "v %.6f %.6f %.6f" % tuple(moved_vertices[j]) + (
                " " + " ".join(parts[4:]) if len(parts) > 4 else ""
            )
    Path(outer).write_text("\n".join(lines) + "\n")
    return {"outer_vertices": len(vertices), "pushed": int(moved.sum()),
            "max_push_mm": round(float(spread.max() * 1000), 1)}


if __name__ == "__main__":
    result = clear_over(sys.argv[1], sys.argv[2], sys.argv[3],
                        float(sys.argv[4]) if len(sys.argv) > 4 else 0.0015)
    print(json.dumps(result))
