extends SceneTree

const ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")
const DIRE_WOLF_ENCOUNTER = preload("res://scripts/simulation/farmstead_dire_wolf_encounter.gd")
const FARMSTEAD_BEAR_ENCOUNTER = preload("res://scripts/simulation/farmstead_bear_encounter.gd")
const HOLLOWMERE_ENCOUNTER = preload("res://scripts/simulation/hollowmere_encounter.gd")
const ABANDONED_HOUSE_QUEST = preload("res://scripts/simulation/abandoned_house_clearing_quest.gd")
const FARM_WOLVES_QUEST = preload("res://scripts/simulation/farm_wolves_quest.gd")
const HOLLOWMERE_CAMPAIGN_CONTENT = preload("res://scripts/simulation/hollowmere_campaign_content.gd")
const COMPANION_CAMPAIGN_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")
const TAVERN_BRAWL = preload("res://scripts/simulation/tavern_brawl_quest_content.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_begin_and_restore_all_participants()
	_test_encounter_leases_preserve_independent_owners()
	_test_independent_owner_can_release_before_combat()
	_test_unrelated_lease_survives_encounter_finish()
	_test_stale_encounter_release_after_participant_replacement()
	_test_legacy_previous_states_adapter_releases_leases()
	_test_repeated_finish_does_not_end_a_later_encounter()
	_test_shared_outcome_evaluator_and_initiative_policy()
	_test_tavern_brawl_uses_shared_outcome_policy()
	_test_reject_invalid_rosters_without_mutation()
	_test_dire_wolf_domain_uses_shared_lifecycle()
	_test_farmstead_bear_spawn_relocates_when_preferred_hex_is_occupied()
	_test_dire_wolf_resolution_is_domain_owned()
	_test_ironbond_domain_uses_shared_lifecycle()
	_test_abandoned_house_uses_shared_lifecycle()
	_test_farm_wolf_resolution_is_domain_owned()
	_test_farm_wolf_retreat_is_domain_owned()
	_test_ironbond_resolution_is_domain_owned()
	_test_abandoned_house_resolution_is_domain_owned()
	if _failures > 0:
		push_error("%d combat encounter service assertion(s) failed." % _failures)
		quit(1)
		return
	print("Combat encounter service tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_encounter_leases_preserve_independent_owners() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player", Vector2i.ZERO))
	simulation.register_character(CharacterState.new("enemy", "Enemy", Vector2i(1000, 0)))
	var quest_claim := simulation.acquire_character_simulation_lease("enemy", "quest", "quest:enemy")
	_check(bool(quest_claim.get("ok", false)), "A pre-existing quest owner should be able to lease an encounter participant.")

	var started: Dictionary = ENCOUNTER_SERVICE.begin(simulation, ["player"], ["enemy"])
	_check(bool(started.get("ok", false)), "Combat should acquire its own lease for each participant.")
	var session: Dictionary = started.get("session", {})
	_check(session.get("simulation_lease_ids", []).size() == 2, "The encounter session should retain only its two acquired lease handles.")
	_check(simulation.has_character_simulation_lease("enemy"), "The enemy should remain leased while combat is active.")

	ENCOUNTER_SERVICE.finish(simulation, session)
	_check(simulation.has_character_simulation_lease("enemy"), "Finishing combat must preserve a pre-existing independent quest lease.")
	simulation.release_character_simulation_lease("quest:enemy")
	_check(not simulation.has_character_simulation_lease("enemy"), "Releasing the quest's own handle should clear the final lease.")
	simulation.free()


func _test_independent_owner_can_release_before_combat() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player", Vector2i.ZERO))
	simulation.register_character(CharacterState.new("enemy", "Enemy", Vector2i(1000, 0)))
	simulation.acquire_character_simulation_lease("enemy", "quest", "quest:enemy-before-combat")
	var started: Dictionary = ENCOUNTER_SERVICE.begin(simulation, ["player"], ["enemy"])
	_check(bool(started.get("ok", false)), "Combat should begin while another owner holds a participant lease.")

	simulation.release_character_simulation_lease("quest:enemy-before-combat")
	_check(simulation.has_character_simulation_lease("enemy"), "Releasing the quest lease first must leave the combat lease active.")
	ENCOUNTER_SERVICE.finish(simulation, started.get("session", {}))
	_check(not simulation.has_character_simulation_lease("enemy"), "Combat finish should release its own final lease after the other owner released first.")
	simulation.free()


func _test_unrelated_lease_survives_encounter_finish() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player", Vector2i.ZERO))
	simulation.register_character(CharacterState.new("enemy", "Enemy", Vector2i(1000, 0)))
	simulation.register_character(CharacterState.new("bystander", "Bystander", Vector2i(2000, 0)))
	var started: Dictionary = ENCOUNTER_SERVICE.begin(simulation, ["player"], ["enemy"])
	_check(bool(started.get("ok", false)), "Combat should begin before an unrelated owner acquires a lease.")
	simulation.acquire_character_simulation_lease("bystander", "quest", "quest:bystander-during-combat")
	ENCOUNTER_SERVICE.finish(simulation, started.get("session", {}))
	_check(simulation.has_character_simulation_lease("bystander"), "An unrelated lease acquired during combat must survive encounter finish.")
	_check(not simulation.has_character_simulation_lease("enemy"), "Combat finish should release its own enemy lease.")
	simulation.free()


func _test_stale_encounter_release_after_participant_replacement() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player", Vector2i.ZERO))
	simulation.register_character(CharacterState.new("enemy", "Enemy", Vector2i(1000, 0)))
	var started: Dictionary = ENCOUNTER_SERVICE.begin(simulation, ["player"], ["enemy"])
	_check(bool(started.get("ok", false)), "Combat should begin before participant removal.")
	var previous_states: Dictionary = started.get("session", {}).get("previous_states", {})
	var original_enemy_ref: Variant = previous_states.get("enemy", {}).get("character_ref")
	_check(original_enemy_ref != null, "The encounter snapshot should retain the original CharacterState reference.")

	_check(simulation.unregister_character("enemy"), "The encounter participant should be removable during the session.")
	var replacement := CharacterState.new("enemy", "Replacement Enemy", Vector2i(1001, 0))
	replacement.side = "neutral"
	replacement.combat_dormant = true
	simulation.register_character(replacement)
	_check(replacement != original_enemy_ref, "The replacement must be a different CharacterState object from the retained encounter snapshot.")
	ENCOUNTER_SERVICE.finish(simulation, started.get("session", {}))
	_check(not simulation.has_character_simulation_lease("enemy"), "A stale encounter handle must not pin a re-registered participant.")
	_check(replacement.side == "neutral" and replacement.combat_dormant, "Finishing an old encounter must not restore stale state onto a replacement character.")
	simulation.free()


func _test_legacy_previous_states_adapter_releases_leases() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player", Vector2i.ZERO))
	simulation.register_character(CharacterState.new("enemy", "Enemy", Vector2i(1000, 0)))
	var started: Dictionary = ENCOUNTER_SERVICE.begin(simulation, ["player"], ["enemy"])
	var previous_states: Dictionary = started.get("session", {}).get("previous_states", {})
	_check(simulation.has_character_simulation_lease("enemy"), "The encounter should hold its lease before the legacy adapter finishes it.")

	var legacy_result := ENCOUNTER_SERVICE.finish(simulation, {"previous_states": previous_states})
	_check(bool(legacy_result.get("ok", false)), "An adapter passing only previous_states should finish successfully.")
	_check(not simulation.has_character_simulation_lease("enemy"), "The legacy previous_states payload must carry the encounter's own release handles.")
	simulation.free()


func _test_repeated_finish_does_not_end_a_later_encounter() -> void:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player", Vector2i.ZERO))
	simulation.register_character(CharacterState.new("enemy_one", "Enemy One", Vector2i(1000, 0)))
	simulation.register_character(CharacterState.new("enemy_two", "Enemy Two", Vector2i(2000, 0)))
	var first: Dictionary = ENCOUNTER_SERVICE.begin(simulation, ["player"], ["enemy_one"])
	_check(bool(first.get("ok", false)), "The first encounter should start.")
	ENCOUNTER_SERVICE.finish(simulation, first.get("session", {}))
	var second: Dictionary = ENCOUNTER_SERVICE.begin(simulation, ["player"], ["enemy_two"])
	_check(bool(second.get("ok", false)), "A second encounter should start after the first is finished.")

	var repeated := ENCOUNTER_SERVICE.finish(simulation, first.get("session", {}))
	_check(bool(repeated.get("ok", false)) and bool(repeated.get("already_finished", false)), "Repeated finish on an old session should be an idempotent no-op.")
	_check(simulation.is_in_combat, "Repeated finish from an old session must not end a later encounter.")
	_check(simulation.has_character_simulation_lease("enemy_two"), "Repeated finish from an old session must not release the later encounter's lease.")
	ENCOUNTER_SERVICE.finish(simulation, second.get("session", {}))
	simulation.free()


func _test_begin_and_restore_all_participants() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	player.combat_dormant = false
	player.time_points = 151.0
	var companion := CharacterState.new("companion", "Companion", Vector2i(1, 0))
	companion.time_points = 73.0
	companion.side = "neutral"
	companion.combat_dormant = true
	var wolf := CharacterState.new("wolf", "Wolf", Vector2i(1000, 0))
	wolf.side = "enemy"
	wolf.time_points = 64.0
	wolf.combat_dormant = true
	var bystander := CharacterState.new("bystander", "Bystander", Vector2i(3, 0))
	bystander.side = "neutral"
	bystander.combat_dormant = false
	simulation.register_character(player)
	simulation.register_character(companion)
	simulation.register_character(wolf)
	simulation.register_character(bystander)

	var result: Dictionary = ENCOUNTER_SERVICE.begin(simulation, ["player", "companion"], ["wolf"])
	_check(bool(result.get("ok", false)), "A valid encounter roster should start.")
	_check(simulation.is_in_combat, "Beginning an encounter should start simulation combat.")
	_check(player.side == "player" and not player.combat_dormant, "Party members should be active on the player side.")
	_check(companion.side == "player" and not companion.combat_dormant, "Neutral companions should join the player side.")
	_check(wolf.side == "enemy" and not wolf.combat_dormant, "Enemies should be active on the enemy side.")
	_check(player.time_points == 151.0 and companion.time_points == 73.0 and wolf.time_points == 64.0, "Encounter activation must preserve each participant’s existing initiative TP.")
	_check(bystander.combat_dormant, "Non-participants should be dormant during the encounter.")
	_check(simulation._active_simulation_ids.has(wolf.id), "A remote encounter enemy should be pinned into the active simulation set.")

	var finish_result: Dictionary = ENCOUNTER_SERVICE.finish(simulation, result.get("session", {}))
	_check(bool(finish_result.get("ok", false)), "A valid encounter session should finish.")
	_check(not simulation.is_in_combat, "Finishing an encounter should end simulation combat.")
	_check(player.side == "player" and not player.combat_dormant, "The player's original state should be restored.")
	_check(companion.side == "neutral" and companion.combat_dormant, "A companion's original state should be restored.")
	_check(wolf.side == "enemy" and wolf.combat_dormant, "An enemy's original state should be restored.")
	_check(bystander.side == "neutral" and not bystander.combat_dormant, "Unrelated characters should not remain dormant after combat.")
	_check(not simulation._active_simulation_ids.has(wolf.id), "Finishing the encounter should release its temporary activity pin.")
	simulation.free()


func _test_shared_outcome_evaluator_and_initiative_policy() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	var enemy := CharacterState.new("enemy", "Enemy", Vector2i(1, 0))
	player.time_points = 42.0
	enemy.time_points = 37.0
	simulation.register_character(player)
	simulation.register_character(enemy)
	var started: Dictionary = ENCOUNTER_SERVICE.begin(
		simulation, ["player"], ["enemy"], {"participant_time_points": 100.0}
	)
	_check(bool(started.get("ok", false)), "The shared service should accept a participant TP policy.")
	_check(player.time_points == 100.0 and enemy.time_points == 100.0, "The shared service should apply participant TP after combat initialisation.")
	var ongoing := ENCOUNTER_SERVICE.evaluate_outcome(simulation, started.get("session", {}))
	_check(bool(ongoing.get("ok", false)) and not bool(ongoing.get("resolved", true)), "The shared evaluator should report an ongoing encounter.")
	enemy.alive = false
	enemy.health = 0
	var victory := ENCOUNTER_SERVICE.evaluate_outcome(simulation, started.get("session", {}))
	_check(bool(victory.get("resolved", false)) and String(victory.get("outcome", "")) == "victory", "The shared evaluator should report victory when the enemy roster cannot act.")
	player.alive = false
	player.health = 0
	var simultaneous_defeat := ENCOUNTER_SERVICE.evaluate_outcome(simulation, started.get("session", {}))
	_check(bool(simultaneous_defeat.get("resolved", false)) and String(simultaneous_defeat.get("outcome", "")) == "defeat", "Simultaneous incapacitation must not be reported as a party victory.")
	ENCOUNTER_SERVICE.finish(simulation, started.get("session", {}))
	simulation.free()


func _test_tavern_brawl_uses_shared_outcome_policy() -> void:
	var simulation := WorldSimulation.new()
	var journal := simulation.campaign_journal
	journal.register_quest_definition(TAVERN_BRAWL.definition())
	journal.start_quest(TAVERN_BRAWL.QUEST_ID)
	var party_ids: Array[String] = [simulation.player_character_id, TAVERN_BRAWL.WREN_ID]
	party_ids.append_array(TAVERN_BRAWL.ALLY_IDS)
	var spawn_index := 0
	for character_id in party_ids:
		simulation.register_character(CharacterState.new(character_id, character_id, Vector2i(spawn_index, 0)))
		spawn_index += 1
	var enemy_ids: Array[String] = TAVERN_BRAWL.ENEMY_IDS.duplicate()
	for enemy_id in enemy_ids:
		simulation.register_character(CharacterState.new(enemy_id, enemy_id, Vector2i(spawn_index, 0)))
		spawn_index += 1
	var started: Dictionary = ENCOUNTER_SERVICE.begin(simulation, party_ids, enemy_ids)
	_check(bool(started.get("ok", false)), "The tavern brawl participants should enter through the shared encounter service.")
	for enemy_id in enemy_ids:
		var enemy := simulation.get_character(enemy_id)
		enemy.alive = false
		enemy.health = 0
	var living_brawler := simulation.get_character(enemy_ids[0])
	living_brawler.alive = true
	living_brawler.health = 5
	living_brawler.unconscious = true
	var ongoing := TAVERN_BRAWL.resolve_brawl(simulation, started.get("session", {}))
	_check(not bool(ongoing.get("resolved", false)), "An unconscious but living rowdy must not count as slain in the brawl.")
	living_brawler.unconscious = false
	living_brawler.alive = false
	living_brawler.health = 0
	var victory := TAVERN_BRAWL.resolve_brawl(simulation, started.get("session", {}))
	_check(bool(victory.get("resolved", false)) and String(victory.get("outcome", "")) == "victory", "The shared evaluator should resolve the brawl after every rowdy is slain.")
	_check(not simulation.is_in_combat, "The tavern brawl resolver should finish through the shared service.")
	_check(simulation.get_character(TAVERN_BRAWL.ALLY_IDS[0]).side == "neutral", "The tavern brawl should restore its local allies to neutral after shared session restoration.")
	simulation.free()


func _test_reject_invalid_rosters_without_mutation() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	simulation.register_character(player)
	var missing_enemy: Dictionary = ENCOUNTER_SERVICE.begin(simulation, ["player"], ["missing"])
	_check(not bool(missing_enemy.get("ok", false)), "An encounter with a missing enemy should be rejected.")
	_check(not simulation.is_in_combat, "A rejected roster must not start combat.")
	_check(not player.combat_dormant, "A rejected roster must not mutate participant state.")
	var duplicate: Dictionary = ENCOUNTER_SERVICE.begin(simulation, ["player"], ["player"])
	_check(not bool(duplicate.get("ok", false)), "A participant cannot be on both sides.")
	_check(not simulation.is_in_combat, "A duplicate roster must not start combat.")
	simulation.free()

func _test_dire_wolf_domain_uses_shared_lifecycle() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	var bystander := CharacterState.new("bystander", "Bystander", Vector2i(1, 0))
	bystander.combat_dormant = false
	simulation.register_character(player)
	simulation.register_character(bystander)
	_add_farm_wolf_spawn_cells(simulation, Vector2i(1, 0))
	var created: Dictionary = DIRE_WOLF_ENCOUNTER.create_dire_wolf(simulation, Vector2i(1, 0))
	_check(bool(created.get("ok", false)), "The dire wolf encounter should create its authored enemy.")
	_check(created.get("spawn_hex", Vector2i(1, 0)) != Vector2i(1, 0), "The dire wolf should relocate when its preferred hex is occupied by the bystander.")
	var started: Dictionary = DIRE_WOLF_ENCOUNTER.start(simulation, ["player"])
	_check(bool(started.get("ok", false)), "The dire wolf encounter should start through the shared lifecycle.")
	_check(simulation.is_in_combat, "The dire wolf encounter should activate WorldSimulation combat.")
	_check(bystander.combat_dormant, "The shared lifecycle should suspend unrelated characters during the hunt.")
	var previous_states: Dictionary = started.get("previous_states", {})
	DIRE_WOLF_ENCOUNTER.finish(simulation, ["player"], previous_states)
	_check(not simulation.is_in_combat, "Finishing the dire wolf encounter should end combat.")
	_check(not simulation.has_character_simulation_lease(DIRE_WOLF_ENCOUNTER.DIRE_WOLF_ID), "The dire-wolf legacy adapter should release the encounter's lease from previous_states.")
	_check(not bystander.combat_dormant, "The dire wolf encounter should restore unrelated characters afterwards.")
	simulation.free()

func _test_ironbond_domain_uses_shared_lifecycle() -> void:
	var simulation := WorldSimulation.new()
	var all_ids: Array[String] = HOLLOWMERE_ENCOUNTER.COMBAT_ALLY_IDS.duplicate()
	all_ids.append_array(HOLLOWMERE_ENCOUNTER.ENEMY_IDS)
	all_ids.append("companion_aldric")
	all_ids.append("bystander")
	var index := 0
	for character_id in all_ids:
		var state := CharacterState.new(character_id, character_id, Vector2i(index, 0))
		if character_id in ["player", "companion_wren_talbot", "companion_aldric"]:
			state.side = "player"
		if character_id == "bystander":
			state.combat_dormant = false
		simulation.register_character(state)
		index += 1

	var player_before := simulation.get_character("player")
	var wren_before := simulation.get_character("companion_wren_talbot")
	player_before.time_points = 150.0
	wren_before.time_points = 150.0
	for enemy_id in HOLLOWMERE_ENCOUNTER.ENEMY_IDS:
		simulation.get_character(enemy_id).time_points = 150.0
	simulation.party_member_ids.append("companion_wren_talbot")
	simulation.party_member_ids.append("companion_aldric")
	var started: Dictionary = HOLLOWMERE_ENCOUNTER.start(simulation, ["companion_aldric"])
	var player := simulation.get_character("player")
	_check(bool(started.get("ok", false)), "The Ironbond encounter should start through the shared lifecycle.")
	_check(player.time_points == 100.0, "The protagonist should enter the first combat at exactly 100 TP.")
	_check(simulation.get_character("companion_wren_talbot").time_points == 100.0, "Wren should enter the first combat at exactly 100 TP.")
	for enemy_id in HOLLOWMERE_ENCOUNTER.ENEMY_IDS:
		_check(simulation.get_character(enemy_id).time_points == 100.0, "Every Ironbond soldier should enter at exactly 100 TP.")
	_check(simulation.is_in_combat, "The Ironbond encounter should activate WorldSimulation combat.")
	var party_ids: Array = started.get("party_ids", [])
	var controlled_ids: Array = started.get("controlled_ids", [])
	_check(party_ids.has("companion_aldric"), "Additional campaign party members should join the Ironbond encounter.")
	_check(controlled_ids.has("companion_aldric"), "Additional party members should retain player control.")
	_check(not controlled_ids.has("garrick_holt"), "Encounter allies should remain AI-controlled.")
	var bystander := simulation.get_character("bystander")
	_check(bystander.combat_dormant, "The shared lifecycle should suspend unrelated characters during Ironbond combat.")
	for enemy_id in HOLLOWMERE_ENCOUNTER.ENEMY_IDS:
		var enemy := simulation.get_character(enemy_id)
		_check(enemy.side == "enemy" and not enemy.combat_dormant, "Ironbond soldiers should be active enemies.")
	var previous_states: Dictionary = started.get("previous_states", {})
	HOLLOWMERE_ENCOUNTER.finish(simulation, previous_states)
	_check(not simulation.is_in_combat, "Finishing Ironbond should end combat.")
	_check(not simulation.has_character_simulation_lease(HOLLOWMERE_ENCOUNTER.ENEMY_IDS[0]), "The Ironbond legacy adapter should release encounter leases from previous_states.")
	_check(not bystander.combat_dormant, "Ironbond cleanup should restore unrelated characters.")
	_check(simulation.get_character("garrick_holt").side == "neutral" and simulation.get_character("garrick_holt").combat_dormant, "Ironbond cleanup should restore defenders to neutral and dormant.")
	_check(simulation.get_character("dray_coltayne").side == "enemy" and simulation.get_character("dray_coltayne").combat_dormant, "Ironbond cleanup should preserve the soldiers as dormant enemies.")
	_check(player.side == "player" and not player.combat_dormant, "Ironbond cleanup should leave the player active on the player side.")
	_check(simulation.get_character("companion_aldric").side == "player" and not simulation.get_character("companion_aldric").combat_dormant, "Ironbond cleanup should restore additional party members to active player-side status.")
	simulation.free()

func _test_abandoned_house_uses_shared_lifecycle() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	var bystander := CharacterState.new("bystander", "Bystander", Vector2i(1, 0))
	bystander.combat_dormant = false
	simulation.register_character(player)
	simulation.register_character(bystander)
	var started: Dictionary = ABANDONED_HOUSE_QUEST.start_encounter(simulation, ["player"])
	_check(bool(started.get("ok", false)), "The abandoned-house guardian encounter should start through the shared lifecycle.")
	_check(simulation.is_in_combat, "The abandoned-house encounter should activate WorldSimulation combat.")
	_check(ABANDONED_HOUSE_QUEST.guardian_count_remaining(simulation) == 3, "All three authored guardians should be registered.")
	_check(bystander.combat_dormant, "The shared lifecycle should suspend unrelated characters during the clearing.")
	var active_enemies: Array = started.get("enemy_ids", [])
	_check(active_enemies.size() == 3, "All living guardians should be included in the encounter roster.")
	for guardian_id in active_enemies:
		var guardian := simulation.get_character(String(guardian_id))
		_check(guardian.side == "enemy" and not guardian.combat_dormant, "Guardians should be active enemies.")
	var previous_states: Dictionary = started.get("previous_states", {})
	ABANDONED_HOUSE_QUEST.finish_encounter(simulation, previous_states)
	_check(not simulation.is_in_combat, "Finishing the abandoned-house encounter should end combat.")
	_check(not simulation.has_character_simulation_lease(ABANDONED_HOUSE_QUEST.GUARDIAN_IDS[0]), "The abandoned-house legacy adapter should release encounter leases from previous_states.")
	_check(not bystander.combat_dormant, "Abandoned-house cleanup should restore unrelated characters.")
	for guardian_id in ABANDONED_HOUSE_QUEST.GUARDIAN_IDS:
		var guardian := simulation.get_character(guardian_id)
		_check(guardian.side == "enemy" and guardian.combat_dormant, "Abandoned-house cleanup should leave guardians dormant enemies.")
	simulation.free()

func _test_farm_wolf_resolution_is_domain_owned() -> void:
	var simulation := WorldSimulation.new()
	var journal := simulation.campaign_journal
	journal.register_quest_definition(FARM_WOLVES_QUEST.definition())
	journal.start_quest(FARM_WOLVES_QUEST.QUEST_ID)
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	simulation.register_character(player)
	_add_farm_wolf_spawn_cells(simulation, Vector2i(1, 0))
	var wolf_spawn_preferences: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 0), Vector2i(1, 0)]
	var wolf_spawn_result := FARM_WOLVES_QUEST.ensure_wolves(simulation, wolf_spawn_preferences)
	_check(bool(wolf_spawn_result.get("ok", false)), "The wolf spawn service should relocate overlapping preferred positions.")
	var occupied_wolf_hexes: Array[Vector2i] = []
	for wolf_id in FARM_WOLVES_QUEST.WOLF_IDS:
		var wolf := simulation.get_character(wolf_id)
		_check(wolf != null, "Every farm wolf should register after spawn relocation.")
		if wolf != null:
			_check(not occupied_wolf_hexes.has(wolf.axial), "Farm wolves must receive distinct spawn hexes.")
			occupied_wolf_hexes.append(wolf.axial)
	var party_ids: Array[String] = ["player"]
	var started: Dictionary = FARM_WOLVES_QUEST.start_encounter(simulation, party_ids)
	_check(bool(started.get("ok", false)), "The farm wolf quest should start its encounter through the shared lifecycle.")
	for wolf_id in FARM_WOLVES_QUEST.WOLF_IDS:
		var wolf := simulation.get_character(wolf_id)
		wolf.alive = false
		wolf.health = 0
	var session: Dictionary = started.get("session", {})
	var result: Dictionary = FARM_WOLVES_QUEST.resolve_combat(simulation, journal, party_ids, session)
	_check(bool(result.get("resolved", false)) and String(result.get("outcome", "")) == "victory", "The farm wolf quest should own its victory decision.")
	_check(not simulation.is_in_combat, "The farm wolf domain resolver should finish simulation combat.")
	var quest := journal.quest_state(FARM_WOLVES_QUEST.QUEST_ID)
	var objectives: Dictionary = quest.get("objectives", {})
	var objective: Dictionary = objectives.get(FARM_WOLVES_QUEST.OBJECTIVE_ID, {})
	_check(bool(objective.get("completed", false)), "Farm wolf victory should update its authored quest objective.")
	simulation.free()


func _test_ironbond_resolution_is_domain_owned() -> void:
	var simulation := WorldSimulation.new()
	var journal := simulation.campaign_journal
	journal.register_quest_definition(HOLLOWMERE_CAMPAIGN_CONTENT.shakedown_quest_definition())
	journal.start_quest(HOLLOWMERE_CAMPAIGN_CONTENT.QUEST_ID)
	HOLLOWMERE_CAMPAIGN_CONTENT.apply_shakedown_choice(journal, "fight")
	var all_ids: Array[String] = HOLLOWMERE_ENCOUNTER.COMBAT_ALLY_IDS.duplicate()
	all_ids.append_array(HOLLOWMERE_ENCOUNTER.ENEMY_IDS)
	var index := 0
	for character_id in all_ids:
		var state := CharacterState.new(character_id, character_id, Vector2i(index, 0))
		if character_id in ["player", "companion_wren_talbot"]:
			state.side = "player"
		simulation.register_character(state)
		index += 1
	simulation.party_member_ids.append("companion_wren_talbot")
	var started: Dictionary = HOLLOWMERE_ENCOUNTER.start(simulation)
	_check(bool(started.get("ok", false)), "Ironbond should start before domain resolution.")
	for enemy_id in HOLLOWMERE_ENCOUNTER.ENEMY_IDS:
		var enemy := simulation.get_character(enemy_id)
		enemy.alive = false
		enemy.health = 0
	var party_ids: Array[String] = []
	for party_id_value in started.get("party_ids", []):
		party_ids.append(String(party_id_value))
	var session := {"previous_states": started.get("previous_states", {})}
	var result: Dictionary = HOLLOWMERE_ENCOUNTER.resolve_combat(simulation, journal, party_ids, session)
	_check(bool(result.get("resolved", false)) and String(result.get("outcome", "")) == "victory", "Ironbond should own its victory decision.")
	_check(String(journal.quest_state(HOLLOWMERE_CAMPAIGN_CONTENT.QUEST_ID).get("status", "")) == "completed", "Ironbond victory should complete its campaign quest.")
	_check(not simulation.is_in_combat, "Ironbond domain resolution should end simulation combat.")
	simulation.free()


func _test_abandoned_house_resolution_is_domain_owned() -> void:
	var simulation := WorldSimulation.new()
	var journal := simulation.campaign_journal
	ABANDONED_HOUSE_QUEST.ensure_started(journal)
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	simulation.register_character(player)
	var party_ids: Array[String] = ["player"]
	var started: Dictionary = ABANDONED_HOUSE_QUEST.start_encounter(simulation, party_ids)
	_check(bool(started.get("ok", false)), "The abandoned house should start before domain resolution.")
	for guardian_id in ABANDONED_HOUSE_QUEST.GUARDIAN_IDS:
		var guardian := simulation.get_character(guardian_id)
		guardian.alive = false
		guardian.health = 0
	var session := {"previous_states": started.get("previous_states", {})}
	var result: Dictionary = ABANDONED_HOUSE_QUEST.resolve_combat(simulation, journal, party_ids, session)
	_check(bool(result.get("resolved", false)) and String(result.get("outcome", "")) == "victory", "The abandoned-house quest should own its victory decision.")
	var status_text := String(result.get("status_text", ""))
	_check(status_text.contains("Quest complete"), "The abandoned-house resolver should return its quest presentation result.")
	_check(String(journal.quest_state(ABANDONED_HOUSE_QUEST.QUEST_ID).get("status", "")) == "completed", "The abandoned-house resolver should complete the quest.")
	_check(not simulation.is_in_combat, "The abandoned-house resolver should end simulation combat.")
	simulation.free()

func _test_dire_wolf_resolution_is_domain_owned() -> void:
	var simulation := WorldSimulation.new()
	var journal := simulation.campaign_journal
	COMPANION_CAMPAIGN_CONTENT.register_quest_definitions(journal)
	journal.start_quest("reyna_dire_wolf_hunt")
	journal.set_objective_progress("reyna_dire_wolf_hunt", "trail_found", 1.0)
	journal.set_objective_progress("reyna_dire_wolf_hunt", "child_rescued", 1.0)
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	simulation.register_character(player)
	_add_farm_wolf_spawn_cells(simulation, Vector2i(1, 0))
	var created: Dictionary = DIRE_WOLF_ENCOUNTER.create_dire_wolf(simulation, Vector2i(1, 0))
	_check(bool(created.get("ok", false)), "The dire wolf should be created on a valid nearby map cell.")
	var party_ids: Array[String] = ["player"]
	var started: Dictionary = DIRE_WOLF_ENCOUNTER.start(simulation, party_ids)
	_check(bool(started.get("ok", false)), "The dire wolf should start before domain resolution.")
	var wolf := simulation.get_character(DIRE_WOLF_ENCOUNTER.DIRE_WOLF_ID)
	wolf.alive = false
	wolf.health = 0
	var session := {"previous_states": started.get("previous_states", {})}
	var result: Dictionary = DIRE_WOLF_ENCOUNTER.resolve_combat(simulation, journal, party_ids, session)
	_check(bool(result.get("resolved", false)) and String(result.get("outcome", "")) == "victory", "The dire-wolf service should own its victory decision.")
	_check(String(journal.quest_state("reyna_dire_wolf_hunt").get("status", "")) == "completed", "Dire-wolf victory should complete Reyna's authored objective.")
	var remove_actor_ids: Array = result.get("remove_actor_ids", [])
	_check(remove_actor_ids.has(DIRE_WOLF_ENCOUNTER.DIRE_WOLF_ID), "Dire-wolf victory should return its presentation cleanup request.")
	_check(not simulation.is_in_combat, "Dire-wolf domain resolution should end simulation combat.")
	simulation.free()

func _test_farm_wolf_retreat_is_domain_owned() -> void:
	var simulation := WorldSimulation.new()
	var journal := simulation.campaign_journal
	journal.register_quest_definition(FARM_WOLVES_QUEST.definition())
	journal.start_quest(FARM_WOLVES_QUEST.QUEST_ID)
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	simulation.register_character(player)
	_add_farm_wolf_spawn_cells(simulation, Vector2i(1, 0))
	var wolf_spawn_preferences: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 0), Vector2i(1, 0)]
	var wolf_spawn_result := FARM_WOLVES_QUEST.ensure_wolves(simulation, wolf_spawn_preferences)
	_check(bool(wolf_spawn_result.get("ok", false)), "The wolf spawn service should relocate overlapping preferred positions.")
	var occupied_wolf_hexes: Array[Vector2i] = []
	for wolf_id in FARM_WOLVES_QUEST.WOLF_IDS:
		var wolf := simulation.get_character(wolf_id)
		_check(wolf != null, "Every farm wolf should register after spawn relocation.")
		if wolf != null:
			_check(not occupied_wolf_hexes.has(wolf.axial), "Farm wolves must receive distinct spawn hexes.")
			occupied_wolf_hexes.append(wolf.axial)
	var party_ids: Array[String] = ["player"]
	var started: Dictionary = FARM_WOLVES_QUEST.start_encounter(simulation, party_ids)
	_check(bool(started.get("ok", false)), "The farm wolf encounter should start before retreat resolution.")
	player.alive = false
	player.health = 0
	var result: Dictionary = FARM_WOLVES_QUEST.resolve_combat(
		simulation,
		journal,
		party_ids,
		started.get("session", {})
	)
	_check(bool(result.get("resolved", false)) and String(result.get("outcome", "")) == "defeat", "The farm wolf quest should own the retreat decision.")
	_check(not simulation.is_in_combat, "The farm wolf retreat resolver should end simulation combat.")
	_check(String(journal.quest_state(FARM_WOLVES_QUEST.QUEST_ID).get("status", "")) == "active", "Retreat should not incorrectly complete or fail the farm quest.")
	simulation.free()


func _add_farm_wolf_spawn_cells(simulation: WorldSimulation, centre: Vector2i) -> void:
	for q in range(-3, 4):
		for r in range(-3, 4):
			var cell := centre + Vector2i(q, r)
			if HexGrid.distance(centre, cell) <= 3 and not simulation.map_data.has_cell(cell):
				simulation.map_data.add_cell(cell, 0.0, true, "grass")


func _test_farmstead_bear_spawn_relocates_when_preferred_hex_is_occupied() -> void:
	var simulation := WorldSimulation.new()
	var blocker := CharacterState.new("bear_spawn_blocker", "Bystander", Vector2i(1, 0))
	simulation.register_character(blocker)
	_add_farm_wolf_spawn_cells(simulation, Vector2i(1, 0))
	var created: Dictionary = FARMSTEAD_BEAR_ENCOUNTER.create_bear(simulation, Vector2i(1, 0))
	_check(bool(created.get("ok", false)), "The farmstead bear should spawn when a nearby valid hex exists.")
	_check(created.get("spawn_hex", Vector2i(1, 0)) != Vector2i(1, 0), "The farmstead bear should not occupy an already occupied preferred hex.")
	var bear := simulation.get_character(FARMSTEAD_BEAR_ENCOUNTER.BEAR_ID)
	_check(bear != null and bear.axial == created.get("spawn_hex"), "The bear state should use the resolved shared spawn hex.")
	simulation.free()

