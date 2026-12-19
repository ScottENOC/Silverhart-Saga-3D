extends "res://tests/posing_test_base.gd"
## Verifies that equipment hand-offs preserve the visual node and its world pose.

const Actor := preload("res://scripts/presentation/ara_character_actor.gd")


func _run() -> void:
	var actor := Actor.new()
	root.add_child(actor)
	var source := Node3D.new()
	source.name = "SourceSocket"
	actor.add_child(source)
	var prop := Node3D.new()
	prop.name = "SwordVisual"
	source.add_child(prop)
	prop.position = Vector3(0.2, 0.4, -0.1)
	actor.equipment_attachments["weapon"] = source

	var destination := Node3D.new()
	destination.name = "DestinationSocket"
	actor.add_child(destination)
	var world_before := prop.global_transform
	var target := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.8, 0.0))
	var result: Dictionary = actor.transfer_equipment_visual("weapon", destination, target, 0.12)
	_check(bool(result.get("ok", false)), "valid transfer starts")
	_check(is_same(result.get("prop"), prop), "transfer returns the original prop instance")
	_check(prop.get_parent() == destination, "the original prop is reparented to the destination socket")
	_check(prop.global_transform.origin.distance_to(world_before.origin) < 0.0001, "reparenting preserves world position at hand-off")
	_check(actor.equipment_attachments.get("weapon") == destination, "the slot now owns the destination attachment")

	await create_timer(0.2).timeout
	_check(prop.transform.is_equal_approx(target), "prop reaches its destination-local grip transform")

	var interrupted_destination := Node3D.new()
	actor.add_child(interrupted_destination)
	var interrupted := actor.transfer_equipment_visual("weapon", interrupted_destination, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, 0.0)), 1.0)
	_check(bool(interrupted.get("ok", false)), "a subsequent transfer can begin")
	var final_destination := Node3D.new()
	actor.add_child(final_destination)
	var replacement := actor.transfer_equipment_visual("weapon", final_destination, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.25, 0.0)), 0.0)
	_check(bool(replacement.get("ok", false)), "a new transfer interrupts the previous tween safely")
	_check(is_same(replacement.get("prop"), prop), "interrupted transfer still retains the same prop instance")
	_check(prop.get_parent() == final_destination, "interrupted transfer leaves the prop attached to the latest destination")
	_check(prop.transform.is_equal_approx(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.25, 0.0))), "zero-duration replacement snaps to its requested transform")

	actor.queue_free()
