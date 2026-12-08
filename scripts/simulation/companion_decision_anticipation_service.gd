class_name CompanionDecisionAnticipationService
extends RefCounted
## Qualitative, knowledge-gated review of campaign choices.
## Only clues the player has heard in evergreen companion conversations are read.
## This service never reads approval, trust, friendship, or hidden arc scores.

const EVERGREEN := preload("res://scripts/simulation/companion_evergreen_dialogue_service.gd")

const THEME_LABELS := {
	"accountable_authority": "making authority answer publicly for what it did",
	"agency": "leaving the decision with the person most directly affected",
	"repair": "repairing harm rather than treating punishment as the only form of justice",
	"proportionality": "separating accountability from maximum punishment",
	"institutional_coverup": "protecting an institution by leaving harmed people outside the record",
	"practical_protection": "accepting an ugly practical compromise to protect other people",
	"expendable_people": "making particular people carry the cost of a larger calculation",
	"honour_duty": "taking a promise seriously even when keeping it is costly",
	"honest_renegotiation": "changing an obligation openly rather than quietly discarding it",
	"shared_burden": "spreading a real obligation across more than one pair of shoulders",
	"martyrdom": "treating unnecessary self-sacrifice as proof that a duty is serious",
	"abandon_promise": "walking away from a promise without renegotiating it",
	"preserve_knowledge": "preserving difficult knowledge rather than erasing it",
	"scrutiny": "keeping dangerous knowledge open to scrutiny and context",
	"contextual_limits": "putting explicit limits around dangerous knowledge",
	"destroy_knowledge": "destroying knowledge because of what someone might do with it",
	"knowledge_risk": "accepting real risk in order to learn whether a dangerous method works",
	"risk_reduction": "reducing the chance that dangerous knowledge can be used carelessly",
	"adaptive_stewardship": "actively managing a living system instead of pretending either intervention or inaction is neutral",
	"preserve_ecosystem": "protecting a new living system that has already begun to function",
	"ecosystem_loss": "sacrificing a living system to restore a human use",
	"externalised_cost": "letting one neighbour carry most of the cost of a principled choice",
	"shared_cost": "making the beneficiaries of a choice share its cost and maintenance",
	"human_need": "treating an immediate human livelihood as a real part of the ecological decision",
	"institutional_process": "putting wrongdoing through a formal institution rather than settling it privately",
	"correctable_institution": "using an institution while requiring it to protect witnesses and confront its own failures",
	"repair_after_failure": "judging people partly by what they do after they have failed",
	"trust_gamble": "asking frightened people to carry a high-risk plan because they remain useful",
	"people_as_tools": "using vulnerable people chiefly as instruments for a larger plan",
	"private_solution": "solving the problem outside institutions because the system may not be trustworthy",
	"protect_vulnerable": "protecting people whose choices were shaped by fear or coercion",
	"individual_dignity": "refusing to let particular people disappear into a category or number",
	"active_compassion": "letting compassion create a concrete obligation to act",
	"urgent_harm": "prioritising an immediate ongoing danger over symbolic or institutional repair",
	"names_secondary": "treating names and individual records as less important than a broader duty or rite",
	"accept_mortality": "accepting limits around bodies, death and what can be preserved",
	"detachment": "stepping back from particular attachments in favour of a more universal view"
}

const DECISION_THEMES := {
	"wren_crown_quiet_hand": {
		"public_inquiry":["accountable_authority"],
		"restore_names":["repair","proportionality","accountable_authority"],
		"wren_decides":["agency"],
		"bury_for_stability":["practical_protection","institutional_coverup","expendable_people"]
	},
	"aldric_measure_of_oath": {
		"literal_return":["honour_duty","martyrdom"],
		"bounded_service":["honour_duty","honest_renegotiation","shared_burden"],
		"formal_release":["honest_renegotiation","agency"],
		"aldric_decides":["agency","honour_duty"],
		"walk_away":["abandon_promise"]
	},
	"mirabel_unquiet_concordance": {
		"preserve_open":["preserve_knowledge","scrutiny","knowledge_risk"],
		"preserve_sealed":["preserve_knowledge","contextual_limits","scrutiny"],
		"destroy_appendix":["destroy_knowledge","risk_reduction"],
		"experiment":["knowledge_risk","scrutiny"]
	},
	"fenn_living_boundary": {
		"preserve_marsh":["preserve_ecosystem","externalised_cost"],
		"drain_marsh":["human_need","ecosystem_loss"],
		"managed_spillway":["adaptive_stewardship","shared_cost","human_need","preserve_ecosystem"],
		"compensate_preserve":["preserve_ecosystem","shared_cost"]
	},
	"reyna_empty_blind": {
		"turn_in":["institutional_process","accountable_authority"],
		"witness_deal":["correctable_institution","repair_after_failure","protect_vulnerable"],
		"double_agent":["trust_gamble","people_as_tools","practical_protection"],
		"let_disappear":["private_solution","protect_vulnerable"]
	},
	"alden_uncounted": {
		"restore_names":["individual_dignity","active_compassion","accountable_authority"],
		"quiet_memorial":["individual_dignity","repair"],
		"hunt_missing":["active_compassion","urgent_harm","names_secondary"],
		"rites_over_names":["accept_mortality","names_secondary","detachment"]
	}
}

const DECISION_COMPANIONS := {
	"wren_crown_quiet_hand":"wren_talbot",
	"aldric_measure_of_oath":"ser_aldric_thorne",
	"mirabel_unquiet_concordance":"mirabel_quill",
	"fenn_living_boundary":"fenn_oakheart",
	"reyna_empty_blind":"reyna_fletcher",
	"alden_uncounted":"brother_alden"
}

const DECISION_LABELS := {
	"public_inquiry":"public inquiry",
	"restore_names":"restore the names",
	"wren_decides":"let Wren decide",
	"bury_for_stability":"bury the matter for stability",
	"literal_return":"keep the vow literally",
	"bounded_service":"share the service through a rotation",
	"formal_release":"seek formal release",
	"aldric_decides":"let Aldric decide",
	"walk_away":"walk away from the vow",
	"preserve_open":"preserve the knowledge openly",
	"preserve_sealed":"preserve it with restrictions",
	"destroy_appendix":"destroy the dangerous appendix",
	"experiment":"test a constrained method",
	"preserve_marsh":"preserve the marsh",
	"drain_marsh":"drain the marsh",
	"managed_spillway":"build a managed spillway",
	"compensate_preserve":"compensate and preserve",
	"turn_in":"turn Tamsin in",
	"witness_deal":"make a witness deal",
	"double_agent":"use a double-agent plan",
	"let_disappear":"let Tamsin disappear",
	"quiet_memorial":"hold a quiet memorial",
	"hunt_missing":"search for the missing dead",
	"rites_over_names":"prioritise the rites"
}

const TRAIT_RULES := {
	"wren_talbot": {
		"authority": {"resonate":["accountable_authority","agency"],"tension":["institutional_coverup"]},
		"pragmatism": {"resonate":["practical_protection"],"tension":["expendable_people","people_as_tools"]}
	},
	"ser_aldric_thorne": {
		"burden": {"resonate":["shared_burden"],"tension":["martyrdom"]}
	},
	"mirabel_quill": {
		"roots": {"resonate":["agency"],"tension":[]},
		"responsibility": {"resonate":["scrutiny","contextual_limits","risk_reduction"],"tension":["knowledge_risk","people_as_tools"]}
	},
	"fenn_oakheart": {
		"stewardship": {"resonate":["adaptive_stewardship","preserve_ecosystem","human_need"],"tension":["ecosystem_loss"]},
		"independence": {"resonate":["agency","honest_renegotiation"],"tension":[]},
		"reciprocity": {"resonate":["shared_cost"],"tension":["externalised_cost"]}
	},
	"reyna_fletcher": {
		"justice": {"resonate":["accountable_authority","institutional_process","correctable_institution"],"tension":["institutional_coverup"]},
		"interdependence": {"resonate":["shared_burden","shared_cost"],"tension":["trust_gamble"]}
	},
	"brother_alden": {
		"engagement": {"resonate":["active_compassion","protect_vulnerable"],"tension":["detachment"]},
		"dignity": {"resonate":["individual_dignity","repair"],"tension":["expendable_people","names_secondary"]},
		"impermanence": {"resonate":["accept_mortality"],"tension":[]}
	}
}

const CLUE_TEXT := {
	"wren_talbot": {
		"authority": [
			"Wren is wary of people who expect obedience just because of rank.",
			"Wren dislikes inherited or unearned authority, but respects leadership that proves useful and protects people.",
			"Wren responds best to authority that is accountable and chosen; coercive loyalty is likely to push her away."
		],
		"pragmatism": [
			"Wren is not especially impressed by rules merely because they are rules.",
			"Wren can tolerate bending procedure when there is a concrete reason and the cost is owned honestly.",
			"Wren’s pragmatism has limits: she distinguishes breaking a rule to protect people from using people as tools."
		]
	},
	"ser_aldric_thorne": {
		"burden": [
			"Aldric’s first instinct is often to carry a difficult responsibility himself.",
			"Aldric respects sacrifice, but is learning that sharing a burden need not cheapen it.",
			"Aldric increasingly distinguishes genuine duty from martyrdom performed because accepting help feels uncomfortable."
		]
	},
	"mirabel_quill": {
		"roots": ["Mirabel values commitments that remain genuine choices.","Mirabel distrusts grand permanent promises made under pressure.","Mirabel has learned that freedom includes the freedom to stay, not merely the freedom to leave."],
		"responsibility": [
			"Mirabel knows curiosity does not excuse exposing other people to risks they did not choose.",
			"Mirabel distinguishes responsible limits from control: she prefers warnings, context and constrained access to secrecy for its own sake.",
			"Mirabel is especially wary of successful dangerous knowledge, because success can make harm easier to rationalise; she wants knowledge judged separately from permission to use it."
		]
	},
	"fenn_oakheart": {
		"stewardship": ["Fenn sees people as part of nature rather than something outside it.","Fenn thinks both intervention and doing nothing can create responsibilities.","Fenn increasingly judges stewardship by whether farms, woods and rivers can continue functioning without one being sacrificed for another."],
		"independence": ["Fenn treats tradition as stored experience rather than automatic truth.","Fenn respects teachers who leave their students able to disagree intelligently.","Fenn responds well when people can explain what a tradition protects instead of merely saying it has always existed."],
		"reciprocity": ["Fenn notices who actually bears the cost of a principled decision.","Fenn thinks need creates a reason to ask or renegotiate, not automatic permission to take from somebody else.","Fenn trusts compromises and accords when responsibilities are shared openly and maintained after the dramatic decision is over."]
	},
	"reyna_fletcher": {
		"justice": ["Reyna does not trust institutions merely because they have a crest.","Reyna values systems that admit mistakes, protect people who bring bad news and discipline their own.","Reyna can tolerate institutional imperfection; what she needs is evidence that the institution is correctable."],
		"interdependence": ["Reyna’s default is self-reliance; she is more comfortable when she knows exactly which mistakes are hers.","Reyna is learning that being capable alone is different from proving she needs nobody.","Reyna can rely deeply on other competent people when responsibility is clear and reliability has been demonstrated."]
	},
	"brother_alden": {
		"engagement": ["Alden values detachment only when it frees people from pride and anger.","Alden does not think impartial compassion requires pretending every action is equally harmless.","Alden increasingly sees personal attachment as one way abstract moral principles become real."],
		"dignity": ["For Alden, a number can describe a tragedy without fully describing the people in it.","Alden believes universal compassion should preserve rather than erase individual lives and names.","Alden is suspicious of tidy solutions whose arithmetic only works if nobody looks closely at who pays the cost."],
		"impermanence": ["Alden sees mortality and loss as conditions to be faced, not automatically problems to be engineered away.","Alden distinguishes accepting impermanence from refusing care, memory or action; he resists both denial and easy slogans.","Alden judges attempts to escape death by what they do to persons and compassion, not by a blanket rule that undeath either erases or preserves moral worth."]
	}
}

static func review_text(simulation: WorldSimulation, quest_id: String, outcome: String, themes: Array) -> String:
	var impressions: Array[String] = []
	var evergreen_state := EVERGREEN.to_dict(simulation)
	var party_ids: Array = simulation.get_party_member_ids()
	var ordered_ids: Array = []
	var primary_id := String(DECISION_COMPANIONS.get(quest_id, ""))
	for member_id_value in party_ids:
		if _canonical_id(String(member_id_value)) == primary_id and not primary_id.is_empty():
			ordered_ids.append(member_id_value)
	for member_id_value in party_ids:
		if not ordered_ids.has(member_id_value):
			ordered_ids.append(member_id_value)
	for member_id_value in ordered_ids:
		var companion_id := _canonical_id(String(member_id_value))
		if not TRAIT_RULES.has(companion_id):
			continue
		var known := _known_traits(simulation, evergreen_state, companion_id)
		var evidence: Array[Dictionary] = []
		var has_resonance := false
		var has_tension := false
		var max_level := 0
		for trait_value in TRAIT_RULES[companion_id]:
			var trait_id := String(trait_value)
			var clue: Dictionary = known.get(trait_id, {})
			if int(clue.get("level", 0)) <= 0:
				continue
			var rule: Dictionary = TRAIT_RULES[companion_id][trait_value]
			var resonate := _overlap(rule.get("resonate", []), themes)
			var tension := _overlap(rule.get("tension", []), themes)
			if resonate.is_empty() and tension.is_empty():
				continue
			has_resonance = has_resonance or not resonate.is_empty()
			has_tension = has_tension or not tension.is_empty()
			max_level = maxi(max_level, int(clue.level))
			evidence.append({"clue":clue,"resonate":resonate,"tension":tension})
		if evidence.is_empty():
			continue
		var name := _display_name(companion_id)
		var resonate_labels := _theme_names(evidence, "resonate")
		var tension_labels := _theme_names(evidence, "tension")
		var clue_text := String(evidence[0].clue.get("text", ""))
		var rough := "Your read is still rough. " if max_level <= 1 else ""
		if has_resonance and has_tension:
			impressions.append("%s: %sTwo things you have learned pull in different directions here. The choice involves %s, but also %s. %s" % [name, rough, resonate_labels[0], tension_labels[0], clue_text])
		elif has_tension:
			impressions.append("%s: %sThis choice touches %s in a way that may sit uneasily with what you know about them. %s" % [name, rough, tension_labels[0], clue_text])
		else:
			impressions.append("%s: %sThis choice touches %s in a way that seems consistent with what you know about them. %s" % [name, rough, resonate_labels[0], clue_text])
		if impressions.size() >= 4:
			break
	if impressions.is_empty():
		return "You have not learned enough relevant information about your companions to read much into this choice yet."
	return "\n\n".join(impressions)


static func _known_traits(simulation: WorldSimulation, evergreen_state: Dictionary, companion_id: String) -> Dictionary:
	var topics: Dictionary = evergreen_state.get(companion_id, {})
	var result: Dictionary = {}
	match companion_id:
		"wren_talbot":
			var crown_uses := _uses(topics, "crown_aftermath")
			if crown_uses > 0:
				var resolution := _resolution(simulation, "wren_crown_quiet_hand")
				var depth := 3 if resolution == "wren_decides" or resolution == "wren_chose" else (2 if resolution == "bury_for_stability" or resolution == "buried_for_stability" else 1)
				_add_clue(result, companion_id, "authority", depth)
				if resolution in ["bury_for_stability","buried_for_stability"]:
					_add_clue(result, companion_id, "pragmatism", 3)
			if _uses(topics, "injury_check") >= 3:
				_add_clue(result, companion_id, "pragmatism", 3)
		"ser_aldric_thorne":
			var burden_depth := mini(3, _uses(topics, "shared_burden"))
			var measure_uses := _uses(topics, "measure_aftermath")
			var measure_resolution := _resolution(simulation, "aldric_measure_of_oath")
			if measure_uses >= 1 and measure_resolution == "bounded_service":
				burden_depth = maxi(burden_depth, 2)
			if measure_uses >= 2:
				burden_depth = maxi(burden_depth, 3 if measure_resolution == "bounded_service" else 1)
			_add_clue(result, companion_id, "burden", burden_depth)
		"mirabel_quill":
			var concordance_uses := _uses(topics, "concordance_aftermath")
			if concordance_uses > 0:
				var concordance_resolution := _resolution(simulation, "mirabel_unquiet_concordance")
				var depth := 1
				match concordance_resolution:
					"preserve_sealed", "destroy_appendix": depth = 2
					"experiment": depth = 3
				if concordance_uses >= 2: depth = mini(3, depth + 1)
				_add_clue(result, companion_id, "responsibility", depth)
			var thessaly_uses := _uses(topics, "thessaly")
			var thessaly_evidence := int(thessaly_uses >= 2) + int(thessaly_uses >= 3)
			var responsibility := mini(3, _level(result, "responsibility") + thessaly_evidence + mini(3, _uses(topics, "lich_response")))
			_add_clue(result, companion_id, "responsibility", responsibility)
			var roots := int(_uses(topics, "road_smalltalk") >= 5) + int(_uses(topics, "old_stories") >= 4)
			_add_clue(result, companion_id, "roots", roots)
		"fenn_oakheart":
			var boundary_uses := _uses(topics, "boundary_aftermath")
			_add_clue(result, companion_id, "stewardship", mini(2, boundary_uses))
			var reciprocity := mini(3, _uses(topics, "aelwen_accord"))
			if boundary_uses > 0:
				match _resolution(simulation, "fenn_living_boundary"):
					"managed_spillway": reciprocity += 2
					"compensate_preserve": reciprocity += 3
					_: reciprocity += 1
			_add_clue(result, companion_id, "reciprocity", mini(3, reciprocity))
			_add_clue(result, companion_id, "independence", mini(3, _uses(topics, "nessa")))
		"reyna_fletcher":
			var aftermath_uses := _uses(topics, "empty_blind_aftermath")
			_add_clue(result, companion_id, "justice", mini(3, _uses(topics, "institutions") + int(aftermath_uses >= 1)))
			_add_clue(result, companion_id, "interdependence", mini(3, _uses(topics, "northwatch") + int(aftermath_uses >= 2)))
		"brother_alden":
			var uncounted_uses := _uses(topics, "uncounted_aftermath")
			var dignity := 0
			if uncounted_uses > 0:
				dignity = 2 if _resolution(simulation, "alden_uncounted") == "restore_names" else 1
			if uncounted_uses >= 2: dignity += 1
			_add_clue(result, companion_id, "dignity", mini(3, dignity))
			_add_clue(result, companion_id, "engagement", mini(3, _uses(topics, "aldric") + int(uncounted_uses >= 2)))
			_add_clue(result, companion_id, "impermanence", mini(3, _uses(topics, "death_and_necromancy") + _uses(topics, "lich_response")))
	return result


static func _add_clue(result: Dictionary, companion_id: String, trait_id: String, level: int) -> void:
	var safe_level := clampi(level, 0, 3)
	if safe_level <= 0:
		return
	var texts: Array = CLUE_TEXT.get(companion_id, {}).get(trait_id, [])
	if texts.is_empty():
		return
	var bounded := mini(safe_level, texts.size())
	result[trait_id] = {"level":bounded,"text":String(texts[bounded - 1])}


static func _level(known: Dictionary, trait_id: String) -> int:
	return int(known.get(trait_id, {}).get("level", 0))


static func _uses(topics: Dictionary, topic_id: String) -> int:
	var topic: Dictionary = topics.get(topic_id, {})
	return maxi(0, int(topic.get("uses", 0)))


static func _resolution(simulation: WorldSimulation, quest_id: String) -> String:
	if simulation == null or simulation.campaign_journal == null:
		return ""
	var state := simulation.campaign_journal.quest_state(quest_id)
	return String(state.get("resolution", state.get("effective_resolution", "")))


static func _overlap(values: Array, themes: Array) -> Array[String]:
	var result: Array[String] = []
	for value in values:
		if themes.has(value):
			result.append(String(value))
	return result


static func _theme_names(evidence: Array[Dictionary], key: String) -> Array[String]:
	var result: Array[String] = []
	for item in evidence:
		for theme in item.get(key, []):
			var label := String(THEME_LABELS.get(String(theme), String(theme).replace("_", " ")))
			if not result.has(label):
				result.append(label)
	return result


static func _canonical_id(value: String) -> String:
	var id := value.trim_prefix("companion_")
	if id == "aldric" or id == "ser_aldric":
		return "ser_aldric_thorne"
	return id


static func _display_name(companion_id: String) -> String:
	match companion_id:
		"wren_talbot": return "Wren Talbot"
		"ser_aldric_thorne": return "Ser Aldric Thorne"
		"mirabel_quill": return "Mirabel Quill"
		"fenn_oakheart": return "Fenn Oakheart"
		"reyna_fletcher": return "Reyna Fletcher"
		"brother_alden": return "Brother Alden"
	return "Companion"



static func decision_review_menu(simulation: WorldSimulation, quest_id: String, outcomes: Array, review_prefix: String, back_choice_id: String, back_label: String = "Back to the decision.") -> Dictionary:
	var choices: Array[Dictionary] = []
	for outcome_value in outcomes:
		var outcome := String(outcome_value)
		if not DECISION_THEMES.get(quest_id, {}).has(outcome):
			continue
		var label := String(DECISION_LABELS.get(outcome, outcome.replace("_", " ")))
		choices.append({"id":review_prefix + outcome,"outcome_id":outcome,"label":"Consider: " + label})
	choices.append({"id":back_choice_id,"label":back_label})
	return {
		"speaker":"Your judgement",
		"text":"Before choosing, consider what you have learned about the people travelling with you. These are informed impressions, not promises about how anyone will react.",
		"choices":choices
	}


static func decision_review(simulation: WorldSimulation, quest_id: String, outcome: String, back_choice_id: String, back_label: String = "Back to the decision.") -> Dictionary:
	var themes: Array = DECISION_THEMES.get(quest_id, {}).get(outcome, [])
	if themes.is_empty():
		return {"speaker":"Your judgement","text":"There is no recognised decision to review.","choices":[{"id":back_choice_id,"label":back_label}]}
	var label := String(DECISION_LABELS.get(outcome, outcome.replace("_", " ")))
	var body := "Considering: " + label + "\n\n"
	body += review_text(simulation, quest_id, outcome, themes)
	body += "\n\nThese are inferences from what you have actually learned, not guarantees of how anyone will react."
	return {"speaker":"Your judgement","text":body,"choices":[{"id":back_choice_id,"label":back_label}]}
