# Campaign 2 NPC Housing, Family and Sleeping-Capacity Audit

**Audit date:** 2026-12-12  
**Baseline:** `dev` at the time this audit branch was created  
**Scope:** authored Campaign 2 NPC identity/placement data, settlement layouts, multi-story interiors and the existing campaign-owned placement registry.  
**Change type:** documentation only. No runtime, NPC, map, save or schedule behaviour is changed by this audit.

## Current follow-up — 2026-12-16

The initial findings above describe the 2026-12-12 baseline. Subsequent reviewed data work and the Millbrook map update change the current status:

- `data/campaign/campaign2_household_residences.json` now classifies 29 evidence-backed residents.
- 15 residents have authored home assignments: eight Millbrook cottage residents across five cottages, Petra Hollis in her preserved original Millbrook house, three Silverhart residents in their source-authored houses, and three Hollowmere residents in their source-authored houses.
- 14 residents remain `todo_build_home`: four Millbrook service/workplace residents and ten Emberlode residents. No unsuitable workplace or bunkhouse has been assigned as a home.
- Home assignment is not live occupancy. Only four of the 29 register IDs currently have matching world placements: Petra Hollis and the three Hollowmere locals. The 22 Millbrook/Emberlode residents have profiles but no world placements; Osric Fenn, Greta Aldwyn and Tomlin Reed are legacy-roster-only and still need runtime profiles and placements.
- Millbrook's current target map previously had only Petra Hollis's `millbrook_house`. Five additional source-positioned cottage buildings are now represented at the five occupied legacy home sites. The other three legacy cottage sites are not created as vacant buildings because the approved target was five additional homes, not a full eight-cottage restoration.
- The Millbrook co-residence groups record who shares a dwelling, not kinship or marriage. The `relationships` collection remains empty, and no bed assignments are inferred.
- The register remains authored data only. It is not yet wired to a generic NPC residence/schedule runtime; that requires the separate world-character population and housing-runtime migration. Existing `CampaignDwellingState` remains the authoritative owner for player-owned dwellings and its existing resident records. Do not add a parallel save section.

The current authoritative allocation and map references are documented in [Campaign 2 Household and Residence Register](campaign2_household_residence_register.md). This follow-up does not claim that every resident is currently spawned as a live `CharacterState`; the current cross-check finds only four matching placements out of 29. The remaining 25 must be authored/ported into the world population before their residence assignments can represent live residents.

## Executive findings

1. **There is no authored NPC-to-home assignment contract in the data examined.** Settlement NPC records describe identity, role, dialogue, equipment and position. Multi-story actor records describe identity and a position on a floor. Neither carries a home/building/room/bed assignment.
2. **There is no authored family or household relationship graph in the examined NPC data.** Names and narrative titles suggest possible relationships, but they are not machine-readable relationships and must not be turned into gameplay facts without source confirmation.
3. **There is no authored bed occupancy data.** Beds are map objects, not assigned sleeping places. The four Emberlode bunks provide eight physical places, but the data does not say who sleeps there.
4. **The current authored multi-story bed inventory is 12 bed objects / 16 nominal sleeping places**, assuming each bunk has two places and each untyped bed defaults to one. This is physical capacity only, not a count of available or occupied beds.
5. **NPC identity and placement are split across several sources and identifier namespaces.** A future housing system needs a stable character-ID crosswalk before assigning residents; it must not use display names, scene names or hex coordinates as identity.

## Data inspected

- `data/world/campaign2_settlement_layouts.json` — 11 settlement/site definitions, 68 settlement NPC entries and 71 building entries.
- `data/world/campaign2_multistory_locations.json` — 71 multi-story location definitions; 23 authored floor-actor entries.
- `data/campaign/campaign2_named_npc_placements.json` — 3 campaign-owned interior placement entries.
- `data/characters/legacy_named_npcs.json` — 98 legacy named-NPC identity records.
- `data/characters/campaign2_named_npc_profiles.json` — 62 supplemental named-NPC profiles.
- `data/characters/hollowmere_npcs.json` — 22 Hollowmere runtime character entries, including companions, player/monster entries and village actors.
- `scripts/world/campaign2_campaign_npc_placement_registry.gd` — loads campaign-owned placements keyed by `location_id + floor`; it is a placement registry, not a home or household registry.
- `scripts/world/campaign2_multistory_location_runtime.gd` — builds floor presentations and registers persistent world objects; it does not assign NPC homes or bed occupancy.

These collections overlap and use different ID forms. Their counts must **not** be added together as if they were a single unique-NPC census.

## Current authored placement picture

There are 68 settlement NPC rows, 23 multi-story actor rows and 3 campaign-owned interior placement rows: 94 rows in total. Eleven actor IDs occur in both settlement and multi-story placement data, leaving 83 distinct placement IDs across those three placement sources.

The overlap is expected for actors represented in both an exterior settlement and their interior/work location. It is not evidence of two separate people. Examples include Queen Seraphine and the palace guards, Court Wizard Thessaly, Chancellor Merric Vane, Tessa Nightshade and Corvin Ashe. Any future character registry must resolve these as the same actor using stable IDs.

### Emberlode

The settlement NPC list contains:
- Corran Vale — Foreman of Emberlode
- Bettina Marrow — Miner
- Rennik Coalmarrow — Fence

The multi-story `emberlode_bunkhouse` has no authored actors in its floor definition. It contains four bunk objects:
- `emberlode_bunk_01`
- `emberlode_bunk_02`
- `emberlode_bunk_03`
- `emberlode_bunk_04`

Each bunk has nominal capacity two: **eight physical sleeping places**. No record assigns Corran, Bettina, Rennik, or any other NPC to the bunkhouse or to an individual bunk. Their presence in the Emberlode settlement roster does not establish residency.

### Other explicit multi-story beds

| Location | Bed objects | Nominal places | Notes |
|---|---:|---:|---|
| Emberlode bunkhouse | 4 bunks | 8 | Two places per bunk |
| Reddale smithy | 1 | 1 | `smithy_bed`; no resident assigned |
| Silverhart palace | 1 | 1 | `queen_chambers_bed`; no resident assigned |
| Silverhart palace barracks, upper floor | 4 | 4 | Three guards are placed on the ground floor; no bed assignments |
| Silverhart clothier | 1 | 1 | `clothier_bed`; no resident assigned |
| Silverhart magic shop | 1 | 1 | `magic_shop_bed`; no resident assigned |
| **Total** | **12** | **16** | Physical capacity only |

The untyped bed objects are treated as single beds by the current presentation default. The table records authored objects, not verified usable sleeping positions after collision, access or gameplay checks.

No explicit bed objects were found in the settlement-layout building records inspected; those records describe building/interior construction separately from the multi-story tile-object bed inventory. This does not prove that no decorative bed mesh exists in any scene or asset.

### Other multi-story actor placements

The 23 actor rows include the Deepholds king, guards, trader, runesmith and foreman; Silverhart palace/guard/wizard/chancellor actors; thieves' guild actors; and actors in the barrow, crypt and Silver Flame chapterhouse.

These records contain floor placement and identity/dialogue information, not residential addresses. A workplace, throne room, guild room or dungeon placement must not be interpreted as a home.

### Campaign-owned placements

The separate placement file currently adds High Cleric Adelram in the Grand Cathedral, Baron Corwin Aldervale in Reddale Manor and Guildmaster Petra Voss in the Reddale Guildhouse. These are interior actor placements only. They do not establish where those characters live.

## Family and household relationships

No explicit `family`, `relationship`, `parent_id`, `child_id`, `spouse_id`, `household_id` or equivalent relationship fields were present in the examined roster/profile/placement records.

One tempting candidate is **Hendra Wells and Tam Wells**: the supplemental identity data calls Hendra a “Worried Mother” and Tam a “Village Boy”, and their surnames match. The current structured records do not contain a formal Hendra-to-Tam parent/child link. Treat this as a source-confirmation item, not an established relationship.

Likewise, shared surnames, titles such as “steward”, “resident” or “guard”, faction membership, and proximity on the map are not sufficient evidence of kinship or a shared household.

## Identity and data-quality risks

- The same actor can appear in more than one placement source. Placement rows must resolve to one canonical character record rather than spawning a second person.
- Some placement IDs differ from profile IDs. For example, profile IDs may include race/gender suffixes while settlement or interior IDs use shorter campaign IDs. A verified crosswalk is required; fuzzy matching on names is unsafe.
- Two Deepholds actors are both displayed as **Hall Guard** (`hall_guard_01`, `hall_guard_02`). They are distinct stable IDs but not individually named in their display identity. This conflicts with the desired authored-NPC identity standard and should be resolved as a separate identity/content task rather than hidden inside a housing change.
- Bed IDs are stable object IDs, but none currently serves as an assigned resident/occupancy ID.
- The campaign placement registry is keyed by location and floor. It does not provide a household model, residential assignment, sleep schedule or occupancy validation.

## Recommended implementation boundary

Do not add home fields directly to map-only floor geometry or infer homes from where an NPC currently stands. Keep the concerns separated:

1. **Canonical identity crosswalk:** one stable campaign character ID per person, with explicit aliases from legacy/profile/placement IDs. Validate that every authored actor placement resolves unambiguously.
2. **Residential assignment data:** map a character ID to a stable building/home ID, optionally a household ID and room/bed preference. First assess whether the existing `CampaignDwellingState` resident model can own the assignment; do not create a parallel housing subsystem without a clear domain reason. Use stable IDs, not scene names or hex coordinates.
3. **Household/family data:** explicit typed relationship edges (for example parent, child, spouse, sibling, guardian, housemate), each with provenance or an authored source reference. Do not infer relationships from surnames.
4. **Sleeping-place model:** stable bed/sleeping-place IDs, capacity and access constraints. A bunk should expose two distinct sleeping places even though it is one rendered bed object.
5. **Occupancy and schedules:** distinguish a resident's home from their current work/activity location. A character may be away from home; transient guests and companions should not consume permanent resident capacity unless explicitly assigned.
6. **Persistence:** keep mutable household/home assignments, occupancy and schedule inputs under the authoritative simulation state owner and save them by stable IDs. Validate unknown IDs and capacity conflicts before restore. Include snapshot-builder, snapshot-restorer, schema-preflight, save-manager and Ironman round-trip coverage before enabling runtime behaviour.
7. **Tests:** crosswalk uniqueness; every assigned home/building exists; bed-place capacity is not exceeded; no duplicate occupancy; household links are reciprocal where required; NPCs can be away from home without losing residence; save/restore preserves assignments; and the Emberlode bunkhouse exposes eight distinct sleeping places.

## Suggested first implementation slice

Start with a **read-only identity and housing data validator**, not NPC movement or sleep animations. It should report unresolved character IDs, missing home/building IDs, over-capacity households, duplicate bed assignments and unconfirmed family references. Populate only relationships and homes supported by source material. Then add explicit Emberlode worker housing as a reviewed data decision; do not silently assign all three local NPCs to the bunkhouse just because it has eight places.

## Explicit non-goals of this audit

- No NPC was assigned a home, family member, household or bed.
- No schedule, sleeping behaviour, bed interaction or occupancy state was added.
- No bed or building placement was changed.
- No save schema was changed.
- No family relationship was inferred from names or narrative hints.


## Save/load integration discovered during implementation

The strict campaign save contract is already at **schema version 2**. The shared snapshot builder and restorer already include a required `campaign_dwellings` section. Its simulation owner is `WorldSimulation.campaign_dwellings`, implemented by `CampaignDwellingState`.

That state already persists:
- dwelling ownership and upgrades;
- furniture inventory and placed furniture;
- non-companion resident assignments (keyed by character ID), including dwelling ID, household role, preferred activity and duties;
- steward breakfast/supper day markers and meals ready;
- the next furniture instance ID.

Resident schedules are currently **derived** by `CampaignDwellingState.resident_schedule_for()` from the saved resident record and world-clock hour. They are not a separate persisted schedule table. `CampaignDwellingState.from_dict()` validates resident IDs, companion exclusions, dwelling ownership/livability, supported activity and resident capacity before accepting the state.

This matters for the next implementation: the housing validator in the companion PR is deliberately read-only and does not change the save contract. It must not introduce a second `npc_housing`, `households` or `npc_schedules` snapshot section. If settlement NPC housing can share the existing dwelling semantics, extend `CampaignDwellingState` and its existing `campaign_dwellings` snapshot path. If it needs a genuinely broader model, coordinate that with the save-system work first and update the authoritative simulation owner, snapshot builder, restorer, strict schema/preflight and end-to-end round-trip tests together. Do not persist a parallel copy of the same residents or schedules.

No save schema, snapshot builder, restorer or runtime state was changed by this audit/validator work.
