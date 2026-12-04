extends SceneTree

const SERVICE := preload("res://scripts/simulation/companion_contextual_banter_service.gd")
const CONTENT := preload("res://scripts/simulation/companion_contextual_banter_content.gd")
const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

var _failures := 0


func _initialize() -> void:
	_test_full_six_companion_content()
	_test_pairwise_relationship_seed_and_idle_banter()
	_test_opinion_topics_and_contextual_reactions()
	_test_camp_context_and_save_restore()
	if _failures > 0:
		push_error("%d contextual companion banter assertion(s) failed." % _failures)
		quit(1)
		return
	print("Companion contextual banter tests passed.")
	quit(0)


func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _simulation_with_companions() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var axial := Vector2i(1, 0)
	for companion_id in CONTENT.CORE_IDS:
		var character_id := "companion_" + companion_id
		var companion := CharacterState.new(character_id, SERVICE.display_name(companion_id), axial)
		axial.x += 1
		simulation.register_character(companion)
		var recruited := simulation.recruit_companion(character_id)
		_check(bool(recruited.get("ok", false)), "%s joins the test party" % character_id)
	return simulation


func _test_full_six_companion_content() -> void:
	_check(CONTENT.CORE_IDS.size() == 6, "The complete six-companion source roster is present")
	var contextual_reaction_count := 0
	for companion_context in CONTENT.CONTEXT.values():
		for reaction_lines in companion_context.values():
			contextual_reaction_count += reaction_lines.size()
	_check(contextual_reaction_count == 62, "All 62 source-authored contextual reactions are ported")
	_check(CONTENT.BANTER.size() == 15, "All fifteen authored companion-pair banter sets are ported")
	for pair_key in CONTENT.BANTER:
		var rows: Array = CONTENT.BANTER[pair_key]
		_check(rows.size() == 3, "%s retains all three authored exchanges" % String(pair_key))
	for companion_name in CONTENT.OPINIONS:
		var opinions: Dictionary = CONTENT.OPINIONS[companion_name]
		_check(opinions.size() == 5, "%s has authored opinions about the other five companions" % String(companion_name))
		var contexts: Dictionary = CONTENT.CONTEXT.get(companion_name, {})
		_check(contexts.size() == 10, "%s has all ten contextual reaction categories" % String(companion_name))


func _test_pairwise_relationship_seed_and_idle_banter() -> void:
	var simulation := _simulation_with_companions()
	SERVICE.seed_party_bonds(simulation)
	var wren_to_aldric := simulation.companion_bonds.snapshot("wren_talbot", "ser_aldric_thorne")
	var aldric_to_wren := simulation.companion_bonds.snapshot("ser_aldric_thorne", "wren_talbot")
	_check(float(wren_to_aldric.get("familiarity", 0.0)) == 10.0, "Source pair familiarity is seeded into the directional bond system")
	_check(float(wren_to_aldric.get("friendship", 0.0)) > 0.0, "Source pair warmth seeds a starting friendship baseline")
	_check(float(aldric_to_wren.get("friendship", 0.0)) > 0.0, "The reciprocal relationship is represented independently")
	_check(float(wren_to_aldric.get("romantic_bond", 0.0)) == 0.0 and float(wren_to_aldric.get("attraction", 0.0)) == 0.0, "Banter never invents romance or attraction")
	var exchange := SERVICE.run_banter(simulation, true, "test")
	_check(String(exchange.get("scene_id", "")) == "companion_contextual_banter", "A pair with authored source dialogue can banter autonomously")
	_check(String(exchange.get("text", "")).contains(":"), "The authored speaker order and lines are retained")
	var saved_runtime := RUNTIME_STORE.to_dict(simulation)
	var saved_world := simulation.to_dict()
	var restored := _simulation_with_companions()
	restored.load_dict(saved_world)
	_check(RUNTIME_STORE.restore(restored, saved_runtime), "Contextual event state restores with the campaign runtime")
	_check(restored.companion_bonds.to_dict() == simulation.companion_bonds.to_dict(), "Directional companion bonds persist with the world save")
	_check(SERVICE.to_dict(restored).get("pair_interactions", {}) == SERVICE.to_dict(simulation).get("pair_interactions", {}), "Pair banter selection history persists")
	simulation.free()
	restored.free()


func _test_opinion_topics_and_contextual_reactions() -> void:
	var simulation := _simulation_with_companions()
	SERVICE.seed_party_bonds(simulation)
	simulation.companion_bonds.set_relationship("wren_talbot", "ser_aldric_thorne", {"familiarity": 20.0, "friendship": 35.0, "trust": 30.0})
	simulation.companion_bonds.set_relationship("ser_aldric_thorne", "wren_talbot", {"familiarity": 20.0, "friendship": 35.0, "trust": 30.0})
	var choices := SERVICE.choices_for_companion(simulation, "wren_talbot")
	var opinion_found := false
	for choice in choices:
		if String(choice.get("id", "")) == "companion_context:opinion:ser_aldric_thorne":
			opinion_found = true
	_check(opinion_found, "Companions can ask about another companion once their relationship is familiar")
	var opinion := SERVICE.resolve_choice(simulation, {"id":"companion_context:opinion:ser_aldric_thorne","companion_id":"wren_talbot"})
	_check(bool(opinion.get("ok", false)) and String(opinion.get("dialogue", {}).get("text", "")).contains("Aldric"), "The opinion topic returns the correct authored line")
	var after_opinion_choices := SERVICE.choices_for_companion(simulation, "wren_talbot")
	var opinion_reoffered := false
	for choice in after_opinion_choices:
		opinion_reoffered = opinion_reoffered or String(choice.get("id", "")) == "companion_context:opinion:ser_aldric_thorne"
	_check(not opinion_reoffered, "Companion opinions respect the source two-day cooldown")
	_check(SERVICE.queue(simulation, "wren_talbot", "hard_fight", {"key":"test:hard_fight","urgency":3}), "A contextual event can be queued for its companion")
	var pending_choices := SERVICE.choices_for_companion(simulation, "wren_talbot")
	_check(not pending_choices.is_empty() and String(pending_choices[0].get("id", "")) == "companion_context:pending", "The highest-priority pending context is surfaced in the talk menu")
	var pending := SERVICE.resolve_choice(simulation, {"id":"companion_context:pending","companion_id":"wren_talbot"})
	_check(bool(pending.get("ok", false)) and (String(pending.get("dialogue", {}).get("text", "")).contains("too close") or String(pending.get("dialogue", {}).get("text", "")).contains("still breathing")), "The contextual reaction uses Wren's authored hard-fight lines")
	_check(SERVICE.choices_for_companion(simulation, "wren_talbot").is_empty() or String(SERVICE.choices_for_companion(simulation, "wren_talbot")[0].get("id", "")) != "companion_context:pending", "Discussing a contextual event consumes it")
	simulation.free()


func _test_camp_context_and_save_restore() -> void:
	var simulation := _simulation_with_companions()
	var result := simulation.camp_simulation.begin_camp(
		{"walkable": true, "site_id": "test_rainy_camp", "started_at": 100.0},
		simulation.get_party_member_ids(),
		{"weather_type": "rain"},
		{"tents": 1}
	)
	_check(bool(result.get("ok", false)), "A test camp can be established")
	simulation.camp_simulation.assignments["player"] = {"activity": "watch"}
	simulation.camp_simulation.assignments["companion_wren_talbot"] = {"activity": "watch"}
	var exchange := SERVICE.on_camp_started(simulation, simulation.camp_simulation.site)
	_check(String(exchange.get("scene_id", "")) == "companion_contextual_banter", "Camp can trigger authored pair banter")
	var state := SERVICE.to_dict(simulation)
	var has_tent_event := false
	var has_rain_event := false
	var has_watch_event := false
	for event in state.get("pending", []):
		has_tent_event = has_tent_event or String(event.get("type", "")) == "first_shared_tent"
		has_rain_event = has_rain_event or String(event.get("type", "")) == "rainy_camp"
		has_watch_event = has_watch_event or String(event.get("type", "")) == "first_shared_watch"
	_check(has_tent_event, "Sharing a tent with the player queues the one-time shelter conversation")
	_check(has_rain_event, "Rain at camp queues the contextual weather conversation")
	_check(has_watch_event, "Sharing watch with the player queues the one-time watch conversation")
	var saved := state.duplicate(true)
	var restored := _simulation_with_companions()
	_check(SERVICE.restore(restored, saved), "Pending contextual moments restore from save data")
	_check(SERVICE.to_dict(restored).get("pending", []).size() == saved.get("pending", []).size(), "Queued moments survive save/load")
	simulation.free()
	restored.free()
