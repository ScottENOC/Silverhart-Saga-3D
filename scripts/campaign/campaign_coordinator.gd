class_name CampaignCoordinator
extends Node
## Campaign composition root. Owns campaign-wide setup and service wiring;
## location scenes must not register quest content or seed campaign rules.

const QUEST_SERVICE_SCRIPT = preload("res://scripts/quests/campaign_quest_service.gd")
const HOLLOWMERE_CONTENT = preload("res://scripts/simulation/hollowmere_campaign_content.gd")
const COMPANION_RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const WREN_ROMANCE_CUTSCENES = preload("res://scripts/simulation/wren_romance_cutscene_service.gd")
const CONTEXTUAL_BANTER_RUNTIME = preload("res://scripts/simulation/companion_contextual_banter_runtime_service.gd")

signal narrative_cutscene_requested(cutscene: Dictionary)

var simulation: WorldSimulation
var quest_service: CampaignQuestService


func initialize(world_simulation: WorldSimulation, player_profile: Dictionary = {}) -> Dictionary:
	if world_simulation == null or world_simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign_simulation"}

	simulation = world_simulation
	COMPANION_RUNTIME_STORE.seed_relationship_presentations(
		simulation,
		String(player_profile.get("gender_presentation", "Masculine"))
	)
	simulation.clock.set_world_seconds(11.0 * 3600.0)
	var world_tick_callback := Callable(self, "_on_world_tick")
	if not simulation.world_tick.is_connected(world_tick_callback):
		simulation.world_tick.connect(world_tick_callback)
	var combat_started_callback := Callable(self, "_on_combat_started")
	if not simulation.combat_started.is_connected(combat_started_callback):
		simulation.combat_started.connect(combat_started_callback)
	var combat_ended_callback := Callable(self, "_on_combat_ended")
	if not simulation.combat_ended.is_connected(combat_ended_callback):
		simulation.combat_ended.connect(combat_ended_callback)

	quest_service = QUEST_SERVICE_SCRIPT.new()
	var configured: Dictionary = quest_service.configure(simulation)
	if not bool(configured.get("ok", false)):
		return configured

	var registration: Dictionary = quest_service.register_definitions()
	if not bool(registration.get("ok", false)):
		return registration

	HOLLOWMERE_CONTENT.initialize_social_standings(
		simulation.campaign_journal,
		String(player_profile.get("race", "human"))
	)
	return {"ok": true, "quest_registration": registration}


func _on_world_tick(_tick_index: int, world_seconds: float) -> void:
	if simulation == null:
		return
	COMPANION_RUNTIME_STORE.tick_shared_familiarity(simulation, world_seconds)
	CONTEXTUAL_BANTER_RUNTIME.process_tick(simulation)
	var cutscene := WREN_ROMANCE_CUTSCENES.next_cutscene(simulation)
	if not cutscene.is_empty():
		narrative_cutscene_requested.emit(cutscene)


func quest_state(quest_id: String) -> Dictionary:
	if quest_service == null:
		return {}
	return quest_service.state(quest_id)


func start_quest(quest_id: String) -> Dictionary:
	if quest_service == null:
		return {"ok": false, "reason": "coordinator_not_initialized"}
	return quest_service.start(quest_id)




func _on_combat_started() -> void:
	CONTEXTUAL_BANTER_RUNTIME.handle_combat_started(simulation)


func _on_combat_ended() -> void:
	CONTEXTUAL_BANTER_RUNTIME.handle_combat_ended(simulation)
