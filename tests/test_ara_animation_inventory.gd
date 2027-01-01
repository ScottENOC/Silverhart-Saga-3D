extends SceneTree
## Read-only inventory of the shared Ara animation carrier.
## Produces a complete clip/track report and samples carrier-node and root/hips/pelvis
## transforms at each clip's first and last frame. This is an audit tool, not runtime code.

const ACTOR_SCRIPT := preload("res://scripts/presentation/ara_character_actor.gd")
const BODY_PATH := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const MALE_BODY_PATH := "res://art/characters/ara_runtime/ara_player_male_body.glb"
const REPORT_PATH := "res://build/ara_animation_inventory.json"

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(actor)
	_check(actor.configure(BODY_PATH), "Ara actor configures with the shared animation carrier")
	_check(actor.animation_player != null, "Ara actor exposes its animation player")
	_check(actor.animation_source_root != null, "Ara actor exposes the shared animation source root")
	if actor.animation_player == null or actor.animation_source_root == null:
		_finish()
		return

	await process_frame
	var source_root := actor.animation_source_root as Node3D
	var source_skeleton := _find_skeleton(source_root)
	var target_skeleton := _find_skeleton(actor.model_root) if actor.model_root != null else null
	var player := actor.animation_player as AnimationPlayer
	_check(source_skeleton != null, "Carrier exposes a source Skeleton3D")
	_check(target_skeleton != null, "Visible character retains its native Skeleton3D")
	_check(player != null and not player.get_animation_list().is_empty(), "Carrier exposes animation clips")
	if source_skeleton == null or target_skeleton == null or player == null:
		_finish()
		return

	var root_bones: Array[Dictionary] = []
	var motion_bones: Array[Dictionary] = []
	for bone_index in range(source_skeleton.get_bone_count()):
		var bone_name := String(source_skeleton.get_bone_name(bone_index))
		var parent_index := source_skeleton.get_bone_parent(bone_index)
		if parent_index < 0:
			root_bones.append({"index": bone_index, "name": bone_name})
		if parent_index < 0 or bone_name.to_lower().contains("root") or bone_name.to_lower().contains("hips") or bone_name.to_lower().contains("pelvis"):
			motion_bones.append({"index": bone_index, "name": bone_name, "parent": parent_index})

	var source_bone_inventory := _bone_inventory(source_skeleton)
	var target_bone_inventory := _bone_inventory(target_skeleton)
	var compatible_bone_pairs := _compatible_retarget_pairs(source_skeleton, target_skeleton)

	# Verify the same carrier against the male player body as well. This is a
	# compatibility inventory only; companion-specific rigs remain a separate
	# coverage question.
	var male_actor := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(male_actor)
	_check(male_actor.configure(MALE_BODY_PATH), "Male Ara actor configures with the shared animation carrier")
	await process_frame
	var male_source_skeleton := _find_skeleton(male_actor.animation_source_root) if male_actor.animation_source_root != null else null
	var male_target_skeleton := _find_skeleton(male_actor.model_root) if male_actor.model_root != null else null
	_check(male_source_skeleton != null, "Male actor exposes a source animation skeleton")
	_check(male_target_skeleton != null, "Male actor retains its native skeleton")
	var male_bone_pairs: Array[Dictionary] = []
	var male_source_bones: Array[Dictionary] = []
	var male_target_bones: Array[Dictionary] = []
	if male_source_skeleton != null and male_target_skeleton != null:
		male_source_bones = _bone_inventory(male_source_skeleton)
		male_target_bones = _bone_inventory(male_target_skeleton)
		male_bone_pairs = _compatible_retarget_pairs(male_source_skeleton, male_target_skeleton)

	var report := {
		"schema_version": 2,
		"source_asset": "art/characters/ara_runtime/ara_person_benchmark.glb",
		"visible_body_asset": BODY_PATH,
		"animation_player_root_node": str(player.root_node),
		"source_bone_count": source_skeleton.get_bone_count(),
		"target_bone_count": target_skeleton.get_bone_count(),
		"compatible_retarget_bone_count": compatible_bone_pairs.size(),
		"source_bones": source_bone_inventory,
		"target_bones": target_bone_inventory,
		"compatible_retarget_bones": compatible_bone_pairs,
		"male_visible_body_asset": MALE_BODY_PATH,
		"male_source_bone_count": male_source_bones.size(),
		"male_target_bone_count": male_target_bones.size(),
		"male_compatible_retarget_bone_count": male_bone_pairs.size(),
		"male_source_bones": male_source_bones,
		"male_target_bones": male_target_bones,
		"male_compatible_retarget_bones": male_bone_pairs,
		"source_top_level_bones": root_bones,
		"candidate_motion_bones": motion_bones,
		"clips": []
	}

	for clip_value in player.get_animation_list():
		var clip_name := String(clip_value)
		var animation := player.get_animation(StringName(clip_name))
		if animation == null:
			continue
		var tracks: Array[Dictionary] = []
		var root_track_candidates: Array[Dictionary] = []
		for track_index in range(animation.get_track_count()):
			var track_type := animation.track_get_type(track_index)
			var track_path := str(animation.track_get_path(track_index))
			var key_count := animation.track_get_key_count(track_index)
			var first_value: Variant = animation.track_get_key_value(track_index, 0) if key_count > 0 else null
			var last_value: Variant = animation.track_get_key_value(track_index, key_count - 1) if key_count > 0 else null
			var is_root_candidate := _is_motion_track(track_path, motion_bones)
			var is_node_transform_track := _is_node_transform_track(track_path, track_type)
			var track_data := {
				"index": track_index,
				"path": track_path,
				"type": _track_type_name(track_type),
				"key_count": key_count,
				"first_key_time": animation.track_get_key_time(track_index, 0) if key_count > 0 else null,
				"last_key_time": animation.track_get_key_time(track_index, key_count - 1) if key_count > 0 else null,
				"first_value": _serialise_value(first_value),
				"last_value": _serialise_value(last_value),
				"root_motion_candidate": is_root_candidate,
				"node_transform_track": is_node_transform_track
			}
			if is_root_candidate or is_node_transform_track:
				var key_samples: Array[Dictionary] = []
				for key_index in range(key_count):
					key_samples.append({
						"time": animation.track_get_key_time(track_index, key_index),
						"value": _serialise_value(animation.track_get_key_value(track_index, key_index))
					})
				track_data["all_key_samples"] = key_samples
				root_track_candidates.append(track_data.duplicate(true))
			tracks.append(track_data)

		player.play(clip_name, 0.0)
		player.pause()
		player.seek(0.0, true)
		player.advance(0.0)
		var node_start := _capture_node_transforms(source_root)
		var bone_start := _capture_motion_bones(source_skeleton, motion_bones)
		player.seek(maxf(0.0, animation.length - 0.001), true)
		player.advance(0.0)
		var node_end := _capture_node_transforms(source_root)
		var bone_end := _capture_motion_bones(source_skeleton, motion_bones)

		var clip_report := {
			"name": clip_name,
			"duration_seconds": animation.length,
			"loop_mode": _loop_mode_name(animation.loop_mode),
			"track_count": animation.get_track_count(),
			"tracks": tracks,
			"root_track_candidates": root_track_candidates,
			"carrier_node_transform_deltas": _transform_deltas(node_start, node_end),
			"root_hips_pelvis_bone_deltas": _transform_deltas(bone_start, bone_end)
		}
		(report["clips"] as Array).append(clip_report)

	var directory := ProjectSettings.globalize_path("res://build")
	DirAccess.make_dir_recursive_absolute(directory)
	var output_path := ProjectSettings.globalize_path(REPORT_PATH)
	var file := FileAccess.open(output_path, FileAccess.WRITE)
	_check(file != null, "Inventory report can be written")
	if file != null:
		file.store_string(JSON.stringify(report, "\t") + "\n")
		file.close()
		print("ARA_ANIMATION_INVENTORY_PATH=", output_path)

	print("ARA_ANIMATION_INVENTORY clips=%d source_bones=%d female_target_bones=%d female_mapped=%d male_target_bones=%d male_mapped=%d root_bones=%s motion_bones=%s" % [
		(report["clips"] as Array).size(),
		source_skeleton.get_bone_count(),
		target_skeleton.get_bone_count(),
		compatible_bone_pairs.size(),
		male_target_bones.size(),
		male_bone_pairs.size(),
		str(root_bones),
		str(motion_bones)
	])
	for clip in report["clips"]:
		print("ARA_ANIMATION_CLIP name=%s duration=%.3f loop=%s tracks=%d root_candidates=%d node_deltas=%d bone_deltas=%d" % [
			clip["name"], float(clip["duration_seconds"]), clip["loop_mode"], int(clip["track_count"]),
			(clip["root_track_candidates"] as Array).size(),
			(clip["carrier_node_transform_deltas"] as Dictionary).size(),
			(clip["root_hips_pelvis_bone_deltas"] as Dictionary).size()
		])
	_finish()


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null



func _compatible_retarget_pairs(source: Skeleton3D, target: Skeleton3D) -> Array[Dictionary]:
	var pairs: Array[Dictionary] = []
	for source_entry in _bone_inventory(source):
		var target_index := target.find_bone(StringName(source_entry["name"]))
		if target_index < 0:
			continue
		var target_parent := target.get_bone_parent(target_index)
		var target_parent_name := String(target.get_bone_name(target_parent)) if target_parent >= 0 else ""
		if target_parent_name != String(source_entry["parent_name"]):
			continue
		pairs.append({
			"source_index": int(source_entry["index"]),
			"target_index": target_index,
			"name": String(source_entry["name"])
		})
	return pairs


func _bone_inventory(skeleton: Skeleton3D) -> Array[Dictionary]:
	var inventory: Array[Dictionary] = []
	for bone_index in range(skeleton.get_bone_count()):
		var parent_index := skeleton.get_bone_parent(bone_index)
		var bone_name := String(skeleton.get_bone_name(bone_index))
		var parent_name := String(skeleton.get_bone_name(parent_index)) if parent_index >= 0 else ""
		var lower := bone_name.to_lower()
		var role := "other"
		if lower.contains("foot") or lower.contains("ankle") or lower.contains("toe"):
			role = "foot"
		elif lower.contains("leg") or lower.contains("thigh") or lower.contains("calf") or lower.contains("knee"):
			role = "leg"
		elif lower.contains("hand") or lower.contains("wrist") or lower.contains("finger") or lower.contains("thumb"):
			role = "hand"
		elif lower.contains("arm") or lower.contains("shoulder") or lower.contains("elbow"):
			role = "arm"
		elif lower.contains("root") or lower.contains("hips") or lower.contains("pelvis"):
			role = "root_pelvis"
		inventory.append({
			"index": bone_index,
			"name": bone_name,
			"parent_index": parent_index,
			"parent_name": parent_name,
			"role_hint": role
		})
	return inventory


func _capture_node_transforms(node: Node3D) -> Dictionary:
	var captured: Dictionary = {}
	_capture_node_transforms_recursive(node, node, captured)
	return captured


func _capture_node_transforms_recursive(node: Node, root_node: Node, captured: Dictionary) -> void:
	if node is Node3D:
		var spatial := node as Node3D
		captured[str(root_node.get_path_to(spatial))] = spatial.transform
	for child in node.get_children():
		_capture_node_transforms_recursive(child, root_node, captured)


func _capture_motion_bones(skeleton: Skeleton3D, bones: Array[Dictionary]) -> Dictionary:
	var captured: Dictionary = {}
	for entry in bones:
		var index := int(entry["index"])
		captured[String(entry["name"])] = skeleton.get_bone_pose(index)
	return captured


func _transform_deltas(start: Dictionary, finish: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in start:
		if not finish.has(key):
			continue
		var first: Variant = start[key]
		var last: Variant = finish[key]
		if first is Transform3D and last is Transform3D:
			var a: Transform3D = first
			var b: Transform3D = last
			var angle := rad_to_deg(a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion()))
			var distance := a.origin.distance_to(b.origin)
			if distance > 0.0001 or angle > 0.01:
				result[key] = {"translation_delta_m": distance, "rotation_delta_degrees": angle,
					"start_origin": _serialise_value(a.origin), "end_origin": _serialise_value(b.origin)}
	return result


func _is_motion_track(path: String, motion_bones: Array[Dictionary]) -> bool:
	var lower := path.to_lower()
	if lower.contains("root") or lower.contains("hips") or lower.contains("pelvis"):
		return true
	for bone in motion_bones:
		if lower.ends_with(":" + String(bone["name"]).to_lower()):
			return true
	return false


func _is_node_transform_track(path: String, track_type: int) -> bool:
	if track_type not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
		return false
	var lower := path.to_lower()
	return lower.ends_with(":position") or lower.ends_with(":rotation") or lower.ends_with(":scale")


func _track_type_name(track_type: int) -> String:
	match track_type:
		Animation.TYPE_VALUE: return "value"
		Animation.TYPE_POSITION_3D: return "position_3d"
		Animation.TYPE_ROTATION_3D: return "rotation_3d"
		Animation.TYPE_SCALE_3D: return "scale_3d"
		Animation.TYPE_BLEND_SHAPE: return "blend_shape"
		Animation.TYPE_METHOD: return "method"
		Animation.TYPE_BEZIER: return "bezier"
		Animation.TYPE_AUDIO: return "audio"
		Animation.TYPE_ANIMATION: return "animation"
		_: return "unknown_%d" % track_type


func _loop_mode_name(loop_mode: int) -> String:
	match loop_mode:
		Animation.LOOP_NONE: return "none"
		Animation.LOOP_LINEAR: return "linear"
		Animation.LOOP_PINGPONG: return "ping_pong"
		_: return "unknown_%d" % loop_mode


func _serialise_value(value: Variant) -> Variant:
	if value is Vector3:
		return [value.x, value.y, value.z]
	if value is Quaternion:
		return [value.x, value.y, value.z, value.w]
	if value is Transform3D:
		return {"origin": _serialise_value(value.origin), "basis": [
			_serialise_value(value.basis.x), _serialise_value(value.basis.y), _serialise_value(value.basis.z)
		]}
	if value is StringName or value is NodePath:
		return str(value)
	if value == null or value is String or value is int or value is float or value is bool:
		return value
	return str(value)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)


func _finish() -> void:
	if not failures.is_empty():
		push_error("ARA_ANIMATION_INVENTORY_TEST: %d failure(s)" % failures.size())
		quit(1)
		return
	print("ARA_ANIMATION_INVENTORY_TEST: PASS")
	quit(0)
