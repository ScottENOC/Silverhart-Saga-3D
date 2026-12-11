extends SceneTree

const BODY = preload("res://scripts/garments/ara_runtime_body.gd")
const PANTS = preload("res://scripts/garments/ara_runtime_parametric_pants_geometry.gd")
const BODY_SURFACE = preload("res://scripts/garments/ara_runtime_body_surface_assembler.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var side_surface := {
		"coords": PackedFloat32Array([0.1, 0.0, 0.0, -0.1, 0.0, 0.0]),
		"skeletonBoneIndices": PackedInt32Array([0, 1, 0, 1]),
		"weights": PackedFloat32Array([0.9, 0.1, 0.1, 0.9]),
		"influencesPerVertex": 2
	}
	var weighted_sides := BODY_SURFACE._weighted_sides(
		side_surface,
		PackedStringArray(["mixamorig:LeftUpLeg", "mixamorig:RightUpLeg"]),
		PackedByteArray([AraRuntimeBody.REGION_UPPERLEG, AraRuntimeBody.REGION_UPPERLEG])
	)
	assert(weighted_sides[0] == 1 and weighted_sides[1] == -1, "Leg side labels must follow dominant left/right deform-bone weights, not vertex X.")
	var labelled_body = BODY.new()
	labelled_body.coords = PackedFloat32Array([-0.1, 0.0, 0.0])
	labelled_body.regions = PackedByteArray([AraRuntimeBody.REGION_UPPERLEG])
	labelled_body.side_labels = PackedInt32Array([1])
	assert(labelled_body._side_for_vertex(0, Vector3(-0.1, 0.0, 0.0)) == 1, "A left-leg vertex may cross X=0 and must retain its skin-bone side label.")

	var body := _synthetic_body()
	var full := AraRuntimeParametricPantsGeometry.build(body, {"fit_sliders": {"length": 1.0}})
	assert(bool(full.get("ok", false)), String(full.get("error", "trouser build failed")))
	assert(full.parts.size() == 1, "Trousers must be one garment, not separate leg tubes.")
	var mesh: Dictionary = full.parts[0].mesh
	assert(_boundary_loops(mesh) == 3, "Only the waist and two hems may be open; no seat or crotch gaps.")
	assert(float(full.diagnostics.waist_y) > 0.0, "The waistband must sit above the hip joint.")
	var shorts := AraRuntimeParametricPantsGeometry.build(body, {"fit_sliders": {"length": 0.3}})
	assert(bool(shorts.get("ok", false)), String(shorts.get("error", "shorts build failed")))
	assert(float(shorts.diagnostics.hem_y) > float(full.diagnostics.hem_y), "Shorts must end above trousers.")
	assert(_boundary_loops(shorts.parts[0].mesh) == 3)
	var ruched := AraRuntimeParametricPantsGeometry.build(body, {"fit_sliders": {"length": 1.0}, "back_ruching": 1.0})
	var gathered: PackedFloat32Array = ruched.parts[0].mesh.positions
	var smooth: PackedFloat32Array = mesh.positions
	var moved_back := false
	for offset in range(0, AraRuntimeParametricPantsGeometry.AROUND * 3, 3): # Waist ring.
		if absf(gathered[offset + 2] - smooth[offset + 2]) > 0.001:
			moved_back = true
			assert(gathered[offset + 2] < smooth[offset + 2], "Back ruching must only push outward at the back.")
	assert(moved_back)
	print("ARA_PARAMETRIC_PANTS_TEST_OK")
	quit(0)

## Decimetre body: one trunk tube from the crotch up, two leg tubes below it.
func _synthetic_body() -> AraRuntimeBody:
	var body := AraRuntimeBody.new()
	_tube(body, Vector2.ZERO, 1.6, -1.0, 4.0, AraRuntimeBody.REGION_HIPS)
	for x in [-0.9, 0.9]:
		_tube(body, Vector2(x, 0.0), 0.7, -8.5, -0.9, AraRuntimeBody.REGION_UPPERLEG)
	body.landmarks = {"hip_y": 0.0, "neck_y": 5.0}
	body._joint_positions = {
		"foot.L____head": Vector3(0.9, -8.0, 0.0), "foot.R____head": Vector3(-0.9, -8.0, 0.0),
		"lowerleg01.L____head": Vector3(0.9, -4.0, 0.0), "lowerleg01.R____head": Vector3(-0.9, -4.0, 0.0)
	}
	return body

func _tube(body: AraRuntimeBody, centre: Vector2, radius: float, low: float, high: float, region: int) -> void:
	var first := body.regions.size()
	for y in [low, high]:
		for k in range(48):
			var angle := TAU * float(k) / 48.0
			body.coords.append_array(PackedFloat32Array([centre.x + sin(angle) * radius, y, centre.y + cos(angle) * radius]))
			body.regions.append(region)
			body.info.append({"region": region})
	for k in range(48):
		var next := (k + 1) % 48
		body.face_sizes.append(4)
		body.face_verts.append_array(PackedInt32Array([first + k, first + next, first + 48 + next, first + 48 + k]))

func _boundary_loops(mesh: Dictionary) -> int:
	var uses: Dictionary = {}
	var cursor := 0
	for size in mesh.face_sizes:
		for corner in range(size):
			var a: int = mesh.face_verts[cursor + corner]
			var b: int = mesh.face_verts[cursor + (corner + 1) % size]
			var key := Vector2i(mini(a, b), maxi(a, b))
			uses[key] = int(uses.get(key, 0)) + 1
		cursor += size
	var parent: Dictionary = {}
	for key in uses:
		if uses[key] == 1:
			parent[_root(parent, key.x)] = _root(parent, key.y)
	var roots: Dictionary = {}
	for vertex in parent.keys():
		roots[_root(parent, vertex)] = true
	return roots.size()

func _root(parent: Dictionary, vertex: int) -> int:
	if not parent.has(vertex):
		parent[vertex] = vertex
	while parent[vertex] != vertex:
		vertex = parent[vertex]
	return vertex
