extends SceneTree
## One-shot bake for Wren's standard black bra. Run from the repository root:
## godot --headless --path . --script res://tools/bake_wren_standard_bra.gd

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const BODY_SHAPING = preload("res://scripts/garments/ara_runtime_body_shaping.gd")
const GARMENT_GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")
const BODY_PATH := "res://art/characters/companions/wren.glb"
const OUTPUT_DIR := "res://art/characters/ara_runtime/garments/prebaked/companion_wren_talbot"
const OUTPUT_SCENE := OUTPUT_DIR + "/standard_bra.tscn"
const OUTPUT_MANIFEST := OUTPUT_DIR + "/standard_bra.manifest.json"
const BLACK := "#29292d"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not ResourceLoader.exists(BODY_PATH):
		_fail("Wren's production body GLB is missing: " + BODY_PATH)
		return
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	actor.name = "WrenBraPrebake"
	actor.character_id = "companion_wren_talbot"
	actor.body_variant = "female"
	root.add_child(actor)
	if not actor.configure(BODY_PATH):
		_fail("Could not configure Wren's production body.")
		return
	await process_frame

	var appearance := _appearance()
	actor.body_shape_signature = BODY_SHAPING.refresh_model(actor.model_root, "female", {"bra": appearance})
	var generated := GARMENT_GENERATOR.attach_equipped_garments(actor.model_root, "female", {"bra": appearance})
	if not generated.get("ok", false):
		_fail("Native Wren bra generation failed: " + String(generated.get("error", "unknown error")))
		return
	var attachments: Array = generated.get("attachments", {}).get("bra", [])
	if attachments.is_empty():
		_fail("Native Wren bra generator returned no mesh attachments.")
		return

	var baked_root := Node3D.new()
	baked_root.name = "WrenStandardBra"
	var valid_parts := 0
	for source_value in attachments:
		if not source_value is MeshInstance3D:
			continue
		var source := source_value as MeshInstance3D
		if source.mesh == null or source.skin == null:
			continue
		var baked := MeshInstance3D.new()
		baked.name = source.name.replace("RuntimeGarment_", "BakedBra_")
		baked.mesh = source.mesh.duplicate(true)
		baked.skin = source.skin.duplicate(true)
		baked.transform = source.transform
		baked.visible = false
		baked.set_meta("garment_region", String(source.get_meta("garment_region", "cups")))
		baked_root.add_child(baked)
		baked.owner = baked_root
		valid_parts += 1
	if valid_parts != attachments.size():
		baked_root.free()
		_fail("One or more generated bra parts lacked a mesh or skin resource.")
		return

	var directory := ProjectSettings.globalize_path(OUTPUT_DIR)
	var dir_error := DirAccess.make_dir_recursive_absolute(directory)
	if dir_error != OK:
		baked_root.free()
		_fail("Could not create prebake output directory: " + str(dir_error))
		return
	var packed := PackedScene.new()
	var pack_error := packed.pack(baked_root)
	baked_root.free()
	if pack_error != OK:
		_fail("Could not pack prebaked bra scene: " + str(pack_error))
		return
	var save_error := ResourceSaver.save(packed, OUTPUT_SCENE)
	if save_error != OK:
		_fail("Could not save prebaked bra scene: " + str(save_error))
		return

	var geometry_signature := actor._runtime_garment_geometry_signature("bra", appearance)
	var manifest := {
		"schema": 1,
		"character": "companion_wren_talbot",
		"garment_style": "standard_bra",
		"body_asset": BODY_PATH,
		"body_sha256": FileAccess.get_sha256(BODY_PATH),
		"geometry_signature": geometry_signature,
		"appearance": appearance,
		"mesh_parts": valid_parts,
		"generator": "AraRuntimeGarmentGenerator",
		"generator_revision": "dev-bra-foundation"
	}
	var manifest_file := FileAccess.open(OUTPUT_MANIFEST, FileAccess.WRITE)
	if manifest_file == null:
		_fail("Could not write prebaked bra manifest.")
		return
	manifest_file.store_string(JSON.stringify(manifest, "\t") + "\n")
	manifest_file.close()

	# Exercise the same production actor path used in-game. The actor must use
	# the shared starting-outfit prebake loader; this bake tool does not install
	# a character-specific attachment path or suppress runtime fallback.
	for source_value in attachments:
		if source_value is MeshInstance3D and is_instance_valid(source_value):
			(source_value as MeshInstance3D).queue_free()
	await process_frame
	actor.apply_equipment_visuals({
		"underTop": {
			"id": "bra",
			"garment_visual": "bra",
			"garment_style_id": "standard_bra",
			"garment_appearance": appearance
		}
	})
	await process_frame
	var runtime_loaded: Array = actor.garment_attachments.get("bra", [])
	if runtime_loaded.size() != valid_parts:
		_fail("Production actor did not load all prebaked bra parts: expected %d, found %d." % [valid_parts, runtime_loaded.size()])
		return
	for loaded_value in runtime_loaded:
		if not loaded_value is MeshInstance3D:
			_fail("Production actor attached a non-mesh bra resource.")
			return
		var loaded_mesh := loaded_value as MeshInstance3D
		if not String(loaded_mesh.name).begins_with("Prebaked_bra_") or String(loaded_mesh.get_meta("ara_prebake_source_scene", "")) != OUTPUT_SCENE:
			_fail("Production actor did not attach the dedicated bra prebake through the shared loader.")
			return

	var verify_packed := load(OUTPUT_SCENE) as PackedScene
	if verify_packed == null:
		_fail("Saved prebaked bra scene could not be reloaded.")
		return
	var verify_root := verify_packed.instantiate()
	var verify_meshes: Array[MeshInstance3D] = []
	_collect_meshes(verify_root, verify_meshes)
	var verified_parts := 0
	for mesh in verify_meshes:
		if mesh.mesh != null and mesh.skin != null:
			verified_parts += 1
	verify_root.free()
	if verified_parts != valid_parts:
		_fail("Saved prebaked scene verification failed: expected %d skinned parts, found %d." % [valid_parts, verified_parts])
		return
	print("WREN_BRA_PREBAKE_OK " + JSON.stringify({
		"scene": OUTPUT_SCENE,
		"manifest": OUTPUT_MANIFEST,
		"body_sha256": manifest.body_sha256,
		"mesh_parts": valid_parts,
		"geometry_signature": geometry_signature,
		"generation_timings_ms": generated.get("diagnostics", {}).get("timings_ms", {})
	}))
	quit(0)


func _appearance() -> Dictionary:
	var regions := {}
	for region in ["cups", "band", "straps"]:
		regions[region] = {"material_id": "solid", "colour_id": "black", "colour": BLACK, "opacity": 1.0}
	return {
		"material_id": "solid",
		"colour_id": "black",
		"colour": BLACK,
		"opacity": 1.0,
		"regions": regions,
		"fit_sliders": {
			"coverage": 0.78,
			"support": 0.72,
			"compression": 0.18,
			"firmness": 0.55,
			"strapless": false,
			"shoulder_strap_cm": 2.0
		}
	}


func _collect_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, output)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
