class_name CampaignCoordinator
extends Node
## Campaign composition root. Owns campaign-wide setup and service wiring;
## location scenes must not register quest content or seed campaign rules.

const QUEST_SERVICE_SCRIPT = preload("res://scripts/quests/campaign_quest_service.gd")
const HOLLOWMERE_CONTENT = preload("res://scripts/simulation/hollowmere_campaign_content.gd")
const COMPANION_RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const CONTEXTUAL_BANTER = preload("res://scripts/simulation/companion_contextual_banter_service.gd")
const TRIAD_CONVERSATIONS = preload("res://scripts/simulation/companion_triad_conversation_service.gd")
const WREN_ROMANCE_CUTSCENES = preload("res://scripts/simulation/wren_romance_cutscene_service.gd")

signal narrative_cutscene_requested(cutscene: Dictionary)
signal contextual_banter_requested(cutscene: Dictionary)
signal triad_conversation_available(message: String)

var simulation: WorldSimulation
var quest_service: CampaignQuestService


func initialize(world_simulation: WorldSimulation, player_profile: Dictionary = {}) -> Dictionary:
	if world_simulation == null or world_simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign_simulation"}

	simulation = world_simulation
	CONTEXTUAL_BANTER.seed_party_bonds(simulation)
	COMPANION_RUNTIME_STORE.seed_relationship_presentations(
		simulation,
		String(player_profile.get("gender_presentation", "Masculine"))
	)
	simulation.clock.set_world_seconds(11.0 * 3600.0)
	var camp_callback := Callable(self, "_on_camp_started")
	if not simulation.camp_simulation.camp_started.is_connected(camp_callback):
		simulation.camp_simulation.camp_started.connect(camp_callback)
	var combat_start_callback := Callable(self, "_on_combat_started")
	if not simulation.combat_started.is_connected(combat_start_callback):
		simulation.combat_started.connect(combat_start_callback)
	var combat_end_callback := Callable(self, "_on_combat_ended")
	if not simulation.combat_ended.is_connected(combat_end_callback):
		simulation.combat_ended.connect(combat_end_callback)
	var movement_callback := Callable(self, "_on_character_moved")
	if not simulation.character_moved.is_connected(movement_callback):
		simulation.character_moved.connect(movement_callback)
	var world_tick_callback := Callable(self, "_on_world_tick")
	if not simulation.world_tick.is_connected(world_tick_callback):
		simulation.world_tick.connect(world_tick_callback)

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
	var contextual_exchange := CONTEXTUAL_BANTER.tick(simulation, world_seconds)
	if not contextual_exchange.is_empty():
		contextual_banter_requested.emit(contextual_exchange)
	var triad_offer := TRIAD_CONVERSATIONS.tick(simulation, world_seconds)
	if bool(triad_offer.get("offered", false)):
		triad_conversation_available.emit(String(triad_offer.get("message", "Two companions have started a discussion. Talk to either of them to join.")))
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


func _on_camp_started(site: Dictionary) -> void:
	if simulation == null:
		return
	var exchange := CONTEXTUAL_BANTER.on_camp_started(simulation, site)
	if not exchange.is_empty():
		contextual_banter_requested.emit(exchange)
	var triad_offer := TRIAD_CONVERSATIONS.on_camp_started(simulation)
	if bool(triad_offer.get("offered", false)):
		triad_conversation_available.emit(String(triad_offer.get("message", "Two companions have started a discussion. Talk to either of them to join.")))


func _on_combat_started() -> void:
	if simulation != null:
		CONTEXTUAL_BANTER.on_combat_started(simulation)


func _on_combat_ended() -> void:
	if simulation != null:
		CONTEXTUAL_BANTER.on_combat_ended(simulation)


func _on_character_moved(character_id: String, _from_hex: Vector2i, _to_hex: Vector2i) -> void:
	if simulation != null and simulation.get_party_member_ids().has(character_id):
		CONTEXTUAL_BANTER.note_party_movement(simulation)


func notify_location_changed(location_name: String) -> void:
	if simulation != null:
		CONTEXTUAL_BANTER.notify_location_changed(simulation, location_name)
