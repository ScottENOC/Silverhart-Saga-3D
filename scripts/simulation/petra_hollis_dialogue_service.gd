class_name PetraHollisDialogueService
extends RefCounted
## Composes Petra's existing Toll-Taker conversation with her Ashveil topic
## and Wren's parents investigation. The scene adapter receives one shared
## dialogue; individual quest/encounter rules stay in their own services.

const WREN_PARENTS_DIALOGUE = preload("res://scripts/simulation/wren_parents_investigation_quest_dialogue_service.gd")
const TOLL_TAKER_CONTENT = preload("res://scripts/simulation/toll_taker_quest_content.gd")
const TOLL_TAKER_ENCOUNTER = preload("res://scripts/simulation/toll_taker_quest_encounter.gd")
const MILLBROOK_DRAGON_CONTENT = preload("res://scripts/simulation/millbrook_dragon_quest_content.gd")


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	if npc_id.to_lower() not in ["petra_hollis", "petra_hollis_human_female", "millbrook_petra_hollis"]:
		return {}
	var greeting := TOLL_TAKER_CONTENT.greeting(simulation.campaign_journal, TOLL_TAKER_ENCOUNTER.is_alive(simulation))
	if not bool(greeting.get("ok", false)):
		return {}
	return _merge_topics(greeting, simulation, npc_id)


static func resolve_choice(simulation: WorldSimulation, choice: Dictionary, ogre_alive: bool = true) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	if choice_id.begins_with("toll_ogre_"):
		var player := simulation.get_character(simulation.player_character_id)
		var result := TOLL_TAKER_CONTENT.resolve_choice(simulation.campaign_journal, player, choice_id, ogre_alive)
		if not bool(result.get("ok", false)):
			result["handled"] = true
			return result
		result["handled"] = true
		var follow_up: Dictionary = result.get("dialogue", {})
		if not follow_up.is_empty():
			result["dialogue"] = _merge_topics(follow_up, simulation, "petra_hollis")
		return result
	if choice_id == "millbrook_dragon_topic":
		var dragon_dialogue := MILLBROOK_DRAGON_CONTENT.dialogue_for_npc(simulation, "petra_hollis")
		if dragon_dialogue.is_empty():
			return {"handled": true, "ok": false, "reason": "dragon_quest_dialogue_unavailable"}
		return {"handled": true, "ok": true, "dialogue": dragon_dialogue}
	if choice_id.begins_with("millbrook_dragon_"):
		return MILLBROOK_DRAGON_CONTENT.resolve_choice(simulation, choice_id)
	if choice_id.begins_with("wren_parents_"):
		return WREN_PARENTS_DIALOGUE.resolve_dialogue_choice(simulation, choice)
	if choice_id == "conversation_end":
		return {"handled": true, "ok": true, "close": true}
	return {"handled": false}


static func _merge_topics(base_dialogue: Dictionary, simulation: WorldSimulation, npc_id: String) -> Dictionary:
	var dialogue := base_dialogue.duplicate(true)
	var choices: Array = dialogue.get("choices", []).duplicate(true)
	var topic_choices: Array[Dictionary] = [
		{"id": "millbrook_dragon_topic", "label": "Ask about Ashveil.", "text": ""}
	]
	var parents_dialogue := WREN_PARENTS_DIALOGUE.dialogue_for_npc(simulation, npc_id)
	for choice_value in parents_dialogue.get("choices", []):
		var parent_choice: Dictionary = choice_value
		if String(parent_choice.get("id", "")) != "conversation_end":
			topic_choices.append(parent_choice.duplicate(true))
	for topic_choice in topic_choices:
		var topic_id := String(topic_choice.get("id", ""))
		var exists := false
		for existing_value in choices:
			if String(existing_value.get("id", "")) == topic_id:
				exists = true
				break
		if not exists:
			var end_index := choices.size()
			for index in range(choices.size()):
				if String(choices[index].get("id", "")) == "conversation_end":
					end_index = index
					break
			choices.insert(end_index, topic_choice)
	dialogue["choices"] = choices
	return dialogue
