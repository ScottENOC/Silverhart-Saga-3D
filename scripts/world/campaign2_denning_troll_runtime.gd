class_name Campaign2DenningTrollRuntime
extends "res://scripts/world/campaign2_druid_grove_actor_runtime.gd"
## Adds the source-authored Skarnak's Hold troll to the shared streamed world.
## CharacterState is simulation-owned; this runtime only manages its Ara visual.

const MONSTER_FACTORY = preload("res://scripts/simulation/campaign_monster_character_factory.gd")
const ORC_TROLL_CONTENT = preload("res://scripts/simulation/orc_stronghold_troll_quest_content.gd")
const TROLL_ID := ORC_TROLL_CONTENT.TROLL_ID
const TROLL_MODEL := "res://art/characters/monsters/denning_troll_ara.glb"
const SOURCE_TROLL_OFFSET := Vector2i(13, 4)
const TROLL_MOVE_PRESENTATION_SECONDS := 0.8


func present_chunk(chunk_root: Node3D, chunk_min: Vector2i, chunk_size: int) -> Dictionary:
	var base_result: Dictionary = super.present_chunk(chunk_root, chunk_min, chunk_size)
	if not bool(base_result.get("ok", false)):
		return base_result
	var troll_hex := _troll_source_hex()
	if _contains(troll_hex, chunk_min, chunk_size):
		_ensure_troll_registered(troll_hex)
		_sync_presentations()
	return {
		"ok": true,
		"registered": actors_by_id.keys(),
		"troll_id": TROLL_ID,
		"troll_defeated": ORC_TROLL_CONTENT.troll_is_defeated(simulation)
	}


func _sync_presentations() -> void:
	if simulation == null or world_stream == null:
		return
	super._sync_presentations()
	_ensure_actor_for_state(TROLL_ID)
	var actor := actors_by_id.get(TROLL_ID) as Node3D
	var state := simulation.get_character(TROLL_ID) if simulation != null else null
	if actor != null and is_instance_valid(actor):
		actor.visible = state != null and state.alive and _is_hex_chunk_loaded(state.axial)


func _ensure_actor_for_state(character_id: String) -> void:
	if character_id != TROLL_ID:
		super._ensure_actor_for_state(character_id)
		return
	var state := simulation.get_character(TROLL_ID)
	if state == null or not state.alive:
		return
	var existing := actors_by_id.get(TROLL_ID) as Node3D
	if existing != null and is_instance_valid(existing):
		return
	if not _is_hex_chunk_loaded(state.axial):
		return
	var profile := character_registry.get_monster_profile(TROLL_ID)
	var monster_template := character_registry.get_monster_template(String(profile.get("monster_type", "troll")))
	var actor := CREATURE_ACTOR_SCRIPT.new() as CreatureActor
	actor.name = state.id
	actor.creature_kind = "troll"
	actor.behaviour = "predator"
	actor.model_path = String(profile.get("model_path", TROLL_MODEL))
	actor.model_scale = float(profile.get("model_scale", 1.35))
	actor.axial_hex = state.axial
	actor.simulation_state = state
	actor.position = _world_position_for_hex(state.axial)
	actor.set_meta("character_id", TROLL_ID)
	actor.set_meta("campaign2_actor_id", TROLL_ID)
	actor.set_meta("campaign2_combat_actor_id", TROLL_ID)
	actor.set_meta("side", state.side)
	actor.set_meta("experience_value", int(profile.get("exp_value", monster_template.get("exp_value", 0))))
	actor.add_to_group("creature_actors")
	add_child(actor)
	actors_by_id[TROLL_ID] = actor


func _on_character_moved(character_id: String, from_hex: Vector2i, to_hex: Vector2i) -> void:
	if character_id != TROLL_ID:
		super._on_character_moved(character_id, from_hex, to_hex)
		return
	var actor := actors_by_id.get(TROLL_ID) as CreatureActor
	if actor == null or not is_instance_valid(actor):
		return
	actor.axial_hex = to_hex
	actor.present_move_to(to_local(_world_position_for_hex(to_hex)), TROLL_MOVE_PRESENTATION_SECONDS)


func _troll_source_hex() -> Vector2i:
	for location in terrain_data.locations:
		if location is Dictionary and String(location.get("id", "")) == "skarnaks_hold":
			var centre := Vector2i(int(location.get("q", 0)), int(location.get("r", 0)))
			return centre + SOURCE_TROLL_OFFSET
	return Vector2i(441, 21)


func _ensure_troll_registered(source_hex: Vector2i) -> void:
	var existing := simulation.get_character(TROLL_ID)
	if existing != null:
		_connect_troll_lifecycle(existing)
		return
	if ORC_TROLL_CONTENT.troll_is_defeated(simulation):
		return
	simulation.ensure_exploration_region(source_hex)
	var spawn_hex := source_hex
	if (
		not simulation.map_data.has_cell(spawn_hex)
		or not simulation.map_data.is_walkable(spawn_hex)
		or simulation.occupied_hexes.has(spawn_hex)
	):
		spawn_hex = _find_open_spawn_hex(source_hex, [])
	if spawn_hex == _invalid_hex():
		push_warning("No free walkable hex is available for the Denning Troll outside Skarnak's Hold.")
		return
	var profile := character_registry.get_monster_profile(TROLL_ID)
	if profile.is_empty():
		push_warning("Denning Troll has no authored monster identity profile.")
		return
	profile["monster_template"] = character_registry.get_monster_template(String(profile.get("monster_type", "troll")))
	var state: CharacterState = MONSTER_FACTORY.create_state(profile, spawn_hex)
	if state == null:
		push_warning("Could not create the Denning Troll's persistent CharacterState.")
		return
	if not _troll_footprint_is_clear(state, spawn_hex):
		spawn_hex = _find_open_troll_footprint_hex(source_hex, state)
		if spawn_hex == _invalid_hex():
			push_warning("No clear three-hex footprint is available for the Denning Troll outside Skarnak's Hold.")
			return
		state.axial = spawn_hex
	state.display_name = "Denning Troll"
	state.side = "neutral"
	state.combat_dormant = false
	state.impassable_to_player = true
	if not state.tags.has("orc_stronghold_denning_troll"):
		state.tags.append("orc_stronghold_denning_troll")
	if not state.tags.has("campaign2_streamed_npc"):
		state.tags.append("campaign2_streamed_npc")
	simulation.register_character(state)
	_connect_troll_lifecycle(state)


func _troll_footprint_is_clear(state: CharacterState, anchor: Vector2i) -> bool:
	if state == null:
		return false
	for occupied_hex in state.occupied_hexes_at(anchor):
		if not simulation.map_data.has_cell(occupied_hex) or not simulation.map_data.is_walkable(occupied_hex) or simulation.occupied_hexes.has(occupied_hex):
			return false
	return true


func _find_open_troll_footprint_hex(origin: Vector2i, state: CharacterState) -> Vector2i:
	for radius in range(1, 13):
		var candidates: Array[Vector2i] = []
		for q in range(origin.x - radius, origin.x + radius + 1):
			for r in range(origin.y - radius, origin.y + radius + 1):
				var candidate := Vector2i(q, r)
				if HexGrid.distance(origin, candidate) == radius:
					candidates.append(candidate)
		candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			if a.x != b.x:
				return a.x < b.x
			return a.y < b.y
		)
		for candidate in candidates:
			if _troll_footprint_is_clear(state, candidate):
				return candidate
	return _invalid_hex()


func _connect_troll_lifecycle(state: CharacterState) -> void:
	if state == null:
		return
	var callback := Callable(self, "_on_troll_lifecycle_changed")
	if not state.lifecycle_changed.is_connected(callback):
		state.lifecycle_changed.connect(callback)
	if not state.alive:
		ORC_TROLL_CONTENT.record_troll_defeated(simulation)


func _on_troll_lifecycle_changed(character_id: String, transition: String) -> void:
	if character_id != TROLL_ID or transition not in ["died", "died_from_poison"]:
		return
	var result := ORC_TROLL_CONTENT.record_troll_defeated(simulation)
	if bool(result.get("ok", false)):
		simulation.action_committed.emit(SimulationEvent.new(
			"denning_troll_defeated",
			TROLL_ID,
			simulation.player_character_id,
			{"quest_id": ORC_TROLL_CONTENT.QUEST_ID, "hex": simulation.get_character(TROLL_ID).axial}
		))
