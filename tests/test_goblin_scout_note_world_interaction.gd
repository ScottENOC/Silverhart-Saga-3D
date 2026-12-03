extends SceneTree

const REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")


var _failures := 0


func _initialize() -> void:
	_test_note_read_is_persistent_and_idempotent()
	_test_world_click_routes_to_campaign_note_interaction()
	if _failures > 0:
		push_error("%d scout note interaction assertion(s) failed." % _failures)
		quit(1)
		return
	print("Goblin scout note world interaction tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_note_read_is_persistent_and_idempotent() -> void:
	var simulation := WorldSimulation.new()
	simulation.player_character_id = "player"
	simulation.register_character(CharacterState.new("player", "Player"))
	var registration := REGISTRY.register_definitions(simulation)
	_check(bool(registration.get("ok", false)), "Campaign definitions should register before note interaction.")
	var journal := simulation.campaign_journal
	var security_before := journal.region_stat_value("hollowmere", "security")
	var first := LOCAL_DIALOGUE.read_goblin_scout_note(simulation)
	_check(bool(first.get("ok", false)), "Reading the scout note should succeed.")
	_check(bool(journal.world_flags.get("goblin_scout_note_read", false)), "Reading the prop must persist the scout-note gate.")
	_check(String(first.get("status_message", "")).contains("counting Hollowmere"), "The source note message should be shown.")
	var security_after := journal.region_stat_value("hollowmere", "security")
	_check(is_equal_approx(security_after, security_before - 3.0), "Reading the note should apply the source security consequence once.")
	var repeated := LOCAL_DIALOGUE.read_goblin_scout_note(simulation)
	_check(bool(repeated.get("ok", false)) and String(repeated.get("status_message", "")).contains("already studied"), "Repeated clicks must be harmless and report that the note was already read.")
	_check(is_equal_approx(journal.region_stat_value("hollowmere", "security"), security_after), "Repeated clicks must not repeat the security consequence.")
	simulation.free()


func _test_world_click_routes_to_campaign_note_interaction() -> void:
	var source := FileAccess.open("res://scripts/world/hollow_tankard.gd", FileAccess.READ)
	_check(source != null, "The live HollowTankard input handler must be available.")
	if source == null:
		return
	var script_text := source.get_as_text()
	_check(script_text.contains("_quest_prop_id_at_screen_position(mouse_event.position)"), "Left-clicks must raycast for quest props before issuing movement.")
	_check(script_text.contains("CAMPAIGN_LOCAL_QUEST_DIALOGUE_SERVICE.read_goblin_scout_note(simulation)"), "The clicked parchment must route into the campaign note service.")
	var layout_text := FileAccess.get_file_as_string("res://data/world/campaign2_settlement_layouts.json")
	_check(layout_text.contains("\"interaction_id\": \"goblin_scout_note\""), "The Skarn-tooth parchment must carry its stable interaction ID.")
