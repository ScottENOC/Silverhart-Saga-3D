class_name CompanionQuestChainState
extends RefCounted
## Data-driven port of the authored personal quest chapters in Hex-crpg.
## CampaignJournal owns quest status/decisions; this class owns companion-arc
## development and the rules that connect a chapter to its companion and actor.

const DATA_PATH := "res://data/quests/companion_quest_chains.json"
const PREREQUISITE_DATA_PATH := "res://data/quests/companion_prerequisite_quests.json"
const CHAPTER_COOLDOWN_SECONDS := 43200.0

var chapters: Dictionary = {}
var prerequisite_quests: Dictionary = {}
var arc_states: Dictionary = {}
var personality_growth: Dictionary = {}


func _init() -> void:
	_load_chapters()


func chapter_for(chapter_id: String) -> Dictionary:
	return chapters.get(chapter_id, {}).duplicate(true)


func all_chapters() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for chapter_value in chapters.values():
		var chapter: Dictionary = chapter_value
		result.append(chapter.duplicate(true))
	return result


func register_quest_definitions(journal: CampaignJournal) -> void:
	if journal == null:
		return
	for chapter_value in chapters.values():
		var chapter: Dictionary = chapter_value
		var quest_id := String(chapter.get("id", ""))
		if quest_id.is_empty() or journal.quest_definitions.has(quest_id):
			continue
		journal.register_quest_definition({
			"id": quest_id,
			"title": String(chapter.get("title", quest_id)),
			"description": String(chapter.get("intro", "")),
			"prerequisites": [String(chapter.get("previous", ""))],
			"objectives": [{"id":"resolution","description":"Discuss the chapter with its supporting character and decide how the companion should proceed.","target":1.0,"required":true}]
		})
	for quest_value in prerequisite_quests.values():
		var quest: Dictionary = quest_value
		var prerequisite_id := String(quest.get("id", ""))
		if prerequisite_id.is_empty() or journal.quest_definitions.has(prerequisite_id):
			continue
		journal.register_quest_definition({
			"id":prerequisite_id,
			"title":String(quest.get("title", prerequisite_id)),
			"description":String(quest.get("description", "")),
			"objectives":[{"id":"resolution","description":"Investigate the companion’s concern and decide how it should be resolved.","target":1.0,"required":true}]
		})


func can_start(chapter_id: String, journal: CampaignJournal, party_ids: Array[String], world_seconds: float = 0.0) -> Dictionary:
	var chapter: Dictionary = chapters.get(chapter_id, {})
	if chapter.is_empty():
		return {"ok":false,"reason":"unknown_chapter"}
	var companion_id := String(chapter.get("companion_id", ""))
	if not _party_contains_companion(party_ids, companion_id):
		return {"ok":false,"reason":"companion_not_in_party","companion_id":companion_id}
	if journal == null:
		return {"ok":false,"reason":"missing_journal"}
	var previous_id := String(chapter.get("previous", ""))
	var previous := journal.quest_state(previous_id)
	if String(previous.get("status", "")) != "completed":
		return {"ok":false,"reason":"previous_chapter_incomplete","previous_quest_id":previous_id}
	if int(chapter.get("chapter", 1)) >= 3:
		var completed_at: Variant = previous.get("completed_at", previous.get("completedAt", null))
		if completed_at != null and is_finite(float(completed_at)) and world_seconds - float(completed_at) < CHAPTER_COOLDOWN_SECONDS:
			return {"ok":false,"reason":"chapter_cooldown","remaining_seconds":CHAPTER_COOLDOWN_SECONDS - (world_seconds - float(completed_at))}
	if journal.quest_state(chapter_id).size() > 0:
		return {"ok":false,"reason":"chapter_already_started"}
	return {"ok":true,"chapter_id":chapter_id,"companion_id":companion_id}


func start(chapter_id: String, journal: CampaignJournal, party_ids: Array[String], companion_relationships: CompanionRelationshipState, world_seconds: float = 0.0) -> Dictionary:
	if companion_relationships == null:
		return {"ok":false,"reason":"missing_companion_relationship_state"}
	var eligibility := can_start(chapter_id, journal, party_ids, world_seconds)
	if not bool(eligibility.get("ok", false)):
		return eligibility
	var chapter: Dictionary = chapters[chapter_id]
	var started := journal.start_quest(chapter_id)
	if not bool(started.get("ok", false)):
		return started
	var quest_state: Dictionary = journal.quests[chapter_id]
	quest_state["started_at"] = world_seconds
	quest_state["chapter"] = int(chapter.get("chapter", 1))
	quest_state["chapter_stage"] = "consult"
	quest_state["consulted"] = false
	quest_state["offered_at"] = world_seconds
	quest_state["resolution"] = ""
	quest_state["effective_resolution"] = ""
	quest_state["description"] = String(chapter.get("intro", "")) + " Speak with " + String(chapter.get("actor", "the supporting character")) + "."
	journal.quests[chapter_id] = quest_state
	var companion_id := String(chapter.get("companion_id", ""))
	var opening_memory := companion_relationships.note_conversation(companion_id, chapter_id + ":opened", 3.0)
	return {"ok":true,"quest_id":chapter_id,"chapter":chapter.duplicate(true),"stage":"consult","relationship":opening_memory}


func consult(chapter_id: String, journal: CampaignJournal, actor_id: String = "", world_seconds: float = 0.0) -> Dictionary:
	var chapter: Dictionary = chapters.get(chapter_id, {})
	if chapter.is_empty() or journal == null:
		return {"ok":false,"reason":"unknown_chapter_or_missing_journal"}
	var expected_actor := String(chapter.get("actor_id", ""))
	if not actor_id.is_empty() and not expected_actor.is_empty() and actor_id != expected_actor:
		return {"ok":false,"reason":"wrong_supporting_character","expected_actor_id":expected_actor}
	if not journal.quests.has(chapter_id):
		return {"ok":false,"reason":"chapter_not_started"}
	var quest_state: Dictionary = journal.quests[chapter_id]
	if String(quest_state.get("status", "")) != "active":
		return {"ok":false,"reason":"chapter_not_active"}
	quest_state["consulted"] = true
	quest_state["chapter_stage"] = "reckoning"
	quest_state["consulted_at"] = world_seconds
	quest_state["description"] = String(chapter.get("actor", "The supporting character")) + " has given you the missing context. Talk to " + String(chapter.get("companion", "your companion")) + " and decide what comes next."
	journal.quests[chapter_id] = quest_state
	return {
		"ok":true,
		"chapter_id":chapter_id,
		"actor_id":expected_actor,
		"actor":String(chapter.get("actor", "")),
		"text":String(chapter.get("actorText", "")),
		"prompt":String(chapter.get("actorPrompt", "")),
		"reckoning":String(chapter.get("reckoning", ""))
	}


func resolve(chapter_id: String, requested_resolution: String, journal: CampaignJournal, companion_relationships: CompanionRelationshipState, world_seconds: float = 0.0) -> Dictionary:
	var chapter: Dictionary = chapters.get(chapter_id, {})
	if chapter.is_empty() or journal == null or not journal.quests.has(chapter_id):
		return {"ok":false,"reason":"chapter_not_started"}
	if companion_relationships == null:
		return {"ok":false,"reason":"missing_companion_relationship_state"}
	var quest_state: Dictionary = journal.quests[chapter_id]
	if String(quest_state.get("status", "")) != "active":
		return {"ok":false,"reason":"chapter_not_active"}
	if not bool(quest_state.get("consulted", false)):
		return {"ok":false,"reason":"supporting_character_not_consulted"}
	var resolutions: Dictionary = chapter.get("resolutions", {})
	if not resolutions.has(requested_resolution):
		return {"ok":false,"reason":"unknown_resolution"}
	var effective_resolution := requested_resolution
	if requested_resolution == "companion_decides":
		effective_resolution = _resolve_companion_decision(chapter_id, arc_states.get(String(chapter.get("companion_id", "")), {}))
	if not resolutions.has(effective_resolution):
		return {"ok":false,"reason":"companion_decision_unresolved"}
	var requested_effect: Dictionary = resolutions[requested_resolution]
	var effect: Dictionary = resolutions[effective_resolution]
	var reward: Dictionary = requested_effect if requested_resolution == "companion_decides" else effect
	var decision := journal.record_decision(chapter_id, "resolution", requested_resolution)
	if not bool(decision.get("ok", false)):
		return decision
	var progress := journal.set_objective_progress(chapter_id, "resolution", 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	var completion := journal.complete_quest(chapter_id)
	if not bool(completion.get("ok", false)):
		return completion
	quest_state = journal.quests[chapter_id]
	quest_state["chapter_stage"] = "completed"
	quest_state["completed_at"] = world_seconds
	quest_state["resolution"] = requested_resolution
	quest_state["effective_resolution"] = effective_resolution
	quest_state["completion_reason"] = String(effect.get("reason", chapter.get("title", "")))
	journal.quests[chapter_id] = quest_state

	var companion_id := String(chapter.get("companion_id", ""))
	var companion_name := String(chapter.get("companion", "your companion"))
	var reason := String(effect.get("reason", chapter.get("title", "")))
	var reward_reason := String(reward.get("reason", chapter.get("title", "")))
	if companion_relationships != null:
		var relationship_changes: Dictionary = reward.get("relationship", {})
		if not relationship_changes.is_empty():
			companion_relationships.record_event(companion_id, "quest_chain:" + chapter_id + ":relationship", relationship_changes, reward_reason)
		var affinity_changes: Dictionary = reward.get("affinity", {})
		var normalized_affinity: Dictionary = {}
		for axis_value in affinity_changes:
			var axis := String(axis_value)
			match axis:
				"romanticBond": normalized_affinity["romantic_bond"] = affinity_changes[axis_value]
				"friendship", "attraction": normalized_affinity[axis] = affinity_changes[axis_value]
		if not normalized_affinity.is_empty():
			companion_relationships.record_event(companion_id, "quest_chain:" + chapter_id + ":affinity", normalized_affinity, reward_reason)

	var arc_state: Dictionary = arc_states.get(companion_id, {})
	for trait_value in effect.get("arc", {}).keys():
		var arc_trait := String(trait_value)
		arc_state[arc_trait] = float(arc_state.get(arc_trait, 0.0)) + float(effect.arc[trait_value])
	arc_states[companion_id] = arc_state
	var growth: Dictionary = personality_growth.get(companion_id, {})
	for trait_pair_value in chapter.get("personality", []):
		var trait_pair: Array = trait_pair_value
		if trait_pair.size() >= 2:
			var trait_name := String(trait_pair[0])
			growth[trait_name] = float(growth.get(trait_name, 0.0)) + float(trait_pair[1])
	personality_growth[companion_id] = growth
	var result_line := String(effect.get("line", "The decision is made."))
	if requested_resolution == "companion_decides":
		var pronoun := "himself" if companion_id in ["ser_aldric_thorne", "brother_alden", "fenn_oakheart"] else "herself"
		result_line += "\n\nGiven the choice, " + companion_name + " chooses for " + pronoun + "."
	return {
		"ok":true,
		"quest_id":chapter_id,
		"requested_resolution":requested_resolution,
		"effective_resolution":effective_resolution,
		"reason":reason,
		"line":result_line,
		"companion_decided":requested_resolution == "companion_decides",
		"xp_reward":int(chapter.get("xp", 0)),
		"relationship":reward.get("relationship", {}).duplicate(true),
		"affinity":reward.get("affinity", {}).duplicate(true),
		"arc_state":arc_state.duplicate(true),
		"personality_growth":growth.duplicate(true),
		"requested_choice_reason":reward_reason
	}


func prerequisite_for(quest_id: String) -> Dictionary:
	return prerequisite_quests.get(quest_id, {}).duplicate(true)


func all_prerequisite_quests() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for quest_value in prerequisite_quests.values():
		var quest: Dictionary = quest_value
		result.append(quest.duplicate(true))
	return result


func start_prerequisite(quest_id: String, journal: CampaignJournal, party_ids: Array[String], companion_relationships: CompanionRelationshipState, world_seconds: float = 0.0) -> Dictionary:
	var definition: Dictionary = prerequisite_quests.get(quest_id, {})
	if definition.is_empty():
		return {"ok":false,"reason":"unknown_prerequisite_quest"}
	if journal == null:
		return {"ok":false,"reason":"missing_journal"}
	var companion_id := String(definition.get("companion_id", ""))
	if not _party_contains_companion(party_ids, companion_id):
		return {"ok":false,"reason":"companion_not_in_party","companion_id":companion_id}
	if companion_relationships == null:
		return {"ok":false,"reason":"missing_companion_relationship_state"}
	register_quest_definitions(journal)
	var started := journal.start_quest(quest_id)
	if not bool(started.get("ok", false)):
		return started
	var quest_state: Dictionary = journal.quests[quest_id]
	quest_state["started_at"] = world_seconds
	quest_state["clues"] = {}
	quest_state["clue_order"] = []
	quest_state["chapter_stage"] = "investigation"
	quest_state["resolution"] = ""
	quest_state["description"] = String(definition.get("description", ""))
	journal.quests[quest_id] = quest_state

	# Some source companions enter their first personal quest with authored
	# relationship/arc baselines. Apply those only to an untouched generic
	# relationship so prior player choices are never overwritten.
	var initial_relationship: Dictionary = definition.get("initial_relationship", {})
	if not initial_relationship.is_empty():
		var relationship_before := companion_relationships.ensure(companion_id)
		var history: Array = relationship_before.get("history", [])
		var untouched_generic := (
			is_equal_approx(float(relationship_before.get("familiarity", 10.0)), 10.0)
			and is_equal_approx(float(relationship_before.get("trust", 10.0)), 10.0)
			and is_equal_approx(float(relationship_before.get("approval", 50.0)), 50.0)
			and history.is_empty()
		)
		if untouched_generic:
			var initial_delta: Dictionary = {}
			for axis_value in initial_relationship:
				var axis := String(axis_value)
				initial_delta[axis] = float(initial_relationship[axis_value]) - float(relationship_before.get(axis, 0.0))
			companion_relationships.record_event(
				companion_id,
				"authored_start:" + quest_id,
				initial_delta,
				"applied authored starting relationship for " + String(definition.get("title", quest_id))
			)
	var initial_arc: Dictionary = definition.get("initial_arc", {})
	if not initial_arc.is_empty():
		var arc_state: Dictionary = arc_states.get(companion_id, {})
		for trait_value in initial_arc:
			var trait_id := String(trait_value)
			if not arc_state.has(trait_id):
				arc_state[trait_id] = float(initial_arc[trait_value])
		arc_states[companion_id] = arc_state
	companion_relationships.note_conversation(companion_id, quest_id + ":opened", 3.0)
	for clue_id_value in definition.get("clues", {}).keys():
		var clue_id := String(clue_id_value)
		var clue: Dictionary = definition.clues[clue_id]
		if bool(clue.get("automatic", false)):
			add_prerequisite_clue(quest_id, clue_id, String(definition.get("automatic_clue_source", "companion opening conversation")), journal, world_seconds)
	return {"ok":true,"quest_id":quest_id,"quest":definition.duplicate(true),"quest_state":journal.quest_state(quest_id)}


func add_prerequisite_clue(quest_id: String, clue_id: String, source: String, journal: CampaignJournal, world_seconds: float = 0.0, capabilities: Array[String] = []) -> Dictionary:
	var definition: Dictionary = prerequisite_quests.get(quest_id, {})
	if definition.is_empty() or journal == null:
		return {"ok":false,"reason":"unknown_quest_or_missing_journal"}
	var clue_definitions: Dictionary = definition.get("clues", {})
	if not clue_definitions.has(clue_id):
		return {"ok":false,"reason":"unknown_clue"}
	var quest_state := journal.quest_state(quest_id)
	if String(quest_state.get("status", "")) != "active":
		return {"ok":false,"reason":"quest_not_active"}
	var clues: Dictionary = quest_state.get("clues", {})
	if clues.has(clue_id):
		return {"ok":true,"changed":false,"clue":clues[clue_id].duplicate(true)}
	var clue: Dictionary = clue_definitions[clue_id]
	var skill_gate: Variant = clue.get("skill_gate", "")
	if skill_gate is Array:
		var has_capability := false
		for capability_value in skill_gate:
			if capabilities.has(String(capability_value)):
				has_capability = true
				break
		if not has_capability:
			return {"ok":false,"reason":"skill_gate_not_met","required_capabilities":skill_gate.duplicate()}
	elif String(skill_gate) == "nature_or_perception":
		if not capabilities.has("nature") and not capabilities.has("perception"):
			return {"ok":false,"reason":"skill_gate_not_met","required_capability":"nature_or_perception"}
	elif not String(skill_gate).is_empty() and not capabilities.has(String(skill_gate)):
		return {"ok":false,"reason":"skill_gate_not_met","required_capability":String(skill_gate)}
	for required_value in clue.get("requires_clues", []):
		if not clues.has(String(required_value)):
			return {"ok":false,"reason":"clue_prerequisite_missing","required_clue":String(required_value)}
	clues[clue_id] = {
		"found":true,
		"source":source,
		"text":String(clue.get("text", "")),
		"at":world_seconds
	}
	quest_state["clues"] = clues
	var clue_order: Array = quest_state.get("clue_order", [])
	clue_order.append(clue_id)
	quest_state["clue_order"] = clue_order
	journal.quests[quest_id] = quest_state
	return {"ok":true,"changed":true,"clue":clues[clue_id].duplicate(true),"can_resolve":can_resolve_prerequisite(quest_id, journal)}


func can_confront_prerequisite(quest_id: String, journal: CampaignJournal) -> bool:
	var definition: Dictionary = prerequisite_quests.get(quest_id, {})
	if definition.is_empty() or journal == null:
		return false
	var quest_state := journal.quest_state(quest_id)
	if String(quest_state.get("status", "")) != "active":
		return false
	var clues: Dictionary = quest_state.get("clues", {})
	var required_clues: Array = definition.get("confront_clues", [])
	if required_clues.is_empty():
		return false
	for clue_id_value in required_clues:
		if not clues.has(String(clue_id_value)):
			return false
	return true


func can_resolve_prerequisite(quest_id: String, journal: CampaignJournal) -> bool:
	var definition: Dictionary = prerequisite_quests.get(quest_id, {})
	if definition.is_empty() or journal == null:
		return false
	var quest_state := journal.quest_state(quest_id)
	if String(quest_state.get("status", "")) != "active":
		return false
	var clues: Dictionary = quest_state.get("clues", {})
	for required_value in definition.get("required_clues", []):
		if not clues.has(String(required_value)):
			return false
	var minimum_clues := maxi(0, int(definition.get("minimum_clues", 0)))
	if minimum_clues > 0 and clues.size() < minimum_clues:
		return false
	return true


func prerequisite_resolution_options(quest_id: String, player_state: CharacterState = null) -> Array[Dictionary]:
	var definition: Dictionary = prerequisite_quests.get(quest_id, {})
	var resolutions: Dictionary = definition.get("resolutions", {})
	var options: Array[Dictionary] = []
	for resolution_id_value in resolutions.keys():
		var resolution_id := String(resolution_id_value)
		var resolution: Dictionary = resolutions[resolution_id]
		var cost := int(resolution.get("cost_gold", 0))
		var available := cost == 0 or (player_state != null and player_state.gold >= cost)
		options.append({
			"id":resolution_id,
			"label":String(resolution.get("label", resolution_id)),
			"available":available,
			"unavailable_reason":"Requires %d gold." % cost if not available else ""
		})
	return options


func resolve_prerequisite(quest_id: String, resolution_id: String, journal: CampaignJournal, companion_relationships: CompanionRelationshipState, world_seconds: float = 0.0, player_state: CharacterState = null) -> Dictionary:
	var definition: Dictionary = prerequisite_quests.get(quest_id, {})
	if definition.is_empty() or journal == null:
		return {"ok":false,"reason":"unknown_quest_or_missing_journal"}
	if companion_relationships == null:
		return {"ok":false,"reason":"missing_companion_relationship_state"}
	if not can_resolve_prerequisite(quest_id, journal):
		return {"ok":false,"reason":"required_clues_missing"}
	var resolutions: Dictionary = definition.get("resolutions", {})
	if not resolutions.has(resolution_id):
		return {"ok":false,"reason":"unknown_resolution"}
	var requested_effect: Dictionary = resolutions[resolution_id]
	var quest_state_before := journal.quest_state(quest_id)
	var clues_before: Dictionary = quest_state_before.get("clues", {})
	var effect: Dictionary = _select_prerequisite_resolution_effect(definition, requested_effect, clues_before)
	var gold_cost := int(effect.get("cost_gold", 0))
	if gold_cost > 0 and player_state == null:
		return {"ok":false,"reason":"missing_player_state","required_gold":gold_cost}
	if gold_cost > 0 and player_state.gold < gold_cost:
		return {"ok":false,"reason":"insufficient_gold","required_gold":gold_cost,"available_gold":player_state.gold}
	var decision := journal.record_decision(quest_id, "resolution", resolution_id)
	if not bool(decision.get("ok", false)):
		return decision
	var progress := journal.set_objective_progress(quest_id, "resolution", 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	var completion := journal.complete_quest(quest_id)
	if not bool(completion.get("ok", false)):
		return completion
	if gold_cost > 0:
		player_state.gold -= gold_cost
	var quest_state := journal.quest_state(quest_id)
	var companion_id := String(definition.get("companion_id", ""))
	var clues: Dictionary = quest_state.get("clues", {})
	var has_old_channel := clues.has("old_channel")
	var relationship_delta: Dictionary = effect.get("relationship", {}).duplicate(true)
	if resolution_id == "managed_spillway" and has_old_channel:
		var channel_bonus: Dictionary = effect.get("channel_relationship_bonus", {})
		for axis_value in channel_bonus:
			var axis := String(axis_value)
			relationship_delta[axis] = float(relationship_delta.get(axis, 0.0)) + float(channel_bonus[axis_value])
	var affinity_delta: Dictionary = effect.get("affinity", {})
	var reason := String(effect.get("reason", "resolved " + String(definition.get("title", quest_id))))
	companion_relationships.record_event(companion_id, "prerequisite_quest:" + quest_id + ":relationship", relationship_delta, reason)
	var normalized_affinity: Dictionary = {}
	for axis_value in affinity_delta:
		var axis := String(axis_value)
		match axis:
			"romanticBond":
				normalized_affinity["romantic_bond"] = affinity_delta[axis_value]
			"friendship", "attraction":
				normalized_affinity[axis] = affinity_delta[axis_value]
	if not normalized_affinity.is_empty():
		companion_relationships.record_event(companion_id, "prerequisite_quest:" + quest_id + ":affinity", normalized_affinity, reason)
	var arc_state: Dictionary = arc_states.get(companion_id, {})
	var arc_delta: Dictionary = effect.get("arc", {})
	for trait_value in arc_delta:
		var arc_trait := String(trait_value)
		arc_state[arc_trait] = float(arc_state.get(arc_trait, 0.0)) + float(arc_delta[trait_value])
	arc_states[companion_id] = arc_state
	var npc_reputation: Dictionary = effect.get("npc_reputation", {})
	for npc_id_value in npc_reputation:
		var npc_id := String(npc_id_value)
		var reputation: Dictionary = npc_reputation[npc_id]
		journal.adjust_npc_reputation(npc_id, float(reputation.get("standing", 0.0)), float(reputation.get("knowledge", 0.0)), reason)
	var flags: Dictionary = effect.get("flags", {}).duplicate(true)
	if quest_id == "fenn_living_boundary":
		flags["hydrology_understood"] = has_old_channel
	quest_state["chapter_stage"] = "completed"
	quest_state["resolution"] = resolution_id
	quest_state["completed_at"] = world_seconds
	quest_state["completion_reason"] = reason
	quest_state["outcome_flags"] = flags
	quest_state["description"] = String(effect.get("description", definition.get("description", "")))
	journal.quests[quest_id] = quest_state
	var result_line := String(effect.get("line", "The decision is made."))
	if resolution_id == "managed_spillway" and has_old_channel:
		result_line = String(effect.get("line_with_channel", result_line))
	return {
		"ok":true,
		"quest_id":quest_id,
		"resolution":resolution_id,
		"line":result_line,
		"xp_reward":int(effect.get("xp_reward", definition.get("xp", 0))),
		"resolution_context":String(effect.get("resolution_context", "")),
		"relationship":relationship_delta,
		"affinity":affinity_delta.duplicate(true),
		"arc_state":arc_state.duplicate(true),
		"outcome_flags":flags,
		"gold_spent":gold_cost
	}


func _select_prerequisite_resolution_effect(definition: Dictionary, requested_effect: Dictionary, clues: Dictionary) -> Dictionary:
	var variants: Dictionary = requested_effect.get("variants", {})
	if variants.is_empty():
		return requested_effect
	var rule: Dictionary = definition.get("resolution_variant", {})
	var full_truth := false
	for clue_id_value in rule.get("full_if_any_clues", []):
		if clues.has(String(clue_id_value)):
			full_truth = true
			break
	if not full_truth:
		var minimum := maxi(0, int(rule.get("full_if_minimum_clues", 0)))
		if minimum > 0 and clues.size() >= minimum:
			for clue_id_value in rule.get("full_if_minimum_clue_set", []):
				if clues.has(String(clue_id_value)):
					full_truth = true
					break
	var variant_id := "full_truth" if full_truth else "limited_truth"
	var selected: Variant = variants.get(variant_id, requested_effect)
	if selected is Dictionary:
		var result: Dictionary = selected.duplicate(true)
		result["resolution_context"] = variant_id
		return result
	return requested_effect


func next_chapter_for(companion_id: String, journal: CampaignJournal, party_ids: Array[String], world_seconds: float = 0.0) -> Dictionary:
	for chapter_value in chapters.values():
		var chapter: Dictionary = chapter_value
		if String(chapter.get("companion_id", "")) != companion_id:
			continue
		var quest_state := journal.quest_state(String(chapter.id))
		if String(quest_state.get("status", "")) == "active":
			return {"chapter":chapter.duplicate(true),"quest_state":quest_state.duplicate(true)}
		var eligible := can_start(String(chapter.id), journal, party_ids, world_seconds)
		if bool(eligible.get("ok", false)):
			return {"chapter":chapter.duplicate(true),"quest_state":{}}
	return {}


func active_chapter_for_actor(actor_id: String, journal: CampaignJournal) -> Dictionary:
	if actor_id.is_empty() or journal == null:
		return {}
	for chapter_value in chapters.values():
		var chapter: Dictionary = chapter_value
		if String(chapter.get("actor_id", "")) != actor_id:
			continue
		var quest_state := journal.quest_state(String(chapter.get("id", "")))
		if String(quest_state.get("status", "")) == "active" and not bool(quest_state.get("consulted", false)):
			return {"chapter":chapter.duplicate(true),"quest_state":quest_state}
	return {}


func resolution_options(chapter_id: String) -> Array[Dictionary]:
	var chapter: Dictionary = chapters.get(chapter_id, {})
	var resolutions: Dictionary = chapter.get("resolutions", {})
	var options: Array[Dictionary] = []
	for resolution_id in resolutions:
		var resolution: Dictionary = resolutions[resolution_id]
		options.append({"id":String(resolution_id),"label":String(resolution.get("label", "")),"available":true})
	return options


func _party_contains_companion(party_ids: Array[String], companion_id: String) -> bool:
	return party_ids.has(companion_id) or party_ids.has("companion_" + companion_id)


func to_dict() -> Dictionary:
	return {"version":1,"arc_states":arc_states.duplicate(true),"personality_growth":personality_growth.duplicate(true)}


func from_dict(data: Dictionary) -> void:
	var arcs: Variant = data.get("arc_states", {})
	var growth: Variant = data.get("personality_growth", {})
	arc_states = arcs.duplicate(true) if arcs is Dictionary else {}
	personality_growth = growth.duplicate(true) if growth is Dictionary else {}


func _load_chapters() -> void:
	if not FileAccess.file_exists(DATA_PATH):
		push_error("Missing companion quest chain data: " + DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	var chapter_list: Variant = parsed
	if parsed is Dictionary:
		chapter_list = parsed.get("chapters", [])
	if not (chapter_list is Array):
		push_error("Invalid companion quest chain JSON: expected an array or a dictionary with a chapters array.")
		return
	for chapter_value in chapter_list:
		if not (chapter_value is Dictionary):
			continue
		var chapter: Dictionary = chapter_value
		var chapter_id := String(chapter.get("id", ""))
		if not chapter_id.is_empty():
			chapters[chapter_id] = chapter.duplicate(true)
	_load_prerequisite_quests()


func _load_prerequisite_quests() -> void:
	if not FileAccess.file_exists(PREREQUISITE_DATA_PATH):
		push_error("Missing companion prerequisite quest data: " + PREREQUISITE_DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PREREQUISITE_DATA_PATH))
	var quest_list: Variant = parsed
	if parsed is Dictionary:
		quest_list = parsed.get("quests", [])
	if not (quest_list is Array):
		push_error("Invalid companion prerequisite quest JSON: expected an array or a dictionary with a quests array.")
		return
	for quest_value in quest_list:
		if not (quest_value is Dictionary):
			continue
		var quest: Dictionary = quest_value
		var quest_id := String(quest.get("id", ""))
		if not quest_id.is_empty():
			prerequisite_quests[quest_id] = quest.duplicate(true)


func _resolve_companion_decision(chapter_id: String, arc_state: Dictionary) -> String:
	match chapter_id:
		"aldric_weight_of_command":
			return "shared_command" if float(arc_state.get("sharedBurden", 0.0)) >= 0.0 else "take_every_burden"
		"mirabel_borrowed_voice":
			return "limited_testimony" if float(arc_state.get("restraint", 0.0)) >= 0.0 else "full_reconstruction"
		"mirabel_place_for_dangerous_books":
			var rootedness := float(arc_state.get("rootedness", 0.0))
			return "accept_curatorship" if rootedness >= 30.0 else ("shared_archive" if rootedness >= 0.0 or float(arc_state.get("restraint", 0.0)) >= 15.0 else "keep_wandering")
		"fenn_fire_in_understory":
			return "mosaic_burn" if float(arc_state.get("stewardship", 0.0)) >= 5.0 and float(arc_state.get("independence", 0.0)) >= 0.0 else "hand_clear"
		"fenn_groves_answer":
			var independence := float(arc_state.get("independence", 0.0))
			return "changed_charter" if independence >= 20.0 else ("return_traditional" if independence <= -20.0 else "remain_outside")
		"reyna_shared_watch":
			var interdependence := float(arc_state.get("interdependence", 0.0))
			return "joint_watch" if interdependence >= 10.0 and float(arc_state.get("institutionalTrust", 0.0)) >= 0.0 else ("private_network" if interdependence >= 0.0 else "reyna_centre")
		"reyna_rangers_writ":
			var institutional_trust := float(arc_state.get("institutionalTrust", 0.0))
			var interdependence := float(arc_state.get("interdependence", 0.0))
			return "distributed_charter" if institutional_trust >= 20.0 and interdependence >= 20.0 else ("take_writ" if institutional_trust >= 20.0 else ("distributed_charter" if institutional_trust >= 0.0 and interdependence >= 10.0 else "reject_writ"))
		"alden_missing_sixth":
			return "return_and_name" if float(arc_state.get("particularity", 0.0)) >= 10.0 else ("pursue_network" if float(arc_state.get("engagement", 0.0)) >= 10.0 else "close_record")
		"alden_rule_for_living":
			var engagement := float(arc_state.get("engagement", 0.0))
			var particularity := float(arc_state.get("particularity", 0.0))
			return "take_office" if engagement >= 25.0 and particularity >= 10.0 else ("rotating_ministry" if engagement >= 5.0 or particularity >= 15.0 else "return_contemplation")
	return ""


