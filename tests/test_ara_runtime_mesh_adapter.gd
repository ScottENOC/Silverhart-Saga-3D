extends SceneTree
## Checks the native mesh adapter converts the generator's glTF winding to Godot front-face winding.

const RING = preload("res://scripts/garments/ara_runtime_ring_geometry.gd")
const MESH_ASSEMBLER = preload("res://scripts/garments/ara_runtime_mesh_assembler.gd")
const ADAPTER = preload("res://scripts/garments/ara_runtime_garment_mesh_adapter.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)

func _with_single_bone_skin(mesh: Dictionary) -> Dictionary:
	var count: int = (mesh.positions as PackedFloat32Array).size() / 3
	var joints := PackedInt32Array()
	var weights := PackedFloat32Array()
	for _vertex in range(count):
		joints.append_array([0, 0, 0, 0])
		weights.append_array([1.0, 0.0, 0.0, 0.0])
	var result := mesh.duplicate(true)
	result["skin"] = {"j": joints, "w": weights}
	return result

func _run() -> void:
	_check_shape("flat quad", {
		"positions": PackedFloat32Array([0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0]),
		"face_sizes": PackedByteArray([4]),
		"face_verts": PackedInt32Array([0, 1, 2, 3]),
		"face_uvs": PackedInt32Array([0, 1, 2, 3]),
		"uvs": PackedFloat32Array([0, 0, 1, 0, 1, 1, 0, 1]),
	})
	var ring_a: Array[Vector3] = []
	var ring_b: Array[Vector3] = []
	for i in range(12):
		var angle := TAU * float(i) / 12.0
		ring_a.append(Vector3(cos(angle), 0.0, sin(angle)))
		ring_b.append(Vector3(cos(angle) * 1.3, 2.0, sin(angle) * 1.3))
	var loft: Dictionary = RING.loft_rings([ring_a, ring_b], {"closed_around": true, "tile_u": 0.25, "tile_v": 0.25})
	_check(loft.get("ok", false), "ring loft builds")
	if loft.get("ok", false):
		var outward: Dictionary = RING.orient_outward(loft.mesh, Vector3(0, 1, 0))
		_check_shape("lofted tube", outward)
	if failures > 0:
		printerr("ARA_NATIVE_MESH_ADAPTER_FAILED failures=%d" % failures)
		quit(1)
		return
	print("ARA_NATIVE_MESH_ADAPTER_OK")
	quit(0)

func _check_shape(label: String, poly_mesh: Dictionary) -> void:
	var part := {"mesh": _with_single_bone_skin(poly_mesh), "material": {"name": label}}
	var built: Dictionary = MESH_ASSEMBLER.build_part(part)
	_check(built.get("ok", false), "%s: native assembly succeeds" % label)
	if not built.get("ok", false):
		return
	var skeleton := Skeleton3D.new()
	skeleton.add_bone("root")
	var skin := Skin.new()
	skin.add_bind(0, Transform3D.IDENTITY)
	var parent := Node3D.new()
	parent.add_child(skeleton)
	root.add_child(parent)
	var instances: Array[MeshInstance3D] = ADAPTER.new().attach_result(parent, Transform3D.IDENTITY, skeleton, skin, {"parts": [built]}, "winding_probe")
	_check(instances.size() == 1, "%s: the part attaches" % label)
	if instances.size() == 1:
		var arrays := instances[0].mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var agree := 0
		var total := indices.size() / 3
		for t in range(total):
			var a := indices[t * 3]
			var b := indices[t * 3 + 1]
			var c := indices[t * 3 + 2]
			var face := (verts[c] - verts[a]).cross(verts[b] - verts[a])
			if face.dot(normals[a] + normals[b] + normals[c]) > 0.0:
				agree += 1
		_check(total > 0 and agree == total, "%s: all front faces agree with generated normals (%d/%d)" % [label, agree, total])
	parent.queue_free()
