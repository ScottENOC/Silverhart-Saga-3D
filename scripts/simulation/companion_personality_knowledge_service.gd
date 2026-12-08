class_name CompanionPersonalityKnowledgeService
extends RefCounted
## Records only personality clues the player has actually heard.
## This is player knowledge, not a hidden personality score or relationship modifier.

const META_KEY := "companion_personality_knowledge"
const DISPLAY_NAMES := {
	"wren_talbot": "Wren Talbot",
	"ser_aldric_thorne": "Ser Aldric Thorne",
	"mirabel_quill": "Mirabel Quill",
	"fenn_oakheart": "Fenn Oakheart",
	"reyna_fletcher": "Reyna Fletcher",
	"brother_alden": "Brother Alden"
}
const CLUES := {
	"wren_talbot": {
		"authority": [
			"Wren is wary of people who expect obedience just because of rank.",
			"Wren dislikes inherited or unearned authority, but respects leadership that proves useful and protects people.",
			"Wren responds best to authority that is accountable and chosen; coercive loyalty is likely to push her away."
		],
		"mercy": [
			"Wren is softer on frightened or trapped people than on the people doing the trapping.",
			"For Wren, mercy still requires owning harm and trying to repair it.",
			"Wren can accept hard choices, but gratuitous cruelty and treating vulnerable people as expendable cut deeply against her values."
		],
		"attachment": [
			"Wren notices whether people stay by choice.",
			"Loss and abandonment are tangled together for Wren; reliability matters to her more than she readily admits.",
			"Wren increasingly values freely chosen commitment over loyalty produced by fear, obligation or dependence."
		],
		"pragmatism": [
			"Wren is not especially impressed by rules merely because they are rules.",
			"Wren can tolerate bending procedure when there is a concrete reason and the cost is owned honestly.",
			"Wren’s pragmatism has limits: she distinguishes breaking a rule to protect people from using people as tools."
		]
	},
	"ser_aldric_thorne": {
		"duty": [
			"Aldric takes promises unusually seriously.",
			"Aldric cares about the obligation underneath an oath, not only its literal wording.",
			"Aldric respects honest renegotiation of duty far more than quietly deciding a promise has become inconvenient."
		],
		"burden": [
			"Aldric’s first instinct is often to carry a difficult responsibility himself.",
			"Aldric respects sacrifice, but is learning that sharing a burden need not cheapen it.",
			"Aldric increasingly distinguishes genuine duty from martyrdom performed because accepting help feels uncomfortable."
		],
		"justice": [
			"Aldric distinguishes force needed to stop a threat from punishment delivered afterwards.",
			"Aldric values restraint, surrender and institutions that make justice less dependent on whoever holds the sword.",
			"Aldric respects institutions only while they constrain the powerful as well as everyone else."
		]
	},
	"mirabel_quill": {
		"curiosity": [
			"Mirabel finds dangerous questions difficult to leave alone.",
			"Mirabel strongly values preserving knowledge, including knowledge that should not be used casually.",
			"Mirabel is most comfortable with dangerous knowledge when it is understood, documented and constrained rather than destroyed or exploited."
		],
		"roots": [
			"Mirabel values commitments that remain genuine choices.",
			"Mirabel distrusts grand permanent promises made under pressure.",
			"Mirabel has learned that freedom includes the freedom to stay, not merely the freedom to leave."
		],
		"responsibility": [
			"Mirabel knows curiosity does not excuse exposing other people to risks they did not choose.",
			"Mirabel distinguishes responsible limits from control: she prefers warnings, context and constrained access to secrecy for its own sake.",
			"Mirabel is especially wary of successful dangerous knowledge, because success can make harm easier to rationalise; she wants knowledge judged separately from permission to use it."
		]
	},
	"fenn_oakheart": {
		"stewardship": [
			"Fenn sees people as part of nature rather than something outside it.",
			"Fenn thinks both intervention and doing nothing can create responsibilities.",
			"Fenn increasingly judges stewardship by whether farms, woods and rivers can continue functioning without one being sacrificed for another."
		],
		"independence": [
			"Fenn treats tradition as stored experience rather than automatic truth.",
			"Fenn respects teachers who leave their students able to disagree intelligently.",
			"Fenn responds well when people can explain what a tradition protects instead of merely saying it has always existed."
		],
		"reciprocity": [
			"Fenn notices who actually bears the cost of a principled decision.",
			"Fenn thinks need creates a reason to ask or renegotiate, not automatic permission to take from somebody else.",
			"Fenn trusts compromises and accords when responsibilities are shared openly and maintained after the dramatic decision is over."
		]
	},
	"reyna_fletcher": {
		"trust": [
			"Reyna values reliability when it is inconvenient.",
			"Reyna judges people heavily by what they do after they fail.",
			"Reyna can learn to rely on others, but prefers small demonstrated reliability before a large gamble."
		],
		"justice": [
			"Reyna does not trust institutions merely because they have a crest.",
			"Reyna values systems that admit mistakes, protect people who bring bad news and discipline their own.",
			"Reyna can tolerate institutional imperfection; what she needs is evidence that the institution is correctable."
		],
		"interdependence": [
			"Reyna’s default is self-reliance; she is more comfortable when she knows exactly which mistakes are hers.",
			"Reyna is learning that being capable alone is different from proving she needs nobody.",
			"Reyna can rely deeply on other competent people when responsibility is clear and reliability has been demonstrated."
		]
	},
	"brother_alden": {
		"engagement": [
			"Alden values detachment only when it frees people from pride and anger.",
			"Alden does not think impartial compassion requires pretending every action is equally harmless.",
			"Alden increasingly sees personal attachment as one way abstract moral principles become real."
		],
		"dignity": [
			"For Alden, a number can describe a tragedy without fully describing the people in it.",
			"Alden believes universal compassion should preserve rather than erase individual lives and names.",
			"Alden is suspicious of tidy solutions whose arithmetic only works if nobody looks closely at who pays the cost."
		],
		"impermanence": [
			"Alden sees mortality and loss as conditions to be faced, not automatically problems to be engineered away.",
			"Alden distinguishes accepting impermanence from refusing care, memory or action; he resists both denial and easy slogans.",
			"Alden judges attempts to escape death by what they do to persons and compassion, not by a blanket rule that undeath either erases or preserves moral worth."
		]
	}
}
const TOPIC_TRAITS := {
	"wren_talbot": {"values_mercy_truth":"mercy", "values_loyalty_independence":"attachment"},
	"ser_aldric_thorne": {"values_duty_mercy":"duty", "values_justice":"justice"},
	"mirabel_quill": {"values_knowledge":["curiosity","responsibility"], "values_freedom":"roots"},
	"fenn_oakheart": {"values_stewardship":"stewardship", "values_authority":"independence"},
	"reyna_fletcher": {"values_trust":"trust", "values_institutions":"justice"},
	"brother_alden": {"values_compassion":"engagement", "values_names":"dignity"}
}

static func state_for(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {}
	if not simulation.has_meta(META_KEY):
		simulation.set_meta(META_KEY, {"companions": {}})
	var value: Variant = simulation.get_meta(META_KEY)
	if not value is Dictionary:
		value = {"companions": {}}
		simulation.set_meta(META_KEY, value)
	if not (value.get("companions", {}) is Dictionary):
		value["companions"] = {}
	return value

static func learn(simulation: WorldSimulation, companion_id: String, trait_id: String, amount: int = 1, source: String = "") -> Dictionary:
	var id := _canonical_id(companion_id)
	var levels: Array = CLUES.get(id, {}).get(trait_id, [])
	if simulation == null or levels.is_empty():
		return {"ok": false, "reason": "unknown_companion_or_trait"}
	var state := state_for(simulation)
	var companions: Dictionary = state.get("companions", {})
	var companion: Dictionary = companions.get(id, {})
	var traits: Dictionary = companion.get("traits", {})
	var previous: Dictionary = traits.get(trait_id, {})
	var old_level := int(previous.get("level", 0))
	var new_level := mini(levels.size(), old_level + maxi(1, amount))
	if new_level <= old_level:
		return {"ok": true, "advanced": false, "level": old_level, "text": String(levels[old_level - 1]) if old_level > 0 else ""}
	traits[trait_id] = {
		"level": new_level,
		"source": source if not source.is_empty() else String(previous.get("source", "")),
		"learned_at": simulation.clock.world_seconds
	}
	companion["traits"] = traits
	companions[id] = companion
	state["companions"] = companions
	simulation.set_meta(META_KEY, state)
	return {"ok": true, "advanced": true, "level": new_level, "text": String(levels[new_level - 1])}

static func learn_to(simulation: WorldSimulation, companion_id: String, trait_id: String, target_level: int, source: String = "") -> Dictionary:
	var current := int(known_trait(simulation, companion_id, trait_id).get("level", 0))
	if target_level <= current:
		return {"ok": true, "advanced": false, "level": current}
	return learn(simulation, companion_id, trait_id, target_level - current, source)

static func known_trait(simulation: WorldSimulation, companion_id: String, trait_id: String) -> Dictionary:
	var id := _canonical_id(companion_id)
	var levels: Array = CLUES.get(id, {}).get(trait_id, [])
	var state := state_for(simulation)
	var companions: Dictionary = state.get("companions", {})
	var companion: Dictionary = companions.get(id, {})
	var traits: Dictionary = companion.get("traits", {})
	var entry: Dictionary = traits.get(trait_id, {})
	var level := clampi(int(entry.get("level", 0)), 0, levels.size())
	return {"trait": trait_id, "level": level, "text": String(levels[level - 1]) if level > 0 else ""}

static func known_traits(simulation: WorldSimulation, companion_id: String) -> Array[Dictionary]:
	var id := _canonical_id(companion_id)
	var result: Array[Dictionary] = []
	for trait_id in CLUES.get(id, {}):
		var clue := known_trait(simulation, id, String(trait_id))
		if int(clue.get("level", 0)) > 0:
			result.append(clue)
	return result

static func personality_note(simulation: WorldSimulation, companion_id: String) -> String:
	var id := _canonical_id(companion_id)
	sync_from_evergreen_history(simulation, id)
	var learned := known_traits(simulation, id)
	if learned.is_empty():
		return ""
	var lines := ["From talking with and travelling beside %s, you've learned:" % String(DISPLAY_NAMES.get(id, "your companion"))]
	for clue in learned:
		lines.append("• " + String(clue.get("text", "")))
	return "\n".join(lines)

static func review_choice(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	var note := personality_note(simulation, companion_id)
	if note.is_empty():
		return {}
	var id := _canonical_id(companion_id)
	return {"id":"companion_personality_knowledge:" + id, "companion_id":id, "label":"Review what you've learned about " + String(DISPLAY_NAMES.get(id, "this companion"))}

static func record_personality_topic(simulation: WorldSimulation, companion_id: String, topic_id: String) -> void:
	var id := _canonical_id(companion_id)
	var mapped: Variant = TOPIC_TRAITS.get(id, {}).get(topic_id)
	if mapped == null:
		return
	var traits: Array = mapped if mapped is Array else [mapped]
	for trait_value in traits:
		learn(simulation, id, String(trait_value), 1, topic_id)

static func record_evergreen_topic(simulation: WorldSimulation, companion_id: String, topic_id: String, variant_index: int, use_count: int) -> void:
	var id := _canonical_id(companion_id)
	var resolution := _quest_resolution(simulation, _quest_for_topic(id, topic_id))
	var clues: Array[Dictionary] = []
	match id:
		"wren_talbot":
			if topic_id == "crown_aftermath" and use_count == 1:
				var depth := 3 if resolution == "wren_chose" else (2 if resolution == "buried_for_stability" else 1)
				clues.append({"trait":"authority","amount":depth})
				if resolution == "buried_for_stability":
					clues.append({"trait":"pragmatism","amount":3})
			elif topic_id == "injury_check" and variant_index == 2:
				clues.append({"trait":"pragmatism","amount":3})
		"ser_aldric_thorne":
			if topic_id == "shared_burden":
				clues.append({"trait":"burden","amount":1})
			elif topic_id == "measure_aftermath":
				if use_count == 1 and resolution == "bounded_service":
					clues.append({"trait":"burden","amount":2})
				elif use_count == 2:
					clues.append({"trait":"burden","amount":1})
		"mirabel_quill":
			if topic_id == "concordance_aftermath":
				if use_count == 1:
					var depth := int({"preserve_open":1,"preserve_sealed":2,"destroy_appendix":2,"experiment":3}.get(resolution, 1))
					clues.append({"trait":"responsibility","amount":depth})
				elif use_count == 2:
					clues.append({"trait":"responsibility","amount":1})
			elif topic_id == "thessaly" and variant_index in [1, 2]:
				clues.append({"trait":"responsibility","amount":1})
			elif topic_id == "lich_response" and variant_index >= 0 and variant_index <= 2:
				clues.append({"trait":"responsibility","amount":1})
			elif (topic_id == "road_smalltalk" and variant_index == 4) or (topic_id == "old_stories" and variant_index == 3):
				clues.append({"trait":"roots","amount":1})
		"fenn_oakheart":
			if topic_id == "boundary_aftermath":
				if use_count == 1:
					var depth := int({"preserve_marsh":1,"drain_marsh":1,"managed_spillway":2,"compensate_preserve":3}.get(resolution, 1))
					clues.append({"trait":"stewardship","amount":1})
					clues.append({"trait":"reciprocity","amount":depth})
				elif use_count == 2:
					clues.append({"trait":"stewardship","amount":1})
			elif topic_id == "nessa" and variant_index >= 0 and variant_index <= 2:
				clues.append({"trait":"independence","amount":1})
			elif topic_id == "aelwen_accord" and variant_index >= 0 and variant_index <= 2:
				clues.append({"trait":"reciprocity","amount":1})
		"reyna_fletcher":
			if topic_id == "empty_blind_aftermath":
				if use_count == 1:
					clues.append({"trait":"justice","amount":1})
				elif use_count == 2:
					clues.append({"trait":"interdependence","amount":1})
			elif topic_id == "northwatch" and variant_index >= 0 and variant_index <= 2:
				clues.append({"trait":"interdependence","amount":1})
			elif topic_id == "institutions" and variant_index >= 0 and variant_index <= 2:
				clues.append({"trait":"justice","amount":1})
		"brother_alden":
			if topic_id == "uncounted_aftermath":
				if use_count == 1:
					clues.append({"trait":"dignity","amount":2 if resolution == "restore_names" else 1})
				elif use_count == 2:
					clues.append({"trait":"dignity","amount":1})
					clues.append({"trait":"engagement","amount":1})
			elif topic_id == "aldric" and variant_index >= 0 and variant_index <= 2:
				clues.append({"trait":"engagement","amount":1})
			elif topic_id in ["death_and_necromancy", "lich_response"] and variant_index >= 0 and variant_index <= 2:
				clues.append({"trait":"impermanence","amount":1})
	for clue in clues:
		learn(simulation, id, String(clue.get("trait", "")), int(clue.get("amount", 1)), topic_id)

static func sync_from_evergreen_history(simulation: WorldSimulation, companion_id: String) -> void:
	var id := _canonical_id(companion_id)
	var counts: Dictionary = {}
	for topic_id in ["crown_aftermath", "injury_check", "shared_burden", "measure_aftermath", "concordance_aftermath", "thessaly", "lich_response", "road_smalltalk", "old_stories", "boundary_aftermath", "aelwen_accord", "nessa", "empty_blind_aftermath", "northwatch", "institutions", "uncounted_aftermath", "aldric", "death_and_necromancy"]:
		counts[topic_id] = _evergreen_use_count(simulation, id, topic_id)
	var personality_state: Variant = simulation.get_meta("companion_personality_dialogue_state", {}) if simulation != null else {}
	var personality_topics: Dictionary = personality_state.get("topics", {}) if personality_state is Dictionary else {}
	for topic_id_value in TOPIC_TRAITS.get(id, {}):
		var topic_id := String(topic_id_value)
		var topic_state: Dictionary = personality_topics.get(id + ":" + topic_id, {})
		var target_level := mini(3, int(topic_state.get("uses", 0)))
		var mapped: Variant = TOPIC_TRAITS[id][topic_id]
		var mapped_traits: Array = mapped if mapped is Array else [mapped]
		for trait_value in mapped_traits:
			learn_to(simulation, id, String(trait_value), target_level, topic_id)
	var resolution := ""
	if id == "wren_talbot" and int(counts.get("crown_aftermath", 0)) >= 1:
		resolution = _quest_resolution(simulation, "wren_crown_quiet_hand")
		learn_to(simulation, id, "authority", 3 if resolution == "wren_chose" else (2 if resolution == "buried_for_stability" else 1), "crown_aftermath")
		if resolution == "buried_for_stability":
			learn_to(simulation, id, "pragmatism", 3, "crown_aftermath")
	if id == "wren_talbot" and int(counts.get("injury_check", 0)) >= 3:
		learn_to(simulation, id, "pragmatism", 3, "injury_check")
	if id == "ser_aldric_thorne":
		var burden_depth := mini(3, int(counts.get("shared_burden", 0)))
		var measure_uses := int(counts.get("measure_aftermath", 0))
		var measure_resolution := _quest_resolution(simulation, "aldric_measure_of_oath")
		if measure_uses >= 1 and measure_resolution == "bounded_service":
			burden_depth = maxi(burden_depth, 2)
		if measure_uses >= 2:
			burden_depth = maxi(burden_depth, 3 if measure_resolution == "bounded_service" else 1)
		if burden_depth > 0:
			learn_to(simulation, id, "burden", burden_depth, "evergreen_burden")
	if id == "mirabel_quill":
		var concordance_uses := int(counts.get("concordance_aftermath", 0))
		var responsibility := 0
		if concordance_uses >= 1:
			responsibility = int({"preserve_open":1,"preserve_sealed":2,"destroy_appendix":2,"experiment":3}.get(_quest_resolution(simulation, "mirabel_unquiet_concordance"), 1))
			if concordance_uses >= 2:
				responsibility += 1
		var thessaly_uses := int(counts.get("thessaly", 0))
		if thessaly_uses >= 2: responsibility += 1
		if thessaly_uses >= 3: responsibility += 1
		responsibility += mini(3, int(counts.get("lich_response", 0)))
		if responsibility > 0: learn_to(simulation, id, "responsibility", mini(3, responsibility), "evergreen_responsibility")
		var roots := (1 if int(counts.get("road_smalltalk", 0)) >= 5 else 0) + (1 if int(counts.get("old_stories", 0)) >= 4 else 0)
		if roots > 0: learn_to(simulation, id, "roots", mini(3, roots), "evergreen_roots")
	if id == "fenn_oakheart":
		var boundary_uses := int(counts.get("boundary_aftermath", 0))
		if boundary_uses > 0: learn_to(simulation, id, "stewardship", mini(2, boundary_uses), "boundary_aftermath")
		var reciprocity := mini(3, int(counts.get("aelwen_accord", 0)))
		if boundary_uses > 0:
			reciprocity += int({"preserve_marsh":1,"drain_marsh":1,"managed_spillway":2,"compensate_preserve":3}.get(_quest_resolution(simulation, "fenn_living_boundary"), 1))
		if reciprocity > 0: learn_to(simulation, id, "reciprocity", mini(3, reciprocity), "evergreen_reciprocity")
		var independence := mini(3, int(counts.get("nessa", 0)))
		if independence > 0: learn_to(simulation, id, "independence", independence, "nessa")
	if id == "reyna_fletcher":
		var justice := mini(3, int(counts.get("institutions", 0)) + (1 if int(counts.get("empty_blind_aftermath", 0)) >= 1 else 0))
		if justice > 0: learn_to(simulation, id, "justice", justice, "evergreen_justice")
		var interdependence := mini(3, int(counts.get("northwatch", 0)) + (1 if int(counts.get("empty_blind_aftermath", 0)) >= 2 else 0))
		if interdependence > 0: learn_to(simulation, id, "interdependence", interdependence, "evergreen_interdependence")
	if id == "brother_alden":
		var uncounted_uses := int(counts.get("uncounted_aftermath", 0))
		var dignity := 0
		if uncounted_uses >= 1: dignity = 2 if _quest_resolution(simulation, "alden_uncounted") == "restore_names" else 1
		if uncounted_uses >= 2: dignity += 1
		if dignity > 0: learn_to(simulation, id, "dignity", mini(3, dignity), "uncounted_aftermath")
		var engagement := mini(3, mini(3, int(counts.get("aldric", 0))) + (1 if uncounted_uses >= 2 else 0))
		if engagement > 0: learn_to(simulation, id, "engagement", engagement, "evergreen_engagement")
		var impermanence := mini(3, int(counts.get("death_and_necromancy", 0)) + int(counts.get("lich_response", 0)))
		if impermanence > 0: learn_to(simulation, id, "impermanence", impermanence, "evergreen_impermanence")

static func _evergreen_use_count(simulation: WorldSimulation, companion_id: String, topic_id: String) -> int:
	if simulation == null:
		return 0
	var saved_state: Variant = simulation.get_meta("companion_evergreen_dialogue_state", {})
	if not saved_state is Dictionary:
		return 0
	var companion_state: Dictionary = saved_state.get(companion_id, {})
	var topic_state: Dictionary = companion_state.get(topic_id, {})
	return int(topic_state.get("uses", 0))


static func to_dict(simulation: WorldSimulation) -> Dictionary:
	return state_for(simulation).duplicate(true)

static func restore(simulation: WorldSimulation, saved: Dictionary) -> void:
	if simulation == null:
		return
	var restored := {"companions": {}}
	var companions: Variant = saved.get("companions", {})
	if companions is Dictionary:
		restored["companions"] = companions.duplicate(true)
	simulation.set_meta(META_KEY, restored)

static func _canonical_id(value: String) -> String:
	var id := value.trim_prefix("companion_")
	if id == "aldric" or id == "ser_aldric":
		return "ser_aldric_thorne"
	return id

static func _quest_for_topic(companion_id: String, topic_id: String) -> String:
	match companion_id:
		"wren_talbot":
			return "wren_crown_quiet_hand" if topic_id == "crown_aftermath" else ""
		"ser_aldric_thorne":
			return "aldric_measure_of_oath" if topic_id == "measure_aftermath" else ""
		"mirabel_quill":
			return "mirabel_unquiet_concordance" if topic_id == "concordance_aftermath" else ""
		"fenn_oakheart":
			return "fenn_living_boundary" if topic_id == "boundary_aftermath" else ""
		"brother_alden":
			return "alden_uncounted" if topic_id == "uncounted_aftermath" else ""
	return ""

static func _quest_resolution(simulation: WorldSimulation, quest_id: String) -> String:
	if simulation == null or simulation.campaign_journal == null or quest_id.is_empty():
		return ""
	var state: Dictionary = simulation.campaign_journal.quest_state(quest_id)
	var decisions: Dictionary = state.get("decisions", {})
	return String(state.get("resolution", decisions.get("resolution", "")))
