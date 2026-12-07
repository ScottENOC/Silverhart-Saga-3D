extends SceneTree

const SIMULATION := preload("res://scripts/simulation/world_simulation.gd")
const CONTENT := preload("res://scripts/simulation/seraphine_governance_arc_content.gd")
const ANTICIPATION := preload("res://scripts/simulation/companion_decision_anticipation_service.gd")
const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const LOCAL_DIALOGUE := preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")

var failures := 0


func _initialize() -> void:
	_test_influence_gate_and_dialogue_routing()
	_test_counsel_gate_and_public_audit()
	_test_source_queen_reaction_routing()
	_test_learned_personality_review_is_knowledge_gated()
	_test_border_and_secrets_chapters()
	_test_autonomous_resolution_and_posture()
	_test_existing_consequences_are_idempotent()
	_test_alignment_and_counterweight()
	if failures > 0:
		push_error("%d Seraphine governance arc assertion(s) failed." % failures)
		quit(1)
		return
	print("Seraphine governance arc tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _new_simulation(influence: float = 30.0, surface_power: float = 40.0) -> WorldSimulation:
	var simulation := SIMULATION.new()
	root.add_child(simulation)
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var journal := simulation.campaign_journal
	journal.seed_faction_reputation("ironbond_company", 0.0)
	journal.seed_faction_reputation("silverhart_kingdom", 0.0)
	journal.seed_faction_reputation("goblin_tribe", 0.0)
	journal.seed_faction_reputation("orc_raiders", 0.0)
	journal.seed_merchant_influence("ironbond_company", "silverhart_kingdom", influence)
	journal.world_flags[CONTENT.SURFACE_POWER_FLAG] = surface_power
	var registered := CONTENT.register_definitions(journal)
	_check(registered.get("ok", false) == true, "All three Seraphine chapters register with CampaignJournal.")
	return simulation


func _start_chapter(simulation: WorldSimulation, quest_id: String) -> void:
	var started := CONTENT.start_quest(simulation, quest_id)
	_check(started.get("ok", false) == true, "%s starts when its prerequisites and delay are satisfied." % quest_id)


func _hear_counsel(simulation: WorldSimulation, quest_id: String) -> void:
	for key in CONTENT.CHAPTERS[quest_id].consult:
		var npc_id := String(CONTENT.COUNSEL[key].ids[0])
		var dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, npc_id)
		var choice_id: String = "seraphine_arc_counsel:" + String(key)
		_check(_has_choice(dialogue, choice_id), "%s is offered the required %s counsel." % [quest_id, key])
		var result := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": choice_id})
		_check(result.get("ok", false) == true, "%s counsel is recorded once." % key)


func _advance_to_next_chapter(simulation: WorldSimulation) -> void:
	simulation.clock.world_seconds += CONTENT.DELAY_SECONDS


func _test_influence_gate_and_dialogue_routing() -> void:
	var simulation := _new_simulation(10.0, 10.0)
	_check(not CONTENT.can_start(simulation, CONTENT.COMPANY_QUEST), "The first chapter remains gated when Ironbond influence and surface power are both low.")
	simulation.campaign_journal.world_flags["ironbond_player_side"] = "ironbond"
	_check(CONTENT.can_start(simulation, CONTENT.COMPANY_QUEST), "An established Ironbond side unlocks the first chapter.")
	var queen := LOCAL_DIALOGUE.dialogue_for_npc(simulation, CONTENT.QUEEN_ID)
	_check(_has_choice(queen, "seraphine_arc_start:" + CONTENT.COMPANY_QUEST), "Queen Seraphine's chapter offer is routed through the existing NPC dialogue service.")


func _test_counsel_gate_and_public_audit() -> void:
	var simulation := _new_simulation(30.0, 40.0)
	_start_chapter(simulation, CONTENT.COMPANY_QUEST)
	_check(not CONTENT.ready_to_resolve(simulation.campaign_journal, CONTENT.COMPANY_QUEST), "The Crown and the Company cannot resolve before counsel.")
	var first := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "chancellor_merric_vane")
	_check(_has_choice(first, "seraphine_arc_counsel:chancellor"), "Merric Vane is routed as the Chancellor's counsel.")
	var first_result := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "seraphine_arc_counsel:chancellor"})
	_check(first_result.get("ok", false) == true, "Merric's consultation is recorded.")
	_check(not CONTENT.ready_to_resolve(simulation.campaign_journal, CONTENT.COMPANY_QUEST), "One consultation is insufficient.")
	var second := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "petra_voss")
	_check(_has_choice(second, "seraphine_arc_counsel:petra"), "Petra Voss is routed as the Company's counsel.")
	var second_result := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "seraphine_arc_counsel:petra"})
	_check(second_result.get("ok", false) == true, "Petra's consultation is recorded.")
	_check(CONTENT.ready_to_resolve(simulation.campaign_journal, CONTENT.COMPANY_QUEST), "Both consultations unlock the policy decision.")
	var queen := LOCAL_DIALOGUE.dialogue_for_npc(simulation, CONTENT.QUEEN_ID)
	_check(_has_choice(queen, "seraphine_arc_resolve:public_audit"), "The public-audit resolution is offered after both consultations.")
	_check(_has_choice(queen, "seraphine_arc_companion_review"), "The Queen's decision menu offers the source-authored companion review.")
	var state_before_review: Dictionary = simulation.campaign_journal.world_flags[CONTENT.STATE_FLAG].duplicate(true)
	var review_menu := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "seraphine_arc_companion_review"})
	_check(String(review_menu.dialogue.get("speaker", "")) == "Your judgement", "Companion review opens in the existing dialogue flow.")
	_check(_has_choice(review_menu.dialogue, "seraphine_arc_companion_review_choice:public_audit"), "Companion review lists the available royal outcomes.")
	var review_detail := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "seraphine_arc_companion_review_choice:public_audit"})
	_check(String(review_detail.dialogue.get("text", "")).contains("not learned enough relevant information"), "Until the shared personality-knowledge service is ported, the review uses the source's honest uncertainty fallback.")
	var review_back := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "seraphine_arc_companion_review_back"})
	_check(_has_choice(review_back.dialogue, "seraphine_arc_resolve:public_audit"), "Companion review returns to the live Queen decision.")
	_check(simulation.campaign_journal.world_flags[CONTENT.STATE_FLAG] == state_before_review, "Reviewing a decision does not change quest or relationship state.")
	simulation.party_member_ids.append("wren_talbot")
	simulation.party_member_ids.append("ser_aldric_thorne")
	var resolved := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "seraphine_arc_resolve:public_audit"})
	_check(resolved.get("quest_completed", false) == true, "Public audit completes the first chapter.")
	_check(String(simulation.campaign_journal.world_flags[CONTENT.STATE_FLAG].policies.ironbondPolicy) == "public_audit", "The chosen Ironbond policy persists.")
	_check(is_equal_approx(float(simulation.campaign_journal.world_flags[CONTENT.SURFACE_POWER_FLAG]), 28.0), "Public audit reduces surface power by the source-authored amount.")
	_check(int(simulation.campaign_journal.world_flags.get("seraphine_companion_approval", {}).get("wren_talbot", 0)) == 3, "Wren's source-authored approval reaction is retained.")
	_check(int(simulation.campaign_journal.world_flags.get("seraphine_companion_approval", {}).get("ser_aldric_thorne", 0)) == 3, "Aldric's source-authored approval reaction is retained.")
	_check(not CONTENT.can_start(simulation, CONTENT.BORDER_QUEST), "The Border Decree cannot begin before its twelve-hour delay.")
	_advance_to_next_chapter(simulation)
	_check(CONTENT.can_start(simulation, CONTENT.BORDER_QUEST), "The Border Decree unlocks after twelve in-game hours.")



func _test_source_queen_reaction_routing() -> void:
	_check(CONTENT.QUEEN_REACTION_LINES.size() == 6, "All six source-authored Queen reaction sets are present.")
	var simulation := _new_simulation()
	simulation.party_member_ids.append("ser_aldric_thorne")
	simulation.party_member_ids.append("reyna_fletcher")
	var snapshot := {
		"verified":true,
		"captured_at":simulation.clock.world_seconds,
		"recipients":{
			"ser_aldric_thorne":{
				"channels":["public", "whisper"],
				"private_conversation_allowed":false,
				"privacy_level":0,
				"witnessed_choice":true
			},
			"reyna_fletcher":{
				"channels":["public", "whisper"],
				"private_conversation_allowed":false,
				"privacy_level":0,
				"witnessed_choice":true
			}
		}
	}
	_check(simulation.set_dialogue_perception_snapshot(snapshot), "A fresh verified perception snapshot is accepted for the Queen's decision.")
	_start_chapter(simulation, CONTENT.COMPANY_QUEST)
	_hear_counsel(simulation, CONTENT.COMPANY_QUEST)
	var result := CONTENT.resolve(simulation, "emergency_seizure")
	_check(bool(result.get("quest_completed", false)), "The emergency-seizure choice resolves before its companion reactions are presented.")
	var presentation: Dictionary = result.get("party_reaction_presentation", {})
	var immediate: Array = presentation.get("immediate", [])
	var queued: Array = presentation.get("queued", [])
	_check(immediate.size() == 1, "The source permits only one immediate Queen-policy companion interjection.")
	_check(queued.size() == 1, "The source permits one additional deferred Queen-policy conversation.")
	if immediate.size() == 1:
		_check(String(immediate[0].get("companion_id", "")) == "ser_aldric_thorne", "Aldric receives the source's first emergency-power interjection.")
		_check(String(immediate[0].get("text", "")).begins_with("Your Majesty, emergency authority should still answer to law."), "Aldric's authored public line is preserved verbatim.")
	if queued.size() == 1:
		_check(String(queued[0].get("companion_id", "")) == "reyna_fletcher", "Reyna's second reaction is deferred rather than shown alongside Aldric.")
		_check(String(queued[0].get("deferred_text", "")).contains("Efficiency is not the same thing as safety."), "Reyna's authored deferred line is preserved.")
	var memory := RUNTIME_STORE.behaviour_memory_for(simulation)
	_check(is_equal_approx(memory.score_for("centralising"), 1.0), "The Queen's selected policy records the source-authored player behaviour tags.")
	_check(is_equal_approx(memory.score_for("security_first"), 1.0), "The Queen's selected policy records its complete source tag set.")
	simulation.free()


func _test_learned_personality_review_is_knowledge_gated() -> void:
	var simulation := _new_simulation()
	simulation.party_member_ids.append("wren_talbot")
	var themes: Array = ["accountable_authority", "institutional_process"]
	var without_clue := ANTICIPATION.review_text(simulation, CONTENT.COMPANY_QUEST, "public_audit", themes)
	_check(without_clue.contains("not learned enough"), "A companion with no revealed personality clues is not profiled.")
	simulation.set_meta("companion_evergreen_dialogue_state", {
		"wren_talbot": {
			"crown_aftermath": {"uses": 1, "last_at": 10.0}
		}
	})
	var world_flags_before: Dictionary = simulation.campaign_journal.world_flags.duplicate(true)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	var relationship_before := relationships.snapshot("wren_talbot")
	var with_clue := ANTICIPATION.review_text(simulation, CONTENT.COMPANY_QUEST, "public_audit", themes)
	_check(with_clue.contains("Wren Talbot"), "A companion with a revealed clue appears in the review.")
	_check(with_clue.contains("wary of people who expect obedience"), "The review uses the actual learned personality clue.")
	_check(not with_clue.contains("approval") and not with_clue.contains("trust score"), "The review does not expose relationship scores.")
	_check(simulation.campaign_journal.world_flags == world_flags_before, "Anticipating a choice does not mutate campaign state.")
	_check(relationships.snapshot("wren_talbot") == relationship_before, "Anticipation does not create or alter relationship state.")


func _test_border_and_secrets_chapters() -> void:
	var simulation := _new_simulation()
	_start_chapter(simulation, CONTENT.COMPANY_QUEST)
	_hear_counsel(simulation, CONTENT.COMPANY_QUEST)
	var q1 := CONTENT.resolve(simulation, "brokered_limits")
	_check(q1.get("quest_completed", false) == true, "Brokered limits completes the first chapter.")
	_advance_to_next_chapter(simulation)
	_start_chapter(simulation, CONTENT.BORDER_QUEST)
	_hear_counsel(simulation, CONTENT.BORDER_QUEST)
	var q2 := CONTENT.resolve(simulation, "equal_law")
	_check(q2.get("quest_completed", false) == true, "Equal law completes the border chapter.")
	_check(float(simulation.campaign_journal.region_stat_value("aldervale", "security")) >= 2.0, "The border policy updates Aldervale security.")
	_check(float(simulation.campaign_journal.faction_standing("goblin_tribe")) >= 6.0, "Equal law improves the goblin tribe's standing.")
	_advance_to_next_chapter(simulation)
	_start_chapter(simulation, CONTENT.SECRETS_QUEST)
	_hear_counsel(simulation, CONTENT.SECRETS_QUEST)
	var q3 := CONTENT.resolve(simulation, "charter_review")
	_check(q3.get("quest_completed", false) == true, "Charter review completes the final chapter.")
	var queen := CONTENT.dialogue_for_queen(simulation)
	_check(_has_choice(queen, "seraphine_arc_alignment:crown_reformer"), "The final chapter exposes the reformer alignment when the Queen is restrained.")


func _test_autonomous_resolution_and_posture() -> void:
	var simulation := _new_simulation(70.0, 70.0)
	CONTENT.record(simulation.campaign_journal, "test:hard_start", {"restraint": -35, "centralisation": 35}, "test hard posture")
	_start_chapter(simulation, CONTENT.COMPANY_QUEST)
	_hear_counsel(simulation, CONTENT.COMPANY_QUEST)
	var result := CONTENT.resolve(simulation, "", true)
	_check(String(result.get("effective_resolution", "")) == "emergency_seizure", "A hard centralising Queen independently chooses emergency seizure.")
	var state: Dictionary = simulation.campaign_journal.world_flags[CONTENT.STATE_FLAG]
	_check(int(state.get("confidence", 0)) == 10, "A trusted autonomous decision grants confidence without the player-choice bonus.")
	_check(CONTENT.posture(simulation.campaign_journal) in ["hard_crown", "ruthless"], "The resulting posture reflects accumulated centralisation and restraint.")
	var delegated_memory := RUNTIME_STORE.behaviour_memory_for(simulation)
	_check(is_equal_approx(delegated_memory.score_for("delegates_judgement"), 1.0), "Letting Seraphine decide records only the source delegation tag.")
	_check(is_equal_approx(delegated_memory.score_for("security_first"), 0.0), "The Queen's effective policy is not misattributed to the player.")
	var presentation: Dictionary = result.get("party_reaction_presentation", {})
	_check(presentation.get("immediate", []).is_empty() and presentation.get("queued", []).is_empty(), "Letting Seraphine decide does not trigger player-choice companion interjections.")


func _test_existing_consequences_are_idempotent() -> void:
	var simulation := _new_simulation()
	simulation.campaign_journal.world_flags["chancellor_tunnel_reported_to_queen"] = true
	simulation.campaign_journal.world_flags["lich_phylactery_state"] = "returned"
	CONTENT.sync_existing_consequences(simulation)
	var first: Dictionary = CONTENT.ensure_state(simulation.campaign_journal)
	var first_history_size: int = first.history.size()
	var first_confidence := int(first.confidence)
	CONTENT.sync_existing_consequences(simulation)
	var second: Dictionary = CONTENT.ensure_state(simulation.campaign_journal)
	_check(second.history.size() == first_history_size, "Previously recorded campaign consequences are not duplicated.")
	_check(int(second.confidence) == first_confidence, "Existing campaign consequences only affect Seraphine's confidence once.")


func _test_alignment_and_counterweight() -> void:
	var loyal := _new_simulation()
	CONTENT.record(loyal.campaign_journal, "test:hard_alignment", {"restraint": -35, "centralisation": 35}, "test hard posture")
	var opponent := CONTENT.choose_alignment(loyal, "crown_opponent")
	_check(opponent.get("ok", false) == true, "A hard-crown posture exposes the Crown opponent alignment.")
	var counterweight := _new_simulation()
	CONTENT.record(counterweight.campaign_journal, "test:hard_counterweight", {"restraint": -35, "centralisation": 35}, "test hard posture")
	counterweight.campaign_journal.world_flags["ironbond_player_side"] = "crown"
	var chosen := CONTENT.choose_alignment(counterweight, "ironbond_counterweight")
	_check(chosen.get("ok", false) == true, "A hard-crown posture exposes the Ironbond counterweight alignment.")
	_check(String(counterweight.campaign_journal.world_flags.get("ironbond_player_side", "")) == "crown", "The counterweight choice does not overwrite an existing faction commitment.")


func _has_choice(dialogue: Dictionary, choice_id: String) -> bool:
	for choice_value in dialogue.get("choices", []):
		if choice_value is Dictionary and String(choice_value.get("id", "")) == choice_id:
			return true
	return false
