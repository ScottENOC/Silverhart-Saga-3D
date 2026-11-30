# Shared wearer-specific garment fitting

## Purpose

Every equipped garment must fit the body that actually wears it. Matching an Ara skeleton is necessary for animation, but it is not evidence that the garment's waist, hips, chest, shoulders, thighs, or hem fit that character.\n\n## Active workstream scope\n\nThis workstream covers exactly three garments: **bikini briefs, bikini top, and skirt**. Do not expand it into shirts, trousers, dresses, outerwear, shoes, armour, or a general wardrobe catalogue. Shared fitting infrastructure may be reusable later, but those other garment types are not part of this delivery.

This document defines the fitting contract before production garment assets are generated. It does not mark the current underwear or skirt assets as individually fitted.

## Existing character-body paths

The runtime has two materially different body paths:

1. **Procedural Ara bodies.** `AraCharacterActor.apply_body_parameters()` applies the `muscle`, `weight`, `height`, `proportions`, `breasts`, and `legs` parameters to mesh blend shapes when those shapes exist. If no height blend shape exists, it scales the model vertically. Male anatomy size can also be adjusted separately on the `AnatomyRoot` bone.
2. **Authored character bodies.** Named companions and some settlement characters load already-authored GLBs. Their body shape is baked into the asset and the factory deliberately does not overwrite it with generic procedural appearance parameters.

A shared fitter must support both. It must use the final body geometry and not infer body proportions from gender, race, character ID, or skeleton name.

## Proposed production pipeline

### A. Morph-aware Ara garment assets

For garments intended for the procedural Ara base bodies:

1. Author a garment pattern/mesh against the neutral Ara body and identify the body mesh/surface used for fitting.
2. For each garment vertex, find its closest valid triangle on that body surface and store a stable triangle binding (three source vertex indices, barycentric weights, and a signed surface offset).
3. Transfer the body's supported blend-shape deltas to the garment vertex using those barycentric weights. Emit corresponding garment blend shapes with the same semantic names as the body shapes.
4. Transfer skinning weights from the same source triangle, blend the three vertex weights, discard negligible influences, and renormalise. Preserve the exact target skeleton/bone ordering.
5. Export a separate garment GLB. Do not modify or rebake the body GLB.
6. At runtime, apply the same body parameter values to the garment blend shapes that are applied to the body. Height model scaling then affects body and garment together. Any non-blendshape deformation (including separately scaled bones) must be explicitly tested and supported or excluded from the garment's compatibility declaration.

This makes fit respond to continuous body sliders without runtime CPU mesh reconstruction. It is a proposed method and must be proven with real Ara assets before it is treated as implemented.

### B. Authored per-character body assets

For a body whose proportions are baked into an authored GLB and which does not expose the supported Ara shape keys:

1. Fit the garment against that exact final body GLB in the offline Blender pipeline.
2. Transfer skin weights to that body's skeleton and export a standalone garment GLB.
3. Record the body content hash, garment pattern/version, fitter version, skeleton signature, and measured fit results in a fit manifest.
4. Cache/reuse the output only when the body hash, garment version, fitter version, and skeleton signature all match.

A generic Ara garment must not be silently reused on Wren, Dagna, Reyna, Aldric, or another authored body just because the skeleton names match.

## Shared runtime contract

The existing inventory/equipment state remains the only source of garment visibility. The shared character renderer should:

- resolve an equipped garment and its fit variant for the actual wearer;
- reject a missing or incompatible fit instead of displaying a known-bad fallback;
- attach the fitted skinned mesh to the wearer's skeleton;
- apply garment appearance (material, region recipe, tint, opacity) after geometry resolution;
- apply the wearer's current body blend-shape values to the garment's corresponding shape keys;
- preserve ordinary equip/unequip, save/load, and NPC allocation behaviour.

Garment-specific properties such as skirt length, sleeve length, neckline, material, colour, and opacity belong to garment pattern/appearance data. They must not be implemented as whole-object scaling that changes unrelated dimensions or invalidates the fit.

## Fit validation requirements

A fit is accepted only after all of the following pass:

- **Coverage and clearance:** garment stays outside the body with a controlled small clearance; no visible penetration, floating gaps, or unintended exposed regions.
- **Landmarks:** waist/underbust/chest/hip/crotch/shoulder/thigh boundaries align with the intended body landmarks for that garment.
- **Morph extremes:** test minimum, neutral, and maximum values for each supported body shape parameter, plus combinations that stress the fit (e.g. broad hips with a narrow waist).
- **Skinning:** transferred weights are finite, normalised, and limited to supported bones; garment follows representative idle, walk, run, sit, crouch, and combat poses without tearing or severe clipping.
- **Scale and accessories:** verify height scaling, supported anatomy bone adjustments, and relevant accessories (e.g. piercings) do not cause collisions or unexpected visibility.
- **Runtime:** verify inventory equip/unequip, NPC defaults, authored overrides, save/restore, and material/tint/opacity application.
- **Visual review:** produce front, side, back, and three-quarter previews on every required test body. Numeric clearance alone is not visual approval.

A fit report must identify the exact body asset/hash, garment asset/version, morph values, pose, and measured failures. Tests must fail on missing generated assets rather than silently skip the fit gate.

## Initial wearer matrix

Use at least:

- procedural female Ara: neutral, lean, heavier, broad-hip/narrow-waist, fuller-bust, and larger-thigh extremes;
- procedural male Ara: neutral and supported body extremes for garments intended for male wearers;
- authored female bodies: Wren and at least one substantially different authored female companion body;
- authored male body: Aldric, for any garments intended to be shared across male authored bodies.

The matrix is a minimum. A garment only claims compatibility with the bodies and parameter ranges actually tested.

## Current work that remains prototype/research

- The accepted bikini GLBs are usable equipment assets, but skeleton matching alone does not prove per-wearer geometric fit.
- The Wren surface-derived briefs experiment reports negative signed-clearance samples and its own documentation rejects its silhouette as a finished garment.
- The upstream-sewn Wren skirt is a useful pattern/design prototype, not a general Ara fit.
- The current skirt whole-mesh Y scaling is not a valid way to set hem length while preserving waist and hip fit.

These assets can remain useful references. None should be described as universally fitted until it passes the validation requirements above.

## Implementation sequence

1. Build a Blender-side binding/weight-transfer prototype for one Ara garment and the actual Ara body blend shapes.
2. Prove that generated garment blend shapes follow all supported body sliders and that skinning survives representative poses.
3. Fit the same garment pattern to two different authored body GLBs and verify body-hash-specific outputs.
4. Add a fit manifest and deterministic asset resolver to the shared equipment renderer.
5. Convert accepted underwear and skirt prototypes to the shared pipeline; then expand to tops, trousers, dresses, outerwear, and shoes.
6. Only after the above, broaden NPC clothing allocation. Do not automatically equip a garment to a body for which no compatible fit is installed.


## Prototype implementation status (2026-11-30)

The first Blender-side Ara briefs prototype now lives in:

- `tools/blender/garment_fit/fit_math.py`: Blender-independent barycentric, clearance, weight-normalisation, morph-name and skeleton-signature helpers.
- `tools/blender/garment_fit/fit_ara_garment.py`: imports an Ara body and skinned garment, validates the skeleton/rest pose, binds garment vertices to the closest skin-surface triangles, corrects only neutral-body penetration within a configured displacement limit, transfers skin weights from those same triangles, and emits garment shape keys for supported body morphs.
- `tests/test_garment_fit_math.py`: deterministic tests for the pure fitting math.
- `.github/workflows/ara-garment-fit-prototype.yml`: runs the helper tests and attempts a real candidate build from the checked-in female Ara player body and bikini briefs asset, then uploads the candidate GLB and JSON fit report.

The generated asset is deliberately a **candidate**, not a production-approved garment. The report records body and source garment hashes, skeleton signature, bind distances, neutral clearance/correction, skin-weight sums and transferred body morph names. The fitter fails closed on mismatched skeletons, missing body morphs, distant bindings, excessive neutral corrections, or non-transferable skin weights.

The current prototype does not yet simulate cloth, validate animation poses, generate a skirt pattern, or create body-hash variants for authored companions. Those remain later milestones. A successful CI build proves the tool can process these inputs; it does not replace front/side/rear/three-quarter visual review and in-game pose testing.
\n\n## Latest CI findings (2026-11-30)\n\nThe initial automated Blender run passed Python compilation and all pure fitting-math tests, but the real asset build stopped at `Skeleton rest-pose mismatch at Hips[1,1]`. The validator is being instrumented to report both armature and bone transforms so the coordinate-frame cause can be diagnosed without weakening the compatibility check. The Godot artifact test was also being picked up by the generic focused-test workflow despite its generated GLB being local to the dedicated garment workflow; that test is now explicitly gated to run only in the dedicated workflow after candidate generation. Neither issue is evidence of an accepted fitted garment yet.\n