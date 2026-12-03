extends SceneTree

const QUEST_REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const CONTENT = preload("res://scripts/simulation/deepholds_infestation_content.gd")
const MULTISTORY_REGISTRY = preload("res://scripts/world/campaign2_multistory_location_registry.gd")


func _initialize() -> void:
	_test_registry_and_source_dialogue()
	_test_encounter_completion_requires_all_three_vermin()
	print("Deepholds infestation quest tests passed.")
	quit(0)


func _test_registry_and_source_dialogue() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	var registration := QUEST_REGISTRY.register_definitions(simulation)
	assert(bool(registration.get("ok", false)), "The full campaign registry should register the Deepholds quest.")
	assert(simulation.campaign_journal.quest_definitions.has(CONTENT.QUEST_ID))
	var king_offer := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "dwarf_king")
	assert(bool(king_offer.get("handled", false)))
	assert(_has_choice(king_offer, "deepholds_infestation_offer"), "King Balrik should offer the source quest without replacing his letter dialogue.")
	var foreman_offer := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "deepholds_foreman")
	assert(String(foreman_offer.get("text", "")).contains("Third gallery"))
	var accepted := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "deepholds_infestation_offer"})
	assert(bool(accepted.get("ok", false)) and bool(accepted.get("quest_started", false)))
	assert(accepted.get("encounter", {}).get("encounter_character_ids", []).size() == 3, "The source encounter contains two cave spiders and one broodmother.")
	var active_foreman := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "deepholds_foreman")
	assert(String(active_foreman.get("text", "")).contains("due north"))


func _test_encounter_completion_requires_all_three_vermin() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	assert(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)))
	assert(bool(CONTENT.start(simulation).get("ok", false)))
	var location_registry := MULTISTORY_REGISTRY.new()
	assert(location_registry.validation_errors.is_empty(), "The multi-story location registry should validate.")
	var kragmoor: Dictionary = location_registry.get_definition("kragmoor")
	assert(not kragmoor.is_empty(), "Kragmoor must be present in the multi-story location registry.")
	var lower_tunnels: Dictionary = {}
	for floor_definition in kragmoor.get("floors", []):
		if int(floor_definition.get("floor", 999999)) == -4:
			lower_tunnels = floor_definition
			break
	var authored_combatants: Array = lower_tunnels.get("combatants", [])
	assert(authored_combatants.size() == 3, "Kragmoor's streamed lower-tunnel floor must author the three quest combatants.")
	var location_state := simulation.register_multistory_location_state(kragmoor)
	assert(location_state != null)
	var stair_hex := Vector2i(890, -605)
	assert(not location_state.is_transition_available(-4, -5, stair_hex), "The Sunken Deep stair must begin locked.")
	var vermin: Array[CharacterState] = []
	for character_id in CONTENT.ENCOUNTER_IDS:
		var character := CharacterState.new(character_id, character_id)
		character.tags.append(CONTENT.VERMIN_TAG)
		simulation.register_character(character)
		vermin.append(character)
	var premature := CONTENT.resolve_encounter(simulation)
	assert(not bool(premature.get("ok", false)) and String(premature.get("reason", "")) == "vermin_remaining", "A live spider must prevent completion.")
	for character in vermin:
		character.alive = false
	var king_return := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "dwarf_king")
	assert(_has_choice(king_return, "deepholds_infestation_report"), "The King only offers the turn-in after all three vermin are dead.")
	var resolved := LOCAL_DIALOGUE.resolve_choice(simulation, {"id": "deepholds_infestation_report"})
	assert(bool(resolved.get("ok", false)) and bool(resolved.get("quest_completed", false)))
	assert(int(resolved.get("experience_awarded", 0)) == CONTENT.REWARD_EXPERIENCE)
	assert(String(simulation.campaign_journal.quest_state(CONTENT.QUEST_ID).get("status", "")) == "completed")
	assert(bool(simulation.campaign_journal.world_flag(CONTENT.PASSAGE_FLAG, false)), "Completing the infestation records the Sunken Deep passage flag.")
	assert(location_state.is_transition_available(-4, -5, stair_hex), "The CampaignJournal quest_completed event must unlock Kragmoor's physical stair transition.")
	assert(player.inventory.size() == 1 and String(player.inventory[0].get("id", "")) == CONTENT.REWARD_CRYSTAL_ID)


func _has_choice(dialogue: Dictionary, choice_id: String) -> bool:
	for choice in dialogue.get("choices", []):
		if String(choice.get("id", "")) == choice_id:
			return true
	return false
