extends SceneTree

const CLIP = preload("res://scripts/garments/ara_runtime_mesh_clip.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var source := {
		"positions": PackedFloat32Array([
			0.0, 0.0, 0.0,
			1.0, 0.0, 0.0,
			1.0, 1.0, 0.0,
			0.0, 1.0, 0.0
		]),
		"face_sizes": PackedByteArray([4]),
		"face_verts": PackedInt32Array([0, 1, 2, 3]),
		"face_uvs": PackedInt32Array([0, 1, 2, 3]),
		"uvs": PackedFloat32Array([0, 0, 1, 0, 1, 1, 0, 1])
	}
	var clipped: Dictionary = CLIP.clip_by_plane(source, Vector3(0.5, 0, 0), Vector3.RIGHT, true)
	assert(clipped.get("ok", false), String(clipped.get("error", "clip failed")))
	assert(clipped.mesh.face_sizes.size() == 1)
	assert(clipped.mesh.face_sizes[0] == 4)
	assert(clipped.mesh.face_verts.size() == clipped.mesh.face_uvs.size())
	assert(clipped.cut_edges.size() == 2)
	for index in clipped.cut_edges:
		var offset := int(index) * 3
		assert(absf(float(clipped.mesh.positions[offset]) - 0.5) < 0.00001)
	var interpolated_uv_found := false
	for index in range(clipped.mesh.uvs.size() / 2):
		if is_equal_approx(clipped.mesh.uvs[index * 2], 0.5):
			interpolated_uv_found = true
	assert(interpolated_uv_found, "Cut corners must interpolate face-varying UV coordinates.")

	var all_kept: Dictionary = CLIP.clip_by_plane(source, Vector3(-1, 0, 0), Vector3.RIGHT, true)
	assert(all_kept.get("ok", false) and all_kept.mesh.face_sizes.size() == 1)
	var all_removed: Dictionary = CLIP.clip_by_plane(source, Vector3(2, 0, 0), Vector3.RIGHT, true)
	assert(all_removed.get("ok", false) and all_removed.mesh.face_sizes.is_empty())
	var invalid: Dictionary = CLIP.clip_by_plane(source, Vector3.ZERO, Vector3.ZERO)
	assert(not invalid.get("ok", true))
	print("ARA_NATIVE_MESH_CLIP_OK")
	quit(0)
