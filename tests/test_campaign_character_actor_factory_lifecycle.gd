extends SceneTree

const ACTOR_FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var state := CharacterState.new("actor_factory_lifecycle_test", "Actor Lifecycle Test", Vector2i(0, 0))
	var actor := Node3D.new()
	ACTOR_FACTORY._connect_equipment_refresh(actor, state)
	assert(state.equipment_changed.get_connections().is_empty(), "An unattached actor must not retain a CharacterState equipment callback.")

	root.add_child(actor)
	await process_frame
	assert(state.equipment_changed.get_connections().size() == 1, "Entering the SceneTree must connect the actor's equipment refresh callback.")

	root.remove_child(actor)
	assert(state.equipment_changed.get_connections().is_empty(), "Leaving the SceneTree must disconnect the callback and release its CharacterState capture.")

	root.add_child(actor)
	await process_frame
	assert(state.equipment_changed.get_connections().size() == 1, "Re-entering the SceneTree must reconnect the equipment refresh callback.")

	actor.free()
	assert(state.equipment_changed.get_connections().is_empty(), "Freeing the actor must disconnect the callback.")
	state.equipment_changed.emit()
	print("Campaign character actor factory lifecycle tests passed.")
	quit(0)
