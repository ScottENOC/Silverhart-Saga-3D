extends SceneTree

const QUEST_REGISTRY = preload("res://scripts/quests/campaign_quest_registry.gd")
const LOCAL_DIALOGUE = preload("res://scripts/quests/campaign_local_quest_dialogue_service.gd")
const CONTENT = preload("res://scripts/simulation/deepholds_infestation_content.gd")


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
	assert(accepted.get("encounter", {}).get("spawn_specs", []).size() == 3, "The source encounter contains two cave spiders and one broodmother.")
	var active_foreman := LOCAL_DIALOGUE.dialogue_for_npc(simulation, "deepholds_foreman")
	assert(String(active_foreman.get("text", "")).contains("due north"))


func _test_encounter_completion_requires_all_three_vermin() -> void:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	simulation.register_character(player)
	assert(bool(QUEST_REGISTRY.register_definitions(simulation).get("ok", false)))
	assert(bool(CONTENT.start(simulation).get("ok", false)))
	var vermin: Array[CharacterState] = []
	for spec in CONTENT.ENCOUNTER_SPECS:
		var character := CharacterState.new(String(spec.id), String(spec.name))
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
	assert(bool(simulation.campaign_journal.world_flag(CONTENT.PASSAGE_FLAG, false)), "Completing the infestation unlocks the Sunken Deep passage for the world adapter.")
	assert(player.inventory.size() == 1 and String(player.inventory[0].get("id", "")) == CONTENT.REWARD_CRYSTAL_ID)


func _has_choice(dialogue: Dictionary, choice_id: String) -> bool:
	for choice in dialogue.get("choices", []):
		if String(choice.get("id", "")) == choice_id:
			return true
	return false
