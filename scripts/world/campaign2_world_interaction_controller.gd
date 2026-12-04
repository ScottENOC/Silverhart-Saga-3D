class_name Campaign2WorldInteractionController
extends Node
## Bridges physical world-object clicks to the active location runtime and the
## shared conversation controller. It owns input dispatch only; quest rules
## remain in CampaignLocalQuestDialogueService and quest content modules.

var simulation: WorldSimulation
var runtime_host: Campaign2MultiStoryRuntimeHost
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


func _unhandled_input(event: InputEvent) -> void:
	if simulation == null or runtime_host == null or conversation_controller == null:
		return
	if not event is InputEventMouseButton:
		return
	var mouse_event := event as InputEventMouseButton
	if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
		return
	if conversation_controller.session != null and conversation_controller.session.active:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var ray_origin := camera.project_ray_origin(mouse_event.position)
	var ray_end := ray_origin + camera.project_ray_normal(mouse_event.position) * 1000.0
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var collider: Object = hit.get("collider")
	if collider == null or not collider.has_meta("campaign2_tile_object_id"):
		return
	var object_id := String(collider.get_meta("campaign2_tile_object_id", ""))
	var object_label := String(collider.get_meta("campaign2_tile_object_label", "Document"))
	if object_id.is_empty():
		return
	interact_with_object(object_id, object_label)
	get_viewport().set_input_as_handled()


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
		"world_object",
		object_id
	)
	if not bool(prompt.get("ok", false)):
		push_warning("Could not present world-object interaction: %s" % prompt)
		return {"ok": false, "reason": "could_not_present_interaction", "detail": prompt}
	return result
