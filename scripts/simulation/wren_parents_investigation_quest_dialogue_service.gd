class_name WrenParentsInvestigationQuestDialogueService
extends RefCounted

const QUEST_ID := "wren_parents"
const COMPANION_ID := "wren_talbot"
const COMPANION_NAME := "Wren Talbot"
const PETRA_ID := "petra_hollis"
const PETRA_NAME := "Petra Hollis"
const MIN_CLUES_TO_RESOLVE := 4
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")


static func dialogue_for_companion(simulation, companion_id: String) -> Dictionary:
	var normalized_id := companion_id.trim_prefix("companion_")
	if simulation == null or simulation.campaign_journal == null or normalized_id != COMPANION_ID or not _has_wren(simulation):
		return {}
	var journal: CampaignJournal = simulation.campaign_journal
	var quest_state := journal.quest_state(QUEST_ID)
	var choices: Array[Dictionary] = [
		{"id":"wren_parents_share","label":"Tell me about your parents."}
	]
	if String(quest_state.get("status", "")) == "active":
		choices.append({"id":"wren_parents_search","label":"About the search for your parents…"})
	return {"choices":choices}


static func dialogue_for_npc(simulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or npc_id.to_lower() not in [PETRA_ID, "petra_hollis_human_female"]:
		return {}
	if not _has_wren(simulation):
		return {}
	var journal: CampaignJournal = simulation.campaign_journal
	var quest_state := journal.quest_state(QUEST_ID)
	var status := String(quest_state.get("status", ""))
	var shared := bool(journal.world_flag("wren_parents_shared", false))
	var promised := bool(journal.world_flag("wren_parents_search_promised", false))
	var reached := bool(journal.world_flag("wren_parents_reached_millbrook", false))
	var reached_message := false
	if status.is_empty() and not shared and not promised and not reached:
		return {}
	if status.is_empty() and promised and not reached:
		journal.set_world_flag("wren_parents_reached_millbrook", true)
		_record_story_event(
			simulation,
			"parents_search_reached_millbrook",
			{"approval":5.0,"trust":10.0},
			"kept the promise to bring Wren to Millbrook and ask about her parents"
		)
		reached = true
		reached_message = true
	if status.is_empty() and reached:
		var started := _start_quest(simulation)
		if not bool(started.get("ok", false)):
			return _failure(PETRA_NAME, "Wren is here, but the investigation could not be opened.")
		status = "active"
	var result: Dictionary
	if status == "completed":
		result = _dialogue(PETRA_NAME, "Petra looks from you to Wren. “All right. Ask.”", [
			{"id":"wren_parents_postquest","label":"About the Talbots…"}
		])
	else:
		result = _dialogue(PETRA_NAME, "Petra looks from you to Wren. “All right. Ask.”", [
			{"id":"wren_parents_open_investigation","label":"We’re looking for Wren’s parents."},
			{"id":"wren_parents_leave_petra","label":"I wanted to ask about something else."}
		])
	if reached_message:
		result["status_message"] = "Wren looks around Millbrook, suddenly much quieter. “You remembered. Thanks. Let’s ask around.”"
	return result


static func resolve_dialogue_choice(simulation, choice: Dictionary) -> Dictionary:
	var choice_id := String(choice.get("id", ""))
	if not choice_id.begins_with("wren_parents_"):
		return {"handled":false,"ok":false,"reason":"unknown_choice"}
	if simulation == null or not _has_wren(simulation):
		return _failure(COMPANION_NAME, "Wren needs to be with you for this conversation.")
	var journal: CampaignJournal = simulation.campaign_journal
	match choice_id:
		"wren_parents_share":
			journal.set_world_flag("wren_parents_shared", true)
			var choices: Array[Dictionary] = []
			if not bool(journal.world_flag("wren_parents_search_promised", false)):
				choices.append({"id":"wren_parents_promise","label":"If we’re going north, we’ll ask around in Millbrook."})
			choices.append({"id":"continue","label":"I’m sorry."})
			return _dialogue(COMPANION_NAME, "Went north a couple years back — work in Millbrook, they said.", choices)
		"wren_parents_promise":
			if not bool(journal.world_flag("wren_parents_search_promised", false)):
				journal.set_world_flag("wren_parents_shared", true)
				journal.set_world_flag("wren_parents_search_promised", true)
				_record_story_event(
					simulation,
					"parents_search_promise",
					{"approval":2.0,"trust":1.0},
					"promised to help look for Wren’s parents in Millbrook"
				)
			return _dialogue(COMPANION_NAME, "Thanks. I know it might be nothing by now. I just… don’t want to keep wondering forever.", [
				{"id":"continue","label":"We’ll ask around when we get there."}
			])
		"wren_parents_search":
			if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
				return _failure(COMPANION_NAME, "We need to speak to Petra in Millbrook before we can continue the search.")
			if simulation.get_character(PETRA_ID) != null:
				return _dialogue(COMPANION_NAME, "Have you found anything about my parents?", [
					{"id":"wren_parents_hub","label":"Review the clues."},
					{"id":"continue","label":"Not yet."}
				])
			return _dialogue(COMPANION_NAME, "We should ask Petra when we are back in Millbrook.", [
				{"id":"continue","label":"Right."}
			])
		"wren_parents_open_investigation":
			var started := _start_quest(simulation)
			if not bool(started.get("ok", false)) and String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
				return _failure(PETRA_NAME, "The search cannot begin until Wren has shared what she remembers.")
			return _investigation_dialogue(simulation)
		"wren_parents_leave_petra":
			return _dialogue(PETRA_NAME, "Petra nods. “Of course. What did you need?”", [
				{"id":"continue","label":"Nothing else."}
			])
		"wren_parents_postquest":
			return _postquest_petra_dialogue(simulation)
		"wren_parents_hub":
			return _investigation_dialogue(simulation)
		"wren_parents_review":
			return _dialogue(COMPANION_NAME, _evidence_summary(simulation), [
				{"id":"wren_parents_hub","label":"Back to the investigation."}
			])
		"wren_parents_resolve":
			return _resolution_dialogue(simulation)
		"wren_parents_petra_memory":
			return _clue_result(simulation, "petra_memory", "Petra Hollis", "“Mara and Galen Talbot?” Petra frowns, then nods slowly. “Yes. They took winter ledger work for Harl Venn, the freight foreman. Nice pair. Too honest for that job, maybe. They accused him of relief grain going missing, then they were gone within the week.”")
		"wren_parents_village_gossip":
			if not _has_clue(simulation, "petra_memory"):
				return _failure(PETRA_NAME, "Ask Petra what she remembers before canvassing the older residents.")
			return _clue_result(simulation, "village_gossip", "Millbrook residents", "You spend an hour asking older Millbrook residents. Most remember nothing useful, but the retired miller does: Venn’s wagon went north after midnight with two people riding in back. It came home before dawn empty.")
		"wren_parents_chapel_register":
			if not _has_clue(simulation, "village_gossip"):
				return _failure(PETRA_NAME, "The miller’s account points you toward the old chapel book.")
			return _clue_result(simulation, "chapel_register", "Millbrook chapel register", "The chapel’s oldest burial book is badly water-stained. One entry survives clearly enough: “two unknown travelers, man and wife, recovered after thaw; buried together beside the north wall.” The date is only days after the Talbots vanished.")
		"wren_parents_north_switchback":
			if not _has_clue(simulation, "chapel_register"):
				return _failure(PETRA_NAME, "Check the chapel register before following the north-road lead.")
			return _clue_result(simulation, "north_switchback", "Old north switchback", "At the old north switchback, the place is too weathered to tell a clean story, but the old villagers’ directions lead to a collapsed roadside cairn and the remains of a wagon pull-off. Whatever happened here was hidden away from the main road.")
		"wren_parents_insight_coverup":
			if _max_party_skill(simulation, "insight") <= 0.0:
				return _failure(PETRA_NAME, "No one in the party has the Insight needed to read Petra’s hesitation.")
			return _clue_result(simulation, "insight_coverup", "Insight", "You let Petra finish, then wait. She looks toward the chapel instead of at Wren. “Fine. There was more. Two bodies came out of the thaw that spring. The old reeve called them strangers and told everyone to leave it alone. Venn had friends with money. People were frightened.”")
		"wren_parents_council_ledger":
			if _max_party_skill(simulation, "persuasion") <= 0.0 or not _has_clue(simulation, "petra_memory"):
				return _failure(PETRA_NAME, "You need both a reason to ask and the Persuasion to earn Petra’s trust.")
			return _clue_result(simulation, "council_ledger", "Persuasion", "With the Talbots already tied to Venn, you press Petra to trust you with the old council record. She hesitates, then unlocks the chest. The ledger records two unidentified adults recovered at the north switchback in exactly the week Mara and Galen disappeared.")
		"wren_parents_religion_chapel":
			if not _has_knowledge_religion(simulation):
				return _failure(PETRA_NAME, "No one in the party can interpret the chapel’s religious notation.")
			return _clue_result(simulation, "chapel_register", "Knowledge: Religion", "The burial shorthand means more to you than it would to most. The priest used the old paired-knot notation reserved for spouses whose names were unknown, and noted a mended wedding cord embroidered with a single “T”. This was not a random pair of travelers.")
		"wren_parents_nature_switchback":
			if not _has_knowledge_nature(simulation):
				return _failure(PETRA_NAME, "No one in the party has the Nature knowledge needed to reconstruct the site.")
			return _clue_result(simulation, "north_switchback", "Knowledge: Nature", "Years have softened the site, but not erased it. The wagon stopped deliberately on level ground; old axe scars mark where someone fought beside it, and the disturbed slope below is consistent with two bodies dragged away after the struggle. This was an ambush, not a crash or animal attack.")
		"wren_parents_erased_names":
			if _max_party_skill(simulation, "keen_perception") <= 0.0:
				return _failure(PETRA_NAME, "No one in the party has the Keen Perception needed to spot the erased names.")
			return _clue_result(simulation, "erased_names", "Keen Perception", "The council ledger looks ordinary until the light catches shallow scratches in the parchment. Beneath the scraped-out “unknown” entry you can still make out the first strokes of two names: M. Talbot and G. Talbot.")
		"wren_parents_hidden_freight_tally":
			if not _has_stealth_training(simulation):
				return _failure(PETRA_NAME, "No one in the party has the Stealth training needed to enter the sealed records store.")
			return _clue_result(simulation, "hidden_freight_tally", "Stealth", "After dark you slip into the sealed records store without waking the neighbouring cottages. Behind a false stack of spoiled invoices is Venn’s duplicate freight tally: missing relief grain, false weights, and one final payment to two hired hands marked “two witnesses — silence.”")
		"wren_parents_leave_investigation":
			return _dialogue(PETRA_NAME, "Petra nods. “Take your time. There’s no need to force it.”", [
				{"id":"continue","label":"Leave it for now."}
			])
		"wren_parents_resolution_support":
			return _complete_quest(simulation, "support")
		"wren_parents_resolution_restore_names":
			return _complete_quest(simulation, "restore_names")
		"wren_parents_resolution_closure":
			return _complete_quest(simulation, "closure")
	return _failure(PETRA_NAME, "That part of the investigation is no longer available.")


static func _investigation_dialogue(simulation) -> Dictionary:
	var journal: CampaignJournal = simulation.campaign_journal
	var quest_state := journal.quest_state(QUEST_ID)
	if String(quest_state.get("status", "")) == "completed":
		return _postquest_petra_dialogue(simulation)
	if String(quest_state.get("status", "")) != "active":
		var started := _start_quest(simulation)
		if not bool(started.get("ok", false)):
			return _failure(PETRA_NAME, "The investigation could not be opened.")
		quest_state = journal.quest_state(QUEST_ID)
	var clues: Dictionary = quest_state.get("clues", {})
	var count := clues.size()
	var choices: Array[Dictionary] = []
	if count >= MIN_CLUES_TO_RESOLVE:
		choices.append({"id":"wren_parents_resolve","label":"Put the evidence together with Wren. (%d clues)" % count})
	if not clues.has("petra_memory"):
		choices.append({"id":"wren_parents_petra_memory","label":"Ask Petra what she remembers."})
	if clues.has("petra_memory") and not clues.has("village_gossip"):
		choices.append({"id":"wren_parents_village_gossip","label":"Ask around among Millbrook’s older residents."})
	if clues.has("village_gossip") and not clues.has("chapel_register"):
		choices.append({"id":"wren_parents_chapel_register","label":"Search the old chapel burial book."})
	if clues.has("chapel_register") and not clues.has("north_switchback"):
		choices.append({"id":"wren_parents_north_switchback","label":"Walk the old north switchback and look for the site."})
	if _max_party_skill(simulation, "insight") > 0.0 and not clues.has("insight_coverup"):
		choices.append({"id":"wren_parents_insight_coverup","label":"[Insight] Petra is leaving something out."})
	if _max_party_skill(simulation, "persuasion") > 0.0 and clues.has("petra_memory") and not clues.has("council_ledger"):
		choices.append({"id":"wren_parents_council_ledger","label":"[Persuasion] Ask Petra to trust you with the old council records."})
	if _has_knowledge_religion(simulation) and not clues.has("chapel_register"):
		choices.append({"id":"wren_parents_religion_chapel","label":"[Knowledge: Religion] Read the chapel burial notation properly."})
	if _has_knowledge_nature(simulation) and not clues.has("north_switchback"):
		choices.append({"id":"wren_parents_nature_switchback","label":"[Knowledge: Nature] Reconstruct what happened at the north switchback."})
	if _max_party_skill(simulation, "keen_perception") > 0.0 and not clues.has("erased_names"):
		choices.append({"id":"wren_parents_erased_names","label":"[Keen Perception] Examine the old ledger for alterations."})
	if _has_stealth_training(simulation) and not clues.has("hidden_freight_tally"):
		choices.append({"id":"wren_parents_hidden_freight_tally","label":"[Stealth] Slip into the sealed records store after dark."})
	choices.append({"id":"wren_parents_review","label":"Review the evidence."})
	choices.append({"id":"wren_parents_leave_investigation","label":"Leave it for now."})
	var text := "You have %d pieces of evidence. There are several ways to keep digging." % count if count > 0 else "Petra’s expression changes when Wren gives her surname. “Talbot? I haven’t heard that name in years.”"
	return _dialogue(PETRA_NAME, text, choices)


static func _clue_result(simulation, clue_id: String, source: String, text: String) -> Dictionary:
	var journal: CampaignJournal = simulation.campaign_journal
	var chain = RUNTIME_STORE.quest_chain_state_for(simulation)
	var added := chain.add_prerequisite_clue(QUEST_ID, clue_id, source, journal, _world_seconds(simulation))
	if not bool(added.get("ok", false)):
		return _failure(PETRA_NAME, "That evidence cannot be added to the investigation.")
	var quest_state := journal.quest_state(QUEST_ID)
	var clues: Dictionary = quest_state.get("clues", {})
	var clue_count := clues.size()
	quest_state["description"] = "You have enough evidence to reconstruct what happened to Mara and Galen Talbot. Talk it through with Wren." if clue_count >= MIN_CLUES_TO_RESOLVE else "Investigate what happened to Wren’s parents in Millbrook. Evidence found: %d/%d." % [clue_count, MIN_CLUES_TO_RESOLVE]
	journal.quests[QUEST_ID] = quest_state
	var result := _dialogue(PETRA_NAME, text, [
		{"id":"wren_parents_hub","label":"Keep investigating."}
	])
	var definition: Dictionary = chain.prerequisite_for(QUEST_ID)
	var clue_definitions: Dictionary = definition.get("clues", {})
	var clue_definition: Dictionary = clue_definitions.get(clue_id, {})
	result["status_message"] = "Clue found: %s." % String(clue_definition.get("label", clue_id))
	return result


static func _resolution_dialogue(simulation) -> Dictionary:
	var journal: CampaignJournal = simulation.campaign_journal
	var chain = RUNTIME_STORE.quest_chain_state_for(simulation)
	if not chain.can_resolve_prerequisite(QUEST_ID, journal):
		return _failure(COMPANION_NAME, "Find at least four distinct clues before deciding what happened.")
	var quest_state := journal.quest_state(QUEST_ID)
	var clues: Dictionary = quest_state.get("clues", {})
	var count := clues.size()
	var has_proof := clues.has("hidden_freight_tally")
	var has_coverup := clues.has("insight_coverup") or clues.has("erased_names") or clues.has("council_ledger")
	var full_truth := has_proof or (count >= 5 and has_coverup)
	var truth := "Venn’s men killed them at the north switchback. The old reeve helped cover it up. The council ledger has their names scratched out." if full_truth else "Mara and Galen were caught up in Venn’s grain theft. The evidence suggests they died near the north switchback and were buried as unknown travelers. They did not abandon you."
	return _dialogue(COMPANION_NAME, truth + "\n\nWren is quiet for a long time. “All those years I thought maybe they chose not to come back.”", [
		{"id":"wren_parents_resolution_support","label":"“Whatever you want to do with this, I’m with you.”"},
		{"id":"wren_parents_resolution_restore_names","label":"“We can put their names back in the register.”"},
		{"id":"wren_parents_resolution_closure","label":"“At least you finally know what happened.”"}
	])


static func _complete_quest(simulation, resolution_id: String) -> Dictionary:
	var journal: CampaignJournal = simulation.campaign_journal
	var quest_state := journal.quest_state(QUEST_ID)
	if String(quest_state.get("status", "")) != "active":
		return _failure(COMPANION_NAME, "The Long Silence has already been resolved.")
	var chain = RUNTIME_STORE.quest_chain_state_for(simulation)
	if not chain.can_resolve_prerequisite(QUEST_ID, journal):
		return _failure(COMPANION_NAME, "Find at least four distinct clues before resolving the investigation.")
	var clues: Dictionary = quest_state.get("clues", {})
	var count := clues.size()
	var full_truth := clues.has("hidden_freight_tally") or (count >= 5 and (clues.has("insight_coverup") or clues.has("erased_names") or clues.has("council_ledger")))
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	var player: CharacterState = simulation.get_character("player")
	var resolved := chain.resolve_prerequisite(QUEST_ID, resolution_id, journal, relationships, _world_seconds(simulation), player)
	if not bool(resolved.get("ok", false)):
		return _failure(COMPANION_NAME, "That resolution is no longer available.")
	var relationship_delta: Dictionary = {}
	var reason := ""
	var closing_line := ""
	match resolution_id:
		"support":
			relationship_delta = {"approval":7.0 if full_truth else 5.0,"trust":18.0 if full_truth else 14.0,"familiarity":5.0 if full_truth else 3.0}
			reason = "stood beside Wren while uncovering the truth about her parents"
			closing_line = "Wren nods once, eyes fixed on the chapel wall. “Then we do it my way. But… stay for this bit.”"
		"restore_names":
			relationship_delta = {"approval":8.0 if full_truth else 6.0,"trust":16.0 if full_truth else 13.0,"familiarity":5.0 if full_truth else 3.0}
			reason = "helped restore Mara and Galen Talbot’s names to Millbrook’s record"
			closing_line = "“Yeah,” Wren says. “They get their names back. Whatever else happened, they get that.”"
		"closure":
			relationship_delta = {"approval":4.0 if full_truth else 3.0,"trust":14.0 if full_truth else 11.0,"familiarity":5.0 if full_truth else 3.0}
			reason = "helped Wren learn what happened to her parents"
			closing_line = "Wren lets out a breath she seems to have been holding for years. “Knowing hurts. Not knowing was worse.”"
	var event_key := "parents_investigation:" + resolution_id
	relationships.record_event(COMPANION_ID, event_key, relationship_delta, reason)
	var arc = RUNTIME_STORE.wren_arc_state_for(simulation)
	arc.sync_story_events(relationships)
	var xp_reward := 300 if full_truth else 200
	if player != null:
		player.experience += xp_reward
	quest_state = journal.quest_state(QUEST_ID)
	quest_state["full_truth"] = full_truth
	quest_state["names_restored"] = resolution_id == "restore_names"
	quest_state["description"] = "You uncovered the truth about Mara and Galen Talbot and gave Wren the closure she had been denied." if full_truth else "You found enough evidence to establish that Mara and Galen Talbot died near Millbrook and did not abandon Wren."
	quest_state["completed_at"] = _world_seconds(simulation)
	journal.quests[QUEST_ID] = quest_state
	journal.set_world_flag("wren_parents_names_restored", resolution_id == "restore_names")
	var result := _dialogue(COMPANION_NAME, closing_line, [
		{"id":"continue","label":"Stay with her a while."}
	])
	result["status_message"] = "Companion quest complete: The Long Silence.%s" % (" Full truth uncovered." if full_truth else "")
	result["xp_reward"] = xp_reward
	return result


static func _postquest_petra_dialogue(simulation) -> Dictionary:
	var quest_state := simulation.campaign_journal.quest_state(QUEST_ID)
	var text := "Petra has had the chapel and council records amended: Mara and Galen Talbot are no longer listed as unknown." if bool(quest_state.get("names_restored", false)) else "Petra keeps her voice low. “I’m sorry it took this long for the truth to come out.”"
	return _dialogue(PETRA_NAME, text, [
		{"id":"continue","label":"Thank you."}
	])


static func _has_clue(simulation, clue_id: String) -> bool:
	var quest_state := simulation.campaign_journal.quest_state(QUEST_ID)
	var clues: Dictionary = quest_state.get("clues", {})
	return clues.has(clue_id)


static func _evidence_summary(simulation) -> String:
	var quest_state := simulation.campaign_journal.quest_state(QUEST_ID)
	var clues: Dictionary = quest_state.get("clues", {})
	var definition: Dictionary = RUNTIME_STORE.quest_chain_state_for(simulation).prerequisite_for(QUEST_ID)
	var clue_definitions: Dictionary = definition.get("clues", {})
	var clue_order: Array = quest_state.get("clue_order", [])
	if clue_order.is_empty():
		return "You have not found anything solid yet."
	var lines: Array[String] = []
	for clue_id_value in clue_order:
		var clue_id := String(clue_id_value)
		var clue: Dictionary = clue_definitions.get(clue_id, {})
		lines.append("• " + String(clue.get("label", clue_id)))
	return "\n".join(lines)


static func _record_story_event(simulation, event_key: String, delta: Dictionary, reason: String) -> void:
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	relationships.record_event(COMPANION_ID, event_key, delta, reason)
	var arc = RUNTIME_STORE.wren_arc_state_for(simulation)
	arc.sync_story_events(relationships)


static func _start_quest(simulation) -> Dictionary:
	var journal: CampaignJournal = simulation.campaign_journal
	var eligible := bool(journal.world_flag("wren_parents_shared", false)) or bool(journal.world_flag("wren_parents_search_promised", false)) or bool(journal.world_flag("wren_parents_reached_millbrook", false))
	if not eligible:
		return {"ok":false,"reason":"wren_has_not_shared_the_story"}
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	var chain = RUNTIME_STORE.quest_chain_state_for(simulation)
	return chain.start_prerequisite(QUEST_ID, journal, _party_ids(simulation), relationships, _world_seconds(simulation))


static func _has_wren(simulation) -> bool:
	if simulation == null:
		return false
	var ids := _party_ids(simulation)
	return ids.has(COMPANION_ID) or ids.has("companion_" + COMPANION_ID)


static func _party_ids(simulation) -> Array[String]:
	var ids: Array[String] = []
	if simulation == null:
		return ids
	for member_id_value in simulation.get_party_member_ids():
		var member_id := String(member_id_value)
		if not ids.has(member_id):
			ids.append(member_id)
	return ids


static func _max_party_skill(simulation, skill_id: String) -> float:
	var best := 0.0
	var ids := _party_ids(simulation)
	if not ids.has("player"):
		ids.append("player")
	for member_id in ids:
		var member: CharacterState = simulation.get_character(member_id)
		if member == null:
			continue
		best = maxf(best, float(member.skills.get(skill_id, 0.0)))
	return best


static func _has_knowledge_religion(simulation) -> bool:
	return _party_has_skill(simulation, ["knowledge_religion"])


static func _has_knowledge_nature(simulation) -> bool:
	return _party_has_skill(simulation, ["druid_knowledge_nature","elf_knowledge_nature"])


static func _has_stealth_training(simulation) -> bool:
	return _party_has_skill(simulation, ["stealth_rogue","stealth_agility"])


static func _party_has_skill(simulation, skill_ids: Array[String]) -> bool:
	var ids := _party_ids(simulation)
	if not ids.has("player"):
		ids.append("player")
	for member_id in ids:
		var member: CharacterState = simulation.get_character(member_id)
		if member == null:
			continue
		for skill_id in skill_ids:
			if float(member.skills.get(skill_id, 0.0)) > 0.0:
				return true
	return false


static func _world_seconds(simulation) -> float:
	if simulation != null and simulation.clock != null:
		return float(simulation.clock.world_seconds)
	return 0.0


static func _dialogue(speaker: String, text: String, choices: Array[Dictionary]) -> Dictionary:
	return {
		"handled":true,
		"ok":true,
		"dialogue":{
			"speaker":speaker,
			"text":text,
			"choices":choices
		}
	}


static func _failure(speaker: String, text: String) -> Dictionary:
	return {
		"handled":true,
		"ok":false,
		"reason":"quest_dialogue_unavailable",
		"dialogue":{
			"speaker":speaker,
			"text":text,
			"choices":[{"id":"continue","label":"Understood."}]
		}
	}
