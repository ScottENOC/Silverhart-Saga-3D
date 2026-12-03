extends SceneTree

const DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const GOBLIN_CONTENT = preload("res://scripts/simulation/goblin_threat_campaign_content.gd")
const MERCHANT_SERVICE = preload("res://scripts/simulation/campaign_merchant_service.gd")

var failures: int = 0


func _initialize() -> void:
	var simulation := WorldSimulation.new()
	var journal := simulation.campaign_journal

	var blocked_grondle := DIALOGUE.dialogue_for_npc(simulation, "grondle")
	_check(String(blocked_grondle.get("speaker", "")) == "Grondle", "Grondle must have a shared local NPC dialogue route")
	var blocked_grondle_dialogue_id := DIALOGUE.dialogue_for_npc(simulation, "goblin_trader")
	_check(String(blocked_grondle_dialogue_id.get("speaker", "")) == "Grondle", "Grondle's source dialogue ID must reach the same trader route")
	_check(blocked_grondle.get("choices", []).size() == 1 and String(blocked_grondle.get("choices", [])[0].get("id", "")) == "grondle_leave", "Grondle must refuse trade before the goblin alliance")

	var registered := journal.register_quest_definition(GOBLIN_CONTENT.quest_definition())
	_check(bool(registered.get("ok", false)), "Goblin threat quest definition must register for trader gate test")
	var started := journal.start_quest(GOBLIN_CONTENT.QUEST_ID)
	_check(bool(started.get("ok", false)), "Goblin threat quest must start")
	var decision := journal.record_decision(GOBLIN_CONTENT.QUEST_ID, "resolution", "goblin_alliance")
	_check(bool(decision.get("ok", false)), "Goblin alliance resolution must record")
	journal.set_objective_progress(GOBLIN_CONTENT.QUEST_ID, "resolved", 1.0)
	journal.complete_quest(GOBLIN_CONTENT.QUEST_ID)

	var allied_grondle := DIALOGUE.dialogue_for_npc(simulation, "grondle")
	var grondle_choices: Array = allied_grondle.get("choices", [])
	_check(String(allied_grondle.get("text", "")) == "Ha! Ally's coin spends same as anyone's. Look, take, pay.", "Grondle must use the source alliance greeting")
	_check(grondle_choices.size() == 2 and String(grondle_choices[0].get("id", "")) == "grondle_trade", "Allied Grondle must offer his source trader choice")
	var grondle_open := DIALOGUE.resolve_choice(simulation, grondle_choices[0])
	_check(bool(grondle_open.get("handled", false)) and bool(grondle_open.get("open_merchant", false)) and String(grondle_open.get("merchant_id", "")) == "goblin_trader", "Grondle's trade choice must open the shared goblin merchant")

	var goblin_stock := MERCHANT_SERVICE.stock_for("goblin_trader")
	_check(_stock_ids(goblin_stock) == ["club", "axe", "spear", "light_armor", "wooden_shield", "potion_health"], "Grondle must retain the source goblin trader stock")

	var blocked_kesh := DIALOGUE.dialogue_for_npc(simulation, "kesh")
	_check(String(blocked_kesh.get("text", "")) == "Nothing for you here, human.", "Kesh must reject untrusted visitors")
	var blocked_kesh_dialogue_id := DIALOGUE.dialogue_for_npc(simulation, "orc_trader")
	_check(String(blocked_kesh_dialogue_id.get("text", "")) == "Nothing for you here, human.", "Kesh's source dialogue ID must reach the reputation-gated trader route")
	_check(blocked_kesh.get("choices", []).size() == 1 and String(blocked_kesh.get("choices", [])[0].get("id", "")) == "kesh_leave", "Untrusted Kesh must not expose the shop choice")

	journal.adjust_faction_reputation("orc_raiders", 20.0, 0.0, "test_orc_trader_access")
	var trusted_kesh := DIALOGUE.dialogue_for_npc(simulation, "kesh")
	var kesh_choices: Array = trusted_kesh.get("choices", [])
	_check(String(trusted_kesh.get("text", "")) == "Coin's coin. What do you need?", "Trusted Kesh must use the source trader greeting")
	_check(kesh_choices.size() == 2 and String(kesh_choices[0].get("id", "")) == "kesh_open_shop", "Trusted Kesh must expose the shop choice")
	var kesh_open := DIALOGUE.resolve_choice(simulation, kesh_choices[0])
	_check(bool(kesh_open.get("handled", false)) and bool(kesh_open.get("open_merchant", false)) and String(kesh_open.get("merchant_id", "")) == "orc_trader", "Kesh's trade choice must open the shared orc merchant")

	var orc_stock := MERCHANT_SERVICE.stock_for("orc_trader")
	_check(_stock_ids(orc_stock) == ["axe", "spear", "club", "medium_armor", "wooden_shield", "torch", "potion_health"], "Kesh must retain the source orc trader stock")

	if failures > 0:
		quit(1)
		return
	print("Greenskin trader dialogue route tests passed.")
	quit(0)


func _stock_ids(stock: Array[Dictionary]) -> Array[String]:
	var result: Array[String] = []
	for item in stock:
		result.append(String(item.get("item_id", "")))
	return result


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
