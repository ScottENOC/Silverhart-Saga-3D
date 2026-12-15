# Campaign 2 Household and Residence Register

**Status:** evidence-backed resident register; 28 explicit residents are classified, with 14 residents assigned to source-authored homes and 14 residents still needing homes. No home, household, bed or family relationship has been invented.

## Design rule

A residence is a world fact, not a convenient place to store an NPC. Never assign a character to a building merely because it has spare capacity or is nearby. A workplace, guild room, guard post, inn, dungeon or public building is not automatically someone's home.

If the authored world has no sensible home for a persistent character, record `housing_status: "todo_build_home"` and leave `home_id` unset. This is an intentional world-building backlog item, not a failed attempt to reach complete coverage. Use `review_required` where the character's permanence or plausible residence has not yet been established. Use travelling, camping, barracks or institutional statuses only when the character's actual circumstances support them.

Do not infer family, household membership or parentage from surnames, titles, roles, factions, workplaces or map proximity. Relationship records need explicit authored provenance.

## Data contract

The source of truth is `data/campaign/campaign2_household_residences.json`.

- `households` define a stable household identity and its actual home building.
- `residents` map canonical character IDs to a housing status and, where appropriate, a household/home/bed.
- `housing_status: "housed"` means a source-backed `home_id` is assigned; it does not imply known household membership or a verified bed.
- `relationships` are explicit typed links between canonical character IDs and carry a source/provenance note.
- All IDs are stable lowercase identifiers. Never use display names, scene names or hex coordinates as identity.
- A home reference must resolve to a real authored building. A bed reference must resolve to a real sleeping object and remain within its authored capacity.
- A resident may be away from their home; current position and workplace do not change their residence.
- Do not create a parallel save section in this data-only stage. Runtime persistence must be designed with the existing `WorldSimulation.campaign_dwellings` / `CampaignDwellingState` owner and the save/load workstream.

## First evidence-backed resident pass

The register now includes **28** explicitly identified residents across four source groups:

- Millbrook: 12 (eight residents assigned to the eight source-authored cottages; four named service/workplace residents remain `todo_build_home`).
- Emberlode: 10 (five named service/workplace residents and five `home-1` through `home-5` residents).
- Silverhart: 3 (Osric Fenn, Greta Aldwyn and Tomlin Reed), each explicitly titled `Resident` and placed in a distinct source-authored outlying house.
- Hollowmere: 3 (Elder Marta Wynfield, Mira Ashbrook and Oskar Vinn), each with a source-authored house and a daily schedule that returns them home overnight.

The eight Millbrook cottage residents are assigned to their matching source-authored home IDs. Four Millbrook service/workplace residents and all ten Emberlode residents remain `todo_build_home` with their original source annotations preserved as provenance. The three Silverhart residents have one-to-one `home_id` assignments because the legacy source pairs each resident with a distinct outlying house, and the settlement layout contains matching stable house IDs. These assignments do not create household memberships or bed assignments. Hollowmere’s three home records use stable building IDs paired to the original `setupVillageScene` carving definitions. The source identifies Marta’s House as her home and explicitly describes Mira’s and Oskar’s separate small homes; their daily schedules return each NPC to the corresponding home coordinates overnight. The layout records are integration-only identities (`render_shell: false`) so they do not create duplicate building shells over the existing Hollowmere regional presentation. No household membership or bed is inferred. This is a resident classification and evidence-backed home mapping, not a claim that all 28 currently spawn in the world.

Millbrook's legacy source includes a later settlement expansion in `millbrookExpansion.js`. Its `expand()` specification creates eight cottages with stable source IDs `millbrook-home-1` through `millbrook-home-8`; `millbrookContent.js` maps Iven Noll, Rilla Noll, Tom Ewer, Mae Ewer, Elsin Ward, Pate Durn, Sella Durn and Nim Orrel to those exact building IDs. The target layout now carries stable IDs `millbrook_home_1` through `millbrook_home_8`, the source-relative anchor offsets and the source's `findSite` search rule. The source runtime may shift a building from its desired anchor when terrain blocks the footprint; the target records the authored desired anchors and flags that placement rule rather than claiming the dynamic result was a fixed source coordinate. The static 3D adaptation pins those anchors for now; entrance/path placement still needs visual and in-world validation.

The four Millbrook service residents (Edda Crowl, Bran Tallow, Brother Cale and Marda Pell) remain without a home assignment. Their source buildings are an inn, smithy, chapel and barn; these are workplaces/public buildings, not automatically personal homes. The four service-building footprints are outside this housing assignment change. Emberlode's five source cottages remain absent from its current target layout, so all ten Emberlode residents remain `todo_build_home`. Its bunkhouse is not a default catch-all home. No other `home_id` is set.

The profiles share surnames in places, but the source annotations do not establish family relationships. The relationship and household arrays therefore remain empty. The eight Millbrook and three Silverhart home assignments are location facts only; they do not imply that those characters live alone.

## Millbrook source-house reconciliation

The source expansion defines eight cottage IDs and desired offsets from `campaign2MillbrookCenter`:

| Source building ID | Resident | Source-relative anchor |
|---|---|---:|
| `millbrook-home-1` | Iven Noll | (-10, -8) |
| `millbrook-home-2` | Rilla Noll | (-3, -10) |
| `millbrook-home-3` | Tom Ewer | (6, -9) |
| `millbrook-home-4` | Mae Ewer | (12, -4) |
| `millbrook-home-5` | Elsin Ward | (13, 6) |
| `millbrook-home-6` | Pate Durn | (8, 13) |
| `millbrook-home-7` | Sella Durn | (-2, 14) |
| `millbrook-home-8` | Nim Orrel | (-11, 10) |

The resident-to-building mapping is explicit in the keyed `specs` table in `millbrookContent.js`; `populate()` matches each building's ID and sets `millbrookBuildingId` on the corresponding resident. The building offsets and source `findSite` fallback are in `millbrookExpansion.js:expand`. The target uses underscore-form stable building IDs and retains the exact source-relative offsets. The source's site search can shift a building up to ten hexes when terrain or another interior blocks the desired footprint; the target records this policy and uses the desired anchor as its static 3D position. The source also chooses a road-facing door dynamically and connects it to an existing path. The target's east-facing door markers are provisional 3D presentation defaults, not claims about the source's final road-facing door cells; exact door and route resolution remains for the later entrance/playability pass.

The source expansion separately creates an inn, smithy, chapel and barn. They are not personal homes by default, so Edda Crowl, Bran Tallow, Brother Cale and Marda Pell remain unassigned. The four public/service building footprints are not added by this housing-only change.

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
