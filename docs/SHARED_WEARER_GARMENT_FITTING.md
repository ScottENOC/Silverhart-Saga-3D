# Per-character garment generation for the three approved garments

## Scope

Only these garments are in scope:
1. Bikini briefs / bikini bottom
2. Bikini top
3. Skirt

The bikini top and bottom should be generated directly against each wearer's own accepted body. There is no need to fit once to Wren and then adapt that reference fit to everyone else.

## Bikini generation: direct per-character pass

The established Ara native swimwear builder is the preferred generator. It already builds the top and bottom from an Ara body surface using the original `SWIMWEAR` definitions.

The intended batch is conceptually:

```python
for character in accepted_characters:
    surface = export_ara_body_surface(character.accepted_body_glb)
    top, briefs = ara_swimwear.build(surface)
    validate_and_export(character, top, briefs)
```

This is a separate fit generated from the actual target body, not a resized Wren garment. Reuse the same garment definitions, materials and fitting rules for every wearer. Character-specific geometry is produced only because the input body surface differs.

The body-surface exporter and final attachment/export stage must be made character-parameterised rather than assuming Wren. Validate required rig landmarks and body-surface regions for each accepted body; fail clearly if a body does not meet the input contract.

## Important runtime distinction

The existing native Wren generator produces geometry against Wren's actual body surface. Its current Blender attachment step labels the result as static preview geometry; it does not yet establish a complete animated, skin-weighted runtime garment for every wearer.

Therefore the remaining production bridge is:
- transfer/derive garment skin weights from the same target body surface and its rig;
- preserve the target character's original body mesh and armature;
- export the garment as a separate skinned asset;
- run the normal Godot equipment attachment test and movement validation.

Do not confuse a successful geometric preview with a finished animated in-game garment.

## Briefs anatomy requirement

The briefs must be generated against the wearer's actual pelvic skin surface, including mons pubis, vulva/labia and surrounding groin surfaces where present. The garment must not intersect or flatten that anatomy, and its authored crotch/gusset and leg-opening boundaries must remain intentional.

For each wearer-specific briefs fit, inspect the pelvic area in front, side, rear and underside views. Confirm that the exported body surface actually contains the relevant anatomy; broad Hips/upper-leg weights alone are not sufficient evidence. Do not add anatomy to or reshape the accepted body to accommodate the garment.

## Bikini top requirement

Generate the top directly against the target character's own chest/breast/shoulder geometry and landmarks. Validate cups, underband, back band and straps. Include piercing geometry in the collision/fitting surface where that character has piercings, as the Wren workflow already does.

## Skirt requirement

Treat the skirt separately from the bikini builder. Use the established skirt pattern/drape workflow on each target body. Preserve the waistband and drape. Hem length must be adjusted independently; do not scale the whole skirt vertically to change its length.

## Technical guardrails

- Never bake clothing into an accepted body GLB.
- Never alter an accepted body to make clothing fit.
- Keep each garment as a separate skinned asset attached to the wearer's existing skeleton.
- Use the same generator per character; do not introduce a Wren-reference adjustment stage without a demonstrated need.
- Matching bone names are a compatibility check, not proof of visual fit.
- Do not force a garment through the body by increasing arbitrary correction limits.
- Keep unsupported wearer/garment combinations unavailable rather than showing a known-bad fallback.

## Status of experimental work

PR #576's generic nearest-triangle fitter is diagnostic research only. It is not the preferred production path: it currently fails on the experimental Ara briefs source and its broad region filter does not prove anatomy-aware fit.

The native Ara swimwear generator is the better starting point for the bikini pair because it already builds against the target body surface. Its current Wren workflow still needs generalising to other accepted body GLBs and a verified skin-weighted runtime export path.

## Acceptance

For each supported wearer and each bikini garment:
- Generate from that wearer's exact accepted body surface.
- Confirm the accepted body GLB remains unchanged.
- No unintended penetration, floating, exposed gaps or loss of intended coverage.
- Briefs fit around the mons/vulva/groin without intersecting the anatomy.
- Top cups, bands and straps sit correctly; piercings are respected where present.
- Front, side, rear, three-quarter and underside (briefs) views are reviewed.
- Walk, sit and crouch are checked on the skinned runtime asset.
- Equip/unequip and save/load continue to work.
