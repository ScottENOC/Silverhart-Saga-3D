extends SkeletonModifier3D
## Test helper: stands in for a retargeter. Every pass it rewrites the given bones to rest * a rotation that
## changes deterministically each frame, so the pose is different on every frame (as a playing animation's is).
## The pose is a function of the ENGINE frame number, not of how many times this modifier has run: a skeleton
## can run extra modifier passes (for example when another modifier is toggled), and two skeletons must
## still receive identical poses on the same frame.

var bones: PackedStringArray = []
var amplitude_deg := 12.0


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	for i in range(bones.size()):
		var index := skeleton.find_bone(bones[i])
		if index < 0:
			continue
		var angle := deg_to_rad(amplitude_deg * sin(float(Engine.get_process_frames()) * 0.37 + float(i) * 1.1))
		var axis := Vector3(1.0, 0.3 * float(i % 3), 0.0).normalized()
		skeleton.set_bone_pose_rotation(index, skeleton.get_bone_rest(index).basis.get_rotation_quaternion() * Quaternion(axis, angle))
