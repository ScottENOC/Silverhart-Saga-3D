class_name CompanionCampaignRuntimeStore
extends RefCounted
## Owns runtime instances for companion relationships, quest arcs and Wren's character arc.
## CampaignJournal remains authoritative for quest status and decisions.

const RELATIONSHIP_META_KEY := "companion_relationship_state"
const QUEST_CHAIN_META_KEY := "companion_quest_chain_state"
const CONTEXTUAL_BANTER = preload("res://scripts/simulation/companion_contextual_banter_service.gd")
const WREN_ROMANCE_CUTSCENES = preload("res://scripts/simulation/wren_romance_cutscene_service.gd")
const COMPANION_CAMPAIGN_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")
const PERSONALITY_DIALOGUE = preload("res://scripts/simulation/companion_personality_dialogue_service.gd")
const TRIAD_CONVERSATIONS = preload("res://scripts/simulation/companion_triad_conversation_service.gd")


static func relationship_state_for(simulation: WorldSimulation) -> CompanionRelationshipState:
	if simulation == null:
		return null
	if simulation.has_meta(RELATIONSHIP_META_KEY):
		var existing: Variant = simulation.get_meta(RELATIONSHIP_META_KEY)
		if existing is CompanionRelationshipState:
			return existing
	var state := CompanionRelationshipState.new()
	simulation.set_meta(RELATIONSHIP_META_KEY, state)
	return state


static func seed_relationship_presentations(simulation: WorldSimulation, presentation_value: String) -> void:
	if simulation == null:
		return
	var relationships := relationship_state_for(simulation)
	if relationships == null:
		return
	var presentation := presentation_value.strip_edges().to_lower()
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
		if not relationships.has_profile(companion_id):
			continue
		relationships.ensure(companion_id, presentation)
		var current := relationships.snapshot(companion_id)
		if String(current.get("presentation", "unknown")) != presentation:
			relationships.set_presentation(companion_id, presentation)


static func quest_chain_state_for(simulation: WorldSimulation) -> CompanionQuestChainState:
	if simulation == null:
		return null
	if simulation.has_meta(QUEST_CHAIN_META_KEY):
		var existing: Variant = simulation.get_meta(QUEST_CHAIN_META_KEY)
		if existing is CompanionQuestChainState:
			return existing
	var state := CompanionQuestChainState.new()
	simulation.set_meta(QUEST_CHAIN_META_KEY, state)
	return state


static func wren_arc_state_for(simulation: WorldSimulation) -> WrenCharacterArcState:
	return WrenCharacterArcState.state_for(simulation)


static func register_quest_definitions(simulation: WorldSimulation) -> bool:
	if simulation == null or simulation.campaign_journal == null:
		return false
	var quest_state := quest_chain_state_for(simulation)
	if quest_state == null:
		return false
	quest_state.register_quest_definitions(simulation.campaign_journal)
	return true


static func to_dict(simulation: WorldSimulation) -> Dictionary:
	var relationships := relationship_state_for(simulation)
	var quest_chain := quest_chain_state_for(simulation)
	var wren_arc := wren_arc_state_for(simulation)
	if relationships == null or quest_chain == null or wren_arc == null:
		return {}
	return {
		"version": 5,
		"relationships": relationships.to_dict(),
		"quest_chain": quest_chain.to_dict(),
		"wren_character_arc": wren_arc.to_dict(),
		"wren_romance_cutscenes": WREN_ROMANCE_CUTSCENES.to_dict(simulation),
		"personality_dialogue": PERSONALITY_DIALOGUE.to_dict(simulation),
		"triad_conversations": TRIAD_CONVERSATIONS.to_dict(simulation)
	}


static func restore(simulation: WorldSimulation, saved_state: Dictionary) -> bool:
	if simulation == null:
		return false
	var relationships := relationship_state_for(simulation)
	var quest_chain := quest_chain_state_for(simulation)
	var wren_arc := wren_arc_state_for(simulation)
	if relationships == null or quest_chain == null or wren_arc == null:
		return false
	var relationship_data: Variant = saved_state.get("relationships", {})
	var quest_chain_data: Variant = saved_state.get("quest_chain", {})
	var wren_arc_data: Variant = saved_state.get("wren_character_arc", {})
	if relationship_data is Dictionary:
		relationships.load_dict(relationship_data)
	var player := simulation.get_character("player")
	if player != null:
		seed_relationship_presentations(simulation, player.gender_presentation)
	if quest_chain_data is Dictionary:
		quest_chain.from_dict(quest_chain_data)
	if wren_arc_data is Dictionary:
		wren_arc.from_dict(wren_arc_data)
	var personality_data: Variant = saved_state.get("personality_dialogue", {})
	if personality_data is Dictionary:
		PERSONALITY_DIALOGUE.restore(simulation, personality_data)
	var contextual_banter_data: Variant = saved_state.get("companion_contextual_banter", {})
	if contextual_banter_data is Dictionary:
		CONTEXTUAL_BANTER.restore(simulation, contextual_banter_data)
	var triad_data: Variant = saved_state.get("triad_conversations", {})
	if triad_data is Dictionary:
		TRIAD_CONVERSATIONS.restore(simulation, triad_data)
	var romance_data: Variant = saved_state.get("wren_romance_cutscenes", {})
	if romance_data is Dictionary:
		WREN_ROMANCE_CUTSCENES.restore(simulation, romance_data)
	return true


static func _canonical_companion_id(character_id: String) -> String:
	return String(COMPANION_CAMPAIGN_CONTENT.CANONICAL_IDS.get(character_id, character_id.trim_prefix("companion_")))


## Advance source-authored shared-party familiarity for companions currently in the party.
## The relationship state records the last processed world day, so repeated world ticks
## within the same day are idempotent.
static func tick_shared_familiarity(simulation: WorldSimulation, world_seconds: float) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	var relationships := relationship_state_for(simulation)
	if relationships == null:
		return {"ok": false, "reason": "missing_relationship_state"}
	var day_index := int(floor(world_seconds / 86400.0))
	var results: Array[Dictionary] = []
	var seen: Dictionary = {}
	for member_id_value in simulation.get_party_member_ids():
		var companion_id := _canonical_companion_id(String(member_id_value))
		if companion_id.is_empty() or seen.has(companion_id) or not relationships.has_profile(companion_id):
			continue
		seen[companion_id] = true
		results.append(relationships.tick_shared_familiarity(companion_id, day_index))
	return {"ok": true, "day_index": day_index, "results": results}


## Apply authored Wren consequences and keep her character arc in sync.
static func apply_wren_authored_event(simulation: WorldSimulation, event_key: String) -> Dictionary:
	var relationships := relationship_state_for(simulation)
	var character_arc := wren_arc_state_for(simulation)
	if relationships == null or character_arc == null:
		return {"ok": false, "reason": "missing_companion_runtime"}
	var result := relationships.apply_wren_authored_event(event_key)
	character_arc.sync_story_events(relationships)
	return result
