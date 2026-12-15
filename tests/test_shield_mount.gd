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
	if not _actor.configure("res://art/characters/companions/wren.glb"):
		_fail("Could not configure production Wren actor")


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 3:
		_skeleton = _actor._find_skeleton(_actor.model_root)
		if _skeleton == null:
			_fail("Wren has no Skeleton3D")
			return false
		_skeleton.skeleton_updated.connect(_measure)
		_equip()
	elif _frame == 20:
		var mount: Node3D = _actor.equipment_attachments.get("offhand")
		if mount == null:
			_fail("Wooden shield did not create an offhand attachment")
			return false
		if mount is BoneAttachment3D:
			_fail("Shield is hung straight off a bone")
			return false
		if not (_wrist_distance > 0.04 and _wrist_distance < 0.15):
			_fail("Grip is not in the hand: %f" % _wrist_distance)
			return false
		var fingers: Node = mount.get("_fingers")
		if fingers == null:
			_fail("Shield mount did not create a finger grip layer")
			return false
		for finger in ["Index", "Middle", "Ring"]:
			var result: Variant = fingers.call("result", &"left", finger)
			if not result is Dictionary or not bool(result.get("touching", false)):
				_fail("%s misses the handle" % finger)
				return false
		_actor.apply_equipment_visuals({})
	elif _frame == 23:
		if not _skeleton.find_children("FingerGrip*", "SkeletonModifier3D", false, false).is_empty():
			_fail("Finger grip modifier remained after unequipping")
			return false
		_equip()
	elif _frame == 26:
		if not _actor.equipment_attachments.has("offhand"):
			_fail("Shield did not re-equip after release")
			return false
		print("SHIELD_MOUNT_TEST: PASS")
		quit(0)
	return false


func _equip() -> void:
	# Inventory item ID maps to the round_shield presentation GLB.
	_actor.apply_equipment_visuals({"offhand": {"id": "wooden_shield"}})


func _measure() -> void:
	var mount: Node3D = _actor.equipment_attachments.get("offhand")
	if mount != null:
		var hand_bone := ArmRigBuilder.find_bone(_skeleton, ["LeftHand", "mixamorig:LeftHand"])
		if hand_bone < 0:
			_fail("Wren skeleton has no left hand bone")
			return
		var wrist := _skeleton.get_bone_global_pose(hand_bone).origin
		_wrist_distance = wrist.distance_to(mount.position)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
