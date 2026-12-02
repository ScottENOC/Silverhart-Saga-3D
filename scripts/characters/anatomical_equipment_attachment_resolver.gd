extends RefCounted
class_name AnatomicalEquipmentAttachmentResolver
## Builds a stable equipment frame from an authored, deformation-aware skin region.
## The +Y axis is the prop's grip-to-tip axis. The outward surface normal controls
## the prop's lateral clearance/orientation; it does not override the requested axis.


static func make_surface_frame(
	position: Vector3,
	surface_normal: Vector3,
	long_axis: Vector3,
	normal_offset: float = 0.0
) -> Transform3D:
	if not position.is_finite() or not surface_normal.is_finite() or not long_axis.is_finite():
		return Transform3D.IDENTITY
	if surface_normal.length_squared() < 0.000001 or long_axis.length_squared() < 0.000001:
		return Transform3D.IDENTITY
	var y_axis := long_axis.normalized()
	var z_axis := surface_normal.normalized()
	z_axis = (z_axis - y_axis * z_axis.dot(y_axis)).normalized()
	if z_axis.length_squared() < 0.000001:
		var fallback := Vector3.RIGHT if absf(y_axis.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		z_axis = (fallback - y_axis * fallback.dot(y_axis)).normalized()
	var x_axis := y_axis.cross(z_axis).normalized()
	if x_axis.length_squared() < 0.000001:
		return Transform3D.IDENTITY
	z_axis = x_axis.cross(y_axis).normalized()
	var origin := position + surface_normal.normalized() * normal_offset
	return Transform3D(Basis(x_axis, y_axis, z_axis).orthonormalized(), origin)


static func is_down_and_back(frame: Transform3D, minimum_down: float = 0.65, minimum_back: float = 0.25) -> bool:
	var axis := frame.basis.y.normalized()
	return axis.y <= -minimum_down and axis.z <= -minimum_back
