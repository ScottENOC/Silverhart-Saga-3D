class_name CampaignSimulationSnapshotRestorer
extends RefCounted
## Restores serialised campaign-domain state into the authoritative WorldSimulation.
## The caller must provide a newly constructed campaign simulation populated with
## the current authored baseline. This applies a save over that baseline; it does
## not replace an earlier session or remove state absent from the snapshot.
## Actor creation, appearance, camera, UI and scene choreography stay with the world adapter.

const PERSISTENT_RELATIONSHIP_STORE := preload("res://scripts/simulation/persistent_character_relationship_store.gd")
const CHARACTER_REGISTRY := preload("res://scripts/world/campaign2_character_definition_registry.gd")
const COMPANION_RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const SAVE_SCHEMA := preload("res://scripts/save/campaign_save_schema.gd")
const QUEST_REGISTRY := preload("res://scripts/quests/campaign_quest_registry.gd")
const MULTISTORY_REGISTRY := preload("res://scripts/world/campaign2_multistory_location_registry.gd")


static func restore(simulation: WorldSimulation, data: Dictionary) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	var schema_result: Dictionary = SAVE_SCHEMA.validate_snapshot(data)
	if not bool(schema_result.get("ok", false)):
		return {"ok": false, "reason": "invalid_campaign_snapshot", "validation": schema_result}
	# Validate against a separate simulation first. Do not register definitions or
	# mutate any authoritative campaign state until the complete preflight succeeds.
	var preflight_result := _preflight_snapshot(simulation, data)
	if not bool(preflight_result.get("ok", false)):
		return preflight_result
	var quest_registration: Dictionary = QUEST_REGISTRY.register_definitions(simulation)
	if not bool(quest_registration.get("ok", false)):
		return {"ok": false, "reason": "quest_catalogue_registration_failed", "details": quest_registration}

	# Runtime lease handles belong to the previous session, not to the save.
	# Clear them only after complete preflight so rejected saves are non-mutating.
	simulation.clear_character_simulation_leases()
	simulation.reset_transient_combat_state()
	if not simulation.map_data.restore_persistent_cell_overrides(data["mutable_map_cells"]):
		return {"ok": false, "reason": "invalid_section", "section": "mutable_map_cells"}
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
				return {"ok": false, "reason": "invalid_character_diff", "character_id": character_id}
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
			if restored == null:
				return {"ok": false, "reason": "invalid_character_record", "character_id": character_id}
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
		if dynamic_state == null:
			return {"ok": false, "reason": "invalid_dynamic_character_record", "character_id": character_id}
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
		if not CampaignClothingService.restore_sold_stock(sold_clothing_stock):
			return {"ok": false, "reason": "invalid_section", "section": "clothing_sold_stock"}

	var saved_clothing_orders: Variant = data.get("clothing_orders", [])
	simulation.clothing_orders.clear()
	if saved_clothing_orders is Array:
		for order in saved_clothing_orders:
			if order is Dictionary and not bool(order.get("collected", false)):
				simulation.clothing_orders.append(order.duplicate(true))

	var journal_data: Variant = data.get("campaign_journal", {})
	if journal_data is Dictionary and not simulation.campaign_journal.load_dict(journal_data):
		return {"ok": false, "reason": "invalid_section", "section": "campaign_journal"}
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
		if not simulation.wilderness_resources.load_dict(resource_data):
			return {"ok": false, "reason": "invalid_section", "section": "wilderness_resources"}
	var building_data: Variant = data.get("buildings", {})
	if building_data is Dictionary:
		if not simulation.building_registry.load_dict(building_data):
			return {"ok": false, "reason": "invalid_section", "section": "buildings"}
	simulation.world_objects = CampaignWorldObjectState.new()
	var world_object_data: Variant = data.get("world_objects", {})
	if world_object_data is Dictionary and not world_object_data.is_empty():
		if not simulation.world_objects.from_dict(world_object_data):
			return {"ok": false, "reason": "invalid_section", "section": "world_objects"}

	return {"ok": true}


static func _preflight_snapshot(simulation: WorldSimulation, data: Dictionary) -> Dictionary:
	var staged_ids: Dictionary = {}
	var diffs: Dictionary = data["character_diffs"]
	for saved_id_value in diffs.keys():
		var character_id := CHARACTER_REGISTRY.canonical_character_id(String(saved_id_value))
		if staged_ids.has(character_id):
			return {"ok": false, "reason": "duplicate_character_alias_state", "character_id": character_id}
		var diff: Variant = diffs[saved_id_value]
		if not diff is Dictionary:
			return {"ok": false, "reason": "invalid_character_diff", "character_id": character_id}
		var candidate: CharacterState
		if diff.has("__full_record"):
			if not diff["__full_record"] is Dictionary:
				return {"ok": false, "reason": "invalid_character_record", "character_id": character_id}
			var record: Dictionary = diff["__full_record"].duplicate(true)
			record["id"] = character_id
			candidate = CharacterState.from_dict(record)
		else:
			var existing := simulation.get_character(character_id)
			if existing == null:
				return {"ok": false, "reason": "unknown_base_character", "character_id": character_id}
			var merged := existing.to_dict()
			merged.merge(diff, true)
			candidate = CharacterState.from_dict(merged)
		if candidate == null:
			return {"ok": false, "reason": "invalid_character_record", "character_id": character_id}
		staged_ids[character_id] = true

	var dynamic_records: Dictionary = data["dynamic_campaign_characters"]
	for saved_id_value in dynamic_records.keys():
		var character_id := CHARACTER_REGISTRY.canonical_character_id(String(saved_id_value))
		if staged_ids.has(character_id) or simulation.get_character(character_id) != null:
			continue
		if not dynamic_records[saved_id_value] is Dictionary:
			return {"ok": false, "reason": "invalid_dynamic_character", "character_id": character_id}
		var dynamic_record: Dictionary = dynamic_records[saved_id_value].duplicate(true)
		dynamic_record["id"] = character_id
		var dynamic_state := CharacterState.from_dict(dynamic_record)
		if dynamic_state == null:
			return {"ok": false, "reason": "invalid_dynamic_character_record", "character_id": character_id}
		staged_ids[character_id] = true

	var character_batch_validation := _validate_staged_character_registry(simulation, diffs, dynamic_records)
	if not bool(character_batch_validation.get("ok", false)):
		return character_batch_validation

	var party_ids: Array = data["party_member_ids"]
	var seen_party: Dictionary = {}
	for member_value in party_ids:
		var member_id := CHARACTER_REGISTRY.canonical_character_id(String(member_value))
		if seen_party.has(member_id):
			continue
		if simulation.get_character(member_id) == null and not staged_ids.has(member_id):
			return {"ok": false, "reason": "unknown_party_member", "character_id": member_id}
		seen_party[member_id] = true
	var active_id := CHARACTER_REGISTRY.canonical_character_id(String(data["active_character_id"]))
	var active_index := int(data["active_party_index"])
	if active_index < 0 or active_index >= party_ids.size():
		return {"ok": false, "reason": "active_party_index_out_of_range"}
	if CHARACTER_REGISTRY.canonical_character_id(String(party_ids[active_index])) != active_id:
		return {"ok": false, "reason": "active_character_party_mismatch"}

	var clock_validation := _validate_clock_snapshot(data["clock"])
	if not bool(clock_validation.get("ok", false)):
		return clock_validation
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
	var map_cell_candidate := HexMapData.new()
	if not map_cell_candidate.restore_persistent_cell_overrides(data["mutable_map_cells"]):
		return {"ok": false, "reason": "invalid_section", "section": "mutable_map_cells"}
	var object_candidate := CampaignWorldObjectState.new()
	if not data["world_objects"].is_empty() and not object_candidate.from_dict(data["world_objects"]):
		return {"ok": false, "reason": "invalid_section", "section": "world_objects"}
	var resource_candidate := WildernessResourceSystem.new()
	if not resource_candidate.load_dict(data["wilderness_resources"]):
		return {"ok": false, "reason": "invalid_section", "section": "wilderness_resources"}
	var building_candidate := BuildingRegistry.new()
	if not building_candidate.load_dict(data["buildings"]):
		return {"ok": false, "reason": "invalid_section", "section": "buildings"}
	if not CampaignClothingService.validate_sold_stock(data["clothing_sold_stock"]):
		return {"ok": false, "reason": "invalid_section", "section": "clothing_sold_stock"}
	var multistory_registry := MULTISTORY_REGISTRY.new()
	if not multistory_registry.validation_errors.is_empty():
		return {"ok": false, "reason": "invalid_multistory_registry", "details": multistory_registry.validation_errors.duplicate()}
	for location_id_value in data["multistory_locations"]:
		var location_id := String(location_id_value).strip_edges()
		var saved_location: Variant = data["multistory_locations"][location_id_value]
		if location_id.is_empty() or not saved_location is Dictionary:
			return {"ok": false, "reason": "invalid_multistory_location_record", "location_id": location_id}
		# Validate unloaded as well as loaded locations against the canonical authored
		# registry. Otherwise malformed pending state can survive load and fail only
		# when the player eventually enters that location.
		var existing_location := simulation.multistory_location_states.get(location_id) as Campaign2MultiStoryLocationState
		var location_definition: Dictionary = existing_location._definition if existing_location != null else multistory_registry.get_definition(location_id)
		if location_definition.is_empty():
			return {"ok": false, "reason": "unknown_multistory_location", "location_id": location_id}
		var location_candidate := Campaign2MultiStoryLocationState.new()
		var configured: Dictionary = location_candidate.configure(location_definition, saved_location)
		if not bool(configured.get("ok", false)):
			return {"ok": false, "reason": "invalid_multistory_location_state", "location_id": location_id, "details": configured}
	for order in data["clothing_orders"]:
		if not order is Dictionary:
			return {"ok": false, "reason": "invalid_clothing_order"}

	# Validate against a fresh simulation with the canonical shipped quest catalogue,
	# not whichever partial set of definitions the caller happened to register.
	var staged_simulation := WorldSimulation.new()
	var staged_quest_registration: Dictionary = QUEST_REGISTRY.register_definitions(staged_simulation)
	if not bool(staged_quest_registration.get("ok", false)):
		staged_simulation.free()
		return {"ok": false, "reason": "quest_catalogue_registration_failed", "details": staged_quest_registration}
	var journal_validation := staged_simulation.campaign_journal.validate_dict(data["campaign_journal"])
	if not bool(journal_validation.get("ok", false)):
		staged_simulation.free()
		return {"ok": false, "reason": "invalid_section", "section": "campaign_journal", "validation": journal_validation}
	if not staged_simulation.campaign_journal.load_dict(data["campaign_journal"]):
		staged_simulation.free()
		return {"ok": false, "reason": "invalid_section", "section": "campaign_journal"}
	if not PERSISTENT_RELATIONSHIP_STORE.restore(staged_simulation, data["persistent_character_relationships"]):
		staged_simulation.free()
		return {"ok": false, "reason": "invalid_section", "section": "persistent_character_relationships"}
	if not COMPANION_RUNTIME_STORE.restore(staged_simulation, data["companion_campaign_runtime"]):
		staged_simulation.free()
		return {"ok": false, "reason": "invalid_section", "section": "companion_campaign_runtime"}
	staged_simulation.free()
	return {"ok": true}



static func _validate_clock_snapshot(clock_data: Variant) -> Dictionary:
	if not clock_data is Dictionary:
		return {"ok": false, "reason": "invalid_section", "section": "clock"}
	for key in ["world_seconds", "accumulator", "time_speed_multiplier"]:
		if clock_data.has(key):
			var value: Variant = clock_data[key]
			if not (value is int or value is float) or not is_finite(float(value)):
				return {"ok": false, "reason": "invalid_clock_value", "field": key}
	if clock_data.has("tick_index") and not clock_data["tick_index"] is int:
		return {"ok": false, "reason": "invalid_clock_value", "field": "tick_index"}
	if clock_data.has("paused") and not clock_data["paused"] is bool:
		return {"ok": false, "reason": "invalid_clock_value", "field": "paused"}
	if float(clock_data.get("world_seconds", 0.0)) < 0.0 or int(clock_data.get("tick_index", 0)) < 0:
		return {"ok": false, "reason": "invalid_clock_value", "field": "world_seconds_or_tick_index"}
	var accumulator := float(clock_data.get("accumulator", 0.0))
	if accumulator < 0.0 or accumulator >= WorldClock.SIMULATION_STEP_SECONDS:
		return {"ok": false, "reason": "invalid_clock_value", "field": "accumulator"}
	if float(clock_data.get("time_speed_multiplier", 1.0)) < 0.0:
		return {"ok": false, "reason": "invalid_clock_value", "field": "time_speed_multiplier"}
	return {"ok": true}


static func _validate_staged_character_registry(simulation: WorldSimulation, diffs: Dictionary, dynamic_records: Dictionary) -> Dictionary:
	# Character occupancy, mount links and dynamic registrations must be checked
	# against one complete candidate registry before the live simulation is touched.
	var staged := WorldSimulation.new()
	for character_id_value in simulation.characters.keys():
		var existing := simulation.get_character(String(character_id_value))
		if existing == null:
			staged.free()
			return {"ok": false, "reason": "invalid_existing_character_state", "character_id": String(character_id_value)}
		var existing_copy := CharacterState.from_dict(existing.to_dict())
		if existing_copy == null:
			staged.free()
			return {"ok": false, "reason": "invalid_existing_character_state", "character_id": existing.id}
		staged.register_character(existing_copy)
		if staged.get_character(existing_copy.id) == null:
			staged.free()
			return {"ok": false, "reason": "invalid_existing_character_registry", "character_id": existing_copy.id}

	var restored_states: Array[CharacterState] = []
	var normalized_ids: Dictionary = {}
	for saved_id_value in diffs.keys():
		var character_id := CHARACTER_REGISTRY.canonical_character_id(String(saved_id_value))
		if normalized_ids.has(character_id):
			staged.free()
			return {"ok": false, "reason": "duplicate_character_alias_state", "character_id": character_id}
		normalized_ids[character_id] = true
		var diff: Variant = diffs[saved_id_value]
		if not diff is Dictionary:
			staged.free()
			return {"ok": false, "reason": "invalid_character_diff", "character_id": character_id}
		var candidate: CharacterState
		if diff.has("__full_record"):
			if not diff["__full_record"] is Dictionary:
				staged.free()
				return {"ok": false, "reason": "invalid_character_record", "character_id": character_id}
			var record: Dictionary = diff["__full_record"].duplicate(true)
			record["id"] = character_id
			candidate = CharacterState.from_dict(record)
		else:
			var existing := staged.get_character(character_id)
			if existing == null:
				staged.free()
				return {"ok": false, "reason": "unknown_base_character", "character_id": character_id}
			var merged := existing.to_dict()
			merged.merge(diff, true)
			candidate = CharacterState.from_dict(merged)
		if candidate == null:
			staged.free()
			return {"ok": false, "reason": "invalid_character_record", "character_id": character_id}
		candidate.id = character_id
		restored_states.append(candidate)
	if not staged.restore_character_states(restored_states):
		staged.free()
		return {"ok": false, "reason": "invalid_character_registry_batch"}

	for saved_id_value in dynamic_records.keys():
		var character_id := CHARACTER_REGISTRY.canonical_character_id(String(saved_id_value))
		if staged.get_character(character_id) != null:
			continue
		var raw_record: Variant = dynamic_records[saved_id_value]
		if not raw_record is Dictionary:
			staged.free()
			return {"ok": false, "reason": "invalid_dynamic_character", "character_id": character_id}
		var dynamic_record: Dictionary = raw_record.duplicate(true)
		dynamic_record["id"] = character_id
		var dynamic_state := CharacterState.from_dict(dynamic_record)
		if dynamic_state == null:
			staged.free()
			return {"ok": false, "reason": "invalid_dynamic_character_record", "character_id": character_id}
		staged.register_character(dynamic_state)
		if staged.get_character(character_id) == null:
			staged.free()
			return {"ok": false, "reason": "dynamic_character_registration_failed", "character_id": character_id}
	staged.free()
	return {"ok": true}
