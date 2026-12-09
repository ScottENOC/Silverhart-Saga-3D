extends RefCounted
## Configurable skeletal centre-of-mass proxy.
## This is an authored weighted-landmark estimate, not an anatomical mass simulation.
## Profile entries: {"bones": ["Hips", ...], "weight": positive_number, "offset": optional Vector3}.
## Bone positions are sampled from the current posed Skeleton3D and transformed into world space.

const EPSILON := 1e-8

static func estimate(skeleton: Skeleton3D, profile: Array) -> Dictionary:
	if skeleton == null or not is_instance_valid(skeleton) or not skeleton.is_inside_tree():
		return _fail("a live Skeleton3D inside the scene tree is required")
	if profile.is_empty():
		return _fail("at least one weighted landmark is required")

	var weighted_position := Vector3.ZERO
	var total_weight := 0.0
	var samples: Array = []
	for index in range(profile.size()):
		var entry: Variant = profile[index]
		if not (entry is Dictionary):
			return _fail("profile entry %d must be a Dictionary" % index)
		var aliases: Variant = entry.get("bones", [])
		if not (aliases is Array) or aliases.is_empty():
			return _fail("profile entry %d requires a non-empty bones alias array" % index)
		var weight := float(entry.get("weight", 0.0))
		if not is_finite(weight) or weight <= 0.0:
			return _fail("profile entry %d requires a finite positive weight" % index)
		var offset: Variant = entry.get("offset", Vector3.ZERO)
		if not (offset is Vector3):
			return _fail("profile entry %d offset must be a Vector3" % index)
		var bone := _find_bone(skeleton, aliases)
		if bone < 0:
			return _fail("profile entry %d could not resolve any bone alias: %s" % [index, ", ".join(aliases)])
		var bone_world: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(bone)
		var offset_vector: Vector3 = Vector3(offset)
		var landmark_world: Vector3 = bone_world * offset_vector
		weighted_position += landmark_world * weight
		total_weight += weight
		samples.append({
			"profile_index": index,
			"bone": skeleton.get_bone_name(bone),
			"weight": weight,
			"position_world": landmark_world,
		})
	if total_weight <= EPSILON:
		return _fail("profile has no usable total weight")
	return {
		"valid": true,
		"reason": "",
		"centre_of_mass_world": weighted_position / total_weight,
		"total_weight": total_weight,
		"sample_count": samples.size(),
		"samples": samples,
	}


static func _find_bone(skeleton: Skeleton3D, aliases: Array) -> int:
	for alias in aliases:
		var name := StringName(String(alias).strip_edges())
		if name == &"":
			continue
		var index := skeleton.find_bone(name)
		if index >= 0:
			return index
	return -1


static func _fail(reason: String) -> Dictionary:
	return {"valid": false, "reason": reason, "sample_count": 0, "samples": []}
