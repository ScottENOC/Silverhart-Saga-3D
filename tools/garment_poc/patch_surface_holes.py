"""Cap open boundary loops in an exported Ara body-surface JSON (fitting geometry only; the character GLB is untouched).
Usage: patch_surface_holes.py IN.json.gz OUT.json.gz [max_centre_y_dm=10.0]
"""
import gzip
import json
import sys
from collections import defaultdict

import numpy as np


def cap_holes(data, max_centre_y=10.0):
    coords = np.array(data["coords"], float).reshape(-1, 3)
    normals = np.array(data["normals"], float).reshape(-1, 3)
    sizes = np.array(data["faceSizes"])
    if not (sizes == 3).all():
        raise ValueError("Ara fitting surface must contain triangles only")
    faces = np.array(data["faceVerts"]).reshape(-1, 3)
    key = np.round(coords * 1e4).astype(np.int64)
    _, representative, inverse = np.unique(
        key, axis=0, return_index=True, return_inverse=True
    )
    inverse = inverse.ravel()
    welded_faces = inverse[faces]
    directed = defaultdict(int)
    for face in welded_faces:
        for a, b in ((face[0], face[1]), (face[1], face[2]), (face[2], face[0])):
            directed[(int(a), int(b))] += 1
    border = [(a, b) for (a, b), count in directed.items() if (b, a) not in directed]
    next_vertices = defaultdict(list)
    for a, b in border:
        next_vertices[a].append(b)
    seen, loops = set(), []
    for a, b in border:
        if (a, b) in seen:
            continue
        loop, current = [a], b
        seen.add((a, b))
        while current != a:
            loop.append(current)
            options = [x for x in next_vertices[current] if (current, x) not in seen]
            if not options:
                loop = None
                break
            following = options[0]
            seen.add((current, following))
            current = following
        if loop:
            loops.append(loop)

    new_coords, new_normals, new_faces, new_regions, report = [], [], [], [], []
    base = len(coords)
    for loop in loops:
        points = np.array([coords[representative[index]] for index in loop])
        centre = points.mean(0)
        if centre[1] > max_centre_y:
            continue
        centre_index = base + len(new_coords)
        new_coords.append(centre)
        new_normals.append(np.array([0.0, 0.0, 1.0]))
        new_regions.append(3)  # REGION.hips
        for index in range(len(loop)):
            a, b = loop[index], loop[(index + 1) % len(loop)]
            new_faces.append([representative[b], representative[a], centre_index])
        report.append({
            "loop_vertices": len(loop),
            "centre_dm": [round(float(value), 3) for value in centre],
            "size_dm": [round(float(value), 3) for value in points.max(0) - points.min(0)],
        })

    if new_coords:
        data["coords"] = np.concatenate([coords, np.array(new_coords)]).ravel().astype(float).tolist()
        data["normals"] = np.concatenate([normals, np.array(new_normals)]).ravel().astype(float).tolist()
        data["regions"] = list(data["regions"]) + new_regions
        all_faces = np.concatenate([faces, np.array(new_faces)])
        data["faceVerts"] = all_faces.ravel().astype(int).tolist()
        data["faceSizes"] = [3] * len(all_faces)
        data["faceCount"] = len(all_faces)
        data["skinVertexCount"] = len(coords) + len(new_coords)
        data["totalSurfaceVertexCount"] = len(coords) + len(new_coords)
    return report


if __name__ == "__main__":
    source = sys.argv[1]
    destination = sys.argv[2]
    with gzip.open(source, "rt", encoding="utf-8") as stream:
        surface = json.load(stream)
    report = cap_holes(surface, float(sys.argv[3]) if len(sys.argv) > 3 else 10.0)
    print(json.dumps(report))
    with gzip.open(destination, "wt", encoding="utf-8") as stream:
        json.dump(surface, stream, separators=(",", ":"))
