extends Area3D
## Keeps a source hoofprint's visual and click target in sync with the
## party's current Knowledge: Nature rank while its world chunk stays loaded.

const TRACKING_SERVICE = preload("res://scripts/simulation/unicorn_tracking_service.gd")

var simulation: WorldSimulation
var track_hex: Vector2i = Vector2i.ZERO
var _last_nature_rank := -1
var _hit_shape: CollisionShape3D


func configure(source_simulation: WorldSimulation, source_hex: Vector2i) -> void:
	simulation = source_simulation
	track_hex = source_hex
	_hit_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_last_nature_rank = -1
	sync_visibility()


func _process(_delta: float) -> void:
	if simulation == null or not is_instance_valid(simulation):
		return
	var player := simulation.get_character(simulation.player_character_id)
	var nature_rank := TRACKING_SERVICE.nature_rank_for_character(player)
	if nature_rank != _last_nature_rank:
		sync_visibility()


## Public so deterministic tests and skill-change owners can refresh immediately.
func sync_visibility() -> void:
	if simulation == null or not is_instance_valid(simulation):
		visible = false
		if _hit_shape != null and is_instance_valid(_hit_shape):
			_hit_shape.disabled = true
		_last_nature_rank = -1
		return
	var player := simulation.get_character(simulation.player_character_id)
	var nature_rank := TRACKING_SERVICE.nature_rank_for_character(player)
	_last_nature_rank = nature_rank
	var revealed := TRACKING_SERVICE.track_is_visible(track_hex, nature_rank)
	visible = revealed
	if _hit_shape == null or not is_instance_valid(_hit_shape):
		_hit_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _hit_shape != null:
		_hit_shape.disabled = not revealed
