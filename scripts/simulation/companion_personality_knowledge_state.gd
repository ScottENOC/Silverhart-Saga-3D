class_name CompanionPersonalityKnowledgeState
extends RefCounted
## Player knowledge of companion values, learned from authored conversations.
## This stores only clues the player has actually heard, never hidden approval.

const STATE_FLAG := "companion_personality_knowledge"

const CLUES := {
	"Wren Talbot":{
		"authority":[
			"Wren is wary of people who expect obedience just because of rank.",
			"Wren dislikes inherited or unearned authority, but respects leadership that proves useful and protects people.",
			"Wren responds best to authority that is accountable and chosen; coercive loyalty is likely to push her away."
		],
		"mercy":[
			"Wren is softer on frightened or trapped people than on the people doing the trapping.",
			"For Wren, mercy still requires owning harm and trying to repair it.",
			"Wren can accept hard choices, but gratuitous cruelty and treating vulnerable people as expendable cut deeply against her values."
		],
		"attachment":[
			"Wren notices whether people stay by choice.",
			"Loss and abandonment are tangled together for Wren; reliability matters to her more than she readily admits.",
			"Wren increasingly values freely chosen commitment over loyalty produced by fear, obligation or dependence."
		],
		"pragmatism":[
			"Wren is not especially impressed by rules merely because they are rules.",
			"Wren can tolerate bending procedure when there is a concrete reason and the cost is owned honestly.",
			"Wren’s pragmatism has limits: she distinguishes breaking a rule to protect people from using people as tools."
		]
	},
	"Ser Aldric Thorne":{
		"duty":[
			"Aldric takes promises unusually seriously.",
			"Aldric cares about the obligation underneath an oath, not only its literal wording.",
			"Aldric respects honest renegotiation of duty far more than quietly deciding a promise has become inconvenient."
		],
		"burden":[
			"Aldric’s first instinct is often to carry a difficult responsibility himself.",
			"Aldric respects sacrifice, but is learning that sharing a burden need not cheapen it.",
			"Aldric increasingly distinguishes genuine duty from martyrdom performed because accepting help feels uncomfortable."
		],
		"justice":[
			"Aldric distinguishes force needed to stop a threat from punishment delivered afterwards.",
			"Aldric values restraint, surrender and institutions that make justice less dependent on whoever holds the sword.",
			"Aldric respects institutions only while they constrain the powerful as well as everyone else."
		]
	},
	"Mirabel Quill":{
		"curiosity":[
			"Mirabel finds dangerous questions difficult to leave alone.",
			"Mirabel strongly values preserving knowledge, including knowledge that should not be used casually.",
			"Mirabel is most comfortable with dangerous knowledge when it is understood, documented and constrained rather than destroyed or exploited."
		],
		"roots":[
			"Mirabel values commitments that remain genuine choices.",
			"Mirabel distrusts grand permanent promises made under pressure.",
			"Mirabel has learned that freedom includes the freedom to stay, not merely the freedom to leave."
		],
		"responsibility":[
			"Mirabel knows curiosity does not excuse exposing other people to risks they did not choose.",
			"Mirabel distinguishes responsible limits from control: she prefers warnings, context and constrained access to secrecy for its own sake.",
			"Mirabel is especially wary of successful dangerous knowledge, because success can make harm easier to rationalise; she wants knowledge judged separately from permission to use it."
		]
	},
	"Fenn Oakheart":{
		"stewardship":[
			"Fenn sees people as part of nature rather than something outside it.",
			"Fenn thinks both intervention and doing nothing can create responsibilities.",
			"Fenn increasingly judges stewardship by whether farms, woods and rivers can continue functioning without one being sacrificed for another."
		],
		"independence":[
			"Fenn treats tradition as stored experience rather than automatic truth.",
			"Fenn respects teachers who leave their students able to disagree intelligently.",
			"Fenn responds well when people can explain what a tradition protects instead of merely saying it has always existed."
		],
		"reciprocity":[
			"Fenn notices who actually bears the cost of a principled decision.",
			"Fenn thinks need creates a reason to ask or renegotiate, not automatic permission to take from somebody else.",
			"Fenn trusts compromises and accords when responsibilities are shared openly and maintained after the dramatic decision is over."
		]
	},
	"Reyna Fletcher":{
		"trust":[
			"Reyna values reliability when it is inconvenient.",
			"Reyna judges people heavily by what they do after they fail.",
			"Reyna can learn to rely on others, but prefers small demonstrated reliability before a large gamble."
		],
		"justice":[
			"Reyna does not trust institutions merely because they have a crest.",
			"Reyna values systems that admit mistakes, protect people who bring bad news and discipline their own.",
			"Reyna can tolerate institutional imperfection; what she needs is evidence that the institution is correctable."
		],
		"interdependence":[
			"Reyna’s default is self-reliance; she is more comfortable when she knows exactly which mistakes are hers.",
			"Reyna is learning that being capable alone is different from proving she needs nobody.",
			"Reyna can rely deeply on other competent people when responsibility is clear and reliability has been demonstrated."
		]
	},
	"Brother Alden":{
		"engagement":[
			"Alden values detachment only when it frees people from pride and anger.",
			"Alden does not think impartial compassion requires pretending every action is equally harmless.",
			"Alden increasingly sees personal attachment as one way abstract moral principles become real."
		],
		"dignity":[
			"For Alden, a number can describe a tragedy without fully describing the people in it.",
			"Alden believes universal compassion should preserve rather than erase individual lives and names.",
			"Alden is suspicious of tidy solutions whose arithmetic only works if nobody looks closely at who pays the cost."
		],
		"impermanence":[
			"Alden sees mortality and loss as conditions to be faced, not automatically problems to be engineered away.",
			"Alden distinguishes accepting impermanence from refusing care, memory or action; he resists both denial and easy slogans.",
			"Alden judges attempts to escape death by what they do to persons and compassion, not by a blanket rule that undeath either erases or preserves moral worth."
		]
	}
}

const TOPIC_TRAITS := {
	"Wren Talbot":{"values_mercy_truth":"mercy","values_loyalty_independence":"attachment"},
	"Ser Aldric Thorne":{"values_duty_mercy":"duty","values_justice":"justice"},
	"Mirabel Quill":{"values_knowledge":["curiosity","responsibility"],"values_freedom":"roots"},
	"Fenn Oakheart":{"values_stewardship":"stewardship","values_authority":"independence"},
	"Reyna Fletcher":{"values_trust":"trust","values_institutions":"justice"},
	"Brother Alden":{"values_compassion":"engagement","values_names":"dignity"}
}


static func state_for(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {}
	var state: Dictionary = journal.world_flags.get(STATE_FLAG, {})
	if state.is_empty():
		state = {"version":1,"companions":{}}
	state["companions"] = state.get("companions", {})
	journal.world_flags[STATE_FLAG] = state
	return state


static func learn(journal: CampaignJournal, companion_name: String, trait_id: String, amount: int = 1, source: String = "", world_seconds: float = 0.0) -> Dictionary:
	var levels: Array = CLUES.get(companion_name, {}).get(trait_id, [])
	if levels.is_empty():
		return {"ok":false,"reason":"unknown_companion_trait"}
	var state := state_for(journal)
	var companions: Dictionary = state.get("companions", {})
	var companion: Dictionary = companions.get(companion_name, {})
	var existing: Dictionary = companion.get(trait_id, {})
	var previous := int(existing.get("level", 0))
	var level := mini(levels.size(), previous + maxi(1, amount))
	companion[trait_id] = {
		"level":level,
		"source":source if not source.is_empty() else String(existing.get("source", "")),
		"learned_at":world_seconds,
		"history":Array(existing.get("history", [])).duplicate(true)
	}
	var history: Array = companion[trait_id]["history"]
	history.append({"source":source,"level":level,"world_seconds":world_seconds})
	if history.size() > 20:
		history.pop_front()
	companion[trait_id]["history"] = history
	companions[companion_name] = companion
	state["companions"] = companions
	journal.world_flags[STATE_FLAG] = state
	return {"ok":true,"name":companion_name,"trait":trait_id,"level":level,"text":String(levels[level - 1]),"advanced":level > previous}


static func get_knowledge(journal: CampaignJournal, companion_name: String, trait_id: String) -> Dictionary:
	var state := state_for(journal)
	var companions: Dictionary = state.get("companions", {})
	var companion: Dictionary = companions.get(companion_name, {})
	var entry: Dictionary = companion.get(trait_id, {})
	var level := int(entry.get("level", 0))
	var levels: Array = CLUES.get(companion_name, {}).get(trait_id, [])
	return {
		"level":level,
		"text":String(levels[mini(level, levels.size()) - 1]) if level > 0 and not levels.is_empty() else "",
		"source":String(entry.get("source", ""))
	}


static func known(journal: CampaignJournal, companion_name: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for trait_id in CLUES.get(companion_name, {}):
		var entry := get_knowledge(journal, companion_name, String(trait_id))
		if int(entry.get("level", 0)) > 0:
			entry["trait"] = String(trait_id)
			result.append(entry)
	return result


static func all_clues(companion_name: String) -> Dictionary:
	return CLUES.get(companion_name, {}).duplicate(true)


static func discoverable_traits(companion_name: String) -> Array[String]:
	var result: Array[String] = []
	for trait_id in CLUES.get(companion_name, {}):
		result.append(String(trait_id))
	return result
