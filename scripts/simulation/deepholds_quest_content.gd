class_name DeepholdsQuestContent
extends RefCounted
## Source-backed Kragmoor quest chain: What Nests Below and The Last Hold.
## The location registry owns the gated stair; this module owns quest state,
## authored dialogue, rewards and the policy selected for the Sunken Deep.

const INFESTATION_ID := "deepholds_infestation"
const LAST_HOLD_ID := "balrik_last_hold"
const KING_ID := "king_balrik_deepholm_dwarf_male"
const FOREMAN_ID := "deepholds_foreman"
const THRAIN_ID := "deepholds_runesmith"
const DWARVEN_FACTION_ID := "dwarven_kingdom"
const WARNING_FLAG := "campaign2_sunken_deep_warning_read"
const POLICY_FLAG := "campaign2_sunken_deep_policy"
const DEEP_CRYSTAL_INSTANCE_ID := "deepholds_infestation_deep_crystal"
const REWARD_EXPERIENCE := 200
const PERSISTENT_RELATIONSHIP_STORE = preload("res://scripts/simulation/persistent_character_relationship_store.gd")
const COMPANION_RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const BALRIK_RELATIONSHIP_ID := "balrik_deepholm"
const THRAIN_RELATIONSHIP_ID := "thrain_emberhand"
const MIRABEL_COMPANION_ID := "mirabel_quill"
const VERMIN_IDS: Array[String] = [
	"deepholds_spider_01",
	"deepholds_spider_02",
	"deepholds_broodmother"
]


static func infestation_definition() -> Dictionary:
	return {
		"id": INFESTATION_ID,
		"title": "What Nests Below",
		"giver": "King Balrik Deepholm",
		"description": "Clear whatever has nested in Kragmoor's lower tunnels.",
		"objectives": [{
			"id": "clear_deepholds_vermin",
			"description": "Defeat the cave spiders and their broodmother in the lower tunnels.",
			"target": 1.0,
			"required": true
		}]
	}


static func last_hold_definition() -> Dictionary:
	return {
		"id": LAST_HOLD_ID,
		"title": "The Last Hold",
		"giver": "King Balrik Deepholm",
		"description": "Show King Balrik the warning carved below Kragmoor and decide what the Deepholds should do with the Sunken Deep.",
		"prerequisites": [INFESTATION_ID],
		"objectives": []
	}


static func register_infestation_definition(journal: CampaignJournal) -> Dictionary:
	return _register_definition(journal, infestation_definition(), INFESTATION_ID)


static func register_last_hold_definition(journal: CampaignJournal) -> Dictionary:
	return _register_definition(journal, last_hold_definition(), LAST_HOLD_ID)


static func register_definitions(journal: CampaignJournal) -> Dictionary:
	var first := register_infestation_definition(journal)
	if not bool(first.get("ok", false)):
		return first
	return register_last_hold_definition(journal)


static func _register_definition(journal: CampaignJournal, definition: Dictionary, quest_id: String) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(quest_id):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition)


static func vermin_are_cleared(simulation: WorldSimulation) -> bool:
	if simulation == null:
		return false
	for character_id in VERMIN_IDS:
		var vermin := simulation.get_character(character_id)
		if vermin == null or vermin.alive:
			return false
	return true


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var normalized_id := npc_id.to_lower()
	if normalized_id in [KING_ID, "king_balrik_deepholm", "balrik_deepholm", "dwarf_king"]:
		return _king_dialogue(simulation)
	if normalized_id in [FOREMAN_ID, "foreman_dornik_coalbeard", "dornik_coalbeard"]:
		return _foreman_dialogue(simulation)
	if normalized_id in [THRAIN_ID, "thrain_emberhand"] and String(journal.quest_state(LAST_HOLD_ID).get("status", "")) == "active":
		var decisions: Dictionary = journal.quest_state(LAST_HOLD_ID).get("decisions", {})
		if String(decisions.get("thrain_counsel_heard", "")) != "yes":
			return _dialogue("Thrain Emberhand",
				"“A smith who never tests a seam becomes a museum keeper. A miner who ignores a warning becomes a memorial. If Balrik asks me: send three careful folk, not thirty hungry ones. Measure. Ward. Stop the instant the mountain tells you to stop.”",
				[{"id": "balrik_last_hold_counsel_thrain", "label": "I'll carry that advice to Balrik."}])
	return {}


static func _king_dialogue(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var infestation := journal.quest_state(INFESTATION_ID)
	var infestation_status := String(infestation.get("status", ""))
	if infestation_status == "active":
		if vermin_are_cleared(simulation):
			return _dialogue("King Balrik Deepholm",
				"The lower tunnels have gone quiet the right way, for once. The Deepholds do not forget a debt like that. Dornik says the gallery yielded a shard of deep crystal as well.",
				[{"id": "deepholds_infestation_turn_in", "label": "The lower tunnels are clear."}])
		return _dialogue("King Balrik Deepholm",
			"Whatever is nesting in the lower tunnels is still down there, near as the foreman can tell. Mind yourself.",
			[{"id": "conversation_end", "label": "I'll deal with it."}])
	if infestation_status.is_empty():
		return _dialogue("King Balrik Deepholm",
			"Few surface-dwellers find their way this deep. The foreman has reported that something moved into the lower tunnels and drove two crews back. Clear it out and the Deepholds will remember the service.",
			[
				{"id": "deepholds_infestation_accept", "label": "I'll clear the lower tunnels."},
				{"id": "conversation_end", "label": "Not right now."}
			])
	if infestation_status != "completed":
		return {}

	var last_hold := journal.quest_state(LAST_HOLD_ID)
	var last_hold_status := String(last_hold.get("status", ""))
	if last_hold_status == "completed":
		var resolution := String(last_hold.get("decisions", {}).get("resolution", ""))
		return _dialogue("King Balrik Deepholm", _completed_policy_text(resolution),
			[{"id": "conversation_end", "label": "Understood."}])
	if not bool(journal.world_flag(WARNING_FLAG, false)):
		return _dialogue("King Balrik Deepholm",
			"The passage below is open now. Whatever lies beyond it was sealed for a reason. If you find an old warning down there, bring it to me before anyone decides what the mountain should yield.",
			[{"id": "conversation_end", "label": "I'll take a look."}])
	if last_hold_status.is_empty():
		return _dialogue("King Balrik Deepholm",
			"You found a warning beneath the old gallery? Show me what it says. I will not seal the place from reflex, nor open it from pride.",
			[{"id": "balrik_last_hold_report_warning", "label": "I found an old warning below the reopened gallery."},
			{"id": "conversation_end", "label": "Not yet."}])
	return _last_hold_dialogue(simulation)


static func _foreman_dialogue(simulation: WorldSimulation) -> Dictionary:
	var status := String(simulation.campaign_journal.quest_state(INFESTATION_ID).get("status", ""))
	if status.is_empty():
		return _dialogue("Foreman Dornik Coalbeard",
			"Third gallery's sealed off — something moved in a few weeks back, webbing thick as rope. Lost two crews before I called the retreat. Talk to the King if you're looking for real work.",
			[{"id": "conversation_end", "label": "I'll ask him."}])
	if status == "active":
		var line := "The sealed gallery is due north of the hall, straight tunnel. Whatever's in there, it's still in there."
		if vermin_are_cleared(simulation):
			line = "Crews are already back at the vein. Whatever you did down there, it worked. Tell the King the tunnels are clear."
		return _dialogue("Foreman Dornik Coalbeard", line, [{"id": "conversation_end", "label": "Understood."}])
	return _dialogue("Foreman Dornik Coalbeard",
		"The lower tunnels are clear and the stair below has opened. I still don't like what the old folk sealed down there, but at least the spiders are gone.",
		[{"id": "conversation_end", "label": "Keep the crews safe."}])


static func _last_hold_dialogue(simulation: WorldSimulation) -> Dictionary:
	var decisions: Dictionary = simulation.campaign_journal.quest_state(LAST_HOLD_ID).get("decisions", {})
	var choices: Array[Dictionary] = []
	if String(decisions.get("thrain_counsel_heard", "")) != "yes":
		choices.append({"id": "balrik_last_hold_counsel_thrain", "label": "Ask Thrain what the forge would advise."})
	if String(decisions.get("mirabel_counsel_heard", "")) != "yes":
		for companion_id_variant in simulation.party_member_ids:
			if String(companion_id_variant).to_lower().begins_with("mirabel"):
				choices.append({"id": "balrik_last_hold_counsel_mirabel", "label": "Ask Mirabel to study the warning."})
				break
	choices.append({"id": "balrik_last_hold_resolve_seal_below", "label": "Re-seal the Sunken Deep. Kragmoor has survived by knowing what not to risk."})
	choices.append({"id": "balrik_last_hold_resolve_survey_only", "label": "Authorise a small survey, with no extraction and written stopping conditions."})
	choices.append({"id": "balrik_last_hold_resolve_bounded_reclamation", "label": "Survey it, reinforce the safe upper gallery, and reclaim only what lies this side of the old wards."})
	return _dialogue("King Balrik Deepholm",
		"Balrik has the warning rubbing beside the mine plans. “Keeping one hold alive is not the same as never opening another door. But I want a policy I can explain to the grandchildren of the folk I send below.”",
		choices)


static func read_warning(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	if String(journal.quest_state(INFESTATION_ID).get("status", "")) != "completed":
		return {"ok": false, "reason": "sunken_deep_not_revealed"}
	if bool(journal.world_flag(WARNING_FLAG, false)):
		return {"ok": true, "already_read": true, "status_message": "The warning has already been copied into your journal."}
	var saved := journal.set_world_flag(WARNING_FLAG, true)
	if not bool(saved.get("ok", false)):
		return {"ok": false, "reason": "warning_record_failed"}
	return {"ok": true, "status_message": "You copy the old warning from the rune-plaque. King Balrik should see it."}


static func dialogue_for_world_object(simulation: WorldSimulation, object_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	if object_id not in ["sunken_deep_warning", "sunken_warning"]:
		return {}
	if String(simulation.campaign_journal.quest_state(INFESTATION_ID).get("status", "")) != "completed":
		return {}
	if bool(simulation.campaign_journal.world_flag(WARNING_FLAG, false)):
		return _dialogue("Weathered Rune-Plaque",
			"The runes are old even by dwarven reckoning. The warning has already been recorded.",
			[{"id": "conversation_end", "label": "Leave the plaque."}])
	return _dialogue("Weathered Rune-Plaque",
		"The runes are old even by dwarven reckoning, chiselled in a hand no living smith would recognise: “WE DUG TOO GREEDILY, AND TOO DEEP. SEAL WHAT WAITS BELOW, AND SPEAK OF IT TO NO ONE.” Someone sealed this gallery on purpose. Someone else, more recently, dug it back open.",
		[{"id": "sunken_deep_warning_read", "label": "Copy the warning and take it to King Balrik."}])


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	match choice_id:
		"deepholds_infestation_accept":
			return _accept_infestation(journal)
		"deepholds_infestation_turn_in":
			return _turn_in_infestation(simulation)
		"sunken_deep_warning_read":
			if String(journal.quest_state(INFESTATION_ID).get("status", "")) != "completed":
				return {"handled": true, "ok": false, "reason": "sunken_deep_not_revealed"}
			var read := journal.set_world_flag(WARNING_FLAG, true)
			return {"handled": true, "ok": bool(read.get("ok", false)), "close": true,
				"status_message": "You copy the warning from the old rune-plaque. King Balrik should see it."}
		"balrik_last_hold_report_warning":
			return _start_last_hold(simulation)
		"balrik_last_hold_counsel_thrain":
			return _record_counsel(simulation, "thrain_counsel_heard",
				"Thrain turns the warning over in silence. “A smith who never tests a seam becomes a museum keeper. A miner who ignores a warning becomes a memorial. Send three careful folk, not thirty hungry ones. Measure. Ward. Stop the instant the mountain tells you to stop.”")
		"balrik_last_hold_counsel_mirabel":
			return _record_counsel(simulation, "mirabel_counsel_heard",
				"Mirabel studies the copied runes. “A warning is evidence, not an argument for permanent ignorance. Survey it properly, write the stopping conditions first, and do not pretend curiosity makes us immune to the people who carved this.”")
		"balrik_last_hold_resolve_seal_below":
			return _resolve_last_hold(simulation, "seal_below")
		"balrik_last_hold_resolve_survey_only":
			return _resolve_last_hold(simulation, "survey_only")
		"balrik_last_hold_resolve_bounded_reclamation":
			return _resolve_last_hold(simulation, "bounded_reclamation")
		_:
			return {"handled": false}


static func _accept_infestation(journal: CampaignJournal) -> Dictionary:
	if not journal.quest_state(INFESTATION_ID).is_empty():
		return {"handled": true, "ok": false, "reason": "quest_already_offered"}
	var registered := register_infestation_definition(journal)
	if not bool(registered.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(registered.get("reason", "registration_failed"))}
	var started := journal.start_quest(INFESTATION_ID)
	if not bool(started.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
	journal.record_decision(INFESTATION_ID, "accepted", "yes")
	return {"handled": true, "ok": true, "quest_started": true, "close": true,
		"status_message": "Quest added: What Nests Below."}


static func _turn_in_infestation(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	if String(journal.quest_state(INFESTATION_ID).get("status", "")) != "active":
		return {"handled": true, "ok": false, "reason": "quest_not_active"}
	if not vermin_are_cleared(simulation):
		return {"handled": true, "ok": false, "reason": "vermin_still_alive"}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"handled": true, "ok": false, "reason": "missing_player"}
	var crystal := ItemCatalog.create_instance("deep_crystal", DEEP_CRYSTAL_INSTANCE_ID)
	if crystal.is_empty() or not player.add_inventory_item(crystal):
		return {"handled": true, "ok": false, "reason": "deep_crystal_inventory_unavailable"}
	var progress := journal.set_objective_progress(INFESTATION_ID, "clear_deepholds_vermin", 1.0)
	if not bool(progress.get("ok", false)):
		player.remove_inventory_item(DEEP_CRYSTAL_INSTANCE_ID)
		return {"handled": true, "ok": false, "reason": String(progress.get("reason", "objective_update_failed"))}
	var completed := journal.complete_quest(INFESTATION_ID)
	if not bool(completed.get("ok", false)):
		player.remove_inventory_item(DEEP_CRYSTAL_INSTANCE_ID)
		return {"handled": true, "ok": false, "reason": String(completed.get("reason", "quest_completion_failed"))}
	player.experience += REWARD_EXPERIENCE
	journal.adjust_faction_reputation(DWARVEN_FACTION_ID, 20.0, 20.0, "deepholds_infestation_completed")
	return {"handled": true, "ok": true, "quest_completed": true, "close": true,
		"experience_awarded": REWARD_EXPERIENCE, "item_awarded": "deep_crystal",
		"status_message": "Quest complete: What Nests Below. (+200 XP, +1 Deep Crystal)"}


static func _start_last_hold(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	if String(journal.quest_state(INFESTATION_ID).get("status", "")) != "completed" or not bool(journal.world_flag(WARNING_FLAG, false)):
		return {"handled": true, "ok": false, "reason": "warning_not_ready"}
	if not journal.quest_state(LAST_HOLD_ID).is_empty():
		return {"handled": true, "ok": false, "reason": "quest_already_started"}
	var registered := register_last_hold_definition(journal)
	if not bool(registered.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(registered.get("reason", "registration_failed"))}
	var started := journal.start_quest(LAST_HOLD_ID)
	if not bool(started.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
	journal.record_decision(LAST_HOLD_ID, "warning_reported", "yes")
	_record_persistent_event(simulation, BALRIK_RELATIONSHIP_ID, "last_hold:warning_reported", {
		"familiarity": 3, "trust": 4, "friendship": 2
	})
	return {"handled": true, "ok": true, "quest_started": true, "close": true,
		"status_message": "Quest added: The Last Hold."}


static func _record_counsel(simulation: WorldSimulation, decision_id: String, counsel_text: String) -> Dictionary:
	var journal := simulation.campaign_journal
	var state := journal.quest_state(LAST_HOLD_ID)
	if String(state.get("status", "")) != "active":
		return {"handled": true, "ok": false, "reason": "quest_not_active"}
	var decisions: Dictionary = state.get("decisions", {})
	if String(decisions.get(decision_id, "")) == "yes":
		return {"handled": true, "ok": false, "reason": "counsel_already_heard"}
	var recorded := journal.record_decision(LAST_HOLD_ID, decision_id, "yes")
	if not bool(recorded.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(recorded.get("reason", "counsel_record_failed"))}
	if decision_id == "thrain_counsel_heard":
		_record_persistent_event(simulation, THRAIN_RELATIONSHIP_ID, "last_hold:asked_for_counsel", {
			"familiarity": 2, "trust": 3, "friendship": 2
		})
	elif decision_id == "mirabel_counsel_heard" and simulation.is_party_member(MIRABEL_COMPANION_ID):
		var companion_relationships := COMPANION_RUNTIME_STORE.relationship_state_for(simulation)
		if companion_relationships != null:
			companion_relationships.note_conversation(MIRABEL_COMPANION_ID, "mirabel:balrik_last_hold", 2)
	return {"handled": true, "ok": true, "close": false,
		"dialogue": _dialogue("Companion Counsel", counsel_text, [{"id": "conversation_end", "label": "I'll remember that."}])}


static func _resolve_last_hold(simulation: WorldSimulation, resolution: String) -> Dictionary:
	var journal := simulation.campaign_journal
	if String(journal.quest_state(LAST_HOLD_ID).get("status", "")) != "active":
		return {"handled": true, "ok": false, "reason": "quest_not_active"}
	var policy: Dictionary = _policy_spec(resolution)
	if policy.is_empty():
		return {"handled": true, "ok": false, "reason": "unknown_policy"}
	var recorded := journal.record_decision(LAST_HOLD_ID, "resolution", resolution)
	if not bool(recorded.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(recorded.get("reason", "resolution_record_failed"))}
	var saved := journal.set_world_flag(POLICY_FLAG, policy.get("world", {}))
	if not bool(saved.get("ok", false)):
		return {"handled": true, "ok": false, "reason": "policy_save_failed"}
	var completed := journal.complete_quest(LAST_HOLD_ID)
	if not bool(completed.get("ok", false)):
		return {"handled": true, "ok": false, "reason": String(completed.get("reason", "quest_completion_failed"))}
	_record_persistent_event(simulation, BALRIK_RELATIONSHIP_ID, "last_hold:resolution:%s" % resolution, policy.get("balrik_relationship", {}))
	_record_persistent_event(simulation, THRAIN_RELATIONSHIP_ID, "last_hold:resolution:%s" % resolution, policy.get("thrain_relationship", {}))
	return {"handled": true, "ok": true, "quest_completed": true, "resolution": resolution,
		"close": true, "status_message": "Quest complete: The Last Hold. %s" % String(policy.get("summary", ""))}


static func _record_persistent_event(simulation: WorldSimulation, character_id: String, event_key: String, delta: Dictionary) -> void:
	var relationships := PERSISTENT_RELATIONSHIP_STORE.state_for(simulation)
	if relationships != null:
		relationships.record_event(character_id, event_key, delta)


static func _policy_spec(resolution: String) -> Dictionary:
	match resolution:
		"seal_below":
			return {
				"world": {"mode": "sealed", "survey": false, "extraction": false, "warded_threshold": true, "resolution": resolution},
				"balrik_relationship": {"familiarity": 3, "trust": 7, "friendship": 4},
				"thrain_relationship": {"trust": 3, "friendship": 2},
				"summary": "The Sunken Deep is to remain sealed."
			}
		"survey_only":
			return {
				"world": {"mode": "survey", "survey": true, "extraction": false, "warded_threshold": true, "resolution": resolution},
				"balrik_relationship": {"familiarity": 4, "trust": 10, "friendship": 6},
				"thrain_relationship": {"trust": 6, "friendship": 4},
				"summary": "A small survey is authorised; extraction remains forbidden."
			}
		"bounded_reclamation":
			return {
				"world": {"mode": "bounded_reclamation", "survey": true, "extraction": true, "extraction_limit": "upper_safe_seam_only", "warded_threshold": true, "resolution": resolution},
				"balrik_relationship": {"familiarity": 4, "trust": 7, "friendship": 4},
				"thrain_relationship": {"trust": 8, "friendship": 5},
				"summary": "Only the surveyed safe upper seam may be reclaimed."
			}
	return {}


static func _completed_policy_text(resolution: String) -> String:
	match resolution:
		"seal_below":
			return "Balrik ordered the Sunken Deep re-sealed. Kragmoor will protect the surviving hold rather than reopen a danger its ancestors deliberately buried."
		"survey_only":
			return "Balrik authorised a small survey of the Sunken Deep with strict stopping rules and no extraction beyond the old wards."
		"bounded_reclamation":
			return "Balrik authorised a survey and tightly bounded reclamation of the safe upper seam, with the old warded threshold left untouched."
	return "The Deepholds have chosen a policy for the Sunken Deep."


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"handled": true, "ok": true, "speaker": speaker, "text": body, "choices": choices.duplicate(true)}
