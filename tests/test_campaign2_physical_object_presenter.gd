extends SceneTree

const PRESENTER = preload("res://scripts/world/campaign2_physical_object_presenter.gd")
const LOCATIONS_PATH := "res://data/world/campaign2_multistory_locations.json"

var failures := 0

func _initialize() -> void:
	_test_every_authored_floor_object_has_a_specific_visual()
	_test_door_variants_are_distinct()
	_test_storage_and_resource_objects_are_not_generic_markers()
	if failures > 0:
		push_error("%d physical-object presentation test(s) failed." % failures)
		quit(1)
		return
	print("Campaign 2 physical-object presentation tests passed.")
	quit(0)

func _test_every_authored_floor_object_has_a_specific_visual() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOCATIONS_PATH))
	_check(parsed is Dictionary, "Multi-story location manifest must load")
	if not parsed is Dictionary:
		return
	var seen: Dictionary = {}
	var parent := Node3D.new()
	root.add_child(parent)
	for location in parsed.get("locations", []):
		for floor in location.get("floors", []):
			for object_data in floor.get("tile_objects", []):
				var object_type := String(object_data.get("type", ""))
				seen[object_type] = true
				_check(PRESENTER.SUPPORTED_TYPES.has(object_type), "Authored floor object type must have a dedicated visual: " + object_type)
				var marker := PRESENTER.present(parent, object_data, Vector2i.ZERO, HexGrid.DEFAULT_RADIUS_M)
				_check(marker != null, "Authored floor object must create a visual root: " + String(object_data.get("id", object_type)))
				if marker != null:
					_check(_count_meshes(marker) > 0, "Physical object must contain actual mesh geometry: " + String(object_data.get("id", object_type)))
	parent.free()
	_check(seen.size() >= 15, "Test should cover the full range of source-authored floor object types")

func _test_door_variants_are_distinct() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var open := PRESENTER.present(parent, {"id":"open","type":"door_open","position":{"q":0,"r":0}}, Vector2i.ZERO, HexGrid.DEFAULT_RADIUS_M)
	var closed := PRESENTER.present(parent, {"id":"closed","type":"door_closed","position":{"q":1,"r":0}}, Vector2i.ZERO, HexGrid.DEFAULT_RADIUS_M)
	var locked := PRESENTER.present(parent, {"id":"locked","type":"door_locked","position":{"q":2,"r":0}}, Vector2i.ZERO, HexGrid.DEFAULT_RADIUS_M)
	_check(open != null and closed != null and locked != null, "All physical door states must render")
	_check(open.get_node_or_null("DoorLeaf") != null and open.get_node("DoorLeaf").rotation.y != 0.0, "Open door leaf must be visibly swung clear")
	_check(closed.get_node_or_null("DoorLeaf") != null and is_zero_approx(closed.get_node("DoorLeaf").rotation.y), "Closed door leaf must remain in the frame")
	_check(locked.get_node_or_null("LockBar") != null, "Locked door must show a physical locking bar")
	parent.free()

func _test_storage_and_resource_objects_are_not_generic_markers() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var chest := PRESENTER.present(parent, {"id":"chest","type":"storage_chest","position":{"q":0,"r":0}}, Vector2i.ZERO, HexGrid.DEFAULT_RADIUS_M)
	var ore := PRESENTER.present(parent, {"id":"ore","type":"ore_node","ore_type":"ore_gold","position":{"q":1,"r":0}}, Vector2i.ZERO, HexGrid.DEFAULT_RADIUS_M)
	var herbs := PRESENTER.present(parent, {"id":"herbs","type":"herb_patch","position":{"q":2,"r":0}}, Vector2i.ZERO, HexGrid.DEFAULT_RADIUS_M)
	_check(chest.get_node_or_null("ChestLid") != null and chest.get_node_or_null("ChestLock") != null, "Storage chest must read as a container")
	_check(_count_named_prefix(ore, "OreCrystal_") == 3, "Ore node must present as a cluster, not a generic box")
	_check(_count_named_prefix(herbs, "HerbStem_") == 5, "Herb patch must present as a harvestable plant cluster")
	parent.free()

func _count_meshes(node: Node) -> int:
	var count := 1 if node is MeshInstance3D else 0
	for child in node.get_children():
		count += _count_meshes(child)
	return count

func _count_named_prefix(node: Node, prefix: String) -> int:
	var count := 0
	for child in node.get_children():
		if String(child.name).begins_with(prefix):
			count += 1
	return count

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
