extends SceneTree

const MISSING_CHILD = preload("res://scripts/simulation/missing_child_quest_content.gd")

func _initialize() -> void:
	_test_offer_and_decline()
	_test_live_rescue_before_deadline()
	_test_corpse_after_deadline()
	_test_encounter_trigger_is_idempotent()
	_test_save_restore_keeps_deadline_and_outcome()
	print("Missing Boy quest tests passed.")
	quit()


func _journal() -> CampaignJournal:
	var journal := CampaignJournal.new()
	assert(MISSING_CHILD.register_definition(journal).ok)
	return journal


func _test_offer_and_decline() -> void:
	var journal := _journal()
	var offer := MISSING_CHILD.greeting(journal)
	assert(offer.ok)
	assert(String(offer.speaker) == "Hendra Wells")
	assert(String(offer.text).contains("Tam"))
	assert(offer.choices.size() == 2)
	var declined := MISSING_CHILD.resolve_choice(journal, null, "missing_child_decline", 100.0)
	assert(declined.ok and declined.handled)
	assert(journal.quest_state(MISSING_CHILD.QUEST_ID).is_empty())


func _test_live_rescue_before_deadline() -> void:
	var journal := _journal()
	var accepted := MISSING_CHILD.resolve_choice(journal, null, "missing_child_accept", 1000.0)
	assert(accepted.ok and accepted.handled)
	assert(String(journal.quest_state(MISSING_CHILD.QUEST_ID).status) == "active")
	var not_yet := MISSING_CHILD.evaluate_wilderness_trigger(journal, 1000.0 + 500.0, false)
	assert(not_yet.ok and not not_yet.should_trigger)
	var encounter := MISSING_CHILD.evaluate_wilderness_trigger(
		journal,
		1000.0 + MISSING_CHILD.DEADLINE_SECONDS - 1.0,
		true
	)
	assert(encounter.ok and encounter.should_trigger)
	assert(String(encounter.outcome) == "wolves")
	assert(encounter.spawn_plan.actors.size() == 3)
	assert(String(encounter.spawn_plan.actors[0].id) == "tam_wells")
	assert(String(encounter.spawn_plan.actors[1].side) == "enemy")
	assert(String(MISSING_CHILD.greeting(journal).choices[0].id) == "missing_child_live_turn_in")

	var player := CharacterState.new("player", "Adventurer", Vector2i.ZERO)
	var resolved := MISSING_CHILD.resolve_choice(journal, player, "missing_child_live_turn_in")
	assert(resolved.ok and resolved.quest_completed)
	assert(String(resolved.outcome) == "wolves")
	assert(player.gold == MISSING_CHILD.LIVE_GOLD_REWARD)
	assert(player.experience == MISSING_CHILD.LIVE_XP_REWARD)
	assert(is_equal_approx(journal.npc_standing("hendra_wells"), MISSING_CHILD.LIVE_REPUTATION_REWARD))
	assert(String(journal.quest_state(MISSING_CHILD.QUEST_ID).status) == "completed")
	var duplicate := MISSING_CHILD.resolve_choice(journal, player, "missing_child_live_turn_in")
	assert(not duplicate.ok)
	assert(player.gold == MISSING_CHILD.LIVE_GOLD_REWARD)


func _test_corpse_after_deadline() -> void:
	var journal := _journal()
	assert(MISSING_CHILD.accept(journal, 0.0).ok)
	var encounter := MISSING_CHILD.evaluate_wilderness_trigger(
		journal,
		MISSING_CHILD.DEADLINE_SECONDS,
		true
	)
	assert(encounter.ok and encounter.should_trigger)
	assert(String(encounter.outcome) == "corpse")
	assert(encounter.spawn_plan.actors.is_empty())
	assert(String(encounter.spawn_plan.world_objects[0].type) == "corpse_marker")
	assert(String(MISSING_CHILD.greeting(journal).choices[0].id) == "missing_child_corpse_turn_in")

	var player := CharacterState.new("player", "Adventurer", Vector2i.ZERO)
	var resolved := MISSING_CHILD.resolve_choice(journal, player, "missing_child_corpse_turn_in")
	assert(resolved.ok and resolved.quest_completed)
	assert(player.gold == MISSING_CHILD.CORPSE_GOLD_REWARD)
	assert(player.experience == MISSING_CHILD.CORPSE_XP_REWARD)
	assert(is_equal_approx(journal.npc_standing("hendra_wells"), MISSING_CHILD.CORPSE_REPUTATION_REWARD))


func _test_encounter_trigger_is_idempotent() -> void:
	var journal := _journal()
	assert(MISSING_CHILD.accept(journal, 50.0).ok)
	var first := MISSING_CHILD.evaluate_wilderness_trigger(journal, 51.0, true)
	assert(first.ok and first.should_trigger)
	var second := MISSING_CHILD.evaluate_wilderness_trigger(journal, 52.0, true)
	assert(second.ok and not second.should_trigger)
	assert(String(second.reason) == "already_triggered")


func _test_save_restore_keeps_deadline_and_outcome() -> void:
	var journal := _journal()
	assert(MISSING_CHILD.accept(journal, 7200.0).ok)
	var encounter := MISSING_CHILD.evaluate_wilderness_trigger(journal, 7200.0 + 10.0, true)
	assert(encounter.ok and encounter.should_trigger)
	var saved := journal.to_dict()

	var restored := CampaignJournal.new()
	assert(MISSING_CHILD.register_definition(restored).ok)
	restored.load_dict(saved)
	assert(String(restored.quest_state(MISSING_CHILD.QUEST_ID).status) == "active")
	assert(String(MISSING_CHILD.greeting(restored).choices[0].id) == "missing_child_live_turn_in")
	var no_repeat := MISSING_CHILD.evaluate_wilderness_trigger(restored, 7200.0 + 20.0, true)
	assert(no_repeat.ok and not no_repeat.should_trigger)
