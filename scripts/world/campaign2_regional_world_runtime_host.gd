class_name Campaign2RegionalWorldRuntimeHost
extends "res://scripts/world/campaign2_regional_world_stream.gd"
## Runtime owner for the continuous Campaign 2 terrain stream.
## The starting Hollowmere scene keeps its authored local presentation; this
## host streams all other world chunks into the same authoritative simulation.

const PRELOADED_CHUNK_RADIUS := 4
const SKARNAKS_HOLD_WORLD_SERVICE = preload("res://scripts/world/skarnaks_hold_world_service.gd")

var simulation: WorldSimulation
var player_character_id := "player"
var configured := false


func configure(source_simulation: WorldSimulation, source_terrain_data: Campaign2WorldTerrainData, source_player_id: String = "player") -> Dictionary:
	if source_simulation == null or source_terrain_data == null:
		return {"ok": false, "reason": "missing_simulation_or_terrain"}
	if source_simulation.world_cell_loader == null:
		return {"ok": false, "reason": "missing_world_cell_loader"}
	var player := source_simulation.get_character(source_player_id)
	if player == null:
		return {"ok": false, "reason": "missing_player"}
	simulation = source_simulation
	player_character_id = source_player_id
	ecology_simulation = source_simulation
	terrain_data = source_terrain_data
	settlement_builder = SETTLEMENT_BUILDER_SCRIPT.new(
		terrain_data.settlement_layouts,
		null,
		simulation
	) as Campaign2SettlementBuilder
	if not _ensure_multistory_registry():
		return {"ok": false, "reason": "multistory_registry_unavailable"}
	_create_materials()
	simulation.world_cell_loader.terrain_data = terrain_data
	target = HexGrid.axial_to_world(player.axial, HEX_RADIUS, terrain_data.elevation_for_hex(player.axial))
	configured = true
	return {
		"ok": true,
		"settlement_count": settlement_builder.settlements.size(),
		"preloaded_chunk_radius": PRELOADED_CHUNK_RADIUS
	}


func world_position_for_hex(hex: Vector2i) -> Vector3:
	return _world_position_for_hex(hex)


func is_initial_chunk_preloaded(chunk: Vector2i) -> bool:
	return absi(chunk.x) <= PRELOADED_CHUNK_RADIUS and absi(chunk.y) <= PRELOADED_CHUNK_RADIUS


func _process(delta: float) -> void:
	if not configured or simulation == null:
		return
	var player := simulation.get_character(player_character_id)
	if player != null:
		target = HexGrid.axial_to_world(player.axial, HEX_RADIUS, terrain_data.elevation_for_hex(player.axial))
	super._process(delta)


func _build_chunk(chunk: Vector2i) -> Node3D:
	# Hollowmere's opening 9x9 chunk area is already rendered by its authored
	# settlement scene. Keep the gameplay cells loaded there, but do not draw a
	# second copy of its terrain over the tavern/village presentation.
	if is_initial_chunk_preloaded(chunk):
		var placeholder := Node3D.new()
		placeholder.name = "PreloadedGameplayChunk_%d_%d" % [chunk.x, chunk.y]
		add_child(placeholder)
		return placeholder
	var chunk_root := super._build_chunk(chunk)
	if simulation != null:
		var skarnaks_hold_result := SKARNAKS_HOLD_WORLD_SERVICE.present_chunk(simulation, chunk_root, chunk * CHUNK_SIZE, CHUNK_SIZE, terrain_data)
		if not bool(skarnaks_hold_result.get("ok", false)):
			push_warning("Skarnak's Hold actor streaming failed: %s" % skarnaks_hold_result)
	if simulation != null and simulation.campaign_journal != null:
		if bool(simulation.campaign_journal.world_flags.get("northwatch_siege_engine_destroyed", false)) or bool(simulation.campaign_journal.world_flags.get("northwatch_siege_engine_disabled", false)):
			var destroyed_engine := chunk_root.find_child("NorthwatchSiegeEngine", true, false)
			if destroyed_engine != null:
				destroyed_engine.queue_free()
	return chunk_root
