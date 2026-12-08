"""Report garment OBJ signed clearance against a hole-capped Ara body surface."""
import gzip
import json
import sys
from pathlib import Path

import numpy as np
import trimesh

sys.path.insert(0, str(Path(__file__).resolve().parent))
from patch_surface_holes import cap_holes

obj_path, surface_path, label = sys.argv[1], sys.argv[2], sys.argv[3]
with gzip.open(surface_path, "rt", encoding="utf-8") as stream:
    surface = json.load(stream)
cap_holes(surface)
body = trimesh.Trimesh(
    np.array(surface["coords"], float).reshape(-1, 3) * 0.1,
    np.array(surface["faceVerts"]).reshape(-1, 3),
    process=False,
)
points = np.array([
    [float(value) for value in line.split()[1:4]]
    for line in Path(obj_path).read_text(encoding="utf-8").splitlines()
    if line.startswith("v ")
])
closest, distance, triangle = trimesh.proximity.ProximityQuery(body).on_surface(points)
gap_mm = np.einsum("ij,ij->i", points - closest, body.face_normals[triangle]) * 1000
print(
    f"{label:16s} verts {len(points)}  inside {100 * (gap_mm < 0).mean():4.1f}%"
    f"  deeper than 1mm {100 * (gap_mm < -1).mean():4.1f}%"
    f"  min gap {gap_mm.min():5.1f} mm  max gap {gap_mm.max():5.1f} mm"
)
