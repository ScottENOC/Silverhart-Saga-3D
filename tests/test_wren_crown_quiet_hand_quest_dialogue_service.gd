extends SceneTree

const CROWN = preload("res://scripts/simulation/wren_crown_quiet_hand_quest_dialogue_service.gd")
const COMPANION_DIALOGUE = preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const QUEST_ID := "wren_crown_quiet_hand"

var _failures := 0


func _initialize() -> void:
	_test_gate_and_story_route()
	_test_all_resolutions()
	if _failures > 0:
		push_error("%d Wren Crown Quiet Hand assertion(s) failed." % _failures)
		quit(1)
		return
	print("Wren Crown Quiet Hand quest dialogue tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _new_simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var wren := CharacterState.new("wren_talbot", "Wren Talbot")
	wren.class_levels["fighter"] = 1
	simulation.register_character(wren)
	var recruited := simulation.recruit_companion(wren.id)
	_check(bool(recruited.get("ok", false)), "Wren is registered as a party companion")
	RUNTIME_STORE.register_quest_definitions(simulation)
	simulation.campaign_journal.quests["wren_price_of_silence"] = {
		"status":"completed",
		"stage":"silverhart_lead",
		"chapter_stage":"completed",
		"completed_at":0.0
	}
	return simulation


func _has_choice(payload: Dictionary, choice_id: String) -> bool:
	for item in payload.get("choices", []):
		if item is Dictionary and String(item.get("id", "")) == choice_id:
			return true
	return false


func _test_gate_and_story_route() -> void:
	var simulation := _new_simulation()
	var menu := COMPANION_DIALOGUE.conversation_for_companion(simulation, "wren_talbot")
	_check(_has_choice(menu, "wren_crown_start"), "Wren offers the third chapter after the Silverhart lead")
	var started := COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_crown_start"})
	_check(bool(started.get("ok", false)), "The Crown's Quiet Hand starts through Wren's companion conversation")
	_check(String(simulation.campaign_journal.quest_state(QUEST_ID).get("status", "")) == "active", "The chapter is persisted as active")
	var intro := started.get("dialogue", {})
	_check(_has_choice(intro, "wren_crown_intro_record") and _has_choice(intro, "wren_crown_intro_agency"), "Both source-authored opening responses are offered")
	COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_crown_intro_record"})
	var archivist := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "crown_archivist_merra_vale")
	_check(_has_choice(archivist, "wren_crown_index_found"), "Merra Vale exposes the Crown Transport index")
	var index := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_crown_index_found"})
	_check(bool(index.get("ok", false)), "The Central Discretion index clue is recorded")
	var queen := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "queen_seraphine_corrin")
	_check(_has_choice(queen, "wren_crown_royal_access"), "Queen Seraphine is routed to the sealed-docket authorisation")
	var access := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_crown_royal_access"})
	_check(bool(access.get("ok", false)), "The Queen's access authorisation is recorded")
	var docket := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "crown_archivist_merra_vale")
	_check(String(docket.get("text", "")).contains("Elspeth Vane"), "The opened docket names its comptroller")
	LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_crown_docket_opened"})
	var vane := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "elspeth_vane")
	_check(_has_choice(vane, "wren_crown_vane_accuse") and _has_choice(vane, "wren_crown_vane_regret"), "Vane offers both source-authored confrontation approaches")
	var confession := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_crown_vane_accuse"})
	_check(String(confession.get("dialogue", {}).get("text", "")).contains("I knew after they were dead"), "Vane's confession preserves the distinction between ordering and covering up the murders")
	_check(_has_choice(confession.get("dialogue", {}), "wren_crown_vane_accuse_ack"), "The confession acknowledgement continues to Wren's reckoning")
	var wren_menu := COMPANION_DIALOGUE.conversation_for_companion(simulation, "wren_talbot")
	_check(_has_choice(wren_menu, "wren_crown_hub"), "The active chapter remains available in Wren's conversation")
	var reckoning := COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_crown_hub"})
	_check(_has_choice(reckoning.get("dialogue", {}), "wren_crown_resolve_wren_decides"), "Wren's reckoning offers the companion-agency resolution")
	simulation.free()


func _test_all_resolutions() -> void:
	for outcome in ["public_inquiry", "restore_names", "wren_decides", "bury_for_stability"]:
		var simulation := _new_simulation()
		var started := CROWN.resolve_choice(simulation, {"id":"wren_crown_start"})
		_check(bool(started.get("ok", false)), "Resolution fixture starts for %s" % outcome)
		var q := simulation.campaign_journal.quest_state(QUEST_ID)
		q["clues"] = {
			"office_index":{"found":true},
			"royal_access":{"found":true},
			"signed_docket":{"found":true},
			"suppression_order":{"found":true},
			"confession":{"found":true}
		}
		q["stage"] = "reckoning"
		simulation.campaign_journal.quests[QUEST_ID] = q
		var before_xp := simulation.get_character("player").experience
		var result := CROWN.resolve_choice(simulation, {"id":"wren_crown_resolve_" + outcome})
		_check(bool(result.get("quest_completed", false)), "%s completes the chapter" % outcome)
		_check(simulation.get_character("player").experience == before_xp + 350, "%s grants 350 XP" % outcome)
		_check(String(simulation.campaign_journal.quest_state(QUEST_ID).get("resolution", "")) == outcome, "%s is persisted as the requested resolution" % outcome)
		_check(String(simulation.campaign_journal.quest_state(QUEST_ID).get("effective_resolution", "")).is_empty() == false, "%s records its effective resolution" % outcome)
		_check(simulation.campaign_journal.quest_state(QUEST_ID).get("status", "") == "completed", "%s completes the campaign journal quest" % outcome)
		simulation.free()
