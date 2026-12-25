extends SceneTree


const WORLD_MAP_PANEL_SCRIPT = preload("res://scripts/ui/main_campaign_world_map.gd")


func _initialize() -> void:
	await process_frame
	await _test_world_map_developer_controls_are_debug_only()
	_test_combat_hud_presentation_and_actions()
	await _test_orbit_camera_zoom_inputs()
	_test_campaign_hud_composition_and_actions()
	_test_nearby_interaction_panel_presentation_and_signals()
	_test_dialogue_panel_presentation_and_choice_signal()
	_test_character_portrait_renderer()
	await _test_campaign_conversation_controller()
	await _test_ambient_dialogue_presenter()
	print("Campaign UI and character portrait tests passed.")
	quit()


func _test_world_map_developer_controls_are_debug_only() -> void:
	var panel := WORLD_MAP_PANEL_SCRIPT.new() as CanvasLayer
	root.add_child(panel)
	var debug_build := OS.has_feature("debug")
	assert(bool(panel.get("developer_teleport_enabled")) == debug_build)
	assert(
		(panel.get("location_selector") != null) == debug_build,
		"Location teleport selector must only be created in debug builds."
	)
	assert(panel.get("regional_map") == null, "Opening the HUD must not eagerly create the regional terrain presentation.")
	var map_viewport := panel.get("map_viewport") as SubViewport
	assert(map_viewport != null, "Campaign map panel must create its isolated 3D viewport.")
	assert(map_viewport.own_world_3d, "Campaign map presentation must not share the campaign's 3D world.")
	assert(map_viewport.size == Vector2i(1120, 700), "Regional map viewport must use its intended landscape render size.")
	assert(map_viewport.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
	assert(map_viewport.get_parent() is SubViewportContainer, "Regional map viewport must be displayed by a SubViewportContainer.")
	assert(not panel.visible, "Campaign map panel starts closed.")
	panel.toggle_panel()
	assert(panel.visible, "Campaign map panel can be opened.")
	panel.toggle_panel()
	assert(not panel.visible, "Campaign map panel can be closed again.")
	panel.queue_free()
	await process_frame


func _test_combat_hud_presentation_and_actions() -> void:
	var hud := CampaignCombatHud.new()
	root.add_child(hud)
	assert(not hud.visible)
	assert(hud.attack_button != null)
	assert(hud.end_turn_button != null)
	assert(hud.status_label != null)

	var attack_requested := [false]
	var end_turn_requested := [false]
	hud.attack_requested.connect(func(): attack_requested[0] = true)
	hud.end_turn_requested.connect(func(): end_turn_requested[0] = true)
	hud.attack_button.emit_signal("pressed")
	hud.end_turn_button.emit_signal("pressed")
	assert(attack_requested[0])
	assert(end_turn_requested[0])

	hud.present(true, false, false, "Not your turn.")
	assert(hud.visible)
	assert(hud.end_turn_button.disabled)
	assert(hud.attack_button.disabled)
	assert(hud.status_label.text == "Not your turn.")

	hud.present(true, true, true, "Ready.")
	assert(not hud.end_turn_button.disabled)
	assert(not hud.attack_button.disabled)
	assert(hud.status_label.text == "Ready.")
	hud.set_status_text("Attack resolved.")
	assert(hud.status_label.text == "Attack resolved.")

	hud.present(false, false, false, "")
	assert(not hud.visible)
	hud.free()


func _test_orbit_camera_zoom_inputs() -> void:
	var camera_rig := _create_camera_rig()
	root.add_child(camera_rig)
	await process_frame

	camera_rig.set_zoom(17.0)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	camera_rig._unhandled_input(wheel)
	assert(is_equal_approx(camera_rig.zoom_distance, 16.5), "Mouse wheel zooms the camera closer")

	var pinch := InputEventMagnifyGesture.new()
	pinch.factor = 1.25
	camera_rig._unhandled_input(pinch)
	assert(is_equal_approx(camera_rig.zoom_distance, 13.2), "Pinching outward zooms the camera closer")

	camera_rig.set_zoom(camera_rig.min_zoom - 10.0)
	assert(is_equal_approx(camera_rig.zoom_distance, camera_rig.min_zoom), "Camera zoom is clamped at its minimum")
	camera_rig.set_zoom(camera_rig.max_zoom + 10.0)
	assert(is_equal_approx(camera_rig.zoom_distance, camera_rig.max_zoom), "Camera zoom is clamped at its maximum")

	assert(InputMap.has_action("camera_zoom_modifier"), "Controller zoom has a modifier action")
	assert(InputMap.has_action("camera_zoom_in") and InputMap.has_action("camera_zoom_out"), "Controller zoom has directional actions")
	var modifier_found := false
	for input_event in InputMap.action_get_events("camera_zoom_modifier"):
		if input_event is InputEventJoypadButton and (input_event as InputEventJoypadButton).button_index == JOY_BUTTON_LEFT_SHOULDER:
			modifier_found = true
	assert(modifier_found, "Left shoulder is the default controller zoom modifier")
	var zoom_in_found := false
	var zoom_out_found := false
	for input_event in InputMap.action_get_events("camera_zoom_in"):
		if input_event is InputEventJoypadMotion and (input_event as InputEventJoypadMotion).axis == JOY_AXIS_RIGHT_Y and (input_event as InputEventJoypadMotion).axis_value < 0.0:
			zoom_in_found = true
	for input_event in InputMap.action_get_events("camera_zoom_out"):
		if input_event is InputEventJoypadMotion and (input_event as InputEventJoypadMotion).axis == JOY_AXIS_RIGHT_Y and (input_event as InputEventJoypadMotion).axis_value > 0.0:
			zoom_out_found = true
	assert(zoom_in_found and zoom_out_found, "Right-stick vertical movement provides both controller zoom directions")

	camera_rig.set_zoom(17.0)
	Input.action_press("camera_zoom_modifier")
	Input.action_press("camera_zoom_out", 0.8)
	camera_rig._process(0.1)
	assert(camera_rig.zoom_distance > 17.0, "Holding the controller modifier and moving the right stick zooms out")
	Input.action_release("camera_zoom_out")
	Input.action_release("camera_zoom_modifier")
	camera_rig.queue_free()
	await process_frame


func _create_camera_rig() -> OrbitCameraRig:
	var camera_rig := OrbitCameraRig.new()
	var pitch_pivot := Node3D.new()
	pitch_pivot.name = "PitchPivot"
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	pitch_pivot.add_child(camera)
	camera_rig.add_child(pitch_pivot)
	return camera_rig


func _test_campaign_hud_composition_and_actions() -> void:
	var simulation := WorldSimulation.new()
	var camera_rig := _create_camera_rig()
	root.add_child(simulation)
	root.add_child(camera_rig)
	var hud := CampaignHUD.new()
	root.add_child(hud)
	var configured := hud.configure(simulation, camera_rig, "player")
	assert(bool(configured.get("ok", false)))
	assert(hud.location_label != null)
	assert(hud.resource_status_label != null)
	assert(hud.combat_hud != null)
	assert(hud.dialogue_panel != null)
	assert(hud.nearby_interaction_panel != null)
	assert(hud.character_panel != null)
	assert(hud.initiative_timeline != null)
	assert(hud.save_load_menu != null)
	assert(hud.world_map_panel != null)
	assert(hud.reaction_prompt != null)

	for slider in hud.find_children("*", "HSlider", true, false):
		var ancestor := slider.get_parent()
		var owned_by_tailor_panel := false
		while ancestor != null and ancestor != hud:
			if ancestor is CampaignTailorPanel:
				owned_by_tailor_panel = true
				break
			ancestor = ancestor.get_parent()
		assert(owned_by_tailor_panel, "Campaign HUD must not create a standalone zoom slider; tailor opacity sliders are unrelated controls.")
	for child in hud.find_children("*", "Button", true, false):
		var button := child as Button
		assert(not button.tooltip_text in ["Zoom in", "Zoom out"], "Campaign HUD must not create permanent zoom buttons")

	var gather_requested := [false]
	var menu_selection := [-1]
	hud.gather_requested.connect(func(): gather_requested[0] = true)
	hud.menu_item_selected.connect(func(item_id: int): menu_selection[0] = item_id)
	hud.gather_button.emit_signal("pressed")
	hud.game_menu.id_pressed.emit(5)
	assert(gather_requested[0])
	assert(menu_selection[0] == 5)
	camera_rig.set_zoom(30.5)
	assert(is_equal_approx(camera_rig.zoom_distance, 30.5), "Camera zoom remains available without a HUD control")

	var duplicate := hud.configure(simulation, camera_rig, "player")
	assert(not bool(duplicate.get("ok", true)), "Campaign HUD must not construct duplicate control trees")
	hud.queue_free()
	camera_rig.queue_free()
	simulation.queue_free()
	await process_frame


func _test_dialogue_panel_presentation_and_choice_signal() -> void:
	var panel := CampaignDialoguePanel.new()
	root.add_child(panel)
	assert(not panel.visible)

	var selected_choice: Array[Dictionary] = []
	panel.choice_selected.connect(func(choice: Dictionary): selected_choice.append(choice))
	var choices: Array[Dictionary] = [
		{"id": "start:quest_intro", "label": "Hear the offer", "available": true},
		{"id": "locked", "label": "Not yet", "available": false, "unavailable_reason": "Requires a key."}
	]
	var portrait_image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	portrait_image.fill(Color("#b69b67"))
	var portrait_texture := ImageTexture.create_from_image(portrait_image)
	panel.present("Mara", "There is work to be done.", choices, portrait_texture)
	assert(panel.visible)
	assert(panel.speaker_text == "Mara")
	assert(panel.speaker_label.text == "Mara")
	assert(panel.body_label.text == "There is work to be done.")
	assert(panel.portrait_frame.visible)
	assert(panel.portrait_texture_rect.texture == portrait_texture)
	assert(panel.choices_box.get_child_count() == 2)

	var available_button := panel.choices_box.get_child(0) as Button
	var unavailable_button := panel.choices_box.get_child(1) as Button
	assert(not available_button.disabled)
	assert(unavailable_button.disabled)
	assert(unavailable_button.tooltip_text == "Requires a key.")
	available_button.emit_signal("pressed")
	assert(selected_choice.size() == 1 and selected_choice[0] == choices[0])

	panel.dismiss()
	assert(not panel.visible)
	assert(not panel.portrait_frame.visible)
	panel.free()


func _test_nearby_interaction_panel_presentation_and_signals() -> void:
	var panel := NearbyInteractionPanel.new()
	root.add_child(panel)
	assert(not panel.visible)
	assert(panel.content_box != null)

	var selected_person := [""]
	var selected_location := [""]
	panel.person_selected.connect(func(character_id: String): selected_person[0] = character_id)
	panel.location_selected.connect(func(site_id: String): selected_location[0] = site_id)

	var people: Array[Dictionary] = [
		{"id":"wren_talbot","name":"Wren Talbot","hostile":false},
		{"id":"old_mac","name":"Old Mac","hostile":true}
	]
	var locations: Array[Dictionary] = [
		{"id":"abandoned_house","name":"Abandoned roadside house"}
	]
	panel.present(people, locations)
	assert(panel.visible)
	assert(panel.content_box.get_child_count() == 5)
	assert((panel.content_box.get_child(0) as Label).text == "NEARBY PEOPLE")
	assert((panel.content_box.get_child(1) as Button).text == "Talk · Wren Talbot")
	assert((panel.content_box.get_child(2) as Button).text == "Engage · Old Mac")
	assert((panel.content_box.get_child(3) as Label).text == "NEARBY LOCATIONS")
	assert((panel.content_box.get_child(4) as Button).text == "Inspect · Abandoned roadside house")

	(panel.content_box.get_child(1) as Button).emit_signal("pressed")
	(panel.content_box.get_child(4) as Button).emit_signal("pressed")
	assert(selected_person[0] == "wren_talbot")
	assert(selected_location[0] == "abandoned_house")

	panel.present([], [])
	assert(not panel.visible)
	assert(panel.content_box.get_child_count() == 0)
	panel.free()


func _test_character_portrait_renderer() -> void:
	var source := Node3D.new()
	source.name = "PortraitTestSource"
	# Ara models face +Z in their asset space and are yaw-corrected to face -Z
	# by the shared actor wrapper. The portrait camera must therefore sit at -Z.
	source.rotation.y = PI
	# A translated actor must still be centred in the isolated portrait stage.
	source.position.x = 0.35
	var mesh := MeshInstance3D.new()
	var portrait_shape := BoxMesh.new()
	portrait_shape.size = Vector3(0.6, 1.8, 0.4)
	mesh.mesh = portrait_shape
	mesh.position.y = 0.9
	source.add_child(mesh)
	root.add_child(source)

	var renderer := CharacterPortraitRenderer.new()
	root.add_child(renderer)
	assert(renderer.configure(source), "Portrait renderer accepts a valid 3D model")
	assert(renderer.get_texture() != null, "Portrait renderer exposes its SubViewport texture")
	assert(renderer.get_facial_blend_shape_names().is_empty(), "Portrait renderer safely supports models without facial morphs")
	var portrait_forward := renderer._portrait_model.global_basis.z
	var camera_forward := -renderer._camera.global_basis.z
	assert(portrait_forward.dot(camera_forward) < -0.99, "Portrait camera must face the character from the model-front side")
	assert(renderer._camera.position.z < 0.0, "Portrait camera must sit in front of the shared Ara actor orientation")
	assert(absf(renderer._camera.position.z) < 2.0, "Portrait camera must be close enough for a head-and-shoulders crop")
	assert(is_equal_approx(renderer._camera.position.x, source.position.x), "Portrait camera must compensate for the actor's horizontal source offset")
	assert(renderer._camera.position.y > 0.9, "Portrait camera should use the slightly raised viewpoint")
	renderer.set_expression("smile")
	renderer.set_live(true)
	assert(renderer.is_live(), "Portrait renderer can enable live dialogue animation")
	renderer.set_live(false)
	assert(not renderer.is_live(), "Portrait renderer can pause outside dialogue")
	renderer.free()
	source.free()


func _test_campaign_conversation_controller() -> void:
	var panel := CampaignDialoguePanel.new()
	root.add_child(panel)
	var controller := CampaignConversationController.new()
	root.add_child(controller)
	assert(bool(controller.configure(panel).get("ok", false)))

	var portrait_image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	portrait_image.fill(Color("#b69b67"))
	var portrait_texture := ImageTexture.create_from_image(portrait_image)
	controller.portrait_resolver = func(_speaker_id: String) -> Texture2D:
		return portrait_texture

	var selected: Array[Dictionary] = []
	var finished: Array[Dictionary] = []
	var continuation_prompt: Array[Dictionary] = [{}]
	controller.choice_selected.connect(func(choice: Dictionary, id: String) -> void:
		selected.append({"choice": choice, "conversation_id": id})
	)
	controller.choice_resolver = func(choice: Dictionary) -> void:
		if String(choice.get("id", "")) == "ask_help":
			continuation_prompt[0] = {
				"speaker_id": "elder_marta",
				"speaker": "Elder Marta Wynfield",
				"text": "A small kindness would mean a great deal.",
				"choices": [
					{"id": "leave", "label": "End conversation.", "ends_conversation": true}
				]
			}
			controller.update_prompt(continuation_prompt[0])
	controller.conversation_finished.connect(func(id: String, reason: String) -> void:
		finished.append({"conversation_id": id, "reason": reason})
	)

	var player_prompt := {
		"speaker_id": "elder_marta",
		"speaker": "Elder Marta Wynfield",
		"context": "The old woman studies you over the rim of her spectacles.",
		"text": "Welcome, traveller. What brings you to Hollowmere?",
		"choices": [
			{"id": "ask_help", "label": "Ask whether the village needs help."},
			{"id": "leave", "label": "End conversation.", "ends_conversation": true}
		]
	}
	var started := controller.present_prompt(
		String(player_prompt["speaker"]),
		String(player_prompt["context"]),
		String(player_prompt["text"]),
		player_prompt["choices"],
		"neutral",
		"player"
	)
	assert(bool(started.get("ok", false)))
	assert(controller.session.active)
	assert(panel.visible)
	assert(panel.speaker_label.text == "Elder Marta Wynfield")
	assert(panel.body_label.text == player_prompt["context"] + "\n\n" + player_prompt["text"])
	assert(panel.portrait_frame.visible)
	assert(panel.portrait_texture_rect.texture == portrait_texture)
	assert(panel.choices_box.get_child_count() == 2)

	var ask_button := panel.choices_box.get_child(0) as Button
	ask_button.emit_signal("pressed")
	assert(selected.size() == 1)
	assert(String(selected[0]["choice"].get("id", "")) == "ask_help")
	assert(String(selected[0]["conversation_id"]) == "world_dialogue_000001")
	await process_frame
	assert(controller.session.active, "A domain-resolved choice keeps the conversation open")

	assert(String(continuation_prompt[0].get("text", "")) == "A small kindness would mean a great deal.")
	assert(panel.body_label.text.ends_with(continuation_prompt[0]["text"]), "The shared session accepts a domain-produced continuation during choice dispatch")

	var leave_button := panel.choices_box.get_child(0) as Button
	leave_button.emit_signal("pressed")
	assert(not controller.session.active)
	assert(not panel.visible)
	assert(finished.size() == 1)
	assert(String(finished[0]["conversation_id"]) == "world_dialogue_000001")

	var npc_prompt := {
		"speaker_id": "garrick_holt",
		"speaker": "Garrick Holt",
		"text": "You look like you could use a word.",
		"choices": [
			{"id": "ask", "label": "What is it?"},
			{"id": "not_now", "label": "Not now.", "ends_conversation": true}
		]
	}
	assert(bool(controller.start_conversation("garrick_checks_on_player", npc_prompt, "npc").get("ok", false)))
	assert(controller.session.initiation_source == "npc")
	assert(panel.visible, "NPC-initiated conversation uses the same panel path")
	assert(bool(controller.cancel_conversation().get("ok", false)))
	assert(not panel.visible)
	assert(finished.size() == 2)

	var fallback := controller.present_prompt("", "", "", [], "neutral", "player")
	assert(bool(fallback.get("ok", false)), "Empty legacy prompts receive a safe end-conversation choice")
	assert(panel.speaker_label.text == "Conversation")
	assert(panel.body_label.text == "What would you like to do?")
	await process_frame
	assert(panel.choices_box.get_child_count() == 1)
	(panel.choices_box.get_child(0) as Button).emit_signal("pressed")
	assert(not controller.session.active)
	assert(not panel.visible)

	controller.queue_free()
	panel.queue_free()
	await process_frame


func _test_ambient_dialogue_presenter() -> void:
	assert(is_equal_approx(CampaignAmbientDialoguePresenter.duration_for_text("Hi."), 2.0))
	assert(is_equal_approx(CampaignAmbientDialoguePresenter.duration_for_text("x".repeat(400)), 7.0))

	var presenter := CampaignAmbientDialoguePresenter.new()
	var actor := Node3D.new()
	root.add_child(presenter)
	root.add_child(actor)
	assert(not bool(presenter.present_line(null, "Hello").get("ok", true)))
	assert(not bool(presenter.present_line(actor, "   ").get("ok", true)))
	assert(not bool(presenter.present_line(actor, "Hello", 0.0).get("ok", true)))

	var result := presenter.present_line(actor, "The road is clear.", 0.15, 2.4)
	assert(bool(result.get("ok", false)))
	var bubble: Label3D = result.get("bubble") as Label3D
	assert(bubble != null and is_instance_valid(bubble))
	assert(bubble.get_parent() == actor, "Ambient speech must be attached to its speaker")
	assert(bubble.is_in_group("campaign_ambient_dialogue_bubble"))
	assert(bubble.billboard == BaseMaterial3D.BILLBOARD_ENABLED)
	assert(is_equal_approx(bubble.position.y, 2.4))
	var expiry := bubble.get_node_or_null("RealTimeExpiry") as Timer
	assert(expiry != null)
	assert(expiry.one_shot)
	assert(expiry.ignore_time_scale, "Ambient text must expire independently of game time scale")
	var previous_time_scale := Engine.time_scale
	Engine.time_scale = 0.05
	await create_timer(0.25, true, false, true).timeout
	Engine.time_scale = previous_time_scale
	await process_frame
	assert(not is_instance_valid(bubble), "Ambient bubble expires in real time even when gameplay is slowed")

	var second_actor := Node3D.new()
	root.add_child(second_actor)
	var exchange := await presenter.present_exchange(
		[
			{"speaker_id":"first","text":"The watch is quiet."},
			{"speaker_id":"second","text":"Then let us keep it that way."}
		],
		{"first":actor,"second":second_actor},
		0.08
	)
	assert(bool(exchange.get("ok", false)), "Multi-speaker banter remains a sequential ambient exchange")
	assert(exchange.get("lines_presented", []).size() == 2)
	var second_actor_has_bubble := false
	for child in second_actor.get_children():
		if child is Label3D and child.is_in_group("campaign_ambient_dialogue_bubble"):
			second_actor_has_bubble = true
	assert(second_actor_has_bubble)
	second_actor.queue_free()
	actor.queue_free()
	presenter.queue_free()
	await process_frame
