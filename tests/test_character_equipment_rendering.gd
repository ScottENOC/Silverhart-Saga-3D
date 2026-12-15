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
	# NPC allocation must only choose positively weighted catalogue styles. The
	# bikini styles are deliberately excluded from procedural NPC loadouts.
	for slot in ["underBottom", "underTop", "skirt"]:
		var equipped: Dictionary = state.equipped_item_data.get(slot, {})
		if equipped.is_empty():
			continue
		var style_id := String(equipped.get("garment_style_id", equipped.get("id", "")))
		var garment := GarmentCatalog.get_garment(style_id)
		assert(not garment.is_empty(), "NPC allocator equipped an unknown catalogue garment in %s" % slot)
		assert(float(garment.get("npc_weight", 0.0)) > 0.0, "NPC allocator must not equip a zero-weight catalogue garment in %s" % slot)
	# The allocator now owns an outer shirt in addition to the fitted female
	# underwear/skirt slots. Shoes remain outside this starting-loadout change.
	for slot in ["underBottom", "underTop", "skirt"]:
		var available := GarmentCatalog.get_garments_for_slot(slot, "female", "female")
		if not available.is_empty():
			assert(state.equipped_item_data.has(slot), "Registered female NPC should receive an installed fitted garment in %s" % slot)
	assert(state.equipped_item_data.has("shirt"), "Registered female NPC should receive an equipped starting shirt or dress")
	assert(not state.equipped_item_data.has("shoes"), "Starting clothing allocation must not invent shoes")

	var npc := {
		"id": state.id,
		"name": state.display_name,
		"body_variant": "female",
		"appearance": {"gender_presentation": "Feminine", "pronouns": "she/her"}
	}
	var actor := FACTORY_SCRIPT.create_settlement_actor(npc, Vector3.ZERO, state)
	assert(actor != null, "Settlement factory should create an actor from persistent character state")

	# Actor presentation is a read-only projection of CharacterState. In
	# particular, rebuilding an actor must not create or reroll saved clothing.
	var presentation_only_state := CharacterState.new("presentation_only_female", "Presentation Only", Vector2i(3, 1))
	presentation_only_state.gender_presentation = "Masculine"
	var presentation_only_npc := {
		"id": presentation_only_state.id,
		"name": presentation_only_state.display_name,
		"body_variant": "female",
		"appearance": {"gender_presentation": "Feminine", "pronouns": "she/her"}
	}
	var presentation_only_actor := FACTORY_SCRIPT.create_settlement_actor(presentation_only_npc, Vector3(3.0, 0.0, 0.0), presentation_only_state)
	assert(presentation_only_actor != null, "Presentation-only test actor should be created")
	assert(presentation_only_state.inventory.is_empty() and presentation_only_state.equipped_item_data.is_empty(), "Actor presentation must not allocate or mutate a fresh NPC clothing loadout")
	assert(presentation_only_state.gender_presentation == "Masculine", "Actor presentation must not overwrite persisted CharacterState identity")
	presentation_only_actor.free()
	var campaign_actor := FACTORY_SCRIPT.create_actor(
		presentation_only_state, Vector3(4.0, 0.0, 0.0), false, {}, {"params": {"gender": 0}}, "", ""
	)
	assert(campaign_actor != null, "Campaign actor factory should create a presentation from persistent state")
	assert(presentation_only_state.inventory.is_empty() and presentation_only_state.equipped_item_data.is_empty(), "Campaign actor construction must not allocate NPC clothing")
	campaign_actor.free()
	root.add_child(actor)

	# Starting-outfit prebakes intentionally contain geometry/skinning without
	# per-item materials. Both flat and per-region appearance data must render.
	var material_free_prebake := MeshInstance3D.new()
	material_free_prebake.name = "MaterialFreePrebakedGarment"
	material_free_prebake.mesh = BoxMesh.new()
	material_free_prebake.set_meta("garment_region", "body")
	root.add_child(material_free_prebake)
	var flat_changes := GarmentAppearance.apply_to(
		[material_free_prebake],
		{"colour": "#080808", "opacity": 0.9},
		false
	)
	assert(flat_changes == 1, "Material-free prebake should receive flat item appearance")
	var flat_material := material_free_prebake.get_active_material(0) as StandardMaterial3D
	assert(flat_material != null, "Material-free prebake should receive a StandardMaterial3D")
	assert(flat_material.albedo_color.is_equal_approx(Color("#080808", 0.9)), "Flat prebake colour and opacity were not applied")
	assert(flat_material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "Translucent flat prebake must enable alpha")

	var regional_prebake := MeshInstance3D.new()
	regional_prebake.mesh = BoxMesh.new()
	regional_prebake.set_meta("garment_region", "body")
	root.add_child(regional_prebake)
	var regional_changes := GarmentAppearance.apply_to(
		[regional_prebake],
		{"regions": {"body": {"colour": "#315A7D", "opacity": 0.65}}},
		false
	)
	assert(regional_changes == 1, "Material-free prebake should receive per-region appearance")
	var regional_material := regional_prebake.get_active_material(0) as StandardMaterial3D
	assert(regional_material != null and regional_material.albedo_color.is_equal_approx(Color("#315A7D", 0.65)), "Per-region prebake colour and opacity were not applied")
	assert(regional_material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "Translucent regional prebake must enable alpha")

	await process_frame
	var model := actor.get_node_or_null("CharacterModel") as AraCharacterActor
	assert(model != null, "Settlement NPC should use the shared Ara renderer")
	# Even if an authored body GLB contains a baked tunic surface, it must not
	# survive when clothing is governed by equipped inventory items.
	var baked_tunic := MeshInstance3D.new()
	baked_tunic.name = "Baked_Tunic"
	baked_tunic.mesh = BoxMesh.new()
	model.model_root.add_child(baked_tunic)
	model.apply_equipment_visuals(state.equipped_item_data)
	var baked_tunic_material := baked_tunic.get_active_material(0) as StandardMaterial3D
	assert(baked_tunic_material != null and is_zero_approx(baked_tunic_material.albedo_color.a), "Unequipped baked tunic must be hidden")
	var attachments: Dictionary = model.get("garment_attachments")
	for slot in ["underTop", "underBottom", "shirt", "pants", "skirt", "shoes"]:
		var item: Dictionary = state.equipped_item_data.get(slot, {})
		var visual := String(item.get("garment_visual", ""))
		var asset_path := GarmentCatalog.get_asset_path(visual, "female")
		if not asset_path.is_empty() and ResourceLoader.exists(asset_path):
			assert(attachments.has(visual), "Settlement actor ignored the equipped %s item" % slot)
			for mesh in attachments[visual]:
				assert(is_instance_valid(mesh) and mesh.visible, "Settlement actor did not display equipped %s item" % slot)

	var male_state := CharacterState.new("equipment_render_male", "Equipment Render Male", Vector2i(2, 1))
	male_state.gender_presentation = "Masculine"
	male_state.progression_mode = "npc"
	simulation.register_character(male_state)
	# Ordinary shirts/tunics are shared with male bodies; dresses and midriff
	# styles remain female-only. Shoes and underwear are not allocated here.
	assert(male_state.equipped_item_data.has("shirt"), "Supported male NPC should receive an ordinary starting shirt")
	var male_shirt_instance_id := String(male_state.equipped_item_data.get("shirt", {}).get("instance_id", ""))
	assert(not male_shirt_instance_id.is_empty(), "Male NPC starting shirt should have a stable inventory instance ID")
	var male_owns_shirt := false
	for inventory_item in male_state.inventory:
		if String(inventory_item.get("instance_id", "")) == male_shirt_instance_id:
			male_owns_shirt = true
			break
	assert(String(male_state.equipped_item_data.get("shirt", {}).get("instance_id", "")) == male_shirt_instance_id, "Male NPC shirt should remain equipped under the same persistent instance ID")
	assert(not male_owns_shirt, "Equipped shirt should not be duplicated in carried inventory")
	var male_visual := String(male_state.equipped_item_data.get("shirt", {}).get("garment_visual", ""))
	assert(male_visual in ["tunic", "long_tunic", "fatigue_shirt"], "Male NPC must not receive a dress or midriff shirt")
	assert(not male_state.equipped_item_data.has("shoes"), "Male starting clothing allocation must not invent shoes")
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
	for slot in ["underBottom", "shirt", "pants", "shoes"]:
		var item: Dictionary = male_state.equipped_item_data.get(slot, {})
		var visual := String(item.get("garment_visual", ""))
		var asset_path := GarmentCatalog.get_asset_path(visual, "male")
		if not asset_path.is_empty() and ResourceLoader.exists(asset_path):
			assert(male_attachments.has(visual), "Male settlement actor ignored the equipped %s item" % slot)
			for mesh in male_attachments[visual]:
				assert(is_instance_valid(mesh) and mesh.visible, "Male settlement actor did not display equipped %s item" % slot)

	# Unequipping and re-equipping must refresh the visible body through the
	# CharacterState equipment_changed signal for whichever fitted bottom style
	# the current catalogue allocated (currently bikini_bottom).
	var fitted_bottom: Dictionary = state.equipped_item_data.get("underBottom", {})
	if not fitted_bottom.is_empty():
		var bottom_instance := String(fitted_bottom.get("instance_id", ""))
		var bottom_visual := String(fitted_bottom.get("garment_visual", fitted_bottom.get("id", "")))
		assert(not bottom_instance.is_empty(), "NPC fitted bottom should have a persistent item instance ID")
		assert(state.unequip_equipment_slot("underBottom"), "Could not unequip NPC fitted bottom")
		await process_frame
		var refreshed: Dictionary = model.get("garment_attachments")
		if refreshed.has(bottom_visual):
			assert(not refreshed[bottom_visual][0].visible, "Unequipped fitted bottom remained visible on the actor")
		assert(state.equip_inventory_item(bottom_instance), "Could not re-equip NPC fitted bottom")
		await process_frame
		refreshed = model.get("garment_attachments")
		var bottom_asset := GarmentCatalog.get_asset_path(bottom_visual, "female")
		if not bottom_asset.is_empty() and ResourceLoader.exists(bottom_asset):
			assert(refreshed.has(bottom_visual) and refreshed[bottom_visual][0].visible, "Equipment-changed signal did not restore the equipped fitted bottom")
	# Male support is part of the fitting surface, so changing it must
	# invalidate every cached trouser/garment geometry signature.
	var signature_probe := AraCharacterActor.new()
	signature_probe.body_variant = "male"
	signature_probe.model_root = Node3D.new()
	signature_probe.model_root.set_meta(AraRuntimeMaleSupport.META, 0.0)
	var unsupported_signature := signature_probe._runtime_garment_geometry_signature("fatigue_pants", {})
	signature_probe.model_root.set_meta(AraRuntimeMaleSupport.META, 0.85)
	var supported_signature := signature_probe._runtime_garment_geometry_signature("fatigue_pants", {})
	assert(unsupported_signature != supported_signature, "Male support changes must invalidate prebaked garment geometry.")
	signature_probe.model_root.free()
	signature_probe.free()

	# The manifest records the NPC's actual body sliders, not just the source
	# GLB hash, so a changed height/weight profile cannot reuse stale fitted gear.
	var signature_params := {
		"gender": 0, "height": 0.42, "muscle": 0.5, "weight": 0.5,
		"proportions": 0.5, "breasts": 0.5, "legs": 0.5
	}
	model.apply_npc_parameters(signature_params)
	var first_body_signature := String(model.model_root.get_meta("ara_npc_body_appearance_signature", ""))
	signature_params["height"] = 0.68
	model.apply_npc_parameters(signature_params)
	var second_body_signature := String(model.model_root.get_meta("ara_npc_body_appearance_signature", ""))
	assert(not first_body_signature.is_empty() and first_body_signature != second_body_signature, "Changing authored NPC body sliders must invalidate starting-outfit prebakes.")

	print("CHARACTER_EQUIPMENT_RENDERING_TEST: PASS")
	actor.queue_free()
	male_actor.queue_free()
	quit(0)
