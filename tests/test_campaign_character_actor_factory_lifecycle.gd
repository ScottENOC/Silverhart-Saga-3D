extends SceneTree

const ACTOR_FACTORY = preload("res://scripts/presentation/campaign_character_actor_factory.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var state: CharacterState = CharacterState.new("actor_factory_lifecycle_test", "Actor Lifecycle Test", Vector2i(0, 0))
	var state_ref: WeakRef = weakref(state)
	var actor := Node3D.new()
	ACTOR_FACTORY._connect_equipment_refresh(actor, state)
	assert(state.equipment_changed.get_connections().is_empty(), "An unattached actor must not connect an equipment callback.")

	root.add_child(actor)
	await process_frame
	assert(state.equipment_changed.get_connections().size() == 1, "Entering the SceneTree must connect the actor's equipment refresh callback.")

	root.remove_child(actor)
	assert(state.equipment_changed.get_connections().is_empty(), "Leaving the SceneTree must disconnect the equipment callback.")
	state = null
	assert(state_ref.get_ref() == null, "A detached actor that remains alive must not retain its RefCounted CharacterState.")

	root.add_child(actor)
	await process_frame
	assert(state_ref.get_ref() == null, "Re-entering after state release must not resurrect or retain stale simulation state.")
	actor.free()

	# Also cover the opposite lifetime order: freeing an attached actor must
	# disconnect its callback while the authoritative state remains alive.
	var attached_state: CharacterState = CharacterState.new("actor_factory_attached_test", "Attached Actor Test", Vector2i(0, 0))
	var attached_actor := Node3D.new()
	ACTOR_FACTORY._connect_equipment_refresh(attached_actor, attached_state)
	root.add_child(attached_actor)
	await process_frame
	assert(attached_state.equipment_changed.get_connections().size() == 1, "An attached actor must subscribe to equipment changes.")
	attached_actor.free()
	assert(attached_state.equipment_changed.get_connections().is_empty(), "Freeing an attached actor must disconnect its equipment callback.")
	attached_state.equipment_changed.emit()

	print("Campaign character actor factory lifecycle tests passed.")
	quit(0)
