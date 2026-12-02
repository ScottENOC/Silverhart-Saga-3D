class_name Campaign2DoorPresenter
extends Node3D
## 3D-only presentation for one authoritative BuildingRegistry door.
## The world simulation remains responsible for movement and line-of-sight rules.

const OPEN_ANGLE := PI * 96.0 / 180.0
const ANIMATION_SECONDS := 0.24

var door_hex: Vector2i = Vector2i.ZERO
var door_id := ""
var _registry: BuildingRegistry
var _leaf_pivots: Array[Node3D] = []
var _open_directions: Array[float] = []
var _closed_rotations: Array[float] = []
var _active_tween: Tween
var _target_open := false
var _presentation_priority := 0
var _preserve_binding_during_reparent := false


func configure_visual(
	world_hex: Vector2i,
	side: String,
	width: float,
	height: float,
	frame_colour: Color,
	leaf_colour: Color,
	double_door: bool = false
) -> void:
	door_hex = world_hex
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_leaf_pivots.clear()
	_open_directions.clear()
	_closed_rotations.clear()

	var safe_width := maxf(0.8, width)
	var safe_height := maxf(1.8, height)
	var normalised_side := side.to_lower()
	if normalised_side not in ["north", "south", "east", "west"]:
		normalised_side = "east"
	var east_west := normalised_side in ["east", "west"]
	var frame_material := _material(frame_colour)
	var leaf_material := _material(leaf_colour)
	if east_west:
		_add_box("DoorFrame_LeftJamb", Vector3(0.0, safe_height * 0.5, -safe_width * 0.5 + 0.08), Vector3(0.22, safe_height, 0.16), frame_material)
		_add_box("DoorFrame_RightJamb", Vector3(0.0, safe_height * 0.5, safe_width * 0.5 - 0.08), Vector3(0.22, safe_height, 0.16), frame_material)
		_add_box("DoorFrame_Lintel", Vector3(0.0, safe_height - 0.08, 0.0), Vector3(0.22, 0.16, safe_width), frame_material)
	else:
		_add_box("DoorFrame_LeftJamb", Vector3(-safe_width * 0.5 + 0.08, safe_height * 0.5, 0.0), Vector3(0.16, safe_height, 0.22), frame_material)
		_add_box("DoorFrame_RightJamb", Vector3(safe_width * 0.5 - 0.08, safe_height * 0.5, 0.0), Vector3(0.16, safe_height, 0.22), frame_material)
		_add_box("DoorFrame_Lintel", Vector3(0.0, safe_height - 0.08, 0.0), Vector3(safe_width, 0.16, 0.22), frame_material)

	var tangent := Vector3.FORWARD if east_west else Vector3.RIGHT
	var leaf_count := 2 if double_door else 1
	var leaf_width := safe_width / float(leaf_count)
	for index in range(leaf_count):
		var direction := -1.0 if index == 0 else 1.0
		if not double_door:
			direction = -1.0
		var hinge_offset := tangent * direction * (leaf_width * 0.5 if double_door else safe_width * 0.5)
		var pivot := Node3D.new()
		pivot.name = "DoorLeafPivot_%d" % index
		pivot.position = hinge_offset
		add_child(pivot)
		var leaf_size := Vector3(0.12, safe_height - 0.22, leaf_width * 0.96) if east_west else Vector3(leaf_width * 0.96, safe_height - 0.22, 0.12)
		var leaf_mesh := BoxMesh.new()
		leaf_mesh.size = leaf_size
		var leaf := MeshInstance3D.new()
		leaf.name = "DoorLeaf"
		leaf.mesh = leaf_mesh
		leaf.material_override = leaf_material
		leaf.position = -hinge_offset
		pivot.add_child(leaf)
		_leaf_pivots.append(pivot)
		_open_directions.append(1.0 if index == 0 else -1.0)
		_closed_rotations.append(pivot.rotation.y)


func bind_to_registry(registry: BuildingRegistry, explicit_door_id: String = "", presentation_priority: int = 1) -> bool:
	if registry == null:
		return false
	var state: BuildingDoorState
	if not explicit_door_id.is_empty():
		state = registry.get_door(explicit_door_id)
	else:
		state = registry.get_door_at(door_hex)
	if state == null:
		return false
	if _registry == registry and door_id == state.id:
		if presentation_priority > _presentation_priority:
			if not registry.register_door_presenter(door_id, self, presentation_priority):
				return false
			_presentation_priority = presentation_priority
		return true
	if _registry != null and is_instance_valid(_registry):
		_registry.unregister_door_presenter(door_id, self)
		if _registry.door_state_changed.is_connected(_on_door_state_changed):
			_registry.door_state_changed.disconnect(_on_door_state_changed)
		if _registry.door_presentation_owner_changed.is_connected(_on_door_presentation_owner_changed):
			_registry.door_presentation_owner_changed.disconnect(_on_door_presentation_owner_changed)
	_registry = registry
	door_id = state.id
	_presentation_priority = 0
	if not registry.door_state_changed.is_connected(_on_door_state_changed):
		registry.door_state_changed.connect(_on_door_state_changed)
	if not registry.door_presentation_owner_changed.is_connected(_on_door_presentation_owner_changed):
		registry.door_presentation_owner_changed.connect(_on_door_presentation_owner_changed)
	if not registry.register_door_presenter(door_id, self, presentation_priority):
		return false
	_presentation_priority = presentation_priority
	_apply_authoritative_state(true)
	return true

func begin_world_reparent() -> void:
	_preserve_binding_during_reparent = true


func end_world_reparent() -> void:
	_preserve_binding_during_reparent = false


func _exit_tree() -> void:
	if _preserve_binding_during_reparent:
		return
	if _registry != null and is_instance_valid(_registry):
		_registry.unregister_door_presenter(door_id, self)
		if _registry.door_state_changed.is_connected(_on_door_state_changed):
			_registry.door_state_changed.disconnect(_on_door_state_changed)
		if _registry.door_presentation_owner_changed.is_connected(_on_door_presentation_owner_changed):
			_registry.door_presentation_owner_changed.disconnect(_on_door_presentation_owner_changed)
	if _active_tween != null and _active_tween.is_running():
		_active_tween.kill()


func _on_door_presentation_owner_changed(changed_door_id: String, presenter: Node) -> void:
	if changed_door_id == door_id:
		set_presentation_active(presenter == self)


func set_presentation_active(active: bool) -> void:
	visible = active
	if active:
		_apply_authoritative_state(true)


func _on_door_state_changed(changed_door_id: String) -> void:
	if changed_door_id == door_id:
		_apply_authoritative_state(false)


func _apply_authoritative_state(immediate: bool) -> void:
	if _registry == null:
		return
	var state := _registry.get_door(door_id)
	if state == null:
		return
	_target_open = state.is_passable()
	if _active_tween != null and _active_tween.is_running():
		_active_tween.kill()
	if immediate or not is_inside_tree():
		for index in range(_leaf_pivots.size()):
			var pivot := _leaf_pivots[index]
			pivot.rotation.y = _closed_rotations[index] + (OPEN_ANGLE * _open_directions[index] if _target_open else 0.0)
		return
	_active_tween = create_tween().set_parallel(true)
	_active_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for index in range(_leaf_pivots.size()):
		var pivot := _leaf_pivots[index]
		var target := _closed_rotations[index] + (OPEN_ANGLE * _open_directions[index] if _target_open else 0.0)
		_active_tween.tween_property(pivot, "rotation:y", target, ANIMATION_SECONDS)


func is_targeting_open() -> bool:
	return _target_open


func get_leaf_count() -> int:
	return _leaf_pivots.size()


func _add_box(node_name: String, local_position: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = local_position
	instance.material_override = material
	add_child(instance)
	return instance


func _material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.88
	return material
