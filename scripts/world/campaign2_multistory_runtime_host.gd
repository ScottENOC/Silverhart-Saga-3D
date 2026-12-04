class_name Campaign2MultiStoryRuntimeHost
extends Node3D
## Campaign-owned host for all authored multi-story location runtimes.
## Location presentations are children of this host, not of a settlement/tavern.

const LOCATION_LOADER = preload("res://scripts/world/campaign2_location_loader.gd")
const LOCATION_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const CAMPAIGN_NPC_PLACEMENT_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_campaign_npc_placement_registry.gd")
const HEX_RADIUS: float = HexGrid.DEFAULT_RADIUS_M

var simulation: WorldSimulation
var location_registry: Campaign2MultiStoryLocationRegistry
var campaign_npc_placement_registry: Campaign2CampaignNpcPlacementRegistry
var runtimes_by_location: Dictionary = {}
var active_runtime: Campaign2MultiStoryLocationRuntime


func configure(campaign_simulation: WorldSimulation) -> void:
	simulation = campaign_simulation
	location_registry = LOCATION_REGISTRY_SCRIPT.new() as Campaign2MultiStoryLocationRegistry
	if not location_registry.validation_errors.is_empty():
		push_error("Campaign multi-story runtime host could not validate the location registry: %s" % location_registry.validation_errors)
	campaign_npc_placement_registry = CAMPAIGN_NPC_PLACEMENT_REGISTRY_SCRIPT.new() as Campaign2CampaignNpcPlacementRegistry
	if not campaign_npc_placement_registry.validation_errors.is_empty():
		push_error("Campaign multi-story runtime host could not validate campaign NPC placements: %s" % campaign_npc_placement_registry.validation_errors)


func find_nearby_transition(position: Vector2i, floor_number: int = 0, max_distance: int = 1) -> Dictionary:
	if location_registry == null or not location_registry.validation_errors.is_empty():
		return {}
	var nearest: Dictionary = {}
	var nearest_distance := 2147483647
	for location_id in location_registry.location_ids():
		var definition := location_registry.get_definition(location_id)
		for transition_variant in definition.get("transitions", []):
			if not transition_variant is Dictionary:
				continue
			var transition: Dictionary = transition_variant
			if int(transition.get("from_floor", 999999)) != floor_number:
				continue
			var position_data: Dictionary = transition.get("position", {})
			var stair_hex := Vector2i(int(position_data.get("q", 0)), int(position_data.get("r", 0)))
			var distance := HexGrid.distance(position, stair_hex)
			if distance > max_distance or distance > nearest_distance:
				continue
			if distance == nearest_distance and not nearest.is_empty() and location_id > String(nearest.get("location_id", "")):
				continue
			nearest_distance = distance
			nearest = {
				"location_id": location_id,
				"position": stair_hex,
				"to_floor": int(transition.get("to_floor", 999999)),
				"transition": transition.duplicate(true),
				"distance": distance
			}
	return nearest


func get_active_runtime() -> Campaign2MultiStoryLocationRuntime:
	return active_runtime if is_instance_valid(active_runtime) else null


func get_or_load_location(location_id: String, save_data: Dictionary = {}) -> Campaign2MultiStoryLocationRuntime:
	if simulation == null or location_id.strip_edges().is_empty():
		return null
	var existing := runtimes_by_location.get(location_id) as Campaign2MultiStoryLocationRuntime
	if is_instance_valid(existing):
		return existing
	var loaded: Dictionary = LOCATION_LOADER.load_multistory_location(self, location_id, simulation, save_data)
	if not bool(loaded.get("ok", false)):
		push_warning("Could not load multi-story location %s: %s" % [location_id, loaded])
		return null
	return loaded.get("runtime") as Campaign2MultiStoryLocationRuntime


func activate_location(
	location_id: String,
	actor_by_id: Dictionary = {},
	party_member_ids: Array = [],
	save_data: Dictionary = {}
) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "runtime_not_configured"}
	var previous_runtime := get_active_runtime()
	prepare_multistory_location_runtime(location_id)
	var runtime := get_or_load_location(location_id, save_data)
	if runtime == null:
		if previous_runtime != null and is_instance_valid(previous_runtime):
			active_runtime = previous_runtime
			previous_runtime.set_location_active(true)
		return {"ok": false, "reason": "could_not_load_multistory_location", "location_id": location_id}
	return activate_runtime(runtime, actor_by_id, party_member_ids)


func activate_runtime(
	runtime: Campaign2MultiStoryLocationRuntime,
	actor_by_id: Dictionary = {},
	party_member_ids: Array = []
) -> Dictionary:
	if runtime == null or not is_instance_valid(runtime) or runtime.simulation != simulation:
		return {"ok": false, "reason": "invalid_or_incompatible_runtime"}
	if is_instance_valid(active_runtime) and active_runtime != runtime:
		active_runtime.set_location_active(false)
	var location_id := String(runtime.definition.get("id", ""))
	if location_id.is_empty():
		return {"ok": false, "reason": "runtime_missing_location_id"}
	var anchor_data: Dictionary = runtime.definition.get("anchor", {})
	var anchor := Vector2i(int(anchor_data.get("q", 0)), int(anchor_data.get("r", 0)))
	runtime.position = HexGrid.axial_to_world(anchor, HEX_RADIUS)
	runtime.set_location_active(true)
	runtimes_by_location[location_id] = runtime
	active_runtime = runtime
	sync_party_actor_registrations(actor_by_id, party_member_ids)
	return {"ok": true, "location_id": location_id, "floor": runtime.get_current_floor()}


func sync_party_actor_registrations(actor_by_id: Dictionary, party_member_ids: Array) -> void:
	var runtime := get_active_runtime()
	if runtime == null:
		return
	for registered_id_variant in runtime.character_actor_nodes.keys():
		runtime.unregister_character_actor(String(registered_id_variant))
	for character_id_variant in party_member_ids:
		var character_id := String(character_id_variant)
		var actor := actor_by_id.get(character_id) as Node3D
		if actor != null and is_instance_valid(actor):
			runtime.register_character_actor(character_id, actor)


func register_character_actor(character_id: String, actor: Node3D) -> bool:
	var runtime := get_active_runtime()
	return runtime.register_character_actor(character_id, actor) if runtime != null else false


func prepare_multistory_location_runtime(location_id: String) -> void:
	if is_instance_valid(active_runtime) and String(active_runtime.definition.get("id", "")) != location_id:
		active_runtime.set_location_active(false)
		active_runtime = null


## Called by Campaign2LocationLoader after the runtime has been added to this host.
func register_multistory_location_runtime(runtime: Campaign2MultiStoryLocationRuntime) -> void:
	if runtime == null or not is_instance_valid(runtime):
		return
	var location_id := String(runtime.definition.get("id", ""))
	if location_id.is_empty():
		return
	if is_instance_valid(active_runtime) and active_runtime != runtime:
		active_runtime.set_location_active(false)
	var anchor_data: Dictionary = runtime.definition.get("anchor", {})
	var anchor := Vector2i(int(anchor_data.get("q", 0)), int(anchor_data.get("r", 0)))
	runtime.position = HexGrid.axial_to_world(anchor, HEX_RADIUS)
	runtime.set_location_active(true)
	runtimes_by_location[location_id] = runtime
	active_runtime = runtime
	_apply_campaign_npc_placements(runtime)


func _apply_campaign_npc_placements(runtime: Campaign2MultiStoryLocationRuntime) -> void:
	if runtime == null or campaign_npc_placement_registry == null:
		return
	var location_id := String(runtime.definition.get("id", ""))
	for placement in campaign_npc_placement_registry.get_placements(location_id):
		var result: Dictionary = runtime.present_campaign_npc(placement)
		if not bool(result.get("ok", false)):
			push_warning("Could not present campaign NPC placement %s: %s" % [String(placement.get("id", "")), result])


func deactivate_active_runtime() -> void:
	if is_instance_valid(active_runtime):
		active_runtime.set_location_active(false)
	active_runtime = null
