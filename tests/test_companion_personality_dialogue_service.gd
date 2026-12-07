extends SceneTree

const SERVICE := preload("res://scripts/simulation/companion_personality_dialogue_service.gd")
const CONTENT := preload("res://scripts/simulation/companion_personality_dialogue_content.gd")
const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

var _failures := 0


func _initialize() -> void:
	_test_all_companion_pools()
	_test_topic_cooldown_and_exhaustion()
	_test_save_restore()
	if _failures > 0:
		push_error("%d personality dialogue assertion(s) failed." % _failures)
		quit(1)
		return
	print("Companion personality dialogue tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _simulation_with_party() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player"))
	var ids := ["wren_talbot", "ser_aldric_thorne", "mirabel_quill", "fenn_oakheart", "reyna_fletcher", "brother_alden"]
	var index := 0
	for companion_id in ids:
		var character_id: String = "companion_" + String(companion_id)
		var companion := CharacterState.new(character_id, companion_id, Vector2i(index + 1, 0))
		index += 1
		simulation.register_character(companion)
		_check(bool(simulation.recruit_companion(character_id).get("ok", false)), "%s joins the personality dialogue test party" % character_id)
	return simulation


func _test_all_companion_pools() -> void:
	var expected := {
		"wren_talbot": 2,
		"ser_aldric_thorne": 2,
		"mirabel_quill": 2,
		"fenn_oakheart": 2,
		"reyna_fletcher": 2,
		"brother_alden": 2
	}
	for companion_id in expected:
		var topics := CONTENT.topics_for(companion_id)
		_check(topics.size() == expected[companion_id], "%s has both source-authored personality topics" % companion_id)
		for topic_value in topics:
			var topic: Dictionary = topic_value
			_check(Array(topic.get("lines", [])).size() == 3, "%s:%s preserves all three authored variants" % [companion_id, String(topic.get("id", ""))])
	var simulation := _simulation_with_party()
	for companion_id in expected:
		var choices := SERVICE.choices_for_companion(simulation, companion_id)
		var expected_count := 2 if companion_id != "brother_alden" else 1
		_check(choices.size() == expected_count, "%s exposes eligible topics in the shared conversation menu" % companion_id)
	simulation.free()


func _test_topic_cooldown_and_exhaustion() -> void:
	var simulation := _simulation_with_party()
	var choices := SERVICE.choices_for_companion(simulation, "wren_talbot")
	_check(choices.size() == 2, "Wren starts with both personality topics available")
	var choice := choices[0]
	var result := SERVICE.resolve_choice(simulation, choice)
	_check(bool(result.get("ok", false)), "The selected authored personality topic resolves")
	_check(String(result.get("dialogue", {}).get("text", "")).length() > 30, "The response is an authored dialogue line")
	var after := SERVICE.choices_for_companion(simulation, "wren_talbot")
	var same_topic_available := false
	for next_choice in after:
		same_topic_available = same_topic_available or String(next_choice.get("id", "")) == String(choice.get("id", ""))
	_check(not same_topic_available, "The six/seven-day topic cooldown prevents immediate repetition")
	simulation.clock.world_seconds += 8.0 * 86400.0
	# The initial conversation consumes variant one; only two further uses remain.
	for index in range(2):
		var next_choices := SERVICE.choices_for_companion(simulation, "wren_talbot")
		var target: Dictionary = {}
		for candidate in next_choices:
			if String(candidate.get("id", "")) == String(choice.get("id", "")):
				target = candidate
				break
		_check(not target.is_empty(), "A personality topic returns after its cooldown until all variants are used")
		if not target.is_empty():
			SERVICE.resolve_choice(simulation, target)
		simulation.clock.world_seconds += 8.0 * 86400.0
	var exhausted := SERVICE.choices_for_companion(simulation, "wren_talbot")
	var still_available := false
	for candidate in exhausted:
		still_available = still_available or String(candidate.get("id", "")) == String(choice.get("id", ""))
	_check(not still_available, "A personality topic exhausts after its three authored variants")
	simulation.free()


func _test_save_restore() -> void:
	var simulation := _simulation_with_party()
	var choices := SERVICE.choices_for_companion(simulation, "mirabel_quill")
	_check(not choices.is_empty(), "Mirabel's personality topics are available")
	if not choices.is_empty():
		SERVICE.resolve_choice(simulation, choices[0])
	var saved := RUNTIME_STORE.to_dict(simulation)
	var restored := _simulation_with_party()
	_check(RUNTIME_STORE.restore(restored, saved), "Personality dialogue state restores through the companion campaign runtime")
	_check(SERVICE.to_dict(restored) == SERVICE.to_dict(simulation), "Topic use counts and cooldown timestamps survive save/load")
	_check(SERVICE.choices_for_companion(restored, "mirabel_quill").size() == SERVICE.choices_for_companion(simulation, "mirabel_quill").size(), "Restored topics retain the same availability")
	simulation.free()
	restored.free()
