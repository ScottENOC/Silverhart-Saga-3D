class_name CompanionMajorQuestReactivityContent
extends RefCounted
## Companion-specific counsel for the Vessel-Seeker / Corvin Ashgrave story.
## Quest, arc and relationship state are read from the campaign runtime; this
## module does not depend on map actors or dialogue UI.

const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const CAMPAIGN_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")

const COMPANIONS := [
	{"id":"ser_aldric_thorne","name":"Ser Aldric Thorne","short":"Aldric"},
	{"id":"mirabel_quill","name":"Mirabel Quill","short":"Mirabel"},
	{"id":"fenn_oakheart","name":"Fenn Oakheart","short":"Fenn"},
	{"id":"wren_talbot","name":"Wren Talbot","short":"Wren"},
	{"id":"reyna_fletcher","name":"Reyna Fletcher","short":"Reyna"},
	{"id":"brother_alden","name":"Brother Alden","short":"Alden"}
]


## Apply the source-authored relationship response when the party defeats the
## Vessel-Seeker. Each event has a stable key so save/load or repeated lifecycle
## notifications cannot award the same relationship change twice.
static func apply_hunt_completion_reactivity(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign_journal"}
	var journal := simulation.campaign_journal
	var quest := journal.quest_state("necromancer_hunt")
	if String(quest.get("status", "")) not in ["active", "completed"]:
		return {"ok": false, "reason": "hunt_not_active_or_completed"}
	var decisions: Dictionary = quest.get("decisions", {})
	if String(decisions.get("companion_reactivity_applied", "")) == "true":
		return {
			"ok": true,
			"already_applied": true,
			"witnesses": JSON.parse_string(String(decisions.get("companion_witnesses", "[]")))
		}

	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	if relationships == null:
		return {"ok": false, "reason": "missing_relationship_state"}
	var reward_by_id := {
		"ser_aldric_thorne": {
			"relationship": {"approval": 6, "trust": 7, "familiarity": 2},
			"affinity": {"friendship": 4, "romantic_bond": 1},
			"relationship_reason": "helped Aldric end the Vessel-Seeker crypt threat",
			"affinity_reason": "faced the Vessel-Seeker threat together",
			"affinity_event_key": "major_quest:necromancer_hunt:aldric"
		},
		"mirabel_quill": {
			"relationship": {"approval": 4, "trust": 5, "familiarity": 2},
			"affinity": {"friendship": 3},
			"relationship_reason": "survived the Vessel-Seeker crypt and tested Mirabel’s theories against reality",
			"affinity_reason": "shared dangerous magical fieldwork",
			"affinity_event_key": "major_quest:necromancer_hunt:mirabel"
		},
		"fenn_oakheart": {
			"relationship": {"approval": 4, "trust": 4, "familiarity": 2},
			"affinity": {"friendship": 2},
			"relationship_reason": "ended a necromantic threat together",
			"affinity_reason": "faced the crypt together",
			"affinity_event_key": "major_quest:necromancer_hunt:fenn"
		},
		"reyna_fletcher": {
			"relationship": {"approval": 4, "trust": 4, "familiarity": 2},
			"affinity": {"friendship": 2},
			"relationship_reason": "cleared the Vessel-Seeker crypt together",
			"affinity_reason": "faced the crypt together",
			"affinity_event_key": "major_quest:necromancer_hunt:reyna"
		},
		"brother_alden": {
			"relationship": {"approval": 6, "trust": 6, "familiarity": 2},
			"affinity": {"friendship": 3, "romantic_bond": 1},
			"relationship_reason": "faced the misuse of the dead in the Vessel-Seeker crypt together",
			"affinity_reason": "faced the necromancer threat together",
			"affinity_event_key": "major_quest:necromancer_hunt:alden"
		}
	}
	var witnesses: Array[String] = []
	var applied: Array[String] = []
	var seen: Dictionary = {}
	for index in range(1, simulation.get_party_member_ids().size()):
		var member_id := String(simulation.get_party_member_ids()[index])
		var character: CharacterState = simulation.get_character(member_id)
		var witness_name := character.display_name if character != null else member_id
		witnesses.append(witness_name)
		var companion_id := String(CAMPAIGN_CONTENT.CANONICAL_IDS.get(member_id, member_id.trim_prefix("companion_")))
		if seen.has(companion_id):
			continue
		seen[companion_id] = true
		if not reward_by_id.has(companion_id):
			continue
		var reward: Dictionary = reward_by_id[companion_id]
		var relationship_result: Dictionary = relationships.record_event(
			companion_id,
			"major_quest:necromancer_hunt:%s:relationship" % companion_id,
			reward.get("relationship", {}),
			String(reward.get("relationship_reason", ""))
		)
		if not bool(relationship_result.get("ok", false)):
			return {"ok": false, "reason": String(relationship_result.get("reason", "relationship_event_failed")), "companion_id": companion_id}
		var affinity_result: Dictionary = relationships.record_event(
			companion_id,
			String(reward.get("affinity_event_key", "major_quest:necromancer_hunt:" + companion_id)),
			reward.get("affinity", {}),
			String(reward.get("affinity_reason", ""))
		)
		if not bool(affinity_result.get("ok", false)):
			return {"ok": false, "reason": String(affinity_result.get("reason", "affinity_event_failed")), "companion_id": companion_id}
		applied.append(companion_id)

	var witnesses_result := journal.record_decision("necromancer_hunt", "companion_witnesses", JSON.stringify(witnesses))
	if not bool(witnesses_result.get("ok", false)):
		return {"ok": false, "reason": "witness_record_failed"}
	var applied_result := journal.record_decision("necromancer_hunt", "companion_reactivity_applied", "true")
	if not bool(applied_result.get("ok", false)):
		return {"ok": false, "reason": "reactivity_flag_record_failed"}
	return {"ok": true, "applied_companions": applied, "witnesses": witnesses}


static func counsel_lines(simulation: WorldSimulation, stage: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if simulation == null or simulation.campaign_journal == null or stage not in ["hunt", "lich", "parley"]:
		return result
	var present := _party_companion_ids(simulation)
	for companion_value in COMPANIONS:
		var companion: Dictionary = companion_value
		var companion_id := String(companion.id)
		if not present.has(companion_id):
			continue
		var line := _line_for_companion(simulation, companion_id, stage)
		if not line.is_empty():
			result.append({"companion_id":companion_id,"name":String(companion.name),"short":String(companion.short),"text":line})
	return result


static func menu_dialogue(simulation: WorldSimulation, stage: String) -> Dictionary:
	var lines := counsel_lines(simulation, stage)
	if lines.is_empty():
		return {}
	var choices: Array[Dictionary] = []
	for line_value in lines:
		var line: Dictionary = line_value
		choices.append({
			"id":"necromancer_hunt_counsel_line:%s:%s" % [stage, String(line.companion_id)],
			"label":"Hear %s." % String(line.short)
		})
	choices.append({"id":"necromancer_hunt_counsel_done:%s" % stage,"label":"Enough. I have heard what I need."})
	return {
		"speaker":String(lines[0].name),
		"text":"Your companions exchange looks. Everyone seems to have an opinion.",
		"choices":choices
	}


static func line_dialogue(simulation: WorldSimulation, stage: String, companion_id: String) -> Dictionary:
	for line_value in counsel_lines(simulation, stage):
		var line: Dictionary = line_value
		if String(line.companion_id) != companion_id:
			continue
		return {
			"speaker":String(line.name),
			"text":String(line.text),
			"choices":[{"id":"necromancer_hunt_counsel_open:%s" % stage,"label":"Back to the discussion."}]
		}
	return {}


static func _party_companion_ids(simulation: WorldSimulation) -> Dictionary:
	var result: Dictionary = {}
	for member_id_value in simulation.get_party_member_ids():
		var character_id := String(member_id_value)
		var canonical_id := String(CAMPAIGN_CONTENT.CANONICAL_IDS.get(character_id, character_id.trim_prefix("companion_")))
		for companion_value in COMPANIONS:
			var companion: Dictionary = companion_value
			if canonical_id == String(companion.id):
				result[canonical_id] = true
	return result


static func _quest_resolution(simulation: WorldSimulation, quest_id: String) -> String:
	var state := simulation.campaign_journal.quest_state(quest_id)
	return String(state.get("resolution", state.get("decisions", {}).get("resolution", "")))


static func _arc_for(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	var chain := RUNTIME_STORE.quest_chain_state_for(simulation)
	if chain == null:
		return {}
	return chain.arc_states.get(companion_id, {}).duplicate(true)


static func _line_for_companion(simulation: WorldSimulation, companion_id: String, stage: String) -> String:
	var journal := simulation.campaign_journal
	match companion_id:
		"ser_aldric_thorne":
			var resolution := _quest_resolution(simulation, "aldric_broken_vigil")
			if stage == "hunt":
				match resolution:
					"spare_patrol":
						return "“End the thing commanding this,” Aldric says. “But if there are frightened servants, coerced acolytes or people obeying because they think they have no choice, do not confuse them with the hand giving the order. I have made that mistake once already.”"
					"public_accountability":
						return "“Whatever is happening in that crypt should come into the light,” Aldric says. “Names, orders, victims. Kill what we must. Record what happened. Evil grows very comfortably in a story nobody can inspect afterward.”"
					"buried_for_coin":
						return "Aldric’s answer is clipped. “I will help end it. Do not mistake that for believing every truth survives once money enters the room.”"
				return "“If a necromancer is building a body that refuses death, we end the ritual first,” Aldric says. “Afterward we sort out who served willingly and who was dragged behind it.”"
			if stage == "lich":
				return "Aldric’s hand tightens around his shield strap. “Do not fight the body and call the job finished. Find whatever anchors him here—phylactery, vessel, oath, whatever name the magic uses. Break that, then break him.”"
			if stage == "parley":
				return "Aldric does not look at Ashgrave. He looks at you. “If you choose his path, I will not follow you down it. Decide with that understood.”"
		"mirabel_quill":
			var resolution := _quest_resolution(simulation, "mirabel_unquiet_concordance")
			var arc := _arc_for(simulation, companion_id)
			if stage == "hunt":
				if resolution == "experiment" or bool(journal.world_flag("mirabel_echo_technique_learned", false)):
					return "Mirabel is already sketching the geometry in the air. “The Concordance anchored echoes. This is further along the same road—an echo treated as substance, substance treated as a person, then a person treated as something you can nail to the world. I want to see the ritual before we destroy it.”"
				if float(arc.get("restraint", 0.0)) >= 15.0 or resolution == "destroy_appendix":
					return "Mirabel’s expression is unusually sober. “The dangerous part will look clever. That is how dangerous magic gets written down in the first place. We learn enough to dismantle it and no more than we can justify keeping.”"
				return "“There is a family resemblance to the Concordance,” Mirabel says. “Not the same work. Worse work built from some of the same questions. Which means I may be able to recognise what matters before the room starts glowing.”"
			if stage == "lich":
				return "“If Ashgrave is truly a lich, the body is an inconvenience, not the problem,” Mirabel says. “Find the storage mechanism for the soul. Then we can discuss whether smashing it, unbinding it or stealing its design is the least terrible idea.”"
			if stage == "parley":
				return "Mirabel’s voice is low. “He is going to make knowledge sound like permission. It is not.”" if float(arc.get("restraint", 0.0)) >= 15.0 else "Mirabel stares at Ashgrave with naked intellectual hunger, then looks away first. “I understand why the offer is tempting. That is not the same as saying take it.”"
		"fenn_oakheart":
			var arc := _arc_for(simulation, companion_id)
			var stewardship := float(arc.get("stewardship", 0.0))
			if stage == "hunt":
				if stewardship >= 10.0:
					return "Fenn rubs his thumb across his palm. “Death is part of a living system. So is medicine, burial, memory, even magic. The wrongness here is not that someone intervened. It is that they turned dead people into material that cannot choose what happens to them.”"
				return "“Things die,” Fenn says. “That is not cruelty. Refusing to let them finish dying because you want to use what remains—that feels different. Like damming a river until the water forgets there was ever somewhere else to go.”"
			if stage == "lich":
				return "“Whatever holds him here is the blockage,” Fenn says. “The body is just where the pressure shows. Find the thing stopping death from moving on.”"
			if stage == "parley":
				return "Fenn’s voice is quiet. “Living forever is not the same as living well. Do not let him sell you one as proof of the other.”"
		"wren_talbot":
			var arc := RUNTIME_STORE.wren_arc_state_for(simulation)
			var loyalty := float(arc.wren.get("personalLoyalty", 0.0)) if arc != null else 0.0
			var mercy := float(arc.wren.get("mercy", 0.0)) if arc != null else 0.0
			var security := float(arc.wren.get("security", 0.0)) if arc != null else 0.0
			if stage == "hunt":
				if loyalty >= 25.0 and mercy < 0.0:
					return "Wren’s answer is immediate. “Find whoever is doing this to people and stop them. If someone in the crypt was forced into it, fine, they get one chance to prove it. Everyone else made their choice.”"
				if mercy >= 20.0:
					return "“End the ritual,” Wren says, “but keep your eyes open for people who are still people. Cults are good at making frightened idiots look like monsters right up until somebody gives them a door out.”"
				return "“I do not know enough to have a clever theory,” Wren says. “I know I would rather find the person pulling the strings than spend all day cutting strings.”"
			if stage == "lich":
				return "Wren folds her arms. “Destroy the thing keeping him here. Preferably before he gives a speech about how death is for unimaginative people.”"
			if stage == "parley":
				var secure := arc != null and (arc.attachment_state() == "secure" or security >= 35.0)
				return "Wren’s face has gone very still. “If you do this, I am not going to call it harmless just because I stay. And do not you dare make staying my permission.”" if secure else "Wren looks frightened and furious at once. “Do not make me find out what ‘I do not leave’ costs here.”"
		"reyna_fletcher":
			var resolution := _quest_resolution(simulation, "reyna_empty_blind")
			if stage == "hunt":
				if resolution == "witness_deal":
					return "“If there are cultists who want out, give them a way to talk,” Reyna says. “People stay inside bad choices when they think the only thing waiting outside is a rope.”"
				if resolution == "double_agent":
					return "Reyna checks her bowstring. “A frightened insider is more useful than a dead one if they can still feed us the wrong route on purpose. Ask questions before arrows, at least once.”"
				return "“Crypts have sight-lines like anywhere else,” Reyna says. “Find the exits, find what they are protecting, then decide who actually needs an arrow.”"
			if stage == "lich":
				return "“If the body gets back up, stop shooting the body,” Reyna says. “Find the thing it keeps coming back to.”"
			if stage == "parley":
				return "Reyna glances from Ashgrave to you. “You can want what he knows without pretending you owe him yourself in exchange.”"
		"brother_alden":
			var resolution := _quest_resolution(simulation, "alden_uncounted")
			var arc := _arc_for(simulation, companion_id)
			var particularity := float(arc.get("particularity", 0.0))
			var engagement := float(arc.get("engagement", 0.0))
			var quest_state := journal.quest_state("alden_uncounted")
			var clues: Dictionary = quest_state.get("clues", {})
			if stage == "hunt":
				if bool(clues.get("necromancy_parallel", false)) or bool(journal.world_flag("alden_necromancer_body_trail", false)):
					return "Alden’s expression hardens. “One of Northwatch’s uncounted dead vanished between the fort and the cathedral. At the time it was easy to call that paperwork. It is less easy now. If this cult has been acquiring bodies, I want to know whether that person became one of them.”"
				if particularity >= 10.0:
					return "“Do not let the dead become ingredients simply because we cannot name them,” Alden says. “If there are records, tokens, anything that tells us who was used here, preserve them before we destroy the ritual.”"
				return "Alden folds his hands. “A body is not the whole person. That does not make it ownerless. Whatever the necromancer believes, death is not consent.”"
			if stage == "lich":
				return "“A phylactery is attachment made literal,” Alden says. “Not love. Not memory. A refusal to permit the self to end. Find the object he has made into a chain and break the chain before the body.”"
			if stage == "parley":
				return "Alden steps closer rather than retreating. “I understand wanting more time. I understand fearing an ending. Understanding a desire does not require obeying it. If you choose this, choose it knowing what he has made other people into to get there.”" if engagement >= 10.0 else "Alden’s voice stays level. “The monastery taught that clinging creates suffering. He is offering you the most absolute form of clinging I can imagine.”"
	return ""
