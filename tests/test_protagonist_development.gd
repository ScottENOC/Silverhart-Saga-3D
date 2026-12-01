extends SceneTree

const DEVELOPMENT_STATE = preload("res://scripts/simulation/protagonist_development_state.gd")
const DEVELOPMENT_SERVICE = preload("res://scripts/simulation/protagonist_development_service.gd")
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const COMPANION_DIALOGUE = preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")
const CAMP_DIRECTOR = preload("res://scripts/presentation/camp_party_activity_director.gd")

var test_controlled_character_id := ""


func _initialize() -> void:
	call_deferred("_run")


func _controlled_character_id_for_test() -> String:
	return test_controlled_character_id


func _run() -> void:
	var failures := 0
	var state := DEVELOPMENT_STATE.new()
	var first := state.add_evidence("arcane_magic", 4.0, "test:arcane:1", "dialogue")
	var repeated := state.add_evidence("arcane_magic", 4.0, "test:arcane:1", "dialogue")
	if not bool(first.get("changed", false)) or bool(repeated.get("changed", true)):
		failures += 1
	if state.score_for("arcane_magic") <= 0.0:
		failures += 1
	var restored := DEVELOPMENT_STATE.new()
	if not restored.from_dict(state.to_dict()) or not is_equal_approx(restored.score_for("arcane_magic"), state.score_for("arcane_magic")):
		failures += 1

	var world := WorldSimulation.new()
	var player := CharacterState.new("player", "The Wanderer", Vector2i.ZERO)
	var reyna := CharacterState.new("companion_reyna_fletcher", "Reyna Fletcher", Vector2i(1, 0))
	if DEVELOPMENT_SERVICE._canonical_companion_id(reyna.id) != "reyna_fletcher":
		failures += 1
	world.register_character(player)
	world.register_character(reyna)
	world.campaign_journal = CampaignJournal.new()
	world.restore_party_members(["player", reyna.id])
	player.class_levels["wizard"] = 2
	var class_sync := DEVELOPMENT_SERVICE.sync_class_levels(world)
	if not bool(class_sync.get("ok", false)) or DEVELOPMENT_SERVICE.state_for(world).score_for("arcane_magic") <= 0.0:
		failures += 1
	var relationships := RUNTIME_STORE.relationship_state_for(world)
	relationships.adjust("reyna_fletcher", {"familiarity": 30.0, "trust": 30.0, "friendship": 35.0}, "test:relationship")
	var authored_topic := COMPANION_DIALOGUE.resolve_dialogue_choice(world, {"id": "protagonist_interest:arcane_magic", "companion_id": reyna.id})
	if not bool(authored_topic.get("handled", false)) or not bool(authored_topic.get("ok", false)):
		failures += 1
	var evidence := {
		"interests": {"arcane_magic": 4.0},
		"shared_topic": "arcane_magic",
		"shared_interest_weight": 4.0
	}
	var choice := DEVELOPMENT_SERVICE.record_dialogue_choice(world, reyna.id, "arcane_magic", "spell_theory", evidence, "test:choice:magic")
	var duplicate_choice := DEVELOPMENT_SERVICE.record_dialogue_choice(world, reyna.id, "arcane_magic", "spell_theory", evidence, "test:choice:magic")
	if not bool(choice.get("changed", false)) or bool(duplicate_choice.get("changed", true)):
		failures += 1
	var exchange := DEVELOPMENT_SERVICE.build_idle_exchange(world, reyna.id, 1)
	if String(exchange.get("kind", "")) != "protagonist_idle":
		failures += 1
	if String(exchange.get("topic", "")) != "arcane_magic":
		failures += 1
	if exchange.get("lines", []).size() != 2 or String(exchange.lines[0].get("character_id", "")) != "player":
		failures += 1
	var familiarity_before_idle: float = float(relationships.snapshot("reyna_fletcher").get("familiarity", 0.0))
	DEVELOPMENT_SERVICE.record_idle_exchange(world, exchange)
	if float(relationships.snapshot("reyna_fletcher").get("familiarity", 0.0)) != float(familiarity_before_idle):
		failures += 1
	if not DEVELOPMENT_SERVICE.build_idle_exchange(world, reyna.id, 2).is_empty():
		failures += 1
	# Exercise the actual starting party shape: protagonist plus Wren, with no
	# other recruited companions available to satisfy the scheduler or dialogue pool.
	var wren_world := WorldSimulation.new()
	var wren_player := CharacterState.new("player", "The Wanderer", Vector2i.ZERO)
	var wren := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i(1, 0))
	wren_world.register_character(wren_player)
	wren_world.register_character(wren)
	wren_world.campaign_journal = CampaignJournal.new()
	wren_world.restore_party_members(["player", wren.id])
	var wren_relationships := RUNTIME_STORE.relationship_state_for(wren_world)
	var wren_starting_bond := wren_relationships.snapshot("wren_talbot")
	if float(wren_starting_bond.get("familiarity", 0.0)) < 25.0 or float(wren_starting_bond.get("trust", 0.0)) < 25.0 or float(wren_starting_bond.get("friendship", 0.0)) < 30.0:
		failures += 1
	var wren_conversation := COMPANION_DIALOGUE.conversation_for_companion(wren_world, wren.id)
	var wren_topic_count := 0
	var has_wren_combat_topic := false
	var has_wren_food_topic := false
	var has_wren_weather_topic := false
	for topic_choice in wren_conversation.get("choices", []):
		var topic_id := String(topic_choice.get("id", ""))
		if topic_id.begins_with("protagonist_interest:"):
			wren_topic_count += 1
		if topic_id == "protagonist_interest:combat":
			has_wren_combat_topic = true
		if topic_id == "protagonist_interest:food":
			has_wren_food_topic = true
		if topic_id == "protagonist_interest:weather":
			has_wren_weather_topic = true
	if wren_topic_count < 9 or not has_wren_combat_topic or not has_wren_food_topic or not has_wren_weather_topic:
		failures += 1
	var wren_topic := COMPANION_DIALOGUE.resolve_dialogue_choice(wren_world, {"id": "protagonist_interest:combat", "companion_id": wren.id})
	if not bool(wren_topic.get("handled", false)) or not bool(wren_topic.get("ok", false)):
		failures += 1
	var wren_evidence := DEVELOPMENT_SERVICE.record_dialogue_choice(wren_world, wren.id, "combat", "sword_practice", {
		"interests": {"combat": 1.0}, "shared_topic": "combat", "shared_interest_weight": 1.0
	}, "test:wren:combat:1")
	var wren_evidence_second := DEVELOPMENT_SERVICE.record_dialogue_choice(wren_world, wren.id, "combat", "sword_practice", {
		"interests": {"combat": 1.0}, "shared_topic": "combat", "shared_interest_weight": 1.0
	}, "test:wren:combat:2")
	if not bool(wren_evidence.get("changed", false)) or not bool(wren_evidence_second.get("changed", false)):
		failures += 1
	var wren_exchange := DEVELOPMENT_SERVICE.build_idle_exchange(wren_world, wren.id, 3)
	if String(wren_exchange.get("kind", "")) != "protagonist_idle" or String(wren_exchange.get("topic", "")) != "combat":
		failures += 1
	if wren_exchange.get("lines", []).size() != 2 or String(wren_exchange.lines[1].get("character_id", "")) != wren.id:
		failures += 1
	wren_world.camp_simulation.phase = "evening"
	wren_world.camp_simulation.party_ids = ["player", wren.id]
	var camp_director = CAMP_DIRECTOR.new()
	camp_director.configure(wren_world, Callable(), Callable(self, "_controlled_character_id_for_test"))
	test_controlled_character_id = wren.id
	camp_director._process_social_exchanges(22.0)
	if not camp_director._social_pause_remaining.is_empty():
		failures += 1
	if not DEVELOPMENT_SERVICE.build_idle_exchange(wren_world, wren.id, 4).is_empty():
		failures += 1
	camp_director.free()
	var saved := RUNTIME_STORE.to_dict(world)
	var restored_world := WorldSimulation.new()
	if not RUNTIME_STORE.restore(restored_world, saved):
		failures += 1
	var restored_development := RUNTIME_STORE.protagonist_development_state_for(restored_world)
	if restored_development.score_for("arcane_magic") <= 0.0:
		failures += 1
	if restored_development.last_idle_exchange_seconds("reyna_fletcher", "arcane_magic") != 0.0:
		failures += 1

	if failures > 0:
		push_error("Protagonist development assertions failed: %d" % failures)
		quit(1)
		return
	print("Protagonist development tests passed.")
	quit(0)
