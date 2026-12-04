extends SceneTree

const DIALOGUE := preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const MERCHANTS := preload("res://scripts/simulation/campaign_merchant_service.gd")


func _initialize() -> void:
	_test_rejected_standing()
	_test_low_standing_and_rogue_recognition()
	_test_trade_and_member_stock()
	print("Del Ashworth dialogue tests passed.")
	quit(0)


func _simulation(standing: float, rogue_level: int = 0) -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.class_levels["rogue"] = rogue_level
	simulation.register_character(player)
	simulation.campaign_journal.seed_faction_reputation("thieves_guild", standing, 0.0)
	return simulation


func _test_rejected_standing() -> void:
	var simulation := _simulation(-1.0)
	var dialogue := DIALOGUE.dialogue_for_npc(simulation, "del_ashworth_human_male")
	assert(String(dialogue.get("speaker", "")) == "Del Ashworth")
	assert(String(dialogue.get("text", "")).contains("Corvin's word"))
	assert(dialogue.get("choices", []).size() == 1)
	assert(String(dialogue.choices[0].get("id", "")) == "conversation_end")
	simulation.free()


func _test_low_standing_and_rogue_recognition() -> void:
	var untrained := _simulation(10.0)
	var guarded := DIALOGUE.dialogue_for_npc(untrained, "del_ashworth")
	assert(String(guarded.get("text", "")).contains("Whatever you're after"))
	untrained.free()

	var recognised := _simulation(10.0, 3)
	var recognised_dialogue := DIALOGUE.dialogue_for_npc(recognised, "del_ashworth")
	assert(String(recognised_dialogue.get("text", "")).contains("spent real time in this trade"))
	recognised.free()


func _test_trade_and_member_stock() -> void:
	var trusted := _simulation(20.0)
	var dialogue := DIALOGUE.dialogue_for_npc(trusted, "thieves_guild_fence")
	assert(String(dialogue.get("text", "")).contains("Keep your voice down"))
	var choices: Array = dialogue.get("choices", [])
	assert(choices.size() == 3)
	assert(String(choices[1].get("id", "")) == "del_ashworth_sunken_cache_offer")
	var opened := DIALOGUE.resolve_choice(trusted, {"id": "del_ashworth_open_shop"})
	assert(bool(opened.get("handled", false)) and bool(opened.get("open_merchant", false)))
	assert(String(opened.get("merchant_id", "")) == "del_ashworth")
	assert(MERCHANTS.stock_for("del_ashworth").size() == 3)
	trusted.free()

	var branch_member := _simulation(50.0, 3)
	var branch_dialogue := DIALOGUE.dialogue_for_npc(branch_member, "del_ashworth_human_male")
	assert(String(branch_dialogue.get("text", "")).contains("Keep your voice down"))
	var branch_opened := DIALOGUE.resolve_choice(branch_member, {"id": "del_ashworth_open_shop"})
	assert(String(branch_opened.get("merchant_id", "")) == "del_ashworth")
	assert(MERCHANTS.stock_for("del_ashworth").size() == 3, "Outlying fences retain ordinary stock at member standing.")
	branch_member.free()

	var capital_member := _simulation(50.0, 3)
	var capital_dialogue := DIALOGUE.dialogue_for_npc(capital_member, "tessa_nightshade")
	assert(String(capital_dialogue.get("speaker", "")) == "Tessa Nightshade")
	assert(String(capital_dialogue.get("text", "")).contains("Corvin vouches for you now"))
	var capital_opened := DIALOGUE.resolve_choice(capital_member, {"id": "tessa_fence_open_shop"})
	assert(String(capital_opened.get("merchant_id", "")) == "tessa_nightshade_member")
	assert(MERCHANTS.stock_for("tessa_nightshade_member").size() == 5)
	capital_member.free()
