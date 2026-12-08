class_name Campaign2WorldInteractionController
extends Node3D
## Bridges physical world-object clicks to the active location runtime and the
## shared conversation controller. It owns input dispatch only; quest rules
## remain in CampaignLocalQuestDialogueService and quest content modules.

const LOCAL_QUEST_DIALOGUE_SERVICE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const MILLBROOK_DRAGON_CONTENT = preload("res://scripts/simulation/millbrook_dragon_content.gd")
const CHARACTER_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const CHARACTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const UNICORN_TRACKING_SERVICE = preload("res://scripts/simulation/unicorn_tracking_service.gd")
const DRUID_GROVE_QUEST_CONTENT = preload("res://scripts/simulation/druid_grove_quest_content.gd")

var simulation: WorldSimulation
var runtime_host: Campaign2MultiStoryRuntimeHost
var conversation_controller: CampaignConversationController
var character_registry: Campaign2CharacterDefinitionRegistry
var last_interaction_result: Dictionary = {}
var last_interaction_object_id: String = ""
var last_interaction_collider_name: String = ""


func configure(
	campaign_simulation: WorldSimulation,
	host: Campaign2MultiStoryRuntimeHost,
	conversation: CampaignConversationController
) -> Dictionary:
	if campaign_simulation == null or host == null or conversation == null:
		return {"ok": false, "reason": "missing_interaction_dependency"}
	simulation = campaign_simulation
	runtime_host = host
	conversation_controller = conversation
	character_registry = CHARACTER_REGISTRY_SCRIPT.new() as Campaign2CharacterDefinitionRegistry
	return {"ok": true}


func handle_screen_click(screen_position: Vector2) -> bool:
	if simulation == null or runtime_host == null or conversation_controller == null:
		return false
	if conversation_controller.session != null and conversation_controller.session.active:
		return true
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return false
	var ray_origin := camera.project_ray_origin(screen_position)
	var ray_end := ray_origin + camera.project_ray_normal(screen_position) * 1000.0
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var collider := hit.get("collider") as Node
	if collider == null:
		return false
	last_interaction_collider_name = collider.name
	var character_id := _character_actor_id_from_collider(collider)
	if not character_id.is_empty():
		last_interaction_object_id = character_id
		last_interaction_result = interact_with_character(character_id)
		return true
	if not collider.has_meta("campaign2_tile_object_id"):
		return false
	var object_id := String(collider.get_meta("campaign2_tile_object_id", ""))
	last_interaction_object_id = object_id
	var object_label := String(collider.get_meta("campaign2_tile_object_label", "Document"))
	if object_id.is_empty():
		return false
	var site_node := collider.get_parent() as Node3D
	var site_hex: Vector2i = collider.get_meta("campaign2_world_site_hex", Vector2i.ZERO)
	var interaction_metadata := {
		"track_direction": collider.get_meta("campaign2_unicorn_track_direction", Vector2i.ZERO),
		"track_segment_index": int(collider.get_meta("campaign2_unicorn_track_segment_index", -1))
	}
	last_interaction_result = interact_with_object(object_id, object_label, site_node, site_hex, interaction_metadata)
	return true

func interact_with_character(character_id: String) -> Dictionary:
	if simulation == null or conversation_controller == null:
		return {"ok": false, "reason": "controller_not_configured"}
	var state := simulation.get_character(character_id)
	if state == null or not state.alive:
		return {"ok": false, "reason": "character_unavailable"}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"ok": false, "reason": "player_unavailable"}
	var dialogue: Dictionary = {}
	if character_id == "elder_nessa_wren":
		dialogue = DRUID_GROVE_QUEST_CONTENT.dialogue_for_nessa(simulation)
	elif character_id == "wild_unicorn":
		dialogue = DRUID_GROVE_QUEST_CONTENT.dialogue_for_unicorn(simulation)
	else:
		return {"ok": false, "reason": "unsupported_character_interaction"}
	if dialogue.is_empty():
		return {"ok": false, "reason": "dialogue_unavailable"}
	var body := String(dialogue.get("text", ""))
	var choices: Array = dialogue.get("choices", [])
	if not simulation.is_character_within_hex_range(player.id, state.axial, 1):
		body = "You need to move closer before you can speak with %s." % String(dialogue.get("speaker", state.display_name))
		choices = [{"id": "conversation_end", "label": "Understood.", "ends_conversation": true}]
	var prompt := conversation_controller.present_prompt(
		String(dialogue.get("speaker", state.display_name)),
		"",
		body,
		choices,
		"neutral",
		"player",
		character_id
	)
	if not bool(prompt.get("ok", false)):
		return {"ok": false, "reason": "could_not_present_character_dialogue", "detail": prompt}
	return {"ok": true, "character_id": character_id, "dialogue": dialogue}


func _character_actor_id_from_collider(collider: Node) -> String:
	var current := collider
	while current != null:
		if current.has_meta("campaign2_character_actor_id"):
			return String(current.get_meta("campaign2_character_actor_id", ""))
		current = current.get_parent()
	return ""


func interact_with_object(
	object_id: String,
	object_label: String = "Document",
	site_node: Node3D = null,
	site_hex: Vector2i = Vector2i.ZERO,
	interaction_metadata: Dictionary = {}
) -> Dictionary:
	if simulation == null or runtime_host == null or conversation_controller == null:
		return {"ok": false, "reason": "controller_not_configured"}
	var result: Dictionary = {}
	if object_id == "unicorn_hoofprint":
		var player := simulation.get_character(simulation.player_character_id)
		var nature_rank := UNICORN_TRACKING_SERVICE.nature_rank_for_character(player)
		if nature_rank <= 0:
			return {"ok": false, "reason": "track_not_visible"}
		var unicorn := simulation.get_character("wild_unicorn")
		var waypoint_index := UNICORN_TRACKING_SERVICE.nearest_waypoint_index(unicorn.axial) if unicorn != null else -1
		var detail := UNICORN_TRACKING_SERVICE.track_detail(
			interaction_metadata.get("track_direction", Vector2i.ZERO),
			int(interaction_metadata.get("track_segment_index", 0)),
			waypoint_index,
			nature_rank
		)
		result = {"ok": true, "speaker": "Hoofprints", "text": String(detail.get("text", ""))}
	elif object_id == "vampire_grave":
		result = LOCAL_QUEST_DIALOGUE_SERVICE.read_vampire_grave(simulation, site_hex)
	elif object_id == "ashveil_lair":
		if character_registry == null:
			character_registry = CHARACTER_REGISTRY_SCRIPT.new() as Campaign2CharacterDefinitionRegistry
		result = MILLBROOK_DRAGON_CONTENT.ensure_ashveil(simulation, character_registry, site_hex)
		if bool(result.get("ok", false)) and not bool(result.get("already_defeated", false)):
			var dragon_state := result.get("state") as CharacterState
			var dragon_profile: Dictionary = result.get("profile", {})
			if dragon_state != null and dragon_state.alive and site_node != null:
				var actor_already_present := false
				for child in site_node.get_children():
					if child.has_meta("campaign2_npc_id") and String(child.get_meta("campaign2_npc_id", "")) == dragon_state.id:
						actor_already_present = true
						break
				if not actor_already_present:
					var site_radius := float(site_node.get_meta("campaign2_world_site_hex_radius", HexGrid.DEFAULT_RADIUS_M))
					var local_position := HexGrid.axial_to_world(dragon_state.axial - site_hex, site_radius, 0.1)
					var actor := CHARACTER_ACTOR_FACTORY.create_settlement_actor(dragon_profile, local_position, dragon_state)
					if actor != null:
						site_node.add_child(actor)
			elif dragon_state != null and dragon_state.alive and site_node == null:
				return {"ok":false,"reason":"missing_world_site_presentation"}
	else:
		var runtime := runtime_host.get_active_runtime()
		if runtime == null:
			return {"ok": false, "reason": "no_active_multistory_location"}
		result = runtime.interact_with_tile_object(simulation.player_character_id, object_id)
	var body := String(result.get("text", result.get("status_message", "")))
	var prompt_speaker := String(result.get("speaker", object_label))
	var prompt_choices: Array = result.get("choices", [
		{"id": "conversation_end", "label": "Close", "text": "", "ends_conversation": true}
	])
	if not bool(result.get("ok", false)):
		match String(result.get("reason", "")):
			"object_not_nearby":
				body = "You need to move closer before you can interact with this."
			"inventory_full":
				body = "Your inventory is full. You cannot take the evidence page."
			"unsupported_read_id":
				body = "There is nothing here that you can read yet."
			"quest_not_active":
				body = String(result.get("status_message", "There is no active assignment for these records."))
			"evidence_item_unavailable":
				body = "Your inventory cannot accept the evidence item."
			"dragon_template_missing":
				body = "The lair is present, but the dragon's encounter profile is unavailable."
			"no_free_spawn_hex":
				body = "There is no safe space for the dragon to emerge from the lair."
			_:
				return result
	if body.is_empty():
		return result
	var prompt := conversation_controller.present_prompt(
		prompt_speaker,
		"",
		body,
		prompt_choices,
		"neutral",
		"player",
		object_id
	)
	if not bool(prompt.get("ok", false)):
		push_warning("Could not present world-object interaction: %s" % prompt)
		return {"ok": false, "reason": "could_not_present_interaction", "detail": prompt}
	return result
