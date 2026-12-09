class_name ChoreographyDirector
extends Node
## Connects the generic choreography timeline to character presentation adapters.
## This layer only controls visual presentation and pose APIs; it never writes simulation state.

signal action_executed(event: Dictionary, result: Dictionary)
signal action_failed(event: Dictionary, reason: String)
signal sequence_completed(sequence_name: String, hold_final_pose: bool)
signal sequence_cancelled(sequence_name: String)

const Sequence := preload("res://scripts/posing/choreography_sequence.gd")
const RootMotionTrack := preload("res://scripts/posing/choreography_root_motion_track.gd")
const RootTrajectory := preload("res://scripts/posing/choreography_root_trajectory.gd")

var _timeline = Sequence.new()
var _actors: Dictionary = {}
var _root_tracks: Dictionary = {}
var _held_clips: Dictionary = {}
var _pose_scripts_started: Dictionary = {}
var _fail_fast := true
var _cleaning_up := false


func _ready() -> void:
	_timeline.action_due.connect(_on_action_due)
	_timeline.completed.connect(_on_sequence_completed)
	_timeline.cancelled.connect(_on_sequence_cancelled)


## Register explicit visual/posing adapters for a stable character ID.
## The presentation root is required; pose and animation adapters are optional.
func register_actor(actor_id: String, presentation: Node3D, pose_director: Node = null, animation_actor: Node = null) -> Dictionary:
	var key := actor_id.strip_edges()
	if key.is_empty():
		return _fail("actor id cannot be empty")
	if _timeline.is_playing() or _timeline.state() == "paused":
		return _fail("actors cannot be changed while a sequence is active")
	if _actors.has(key):
		return _fail("actor '%s' is already registered" % key)
	if presentation == null or not is_instance_valid(presentation):
		return _fail("actor '%s' needs a valid visual presentation root" % key)
	if pose_director != null and not is_instance_valid(pose_director):
		return _fail("actor '%s' has an invalid pose director" % key)
	if animation_actor != null and not is_instance_valid(animation_actor):
		return _fail("actor '%s' has an invalid animation adapter" % key)
	_actors[key] = {
		"presentation": presentation,
		"pose": pose_director,
		"animation": animation_actor,
	}
	return _ok()


func unregister_actor(actor_id: String) -> Dictionary:
	var key := actor_id.strip_edges()
	if _timeline.is_playing() or _timeline.state() == "paused":
		return _fail("actors cannot be removed while a sequence is active")
	if not _actors.has(key):
		return _fail("actor '%s' is not registered" % key)
	if _root_tracks.has(key):
		_root_tracks[key].cancel()
		_root_tracks.erase(key)
	_actors.erase(key)
	return _ok()


## Start a validated sequence. Time-zero actions are dispatched immediately.
func start(sequence: Dictionary, fail_fast: bool = true) -> Dictionary:
	if _timeline.is_playing() or _timeline.state() == "paused":
		return _fail("a choreography sequence is already active")
	_fail_fast = fail_fast
	_held_clips.clear()
	_pose_scripts_started.clear()
	var result: Dictionary = _timeline.start(sequence)
	if not bool(result.get("ok", false)):
		return result
	if _timeline.state() == "cancelled":
		return _fail("sequence was cancelled by a failed time-zero action")
	return _ok()


func advance(delta: float) -> Dictionary:
	# Advance already-running visual tracks before the timeline. The timeline may
	# complete during this delta and synchronously clean up its leases; advancing
	# first ensures a track receives its final delta before completion cleanup.
	_advance_root_tracks(delta)
	return _timeline.advance(delta)


func pause() -> bool:
	return _timeline.pause()


func resume() -> bool:
	return _timeline.resume()


func cancel() -> bool:
	return _timeline.cancel()


func state() -> String:
	return _timeline.state()


func sequence_time() -> float:
	return _timeline.time()


func registered_actor_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for key in _actors:
		ids.append(String(key))
	ids.sort()
	return ids


func _process(delta: float) -> void:
	if _timeline.is_playing():
		advance(delta)


func _on_action_due(event: Dictionary, _cycle_index: int) -> void:
	var actor_id := String(event.get("actor", ""))
	if not _actors.has(actor_id):
		_handle_action_failure(event, "actor '%s' is not registered" % actor_id)
		return
	var actor: Dictionary = _actors[actor_id]
	var payload: Dictionary = event.get("payload", {})
	var result := _dispatch_action(actor_id, actor, String(event.get("action", "")), payload)
	if bool(result.get("ok", false)):
		action_executed.emit(event.duplicate(true), result.duplicate(true))
	else:
		_handle_action_failure(event, String(result.get("reason", "action failed")))


func _dispatch_action(actor_id: String, actor: Dictionary, action: String, payload: Dictionary) -> Dictionary:
	var pose: Node = actor["pose"]
	var animation: Node = actor["animation"]
	var presentation: Node3D = actor["presentation"]
	match action:
		"pose_script":
			if not _has_method(pose, "play"):
				return _fail("actor '%s' has no PoseDirector.play adapter" % actor_id)
			var script_value: Variant = payload.get("script", null)
			if not (script_value is Dictionary):
				return _fail("pose_script action needs a Dictionary payload.script")
			var played: Dictionary = pose.call("play", script_value)
			if bool(played.get("ok", false)):
				_pose_scripts_started[actor_id] = true
			return played
		"stop_pose_script":
			if not _has_method(pose, "stop_script"):
				return _fail("actor '%s' has no PoseDirector.stop_script adapter" % actor_id)
			pose.call("stop_script")
			_pose_scripts_started.erase(actor_id)
			return _ok()
		"play_clip":
			if not _has_method(animation, "start_interaction_animation"):
				return _fail("actor '%s' has no interaction-animation adapter" % actor_id)
			var tokens_value: Variant = payload.get("tokens", [])
			if not (tokens_value is Array) or tokens_value.is_empty():
				return _fail("play_clip action needs a non-empty tokens Array")
			var tokens: Array[String] = []
			for token in tokens_value:
				if not (token is String) or String(token).strip_edges().is_empty():
					return _fail("play_clip tokens must be non-empty strings")
				tokens.append(String(token))
			var fade_value: Variant = payload.get("fade", 0.12)
			if not (fade_value is int or fade_value is float):
				return _fail("play_clip fade must be a number")
			var fade := float(fade_value)
			if not is_finite(fade) or fade < 0.0:
				return _fail("play_clip fade must be finite and non-negative")
			var clip_result: Dictionary = animation.call("start_interaction_animation", tokens, fade)
			if bool(clip_result.get("ok", false)) and bool(payload.get("hold_final_pose", false)):
				_held_clips[actor_id] = String(clip_result.get("clip", ""))
			return clip_result
		"hold_clip":
			if not _has_method(animation, "hold_current_animation_at_end"):
				return _fail("actor '%s' has no hold-current-animation adapter" % actor_id)
			var clip_name := String(payload.get("clip", ""))
			if not bool(animation.call("hold_current_animation_at_end", clip_name)):
				return _fail("actor '%s' could not hold the requested animation" % actor_id)
			return _ok()
		"plant_foot":
			return _pose_call(pose, "plant_foot", [StringName(payload.get("side", ""))], actor_id)
		"step_foot":
			if not payload.has("target"):
				return _fail("step_foot action needs payload.target")
			var direction: Variant = _vector3(payload.get("foot_forward", Vector3.ZERO))
			if direction == null:
				return _fail("step_foot foot_forward must be a finite Vector3 or three-number Array")
			var duration_value: Variant = payload.get("duration", 0.25)
			if not (duration_value is int or duration_value is float) or not is_finite(float(duration_value)) or float(duration_value) < 0.0:
				return _fail("step_foot duration must be finite and non-negative")
			return _pose_call(pose, "step_foot", [
				StringName(payload.get("side", "")),
				payload["target"],
				float(duration_value),
				direction,
			], actor_id)
		"release_foot":
			return _pose_call(pose, "release_foot", [StringName(payload.get("side", ""))], actor_id)
		"relax":
			return _pose_call(pose, "relax", [], actor_id)
		"acquire_root":
			if not presentation.has_method("acquire_choreography_motion"):
				return _fail("actor '%s' presentation does not support choreography root leases" % actor_id)
			return _ok()
		"set_root_relative":
			var target_actor_id := String(payload.get("target_actor", "")).strip_edges()
			if target_actor_id.is_empty() or not _actors.has(target_actor_id):
				return _fail("set_root_relative needs a registered target_actor")
			var target_actor: Dictionary = _actors[target_actor_id]
			var target_presentation: Node3D = target_actor.get("presentation")
			if not is_instance_valid(target_presentation):
				return _fail("set_root_relative target actor presentation is unavailable")
			var offset_value: Variant = _vector3(payload.get("offset", Vector3.ZERO))
			if offset_value == null:
				return _fail("set_root_relative offset must be a finite Vector3 or three-number Array")
			var yaw_offset_value: Variant = payload.get("yaw_offset", 0.0)
			if not (yaw_offset_value is int or yaw_offset_value is float) or not is_finite(float(yaw_offset_value)):
				return _fail("set_root_relative yaw_offset must be a finite number")
			var relative_transform := Transform3D(Basis(Vector3.UP, float(yaw_offset_value)), offset_value)
			var world_target: Transform3D = target_presentation.global_transform * relative_transform
			var relative_payload := {
				"position": world_target.origin,
				"yaw": world_target.basis.get_euler().y,
				"duration": payload.get("duration", 0.25),
				"easing": payload.get("easing", RootTrajectory.EASING_LINEAR),
			}
			return _dispatch_action(actor_id, actor, "set_root", relative_payload)
		"set_root":
			if _root_tracks.has(actor_id):
				return _fail("actor '%s' already has an active root trajectory" % actor_id)
			var position_value: Variant = payload.get("position", presentation.global_position)
			var position: Variant = _vector3(position_value)
			if position == null:
				return _fail("set_root position must be a finite Vector3 or three-number Array")
			var yaw_value: Variant = payload.get("yaw", presentation.global_rotation.y)
			if not (yaw_value is int or yaw_value is float) or not is_finite(float(yaw_value)):
				return _fail("set_root yaw must be a finite number")
			var duration_value: Variant = payload.get("duration", 0.25)
			if not (duration_value is int or duration_value is float) or not is_finite(float(duration_value)) or float(duration_value) <= 0.0:
				return _fail("set_root duration must be finite and greater than zero")
			var easing := String(payload.get("easing", RootTrajectory.EASING_LINEAR))
			var target := presentation.global_transform
			target.origin = position
			target.basis = Basis(Vector3.UP, float(yaw_value))
			var track = RootMotionTrack.new()
			var started: Dictionary = track.begin(
				presentation,
				_root_owner(actor_id),
				target,
				float(duration_value),
				easing
			)
			if bool(started.get("ok", false)):
				_root_tracks[actor_id] = track
			return started
		"release_root":
			if not _root_tracks.has(actor_id):
				return _ok()
			var track = _root_tracks[actor_id]
			track.cancel()
			_root_tracks.erase(actor_id)
			return _ok()
		_:
			return _fail("unsupported choreography action '%s'" % action)
	return _fail("unhandled choreography action '%s'" % action)


func _pose_call(pose: Node, method: String, arguments: Array, actor_id: String) -> Dictionary:
	if not _has_method(pose, method):
		return _fail("actor '%s' has no PoseDirector.%s adapter" % [actor_id, method])
	var result: Variant = pose.callv(method, arguments)
	return result if result is Dictionary else _fail("PoseDirector.%s returned an invalid result" % method)


func _handle_action_failure(event: Dictionary, reason: String) -> void:
	action_failed.emit(event.duplicate(true), reason)
	if _fail_fast and _timeline.is_playing():
		_timeline.cancel()


func _on_sequence_completed(name: String, hold_final_pose: bool) -> void:
	for actor_id in _held_clips.keys():
		var actor: Dictionary = _actors.get(actor_id, {})
		var animation: Node = actor.get("animation")
		var clip_name := String(_held_clips[actor_id])
		if is_instance_valid(animation) and animation.has_method("hold_current_animation_at_end"):
			animation.call("hold_current_animation_at_end", clip_name)
	_cleanup_sequence()
	sequence_completed.emit(name, hold_final_pose)


func _on_sequence_cancelled(name: String) -> void:
	_cleanup_sequence()
	sequence_cancelled.emit(name)


func _cleanup_sequence() -> void:
	if _cleaning_up:
		return
	_cleaning_up = true
	for actor_id in _root_tracks.keys().duplicate():
		var track = _root_tracks[actor_id]
		track.cancel()
	_root_tracks.clear()
	for actor_id in _pose_scripts_started.keys():
		var actor: Dictionary = _actors.get(actor_id, {})
		var pose: Node = actor.get("pose")
		if is_instance_valid(pose) and pose.has_method("stop_script"):
			pose.call("stop_script")
	_pose_scripts_started.clear()
	_held_clips.clear()
	_cleaning_up = false


func _advance_root_tracks(delta: float) -> void:
	for actor_id in _root_tracks.keys().duplicate():
		var track = _root_tracks[actor_id]
		var result: Dictionary = track.advance(delta)
		if not bool(result.get("ok", false)):
			_root_tracks.erase(actor_id)
			var event := {"actor": actor_id, "action": "set_root"}
			var reason := String(result.get("reason", "root trajectory failed"))
			action_failed.emit(event, reason)
			if _fail_fast and _timeline.is_playing():
				_timeline.cancel()
		elif bool(result.get("completed", false)):
			_root_tracks.erase(actor_id)


func _root_owner(actor_id: String) -> StringName:
	return StringName("choreography_%s_%s" % [get_instance_id(), actor_id])


func _has_method(target: Object, method: String) -> bool:
	return is_instance_valid(target) and target.has_method(method)


func _vector3(value: Variant) -> Variant:
	if value is Vector3:
		var vector: Vector3 = value
		return vector if is_finite(vector.x) and is_finite(vector.y) and is_finite(vector.z) else null
	if value is Array and value.size() == 3:
		for component in value:
			if not (component is int or component is float) or not is_finite(float(component)):
				return null
		var array_vector := Vector3(float(value[0]), float(value[1]), float(value[2]))
		return array_vector if is_finite(array_vector.x) and is_finite(array_vector.y) and is_finite(array_vector.z) else null
	return null


func _ok() -> Dictionary:
	return {"ok": true, "reason": ""}


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
