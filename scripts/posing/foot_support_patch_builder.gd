extends RefCounted
## Converts an explicitly planted ankle anchor into a planar sole-support rectangle.
## Dimensions are authored/measured per footwear profile; this helper never guesses them.

static func build(
	anchor_world: Vector3,
	forward_world: Vector3,
	up_axis: Vector3 = Vector3.UP,
	profile: Dictionary = {}
) -> Dictionary:
	if up_axis.length_squared() <= 1e-8:
		return _fail("up_axis must be non-zero")
	var up := up_axis.normalized()
	var forward := forward_world - up * forward_world.dot(up)
	if forward.length_squared() <= 1e-8:
		return _fail("foot forward must have a non-zero component on the support plane")
	forward = forward.normalized()
	var heel := float(profile.get("heel_extent_m", -1.0))
	var toe := float(profile.get("toe_extent_m", -1.0))
	var half_width := float(profile.get("half_width_m", -1.0))
	if not is_finite(heel) or not is_finite(toe) or not is_finite(half_width):
		return _fail("foot profile dimensions must be finite")
	if heel <= 0.0 or toe <= 0.0 or half_width <= 0.0:
		return _fail("foot profile requires positive heel_extent_m, toe_extent_m and half_width_m")
	var lateral := forward.cross(up).normalized()
	if lateral.length_squared() <= 1e-8:
		return _fail("could not construct a lateral support axis")
	var heel_centre := anchor_world - forward * heel
	var toe_centre := anchor_world + forward * toe
	var vertices := [
		heel_centre - lateral * half_width,
		heel_centre + lateral * half_width,
		toe_centre + lateral * half_width,
		toe_centre - lateral * half_width,
	]
	return {
		"valid": true,
		"reason": "",
		"vertices_world": vertices,
		"anchor_world": anchor_world,
		"forward_world": forward,
		"up_axis": up,
		"heel_extent_m": heel,
		"toe_extent_m": toe,
		"half_width_m": half_width,
	}


static func _fail(reason: String) -> Dictionary:
	return {"valid": false, "reason": reason, "vertices_world": []}
