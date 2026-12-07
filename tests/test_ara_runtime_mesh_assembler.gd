extends SceneTree

const MESH_ASSEMBLER = preload("res://scripts/garments/ara_runtime_mesh_assembler.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var part := {
		"mesh": {
			"positions": PackedFloat32Array([
				0, 0, 0,
				1, 0, 0,
				1, 1, 0,
				0, 1, 0
			]),
			"face_sizes": PackedByteArray([4]),
			"face_verts": PackedInt32Array([0, 1, 2, 3]),
			"face_uvs": PackedInt32Array([0, 1, 2, 3]),
			"uvs": PackedFloat32Array([0, 0, 1, 0, 1, 1, 0, 1]),
			"skin": {
				"j": PackedInt32Array([
					0, 0, 0, 0,
					1, 0, 0, 0,
					2, 0, 0, 0,
					3, 0, 0, 0
				]),
				"w": PackedFloat32Array([
					1, 0, 0, 0,
					1, 0, 0, 0,
					1, 0, 0, 0,
					1, 0, 0, 0
				])
			}
		},
		"material": {"name": "Reference cloth"}
	}
	var result: Dictionary = MESH_ASSEMBLER.build_part(part)
	assert(result.get("ok", false), String(result.get("error", "native mesh assembly failed")))
	var output_positions: PackedFloat32Array = result.positions
	var output_normals: PackedFloat32Array = result.normals
	var output_uvs: PackedFloat32Array = result.uvs
	var indices: PackedInt32Array = result.indices
	var joints: PackedInt32Array = result.joints
	assert(output_positions.size() == 12)
	assert(output_normals.size() == 12)
	assert(output_uvs.size() == 8)
	assert(indices.size() == 6)
	assert(joints.size() == 16)
	for vertex in range(4):
		assert(absf(output_normals[vertex * 3] - 0.0) < 0.000001)
		assert(absf(output_normals[vertex * 3 + 1] - 0.0) < 0.000001)
		assert(absf(output_normals[vertex * 3 + 2] - 1.0) < 0.000001)
	print("ARA_NATIVE_MESH_ASSEMBLY_OK")
	quit(0)
