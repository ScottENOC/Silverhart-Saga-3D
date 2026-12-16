extends SceneTree

const RESTORER := preload("res://scripts/presentation/campaign_dynamic_actor_restorer.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var simulation := WorldSimulation.new()
	var authored := CharacterState.new("authored_roster_npc", "Authored Resident", Vector2i(1, 1))
	var dynamic_npc := CharacterState.new("runtime_created_traveller", "Saved Traveller", Vector2i(3, 2))
	dynamic_npc.gender_presentation = "Feminine"
	var dynamic_wolf := AnimalCatalog.create_state("wolf", "runtime_created_wolf", "Grey Wolf", Vector2i(4, 2), 731)
	var dead_npc := CharacterState.new("runtime_created_dead", "Defeated Raider", Vector2i(5, 2))
	dead_npc.alive = false
	for state in [authored, dynamic_npc, dynamic_wolf, dead_npc]:
		simulation.register_character(state)

	var baselines := {"authored_roster_npc": authored.to_dict()}
	var diffs := {
		"runtime_created_traveller": {"__full_record": dynamic_npc.to_dict()},
		"runtime_created_wolf": {"__full_record": dynamic_wolf.to_dict()},
		"runtime_created_dead": {"__full_record": dead_npc.to_dict()},
		"authored_roster_npc": {"health": 42}
	}
	var ids: Array[String] = RESTORER.dynamic_character_ids(diffs, {}, baselines)
	_check(ids == ["runtime_created_dead", "runtime_created_traveller", "runtime_created_wolf"], "Only full-record characters absent from the authored baseline should be considered dynamic.")

	var parent := Node3D.new()
	parent.name = "DynamicActorTestWorld"
	root.add_child(parent)
	var actors_by_id: Dictionary = {}
	var position_for_hex := func(hex: Vector2i) -> Vector3:
		return Vector3(float(hex.x), 0.0, float(hex.y))
	var result: Dictionary = RESTORER.restore(
		simulation,
		parent,
		actors_by_id,
		diffs,
		{},
		baselines,
		{"body_variant": "female", "gender_presentation": "Feminine"},
		position_for_hex
	)
	_check(bool(result.get("ok", false)), "Dynamic actor restoration should complete without presentation errors.")
	_check(actors_by_id.has("runtime_created_traveller"), "A campaign-created humanoid NPC should receive a presentation actor.")
	_check(actors_by_id.has("runtime_created_wolf"), "A campaign-created animal should receive a CreatureActor presentation.")
	_check(not actors_by_id.has("runtime_created_dead"), "A dead dynamic character must not be respawned.")
	_check(not actors_by_id.has("authored_roster_npc"), "An authored baseline NPC must not be duplicated.")
	var restored_traveller := actors_by_id.get("runtime_created_traveller") as Node3D
	_check(restored_traveller != null and restored_traveller.position == Vector3(3.0, 0.0, 2.0), "Dynamic actor placement should use the saved CharacterState hex.")
	var restored_wolf := actors_by_id.get("runtime_created_wolf") as CreatureActor
	_check(restored_wolf != null and restored_wolf.simulation_state == dynamic_wolf and restored_wolf.axial_hex == Vector2i(4, 2), "Animal presentation should retain its authoritative simulation state and axial placement.")

	var second_result: Dictionary = RESTORER.restore(
		simulation,
		parent,
		actors_by_id,
		diffs,
		{},
		baselines,
		{"body_variant": "female"},
		position_for_hex
	)
	_check(bool(second_result.get("ok", false)) and actors_by_id.size() == 2, "Repeated restoration must not duplicate already-present actors.")

	# A failed restore must not leave a subset of dynamic actors attached to the world.
	var failure_simulation := WorldSimulation.new()
	var valid_staged_npc := CharacterState.new("valid_staged_npc", "Valid Staged NPC", Vector2i(6, 2))
	var unsupported_creature := CharacterState.new("unsupported_saved_creature", "Unsupported Creature", Vector2i(7, 2))
	unsupported_creature.creature_kind = "unregistered_beast"
	failure_simulation.register_character(valid_staged_npc)
	failure_simulation.register_character(unsupported_creature)
	var failure_diffs := {
		"valid_staged_npc": {"__full_record": valid_staged_npc.to_dict()},
		"unsupported_saved_creature": {"__full_record": unsupported_creature.to_dict()},
		"missing_saved_character": {"__full_record": CharacterState.new("missing_saved_character", "Missing Character", Vector2i(8, 2)).to_dict()}
	}
	var failure_parent := Node3D.new()
	root.add_child(failure_parent)
	var failure_actors: Dictionary = {}
	var failure_result: Dictionary = RESTORER.restore(
		failure_simulation,
		failure_parent,
		failure_actors,
		failure_diffs,
		{},
		{},
		{"body_variant": "female"},
		position_for_hex
	)
	_check(not bool(failure_result.get("ok", false)), "Missing saved character state or unsupported creature presentation must fail restoration.")
	_check(failure_parent.get_child_count() == 0 and failure_actors.is_empty(), "A failed dynamic actor restore must not leave partially-created actors in the world.")
	_check(failure_result.get("created", []).is_empty(), "A failed dynamic actor restore must report no actors as committed.")

	failure_parent.free()
	failure_simulation.free()
	parent.queue_free()
	simulation.free()
	if failures > 0:
		push_error("%d dynamic actor restoration assertion(s) failed." % failures)
		quit(1)
	else:
		print("Dynamic campaign actor restoration tests passed.")
		quit(0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: " + message)
