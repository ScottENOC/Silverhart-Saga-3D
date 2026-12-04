# NPC bikini fitting integration

The fitted bikini system is additive to the existing Ara-native garment pipeline and runtime inventory/equipment model.

## Offline fitting pipeline

1. Export the accepted wearer's own body surface.
2. Cap open fitting-surface loops in a temporary surface copy.
3. Generate the bikini top or brief against that wearer-specific surface.
4. Run the clearance/bridging pass on the generated OBJ.
5. Transfer skin weights to the accepted character skeleton, export the garment-only GLB, and render front/side/back/underside review views.

`build-character-garments.sh` now runs the surface-cap and clearance steps. The NPC batch builder creates separate top, bottom and skirt assets per accepted female body. It uses stable per-character brief sliders and records the settings in the cache key.

## Runtime

NPCs receive the bikini top in `underTop` and bikini briefs in `underBottom` through `NpcGarmentAllocator`. The items remain ordinary inventory/equipment instances. `AraCharacterActor` loads the per-character skinned GLBs when available, with the existing catalogue fallback.

Material and colour selection remains per-item runtime appearance data. NPC fabric selection covers all 31 Ara fabric patterns; the two additional catalogue entries are Silverhart openwork constructions. Common NPC colours remain weighted toward white/off-white, black, grey and brown, with muted accent colours uncommon.

## Validation

The character garment workflow checks GDScript inventory allocation, TypeScript generation, Python fitting helpers, body preservation, skeleton compatibility, skinning and review renders. A passing structural check is not visual approval; the generated per-character views still need inspection.
