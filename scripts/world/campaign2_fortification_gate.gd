class_name Campaign2FortificationGate
extends Node3D
## Procedural gate and lever assembly. Meshes are disposable presentation;
## the simulation's BuildingRegistry door is authoritative.

const SERVICE = preload("res://scripts/world/campaign2_fortification_gate_service.gd")

const CLOSED_HEIGHT := 2.8
const OPEN_LIFT := 3.25

var simulation: WorldSimulation
var gate_id := ""
var gate_hex := Vector2i.ZERO
var lever_hex := Vector2i.ZERO
var _gate_leaf: Node3D
var _lever_handle: Node3D
var _tween: Tween

func configure(source_simulation: WorldSimulation, source_gate: Dictionary, hex_radius: float, terrain_data: Campaign2WorldTerrainData) -> void:
	simulation = source_simulation
	gate_id = String(source_gate.get("id", ""))
	gate_hex = source_gate.get("hex", Vector2i.ZERO)
	lever_hex = source_gate.get("lever_hex", Vector2i.ZERO)
	name = "FortificationGate_" + gate_id
	position = HexGrid.axial_to_world(gate_hex, hex_radius, terrain_data.elevation_for_hex(gate_hex))
	var style := String(source_gate.get("style", "fort"))
	var timber := _material(Color("#68472d") if style != "city" else Color("#785538"))
	var iron := _material(Color("#45494b"), 0.58, 0.72)
	var stone := _material(Color("#555653"))
	var width := hex_radius * (2.3 if style in ["palace", "city"] else 1.48)
	var gate_assembly := Node3D.new()
	gate_assembly.name = "GateAssembly"
	gate_assembly.rotation.y = deg_to_rad(float(source_gate.get("rotation_degrees", 0.0)))
	add_child(gate_assembly)
	# Silverhart already has source-authored gate arches. Border forts need the
	# frame supplied here; do not stack a second arch over the authored ones.
	if style == "fort":
		_add_box(gate_assembly, "GatePostLeft", Vector3(-width * 0.56, 1.55, 0.0), Vector3(0.34, 3.1, 0.46), stone)
		_add_box(gate_assembly, "GatePostRight", Vector3(width * 0.56, 1.55, 0.0), Vector3(0.34, 3.1, 0.46), stone)
		_add_box(gate_assembly, "GateLintel", Vector3(0.0, 3.0, 0.0), Vector3(width * 1.35, 0.32, 0.5), timber)
	_gate_leaf = Node3D.new()
	_gate_leaf.name = "RaisingPortcullis"
	gate_assembly.add_child(_gate_leaf)
	_add_box(_gate_leaf, "TopRail", Vector3(0.0, 2.48, 0.0), Vector3(width * 1.02, 0.18, 0.18), timber)
	_add_box(_gate_leaf, "BottomRail", Vector3(0.0, 0.24, 0.0), Vector3(width * 1.02, 0.18, 0.18), timber)
	for index in range(7):
		var x := lerpf(-width * 0.47, width * 0.47, float(index) / 6.0)
		_add_box(_gate_leaf, "IronBar_%02d" % index, Vector3(x, 1.36, 0.0), Vector3(0.075, 2.2, 0.12), iron)
	_add_box(_gate_leaf, "CrossBrace", Vector3(0.0, 1.3, 0.0), Vector3(width * 0.96, 0.12, 0.15), timber)

	var lever_root := Node3D.new()
	lever_root.name = "GateControl"
	lever_root.position = HexGrid.axial_to_world(lever_hex - gate_hex, hex_radius, terrain_data.elevation_for_hex(lever_hex) - terrain_data.elevation_for_hex(gate_hex))
	add_child(lever_root)
	_add_cylinder(lever_root, "StoneFooting", Vector3(0.0, 0.18, 0.0), 0.48, 0.36, stone)
	_add_cylinder(lever_root, "IronPivot", Vector3(0.0, 0.95, 0.0), 0.12, 1.25, iron)
	_lever_handle = Node3D.new()
	_lever_handle.name = "LeverHandle"
	lever_root.add_child(_lever_handle)
	_add_beam(_lever_handle, "Handle", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.72, -0.62), 0.15, timber)
	_add_box(_lever_handle, "Grip", Vector3(0.0, 0.72, -0.62), Vector3(0.42, 0.16, 0.18), timber)
	_add_torus(lever_root, "PivotCollar", Vector3(0.0, 1.0, 0.0), 0.19, 0.045, iron)
	var click_area := Area3D.new()
	click_area.name = "LeverClickArea"
	click_area.input_ray_pickable = true
	click_area.collision_layer = 1
	click_area.collision_mask = 0
	var click_shape := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.85
	click_shape.shape = shape
	click_shape.position = Vector3(0.0, 1.0, 0.0)
	click_area.add_child(click_shape)
	lever_root.add_child(click_area)
	click_area.input_event.connect(_on_lever_input_event)
	var viewport := get_viewport()
	if viewport != null:
		viewport.physics_object_picking = true
	if simulation != null:
		simulation.building_registry.door_state_changed.connect(_on_gate_state_changed)
	_sync_gate_visual()

func _on_lever_input_event(_camera: Node, event: InputEvent, _event_position: Vector3, _normal: Vector3, _shape_index: int) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if simulation == null:
		return
	SERVICE.operate_gate(simulation, simulation.player_character_id, gate_id)
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()

func _on_gate_state_changed(changed_door_id: String) -> void:
	if changed_door_id == "gate_" + gate_id:
		_sync_gate_visual()

func _sync_gate_visual() -> void:
	if simulation == null or _gate_leaf == null:
		return
	var door := simulation.building_registry.get_door("gate_" + gate_id)
	if door == null:
		return
	var target_y := OPEN_LIFT if door.is_open() else 0.0
	if _tween != null and _tween.is_running():
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_gate_leaf, "position:y", target_y, 0.85)
	if _lever_handle != null:
		_lever_handle.rotation.z = -0.55 if door.is_open() else 0.0

func _material(colour: Color, roughness: float = 0.88, metallic: float = 0.0) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = colour
	result.roughness = roughness
	result.metallic = metallic
	return result

func _add_box(parent: Node3D, node_name: String, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	parent.add_child(instance)
	return instance

func _add_cylinder(parent: Node3D, node_name: String, at: Vector3, radius: float, height: float, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	parent.add_child(instance)
	return instance

func _add_torus(parent: Node3D, node_name: String, at: Vector3, radius: float, thickness: float, material: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thickness
	mesh.outer_radius = radius + thickness
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	parent.add_child(instance)
	return instance

func _add_beam(parent: Node3D, node_name: String, start: Vector3, finish: Vector3, thickness: float, material: Material) -> void:
	var direction := finish - start
	var instance := _add_box(parent, node_name, (start + finish) * 0.5, Vector3(thickness, direction.length(), thickness), material)
	instance.quaternion = Quaternion(Vector3.UP, direction.normalized())
