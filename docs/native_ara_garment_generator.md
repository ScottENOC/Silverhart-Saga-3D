# Native Ara garment generator port

## Decision

The shipped game will generate Ara garments in native Godot/GDScript. The existing TypeScript generator remains the behavioural reference and is used by offline preview/test tooling only. The game must not load QuickJS/GodotJS, Node, or a TypeScript bundle.

## Fidelity requirements

- Use the live wearer's extracted body surfaces, active blend-shape values, skeleton bone indices, and target Skin binding.
- Preserve the existing Ara XYZ decimetre coordinate convention and explicit conversion to Godot metres at mesh attachment.
- Preserve the TypeScript builder's region classification, body coordinate frames, garment construction, UV seams, normals, materials, and texture generation.
- Preserve nearest-anatomical-triangle lookup and barycentric interpolation for skin transfer. Never replace it with nearest-vertex skin weights.
- Fail with actionable diagnostics when the source topology or target bone binding is invalid. Do not fall back to the legacy fitted-GLB catalogue.

## Port order

1. Live body-surface assembly and semantic regions.
2. Ara body coordinate model (VInfo, joints, axes and landmarks).
3. Geometry, ring, projection, fitted-shell and mesh-assembly primitives.
4. Bikini top and bottom builders, compared against TypeScript reference fixtures.
5. Parametric skirt builder, compared against TypeScript reference fixtures.
6. Native Godot ArrayMesh, material and texture attachment to the wearer's live Skeleton3D/Skin.
7. Player and Wren in-game fit/deformation review.
8. Route all supported equipment through the native generator, then remove the old GLB catalogue/allocator and the abandoned GodotJS bridge.

## Current implementation

- ara_runtime_skinning.gd: native BVH nearest-triangle search, Ericson closest-point/barycentric calculation, source influence interpolation, strongest-four reduction, target Skin bind remapping and normalisation.
- ara_runtime_body_surface_assembler.gd: native port of the TypeScript live surface assembly, including semantic bone regions, detail projection, piercing inclusion and chest landmark estimation.
- ara_runtime_ring_geometry.gd and ara_runtime_projection.gd: native ring/loft and projected-patch/raycast primitives.\n- ara_runtime_shell_geometry.gd: fitted body-face selection, UV seam correction, shell offsets, optional Laplacian relaxation, 24-pass hem smoothing, inner rim construction, and source-body vertex references.\n- Focused regression tests cover the shell surface, rim topology, UV references, no-rim mode and empty-coverage diagnostics.

The primitive layer is still in progress. The shell implementation has a synthetic topology regression test, but has not yet been compared against TypeScript output on a production Ara body. The port is not considered complete until all generator stages have reference comparisons and the live player/Wren meshes deform correctly in Godot.


## Radial garment projection

`AraRuntimeRadialCaster` is the native GDScript port of the TypeScript `RadialCaster` in `garments/project.ts`. It preserves the two geometric queries required by the swimwear builders:

- `hit(origin, direction)` uses Möller–Trumbore ray/triangle intersections and returns the farthest positive surface hit, matching the source caster's outer-surface behaviour.
- `nearest(point)` uses the exact closest-point-on-triangle region tests, returning the nearest surface point, outward-facing normal, distance and source face.

The implementation deliberately does not substitute nearest body vertices or projected-axis hits. The current first port scans the selected triangle set directly, matching the reference algorithm. Its cost must be profiled on production Ara anatomy before it is used for dense garment grids; any acceleration must preserve the same hit and nearest results. A focused Godot regression test covers far-side radial hits, nearest triangle projection, normal orientation and degenerate rays.


## Native Silverhart skirt geometry

`AraRuntimeSkirtGeometry` ports the Silverhart skirt pattern and the shared hull-loft skirt primitive. It builds wearer-specific horizontal hull rings from torso, hip and leg anatomy; retries sparse cross-sections at the same 2.5/5/7.5 cm slab thresholds; preserves non-decreasing radial flare down the hem; lofts the skirt surface; and builds the separate closed solid waistband. It also emits the same per-vertex skin-follow coordinates used by the source builder, progressively transitioning from pelvis-following upper cloth to the actual lower-skirt surface.

The focused test uses a synthetic articulated body surface and checks the skirt, waistband, skin-follow array and invalid-length diagnostics. Production Ara-body parity and live equipment attachment remain separate integration gates.
