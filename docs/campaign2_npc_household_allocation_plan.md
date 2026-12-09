# Campaign 2 NPC household allocation plan

## Status

This is an evidence-labelled **proposal**, not yet a runtime residence registry. It does not assign CharacterState homes, spawn NPCs, change daily routines or trigger wardrobe changes. It gives the settlement restoration work a concrete occupancy target without turning uncertain relationships into canon.

## Design rules

- Keep kinship/romance separate from co-residence. A shared home can contain unrelated housemates.
- Prefer shared households and communal lodgings over a string of single-person cottages.
- Inn/alehouse proprietors live in private quarters on-site, separate from guest rooms.
- Workplace accommodation is allowed for a keeper, smith, cleric or steward; employment alone does not imply a household.
- Keep uncertain residents explicitly `unknown`; do not silently invent a house for them.
- Bed capacity is part of the plan: single = 1, double = 2, bunk = 2. Capacity must match the selected bed set.

## Proposed Millbrook occupancy

The source names twelve supplemental residents. The proposal uses four shared homes/lodgings for the eight home-slot residents, plus on-site quarters for the innkeeper and three service keepers:

| Accommodation | Occupants | Proposed beds |
|---|---|---|
| Existing `millbrook_house` | Iven and Rilla Noll | 1 double |
| New shared home | Tom and Mae Ewer | 1 double |
| New shared home | Pate and Sella Durn | 1 double |
| New shared lodging | Elsin Ward and Nim Orrel | 1 bunk |
| Northbound Hare (missing building) | Edda Crowl | 1 private single |
| Smithy (missing building) | Bran Tallow | 1 private single |
| Chapel (missing building) | Brother Cale | 1 private single |
| Storehouse/barn (missing building) | Marda Pell | 1 private single |

The Noll/Ewer/Durn pairs are **co-resident proposals only**. The shared surnames and dialogue clues are not enough to encode spouses or exact kinship. Iven's dialogue mentions a wife but does not name her; Rilla is a plausible candidate, not a confirmed spouse. Elsin and Nim are proposed housemates, not family.

Petra Hollis and Quartermaster Rurik Voss remain unassigned: their current placements do not prove permanent residence.

This reduces eight source home slots to four shared houses/lodgings, without turning every worker into a separate house. Proprietor/service accommodation is attached to a workplace building instead of creating extra cottages.

## Proposed Emberlode occupancy

- **Marrow household:** Bettina and her sister Elka share one proposed home (1 double). Their sibling relationship is explicit in Elka's dialogue.
- **Workers' bunkhouse:** Mara Quill, Hobb Fen, Dorrin Slate, Sister Anwen, Jory Kest, Perrin Doss, Nessa Vane and Cal Wren share the existing bunkhouse (4 bunks / 8 places). This is a communal-lodging proposal, not a claim that they are family.
- **Crooked Pick:** Tansy Pike has private proprietor quarters in the alehouse, separate from travellers.
- **Foreman's Hall:** Corran Vale has proposed private quarters in the existing hall.
- Rennik Coalmarrow remains unassigned until a persistent home is established.

This deliberately avoids creating five separate homes for the five named Emberlode home-slot profiles. It uses the existing bunkhouse for shared worker accommodation and adds one family home plus the alehouse.

## Physical implementation dependencies

The referenced missing buildings must be restored in the settlement layout and receive usable continuous-world interiors before this proposal can become authoritative:
- Millbrook: inn, smithy, chapel, barn/storehouse, three additional shared homes/lodgings.
- Emberlode: Crooked Pick alehouse and the Marrow home.
- Existing building interiors must be checked for room dimensions, door navigation and bed placement; the bunkhouse's eight-person capacity is a target to validate in its actual floor plan.

## Bed art inventory

The repository has `art/environment/camp/canvas_backpack_bedroll.glb`, which is a camp bedroll, not a domestic bed. The furniture catalogue defines single, double and bunk beds and their footprints/capacities, but no dedicated domestic bed GLB was found. Existing authored interior bed placements are currently simple box-mesh presentation, not reusable bed art.

Before wardrobe routines depend on home interiors, add a shared bed visual factory or reusable GLB assets for:
- Single wooden bed.
- Double wooden bed.
- Bunk bed for compact worker accommodation.

The models should share a consistent low-poly material palette, support blanket colour variants, and match the catalogue footprints. Do not substitute the camping bedroll for a domestic bed.

## Activation criteria

1. Restore the missing buildings and room interiors.
2. Verify the proposed shared-home and bunkhouse capacities against real floor plans.
3. Reconcile canonical character IDs and aliases for every occupant.
4. Validate the register against building IDs, room IDs, occupants and bed capacity.
5. Only then promote entries to confirmed/proposed runtime residences and connect physical daily home visits and wardrobe access.
