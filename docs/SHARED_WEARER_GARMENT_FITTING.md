# Wearer-specific fitting for the three approved garments

## Scope

Only these garments are in scope:
1. Bikini briefs
2. Bikini top
3. Skirt

The immediate task is to reuse the already accepted Wren bikini fit, not invent a new universal garment solver.

## Working baseline

Wren's existing bikini top and briefs are the reference fit. Preserve their accepted garment geometry and the existing runtime attachment path. Do not replace them with the experimental surface-derived briefs prototype from PR #553 or the generic Ara fitter prototype from this branch.

For each additional accepted character:
1. Use that character's accepted body GLB unchanged.
2. Duplicate the known-good Wren garment asset as a separate wearer-specific output.
3. Apply the same fitting/adjustment method that produced the accepted Wren fit.
4. Keep garment geometry separate from the body GLB.
5. Compare front, side, rear and three-quarter views with Wren's reference, then check the ordinary movement poses.
6. If the body already matches the Wren fit closely, retain the geometry and only rebind/retarget where required. Do not deform the garment just to satisfy an abstract numeric clearance target.
7. If it does not fit, make only the local garment adjustment needed for that wearer and record it.

A body-specific fit is accepted only for the exact body asset tested. Do not claim that one fit covers every body merely because the skeleton names match.

## Briefs anatomy requirement

The briefs must fit around the wearer's actual pelvic anatomy, including the mons pubis, vulva/labia and surrounding groin surfaces. The garment must not intersect or flatten that anatomy, and its authored crotch/gusset and leg-opening boundaries must remain intentional.

For each wearer-specific briefs fit, inspect the pelvic area in front, side, rear and underside views. Confirm that the selected body surface includes the visible vulvar anatomy where present; a generic Hips/upper-leg bone-weight filter is not sufficient evidence. Do not add anatomy to or reshape the accepted body to accommodate the garment.

## Bikini top requirement

Retain the accepted Wren construction and fit method. Validate cups, underband, back band and straps against each wearer's actual chest/breast/shoulder geometry. Make local adjustments only where needed.

## Skirt requirement

Treat the skirt separately from the underwear. Preserve the existing waistband and drape. Hem length must be adjusted independently; do not scale the whole skirt vertically to change its length.

## Technical guardrails

- Never bake clothing into an accepted body GLB.
- Never alter Wren, Dagna, Reyna or Aldric's accepted body geometry to make clothing fit.
- Keep each garment as a separate asset attached to the wearer's existing skeleton.
- Reuse the current equipment/inventory renderer; do not build a second clothing runtime.
- Matching bone names are a compatibility check, not proof of visual fit.
- Do not force a garment through the body by increasing arbitrary correction limits.
- Keep unsupported wearer/garment combinations unavailable rather than showing a known-bad fallback.

## Status and disposition of experimental work

PR #576's generic nearest-triangle fitter is diagnostic research only. It is not the production path: it currently fails on the real briefs asset and its broad skinning-region filter does not prove vulva-aware fit. Do not expand that solver or make it a prerequisite for the simple per-character fitting task.

PR #553's surface-derived briefs are also research-only and are not a replacement for the accepted Wren briefs. The upstream Blender clothing-design experiment is relevant only if the existing skirt cannot be fitted with the established Wren workflow.

## Acceptance

For each supported wearer and each of the two bikini garments:
- Wren's accepted appearance remains unchanged.
- No unintended body penetration, floating, exposed gaps or loss of intended coverage.
- Briefs fit around the mons/vulva/groin without intersecting the anatomy.
- Top cups, bands and straps sit correctly.
- Front, side, rear, three-quarter and underside (briefs) views are reviewed.
- Walk, sit and crouch are checked.
- Equip/unequip and save/load continue to work.
- The accepted body GLB is byte-for-byte unchanged.
