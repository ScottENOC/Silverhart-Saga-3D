class_name KragmoorDeepholdsContent
extends RefCounted
## Campaign-owned port of "What Nests Below" and "The Last Hold".
## The world stream registers the vermin roster and reports the Sunken Deep
## journal interaction; this module owns quest state, rewards and policy.

const INFESTATION_ID := "deepholds_infestation"
const LAST_HOLD_ID := "balrik_last_hold"
const INFESTATION_OBJECTIVE := "vermin_cleared"
const WARNING_OBJECTIVE := "warning_reported"
const POLICY_OBJECTIVE := "policy_decided"
const KING_ID := "dwarf_king"
const FOREMAN_ID := "deepholds_foreman"
const THRAIN_ID := "deepholds_runesmith"
const BALRIK_NAME := "King Balrik Deepholm"
const THRAIN_NAME := "Thrain Emberhand"
const MIRABEL_NAME := "Mirabel Quill"
const FACTION_ID := "dwarven_kingdom"
const VERMIN_ROSTER_FLAG := "deepholds_vermin_roster"
const WARNING_READ_FLAG := "sunken_deep_warning_read"
const PASSAGE_REVEALED_FLAG := "sunken_deep_passage_revealed"
const POLICY_FLAG := "sunken_deep_policy"
const PERSISTENT_RELATIONSHIPS = preload("res://scripts/simulation/persistent_character_relationship_store.gd")
const COMPANION_RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const DEEP_CRYSTAL_ITEM_ID := "deep_crystal"
const DEEP_CRYSTAL_INSTANCE_ID := "deepholds_infestation_deep_crystal"
const INFESTATION_REWARD_EXPERIENCE := 200


static func infestation_definition() -> Dictionary:
	return {
		"id":INFESTATION_ID,
		"title":"What Nests Below",
		"giver":BALRIK_NAME,
		"description":"Clear whatever has nested in Kragmoor's lower tunnels.",
		"objectives":[
			{"id":INFESTATION_OBJECTIVE,"description":"Clear the vermin from Kragmoor's sealed lower gallery.","target":1.0,"required":true}
		]
	}


static func last_hold_definition() -> Dictionary:
	return {
		"id":LAST_HOLD_ID,
		"title":"The Last Hold",
		"giver":BALRIK_NAME,
		"description":"Show King Balrik the warning carved below Kragmoor and decide what the Deepholds should do with the reopened Sunken Deep.",
		"prerequisites":[INFESTATION_ID],
		"objectives":[
			{"id":WARNING_OBJECTIVE,"description":"Report the old warning in the Sunken Deep to King Balrik.","target":1.0,"required":true},
			{"id":POLICY_OBJECTIVE,"description":"Choose a policy for the reopened Sunken Deep.","target":1.0,"required":true}
		]
	}


static func register_definitions(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_journal"}
	for definition_value in [infestation_definition(), last_hold_definition()]:
		var definition: Dictionary = definition_value
		var quest_id := String(definition.id)
		if journal.quest_definitions.has(quest_id):
			continue
		var registered := journal.register_quest_definition(definition)
		if not bool(registered.get("ok", false)):
			return registered
	return {"ok":true,"quest_ids":[INFESTATION_ID,LAST_HOLD_ID]}


## Called by the Kragmoor world adapter when its source-authored vermin actors
## have been registered in WorldSimulation. Missing actors never count as dead.
static func register_vermin_encounter(simulation: WorldSimulation, character_ids: Array[String]) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok":false,"reason":"missing_campaign"}
	if character_ids.is_empty():
		return {"ok":false,"reason":"empty_vermin_roster"}
	var validated: Array[String] = []
	for character_id in character_ids:
		if character_id.is_empty() or validated.has(character_id):
			return {"ok":false,"reason":"invalid_or_duplicate_vermin_id","character_id":character_id}
		var state := simulation.get_character(character_id)
		if state == null:
			return {"ok":false,"reason":"vermin_not_registered","character_id":character_id}
		if not state.tags.has("deepholds_vermin"):
			state.tags.append("deepholds_vermin")
		validated.append(character_id)
	simulation.campaign_journal.set_world_flag(VERMIN_ROSTER_FLAG, validated)
	return {"ok":true,"character_ids":validated}


static func record_sunken_deep_warning_read(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok":false,"reason":"missing_campaign"}
	var first_read := not bool(simulation.campaign_journal.world_flag(WARNING_READ_FLAG, false))
	simulation.campaign_journal.set_world_flag(WARNING_READ_FLAG, true)
	if first_read:
		simulation.action_committed.emit(SimulationEvent.new("deepholds_sunken_deep_warning_read", simulation.player_character_id, "", {}))
	return {
		"ok":true,
		"warning_read":true,
		"dialogue":{
			"speaker":"Weathered Rune-Plaque",
			"text":"The runes are old even by dwarven reckoning, chiseled in a hand no living smith would recognise: \"WE DUG TOO GREEDILY, AND TOO DEEP. SEAL WHAT WAITS BELOW, AND SPEAK OF IT TO NO ONE.\" Someone sealed this gallery on purpose. Someone else, more recently, dug it back open.",
			"choices":[{"id":"deepholds_king_leave","label":"Remember the warning."}]
		}
	}


static func refresh_infestation(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok":false,"reason":"missing_campaign"}
	var journal := simulation.campaign_journal
	if String(journal.quest_state(INFESTATION_ID).get("status", "")) != "active":
		return {"ok":true,"completed_now":false}
	if _vermin_still_alive(simulation):
		return {"ok":true,"completed_now":false,"reason":"vermin_still_alive_or_unverified"}
	var progress := journal.set_objective_progress(INFESTATION_ID, INFESTATION_OBJECTIVE, 1.0)
	if not bool(progress.get("ok", false)):
		return {"ok":false,"completed_now":false,"reason":"objective_update_failed"}
	var completed := journal.complete_quest(INFESTATION_ID)
	if not bool(completed.get("ok", false)):
		return {"ok":false,"completed_now":false,"reason":"quest_completion_failed"}
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		player.experience += INFESTATION_REWARD_EXPERIENCE
		if not _has_item_instance(player, DEEP_CRYSTAL_INSTANCE_ID):
			player.add_inventory_item({
				"instance_id":DEEP_CRYSTAL_INSTANCE_ID,
				"id":DEEP_CRYSTAL_ITEM_ID,
				"name":"Deep Crystal",
				"quantity":1
			})
	journal.adjust_faction_reputation(FACTION_ID, 20.0, 20.0, "Cleared the vermin from Kragmoor's lower tunnels")
	journal.set_world_flag(PASSAGE_REVEALED_FLAG, true)
	simulation.action_committed.emit(SimulationEvent.new("deepholds_sunken_deep_passage_revealed", simulation.player_character_id, "", {
		"location_id":"kragmoor",
		"quest_id":INFESTATION_ID
	}))
	return {"ok":true,"completed_now":true,"quest_completed":true,"experience_awarded":INFESTATION_REWARD_EXPERIENCE,"deep_crystal_awarded":player != null}


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	if npc_id.to_lower() in [KING_ID, "king_balrik_deepholm", "balrik_deepholm", "king_balrik_deepholm_dwarf_male"]:
		refresh_infestation(simulation)
		return _king_dialogue(simulation)
	if npc_id.to_lower() in [FOREMAN_ID, "deepholds_foreman_dwarf_male"]:
		return _foreman_dialogue(simulation)
	return {}


static func _king_dialogue(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var infestation := journal.quest_state(INFESTATION_ID)
	var infestation_status := String(infestation.get("status", ""))
	if infestation_status == "active":
		return _dialogue(BALRIK_NAME,
			"Whatever's nesting in the lower tunnels is still down there, near as the foreman can tell. Clear it out and the Deepholds won't forget a debt like that.",
			[{"id":"deepholds_infestation_status","label":"I'll deal with it."}])
	if infestation_status != "completed":
		return _dialogue(BALRIK_NAME,
			"Few surface-dwellers find their way this deep. State your business. The foreman has sealed the third gallery after losing two crews to something nesting below.",
			[{"id":"deepholds_infestation_accept","label":"The Foreman mentioned trouble in the lower tunnels."},{"id":"deepholds_king_leave","label":"Just passing through."}])

	var last_hold := journal.quest_state(LAST_HOLD_ID)
	var last_hold_status := String(last_hold.get("status", ""))
	if last_hold_status == "completed":
		var policy: Dictionary = journal.world_flag(POLICY_FLAG, {})
		var resolution := String(policy.get("resolution", ""))
		var summary := "The Sunken Deep remains sealed." if resolution == "seal_below" else "The Sunken Deep is under survey, with no extraction." if resolution == "survey_only" else "The safe upper seam is being reclaimed under strict limits."
		var choices: Array[Dictionary] = [{"id":"deepholds_king_leave","label":"Then it is decided."}]
		var relationship_state := PERSISTENT_RELATIONSHIPS.state_for(simulation)
		var balrik_relationship := relationship_state.snapshot("balrik_deepholm") if relationship_state != null else {}
		if int(balrik_relationship.get("familiarity", 0)) >= 8:
			choices.insert(0, {"id":"kragmoor_last_hold_memory","label":"When you say Kragmoor is the last hold, what do you remember?"})
		return _dialogue(BALRIK_NAME, summary + " Kragmoor will remember that you helped us choose with our eyes open.", choices)
	if bool(journal.world_flag(WARNING_READ_FLAG, false)) and last_hold_status.is_empty():
		return _dialogue(BALRIK_NAME,
			"The lower gallery is open again. If you found something among the old stone, I would hear it — especially if it explains why our ancestors sealed the way.",
			[{"id":"kragmoor_last_hold_report_warning","label":"I found an old warning below the reopened gallery."},{"id":"deepholds_king_leave","label":"Not yet."}])
	if last_hold_status == "active":
		var last_hold_objectives: Dictionary = last_hold.get("objectives", {})
		var warning_state: Dictionary = last_hold_objectives.get(WARNING_OBJECTIVE, {})
		if not bool(warning_state.get("completed", false)):
			return _dialogue(BALRIK_NAME,
				"Show me what you found below. I will not decide the future of the hold on rumour.",
				[{"id":"kragmoor_last_hold_report_warning","label":"Show him the warning rubbing."}])
		return _last_hold_decision_dialogue(simulation)
	return _dialogue(BALRIK_NAME,
		"The lower tunnels are quiet. Kragmoor has not forgotten the debt.",
		[{"id":"deepholds_king_leave","label":"Glad to help."}])


static func _foreman_dialogue(simulation: WorldSimulation) -> Dictionary:
	var status := String(simulation.campaign_journal.quest_state(INFESTATION_ID).get("status", ""))
	if status == "active":
		if _vermin_still_alive(simulation):
			return _dialogue("Foreman Dornik Coalbeard",
				"Sealed gallery's due north of the hall, straight tunnel. Whatever's in there, it's still in there. Mind yourself.",
				[{"id":"deepholds_infestation_status","label":"On my way."}])
		return _dialogue("Foreman Dornik Coalbeard",
			"Crews are already back at the vein. Whatever you did down there, it worked.",
			[{"id":"deepholds_foreman_leave","label":"Good."}])
	if status == "completed":
		return _dialogue("Foreman Dornik Coalbeard",
			"Crews are already back at the vein. Whatever you did, the lower tunnels have gone quiet.",
			[{"id":"deepholds_foreman_leave","label":"Good."}])
	return _dialogue("Foreman Dornik Coalbeard",
		"Third gallery's sealed off — something moved in a few weeks back, webbing thick as rope. Lost two crews before I called the retreat. Talk to the King if you're looking for real work.",
		[{"id":"deepholds_foreman_leave","label":"I'll ask him."}])


static func _vermin_still_alive(simulation: WorldSimulation) -> bool:
	if simulation == null or simulation.campaign_journal == null:
		return true
	var roster_value: Variant = simulation.campaign_journal.world_flag(VERMIN_ROSTER_FLAG, [])
	if not roster_value is Array or roster_value.is_empty():
		return true
	for character_id_value in roster_value:
		var vermin := simulation.get_character(String(character_id_value))
		if vermin == null or vermin.alive:
			return true
	return false


static func _last_hold_decision_dialogue(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var choices: Array[Dictionary] = []
	var decisions: Dictionary = journal.quest_state(LAST_HOLD_ID).get("decisions", {})
	if not decisions.has("thrain_counsel"):
		choices.append({"id":"kragmoor_last_hold_thrain_counsel","label":"Ask Thrain what he would advise."})
	if _mirabel_is_present(simulation) and not decisions.has("mirabel_counsel"):
		choices.append({"id":"kragmoor_last_hold_mirabel_counsel","label":"[Mirabel] Ask how she would approach the old warning."})
	choices.append({"id":"kragmoor_last_hold_seal","label":"Re-seal the Sunken Deep. Kragmoor has survived by knowing what not to risk."})
	choices.append({"id":"kragmoor_last_hold_survey","label":"Authorise a small survey, with no extraction and written stopping conditions."})
	choices.append({"id":"kragmoor_last_hold_bounded_reclamation","label":"Survey it, reinforce the safe upper gallery, and reclaim only what lies this side of the old wards."})
	var counsel: Array[String] = []
	if decisions.has("thrain_counsel"):
		counsel.append("Thrain's caution is part of the discussion.")
	if decisions.has("mirabel_counsel"):
		counsel.append("Mirabel's assessment is part of the discussion.")
	var suffix := ""
	for counsel_line in counsel:
		suffix += "\n\n" if suffix.is_empty() else " "
		suffix += counsel_line
	return _dialogue(BALRIK_NAME,
		"Balrik has the warning rubbing beside the mine plans. Keeping one hold alive is not the same as never opening another door. But he wants a policy he can explain to the grandchildren of the folk he sends below." + suffix,
		choices)


static func decorate_thrain_dialogue(simulation: WorldSimulation, dialogue: Dictionary) -> Dictionary:
	if simulation == null or dialogue.is_empty():
		return dialogue
	var state := simulation.campaign_journal.quest_state(LAST_HOLD_ID)
	if String(state.get("status", "")) != "active":
		return dialogue
	var decisions: Dictionary = state.get("decisions", {})
	if decisions.has("thrain_counsel"):
		return dialogue
	var decorated := dialogue.duplicate(true)
	var choices: Array = decorated.get("choices", []).duplicate(true)
	choices.append({"id":"kragmoor_last_hold_thrain_counsel","label":"Balrik is deciding what to do with the Sunken Deep. What would you advise?"})
	decorated["choices"] = choices
	return decorated


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	var journal := simulation.campaign_journal
	match choice_id:
		"deepholds_infestation_accept":
			var registered := register_definitions(journal)
			if not bool(registered.get("ok", false)):
				return _failure("The lower-gallery job cannot be recorded just now.")
			var started := journal.start_quest(INFESTATION_ID)
			if not bool(started.get("ok", false)):
				return _failure("That job cannot be started just now.")
			journal.record_decision(INFESTATION_ID, "accepted", "yes")
			return {"handled":true,"ok":true,"quest_started":true,"status_message":"Quest added: What Nests Below."}
		"deepholds_infestation_status", "deepholds_king_leave", "deepholds_foreman_leave":
			return {"handled":true,"ok":true,"close":true}
		"kragmoor_last_hold_report_warning":
			return _start_last_hold(simulation)
		"kragmoor_last_hold_thrain_counsel":
			return _record_counsel(simulation, "thrain_counsel")
		"kragmoor_last_hold_mirabel_counsel":
			if not _mirabel_is_present(simulation):
				return _failure("Mirabel is not travelling with the party.")
			return _record_counsel(simulation, "mirabel_counsel")
		"kragmoor_last_hold_seal":
			return _resolve_policy(simulation, "seal_below")
		"kragmoor_last_hold_survey":
			return _resolve_policy(simulation, "survey_only")
		"kragmoor_last_hold_bounded_reclamation":
			return _resolve_policy(simulation, "bounded_reclamation")
		"kragmoor_last_hold_counsel_done":
			return {"handled":true,"ok":true,"close":true}
		"kragmoor_last_hold_memory":
			return _balrik_memory_dialogue(simulation)
		_:
			return {"handled":false,"ok":false,"reason":"unknown_choice"}


static func _start_last_hold(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	if String(journal.quest_state(INFESTATION_ID).get("status", "")) != "completed" or not bool(journal.world_flag(WARNING_READ_FLAG, false)):
		return _failure("The lower gallery and its old warning must both be discovered first.")
	var registered := register_definitions(journal)
	if not bool(registered.get("ok", false)):
		return _failure("The old warning cannot be recorded just now.")
	var started := journal.start_quest(LAST_HOLD_ID)
	if not bool(started.get("ok", false)):
		return _failure("The old warning has already been brought to the King.")
	var progress := journal.set_objective_progress(LAST_HOLD_ID, WARNING_OBJECTIVE, 1.0)
	if not bool(progress.get("ok", false)):
		return _failure("The warning report could not be recorded.")
	journal.record_decision(LAST_HOLD_ID, "warning_reported", "yes")
	var relationships := PERSISTENT_RELATIONSHIPS.state_for(simulation)
	if relationships != null:
		relationships.record_event("balrik_deepholm", "last_hold:warning_reported", {"familiarity":3,"trust":4,"friendship":2})
	return {
		"handled":true,"ok":true,"quest_started":true,
		"status_message":"Quest added: The Last Hold.",
		"dialogue":_last_hold_decision_dialogue(simulation)
	}


static func _record_counsel(simulation: WorldSimulation, decision_id: String) -> Dictionary:
	var journal := simulation.campaign_journal
	if String(journal.quest_state(LAST_HOLD_ID).get("status", "")) != "active":
		return _failure("Balrik is not waiting on counsel.")
	var last_hold_state: Dictionary = journal.quest_state(LAST_HOLD_ID)
	var existing_decisions: Dictionary = last_hold_state.get("decisions", {})
	if existing_decisions.has(decision_id):
		return _failure("That counsel has already been heard.")
	journal.record_decision(LAST_HOLD_ID, decision_id, "heard")
	if decision_id == "thrain_counsel":
		var relationships := PERSISTENT_RELATIONSHIPS.state_for(simulation)
		if relationships != null:
			relationships.record_event("thrain_emberhand", "last_hold:asked_for_counsel", {"familiarity":2,"trust":3,"friendship":2})
	else:
		var companion_relationships := COMPANION_RUNTIME_STORE.relationship_state_for(simulation)
		if companion_relationships != null:
			companion_relationships.note_conversation("mirabel_quill", "mirabel:balrik_last_hold", 2.0)
	var speaker := THRAIN_NAME if decision_id == "thrain_counsel" else MIRABEL_NAME
	var text := "Thrain turns the warning over in silence. A smith who never tests a seam becomes a museum keeper; a miner who ignores a warning becomes a memorial. Send three careful folk, measure, ward, and stop the instant the mountain tells you to stop." if decision_id == "thrain_counsel" else "Mirabel studies the copied runes. A warning is evidence, not an argument for permanent ignorance. Survey it properly before deciding whether it deserves another century behind a wall."
	return {"handled":true,"ok":true,"dialogue":{"speaker":speaker,"text":text,"choices":[{"id":"kragmoor_last_hold_counsel_done","label":"I'll carry that to Balrik."}]}}


static func _resolve_policy(simulation: WorldSimulation, resolution: String) -> Dictionary:
	var journal := simulation.campaign_journal
	var state := journal.quest_state(LAST_HOLD_ID)
	if String(state.get("status", "")) != "active" or not bool(state.get("objectives", {}).get(WARNING_OBJECTIVE, {}).get("completed", false)):
		return _failure("Balrik must hear the warning before he can set a policy.")
	var policy: Dictionary = {}
	var text := ""
	match resolution:
		"seal_below":
			policy = {"mode":"sealed","survey":false,"extraction":false,"warded_threshold":true,"resolution":resolution,"relationship_deltas":{"balrik":{"familiarity":3,"trust":7,"friendship":4},"thrain":{"trust":3,"friendship":2}}}
			text = "Balrik nods once. Then we keep the hold we have instead of gambling it against a hole our dead were frightened enough to wall shut. I do not call that cowardice."
		"survey_only":
			policy = {"mode":"survey","survey":true,"extraction":false,"warded_threshold":true,"resolution":resolution,"relationship_deltas":{"balrik":{"familiarity":4,"trust":10,"friendship":6},"thrain":{"trust":6,"friendship":4}}}
			text = "Three surveyors. Thrain chooses them. They map, test the wards, and bring nothing back merely because it shines. Sensible kingdoms tend to outlive exciting ones."
		"bounded_reclamation":
			policy = {"mode":"bounded_reclamation","survey":true,"extraction":true,"extraction_limit":"upper_safe_seam_only","warded_threshold":true,"resolution":resolution,"relationship_deltas":{"balrik":{"familiarity":4,"trust":7,"friendship":4},"thrain":{"trust":8,"friendship":5}}}
			text = "Survey first. Reinforce the upper gallery. If Thrain marks a seam this side of the old ward as safe, we work that seam and not one pace farther. If it becomes greed, I close the stair myself."
		_:
			return _failure("That is not a recognised Deepholds policy.")
	var decision := journal.record_decision(LAST_HOLD_ID, "policy", resolution)
	if not bool(decision.get("ok", false)):
		return _failure("A policy has already been recorded.")
	journal.set_world_flag(POLICY_FLAG, policy)
	var progress := journal.set_objective_progress(LAST_HOLD_ID, POLICY_OBJECTIVE, 1.0)
	if not bool(progress.get("ok", false)):
		return _failure("The policy decision could not be recorded.")
	var completed := journal.complete_quest(LAST_HOLD_ID)
	if not bool(completed.get("ok", false)):
		return _failure("The policy decision could not be completed.")
	var relationship_state := PERSISTENT_RELATIONSHIPS.state_for(simulation)
	if relationship_state != null:
		var relationship_deltas: Dictionary = policy.get("relationship_deltas", {})
		relationship_state.record_event("balrik_deepholm", "last_hold:resolution:" + resolution, relationship_deltas.get("balrik", {}))
		relationship_state.record_event("thrain_emberhand", "last_hold:resolution:" + resolution, relationship_deltas.get("thrain", {}))
	return {
		"handled":true,"ok":true,"quest_completed":true,"status_message":"Quest complete: The Last Hold.",
		"dialogue":{"speaker":BALRIK_NAME,"text":text,"choices":[{"id":"deepholds_king_leave","label":"Then it is decided."}]}
	}




static func _balrik_memory_dialogue(simulation: WorldSimulation) -> Dictionary:
	var relationships := PERSISTENT_RELATIONSHIPS.state_for(simulation)
	if relationships == null:
		return _failure("Balrik is not ready to speak of the old halls.")
	var relationship := relationships.snapshot("balrik_deepholm")
	var line := ""
	if int(relationship.get("trust", 0)) < 16:
		line = "Balrik's expression closes. A king can explain a policy without opening every old wound that made it necessary. For now, the policy is enough."
	elif int(relationship.get("friendship", 0)) < 12:
		line = "When I say Kragmoor is the last hold, that is not a boast. The northern halls did not all fall in glorious battles. Some emptied. Some starved. Some made one clever gamble too many. We took their survivors in and learned to count survival as an achievement."
	else:
		line = "There are old maps in the vault with three dwarven crowns stamped across them. Children look at them and think they are history. I look at them and remember people arriving at Kragmoor with everything they owned tied to their backs. So yes, I am suspicious of grand recoveries. I am also tired of teaching our young that survival is the only future they are allowed to imagine."
	relationships.record_event("balrik_deepholm", "balrik:last_hold_memory", {"familiarity":3,"trust":1,"friendship":4})
	return {"handled":true,"ok":true,"dialogue":{"speaker":BALRIK_NAME,"text":line,"choices":[{"id":"deepholds_king_leave","label":"That makes the choice clearer."}]}}


static func _mirabel_is_present(simulation: WorldSimulation) -> bool:
	return not _mirabel_party_id(simulation).is_empty()


static func _mirabel_party_id(simulation: WorldSimulation) -> String:
	for party_id in simulation.get_party_member_ids():
		if String(party_id).to_lower().contains("mirabel"):
			return String(party_id)
	return ""


static func _has_item_instance(player: CharacterState, instance_id: String) -> bool:
	for item_value in player.inventory:
		if String(item_value.get("instance_id", "")) == instance_id:
			return true
	return false


static func _dialogue(speaker: String, text: String, choices: Array[Dictionary]) -> Dictionary:
	return {"handled":true,"ok":true,"speaker":speaker,"text":text,"choices":choices.duplicate(true)}


static func _failure(message: String) -> Dictionary:
	return {"handled":true,"ok":false,"reason":"kragmoor_quest_unavailable","dialogue":{"speaker":BALRIK_NAME,"text":message,"choices":[{"id":"deepholds_king_leave","label":"Understood."}]}}
