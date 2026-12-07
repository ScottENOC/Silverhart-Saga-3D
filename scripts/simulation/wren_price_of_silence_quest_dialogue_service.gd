class_name WrenPriceOfSilenceQuestDialogueService
extends RefCounted
## Port of Hex-crpg/wrenPriceOfSilence.js.
## Uses the shared companion prerequisite quest state and existing Reddale actors.
## The optional guildhouse infiltration is an explicitly labelled placeholder
## until the shared stealth traversal/detection system exists.

const QUEST_ID := "wren_price_of_silence"
const INFILTRATION_ID := "wren_price_infiltration"
const PARENTS_QUEST_ID := "wren_parents"
const COMPANION_ID := "wren_talbot"
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const INNKEEPER = preload("res://scripts/simulation/reddale_innkeeper_content.gd")
const REDDALE_WATCH = preload("res://scripts/simulation/reddale_watch_quest_content.gd")


static func dialogue_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	if companion_id.trim_prefix("companion_") != COMPANION_ID:
		return {}
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "active":
		return {}
	return {"choices":[{"id":"wren_price_hub","label":"Talk about the Reddale trail."}]}


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or not _is_reddale_actor(npc_id):
		return {}
	var journal := simulation.campaign_journal
	var state := journal.quest_state(QUEST_ID)
	if state.is_empty():
		if not _can_start(simulation):
			return {}
		var started := _start_quest(simulation)
		if not bool(started.get("ok", false)):
			return {}
		_sync_existing_evidence(simulation)
		var started_state := journal.quest_state(QUEST_ID)
		started_state["intro_seen"] = true
		journal.quests[QUEST_ID] = started_state
		return _intro_dialogue()
	if String(state.get("status", "")) != "active":
		return {}
	_sync_existing_evidence(simulation)
	return _npc_dialogue(simulation, npc_id)


static func resolve_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	if not choice_id.begins_with("wren_price_"):
		return {"handled":false,"ok":false,"reason":"unknown_choice"}
	if not _has_wren(simulation):
		return _failure("Wren Talbot", "Wren needs to be with you to continue her investigation.")
	match choice_id:
		"wren_price_intro_proof":
			return _resolve_intro_choice(simulation, "proof")
		"wren_price_intro_vengeance":
			return _resolve_intro_choice(simulation, "vengeance")
		"wren_price_intro_wren_leads":
			return _resolve_intro_choice(simulation, "wren_leads")
		"wren_price_hub":
			return _wren_hub(simulation)
		"wren_price_review":
			return _dialogue("Wren Talbot", _clue_summary(simulation), [{"id":"wren_price_hub","label":"Back to the Reddale trail."}])
		"wren_price_nella_drover":
			return _clue_dialogue(simulation, "nella_drover", "Nella Brook", "Nella rubs at an old stain on the bar. “Venn? Gods, that’s a name I haven’t heard in years. One of the old freight drovers used to curse him. Said Venn’s sealed packets never went through the front desk — side door of the Ironbond guildhouse, after dark, straight to the factor’s people.”")
		"wren_price_routing_stencil":
			if not _has_skill(simulation, ["keen_perception"]):
				return _failure("Nella Brook", "You need Keen Perception to identify the worn routing stencil.")
			return _clue_dialogue(simulation, "routing_stencil", "Nella Brook", "Your eye catches a nearly weathered-away forked stencil on an old freight crate behind the inn. It matches the mark beside Venn’s payment exactly. Nella confirms the crate came from Ironbond’s Reddale warehouse, not a public carrier.")
		"wren_price_night_watch":
			var evidence: Dictionary = simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {})
			if not (evidence.has("nella_drover") or evidence.has("routing_stencil")):
				return _failure("Watchman Bram Oswick", "Ask Nella about Venn’s freight runs or identify the routing mark first.")
			return _clue_dialogue(simulation, "night_watch", "Watchman Bram Oswick", "Bram stares at the routing mark for a long while. “I was barely old enough for the watch then. We had orders not to inspect sealed Ironbond wagons. I remember one from Millbrook because it came after midnight. Everyone acted like not seeing it was part of the job.”")
		"wren_price_night_watch_persuasion":
			if not _has_skill(simulation, ["persuasion"]):
				return _failure("Watchman Bram Oswick", "You do not have the training to press Bram this way.")
			return _clue_dialogue(simulation, "night_watch", "Watchman Bram Oswick", "Bram starts with “don’t remember”, but you walk him through the dates and the routing mark until the lie becomes harder than the truth. “Fine. We had written orders: sealed Ironbond wagons passed untouched. One came in from Millbrook that week, late. We were told not to write down the cargo.”")
		"wren_price_baron_tariff_roll":
			if _evidence_count(simulation.campaign_journal.quest_state(QUEST_ID)) < 2:
				return _failure("Baron Corwin Aldervale", "The Baron needs at least two independent pieces of evidence before he will pull the old tariff rolls.")
			return _clue_dialogue(simulation, "baron_tariff_roll", "Baron Corwin Aldervale", "The Baron has no love for Ironbond and needs little persuasion to pull an old tariff roll. Venn’s Millbrook consignment is there — but the inspection column is crossed out. Beside it: “Central Discretion — Silverhart.” The Baron’s expression hardens. “That is not my authority. Someone above this barony wanted that wagon left alone.”")
		"wren_price_petra_recognition":
			if not _has_skill(simulation, ["insight"]):
				return _failure("Guildmaster Petra Voss", "You need Insight to read Petra’s reaction to the old code.")
			return _clue_dialogue(simulation, "petra_recognition", "Guildmaster Petra Voss", "You mention “Central Discretion” and watch Petra rather than the papers. Her face does not show confusion. It shows fear. “That phrase predates me,” she says too quickly. “And if you’re sensible, you’ll let it stay buried with the people who used it.”")
		"wren_price_confront_petra":
			return _confront_petra(simulation, false)
		"wren_price_persuade_petra":
			var current_clues: Dictionary = simulation.campaign_journal.quest_state(QUEST_ID).get("clues", {})
			if not (current_clues.has("baron_tariff_roll") or current_clues.has("petra_recognition") or _evidence_count(simulation.campaign_journal.quest_state(QUEST_ID)) >= 2):
				return _failure("Guildmaster Petra Voss", "Bring Petra the Baron’s tariff record, her recognition of the old code, or two independent clues first.")
			return _confront_petra(simulation, true)
		"wren_price_read_archive":
			return _reveal_archive(simulation, "Petra Voss, confronted with the evidence")
		"wren_price_read_archive_persuaded":
			return _reveal_archive(simulation, "Petra Voss, persuaded to open the archive")
		"wren_price_begin_infiltration":
			if not _has_skill(simulation, ["stealth_rogue","stealth_agility"]):
				return _failure("Wren Talbot", "You need Stealth training to plan this route.")
			return _start_infiltration_placeholder(simulation)
		"wren_price_plan_infiltration":
			return _dialogue("Wren Talbot", "Wren waits until Petra is out of earshot. “There’s a private archive behind the guildhouse office. If we go in quietly, we might find the ledger without warning Petra how close we are.”", [
				{"id":"wren_price_begin_infiltration","label":"[Stealth] Plan the archive entry."},
				{"id":"wren_price_continue","label":"Not yet."}
			])
		"wren_price_delegate":
			return {"handled":false,"ok":true,"reason":"delegate_to_base_dialogue"}
		"wren_price_resolve":
			return _reckoning_dialogue(simulation)
		"wren_price_resolution_proof":
			return _resolve_chapter(simulation, "proof")
		"wren_price_resolution_protect_petra":
			return _resolve_chapter(simulation, "protect_petra")
		"wren_price_resolution_vengeance":
			return _resolve_chapter(simulation, "vengeance")
		"wren_price_resolution_leverage":
			return _resolve_chapter(simulation, "leverage")
		"wren_price_aftercare_give_space":
			if _mark_choice_once(simulation, "aftermath_give_space"):
				var space_relationships = RUNTIME_STORE.relationship_state_for(simulation)
				space_relationships.record_event(COMPANION_ID, "wren_price:aftermath_give_space", {"trust":2,"friendship":2,"romantic_bond":1}, "gave Wren room to speak about complicated feelings in her own time")
			return _dialogue("Wren Talbot", "Wren nods. “Thanks. I know you’re here. I just need a little time to work out what I’m trying to say.”", [{"id":"wren_price_continue","label":"Stay beside her."}])
		"wren_price_aftercare_tell_me":
			simulation.campaign_journal.set_world_flag("wren_price_conflict_conversation_pending", true)
			return _dialogue("Wren Talbot", "Wren takes your hand, then hesitates. “I know what I feel for you. Knowing what to do with it is the difficult part. I want to talk about it properly — not make it another thing we rush through because the day has been hard.”", [
				{"id":"wren_price_aftercare_give_space","label":"“You don’t have to tonight.”"},
				{"id":"wren_price_continue","label":"“Whenever you’re ready.”"}
			])
		"wren_price_aftercare_kiss_yes":
			if _mark_choice_once(simulation, "first_kiss"):
				var kiss_relationships = RUNTIME_STORE.relationship_state_for(simulation)
				kiss_relationships.set_romance_state(COMPANION_ID, "mutual_interest", "Wren and the player acknowledged mutual romantic interest after Reddale")
				kiss_relationships.record_event(COMPANION_ID, "wren_price:first_kiss", {"romantic_bond":4,"attraction":2}, "shared a first acknowledged romantic moment")
			return _dialogue("Wren Talbot", "Wren smiles, nervous for perhaps the first time you have ever seen, and kisses you. When she draws back: “Right. Good. Definitely should have done that before investigating murder accounts.”", [{"id":"wren_price_continue","label":"Probably."}])
		"wren_price_aftercare_kiss_no":
			return _dialogue("Wren Talbot", "Wren nods immediately. “Not tonight.” She stays beside you anyway.", [{"id":"wren_price_continue","label":"Stay a while."}])
		"wren_price_keep_asking":
			return {"handled":true,"ok":true,"close":true,"status_message":"Nella, Bram, the Baron and Petra each know a different part of the freight trail."}
		"wren_price_continue":
			return {"handled":true,"ok":true,"close":true}
		_:
			return {"handled":false,"ok":false,"reason":"unknown_choice"}


static func _is_reddale_actor(npc_id: String) -> bool:
	return npc_id in [
		"nella_brook","reddale_innkeeper",
		"watchman_bram_oswick","reddale_guard",
		"baron_corwin_aldervale","baron_corwin_aldervale_human_male","reddale_baron",
		"petra_voss","guildmaster_petra_voss_human_female","reddale_guildmaster"
	]


static func _can_start(simulation: WorldSimulation) -> bool:
	return _has_wren(simulation) and not simulation.is_in_combat and String(simulation.campaign_journal.quest_state(PARENTS_QUEST_ID).get("status", "")) == "completed"


static func _has_wren(simulation: WorldSimulation) -> bool:
	return simulation != null and simulation.get_party_member_ids().has(COMPANION_ID)


static func _start_quest(simulation: WorldSimulation) -> Dictionary:
	var registered := RUNTIME_STORE.register_quest_definitions(simulation)
	if not registered:
		return {"ok":false,"reason":"quest_definitions_unavailable"}
	var chain = RUNTIME_STORE.quest_chain_state_for(simulation)
	var started: Dictionary = chain.start_prerequisite(QUEST_ID, simulation.campaign_journal, _party_ids(simulation), RUNTIME_STORE.relationship_state_for(simulation), _world_seconds(simulation))
	if bool(started.get("ok", false)):
		var state := simulation.campaign_journal.quest_state(QUEST_ID)
		state["intro_seen"] = false
		state["choice_keys"] = []
		simulation.campaign_journal.quests[QUEST_ID] = state
	return started


static func _resolve_intro_choice(simulation: WorldSimulation, kind: String) -> Dictionary:
	if not _mark_choice_once(simulation, "intro_" + kind):
		return _wren_hub(simulation)
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	var arc = RUNTIME_STORE.wren_arc_state_for(simulation)
	var event_key := "price_of_silence:intro_" + kind
	arc.apply_story_event(event_key, relationships)
	var disposition: Dictionary = {}
	var affinity: Dictionary = {}
	match kind:
		"proof":
			disposition = {"approval":1,"trust":3}
			affinity = {"friendship":2,"romantic_bond":1}
		"vengeance":
			disposition = {"approval":2,"trust":1}
			affinity = {"friendship":1,"attraction":1}
		"wren_leads":
			disposition = {"approval":2,"trust":5}
			affinity = {"friendship":4,"romantic_bond":2}
	relationships.record_event(COMPANION_ID, event_key + ":disposition", disposition, "responded to Wren’s Reddale investigation")
	relationships.record_event(COMPANION_ID, event_key + ":affinity", affinity, "responded to Wren’s Reddale investigation")
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	state["intro_seen"] = true
	simulation.campaign_journal.quests[QUEST_ID] = state
	return _wren_hub(simulation)


static func _npc_dialogue(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	var journal := simulation.campaign_journal
	var state := journal.quest_state(QUEST_ID)
	var clues: Dictionary = state.get("clues", {})
	var choices: Array[Dictionary] = []
	var base: Dictionary = {}
	if npc_id in ["nella_brook","reddale_innkeeper"]:
		var player: CharacterState = simulation.get_character(simulation.player_character_id)
		base = INNKEEPER.greeting(journal, player)
		if not clues.has("nella_drover"):
			choices.append({"id":"wren_price_nella_drover","label":"Ask about Harl Venn’s old freight runs."})
		if _has_skill(simulation, ["keen_perception"]) and not clues.has("routing_stencil"):
			choices.append({"id":"wren_price_routing_stencil","label":"[Keen Perception] Examine the old freight markings around the inn."})
	elif npc_id in ["watchman_bram_oswick","reddale_guard"]:
		base = REDDALE_WATCH.dialogue_for_guard(simulation)
		if not clues.has("night_watch") and (clues.has("nella_drover") or clues.has("routing_stencil")):
			choices.append({"id":"wren_price_night_watch","label":"Ask about the night watch when Venn’s wagons came through."})
		if not clues.has("night_watch") and _has_skill(simulation, ["persuasion"]):
			choices.append({"id":"wren_price_night_watch_persuasion","label":"[Persuasion] Press Bram about old orders protecting Ironbond wagons."})
	elif npc_id in ["baron_corwin_aldervale","baron_corwin_aldervale_human_male","reddale_baron"]:
		if not clues.has("baron_tariff_roll") and _evidence_count(state) >= 2:
			choices.append({"id":"wren_price_baron_tariff_roll","label":"Ask to see the old tariff rolls for Venn’s Millbrook shipments."})
		if choices.is_empty():
			return {}
		base = _npc_payload("Baron Corwin Aldervale", "The Baron’s interest sharpens when he realises the question might embarrass Ironbond.", [{"id":"wren_price_delegate","label":"Other business."}])
	elif npc_id in ["petra_voss","guildmaster_petra_voss_human_female","reddale_guildmaster"]:
		if _has_skill(simulation, ["insight"]) and not clues.has("petra_recognition"):
			choices.append({"id":"wren_price_petra_recognition","label":"[Insight] Mention “Central Discretion” and watch Petra’s reaction."})
		var ordinary_ready := clues.has("nella_drover") and clues.has("night_watch") and clues.has("baron_tariff_roll")
		if not clues.has("guild_archive") and ordinary_ready:
			choices.append({"id":"wren_price_confront_petra","label":"Lay out the Reddale evidence and demand to see the old private ledger."})
		if not clues.has("guild_archive") and _has_skill(simulation, ["persuasion"]) and (clues.has("baron_tariff_roll") or clues.has("petra_recognition") or _evidence_count(state) >= 2):
			choices.append({"id":"wren_price_persuade_petra","label":"[Persuasion] Give Petra a chance to help expose the old cover-up."})
		if not clues.has("guild_archive") and _has_skill(simulation, ["stealth_rogue","stealth_agility"]):
			choices.append({"id":"wren_price_plan_infiltration","label":"[Stealth] Leave without showing Petra how much you know."})
		if choices.is_empty():
			return {}
		base = _npc_payload("Guildmaster Petra Voss", "Petra Voss goes very still when Wren puts Venn’s old routing mark on her desk.", [{"id":"wren_price_delegate","label":"Other business."}])
	if choices.is_empty():
		return base
	if base.is_empty():
		base = _npc_payload(String(base.get("speaker", "")), "", [])
	var merged: Array[Dictionary] = []
	for choice_value in base.get("choices", []):
		if choice_value is Dictionary:
			merged.append(choice_value.duplicate(true))
	for choice_value in choices:
		merged.append(choice_value)
	base["choices"] = merged
	return base


static func _intro_dialogue() -> Dictionary:
	return _npc_payload("Wren Talbot", "Wren catches your sleeve before you get far into Reddale. “I kept looking at Venn’s figures. That little forked mark beside the payment? It’s here — Reddale Ironbond routing. If he paid people to kill Mum and Dad, somebody in this town moved the money. I don’t want to guess anymore. I want to know who knew.”", [
		{"id":"wren_price_intro_proof","label":"“Then we follow the evidence, not our anger.”"},
		{"id":"wren_price_intro_vengeance","label":"“If someone here helped kill them, we make them pay.”"},
		{"id":"wren_price_intro_wren_leads","label":"“This is your investigation. Tell me what you need from me.”"}
	])


static func _wren_hub(simulation: WorldSimulation) -> Dictionary:
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "active":
		return _failure("Wren Talbot", "The Reddale investigation is no longer active.")
	var chain = RUNTIME_STORE.quest_chain_state_for(simulation)
	if chain.can_resolve_prerequisite(QUEST_ID, simulation.campaign_journal):
		return _reckoning_dialogue(simulation)
	var choices: Array[Dictionary] = [
		{"id":"wren_price_review","label":"Review what we know."}
	]
	if _has_skill(simulation, ["stealth_rogue","stealth_agility"]) and not state.get("clues", {}).has("guild_archive"):
		choices.append({"id":"wren_price_begin_infiltration","label":"[Stealth] We can get into the Ironbond archive ourselves."})
	choices.append({"id":"wren_price_continue","label":"Keep asking around Reddale."})
	return _dialogue("Wren Talbot", "“Somebody in Reddale moved Venn’s money. We keep pulling until we know where the other end of the rope goes.”", choices)


static func _clue_dialogue(simulation: WorldSimulation, clue_id: String, speaker: String, text: String) -> Dictionary:
	var chain = RUNTIME_STORE.quest_chain_state_for(simulation)
	var added: Dictionary = chain.add_prerequisite_clue(QUEST_ID, clue_id, speaker, simulation.campaign_journal, _world_seconds(simulation))
	if not bool(added.get("ok", false)):
		return _failure(speaker, "That evidence is not available from this conversation.")
	return _dialogue(speaker, text, [{"id":"wren_price_hub","label":"Review the Reddale trail."}])


static func _confront_petra(simulation: WorldSimulation, persuaded: bool) -> Dictionary:
	if persuaded and not _has_skill(simulation, ["persuasion"]):
		return _failure("Guildmaster Petra Voss", "You do not have the training to persuade Petra this way.")
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	var clues: Dictionary = state.get("clues", {})
	var evidence_ready := clues.has("petra_recognition") or (clues.has("nella_drover") and clues.has("night_watch") and clues.has("baron_tariff_roll")) or _evidence_count(state) >= 4
	if not persuaded and not evidence_ready:
		return _dialogue("Guildmaster Petra Voss", "Petra’s expression closes. “You have a routing mark and a dead man’s accusation. Bring me something that actually ties this office to it.”", [{"id":"wren_price_continue","label":"We will."}])
	var lead := "You give Petra a way out: help expose a predecessor’s records instead of becoming part of the cover-up herself." if persuaded else "You lay the independent pieces out one by one until denial would require Petra to call half of Reddale liars."
	return _dialogue("Guildmaster Petra Voss", lead + " She swears under her breath, unlocks a narrow iron cabinet, and pulls out a ledger wrapped in oilcloth. “This is older than my tenure. You did not get it from me.”", [
		{"id":"wren_price_read_archive_persuaded" if persuaded else "wren_price_read_archive","label":"Read the old ledger."}
	])


static func _reveal_archive(simulation: WorldSimulation, source: String) -> Dictionary:
	var result := _clue_dialogue(simulation, "guild_archive", "Guildmaster Petra Voss", "The old private ledger is brutally plain once you know which line to read: “H. Venn — witness settlement.” The date is the week Mara and Galen died. Reddale reimbursed the payment, then billed it upward under “Central Discretion, Silverhart — Crown Transport Office.” Ironbond carried the money. Someone in Silverhart authorised the silence.")
	if bool(result.get("ok", false)):
		var state := simulation.campaign_journal.quest_state(QUEST_ID)
		state["archive_source"] = source
		simulation.campaign_journal.quests[QUEST_ID] = state
	return result


static func _start_infiltration_placeholder(simulation: WorldSimulation) -> Dictionary:
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	if state.get("clues", {}).has("guild_archive"):
		return _failure("Wren Talbot", "You already have the Reddale archive evidence.")
	var journal := simulation.campaign_journal
	var added := RUNTIME_STORE.quest_chain_state_for(simulation).add_prerequisite_clue(QUEST_ID, "guild_archive", "Stealth placeholder: Reddale guildhouse archive", journal, _world_seconds(simulation))
	if not bool(added.get("ok", false)):
		return _failure("Wren Talbot", "The archive placeholder could not record its evidence.")
	var quest_state: Dictionary = journal.quest_state(QUEST_ID)
	quest_state["archive_source"] = "infiltration"
	journal.quests[QUEST_ID] = quest_state
	var hidden_state_key := "hidden_quest:" + INFILTRATION_ID
	var substate: Dictionary = journal.world_flag(hidden_state_key, {})
	if substate.is_empty():
		substate = {"id":INFILTRATION_ID,"status":"active","hidden":true,"started_at":_world_seconds(simulation)}
	substate["status"] = "completed"
	substate["hidden"] = true
	substate["resolution"] = "stealth_placeholder_auto_success"
	substate["completed_at"] = _world_seconds(simulation)
	substate["source_location"] = "Reddale Ironbond guildhouse private archive"
	substate["source_guard"] = "Guild Watchman Corley"
	substate["source_evidence_key"] = "wren_reddale_archive"
	substate["source_evidence_item"] = "wren_reddale_archive_evidence"
	substate["source_failure_standing_penalty"] = -8
	journal.set_world_flag(hidden_state_key, substate)
	journal.set_world_flag("stealth_placeholder:" + INFILTRATION_ID, true)
	return _dialogue("Wren Talbot", "Wren scans the copied page twice. “Witness settlement. That’s what they called Mum and Dad.” Her thumb stops on the Silverhart reimbursement code. “And there. Somebody above Reddale paid them back for it.”", [
		{"id":"wren_price_hub","label":"We have our next lead."}
	], "The infiltration used a labelled auto-success placeholder: no detection roll, stealth traversal, combat, or physical evidence pickup was simulated.")


static func _reckoning_dialogue(simulation: WorldSimulation) -> Dictionary:
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	if not RUNTIME_STORE.quest_chain_state_for(simulation).can_resolve_prerequisite(QUEST_ID, simulation.campaign_journal):
		return _failure("Wren Talbot", "We need the private Reddale ledger before we can decide what to do next.")
	return _dialogue("Wren Talbot", "Wren lays the copied ledger beside Venn’s old tally. The dates line up. So do the amounts. “Reddale paid him back for having my parents killed, then somebody in Silverhart paid Reddale back. Petra says the code belongs to the Crown Transport Office.” Her jaw tightens. “Tell me what we do with that.”", [
		{"id":"wren_price_resolution_proof","label":"“We find who authorised it. Evidence first, then judgement.”"},
		{"id":"wren_price_resolution_protect_petra","label":"“Petra didn’t kill them. We protect her as a witness and take this to Silverhart.”"},
		{"id":"wren_price_resolution_vengeance","label":"“We find whoever signed it, and they answer in blood.”"},
		{"id":"wren_price_resolution_leverage","label":"“First we use this against Ironbond. Then we follow the Silverhart trail.”"}
	])


static func _resolve_chapter(simulation: WorldSimulation, outcome: String) -> Dictionary:
	var journal := simulation.campaign_journal
	var chain = RUNTIME_STORE.quest_chain_state_for(simulation)
	if not chain.can_resolve_prerequisite(QUEST_ID, journal):
		return _failure("Wren Talbot", "The private archive is still missing.")
	var definition: Dictionary = chain.prerequisite_quests.get(QUEST_ID, {}).duplicate(true)
	if not definition.has("resolutions") or not definition.resolutions.has(outcome):
		return _failure("Wren Talbot", "That resolution is not available.")
	var arc = RUNTIME_STORE.wren_arc_state_for(simulation)
	var mercy := float(arc.wren.get("mercy", 0.0))
	var loyalty := float(arc.wren.get("personalLoyalty", 0.0))
	var effect: Dictionary = definition.resolutions[outcome].duplicate(true)
	var relationship: Dictionary = effect.get("relationship", {}).duplicate(true)
	match outcome:
		"protect_petra":
			relationship["approval"] = 4.0 if mercy >= 15.0 else 1.0
			relationship["trust"] = 5.0
		"vengeance":
			relationship["approval"] = 5.0 if mercy <= -15.0 or loyalty >= 35.0 else (-2.0 if mercy >= 25.0 else 2.0)
			relationship["trust"] = -1.0 if mercy >= 30.0 else 2.0
		"leverage":
			relationship["approval"] = 2.0 if loyalty >= 30.0 else -1.0
			relationship["trust"] = -2.0
	effect["relationship"] = relationship
	definition.resolutions[outcome] = effect
	chain.prerequisite_quests[QUEST_ID] = definition
	var resolved: Dictionary = chain.resolve_prerequisite(QUEST_ID, outcome, journal, RUNTIME_STORE.relationship_state_for(simulation), _world_seconds(simulation), simulation.get_character(simulation.player_character_id))
	if not bool(resolved.get("ok", false)):
		return _failure("Wren Talbot", "The chapter could not be completed.")
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		player.experience += int(resolved.get("xp_reward", 300))
	arc.apply_story_event("price_of_silence:resolution_" + outcome, RUNTIME_STORE.relationship_state_for(simulation))
	var quest_state := journal.quest_state(QUEST_ID)
	# Keep the shared quest-chain stage as completed; preserve the source-specific
	# chapter stage separately for The Crown's Quiet Hand prerequisite.
	quest_state["stage"] = "silverhart_lead"
	quest_state["silverhart_lead"] = "Crown Transport Office — Central Discretion"
	quest_state["completed_at"] = _world_seconds(simulation)
	journal.quests[QUEST_ID] = quest_state
	journal.set_world_flag("wren_price_silverhart_lead", true)
	var aftermath := _aftermath_dialogue(simulation)
	aftermath["xp_reward"] = int(resolved.get("xp_reward", 300))
	aftermath["status_message"] = "Companion quest chapter complete: The Price of Silence. New lead: Silverhart."
	return aftermath


static func _aftermath_dialogue(simulation: WorldSimulation) -> Dictionary:
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	var interpretation: Dictionary = relationships.interpret_relationship(COMPANION_ID)
	var mode := String(interpretation.get("mode", "early"))
	if mode == "love_desire_conflict":
		return _dialogue("Wren Talbot", "Later, away from the guildhouse, Wren sits close enough that your shoulders touch. “You’ve been there for every ugly part of this. There’s something else I’ve been avoiding because I didn’t have words for it. I think I do now. Mostly.”", [
			{"id":"wren_price_aftercare_tell_me","label":"“Then tell me.”"},
			{"id":"wren_price_aftercare_give_space","label":"“You don’t have to tonight.”"}
		])
	if mode == "romantic":
		var state: Dictionary = relationships.snapshot(COMPANION_ID)
		var agreement: Dictionary = state.get("agreement", {})
		if String(agreement.get("state", "")) in ["dating","committed"]:
			return _dialogue("Wren Talbot", "Wren catches your hand as you turn away. “Not solving anything else tonight. Just stay here a minute.” For once, she doesn’t make a joke out of needing you close.", [{"id":"wren_price_continue","label":"Stay with her."}])
		return _dialogue("Wren Talbot", "Wren looks at you for a long moment. “You keep being the person I want beside me when things are worst. And I’m getting tired of pretending I don’t want you beside me when they aren’t.” She swallows. “Can I kiss you?”", [
			{"id":"wren_price_aftercare_kiss_yes","label":"“Yes.”"},
			{"id":"wren_price_aftercare_kiss_no","label":"“Not tonight.”"}
		])
	if mode == "attracted":
		return _dialogue("Wren Talbot", "Wren exhales and bumps her shoulder against yours. “There is a thing between us. I’m not blind. But I’m not turning today into some stupid, desperate tumble just because I’m angry and you’re attractive. If it ever means something, I want it to mean something.”", [{"id":"wren_price_continue","label":"Fair."}])
	if mode == "close_friend" or float(interpretation.get("friendship", 0.0)) >= 50.0:
		return _dialogue("Wren Talbot", "Wren is quiet, then leans into you for a brief, fierce hug. “You’re the person I wanted here for this. That’s all. Just… thanks for being here.”", [{"id":"wren_price_continue","label":"Always."}])
	if mode == "romantic_low_desire":
		return _dialogue("Wren Talbot", "Wren starts to say something, stops, and gives you a crooked smile instead. “There are things I want to tell you when I’ve worked out whether they’re real or just today talking. Give me a little time.”", [{"id":"wren_price_continue","label":"Take it."}])
	return _dialogue("Wren Talbot", "Wren folds the copied ledger page carefully. “Thanks for helping me get this far. I need some quiet before we go chasing the next name.”", [{"id":"wren_price_continue","label":"I’ll give you space."}])


static func _mark_choice_once(simulation: WorldSimulation, choice_key: String) -> bool:
	var journal := simulation.campaign_journal
	var state: Dictionary = journal.quest_state(QUEST_ID)
	var keys: Array = state.get("choice_keys", [])
	if keys.has(choice_key):
		return false
	keys.append(choice_key)
	state["choice_keys"] = keys
	journal.quests[QUEST_ID] = state
	return true


static func _sync_existing_evidence(simulation: WorldSimulation) -> void:
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "active":
		return
	var chain = RUNTIME_STORE.quest_chain_state_for(simulation)
	var clues: Dictionary = state.get("clues", {})
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return
	var spy_guild := simulation.campaign_journal.quest_state("spy_on_guild")
	var inventory := player.inventory
	if not clues.has("guild_archive") and (String(spy_guild.get("status", "")) == "completed" or _has_item(inventory, "guild_ledger_evidence")):
		chain.add_prerequisite_clue(QUEST_ID, "guild_archive", "Ironbond ledgers already stolen for the Baron", simulation.campaign_journal, _world_seconds(simulation))
	var spy_baron := simulation.campaign_journal.quest_state("spy_on_baron")
	if not clues.has("baron_tariff_roll") and (String(spy_baron.get("status", "")) == "completed" or _has_item(inventory, "baron_tariff_evidence")):
		chain.add_prerequisite_clue(QUEST_ID, "baron_tariff_roll", "Baron tariff evidence already in your possession", simulation.campaign_journal, _world_seconds(simulation))


static func _clue_summary(simulation: WorldSimulation) -> String:
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	var clues: Dictionary = state.get("clues", {})
	var definitions: Dictionary = RUNTIME_STORE.quest_chain_state_for(simulation).prerequisite_for(QUEST_ID).get("clues", {})
	var order: Array = state.get("clue_order", [])
	if order.is_empty():
		return "No solid evidence yet."
	var lines: Array[String] = []
	for clue_id_value in order:
		var clue_id := String(clue_id_value)
		lines.append("• " + String(definitions.get(clue_id, {}).get("label", clue_id)))
	return "\n".join(lines)


static func _evidence_count(state: Dictionary) -> int:
	var clues: Dictionary = state.get("clues", {})
	var count := clues.size()
	if clues.has("reddale_mark"):
		count -= 1
	return maxi(0, count)


static func _has_skill(simulation: WorldSimulation, skill_ids: Array[String]) -> bool:
	for member_id in _party_ids(simulation):
		var member: CharacterState = simulation.get_character(member_id)
		if member == null:
			continue
		for skill_id in skill_ids:
			if float(member.skills.get(skill_id, 0.0)) > 0.0:
				return true
	return false


static func _has_item(inventory: Array, item_id: String) -> bool:
	for item_value in inventory:
		if item_value is String and item_value == item_id:
			return true
		if item_value is Dictionary and String(item_value.get("id", "")) == item_id:
			return true
	return false


static func _party_ids(simulation: WorldSimulation) -> Array[String]:
	var ids: Array[String] = []
	for id_value in simulation.get_party_member_ids():
		var id := String(id_value)
		if not ids.has(id):
			ids.append(id)
	return ids


static func _world_seconds(simulation: WorldSimulation) -> float:
	return simulation.clock.world_seconds if simulation.clock != null else 0.0


static func _npc_payload(speaker: String, text: String, choices: Array[Dictionary]) -> Dictionary:
	return {"speaker":speaker,"text":text,"choices":choices.duplicate(true)}


static func _dialogue(speaker: String, text: String, choices: Array[Dictionary], status_message: String = "") -> Dictionary:
	var payload := _npc_payload(speaker, text, choices)
	var result := {"handled":true,"ok":true,"dialogue":payload}
	if not status_message.is_empty():
		result["status_message"] = status_message
	return result


static func _failure(speaker: String, text: String) -> Dictionary:
	return {"handled":true,"ok":false,"reason":"quest_dialogue_unavailable","dialogue":_npc_payload(speaker, text, [{"id":"wren_price_continue","label":"Understood."}])}
