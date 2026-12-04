extends SceneTree

const CONTENT := preload("res://scripts/simulation/companion_contextual_banter_content.gd")
const SERVICE := preload("res://scripts/simulation/companion_contextual_banter_service.gd")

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

	var locked_choices := SERVICE.opinion_choices(simulation, wren.id)
	_check(locked_choices.is_empty(), "Companion opinions remain unavailable before the pair knows each other.")
	simulation.companion_bonds.adjust(wren.id, aldric.id, {"familiarity": 18.0}, "opinion unlock test")
	var available_choices := SERVICE.opinion_choices(simulation, wren.id)
	_check(available_choices.size() == 1, "Wren's opinion of Aldric unlocks at the authored pair-familiarity threshold.")
	var opinion := SERVICE.resolve_opinion(simulation, available_choices[0])
	_check(bool(opinion.get("ok", false)), "The unlocked opinion resolves through the companion dialogue service.")
	_check(String(opinion.get("dialogue", {}).get("text", "")).contains("exhausting"), "Wren's authored opinion of Aldric is preserved.")

	var aldric_to_wren := SERVICE.opinion_choices(simulation, aldric.id)
	_check(aldric_to_wren.is_empty(), "Familiarity in one direction does not silently unlock the reverse opinion.")
	simulation.companion_bonds.adjust(aldric.id, wren.id, {"familiarity": 18.0}, "reverse opinion unlock test")
	aldric_to_wren = SERVICE.opinion_choices(simulation, aldric.id)
	_check(aldric_to_wren.size() == 1, "The reverse opinion unlocks only after Aldric's own familiarity develops.")
	var reverse_opinion := SERVICE.resolve_opinion(simulation, aldric_to_wren[0])
	_check(String(reverse_opinion.get("dialogue", {}).get("text", "")).contains("authority"), "Aldric's authored opinion of Wren is preserved.")

	simulation.free()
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
