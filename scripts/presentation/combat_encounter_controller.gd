class_name CombatEncounterController
extends RefCounted
## Shared combat-loop and HUD orchestration.
## Encounter content supplies rosters and domain resolvers; location scripts present
## their results. WorldSimulation remains authoritative for combat rules and state.

const COMBAT_AI_SCRIPT = preload("res://scripts/simulation/combat_ai.gd")
const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")

signal resolution_check_requested
signal weapon_presentation_changed(ready_for_combat: bool)

var simulation: WorldSimulation
var hud: CampaignCombatHud
var enemy_ids: Array[String] = []
var party_ids: Array[String] = []
var player_controlled_ids: Array[String] = []
var active: bool = false
var enemy_turn_processed: bool = false
var enemy_turn_waiting_for_reaction: bool = false
var ai_action_pause_until_msec: int = 0


func configure(world_simulation: WorldSimulation, combat_hud: CampaignCombatHud) -> void:
	simulation = world_simulation
	hud = combat_hud


## Extend the next-action grace period without shortening an existing presentation pause.
func extend_action_pause(seconds: float) -> void:
	if seconds <= 0.0:
		return
	ai_action_pause_until_msec = maxi(
		ai_action_pause_until_msec,
		Time.get_ticks_msec() + int(seconds * 1000.0) + 200
	)


func begin_encounter(
	encounter_enemy_ids: Array[String],
	encounter_party_ids: Array[String],
	_legacy_controlled_character_ids: Array[String]
) -> void:
	enemy_ids = encounter_enemy_ids.duplicate()
	party_ids = encounter_party_ids.duplicate()
	player_controlled_ids = _legacy_controlled_character_ids.duplicate()
	if simulation != null:
		player_controlled_ids = COMBAT_ENCOUNTER_SERVICE.player_controlled_ids(simulation, encounter_party_ids)
	active = true
	weapon_presentation_changed.emit(true)
	enemy_turn_processed = false
	enemy_turn_waiting_for_reaction = false


func end_encounter() -> void:
	active = false
	weapon_presentation_changed.emit(false)
	enemy_ids.clear()
	party_ids.clear()
	player_controlled_ids.clear()
	enemy_turn_processed = false
	enemy_turn_waiting_for_reaction = false
	ai_action_pause_until_msec = 0
	update_hud(false, "")


func on_combat_turn_started() -> void:
	enemy_turn_processed = false


func update_combat(encounter_active: bool, selected_character_id: String) -> void:
	if not active or not encounter_active or simulation == null or not simulation.is_in_combat:
		return
	resolution_check_requested.emit()
	if not active or not encounter_active or not simulation.is_in_combat:
		return
	if enemy_turn_waiting_for_reaction and not simulation.has_pending_reaction():
		enemy_turn_waiting_for_reaction = false
		simulation.try_end_current_turn(true)
		return
	if simulation.has_pending_reaction():
		return
	if Time.get_ticks_msec() < ai_action_pause_until_msec:
		return
	var current := simulation.get_current_turn_character()
	if current == null or enemy_turn_processed:
		return
	var is_ai_turn := current.side == "enemy" or (
		current.side == "player" and not player_controlled_ids.has(current.id)
	)
	if not is_ai_turn:
		return
	enemy_turn_processed = true
	enemy_turn_waiting_for_reaction = COMBAT_AI_SCRIPT.take_turn(
		simulation,
		current,
		enemy_ids,
		party_ids
	)
	# WorldSimulation emits the move immediately; HollowTankard animates the
	# hex step over roughly 0.4s. Hold the next AI action through the walk-cycle
	# grace period so the player can watch the movement instead of seeing turns pile up.
	if not enemy_turn_waiting_for_reaction:
		# Preserve any longer pause requested by an attack presentation.
		ai_action_pause_until_msec = maxi(ai_action_pause_until_msec, Time.get_ticks_msec() + 560)


func request_player_attack(encounter_active: bool, selected_character_id: String, target_id: String = "") -> void:
	if not active or not encounter_active or simulation == null or not simulation.is_in_combat or simulation.has_pending_reaction() or Time.get_ticks_msec() < ai_action_pause_until_msec:
		return
	var current := simulation.get_current_turn_character()
	if current == null or current.id != selected_character_id or current.side != "player":
		if hud != null:
			hud.set_status_text("It is not this character's turn. Switch party members with Tab.")
		return
	if target_id.is_empty():
		if hud != null:
			hud.set_status_text("Click a highlighted enemy to choose your attack target.")
		return
	var target := simulation.get_character(target_id)
	if target == null or not enemy_ids.has(target_id) or not target.can_be_targeted() or target.side == current.side:
		if hud != null:
			hud.set_status_text("That is not a valid enemy target.")
		return
	var attack_validation := COMBAT_AI_SCRIPT.validate_attack_target(simulation, current, target)
	if not COMBAT_AI_SCRIPT.can_attack_target(simulation, current, target):
		if hud != null:
			var is_ranged := bool(COMBAT_AI_SCRIPT.attack_options_for(current).get("is_ranged", false))
			if not is_ranged or String(attack_validation.get("reason", "")) == "target_out_of_range":
				hud.set_status_text("%s is out of reach. Move closer first." % target.display_name)
			else:
				hud.set_status_text("There is no clear line of sight to %s." % target.display_name)
		return
	var options := COMBAT_AI_SCRIPT.attack_options_for(current)
	var result := simulation.try_attack_character(
		current.id,
		target.id,
		options
	)
	if bool(result.get("pending", false)) or simulation.has_pending_reaction():
		if hud != null:
			hud.set_status_text("Waiting for a defensive reaction...")
	elif not bool(result.get("ok", false)) and hud != null:
		hud.set_status_text("Attack unavailable: %s" % String(result.get("reason", "unknown")))
	resolution_check_requested.emit()


func valid_attack_target_ids(selected_character_id: String) -> Array[String]:
	var result: Array[String] = []
	if simulation == null or not simulation.is_in_combat or simulation.has_pending_reaction():
		return result
	var attacker := simulation.get_character(selected_character_id)
	if attacker == null or not attacker.can_act():
		return result
	for enemy_id in enemy_ids:
		var enemy := simulation.get_character(enemy_id)
		if enemy == null or not enemy.can_be_targeted() or enemy.side == attacker.side:
			continue
		if COMBAT_AI_SCRIPT.can_attack_target(simulation, attacker, enemy):
			result.append(enemy_id)
	return result


func request_end_player_turn(encounter_active: bool, selected_character_id: String) -> void:
	if not active or not encounter_active or simulation == null or not simulation.is_in_combat or simulation.has_pending_reaction() or Time.get_ticks_msec() < ai_action_pause_until_msec:
		return
	var current := simulation.get_current_turn_character()
	if current == null or current.id != selected_character_id or current.side != "player":
		return
	simulation.try_end_current_turn(true)


## Hex-crpg's Wait action spends exactly 1 TP and immediately ends this turn.
func request_wait(encounter_active: bool, selected_character_id: String) -> void:
	if not active or not encounter_active or simulation == null or not simulation.is_in_combat or simulation.has_pending_reaction() or Time.get_ticks_msec() < ai_action_pause_until_msec:
		return
	var current := simulation.get_current_turn_character()
	if current == null or current.id != selected_character_id or current.side != "player":
		return
	if not current.spend_time_points(1.0):
		if hud != null:
			hud.set_status_text("Not enough TP to wait.")
		return
	simulation.try_end_current_turn(true)


func update_hud(encounter_active: bool, selected_character_id: String) -> void:
	if hud == null:
		return
	var combat_visible := active and encounter_active and simulation != null and simulation.is_in_combat
	if not combat_visible:
		hud.present(false, false, false, "", false)
		return
	var current := simulation.get_current_turn_character()
	var player_turn := current != null and current.side == "player" and current.id == selected_character_id and current.can_act() and not simulation.has_pending_reaction() and Time.get_ticks_msec() >= ai_action_pause_until_msec
	var can_attack := player_turn and not valid_attack_target_ids(current.id).is_empty()
	var can_parley := player_turn and _nearby_lich_boss(current) != null
	var status_text := ""
	if simulation.has_pending_reaction():
		status_text = "Reaction pending..."
	elif Time.get_ticks_msec() < ai_action_pause_until_msec:
		status_text = "Watching the movement..."
	elif current == null:
		status_text = "Waiting for the next combat turn..."
	elif current.side == "enemy":
		status_text = "%s is acting..." % current.display_name
	elif current.id != selected_character_id and player_controlled_ids.has(current.id):
		status_text = "Switch to %s with Tab." % current.display_name
	elif current.id != selected_character_id:
		status_text = "%s is acting..." % current.display_name
	else:
		status_text = "%s  ·  HP %d/%d  ·  TP %d" % [current.display_name, current.health, current.max_health, roundi(current.time_points)]
	hud.present(true, player_turn, can_attack, status_text, can_parley)


func _nearby_lich_boss(attacker: CharacterState) -> CharacterState:
	if simulation == null or attacker == null:
		return null
	if String(simulation.campaign_journal.quest_state("necromancer_lichdom").get("status", "")) != "active":
		return null
	for enemy_id in enemy_ids:
		var enemy := simulation.get_character(enemy_id)
		if enemy == null or not enemy.can_act() or not enemy.tags.has("corvin_ashgrave_lich"):
			continue
		if attacker.distance_to_character(enemy) <= 2:
			return enemy
	return null


func _nearest_enemy_in_attack_range(attacker: CharacterState) -> CharacterState:
	var best: CharacterState
	var best_distance := 999
	if simulation == null:
		return best
	for enemy_id in enemy_ids:
		var enemy := simulation.get_character(enemy_id)
		if enemy == null or not enemy.can_act():
			continue
		var distance := attacker.distance_to_character(enemy)
		if COMBAT_AI_SCRIPT.can_attack_target(simulation, attacker, enemy) and distance < best_distance:
			best_distance = distance
			best = enemy
	return best
