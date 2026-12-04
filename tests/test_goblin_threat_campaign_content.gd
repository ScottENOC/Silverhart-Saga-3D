extends SceneTree

const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_opening_dialogue_and_gift()
	_test_live_chief_dialogue_routing()
	_test_favour_negotiation_and_options()
	_test_alliance_follow_up_dialogue()
	_test_threat_resolution_paths()
	_test_favour_consequences()
	_test_allied_mine_raid_quest_lifecycle()
	_test_greenskin_spy_quest_lifecycle()
	_test_orc_stronghold_troll_quest()
	if _failures > 0:
		push_error("%d Skarn-tooth campaign assertion(s) failed." % _failures)
		quit(1)
		return
	print("Skarn-tooth campaign content tests passed.")
	quit(0)


func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_orc_stronghold_troll_quest() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i(400, 0))
	var warlord := CharacterState.new("warlord_grukk_ironhide", "Warlord Grukk Ironhide", Vector2i(428, 15))
	var troll := CharacterState.new("skarnaks_hold_denning_troll", "Denning Troll", Vector2i(441, 21))
	troll.race = "troll"
	troll.side = "neutral"
	troll.combat_dormant = true
	troll.tags.append("orc_stronghold_troll")
	troll.tags.append("monster_type:troll")
	simulation.register_character(player)
	simulation.register_character(warlord)
	simulation.register_character(troll)
	var registration := REGISTRY.register_definitions(simulation)
	_check(bool(registration.get("ok", false)), "The orc stronghold quest must register with the campaign quest registry")
	_check(simulation.campaign_journal.quest_definitions.has("orc_stronghold_trust"))

	var opening := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "orc_warlord")
	_check(str(opening.get("speaker", "")) == "Warlord Grukk Ironhide")
	_check(str(opening.get("text", "")).contains("picking off our scouts and cattle"))
	_check(str(opening.get("choices", [])[0].get("id", "")) == "orc_stronghold_accept_troll_hunt")
	var accepted := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "orc_stronghold_accept_troll_hunt"})
	_check(bool(accepted.get("quest_started", false)))
	_check(str(simulation.campaign_journal.quest_state("orc_stronghold_trust").get("status", "")) == "active")
	var reminder := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "warlord_grukk_ironhide")
	_check(str(reminder.get("text", "")).contains("still denning east of here"))

	troll.alive = false
	var completion_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "orc_warlord")
	_check(str(simulation.campaign_journal.quest_state("orc_stronghold_trust").get("status", "")) == "completed")
	_check(str(completion_dialogue.get("status_message", "")).contains("Prove Your Strength"))
	_check(player.gold == 40 and player.experience == 150, "The source troll reward must award 40 gold and 150 experience")
	_check(is_equal_approx(simulation.campaign_journal.faction_standing("orc_raiders"), 25.0), "Troll completion must grant 25 Orc Raiders standing")
	LOCAL_DIALOGUE.dialogue_for_npc(simulation, "orc_warlord")
	_check(player.gold == 40 and player.experience == 150, "Returning to Grukk must not pay the troll reward twice")

	var trader := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "orc_trader")
	_check(str(trader.get("speaker", "")) == "Kesh")
	_check(str(trader.get("choices", [])[0].get("id", "")) == "kesh_open_shop", "Twenty-five standing must unlock Kesh's shop")
	var shop := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "kesh_open_shop"})
	_check(bool(shop.get("open_merchant", false)) and str(shop.get("merchant_id", "")) == "kesh")

	simulation.campaign_journal.adjust_faction_reputation("orc_raiders", 15.0, 15.0, "test_warlord_recruitment_gate")
	var recruitment_offer := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "orc_warlord")
	_check(str(recruitment_offer.get("choices", [])[0].get("id", "")) == "orc_warlord_recruit", "Forty standing must unlock Grukk's optional recruitment")
	var recruited_warlord := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "orc_warlord_recruit"})
	_check(bool(recruited_warlord.get("ok", false)), "The unlocked Warlord recruitment choice must use the shared party recruitment path")
	_check(simulation.is_party_member("warlord_grukk_ironhide"))
	simulation.free()


func _test_opening_dialogue_and_gift() -> void:
	var relationships := PersistentCharacterRelationshipState.new()
	var content := GoblinThreatCampaignContent.new()
	var opening := content.chief_greeting(relationships, {"goblin_standing":0})
	_check(bool(opening.get("ok", false)))
	_check(str(opening.get("text", "")) == GoblinThreatCampaignContent.OPENING_GREETING)
	var options: Array = opening.get("choices", [])
	_check(options.size() == 5)
	_check(str(options[0].get("id", "")) == "skarnub_gift_60_gold")
	_check(str(options[1].get("id", "")) == "skarnub_offer_favour")
	_check(not relationships.has_recorded_event("chief_skarnub", GoblinThreatCampaignContent.GIFT_EVENT_KEY))

	var short := content.give_chief_gift(relationships, 59)
	_check(not bool(short.get("ok", true)))
	_check(str(short.get("reason", "")) == "insufficient_gold")
	_check(int(short.get("gold_remaining", -1)) == 59)
	_check(not relationships.has_recorded_event("chief_skarnub", GoblinThreatCampaignContent.GIFT_EVENT_KEY))

	var gift := content.give_chief_gift(relationships, 100)
	_check(bool(gift.get("ok", false)))
	_check(int(gift.get("gold_spent", -1)) == 60)
	_check(int(gift.get("gold_remaining", -1)) == 40)
	_check(int(gift.relationship.get("trust", -1)) == 20)
	_check(int(gift.relationship.get("familiarity", -1)) == 2)
	_check(str(gift.get("text", "")) == GoblinThreatCampaignContent.GIFT_RESPONSE)

	var repeated := content.give_chief_gift(relationships, 100)
	_check(not bool(repeated.get("ok", true)))
	_check(str(repeated.get("reason", "")) == "gift_already_given")
	_check(int(relationships.snapshot("chief_skarnub").get("trust", -1)) == 20, "The gift cannot be paid twice to farm trust")

	var after_gift := content.chief_greeting(relationships, {"goblin_standing":0})
	_check(str(after_gift.choices[0].get("id", "")) == "skarnub_offer_alliance", "The 60-gold gift unlocks the alliance offer")
	var read := content.read_chief(relationships)
	_check(bool(read.get("ok", false)))
	_check(str(read.get("text", "")).contains("suspicion has eased"))


func _test_live_chief_dialogue_routing() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.gold = 100
	simulation.register_character(player)
	var registration := REGISTRY.register_definitions(simulation)
	_check(bool(registration.get("ok", false)))

	var opening := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "chief_skarnub")
	var opening_choices: Array = opening.get("choices", [])
	_check(str(opening.get("speaker", "")) == "Chief Skarnub")
	_check(opening_choices.size() == 5, "The live chief route exposes the gift, favour, read, threat and leave branches")

	var gift := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "skarnub_gift_60_gold"})
	_check(bool(gift.get("ok", false)))
	_check(player.gold == 40, "The 60-gold gift is charged exactly once")
	_check(int(PersistentCharacterRelationshipStore.state_for(simulation).snapshot("chief_skarnub").get("trust", -1)) == 20)
	var after_gift: Dictionary = gift.get("dialogue", {})
	_check(str(after_gift.get("choices", [])[0].get("id", "")) == "skarnub_offer_alliance", "The gift unlocks the permanent-alliance choice")

	var alliance := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "skarnub_offer_alliance"})
	_check(bool(alliance.get("quest_completed", false)))
	_check(str(simulation.campaign_journal.quest_state("goblin_threat").get("decisions", {}).get("resolution", "")) == "goblin_alliance")
	_check(is_equal_approx(simulation.campaign_journal.region_stat_value("hollowmere", "security"), -10.0))
	_check(player.experience == 100)
	_check(bool(simulation.campaign_journal.world_flags.get("ser_aldric_rescued", false)), "The alliance branch preserves the source captive-rescue consequence")
	_check(not alliance.get("dialogue", {}).is_empty(), "The chief immediately presents the allied follow-up")

	simulation.free()

	var favour_simulation := WorldSimulation.new()
	var favour_player := CharacterState.new("player", "Player")
	favour_simulation.register_character(favour_player)
	_check(bool(REGISTRY.register_definitions(favour_simulation).get("ok", false)))
	var offer := LOCAL_DIALOGUE.resolve_choice(favour_simulation, {"id": "skarnub_offer_favour"})
	_check(bool(offer.get("quest_started", false)))
	_check(str(offer.get("dialogue", {}).get("choices", [])[0].get("id", "")) == "skarnub_offer_favours")
	var menu := LOCAL_DIALOGUE.resolve_choice(favour_simulation, {"id": "skarnub_offer_favours"})
	_check(str(menu.get("dialogue", {}).get("choices", [])[0].get("id", "")) == "skarnub_favour_scout")
	var scout := LOCAL_DIALOGUE.resolve_choice(favour_simulation, {"id": "skarnub_favour_scout"})
	_check(bool(scout.get("ok", false)))
	_check(favour_player.experience == 40)
	_check(is_equal_approx(favour_simulation.campaign_journal.region_stat_value("hollowmere", "security"), -4.0))
	var read := LOCAL_DIALOGUE.resolve_choice(favour_simulation, {"id": "skarnub_read_chief"})
	_check(str(read.get("dialogue", {}).get("text", "")).contains("watches you carefully"))
	var threat := LOCAL_DIALOGUE.resolve_choice(favour_simulation, {"id": "skarnub_threaten"})
	_check(str(threat.get("status_message", "")).contains("bares his teeth"))
	favour_simulation.free()

	var diplomacy_simulation := WorldSimulation.new()
	var diplomacy_player := CharacterState.new("player", "Player")
	diplomacy_simulation.register_character(diplomacy_player)
	_check(bool(REGISTRY.register_definitions(diplomacy_simulation).get("ok", false)))
	diplomacy_simulation.campaign_journal.seed_faction_reputation("goblin_tribe", 45.0)
	var diplomacy_offer := LOCAL_DIALOGUE.dialogue_for_npc(diplomacy_simulation, "chief_skarnub")
	_check(str(diplomacy_offer.get("choices", [])[0].get("id", "")) == "skarnub_offer_diplomacy")
	var diplomacy := LOCAL_DIALOGUE.resolve_choice(diplomacy_simulation, {"id": "skarnub_offer_diplomacy"})
	_check(bool(diplomacy.get("quest_completed", false)))
	_check(str(diplomacy_simulation.campaign_journal.quest_state("goblin_threat").get("decisions", {}).get("resolution", "")) == "goblin_diplomacy")
	_check(diplomacy_player.experience == 150)
	diplomacy_simulation.free()


func _test_favour_negotiation_and_options() -> void:
	var journal := CampaignJournal.new()
	var content := GoblinThreatCampaignContent.new()
	var started := content.begin_favour_negotiation(journal)
	_check(bool(started.get("ok", false)))
	_check(str(journal.quest_state("goblin_threat").get("status", "")) == "active")
	var repeated := content.begin_favour_negotiation(journal)
	_check(bool(repeated.get("ok", false)), "Returning to the chief does not duplicate the active quest")
	var low := content.favour_options(0.0)
	_check(low.size() == 4, "Low goblin standing does not expose the Hollowmere raid favour")
	var high := content.favour_options(25.0)
	_check(high.size() == 5, "Standing 25 unlocks the Hollowmere raid favour")
	_check(str(high[3].get("favour", "")) == "raid")


func _test_alliance_follow_up_dialogue() -> void:
	var relationships := PersistentCharacterRelationshipState.new()
	var content := GoblinThreatCampaignContent.new()
	var resolved := content.chief_greeting(relationships, {"quest_resolution":"goblin_diplomacy"})
	_check(str(resolved.get("text", "")) == "We have nothing left to discuss.")
	var alliance := content.chief_greeting(relationships, {"quest_resolution":"goblin_alliance","goblin_scout_note_read":true,"mine_raid_completed":true})
	_check(str(alliance.choices[0].get("id", "")) == "skarnub_start_spy")
	var active_spy := content.chief_greeting(relationships, {"quest_resolution":"goblin_alliance","greenskin_spy_started":true})
	_check(str(active_spy.get("text", "")).contains("Northwatch still stands"))
	var completed_mine := content.chief_greeting(relationships, {"quest_resolution":"goblin_alliance","mine_raid_completed":true})
	_check(str(completed_mine.get("text", "")).contains("We're settled here"))
	var available_mine := content.chief_greeting(relationships, {"quest_resolution":"goblin_alliance"})
	_check(str(available_mine.choices[0].get("id", "")) == "skarnub_start_mine_raid")


func _test_threat_resolution_paths() -> void:
	var content := GoblinThreatCampaignContent.new()
	var diplomacy_journal := CampaignJournal.new()
	diplomacy_journal.seed_faction_reputation("goblin_tribe", 45.0)
	var diplomacy := content.resolve_threat(diplomacy_journal, "goblin_diplomacy")
	_check(bool(diplomacy.get("ok", false)), "High-standing diplomacy resolves the threat")
	_check(bool(diplomacy.get("applied", false)))
	_check(str(diplomacy_journal.quest_state("goblin_threat").get("status", "")) == "completed")
	_check(str(diplomacy_journal.quest_state("goblin_threat").get("decisions", {}).get("resolution", "")) == "goblin_diplomacy")
	_check(int(diplomacy.get("effects", {}).get("experience", 0)) == 150)
	var repeated := content.resolve_threat(diplomacy_journal, "assault")
	_check(bool(repeated.get("ok", false)))
	_check(not bool(repeated.get("applied", true)), "A resolved threat cannot be resolved a second time")
	_check(str(repeated.get("resolution", "")) == "goblin_diplomacy")

	var blocked_diplomacy := content.resolve_threat(CampaignJournal.new(), "goblin_diplomacy")
	_check(not bool(blocked_diplomacy.get("ok", true)))
	_check(str(blocked_diplomacy.get("reason", "")) == "insufficient_goblin_standing")

	var alliance_journal := CampaignJournal.new()
	var relationships := PersistentCharacterRelationshipState.new()
	var blocked_alliance := content.resolve_threat(alliance_journal, "goblin_alliance", relationships)
	_check(not bool(blocked_alliance.get("ok", true)))
	_check(str(blocked_alliance.get("reason", "")) == "chief_gift_required")
	content.give_chief_gift(relationships, 60)
	var alliance := content.resolve_threat(alliance_journal, "goblin_alliance", relationships)
	_check(bool(alliance.get("ok", false)), "A recorded gift unlocks the alliance resolution")
	_check(int(alliance.get("effects", {}).get("experience", 0)) == 100)
	_check(int(alliance.get("effects", {}).get("region_security", {}).get("hollowmere", 0)) == -10)

	for resolution in ["assault", "stealth_succession", "betrayal"]:
		var journal := CampaignJournal.new()
		var result := content.resolve_threat(journal, resolution)
		_check(bool(result.get("ok", false)), "Resolution path should apply: " + resolution)
		_check(str(journal.quest_state("goblin_threat").get("decisions", {}).get("resolution", "")) == resolution)
		_check(bool(result.get("effects", {}).get("rescue_aldric", false)) == (resolution != "betrayal"))


func _test_favour_consequences() -> void:
	var content := GoblinThreatCampaignContent.new()
	var scout_journal := CampaignJournal.new()
	var scout := content.resolve_favour(scout_journal, "scout")
	_check(bool(scout.get("ok", false)))
	_check(int(scout.get("effects", {}).get("experience", 0)) == 40)
	var repeated_scout := content.resolve_favour(scout_journal, "scout")
	_check(bool(repeated_scout.get("ok", false)))
	_check(not bool(repeated_scout.get("applied", true)), "A favour cannot be farmed by repeating the same choice")

	var steal := content.resolve_favour(CampaignJournal.new(), "steal")
	_check(bool(steal.get("ok", false)))
	_check(int(steal.get("effects", {}).get("region_prosperity", {}).get("hollowmere", 0)) == -5)

	var mine := content.resolve_favour(CampaignJournal.new(), "raid_mine")
	_check(bool(mine.get("ok", false)))
	_check(int(mine.get("effects", {}).get("player_gold", 0)) == 60)
	_check(bool(mine.get("effects", {}).get("emberlode_raided", false)))

	var low_standing_journal := CampaignJournal.new()
	var blocked_raid := content.resolve_favour(low_standing_journal, "raid")
	_check(not bool(blocked_raid.get("ok", true)))
	_check(str(blocked_raid.get("reason", "")) == "insufficient_goblin_standing")
	var raid_journal := CampaignJournal.new()
	raid_journal.seed_faction_reputation("goblin_tribe", 30.0)
	var raid := content.resolve_favour(raid_journal, "raid")
	_check(bool(raid.get("ok", false)))
	_check(str(raid_journal.quest_state("goblin_threat").get("decisions", {}).get("resolution", "")) == "betrayal")


func _test_allied_mine_raid_quest_lifecycle() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.gold = 10
	simulation.register_character(player)
	var content := GoblinThreatCampaignContent.new()
	var registry_result := REGISTRY.register_definitions(simulation)
	_check(bool(registry_result.get("ok", false)))
	var blocked := content.begin_mine_raid(simulation)
	_check(not bool(blocked.get("ok", true)), "The mine raid is only available after the goblin alliance.")
	_check(str(blocked.get("reason", "")) == "goblin_alliance_required")

	var journal := simulation.campaign_journal
	_check(journal.quest_definitions.has(GoblinThreatCampaignContent.QUEST_ID), "The central registry already provides the goblin threat quest definition.")
	_check(bool(journal.start_quest(GoblinThreatCampaignContent.QUEST_ID).get("ok", false)))
	_check(bool(journal.record_decision(GoblinThreatCampaignContent.QUEST_ID, "resolution", "goblin_alliance").get("ok", false)))
	_check(bool(journal.set_objective_progress(GoblinThreatCampaignContent.QUEST_ID, "resolved", 1.0).get("ok", false)))
	_check(bool(journal.complete_quest(GoblinThreatCampaignContent.QUEST_ID).get("ok", false)))
	journal.world_flags["goblin_scout_note_read"] = true

	var available := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "chief_skarnub")
	var available_choices: Array = available.get("choices", [])
	_check(not available_choices.is_empty() and str(available_choices[0].get("id", "")) == "skarnub_start_mine_raid")
	var started := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "skarnub_start_mine_raid"})
	_check(bool(started.get("quest_started", false)))
	_check(str(journal.quest_state(GoblinThreatCampaignContent.MINE_RAID_QUEST_ID).get("status", "")) == "active")
	var active := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "chief_skarnub")
	var active_choices: Array = active.get("choices", [])
	_check(not active_choices.is_empty() and str(active_choices[0].get("id", "")) == "skarnub_resolve_mine_raid")

	var resolved := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "skarnub_resolve_mine_raid"})
	_check(bool(resolved.get("quest_completed", false)))
	_check(bool(resolved.get("world_effects", {}).get("emberlode_raided", false)), "The dialogue service must propagate the Emberlode world effect to the campaign runtime.")
	_check(str(journal.quest_state(GoblinThreatCampaignContent.MINE_RAID_QUEST_ID).get("status", "")) == "completed")
	_check(str(journal.quest_state(GoblinThreatCampaignContent.MINE_RAID_QUEST_ID).get("decisions", {}).get("resolution", "")) == "raid_mine")
	_check(player.gold == 70 and player.experience == 50)
	_check(bool(journal.world_flags.get("emberlode_raided", false)))
	_check(is_equal_approx(journal.region_stat_value("emberlode", "security"), 10.0))
	_check(is_equal_approx(journal.region_stat_value("emberlode", "prosperity"), 0.0))
	_check(is_equal_approx(journal.faction_standing("goblin_tribe"), 15.0))
	_check(is_equal_approx(journal.faction_standing("silverhart_kingdom"), -15.0))
	var aldric_relationships := CompanionCampaignRuntimeStore.relationship_state_for(simulation)
	_check(is_equal_approx(float(aldric_relationships.snapshot("ser_aldric_thorne").get("approval", 0.0)), 35.0), "Aldric's approval falls by 15 after the mine raid.")
	var next := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "chief_skarnub")
	var next_choices: Array = next.get("choices", [])
	_check(not next_choices.is_empty() and str(next_choices[0].get("id", "")) == "skarnub_start_spy", "The note plus completed mine raid unlocks the Northwatch spy follow-up.")
	var repeated := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "skarnub_resolve_mine_raid"})
	_check(not bool(repeated.get("ok", true)) and player.gold == 70, "The mine raid reward cannot be paid twice.")
	simulation.free()

func _test_greenskin_spy_quest_lifecycle() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var content := GoblinThreatCampaignContent.new()
	var registration := REGISTRY.register_definitions(simulation)
	_check(bool(registration.get("ok", false)))
	_check(simulation.campaign_journal.quest_definitions.has(GoblinThreatCampaignContent.GREENSKIN_SPY_QUEST_ID))

	var journal := simulation.campaign_journal
	_check(bool(journal.start_quest(GoblinThreatCampaignContent.QUEST_ID).get("ok", false)))
	_check(bool(journal.record_decision(GoblinThreatCampaignContent.QUEST_ID, "resolution", "goblin_alliance").get("ok", false)))
	_check(bool(journal.set_objective_progress(GoblinThreatCampaignContent.QUEST_ID, "resolved", 1.0).get("ok", false)))
	_check(bool(journal.complete_quest(GoblinThreatCampaignContent.QUEST_ID).get("ok", false)))
	var note_gate := content.begin_greenskin_spy(simulation)
	_check(not bool(note_gate.get("ok", true)) and String(note_gate.get("reason", "")) == "scout_note_required")

	journal.world_flags["goblin_scout_note_read"] = true
	var mine_gate := content.begin_greenskin_spy(simulation)
	_check(not bool(mine_gate.get("ok", true)) and String(mine_gate.get("reason", "")) == "mine_raid_required")
	var mine_started := content.begin_mine_raid(simulation)
	_check(bool(mine_started.get("quest_started", false)))
	var mine_resolved := content.resolve_mine_raid(simulation)
	_check(bool(mine_resolved.get("quest_completed", false)))
	var spy_offer := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "chief_skarnub")
	var spy_offer_choices: Array = spy_offer.get("choices", [])
	_check(not spy_offer_choices.is_empty() and str(spy_offer_choices[0].get("id", "")) == "skarnub_start_spy")

	var spy_started := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "skarnub_start_spy"})
	_check(bool(spy_started.get("quest_started", false)))
	_check(String(journal.quest_state(GoblinThreatCampaignContent.GREENSKIN_SPY_QUEST_ID).get("status", "")) == "active")
	_check(bool(journal.world_flags.get("player_aiding_greenskins", false)))

	var security_before := journal.region_stat_value("aldervale", "security")
	var wrong_side := LOCAL_DIALOGUE.resolve_greenskin_spy_siege_outcome(simulation, "siege_broken")
	_check(bool(wrong_side.get("ok", false)) and not bool(wrong_side.get("applied", true)))
	_check(String(journal.quest_state(GoblinThreatCampaignContent.GREENSKIN_SPY_QUEST_ID).get("status", "")) == "active")

	var captured := LOCAL_DIALOGUE.resolve_greenskin_spy_siege_outcome(simulation, "fort_fallen")
	_check(bool(captured.get("quest_completed", false)))
	_check(String(journal.quest_state(GoblinThreatCampaignContent.GREENSKIN_SPY_QUEST_ID).get("status", "")) == "completed")
	_check(String(journal.quest_state(GoblinThreatCampaignContent.GREENSKIN_SPY_QUEST_ID).get("decisions", {}).get("resolution", "")) == "fort_fallen")
	_check(bool(journal.world_flags.get("northwatch_taken_by_greenskins", false)))
	_check(is_equal_approx(journal.faction_standing("orc_raiders"), 15.0))
	_check(is_equal_approx(journal.region_stat_value("aldervale", "security"), security_before - 15.0))
	var repeated := LOCAL_DIALOGUE.resolve_greenskin_spy_siege_outcome(simulation, "fort_fallen")
	_check(bool(repeated.get("ok", false)) and not bool(repeated.get("applied", true)), "Northwatch capture consequences are idempotent.")
	simulation.free()


