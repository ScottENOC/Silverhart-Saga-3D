# Campaign 2 map, interior and underground completion audit

**Baseline target:** `Silverhart-Saga-3D/dev` at `754e21fee263d40ee68f9670d6547ea582203145` (2026-12-01).  
**Source baseline:** `ScottENOC/Hex-crpg` Campaign 2 at `4de96f16889d43cae91e03832c8eb1c1b4b00e42`.  
**Companion registers:** [feature-level map port register](campaign2_feature_port_register.md), [whole-world port status](campaign2_world_port_status.md), [interior/exterior identity manifest](../data/world/campaign2_interior_exterior_links.json), [multi-storey location manifest](../data/world/campaign2_multistory_locations.json), [continuous interior overlap audit](WORLD_INTERIOR_OVERLAP_AUDIT.md).

## Executive result

The project has a substantial source-derived map and floor-plan foundation. The remaining work is not a wholesale map rebuild. It is to close the spatial contracts between existing interiors and the outside world, complete a small number of named map-content gaps, and prove traversal and presentation in the running game.

**Important distinction:** a registered floor map or linked building identity does not prove that a player can enter, traverse and return from it. On this baseline, the identity manifest has 71 records, but it does not yet contain explicit exterior threshold and return-anchor coordinates for the 61 linked ordinary building/site identities. The open World Map 1.0 PR #579 proposes the missing 71-location entry/return contract manifest; its work must be validated against this audit and must not be counted as delivered until merged to `dev`.

There is no defensible overall completion percentage. Use the specific counts and closure criteria below.

## 1. Reconciled inventory on the baseline

The current manifests were parsed directly from `dev`.

| Inventory | Baseline count | Interpretation |
|---|---:|---|
| Interior/exterior identity records | 71 | Includes linked, deliberate site-transition and retained legacy records |
| Fully linked identities | 61 | Identity join exists; this alone does not prove usable entry/return |
| Deliberate site-transition records | 6 | Three streamed cave/mine networks, Sil'thandriel canopy site, two secret-tunnel endpoints |
| Retained unlinked legacy records | 4 | Three Silverhart entries absent from the pinned source builder, plus one obsolete Hollowmere store carve |
| Multi-storey location records | 71 | Source-authored location/floor registry |
| Authored floor definitions | 89 | Logical floors, not 89 separate scene files |
| Authored room records | 89 | Some floors use explicit masks instead of rectangular room records |
| Authored floor transitions | 32 | Must be checked for reciprocal endpoints and valid landings |
| Quest gates | 1 | Sunken Deep passage gate in the current multi-storey manifest |
| Floor-local tile objects | 200 | Includes doors, stairs, furniture, evidence and other authored fixtures |

### Identity manifest findings

- 61 records have `status: linked`.
- 6 records use `status: site_transition`: Kragmoor, Emberlode Mine, Sil'thandriel, Thieves' Cove and the two named secret-tunnel endpoints.
- 3 Silverhart outlying-house records have `status: exterior_missing`. The pinned Hex-crpg `buildSilverhartPalace` source does not contain these legacy records. Keep them excluded from source-parity counts; do not invent shells or alias them to the three actual source-authored outlying homes.
- 1 Hollowmere store record is `legacy_unreferenced`. It is the obsolete `carveBuilding(14,0,...)` placeholder; the active General Store is separately authored at (0,18). Do not create a duplicate exterior.
- Only two records currently carry an `entrance_door_id`; the manifest has no general `exterior_threshold` or `return_anchor` fields. Therefore the 61 linked identities are not 61 verified entry/return contracts.

The 6 deliberate site transitions are not six missing ordinary buildings:
- Kragmoor: physical surface entrance, streamed deep floors.
- Emberlode Mine: physical mine entrance, streamed deep floors.
- Thieves' Cove: physical cave entrance(s), streamed cave floors.
- Sil'thandriel: settlement-scale continuous canopy site, not one ordinary building.
- Silverhart Palace tunnel and Silverhart city tunnel: named secret-network exception, currently represented as explicit shortcut endpoints.

## 2. Source feature coverage

This is a reconciliation of the canonical feature register, not a claim that every item has passed in-game QA.

| Source feature family | Current target position | Remaining work / acceptance |
|---|---|---|
| Strategic world and regional terrain | 16×16 strategic geography, 25 named anchors and 22 strategic connections are represented; regional terrain/chunk presentation exists | Keep source landmarks, biome relationships, water and major routes. Do not create a cell-by-cell backlog for incidental terrain noise |
| Roads, paths and water | Named corridors, stream/waterway and settlement approaches are substantially ported | Fix only demonstrated missing named connections, bridges/fords, gates or chunk seams |
| Hollowmere | Seven starting buildings, Guild Den, field/bridge/stream and source floor maps represented | Complete and test each entrance/return contract; keep stale store placeholder excluded |
| Millbrook | House, road spur and source floor map represented | Physical entry/return contract and in-game traversal |
| Emberlode settlement and mine | Foreman's hall, bunkhouse, mine surface and three-floor mine stack represented | Building entry/return; mine threshold, reciprocal stairs, landing and return; dressing/lighting QA |
| Reddale | Six source buildings and their floor maps, approaches and eastern ruin anchor represented | Entry/return for all six; keep spider/quest interactions in campaign stream |
| Old Mac's Farmstead | Farmhouse, pasture, fences, broken-fence evidence and source floor represented; cows are accepted substitute for sheep | Farmhouse entry/return; dynamic cottage/field construction is a separate feature |
| Skarn-tooth Camp and Skarnak's Hold | Source-authored hut groups, campfires, gates/perimeter and approaches represented | No known major authored-geometry gap; only fix demonstrated spatial defects |
| Northwatch and Ridgehold | Fort footprints, keeps, gates, waterways and physical props represented; keep interiors use shared identity/door runtime | Verify gate approach, keep entrance, no duplicate shell, interior movement and LOS |
| Kragmoor / Sunken Deep | Six source floor maps, stairs and quest-gated passage represented; shaped mountain proposal exists as PR #434 | Finish/accept the source-scale surface footprint, named landmarks, approach and entrance; verify mountain silhouette in-game. Do not count six dungeon floors as completion of the surface kingdom |
| Sil'thandriel | Three-level tree-base/canopy/upper-court layout, platforms, branches and rope bridge represented | Verify physical connections, platform traversal and vertical presentation in-game |
| Silverhart city | 40 buildings and 33 routes, major districts/walls and significant props represented | Reconcile all remaining source-named Palace rooms/floors and each important building's entry/return contract; do not rebuild the existing city envelope |
| Chapterhouse, Abandoned House and northern dungeon chain | Source floor maps and named physical evidence/fixtures represented | Verify physical entrances, internal apertures, traversal and return; keep encounter/quest behaviour separate |
| Thieves' Cove | Multi-level cave topology, three entrances, reciprocal stair objects and tunnel-junction marker represented | Verify all entrances and six transitions in runtime, correct landing cells, secret passage state and save/load |
| Corvin Ashgrave's Barrow and Vessel-Seeker's Crypt | Stable single-site identities, authored rooms and physical cave mouths represented | Verify continuous site traversal, door state, approach and return |
| Dragon Lair, Vampire Grave, Druid Grove, Unicorn Vale and Mirabel's ruin | Named site anchors, chunk-owned dressing and source-linked landmarks represented | Fix only missing named objects/landmarks; random vegetation and decorative scatter are not port gaps |
| Player cottage and field | Plot/approach and field/fence foundations exist | Complete reusable cottage/upgrade footprints and player-placed field objects. PR #579 proposes this work; reconcile before duplicating it |
| Meaningful physical objects | Source/target props exist, but raw prop counts are not a semantic crosswalk | Match source-significant doors, stairs, ladders, journals, ledgers, evidence, altars, ore, siege objects, signs and furniture to stable target IDs and correct placements. PR #579 proposes purpose-built assemblies; validate it before counting as complete |

## 3. Indoor integration: current facts and gaps

### Already implemented

- Shared building-boundary resolution, including shared wall faces between adjacent walkable buildings.
- Physical continuous-world entry policy for ordinary buildings and keeps.
- Shared building identity/door state and generic interior presentation/runtime.
- Palace and Thieves' Guild compound integration, including the concealed vault's discovery-controlled identity.
- Multi-storey runtime host and physical staircase party traversal.
- Stable identity links for the majority of authored interiors.
- Geometry audit coverage for floor/wall masks, multi-room floor separation and cross-location overlaps.

### What is not yet proven

1. **Entry and return:** every ordinary building needs a source-matched outside threshold, inside landing and return behaviour.
2. **Doors:** opening/closing must update movement and line-of-sight blocking in the authoritative world simulation.
3. **Walls and shared boundaries:** no walkable floor may be lost to a neighbouring wall; shared walls must be rendered once.
4. **Room contents:** furniture and physical fixtures must not block required routes or occupy invalid floor cells.
5. **Multi-storey traversal:** every stair endpoint must exist, be reciprocal, have a walkable landing and move the active character/party to the intended floor.
6. **Party behaviour:** Group Move ON/OFF, unique landing cells, actor floor assignment and no snapping/duplication.
7. **Presentation:** roof, wall, floor, door and furniture meshes must fit the authored masks and surrounding terrain.

The previous overlap-audit baseline reported 71 locations, 87 built floors, 89 authored rooms, 6 multi-room floors, 9 multi-storey locations and zero cross-location floor-overlap pairs. This is a recorded earlier passing baseline, **not a substitute for rerunning the audit on the current head**. The audit explicitly does not validate final roof fit, wall thickness, furniture or visual composition.

## 4. Underground acceptance matrix

| Site | Authored topology in current data | Required runtime acceptance |
|---|---|---|
| Kragmoor / Sunken Deep | Six floors, 10 transitions, one quest gate | Physical surface threshold and approach; traverse every transition both ways; gate cannot be bypassed; save/load current floor and unlocked passage |
| Emberlode Mine | Three floors, 4 transitions | Physical mine threshold; surface/Working Vein/Old Seam traversal; reciprocal stairs; ledger/ore anchors remain on valid cells; return to surface |
| Thieves' Cove | Four registered floor maps, 6 transitions, three cave entrances | Enter from each source entrance; verify all six reciprocal stair endpoints and landings; verify junction/secret-passage state and save/load |
| Corvin Ashgrave's Barrow | One continuous site floor with two linked room regions | Physical west cave mouth, internal passage, door/wall behaviour, full traversal and return |
| Vessel-Seeker's Crypt | One continuous site floor with three linked room regions | Physical west cave mouth, internal openings, door/wall behaviour, full traversal and return |
| Lich Chapterhouse | One source-authored ground floor | Correct east entrance, fireplace/fixtures on walkable cells, separation of map geometry from campaign actors |
| Abandoned House | One source-authored ground floor | Correct west entrance, room footprint, furniture and return |
| Hollowmere Guild Den / Thieves' Guild vault | Continuous physical ground-floor sites; concealed vault discovery state | Physical entrance, room boundaries, door discovery/visibility and no unintended shortcut or duplicate shell |

**Global underground rules:** all transitions must have stable IDs; every endpoint must resolve to a walkable landing; transitions must be reciprocal unless explicitly documented as one-way; floor switching must preserve actor state; secret/quest gates must respect saved discovery state; the player must be able to return to the correct surface entrance.

## 5. Active work and dependencies

- **PR #579 — World Map 1.0 spatial contracts and homestead (open draft at audit time):** proposes the 71-location entry/return manifest, authored cottage/upgrade and field data, persistent construction state, and purpose-built physical-object assemblies. Treat it as the active implementation for the three large gaps of entry/return contracts, dynamic cottage/field prefabs and meaningful objects. On merge, rerun this audit against the merged `dev` and close only records with actual explicit coordinates and tests.
- **PR #434 — shaped Kragmoor mountain silhouette (open at audit time):** proposes deterministic source-anchored massif relief and tests. It does not alone prove the complete source surface settlement, named landmarks or in-game visual acceptance.
- **PR #534 — shared building boundaries and irregular Silverhart interiors:** merged to `dev` at merge commit `6076e3d76bca48444169b5fa762ecf8522621f47`. Its indoor-specific tests ran successfully in the recorded focused validation; that run later failed in the separate campaign-content test. Do not treat that campaign failure as evidence of an indoor regression, but do not report the entire focused run green.
- Campaign NPCs, dialogue, quests, services, encounters and faction simulation remain campaign-stream work. They are not spatial map acceptance criteria.

## 6. Required completion gates

Use these gates to close the map/interior milestone. A feature is complete only when its source purpose, target implementation and relevant runtime evidence agree.

### Gate A — source reconciliation
- Run the pinned source extraction/audit against the original Hex-crpg commit.
- Reconcile all 25 strategic anchors, 22 strategic connections and each meaningful source feature family against target data.
- Record every deliberate 3D adaptation and every excluded legacy record.
- No unclassified source location, building, floor, transition or meaningful map object remains.

### Gate B — spatial contracts
- Reconcile all 71 link/location records.
- Each ordinary building/keep has a stable building ID, physical entrance threshold, interior landing and return anchor.
- Each cave/mine has a physical surface entrance and explicit streamed-floor transition endpoints.
- Sil'thandriel uses a documented settlement-scale traversal contract.
- The two secret-tunnel endpoints retain their named exception and documented discovery/travel rules.
- The four legacy records remain explicitly excluded with provenance; they are not silently converted into source features.

### Gate C — geometry and topology
- Build all 89 authored floor definitions with the production builder.
- Validate all 32 transitions, including reciprocal endpoint/landing checks.
- Validate the one quest gate and its save/load/discovery rules.
- Assert floor/wall disjointness, no unintended room or cross-location walkable overlaps, and correct shared-boundary ownership.
- Validate all 200 tile-object records for valid floor/landing placement and stable semantic identity; use source-to-target meaning, not raw count equality.

### Gate D — runtime traversal
- Test entry, exit, door open/close, movement, pathfinding and line of sight.
- Test all stair transitions in both directions and party Group Move ON/OFF.
- Test chunk-boundary loading/unloading while approaching and leaving entrances.
- Test secret/quest-gated passages and save/load restoration.
- Confirm no duplicate shells, actors, floor presentations or stale map state.

### Gate E — visual acceptance
- Inspect Corstane Manor and Hallis irregular roof/wall fit.
- Inspect Palace and Thieves' Guild compound boundaries and hidden vault.
- Inspect Northwatch/Ridgehold keep shells and thresholds.
- Inspect Sil'thandriel platforms, rope bridge and upper court.
- Inspect Kragmoor massif, Gate Hall and approach.
- Inspect cave mouths, mine approaches, stairs and underground room dressing.
- Record screenshots or explicit pass/fail observations for each named site. Automated axial-mask tests do not replace this gate.

## 7. Work order

1. Finish and merge/reconcile PR #579's spatial contracts, object assemblies and homestead prefabs, after its focused tests prove every record has valid data. Do not start a parallel implementation of those same items.
2. Reconcile and complete Kragmoor's surface site, using PR #434 if its implementation is still current and correct.
3. Complete the source-named Silverhart Palace room/floor crosswalk and add only genuinely missing rooms.
4. Run the full geometry/topology and underground traversal test matrix against the resulting `dev`.
5. Complete the in-game visual acceptance pass and close only demonstrated defects.
6. Update the canonical feature register with links to the tests and visual evidence; mark each source feature `ported`, `adapted` or `excluded` with a reason.

## 8. Explicit exclusions

Do not expand this milestone into:
- Individual copies of all 16,566 source runtime terrain cells.
- Exact incidental random road wiggles where route topology is preserved.
- Random tree, grass, bush and decorative rock distribution.
- NPC placement/AI, dialogue, services, quests, encounters, combat or faction simulation.
- Rebuilding source-authored buildings/routes that are already represented.
- Treating the four known legacy records as missing source content.
- Claiming visual correctness from headless geometry tests.

These exclusions keep the milestone focused on meaningful source geography, playable interior/underground topology and reliable traversal.
