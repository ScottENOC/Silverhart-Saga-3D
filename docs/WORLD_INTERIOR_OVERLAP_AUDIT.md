# Continuous interior overlap audit

Audit scope: 50 currently eligible single-building, single-ground-floor interiors in the regional settlement catalogue, generated through the production floor-map builder. This includes Northwatch and Ridgehold keeps, whose source-authored regional fort terrain features supply the visible floors, walls and gates while the shared building registry owns their continuous ground-floor masks. The two multi-building compounds (Silverhart Palace and the Thieves Guild/vault) are audited separately and bring the regional overlap-audit total to 52 entries.

## Current exterior/interior link inventory

The current catalogue contains 71 location/link records: 61 fully linked building or dungeon identities, 6 deliberate site-transition records, 3 unsupported legacy Silverhart house entries retained unlinked for provenance, and 1 obsolete Hollowmere store placeholder marked legacy-unreferenced. The six site-transition records comprise three streamed deep-floor cave sites (Kragmoor, Emberlode Mine and Thieves' Cove), Sil'thandriel's continuous settlement-scale canopy, and the two named secret-tunnel network endpoints. Corvin Ashgrave's Barrow and Vessel-Seeker's Crypt are now among the 61 linked identities, each with one continuous single-floor site identity.

## Findings

- 0 floor-to-floor overlaps.
- 2 building pairs previously had floor-to-perimeter-wall intersections: Reddale Inn / Reddale Smithy and Silverhart Stables / Silverhart Clothier.
- 5 building pairs have coincident perimeter-wall cells. These are boundary adjacency, not overlapping walkable rooms.
- Corstane Manor's source footprint is asymmetric. Its source builder shifts the west wall one column inward and moves the door to (36,-502). The settlement catalogue now carries the exact explicit floor and wall masks from the multi-storey location definition instead of relying on a symmetric half-width/half-height approximation.

## Generic boundary resolution

`Campaign2BuildingBoundaryResolver` accepts a batch of authored building floor/wall masks. A wall cell occupying another building's walkable floor is converted into a single shared face between the two walkable cells. Coincident wall cells are deduplicated. The resolver returns normalized per-building wall masks and shared boundary geometry; it does not change building centres, dimensions, floor cells, or movement ownership.

The overlap audit feeds its complete eligible batch through this resolver and verifies that the known floor/wall pairs become shared faces rather than blocked neighbour floor cells.

## Runtime presentation and remaining validation

The shared settlement feature composer now resolves explicit axial footprint masks as a batch before chunk presentation. It assigns each shared edge to one building, and the generic `WorldBuildingFactory` emits that wall face once. Corstane Manor's exact source floor/wall masks now drive its rendered hex-tile foundation/floor and perimeter wall faces; the source entrance threshold is used for its door presentation. The rectangular shell is not emitted for an explicit-mask building.

This is presentation geometry, not a new physics-collision implementation. Gameplay movement and door blocking continue to be governed by the authoritative simulation map and building/door registry. Roof dimensions remain the existing archetype values and need an in-game fit check against the corrected footprint. Roof overhangs, wall thickness, furniture, and neighbouring terrain props are outside this axial-mask audit.

## Interior transition policy

Ordinary buildings use physical, continuous-world entrances. A house, shop, inn, keep or other conventional building must not become a teleport destination merely because a separate interior scene is easier to implement.

A separate streamed floor or scene remains an explicit exception for locations whose scale or complexity makes a continuous rendered space impractical. The preferred exception still has a physical, source-matched surface entrance; the transition occurs beyond that entrance and is recorded on the location link rather than inferred from a generic door. The link registry now enforces that ordinary buildings and fort keeps use physical continuous-world entry, reserves streamed-floor/scene policies for cave or dungeon sites, and reserves the named shortcut policy for the secret-tunnel network. Existing examples include streamed deep floors for Kragmoor, Emberlode Mine and Thieves' Cove. Corvin Ashgrave's Barrow and Vessel-Seeker's Crypt instead reuse their authored regional surface floors as continuous multi-room sites; neither receives duplicate room meshes or a duplicate cave shell.

Northwatch and Ridgehold keep interiors are ordinary single-floor continuous spaces. The existing regional fort terrain features own their floor/wall presentation, while the shared building and door registries own movement and entrance state. No duplicate keep shell is generated.

## Source-backed dungeon sites and approaches

Corvin Ashgrave's Barrow and Vessel-Seeker's Crypt each have one stable site/building identity shared by all authored rooms and doors. Their surface cave mouths are physical west-facing thresholds in the regional terrain; the dungeon-site integrator waits for the entrance cell to load, then registers the site and each source door as its chunk becomes available. Door state is shared through `BuildingRegistry` and `WorldSimulation.sync_door_map_state()`, so closing or reopening a registered entrance updates movement and line-of-sight state without generating a second floor mesh.

Thieves' Cove's source transition records generate six reciprocal stair tile objects across the entrance, smugglers' den, hidden vault and wilderness tunnel-junction floors. The runtime presents `stair_up`/`stair_down` objects as labelled markers; the wilderness endpoint also retains its distinct tunnel-junction object. Regression coverage checks all six stair objects, their walkable landings and the junction marker.

Terrain-level entrance checks cover the three physical cave mouths (Thieves' Cove, Vessel-Seeker's Crypt and Corvin Ashgrave's Barrow), Emberlode Mine's surface threshold and short path, and Kragmoor Gate Hall's threshold and continuous approach path. These checks establish logical terrain continuity; the 3D dressing and visual fit still require in-game inspection.

Three older Silverhart outlying-house records remain deliberately unlinked, but source review has narrowed their provenance: they were introduced in Silverhart-Saga-3D PR #341, not found in the current Hex-crpg `buildSilverhartPalace` source. The current source defines exactly three outlying homes at (23, -546), (48, -546) and (-32, -476), already represented by the linked `silverhart_outlying_house_1/2/3` records. The legacy entries at (63, -546), (88, -546) and (20, -476) have no matching room-generation statements in the source function. They are retained only as unverified catalogue history, excluded from source-parity counts, and must not be given invented exterior shells or aliased to the three source homes.

## Multi-room and multi-storey geometry audit

The expanded `test_campaign2_multistory_geometry_overlap_audit.gd` now builds the authored floors through the production multi-storey floor-map builder and checks:

- Every built floor's wall mask is disjoint from its own walkable floor mask.
- Visible rooms on multi-room floors can each be built independently and have no pairwise walkable-cell intersections.
- Walkable masks from different locations do not overlap when they occupy the same authored floor elevation. Different elevations are compared separately because stacked floors may legitimately share XY coordinates.
- Every registered multi-storey location is included in the audit.

Previously passing Godot 4.7.2 geometry-audit baseline: **71 locations, 87 built floors, 89 authored rooms, 6 multi-room floors, 9 multi-storey locations, 2 intentional host-surface placeholders, and 0 cross-location floor-overlap pairs**. The current branch's full rerun remains pending. The two skipped records are empty floor-0 host-surface anchors for tunnel endpoints; the actual tunnel floor geometry is authored on floor -9 and is included in the audit. The audit also completed the independent room checks without reporting room intersections.

This validates authored axial walkable and wall masks, not final rendered fit. In-game inspection is still required for roof fit/overhangs, wall thickness, furniture, doors and nearby terrain props.
