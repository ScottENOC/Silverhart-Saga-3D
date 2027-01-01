extends SceneTree

const LOG_PANEL := preload("res://scripts/ui/campaign_log_panel.gd")
const DIALOGUE_PANEL := preload("res://scripts/ui/campaign_dialogue_panel.gd")
const SIMULATION_EVENT := preload("res://scripts/simulation/simulation_event.gd")
const ACTION_RESULT := preload("res://scripts/simulation/simulation_action_result.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var log := LOG_PANEL.new() as CampaignLogPanel
	root.add_child(log)
	await process_frame
	var dialogue := DIALOGUE_PANEL.new() as CampaignDialoguePanel
	root.add_child(dialogue)
	await process_frame
	dialogue.dialogue_presented.connect(Callable(log, "record_dialogue"))
	dialogue.present("Aldric", "  The exact words.  ", [], null)
	_check(log._entries.size() == 1, "A dialogue-panel presentation should emit one log record.")
	_check(str(log._entries[0].get("speaker", "")) == "Aldric", "Dialogue capture should preserve the displayed speaker.")
	_check(str(log._entries[0].get("text", "")) == "  The exact words.  ", "The log should preserve the exact displayed dialogue body.")

	var attack_result := ACTION_RESULT.new("attack", true, "", "Wren", "Garrick", {
		"hit": true, "damage": 4, "attack_roll": 17, "defense_roll": 12,
		"roll": 24, "hit_chance": 65, "raw_damage": 6, "reduction": 2
	}).to_dict()
	var attack := SIMULATION_EVENT.new("attack_resolved", "Wren", "Garrick", attack_result)
	log.record_event(attack, null)
	var attack_text := str(log._entries[1].get("text", ""))
	_check(attack_text.contains("Wren") and attack_text.contains("Garrick"), "Combat log should retain actor and target IDs when no live simulation is supplied.")
	_check(attack_text.contains("hit") and attack_text.contains("4 damage"), "Combat log should retain the actual attack outcome and damage.")
	_check(attack_text.contains("roll 24, chance 65%"), "Combat log should retain the canonical roll and hit chance.")
	_check(attack_text.contains("attack roll: 17") and attack_text.contains("defense roll: 12"), "Attack formatter should retain detailed attack and defence rolls.")
	_check(attack_text.contains("raw damage: 6") and attack_text.contains("reduction: 2"), "Attack formatter should retain raw damage and reduction details.")

	var movement_result := ACTION_RESULT.new("move", true, "", "Wren", "", {
		"from_hex": Vector2i(1, 2), "to_hex": Vector2i(2, 2), "time_point_cost": 2.0
	}).to_dict()
	var movement := SIMULATION_EVENT.new("character_moved", "Wren", "", movement_result)
	log.record_event(movement, null)
	_check(log._entries.size() == 2, "Character movement should not create campaign-log entries.")

	var spell_result := ACTION_RESULT.new("cast_spell", true, "", "Wren", "Garrick", {
		"spell_name": "Fireball", "spell_id": "fireball", "mana_cost": 7
	}).to_dict()
	var spell := SIMULATION_EVENT.new("spell_cast", "Wren", "Garrick", spell_result)
	log.record_event(spell, null)
	_check(str(log._entries[2].get("text", "")).contains("Wren casts Fireball on Garrick (7 mana)"), "Spell events should retain spell, target and mana cost.")

	var fall := SIMULATION_EVENT.new("fall_resolved", "Wren", "", {
		"ok": true, "prevented": false, "damage": 3, "health": 7, "lifecycle": "injured"
	})
	log.record_event(fall, null)
	var fall_text := str(log._entries[3].get("text", ""))
	_check(fall_text.contains("fall resolved") and fall_text.contains("damage: 3") and fall_text.contains("health: 7"), "Non-combat simulation events should retain meaningful result details.")

	var wrapped := SIMULATION_EVENT.new("fall_resolved", "Wren", "", {
		"result": {"payload": {"damage": 2, "health": 5}, "reason": "nested"}
	})
	var wrapped_text := LOG_PANEL.format_simulation_event(wrapped, "Wren", "")
	_check(wrapped_text.contains("damage: 2") and wrapped_text.contains("health: 5"), "Nested result wrappers should be flattened for presentation.")

	log._select_tab("Dialogue")
	_check(log._log_text.text.contains("The exact words.") and not log._log_text.text.contains("4 damage"), "Dialogue tab should exclude simulation effects.")
	log._select_tab("Rolls & Effects")
	_check(not log._log_text.text.contains("The exact words.") and log._log_text.text.contains("4 damage"), "Rolls & Effects tab should show simulation outcomes only.")
	log._select_tab("All")
	_check(log._log_text.text.contains("The exact words.") and log._log_text.text.contains("4 damage"), "All tab should show both types of entry.")
	_check(not log._log_text.text.contains("\n\n"), "Campaign log entries should be separated by a single line break, not a blank line.")

	for index in range(LOG_PANEL.MAX_ENTRIES + 5):
		log.record_dialogue("Tester", "Entry %d" % index)
	_check(log._entries.size() == LOG_PANEL.MAX_ENTRIES, "Campaign log history should remain bounded.")
	_check(str(log._entries[0].get("text", "")) == "Entry 5", "Bounded history should discard the oldest entries first.")

	if failures > 0:
		push_error("%d campaign log test(s) failed." % failures)
		quit(1)
		return
	print("Campaign log tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: " + message)
