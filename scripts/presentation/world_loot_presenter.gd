class_name WorldLootPresenter
extends Node3D
## Lightweight world presentation for simulation-owned ground loot.
## The simulation remains authoritative; visuals are rebuilt from its registry.

var simulation: WorldSimulation
var hex_world_position: Callable
var _visuals: Dictionary = {}


func configure(world_simulation: WorldSimulation, position_for_hex: Callable) -> void:
	simulation = world_simulation
	hex_world_position = position_for_hex
	if simulation != null and not simulation.action_committed.is_connected(_on_action_committed):
		simulation.action_committed.connect(_on_action_committed)
	sync_ground_items()


func _exit_tree() -> void:
	if simulation != null and simulation.action_committed.is_connected(_on_action_committed):
		simulation.action_committed.disconnect(_on_action_committed)


func _on_action_committed(_event: SimulationEvent) -> void:
	sync_ground_items()


func sync_ground_items() -> void:
	if simulation == null or not hex_world_position.is_valid():
		return
	var live_ids: Dictionary = {}
	var offsets_by_hex: Dictionary = {}
	for ground_id_value in simulation.world_loot.ground_items.keys():
		var ground_id := String(ground_id_value)
		live_ids[ground_id] = true
		var entry: Dictionary = simulation.world_loot.ground_items[ground_id]
		var item: Dictionary = entry.get("item", {})
		var hex := Vector2i(int(entry.get("axial_q", 0)), int(entry.get("axial_r", 0)))
		var offset_index := int(offsets_by_hex.get(hex, 0))
		offsets_by_hex[hex] = offset_index + 1
		var angle := TAU * float(offset_index) / 6.0
		var offset := Vector3(cos(angle) * 0.28, 0.08, sin(angle) * 0.28)
		if not _visuals.has(ground_id) or not is_instance_valid(_visuals[ground_id]):
			_visuals[ground_id] = _create_visual(ground_id, entry, item, offset)
		else:
			var existing := _visuals[ground_id] as Node3D
			existing.position = hex_world_position.call(hex) + offset
			_update_visual_label(existing, item)
	for ground_id_value in _visuals.keys():
		var ground_id := String(ground_id_value)
		if live_ids.has(ground_id):
			continue
		var visual := _visuals[ground_id] as Node3D
		if is_instance_valid(visual):
			visual.queue_free()
		_visuals.erase(ground_id)


func _create_visual(ground_id: String, entry: Dictionary, item: Dictionary, offset: Vector3) -> Node3D:
	var visual := Node3D.new()
	visual.name = "GroundLoot_%s" % ground_id
	var hex := Vector2i(int(entry.get("axial_q", 0)), int(entry.get("axial_r", 0)))
	visual.position = hex_world_position.call(hex) + offset
	visual.add_to_group("world_pickups")
	visual.set_meta("ground_loot_id", ground_id)

	var item_type := String(item.get("type", "resource")).to_lower()
	var material := StandardMaterial3D.new()
	match item_type:
		"food":
			material.albedo_color = Color("#8b6842")
		"clothing", "armour", "armor":
			material.albedo_color = Color("#526c79")
		"weapon":
			material.albedo_color = Color("#8a8d91")
		_:
			material.albedo_color = Color("#92774f")
	material.roughness = 0.82

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "LootPile"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.13
	mesh.bottom_radius = 0.18
	mesh.height = 0.16
	mesh_instance.mesh = mesh
	mesh_instance.position = Vector3(0.0, 0.12, 0.0)
	mesh_instance.material_override = material
	visual.add_child(mesh_instance)

	var body := StaticBody3D.new()
	body.name = "PickupCollider"
	body.collision_layer = 1 << 19
	body.collision_mask = 0
	body.set_meta("campaign2_quest_prop_id", ground_id)
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.24
	collision.shape = sphere
	collision.position = Vector3(0.0, 0.18, 0.0)
	body.add_child(collision)
	visual.add_child(body)

	var label := Label3D.new()
	label.name = "ItemLabel"
	label.position = Vector3(0.0, 0.48, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 18
	label.outline_size = 4
	visual.add_child(label)
	_update_visual_label(visual, item)
	add_child(visual)
	return visual


func _update_visual_label(visual: Node3D, item: Dictionary) -> void:
	var label := visual.get_node_or_null("ItemLabel") as Label3D
	if label == null:
		return
	var item_name := String(item.get("name", item.get("id", "Item")))
	var quantity := int(item.get("quantity", 1))
	label.text = item_name if quantity <= 1 else "%s ×%d" % [item_name, quantity]
