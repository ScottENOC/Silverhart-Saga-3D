class_name AldricMeasureOfOathQuestDialogueService
extends RefCounted
## Source-backed second chapter of Aldric's personal quest. The Broken Vigil
## must be completed first; CampaignJournal owns all durable quest decisions.

const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const DECISION_ANTICIPATION := preload("res://scripts/simulation/companion_decision_anticipation_service.gd")
const QUEST_ID := "aldric_measure_of_oath"
const PREVIOUS_ID := "aldric_broken_vigil"
const COMPANION_ID := "ser_aldric_thorne"
const COMPANION_NAME := "Ser Aldric Thorne"
const PRECEPTOR_IDS: Array[String] = ["preceptor_garran_vey", "preceptor_garran_vey_human_male"]
const ADEL_RAM_IDS: Array[String] = ["high_cleric_adelram", "high_cleric_adelram_human_male"]
const REQUIRED_CLUES := 4
const XP_REWARD := 300

const CLUES := {
	"hospice_need": {
		"label": "Saint Orra's Hospice genuinely needs a warden",
		"text": "Border fighting has left Saint Orra's road hospice short of experienced healers and protectors. The Order is not punishing Aldric or trying to remove him from the party; it wants a proven fighter-cleric to take permanent charge.",
		"actor": "Preceptor Garran Vey"
	},
	"obedience_vow": {
		"label": "Aldric really did promise to serve where the Order sends him",
		"text": "Aldric's initiation vow includes obedience to lawful assignments of the Silver Vigil. The summons is within the ordinary meaning of the promise he made.",
		"actor": "Preceptor Garran Vey"
	},
	"adelram_counsel": {
		"label": "A vow can be amended openly without pretending it never mattered",
		"text": "High Cleric Adelram distinguishes breaking a promise for convenience from asking the other party to amend or release it. A vow can remain morally serious without becoming permanent ownership of the person who made it.",
		"actor": "High Cleric Adelram"
	},
	"service_options": {
		"label": "The hospice needs continuity more than Aldric specifically",
		"text": "Garran admits the practical need can be met by a bounded rotation plus training local healers. Permanent wardenship is the Order's preferred answer, not the only answer consistent with the hospice's needs.",
		"actor": "Preceptor Garran Vey"
	}
}

const RESOLUTIONS := {
	"literal_return": {
		"label": "Keep the vow as you made it, and take the hospice when the present crisis is over.",
		"relationship": {"approval": 5, "trust": 3, "familiarity": 4, "friendship": 3, "romantic_bond": 1},
		"arc": {"discernment": -12, "shared_burden": -8},
		"reason": "affirmed Aldric's original obedience vow in its most literal form",
		"line": "Aldric nods. “Then I will take the hospice when the border crisis is over. I made that promise freely. I should not pretend it means nothing because keeping it has become difficult.”"
	},
	"bounded_service": {
		"label": "Keep the duty, but take a rotation and train people who can share it.",
		"relationship": {"approval": 9, "trust": 11, "familiarity": 5, "friendship": 7, "romantic_bond": 3},
		"arc": {"discernment": 18, "shared_burden": 20},
		"reason": "helped Aldric keep the purpose of his vow while openly sharing and reshaping the burden",
		"line": "Aldric accepts a fixed hospice rotation and agrees to train local healers and guards. “The work still matters. It does not follow that one person must carry all of it.”"
	},
	"formal_release": {
		"label": "Ask openly to be released from the assignment clause, while keeping the vows that still belong to you.",
		"relationship": {"approval": 4, "trust": 10, "familiarity": 6, "friendship": 6, "romantic_bond": 3},
		"arc": {"discernment": 22, "shared_burden": 8},
		"reason": "supported Aldric in openly seeking release from an obedience promise whose context had changed",
		"line": "Aldric petitions for release from the Vigil's assignment-obedience clause. The Order grants it. His broader vows of faith and service remain his own."
	},
	"aldric_decides": {
		"label": "It is your vow. Decide what keeping it means; I will not choose for you.",
		"relationship": {"approval": 7, "trust": 13, "familiarity": 6, "friendship": 8, "romantic_bond": 4},
		"arc": {"discernment": 8, "shared_burden": 12},
		"reason": "refused to turn Aldric's vow into another decision made for him",
		"line": "Aldric takes the letter away to consider it. “I know what I promised. I am finally learning that I must also decide what that promise asks of me now.”"
	},
	"walk_away": {
		"label": "Just refuse. You owe the Order nothing after everything you've been through.",
		"relationship": {"approval": -12, "trust": -10, "familiarity": 4, "friendship": -7, "romantic_bond": -5},
		"arc": {"discernment": -6, "shared_burden": -6},
		"reason": "urged Aldric to ignore a real promise without release, amendment, or honest accounting",
		"line": "Aldric refuses the summons without asking release or amendment. He remains with the party, but the unresolved promise sits badly with him."
	}
}


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "The Measure of an Oath",
		"giver": COMPANION_NAME,
		"description": "The Silver Vigil has summoned Aldric to take permanent charge of Saint Orra's Hospice. Hear the Order's claim and decide what his old obedience vow requires now.",
		"prerequisites": [PREVIOUS_ID],
		"objectives": [
			{"id": "understand_the_vow", "description": "Understand the hospice's need, Aldric's vow and the honest alternatives.", "target": float(REQUIRED_CLUES), "required": true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func can_start(simulation: WorldSimulation) -> bool:
	if simulation == null or simulation.campaign_journal == null:
		return false
	if not simulation.is_party_member(COMPANION_ID) and not simulation.is_party_member("companion_" + COMPANION_ID):
		return false
	return String(simulation.campaign_journal.quest_state(PREVIOUS_ID).get("status", "")) == "completed"


static func start_quest(journal: CampaignJournal, aldric_in_party: bool) -> Dictionary:
	if journal == null or not aldric_in_party or String(journal.quest_state(PREVIOUS_ID).get("status", "")) != "completed":
		return {"ok": false, "reason": "aldric_or_previous_quest_missing"}
	var registered := register_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	if not journal.quest_state(QUEST_ID).is_empty():
		return {"ok": true, "already_started": true}
	var started := journal.start_quest(QUEST_ID)
	if bool(started.get("ok", false)):
		_ensure_arc(journal)
	return started


static func add_clue(journal: CampaignJournal, clue_id: String, source: String = "") -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if not CLUES.has(clue_id):
		return {"ok": false, "reason": "unknown_clue"}
	var state := journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	var decisions: Dictionary = state.get("decisions", {})
	var decision_id := "clue_" + clue_id
	if decisions.has(decision_id):
		return {"ok": true, "already_found": true, "clue_id": clue_id}
	var recorded := journal.record_decision(QUEST_ID, decision_id, source if not source.is_empty() else String(CLUES[clue_id].actor))
	if not bool(recorded.get("ok", false)):
		return recorded
	var count := _clue_count(journal)
	var progress := journal.set_objective_progress(QUEST_ID, "understand_the_vow", float(count))
	if not bool(progress.get("ok", false)):
		return progress
	return {"ok": true, "clue_id": clue_id, "clue_count": count, "ready_to_resolve": count >= REQUIRED_CLUES}


static func has_clue(journal: CampaignJournal, clue_id: String) -> bool:
	if journal == null:
		return false
	return journal.quest_state(QUEST_ID).get("decisions", {}).has("clue_" + clue_id)


static func ready_to_resolve(journal: CampaignJournal) -> bool:
	return _clue_count(journal) >= REQUIRED_CLUES


static func dialogue_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or companion_id.trim_prefix("companion_") != COMPANION_ID:
		return {}
	if not simulation.is_party_member(COMPANION_ID) and not simulation.is_party_member("companion_" + COMPANION_ID):
		return {}
	var journal := simulation.campaign_journal
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	if status == "completed":
		return _completed_dialogue(state)
	if status.is_empty():
		if not can_start(simulation):
			return {}
		return {
			"body": "Aldric holds out a letter with the seal already broken. “The Silver Vigil has summoned me to Saint Orra's Hospice. Permanent wardenship.” He rubs his thumb across the Order's mark. “It is not punishment. The border war emptied two posts and the road is worse than it was. When I took the Vigil's vows, I promised to serve where lawfully sent. I meant it.”",
			"choices": [
				{"id": "aldric_measure_of_oath_start", "label": "Then we hear the Order out before deciding what the promise requires."},
				{"id": "aldric_measure_of_oath_start_agency", "label": "Whatever you choose, it should be your choice rather than mine or theirs."}
			]
		}
	var count := _clue_count(journal)
	var body := "The Silver Vigil's summons is not a simple demand. Evidence gathered: %d/%d." % [count, REQUIRED_CLUES]
	for clue_id in CLUES:
		if has_clue(journal, clue_id):
			body += "\n\n" + String(CLUES[clue_id].label) + "."
	if not has_clue(journal, "hospice_need") or not has_clue(journal, "obedience_vow") or not has_clue(journal, "service_options"):
		body += "\n\nPreceptor Garran Vey at the Grand Cathedral can explain the summons and the hospice's needs."
	if has_clue(journal, "obedience_vow") and not has_clue(journal, "adelram_counsel"):
		body += "\n\nHigh Cleric Adelram can explain how a serious vow may be amended openly."
	var choices: Array[Dictionary] = [{"id": "aldric_measure_of_oath_continue", "label": "Review the summons with Aldric."}]
	if ready_to_resolve(journal):
		body += "\n\nAldric reads the summons again. “The hospice needs help. I did make the vow. Garran has offered an honest way to change it. So now I cannot hide behind being wronged. I have to decide what I actually meant.”"
		choices.clear()
		for resolution_id in RESOLUTIONS:
			choices.append({"id": "aldric_measure_of_oath_resolve", "resolution_id": resolution_id, "label": String(RESOLUTIONS[resolution_id].label)})
		choices.append({"id":"aldric_measure_of_oath_review_menu","label":"Consider what the others may think of each choice."})
	return {"body": body, "choices": choices}


static func consult_for_actor(simulation: WorldSimulation, actor_id: String, actor_name: String = "") -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return {}
	var actor_key := actor_id.strip_edges().to_lower()
	var name_key := actor_name.strip_edges().to_lower()
	if actor_key in PRECEPTOR_IDS or name_key == "preceptor garran vey":
		var first := add_clue(journal, "hospice_need", "Preceptor Garran Vey")
		var second := add_clue(journal, "obedience_vow", "Preceptor Garran Vey")
		var third := add_clue(journal, "service_options", "Preceptor Garran Vey — staffing discussion")
		if not bool(first.get("ok", false)) or not bool(second.get("ok", false)) or not bool(third.get("ok", false)):
			return {}
		return {
			"ok": true,
			"actor": "Preceptor Garran Vey",
			"text": "Garran Vey greets Aldric with genuine warmth. “Saint Orra's has lost its senior healer to the Northwatch levy and its warden to a fever. Caravans still come. Wounded still come. Bandits know exactly how thin the road is.” Aldric asks whether the Order invokes his obedience vow. “I do,” Garran says. “Not as a threat. As a promise you made to go where the Vigil most needs you.”\n\nAsked whether the hospice needs Aldric specifically, Garran considers the question. “A permanent warden is cleanest. It is not the only way. Aldric could serve a fixed rotation while training two local healers and a road sergeant. If he believes his life has moved beyond ordinary assignment, he can petition release from that part of the vow. Openly.”",
			"prompt": "So this is a choice, not a trap.",
			"clue_id": "hospice_need"
		}
	if actor_key in ADEL_RAM_IDS or name_key == "high cleric adelram":
		if not has_clue(journal, "obedience_vow") or has_clue(journal, "adelram_counsel"):
			return {}
		var counsel := add_clue(journal, "adelram_counsel", "High Cleric Adelram")
		if not bool(counsel.get("ok", false)):
			return {}
		return {
			"ok": true,
			"actor": "High Cleric Adelram",
			"text": "Adelram listens without interrupting. “A vow is not serious because it is impossible to change. What makes the promise serious is that you do not quietly declare yourself free the moment it becomes inconvenient.” Aldric frowns. “So asking release is not breaking it?” Adelram answers: “It is asking the other party whether the form of your duty still serves the thing you promised yourself to. And asking others to share a burden is not the same as abandoning it.”",
			"prompt": "That is clearer than I expected from a priest.",
			"clue_id": "adelram_counsel"
		}
	return {}


static func resolve_dialogue_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	if not choice_id.begins_with("aldric_measure_of_oath_"):
		return {"handled": false}
	var journal := simulation.campaign_journal
	if choice_id == "aldric_measure_of_oath_start" or choice_id == "aldric_measure_of_oath_start_agency":
		var started := start_quest(journal, simulation.is_party_member(COMPANION_ID) or simulation.is_party_member("companion_" + COMPANION_ID))
		if not bool(started.get("ok", false)):
			return _failure("Aldric's previous chapter must be complete before the summons can be taken up.")
		var arc := _ensure_arc(journal)
		var relationship_delta := {"approval": 3, "trust": 4, "familiarity": 3, "friendship": 3, "romantic_bond": 1}
		if choice_id.ends_with("_agency"):
			relationship_delta = {"approval": 3, "trust": 6, "familiarity": 3, "friendship": 4, "romantic_bond": 2}
			arc["discernment"] = int(arc.get("discernment", -15)) + 3
			arc["shared_burden"] = int(arc.get("shared_burden", -20)) + 5
		else:
			arc["discernment"] = int(arc.get("discernment", -15)) + 4
			arc["shared_burden"] = int(arc.get("shared_burden", -20)) + 2
		journal.world_flags["aldric_character_arc"] = arc
		var relationships := RUNTIME_STORE.relationship_state_for(simulation)
		if relationships != null:
			relationships.adjust(COMPANION_ID, relationship_delta, "took Aldric's Silver Vigil summons seriously")
		return {"handled": true, "ok": true, "action": "show_companion_dialogue", "companion_id": COMPANION_ID, "status_message": "Companion quest added: The Measure of an Oath."}
	if choice_id == "aldric_measure_of_oath_continue":
		return {"handled": true, "ok": true, "dialogue": {"speaker": COMPANION_NAME, "text": "Aldric folds the summons carefully. “The Order's need is real. So is the promise I made. I need to hear both before I decide what I owe.”", "choices": [{"id": "continue", "label": "We'll hear them out.", "text": ""}]}}
	if choice_id == "aldric_measure_of_oath_review_menu":
		return {"handled":true,"ok":true,"dialogue":DECISION_ANTICIPATION.decision_review_menu(simulation, QUEST_ID, RESOLUTIONS.keys(), "aldric_measure_of_oath_review:", "aldric_measure_of_oath_review_back")}
	if choice_id.begins_with("aldric_measure_of_oath_review:"):
		var outcome := choice_id.trim_prefix("aldric_measure_of_oath_review:")
		return {"handled":true,"ok":true,"dialogue":DECISION_ANTICIPATION.decision_review(simulation, QUEST_ID, outcome, "aldric_measure_of_oath_review_back")}
	if choice_id == "aldric_measure_of_oath_review_back":
		var current := dialogue_for_companion(simulation, COMPANION_ID)
		return {"handled":true,"ok":true,"dialogue":{"speaker":COMPANION_NAME,"text":String(current.get("body","")),"choices":current.get("choices",[])}}
	if choice_id == "aldric_measure_of_oath_resolve":
		if not ready_to_resolve(journal):
			return _failure("We have not yet heard enough to decide what the vow requires.")
		var resolution_id := String(choice.get("resolution_id", ""))
		if not RESOLUTIONS.has(resolution_id):
			return _failure("That is not a valid resolution.")
		var state := journal.quest_state(QUEST_ID)
		var arc := _ensure_arc(journal)
		var effective := resolution_id
		if resolution_id == "aldric_decides":
			effective = "bounded_service" if int(arc.get("discernment", -15)) >= 0 or int(arc.get("shared_burden", -20)) >= 0 else "literal_return"
		var recorded := journal.record_decision(QUEST_ID, "resolution", resolution_id)
		if not bool(recorded.get("ok", false)):
			return _failure("The decision has already been recorded.")
		var completed := journal.complete_quest(QUEST_ID)
		if not bool(completed.get("ok", false)):
			return _failure("The quest could not be completed.")
		var spec: Dictionary = RESOLUTIONS[resolution_id]
		var deltas: Dictionary = spec.relationship.duplicate(true)
		arc["discernment"] = clampi(int(arc.get("discernment", -15)) + int(spec.arc.discernment), -100, 100)
		arc["shared_burden"] = clampi(int(arc.get("shared_burden", -20)) + int(spec.arc.shared_burden), -100, 100)
		journal.world_flags["aldric_character_arc"] = arc
		if effective == "literal_return":
			journal.world_flags["aldric_measure_future_wardenship"] = true
		elif effective == "bounded_service":
			journal.world_flags["aldric_measure_vow_amended"] = true
		elif effective == "formal_release":
			journal.world_flags["aldric_measure_formally_released"] = true
		else:
			journal.world_flags["aldric_measure_unresolved_breach"] = true
		var relationships := RUNTIME_STORE.relationship_state_for(simulation)
		if relationships != null:
			relationships.adjust(COMPANION_ID, deltas, String(spec.reason))
		var player := simulation.get_character(simulation.player_character_id)
		if player != null:
			player.experience += XP_REWARD
		return {"handled": true, "ok": true, "quest_completed": true, "dialogue": {"speaker": COMPANION_NAME, "text": String(spec.line) + "\n\nQuest complete: The Measure of an Oath. %d XP gained." % XP_REWARD, "choices": [{"id": "continue", "label": "Stay with him a moment.", "text": ""}]}}
	return {"handled": true, "ok": false, "reason": "unknown_aldric_measure_choice"}


static func _ensure_arc(journal: CampaignJournal) -> Dictionary:
	var arc: Dictionary = journal.world_flags.get("aldric_character_arc", {})
	if arc.is_empty():
		var previous_resolution := String(journal.quest_state(PREVIOUS_ID).get("decisions", {}).get("resolution", ""))
		var seeds := {
			"public_accountability": {"discernment": 10, "shared_burden": 5},
			"spare_patrol": {"discernment": 12, "shared_burden": 10},
			"private_closure": {"discernment": 5, "shared_burden": 3},
			"buried_for_money": {"discernment": -6, "shared_burden": -5}
		}
		var seed: Dictionary = seeds.get(previous_resolution, {"discernment": 0, "shared_burden": 0})
		arc = {"discernment": -15 + int(seed.discernment), "shared_burden": -20 + int(seed.shared_burden)}
	journal.world_flags["aldric_character_arc"] = arc
	return arc


static func _clue_count(journal: CampaignJournal) -> int:
	if journal == null:
		return 0
	var decisions: Dictionary = journal.quest_state(QUEST_ID).get("decisions", {})
	var count := 0
	for clue_id in CLUES:
		if decisions.has("clue_" + clue_id):
			count += 1
	return count


static func _completed_dialogue(state: Dictionary) -> Dictionary:
	var resolution := String(state.get("decisions", {}).get("resolution", ""))
	var lines := {
		"literal_return": "“I will take the hospice when the crisis is over. The vow still means something because I chose it.”",
		"bounded_service": "“We found a way to keep the duty without making it a sentence of permanent self-sacrifice.”",
		"formal_release": "“The Order released me from that clause. I am still a servant of the Vigil by choice, not because an old sentence owns me.”",
		"aldric_decides": "“I made the decision myself. That matters more than I expected.”",
		"walk_away": "“I refused without asking release. I know what that says about me. I will have to reckon with it.”"
	}
	return {"body": String(lines.get(resolution, "The summons has been answered.")), "choices": [{"id": "continue", "label": "Understood."}]}


static func _failure(message: String) -> Dictionary:
	return {"handled": true, "ok": false, "dialogue": {"speaker": COMPANION_NAME, "text": message, "choices": [{"id": "continue", "label": "Continue.", "text": ""}]}}
