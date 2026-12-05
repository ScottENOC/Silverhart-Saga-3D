class_name WrenCrownQuietHandQuestDialogueService
extends RefCounted
## Source-backed port of Hex-crpg/wrenCrownQuietHand.js.
## Uses the campaign journal and shared Wren arc/relationship stores; actor
## placement remains owned by the campaign map and the named-NPC registry.

const QUEST_ID := "wren_crown_quiet_hand"
const PREVIOUS_ID := "wren_price_of_silence"
const WREN_ID := "wren_talbot"
const ARCHIVIST_ID := "crown_archivist_merra_vale"
const COMPTROLLER_ID := "elspeth_vane"
const QUEEN_IDS := ["silverhart_queen", "queen_seraphine_corrin", "silverhart_queen_human_female", "queen_seraphine"]
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

const CLUES := {
	"office_index": {
		"label": "The Central Discretion index survives",
		"text": "The Crown Transport Office index lists Venn’s Millbrook file under “Relief Continuity — Central Discretion”. The underlying docket was sealed rather than destroyed."
	},
	"royal_access": {
		"label": "The Queen authorises the old docket to be opened",
		"text": "The current Crown grants access to the sealed transport docket. Whatever a previous administration hid, the present Queen will not keep it closed merely because it is embarrassing."
	},
	"signed_docket": {
		"label": "Elspeth Vane authorised the reimbursement",
		"text": "The sealed docket bears former Crown Transport Comptroller Elspeth Vane’s countersign authorising reimbursement of Ironbond’s “witness settlement” to Harl Venn."
	},
	"suppression_order": {
		"label": "The Crown office knew the witnesses were dead",
		"text": "A later memorandum notes that “the two Millbrook civilian witnesses are deceased” and orders the matter absorbed into relief-contract losses to avoid interruption of grain shipments. The office did not order the murders, but knowingly buried them afterwards."
	},
	"confession": {
		"label": "Elspeth Vane admits why she buried the truth",
		"text": "Vane admits she learned Venn’s witnesses had been killed and concealed the reimbursement. She says exposing it during the shortage would have collapsed the Crown/Ironbond relief contract and delayed grain shipments; she chose institutional continuity over justice for two murdered people."
	}
}

const ARCHIVIST_INDEX_TEXT := "Merra runs a finger down a cracked index volume until she stops on a faded entry. “There. Relief Continuity, Millbrook district. Central Discretion.” Her expression changes. “The file was not destroyed. It was transferred to the sealed Crown series.”\n\nWren lets out a humourless laugh. “So somebody thought it worth hiding properly.”"
const DOCKET_TEXT := "The seal breaks with less drama than Wren seems to expect. The first page is an authorisation signed by Elspeth Vane, then Crown Transport Comptroller: reimburse Ironbond’s “witness settlement” and keep the Millbrook relief route uninterrupted.\n\nThe second page is worse. Dated after Mara and Galen’s deaths: “Two civilian witnesses deceased. No further local inquiry. Absorb settlement into relief-contract losses. Disclosure risks suspension of grain carriage.”\n\nMerra goes pale. Wren does not. “She knew,” Wren says. “Maybe not before. But after. She knew exactly what Venn had bought, and she buried it.”"
const VANE_OPENING := "Vane does not deny the signature. “There were shortages in four districts. Ironbond was threatening to suspend carriage while the Crown investigated missing grain. Then Venn’s message arrived: his witnesses were dead, the local matter contained, the route could continue if his settlement was honoured.”\n\nWren’s voice is flat. “My parents. You mean my parents.”\n\nVane closes her eyes. “Yes.”"
const VANE_CONFESSION := "“I knew after they were dead,” Vane says. “I did not order it. I did not know Venn would kill them. And when I learned what he had done, I chose not to stop the grain contract long enough to expose it. I told myself thousands of people needed those wagons more than two dead people needed justice.”\n\nWren stares at her. “Mum would have hated that argument.”\n\n“I know,” Vane says quietly."

static func _journal(simulation: WorldSimulation) -> CampaignJournal:
	return simulation.campaign_journal if simulation != null else null


static func _has_wren(simulation: WorldSimulation) -> bool:
	return simulation != null and simulation.get_party_member_ids().has(WREN_ID)


static func _can_start(simulation: WorldSimulation) -> bool:
	if simulation == null or simulation.campaign_journal == null or not _has_wren(simulation):
		return false
	var previous := simulation.campaign_journal.quest_state(PREVIOUS_ID)
	return String(previous.get("status", "")) == "completed" and String(previous.get("stage", "")) == "silverhart_lead"


static func _state(simulation: WorldSimulation) -> Dictionary:
	return _journal(simulation).quest_state(QUEST_ID) if _journal(simulation) != null else {}


static func _start(simulation: WorldSimulation) -> Dictionary:
	var journal := _journal(simulation)
	if journal == null:
		return {"ok":false,"reason":"missing_campaign"}
	if not _can_start(simulation):
		return {"ok":false,"reason":"previous_chapter_incomplete_or_wren_absent"}
	if journal.quest_state(QUEST_ID).is_empty():
		if not journal.quest_definitions.has(QUEST_ID):
			var registered := journal.register_quest_definition({
				"id":QUEST_ID,
				"title":"The Crown’s Quiet Hand",
				"description":"Follow the Central Discretion lead into Silverhart and discover who authorised the Crown Transport Office reimbursement of Harl Venn’s witness payment.",
				"prerequisites":[PREVIOUS_ID],
				"objectives":[{"id":"resolution","description":"Find the sealed Crown docket, confront its authorising comptroller, and decide what justice requires.","target":1.0,"required":true}]
			})
			if not bool(registered.get("ok", false)):
				return registered
		var started := journal.start_quest(QUEST_ID)
		if not bool(started.get("ok", false)):
			return started
		var q := journal.quest_state(QUEST_ID)
		q["stage"] = "find_archive"
		q["clues"] = {}
		q["clue_order"] = []
		q["choice_keys"] = []
		q["description"] = "Take the Central Discretion lead to Silverhart and find the Crown Transport Office record that reimbursed Ironbond for Venn’s witness payment."
		journal.quests[QUEST_ID] = q
	return {"ok":true,"quest_started":true,"quest_id":QUEST_ID}


static func _add_clue(simulation: WorldSimulation, clue_id: String, source: String = "") -> bool:
	var journal := _journal(simulation)
	if journal == null:
		return false
	var q := journal.quest_state(QUEST_ID)
	var spec: Dictionary = CLUES.get(clue_id, {})
	if q.is_empty() or spec.is_empty():
		return false
	var clues: Dictionary = q.get("clues", {})
	if clues.has(clue_id):
		return false
	clues[clue_id] = {"found":true,"source":source,"text":String(spec.get("text", "")),"at":simulation.clock.world_seconds}
	q["clues"] = clues
	var order: Array = q.get("clue_order", [])
	order.append(clue_id)
	q["clue_order"] = order
	match clue_id:
		"office_index":
			q["stage"] = "seek_access"
			q["description"] = "The old transport docket survives under seal. Ask Queen Seraphine for authority to open the Relief Continuity — Central Discretion file."
		"royal_access":
			q["stage"] = "read_docket"
			q["description"] = "The Queen has authorised the sealed transport docket to be opened. Return to Crown Archivist Merra Vale."
		"suppression_order":
			q["stage"] = "confront_vane"
			q["description"] = "The docket proves Elspeth Vane reimbursed Venn’s payment and later buried the Talbots’ deaths. Confront the former Crown Transport Comptroller."
		"confession":
			q["stage"] = "reckoning"
			q["description"] = "Elspeth Vane admits she knowingly buried the Talbots’ murder to protect the relief contract. Decide with Wren what justice should mean now."
	journal.quests[QUEST_ID] = q
	return true


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker":speaker,"text":body,"choices":choices}


static func dialogue_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if companion_id.trim_prefix("companion_") != WREN_ID or not _has_wren(simulation):
		return {}
	var q := _state(simulation)
	if q.is_empty() and _can_start(simulation):
		return {"choices":[{"id":"wren_crown_start","label":"Follow the Central Discretion lead in Silverhart."}]}
	if String(q.get("status", "")) != "active":
		return {}
	return {"choices":[{"id":"wren_crown_hub","label":"Talk about the Crown Transport trail."}]}


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var q := _state(simulation)
	if q.is_empty():
		if npc_id == ARCHIVIST_ID and _can_start(simulation):
			return _dialogue("Crown Archivist Merra Vale", "The archivist studies Wren’s copied reference. “Central Discretion. That is an old Crown Transport classification. Let me see what the index still holds.”", [{"id":"wren_crown_start","label":"Follow the reference."}])
		return {}
	if String(q.get("status", "")) != "active":
		return {}
	var clues: Dictionary = q.get("clues", {})
	if npc_id in [ARCHIVIST_ID, "crown_archivist_merra_vale_human_female"]:
		if not clues.has("office_index"):
			return _dialogue("Crown Archivist Merra Vale", ARCHIVIST_INDEX_TEXT, [{"id":"wren_crown_index_found","label":"Ask who can open a sealed Crown file."}])
		if not clues.has("royal_access"):
			var options: Array[Dictionary] = [{"id":"conversation_end","label":"We will bring you Crown authority."}]
			options.append({"id":"wren_crown_archivist_context","label":"[Knowledge/Persuasion] Was this kind of seal routine?"})
			return _dialogue("Crown Archivist Merra Vale", "“I can show you the index. I cannot break a Crown seal because you have a compelling story. Bring authority and I will put the whole ugly thing on the table.”", options)
		if not clues.has("suppression_order"):
			return _dialogue("Crown Archivist Merra Vale", DOCKET_TEXT, [{"id":"wren_crown_docket_opened","label":"Where is Elspeth Vane now?"}])
		return _dialogue("Crown Archivist Merra Vale", "Merra keeps the docket open on the desk. “Vane’s countersign and suppression memorandum are both here. No interpretation needed.”", [{"id":"conversation_end","label":"We have what we need."}])
	if npc_id in [COMPTROLLER_ID, "elspeth_vane_human_female"]:
		if not clues.has("suppression_order"):
			return {}
		if clues.has("confession"):
			return _dialogue("Elspeth Vane", "Elspeth looks older than she did before the confrontation. “I signed it. I buried it. Nothing I say now makes those verbs smaller.”", [{"id":"conversation_end","label":"No. It does not."}])
		return _dialogue("Elspeth Vane", VANE_OPENING, [
			{"id":"wren_crown_vane_accuse","label":"“You knew they had been murdered and you paid the bill anyway.”"},
			{"id":"wren_crown_vane_regret","label":"“Would you make the same choice now?”"}
		])
	if npc_id in QUEEN_IDS and String(q.get("stage", "")) == "seek_access" and not clues.has("royal_access"):
		return _dialogue("Queen Seraphine Corrin", "The Queen’s attention sharpens when Wren lays the old Crown Transport reference before her.", [{"id":"wren_crown_royal_access","label":"Ask her to open the sealed Relief Continuity — Central Discretion docket."}])
	return {}


static func _apply_wren_choice(simulation: WorldSimulation, key: String, relationship: Dictionary, arc_delta: Dictionary = {}, affinity: Dictionary = {}) -> void:
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	if relationships != null:
		relationships.record_event(WREN_ID, "wren_crown:" + key, relationship.merged(affinity, true), "responded during The Crown’s Quiet Hand")
	var arc = RUNTIME_STORE.wren_arc_state_for(simulation)
	if arc != null and not arc_delta.is_empty():
		arc.apply_story_event("crown_quiet_hand:" + key, relationships)


static func _mark_once(simulation: WorldSimulation, key: String) -> bool:
	var journal := _journal(simulation)
	var q := journal.quest_state(QUEST_ID)
	var keys: Array = q.get("choice_keys", [])
	if keys.has(key):
		return false
	keys.append(key)
	q["choice_keys"] = keys
	journal.quests[QUEST_ID] = q
	return true


static func resolve_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	var choice_id := String(choice.get("id", ""))
	if not choice_id.begins_with("wren_crown_"):
		return {"handled":false,"ok":false,"reason":"unknown_choice"}
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	if not _has_wren(simulation):
		return {"handled":true,"ok":false,"status_message":"Wren needs to be with you to continue her investigation."}
	var journal := simulation.campaign_journal
	var q := _state(simulation)
	match choice_id:
		"wren_crown_start":
			var started := _start(simulation)
			if not bool(started.get("ok", false)):
				return {"handled":true,"ok":false,"reason":String(started.get("reason", "cannot_start"))}
			return {"handled":true,"ok":true,"dialogue":_dialogue("Wren Talbot", "Wren unfolds the Reddale copy on a Silverhart bench and taps the reimbursement line. “Crown Transport Office. Central Discretion. Funny name for paying back the people who paid to have Mum and Dad killed.” She looks toward the civic quarter. “I know Venn ordered it. I know Ironbond moved the money. I want the name of the person here who decided two dead people were an accounting problem.”", [
				{"id":"wren_crown_intro_record","label":"“Then we follow the record all the way to the person who signed it.”"},
				{"id":"wren_crown_intro_agency","label":"“This time, you decide what we do when we find them.”"}
			])}
		"wren_crown_intro_record":
			if _mark_once(simulation, "intro_record"):
				_apply_wren_choice(simulation, "intro_record", {"approval":2,"trust":4,"familiarity":2}, {"personalLoyalty":-2,"mercy":2}, {"friendship":3,"romantic_bond":2})
			return {"handled":true,"ok":true,"dialogue":_dialogue("Wren Talbot", "Wren nods. “Then we follow the signature. No more guessing.”", [{"id":"conversation_end","label":"Let's go."}])}
		"wren_crown_intro_agency":
			if _mark_once(simulation, "intro_agency"):
				_apply_wren_choice(simulation, "intro_agency", {"approval":3,"trust":7,"familiarity":3}, {"mercy":2}, {"friendship":5,"romantic_bond":2})
			return {"handled":true,"ok":true,"dialogue":_dialogue("Wren Talbot", "“This time, you decide what we do when we find them.”", [{"id":"conversation_end","label":"Then we will decide together."}])}
		"wren_crown_hub":
			return {"handled":true,"ok":true,"dialogue":_hub(simulation)}
		"wren_crown_index_found":
			_add_clue(simulation, "office_index", ARCHIVIST_ID)
			return {"handled":true,"ok":true,"dialogue":_dialogue("Crown Archivist Merra Vale", "“The monarch, the Chancellor, or a court order. For a file this old, the Queen is the cleanest route. If she says open it, I open it.”", [{"id":"conversation_end","label":"Then we ask her."}]),"status_message":"Clue found: The Central Discretion index survives."}
		"wren_crown_archivist_context":
			if _mark_once(simulation, "archivist_context"):
				_apply_wren_choice(simulation, "archivist_context", {"trust":1,"familiarity":1})
			return {"handled":true,"ok":true,"dialogue":_dialogue("Crown Archivist Merra Vale", "Merra lowers her voice. “No. Routine transport files were never sealed this way. Someone used a Crown-level discretion power, and somebody after them chose to preserve the file under seal rather than erase it. That usually means they expected a future audit.”", [{"id":"conversation_end","label":"Useful."}])}
		"wren_crown_royal_access":
			if not clues_has(q, "office_index") or not _add_clue(simulation, "royal_access", "Queen Seraphine Corrin"):
				return {"handled":true,"ok":false,"reason":"royal_access_not_available"}
			return {"handled":true,"ok":true,"dialogue":_dialogue("Queen Seraphine Corrin", "The Queen reads the copied Reddale line twice. “This predates my administration. That is not a reason to protect it.” She writes a short order and seals it. “Merra Vale is authorised to open the transport docket in your presence. If a Crown office helped bury murder, I would rather learn it from the record than from the next scandal.”", [{"id":"conversation_end","label":"Thank you, Your Majesty."}])}
		"wren_crown_docket_opened":
			if not clues_has(q, "royal_access"):
				return {"handled":true,"ok":false,"reason":"royal_access_required"}
			_add_clue(simulation, "signed_docket", "Crown Transport sealed docket")
			_add_clue(simulation, "suppression_order", "Crown Transport sealed docket")
			return {"handled":true,"ok":true,"dialogue":_dialogue("Crown Archivist Merra Vale", "“Vane is retired. Wealthy quarter. She still advises three transport charities and complains about the stairs at court. She is very much alive.”", [{"id":"conversation_end","label":"Then we talk to her."}]),"status_message":"Clue found: The Crown office knew the witnesses were dead."}
		"wren_crown_vane_accuse":
			if not clues_has(q, "suppression_order"):
				return {"handled":true,"ok":false,"reason":"suppression_order_required"}
			_add_clue(simulation, "confession", "Elspeth Vane, confronted with the sealed docket")
			var confession_ack := "[Insight] She is not lying about when she learned." if _max_skill(simulation, "insight") > 0 else "The distinction is clear."
			return {"handled":true,"ok":true,"dialogue":_dialogue("Elspeth Vane", VANE_CONFESSION, [{"id":"wren_crown_vane_accuse_ack","label":confession_ack}])}
		"wren_crown_vane_accuse_ack":
			if not clues_has(q, "confession"):
				return {"handled":true,"ok":false,"reason":"confession_required"}
			return {"handled":true,"ok":true,"dialogue":_reckoning(simulation)}
		"wren_crown_vane_regret":
			if not clues_has(q, "suppression_order"):
				return {"handled":true,"ok":false,"reason":"suppression_order_required"}
			if _mark_once(simulation, "vane_regret"):
				_apply_wren_choice(simulation, "vane_regret", {"trust":3,"familiarity":2}, {"mercy":2})
			_add_clue(simulation, "confession", "Elspeth Vane, asked to account for the decision")
			return {"handled":true,"ok":true,"dialogue":_dialogue("Elspeth Vane", "Vane answers slowly. “No. Not because fewer people would be hungry. Because I spent twenty years learning that every institution has a sentence for making the person in front of you disappear into a larger number. Mine was continuity of supply.”", [{"id":"conversation_end","label":"Wren has heard enough."}])}
		"wren_crown_resolve_public_inquiry":
			return _complete(simulation, "public_inquiry")
		"wren_crown_resolve_restore_names":
			return _complete(simulation, "restore_names")
		"wren_crown_resolve_wren_decides":
			return _complete(simulation, "wren_decides")
		"wren_crown_resolve_bury_for_stability":
			return _complete(simulation, "bury_for_stability")
	return {"handled":true,"ok":false,"reason":"unknown_choice"}


static func clues_has(state: Dictionary, clue_id: String) -> bool:
	return Dictionary(state.get("clues", {})).has(clue_id)


static func _hub(simulation: WorldSimulation) -> Dictionary:
	var q := _state(simulation)
	if String(q.get("stage", "")) == "reckoning":
		return _reckoning(simulation)
	var directions := {
		"find_archive":"The Crown Transport records should be in Silverhart’s civic quarter. Find Crown Archivist Merra Vale.",
		"seek_access":"The sealed docket needs Crown authority. Ask Queen Seraphine to open the old Relief Continuity — Central Discretion file.",
		"read_docket":"Return to Crown Archivist Merra Vale with the Queen’s authority.",
		"confront_vane":"The docket names former Comptroller Elspeth Vane. She lives in Silverhart’s wealthy quarter."
	}
	var clue_names := PackedStringArray()
	for clue_id in q.get("clue_order", []):
		clue_names.append(String(CLUES.get(String(clue_id), {}).get("label", clue_id)))
	return _dialogue("Wren Talbot", String(directions.get(String(q.get("stage", "")), q.get("description", ""))) + ("\n\nEvidence: " + ", ".join(clue_names) if not clue_names.is_empty() else ""), [{"id":"conversation_end","label":"Understood."}])


static func _reckoning(simulation: WorldSimulation) -> Dictionary:
	return _dialogue("Wren Talbot", "Outside Vane’s house, Wren finally looks shaken. “So that’s it. Venn killed them because they caught him. Ironbond carried the payment. Vane found out after and decided hungry strangers mattered more than two murdered witnesses.” She rubs both hands over her face. “I thought finding the last name would make this simple.”", [
		{"id":"wren_crown_resolve_public_inquiry","label":"“We put everything before the Queen and ask for a public inquiry.”"},
		{"id":"wren_crown_resolve_restore_names","label":"“Make Vane swear the truth into the record. Restore your parents’ names. Punishment does not have to be the only point.”"},
		{"id":"wren_crown_resolve_wren_decides","label":"“This is your family. You decide, and I will stand beside the choice.”"},
		{"id":"wren_crown_resolve_bury_for_stability","label":"“Exposing this now could damage relief work that has nothing to do with Vane. We know the truth; we can leave the institution intact.”"}
	])


static func _complete(simulation: WorldSimulation, requested: String) -> Dictionary:
	var journal := simulation.campaign_journal
	var q := journal.quest_state(QUEST_ID)
	if String(q.get("status", "")) != "active" or not clues_has(q, "confession"):
		return {"handled":true,"ok":false,"reason":"confession_required"}
	var effective := requested
	if requested == "wren_decides":
		var arc = RUNTIME_STORE.wren_arc_state_for(simulation)
		var mercy := float(arc.wren.get("mercy", 0.0)) if arc != null else 0.0
		effective = "restore_names" if mercy >= 25.0 else "public_inquiry"
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	var arc = RUNTIME_STORE.wren_arc_state_for(simulation)
	var rel_delta := {}
	var affinity_delta := {}
	var arc_delta := {}
	var reason := ""
	var line := ""
	match requested:
		"public_inquiry":
			rel_delta = {"approval":5,"trust":9,"familiarity":5}
			affinity_delta = {"friendship":6,"romantic_bond":3}
			arc_delta = {"personalLoyalty":-4,"mercy":4}
			reason = "chose a public record and institutional accountability for the Talbots’ cover-up"
			line = "The Crown opens a formal inquiry into the old Transport Office cover-up. Mara and Galen Talbot are restored to the record as murdered witnesses, not missing travellers."
		"restore_names":
			rel_delta = {"approval":6,"trust":10,"familiarity":5}
			affinity_delta = {"friendship":7,"romantic_bond":3}
			arc_delta = {"personalLoyalty":-2,"mercy":8}
			reason = "put the Talbots’ names and a sworn confession ahead of maximum punishment"
			line = "Elspeth Vane gives a sworn confession and the Crown corrects the Talbots’ record. Wren chose truth and restoration without demanding the harshest possible punishment."
		"wren_decides":
			rel_delta = {"approval":7,"trust":12,"familiarity":6}
			affinity_delta = {"friendship":8,"romantic_bond":4}
			arc_delta = {"mercy":3}
			reason = "trusted Wren to choose what justice for her parents meant once she finally had the truth"
			line = "Wren makes the final choice herself. The Crown records the truth about Mara and Galen, without pretending the decision can undo what happened."
		"bury_for_stability":
			rel_delta = {"approval":-12,"trust":-14,"familiarity":4}
			affinity_delta = {"friendship":-8,"romantic_bond":-6}
			arc_delta = {"personalLoyalty":2,"mercy":-3}
			reason = "accepted institutional stability as a reason to keep the Talbots’ cover-up out of the record"
			line = "You chose not to expose the old Crown Transport cover-up. Wren finally knows what happened, but the official record remains a lie."
	if relationships != null:
		relationships.record_event(WREN_ID, "wren_crown:resolution:" + requested, rel_delta.merged(affinity_delta, true), reason)
	if arc != null:
		arc.apply_story_event("crown_quiet_hand:resolution:" + requested, relationships)
	var decision := journal.record_decision(QUEST_ID, "resolution", requested)
	if not bool(decision.get("ok", false)):
		return {"handled":true,"ok":false,"reason":"decision_record_failed"}
	journal.set_objective_progress(QUEST_ID, "resolution", 1.0)
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return {"handled":true,"ok":false,"reason":"quest_completion_failed"}
	q = journal.quest_state(QUEST_ID)
	q["stage"] = "completed"
	q["chapter_stage"] = "completed"
	q["resolution"] = requested
	q["effective_resolution"] = effective
	q["wrenDecision"] = effective if requested == "wren_decides" else ""
	q["wren_decision"] = effective if requested == "wren_decides" else ""
	q["completed_at"] = simulation.clock.world_seconds
	q["completedAt"] = simulation.clock.world_seconds
	q["parents_officially_restored"] = requested != "bury_for_stability"
	q["description"] = line
	journal.quests[QUEST_ID] = q
	journal.world_flags["wren_talbot_names_restored"] = requested != "bury_for_stability"
	if effective == "public_inquiry":
		q["publicInquiry"] = true
		journal.quests[QUEST_ID] = q
		journal.world_flags["wren_crown_public_inquiry"] = true
		journal.world_flags["crown_transport_scandal_exposed"] = true
		journal.adjust_faction_reputation("silverhart_kingdom", 3.0, 6.0, "opened a formal inquiry into the Crown Transport Office cover-up")
	elif effective == "restore_names":
		q["swornConfession"] = true
		journal.quests[QUEST_ID] = q
		journal.world_flags["wren_crown_sworn_confession"] = true
	elif effective == "bury_for_stability":
		q["coverupContinues"] = true
		journal.quests[QUEST_ID] = q
		journal.world_flags["wren_crown_coverup_continues"] = true
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		player.experience += 350
	return {"handled":true,"ok":true,"quest_completed":true,"quest_id":QUEST_ID,"resolution":requested,"effective_resolution":effective,"xp_reward":350,"status_message":"Companion quest complete: The Crown’s Quiet Hand.","dialogue":_aftermath(simulation, requested)}


static func _max_skill(simulation: WorldSimulation, skill_id: String) -> int:
	if simulation == null:
		return 0
	var highest := 0
	for character_id in simulation.get_party_member_ids():
		var character := simulation.get_character(String(character_id))
		if character == null:
			continue
		highest = maxi(highest, int(character.skills.get(skill_id, 0)))
	return highest


static func _aftermath(simulation: WorldSimulation, outcome: String) -> Dictionary:
	var arc = RUNTIME_STORE.wren_arc_state_for(simulation)
	var secure := float(arc.wren.get("security", 0.0)) >= 15.0 if arc != null else false
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	var romantic := false
	if relationships != null:
		var interpretation: Dictionary = relationships.interpret_relationship(WREN_ID)
		romantic = String(interpretation.get("mode", "")) == "romantic" or float(interpretation.get("romanticBond", 0.0)) >= 45.0
	var opening := "Later, Wren turns Mara and Galen’s corrected record over in her hands. “They didn’t leave me.” She says it carefully, as if testing every word. “I know that sounds obvious now. But I spent years treating being left and having someone taken from you like they were the same thing. Like if I held on hard enough, I could stop either one happening.”"
	var ending := " She looks at you. “If I ever ask you to stay, I want it to be because we both choose it. Not because leaving would make you them, and not because staying proves you love me.”" if romantic and secure else (" Her fingers find yours. “I know loving somebody is not a contract against losing them. Knowing it and feeling it are apparently two different bloody skills. I’m working on the second one.”" if romantic else (" She gives a small, tired smile. “People can leave and still have loved you. People can stay and still fail you. I think I’m finally allowed to judge the actual thing instead of the fear underneath it.”" if secure else " She exhales. “I know what happened now. I’m not promising that fixes every stupid thing I learned from not knowing. But at least I’m arguing with the truth instead of a ghost.”"))
	return _dialogue("Wren Talbot", opening + ending, [{"id":"conversation_end","label":"Stay with her a while."}])
