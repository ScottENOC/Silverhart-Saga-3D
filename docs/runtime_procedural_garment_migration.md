# Runtime procedural garment migration

## Decision

The offline wearer-specific GLB garment pipeline is being replaced. The geometry in
`tools/ara_native/vendor/src/core/garments/skirt_param.ts` is the reference
implementation for the skirt. `tools/blender/render_ara_character_garment_review.py`
is a renderer only; it is not the geometry source.

Do not repair, rotate, regenerate, or add fallback behavior to the old Godot
wearer-specific GLB attachment path as a solution to the inverted skirt.

## Required runtime architecture

1. The equipped item selects a garment definition and stores shape and appearance
   parameters. It must not select a wearer-specific geometry file.
2. The runtime generator receives the accepted wearer's actual body surface,
   skeleton/skin binding, and garment parameters.
3. It generates the skirt body and waistband in memory. It must preserve the
   reference generator's body-slice/hull fitting, ring loft, flare profile,
   ease, looseness, hem ratios, floor clamp, slit handling, and skin-weight
   reference mapping.
4. The generated mesh is attached to the wearer's existing skeleton with valid
   bone indices, weights, and bind data. It must animate with the hips and legs.
5. Colour, fabric, texture, and transparency are applied independently through
   the existing garment appearance data. Appearance changes must not require
   geometry export or a GLB reload.
6. Geometry parameters regenerate the in-memory mesh. No wearer-specific skirt
   GLB or fit manifest is required at runtime.

## Porting constraint

The reference implementation is TypeScript and depends on the Ara body, ring,
hull, loft, and mesh utilities. Godot cannot execute that TypeScript directly.
The Godot implementation must therefore be a behavior-preserving port of those
algorithms and their required helpers, not a visually similar replacement.
Keep the TypeScript implementation as the reference until parity tests pass.

## Migration sequence

### Phase 1 — runtime skirt parity

- Port the reference skirt generator and the minimum required geometry helpers.
- Read the accepted character's actual skinned body surface and landmarks at
  runtime; do not substitute a proxy body or offline wearer-specific skirt.
- Generate skirt and waistband meshes in memory with equivalent skin weights.
- Add deterministic geometry tests for ring count, bounds, hem/waist widths,
  floor clamping, fallback slices, slit topology, and skin-weight mapping.
- Add player and Wren runtime-scene tests using the accepted body assets.
- Capture Godot runtime renders and compare them with the existing upright
  player/Wren review renders.

### Phase 2 — remove skirt legacy path

Only after Phase 1 passes:
- Remove skirt GLB lookup and manifest verification from the actor path.
- Remove skirt entries from wearer-specific garment build/publish workflows.
- Remove skirt GLBs and manifest records once no consumer references them.
- Keep the review renderer as a diagnostic consumer of generated geometry, not
  as a runtime dependency.

### Phase 3 — remaining garments

Apply the same runtime definition/generator architecture to bikini tops and
bottoms, then other garment types. Do not delete their current runtime assets
until equivalent runtime generators and tests are in place. The final state
must have no wearer-specific garment GLB attachment system.

## Non-negotiable acceptance criteria

- Player and Wren skirts hang downward in the Godot game and match the approved
  review geometry, not merely a Blender combined-scene preview.
- Skirts follow body animation without inversion, drift, or detached skinning.
- Changing skirt length/flare/hem/ease parameters changes the in-memory mesh.
- Changing colour/fabric/transparency changes appearance without rebuilding
  geometry.
- A missing body slice produces a documented, bounded fallback or a clear
  diagnostic; it must not crash the character.
- No runtime read of
  `art/characters/ara_runtime/garments/characters/<character_id>/skirt.glb`
  remains after the legacy skirt path is removed.
- No merge until focused tests and actual runtime player/Wren captures pass.
