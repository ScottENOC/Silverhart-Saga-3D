extends SceneTree

func _initialize() -> void:
	_test_owner_scoped_leases_compose_and_release_independently()
	_test_unregistration_invalidates_outstanding_leases()
	_test_character_restore_clears_only_replaced_character_leases()
	_test_full_load_clears_all_runtime_leases()
	print("World simulation activity lease tests passed.")
	quit(0)


func _test_owner_scoped_leases_compose_and_release_independently() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("remote", "Remote", Vector2i(10, 0)))
	simulation.register_character(CharacterState.new("other", "Other", Vector2i(20, 0)))

	assert(not bool(simulation.acquire_character_simulation_lease("missing", "quest", "quest:missing").get("ok", false)))
	assert(not bool(simulation.acquire_character_simulation_lease("remote", "", "quest:remote").get("ok", false)))
	assert(not bool(simulation.acquire_character_simulation_lease("remote", "quest", "").get("ok", false)))

	var quest_claim := simulation.acquire_character_simulation_lease("remote", "quest", "quest:remote")
	assert(bool(quest_claim.get("ok", false)))
	assert(bool(quest_claim.get("acquired", false)))
	assert(simulation.has_character_simulation_lease("remote"))

	var repeated_claim := simulation.acquire_character_simulation_lease("remote", "quest", "quest:remote")
	assert(bool(repeated_claim.get("ok", false)))
	assert(not bool(repeated_claim.get("acquired", true)), "Repeated acquisition by the same owner must be idempotent.")

	var collision := simulation.acquire_character_simulation_lease("other", "combat", "quest:remote")
	assert(not bool(collision.get("ok", false)), "A lease token cannot be reused for another owner or character.")

	var combat_claim := simulation.acquire_character_simulation_lease("remote", "combat", "combat:encounter-1:remote")
	assert(bool(combat_claim.get("ok", false)))
	var unrelated_claim := simulation.acquire_character_simulation_lease("other", "quest", "quest:other")
	assert(bool(unrelated_claim.get("ok", false)))
	assert(bool(simulation.release_character_simulation_lease("quest:remote").get("released", false)))
	assert(simulation.has_character_simulation_lease("remote"), "Releasing the quest lease must not release the combat lease.")
	assert(simulation.has_character_simulation_lease("other"), "A lease on an unrelated entity must remain independent.")

	assert(bool(simulation.release_character_simulation_lease("combat:encounter-1:remote").get("released", false)))
	assert(not simulation.has_character_simulation_lease("remote"))
	assert(simulation.has_character_simulation_lease("other"))
	assert(bool(simulation.release_character_simulation_lease("quest:other").get("released", false)))
	var repeated_release := simulation.release_character_simulation_lease("combat:encounter-1:remote")
	assert(bool(repeated_release.get("ok", false)))
	assert(not bool(repeated_release.get("released", true)), "Repeated release must be a safe no-op.")
	simulation.free()


func _test_unregistration_invalidates_outstanding_leases() -> void:
	var simulation := WorldSimulation.new()
	var original := CharacterState.new("remote", "Remote", Vector2i(10, 0))
	simulation.register_character(original)
	assert(bool(simulation.acquire_character_simulation_lease("remote", "combat", "combat:stale:remote").get("ok", false)))

	assert(simulation.unregister_character("remote"))
	assert(not simulation.has_character_simulation_lease("remote"))
	simulation.register_character(CharacterState.new("remote", "Remote Recreated", Vector2i(11, 0)))
	assert(not simulation.has_character_simulation_lease("remote"), "A stale lease must not pin a later registration with the same character ID.")
	var stale_release := simulation.release_character_simulation_lease("combat:stale:remote")
	assert(bool(stale_release.get("ok", false)))
	assert(not simulation.has_character_simulation_lease("remote"))
	simulation.free()


func _test_character_restore_clears_only_replaced_character_leases() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("restored", "Restored", Vector2i(10, 0)))
	simulation.register_character(CharacterState.new("unrelated", "Unrelated", Vector2i(20, 0)))
	assert(bool(simulation.acquire_character_simulation_lease("restored", "quest", "quest:restored").get("ok", false)))
	assert(bool(simulation.acquire_character_simulation_lease("unrelated", "quest", "quest:unrelated").get("ok", false)))

	var replacement := CharacterState.new("restored", "Restored From Snapshot", Vector2i(12, 0))
	assert(not simulation.restore_character_states([replacement, replacement]), "An invalid restore batch must fail before changing leases.")
	assert(simulation.has_character_simulation_lease("restored"), "A rejected restore must preserve existing leases.")
	assert(simulation.restore_character_states([replacement]))
	assert(not simulation.has_character_simulation_lease("restored"), "A replaced character must not retain a lease from the previous runtime state.")
	assert(simulation.has_character_simulation_lease("unrelated"), "Restoring one character must not clear another character's independent lease.")
	simulation.free()


func _test_full_load_clears_all_runtime_leases() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("remote", "Remote", Vector2i(10, 0)))
	assert(bool(simulation.acquire_character_simulation_lease("remote", "quest", "quest:remote").get("ok", false)))
	simulation.is_in_combat = true
	simulation.pending_reaction = {"request_id": 9}
	simulation.pending_attack_context = {"attacker_id": "remote"}
	simulation.pending_move_context = {"mover_id": "remote"}
	simulation.pending_spell_context = {"caster_id": "remote"}
	var snapshot := simulation.to_dict()
	assert(not snapshot.has("is_in_combat"), "A full simulation snapshot must not serialize a resumable encounter flag.")
	simulation.load_dict(snapshot)
	assert(simulation.get_character("remote") != null, "The full snapshot should restore the authoritative character record.")
	assert(not simulation.has_character_simulation_lease("remote"), "A full snapshot load must clear process-local lease handles.")
	assert(not simulation.is_in_combat, "A full snapshot load must never resume an active encounter.")
	assert(simulation.pending_reaction.is_empty() and simulation.pending_attack_context.is_empty() and simulation.pending_move_context.is_empty() and simulation.pending_spell_context.is_empty(), "A full snapshot load must clear every transient combat/action context.")
	assert(simulation.next_reaction_request_id == 1, "A full snapshot load must reset reaction request sequencing.")
	simulation.free()
