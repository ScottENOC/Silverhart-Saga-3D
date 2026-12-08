extends SkeletonModifier3D
## Test helper: records each named bone's local pose rotation once per skeleton modification pass.
## Used to verify that arm-reach planning respects its per-bone turn limit.

var bones: PackedStringArray = []
var history: Dictionary = {}


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	for bone in bones:
		var index := skeleton.find_bone(bone)
		if index < 0:
			continue
		if not history.has(bone):
			history[bone] = []
		history[bone].append(skeleton.get_bone_pose_rotation(index))
