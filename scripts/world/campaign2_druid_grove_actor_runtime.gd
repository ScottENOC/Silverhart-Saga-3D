class_name Campaign2DruidGroveActorRuntime
extends Node3D
## Owns the persistent live actors and movement for the Emberwood Grove arc.
## Simulation state survives chunk unloads; this node owns only their visuals.

const CHARACTER_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const CHARACTER_FACTORY = preload("res://scripts/simulation/campaign_character_factory.gd")
const CHARACTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const CREATURE_ACTOR_SCRIPT = preload("res://scripts/presentation/creature_actor.gd")
const ANIMAL_CATALOG = preload("res://scripts/simulation/animal_catalog.gd")
const TRACK_PRESENTATION = preload("res://scripts/world/world_unicorn_track_presentation.gd")

const CHUNK_SIZE := 24
const HEX_RADIUS := HexGrid.DEFAULT_RADIUS_M
const UNICORN_PATROL_INTERVAL_SECONDS := 24.0
const UNICORN_ID := "wild_unicorn"
const NESSA_ID := "elder_nessa_wren"
const WOLF_IDS: Array[String] = [
	"druid_grove_feral_wolf_01",
	"druid_grove_feral_wolf_02",
	"druid_grove_feral_wolf_03"
]
const WOLF_MODEL := "res://art/creatures/quaternius/Wolf.gltf"
const UNICORN_MODEL := "res://art/creatures/quaternius/Horse_White.gltf"

var simulation: WorldSimulation
var terrain_data: Campaign2WorldTerrainData
var world_stream: Campaign2RegionalWorldStream
var character_registry: Campaign2CharacterDefinitionRegistry
var actors_by_id: Dictionary = {}
var _next_patrol_time := -1.0


func configure(source_simulation: WorldSimulation, source_terrain: Campaign2WorldTerrainData, stream: Campaign2RegionalWorldStream) -> Dictionary:
	if source_simulation == null or source_terrain == null or stream == null:
		return {"ok": false, "reason": "missing_druid_grove_runtime_dependency"}
	simulation = source_simulation
	terrain_data = source_terrain
	world_stream = stream
	character_registry = CHARACTER_REGISTRY_SCRIPT.new() as Campaign2CharacterDefinitionRegistry
	if not simulation.character_moved.is_connected(_on_character_moved):
		simulation.character_moved.connect(_on_character_moved)
	if not simulation.clock.time_advanced.is_connected(_on_time_advanced):
		simulation.clock.time_advanced.connect(_on_time_advanced)
	return {"ok": true}


## Called by the terrain stream as each chunk is built. Actor roots live under
## this runtime, not the chunk, so a chunk unload never deletes campaign state
## or a moving actor.
func present_chunk(_chunk_root: Node3D, chunk_min: Vector2i, chunk_size: int) -> Dictionary:
	if simulation == null or terrain_data == null:
		return {"ok": false, "reason": "runtime_not_configured"}
	var grove_centre := _grove_centre()
	var nessa_hex := grove_centre + Vector2i(0, 1)
	if _contains(nessa_hex, chunk_min, chunk_size):
		_ensure_nessa_registered(nessa_hex)
	var vale_centre := grove_centre + Vector2i(-20, 14)
	if _chunk_intersects_disk(chunk_min, chunk_size, vale_centre, TRACK_PRESENTATION.PATROL_RADIUS + 2.0):
		_ensure_unicorn_registered(grove_centre)
	_sync_presentations()
	return {"ok": true, "registered": actors_by_id.keys()}


func _process(_delta: float) -> void:
	_sync_presentations()


func _grove_centre() -> Vector2i:
	for location in terrain_data.locations:
		if location is Dictionary and String(location.get("id", "")) == "emberwood_grove":
			return Vector2i(int(location.get("q", 0)), int(location.get("r", 0)))
	return Vector2i(-266, 10)


func _ensure_nessa_registered(authored_hex: Vector2i) -> void:
	if simulation.get_character(NESSA_ID) != null:
		return
	var npc := character_registry.get_npc_definition(NESSA_ID)
	if npc.is_empty():
		push_warning("Druid Grove cannot resolve Elder Nessa's authored NPC profile.")
		return
	npc["id"] = NESSA_ID
	simulation.ensure_exploration_region(authored_hex)
	var spawn_hex := _find_open_spawn_hex(authored_hex, [])
	if spawn_hex == _invalid_hex():
		push_warning("No free walkable hex is available for Elder Nessa.")
		return
	var progression := {
		"race": String(npc.get("race", "elf")),
		"class_levels": npc.get("class_levels", []),
		"skill_picks": npc.get("skill_picks", [])
	}
	var profile := {
		"progression": progression,
		"extra_inventory": npc.get("equipment", []),
		"party": {"starts_in_party": false}
	}
	var state := CHARACTER_FACTORY.create_npc_state(
		NESSA_ID,
		String(npc.get("name", "Elder Nessa Wren")),
		spawn_hex,
		profile,
		{}
	)
	if state == null:
		push_warning("Could not create Elder Nessa's campaign CharacterState.")
		return
	state.side = "neutral"
	state.race = String(npc.get("race", "elf"))
	state.combat_dormant = true
	state.progression_mode = "npc"
	var appearance: Dictionary = npc.get("appearance", {})
	state.gender_presentation = String(appearance.get("gender_presentation", "Feminine"))
	state.pronouns = String(appearance.get("pronouns", "she/her"))
	state.tags.append("campaign2_streamed_npc")
	var faction_id := String(npc.get("faction_id", "")).strip_edges()
	if not faction_id.is_empty():
		state.tags.append("faction:" + faction_id)
	simulation.register_character(state)


func _ensure_unicorn_registered(grove_centre: Vector2i) -> void:
	if simulation.get_character(UNICORN_ID) != null:
		return
	var waypoints := _patrol_waypoints(grove_centre)
	if waypoints.is_empty():
		return
	var spawn_hex := waypoints[0]
	simulation.ensure_exploration_region(spawn_hex)
	var free_hex := _find_open_spawn_hex(spawn_hex, [])
	if free_hex == _invalid_hex():
		push_warning("No free walkable hex is available for the wild unicorn.")
		return
	var state: CharacterState = ANIMAL_CATALOG.create_state(
		"unicorn", UNICORN_ID, "Wild Unicorn", free_hex, 812024
	)
	if state == null:
		return
	state.side = "neutral"
	state.combat_dormant = true
	state.tags.append("wild_unicorn")
	state.tags.append("fey")
	var registration := simulation.register_animal(state)
	if not bool(registration.get("ok", false)):
		push_warning("Could not register the wild unicorn: %s" % registration)
		return
	simulation.campaign_journal.world_flags["wild_unicorn_patrol_target_index"] = 1
	_next_patrol_time = simulation.clock.world_seconds + UNICORN_PATROL_INTERVAL_SECONDS


func _patrol_waypoints(grove_centre: Vector2i) -> Array[Vector2i]:
	var vale_centre := grove_centre + Vector2i(-20, 14)
	var offset := vale_centre - TRACK_PRESENTATION.VALE_CENTER
	var result: Array[Vector2i] = []
	for waypoint in TRACK_PRESENTATION.PATROL_WAYPOINTS:
		result.append(waypoint + offset)
	return result


func _on_time_advanced(world_seconds: float) -> void:
	if simulation == null or simulation.is_in_combat:
		return
	var unicorn := simulation.get_character(UNICORN_ID)
	if unicorn == null or not unicorn.alive:
		return
	if _next_patrol_time < 0.0:
		_next_patrol_time = world_seconds + UNICORN_PATROL_INTERVAL_SECONDS
	if world_seconds + 0.0001 < _next_patrol_time:
		return
	_next_patrol_time = world_seconds + UNICORN_PATROL_INTERVAL_SECONDS
	_advance_unicorn_one_hex()


func _advance_unicorn_one_hex() -> void:
	var unicorn := simulation.get_character(UNICORN_ID)
	if unicorn == null or not unicorn.alive:
		return
	var waypoints := _patrol_waypoints(_grove_centre())
	if waypoints.is_empty():
		return
	var target_index := posmod(int(simulation.campaign_journal.world_flags.get("wild_unicorn_patrol_target_index", 1)), waypoints.size())
	var target_hex := waypoints[target_index]
	if unicorn.axial == target_hex:
		target_index = posmod(target_index + 1, waypoints.size())
		simulation.campaign_journal.world_flags["wild_unicorn_patrol_target_index"] = target_index
		target_hex = waypoints[target_index]
	var path := simulation.find_path(UNICORN_ID, target_hex)
	if path.size() < 2:
		return
	var next_hex: Vector2i = path[1] if path[0] == unicorn.axial else path[0]
	if HexGrid.distance(unicorn.axial, next_hex) != 1:
		return
	simulation.try_move_character(UNICORN_ID, next_hex)


func _on_character_moved(character_id: String, _from_hex: Vector2i, to_hex: Vector2i) -> void:
	var actor := actors_by_id.get(character_id) as Node3D
	if actor == null or not is_instance_valid(actor):
		return
	var world_position := _world_position_for_hex(to_hex)
	if actor is CreatureActor:
		(actor as CreatureActor).axial_hex = to_hex
		(actor as CreatureActor).play_move()
	var tween := create_tween()
	tween.tween_property(actor, "position", world_position, 0.32)
	if actor is CreatureActor:
		tween.finished.connect((actor as CreatureActor).play_idle)
	_sync_presentations()


func _sync_presentations() -> void:
	if simulation == null or world_stream == null:
		return
	_ensure_actor_for_state(NESSA_ID)
	_ensure_actor_for_state(UNICORN_ID)
	for wolf_id in WOLF_IDS:
		_ensure_actor_for_state(wolf_id)
	for character_id in actors_by_id.keys().duplicate():
		var actor := actors_by_id[character_id] as Node3D
		var state := simulation.get_character(String(character_id))
		if actor == null or not is_instance_valid(actor):
			actors_by_id.erase(character_id)
			continue
		actor.visible = state != null and state.alive and _is_hex_chunk_loaded(state.axial)


func _ensure_actor_for_state(character_id: String) -> void:
	var state := simulation.get_character(character_id)
	if state == null:
		return
	var existing := actors_by_id.get(character_id) as Node3D
	if existing != null and is_instance_valid(existing):
		return
	if not _is_hex_chunk_loaded(state.axial):
		return
	if character_id == NESSA_ID:
		_create_nessa_actor(state)
	elif character_id == UNICORN_ID:
		_create_creature_actor(state, "unicorn", UNICORN_MODEL, "passive_wildlife", true)
	elif character_id in WOLF_IDS:
		_create_creature_actor(state, "wolf", WOLF_MODEL, "predator", false)


func _create_nessa_actor(state: CharacterState) -> void:
	var npc := character_registry.get_npc_definition(NESSA_ID)
	if npc.is_empty():
		return
	npc["id"] = NESSA_ID
	var actor := CHARACTER_ACTOR_FACTORY.create_settlement_actor(
		npc, _world_position_for_hex(state.axial), state
	)
	if actor == null:
		return
	actor.name = "NPC_" + NESSA_ID
	actor.set_meta("campaign2_npc_id", NESSA_ID)
	actor.set_meta("campaign2_streamed_npc", true)
	actor.set_meta("dialogue_id", "elder_nessa_wren")
	actor.set_meta("side", "neutral")
	actor.set_meta("faction_id", String(npc.get("faction_id", "")))
	actor.set_meta("title", String(npc.get("title", "Warden of the Emberwood Grove")))
	actor.set_meta("class_levels", npc.get("class_levels", []))
	actor.set_meta("skill_picks", npc.get("skill_picks", []))
	actor.set_meta("quest_hooks", npc.get("quest_hooks", []))
	actor.add_to_group("campaign2_npc")
	_add_character_interaction_area(actor, NESSA_ID, 1.8)
	add_child(actor)
	actors_by_id[NESSA_ID] = actor


func _create_creature_actor(state: CharacterState, kind: String, model_path: String, behaviour: String, horn: bool) -> void:
	var actor := CREATURE_ACTOR_SCRIPT.new() as CreatureActor
	actor.name = state.id
	actor.creature_kind = kind
	actor.behaviour = behaviour
	actor.model_path = model_path
	actor.model_scale = 1.0 if kind == "wolf" else 1.05
	actor.unicorn_horn_enabled = horn
	actor.axial_hex = state.axial
	actor.simulation_state = state
	actor.position = _world_position_for_hex(state.axial)
	actor.set_meta("character_id", state.id)
	actor.set_meta("campaign2_actor_id", state.id)
	if kind == "unicorn":
		actor.set_meta("campaign2_npc_id", UNICORN_ID)
		actor.set_meta("dialogue_id", "wild_unicorn")
		actor.add_to_group("campaign2_npc")
	else:
		actor.set_meta("campaign2_combat_actor_id", state.id)
	actor.add_to_group("creature_actors")
	add_child(actor)
	actors_by_id[state.id] = actor


func _add_character_interaction_area(actor: Node3D, character_id: String, height: float) -> void:
	var area := Area3D.new()
	area.name = "CampaignCharacterInteractionArea"
	area.collision_layer = 1
	area.collision_mask = 1
	area.input_ray_pickable = true
	area.set_meta("campaign2_character_actor_id", character_id)
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = height
	collision.shape = shape
	collision.position.y = height * 0.5
	area.add_child(collision)
	actor.add_child(area)


func _find_open_spawn_hex(origin: Vector2i, reserved: Array[Vector2i]) -> Vector2i:
	var frontier: Array[Vector2i] = [origin]
	var visited: Dictionary = {origin: true}
	for _radius in range(5):
		var next_frontier: Array[Vector2i] = []
		for candidate in frontier:
			if (
				simulation.map_data.has_cell(candidate)
				and simulation.map_data.is_walkable(candidate)
				and not simulation.occupied_hexes.has(candidate)
				and not reserved.has(candidate)
			):
				return candidate
			for neighbour in HexGrid.neighbors(candidate):
				if visited.has(neighbour):
					continue
				visited[neighbour] = true
				next_frontier.append(neighbour)
		frontier = next_frontier
	return _invalid_hex()


func _is_hex_chunk_loaded(hex: Vector2i) -> bool:
	var chunk := terrain_data.chunk_for_hex(hex, CHUNK_SIZE)
	return world_stream.chunk_nodes.has("%d,%d" % [chunk.x, chunk.y])


func _world_position_for_hex(hex: Vector2i) -> Vector3:
	return HexGrid.axial_to_world(hex, HEX_RADIUS, terrain_data.elevation_for_hex(hex))


func _chunk_intersects_disk(chunk_min: Vector2i, chunk_size: int, centre: Vector2i, radius: float) -> bool:
	return (
		chunk_min.x <= centre.x + radius
		and chunk_min.x + chunk_size > centre.x - radius
		and chunk_min.y <= centre.y + radius
		and chunk_min.y + chunk_size > centre.y - radius
	)


func _contains(hex: Vector2i, chunk_min: Vector2i, chunk_size: int) -> bool:
	return hex.x >= chunk_min.x and hex.x < chunk_min.x + chunk_size and hex.y >= chunk_min.y and hex.y < chunk_min.y + chunk_size


func _invalid_hex() -> Vector2i:
	return Vector2i(2147483647, 2147483647)
