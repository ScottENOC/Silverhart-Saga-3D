class_name CampaignSimulationSnapshotRestorer
extends RefCounted
## Restores serialised campaign-domain state into the authoritative WorldSimulation.
## Actor creation, appearance, camera, UI and scene choreography stay with the world adapter.

const PERSISTENT_RELATIONSHIP_STORE := preload("res://scripts/simulation/persistent_character_relationship_store.gd")
const CHARACTER_REGISTRY := preload("res://scripts/world/campaign2_character_definition_registry.gd")
const COMPANION_RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")


static func restore(simulation: WorldSimulation, data: Dictionary) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}

	simulation.reset_transient_combat_state()
	var restored_states: Array[CharacterState] = []
	var saved_diffs: Variant = data.get("character_diffs", {})
	if saved_diffs is Dictionary:
		var normalized_diffs: Dictionary = {}
		for saved_id_variant in saved_diffs.keys():
			var saved_id := String(saved_id_variant)
			var canonical_id := CHARACTER_REGISTRY.canonical_character_id(saved_id)
			if normalized_diffs.has(canonical_id):
				return {"ok": false, "reason": "duplicate_character_alias_state", "character_id": canonical_id}
			var normalized_diff: Variant = saved_diffs[saved_id_variant].duplicate(true) if saved_diffs[saved_id_variant] is Dictionary else saved_diffs[saved_id_variant]
			if normalized_diff is Dictionary and normalized_diff.has("__full_record") and normalized_diff["__full_record"] is Dictionary:
				normalized_diff["__full_record"]["id"] = canonical_id
			normalized_diffs[canonical_id] = normalized_diff
		for character_id_variant in normalized_diffs.keys():
			var character_id := String(character_id_variant)
			var diff: Variant = normalized_diffs[character_id_variant]
			if not diff is Dictionary:
				continue
			var restored: CharacterState
			if diff.has("__full_record"):
				restored = CharacterState.from_dict(diff["__full_record"])
			else:
				var existing := simulation.get_character(character_id)
				if existing == null:
					push_warning("Save references unknown base character '%s'; skipped." % character_id)
					continue
				var merged := existing.to_dict()
				merged.merge(diff, true)
				restored = CharacterState.from_dict(merged)
			restored.id = character_id
			restored_states.append(restored)
	var dynamic_records: Variant = data.get("dynamic_campaign_characters", {})
	var normalized_dynamic_records: Dictionary = {}
	if dynamic_records is Dictionary:
		for saved_id_value in dynamic_records.keys():
			var saved_id := String(saved_id_value)
			var canonical_id := CHARACTER_REGISTRY.canonical_character_id(saved_id)
			if normalized_dynamic_records.has(canonical_id):
				return {"ok": false, "reason": "duplicate_dynamic_character_alias_state", "character_id": canonical_id}
			var dynamic_record: Variant = dynamic_records[saved_id_value]
			if dynamic_record is Dictionary:
				dynamic_record = dynamic_record.duplicate(true)
				dynamic_record["id"] = canonical_id
			normalized_dynamic_records[canonical_id] = dynamic_record
	if not simulation.restore_character_states(restored_states):
		return {"ok": false, "reason": "invalid_character_state"}


	for character_id_value in normalized_dynamic_records.keys():
		var character_id := String(character_id_value)
		if simulation.get_character(character_id) != null or not (normalized_dynamic_records[character_id_value] is Dictionary):
			continue
		var dynamic_state := CharacterState.from_dict(normalized_dynamic_records[character_id_value])
		if dynamic_state != null:
			simulation.register_character(dynamic_state)

	# Older saves stored both a location-side roster and a simulation roster.
	# Prefer the former for historical party ordering, then retain simulation-only
	# members. New snapshots write one canonical list.
	var restored_party_ids: Array[String] = []
	var legacy_location_party: Variant = data.get("party_member_ids", null)
	var legacy_simulation_party: Variant = data.get("simulation_party_member_ids", null)
	if legacy_location_party is Array:
		for member_id in legacy_location_party:
			var id := CHARACTER_REGISTRY.canonical_character_id(String(member_id))
			if not restored_party_ids.has(id):
				restored_party_ids.append(id)
	if legacy_simulation_party is Array:
		for member_id in legacy_simulation_party:
			var id := CHARACTER_REGISTRY.canonical_character_id(String(member_id))
			if not restored_party_ids.has(id):
				restored_party_ids.append(id)
	if restored_party_ids.is_empty():
		restored_party_ids = ["player", "companion_wren_talbot"]
	simulation.restore_party_members(restored_party_ids)

	var clock_data: Variant = data.get("clock", {})
	if clock_data is Dictionary:
		simulation.clock.load_dict(clock_data)
	var weather_data: Variant = data.get("world_weather", {})
	if weather_data is Dictionary and not weather_data.is_empty():
		if not simulation.weather_state.load_dict(weather_data):
			push_warning("Saved world weather seed was invalid; a new weather sequence was generated.")
	simulation.weather_state.update_to(simulation.clock.world_seconds)

	simulation.world_loot = WorldLootSystem.new()
	var saved_loot: Variant = data.get("world_loot", {})
	if saved_loot is Dictionary and not saved_loot.is_empty():
		if not simulation.world_loot.from_dict(saved_loot):
			push_warning("Saved ground loot was invalid and has been reset.")
			simulation.world_loot = WorldLootSystem.new()

	var saved_camp: Variant = data.get("camp_simulation", {})
	if saved_camp is Dictionary and not saved_camp.is_empty():
		if not simulation.camp_simulation.from_dict(saved_camp):
			push_warning("Saved camp state was invalid and has been reset.")
			simulation.camp_simulation = CampSimulation.new()
	var saved_dwellings: Variant = data.get("campaign_dwellings", {})
	if saved_dwellings is Dictionary and not saved_dwellings.is_empty():
		if not simulation.campaign_dwellings.from_dict(saved_dwellings):
			push_warning("Saved player dwelling ownership was invalid and has been reset.")
			simulation.campaign_dwellings = CampaignDwellingState.new()
	var saved_bonds: Variant = data.get("companion_bonds", {})
	if saved_bonds is Dictionary and not saved_bonds.is_empty():
		if not simulation.companion_bonds.from_dict(saved_bonds):
			push_warning("Saved companion-to-companion relationships were invalid and have been reset.")
			simulation.companion_bonds = CompanionBondState.new()

	var sold_clothing_stock: Variant = data.get("clothing_sold_stock", {})
	if sold_clothing_stock is Dictionary:
		CampaignClothingService.restore_sold_stock(sold_clothing_stock)

	var saved_clothing_orders: Variant = data.get("clothing_orders", [])
	simulation.clothing_orders.clear()
	if saved_clothing_orders is Array:
		for order in saved_clothing_orders:
			if order is Dictionary and not bool(order.get("collected", false)):
				simulation.clothing_orders.append(order.duplicate(true))

	var journal_data: Variant = data.get("campaign_journal", {})
	if journal_data is Dictionary:
		simulation.campaign_journal.load_dict(journal_data)
	var persistent_relationship_data: Variant = data.get("persistent_character_relationships", {})
	if persistent_relationship_data is Dictionary:
		if not PERSISTENT_RELATIONSHIP_STORE.restore(simulation, persistent_relationship_data):
			push_warning("Persistent NPC relationship state could not be fully synchronised with the campaign journal.")
	var companion_runtime_data: Variant = data.get("companion_campaign_runtime", {})
	if companion_runtime_data is Dictionary and not COMPANION_RUNTIME_STORE.restore(simulation, companion_runtime_data):
		push_warning("Companion relationship and personal quest state could not be fully restored.")

	var multistory_data: Variant = data.get("multistory_locations", {})
	if multistory_data is Dictionary and not simulation.restore_multistory_location_states(multistory_data):
		push_warning("Some multi-story location state could not be restored; affected locations will use their validated defaults.")
	var resource_data: Variant = data.get("wilderness_resources", {})
	if resource_data is Dictionary:
		simulation.wilderness_resources.load_dict(resource_data)
	var building_data: Variant = data.get("buildings", {})
	if building_data is Dictionary:
		simulation.building_registry.load_dict(building_data)
	simulation.world_objects = CampaignWorldObjectState.new()
	var world_object_data: Variant = data.get("world_objects", {})
	if world_object_data is Dictionary and not world_object_data.is_empty():
		if not simulation.world_objects.from_dict(world_object_data):
			push_warning("Saved mutable world-object state was invalid and has been reset.")
			simulation.world_objects = CampaignWorldObjectState.new()

	return {"ok": true}
