class_name MirabelUnquietConcordanceQuestDialogueService
extends RefCounted
## Live dialogue adapter for Mirabel's first post-recruitment quest.
## CampaignJournal and CompanionQuestChainState own persistent quest/arc state.

const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const QUEST_ID := "mirabel_unquiet_concordance"
const COMPANION_ID := "mirabel_quill"
const COMPANION_NAME := "Mirabel Quill"
const DEALER_IDS := ["corvin_ashe", "silverhart_magic_dealer"]
const WIZARD_IDS := ["court_wizard_thessaly", "royal_wizard"]
const DISCIPLE_IDS := ["mirella_thorn", "reddale_disciple"]


static func ensure_authored_start(simulation: WorldSimulation) -> void:
	if simulation == null:
		return
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var state := relationships.ensure(COMPANION_ID)
	if state.is_empty():
		return
	var history: Array = state.get("history", [])
	var untouched_generic := (
		is_equal_approx(float(state.get("familiarity", 10.0)), 10.0)
		and is_equal_approx(float(state.get("trust", 10.0)), 10.0)
		and is_equal_approx(float(state.get("approval", 50.0)), 50.0)
		and history.is_empty()
	)
	if untouched_generic:
		relationships.record_event(
			COMPANION_ID,
			"authored_start:" + QUEST_ID,
			{"familiarity":4.0,"trust":6.0,"approval":5.0},
			"applied Mirabel's source-authored starting relationship"
		)
	_arc_state(simulation)


static func dialogue_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or _canonical_companion_id(companion_id) != COMPANION_ID:
		return {}
	if not _is_party_companion(simulation, companion_id):
		return {}
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var definition := chain.prerequisite_for(QUEST_ID)
	if definition.is_empty():
		return {}
	_sync_existing_necromancy_evidence(simulation)
	var quest_state := simulation.campaign_journal.quest_state(QUEST_ID)
	var status := String(quest_state.get("status", ""))
	if status.is_empty():
		var opening_choices: Array[Dictionary] = [{"id":"mirabel_unquiet_concordance_start","label":"About that book from the spider ruin…"}]
		if float(RUNTIME_STORE.relationship_state_for(simulation).snapshot(COMPANION_ID).get("familiarity",0.0)) >= 20.0:
			opening_choices.append({"id":"mirabel_unquiet_concordance_moving_on","label":"Why don’t you ever stay anywhere long?"})
		return {"body":"","choices":opening_choices}
	if status == "completed":
		var choices: Array[Dictionary] = [{
			"id":"mirabel_unquiet_concordance_postquest",
			"label":"About the Concordance…"
		}]
		var relationships := RUNTIME_STORE.relationship_state_for(simulation)
		if float(relationships.snapshot(COMPANION_ID).get("familiarity", 0.0)) >= 20.0:
			choices.append({"id":"mirabel_unquiet_concordance_moving_on","label":"Why don’t you ever stay anywhere long?"})
		return {"body":"Mirabel has packed the Concordance carefully, but the questions it raised have not quite left her.", "choices":choices}
	var active_choices: Array[Dictionary] = [{"id":"mirabel_unquiet_concordance_hub","label":"About the Concordance…"}]
	if float(RUNTIME_STORE.relationship_state_for(simulation).snapshot(COMPANION_ID).get("familiarity",0.0)) >= 20.0:
		active_choices.append({"id":"mirabel_unquiet_concordance_moving_on","label":"Why don’t you ever stay anywhere long?"})
	return {"body":"","choices":active_choices}

static func dialogue_for_actor(simulation: WorldSimulation, actor_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var quest_state := simulation.campaign_journal.quest_state(QUEST_ID)
	if String(quest_state.get("status", "")) != "active":
		return {}
	var actor_key := actor_id.strip_edges().to_lower()
	var clues: Dictionary = quest_state.get("clues", {})
	if actor_key in DEALER_IDS:
		if clues.has("dealer_provenance"):
			return {}
		return {
			"handled":true,
			"speaker":"Corvin Ashe",
			"text":"Corvin’s expression changes when Mirabel shows him the damaged title page.",
			"choices":[{"id":"mirabel_unquiet_concordance_ask_dealer","label":"Ask about the Concordance of Last Echoes."}]
		}
	if actor_key in WIZARD_IDS:
		if clues.has("restricted_appendix"):
			return {}
		if not clues.has("court_catalogue"):
			return {
				"handled":true,
				"speaker":"Court Wizard Thessaly",
				"text":"Thessaly’s attention sharpens when Mirabel names the Concordance.",
				"choices":[{"id":"mirabel_unquiet_concordance_ask_thessaly","label":"Ask about the missing appendix."}]
			}
		var options: Array[Dictionary] = []
		if _ordinary_archive_ready(quest_state):
			options.append({"id":"mirabel_unquiet_concordance_appendix_supervised","label":"Ask to make a supervised transcription with Mirabel."})
		if _has_wizard_training(simulation):
			options.append({"id":"mirabel_unquiet_concordance_appendix_arcane","label":"[Wizard/Arcane] Demonstrate that you understand the anchoring theorem."})
		if _max_party_skill(simulation, "persuasion") > 0:
			options.append({"id":"mirabel_unquiet_concordance_appendix_persuasion","label":"[Persuasion] Ask Thessaly to judge Mirabel by what she does with the knowledge."})
		options.append({"id":"mirabel_unquiet_concordance_leave_archive","label":"Leave it for now."})
		return {
			"handled":true,
			"speaker":"Court Wizard Thessaly",
			"text":"Thessaly folds her arms. “Restricted means I need a reason to believe this will remain scholarship when it leaves my tower.”",
			"choices":options
		}
	if actor_key in DISCIPLE_IDS:
		var disciple := simulation.get_character("mirella_thorn")
		if disciple == null or not disciple.alive:
			return {}
		if clues.has("cult_parallel") or not (_has_religion_training(simulation) or _disciple_suspected(simulation)):
			return {}
		return {
			"handled":true,
			"speaker":"Mirella Thorn",
			"text":"Mirella’s eyes linger on the geometry in Mirabel’s copied page a fraction too long.",
			"choices":[{"id":"mirabel_unquiet_concordance_ask_mirella","label":"Ask what she recognises in the diagram."}]
		}
	return {}


static func resolve_dialogue_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":false,"ok":false,"reason":"missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	if not choice_id.begins_with("mirabel_unquiet_concordance_"):
		return {"handled":false}
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var journal := simulation.campaign_journal
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var player := simulation.get_character(simulation.player_character_id)
	var quest_state := journal.quest_state(QUEST_ID)
	var clues: Dictionary = quest_state.get("clues", {})
	match choice_id:
		"mirabel_unquiet_concordance_start":
			var party_ids: Array[String] = []
			for member_id in simulation.get_party_member_ids():
				party_ids.append(String(member_id))
			var started := chain.start_prerequisite(QUEST_ID, journal, party_ids, relationships, simulation.clock.world_seconds)
			if not bool(started.get("ok", false)):
				return _failure("Mirabel Quill","We cannot take that on just now: %s." % String(started.get("reason","unknown reason")).replace("_"," "))
			return {"handled":true,"ok":true,"quest_started":true,"status_message":"Companion quest added: The Unquiet Concordance.","dialogue":_opening_dialogue(simulation)}
		"mirabel_unquiet_concordance_find_appendix":
			return _dialogue_result(COMPANION_NAME,"“Good. Silverhart has the missing appendix, and I would very much like to know why someone removed it.”", "Let's start with Corvin.")
		"mirabel_unquiet_concordance_soul_binding":
			if _has_religion_training(simulation) or _disciple_suspected(simulation) or _has_phylactery_evidence(simulation):
				_add_clue(simulation,"cult_parallel","existing necromancy knowledge")
				return _dialogue_result(COMPANION_NAME,"Mirabel’s expression sharpens. “Not directly. That is the important distinction. But yes — the geometry is related. This preserves an echo. Give a less scrupulous mage enough time and they might start asking what else can be made to stay.”","That is what worries me.")
			return _dialogue_result(COMPANION_NAME,"“Not in these pages. Echoes, impressions, residual magic. It is scholarship, not a resurrection manual.” She pauses. “Though I admit I would like to see what the missing author thought needed locking away.”","So would I.")
		"mirabel_unquiet_concordance_hub":
			return {"handled":true,"ok":true,"dialogue":_hub_dialogue(simulation)}
		"mirabel_unquiet_concordance_review":
			return _dialogue_result(COMPANION_NAME,_clue_summary(simulation),"Back.")
		"mirabel_unquiet_concordance_keep_looking":
			return _dialogue_result(COMPANION_NAME,"Corvin Ashe can identify the book’s provenance; Court Wizard Thessaly controls the royal magical archive.","Understood.")
		"mirabel_unquiet_concordance_steal":
			if not clues.has("court_catalogue") or not _has_stealth_training(simulation):
				return _failure(COMPANION_NAME,"We cannot copy the restricted appendix after hours without both the archive lead and someone trained in stealth.")
			var stolen := _add_clue(simulation,"restricted_appendix","Stealth — copied after hours from the royal archive")
			if not bool(stolen.get("ok",false)):
				return _failure(COMPANION_NAME,"The appendix could not be copied just now.")
			return _appendix_obtained_dialogue(COMPANION_NAME,"Mirabel checks the copied diagrams against the folio by lamplight. “For the record, I was absolutely going to suggest asking again before we burgled the Court Wizard.” A pause. “For the other record, this is an excellent copy.”")
		"mirabel_unquiet_concordance_compare_phylactery":
			if not _has_phylactery_evidence(simulation):
				return _failure(COMPANION_NAME,"We do not have the phylactery evidence to make that comparison.")
			_add_clue(simulation,"cult_parallel","phylactery evidence")
			return _dialogue_result(COMPANION_NAME,"Mirabel overlays the diagrams mentally, expression losing some of its amusement. “There. Same anchoring logic, pushed much further. The Concordance is not necromancy. But someone building a phylactery could absolutely have learned from this family of work.”","That changes the stakes.")
		"mirabel_unquiet_concordance_ask_dealer":
			var dealer_clue := _add_clue(simulation,"dealer_provenance","Corvin Ashe")
			if not bool(dealer_clue.get("ok",false)):
				return _failure("Corvin Ashe","That title cannot be identified just now.")
			return {
				"handled":true,"ok":true,
				"dialogue":{
					"speaker":"Corvin Ashe",
					"text":"Corvin turns the copied title page sideways. “Haven’t seen one of these in years. Concordance of Last Echoes. The crown never banned the harmless chapters; it simply stopped letting ordinary dealers sell the appendix after some bright young magi decided ‘preserve an echo’ sounded like an invitation to see how much of a dead person they could keep.”",
					"choices":[{"id":"mirabel_unquiet_concordance_dealer_archive","label":"The royal archive still has it?"}]
				}
			}
		"mirabel_unquiet_concordance_leave_archive":
			return _dialogue_result("Court Wizard Thessaly","“Very well. The archive will remain here when you are ready.”","Understood.")
		"mirabel_unquiet_concordance_dealer_archive":
			return _dialogue_result("Corvin Ashe","“Almost certainly. Thessaly’s tower keeps things too dangerous to sell and too useful to burn.”","Good to know.")
		"mirabel_unquiet_concordance_ask_thessaly":
			var court_clue := _add_clue(simulation,"court_catalogue","Court Wizard Thessaly")
			if not bool(court_clue.get("ok",false)):
				return _failure("Court Wizard Thessaly","The archive citation could not be confirmed.")
			return {
				"handled":true,"ok":true,
				"dialogue":{
					"speaker":"Court Wizard Thessaly",
					"text":"Thessaly recognises the citation immediately. “The original appendix is restricted, not forbidden. There is a difference. It describes how to anchor a fading magical echo into a prepared vessel. Useful for investigation, memorial magic, sometimes medicine. Dangerous when an idiot decides an echo and a soul are the same thing.”",
					"choices":[{"id":"mirabel_unquiet_concordance_archive_access","label":"We want to read it."}]
				}
			}
		"mirabel_unquiet_concordance_archive_access":
			var archive_dialogue := dialogue_for_actor(simulation,"court_wizard_thessaly")
			if archive_dialogue.is_empty():
				return _failure("Court Wizard Thessaly","The archive access options are no longer available.")
			return {"handled":true,"ok":true,"dialogue":archive_dialogue}
		"mirabel_unquiet_concordance_appendix_supervised","mirabel_unquiet_concordance_appendix_arcane","mirabel_unquiet_concordance_appendix_persuasion":
			var source := "supervised royal archive transcription"
			if choice_id == "mirabel_unquiet_concordance_appendix_arcane":
				if not _has_wizard_training(simulation):
					return _failure("Court Wizard Thessaly","We cannot demonstrate the anchoring theorem without Wizard or Arcane training.")
				source = "Arcane competence — royal archive"
			elif choice_id == "mirabel_unquiet_concordance_appendix_persuasion":
				if _max_party_skill(simulation,"persuasion") <= 0:
					return _failure("Court Wizard Thessaly","We cannot make that case without Persuasion training.")
				source = "Persuasion — royal archive"
			elif not _ordinary_archive_ready(quest_state):
				return _failure("Court Wizard Thessaly","Thessaly needs both the dealer provenance and the court catalogue before granting a supervised transcription.")
			var appendix := _add_clue(simulation,"restricted_appendix",source)
			if not bool(appendix.get("ok",false)):
				return _failure("Court Wizard Thessaly","The appendix has already been transcribed or the quest is no longer active.")
			return _appendix_obtained_dialogue("Court Wizard Thessaly","A supervised transcription takes most of an hour. Mirabel copies the equations twice and the cautions once. When she reaches the final diagram her quill stops. “Oh,” she says softly. “That really is clever.” Then, after another moment: “And I can see exactly why someone locked it up.”")
		"mirabel_unquiet_concordance_ask_mirella":
			var cult_clue := _add_clue(simulation,"cult_parallel","Mirella Thorn’s reaction")
			if not bool(cult_clue.get("ok",false)):
				return _failure("Mirella Thorn","There is nothing more to learn from that exchange.")
			return _dialogue_result("Mirella Thorn","Mirella smiles too quickly. “Old preservation work. Harmless.” Mirabel waits until you are outside before murmuring, “She knew which line I was going to point at before I pointed at it. That is not harmless familiarity.”","Noted.")
		"mirabel_unquiet_concordance_resolve":
			return {"handled":true,"ok":true,"dialogue":_resolution_dialogue(simulation)}
		"mirabel_unquiet_concordance_resolution":
			if not chain.can_resolve_prerequisite(QUEST_ID,journal):
				return _failure(COMPANION_NAME,"We still need the restricted appendix before deciding what to do with it.")
			var resolution_id := String(choice.get("resolution_id",""))
			var resolved := chain.resolve_prerequisite(QUEST_ID,resolution_id,journal,relationships,simulation.clock.world_seconds,player)
			if not bool(resolved.get("ok",false)):
				return _failure(COMPANION_NAME,"That resolution cannot be completed just now: %s." % String(resolved.get("reason","unknown reason")).replace("_"," "))
			var state := journal.quest_state(QUEST_ID)
			var flags: Dictionary = resolved.get("outcome_flags",{})
			state["appendix_destroyed"] = bool(flags.get("appendix_destroyed",false))
			state["archive_policy"] = String(flags.get("archive_policy",""))
			state["echo_experimented"] = bool(flags.get("echo_experimented",false))
			journal.quests[QUEST_ID] = state
			journal.set_world_flag("mirabel_concordance_resolution",resolution_id)
			if bool(flags.get("echo_experimented",false)):
				journal.set_world_flag("mirabel_echo_technique_learned",true)
			var reward_text := String(resolved.get("line","The decision is made.")) + "\n\nQuest complete: The Unquiet Concordance."
			var xp := int(resolved.get("xp_reward",250))
			if player != null and xp > 0:
				player.experience += xp
				reward_text += " %d XP gained." % xp
			return {
				"handled":true,"ok":true,"quest_completed":true,"status_message":"Companion quest complete: The Unquiet Concordance.",
				"dialogue":{
					"speaker":COMPANION_NAME,
					"text":reward_text,
					"choices":[{"id":"mirabel_unquiet_concordance_aftermath","label":"Stay with Mirabel a while."}]
				}
			}
		"mirabel_unquiet_concordance_aftermath":
			return {"handled":true,"ok":true,"dialogue":_aftermath_dialogue(simulation)}
		"mirabel_unquiet_concordance_postquest":
			return _dialogue_result(COMPANION_NAME,_postquest_line(simulation),"High praise.")
		"mirabel_unquiet_concordance_moving_on":
			return {"handled":true,"ok":true,"dialogue":_moving_on_dialogue(simulation)}
		"mirabel_unquiet_concordance_personal_choice":
			return _apply_personal_choice(simulation,choice)
		"mirabel_unquiet_concordance_accept_fwb":
			var fwb_relationships := RUNTIME_STORE.relationship_state_for(simulation)
			fwb_relationships.set_romance_state(COMPANION_ID,"friends_with_benefits","Mirabel and the player explicitly agreed that friendship and physical intimacy need not imply ownership or romance")
			return _dialogue_result(COMPANION_NAME,"Mirabel smiles. “Good. I like uncomplicated honesty.”","Continue.")
		"mirabel_unquiet_concordance_decline_fwb":
			return _dialogue_result(COMPANION_NAME,"“Then friendship it is. See? Spectacularly survivable conversation.”","Good.")
		"mirabel_unquiet_concordance_accept_casual":
			var casual_relationships := RUNTIME_STORE.relationship_state_for(simulation)
			casual_relationships.set_romance_state(COMPANION_ID,"casual_physical_interest","Mirabel and the player explicitly acknowledged casual mutual physical interest")
			return _dialogue_result(COMPANION_NAME,"Mirabel catches you looking and smiles. “If you are trying to work out whether I am flirting with you, yes. If you are trying to work out whether that means I am secretly planning our shared retirement, absolutely not.”","Fair enough.")
		"mirabel_unquiet_concordance_decline_casual":
			return _dialogue_result(COMPANION_NAME,"“Flirting is enough.” Mirabel smiles. “Also acceptable.”","Thought so.")
		"mirabel_unquiet_concordance_close_friend":
			var close_relationships := RUNTIME_STORE.relationship_state_for(simulation)
			close_relationships.record_event(COMPANION_ID,"mirabel_concordance:aftermath_close_friend",{"trust":2},"accepted Mirabel’s confidence without making demands of it")
			return _dialogue_result(COMPANION_NAME,"Mirabel rests the folio against your shoulder while she writes one last note. “I am getting alarmingly used to having someone I can hand half-finished thoughts to without first proving they deserve them.”","I’ll try not to make you regret it.")
		"mirabel_unquiet_concordance_stay_choice","mirabel_unquiet_concordance_stay_moving","mirabel_unquiet_concordance_stay_flirt":
			var key := "staying_is_choice" if choice_id == "mirabel_unquiet_concordance_stay_choice" else ("staying_keep_moving" if choice_id == "mirabel_unquiet_concordance_stay_moving" else "staying_flirt")
			return _apply_personal_choice(simulation,{"id":"mirabel_unquiet_concordance_personal_choice","key":key})
		_:
			return {"handled":true,"ok":false,"reason":"unknown_mirabel_unquiet_concordance_choice"}
	return {"handled":true,"ok":false,"reason":"unhandled_mirabel_unquiet_concordance_choice"}


static func _opening_dialogue(simulation: WorldSimulation) -> Dictionary:
	return {
		"speaker":COMPANION_NAME,
		"text":"Mirabel produces the battered book she took from the spider ruin. “I thought this was a reagent catalogue. Better. It is part of the Concordance of Last Echoes — old work on the magical impressions living things leave behind when they die.”\n\nShe taps a run of missing page numbers. “Unfortunately, every interesting argument points to an appendix somebody very deliberately removed from ordinary copies. Silverhart will have one.”",
		"choices":[
			{"id":"mirabel_unquiet_concordance_find_appendix","label":"“Then we find the missing appendix.”"},
			{"id":"mirabel_unquiet_concordance_soul_binding","label":"“Anything about trapping souls?”"}
		]
	}


static func _hub_dialogue(simulation: WorldSimulation) -> Dictionary:
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	var clues: Dictionary = state.get("clues",{})
	if RUNTIME_STORE.quest_chain_state_for(simulation).can_resolve_prerequisite(QUEST_ID,simulation.campaign_journal):
		return _resolution_dialogue(simulation)
	var options: Array[Dictionary] = [{"id":"mirabel_unquiet_concordance_review","label":"Review what we know."}]
	if clues.has("court_catalogue") and not clues.has("restricted_appendix") and _has_stealth_training(simulation):
		options.append({"id":"mirabel_unquiet_concordance_steal","label":"[Stealth] “We could copy Thessaly’s appendix after hours.”"})
	if not clues.has("cult_parallel") and _has_phylactery_evidence(simulation):
		options.append({"id":"mirabel_unquiet_concordance_compare_phylactery","label":"Compare the Concordance with what we know about the phylactery."})
	options.append({"id":"mirabel_unquiet_concordance_keep_looking","label":"Keep looking in Silverhart."})
	return {"speaker":COMPANION_NAME,"text":"Mirabel has filled the margins of the ruined folio with increasingly impatient notes.","choices":options}


static func _resolution_dialogue(simulation: WorldSimulation) -> Dictionary:
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	var cult_line := " You have also seen enough necromancy to know how easily the anchoring geometry can be extended toward soul binding." if state.get("clues",{}).has("cult_parallel") else ""
	return {
		"speaker":COMPANION_NAME,
		"text":"Mirabel spreads the copied appendix beside the ruined folio. “So. This can preserve a fading echo. Not a soul, not a person — but close enough to tempt exactly the wrong sort of clever mind.”" + cult_line + "\n\nShe looks at you. “What do we do with it?”",
		"choices":[
			{"id":"mirabel_unquiet_concordance_resolution","resolution_id":"preserve_open","label":"“Keep the whole thing. Knowledge needs scrutiny, not a locked door.”"},
			{"id":"mirabel_unquiet_concordance_resolution","resolution_id":"preserve_sealed","label":"“Preserve it, but keep the dangerous appendix restricted.”"},
			{"id":"mirabel_unquiet_concordance_resolution","resolution_id":"destroy_appendix","label":"“Keep the harmless scholarship. Destroy the binding method.”"},
			{"id":"mirabel_unquiet_concordance_resolution","resolution_id":"experiment","label":"“Before deciding, we test the method under controlled conditions.”"}
		]
	}


static func _clue_summary(simulation: WorldSimulation) -> String:
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	var definition := RUNTIME_STORE.quest_chain_state_for(simulation).prerequisite_for(QUEST_ID)
	var clue_definitions: Dictionary = definition.get("clues",{})
	var labels := PackedStringArray()
	for clue_id_value in state.get("clue_order",[]):
		var clue_id := String(clue_id_value)
		labels.append("• " + String(clue_definitions.get(clue_id,{}).get("label",clue_id)))
	return "\n".join(labels) if not labels.is_empty() else "You have not traced the folio yet."


static func _aftermath_dialogue(simulation: WorldSimulation) -> Dictionary:
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var state := relationships.snapshot(COMPANION_ID)
	var friendship := float(state.get("friendship",0.0))
	var romance := float(state.get("romantic_bond",0.0))
	var attraction := float(state.get("attraction",0.0))
	var trust := float(state.get("trust",0.0))
	if romance >= 30.0 and friendship >= 40.0 and trust >= 25.0:
		return {
			"speaker":COMPANION_NAME,
			"text":"Mirabel closes the folio, then does not move away. “Wanting you is not the alarming part, by the way. I am perfectly capable of wanting people.” She grimaces. “The alarming part is that I caught myself wondering where we might be a month from now, and you were still in the sentence.”",
			"choices":[
				{"id":"mirabel_unquiet_concordance_personal_choice","key":"aftermath_choose_tomorrow","label":"“You don’t have to promise forever to choose tomorrow.”"},
				{"id":"mirabel_unquiet_concordance_personal_choice","key":"aftermath_future_together","label":"“I’d like you in my future too.”"},
				{"id":"mirabel_unquiet_concordance_personal_choice","key":"aftermath_no_future_claim","label":"“Then don’t plan. We can enjoy what this is without making it permanent.”"}
			]
		}
	if friendship >= 45.0 and attraction >= 30.0 and romance < 25.0:
		return {
			"speaker":COMPANION_NAME,
			"text":"Mirabel nudges your knee with hers. “I like you. I fancy you. Neither fact has to become ownership, prophecy or a conversation about matching curtains.” Her eyebrow lifts. “If we ever decide to enjoy both facts at once, I am capable of being uncomplicated about it.”",
			"choices":[
				{"id":"mirabel_unquiet_concordance_accept_fwb","label":"“So am I.”"},
				{"id":"mirabel_unquiet_concordance_decline_fwb","label":"“I’d rather keep this as friendship.”"}
			]
		}
	if attraction >= 40.0 and friendship < 45.0 and romance < 20.0:
		return {
			"speaker":COMPANION_NAME,
			"text":"Mirabel catches you looking and smiles. “If you are trying to work out whether I am flirting with you, yes. If you are trying to work out whether that means I am secretly planning our shared retirement, absolutely not.”",
			"choices":[
				{"id":"mirabel_unquiet_concordance_accept_casual","label":"“One night doesn’t need a five-year plan.”"},
				{"id":"mirabel_unquiet_concordance_decline_casual","label":"“Flirting is enough.”"}
			]
		}
	if friendship >= 45.0:
		return {
			"speaker":COMPANION_NAME,
			"text":"Mirabel rests the folio against your shoulder while she writes one last note. “I am getting alarmingly used to having someone I can hand half-finished thoughts to without first proving they deserve them.”",
			"choices":[{"id":"mirabel_unquiet_concordance_close_friend","label":"“I’ll try not to make you regret it.”"}]
		}
	return {
		"speaker":COMPANION_NAME,
		"text":"Mirabel packs the Concordance carefully. “Not bad. I joined you for access to one ruin and somehow acquired a research partner. Try not to become intolerable about the promotion.”",
		"choices":[{"id":"continue","label":"No promises."}]
	}


static func _moving_on_dialogue(simulation: WorldSimulation) -> Dictionary:
	var arc := _arc_state(simulation)
	var choices: Array[Dictionary] = []
	var already_chosen := false
	for key_value in arc.get("dialogueChoiceKeys",[]):
		if String(key_value).begins_with("staying_"):
			already_chosen = true
			break
	if already_chosen:
		var line := "“I still like roads,” Mirabel says. “I am merely beginning to accept that choosing to stay somewhere is not the same thing as failing to leave.”" if float(arc.get("rootedness",0.0)) >= 5.0 else "“I still travel light. It is easier to decide what you want when you know you can walk away from it.”"
		return {"speaker":COMPANION_NAME,"text":line,"choices":[{"id":"continue","label":"Fair."}]}
	choices = [
		{"id":"mirabel_unquiet_concordance_stay_choice","label":"“Staying because you choose to isn’t the same as being trapped.”"},
		{"id":"mirabel_unquiet_concordance_stay_moving","label":"“There’s nothing wrong with leaving before people start making claims on you.”"},
		{"id":"mirabel_unquiet_concordance_stay_flirt","label":"“Maybe you just haven’t found anything worth staying for yet.”"}
	]
	return {
		"speaker":COMPANION_NAME,
		"text":"Mirabel shrugs. “Staying turns into expectations. Expectations turn into obligations. Roads are wonderfully honest: they only ask that you keep walking.”",
		"choices":choices
	}


static func _postquest_line(simulation: WorldSimulation) -> String:
	var arc := _arc_state(simulation)
	var restraint := float(arc.get("restraint",0.0))
	if restraint <= -45.0:
		return "“Still brilliant,” Mirabel says. “Still dangerous. Those are not opposites.”"
	if restraint >= 45.0:
		return "“I still hate losing knowledge. I have simply stopped pretending that possessing a method and being entitled to use it are the same thing.”"
	return "“I think we handled it like adults, which is disappointing but difficult to argue with.”"


static func _apply_personal_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	var key := String(choice.get("key",""))
	if key.is_empty():
		return {"handled":true,"ok":false,"reason":"missing_choice_key"}
	var arc := _arc_state(simulation)
	var chosen: Array = arc.get("dialogueChoiceKeys",[])
	if chosen.has(key):
		return {"handled":true,"ok":false,"reason":"choice_already_recorded"}
	chosen.append(key)
	arc["dialogueChoiceKeys"] = chosen
	var arc_delta: Dictionary = {}
	var relationship_delta: Dictionary = {}
	var affinity_delta: Dictionary = {}
	var response := ""
	match key:
		"staying_is_choice":
			arc_delta={"rootedness":8}; affinity_delta={"friendship":4,"romanticBond":1}; relationship_delta={"familiarity":2}; response="Mirabel studies you. “Annoyingly precise distinction. I’ll allow it.”"
		"staying_keep_moving":
			arc_delta={"rootedness":-8}; affinity_delta={"friendship":2}; relationship_delta={"familiarity":1}; response="“Exactly.” Mirabel points at you. “Someone in this party understands sensible luggage.”"
		"staying_flirt":
			arc_delta={"rootedness":3}; affinity_delta={"friendship":2,"romanticBond":2,"attraction":2}; relationship_delta={"familiarity":1}; response="Mirabel’s smile becomes very deliberate. “Careful. That almost sounded like an offer to become a counterexample.”"
		"aftermath_choose_tomorrow":
			arc_delta={"rootedness":8}; affinity_delta={"friendship":3,"romanticBond":4}; relationship_delta={"trust":2}; response="“Tomorrow,” Mirabel repeats. “I can work with tomorrow.”"
		"aftermath_future_together":
			arc_delta={"rootedness":10}; affinity_delta={"friendship":3,"romanticBond":5,"attraction":1}; relationship_delta={"trust":3}; response="Mirabel goes very still. “That is an appallingly effective thing to say to someone who prides herself on not needing plans.”"
		"aftermath_no_future_claim":
			arc_delta={"rootedness":-4}; affinity_delta={"friendship":2,"attraction":2}; response="Mirabel’s shoulders loosen. “That, at least, is a language I already speak.”"
		_:
			return {"handled":true,"ok":false,"reason":"unknown_choice_key"}
	var changes := relationship_delta.duplicate(true)
	for axis_value in affinity_delta:
		var axis := String(axis_value)
		if axis == "romanticBond":
			changes["romantic_bond"] = float(affinity_delta[axis_value])
		else:
			changes[axis] = float(affinity_delta[axis_value])
	RUNTIME_STORE.relationship_state_for(simulation).record_event(COMPANION_ID,"mirabel_concordance:dialogue:"+key,changes,"Mirabel personal dialogue: "+key)
	_apply_arc_change(simulation,"dialogue:"+key,arc_delta,"Mirabel personal dialogue: "+key)
	return _dialogue_result(COMPANION_NAME,response,"Mm.")


static func _apply_arc_change(simulation: WorldSimulation, key: String, delta: Dictionary, reason: String) -> void:
	var arc := _arc_state(simulation)
	var known: Array = arc.get("knownEventKeys",[])
	if known.has(key):
		return
	known.append(key)
	arc["knownEventKeys"] = known
	for axis_value in delta:
		var axis := String(axis_value)
		arc[axis] = clampf(float(arc.get(axis,0.0))+float(delta[axis_value]),-100.0,100.0)
	var history: Array = arc.get("history",[])
	history.append({"key":key,"reason":reason,"worldSeconds":simulation.clock.world_seconds,"restraint":float(arc.get("restraint",0.0)),"rootedness":float(arc.get("rootedness",0.0))})
	if history.size()>80:
		history=history.slice(history.size()-80)
	arc["history"]=history
	RUNTIME_STORE.quest_chain_state_for(simulation).arc_states[COMPANION_ID]=arc


static func _arc_state(simulation: WorldSimulation) -> Dictionary:
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var arc: Dictionary = chain.arc_states.get(COMPANION_ID,{})
	if not arc.has("restraint"):
		arc["restraint"]=-20.0
	if not arc.has("rootedness"):
		arc["rootedness"]=-25.0
	if not arc.has("knownEventKeys"):
		arc["knownEventKeys"]=[]
	if not arc.has("dialogueChoiceKeys"):
		arc["dialogueChoiceKeys"]=[]
	if not arc.has("history"):
		arc["history"]=[]
	chain.arc_states[COMPANION_ID]=arc
	return arc


static func _ordinary_archive_ready(quest_state: Dictionary) -> bool:
	var clues: Dictionary = quest_state.get("clues",{})
	return clues.has("dealer_provenance") and clues.has("court_catalogue")


static func _add_clue(simulation: WorldSimulation, clue_id: String, source: String) -> Dictionary:
	return RUNTIME_STORE.quest_chain_state_for(simulation).add_prerequisite_clue(
		QUEST_ID,clue_id,source,simulation.campaign_journal,simulation.clock.world_seconds
	)


static func _has_phylactery_evidence(simulation: WorldSimulation) -> bool:
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		for item_value in player.inventory:
			if item_value is Dictionary and String(item_value.get("id","")) == "phylactery_shard":
				return true
	return bool(simulation.campaign_journal.world_flag("phylactery_returned",false))


static func _sync_existing_necromancy_evidence(simulation: WorldSimulation) -> void:
	var state := simulation.campaign_journal.quest_state(QUEST_ID)
	if String(state.get("status","")) != "active" or state.get("clues",{}).has("cult_parallel"):
		return
	if _has_phylactery_evidence(simulation):
		_add_clue(simulation,"cult_parallel","phylactery evidence")


static func _disciple_suspected(simulation: WorldSimulation) -> bool:
	var disciple := simulation.get_character("mirella_thorn")
	if disciple != null and disciple.tags.has("disciple_suspected"):
		return true
	return bool(simulation.campaign_journal.world_flag("disciple_suspected",false)) or String(simulation.campaign_journal.quest_state("disciple_exposed").get("status","")) == "completed"


static func _is_party_companion(simulation: WorldSimulation, character_id: String) -> bool:
	return simulation.is_party_member(character_id) or simulation.is_party_member(COMPANION_ID) or simulation.is_party_member("companion_"+COMPANION_ID)


static func _canonical_companion_id(character_id: String) -> String:
	return character_id.trim_prefix("companion_")


static func _has_religion_training(simulation: WorldSimulation) -> bool:
	return _max_party_skill(simulation,"knowledge_religion") > 0


static func _has_stealth_training(simulation: WorldSimulation) -> bool:
	return _max_party_skill(simulation,"stealth_rogue") > 0 or _max_party_skill(simulation,"stealth_agility") > 0


static func _has_wizard_training(simulation: WorldSimulation) -> bool:
	var ids: Array[String] = simulation.get_party_member_ids()
	if not ids.has(simulation.player_character_id):
		ids.append(simulation.player_character_id)
	for member_id in ids:
		var member := simulation.get_character(member_id)
		if member == null:
			continue
		if int(member.class_levels.get("wizard",0)) > 0:
			return true
		for skill_id_value in member.skills.keys():
			var skill_id := String(skill_id_value)
			if skill_id.begins_with("wizard_") or skill_id.begins_with("arcane_"):
				return true
	return false


static func _max_party_skill(simulation: WorldSimulation, skill_id: String) -> int:
	var maximum := 0
	var ids: Array[String] = simulation.get_party_member_ids()
	if not ids.has(simulation.player_character_id):
		ids.append(simulation.player_character_id)
	for member_id in ids:
		var member := simulation.get_character(member_id)
		if member != null:
			maximum = maxi(maximum,int(member.skills.get(skill_id,0)))
	return maximum


static func _appendix_obtained_dialogue(speaker: String, text: String) -> Dictionary:
	return {
		"handled":true,"ok":true,
		"dialogue":{
			"speaker":speaker,
			"text":text,
			"choices":[{"id":"mirabel_unquiet_concordance_resolve","label":"We should talk about what we do with it."}]
		}
	}


static func _dialogue_result(speaker: String, text: String, choice_label: String) -> Dictionary:
	return {
		"handled":true,"ok":true,
		"dialogue":{
			"speaker":speaker,
			"text":text,
			"choices":[{"id":"continue","label":choice_label,"text":""}]
		}
	}


static func _failure(speaker: String, message: String) -> Dictionary:
	return {
		"handled":true,"ok":false,
		"dialogue":{
			"speaker":speaker,
			"text":message,
			"choices":[{"id":"continue","label":"Continue.","text":""}]
		}
	}
