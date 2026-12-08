class_name MirabelUnquietConcordanceContent
extends RefCounted
## Source-backed port of Hex-crpg/mirabelUnquietConcordance.js.
## The recovered spider-ruin folio, archive restrictions and four resolutions
## are persisted in CampaignJournal; relationship and arc changes are idempotent.

const QUEST_ID := "mirabel_unquiet_concordance"
const COMPANION_ID := "mirabel_quill"
const COMPANION_NAME := "Mirabel Quill"
const CORVIN_IDS := ["corvin_ashe_guildmaster", "corvin_ashe", "thieves_guildmaster"]
const THESSALY_IDS := ["court_wizard_thessaly", "royal_wizard"]
const MIRELLA_ID := "mirella_thorn"
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const ARC_STATE = preload("res://scripts/simulation/mirabel_character_arc_state.gd")
const DECISION_ANTICIPATION = preload("res://scripts/simulation/companion_decision_anticipation_service.gd")

const CLUES := {
	"ruin_folio":{
		"label":"The spider-ruin folio is part of the Concordance of Last Echoes",
		"text":"The damaged book Mirabel recovered is a surviving section of the Concordance of Last Echoes, a serious magical study of the impressions people and creatures leave behind after death. Several pages point to a restricted Silverhart appendix that is missing from this copy."
	},
	"dealer_provenance":{
		"label":"The Concordance was withdrawn from ordinary sale",
		"text":"Corvin Ashe recognises the title. Silverhart copies were withdrawn from ordinary sale after later scholars used its echo-preservation method as the basis for increasingly dangerous binding experiments."
	},
	"court_catalogue":{
		"label":"The royal archive still holds the restricted appendix",
		"text":"Court Wizard Thessaly confirms the royal archive keeps the missing appendix under restriction. The original method anchors a fading magical echo into a prepared object; the dangerous later work begins when an echo stops being treated as an echo and starts being treated as a person to be held."
	},
	"cult_parallel":{
		"label":"The theory overlaps with the Vessel-Seeker’s soul-binding work",
		"text":"Comparing the Concordance with known necromantic signs makes the family resemblance obvious. The book is not itself a necromantic manual, but its anchoring geometry is one of the conceptual building blocks a phylactery-maker could extend into true soul binding."
	},
	"restricted_appendix":{
		"label":"You obtained a transcription of the restricted appendix",
		"text":"You now have the missing appendix: enough to preserve the scholarship, restrict or destroy the dangerous method, or deliberately test a constrained form of it."
	}
}

const RESOLUTIONS := {
	"preserve_open":{
		"relationship":{"approval":8,"trust":5,"familiarity":4},
		"affinity":{"friendship":6,"romantic_bond":2,"attraction":2},
		"arc":{"restraint":-18,"rootedness":1},
		"reason":"trusted Mirabel to preserve dangerous scholarship without restricting access",
		"line":"Mirabel smiles slowly. “Good. Knowledge is not safer because fewer people can challenge it. We keep the whole thing — warnings, mistakes, brilliance and all.”"
	},
	"preserve_sealed":{
		"relationship":{"approval":6,"trust":10,"familiarity":5},
		"affinity":{"friendship":7,"romantic_bond":3,"attraction":1},
		"arc":{"restraint":16,"rootedness":3},
		"reason":"helped Mirabel preserve the Concordance while accepting responsibility for who can use its dangerous appendix",
		"line":"Mirabel looks unhappy for perhaps three seconds, then nods. “Keep the work. Control the dangerous copy. Fine. I dislike that this is sensible, which is usually how I recognise good advice.”"
	},
	"destroy_appendix":{
		"relationship":{"approval":-5,"trust":4,"familiarity":5},
		"affinity":{"friendship":2,"romantic_bond":1},
		"arc":{"restraint":28,"rootedness":2},
		"reason":"drew a hard boundary around soul-binding-adjacent magic even though Mirabel wanted the knowledge preserved",
		"line":"Mirabel watches the dangerous pages burn without pretending she likes it. “I think you are wrong.” She glances at you. “I also know exactly why you did it. Those are not the same thing as not trusting you.”"
	},
	"experiment":{
		"relationship":{"approval":10,"trust":6,"familiarity":4},
		"affinity":{"friendship":5,"romantic_bond":2,"attraction":4},
		"arc":{"restraint":-28,"rootedness":2},
		"reason":"joined Mirabel in testing a constrained echo-anchoring experiment",
		"line":"The dead spider’s fading magical trace catches in the prepared shard for less than a heartbeat: movement without thought, memory without a mind. Mirabel is grinning before the light has even gone. “That was either excellent scholarship or the first sentence of a cautionary tale.”"
	}
}


static func _journal(simulation: WorldSimulation) -> CampaignJournal:
	return simulation.campaign_journal if simulation != null else null


static func _has_mirabel(simulation: WorldSimulation) -> bool:
	return simulation != null and simulation.get_party_member_ids().has(COMPANION_ID)


static func _state(simulation: WorldSimulation) -> Dictionary:
	return _journal(simulation).quest_state(QUEST_ID) if _journal(simulation) != null else {}


static func _arc(simulation: WorldSimulation):
	return ARC_STATE.state_for(simulation)


static func _ensure_mirabel_start(simulation: WorldSimulation) -> void:
	var journal := _journal(simulation)
	if journal == null or bool(journal.world_flags.get("mirabel_concordance_start_initialized", false)):
		return
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	if relationships != null:
		var state: Dictionary = relationships.ensure(COMPANION_ID)
		var history: Array = state.get("history", [])
		var untouched := history.is_empty() and is_equal_approx(float(state.get("familiarity", 10.0)), 10.0) and is_equal_approx(float(state.get("trust", 10.0)), 10.0)
		if untouched:
			relationships.adjust(COMPANION_ID, {"familiarity":4,"trust":6,"approval":5}, "authored Mirabel recruitment relationship start")
	journal.world_flags["mirabel_concordance_start_initialized"] = true


static func _start(simulation: WorldSimulation) -> Dictionary:
	var journal := _journal(simulation)
	if journal == null or not _has_mirabel(simulation):
		return {"ok":false,"reason":"mirabel_not_in_party"}
	if journal.quest_state(QUEST_ID).is_empty():
		if not journal.quest_definitions.has(QUEST_ID):
			var registered := journal.register_quest_definition({
				"id":QUEST_ID,
				"title":"The Unquiet Concordance",
				"description":"Trace the damaged magical folio Mirabel recovered from the spider ruin and find the missing Silverhart appendix it references.",
				"objectives":[{"id":"resolution","description":"Trace the Concordance, obtain its restricted appendix and decide what should happen to the dangerous method.","target":1.0,"required":true}]
			})
			if not bool(registered.get("ok", false)):
				return registered
		var started := journal.start_quest(QUEST_ID)
		if not bool(started.get("ok", false)):
			return started
		var q := journal.quest_state(QUEST_ID)
		q["stage"] = "investigate"
		q["clues"] = {}
		q["clue_order"] = []
		journal.quests[QUEST_ID] = q
	_ensure_mirabel_start(simulation)
	_arc(simulation)
	var q := journal.quest_state(QUEST_ID)
	if not Dictionary(q.get("clues", {})).has("ruin_folio"):
		_add_clue(simulation, "ruin_folio", "book recovered from the spider ruin")
		var relationships = RUNTIME_STORE.relationship_state_for(simulation)
		if relationships != null:
			relationships.note_conversation(COMPANION_ID, "mirabel:unquiet_concordance_opened", 3.0)
	return {"ok":true,"quest_id":QUEST_ID,"quest_started":true}


static func _add_clue(simulation: WorldSimulation, clue_id: String, source: String = "") -> bool:
	var journal := _journal(simulation)
	if journal == null or not CLUES.has(clue_id):
		return false
	var q := journal.quest_state(QUEST_ID)
	if q.is_empty():
		return false
	var clues: Dictionary = q.get("clues", {})
	if clues.has(clue_id):
		return false
	var spec: Dictionary = CLUES[clue_id]
	clues[clue_id] = {"found":true,"source":source,"text":String(spec.text),"at":simulation.clock.world_seconds}
	q["clues"] = clues
	var order: Array = q.get("clue_order", [])
	order.append(clue_id)
	q["clue_order"] = order
	q["description"] = "You have the restricted appendix. Decide with Mirabel what should happen to the dangerous parts of the Concordance." if clues.has("restricted_appendix") else "Trace the Concordance of Last Echoes through Silverhart and find its missing restricted appendix."
	journal.quests[QUEST_ID] = q
	return true


static func _max_skill(simulation: WorldSimulation, skill_id: String) -> float:
	var best := 0.0
	for character_id in simulation.get_party_member_ids():
		var member := simulation.get_character(String(character_id))
		if member != null:
			best = maxf(best, float(member.skills.get(skill_id, 0.0)))
	return best


static func _has_wizard_training(simulation: WorldSimulation) -> bool:
	for character_id in simulation.get_party_member_ids():
		var member := simulation.get_character(String(character_id))
		if member == null:
			continue
		if int(member.class_levels.get("wizard", 0)) > 0 or float(member.skills.get("knowledge_arcana", 0.0)) > 0 or float(member.skills.get("arcane", 0.0)) > 0:
			return true
	return false


static func _has_religion_training(simulation: WorldSimulation) -> bool:
	for character_id in simulation.get_party_member_ids():
		var member := simulation.get_character(String(character_id))
		if member != null and (int(member.class_levels.get("cleric", 0)) > 0 or float(member.skills.get("knowledge_religion", 0.0)) > 0.0):
			return true
	return false


static func _has_stealth_training(simulation: WorldSimulation) -> bool:
	return _max_skill(simulation, "stealth_rogue") > 0.0 or _max_skill(simulation, "stealth_agility") > 0.0


static func _cult_evidence_present(simulation: WorldSimulation) -> bool:
	var journal := _journal(simulation)
	if journal == null:
		return false
	var phylactery_state := String(journal.world_flags.get("lich_phylactery_state", "intact"))
	return bool(journal.world_flags.get("phylactery_returned", false)) or phylactery_state in ["destroyed", "bound", "returned"]


static func _sync_existing_evidence(simulation: WorldSimulation) -> void:
	var q := _state(simulation)
	if q.is_empty() or String(q.get("status", "")) != "active":
		return
	if not Dictionary(q.get("clues", {})).has("cult_parallel") and _cult_evidence_present(simulation):
		_add_clue(simulation, "cult_parallel", "existing necromancy knowledge")


static func _dialogue(speaker: String, body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker":speaker,"text":body,"choices":choices}


static func dialogue_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if companion_id.trim_prefix("companion_") != COMPANION_ID or not _has_mirabel(simulation):
		return {}
	var q := _state(simulation)
	if q.is_empty():
		return {"choices":[{"id":"mirabel_concordance_open","label":"About that book you recovered from the spider ruin…"}]}
	if String(q.get("status", "")) == "active":
		_sync_existing_evidence(simulation)
		var choices: Array[Dictionary] = [{"id":"mirabel_concordance_hub","label":"About the Concordance…"}]
		var relationships = RUNTIME_STORE.relationship_state_for(simulation)
		var rel: Dictionary = relationships.snapshot(COMPANION_ID) if relationships != null else {}
		if float(rel.get("familiarity", 0.0)) >= 20.0:
			choices.append({"id":"mirabel_concordance_moving_on","label":"Why don’t you ever stay anywhere long?"})
		return {"choices":choices}
	var completed_choices: Array[Dictionary] = [{"id":"mirabel_concordance_aftercare","label":"About the Concordance…"}]
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	var rel: Dictionary = relationships.snapshot(COMPANION_ID) if relationships != null else {}
	if float(rel.get("familiarity", 0.0)) >= 20.0:
		completed_choices.append({"id":"mirabel_concordance_moving_on","label":"Why don’t you ever stay anywhere long?"})
	return {"choices":completed_choices}


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or not _has_mirabel(simulation):
		return {}
	var q := _state(simulation)
	if q.is_empty() or String(q.get("status", "")) != "active":
		return {}
	_sync_existing_evidence(simulation)
	var clues: Dictionary = q.get("clues", {})
	if npc_id in CORVIN_IDS and not clues.has("dealer_provenance"):
		return _dialogue("Corvin Ashe", "Corvin turns the copied title page sideways. “Haven’t seen one of these in years. Concordance of Last Echoes. The Crown never banned the harmless chapters; it simply stopped letting ordinary dealers sell the appendix after some bright young magi decided ‘preserve an echo’ sounded like an invitation to see how much of a dead person they could keep.”", [{"id":"mirabel_concordance_dealer","label":"Ask whether the royal archive still has it."}])
	if npc_id in THESSALY_IDS:
		if not clues.has("court_catalogue"):
			return _dialogue("Court Wizard Thessaly", "Thessaly recognises the citation immediately. “The original appendix is restricted, not forbidden. There is a difference. It describes how to anchor a fading magical echo into a prepared vessel. Useful for investigation, memorial magic, sometimes medicine. Dangerous when an idiot decides an echo and a soul are the same thing.”", [{"id":"mirabel_concordance_catalogue","label":"Ask to read the restricted appendix."}])
		if clues.has("restricted_appendix"):
			return _dialogue("Court Wizard Thessaly", "“You have your transcription. What you do with it is now a question of judgement, not access.”", [{"id":"conversation_end","label":"Fair."}])
		var options: Array[Dictionary] = []
		if clues.has("dealer_provenance") and clues.has("court_catalogue"):
			options.append({"id":"mirabel_concordance_transcribe","label":"Ask to make a supervised transcription with Mirabel."})
		if _has_wizard_training(simulation):
			options.append({"id":"mirabel_concordance_arcane","label":"[Wizard/Arcane] Demonstrate that you can handle the restricted theorem."})
		if _max_skill(simulation, "persuasion") > 0.0:
			options.append({"id":"mirabel_concordance_persuade","label":"[Persuasion] Ask Thessaly to judge Mirabel by what she does with the knowledge."})
		options.append({"id":"conversation_end","label":"Leave it for now."})
		return _dialogue("Court Wizard Thessaly", "Thessaly folds her arms. “Restricted means I need a reason to believe this will remain scholarship when it leaves my tower.”", options)
	if npc_id == MIRELLA_ID and not clues.has("cult_parallel") and (_has_religion_training(simulation) or bool(simulation.campaign_journal.world_flags.get("disciple_suspected", false))):
		return _dialogue("Mirella Thorn", "Mirella’s eyes linger on the geometry in Mirabel’s copied page a fraction too long.", [{"id":"mirabel_concordance_disciple","label":"Ask what she recognises in the diagram."}])
	return {}


static func _record_dealer(simulation: WorldSimulation) -> Dictionary:
	_add_clue(simulation, "dealer_provenance", "Corvin Ashe")
	return {"handled":true,"ok":true,"dialogue":_dialogue("Corvin Ashe", "“Almost certainly. Thessaly’s tower keeps things too dangerous to sell and too useful to burn.”", [{"id":"conversation_end","label":"Good to know."}]),"status_message":"Clue found: The Concordance was withdrawn from ordinary sale."}


static func _record_catalogue(simulation: WorldSimulation) -> Dictionary:
	_add_clue(simulation, "court_catalogue", "Court Wizard Thessaly")
	return {"handled":true,"ok":true,"dialogue":_dialogue("Court Wizard Thessaly", "Thessaly recognises the citation immediately. “The original appendix is restricted, not forbidden. There is a difference. It describes how to anchor a fading magical echo into a prepared vessel. Useful for investigation, memorial magic, sometimes medicine. Dangerous when an idiot decides an echo and a soul are the same thing.”", [{"id":"conversation_end","label":"We want to read it."}]),"status_message":"Clue found: The royal archive still holds the restricted appendix."}


static func _obtain_appendix(simulation: WorldSimulation, source: String, npc_id: String = "") -> Dictionary:
	var journal := simulation.campaign_journal
	var q := _state(simulation)
	if q.is_empty() or Dictionary(q.get("clues", {})).has("restricted_appendix"):
		return {"handled":true,"ok":false,"reason":"appendix_already_obtained"}
	_add_clue(simulation, "restricted_appendix", source)
	if source.begins_with("Stealth"):
		var stealth_state: Dictionary = journal.quest_state(QUEST_ID)
		stealth_state["appendix_access_method"] = "stealth_placeholder_auto_success"
		journal.quests[QUEST_ID] = stealth_state
		journal.set_world_flag("stealth_placeholder:mirabel_concordance_appendix", true)
	var body := "A supervised transcription takes most of an hour. Mirabel copies the equations twice and the cautions once. When she reaches the final diagram her quill stops. “Oh,” she says softly. “That really is clever.” Then, after another moment: “And I can see exactly why someone locked it up.”"
	return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill", body, [{"id":"mirabel_concordance_hub","label":"We should talk about what we do with it."}]),"status_message":"Clue found: You obtained a transcription of the restricted appendix."}


static func _open_resolution(simulation: WorldSimulation) -> Dictionary:
	var q := _state(simulation)
	var clues: Dictionary = q.get("clues", {})
	if not clues.has("restricted_appendix"):
		return {"handled":true,"ok":false,"reason":"appendix_required"}
	var cult_line := " You have also seen enough necromancy to know how easily the anchoring geometry can be extended toward soul binding." if clues.has("cult_parallel") else ""
	return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill", "Mirabel spreads the copied appendix beside the ruined folio. “So. This can preserve a fading echo. Not a soul, not a person — but close enough to tempt exactly the wrong sort of clever mind.”" + cult_line + "\n\nShe looks at you. “What do we do with it?”", [
		{"id":"mirabel_concordance_resolve_preserve_open","label":"“Keep the whole thing. Knowledge needs scrutiny, not a locked door.”"},
		{"id":"mirabel_concordance_resolve_preserve_sealed","label":"“Preserve it, but keep the dangerous appendix restricted.”"},
		{"id":"mirabel_concordance_resolve_destroy_appendix","label":"“Keep the harmless scholarship. Destroy the binding method.”"},
		{"id":"mirabel_concordance_resolve_experiment","label":"“Before deciding, we test the method under controlled conditions.”"},
		{"id":"mirabel_concordance_review_menu","label":"Consider what the others may think of each choice."}
	])}


static func _hub(simulation: WorldSimulation) -> Dictionary:
	var q := _state(simulation)
	_sync_existing_evidence(simulation)
	var clues: Dictionary = q.get("clues", {})
	if clues.has("restricted_appendix"):
		return _open_resolution(simulation).get("dialogue", {})
	var options: Array[Dictionary] = [{"id":"mirabel_concordance_review","label":"Review what we know."}]
	if _has_stealth_training(simulation) and clues.has("court_catalogue") and not clues.has("restricted_appendix"):
		options.append({"id":"mirabel_concordance_steal","label":"[Stealth] Copy Thessaly’s appendix after hours."})
	if _cult_evidence_present(simulation) and not clues.has("cult_parallel"):
		options.append({"id":"mirabel_concordance_compare_phylactery","label":"Compare the Concordance with what we know about the phylactery."})
	options.append({"id":"conversation_end","label":"Keep looking in Silverhart."})
	var summary := PackedStringArray()
	for clue_id in q.get("clue_order", []):
		summary.append(String(CLUES.get(String(clue_id), {}).get("label", clue_id)))
	return _dialogue("Mirabel Quill", "Mirabel has filled the margins of the ruined folio with increasingly impatient notes." + ("\n\nEvidence: " + ", ".join(summary) if not summary.is_empty() else ""), options)


static func _moving_on(simulation: WorldSimulation) -> Dictionary:
	var arc = _arc(simulation)
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	var rel: Dictionary = relationships.snapshot(COMPANION_ID) if relationships != null else {}
	var state: Dictionary = arc.arc_state()
	var already_discussed_staying := false
	for key in arc.dialogue_choice_keys:
		if String(key).begins_with("staying_"):
			already_discussed_staying = true
			break
	if already_discussed_staying:
		var line := "“I still like roads,” Mirabel says. “I am merely beginning to accept that choosing to stay somewhere is not the same as failing to leave.”" if int(state.rootedness) >= 5 else "“I still travel light. It is easier to decide what you want when you know you can walk away from it.”"
		return _dialogue("Mirabel Quill", line, [{"id":"conversation_end","label":"Fair."}])
	return _dialogue("Mirabel Quill", "Mirabel shrugs. “Staying turns into expectations. Expectations turn into obligations. Roads are wonderfully honest: they only ask that you keep walking.”", [
		{"id":"mirabel_concordance_staying_choice","label":"“Staying because you choose to isn’t the same as being trapped.”"},
		{"id":"mirabel_concordance_staying_move","label":"“There’s nothing wrong with leaving before people start making claims on you.”"},
		{"id":"mirabel_concordance_staying_flirt","label":"“Maybe you just haven’t found anything worth staying for yet.”"}
	])


static func resolve_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	var choice_id := String(choice.get("id", ""))
	if not choice_id.begins_with("mirabel_concordance_"):
		return {"handled":false,"ok":false,"reason":"unknown_choice"}
	if simulation == null or simulation.campaign_journal == null or not _has_mirabel(simulation):
		return {"handled":true,"ok":false,"reason":"mirabel_not_in_party"}
	var journal := simulation.campaign_journal
	var q := _state(simulation)
	if choice_id.begins_with("mirabel_concordance_aftermath_") or choice_id.begins_with("mirabel_concordance_aftercare_"):
		return _resolve_aftercare(simulation, choice_id)
	match choice_id:
		"mirabel_concordance_open":
			var started := _start(simulation)
			if not bool(started.get("ok", false)):
				return {"handled":true,"ok":false,"reason":"quest_start_failed"}
			var arc = _arc(simulation)
			return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill", "Mirabel produces the battered book she took from the spider ruin. “I thought this was a reagent catalogue. Better. It is part of the Concordance of Last Echoes — old work on the magical impressions living things leave behind when they die.”\n\nShe taps a run of missing page numbers. “Unfortunately, every interesting argument points to an appendix somebody very deliberately removed from ordinary copies. Silverhart will have one.”", [
				{"id":"mirabel_concordance_find_appendix","label":"“Then we find the missing appendix.”"},
				{"id":"mirabel_concordance_soul_question","label":"“Anything about trapping souls?”"}
			])}
		"mirabel_concordance_find_appendix":
			return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill","Mirabel nods. “Corvin Ashe will know whether the book was withdrawn from sale. Thessaly will know what the Crown kept.”",[{"id":"conversation_end","label":"Let's find them."}])}
		"mirabel_concordance_soul_question":
			if _has_religion_training(simulation) or _cult_evidence_present(simulation):
				_add_clue(simulation,"cult_parallel","existing necromancy knowledge")
				return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill","Mirabel’s expression sharpens. “Not directly. That is the important distinction. But yes — the geometry is related. This preserves an echo. Give a less scrupulous mage enough time and they might start asking what else can be made to stay.”",[{"id":"conversation_end","label":"That is what worries me."}])}
			return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill","“Not in these pages. Echoes, impressions, residual magic. It is scholarship, not a resurrection manual.” She pauses. “Though I admit I would like to see what the missing author thought needed locking away.”",[{"id":"conversation_end","label":"So would I."}])}
		"mirabel_concordance_hub":
			return {"handled":true,"ok":true,"dialogue":_hub(simulation)}
		"mirabel_concordance_review":
			var summary := PackedStringArray()
			for clue_id in q.get("clue_order", []):
				summary.append(String(CLUES.get(String(clue_id), {}).get("label", clue_id)))
			return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill", "Evidence so far:\n" + "\n".join(summary), [{"id":"mirabel_concordance_hub","label":"Back."}])}
		"mirabel_concordance_dealer":
			return _record_dealer(simulation)
		"mirabel_concordance_catalogue":
			return _record_catalogue(simulation)
		"mirabel_concordance_transcribe":
			if not (Dictionary(q.get("clues", {})).has("dealer_provenance") and Dictionary(q.get("clues", {})).has("court_catalogue")):
				return {"handled":true,"ok":false,"reason":"archive_evidence_incomplete"}
			return _obtain_appendix(simulation,"supervised royal archive transcription")
		"mirabel_concordance_arcane":
			if not Dictionary(q.get("clues", {})).has("court_catalogue"):
				return {"handled":true,"ok":false,"reason":"court_catalogue_required"}
			if not _has_wizard_training(simulation):
				return {"handled":true,"ok":false,"reason":"wizard_training_required"}
			return _obtain_appendix(simulation,"Arcane competence — royal archive")
		"mirabel_concordance_persuade":
			if not Dictionary(q.get("clues", {})).has("court_catalogue"):
				return {"handled":true,"ok":false,"reason":"court_catalogue_required"}
			if _max_skill(simulation,"persuasion") <= 0.0:
				return {"handled":true,"ok":false,"reason":"persuasion_required"}
			return _obtain_appendix(simulation,"Persuasion — royal archive")
		"mirabel_concordance_steal":
			if not Dictionary(q.get("clues", {})).has("court_catalogue"):
				return {"handled":true,"ok":false,"reason":"court_catalogue_required"}
			if not _has_stealth_training(simulation):
				return {"handled":true,"ok":false,"reason":"stealth_training_required"}
			var stolen := _obtain_appendix(simulation,"Stealth — copied after hours from the royal archive")
			stolen["status_message"] = "The stealth shortcut is source-authored auto-success; no detection or traversal simulation is claimed."
			return stolen
		"mirabel_concordance_disciple", "mirabel_concordance_compare_phylactery":
			if choice_id == "mirabel_concordance_disciple" and not (_has_religion_training(simulation) or bool(journal.world_flags.get("disciple_suspected", false))):
				return {"handled":true,"ok":false,"reason":"necromancy_context_required"}
			if choice_id == "mirabel_concordance_compare_phylactery" and not _cult_evidence_present(simulation):
				return {"handled":true,"ok":false,"reason":"phylactery_evidence_required"}
			_add_clue(simulation,"cult_parallel","Mirella Thorn’s reaction" if choice_id == "mirabel_concordance_disciple" else "phylactery evidence")
			return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill","Mirabel overlays the diagrams mentally, expression losing some of its amusement. “There. Same anchoring logic, pushed much further. The Concordance is not necromancy. But someone building a phylactery could absolutely have learned from this family of work.”",[{"id":"conversation_end","label":"That changes the stakes."}]),"status_message":"Clue found: The theory overlaps with the Vessel-Seeker’s soul-binding work."}
		"mirabel_concordance_moving_on":
			return {"handled":true,"ok":true,"dialogue":_moving_on(simulation)}
		"mirabel_concordance_staying_choice":
			return _apply_moving_choice(simulation,"staying_is_choice",{"rootedness":8},{"friendship":4,"romantic_bond":1},{"familiarity":2},"Mirabel studies you. “Annoyingly precise distinction. I’ll allow it.”")
		"mirabel_concordance_staying_move":
			return _apply_moving_choice(simulation,"staying_keep_moving",{"rootedness":-8},{"friendship":2},{"familiarity":1},"“Exactly.” Mirabel points at you. “Someone in this party understands sensible luggage.”")
		"mirabel_concordance_staying_flirt":
			return _apply_moving_choice(simulation,"staying_flirt",{"rootedness":3},{"friendship":2,"romantic_bond":2,"attraction":2},{"familiarity":1},"Mirabel’s smile becomes very deliberate. “Careful. That almost sounded like an offer to become a counterexample.”")
		"mirabel_concordance_review_menu":
			return {"handled":true,"ok":true,"dialogue":DECISION_ANTICIPATION.decision_review_menu(simulation, QUEST_ID, ["preserve_open","preserve_sealed","destroy_appendix","experiment"], "mirabel_concordance_review_", "mirabel_concordance_review_back")}
		"mirabel_concordance_review_back":
			return _open_resolution(simulation).get("dialogue", {})
		"mirabel_concordance_review_preserve_open", "mirabel_concordance_review_preserve_sealed", "mirabel_concordance_review_destroy_appendix", "mirabel_concordance_review_experiment":
			var outcome := choice_id.trim_prefix("mirabel_concordance_review_")
			return {"handled":true,"ok":true,"dialogue":DECISION_ANTICIPATION.decision_review(simulation, QUEST_ID, outcome, "mirabel_concordance_review_back")}
		"mirabel_concordance_resolve_preserve_open":
			return _complete(simulation,"preserve_open")
		"mirabel_concordance_resolve_preserve_sealed":
			return _complete(simulation,"preserve_sealed")
		"mirabel_concordance_resolve_destroy_appendix":
			return _complete(simulation,"destroy_appendix")
		"mirabel_concordance_resolve_experiment":
			return _complete(simulation,"experiment")
		"mirabel_concordance_aftercare":
			return _aftermath(simulation)
	return {"handled":true,"ok":false,"reason":"unknown_choice"}


static func _apply_moving_choice(simulation: WorldSimulation, key: String, arc_delta: Dictionary, affinity: Dictionary, relationship: Dictionary, line: String) -> Dictionary:
	var arc = _arc(simulation)
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	if arc != null:
		arc.apply_dialogue_choice(key, arc_delta, simulation.clock.world_seconds)
	if relationships != null:
		relationships.record_event(COMPANION_ID,"mirabel_dialogue:" + key,affinity.merged(relationship,true),"Mirabel conversation: " + key)
	return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill",line,[{"id":"conversation_end","label":"Mm."}])}


static func _complete(simulation: WorldSimulation, outcome: String) -> Dictionary:
	var journal := simulation.campaign_journal
	var q := journal.quest_state(QUEST_ID)
	if String(q.get("status","")) != "active" or not Dictionary(q.get("clues",{})).has("restricted_appendix"):
		return {"handled":true,"ok":false,"reason":"appendix_required"}
	if not RESOLUTIONS.has(outcome):
		return {"handled":true,"ok":false,"reason":"unknown_resolution"}
	var spec: Dictionary = RESOLUTIONS[outcome]
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	if relationships != null:
		relationships.record_event(COMPANION_ID,"mirabel_concordance:" + outcome,Dictionary(spec.get("relationship",{})).merged(spec.get("affinity",{}),true),String(spec.get("reason","")))
	var arc = _arc(simulation)
	if arc != null:
		arc.apply_change("resolution:" + outcome,Dictionary(spec.get("arc",{})),String(spec.get("reason","")),simulation.clock.world_seconds)
	var decision := journal.record_decision(QUEST_ID,"resolution",outcome)
	if not bool(decision.get("ok",false)):
		return {"handled":true,"ok":false,"reason":"decision_record_failed"}
	journal.set_objective_progress(QUEST_ID,"resolution",1.0)
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok",false)):
		return {"handled":true,"ok":false,"reason":"quest_completion_failed"}
	q = journal.quest_state(QUEST_ID)
	q["stage"] = "completed"
	q["resolution"] = outcome
	q["completed_at"] = simulation.clock.world_seconds
	q["appendix_destroyed"] = outcome == "destroy_appendix"
	q["archive_policy"] = "open_copy" if outcome == "preserve_open" else ("sealed_copy" if outcome == "preserve_sealed" else "")
	q["echo_experimented"] = outcome == "experiment"
	q["description"] = "The harmless Concordance survives, but you and Mirabel destroyed the restricted echo-anchoring appendix." if outcome == "destroy_appendix" else ("You preserved the Concordance and successfully tested a constrained form of its echo-anchoring method." if outcome == "experiment" else ("You preserved the whole Concordance, keeping the dangerous appendix under deliberate restriction." if outcome == "preserve_sealed" else "You preserved the whole Concordance without restricting the recovered appendix."))
	journal.quests[QUEST_ID] = q
	if outcome == "experiment":
		journal.world_flags["mirabel_echo_technique_learned"] = true
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		player.experience += 250
	var body := String(spec.get("line",""))
	return {"handled":true,"ok":true,"quest_completed":true,"quest_id":QUEST_ID,"resolution":outcome,"xp_reward":250,"status_message":"Companion quest complete: The Unquiet Concordance.","dialogue":_dialogue("Mirabel Quill",body,[{"id":"conversation_end","label":"Stay with Mirabel a while."}])}


static func _aftermath(simulation: WorldSimulation) -> Dictionary:
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	var rel: Dictionary = relationships.snapshot(COMPANION_ID) if relationships != null else {}
	var friendship := float(rel.get("friendship",0.0))
	var romance := float(rel.get("romantic_bond",0.0))
	var attraction := float(rel.get("attraction",0.0))
	var trust := float(rel.get("trust",0.0))
	var mode := "scholarly"
	if romance >= 30.0 and friendship >= 40.0 and trust >= 25.0:
		mode = "romantic"
	elif friendship >= 45.0 and attraction >= 30.0 and romance < 25.0:
		mode = "friends_with_benefits"
	elif attraction >= 40.0 and friendship < 45.0 and romance < 20.0:
		mode = "casual"
	elif friendship >= 45.0:
		mode = "close_friend"
	match mode:
		"romantic":
			return _dialogue("Mirabel Quill","Mirabel closes the folio, then does not move away. “Wanting you is not the alarming part, by the way. I am perfectly capable of wanting people.” She grimaces. “The alarming part is that I caught myself wondering where we might be a month from now, and you were still in the sentence.”",[
				{"id":"mirabel_concordance_aftermath_tomorrow","label":"“You don’t have to promise forever to choose tomorrow.”"},
				{"id":"mirabel_concordance_aftermath_future","label":"“I’d like you in my future too.”"},
				{"id":"mirabel_concordance_aftermath_no_future","label":"“Then don’t plan. We can enjoy what this is without making it permanent.”"}
			])
		"friends_with_benefits":
			return _dialogue("Mirabel Quill","Mirabel nudges your knee with hers. “I like you. I fancy you. Neither fact has to become ownership, prophecy or a conversation about matching curtains.” Her eyebrow lifts. “If we ever decide to enjoy both facts at once, I am capable of being uncomplicated about it.”",[
				{"id":"mirabel_concordance_aftercare_fwb","label":"“So am I.”"},
				{"id":"mirabel_concordance_aftercare_friendship","label":"“I’d rather keep this as friendship.”"}
			])
		"casual":
			return _dialogue("Mirabel Quill","Mirabel catches you looking and smiles. “If you are trying to work out whether I am flirting with you, yes. If you are trying to work out whether that means I am secretly planning our shared retirement, absolutely not.”",[
				{"id":"mirabel_concordance_aftercare_casual","label":"“One night doesn’t need a five-year plan.”"},
				{"id":"mirabel_concordance_aftercare_flirting","label":"“Flirting is enough.”"}
			])
		"close_friend":
			return _dialogue("Mirabel Quill","Mirabel rests the folio against your shoulder while she writes one last note. “I am getting alarmingly used to having someone I can hand half-finished thoughts to without first proving they deserve them.”",[
				{"id":"mirabel_concordance_aftercare_trust","label":"“I’ll try not to make you regret it.”"}
			])
		_:
			return _dialogue("Mirabel Quill","Mirabel packs the Concordance carefully. “Not bad. I joined you for access to one ruin and somehow acquired a research partner. Try not to become intolerable about the promotion.”",[{"id":"conversation_end","label":"No promises."}])


static func _resolve_aftercare(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	match choice_id:
		"mirabel_concordance_aftermath_tomorrow":
			return _apply_moving_choice(simulation,"aftermath_choose_tomorrow",{"rootedness":8},{"friendship":3,"romantic_bond":4},{"trust":2},"“Tomorrow,” Mirabel repeats. “I can work with tomorrow.”")
		"mirabel_concordance_aftermath_future":
			return _apply_moving_choice(simulation,"aftermath_future_together",{"rootedness":10},{"friendship":3,"romantic_bond":5,"attraction":1},{"trust":3},"Mirabel goes very still. “That is an appallingly effective thing to say to someone who prides herself on not needing plans.”")
		"mirabel_concordance_aftermath_no_future":
			return _apply_moving_choice(simulation,"aftermath_no_future_claim",{"rootedness":-4},{"friendship":2,"attraction":2},{},"Mirabel’s shoulders loosen. “That, at least, is a language I already speak.”")
		"mirabel_concordance_aftercare_fwb":
			if relationships != null:
				relationships.set_romance_state(COMPANION_ID,"friends_with_benefits","Mirabel and the player explicitly agreed that friendship and physical intimacy need not imply exclusivity or romance")
			return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill","“Then we are agreed. Friendship, desire, no ownership. I am glad we managed to make that sound less like a treaty.”",[{"id":"conversation_end","label":"Agreed."}])}
		"mirabel_concordance_aftercare_friendship":
			return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill","“Then friendship it is. See? Spectacularly survivable conversation.”",[{"id":"conversation_end","label":"Good."}])}
		"mirabel_concordance_aftercare_casual":
			if relationships != null:
				relationships.set_romance_state(COMPANION_ID,"casual_physical_interest","Mirabel and the player explicitly acknowledged casual mutual physical interest")
			return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill","“Then we understand each other. No prophecy, no ownership, and absolutely no matching curtains.”",[{"id":"conversation_end","label":"Good."}])}
		"mirabel_concordance_aftercare_flirting":
			return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill","“Also acceptable.”",[{"id":"conversation_end","label":"Thought so."}])}
		"mirabel_concordance_aftercare_trust":
			if relationships != null:
				relationships.record_event(COMPANION_ID,"mirabel_aftercare_trust",{"trust":2},"accepted Mirabel’s confidence without making demands of it")
			return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill","Mirabel smiles. “I rather suspect you won’t.”",[{"id":"conversation_end","label":"I’ll do my best."}])}
	return {"handled":false,"ok":false,"reason":"unknown_aftercare_choice"}


static func _apply_dialogue_choice(simulation: WorldSimulation, key: String, arc_delta: Dictionary, affinity_delta: Dictionary, relationship_delta: Dictionary, line: String) -> Dictionary:
	var arc = _arc(simulation)
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	if arc != null:
		arc.apply_dialogue_choice(key,arc_delta,simulation.clock.world_seconds)
	if relationships != null:
		relationships.record_event(COMPANION_ID,"mirabel_dialogue:" + key,affinity_delta.merged(relationship_delta,true),"Mirabel conversation: " + key)
	return {"handled":true,"ok":true,"dialogue":_dialogue("Mirabel Quill",line,[{"id":"conversation_end","label":"Mm."}])}
