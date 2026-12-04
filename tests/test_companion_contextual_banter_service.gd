extends SceneTree

const CONTENT = preload("res://scripts/simulation/companion_contextual_banter_content.gd")
const SERVICE = preload("res://scripts/simulation/companion_contextual_banter_service.gd")
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

var failures: int = 0


func _initialize() -> void:
	_test_authored_content_is_complete_for_all_core_companions()
	_test_pair_relationships_are_directional_and_capped()
	_test_context_and_opinion_topics()
	_test_banter_selection_and_campaign_persistence()
	if failures == 0:
		print("PASS: companion contextual banter service")
	else:
		push_error("FAIL: %d companion contextual banter checks" % failures)
	quit(0 if failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _new_simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	simulation.register_character(CharacterState.new("player", "Player"))
	var names := [
		["companion_wren_talbot", "Wren Talbot", "Feminine"],
		["companion_ser_aldric_thorne", "Ser Aldric Thorne", "Masculine"],
		["companion_mirabel_quill", "Mirabel Quill", "Feminine"],
		["companion_fenn_oakheart", "Fenn Oakheart", "Masculine"],
		["companion_reyna_fletcher", "Reyna Fletcher", "Feminine"],
		["companion_brother_alden", "Brother Alden", "Masculine"]
	]
	for row in names:
		var character := CharacterState.new(String(row[0]), String(row[1]))
		character.gender_presentation = String(row[2])
		simulation.register_character(character)
		simulation.recruit_companion(character.id)
	return simulation


func _test_authored_content_is_complete_for_all_core_companions() -> void:
	_check(CONTENT.CORE.size() == 6, "All six core companions are represented")
	_check(CONTENT.BANTER.size() == 15, "All fifteen unordered companion pairs have authored banter")
	_check(CONTENT.OPINIONS.size() == 6, "All six companions have an opinion table")
	_check(CONTENT.CONTEXT.size() == 6, "All six companions have contextual reactions")
	for name in CONTENT.CORE:
		_check(CONTENT.OPINIONS.get(name, {}).size() == 5, "%s has opinions about the other five companions" % name)
		_check(CONTENT.CONTEXT.get(name, {}).size() == 10, "%s has all ten contextual reaction types" % name)


func _test_pair_relationships_are_directional_and_capped() -> void:
	var simulation := _new_simulation()
	var wren_to_mirabel := SERVICE.adjust_directed_relationship(simulation, "wren_talbot", "mirabel_quill", {
		"friendship": 20.0, "trust": 15.0, "romantic_bond": 70.0, "attraction": 70.0
	}, "test Wren's feelings for Mirabel")
	var mirabel_to_wren := SERVICE.adjust_directed_relationship(simulation, "mirabel_quill", "wren_talbot", {
		"friendship": 5.0, "trust": 3.0, "romantic_bond": 10.0, "attraction": 10.0
	}, "test Mirabel's different feelings for Wren")
	_check(float(wren_to_mirabel.get("state", {}).get("attraction", 0.0)) == 30.0, "Wren's attraction toward another feminine-presenting companion respects her orientation cap")
	_check(float(mirabel_to_wren.get("state", {}).get("attraction", 0.0)) == 10.0, "The reverse attraction is stored independently")
	_check(float(SERVICE.directed_relationship_snapshot(simulation, "wren_talbot", "mirabel_quill").get("romantic_bond", 0.0)) == 70.0, "Directed romantic bond is persisted separately from friendship and attraction")
	_check(float(SERVICE.pair_state(simulation, "wren_talbot", "ser_aldric_thorne").get("warmth", 0.0)) == 7.0, "Source-authored baseline warmth is applied to Wren and Aldric")
	simulation.free()


func _test_context_and_opinion_topics() -> void:
	var simulation := _new_simulation()
	SERVICE.queue_context(simulation, "wren_talbot", "hard_fight", {"key": "test:fight", "urgency": 3.0})
	var topics := SERVICE.topics_for_companion(simulation, "wren_talbot")
	_check(topics.size() == 1 and String(topics[0].get("id", "")) == "companion_context:recent_shared_context", "A queued context event becomes a Wren conversation topic")
	var result := SERVICE.resolve_dialogue_choice(simulation, {"id": "companion_context:recent_shared_context", "companion_id": "wren_talbot"})
	_check(bool(result.get("ok", false)) and String(result.get("dialogue", {}).get("text", "")).contains("close"), "The selected context topic returns an authored Wren reaction")
	_check(SERVICE.pending_for(simulation, "wren_talbot").is_empty(), "Discussing a context event consumes it exactly once")
	for _hour in range(8):
		SERVICE.tick_pairs(simulation)
	topics = SERVICE.topics_for_companion(simulation, "wren_talbot")
	var has_mirabel_opinion := false
	for topic in topics:
		if String(topic.get("id", "")) == "companion_opinion:mirabel_quill":
			has_mirabel_opinion = true
	_check(has_mirabel_opinion, "A companion opinion topic unlocks after the authored familiarity threshold")
	var opinion := SERVICE.resolve_dialogue_choice(simulation, {"id": "companion_opinion:mirabel_quill", "companion_id": "wren_talbot"})
	_check(bool(opinion.get("ok", false)) and String(opinion.get("dialogue", {}).get("text", "")).contains("Mirabel"), "The opinion topic uses Wren's authored view of Mirabel")
	simulation.free()


func _test_banter_selection_and_campaign_persistence() -> void:
	var simulation := _new_simulation()
	simulation.clock.world_seconds = 20000.0
	var banter := SERVICE.run_banter(simulation, "idle")
	_check(not banter.is_empty() and String(banter.get("text", "")).contains(":"), "The shared pair selector returns a formatted companion exchange")
	var saved := RUNTIME_STORE.to_dict(simulation)
	var restored := _new_simulation()
	_check(RUNTIME_STORE.restore(restored, saved), "The campaign runtime store restores contextual banter state")
	var restored_pair := SERVICE.pair_state(restored, "wren_talbot", "ser_aldric_thorne")
	_check(int(restored_pair.get("interactions", 0)) == 1, "Pair banter interaction history survives save/load")
	var directed := SERVICE.directed_relationship_snapshot(restored, "wren_talbot", "mirabel_quill")
	_check(float(directed.get("attraction", 0.0)) == 30.0, "Companion-to-companion attraction survives save/load")
	simulation.free()
	restored.free()
