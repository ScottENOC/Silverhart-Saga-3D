extends SceneTree

const LOG_PANEL := preload("res://scripts/ui/campaign_log_panel.gd")
const DIALOGUE_PANEL := preload("res://scripts/ui/campaign_dialogue_panel.gd")
const SIMULATION_EVENT := preload("res://scripts/simulation/simulation_event.gd")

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
	var captured: Array[String] = []
	dialogue.dialogue_presented.connect(func(speaker: String, body: String):
		captured.append(speaker + "|" + body)
		log.record_dialogue(speaker, body)
	)
	dialogue.present("Aldric", "  The exact words.  ", [], null)
	_check(captured.size() == 1, "A dialogue-panel presentation should emit one log record.")
	_check(captured.size() == 1 and captured[0] == "Aldric|  The exact words.  ", "Dialogue capture should preserve the exact displayed speaker and body.")
	_check(String(log._entries[0].get("text", "")) == "  The exact words.  ", "The log should not trim displayed dialogue.")

	var attack := SIMULATION_EVENT.new("attack_resolved", "Wren", "Garrick", {
		"payload": {
			"hit": true, "damage": 4, "attack_roll": 17, "defense_roll": 12,
			"roll": 24, "hit_chance": 65, "raw_damage": 6, "reduction": 2
		}
	})
	log.record_event(attack, null)
	var attack_text := String(log._entries[1].get("text", ""))
	_check(attack_text.contains("Wren") and attack_text.contains("Garrick"), "Combat log should resolve readable actor and target labels.")
	_check(attack_text.contains("hit") and attack_text.contains("4 damage"), "Combat log should retain the actual attack outcome and damage.")
	_check(attack_text.contains("roll 24, chance 65%"), "Combat log should retain the canonical roll and hit chance.")
	var formatted_attack := LOG_PANEL.format_simulation_event(attack, "Wren", "Garrick")
	_check(formatted_attack.contains("attack roll: 17") and formatted_attack.contains("defense roll: 12"), "Attack formatter should retain detailed attack and defence rolls.")
	_check(formatted_attack.contains("raw damage: 6") and formatted_attack.contains("reduction: 2"), "Attack formatter should retain raw damage and reduction details.")

	var movement := SIMULATION_EVENT.new("character_moved", "Wren", "", {
		"payload": {"from_hex": Vector2i(1, 2), "to_hex": Vector2i(2, 2), "time_point_cost": 2.0}
	})
	log.record_event(movement, null)
	_check(String(log._entries[2].get("text", "")).contains("Wren moves (2.0 TP)"), "Movement events should retain the actual movement cost.")

	var spell := SIMULATION_EVENT.new("spell_cast", "Wren", "Garrick", {
		"payload": {"spell_name": "Fireball", "spell_id": "fireball", "mana_cost": 7}
	})
	log.record_event(spell, null)
	_check(String(log._entries[3].get("text", "")).contains("Wren casts Fireball on Garrick (7 mana)"), "Spell events should retain spell, target and mana cost.")

	var fall := SIMULATION_EVENT.new("fall_resolved", "Wren", "", {"damage": 3, "health": 7, "lifecycle": "injured"})
	log.record_event(fall, null)
	var fall_text := String(log._entries[4].get("text", ""))
	_check(fall_text.contains("fall resolved") and fall_text.contains("damage: 3") and fall_text.contains("health: 7"), "Non-combat simulation events should retain meaningful result details.")

	log._select_tab("Dialogue")
	_check(log._log_text.text.contains("The exact words.") and not log._log_text.text.contains("4 damage"), "Dialogue tab should exclude simulation effects.")
	log._select_tab("Rolls & Effects")
	_check(not log._log_text.text.contains("The exact words.") and log._log_text.text.contains("4 damage"), "Rolls & Effects tab should show simulation outcomes only.")
	log._select_tab("All")
	_check(log._log_text.text.contains("The exact words.") and log._log_text.text.contains("4 damage"), "All tab should show both types of entry.")

	for index in range(LOG_PANEL.MAX_ENTRIES + 5):
		log.record_dialogue("Tester", "Entry %d" % index)
	_check(log._entries.size() == LOG_PANEL.MAX_ENTRIES, "Campaign log history should remain bounded.")
	_check(String(log._entries[0].get("text", "")) == "Entry 5", "Bounded history should discard the oldest entries first.")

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
