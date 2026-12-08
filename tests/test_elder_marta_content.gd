extends SceneTree

const ELDER_CONTENT = preload("res://scripts/simulation/elder_marta_content.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const AMBASSADOR_DIALOGUE = preload("res://scripts/quests/campaign_ambassador_dialogue_service.gd")
const LOCKET_PICKUP_CONTENT = preload("res://scripts/simulation/elder_locket_pickup_content.gd")
const HOLLOWMERE_PLACEMENTS = preload("res://data/settlements/hollowmere/placements.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_accepted_locket_quest()
	_test_found_before_accepting()
	_test_chapel_pickup_is_idempotent_and_persistent()
	_test_greenskin_spy_for_humans_live_dialogue()
	if _failures > 0:
		push_error("%d Elder Marta assertion(s) failed." % _failures)
		quit(1)
		return
	print("Elder Marta and greenskin spy dialogue tests passed.")
	quit(0)


func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _new_locket(instance_id: String) -> Dictionary:
	return ItemCatalog.create_instance("elder_locket", instance_id)


func _test_accepted_locket_quest() -> void:
	var journal := CampaignJournal.new()
	var player := CharacterState.new("player", "Adventurer", Vector2i.ZERO)
	player.gold = 3
	player.experience = 10

	_check(String(ELDER_CONTENT.definition().get("id", "")) == "elder_locket")
	_check(bool(ELDER_CONTENT.register_definition(journal).get("ok", false)))
	var opening := ELDER_CONTENT.greeting(journal, player)
	_check(String(opening.speaker) == "Elder Marta Wynfield")
	_check(String(opening.choices[0].id) == "marta_offer_help")

	var offer := ELDER_CONTENT.resolve_choice(journal, player, "marta_offer_help")
	_check(bool(offer.get("ok", false)))
	_check(String(offer.dialogue.text).contains("old chapel"))
	_check(String(offer.dialogue.choices[0].id) == "marta_accept_locket")

	var accepted := ELDER_CONTENT.resolve_choice(journal, player, "marta_accept_locket")
	_check(bool(accepted.get("ok", false)))
	_check(String(journal.quest_state(ELDER_CONTENT.QUEST_ID).get("status", "")) == "active")
	var waiting := ELDER_CONTENT.greeting(journal, player)
	_check(String(waiting.text).contains("keeping an eye out"))

	var missing := ELDER_CONTENT.turn_in(journal, player)
	_check(String(missing.get("reason", "")) == "locket_missing")
	_check(player.gold == 3)
	_check(player.experience == 10)

	_check(player.add_inventory_item(_new_locket("marta_locket_active")))
	var ready := ELDER_CONTENT.greeting(journal, player)
	_check(String(ready.choices[0].id) == "marta_turn_in_locket")
	var completed := ELDER_CONTENT.resolve_choice(journal, player, "marta_turn_in_locket")
	_check(bool(completed.get("ok", false)))
	_check(String(journal.quest_state(ELDER_CONTENT.QUEST_ID).get("status", "")) == "completed")
	_check(player.inventory.is_empty(), "Turn-in consumes the locket")
	_check(player.gold == 23)
	_check(player.experience == 110)
	_check(journal.npc_standing(ELDER_CONTENT.NPC_ID) == 15.0)
	_check(journal.npc_knowledge.get(ELDER_CONTENT.NPC_ID, 0.0) == 20.0)

	var repeated := ELDER_CONTENT.turn_in(journal, player)
	_check(String(repeated.get("reason", "")) == "quest_already_completed")
	_check(player.gold == 23)
	_check(player.experience == 110)


func _test_chapel_pickup_is_idempotent_and_persistent() -> void:
	var player := CharacterState.new("player", "Adventurer", Vector2i.ZERO)
	var collected := LOCKET_PICKUP_CONTENT.collect(player)
	_check(bool(collected.get("ok", false)))
	_check(not bool(collected.get("already_owned", true)))
	_check(player.inventory.size() == 1)
	_check(String(player.inventory[0].get("id", "")) == "elder_locket")
	_check(String(player.inventory[0].get("instance_id", "")) == LOCKET_PICKUP_CONTENT.INSTANCE_ID)

	var repeated := LOCKET_PICKUP_CONTENT.collect(player)
	_check(bool(repeated.get("ok", false)))
	_check(bool(repeated.get("already_owned", false)))
	_check(player.inventory.size() == 1, "Revisiting the pickup must not duplicate the locket.")

	var runtime_source := FileAccess.get_file_as_string("res://scripts/world/hollow_tankard.gd")
	_check(HOLLOWMERE_PLACEMENTS.ELDER_LOCKET_PICKUP_HEX == Vector2i(-14, 0), "The authored chapel pickup must preserve the source hex.")
	_check(runtime_source.contains("HOLLOWMERE_PLACEMENTS.ELDER_LOCKET_PICKUP_HEX"), "The world adapter must use the authored chapel pickup location.")
	_check(runtime_source.contains('"elder_locket_collected": elder_locket_collected'), "The pickup state must be saved.")
	_check(runtime_source.contains('elder_locket_collected = bool(flags.get("elder_locket_collected", false))'), "The pickup state must be restored.")
	_check(runtime_source.contains("not _interact_with_chapel_locket()"), "The F-key interaction must collect the pickup.")


func _test_greenskin_spy_for_humans_live_dialogue() -> void:
	var simulation := WorldSimulation.new()
	var goblin_player := CharacterState.new("player", "Goblin Envoy", Vector2i.ZERO)
	goblin_player.race = "goblin"
	simulation.register_character(goblin_player)
	var opening := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "marta_wynfield")
	_check(String(opening.get("speaker", "")) == "Elder Marta Wynfield")
	_check(String(opening.get("choices", [])[0].get("id", "")) == "marta_spy_accept", "A goblin PC should receive Marta's source-specific trust challenge.")
	_check(String(opening.get("text", "")).contains("Watch shouldn't drag you out"))

	var started := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"marta_spy_accept"})
	_check(bool(started.get("handled", false)) and bool(started.get("ok", false)) and bool(started.get("quest_started", false)))
	_check(String(simulation.campaign_journal.quest_state(ELDER_CONTENT.GREENSKIN_SPY_QUEST_ID).get("status", "")) == "active")
	var active := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "marta_wynfield")
	_check(String(active.get("text", "")).contains("chief's true plans"))
	var reported := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"marta_spy_report"})
	_check(bool(reported.get("handled", false)) and bool(reported.get("ok", false)) and bool(reported.get("quest_completed", false)))
	_check(String(simulation.campaign_journal.quest_state(ELDER_CONTENT.GREENSKIN_SPY_QUEST_ID).get("status", "")) == "completed")
	_check(bool(simulation.campaign_journal.world_flags.get("goblin_vouched_by_marta", false)))
	_check(is_equal_approx(simulation.campaign_journal.faction_standing("silverhart_kingdom"), 20.0))
	_check(is_equal_approx(simulation.campaign_journal.faction_standing("goblin_tribe"), -15.0))
	_check(is_equal_approx(simulation.campaign_journal.faction_standing("orc_raiders"), -5.25), "The goblin report should cascade 35% of the standing loss to the orc raiders.")
	_check(goblin_player.experience == 150)
	var vouched := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "marta_wynfield")
	_check(String(vouched.get("text", "")).contains("you kept your word"))
	var repeated_report := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"marta_spy_report"})
	_check(bool(repeated_report.get("ok", false)) and bool(repeated_report.get("already_vouched", false)), "Reporting to Marta must be idempotent.")
	_check(String(repeated_report.get("status_message", "")).is_empty(), "A repeated report should not display a second completion notice.")
	_check(goblin_player.experience == 150, "A repeated report cannot award experience twice.")
	simulation.free()

	var orc_simulation := WorldSimulation.new()
	var orc_player := CharacterState.new("player", "Orc Envoy", Vector2i.ZERO)
	orc_player.race = "orc"
	orc_simulation.register_character(orc_player)
	var orc_opening := LOCAL_DIALOGUE.dialogue_for_npc(orc_simulation, "elder_marta")
	_check(String(orc_opening.get("choices", [])[0].get("label", "")).contains("warlord's plans"))
	var orc_start := LOCAL_DIALOGUE.resolve_choice(orc_simulation, {"id":"marta_spy_accept"})
	_check(bool(orc_start.get("ok", false)))
	var orc_report := LOCAL_DIALOGUE.resolve_choice(orc_simulation, {"id":"marta_spy_report"})
	_check(bool(orc_report.get("ok", false)))
	_check(is_equal_approx(orc_simulation.campaign_journal.faction_standing("orc_raiders"), -15.0))
	_check(is_equal_approx(orc_simulation.campaign_journal.faction_standing("goblin_tribe"), 0.0), "An orc PC should lose standing with their own faction, not the goblins.")
	orc_simulation.free()

	var ambassador_simulation := WorldSimulation.new()
	var ambassador_player := CharacterState.new("player", "Goblin Envoy")
	ambassador_player.race = "goblin"
	ambassador_simulation.register_character(ambassador_player)
	var ambassador_accept := AMBASSADOR_DIALOGUE.resolve_choice(ambassador_simulation, {"id":"marta_spy_accept"})
	_check(bool(ambassador_accept.get("handled", false)) and bool(ambassador_accept.get("ok", false)))
	_check(String(ambassador_accept.get("status_message", "")) == "Quest added: Prove Your Worth.")
	var ambassador_report := AMBASSADOR_DIALOGUE.resolve_choice(ambassador_simulation, {"id":"marta_spy_report"})
	_check(bool(ambassador_report.get("handled", false)) and bool(ambassador_report.get("ok", false)))
	_check(String(ambassador_report.get("status_message", "")).contains("Quest complete: Prove Your Worth"))
	ambassador_simulation.free()

	var human_journal := CampaignJournal.new()
	var human_player := CharacterState.new("human_player", "Human")
	var human_dialogue := ELDER_CONTENT.greeting(human_journal, human_player)
	_check(String(human_dialogue.get("choices", [])[0].get("id", "")) == "marta_offer_help", "Human players should retain Elder Marta's locket quest dialogue.")


func _test_found_before_accepting() -> void:
	var journal := CampaignJournal.new()
	var player := CharacterState.new("player", "Adventurer", Vector2i.ZERO)
	_check(player.add_inventory_item(_new_locket("marta_locket_pre_found")))

	var offer := ELDER_CONTENT.resolve_choice(journal, player, "marta_offer_help")
	_check(bool(offer.get("ok", false)))
	_check(String(offer.dialogue.text).contains("You already have it"))
	_check(String(offer.dialogue.choices[0].id) == "marta_turn_in_locket")

	var completed := ELDER_CONTENT.resolve_choice(journal, player, "marta_turn_in_locket")
	_check(bool(completed.get("ok", false)))
	_check(bool(completed.get("quest_completed", false)))
	_check(String(journal.quest_state(ELDER_CONTENT.QUEST_ID).get("status", "")) == "completed")
	_check(player.inventory.is_empty())
	_check(player.gold == ELDER_CONTENT.REWARD_GOLD)
	_check(player.experience == ELDER_CONTENT.REWARD_EXPERIENCE)
