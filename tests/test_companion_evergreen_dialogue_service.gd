extends SceneTree

const SERVICE = preload("res://scripts/simulation/companion_evergreen_dialogue_service.gd")
const STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const PERSONALITY_KNOWLEDGE = preload("res://scripts/simulation/companion_personality_knowledge_service.gd")
const PERSONALITY_DIALOGUE = preload("res://scripts/simulation/companion_personality_dialogue_service.gd")
const CAMPAIGN_DIALOGUE = preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")

var failures := 0


func _initialize() -> void:
	_test_wren_evergreen_selection_and_cooldown()
	_test_learned_personality_clues_and_notes()
	_test_source_conversation_memory_salience_and_history()
	_test_aldric_party_gates_and_persistence()
	_test_other_companion_evergreen_pools()
	_test_source_topic_inventory()
	_test_resolution_specific_milestone_reflections()
	_test_legacy_world_flag_topic_gates()
	_test_friendship_fallback_and_asexual_romance_variant()
	_test_fenn_and_reyna_arc_dependent_followups()
	_test_wren_and_aldric_source_specific_variants()
	_test_fenn_and_alden_are_world_npc_dialogue_not_party_companions()
	if failures > 0:
		push_error("%d evergreen dialogue assertion(s) failed." % failures)
		quit(1)
		return
	print("Companion evergreen dialogue tests passed.")
	quit(0)


func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)


func _add_companion(simulation: WorldSimulation, id: String) -> void:
	var character := CharacterState.new()
	character.id = id
	character.display_name = id
	simulation.characters[id] = character
	simulation.party_member_ids.append(id)




func _test_learned_personality_clues_and_notes() -> void:
	var simulation := WorldSimulation.new()
	_add_companion(simulation, "wren_talbot")
	_add_companion(simulation, "player")
	var relationship_before := STORE.relationship_state_for(simulation).snapshot("wren_talbot")
	var personality_choice: Dictionary = {}
	for choice in PERSONALITY_DIALOGUE.choices_for_companion(simulation, "wren_talbot"):
		if String(choice.get("id", "")) == "companion_personality:values_mercy_truth":
			personality_choice = choice
			break
	_check(not personality_choice.is_empty(), "Wren's authored mercy conversation is available")
	var personality_result := PERSONALITY_DIALOGUE.resolve_choice(simulation, personality_choice)
	_check(bool(personality_result.get("ok", false)), "Wren's authored personality conversation resolves")
	_check(int(PERSONALITY_KNOWLEDGE.known_trait(simulation, "wren_talbot", "mercy").get("level", 0)) == 1, "hearing Wren's mercy topic teaches the first source-authored clue")
	var relationship_after := STORE.relationship_state_for(simulation).snapshot("wren_talbot")
	_check(relationship_before == relationship_after, "personality knowledge does not alter relationship scores")
	var review_choice := PERSONALITY_KNOWLEDGE.review_choice(simulation, "wren_talbot")
	_check(String(review_choice.get("label", "")).contains("Wren Talbot"), "learned notes appear as a review choice only after a clue is known")
	var note := PERSONALITY_KNOWLEDGE.personality_note(simulation, "wren_talbot")
	_check(note.contains("Wren is softer on frightened or trapped people"), "the review note uses the exact authored clue text")
	var companion_conversation := CAMPAIGN_DIALOGUE.conversation_for_companion(simulation, "wren_talbot")
	var exposed_review_choice: Dictionary = {}
	for choice in companion_conversation.get("choices", []):
		if String(choice.get("id", "")) == String(review_choice.get("id", "")):
			exposed_review_choice = choice
			break
	_check(not exposed_review_choice.is_empty(), "the existing Wren talk hub exposes the learned-notes option")
	var reviewed := CAMPAIGN_DIALOGUE.resolve_dialogue_choice(simulation, exposed_review_choice)
	_check(bool(reviewed.get("handled", false)) and String(reviewed.get("dialogue", {}).get("text", "")).contains("Wren is softer on frightened or trapped people"), "the learned-notes option opens its note through the existing dialogue route")

	var crown_quest := {"status":"completed", "resolution":"wren_chose", "decisions":{"resolution":"wren_chose"}}
	simulation.campaign_journal.quests["wren_crown_quiet_hand"] = crown_quest
	var crown_topic: Dictionary = {}
	for topic in SERVICE.topics_for_companion(simulation, "wren_talbot"):
		if String(topic.get("topic_id", "")) == "crown_aftermath":
			crown_topic = topic
			break
	_check(not crown_topic.is_empty(), "Wren's completed Crown aftermath topic is available")
	var crown_result := SERVICE.resolve_topic(simulation, crown_topic)
	_check(bool(crown_result.get("ok", false)), "Wren's Crown aftermath reflection resolves")
	_check(int(PERSONALITY_KNOWLEDGE.known_trait(simulation, "wren_talbot", "authority").get("level", 0)) == 3, "the revealing Crown variant teaches the resolution-specific authority clue depth")

	var saved := STORE.to_dict(simulation)
	var restored := WorldSimulation.new()
	_add_companion(restored, "wren_talbot")
	_add_companion(restored, "player")
	_check(STORE.restore(restored, saved), "companion runtime store restores learned personality state")
	_check(PERSONALITY_KNOWLEDGE.personality_note(restored, "wren_talbot").contains("accountable and chosen"), "learned personality notes survive campaign save and restore")
	simulation.free()
	restored.free()


func _test_other_companion_evergreen_pools() -> void:
	var cases := [
		{"id":"mirabel_quill","topic":"road_smalltalk","speaker":"Mirabel Quill"},
		{"id":"reyna_fletcher","topic":"injury_check","speaker":"Reyna Fletcher"}
	]
	for case_value in cases:
		var case_data: Dictionary = case_value
		var simulation := WorldSimulation.new()
		_add_companion(simulation, String(case_data.id))
		_add_companion(simulation, "player")
		if String(case_data.id) == "reyna_fletcher":
			var injured_player := simulation.get_character("player")
			injured_player.max_health = 100
			injured_player.health = 40
		var topics := SERVICE.topics_for_companion(simulation, String(case_data.id))
		var selected: Dictionary = {}
		for topic in topics:
			if String(topic.get("topic_id", "")) == String(case_data.topic):
				selected = topic
				break
		_check(not selected.is_empty(), "%s exposes its source evergreen topic" % String(case_data.speaker))
		var resolved := SERVICE.resolve_topic(simulation, selected)
		_check(bool(resolved.get("ok", false)), "%s evergreen topic resolves" % String(case_data.speaker))
		_check(String(resolved.get("speaker", "")) == String(case_data.speaker), "%s speaker identity is preserved" % String(case_data.speaker))
		if String(case_data.id) == "mirabel_quill":
			var lich_topic_before: bool = false
			for topic in SERVICE.topics_for_companion(simulation, "mirabel_quill"):
				if String(topic.get("topic_id", "")) == "lich_response":
					lich_topic_before = true
			_check(not lich_topic_before, "Mirabel's lich reaction stays hidden before the player becomes a lich")
			simulation.campaign_journal.world_flags["player_is_lich"] = true
			var lich_topic: Dictionary = {}
			for topic in SERVICE.topics_for_companion(simulation, "mirabel_quill"):
				if String(topic.get("topic_id", "")) == "lich_response":
					lich_topic = topic
			_check(not lich_topic.is_empty(), "Mirabel's source lich reaction unlocks from the CampaignJournal flag")
			var lich_response := SERVICE.resolve_topic(simulation, lich_topic)
			_check(String(lich_response.get("text", "")).contains("unprecedented source of first-hand data"), "Mirabel's lich response preserves her authored dialogue")


		simulation.free()
func _test_fenn_and_alden_are_world_npc_dialogue_not_party_companions() -> void:
	for npc_data in [
		{"id":"fenn_oakheart","name":"Fenn Oakheart"},
		{"id":"brother_alden","name":"Brother Alden"}
	]:
		var simulation := WorldSimulation.new()
		var npc := CharacterState.new()
		npc.id = String(npc_data.id)
		npc.display_name = String(npc_data.name)
		simulation.characters[npc.id] = npc
		_check(not simulation.is_party_member(npc.id), "%s remains a world NPC, not an approved party companion" % npc.display_name)
		_check(SERVICE.topics_for_companion(simulation, npc.id).is_empty(), "%s is not exposed through the companion party UI" % npc.display_name)
		var conversation := LOCAL_DIALOGUE.dialogue_for_npc(simulation, npc.id)
		_check(String(conversation.get("speaker", "")) == npc.display_name, "%s evergreen dialogue is available through the NPC conversation route" % npc.display_name)
		var selected: Dictionary = {}
		for choice_value in conversation.get("choices", []):
			var choice: Dictionary = choice_value
			if String(choice.get("id", "")).begins_with("companion_evergreen:"):
				selected = choice
				break
		_check(not selected.is_empty(), "%s exposes a source evergreen topic without joining the party" % npc.display_name)
		var resolved := LOCAL_DIALOGUE.resolve_choice(simulation, selected)
		var response: Dictionary = resolved.get("dialogue", {})
		_check(bool(resolved.get("handled", false)) and bool(resolved.get("ok", false)), "%s NPC evergreen topic resolves through the shared dialogue service" % npc.display_name)
		_check(String(response.get("speaker", "")) == npc.display_name and not String(response.get("text", "")).is_empty(), "%s retains source speaker identity and dialogue" % npc.display_name)
		var after_use := LOCAL_DIALOGUE.dialogue_for_npc(simulation, npc.id)
		for choice_value in after_use.get("choices", []):
			var choice: Dictionary = choice_value
			_check(String(choice.get("topic_id", "")) != String(selected.get("topic_id", "")), "%s NPC topic cooldown is respected" % npc.display_name)
		simulation.free()




func _test_source_topic_inventory() -> void:
	var expected := {
		"wren_talbot":["crown_aftermath","injury_check","relationship_checkin","hollowmere","road_smalltalk","aldric","mirabel","old_hollowmere_stories","lich_tension"],
		"ser_aldric_thorne":["measure_aftermath","broken_vigil","injury_watch","relationship_checkin","road_discipline","wren","alden","vigil_stories","shared_burden","lich_response"],
		"mirabel_quill":["concordance_aftermath","relationship_checkin","road_smalltalk","thessaly","wren","old_stories","lich_response"],
		"fenn_oakheart":["boundary_aftermath","relationship_checkin","injury_check","nessa","road_nature","grove_stories","aelwen_accord"],
		"reyna_fletcher":["empty_blind_aftermath","relationship_checkin","injury_check","northwatch","wren","hunting_stories","institutions"],
		"brother_alden":["uncounted_aftermath","relationship_checkin","injury_check","aldric","silence","monastery_stories","death_and_necromancy","lich_response"]
	}
	for companion_id in expected:
		var actual: Array[String] = []
		for topic_value in SERVICE.TOPICS.get(companion_id, []):
			actual.append(String(topic_value.get("id", "")))
		_check(actual == expected[companion_id], "%s retains the complete source evergreen topic inventory" % companion_id)


func _test_resolution_specific_milestone_reflections() -> void:
	var cases := [
		{"companion":"mirabel_quill","quest":"mirabel_unquiet_concordance","resolution":"preserve_open","expected":"dangerous pages"},
		{"companion":"fenn_oakheart","quest":"fenn_living_boundary","resolution":"managed_spillway","expected":"spillway still feels right"},
		{"companion":"reyna_fletcher","quest":"reyna_empty_blind","resolution":"witness_deal","expected":"Tamsin is alive"},
		{"companion":"brother_alden","quest":"alden_uncounted","resolution":"restore_names","expected":"individual names"}
	]
	for case_value in cases:
		var case_data: Dictionary = case_value
		var simulation := WorldSimulation.new()
		var companion_id := String(case_data.companion)
		if companion_id == "brother_alden":
			var alden := CharacterState.new()
			alden.id = companion_id
			alden.display_name = "Brother Alden"
			simulation.characters[companion_id] = alden
		else:
			_add_companion(simulation, companion_id)
		_add_companion(simulation, "player")
		simulation.campaign_journal.quests[String(case_data.quest)] = {
			"status":"completed",
			"decisions":{"resolution":String(case_data.resolution)}
		}
		var topics := SERVICE.topics_for_character(simulation, companion_id) if companion_id == "brother_alden" else SERVICE.topics_for_companion(simulation, companion_id)
		var milestone: Dictionary = {}
		for topic in topics:
			if String(topic.get("topic_id", "")) in ["concordance_aftermath","boundary_aftermath","empty_blind_aftermath","uncounted_aftermath"]:
				milestone = topic
				break
		_check(not milestone.is_empty(), "%s milestone appears after its quest is completed" % String(case_data.companion))
		var response := SERVICE.resolve_topic(simulation, milestone)
		_check(bool(response.get("ok", false)), "%s milestone reflection resolves" % String(case_data.companion))
		_check(String(response.get("text", "")).contains(String(case_data.expected)), "%s receives the reflection for %s" % [String(case_data.companion), String(case_data.resolution)])
		simulation.free()



func _test_legacy_world_flag_topic_gates() -> void:
	var cases := [
		{"id":"mirabel_quill","flag":"campaign2_court_wizard_present","quest":"mirabel_unquiet_concordance","quest_status":"completed","topic":"thessaly","npc":false},
		{"id":"reyna_fletcher","flag":"campaign2_northwatch_center_unlocked","quest":"eyes_on_border","topic":"northwatch","npc":false},
		{"id":"brother_alden","flag":"lich_phylactery_state","flag_value":"destroyed","quest":"necromancer_hunt","topic":"death_and_necromancy","npc":true}
	]
	for case_value in cases:
		var case_data: Dictionary = case_value
		var simulation := WorldSimulation.new()
		var character_id := String(case_data.id)
		if bool(case_data.npc):
			var npc := CharacterState.new()
			npc.id = character_id
			npc.display_name = "Brother Alden"
			simulation.characters[character_id] = npc
		else:
			_add_companion(simulation, character_id)
		_add_companion(simulation, "player")
		simulation.campaign_journal.world_flags[String(case_data.flag)] = case_data.get("flag_value", true)
		var topics := SERVICE.topics_for_character(simulation, character_id) if bool(case_data.npc) else SERVICE.topics_for_companion(simulation, character_id)
		var selected: Dictionary = {}
		for topic in topics:
			if String(topic.get("topic_id", "")) == String(case_data.topic):
				selected = topic
				break
		_check(not selected.is_empty(), "%s legacy campaign flag unlocks %s" % [character_id, String(case_data.topic)])
		var response := SERVICE.resolve_topic(simulation, selected)
		_check(bool(response.get("ok", false)), "%s world-flag topic resolves" % character_id)
		var quest_simulation := WorldSimulation.new()
		if bool(case_data.npc):
			var quest_npc := CharacterState.new()
			quest_npc.id = character_id
			quest_npc.display_name = "Brother Alden"
			quest_simulation.characters[character_id] = quest_npc
		else:
			_add_companion(quest_simulation, character_id)
		_add_companion(quest_simulation, "player")
		quest_simulation.campaign_journal.quests[String(case_data.quest)] = {"status":String(case_data.get("quest_status", "active"))}
		var quest_topics := SERVICE.topics_for_character(quest_simulation, character_id) if bool(case_data.npc) else SERVICE.topics_for_companion(quest_simulation, character_id)
		var quest_topic_found := false
		for quest_topic in quest_topics:
			if String(quest_topic.get("topic_id", "")) == String(case_data.topic):
				quest_topic_found = true
		_check(quest_topic_found, "%s quest-presence alternative independently unlocks %s" % [character_id, String(case_data.topic)])
		simulation.free()
		quest_simulation.free()

	var intact_simulation := WorldSimulation.new()
	var intact_alden := CharacterState.new()
	intact_alden.id = "brother_alden"
	intact_alden.display_name = "Brother Alden"
	intact_simulation.characters["brother_alden"] = intact_alden
	_add_companion(intact_simulation, "player")
	intact_simulation.campaign_journal.world_flags["lich_phylactery_state"] = "intact"
	var intact_topics := SERVICE.topics_for_character(intact_simulation, "brother_alden")
	var intact_topic_unlocked := false
	for intact_topic in intact_topics:
		if String(intact_topic.get("topic_id", "")) == "death_and_necromancy":
			intact_topic_unlocked = true
	_check(not intact_topic_unlocked, "an intact phylactery does not unlock Alden's resolution topic")
	intact_simulation.free()


func _test_friendship_fallback_and_asexual_romance_variant() -> void:
	for companion_id in ["mirabel_quill", "fenn_oakheart", "reyna_fletcher", "brother_alden"]:
		var simulation := WorldSimulation.new()
		if companion_id == "brother_alden":
			var alden := CharacterState.new()
			alden.id = companion_id
			alden.display_name = "Brother Alden"
			simulation.characters[companion_id] = alden
		else:
			_add_companion(simulation, companion_id)
		_add_companion(simulation, "player")
		var relationships := STORE.relationship_state_for(simulation)
		var state := relationships.ensure(companion_id, "masculine")
		state["familiarity"] = 0.0
		state["friendship"] = 45.0
		relationships.states[companion_id] = state
		var topics := SERVICE.topics_for_character(simulation, companion_id) if companion_id == "brother_alden" else SERVICE.topics_for_companion(simulation, companion_id)
		var found := false
		for topic in topics:
			if String(topic.get("topic_id", "")) == "relationship_checkin":
				found = true
		_check(found, "%s check-in unlocks through the source friendship fallback" % companion_id)
		simulation.free()

	var aldric_simulation := WorldSimulation.new()
	var alden_npc := CharacterState.new()
	alden_npc.id = "brother_alden"
	alden_npc.display_name = "Brother Alden"
	aldric_simulation.characters[alden_npc.id] = alden_npc
	_add_companion(aldric_simulation, "player")
	var aldric_relationships := STORE.relationship_state_for(aldric_simulation)
	var aldric_state := aldric_relationships.ensure("brother_alden", "masculine")
	aldric_state["friendship"] = 60.0
	aldric_state["romantic_bond"] = 60.0
	aldric_relationships.states["brother_alden"] = aldric_state
	var relationship := SERVICE.relationship_for(aldric_simulation, "brother_alden")
	_check(String(relationship.get("mode", "")) == "asexual_romance", "Alden's asexual-romance mode is available to evergreen relationship selection")
	var topic := {}
	for item in SERVICE.topics_for_character(aldric_simulation, "brother_alden"):
		if String(item.get("topic_id", "")) == "relationship_checkin":
			topic = item
			break
	var response := SERVICE.resolve_topic(aldric_simulation, topic)
	_check(String(response.get("text", "")).contains("People ask whether love without desire") or String(response.get("text", "")).contains("Alden smiles softly"), "Alden receives romantic check-in text for asexual romance")
	aldric_simulation.free()



func _test_fenn_and_reyna_arc_dependent_followups() -> void:
	var fenn_simulation := WorldSimulation.new()
	var fenn := CharacterState.new()
	fenn.id = "fenn_oakheart"
	fenn.display_name = "Fenn Oakheart"
	fenn_simulation.characters[fenn.id] = fenn
	_add_companion(fenn_simulation, "player")
	fenn_simulation.campaign_journal.quests["fenn_living_boundary"] = {"status":"active"}
	var fenn_chain := STORE.quest_chain_state_for(fenn_simulation)
	fenn_chain.arc_states["fenn_oakheart"] = {"independence":10}
	var fenn_topic: Dictionary = {}
	for topic in SERVICE.topics_for_character(fenn_simulation, "fenn_oakheart"):
		if String(topic.get("topic_id", "")) == "nessa":
			fenn_topic = topic
			break
	_check(not fenn_topic.is_empty(), "Fenn's Nessa reflection is available after the Living Boundary begins")
	SERVICE.resolve_topic(fenn_simulation, fenn_topic)
	fenn_simulation.clock.world_seconds += 8.0 * 24.0 * 3600.0
	fenn_topic = {}
	for topic in SERVICE.topics_for_character(fenn_simulation, "fenn_oakheart"):
		if String(topic.get("topic_id", "")) == "nessa":
			fenn_topic = topic
			break
	var fenn_followup := SERVICE.resolve_topic(fenn_simulation, fenn_topic)
	_check(String(fenn_followup.get("text", "")).contains("imaginary Nessa"), "Fenn's later Nessa reflection follows his independence arc")
	fenn_simulation.free()

	var reyna_simulation := WorldSimulation.new()
	_add_companion(reyna_simulation, "reyna_fletcher")
	_add_companion(reyna_simulation, "player")
	reyna_simulation.campaign_journal.quests["eyes_on_border"] = {"status":"active"}
	reyna_simulation.campaign_journal.quests["reyna_empty_blind"] = {"status":"active"}
	var reyna_chain := STORE.quest_chain_state_for(reyna_simulation)
	reyna_chain.arc_states["reyna_fletcher"] = {"interdependence":10,"institutionalTrust":10}
	for topic_id in ["northwatch", "institutions"]:
		var reyna_topic: Dictionary = {}
		for topic in SERVICE.topics_for_companion(reyna_simulation, "reyna_fletcher"):
			if String(topic.get("topic_id", "")) == topic_id:
				reyna_topic = topic
				break
		_check(not reyna_topic.is_empty(), "Reyna's %s reflection is available with its source prerequisite" % topic_id)
		SERVICE.resolve_topic(reyna_simulation, reyna_topic)
		reyna_simulation.clock.world_seconds += 8.0 * 24.0 * 3600.0
		reyna_topic = {}
		for topic in SERVICE.topics_for_companion(reyna_simulation, "reyna_fletcher"):
			if String(topic.get("topic_id", "")) == topic_id:
				reyna_topic = topic
				break
		var reyna_followup := SERVICE.resolve_topic(reyna_simulation, reyna_topic)
		var expected := "Solo tracking is clean" if topic_id == "northwatch" else "More than before"
		_check(String(reyna_followup.get("text", "")).contains(expected), "Reyna's %s follow-up reflects her companion arc" % topic_id)
	reyna_simulation.free()



func _test_wren_and_aldric_source_specific_variants() -> void:
	var wren_simulation := WorldSimulation.new()
	_add_companion(wren_simulation, "wren_talbot")
	_add_companion(wren_simulation, "ser_aldric_thorne")
	_add_companion(wren_simulation, "player")
	var wren_relationships := STORE.relationship_state_for(wren_simulation)
	var wren_state := wren_relationships.ensure("wren_talbot", "feminine")
	wren_state["familiarity"] = 55.0
	wren_state["friendship"] = 60.0
	wren_state["trust"] = 40.0
	wren_state["romantic_bond"] = 60.0
	wren_state["attraction"] = 0.0
	wren_relationships.states["wren_talbot"] = wren_state
	var wren_arc := STORE.wren_arc_state_for(wren_simulation)
	wren_arc.wren["security"] = 35.0
	var hollowmere_locked := true
	for topic in SERVICE.topics_for_companion(wren_simulation, "wren_talbot"):
		if String(topic.get("topic_id", "")) == "hollowmere":
			hollowmere_locked = false
	_check(hollowmere_locked, "Wren's Hollowmere memories stay gated before the local story")
	wren_simulation.campaign_journal.quests["hollowmere_ironbond_shakedown"] = {"status":"completed"}
	var hollowmere_unlocked := false
	for topic in SERVICE.topics_for_companion(wren_simulation, "wren_talbot"):
		if String(topic.get("topic_id", "")) == "hollowmere":
			hollowmere_unlocked = true
	_check(hollowmere_unlocked, "The Ironbond shakedown unlocks Wren's Hollowmere memories")
	wren_simulation.campaign_journal.quests["wren_crown_quiet_hand"] = {
		"status":"completed",
		"resolution":"public_truth",
		"decisions":{"resolution":"public_truth"}
	}
	var wren_topics := SERVICE.topics_for_companion(wren_simulation, "wren_talbot")
	var crown_topic: Dictionary = {}
	var relationship_topic: Dictionary = {}
	for topic in wren_topics:
		match String(topic.get("topic_id", "")):
			"crown_aftermath": crown_topic = topic
			"relationship_checkin": relationship_topic = topic
	_check(not crown_topic.is_empty(), "Wren's Crown reflection unlocks only after its quest is complete")
	var crown_first := SERVICE.resolve_topic(wren_simulation, crown_topic)
	_check(String(crown_first.get("text", "")).contains("hearing the Crown admit it"), "Wren's Crown reflection matches the public-truth resolution")
	wren_simulation.clock.world_seconds += 5.0 * 24.0 * 3600.0
	crown_topic = {}
	for topic in SERVICE.topics_for_companion(wren_simulation, "wren_talbot"):
		if String(topic.get("topic_id", "")) == "crown_aftermath":
			crown_topic = topic
	var crown_followup := SERVICE.resolve_topic(wren_simulation, crown_topic)
	_check(String(crown_followup.get("text", "")).contains("Mum and Dad didn’t leave"), "Wren's later Crown reflection uses her high-security arc")
	_check(not relationship_topic.is_empty(), "Wren's relationship check-in unlocks through friendship as well as familiarity")
	var wren_relationship_line := SERVICE.resolve_topic(wren_simulation, relationship_topic)
	_check(String(wren_relationship_line.get("text", "")).contains("Missing you when you walk ten paces"), "Wren's love-desire-conflict relationship uses its secure-romance dialogue")
	wren_arc.wren["security"] = 0.0
	wren_simulation.clock.world_seconds += 8.0 * 24.0 * 3600.0
	relationship_topic = {}
	for topic in SERVICE.topics_for_companion(wren_simulation, "wren_talbot"):
		if String(topic.get("topic_id", "")) == "relationship_checkin":
			relationship_topic = topic
	var insecure_line := SERVICE.resolve_topic(wren_simulation, relationship_topic)
	_check(String(insecure_line.get("text", "")).contains("loose thread around one finger"), "Wren's low-security romance uses its insecure relationship dialogue")
	var aldric_opinion: Dictionary = {}
	for topic in SERVICE.topics_for_companion(wren_simulation, "wren_talbot"):
		if String(topic.get("topic_id", "")) == "aldric":
			aldric_opinion = topic
	wren_simulation.campaign_journal.quests["aldric_measure_of_oath"] = {"status":"completed"}
	var aldric_opinion_line := SERVICE.resolve_topic(wren_simulation, aldric_opinion)
	_check(String(aldric_opinion_line.get("text", "")).contains("better since that business with the Vigil"), "Wren's opinion of Aldric changes after his oath quest")
	wren_simulation.free()

	var aldric_simulation := WorldSimulation.new()
	_add_companion(aldric_simulation, "ser_aldric_thorne")
	_add_companion(aldric_simulation, "wren_talbot")
	_add_companion(aldric_simulation, "player")
	var aldric_relationships := STORE.relationship_state_for(aldric_simulation)
	var aldric_state := aldric_relationships.ensure("ser_aldric_thorne", "masculine")
	aldric_state["familiarity"] = 50.0
	aldric_state["friendship"] = 60.0
	aldric_state["romantic_bond"] = 60.0
	aldric_relationships.states["ser_aldric_thorne"] = aldric_state
	aldric_simulation.campaign_journal.quests["aldric_measure_of_oath"] = {
		"status":"completed",
		"resolution":"bounded_service",
		"decisions":{"resolution":"bounded_service"}
	}
	var aldric_topics := SERVICE.topics_for_companion(aldric_simulation, "ser_aldric_thorne")
	var measure_topic: Dictionary = {}
	var aldric_relationship_topic: Dictionary = {}
	for topic in aldric_topics:
		match String(topic.get("topic_id", "")):
			"measure_aftermath": measure_topic = topic
			"relationship_checkin": aldric_relationship_topic = topic
	_check(not measure_topic.is_empty(), "Aldric's Measure of an Oath reflection unlocks after quest completion")
	var measure_line := SERVICE.resolve_topic(aldric_simulation, measure_topic)
	_check(String(measure_line.get("text", "")).contains("The hospice will have service"), "Aldric's reflection matches the bounded-service resolution")
	_check(not aldric_relationship_topic.is_empty(), "Aldric's relationship check-in unlocks through friendship")
	var aldric_relationship_line := SERVICE.resolve_topic(aldric_simulation, aldric_relationship_topic)
	_check(String(aldric_relationship_line.get("text", "")).contains("We are well. And if we are not"), "Aldric's romantic relationship check-in uses its romantic branch")
	aldric_simulation.campaign_journal.world_flags["aldric_character_arc"] = {"shared_burden":15}
	aldric_simulation.clock.world_seconds += 6.0 * 24.0 * 3600.0
	var measure_followup: Dictionary = {}
	for topic in SERVICE.topics_for_companion(aldric_simulation, "ser_aldric_thorne"):
		if String(topic.get("topic_id", "")) == "measure_aftermath":
			measure_followup = topic
	var measure_followup_line := SERVICE.resolve_topic(aldric_simulation, measure_followup)
	_check(String(measure_followup_line.get("text", "")).contains("carry the whole burden alone"), "Aldric's Measure follow-up uses the high shared-burden world-flag branch")
	var shared_topic: Dictionary = {}
	for topic in SERVICE.topics_for_companion(aldric_simulation, "ser_aldric_thorne"):
		if String(topic.get("topic_id", "")) == "shared_burden":
			shared_topic = topic
	_check(not shared_topic.is_empty(), "Aldric's shared-burden reflection requires his authored character arc")
	var shared_high := SERVICE.resolve_topic(aldric_simulation, shared_topic)
	_check(String(shared_high.get("text", "")).contains("feel indispensable"), "Aldric's high shared-burden topic uses its authored developed dialogue")
	aldric_simulation.campaign_journal.world_flags["aldric_character_arc"] = {"shared_burden":0}
	aldric_simulation.clock.world_seconds += 7.0 * 24.0 * 3600.0
	shared_topic = {}
	for topic in SERVICE.topics_for_companion(aldric_simulation, "ser_aldric_thorne"):
		if String(topic.get("topic_id", "")) == "shared_burden":
			shared_topic = topic
	var shared_low := SERVICE.resolve_topic(aldric_simulation, shared_topic)
	_check(String(shared_low.get("text", "")).contains("carry a responsibility badly"), "Aldric's low shared-burden topic retains its unresolved dialogue")
	aldric_simulation.campaign_journal.quests["wren_crown_quiet_hand"] = {"status":"completed"}
	var wren_opinion: Dictionary = {}
	for topic in SERVICE.topics_for_companion(aldric_simulation, "ser_aldric_thorne"):
		if String(topic.get("topic_id", "")) == "wren":
			wren_opinion = topic
	var wren_opinion_line := SERVICE.resolve_topic(aldric_simulation, wren_opinion)
	_check(String(wren_opinion_line.get("text", "")).contains("She is stronger now"), "Aldric's opinion of Wren changes after her Crown quest")
	aldric_simulation.free()


func _test_wren_evergreen_selection_and_cooldown() -> void:
	var simulation := WorldSimulation.new()
	_add_companion(simulation, "wren_talbot")
	_add_companion(simulation, "player")
	var relationships := STORE.relationship_state_for(simulation)
	relationships.ensure("wren_talbot", "feminine")
	var topics := SERVICE.topics_for_companion(simulation, "wren_talbot")
	var road_topic: Dictionary = {}
	for topic in topics:
		if String(topic.get("topic_id", "")) == "road_smalltalk":
			road_topic = topic
	_check(not road_topic.is_empty(), "Wren's evergreen road topic is available to a party companion")
	var resolved := SERVICE.resolve_topic(simulation, road_topic)
	_check(bool(resolved.get("ok", false)) and String(resolved.get("text", "")).contains("Feet hurt"), "Wren's road topic returns authored dialogue")
	var topics_after := SERVICE.topics_for_companion(simulation, "wren_talbot")
	for topic in topics_after:
		_check(String(topic.get("topic_id", "")) != "road_smalltalk", "A used topic respects its in-world cooldown")
	var saved := SERVICE.to_dict(simulation)
	var restored := WorldSimulation.new()
	_add_companion(restored, "wren_talbot")
	_add_companion(restored, "player")
	SERVICE.restore(restored, saved)
	var restored_topics := SERVICE.topics_for_companion(restored, "wren_talbot")
	for topic in restored_topics:
		_check(String(topic.get("topic_id", "")) != "road_smalltalk", "Topic cooldown survives save/load")



	simulation.free()
	restored.free()
func _test_source_conversation_memory_salience_and_history() -> void:
	var simulation := WorldSimulation.new()
	_add_companion(simulation, "wren_talbot")
	_add_companion(simulation, "player")
	_add_companion(simulation, "ser_aldric_thorne")
	_add_companion(simulation, "mirabel_quill")
	var player := simulation.get_character("player")
	player.max_health = 100
	player.health = 40
	simulation.campaign_journal.quests["wren_crown_quiet_hand"] = {"status":"completed","resolution":"public_truth"}
	simulation.campaign_journal.world_flags["hollowmere_event_fired"] = true
	simulation.campaign_journal.world_flags["player_is_lich"] = true
	var relationships := STORE.relationship_state_for(simulation)
	var wren_relationship := relationships.ensure("wren_talbot", "feminine")
	wren_relationship["familiarity"] = 60.0
	relationships.states["wren_talbot"] = wren_relationship

	var all_topics := SERVICE.topics_for_companion(simulation, "wren_talbot")
	var suggestions := SERVICE.suggested_topics_for_companion(simulation, "wren_talbot")
	_check(all_topics.size() >= 8, "The full eligible evergreen topic inventory remains available to systems and validation.")
	_check(suggestions.size() == 4, "The player-facing conversation hub follows the source default limit of four topics.")
	if suggestions.size() == 4:
		_check(String(suggestions[0].get("topic_id", "")) == "lich_tension", "Reactive lich dialogue receives the source salience boost.")
		_check(String(suggestions[1].get("topic_id", "")) == "crown_aftermath", "Unused quest-milestone dialogue ranks ahead of routine topics.")
		_check(String(suggestions[2].get("topic_id", "")) == "injury_check", "Reactive injury dialogue ranks above ordinary relationship and travel topics.")
		_check(float(suggestions[0].get("salience", 0.0)) > float(suggestions[3].get("salience", 0.0)), "Suggestions are ordered by source salience rather than registry order.")

	var road_topic: Dictionary = {}
	for topic in all_topics:
		if String(topic.get("topic_id", "")) == "road_smalltalk":
			road_topic = topic
			break
	var first_response := SERVICE.resolve_topic(simulation, road_topic)
	_check(bool(first_response.get("ok", false)), "A topic outside the four suggestions can still be resolved when explicitly selected by another system.")
	var memory := SERVICE.memory_for_companion(simulation, "wren_talbot")
	_check(memory.get("history", []).size() == 1, "A meaningful evergreen conversation is appended to companion history.")
	_check(String(memory.get("last_meaningful", {}).get("topic_id", "")) == "road_smalltalk", "The last meaningful conversation is retained for later companion systems.")
	_check(int(memory.get("last_meaningful", {}).get("variant_index", -1)) == int(first_response.get("variant_index", -2)), "Conversation memory records the exact authored dialogue variant.")
	var saved := STORE.to_dict(simulation)
	var restored := WorldSimulation.new()
	_add_companion(restored, "wren_talbot")
	_add_companion(restored, "player")
	_check(STORE.restore(restored, saved), "The existing campaign runtime store restores evergreen dialogue state.")
	var restored_memory := SERVICE.memory_for_companion(restored, "wren_talbot")
	_check(restored_memory == memory, "Conversation history and last meaningful topic survive campaign save/load.")

	for use_index in range(40):
		restored.clock.world_seconds += 3.0 * 86400.0
		var available_topic: Dictionary = {}
		for topic in SERVICE.topics_for_companion(restored, "wren_talbot"):
			if String(topic.get("topic_id", "")) == "road_smalltalk":
				available_topic = topic
				break
		var response := SERVICE.resolve_topic(restored, available_topic)
		_check(bool(response.get("ok", false)), "Repeated road conversation %d remains available after its source cooldown." % (use_index + 2))
	var capped_memory := SERVICE.memory_for_companion(restored, "wren_talbot")
	_check(capped_memory.get("history", []).size() == 40, "Conversation history retains the source maximum of forty entries.")
	_check(int(capped_memory.get("last_meaningful", {}).get("use", 0)) == 41, "Last meaningful conversation advances after older history entries roll off.")
	simulation.free()
	restored.free()


func _test_aldric_party_gates_and_persistence() -> void:
	var simulation := WorldSimulation.new()
	_add_companion(simulation, "ser_aldric_thorne")
	_add_companion(simulation, "player")
	var topics := SERVICE.topics_for_companion(simulation, "ser_aldric_thorne")
	var wren_topic_found := false
	for topic in topics:
		if String(topic.get("topic_id", "")) == "wren":
			wren_topic_found = true
	_check(not wren_topic_found, "Aldric's opinion of Wren stays hidden when Wren is absent")
	_add_companion(simulation, "wren_talbot")
	topics = SERVICE.topics_for_companion(simulation, "ser_aldric_thorne")
	for topic in topics:
		if String(topic.get("topic_id", "")) == "wren":
			wren_topic_found = true
	_check(wren_topic_found, "Aldric's opinion of Wren unlocks when Wren joins the party")
	var saved := STORE.to_dict(simulation)
	var restored := WorldSimulation.new()
	_add_companion(restored, "ser_aldric_thorne")
	_add_companion(restored, "player")
	_add_companion(restored, "wren_talbot")
	_check(STORE.restore(restored, saved), "Campaign runtime store restores evergreen dialogue state")

	simulation.free()
	restored.free()