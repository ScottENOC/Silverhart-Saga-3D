extends SceneTree

const DIALOGUE := preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const MERCHANTS := preload("res://scripts/simulation/campaign_merchant_service.gd")

func _initialize() -> void:
	var simulation := WorldSimulation.new()
	simulation.campaign_journal.adjust_faction_reputation("orc_raiders", 19.0, 0.0, "test")
	var locked := DIALOGUE.dialogue_for_npc(simulation, "kesh")
	if String(locked.get("speaker", "")) != "Kesh":
		_fail("Kesh's locked dialogue must retain his source identity.")
		return
	if String(locked.get("text", "")) != "Nothing for you here, human.":
		_fail("Kesh must refuse trade below 20 orc reputation.")
		return
	var locked_choice := DIALOGUE.resolve_choice(simulation, {"id":"kesh_open_shop"})
	if bool(locked_choice.get("open_merchant", false)) or bool(locked_choice.get("ok", true)):
		_fail("A forged/stale shop choice must not bypass the reputation gate.")
		return

	simulation.campaign_journal.adjust_faction_reputation("orc_raiders", 1.0, 0.0, "test")
	var trusted := DIALOGUE.dialogue_for_npc(simulation, "kesh")
	if String(trusted.get("text", "")) != "Coin's coin. What do you need?":
		_fail("Kesh must offer trade at exactly 20 orc reputation.")
		return
	var choices: Array = trusted.get("choices", [])
	if choices.size() != 2 or String(choices[0].get("id", "")) != "kesh_open_shop":
		_fail("Kesh must offer the source shop option and a polite exit.")
		return
	var opened := DIALOGUE.resolve_choice(simulation, choices[0])
	if not bool(opened.get("handled", false)) or not bool(opened.get("open_merchant", false)) or String(opened.get("merchant_id", "")) != "kesh":
		_fail("Kesh's shop choice must route through the shared merchant UI.")
		return

	var expected := ["axe", "spear", "club", "medium_armor", "wooden_shield", "torch", "potion_health"]
	var actual: Array[String] = []
	for stock_item in MERCHANTS.stock_for("kesh"):
		actual.append(String(stock_item.get("item_id", "")))
	if actual != expected:
		_fail("Kesh's stock must match the seven source-authored items; got %s." % actual)
		return
	print("Kesh trader dialogue and merchant route tests passed.")
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
