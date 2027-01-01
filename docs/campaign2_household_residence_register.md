# Campaign 2 Household and Residence Register

**Status:** evidence-backed resident register; 29 explicit residents are classified, with 15 assigned homes and 14 still needing homes. “Housed” means a home is assigned; it does not mean the actor is currently spawned or physically occupying it. Millbrook retains Petra Hollis’s original house and now has five source-positioned cottages for eight named residents. The three unoccupied legacy cottage sites are not added. No family relationship, marriage or bed assignment is inferred.

## Design rule

A residence is a world fact, not a convenient place to store an NPC. Never assign a character to a building merely because it has spare capacity or is nearby. A workplace, guild room, guard post, inn, dungeon or public building is not automatically someone's home.

If the authored world has no sensible home for a persistent character, record `housing_status: "todo_build_home"` and leave `home_id` unset. This is an intentional world-building backlog item, not a failed attempt to reach complete coverage. Use `review_required` where the character's permanence or plausible residence has not yet been established. Use travelling, camping, barracks or institutional statuses only when the character's actual circumstances support them.

Do not infer family, household membership or parentage from surnames, titles, roles, factions, workplaces or map proximity. Relationship records need explicit authored provenance.

## Data contract

The source of truth is `data/campaign/campaign2_household_residences.json`.

- `households` define a stable co-residence group and its existing home building; they do not imply that members are related or married.
- `vacant_dwellings` records existing unoccupied dwellings and their source locations without creating or moving map geometry.
- `residents` map canonical character IDs to a housing status and, where appropriate, a household/home/bed.
- `housing_status: "housed"` means an authored `home_id` is assigned. Household membership may be authored independently of family relationships; neither implies a verified bed.
- `relationships` are explicit typed links between canonical character IDs and carry a source/provenance note.
- All IDs are stable lowercase identifiers. Never use display names, scene names or hex coordinates as identity.
- A home reference must resolve to a real authored building. A bed reference must resolve to a real sleeping object and remain within its authored capacity.
- A resident may be away from their home; current position and workplace do not change their residence.
- Do not create a parallel save section in this data-only stage. Runtime persistence must be designed with the existing `WorldSimulation.campaign_dwellings` / `CampaignDwellingState` owner and the save/load workstream.

## First evidence-backed resident pass

The register now includes **29** explicitly identified residents across four source groups:

- Millbrook: 13 (Petra Hollis is assigned to her preserved original house; eight named cottage residents share five additional cottages; four named service/workplace residents remain `todo_build_home`).
- Emberlode: 10 (five named service/workplace residents and five `home-1` through `home-5` residents).
- Silverhart: 3 (Osric Fenn, Greta Aldwyn and Tomlin Reed), each explicitly titled `Resident` and assigned to a distinct source-authored outlying house. These three identities are still legacy-roster-only and need current runtime profiles and world placements.
- Hollowmere: 3 (Elder Marta Wynfield, Mira Ashbrook and Oskar Vinn), each with a source-authored house and a daily schedule that returns them home overnight.

Petra Hollis remains in her source-authored `millbrook_house`. The eight Millbrook cottage residents share five additional homes: Iven and Rilla Noll share `millbrook_home_1`; Tom and Mae Ewer share `millbrook_home_3`; Elsin Ward occupies `millbrook_home_5`; Pate and Sella Durn share `millbrook_home_6`; and Nim Orrel occupies `millbrook_home_8`. These co-residence groupings do not assert family or marital relationships. Four Millbrook service/workplace residents and all ten Emberlode residents remain `todo_build_home` with their original source annotations preserved as provenance. The three Silverhart residents have one-to-one `home_id` assignments because the legacy source pairs each resident with a distinct outlying house, and the settlement layout contains matching stable house IDs. Those assignments do not create household memberships or bed assignments. Hollowmere’s three home records use stable building IDs paired to the original `setupVillageScene` carving definitions. The source identifies Marta’s House as her home and explicitly describes Mira’s and Oskar’s separate small homes; their daily schedules return each NPC to the corresponding home coordinates overnight. The layout records are integration-only identities (`render_shell: false`) so they do not create duplicate building shells over the existing Hollowmere regional presentation. No bed assignment is inferred. This is a resident classification and authored home mapping, not a claim that all 29 currently spawn in the world. The current placement cross-check finds only four matching residents in world actor placement sources: Petra Hollis and the three Hollowmere locals. The 22 Millbrook/Emberlode profile-backed residents have no world placements yet; the three Silverhart names exist only in the legacy named-NPC roster and still need runtime character profiles as well as placements.

Millbrook’s five occupied legacy cottage IDs are now represented as stable building records in `data/world/campaign2_settlement_layouts.json`. The existing `millbrook_house` is preserved for Petra Hollis; five new cottages are added at the source-requested centres for the Noll, Ewer, Ward, Durn and Orrel households. The geometry is authored directly in settlement data; the legacy JavaScript `findSite`/timer logic is not ported.

The four Millbrook service residents (Edda Crowl, Bran Tallow, Brother Cale and Marda Pell) remain without a home assignment. Their source buildings are an inn, smithy, chapel and barn; these are workplaces/public buildings, not automatically personal homes. The four service-building footprints are outside this housing assignment change. Emberlode's five source cottages remain absent from its current target layout, so all ten Emberlode residents remain `todo_build_home`. Its bunkhouse is not a default catch-all home. No other `home_id` is set.

Millbrook has three explicitly authored co-residence groupings for the Nolls, Ewers and Durns. These are household/home-sharing decisions, not claims of marriage or kinship. Iven Noll refers to a wife in dialogue but does not name her; the register therefore does not identify Rilla as his spouse. The Ewer and Durn relationships are also unspecified. `relationships` remains empty. Silverhart home assignments remain location facts only and do not imply that those residents live alone.

## Millbrook home and household reconciliation

The legacy source contains eight named cottage IDs and maps one named resident to each ID. The user authorised adding the five homes needed for the eight residents because the current Silverhart map contained only one Millbrook house. The original expansion source explicitly says to preserve Petra Hollis's existing house; that building remains separate.

The five occupied legacy cottage IDs are now authored in the Silverhart settlement layout at their source-requested world axial centres. Their stable IDs and source-derived positions are:

| Building ID | Centre (q,r) | Residents |
|---|---:|---|
| `millbrook_home_1` | (-9,-374) | Iven Noll, Rilla Noll |
| `millbrook_home_3` | (7,-375) | Tom Ewer, Mae Ewer |
| `millbrook_home_5` | (14,-360) | Elsin Ward |
| `millbrook_home_6` | (9,-353) | Pate Durn, Sella Durn |
| `millbrook_home_8` | (-10,-356) | Nim Orrel |

The five records use the original Millbrook cottage style, a 5-by-5 axial footprint, a source-positioned door, fireplace and single-room timber interior metadata. Their positions are taken from `millbrookExpansion.js` relative to the original Millbrook centre `{q:1,r:-366}`; no runtime site search or random relocation is used.

Petra Hollis's existing `millbrook_house` remains at centre (1,-366), with its original door and fireplace. The residence register assigns Petra to that building based on the expansion source's explicit instruction to preserve her existing house. This preserves the existing NPC placement and building identity.

The three other legacy cottage IDs (`millbrook-home-2`, `millbrook-home-4` and `millbrook-home-7`) are not built and are not listed as vacant dwellings. The current map had one house, not eight; the agreed target was five additional cottages for the eight named residents, not restoration of all eight legacy slots. No empty cottage shells are invented.

The co-residence groups are not family assertions. Iven's dialogue says he has a wife but does not name her; Rilla is not automatically recorded as his spouse. The Ewer and Durn relationships are also unspecified. `relationships` remains empty, and no beds are assigned. The four Millbrook service residents (Edda Crowl, Bran Tallow, Brother Cale and Marda Pell) remain without home assignments: their source buildings are an inn, smithy, chapel and barn, which are workplaces/public buildings rather than automatically personal homes.

The old `millbrookExpansion.js` code dynamically searched for alternate sites and connected doors at runtime. Silverhart uses stable, authored building records instead. The original requested centres and door positions are now explicit map data, not runtime search results.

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
- Home assignments and co-residence groups are evidence-backed; no family relationship, marriage or bed assignment is invented.
- Millbrook's five additional cottage shells and authored doors are map changes. No other settlement geometry is changed.
- No NPC runtime spawning, schedules, sleep behaviour, save schema or mutable occupancy behaviour is changed.
