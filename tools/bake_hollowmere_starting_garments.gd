extends SceneTree
## Builds exact-fit starting outfit scenes for every authored player, NPC and companion Ara character.
## Run after Godot imports the project:
## godot --headless --path . --script res://tools/bake_hollowmere_starting_garments.gd

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const ACTOR_FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const CHARACTER_FACTORY = preload("res://scripts/simulation/campaign_character_factory.gd")
const NPC_GARMENT_ALLOCATOR = preload("res://scripts/simulation/npc_garment_allocator.gd")
const BODY_SHAPING = preload("res://scripts/garments/ara_runtime_body_shaping.gd")
const GARMENT_GENERATOR = preload("res://scripts/garments/ara_runtime_garment_generator.gd")
const PREBAKED_OUTFIT = preload("res://scripts/garments/ara_prebaked_starting_outfit.gd")
const CHARACTER_PROFILES_PATH := "res://art/characters/hollowmere/profiles.json"
const CHARACTER_DEFINITION_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const OUTPUT_ROOT := "res://art/characters/ara_runtime/garments/prebaked"
# Bump when garment collision correction or other baked geometry semantics change.
# Older manifests must be regenerated rather than silently reusing stale meshes.
const COLLISION_CORRECTION_VERSION := 2
const RUNTIME_GARMENTS := [
	"bra", "bikini_top", "bikini_bottom", "skirt", "pants", "trousers",
	"shorts", "shirt", "tunic", "long_tunic", "uniform_shirt",
	"fatigue_shirt", "tattered_shirt", "dress", "briefs", "leather_armor"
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
	var profiles := _read_json(CHARACTER_PROFILES_PATH)
	if profiles.is_empty() or not profiles.get("characters", []) is Array:
		_fail("Canonical character profiles are missing or invalid.")
		return
	var failures: Array[String] = []
	var character_registry: Campaign2CharacterDefinitionRegistry = CHARACTER_DEFINITION_REGISTRY_SCRIPT.new()
	if not character_registry.validation_errors.is_empty():
		_fail("Canonical character registry is invalid: " + "; ".join(character_registry.validation_errors))
		return
	var character_ids := character_registry.character_ids()
	character_ids.sort()
	var selected_ids := _selected_character_ids()
	for character_id in character_ids:
		if not selected_ids.is_empty() and character_id not in selected_ids:
			continue
		var profile := character_registry.get_character(character_id)
		if profile.is_empty():
			failures.append("%s: canonical registry returned an empty profile" % character_id)
			continue
		var result := await _bake_character(profile, character_id)
		if not result.get("ok", false):
			failures.append("%s: %s" % [character_id, String(result.get("error", "unknown bake error"))])
	# The player avatar is intentionally not a world NPC definition. Bake it
	# separately through the player-state factory, using its authored body profile.
	for profile_value in profiles.get("characters", []):
		if not selected_ids.is_empty() and "player" not in selected_ids:
			break
		if not profile_value is Dictionary:
			continue
		var player_profile: Dictionary = profile_value
		if String(player_profile.get("role", "")) != "player avatar":
			continue
		var player_result := await _bake_character(player_profile, "player")
		if not player_result.get("ok", false):
			failures.append("player: %s" % String(player_result.get("error", "unknown bake error")))
		break
	if not failures.is_empty():
		_fail("Starting outfit bake failures: " + "; ".join(failures))
		return
	var elapsed_ms := float(Time.get_ticks_usec() - _total_started_usec) / 1000.0
	print("UNIVERSAL_CHARACTER_STARTING_GARMENT_PREBAKE_OK " + JSON.stringify({
		"characters": _baked_characters,
		"verified_actor_setup_ms": _total_actor_setup_ms,
		"garments": _baked_garments,
		"mesh_parts": _baked_mesh_parts,
		"elapsed_ms": elapsed_ms
	}))
	quit(0)


func _bake_character(profile: Dictionary, character_id: String) -> Dictionary:
	var character_started_usec := Time.get_ticks_usec()
	var display_name := String(profile.get("name", character_id))
	var params: Dictionary = profile.get("params", {})
	var is_player_character := character_id in ["player", "player_avatar", "player_character", "main_character"]
	# The live actor factory uses the player's explicit body_variant (female by
	# default), while NPC body variants come from their authored gender field.
	var body_variant := (
		String(profile.get("body_variant", "female")).to_lower()
		if is_player_character
		else ("male" if int(params.get("gender", 0)) == 1 else "female")
	)
	var model_path := ACTOR_FACTORY._resolve_character_model_path(character_id, profile, body_variant)
	# The profile's legacy "model" field points at player_avatar.glb, which is
	# not the body used by the live player actor. Match the actor factory's
	# explicit player-body selection so the manifest and runtime signatures
	# describe the same asset.
	if character_id in ["player", "player_avatar", "player_character", "main_character"]:
		model_path = (
			"res://art/characters/ara_runtime/ara_player_male_body.glb"
			if body_variant == "male"
			else "res://art/characters/ara_runtime/ara_player_female_body.glb"
		)
	if model_path.is_empty() or not ResourceLoader.exists(model_path):
		return _failure("Production body model is missing: " + model_path)
	var state: CharacterState
	if character_id in ["player", "player_avatar", "player_character", "main_character"]:
		state = CHARACTER_FACTORY.create_player_state(profile, character_id, Vector2i.ZERO)
	else:
		state = CHARACTER_FACTORY.create_npc_state(
			character_id,
			display_name,
			Vector2i.ZERO,
			profile,
			{}
		)
		# Preserve the canonical registry identity for deterministic allocation
		# and exceptions even when the factory's runtime state ID is a display alias.
		state.tags.append("garment_identity:" + character_id)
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
		if character_id in ["player", "player_avatar", "player_character", "main_character"]:
			return _failure("Player starting state produced no runtime garment requests; refusing to accept a stale player prebake.")
		return {"ok": true, "character": character_id, "garments": 0, "mesh_parts": 0, "skipped": "no runtime-generated starting garments"}

	var body_morph_required := BODY_SHAPING._has_active_body_morph(body_variant, appearances)
	actor.body_shape_signature = BODY_SHAPING.refresh_model(actor.model_root, body_variant, appearances)
	if actor.body_shape_signature.is_empty() and not body_morph_required:
		actor.body_shape_signature = PREBAKED_OUTFIT.base_body_shape_signature(body_variant)
	if actor.body_shape_signature.is_empty():
		actor.queue_free()
		await process_frame
		return _failure("Required body-shape morph could not be calculated.")
	var geometry_signatures: Dictionary = {}
	for garment_id in runtime_requests:
		geometry_signatures[garment_id] = actor._runtime_garment_geometry_signature(garment_id, runtime_requests[garment_id])

	# A matching garment signature is not sufficient if the manifest was baked
	# against a different body asset. In particular, the player once referenced
	# the legacy hollowmere/player_avatar.glb while the live actor uses the
	# Ara runtime player body. Force a rebuild whenever the body path or hash
	# differs from the exact production model configured above.
	var existing_manifest := _read_json(OUTPUT_ROOT.path_join(character_id).path_join("manifest.json"))
	var expected_body_hash := FileAccess.get_sha256(model_path)
	var manifest_cache_matches := (
		String(existing_manifest.get("body_asset", "")) == model_path
		and String(existing_manifest.get("body_sha256", "")) == expected_body_hash
		and int(existing_manifest.get("collision_correction_version", 0)) == COLLISION_CORRECTION_VERSION
	)

	# Fast path: let the production actor validate and attach the saved scene.
	# A complete signature match skips expensive garment geometry generation.
	actor.apply_equipment_visuals(state.equipped_item_data)
	await process_frame
	await process_frame
	var forced_ids := _forced_character_ids()
	var force_rebuild := character_id in forced_ids
	var cache_complete := manifest_cache_matches and not force_rebuild
	if force_rebuild:
		print("CHARACTER_STARTING_OUTFIT_FORCE_REBUILD " + character_id)
	for garment_id in runtime_requests:
		var cached_attachments: Array = actor.garment_attachments.get(garment_id, [])
		if cached_attachments.is_empty():
			cache_complete = false
			break
		for cached_value in cached_attachments:
			var cached_mesh := cached_value as MeshInstance3D
			if not is_instance_valid(cached_mesh) or not String(cached_mesh.name).begins_with("Prebaked_"):
				cache_complete = false
				break
		if not cache_complete:
			break
	if cache_complete:
		var cached_garments := runtime_requests.size()
		var cached_parts := 0
		for cached_list in actor.garment_attachments.values():
			cached_parts += cached_list.size()
		actor.queue_free()
		await process_frame
		_baked_characters += 1
		_baked_garments += cached_garments
		_baked_mesh_parts += cached_parts
		var cache_ms := float(Time.get_ticks_usec() - character_started_usec) / 1000.0
		print("CHARACTER_STARTING_OUTFIT_CACHE_HIT " + JSON.stringify({
			"character": character_id,
			"garments": cached_garments,
			"mesh_parts": cached_parts,
			"total_character_ms": cache_ms
		}))
		return {"ok": true, "character": character_id, "garments": cached_garments, "mesh_parts": cached_parts, "cached": true}
	# A stale or partial cache is not trusted. Remove anything the production
	# path attached/generated, then rebuild this character's complete outfit.
	for attachment_list in actor.garment_attachments.values():
		for attachment_value in attachment_list:
			if is_instance_valid(attachment_value):
				(attachment_value as Node).queue_free()
	actor.garment_attachments.clear()
	await process_frame
	var generation_started := Time.get_ticks_usec()
	var fitting_cache: Dictionary = {}
	var generated := GARMENT_GENERATOR.attach_equipped_garments(
		actor.model_root,
		body_variant,
		runtime_requests,
		fitting_cache
	)
	var generation_ms := float(Time.get_ticks_usec() - generation_started) / 1000.0
	# Preserve the generator's per-component collision measurements in the CI
	# artifact. A successful bake/attachment alone does not prove that the
	# leather cuirass and tassets cleared every fitted underlayer.
	if character_id == "tomlin_brask":
		var collision_reports: Array = actor.model_root.get_meta("ara_garment_collision_diagnostics", [])
		var leather_armour_reports: Array[Dictionary] = []
		for report_value in collision_reports:
			if report_value is Dictionary and String(report_value.get("garment_id", "")) == "leather_armor":
				leather_armour_reports.append(report_value)
		print("CHARACTER_STARTING_OUTFIT_COLLISION_DIAGNOSTICS " + JSON.stringify({
			"character": character_id,
			"garment": "leather_armor",
			"component_reports": leather_armour_reports
		}))
	var attachments: Dictionary = generated.get("attachments", {})
	if attachments.is_empty():
		# No currently supported starting garment could be baked for this actor.
		# This is a valid partial-coverage result: keep the existing runtime path
		# available and continue baking the rest of the authored NPC population.
		actor.queue_free()
		await process_frame
		print("CHARACTER_STARTING_OUTFIT_SKIPPED " + JSON.stringify({
			"character": character_id,
			"reason": String(generated.get("error", "No supported starting garment geometry was produced.")),
			"runtime_fallback_garments": runtime_requests.keys()
		}))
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
		"collision_correction_version": COLLISION_CORRECTION_VERSION,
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
			if not is_instance_valid(mesh):
				actor.queue_free()
				await process_frame
				return _failure("Production actor retained a freed garment attachment for " + garment_id)
			var mesh_name := String(mesh.name)
			if mesh.mesh == null or mesh.skin == null:
				actor.queue_free()
				await process_frame
				return _failure("Production actor attached an invalid or unskinned prebaked mesh for " + garment_id)
			if not mesh_name.begins_with("Prebaked_") and not mesh_name.begins_with("PrebakedWrenBra_"):
				actor.queue_free()
				await process_frame
				return _failure("Production actor did not use the prebake for %s: %s" % [garment_id, mesh_name])

	actor.queue_free()
	await process_frame
	_baked_characters += 1
	_baked_garments += garment_manifest.size()
	_baked_mesh_parts += character_mesh_parts
	print("CHARACTER_STARTING_OUTFIT_BAKED " + JSON.stringify({
		"character": character_id,
		"body": model_path,
		"garments": garment_manifest.keys(),
		"runtime_fallback_garments": deferred_garments,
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


func _forced_character_ids() -> Array[String]:
	var forced: Array[String] = []
	for argument in OS.get_cmdline_user_args():
		if not String(argument).begins_with("--force-characters="):
			continue
		var values := String(argument).trim_prefix("--force-characters=").split(",", false)
		for value in values:
			var character_id := String(value).strip_edges()
			if not character_id.is_empty() and character_id not in forced:
				forced.append(character_id)
	return forced


func _selected_character_ids() -> Array[String]:
	var selected: Array[String] = []
	for argument in OS.get_cmdline_user_args():
		if not String(argument).begins_with("--characters="):
			continue
		var values := String(argument).trim_prefix("--characters=").split(",", false)
		for value in values:
			var character_id := String(value).strip_edges()
			if not character_id.is_empty() and character_id not in selected:
				selected.append(character_id)
	return selected
