# Silverhart native garment-fitting foundation

This folder contains a locally vendored, source-pinned subset of Ara 3D Gen's garment construction code. Silverhart runs the code locally and extends the pattern/building system; it does not call Ara's CLI, hosted service, or garment catalogue at runtime.

- Upstream source: https://github.com/olatunde85/3d-gen
- Source revision: `b60b5bece6d383d2cbb7067fd50e7c8e68b5a395`
- Source licence: MIT; see [vendor/LICENSE](vendor/LICENSE).

## Current working path

1. `tools/blender/export_ara_character_body_surface.py` exports the accepted wearer's actual skin and body-piercing geometry, semantic bone regions and body-derived landmarks into Ara coordinates.
2. `tools/ara_native/generate-ara-garment.ts` builds the bikini top/briefs or Silverhart's own skirt directly against that wearer's exported surface using the vendored projection, geometry and pattern code.
3. The OBJ/MTL, fit-data and generation report are wearer-specific. The attachment step exports both a combined body+garment review GLB and a separate garment+armature GLB for runtime use. The accepted body is not modified.

The shared scripts accept a profile, accepted GLB and output directory, so the same build can be run for Wren, Dagna, Reyna, Mirabel, Aldric or another compatible character without a Wren-specific fit stage.

Example:

```bash
blender --background --python-exit-code 1 \
  --python tools/blender/export_ara_character_body_surface.py -- \
  --input-glb art/characters/companions/dagna.glb \
  --character-name "Dagna Stoneward" \
  --output build/dagna/body-surface.json.gz \
  --report build/dagna/body-surface-report.json

cd tools/ara_native
npm ci
npx tsx generate-ara-bikini.ts \
  --profile ../../character-preview/dagna-ara.json \
  --body-surface ../../build/dagna/body-surface.json.gz \
  --out ../../build/dagna/garments --character-key dagna --garment bikini

# Build Silverhart's own knee-length skirt from the same wearer surface:
npx tsx generate-ara-garment.ts \
  --profile ../../character-preview/dagna-ara.json \
  --body-surface ../../build/dagna/body-surface.json.gz \
  --out ../../build/dagna/skirt --character-key dagna --garment skirt --skirt-length knee
```

## Extension direction

The vendored body/projection/mesh utilities are the shared foundation, not a hard-coded dependency on Ara's clothing range. New Silverhart garments should be authored as our own pattern/build definitions and use the same wearer surface, fitting landmarks, material system, diagnostics and export path. Bikini top/briefs are the existing reference garment family. A first Silverhart skirt pattern is now built with the same wearer-specific body model and hull/ring geometry; it still needs visual and movement validation.

## Current limitation

The generated geometry now receives skin weights by barycentrically interpolating the nearest accepted anatomical body triangle, using the per-part `skinAt` lookup positions. The exported GLB is rigged to the wearer's original armature, but this is still a static rest-shape fit: cloth dynamics, body-hide masks, and deformation quality through actual animation remain to be validated. Do not treat a successful build as final visual fit approval. Inspect front, side, back and underside views, and validate contact/coverage before integration.
