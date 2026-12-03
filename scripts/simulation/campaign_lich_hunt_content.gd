class_name CampaignLichHuntContent
extends RefCounted
## Persistent campaign consequences of the player's lichdom.
## Actor placement and chapterhouse geometry are presentation/world-adapter concerns;
## this module owns the source-authored pressure, wave lifecycle and rewards.

const AWARENESS_FLAG := "lich_hunt_crown_awareness"
const ACTIVE_FLAG := "lich_hunt_active"
const TRIGGERED_FLAG := "lich_hunt_wave_active"
const WAVES_FLAG := "lich_hunt_waves_survived"
const CHAPTERHOUSE_REVEALED_FLAG := "lich_hunt_chapterhouse_revealed"
const CHAPTERHOUSE_DESTROYED_FLAG := "lich_hunt_chapterhouse_destroyed"
const CHAPTERHOUSE_HOSTILE_FLAG := "lich_hunt_chapterhouse_defenders_hostile"
const CHAPTERHOUSE_DEFENDER_TAG := "lich_chapterhouse_defender"
const CHAPTERHOUSE_REQUIRED_DEFENDER_COUNT := 3
const LAST_TICK_FLAG := "lich_hunt_last_world_seconds"
const WILDERNESS_ACCUMULATOR_FLAG := "lich_hunt_wilderness_accumulator"
const ACTIVE_WAVE_SPECS_FLAG := "lich_hunt_active_wave_specs"
const ACTIVE_WAVE_IDS_FLAG := "lich_hunt_active_wave_hunter_ids"
const ACTIVE_WAVE_LAST_REQUEST_FLAG := "lich_hunt_active_wave_last_request_seconds"

const BASE_DRIFT_PER_HOUR := 0.5
const HUMAN_KILL_AWARENESS_BUMP := 4.0
const WAVE_THRESHOLD := 60.0
const AWARENESS_AFTER_WAVE := 20.0
const WAVE_SIZE_BASE := 2
const WAVE_SIZE_MAX := 5
const CHAPTERHOUSE_REWARD_GOLD := 200
const WILDERNESS_CHECK_INTERVAL := 200.0
const WAVE_REQUEST_RETRY_SECONDS := 30.0

const HUNTER_SPECS := [
	{
		"name": "Witch Hunter",
		"race": "human",
		"gender": "male",
		"class_levels": ["fighter", "fighter"],
		"skill_picks": ["health", "sword_hit", "sword_dmg", "light_armor_training"],
		"equipment": ["sword", "light_armor"],
		"faction_id": "silverhart_kingdom",
		"gold": 20,
		"experience": 250
	},
	{
		"name": "Witch Hunter",
		"race": "human",
		"gender": "female",
		"class_levels": ["fighter", "rogue"],
		"skill_picks": ["health", "bow_hit", "bow_dmg"],
		"equipment": ["bow", "light_armor"],
		"faction_id": "silverhart_kingdom",
		"gold": 20,
		"experience": 250
	}
]

const WILDERNESS_TIERS := [
	{
		"min_days": 0.0,
		"label": "a band of local militia",
		"class_levels": ["fighter"],
		"skill_picks": ["health", "sword_hit"],
		"equipment": ["sword", "light_armor"],
		"chance": 0.06
	},
	{
		"min_days": 3.0,
		"label": "a company of trained knights",
		"class_levels": ["fighter", "fighter"],
		"skill_picks": ["health", "sword_hit", "sword_dmg", "light_armor_training"],
		"equipment": ["sword", "heavy_armor", "wooden_shield"],
		"chance": 0.10
	},
	{
		"min_days": 10.0,
		"label": "a paladin order's strike team",
		"class_levels": ["fighter", "fighter", "paladin"],
		"skill_picks": ["health", "health", "sword_hit", "sword_dmg", "heavy_armor_training"],
		"equipment": ["sword", "heavy_armor", "wooden_shield", "nasal_helm"],
		"chance": 0.16
	}
]


static func tick(simulation: WorldSimulation, world_seconds: float) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if simulation == null or simulation.campaign_journal == null:
		return events
	var journal := simulation.campaign_journal
	if not bool(journal.world_flag("player_is_lich", false)):
		return events

	if not bool(journal.world_flag(ACTIVE_FLAG, false)):
		journal.set_world_flag(ACTIVE_FLAG, true)
	if bool(journal.world_flag(CHAPTERHOUSE_DESTROYED_FLAG, false)):
		return events
	if not journal.world_flags.has(LAST_TICK_FLAG):
		journal.set_world_flag(LAST_TICK_FLAG, world_seconds)
		return events
	var previous_seconds := float(journal.world_flag(LAST_TICK_FLAG, world_seconds))
	var elapsed_seconds := maxf(0.0, world_seconds - previous_seconds)
	# Coalesce fixed 0.4-second simulation ticks into one-minute campaign updates.
	# This keeps the journal/event stream quiet without losing meaningful pressure.
	if elapsed_seconds >= 60.0:
		journal.set_world_flag(LAST_TICK_FLAG, world_seconds)
		var player_state := simulation.get_character(simulation.player_character_id)
		var difficulty_mode := String(player_state.difficulty_mode).to_lower() if player_state != null else String(journal.world_flag("difficulty_mode", "normal")).to_lower()
		var difficulty_factor := 0.5 if difficulty_mode == "easy" else 1.0
		var updated_awareness := clampf(
			float(journal.world_flag(AWARENESS_FLAG, 0.0)) + BASE_DRIFT_PER_HOUR * elapsed_seconds / 3600.0 * difficulty_factor,
			0.0,
			100.0
		)
		journal.set_world_flag(AWARENESS_FLAG, updated_awareness)
	var awareness := float(journal.world_flag(AWARENESS_FLAG, 0.0))
	if bool(journal.world_flag(TRIGGERED_FLAG, false)):
		var spawned_ids: Array = journal.world_flag(ACTIVE_WAVE_IDS_FLAG, [])
		var last_request_seconds := float(journal.world_flag(ACTIVE_WAVE_LAST_REQUEST_FLAG, world_seconds))
		if spawned_ids.is_empty() and world_seconds - last_request_seconds >= WAVE_REQUEST_RETRY_SECONDS:
			journal.set_world_flag(ACTIVE_WAVE_LAST_REQUEST_FLAG, world_seconds)
			events.append({
				"event_type": "lich_hunt_wave_requested",
				"wave_number": int(journal.world_flag(WAVES_FLAG, 0)) + 1,
				"wave_size": int(journal.world_flag(ACTIVE_WAVE_SPECS_FLAG, []).size()),
				"awareness": awareness,
				"hunter_specs": journal.world_flag(ACTIVE_WAVE_SPECS_FLAG, []).duplicate(true),
				"retry": true
			})
		return events
	if awareness < WAVE_THRESHOLD:
		return events

	var waves_survived := int(journal.world_flag(WAVES_FLAG, 0))
	var wave_size := mini(WAVE_SIZE_BASE + waves_survived, WAVE_SIZE_MAX)
	var hunter_specs := _wave_specs(wave_size, waves_survived + 1)
	journal.set_world_flag(TRIGGERED_FLAG, true)
	journal.set_world_flag(ACTIVE_WAVE_SPECS_FLAG, hunter_specs)
	journal.set_world_flag(ACTIVE_WAVE_IDS_FLAG, [])
	journal.set_world_flag(ACTIVE_WAVE_LAST_REQUEST_FLAG, world_seconds)
	events.append({
		"event_type": "lich_hunt_wave_requested",
		"wave_number": waves_survived + 1,
		"wave_size": wave_size,
		"awareness": awareness,
		"hunter_specs": hunter_specs
	})
	if not bool(journal.world_flag(CHAPTERHOUSE_REVEALED_FLAG, false)):
		journal.set_world_flag(CHAPTERHOUSE_REVEALED_FLAG, true)
		events.append({
			"event_type": "lich_hunt_chapterhouse_revealed",
			"chapterhouse_id": "silver_flame_chapterhouse",
			"message": "One of the hunters, dying, reveals where the Silver Flame keeps its chapterhouse. The order can be stopped at its source."
		})
	return events


static func record_human_kill(simulation: WorldSimulation, killer_id: String, victim: CharacterState) -> bool:
	if simulation == null or victim == null or killer_id != simulation.player_character_id:
		return false
	if victim.race.to_lower() != "human" or not bool(simulation.campaign_journal.world_flag("player_is_lich", false)):
		return false
	if bool(simulation.campaign_journal.world_flag(CHAPTERHOUSE_DESTROYED_FLAG, false)):
		return false
	var awareness := clampf(float(simulation.campaign_journal.world_flag(AWARENESS_FLAG, 0.0)) + HUMAN_KILL_AWARENESS_BUMP, 0.0, 100.0)
	simulation.campaign_journal.set_world_flag(AWARENESS_FLAG, awareness)
	return true


static func acknowledge_wave_spawned(simulation: WorldSimulation, hunter_ids: Array[String]) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign"}
	if not bool(simulation.campaign_journal.world_flag(TRIGGERED_FLAG, false)):
		return {"ok": false, "reason": "no_active_hunt_wave"}
	var active_specs: Array = simulation.campaign_journal.world_flag(ACTIVE_WAVE_SPECS_FLAG, [])
	if hunter_ids.size() != active_specs.size():
		return {"ok": false, "reason": "hunter_count_mismatch", "expected": active_specs.size(), "actual": hunter_ids.size()}
	for hunter_id in hunter_ids:
		var hunter := simulation.get_character(hunter_id)
		if hunter == null or not hunter.tags.has("lich_hunt_combatant"):
			return {"ok": false, "reason": "hunter_not_registered_or_missing_tag", "character_id": hunter_id}
	simulation.campaign_journal.set_world_flag(ACTIVE_WAVE_IDS_FLAG, hunter_ids.duplicate())
	return {"ok": true, "hunter_ids": hunter_ids.duplicate()}


static func resolve_wave(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	if not bool(journal.world_flag(TRIGGERED_FLAG, false)):
		return {"ok": false, "reason": "no_active_hunt_wave"}
	var waves_survived := int(journal.world_flag(WAVES_FLAG, 0)) + 1
	journal.set_world_flag(WAVES_FLAG, waves_survived)
	journal.set_world_flag(TRIGGERED_FLAG, false)
	journal.set_world_flag(ACTIVE_WAVE_SPECS_FLAG, [])
	journal.set_world_flag(ACTIVE_WAVE_IDS_FLAG, [])
	journal.set_world_flag(ACTIVE_WAVE_LAST_REQUEST_FLAG, 0.0)
	journal.set_world_flag(AWARENESS_FLAG, AWARENESS_AFTER_WAVE)
	return {
		"ok": true,
		"waves_survived": waves_survived,
		"awareness": AWARENESS_AFTER_WAVE,
		"status_message": "The Silver Flame's hunting party falls. This buys you time — not safety."
	}


static func resolve_chapterhouse_destroyed(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	if bool(journal.world_flag(CHAPTERHOUSE_DESTROYED_FLAG, false)):
		return {"ok": true, "already_destroyed": true, "gold_awarded": 0}
	if not bool(journal.world_flag("player_is_lich", false)):
		return {"ok": false, "reason": "player_not_lich"}
	if not bool(journal.world_flag(CHAPTERHOUSE_REVEALED_FLAG, false)):
		return {"ok": false, "reason": "chapterhouse_not_revealed"}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"ok": false, "reason": "missing_player"}
	var defender_count := 0
	for defender_value in simulation.character_states():
		var defender := defender_value as CharacterState
		if defender == null or not defender.tags.has(CHAPTERHOUSE_DEFENDER_TAG):
			continue
		defender_count += 1
		if defender.alive:
			return {"ok": false, "reason": "chapterhouse_defenders_remain", "defender_id": defender.id}
	if defender_count < CHAPTERHOUSE_REQUIRED_DEFENDER_COUNT:
		return {
			"ok": false,
			"reason": "chapterhouse_defenders_not_fully_registered",
			"expected": CHAPTERHOUSE_REQUIRED_DEFENDER_COUNT,
			"registered": defender_count
		}
	journal.set_world_flag(CHAPTERHOUSE_DESTROYED_FLAG, true)
	journal.set_world_flag(AWARENESS_FLAG, 0.0)
	journal.set_world_flag(TRIGGERED_FLAG, false)
	journal.set_world_flag(ACTIVE_WAVE_SPECS_FLAG, [])
	journal.set_world_flag(ACTIVE_WAVE_IDS_FLAG, [])
	journal.set_world_flag(ACTIVE_WAVE_LAST_REQUEST_FLAG, 0.0)
	player.gold += CHAPTERHOUSE_REWARD_GOLD
	return {
		"ok": true,
		"gold_awarded": CHAPTERHOUSE_REWARD_GOLD,
		"status_message": "The Chapterhouse of the Silver Flame burns. The crown will send no more hunting parties. (+200 gold)"
	}


static func wilderness_encounter_check(
	simulation: WorldSimulation,
	player_hex: Vector2i,
	crossroads_hex: Vector2i,
	delta_world_seconds: float,
	random_seed: int = 0
) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	if not bool(journal.world_flag("player_is_lich", false)) or bool(journal.world_flag(CHAPTERHOUSE_DESTROYED_FLAG, false)):
		return {"ok": true, "triggered": false}
	if simulation.is_in_combat or bool(journal.world_flag(TRIGGERED_FLAG, false)) or _hex_distance(player_hex, crossroads_hex) < 35:
		return {"ok": true, "triggered": false}
	var accumulated := float(journal.world_flag(WILDERNESS_ACCUMULATOR_FLAG, 0.0)) + maxf(0.0, delta_world_seconds)
	if accumulated < WILDERNESS_CHECK_INTERVAL:
		journal.set_world_flag(WILDERNESS_ACCUMULATOR_FLAG, accumulated)
		return {"ok": true, "triggered": false}
	journal.set_world_flag(WILDERNESS_ACCUMULATOR_FLAG, fposmod(accumulated, WILDERNESS_CHECK_INTERVAL))

	var became_known_at := float(journal.world_flag("lich_became_known_at", simulation.clock.world_seconds))
	var days_known := maxf(0.0, simulation.clock.world_seconds - became_known_at) / 86400.0
	var tier: Dictionary = WILDERNESS_TIERS[0]
	for candidate in WILDERNESS_TIERS:
		if days_known >= float(candidate.min_days):
			tier = candidate
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed if random_seed != 0 else hash("lich_wilderness:%d:%d:%d" % [floori(simulation.clock.world_seconds / WILDERNESS_CHECK_INTERVAL), player_hex.x, player_hex.y])
	if rng.randf() >= float(tier.chance):
		return {"ok": true, "triggered": false, "tier": tier.duplicate(true)}
	var count := 2 + rng.randi_range(0, 1)
	return {
		"ok": true,
		"triggered": true,
		"count": count,
		"encounter_id": "%d_%d_%d" % [floori(simulation.clock.world_seconds / WILDERNESS_CHECK_INTERVAL), player_hex.x, player_hex.y],
		"player_hex": player_hex,
		"tier": tier.duplicate(true),
		"spawn_spec": {
			"name": "Silverhart Hunter",
			"race": "human",
			"class_levels": tier.class_levels.duplicate(),
			"skill_picks": tier.skill_picks.duplicate(),
			"equipment": tier.equipment.duplicate(),
			"tags": ["silverhart_hunter", "lich_hunt_combatant"]
		}
	}


static func _hex_distance(first: Vector2i, second: Vector2i) -> int:
	var dq := first.x - second.x
	var dr := first.y - second.y
	return floori(float(absi(dq) + absi(dr) + absi(dq + dr)) / 2.0)


static func _wave_specs(count: int, wave_number: int) -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	for index in range(count):
		var spec: Dictionary = HUNTER_SPECS[index % HUNTER_SPECS.size()].duplicate(true)
		spec["display_name"] = "%s %d" % [String(spec.name), index + 1]
		spec["character_id"] = "silver_flame_hunt_wave_%02d_hunter_%02d" % [wave_number, index + 1]
		spec["tags"] = ["silver_flame_hunter", "lich_hunt_combatant"]
		specs.append(spec)
	return specs
