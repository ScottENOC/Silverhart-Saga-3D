class_name CompanionCampaignRuntimeStore
extends RefCounted
## Owns runtime instances for companion relationships, quest arcs and Wren's character arc.
## CampaignJournal remains authoritative for quest status and decisions.

const RELATIONSHIP_META_KEY := "companion_relationship_state"
const QUEST_CHAIN_META_KEY := "companion_quest_chain_state"
const COMPANION_CAMPAIGN_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")
const PROTAGONIST_DEVELOPMENT_META_KEY := "protagonist_development_state"
const PROTAGONIST_DEVELOPMENT = preload("res://scripts/simulation/protagonist_development_state.gd")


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
	var protagonist := protagonist_development_state_for(simulation)
	if relationships == null or quest_chain == null or wren_arc == null or protagonist == null:
		return {}
	return {
		"version": 3,
		"relationships": relationships.to_dict(),
		"quest_chain": quest_chain.to_dict(),
		"wren_character_arc": wren_arc.to_dict(),
		"protagonist_development": protagonist.to_dict()
	}


static func restore(simulation: WorldSimulation, saved_state: Dictionary) -> bool:
	if simulation == null:
		return false
	var relationships := relationship_state_for(simulation)
	var quest_chain := quest_chain_state_for(simulation)
	var wren_arc := wren_arc_state_for(simulation)
	var protagonist := protagonist_development_state_for(simulation)
	if relationships == null or quest_chain == null or wren_arc == null or protagonist == null:
		return false
	var relationship_data: Variant = saved_state.get("relationships", {})
	var quest_chain_data: Variant = saved_state.get("quest_chain", {})
	var wren_arc_data: Variant = saved_state.get("wren_character_arc", {})
	var protagonist_data: Variant = saved_state.get("protagonist_development", {})
	if relationship_data is Dictionary:
		relationships.load_dict(relationship_data)
	if quest_chain_data is Dictionary:
		quest_chain.from_dict(quest_chain_data)
	if wren_arc_data is Dictionary:
		wren_arc.from_dict(wren_arc_data)
	if protagonist_data is Dictionary:
		protagonist.from_dict(protagonist_data)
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


static func protagonist_development_state_for(simulation: WorldSimulation) -> ProtagonistDevelopmentState:
	if simulation == null:
		return null
	if simulation.has_meta(PROTAGONIST_DEVELOPMENT_META_KEY):
		var existing: Variant = simulation.get_meta(PROTAGONIST_DEVELOPMENT_META_KEY)
		if existing is ProtagonistDevelopmentState:
			return existing
	var state := PROTAGONIST_DEVELOPMENT.new() as ProtagonistDevelopmentState
	simulation.set_meta(PROTAGONIST_DEVELOPMENT_META_KEY, state)
	return state
