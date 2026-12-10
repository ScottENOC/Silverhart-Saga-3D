class_name CampaignSimulationSnapshotRestorer
extends RefCounted
## Restores serialised campaign-domain state into the authoritative WorldSimulation.
## Actor creation, appearance, camera, UI and scene choreography stay with the world adapter.

const PERSISTENT_RELATIONSHIP_STORE := preload("res://scripts/simulation/persistent_character_relationship_store.gd")
const COMPANION_RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const SAVE_SCHEMA := preload("res://scripts/save/campaign_save_schema.gd")


static func restore(simulation: WorldSimulation, data: Dictionary) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	var schema_result: Dictionary = SAVE_SCHEMA.validate_snapshot(data)
	if not bool(schema_result.get("ok", false)):
		return {"ok": false, "reason": "invalid_campaign_snapshot", "validation": schema_result}

	var restored_states: Array[CharacterState] = []
	var staged_character_ids: Dictionary = {}
	var saved_diffs: Dictionary = data["character_diffs"]
	for character_id_variant in saved_diffs.keys():
		var character_id := String(character_id_variant)
		var diff: Variant = saved_diffs[character_id_variant]
		if not diff is Dictionary:
			return {"ok": false, "reason": "invalid_character_diff", "character_id": character_id}
		var restored: CharacterState
		if diff.has("__full_record"):
			if not diff["__full_record"] is Dictionary:
				return {"ok": false, "reason": "invalid_character_record", "character_id": character_id}
			restored = CharacterState.from_dict(diff["__full_record"])
		else:
			var existing := simulation.get_character(character_id)
			if existing == null:
				return {"ok": false, "reason": "unknown_base_character", "character_id": character_id}
			var merged := existing.to_dict()
			merged.merge(diff, true)
			restored = CharacterState.from_dict(merged)
		if restored == null:
			return {"ok": false, "reason": "invalid_character_record", "character_id": character_id}
		restored.id = character_id
		restored_states.append(restored)
		staged_character_ids[character_id] = true

	var dynamic_states: Array[CharacterState] = []
	var dynamic_records: Dictionary = data["dynamic_campaign_characters"]
	for character_id_value in dynamic_records.keys():
		var character_id := String(character_id_value)
		if simulation.get_character(character_id) != null or staged_character_ids.has(character_id):
			return {"ok": false, "reason": "dynamic_character_id_collision", "character_id": character_id}
		if not dynamic_records[character_id_value] is Dictionary:
			return {"ok": false, "reason": "invalid_dynamic_character", "character_id": character_id}
		var dynamic_state := CharacterState.from_dict(dynamic_records[character_id_value])
		if dynamic_state == null or dynamic_state.id != character_id:
			return {"ok": false, "reason": "invalid_dynamic_character_record", "character_id": character_id}
		dynamic_states.append(dynamic_state)
		staged_character_ids[character_id] = true

	var restored_party_ids: Array[String] = []
	for member_value in data["party_member_ids"]:
		if not member_value is String or String(member_value).is_empty():
			return {"ok": false, "reason": "invalid_party_member_id"}
		var member_id := String(member_value)
		if restored_party_ids.has(member_id):
			return {"ok": false, "reason": "duplicate_party_member_id", "character_id": member_id}
		if not simulation.characters.has(member_id) and not staged_character_ids.has(member_id):
			return {"ok": false, "reason": "unknown_party_member", "character_id": member_id}
		restored_party_ids.append(member_id)
	if restored_party_ids.is_empty():
		return {"ok": false, "reason": "empty_party_roster"}
	var active_index := int(data["active_party_index"])
	if active_index < 0 or active_index >= restored_party_ids.size():
		return {"ok": false, "reason": "active_party_index_out_of_range"}
	if restored_party_ids[active_index] != String(data["active_character_id"]):
		return {"ok": false, "reason": "active_character_party_mismatch"}

	# Validate the remaining data-bearing subsystems against detached candidates
	# before changing the live campaign. This keeps malformed payloads from
	# partially applying character, party, or subsystem state.
	var weather_candidate := WorldWeatherState.new()
	if not data["world_weather"].is_empty() and not weather_candidate.load_dict(data["world_weather"]):
		return {"ok": false, "reason": "invalid_section", "section": "world_weather"}
	var loot_candidate := WorldLootSystem.new()
	if not data["world_loot"].is_empty() and not loot_candidate.from_dict(data["world_loot"]):
		return {"ok": false, "reason": "invalid_section", "section": "world_loot"}
	var camp_candidate := CampSimulation.new()
	if not data["camp_simulation"].is_empty() and not camp_candidate.from_dict(data["camp_simulation"]):
		return {"ok": false, "reason": "invalid_section", "section": "camp_simulation"}
	var dwelling_candidate := CampaignDwellingState.new()
	if not data["campaign_dwellings"].is_empty() and not dwelling_candidate.from_dict(data["campaign_dwellings"]):
		return {"ok": false, "reason": "invalid_section", "section": "campaign_dwellings"}
	var bond_candidate := CompanionBondState.new()
	if not data["companion_bonds"].is_empty() and not bond_candidate.from_dict(data["companion_bonds"]):
		return {"ok": false, "reason": "invalid_section", "section": "companion_bonds"}
	var object_candidate := CampaignWorldObjectState.new()
	if not data["world_objects"].is_empty() and not object_candidate.from_dict(data["world_objects"]):
		return {"ok": false, "reason": "invalid_section", "section": "world_objects"}
	for location_id_value in data["multistory_locations"]:
		if String(location_id_value).strip_edges().is_empty() or not data["multistory_locations"][location_id_value] is Dictionary:
			return {"ok": false, "reason": "invalid_multistory_location_record", "location_id": String(location_id_value)}
	for order in data["clothing_orders"]:
		if not order is Dictionary:
			return {"ok": false, "reason": "invalid_clothing_order"}

	var staged_simulation := WorldSimulation.new()
	staged_simulation.campaign_journal.load_dict(data["campaign_journal"])
	if not PERSISTENT_RELATIONSHIP_STORE.restore(staged_simulation, data["persistent_character_relationships"]):
		staged_simulation.free()
		return {"ok": false, "reason": "invalid_section", "section": "persistent_character_relationships"}
	if not COMPANION_RUNTIME_STORE.restore(staged_simulation, data["companion_campaign_runtime"]):
		staged_simulation.free()
		return {"ok": false, "reason": "invalid_section", "section": "companion_campaign_runtime"}
	staged_simulation.free()

	# All character and roster records have been parsed and cross-checked before
	# touching the live simulation. Commit the validated character batch together.
	simulation.reset_transient_combat_state()
	if not simulation.restore_character_states(restored_states):
		return {"ok": false, "reason": "invalid_character_state"}
	for dynamic_state in dynamic_states:
		simulation.register_character(dynamic_state)
	simulation.restore_party_members(restored_party_ids)


	var clock_data: Variant = data.get("clock", {})
	if clock_data is Dictionary:
		simulation.clock.load_dict(clock_data)
	var weather_data: Variant = data.get("world_weather", {})
	if weather_data is Dictionary and not weather_data.is_empty():
		if not simulation.weather_state.load_dict(weather_data):
			return {"ok": false, "reason": "invalid_section", "section": "world_weather"}
	simulation.weather_state.update_to(simulation.clock.world_seconds)

	simulation.world_loot = WorldLootSystem.new()
	var saved_loot: Variant = data.get("world_loot", {})
	if saved_loot is Dictionary and not saved_loot.is_empty():
		if not simulation.world_loot.from_dict(saved_loot):
			return {"ok": false, "reason": "invalid_section", "section": "world_loot"}

	var saved_camp: Variant = data.get("camp_simulation", {})
	if saved_camp is Dictionary and not saved_camp.is_empty():
		if not simulation.camp_simulation.from_dict(saved_camp):
			return {"ok": false, "reason": "invalid_section", "section": "camp_simulation"}
	var saved_dwellings: Variant = data.get("campaign_dwellings", {})
	if saved_dwellings is Dictionary and not saved_dwellings.is_empty():
		if not simulation.campaign_dwellings.from_dict(saved_dwellings):
			return {"ok": false, "reason": "invalid_section", "section": "campaign_dwellings"}
	var saved_bonds: Variant = data.get("companion_bonds", {})
	if saved_bonds is Dictionary and not saved_bonds.is_empty():
		if not simulation.companion_bonds.from_dict(saved_bonds):
			return {"ok": false, "reason": "invalid_section", "section": "companion_bonds"}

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
			return {"ok": false, "reason": "invalid_section", "section": "persistent_character_relationships"}
	var companion_runtime_data: Variant = data.get("companion_campaign_runtime", {})
	if companion_runtime_data is Dictionary and not COMPANION_RUNTIME_STORE.restore(simulation, companion_runtime_data):
		return {"ok": false, "reason": "invalid_section", "section": "companion_campaign_runtime"}

	var multistory_data: Variant = data.get("multistory_locations", {})
	if multistory_data is Dictionary and not simulation.restore_multistory_location_states(multistory_data):
		return {"ok": false, "reason": "invalid_section", "section": "multistory_locations"}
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
			return {"ok": false, "reason": "invalid_section", "section": "world_objects"}

	return {"ok": true}
