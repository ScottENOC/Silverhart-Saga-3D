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
	var wren := CharacterState.new("wren_talbot", "Wren Talbot", Vector2i(1, 0))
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
	var intro: Dictionary = started.get("dialogue", {})
	_check(_has_choice(intro, "wren_crown_intro_record") and _has_choice(intro, "wren_crown_intro_agency"), "Both source-authored opening responses are offered")
	COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id":"wren_crown_intro_record"})
	var archivist := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "crown_archivist_merra_vale")
	_check(_has_choice(archivist, "wren_crown_index_found"), "Merra Vale exposes the Crown Transport index")
	var index := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"wren_crown_index_found"})
	_check(bool(index.get("ok", false)), "The Central Discretion index clue is recorded")
	var queen := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "silverhart_queen")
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
		var before_xp: int = simulation.get_character("player").experience
		var relationships = RUNTIME_STORE.relationship_state_for(simulation)
		var before_relationship: Dictionary = relationships.snapshot("wren_talbot")
		var result: Dictionary = CROWN.resolve_choice(simulation, {"id":"wren_crown_resolve_" + outcome})
		_check(bool(result.get("quest_completed", false)), "%s completes the chapter" % outcome)
		_check(simulation.get_character("player").experience == before_xp + 350, "%s grants 350 XP" % outcome)
		var final_state: Dictionary = simulation.campaign_journal.quest_state(QUEST_ID)
		_check(String(final_state.get("resolution", "")) == outcome, "%s is persisted as the requested resolution" % outcome)
		_check(not String(final_state.get("effective_resolution", "")).is_empty(), "%s records its effective resolution" % outcome)
		_check(String(final_state.get("status", "")) == "completed", "%s completes the campaign journal quest" % outcome)
		var after_relationship: Dictionary = relationships.snapshot("wren_talbot")
		var expected_affinity := {
			"public_inquiry":{"friendship":6,"romantic_bond":3},
			"restore_names":{"friendship":7,"romantic_bond":3},
			"wren_decides":{"friendship":8,"romantic_bond":4},
			"bury_for_stability":{"friendship":-8,"romantic_bond":-6}
		}
		for axis in expected_affinity[outcome]:
			var before_value := float(before_relationship.get(axis, 0.0))
			var expected_value := maxf(0.0, before_value + float(expected_affinity[outcome][axis]))
			_check(is_equal_approx(float(after_relationship.get(axis, 0.0)), expected_value), "%s applies the source %s affinity within the relationship system's 0..100 bounds" % [outcome, axis])
		if outcome == "wren_decides":
			_check(String(final_state.get("wrenDecision", "")) == String(final_state.get("effective_resolution", "")), "Wren's delegated decision records its effective resolution")
		_check(bool(final_state.get("parents_officially_restored", false)) == (outcome != "bury_for_stability"), "%s preserves the official-name outcome" % outcome)
		simulation.free()
