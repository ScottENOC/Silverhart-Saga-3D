extends SceneTree
## Builds exact-fit starting outfit scenes for every authored Hollowmere Ara NPC.
## Run after Godot imports the project:
## godot --headless --path . --script res://tools/bake_hollowmere_starting_garments.gd

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const ACTOR_FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const CHARACTER_FACTORY = preload("res://scripts/simulation/campaign_character_factory.gd")
const NPC_GARMENT_ALLOCATOR = preload("res://scripts/simulation/npc_garment_allocator.gd")
const BODY_SHAPING = preload("res://scripts/garments/ara_runtime_body_shaping.gd")
const GARMENT_GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")
const PREBAKED_OUTFIT = preload("res://scripts/garments/ara_prebaked_starting_outfit.gd")
const PROCEDURAL_NPC_PROFILES = preload("res://scripts/simulation/procedural_npc_profile_factory.gd")
const NPC_PROFILES_PATH := "res://data/characters/hollowmere_npcs.json"
const STARTING_LOADOUTS_PATH := "res://data/characters/hollowmere_loadouts.json"
const OUTPUT_ROOT := "res://art/characters/ara_runtime/garments/prebaked"
const RUNTIME_GARMENTS := [
	"bra", "bikini_top", "bikini_bottom", "skirt", "pants", "trousers",
	"shorts", "shirt", "tunic", "long_tunic", "uniform_shirt",
	"fatigue_shirt", "tattered_shirt", "fatigue_pants", "dress",
	"leather_armor", "leather_cap"
]

var _baked_characters := 0
var _baked_garments := 0
var _baked_mesh_parts := 0
var _total_started_usec := 0
var _total_actor_setup_ms := 0.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_total_started_usec = Time.get_ticks_usec()
	var profiles := _read_json(NPC_PROFILES_PATH)
	var loadouts := _read_json(STARTING_LOADOUTS_PATH)
	if profiles.is_empty() or not profiles.get("characters", []) is Array:
		_fail("Hollowmere NPC profiles are missing or invalid.")
		return
	if loadouts.is_empty() or not loadouts.get("characters", {}) is Dictionary:
		_fail("Hollowmere starting loadouts are missing or invalid.")
		return
	var starting_loadouts: Dictionary = loadouts.get("characters", {})
	var bake_profiles: Array = profiles.get("characters", []).duplicate(true)
	var has_old_mac := false
	for profile_value in bake_profiles:
		if profile_value is Dictionary and String(profile_value.get("game_id", profile_value.get("id", ""))) == "old_mac":
			has_old_mac = true
			break
	if not has_old_mac:
		bake_profiles.append(_old_mac_profile())
	var failures: Array[String] = []
	for profile_value in bake_profiles:
		if not profile_value is Dictionary:
			continue
		var profile: Dictionary = profile_value
		var character_id := String(profile.get("game_id", profile.get("id", ""))).strip_edges()
		if character_id.is_empty() or character_id in ["player", "player_avatar", "player_character", "main_character"]:
			continue
		var result := await _bake_character(profile, character_id, starting_loadouts)
		if not result.get("ok", false):
			failures.append("%s: %s" % [character_id, String(result.get("error", "unknown bake error"))])
	if not failures.is_empty():
		_fail("Starting outfit bake failures: " + "; ".join(failures))
		return
	var elapsed_ms := float(Time.get_ticks_usec() - _total_started_usec) / 1000.0
	print("HOLLOWMERE_STARTING_GARMENT_PREBAKE_OK " + JSON.stringify({
		"characters": _baked_characters,
		"verified_actor_setup_ms": _total_actor_setup_ms,
		"garments": _baked_garments,
		"mesh_parts": _baked_mesh_parts,
		"elapsed_ms": elapsed_ms
	}))
	quit(0)


func _bake_character(profile: Dictionary, character_id: String, starting_loadouts: Dictionary) -> Dictionary:
	var character_started_usec := Time.get_ticks_usec()
	var display_name := String(profile.get("name", character_id))
	var params: Dictionary = profile.get("params", {})
	var body_variant := "male" if int(params.get("gender", 0)) == 1 else "female"
	var model_path := ACTOR_FACTORY._resolve_character_model_path(character_id, profile, body_variant)
	if model_path.is_empty() or not ResourceLoader.exists(model_path):
		return _failure("Production body model is missing: " + model_path)
	var state := CHARACTER_FACTORY.create_npc_state(
		character_id,
		display_name,
		Vector2i.ZERO,
		profile,
		starting_loadouts
	)
	NPC_GARMENT_ALLOCATOR.apply_to_state(state)
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	actor.name = "StartingOutfitBake_" + character_id
	actor.character_id = character_id
	actor.body_variant = body_variant
	root.add_child(actor)
	var configure_started_usec := Time.get_ticks_usec()
	if not actor.configure(model_path):
		actor.queue_free()
		await process_frame
		return _failure("Could not configure production actor from " + model_path)
	# Shared generic bodies must receive the same authored profile and deterministic
	# male anatomy scaling as the live CampaignCharacterActorFactory path.
	if model_path in [ACTOR_FACTORY.PLAYER_MALE_ASSET, ACTOR_FACTORY.PLAYER_FEMALE_ASSET]:
		actor.apply_npc_parameters(params)
		if body_variant == "male":
			var variation_seed := str(params.get("seed", character_id))
			var generated_size: Dictionary = ACTOR_FACTORY._male_anatomy_scales_for_id(variation_seed)
			actor.apply_male_anatomy_size(
				float(generated_size.get("length_scale", 1.0)),
				float(generated_size.get("girth_scale", 1.0))
			)
	await process_frame
	var configure_ms := float(Time.get_ticks_usec() - configure_started_usec) / 1000.0

	var appearances: Dictionary = {}
	var runtime_requests: Dictionary = {}
	for slot_value in state.equipped_item_data.keys():
		var item_value: Variant = state.equipped_item_data[slot_value]
		if not item_value is Dictionary:
			continue
		var item: Dictionary = item_value
		var visual := String(item.get("garment_visual", ""))
		if visual.is_empty():
			continue
		var garment_id := actor._garment_asset_id(visual)
		if garment_id not in RUNTIME_GARMENTS:
			continue
		var appearance_value: Variant = item.get("garment_appearance", {})
		var appearance: Dictionary = appearance_value.duplicate(true) if appearance_value is Dictionary else {}
		if garment_id == "bra":
			appearance["garment_style_id"] = String(item.get("garment_style_id", item.get("id", "")))
		appearances[garment_id] = appearance
		runtime_requests[garment_id] = appearance

	if runtime_requests.is_empty():
		actor.queue_free()
		await process_frame
		return {"ok": true, "character": character_id, "garments": 0, "mesh_parts": 0, "skipped": "no runtime-generated starting garments"}

	var body_morph_required := BODY_SHAPING._has_active_body_morph(body_variant, appearances)
	actor.body_shape_signature = BODY_SHAPING.refresh_model(actor.model_root, body_variant, appearances)
	if actor.body_shape_signature.is_empty() and not body_morph_required:
		actor.body_shape_signature = PREBAKED_OUTFIT.base_body_shape_signature(body_variant)
	if actor.body_shape_signature.is_empty():
		actor.queue_free()
		await process_frame
		return _failure("Required body-shape morph could not be calculated.")
	# Match the production actor's male anatomy support before extracting the
	# fitting surface. A cache built against the unsupported base body is stale
	# as soon as the live actor applies its briefs/trouser support.
	if body_variant == "male":
		var has_briefs := state.equipped_item_data.has("underBottom")
		var has_pants := false
		var pants_appearance: Dictionary = {}
		var briefs_value: Variant = state.equipped_item_data.get("underBottom", {})
		var briefs: Dictionary = briefs_value if briefs_value is Dictionary else {}
		for slot_value in state.equipped_item_data.keys():
			var item_value: Variant = state.equipped_item_data[slot_value]
			if not item_value is Dictionary:
				continue
			var item: Dictionary = item_value
			var visual := actor._garment_asset_id(String(item.get("garment_visual", "")))
			if visual in ["pants", "trousers", "shorts", "fatigue_pants"]:
				has_pants = true
				var candidate: Variant = item.get("garment_appearance", {})
				if candidate is Dictionary and not candidate.is_empty():
					pants_appearance = candidate.duplicate(true)
					break
		var briefs_appearance_value: Variant = briefs.get("garment_appearance", {})
		var briefs_appearance: Dictionary = briefs_appearance_value if briefs_appearance_value is Dictionary else {}
		var briefs_fit: Dictionary = briefs_appearance.get("fit_sliders", {})
		var pants_fit: Dictionary = pants_appearance.get("fit_sliders", {})
		var tension := 0.6
		if has_briefs:
			tension = float(briefs_fit.get("fabric_tension", briefs_appearance.get("fabric_tension", 0.6)))
		elif has_pants:
			tension = float(pants_fit.get("fabric_tension", pants_appearance.get("fabric_tension", pants_appearance.get("elasticity", 0.6))))
		AraRuntimeMaleSupport.apply(
			actor.model_root,
			AraRuntimeMaleSupport.support_for(has_briefs or has_pants, tension)
		)
	var geometry_signatures: Dictionary = {}
	for garment_id in runtime_requests:
		geometry_signatures[garment_id] = actor._runtime_garment_geometry_signature(garment_id, runtime_requests[garment_id])

	var generation_started := Time.get_ticks_usec()
	var fitting_cache: Dictionary = {}
	var generated := GARMENT_GENERATOR.attach_equipped_garments(
		actor.model_root,
		body_variant,
		runtime_requests,
		fitting_cache
	)
	var generation_ms := float(Time.get_ticks_usec() - generation_started) / 1000.0
	var attachments: Dictionary = generated.get("attachments", {})
	if attachments.is_empty():
		# No currently supported starting garment could be baked for this actor.
		# This is a valid partial-coverage result: keep the existing runtime path
		# available and continue baking the rest of the authored NPC population.
		actor.queue_free()
		await process_frame
		var skip_record := {
			"character": character_id,
			"body_asset": model_path,
			"body_variant": body_variant,
			"body_shape_signature": actor.body_shape_signature,
			"male_support": float(actor.model_root.get_meta(AraRuntimeMaleSupport.META, -1.0)),
			"reason": String(generated.get("error", "No supported starting garment geometry was produced.")),
			"runtime_fallback_garments": runtime_requests.keys(),
			"runtime_fallback_errors": generated.get("errors", {}),
			"generator_diagnostics": generated.get("diagnostics", {})
		}
		print("HOLLOWMERE_CHARACTER_STARTING_OUTFIT_SKIPPED " + JSON.stringify(skip_record))
		return {"ok": true, "character": character_id, "garments": 0, "mesh_parts": 0, "skipped": "no supported starting garments could be prebaked"}
	var deferred_garments: Array[String] = []
	for garment_id in runtime_requests:
		if not attachments.has(garment_id):
			deferred_garments.append(String(garment_id))

	var baked_root := Node3D.new()
	baked_root.name = "StartingOutfit_" + character_id
	var garment_manifest: Dictionary = {}
	var character_mesh_parts := 0
	for garment_variant in attachments.keys():
		var garment_id := String(garment_variant)
		var source_meshes: Array = attachments[garment_variant]
		var garment_mesh_parts := 0
		for source_value in source_meshes:
			if not source_value is MeshInstance3D:
				continue
			var source := source_value as MeshInstance3D
			if source.mesh == null or source.skin == null:
				continue
			var baked := MeshInstance3D.new()
			baked.name = "Baked_%s_%02d" % [garment_id, garment_mesh_parts]
			baked.mesh = source.mesh.duplicate(true)
			baked.skin = source.skin.duplicate(true)
			baked.transform = source.transform
			baked.visible = false
			baked.set_meta("ara_runtime_garment", garment_id)
			baked.set_meta("ara_source_garment", garment_id)
			baked.set_meta("garment_region", String(source.get_meta("garment_region", "body")))
			baked_root.add_child(baked)
			baked.owner = baked_root
			garment_mesh_parts += 1
		if garment_mesh_parts <= 0:
			baked_root.free()
			actor.queue_free()
			await process_frame
			return _failure("No valid skinned mesh parts were produced for " + garment_id)
		garment_manifest[garment_id] = {
			"geometry_signature": geometry_signatures[garment_id],
			"mesh_parts": garment_mesh_parts
		}
		character_mesh_parts += garment_mesh_parts

	var character_output := OUTPUT_ROOT.path_join(character_id)
	var absolute_directory := ProjectSettings.globalize_path(character_output)
	var directory_error := DirAccess.make_dir_recursive_absolute(absolute_directory)
	if directory_error != OK:
		baked_root.free()
		actor.queue_free()
		await process_frame
		return _failure("Could not create output directory: " + str(directory_error))
	var packed := PackedScene.new()
	var pack_error := packed.pack(baked_root)
	baked_root.free()
	if pack_error != OK:
		actor.queue_free()
		await process_frame
		return _failure("Could not pack outfit scene: " + str(pack_error))
	var scene_path := character_output.path_join("starting_outfit.tscn")
	var save_error := ResourceSaver.save(packed, scene_path)
	if save_error != OK:
		actor.queue_free()
		await process_frame
		return _failure("Could not save outfit scene: " + str(save_error))

	var manifest := {
		"schema": 1,
		"character_id": character_id,
		"display_name": display_name,
		"body_asset": model_path,
		"body_sha256": FileAccess.get_sha256(model_path),
		"body_shape_signature": actor.body_shape_signature,
		"body_appearance_signature": String(actor.model_root.get_meta("ara_npc_body_appearance_signature", "")),
		"garments": garment_manifest,
		"generator": "AraRuntimeGarmentGenerator"
	}
	var manifest_path := character_output.path_join("manifest.json")
	var manifest_file := FileAccess.open(manifest_path, FileAccess.WRITE)
	if manifest_file == null:
		actor.queue_free()
		await process_frame
		return _failure("Could not write outfit manifest.")
	manifest_file.store_string(JSON.stringify(manifest, "\t") + "\n")
	manifest_file.close()

	# Remove temporary generated meshes, then exercise the actor's real equipment
	# path. Every runtime-generated starting garment must now come from a prebake;
	# a RuntimeGarment_* mesh here means the cache missed and CI must fail.
	for garment_value in attachments.values():
		for mesh_value in garment_value:
			if is_instance_valid(mesh_value):
				(mesh_value as Node).queue_free()
	await process_frame
	var production_apply_started_usec := Time.get_ticks_usec()
	actor.apply_equipment_visuals(state.equipped_item_data)
	await process_frame
	await process_frame
	var production_apply_ms := float(Time.get_ticks_usec() - production_apply_started_usec) / 1000.0
	var total_character_ms := float(Time.get_ticks_usec() - character_started_usec) / 1000.0
	_total_actor_setup_ms += configure_ms + production_apply_ms
	for garment_id in garment_manifest:
		var loaded_attachments: Array = actor.garment_attachments.get(garment_id, [])
		if loaded_attachments.is_empty():
			actor.queue_free()
			await process_frame
			return _failure("Production actor failed to attach prebaked starting garment " + garment_id)
		for mesh_value in loaded_attachments:
			var mesh := mesh_value as MeshInstance3D
			if mesh == null or mesh.mesh == null or mesh.skin == null:
				actor.queue_free()
				await process_frame
				return _failure("Production actor attached an invalid or unskinned prebaked mesh for " + garment_id)
			if not String(mesh.name).begins_with("Prebaked_") and not String(mesh.name).begins_with("PrebakedWrenBra_"):
				actor.queue_free()
				await process_frame
				return _failure("Production actor did not use the prebake for %s: %s" % [garment_id, mesh.name])

	actor.queue_free()
	await process_frame
	_baked_characters += 1
	_baked_garments += garment_manifest.size()
	_baked_mesh_parts += character_mesh_parts
	print("HOLLOWMERE_CHARACTER_STARTING_OUTFIT_BAKED " + JSON.stringify({
		"character": character_id,
		"body": model_path,
		"garments": garment_manifest.keys(),
		"runtime_fallback_garments": deferred_garments,
		"runtime_fallback_errors": _errors_for_garments(generated.get("errors", {}), deferred_garments),
		"mesh_parts": character_mesh_parts,
		"generation_ms": generation_ms,
		"configure_ms": configure_ms,
		"production_apply_ms": production_apply_ms,
		"total_character_ms": total_character_ms,
		"timings_ms": generated.get("diagnostics", {}).get("timings_ms", {})
	}))
	return {"ok": true, "character": character_id, "garments": garment_manifest.size(), "mesh_parts": character_mesh_parts}


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else {}


func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _old_mac_profile() -> Dictionary:
	# Old Mac's source defines his identity, progression and club. His legacy
	# appearance record and deterministic procedural profile supply his outfit.
	var profile := PROCEDURAL_NPC_PROFILES.create_profile("old_mac", "Old Mac", "farmer")
	profile["id"] = "old_mac"
	profile["game_id"] = "old_mac"
	profile["name"] = "Old Mac"
	profile["role"] = "farmer"
	profile["progression"] = {
		"race": "human",
		"class_levels": ["fighter"],
		"skill_picks": ["health"],
		"seed": "Hex-crpg:campaign2OldMac"
	}
	profile["extra_inventory"] = ["club"]
	profile["side"] = "neutral"
	profile["faction_id"] = "silverhart_kingdom"
	return profile


func _errors_for_garments(errors_value: Variant, garment_ids: Array[String]) -> Dictionary:
	if not errors_value is Dictionary:
		return {}
	var errors: Dictionary = errors_value
	var result: Dictionary = {}
	for garment_id in garment_ids:
		if errors.has(garment_id):
			result[garment_id] = errors[garment_id]
	return result
