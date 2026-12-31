class_name CampaignSimulationSnapshotBuilder
extends RefCounted
## Captures serialised campaign-domain state from the authoritative WorldSimulation.
## Location flags, player profile, actor appearance and camera state stay with the
## active world adapter; character/appearance diffs are supplied by their owner.

const PERSISTENT_RELATIONSHIP_STORE := preload("res://scripts/simulation/persistent_character_relationship_store.gd")
const COMPANION_RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")


## A campaign snapshot must represent a quiescent point between combat actions.
## Encounter sessions, pending reactions and action contexts are transient and are
## intentionally not serialised; reject rather than save a partial encounter state.
static func validate_save_boundary(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	if simulation.is_in_combat:
		return {"ok": false, "reason": "combat_in_progress"}
	var has_pending_action := simulation.has_pending_reaction()
	has_pending_action = has_pending_action or not simulation.pending_attack_context.is_empty()
	has_pending_action = has_pending_action or not simulation.pending_move_context.is_empty()
	has_pending_action = has_pending_action or not simulation.pending_spell_context.is_empty()
	if has_pending_action:
		return {"ok": false, "reason": "combat_action_pending"}
	return {"ok": true}


static func build(
	simulation: WorldSimulation,
	character_diffs: Dictionary,
	appearance_diffs: Dictionary,
	active_character_id: String,
	active_party_index: int,
	active_multistory_location_id: String,
	dynamic_campaign_characters: Dictionary
) -> Dictionary:
	var boundary_result := validate_save_boundary(simulation)
	if not bool(boundary_result.get("ok", false)):
		return {}

	return {
		"character_diffs": character_diffs.duplicate(true),
		"appearance_diffs": appearance_diffs.duplicate(true),
		"party_member_ids": simulation.get_party_member_ids(),
		"active_character_id": active_character_id,
		"active_party_index": active_party_index,
		"active_multistory_location_id": active_multistory_location_id,
		"clock": simulation.clock.to_dict(),
		"world_weather": simulation.weather_state.to_dict(),
		"campaign_journal": simulation.campaign_journal.to_dict(),
		"persistent_character_relationships": PERSISTENT_RELATIONSHIP_STORE.to_dict(simulation),
		"companion_campaign_runtime": COMPANION_RUNTIME_STORE.to_dict(simulation),
		"wilderness_resources": simulation.wilderness_resources.to_dict(),
		"multistory_locations": simulation.multistory_location_states_to_dict(),
		"buildings": simulation.building_registry.to_dict(),
		"camp_simulation": simulation.camp_simulation.to_dict(),
		"world_loot": simulation.world_loot.to_dict(),
		"world_objects": simulation.world_objects.to_dict(),
		"companion_bonds": simulation.companion_bonds.to_dict(),
		"campaign_dwellings": simulation.campaign_dwellings.to_dict(),
		"clothing_orders": simulation.clothing_orders.duplicate(true),
		"clothing_sold_stock": CampaignClothingService.sold_stock_to_dict(),
		"dynamic_campaign_characters": dynamic_campaign_characters.duplicate(true),
		"mutable_map_cells": simulation.map_data.persistent_cell_overrides_to_dict()
	}
