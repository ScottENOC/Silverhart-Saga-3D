extends SceneTree

const DIALOGUE := preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const SKILL_PROGRESSION := preload("res://scripts/simulation/skill_progression.gd")


func _initialize() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.level = 3
	player.gold = 500
	player.attributes = {"strength": 2}
	player.skills = {"health": 1}
	player.free_skill_ranks = {"health": 1}
	SKILL_PROGRESSION.initialise(player)
	var purchase := SKILL_PROGRESSION.purchase(player, "iron_grip")
	if not bool(purchase.get("ok", false)):
		push_error("Old Hessa test fixture could not purchase a paid skill rank.")
		simulation.free()
		quit(1)
		return
	simulation.register_character(player)

	var dialogue := DIALOGUE.dialogue_for_npc(simulation, "old_hessa_dwarf_female")
	var choices: Array = dialogue.get("choices", [])
	if String(dialogue.get("speaker", "")) != "Old Hessa" or choices.size() != 2:
		push_error("Old Hessa must expose her source-backed retraining conversation.")
		simulation.free()
		quit(1)
		return
	if String(choices[0].get("id", "")) != "old_hessa_retrain" or not String(choices[0].get("label", "")).contains("125g"):
		push_error("Old Hessa's offer must use the source cost of 50 + level * 25.")
		simulation.free()
		quit(1)
		return

	var result := DIALOGUE.resolve_choice(simulation, choices[0])
	if not bool(result.get("ok", false)) or not bool(result.get("close", false)):
		push_error("Accepting Old Hessa's offer should complete the retraining transaction.")
		simulation.free()
		quit(1)
		return
	if player.gold != 375:
		push_error("Old Hessa must deduct the exact level-scaled gold cost.")
		simulation.free()
		quit(1)
		return
	if int(player.attributes.get("strength", 0)) != 2 or player.skills.has("iron_grip"):
		push_error("Old Hessa must refund paid points and remove the paid rank.")
		simulation.free()
		quit(1)
		return
	if int(player.skills.get("health", 0)) != 1:
		push_error("Old Hessa must preserve the player's free Health rank.")
		simulation.free()
		quit(1)
		return

	var poor_simulation := WorldSimulation.new()
	var poor_player := CharacterState.new("player", "Poor Player")
	poor_player.level = 2
	poor_player.gold = 0
	poor_player.attributes = {"strength": 1}
	SKILL_PROGRESSION.initialise(poor_player)
	SKILL_PROGRESSION.purchase(poor_player, "iron_grip")
	poor_simulation.register_character(poor_player)
	var poor_result := DIALOGUE.resolve_choice(poor_simulation, {"id": "old_hessa_retrain"})
	if bool(poor_result.get("ok", true)) or poor_player.gold != 0:
		push_error("Old Hessa must reject an unaffordable respec without charging gold.")
		simulation.free()
		poor_simulation.free()
		quit(1)
		return
	if int(poor_player.skills.get("iron_grip", 0)) != 1 or int(poor_player.attributes.get("strength", 0)) != 0:
		push_error("An unaffordable retraining offer must leave skill ranks and points unchanged.")
		simulation.free()
		poor_simulation.free()
		quit(1)
		return

	print("Old Hessa retraining tests passed.")
	simulation.free()
	poor_simulation.free()
	quit(0)
