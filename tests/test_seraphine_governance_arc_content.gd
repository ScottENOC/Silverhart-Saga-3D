extends SceneTree

const ARC := preload("res://scripts/simulation/seraphine_governance_arc_content.gd")
const LOCAL_DIALOGUE := preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const QUEST_REGISTRY := preload("res://scripts/quests/campaign_quest_registry.gd")

var _failures := 0


func _initialize() -> void:
	_test_central_registry_registers_all_chapters()
	_test_dialogue_is_routed_through_shared_local_service()
	_test_counsel_gates_each_decision_and_effects_persist()
	_test_chapter_chain_and_queen_posture()
	_test_queen_decides_records_delegation_not_policy()
	_test_state_survives_campaign_journal_save_restore()
	if _failures > 0:
		push_error("%d Seraphine governance assertion(s) failed." % _failures)
		quit(1)
		return
	print("Seraphine governance arc tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	simulation.campaign_journal.seed_merchant_influence("ironbond_company", "silverhart_kingdom", 30.0)
	return simulation


func _open(simulation: WorldSimulation) -> Dictionary:
	return LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"royal_governance_open"})


func _consult(simulation: WorldSimulation, npc_id: String, counsel_key: String) -> void:
	var dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, npc_id)
	var choice_id := "royal_governance_consult:" + counsel_key
	var found := false
	for choice_value in dialogue.get("choices", []):
		if choice_value is Dictionary and String(choice_value.get("id", "")) == choice_id:
			found = true
			break
	_check(found, "%s should expose the active royal counsel topic" % npc_id)
	var result := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":choice_id})
	_check(bool(result.get("handled", false)) and bool(result.get("ok", false)), "%s consultation should be recorded" % counsel_key)


func _resolve(simulation: WorldSimulation, resolution_id: String) -> Dictionary:
	var result := _open(simulation)
	var choices: Array = result.get("dialogue", {}).get("choices", [])
	var found := false
	for choice_value in choices:
		if choice_value is Dictionary and String(choice_value.get("resolution_id", "")) == resolution_id:
			found = true
			break
	_check(found, "%s should be offered after both counsel consultations" % resolution_id)
	return LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"royal_governance_resolve","resolution_id":resolution_id})


func _test_central_registry_registers_all_chapters() -> void:
	var simulation := WorldSimulation.new()
	var result := QUEST_REGISTRY.register_definitions(simulation)
	_check(bool(result.get("ok", false)), "The central campaign quest registry accepts Seraphine arc definitions")
	for quest_id in [ARC.COMPANY, ARC.BORDER, ARC.SECRETS]:
		_check(simulation.campaign_journal.quest_definitions.has(quest_id), "The central registry registers %s before save restoration" % quest_id)
	simulation.free()


func _test_dialogue_is_routed_through_shared_local_service() -> void:
	var simulation := _simulation()
	var queen_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "queen_seraphine_corrin_human_female")
	_check(not queen_dialogue.is_empty(), "Queen Seraphine should expose her governance arc through the shared NPC dialogue route")
	var has_open := false
	for choice_value in queen_dialogue.get("choices", []):
		if choice_value is Dictionary and String(choice_value.get("id", "")) == "royal_governance_open":
			has_open = true
	_check(has_open, "Queen dialogue should add the source governance arc entry")
	var opened := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"royal_governance_open"})
	_check(bool(opened.get("handled", false)) and bool(opened.get("ok", false)), "The shared local choice resolver should start the first chapter")
	_check(String(simulation.campaign_journal.quest_state(ARC.COMPANY).get("status", "")) == "active", "The first chapter is owned by CampaignJournal")
	simulation.free()


func _test_counsel_gates_each_decision_and_effects_persist() -> void:
	var simulation := _simulation()
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var wren_approval_before := float(relationships.snapshot("wren_talbot").get("approval", 0.0))
	_open(simulation)
	var blocked := _resolve_without_counsel(simulation, "public_audit")
	_check(not bool(blocked.get("ok", false)), "A policy cannot be resolved before hearing both required counsel")
	_consult(simulation, "chancellor_merric_vane_human_male", "chancellor")
	_consult(simulation, "guildmaster_petra_voss_human_female", "petra")
	var result := _resolve(simulation, "public_audit")
	_check(bool(result.get("ok", false)), "Public audit should resolve after both consultations")
	_check(bool(result.get("chapter_completed", false)), "The outcome is returned as a completed governance chapter without suppressing its dialogue")
	var journal := simulation.campaign_journal
	_check(String(journal.quest_state(ARC.COMPANY).get("status", "")) == "completed", "The Crown and Company chapter completes in the journal")
	_check(is_equal_approx(journal.merchant_influence_for("ironbond_company", "silverhart_kingdom"), 22.0), "Public audit applies the source-linked merchant influence reduction")
	_check(is_equal_approx(journal.faction_standing("ironbond_company"), -10.0), "Public audit damages Ironbond standing")
	_check(is_equal_approx(journal.faction_standing("silverhart_kingdom"), 4.0), "Public audit improves Crown standing")
	var memory := RUNTIME_STORE.behaviour_memory_for(simulation)
	_check(memory.has_evidence("seraphine_governance_arc:public_audit"), "The selected policy is persistent player behaviour evidence")
	_check(is_equal_approx(memory.score_for("transparency"), 1.0), "The Queen's authored transparency tag is recorded")
	_check(ARC.posture(journal) == "rule_bound", "The Queen's posture reflects a restrained, procedural policy")
	_check(is_equal_approx(float(relationships.snapshot("wren_talbot").get("approval", 0.0)), wren_approval_before), "Companions outside the active party do not receive approval changes")
	simulation.free()


func _resolve_without_counsel(simulation: WorldSimulation, resolution_id: String) -> Dictionary:
	return LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"royal_governance_resolve","resolution_id":resolution_id})


func _test_chapter_chain_and_queen_posture() -> void:
	var simulation := _simulation()
	_open(simulation)
	_consult(simulation, "chancellor_merric_vane_human_male", "chancellor")
	_consult(simulation, "guildmaster_petra_voss_human_female", "petra")
	_resolve(simulation, "emergency_seizure")
	simulation.clock.set_world_seconds(43200.0)
	simulation.party_member_ids = ["companion_wren_talbot"]
	simulation.set_dialogue_perception_snapshot({"verified":true,"captured_at":43200.0,"recipients":{"wren_talbot":{"channels":["public"],"private_conversation_allowed":false,"privacy_level":0,"witnessed_choice":true}}})
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var wren_approval_before := float(relationships.snapshot("wren_talbot").get("approval", 0.0))
	_open(simulation)
	_check(String(simulation.campaign_journal.quest_state(ARC.BORDER).get("status", "")) == "active", "The Border Decree starts after the twelve-hour chapter delay")
	_consult(simulation, "commander_ysolde_hart_human_female", "hart")
	_consult(simulation, "elder_marta_wynfield_human_female", "marta")
	var border_result := _resolve(simulation, "collective_penalties")
	_check(border_result.get("party_reaction_presentation", {}).get("immediate", []).size() == 1, "A verified public witness receives the source-authored collective-penalties reaction")
	_check(is_equal_approx(float(relationships.snapshot("wren_talbot").get("approval", 0.0)), wren_approval_before - 5.0), "A companion present for the decision receives the authored approval change")
	_check(is_equal_approx(float(simulation.campaign_journal.region_stats.get("aldervale", {}).get("security", 50.0)), 63.0), "Collective penalties update Aldervale security through the campaign journal")
	simulation.clock.set_world_seconds(86400.0)
	_open(simulation)
	_check(String(simulation.campaign_journal.quest_state(ARC.SECRETS).get("status", "")) == "active", "What the Crown May Hide starts after the second twelve-hour delay")
	_consult(simulation, "court_wizard_thessaly_elf_female", "thessaly")
	_consult(simulation, "high_cleric_adelram_human_male", "adelram")
	var final_result := _resolve(simulation, "royal_secrets")
	_check(bool(final_result.get("ok", false)), "The final governance chapter resolves")
	_check(ARC.posture(simulation.campaign_journal) == "ruthless", "Repeated centralising choices produce the source ruthless posture")
	var queen_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "queen_seraphine_corrin_human_female")
	var has_alignment := false
	for choice_value in queen_dialogue.get("choices", []):
		if choice_value is Dictionary and String(choice_value.get("id", "")) == "royal_governance_alignment":
			has_alignment = true
	_check(has_alignment, "The final chapter unlocks the political alignment conversation")
	var alignment := LOCAL_DIALOGUE.resolve_choice(simulation, {"id":"royal_governance_alignment:crown_loyalist"})
	_check(bool(alignment.get("ok", false)), "The player can remain loyal to a ruthless Queen")
	_check(String(ARC.state_for(simulation.campaign_journal).get("alignment", "")) == "crown_loyalist", "The selected alignment persists")
	var revisited := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "queen_seraphine_corrin_human_female")
	var can_revisit := false
	for choice_value in revisited.get("choices", []):
		if choice_value is Dictionary and String(choice_value.get("id", "")) == "royal_governance_alignment" and String(choice_value.get("label", "")) == "Where do we stand now?":
			can_revisit = true
	_check(can_revisit, "The player can revisit the Queen's political alignment conversation")
	simulation.free()


func _test_queen_decides_records_delegation_not_policy() -> void:
	var simulation := _simulation()
	_open(simulation)
	_consult(simulation, "chancellor_merric_vane_human_male", "chancellor")
	_consult(simulation, "guildmaster_petra_voss_human_female", "petra")
	var result := _resolve(simulation, "queen_decides")
	_check(bool(result.get("ok", false)), "The player can delegate the decision to Seraphine")
	var memory := RUNTIME_STORE.behaviour_memory_for(simulation)
	_check(memory.has_evidence("seraphine_governance_arc:queen_decides"), "Delegation has its own stable evidence record")
	_check(is_equal_approx(memory.score_for("delegates_judgement"), 1.0), "Delegation records trust in the Queen")
	_check(is_equal_approx(memory.score_for("centralising"), 0.0), "The Queen's autonomous policy is not attributed to the player")
	_check(result.get("party_reaction_presentation", {}).get("immediate", []).is_empty(), "Delegation does not fabricate a direct policy interjection")
	simulation.free()


func _test_state_survives_campaign_journal_save_restore() -> void:
	var simulation := _simulation()
	_open(simulation)
	_consult(simulation, "chancellor_merric_vane_human_male", "chancellor")
	_consult(simulation, "guildmaster_petra_voss_human_female", "petra")
	_resolve(simulation, "brokered_limits")
	var saved := simulation.campaign_journal.to_dict()
	var restored := CampaignJournal.new()
	ARC.can_start(simulation, ARC.BORDER) # Ensure definitions are registered on the source journal.
	for quest_id in [ARC.COMPANY, ARC.BORDER, ARC.SECRETS]:
		# The public definition catalogue is data-only and can be re-registered after loading.
		var state: Dictionary = simulation.campaign_journal.quest_definitions.get(quest_id, {}) as Dictionary
		if not state.is_empty():
			restored.register_quest_definition(state)
	restored.load_dict(saved)
	_check(ARC.state_for(restored).get("policies", {}).get("ironbondPolicy", "") == "brokered_limits", "Queen policy state survives CampaignJournal save/restore")
	_check(String(restored.quest_state(ARC.COMPANY).get("status", "")) == "completed", "Chapter completion survives CampaignJournal save/restore")
	simulation.free()
