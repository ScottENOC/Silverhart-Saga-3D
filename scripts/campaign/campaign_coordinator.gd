class_name CampaignCoordinator
extends Node
## Campaign composition root. Owns campaign-wide setup and service wiring;
## location scenes must not register quest content or seed campaign rules.

const QUEST_SERVICE_SCRIPT = preload("res://scripts/quests/campaign_quest_service.gd")
const HOLLOWMERE_CONTENT = preload("res://scripts/simulation/hollowmere_campaign_content.gd")
const COMPANION_RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const COMPANION_CAMPAIGN_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")
const WREN_ROMANCE_CUTSCENES = preload("res://scripts/simulation/wren_romance_cutscene_service.gd")

signal narrative_cutscene_requested(cutscene: Dictionary)

var simulation: WorldSimulation
var quest_service: CampaignQuestService


func initialize(world_simulation: WorldSimulation, player_profile: Dictionary = {}) -> Dictionary:
	if world_simulation == null or world_simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign_simulation"}

	simulation = world_simulation
	_seed_companion_relationship_presentations(player_profile)
	simulation.clock.set_world_seconds(11.0 * 3600.0)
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



func _seed_companion_relationship_presentations(player_profile: Dictionary) -> void:
	var relationships := COMPANION_RUNTIME_STORE.relationship_state_for(simulation)
	if relationships == null:
		return
	var presentation := String(player_profile.get("gender_presentation", "Masculine")).strip_edges().to_lower()
	if presentation in ["feminine", "female", "woman"]:
		presentation = "feminine"
	elif presentation in ["masculine", "male", "man"]:
		presentation = "masculine"
	elif presentation in ["androgynous", "nonbinary", "non-binary"]:
		presentation = "androgynous"
	else:
		presentation = "masculine"
	for companion_id_value in COMPANION_CAMPAIGN_CONTENT.CANONICAL_IDS.values():
		var companion_id := String(companion_id_value)
		if relationships.has_profile(companion_id):
			relationships.ensure(companion_id, presentation)
