class_name CompanionDecisionAnticipationContent
extends RefCounted
## Knowledge-gated, qualitative anticipation of companion reactions to major
## choices. Never reads hidden relationship/personality scores and never changes
## approval, friendship or trust.

const KNOWLEDGE = preload("res://scripts/simulation/companion_personality_knowledge_state.gd")

const THEME_LABELS := {
	"accountable_authority":"making authority answer publicly for what it did",
	"agency":"leaving the decision with the person most directly affected",
	"repair":"repairing harm rather than treating punishment as the only form of justice",
	"proportionality":"separating accountability from maximum punishment",
	"institutional_coverup":"protecting an institution by leaving harmed people outside the record",
	"practical_protection":"accepting an ugly practical compromise to protect other people",
	"expendable_people":"making particular people carry the cost of a larger calculation",
	"honour_duty":"taking a promise seriously even when keeping it is costly",
	"honest_renegotiation":"changing an obligation openly rather than quietly discarding it",
	"shared_burden":"spreading a real obligation across more than one pair of shoulders",
	"martyrdom":"treating unnecessary self-sacrifice as proof that a duty is serious",
	"abandon_promise":"walking away from a promise without renegotiating it",
	"preserve_knowledge":"preserving difficult knowledge rather than erasing it",
	"scrutiny":"keeping dangerous knowledge open to scrutiny and context",
	"contextual_limits":"putting explicit limits around dangerous knowledge",
	"destroy_knowledge":"destroying knowledge because of what someone might do with it",
	"knowledge_risk":"accepting real risk in order to learn whether a dangerous method works",
	"risk_reduction":"reducing the chance that dangerous knowledge can be used carelessly",
	"adaptive_stewardship":"actively managing a living system instead of pretending either intervention or inaction is neutral",
	"preserve_ecosystem":"protecting a new living system that has already begun to function",
	"ecosystem_loss":"sacrificing a living system to restore a human use",
	"externalised_cost":"letting one neighbour carry most of the cost of a principled choice",
	"shared_cost":"making the beneficiaries of a choice share its cost and maintenance",
	"human_need":"treating an immediate human livelihood as a real part of the ecological decision",
	"institutional_process":"putting wrongdoing through a formal institution rather than settling it privately",
	"correctable_institution":"using an institution while requiring it to protect witnesses and confront its own failures",
	"repair_after_failure":"judging people partly by what they do after they have failed",
	"trust_gamble":"asking frightened people to carry a high-risk plan because they remain useful",
	"people_as_tools":"using vulnerable people chiefly as instruments for a larger plan",
	"private_solution":"solving the problem outside institutions because the system may not be trustworthy",
	"protect_vulnerable":"protecting people whose choices were shaped by fear or coercion",
	"individual_dignity":"refusing to let particular people disappear into a category or number",
	"active_compassion":"letting compassion create a concrete obligation to act",
	"urgent_harm":"prioritising an immediate ongoing danger over symbolic or institutional repair",
	"names_secondary":"treating names and individual records as less important than a broader duty or rite",
	"accept_mortality":"accepting limits around bodies, death and what can be preserved",
	"detachment":"stepping back from particular attachments in favour of a more universal view"
}

const TRAIT_RULES := {
	"Wren Talbot":{
		"authority":{"resonate":["accountable_authority","agency"],"tension":["institutional_coverup"]},
		"mercy":{"resonate":["repair","proportionality","protect_vulnerable"],"tension":["expendable_people"]},
		"attachment":{"resonate":["agency"],"tension":[]},
		"pragmatism":{"resonate":["practical_protection"],"tension":["expendable_people","people_as_tools"]}
	},
	"Ser Aldric Thorne":{
		"duty":{"resonate":["honour_duty","honest_renegotiation"],"tension":["abandon_promise"]},
		"burden":{"resonate":["shared_burden"],"tension":["martyrdom"]},
		"justice":{"resonate":["accountable_authority","institutional_process","correctable_institution","proportionality"],"tension":["institutional_coverup"]}
	},
	"Mirabel Quill":{
		"curiosity":{"resonate":["preserve_knowledge","scrutiny","knowledge_risk"],"tension":["destroy_knowledge"]},
		"roots":{"resonate":["agency"],"tension":[]},
		"responsibility":{"resonate":["scrutiny","contextual_limits","risk_reduction"],"tension":["knowledge_risk","people_as_tools"]}
	},
	"Fenn Oakheart":{
		"stewardship":{"resonate":["adaptive_stewardship","preserve_ecosystem","human_need"],"tension":["ecosystem_loss"]},
		"independence":{"resonate":["agency","honest_renegotiation"],"tension":[]},
		"reciprocity":{"resonate":["shared_cost"],"tension":["externalised_cost"]}
	},
	"Reyna Fletcher":{
		"trust":{"resonate":["repair_after_failure","correctable_institution"],"tension":["trust_gamble"]},
		"justice":{"resonate":["accountable_authority","institutional_process","correctable_institution"],"tension":["institutional_coverup"]},
		"interdependence":{"resonate":["shared_burden","shared_cost"],"tension":["trust_gamble"]}
	},
	"Brother Alden":{
		"engagement":{"resonate":["active_compassion","protect_vulnerable"],"tension":["detachment"]},
		"dignity":{"resonate":["individual_dignity","repair"],"tension":["expendable_people","names_secondary"]},
		"impermanence":{"resonate":["accept_mortality"],"tension":[]}
	}
}

const DECISIONS := {
	"wren_crown_quiet_hand":{
		"companion":"Wren Talbot",
		"choices":{
			"public_inquiry":["accountable_authority"],
			"restore_names":["repair","proportionality","accountable_authority"],
			"wren_decides":["agency"],
			"bury_for_stability":["practical_protection","institutional_coverup","expendable_people"]
		}
	},
	"aldric_measure_of_oath":{
		"companion":"Ser Aldric Thorne",
		"choices":{
			"literal_return":["honour_duty","martyrdom"],
			"bounded_service":["honour_duty","honest_renegotiation","shared_burden"],
			"formal_release":["honest_renegotiation","agency"],
			"aldric_decides":["agency","honour_duty"],
			"walk_away":["abandon_promise"]
		}
	},
	"mirabel_unquiet_concordance":{
		"companion":"Mirabel Quill",
		"choices":{
			"preserve_open":["preserve_knowledge","scrutiny","knowledge_risk"],
			"preserve_sealed":["preserve_knowledge","contextual_limits","scrutiny"],
			"destroy_appendix":["destroy_knowledge","risk_reduction"],
			"experiment":["knowledge_risk","scrutiny"]
		}
	},
	"fenn_living_boundary":{
		"companion":"Fenn Oakheart",
		"choices":{
			"preserve_marsh":["preserve_ecosystem","externalised_cost"],
			"drain_marsh":["human_need","ecosystem_loss"],
			"managed_spillway":["adaptive_stewardship","shared_cost","human_need","preserve_ecosystem"],
			"compensate_preserve":["preserve_ecosystem","shared_cost"]
		}
	},
	"reyna_empty_blind":{
		"companion":"Reyna Fletcher",
		"choices":{
			"turn_in":["institutional_process","accountable_authority"],
			"witness_deal":["correctable_institution","repair_after_failure","protect_vulnerable"],
			"double_agent":["trust_gamble","people_as_tools","practical_protection"],
			"let_disappear":["private_solution","protect_vulnerable"]
		}
	},
	"alden_uncounted":{
		"companion":"Brother Alden",
		"choices":{
			"restore_names":["individual_dignity","active_compassion","accountable_authority"],
			"quiet_memorial":["individual_dignity","repair"],
			"hunt_missing":["active_compassion","urgent_harm","names_secondary"],
			"rites_over_names":["accept_mortality","names_secondary","detachment"]
		}
	},
	"seraphine_crown_and_company":{
		"companion":"",
		"choices":{
			"public_audit":["accountable_authority","institutional_process","scrutiny"],
			"emergency_seizure":["practical_protection","expendable_people","private_solution"],
			"brokered_limits":["correctable_institution","proportionality","shared_cost"],
			"queen_decides":["agency"]
		}
	},
	"seraphine_border_decree":{
		"companion":"",
		"choices":{
			"equal_law":["institutional_process","proportionality","accountable_authority"],
			"security_zones":["practical_protection","contextual_limits","trust_gamble"],
			"collective_penalties":["practical_protection","expendable_people","externalised_cost"],
			"queen_decides":["agency"]
		}
	},
	"seraphine_what_crown_may_hide":{
		"companion":"",
		"choices":{
			"charter_review":["scrutiny","accountable_authority","correctable_institution","contextual_limits"],
			"narrow_seals":["contextual_limits","practical_protection"],
			"royal_secrets":["institutional_coverup","practical_protection","private_solution"],
			"queen_decides":["agency"]
		}
	}
}

const DISPLAY_NAMES := {
	"wren_talbot":"Wren Talbot",
	"aldric_thorne":"Ser Aldric Thorne",
	"ser_aldric_thorne":"Ser Aldric Thorne",
	"mirabel_quill":"Mirabel Quill",
	"fenn_oakheart":"Fenn Oakheart",
	"reyna_fletcher":"Reyna Fletcher",
	"brother_alden":"Brother Alden"
}
const DECISION_LABELS := {
	"wren_crown_quiet_hand":{
		"public_inquiry":"“We put everything before the Queen and ask for a public inquiry.”",
		"restore_names":"“Make Vane swear the truth into the record. Restore your parents’ names.”",
		"wren_decides":"“This is your family. You decide, and I will stand beside the choice.”",
		"bury_for_stability":"“We can leave the institution intact to protect the relief work.”"
	},
	"mirabel_unquiet_concordance":{
		"preserve_open":"“Keep the whole thing. Knowledge needs scrutiny, not a locked door.”",
		"preserve_sealed":"“Preserve it, but keep the dangerous appendix restricted.”",
		"destroy_appendix":"“Keep the harmless scholarship. Destroy the binding method.”",
		"experiment":"“Before deciding, we test the method under controlled conditions.”"
	}
}



static func _overlap(values: Array, themes: Array) -> Array[String]:
	var result: Array[String] = []
	for value in values:
		if themes.has(value):
			result.append(String(value))
	return result


static func _unique_labels(evidence: Array, key: String) -> Array[String]:
	var seen: Dictionary = {}
	var labels: Array[String] = []
	for item_value in evidence:
		var item: Dictionary = item_value
		for theme in item.get(key, []):
			var label := String(THEME_LABELS.get(String(theme), String(theme).replace("_", " ")))
			if not seen.has(label):
				seen[label] = true
				labels.append(label)
	return labels


static func impressions_for_choice(simulation: WorldSimulation, quest_id: String, outcome: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var decision: Dictionary = DECISIONS.get(quest_id, {})
	var decision_choices: Dictionary = decision.get("choices", {})
	var themes: Array = decision_choices.get(outcome, [])
	if simulation == null or simulation.campaign_journal == null or themes.is_empty():
		return result
	var primary_name := String(decision.get("companion", ""))
	for party_id in simulation.get_party_member_ids():
		var member_id := String(party_id)
		if member_id == simulation.player_character_id:
			continue
		var name := String(DISPLAY_NAMES.get(member_id, ""))
		if name.is_empty():
			var member := simulation.get_character(member_id)
			name = member.display_name if member != null else ""
		if not TRAIT_RULES.has(name):
			continue
		var evidence: Array[Dictionary] = []
		var has_resonance := false
		var has_tension := false
		var max_level := 0
		for trait_id in TRAIT_RULES[name]:
			var learned := KNOWLEDGE.get_knowledge(simulation.campaign_journal, name, String(trait_id))
			var level := int(learned.get("level", 0))
			if level <= 0:
				continue
			var rule: Dictionary = TRAIT_RULES[name][trait_id]
			var resonate := _overlap(rule.get("resonate", []), themes)
			var tension := _overlap(rule.get("tension", []), themes)
			if resonate.is_empty() and tension.is_empty():
				continue
			has_resonance = has_resonance or not resonate.is_empty()
			has_tension = has_tension or not tension.is_empty()
			max_level = maxi(max_level, level)
			evidence.append({
				"trait":String(trait_id),
				"level":level,
				"text":String(learned.get("text", "")),
				"resonate":resonate,
				"tension":tension
			})
		if evidence.is_empty():
			if name == primary_name:
				result.append({"name":name,"unknown":true,"max_level":0,"primary":true})
			continue
		var direction := "mixed" if has_resonance and has_tension else ("tension" if has_tension else "resonance")
		result.append({"name":name,"evidence":evidence,"direction":direction,"max_level":max_level,"primary":name == primary_name})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a.get("primary", false)) != bool(b.get("primary", false)):
			return bool(a.get("primary", false))
		return int(a.get("max_level", 0)) > int(b.get("max_level", 0))
	)
	if result.size() > 4:
		result.resize(4)
	return result


static func impression_text(impression: Dictionary) -> String:
	var name := String(impression.get("name", "Companion"))
	if bool(impression.get("unknown", false)):
		return "%s: You do not know them well enough to read this choice with confidence." % name
	var evidence: Array = impression.get("evidence", [])
	evidence.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("level", 0)) > int(b.get("level", 0)))
	var max_level := int(impression.get("max_level", 0))
	var limit := 2 if max_level >= 3 else 1
	var learned_lines := PackedStringArray()
	for index in mini(limit, evidence.size()):
		var text := String(evidence[index].get("text", ""))
		if not text.is_empty():
			learned_lines.append(text)
	var learned := " ".join(learned_lines)
	var resonate := _unique_labels(evidence, "resonate")
	var tension := _unique_labels(evidence, "tension")
	var rough := "Your read is still rough. " if max_level <= 1 else ""
	var resonate_label := resonate[0] if not resonate.is_empty() else "something that fits their values"
	var tension_label := tension[0] if not tension.is_empty() else "something that may trouble them"
	match String(impression.get("direction", "")):
		"mixed":
			return "%s: %sTwo things you have learned pull in different directions here. The choice involves %s, but also %s. %s" % [name, rough, resonate_label, tension_label, learned]
		"tension":
			return "%s: %sThis choice touches %s in a way that may sit uneasily with what you know about them. %s" % [name, rough, tension_label, learned]
		_:
			return "%s: %sThis choice touches %s in a way that seems consistent with what you know about them. %s" % [name, rough, resonate_label, learned]


static func review_text(simulation: WorldSimulation, quest_id: String, outcome: String) -> String:
	var impressions := impressions_for_choice(simulation, quest_id, outcome)
	var lines := PackedStringArray()
	for impression in impressions:
		lines.append(impression_text(impression))
	var body := "

".join(lines) if not lines.is_empty() else "You have not learned enough relevant information about your companions to read much into this choice yet."
	return body + "

These are inferences from what you have actually learned, not guarantees of how anyone will react."


static func review_menu(simulation: WorldSimulation, quest_id: String, back_choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign"}
	var decision: Dictionary = DECISIONS.get(quest_id, {})
	if decision.is_empty():
		return {"handled":true,"ok":false,"reason":"unknown_decision"}
	var labels: Dictionary = DECISION_LABELS.get(quest_id, {})
	var choices: Array[Dictionary] = []
	for outcome in decision.get("choices", {}):
		var label := String(labels.get(String(outcome), String(outcome).replace("_", " ").capitalize()))
		choices.append({
			"id":"companion_decision_review:" + quest_id + ":" + String(outcome),
			"label":label,
			"back_choice_id":back_choice_id
		})
	choices.append({"id":back_choice_id,"label":"Back to the decision."})
	return {"handled":true,"ok":true,"dialogue":{"speaker":"Your judgement","text":"Which choice do you want to think through? These notes use only personality clues you have actually learned from your companions.","choices":choices}}


static func resolve_review_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	var choice_id := String(choice.get("id", ""))
	var back_choice_id := String(choice.get("back_choice_id", ""))
	if choice_id.begins_with("companion_decision_review_menu:"):
		var menu_parts := choice_id.split(":")
		if menu_parts.size() != 3:
			return {"handled":true,"ok":false,"reason":"invalid_review_menu"}
		return review_menu(simulation, menu_parts[1], menu_parts[2])
	if not choice_id.begins_with("companion_decision_review:"):
		return {"handled":false,"ok":false,"reason":"unknown_review_choice"}
	var parts := choice_id.split(":")
	if parts.size() != 3:
		return {"handled":true,"ok":false,"reason":"invalid_review_choice"}
	var quest_id := parts[1]
	var outcome := parts[2]
	var labels: Dictionary = DECISION_LABELS.get(quest_id, {})
	var label := String(labels.get(outcome, outcome.replace("_", " ").capitalize()))
	var back_to_review_id := "companion_decision_review_menu:" + quest_id + ":" + back_choice_id
	return {
		"handled":true,
		"ok":true,
		"dialogue":{
			"speaker":"Your judgement",
			"text":label + "\n\n" + review_text(simulation, quest_id, outcome),
			"choices":[
				{"id":back_to_review_id,"label":"Consider another choice.","back_choice_id":back_choice_id},
				{"id":back_choice_id,"label":"Back to the decision."}
			]
		}
	}
