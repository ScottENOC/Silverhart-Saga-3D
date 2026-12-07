class_name AshveilWorldEncounterService
extends RefCounted
## World encounter lifecycle for Ashveil. This owns the hostile actor, its
## monster build, combat start/resolution and source monster XP. The quest
## content only checks whether this encounter's character is dead.

const ASHVEIL_ID := "ashveil"
const ASHVEIL_HEX := Vector2i(101, -366)
const SOURCE_EXPERIENCE_REWARD := 1500
const MONSTER_CHARACTER_FACTORY = preload("res://scripts/simulation/campaign_monster_character_factory.gd")
const MONSTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_monster_actor_factory.gd")
const COMBAT_ENCOUNTER_SERVICE = preload("res://scripts/simulation/combat_encounter_service.gd")
const PREPARED_SPELL = preload("res://scripts/simulation/prepared_spell.gd")


static func is_alive(simulation: WorldSimulation) -> bool:
	if simulation == null:
		return false
	var dragon := simulation.get_character(ASHVEIL_ID)
	# A missing state is not evidence of a kill. The world bootstrap creates it.
	return dragon == null or dragon.alive


static func ensure_ashveil(simulation: WorldSimulation, spawn_hex: Vector2i = ASHVEIL_HEX) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	var existing := simulation.get_character(ASHVEIL_ID)
	if existing != null:
		return {"ok": true, "created": false, "character": existing}
	var profile := {
		"id": ASHVEIL_ID,
		"display_name": "Ashveil",
		"monster_type": "dragon_young",
		"base_hp": 70,
		"level": 8,
		"side": "enemy",
		"combat_dormant": true,
		"custom_skills": {
			"health": 5,
			"meleeDamage": 3,
			"arcane_mana": 2,
			"firebolt_hit": 1,
			"firebolt_dmg": 1
		},
		"monster_template": {
			"base_damage": 8,
			"to_hit_melee": 5.0,
			"to_hit_spell": 4.0,
			"tags": ["dragon", "flying", "fire"]
		}
	}
	var actual_spawn_hex := spawn_hex
	if simulation.is_hex_occupied(actual_spawn_hex):
		var nearby_offsets: Array[Vector2i] = [
			Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
			Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)
		]
		var found_free_hex := false
		for offset in nearby_offsets:
			var candidate := spawn_hex + offset
			if not simulation.is_hex_occupied(candidate):
				actual_spawn_hex = candidate
				found_free_hex = true
				break
		if not found_free_hex:
			return {"ok": false, "reason": "dragon_lair_spawn_hex_occupied"}
	var dragon: CharacterState = MONSTER_CHARACTER_FACTORY.create_state(profile, actual_spawn_hex)
	if dragon == null:
		return {"ok": false, "reason": "dragon_character_creation_failed"}
	dragon.display_name = "Ashveil"
	dragon.level = 8
	dragon.side = "enemy"
	dragon.combat_dormant = true
	dragon.base_damage = 8
	dragon.to_hit_melee = 5.0
	dragon.to_hit_spell = 4.0
	for tag in ["ashveil", "millbrook_dragon", "boss"]:
		if not dragon.tags.has(tag):
			dragon.tags.append(tag)
	if not dragon.unlocked_base_spells.has("dragon_breath"):
		dragon.unlocked_base_spells.append("dragon_breath")
	var breath := PREPARED_SPELL.create("dragon_breath")
	if breath != null:
		var breath_data := breath.to_dict()
		var already_prepared := false
		for prepared_value in dragon.prepared_spells:
			if String(prepared_value.get("base_spell_id", prepared_value.get("spell_id", ""))) == "dragon_breath":
				already_prepared = true
				break
		if not already_prepared:
			dragon.prepared_spells.append(breath_data)
	dragon.sync_skill_effects()
	dragon.health = dragon.max_health
	dragon.time_points = dragon.max_time_points
	simulation.register_character(dragon)
	return {"ok": true, "created": true, "character": dragon}


static func restore_actor(
	simulation: WorldSimulation,
	parent: Node,
	actor_by_id: Dictionary,
	world_position_for_hex: Callable,
	spawn_hex: Vector2i = ASHVEIL_HEX
) -> Dictionary:
	if simulation == null or parent == null:
		return {"ok": false, "reason": "missing_simulation_or_parent"}
	var ensured := ensure_ashveil(simulation, spawn_hex)
	if not bool(ensured.get("ok", false)):
		return ensured
	var dragon: CharacterState = simulation.get_character(ASHVEIL_ID)
	if dragon == null or not dragon.alive:
		return {"ok": true, "presented": false, "reason": "dragon_defeated"}
	var existing := actor_by_id.get(ASHVEIL_ID) as Node3D
	if is_instance_valid(existing):
		existing.position = world_position_for_hex.call(dragon.axial)
		return {"ok": true, "presented": true, "created": false, "actor": existing}
	var actor := MONSTER_ACTOR_FACTORY.create_actor(dragon, "dragon_young") as Node3D
	if actor == null:
		return {"ok": false, "reason": "dragon_actor_creation_failed"}
	actor.name = "AshveilWorldActor"
	actor.position = world_position_for_hex.call(dragon.axial)
	actor.set_meta("character_id", ASHVEIL_ID)
	actor.set_meta("campaign2_npc_id", ASHVEIL_ID)
	actor.set_meta("side", "enemy")
	actor.set_meta("ambient_enabled", false)
	actor.set_meta("campaign2_encounter_service_id", "ashveil")
	actor.add_to_group("campaign2_npc")
	parent.add_child(actor)
	actor_by_id[ASHVEIL_ID] = actor
	return {"ok": true, "presented": true, "created": true, "actor": actor}


static func dynamic_character_records(simulation: WorldSimulation) -> Dictionary:
	var records: Dictionary = {}
	if simulation == null:
		return records
	var dragon := simulation.get_character(ASHVEIL_ID)
	if dragon != null:
		records[ASHVEIL_ID] = dragon.to_dict()
	return records


static func start_encounter(simulation: WorldSimulation, party_ids: Array[String]) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	if simulation.is_in_combat:
		return {"ok": false, "reason": "combat_already_active"}
	var dragon := simulation.get_character(ASHVEIL_ID)
	if dragon == null or not dragon.can_act():
		return {"ok": false, "reason": "ashveil_unavailable"}
	var valid_party: Array[String] = []
	for character_id in party_ids:
		var member := simulation.get_character(character_id)
		if member != null and member.can_act() and not valid_party.has(character_id):
			valid_party.append(character_id)
	if valid_party.is_empty():
		return {"ok": false, "reason": "no_able_party_members"}
	var enemy_ids: Array[String] = [ASHVEIL_ID]
	var started: Dictionary = COMBAT_ENCOUNTER_SERVICE.begin(simulation, valid_party, enemy_ids)
	if not bool(started.get("ok", false)):
		return started
	var session: Dictionary = started.get("session", {}).duplicate(true)
	session["enemy_defeat_requires_death"] = true
	session["experience_reward"] = SOURCE_EXPERIENCE_REWARD
	return {"ok": true, "party_ids": valid_party, "enemy_ids": enemy_ids, "session": session}


static func resolve_combat(
	simulation: WorldSimulation,
	journal: CampaignJournal,
	party_ids: Array[String],
	session: Dictionary
) -> Dictionary:
	if simulation == null or journal == null:
		return {"ok": false, "resolved": false, "reason": "missing_simulation_or_journal"}
	var lifecycle_session := session.duplicate(true)
	lifecycle_session["party_ids"] = party_ids.duplicate()
	lifecycle_session["enemy_ids"] = [ASHVEIL_ID]
	lifecycle_session["enemy_defeat_requires_death"] = true
	var combat_outcome: Dictionary = COMBAT_ENCOUNTER_SERVICE.evaluate_outcome(simulation, lifecycle_session)
	if not bool(combat_outcome.get("ok", false)):
		return combat_outcome
	if not bool(combat_outcome.get("resolved", false)):
		return {"ok": true, "resolved": false}
	COMBAT_ENCOUNTER_SERVICE.finish(simulation, lifecycle_session)
	if String(combat_outcome.get("outcome", "")) == "defeat":
		return {
			"ok": true,
			"resolved": true,
			"outcome": "defeat",
			"speaker": "Ashveil's Lair",
			"message": "Ashveil drives you back from the lair. The dragon still lives.",
			"choice_label": "Retreat."
		}
	for character_id in party_ids:
		var member := simulation.get_character(character_id)
		if member != null:
			member.experience += SOURCE_EXPERIENCE_REWARD
	return {
		"ok": true,
		"resolved": true,
		"outcome": "victory",
		"speaker": "Ashveil's Lair",
		"message": "Ashveil crashes among the scorched stones. The dragon is dead; Petra Hollis should hear the news.",
		"choice_label": "Return to Petra.",
		"status_text": "Ashveil defeated. (+1500 XP) Return to Petra Hollis.",
		"remove_actor_ids": [ASHVEIL_ID]
	}
