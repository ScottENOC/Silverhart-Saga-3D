extends SceneTree

const COMBAT_ENCOUNTER_CONTROLLER = preload("res://scripts/presentation/combat_encounter_controller.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_encounter_roster_lifecycle()
	_test_weapon_presentation_lifecycle_signal()
	_test_player_control_comes_from_campaign_party()
	_test_explicit_attack_targets_and_range()
	_test_wait_spends_one_tp_and_ends_turn()
	if _failures > 0:
		push_error("%d shared encounter controller assertion(s) failed." % _failures)
		quit(1)
		return
	print("Shared encounter controller tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)




func _test_player_control_comes_from_campaign_party() -> void:
	var simulation := WorldSimulation.new()
	simulation.player_character_id = "player"
	simulation.register_character(CharacterState.new("player", "Player", Vector2i.ZERO))
	simulation.register_character(CharacterState.new("wren", "Wren", Vector2i(1, 0)))
	simulation.register_character(CharacterState.new("ally", "Ally", Vector2i(2, 0)))
	simulation.party_member_ids.append("wren")
	var controller := COMBAT_ENCOUNTER_CONTROLLER.new() as CombatEncounterController
	controller.configure(simulation, null)
	controller.begin_encounter(["enemy"], ["player", "wren", "ally"], ["player", "ally"])
	_check(controller.player_controlled_ids == ["player", "wren"], "Only the protagonist and actual party members should be player-controlled, regardless of a caller's suggested roster.")
	controller.end_encounter()
	simulation.free()


func _test_explicit_attack_targets_and_range() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	player.time_points = 100.0
	player.base_damage = 8
	player.to_hit_melee = 10.0
	var near_enemy := CharacterState.new("near_enemy", "Near Enemy", Vector2i(1, 0))
	near_enemy.side = "enemy"
	near_enemy.health = 100
	near_enemy.max_health = 100
	var far_enemy := CharacterState.new("far_enemy", "Far Enemy", Vector2i(3, 0))
	far_enemy.side = "enemy"
	simulation.register_character(player)
	simulation.register_character(near_enemy)
	simulation.register_character(far_enemy)
	simulation.start_combat()
	simulation.turn_scheduler.current_character_id = "player"
	var resolved: Array[Dictionary] = []
	simulation.combat_action_resolved.connect(func(result: Dictionary): resolved.append(result))
	var controller := COMBAT_ENCOUNTER_CONTROLLER.new() as CombatEncounterController
	controller.configure(simulation, null)
	controller.begin_encounter(["near_enemy", "far_enemy"], ["player"], ["player"])
	_check(controller.valid_attack_target_ids("player") == ["near_enemy"], "Only the adjacent enemy should be offered as an attack target.")
	controller.request_player_attack(true, "player", "near_enemy")
	_check(not resolved.is_empty(), "Click-target attack should submit the selected enemy to the shared resolver.")
	if not resolved.is_empty():
		_check(String(resolved[0].get("target_id", "")) == "near_enemy", "The selected enemy, not the nearest implicit target, should receive the attack.")
	controller.end_encounter()
	simulation.end_combat()
	simulation.free()


func _test_wait_spends_one_tp_and_ends_turn() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	player.time_points = 100.0
	var wren := CharacterState.new("wren", "Wren", Vector2i(1, 0))
	wren.side = "player"
	wren.time_points = 100.0
	simulation.register_character(player)
	simulation.register_character(wren)
	simulation.start_combat()
	var current := simulation.turn_scheduler.select_next_ready(simulation.characters)
	_check(current != null, "A ready party member should receive the first combat turn.")
	var controller := COMBAT_ENCOUNTER_CONTROLLER.new() as CombatEncounterController
	controller.configure(simulation, null)
	controller.begin_encounter([], ["player", "wren"], ["player", "wren"])
	var spent_before := current.total_time_points_spent
	var tp_before := current.time_points
	controller.request_wait(true, current.id)
	_check(not simulation.turn_scheduler.has_active_turn(), "Wait should immediately end the active character's turn.")
	_check(is_equal_approx(current.total_time_points_spent - spent_before, 1.0), "Wait should cost exactly 1 TP.")
	_check(is_equal_approx(tp_before - current.time_points, tp_before - minf(tp_before - 1.0, float(ActionEconomy.turn_end_threshold()))), "Wait should apply the normal forced turn-end TP threshold after its 1 TP cost.")
	controller.end_encounter()
	simulation.end_combat()
	simulation.free()

func _test_encounter_roster_lifecycle() -> void:
	var controller := COMBAT_ENCOUNTER_CONTROLLER.new() as CombatEncounterController
	var first_enemies: Array[String] = ["wolf_a"]
	var first_party: Array[String] = ["player", "companion"]
	var controlled: Array[String] = ["player", "companion"]
	controller.begin_encounter(first_enemies, first_party, controlled)
	_check(controller.active, "Controller should become active for a configured encounter.")
	_check(controller.enemy_ids == first_enemies, "Controller should retain the encounter enemy roster.")
	_check(controller.party_ids == first_party, "Controller should retain the encounter party roster.")
	_check(controller.player_controlled_ids == controlled, "Controller should retain the player-control roster.")
	controller.end_encounter()
	_check(not controller.active, "Controller should deactivate when an encounter ends.")
	_check(controller.enemy_ids.is_empty() and controller.party_ids.is_empty(), "Ending an encounter should clear both participant rosters.")
	_check(controller.player_controlled_ids.is_empty(), "Ending an encounter should clear player-control policy.")
	var second_enemies: Array[String] = ["bandit"]
	var second_party: Array[String] = ["player"]
	var second_controlled: Array[String] = ["player"]
	controller.begin_encounter(second_enemies, second_party, second_controlled)
	_check(controller.enemy_ids == second_enemies and controller.party_ids == second_party, "A new encounter should not inherit the previous encounter roster.")
	controller.end_encounter()


func _test_weapon_presentation_lifecycle_signal() -> void:
	var controller := COMBAT_ENCOUNTER_CONTROLLER.new() as CombatEncounterController
	var transitions: Array[bool] = []
	controller.weapon_presentation_changed.connect(func(ready_for_combat: bool) -> void:
		transitions.append(ready_for_combat)
	)
	controller.begin_encounter([], [], [])
	controller.end_encounter()
	_check(transitions == [true, false], "Weapon presentation should draw at encounter start and stow at encounter end.")
