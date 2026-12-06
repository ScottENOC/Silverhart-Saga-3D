class_name SeraphineGovernanceArcContent
extends RefCounted
## Three-chapter, simulation-owned governance arc for Queen Seraphine Corrin.
## CampaignJournal owns quest decisions; world_flags persist the Queen's posture.

const STATE_KEY := "seraphine_governance_arc"
const DELAY_SECONDS := 43200.0
const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const PARTY_REACTIONS := preload("res://scripts/simulation/companion_party_reaction_service.gd")

const COMPANY := "seraphine_crown_and_company"
const BORDER := "seraphine_border_decree"
const SECRETS := "seraphine_what_crown_may_hide"
const ORDER: Array[String] = [COMPANY, BORDER, SECRETS]
const QUEEN_IDS: Array[String] = ["silverhart_queen", "silverhart_queen_human_female", "queen_seraphine", "queen_seraphine_corrin", "seraphine_corrin"]

const CHAPTERS := {
	COMPANY: {
		"title":"The Crown and the Company",
		"consult":["chancellor", "petra"],
		"intro":"Ironbond now sits inside enough contracts, roads and credit arrangements that simply ordering it away would tear holes in the same economy Seraphine is trying to protect. She wants options before dependence becomes obedience.",
		"decision":"The Crown has enough evidence and leverage to act. What kind of precedent is Seraphine willing to create to weaken Ironbond?",
		"previous":""
	},
	BORDER: {
		"title":"The Border Decree",
		"consult":["hart", "marta"],
		"intro":"Raids, reprisals and the possibility of peace have produced the same demand: make the border predictable. Seraphine is considering powers to search, restrict and punish whole frontier communities when raiders are sheltered.",
		"decision":"Hart has described what emergency powers could achieve. Marta has described what collective suspicion would destroy. Seraphine must decide what security permits.",
		"previous":COMPANY
	},
	SECRETS: {
		"title":"What the Crown May Hide",
		"consult":["thessaly", "adelram"],
		"intro":"Sealed murder records, dangerous magic, infiltration and wartime intelligence have accumulated behind palace doors. Seraphine wants a durable rule for secrets before emergency practice quietly becomes the constitution.",
		"decision":"The question is whether anyone outside the Crown must be able to review what is hidden, why, and for how long.",
		"previous":BORDER
	}
}

const COUNSEL := {
	"chancellor":{"id":"chancellor_merric_vane","name":"Chancellor Merric Vane","label":"The Queen asked what breaking Ironbond’s leverage would cost.","text":"Merric spreads treasury schedules across the table. “We can audit every Crown contract and survive the disruption. We can freeze Company assets immediately and discover afterward which grain wagons, payrolls and bridge crews were attached to them. Or force divestment over time and leave Ironbond strong enough to remain a counterweight. None is free. The emergency option merely sends the invoice later.”"},
	"petra":{"id":"petra_voss","name":"Guildmaster Petra Voss","label":"What happens if the Queen freezes Ironbond’s assets?","text":"Petra Voss does not threaten you. “For a week? Chaos. For a month? The Crown learns how many things it thought were public services are actually Company contracts. Perhaps she wins. Perhaps every merchant learns property exists until the palace dislikes its owner. I sell influence. I have never pretended otherwise. Ask what she is selling.”"},
	"hart":{"id":"commander_ysolde_hart","name":"Commander Ysolde Hart","label":"The Queen is considering emergency border powers.","text":"Commander Hart reads the draft. “Checkpoints catch weapons. Curfews reduce night movement. Collective penalties also give every frightened farmer a reason to lie before we ask a question. Give me authority to arrest people I can identify. Do not make an entire valley guilty because my scouts are tired.”"},
	"marta":{"id":"elder_marta","name":"Elder Marta","label":"What would collective Crown penalties do to the border?","text":"Marta answers immediately. “Teach every goblin, farmer and smuggler that the Crown punishes categories instead of deeds. Perhaps fear buys quiet. But if peace is to survive a bad season, people must believe one neighbour’s crime does not automatically become theirs.”"},
	"thessaly":{"id":"court_wizard_thessaly","name":"Court Wizard Thessaly","label":"The Queen wants a rule for dangerous secrets.","text":"Thessaly glances toward the locked shelves. “Some knowledge genuinely becomes more dangerous when broadcast. That does not mean the person holding the key should also be the only person allowed to decide whether the lock was justified.”"},
	"adelram":{"id":"high_cleric_adelram","name":"High Cleric Adelram","label":"Does a Crown need powers nobody can review?","text":"Adelram considers it. “A ruler may need to act before everyone can be consulted. That is different from saying nobody may later ask what was done. Power that can never be reviewed eventually starts calling embarrassment an emergency.”"}
}

const OUTCOMES := {
	COMPANY: {
		"public_audit":{"label":"Put every Crown–Ironbond contract through a public audit. Use ordinary warrants for crimes you can prove.","d":{"restraint":18,"centralisation":5,"confidence":4,"policy":{"ironbondPolicy":"public_audit"}},"power":-12,"ironbond_rep":-10,"kingdom_rep":4,"line":"Seraphine orders the contracts opened, names independent auditors and tells the Chancellor to prosecute identifiable fraud rather than treating every Company asset as guilty by association. “Slow enough for everyone to complain,” she says. “Good. They can complain on the record.”"},
		"emergency_seizure":{"label":"Freeze Company assets, seize its Crown-facing ledgers and break its leverage before it can move the money.","d":{"restraint":-24,"centralisation":27,"confidence":7,"policy":{"ironbondPolicy":"emergency_seizure"}},"power":-25,"ironbond_rep":-25,"kingdom_rep":6,"line":"Before dawn, royal officers freeze Company accounts tied to Crown contracts and occupy key counting houses. Grain still moves, barely. “If private leverage can veto the state,” Seraphine says, “it is already a rival government.”"},
		"brokered_limits":{"label":"Force divestment and conflict-of-interest rules, but leave Ironbond strong enough to remain outside Crown control.","d":{"restraint":9,"centralisation":-8,"confidence":3,"policy":{"ironbondPolicy":"brokered_limits"}},"power":-6,"ironbond_rep":3,"kingdom_rep":2,"line":"The settlement costs Ironbond monopolies and privileged contracts without destroying the Company. Petra calls it robbery with stationery; Merric calls it survivable. Seraphine calls both descriptions evidence the balance may be about right."}
	},
	BORDER: {
		"equal_law":{"label":"Keep ordinary law. Investigate and punish identifiable offenders, not whole communities.","d":{"restraint":21,"centralisation":-6,"confidence":5,"policy":{"borderPolicy":"equal_law"}},"goblin_rep":6,"kingdom_rep":3,"security":2,"line":"Seraphine tears the collective-penalty clauses from the decree. Hart gets more scouts, magistrates and authority to pursue named suspects. “If ordinary law cannot survive frightened people, it was only ever ceremony.”"},
		"security_zones":{"label":"Create temporary security zones: checkpoints, night restrictions and search powers, with written expiry dates.","d":{"restraint":-10,"centralisation":18,"confidence":5,"policy":{"borderPolicy":"security_zones"}},"goblin_rep":-8,"kingdom_rep":2,"security":8,"line":"The decree creates controlled zones along the most raided roads, with warrants relaxed and movement restricted after dark. Seraphine accepts sunset clauses only after Hart insists on them."},
		"collective_penalties":{"label":"Make sheltering raiders a community liability. Seize goods and restrict movement where attacks are repeatedly concealed.","d":{"restraint":-27,"centralisation":29,"confidence":8,"policy":{"borderPolicy":"collective_penalties"}},"goblin_rep":-24,"kingdom_rep":4,"security":13,"line":"Seraphine signs the harsher decree. Villages that repeatedly conceal raiders can lose trade privileges, livestock and freedom of movement until they produce offenders. Raids fall quickly. So does the number willing to speak freely to Crown patrols."}
	},
	SECRETS: {
		"charter_review":{"label":"Create a standing review charter: emergency secrets remain secret when necessary, but never beyond later independent scrutiny.","d":{"restraint":29,"centralisation":-15,"confidence":5,"policy":{"secrecyPolicy":"charter_review"}},"kingdom_rep":4,"line":"Seraphine creates a review bench outside her ordinary council, sworn to secrecy but empowered to inspect sealed orders after immediate danger passes. “A lock can be necessary. The person holding the key should still know someone will count the rooms later.”"},
		"narrow_seals":{"label":"Keep secrecy case-by-case. Require written reasons and expiry dates, but leave final authority with the Crown.","d":{"restraint":7,"centralisation":4,"confidence":3,"policy":{"secrecyPolicy":"narrow_seals"}},"kingdom_rep":2,"line":"Seraphine keeps final authority but orders every sealed matter to carry a reason, an owner and a review date."},
		"royal_secrets":{"label":"Formalise a secret Crown council empowered to act without public review when the Queen judges the realm threatened.","d":{"restraint":-31,"centralisation":28,"confidence":9,"policy":{"secrecyPolicy":"royal_secrets"}},"kingdom_rep":5,"line":"Seraphine creates a permanent inner council able to seal investigations, redirect funds and detain suspected agents during declared threats. Its records answer to the monarch alone. “Enemies adapt to rules they can see. Then some of our rules will not be visible.”"}
	}
}

const BEHAVIOUR_TAGS := {
	"public_audit":["accountable_authority","procedural","transparency"],
	"emergency_seizure":["centralising","expedient","security_first"],
	"brokered_limits":["pluralism","pragmatic","restrained_power"],
	"equal_law":["individual_responsibility","proportionality","restrained_power"],
	"security_zones":["pragmatic","security_first","discretion"],
	"collective_penalties":["collective_punishment","hierarchical","security_first"],
	"charter_review":["accountable_authority","transparency","restrained_power"],
	"narrow_seals":["discretion","pragmatic","procedural"],
	"royal_secrets":["secrecy","centralising","hierarchical"],
	"queen_decides":["delegates_judgement"]
}

const APPROVAL_EFFECTS := {
	"public_audit":{"wren_talbot":3,"ser_aldric_thorne":3,"reyna_fletcher":2},
	"emergency_seizure":{"wren_talbot":-2,"ser_aldric_thorne":-2,"mirabel_quill":-2,"reyna_fletcher":-3},
	"brokered_limits":{"mirabel_quill":1,"fenn_oakheart":1,"reyna_fletcher":1},
	"equal_law":{"wren_talbot":3,"ser_aldric_thorne":3,"fenn_oakheart":2,"reyna_fletcher":3,"brother_alden":2},
	"security_zones":{"wren_talbot":-1,"fenn_oakheart":-1,"brother_alden":-1},
	"collective_penalties":{"wren_talbot":-5,"ser_aldric_thorne":-4,"fenn_oakheart":-4,"reyna_fletcher":-4,"brother_alden":-5},
	"charter_review":{"wren_talbot":3,"ser_aldric_thorne":3,"mirabel_quill":3,"reyna_fletcher":3},
	"narrow_seals":{"mirabel_quill":1,"reyna_fletcher":1},
	"royal_secrets":{"wren_talbot":-4,"ser_aldric_thorne":-3,"mirabel_quill":-5,"reyna_fletcher":-5,"brother_alden":-2}
}

const REACTION_TEXT := {
	"emergency_seizure":[
		{"companion_id":"ser_aldric_thorne","urgency":2,"public_text":"Your Majesty, emergency authority should still answer to law. If the seizures are necessary, record what was taken and why.","deferred_text":"Aldric lowers his voice. “The seizure may work. What worries me is how easily necessity becomes precedent.”"},
		{"companion_id":"reyna_fletcher","urgency":1,"whisper_text":"Fast and effective. Also exactly the sort of power nobody gives back willingly.","deferred_text":"Reyna glances back toward the palace. “That was efficient. Efficiency is not the same thing as safety.”"}
	],
	"collective_penalties":[
		{"companion_id":"wren_talbot","urgency":3,"public_text":"No. Punish the people who hid raiders. Do not make everyone nearby guilty because finding the right person is harder.","deferred_text":"Wren waits until nobody else is close. “If guilt belongs to a village instead of a person, power never has to prove anything.”"},
		{"companion_id":"reyna_fletcher","urgency":2,"whisper_text":"This will buy quiet and destroy informants. Frightened communities stop telling patrols what they know.","deferred_text":"Reyna says quietly, “Collective penalties make intelligence worse. Everyone learns that speaking to us can punish their neighbours.”"},
		{"companion_id":"brother_alden","urgency":1,"privacy_threshold":2,"deferred_text":"Alden says, “There is a difference between accepting collateral harm and declaring innocent people part of the punishment.”"}
	],
	"royal_secrets":[
		{"companion_id":"mirabel_quill","urgency":2,"whisper_text":"Dangerous knowledge sometimes needs a locked door. It does not need a door whose existence cannot be questioned.","deferred_text":"Mirabel folds her arms. “I believe in restricted knowledge. I do not believe the person hiding it should be the only person allowed to decide whether hiding it was justified.”"},
		{"companion_id":"reyna_fletcher","urgency":2,"whisper_text":"A secret council with no outside review is an intelligence service that gets to grade its own mistakes.","deferred_text":"Reyna says, “Secrets are tools. Making secrecy permanent turns the tool into the institution.”"},
		{"companion_id":"brother_alden","urgency":1,"deferred_text":"Alden says, “Some things must be done quietly. I am less comfortable with deciding that nobody living later may ask what was done.”"}
	],
	"public_audit":[{"companion_id":"mirabel_quill","urgency":0,"deferred_text":"Mirabel smiles faintly. “An institution voluntarily leaving evidence for people who may disagree with it later. Rarer than it should be.”"}],
	"equal_law":[{"companion_id":"wren_talbot","urgency":0,"deferred_text":"Wren says, “I noticed what you did in there. You made them prove who actually did something before reaching for punishment.”"}],
	"charter_review":[{"companion_id":"reyna_fletcher","urgency":0,"deferred_text":"Reyna nods once. “Keep secrets when you must. Keep records so somebody can tell later whether you really had to.”"}]
}

const COUNSEL_IDS := {
	"chancellor":["chancellor_merric_vane","palace_chancellor","merric_vane"],
	"petra":["petra_voss","guildmaster_petra_voss","reddale_guildmaster"],
	"hart":["commander_ysolde_hart","northwatch_commander","commander_elira_hart"],
	"marta":["elder_marta","marta_wynfield"],
	"thessaly":["court_wizard_thessaly","royal_wizard"],
	"adelram":["high_cleric_adelram","high_cleric_adelram_human_male","adelram","high_cleric"]
}


static func _state(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {}
	var state: Variant = journal.world_flags.get(STATE_KEY, {})
	if not state is Dictionary or state.is_empty():
		state = {"version":1,"restraint":10,"centralisation":5,"confidence":0,"alignment":"independent","known_keys":[],"history":[],"policies":{}}
	journal.world_flags[STATE_KEY] = state
	return state


static func _record(journal: CampaignJournal, key: String, delta: Dictionary = {}, reason: String = "", world_seconds: float = 0.0) -> bool:
	var state := _state(journal)
	if state.is_empty() or key.strip_edges().is_empty():
		return false
	var keys: Array = state.get("known_keys", [])
	if keys.has(key):
		return false
	keys.append(key)
	while keys.size() > 160:
		keys.pop_front()
	state["known_keys"] = keys
	state["restraint"] = clampi(int(state.get("restraint", 10)) + int(delta.get("restraint", 0)), -100, 100)
	state["centralisation"] = clampi(int(state.get("centralisation", 5)) + int(delta.get("centralisation", 0)), -100, 100)
	state["confidence"] = clampi(int(state.get("confidence", 0)) + int(delta.get("confidence", 0)), -100, 100)
	var policies: Dictionary = state.get("policies", {})
	var policy_delta: Variant = delta.get("policy", {})
	if policy_delta is Dictionary:
		for policy_key in policy_delta:
			policies[String(policy_key)] = policy_delta[policy_key]
	state["policies"] = policies
	var history: Array = state.get("history", [])
	history.append({"key":key,"reason":reason,"at":maxf(0.0, world_seconds),"restraint":state["restraint"],"centralisation":state["centralisation"],"confidence":state["confidence"]})
	while history.size() > 100:
		history.pop_front()
	state["history"] = history
	journal.world_flags[STATE_KEY] = state
	return true


static func state_for(journal: CampaignJournal) -> Dictionary:
	return _state(journal).duplicate(true)


static func _has_choice_id(choices: Array, choice_id: String) -> bool:
	for value in choices:
		if value is Dictionary and String(value.get("id", "")) == choice_id:
			return true
	return false


static func _has_choice_label(choices: Array, label: String) -> bool:
	for value in choices:
		if value is Dictionary and String(value.get("label", "")) == label:
			return true
	return false


static func posture(journal: CampaignJournal) -> String:
	var state := _state(journal)
	if int(state.get("restraint", 10)) <= -20 and int(state.get("centralisation", 5)) >= 30:
		return "ruthless"
	if int(state.get("restraint", 10)) >= 30 and int(state.get("centralisation", 5)) <= 35:
		return "restrained"
	if int(state.get("centralisation", 5)) >= 40:
		return "hard_crown"
	if int(state.get("restraint", 10)) >= 20:
		return "rule_bound"
	return "pragmatic"


static func posture_text(journal: CampaignJournal) -> String:
	var descriptions := {
		"ruthless":"Seraphine now treats hesitation itself as a danger. She still distinguishes enemies from subjects, but she is increasingly willing to decide who belongs in which category before a court ever does.",
		"hard_crown":"Seraphine has become a strong centraliser. She will use law where she can, but increasingly believes the Crown must be able to move faster than ordinary institutions when the kingdom is threatened.",
		"restrained":"Seraphine has become unusually deliberate about limits on her own power. She still acts decisively, but increasingly insists that emergency authority must leave a record, a review and a way back to ordinary law.",
		"rule_bound":"Seraphine increasingly treats procedure as part of state strength rather than an inconvenience, though she still keeps considerable discretion in reserve.",
		"pragmatic":"Seraphine remains pragmatic: willing to bend institutions when pressed, but not yet committed to either concentrated royal power or strong limits on it."
	}
	return String(descriptions.get(posture(journal), descriptions["pragmatic"]))


static func confidence_text(journal: CampaignJournal) -> String:
	var confidence := int(_state(journal).get("confidence", 0))
	if confidence >= 45:
		return "She trusts your judgement enough to ask what you think before her council has agreed what it thinks."
	if confidence >= 20:
		return "She regards you as a useful and unusually credible adviser, not merely a successful adventurer."
	if confidence <= -35:
		return "Whatever the kingdom may owe you, Seraphine now treats your political judgement as something to guard against."
	if confidence <= -15:
		return "She respects some of what you have done, but no longer assumes your advice serves the Crown."
	return "She listens to you, but has not yet decided whether your judgement is something she can rely on."


static func _register_definitions(journal: CampaignJournal) -> void:
	for quest_id in ORDER:
		if journal.quest_definitions.has(quest_id):
			continue
		var chapter: Dictionary = CHAPTERS[quest_id]
		var objectives: Array[Dictionary] = []
		for counsel_key in chapter["consult"]:
			objectives.append({"id":"consult_" + String(counsel_key),"description":"Hear " + String(COUNSEL[counsel_key]["name"]) + " on the Queen’s proposal.","target":1.0,"required":true})
		var prerequisites: Array[String] = []
		if not String(chapter["previous"]).is_empty():
			prerequisites.append(String(chapter["previous"]))
		journal.register_quest_definition({"id":quest_id,"title":String(chapter["title"]),"giver":"Queen Seraphine Corrin","description":String(chapter["intro"]),"prerequisites":prerequisites,"objectives":objectives})


static func register_definitions(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_journal"}
	_register_definitions(journal)
	for quest_id in ORDER:
		if not journal.quest_definitions.has(quest_id):
			return {"ok":false,"reason":"definition_registration_failed","quest_id":quest_id}
	return {"ok":true,"registered_quest_ids":ORDER.duplicate()}


static func can_start(simulation: WorldSimulation, quest_id: String) -> bool:
	if simulation == null or simulation.campaign_journal == null or not CHAPTERS.has(quest_id):
		return false
	var journal := simulation.campaign_journal
	_register_definitions(journal)
	if journal.quests.has(quest_id):
		return false
	var chapter: Dictionary = CHAPTERS[quest_id]
	var previous := String(chapter["previous"])
	if previous.is_empty():
		return journal.merchant_influence_for("ironbond_company", "silverhart_kingdom") >= 25.0
	var previous_state := journal.quest_state(previous)
	if String(previous_state.get("status", "")) != "completed":
		return false
	var completed_at := float(previous_state.get("completed_at", -1.0))
	return completed_at >= 0.0 and simulation.clock.world_seconds - completed_at >= DELAY_SECONDS


static func _active_quest(simulation: WorldSimulation) -> String:
	for quest_id in ORDER:
		if String(simulation.campaign_journal.quest_state(quest_id).get("status", "")) == "active":
			return quest_id
	return ""


static func _ensure_quest(simulation: WorldSimulation, quest_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok":false,"reason":"missing_campaign"}
	var journal := simulation.campaign_journal
	_register_definitions(journal)
	var existing := journal.quest_state(quest_id)
	if String(existing.get("status", "")) == "active":
		return {"ok":true,"already_started":true}
	if String(existing.get("status", "")) == "completed":
		return {"ok":false,"reason":"already_completed"}
	if not can_start(simulation, quest_id):
		return {"ok":false,"reason":"quest_not_available"}
	var started := journal.start_quest(quest_id)
	if not bool(started.get("ok", false)):
		return started
	journal.quests[quest_id]["started_at"] = simulation.clock.world_seconds
	return {"ok":true,"quest_started":true,"quest_id":quest_id}


static func _ready_to_resolve(journal: CampaignJournal, quest_id: String) -> bool:
	var state := journal.quest_state(quest_id)
	if String(state.get("status", "")) != "active":
		return false
	for counsel_key in CHAPTERS[quest_id]["consult"]:
		if not state.get("decisions", {}).has("consult:" + String(counsel_key)):
			return false
	return true


static func _mark_consultation(simulation: WorldSimulation, counsel_key: String) -> Dictionary:
	var quest_id := _active_quest(simulation)
	if quest_id.is_empty() or not CHAPTERS[quest_id]["consult"].has(counsel_key):
		return {"ok":false,"reason":"counsel_not_required"}
	var journal := simulation.campaign_journal
	if journal.quest_state(quest_id).get("decisions", {}).has("consult:" + counsel_key):
		return {"ok":true,"already_recorded":true}
	var recorded := journal.record_decision(quest_id, "consult:" + counsel_key, counsel_key)
	if not bool(recorded.get("ok", false)):
		return recorded
	var progress := journal.set_objective_progress(quest_id, "consult_" + counsel_key, 1.0)
	return {"ok":bool(progress.get("ok", false)),"quest_id":quest_id,"counsel_key":counsel_key}


static func _counsel_key_for_npc(npc_id: String) -> String:
	var key := npc_id.strip_edges().to_lower()
	for counsel_key in COUNSEL_IDS:
		if COUNSEL_IDS[counsel_key].has(key):
			return String(counsel_key)
	return ""


static func _queen_label(simulation: WorldSimulation) -> String:
	var active := _active_quest(simulation)
	if not active.is_empty():
		return "About %s…" % String(CHAPTERS[active]["title"])
	for quest_id in ORDER:
		if can_start(simulation, quest_id):
			if quest_id == COMPANY:
				return "There’s the question of Ironbond’s leverage over the Crown."
			if quest_id == BORDER:
				return "About the border powers you were considering…"
			return "You said the Crown needed a rule for its secrets."
	return ""


static func _sync_existing_consequences(simulation: WorldSimulation) -> void:
	if simulation == null or simulation.campaign_journal == null:
		return
	var journal := simulation.campaign_journal
	var wizard_state := journal.quest_state("wizard_vendetta")
	if String(wizard_state.get("status", "")) == "completed" and String(wizard_state.get("decisions", {}).get("resolution", "")) == "queen":
		_record(journal, "existing:wizard_evidence", {"confidence":7,"centralisation":2}, "trusted the Crown with evidence against its own Court Wizard", simulation.clock.world_seconds)
	var wren_state := journal.quest_state("wren_crown_quiet_hand")
	if String(wren_state.get("status", "")) == "completed":
		var effective := String(wren_state.get("effective_resolution", wren_state.get("resolution", "")))
		if effective == "public_inquiry":
			_record(journal, "existing:wren_inquiry", {"restraint":10,"centralisation":-2}, "the Crown survived public scrutiny of an old cover-up", simulation.clock.world_seconds)
		elif effective == "restore_names":
			_record(journal, "existing:wren_names", {"restraint":7}, "the Crown accepted public repair for people its own offices erased", simulation.clock.world_seconds)
		elif effective == "bury_for_stability":
			_record(journal, "existing:wren_bury", {"restraint":-13,"centralisation":8}, "an old Crown scandal was buried again for stability", simulation.clock.world_seconds)


static func decorate_dialogue(simulation: WorldSimulation, npc_id: String, dialogue: Dictionary) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return dialogue
	var result := dialogue.duplicate(true)
	if QUEEN_IDS.has(npc_id.to_lower()):
		_sync_existing_consequences(simulation)
		_register_definitions(simulation.campaign_journal)
		var player := simulation.get_character(simulation.player_character_id)
		var is_greenskin := player != null and String(player.race).to_lower() in ["goblin", "orc"]
		if is_greenskin and not bool(simulation.campaign_journal.world_flags.get("goblin_vouched_by_marta", false)):
			return result
		var label := _queen_label(simulation)
		var state := _state(simulation.campaign_journal)
		var final_completed := String(simulation.campaign_journal.quest_state(SECRETS).get("status", "")) == "completed"
		if result.is_empty() and (not label.is_empty() or not state.get("history", []).is_empty() or final_completed):
			result = {"speaker":"Queen Seraphine","text":"The Crown has matters that cannot be left to chance. What would you like to discuss?","choices":[]}
		if result.is_empty():
			return result
		var choices: Array = result.get("choices", []).duplicate(true)
		if not label.is_empty() and not _has_choice_label(choices, label):
			choices.append({"id":"royal_governance_open","label":label})
		if not state.get("history", []).is_empty() and not _has_choice_id(choices, "royal_governance_posture"):
			choices.append({"id":"royal_governance_posture","label":"How do you mean to rule through all this?"})
		if String(simulation.campaign_journal.quest_state(SECRETS).get("status", "")) == "completed":
			if String(state.get("alignment", "independent")) == "independent":
				choices.append({"id":"royal_governance_alignment","label":"Where does this leave us, Your Majesty?"})
			else:
				choices.append({"id":"royal_governance_alignment","label":"Where do we stand now?"})
		result["choices"] = choices
		return result
	var counsel_key := _counsel_key_for_npc(npc_id)
	var active := _active_quest(simulation)
	if counsel_key.is_empty() or active.is_empty() or not CHAPTERS[active]["consult"].has(counsel_key):
		return result
	if simulation.campaign_journal.quest_state(active).get("decisions", {}).has("consult:" + counsel_key):
		return result
	if result.is_empty():
		result = {"speaker":String(COUNSEL[counsel_key]["name"]),"text":"","choices":[]}
	var choices: Array = result.get("choices", []).duplicate(true)
	var choice_id := "royal_governance_consult:" + counsel_key
	if not _has_choice_id(choices, choice_id):
		var insert_at := choices.size()
		for index in range(choices.size()):
			var existing_label := String(choices[index].get("label", "")).to_lower() if choices[index] is Dictionary else ""
			if existing_label.contains("leave") or existing_label.contains("goodbye") or existing_label.contains("later") or existing_label.contains("passing through") or existing_label.contains("never mind"):
				insert_at = index
				break
		choices.insert(insert_at, {"id":choice_id,"label":String(COUNSEL[counsel_key]["label"])})
	result["choices"] = choices
	return result


static func _resolution_options(quest_id: String) -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	for resolution_id in OUTCOMES[quest_id]:
		choices.append({"id":"royal_governance_resolve","resolution_id":String(resolution_id),"label":String(OUTCOMES[quest_id][resolution_id]["label"])})
	choices.append({"id":"royal_governance_resolve","resolution_id":"queen_decides","label":"“You have heard everyone. Make the decision you think the Crown can live with.”"})
	choices.append({"id":"royal_governance_continue","label":"Not yet."})
	return choices


static func _open_hub(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var quest_id := _active_quest(simulation)
	if quest_id.is_empty():
		for candidate in ORDER:
			if can_start(simulation, candidate):
				var started := _ensure_quest(simulation, candidate)
				if bool(started.get("ok", false)):
					quest_id = candidate
					break
	if quest_id.is_empty():
		return {"handled":true,"ok":true,"dialogue":{"speaker":"Queen Seraphine","text":"There is no royal decision ready for your counsel. Return when the Crown has a matter that requires your attention.","choices":[{"id":"royal_governance_continue","label":"Understood."}]}}
	var chapter: Dictionary = CHAPTERS[quest_id]
	if _ready_to_resolve(journal, quest_id):
		return {"handled":true,"ok":true,"dialogue":{"speaker":"Queen Seraphine","text":String(chapter["decision"]),"choices":_resolution_options(quest_id)}}
	var missing := PackedStringArray()
	var quest_state := journal.quest_state(quest_id)
	for counsel_key in chapter["consult"]:
		if not quest_state.get("decisions", {}).has("consult:" + String(counsel_key)):
			missing.append(String(COUNSEL[counsel_key]["name"]))
	return {"handled":true,"ok":true,"dialogue":{"speaker":"Queen Seraphine","text":String(chapter["intro"]) + "\n\nYou still need to hear: " + " and ".join(missing) + ".","choices":[{"id":"royal_governance_continue","label":"I’ll bring you their counsel."}] }}


static func _autonomous_outcome(journal: CampaignJournal, quest_id: String) -> String:
	var state := _state(journal)
	var restraint := int(state.get("restraint", 10))
	var centralisation := int(state.get("centralisation", 5))
	if quest_id == COMPANY:
		if (centralisation >= 25 and restraint <= 10) or (journal.merchant_influence_for("ironbond_company", "silverhart_kingdom") >= 70.0 and restraint < 25):
			return "emergency_seizure"
		return "public_audit" if restraint >= 22 else "brokered_limits"
	if quest_id == BORDER:
		return "collective_penalties" if centralisation >= 45 and restraint <= -10 else ("equal_law" if restraint >= 28 else "security_zones")
	return "royal_secrets" if centralisation >= 45 and restraint <= -10 else ("charter_review" if restraint >= 30 else "narrow_seals")


static func _party_has_companion(simulation: WorldSimulation, companion_id: String) -> bool:
	for member_id_value in simulation.get_party_member_ids():
		var member_id := String(member_id_value)
		if member_id == simulation.player_character_id:
			continue
		var canonical_id := member_id.trim_prefix("companion_")
		if canonical_id == companion_id:
			return true
		if companion_id == "ser_aldric_thorne" and canonical_id in ["aldric", "ser_aldric"]:
			return true
	return false


static func _apply_relationship_effects(simulation: WorldSimulation, resolution_id: String, quest_id: String) -> void:
	var changes: Dictionary = APPROVAL_EFFECTS.get(resolution_id, {})
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	if relationships == null:
		return
	for companion_id in changes:
		if not _party_has_companion(simulation, String(companion_id)):
			continue
		relationships.record_event(String(companion_id), "seraphine_governance:%s:%s" % [quest_id, resolution_id], {"approval":int(changes[companion_id])}, "reacted to Queen Seraphine’s decision in %s" % String(CHAPTERS[quest_id]["title"]))


static func _source_round(value: float) -> int:
	# Match JavaScript Math.round, including negative half values.
	return floori(value + 0.5)


static func _apply_campaign_effects(simulation: WorldSimulation, quest_id: String, resolution_id: String, spec: Dictionary, chosen: bool, player_choice_id: String, allow_speech: bool) -> Dictionary:
	var journal := simulation.campaign_journal
	var delta: Dictionary = spec.get("d", {}).duplicate(true)
	if not chosen:
		delta.erase("confidence")
	_record(journal, "resolution:%s:%s" % [quest_id, resolution_id], delta, "Queen Seraphine resolved %s: %s" % [String(CHAPTERS[quest_id]["title"]), resolution_id], simulation.clock.world_seconds)
	if not chosen:
		_record(journal, "trusted:%s" % quest_id, {"confidence":10}, "trusted Seraphine to decide %s" % String(CHAPTERS[quest_id]["title"]), simulation.clock.world_seconds)
	var reason := "Queen Seraphine’s policy in %s" % String(CHAPTERS[quest_id]["title"])
	if int(spec.get("power", 0)) != 0:
		# Silverhart has no separate Ironbond surface-power simulation yet. Apply
		# the source's linked 0.7 merchant-influence consequence without inventing
		# a second, unsaved power meter.
		journal.adjust_merchant_influence("ironbond_company", "silverhart_kingdom", float(_source_round(float(spec["power"]) * 0.7)), reason)
	if int(spec.get("ironbond_rep", 0)) != 0:
		journal.adjust_faction_reputation("ironbond_company", float(spec["ironbond_rep"]), 15.0, reason)
	if int(spec.get("goblin_rep", 0)) != 0:
		journal.adjust_faction_reputation("goblin_tribe", float(spec["goblin_rep"]), 15.0, reason)
	if int(spec.get("kingdom_rep", 0)) != 0:
		journal.adjust_faction_reputation("silverhart_kingdom", float(spec["kingdom_rep"]), 10.0, reason)
	if int(spec.get("security", 0)) != 0:
		var region: Dictionary = journal.region_stats.get("aldervale", {}).duplicate(true)
		region["security"] = clampf(float(region.get("security", 50.0)) + float(spec["security"]), 0.0, 100.0)
		journal.region_stats["aldervale"] = region
	_apply_relationship_effects(simulation, resolution_id, quest_id)
	var tags: Dictionary = {}
	for tag in BEHAVIOUR_TAGS.get(player_choice_id, []):
		tags[String(tag)] = 1.0
	var evidence: Dictionary = {}
	if not tags.is_empty():
		evidence = RUNTIME_STORE.record_player_choice(simulation, "seraphine_governance_arc:%s" % player_choice_id, "seraphine_governance_arc", player_choice_id, tags, {"context":"royal_policy","effective_resolution":resolution_id,"delegated":player_choice_id == "queen_decides"}, PARTY_REACTIONS.verified_witness_ids(simulation))
	var reactions: Array[Dictionary] = []
	var reaction_values: Array = REACTION_TEXT.get(resolution_id, []) if allow_speech else []
	for reaction_value in reaction_values:
		var reaction: Dictionary = reaction_value.duplicate(true)
		reaction["event_id"] = "quest:%s:%s" % [quest_id, resolution_id]
		reaction["merge_key"] = "seraphine:%s" % resolution_id
		reaction["topic"] = String(CHAPTERS[quest_id]["title"])
		reactions.append(reaction)
	var presentation: Dictionary = {}
	if not reactions.is_empty():
		presentation = PARTY_REACTIONS.route_reactions(simulation, reactions, "quest:%s:%s" % [quest_id, resolution_id], simulation.get_dialogue_perception_snapshot())
	return {"behaviour_evidence":evidence,"cross_reactions":reactions,"party_reaction_presentation":presentation}


static func _complete(simulation: WorldSimulation, resolution_id: String) -> Dictionary:
	var journal := simulation.campaign_journal
	var quest_id := _active_quest(simulation)
	if quest_id.is_empty() or not _ready_to_resolve(journal, quest_id):
		return {"handled":true,"ok":false,"reason":"counsel_incomplete"}
	var effective_id := _autonomous_outcome(journal, quest_id) if resolution_id == "queen_decides" else resolution_id
	if not OUTCOMES[quest_id].has(effective_id):
		return {"handled":true,"ok":false,"reason":"unknown_resolution"}
	var recorded := journal.record_decision(quest_id, "resolution", resolution_id)
	if not bool(recorded.get("ok", false)):
		return {"handled":true,"ok":false,"reason":String(recorded.get("reason", "decision_record_failed"))}
	var completed := journal.complete_quest(quest_id)
	if not bool(completed.get("ok", false)):
		return {"handled":true,"ok":false,"reason":String(completed.get("reason", "quest_completion_failed"))}
	journal.quests[quest_id]["completed_at"] = simulation.clock.world_seconds
	journal.quests[quest_id]["effective_resolution"] = effective_id
	var spec: Dictionary = OUTCOMES[quest_id][effective_id]
	var consequences := _apply_campaign_effects(simulation, quest_id, effective_id, spec, resolution_id != "queen_decides", resolution_id, resolution_id != "queen_decides")
	var xp_reward := 400 if quest_id == SECRETS else 300
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		player.experience += xp_reward
	var state := _state(journal)
	state["policies"]["last_resolution"] = effective_id
	state["policies"]["last_quest"] = quest_id
	journal.world_flags[STATE_KEY] = state
	return {
		"handled":true,"ok":true,"chapter_completed":true,
		"status_message":"Royal arc complete: %s  ·  +%d XP." % [String(CHAPTERS[quest_id]["title"]), xp_reward],
		"xp_reward":xp_reward,
		"dialogue":{"speaker":"Queen Seraphine","text":String(spec["line"]),"choices":[{"id":"royal_governance_continue","label":"Then it is decided."}]},
		"world_effects":{"quest_id":quest_id,"resolution":effective_id,"policy":state["policies"].duplicate(true)},
		"behaviour_evidence":consequences.get("behaviour_evidence",{}),
		"cross_reactions":consequences.get("cross_reactions",[]),
		"party_reaction_presentation":consequences.get("party_reaction_presentation",{})
	}


static func _alignment_dialogue(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	var state := _state(journal)
	if String(journal.quest_state(SECRETS).get("status", "")) != "completed":
		return {"speaker":"Queen Seraphine","text":"There are still matters before us.","choices":[{"id":"royal_governance_continue","label":"Understood."}]}
	if String(state.get("alignment", "independent")) != "independent":
		return {"speaker":"Queen Seraphine","text":posture_text(journal) + "\n\n" + confidence_text(journal),"choices":[{"id":"royal_governance_continue","label":"Understood."}]}
	var options: Array[Dictionary] = []
	if ["ruthless","hard_crown"].has(posture(journal)):
		options.append({"id":"royal_governance_alignment:crown_loyalist","label":"“You did what weaker rulers would not. I’m with you.”"})
		options.append({"id":"royal_governance_alignment:crown_opponent","label":"“This has gone too far. I won’t help make emergency rule permanent.”"})
		options.append({"id":"royal_governance_alignment:ironbond_counterweight","label":"“Ironbond may be greedy, but it may be the only power you cannot simply command.”"})
	else:
		options.append({"id":"royal_governance_alignment:crown_reformer","label":"“A Crown strong enough to accept limits is one I can stand beside.”"})
		options.append({"id":"royal_governance_alignment:independent_ally","label":"“I’ll serve the kingdom, but I won’t become part of the court.”"})
	options.append({"id":"royal_governance_alignment:undecided","label":"“I haven’t decided where I stand.”"})
	return {"speaker":"Queen Seraphine","text":posture_text(journal) + "\n\nSeraphine meets your eyes. “You have had more influence on this Crown than most councillors. I would rather know what that has made us to each other.”","choices":options}


static func _choose_alignment(simulation: WorldSimulation, alignment: String) -> Dictionary:
	var journal := simulation.campaign_journal
	var state := _state(journal)
	if String(journal.quest_state(SECRETS).get("status", "")) != "completed" or String(state.get("alignment", "independent")) != "independent":
		return {"handled":true,"ok":false,"reason":"alignment_not_available"}
	if alignment == "undecided":
		return {"handled":true,"ok":true,"dialogue":_alignment_dialogue(simulation)}
	var delta: Dictionary = {}
	match alignment:
		"crown_loyalist":
			delta = {"confidence":20}
			journal.adjust_faction_reputation("silverhart_kingdom", 10.0, 10.0, "stood with Queen Seraphine")
			if ["ruthless","hard_crown"].has(posture(journal)):
				journal.adjust_faction_reputation("ironbond_company", -10.0, 10.0, "supported Seraphine's centralised Crown")
			journal.world_flags["seraphine_royal_agent"] = true
		"crown_reformer":
			delta = {"confidence":14,"restraint":4}
			journal.adjust_faction_reputation("silverhart_kingdom", 7.0, 10.0, "remained close to the Crown while defending restraints")
		"crown_opponent":
			delta = {"confidence":-28}
			journal.adjust_faction_reputation("silverhart_kingdom", -10.0, 15.0, "openly opposed Seraphine's direction")
		"ironbond_counterweight":
			delta = {"confidence":-38,"centralisation":2}
			journal.adjust_faction_reputation("ironbond_company", 18.0, 20.0, "backed Ironbond as a counterweight to royal power")
			journal.adjust_merchant_influence("ironbond_company", "silverhart_kingdom", float(_source_round(10.0 * 0.7)), "backed Ironbond as a counterweight to royal power")
			if not journal.world_flags.has("ironbond_arc_side"):
				journal.world_flags["ironbond_arc_side"] = "ironbond"
			journal.world_flags["seraphine_ironbond_counterweight"] = true
		"independent_ally":
			delta = {"confidence":5}
		_:
			return {"handled":true,"ok":false,"reason":"unknown_alignment"}
	_record(journal, "alignment:" + alignment, delta, "chose political alignment after Seraphine's governance arc", simulation.clock.world_seconds)
	state["alignment"] = alignment
	journal.world_flags[STATE_KEY] = state
	var line := "Seraphine nods. “Good. I need people who understand the cost and still do not flinch from it.”" if alignment == "crown_loyalist" else ("The Queen goes still. “Then oppose me openly. I respect that more than loyalty performed in public and withdrawn in private.”" if alignment == "crown_opponent" else ("Seraphine's voice cools. “Preserve a private power because you fear public power more. Petra Voss will be delighted. I am not.”" if alignment == "ironbond_counterweight" else "Seraphine smiles tiredly. “Then remind me a limit is not the same as a weakness, especially when I least want to hear it.”"))
	return {"handled":true,"ok":true,"dialogue":{"speaker":"Queen Seraphine","text":line,"choices":[{"id":"royal_governance_continue","label":"Understood."}]}}


static func resolve_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":false,"ok":false,"reason":"missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	if choice_id == "royal_governance_open":
		return _open_hub(simulation)
	if choice_id == "royal_governance_posture":
		return {"handled":true,"ok":true,"dialogue":{"speaker":"Queen Seraphine","text":posture_text(simulation.campaign_journal) + "\n\n" + confidence_text(simulation.campaign_journal),"choices":[{"id":"royal_governance_continue","label":"I understand."}]}}
	if choice_id == "royal_governance_alignment":
		return {"handled":true,"ok":true,"dialogue":_alignment_dialogue(simulation)}
	if choice_id.begins_with("royal_governance_alignment:"):
		return _choose_alignment(simulation, choice_id.trim_prefix("royal_governance_alignment:"))
	if choice_id.begins_with("royal_governance_consult:"):
		var counsel_key := choice_id.trim_prefix("royal_governance_consult:")
		if not COUNSEL.has(counsel_key):
			return {"handled":true,"ok":false,"reason":"unknown_counsel"}
		var marked := _mark_consultation(simulation, counsel_key)
		if not bool(marked.get("ok", false)):
			return {"handled":true,"ok":false,"reason":String(marked.get("reason", "consultation_failed"))}
		return {"handled":true,"ok":true,"dialogue":{"speaker":String(COUNSEL[counsel_key]["name"]),"text":String(COUNSEL[counsel_key]["text"]),"choices":[{"id":"royal_governance_continue","label":"I’ll take that back to the Queen."}]}}
	if choice_id == "royal_governance_resolve":
		return _complete(simulation, String(choice.get("resolution_id", "")))
	if choice_id == "royal_governance_continue":
		return {"handled":true,"ok":true,"close":true}
	return {"handled":false}


