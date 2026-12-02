# Unified World Model

## Decision

Silverhart Saga has one world, represented in one coordinate system and one authoritative world-data model. The preview, campaign renderer, movement, collision, navigation, settlement presentation, and streaming are consumers of that model. They must not maintain parallel geographic interpretations.

This is a migration contract, not permission to add another runtime abstraction that translates between old representations.

## Canonical representation

- Coordinates are global axial hex coordinates `(q, r)` in the Campaign 2 world frame.
- Every authored geographic feature has a stable ID and global axial coordinates in source data.
- Terrain, hydrology, elevation, roads, bridges, settlement footprints, doors, vegetation constraints, and POI anchors are authored against the same frame.
- The world-data model answers terrain, elevation, feature ownership, and movement properties for a global hex. Rendering and simulation consume those answers.
- Chunk coordinates are derived only for storage/streaming. They are not a second geographic coordinate system.
- World-space `Vector3` positions are derived at the presentation boundary from global axial coordinates and elevation. They are not authored as an alternative map.

## Ownership rules

1. **World geography owns land and water.** A river is authored once. A settlement may add a bridge or bank-side feature, but may not define a second copy of the river.
2. **World features own occupancy.** Roads, bridges, buildings, walls, doors, fields and props have one stable identity and one global location. A feature's movement effect is part of its canonical definition.
3. **World simulation owns mutable state.** Open/closed doors, destructible objects, character occupancy and other runtime changes are layered over immutable authored geography; they do not rewrite or duplicate the source map.
4. **Presentations are read-only consumers.** Preview and campaign presentation can choose camera, detail, visibility, and streaming radius. They cannot invent terrain or change walkability.
5. **Streaming is not semantics.** Loading or unloading a chunk must not change terrain, collision, walkability, elevation, or feature identity.

## Existing duplication to remove

The current implementation has multiple overlapping sources and frames:

- `data/world/campaign2_geography.json` stores coarse strategic geography and a strategic river path.
- `data/world/regions/silverhart_heartland/hydrology.gd` procedurally creates a local axial stream and fort waterways.
- `data/settlements/hollowmere/terrain.gd` separately authors a Hollowmere stream centreline, width samples, bridge exception, and local terrain rules.
- `scripts/world/main_campaign_world_map_data.gd` maps between the strategic grid and the local axial grid.
- `scripts/world/settlement_definition_source_adapters.gd` converts several settlement source formats into a canonical-looking envelope.
- `scripts/world/campaign2_world_terrain_data.gd` combines those sources with precedence rules, while `campaign2_world_cell_loader.gd` and `campaign2_regional_world_stream.gd` independently materialise gameplay cells and meshes.

These are migration targets, not architecture to extend. In particular, do not add another translator, precedence layer, or settlement-specific movement implementation to solve a local symptom.

## Migration sequence

### Phase 1 — inventory and freeze
- Identify every authored terrain/hydrology/road/bridge/settlement source and every runtime consumer.
- Record the existing world coordinate frame and validate the current Hollowmere origin, river centreline, bridge and starting-player anchor against visible and logical cells.
- Do not add new geography to legacy sources while migration is underway.

### Phase 2 — canonical world data
- Promote the global axial world frame to the only authored geographic frame.
- Move the existing Hollowmere river, regional stream, strategic waterways, roads, bridge and settlement features into the canonical world data.
- Rebase source coordinates once in authored data, preserving stable feature IDs and the source geometry.
- Make water/land/bridge relationships explicit feature data. A bridge is a traversable feature over water, not an exception hidden in a separate river implementation.
- Add validation for duplicate feature IDs, invalid coordinates, disconnected river segments, invalid bridge crossings, and overlapping contradictory occupancy.

### Phase 3 — one query model
- Replace the merged precedence logic with one world query over canonical data.
- Derive terrain, elevation, walkability, movement cost and feature identity from that query.
- Make campaign simulation cells and preview meshes consume the same query result.
- Keep mutable state in WorldSimulation and resolve it consistently over the authored world.

### Phase 4 — remove parallel systems
- Remove local settlement terrain providers and runtime source adapters once their data is migrated.
- Remove the strategic-to-local geographic conversion from runtime world queries.
- Remove duplicate stream generation and special-case river/bridge rules.
- Keep settlement files only as modular authored content files, all using global coordinates and the same schema.

### Phase 5 — prove parity
- Add automated tests comparing preview and campaign queries for every hex in representative loaded chunks.
- Assert identical terrain, elevation, feature identity and movement properties across preview/campaign consumers and chunk boundaries.
- Include Hollowmere's riverbanks, stream, bridge, tavern approach, village perimeter and neighbouring countryside.
- Add regression coverage for at least one other settlement and a regional waterway.
- Verify that walking to the riverbank and crossing the bridge works in-game, while water remains impassable except at authored crossings.

## Non-goals

- Do not replace modular authoring files with one giant file.
- Do not preserve legacy coordinate frames behind a more sophisticated adapter.
- Do not create a Hollowmere-only river fix.
- Do not treat visible terrain as proof of playable terrain.
- Do not merge this refactor directly to `main`; work on feature branches targeting `dev`.

## Acceptance criteria

The refactor is complete only when a world feature has one authored identity and one global location, and all consumers derive the same result from it. The same hex cannot be grass in preview and water in gameplay, or walkable in one consumer and blocked in another, because those consumers no longer have independent geographic implementations.
