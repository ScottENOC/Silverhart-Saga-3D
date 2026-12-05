"""Measure local surface relief on garment panels in the groin zone.
Usage: relief.py OBJ LABEL [material-substring] [radius_m=0.03]
This is a diagnostic metric, not a fit pass; genuine body curvature also contributes to the result.
"""
import sys
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree

obj_path, label = sys.argv[1], sys.argv[2]
radius = float(sys.argv[4]) if len(sys.argv) > 4 else 0.03
wanted = sys.argv[3].lower() if len(sys.argv) > 3 and sys.argv[3] != "-" else None
vertices = []
current_material = None
material_vertices = {}
for line in Path(obj_path).read_text().splitlines():
    if line.startswith("v "):
        vertices.append([float(value) for value in line.split()[1:4]])
    elif line.startswith("usemtl"):
        current_material = line.split(None, 1)[1].strip().lower()
    elif line.startswith("f ") and current_material:
        material_vertices.setdefault(current_material, set()).update(
            int(token.split("/")[0]) - 1 for token in line.split()[1:]
        )
vertices = np.asarray(vertices)
selected = sorted(set().union(*[
    indices for name, indices in material_vertices.items()
    if (wanted is None or wanted in name)
    and not any(skip in name for skip in ("string", "trim", "seam", "piping", "waistband"))
]))
points = vertices[selected]
zone = (np.abs(points[:, 0]) < 0.06) & (points[:, 1] > 0.70) & (points[:, 1] < 0.88) & (points[:, 2] > 0.03)
samples = points[zone]
tree = cKDTree(points)
relief = []
for point in samples:
    neighbours = tree.query_ball_point(point, radius)
    if len(neighbours) < 8:
        continue
    local = points[neighbours]
    centred = local - local.mean(axis=0)
    _, _, axes = np.linalg.svd(centred, full_matrices=False)
    relief.append(abs((point - local.mean(axis=0)) @ axes[2]) * 1000)
relief = np.asarray(relief)
if len(relief):
    print(f"{label:34s} zone verts {len(relief):4d}  relief RMS {np.sqrt((relief ** 2).mean()):4.2f} mm  max {relief.max():4.1f} mm")
else:
    print(f"{label:34s} no garment vertices in the configured groin zone")
