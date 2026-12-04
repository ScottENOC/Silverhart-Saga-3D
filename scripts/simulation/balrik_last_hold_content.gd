class_name BalrikLastHoldContent
extends RefCounted
## Source-backed port of King Balrik's "The Last Hold" decision.
## The existing multi-story world owns the warning object and stair; this
## module owns the prerequisite, counsel, decisions and persistent policy.

const QUEST_ID := "balrik_last_hold"
const PREREQUISITE_ID := "deepholds_infestation"
const WARNING_FLAG := "campaign2_sunken_deep_warning_read"
const POLICY_FLAG := "campaign2_sunken_deep_policy"
const OBJECTIVE_ID := "warning_reported"
const KING_ID := "dwarf_king"
const THRAIN_ID := "deepholds_runesmith"
const MIRABEL_ID := "mirabel_quill"
const RELATIONSHIPS := preload("res://scripts/simulation/persistent_character_relationship_store.gd")
const COMPANION_RUNTIME := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

const RESOLUTIONS := {
	"seal_below": {
		"label": "Re-seal the Sunken Deep. Kragmoor has survived by knowing what not to risk.",
		"world": {"mode": "sealed", "survey": false, "extraction": false, "warded_threshold": true},
		"balrik": {"familiarity": 3, "trust": 7, "friendship": 4},
		"thrain": {"trust": 3, "friendship": 2},
		"text": "Balrik nods once. “Then we keep the hold we have instead of gambling it against a hole our dead were frightened enough to wall shut.” He looks toward the lower stairs. “I do not call that cowardice. Kragmoor has buried too many places that called caution cowardice.”"
	},
	"survey_only": {
		"label": "Authorise a small survey, with no extraction and written stopping conditions.",
		"world": {"mode": "survey", "survey": true, "extraction": false, "warded_threshold": true},
		"balrik": {"familiarity": 4, "trust": 10, "friendship": 6},
		"thrain": {"trust": 6, "friendship": 4},
		"text": "Balrik considers it for a long moment. “Three surveyors. Thrain chooses them. They map, test the wards, and bring nothing back merely because it shines.” A faint smile touches his beard. “That sounds almost disappointingly sensible. Good. Sensible kingdoms tend to outlive exciting ones.”"
	},
	"bounded_reclamation": {
		"label": "Survey it, reinforce the safe upper gallery, and reclaim only what lies this side of the old wards.",
		"world": {"mode": "bounded_reclamation", "survey": true, "extraction": true, "extraction_limit": "upper_safe_seam_only", "warded_threshold": true},
		"balrik": {"familiarity": 4, "trust": 7, "friendship": 4},
		"thrain": {"trust": 8, "friendship": 5},
		"text": "Balrik drums his fingers on the table. “Survey first. Reinforce the upper gallery. If Thrain marks a seam this side of the old ward as safe, we work that seam and not one pace farther.” He meets your eye. “Reclaiming is not the same as forgetting. If it becomes the same, I close the stair myself.”"
	}
}


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "The Last Hold",
		"giver": "King Balrik Deepholm",
		"description": "Show King Balrik the warning carved below Kragmoor and decide what the Deepholds should do with the reopened Sunken Deep.",
		"prerequisites": [PREREQUISITE_ID],
		"objectives": [
			{"id": OBJECTIVE_ID, "description": "Report the old warning from the Sunken Deep to King Balrik.", "target": 1.0, "required": true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func can_start(journal: CampaignJournal) -> bool:
	return (
		journal != null
		and String(journal.quest_state(PREREQUISITE_ID).get("status", "")) == "completed"
		and journal.world_flags.get(WARNING_FLAG, false) == true
	)


static func record_warning_read(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	simulation.campaign_journal.set_world_flag(WARNING_FLAG, true)
	return {"ok": true, "warning_read": true, "quest_unlocked": can_start(simulation.campaign_journal)}


static func start_quest(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	if not can_start(journal):
		return {"ok": false, "reason": "prerequisite_or_warning_incomplete"}
	var existing := journal.quest_state(QUEST_ID)
	if String(existing.get("status", "")) == "active":
		return {"ok": true, "already_started": true, "quest_id": QUEST_ID}
	if String(existing.get("status", "")) == "completed":
		return {"ok": false, "reason": "already_completed"}
	var registered := register_definition(journal)
	if not registered.get("ok", false) == true:
		return registered
	var started := journal.start_quest(QUEST_ID)
	if not started.get("ok", false) == true:
		return started
	var progress := journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	if not progress.get("ok", false) == true:
		return progress
	_record_npc_event(simulation, "balrik_deepholm", "last_hold:warning_reported", {"familiarity": 3, "trust": 4, "friendship": 2})
	return {"ok": true, "quest_started": true, "quest_id": QUEST_ID}


static func note_thrain_counsel(simulation: WorldSimulation) -> Dictionary:
	if not _is_active(simulation):
		return {"ok": false, "reason": "quest_not_active"}
	var journal := simulation.campaign_journal
	var state := journal.quest_state(QUEST_ID)
	if state.get("decisions", {}).get("thrain_counsel_heard", false) == true:
		return {"ok": true, "already_recorded": true}
	var result := journal.record_decision(QUEST_ID, "thrain_counsel_heard", "Thrain Emberhand")
	if result.get("ok", false) == true:
		_record_npc_event(simulation, "thrain_emberhand", "last_hold:asked_for_counsel", {"familiarity": 2, "trust": 3, "friendship": 2})
	return result


static func note_mirabel_counsel(simulation: WorldSimulation) -> Dictionary:
	if not _is_active(simulation):
		return {"ok": false, "reason": "quest_not_active"}
	if not _mirabel_is_present(simulation):
		return {"ok": false, "reason": "mirabel_not_in_party"}
	var journal := simulation.campaign_journal
	var state := journal.quest_state(QUEST_ID)
	if state.get("decisions", {}).get("mirabel_counsel_heard", false) == true:
		return {"ok": true, "already_recorded": true}
	var result := journal.record_decision(QUEST_ID, "mirabel_counsel_heard", "Mirabel Quill")
	if result.get("ok", false) == true:
		var relationships := COMPANION_RUNTIME.relationship_state_for(simulation)
		if relationships != null:
			relationships.note_conversation(MIRABEL_ID, "mirabel:balrik_last_hold", 2.0)
	return result


static func can_resolve(simulation: WorldSimulation) -> bool:
	return _is_active(simulation)


static func resolve(simulation: WorldSimulation, resolution_id: String) -> Dictionary:
	if not can_resolve(simulation):
		return {"ok": false, "reason": "quest_not_active"}
	if not RESOLUTIONS.has(resolution_id):
		return {"ok": false, "reason": "unknown_resolution"}
	var journal := simulation.campaign_journal
	var spec: Dictionary = RESOLUTIONS[resolution_id]
	var decision := journal.record_decision(QUEST_ID, "resolution", resolution_id)
	if not decision.get("ok", false) == true:
		return decision
	var completed := journal.complete_quest(QUEST_ID)
	if not completed.get("ok", false) == true:
		return completed
	var policy: Dictionary = spec.get("world", {}).duplicate(true)
	policy["resolution"] = resolution_id
	policy["decided_at"] = simulation.clock.world_seconds
	journal.set_world_flag(POLICY_FLAG, policy)
	_record_npc_event(simulation, "balrik_deepholm", "last_hold:resolution:%s" % resolution_id, spec.get("balrik", {}))
	_record_npc_event(simulation, "thrain_emberhand", "last_hold:resolution:%s" % resolution_id, spec.get("thrain", {}))
	return {
		"ok": true,
		"quest_completed": true,
		"quest_id": QUEST_ID,
		"resolution": resolution_id,
		"world_effects": {POLICY_FLAG: policy},
		"text": String(spec.get("text", "")),
		"status_message": "Quest complete: The Last Hold."
	}


static func dialogue_for_warning() -> Dictionary:
	return _dialogue("Old Dwarven Warning", "The inscription is older than Kragmoor’s surviving records. Its warning is blunt: “We dug too greedily, and too deep.”", [
		{"id": "balrik_last_hold_read_warning", "label": "Copy the warning and remember it."},
		{"id": "conversation_end", "label": "Leave the inscription alone."}
	])


static func dialogue_for_king(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	if status.is_empty():
		if can_start(journal):
			return _dialogue("King Balrik Deepholm", "Balrik reads the rubbing without moving for several breaths. “That phrasing is older than my crown. We kept the lesson and lost the place it came from.” He sets the page flat. “The northern halls went quiet one by one while every king swore his own disaster was temporary. Kragmoor is what remained.”\n\nHe looks toward the lower levels. “I will not seal it from reflex, and I will not open it from pride. Tell me what you think we should actually do.”", [
				{"id": "balrik_last_hold_report", "label": "Show him the warning and discuss Kragmoor’s future."}
			])
		return {}
	if status == "active":
		var choices: Array[Dictionary] = []
		if _mirabel_is_present(simulation) and not state.get("decisions", {}).get("mirabel_counsel_heard", false) == true:
			choices.append({"id": "balrik_last_hold_mirabel_counsel", "label": "[Mirabel] Ask how she would approach the old warning."})
		for resolution_id in RESOLUTIONS:
			var spec: Dictionary = RESOLUTIONS[resolution_id]
			choices.append({"id": "balrik_last_hold_resolve:" + resolution_id, "label": String(spec.get("label", resolution_id))})
		var counsel := PackedStringArray()
		if state.get("decisions", {}).get("thrain_counsel_heard", false) == true:
			counsel.append("Thrain’s caution is part of the discussion.")
		if state.get("decisions", {}).get("mirabel_counsel_heard", false) == true:
			counsel.append("Mirabel’s assessment is part of the discussion.")
		var suffix := "\n\n" + " ".join(counsel) if not counsel.is_empty() else ""
		return _dialogue("King Balrik Deepholm", "Balrik has the warning rubbing beside the mine plans. “Keeping one hold alive is not the same as never opening another door. But I want a policy I can explain to the grandchildren of the folk I send below.”" + suffix, choices)
	if status == "completed":
		var relationships := RELATIONSHIPS.state_for(simulation)
		var relation := relationships.snapshot("balrik_deepholm") if relationships != null else {}
		if int(relation.get("familiarity", 0)) >= 8:
			var line := "Balrik’s expression closes. “A king can explain a policy without opening every old wound that made it necessary. For now, the policy is enough.”"
			if int(relation.get("trust", 0)) >= 16:
				line = "“When I say Kragmoor is the last hold, that is not a boast.” Balrik looks past you toward the mountain wall. “The northern halls did not all fall in glorious battles. Some emptied. Some starved. Some made one clever gamble too many. We took their survivors in and learned to count survival as an achievement.”"
			elif int(relation.get("friendship", 0)) >= 12:
				line = "Balrik is quiet before he answers. “There are old maps in the vault with three dwarven crowns stamped across them. Children look at them and think they are history. I look at them and remember people arriving at Kragmoor with everything they owned tied to their backs.” He gives a small, humourless smile. “So yes. I am suspicious of grand recoveries. I am also tired of teaching our young that survival is the only future they are allowed to imagine.”"
			return _dialogue("King Balrik Deepholm", line, [{"id": "conversation_end", "label": "That makes the choice clearer."}])
	return {}


static func dialogue_for_thrain(simulation: WorldSimulation) -> Dictionary:
	if not _is_active(simulation):
		return {}
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	if state.get("decisions", {}).get("thrain_counsel_heard", false) == true:
		return _dialogue("Thrain Emberhand", "Thrain nods toward the rubbing. “I have said my piece. Three careful folk, not thirty hungry ones. Measure. Ward. Stop when the mountain tells you to stop.”", [{"id": "conversation_end", "label": "Understood."}])
	return _dialogue("Thrain Emberhand", "Thrain turns the warning over in silence before answering. “A smith who never tests a seam becomes a museum keeper. A miner who ignores a warning becomes a memorial.” He taps the old transcription. “If Balrik asks me: send three careful folk, not thirty hungry ones. Measure. Ward. Stop the instant the mountain tells you to stop.”", [
		{"id": "balrik_last_hold_thrain_counsel", "label": "Carry that advice to King Balrik."}
	])


static func mirabel_counsel_text(simulation: WorldSimulation) -> String:
	var chain := COMPANION_RUNTIME.quest_chain_state_for(simulation)
	var arc: Dictionary = chain.arc_states.get(MIRABEL_ID, {}) if chain != null else {}
	var restraint := float(arc.get("restraint", 0.0))
	if restraint <= -45.0:
		return "Mirabel is almost offended by the idea of sealing the place unread. “Someone went to extraordinary trouble to warn the future, which rather implies they expected the future to be clever enough to understand the warning. Study it first. Otherwise we are preserving their fear more carefully than their knowledge.”"
	if restraint >= 15.0:
		return "Mirabel reads the warning twice. “Survey, but write the stopping conditions before anyone goes down. No extraction beyond the warded line, no improvising because a crystal looks valuable, and no pretending curiosity makes us immune to the people who carved this.”"
	return "Mirabel studies the copied runes. “A warning is evidence, not an argument for permanent ignorance. I would survey it properly before deciding whether it deserves another century behind a wall.”"


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if choice_id == "balrik_last_hold_read_warning":
		var recorded := record_warning_read(simulation)
		if not recorded.get("ok", false) == true:
			return {"handled": true, "ok": false, "reason": String(recorded.get("reason", "warning_read_failed"))}
		return {
			"handled": true,
			"ok": true,
			"status_message": "You copy the old warning. King Balrik should see it.",
			"dialogue": _dialogue("Old Dwarven Warning", "You copy the warning carefully. The old inscription is now something you can show King Balrik.", [{"id": "conversation_end", "label": "Continue."}])
		}
	if choice_id == "balrik_last_hold_report":
		var started := start_quest(simulation)
		if not started.get("ok", false) == true:
			return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
		return {"handled": true, "ok": true, "quest_started": true, "dialogue": dialogue_for_king(simulation)}
	if choice_id == "balrik_last_hold_thrain_counsel":
		var noted := note_thrain_counsel(simulation)
		if not noted.get("ok", false) == true:
			return {"handled": true, "ok": false, "reason": String(noted.get("reason", "counsel_failed"))}
		return {"handled": true, "ok": true, "dialogue": _dialogue("Thrain Emberhand", "Thrain nods. “Then make sure Balrik hears it as advice, not a command. It is his hold to answer for.”", [{"id": "conversation_end", "label": "I will."}])}
	if choice_id == "balrik_last_hold_mirabel_counsel":
		var noted := note_mirabel_counsel(simulation)
		if not noted.get("ok", false) == true:
			return {"handled": true, "ok": false, "reason": String(noted.get("reason", "counsel_failed"))}
		return {"handled": true, "ok": true, "dialogue": _dialogue("Mirabel Quill", mirabel_counsel_text(simulation), [{"id": "conversation_end", "label": "I’ll carry that to Balrik."}])}
	if choice_id.begins_with("balrik_last_hold_resolve:"):
		var resolution_id := choice_id.trim_prefix("balrik_last_hold_resolve:")
		var result := resolve(simulation, resolution_id)
		if not result.get("ok", false) == true:
			return {"handled": true, "ok": false, "reason": String(result.get("reason", "resolution_failed"))}
		return {
			"handled": true,
			"ok": true,
			"quest_completed": true,
			"world_effects": result.get("world_effects", {}),
			"status_message": String(result.get("status_message", "")),
			"dialogue": _dialogue("King Balrik Deepholm", String(result.get("text", "")), [{"id": "conversation_end", "label": "Then it is decided."}])
		}
	if choice_id == "balrik_last_hold_memory":
		return {"handled": true, "ok": true, "dialogue": dialogue_for_king(simulation)}
	return {"handled": false}


static func _mirabel_is_present(simulation: WorldSimulation) -> bool:
	return simulation.is_party_member(MIRABEL_ID) or simulation.is_party_member("companion_mirabel_quill")


static func _is_active(simulation: WorldSimulation) -> bool:
	return simulation != null and simulation.campaign_journal != null and String(simulation.campaign_journal.quest_state(QUEST_ID).get("status", "")) == "active"


static func _record_npc_event(simulation: WorldSimulation, character_id: String, event_key: String, delta: Dictionary) -> void:
	if simulation == null:
		return
	var relationships := RELATIONSHIPS.state_for(simulation)
	if relationships != null:
		relationships.record_event(character_id, event_key, delta)


static func _dialogue(speaker: String, text: String, choices: Array[Dictionary]) -> Dictionary:
	return {"ok": true, "handled": true, "speaker": speaker, "text": text, "choices": choices.duplicate(true)}
