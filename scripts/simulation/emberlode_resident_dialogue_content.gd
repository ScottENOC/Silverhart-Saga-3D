class_name EmberlodeResidentDialogueContent
extends RefCounted
## Source-backed dialogue trees for the ten named Emberlode residents.
## Settlement construction and actor placement remain owned by the world stream.

const RESIDENTS := {
	"emberlode_assayer": {
		"speaker": "Mara Quill",
		"text": "Every cart gets weighed twice: once by the mine, once by me. Corran trusts miners. He trusts arithmetic more.",
		"choices": [
			{"id": "emberlode_mara_ore", "label": "Anything unusual coming out of the mine?", "text": "Deep seam's throwing pale glassy inclusions we never saw in the old workings. Worth nothing to a smith, but a travelling scholar paid silver for three chips and refused to say why.", "follow_up": "A scholar buying worthless stone. Interesting."},
			{"id": "emberlode_mara_trade", "label": "How is trade?", "text": "Bad. Ore is easy to dig and hard to sell when teamsters think the road eats wagons.", "follow_up": "Fair enough."},
			{"id": "conversation_end", "label": "Leave her to the figures.", "text": ""}
		]
	},
	"emberlode_toolsmith": {
		"speaker": "Hobb Fen",
		"text": "I don't make heroes' swords. I make wedges, picks, hinges and the little iron pins that stop a loaded ore cart becoming a funeral.",
		"choices": [
			{"id": "emberlode_hobb_breaks", "label": "What breaks most?", "text": "Handles. Then pride. Handles are cheaper.", "follow_up": "Useful ordering."},
			{"id": "emberlode_hobb_supports", "label": "Heard anything from the deeper workings?", "text": "Bettina says the old supports down there predate this village. I told her timber doesn't care who cut it. Still... some of those joints aren't ours.", "follow_up": "Old workings?"},
			{"id": "conversation_end", "label": "Carry on.", "text": ""}
		]
	},
	"emberlode_supply_keeper": {
		"speaker": "Dorrin Slate",
		"text": "Lamp oil, rope, salt, nails. Nothing glamorous, which is how you know everyone needs it.",
		"choices": [
			{"id": "emberlode_dorrin_stock", "label": "What is hardest to keep stocked?", "text": "Lamp oil when the road is bad. Salt when winter closes in. Patience every day of the year.", "follow_up": "Sounds universal."},
			{"id": "conversation_end", "label": "Good luck with the inventory.", "text": ""}
		]
	},
	"emberlode_alewife": {
		"speaker": "Tansy Pike",
		"text": "Welcome to the Crooked Pick. It was straight when we hung it up. That tells you what the ale does.",
		"choices": [
			{"id": "emberlode_tansy_gossip", "label": "What are people talking about?", "text": "Road, goblins, missing wagons. Then the road again. Fear makes for repetitive conversation.", "follow_up": "That last one is interesting."},
			{"id": "emberlode_tansy_name", "label": "Why the Crooked Pick?", "text": "Because 'The Occupational Lung Complaint' tested poorly with travellers.", "follow_up": "Hard to imagine why."},
			{"id": "conversation_end", "label": "Another time.", "text": ""}
		]
	},
	"emberlode_shrine_keeper": {
		"speaker": "Sister Anwen",
		"text": "We keep no grand relics here. Just names. Every miner who did not come back up gets one carved into the beam.",
		"choices": [
			{"id": "emberlode_anwen_names", "label": "There are older names under the newer ones.", "text": "Yes. Found beneath whitewash when the shrine was repaired. Nobody in Emberlode remembers those families. Some are written in letters even I cannot read.", "follow_up": "How old is this place?"},
			{"id": "emberlode_anwen_pray", "label": "Pay respects.", "text": "You stand quietly before the memorial beam.", "follow_up": "Leave."},
			{"id": "conversation_end", "label": "Leave.", "text": ""}
		]
	}
}

const SIMPLE_RESIDENTS := {
	"emberlode_jory": ["Jory Kest", "Thirty-two years underground and now the roof over my bed creaks louder than any mine. Typical.", "Any advice for the mine?", "If the rats run past you toward daylight, don't stop to ask what frightened them.", "Practical."],
	"emberlode_elka": ["Elka Marrow", "Bettina's my sister. She goes underground; I sort what comes back. Mother says between us we make one sensible daughter.", "Does Bettina take too many risks?", "Yes. Tell her I said no and she'll know I'm lying.", "Family diplomacy."],
	"emberlode_perrin": ["Perrin Doss", "Everyone watches the ore. I watch the beams holding several thousand tons of mountain above it. We have different definitions of valuable.", "Those old supports worry you?", "The old ones are excellent. That's what worries me. Whoever built them knew work we don't.", "Another old-workings clue."],
	"emberlode_nessa": ["Nessa Vane", "Mine dust gets into shirts, sheets, soup and marriages. I can wash three of those.", "Which three?", "Depends how much you're paying.", "Fair answer."],
	"emberlode_cal": ["Cal Wren", "First wagon went through without losing a wheel, horse or driver. Around here that's practically a festival.", "How is the road beyond Hollowmere?", "Better south. Northbound teamsters talk about levy columns and border trouble. If you're heading that way, expect soldiers to have bought all the cheap oats.", "Useful to know."]
}


static func _goblin_state(simulation: WorldSimulation) -> String:
	var journal := simulation.campaign_journal
	if bool(journal.world_flags.get("emberlode_raided", false)):
		return "raided"
	var quest: Dictionary = journal.quests.get("goblin_threat", {})
	if quest.is_empty() or String(quest.get("status", "")) != "completed":
		return "threat"
	var decisions: Dictionary = quest.get("decisions", {})
	var resolution := String(decisions.get("resolution", ""))
	if resolution == "goblin_diplomacy":
		return "peace"
	if resolution == "betrayal":
		return "betrayal"
	return "cleared"


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var state := _goblin_state(simulation)
	if RESIDENTS.has(npc_id):
		var dialogue: Dictionary = RESIDENTS[npc_id].duplicate(true)
		if npc_id == "emberlode_assayer":
			dialogue["text"] = "They took the stamped bars, not the raw rock. Goblins learn economics quickly when economics comes in portable ingots." if state == "raided" else "Every cart gets weighed twice: once by the mine, once by me. Corran trusts miners. He trusts arithmetic more."
			dialogue["choices"][1]["text"] = "Bad. Ore is easy to dig and hard to sell when teamsters think the road eats wagons." if state == "threat" else "Moving again. When the road is safe, Emberlode remembers it exists to sell stone, not admire it."
		elif npc_id == "emberlode_supply_keeper":
			dialogue["text"] = "Inventory says I have eleven coils of rope. Reality says goblins have eleven coils of rope. I am learning which ledger wins arguments." if state == "raided" else "Lamp oil, rope, salt, nails. Nothing glamorous, which is how you know everyone needs it."
		elif npc_id == "emberlode_alewife":
			dialogue["choices"][0]["text"] = "Road, goblins, missing wagons. Then the road again. Fear makes for repetitive conversation." if state == "threat" else ("Mostly how brave everyone was after the goblins left. Remarkable number of heroes hid under my tables." if state == "raided" else "The reopened road, better shifts, and Mara's mysterious stone-buying scholar. In roughly that order.")
		return dialogue
	if not SIMPLE_RESIDENTS.has(npc_id):
		return {}
	var spec: Array = SIMPLE_RESIDENTS[npc_id]
	var opening := String(spec[1])
	if npc_id == "emberlode_cal":
		opening = "My cart's ready. My horse is ready. I am waiting for the road to become less interested in killing us." if state == "threat" else opening
	return {
		"speaker": String(spec[0]),
		"text": opening,
		"choices": [
			{"id": npc_id + "_follow_up", "label": String(spec[2]), "text": String(spec[3]), "follow_up": String(spec[4])},
			{"id": "conversation_end", "label": "Good day.", "text": ""}
		]
	}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	if choice_id == "emberlode_anwen_pray":
		return {"handled": true, "ok": true, "close": true, "status_message": "You stand quietly before the memorial beam."}
	for npc_id in RESIDENTS:
		var definition: Dictionary = dialogue_for_npc(simulation, npc_id)
		for choice_value in definition.get("choices", []):
			var choice: Dictionary = choice_value
			if String(choice.get("id", "")) != choice_id:
				continue
			if choice_id == "conversation_end":
				return {"handled": true, "ok": true, "close": true}
			return {"handled": true, "ok": true, "dialogue": {
				"speaker": String(definition.get("speaker", "")),
				"text": String(choice.get("text", "")),
				"choices": [{"id": "conversation_end", "label": String(choice.get("follow_up", "Thanks.")), "text": ""}]
			}}
	for npc_id in SIMPLE_RESIDENTS:
		if choice_id == npc_id + "_follow_up":
			var spec: Array = SIMPLE_RESIDENTS[npc_id]
			return {"handled": true, "ok": true, "dialogue": {
				"speaker": String(spec[0]),
				"text": String(spec[3]),
				"choices": [{"id": "conversation_end", "label": String(spec[4]), "text": ""}]
			}}
	return {"handled": false, "ok": false, "reason": "unknown_choice"}
