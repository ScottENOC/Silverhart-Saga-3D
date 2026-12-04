extends SceneTree

const SERVICE = preload("res://scripts/simulation/companion_evergreen_dialogue_service.gd")
const STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")

var failures := 0


func _initialize() -> void:
	_test_wren_evergreen_selection_and_cooldown()
	_test_aldric_party_gates_and_persistence()
	_test_personality_conversation_pools()
	_test_alden_personality_quest_gate()
	_test_other_companion_evergreen_pools()
	_test_resolution_specific_milestone_reflections()
	_test_legacy_world_flag_topic_gates()
	_test_friendship_fallback_and_asexual_romance_variant()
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
		_add_companion(simulation, String(case_data.companion))
		_add_companion(simulation, "player")
		simulation.campaign_journal.quests[String(case_data.quest)] = {
			"status":"completed",
			"decisions":{"resolution":String(case_data.resolution)}
		}
		var topics := SERVICE.topics_for_companion(simulation, String(case_data.companion))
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
		{"id":"mirabel_quill","flag":"campaign2_court_wizard_present","topic":"thessaly","npc":false},
		{"id":"reyna_fletcher","flag":"campaign2_northwatch_center_unlocked","topic":"northwatch","npc":false},
		{"id":"brother_alden","flag":"phylactery_returned","topic":"death_and_necromancy","npc":true}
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
		simulation.set_meta(String(case_data.flag), true)
		var topics := SERVICE.topics_for_character(simulation, character_id) if bool(case_data.npc) else SERVICE.topics_for_companion(simulation, character_id)
		var selected: Dictionary = {}
		for topic in topics:
			if String(topic.get("topic_id", "")) == String(case_data.topic):
				selected = topic
				break
		_check(not selected.is_empty(), "%s legacy campaign flag unlocks %s" % [character_id, String(case_data.topic)])
		var response := SERVICE.resolve_topic(simulation, selected)
		_check(bool(response.get("ok", false)), "%s world-flag topic resolves" % character_id)
		simulation.free()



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
	_add_companion(aldric_simulation, "brother_alden")
	_add_companion(aldric_simulation, "player")
	var aldric_relationships := STORE.relationship_state_for(aldric_simulation)
	var aldric_state := aldric_relationships.ensure("brother_alden", "masculine")
	aldric_state["friendship"] = 60.0
	aldric_state["romantic_bond"] = 60.0
	aldric_relationships.states["brother_alden"] = aldric_state
	var relationship := SERVICE.relationship_for(aldric_simulation, "brother_alden")
	_check(String(relationship.get("mode", "")) == "asexual_romance", "Alden's asexual-romance mode is available to evergreen relationship selection")
	var topic := {}
	for item in SERVICE.topics_for_companion(aldric_simulation, "brother_alden"):
		if String(item.get("topic_id", "")) == "relationship_checkin":
			topic = item
			break
	var response := SERVICE.resolve_topic(aldric_simulation, topic)
	_check(String(response.get("text", "")).contains("People ask whether love without desire") or String(response.get("text", "")).contains("Alden smiles softly"), "Alden receives romantic check-in text for asexual romance")
	aldric_simulation.free()



func _test_personality_conversation_pools() -> void:
	var cases := [
		{"id":"wren_talbot","topic":"values_mercy_truth","speaker":"Wren Talbot","npc":false},
		{"id":"ser_aldric_thorne","topic":"values_duty_mercy","speaker":"Ser Aldric Thorne","npc":false},
		{"id":"mirabel_quill","topic":"values_knowledge","speaker":"Mirabel Quill","npc":false},
		{"id":"fenn_oakheart","topic":"values_stewardship","speaker":"Fenn Oakheart","npc":true},
		{"id":"reyna_fletcher","topic":"values_trust","speaker":"Reyna Fletcher","npc":false},
		{"id":"brother_alden","topic":"values_compassion","speaker":"Brother Alden","npc":true}
	]
	for case_value in cases:
		var case_data: Dictionary = case_value
		var simulation := WorldSimulation.new()
		var character_id := String(case_data.id)
		if bool(case_data.npc):
			var npc := CharacterState.new()
			npc.id = character_id
			npc.display_name = String(case_data.speaker)
			simulation.characters[character_id] = npc
		else:
			_add_companion(simulation, character_id)
		_add_companion(simulation, "player")
		var topics := SERVICE.topics_for_character(simulation, character_id)
		var selected: Dictionary = {}
		for topic in topics:
			if String(topic.get("topic_id", "")) == String(case_data.topic):
				selected = topic
				break
		_check(not selected.is_empty(), "%s exposes its authored personality conversation" % String(case_data.speaker))
		var response := SERVICE.resolve_topic(simulation, selected)
		_check(bool(response.get("ok", false)), "%s personality conversation resolves" % String(case_data.speaker))
		_check(String(response.get("speaker", "")) == String(case_data.speaker) and not String(response.get("text", "")).is_empty(), "%s retains personality conversation speaker and text" % String(case_data.speaker))
		simulation.free()



func _test_alden_personality_quest_gate() -> void:
	var simulation := WorldSimulation.new()
	var alden := CharacterState.new()
	alden.id = "brother_alden"
	alden.display_name = "Brother Alden"
	simulation.characters[alden.id] = alden
	_add_companion(simulation, "player")
	var topics := SERVICE.topics_for_character(simulation, alden.id)
	var found := false
	for topic in topics:
		if String(topic.get("topic_id", "")) == "values_names":
			found = true
	_check(not found, "Alden's names conversation stays gated before The Uncounted begins")
	simulation.campaign_journal.quests["alden_uncounted"] = {"status":"active"}
	topics = SERVICE.topics_for_character(simulation, alden.id)
	var selected: Dictionary = {}
	for topic in topics:
		if String(topic.get("topic_id", "")) == "values_names":
			selected = topic
			break
	_check(not selected.is_empty(), "Alden's names conversation unlocks once The Uncounted is present")
	var response := SERVICE.resolve_topic(simulation, selected)
	_check(bool(response.get("ok", false)) and String(response.get("text", "")).contains("six dead"), "Alden's names conversation resolves with authored text")
	simulation.free()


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
