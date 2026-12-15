extends SceneTree
## A held shield is gripped by its handle, and unequipping releases the fingers.

const Actor := preload("res://scripts/presentation/ara_character_actor.gd")
const ArmRigBuilder := preload("res://scripts/posing/arm_rig_builder.gd")

var _actor: Node3D
var _skeleton: Skeleton3D
var _frame := 0
var _wrist_distance := -1.0


func _initialize() -> void:
	_actor = Actor.new()
	root.add_child(_actor)
	assert(_actor.configure("res://art/characters/companions/wren.glb"))


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 3:
		_skeleton = _actor._find_skeleton(_actor.model_root)
		_skeleton.skeleton_updated.connect(_measure)
		_equip()
	elif _frame == 20:
		var mount: Node3D = _actor.equipment_attachments["offhand"]
		assert(not mount is BoneAttachment3D, "shield is hung straight off a bone")
		assert(_wrist_distance > 0.04 and _wrist_distance < 0.15, "grip is not in the hand: %f" % _wrist_distance)
		for finger in ["Index", "Middle", "Ring"]:
			assert(mount.get("_fingers").call("result", &"left", finger).get("touching", false), "%s misses the handle" % finger)
		_actor.apply_equipment_visuals({})
	elif _frame == 23:
		assert(_skeleton.find_children("FingerGrip*", "SkeletonModifier3D", false, false).is_empty())
		_equip()
	elif _frame == 26:
		assert(_actor.equipment_attachments.has("offhand"))
		print("SHIELD_MOUNT_TEST: PASS")
		quit(0)
	return false


func _equip() -> void:
	_actor.apply_equipment_visuals({"offhand": {"id": "round_shield", "type": "shield"}})


func _measure() -> void:
	var mount: Node3D = _actor.equipment_attachments.get("offhand")
	if mount != null:
		var hand_bone := ArmRigBuilder.find_bone(_skeleton, ["LeftHand", "mixamorig:LeftHand"])
		assert(hand_bone >= 0, "Wren skeleton has no left hand bone")
		var wrist := _skeleton.get_bone_global_pose(hand_bone).origin
		_wrist_distance = wrist.distance_to(mount.position)
