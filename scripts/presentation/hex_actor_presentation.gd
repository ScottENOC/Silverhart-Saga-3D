class_name HexActorPresentation
extends Node3D

@export var movement_duration: float = 0.40
@export var locomotion_stop_grace: float = 0.12

var movement_tween: Tween
var locomotion_stop_tween: Tween
var _choreography_motion_owner: StringName = &""


func present_move_to(
	world_position: Vector3,
	facing_rotation: float = NAN,
	duration_override: float = -1.0
) -> void:
	if _choreography_motion_owner != &"":
		return
	if movement_tween != null and movement_tween.is_running():
		movement_tween.kill()
	if locomotion_stop_tween != null and locomotion_stop_tween.is_running():
		locomotion_stop_tween.kill()

	var duration := movement_duration if duration_override <= 0.0 else maxf(0.01, duration_override)
	_set_locomotion(true)
	movement_tween = create_tween()
	# Hexes are logical waypoints, not places to brake. Linear interpolation
	# keeps ground speed constant through each centre; the next step continues
	# from this exact position without an ease-out/ease-in stop.
	movement_tween.set_trans(Tween.TRANS_LINEAR)
	movement_tween.tween_property(self, "global_position", world_position, duration)

	# Movement callers may provide an authored facing, but ordinary path
	# steps should face the direction of travel automatically. This keeps
	# actors turning correctly around bends without requiring every caller
	# to duplicate the world-space direction calculation.
	if is_nan(facing_rotation):
		var travel_direction := world_position - global_position
		travel_direction.y = 0.0
		if travel_direction.length_squared() > 0.0001:
			var direction_index := HexGrid.direction_index_from_world_vector(travel_direction)
			if direction_index >= 0:
				facing_rotation = HexGrid.yaw_for_direction(direction_index)
	if not is_nan(facing_rotation):
		var shortest_turn := wrapf(facing_rotation - global_rotation.y, -PI, PI)
		movement_tween.parallel().tween_property(
			self,
			"global_rotation:y",
			global_rotation.y + shortest_turn,
			minf(0.16, duration * 0.6)
		)

	movement_tween.tween_callback(_finish_locomotion)


## Temporarily gives a choreography exclusive ownership of this visual actor's world transform.
## This never changes the character's logical simulation position.
func acquire_choreography_motion(owner: StringName) -> Dictionary:
	if owner == &"":
		return _choreography_motion_fail("a non-empty choreography owner is required")
	if _choreography_motion_owner != &"":
		return _choreography_motion_fail("visual root motion is already owned by %s" % _choreography_motion_owner)
	if movement_tween != null and movement_tween.is_running():
		movement_tween.kill()
	if locomotion_stop_tween != null and locomotion_stop_tween.is_running():
		locomotion_stop_tween.kill()
	_set_locomotion(false)
	_choreography_motion_owner = owner
	return {"ok": true, "reason": "", "start_transform": global_transform}


## Applies one authored world-space root pose while the caller holds the lease.
## Rotation is accepted; scale remains owned by the actor presentation setup.
func set_choreography_root_transform(owner: StringName, world_transform: Transform3D) -> Dictionary:
	if owner == &"" or owner != _choreography_motion_owner:
		return _choreography_motion_fail("caller does not own this visual root")
	var actor_scale := global_transform.basis.get_scale()
	var rotation_basis := world_transform.basis.orthonormalized()
	global_transform = Transform3D(rotation_basis.scaled(actor_scale), world_transform.origin)
	return {"ok": true, "reason": ""}


## Releases exclusive root ownership without snapping or resuming ordinary locomotion.
func release_choreography_motion(owner: StringName) -> Dictionary:
	if owner == &"" or owner != _choreography_motion_owner:
		return _choreography_motion_fail("caller does not own this visual root")
	_choreography_motion_owner = &""
	return {"ok": true, "reason": ""}


func choreography_motion_owner() -> StringName:
	return _choreography_motion_owner


func _choreography_motion_fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


func stop_moving() -> void:
	if movement_tween != null and movement_tween.is_running():
		movement_tween.kill()
	if locomotion_stop_tween != null and locomotion_stop_tween.is_running():
		locomotion_stop_tween.kill()
	_set_locomotion(false)


func _finish_locomotion() -> void:
	# Path steps arrive on a fixed cadence. Keep the walk cycle alive briefly
	# after a segment ends so frame scheduling jitter cannot insert an idle
	# animation between adjacent hexes. A new step cancels this pending stop.
	if locomotion_stop_tween != null and locomotion_stop_tween.is_running():
		locomotion_stop_tween.kill()
	locomotion_stop_tween = create_tween()
	locomotion_stop_tween.tween_interval(maxf(0.0, locomotion_stop_grace))
	locomotion_stop_tween.tween_callback(func() -> void:
		if movement_tween == null or not movement_tween.is_running():
			_set_locomotion(false)
	)


func _set_locomotion(is_moving: bool) -> void:
	var character_model := get_node_or_null("CharacterModel")
	if character_model != null and character_model.has_method("set_moving"):
		character_model.call("set_moving", is_moving)
