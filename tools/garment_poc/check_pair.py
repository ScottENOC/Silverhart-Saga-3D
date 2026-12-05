"""Verify that an outer garment clears the garment worn underneath it.
Usage: check_pair.py OUTER.obj UNDER.obj BODY_SURFACE.json.gz LABEL [min_clear_mm=0.5]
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


def vertices(path):
    return np.array([[float(x) for x in line.split()[1:4]]
                     for line in Path(path).read_text().splitlines() if line.startswith("v ")])


def main():
    outer_path, under_path, surface_path, label = sys.argv[1:5]
    min_clear_mm = float(sys.argv[5]) if len(sys.argv) > 5 else 0.5
    with gzip.open(surface_path, "rt") as stream:
        data = json.load(stream)
    cap_holes(data)
    body = trimesh.Trimesh(
        np.array(data["coords"], float).reshape(-1, 3) * 0.1,
        np.array(data["faceVerts"]).reshape(-1, 3), process=False,
    )
    outer, under = vertices(outer_path), vertices(under_path)
    _, _, triangles = trimesh.proximity.ProximityQuery(body).on_surface(under)
    normals = body.face_normals[triangles]
    distances, indices = cKDTree(under).query(outer, distance_upper_bound=0.02)
    valid = np.isfinite(distances)
    if not valid.any():
        print(f"{label}: no outer vertices within 2 cm of the under-garment; pair check skipped")
        return
    relative_mm = np.einsum("ij,ij->i", outer[valid] - under[indices[valid]], normals[indices[valid]]) * 1000
    close = int((relative_mm < min_clear_mm).sum())
    print(f"{label}: {int(valid.sum())} outer vertices within 2 cm; {close} below {min_clear_mm:.1f} mm clearance; "
          f"minimum {relative_mm.min():.2f} mm; median {np.median(relative_mm):.2f} mm")
    if close:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
