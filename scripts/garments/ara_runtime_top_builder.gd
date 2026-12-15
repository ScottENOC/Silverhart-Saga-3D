			return _failure(String(sleeve_result.get("error", "Sleeve loft failed.")))
		var sleeve_mesh: Dictionary = RING.orient_outward(sleeve_result.mesh, (path[0] + path[path.size() - 1]) * 0.5)
		parts.append({
			"mesh": sleeve_mesh,
			"skin_at": sleeve_mesh.positions.duplicate(),
			"source_garment": "native_top_sleeve_%s" % ("left" if side > 0 else "right"),
			"material": {"name": "Ara Native Garment", "surface": "fabric"}
		})
	return {"ok": true, "parts": parts}


## Triangulate only the wearer's arm surfaces. Each sleeve station intersects
## these triangles with a plane normal to the local arm tangent.
static func _arm_surface_triangles(body: AraRuntimeBody, side: int) -> Array[PackedVector3Array]:
	var output: Array[PackedVector3Array] = []
	var cursor := 0
	for face_size_value in body.face_sizes:
		var face_size := int(face_size_value)
		if face_size >= 3 and cursor + face_size <= body.face_verts.size():
			var face_vertices: Array[int] = []
			var arm_vertex_count := 0
			var eligible := true
			for corner in range(face_size):
				var vertex := int(body.face_verts[cursor + corner])
				var region := int(body.regions[vertex])
				var vertex_side := int(body.info[vertex].get("side", 0))
				if region in [BODY.REGION_UPPERARM, BODY.REGION_LOWERARM]:
					if vertex_side != side:
						eligible = false
						break
					arm_vertex_count += 1
				elif region not in [BODY.REGION_TORSO, BODY.REGION_NECK]:
					eligible = false
					break
				# Torso/neck vertices are allowed to carry the opposite side
				# label at the shoulder seam. Only arm vertices determine which
				# sleeve this face belongs to.
				face_vertices.append(vertex)
			# One correctly-labelled arm vertex is enough to retain a shoulder
			# transition triangle; the other two corners may be torso/neck.
			if eligible and arm_vertex_count >= 1:
				var first := body.p(face_vertices[0])
				for corner in range(1, face_vertices.size() - 1):
					output.append(PackedVector3Array([first, body.p(face_vertices[corner]), body.p(face_vertices[corner + 1])]))
		cursor += face_size
	return output


## Radial fitting in an arbitrary plane. Body and prior-garment triangles are
## intersected exactly with the plane; no point slab or convex hull is used.
static func _fit_over_surface_plane(
	body_triangles: Array[PackedVector3Array],
	layered_triangles: Array[Dictionary],
	origin: Vector3,
	normal: Vector3,
	offset: float,
	samples: int
) -> Array[Vector3]:
	var plane_normal := normal.normalized()
	if plane_normal.length_squared() < 0.99:
		return []