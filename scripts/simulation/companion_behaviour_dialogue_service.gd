class_name CompanionBehaviourDialogueService
extends RefCounted
## Shared, read-only behaviour and party-expertise queries for authored dialogue.
## This service shapes only options explicitly supplied by authored content.

const SKILL_ALIASES := {"arcana":"arcane","knowledgearcana":"arcane","religion":"divine","theology":"divine"}


static func behaviour_weight(simulation: WorldSimulation, tag: String) -> float:
	if simulation == null:
		return 0.0
	var memory: PlayerBehaviourEvidenceState = load("res://scripts/simulation/companion_campaign_runtime_store.gd").behaviour_memory_for(simulation)
	return memory.score_for(tag) if memory != null else 0.0


static func shape_player_options(simulation: WorldSimulation, base_options: Array, variants: Array, max_behaviour_extras: int = 2, character_id: String = "player") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for option_value in base_options:
		if option_value is Dictionary:
			result.append(option_value.duplicate(true))
	var character: CharacterState = simulation.get_character(character_id) if simulation != null else null
	var eligible: Array[Dictionary] = []
	for variant_value in variants:
		if not variant_value is Dictionary:
			continue
		var variant: Dictionary = variant_value
		var perspective: Variant = variant.get("perspective", {})
		if perspective is Dictionary and not perspective.is_empty() and not qualifies_perspective(character, perspective):
			continue
		var minimums: Variant = variant.get("min_behaviour", {})
		if minimums is Dictionary and not minimums.is_empty():
			var meets_all := true
			for tag_value in minimums:
				if behaviour_weight(simulation, String(tag_value)) < float(minimums[tag_value]):
					meets_all = false
					break
			if not meets_all:
				continue
		else:
			var tags: Variant = variant.get("tags", [])
			if tags is Array and not tags.is_empty():
				var strongest := 0.0
				for tag_value in tags:
					strongest = maxf(strongest, behaviour_weight(simulation, String(tag_value)))
				if strongest <= 0.0:
					continue
		eligible.append(variant.duplicate(true))
	eligible.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_score := _variant_score(simulation, a)
		var b_score := _variant_score(simulation, b)
		if not is_equal_approx(a_score, b_score):
			return a_score > b_score
		return String(a.get("id", "")) < String(b.get("id", ""))
	)
	var limit := maxi(0, max_behaviour_extras)
	for index in range(mini(limit, eligible.size())):
		result.append(eligible[index])
	return result


static func find_contributors(simulation: WorldSimulation, requirement: Dictionary = {}) -> Array[CharacterState]:
	var result: Array[CharacterState] = []
	if simulation == null:
		return result
	var include_player := bool(requirement.get("include_player", true))
	var required_skill := String(requirement.get("skill", ""))
	var minimum_skill := float(requirement.get("min_skill", 1.0))
	var required_class := String(requirement.get("class_name", ""))
	var minimum_level := int(requirement.get("min_level", 1))
	var required_race := String(requirement.get("race", ""))
	for member_id_value in simulation.get_party_member_ids():
		var member_id := String(member_id_value)
		if not include_player and member_id == simulation.player_character_id:
			continue
		var character := simulation.get_character(member_id)
		if character == null or not qualifies_perspective(character, {"skill":required_skill,"min_skill":minimum_skill,"class_name":required_class,"min_level":minimum_level,"race":required_race}):
			continue
		result.append(character)
	if not required_skill.is_empty():
		result.sort_custom(func(a: CharacterState, b: CharacterState) -> bool:
			return _skill_value(b, required_skill) < _skill_value(a, required_skill)
		)
	return result


static func qualifies_perspective(character: CharacterState, perspective: Dictionary) -> bool:
	if character == null:
		return false
	var required_race := String(perspective.get("race", ""))
	if not required_race.is_empty() and _normalise(character.race) != _normalise(required_race):
		return false
	var required_class := String(perspective.get("class_name", ""))
	if not required_class.is_empty() and _class_level(character, required_class) < int(perspective.get("min_level", 1)):
		return false
	var required_skill := String(perspective.get("skill", ""))
	if not required_skill.is_empty() and _skill_value(character, required_skill) < float(perspective.get("min_skill", 1.0)):
		return false
	return true


static func _variant_score(simulation: WorldSimulation, variant: Dictionary) -> float:
	var strongest := 0.0
	var tags: Variant = variant.get("tags", [])
	if tags is Array:
		for tag_value in tags:
			strongest = maxf(strongest, behaviour_weight(simulation, String(tag_value)))
	var minimums: Variant = variant.get("min_behaviour", {})
	if minimums is Dictionary:
		for tag_value in minimums:
			strongest = maxf(strongest, behaviour_weight(simulation, String(tag_value)))
	return strongest


static func _class_level(character: CharacterState, requested_class: String) -> int:
	var wanted := _normalise(requested_class)
	for class_id_value in character.class_levels:
		if _normalise(String(class_id_value)) != wanted:
			continue
		var value: Variant = character.class_levels[class_id_value]
		if value is Dictionary:
			return int(value.get("level", value.get("levels", value.get("rank", 0))))
		return int(value)
	if _normalise(character.character_class) == wanted:
		return character.level
	return 0


static func _skill_value(character: CharacterState, skill: String) -> float:
	var wanted := _normalise(skill)
	var aliases: Array[String] = [wanted]
	var alias := String(SKILL_ALIASES.get(wanted, ""))
	if not alias.is_empty() and not aliases.has(alias):
		aliases.append(alias)
	for bag in [character.skills, character.free_skill_ranks, character.npc_innate_skills]:
		for key_value in bag:
			if not aliases.has(_normalise(String(key_value))):
				continue
			var value: Variant = bag[key_value]
			if value is Dictionary:
				value = value.get("total", value.get("value", value.get("rank", value.get("modifier", 0))))
			return float(value)
	return 0.0


static func _normalise(value: String) -> String:
	return value.to_lower().replace(" ", "").replace("_", "").replace("-", "")
