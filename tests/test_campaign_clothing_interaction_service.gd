extends SceneTree

const CLOTHING_INTERACTION := preload("res://scripts/simulation/campaign_clothing_interaction_service.gd")


func _initialize() -> void:
	var greeting := CLOTHING_INTERACTION.greeting_for_character("mirelle_sondhe")
	if not bool(greeting.get("ok", false)):
		push_error("Mirelle Sondhe must expose the authored tailor conversation.")
		quit(1)
		return
	if String(greeting.get("speaker", "")) != "Mirelle Sondhe":
		push_error("The tailor greeting must preserve the clothier's authored identity.")
		quit(1)
		return
	var choices: Array = greeting.get("choices", [])
	if choices.size() != 2 or not CLOTHING_INTERACTION.handles_choice(String(choices[0].get("id", ""))) or not bool(choices[0].get("ends_conversation", false)) or not bool(choices[1].get("ends_conversation", false)):
		push_error("The tailor conversation must expose a commission action and leave option that both close the dialogue.")
		quit(1)
		return
	if CLOTHING_INTERACTION.handles_choice("continue") or not CLOTHING_INTERACTION.greeting_for_character("perrin_vance").is_empty():
		push_error("Non-tailor NPCs and ordinary dialogue choices must not open tailoring.")
		quit(1)
		return
	var placement_data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/campaign2_settlement_layouts.json"))
	var mirelle_placed := false
	if placement_data is Dictionary:
		for settlement_value in placement_data.get("settlements", []):
			if String(settlement_value.get("id", "")) != "silverhart":
				continue
			for npc_value in settlement_value.get("npcs", []):
				if String(npc_value.get("id", "")) == "mirelle_sondhe" and String(npc_value.get("dialogue_id", "")) == "silverhart_clothier":
					mirelle_placed = true
	if not mirelle_placed:
		push_error("Mirelle Sondhe must remain an authored, interactable NPC in Silverhart.")
		quit(1)
		return
	print("Campaign clothing interaction service tests passed.")
	quit(0)
