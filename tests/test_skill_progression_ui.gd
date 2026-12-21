extends SceneTree

const CHARACTER_STATE_SCRIPT = preload("res://scripts/simulation/character_state.gd")
const SKILL_CATALOG_SCRIPT = preload("res://scripts/simulation/skill_catalog.gd")
const SKILL_PROGRESSION_SCRIPT = preload("res://scripts/simulation/skill_progression.gd")

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var character = CHARACTER_STATE_SCRIPT.new("skill_test", "Skill Test")
	character.attributes = {"strength": 2, "agility": 0, "elf": 1}
	SKILL_PROGRESSION_SCRIPT.initialise(character)

	var eligibility := SKILL_PROGRESSION_SCRIPT.can_purchase(character, "iron_grip")
	_check(bool(eligibility.get("ok", false)), "A root skill with an available matching pool should be purchasable")
	_check(String(eligibility.get("funding_pool", "")) == "strength", "A strength-tree skill should use the strength pool")

	var purchase := SKILL_PROGRESSION_SCRIPT.purchase(character, "iron_grip")
	_check(bool(purchase.get("ok", false)), "Purchasing a legal skill should succeed")
	_check(int(character.skills.get("iron_grip", 0)) == 1, "Purchasing should increase the skill rank")
	_check(int(character.attributes.get("strength", 0)) == 1, "Purchasing should deduct exactly one point from the selected pool")
	_check(int(character.skill_spent_by_pool.get("strength", 0)) == 1, "The spent-points ledger should record the purchase")
	_check(int(character.skill_spent_by_id.get("iron_grip", 0)) == 1, "The per-skill ledger should record the purchase")

	var capped := SKILL_PROGRESSION_SCRIPT.can_purchase(character, "iron_grip")
	_check(String(capped.get("reason", "")) == "maximum_rank_reached", "A one-rank skill should reject a second purchase")

	var locked := SKILL_PROGRESSION_SCRIPT.can_purchase(character, "ageless_patience")
	_check(String(locked.get("reason", "")) == "prerequisite_missing", "A skill with an unmet prerequisite should remain locked")

	var misc_character = CHARACTER_STATE_SCRIPT.new("misc_test", "Misc Test")
	misc_character.attributes = {"strength": 1, "agility": 1}
	SKILL_PROGRESSION_SCRIPT.initialise(misc_character)
	var misc_eligibility := SKILL_PROGRESSION_SCRIPT.can_purchase(misc_character, "appraisal")
	_check(String(misc_eligibility.get("reason", "")) == "funding_pool_choice_required", "Misc skills with multiple eligible pools should require an explicit pool choice")
	var misc_purchase := SKILL_PROGRESSION_SCRIPT.purchase(misc_character, "appraisal", "agility")
	_check(bool(misc_purchase.get("ok", false)), "A misc skill should purchase successfully with an explicitly selected pool")
	_check(int(misc_character.attributes.get("agility", 0)) == 0, "Misc purchase should deduct from the selected pool")
	_check(int(misc_character.attributes.get("strength", 0)) == 1, "Misc purchase should leave other pools unchanged")

	var report := SKILL_PROGRESSION_SCRIPT.accounting_report(character)
	for pool_name in report.get("pools", {}):
		var pool: Dictionary = report.pools[pool_name]
		_check(bool(pool.get("balanced", false)), "Point accounting should balance for pool %s" % String(pool_name))

	var restored = CHARACTER_STATE_SCRIPT.from_dict(character.to_dict())
	_check(int(restored.skills.get("iron_grip", 0)) == 1, "Purchased skill ranks should survive CharacterState save/load")
	_check(int(restored.attributes.get("strength", 0)) == 1, "Remaining points should survive CharacterState save/load")
	_check(int(restored.skill_spent_by_pool.get("strength", 0)) == 1, "Pool spending ledger should survive CharacterState save/load")
	_check(int(restored.skill_spent_by_id.get("iron_grip", 0)) == 1, "Per-skill spending ledger should survive CharacterState save/load")


	var respec_character = CHARACTER_STATE_SCRIPT.new("respec_test", "Respec Test")
	respec_character.attributes = {"strength": 2}
	respec_character.skills = {"health": 1}
	respec_character.free_skill_ranks = {"health": 1}
	SKILL_PROGRESSION_SCRIPT.initialise(respec_character)
	var respec_purchase := SKILL_PROGRESSION_SCRIPT.purchase(respec_character, "iron_grip")
	_check(bool(respec_purchase.get("ok", false)), "Respec fixture should purchase a paid skill rank")
	var respec_result := SKILL_PROGRESSION_SCRIPT.respec(respec_character)
	_check(bool(respec_result.get("ok", false)), "A valid respec should complete")
	_check(int(respec_character.attributes.get("strength", 0)) == 2, "Respec should refund the exact paid pool")
	_check(not respec_character.skills.has("iron_grip"), "Respec should remove ranks recorded as paid")
	_check(int(respec_character.skills.get("health", 0)) == 1, "Respec should preserve untracked/free ranks")
	_check(int(respec_result.get("refunded_points", 0)) == 1, "Respec should report the exact number of refunded points")
	var repeated_respec := SKILL_PROGRESSION_SCRIPT.respec(respec_character)
	_check(int(repeated_respec.get("refunded_points", -1)) == 0, "A repeated respec should not refund the same points twice")
	var respec_report := SKILL_PROGRESSION_SCRIPT.accounting_report(respec_character)
	_check(bool(respec_report.pools.strength.get("balanced", false)), "Respec should preserve the strength-pool accounting invariant")


	var corrupt_ledger_character = CHARACTER_STATE_SCRIPT.new("corrupt_respec_test", "Corrupt Respec Test")
	corrupt_ledger_character.attributes = {"strength": 0}
	corrupt_ledger_character.skills = {"iron_grip": 1}
	corrupt_ledger_character.skill_progression_initialized = true
	corrupt_ledger_character.skill_spent_by_id = {"iron_grip": 1}
	corrupt_ledger_character.skill_spent_by_pool = {"strength": 2}
	var corrupt_result := SKILL_PROGRESSION_SCRIPT.respec(corrupt_ledger_character)
	_check(not bool(corrupt_result.get("ok", true)), "A mismatched spending ledger should reject respec")
	_check(int(corrupt_ledger_character.skills.get("iron_grip", 0)) == 1, "A rejected respec must not partially remove skill ranks")
	_check(int(corrupt_ledger_character.attributes.get("strength", 0)) == 0, "A rejected respec must not partially refund points")

	var derived_character = CHARACTER_STATE_SCRIPT.new("derived_respec_test", "Derived Respec Test")
	derived_character.skills = {"quickRecovery": 1, "timePointRate": 1}
	derived_character.sync_skill_effects()
	_check(derived_character.quick_recovery_rank == 1, "A learned Quick Recovery rank should update its derived rank")
	_check(is_equal_approx(derived_character.time_points_per_tick, 1.05), "A learned Time Point Rate rank should update its derived tick rate")
	derived_character.skills.clear()
	derived_character.sync_skill_effects()
	_check(derived_character.quick_recovery_rank == 0, "Removing Quick Recovery should clear its derived rank")
	_check(is_equal_approx(derived_character.time_points_per_tick, 1.0), "Removing Time Point Rate should restore the base tick rate")

	_check(SKILL_CATALOG_SCRIPT.get_skill("iron_grip").get("name", "") == "Iron Grip", "The UI catalogue should expose skill display metadata")
	for removed_id in ["learn_haste", "learn_slow", "learn_barkskin_spell", "learn_blink", "learn_call_of_the_wild", "learn_camouflage", "learn_chain_lightning", "learn_command", "learn_condemn", "learn_curse", "learn_divine_wrath", "learn_energy_shield", "learn_excommunicate", "learn_force_push", "learn_gravity_well", "learn_mark_of_guilt", "learn_natures_vigor", "learn_root", "learn_spore_cloud", "arcane_quickened", "arcane_slowed", "divine_quickened", "divine_slowed", "nature_quickened", "nature_slowed"]:
		_check(SKILL_CATALOG_SCRIPT.get_skill(removed_id).is_empty(), "Removed spell skill %s should not remain in the catalogue" % removed_id)
	for summon_id in ["learn_summon_animal", "learn_boar_summon", "learn_tiger_summon", "learn_eagle_summon", "learn_unicorn_summon"]:
		_check(not SKILL_CATALOG_SCRIPT.get_skill(summon_id).is_empty(), "Summon variation skill %s should remain available" % summon_id)


	if _failures > 0:
		push_error("%d skill progression test assertion(s) failed." % _failures)
		quit(1)
		return
	print("Skill progression tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: " + message)
