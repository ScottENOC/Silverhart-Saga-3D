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
4. Radial casting and wearer-fitted skirt/waistband geometry.
5. Bikini bottom panel, drape and gusset geometry; then bikini top.
6. Complete swimwear trims/materials and compare both builders against TypeScript reference fixtures.
7. Native Godot ArrayMesh, material and texture attachment to the wearer's live Skeleton3D/Skin.
8. Player and Wren in-game fit/deformation review.
9. Route all supported equipment through the native generator, then remove the old GLB catalogue/allocator and the abandoned GodotJS bridge.

## Current implementation

- `ara_runtime_skinning.gd`: native BVH nearest-triangle search, Ericson closest-point/barycentric calculation, source influence interpolation, strongest-four reduction, target Skin bind remapping and normalisation.
- `ara_runtime_body_surface_assembler.gd`: native port of live surface assembly, including semantic bone regions, detail projection, piercing inclusion and chest landmark estimation.
- `ara_runtime_body.gd`: Ara body coordinate model, region frames, joints, landmarks and per-vertex coordinates.
- `ara_runtime_mesh_assembler.gd`: face-varying UV seam splitting, angle-weighted normals, triangulation and skin-array preservation.
- `ara_runtime_ring_geometry.gd` and `ara_runtime_projection.gd`: hull rings, ring lofts, projected patches, directional ray casting, grid lifting and grid mesh construction.
- `ara_runtime_shell_geometry.gd`: fitted body-face selection, UV seam correction, shell offsets, optional Laplacian relaxation, hem smoothing, inner rim construction and source-body vertex references.
- `ara_runtime_radial_caster.gd`: exact triangle ray hits and closest-point-on-triangle projection for the radial garment builders.
- `ara_runtime_skirt_geometry.gd`: wearer-fitted skirt surface, solid waistband and per-vertex skin-follow coordinates.
- `ara_runtime_bikini_bottom_geometry.gd`: native front/back brief panels, shared side-seam sampling, source-order neighbour recovery for radial misses, fabric-tension morphological drape, and a continuous underside-clearance gusset. Returns UV-mapped panel meshes and diagnostics; trims, swimwear materials and skin binding are not yet part of this builder.
- `ara_runtime_cord_geometry.gd`: native swept polygonal cord tubes using the shared ring-loft primitive, with open/closed paths, matching the TypeScript tangent frame and cross-section construction.\n- `ara_runtime_bikini_top_geometry.gd`: first native cup-surface port, including chest-face selection, body-derived female/male cup patterns, radial projection with front/nearest fallbacks, continuous-row trimming, lifted UV-mapped cup meshes and piping. Halter/back/centre strings, bow, lace/fishnet, piercing clearance, skin hiding and live skin binding remain outstanding.

## Validation status

The focused native regression suite includes the bikini-bottom panel/gusset fixture, cord paths, and a synthetic-body fixture for both female and male bikini-top geometry. The top test checks two fitted cups, UV-mapped mesh topology, piping, the back/centre/halter/bow string network and invalid-input diagnostics. The string-network extension is undergoing CI; green results validate the synthetic fixture only, not production-body parity.

These are algorithm/regression tests, not proof of production-body parity. The shell, radial caster, skirt, bikini bottom and first bikini-top cup builder still need numerical comparison against TypeScript on accepted production Ara bodies. The bottom currently returns fitted panel/gusset geometry and trim cords; swimwear materials, garment-part assembly and live skin binding remain outstanding. The top now includes the source-shaped back band, centre bridge, halter straps and two-loop/two-tail bow as native swept cords. A synthetic regression assertion checks that both female and male cup builds produce the string network. The TypeScript open-lace/fishnet variants, piercing clearance, cup-covered skin hiding, material generation and live skin binding still need porting. The full live equipment path is not implemented. This PR is deliberately not merge-ready.

## Radial garment projection

`AraRuntimeRadialCaster` is the native GDScript port of the TypeScript `RadialCaster` in `garments/project.ts`. It preserves the two geometric queries required by the swimwear builders:

- `hit(origin, direction)` uses Möller–Trumbore ray/triangle intersections and returns the farthest positive surface hit, matching the source caster's outer-surface behaviour.
- `nearest(point)` uses exact closest-point-on-triangle region tests, returning the nearest surface point, outward-facing normal, distance and source face.

The implementation deliberately does not substitute nearest body vertices or projected-axis hits. The current first port scans the selected triangle set directly, matching the reference algorithm. Its cost must be profiled on production Ara anatomy before it is used for dense garment grids; any acceleration must preserve the same hit and nearest results. A focused Godot regression test covers far-side radial hits, nearest triangle projection, normal orientation and degenerate rays.

## Native Silverhart skirt geometry

`AraRuntimeSkirtGeometry` ports the Silverhart skirt pattern and shared hull-loft skirt primitive. It builds wearer-specific horizontal hull rings from torso, hip and leg anatomy; retries sparse cross-sections at the same 2.5/5/7.5 cm slab thresholds; preserves non-decreasing radial flare down the hem; lofts the skirt surface; and builds the separate closed solid waistband. It also emits the same per-vertex skin-follow coordinates used by the source builder, progressively transitioning from pelvis-following upper cloth to the actual lower-skirt surface.

The focused test uses a synthetic articulated body surface and checks the skirt, waistband, skin-follow array and invalid-length diagnostics. Production Ara-body parity and live equipment attachment remain separate integration gates.


## Production-body visual preview

The separate `.github/workflows/native-ara-garment-preview.yml` workflow imports the accepted `ara_player_female_body.glb` into Godot 4.7.2, extracts its actual skinned anatomy surface and landmarks, runs the native GDScript top, bottom and skirt builders, and renders front/back/left/right views. It uploads a 30-day artifact containing full-outfit and per-garment PNGs plus a JSON diagnostic report, including generated mesh counts and projection diagnostics. The render harness intentionally uses the production wearer mesh rather than a synthetic fixture.

This first visual gate renders the generated geometry in the wearer's anatomy-mesh bind frame. It does **not** claim that the garment meshes are already barycentrically skinned or deform with the live skeleton: that remains an explicit integration gate. The preview is expected to expose production-body geometry failures before we wire live equipment attachment.

## Inventory-driven runtime contract (2026-12-08)

The generator is a garment-item renderer, not a character-appearance preset system.

- Accepted character body GLBs are already authored and are the source of truth. Do not regenerate them and do not feed the four body-creator sliders back into garment generation. Extract the wearer's actual current geometry, live blend-shape surface, skeleton and Skin binding.
- Fitting is wearer-driven and topology-independent: use the extracted surface and triangle projection/barycentric skin transfer, not baked per-character garment GLBs, matching vertex indices, or a single reference body's topology. A supported wearer must provide the semantic Ara surface/landmarks and a compatible target Skin/bone binding; report unsupported rigs/surfaces explicitly.
- The source of truth for what is worn is the character's inventory item instance and equipped slot. An equipped item carries its own appearance data (pattern/material, primary and secondary colours, opacity/alpha, optional region overrides, and garment-specific fit parameters). The same item renderer must work on any supported wearer. Do not create per-character garment configurations or per-character fitted garment asset folders.
- The presentation flow is: CharacterState equipped item instance -> ItemCatalog/GarmentCatalog definition + item-instance appearance -> native garment builder against the current wearer surface -> native texture/material generation -> barycentric skin transfer to that wearer's Skin -> attach to that wearer's Skeleton3D. The inventory and equipment UI must show the same item instance and appearance data that the model renderer consumes.
- Body-shape parameters (muscle, weight, height, proportions and other body creator morphs) belong to the already-authored body GLB. They are not garment controls. Garment pattern controls such as bikini rise, front/back coverage, leg cut and fabric tension are separate garment-item parameters and must be ported where the TypeScript source exposes them.

### TypeScript behaviour still to port and verify

The vendored TypeScript under `tools/ara_native/vendor/src/core/garments/` remains the behavioural reference. The native port must preserve, rather than approximate away:

- Swimwear top and bottom construction, fitted shells/panels, cords, piping, straps, ties/bows, gusset and trims.
- Open lace and fishnet geometry, including the sheer lace voile, embroidered lace threads and open fishnet strands; these are different constructions, not just a low-opacity solid fabric.
- Bikini-bottom garment controls: rise, front coverage, back coverage, leg cut, fabric tension, bottom cut and gusset material/options.
- Pattern texture generation (colour, secondary/accent colour, alpha and normal maps), material roughness/metalness, double-sided behaviour and explicit opacity/alpha modes.
- Piercing/accessory clearance and cup-covered skin hiding/masks, including per-part source-body hide data.
- Parametric skirt controls and opacity, where exposed by the TypeScript builder.
- Deterministic reference fixtures comparing generated positions, indices/topology, UVs, normals, materials, textures, hide masks, skin-follow references and transferred weights.

### Starting inventory/loadout reconciliation

Starting gear is authored as item instances in inventory and equipped slots, not as appearance instructions attached to a character profile. Existing source evidence found so far:

- Hex-crpg `companionProgression.js`: Reyna starts with a bow equipped and a sword as extra inventory; Mirabel starts with a dagger equipped.
- Silverhart `data/characters/hollowmere_loadouts.json`: Wren starts with sword, reinforced leather armour and wooden shield; Reyna has bow; Mirabel has dagger. Reyna's sword is already supplied separately by `data/characters/hollowmere_npcs.json` through `extra_inventory`, matching Hex-crpg `companionProgression.js`; it is not a runtime gap.
- Wren's Hollowmere profile already defines fatigue shirt, bra, briefs, fatigue trousers and combat boots, plus a sword and rucksack. Her current Silverhart-specific visible outfit is then changed by `CampaignCharacterFactory.ensure_wren_skirt_loadout`; the NPC garment allocator adds/overrides lower underwear. These appearance overrides must become ordinary starting clothing item instances.
- Dagna has an accepted body GLB and a preview appearance profile, but no current Hollowmere NPC profile or authored starting combat loadout in the Hex-crpg companion progression / Silverhart loadout data. Her grey-green linen clothing appearance exists only as an NPC allocator override. Do not invent combat gear while porting the source; author it only from an agreed Dagna build.

No accepted body GLB is to be replaced as part of this work.

## Runtime equipped-item rendering progress

The runtime path is now being wired in this PR:

1. `NpcGarmentAllocator` creates deterministic inventory item instances and equips the female `bikini_top`, `bikini_bottom`, and `skirt` items at character registration. The player's starting-equipment path uses the same item appearance contract.
2. The item instance's `garment_appearance` is the source of truth for material, colour, opacity, region appearance, skirt length and underwear fit sliders. It is the same data copied into the inventory and equipped slot.
3. `AraCharacterActor.apply_equipment_visuals()` reads only the equipped item map. It batches all equipped native underwear/skirt visuals for that actor.
4. `AraRuntimeGarmentGenerator` extracts the live wearer's existing GLB once, builds the Ara body-coordinate model, generates each requested garment, transfers weights from the nearest anatomical triangles by barycentric interpolation, and attaches the resulting meshes to that same GLB's Skin and Skeleton3D.
5. `GarmentAppearance` applies the inventory item's colour, fabric texture, roughness, metallic response and opacity to the generated region meshes. Skirt length and underwear fit values are geometry inputs and are not applied a second time as a post-scale.

The supported runtime-generated visual IDs at this stage are `bikini_top`, `bikini_bottom`, and `skirt`. Other clothing categories continue through their existing presentation path until their native builders are ported. The runtime-generated items do not look up or load `art/characters/ara_runtime/garments/characters/<character-id>/...`; the already accepted body GLB is the only wearer-specific model input.

### Existing procedural allocation and companion overrides

The allocator's existing rules are retained rather than replaced with new character profiles:

- Female fitting-supported NPCs receive equipped bikini top, bikini bottom and skirt item instances. Their procedural appearance is deterministic from their stable character identity.
- Generic underwear material selection uses the existing everyday-cloth pool (`solid`, `khaki`, `jersey`, `linen`, `workwear`); colours and opacity use the existing weighted catalogue pools.
- Skirt length is selected from 35, 45, 55 or 65 cm.
- Bikini-bottom garment controls are stable per character in the existing 0.4–0.7 range.
- Wren retains her authored near-black solid outfit, 0.9 opacity and 0.4 garment controls.
- Reyna retains white lace-coloured fabric (`#F2F0EA`) with 0.8 opacity and 0.5 garment controls.
- Mirabel retains sapphire satin (`#1646A0`), full opacity and 0.1 garment controls (the TypeScript source defines the slider range as 0.0–1.0).
- Dagna retains grey-green linen (`#737D6B`), full opacity and 0.7 garment controls.

These are item appearance values, not body creator slider values or per-character garment mesh configurations. No accepted character body GLB is regenerated or modified by this runtime path.

The integration preview now targets the stored player, companion and Hollowmere female body GLBs and checks that each generated attachment is skinned to that wearer's own Skeleton3D/Skin. This is the next validation gate before treating the path as ready for in-game review.


## Equipped traditional bra

The `bra` visual is built by `AraRuntimeBraGeometry` from the wearer's extracted live body surface. It produces two fitted cups, cup piping, a continuous underband and optional shoulder straps; the normal skin-weight transfer and skeleton attachment path then attaches those meshes to the current actor. The item is an ordinary `underTop` inventory/equipment item with catalogue style `standard_bra`. No bra mesh is stored in or swapped with a character body GLB.

The native bra accepts `bra_coverage`, `bra_cup_thickness_cm`, `bra_back_strap_cm`, `bra_shoulder_strap_cm`, `bra_strapless`, `bra_support`, `bra_compression` and `bra_firmness` appearance parameters. `AraRuntimeBodyShaping` ports the supplied deterministic displacement field into GDScript: support lifts and draws tissue inward/forward, compression flattens toward the chest wall and spreads, and firmness controls the softness multiplier. The same spec reshapes the fitting surface before garment generation and the visible anatomical ArrayMesh while preserving its skin weights and blend shapes. The original body mesh is cached, repeated applications do not compound deformation, and unequipping/hiding the shaping bra restores the pristine mesh.

Outer garment catalogue entries now declare `fits_over_slots`. When an equipped outer garment fits over `underTop`, the runtime layer fitter applies the same body displacement to its separate skinned mesh and adds a weighted clearance over the bra-cup footprint using the equipped bra's cup-thickness setting. This is driven by the actual equipped item map; removing the bra restores the outer garment's pristine mesh. Runtime-generated garments are generated directly against the shaped fitting body and are not deformed a second time.

This is the adapted first layer-fit pass, not the full triangle-grid clearance solver from the supplied `outfit-layering.patch`: general mesh-to-mesh collision clearance for every arbitrary combination (for example, briefs beneath trousers) remains a follow-up. The explicit catalogue slot dependencies are in place so that solver can be added without inventing a second equipment-slot model.

All clothing visuals are driven by equipped item data. Character body GLBs remain anatomical assets; known clothing surfaces in a body GLB are hidden unconditionally, and the renderer never falls back to showing an unequipped or baked body surface when a separate garment attachment fails. A garment change therefore changes the separate runtime attachment, not the character GLB.

The standard bra is stocked by Wick Hallow and Silverhart General Goods. Lace and fishnet bra catalogue entries remain unavailable for procedural allocation until their native runtime visuals are implemented.
