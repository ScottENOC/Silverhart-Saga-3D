extends SceneTree

const ASHVEIL = preload("res://scripts/simulation/ashveil_world_encounter_service.gd")
const WORLD_TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")

var failures := 0


func _initialize() -> void:
	_test_source_build_and_actor()
	_test_combat_resolution_and_xp()
	if failures > 0:
		push_error("%d Ashveil encounter test(s) failed." % failures)
		quit(1)
		return
	print("Ashveil world encounter tests passed.")
	quit(0)


func _test_source_build_and_actor() -> void:
	var terrain_data := WORLD_TERRAIN_DATA.new()
	var lair_site := terrain_data.encounter_site("ashveil_lair")
	_check(not lair_site.is_empty(), "Ashveil should be anchored to the existing authored dragon-lair site.")
	_check(String(lair_site.get("kind", "")) == "dragon_lair", "The existing Ashveil site should retain its dragon-lair kind.")
	_check(Vector2i(int(lair_site.get("q", 0)), int(lair_site.get("r", 0))) == ASHVEIL.ASHVEIL_HEX, "Ashveil's spawn hex must match the existing lair presentation.")
	var simulation := WorldSimulation.new()
	var created := ASHVEIL.ensure_ashveil(simulation)
	_check(bool(created.get("ok", false)) and bool(created.get("created", false)), "Ashveil should be registered once.")
	var dragon := simulation.get_character(ASHVEIL.ASHVEIL_ID)
	_check(dragon != null, "Ashveil CharacterState should exist.")
	if dragon == null:
		return
	_check(dragon.axial == ASHVEIL.ASHVEIL_HEX, "Ashveil should use the authored lair hex.")
	_check(dragon.side == "enemy" and dragon.combat_dormant and dragon.alive, "Ashveil should be a living dormant hostile before engagement.")
	_check(dragon.max_health == 120 and dragon.health == 120, "Young-dragon base HP plus the source health skill should produce 120 HP.")
	_check(int(dragon.skills.get("health", 0)) == 5 and int(dragon.skills.get("meleeDamage", 0)) == 3, "Ashveil should retain the source young-dragon skill ranks.")
	_check(int(dragon.skills.get("arcane_mana", 0)) == 2 and int(dragon.skills.get("firebolt_hit", 0)) == 1 and int(dragon.skills.get("firebolt_dmg", 0)) == 1, "Ashveil should retain the source spellcasting skill ranks.")
	_check(dragon.unlocked_base_spells.has("dragon_breath"), "Ashveil should know the source dragon-breath spell.")
	_check(not dragon.prepared_spells.is_empty(), "Ashveil should have dragon breath prepared.")

	var parent := Node3D.new()
	root.add_child(parent)
	var actor_by_id: Dictionary = {}
	var presented := ASHVEIL.restore_actor(simulation, parent, actor_by_id, Callable(self, "_world_position"))
	_check(bool(presented.get("ok", false)) and bool(presented.get("presented", false)), "Ashveil should receive a visible world actor.")
	var actor := actor_by_id.get(ASHVEIL.ASHVEIL_ID) as Node3D
	_check(actor != null and actor.is_in_group("campaign2_npc"), "Ashveil actor should participate in the shared nearby-NPC interaction list.")
	if actor != null:
		_check(String(actor.get_meta("campaign2_npc_id", "")) == ASHVEIL.ASHVEIL_ID, "The actor should resolve to the stable Ashveil character ID.")
		_check(String(actor.get_meta("campaign2_encounter_service_id", "")) == "ashveil", "The actor should advertise its encounter service.")
	var records := ASHVEIL.dynamic_character_records(simulation)
	_check(records.has(ASHVEIL.ASHVEIL_ID), "Ashveil state should be included in dynamic save records.")
	var repeated := ASHVEIL.ensure_ashveil(simulation)
	_check(bool(repeated.get("ok", false)) and not bool(repeated.get("created", true)), "Reloading the world must not duplicate Ashveil.")
	parent.free()


func _test_combat_resolution_and_xp() -> void:
	var simulation := WorldSimulation.new()
	simulation.campaign_journal = CampaignJournal.new()
	var player := CharacterState.new("player", "Adventurer")
	simulation.register_character(player)
	ASHVEIL.ensure_ashveil(simulation)
	var started := ASHVEIL.start_encounter(simulation, ["player"])
	_check(bool(started.get("ok", false)) and simulation.is_in_combat, "The shared combat service should start the Ashveil encounter.")
	if not bool(started.get("ok", false)):
		return
	var dragon := simulation.get_character(ASHVEIL.ASHVEIL_ID)
	dragon.unconscious = true
	var unconscious := ASHVEIL.resolve_combat(simulation, simulation.campaign_journal, ["player"], started.get("session", {}))
	_check(not bool(unconscious.get("resolved", false)), "An unconscious but living dragon must not count as slain.")
	dragon.unconscious = false
	dragon.health = 0
	dragon.alive = false
	var victory := ASHVEIL.resolve_combat(simulation, simulation.campaign_journal, ["player"], started.get("session", {}))
	_check(bool(victory.get("ok", false)) and bool(victory.get("resolved", false)), "Slaying Ashveil should resolve the encounter.")
	_check(String(victory.get("outcome", "")) == "victory", "The encounter should resolve as victory.")
	_check(not simulation.is_in_combat, "The shared combat lifecycle should close after victory.")
	_check(player.experience == ASHVEIL.SOURCE_EXPERIENCE_REWARD, "Ashveil should award the source 1500 XP encounter reward.")
	_check(victory.get("remove_actor_ids", []).has(ASHVEIL.ASHVEIL_ID), "The defeated dragon actor should be removed from the world.")
	_check(not ASHVEIL.is_alive(simulation), "The encounter state should remain dead for Petra's quest turn-in.")


func _world_position(hex: Vector2i) -> Vector3:
	return Vector3(float(hex.x), 0.0, float(hex.y))


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
