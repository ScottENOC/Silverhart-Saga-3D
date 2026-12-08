class_name WorldKragmoorSurfacePresentation
extends RefCounted
## Chunk-owned 3D dressing for Kragmoor's source-authored surface mountain.
## Terrain height and gameplay door state remain owned by their shared systems.

const GATE_DOOR := Vector2i(908, -605)
const MASSIF_LANDMARKS: Array[Dictionary] = [
	{"id": "KragmoorSummit", "hex": Vector2i(908, -626), "height": 6.2, "yaw": 12.0},
	{"id": "KragmoorWestRidge", "hex": Vector2i(900, -631), "height": 4.1, "yaw": -18.0},
	{"id": "KragmoorEastRidge", "hex": Vector2i(918, -630), "height": 4.7, "yaw": 28.0},
	{"id": "KragmoorSouthwestRidge", "hex": Vector2i(901, -619), "height": 3.6, "yaw": 42.0},
	{"id": "KragmoorNortheastRidge", "hex": Vector2i(916, -642), "height": 4.4, "yaw": -32.0}
]

static func present_chunk(parent: Node3D, terrain_data: Campaign2WorldTerrainData, chunk_min: Vector2i, chunk_size: int, hex_radius: float) -> Dictionary:
	if parent == null or terrain_data == null or chunk_size <= 0 or hex_radius <= 0.0:
		return {"ok": false, "reason": "invalid_kragmoor_presentation_arguments"}
	var landmarks: Array[String] = []
	var gate_presented := false
	var feature_count := 0
	if _contains(GATE_DOOR, chunk_min, chunk_size):
		_add_gate_facade(parent, terrain_data, hex_radius)
		gate_presented = true
		feature_count += 1
	for landmark in MASSIF_LANDMARKS:
		var hex: Vector2i = landmark["hex"]
		if not _contains(hex, chunk_min, chunk_size):
			continue
		_add_mountain_spire(parent, terrain_data, landmark, hex_radius)
		landmarks.append(String(landmark["id"]))
		feature_count += 1
	return {"ok": true, "features": feature_count, "gate_presented": gate_presented, "gate_hex": GATE_DOOR if gate_presented else Vector2i.ZERO, "landmarks": landmarks}

static func _add_gate_facade(parent: Node3D, terrain_data: Campaign2WorldTerrainData, radius: float) -> void:
	var root := Node3D.new()
	root.name = "KragmoorGateFacade"
	root.position = HexGrid.axial_to_world(GATE_DOOR, radius, terrain_data.elevation_for_hex(GATE_DOOR))
	var outside := HexGrid.axial_to_world(GATE_DOOR + Vector2i(0, 1), radius)
	var centre := HexGrid.axial_to_world(GATE_DOOR, radius)
	var outward := outside - centre
	root.rotation.y = atan2(outward.x, outward.z)
	parent.add_child(root)
	var granite := _material(Color("#555a5b"))
	var cut_stone := _material(Color("#777b78"))
	var shadow := _material(Color("#171b1b"), 1.0)
	var bronze := _material(Color("#a8874d"), 0.42, 0.5)
	_add_box(root, "DarkGateOpening", Vector3(0.0, 1.55, -0.10), Vector3(1.92, 3.10, 0.12), shadow)
	_add_box(root, "LeftGatePier", Vector3(-1.24, 1.95, 0.0), Vector3(0.62, 3.90, 0.82), granite)
	_add_box(root, "RightGatePier", Vector3(1.24, 1.95, 0.0), Vector3(0.62, 3.90, 0.82), granite)
	_add_box(root, "LeftPierFoot", Vector3(-1.24, 0.28, 0.0), Vector3(0.86, 0.56, 1.04), cut_stone)
	_add_box(root, "RightPierFoot", Vector3(1.24, 0.28, 0.0), Vector3(0.86, 0.56, 1.04), cut_stone)
	_add_box(root, "GateLintel", Vector3(0.0, 3.92, 0.0), Vector3(3.12, 0.76, 1.02), cut_stone)
	_add_box(root, "LintelShadowCourse", Vector3(0.0, 3.46, 0.47), Vector3(2.10, 0.14, 0.10), granite)
	_add_box(root, "LeftShoulder", Vector3(-1.78, 2.25, -0.12), Vector3(0.66, 2.70, 0.70), granite)
	_add_box(root, "RightShoulder", Vector3(1.78, 2.25, -0.12), Vector3(0.66, 2.70, 0.70), granite)
	var crest := MeshInstance3D.new()
	crest.name = "DeepholdsCrest"
	var crest_mesh := CylinderMesh.new()
	crest_mesh.top_radius = 0.34
	crest_mesh.bottom_radius = 0.34
	crest_mesh.height = 0.10
	crest_mesh.radial_segments = 8
	crest.mesh = crest_mesh
	crest.position = Vector3(0.0, 3.94, 0.57)
	crest.rotation.x = PI * 0.5
	crest.material_override = bronze
	root.add_child(crest)
	for index in range(3):
		_add_box(root, "RunicCut_%d" % index, Vector3(-0.46 + float(index) * 0.46, 4.00, 0.635), Vector3(0.075, 0.34, 0.035), bronze)

static func _add_mountain_spire(parent: Node3D, terrain_data: Campaign2WorldTerrainData, definition: Dictionary, radius: float) -> void:
	var hex: Vector2i = definition["hex"]
	var height := float(definition["height"])
	var root := Node3D.new()
	root.name = String(definition["id"])
	root.position = HexGrid.axial_to_world(hex, radius, terrain_data.elevation_for_hex(hex))
	root.rotation.y = deg_to_rad(float(definition["yaw"]))
	parent.add_child(root)
	var dark_granite := _material(Color("#53595b"))
	var pale_granite := _material(Color("#747a7b"))
	var spire := MeshInstance3D.new()
	spire.name = "BrokenGraniteSpire"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.12
	mesh.bottom_radius = 0.92
	mesh.height = height
	mesh.radial_segments = 6
	spire.mesh = mesh
	spire.position = Vector3(0.0, height * 0.5, 0.0)
	spire.rotation.z = deg_to_rad(-7.0)
	spire.material_override = dark_granite
	root.add_child(spire)
	_add_boulder(root, "RidgeShoulderA", Vector3(-0.62, 0.48, 0.18), Vector3(0.82, 0.68, 0.72), pale_granite, -14.0)
	_add_boulder(root, "RidgeShoulderB", Vector3(0.58, 0.34, -0.24), Vector3(0.72, 0.52, 0.66), dark_granite, 19.0)

static func _add_boulder(parent: Node3D, node_name: String, offset: Vector3, dimensions: Vector3, material: Material, yaw_degrees: float) -> void:
	var rock := MeshInstance3D.new()
	rock.name = node_name
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	rock.mesh = mesh
	rock.position = offset
	rock.scale = dimensions
	rock.rotation.y = deg_to_rad(yaw_degrees)
	rock.material_override = material
	parent.add_child(rock)

static func _add_box(parent: Node3D, node_name: String, offset: Vector3, dimensions: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	part.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	part.mesh = mesh
	part.position = offset
	part.material_override = material
	parent.add_child(part)

static func _material(colour: Color, roughness: float = 0.96, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	material.metallic = metallic
	return material

static func _contains(hex: Vector2i, chunk_min: Vector2i, chunk_size: int) -> bool:
	return hex.x >= chunk_min.x and hex.x < chunk_min.x + chunk_size and hex.y >= chunk_min.y and hex.y < chunk_min.y + chunk_size
