# Runtime procedural garment integration

## Decision

Use the existing Ara/Silverhart TypeScript garment generator as the sole source of garment geometry. Do not port its geometry algorithms into GDScript, recreate its output with a second implementation, or maintain parallel implementations.

The approved upright player/Wren preview is produced by:

- `tools/ara_native/generate-ara-garment.ts`
- `tools/ara_native/vendor/src/core/garments/skirt_param.ts`
- its imported body, kit, ring, mesh, geometry and math dependencies.

`tools/blender/render_ara_character_garment_review.py` is a renderer, not the geometry generator.

## What exists today

The working generator is a Node/TypeScript command-line pipeline. It consumes a body-surface dataset exported from an accepted character GLB by `tools/blender/export_ara_character_body_surface.py`, calls the vendored TypeScript geometry implementation, and writes OBJ/MTL plus fit-data and diagnostic JSON. A later Blender attachment/export step creates wearer-specific rigged GLBs.

That is a useful proven geometry pipeline, but it is not an in-game runtime implementation. The current Godot project has no configured JavaScript runtime or GDExtension bridge. Calling Node as a child process would depend on an external Node installation and is not an acceptable shipped-game solution.

## Required integration

1. Preserve the TypeScript generator and its full dependency graph as the authoritative implementation.
2. Separate its pure garment-building operation from the current CLI/file-system wrapper. The pure operation must accept a typed body surface, landmarks and garment parameters and return the exact generated mesh parts, materials and `skinAt` reference positions.
3. Add a supported, distributable runtime bridge that executes that same implementation inside the game process. Evaluate and prove the bridge before writing a Godot adapter. Do not assume a bridge exists.
4. Build the runtime body-surface input from the accepted wearer's actual body mesh, semantic regions, rig landmarks and face topology. This is input preparation only; it must not replace the TypeScript geometry algorithms.
5. Convert the returned polygon meshes and `skinAt` positions into Godot mesh/skin data without changing vertex order or geometry. Preserve the reference implementation's skin mapping rather than nearest-vertex approximations.
6. Drive geometry from garment definition/shape parameters and appearance from the existing appearance system. Appearance-only changes must not rebuild geometry.
7. Validate the same generated result against player and Wren in-game, including animation deformation, before retiring the legacy attachment path.

## Explicitly rejected approach

The discarded PR implementation added a new GDScript skirt generator and an approximate nearest-body-vertex weight transfer. That duplicates only part of the reference implementation and is not acceptable. It has been removed from this branch. Do not restore it or extend it.

## Migration order

- **Bridge proof:** demonstrate the vendored TypeScript generator running in-process in a distributable Godot build, with no Node/Blender installation required at game runtime.
- **Skirt integration:** connect actual player and Wren body data and return the generator's exact skirt/waistband geometry and skin references to Godot.
- **Parity and animation:** compare geometry to the approved preview and validate deformation in the game.
- **Legacy retirement:** only after the replacement works, remove wearer-specific skirt GLB lookup and its build/publish outputs.
- **Other garments:** migrate tops, bottoms and remaining garment families through the same generator/bridge architecture. Remove the old wearer-specific garment GLB attachment system only when every required garment family has a working replacement.

## Acceptance criteria

- The game executes the existing TypeScript generator implementation, not a GDScript rewrite or visual approximation.
- Runtime does not require Node.js, Blender, network access or wearer-specific garment GLBs.
- Player and Wren output matches the approved preview geometry and hangs correctly in Godot.
- Garments deform with their wearer's skeleton without inversion, drift or detached skinning.
- Shape changes regenerate geometry; appearance changes update materials independently.
- Body-surface extraction and bridge failures produce actionable diagnostics.
- No legacy path is removed before its replacement has passed the relevant runtime tests.
