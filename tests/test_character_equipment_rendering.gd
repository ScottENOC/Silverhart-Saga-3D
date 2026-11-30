extends SceneTree

const FACTORY_SCRIPT = preload("res://scripts/presentation/campaign_character_actor_factory.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var simulation := WorldSimulation.new()
	var state := CharacterState.new("equipment_render_female", "Equipment Render Test", Vector2i(1, 1))
	state.gender_presentation = "Feminine"
	state.progression_mode = "npc"
	simulation.register_character(state)
	for slot in ["underTop", "underBottom", "shirt", "pants", "shoes"]:
		var item: Dictionary = state.equipped_item_data.get(slot, {})
		if not item.is_empty():
			assert(String(item.get("id", "")) in ["bikini_top", "bikini_bottom", "skirt"], "NPC allocator equipped unsupported clothing")

	var npc := {
		"id": state.id, "name": state.display_name, "body_variant": "female",
		"appearance": {"gender_presentation": "Feminine", "pronouns": "she/her"}
	}
	var actor := FACTORY_SCRIPT.create_settlement_actor(npc, Vector3.ZERO, state)
	assert(actor != null, "Settlement factory should create an actor from persistent character state")
	root.add_child(actor)
	await process_frame
	var model := actor.get_node_or_null("CharacterModel") as AraCharacterActor
	assert(model != null, "Settlement NPC should use the shared Ara renderer")
	var attachments: Dictionary = model.get("garment_attachments")
	for visual_id in attachments.keys():
		assert(String(visual_id) in ["bikini_top", "bikini_bottom", "skirt"], "Renderer created an unsupported garment attachment")
	assert(not model._is_known_garment_surface("body skin arm hand"), "Body surfaces must not be mistaken for garment surfaces")
	assert(not model._is_known_garment_surface("Skin"), "Skin material surfaces must remain visible")
	assert(model._is_known_garment_surface("Bikini_Top_Cups"), "Approved bikini surface labels should still be recognised")
	assert(model._is_known_garment_surface("Tunic"), "Baked unsupported clothing surfaces should still be hidden")

	var male_state := CharacterState.new("equipment_render_male", "Equipment Render Male", Vector2i(2, 1))
	male_state.gender_presentation = "Masculine"
	male_state.progression_mode = "npc"
	simulation.register_character(male_state)
	var male_npc := {
		"id": male_state.id, "name": male_state.display_name, "body_variant": "male",
		"appearance": {"gender_presentation": "Masculine", "pronouns": "he/him"}
	}
	var male_actor := FACTORY_SCRIPT.create_settlement_actor(male_npc, Vector3(2.0, 0.0, 0.0), male_state)
	assert(male_actor != null, "Settlement factory should create a male actor from persistent character state")
	root.add_child(male_actor)
	await process_frame
	var male_model := male_actor.get_node_or_null("CharacterModel") as AraCharacterActor
	assert(male_model != null, "Male settlement NPC should use the shared Ara renderer")
	assert(male_model._is_known_garment_surface("Bikini_Bottom"), "Approved bikini briefs surface should be recognised")

	# The shield prop is deliberately attached to the forearm socket rather than
	# the wrist/hand socket; the runtime rig must expose a usable forearm bone.
	var skeleton := model._find_skeleton(model.model_root)
	assert(skeleton != null, "Female NPC must expose a skeleton")
	var forearm_candidates := ["LeftForeArm", "ForeArm.L", "LeftLowerArm", "LowerArm.L", "mixamorig:LeftForeArm", "LeftArm"]
	var has_forearm := false
	for candidate in forearm_candidates:
		if skeleton.find_bone(candidate) >= 0:
			has_forearm = true
			break
	assert(has_forearm, "Ara rig must expose a left forearm bone for shield straps")

	print("CHARACTER_EQUIPMENT_RENDERING_TEST: PASS")
	actor.queue_free()
	male_actor.queue_free()
	quit(0)
