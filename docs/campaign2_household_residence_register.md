# Campaign 2 Household and Residence Register

**Status:** evidence-backed resident register; 28 explicit residents are classified, with 14 residents housed and 14 still needing homes. Millbrook has five authored homes, including three shared co-residence households. No family relationship, marriage or bed assignment is inferred.

## Design rule

A residence is a world fact, not a convenient place to store an NPC. Never assign a character to a building merely because it has spare capacity or is nearby. A workplace, guild room, guard post, inn, dungeon or public building is not automatically someone's home.

If the authored world has no sensible home for a persistent character, record `housing_status: "todo_build_home"` and leave `home_id` unset. This is an intentional world-building backlog item, not a failed attempt to reach complete coverage. Use `review_required` where the character's permanence or plausible residence has not yet been established. Use travelling, camping, barracks or institutional statuses only when the character's actual circumstances support them.

Do not infer family, household membership or parentage from surnames, titles, roles, factions, workplaces or map proximity. Relationship records need explicit authored provenance.

## Data contract

The source of truth is `data/campaign/campaign2_household_residences.json`.

- `households` define a stable co-residence group and its actual home building; they do not imply that members are related or married.
- `residents` map canonical character IDs to a housing status and, where appropriate, a household/home/bed.
- `housing_status: "housed"` means an authored `home_id` is assigned. Household membership may be authored independently of family relationships; neither implies a verified bed.
- `relationships` are explicit typed links between canonical character IDs and carry a source/provenance note.
- All IDs are stable lowercase identifiers. Never use display names, scene names or hex coordinates as identity.
- A home reference must resolve to a real authored building. A bed reference must resolve to a real sleeping object and remain within its authored capacity.
- A resident may be away from their home; current position and workplace do not change their residence.
- Do not create a parallel save section in this data-only stage. Runtime persistence must be designed with the existing `WorldSimulation.campaign_dwellings` / `CampaignDwellingState` owner and the save/load workstream.

## First evidence-backed resident pass

The register now includes **28** explicitly identified residents across four source groups:

- Millbrook: 12 (eight named cottage residents share five authored homes; four named service/workplace residents remain `todo_build_home`).
- Emberlode: 10 (five named service/workplace residents and five `home-1` through `home-5` residents).
- Silverhart: 3 (Osric Fenn, Greta Aldwyn and Tomlin Reed), each explicitly titled `Resident` and placed in a distinct source-authored outlying house.
- Hollowmere: 3 (Elder Marta Wynfield, Mira Ashbrook and Oskar Vinn), each with a source-authored house and a daily schedule that returns them home overnight.

The eight Millbrook cottage residents are assigned to five Silverhart-authored homes: the Nolls share one home, the Ewers share one, the Durns share one, and Elsin Ward and Nim Orrel each have an individual home. Four Millbrook service/workplace residents and all ten Emberlode residents remain `todo_build_home` with their original source annotations preserved as provenance. The three Silverhart residents have one-to-one `home_id` assignments because the legacy source pairs each resident with a distinct outlying house, and the settlement layout contains matching stable house IDs. These assignments do not create household memberships or bed assignments. Hollowmere’s three home records use stable building IDs paired to the original `setupVillageScene` carving definitions. The source identifies Marta’s House as her home and explicitly describes Mira’s and Oskar’s separate small homes; their daily schedules return each NPC to the corresponding home coordinates overnight. The layout records are integration-only identities (`render_shell: false`) so they do not create duplicate building shells over the existing Hollowmere regional presentation. No bed assignment is inferred. This is a resident classification and authored home mapping, not a claim that all 28 currently spawn in the world.

Millbrook's legacy source includes a later settlement expansion in `millbrookExpansion.js`. Its `expand()` specification creates eight cottages with stable source IDs `millbrook-home-1` through `millbrook-home-8`; `millbrookContent.js` maps Iven Noll, Rilla Noll, Tom Ewer, Mae Ewer, Elsin Ward, Pate Durn, Sella Durn and Nim Orrel to those exact building IDs. The target layout now carries stable IDs `millbrook_home_1` through `millbrook_home_8`, the source-relative anchor offsets and the source's `findSite` search rule. The source runtime may shift a building from its desired anchor when terrain blocks the footprint; the target records the authored desired anchors and flags that placement rule rather than claiming the dynamic result was a fixed source coordinate. The static 3D adaptation pins those anchors for now; entrance/path placement still needs visual and in-world validation.

The four Millbrook service residents (Edda Crowl, Bran Tallow, Brother Cale and Marda Pell) remain without a home assignment. Their source buildings are an inn, smithy, chapel and barn; these are workplaces/public buildings, not automatically personal homes. The four service-building footprints are outside this housing assignment change. Emberlode's five source cottages remain absent from its current target layout, so all ten Emberlode residents remain `todo_build_home`. Its bunkhouse is not a default catch-all home. No other `home_id` is set.

Millbrook has three explicitly authored co-residence groupings for the Nolls, Ewers and Durns. These are household/home-sharing decisions, not claims of marriage or kinship. Iven Noll refers to a wife in dialogue but does not name her; the register therefore does not identify Rilla as his spouse. The Ewer and Durn relationships are also unspecified. `relationships` remains empty. Silverhart home assignments remain location facts only and do not imply that those residents live alone.

## Millbrook home and household reconciliation

The legacy source contains eight named cottage IDs and maps one named resident to each ID. That mapping is useful evidence for the eight residents and their occupations, but Silverhart does not reproduce the one-person/one-cottage arrangement. The target is authored declaratively in `data/world/campaign2_settlement_layouts.json`; the old JavaScript files are consulted only for resident identity, dialogue IDs and source anchor provenance. No legacy JavaScript placement or timer logic is ported.

Silverhart groups the same-surname pairs into shared homes, without asserting that they are spouses, siblings or otherwise related:

| Silverhart home | Residents | Legacy anchor provenance |
|---|---|---|
| `millbrook_noll_house` | Iven Noll, Rilla Noll | `millbrook-home-1`, `millbrook-home-2` |
| `millbrook_ewer_house` | Tom Ewer, Mae Ewer | `millbrook-home-3`, `millbrook-home-4` |
| `millbrook_durn_house` | Pate Durn, Sella Durn | `millbrook-home-6`, `millbrook-home-7` |
| `millbrook_elsin_ward_house` | Elsin Ward | `millbrook-home-5` |
| `millbrook_nim_orrel_house` | Nim Orrel | `millbrook-home-8` |

The paired-home locations are Silverhart-authored placements between the two legacy anchor positions; they are not claimed to be coordinates produced by the legacy runtime. Elsin and Nim retain individual homes. This leaves five Millbrook resident homes rather than eight.

Iven's dialogue says he has a wife but does not name her. Rilla's shared surname is not enough to identify her as that wife. Likewise, the Ewer and Durn pairs are co-residents by authored settlement design, but their exact relationships remain unspecified. The household register records who shares a home; the `relationships` array remains empty until family or partnership links are deliberately authored.

The old `millbrookExpansion.js` code dynamically searched for alternate sites and selected doors/paths at runtime. Silverhart does not copy that algorithm or its `findSite` metadata. The layout JSON contains only authored building definitions, positions and source provenance; shared Silverhart building systems construct and index them. These new cottage door markers are still presentation defaults, and the approach paths/entrances require visual and in-world validation. If automatic obstruction-aware placement is needed later, it belongs in a shared settlement placement system, not a settlement-specific JavaScript expansion.

The four Millbrook service residents (Edda Crowl, Bran Tallow, Brother Cale and Marda Pell) remain without a home assignment. Their source buildings are an inn, smithy, chapel and barn; these are workplaces/public buildings, not automatically personal homes. The four public/service building footprints are not added by this housing change.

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
- No map, runtime, save schema or schedule behaviour is changed.
