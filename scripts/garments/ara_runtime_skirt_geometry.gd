class_name AraRuntimeSkirtGeometry
extends RefCounted
## Native port of the Silverhart skirt builder in vendor/src/core/garments/skirt.ts
## and the hull-loft skirt primitive in garments/kit.ts.
## Hem flare is applied before inter-ring monotonicity checks to avoid cumulative expansion.

static func build(body: AraRuntimeBody, length_cm: float = 45.0, arc: Variant = null, samples: int = 64, hem_width_multiplier: float = 1.0) -> Dictionary:
	if body == null or body.info.size() != body.regions.size():
		return _failure("Skirt builder requires a complete Ara body coordinate model.")
	if not is_finite(length_cm) or length_cm < 15.0 or length_cm > 120.0:
		return _failure("Skirt length must be between 15 and 120 cm.")
	if not is_finite(hem_width_multiplier) or hem_width_multiplier < 1.0 or hem_width_multiplier > 1.8:
		return _failure("Skirt hem width multiplier must be between 1.0 and 1.8.")
	var ankle_y := (body.joint("foot.L____head").y + body.joint("foot.R____head").y) * 0.5
	var hip_y := float(body.landmarks.get("hip_y", 0.0))
	var neck_y := float(body.landmarks.get("neck_y", 0.0))
	var torso_z := float(body.landmarks.get("torso_z", 0.0))
	var y_top := hip_y + (neck_y - hip_y) * 0.12
	var y_bottom := y_top - length_cm * 0.1
	if y_bottom < ankle_y - 0.8:
		return _failure("Requested skirt length extends more than 8 cm below the ankle.")
	if y_top <= y_bottom:
		return _failure("Skirt landmarks produced an invalid top/bottom range.")
	var source_points: Array[Vector3] = []
	for vertex in range(body.info.size()):
		var region := int(body.info[vertex].get("region", 255))
		if region in [AraRuntimeBody.REGION_TORSO, AraRuntimeBody.REGION_HIPS, AraRuntimeBody.REGION_UPPERLEG, AraRuntimeBody.REGION_LOWERLEG]:
			source_points.append(body.p(vertex))
	if source_points.size() < 3:
		return _failure("Skirt builder could not find trunk and leg surface points.")

	var ring_count := maxi(3, ceili((y_top - y_bottom) / 0.3))
	var rings: Array = []
	var centre := Vector3.ZERO
	for row in range(ring_count + 1):
		var y := y_top + ((y_bottom - y_top) * float(row)) / float(ring_count)
		var ring_options := {"samples": samples, "offset": 0.12 + 0.075 * (y_top - y)}
		if arc != null:
			ring_options["arc"] = arc
		var ring := _adaptive_ring(source_points, Vector3(0.0, y, torso_z), ring_options)
		if ring.is_empty():
			return _failure("Skirt hull ring missing at row %d/%d (y=%.4f dm)." % [row, ring_count, y])
		if row == 0:
			var centre_options := {"samples": 16, "offset": 0.0}
			var centre_ring := _adaptive_ring(source_points, Vector3(0.0, y, torso_z), centre_options)
			if centre_ring.is_empty():
				return _failure("Skirt centre hull ring could not be calculated.")
			for point in centre_ring:
				centre += point / float(centre_ring.size())
		# Vary the lower silhouette independently of skirt length; the waistband
		# remains fitted while flare increases progressively toward the hem.
		var hem_progress := pow(float(row) / float(ring_count), 1.5)
		var flare_scale := lerpf(1.0, hem_width_multiplier, hem_progress)
		for column in range(ring.size()):
			var radial := Vector3(ring[column].x - centre.x, 0.0, ring[column].z - centre.z)
			ring[column] = Vector3(centre.x + radial.x * flare_scale, ring[column].y, centre.z + radial.z * flare_scale)
		if not rings.is_empty():
			var previous: Array = rings[rings.size() - 1]
			for column in range(ring.size()):
				var radial := Vector3(ring[column].x - centre.x, 0.0, ring[column].z - centre.z)
				var previous_radial := Vector3(previous[column].x - centre.x, 0.0, previous[column].z - centre.z)
				var radial_length := radial.length()
				var previous_length := previous_radial.length()
				if radial_length < previous_length:
					var direction := radial / radial_length if radial_length > 1.0e-9 else previous_radial.normalized()
					ring[column] = Vector3(centre.x + direction.x * previous_length, ring[column].y, centre.z + direction.z * previous_length)
		rings.append(ring)
	var mesh_result := AraRuntimeRingGeometry.loft_rings(rings, {
		"closed_around": arc == null, "tile_u": 0.3, "tile_v": 0.3
	})
	if not mesh_result.get("ok", false):
		return _failure(String(mesh_result.get("error", "Skirt ring loft failed.")))
	var mesh: Dictionary = AraRuntimeRingGeometry.orient_outward(mesh_result.mesh, Vector3(0.0, (y_top + y_bottom) * 0.5, torso_z))
	if mesh.positions.size() < 300 or mesh.face_sizes.size() < 40:
		return _failure("Skirt hull-loft builder did not create a stable wearer-specific surface.")
	var waistband := _solid_waistband(source_points, Vector3(0.0, y_top - 0.07, torso_z))
	if not waistband.get("ok", false):
		return _failure(String(waistband.get("error", "Skirt waistband could not be fitted.")))
	var skin_at := PackedFloat32Array()
	skin_at.resize(mesh.positions.size())
	var pelvis_weight_y := hip_y - 0.25
	for offset in range(0, mesh.positions.size(), 3):
		var y: float = float(mesh.positions[offset + 1])
		var down_skirt := clampf((y_top - y) / (y_top - y_bottom), 0.0, 1.0)
		var leg_influence := clampf((down_skirt - 0.25) / 0.75, 0.0, 1.0)
		var pelvis_follow_y := maxf(y, pelvis_weight_y)
		skin_at[offset] = mesh.positions[offset]
		skin_at[offset + 1] = pelvis_follow_y * (1.0 - leg_influence) + y * leg_influence
		skin_at[offset + 2] = mesh.positions[offset + 2]
	return {"ok": true, "mesh": mesh, "waistband": waistband.mesh, "skin_at": skin_at, "y_top": y_top, "y_bottom": y_bottom}


static func _adaptive_ring(points: Array[Vector3], origin: Vector3, options: Dictionary) -> Array[Vector3]:
	var plane := {"origin": origin, "normal": Vector3.UP}
	var tight := options.duplicate()
	tight["slab"] = 0.25
	var ring := AraRuntimeRingGeometry.hull_ring(points, plane, tight)
	if not ring.is_empty():
		return ring
	var medium := options.duplicate()
	medium["slab"] = 0.5
	ring = AraRuntimeRingGeometry.hull_ring(points, plane, medium)
	if not ring.is_empty():
		return ring
	var wide := options.duplicate()
	wide["slab"] = 0.75
	wide["nearest_fallback"] = true
	return AraRuntimeRingGeometry.hull_ring(points, plane, wide)


static func _solid_waistband(points: Array[Vector3], origin: Vector3) -> Dictionary:
	var plane := {"origin": origin, "normal": Vector3.UP}
	var outer: Array = []
	var inner: Array = []
	for step in range(3):
		var t := float(step) / 2.0
		var shifted := origin + Vector3.UP * ((t - 0.5) * 0.2)
		var outer_ring := AraRuntimeRingGeometry.hull_ring(points, {"origin": shifted, "normal": Vector3.UP}, {
			"slab": 0.75, "samples": 64, "offset": 0.155, "nearest_fallback": true
		})
		var inner_ring := AraRuntimeRingGeometry.hull_ring(points, {"origin": shifted, "normal": Vector3.UP}, {
			"slab": 0.75, "samples": 64, "offset": 0.12, "nearest_fallback": true
		})
		if outer_ring.is_empty() or inner_ring.is_empty():
			return _failure("Skirt waistband could not find a complete ring at width sample %d." % step)
		outer.append(outer_ring)
		inner.append(inner_ring)
	var bands: Array = outer.duplicate()
	inner.reverse()
	bands.append_array(inner)
	var loft := AraRuntimeRingGeometry.loft_rings(bands, {
		"closed_around": true, "closed_across": true, "tile_u": 0.3, "tile_v": 0.05
	})
	if not loft.get("ok", false):
		return _failure(String(loft.get("error", "Waistband loft failed.")))
	return {"ok": true, "mesh": AraRuntimeRingGeometry.orient_outward(loft.mesh, origin)}


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
