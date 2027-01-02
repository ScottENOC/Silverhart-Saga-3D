extends SceneTree

const DIALOGUE := preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")

const RESIDENTS := {
	"emberlode_assayer": "Mara Quill",
	"emberlode_toolsmith": "Hobb Fen",
	"emberlode_supply_keeper": "Dorrin Slate",
	"emberlode_alewife": "Tansy Pike",
	"emberlode_shrine_keeper": "Sister Anwen",
	"emberlode_jory": "Jory Kest",
	"emberlode_elka": "Elka Marrow",
	"emberlode_perrin": "Perrin Doss",
	"emberlode_nessa": "Nessa Vane",
	"emberlode_cal": "Cal Wren"
}


func _initialize() -> void:
	var simulation := WorldSimulation.new()
	var failures: Array[String] = []
	for npc_id in RESIDENTS:
		var dialogue: Dictionary = DIALOGUE.dialogue_for_npc(simulation, npc_id)
		if String(dialogue.get("speaker", "")) != String(RESIDENTS[npc_id]):
			failures.append("%s returned the wrong speaker" % npc_id)
			continue
		if String(dialogue.get("text", "")).is_empty():
			failures.append("%s has no authored opening line" % npc_id)
		var choices: Array = dialogue.get("choices", [])
		if choices.size() < 2:
			failures.append("%s is missing its conversation choices" % npc_id)
			continue
		for choice_value in choices:
			var choice: Dictionary = choice_value
			var choice_id := String(choice.get("id", ""))
			if choice_id == "conversation_end":
				continue
			var resolved: Dictionary = DIALOGUE.resolve_choice(simulation, choice)
			if choice_id == "emberlode_anwen_pray":
				if String(resolved.get("status_message", "")) != "You stand quietly before the memorial beam." or not bool(resolved.get("close", false)):
					failures.append("Sister Anwen's memorial action should be a one-shot status message")
				continue
			if not bool(resolved.get("handled", false)) or not bool(resolved.get("ok", false)):
				failures.append("%s choice %s did not resolve" % [npc_id, choice_id])
				continue
			var follow_up: Dictionary = resolved.get("dialogue", {})
			if String(follow_up.get("speaker", "")) != String(RESIDENTS[npc_id]) or String(follow_up.get("text", "")).is_empty():
				failures.append("%s choice %s did not return its authored reply" % [npc_id, choice_id])
	var mara := DIALOGUE.dialogue_for_npc(simulation, "emberlode_assayer")
	if not String(mara.get("text", "")).begins_with("Every cart gets weighed"):
		failures.append("Mara should use her normal opening before the mine is raided")
	if String(mara.choices[1].get("text", "")) != "Bad. Ore is easy to dig and hard to sell when teamsters think the road eats wagons.":
		failures.append("Mara should describe the threatened road before the goblin quest is resolved")
	var cal := DIALOGUE.dialogue_for_npc(simulation, "emberlode_cal")
	if not String(cal.get("text", "")).begins_with("My cart's ready"):
		failures.append("Cal should be waiting for the road to clear while the goblin threat is unresolved")
	simulation.campaign_journal.quests["goblin_threat"] = {"status": "completed", "decisions": {"resolution": "goblin_diplomacy"}}
	mara = DIALOGUE.dialogue_for_npc(simulation, "emberlode_assayer")
	if not String(mara.choices[1].get("text", "")).begins_with("Moving again"):
		failures.append("Mara should reflect the reopened road after diplomacy")
	cal = DIALOGUE.dialogue_for_npc(simulation, "emberlode_cal")
	if not String(cal.get("text", "")).begins_with("First wagon went through"):
		failures.append("Cal should celebrate the first safe wagon after the threat is resolved")
	simulation.campaign_journal.world_flags["emberlode_raided"] = true
	var dorrin := DIALOGUE.dialogue_for_npc(simulation, "emberlode_supply_keeper")
	if not String(dorrin.get("text", "")).begins_with("Inventory says I have eleven coils"):
		failures.append("Dorrin should reflect the goblin raid when the world flag is set")
	mara = DIALOGUE.dialogue_for_npc(simulation, "emberlode_assayer")
	if not String(mara.get("text", "")).begins_with("They took the stamped bars"):
		failures.append("Mara should reflect the goblin raid")
	if not failures.is_empty():
		for failure in failures:
			push_error(failure)
		simulation.free()
		quit(1)
		return
	print("Emberlode resident dialogue tests passed.")
	simulation.free()
	quit(0)
