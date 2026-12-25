extends SceneTree

const SUPPORT = preload("res://tests/support/wren_body.gd")
const GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var live: Dictionary = SUPPORT.create_live_wren(root)
	assert(live.get("ok", false), String(live.get("error", "live Wren setup failed")))
	var wearer: Node3D = live.wearer
	var fitting_cache: Dictionary = {}

	# First create an ordinary inner garment using the production runtime path.
	# Its attached mesh carries the same stable garment metadata as a prebake.
	var shirt_result: Dictionary = GENERATOR.attach_equipped_garments(
		wearer,
		"female",
		{"fatigue_shirt": {"material_id": "cotton", "colour": "#171717", "opacity": 0.9}},
		fitting_cache
	)
	assert(shirt_result.get("ok", false), String(shirt_result.get("error", "Wren shirt generation failed")))
	var shirt_attachments: Dictionary = shirt_result.get("attachments", {})
	assert(shirt_attachments.has("fatigue_shirt") and not shirt_attachments.fatigue_shirt.is_empty(), "Wren must receive an attached inner shirt before armour fitting.")
	for shirt_instance_value in shirt_attachments.fatigue_shirt:
		var shirt_instance := shirt_instance_value as MeshInstance3D
		assert(shirt_instance != null and shirt_instance.get_meta("ara_runtime_garment", "") == "fatigue_shirt")
		# Mirror the external marker used by AraPrebakedStartingOutfit.attach.
		shirt_instance.set_meta("ara_external_garment", true)

	# Re-extract the wearer with the existing shirt explicitly selected as a
	# fitting layer, then build the outer leather armour over that shirt.
	var fitting_ids: Array[String] = ["fatigue_shirt"]
	var armour_result: Dictionary = GENERATOR.attach_equipped_garments(
		wearer,
		"female",
		{"leather_armor": {"material_id": "leather", "colour": "#80502F", "opacity": 1.0}},
		fitting_cache,
		fitting_ids,
		{"fatigue_shirt": 30, "leather_armor": 50}
	)
	assert(armour_result.get("ok", false), String(armour_result.get("error", "Wren layered armour generation failed")))
	var armour_attachments: Dictionary = armour_result.get("attachments", {})
	assert(armour_attachments.has("leather_armor") and not armour_attachments.leather_armor.is_empty(), "Wren must receive leather armour over the attached shirt.")
	var diagnostics: Dictionary = armour_result.get("diagnostics", {})
	assert(int(diagnostics.get("existing_fitting_triangles", 0)) > 0, "The generator must insert the existing shirt triangles before generating outer armour.")
	var extracted: Dictionary = fitting_cache.get("extracted", {})
	var fitting_meshes: Array = extracted.get("fitting_meshes", [])
	assert(not fitting_meshes.is_empty(), "The live extractor must capture the already attached shirt as a fitting surface.")
	assert(String(fitting_meshes[0].get("garment_id", "")) == "fatigue_shirt", "The captured fitting surface must retain its stable garment ID.")
	var fitted_body: AraRuntimeBody = fitting_cache.get("body")
	assert(fitted_body != null and not fitted_body.layered_fit_triangles.is_empty(), "The shirt's triangles must be present before outer armour collision correction.")
	for armour_instance_value in armour_attachments.leather_armor:
		var armour_instance := armour_instance_value as MeshInstance3D
		assert(armour_instance != null and armour_instance.skin != null and armour_instance.visible, "Every outer armour component must be visibly skinned to Wren.")
	print("ARA_RUNTIME_LAYERED_WREN_ARMOUR_OK shirt_surfaces=", fitting_meshes.size(), " fitting_triangles=", fitted_body.layered_fit_triangles.size())
	quit(0)
