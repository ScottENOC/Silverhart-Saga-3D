class_name Campaign2MultiStoryLocationRuntime
extends Node3D

const LOCAL_QUEST_DIALOGUE_SERVICE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
## Renders and controls one source-authored multi-story Campaign 2 location.
## The host places this node at the location's world anchor; floor geometry is
## built relative to that anchor while simulation cells retain global axial IDs.

const FLOOR_MAP_BUILDER = preload("res://scripts/world/campaign2_multistory_floor_map_builder.gd")
const PHYSICAL_OBJECT_PRESENTER = preload("res://scripts/world/campaign2_physical_object_presenter.gd")
const TUNNEL_NETWORK = preload("res://scripts/world/campaign2_tunnel_network.gd")
const CANOPY_PRESENTATION = preload("res://scripts/world/world_canopy_settlement_presentation.gd")
const CHARACTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const CHARACTER_STATE_FACTORY = preload("res://scripts/simulation/campaign_character_factory.gd")
const MONSTER_STATE_FACTORY = preload("res://scripts/simulation/campaign_monster_character_factory.gd")
const MONSTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_monster_actor_factory.gd")
const CAMPAIGN_NPC_PLACEMENT_REGISTRY = preload("res://scripts/world/campaign2_campaign_npc_placement_registry.gd")
const CHARACTER_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const HEX_RADIUS: float = HexGrid.DEFAULT_RADIUS_M
const FLOOR_HEIGHT: float = 3.2

signal floor_changed(location_id: String, previous_floor: int, current_floor: int, stair_position: Vector2i)

var definition: Dictionary = {}
var character_registry: Campaign2CharacterDefinitionRegistry
var campaign_npc_placement_registry: Campaign2CampaignNpcPlacementRegistry
var simulation: WorldSimulation
var _settlement_starting_loadouts: Dictionary = {}
var _presentation_options: Dictionary = {}
var location_state: Campaign2MultiStoryLocationState
var floor_groups: Dictionary = {}
var floor_hexes: Dictionary = {}
var floor_maps: Dictionary = {}
var character_actor_nodes: Dictionary = {}
var _active_floor_cells: Array[Vector2i] = []
var _previous_map_cells: Dictionary = {}
var _previous_active_floor: int = 0
var _has_active_floor_override: bool = false
var _configured_location := false
var _configured_campaign := false

func configure_location(location_definition: Dictionary) -> void:
	definition = location_definition.duplicate(true)
	_configured_location = not definition.is_empty()

func configure_campaign(campaign_simulation: WorldSimulation, presentation_options: Dictionary, save_data: Dictionary) -> void:
	if campaign_simulation == null:
		push_error("Multi-story location runtime requires the shared campaign simulation.")
		return
	simulation = campaign_simulation
	_presentation_options = presentation_options.duplicate(true)
	var saved_locations: Variant = save_data.get("multistory_locations", {})
	if saved_locations is Dictionary and not saved_locations.is_empty():
		simulation.restore_multistory_location_states(saved_locations)
	location_state = simulation.register_multistory_location_state(definition)
	_configured_campaign = location_state != null

	_register_persistent_world_objects()


func _register_persistent_world_objects() -> void:
	if simulation == null:
		return
	var location_id := String(definition.get("id", "")).strip_edges()
	if location_id.is_empty():
		return
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object_data: Dictionary = object_variant
			var object_id := String(object_data.get("id", "")).strip_edges()
			var object_type := String(object_data.get("type", "")).strip_edges()
			var source_items: Variant = object_data.get("items", [])
			var durability := maxi(0, int(object_data.get("durability", 0)))
			if object_type != "storage_chest" and durability == 0:
				continue
			var container_items: Array[Dictionary] = []
			if source_items is Array:
				for item_index in range(source_items.size()):
					var item_id := String(source_items[item_index]).strip_edges()
					if item_id.is_empty():
						continue
					var instance_id := "world_object_%s_%s_%d" % [location_id, object_id, item_index]
					var item := ItemCatalog.create_instance(item_id, instance_id)
					if item.is_empty():
						push_warning("World object %s references unknown item %s." % [object_id, item_id])
						continue
					container_items.append(item)
			var initial_state := {
				"container_items": container_items,
				"max_health": durability
			}
			if not simulation.world_objects.register_object(location_id, object_id, object_type, initial_state):
				push_warning("Could not register persistent world object %s/%s." % [location_id, object_id])

func _ready() -> void:
	if not _configured_location or not _configured_campaign:
		push_error("Multi-story location runtime must be configured before entering the scene tree.")
		return
	character_registry = CHARACTER_REGISTRY_SCRIPT.new() as Campaign2CharacterDefinitionRegistry
	campaign_npc_placement_registry = CAMPAIGN_NPC_PLACEMENT_REGISTRY.new() as Campaign2CampaignNpcPlacementRegistry
	_settlement_starting_loadouts = CHARACTER_STATE_FACTORY.load_starting_loadouts()
	_register_discovered_secret_doors()
	_build_floor_presentations()
	location_state.floor_changed.connect(_on_state_floor_changed)
	simulation.multistory_transition_unlocked.connect(_on_transition_unlocked)
	if not simulation.building_registry.door_state_changed.is_connected(_on_registered_door_state_changed):
		simulation.building_registry.door_state_changed.connect(_on_registered_door_state_changed)
	_activate_floor(location_state.current_floor)

func _exit_tree() -> void:
	_restore_active_map_cells()
	if simulation != null and simulation.multistory_transition_unlocked.is_connected(_on_transition_unlocked):
		simulation.multistory_transition_unlocked.disconnect(_on_transition_unlocked)
	if simulation != null and simulation.building_registry.door_state_changed.is_connected(_on_registered_door_state_changed):
		simulation.building_registry.door_state_changed.disconnect(_on_registered_door_state_changed)
	if location_state != null and location_state.floor_changed.is_connected(_on_state_floor_changed):
		location_state.floor_changed.disconnect(_on_state_floor_changed)

func _register_discovered_secret_doors() -> void:
	if simulation == null or location_state == null:
		return
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object: Dictionary = object_variant
			var secret_id := String(object.get("id", ""))
			if String(object.get("type", "")) != "secret_door" or not location_state.is_secret_discovered(secret_id):
				continue
			if not _register_secret_door_object(object):
				push_warning("Discovered secret door %s is waiting for its BuildingRegistry entry." % secret_id)


func _register_secret_door_object(secret_object: Dictionary) -> bool:
	var building_id := String(secret_object.get("building_id", "")).strip_edges()
	if building_id.is_empty():
		return true
	if simulation == null or not simulation.building_registry.definitions.has(building_id):
		return false
	var position: Dictionary = secret_object.get("position", {})
	var secret_hex := Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
	var secret_id := String(secret_object.get("id", "")).strip_edges()
	var existing := simulation.building_registry.get_door(secret_id)
	if existing != null:
		return existing.building_id == building_id and existing.hex == secret_hex
	return simulation.building_registry.register_door(
		secret_id, building_id, secret_hex, false, false, int(secret_object.get("durability", 20))
	)


func get_current_floor() -> int:
	return location_state.current_floor if location_state != null else 0

func get_floor_tile_count(floor_number: int) -> int:
	var cells: Array = floor_hexes.get(floor_number, [])
	return cells.size()

func is_floor_visible(floor_number: int) -> bool:
	var group := floor_groups.get(floor_number) as Node3D
	return group != null and group.visible

func has_floor_actor(floor_number: int, character_id: String) -> bool:
	var group := floor_groups.get(floor_number) as Node3D
	if group == null:
		return false
	for child in group.get_children():
		if child is Node3D and str(child.get_meta("campaign2_npc_id", "")) == character_id:
			return true
	return false

## Register an externally-owned player/companion actor so vertical floor changes
## update its world height while its axial position remains on the shared stair.
func register_character_actor(character_id: String, actor: Node3D) -> bool:
	if character_id.strip_edges().is_empty() or actor == null or not is_instance_valid(actor):
		return false
	character_actor_nodes[character_id] = actor
	_set_actor_location(character_id, actor, get_current_floor())
	return true

func unregister_character_actor(character_id: String) -> void:
	character_actor_nodes.erase(character_id)

func _set_actor_location(character_id: String, actor: Node3D, floor_number: int) -> void:
	if actor == null or not is_instance_valid(actor) or simulation == null:
		return
	var character := simulation.get_character(character_id)
	if character == null:
		return
	var anchor_data: Dictionary = definition.get("anchor", {})
	var anchor := Vector2i(int(anchor_data.get("q", 0)), int(anchor_data.get("r", 0)))
	var local_position := HexGrid.axial_to_world(character.axial - anchor, HEX_RADIUS, float(floor_number) * FLOOR_HEIGHT + 0.1)
	actor.global_position = to_global(local_position)

func _sync_registered_character_actor_floors(floor_number: int) -> void:
	for character_id_variant in character_actor_nodes.keys():
		var character_id := String(character_id_variant)
		var actor := character_actor_nodes[character_id] as Node3D
		if actor == null or not is_instance_valid(actor):
			character_actor_nodes.erase(character_id)
			continue
		_set_actor_location(character_id, actor, floor_number)

## Interact with a source-authored floor object by stable ID. The actor must
## be beside the object on the active floor; gameplay is delegated to the
## campaign quest service, never implemented in the presenter.
func interact_with_tile_object(character_id: String, object_id: String) -> Dictionary:
	if simulation == null or location_state == null:
		return {"ok": false, "reason": "runtime_not_ready"}
	var character := simulation.get_character(character_id)
	if character == null:
		return {"ok": false, "reason": "unknown_character"}
	var target: Dictionary = {}
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != location_state.current_floor:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if object_variant is Dictionary and String(object_variant.get("id", "")) == object_id:
				target = object_variant
				break
		if not target.is_empty():
			break
	if target.is_empty():
		return {"ok": false, "reason": "object_not_on_active_floor"}
	var position: Dictionary = target.get("position", {})
	var object_hex := Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
	if HexGrid.distance(character.axial, object_hex) > 1:
		return {"ok": false, "reason": "object_not_nearby"}
	if String(target.get("type", "")) == "rune_forge":
		return LOCAL_QUEST_DIALOGUE_SERVICE.dialogue_for_world_object(simulation, object_id)
	if String(target.get("type", "")) == "storage_chest":
		return _container_dialogue(character_id, object_id, target)
	var read_id := String(target.get("read_id", "")).strip_edges()
	match read_id:
		"wizard_corruption_ledger":
			return LOCAL_QUEST_DIALOGUE_SERVICE.read_wizard_corruption_ledger(simulation)
		"sunken_deep_warning":
			return LOCAL_QUEST_DIALOGUE_SERVICE.read_sunken_deep_warning(simulation)
		"baron_tariffs":
			return LOCAL_QUEST_DIALOGUE_SERVICE.read_spy_evidence(simulation, "spy_on_baron")
		"guild_ledgers":
			return LOCAL_QUEST_DIALOGUE_SERVICE.read_spy_evidence(simulation, "spy_on_guild")
		_:
			return {"ok": false, "reason": "unsupported_read_id", "read_id": read_id}


func _container_dialogue(character_id: String, object_id: String, target: Dictionary) -> Dictionary:
	var location_id := String(definition.get("id", ""))
	var object_state := simulation.world_objects.get_object(location_id, object_id)
	if object_state.is_empty():
		return {"ok": false, "reason": "container_state_missing", "object_id": object_id}
	if bool(object_state.get("destroyed", false)):
		return {"ok": false, "reason": "container_destroyed", "object_id": object_id}
	if not simulation.world_objects.set_container_opened(location_id, object_id, true):
		return {"ok": false, "reason": "container_open_failed", "object_id": object_id}
	var items: Array = object_state.get("container_items", [])
	var choices: Array = []
	for item_variant in items:
		if not item_variant is Dictionary:
			continue
		var item: Dictionary = item_variant
		var instance_id := String(item.get("instance_id", ""))
		if instance_id.is_empty():
			continue
		var item_name := String(item.get("name", item.get("id", "Item")))
		choices.append({
			"id": "container_take:%s:%s" % [object_id, instance_id],
			"label": "Take %s" % item_name,
			"text": "",
			"container_object_id": object_id,
			"container_item_instance_id": instance_id
		})
	choices.append({"id": "conversation_end", "label": "Close", "text": "", "ends_conversation": true})
	var chest_name := String(target.get("name", "Storage chest"))
	var body := "The chest is empty." if items.is_empty() else "Inside the %s you find:" % chest_name.to_lower()
	return {"ok": true, "speaker": chest_name, "text": body, "choices": choices, "container_opened": true}


func take_container_item(character_id: String, object_id: String, instance_id: String) -> Dictionary:
	if simulation == null or location_state == null:
		return {"ok": false, "reason": "runtime_not_ready"}
	var character := simulation.get_character(character_id)
	if character == null:
		return {"ok": false, "reason": "unknown_character"}
	var location_id := String(definition.get("id", ""))
	var state := simulation.world_objects.get_object(location_id, object_id)
	if state.is_empty() or bool(state.get("destroyed", false)):
		return {"ok": false, "reason": "container_unavailable"}
	var target_hex := Vector2i.ZERO
	var found := false
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != location_state.current_floor:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if object_variant is Dictionary and String(object_variant.get("id", "")) == object_id and String(object_variant.get("type", "")) == "storage_chest":
				var position: Dictionary = object_variant.get("position", {})
				target_hex = Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
				found = true
				break
		if found:
			break
	if not found or HexGrid.distance(character.axial, target_hex) > 1:
		return {"ok": false, "reason": "container_not_nearby"}
	var transfer := simulation.world_objects.take_container_item(location_id, object_id, instance_id, character)
	if not bool(transfer.get("ok", false)):
		return transfer
	return {
		"ok": true,
		"item": transfer.get("item", {}),
		"remaining": int(transfer.get("remaining", 0)),
		"dialogue": _container_dialogue(character_id, object_id, {"name": "Storage chest"})
	}


func has_floor_object(floor_number: int, object_id: String) -> bool:
	var group := floor_groups.get(floor_number) as Node3D
	if group == null:
		return false
	for child in group.get_children():
		if child.name == object_id:
			return true
	return false

## Interact with the nearest stair on the active floor. The character may stand
## on the stair or one hex away; movement to the stair uses normal occupancy rules.
func interact_with_stair(character_id: String) -> Dictionary:
	if simulation == null or location_state == null:
		return {"ok": false, "reason": "runtime_not_ready"}
	var character := simulation.get_character(character_id)
	if character == null:
		return {"ok": false, "reason": "unknown_character"}
	var candidate: Dictionary = {}
	var nearest_distance := 2147483647
	for transition in location_state._transitions:
		if int(transition.get("from_floor", 999999)) != location_state.current_floor:
			continue
		var position: Dictionary = transition.get("position", {})
		var stair := Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
		var distance := HexGrid.distance(character.axial, stair)
		if distance <= 1 and distance < nearest_distance:
			candidate = transition
			nearest_distance = distance
	if candidate.is_empty():
		return {"ok": false, "reason": "no_stair_nearby"}
	var stair_data: Dictionary = candidate.get("position", {})
	var stair_hex := Vector2i(int(stair_data.get("q", 0)), int(stair_data.get("r", 0)))
	if character.axial != stair_hex and not simulation.relocate_character(character_id, stair_hex):
		return {"ok": false, "reason": "stair_occupied_or_unwalkable"}
	return try_transition_at_stair(int(candidate.get("to_floor", 999999)), stair_hex, character_id)

## Reveal a source-authored concealed door after the caller has completed its search/check.
## The character must be beside the door; discovery is stored in the location state.
func reveal_secret_door(character_id: String, secret_id: String) -> Dictionary:
	if simulation == null or location_state == null:
		return {"ok": false, "reason": "runtime_not_ready"}
	var character := simulation.get_character(character_id)
	if character == null:
		return {"ok": false, "reason": "unknown_character"}
	var secret_object: Dictionary = {}
	var secret_floor := 999999
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary:
			continue
		var floor_definition: Dictionary = floor_variant
		for object_variant in floor_definition.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object_data: Dictionary = object_variant
			if String(object_data.get("id", "")) == secret_id and String(object_data.get("type", "")) in ["secret_door", "secret_passage"]:
				secret_object = object_data
				secret_floor = int(floor_definition.get("floor", 999999))
				break
		if not secret_object.is_empty():
			break
	if secret_object.is_empty() or secret_floor != location_state.current_floor:
		return {"ok": false, "reason": "secret_not_on_active_floor"}
	var position_data: Dictionary = secret_object.get("position", {})
	var secret_hex := Vector2i(int(position_data.get("q", 0)), int(position_data.get("r", 0)))
	if HexGrid.distance(character.axial, secret_hex) > 1:
		return {"ok": false, "reason": "secret_door_not_nearby"}
	var discovery: Dictionary = location_state.discover_secret(secret_id)
	if not bool(discovery.get("ok", false)):
		return discovery
	if not _register_secret_door_object(secret_object):
		return {"ok": false, "reason": "secret_door_registration_failed", "secret_id": secret_id}
	if not bool(discovery.get("already_discovered", false)):
		_rebuild_floor_presentation(secret_floor)
		_activate_floor(location_state.current_floor)
		var secret_building_id := String(secret_object.get("building_id", "")).strip_edges()
		if not secret_building_id.is_empty():
			simulation.sync_door_map_state(secret_id)
	return {"ok": true, "already_discovered": bool(discovery.get("already_discovered", false)), "secret_id": secret_id}


## Return the two other fast-travel destinations when the character is standing
## on this location's authored -9 tunnel junction.
func get_tunnel_junction_node(character_id: String) -> String:
	return _tunnel_node_for_character(character_id)

func get_tunnel_junction_destinations(character_id: String) -> Array[Dictionary]:
	return TUNNEL_NETWORK.destinations_from(_tunnel_node_for_character(character_id))

## A discovered surface passage enters its matching tunnel node.

## Return an undiscovered surface passage adjacent to the character. Searching
## is deliberate: merely walking past the concealed wall reveals nothing.
func get_nearby_undiscovered_secret_passage_id(character_id: String) -> String:
	if simulation == null or location_state == null or location_state.current_floor != 0:
		return ""
	var character := simulation.get_character(character_id)
	if character == null:
		return ""
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != 0:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object_data: Dictionary = object_variant
			var secret_id := String(object_data.get("id", ""))
			if String(object_data.get("type", "")) != "secret_passage" or location_state.is_secret_discovered(secret_id):
				continue
			var position: Dictionary = object_data.get("position", {})
			var secret_hex := Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
			if HexGrid.distance(character.axial, secret_hex) <= 1:
				return secret_id
	return ""

## Resolve the source-style 35% spot check. The caller supplies the roll so
## campaign UI can use its normal RNG and tests can exercise both outcomes.
func search_secret_passage(character_id: String, secret_id: String, discovery_roll: float) -> Dictionary:
	if discovery_roll < 0.0 or discovery_roll >= 1.0:
		return {"ok": false, "reason": "invalid_discovery_roll"}
	if simulation == null or location_state == null:
		return {"ok": false, "reason": "runtime_not_ready"}
	var character := simulation.get_character(character_id)
	if character == null:
		return {"ok": false, "reason": "unknown_character"}
	var secret_object: Dictionary = {}
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != location_state.current_floor:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if object_variant is Dictionary and String(object_variant.get("id", "")) == secret_id and String(object_variant.get("type", "")) == "secret_passage":
				secret_object = object_variant
				break
	if secret_object.is_empty():
		return {"ok": false, "reason": "unknown_secret_passage"}
	var position: Dictionary = secret_object.get("position", {})
	var secret_hex := Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
	if HexGrid.distance(character.axial, secret_hex) > 1:
		return {"ok": false, "reason": "secret_passage_not_nearby"}
	if location_state.is_secret_discovered(secret_id):
		return {"ok": true, "found": true, "already_discovered": true, "node_id": String(secret_object.get("node_id", ""))}
	if discovery_roll >= 0.35:
		return {"ok": true, "found": false, "already_discovered": false}
	var reveal: Dictionary = reveal_secret_passage(character_id, secret_id)
	if not bool(reveal.get("ok", false)):
		return reveal
	return {"ok": true, "found": true, "already_discovered": false, "node_id": String(secret_object.get("node_id", ""))}


func get_tunnel_entry_node(character_id: String) -> String:
	return _secret_passage_node_for_character(character_id)

func _secret_passage_node_for_character(character_id: String) -> String:
	if simulation == null or location_state == null or location_state.current_floor != 0:
		return ""
	var character := simulation.get_character(character_id)
	if character == null:
		return ""
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != 0:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object_data: Dictionary = object_variant
			if String(object_data.get("type", "")) != "secret_passage" or not location_state.is_secret_discovered(String(object_data.get("id", ""))):
				continue
			var position: Dictionary = object_data.get("position", {})
			var entrance_hex := Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
			if HexGrid.distance(character.axial, entrance_hex) <= 1:
				return String(object_data.get("node_id", ""))
	return ""

func has_revealed_tunnel_passage(node_id: String) -> bool:
	return _tunnel_passage_position(node_id) != Vector2i(2147483647, 2147483647)

func get_tunnel_passage_position(node_id: String) -> Vector2i:
	return _tunnel_passage_position(node_id)

func _tunnel_passage_position(node_id: String) -> Vector2i:
	if location_state == null or location_state.current_floor != 0:
		return Vector2i(2147483647, 2147483647)
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != 0:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object_data: Dictionary = object_variant
			if String(object_data.get("type", "")) != "secret_passage" or String(object_data.get("node_id", "")) != node_id:
				continue
			if not location_state.is_secret_discovered(String(object_data.get("id", ""))):
				continue
			var position: Dictionary = object_data.get("position", {})
			return Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
	return Vector2i(2147483647, 2147483647)

func set_location_active(active: bool) -> void:
	if active:
		_activate_floor(get_current_floor())
		return
	for floor_key in floor_groups:
		var group := floor_groups[floor_key] as Node3D
		if group != null:
			group.visible = false
			_set_floor_interaction_areas_active(group, false)
	_restore_active_map_cells()


func _set_floor_interaction_areas_active(group: Node3D, active: bool) -> void:
	if group == null:
		return
	for area_value in group.find_children("*", "Area3D", true, false):
		var area := area_value as Area3D
		if area != null and area.has_meta("campaign2_tile_object_id"):
			area.collision_layer = 1 if active else 0

## Enter from a discovered surface passage into the matching tunnel stub.
func enter_tunnel_node(character_id: String, target_runtime: Campaign2MultiStoryLocationRuntime, node_id: String) -> Dictionary:
	if simulation == null or target_runtime == null or target_runtime.simulation != simulation:
		return {"ok": false, "reason": "incompatible_tunnel_runtime"}
	if _secret_passage_node_for_character(character_id) != node_id:
		return {"ok": false, "reason": "not_at_revealed_tunnel_passage"}
	if not target_runtime.has_tunnel_node(node_id):
		return {"ok": false, "reason": "unknown_tunnel_destination"}
	return _transfer_to_location(character_id, target_runtime, TUNNEL_NETWORK.FLOOR_NUMBER, TUNNEL_NETWORK.get_node(node_id).get("position", Vector2i.ZERO), node_id)

## Return from a junction through its matching discovered surface entrance.
func return_to_surface_passage(character_id: String, target_runtime: Campaign2MultiStoryLocationRuntime, node_id: String) -> Dictionary:
	if simulation == null or target_runtime == null or target_runtime.simulation != simulation:
		return {"ok": false, "reason": "incompatible_tunnel_runtime"}
	if _tunnel_node_for_character(character_id) != node_id:
		return {"ok": false, "reason": "not_at_tunnel_junction"}
	if not target_runtime.has_revealed_tunnel_passage(node_id):
		return {"ok": false, "reason": "surface_passage_not_discovered"}
	return _transfer_to_location(character_id, target_runtime, 0, target_runtime.get_tunnel_passage_position(node_id), node_id)

func _transfer_to_location(character_id: String, target_runtime: Campaign2MultiStoryLocationRuntime, target_floor: int, destination_hex: Vector2i, node_id: String) -> Dictionary:
	var character := simulation.get_character(character_id)
	if character == null:
		return {"ok": false, "reason": "unknown_character"}
	var actor := character_actor_nodes.get(character_id) as Node3D
	set_location_active(false)
	target_runtime.set_location_active(false)
	var floor_result: Dictionary = target_runtime.location_state.set_current_floor_for_network_travel(target_floor)
	if not bool(floor_result.get("ok", false)):
		set_location_active(true)
		return floor_result
	target_runtime.set_location_active(true)
	# Surface passages and their tunnel junctions deliberately share the
	# same axial coordinate. The character already owns that occupied hex, so
	# relocating to the identical coordinate would be rejected as occupied.
	if character.axial != destination_hex and not simulation.relocate_character(character_id, destination_hex):
		target_runtime.set_location_active(false)
		set_location_active(true)
		return {"ok": false, "reason": "destination_unwalkable_or_occupied"}
	unregister_character_actor(character_id)
	if actor != null:
		target_runtime.register_character_actor(character_id, actor)
	return {"ok": true, "to_node": node_id, "position": destination_hex, "location_id": String(target_runtime.definition.get("id", ""))}

## Reveal a concealed Guild tunnel entrance after the caller's search/check.
func reveal_secret_passage(character_id: String, secret_id: String) -> Dictionary:
	return reveal_secret_door(character_id, secret_id)


func has_tunnel_node(node_id: String) -> bool:
	var location_node := TUNNEL_NETWORK.get_node(node_id)
	if location_node.is_empty() or String(location_node.get("location_id", "")) != String(definition.get("id", "")):
		return false
	var expected_object_id := String(location_node.get("object_id", ""))
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != TUNNEL_NETWORK.FLOOR_NUMBER:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if object_variant is Dictionary and String(object_variant.get("id", "")) == expected_object_id and String(object_variant.get("type", "")) == "tunnel_junction":
				return true
	return false

## Transfer a party character between two already-loaded tunnel stub runtimes.
## The target runtime must share this campaign simulation.
func travel_to_tunnel_node(character_id: String, target_runtime: Campaign2MultiStoryLocationRuntime, target_node_id: String) -> Dictionary:
	if simulation == null or target_runtime == null or target_runtime.simulation != simulation:
		return {"ok": false, "reason": "incompatible_tunnel_runtime"}
	var source_node_id := _tunnel_node_for_character(character_id)
	if source_node_id.is_empty():
		return {"ok": false, "reason": "not_at_tunnel_junction"}
	var destination := TUNNEL_NETWORK.get_node(target_node_id)
	if destination.is_empty() or not target_runtime.has_tunnel_node(target_node_id):
		return {"ok": false, "reason": "unknown_tunnel_destination"}
	if target_node_id == source_node_id:
		return {"ok": false, "reason": "already_at_destination"}
	var character := simulation.get_character(character_id)
	if character == null:
		return {"ok": false, "reason": "unknown_character"}
	var destination_hex: Vector2i = destination.get("position", Vector2i.ZERO)
	var result := _transfer_to_location(character_id, target_runtime, TUNNEL_NETWORK.FLOOR_NUMBER, destination_hex, target_node_id)
	if bool(result.get("ok", false)):
		result["from_node"] = source_node_id
	return result

func _tunnel_node_for_character(character_id: String) -> String:
	if simulation == null or location_state == null:
		return ""
	var character := simulation.get_character(character_id)
	if character == null:
		return ""
	var active_floor := location_state.current_floor
	if active_floor != TUNNEL_NETWORK.FLOOR_NUMBER:
		return ""
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != active_floor:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object_data: Dictionary = object_variant
			var object_type := String(object_data.get("type", ""))
			if object_type != "tunnel_junction":
				continue
			var position: Dictionary = object_data.get("position", {})
			var object_hex := Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
			if character.axial == object_hex:
				return String(object_data.get("node_id", ""))
	return ""


func try_transition_at_stair(to_floor: int, stair_position: Vector2i, initiating_character_id: String = "") -> Dictionary:
	if location_state == null:
		return {"ok": false, "reason": "runtime_not_ready"}
	var previous_floor := location_state.current_floor
	var party_plan := _build_party_floor_transition_plan(initiating_character_id, stair_position, to_floor)
	if not bool(party_plan.get("ok", false)):
		return party_plan
	var transition_result := location_state.try_transition(to_floor, stair_position)
	if not bool(transition_result.get("ok", false)):
		return transition_result
	var destinations: Dictionary = party_plan.get("destinations", {})
	var original_positions: Dictionary = {}
	for character_id_variant in destinations:
		var character_id := String(character_id_variant)
		var member := simulation.get_character(character_id)
		if member == null:
			continue
		original_positions[character_id] = member.axial
		var destination: Vector2i = destinations[character_id]
		if not simulation.relocate_character(character_id, destination):
			location_state.try_transition(previous_floor, stair_position)
			for moved_id_variant in original_positions:
				var moved_id := String(moved_id_variant)
				if moved_id == character_id:
					continue
				var original_hex: Vector2i = original_positions[moved_id]
				simulation.relocate_character(moved_id, original_hex)
				var moved_actor := character_actor_nodes.get(moved_id) as Node3D
				if moved_actor != null:
					_set_actor_location(moved_id, moved_actor, previous_floor)
			return {"ok": false, "reason": "party_member_relocation_failed", "character_id": character_id}
		var actor := character_actor_nodes.get(character_id) as Node3D
		if actor != null:
			_set_actor_location(character_id, actor, to_floor)
	return transition_result


func _build_party_floor_transition_plan(initiating_character_id: String, stair_position: Vector2i, to_floor: int) -> Dictionary:
	if initiating_character_id.is_empty() or simulation == null:
		return {"ok": true, "destinations": {}}
	var party_ids := simulation.get_party_member_ids()
	if not party_ids.has(initiating_character_id):
		return {"ok": true, "destinations": {}}
	var destination_map := floor_maps.get(to_floor) as HexMapData
	var destination_hexes: Array = floor_hexes.get(to_floor, [])
	if destination_map == null or destination_hexes.is_empty():
		return {"ok": false, "reason": "destination_floor_not_built"}
	var followers: Array[String] = []
	for member_id_variant in party_ids:
		var member_id := String(member_id_variant)
		if member_id == initiating_character_id:
			continue
		var member := simulation.get_character(member_id)
		if member == null:
			continue
		if destination_map.is_walkable(member.axial) and HexGrid.distance(member.axial, stair_position) <= 2:
			continue
		followers.append(member_id)
	if followers.is_empty():
		return {"ok": true, "destinations": {}}
	var candidates: Array[Vector2i] = []
	for hex_variant in destination_hexes:
		var hex: Vector2i = hex_variant
		if hex == stair_position or not destination_map.is_walkable(hex) or simulation.is_hex_occupied(hex):
			continue
		candidates.append(hex)
	candidates.sort_custom(func(first: Vector2i, second: Vector2i) -> bool:
		var first_distance := HexGrid.distance(first, stair_position)
		var second_distance := HexGrid.distance(second, stair_position)
		if first_distance != second_distance:
			return first_distance < second_distance
		if first.x != second.x:
			return first.x < second.x
		return first.y < second.y
	)
	if candidates.size() < followers.size():
		return {"ok": false, "reason": "not_enough_party_arrival_cells"}
	var destinations: Dictionary = {}
	for index in range(followers.size()):
		destinations[followers[index]] = candidates[index]
	return {"ok": true, "destinations": destinations}

func _on_state_floor_changed(previous_floor: int, current_floor: int, stair_position: Vector2i) -> void:
	_activate_floor(current_floor)
	_sync_registered_character_actor_floors(current_floor)
	floor_changed.emit(String(definition.get("id", "")), previous_floor, current_floor, stair_position)

func _on_transition_unlocked(location_id: String, _quest_id: String, transitions: Array[Dictionary]) -> void:
	if location_id != String(definition.get("id", "")):
		return
	var rebuild_floors: Dictionary = {}
	for transition in transitions:
		rebuild_floors[int(transition.get("from_floor", 999999))] = true
	for floor_number in rebuild_floors:
		_rebuild_floor_presentation(int(floor_number))
	_activate_floor(location_state.current_floor)

func _rebuild_floor_presentation(floor_number: int) -> void:
	_restore_active_map_cells()
	var old_group := floor_groups.get(floor_number) as Node3D
	if old_group != null:
		old_group.free()
	floor_groups.erase(floor_number)
	floor_hexes.erase(floor_number)
	floor_maps.erase(floor_number)
	var floor_definition: Dictionary = {}
	for floor_variant in definition.get("floors", []):
		if floor_variant is Dictionary and int(floor_variant.get("floor", 999999)) == floor_number:
			floor_definition = floor_variant
			break
	if floor_definition.is_empty():
		return
	var anchor_data: Dictionary = definition.get("anchor", {})
	var anchor := Vector2i(int(anchor_data.get("q", 0)), int(anchor_data.get("r", 0)))
	_build_floor_presentation(floor_definition, anchor)

func _build_floor_presentations() -> void:
	var anchor_data: Dictionary = definition.get("anchor", {})
	var anchor := Vector2i(int(anchor_data.get("q", 0)), int(anchor_data.get("r", 0)))
	CANOPY_PRESENTATION.present_trunk(self, definition, anchor, HEX_RADIUS)
	for floor_variant in definition.get("floors", []):
		if floor_variant is Dictionary:
			_build_floor_presentation(floor_variant, anchor)

func _build_floor_presentation(floor_definition: Dictionary, anchor: Vector2i) -> void:
	# Tunnel endpoint floor 0 records are host-surface anchors, not duplicate
	# interior maps. The owning palace/shop runtime presents that surface.
	if bool(floor_definition.get("host_surface_placeholder", false)):
		return
	var floor_number := int(floor_definition.get("floor", 0))
	var build_result: Dictionary = FLOOR_MAP_BUILDER.build_floor_map(definition, floor_number, location_state)
	if not bool(build_result.get("ok", false)):
		push_error("Could not build %s floor %d: %s" % [String(definition.get("id", "")), floor_number, build_result])
		return
	var group := Node3D.new()
	group.name = "Floor_%d" % floor_number
	group.position.y = float(floor_number) * FLOOR_HEIGHT
	group.visible = false
	add_child(group)
	floor_groups[floor_number] = group
	var logical_map := build_result.get("map_data") as HexMapData
	floor_maps[floor_number] = logical_map
	var walkable_hexes: Array[Vector2i] = build_result.get("walkable_hexes", [])
	var wall_hexes: Array[Vector2i] = build_result.get("wall_hexes", [])
	floor_hexes[floor_number] = walkable_hexes
	for hex in walkable_hexes:
		var tile := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = HEX_RADIUS * 0.96
		mesh.bottom_radius = HEX_RADIUS * 0.96
		mesh.height = 0.18
		mesh.radial_segments = 6
		tile.mesh = mesh
		tile.material_override = _floor_material(floor_number)
		tile.position = HexGrid.axial_to_world(hex - anchor, HEX_RADIUS)
		tile.rotation.y = PI / 6.0
		group.add_child(tile)
	for hex in wall_hexes:
		var wall := MeshInstance3D.new()
		var wall_mesh := CylinderMesh.new()
		wall_mesh.top_radius = HEX_RADIUS * 0.96
		wall_mesh.bottom_radius = HEX_RADIUS * 0.96
		wall_mesh.height = 2.4
		wall_mesh.radial_segments = 6
		wall.mesh = wall_mesh
		wall.material_override = _wall_material()
		wall.position = HexGrid.axial_to_world(hex - anchor, HEX_RADIUS, 1.15)
		wall.rotation.y = PI / 6.0
		group.add_child(wall)
	_present_floor_objects(group, build_result.get("tile_objects", []), anchor)
	CANOPY_PRESENTATION.present_floor(group, definition, floor_number, anchor, HEX_RADIUS)
	var actor_records: Array = build_result.get("actors", []).duplicate(true)
	if campaign_npc_placement_registry != null:
		actor_records.append_array(campaign_npc_placement_registry.actors_for(String(definition.get("id", "")), floor_number))
	_present_floor_actors(group, actor_records, anchor, floor_number)
	_present_floor_creatures(group, build_result.get("creatures", []), anchor, floor_number)

func _present_floor_actors(group: Node3D, actors: Array, anchor: Vector2i, floor_number: int) -> void:
	if character_registry == null:
		return
	for actor_variant in actors:
		if not actor_variant is Dictionary:
			continue
		var actor_data: Dictionary = actor_variant
		var character_id := String(actor_data.get("character_id", actor_data.get("id", ""))).strip_edges()
		if character_id.is_empty():
			continue
		character_id = character_registry.canonical_character_id(character_id)
		var character_definition := character_registry.get_npc_definition(character_id)
		if character_definition.is_empty():
			push_warning("Multi-story location %s references missing character %s." % [String(definition.get("id", "")), character_id])
			continue
		var position_data: Dictionary = actor_data.get("position", {})
		var hex := Vector2i(int(position_data.get("q", 0)), int(position_data.get("r", 0)))
		var local_position := HexGrid.axial_to_world(hex - anchor, HEX_RADIUS, 0.1)
		var character_state := _get_or_create_settlement_character_state(character_definition, character_id, hex)
		if character_state == null:
			continue
		var actor := _create_settlement_actor_presentation(character_definition, local_position, character_state)
		if actor == null:
			continue
		actor.set_meta("multistory_location_id", String(definition.get("id", "")))
		actor.set_meta("multistory_floor", floor_number)
		group.add_child(actor)

## Tests that exercise floor, party and save contracts can use lightweight
## actor markers; Ara mesh fitting is covered by dedicated presentation tests.
func _create_settlement_actor_presentation(npc: Dictionary, world_position: Vector3, state: CharacterState) -> Node3D:
	if not bool(_presentation_options.get("skip_expensive_character_meshes", false)):
		return CHARACTER_ACTOR_FACTORY.create_settlement_actor(npc, world_position, state)
	var character_id := str(npc.get("id", state.id))
	var actor := Node3D.new()
	actor.name = "NPC_" + character_id
	actor.position = world_position
	actor.set_meta("campaign2_npc_id", character_id)
	actor.set_meta("dialogue_id", str(npc.get("dialogue_id", "")))
	actor.set_meta("faction_id", str(npc.get("faction_id", "")))
	actor.set_meta("side", str(npc.get("side", "neutral")))
	actor.add_to_group("campaign2_npc")
	return actor


func _present_floor_creatures(group: Node3D, creatures: Array, anchor: Vector2i, floor_number: int) -> void:
	if simulation == null:
		return
	for creature_variant in creatures:
		if not creature_variant is Dictionary:
			continue
		var creature_data: Dictionary = creature_variant
		var character_id := String(creature_data.get("id", "")).strip_edges()
		if character_id.is_empty():
			continue
		var position_data: Dictionary = creature_data.get("position", {})
		var hex := Vector2i(int(position_data.get("q", 0)), int(position_data.get("r", 0)))
		var state := simulation.get_character(character_id)
		if state == null:
			state = CharacterState.new(character_id, String(creature_data.get("name", character_id)), hex)
			state.progression_mode = "npc"
			state.side = "enemy"
			state.race = String(creature_data.get("kind", "monster"))
			state.combat_dormant = false
			state.max_health = 10
			state.health = 10
			var custom_skills: Variant = creature_data.get("custom_skills", {})
			if custom_skills is Dictionary:
				state.skills = custom_skills.duplicate(true)
			state.sync_skill_effects()
			if creature_data.has("max_health"):
				state.max_health = maxi(1, int(creature_data.get("max_health", state.max_health)))
			if creature_data.has("health"):
				state.health = clampi(int(creature_data.get("health", state.max_health)), -state.max_health, state.max_health)
			else:
				state.health = state.max_health
			var inventory_specs: Variant = creature_data.get("inventory", [])
			if inventory_specs is Array:
				for item_index in range(inventory_specs.size()):
					var item_id := String(inventory_specs[item_index]).strip_edges()
					if item_id.is_empty():
						continue
					var item := ItemCatalog.create_instance(item_id, "monster_%s_%s_%d" % [character_id, item_id, item_index])
					if not item.is_empty():
						state.add_inventory_item(item)
			simulation.register_character(state)
			state = simulation.get_character(character_id)
		if state == null:
			push_error("Could not register multi-story creature %s." % character_id)
			continue
		if String(definition.get("id", "")) == "kragmoor" and String(creature_data.get("kind", "")) == "spider" and not state.tags.has("deepholds_vermin"):
			state.tags.append("deepholds_vermin")
		if not state.tags.has("campaign2_multistory_creature"):
			state.tags.append("campaign2_multistory_creature")
		var floor_tag := "multistory_floor:%d" % floor_number
		if not state.tags.has(floor_tag):
			state.tags.append(floor_tag)
		if not state.alive:
			continue
		var monster_kind := String(creature_data.get("kind", ""))
		var actor := MONSTER_ACTOR_FACTORY.create_actor(state, monster_kind)
		if actor == null:
			continue
		actor.position = HexGrid.axial_to_world(hex - anchor, HEX_RADIUS, 0.1)
		actor.set_meta("multistory_location_id", String(definition.get("id", "")))
		actor.set_meta("multistory_floor", floor_number)
		group.add_child(actor)


func _present_floor_objects(group: Node3D, tile_objects: Array, anchor: Vector2i) -> void:
	for object_variant in tile_objects:
		if not object_variant is Dictionary:
			continue
		var object_data: Dictionary = object_variant
		var position_data: Dictionary = object_data.get("position", {})
		var hex := Vector2i(int(position_data.get("q", 0)), int(position_data.get("r", 0)))
		var object_type := String(object_data.get("type", ""))
		if object_type in PHYSICAL_OBJECT_PRESENTER.SUPPORTED_TYPES:
			var detailed_object := PHYSICAL_OBJECT_PRESENTER.present(group, object_data, anchor, HEX_RADIUS)
			if detailed_object != null:
				continue
		var marker := MeshInstance3D.new()
		marker.name = String(object_data.get("id", object_type))
		var material := StandardMaterial3D.new()
		material.roughness = 0.82
		match object_type:
			"stair_up", "stair_down":
				var stair_mesh := CylinderMesh.new()
				stair_mesh.top_radius = HEX_RADIUS * 0.42
				stair_mesh.bottom_radius = HEX_RADIUS * 0.42
				stair_mesh.height = 0.28
				stair_mesh.radial_segments = 6
				marker.mesh = stair_mesh
				material.albedo_color = Color(0.55, 0.48, 0.32)
				material.metallic = 0.45
			"tunnel_entrance":
				var entrance_mesh := CylinderMesh.new()
				entrance_mesh.top_radius = HEX_RADIUS * 0.40
				entrance_mesh.bottom_radius = HEX_RADIUS * 0.40
				entrance_mesh.height = 0.24
				entrance_mesh.radial_segments = 6
				marker.mesh = entrance_mesh
				material.albedo_color = Color(0.18, 0.34, 0.29)
				material.emission_enabled = true
				material.emission = Color(0.08, 0.22, 0.15)
			"fireplace", "rune_forge":
				var forge_mesh := CylinderMesh.new()
				forge_mesh.top_radius = HEX_RADIUS * 0.38
				forge_mesh.bottom_radius = HEX_RADIUS * 0.48
				forge_mesh.height = 0.72
				forge_mesh.radial_segments = 8
				marker.mesh = forge_mesh
				material.albedo_color = Color(0.42, 0.19, 0.10) if object_type == "fireplace" else Color(0.42, 0.25, 0.16)
				material.emission_enabled = true
				material.emission = Color(0.65, 0.19, 0.04) if object_type == "fireplace" else Color(0.30, 0.12, 0.04)
			"throne", "journal":
				var object_mesh := BoxMesh.new()
				object_mesh.size = Vector3(HEX_RADIUS * 0.7, 0.9, HEX_RADIUS * 0.7)
				marker.mesh = object_mesh
				material.albedo_color = Color(0.35, 0.26, 0.17) if object_type == "throne" else Color(0.36, 0.27, 0.16)
			"ore_node":
				var ore_mesh := CylinderMesh.new()
				ore_mesh.top_radius = HEX_RADIUS * 0.12
				ore_mesh.bottom_radius = HEX_RADIUS * 0.34
				ore_mesh.height = 0.9
				ore_mesh.radial_segments = 6
				marker.mesh = ore_mesh
				var ore_type := String(object_data.get("ore_type", ""))
				if ore_type == "ore_gold":
					material.albedo_color = Color(0.78, 0.55, 0.16)
					material.metallic = 0.55
					material.roughness = 0.34
				else:
					material.albedo_color = Color(0.16, 0.48, 0.86)
					material.emission_enabled = true
					material.emission = Color(0.06, 0.19, 0.42)
					material.roughness = 0.28
			_:
				var generic_mesh := BoxMesh.new()
				generic_mesh.size = Vector3(HEX_RADIUS * 0.5, 0.4, HEX_RADIUS * 0.5)
				marker.mesh = generic_mesh
				material.albedo_color = Color(0.38, 0.36, 0.31)
		marker.material_override = material
		marker.position = HexGrid.axial_to_world(hex - anchor, HEX_RADIUS, 0.5)
		group.add_child(marker)
		if object_type in ["stair_up", "stair_down"]:
			var label := Label3D.new()
			label.text = "UP" if object_type == "stair_up" else "DOWN"
			label.position = marker.position + Vector3(0.0, 0.65, 0.0)
			label.font_size = 18
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			group.add_child(label)

func _floor_material(floor_number: int) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.roughness = 0.94
	match floor_number:
		0: material.albedo_color = Color(0.38, 0.39, 0.36)
		-1: material.albedo_color = Color(0.34, 0.35, 0.34)
		-2: material.albedo_color = Color(0.32, 0.31, 0.29)
		-3: material.albedo_color = Color(0.29, 0.29, 0.27)
		-4: material.albedo_color = Color(0.25, 0.25, 0.24)
		-5: material.albedo_color = Color(0.22, 0.23, 0.23)
		_: material.albedo_color = Color(0.31, 0.31, 0.30)
	return material

func _wall_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.19, 0.20, 0.20)
	material.roughness = 0.98
	return material

func _activate_floor(floor_number: int) -> void:
	for floor_key in floor_groups:
		var group := floor_groups[floor_key] as Node3D
		var floor_active := int(floor_key) == floor_number
		group.visible = floor_active
		_set_floor_interaction_areas_active(group, floor_active)
	var active_map := floor_maps.get(floor_number) as HexMapData
	if active_map == null:
		_restore_active_map_cells()
		return
	_restore_active_map_cells()
	if simulation == null:
		return
	_previous_active_floor = simulation.map_data.active_floor
	simulation.map_data.active_floor = floor_number
	_has_active_floor_override = true
	for hex in active_map.cells:
		if not _previous_map_cells.has(hex):
			_previous_map_cells[hex] = simulation.map_data.cells.get(hex, null)
		simulation.map_data.cells[hex] = (active_map.cells[hex] as Dictionary).duplicate(true)
		_active_floor_cells.append(hex)
	_sync_registered_floor_doors(floor_number)
	_persist_discovered_secret_floors(floor_number)


## The floor builder supplies authored door tiles, while BuildingRegistry owns
## mutable open/closed/locked state. Reapply that authority after swapping a
## floor map so activating an upper/lower level cannot silently reopen doors.
func _sync_registered_floor_doors(floor_number: int) -> void:
	if simulation == null:
		return
	var floor_definition: Dictionary = {}
	for floor_variant in definition.get("floors", []):
		if floor_variant is Dictionary and int(floor_variant.get("floor", 999999)) == floor_number:
			floor_definition = floor_variant
			break
	for object_variant in floor_definition.get("tile_objects", []):
		if not object_variant is Dictionary:
			continue
		var object: Dictionary = object_variant
		var object_type := String(object.get("type", ""))
		var door_id := String(object.get("id", "")).strip_edges()
		var ordinary_door := object_type in ["door_open", "door_closed", "door_locked"]
		var discovered_secret_door := object_type == "secret_door" and location_state.is_secret_discovered(door_id)
		if (ordinary_door or discovered_secret_door) and not door_id.is_empty() and simulation.building_registry.get_door(door_id) != null:
			simulation.sync_door_map_state(door_id)


func _persist_discovered_secret_floors(floor_number: int) -> void:
	if location_state == null:
		return
	for floor_variant in definition.get("floors", []):
		if not floor_variant is Dictionary or int(floor_variant.get("floor", 999999)) != floor_number:
			continue
		for object_variant in floor_variant.get("tile_objects", []):
			if not object_variant is Dictionary:
				continue
			var object: Dictionary = object_variant
			var secret_id := String(object.get("id", ""))
			if String(object.get("type", "")) != "secret_door" or not location_state.is_secret_discovered(secret_id):
				continue
			var position: Dictionary = object.get("position", {})
			var secret_hex := Vector2i(int(position.get("q", 0)), int(position.get("r", 0)))
			_persist_discovered_secret_floor(secret_hex, secret_id)


## A newly discovered secret room is now part of the continuous world,
## not just the temporary floor overlay. Preserve newly revealed cells and the
## discovered door in the underlying map when this runtime is deactivated.
func _persist_discovered_secret_floor(secret_hex: Vector2i, secret_id: String) -> void:
	if simulation == null:
		return
	for hex in _active_floor_cells:
		var previous: Variant = _previous_map_cells.get(hex, null)
		if previous != null:
			continue
		var current: Variant = simulation.map_data.cells.get(hex, null)
		if current is Dictionary:
			_previous_map_cells[hex] = current.duplicate(true)
	var secret_cell_variant: Variant = simulation.map_data.cells.get(secret_hex, null)
	if secret_cell_variant is Dictionary:
		var secret_cell: Dictionary = secret_cell_variant.duplicate(true)
		secret_cell["door_base_walkable"] = true
		var door := simulation.building_registry.get_door(secret_id)
		secret_cell["walkable"] = false if door == null else door.is_passable()
		secret_cell["blocks_vision"] = true if door == null else not door.is_passable()
		secret_cell["vision_block_height"] = 2.2
		simulation.map_data.cells[secret_hex] = secret_cell
		_previous_map_cells[secret_hex] = secret_cell.duplicate(true)


## If a door changes while this floor is active, preserve the same state in
## the map cells that will be restored when the runtime deactivates.
func _on_registered_door_state_changed(door_id: String) -> void:
	if simulation == null:
		return
	var door := simulation.building_registry.get_door(door_id)
	if door == null or not _previous_map_cells.has(door.hex):
		return
	var previous_variant: Variant = _previous_map_cells.get(door.hex, null)
	if not previous_variant is Dictionary:
		return
	var previous_cell: Dictionary = previous_variant.duplicate(true)
	var base_walkable := bool(previous_cell.get("door_base_walkable", previous_cell.get("walkable", false)))
	previous_cell["door_base_walkable"] = base_walkable
	previous_cell["walkable"] = base_walkable and door.is_passable()
	previous_cell["blocks_vision"] = not door.is_passable()
	previous_cell["vision_block_height"] = 2.2
	_previous_map_cells[door.hex] = previous_cell


func _restore_active_map_cells() -> void:
	if simulation == null:
		_active_floor_cells.clear()
		_previous_map_cells.clear()
		_has_active_floor_override = false
		return
	for hex in _active_floor_cells:
		var previous: Variant = _previous_map_cells.get(hex, null)
		if previous == null:
			simulation.map_data.cells.erase(hex)
		else:
			simulation.map_data.cells[hex] = previous
	_active_floor_cells.clear()
	_previous_map_cells.clear()
	if _has_active_floor_override:
		simulation.map_data.active_floor = _previous_active_floor
		_has_active_floor_override = false
	simulation.map_data.apply_shared_boundary_cell_resolution()


## Settlement residents use the same authoritative CharacterState registry as
## campaign characters. Their authored equipment is loaded into inventory and
## equipped before the Ara presentation is created.
func _get_or_create_settlement_character_state(
	character_definition: Dictionary,
	character_id: String,
	spawn_hex: Vector2i
) -> CharacterState:
	if simulation == null:
		return null
	var existing := simulation.get_character(character_id)
	if existing != null:
		return existing

	if String(character_definition.get("profile_kind", "")) == "monster_npc":
		var monster_state := MONSTER_STATE_FACTORY.create_state(character_definition, spawn_hex)
		if monster_state == null:
			return null
		simulation.register_character(monster_state)
		var registered_monster := simulation.get_character(character_id)
		if registered_monster != monster_state:
			push_error("Could not register monster-backed CharacterState for %s at %s." % [character_id, spawn_hex])
			return null
		return registered_monster

	var npc_profile := character_definition.duplicate(true)
	var appearance: Dictionary = npc_profile.get("appearance", {})
	var body_variant := String(npc_profile.get("body_variant", appearance.get("body_variant", ""))).to_lower()
	if body_variant.is_empty():
		var gender := String(npc_profile.get("gender", appearance.get("gender_presentation", ""))).to_lower()
		body_variant = "female" if gender in ["female", "feminine", "woman", "she/her"] else "male"
	var params: Dictionary = npc_profile.get("params", {}).duplicate(true)
	params["gender"] = 0 if body_variant == "female" else 1
	npc_profile["params"] = params

	var class_levels: Array = npc_profile.get("class_levels", [])
	if not class_levels.is_empty():
		npc_profile["progression"] = {
			"race": String(npc_profile.get("race", "human")),
			"class_levels": class_levels.duplicate(true),
			"skill_picks": npc_profile.get("skill_picks", []).duplicate(true),
			"seed": "settlement:" + character_id
		}

	var starting_loadouts := _settlement_starting_loadouts.duplicate(true)
	var authored_equipment: Variant = npc_profile.get("equipment", [])
	if authored_equipment is Array and not authored_equipment.is_empty():
		starting_loadouts[character_id] = authored_equipment.duplicate(true)
	var display_name := String(npc_profile.get("name", character_id))
	var state := CHARACTER_STATE_FACTORY.create_npc_state(
		character_id,
		display_name,
		spawn_hex,
		npc_profile,
		starting_loadouts
	)
	if state == null:
		push_error("Could not create authoritative settlement CharacterState for %s in location %s." % [character_id, String(definition.get("id", ""))])
		return null
	state.gender_presentation = "Feminine" if body_variant == "female" else "Masculine"
	state.side = String(npc_profile.get("side", "neutral"))
	state.combat_dormant = state.side == "neutral"
	simulation.register_character(state)
	var registered := simulation.get_character(character_id)
	if registered != state:
		push_error("Could not register authoritative settlement CharacterState for %s at %s." % [character_id, spawn_hex])
		return null
	return registered
