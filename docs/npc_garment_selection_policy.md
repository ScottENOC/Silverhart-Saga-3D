# NPC Garment Selection and Appearance Policy

This policy applies to **automatic NPC outfit generation only**. It does not restrict player inventory, equipment, garment choice, fabric, colour, or opacity.

## Medieval-fantasy wardrobe defaults

- Underwear should look like ordinary garments made from plausible available cloth, not a modern fashion catalogue.
- The default NPC palette is white/off-white, black, grey and brown.
- Unusual saturated colours are valid catalogue options, but are rare NPC outcomes.
- The garment catalogue remains broader than the NPC wardrobe. A fabric or colour being rare for NPCs must never make it unavailable to players.

## Suggested weighted defaults

| Dimension | NPC weighting guidance |
|---|---|
| Common underwear colours | White/off-white 35%, black 25%, grey 22%, brown 18% of the ordinary palette |
| Other colour families | A separate rare pool; do not dilute the common palette by treating every colour equally |
| Fabric selection | Select from the full 34-fabric catalogue using explicit rarity tiers/weights; common everyday fabrics dominate, niche and luxury fabrics remain uncommon |
| Ordinary opacity | Prefer fully opaque material instances |
| White opacity | May be selected down to 0.80 opacity (at most 20% transparency) |
| Other colours | Default to 1.0 opacity; any transparency should be exceptional and capped at 0.05 unless a specific rare garment/material explicitly permits more |
| Sheer/mesh materials | Very low NPC selection weight; never the default for ordinary underwear |

## Data model requirements

Each garment style should describe:
- stable style ID and item ID;
- garment type and equipment slot;
- NPC wear category (male, female, or unisex);
- body-fit asset references independently for each supported body variant;
- one or more material/appearance recipes;
- per-part colour and opacity overrides (for example body, waistband, trim, lace, lining and gusset);
- NPC selection weight and, where useful, role/wealth/context modifiers.

Each fabric/material should carry its own rarity tier/weight and physical appearance parameters. Each colour should have a separate NPC weight. Selection must be weighted and deterministic from the NPC's stable identity/seed.

## Invariants

1. NPC category restrictions apply only during automatic outfit allocation. The player can equip any garment.
2. Every NPC receives suitable underwear through the same persistent inventory/equipment pipeline, including streamed and restored NPCs.
3. Re-running allocation must not duplicate items or replace authored equipment.
4. Garment appearance is stored on the item instance, not as a separate NPC-only visual loadout.
5. Transparency is an appearance property, not a reason to make a garment unavailable.
6. Adding a garment/material/colour to data should make it eligible without adding a special-case branch to the allocator.
7. Death transfers carried and equipped item instances into persistent world loot exactly once.