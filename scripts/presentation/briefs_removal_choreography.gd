extends Node3D
## Presentation-only choreography for visibly removing one equipped briefs garment.
## The caller owns inventory mutation and supplies the existing camp backpack scene.
## Garment geometry is baked from the live skinned pose before the worn attachment is hidden.

const POSE_DIRECTOR := preload("res://scripts/posing/pose_director.gd")
const DEFAULT_BACKPACK_SCENE := "res://art/environment/camp/canvas_backpack_bedroll.glb"

signal stage_changed(stage: String)
signal completed(result: Dictionary)

var _running := false
var _cancel_requested := false
var _pose: Node
var _targets: Array[Node3D] = []
var _detached_pivot: Node3D
var _detached_meshes: Array[MeshInstance3D] = []
var _backpack: Node3D
var _actor: Node3D
var _actor_model: Node
var _garment_id := ""
var _original_visibility: Dictionary = {}
var _original_stowed: Dictionary = {}
var _original_prop_visibility: Dictionary = {}
var _inventory_commit: Callable
var _result: Dictionary = {}


## Play the removal. inventory_commit is called exactly once, after the garment is
## stowed visually. backpack_scene must be the existing camping backpack PackedScene.
## Options: duration_scale (default 1), hand_prop_slots (default weapon/offhand).
func play_removal(
	actor: Node3D,
	garment_id: String,
	backpack_scene: PackedScene,
	inventory_commit: Callable,
	options: Dictionary = {}
) -> Dictionary:
	if _running:
		return {"ok": false, "error": "a briefs-removal interaction is already running"}
	if actor == null or not is_instance_valid(actor):
		return {"ok": false, "error": "actor is unavailable"}
	if garment_id.is_empty() or not actor.get("garment_attachments") is Dictionary:
		return {"ok": false, "error": "actor or garment attachment data is invalid"}
	if backpack_scene == null:
		backpack_scene = load(DEFAULT_BACKPACK_SCENE) as PackedScene
	if backpack_scene == null or not inventory_commit.is_valid():
		return {"ok": false, "error": "camp backpack scene and inventory commit callback are required"}

	_running = true
	_cancel_requested = false
	_actor = actor
	_actor_model = actor
	_garment_id = garment_id
	_inventory_commit = inventory_commit
	_result = {"ok": false, "stages": [], "garment_id": garment_id}
	var scale := clampf(float(options.get("duration_scale", 1.0)), 0.25, 3.0)
	var attachments: Array = actor.get("garment_attachments").get(garment_id, [])
	if attachments.is_empty():
		return _finish_failure("no live mesh attachments exist for " + garment_id)
	for instance in attachments:
		if not is_instance_valid(instance) or not instance is MeshInstance3D:
			return _finish_failure("garment attachment contains an invalid mesh")
		_original_visibility[instance.get_instance_id()] = instance.visible
		if not instance.visible:
			return _finish_failure("equipped garment visual is already hidden")

	var skeleton: Skeleton3D = actor.call("_find_skeleton", actor.get("model_root"))
	if skeleton == null:
		return _finish_failure("character skeleton is unavailable")
	_pose = POSE_DIRECTOR.new()
	_pose.name = "BriefsRemovalPoseDirector"
	add_child(_pose)
	var pose_setup: Dictionary = _pose.call("setup", skeleton, {"id": "briefs_removal_" + str(get_instance_id())})
	if not bool(pose_setup.get("ok", false)) or not bool(pose_setup.get("reach_right", false)) or not bool(pose_setup.get("reach_left", false)):
		return _finish_failure("bilateral arm posing is unavailable: " + str(pose_setup))

	# Spawn the camping prop as a temporary presentation object, never an inventory item.
	_backpack = backpack_scene.instantiate() as Node3D
	if _backpack == null:
		return _finish_failure("camp backpack scene did not instantiate as Node3D")
	add_child(_backpack)
	_backpack.global_transform = actor.global_transform
	_backpack.global_position = actor.global_position + actor.global_basis * Vector3(0.48, 0.0, 0.12)
	_backpack.scale = Vector3.ONE * 0.72
	_set_stage("prepare_backpack")

	# Temporarily hide hand equipment while retaining its exact prior stowed state.
	var slots: Array = options.get("hand_prop_slots", ["weapon", "offhand"])
	var props: Dictionary = actor.get("equipment_attachments")
	if props is Dictionary:
		for slot_value in slots:
			var slot := String(slot_value)
			var prop: Variant = props.get(slot)
			if prop is Node3D and is_instance_valid(prop):
				_original_prop_visibility[slot] = prop.visible
				prop.visible = false

	# Bake each skinned mesh in its current animated pose. The baked ArrayMesh has
	# no live skin dependency, so it can safely follow the hand-held pivot.
	for source in attachments:
		var source_mesh := source as MeshInstance3D
		var baked: ArrayMesh = source_mesh.bake_mesh_from_current_skeleton_pose()
		if baked == null or baked.get_surface_count() == 0:
			return _finish_failure("could not bake the current visible garment pose")
		var detached := MeshInstance3D.new()
		detached.name = "Detached_" + garment_id
		detached.mesh = baked
		for surface in range(baked.get_surface_count()):
			var material := source_mesh.get_active_material(surface)
			if material != null:
				detached.set_surface_override_material(surface, material.duplicate())
		source_mesh.get_parent().add_child(detached)
		detached.global_transform = source_mesh.global_transform
		_detached_meshes.append(detached)
		source_mesh.visible = false

	_detached_pivot = Node3D.new()
	_detached_pivot.name = "BriefsGripPivot"
	add_child(_detached_pivot)
	_detached_pivot.global_position = _garment_world_centre(_detached_meshes)
	for detached in _detached_meshes:
		detached.reparent(_detached_pivot, true)

	# Waistband grip targets sit at either side of the garment's upper edge.
	var centre := _detached_pivot.global_position
	var right_target := _make_target("RightWaistGrip", centre + actor.global_basis * Vector3(0.12, 0.04, -0.03))
	var left_target := _make_target("LeftWaistGrip", centre + actor.global_basis * Vector3(-0.12, 0.04, -0.03))
	_targets = [right_target, left_target]
	var right_reach: Dictionary = _pose.call("reach", &"right", right_target)
	var left_reach: Dictionary = _pose.call("reach", &"left", left_target)
	if not bool(right_reach.get("ok", false)) or not bool(left_reach.get("ok", false)):
		return _finish_failure("hands could not reach the briefs waistband")
	_pose.call("grip", &"right", 0.9)
	_pose.call("grip", &"left", 0.9)
	await _wait(0.55 * scale)
	if _cancel_requested:
		return _finish_failure("cancelled while gripping waistband")
	_set_stage("grip_waistband")

	# Pull the detached garment down while the hands track its upper corners.
	var pull_start := _detached_pivot.global_position
	var pull_end := pull_start + actor.global_basis * Vector3(0.0, -0.43, 0.0)
	await _animate_pivot_and_hands(pull_end, 1.0 * scale, 0.04)
	if _cancel_requested:
		return _finish_failure("cancelled while pulling briefs down")
	_set_stage("pull_down")

	# Lower the actual detached garment to floor level and leave it there while
	# Wren steps clear. This is deliberately not a sideways hand-to-bag shortcut.
	var floor_position := actor.global_position + actor.global_basis * Vector3(0.0, 0.035, 0.28)
	await _animate_pivot_and_hands(floor_position, 0.55 * scale, 0.0)
	_pose.call("release_grip", &"right")
	_pose.call("release_grip", &"left")
	_pose.call("stop_reach", &"right")
	_pose.call("stop_reach", &"left")
	await _wait(0.25 * scale)
	_set_stage("briefs_on_floor")

	# Use the existing bilateral leg IK. Both feet are planted first; then each
	# ankle follows a lifted swing arc forward, one at a time, over the briefs.
	var capabilities: Dictionary = _pose.call("capabilities")
	if not bool(capabilities.get("legs", false)) or not bool(capabilities.get("feet", false)):
		return _finish_failure("Wren's live skeleton has no usable bilateral leg IK: " + str(capabilities))
	for side in [&"left", &"right"]:
		var planted: Dictionary = _pose.call("plant_foot", side)
		if not bool(planted.get("ok", false)):
			return _finish_failure("could not plant %s foot: %s" % [side, str(planted)])
	# Wren's idle stance is close to full leg extension. A forward step therefore
	# needs a little knee flexion first. Lower the pelvis while both feet are
	# anchored; the pelvis modifier runs before bilateral foot IK, so the feet
	# stay fixed while the knees bend and the legs gain reach margin.
	var crouch: Dictionary = _pose.call("adjust_pelvis", Vector3(0.0, -0.18, 0.0), 0.65)
	if not bool(crouch.get("ok", false)):
		return _finish_failure("could not flex the knees before stepping out: " + str(crouch))
	await _wait(0.45 * scale)
	for side in [&"left", &"right"]:
		var planted_result: Dictionary = _pose.get("foot_layer").call("result", side)
		if not bool(planted_result.get("valid", false)):
			return _finish_failure("%s foot could not remain planted while lowering the pelvis: %s" % [side, str(planted_result)])
	# Derive each step from the planted support anchor and the toe direction
	# discovered by LegRigBuilder. The anchor is the stable world-space contact
	# point; the pelvis crouch above creates the knee flexion needed for the step.
	var right_support: Dictionary = _pose.get("foot_layer").call("support_state", &"right")
	if not bool(right_support.get("active", false)):
		return _finish_failure("right foot did not establish a planted support anchor: " + str(right_support))
	var right_forward: Vector3 = _ground_plane_forward(right_support.get("forward_world", Vector3.ZERO))
	if right_forward.length_squared() <= 1e-8:
		return _finish_failure("right foot toe direction has no usable ground-plane component")
	var right_anchor: Vector3 = right_support.get("anchor_world", actor.global_position)
	var right_foot := right_anchor + right_forward * 0.16
	var right_step: Dictionary = _pose.call("step_foot", &"right", right_foot, 0.58 * scale, right_forward, 0.10)
	if not bool(right_step.get("ok", false)):
		return _finish_failure("right foot could not step out: " + str(right_step))
	await _wait(0.68 * scale)
	var right_result: Dictionary = _pose.get("foot_layer").call("result", &"right")
	if not bool(right_result.get("valid", false)):
		return _finish_failure("right foot IK failed during swing: " + str(right_result))
	var left_support: Dictionary = _pose.get("foot_layer").call("support_state", &"left")
	if not bool(left_support.get("active", false)):
		return _finish_failure("left foot did not establish a planted support anchor: " + str(left_support))
	var left_forward: Vector3 = _ground_plane_forward(left_support.get("forward_world", Vector3.ZERO))
	if left_forward.length_squared() <= 1e-8:
		return _finish_failure("left foot toe direction has no usable ground-plane component")
	var left_anchor: Vector3 = left_support.get("anchor_world", actor.global_position)
	var left_foot := left_anchor + left_forward * 0.16
	var left_step: Dictionary = _pose.call("step_foot", &"left", left_foot, 0.58 * scale, left_forward, 0.10)
	if not bool(left_step.get("ok", false)):
		return _finish_failure("left foot could not step out: " + str(left_step))
	await _wait(0.68 * scale)
	var left_result: Dictionary = _pose.get("foot_layer").call("result", &"left")
	if not bool(left_result.get("valid", false)):
		return _finish_failure("left foot IK failed during swing: " + str(left_result))
	_pose.call("release_foot", &"right")
	_pose.call("release_foot", &"left")
	_result["stepping"] = "bilateral_ik_with_lifted_swing"
	_set_stage("step_out")

	# Keep the knees flexed from the stepping phase while Wren bends forward
	# and reaches down together. Torso lean, pelvis drop and both arm
	# goals overlap, producing one coordinated full-body pickup rather than arm-only motion.
	var leaned: Dictionary = _pose.call("lean", 26.0, 0.0, 0.0)
	if not bool(leaned.get("ok", false)):
		return _finish_failure("could not coordinate torso lean for backpack pickup: " + str(leaned))
	var bag_target := _backpack.global_position + Vector3.UP * 0.48
	await _animate_pivot_and_hands(bag_target, 1.05 * scale, 0.02)
	_pose.call("lean", 0.0, 0.0, 0.0)
	_pose.call("adjust_pelvis", Vector3.ZERO, 0.65)
	await _wait(0.38 * scale)
	if _cancel_requested:
		return _finish_failure("cancelled while stowing briefs")
	_set_stage("stow_in_backpack")

	# Inventory mutation is the commit boundary: exactly once, after visual stow.
	var commit_result: Variant = _inventory_commit.call()
	if commit_result is bool and not commit_result:
		return _finish_failure("inventory commit callback rejected unequip")
	_result["inventory_committed"] = true
	_result["ok"] = true
	_result["stages"].append("cleanup")
	_cleanup(true)
	completed.emit(_result.duplicate(true))
	_running = false
	return _result.duplicate(true)


## The ankle-to-toe vector can slope down with the foot's authored pitch.
## A step travels along the ground plane; its vertical coordinate stays at the
## captured ankle height so the IK target does not drift below the leg's reach.
func _ground_plane_forward(direction: Vector3) -> Vector3:
	var planar := direction - Vector3.UP * direction.dot(Vector3.UP)
	return planar.normalized() if planar.length_squared() > 1e-8 else Vector3.ZERO


func cancel() -> void:
	_cancel_requested = true


func is_running() -> bool:
	return _running


func _make_target(target_name: String, world_position: Vector3) -> Node3D:
	var target := Node3D.new()
	target.name = target_name
	add_child(target)
	target.global_position = world_position
	return target


func _garment_world_centre(meshes: Array[MeshInstance3D]) -> Vector3:
	var points: Array[Vector3] = []
	for instance in meshes:
		if not is_instance_valid(instance) or instance.mesh == null:
			continue
		var bounds := instance.mesh.get_aabb()
		for corner in [
			bounds.position,
			bounds.position + Vector3(bounds.size.x, 0.0, 0.0),
			bounds.position + Vector3(0.0, bounds.size.y, 0.0),
			bounds.position + Vector3(0.0, 0.0, bounds.size.z),
			bounds.position + bounds.size
		]:
			points.append(instance.global_transform * corner)
	if points.is_empty():
		return _actor.global_position + Vector3.UP * 0.85
	var low := points[0]
	var high := points[0]
	for point in points:
		low = low.min(point)
		high = high.max(point)
	return (low + high) * 0.5


func _animate_pivot_and_hands(destination: Vector3, duration: float, hand_offset_y: float) -> void:
	if _detached_pivot == null or not is_instance_valid(_detached_pivot):
		return
	var start := _detached_pivot.global_position
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_detached_pivot, "global_position", destination, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for index in range(_targets.size()):
		var target := _targets[index]
		var side_offset := 0.12 if index == 0 else -0.12
		var wanted := destination + _actor.global_basis * Vector3(side_offset, hand_offset_y, -0.03)
		tween.tween_property(target, "global_position", wanted, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _set_stage(stage: String) -> void:
	_result["stages"].append(stage)
	stage_changed.emit(stage)


func _finish_failure(reason: String) -> Dictionary:
	_result["error"] = reason
	_result["ok"] = false
	_cleanup(false)
	_running = false
	completed.emit(_result.duplicate(true))
	return _result.duplicate(true)


func _cleanup(committed: bool) -> void:
	if _pose != null and is_instance_valid(_pose):
		_pose.call("relax")
		_pose.call("teardown")
		_pose.queue_free()
	_pose = null
	for target in _targets:
		if is_instance_valid(target):
			target.queue_free()
	_targets.clear()
	for mesh in _detached_meshes:
		if is_instance_valid(mesh):
			mesh.queue_free()
	_detached_meshes.clear()
	if _detached_pivot != null and is_instance_valid(_detached_pivot):
		_detached_pivot.queue_free()
	_detached_pivot = null
	if _backpack != null and is_instance_valid(_backpack):
		_backpack.queue_free()
	_backpack = null
	if is_instance_valid(_actor):
		if not committed:
			var garment_map: Dictionary = _actor.get("garment_attachments")
			for instance in garment_map.get(_garment_id, []):
				if is_instance_valid(instance):
					instance.visible = bool(_original_visibility.get(instance.get_instance_id(), true))
		var props: Dictionary = _actor.get("equipment_attachments")
		for slot in _original_prop_visibility:
			var prop: Variant = props.get(slot)
			if prop is Node3D and is_instance_valid(prop):
				prop.visible = bool(_original_prop_visibility[slot])
	_original_visibility.clear()
	_original_stowed.clear()
	_original_prop_visibility.clear()
	_inventory_commit = Callable()
	_actor = null
	_actor_model = null
	_garment_id = ""
