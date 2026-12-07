class_name Campaign2WorldInteractionController
extends Node3D
## Bridges physical world-object clicks to the active location runtime and the
## shared conversation controller. It owns input dispatch only; quest rules
## remain in CampaignLocalQuestDialogueService and quest content modules.

var simulation: WorldSimulation
var runtime_host: Campaign2MultiStoryRuntimeHost
const LOCAL_QUEST_DIALOGUE_SERVICE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")

var conversation_controller: CampaignConversationController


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
	var collider: Object = hit.get("collider")
	if collider == null:
		return false
	if collider.has_meta("campaign2_exploration_site_id"):
		var site_id := String(collider.get_meta("campaign2_exploration_site_id", ""))
		if site_id.is_empty():
			return false
		interact_with_exploration_site(site_id)
		return true
	if not collider.has_meta("campaign2_tile_object_id"):
		return false
	var object_id := String(collider.get_meta("campaign2_tile_object_id", ""))
	var object_label := String(collider.get_meta("campaign2_tile_object_label", "Document"))
	if object_id.is_empty():
		return false
	interact_with_object(object_id, object_label)
	return true

func interact_with_exploration_site(site_id: String) -> Dictionary:
	if simulation == null or conversation_controller == null:
		return {"ok": false, "reason": "controller_not_configured"}
	var dialogue := LOCAL_QUEST_DIALOGUE_SERVICE.dialogue_for_exploration_site(simulation, site_id)
	if dialogue.is_empty():
		return {"ok": false, "reason": "unsupported_exploration_site"}
	var prompt := conversation_controller.present_prompt(
		String(dialogue.get("speaker", "World Site")),
		"",
		String(dialogue.get("text", "")),
		dialogue.get("choices", []),
		"neutral",
		"player",
		"world_exploration_site:%s" % site_id
	)
	if not bool(prompt.get("ok", false)):
		push_warning("Could not present exploration-site interaction: %s" % prompt)
		return {"ok": false, "reason": "could_not_present_interaction", "detail": prompt}
	return {"ok": true, "dialogue": dialogue}


func interact_with_object(object_id: String, object_label: String = "Document") -> Dictionary:
	if simulation == null or runtime_host == null or conversation_controller == null:
		return {"ok": false, "reason": "controller_not_configured"}
	var runtime := runtime_host.get_active_runtime()
	if runtime == null:
		return {"ok": false, "reason": "no_active_multistory_location"}
	var result := runtime.interact_with_tile_object(simulation.player_character_id, object_id)
	var body := String(result.get("status_message", ""))
	if not bool(result.get("ok", false)):
		match String(result.get("reason", "")):
			"object_not_nearby":
				body = "You need to move closer before you can read this."
			"inventory_full":
				body = "Your inventory is full. You cannot take the evidence page."
			"unsupported_read_id":
				body = "There is nothing here that you can read yet."
			_:
				return result
	if body.is_empty():
		return result
	var prompt := conversation_controller.present_prompt(
		object_label,
		"",
		body,
		[{"id": "conversation_end", "label": "Close", "text": "", "ends_conversation": true}],
		"neutral",
		"player",
		object_id
	)
	if not bool(prompt.get("ok", false)):
		push_warning("Could not present world-object interaction: %s" % prompt)
		return {"ok": false, "reason": "could_not_present_interaction", "detail": prompt}
	return result
