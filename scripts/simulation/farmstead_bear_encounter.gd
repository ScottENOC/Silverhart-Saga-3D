class_name FarmsteadBearEncounter
extends RefCounted
## Reusable combat setup for the Old Mac's Farmstead bear encounter.

const BEAR_ID := "old_mac_grain_bear"
const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")
const SPAWN_PLACEMENT = preload("res://scripts/simulation/hex_spawn_placement_service.gd")

static func create_bear(simulation: WorldSimulation, hex: Vector2i) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	if simulation.get_character(BEAR_ID) != null:
		return {"ok": false, "reason": "bear_already_exists"}
	var placement: Dictionary = SPAWN_PLACEMENT.find_nearest_valid_hex(simulation, hex)
	if not bool(placement.get("ok", false)):
		return {"ok": false, "reason": String(placement.get("reason", "no_valid_spawn_hex")), "preferred_hex": hex}
	var spawn_hex: Vector2i = placement["hex"]
	var bear := CharacterState.new(BEAR_ID, "Grain-raiding bear", spawn_hex)
	bear.race = "bear"
	bear.character_class = "beast"
	bear.health = 180
	bear.max_health = 180
	bear.base_damage = 8
	bear.to_hit_melee = 7.0
	bear.skills = {"claw_hit": 2, "claw_dmg": 2, "health": 4}
	bear.tags.append("animal")
	bear.tags.append("bear")
	bear.side = "enemy"
	bear.combat_dormant = true
	bear.time_points = 100.0
	simulation.register_character(bear)
	return {"ok": simulation.get_character(BEAR_ID) != null, "character_id": BEAR_ID, "spawn_hex": spawn_hex}


static func start(simulation: WorldSimulation, party_ids: Array[String]) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	if simulation.is_in_combat:
		return {"ok": false, "reason": "combat_already_active"}
	var bear := simulation.get_character(BEAR_ID)
	if bear == null:
		return {"ok": false, "reason": "missing_bear"}
	if party_ids.is_empty():
		return {"ok": false, "reason": "empty_party"}
	var valid_party: Array[String] = []
	for character_id in party_ids:
		var member := simulation.get_character(character_id)
		if member != null and member.can_act() and not valid_party.has(character_id):
			valid_party.append(character_id)
	if valid_party.is_empty():
		return {"ok": false, "reason": "no_able_party_members"}
	# A new hunt attempt resets the bear exactly as the legacy encounter did.
	bear.health = bear.max_health
	bear.alive = true
	bear.unconscious = false
	var started: Dictionary = COMBAT_ENCOUNTER_SERVICE.begin(
		simulation, valid_party, [BEAR_ID], {"participant_time_points": 100.0}
	)
	if not bool(started.get("ok", false)):
		return started
	return {"ok": true, "party_ids": valid_party, "enemy_ids": [BEAR_ID], "session": started.get("session", {})}


static func finish(simulation: WorldSimulation, party_ids: Array[String], session: Dictionary = {}) -> void:
	if simulation == null:
		return
	var lifecycle := session.duplicate(true)
	if not lifecycle.has("party_ids"):
		lifecycle["party_ids"] = party_ids.duplicate()
	if not lifecycle.has("enemy_ids"):
		lifecycle["enemy_ids"] = [BEAR_ID]
	COMBAT_ENCOUNTER_SERVICE.finish(simulation, lifecycle)
	var bear := simulation.get_character(BEAR_ID)
	if bear != null:
		bear.combat_dormant = true


static func party_defeated(simulation: WorldSimulation, party_ids: Array[String]) -> bool:
	return COMBAT_ENCOUNTER_SERVICE.all_defeated(simulation, party_ids)


static func bear_defeated(simulation: WorldSimulation) -> bool:
	return COMBAT_ENCOUNTER_SERVICE.all_defeated(simulation, [BEAR_ID])
