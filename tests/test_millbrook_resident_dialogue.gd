extends SceneTree

const DIALOGUE := preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")

const RESIDENTS := {
	"millbrook_innkeeper": "Edda Crowl",
	"millbrook_smith": "Bran Tallow",
	"millbrook_chapel_keeper": "Brother Cale",
	"millbrook_storehouse": "Marda Pell",
	"millbrook_iven": "Iven Noll",
	"millbrook_rilla": "Rilla Noll",
	"millbrook_tom": "Tom Ewer",
	"millbrook_mae": "Mae Ewer",
	"millbrook_elsin": "Elsin Ward",
	"millbrook_pate": "Pate Durn",
	"millbrook_sella": "Sella Durn",
	"millbrook_nim": "Nim Orrel"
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
			if not bool(resolved.get("handled", false)) or not bool(resolved.get("ok", false)):
				failures.append("%s choice %s did not resolve" % [npc_id, choice_id])
				continue
			var follow_up: Dictionary = resolved.get("dialogue", {})
			if String(follow_up.get("speaker", "")) != String(RESIDENTS[npc_id]) or String(follow_up.get("text", "")).is_empty():
				failures.append("%s choice %s did not return its authored reply" % [npc_id, choice_id])
	var bran := DIALOGUE.dialogue_for_npc(simulation, "millbrook_smith")
	if String(bran.choices[1].get("text", "")) != "Hunters tell stories. Smiths charge them for repairing whatever the story broke.":
		failures.append("Bran's hills response should use the pre-dragon-hunt line before that quest is started")
	simulation.campaign_journal.quests["dragon_hunt"] = {"status": "active"}
	bran = DIALOGUE.dialogue_for_npc(simulation, "millbrook_smith")
	if String(bran.choices[1].get("text", "")) != "Ask the hunters. I'm done laughing at scorch marks since people started finding them where no campfire was.":
		failures.append("Bran's hills response should change once Dragon Hunt exists in the journal")
	var end_result := DIALOGUE.resolve_choice(simulation, {"id": "conversation_end"})
	if not bool(end_result.get("close", false)):
		failures.append("The shared conversation-end choice should close the dialogue")
	if not failures.is_empty():
		for failure in failures:
			push_error(failure)
		simulation.free()
		quit(1)
		return
	print("Millbrook resident dialogue tests passed.")
	simulation.free()
	quit(0)
