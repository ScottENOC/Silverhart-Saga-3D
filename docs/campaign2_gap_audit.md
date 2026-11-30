# Campaign 2 map gap audit — what is still missing

**Reference:** `ScottENOC/Hex-crpg` Campaign 2 source  
**Target:** `ScottENOC/Silverhart-Saga-3D`, `dev`  
**Scope:** Geography, terrain, routes, settlement/site footprints, buildings, entrances, interiors as spatial layouts, map-owned physical objects, and their rendering/traversability.

This document is deliberately a **map audit only**. It does not track whether an NPC has been authored, whether dialogue or a quest has been ported, whether an encounter behaves correctly, or whether a faction/simulation system is complete. Those belong in the campaign-content and mechanics records linked below.

## Related audits — do not duplicate their work

The following documents are the source of truth for the excluded work:

- [Campaign source-port status](CAMPAIGN_SOURCE_PORT_STATUS.md) — NPC identity/persistence, dialogue and quest port status, companion relationships and reactivity, schedules, banter and world agency.
- [Campaign 2 NPC and dialogue index](campaign2_npc_dialogue_index.md) — source display names, dialogue IDs and first-pass quest-ID inventory. This is an extraction index, not proof that each branch is migrated.
- [Chief Skarnub dialogue and trust port](skarnub_campaign_dialogue_port.md) — Skarn-tooth content, chief dialogue, favour choices and remaining campaign-runtime wiring.
- [Mechanics port register](MECHANICS_PORT_REGISTER.md) — shared mechanics and behavioural parity, including combat, movement, campaign simulation and other non-map systems.
- [Campaign 2 source inventory](campaign2_source_inventory.md) and [original 2D source audit](original_2d_campaign2_source_audit.md) — source-side inventories and extraction context.

**Boundary rule:** a map item may record the authored location/anchor for an NPC, creature, journal, quest object or encounter trigger. Its dialogue, quest effects, AI, spawning lifecycle and persistence are not map-audit items. If a map task depends on one of those systems, record only the spatial dependency here and link to the owning campaign audit.

## Audit rules

- Preserve meaningful authored geography, broad biome/terrain regions, navigable routes, settlement footprints, landmarks, building placement, entrances, floor layouts and gameplay-significant physical objects.
- Do not count random tree/rock placement, exact procedural road wiggles, or equivalent decorative substitutions as gaps when the same broad terrain or navigable route is represented.
- A macro-map marker, data record, or passing geometry test is not proof that a site is correctly rendered or traversable. Distinguish data present, rendered, connected, and playable spatially.
- Status labels describe missing spatial content only: **Missing**, **Partial**, **Ported**, or **Adapted**. Engine verification and visual QA are universal quality gates, not map-port backlog items.

## Executive finding

The 3D project has ported a substantial amount of the distinctive Campaign 2 world: its strategic geography, settlement footprints, named sites, fortifications, major routes and waterways, many source-authored interiors, and multi-level cave/dungeon structures.

The previous 4,732 / 16,566 comparison is **not a completion ratio**. The numerator counts a limited target-side JSON exterior-cell inventory; the denominator counts all source runtime terrain cells, including the broad base terrain pass. The target count also omits regional GDScript features. Dividing them produces a misleading 25%-style figure and must stop.

The revised unit of work is a meaningful spatial feature, not a terrain cell. Generic ground fill, terrain noise and decorative vegetation/rock distribution are systems. They are not thousands of unported source objects.

For **World Map 1.0**, the active map-content work is deliberately narrower:
1. Complete explicit, usable interior entry/return contracts for existing sites, without reintroducing teleport doors.
2. Port the player-owned cottage, upgrade and field construction as reusable authored spatial features.
3. Reconcile meaningful physical objects by stable identity and gameplay purpose.

Kragmoor and all unresolved Silverhart spatial work are **deferred beyond World Map 1.0**. This includes the remaining palace/barracks work, Corstane Manor, Builder House, three numbered outlying houses and both Silverhart secret-tunnel entry links. Existing completed Silverhart geography/buildings remain untouched; no further work in those regions is a 1.0 blocker.

See [the feature-level port register](campaign2_feature_port_register.md) for the source-builder-by-source-builder reconciliation. Visual inspection, Godot execution and routine verification are not counted as outstanding map content.

## 1. Location-by-location map gaps

| Area | Status | Map work still required |
|---|---|---|
| **Kragmoor / Deepholds** | **Deferred beyond 1.0** | Six floor maps, stair transitions and deterministic relief data exist. The distinctive surface kingdom footprint remains incomplete, but is intentionally not a World Map 1.0 blocker. |
| **Silverhart** | **Existing port retained; unresolved work deferred** | The city layout is substantially represented: 40 buildings, 33 routes and 512 prop records cover the major districts, walls, gates and landmarks. All remaining Silverhart spatial gaps are deferred beyond World Map 1.0; no new Silverhart audit work is active. |
| **Sil'thandriel / Sylvan Court** | **Ported** | Three-level tree/canopy/court maps, platforms, trunk/branches, rope bridge, archive/healer platforms and stair transitions are registered. No distinct missing major spatial feature is currently identified. |
| **Skarnak's Hold** | **Ported** | Warlord hut, seven surrounding huts, campfire, perimeter/gate terrain and road approach are represented at the source-derived anchor. No separate authored-geometry backlog is currently identified. |
| **Skarn-tooth Camp** | **Ported** | Source-authored chief's hut, five surrounding huts, campfire and road endpoint are represented. No known authored-geometry gap remains. |
| **Northwatch Fort** | **Partial — active entry work** | Star fort, keep, gate, moat/waterway, siege engine, distant catapult, oil barrels, ladders and hearth are represented. The Northwatch Keep exterior/interior entry-return connection remains an active 1.0 task. |
| **Ridgehold Fort** | **Partial — active entry work** | Fort walls, keep, downstream waterway and hearth are represented. The Ridgehold Keep exterior/interior entry-return connection remains an active 1.0 task. |
| **Emberlode and Emberlode Mine** | **Partial** | Buildings, mine entrance/approaches, floor maps, stairs, ledger and ore-node anchors exist. Remaining map work is the exterior/interior and surface/mine entrance-return coordinate contract. |
| **Reddale** | **Partial** | Six building footprints/interior floor maps, roads and the eastern spider-ruin site exist. Remaining map work is the missing exterior/interior entrance-return contracts. |
| **Hollowmere** | **Partial** | Authored village, stream, bridge, roads, building footprints and floor maps exist. Remaining map work is missing entrance-return contracts and any unplaced source physical object such as the Elder Locket; its interaction belongs in campaign content. |
| **Millbrook** | **Partial** | House, road spur and floor map exist. Remaining map work is its exterior/interior entrance-return contract. |
| **Old Mac's Farmstead** | **Ported / linked** | Farmhouse, pasture, fence/broken-fence clue, evidence anchors and interior floor exist. The farmhouse now has a stable entry/return contract; livestock appearance substitutions are not a map gap. |
| **Abandoned House and northern crypt/barrow chain** | **Partial — active entry work** | Floor maps and spatial evidence anchors exist. The Abandoned House, Corvin Ashgrave Barrow and Vessel-Seeker's Crypt are three of the six active sites still missing their exterior entry links; room generation is not the task. |
| **Lich Chapterhouse** | **Partial — active entry work** | Single-floor stone footprint, entrance and fireplace placement exist. Its exterior entry/return link remains one of the six active 1.0 gaps. |
| **Thieves' Cove** | **Ported / site transition documented** | Three-level cave network, entrances, reciprocal stairs and evidence-object anchors exist. Its distinct site-transition contract is recorded; only in-game traversal verification remains. |
| **Vampire Grave** | **Ported** | Disturbed grave, carcass, fang and journal positions are represented. Investigation and encounter logic are tracked elsewhere. |
| **Old Mac's Wolf Den** | **Ported** | Source-derived anchor and cave-mouth/overhang/bone dressing exist. Wolf spawning and quest behaviour are out of scope here. |
| **Unicorn Vale** | **Ported** | Vale centre, eight patrol waypoints and hoofprint markers are represented. Live unicorn AI is out of scope. |
| **Ashveil's Dragon Lair** | **Ported** | Rocky outcrop and cave-den dressing exist. Dragon actor and encounter behaviour are out of scope. |
| **Emberwood Grove** | **Ported** | Clearing, foliage perimeter, spring rim and herb-patch features exist. Gathering and quest consequences are out of scope. |
| **Player cottage / field** | **Spatial foundation implemented — active 1.0 validation** | Source-authored base/upgrade layouts, bed, fireplace, storage, water/fuel/food facility anchors, field bounds, fence segments, livestock and orchard state now have stable IDs, save data and 3D presentation. Remaining work is in-game interaction/save-load validation and any defects found while exploring. The source does not author crop rows. |

## 2. Cross-cutting map gaps

1. **Interior entrances and returns — active 1.0 work.** The [entry/return register](campaign2_entrance_return_register.md) and [machine-readable contracts](../data/world/campaign2_entry_return_contracts.json) classify all 71 locations. Six non-deferred sites still lack an exterior link: Corvin Ashgrave Barrow, Vessel-Seeker's Crypt, Lich Chapterhouse, Abandoned House, Northwatch Keep and Ridgehold Keep. Nine Kragmoor/Silverhart records are explicitly deferred; one obsolete record remains a documented legacy exception. The registry validates stable IDs, primary door objects, approach/return anchors and reciprocal floor transitions. Linked status is not proof of walkable traversal, so the six active sites still need their physical joins and in-game verification.
2. **Cottage and field construction — active 1.0 validation.** The source's base cottage and country-house upgrade now integrate into the shared continuous map with one stable physical door, a walk-back return path, persistent bed/fireplace/storage fixtures, field fence segments, orchard trees and livestock. Direct map clicks place fence segments and plant trees; Wick Hallow's Goods exposes the 20-gold lamb purchase once the field is fully fenced. Storage, water, food, fuel and heat facilities retain stable roles for later survival mechanics.
3. **Meaningful physical-object placement — active 1.0 validation.** The [physical-object crosswalk](../data/world/campaign2_physical_object_crosswalk.json) accounts for source object families and excludes AI directives/creature archetypes from map-object counts. Multi-storey and continuous-ground-floor interiors now use purpose-built physical-object presentation; Northwatch's source gate lever and the homestead's storage/orchard/fence objects have spatial representations. Remaining work is source-specific visual/reachability verification, not raw prop-count matching.
4. **Concrete route or water defects only.** A demonstrated missing bridge, ford, road connection, stream segment, gate aperture or chunk-owned feature join remains a discrete fix. Generic connectivity checks and visual review are not additional content categories.

**Deferred beyond World Map 1.0:** Kragmoor and all unresolved Silverhart spatial tasks (remaining palace/barracks work, Corstane Manor, Builder House, three numbered outlying houses and both secret-tunnel entry links). They remain visible in the audit history but are not current blockers.

The homestead definition is in `data/settlements/hollowmere/player_homestead.gd`; regression tests cover source plot and door anchors, base/upgrade footprints, continuous-world entry/return, bed/fireplace/storage facilities, field boundaries, fence placement, orchard planting, livestock purchase and save/restore. Future carrying capacity, food/water/warmth simulation and consumable use remain intentionally unimplemented.

## 3. Source-builder cross-check — feature-level register

The source runtime extractor resolves the original builders and their terrain writes, but a builder's cell count is not a list of tasks. The source-to-target feature mapping and actual remaining work are recorded in [Campaign 2 feature-level map port register](campaign2_feature_port_register.md).

That register treats `setupVillageScene` as a base-terrain system; groups roads and water by meaningful route; and tracks settlements, forts, capitals, interiors, caves, landmarks, construction features and physical map objects as named spatial features. It explicitly excludes random decoration and generic terrain fill from the backlog.



## 4. Inventory counts and cautions

The existing source/target counts are diagnostic only:

- Source runtime: 16,566 unique terrain cells, of which 5,242 are touched only by the broad `setupVillageScene` base pass; named feature-builder footprints overlap.
- Target JSON-backed exterior inventory: 4,732 unique cells, excluding regional GDScript features and other map-owned systems.
- Target interior registry: 71 location records / 89 floors; source runtime reports 72 interior regions. These are different data models and not directly comparable.
- Source physical tile objects: 246 placements. Target JSON reports 520 prop records across 508 anchors, plus floor-local and feature-specific objects. Raw counts do not establish semantic parity.

**Do not divide 4,732 by 16,566 or publish the result as map completion.** The counts have different scope and represent different things. The feature-level register is the backlog source of truth; no overall percentage is published until all meaningful source spatial features have explicit matching rules.

## 5. Definition of done

A source spatial feature is considered ported when:
1. Its source purpose and meaningful footprint are identified.
2. The target has an equivalent spatial feature or a documented 3D adaptation.
3. Its map-owned physical components (where applicable) are represented.
4. Any known missing entrance, return point, stair, route or named connection is recorded as a concrete task.

Godot execution, visual inspection and routine validation remain important QA for every change, but they are not separate outstanding map-port tasks. NPC dialogue, quest branches, encounter AI, faction effects, schedules and campaign persistence remain in their owning campaign/mechanics audits.

## 6. Historical audit notes

Earlier audit snapshots recorded implementation checks and open verification items. Those notes are retained in Git history, but they are not current map-port tasks. The current source-to-target content backlog is defined exclusively by [the feature-level port register](campaign2_feature_port_register.md). In particular, old "verify in engine", "visual acceptance" and routine test-coverage entries are QA activities, not missing map content.

## 7. Revised priority order

1. **Interior entry/return contracts** — close the six active exterior joins and verify physical walk-in/return behaviour for the active 1.0 sites.
2. **Cottage and field construction** — verify the implemented cottage/field interactions, save/load, and in-world presentation.
3. **Meaningful physical-object reconciliation** — complete source-specific visual/reachability checks for the new purpose-built object assemblies.
4. **Specific route/water defects** — fix only concrete source-backed defects encountered during integration.

All unresolved Kragmoor and Silverhart spatial work is deferred until after the player has had time to explore World Map 1.0.

## 8. Small-to-large execution approach

| Order | Task | Size | Why it is actual map work |
|---|---|---|---|
| 1 | Complete interior entry/return contracts | M | Layouts exist; remaining work is explicit spatial joins, return anchors and validation of continuous versus streamed transitions. |
| 2 | Port player cottage and field construction | M | The source defines a small but complete homestead loop; build reusable spatial states and stable facility anchors. |
| 3 | Reconcile meaningful physical objects | M | Match semantic object types, stable IDs and map positions, not raw prop counts. |

Routine Godot verification and visual QA are not listed as tasks here. They apply to every implementation and do not change the amount of source content ported.

