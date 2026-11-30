# Campaign 2 feature-level map port register

**Source:** `ScottENOC/Hex-crpg`, pinned Campaign 2 source commit `4de96f16889d43cae91e03832c8eb1c1b4b00e42`  
**Target:** `ScottENOC/Silverhart-Saga-3D`, `dev`  
**Purpose:** Track distinctive spatial content that exists in the source world and whether its equivalent exists in the 3D project. This is the canonical map-content backlog; it is not a terrain-cell coverage report.

## Counting rule

A unit of map-port work is a **meaningful spatial feature**: a settlement, building group, fortification, road connection, river, dungeon/cave network, named landmark, authored interior, or gameplay-significant physical object.

The following are implementation systems, not thousands of separate port tasks:

- Generic ground/biome fill and terrain noise.
- Procedural forest clumping, tree placement, grass, bushes and decorative rock scattering.
- Exact random road wiggles where the meaningful route and its connections are retained.
- Individual terrain cells written by a source builder when they are merely the raster representation of one larger feature.

A source builder's cell count is useful for understanding its footprint and complexity. It is **not** a count of missing tasks. Source builder footprints overlap, and target data may represent the same feature through different structures or 3D adaptations.

**Do not calculate a completion percentage by dividing 4,732 target JSON-backed exterior cells by 16,566 source runtime terrain cells.** Those counts have different scopes. The 16,566 includes the source base terrain pass; the 4,732 excludes regional GDScript features. Neither is a valid denominator/numerator pair.

## Source feature reconciliation

| Source feature family | Source spatial content | Target implementation evidence | Port status | Actual remaining map work |
|---|---|---|---|---|
| World base: `setupVillageScene` | Broad base terrain, biome and local-world setup | Deterministic regional terrain, local terrain provider, streamed chunk presentation | **Implemented as a system** | No cell-by-cell terrain backlog. Only add a named landform/biome feature if a specific source landmark is absent. |
| Roads and paths: `paintRoad`, `paintPath` | Named travel corridors and local paths | Source-derived strategic roads, local road traces and settlement approaches | **Substantially ported** | No requirement to reproduce every procedural wiggle. Add only a genuinely missing destination connection or road feature. |
| Water: `paintStreamSegment` | Silverhart heartland stream and source watercourse | Regional stream, Northwatch/Ridgehold waterway and chunk-owned water presentation | **Substantially ported** | No general water-cell backlog. A missing bridge, ford or named water connection is a discrete feature task. |
| Hollowmere: `setupVillageScene`, `buildHollowmereGuildDen` | Starting village, seven buildings, fields, bridge, stream, Guild Den | Authored settlement presentation, seven village floor maps, Guild Den floor map, roads, bridge, field/fence and physical props | **Substantially ported** | Add the remaining map-owned entrance/return contracts. Do not count guild dialogue, services or quest effects here. |
| Millbrook: `buildMillbrook` | House, road spur and interior | Source-positioned house, road spur and floor map with door/fireplace | **Ported spatial layout** | Exterior/interior entry and return contract only. |
| Emberlode: `buildEmberlode` | Foreman's hall, bunkhouse, mine surface and approaches | Buildings, floor maps, mine entrance, three-level mine registry, stairs, ledger and ore anchors | **Ported spatial layout** | Exterior-to-interior and mine-surface entry/return contracts. Mine interactions and creature behaviour are campaign work. |
| Reddale: `buildReddale` | Six town buildings, roads and eastern ruin site | Six building/floor definitions, three road approaches, source-positioned ruin and physical dressing | **Ported spatial layout** | Exterior/interior entry and return contracts. The spider actor and quest interactions are not map-port work. |
| Old Mac's Farmstead: `buildFarmstead` | Farmhouse, pasture polygon, six fence runs, broken fence and evidence | Farmhouse/floor, pasture, fence lines, road spur and source-positioned evidence | **Ported spatial layout** | Stable farmhouse entry/return contract is recorded. The wolf den is a separate site. Cows are an accepted visual substitute for sheep. |
| Goblin camp: `buildGoblinCamp` | Chief's hut, five huts, campfire and road endpoint | Source-authored huts, campfire and camp terrain | **Ported spatial layout** | No known authored-geometry backlog. Generic occupants/AI are outside this register. |
| Orc stronghold: `buildOrcStronghold` | Warlord hut, seven huts, campfire, perimeter, gate and approach | Source-authored huts, campfire, perimeter/gate terrain and road approach | **Ported spatial layout** | No known authored-geometry backlog. Do not reopen the site merely for visual QA. |
| Border forts: `buildNorthwatchFort`, `buildRidgeholdFort` | Star fort, keep, gates, walls, moat/waterway, siege props and hearths | Fort footprints, keeps, gates, waterway, siege props, ladders and hearths | **Partial — active entry work** | Northwatch Keep and Ridgehold Keep still need their exterior-to-interior entry/return joins. The fort geometry itself is represented. |
| Deepholds: `buildDwarvenKingdom`, `revealSunkenDeepPassage` | Kragmoor mountain/settlement footprint, approach, entrance and multi-level Sunken Deep | Six floor maps, stair transitions, quest-gated passage, save/load state and deterministic Kragmoor relief profile | **Deferred beyond World Map 1.0** | The entire Kragmoor spatial audit is deferred. Existing underground records remain intact; no current 1.0 work is assigned here. |
| Sylvan Court: `buildElvenCapital` | Sil'thandriel tree-base, canopy, upper court and connecting structures | Three-level maps, platforms, trunk/branches, rope bridge and stair transitions | **Ported spatial layout** | No known missing major spatial feature. Population and services are excluded. |
| Silverhart: `buildSilverhartPalace`, `fortifySilverhartManor` | Palace, curtain/outer walls, watchtowers, ring roads, districts, embassies, cathedral, homes, Warrens and guild/vault | 40 buildings, 33 routes, 512 prop records; major city districts/walls; Grand Hall/gallery, wizard tower stack and several merchant/palace interiors | **Existing port retained; unresolved work deferred** | All remaining Silverhart spatial gaps, including Barracks, Corstane Manor, Builder House, three numbered outlying houses and both secret-tunnel entry links, are deferred beyond World Map 1.0. |
| Chapterhouse and northern dungeon chain: `buildLichChapterhouse`, `buildAbandonedHouse`, `buildNecromancerCrypt`, `buildLichBarrow` | Chapterhouse, abandoned house, crypt rooms/corridors and barrow rooms | Source-authored floor maps, doors/apertures, fireplace, journal and altar/evidence anchors | **Partial — active entry work** | Corvin Ashgrave Barrow, Vessel-Seeker's Crypt, Lich Chapterhouse and Abandoned House still need exterior/site joins. Their interior layouts and meaningful objects are already represented. |
| Thieves' Cove: `buildThievesCoveCaves`, `searchSecretPassage`, `revealSingleTunnelEntrance`, `revealTunnelEntrances`, `openTunnelJunction` | Three-level cave network, entrances, stairs, secret passages and tunnel junctions | Three-level cave network, three entrances, reciprocal stairs, evidence/journal anchors and tunnel-junction marker | **Ported spatial topology** | Only a missing passage/entrance/return coordinate is a map gap. Unlocking and quest-state behaviour belongs to campaign systems. |
| Wilderness sites: `buildDragonLair`, `buildVampireGrave`, `buildDruidGrove`, `spawnWildUnicorn` | Dragon outcrop/cave, grave/evidence, grove/spring/herbs and Unicorn Vale patrol geography | Chunk-owned lair/grave/grove dressing, physical evidence, vale centre, eight patrol waypoints and 24 hoofprint markers | **Ported spatial layouts** | No generic tree/rock backlog. Add only a specific missing named landmark or physical map object. |
| Mirabel's ruin: `buildSideQuestContent` | Rocky outcrop/spider ruin east of Reddale | Canonical named site anchor and chunk-owned collapsed-masonry dressing | **Ported spatial layout** | No map gap identified; spider encounter and quest state are separate. |
| Player cottage and field: `buildPlayerCottagePlot`, `buildPlayerCottage`, `upgradePlayerCottage`, `buyPlayerField`, `placeFieldFence`, `buyFieldLamb`, `plantAppleTree` | Cottage plot/building and upgrades; field boundary/fence and player-placed objects | Continuous-world cottage floor/door integration, base/upgrade layouts, persistent fixtures, field fence/animal/orchard state and map-click interactions | **Implemented foundation — active 1.0 validation** | Verify in-game entry/return, save/load, direct fence/tree placement and Wick Hallow lamb purchase. Stable facility roles reserve storage, water, heat, fuel and food production for later survival mechanics. The source does not define crop rows. |
| Physical map objects: source tile-object placements across builders | Doors, stairs, ladders, journals, ledgers, evidence, altars, ore, siege objects, signs and other meaningful objects | Target has 520 prop records across 508 anchors, plus floor-local objects and feature-specific props; new purpose-built floor presenters and a source-type crosswalk cover the meaningful object families | **Implemented foundation — active 1.0 validation** | Verify object placement, collision/reachability and visual distinction in representative interiors. Do not compare raw counts: decorative props may be grouped, adapted or procedurally placed. |

## Genuine outstanding World Map 1.0 work

These are the three active map-content tracks. General engine verification and visual QA remain quality gates, not separate content categories. The [entrance/return register](campaign2_entrance_return_register.md) and [World Map 1.0 scope](WORLD_MAP_1_0_SCOPE.md) are the operational checklists.

1. **Interior entrances and returns.** The 71-location contract manifest is validated. Six active sites still lack exterior joins: Corvin Ashgrave Barrow, Vessel-Seeker's Crypt, Lich Chapterhouse, Abandoned House, Northwatch Keep and Ridgehold Keep. Nine Kragmoor/Silverhart records are explicitly deferred, and one obsolete record remains excluded. The 52 linked entries and three active site transitions have stable IDs and return policies, but their in-game traversal still needs verification. Ordinary buildings remain physically continuous; the three-node fast-travel network is a deliberate source-faithful exception, not a generic teleport-door system.
2. **Cottage and field construction.** The base cottage, upgraded house, continuous physical door, persistent fixtures, field fences, orchard planting and Wick Hallow lamb purchase now have state and presentation hooks. Remaining work is in-game testing and save/load verification. Keep stable IDs and facility roles for later storage, water, food, fuel, heat and warmth systems.
3. **Meaningful physical objects.** The source-type crosswalk and purpose-built presenter now cover the meaningful floor-object families, including doors, stairs, storage, hearths, evidence, journals, altars, ore and siege objects. The Northwatch gate lever and homestead fixtures have spatial definitions. Remaining work is representative in-game visual, collision and reachability verification. Match by gameplay purpose and stable identity, not raw prop counts.

**Deferred beyond World Map 1.0:** All unfinished Kragmoor and Silverhart spatial work, including remaining palace/barracks work, Corstane Manor, Builder House, three numbered outlying houses and both secret-tunnel entry links. Their records remain intact; they are not blockers for the exploration milestone.

## Explicitly not map-port backlog

- The 16,566 source terrain cells as individual placements.
- The difference between 16,566 source cells and 4,732 target JSON-backed cells.
- Random tree, bush, grass or rock distribution.
- Exact procedural road wiggles when route topology is retained.
- Crop rows that the source never authored.
- NPC placement/AI, dialogue, services, quests, encounters, faction simulation and persistence.
- Running the game in Godot or visually inspecting the result. Those are general QA gates for all work, not map-port content.

## Future survival and homestead compatibility

World Map 1.0 does not implement carrying capacity, hunger, warmth, thirst or ammunition consumption. Map data should nevertheless avoid blocking those systems later:

- Give every storage fixture/container a stable ID and a distinct inventory/container role; do not bake storage contents into building meshes.
- Represent the player's cottage as facility anchors (rest/bed, heat/fireplace, storage, water supply, food production and future workspaces), not one opaque "house built" flag.
- Keep field plots, fence segments, orchard trees and livestock as separate persistent world features. Crops and food yields should be simulation data, not decorative crop-row meshes.
- Use resource-node IDs and state for consumables such as arrows, timber, ore, food and fuel. Map presentation must not own their quantities.
- Preserve room for a well or rainwater collection point and a fuel store without requiring the survival mechanics to exist now.

These are spatial/data contracts only; do not implement survival penalties or resource consumption as part of this map pass.

## Future survival and homestead compatibility

World Map 1.0 does not implement carrying capacity, hunger, warmth, thirst or ammunition consumption. Map data should nevertheless avoid blocking those systems later:

- Give every storage fixture/container a stable ID and a distinct inventory/container role; do not bake storage contents into building meshes.
- Represent the player's cottage as facility anchors (rest/bed, heat/fireplace, storage, water supply, food production and future workspaces), not one opaque "house built" flag.
- Keep field plots, fence segments, orchard trees and livestock as separate persistent world features. Crops and food yields should be simulation data, not decorative crop-row meshes.
- Use resource-node IDs and state for consumables such as arrows, timber, ore, food and fuel. Map presentation must not own their quantities.
- Preserve room for a well or rainwater collection point and a fuel store without requiring the survival mechanics to exist now.

These are spatial/data contracts only; do not implement survival penalties or resource consumption as part of this map pass.

## Measurement

There is **no defensible overall percentage**, and this register intentionally does not manufacture one. World Map 1.0 completion is reported against the three active feature groups above. Kragmoor surface geography and the remaining Silverhart palace interiors are deferred, not counted as 1.0 blockers. Source-cell counts remain diagnostic metadata only.
