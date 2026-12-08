class_name CampaignPartyReactionWorldAdapter
extends Node
## Supplies real scene visibility/hearing facts to the simulation-owned reaction service.
## This adapter owns world queries only; reaction policy remains in simulation services.

const AMBIENT_HEARING_HEX_RADIUS := 2
const PRIVACY_THRESHOLDS := [3, 7, 12]
const EYE_HEIGHT_METRES := 1.45
const CAMPAIGN_CONTENT := preload("res://scripts/simulation/companion_campaign_content.gd")

var simulation: WorldSimulation
var actor_by_id: Dictionary = {}
var active_character_id: String = "player"


func configure(world_simulation: WorldSimulation, actors: Dictionary, active_id: String = "player") -> Dictionary:
	if world_simulation == null:
		return {"ok":false,"reason":"missing_simulation"}
	simulation = world_simulation
	actor_by_id = actors
	active_character_id = active_id if not active_id.strip_edges().is_empty() else simulation.player_character_id
	return refresh_perception_snapshot()


func set_active_character_id(character_id: String) -> void:
	active_character_id = character_id.strip_edges() if not character_id.strip_edges().is_empty() else simulation.player_character_id


func refresh_perception_snapshot() -> Dictionary:
	if simulation == null:
		return {"ok":false,"reason":"missing_simulation"}
	var player_id := active_character_id
	var player_state := simulation.get_character(player_id)
	var player_actor := _actor_for_id(player_id)
	if player_state == null or player_actor == null or not is_instance_valid(player_actor) or not player_actor.is_inside_tree():
		simulation.clear_dialogue_perception_snapshot()
		return {"ok":false,"reason":"player_actor_unavailable"}
	var privacy_level := _privacy_level_for_party(player_state)
	var recipients: Dictionary = {}
	for member_id_value in simulation.get_party_member_ids():
		var member_id := String(member_id_value)
		if member_id == player_id:
			continue
		var state := simulation.get_character(member_id)
		var actor := _actor_for_id(member_id)
		if state == null or actor == null or not is_instance_valid(actor) or not actor.is_inside_tree():
			continue
		var can_hear_and_see := (
			state.can_act()
			and simulation.are_characters_within_hex_range(player_id, member_id, AMBIENT_HEARING_HEX_RADIUS)
			and _has_line_of_sight(player_actor, actor)
		)
		var canonical_id := _canonical_companion_id(member_id)
		recipients[canonical_id] = {
			"channels":["public", "whisper"] if can_hear_and_see else [],
			"private_conversation_allowed":can_hear_and_see and privacy_level >= 1,
			"privacy_level":privacy_level,
			"witnessed_choice":can_hear_and_see
		}
	var snapshot := {
		"verified":true,
		"captured_at":simulation.clock.world_seconds,
		"recipients":recipients
	}
	if not simulation.set_dialogue_perception_snapshot(snapshot):
		return {"ok":false,"reason":"simulation_rejected_perception_snapshot"}
	return {"ok":true,"privacy_level":privacy_level,"recipient_count":recipients.size()}


static func privacy_level_from_nearest_listener_distance(nearest_distance: int) -> int:
	if nearest_distance <= PRIVACY_THRESHOLDS[0]:
		return 0
	if nearest_distance <= PRIVACY_THRESHOLDS[1]:
		return 1
	if nearest_distance <= PRIVACY_THRESHOLDS[2]:
		return 2
	return 3


func _privacy_level_for_party(player_state: CharacterState) -> int:
	var nearest_listener_distance := 2147483647
	for state_value in simulation.characters.values():
		if not state_value is CharacterState:
			continue
		var state: CharacterState = state_value
		if state.id == active_character_id or simulation.is_party_member(state.id):
			continue
		if not state.can_act():
			continue
		var listener_actor := _actor_for_id(state.id)
		if listener_actor == null or not is_instance_valid(listener_actor) or not listener_actor.is_inside_tree():
			continue
		nearest_listener_distance = mini(
			nearest_listener_distance,
			simulation.hex_distance(player_state.axial, state.axial)
		)
	if nearest_listener_distance == 2147483647:
		return 3
	return privacy_level_from_nearest_listener_distance(nearest_listener_distance)


func _actor_for_id(character_id: String) -> Node3D:
	var local_actor := actor_by_id.get(character_id) as Node3D
	if local_actor != null and is_instance_valid(local_actor) and local_actor.is_inside_tree():
		return local_actor
	if not is_inside_tree():
		return null
	for actor in get_tree().get_nodes_in_group("campaign2_npc"):
		if String(actor.get_meta("campaign2_npc_id", "")) == character_id and actor is Node3D:
			return actor as Node3D
	return null


func _has_line_of_sight(first_actor: Node3D, second_actor: Node3D) -> bool:
	var world: World3D = get_viewport().world_3d if get_viewport() != null else null
	if world == null:
		return false
	var origin := first_actor.global_position + Vector3.UP * EYE_HEIGHT_METRES
	var target := second_actor.global_position + Vector3.UP * EYE_HEIGHT_METRES
	if origin.distance_squared_to(target) < 0.01:
		return true
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = _collision_rids(first_actor) + _collision_rids(second_actor)
	var hit: Dictionary = world.direct_space_state.intersect_ray(query)
	return hit.is_empty()


func _collision_rids(root: Node) -> Array[RID]:
	var result: Array[RID] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is CollisionObject3D:
			result.append((current as CollisionObject3D).get_rid())
		for child in current.get_children():
			if child is Node:
				stack.append(child)
	return result


func _canonical_companion_id(character_id: String) -> String:
	return String(CAMPAIGN_CONTENT.CANONICAL_IDS.get(character_id, character_id.trim_prefix("companion_")) )
