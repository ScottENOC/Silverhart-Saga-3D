extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const BODY_PATH := "res://art/characters/ara_runtime/ara_person_body_anatomy.glb"
const MALE_BODY_PATH := "res://art/characters/ara_runtime/ara_person_male_body.glb"
const GARMENT_ROOT := "res://art/characters/ara_runtime/garments/"
const REQUIRED_GARMENTS := [
	# These are the standalone assets built by build-ara-female-equipment.yml.
	# Openwork lace/fishnet variants remain catalogue entries but are not
	# NPC/player candidates until their skinned runtime assets are generated.
	"bra", "briefs", "leather_armor"
]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(ResourceLoader.exists(BODY_PATH), "Missing female Ara base body")
	assert(ResourceLoader.exists(MALE_BODY_PATH), "Missing male Ara base body")

	var missing: Array[String] = []
	for garment_id in REQUIRED_GARMENTS:
		var path: String = GARMENT_ROOT + "female_" + garment_id + ".glb"
		if not ResourceLoader.exists(path):
			missing.append(path)
	if not missing.is_empty():
		push_error("Selected standalone Ara garment assets are missing: %s" % ", ".join(missing))
		quit(1)
		return

	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(actor)
	assert(actor.configure(BODY_PATH), "Could not configure female Ara base body")
	var braid_path := "res://art/characters/ara_runtime/hair/female_braid01.glb"
	assert(ResourceLoader.exists(braid_path), "Missing Ara female braid hairstyle")
	assert(actor.set_hairstyle(braid_path), "Could not bind Ara braid to the shared female body")
	assert(not actor.hair_instances.is_empty(), "Ara braid attached no skinned meshes")
	actor.apply_player_profile({"body_variant": "female"})

	var equipment: Dictionary = {}
	for garment_id in REQUIRED_GARMENTS:
		if garment_id == "leather_armor":
			equipment["armour"] = {"id": "light_armor"}
		else:
			equipment["garment_" + garment_id] = {
				"id": garment_id,
				"garment_visual": garment_id
			}
	actor.apply_equipment_visuals(equipment)
	await process_frame

	var attachments: Dictionary = actor.get("garment_attachments")
	for garment_id in REQUIRED_GARMENTS:
		assert(attachments.has(garment_id), "Selected garment did not attach: %s" % garment_id)
		var meshes: Array = attachments[garment_id]
		assert(not meshes.is_empty(), "Garment contains no mesh instances: %s" % garment_id)
		for mesh in meshes:
			assert(is_instance_valid(mesh) and mesh.visible, "Equipped garment is not visible: %s" % garment_id)

	# Legacy inventory names intentionally resolve to the approved lace defaults.
	actor.apply_equipment_visuals({
		"underTop": {"id": "bra", "garment_visual": "bra"},
		"underBottom": {"id": "briefs", "garment_visual": "briefs"}
	})
	await process_frame
	assert(attachments.has("bra"), "Legacy bra item did not resolve to ordinary Ara bra")
	assert(attachments.has("briefs"), "Legacy briefs item did not resolve to ordinary Ara briefs")
	for garment_id in attachments:
		for mesh in attachments[garment_id]:
			var expected_visible: bool = garment_id in ["bra", "briefs"]
			assert(mesh.visible == expected_visible, "Garment visibility did not follow equipment state: %s" % garment_id)

	# The Ara tunic is the first real outer-layer test: it must have a
	# female fit generated with a bra underneath, plus a male fit for the
	# same unisex shirt inventory item.
	var female_tunic_path := GarmentCatalog.get_asset_path("tunic", "female")
	var male_tunic_path := GarmentCatalog.get_asset_path("tunic", "male")
	assert(ResourceLoader.exists(female_tunic_path), "Missing female tunic fitted over Ara bra")
	assert(ResourceLoader.exists(male_tunic_path), "Missing male Ara tunic fit")
	var female_shirt_candidates := GarmentCatalog.get_garments_for_slot("shirt", "female", "female")
	var male_shirt_candidates := GarmentCatalog.get_garments_for_slot("shirt", "male", "male")
	assert(female_shirt_candidates.any(func(entry: Dictionary) -> bool: return String(entry.get("id", "")) == "tunic"),
		"Layered tunic should be an available female unisex shirt candidate")
	assert(male_shirt_candidates.any(func(entry: Dictionary) -> bool: return String(entry.get("id", "")) == "tunic"),
		"Male tunic should be an available male unisex shirt candidate")

	actor.apply_equipment_visuals({
		"underTop": {"id": "bra", "garment_visual": "bra"},
		"shirt": {"id": "tunic", "garment_visual": "tunic"}
	})
	await process_frame
	assert(attachments.has("bra") and attachments.has("tunic"),
		"Equipping a shirt must retain both the underwear and outer garment attachments")
	assert(attachments["bra"][0].visible and attachments["tunic"][0].visible,
		"Bra and layered tunic must both remain visible when worn together")

	# Foundation-garment fit deltas must propagate to both the body and the
	# outer shirt. Ara's GLB extractor preserves morph targets; verify that the
	# generated tunic retained the same breast-related targets as the body.
	var body_meshes: Array[MeshInstance3D] = []
	var tunic_meshes: Array[MeshInstance3D] = attachments["tunic"]
	_collect_meshes(actor.model_root, body_meshes)
	var tested_breast_morph := false
	for body_mesh in body_meshes:
		if body_mesh.mesh == null or bool(body_mesh.get_meta("ara_external_garment", false)):
			continue
		for shape_index in range(body_mesh.mesh.get_blend_shape_count()):
			var shape_name := String(body_mesh.mesh.get_blend_shape_name(shape_index))
			var normalized := shape_name.to_lower().replace("_", "").replace("-", "").replace(" ", "")
			if not (normalized.contains("breast") or normalized.contains("bust")):
				continue
			var tunic_mesh_for_shape: MeshInstance3D
			var tunic_shape_index := -1
			for tunic_mesh in tunic_meshes:
				if tunic_mesh.mesh == null:
					continue
				for candidate_index in range(tunic_mesh.mesh.get_blend_shape_count()):
					if String(tunic_mesh.mesh.get_blend_shape_name(candidate_index)) == shape_name:
						tunic_mesh_for_shape = tunic_mesh
						tunic_shape_index = candidate_index
						break
				if tunic_shape_index >= 0:
					break
			assert(tunic_shape_index >= 0,
				"Layered tunic must preserve foundation-garment morph target '%s'" % shape_name)
			var body_before := body_mesh.get_blend_shape_value(shape_index)
			var tunic_before := tunic_mesh_for_shape.get_blend_shape_value(tunic_shape_index)
			var bra_with_fit := {
				"id": "bra",
				"garment_visual": "bra",
				"garment_fit": {"body_morph_deltas": {normalized: 0.08}}
			}
			actor.apply_equipment_visuals({
				"underTop": bra_with_fit,
				"shirt": {"id": "tunic", "garment_visual": "tunic"}
			})
			await process_frame
			var body_delta := body_mesh.get_blend_shape_value(shape_index) - body_before
			var tunic_delta := tunic_mesh_for_shape.get_blend_shape_value(tunic_shape_index) - tunic_before
			assert(is_equal_approx(body_delta, 0.08),
				"Bra fit morph '%s' must deform the body" % shape_name)
			assert(is_equal_approx(tunic_delta, 0.08),
				"Bra fit morph '%s' must also deform the outer tunic" % shape_name)
			tested_breast_morph = true
			break
		if tested_breast_morph:
			break
	if not tested_breast_morph:
		push_warning("Ara body exposes no breast/bust morph target; layered garment morph propagation could not be exercised.")

	var male_actor := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(male_actor)
	assert(male_actor.configure(MALE_BODY_PATH), "Could not configure male Ara base body")
	male_actor.apply_player_profile({"body_variant": "male"})
	male_actor.apply_equipment_visuals({
		"underBottom": {"id": "briefs", "garment_visual": "briefs"},
		"shirt": {"id": "tunic", "garment_visual": "tunic"}
	})
	await process_frame
	var male_attachments: Dictionary = male_actor.get("garment_attachments")
	assert(male_attachments.has("briefs"), "Male NPC/player did not receive the body-variant briefs asset")
	assert(male_attachments["briefs"][0].visible, "Male briefs asset is not visible when equipped")
	assert(male_attachments.has("tunic") and male_attachments["tunic"][0].visible,
		"Male body must receive the unisex Ara tunic asset")

	actor.apply_equipment_visuals({
		"weapon": {"id": "sword"},
		"offhand": {"id": "wooden_shield"}
	})
	await process_frame
	var props: Dictionary = actor.get("equipment_attachments")
	assert(props.has("weapon"), "Sword did not attach to WeaponR")
	assert(props.has("offhand"), "Shield did not attach to WeaponL")

	print("ARA_RUNTIME_EQUIPMENT_TEST: PASS (female and male underwear, standalone garments, armour, sword and shield)")
	actor.queue_free()
	male_actor.queue_free()
	settlement_actor.queue_free()
	quit(0)

func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)


func _find_blend_shape(meshes: Array[MeshInstance3D], shape_name: String) -> int:
	for mesh in meshes:
		if mesh.mesh == null:
			continue
		for index in range(mesh.mesh.get_blend_shape_count()):
			if String(mesh.mesh.get_blend_shape_name(index)) == shape_name:
				return index
	return -1
