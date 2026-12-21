extends SceneTree

const SKILL_PROGRESSION = preload("res://scripts/simulation/skill_progression.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_firebolt_uses_shared_action_and_pays_costs()
	_test_heal_uses_shared_action_and_wakes_target()
	_test_rejected_cast_does_not_spend_resources()
	_test_burst_firebolt_uses_area_effect()
	_test_armour_penalty_and_blood_magic()
	_test_learned_modifiers_are_validated_at_cast_time()
	_test_combat_ai_casts_firebolt()
	_test_combat_ai_heals_ally()
	_test_mana_skills_regenerate_and_persist()
	if _failures > 0:
		push_error("%d spell casting assertion(s) failed." % _failures)
		quit(1)
		return
	print("Spell casting and AI tests passed.")
	quit(0)


func _test_mana_skills_regenerate_and_persist() -> void:
	var caster := _new_character("mana_progression", "player", Vector2i.ZERO)
	caster.current_mana = 0
	caster.max_mana = 0
	caster.attributes["arcane"] = 2
	var capacity_purchase := SKILL_PROGRESSION.purchase(caster, "arcane_mana")
	_check(bool(capacity_purchase.get("ok", false)), "Arcane Mana should be purchasable with an Arcane point")
	_check(caster.max_mana == 10 and caster.current_mana == 10, "Arcane Mana should add ten maximum and current mana per rank")
	var regen_purchase := SKILL_PROGRESSION.purchase(caster, "arcane_regen")
	_check(bool(regen_purchase.get("ok", false)), "Arcane Regeneration should be purchasable with an Arcane point")
	caster.current_mana = 0
	_check(caster.regenerate_mana(5.0) == 0, "Half a mana point should be retained as a fractional regeneration remainder")
	_check(caster.regenerate_mana(5.0) == 1, "Arcane Regeneration should restore one mana per ten gained Time Points")
	_check(caster.current_mana == 1, "Mana regeneration should update current mana")
	var restored := CharacterState.from_dict(caster.to_dict())
	_check(restored.max_mana == 10 and restored.current_mana == 1, "Mana capacity and current mana should survive character save/load")
	_check(restored.regenerate_mana(10.0) == 1, "Fractional mana regeneration should survive save/load")
	_check(restored.current_mana == 2, "Restored character should continue regenerating mana without reapplying capacity")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: " + message)


func _new_character(id: String, side: String, hex: Vector2i) -> CharacterState:
	var state := CharacterState.new(id, id, hex)
	state.side = side
	state.time_points = 100.0
	state.current_mana = 20
	state.max_mana = 20
	return state


func _test_firebolt_uses_shared_action_and_pays_costs() -> void:
	var simulation := WorldSimulation.new()
	var caster := _new_character("caster", "player", Vector2i.ZERO)
	var target := _new_character("target", "enemy", Vector2i(3, 0))
	caster.unlocked_base_spells.append("firebolt")
	caster.skills["firebolt_hit"] = 10
	target.health = 30
	var prepared_firebolt := PreparedSpell.create("firebolt")
	caster.prepared_spells.append(prepared_firebolt.to_dict())
	simulation.register_character(caster)
	simulation.register_character(target)

	var request := SimulationActionRequest.cast_spell(caster.id, target.id, prepared_firebolt)
	var result := simulation.submit_action(request, 1234)
	_check(bool(result.get("ok", false)), "Firebolt should resolve through submit_action")
	_check(bool(result.get("hit", false)), "Firebolt with maximum hit skill should hit")
	_check(target.health == 25, "Firebolt should apply its base magnitude as damage")
	_check(caster.current_mana == 15, "Firebolt should spend its five mana cost")
	_check(is_equal_approx(caster.time_points, 90.0), "Firebolt should spend ten Time Points")
	_check(String(result.get("action_type", "")) == "cast_spell", "Spell result should use the shared action result shape")


func _test_heal_uses_shared_action_and_wakes_target() -> void:
	var simulation := WorldSimulation.new()
	var caster := _new_character("healer", "player", Vector2i.ZERO)
	var target := _new_character("wounded_ally", "player", Vector2i(1, 0))
	caster.unlocked_base_spells.append("heal")
	target.health = 0
	target.unconscious = true
	var prepared_heal := PreparedSpell.create("heal")
	caster.prepared_spells.append(prepared_heal.to_dict())
	simulation.register_character(caster)
	simulation.register_character(target)

	var request := SimulationActionRequest.cast_spell(caster.id, target.id, prepared_heal)
	var result := simulation.submit_action(request)
	_check(bool(result.get("ok", false)), "Heal should resolve through submit_action")
	_check(target.health == 5, "Heal should restore its base magnitude")
	_check(not target.unconscious, "Heal above zero HP should wake an unconscious ally")
	_check(caster.current_mana == 14, "Heal should spend its six mana cost")
	_check(is_equal_approx(caster.time_points, 90.0), "Heal should spend ten Time Points")


func _test_rejected_cast_does_not_spend_resources() -> void:
	var simulation := WorldSimulation.new()
	var caster := _new_character("ranged_caster", "player", Vector2i.ZERO)
	var distant_target := _new_character("distant_target", "enemy", Vector2i(9, 0))
	caster.unlocked_base_spells.append("firebolt")
	caster.skills["firebolt_hit"] = 10
	var prepared_firebolt := PreparedSpell.create("firebolt")
	caster.prepared_spells.append(prepared_firebolt.to_dict())
	simulation.register_character(caster)
	simulation.register_character(distant_target)

	var result := simulation.submit_action(
		SimulationActionRequest.cast_spell(caster.id, distant_target.id, prepared_firebolt)
	)
	_check(not bool(result.get("ok", false)), "Firebolt beyond range should be rejected")
	_check(String(result.get("reason", "")) == "target_out_of_range", "Out-of-range rejection should be explicit")
	_check(caster.current_mana == 20, "Rejected cast must not spend mana")
	_check(is_equal_approx(caster.time_points, 100.0), "Rejected cast must not spend Time Points")


func _test_burst_firebolt_uses_area_effect() -> void:
	var simulation := WorldSimulation.new()
	var caster := _new_character("burst_caster", "player", Vector2i.ZERO)
	var target := _new_character("burst_target", "enemy", Vector2i(2, 0))
	var nearby := _new_character("burst_nearby", "enemy", Vector2i(3, 0))
	target.health = 30
	nearby.health = 30
	caster.unlocked_base_spells.append("firebolt")
	caster.skills["arcane_burst"] = 1
	simulation.map_data.add_cell(Vector2i(2, 0))
	for hex in HexGrid.neighbors(Vector2i(2, 0)):
		simulation.map_data.add_cell(hex)
	simulation.register_character(caster)
	simulation.register_character(target)
	simulation.register_character(nearby)

	var burst_spell := PreparedSpell.create("firebolt", {"burst": true})
	caster.prepared_spells.append(burst_spell.to_dict())
	var result := simulation.submit_action(
		SimulationActionRequest.cast_spell_at_hex(caster.id, Vector2i(2, 0), burst_spell)
	)
	_check(bool(result.get("ok", false)), "Burst Firebolt should resolve as an area effect")
	_check(target.health == 25 and nearby.health == 25, "Burst Firebolt should damage opponents in the radius")
	_check(caster.current_mana == 7, "Burst Firebolt should pay its increased mana cost")
	_check(is_equal_approx(caster.time_points, 90.0), "Burst Firebolt should pay its standard TP cost")


func _test_armour_penalty_and_blood_magic() -> void:
	var simulation := WorldSimulation.new()
	var caster := _new_character("blood_caster", "player", Vector2i.ZERO)
	var target := _new_character("blood_target", "enemy", Vector2i(2, 0))
	caster.unlocked_base_spells.append("firebolt")
	caster.skills["firebolt_hit"] = 10
	caster.skills["blood_magic"] = 1
	caster.blood_magic_active = true
	caster.current_mana = 2
	caster.health = 20
	caster.equipment["armour"] = "light_armor"
	var prepared_firebolt := PreparedSpell.create("firebolt")
	caster.prepared_spells.append(prepared_firebolt.to_dict())
	simulation.register_character(caster)
	simulation.register_character(target)

	var result := simulation.submit_action(
		SimulationActionRequest.cast_spell(caster.id, target.id, prepared_firebolt),
		77
	)
	_check(bool(result.get("ok", false)), "Blood Magic should cover a valid mana shortfall")
	_check(int(result.get("armour_mana_penalty", -1)) == 1, "Light armour should add one mana to an arcane spell")
	_check(int(result.get("mana_cost", -1)) == 6, "Total cost should include the armour penalty")
	_check(caster.current_mana == 0, "Available mana should be spent first")
	_check(caster.health == 12, "Each of four missing mana should cost two HP")


func _test_combat_ai_casts_firebolt() -> void:
	var simulation := WorldSimulation.new()
	var caster := _new_character("ai_mage", "enemy", Vector2i.ZERO)
	var target := _new_character("player_target", "player", Vector2i(3, 0))
	caster.unlocked_base_spells.append("firebolt")
	caster.skills["firebolt_hit"] = 10
	target.health = 30
	simulation.register_character(caster)
	simulation.register_character(target)
	simulation.start_combat()
	simulation.turn_scheduler.current_character_id = caster.id

	var enemy_ids: Array[String] = ["ai_mage"]
	var party_ids: Array[String] = ["player_target"]
	CombatAI.take_turn(simulation, caster, enemy_ids, party_ids)
	_check(target.health == 25, "Combat AI should use Firebolt against a target outside melee range")
	_check(caster.current_mana == 15, "AI Firebolt must use the same mana payment")
	_check(is_equal_approx(caster.time_points, 80.0), "AI should end its turn after paying Firebolt costs")


func _test_combat_ai_heals_ally() -> void:
	var simulation := WorldSimulation.new()
	var caster := _new_character("ai_healer", "enemy", Vector2i.ZERO)
	var ally := _new_character("ai_ally", "enemy", Vector2i(1, 0))
	var target := _new_character("player_target_2", "player", Vector2i(3, 0))
	caster.unlocked_base_spells.append("heal")
	ally.max_health = 50
	ally.health = 20
	simulation.register_character(caster)
	simulation.register_character(ally)
	simulation.register_character(target)
	simulation.start_combat()
	simulation.turn_scheduler.current_character_id = caster.id

	var enemy_ids: Array[String] = ["ai_healer", "ai_ally"]
	var party_ids: Array[String] = ["player_target_2"]
	CombatAI.take_turn(simulation, caster, enemy_ids, party_ids)
	_check(ally.health == 25, "Combat AI should heal a nearby injured ally")
	_check(caster.current_mana == 14, "AI Heal must use the same mana payment")
	_check(is_equal_approx(caster.time_points, 80.0), "AI should end its turn after paying Heal costs")



func _test_learned_modifiers_are_validated_at_cast_time() -> void:
	var simulation := WorldSimulation.new()
	var caster := _new_character("spell_builder", "player", Vector2i.ZERO)
	var target := _new_character("spell_target", "enemy", Vector2i(2, 0))
	caster.unlocked_base_spells.append("firebolt")
	var unlearned_variant := PreparedSpell.create("firebolt", {"magnitude_bonus": 1})
	caster.prepared_spells.append(unlearned_variant.to_dict())
	simulation.register_character(caster)
	simulation.register_character(target)

	var rejected := simulation.submit_action(
		SimulationActionRequest.cast_spell(caster.id, target.id, unlearned_variant)
	)
	_check(not bool(rejected.get("ok", false)), "cast resolver rejects a prepared variant with an unlearned modifier")
	_check(String(rejected.get("reason", "")) == "spell_modifier_not_learned", "unlearned modifier rejection is explicit")
	_check(caster.current_mana == 20, "unlearned modifier rejection does not spend mana")
	_check(is_equal_approx(caster.time_points, 100.0), "unlearned modifier rejection does not spend Time Points")

	caster.skills["arcane_magnitude"] = 1
	var learned_validation := SpellRules.validate_prepared_spell(caster, unlearned_variant)
	_check(bool(learned_validation.get("ok", false)), "learned magnitude modifier validates")

	var unsupported_targets := PreparedSpell.create("firebolt", {"target_bonus": 1})
	caster.skills["arcane_targets"] = 1
	var target_validation := SpellRules.validate_prepared_spell(caster, unsupported_targets)
	_check(not bool(target_validation.get("ok", false)), "extra-target variant remains blocked until effect resolution exists")
	_check(String(target_validation.get("reason", "")) == "spell_variant_effect_not_implemented", "unsupported target variant reports implementation gap")

	var burst_variant := PreparedSpell.create("firebolt", {"burst": true})
	var burst_validation := SpellRules.validate_prepared_spell(caster, burst_variant)
	_check(not bool(burst_validation.get("ok", false)), "Burst requires the school's learned Burst skill")
	caster.skills["arcane_burst"] = 1
	burst_validation = SpellRules.validate_prepared_spell(caster, burst_variant)
	_check(bool(burst_validation.get("ok", false)), "learned Firebolt Burst is supported")

	var quickened_variant := PreparedSpell.create("firebolt", {"speed": "quickened"})
	var quickened_validation := SpellRules.validate_prepared_spell(caster, quickened_variant)
	_check(not bool(quickened_validation.get("ok", false)), "Quickened casting requires its learned school skill")
	caster.skills["arcane_quickened"] = 1
	quickened_validation = SpellRules.validate_prepared_spell(caster, quickened_variant)
	_check(bool(quickened_validation.get("ok", false)), "Quickened casting is available after learning its school skill")

	caster.unlocked_base_spells.append("summon_animal")
	var boar_variant := PreparedSpell.create("summon_animal", {"summon_id": "boar"})
	var boar_validation := SpellRules.validate_prepared_spell(caster, boar_variant)
	_check(not bool(boar_validation.get("ok", false)), "Boar summoning requires the Boar Summoning skill")
	caster.skills["learn_boar_summon"] = 1
	boar_validation = SpellRules.validate_prepared_spell(caster, boar_variant)
	_check(bool(boar_validation.get("ok", false)), "Boar summoning is available after learning its skill")

	caster.skills["arcane_spell_slots"] = 1
	caster.skills["divine_spell_slots"] = 1
	_check(SpellRules.prepared_spell_capacity(caster) == 12, "each spell-slot mastery rank adds two prepared slots")
