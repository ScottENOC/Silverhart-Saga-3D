class_name Campaign2DoorLeaf
extends Node3D
## A single piece of wood in a doorway. The simulation owns its state;
## this node only presents the slab and forwards clicks to that state.

const HEIGHT := 2.42
const THICKNESS := 0.12
const OPEN_ANGLE := PI * 0.5

var door_hex: Vector2i = Vector2i.ZERO
var door_id: String = ""
var door_side: String = "east"
var leaf_width: float = 1.0
var leaf_material: Material
var _hinge_sign: float = 1.0
var _area: Area3D
var _leaf_mesh: MeshInstance3D
var _tween: Tween
var _simulation: WorldSimulation

func configure(hex: Vector2i, side: String, width: float, colour: Color, registry_door_id: String = "") -> void:
	door_hex = hex
	door_id = registry_door_id.strip_edges()
	door_side = side.to_lower()
	leaf_width = maxf(0.5, width)
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.88
	leaf_material = material

func _ready() -> void:
	var tangent := Vector3.FORWARD if door_side in ["east", "west"] else Vector3.RIGHT
	_hinge_sign = -1.0 if door_side in ["east", "north"] else 1.0
	var leaf := BoxMesh.new()
	leaf.size = Vector3(THICKNESS, HEIGHT, leaf_width) if door_side in ["east", "west"] else Vector3(leaf_width, HEIGHT, THICKNESS)
	_leaf_mesh = MeshInstance3D.new()
	_leaf_mesh.name = "Wood"
	_leaf_mesh.mesh = leaf
	_leaf_mesh.material_override = leaf_material
	_leaf_mesh.position = tangent * (leaf_width * 0.5)
	add_child(_leaf_mesh)

	_area = Area3D.new()
	_area.name = "ClickArea"
	_area.input_ray_pickable = true
	_area.collision_layer = 1
	_area.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = leaf.size
	collision.shape = shape
	collision.position = _leaf_mesh.position
	_area.add_child(collision)
	add_child(_area)
	_area.input_event.connect(_on_input_event)
	get_viewport().physics_object_picking = true
	var simulations := get_tree().get_nodes_in_group("world_simulations")
	if not simulations.is_empty():
		_simulation = simulations[0] as WorldSimulation
	if _simulation != null:
		_simulation.building_registry.door_state_changed.connect(_on_door_state_changed)
	_sync_from_simulation()

func _on_input_event(_camera: Node, event: InputEvent, _event_position: Vector3, _normal: Vector3, _shape_index: int) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	if _simulation == null:
		return
	var door := _get_door()
	if door == null:
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if door.is_open():
			_simulation.building_registry.set_door_open(door.id, false)
		elif not door.locked:
			_simulation.building_registry.set_door_open(door.id, true)
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		if door.locked:
			_simulation.building_registry.unlock_door(door.id)
		else:
			if door.is_open():
				_simulation.building_registry.set_door_open(door.id, false)
			_simulation.building_registry.lock_door(door.id)
	get_viewport().set_input_as_handled()

func _on_door_state_changed(changed_door_id: String) -> void:
	if _simulation == null:
		return
	var door := _simulation.building_registry.get_door_at(door_hex)
	if door != null and door.id == changed_door_id:
		_sync_from_simulation()

func _get_door() -> BuildingDoorState:
	if _simulation == null:
		return null
	if not door_id.is_empty():
		return _simulation.building_registry.get_door(door_id)
	return _simulation.building_registry.get_door_at(door_hex)

func _sync_from_simulation() -> void:
	if _simulation == null:
		return
	var door := _simulation.building_registry.get_door_at(door_hex)
	if door == null:
		return
	var target_angle := OPEN_ANGLE * _hinge_sign if door.is_open() else 0.0
	if _tween != null and _tween.is_running():
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(self, "rotation:y", target_angle, 0.22)
