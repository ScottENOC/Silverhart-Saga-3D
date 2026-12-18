extends Node3D
## Experimental Wren wardrobe-change scene. Garment geometry, skin transfer and
## mesh-data assembly run on a worker thread; only Godot scene/resource attachment
## happens on the main thread. This is a timing/visual prototype, not gameplay UI.

const ACTOR_FACTORY := preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const CHARACTER_STATE := preload("res://scripts/simulation/character_state.gd")
const NPC_GARMENT_ALLOCATOR := preload("res://scripts/simulation/npc_garment_allocator.gd")
const GARMENT_EXTRACTOR := preload("res://scripts/garments/ara_runtime_garment_surface_extractor.gd")
const BODY_ASSEMBLER := preload("res://scripts/garments/ara_runtime_body_surface_assembler.gd")
const BODY_MODEL := preload("res://scripts/garments/ara_runtime_body.gd")
const BACKGROUND_WORKER := preload("res://scripts/garments/ara_runtime_garment_background_worker.gd")
const MESH_ADAPTER := preload("res://scripts/garments/ara_runtime_garment_mesh_adapter.gd")
const GARMENT_APPEARANCE := preload("res://scripts/characters/garment_appearance.gd")
const BRIEFS_REMOVAL := preload("res://scripts/presentation/briefs_removal_choreography.gd")

const CAPTURE_FPS := 12
const CAPTURE_DIR := "res://artifacts/wren-clothing-change-frames"
const REPORT_PATH := "res://artifacts/wren-clothing-change-report.json"

var _actor_root: Node3D
var _ara: AraCharacterActor
var _state: CharacterState
var _body: AraRuntimeBody
var _skin_source: Dictionary = {}
var _extracted: Dictionary = {}
var _spatial_cache: Dictionary = {}
var _capture_active := false
var _capture_index := 0
var _capture_directory := ""
var _status_label: Label
var _report: Dictionary = {"character": "Wren Talbot", "stages": [], "preparation_ms": {}}
var _success := false


func _ready() -> void:
	_build_stage()
	_build_status()
	if OS.get_environment("WREN_CLOTHING_CHANGE_CAPTURE") == "1":
		_capture_directory = ProjectSettings.globalize_path(CAPTURE_DIR)
		DirAccess.make_dir_recursive_absolute(_capture_directory)
		# The dedicated briefs-removal capture starts only after Wren is on stage.
		# The general clothing-fit capture still records the full fitting experiment.
		if OS.get_environment("WREN_BRIEFS_REMOVAL_CAPTURE") != "1":
			_capture_active = true
			call_deferred("_capture_frames")
	call_deferred("_run_sequence")


func _build_stage() -> void:
	var floor := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(12.0, 12.0)
	floor.mesh = floor_mesh
	floor.position.y = -0.04
	floor.material_override = _material(Color("#777365"), 0.95)
	add_child(floor)

	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#343a3b")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d0c9b8")
	environment.ambient_light_energy = 0.85
	environment_node.environment = environment
	add_child(environment_node)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35.0, -22.0, 0.0)
	key.light_energy = 1.25
	key.shadow_enabled = true
	add_child(key)

	var fill := OmniLight3D.new()
	fill.position = Vector3(-2.0, 2.6, 3.0)
	fill.light_energy = 1.2
	fill.omni_range = 9.0
	add_child(fill)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.35
	camera.position = Vector3(0.0, 1.25, 4.7)
	add_child(camera)
	camera.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)
	camera.make_current()


func _build_status() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(16.0, 16.0)
	panel.custom_minimum_size = Vector2(470.0, 66.0)
	layer.add_child(panel)
	_status_label = Label.new()
	_status_label.text = "Preparing Wren's starting outfit..."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_status_label)


func _run_sequence() -> void:
	_status("Creating Wren with her real NPC starting loadout...")
	_state = CHARACTER_STATE.new("companion_wren_talbot", "Wren Talbot", Vector2i.ZERO)
	_state.race = "human"
	_state.gender_presentation = "Feminine"
	_state.progression_mode = "npc"
	_state.tags.append("garment_fitting_supported")
	if not NPC_GARMENT_ALLOCATOR.apply_to_state(_state, {"race": "human", "params": {"gender": 0}}):
		_fail("Could not allocate Wren's authored starting garments.")
		return
	var removal_only := OS.get_environment("WREN_BRIEFS_REMOVAL_CAPTURE") == "1"
	if removal_only:
		# This capture is specifically a briefs-removal demonstration, not the full outfit.
		for slot_value in _state.equipped_item_data.keys():
			var slot := String(slot_value)
			if slot != "underBottom":
				_state.unequip_equipment_slot(slot)

	_actor_root = ACTOR_FACTORY.create_actor(
		_state, Vector3.ZERO, false, {},
		{"params": {"gender": 0, "hair": "braid01"}}, "", ""
	)
	if _actor_root == null:
		_fail("Production actor factory could not create Wren.")
		return
	_actor_root.name = "WrenClothingChangeActor"
	add_child(_actor_root)
	await get_tree().process_frame
	_ara = _actor_root.get_node_or_null("CharacterModel") as AraCharacterActor
	if _ara == null or _ara.animation_player == null or _ara.model_root == null:
		_fail("Wren's production Ara actor, model or AnimationPlayer is missing.")
		return

	var original_bra: Dictionary = _state.equipped_item_data.get("underTop", {})
	var original_shirt: Dictionary = _state.equipped_item_data.get("shirt", {})
	if not removal_only:
		if original_bra.is_empty() or original_shirt.is_empty():
			_fail("Wren's allocated starting bra or shirt is missing. Equipped slots: %s" % str(_state.equipped_item_data.keys()))
			return
		if not _ara.garment_attachments.has("bra") or not _ara.garment_attachments.has("fatigue_shirt"):
			_fail("Wren's four-piece prebaked outfit did not attach. Garments: %s" % str(_ara.garment_attachments.keys()))
			return
	else:
		if _state.equipped_item_data.size() != 1 or not _state.equipped_item_data.has("underBottom"):
			_fail("Briefs-only capture did not start with exactly one equipped item: %s" % str(_state.equipped_item_data.keys()))
			return
		if _ara.garment_attachments.size() != 1 or not _ara.garment_attachments.has("bikini_bottom"):
			_fail("Briefs-only capture has unexpected visible garment attachments: %s" % str(_ara.garment_attachments.keys()))
			return
	# Exercise production briefs-removal choreography before the background-fitting timing experiment.
	# Inventory is mutated only after the detached visual reaches the camping backpack.
	if not _state.equipped_item_data.has("underBottom") or not _ara.garment_attachments.has("bikini_bottom"):
		_fail("Wren's authored briefs item or visible briefs attachment is missing. Slots=%s garments=%s" % [str(_state.equipped_item_data.keys()), str(_ara.garment_attachments.keys())])
		return
	if removal_only:
		_capture_index = 0
		_capture_active = true
		call_deferred("_capture_frames")
		# Let the first fully composed Wren frame reach the capture loop.
		await get_tree().process_frame
	var removal := BRIEFS_REMOVAL.new() as Node3D
	removal.name = "WrenBriefsRemovalChoreography"
	add_child(removal)
	_status("Wren removes her briefs and stows them in her camping backpack...")
	var removal_result: Dictionary = await removal.play_removal(
		_ara,
		"bikini_bottom",
		load("res://art/environment/camp/canvas_backpack_bedroll.glb") as PackedScene,
		Callable(self, "_commit_wren_briefs_unequip"),
		{"duration_scale": 0.8}
	)
	removal.queue_free()
	if not removal_result.get("ok", false):
		_fail("Visible briefs-removal choreography failed: %s" % String(removal_result.get("error", "unknown error")))
		return
	_report["briefs_removal"] = removal_result
	if _state.equipped_item_data.has("underBottom"):
		_fail("Briefs inventory item was not unequipped after the visual stow.")
		return
	# Ara retains hidden garment meshes as reusable fitted-geometry cache entries.
	# Unequipping is visually complete when every retained briefs mesh is hidden;
	# requiring the dictionary key to disappear would break that cache lifecycle.
	var remaining_briefs: Array = _ara.garment_attachments.get("bikini_bottom", [])
	for instance in remaining_briefs:
		if is_instance_valid(instance) and instance is GeometryInstance3D and instance.visible:
			_fail("Briefs visual attachment remains visible after unequip: %s" % str(_ara.garment_attachments.keys()))
			return
	if removal_only:
		_report["success"] = true
		_report["capture_focus"] = "briefs_removal_only"
		_report["final_garments"] = _ara.garment_attachments.keys()
		_status("BRIEFS REMOVAL CAPTURE COMPLETE")
		_write_report()
		# Hold the completed state briefly so the final stow is visible in the GIF.
		await get_tree().create_timer(0.6).timeout
		_capture_active = false
		get_tree().quit(0)
		return

	# Prepare a new bra pattern with different coverage but unchanged support and
	# compression. That keeps the body-shaping signature stable during this trial.
	var new_bra_appearance: Dictionary = original_bra.get("garment_appearance", {}).duplicate(true)
	var bra_fit: Dictionary = new_bra_appearance.get("fit_sliders", {}).duplicate(true)
	bra_fit["coverage"] = 0.56
	new_bra_appearance["fit_sliders"] = bra_fit
	new_bra_appearance["garment_style_id"] = "experiment_new_bra"
	new_bra_appearance["colour"] = "#6d405c"
	var bra_regions: Dictionary = new_bra_appearance.get("regions", {}).duplicate(true)
	for region_id in bra_regions.keys():
		var region: Dictionary = bra_regions[region_id]
		region["colour"] = "#6d405c"
		bra_regions[region_id] = region
	new_bra_appearance["regions"] = bra_regions

	var new_shirt_appearance: Dictionary = original_shirt.get("garment_appearance", {}).duplicate(true)
	var top_params: Dictionary = new_shirt_appearance.get("top_params", {}).duplicate(true)
	top_params["neckline"] = "scoop"
	top_params["neckline_depth"] = 8.0
	top_params["hem_height"] = 54.0
	top_params["looseness"] = 0.48
	new_shirt_appearance["top_params"] = top_params
	new_shirt_appearance["colour"] = "#3f6478"
	new_shirt_appearance["regions"] = {
		"body": {"material_id": String(new_shirt_appearance.get("material_id", "solid")), "colour": "#3f6478", "opacity": 1.0}
	}

	# The wearer is extracted/analysed once on the main thread. Only plain data
	# (AraRuntimeBody arrays and the skin-source dictionary) crosses to the worker.
	var extraction_started := Time.get_ticks_usec()
	_extracted = GARMENT_EXTRACTOR.new().extract(_ara.model_root, "female")
	var extraction_ms := _elapsed_ms(extraction_started)
	if not _extracted.get("ok", false):
		_fail("Wren body extraction failed: %s" % String(_extracted.get("error", "unknown error")))
		return
	var assembly_started := Time.get_ticks_usec()
	var assembled := BODY_ASSEMBLER.assemble(_extracted)
	if not assembled.get("ok", false):
		_fail("Wren body surface assembly failed: %s" % String(assembled.get("error", "unknown error")))
		return
	var body_result := BODY_MODEL.create(assembled.surface)
	if not body_result.get("ok", false):
		_fail("Wren fitting-body model failed: %s" % String(body_result.get("error", "unknown error")))
		return
	_body = body_result.body as AraRuntimeBody
	_skin_source = assembled.surface.get("skin_source", {})
	_report["preparation_ms"] = {
		"body_extraction": extraction_ms,
		"body_surface_assembly_and_model": _elapsed_ms(assembly_started)
	}
	_report["starting_garments"] = _ara.garment_attachments.keys()

	# Build the reusable anatomical BVH (validated typed cache result) while the first undressing animation
	# plays, rather than charging its construction to the first bra fitting.
	var prewarm_worker := BACKGROUND_WORKER.new()
	var prewarm_thread := Thread.new()
	var prewarm_started := Time.get_ticks_usec()
	var prewarm_error := prewarm_thread.start(Callable(prewarm_worker, "prepare_spatial_cache").bind(_skin_source, {}))
	if prewarm_error != OK:
		_fail("Could not start skinning-cache prewarm worker (error %d)." % prewarm_error)
		return

	_status("Wren removes her shirt while the skinning cache warms in the background...")
	var remove_shirt := await _play_stage("Remove shirt", ["remove_shirt", "undress", "take_off", "pick_up"])
	while prewarm_thread.is_alive():
		await get_tree().process_frame
	var prewarm_result: Dictionary = prewarm_thread.wait_to_finish()
	var prewarm_elapsed_ms := _elapsed_ms(prewarm_started)
	if not prewarm_result.get("ok", false):
		_fail(String(prewarm_result.get("error", "Skinning-cache prewarm failed.")))
		return
	_spatial_cache = prewarm_result.get("spatial_cache", {})
	_report["preparation_ms"]["skinning_spatial_cache_prewarm"] = {
		"worker_ms": prewarm_elapsed_ms,
		"bvh_build_ms": float(prewarm_result.get("build_ms", 0.0)),
		"triangle_count": int(prewarm_result.get("triangle_count", 0)),
		"overlapped_remove_shirt_animation": true
	}
	if not remove_shirt.get("ok", false):
		_fail(String(remove_shirt.get("error", "No usable removal animation.")))
		return
	_ara._set_garment_attachment_visible("fatigue_shirt", false)

	_status("Wren removes her bra...")
	var remove_bra := await _play_stage("Remove bra", ["remove_bra", "undress", "take_off", "pick_up"])
	if not remove_bra.get("ok", false):
		_fail(String(remove_bra.get("error", "No usable removal animation.")))
		return
	_ara._set_garment_attachment_visible("bra", false)

	_status("Wren puts on the new bra. Fitting is running in the background...")
	var bra_result := await _fit_during_stage(
		"Put on new bra", "bra", new_bra_appearance,
		["put_on_bra", "dress", "use_press"]
	)
	if not bra_result.get("ok", false):
		_fail(String(bra_result.get("error", "Background bra fitting failed.")))
		return

	_status("Wren puts on the new shirt. Fitting is running in the background...")
	var shirt_result := await _fit_during_stage(
		"Put on new shirt", "fatigue_shirt", new_shirt_appearance,
		["put_on_shirt", "dress", "use_press"]
	)
	if not shirt_result.get("ok", false):
		_fail(String(shirt_result.get("error", "Background shirt fitting failed.")))
		return

	_success = true
	_report["success"] = true
	_report["final_garments"] = _ara.garment_attachments.keys()
	_status("COMPLETE — both garments were fitted on a worker thread while Wren's animations played.")
	_write_report()
	if _capture_active:
		await get_tree().create_timer(1.0).timeout
		_capture_active = false
		get_tree().quit(0)


func _commit_wren_briefs_unequip() -> bool:
	if not _state.unequip_equipment_slot("underBottom"):
		return false
	_ara.apply_equipment_visuals(_state.equipped_item_data.duplicate(true))
	return true

func _play_stage(stage_name: String, tokens: Array[String]) -> Dictionary:
	var clip := _find_clip(tokens)
	if clip.is_empty():
		return {"ok": false, "error": "No animation clip matched %s. Available clips: %s" % [str(tokens), ", ".join(_ara.animation_player.get_animation_list())]}
	var animation := _ara.animation_player.get_animation(StringName(clip))
	if animation == null:
		return {"ok": false, "error": "Animation resource is missing: " + clip}
	var started := Time.get_ticks_usec()
	_ara.animation_player.play(clip)
	var duration_ms := animation.length * 1000.0
	while float(Time.get_ticks_usec() - started) / 1000.0 < duration_ms:
		await get_tree().process_frame
	var record := {
		"stage": stage_name,
		"clip": clip,
		"duration_ms": duration_ms,
		"elapsed_ms": _elapsed_ms(started),
		"worker_ms": 0.0,
		"wait_after_animation_ms": 0.0
	}
	_report.stages.append(record)
	return {"ok": true, "record": record}


func _fit_during_stage(stage_name: String, garment_id: String, appearance: Dictionary, tokens: Array[String]) -> Dictionary:
	var clip := _find_clip(tokens)
	if clip.is_empty():
		return {"ok": false, "error": "No dressing animation matched %s. Available clips: %s" % [str(tokens), ", ".join(_ara.animation_player.get_animation_list())]}
	var animation := _ara.animation_player.get_animation(StringName(clip))
	if animation == null:
		return {"ok": false, "error": "Dressing animation resource is missing: " + clip}

	var worker := BACKGROUND_WORKER.new()
	var thread := Thread.new()
	var worker_started := Time.get_ticks_usec()
	_ara.animation_player.play(clip)
	var start_error := thread.start(Callable(worker, "prepare").bind(
		_body, "female", garment_id, appearance, _skin_source, _spatial_cache
	))
	if start_error != OK:
		return {"ok": false, "error": "Could not start garment worker thread (error %d)." % start_error}

	var animation_duration_ms := animation.length * 1000.0
	var last_frame_usec := Time.get_ticks_usec()
	var maximum_frame_gap_ms := 0.0
	while float(Time.get_ticks_usec() - worker_started) / 1000.0 < animation_duration_ms:
		await get_tree().process_frame
		var frame_now := Time.get_ticks_usec()
		maximum_frame_gap_ms = maxf(maximum_frame_gap_ms, float(frame_now - last_frame_usec) / 1000.0)
		last_frame_usec = frame_now
	var animation_elapsed_ms := _elapsed_ms(worker_started)
	if thread.is_alive():
		_ara.hold_current_animation_at_end(clip)
		while thread.is_alive():
			await get_tree().process_frame
			var frame_now := Time.get_ticks_usec()
			maximum_frame_gap_ms = maxf(maximum_frame_gap_ms, float(frame_now - last_frame_usec) / 1000.0)
			last_frame_usec = frame_now
	var result: Dictionary = thread.wait_to_finish()
	var worker_ms := _elapsed_ms(worker_started)
	if not result.get("ok", false):
		return {"ok": false, "error": String(result.get("error", "Background garment worker returned no result."))}
	_spatial_cache = result.get("spatial_cache", {})

	var attach_started := Time.get_ticks_usec()
	var skeleton := _ara._find_skeleton(_ara.model_root)
	var target_parent := _extracted.get("targetParent") as Node3D
	var target_skin := _extracted.get("targetSkin") as Skin
	if skeleton == null or target_parent == null or target_skin == null:
		return {"ok": false, "error": "Wren's live skeleton/Skin attachment frame was lost during fitting."}
	var adapter := MESH_ADAPTER.new() as AraRuntimeGarmentMeshAdapter
	var attached := adapter.attach_result(
		target_parent,
		_extracted.get("targetTransform", Transform3D.IDENTITY),
		skeleton,
		target_skin,
		{"parts": result.get("parts", []), "textures": {}},
		garment_id
	)
	if attached.is_empty():
		return {"ok": false, "error": "Main-thread Godot mesh/resource attachment failed for " + garment_id}

	for old_mesh in _ara.garment_attachments.get(garment_id, []):
		if is_instance_valid(old_mesh):
			old_mesh.queue_free()
	_ara.garment_attachments[garment_id] = attached
	_ara.garment_attachment_signatures[garment_id] = "background-experiment:" + garment_id
	_ara._set_garment_attachment_visible(garment_id, true, appearance)
	GARMENT_APPEARANCE.apply_to(attached, appearance, false)

	var record := {
		"stage": stage_name,
		"clip": clip,
		"animation_duration_ms": animation_duration_ms,
		"animation_elapsed_ms": animation_elapsed_ms,
		"worker_ms": worker_ms,
		"worker_timings_ms": result.get("timings_ms", {}),
		"wait_after_animation_ms": maxf(0.0, worker_ms - animation_elapsed_ms),
		"maximum_main_thread_frame_gap_ms_while_worker_ran": maximum_frame_gap_ms,
		"main_thread_attachment_ms": _elapsed_ms(attach_started),
		"mesh_parts": attached.size(),
		"fit_completed_before_animation_end": worker_ms <= animation_elapsed_ms
	}
	_report.stages.append(record)
	print("[WrenClothingChange] ", JSON.stringify(record))
	return {"ok": true, "record": record}


func _find_clip(tokens: Array[String]) -> String:
	var available := _ara.animation_player.get_animation_list()
	for token in tokens:
		var normalised := _normalise(token)
		for clip_value in available:
			var clip := String(clip_value)
			if _normalise(clip) == normalised:
				return clip
		for clip_value in available:
			var clip := String(clip_value)
			if _normalise(clip).contains(normalised):
				return clip
	return ""


func _normalise(value: String) -> String:
	var result := value.to_lower()
	for separator in ["_", "-", " ", ".", ":"]:
		result = result.replace(separator, "")
	return result


func _capture_frames() -> void:
	while _capture_active:
		await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		if frame.is_empty():
			push_error("Wren clothing-change capture returned an empty frame.")
			_capture_active = false
			get_tree().quit(3)
			return
		var path := "%s/frame_%04d.png" % [_capture_directory, _capture_index]
		var error := frame.save_png(path)
		if error != OK:
			push_error("Could not save Wren clothing-change frame %s (error %d)." % [path, error])
			_capture_active = false
			get_tree().quit(4)
			return
		_capture_index += 1
		await get_tree().create_timer(1.0 / float(CAPTURE_FPS), false).timeout


func _write_report() -> void:
	var file := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not write Wren clothing-change timing report.")
		return
	file.store_string(JSON.stringify(_report, "\t"))
	file.close()
	print("[WrenClothingChange] REPORT=", JSON.stringify(_report))


func _status(message: String) -> void:
	if _status_label != null:
		_status_label.text = message
	print("[WrenClothingChange] ", message)


func _fail(message: String) -> void:
	_report["success"] = false
	_report["error"] = message
	push_error("[WrenClothingChange] " + message)
	_write_report()
	if _capture_active:
		_capture_active = false
	get_tree().quit(2)


func _elapsed_ms(started_usec: int) -> float:
	return float(Time.get_ticks_usec() - started_usec) / 1000.0


func _material(colour: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	return material
