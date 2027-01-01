extends SceneTree

const ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const PLAYER_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const GARMENT_ROOT := "res://art/characters/ara_runtime/garments/characters/"

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var briefs := GarmentCatalog.get_garment("briefs")
	assert(not briefs.is_empty(), "Canonical briefs catalogue entry is required")
	assert(String(briefs.get("garment_visual", "")) == "briefs", "Canonical briefs must route to the shared runtime visual")
	var brief_regions: Array = briefs.get("regions", [])
	for required_region in ["front", "back", "gusset", "waistband"]:
		assert(brief_regions.has(required_region), "Canonical briefs must declare the %s component" % required_region)

	await _verify_character("Generic female player", PLAYER_BODY, "player")
	var profile_file := FileAccess.open("res://art/characters/hollowmere/profiles.json", FileAccess.READ)
	assert(profile_file != null, "Hollowmere profiles are required for fitted briefs coverage")
	var data: Dictionary = JSON.parse_string(profile_file.get_as_text())
	for profile_value in data.get("characters", []):
		if not profile_value is Dictionary:
			continue
		var profile: Dictionary = profile_value
		var params: Dictionary = profile.get("params", {})
		if int(params.get("gender", 1)) != 0 or String(profile.get("game_id", "")) == "player":
			continue
		var model_name := String(profile.get("model", ""))
		var key := String(profile.get("game_id", profile.get("id", model_name.get_file().get_basename()))).to_lower().replace("-", "_")
		var body_path := "res://art/characters/hollowmere/" + model_name
		match String(profile.get("id", "")):
			"wren_talbot":
				key = "companion_wren_talbot"
				body_path = "res://art/characters/companions/wren.glb"
			"reyna_fletcher":
				key = "companion_reyna_fletcher"
				body_path = "res://art/characters/companions/reyna.glb"
			"mirabel_quill":
				key = "companion_mirabel_quill"
				body_path = "res://art/characters/companions/mirabel.glb"
		await _verify_character(String(profile.get("name", key)), body_path, key)

	await _verify_character("Dagna Stoneward", "res://art/characters/companions/dagna.glb", "companion_dagna")
	await _verify_briefs_visual_aliases()
	print("FEMALE_CHARACTER_BRIEFS_RUNTIME_FITS_TEST: PASS")
	quit(0)


func _verify_character(display_name: String, body_path: String, character_key: String) -> void:
	assert(ResourceLoader.exists(body_path), "%s accepted body is missing: %s" % [display_name, body_path])
	var manifest_path := GARMENT_ROOT + character_key + "/fit-manifest.json"
	assert(FileAccess.file_exists(manifest_path), "%s briefs fit manifest is missing" % display_name)
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	var briefs_entry: Dictionary = manifest.get("garments", {}).get("briefs", {})
	assert(String(briefs_entry.get("status", "")) == "built", "%s briefs fit manifest is not marked built" % display_name)
	var settings: Dictionary = briefs_entry.get("settings", {})
	var fit_sliders: Dictionary = settings.get("fit_sliders", {})
	assert(not fit_sliders.is_empty(), "%s briefs manifest has no authored fit sliders" % display_name)

	var actor := ACTOR.new() as AraCharacterActor
	actor.name = "BriefsRuntimeFit_%s" % character_key
	actor.character_id = character_key
	actor.body_variant = "female"
	root.add_child(actor)
	assert(actor.configure(body_path), "%s body could not be configured for runtime briefs" % display_name)
	actor.apply_equipment_visuals({
		"underBottom": {
			"id": "briefs",
			"garment_visual": "briefs",
			"garment_style_id": "briefs",
			"garment_appearance": {
				"material_id": "solid",
				"colour": "#C75B72",
				"opacity": 1.0,
				"fit_sliders": fit_sliders,
				"fabric_tension": float(settings.get("fabric_tension", 0.6))
			}
		}
	})
	for frame in range(6):
		await process_frame

	var attachments: Array = actor.garment_attachments.get("briefs", [])
	assert(not attachments.is_empty(), "%s did not receive runtime-generated briefs" % display_name)
	var body_components := 0
	var gusset_components := 0
	for value in attachments:
		var mesh := value as MeshInstance3D
		assert(mesh != null and mesh.mesh != null, "%s has an invalid runtime briefs mesh" % display_name)
		assert(mesh.visible, "%s has an invisible runtime briefs component" % display_name)
		assert(mesh.skin != null and not mesh.skeleton.is_empty(), "%s briefs component is not bound to its live skeleton" % display_name)
		var region := String(mesh.get_meta("garment_region", ""))
		if region == "body":
			body_components += 1
		elif region == "gusset":
			gusset_components += 1
	assert(body_components >= 2, "%s must have separate front and rear briefs panels" % display_name)
	assert(gusset_components >= 1, "%s must have a generated gusset component" % display_name)

	var diagnostics: Dictionary = actor.model_root.get_meta("ara_garment_geometry_diagnostics", {})
	var briefs_diagnostics: Dictionary = diagnostics.get("briefs", {})
	var meshes: Dictionary = briefs_diagnostics.get("component_meshes", {})
	assert(int(meshes.get("front", {}).get("vertex_count", 0)) > 0, "%s front briefs panel geometry is empty" % display_name)
	assert(int(meshes.get("back", {}).get("vertex_count", 0)) > 0, "%s rear briefs panel geometry is empty" % display_name)
	assert(int(meshes.get("gusset", {}).get("vertex_count", 0)) > 0, "%s briefs gusset geometry is empty" % display_name)
	print("FEMALE_BRIEFS_RUNTIME_FIT_OK ", display_name, " key=", character_key)
	actor.queue_free()
	await process_frame


func _verify_briefs_visual_aliases() -> void:
	var actor := ACTOR.new() as AraCharacterActor
	actor.name = "BriefsRuntimeVisualAliasTest"
	actor.character_id = "player"
	actor.body_variant = "female"
	root.add_child(actor)
	assert(actor.configure(PLAYER_BODY), "Generic female body could not be configured for briefs visual aliases")
	for style_id in ["lace_briefs", "fishnet_briefs"]:
		var garment := GarmentCatalog.get_garment(style_id)
		assert(not garment.is_empty(), "Briefs visual alias is missing from the catalogue: " + style_id)
		var appearance := NpcGarmentAllocator.make_starting_appearance(garment, "briefs_visual_alias_test")
		actor.apply_equipment_visuals({
			"underBottom": {
				"id": style_id,
				"garment_visual": style_id,
				"garment_style_id": style_id,
				"garment_appearance": appearance
			}
		})
		for frame in range(6):
			await process_frame
		var attachments: Array = actor.garment_attachments.get(style_id, [])
		assert(not attachments.is_empty(), "Runtime generator did not build " + style_id)
		var diagnostics: Dictionary = actor.model_root.get_meta("ara_garment_geometry_diagnostics", {})
		var meshes: Dictionary = diagnostics.get(style_id, {}).get("component_meshes", {})
		assert(int(meshes.get("back", {}).get("vertex_count", 0)) > 0, style_id + " has no rear panel geometry")
		assert(int(meshes.get("gusset", {}).get("vertex_count", 0)) > 0, style_id + " has no gusset geometry")
	actor.queue_free()
	await process_frame
