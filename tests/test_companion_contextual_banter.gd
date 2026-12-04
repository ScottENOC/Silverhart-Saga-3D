extends SceneTree

const CONTENT := preload("res://scripts/simulation/companion_contextual_banter_content.gd")
const SERVICE := preload("res://scripts/simulation/companion_contextual_banter_service.gd")
const RUNTIME := preload("res://scripts/simulation/companion_contextual_banter_runtime_service.gd")
const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const DIALOGUE_SERVICE := preload("res://scripts/simulation/companion_campaign_dialogue_service.gd")

var _failures := 0


func _initialize() -> void:
	_check(CONTENT.CORE.size() == 6, "The complete source companion roster is retained.")
	_check(CONTENT.BANTER.size() == 15, "All fifteen pair exchanges are present.")
	var opinion_count := 0
	for values in CONTENT.OPINIONS.values():
		opinion_count += values.size()
	_check(opinion_count == 30, "All thirty companion opinions are present.")
	var context_count := 0
	for values in CONTENT.CONTEXT.values():
		context_count += values.size()
	_check(context_count == 60, "All sixty context reactions are present.")

	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var wren := CharacterState.new("companion_wren_talbot", "Wren Talbot")
	var aldric := CharacterState.new("companion_ser_aldric_thorne", "Ser Aldric Thorne")
	simulation.register_character(wren)
	simulation.register_character(aldric)
	_check(bool(simulation.recruit_companion(wren.id).get("ok", false)), "Wren can join the test party.")
	_check(bool(simulation.recruit_companion(aldric.id).get("ok", false)), "Aldric can join the test party.")
	RUNTIME.process_tick(simulation)
	_check(float(simulation.companion_bonds.snapshot(wren.id, aldric.id).get("familiarity", 0.0)) == 11.0, "Shared party time seeds source familiarity and advances it hourly.")
	_check(float(simulation.companion_bonds.snapshot(aldric.id, wren.id).get("familiarity", 0.0)) == 11.0, "Shared party familiarity advances independently in both directions.")

	var locked_choices := SERVICE.opinion_choices(simulation, wren.id)
	_check(locked_choices.is_empty(), "Companion opinions remain unavailable before the pair knows each other.")
	simulation.companion_bonds.adjust(wren.id, aldric.id, {"familiarity": 7.0}, "opinion unlock test")
	var available_choices := SERVICE.opinion_choices(simulation, wren.id)
	_check(available_choices.size() == 1, "Wren's opinion of Aldric unlocks at the authored pair-familiarity threshold.")
	var wren_menu := DIALOGUE_SERVICE.conversation_for_companion(simulation, wren.id)
	var opinion_choice_found := false
	for choice_value in wren_menu.get("choices", []):
		if String(choice_value.get("id", "")) == "companion_opinion:" + aldric.id:
			opinion_choice_found = true
	_check(opinion_choice_found, "The opinion topic is surfaced in Wren's ordinary dialogue menu.")
	var opinion := DIALOGUE_SERVICE.resolve_dialogue_choice(simulation, available_choices[0])
	_check(bool(opinion.get("ok", false)), "The unlocked opinion resolves through the companion dialogue service.")
	_check(String(opinion.get("dialogue", {}).get("text", "")).contains("exhausting"), "Wren's authored opinion of Aldric is preserved.")

	var aldric_to_wren := SERVICE.opinion_choices(simulation, aldric.id)
	_check(aldric_to_wren.is_empty(), "Familiarity in one direction does not silently unlock the reverse opinion.")
	simulation.companion_bonds.adjust(aldric.id, wren.id, {"familiarity": 7.0}, "reverse opinion unlock test")
	aldric_to_wren = SERVICE.opinion_choices(simulation, aldric.id)
	_check(aldric_to_wren.size() == 1, "The reverse opinion unlocks only after Aldric's own familiarity develops.")
	var reverse_opinion := SERVICE.resolve_opinion(simulation, aldric_to_wren[0])
	_check(String(reverse_opinion.get("dialogue", {}).get("text", "")).contains("authority"), "Aldric's authored opinion of Wren is preserved.")

	var wren_pair := RUNTIME.pair_state(simulation, wren.id, aldric.id)
	_check(float(wren_pair.get("warmth", 0.0)) == 7.0, "The source pair warmth baseline is retained separately from directional bond axes.")
	RUNTIME.pair_affinity(simulation, wren.id, aldric.id, 1.0, "shared difficult fight")
	_check(float(RUNTIME.pair_state(simulation, wren.id, aldric.id).get("warmth", 0.0)) == 8.0, "A contextual event can adjust the source pair warmth value.")
	simulation.clock.world_seconds = CONTENT.PAIR_COOLDOWN_SECONDS
	var selected_pair := RUNTIME.choose_pair(simulation)
	_check(String(selected_pair.get("key", "")) == "Ser Aldric Thorne|Wren Talbot", "The runtime selects an eligible source pair for contextual banter.")
	RUNTIME.record_pair_banter(simulation, wren.id, aldric.id)
	_check(RUNTIME.choose_pair(simulation).is_empty(), "The four-hour source pair cooldown prevents immediate repetition.")

	_check(RUNTIME.queue_context(simulation, wren.id, "hard_fight", {"key":"test:hard_fight","urgency":3.0}), "A hard-fight reaction can be queued for Wren.")
	var context_menu := DIALOGUE_SERVICE.conversation_for_companion(simulation, wren.id)
	var context_choice: Dictionary = {}
	for choice_value in context_menu.get("choices", []):
		if String(choice_value.get("id", "")).begins_with("companion_context:"):
			context_choice = choice_value
	_check(String(context_choice.get("id", "")).begins_with("companion_context:"), "Queued contextual reactions become ordinary companion dialogue topics.")
	var context_result := DIALOGUE_SERVICE.resolve_dialogue_choice(simulation, context_choice)
	var context_text := String(context_result.get("dialogue", {}).get("text", ""))
	_check(bool(context_result.get("ok", false)) and (context_text.contains("too close") or context_text.contains("still breathing")), "The queued hard-fight topic resolves to one of Wren's authored reactions.")
	_check(RUNTIME.context_choice_for_companion(simulation, wren.id).is_empty(), "A resolved contextual reaction is consumed once.")

	RUNTIME.queue_context(simulation, wren.id, "companion_badly_hurt", {"key":"test:companion_hurt","other_name":"Aldric"})
	var hurt_choice := RUNTIME.context_choice_for_companion(simulation, wren.id)
	var hurt_result := RUNTIME.resolve_context(simulation, hurt_choice)
	_check(String(hurt_result.get("dialogue", {}).get("text", "")).contains("Aldric seems to be who they mean."), "Companion injury reactions retain the identity of the injured companion.")

	RUNTIME.notify_location_entered(simulation, "Hollowmere")
	_check(RUNTIME.context_choice_for_companion(simulation, wren.id).is_empty(), "The first visit to a companion's home does not count as a return.")
	RUNTIME.notify_location_entered(simulation, "Hollowmere")
	var return_choice := RUNTIME.context_choice_for_companion(simulation, wren.id)
	_check(String(return_choice.get("label", "")).contains("back"), "Revisiting a companion's home queues the authored return-home reaction.")
	var return_result := RUNTIME.resolve_context(simulation, return_choice)
	_check(bool(return_result.get("ok", false)), "The return-home reaction resolves through the event queue.")

	var camp := simulation.camp_simulation
	camp.phase = "evening"
	camp.site = {"hex": Vector2i(4, 5)}
	camp.environment = {"rain_intensity": 0.6}
	camp.sleeping_arrangements = [{"tent_index":0,"character_ids":[player.id,wren.id]}]
	camp.night_watch_schedule = [{"watcher_ids":[player.id,wren.id]}]
	RUNTIME.handle_camp_started(simulation)
	_check(RUNTIME.pending_for(simulation, wren.id).size() >= 3, "Shared tent, shared watch and rainy-camp reactions are queued from camp state.")

	player.max_health = 100
	player.health = 100
	wren.max_health = 100
	wren.health = 100
	aldric.max_health = 100
	aldric.health = 100
	RUNTIME.handle_combat_started(simulation)
	player.health = 30
	aldric.health = 20
	RUNTIME.handle_combat_ended(simulation)
	var combat_events := RUNTIME.pending_for(simulation, wren.id)
	var has_player_hurt := false
	var has_companion_hurt := false
	var has_camp_ambush := false
	for event in combat_events:
		var event_type := String(event.get("type", ""))
		has_player_hurt = has_player_hurt or event_type == "player_badly_hurt"
		has_companion_hurt = has_companion_hurt or event_type == "companion_badly_hurt"
		has_camp_ambush = has_camp_ambush or event_type == "camp_ambush"
	_check(has_player_hurt and has_companion_hurt and has_camp_ambush, "Combat events queue player injury, companion injury and camp ambush reactions.")

	RUNTIME.queue_context(simulation, wren.id, "relationship_strain", {"key":"test:pending_save"})
	var saved := RUNTIME_STORE.to_dict(simulation)
	var restored := WorldSimulation.new()
	restored.register_character(CharacterState.new("player", "Player"))
	var restored_wren := CharacterState.new("companion_wren_talbot", "Wren Talbot")
	var restored_aldric := CharacterState.new("companion_ser_aldric_thorne", "Ser Aldric Thorne")
	restored.register_character(restored_wren)
	restored.register_character(restored_aldric)
	restored.recruit_companion(restored_wren.id)
	restored.recruit_companion(restored_aldric.id)
	_check(RUNTIME_STORE.restore(restored, saved), "Contextual banter event state restores with the campaign runtime store.")
	_check(not RUNTIME.context_choice_for_companion(restored, restored_wren.id).is_empty(), "A pending companion reaction survives save/load.")
	_check(float(RUNTIME.pair_state(restored, restored_wren.id, restored_aldric.id).get("warmth", 0.0)) == 8.0, "Pair warmth and its contextual history survive save/load.")
	RUNTIME.queue_context(restored, restored_wren.id, "rainy_camp", {"key":"test:rain"})
	var restored_choice := RUNTIME.context_choice_for_companion(restored, restored_wren.id)
	_check(not restored_choice.is_empty(), "Contextual topics remain usable after campaign restoration.")

	simulation.free()
	restored.free()
	if _failures > 0:
		push_error("%d contextual banter assertion(s) failed." % _failures)
		quit(1)
		return
	print("Companion contextual banter tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
