extends SkeletonModifier3D
## Test helper: records the global (skeleton-space) pose of named bones at the moment this modifier runs,
## i.e. after every modifier earlier in the skeleton's child order. Poses changed by modifiers are not
## visible from outside the update pass, so tests must read them from inside it.

var bones: PackedStringArray = []
var poses := {}


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	for bone in bones:
		var index := skeleton.find_bone(bone)
		if index >= 0:
			poses[bone] = skeleton.get_bone_global_pose(index)
