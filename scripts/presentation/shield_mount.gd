extends Node3D
## Fits a shield to the left fist and forearm. The shield asset frame is:
## origin at fist centre; +X along handle; +Y toward elbow; +Z out of shield face.

const ArmRigBuilder := preload("res://scripts/posing/arm_rig_builder.gd")
const FingerGripLayer := preload("res://scripts/posing/finger_grip_layer.gd")
const HANDLE_RADIUS := 0.014
const HANDLE_HALF_LENGTH := 0.065

var _skeleton: Skeleton3D
var _hand := -1
var _forearm := -1
var _grip_local := Vector3.ZERO
var _dorsal_local := Vector3.ZERO
var _fingers: Node


static func create(skeleton: Skeleton3D) -> Node3D:
	var mount := (preload("res://scripts/presentation/shield_mount.gd") as GDScript).new() as Node3D
	if not mount._measure(skeleton):
		mount.free()
		return null
	return mount


func _measure(skeleton: Skeleton3D) -> bool:
	var bones := {}
	for joint in ["Hand", "ForeArm", "HandIndex1", "HandMiddle1", "HandPinky1", "HandThumb4"]:
		var index := ArmRigBuilder.find_bone(skeleton, ["Left" + joint, "mixamorig:Left" + joint])
		if index < 0:
			return false
		bones[joint] = index
	_skeleton = skeleton
	_hand = bones["Hand"]
	_forearm = bones["ForeArm"]
	var at := func(joint: String) -> Vector3:
		return skeleton.get_bone_global_rest(bones[joint]).origin
	var wrist: Vector3 = at.call("Hand")
	var index_base: Vector3 = at.call("HandIndex1")
	var pinky_base: Vector3 = at.call("HandPinky1")
	var thumb_tip: Vector3 = at.call("HandThumb4")
	var palm := (index_base - wrist).cross(pinky_base - wrist).normalized()
	if palm.dot(thumb_tip - wrist) < 0.0:
		palm = -palm
	var middle_base: Vector3 = at.call("HandMiddle1")
	var finger_direction := (middle_base - wrist).normalized()
	var grip := (index_base + pinky_base) * 0.5 + palm * 0.024 - finger_direction * 0.012
	var to_hand := skeleton.get_bone_global_rest(_hand).affine_inverse()
	_grip_local = to_hand * grip
	_dorsal_local = to_hand.basis * -palm
	return true


func _ready() -> void:
	# Portrait rendering duplicates the model, which drops script variables.
	if _skeleton == null and not (get_parent() is Skeleton3D and _measure(get_parent())):
		return
	_skeleton.skeleton_updated.connect(_follow)
	_follow()
	_close_fingers.call_deferred()


func _exit_tree() -> void:
	if _skeleton != null and _skeleton.skeleton_updated.is_connected(_follow):
		_skeleton.skeleton_updated.disconnect(_follow)


func _follow() -> void:
	var hand := _skeleton.get_bone_global_pose(_hand)
	var up := (_skeleton.get_bone_global_pose(_forearm).origin - hand.origin).normalized()
	var dorsal := hand.basis * _dorsal_local
	var out := (dorsal - up * dorsal.dot(up)).normalized()
	transform = Transform3D(Basis(up.cross(out), up, out), hand * _grip_local)


func _close_fingers() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	_fingers = FingerGripLayer.new()
	add_child(_fingers)
	if not _fingers.call("setup", _skeleton):
		return
	_follow()
	var to_hand := _skeleton.get_bone_global_pose(_hand).affine_inverse() * transform
	_fingers.call("grip", &"left", 1.0, {
		"bone": _skeleton.get_bone_name(_hand),
		"a": to_hand * Vector3(-HANDLE_HALF_LENGTH, 0.0, 0.0),
		"b": to_hand * Vector3(HANDLE_HALF_LENGTH, 0.0, 0.0),
		"radius": HANDLE_RADIUS,
	})
