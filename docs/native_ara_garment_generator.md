# Native Ara garment generator

## Decision and authority

The shipped game generates supported Ara clothing in native Godot/GDScript. The vendored TypeScript generator under `tools/ara_native/vendor/src/core/garments/` remains the behavioural reference and supports offline comparison/preview tooling; the game does not load QuickJS/GodotJS, Node or a TypeScript bundle.

The garment source of truth is the equipped inventory item instance and its appearance data. Garment geometry is generated against the wearer's current body surface and Skin binding. Do not add per-character garment GLBs, body-slider presets or a second clothing registry. Starting-outfit prebakes are validated caches of generated geometry, not alternate authoring assets.

## Runtime pipeline

1. `AraCharacterActor.apply_equipment_visuals()` reads equipped item instances and their garment appearance data.
2. Body shaping is refreshed before fitting. A changed body shape or male-support value invalidates the fitting cache and affected attachments.
3. An exact `AraPrebakedStartingOutfit` may be attached on the initial outfit when its body GLB SHA-256, body-shape signature and per-garment geometry signatures match.
4. Unmatched garments and subsequent wardrobe changes go through `AraRuntimeGarmentGenerator.attach_equipped_garments()`.
5. The generator extracts the live wearer surface, assembles the Ara body-coordinate model, builds garment parts in layer-priority order, incorporates existing fitted inner layers into the cumulative fitting surface, applies collision correction, transfers skin weights from anatomical triangles by barycentric interpolation, assembles meshes and attaches them to the wearer's Skeleton3D/Skin.
6. `GarmentAppearance` applies item-instance material, colour, fabric pattern and opacity after geometry attachment. These appearance values remain save data, not baked mesh identity.

The generator explicitly rejects unsupported visual IDs and invalid body topology or skin bindings with diagnostics. It must not silently substitute a legacy fitted asset for a supported generated visual.

## Current native implementation

- `ara_runtime_garment_generator.gd`: batches equipped garment generation against one extracted wearer surface, respects layer ordering and fitting dependencies, corrects garment/body collision and transfers skin weights.
- `ara_runtime_garment_surface_extractor.gd` and `ara_runtime_body_surface_assembler.gd`: extract the wearer's actual anatomy surfaces, active shape state, semantic regions and source skin data.
- `ara_runtime_body.gd`: Ara body coordinate model, region frames, joints, landmarks and per-vertex coordinates.
- `ara_runtime_skinning.gd`: spatial nearest-triangle search, closest-point/barycentric calculation, source influence interpolation, strongest-four reduction, target Skin bind remapping and normalisation.
- `ara_runtime_mesh_assembler.gd`: face-varying UV seam splitting, angle-weighted normals, triangulation and skin-array preservation.
- `ara_runtime_ring_geometry.gd`, `ara_runtime_projection.gd` and `ara_runtime_radial_caster.gd`: shared ring, projection and exact triangle-query primitives.
- `ara_runtime_skirt_geometry.gd` and `ara_runtime_parametric_skirt_geometry.gd`: wearer-fitted skirt geometry and parametric garment construction.
- `ara_runtime_briefs_geometry.gd`: native fitted briefs panels, drape, waistband and gusset. This supersedes the older `ara_runtime_bikini_bottom_geometry.gd` prototype.
- `ara_runtime_bikini_top_geometry.gd`: native cup geometry, piping and cord/string network.
- `ara_runtime_bra_geometry.gd`, `ara_runtime_corset_geometry.gd`, `ara_runtime_parametric_pants_geometry.gd`, `ara_runtime_top_builder.gd` and the leather builders: additional native clothing and armour geometry.
- `ara_runtime_garment_collision.gd`: garment/body clearance correction.
- `ara_prebaked_starting_outfit.gd`: exact-signature validation and attachment of generated starting-outfit scenes.

The generator's accepted visual IDs are `corset`, `bra`, `bikini_top`, `briefs`, `lace_briefs`, `fishnet_briefs`, `skirt`, `pants`, `trousers`, `shorts`, `shirt`, `tunic`, `long_tunic`, `uniform_shirt`, `fatigue_shirt`, `tattered_shirt`, `dress`, `leather_armor` and `leather_cap`. Footwear and some legacy visual aliases remain outside this list.

`ara_runtime_garment_background_worker.gd` contains a data-only worker helper for geometry and skin-weight preparation. It is not yet the active `AraCharacterActor.apply_equipment_visuals()` execution path; the actor currently calls the batch generator directly. Do not describe the live actor path as background-threaded until that integration is implemented and measured.

## Starting-outfit prebakes

`AraPrebakedStartingOutfit` loads a PackedScene only after validating the source body hash, body-shape signature and requested garment geometry signatures. The scene contains skinned meshes generated from the same native geometry path. Materials and item appearance remain dynamic. A stale or partial bake is rejected per garment and the unmatched garment falls back to runtime generation.

The batch process and validation rules are documented in [Ara NPC starting-outfit prebakes](ara_npc_starting_garment_prebakes.md). The player/custom-body path remains dynamic unless an exact matching prebake exists.

## Validation and remaining acceptance

Current regression coverage includes:

- Native briefs and bikini-top geometry fixtures.
- Garment collision and layered-fitting behaviour.
- Wren's runtime garment path.
- Inventory/save/restore round trips for Wren and a generic male character, including reconstruction of generated equipped meshes.
- Starting-outfit prebake validation and actor attachment checks.

These tests cover the specific synthetic or authored fixtures they exercise; they do not, by themselves, establish visual acceptance for every production body, garment and fit combination. Continue to compare native output with the TypeScript reference on accepted production bodies and review front/side/rear/three-quarter views in Godot. Treat unsupported visual IDs, footwear, unverified legacy fallbacks and any remaining production-body deformation as explicit gaps rather than silently routing them through a different garment asset.

## Coordinates, fitting and layering

Ara source coordinates use the existing decimetre convention; conversion to Godot metres happens at mesh attachment. Preserve the source region classification, body coordinate frames, garment pattern construction, UV seams, normals and material semantics.

Skin transfer must use nearest anatomical triangles and barycentric interpolation. Do not substitute nearest-vertex weights or assume matching vertex indices across wearers. Layered garments must be fitted in catalogue priority order, with actual existing inner garment surfaces included when an outer garment is rebuilt. If a required inner layer is missing or invalid, report the dependency failure rather than producing a misleading fit.

Body-shape parameters belong to the accepted body GLB and its supported shape path. Garment-specific controls such as briefs rise/coverage/leg cut/fabric tension and skirt length remain item-instance appearance data.
