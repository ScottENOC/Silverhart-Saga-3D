extends SceneTree

const KNOWLEDGE = preload("res://scripts/simulation/companion_personality_knowledge_state.gd")
const CONVERSATIONS = preload("res://scripts/simulation/companion_personality_conversations_content.gd")
const ANTICIPATION = preload("res://scripts/simulation/companion_decision_anticipation_content.gd")
const COMPANION_DIALOGUE = preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")
const EVERGREEN = preload("res://scripts/simulation/companion_evergreen_dialogue_service.gd")
const WREN_CROWN = preload("res://scripts/simulation/wren_crown_quiet_hand_quest_dialogue_service.gd")
const MIRABEL = preload("res://scripts/simulation/mirabel_unquiet_concordance_content.gd")
const ALDRIC = preload("res://scripts/simulation/aldric_measure_of_oath_quest_dialogue_service.gd")
const FENN = preload("res://scripts/simulation/fenn_living_boundary_quest_dialogue_service.gd")
const REYNA = preload("res://scripts/simulation/reyna_empty_blind_quest_dialogue_service.gd")
const ALDEN = preload("res://scripts/simulation/alden_uncounted_quest_dialogue_service.gd")
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

var failures := 0


func _initialize() -> void:
	_test_knowledge_is_explicit_and_capped()
	_test_authored_topics_teach_traits()
	_test_learned_wren_aftermath_clue()
	_test_decision_anticipation_uses_only_learned_clues()
	_test_interactive_reviews_in_companion_decisions()
	if failures > 0:
		push_error("%d companion personality assertion(s) failed." % failures)
		quit(1)
		return
	print("Companion personality knowledge and anticipation tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _new_simulation(companion_ids: Array[String]) -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	for companion_id in companion_ids:
		var display_name := String(ANTICIPATION.DISPLAY_NAMES.get(companion_id, companion_id))
		var member := CharacterState.new(companion_id, display_name)
		simulation.register_character(member)
		var recruited := simulation.recruit_companion(companion_id)
		_check(bool(recruited.get("ok", false)), "%s is registered in the test party" % companion_id)
	RUNTIME_STORE.register_quest_definitions(simulation)
	return simulation


func _has_choice(payload: Dictionary, choice_id: String) -> bool:
	for item in payload.get("choices", []):
		if item is Dictionary and String(item.get("id", "")) == choice_id:
			return true
	return false


func _test_knowledge_is_explicit_and_capped() -> void:
	var simulation := _new_simulation(["wren_talbot"])
	var journal := simulation.campaign_journal
	var unknown := KNOWLEDGE.get_knowledge(journal, "Wren Talbot", "mercy")
	_check(int(unknown.get("level", 0)) == 0, "Personality knowledge starts unknown")
	var first := KNOWLEDGE.learn(journal, "Wren Talbot", "mercy", 1, "test", 1.0)
	_check(bool(first.get("advanced", false)) and int(first.get("level", 0)) == 1, "A learned clue advances the trait to level one")
	var last := KNOWLEDGE.learn(journal, "Wren Talbot", "mercy", 8, "test", 2.0)
	_check(int(last.get("level", 0)) == 3, "Personality knowledge caps at the three authored levels")
	_check(KNOWLEDGE.get_knowledge(journal, "Wren Talbot", "mercy").get("text", "") == KNOWLEDGE.CLUES["Wren Talbot"]["mercy"][2], "The highest level returns the matching authored clue")
	_check(KNOWLEDGE.get_knowledge(journal, "Mirabel Quill", "curiosity").get("level", 0) == 0, "Knowledge remains separate between companions")
	simulation.free()


func _test_authored_topics_teach_traits() -> void:
	var simulation := _new_simulation(["wren_talbot", "mirabel_quill", "brother_alden"])
	var wren_menu := COMPANION_DIALOGUE.conversation_for_companion(simulation, "wren_talbot")
	_check(_has_choice(wren_menu, "companion_personality:values_mercy_truth"), "Wren exposes the authored mercy/accountability conversation")
	_check(_has_choice(wren_menu, "companion_personality:values_loyalty_independence"), "Wren exposes the authored loyalty conversation")
	var result := COMPANION_DIALOGUE.resolve_dialogue_choice(simulation, {"id":"companion_personality:values_mercy_truth","companion_id":"wren_talbot"})
	_check(bool(result.get("ok", false)), "The Wren values conversation resolves")
	_check(String(result.get("dialogue", {}).get("text", "")).contains("Wren thinks"), "The authored Wren dialogue is shown")
	_check(int(KNOWLEDGE.get_knowledge(simulation.campaign_journal, "Wren Talbot", "mercy").get("level", 0)) == 1, "The Wren conversation teaches the mercy trait")
	var history: Dictionary = simulation.campaign_journal.world_flags.get(CONVERSATIONS.HISTORY_FLAG, {})
	_check(int(history.get("Wren Talbot", {}).get("values_mercy_truth", {}).get("uses", 0)) == 1, "Conversation use is persisted for cooldown and exhaustion")
	var after_use_menu := COMPANION_DIALOGUE.conversation_for_companion(simulation, "wren_talbot")
	_check(not _has_choice(after_use_menu, "companion_personality:values_mercy_truth"), "A just-used personality topic is hidden during its source cooldown")
	var alden_menu := {"choices":CONVERSATIONS.dialogue_for_companion(simulation, "brother_alden")}
	_check(not _has_choice(alden_menu, "companion_personality:values_names"), "Alden's names conversation stays gated until his quest exists")
	simulation.campaign_journal.quests["alden_uncounted"] = {"status":"active"}
	var alden_after := COMPANION_DIALOGUE.conversation_for_companion(simulation, "brother_alden")
	_check(_has_choice(alden_after, "companion_personality:values_names"), "Alden's names conversation appears once his quest is present")
	simulation.free()


func _test_learned_wren_aftermath_clue() -> void:
	for resolution in ["wren_decides", "bury_for_stability"]:
		var simulation := _new_simulation(["wren_talbot"])
		simulation.campaign_journal.quests["wren_crown_quiet_hand"] = {"status":"completed","resolution":resolution}
		var relationships = RUNTIME_STORE.relationship_state_for(simulation)
		relationships.adjust("wren_talbot", {"familiarity":60,"friendship":60,"trust":60}, "test topic eligibility")
		var topics := EVERGREEN.topics_for_companion(simulation, "wren_talbot")
		var aftermath_available := false
		for topic in topics:
			if String(topic.get("topic_id", "")) == "crown_aftermath":
				aftermath_available = true
				break
		_check(aftermath_available, "Wren's Crown aftermath conversation is available after the chapter")
		var result := EVERGREEN.resolve_topic(simulation, {"companion_id":"wren_talbot","topic_id":"crown_aftermath"})
		_check(bool(result.get("ok", false)), "Wren's Crown aftermath conversation resolves")
		if resolution == "wren_decides":
			_check(String(result.get("text", "")).contains("You made me choose"), "Wren's delegated resolution selects its matching aftermath dialogue")
		else:
			_check(String(result.get("text", "")).contains("Grain moved"), "Wren's buried resolution selects its matching aftermath dialogue")
		if resolution == "wren_decides":
			_check(int(KNOWLEDGE.get_knowledge(simulation.campaign_journal, "Wren Talbot", "authority").get("level", 0)) == 3, "Wren's agency resolution teaches the highest authority clue")
		else:
			_check(int(KNOWLEDGE.get_knowledge(simulation.campaign_journal, "Wren Talbot", "authority").get("level", 0)) == 2, "Wren's buried-truth resolution teaches the authority clue")
			_check(int(KNOWLEDGE.get_knowledge(simulation.campaign_journal, "Wren Talbot", "pragmatism").get("level", 0)) == 3, "Wren's buried-truth resolution teaches the pragmatism clue")
		simulation.free()


func _test_interactive_reviews_in_companion_decisions() -> void:
	var wren_simulation := _new_simulation(["wren_talbot"])
	wren_simulation.campaign_journal.quests["wren_crown_quiet_hand"] = {
		"status":"active",
		"stage":"reckoning",
		"clues":{"confession":{"found":true}}
	}
	KNOWLEDGE.learn(wren_simulation.campaign_journal, "Wren Talbot", "authority", 2, "test", 1.0)
	var wren_hub := COMPANION_DIALOGUE.resolve_dialogue_choice(wren_simulation, {"id":"wren_crown_hub"})
	_check(_has_choice(wren_hub.get("dialogue", {}), "wren_crown_consider_party"), "Wren's final decision offers a party-review detour")
	var wren_review := COMPANION_DIALOGUE.resolve_dialogue_choice(wren_simulation, {"id":"wren_crown_consider_party"})
	_check(_has_choice(wren_review.get("dialogue", {}), "companion_decision_review:wren_crown_quiet_hand:public_inquiry"), "Wren's review menu lists the source resolutions")
	var wren_impression := COMPANION_DIALOGUE.resolve_dialogue_choice(wren_simulation, {
		"id":"companion_decision_review:wren_crown_quiet_hand:public_inquiry",
		"back_choice_id":"wren_crown_hub"
	})
	_check(String(wren_impression.get("dialogue", {}).get("text", "")).contains("accountable authority"), "Wren's decision review uses the learned personality clue")
	var another := COMPANION_DIALOGUE.resolve_dialogue_choice(wren_simulation, {
		"id":"companion_decision_review_menu:wren_crown_quiet_hand:wren_crown_hub",
		"back_choice_id":"wren_crown_hub"
	})
	_check(_has_choice(another.get("dialogue", {}), "companion_decision_review:wren_crown_quiet_hand:bury_for_stability"), "The player can review another outcome without losing the decision")
	wren_simulation.free()

	var mirabel_simulation := _new_simulation(["mirabel_quill"])
	MIRABEL.resolve_choice(mirabel_simulation, {"id":"mirabel_concordance_open"})
	var q := mirabel_simulation.campaign_journal.quest_state(MIRABEL.QUEST_ID)
	q["clues"]["restricted_appendix"] = {"found":true}
	mirabel_simulation.campaign_journal.quests[MIRABEL.QUEST_ID] = q
	var mirabel_resolution := MIRABEL.resolve_choice(mirabel_simulation, {"id":"mirabel_concordance_hub"})
	_check(_has_choice(mirabel_resolution.get("dialogue", {}), "mirabel_concordance_consider_party"), "Mirabel's final decision offers the same learned-party review")
	var mirabel_review := COMPANION_DIALOGUE.resolve_dialogue_choice(mirabel_simulation, {"id":"mirabel_concordance_consider_party"})
	_check(_has_choice(mirabel_review.get("dialogue", {}), "companion_decision_review:mirabel_unquiet_concordance:preserve_open"), "Mirabel's review menu lists her four source resolutions")
	mirabel_simulation.free()
	var party_simulation := _new_simulation(["wren_talbot", "ser_aldric_thorne", "fenn_oakheart", "reyna_fletcher", "brother_alden"])
	var service_reviews := [
		ALDRIC.resolve_dialogue_choice(party_simulation, {"id":"aldric_measure_of_oath_consider_party"}),
		FENN.resolve_dialogue_choice(party_simulation, {"id":"fenn_living_boundary_consider_party"}),
		REYNA.resolve_dialogue_choice(party_simulation, {"id":"reyna_empty_blind_consider_party"}),
		ALDEN.resolve_dialogue_choice(party_simulation, {"id":"alden_uncounted_consider_party"})
	]
	for review in service_reviews:
		_check(bool(review.get("ok", false)) and not review.get("dialogue", {}).get("choices", []).is_empty(), "Every companion quest resolution service routes into learned decision review")
	for quest_id in ANTICIPATION.DECISIONS:
		var menu := ANTICIPATION.review_menu(party_simulation, String(quest_id), "continue")
		_check(bool(menu.get("ok", false)), "Decision anticipation has a review menu for %s" % String(quest_id))
	party_simulation.free()


func _test_decision_anticipation_uses_only_learned_clues() -> void:
	var simulation := _new_simulation(["wren_talbot", "ser_aldric_thorne", "mirabel_quill"])
	var relationships = RUNTIME_STORE.relationship_state_for(simulation)
	relationships.adjust("wren_talbot", {"friendship":20,"trust":20}, "snapshot baseline")
	relationships.adjust("ser_aldric_thorne", {"friendship":20,"trust":20}, "snapshot baseline")
	var wren_before: Dictionary = relationships.snapshot("wren_talbot")
	var unknown := ANTICIPATION.impressions_for_choice(simulation, "wren_crown_quiet_hand", "public_inquiry")
	_check(unknown.size() == 1 and bool(unknown[0].get("unknown", false)), "Unlearned personality produces only an honest unknown reading for the primary companion")
	KNOWLEDGE.learn(simulation.campaign_journal, "Wren Talbot", "authority", 1, "test", 1.0)
	KNOWLEDGE.learn(simulation.campaign_journal, "Ser Aldric Thorne", "justice", 1, "test", 1.0)
	var public_review := ANTICIPATION.impressions_for_choice(simulation, "wren_crown_quiet_hand", "public_inquiry")
	_check(public_review.size() == 2, "Learned traits from multiple party members contribute to the review")
	_check(String(public_review[0].get("direction", "")) == "resonance", "The public inquiry resonates with Wren's learned accountable-authority clue")
	var buried_review := ANTICIPATION.impressions_for_choice(simulation, "wren_crown_quiet_hand", "bury_for_stability")
	_check(String(buried_review[0].get("direction", "")) == "tension", "The cover-up option conflicts with Wren's learned authority clue")
	KNOWLEDGE.learn(simulation.campaign_journal, "Wren Talbot", "pragmatism", 1, "test", 2.0)
	KNOWLEDGE.learn(simulation.campaign_journal, "Wren Talbot", "mercy", 1, "test", 2.0)
	var queen_review := ANTICIPATION.impressions_for_choice(simulation, "seraphine_crown_and_company", "emergency_seizure")
	_check(queen_review.size() >= 1 and String(queen_review[0].get("direction", "")) == "mixed", "Queen policy review reflects both practical-protection resonance and expendable-people tension")
	var review_text := ANTICIPATION.review_text(simulation, "seraphine_crown_and_company", "emergency_seizure")
	_check(review_text.contains("inferences from what you have actually learned"), "Decision review clearly labels its limits")
	_check(is_equal_approx(float(relationships.snapshot("wren_talbot").get("friendship", 0.0)), float(wren_before.get("friendship", 0.0))), "Decision anticipation never changes relationship scores")
	simulation.free()
