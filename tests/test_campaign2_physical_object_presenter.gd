extends SceneTree

const PRESENTER = preload("res://scripts/world/campaign2_physical_object_presenter.gd")
const LOCATIONS_PATH := "res://data/world/campaign2_multistory_locations.json"

var failures := 0

func _initialize() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOCATIONS_PATH))
	_check(parsed is Dictionary, "Multi-story location manifest must load")
	if not parsed is Dictionary:
		quit(1)
		return
	_test_doors_remain_owned_by_building_system()
	var parent := Node3D.new()
	root.add_child(parent)
	var seen: Dictionary = {}
	for location in parsed.get("locations", []):
		var anchor_data: Dictionary = location.get("anchor", {})
		var anchor := Vector2i(int(anchor_data.get("q", 0)), int(anchor_data.get("r", 0)))
		for floor in location.get("floors", []):
			for object_data in floor.get("tile_objects", []):
				var object_type := String(object_data.get("type", ""))
				if object_type in ["door_open", "door_closed", "door_locked", "secret_door"]:
					continue
				seen[object_type] = true
				_check(PRESENTER.SUPPORTED_TYPES.has(object_type), "Authored object type needs dedicated geometry: " + object_type)
				var visual := PRESENTER.present(parent, object_data, anchor, HexGrid.DEFAULT_RADIUS_M)
				_check(visual != null, "Authored object must create a visual: " + String(object_data.get("id", object_type)))
				if visual != null:
					_check(_count_meshes(visual) > 0, "Dedicated object visual must contain mesh geometry: " + String(object_data.get("id", object_type)))
	_check(seen.size() >= 15, "Test must exercise the full authored object-type range")
	parent.free()
	if failures > 0:
		push_error("%d physical-object presentation test(s) failed." % failures)
		quit(1)
		return
	print("Campaign 2 physical-object presentation tests passed.")
	quit(0)

func _test_doors_remain_owned_by_building_system() -> void:
	var parent := Node3D.new()
	for object_type in ["door_open", "door_closed", "door_locked", "secret_door"]:
		var result := PRESENTER.present(parent, {"id": object_type, "type": object_type, "position": {"q": 0, "r": 0}}, Vector2i.ZERO, HexGrid.DEFAULT_RADIUS_M)
		_check(result == null, "Door visuals must remain with BuildingRegistry and the location runtime: " + object_type)
	_check(parent.get_child_count() == 0, "Generic presenter must not create duplicate door meshes")
	parent.free()

func _count_meshes(node: Node) -> int:
	var count := 1 if node is MeshInstance3D else 0
	for child in node.get_children():
		count += _count_meshes(child)
	return count

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
