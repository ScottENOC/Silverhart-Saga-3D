class_name FennLivingBoundaryQuestDialogueService
extends RefCounted
## Live dialogue and actor-consultation adapter for Fenn's source-authored first
## post-recruitment quest. Quest state and outcomes remain in CompanionQuestChainState.

const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const DECISION_ANTICIPATION := preload("res://scripts/simulation/companion_decision_anticipation_service.gd")
const QUEST_ID := "fenn_living_boundary"
const COMPANION_ID := "fenn_oakheart"
const COMPANION_NAME := "Fenn Oakheart"


static func dialogue_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or _canonical_companion_id(companion_id) != COMPANION_ID:
		return {}
	if not simulation.is_party_member(companion_id) and not simulation.is_party_member("companion_" + COMPANION_ID):
		return {}
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var definition := chain.prerequisite_for(QUEST_ID)
	if definition.is_empty():
		return {}
	var quest_state := simulation.campaign_journal.quest_state(QUEST_ID)
	var status := String(quest_state.get("status", ""))
	if status == "completed":
		return {}
	if status.is_empty():
		return {
			"body": String(definition.get("opening", "")),
			"choices": [{
				"id": "fenn_living_boundary_start",
				"label": "Let's hear what both the farm and the grove stand to lose."
			}]
		}
	var clues: Dictionary = quest_state.get("clues", {})
	var clue_definitions: Dictionary = definition.get("clues", {})
	var found_labels := PackedStringArray()
	for clue_id_value in clues.keys():
		var clue_id := String(clue_id_value)
		var clue: Dictionary = clue_definitions.get(clue_id, {})
		found_labels.append(String(clue.get("label", clue_id)))
	var body := "The changed watercourse is no longer just Fenn's observation. "
	if found_labels.is_empty():
		body += "You still need to hear from Old Mac and Elder Nessa."
	else:
		body += "So far, you have established: " + "; ".join(found_labels) + "."
	if not clues.has("flooded_pasture"):
		body += " Old Mac can tell you what the new water is doing to his lower pasture."
	if not clues.has("young_marsh"):
		body += " Elder Nessa can explain what the young marsh is already supporting."
	var choices: Array[Dictionary] = [{
		"id": "fenn_living_boundary_reflect",
		"label": "Talk through the competing costs with Fenn."
	}]
	var player_state := simulation.get_character(simulation.player_character_id)
	var capabilities := _party_capabilities(simulation)
	if not clues.has("old_channel") and not capabilities.is_empty():
		choices.append({
			"id": "fenn_living_boundary_find_channel",
			"label": "[Nature / Perception] Trace the old channel beneath the reeds."
		})
	if chain.can_resolve_prerequisite(QUEST_ID, simulation.campaign_journal):
		for option_value in chain.prerequisite_resolution_options(QUEST_ID, player_state):
			var option: Dictionary = option_value
			choices.append({
				"id": "fenn_living_boundary_resolve",
				"resolution_id": String(option.get("id", "")),
				"label": String(option.get("label", "Choose a resolution")),
				"available": bool(option.get("available", true)),
				"unavailable_reason": String(option.get("unavailable_reason", ""))
			})
		choices.append({"id":"fenn_living_boundary_review_menu","label":"Consider what the others may think of each choice."})
	return {"body": body, "choices": choices}


static func consult_for_actor(simulation: WorldSimulation, actor_id: String, actor_name: String = "") -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var quest_state := simulation.campaign_journal.quest_state(QUEST_ID)
	if String(quest_state.get("status", "")) != "active":
		return {}
	var actor_key := actor_id.strip_edges().to_lower()
	var name_key := actor_name.strip_edges().to_lower()
	var clue_id := ""
	if actor_key in ["old_mac", "old_mac_human_male"] or name_key == "old mac":
		clue_id = "flooded_pasture"
	elif actor_key in ["elder_nessa_wren", "elder_nessa_wren_elf_female"] or name_key == "elder nessa wren":
		clue_id = "young_marsh"
	if clue_id.is_empty():
		return {}
	var existing_clues: Dictionary = quest_state.get("clues", {})
	if existing_clues.has(clue_id):
		return {}
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var definition := chain.prerequisite_for(QUEST_ID)
	var clue: Dictionary = definition.get("clues", {}).get(clue_id, {})
	var source_name := "Old Mac" if clue_id == "flooded_pasture" else "Elder Nessa Wren"
	var result := chain.add_prerequisite_clue(
		QUEST_ID,
		clue_id,
		source_name,
		simulation.campaign_journal,
		simulation.clock.world_seconds
	)
	if not bool(result.get("ok", false)):
		return {}
	return {
		"ok": true,
		"actor": source_name,
		"text": String(clue.get("dialogue", clue.get("text", ""))),
		"prompt": String(clue.get("response", "I'll keep that in mind.")),
		"clue_id": clue_id
	}


static func resolve_dialogue_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	if not choice_id.begins_with("fenn_living_boundary_"):
		return {"handled": false}
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	if choice_id == "fenn_living_boundary_start":
		var party_ids: Array[String] = []
		for member_id in simulation.get_party_member_ids():
			party_ids.append(String(member_id))
		var started := chain.start_prerequisite(
			QUEST_ID,
			simulation.campaign_journal,
			party_ids,
			relationships,
			simulation.clock.world_seconds
		)
		if not bool(started.get("ok", false)):
			return _choice_failure("Fenn Oakheart", "We cannot take that on just now: %s." % String(started.get("reason", "unknown reason")).replace("_", " "))
		return {
			"handled": true,
			"ok": true,
			"action": "show_companion_dialogue",
			"companion_id": COMPANION_ID
		}
	if choice_id == "fenn_living_boundary_reflect":
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": COMPANION_NAME,
				"text": "Fenn rubs a thumb over a leaf stem. “Maybe we shouldn't interfere. But Mac's sheep are nature too, if we're being honest, and so is the old man trying to keep them fed. I'd rather know the cost before pretending doing nothing has none.”",
				"choices": [{"id": "continue", "label": "Fair. Let's hear both sides.", "text": ""}]
			}
		}
	if choice_id == "fenn_living_boundary_find_channel":
		var capabilities := _party_capabilities(simulation)
		if capabilities.is_empty():
			return _choice_failure(COMPANION_NAME, "We cannot read the old channel without Nature or Perception training.")
		var clue_result := chain.add_prerequisite_clue(
			QUEST_ID,
			"old_channel",
			"Nature" if capabilities.has("nature") else "Keen Perception",
			simulation.campaign_journal,
			simulation.clock.world_seconds,
			capabilities
		)
		if not bool(clue_result.get("ok", false)):
			return _choice_failure(COMPANION_NAME, "The old channel is not clear enough to read just now.")
		var definition := chain.prerequisite_for(QUEST_ID)
		var clue: Dictionary = definition.get("clues", {}).get("old_channel", {})
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": COMPANION_NAME,
				"text": String(clue.get("dialogue", "The old channel is still visible beneath the reeds.")),
				"choices": [{"id": "continue", "label": "Keep that option in mind.", "text": ""}]
			}
		}
	if choice_id == "fenn_living_boundary_review_menu":
		var outcomes := ["preserve_marsh","drain_marsh","managed_spillway","compensate_preserve"]
		return {"handled":true,"ok":true,"dialogue":DECISION_ANTICIPATION.decision_review_menu(simulation, QUEST_ID, outcomes, "fenn_living_boundary_review:", "fenn_living_boundary_review_back")}
	if choice_id.begins_with("fenn_living_boundary_review:"):
		var outcome := choice_id.trim_prefix("fenn_living_boundary_review:")
		return {"handled":true,"ok":true,"dialogue":DECISION_ANTICIPATION.decision_review(simulation, QUEST_ID, outcome, "fenn_living_boundary_review_back")}
	if choice_id == "fenn_living_boundary_review_back":
		var current := dialogue_for_companion(simulation, COMPANION_ID)
		return {"handled":true,"ok":true,"dialogue":{"speaker":COMPANION_NAME,"text":String(current.get("body","")),"choices":current.get("choices",[])}}
	if choice_id == "fenn_living_boundary_resolve":
		var resolution_id := String(choice.get("resolution_id", ""))
		var player := simulation.get_character(simulation.player_character_id)
		var result := chain.resolve_prerequisite(
			QUEST_ID,
			resolution_id,
			simulation.campaign_journal,
			relationships,
			simulation.clock.world_seconds,
			player
		)
		if not bool(result.get("ok", false)):
			return _choice_failure(COMPANION_NAME, "We cannot settle the boundary that way: %s." % String(result.get("reason", "unknown reason")).replace("_", " "))
		var reward_text := String(result.get("line", "The decision is made."))
		reward_text += "\n\nQuest complete: The Living Boundary."
		var xp_reward := int(result.get("xp_reward", 0))
		if player != null and xp_reward > 0:
			player.experience += xp_reward
			reward_text += " %d XP gained." % xp_reward
		return {
			"handled": true,
			"ok": true,
			"quest_completed": true,
			"dialogue": {
				"speaker": COMPANION_NAME,
				"text": reward_text,
				"choices": [{"id": "continue", "label": "Continue.", "text": ""}]
			}
		}
	return {"handled": true, "ok": false, "reason": "unknown_fenn_living_boundary_choice"}


static func _party_capabilities(simulation: WorldSimulation) -> Array[String]:
	var capabilities: Array[String] = []
	if simulation == null:
		return capabilities
	var has_nature := false
	var has_perception := false
	var member_ids: Array[String] = simulation.get_party_member_ids()
	if not member_ids.has(simulation.player_character_id):
		member_ids.append(simulation.player_character_id)
	for member_id in member_ids:
		var member_state := simulation.get_character(String(member_id))
		if member_state == null:
			continue
		var skills: Dictionary = member_state.skills
		for skill_id in ["knowledge_nature", "druid_knowledge_nature", "elf_knowledge_nature"]:
			if int(skills.get(skill_id, 0)) > 0:
				has_nature = true
				break
		if int(skills.get("keen_perception", 0)) > 0:
			has_perception = true
	if has_nature:
		capabilities.append("nature")
	if has_perception:
		capabilities.append("perception")
	return capabilities


static func _canonical_companion_id(character_id: String) -> String:
	return character_id.trim_prefix("companion_")


static func _choice_failure(speaker: String, message: String) -> Dictionary:
	return {
		"handled": true,
		"ok": false,
		"dialogue": {
			"speaker": speaker,
			"text": message,
			"choices": [{"id": "continue", "label": "Continue.", "text": ""}]
		}
	}
