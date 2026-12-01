class_name GarrickBarWipeController
extends Node
## Presentation-only ambient activity for Garrick while he is stationed behind the bar.
## It never moves the authoritative character or forces him back to the station.

const STATION_TOLERANCE_M := 0.24
const BAR_STATION_FACING_Y := 0.0
const BAR_WIPE_SCENE := preload("res://scenes/presentation/garrick_bar_wipe_modifier.tscn")

var modifier: GarrickBarWipeModifier
var _actor_root: Node3D
var _ara_actor: AraCharacterActor
var _interruption_source: Callable
var _station_world := Vector3.ZERO
var _wipe_start_world := Vector3.ZERO
var _wipe_end_world := Vector3.ZERO
var _warned_missing_actor := false
var _was_active := false


func configure(
	actor_root: Node3D,
	interruption_source: Callable,
	station_world: Vector3,
	wipe_start_world: Vector3,
	wipe_end_world: Vector3
) -> void:
	_actor_root = actor_root
	_interruption_source = interruption_source
	_station_world = station_world
	_wipe_start_world = wipe_start_world
	_wipe_end_world = wipe_end_world
	if _actor_root != null:
		# Face the bar, but leave the simulation's hex position untouched.
		_actor_root.rotation.y = BAR_STATION_FACING_Y
	_try_attach_modifier()


func _process(_delta: float) -> void:
	if _actor_root == null or not is_instance_valid(_actor_root):
		if modifier != null:
			modifier.active = false
		return
	if modifier == null:
		_try_attach_modifier()
		if modifier == null:
			return

	var should_wipe := _is_at_station() and not _is_interrupted()
	modifier.active = should_wipe
	if should_wipe and not _was_active and _ara_actor != null and is_instance_valid(_ara_actor):
		_ara_actor.play_idle()
	_was_active = should_wipe


func _try_attach_modifier() -> void:
	if _actor_root == null or not is_instance_valid(_actor_root):
		return
	_ara_actor = _actor_root.get_node_or_null("CharacterModel") as AraCharacterActor
	if _ara_actor == null or _ara_actor.model_root == null:
		return
	var skeleton := _find_skeleton(_ara_actor.model_root)
	if skeleton == null:
		if not _warned_missing_actor:
			_warned_missing_actor = true
			push_warning("Garrick bar wipe: his Ara model has no Skeleton3D.")
		return
	modifier = BAR_WIPE_SCENE.instantiate() as GarrickBarWipeModifier
	modifier.name = "GarrickBarWipePose"
	skeleton.add_child(modifier) # Runs after AraAnimationRetargeter.
	modifier.configure(Vector3.ZERO, Vector3.ZERO, Vector3.DOWN, 3.2, true)
	modifier.active = false


func _is_at_station() -> bool:
	return _actor_root.global_position.distance_to(_station_world) <= STATION_TOLERANCE_M


func _is_interrupted() -> bool:
	return _interruption_source.is_valid() and bool(_interruption_source.call())


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
