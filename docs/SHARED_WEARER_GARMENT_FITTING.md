# Shared wearer-specific garment fitting

## Scope

This workstream delivers exactly three garments:
1. Bikini briefs
2. Bikini top
3. Skirt

No shirts, trousers, dresses, armour, shoes, or general wardrobe expansion are included.

The body GLBs for Wren, Dagna, Reyna and other accepted characters are immutable fitting targets. Clothing remains a separate GLB and must never be baked into or used to reshape an accepted body.

## Required fitting models

### Procedural Ara bodies

Fit a garment to the actual canonical Ara body mesh. Transfer supported body morph deltas and skin weights only from validated source surfaces. The same supported body parameters must be applied to body and garment at runtime. A generated asset is compatible only with the body asset hash, fitter version and skeleton signature recorded in its manifest.

### Authored companions

Fit independently against each accepted body GLB. Wren, Dagna and Reyna require separate body-hash-specific garment variants. Do not infer fit from gender, character ID, or matching skeleton names.

## Shared runtime contract

The existing inventory/equipment state remains the source of garment visibility. The renderer must resolve a compatible garment variant for the actual wearer, attach it to the wearer's skeleton, apply body morph parameters and appearance settings, and reject missing/incompatible variants rather than showing a known-bad fallback.

## Garment-specific fitting

- **Bikini briefs:** surface-conforming waistband, hip/seat and crotch coverage, with leg openings kept to authored boundaries. Binding must be constrained to pelvis/hip/upper-thigh surfaces, not the globally nearest body triangle.
- **Bikini top:** cups, underband, back band and straps retain their distinct construction. Binding must be constrained to chest/breast/upper-back/shoulder regions, not the globally nearest triangle.
- **Skirt:** waistband and hip/seat panels fit closely; lower panels preserve drape and volume. Hem length is an independent garment parameter, not whole-object scaling.

The current Ara prototype restricts nearest-triangle binding to exact skin-material faces and, for briefs, to triangles with meaningful Hips/LeftUpLeg/RightUpLeg skinning influence. This is only a broad rig-derived region guard; it is not a fine authored anatomical mask and cannot by itself identify the exact waistband, groin or leg-opening boundaries. Do not call it a production-quality anatomical region solver.

## Skeleton compatibility

Bone names and parent hierarchy must match exactly. Rest matrices in separately exported garment GLBs can differ from the target body rig. The output garment must use the wearer's body armature as the authoritative rest pose; do not silently accept a mismatched source rest pose or export the source garment rig as though it were identical. Record source-vs-target rest-pose differences in the fit manifest.

## Fit acceptance gates

A garment/body combination is accepted only after:
- no unintended penetration, floating gaps or loss of coverage;
- intended waistband, underbust/chest, hip, crotch and hem landmarks align;
- supported body parameter minimum, neutral and maximum values are checked, including combined stress cases;
- skin weights are finite, normalised and restricted to supported bones;
- idle, walk, run, sit, crouch and combat poses show no severe clipping or tearing;
- front, side, rear and three-quarter visual reviews pass;
- equip/unequip, save/load and runtime attachment work;
- exact body hash, garment version, fitter version, morph values and pose are recorded.

A successful Blender export or Godot import alone is not a visual fit pass.

## Current implementation

- `tools/blender/garment_fit/fit_math.py`: Blender-independent barycentric binding, clearance, weight blending, morph-name and skeleton-signature helpers.
- `tools/blender/garment_fit/fit_ara_garment.py`: separate-GLB Ara briefs prototype. It binds to the selected skin surface, transfers weights and body morph deltas, and emits a separate candidate GLB plus JSON report.
- `tests/test_garment_fit_math.py`: deterministic fitting-math unit tests.
- `tests/test_ara_fitted_garment.gd`: Godot import, skinned-mesh and transferred-morph smoke test.
- `.github/workflows/ara-garment-fit-prototype.yml`: dedicated Blender generation and Godot import workflow.

The output now targets the actual body armature after checking exact bone names and parent hierarchy. Source garment rest-pose differences are diagnostic and recorded; the output does not pretend the source garment rest pose is the target body's rest pose.

The current female Ara player body has no supported body-shape blend shapes (the anatomy audit found facial keys only). The briefs candidate therefore runs in `none_exact_body_only` mode: it may be fitted to this exact body hash, but it must not claim morph-adaptive fit or compatibility with other proportions. Wren, Dagna and Reyna still need separate authored-body fits.

The current female Ara player body has no supported body-shape blend shapes (the anatomy audit found facial keys only). The briefs candidate therefore runs in `none_exact_body_only` mode: it may be fitted to this exact body hash, but it must not claim morph-adaptive fit or compatibility with other proportions. Wren, Dagna and Reyna still need separate authored-body fits. If a later canonical body exports real body morphs, the fitter will transfer only those it can identify and validate.

## Current blocker / next work

The first real-asset run found identical bone names and hierarchy but a measurable source-vs-body rest-pose difference at Hips (approximately 68 mm translation plus a small matrix delta). The initial exact-rest-matrix check rejected this. The fitter has now been changed to transfer onto the body's authoritative armature, retaining the compatibility gate on names and hierarchy. The next CI run must prove the candidate imports and deforms correctly.

After that:
1. Add anatomical region-constrained binding for briefs and top.
2. Inspect Ara briefs candidate in front/side/rear/three-quarter views and run pose/morph tests.
3. Fit briefs and top separately to Wren, Dagna and Reyna using each accepted body asset.
4. Implement the skirt's separate waistband/hip/drape/hem fitting path.
5. Integrate only these three garments into the existing inventory/equipment renderer.

## Status

No generated garment is production-approved yet. The accepted body GLBs and production equipment assets remain unchanged. Target branch is `dev`; `main` remains untouched.
