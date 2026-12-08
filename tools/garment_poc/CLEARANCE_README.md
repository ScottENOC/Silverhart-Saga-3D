# Garment clearance and fabric behaviour

Run after garment generation and before `attach_ara_character_garment.py`:

```sh
python3 tools/garment_poc/patch_surface_holes.py body-surface-raw.json.gz body-surface-capped.json.gz
python3 tools/garment_poc/clearance.py GARMENT.obj body-surface-capped.json.gz 0.0015 0.7
```

The cap operation closes open loops in a temporary copy of the exported body surface. The accepted character GLB is never modified. The clearance pass pushes garment vertices out of the body, bridges narrow anatomical notches and spreads corrections across connected cloth so seams and hems remain smooth.

The final argument is fabric tension (0..1). Higher values widen the bridge reach and increase smoothing. Bikini briefs also use the same value in their panel-drape closing pass; the NPC batch currently uses 0.6. Skirts use their looseness value (default 0.7).

For a skirt worn over briefs, build the briefs first, then run:

```sh
python3 tools/garment_poc/clear_over.py SKIRT.obj BRIEFS.obj BODY_SURFACE.json.gz
python3 tools/garment_poc/clear_over.py SKIRT.obj BRIEFS.obj BODY_SURFACE.json.gz
python3 tools/garment_poc/check_pair.py SKIRT.obj BRIEFS.obj BODY_SURFACE.json.gz wearer-id
```

The pair pass spreads any required skirt offset across the fabric and carries the waistband with it. The validator fails if a skirt vertex within 2 cm of the briefs has less than 0.5 mm signed clearance along the local body normal.

Requires numpy, scipy, trimesh and rtree. These operations are offline fitting steps; the game loads the resulting skinned GLBs and does not run Blender or mesh clearance at runtime.
