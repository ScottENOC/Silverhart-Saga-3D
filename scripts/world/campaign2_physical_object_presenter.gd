class_name Campaign2PhysicalObjectPresenter
extends RefCounted
## Purpose-built 3D presentation for source-authored interior map objects.
## Gameplay state remains in simulation/location registries, never in these meshes.

const DOOR_PRESENTER_SCRIPT = preload("res://scripts/world/campaign2_door_presenter.gd")

const SUPPORTED_TYPES := [
	"secret_passage",
	"stair_up", "stair_down", "tunnel_entrance", "tunnel_junction",
	"fireplace", "rune_forge", "throne", "journal", "evidence", "ore_node",
	"gold", "storage_chest", "table", "overturned_table", "bench", "bed", "player_bed",
	"herb_patch", "fence_h", "fence_v"
]

static func present_door(
	parent: Node3D,
	object_data: Dictionary,
	anchor: Vector2i,
	hex_radius: float,
	registry: BuildingRegistry
) -> Node3D:
	if parent == null or object_data.is_empty() or registry == null or hex_radius <= 0.0:
		return null
	var door_id := String(object_data.get("id", "")).strip_edges()
	var position_data: Variant = object_data.get("position", {})
	if door_id.is_empty() or not position_data is Dictionary or not position_data.has("q") or not position_data.has("r"):
		return null
	var hex := Vector2i(int(position_data.q), int(position_data.r))
	var state := registry.get_door(door_id)
	if state == null:
		state = registry.get_door_at(hex)
	if state == null or state.hex != hex:
		return null
	var building_definition := registry.get_building(state.building_id)
	var side := String(object_data.get("side", building_definition.get("door_side", ""))).to_lower()
	if side not in ["north", "south", "east", "west"]:
		for candidate in ["north", "south", "east", "west"]:
			if door_id.ends_with("_%s_door" % candidate):
				side = candidate
				break
	if side not in ["north", "south", "east", "west"]:
		var centre_data: Variant = building_definition.get("center", hex)
		var centre := hex
		if centre_data is Vector2i:
			centre = centre_data
		elif centre_data is Dictionary:
			centre = Vector2i(int(centre_data.get("q", hex.x)), int(centre_data.get("r", hex.y)))
		var delta := hex - centre
		if absi(delta.x) >= absi(delta.y) and delta.x != 0:
			side = "east" if delta.x > 0 else "west"
		elif delta.y != 0:
			side = "south" if delta.y > 0 else "north"
		else:
			side = "east"
	var root := DOOR_PRESENTER_SCRIPT.new() as Campaign2DoorPresenter
	root.name = door_id + "_Presentation"
	root.position = HexGrid.axial_to_world(hex - anchor, hex_radius, 0.0)
	parent.add_child(root)
	root.configure_visual(hex, side, 1.35, 2.35, Color("#59432f"), Color("#382719"))
	if not root.bind_to_registry(registry, state.id):
		root.queue_free()
		return null
	return root


static func present(
	parent: Node3D,
	object_data: Dictionary,
	anchor: Vector2i,
	hex_radius: float
) -> Node3D:
	if parent == null or object_data.is_empty() or hex_radius <= 0.0:
		return null
	var object_id := String(object_data.get("id", "")).strip_edges()
	var object_type := String(object_data.get("type", "")).strip_edges()
	# Door state and presentation belong to BuildingRegistry / the active location.
	if object_type in ["door_open", "door_closed", "door_locked", "secret_door"]:
		return null
	var position_data: Variant = object_data.get("position", {})
	if object_id.is_empty() or not position_data is Dictionary or not position_data.has("q") or not position_data.has("r"):
		return null
	var hex := Vector2i(int(position_data.q), int(position_data.r))
	var root := Node3D.new()
	root.name = object_id
	root.position = HexGrid.axial_to_world(hex - anchor, hex_radius, 0.0)
	parent.add_child(root)
	match object_type:
		"secret_passage", "tunnel_entrance":
			_present_tunnel_entrance(root, hex_radius)
		"stair_up", "stair_down":
			_present_stairs(root, object_type, hex_radius)
		"tunnel_junction":
			_present_tunnel_junction(root, hex_radius)
		"fireplace":
			_present_fireplace(root, hex_radius)
		"rune_forge":
			_present_rune_forge(root, hex_radius)
		"throne":
			_present_throne(root)
		"journal", "evidence":
			_present_document(root, object_type)
		"ore_node", "gold":
			_present_ore(root, object_data)
		"storage_chest":
			_present_storage_chest(root)
		"table", "overturned_table":
			_present_table(root, object_type == "overturned_table")
		"bench":
			_present_bench(root)
		"bed", "player_bed":
			_present_bed(root)
		"herb_patch":
			_present_herbs(root)
		"fence_h", "fence_v":
			_present_fence(root, object_type)
		_:
			_present_fallback(root, object_type)
	return root

static func _present_tunnel_entrance(root: Node3D, radius: float) -> void:
	var stone := _material(Color("#555653"))
	var darkness := _material(Color("#171b1c"), 1.0, 0.0)
	_add_box(root, "TunnelLeftPillar", Vector3(-0.72, 0.95, 0.0), Vector3(0.24, 1.9, 0.38), stone)
	_add_box(root, "TunnelRightPillar", Vector3(0.72, 0.95, 0.0), Vector3(0.24, 1.9, 0.38), stone)
	_add_box(root, "TunnelLintel", Vector3(0.0, 1.92, 0.0), Vector3(1.7, 0.26, 0.42), stone)
	_add_box(root, "DarkPassage", Vector3(0.0, 0.9, -0.04), Vector3(1.12, 1.7, 0.05), darkness)

static func _present_stairs(root: Node3D, object_type: String, radius: float) -> void:
	var stone := _material(Color("#77746b"))
	var count := 4
	for index in range(count):
		var t := float(index + 1) / float(count)
		var y := t * 0.58
		var z := (float(index) - float(count - 1) * 0.5) * radius * 0.34
		if object_type == "stair_down":
			y = (1.0 - t) * 0.58
		_add_box(root, "Step_%d" % index, Vector3(0.0, y, z), Vector3(radius * 0.72, 0.16, radius * 0.30), stone)
	var label := Label3D.new()
	label.text = "UP" if object_type == "stair_up" else "DOWN"
	label.position = Vector3(0.0, 0.78, 0.0)
	label.font_size = 18
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	root.add_child(label)

static func _present_tunnel_junction(root: Node3D, radius: float) -> void:
	var stone := _material(Color("#5d605d"))
	_add_cylinder(root, "JunctionHub", Vector3(0.0, 0.12, 0.0), radius * 0.36, 0.24, stone)
	for index in range(3):
		var angle := TAU * float(index) / 3.0
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var spoke := _add_box(root, "JunctionPath_%d" % index, direction * radius * 0.32 + Vector3(0.0, 0.05, 0.0), Vector3(radius * 0.42, 0.10, radius * 0.16), stone)
		spoke.rotation.y = -angle

static func _present_fireplace(root: Node3D, radius: float) -> void:
	var stone := _material(Color("#66645e"))
	var coal := _material(Color("#27211e"))
	var flame := _material(Color("#ed7b31"), 0.35, 0.0)
	flame.emission_enabled = true
	flame.emission = Color("#ff5d1f")
	flame.emission_energy_multiplier = 1.4
	_add_cylinder(root, "HearthBase", Vector3(0.0, 0.16, 0.0), radius * 0.42, 0.32, stone)
	_add_cylinder(root, "CoalBed", Vector3(0.0, 0.35, 0.0), radius * 0.28, 0.08, coal)
	_add_cylinder(root, "Flame", Vector3(0.0, 0.58, 0.0), radius * 0.13, 0.48, flame)

static func _present_rune_forge(root: Node3D, radius: float) -> void:
	var stone := _material(Color("#514a43"))
	var rune := _material(Color("#438cc0"), 0.35, 0.25)
	rune.emission_enabled = true
	rune.emission = Color("#245b9c")
	_add_cylinder(root, "ForgeBasin", Vector3(0.0, 0.34, 0.0), radius * 0.42, 0.68, stone)
	_add_torus(root, "RuneRim", Vector3(0.0, 0.72, 0.0), radius * 0.32, 0.055, rune)

static func _present_throne(root: Node3D) -> void:
	var wood := _material(Color("#513622"))
	var metal := _material(Color("#a18a52"), 0.42, 0.65)
	_add_box(root, "ThroneSeat", Vector3(0.0, 0.68, 0.0), Vector3(1.15, 0.18, 0.92), wood)
	_add_box(root, "ThroneBack", Vector3(0.0, 1.55, 0.34), Vector3(1.12, 1.55, 0.18), wood)
	_add_box(root, "ThroneArmLeft", Vector3(-0.62, 0.95, 0.0), Vector3(0.18, 0.65, 0.82), wood)
	_add_box(root, "ThroneArmRight", Vector3(0.62, 0.95, 0.0), Vector3(0.18, 0.65, 0.82), wood)
	_add_box(root, "ThroneCrest", Vector3(0.0, 2.35, 0.36), Vector3(0.68, 0.12, 0.10), metal)

static func _present_document(root: Node3D, object_type: String) -> void:
	var paper := _material(Color("#d6c49b"))
	var cover := _material(Color("#493326"))
	var ink := _material(Color("#3a2c22"))
	_add_box(root, "DocumentCover", Vector3(0.0, 0.16, 0.0), Vector3(0.72, 0.10, 0.56), cover)
	_add_box(root, "DocumentPages", Vector3(0.0, 0.22, -0.01), Vector3(0.64, 0.035, 0.48), paper)
	_add_box(root, "DocumentMark", Vector3(0.0, 0.25, -0.02), Vector3(0.36, 0.012, 0.04), ink if object_type == "journal" else _material(Color("#8c4234")))

static func _present_ore(root: Node3D, object_data: Dictionary) -> void:
	var ore_type := String(object_data.get("ore_type", "ore_gold"))
	var colour := Color("#d0a344") if ore_type == "ore_gold" or object_data.get("type") == "gold" else Color("#4688c4")
	var material := _material(colour, 0.32, 0.52)
	for index in range(3):
		var crystal := CylinderMesh.new()
		crystal.top_radius = 0.025
		crystal.bottom_radius = 0.18 - float(index) * 0.025
		crystal.height = 0.62 + float(index) * 0.16
		crystal.radial_segments = 5
		var mesh := _add_mesh(root, "OreCrystal_%d" % index, crystal, Vector3((float(index) - 1.0) * 0.2, 0.38 + float(index) * 0.12, 0.0), material)
		mesh.rotation.z = deg_to_rad(float(index - 1) * 12.0)

static func _present_storage_chest(root: Node3D) -> void:
	var wood := _material(Color("#68472d"))
	var iron := _material(Color("#41484b"), 0.5, 0.65)
	_add_box(root, "ChestBody", Vector3(0.0, 0.42, 0.0), Vector3(0.9, 0.72, 0.68), wood)
	_add_box(root, "ChestLid", Vector3(0.0, 0.82, 0.0), Vector3(0.94, 0.16, 0.72), wood)
	for x in [-0.32, 0.32]:
		_add_box(root, "ChestBand_%s" % x, Vector3(x, 0.45, -0.35), Vector3(0.08, 0.74, 0.05), iron)
	_add_box(root, "ChestLock", Vector3(0.0, 0.62, -0.39), Vector3(0.16, 0.22, 0.06), iron)

static func _present_table(root: Node3D, overturned: bool) -> void:
	var wood := _material(Color("#65442d"))
	if overturned:
		var top := _add_box(root, "OverturnedTableTop", Vector3(0.0, 0.58, 0.0), Vector3(1.25, 0.14, 0.88), wood)
		top.rotation.z = deg_to_rad(78.0)
		_add_box(root, "TableSideLeg", Vector3(-0.42, 0.32, 0.0), Vector3(0.12, 0.72, 0.12), wood)
		return
	_add_box(root, "TableTop", Vector3(0.0, 0.82, 0.0), Vector3(1.25, 0.14, 0.88), wood)
	for x in [-0.48, 0.48]:
		for z in [-0.3, 0.3]:
			_add_box(root, "TableLeg_%s_%s" % [x, z], Vector3(x, 0.4, z), Vector3(0.12, 0.8, 0.12), wood)

static func _present_bench(root: Node3D) -> void:
	var wood := _material(Color("#68472d"))
	_add_box(root, "BenchSeat", Vector3(0.0, 0.56, 0.0), Vector3(1.15, 0.14, 0.38), wood)
	for x in [-0.42, 0.42]:
		_add_box(root, "BenchLeg_%s" % x, Vector3(x, 0.28, 0.0), Vector3(0.12, 0.56, 0.32), wood)

static func _present_bed(root: Node3D) -> void:
	var wood := _material(Color("#68472d"))
	var linen := _material(Color("#d6d0bc"))
	_add_box(root, "BedFrame", Vector3(0.0, 0.3, 0.0), Vector3(1.2, 0.24, 1.8), wood)
	_add_box(root, "Mattress", Vector3(0.0, 0.52, 0.0), Vector3(1.12, 0.22, 1.7), linen)
	_add_box(root, "Pillow", Vector3(0.0, 0.68, -0.62), Vector3(0.78, 0.12, 0.36), linen)

static func _present_herbs(root: Node3D) -> void:
	var stem := _material(Color("#47663a"))
	var leaf := _material(Color("#67884b"))
	for index in range(5):
		var x := (float(index) - 2.0) * 0.18
		_add_cylinder(root, "HerbStem_%d" % index, Vector3(x, 0.22, 0.0), 0.025, 0.42, stem)
		var leaf_mesh := SphereMesh.new()
		leaf_mesh.radius = 0.13
		leaf_mesh.height = 0.10
		_add_mesh(root, "HerbLeaf_%d" % index, leaf_mesh, Vector3(x + 0.08, 0.35, 0.05), leaf)

static func _present_fence(root: Node3D, object_type: String) -> void:
	var wood := _material(Color("#765333"))
	var vertical := object_type == "fence_v"
	var width := 1.35
	for side in [-1.0, 1.0]:
		var offset: float = side * width * 0.5
		var position := Vector3(0.0, 0.48, offset) if vertical else Vector3(offset, 0.48, 0.0)
		_add_box(root, "FencePost_%s" % side, position, Vector3(0.14, 0.96, 0.14), wood)
	for y in [0.34, 0.72]:
		var size := Vector3(0.12, 0.12, width) if vertical else Vector3(width, 0.12, 0.12)
		_add_box(root, "FenceRail_%s" % y, Vector3(0.0, y, 0.0), size, wood)

static func _present_fallback(root: Node3D, object_type: String) -> void:
	var material := _material(Color("#77736a"))
	_add_box(root, "Unclassified_%s" % object_type, Vector3(0.0, 0.25, 0.0), Vector3(0.5, 0.5, 0.5), material)

static func _add_box(parent: Node3D, node_name: String, position: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add_mesh(parent, node_name, mesh, position, material)

static func _add_cylinder(parent: Node3D, node_name: String, position: Vector3, radius: float, height: float, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	return _add_mesh(parent, node_name, mesh, position, material)

static func _add_torus(parent: Node3D, node_name: String, position: Vector3, radius: float, thickness: float, material: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thickness
	mesh.outer_radius = radius + thickness
	mesh.rings = 12
	mesh.ring_segments = 8
	return _add_mesh(parent, node_name, mesh, position, material)

static func _add_mesh(parent: Node3D, node_name: String, mesh: Mesh, position: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	parent.add_child(instance)
	return instance

static func _material(colour: Color, roughness: float = 0.9, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	material.metallic = metallic
	return material
