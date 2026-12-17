# Campaign 2 Household and Residence Register

**Status:** evidence-backed resident register; 28 explicit residents are classified, with 14 residents housed and 14 still needing homes. Millbrook now has Petra Hollis’s preserved original house plus five newly authored cottages; eight named residents share the five new cottages. No family relationship, marriage or bed assignment is inferred.

## Design rule

A residence is a world fact, not a convenient place to store an NPC. Never assign a character to a building merely because it has spare capacity or is nearby. A workplace, guild room, guard post, inn, dungeon or public building is not automatically someone's home.

If the authored world has no sensible home for a persistent character, record `housing_status: "todo_build_home"` and leave `home_id` unset. This is an intentional world-building backlog item, not a failed attempt to reach complete coverage. Use `review_required` where the character's permanence or plausible residence has not yet been established. Use travelling, camping, barracks or institutional statuses only when the character's actual circumstances support them.

Do not infer family, household membership or parentage from surnames, titles, roles, factions, workplaces or map proximity. Relationship records need explicit authored provenance.

## Data contract

The source of truth is `data/campaign/campaign2_household_residences.json`.

- `households` define a stable co-residence group and its existing home building; they do not imply that members are related or married.
- Unoccupied legacy source sites are not automatically instantiated as buildings.
- `residents` map canonical character IDs to a housing status and, where appropriate, a household/home/bed.
- `housing_status: "housed"` means an authored `home_id` is assigned. Household membership may be authored independently of family relationships; neither implies a verified bed.
- `relationships` are explicit typed links between canonical character IDs and carry a source/provenance note.
- All IDs are stable lowercase identifiers. Never use display names, scene names or hex coordinates as identity.
- A home reference must resolve to a real authored building. A bed reference must resolve to a real sleeping object and remain within its authored capacity.
- A resident may be away from their home; current position and workplace do not change their residence.
- Do not create a parallel save section in this data-only stage. Runtime persistence must be designed with the existing `WorldSimulation.campaign_dwellings` / `CampaignDwellingState` owner and the save/load workstream.

## First evidence-backed resident pass

The register now includes **28** explicitly identified residents across four source groups:

- Millbrook: 12 (eight named cottage residents share five newly authored cottages; Petra Hollis’s original house is preserved; four named service/workplace residents remain `todo_build_home`).
- Emberlode: 10 (five named service/workplace residents and five `home-1` through `home-5` residents).
- Silverhart: 3 (Osric Fenn, Greta Aldwyn and Tomlin Reed), each explicitly titled `Resident` and placed in a distinct source-authored outlying house.
- Hollowmere: 3 (Elder Marta Wynfield, Mira Ashbrook and Oskar Vinn), each with a source-authored house and a daily schedule that returns them home overnight.

The eight Millbrook cottage residents share five of the eight existing cottages: Iven and Rilla Noll share `millbrook-home-1`; Tom and Mae Ewer share `millbrook-home-3`; Elsin Ward occupies `millbrook-home-5`; Pate and Sella Durn share `millbrook-home-6`; and Nim Orrel occupies `millbrook-home-8`. These co-residence groupings do not assert family or marital relationships. Four Millbrook service/workplace residents and all ten Emberlode residents remain `todo_build_home` with their original source annotations preserved as provenance. The three Silverhart residents have one-to-one `home_id` assignments because the legacy source pairs each resident with a distinct outlying house, and the settlement layout contains matching stable house IDs. Those assignments do not create household memberships or bed assignments. Hollowmere’s three home records use stable building IDs paired to the original `setupVillageScene` carving definitions. The source identifies Marta’s House as her home and explicitly describes Mira’s and Oskar’s separate small homes; their daily schedules return each NPC to the corresponding home coordinates overnight. The layout records are integration-only identities (`render_shell: false`) so they do not create duplicate building shells over the existing Hollowmere regional presentation. No bed assignment is inferred. This is a resident classification and authored home mapping, not a claim that all 28 currently spawn in the world.

Millbrook’s legacy expansion source defined eight requested cottage sites, but those were not eight declarative Silverhart buildings. The original Hex-crpg script attempted to carve all eight dynamically and could shift them around obstructions. Silverhart now adopts five of those source-requested centres as stable authored buildings, while preserving Petra Hollis’s original house. The unused legacy sites are not represented as vacant Silverhart buildings because they have not been built.

The five new homes use stable IDs and source-requested centres:

| Silverhart building ID | Residents | Requested centre |
|---|---|---|
| `millbrook-home-1` | Iven Noll, Rilla Noll | `(-9,-374)` |
| `millbrook-home-3` | Tom Ewer, Mae Ewer | `(7,-375)` |
| `millbrook-home-5` | Elsin Ward | `(14,-360)` |
| `millbrook-home-6` | Pate Durn, Sella Durn | `(9,-353)` |
| `millbrook-home-8` | Nim Orrel | `(-10,-356)` |

The coordinates are the legacy builder’s requested centres relative to Millbrook’s source centre, now explicitly adopted in Silverhart’s static layout. Silverhart owns the resulting exact geometry, doors and approach paths; it does not port the legacy JavaScript site-search/timer logic. Petra’s `millbrook_house` remains unchanged and separate, making six houses in total. The five household groupings are co-residence only; no family or marital relationships and no bed assignments are inferred.

## Identity and placement reconciliation

The placement audit baseline is 94 rows across settlement, multi-story and campaign-owned sources, representing 83 unique placement IDs. Eleven IDs occur in both settlement and multi-story sources. These are exact identity overlaps (same stable ID and display name), not eleven additional people:

- Queen Seraphine Corrin
- Chancellor Merric Vane
- Court Wizard Thessaly
- Royal Guards Denna, Corwin, Ashe, Petra, Osric and Isolde
- Tessa Nightshade
- Corvin Ashe

The cross-source rows describe different placement contexts (settlement-level and interior-floor placement). They must remain one character identity in any resident register; do not create duplicate resident records. Whether their runtime placement lifecycle needs further deduplication is separate from residence authoring.

The supplemental named-NPC profile catalogue contains 62 entries; the monster profile catalogue is separate. The runtime character registry also contains an explicit legacy alias for the Bone Trader. The resident pass uses supplemental profiles whose source strings explicitly say `resident`, plus three legacy-roster identities with explicit `Resident` titles and a source-authored one-to-one house placement. It does not attempt to turn every placed actor, guard, quest actor or monster into a resident.

## Children: future-compatible, not currently authored

The game currently has no authored child NPCs. That remains intentional; this register must not create any.

The schema nevertheless supports future child residents without redesign:
- `life_stage` may be `adult` or `child`.
- A household may contain adults and children, with each person represented by their own canonical character ID.
- `relationships` supports directed `parent`, `child`, `guardian` and `ward` links, as well as spouse, sibling and housemate links. Every relationship needs provenance.
- Home and sleeping capacity must be modelled as physical sleeping places, not just rendered bed-object counts. Future children count against the same real household/sleeping-place constraints unless the authored location explicitly provides a different arrangement.
- Do not reserve imaginary child NPCs or populate family links now. When children are authored, add them as ordinary persistent residents with explicit adult/child life stage and authored parent/guardian links.

This makes future multi-generation households possible while keeping the current world child-free.

## Required review sequence

1. Reconcile the remaining placement and legacy-roster IDs to canonical character IDs, including race/gender checks where IDs differ.
2. Continue classifying persistent residents separately from quest-only, temporary, travelling and other non-resident actors.
3. For each confirmed persistent resident, either assign a plausible authored home or record `todo_build_home`; use `review_required` while evidence is incomplete.
4. Add household membership and family relationships only where supported by authored sources.
5. Review sleeping-place geometry, access and capacity before assigning beds. Do not fill the Emberlode bunkhouse simply because it has spare capacity.
6. Keep schedules, movement, sleep behaviour and mutable occupancy out of this data-only stage. Coordinate any later persistence changes with the existing save owner.

## Current scope

- No child NPCs are added.
- No NPC home, household, family relationship or bed is invented.
- Millbrook’s declarative settlement layout adds five homes and their approaches; Petra’s original house is unchanged. No runtime, save schema or schedule behaviour is changed.
