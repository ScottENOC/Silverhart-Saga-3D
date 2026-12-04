class_name CampaignWildernessEncounterRuntime
extends Node
## Campaign-owned proximity encounters in the continuous world.
## Quest timing/outcomes live in content modules; this runtime owns spatial
## triggers and actor presentation only.

const ENCOUNTER_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_wilderness_encounter_registry.gd")
const CHARACTER_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const CHARACTER_STATE_FACTORY = preload("res://scripts/simulation/campaign_character_factory.gd")
const CHARACTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const CREATURE_ACTOR_SCRIPT = preload("res://scripts/presentation/creature_actor.gd")
const LOCAL_DIALOGUE_SERVICE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const MISSING_CHILD_CONTENT = preload("res://scripts/simulation/missing_child_quest_content.gd")
const HEX_RADIUS := HexGrid.DEFAULT_RADIUS_M
const INVALID_HEX := Vector2i(2147483647, 2147483647)
const TAM_ID := "tam_wells"
const CORPSE_ID := "tam_wells_corpse"

var simulation: WorldSimulation
var world_root: Node3D
var encounter_registry: Campaign2WildernessEncounterRegistry
var character_registry: Campaign2CharacterDefinitionRegistry
var encounter_container: Node3D
var starting_loadouts: Dictionary = {}
var _spawned_actors: Dictionary = {}


func configure(world_simulation: WorldSimulation, presentation_root: Node3D) -> Dictionary:
	if world_simulation == null or world_simulation.campaign_journal == null or presentation_root == null:
		return {"ok": false, "reason": "missing_world_or_campaign"}
	if simulation != null:
		return {"ok": true, "already_configured": true}
	simulation = world_simulation
	world_root = presentation_root
	encounter_registry = ENCOUNTER_REGISTRY_SCRIPT.new() as Campaign2WildernessEncounterRegistry
	character_registry = CHARACTER_REGISTRY_SCRIPT.new() as Campaign2CharacterDefinitionRegistry
	if not encounter_registry.validation_errors.is_empty():
		return {"ok": false, "reason": "invalid_wilderness_encounter_registry", "errors": encounter_registry.validation_errors}
	if not character_registry.validation_errors.is_empty():
		push_warning("Campaign character registry reported unrelated validation issues while configuring the Tam encounter: %s" % character_registry.validation_errors)
	if character_registry.get_npc_definition(TAM_ID).is_empty():
		return {"ok": false, "reason": "tam_character_profile_missing"}
	starting_loadouts = CHARACTER_STATE_FACTORY.load_starting_loadouts()
	encounter_container = Node3D.new()
	encounter_container.name = "CampaignWildernessEncounters"
	world_root.add_child(encounter_container)
	if not simulation.character_moved.is_connected(_on_character_moved):
		simulation.character_moved.connect(_on_character_moved)
	if not simulation.action_committed.is_connected(_on_action_committed):
		simulation.action_committed.connect(_on_action_committed)
	_restore_pending_encounter()
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		_on_character_moved(player.id, player.axial, player.axial)
	return {"ok": true}


func _exit_tree() -> void:
	if simulation != null:
		if simulation.character_moved.is_connected(_on_character_moved):
			simulation.character_moved.disconnect(_on_character_moved)
		if simulation.action_committed.is_connected(_on_action_committed):
			simulation.action_committed.disconnect(_on_action_committed)
	if encounter_container != null and is_instance_valid(encounter_container):
		encounter_container.queue_free()


func _on_character_moved(character_id: String, _from_hex: Vector2i, to_hex: Vector2i) -> void:
	if simulation == null or character_id != simulation.player_character_id:
		return
	_restore_pending_encounter()
	var encounter := _get_tam_encounter()
	if encounter.is_empty():
		return
	var center := _read_hex(encounter.get("position", {}))
	var radius := int(encounter.get("radius", 2))
	var near_encounter_site := _hex_distance(to_hex, center) <= radius
	var result := LOCAL_DIALOGUE_SERVICE.encounter_for_approach(
		simulation,
		near_encounter_site,
		_party_knows_nature()
	)
	match String(result.get("action", "none")):
		"spawn_tam_wolf_encounter":
			if _spawn_alive_encounter(encounter):
				var recorded := LOCAL_DIALOGUE_SERVICE.record_missing_child_encounter_spawned(
					simulation,
					"wolves",
					String(result.get("location_id", ""))
				)
				if bool(recorded.get("ok", false)):
					_show_message(String(result.get("message", "")), center)
				else:
					push_warning("Could not persist Tam's wilderness encounter spawn: %s" % recorded)
		"place_tam_corpse_marker":
			var message := String(result.get("message", ""))
			if _spawn_corpse_marker(encounter, message):
				var spawned := LOCAL_DIALOGUE_SERVICE.record_missing_child_encounter_spawned(
					simulation,
					"corpse",
					String(result.get("location_id", ""))
				)
				if bool(spawned.get("ok", false)):
					var resolved := LOCAL_DIALOGUE_SERVICE.record_missing_child_encounter(simulation, "corpse", true)
					if bool(resolved.get("ok", false)):
						_show_message(message, center)
					else:
						push_warning("Could not record Tam's discovered remains: %s" % resolved)
				else:
					push_warning("Could not persist Tam's corpse marker: %s" % spawned)


func _on_action_committed(event: SimulationEvent) -> void:
	if event == null or event.event_type != "tam_wells_rescued":
		return
	_remove_tam_actor()
	var tam := simulation.get_character(TAM_ID) if simulation != null else null
	if tam != null and not tam.tags.has("quest_rescued:missing_child"):
		tam.tags.append("quest_rescued:missing_child")
		tam.combat_dormant = true


func _restore_pending_encounter() -> void:
	if simulation == null or simulation.campaign_journal == null:
		return
	var quest := simulation.campaign_journal.quest_state(MISSING_CHILD_CONTENT.QUEST_ID)
	if String(quest.get("status", "")) != "active":
		return
	var decisions: Dictionary = quest.get("decisions", {})
	var spawned_state := String(decisions.get("encounter_spawned", ""))
	var resolved_state := String(decisions.get("encounter_state", ""))
	var encounter := _get_tam_encounter()
	if encounter.is_empty():
		return
	if spawned_state == "wolves":
		if resolved_state == "wolves":
			_remove_tam_actor()
		elif resolved_state.is_empty():
			_spawn_alive_encounter(encounter)
	elif spawned_state == "corpse":
		var marker_message := MISSING_CHILD_CONTENT.corpse_encounter_text(_party_knows_nature())
		if _spawn_corpse_marker(encounter, marker_message) and resolved_state.is_empty():
			LOCAL_DIALOGUE_SERVICE.record_missing_child_encounter(simulation, "corpse", true)


func _get_tam_encounter() -> Dictionary:
	if encounter_registry == null:
		return {}
	return encounter_registry.get_encounter(MISSING_CHILD_CONTENT.ENCOUNTER_LOCATION_ID)


func _spawn_alive_encounter(encounter: Dictionary) -> bool:
	if not _ensure_tam_actor(encounter):
		return false
	var enemy_spawns: Array = encounter.get("enemy_spawns", [])
	for spawn_variant in enemy_spawns:
		if not spawn_variant is Dictionary:
			continue
		var spawn: Dictionary = spawn_variant
		var enemy_id := String(spawn.get("id", ""))
		if not MISSING_CHILD_CONTENT.ENEMY_IDS.has(enemy_id):
			push_warning("Tam encounter registry contains an unexpected enemy ID: %s" % enemy_id)
			return false
		if not _ensure_wolf_actor(spawn):
			return false
	return enemy_spawns.size() == MISSING_CHILD_CONTENT.ENEMY_IDS.size()


func _ensure_tam_actor(encounter: Dictionary) -> bool:
	if simulation == null or encounter_container == null:
		return false
	var existing_actor := _spawned_actors.get(TAM_ID) as Node3D
	if existing_actor != null and is_instance_valid(existing_actor):
		return true
	var state := simulation.get_character(TAM_ID)
	if state == null:
		var profile := character_registry.get_npc_definition(TAM_ID)
		if profile.is_empty():
			push_warning("Tam Wells has no registered NPC profile.")
			return false
		var center := _read_hex(encounter.get("position", {}))
		var offset := _read_hex(encounter.get("tam_offset", {}))
		var spawn_hex := _resolve_open_hex(center + offset, TAM_ID)
		if spawn_hex == INVALID_HEX:
			return false
		state = CHARACTER_STATE_FACTORY.create_npc_state(
			TAM_ID,
			String(profile.get("name", "Tam Wells")),
			spawn_hex,
			profile,
			starting_loadouts
		)
		if state == null:
			return false
		state.side = "neutral"
		state.combat_dormant = true
		if not state.tags.has("quest_encounter:missing_child"):
			state.tags.append("quest_encounter:missing_child")
		simulation.register_character(state)
		state = simulation.get_character(TAM_ID)
		if state == null:
			push_warning("Could not register Tam Wells for the missing-child encounter.")
			return false
	if state == null or not state.alive or state.tags.has("quest_rescued:missing_child"):
		return false
	var character_profile := character_registry.get_npc_definition(TAM_ID)
	var actor := CHARACTER_ACTOR_FACTORY.create_settlement_actor(
		character_profile,
		HexGrid.axial_to_world(state.axial, HEX_RADIUS),
		state
	)
	if actor == null:
		return false
	actor.name = "NPC_" + TAM_ID
	actor.add_to_group("campaign2_npc")
	actor.set_meta("campaign2_npc_id", TAM_ID)
	actor.set_meta("dialogue_id", "tam_wells")
	actor.set_meta("campaign_wilderness_encounter_id", MISSING_CHILD_CONTENT.ENCOUNTER_LOCATION_ID)
	encounter_container.add_child(actor)
	_spawned_actors[TAM_ID] = actor
	return true


func _ensure_wolf_actor(spawn: Dictionary) -> bool:
	if simulation == null or encounter_container == null:
		return false
	var enemy_id := String(spawn.get("id", "")).strip_edges()
	var existing_state := simulation.get_character(enemy_id)
	if existing_state != null and not existing_state.alive:
		return true
	var existing_actor := _spawned_actors.get(enemy_id) as Node3D
	if existing_actor != null and is_instance_valid(existing_actor):
		return true
	var center := _read_hex(_get_tam_encounter().get("position", {}))
	var offset := _read_hex(spawn.get("offset", {}))
	var spawn_hex := existing_state.axial if existing_state != null else _resolve_open_hex(center + offset, enemy_id)
	if spawn_hex == INVALID_HEX:
		return false
	var actor := CREATURE_ACTOR_SCRIPT.new() as CreatureActor
	actor.name = enemy_id
	actor.creature_kind = String(spawn.get("kind", "wolf"))
	actor.behaviour = String(spawn.get("behaviour", "predator"))
	actor.model_path = "res://art/creatures/quaternius/Wolf.gltf"
	actor.model_scale = 1.0
	actor.axial_hex = spawn_hex
	actor.position = HexGrid.axial_to_world(spawn_hex, HEX_RADIUS)
	var state := existing_state
	if state == null:
		state = actor.create_simulation_state(enemy_id, "Wolf", spawn_hex)
		if state == null:
			actor.free()
			return false
		state.side = "enemy"
		state.combat_dormant = false
		state.tags.erase("ambient_animal")
		state.tags.append("quest_encounter:missing_child")
		var registration := simulation.register_animal(state)
		if not bool(registration.get("ok", false)):
			push_warning("Could not register a missing-child wolf: %s" % registration)
			actor.free()
			return false
	else:
		state.side = "enemy"
		state.combat_dormant = false
		state.tags.erase("ambient_animal")
		if not state.tags.has("quest_encounter:missing_child"):
			state.tags.append("quest_encounter:missing_child")
	actor.simulation_state = state
	actor.add_to_group("creature_actors")
	actor.add_to_group("campaign2_combatant")
	actor.set_meta("campaign2_combatant_id", enemy_id)
	actor.set_meta("campaign2_combatant", true)
	actor.set_meta("monster_type", "wolf")
	actor.set_meta("combatant_behaviour", "predator")
	actor.set_meta("campaign_wilderness_encounter_id", MISSING_CHILD_CONTENT.ENCOUNTER_LOCATION_ID)
	encounter_container.add_child(actor)
	_spawned_actors[enemy_id] = actor
	return true


func _spawn_corpse_marker(encounter: Dictionary, message: String) -> bool:
	if encounter_container == null:
		return false
	var existing := _spawned_actors.get(CORPSE_ID) as Node3D
	if existing != null and is_instance_valid(existing):
		return true
	var center := _read_hex(encounter.get("position", {}))
	var corpse_marker_definition: Dictionary = encounter.get("corpse_marker", {})
	var offset := _read_hex(corpse_marker_definition.get("offset", {}))
	var spawn_hex := _resolve_open_hex(center + offset, CORPSE_ID)
	if spawn_hex == INVALID_HEX:
		return false
	var marker := Node3D.new()
	marker.name = CORPSE_ID
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.22
	capsule.height = 0.72
	body.mesh = capsule
	body.rotation.z = deg_to_rad(90.0)
	body.position.y = 0.24
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.19, 0.16, 0.14)
	material.roughness = 1.0
	body.material_override = material
	marker.add_child(body)
	var label := Label3D.new()
	label.text = message if not message.is_empty() else "Tam Wells's remains"
	label.font_size = 22
	label.outline_size = 5
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 1.0
	marker.add_child(label)
	marker.position = HexGrid.axial_to_world(spawn_hex, HEX_RADIUS)
	marker.add_to_group("campaign2_world_object")
	marker.set_meta("campaign2_world_object_id", CORPSE_ID)
	marker.set_meta("world_object_id", CORPSE_ID)
	marker.set_meta("dialogue_id", CORPSE_ID)
	marker.set_meta("display_name", "Tam's remains")
	marker.set_meta("description", message)
	marker.set_meta("campaign_wilderness_encounter_id", MISSING_CHILD_CONTENT.ENCOUNTER_LOCATION_ID)
	encounter_container.add_child(marker)
	_spawned_actors[CORPSE_ID] = marker
	return true


func _remove_tam_actor() -> void:
	var actor := _spawned_actors.get(TAM_ID) as Node3D
	if actor != null and is_instance_valid(actor):
		actor.queue_free()
	_spawned_actors.erase(TAM_ID)


func _resolve_open_hex(origin: Vector2i, stable_id: String) -> Vector2i:
	if simulation == null:
		return origin
	if not simulation.occupied_hexes.has(origin) or String(simulation.occupied_hexes.get(origin, "")) == stable_id:
		return origin
	for radius in range(1, 4):
		var candidates: Array[Vector2i] = [origin]
		var frontier: Array[Vector2i] = [origin]
		for _step in range(radius):
			var next_frontier: Array[Vector2i] = []
			for hex in frontier:
				for neighbour in HexGrid.neighbors(hex):
					if not candidates.has(neighbour):
						candidates.append(neighbour)
						next_frontier.append(neighbour)
			frontier = next_frontier
		for candidate in candidates:
			if not simulation.occupied_hexes.has(candidate):
				return candidate
	return INVALID_HEX


func _party_knows_nature() -> bool:
	if simulation == null:
		return false
	var character_ids: Array = simulation.get_party_member_ids()
	if not character_ids.has(simulation.player_character_id):
		character_ids.append(simulation.player_character_id)
	for character_id in character_ids:
		var character := simulation.get_character(String(character_id))
		if character == null:
			continue
		if int(character.skills.get("druid_knowledge_nature", 0)) > 0 or int(character.skills.get("elf_knowledge_nature", 0)) > 0:
			return true
	return false


func _hex_distance(a: Vector2i, b: Vector2i) -> int:
	var dq := a.x - b.x
	var dr := a.y - b.y
	return int((abs(dq) + abs(dr) + abs(dq + dr)) / 2)


func _read_hex(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Dictionary:
		return Vector2i(int(value.get("q", 0)), int(value.get("r", 0)))
	return Vector2i.ZERO


func _show_message(message: String, at_hex: Vector2i) -> void:
	if message.is_empty() or encounter_container == null:
		return
	var label := Label3D.new()
	label.text = message
	label.font_size = 28
	label.outline_size = 7
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = HexGrid.axial_to_world(at_hex, HEX_RADIUS) + Vector3(0.0, 2.0, 0.0)
	encounter_container.add_child(label)
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = 4.5
	encounter_container.add_child(timer)
	timer.timeout.connect(label.queue_free)
	timer.timeout.connect(timer.queue_free)
	timer.start()
