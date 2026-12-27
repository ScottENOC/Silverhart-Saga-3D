extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const FEMALE_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"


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
	if not _require(ResourceLoader.exists(FEMALE_BODY), "Missing Ara runtime female body: %s" % FEMALE_BODY):
		return
	var female := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(female)
	female.character_id = "ara_equipment_test_female"
	if not _require(female.configure(FEMALE_BODY), "Could not configure female Ara body"):
		return
	female.apply_player_profile({"body_variant": "female"})
	female.apply_equipment_visuals({
		"underTop": {"id": "bra", "garment_visual": "bra"},
		"underBottom": {"id": "briefs", "garment_visual": "briefs"},
		"shirt": {"id": "shirt", "garment_visual": "shirt", "garment_appearance": {"colour": "#111111", "material_id": "solid", "opacity": 0.9}},
		"pants": {"id": "trousers", "garment_visual": "trousers", "garment_appearance": {"colour": "#222222", "material_id": "solid", "opacity": 0.9}}
	})
	await process_frame
	if not _assert_visible_skinned_attachments(female, ["bra", "briefs", "shirt", "trousers"], "Female base outfit"):
		return

	# Add armour after the base layers already exist. The generator must extract
	# those actual attached meshes and fit the new outer layer over them.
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
	var armour_material := female.garment_attachments["leather_armor"][0].get_active_material(0) as BaseMaterial3D
	if not _require(shirt_material != null and is_equal_approx(shirt_material.albedo_color.a, 0.9), "Shirt opacity must survive layered rendering."):
		return
	if not _require(trousers_material != null and is_equal_approx(trousers_material.albedo_color.a, 0.9), "Trousers opacity must survive layered rendering."):
		return
	if not _require(shirt_material.render_priority == 30 and trousers_material.render_priority == 25, "Clothing materials must retain catalogue render priorities after appearance overrides."):
		return
	if not _require(armour_material != null and armour_material.render_priority == 50, "Leather armour must render above the clothing layer priorities."):
		return

	female.queue_free()
	await process_frame
	print("ARA_RUNTIME_FEMALE_LAYERED_EQUIPMENT_TEST: PASS")
	quit(0)
