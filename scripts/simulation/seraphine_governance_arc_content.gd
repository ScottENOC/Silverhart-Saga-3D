class_name SeraphineGovernanceArcContent
extends RefCounted
## Source-backed port of seraphineArc.js. CampaignJournal owns quest and faction
## state; world_flags stores the durable political posture and policy record.

const QUEEN_ID := "queen_seraphine_corrin"
const STATE_FLAG := "seraphine_arc_state"
const ACTIVE_CHAPTER_FLAG := "seraphine_arc_active_chapter"
const SURFACE_POWER_FLAG := "ironbond_surface_power"
const DELAY_SECONDS := 43200.0
const COMPANY_QUEST := "seraphine_crown_and_company"
const BORDER_QUEST := "seraphine_border_decree"
const SECRETS_QUEST := "seraphine_what_crown_may_hide"
const COMPANION_RUNTIME := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const PARTY_REACTIONS := preload("res://scripts/simulation/companion_party_reaction_service.gd")
const QUEEN_POLICY_TAGS := {
	"public_audit":{"accountable_authority":1.0,"procedural":1.0,"transparency":1.0},
	"emergency_seizure":{"centralising":1.0,"expedient":1.0,"security_first":1.0},
	"brokered_limits":{"pluralism":1.0,"pragmatic":1.0,"restrained_power":1.0},
	"equal_law":{"individual_responsibility":1.0,"proportionality":1.0,"restrained_power":1.0},
	"security_zones":{"pragmatic":1.0,"security_first":1.0,"discretion":1.0},
	"collective_penalties":{"collective_punishment":1.0,"hierarchical":1.0,"security_first":1.0},
	"charter_review":{"accountable_authority":1.0,"transparency":1.0,"restrained_power":1.0},
	"narrow_seals":{"discretion":1.0,"pragmatic":1.0,"procedural":1.0},
	"royal_secrets":{"secrecy":1.0,"centralising":1.0,"hierarchical":1.0},
	"queen_decides":{"delegates_judgement":1.0}
}
const RELATIONSHIPS := preload("res://scripts/simulation/persistent_character_relationship_store.gd")
const DECISION_ANTICIPATION := preload("res://scripts/simulation/companion_decision_anticipation_service.gd")

const CHAPTERS := {
	COMPANY_QUEST: {
		"chapter": 1,
		"title": "The Crown and the Company",
		"consult": ["chancellor", "petra"],
		"intro": "Ironbond now sits inside enough contracts, roads and credit arrangements that simply ordering it away would tear holes in the same economy Seraphine is trying to protect. She wants options before dependence becomes obedience.",
		"decision": "The Crown has enough evidence and leverage to act. What kind of precedent is Seraphine willing to create to weaken Ironbond?"
	},
	BORDER_QUEST: {
		"chapter": 2,
		"title": "The Border Decree",
		"consult": ["hart", "marta"],
		"intro": "Raids, reprisals and the possibility of peace have produced the same demand: make the border predictable. Seraphine is considering powers to search, restrict and punish whole frontier communities when raiders are sheltered.",
		"decision": "Hart has described what emergency powers could achieve. Marta has described what collective suspicion would destroy. Seraphine must decide what security permits."
	},
	SECRETS_QUEST: {
		"chapter": 3,
		"title": "What the Crown May Hide",
		"consult": ["thessaly", "adelram"],
		"intro": "Sealed murder records, dangerous magic, infiltration and wartime intelligence have accumulated behind palace doors. Seraphine wants a durable rule for secrets before emergency practice quietly becomes the constitution.",
		"decision": "The question is whether anyone outside the Crown must be able to review what is hidden, why, and for how long."
	}
}

const COUNSEL := {
	"chancellor": {
		"ids": ["chancellor_merric_vane", "palace_chancellor"],
		"name": "Chancellor Merric Vane",
		"label": "The Queen asked what breaking Ironbond’s leverage would cost.",
		"text": "Merric spreads treasury schedules across the table. “We can audit every Crown contract and survive the disruption. We can freeze Company assets immediately and discover afterward which grain wagons, payrolls and bridge crews were attached to them. Or force divestment over time and leave Ironbond strong enough to remain a counterweight. None is free. The emergency option merely sends the invoice later.”"
	},
	"petra": {
		"ids": ["petra_voss", "reddale_guildmaster", "guildmaster_petra_voss_human_female"],
		"name": "Guildmaster Petra Voss",
		"label": "What happens if the Queen freezes Ironbond’s assets?",
		"text": "Petra Voss does not threaten you. “For a week? Chaos. For a month? The Crown learns how many things it thought were public services are actually Company contracts. Perhaps she wins. Perhaps every merchant learns property exists until the palace dislikes its owner. I sell influence. I have never pretended otherwise. Ask what she is selling.”"
	},
	"hart": {
		"ids": ["northwatch_commander"],
		"name": "Commander Ysolde Hart",
		"label": "The Queen is considering emergency border powers.",
		"text": "Commander Hart reads the draft. “Checkpoints catch weapons. Curfews reduce night movement. Collective penalties also give every frightened farmer a reason to lie before we ask a question. Give me authority to arrest people I can identify. Do not make an entire valley guilty because my scouts are tired.”"
	},
	"marta": {
		"ids": ["elder_marta", "marta_wynfield"],
		"name": "Elder Marta Wynfield",
		"label": "What would collective Crown penalties do to the border?",
		"text": "Marta answers immediately. “Teach every goblin, farmer and smuggler that the Crown punishes categories instead of deeds. Perhaps fear buys quiet. But if peace is to survive a bad season, people must believe one neighbour’s crime does not automatically become theirs.”"
	},
	"thessaly": {
		"ids": ["court_wizard_thessaly", "royal_wizard"],
		"name": "Court Wizard Thessaly",
		"label": "The Queen wants a rule for dangerous secrets.",
		"text": "Thessaly glances toward the locked shelves. “Some knowledge genuinely becomes more dangerous when broadcast. That does not mean the person holding the key should also be the only person allowed to decide whether the lock was justified.”"
	},
	"adelram": {
		"ids": ["high_cleric_adelram", "high_cleric", "high_cleric_adelram_human_male"],
		"name": "High Cleric Adelram",
		"label": "Does a Crown need powers nobody can review?",
		"text": "Adelram considers it. “A ruler may need to act before everyone can be consulted. That is different from saying nobody may later ask what was done. Power that can never be reviewed eventually starts calling embarrassment an emergency.”"
	}
}

const OUTCOMES := {
	COMPANY_QUEST: {
		"public_audit": {
			"label": "Put every Crown–Ironbond contract through a public audit. Use ordinary warrants for crimes you can prove.",
			"delta": {"restraint": 18, "centralisation": 5, "confidence": 4},
			"policy": {"ironbondPolicy": "public_audit"},
			"power": -12, "ironbond_rep": -10, "kingdom_rep": 4,
			"text": "Seraphine orders the contracts opened, names independent auditors and tells the Chancellor to prosecute identifiable fraud rather than treating every Company asset as guilty by association. “Slow enough for everyone to complain,” she says. “Good. They can complain on the record.”"
		},
		"emergency_seizure": {
			"label": "Freeze Company assets, seize its Crown-facing ledgers and break its leverage before it can move the money.",
			"delta": {"restraint": -24, "centralisation": 27, "confidence": 7},
			"policy": {"ironbondPolicy": "emergency_seizure"},
			"power": -25, "ironbond_rep": -25, "kingdom_rep": 6,
			"text": "Before dawn, royal officers freeze Company accounts tied to Crown contracts and occupy key counting houses. Grain still moves, barely. “If private leverage can veto the state,” Seraphine says, “it is already a rival government.”"
		},
		"brokered_limits": {
			"label": "Force divestment and conflict-of-interest rules, but leave Ironbond strong enough to remain outside Crown control.",
			"delta": {"restraint": 9, "centralisation": -8, "confidence": 3},
			"policy": {"ironbondPolicy": "brokered_limits"},
			"power": -6, "ironbond_rep": 3, "kingdom_rep": 2,
			"text": "The settlement costs Ironbond monopolies and privileged contracts without destroying the Company. Petra calls it robbery with stationery; Merric calls it survivable. Seraphine calls both descriptions evidence the balance may be about right."
		}
	},
	BORDER_QUEST: {
		"equal_law": {
			"label": "Keep ordinary law. Investigate and punish identifiable offenders, not whole communities.",
			"delta": {"restraint": 21, "centralisation": -6, "confidence": 5},
			"policy": {"borderPolicy": "equal_law"},
			"goblin_rep": 6, "kingdom_rep": 3, "security": 2,
			"text": "Seraphine tears the collective-penalty clauses from the decree. Hart gets more scouts, magistrates and authority to pursue named suspects. “If ordinary law cannot survive frightened people, it was only ever ceremony.”"
		},
		"security_zones": {
			"label": "Create temporary security zones: checkpoints, night restrictions and search powers, with written expiry dates.",
			"delta": {"restraint": -10, "centralisation": 18, "confidence": 5},
			"policy": {"borderPolicy": "security_zones"},
			"goblin_rep": -8, "kingdom_rep": 2, "security": 8,
			"text": "The decree creates controlled zones along the most raided roads, with warrants relaxed and movement restricted after dark. Seraphine accepts sunset clauses only after Hart insists on them."
		},
		"collective_penalties": {
			"label": "Make sheltering raiders a community liability. Seize goods and restrict movement where attacks are repeatedly concealed.",
			"delta": {"restraint": -27, "centralisation": 29, "confidence": 8},
			"policy": {"borderPolicy": "collective_penalties"},
			"goblin_rep": -24, "kingdom_rep": 4, "security": 13,
			"text": "Seraphine signs the harsher decree. Villages that repeatedly conceal raiders can lose trade privileges, livestock and freedom of movement until they produce offenders. Raids fall quickly. So does the number willing to speak freely to Crown patrols."
		}
	},
	SECRETS_QUEST: {
		"charter_review": {
			"label": "Create a standing review charter: emergency secrets remain secret when necessary, but never beyond later independent scrutiny.",
			"delta": {"restraint": 29, "centralisation": -15, "confidence": 5},
			"policy": {"secrecyPolicy": "charter_review"},
			"kingdom_rep": 4,
			"text": "Seraphine creates a review bench outside her ordinary council, sworn to secrecy but empowered to inspect sealed orders after immediate danger passes. “A lock can be necessary. The person holding the key should still know someone will count the rooms later.”"
		},
		"narrow_seals": {
			"label": "Keep secrecy case-by-case. Require written reasons and expiry dates, but leave final authority with the Crown.",
			"delta": {"restraint": 7, "centralisation": 4, "confidence": 3},
			"policy": {"secrecyPolicy": "narrow_seals"},
			"kingdom_rep": 2,
			"text": "Seraphine keeps final authority but orders every sealed matter to carry a reason, an owner and a review date."
		},
		"royal_secrets": {
			"label": "Formalise a secret Crown council empowered to act without public review when the Queen judges the realm threatened.",
			"delta": {"restraint": -31, "centralisation": 28, "confidence": 9},
			"policy": {"secrecyPolicy": "royal_secrets"},
			"kingdom_rep": 5,
			"text": "Seraphine creates a permanent inner council able to seal investigations, redirect funds and detain suspected agents during declared threats. Its records answer to the monarch alone. “Enemies adapt to rules they can see. Then some of our rules will not be visible.”"
		}
	}
}

const REACTIONS := {
	"public_audit": {"wren_talbot": 3, "ser_aldric_thorne": 3, "reyna_fletcher": 2},
	"emergency_seizure": {"wren_talbot": -2, "ser_aldric_thorne": -2, "mirabel_quill": -2, "reyna_fletcher": -3},
	"brokered_limits": {"mirabel_quill": 1, "fenn_oakheart": 1, "reyna_fletcher": 1},
	"equal_law": {"wren_talbot": 3, "ser_aldric_thorne": 3, "fenn_oakheart": 2, "reyna_fletcher": 3, "brother_alden": 2},
	"security_zones": {"wren_talbot": -1, "fenn_oakheart": -1, "brother_alden": -1},
	"collective_penalties": {"wren_talbot": -5, "ser_aldric_thorne": -4, "fenn_oakheart": -4, "reyna_fletcher": -4, "brother_alden": -5},
	"charter_review": {"wren_talbot": 3, "ser_aldric_thorne": 3, "mirabel_quill": 3, "reyna_fletcher": 3},
	"narrow_seals": {"mirabel_quill": 1, "reyna_fletcher": 1},
	"royal_secrets": {"wren_talbot": -4, "ser_aldric_thorne": -3, "mirabel_quill": -5, "reyna_fletcher": -5, "brother_alden": -2}
}


const QUEEN_REACTION_LINES := {
	"emergency_seizure": [
		{"companion_id":"ser_aldric_thorne","merge_key":"seraphine:emergency_power","urgency":2,"public_text":"Your Majesty, emergency authority should still answer to law. If the seizures are necessary, record what was taken and why.","deferred_text":"Aldric lowers his voice. “The seizure may work. What worries me is how easily necessity becomes precedent.”"},
		{"companion_id":"reyna_fletcher","merge_key":"seraphine:emergency_power","urgency":1,"whisper_text":"Fast and effective. Also exactly the sort of power nobody gives back willingly.","deferred_text":"Reyna glances back toward the palace. “That was efficient. Efficiency is not the same thing as safety.”"}
	],
	"collective_penalties": [
		{"companion_id":"wren_talbot","merge_key":"seraphine:collective_punishment","urgency":3,"public_text":"No. Punish the people who hid raiders. Do not make everyone nearby guilty because finding the right person is harder.","deferred_text":"Wren waits until nobody else is close. “If guilt belongs to a village instead of a person, power never has to prove anything.”"},
		{"companion_id":"reyna_fletcher","merge_key":"seraphine:collective_punishment","urgency":2,"whisper_text":"This will buy quiet and destroy informants. Frightened communities stop telling patrols what they know.","deferred_text":"Reyna says quietly, “Collective penalties make intelligence worse. Everyone learns that speaking to us can punish their neighbours.”"},
		{"companion_id":"brother_alden","merge_key":"seraphine:collective_punishment","urgency":1,"privacy_threshold":2,"deferred_text":"Alden says, “There is a difference between accepting collateral harm and declaring innocent people part of the punishment.”"}
	],
	"royal_secrets": [
		{"companion_id":"mirabel_quill","merge_key":"seraphine:unreviewable_secrecy","urgency":2,"whisper_text":"Dangerous knowledge sometimes needs a locked door. It does not need a door whose existence cannot be questioned.","deferred_text":"Mirabel folds her arms. “I believe in restricted knowledge. I do not believe the person hiding it should be the only person allowed to decide whether hiding it was justified.”"},
		{"companion_id":"reyna_fletcher","merge_key":"seraphine:unreviewable_secrecy","urgency":2,"whisper_text":"A secret council with no outside review is an intelligence service that gets to grade its own mistakes.","deferred_text":"Reyna says, “Secrets are tools. Making secrecy permanent turns the tool into the institution.”"},
		{"companion_id":"brother_alden","merge_key":"seraphine:unreviewable_secrecy","urgency":1,"deferred_text":"Alden says, “Some things must be done quietly. I am less comfortable with deciding that nobody living later may ask what was done.”"}
	],
	"public_audit": [
		{"companion_id":"mirabel_quill","merge_key":"seraphine:accountability","defer":true,"deferred_text":"Mirabel smiles faintly. “An institution voluntarily leaving evidence for people who may disagree with it later. Rarer than it should be.”"}
	],
	"equal_law": [
		{"companion_id":"wren_talbot","merge_key":"seraphine:equal_law","defer":true,"deferred_text":"Wren says, “I noticed what you did in there. You made them prove who actually did something before reaching for punishment.”"}
	],
	"charter_review": [
		{"companion_id":"reyna_fletcher","merge_key":"seraphine:accountability","defer":true,"deferred_text":"Reyna nods once. “Keep secrets when you must. Keep records so somebody can tell later whether you really had to.”"}
	]
}

const THEMES := {
	COMPANY_QUEST: {
		"public_audit": ["accountable_authority", "institutional_process", "scrutiny"],
		"emergency_seizure": ["practical_protection", "expendable_people", "private_solution"],
		"brokered_limits": ["correctable_institution", "proportionality", "shared_cost"],
		"queen_decides": ["agency"]
	},
	BORDER_QUEST: {
		"equal_law": ["institutional_process", "proportionality", "accountable_authority"],
		"security_zones": ["practical_protection", "contextual_limits", "trust_gamble"],
		"collective_penalties": ["practical_protection", "expendable_people", "externalised_cost"],
		"queen_decides": ["agency"]
	},
	SECRETS_QUEST: {
		"charter_review": ["scrutiny", "accountable_authority", "correctable_institution", "contextual_limits"],
		"narrow_seals": ["contextual_limits", "practical_protection"],
		"royal_secrets": ["institutional_coverup", "practical_protection", "private_solution"],
		"queen_decides": ["agency"]
	}
}

const POSTURE_TEXT := {
	"ruthless": "Seraphine now treats hesitation itself as a danger. She still distinguishes enemies from subjects, but she is increasingly willing to decide who belongs in which category before a court ever does.",
	"hard_crown": "Seraphine has become a strong centraliser. She will use law where she can, but increasingly believes the Crown must be able to move faster than ordinary institutions when the kingdom is threatened.",
	"restrained": "Seraphine has become unusually deliberate about limits on her own power. She still acts decisively, but increasingly insists that emergency authority must leave a record, a review and a way back to ordinary law.",
	"rule_bound": "Seraphine increasingly treats procedure as part of state strength rather than an inconvenience, though she still keeps considerable discretion in reserve.",
	"pragmatic": "Seraphine remains pragmatic: willing to bend institutions when pressed, but not yet committed to either concentrated royal power or strong limits on it."
}

static func definition_for(quest_id: String) -> Dictionary:
	if not CHAPTERS.has(quest_id):
		return {}
	var chapter: Dictionary = CHAPTERS[quest_id]
	var prerequisites: Array[String] = []
	if quest_id == BORDER_QUEST:
		prerequisites.append(COMPANY_QUEST)
	elif quest_id == SECRETS_QUEST:
		prerequisites.append(BORDER_QUEST)
	return {
		"id": quest_id,
		"title": String(chapter.get("title", "")),
		"giver": "Queen Seraphine Corrin",
		"description": String(chapter.get("intro", "")),
		"prerequisites": prerequisites,
		"objectives": [
			{"id": "hear_counsel", "description": "Hear the required counsel before the Queen decides.", "target": 2.0, "required": true}
		]
	}


static func register_definitions(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	for quest_id in [COMPANY_QUEST, BORDER_QUEST, SECRETS_QUEST]:
		if not journal.quest_definitions.has(quest_id):
			var result := journal.register_quest_definition(definition_for(quest_id))
			if result.get("ok", false) != true:
				return result
	if not journal.merchant_influence.get("ironbond_company", {}).has("silverhart_kingdom"):
		journal.seed_merchant_influence("ironbond_company", "silverhart_kingdom", 30.0)
	return {"ok": true}


static func ensure_state(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {}
	var state: Dictionary = journal.world_flags.get(STATE_FLAG, {})
	if state.is_empty():
		state = {
			"version": 1,
			"restraint": 10,
			"centralisation": 5,
			"confidence": 0,
			"alignment": "independent",
			"known_keys": [],
			"history": [],
			"policies": {}
		}
	state["restraint"] = _clamp_score(state.get("restraint", 10))
	state["centralisation"] = _clamp_score(state.get("centralisation", 5))
	state["confidence"] = _clamp_score(state.get("confidence", 0))
	if not (state.get("known_keys", []) is Array):
		state["known_keys"] = []
	if not (state.get("history", []) is Array):
		state["history"] = []
	if not (state.get("policies", {}) is Dictionary):
		state["policies"] = {}
	journal.world_flags[STATE_FLAG] = state
	return state


static func record(journal: CampaignJournal, key: String, delta: Dictionary = {}, reason: String = "") -> bool:
	var state := ensure_state(journal)
	if state.is_empty() or key.is_empty():
		return false
	var known: Array = state.get("known_keys", [])
	if known.has(key):
		return false
	known.append(key)
	if known.size() > 160:
		known = known.slice(known.size() - 160)
	state["known_keys"] = known
	state["restraint"] = _clamp_score(float(state.get("restraint", 10)) + float(delta.get("restraint", 0)))
	state["centralisation"] = _clamp_score(float(state.get("centralisation", 5)) + float(delta.get("centralisation", 0)))
	state["confidence"] = _clamp_score(float(state.get("confidence", 0)) + float(delta.get("confidence", 0)))
	if delta.get("policy", {}) is Dictionary:
		var policies: Dictionary = state.get("policies", {})
		policies.merge(delta.get("policy", {}), true)
		state["policies"] = policies
	var history: Array = state.get("history", [])
	history.append({
		"key": key,
		"reason": reason if not reason.is_empty() else key,
		"at": 0.0 if journal.world_flags.get("seraphine_arc_world_seconds", null) == null else float(journal.world_flags.get("seraphine_arc_world_seconds", 0.0)),
		"restraint": state["restraint"],
		"centralisation": state["centralisation"],
		"confidence": state["confidence"]
	})
	if history.size() > 100:
		history = history.slice(history.size() - 100)
	state["history"] = history
	journal.world_flags[STATE_FLAG] = state
	return true


static func posture(journal: CampaignJournal) -> String:
	var state := ensure_state(journal)
	if state.is_empty():
		return "pragmatic"
	var restraint := int(state.get("restraint", 10))
	var centralisation := int(state.get("centralisation", 5))
	if restraint <= -20 and centralisation >= 30:
		return "ruthless"
	if restraint >= 30 and centralisation <= 35:
		return "restrained"
	if centralisation >= 40:
		return "hard_crown"
	if restraint >= 20:
		return "rule_bound"
	return "pragmatic"


static func posture_text(journal: CampaignJournal) -> String:
	return String(POSTURE_TEXT.get(posture(journal), POSTURE_TEXT["pragmatic"]))


static func confidence_text(journal: CampaignJournal) -> String:
	var state := ensure_state(journal)
	var value := int(state.get("confidence", 0))
	if value >= 45:
		return "She trusts your judgement enough to ask what you think before her council has agreed what it thinks."
	if value >= 20:
		return "She regards you as a useful and unusually credible adviser, not merely a successful adventurer."
	if value <= -35:
		return "Whatever the kingdom may owe you, Seraphine now treats your political judgement as something to guard against."
	if value <= -15:
		return "She respects some of what you have done, but no longer assumes your advice serves the Crown."
	return "She listens to you, but has not yet decided whether your judgement is something she can rely on."


static func _world_seconds(simulation: WorldSimulation) -> float:
	return simulation.clock.world_seconds if simulation != null else 0.0


static func _surface_power(journal: CampaignJournal) -> float:
	if journal == null:
		return 30.0
	if journal.world_flags.has(SURFACE_POWER_FLAG):
		return float(journal.world_flags[SURFACE_POWER_FLAG])
	return 40.0


static func _influence(journal: CampaignJournal) -> float:
	if journal == null:
		return 30.0
	return journal.merchant_influence_for("ironbond_company", "silverhart_kingdom") if journal.merchant_influence.get("ironbond_company", {}).has("silverhart_kingdom") else 30.0


static func can_start(simulation: WorldSimulation, quest_id: String) -> bool:
	if simulation == null or simulation.campaign_journal == null or not CHAPTERS.has(quest_id):
		return false
	var journal := simulation.campaign_journal
	if not journal.quest_state(quest_id).is_empty():
		return false
	if quest_id == COMPANY_QUEST:
		return _influence(journal) >= 25.0 or _surface_power(journal) >= 25.0 or not String(journal.world_flags.get("ironbond_player_side", "")).is_empty()
	var previous_id := COMPANY_QUEST if quest_id == BORDER_QUEST else BORDER_QUEST
	var previous := journal.quest_state(previous_id)
	if String(previous.get("status", "")) != "completed":
		return false
	var completed_at := float(journal.world_flags.get("seraphine_arc_completed_at:" + previous_id, -1.0))
	return completed_at >= 0.0 and _world_seconds(simulation) - completed_at >= DELAY_SECONDS


static func active_quest(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {}
	for quest_id in [COMPANY_QUEST, BORDER_QUEST, SECRETS_QUEST]:
		var state := journal.quest_state(quest_id)
		if String(state.get("status", "")) == "active":
			state["quest_id"] = quest_id
			return state
	return {}


static func start_quest(simulation: WorldSimulation, quest_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	if not can_start(simulation, quest_id):
		return {"ok": false, "reason": "chapter_not_available"}
	var journal := simulation.campaign_journal
	var registered := register_definitions(journal)
	if registered.get("ok", false) != true:
		return registered
	# Initialise the durable governance posture as soon as the first chapter starts.
	# Tests and downstream systems may inspect this state before the first policy resolves.
	ensure_state(journal)
	var started := journal.start_quest(quest_id)
	if started.get("ok", false) == true:
		journal.world_flags[ACTIVE_CHAPTER_FLAG] = quest_id
		journal.world_flags["seraphine_arc_world_seconds"] = _world_seconds(simulation)
	return started


static func _counsel_decision_id(key: String) -> String:
	return "counsel_" + key


static func mark_consultation(simulation: WorldSimulation, key: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	var active := active_quest(journal)
	var quest_id := String(active.get("quest_id", ""))
	if quest_id.is_empty() or not CHAPTERS[quest_id].consult.has(key):
		return {"ok": false, "reason": "counsel_not_required"}
	var decisions: Dictionary = active.get("decisions", {})
	if decisions.has(_counsel_decision_id(key)):
		return {"ok": true, "already_recorded": true}
	var counsel: Dictionary = COUNSEL.get(key, {})
	var recorded := journal.record_decision(quest_id, _counsel_decision_id(key), String(counsel.get("name", key)))
	if recorded.get("ok", false) != true:
		return recorded
	var count := 0
	var updated: Dictionary = journal.quest_state(quest_id).get("decisions", {})
	for required_key in CHAPTERS[quest_id].consult:
		if updated.has(_counsel_decision_id(required_key)):
			count += 1
	journal.set_objective_progress(quest_id, "hear_counsel", float(count))
	if count >= CHAPTERS[quest_id].consult.size():
		journal.world_flags["seraphine_arc_world_seconds"] = _world_seconds(simulation)
	return {"ok": true, "recorded": true, "consultations": count, "ready": count >= CHAPTERS[quest_id].consult.size()}


static func ready_to_resolve(journal: CampaignJournal, quest_id: String) -> bool:
	var state := journal.quest_state(quest_id) if journal != null else {}
	if String(state.get("status", "")) != "active":
		return false
	var decisions: Dictionary = state.get("decisions", {})
	for key in CHAPTERS[quest_id].consult:
		if not decisions.has(_counsel_decision_id(key)):
			return false
	return true


static func _missing_counsel(journal: CampaignJournal, quest_id: String) -> Array[String]:
	var missing: Array[String] = []
	var state := journal.quest_state(quest_id)
	var decisions: Dictionary = state.get("decisions", {})
	for key in CHAPTERS[quest_id].consult:
		if not decisions.has(_counsel_decision_id(key)):
			missing.append(String(COUNSEL[key].get("name", key)))
	return missing


static func dialogue_for_counselor(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var active := active_quest(simulation.campaign_journal)
	var quest_id := String(active.get("quest_id", ""))
	if quest_id.is_empty():
		return {}
	for key in CHAPTERS[quest_id].consult:
		var counsel: Dictionary = COUNSEL[key]
		if npc_id in counsel.get("ids", []) and not active.get("decisions", {}).has(_counsel_decision_id(key)):
			return _dialogue(String(counsel.get("name", npc_id)), String(counsel.get("text", "")), [
				{"id": "seraphine_arc_counsel:" + key, "label": "I’ll take that back to the Queen."}
			])
	return {}


static func dialogue_for_queen(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	sync_existing_consequences(simulation)
	var active := active_quest(journal)
	var quest_id := String(active.get("quest_id", ""))
	if not quest_id.is_empty():
		var chapter: Dictionary = CHAPTERS[quest_id]
		if ready_to_resolve(journal, quest_id):
			var choices: Array[Dictionary] = []
			for outcome_id in OUTCOMES[quest_id]:
				var spec: Dictionary = OUTCOMES[quest_id][outcome_id]
				choices.append({"id": "seraphine_arc_resolve:" + outcome_id, "label": String(spec.get("label", outcome_id))})
			choices.append({"id": "seraphine_arc_queen_decides", "label": "You have heard everyone. Make the decision you think the Crown can live with."})
			choices.append({"id": "seraphine_arc_companion_review", "label": "Consider your companions."})
			return _dialogue("Queen Seraphine Corrin", String(chapter.get("decision", "")), choices)
		var missing := _missing_counsel(journal, quest_id)
		return _dialogue("Queen Seraphine Corrin", String(chapter.get("intro", "")) + "\n\nYou still need to hear: " + " and ".join(PackedStringArray(missing)) + ".", [
			{"id": "conversation_end", "label": "I’ll bring you their counsel."}
		])
	for candidate in [COMPANY_QUEST, BORDER_QUEST, SECRETS_QUEST]:
		if can_start(simulation, candidate):
			var chapter: Dictionary = CHAPTERS[candidate]
			return _dialogue("Queen Seraphine Corrin", String(chapter.get("intro", "")), [
				{"id": "seraphine_arc_start:" + candidate, "label": "I’ll hear the people who have to live with the decision."},
				{"id": "conversation_end", "label": "Tell me when you have enough to decide."}
			])
	var final_state := journal.quest_state(SECRETS_QUEST)
	if String(final_state.get("status", "")) == "completed":
		var body := posture_text(journal) + "\n\n" + confidence_text(journal)
		var choices: Array[Dictionary] = []
		if String(ensure_state(journal).get("alignment", "independent")) == "independent":
			for choice in _alignment_choices(journal):
				choices.append(choice)
		else:
			choices.append({"id": "conversation_end", "label": "Understood."})
		return _dialogue("Queen Seraphine Corrin", body, choices)
	return _dialogue("Queen Seraphine Corrin", "The Crown has no new decree for you today. Seraphine is still weighing the kingdom’s obligations against its fears.", [
		{"id": "conversation_end", "label": "As you wish, Your Majesty."}
	])


static func _alignment_choices(journal: CampaignJournal) -> Array[Dictionary]:
	var hard := posture(journal) in ["ruthless", "hard_crown"]
	var choices: Array[Dictionary] = []
	if hard:
		choices.append({"id": "seraphine_arc_alignment:crown_loyalist", "label": "You did what weaker rulers would not. I’m with you."})
		choices.append({"id": "seraphine_arc_alignment:crown_opponent", "label": "This has gone too far. I won’t help make emergency rule permanent."})
		choices.append({"id": "seraphine_arc_alignment:ironbond_counterweight", "label": "Ironbond may be greedy, but it may be the only power you cannot simply command."})
	else:
		choices.append({"id": "seraphine_arc_alignment:crown_reformer", "label": "A Crown strong enough to accept limits is one I can stand beside."})
		choices.append({"id": "seraphine_arc_alignment:independent_ally", "label": "I’ll serve the kingdom, but I won’t become part of the court."})
	choices.append({"id": "conversation_end", "label": "I haven’t decided where I stand."})
	return choices


static func autonomous_outcome(simulation: WorldSimulation, quest_id: String) -> String:
	var journal := simulation.campaign_journal
	var state := ensure_state(journal)
	var restraint := float(state.get("restraint", 10))
	var centralisation := float(state.get("centralisation", 5))
	if quest_id == COMPANY_QUEST:
		return "emergency_seizure" if ((centralisation >= 25.0 and restraint <= 10.0) or (_surface_power(journal) >= 70.0 and restraint < 25.0)) else ("public_audit" if restraint >= 22.0 else "brokered_limits")
	if quest_id == BORDER_QUEST:
		return "collective_penalties" if centralisation >= 45.0 and restraint <= -10.0 else ("equal_law" if restraint >= 28.0 else "security_zones")
	return "royal_secrets" if centralisation >= 45.0 and restraint <= -10.0 else ("charter_review" if restraint >= 30.0 else "narrow_seals")


static func resolve(simulation: WorldSimulation, outcome: String, queen_decides: bool = false) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	var active := active_quest(journal)
	var quest_id := String(active.get("quest_id", ""))
	if quest_id.is_empty() or not ready_to_resolve(journal, quest_id):
		return {"ok": false, "reason": "counsel_incomplete"}
	var effective_outcome := autonomous_outcome(simulation, quest_id) if queen_decides else outcome
	if not OUTCOMES[quest_id].has(effective_outcome):
		return {"ok": false, "reason": "unknown_outcome"}
	var spec: Dictionary = OUTCOMES[quest_id][effective_outcome]
	var recorded_resolution := journal.record_decision(quest_id, "resolution", "queen_decides" if queen_decides else effective_outcome)
	if recorded_resolution.get("ok", false) != true:
		return recorded_resolution
	journal.record_decision(quest_id, "effective_resolution", effective_outcome)
	var completed := journal.complete_quest(quest_id)
	if completed.get("ok", false) != true:
		return completed
	var now := _world_seconds(simulation)
	journal.world_flags["seraphine_arc_completed_at:" + quest_id] = now
	journal.world_flags[ACTIVE_CHAPTER_FLAG] = ""
	journal.world_flags["seraphine_arc_world_seconds"] = now
	var delta: Dictionary = spec.get("delta", {}).duplicate(true)
	if queen_decides:
		delta.erase("confidence")
	record(journal, "resolution:%s:%s" % [quest_id, effective_outcome], delta, "Queen Seraphine resolved %s: %s" % [quest_id, effective_outcome])
	if queen_decides:
		record(journal, "trusted:%s" % quest_id, {"confidence": 10}, "trusted Seraphine to decide %s" % quest_id)
	var policies: Dictionary = ensure_state(journal).get("policies", {})
	policies.merge(spec.get("policy", {}), true)
	var state := ensure_state(journal)
	state["policies"] = policies
	journal.world_flags[STATE_FLAG] = state
	var effects := _apply_outcome_effects(simulation, quest_id, effective_outcome, spec)
	var evidence_choice := "queen_decides" if queen_decides else effective_outcome
	var evidence_tags: Dictionary = QUEEN_POLICY_TAGS.get(evidence_choice, {}).duplicate(true)
	var behaviour_evidence: Dictionary = {}
	if not evidence_tags.is_empty():
		behaviour_evidence = COMPANION_RUNTIME.record_player_choice(
			simulation,
			"seraphine_governance:%s:%s" % [quest_id, evidence_choice],
			quest_id,
			evidence_choice,
			evidence_tags,
			{"chapter_id":quest_id,"effective_resolution":effective_outcome,"delegated_to_queen":queen_decides},
			PARTY_REACTIONS.verified_witness_ids(simulation)
		)
	var party_reaction_presentation := _route_queen_reactions(simulation, effective_outcome) if not queen_decides else {"immediate":[], "queued":[]}
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		player.experience += 400 if quest_id == SECRETS_QUEST else 300
	return {
		"ok": true,
		"quest_completed": true,
		"quest_id": quest_id,
		"resolution": "queen_decides" if queen_decides else effective_outcome,
		"effective_resolution": effective_outcome,
		"world_effects": effects,
		"behaviour_evidence": behaviour_evidence,
		"party_reaction_presentation": party_reaction_presentation,
		"text": String(spec.get("text", "")),
		"status_message": "Royal arc complete: %s." % String(CHAPTERS[quest_id].get("title", quest_id))
	}


static func _apply_outcome_effects(simulation: WorldSimulation, quest_id: String, outcome: String, spec: Dictionary) -> Dictionary:
	var journal := simulation.campaign_journal
	var effects := {"policy": spec.get("policy", {}).duplicate(true)}
	var power_delta := float(spec.get("power", 0.0))
	if not is_zero_approx(power_delta):
		var surface := clampf(_surface_power(journal) + power_delta, 0.0, 100.0)
		journal.world_flags[SURFACE_POWER_FLAG] = surface
		if not journal.merchant_influence.get("ironbond_company", {}).has("silverhart_kingdom"):
			journal.seed_merchant_influence("ironbond_company", "silverhart_kingdom", 30.0)
		journal.adjust_merchant_influence("ironbond_company", "silverhart_kingdom", _js_round(power_delta * 0.7), "Seraphine's Crown and Company policy")
		effects["ironbond_surface_power"] = surface
	var ironbond_rep := float(spec.get("ironbond_rep", 0.0))
	if not is_zero_approx(ironbond_rep):
		effects["ironbond_reputation"] = journal.adjust_faction_reputation("ironbond_company", ironbond_rep, 15.0, "Seraphine's Crown and Company policy")
	var kingdom_rep := float(spec.get("kingdom_rep", 0.0))
	if not is_zero_approx(kingdom_rep):
		effects["kingdom_reputation"] = journal.adjust_faction_reputation("silverhart_kingdom", kingdom_rep, 10.0, "Seraphine's royal policy")
	var goblin_rep := float(spec.get("goblin_rep", 0.0))
	if not is_zero_approx(goblin_rep):
		effects["goblin_reputation"] = journal.adjust_faction_reputation("goblin_tribe", goblin_rep, 15.0, "Seraphine's border policy")
		effects["orc_reputation_cascade"] = journal.adjust_faction_reputation("orc_raiders", goblin_rep * 0.35, 15.0 * 0.35, "Border-policy consequences reported from the Skarn-tooth tribe")
	var security := float(spec.get("security", 0.0))
	if not is_zero_approx(security):
		effects["aldervale_security"] = journal.adjust_region_stat("aldervale", "security", security, "Seraphine's border decree")
	effects["companion_reactions"] = _apply_companion_reactions(simulation, quest_id, outcome)
	journal.world_flags["seraphine_arc_last_world_effects"] = effects.duplicate(true)
	return effects


static func _source_reaction_channel(reaction: Dictionary) -> String:
	if bool(reaction.get("defer", false)):
		return "defer"
	var companion_id := String(reaction.get("companion_id", ""))
	var scores: Dictionary = PARTY_REACTIONS.PROFILES.get(companion_id, {"public":0.33,"whisper":0.33,"defer":0.34}).duplicate(true)
	var urgency := float(reaction.get("urgency", 0))
	scores["public"] = float(scores.get("public", 0.0)) + urgency * 0.08
	scores["defer"] = float(scores.get("defer", 0.0)) - urgency * 0.05
	if bool(reaction.get("criticism_of_player", false)):
		scores["public"] = float(scores.get("public", 0.0)) - 0.18
		scores["defer"] = float(scores.get("defer", 0.0)) + 0.16
	if bool(reaction.get("sensitive", false)):
		scores["public"] = float(scores.get("public", 0.0)) - 0.20
		scores["whisper"] = float(scores.get("whisper", 0.0)) + 0.18
	if not String(reaction.get("public_text", "")).strip_edges().is_empty():
		scores["public"] = float(scores.get("public", 0.0)) + 0.08
	if not String(reaction.get("whisper_text", "")).strip_edges().is_empty():
		scores["whisper"] = float(scores.get("whisper", 0.0)) + 0.08
	var preferred_channel := String(reaction.get("preferred_channel", ""))
	if scores.has(preferred_channel):
		scores[preferred_channel] = float(scores.get(preferred_channel, 0.0)) + 0.5
	var channels: Array[String] = ["public", "whisper", "defer"]
	channels.sort_custom(func(a: String, b: String) -> bool:
		return float(scores.get(a, 0.0)) > float(scores.get(b, 0.0))
	)
	return channels[0] if not channels.is_empty() else "defer"


static func _route_queen_reactions(simulation: WorldSimulation, outcome: String) -> Dictionary:
	var presentation := {"immediate":[], "queued":[]}
	var immediate_slot_claimed := false
	var deferred_slot_claimed := false
	var event_id := "seraphine:" + outcome
	for reaction_value in QUEEN_REACTION_LINES.get(outcome, []):
		if not reaction_value is Dictionary:
			continue
		var reaction: Dictionary = reaction_value
		var companion_id := String(reaction.get("companion_id", ""))
		if not simulation.is_party_member(companion_id) and not simulation.is_party_member("companion_" + companion_id):
			continue
		var source_channel := _source_reaction_channel(reaction)
		var use_immediate_slot := source_channel != "defer" and not immediate_slot_claimed
		if not use_immediate_slot and deferred_slot_claimed:
			break
		var routed := reaction.duplicate(true)
		routed["event_id"] = event_id
		routed["topic"] = "Queen Seraphine's decision"
		routed["privacy_threshold"] = int(reaction.get("privacy_threshold", 2))
		if use_immediate_slot:
			immediate_slot_claimed = true
			routed["channels"] = [source_channel]
		else:
			deferred_slot_claimed = true
			routed["channels"] = ["defer"]
			routed["defer"] = true
		var result := PARTY_REACTIONS.route_reactions(simulation, [routed], event_id)
		for immediate_value in result.get("immediate", []):
			presentation["immediate"].append(immediate_value)
		for queued_value in result.get("queued", []):
			presentation["queued"].append(queued_value)
	return presentation


static func _apply_companion_reactions(simulation: WorldSimulation, quest_id: String, outcome: String) -> Dictionary:
	var reactions: Dictionary = REACTIONS.get(outcome, {})
	var applied: Dictionary = {}
	var relationships := COMPANION_RUNTIME.relationship_state_for(simulation)
	if relationships == null:
		return applied
	for companion_id_value in reactions:
		var companion_id := String(companion_id_value)
		if not simulation.is_party_member(companion_id) and not simulation.is_party_member("companion_" + companion_id):
			continue
		var approval := int(reactions[companion_id_value])
		var changes := {"approval": approval}
		var event_key := "seraphine_arc:%s:%s" % [quest_id, outcome]
		var result := relationships.record_event(companion_id, event_key, changes, "reacted to Queen Seraphine's %s decision" % CHAPTERS[quest_id].get("title", quest_id))
		applied[companion_id] = {"approval": approval, "relationship": result}
	var previous: Dictionary = simulation.campaign_journal.world_flags.get("seraphine_companion_approval", {})
	for companion_id_value in applied:
		var companion_id := String(companion_id_value)
		previous[companion_id] = int(previous.get(companion_id, 0)) + int(applied[companion_id]["approval"])
	simulation.campaign_journal.world_flags["seraphine_companion_approval"] = previous
	return applied


static func sync_existing_consequences(simulation: WorldSimulation) -> void:
	if simulation == null or simulation.campaign_journal == null:
		return
	var journal := simulation.campaign_journal
	journal.world_flags["seraphine_arc_world_seconds"] = _world_seconds(simulation)
	var wizard := journal.quest_state("wizard_vendetta")
	if String(wizard.get("status", "")) == "completed" and String(wizard.get("decisions", {}).get("resolution", "")) == "queen":
		record(journal, "existing:wizard_evidence", {"confidence": 7, "centralisation": 2}, "trusted the Crown with evidence against its own Court Wizard")
	if journal.world_flags.get("chancellor_tunnel_reported_to_queen", false) == true or journal.world_flags.get("chancellorTunnelReportedToQueen", false) == true:
		record(journal, "existing:tunnel", {"confidence": 9, "centralisation": 5, "restraint": -2}, "reported the thieves’ tunnel beneath the council chamber")
	var phylactery_state := String(journal.world_flags.get("lich_phylactery_state", ""))
	if phylactery_state == "returned" or journal.world_flags.get("phylactery_returned", false) == true:
		record(journal, "existing:phylactery", {"confidence": 9, "centralisation": 3}, "entrusted dangerous necromantic evidence to the Crown")
	var wren := journal.quest_state("wren_crown_quiet_hand")
	if String(wren.get("status", "")) == "completed":
		var wren_decisions: Dictionary = wren.get("decisions", {})
		var resolution := String(wren_decisions.get("resolution", wren.get("effective_resolution", "")))
		if resolution == "wren_decides":
			resolution = String(wren_decisions.get("effective_resolution", wren_decisions.get("wren_decision", "wren_decides")))
		if resolution == "public_inquiry":
			record(journal, "existing:wren_inquiry", {"restraint": 10, "centralisation": -2}, "the Crown survived public scrutiny of an old cover-up")
		elif resolution == "restore_names":
			record(journal, "existing:wren_names", {"restraint": 7}, "the Crown accepted public repair for people its own offices erased")
		elif resolution == "bury_for_stability":
			record(journal, "existing:wren_bury", {"restraint": -13, "centralisation": 8}, "an old Crown scandal was buried again for stability")


static func choose_alignment(simulation: WorldSimulation, alignment: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	var state := ensure_state(journal)
	if String(state.get("alignment", "independent")) != "independent":
		return {"ok": false, "reason": "alignment_already_chosen"}
	var changes := {}
	match alignment:
		"crown_loyalist":
			changes = {"confidence": 20}
			journal.adjust_faction_reputation("silverhart_kingdom", 10.0, 0.0, "stood with Seraphine as royal power hardened")
			if posture(journal) in ["ruthless", "hard_crown"]:
				journal.adjust_faction_reputation("ironbond_company", -10.0, 0.0, "supported Seraphine's royal centralisation")
			journal.world_flags["seraphine_royal_agent"] = true
		"crown_reformer":
			changes = {"confidence": 14, "restraint": 4}
			journal.adjust_faction_reputation("silverhart_kingdom", 7.0, 0.0, "remained close to the Crown while defending restraints")
		"crown_opponent":
			if posture(journal) not in ["ruthless", "hard_crown"]:
				return {"ok": false, "reason": "alignment_not_available"}
			changes = {"confidence": -28}
			journal.adjust_faction_reputation("silverhart_kingdom", -10.0, 15.0, "openly opposed Seraphine's direction")
		"ironbond_counterweight":
			if posture(journal) not in ["ruthless", "hard_crown"]:
				return {"ok": false, "reason": "alignment_not_available"}
			changes = {"confidence": -38, "centralisation": 2}
			journal.adjust_faction_reputation("ironbond_company", 18.0, 20.0, "decided Ironbond was a necessary counterweight to royal power")
			var surface := clampf(_surface_power(journal) + 10.0, 0.0, 100.0)
			journal.world_flags[SURFACE_POWER_FLAG] = surface
			journal.adjust_merchant_influence("ironbond_company", "silverhart_kingdom", 7.0, "Seraphine alignment strengthened Ironbond")
			if String(journal.world_flags.get("ironbond_player_side", "")).is_empty():
				journal.world_flags["ironbond_player_side"] = "ironbond"
			journal.world_flags["seraphine_ironbond_counterweight"] = true
		"independent_ally":
			changes = {"confidence": 5}
		_:
			return {"ok": false, "reason": "unknown_alignment"}
	state["alignment"] = alignment
	journal.world_flags[STATE_FLAG] = state
	record(journal, "alignment:" + alignment, changes, "chose the %s relationship with Queen Seraphine" % alignment)
	return {"ok": true, "alignment": alignment, "posture": posture(journal), "confidence": confidence_text(journal)}


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	if npc_id in [QUEEN_ID, "silverhart_queen", "queen_seraphine"]:
		return dialogue_for_queen(simulation)
	return dialogue_for_counselor(simulation, npc_id)


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_simulation"}
	if choice_id.begins_with("seraphine_arc_start:"):
		var quest_id := choice_id.trim_prefix("seraphine_arc_start:")
		var started := start_quest(simulation, quest_id)
		if started.get("ok", false) != true:
			return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
		return {"handled": true, "ok": true, "quest_started": true, "dialogue": dialogue_for_queen(simulation), "status_message": "Royal arc added: %s." % CHAPTERS[quest_id].get("title", quest_id)}
	if choice_id.begins_with("seraphine_arc_counsel:"):
		var key := choice_id.trim_prefix("seraphine_arc_counsel:")
		var result := mark_consultation(simulation, key)
		if result.get("ok", false) != true:
			return {"handled": true, "ok": false, "reason": String(result.get("reason", "counsel_failed"))}
		return {"handled": true, "ok": true, "dialogue": _dialogue(String(COUNSEL[key].get("name", key)), "I’ll take that back to the Queen. " + String(COUNSEL[key].get("text", "")), [{"id": "conversation_end", "label": "I’ll speak with Seraphine."}])}
	if choice_id == "seraphine_arc_companion_review":
		return {"handled": true, "ok": true, "dialogue": _companion_review_menu(simulation)}
	if choice_id.begins_with("seraphine_arc_companion_review_choice:"):
		var review_outcome := choice_id.trim_prefix("seraphine_arc_companion_review_choice:")
		return {"handled": true, "ok": true, "dialogue": _companion_review_choice(simulation, review_outcome)}
	if choice_id == "seraphine_arc_companion_review_back":
		return {"handled": true, "ok": true, "dialogue": dialogue_for_queen(simulation)}
	if choice_id.begins_with("seraphine_arc_companion_review_menu:"):
		return {"handled": true, "ok": true, "dialogue": _companion_review_menu(simulation)}
	if choice_id == "seraphine_arc_queen_decides":
		var trusted := resolve(simulation, "", true)
		return _resolution_response(trusted)
	if choice_id.begins_with("seraphine_arc_resolve:"):
		var outcome := choice_id.trim_prefix("seraphine_arc_resolve:")
		return _resolution_response(resolve(simulation, outcome, false))
	if choice_id.begins_with("seraphine_arc_alignment:"):
		var alignment := choice_id.trim_prefix("seraphine_arc_alignment:")
		var chosen := choose_alignment(simulation, alignment)
		if chosen.get("ok", false) != true:
			return {"handled": true, "ok": false, "reason": String(chosen.get("reason", "alignment_failed"))}
		return {"handled": true, "ok": true, "dialogue": _dialogue("Queen Seraphine Corrin", _alignment_line(alignment), [{"id": "conversation_end", "label": "Then we understand each other."}])}
	return {"handled": false}



static func _companion_review_menu(simulation: WorldSimulation) -> Dictionary:
	var active := active_quest(simulation.campaign_journal)
	var quest_id := String(active.get("quest_id", ""))
	if quest_id.is_empty():
		return dialogue_for_queen(simulation)
	var choices: Array[Dictionary] = []
	for outcome_id in OUTCOMES[quest_id]:
		var spec: Dictionary = OUTCOMES[quest_id][outcome_id]
		choices.append({
			"id": "seraphine_arc_companion_review_choice:" + outcome_id,
			"label": String(spec.get("label", outcome_id)).substr(0, 78)
		})
	choices.append({
		"id": "seraphine_arc_companion_review_choice:queen_decides",
		"label": "You have heard everyone. Make the decision you think the Crown can live with."
	})
	choices.append({"id": "seraphine_arc_companion_review_back", "label": "Back to the Queen."})
	return _dialogue("Your judgement", "Which royal policy do you want to think through? These notes use only personality clues you have actually learned from your companions.", choices)


static func _companion_review_choice(simulation: WorldSimulation, outcome: String) -> Dictionary:
	var active := active_quest(simulation.campaign_journal)
	var quest_id := String(active.get("quest_id", ""))
	if quest_id.is_empty() or not THEMES.get(quest_id, {}).has(outcome):
		return _dialogue("Your judgement", "There is no active royal decision to review.", [
			{"id": "seraphine_arc_companion_review_back", "label": "Back to the Queen."}
		])
	var label := "You have heard everyone. Make the decision you think the Crown can live with."
	if OUTCOMES.get(quest_id, {}).has(outcome):
		label = String(OUTCOMES[quest_id][outcome].get("label", outcome))
	var themes: Array = THEMES[quest_id][outcome]
	var body := DECISION_ANTICIPATION.review_text(simulation, quest_id, outcome, themes)
	body += "\n\nThese are inferences from what you have actually learned, not guarantees of how anyone will react."
	return _dialogue("Your judgement", label + "\n\n" + body, [
		{"id": "seraphine_arc_companion_review_menu:back", "label": "Consider another choice."},
		{"id": "seraphine_arc_companion_review_back", "label": "Back to the Queen."}
	])


static func _resolution_response(result: Dictionary) -> Dictionary:
	if result.get("ok", false) != true:
		return {"handled": true, "ok": false, "reason": String(result.get("reason", "resolution_failed"))}
	return {
		"handled": true,
		"ok": true,
		"quest_completed": true,
		"world_effects": result.get("world_effects", {}),
		"party_reaction_presentation": result.get("party_reaction_presentation", {}),
		"behaviour_evidence": result.get("behaviour_evidence", {}),
		"status_message": String(result.get("status_message", "")),
		"dialogue": _dialogue("Queen Seraphine Corrin", String(result.get("text", "")), [{"id": "conversation_end", "label": "Then it is decided."}])
	}


static func _alignment_line(alignment: String) -> String:
	match alignment:
		"crown_loyalist":
			return "Seraphine nods. “Good. I need people who understand the cost and still do not flinch from it.”"
		"crown_reformer":
			return "Seraphine smiles tiredly. “Then remind me a limit is not the same as a weakness, especially when I least want to hear it.”"
		"crown_opponent":
			return "The Queen goes still. “Then oppose me openly. I respect that more than loyalty performed in public and withdrawn in private.”"
		"ironbond_counterweight":
			return "Seraphine’s voice cools. “Preserve a private power because you fear public power more. Petra Voss will be delighted. I am not.”"
		_:
			return "You remain an independent ally. Seraphine accepts the distinction."


static func _js_round(value: float) -> int:
	return int(floor(value + 0.5))

static func _clamp_score(value: Variant) -> int:
	return clampi(_js_round(float(value)), -100, 100)


static func _dialogue(speaker: String, text: String, choices: Array[Dictionary]) -> Dictionary:
	return {"ok": true, "handled": true, "speaker": speaker, "text": text, "choices": choices.duplicate(true)}
