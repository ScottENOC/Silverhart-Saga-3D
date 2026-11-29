# Wren garment-fitting comparison (research only)

This experiment compares two fitting representations against the **accepted Wren GLB** without changing that character or the live Ara garment pipeline.

## Candidate A — body-surface extraction

A pelvic/lower-torso patch is copied from the body's own triangles and offset along the body's vertex normals. This tests the CharacterCreator-style idea: derive a skin-tight garment surface directly from body topology.

## Candidate B — persistent barycentric binding

The same patch vertices are rebound to body triangles. Each binding stores three body vertex indices, three barycentric weights, and a normal offset. The patch is reconstructed from those records. This is the core MHCLO-style idea.

Both candidates use the same source patch, triangle set and offset, so the first comparison isolates the binding representation rather than comparing different garment designs.

## Run locally

With Blender available:

```bash
blender --background --python-exit-code 1 \
  --python tools/blender/compare_wren_garment_fitting.py -- \
  --input-glb art/characters/companions/wren.glb \
  --output-dir build/wren-fitting-comparison \
  --offset-mm 2.5
```

Outputs:
- `body_surface_patch.glb`
- `barycentric_bound_patch.glb`
- `comparison.json`

## What this first test proves—and does not prove

It checks that both representations can be constructed from Wren's actual imported mesh, and reports the numerical reconstruction error of the barycentric binding. It does **not** yet establish garment quality, body coverage, morph correctness, skin-weight inheritance, or animated deformation. The patch is deliberately a broad technical sample, not a finished briefs pattern.

## Follow-up gates

1. Render both candidates over the same visible Wren body, front/side/back.
2. Test the same binding against available Ara morph samples; measure clearance and triangle flips.
3. Add explicit garment boundaries and body-coverage masks.
4. Only after those pass, test an authored briefs mesh and evaluate whether the binding can be reused across the supported body range.

No output from this experiment is connected to runtime equipment or the accepted companion assets.
