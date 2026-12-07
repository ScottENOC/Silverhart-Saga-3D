class_name PartyConversationDynamicsService
extends RefCounted
## Ports the source partyConversationDynamics model onto Silverhart's campaign
## behaviour evidence, character progression and verified party-reaction systems.

const PARTY_REACTIONS := preload("res://scripts/simulation/companion_party_reaction_service.gd")
const MAX_EXTRA_OPTIONS := 2
const BEHAVIOUR_MEMORY_META_KEY := "player_behaviour_evidence_state"
const QUEEN_TAGS := {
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
const QUEEN_REACTIONS := {
	"emergency_seizure":[
		{"companion_id":"ser_aldric_thorne","merge_key":"seraphine:emergency_power","urgency":2,"public_text":"Your Majesty, emergency authority should still answer to law. If the seizures are necessary, record what was taken and why.","deferred_text":"Aldric lowers his voice. “The seizure may work. What worries me is how easily necessity becomes precedent.”"},
		{"companion_id":"reyna_fletcher","merge_key":"seraphine:emergency_power","urgency":1,"whisper_text":"Fast and effective. Also exactly the sort of power nobody gives back willingly.","deferred_text":"Reyna glances back toward the palace. “That was efficient. Efficiency is not the same thing as safety.”"}
	],
	"collective_penalties":[
		{"companion_id":"wren_talbot","merge_key":"seraphine:collective_punishment","urgency":3,"public_text":"No. Punish the people who hid raiders. Do not make everyone nearby guilty because finding the right person is harder.","deferred_text":"Wren waits until nobody else is close. “If guilt belongs to a village instead of a person, power never has to prove anything.”"},
		{"companion_id":"reyna_fletcher","merge_key":"seraphine:collective_punishment","urgency":2,"whisper_text":"This will buy quiet and destroy informants. Frightened communities stop telling patrols what they know.","deferred_text":"Reyna says quietly, “Collective penalties make intelligence worse. Everyone learns that speaking to us can punish their neighbours.”"},
		{"companion_id":"brother_alden","merge_key":"seraphine:collective_punishment","urgency":1,"privacy_threshold":2,"deferred_text":"Alden says, “There is a difference between accepting collateral harm and declaring innocent people part of the punishment.”"}
	],
	"royal_secrets":[
		{"companion_id":"mirabel_quill","merge_key":"seraphine:unreviewable_secrecy","urgency":2,"whisper_text":"Dangerous knowledge sometimes needs a locked door. It does not need a door whose existence cannot be questioned.","deferred_text":"Mirabel folds her arms. “I believe in restricted knowledge. I do not believe the person hiding it should be the only person allowed to decide whether hiding it was justified.”"},
		{"companion_id":"reyna_fletcher","merge_key":"seraphine:unreviewable_secrecy","urgency":2,"whisper_text":"A secret council with no outside review is an intelligence service that gets to grade its own mistakes.","deferred_text":"Reyna says, “Secrets are tools. Making secrecy permanent turns the tool into the institution.”"},
		{"companion_id":"brother_alden","merge_key":"seraphine:unreviewable_secrecy","urgency":1,"deferred_text":"Alden says, “Some things must be done quietly. I am less comfortable with deciding that nobody living later may ask what was done.”"}
	],
	"public_audit":[
		{"companion_id":"mirabel_quill","merge_key":"seraphine:accountability","defer":true,"deferred_text":"Mirabel smiles faintly. “An institution voluntarily leaving evidence for people who may disagree with it later. Rarer than it should be.”"}
	],
	"equal_law":[
		{"companion_id":"wren_talbot","merge_key":"seraphine:equal_law","defer":true,"deferred_text":"Wren says, “I noticed what you did in there. You made them prove who actually did something before reaching for punishment.”"}
	],
	"charter_review":[
		{"companion_id":"reyna_fletcher","merge_key":"seraphine:accountability","defer":true,"deferred_text":"Reyna nods once. “Keep secrets when you must. Keep records so somebody can tell later whether you really had to.”"}
	]
}


static func behaviour_weight(simulation: WorldSimulation, tag: String) -> float:
	var memory := _behaviour_memory_for(simulation)
	return memory.score_for(tag) if memory != null else 0.0


static func record_choice(
	simulation: WorldSimulation,
	source_id: String,
	choice_id: String,
	context_id: String,
	tags: Array,
	witness_ids: Array = [],
	strength: float = 1.0
) -> Dictionary:
	if simulation == null:
		return {"ok":false,"reason":"missing_simulation"}
	var clean_source := source_id.strip_edges()
	var clean_choice := choice_id.strip_edges()
	var clean_context := context_id.strip_edges()
	if clean_source.is_empty() or clean_choice.is_empty() or clean_context.is_empty() or tags.is_empty():
		return {"ok":false,"reason":"missing_choice_evidence"}
	var weights: Dictionary = {}
	var applied_weight := clampf(strength, 0.25, 3.0)
	for value in tags:
		var tag := String(value).strip_edges()
		if not tag.is_empty():
			weights[tag] = applied_weight
	if weights.is_empty():
		return {"ok":false,"reason":"empty_choice_tags"}
	var evidence_key := "%s|%s|%s" % [clean_source, clean_choice, clean_context]
	var memory := _behaviour_memory_for(simulation)
	if memory == null:
		return {"ok":false,"reason":"missing_behaviour_memory"}
	var result := memory.record_evidence(
		evidence_key,
		clean_source,
		clean_choice,
		weights,
		{"context_id":clean_context},
		witness_ids
	)
	if bool(result.get("ok", false)):
		var entry: Dictionary = result.get("entry", {})
		simulation.action_committed.emit(SimulationEvent.new(
			"player_behaviour_evidence_recorded",
			simulation.player_character_id,
			clean_source,
			{
				"evidence_key":evidence_key,
				"choice_id":clean_choice,
				"tags":weights.duplicate(true),
				"context":{"context_id":clean_context},
				"witness_ids":Array(entry.get("witness_ids", [])).duplicate()
			}
		))
	return result


static func _behaviour_memory_for(simulation: WorldSimulation) -> PlayerBehaviourEvidenceState:
	if simulation == null:
		return null
	if simulation.has_meta(BEHAVIOUR_MEMORY_META_KEY):
		var existing: Variant = simulation.get_meta(BEHAVIOUR_MEMORY_META_KEY)
		if existing is PlayerBehaviourEvidenceState:
			return existing
	var memory := PlayerBehaviourEvidenceState.new()
	simulation.set_meta(BEHAVIOUR_MEMORY_META_KEY, memory)
	return memory


static func class_level(character: CharacterState, class_filter: String) -> int:
	if character == null:
		return 0
	var wanted := _normalise(class_filter)
	for key_value in character.class_levels:
		if _normalise(String(key_value)) == wanted:
			return maxi(0, int(character.class_levels[key_value]))
	return int(character.level) if _normalise(character.character_class) == wanted else 0


static func skill_value(character: CharacterState, skill_name: String) -> float:
	if character == null:
		return 0.0
	var wanted := _normalise(skill_name)
	var aliases: Array[String] = [wanted]
	if wanted == "knowledgearcana":
		aliases.append("arcane")
	elif wanted == "religion":
		aliases.append("divine")
	for bag in [character.skills, character.free_skill_ranks, character.npc_innate_skills]:
		for key_value in bag:
			if aliases.has(_normalise(String(key_value))):
				var value: Variant = bag[key_value]
				if value is Dictionary:
					return float(value.get("total", value.get("value", value.get("rank", 0.0))))
				return float(value)
	return 0.0


static func qualifies_perspective(character: CharacterState, perspective: Dictionary) -> bool:
	if character == null:
		return false
	var race := String(perspective.get("race", ""))
	if not race.is_empty() and _normalise(character.race) != _normalise(race):
		return false
	var class_filter := String(perspective.get("class_name", ""))
	if not class_filter.is_empty() and class_level(character, class_filter) < int(perspective.get("min_level", 1)):
		return false
	var skill := String(perspective.get("skill", ""))
	if not skill.is_empty() and skill_value(character, skill) < float(perspective.get("min_skill", 1.0)):
		return false
	return true


static func shape_player_options(
	simulation: WorldSimulation,
	base_options: Array,
	variants: Array,
	max_behaviour_extras: int = MAX_EXTRA_OPTIONS
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for value in base_options:
		if value is Dictionary:
			result.append(value.duplicate(true))
	var eligible: Array[Dictionary] = []
	var player := simulation.get_character(simulation.player_character_id) if simulation != null else null
	for value in variants:
		if not value is Dictionary:
			continue
		var variant: Dictionary = value
		var perspective: Variant = variant.get("perspective", {})
		if perspective is Dictionary and not perspective.is_empty() and not qualifies_perspective(player, perspective):
			continue
		var requirements: Variant = variant.get("min_behaviour", {})
		var meets := requirements is Dictionary
		if requirements is Dictionary:
			for tag_value in requirements:
				if behaviour_weight(simulation, String(tag_value)) < float(requirements[tag_value]):
					meets = false
					break
		if not meets:
			continue
		var tags: Array = variant.get("tags", [])
		if perspective.is_empty() and requirements.is_empty() and not tags.is_empty():
			var strongest := -INF
			for tag in tags:
				strongest = maxf(strongest, behaviour_weight(simulation, String(tag)))
			if strongest <= 0.0:
				continue
		eligible.append(variant.duplicate(true))
	eligible.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _variant_score(simulation, b) < _variant_score(simulation, a)
	)
	var count := mini(maxi(0, max_behaviour_extras), eligible.size())
	for index in range(count):
		result.append(eligible[index])
	return result


static func find_contributors(
	simulation: WorldSimulation,
	requirements: Dictionary = {},
	include_player: bool = true
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if simulation == null:
		return result
	var skill := String(requirements.get("skill", ""))
	var min_skill := float(requirements.get("min_skill", 1.0))
	var class_filter := String(requirements.get("class_name", ""))
	var min_level := int(requirements.get("min_level", 1))
	var race := String(requirements.get("race", ""))
	var ids := simulation.get_party_member_ids()
	for index in range(ids.size()):
		if index == 0 and not include_player:
			continue
		var character := simulation.get_character(String(ids[index]))
		if character == null:
			continue
		if not skill.is_empty() and skill_value(character, skill) < min_skill:
			continue
		if not class_filter.is_empty() and class_level(character, class_filter) < min_level:
			continue
		if not race.is_empty() and _normalise(character.race) != _normalise(race):
			continue
		result.append({
			"character_id":character.id,
			"display_name":character.display_name,
			"skill":skill,
			"skill_value":skill_value(character, skill) if not skill.is_empty() else 0.0,
			"class_level":class_level(character, class_filter) if not class_filter.is_empty() else 0
		})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("skill_value", 0.0)) > float(b.get("skill_value", 0.0))
	)
	return result


static func record_queen_choice(simulation: WorldSimulation, outcome_id: String) -> Dictionary:
	var tags: Array = QUEEN_TAGS.get(outcome_id, [])
	if tags.is_empty():
		return {"ok":false,"reason":"unknown_queen_outcome"}
	return record_choice(
		simulation,
		"seraphine_governance_arc",
		outcome_id,
		"royal_policy",
		tags,
		PARTY_REACTIONS.verified_witness_ids(simulation)
	)


static func queen_reactions(simulation: WorldSimulation, outcome_id: String) -> Dictionary:
	if simulation == null:
		return {"ok":false,"reason":"missing_simulation"}
	if not QUEEN_TAGS.has(outcome_id):
		return {"ok":false,"reason":"unknown_queen_outcome"}
	var recorded := record_queen_choice(simulation, outcome_id)
	var reactions: Array = QUEEN_REACTIONS.get(outcome_id, [])
	if reactions.is_empty():
		return {"ok":true,"behaviour_evidence":recorded,"party_reaction_presentation":{"ok":true,"immediate":[],"queued":[]}}
	var routed := PARTY_REACTIONS.route_reactions(
		simulation,
		reactions,
		"seraphine:%s" % outcome_id,
		simulation.get_dialogue_perception_snapshot()
	)
	return {"ok":true,"behaviour_evidence":recorded,"party_reaction_presentation":routed}


static func _variant_score(simulation: WorldSimulation, variant: Dictionary) -> float:
	var score := 0.0
	for tag in variant.get("tags", []):
		score = maxf(score, behaviour_weight(simulation, String(tag)))
	return score


static func _normalise(value: String) -> String:
	return value.to_lower().replace(" ", "").replace("_", "").replace("-", "")
