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

	# A second generated garment verifies equipment replacement.
	female.apply_equipment_visuals({
		"underTop": {"id": "bikini_top", "garment_visual": "bikini_top"}
	})
	await process_frame
	if not _assert_visible_skinned_attachments(female, ["bikini_top"], "Female alternate"):
		return

	var female_attachments: Dictionary = female.get("garment_attachments")
	female.apply_equipment_visuals({})
	await process_frame
	for garment_id in female_attachments:
		for mesh in female_attachments[garment_id]:
			if is_instance_valid(mesh) and not _require(not mesh.visible, "Unequipped female garment remained visible: %s" % garment_id):
				return

	# Exercise the same generated tunic on the generic male player body and
	# two authored male NPC bodies with different proportions. No per-character
	# generation branch or clothing GLB is permitted.
	var male_body_paths: Array[String] = [
		MALE_BODY,
		"res://art/characters/hollowmere/brother_alden.glb",
		"res://art/characters/hollowmere/ser_aldric_thorne.glb"
	]
	var male_actors: Array[AraCharacterActor] = []
	for index in range(male_body_paths.size()):
		var male := ACTOR_SCRIPT.new() as AraCharacterActor
		root.add_child(male)
		male.character_id = "ara_equipment_test_male_%d" % index
		if not _require(ResourceLoader.exists(male_body_paths[index]), "Missing male body fixture: %s" % male_body_paths[index]):
			return
		if not _require(male.configure(male_body_paths[index]), "Could not configure male Ara body: %s" % male_body_paths[index]):
			return
		male.apply_player_profile({"body_variant": "male"})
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
	print("ARA_RUNTIME_EQUIPMENT_TEST: PASS (supported generated clothing; male tunic and footwear excluded)")
	quit(0)
