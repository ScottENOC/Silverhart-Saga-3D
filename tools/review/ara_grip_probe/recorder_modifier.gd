extends SkeletonModifier3D
## Probe helper: records global poses of named bones from inside the update pass (after earlier modifiers).

var bones: PackedStringArray = []
var poses := {}


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	for bone in bones:
		var index := skeleton.find_bone(bone)
		if index >= 0:
			poses[bone] = skeleton.get_bone_global_pose(index)
