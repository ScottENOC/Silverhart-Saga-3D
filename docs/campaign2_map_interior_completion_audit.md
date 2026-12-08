# Campaign 2 full map-preservation audit

**Audit target:** `ScottENOC/Silverhart-Saga-3D/dev` at `a04bea90725cce74ab4785a5f6cfc8471aca46ed` (2026-12-02).  
**Pinned source:** `ScottENOC/Hex-crpg` Campaign 2 at `4de96f16889d43cae91e03832c8eb1c1b4b00e42`.  
**Purpose:** establish whether source-authored geography, buildings, rooms, floors, stairs, passages and meaningful physical objects are represented in the continuous-world target, and distinguish data coverage from proven runtime/visual access.

This is a source-to-target audit, not a claim that every location has passed an in-game walkthrough. Static data and tests cannot prove final 3D fit.

## Executive finding

**The map has not suffered a wholesale loss of its source-authored content.** The current target contains the strategic geography, named settlements/sites, most source-authored building/floor layouts, and a substantial physical-object inventory. The Palace room/floor crosswalk is more complete than the previous generic backlog suggested: the Grand Hall, gallery, Queen's private chambers, barracks/loft, council chamber, wizard tower/study/observatory and palace tunnel endpoint all have corresponding target records.

There is also meaningful evidence against the feared interior-overwrite problem: the recorded production-mask audit found no cross-location walkable-floor overlaps, and the shared-boundary resolver fixed two known floor-to-neighbour-wall intersections without changing building floor masks. **That is encouraging, but it is not a fresh full geometry/visual pass on the current dev head.** Roofs, wall thickness, furniture, rendered meshes, and terrain joins are not covered by the axial-mask audit.

The six misleading `exterior_missing` entry-contract labels have been corrected in PR #670. The remaining risks are:
1. Nine records remain explicitly deferred beyond World Map 1.0, including Kragmoor surface work, Silverhart items and secret-tunnel endpoints.
2. The 32-transition dataset is reciprocal, but the full runtime transition matrix is still under CI validation; site-entry and party-mode walkthroughs remain.
3. The Northwatch `gate_lever` now has a source-positioned physical presentation in PR #676, but its gameplay interaction/effect is not implemented by that presentation-only change.
4. Kragmoor's proposed mountain relief is not merged and its latest recorded terrain test failed.
5. The continuous-world Northwatch sally/world-stream integration in PR #677 is still draft and must pass its full checks before acceptance.

There is no defensible single completion percentage. The source and target count different kinds of things; source terrain-cell totals must not be used as a completion denominator.

## 1. Source-world reconciliation

### Strategic geography

The target geography manifest represents the source 16×16 strategic grid, with the original local-to-strategic placement rule, **25 named location anchors and 22 named connections**. The manifest preserves the west coast/ocean, human heartland, orc-held east, north-east Deepholds and southern Sylvan forest, as well as the source river path and the documented faction-border overrides.

The source-backed geography test reported:
- 25 strategic locations;
- 22 connections;
- 15 river-path cells.

This is evidence that the macro-geography inventory is represented. It does not prove every chunk seam, road approach or water mesh looks correct in the running 3D world.

### Feature-family crosswalk

| Source feature family | Target evidence | Audit result |
|---|---|---|
| Base terrain and biomes | Regional terrain provider, deterministic local terrain and chunk presentation | Adapted as a system; no cell-by-cell port required |
| Roads and paths | Strategic connections, local road paths and settlement approaches | Substantially represented; fix only demonstrated missing named links |
| Streams and waterways | Source river path, regional stream and fort waterways | Substantially represented; visual/chunk joins still need inspection |
| Hollowmere | Seven starting buildings, Guild Den, stream, bridge, roads, field/fence and authored interiors | Spatial content represented; verify each physical entrance and return |
| Millbrook | Source house, road spur and floor map; later settlement additions are explicit target additions | Source stop represented; confirm its authored house remains reachable |
| Emberlode | Foreman's hall, bunkhouse, settlement, mine mouth/approach and three-floor mine data | Represented; verify physical entry and all mine routes |
| Reddale | Six source buildings, roads, floor maps, evidence anchors and eastern ruin | Represented; verify doors/returns and room dressing |
| Old Mac's Farmstead | Farmhouse, pasture, fence runs, broken fence and evidence | Represented; cows are an accepted visual substitution for source sheep |
| Skarn-tooth Camp | Chief's hut, five surrounding huts, campfire and road endpoint | Represented |
| Skarnak's Hold | Warlord hut, seven huts, campfire, perimeter/gate and approach | Represented |
| Northwatch and Ridgehold | Fortifications, keeps, gates, waterways, siege props, ladders and hearths | Major spatial content represented; keep/fort integration needs visual and traversal acceptance |
| Kragmoor / Deepholds | Six authored floors, ten transitions, quest gate and Gate Hall/approach; surface massif relief proposal is separate | Underground content represented; distinctive surface mountain/settlement is still incomplete/unaccepted |
| Sil'thandriel | Three floors, base clearing, canopy platforms, archive/healer platforms, rope-bridge corridor and court | Represented in floor/site data; physical vertical presentation needs in-game acceptance |
| Silverhart Palace | Grand Hall + Queen's chambers, gallery, barracks + loft, council chamber, wizard tower + study + observatory, tunnel endpoint | Source-named room/floor crosswalk is present in target data; visual/entry acceptance remains |
| Silverhart city districts | 40-building / 33-route city layout and district/landmark props | Broad city footprint represented; no basis to rebuild the city envelope |
| Northern dungeon chain | Abandoned House, Chapterhouse, crypt/barrow and their room/evidence layouts | Floor/site data represented; entry status labels need reconciliation and runtime checks |
| Thieves' Cove | Four floor records (surface, den, vault, wilderness junction), six reciprocal transitions, three surface entrances | Topology represented; test every entrance and transition in runtime |
| Wilderness sites | Dragon Lair, Vampire Grave, Emberwood Grove, Unicorn Vale, wolf den and Mirabel's ruin anchors/dressing | Named spatial features represented; random vegetation is not a port gap |
| Player cottage and field | Plot/approach and field/fence foundations on dev; richer homestead work is proposed in PR #579 | Partial; cottage upgrades and construction/persistence need validated integration |
| Meaningful physical objects | Source-to-target crosswalk has 42 source object types | All 42 types now have a mapped status; `gate_lever` is presentation-implemented, with its gameplay effect still outstanding |

The prior 4,732 target JSON-backed cells versus 16,566 source runtime terrain cells comparison is invalid: the numerator omits regional GDScript features and the denominator includes broad base terrain. Do not use it as a completion percentage.

## 2. Current registry inventory (dev at 4114652)

| Inventory | Current count |
|---|---:|
| Interior/exterior identity records | 71 |
| Multi-storey location records | 71 |
| Authored floor definitions | 89 |
| Authored floor transitions | 32 |
| Floor-local tile objects | 200 |
| Multi-storey locations | 9 |
| Source physical-object families in crosswalk | 42 |

The 71 location records include actual source locations plus explicitly retained legacy records. A registry row is not automatically a playable room or a live exterior.

### Link-registry statuses

The interior/exterior identity registry has:
- 61 `linked` identities;
- 6 `site_transition` identities (Kragmoor, Emberlode Mine, Sil'thandriel, Thieves' Cove and the two named secret-tunnel endpoints);
- 3 `exterior_missing` legacy Silverhart house records;
- 1 `legacy_unreferenced` obsolete Hollowmere store record.

The three Silverhart records marked `exterior_missing` were introduced in Silverhart-Saga-3D PR #341 and do not appear in the pinned source `buildSilverhartPalace` function. They are not missing Hex-crpg content. Do not invent exterior shells or alias them to the three actual source-authored outlying houses. The Hollowmere store record is also deliberately excluded: the source has an obsolete unregistered carve at (14,0), while the active General Store is a separate source-authored location at (0,18).

### Entry/return contract statuses

The separate 71-row entry/return contract manifest currently reports:

| Contract status | Rows |
|---|---:|
| `entry_defined` | 58 |
| `site_transition` | 3 |
| `exterior_missing` | 0 |
| `deferred_beyond_world_map_1_0` | 9 |
| `legacy_unreferenced` | 1 |

PR #670 corrected the six previously misleading entry-contract classifications: Corvin Ashgrave's Barrow, Vessel-Seeker's Crypt, Lich Chapterhouse, Abandoned House, Northwatch Keep and Ridgehold Keep now have `entry_defined` status. Their physical-site versus continuous-building entry modes, primary entry objects, approach coordinates and return policies are retained. This does not alter the separate three `exterior_missing` link-registry records introduced by PR #341; those records are not source-authored Hex-crpg exteriors.

The nine deferred rows are:
- Kragmoor;
- Silverhart Palace Barracks;
- Palace and city secret-tunnel endpoints;
- Corstane Manor;
- Silverhart Builder's House;
- the three source-authored Silverhart outlying homes.

Some deferred rows already preserve a physical door candidate or floor data. Deferred means their full World Map 1.0 entry/presentation contract is not accepted; it does not mean their source room data should be deleted.

## 3. Vertical access and stairs

Nine location records have more than one authored floor:

| Location | Floors | Directed transitions |
|---|---|---:|
| Kragmoor | 0, -1, -2, -3, -4, -5 | 10 |
| Emberlode Mine | 0, -1, -2 | 4 |
| Sil'thandriel | 0, 1, 2 | 4 |
| Silverhart Palace | 0, 1 | 2 |
| Silverhart Palace Barracks | 0, 1 | 2 |
| Silverhart Palace Wizard Tower | 0, 1, 2 | 4 |
| Thieves' Cove | 0, -1, -2, -9 | 6 |
| Palace tunnel endpoint | 0, -9 | 0 |
| City tunnel endpoint | 0, -9 | 0 |

The 32 authored transitions were independently compared against their reverse transitions: **all 32 have a reciprocal transition at the same axial shaft coordinate**. This is 16 reciprocal pairs. The 25 stair objects explicitly stored in the floor data are supplemented by six Thieves' Cove stair objects generated from its transition metadata. Kragmoor also has one quest-gated final descent; its gated transition is not an ordinary freely usable stair.

Runtime evidence is positive but narrower than the data:
- The multi-story floor-builder test builds all six Kragmoor floors and checks actors, creatures and floor objects against walkable cells.
- It checks the Thieves' Cove entrance, den, vault and tunnel-junction floors, their six generated stair objects and several walkable landings.
- It checks the concealed Thieves' Guild vault remains sealed until discovery, then becomes visible/walkable.
- The multi-story runtime test verifies a Kragmoor descent changes the active floor, moves the player and party vertically, and distributes companions onto distinct walkable arrival cells.
- The entry/return registry validator checks reciprocal transition metadata and the declared stair-object references.

**Limit:** these tests do not demonstrate a complete player walkthrough of every transition at all nine sites, every cave entrance, every save/load return, and both party Group Move modes. The data topology is reciprocal; full end-to-end runtime acceptance is still outstanding.

Also distinguish logical floor changes from physical stairs: the runtime can switch floors when a stair object is interacted with, but the current presentation includes labelled stair markers. It is not proof that every location has a continuous 3D staircase that the character physically walks up or down.

## 4. Interior/exterior geometry and overwrite risk

### Positive evidence

The continuous-interior overlap audit documents:
- 50 eligible single-building, single-ground-floor interiors, plus the Palace and Thieves' Guild compounds audited separately;
- zero floor-to-floor overlaps;
- two previously found building pairs where a floor intersected a neighbouring perimeter wall, subsequently corrected;
- five coincident perimeter-wall pairs treated as shared boundaries rather than overlapping walkable rooms;
- Corstane Manor's asymmetric source footprint represented by explicit floor/wall masks rather than a symmetric rectangle.

The shared-boundary resolver changes perimeter-wall ownership/presentation only. It preserves building centres, dimensions, floor cells and movement ownership. It turns a wall occupying a neighbour's walkable cell into one shared boundary face and deduplicates coincident wall cells.

The recorded multi-storey geometry-audit baseline is 71 locations, 87 built floors, 89 authored rooms, six multi-room floors, nine multi-storey locations, two intentional tunnel host-surface placeholders and zero cross-location floor-overlap pairs. The test also checks that a building's wall mask does not occupy its own walkable floor and builds visible rooms independently to check room intersections.

### What this does not prove

The audit is an axial floor/wall-mask audit, not a complete 3D mesh audit. It does not prove:
- roofs and roof overhangs fit the true irregular footprint;
- wall thickness, door leaf swing or furniture fit the available room;
- furniture and every one of the 200 floor objects preserve clear walking routes;
- exterior terrain, roads, streams and building shells do not visually collide;
- chunk streaming never presents duplicate shells or leaves a gap;
- the rendered player can physically traverse the geometry without snagging.

The overlap document records a previous passing baseline; the full geometry audit has not been independently rerun on the current 2026-12-02 dev head. Therefore the defensible conclusion is **no known logical floor overwrite in the recorded audit, with current-head and rendered 3D fit still unverified**.

## 5. Physical-object preservation

The source-to-target crosswalk contains 42 source object families:
- 27 marked `implemented`;
- 4 marked `simulation_owned` (door states);
- 3 marked `spatial_definition_added`;
- 2 `presentation_implemented` (including the Northwatch `gate_lever`);
- 1 `mechanics_owned`;
- 1 `adapted` (gold ore);
- 4 `not_a_map_object` (combat/creature directives);
- 0 `not_yet_integrated`.

PR #676 restores the source-authored Northwatch gate lever as a distinct physical assembly at its source coordinate and updates the crosswalk to `presentation_implemented`. This is a presentation correction only; it does not implement the original lever interaction or gate-opening gameplay effect.

The crosswalk's door notes should also be kept current. PR #662 merged the shared clickable wooden-door component for ordinary building doors. PR #664 merged the same component into the Hollow Tankard and preserves the Ironbond scripted opening sequence.

## 6. Current PR and test evidence

| Work | Current state | Audit interpretation |
|---|---|---|
| PR #534 shared building boundaries / irregular interiors | Merged | Boundary resolver and irregular source masks are in dev |
| PR #597 source-backed entry/return contracts | Merged | Contract manifest/registry is in dev; its focused entry/return test passed on the merge commit |
| PR #662 shared clickable wooden doors | Merged | Shared door component is in dev; its campaign/world-map checks passed |
| PR #664 Hollow Tankard shared door | Merged | Shared clickable door is in dev; the Ironbond scripted opening sequence remains intact |
| PR #670 entry-contract classification correction | Merged | Six misleading `exterior_missing` statuses are now `entry_defined`; no entry-contract rows remain `exterior_missing` |
| PR #675 spatial transition matrix | Open; latest CI rerunning after a GDScript type-inference fix | Adds runtime coverage for all 32 directed transitions and a regression invariant against the misleading classification |
| PR #676 Northwatch gate lever | Merged | Source-positioned physical lever presentation is in dev; gameplay effect remains separate |
| PR #677 continuous-world stream / Northwatch sally | Open draft; CI in progress | Significant integration work, not accepted or merge-ready until full checks pass |
| PR #579 World Map 1.0 spatial contracts/homestead/object assemblies | Closed as stale | Its recorded CI failed on stale contracts and locked-door pathfinding; do not merge the branch wholesale |
| PR #434 Kragmoor mountain relief | Open; not merged | Its recorded terrain test failed the raised-foothill assertion. The mountain silhouette is not accepted; surface work remains |
| PR #589 map completion audit | This audit PR | Documentation update only; no runtime changes |

PR #579's 155 test failures should not be read as 155 separate lost map features. The failures showed that its then-current contract data/tests disagreed on status classifications, deferred tunnel/Kragmoor policy and reciprocal floor return contracts; the same run also caught a pathfinding assertion for locked doors. The branch is now closed as stale. Its homestead work has not been merged and should be reimplemented independently rather than reviving the whole branch.

PR #434's recorded failure is specific: the chosen Kragmoor foothill sample did not retain positive elevation. Its deterministic peak/slope checks are not enough until the failing foothill case passes and the actual silhouette is visually accepted.

## 7. Outstanding map work, in priority order

1. **Verify the six corrected entry contracts remain valid.** PR #670 has changed the statuses; PR #675 adds a regression invariant. Keep the separate three legacy link-registry records distinct from source-authored locations.
2. **Reconcile the nine deferred rows.** Decide which belong in World Map 1.0 and which remain intentionally later. Keep their existing source rooms, doors and floor data intact.
3. **Implement or explicitly defer the Northwatch lever gameplay effect.** The physical assembly is now present, but its source interaction and gate-state consequence still need a campaign/world simulation contract.
4. **Finish Kragmoor's surface site.** The six underground floors are present, but the distinctive source radius-25 mountain/settlement footprint, named surface landmarks, Gate Hall approach and visual silhouette must be completed and tested. Fix PR #434's failed foothill assertion before accepting it.
5. **Complete the runtime traversal matrix.** Exercise every one of the 32 directed transitions, the six Thieves' Cove transitions, the three streamed site entrances, both secret tunnel discoveries, quest-gated Kragmoor descent, save/load, and party Group Move ON/OFF. Record pass/fail per location.
6. **Run the current-head geometry audit.** Execute the production floor builder and overlap audit on current dev; validate all 89 floors, all room masks, all object placements and all cross-location overlaps.
7. **Perform 3D visual fit checks.** Inspect irregular Corstane Manor, Palace and Guild compounds, Northwatch/Ridgehold keeps, Sil'thandriel platforms, Kragmoor relief, cave mouths, door swings, roofs, furniture and chunk seams.
8. **Rework the homestead/object assemblies independently of PR #579.** Preserve the source-authored cottage/upgrade/field footprints and persistent state, then add and validate them on a current branch; do not revive the stale PR wholesale.
9. **Complete the current-head visual and physical traversal acceptance.** After the transition matrix passes, verify streamed site entrances, all party movement modes, 3D stair geometry and surface/terrain joins.

## 8. Acceptance gates

Do not call the map port complete until all of the following are true:

- Every meaningful source location/building/room/floor/transition has a target counterpart or an explicit source-backed exclusion/adaptation.
- The 71 link/entry records agree on whether a location is continuous, a streamed site, deferred or legacy.
- Every ordinary building has a physical threshold, walkable inside landing and return route.
- Every streamed site has a physical surface entrance and a return path.
- All 32 transitions are reciprocal, every endpoint is a walkable landing, and the quest gate/secret passages respect persistent state.
- All meaningful source object types have an implemented/adapted/mechanics-owned equivalent; no unexplained `not_yet_integrated` types remain.
- Current-head floor/wall/room/object audits pass with zero unintended overlaps.
- In-game walkthroughs and visual inspections pass for every named site and floor.
- No teleport door or scene hop is used for an ordinary building. Deliberate cave/dungeon streaming remains a documented site-scale exception, with a physical surface entrance.

## 9. Explicit exclusions

Do not turn this into a cell-by-cell recreation of all source terrain, exact reproduction of random road wiggles, or a requirement to duplicate decorative vegetation/rocks. Do not count NPC/quest/dialogue/AI behaviour as map geometry. Do not treat the three legacy Silverhart house records or obsolete Hollowmere store carve as missing source content. Do not claim a zero-overlap mask test proves rendered 3D fit.
