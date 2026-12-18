# Campaign 2 Housing Completion Audit

**Audit date:** 2026-12-18  
**Baseline:** `dev` at `fb9ef97879f343bcf7ab2192c5aa58a86d3ae9a9`  
**Scope:** source-backed Emberlode and Millbrook residence evidence, plus a physical review of Emberlode's existing bunkhouse bed objects.  
**Change type:** evidence and implementation-plan documentation only. No world layout, resident assignment, runtime, save or schedule behaviour is changed.

## Executive findings

1. The current residence register contains 28 explicitly identified residents: 14 housed and 14 recorded as `todo_build_home`.
2. The legacy `Hex-crpg/emberlodeExpansion.js` explicitly defines five additional cottage sites and assigns one named resident to each. Those sites are dynamically carved and may shift around obstructions in the legacy runtime; they are not currently authored as Silverhart buildings.
3. The five Emberlode cottage residents are Jory Kest, Elka Marrow, Perrin Doss, Nessa Vane and Cal Wren. The source explicitly says Elka Marrow is Bettina Marrow's sister. This is evidence of kinship, but it does not establish that Bettina lives with Elka.
4. Five other Emberlode named residents are associated with public/service buildings (assay office, smithy, store, alehouse and shrine). The source does not identify those workplaces as their homes. They should remain `todo_build_home` until a home is explicitly authored or otherwise evidenced.
5. Millbrook's four service residents (Edda Crowl, Bran Tallow, Brother Cale and Marda Pell) likewise have workplace/building associations but no explicit home assignments. Edda's dialogue mentions beds upstairs at the inn; it does not say she lives there. Do not convert that clue into a residence fact.
6. Emberlode's existing bunkhouse has four authored bunk objects with a nominal capacity of eight places. That is not verified sleeping capacity: the objects are visual-only, have no bed interaction or occupancy model, and two bunk object cells are on the room's generated wall ring.

## Emberlode source-backed cottages

The legacy expansion source defines these cottage specifications relative to `campaign2EmberlodeCenter`:

| Legacy site | Resident | Requested offset | Requested Silverhart centre |
|---|---|---:|---:|
| `home-1` | Jory Kest | (-20,-1) | (-276,21) |
| `home-2` | Elka Marrow | (21,-2) | (-235,20) |
| `home-3` | Perrin Doss | (20,14) | (-236,36) |
| `home-4` | Nessa Vane | (-20,13) | (-276,35) |
| `home-5` | Cal Wren | (-4,22) | (-260,44) |

The Silverhart Emberlode centre is `(-256,22)`. The coordinates above are the legacy builder's requested centres translated into Silverhart's current axial coordinate frame.

The legacy `findSite()` checks the requested footprint and its wall ring, rejects blocked terrain, tile objects and nearby existing interior regions, then searches outward up to radius 14 if necessary. Therefore the requested centres are source evidence, not proof that the legacy runtime always carved each house at exactly that centre.

**Implementation direction:** author these five as ordinary stable Silverhart house definitions at the source-requested centres, with explicit doors and connected approaches, after validating the footprints against the current terrain and existing settlement geometry. Do not port the legacy dynamic site-search, timer or separate expansion runtime. The settlement layout and shared world systems must own the buildings like every other settlement.

The five service residents are:

| Resident | Legacy role/building | Housing conclusion |
|---|---|---|
| Mara Quill | Mine Assayer / assay office | Workplace known; home unknown |
| Hobb Fen | Toolsmith / smithy | Workplace known; home unknown |
| Dorrin Slate | Supply Keeper / store | Workplace known; home unknown |
| Tansy Pike | Alewife / Crooked Pick | Workplace known; home unknown |
| Sister Anwen | Shrine Keeper / shrine | Workplace known; home unknown |

Do not assign these five to their work buildings or to the bunkhouse by convenience. If later world design chooses a bunkhouse or another communal arrangement, record that as an explicit authored decision rather than source-derived fact.

## Millbrook service residents

The legacy `millbrookContent.js` associates these residents with service buildings:

| Resident | Role | Evidence and limitation |
|---|---|---|
| Edda Crowl | Innkeeper | The Northbound Hare has beds upstairs, but the source does not assign Edda one or say she resides there. |
| Bran Tallow | Village Smith | Smithy workplace only; no residence or overnight schedule found. |
| Brother Cale | Chapel Keeper | Chapel role only; no residence or overnight schedule found. |
| Marda Pell | Storehouse/barn resident | Workplace/building association only; no residence or overnight schedule found. |

Current conclusion: all four remain `todo_build_home`. Do not assign Edda to an upstairs inn room, Bran to the smithy, Cale to the chapel or Marda to the storehouse without further authored evidence or a deliberate world-design decision.

## Emberlode bunkhouse: physical sleeping-capacity review

Current Silverhart source data:

- Location: `emberlode_bunkhouse`, centre `(-252,28)`.
- Room: one authored room with half-width 3 and half-height 2.
- Entrance: `emberlode_bunkhouse_north_door` at `(-252,26)`.
- Beds: four objects, `emberlode_bunk_01` through `emberlode_bunk_04`.
- Each object is typed `bunk`, for a nominal total of eight sleeping places.

The current floor builder adds room floor cells and their wall ring, then promotes every authored tile-object position to a walkable floor cell. With the current source-building row shift, two bunk positions (`(-250,27)` and `(-254,29)`) and the north door position are on the generated wall ring before tile-object promotion. This is a geometry warning, not by itself proof that the rendered bed meshes visibly intersect the walls.

The current physical-object presenter creates bed art but does not add an interaction area or collision shape for beds. The multi-story runtime's `interact_with_tile_object()` does not implement a bed action; bed objects fall through to the unsupported-read path. The housing audit counts bunk capacity but does not validate a usable sleeping surface, clear approach, animation space, or occupancy.

Consequently, **eight is a nominal authored bunk capacity, not eight verified usable or assignable sleeping places**.

Before assigning residents to these bunks:
1. Capture a current in-game bunkhouse render and inspect all four bed placements against walls, door clearance and walking space.
2. Ensure every bed footprint is fully inside the room and has a reachable approach cell; avoid relying on tile-object promotion to turn wall-ring cells into floor.
3. Define two distinct stable sleeping-place IDs per bunk if the bunk really supports two occupants.
4. Add actual sleep/bed interaction and occupancy rules under the authoritative simulation state. Reuse the existing `WorldSimulation.campaign_dwellings` / `CampaignDwellingState` save ownership where semantics fit; do not add a parallel housing save section.
5. Add tests for bed-to-place capacity, duplicate occupancy, reachable access, and save/restore. A bed mesh count alone must not be reported as sleeping capacity.

No NPC is assigned to the bunkhouse by this audit.

## Current totals and what changes next

The merged register currently remains:

| Classification | Count |
|---|---:|
| Explicit residents | 28 |
| Housed | 14 |
| `todo_build_home` | 14 |

If the five source-backed Emberlode cottages are implemented and the five cottage residents are assigned to them, the register would become 19 housed and 9 still needing homes. That is a prospective count, not the current state of `dev`.

The nine remaining home gaps would then be the four Millbrook service residents and five Emberlode service residents. They should remain visible as world-building tasks until suitable homes are authored or source evidence is found.

## Integration sequencing

PR #961 is the original integration branch and is now superseded for reconciliation purposes by draft PR #977, `Reconcile unified world population and housing with current dev`. PR #977 is based on the current `dev` head, preserves the five Millbrook cottages from #940, and carries the expanded 29-resident register plus the world-population/Hollowmere streaming changes. It is still unmerged and its fresh validation is running. Keep the five-cottage Emberlode implementation behind #977's validation and integration; do not edit the shared settlement/residence/audit files in parallel.

After PR #977 is validated and merged into `dev`:
1. Add the five static Emberlode cottage buildings and connected approaches.
2. Assign Jory, Elka, Perrin, Nessa and Cal to those authored homes; record Elka/Bettina's explicitly sourced sibling relationship only through the existing typed, provenance-backed relationship contract.
3. Keep the five Emberlode service residents and four Millbrook service residents as `todo_build_home` unless better evidence or an explicit design decision is available.
4. Correct and visually validate the bunkhouse geometry before claiming eight usable sleeping places.
5. Re-run the complete resident, identity, placement, capacity and save/load audits.

## Explicit non-goals

- No service resident is assigned to a workplace as a home.
- No Millbrook service home or Emberlode service home is invented.
- No resident is assigned to the bunkhouse.
- No family relationship is inferred from names or co-location.
- No bed occupancy, sleeping schedule, sleep animation or save schema is changed.
- No Emberlode house geometry is added by this documentation-only audit.
