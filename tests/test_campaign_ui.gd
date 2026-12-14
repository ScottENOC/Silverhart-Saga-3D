extends SceneTree


const WORLD_MAP_PANEL_SCRIPT = preload("res://scripts/ui/main_campaign_world_map.gd")


func _initialize() -> void:
	await process_frame
	print("[campaign-ui] START world map developer controls")
	await _test_world_map_developer_controls_are_debug_only()
	print("[campaign-ui] PASS world map developer controls")
	print("[campaign-ui] START combat HUD")
	_test_combat_hud_presentation_and_actions()
	print("[campaign-ui] PASS combat HUD")
	print("[campaign-ui] START campaign HUD composition")
	_test_campaign_hud_composition_and_actions()
	print("[campaign-ui] PASS campaign HUD composition")
	print("[campaign-ui] START nearby interaction panel")
	_test_nearby_interaction_panel_presentation_and_signals()
	print("[campaign-ui] PASS nearby interaction panel")
	print("[campaign-ui] START dialogue panel")
	_test_dialogue_panel_presentation_and_choice_signal()
	print("[campaign-ui] PASS dialogue panel")
	print("[campaign-ui] START character portrait renderer")
	await _test_character_portrait_renderer()
	print("[campaign-ui] PASS character portrait renderer")
	print("[campaign-ui] START conversation controller")
	_test_campaign_conversation_controller()
	print("[campaign-ui] PASS conversation controller")
	print("[campaign-ui] START ambient dialogue presenter")
	await _test_ambient_dialogue_presenter()
	print("[campaign-ui] PASS ambient dialogue presenter")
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

	var attack_requested: Array[bool] = []
	var end_turn_requested: Array[bool] = []
	hud.attack_requested.connect(func(): attack_requested.append(true))
	hud.end_turn_requested.connect(func(): end_turn_requested.append(true))
	hud.attack_button.emit_signal("pressed")
	hud.end_turn_button.emit_signal("pressed")
	assert(attack_requested.size() == 1)
	assert(end_turn_requested.size() == 1)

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


func _test_campaign_hud_composition_and_actions() -> void:
	var simulation := WorldSimulation.new()
	var camera_rig := OrbitCameraRig.new()
	var pitch_pivot := Node3D.new()
	pitch_pivot.name = "PitchPivot"
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	pitch_pivot.add_child(camera)
	camera_rig.add_child(pitch_pivot)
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

	var gather_requested: Array[bool] = []
	var menu_selections: Array[int] = []
	hud.gather_requested.connect(func(): gather_requested.append(true))
	hud.menu_item_selected.connect(func(item_id: int): menu_selections.append(item_id))
	hud.gather_button.emit_signal("pressed")
	hud.menu_item_selected.emit(5)
	assert(gather_requested.size() == 1)
	assert(menu_selections == [5])
	hud.set_zoom_value(31.5)
	assert(is_equal_approx(hud.zoom_slider.value, 31.5))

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

	var selected_choices: Array[Dictionary] = []
	panel.choice_selected.connect(func(choice: Dictionary): selected_choices.append(choice))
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
	assert(selected_choices.size() == 1)
	assert(selected_choices[0] == choices[0])

	panel.dismiss()
	assert(not panel.visible)
	assert(not panel.portrait_frame.visible)
	panel.free()


func _test_nearby_interaction_panel_presentation_and_signals() -> void:
	var panel := NearbyInteractionPanel.new()
	root.add_child(panel)
	assert(not panel.visible)
	assert(panel.content_box != null)

	var selected_people: Array[String] = []
	var selected_locations: Array[String] = []
	panel.person_selected.connect(func(character_id: String): selected_people.append(character_id))
	panel.location_selected.connect(func(site_id: String): selected_locations.append(site_id))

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
	assert(selected_people == ["wren_talbot"])
	assert(selected_locations == ["abandoned_house"])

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
	# Give the synthetic test mesh a persistent material resource. The headless
	# dummy renderer can otherwise query the portrait fallback material while
	# the duplicated mesh is being destroyed, producing a false CI engine error.
	portrait_shape.material = StandardMaterial3D.new()
	mesh.mesh = portrait_shape
	mesh.position.y = 0.9
	source.add_child(mesh)
	root.add_child(source)

	var renderer := CharacterPortraitRenderer.new()
	root.add_child(renderer)
	print("[campaign-ui][portrait] before configure")
	assert(renderer.configure(source), "Portrait renderer accepts a valid 3D model")
	print("[campaign-ui][portrait] configure complete")
	assert(renderer.get_texture() != null, "Portrait renderer exposes its SubViewport texture")
	assert(renderer.get_facial_blend_shape_names().is_empty(), "Portrait renderer safely supports models without facial morphs")
	var portrait_forward := renderer._portrait_model.global_basis.z
	var camera_forward := -renderer._camera.global_basis.z
	assert(portrait_forward.dot(camera_forward) < -0.99, "Portrait camera must face the character from the model-front side")
	assert(renderer._camera.position.z < 0.0, "Portrait camera must sit in front of the shared Ara actor orientation")
	assert(absf(renderer._camera.position.z) < 2.0, "Portrait camera must be close enough for a head-and-shoulders crop")
	assert(is_equal_approx(renderer._camera.position.x, source.position.x), "Portrait camera must compensate for the actor's horizontal source offset")
	assert(renderer._camera.position.y > 0.9, "Portrait camera should use the slightly raised viewpoint")
	print("[campaign-ui][portrait] assertions complete")
	renderer.set_expression("smile")
	print("[campaign-ui][portrait] expression complete")
	renderer.set_live(true)
	assert(renderer.is_live(), "Portrait renderer can enable live dialogue animation")
	renderer.set_live(false)
	assert(not renderer.is_live(), "Portrait renderer can pause outside dialogue")
	print("[campaign-ui][portrait] live toggles complete")
	# Headless CI may not emit frame_post_draw for an isolated SubViewport.
	# The renderer's configuration, texture, camera and live-update contract are
	# asserted above; don't block this SceneTree test on a GPU draw completion.
	# Stop rendering, detach the duplicated actor from the viewport world, and
	# let that actor be destroyed while the viewport is still alive. Destroying
	# the viewport and its live render-world resources in one recursive free()
	# can make Godot's dummy renderer query a surface after its material is gone.
	print("[campaign-ui][portrait-cleanup] begin")
	if renderer._viewport != null:
		renderer._viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	print("[campaign-ui][portrait-cleanup] viewport disabled")
	if renderer._portrait_model != null and is_instance_valid(renderer._portrait_model):
		if renderer._portrait_model.get_parent() != null:
			renderer._portrait_model.get_parent().remove_child(renderer._portrait_model)
		print("[campaign-ui][portrait-cleanup] model detached")
		renderer._portrait_model.queue_free()
		renderer._portrait_model = null
		print("[campaign-ui][portrait-cleanup] model queued for deletion")
	print("[campaign-ui][portrait-cleanup] awaiting deferred model deletion")
	await process_frame
	print("[campaign-ui][portrait-cleanup] deferred model deletion frame complete")
	source.free()
	print("[campaign-ui][portrait-cleanup] source freed")
	renderer.free()
	print("[campaign-ui][portrait-cleanup] renderer and viewport freed")
	await process_frame
	print("[campaign-ui][portrait-cleanup] final frame complete")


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
	var continuation_prompts: Array[Dictionary] = []
	controller.choice_selected.connect(func(choice: Dictionary, id: String) -> void:
		selected.append({"choice": choice, "conversation_id": id})
	)
	controller.choice_resolver = func(choice: Dictionary) -> void:
		if String(choice.get("id", "")) == "ask_help":
			continuation_prompts.append({
				"speaker_id": "elder_marta",
				"speaker": "Elder Marta Wynfield",
				"text": "A small kindness would mean a great deal.",
				"choices": [
					{"id": "leave", "label": "End conversation.", "ends_conversation": true}
				]
			})
			controller.update_prompt(continuation_prompts.back())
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
	assert(controller.session.active, "A domain-resolved choice keeps the conversation open")

	assert(not continuation_prompts.is_empty())
	var continuation_prompt: Dictionary = continuation_prompts.back()
	assert(String(continuation_prompt.get("text", "")) == "A small kindness would mean a great deal.")
	assert(panel.body_label.text.ends_with(continuation_prompt["text"]), "The shared session accepts a domain-produced continuation during choice dispatch")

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
