extends SceneTree

var _failures: int = 0

const COMPANION_DIALOGUE = preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")
const QUEST_REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")


func _initialize() -> void:
	_test_authored_fenn_quest_data()
	_test_clue_gates_and_managed_spillway()
	_test_compensation_cost_is_atomic()
	_test_fenn_resolution_branches()
	_test_fenn_dialogue_integration()
	_test_reyna_empty_blind_source_data_and_resolution()
	_test_reyna_empty_blind_dialogue_integration()
	_test_alden_uncounted_source_data_and_resolution()
	_test_alden_uncounted_dialogue_integration()
	if _failures > 0:
		push_error("%d companion prerequisite quest assertion(s) failed." % _failures)
		quit(1)
		return
	print("Companion prerequisite quest tests passed.")
	quit(0)


func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _new_chain_state() -> Variant:
	var script: Script = load("res://scripts/simulation/companion_quest_chain_state.gd") as Script
	if script == null or not script.can_instantiate():
		_failures += 1
		push_error("Companion quest chain state script failed to load or cannot be instantiated.")
		return null
	return script.new()


func _new_fenn_journal(chains: Variant) -> CampaignJournal:
	var journal := CampaignJournal.new()
	chains.register_quest_definitions(journal)
	return journal


func _start_fenn(chains: Variant, journal: CampaignJournal, relationships: CompanionRelationshipState) -> Dictionary:
	var party_ids: Array[String] = ["fenn_oakheart"]
	return chains.start_prerequisite("fenn_living_boundary", journal, party_ids, relationships, 1000.0)


func _add_fenn_required_clues(chains: Variant, journal: CampaignJournal) -> void:
	chains.add_prerequisite_clue("fenn_living_boundary", "flooded_pasture", "Old Mac", journal, 1100.0)
	chains.add_prerequisite_clue("fenn_living_boundary", "young_marsh", "Elder Nessa Wren", journal, 1200.0)


func _test_authored_fenn_quest_data() -> void:
	var chains: Variant = _new_chain_state()
	if chains == null:
		return
	var quest: Dictionary = chains.prerequisite_for("fenn_living_boundary")
	_check(not quest.is_empty(), "The Living Boundary is loaded from source-authored quest data")
	_check(String(quest.get("title", "")) == "The Living Boundary")
	_check(String(quest.get("clues", {}).get("young_marsh", {}).get("text", "")).contains("medicinal plants"), "The authored habitat evidence is preserved")
	_check(quest.get("resolutions", {}).size() == 4, "All four authored resolution paths are present")
	_check(quest.get("clues", {}).has("old_channel"), "The optional hydrology clue is retained")
	_check(float(quest.get("initial_relationship", {}).get("familiarity", 0.0)) == 15.0 and float(quest.get("initial_relationship", {}).get("trust", 0.0)) == 18.0 and float(quest.get("initial_relationship", {}).get("approval", 0.0)) == 55.0, "Fenn authored starting relationship is retained")
	_check(float(quest.get("initial_arc", {}).get("stewardship", 0.0)) == -15.0 and float(quest.get("initial_arc", {}).get("independence", 0.0)) == -20.0, "Fenn authored starting character arc is retained")
	_check(int(quest.get("xp", 0)) == 300, "The source-authored 300 XP reward is retained")
	_check(String(quest.get("automatic_clue_source", "")).contains("grove spring"), "The automatic changed-flow clue retains its authored source")


func _test_clue_gates_and_managed_spillway() -> void:
	var chains: Variant = _new_chain_state()
	if chains == null:
		return
	var journal := _new_fenn_journal(chains)
	var relationships := CompanionRelationshipState.new()
	var absent_party: Array[String] = []
	var unavailable: Dictionary = chains.start_prerequisite("fenn_living_boundary", journal, absent_party, relationships, 1000.0)
	_check(String(unavailable.get("reason", "")) == "companion_not_in_party")
	var started: Dictionary = _start_fenn(chains, journal, relationships)
	_check(bool(started.get("ok", false)))
	var quest_state := journal.quest_state("fenn_living_boundary")
	_check(quest_state.get("clues", {}).has("changed_flow"), "Opening automatically records the changed drainage clue")
	var opening_relationship := relationships.snapshot("fenn_oakheart")
	_check(float(opening_relationship.get("familiarity", 0.0)) == 18.0 and float(opening_relationship.get("trust", 0.0)) == 18.0 and float(opening_relationship.get("approval", 0.0)) == 55.0, "Fenn receives his authored starting relationship plus the opening conversation")
	var opening_arc: Dictionary = chains.arc_states.get("fenn_oakheart", {})
	_check(float(opening_arc.get("stewardship", 0.0)) == -15.0 and float(opening_arc.get("independence", 0.0)) == -20.0, "Fenn authored arc starts at source values")
	_check(not chains.can_resolve_prerequisite("fenn_living_boundary", journal))
	chains.add_prerequisite_clue("fenn_living_boundary", "flooded_pasture", "Old Mac", journal, 1100.0)
	_check(not chains.can_resolve_prerequisite("fenn_living_boundary", journal), "Both affected parties must be heard")
	chains.add_prerequisite_clue("fenn_living_boundary", "young_marsh", "Elder Nessa Wren", journal, 1200.0)
	_check(chains.can_resolve_prerequisite("fenn_living_boundary", journal))
	var denied_channel: Dictionary = chains.add_prerequisite_clue("fenn_living_boundary", "old_channel", "Untrained inspection", journal, 1300.0)
	_check(String(denied_channel.get("reason", "")) == "skill_gate_not_met", "The optional old-channel clue requires Nature or Perception")
	var nature_capabilities: Array[String] = ["nature"]
	var discovered_channel: Dictionary = chains.add_prerequisite_clue("fenn_living_boundary", "old_channel", "Nature skill", journal, 1300.0, nature_capabilities)
	_check(bool(discovered_channel.get("changed", false)))
	var player := CharacterState.new("player", "Player")
	var result: Dictionary = chains.resolve_prerequisite("fenn_living_boundary", "managed_spillway", journal, relationships, 1400.0, player)
	_check(bool(result.get("ok", false)))
	_check(String(result.get("line", "")).contains("Not restored. Not untouched. Managed."), "Hydrology knowledge changes the authored resolution line")
	_check(float(result.get("arc_state", {}).get("stewardship", 0.0)) == -3.0)
	_check(float(result.get("arc_state", {}).get("independence", 0.0)) == -7.0)
	_check(int(result.get("xp_reward", 0)) == 300, "The Living Boundary awards its source-authored 300 XP")
	_check(float(journal.npc_standings.get("old_mac_human_male", 0.0)) == 6.0)
	_check(float(journal.npc_standings.get("elder_nessa_wren_elf_female", 0.0)) == 6.0)
	_check(bool(result.get("outcome_flags", {}).get("managed_flow", false)))
	_check(String(journal.quest_state("fenn_living_boundary").get("status", "")) == "completed")


func _test_compensation_cost_is_atomic() -> void:
	var chains: Variant = _new_chain_state()
	if chains == null:
		return
	var journal := _new_fenn_journal(chains)
	var relationships := CompanionRelationshipState.new()
	_start_fenn(chains, journal, relationships)
	_add_fenn_required_clues(chains, journal)
	var player := CharacterState.new("player", "Player")
	player.gold = 40
	var options: Array[Dictionary] = chains.prerequisite_resolution_options("fenn_living_boundary", player)
	var compensation: Dictionary = {}
	for option in options:
		if String(option.get("id", "")) == "compensate_preserve":
			compensation = option
	_check(not bool(compensation.get("available", true)), "The compensation choice is disabled when the player cannot afford it")
	var insufficient: Dictionary = chains.resolve_prerequisite("fenn_living_boundary", "compensate_preserve", journal, relationships, 1500.0, player)
	_check(String(insufficient.get("reason", "")) == "insufficient_gold")
	_check(player.gold == 40, "Failed resolution does not spend gold")
	_check(String(journal.quest_state("fenn_living_boundary").get("status", "")) == "active")
	player.gold = 60
	var completed: Dictionary = chains.resolve_prerequisite("fenn_living_boundary", "compensate_preserve", journal, relationships, 1600.0, player)
	_check(bool(completed.get("ok", false)))
	_check(player.gold == 0, "The 60 gold compensation is deducted exactly once")
	_check(bool(completed.get("outcome_flags", {}).get("compensated_farm", false)))


func _test_reyna_empty_blind_source_data_and_resolution() -> void:
	var chains: Variant = _new_chain_state()
	if chains == null:
		return
	var definition: Dictionary = chains.prerequisite_for("reyna_empty_blind")
	_check(not definition.is_empty(), "The Empty Blind is loaded from source-authored prerequisite data")
	_check(String(definition.get("title", "")) == "The Empty Blind")
	_check(definition.get("clues", {}).size() == 4, "All four source clues are present")
	_check(definition.get("resolutions", {}).size() == 4, "All four source resolution paths are present")
	_check(definition.get("confront_clues", []).size() == 3, "Tamsin can only be confronted after the three investigation clues")
	_check(float(definition.get("initial_arc", {}).get("interdependence", 0.0)) == -25.0)
	_check(float(definition.get("initial_arc", {}).get("institutionalTrust", 0.0)) == -20.0)

	var journal := CampaignJournal.new()
	chains.register_quest_definitions(journal)
	var relationships := CompanionRelationshipState.new()
	relationships.ensure("reyna_fletcher", "feminine")
	var no_party: Array[String] = []
	var denied: Dictionary = chains.start_prerequisite("reyna_empty_blind", journal, no_party, relationships, 1000.0)
	_check(String(denied.get("reason", "")) == "companion_not_in_party", "The first Reyna personal quest requires her to be recruited")
	var party_ids: Array[String] = ["reyna_fletcher"]
	var started: Dictionary = chains.start_prerequisite("reyna_empty_blind", journal, party_ids, relationships, 1000.0)
	_check(bool(started.get("ok", false)), "Reyna can start The Empty Blind once she is in the party")
	var relationship := relationships.snapshot("reyna_fletcher")
	_check(float(relationship.get("approval", 0.0)) == 55.0, "The authored starting approval is applied only to a fresh relationship")
	_check(float(relationship.get("trust", 0.0)) == 20.0, "The authored starting trust is preserved")
	_check(float(relationship.get("familiarity", 0.0)) == 19.0, "Opening the quest also records the source conversation familiarity")
	var arc: Dictionary = chains.arc_states.get("reyna_fletcher", {})
	_check(float(arc.get("interdependence", 0.0)) == -25.0)
	_check(float(arc.get("institutionalTrust", 0.0)) == -20.0)
	var quest_state := journal.quest_state("reyna_empty_blind")
	_check(quest_state.get("clues", {}).has("frontier_fletching"), "The recovered border arrows are the automatic opening clue")
	_check(String(quest_state.get("clues", {}).get("frontier_fletching", {}).get("source", "")) == "border-raider gear")

	var prior_journal := CampaignJournal.new()
	chains.register_quest_definitions(prior_journal)
	var prior_relationships := CompanionRelationshipState.new()
	prior_relationships.ensure("reyna_fletcher", "feminine")
	prior_relationships.record_event("reyna_fletcher", "prior_player_choice", {"approval":12}, "pre-existing player-earned approval")
	var prior_started: Dictionary = chains.start_prerequisite("reyna_empty_blind", prior_journal, party_ids, prior_relationships, 1500.0)
	_check(bool(prior_started.get("ok", false)))
	var preserved := prior_relationships.snapshot("reyna_fletcher")
	_check(float(preserved.get("approval", 0.0)) == 62.0, "Reyna's authored start never overwrites prior approval")
	_check(float(preserved.get("trust", 0.0)) == 10.0, "Reyna's authored start never overwrites a relationship with prior history")

	_check(not chains.can_confront_prerequisite("reyna_empty_blind", journal))
	chains.add_prerequisite_clue("reyna_empty_blind", "missing_trackers", "Quartermaster Voss", journal, 1100.0)
	_check(not chains.can_confront_prerequisite("reyna_empty_blind", journal))
	chains.add_prerequisite_clue("reyna_empty_blind", "leaked_routes", "Commander Hart", journal, 1200.0)
	_check(chains.can_confront_prerequisite("reyna_empty_blind", journal), "The three source investigation clues unlock the hunting blind")
	_check(not chains.can_resolve_prerequisite("reyna_empty_blind", journal), "Tamsin's coercion account is required before the four-way resolution")
	chains.add_prerequisite_clue("reyna_empty_blind", "coercion", "Tamsin Vale", journal, 1300.0)
	_check(chains.can_resolve_prerequisite("reyna_empty_blind", journal))

	var player := CharacterState.new("player", "Player")
	var resolved: Dictionary = chains.resolve_prerequisite("reyna_empty_blind", "witness_deal", journal, relationships, 1400.0, player)
	_check(bool(resolved.get("ok", false)), "The witness-deal resolution completes the quest")
	_check(String(journal.quest_state("reyna_empty_blind").get("status", "")) == "completed")
	_check(bool(resolved.get("outcome_flags", {}).get("trackers_protected", false)))
	_check(float(resolved.get("arc_state", {}).get("interdependence", 0.0)) == -10.0)
	_check(float(resolved.get("arc_state", {}).get("institutionalTrust", 0.0)) == -8.0)
	var after_relationship := relationships.snapshot("reyna_fletcher")
	_check(float(after_relationship.get("approval", 0.0)) == 65.0)
	_check(float(after_relationship.get("trust", 0.0)) == 32.0)
	_check(float(after_relationship.get("friendship", 0.0)) == 24.0)
	_check(float(after_relationship.get("romantic_bond", 0.0)) == 3.0)
	_check(float(after_relationship.get("attraction", 0.0)) == 13.0)

	var expected_flags := {
		"turn_in":"trackers_prosecuted",
		"double_agent":"double_agents",
		"let_disappear":"trackers_escaped"
	}
	for resolution_id_value in expected_flags:
		var resolution_id := String(resolution_id_value)
		var branch_chain: Variant = _new_chain_state()
		var branch_journal := CampaignJournal.new()
		branch_chain.register_quest_definitions(branch_journal)
		var branch_relationships := CompanionRelationshipState.new()
		branch_relationships.ensure("reyna_fletcher", "feminine")
		var branch_party: Array[String] = ["reyna_fletcher"]
		var branch_started: Dictionary = branch_chain.start_prerequisite("reyna_empty_blind", branch_journal, branch_party, branch_relationships, 10.0)
		_check(bool(branch_started.get("ok", false)))
		for clue_id in ["missing_trackers", "leaked_routes", "coercion"]:
			branch_chain.add_prerequisite_clue("reyna_empty_blind", clue_id, "source test", branch_journal, 20.0)
		var branch_result: Dictionary = branch_chain.resolve_prerequisite("reyna_empty_blind", resolution_id, branch_journal, branch_relationships, 30.0)
		_check(bool(branch_result.get("ok", false)), "The %s source resolution remains available." % resolution_id)
		_check(bool(branch_result.get("outcome_flags", {}).get(String(expected_flags[resolution_id]), false)), "The %s world outcome flag is recorded." % resolution_id)

	var saved_journal := journal.to_dict()
	var restored_journal := CampaignJournal.new()
	chains.register_quest_definitions(restored_journal)
	restored_journal.load_dict(saved_journal)
	var saved_chain: Dictionary = chains.to_dict()
	var restored_chain: Variant = _new_chain_state()
	restored_chain.from_dict(saved_chain)
	_check(String(restored_journal.quest_state("reyna_empty_blind").get("status", "")) == "completed", "The clue and resolution state survives journal save/restore")
	_check(float(restored_chain.arc_states.get("reyna_fletcher", {}).get("interdependence", 0.0)) == -10.0, "Reyna's character arc survives companion runtime save/restore")


func _test_reyna_empty_blind_dialogue_integration() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var reyna := CharacterState.new("reyna_fletcher", "Reyna Fletcher")
	simulation.register_character(reyna)
	simulation.set_meta("border_war_sally_active", true)
	simulation.clock.world_seconds = 365.0 * 86400.0
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	_check(bool(registration.get("ok", false)), "The campaign registry loads the prerequisite quest data")
	var pre_recruitment_conversation := COMPANION_DIALOGUE.conversation_for_companion(simulation, "reyna_fletcher")
	var premature_empty_blind := false
	for choice_value in pre_recruitment_conversation.get("choices", []):
		var choice: Dictionary = choice_value
		if String(choice.get("id", "")) == "reyna_empty_blind_start":
			premature_empty_blind = true
	_check(not premature_empty_blind, "The Empty Blind is never offered before Reyna joins the party")
	reyna.side = "player"
	if not simulation.party_member_ids.has("reyna_fletcher"):
		simulation.party_member_ids.append("reyna_fletcher")
	var conversation := COMPANION_DIALOGUE.conversation_for_companion(simulation, "reyna_fletcher")
	var start_choice_found := false
	for choice_value in conversation.get("choices", []):
		var choice: Dictionary = choice_value
		if String(choice.get("id", "")) == "reyna_empty_blind_start":
			start_choice_found = true
	_check(start_choice_found, "Reyna offers The Empty Blind when border-war context exists and she is in the party")

	var opened: Dictionary = COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id":"reyna_empty_blind_start"})
	_check(bool(opened.get("handled", false)) and bool(opened.get("ok", false)), "The existing companion choice resolver starts the quest")
	_check(String(opened.get("dialogue", {}).get("speaker", "")) == "Reyna Fletcher")
	var voss: Dictionary = COMPANION_DIALOGUE.consult_for_actor(simulation, "border_war_quartermaster", "Quartermaster Voss")
	_check(bool(voss.get("ok", false)) and String(voss.get("text", "")).contains("Tamsin Vale"), "The quartermaster interaction records the missing trackers clue")
	var hart: Dictionary = COMPANION_DIALOGUE.consult_for_actor(simulation, "northwatch_commander", "Commander Hart")
	_check(bool(hart.get("ok", false)) and String(hart.get("text", "")).contains("patrol maps"), "The commander interaction records the leaked routes clue")
	var approach: Dictionary = COMPANION_DIALOGUE.reyna_empty_blind_proximity_action(simulation, true)
	_check(String(approach.get("action", "")) == "spawn_tamsin", "The hunting-blind proximity API requests Tamsin only after all three investigation clues")
	var spawn_recorded := COMPANION_DIALOGUE.record_reyna_empty_blind_tamsin_spawned(simulation)
	_check(bool(spawn_recorded.get("ok", false)), "The world adapter can acknowledge a successful Tamsin spawn")
	var duplicate_approach := COMPANION_DIALOGUE.reyna_empty_blind_proximity_action(simulation, true)
	_check(String(duplicate_approach.get("action", "")) == "none", "The same Tamsin encounter cannot be requested repeatedly")
	var tamsin: Dictionary = COMPANION_DIALOGUE.consult_for_actor(simulation, "tamsin_vale", "Tamsin Vale")
	_check(bool(tamsin.get("ok", false)) and String(tamsin.get("actor", "")) == "Reyna Fletcher", "Tamsin's confession is presented through Reyna")
	var ready_conversation := COMPANION_DIALOGUE.conversation_for_companion(simulation, "reyna_fletcher")
	var resolution_choice_found := false
	for choice_value in ready_conversation.get("choices", []):
		var choice: Dictionary = choice_value
		if String(choice.get("id", "")) == "reyna_empty_blind_resolve":
			resolution_choice_found = true
	_check(resolution_choice_found, "The four resolutions are offered after Tamsin's confession")
	var resolved: Dictionary = COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {
		"id":"reyna_empty_blind_resolve",
		"resolution_id":"witness_deal"
	})
	_check(bool(resolved.get("handled", false)) and bool(resolved.get("ok", false)))
	var aftermath: Dictionary = COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id":"reyna_empty_blind_aftermath_prompt"})
	_check(bool(aftermath.get("handled", false)) and bool(aftermath.get("ok", false)), "The post-quest relationship conversation is reachable")
	var relationships := CompanionCampaignRuntimeStore.relationship_state_for(simulation)
	var changed: Dictionary = relationships.set_romance_state("reyna_fletcher", "friends_by_choice", "test transition")
	_check(bool(changed.get("ok", false)))
	_check(String(relationships.snapshot("reyna_fletcher").get("romance_state", "")) == "friends_by_choice")
	var relationship_snapshot := relationships.to_dict()
	var restored_relationships := CompanionRelationshipState.new()
	restored_relationships.load_dict(relationship_snapshot)
	_check(String(restored_relationships.snapshot("reyna_fletcher").get("romance_state", "")) == "friends_by_choice", "The authored romance state survives relationship save/restore")
	simulation.free()



func _test_alden_uncounted_source_data_and_resolution() -> void:
	var chains: Variant = _new_chain_state()
	if chains == null:
		return
	var definition: Dictionary = chains.prerequisite_for("alden_uncounted")
	_check(not definition.is_empty(), "The Uncounted is loaded from source-authored prerequisite data")
	_check(String(definition.get("title", "")) == "The Uncounted")
	_check(definition.get("clues", {}).size() == 5, "All five source clues, including the optional necromancy parallel, are present")
	_check(definition.get("required_clues", []).size() == 3, "The three records required by the source quest gate resolution")
	_check(definition.get("resolutions", {}).size() == 4, "All four source resolution paths are present")
	_check(float(definition.get("initial_relationship", {}).get("trust", 0.0)) == 28.0)
	_check(float(definition.get("initial_arc", {}).get("engagement", 0.0)) == -20.0)
	_check(float(definition.get("initial_arc", {}).get("particularity", 0.0)) == -25.0)

	var journal := CampaignJournal.new()
	chains.register_quest_definitions(journal)
	var relationships := CompanionRelationshipState.new()
	relationships.ensure("brother_alden", "masculine")
	var no_party: Array[String] = []
	var denied: Dictionary = chains.start_prerequisite("alden_uncounted", journal, no_party, relationships, 1000.0)
	_check(String(denied.get("reason", "")) == "companion_not_in_party", "Alden's first personal quest requires him to be recruited")
	var party_ids: Array[String] = ["brother_alden"]
	var started: Dictionary = chains.start_prerequisite("alden_uncounted", journal, party_ids, relationships, 1000.0)
	_check(bool(started.get("ok", false)), "Alden can start The Uncounted once he is in the party")
	var quest_state := journal.quest_state("alden_uncounted")
	_check(quest_state.get("clues", {}).has("alden_memory"), "Alden's memory is the automatic opening clue")
	var relationship := relationships.snapshot("brother_alden")
	_check(float(relationship.get("approval", 0.0)) == 58.0, "The authored starting approval is applied to a fresh relationship")
	_check(float(relationship.get("trust", 0.0)) == 28.0, "The authored starting trust is applied")
	_check(float(relationship.get("familiarity", 0.0)) == 21.0, "Opening the quest records the source conversation familiarity")

	chains.add_prerequisite_clue("alden_uncounted", "garrison_roll", "Commander Hart", journal, 1100.0)
	_check(not chains.can_resolve_prerequisite("alden_uncounted", journal), "The quartermaster and cathedral records are still required")
	chains.add_prerequisite_clue("alden_uncounted", "quartermaster_names", "Rurik Voss", journal, 1200.0)
	_check(not chains.can_resolve_prerequisite("alden_uncounted", journal), "The missing burial receipt is still required")
	chains.add_prerequisite_clue("alden_uncounted", "cathedral_receipt", "High Cleric Adelram", journal, 1300.0)
	_check(chains.can_resolve_prerequisite("alden_uncounted", journal), "The three required records unlock the four-way resolution")
	var optional_clue := chains.add_prerequisite_clue("alden_uncounted", "necromancy_parallel", "Vessel-Seeker investigation", journal, 1350.0)
	_check(bool(optional_clue.get("ok", false)), "The necromancy link can be recorded without becoming a required clue")

	var player := CharacterState.new("player", "Player")
	var resolutions := ["restore_names", "quiet_memorial", "hunt_missing", "rites_over_names"]
	for resolution_id in resolutions:
		var branch_chain: Variant = _new_chain_state()
		var branch_journal := CampaignJournal.new()
		branch_chain.register_quest_definitions(branch_journal)
		var branch_relationships := CompanionRelationshipState.new()
		branch_relationships.ensure("brother_alden", "masculine")
		var branch_party: Array[String] = ["brother_alden"]
		var branch_started := branch_chain.start_prerequisite("alden_uncounted", branch_journal, branch_party, branch_relationships, 10.0)
		_check(bool(branch_started.get("ok", false)))
		for clue_id in ["garrison_roll", "quartermaster_names", "cathedral_receipt"]:
			branch_chain.add_prerequisite_clue("alden_uncounted", clue_id, "source test", branch_journal, 20.0)
		var branch_result: Dictionary = branch_chain.resolve_prerequisite("alden_uncounted", resolution_id, branch_journal, branch_relationships, 30.0, player)
		_check(bool(branch_result.get("ok", false)), "The %s source resolution remains available." % resolution_id)
		_check(String(branch_journal.quest_state("alden_uncounted").get("status", "")) == "completed")
		if resolution_id == "hunt_missing":
			_check(bool(branch_result.get("outcome_flags", {}).get("alden_necromancer_body_trail", false)), "Hunt Missing records the necromancer body-trail outcome")
	_check(String(journal.quest_state("alden_uncounted").get("status", "")) == "active", "Independent resolution branches do not mutate the original test journal")


func _test_alden_uncounted_dialogue_integration() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var alden := CharacterState.new("brother_alden", "Brother Alden")
	alden.side = "player"
	simulation.register_character(alden)
	var reyna := CharacterState.new("reyna_fletcher", "Reyna Fletcher")
	reyna.side = "player"
	simulation.register_character(reyna)
	for companion_id in ["brother_alden", "reyna_fletcher"]:
		if not simulation.party_member_ids.has(companion_id):
			simulation.party_member_ids.append(companion_id)
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	_check(bool(registration.get("ok", false)), "The campaign registry loads Alden's prerequisite quest data")
	var pre_start := COMPANION_DIALOGUE.conversation_for_companion(simulation, "brother_alden")
	var start_found := false
	for choice_value in pre_start.get("choices", []):
		var option: Dictionary = choice_value
		if String(option.get("id", "")) == "alden_uncounted_start":
			start_found = true
	_check(start_found, "Alden offers The Uncounted when he is in the party")
	var reyna_opened: Dictionary = COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id":"reyna_empty_blind_start"})
	_check(bool(reyna_opened.get("handled", false)) and bool(reyna_opened.get("ok", false)), "The overlapping Reyna quest can be active alongside Alden’s")
	var opened: Dictionary = COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id":"alden_uncounted_start"})
	_check(bool(opened.get("handled", false)) and bool(opened.get("ok", false)), "The companion dialogue resolver starts The Uncounted")
	_check(String(opened.get("dialogue", {}).get("speaker", "")) == "Brother Alden")
	var hart: Dictionary = COMPANION_DIALOGUE.consult_for_actor(simulation, "northwatch_commander", "Commander Hart")
	_check(bool(hart.get("ok", false)) and hart.get("clue_ids", []).has("garrison_roll") and hart.get("clue_ids", []).has("leaked_routes"), "Hart’s shared conversation records both Alden’s memorial clue and Reyna’s route clue")
	var voss: Dictionary = COMPANION_DIALOGUE.consult_for_actor(simulation, "border_war_quartermaster", "Rurik Voss")
	_check(bool(voss.get("ok", false)) and voss.get("clue_ids", []).has("quartermaster_names") and voss.get("clue_ids", []).has("missing_trackers"), "Voss’s shared conversation records both Alden’s names and Reyna’s missing trackers")
	var adelram: Dictionary = COMPANION_DIALOGUE.consult_for_actor(simulation, "high_cleric_adelram", "High Cleric Adelram")
	_check(bool(adelram.get("ok", false)) and String(adelram.get("clue_id", "")) == "cathedral_receipt", "Adelram’s consultation records the missing burial receipt")
	var ready_conversation := COMPANION_DIALOGUE.conversation_for_companion(simulation, "brother_alden")
	var resolution_found := false
	for choice_value in ready_conversation.get("choices", []):
		var option: Dictionary = choice_value
		if String(option.get("id", "")) == "alden_uncounted_resolve":
			resolution_found = true
	_check(resolution_found, "Alden offers the four resolutions after all three records are checked")
	var resolved: Dictionary = COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {
		"id":"alden_uncounted_resolve",
		"resolution_id":"hunt_missing"
	})
	_check(bool(resolved.get("handled", false)) and bool(resolved.get("ok", false)), "The companion dialogue resolver completes the selected outcome")
	_check(bool(resolved.get("quest_completed", false)))
	_check(String(simulation.campaign_journal.quest_state("alden_uncounted").get("status", "")) == "completed")
	_check(String(simulation.campaign_journal.quest_state("alden_uncounted").get("outcome_flags", {}).get("alden_necromancer_body_trail", false)) == "true" or bool(simulation.campaign_journal.quest_state("alden_uncounted").get("outcome_flags", {}).get("alden_necromancer_body_trail", false)), "The missing-body outcome is persisted in the campaign journal")
	var saved_journal := simulation.campaign_journal.to_dict()
	var restored := WorldSimulation.new()
	restored.register_character(CharacterState.new("player", "Player"))
	QUEST_REGISTRY.register_definitions(restored)
	restored.campaign_journal.load_dict(saved_journal)
	_check(String(restored.campaign_journal.quest_state("alden_uncounted").get("status", "")) == "completed", "Alden's quest resolution survives journal save/restore")
	simulation.free()
	restored.free()


func _test_fenn_resolution_branches() -> void:
	for resolution_id in ["preserve_marsh", "drain_marsh"]:
		var chains: Variant = _new_chain_state()
		if chains == null:
			return
		var journal := _new_fenn_journal(chains)
		var relationships := CompanionRelationshipState.new()
		_start_fenn(chains, journal, relationships)
		_add_fenn_required_clues(chains, journal)
		var result: Dictionary = chains.resolve_prerequisite("fenn_living_boundary", resolution_id, journal, relationships, 1700.0)
		_check(bool(result.get("ok", false)), "Fenn's %s resolution should complete." % resolution_id)
		_check(String(journal.quest_state("fenn_living_boundary").get("status", "")) == "completed")
		if resolution_id == "preserve_marsh":
			_check(bool(result.get("outcome_flags", {}).get("marsh_preserved", false)) and not bool(result.get("outcome_flags", {}).get("pasture_protected", true)))
			_check(float(result.get("arc_state", {}).get("stewardship", 0.0)) == -30.0)
		else:
			_check(bool(result.get("outcome_flags", {}).get("pasture_protected", false)) and not bool(result.get("outcome_flags", {}).get("marsh_preserved", true)))
			_check(float(result.get("arc_state", {}).get("stewardship", 0.0)) == 3.0)


func _test_fenn_dialogue_integration() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.skills["knowledge_nature"] = 1
	simulation.register_character(player)
	var fenn := CharacterState.new("fenn_oakheart", "Fenn Oakheart")
	fenn.side = "player"
	simulation.register_character(fenn)
	simulation.party_member_ids.append("fenn_oakheart")
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	_check(bool(registration.get("ok", false)), "The campaign registry loads Fenn's prerequisite quest data")

	var conversation := COMPANION_DIALOGUE.conversation_for_companion(simulation, "fenn_oakheart")
	var offer_found := false
	for offer_choice_value in conversation.get("choices", []):
		var conversation_choice: Dictionary = offer_choice_value
		if String(conversation_choice.get("id", "")) == "fenn_living_boundary_offer":
			offer_found = true
	_check(offer_found, "Fenn offers The Living Boundary when he is in the party")
	var relationships := CompanionCampaignRuntimeStore.relationship_state_for(simulation)
	var authored_start := relationships.snapshot("fenn_oakheart")
	_check(float(authored_start.get("familiarity", 0.0)) >= 15.0 and float(authored_start.get("trust", 0.0)) == 18.0 and float(authored_start.get("approval", 0.0)) == 55.0, "Fenn's authored relationship baseline is established before the quest opens")
	var chain := CompanionCampaignRuntimeStore.quest_chain_state_for(simulation)
	_check(float(chain.arc_states.get("fenn_oakheart", {}).get("stewardship", 0.0)) == -15.0 and float(chain.arc_states.get("fenn_oakheart", {}).get("independence", 0.0)) == -20.0, "Fenn's character arc is initialized when he joins the party")

	var opened: Dictionary = COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id": "fenn_living_boundary_offer"})
	_check(bool(opened.get("handled", false)) and bool(opened.get("ok", false)), "Fenn's opening choice starts the quest")
	_check(String(opened.get("dialogue", {}).get("speaker", "")) == "Fenn Oakheart")
	var opening_choices: Array = opened.get("dialogue", {}).get("choices", [])
	var old_channel_offer_found := false
	for choice_value in opening_choices:
		if String(choice_value.get("id", "")) == "fenn_living_boundary_old_channel":
			old_channel_offer_found = true
	_check(old_channel_offer_found, "Nature-trained party members receive the optional old-channel opening choice")
	var optional_channel: Dictionary = COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id": "fenn_living_boundary_old_channel"})
	_check(bool(optional_channel.get("handled", false)) and bool(optional_channel.get("ok", false)), "The optional hydrology choice records the old-channel clue")

	var mac: Dictionary = COMPANION_DIALOGUE.consult_for_actor(simulation, "old_mac", "Old Mac")
	_check(bool(mac.get("ok", false)) and String(mac.get("clue_id", "")) == "flooded_pasture", "Old Mac's streamed actor interaction records the pasture clue")
	var nessa: Dictionary = COMPANION_DIALOGUE.consult_for_actor(simulation, "elder_nessa_wren_elf_female", "Elder Nessa Wren")
	_check(bool(nessa.get("ok", false)) and String(nessa.get("clue_id", "")) == "young_marsh", "Elder Nessa's streamed actor interaction records the marsh clue")

	var ready_conversation := COMPANION_DIALOGUE.conversation_for_companion(simulation, "fenn_oakheart")
	var resolution_open_found := false
	for choice_value in ready_conversation.get("choices", []):
		if String(choice_value.get("id", "")) == "fenn_living_boundary_open_resolution":
			resolution_open_found = true
	_check(resolution_open_found, "Fenn offers the resolution conversation after both required witnesses are heard")
	var resolution_dialogue: Dictionary = COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id": "fenn_living_boundary_open_resolution"})
	var resolution_choice_found := false
	for resolution_choice_value in resolution_dialogue.get("dialogue", {}).get("choices", []):
		var resolution_choice: Dictionary = resolution_choice_value
		if String(resolution_choice.get("id", "")) == "fenn_living_boundary_resolve" and String(resolution_choice.get("resolution_id", "")) == "managed_spillway":
			resolution_choice_found = true
	_check(resolution_choice_found, "The controlled spillway resolution is offered after the investigation")

	var resolved: Dictionary = COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id": "fenn_living_boundary_resolve", "resolution_id": "managed_spillway"})
	_check(bool(resolved.get("handled", false)) and bool(resolved.get("ok", false)), "The managed spillway resolution is routed through the companion dialogue service")
	_check(player.experience == 300, "The completed Fenn quest grants 300 XP to the player")
	var completed_state := simulation.campaign_journal.quest_state("fenn_living_boundary")
	_check(String(completed_state.get("status", "")) == "completed")
	_check(bool(completed_state.get("outcome_flags", {}).get("managed_flow", false)) and bool(completed_state.get("outcome_flags", {}).get("pasture_protected", false)) and bool(completed_state.get("outcome_flags", {}).get("marsh_preserved", false)), "The world outcome flags are persisted")
	var final_relationship := relationships.snapshot("fenn_oakheart")
	_check(float(final_relationship.get("trust", 0.0)) == 32.0 and float(final_relationship.get("approval", 0.0)) == 66.0, "The managed spillway applies Fenn's source-authored relationship changes")
	_check(float(chain.arc_states.get("fenn_oakheart", {}).get("stewardship", 0.0)) == -3.0 and float(chain.arc_states.get("fenn_oakheart", {}).get("independence", 0.0)) == -7.0, "The managed spillway applies Fenn's source-authored character arc changes")

	var post_quest_conversation := COMPANION_DIALOGUE.conversation_for_companion(simulation, "fenn_oakheart")
	var next_chapter_found := false
	for chapter_choice_value in post_quest_conversation.get("choices", []):
		var chapter_choice: Dictionary = chapter_choice_value
		if String(chapter_choice.get("id", "")) == "companion_chapter_start" and String(chapter_choice.get("chapter_id", "")) == "fenn_fire_in_understory":
			next_chapter_found = true
	_check(next_chapter_found, "Completing The Living Boundary unlocks Fenn's next authored companion chapter")
\tvar aftermath_dialogue: Dictionary = COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id": "fenn_living_boundary_open_aftermath"})
\tvar reflection_found := false
\tfor aftermath_choice_value in aftermath_dialogue.get("dialogue", {}).get("choices", []):
\t\tif String(aftermath_choice_value.get("id", "")) == "fenn_living_boundary_reflection_people_are_nature":
\t\t\treflection_found = true
\t_check(reflection_found, "Fenn's aftermath offers his source-authored reflection choices")
\tvar reflection_result: Dictionary = COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id": "fenn_living_boundary_reflection_people_are_nature"})
\t_check(bool(reflection_result.get("handled", false)) and bool(reflection_result.get("ok", false)), "Fenn's post-quest reflection is routed through companion dialogue")
\tvar reflected_arc: Dictionary = chain.arc_states.get("fenn_oakheart", {})
\t_check(float(reflected_arc.get("stewardship", 0.0)) == 5.0 and float(reflected_arc.get("independence", 0.0)) == -3.0, "Fenn's reflection persists its character-arc changes")
\t_check(reflected_arc.get("dialogue_choice_keys", []).has("people_are_nature"), "Fenn's reflection choice is recorded to prevent replaying it")

	var actor_first_simulation := WorldSimulation.new()
	var actor_first_player := CharacterState.new("player", "Player")
	actor_first_simulation.register_character(actor_first_player)
	var actor_first_fenn := CharacterState.new("fenn_oakheart", "Fenn Oakheart")
	actor_first_fenn.side = "player"
	actor_first_simulation.register_character(actor_first_fenn)
	actor_first_simulation.party_member_ids.append("fenn_oakheart")
	QUEST_REGISTRY.register_definitions(actor_first_simulation)
	var actor_first := COMPANION_DIALOGUE.consult_for_actor(actor_first_simulation, "old_mac", "Old Mac")
	_check(bool(actor_first.get("ok", false)), "Talking to Old Mac can start the quest before opening Fenn's companion topic")
	var actor_first_state := actor_first_simulation.campaign_journal.quest_state("fenn_living_boundary")
	_check(actor_first_state.get("clues", {}).has("changed_flow") and actor_first_state.get("clues", {}).has("flooded_pasture"), "Actor-first discovery records the automatic and pasture clues")

	var no_companion_simulation := WorldSimulation.new()
	no_companion_simulation.register_character(CharacterState.new("player", "Player"))
	QUEST_REGISTRY.register_definitions(no_companion_simulation)
	var no_companion_consultation := COMPANION_DIALOGUE.consult_for_actor(no_companion_simulation, "old_mac", "Old Mac")
	_check(no_companion_consultation.is_empty(), "Old Mac cannot start Fenn's personal quest before Fenn joins the party")
	_check(no_companion_simulation.campaign_journal.quest_state("fenn_living_boundary").is_empty(), "No quest state is created without Fenn in the party")
