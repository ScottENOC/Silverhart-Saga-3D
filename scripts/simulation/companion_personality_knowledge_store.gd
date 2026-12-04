class_name CompanionPersonalityKnowledgeStore
extends RefCounted
## Stores only personality clues the player has actually learned. This is
## campaign knowledge, not a hidden approval, friendship or trust score.

const STATE_FLAG := "companion_personality_knowledge"
const EVERGREEN_DIALOGUE := preload("res://scripts/simulation/companion_evergreen_dialogue_service.gd")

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
	"wren_talbot": {
		"values_mercy_truth": "mercy",
		"values_loyalty_independence": "attachment"
	},
	"ser_aldric_thorne": {
		"values_duty_mercy": "duty",
		"values_justice": "justice"
	},
	"mirabel_quill": {
		"values_knowledge": ["curiosity", "responsibility"],
		"values_freedom": "roots"
	},
	"fenn_oakheart": {
		"values_stewardship": "stewardship",
		"values_authority": "independence"
	},
	"reyna_fletcher": {
		"values_trust": "trust",
		"values_institutions": "justice"
	},
	"brother_alden": {
		"values_compassion": "engagement",
		"values_names": "dignity"
	}
}


static func canonical_id(value: String) -> String:
	var id := value.trim_prefix("companion_")
	if id in ["aldric", "ser_aldric"]:
		return "ser_aldric_thorne"
	return id


static func display_name(companion_id: String) -> String:
	return String(DISPLAY_NAMES.get(canonical_id(companion_id), companion_id))


static func companion_id_for_name(name: String) -> String:
	for id_value in DISPLAY_NAMES:
		if String(DISPLAY_NAMES[id_value]) == name:
			return String(id_value)
	return canonical_id(name)


static func state_for(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var value: Variant = simulation.campaign_journal.world_flags.get(STATE_FLAG, {})
	var state: Dictionary = value if value is Dictionary else {}
	state["version"] = 1
	simulation.campaign_journal.world_flags[STATE_FLAG] = state
	return state


static func learn(simulation: WorldSimulation, companion_id: String, trait: String, amount: int = 1, source: String = "") -> Dictionary:
	var id := canonical_id(companion_id)
	var trait_levels: Array = CLUES.get(id, {}).get(trait, [])
	if simulation == null or trait_levels.is_empty():
		return {}
	var store := state_for(simulation)
	if store.is_empty():
		return {}
	var companion_state: Dictionary = store.get(id, {})
	var previous_state: Dictionary = companion_state.get(trait, {})
	var previous := int(previous_state.get("level", 0))
	var level := maxi(previous, mini(trait_levels.size(), previous + maxi(1, amount)))
	var learned_source := source if not source.is_empty() else String(previous_state.get("source", ""))
	companion_state[trait] = {
		"level": level,
		"source": learned_source,
		"learned_at": simulation.clock.world_seconds
	}
	store[id] = companion_state
	simulation.campaign_journal.world_flags[STATE_FLAG] = store
	return {
		"companion_id": id,
		"name": display_name(id),
		"trait": trait,
		"level": level,
		"text": String(trait_levels[level - 1]),
		"advanced": level > previous
	}


static func get_trait(simulation: WorldSimulation, companion_id: String, trait: String) -> Dictionary:
	var id := canonical_id(companion_id)
	sync_from_conversation_history(simulation, id)
	var store := state_for(simulation)
	var companion_state: Dictionary = store.get(id, {})
	var level := int(companion_state.get(trait, {}).get("level", 0))
	var trait_levels: Array = CLUES.get(id, {}).get(trait, [])
	var text := String(trait_levels[mini(level, trait_levels.size()) - 1]) if level > 0 and not trait_levels.is_empty() else ""
	return {"level": level, "text": text if level > 0 else ""}


static func known(simulation: WorldSimulation, companion_id: String) -> Array[Dictionary]:
	var id := canonical_id(companion_id)
	sync_from_conversation_history(simulation, id)
	var result: Array[Dictionary] = []
	var traits: Dictionary = CLUES.get(id, {})
	for trait_value in traits:
		var learned := get_trait(simulation, id, String(trait_value))
		if int(learned.get("level", 0)) > 0:
			result.append({"trait": String(trait_value), "level": int(learned.level), "text": String(learned.text)})
	return result


static func all_clues(companion_id: String) -> Dictionary:
	return CLUES.get(canonical_id(companion_id), {}).duplicate(true)


static func discoverable_traits(companion_id: String) -> Array[String]:
	var result: Array[String] = []
	for trait_value in CLUES.get(canonical_id(companion_id), {}):
		result.append(String(trait_value))
	return result


static func sync_from_conversation_history(simulation: WorldSimulation, companion_id: String = "") -> void:
	if simulation == null:
		return
	var evergreen_state := EVERGREEN_DIALOGUE.to_dict(simulation)
	var ids: Array[String] = [canonical_id(companion_id)] if not companion_id.is_empty() else [
		"wren_talbot", "ser_aldric_thorne", "mirabel_quill", "fenn_oakheart", "reyna_fletcher", "brother_alden"
	]
	for id in ids:
		var topic_map: Dictionary = TOPIC_TRAITS.get(id, {})
		var history: Dictionary = evergreen_state.get(id, {})
		for topic_id_value in topic_map:
			var topic_id := String(topic_id_value)
			var topic_history: Dictionary = history.get(topic_id, {})
			var uses := int(topic_history.get("uses", 0))
			var mapped: Variant = topic_map[topic_id_value]
			var mapped_traits: Array = mapped if mapped is Array else [mapped]
			for trait_value in mapped_traits:
				var trait := String(trait_value)
				var trait_levels: Array = CLUES.get(id, {}).get(trait, [])
				var current := int(get_trait(simulation, id, trait).get("level", 0))
				var target := mini(trait_levels.size(), uses)
				if target > current:
					learn(simulation, id, trait, target - current, topic_id)


static func review_dialogue(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	var id := canonical_id(companion_id)
	var notes := known(simulation, id)
	if notes.is_empty():
		return {
			"ok": true,
			"speaker": "Your notes — " + display_name(id),
			"text": "You have not learned enough about " + display_name(id) + " to draw any useful conclusions yet.",
			"companion_id": id,
			"topic_id": "personality_review"
		}
	var lines: Array[String] = []
	for note in notes:
		lines.append(String(note.get("text", "")))
	return {
		"ok": true,
		"speaker": "Your notes — " + display_name(id),
		"text": "\n\n".join(PackedStringArray(lines)),
		"companion_id": id,
		"topic_id": "personality_review"
	}
