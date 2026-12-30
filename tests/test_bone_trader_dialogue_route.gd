extends SceneTree

const DIALOGUE := preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")


func _initialize() -> void:
	var simulation := WorldSimulation.new()
	var dialogue := DIALOGUE.dialogue_for_npc(simulation, "bone_trader")
	if String(dialogue.get("speaker", "")) != "The Bone Trader":
		push_error("Bone Trader dialogue route must preserve the source speaker.")
		simulation.free()
		quit(1)
		return
	var choices: Array = dialogue.get("choices", [])
	if choices.size() != 2 or String(choices[0].get("id", "")) != "bone_trader_open_shop":
		push_error("Bone Trader dialogue must offer the source shop choice and a polite exit.")
		simulation.free()
		quit(1)
		return
	var result := DIALOGUE.resolve_choice(simulation, choices[0])
	if not bool(result.get("handled", false)) or not bool(result.get("open_merchant", false)) or String(result.get("merchant_id", "")) != "bone_trader":
		push_error("The Bone Trader shop choice must route into the shared merchant UI.")
		simulation.free()
		quit(1)
		return
	print("Bone Trader dialogue route tests passed.")
	simulation.free()
	quit(0)
