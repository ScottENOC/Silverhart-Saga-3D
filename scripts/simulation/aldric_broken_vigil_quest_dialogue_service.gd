class_name AldricBrokenVigilQuestDialogueService
extends RefCounted
## Source-backed live port of Aldric's first post-recruitment companion quest.
## CampaignJournal owns clue, decision and completion state; Reddale's existing
## Guildmaster Petra Voss and Baron Corwin Aldervale provide the investigation.

const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const QUEST_ID := "aldric_broken_vigil"
const COMPANION_ID := "ser_aldric_thorne"
const COMPANION_NAME := "Ser Aldric Thorne"
const PETRA_IDS: Array[String] = ["guildmaster_petra_voss", "guildmaster_petra_voss_human_female"]
const BARON_IDS: Array[String] = ["baron_corwin_aldervale", "baron_corwin_aldervale_human_male"]
const REQUIRED_EVIDENCE := 2
const XP_INFERENCE := 240
const XP_SIGNED_ORDER := 300
const REWARD_GOLD := 120

const CLUES := {
	"company_roster": {
		"label": "Ironbond withdrew the west-road patrol",
		"text": "Ironbond's old duty roster confirms that six Company blades were assigned to support Aldric on the west road, then recalled together shortly before the goblin attack.",
		"actor": "Guildmaster Petra Voss"
	},
	"baron_customs": {
		"label": "The recall protected a valuable ore convoy",
		"text": "The Baron's customs ledger shows an Emberlode ore convoy was due through Reddale that same night. Ironbond reassigned the west-road patrol to protect the cargo.",
		"actor": "Baron Corwin Aldervale"
	},
	"sealed_dispatch": {
		"label": "The sealed dispatch proves the choice was deliberate",
		"text": "The original Ironbond dispatch explicitly prioritises the ore convoy over the west-road watch and notes that the paladin would remain because of his vow.",
		"actor": "Guildmaster Petra Voss"
	}
}

const RESOLUTIONS := {
	"public_accountability": {
		"label": "Put the order on the public record. The Company should answer for it.",
		"relationship": {"approval": 8, "trust": 10, "familiarity": 4, "friendship": 6, "romantic_bond": 2},
		"reason": "helped Aldric put Ironbond's broken promise on the public record",
		"line": "Aldric nods. “Good. Not because I need vengeance. Because next time a contract says six people are holding a flank, someone should know what that promise costs.”"
	},
	"spare_patrol": {
		"label": "Hold Ironbond command responsible. Leave the patrol's names out of it.",
		"relationship": {"approval": 10, "trust": 12, "familiarity": 5, "friendship": 7, "romantic_bond": 3},
		"reason": "held Ironbond command accountable without blaming the patrol that obeyed it",
		"line": "Aldric is quiet, then gives a small, rueful smile. “I spent a long time calling six strangers cowards because anger was simpler than doubt. The order belongs to the people who gave it.”"
	},
	"private_closure": {
		"label": "You know the truth now. You do not have to keep living at that post.",
		"relationship": {"approval": 4, "trust": 7, "familiarity": 5, "friendship": 4, "romantic_bond": 1},
		"reason": "helped Aldric learn the truth and choose not to let Ironbond define the rest of his life",
		"line": "Aldric folds the copied record once and puts it away. “Knowing is enough for me, then. I won't forgive the choice. But I won't spend the next ten years still standing at that post, either.”"
	},
	"buried_for_money": {
		"label": "Ironbond will pay to keep this quiet. Take the settlement and close it.",
		"relationship": {"approval": -18, "trust": -15, "familiarity": 4, "friendship": -10, "romantic_bond": -6},
		"reason": "buried the truth about Aldric's abandonment in exchange for Ironbond money",
		"line": "Aldric stares at you for several seconds. “So that is what my vow was worth in the end. A line item.” His voice stays controlled. “Keep the coin. Don't ask me to call this settled.”"
	}
}


static func definition() -> Dictionary:
	return {
		"id": QUEST_ID,
		"title": "The Broken Vigil",
		"giver": COMPANION_NAME,
		"description": "Find out why the Ironbond patrol that promised to hold the west road withdrew and left Aldric alone when the Skarn-tooth goblins attacked.",
		"objectives": [
			{"id": "evidence", "description": "Establish why Ironbond withdrew the west-road patrol.", "target": float(REQUIRED_EVIDENCE), "required": true}
		]
	}


static func register_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(definition())


static func start_quest(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	var registered := register_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	if not journal.quest_state(QUEST_ID).is_empty():
		return {"ok": true, "already_started": true}
	return journal.start_quest(QUEST_ID)


static func add_clue(journal: CampaignJournal, clue_id: String, source: String = "") -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if not CLUES.has(clue_id):
		return {"ok": false, "reason": "unknown_clue"}
	var state := journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	var decisions: Dictionary = state.get("decisions", {})
	var decision_id := "clue_" + clue_id
	if decisions.has(decision_id):
		return {"ok": true, "already_found": true, "clue_id": clue_id}
	var recorded := journal.record_decision(QUEST_ID, decision_id, source if not source.is_empty() else String(CLUES[clue_id].actor))
	if not bool(recorded.get("ok", false)):
		return recorded
	var evidence_count := _evidence_count(journal)
	var progress := journal.set_objective_progress(QUEST_ID, "evidence", float(evidence_count))
	if not bool(progress.get("ok", false)):
		return progress
	return {"ok": true, "clue_id": clue_id, "evidence_count": evidence_count, "enough_evidence": evidence_count >= REQUIRED_EVIDENCE}


static func has_clue(journal: CampaignJournal, clue_id: String) -> bool:
	if journal == null:
		return false
	return journal.quest_state(QUEST_ID).get("decisions", {}).has("clue_" + clue_id)


static func has_enough_evidence(journal: CampaignJournal) -> bool:
	return _evidence_count(journal) >= REQUIRED_EVIDENCE


static func full_proof(journal: CampaignJournal) -> bool:
	return has_clue(journal, "sealed_dispatch")


static func dialogue_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or _canonical_companion_id(companion_id) != COMPANION_ID:
		return {}
	if not simulation.is_party_member(COMPANION_ID) and not simulation.is_party_member("companion_" + COMPANION_ID):
		return {}
	var journal := simulation.campaign_journal
	var state := journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	if status == "completed":
		return _completed_dialogue(state)
	if status.is_empty():
		return {
			"body": "“Ironbond,” Aldric says. “Six of their blades were contracted to hold the west road with me while Hollowmere cleared its outlying farms. They were there at dusk. By dawn they were gone, and the goblins came through the gap.”\n\nHe looks away. “I kept my vow and they tied me to a post for it. I always called those six cowards. Lately I've wondered whether I ever learned enough to judge them. If we reach Reddale, I want the duty books.”",
			"choices": [{"id": "aldric_broken_vigil_start", "label": "Then we find out who actually broke their word."}]
		}
	var evidence_count := _evidence_count(journal)
	var body := "We need the Reddale records. Evidence established: %d/%d." % [evidence_count, REQUIRED_EVIDENCE]
	if has_clue(journal, "company_roster"):
		body += "\n\nThe duty roster confirms the patrol was recalled, not that the soldiers deserted."
	if has_clue(journal, "baron_customs"):
		body += "\n\nThe Baron's ledger ties the recall to an Emberlode ore convoy."
	if full_proof(journal):
		body += "\n\nThe sealed dispatch proves Ironbond command knowingly left Aldric's position uncovered."
	var choices: Array[Dictionary] = [{"id": "continue", "label": "We'll keep looking."}]
	if has_clue(journal, "company_roster") and not full_proof(journal):
		var capabilities := _party_capabilities(simulation)
		var trusted := float(journal.faction_standings.get("ironbond_company", 0.0)) >= 20.0
		if capabilities.has("persuasion") or capabilities.has("insight") or capabilities.has("stealth") or trusted:
			choices.append({
				"id": "aldric_broken_vigil_signed_dispatch",
				"label": "[Skill / Standing] Ask Petra to reveal the sealed withdrawal dispatch."
			})
	if has_enough_evidence(journal):
		body += "\n\nAldric reads the evidence twice. “Then I was wrong about the six. Not about Ironbond.” What should happen now?"
		choices.clear()
		for resolution_id in RESOLUTIONS:
			choices.append({
				"id": "aldric_broken_vigil_resolve",
				"resolution_id": resolution_id,
				"label": String(RESOLUTIONS[resolution_id].label)
			})
	return {"body": body, "choices": choices}


static func consult_for_actor(simulation: WorldSimulation, actor_id: String, actor_name: String = "") -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return {}
	var actor_key := actor_id.strip_edges().to_lower()
	var name_key := actor_name.strip_edges().to_lower()
	if actor_key in PETRA_IDS or name_key == "guildmaster petra voss":
		return _consult_petra(simulation)
	if actor_key in BARON_IDS or name_key == "baron corwin aldervale":
		return _consult_baron(simulation)
	return {}


static func _consult_petra(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	if has_clue(journal, "company_roster"):
		return {}
	var clue_result := add_clue(journal, "company_roster", "Guildmaster Petra Voss")
	if not bool(clue_result.get("ok", false)):
		return {}
	var text := "Petra's expression tightens, but she eventually produces a weathered duty book. Six names sit beside “West Road — support Paladin Thorne.” Every one is crossed through at the same hour with the same notation: “priority transfer — Reddale.”\n\n“They didn't run,” Petra says. “Whatever else happened, someone recalled them.”"
	var choices: Array[Dictionary] = [{"id": "continue", "label": "Who gave the order?"}]
	var capabilities := _party_capabilities(simulation)
	var trusted := float(journal.faction_standings.get("ironbond_company", 0.0)) >= 20.0
	if not has_clue(journal, "sealed_dispatch") and (capabilities.has("persuasion") or capabilities.has("insight") or capabilities.has("stealth") or trusted):
		choices.insert(0, {
			"id": "aldric_broken_vigil_signed_dispatch",
			"label": "[Skill / Standing] Ask Petra to reveal the sealed withdrawal dispatch."
		})
	return {"ok": true, "actor": "Guildmaster Petra Voss", "text": text, "prompt": "The patrol did not desert; someone in Company command recalled it.", "clue_id": "company_roster", "choices": choices}


static func _consult_baron(simulation: WorldSimulation) -> Dictionary:
	var journal := simulation.campaign_journal
	if has_clue(journal, "baron_customs"):
		return {}
	var clue_result := add_clue(journal, "baron_customs", "Baron Corwin Aldervale")
	if not bool(clue_result.get("ok", false)):
		return {}
	return {
		"ok": true,
		"actor": "Baron Corwin Aldervale",
		"text": "The Baron has an old customs ledger brought out. The date is the same night Aldric was taken. An Emberlode ore convoy was due through Reddale before dawn; beside it, a clerk recorded six extra Ironbond guards “transferred from western watch by Company order.”\n\nCorwin taps the line. “They protected their cargo. Your paladin protected people. Only one of those promises was left uncovered.”",
		"prompt": "That explains why the patrol was recalled.",
		"clue_id": "baron_customs"
	}


static func resolve_dialogue_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	if not choice_id.begins_with("aldric_broken_vigil_"):
		return {"handled": false}
	var journal := simulation.campaign_journal
	if choice_id == "aldric_broken_vigil_start":
		if not simulation.is_party_member(COMPANION_ID) and not simulation.is_party_member("companion_" + COMPANION_ID):
			return _failure("Aldric must be travelling with the party before this personal quest can begin.")
		var started := start_quest(journal)
		if not bool(started.get("ok", false)):
			return _failure("The investigation could not be started.")
		return {"handled": true, "ok": true, "action": "show_companion_dialogue", "companion_id": COMPANION_ID, "status_message": "Companion quest added: The Broken Vigil."}
	if choice_id == "aldric_broken_vigil_signed_dispatch":
		var capabilities := _party_capabilities(simulation)
		var trusted := float(journal.faction_standings.get("ironbond_company", 0.0)) >= 20.0
		if not (capabilities.has("persuasion") or capabilities.has("insight") or capabilities.has("stealth") or trusted):
			return _failure("Petra will not release the sealed dispatch without a persuasive case, a careful reading of her account, stealth training or established Company standing.")
		var roster := add_clue(journal, "company_roster", "Guildmaster Petra Voss")
		var dispatch := add_clue(journal, "sealed_dispatch", "Guildmaster Petra Voss — sealed dispatch")
		if not bool(roster.get("ok", false)) or not bool(dispatch.get("ok", false)):
			return _failure("The sealed dispatch could not be recovered.")
		return {
			"handled": true, "ok": true,
			"dialogue": {
				"speaker": "Guildmaster Petra Voss",
				"text": "Petra studies Aldric for a long moment, then unlocks a smaller ledger chest. The original dispatch is still there. It orders the west-road patrol onto an ore convoy and, in the margin, dismisses Aldric with six cold words: “paladin remains by his own vow.”",
				"choices": [{"id": "continue", "label": "That is clear enough.", "text": ""}]
			}
		}
	if choice_id == "aldric_broken_vigil_resolve":
		var resolution_id := String(choice.get("resolution_id", ""))
		var result := resolve_quest(simulation, resolution_id)
		if not bool(result.get("ok", false)):
			return _failure("We cannot settle the matter that way: %s." % String(result.get("reason", "unknown reason")).replace("_", " "))
		var reward_text := String(result.get("line", "The decision is made."))
		reward_text += "\n\nQuest complete: The Broken Vigil."
		var xp_reward := int(result.get("xp_reward", 0))
		var player := simulation.get_character(simulation.player_character_id)
		if player != null and xp_reward > 0:
			player.experience += xp_reward
			reward_text += " %d XP gained." % xp_reward
		return {"handled": true, "ok": true, "quest_completed": true, "dialogue": {
			"speaker": COMPANION_NAME, "text": reward_text,
			"choices": [{"id": "continue", "label": "Stay with him a moment.", "text": ""}]
		}}
	return {"handled": true, "ok": false, "reason": "unknown_aldric_broken_vigil_choice"}


static func resolve_quest(simulation: WorldSimulation, resolution_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	if not has_enough_evidence(journal):
		return {"ok": false, "reason": "insufficient_evidence"}
	if not RESOLUTIONS.has(resolution_id):
		return {"ok": false, "reason": "unknown_resolution"}
	var state := journal.quest_state(QUEST_ID)
	if String(state.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	var proof_bonus := 2 if full_proof(journal) else 0
	var spec: Dictionary = RESOLUTIONS[resolution_id]
	var changes: Dictionary = spec.relationship.duplicate(true)
	changes["trust"] = int(changes.get("trust", 0)) + proof_bonus
	var recorded_resolution := journal.record_decision(QUEST_ID, "resolution", resolution_id)
	if not bool(recorded_resolution.get("ok", false)):
		return recorded_resolution
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return completed
	if resolution_id == "public_accountability":
		journal.adjust_faction_reputation("ironbond_company", -5.0, 10.0, "Aldric's Broken Vigil: public accountability")
		journal.adjust_npc_reputation("guildmaster_petra_voss", -5.0, 10.0, "Aldric's Broken Vigil: public record")
		journal.world_flags["aldric_broken_vigil_public_record"] = true
	elif resolution_id == "spare_patrol":
		journal.adjust_faction_reputation("ironbond_company", -3.0, 8.0, "Aldric's Broken Vigil: command held responsible")
		journal.world_flags["aldric_broken_vigil_rank_and_file_spared"] = true
	elif resolution_id == "buried_for_money":
		var player := simulation.get_character(simulation.player_character_id)
		if player != null:
			player.gold += REWARD_GOLD
		journal.adjust_faction_reputation("ironbond_company", 6.0, 10.0, "Aldric's Broken Vigil: evidence buried")
		journal.adjust_npc_reputation("guildmaster_petra_voss", 6.0, 10.0, "Aldric's Broken Vigil: quiet settlement")
		journal.world_flags["aldric_broken_vigil_evidence_buried"] = true
	elif resolution_id == "private_closure":
		journal.world_flags["aldric_broken_vigil_private_closure"] = true
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	if relationships != null:
		relationships.adjust(COMPANION_ID, changes, String(spec.reason))
	var xp_reward := XP_SIGNED_ORDER if full_proof(journal) else XP_INFERENCE
	journal.world_flags["aldric_broken_vigil_full_proof"] = full_proof(journal)
	return {"ok": true, "resolution_id": resolution_id, "line": String(spec.line), "xp_reward": xp_reward, "gold_reward": REWARD_GOLD if resolution_id == "buried_for_money" else 0, "full_proof": full_proof(journal)}


static func _completed_dialogue(state: Dictionary) -> Dictionary:
	var resolution_id := String(state.get("decisions", {}).get("resolution", ""))
	var lines := {
		"public_accountability": "“It is in the record now. That matters more than I expected. A vow should bind the person who speaks it — not become an excuse for everyone around them to stop keeping theirs.”",
		"spare_patrol": "“I keep thinking about those six soldiers. I'm glad we left their names out of it. Obedience can still be cowardice, but I had no right to decide that before I knew the order they were under.”",
		"private_closure": "“Some mornings I still wake up back at that post. Fewer than before. Truth did not fix it. It did make it mine to put down.”",
		"buried_for_money": "“I said I would stay. I did not say I would pretend that choice was harmless.”"
	}
	return {"body": String(lines.get(resolution_id, "We know what happened. That is something.")), "choices": [{"id": "continue", "label": "Understood."}]}


static func _party_capabilities(simulation: WorldSimulation) -> Array[String]:
	var capabilities: Array[String] = []
	var member_ids: Array[String] = simulation.get_party_member_ids()
	if not member_ids.has(simulation.player_character_id):
		member_ids.append(simulation.player_character_id)
	for member_id in member_ids:
		var member := simulation.get_character(member_id)
		if member == null:
			continue
		for skill_id in ["persuasion", "social_persuasion", "insight", "keen_insight", "stealth_rogue", "stealth_agility"]:
			if int(member.skills.get(skill_id, 0)) > 0:
				var capability := "persuasion" if skill_id in ["persuasion", "social_persuasion"] else ("insight" if skill_id in ["insight", "keen_insight"] else "stealth")
				if not capabilities.has(capability):
					capabilities.append(capability)
	return capabilities


static func _evidence_count(journal: CampaignJournal) -> int:
	if journal == null:
		return 0
	var decisions: Dictionary = journal.quest_state(QUEST_ID).get("decisions", {})
	var count := 0
	for clue_id in CLUES:
		if decisions.has("clue_" + clue_id):
			count += 1
	return count


static func _canonical_companion_id(character_id: String) -> String:
	return character_id.trim_prefix("companion_")


static func _failure(message: String) -> Dictionary:
	return {"handled": true, "ok": false, "dialogue": {
		"speaker": COMPANION_NAME, "text": message,
		"choices": [{"id": "continue", "label": "Continue.", "text": ""}]
	}}
