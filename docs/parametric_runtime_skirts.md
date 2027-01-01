# Runtime parametric skirt

Silverhart skirts are generated against the wearer's live Ara body mesh. No per-character skirt GLBs or body-slider presets are required.

## Body-relative appearance fields

These values are stored on the equipped item's `garment_appearance`:

- `skirt_top` (0–1): waistband position from the lower waist setting to above the navel, interpolated against the wearer's hip-to-neck span.
- `skirt_length_ratio`: skirt length as a fraction of the wearer's hip-to-ankle span. Random assignment is floored at 32 cm.
- `skirt_length_cm`: optional explicit tailor/shop override. Explicit lengths support 18–120 cm; the hem is clamped to 8 cm below the ankle.
- `skirt_hem_width_ratio`: full hem width relative to the wearer's hip width.
- `skirt_hem_depth_ratio`: front-to-back hem radius relative to lateral radius.
- `skirt_flare_start` (0–1): fraction of skirt length where the skirt begins opening from the body hull.
- `skirt_flare_curve`: greater than 1 delays the flare; below 1 opens it earlier.
- `skirt_profile`: optional array of `{ "u": 0..1, "width": 0..1 }` control points, overriding the standard flare curve.
- `skirt_looseness` (0–1): blend from body-following fabric to a drape that hangs from the widest point above.
- `skirt_ease_ratio` and `skirt_top_ease_ratio`: body-relative clearance below the waist and at the waistband.
- `skirt_slits`: optional list of slit definitions. Each uses `angle_deg` (0 front, 90 character-left, 180 back, -90 character-right), `height_ratio` (fraction of skirt length rising from hem), and `width_ratio` (fraction of hip width).

All random appearance choices are seeded by the stable wearer identity. Tailor overrides can set `skirt_length_cm`, custom flare profiles and slits without changing the random NPC minimum.

## Materials

Unspecified appearances continue to select from all 33 catalogue materials using the catalogue's `npc_weight`. Rare and very-rare fabrics remain eligible but have correspondingly low weights. Authored companion material overrides take precedence.
