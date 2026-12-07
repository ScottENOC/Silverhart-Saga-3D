class_name MillbrookResidentDialogueContent
extends RefCounted
## Source-backed dialogue trees for the twelve named Millbrook residents.
## Dialogue content is independent of physical building placement and actor spawning.

const RESIDENTS := {
	"millbrook_innkeeper": {
		"speaker": "Edda Crowl",
		"text": "The Northbound Hare. Beds upstairs, stew downstairs, leaks everywhere the rain can find. Luxury by Millbrook standards.",
		"choices": [
			{"id": "millbrook_edda_travellers", "label": "Who comes through here?", "text": "Teamsters for Silverhart, levy riders for the border, pilgrims when the roads are kind. Lately the soldiers outnumber everyone else.", "follow_up": "The border is that bad?"},
			{"id": "millbrook_edda_advice", "label": "Any local advice?", "text": "If Petra Hollis tells you to pack extra socks, pack extra socks. Quartermasters survive wars by being right about boring things.", "follow_up": "Noted."},
			{"id": "conversation_end", "label": "Maybe later.", "text": ""}
		]
	},
	"millbrook_smith": {
		"speaker": "Bran Tallow",
		"text": "Mostly shoeing horses and straightening bent farm iron. These days I mend spearheads too. Same metal, worse reason.",
		"choices": [
			{"id": "millbrook_bran_levy", "label": "For the northern levy?", "text": "Aye. Wagons come south with broken kit and fewer men than went north. Nobody calls that news because saying it aloud makes it real.", "follow_up": "That tells me enough."},
			{"id": "millbrook_bran_hills", "label": "Anything strange in the hills?", "text": "Hunters tell stories. Smiths charge them for repairing whatever the story broke.", "follow_up": "Fair."},
			{"id": "conversation_end", "label": "Leave him to the forge.", "text": ""}
		]
	},
	"millbrook_chapel_keeper": {
		"speaker": "Brother Cale",
		"text": "Small chapel, small bell, large list of people who ask the gods to keep someone safe on the northern road.",
		"choices": [
			{"id": "millbrook_cale_mark", "label": "I noticed a silver flame scratched into the lintel.", "text": "Older than me. Travelling brothers used that mark before their order had a proper chapterhouse. You'll see finer versions in Silverhart. This one matters because somebody carved it when this was wilderness.", "follow_up": "A breadcrumb from the old road."},
			{"id": "millbrook_cale_prayers", "label": "Anyone I should pray for?", "text": "Everyone north of here. If the gods charge by the name, I'll owe them money.", "follow_up": "Efficient theology."},
			{"id": "conversation_end", "label": "Leave quietly.", "text": ""}
		]
	},
	"millbrook_storehouse": {
		"speaker": "Marda Pell",
		"text": "Grain, lamp oil, tack, salt. Petra counts what the army needs; I count what remains after the army discovers it needs ours.",
		"choices": [
			{"id": "millbrook_marda_supplies", "label": "Are supplies tight?", "text": "Not starving-tight. Annoying-tight. The distinction is whether people complain about porridge or stop having porridge.", "follow_up": "A useful distinction."},
			{"id": "millbrook_marda_north", "label": "What goes north most?", "text": "Oats, arrows, bandages. You can learn a lot about a war from a storehouse without seeing a battlefield.", "follow_up": "I suppose you can."},
			{"id": "conversation_end", "label": "Carry on.", "text": ""}
		]
	}
}

const SIMPLE_RESIDENTS := {
	"millbrook_iven": ["Iven Noll", "Charcoal smoke follows you home. My wife says I smell like a chimney. I say chimneys don't complain this much.", "What uses all the charcoal?", "Smithy first. Travellers second. Army when it remembers fire exists."],
	"millbrook_rilla": ["Rilla Noll", "If a coat survives one winter here, it deserves repairing. If it survives two, it gets a name.", "Do soldiers bring work?", "Too much. Torn cloaks, split packs, straps cut in a hurry. Cloth tells stories people won't."],
	"millbrook_tom": ["Tom Ewer", "Goats don't care about border wars. Sensible creatures. They care about fences and eating things I own.", "Anything unusual lately?", "They won't graze the high eastern slope after dusk. Probably wolves. Probably."],
	"millbrook_mae": ["Mae Ewer", "Cheese keeps longer than courage and travels better than soup. That's why soldiers buy mine.", "Business is good, then?", "I prefer customers who come back for more, not replacements wearing the same badge."],
	"millbrook_elsin": ["Elsin Ward", "Used to scout the north road. Knees retired before I did.", "What should I watch for?", "Silence. Birds know trouble before patrols do. If a wood goes quiet, don't congratulate yourself on the peace."],
	"millbrook_pate": ["Pate Durn", "Trees are honest. Lean wrong, cut wrong, they kill you. People usually take longer to explain why.", "How is the forest?", "Too many fresh axe marks north-east, not ours. Could be soldiers. Could be something building."],
	"millbrook_sella": ["Sella Durn", "Yarrow, feverfew, willow bark. Half of healing is knowing what grows under your boots.", "And the other half?", "Convincing injured men that ale is not a dosage unit."],
	"millbrook_nim": ["Nim Orrel", "Pots, buckles, lanterns, hinges. I fix everything except marriages and royal policy; both require specialist tools.", "Hear much on the road?", "Enough. Reddale talks trade, Silverhart talks court, Millbrook talks weather. The border patrols mostly don't talk."]
}


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	if RESIDENTS.has(npc_id):
		var resident_dialogue: Dictionary = RESIDENTS[npc_id].duplicate(true)
		if npc_id == "millbrook_smith":
			var hills_choice: Dictionary = resident_dialogue["choices"][1]
			var dragon_quest_status := String(simulation.campaign_journal.quest_state("millbrook_dragon").get("status", ""))
			hills_choice["text"] = "Ask the hunters. I'm done laughing at scorch marks since people started finding them where no campfire was." if dragon_quest_status in ["active", "completed"] else "Hunters tell stories. Smiths charge them for repairing whatever the story broke."
		return resident_dialogue
	if not SIMPLE_RESIDENTS.has(npc_id):
		return {}
	var spec: Array = SIMPLE_RESIDENTS[npc_id]
	return {
		"speaker": String(spec[0]),
		"text": String(spec[1]),
		"choices": [
			{"id": npc_id + "_follow_up", "label": String(spec[2]), "text": String(spec[3])},
			{"id": "conversation_end", "label": "Good day.", "text": ""}
		]
	}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	for npc_id in RESIDENTS:
		var definition: Dictionary = RESIDENTS[npc_id]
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
				"choices": [{"id": "conversation_end", "label": "Thanks.", "text": ""}]
			}}
	return {"handled": false, "ok": false, "reason": "unknown_choice"}
