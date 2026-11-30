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
	assert(String(state.equipped_item_data.get("underBottom", {}).get("garment_visual", "")) == "bikini_bottom", "NPC should use the accepted bikini bottom as its default")
	assert(String(state.equipped_item_data.get("underTop", {}).get("garment_visual", "")) == "bikini_top", "Female NPC should use the accepted bikini top as its default")
	for slot in ["underBottom", "underTop"]:
		assert(state.equipped_item_data.has(slot), "Registered female NPC should receive accepted underwear in %s" % slot)

	var npc := {
		"id": state.id,
		"name": state.display_name,
		"body_variant": "female",
		"appearance": {"gender_presentation": "Feminine", "pronouns": "she/her"}
	}
	var actor := FACTORY_SCRIPT.create_settlement_actor(npc, Vector3.ZERO, state)
	assert(actor != null, "Settlement factory should create an actor from persistent character state")
	root.add_child(actor)
	await process_frame
	var model := actor.get_node_or_null("CharacterModel") as AraCharacterActor
	assert(model != null, "Settlement NPC should use the shared Ara renderer")
	var attachments: Dictionary = model.get("garment_attachments")
	for slot in ["underTop", "underBottom"]:
		var item: Dictionary = state.equipped_item_data.get(slot, {})
		var visual := String(item.get("garment_visual", ""))
		assert(attachments.has(visual), "Settlement actor ignored the equipped %s item" % slot)
		for mesh in attachments[visual]:
			assert(is_instance_valid(mesh) and mesh.visible, "Settlement actor did not display equipped %s item" % slot)

	var male_state := CharacterState.new("equipment_render_male", "Equipment Render Male", Vector2i(2, 1))
	male_state.gender_presentation = "Masculine"
	male_state.progression_mode = "npc"
	simulation.register_character(male_state)
	assert(male_state.equipped_item_data.has("underBottom"), "Male NPC should receive the accepted fitted bottom")
	assert(String(male_state.equipped_item_data.underBottom.get("garment_visual", "")) == "bikini_bottom", "Male NPC should use the shared accepted bottom asset")
	var male_npc := {
		"id": male_state.id,
		"name": male_state.display_name,
		"body_variant": "male",
		"appearance": {"gender_presentation": "Masculine", "pronouns": "he/him"}
	}
	var male_actor := FACTORY_SCRIPT.create_settlement_actor(male_npc, Vector3(2.0, 0.0, 0.0), male_state)
	assert(male_actor != null, "Settlement factory should create a male actor from persistent character state")
	root.add_child(male_actor)
	await process_frame
	var male_model := male_actor.get_node_or_null("CharacterModel") as AraCharacterActor
	assert(male_model != null, "Male settlement NPC should use the shared Ara renderer")
	var male_attachments: Dictionary = male_model.get("garment_attachments")
	assert(male_attachments.has("bikini_bottom"), "Male actor should load the shared accepted bottom asset")
	for mesh in male_attachments["bikini_bottom"]:
		assert(is_instance_valid(mesh) and mesh.visible, "Male actor should display the accepted bottom asset")

	# Unequipping and re-equipping must refresh the visible body through the
	# CharacterState equipment_changed signal.
	var briefs: Dictionary = state.equipped_item_data.get("underBottom", {})
	var briefs_instance := String(briefs.get("instance_id", ""))
	assert(not briefs_instance.is_empty(), "NPC bikini briefs should have a persistent item instance ID")
	assert(state.unequip_equipment_slot("underBottom"), "Could not unequip NPC bikini briefs")
	await process_frame
	var refreshed: Dictionary = model.get("garment_attachments")
	assert(refreshed.has("bikini_bottom") and not refreshed["bikini_bottom"][0].visible, "Unequipped bikini briefs remained visible on the actor")
	assert(state.equip_inventory_item(briefs_instance), "Could not re-equip NPC bikini briefs")
	await process_frame
	refreshed = model.get("garment_attachments")
	assert(refreshed.has("bikini_bottom") and refreshed["bikini_bottom"][0].visible, "Equipment-changed signal did not restore the equipped bikini briefs")
	print("CHARACTER_EQUIPMENT_RENDERING_TEST: PASS")
	actor.queue_free()
	male_actor.queue_free()
	quit(0)
