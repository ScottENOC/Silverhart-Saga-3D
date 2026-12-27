extends SceneTree

const SUPPORT = preload("res://tests/support/wren_body.gd")
const PREBAKED = preload("res://scripts/garments/ara_prebaked_starting_outfit.gd")
const GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")

const WREN_BODY := "res://art/characters/companions/wren.glb"
const WREN_PREBAKE_MANIFEST := "res://art/characters/ara_runtime/garments/prebaked/companion_wren_talbot/manifest.json"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var live: Dictionary = SUPPORT.create_live_wren(root)
	assert(live.get("ok", false), String(live.get("error", "live Wren setup failed")))
	var wearer: Node3D = live.wearer
	var manifest_value: Variant = JSON.parse_string(FileAccess.get_file_as_string(WREN_PREBAKE_MANIFEST))
	assert(manifest_value is Dictionary, "The shipped Wren starting-outfit manifest must load.")
	var manifest: Dictionary = manifest_value
	var geometry_signatures: Dictionary = {}
	var garment_manifest: Dictionary = manifest.get("garments", {})
	for garment_value in garment_manifest.keys():
		var garment_id := String(garment_value)
		geometry_signatures[garment_id] = String(garment_manifest[garment_id].get("geometry_signature", ""))

	# Use Wren only as a production fixture for the universal prebake loader.
	# The fitting architecture itself is keyed by garment IDs and layer metadata.
	var prebaked: Dictionary = PREBAKED.attach(
		wearer,
		WREN_BODY,
		"companion_wren_talbot",
		String(manifest.get("body_shape_signature", "")),
		geometry_signatures
	)
	assert(prebaked.get("ok", false), String(prebaked.get("error", "Wren starting-outfit prebake attach failed")))
	var prebaked_attachments: Dictionary = prebaked.get("attachments", {})
	for required_garment in ["bra", "fatigue_shirt", "trousers"]:
		assert(prebaked_attachments.has(required_garment) and not prebaked_attachments[required_garment].is_empty(), "The production prebake must include " + required_garment + ".")

	var fitting_ids: Array[String] = ["bra", "trousers", "fatigue_shirt"]
	var fitting_signatures: Dictionary = {}
	for fitting_id in fitting_ids:
		fitting_signatures[fitting_id] = String(geometry_signatures[fitting_id])
	var fitting_cache: Dictionary = {}
	var armour_result: Dictionary = GENERATOR.attach_equipped_garments(
		wearer,
		"female",
		{"leather_armor": {"material_id": "leather", "colour": "#80502F", "opacity": 1.0}},
		fitting_cache,
		fitting_ids,
		{"bra": 12, "trousers": 20, "fatigue_shirt": 30, "leather_armor": 50},
		fitting_signatures
	)
	assert(armour_result.get("ok", false), String(armour_result.get("error", "Layered armour generation failed")))
	var armour_attachments: Dictionary = armour_result.get("attachments", {})
	assert(armour_attachments.has("leather_armor") and not armour_attachments.leather_armor.is_empty(), "Generated leather armour must attach over the prebaked outfit.")
	var diagnostics: Dictionary = armour_result.get("diagnostics", {})
	assert(int(diagnostics.get("existing_fitting_triangles", 0)) > 0, "Actual prebaked clothing triangles must be inserted before outer armour generation.")
	var extracted: Dictionary = fitting_cache.get("extracted", {})
	var fitting_meshes: Array = extracted.get("fitting_meshes", [])
	var captured_ids: Dictionary = {}
	for fitting_mesh in fitting_meshes:
		captured_ids[String(fitting_mesh.get("garment_id", ""))] = true
	for required_garment in fitting_ids:
		assert(captured_ids.has(required_garment), "The extractor did not capture prebaked " + required_garment + " geometry.")
	var fitted_body: AraRuntimeBody = fitting_cache.get("body")
	assert(fitted_body != null and not fitted_body.layered_fit_triangles.is_empty(), "Prebaked outfit triangles must be in the cumulative fitting surface.")
	for armour_instance_value in armour_attachments.leather_armor:
		var armour_instance := armour_instance_value as MeshInstance3D
		assert(armour_instance != null and armour_instance.skin != null, "Every generated armour component must be skinned to the live wearer.")
	print("ARA_RUNTIME_PREBAKED_LAYERED_EQUIPMENT_OK surfaces=", fitting_meshes.size(), " triangles=", diagnostics.get("existing_fitting_triangles", 0))
	quit(0)
