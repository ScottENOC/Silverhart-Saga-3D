extends SceneTree

const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const QUEST_REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_nix_dialogue_and_succession()
	_test_live_nix_dialogue_route()
	_test_nix_recruitment()
	_test_aldric_rescue_content()
	_test_live_aldric_captive_route()
	_test_grondle_trade_gate()
	_test_live_grondle_trade_route()
	_test_scout_note()
	if _failures > 0:
		push_error("%d goblin follow-up assertion(s) failed." % _failures)
		quit(1)
		return
	print("Skarn-tooth follow-up content tests passed.")
	quit(0)


func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_nix_dialogue_and_succession() -> void:
	var content := GoblinThreatFollowupContent.new()
	var opening := content.nix_greeting({})
	_check(str(opening.get("speaker", "")) == "Nix Sharpear")
	_check(str(opening.choices[0].get("id", "")) == "nix_ask_why")
	var explanation := content.nix_patron_response()
	_check(str(explanation.get("text", "")).contains("Somebody's paying close attention"))
	var identity := content.nix_patron_response("who")
	_check(str(identity.get("text", "")).contains("a lot more banners"))

	var assassination := content.nix_greeting({"chief_assassinated":true})
	_check(str(assassination.choices[0].get("id", "")) == "nix_resolve_succession")
	var journal := CampaignJournal.new()
	var succession := content.resolve_stealth_succession(journal)
	_check(bool(succession.get("ok", false)))
	_check(str(journal.quest_state("goblin_threat").get("decisions", {}).get("resolution", "")) == "stealth_succession")

	var alliance := content.nix_greeting({"quest_resolution":"goblin_alliance"})
	_check(str(alliance.choices[0].get("id", "")) == "nix_recruit")
	var recruited := content.nix_greeting({"quest_resolution":"goblin_alliance","nix_recruited":true})
	_check(str(recruited.choices[0].get("id", "")) == "nix_leave")
	var departed := content.nix_greeting({"quest_resolution":"goblin_diplomacy"})
	_check(str(departed.get("text", "")).contains("already gone"))


func _test_live_nix_dialogue_route() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i(0, 0))
	var nix := CharacterState.new("nix_sharpear", "Nix Sharpear", Vector2i(1, 0))
	nix.progression_mode = "npc"
	nix.side = "neutral"
	simulation.register_character(player)
	simulation.register_character(nix)
	_check(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)))

	var opening := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "nix_sharpear")
	_check(str(opening.get("choices", [])[0].get("id", "")) == "nix_ask_why")
	var explanation := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "nix_ask_why"})
	_check(str(explanation.get("dialogue", {}).get("text", "")).contains("Somebody's paying close attention"))
	var identity := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "nix_ask_who"})
	_check(str(identity.get("dialogue", {}).get("text", "")).contains("a lot more banners"))

	var blocked_succession := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "nix_resolve_succession"})
	_check(not bool(blocked_succession.get("ok", true)), "Nix cannot resolve the succession while Skarnub is alive")

	var journal := simulation.campaign_journal
	_check(bool(journal.start_quest("goblin_threat").get("ok", false)))
	_check(bool(journal.record_decision("goblin_threat", "resolution", "goblin_alliance").get("ok", false)))
	_check(bool(journal.set_objective_progress("goblin_threat", "resolved", 1.0).get("ok", false)))
	_check(bool(journal.complete_quest("goblin_threat").get("ok", false)))
	var alliance_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "nix_sharpear")
	_check(str(alliance_dialogue.get("choices", [])[0].get("id", "")) == "nix_recruit")
	var recruited := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "nix_recruit"})
	_check(bool(recruited.get("ok", false)), "Nix's alliance recruitment uses the shared companion recruitment path")
	_check(simulation.is_party_member("nix_sharpear"))
	_check(str(recruited.get("dialogue", {}).get("text", "")).contains("Good to have you with us"))
	var companion_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "nix_sharpear")
	_check(str(companion_dialogue.get("text", "")).contains("Good to have you with us"))
	simulation.free()


func _test_nix_recruitment() -> void:
	var content := GoblinThreatFollowupContent.new()
	var blocked := content.nix_recruitment({"quest_resolution":"goblin_diplomacy"})
	_check(not bool(blocked.get("ok", true)))
	_check(str(blocked.get("reason", "")) == "goblin_alliance_required")
	var result := content.nix_recruitment({"quest_resolution":"goblin_alliance"})
	_check(bool(result.get("ok", false)))
	var character: Dictionary = result.get("character", {})
	_check(str(character.get("race", "")) == "goblin", "Nix must retain the source goblin race")
	_check(str(character.get("progression", {}).get("race", "")) == "goblin", "Nix must use goblin racial progression")
	_check(float(character.get("height_scale", 1.0)) < 1.0)
	_check(float(character.get("build_scale", 1.0)) < 1.0)
	_check(character.get("progression", {}).get("class_levels", []) == ["rogue"])
	_check(result.get("character", {}).get("starts_in_party", false))


func _test_aldric_rescue_content() -> void:
	var content := GoblinThreatFollowupContent.new()
	var captive := content.aldric_captive_greeting({})
	_check(str(captive.get("text", "")) == GoblinThreatFollowupContent.ALDRIC_CAPTIVE_LINE)
	_check(str(captive.choices[0].get("id", "")) == "aldric_free")
	var rescued := content.aldric_captive_greeting({"aldric_recruited":true})
	_check(bool(rescued.get("already_rescued", false)))
	var profile := content.aldric_recruitment_profile()
	_check(str(profile.get("id", "")) == "companion_ser_aldric_thorne")
	_check(profile.get("progression", {}).get("class_levels", []) == ["fighter", "cleric"])
	_check(profile.get("progression", {}).get("skill_picks", []).has("learn_heal"))
	_check(profile.get("extra_inventory", []).has("wooden_shield"))


func _test_grondle_trade_gate() -> void:
	var content := GoblinThreatFollowupContent.new()
	var closed := content.grondle_greeting({"quest_resolution":"goblin_diplomacy"})
	_check(str(closed.get("text", "")) == "Nothing for you here, human.")
	var open := content.grondle_greeting({"quest_resolution":"goblin_alliance"})
	_check(str(open.get("speaker", "")) == "Grondle")
	_check(str(open.choices[0].get("kind", "")) == "open_shop")
	_check(open.choices[0].get("item_ids", []).has("potion_health"))


func _test_live_aldric_captive_route() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i(0, 0))
	var aldric := CharacterState.new("companion_ser_aldric_thorne", "Ser Aldric Thorne", Vector2i(204, 22))
	aldric.race = "human"
	aldric.side = "neutral"
	aldric.progression_mode = "npc"
	simulation.register_character(player)
	simulation.register_character(aldric)
	_check(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)))
	var captive := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "ser_aldric_captive")
	_check(str(captive.get("speaker", "")) == "Ser Aldric Thorne")
	_check(str(captive.get("choices", [])[0].get("id", "")) == "aldric_free")
	var freed := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "aldric_free"})
	_check(bool(freed.get("ok", false)), "Freeing Aldric must complete the rescue and recruit him through the shared party path")
	_check(bool(freed.get("quest_completed", false)))
	_check(str(simulation.campaign_journal.quest_state("aldric_rescue").get("status", "")) == "completed")
	_check(simulation.is_party_member("companion_ser_aldric_thorne"))
	var companion_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "ser_aldric_captive")
	_check(str(companion_dialogue.get("text", "")).contains("Good to have you with us"))
	simulation.free()


func _test_live_grondle_trade_route() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i(0, 0))
	var grondle := CharacterState.new("grondle", "Grondle", Vector2i(202, 25))
	simulation.register_character(player)
	simulation.register_character(grondle)
	_check(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)))
	var locked := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "goblin_trader")
	_check(str(locked.get("text", "")) == "Nothing for you here, human.")
	var journal := simulation.campaign_journal
	_check(bool(journal.start_quest("goblin_threat").get("ok", false)))
	_check(bool(journal.record_decision("goblin_threat", "resolution", "goblin_alliance").get("ok", false)))
	_check(bool(journal.set_objective_progress("goblin_threat", "resolved", 1.0).get("ok", false)))
	_check(bool(journal.complete_quest("goblin_threat").get("ok", false)))
	var unlocked := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "grondle")
	_check(str(unlocked.get("speaker", "")) == "Grondle")
	_check(str(unlocked.get("choices", [])[0].get("kind", "")) == "open_shop")
	var shop := LOCAL_DIALOGUE.resolve_choice(simulation, unlocked.get("choices", [])[0])
	_check(bool(shop.get("open_merchant", false)))
	_check(str(shop.get("merchant_id", "")) == "grondle")
	_check(shop.get("item_ids", []).has("potion_health"), "Grondle's alliance-gated stock must reach the merchant action")
	simulation.free()


func _test_scout_note() -> void:
	var content := GoblinThreatFollowupContent.new()
	var first := content.read_scout_note({})
	_check(not bool(first.get("already_read", true)))
	_check(int(first.get("effects", {}).get("region_security", {}).get("hollowmere", 0)) == -3)
	_check(bool(first.get("effects", {}).get("set_world_flag", {}).get("goblin_scout_note_read", false)))
	var repeated := content.read_scout_note({"goblin_scout_note_read":true})
	_check(bool(repeated.get("already_read", false)))
	_check(repeated.get("effects", {}).is_empty())
