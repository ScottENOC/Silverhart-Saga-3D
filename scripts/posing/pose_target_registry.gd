extends RefCounted
## Named places in the world that poses can aim at: a point, a node, or a bone on ANY character. Characters that share
## one registry can aim at each other ("wren.head", "aldric.fingertip_right") without knowing about each other's rigs.
##
## Every entry is stored as a Callable returning the current world position, so moving targets just work. A bone anchor
## reads the pose its character ended its last update with, so it can be up to one frame behind.
## PoseDirector registers "<id>.head", "<id>.chest", "<id>.hand_right", "<id>.hand_left", "<id>.fingertip_right" and
## "<id>.fingertip_left" for its own character when it is given an id.

var _entries := {}


func set_point(target_name: String, world_position: Vector3) -> void:
	_entries[target_name] = func() -> Vector3: return world_position


## Tracks a node. `offset` is in the node's own space.
func set_node(target_name: String, node: Node3D, offset: Vector3 = Vector3.ZERO) -> void:
	var last := node.global_transform * offset
	_entries[target_name] = func() -> Vector3:
		if is_instance_valid(node) and node.is_inside_tree():
			last = node.global_transform * offset
		return last


## Any source of a world position: a Callable returning a Vector3. A bone on a character is registered this way, through
## that character's PoseAnchorRecorder (never by reading the skeleton's pose directly, which would give the pose before its
## layers moved it).
func set_getter(target_name: String, position_getter: Callable) -> void:
	if position_getter.is_valid():
		_entries[target_name] = position_getter


func remove(target_name: String) -> void:
	_entries.erase(target_name)


func has(target_name: String) -> bool:
	return _entries.has(target_name)


func names() -> Array:
	var list: Array = _entries.keys()
	list.sort()
	return list


## A Callable returning the target's current world position, or an invalid Callable if the name is unknown.
func getter(target_name: String) -> Callable:
	return _entries.get(target_name, Callable())


## The target's current world position, or null if the name is unknown.
func position(target_name: String) -> Variant:
	var found: Callable = getter(target_name)
	return found.call() if found.is_valid() else null
