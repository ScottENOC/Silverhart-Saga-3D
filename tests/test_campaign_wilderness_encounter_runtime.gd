extends SceneTree

const SIMULATION = preload("res://scripts/simulation/world_simulation.gd")
const CHARACTER_STATE = preload("res://scripts/simulation/character_state.gd")
const MISSING_CHILD_CONTENT = preload("res://scripts/simulation/missing_child_quest_content.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const CAMPAIGN_COORDINATOR = preload("res://scripts/campaign/campaign_coordinator.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_live_tam_wolf_rescue()
	await _test_late_tam_corpse_outcome()
	quit()


func _test_live_tam_wolf_rescue() -> void:
	var simulation = SIMULATION.new()
	root.add_child(simulation)
	var player = CHARACTER_STATE.new("player", "Player", Vector2i(0, 0))
	player.side = "player"
	simulation.register_character(player)
	var world_root := Node3D.new()
	root.add_child(world_root)
	var coordinator = CAMPAIGN_COORDINATOR.new()
	world_root.add_child(coordinator)
	var configured := coordinator.initialize(simulation, {})
	_check(bool(configured.get("ok", false)), "CampaignCoordinator must configure the wilderness encounter runtime")
	var accepted := MISSING_CHILD_CONTENT.accept(simulation.campaign_journal, simulation.clock.world_seconds)
	_check(bool(accepted.get("ok", false)), "Missing Boy must be active before the wilderness trigger")
	var runtime = coordinator.wilderness_encounter_runtime
	_check(runtime != null, "CampaignCoordinator must own the wilderness encounter runtime")
	simulation.character_moved.emit("player", Vector2i(0, 0), Vector2i(-60, 26))
	var quest := simulation.campaign_journal.quest_state("missing_child")
	_check(String(quest.get("decisions", {}).get("encounter_spawned", "")) == "wolves", "Approaching the source hex must persist the live wolf encounter")
	var tam = simulation.get_character("tam_wells")
	var wolf_one = simulation.get_character("missing_child_wolf_01")
	var wolf_two = simulation.get_character("missing_child_wolf_02")
	_check(tam != null and tam.side == "neutral" and tam.combat_dormant, "Tam must spawn as a non-combatant rescue target")
	_check(wolf_one != null and wolf_two != null, "Both source wolf encounter actors must register")
	_check(wolf_one.side == "enemy" and wolf_two.side == "enemy" and not wolf_one.combat_dormant and not wolf_two.combat_dormant, "Wolves must be hostile combatants rather than ambient wildlife")
	var tam_actor = world_root.get_node_or_null("CampaignWildernessEncounters/NPC_tam_wells")
	_check(tam_actor != null, "Tam must have a visible talkable actor")
	if tam_actor != null:
		_check(String(tam_actor.get_meta("dialogue_id", "")) == "tam_wells", "Tam's visible actor must route to the rescue dialogue")
	var wolf_actor = world_root.get_node_or_null("CampaignWildernessEncounters/missing_child_wolf_01")
	_check(wolf_actor != null, "First wolf must have a visible creature actor")
	if wolf_actor != null:
		_check(String(wolf_actor.behaviour) == "predator", "Wolves must use the predator behaviour rather than ambient wildlife behaviour")
	_check(world_root.get_node_or_null("CampaignWildernessEncounters/missing_child_wolf_02") != null, "Second wolf must have a visible creature actor")
	simulation.character_moved.emit("player", Vector2i(-60, 26), Vector2i(-59, 26))
	_check(world_root.get_node_or_null("CampaignWildernessEncounters/missing_child_wolf_01") != null, "Repeated proximity checks must not duplicate or remove the first wolf")
	wolf_one.alive = false
	wolf_two.alive = false
	var tam_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "tam_wells")
	_check(String(tam_dialogue.get("choices", [])[0].get("id", "")) == "tam_wells_rescue", "Tam becomes rescuable only after both wolves are defeated")
	var rescued := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "tam_wells_rescue"})
	_check(bool(rescued.get("ok", false)), "Rescuing Tam must resolve the encounter")
	await process_frame
	quest = simulation.campaign_journal.quest_state("missing_child")
	_check(String(quest.get("decisions", {}).get("encounter_state", "")) == "wolves", "The live outcome must be recorded only after Tam is rescued")
	_check(world_root.get_node_or_null("CampaignWildernessEncounters/NPC_tam_wells") == null, "Rescued Tam must leave the wilderness encounter site")
	var hendra_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "hendra_wells")
	_check(String(hendra_dialogue.get("choices", [])[0].get("id", "")) == "missing_child_turn_in_alive", "Hendra must offer the live-rescue turn-in")
	coordinator.free()
	world_root.free()
	simulation.free()


func _test_late_tam_corpse_outcome() -> void:
	var simulation = SIMULATION.new()
	root.add_child(simulation)
	var player = CHARACTER_STATE.new("player", "Player", Vector2i(0, 0))
	player.side = "player"
	simulation.register_character(player)
	var world_root := Node3D.new()
	root.add_child(world_root)
	var coordinator = CAMPAIGN_COORDINATOR.new()
	world_root.add_child(coordinator)
	var configured := coordinator.initialize(simulation, {})
	_check(bool(configured.get("ok", false)), "CampaignCoordinator must configure for the late outcome")
	var accepted := MISSING_CHILD_CONTENT.accept(simulation.campaign_journal, simulation.clock.world_seconds)
	_check(bool(accepted.get("ok", false)), "Missing Boy must start before the late encounter")
	simulation.clock.set_world_seconds(simulation.clock.world_seconds + MISSING_CHILD_CONTENT.ALIVE_WINDOW_SECONDS + 1.0)
	var runtime = coordinator.wilderness_encounter_runtime
	simulation.character_moved.emit("player", Vector2i(0, 0), Vector2i(-60, 26))
	var quest := simulation.campaign_journal.quest_state("missing_child")
	_check(String(quest.get("decisions", {}).get("encounter_spawned", "")) == "corpse", "The late encounter must persist the corpse presentation")
	_check(String(quest.get("decisions", {}).get("encounter_state", "")) == "corpse", "Discovering the remains must resolve the corpse outcome")
	_check(world_root.get_node_or_null("CampaignWildernessEncounters/tam_wells_corpse") != null, "The late outcome must present a visible corpse marker")
	_check(simulation.get_character("tam_wells") == null, "The late corpse outcome must not spawn a living Tam")
	_check(simulation.get_character("missing_child_wolf_01") == null, "The late corpse outcome must not spawn wolves")
	var hendra_dialogue := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "hendra_wells")
	_check(String(hendra_dialogue.get("choices", [])[0].get("id", "")) == "missing_child_turn_in_corpse", "Hendra must offer the corpse-outcome turn-in")
	var corpse_dialogue := LOCAL_DIALOGUE.dialogue_for_world_object(simulation, "tam_wells_corpse")
	_check(String(corpse_dialogue.get("speaker", "")) == "Tam Wells" and not String(corpse_dialogue.get("text", "")).is_empty(), "The corpse marker must open the shared Tam world-object description")
	coordinator.free()
	world_root.free()
	simulation.free()


func _check(condition: bool, message: String = "") -> void:
	if not condition:
		push_error(message)
		quit(1)
