# Garment interaction and body-shape coordination

## Purpose

Replace the current assumption that every outer garment is merely a shell offset from the nearest previous surface with a shared, deterministic interaction stage. It must support fitted layers, flowing fabric, structured garments and rigid armour without changing the existing generated-garment source of truth or skinning contract.

This is an incremental extension of the existing Ara runtime garment pipeline, not a second garment generator and not a full cloth simulation.

## Existing contracts to preserve

- `AraRuntimeBodyShaping.refresh_model()` is the authority for garment-driven changes to the wearer's anatomical mesh. It restores pristine meshes before applying the active shape specification and records a reversible shape signature.
- `BodyShapeMorph` modifies anatomy/detail surfaces only. Garment meshes remain separate attachments and must not be modified by the body-morph implementation.
- `AraRuntimeGarmentSurfaceExtractor` extracts the live, currently deformed anatomy and preserves the live Skin binding and reference frame.
- `AraRuntimeGarmentGenerator` builds in deterministic inner-to-outer order. Completed inner layers are added to `AraRuntimeBody.layered_fit_triangles` before subsequent layers are fitted.
- `AraRuntimeGarmentCollision` currently performs bounded penetration correction against the wearer and prior layers. It is a safety/clearance pass, not a fabric-compression model.
- Existing skin-weight transfer, stable garment IDs, prebaked attachments, cache signatures and generated garment meshes remain authoritative.

## Catalogue interaction metadata (incremental stage)

Garments may optionally declare `interaction_profile` with five normalised coefficients in the inclusive 0..1 range:

- `bulk`: relative volume presented to an outer layer.
- `compressibility`: how readily this garment yields.
- `compression_resistance`: how strongly it resists being compressed.
- `stiffness`: tendency to preserve a structured silhouette.
- `flow`: tendency to retain loose, flowing volume.

The catalogue accessor returns an empty dictionary when metadata is absent. This is intentional: legacy garments continue through the existing fitting and collision path unchanged. Profiles are validated for all five required numeric fields, finite 0..1 values, and no unknown fields.

The first annotated examples are foundation briefs/bra, corset, tunic/trousers, flowing skirt/dress, and leather armour. These values are initial authored design coefficients, not measured material properties. They are descriptive metadata only at this stage; no geometry solver consumes them yet.

## Required evaluation order

1. Resolve equipped garments and their selected layer modes.
2. Resolve body-shaping contributions from eligible shaping garments against the pristine anatomical reference.
3. Resolve competing body-shape contributions deterministically, then apply the final combined body shape exactly once.
4. Extract the resulting live body and landmarks. Build the garment fitting body from this shaped anatomy.
5. Generate garments in deterministic inner-to-outer order.
6. For each new layer, evaluate its interaction with only the underlying surfaces in its coverage region; then run collision/clearance validation and add the completed result to the accumulated fitting surface.
7. Transfer skin weights and attach meshes using the existing skeleton/Skin contract.

The body-shape result is an upstream input to garment fitting. Outer-layer compression must never feed back into anatomical body shaping. No iterative loop may alternately reshape the body and refit garments.

## Interaction model

Each garment fit profile may declare an interaction profile with bounded, validated values:

- `bulk`: effective thickness/volume presented to outer layers.
- `compressibility`: how much this layer can yield under pressure.
- `compression_resistance`: resistance to compression.
- `stiffness`: whether the layer preserves a structured silhouette or bends.
- `flow`: ability to gather, fold or move aside.
- `interaction_mode`: `fitted`, `flowing`, `structured`, or `rigid`.
- `coverage_regions` / region mask: where the interaction is allowed to occur.

Missing metadata must retain today's behaviour; it must not silently classify every existing garment as flowing or compressible. Values must be clamped or rejected by catalogue validation, with stable defaults.

The outer garment's own profile determines how it acts on inner layers. The inner garment's profile determines how it yields. Interaction is local to overlapping coverage, not a global scale/shrink operation.

The first pure resolver now evaluates a material pair from the authored coefficients and a caller-supplied local overlap weight. It reports a bounded compression fraction, displaced-bulk estimate and redistribution tendency. Missing profiles return an inactive legacy result. This is a deterministic interaction calculation only: it does not yet deform meshes, and the current fitting pipeline still uses its existing collision/clearance behaviour. The overlap weight must eventually come from per-vertex or per-triangle coverage, not a whole-garment coverage ratio.

## Expected behaviour

- Fitted shirt + leather cuirass: preserve current fit and visible clearance.
- Flowing dress + corset: apply the corset's existing waist/body-shape effect first; gather/compress dress fabric locally around the waist without shrinking the skirt below the waist.
- Flowing dress + cuirass: armour keeps its rigid shape; only fabric under the cuirass coverage is locally compressed/displaced. Uncovered skirt remains full and flowing.
- Armour + cloak: cloak remains the outer draping layer and clears armour without flattening the armour or body.
- Layer-mode changes (for example corset under/over shirt) must affect both body-shape eligibility and layer interaction order consistently.

## Cache and invalidation

The fitted-body cache key must include the final body-shape signature and the ordered set of inner-layer interaction signatures. `AraCharacterActor.apply_equipment_visuals()` already refreshes body shaping before garment generation and clears its fitting cache when the body-shape signature changes; the generator now independently checks and stores that signature too, so a missed caller invalidation cannot reuse geometry extracted from a different anatomical shape. A change to a shaping garment invalidates body extraction and all dependent garment fits. A change to an outer garment's interaction settings invalidates that garment and layers outside it, not unrelated inner layers. Do not rerun the full starting-garment prebake as part of ordinary iteration.

## Implementation sequence

1. Add catalogue schema and validation for interaction profiles, preserving legacy behaviour when metadata is absent.
2. Add a pure, deterministic interaction solver that receives an already-shaped body plus ordered inner-layer surfaces and returns local fit/displacement data. It must not mutate the body or call body-shaping APIs.
3. Integrate it at the garment-generation boundary before the existing collision/clearance pass.
4. Add diagnostic reports for per-layer compression, displacement, uncovered-flow preservation and unresolved intersections.
5. Add focused generated-geometry regression tests and render reviews before migrating broader catalogue entries.

## Acceptance tests

- Body-shape application is independent of garment generation order and produces the same signature for the same equipped shaping garments.
- Removing a shaping garment restores the pristine anatomy and forces dependent garment fits to rebuild.
- An outer armour layer cannot change the body-shape signature or anatomical vertex positions.
- A corset's waist shaping remains visible under a dress; skirt vertices below the waist are not globally scaled or collapsed.
- Rigid armour preserves its intended silhouette while only overlapping inner fabric is compressed/displaced.
- Cloaks and flowing skirts retain volume outside the outer garment's coverage mask.
- Fitted-shirt + leather-armour baseline remains visually equivalent to the accepted #1078 result.
- All generated layers retain the original skeleton/Skin binding and stable garment identity.
- Legacy garments without interaction metadata preserve current geometry and collision behaviour.
