extends Node
## Reusable pelvis translation layer. The foot IK layer must run after this layer
## so planted ankles remain fixed while the pelvis moves into a crouch.

const ModifierScript := preload("res://scripts/posing/pelvis_offset_modifier.gd")
const BoneFinder := preload("res://scripts/posing/arm_rig_builder.gd")

var skeleton: Skeleton3D
var modifier: SkeletonModifier3D

func setup(p_skeleton: Skeleton3D, overrides: Dictionary = {}) -> bool:
	teardown()
	skeleton = p_skeleton
	if skeleton == null or not skeleton.is_inside_tree():
		push_warning("PelvisOffsetLayer: skeleton must be inside the scene tree")
		return false
	var bone := BoneFinder.find_bone(skeleton, ["Hips", "Hip", "Pelvis"])
	if bone < 0:
		push_warning("PelvisOffsetLayer: no Hips/Hip/Pelvis bone was found")
		return false
	modifier = ModifierScript.new()
	modifier.name = "PelvisOffsetModifier"
	modifier.bone_index = bone
	modifier.speed_m_s = maxf(0.0, float(overrides.get("speed_m_s", 0.8)))
	skeleton.add_child(modifier)
	return true

func teardown() -> void:
	if is_instance_valid(modifier):
		modifier.queue_free()
	modifier = null

func _exit_tree() -> void:
	teardown()

func is_ready() -> bool:
	return is_instance_valid(modifier)

func set_offset(offset: Vector3, speed_m_s: float = 0.8) -> Dictionary:
	if not is_ready():
		return {"ok": false, "reason": "pelvis offset layer is not ready"}
	if not is_finite(offset.x) or not is_finite(offset.y) or not is_finite(offset.z):
		return {"ok": false, "reason": "pelvis offset must be finite"}
	modifier.target_offset = offset
	modifier.speed_m_s = maxf(0.0, speed_m_s)
	return {"ok": true, "reason": ""}

func clear(speed_m_s: float = 0.8) -> Dictionary:
	return set_offset(Vector3.ZERO, speed_m_s)

func chain_nodes() -> Array:
	return [modifier] if is_ready() else []
