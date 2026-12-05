# Garment clearance pass

Run after garment generation and before `attach_ara_character_garment.py`:

```sh
python3 tools/garment_poc/patch_surface_holes.py body-surface-raw.json.gz body-surface-capped.json.gz
python3 tools/garment_poc/clearance.py GARMENT.obj body-surface-capped.json.gz
```

The cap operation closes open loops in a temporary copy of the exported body surface. The accepted character GLB and its body mesh remain untouched.

The clearance pass pushes vertices out of the body, then applies bounded normal and radial bridging to cloth panels so narrow surface dips do not cut through the garment. It welds coincident vertices during correction so seams and gusset joins remain connected.

Dependencies: numpy, scipy, trimesh and rtree. The pass runs offline during asset generation; it is not a runtime cloth simulation.
