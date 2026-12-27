extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const FEMALE_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const MALE_BODY := "res://art/characters/ara_runtime/ara_player_male_body.glb"

func _initialize() -> void:
	call_deferred("_run")


func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false


func _assert_visible_skinned_attachments(actor: AraCharacterActor, garment_ids: Array[String], label: String) -> bool:
	var attachments: Dictionary = actor.get("garment_attachments")
	for garment_id in garment_ids:
		if not _require(attachments.has(garment_id), "%s did not create the equipped runtime garment: %s" % [label, garment_id]):
			return false
		if not _require(not attachments[garment_id].is_empty(), "%s garment has no meshes: %s" % [label, garment_id]):
			return false
		for mesh in attachments[garment_id]:
			if not _require(is_instance_valid(mesh) and mesh.visible and mesh.skin != null, "%s garment is not visibly skinned: %s" % [label, garment_id]):
				return false
	return true


func _run() -> void:
	for path in [FEMALE_BODY, MALE_BODY]:
		if not _require(ResourceLoader.exists(path), "Missing Ara runtime body: %s" % path):
			return

	# Exercise the current generated / wearer-prebaked garment pipeline.
	# Do not require obsolete flat female_*.glb / male_*.glb exports,
	# legacy fatigue aliases, or footwear.
	var female := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(female)
	female.character_id = "ara_equipment_test_female"
	if not _require(female.configure(FEMALE_BODY), "Could not configure female Ara body"):
		return
	female.apply_player_profile({"body_variant": "female"})
	female.apply_equipment_visuals({
		"underTop": {"id": "bra", "garment_visual": "bra"},
		"underBottom": {"id": "briefs", "garment_visual": "briefs"},
		"shirt": {"id": "shirt", "garment_visual": "shirt"},
		"pants": {"id": "trousers", "garment_visual": "trousers"}
	})
	await process_frame
	if not _assert_visible_skinned_attachments(female, ["bra", "briefs", "shirt", "trousers"], "Female"):
		return

	# Generated lace and fishnet underwear must use the same runtime path and
	# cause dependent trousers/shirts to refit without replacing other layers.
	for underwear_visual in ["lace_briefs", "fishnet_briefs", "briefs"]:
		female.apply_equipment_visuals({
			"underTop": {"id": "bra", "garment_visual": "bra"},
			"underBottom": {"id": underwear_visual, "garment_visual": underwear_visual},
			"shirt": {"id": "shirt", "garment_visual": "shirt"},
			"pants": {"id": "trousers", "garment_visual": "trousers"}
		})
		await process_frame
		if not _assert_visible_skinned_attachments(female, ["bra", underwear_visual, "shirt", "trousers"], "Female underwear variant %s" % underwear_visual):
			return

	# Add leather armour after the starting clothing has already been attached.
	# The generator must extract those actual attached meshes and fit armour over
	# them, rather than replacing or hiding unrelated garments.
	var old_shirt_parts: Array = female.garment_attachments.get("shirt", []).duplicate()
	female.apply_equipment_visuals({
		"underTop": {"id": "bra", "garment_visual": "bra"},
		"underBottom": {"id": "briefs", "garment_visual": "briefs"},
		"shirt": {"id": "shirt", "garment_visual": "shirt", "garment_appearance": {"colour": "#111111", "material_id": "solid", "opacity": 0.9}},
		"pants": {"id": "trousers", "garment_visual": "trousers", "garment_appearance": {"colour": "#222222", "material_id": "solid", "opacity": 0.9}},
		"armour": {"id": "light_armor", "garment_visual": "leather_armor", "garment_appearance": {"material_id": "leather", "colour": "#80502F", "opacity": 1.0}}
	})
	await process_frame
	if not _assert_visible_skinned_attachments(female, ["bra", "briefs", "shirt", "trousers", "leather_armor"], "Female layered armour"):
		return
	var fitting_cache: Dictionary = female.get_meta("ara_runtime_garment_fitting_cache", {})
	var extracted: Dictionary = fitting_cache.get("extracted", {})
	var fitting_meshes: Array = extracted.get("fitting_meshes", [])
	var fitted_ids: Dictionary = {}
	for fitting_mesh in fitting_meshes:
		fitted_ids[String(fitting_mesh.get("garment_id", ""))] = true
	for required_id in ["bra", "briefs", "shirt", "trousers"]:
		if not _require(fitted_ids.has(required_id), "Existing equipped garment was not included in the outer fitting surface: %s" % required_id):
			return
	var shirt_material := female.garment_attachments["shirt"][0].get_active_material(0) as BaseMaterial3D
	var trousers_material := female.garment_attachments["trousers"][0].get_active_material(0) as BaseMaterial3D
	if not _require(shirt_material != null and is_equal_approx(shirt_material.albedo_color.a, 0.9), "Shirt opacity must survive layered rendering."):
		return
	if not _require(trousers_material != null and is_equal_approx(trousers_material.albedo_color.a, 0.9), "Trousers opacity must survive layered rendering."):
		return
	var armour_material := female.garment_attachments["leather_armor"][0].get_active_material(0) as BaseMaterial3D
	if not _require(shirt_material.render_priority == 30 and trousers_material.render_priority == 25, "Clothing materials must retain catalogue render priorities after appearance overrides."):
		return
	if not _require(armour_material != null and armour_material.render_priority == 50, "Leather armour must render above the clothing layer priorities."):
		return

	# Replace only the shirt. Its old mesh must hide, the new tunic must attach,
	# and outer armour must be refitted over the replacement.
	female.apply_equipment_visuals({
		"underTop": {"id": "bra", "garment_visual": "bra"},
		"underBottom": {"id": "briefs", "garment_visual": "briefs"},
		"shirt": {"id": "tunic", "garment_visual": "tunic"},
		"pants": {"id": "trousers", "garment_visual": "trousers"},
		"armour": {"id": "light_armor", "garment_visual": "leather_armor"}
	})
	await process_frame
	if not _assert_visible_skinned_attachments(female, ["bra", "briefs", "tunic", "trousers", "leather_armor"], "Female replaced shirt"):
		return
	for old_part in old_shirt_parts:
		if is_instance_valid(old_part) and not _require(not old_part.visible, "Replaced shirt remained visible beside the tunic."):
			return

	# Unequip only underwear bottoms. Other clothing and armour must remain.
	female.apply_equipment_visuals({
		"underTop": {"id": "bra", "garment_visual": "bra"},
		"shirt": {"id": "tunic", "garment_visual": "tunic"},
		"pants": {"id": "trousers", "garment_visual": "trousers"},
		"armour": {"id": "light_armor", "garment_visual": "leather_armor"}
	})
	await process_frame
	if not _require(not female.garment_attachments["briefs"][0].visible, "Unequipping briefs must hide only the briefs layer."):
		return
	if not _assert_visible_skinned_attachments(female, ["bra", "tunic", "trousers", "leather_armor"], "Female after individual unequip"):
		return

	# Replace only the upper-underwear item while keeping unrelated clothing
	# and armour equipped.
	var old_bra_parts: Array = female.garment_attachments.get("bra", []).duplicate()
	female.apply_equipment_visuals({
		"underTop": {"id": "bikini_top", "garment_visual": "bikini_top"},
		"shirt": {"id": "tunic", "garment_visual": "tunic"},
		"pants": {"id": "trousers", "garment_visual": "trousers"},
		"armour": {"id": "light_armor", "garment_visual": "leather_armor"}
	})
	await process_frame
	if not _assert_visible_skinned_attachments(female, ["bikini_top", "tunic", "trousers", "leather_armor"], "Female upper-underwear replacement"):
		return
	for old_part in old_bra_parts:
		if is_instance_valid(old_part) and not _require(not old_part.visible, "Replaced bra remained visible beside the bikini top."):
			return

	# Replace the lower-body garment independently as well.
	var old_trousers_parts: Array = female.garment_attachments.get("trousers", []).duplicate()
	female.apply_equipment_visuals({
		"underTop": {"id": "bikini_top", "garment_visual": "bikini_top"},
		"shirt": {"id": "tunic", "garment_visual": "tunic"},
		"pants": {"id": "shorts", "garment_visual": "shorts"},
		"armour": {"id": "light_armor", "garment_visual": "leather_armor"}
	})
	await process_frame
	if not _assert_visible_skinned_attachments(female, ["bikini_top", "tunic", "shorts", "leather_armor"], "Female lower-body replacement"):
		return
	for old_part in old_trousers_parts:
		if is_instance_valid(old_part) and not _require(not old_part.visible, "Replaced trousers remained visible beside shorts."):
			return

	var female_attachments: Dictionary = female.get("garment_attachments")
	female.apply_equipment_visuals({})
	await process_frame
	for garment_id in female_attachments:
		for mesh in female_attachments[garment_id]:
			if is_instance_valid(mesh) and not _require(not mesh.visible, "Unequipped female garment remained visible: %s" % garment_id):
				return

	# Exercise the same generated tunic on the generic male player body and
	# three authored male NPC bodies with different proportions, including the
	# high-mass Warlord Grukk body. No per-character generation branch or
	# clothing GLB is permitted.
	var male_body_paths: Array[String] = [
		MALE_BODY,
		"res://art/characters/hollowmere/brother_alden.glb",
		"res://art/characters/hollowmere/ser_aldric_thorne.glb",
		"res://art/characters/hollowmere/warlord_grukk_ironhide.glb"
	]
	var male_actors: Array[AraCharacterActor] = []
	for index in range(male_body_paths.size()):
		var male := ACTOR_SCRIPT.new() as AraCharacterActor
		root.add_child(male)
		male.character_id = "player" if index == 0 else "ara_equipment_test_male_%d" % index
		if not _require(ResourceLoader.exists(male_body_paths[index]), "Missing male body fixture: %s" % male_body_paths[index]):
			return
		if not _require(male.configure(male_body_paths[index]), "Could not configure male Ara body: %s" % male_body_paths[index]):
			return
		if index == 0:
			male.apply_player_profile({"body_variant": "male"})
		else:
			male.body_variant = "male"
		male.apply_equipment_visuals({
			"underBottom": {"id": "briefs", "garment_visual": "briefs"},
			"shirt": {"id": "tunic", "garment_visual": "tunic"},
			"pants": {"id": "trousers", "garment_visual": "trousers"}
		})
		await process_frame
		if not _assert_visible_skinned_attachments(male, ["briefs", "tunic", "trousers"], "Male body %d" % index):
			return
		male_actors.append(male)

	female.queue_free()
	for male in male_actors:
		male.queue_free()
	await process_frame
	print("ARA_RUNTIME_EQUIPMENT_TEST: PASS (generated clothing, multi-body male tunics, layered equipment; footwear excluded)")
	quit(0)
