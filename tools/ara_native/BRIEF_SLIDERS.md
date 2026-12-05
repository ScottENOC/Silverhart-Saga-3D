# Bikini brief shape sliders

The Ara-native bikini bottom generator accepts four optional normalized controls (0..1):

| Flag | 0 | 1 | NPC range |
|---|---|---|---|
| `--rise` | low-rise waist | high-rise waist | 0.4–0.8 |
| `--front-coverage` | small front triangle | full front | 0.4–0.8 |
| `--back-coverage` | thong strip | full seat cover | 0.4–0.8 |
| `--fabric-tension` | Bridges narrow concave notches instead of following skin | 0.6 |
| `--leg-cut` | string-high leg openings | low, modest leg openings | 0.4–0.8 |

NPC slider values are stable per canonical runtime character ID and independently salted per slider, so rebuilds retain the same fit while different NPCs get different cuts.

The current generator uses a fitted two-panel front/back brief with a connecting underside gusset. Boy-leg hems are not implemented; they require separate leg sleeves.

## Fitting pipeline

1. Export the accepted wearer's own body surface with `tools/blender/export_ara_character_body_surface.py`.
2. Cap open fitting-surface loops with `tools/garment_poc/patch_surface_holes.py`. This changes only the temporary fitting surface, never the accepted character GLB.
3. Generate the bikini garment with `tools/ara_native/generate-ara-garment.ts`.
4. Run `tools/garment_poc/clearance.py` on the generated OBJ before skinning and attachment.
5. Attach the fitted mesh to the accepted character skeleton and render the review views.

The game never performs Blender fitting at runtime; fitted, skinned GLBs are generated offline and attached through the ordinary equipment system.

The NPC batch writes the exact slider values into each wearer's fit manifest and builds the matching mesh offline.
