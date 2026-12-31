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
	var related_migration := _canonicalize_related_identity_fields(data)
	if not bool(related_migration.get("ok", false)):
		return related_migration
	data["companion_bonds"] = related_migration["companion_bonds"]
	data["campaign_dwellings"] = related_migration["campaign_dwellings"]
	var diff_migration := _canonicalize_character_record_dictionary(data.get("character_diffs", {}), "character_diffs", true)
	if not bool(diff_migration.get("ok", false)):
		return diff_migration
	data["character_diffs"] = diff_migration["records"]
	var dynamic_migration := _canonicalize_character_record_dictionary(data.get("dynamic_campaign_characters", {}), "dynamic_campaign_characters", false)
	if not bool(dynamic_migration.get("ok", false)):
		return dynamic_migration
	data["dynamic_campaign_characters"] = dynamic_migration["records"]
	var party_migration := _canonicalize_character_id_array(data.get("party_member_ids", []), "party_member_ids")
	if not bool(party_migration.get("ok", false)):
		return party_migration
	data["party_member_ids"] = party_migration["ids"]
	if data.get("simulation_party_member_ids", null) is Array:
		var simulation_party_migration := _canonicalize_character_id_array(data["simulation_party_member_ids"], "simulation_party_member_ids")
		if not bool(simulation_party_migration.get("ok", false)):
			return simulation_party_migration
		data["simulation_party_member_ids"] = simulation_party_migration["ids"]
	data["active_character_id"] = _canonical_saved_character_id(String(data.get("active_character_id", "")))
	var canonical_active_index := (data["party_member_ids"] as Array).find(data["active_character_id"])
	if canonical_active_index < 0:
		return {"ok": false, "reason": "active_character_party_mismatch"}
	data["active_party_index"] = canonical_active_index
	var camp_migration := _canonicalize_camp_simulation_identity_fields(data.get("camp_simulation", {}))
	if not bool(camp_migration.get("ok", false)):
		return camp_migration
	data["camp_simulation"] = camp_migration["camp_simulation"]
	var clothing_order_migration := _canonicalize_clothing_order_identity_fields(data.get("clothing_orders", []))
	if not bool(clothing_order_migration.get("ok", false)):
		return clothing_order_migration
	data["clothing_orders"] = clothing_order_migration["orders"]
	# Appearance is restored later by the world presentation adapter. Normalise its
	# identity keys here so that adapter sees the same canonical IDs as CharacterState.
	var appearance_migration := _canonicalize_identity_keyed_dictionary(data.get("appearance_diffs", {}), "appearance_diffs")
	if not bool(appearance_migration.get("ok", false)):
		return appearance_migration
	data["appearance_diffs"] = appearance_migration["records"]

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
	var restored_diff_ids: Dictionary = {}
	var saved_diffs: Variant = data.get("character_diffs", {})
	if saved_diffs is Dictionary:
		var normalized_diffs: Dictionary = {}
		for saved_id_variant in saved_diffs.keys():
			var saved_id := String(saved_id_variant)
			var canonical_id := _canonical_saved_character_id(saved_id)
			if normalized_diffs.has(canonical_id):
				return {"ok": false, "reason": "duplicate_character_alias_state", "character_id": canonical_id}
			var normalized_diff: Variant = saved_diffs[saved_id_variant].duplicate(true) if saved_diffs[saved_id_variant] is Dictionary else saved_diffs[saved_id_variant]
			if normalized_diff is Dictionary and normalized_diff.has("__full_record") and normalized_diff["__full_record"] is Dictionary:
				normalized_diff["__full_record"]["id"] = canonical_id
			normalized_diffs[canonical_id] = normalized_diff
			restored_diff_ids[canonical_id] = true
		for character_id_variant in normalized_diffs.keys():
			var character_id := String(character_id_variant)
			var diff: Variant = normalized_diffs[character_id_variant]
			if not diff is Dictionary:
				return {"ok": false, "reason": "invalid_character_diff", "character_id": character_id}
			var restored: CharacterState
			if diff.has("__full_record"):
				restored = CharacterState.from_dict(diff["__full_record"])
			else:
				var existing := _get_saved_character_state(simulation, character_id)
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
			var canonical_id := _canonical_saved_character_id(saved_id)
			if normalized_dynamic_records.has(canonical_id):
				return {"ok": false, "reason": "duplicate_dynamic_character_alias_state", "character_id": canonical_id}
			var dynamic_record: Variant = dynamic_records[saved_id_value]
			if dynamic_record is Dictionary:
				dynamic_record = dynamic_record.duplicate(true)
				dynamic_record["id"] = canonical_id
			normalized_dynamic_records[canonical_id] = dynamic_record
	var has_saved_reyna_state := restored_diff_ids.has("companion_reyna_fletcher") or normalized_dynamic_records.has("companion_reyna_fletcher")
	if has_saved_reyna_state and simulation.characters.has("reyna_fletcher") and not simulation.characters.has("companion_reyna_fletcher"):
		# #1045 keeps legacy lookup compatibility while older saves are migrated.
		# Remove the actual legacy dictionary entry through WorldSimulation so
		# occupancy, leases, lifecycle listeners and party membership are released.
		if not simulation.unregister_character("reyna_fletcher"):
			return {"ok": false, "reason": "legacy_reyna_state_could_not_be_replaced"}
	if not simulation.restore_character_states(restored_states):
		return {"ok": false, "reason": "invalid_character_state"}


	for character_id_value in normalized_dynamic_records.keys():
		var character_id := String(character_id_value)
		if not (normalized_dynamic_records[character_id_value] is Dictionary):
			continue
		# Reyna was historically stored in the dynamic-record section in some
		# campaign snapshots. Once World bootstrap registers her canonical baseline,
		# that saved record must replace the baseline rather than being skipped.
		if simulation.get_character(character_id) != null and character_id != "companion_reyna_fletcher":
			continue
		if restored_diff_ids.has(character_id):
			continue
		var dynamic_state := CharacterState.from_dict(normalized_dynamic_records[character_id_value])
		if dynamic_state == null:
			return {"ok": false, "reason": "invalid_dynamic_character_record", "character_id": character_id}
		if simulation.get_character(character_id) != null:
			if not simulation.restore_character_states([dynamic_state]):
				return {"ok": false, "reason": "invalid_dynamic_character_state", "character_id": character_id}
		else:
			simulation.register_character(dynamic_state)

	# Older saves stored both a location-side roster and a simulation roster.
	# Prefer the former for historical party ordering, then retain simulation-only
	# members. New snapshots write one canonical list.
	var restored_party_ids: Array[String] = []
	var legacy_location_party: Variant = data.get("party_member_ids", null)
	var legacy_simulation_party: Variant = data.get("simulation_party_member_ids", null)
	if legacy_location_party is Array:
		for member_id in legacy_location_party:
			var id := _canonical_saved_character_id(String(member_id))
			if not restored_party_ids.has(id):
				restored_party_ids.append(id)
	if legacy_simulation_party is Array:
		for member_id in legacy_simulation_party:
			var id := _canonical_saved_character_id(String(member_id))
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
	if simulation.characters.has("reyna_fletcher") and simulation.characters.has("companion_reyna_fletcher"):
		return {"ok": false, "reason": "duplicate_live_reyna_identity_state"}
	var appearance_migration := _canonicalize_identity_keyed_dictionary(data.get("appearance_diffs", {}), "appearance_diffs")
	if not bool(appearance_migration.get("ok", false)):
		return appearance_migration

	var related_migration := _canonicalize_related_identity_fields(data)
	if not bool(related_migration.get("ok", false)):
		return related_migration

	var staged_ids: Dictionary = {}
	var record_sources: Dictionary = {}
	var diffs: Dictionary = data["character_diffs"]
	for saved_id_value in diffs.keys():
		var source_id := String(saved_id_value)
		var character_id := _canonical_saved_character_id(source_id)
		if staged_ids.has(character_id):
			return {"ok": false, "reason": "duplicate_character_alias_state", "character_id": character_id}
		if record_sources.has(character_id) and String(record_sources[character_id]) != source_id:
			return {"ok": false, "reason": "duplicate_character_alias_state_across_sections", "character_id": character_id}
		record_sources[character_id] = source_id
		var diff: Variant = diffs[saved_id_value]
		if not diff is Dictionary:
			return {"ok": false, "reason": "invalid_character_diff", "character_id": character_id}
		var candidate: CharacterState
		if diff.has("__full_record"):
			if not diff["__full_record"] is Dictionary:
				return {"ok": false, "reason": "invalid_character_record", "character_id": character_id}
			var record: Dictionary = diff["__full_record"].duplicate(true)
			record["id"] = character_id
			_canonicalize_character_reference_fields(record)
			candidate = CharacterState.from_dict(record)
		else:
			var existing := _get_saved_character_state(simulation, character_id)
			if existing == null:
				return {"ok": false, "reason": "unknown_base_character", "character_id": character_id}
			var merged := existing.to_dict()
			merged.merge(diff, true)
			_canonicalize_character_reference_fields(merged)
			candidate = CharacterState.from_dict(merged)
		if candidate == null:
			return {"ok": false, "reason": "invalid_character_record", "character_id": character_id}
		staged_ids[character_id] = true

	var dynamic_records: Dictionary = data["dynamic_campaign_characters"]
	for saved_id_value in dynamic_records.keys():
		var source_id := String(saved_id_value)
		var character_id := _canonical_saved_character_id(source_id)
		if record_sources.has(character_id) and String(record_sources[character_id]) != source_id:
			return {"ok": false, "reason": "duplicate_character_alias_state_across_sections", "character_id": character_id}
		record_sources[character_id] = source_id
		if staged_ids.has(character_id):
			continue
		if simulation.get_character(character_id) != null and character_id != "companion_reyna_fletcher":
			continue
		if not dynamic_records[saved_id_value] is Dictionary:
			return {"ok": false, "reason": "invalid_dynamic_character", "character_id": character_id}
		var dynamic_record: Dictionary = dynamic_records[saved_id_value].duplicate(true)
		dynamic_record["id"] = character_id
		_canonicalize_character_reference_fields(dynamic_record)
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
		var member_id := _canonical_saved_character_id(String(member_value))
		if seen_party.has(member_id):
			continue
		if _get_saved_character_state(simulation, member_id) == null and not staged_ids.has(member_id):
			return {"ok": false, "reason": "unknown_party_member", "character_id": member_id}
		seen_party[member_id] = true
	var active_id := _canonical_saved_character_id(String(data["active_character_id"]))
	var active_index := int(data["active_party_index"])
	if active_index < 0 or active_index >= party_ids.size():
		return {"ok": false, "reason": "active_party_index_out_of_range"}
	if _canonical_saved_character_id(String(party_ids[active_index])) != active_id:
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
	var camp_migration := _canonicalize_camp_simulation_identity_fields(data["camp_simulation"])
	if not bool(camp_migration.get("ok", false)):
		return camp_migration
	var camp_candidate := CampSimulation.new()
	if not camp_migration["camp_simulation"].is_empty() and not camp_candidate.from_dict(camp_migration["camp_simulation"]):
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
	for location_id_value in data["multistory_locations"]:
		var location_id := String(location_id_value).strip_edges()
		var saved_location: Variant = data["multistory_locations"][location_id_value]
		if location_id.is_empty() or not saved_location is Dictionary:
			return {"ok": false, "reason": "invalid_multistory_location_record", "location_id": location_id}
		# Loaded locations have authored floor/transition/secret definitions available.
		# Validate their saved state against a disposable copy now, not during live apply.
		var existing_location := simulation.multistory_location_states.get(location_id) as Campaign2MultiStoryLocationState
		if existing_location != null:
			var location_candidate := Campaign2MultiStoryLocationState.new()
			var configured: Dictionary = location_candidate.configure(existing_location._definition, saved_location)
			if not bool(configured.get("ok", false)):
				return {"ok": false, "reason": "invalid_multistory_location_state", "location_id": location_id, "details": configured}
	var clothing_order_migration := _canonicalize_clothing_order_identity_fields(data["clothing_orders"])
	if not bool(clothing_order_migration.get("ok", false)):
		return clothing_order_migration
	for order in clothing_order_migration["orders"]:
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

	var has_saved_reyna_state := false
	for saved_id_value in diffs.keys():
		if _canonical_saved_character_id(String(saved_id_value)) == "companion_reyna_fletcher":
			has_saved_reyna_state = true
	for saved_id_value in dynamic_records.keys():
		if _canonical_saved_character_id(String(saved_id_value)) == "companion_reyna_fletcher":
			has_saved_reyna_state = true
	var restored_states: Array[CharacterState] = []
	var normalized_ids: Dictionary = {}
	for saved_id_value in diffs.keys():
		var character_id := _canonical_saved_character_id(String(saved_id_value))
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
			_canonicalize_character_reference_fields(record)
			candidate = CharacterState.from_dict(record)
		else:
			var existing := _get_saved_character_state(staged, character_id)
			if existing == null:
				staged.free()
				return {"ok": false, "reason": "unknown_base_character", "character_id": character_id}
			var merged := existing.to_dict()
			merged.merge(diff, true)
			_canonicalize_character_reference_fields(merged)
			candidate = CharacterState.from_dict(merged)
		if candidate == null:
			staged.free()
			return {"ok": false, "reason": "invalid_character_record", "character_id": character_id}
		candidate.id = character_id
		restored_states.append(candidate)
	if has_saved_reyna_state and staged.characters.has("reyna_fletcher") and not staged.characters.has("companion_reyna_fletcher"):
		if not staged.unregister_character("reyna_fletcher"):
			staged.free()
			return {"ok": false, "reason": "legacy_reyna_state_could_not_be_replaced"}
	if not staged.restore_character_states(restored_states):
		staged.free()
		return {"ok": false, "reason": "invalid_character_registry_batch"}

	for saved_id_value in dynamic_records.keys():
		var character_id := _canonical_saved_character_id(String(saved_id_value))
		if staged.get_character(character_id) != null and (character_id != "companion_reyna_fletcher" or normalized_ids.has(character_id)):
			continue
		var raw_record: Variant = dynamic_records[saved_id_value]
		if not raw_record is Dictionary:
			staged.free()
			return {"ok": false, "reason": "invalid_dynamic_character", "character_id": character_id}
		var dynamic_record: Dictionary = raw_record.duplicate(true)
		dynamic_record["id"] = character_id
		_canonicalize_character_reference_fields(dynamic_record)
		var dynamic_state := CharacterState.from_dict(dynamic_record)
		if dynamic_state == null:
			staged.free()
			return {"ok": false, "reason": "invalid_dynamic_character_record", "character_id": character_id}
		if staged.get_character(character_id) != null:
			if not staged.restore_character_states([dynamic_state]):
				staged.free()
				return {"ok": false, "reason": "dynamic_character_registration_failed", "character_id": character_id}
		else:
			staged.register_character(dynamic_state)
			if staged.get_character(character_id) == null:
				staged.free()
				return {"ok": false, "reason": "dynamic_character_registration_failed", "character_id": character_id}
	staged.free()
	return {"ok": true}

## Reyna's live identity changed while her dialogue/quest route intentionally did not.
## This is a persisted-character migration, not a narrative identifier migration.
static func _canonical_saved_character_id(character_id: String) -> String:
	if character_id == "reyna_fletcher":
		return "companion_reyna_fletcher"
	return CHARACTER_REGISTRY.canonical_character_id(character_id)


## Re-key a dictionary whose top-level keys are live character IDs. Values are
## copied verbatim; two aliases collapsing to one identity are rejected, never merged.
static func _canonicalize_identity_keyed_dictionary(value: Variant, section: String) -> Dictionary:
	if not value is Dictionary:
		return {"ok": false, "reason": "invalid_identity_keyed_section", "section": section}
	var normalized: Dictionary = {}
	for saved_id_value in value.keys():
		var saved_id := String(saved_id_value)
		var canonical_id := _canonical_saved_character_id(saved_id)
		if normalized.has(canonical_id):
			return {"ok": false, "reason": "duplicate_character_alias_state", "section": section, "character_id": canonical_id}
		var record: Variant = value[saved_id_value]
		if record is Dictionary:
			record = record.duplicate(true)
		normalized[canonical_id] = record
	return {"ok": true, "records": normalized}

## Rekey relationship stores whose keys contain live character IDs. Companion profile
## IDs in companion_campaign_runtime (including reyna_fletcher) are deliberately
## left alone: those are stable profile/narrative keys, not WorldSimulation IDs.
static func _canonicalize_related_identity_fields(data: Dictionary) -> Dictionary:
	var bonds: Variant = data.get("companion_bonds", {})
	if not bonds is Dictionary:
		return {"ok": false, "reason": "invalid_section", "section": "companion_bonds"}
	var normalized_bonds: Dictionary = bonds.duplicate(true)
	var directions: Variant = normalized_bonds.get("directions", {})
	if directions is Dictionary:
		var normalized_directions: Dictionary = {}
		for key_value in directions.keys():
			var pair := String(key_value).split(">", false, 1)
			if pair.size() != 2:
				return {"ok": false, "reason": "invalid_relationship_pair_key", "key": String(key_value)}
			var canonical_key := "%s>%s" % [_canonical_saved_character_id(pair[0]), _canonical_saved_character_id(pair[1])]
			if normalized_directions.has(canonical_key):
				return {"ok": false, "reason": "duplicate_relationship_alias_state", "key": canonical_key}
			normalized_directions[canonical_key] = directions[key_value].duplicate(true) if directions[key_value] is Dictionary else directions[key_value]
		normalized_bonds["directions"] = normalized_directions
	var history: Variant = normalized_bonds.get("history", [])
	if history is Array:
		var normalized_history: Array = []
		for entry_value in history:
			if not entry_value is Dictionary:
				normalized_history.append(entry_value)
				continue
			var entry: Dictionary = entry_value.duplicate(true)
			if entry.has("from_id"):
				entry["from_id"] = _canonical_saved_character_id(String(entry["from_id"]))
			if entry.has("to_id"):
				entry["to_id"] = _canonical_saved_character_id(String(entry["to_id"]))
			normalized_history.append(entry)
		normalized_bonds["history"] = normalized_history

	var dwellings: Variant = data.get("campaign_dwellings", {})
	if not dwellings is Dictionary:
		return {"ok": false, "reason": "invalid_section", "section": "campaign_dwellings"}
	# The dwelling resident registry explicitly excludes companions. Reyna cannot
	# validly appear there, so leave its household keys untouched and let schema
	# validation reject any malformed companion-as-resident record.
	var normalized_dwellings: Dictionary = dwellings.duplicate(true)
	return {"ok": true, "companion_bonds": normalized_bonds, "campaign_dwellings": normalized_dwellings}

static func _canonicalize_character_record_dictionary(value: Variant, section: String, full_record_wrapper: bool) -> Dictionary:
	var normalized_result := _canonicalize_identity_keyed_dictionary(value, section)
	if not bool(normalized_result.get("ok", false)):
		return normalized_result
	var records: Dictionary = normalized_result["records"]
	for character_id_value in records.keys():
		var character_id := String(character_id_value)
		var record: Variant = records[character_id_value]
		if not record is Dictionary:
			continue
		if full_record_wrapper:
			var full_record: Variant = record.get("__full_record", null)
			if full_record is Dictionary:
				full_record["id"] = character_id
				_canonicalize_character_reference_fields(full_record)
			else:
				_canonicalize_character_reference_fields(record)
		else:
			if record.has("id"):
				record["id"] = character_id
			_canonicalize_character_reference_fields(record)
	return {"ok": true, "records": records}


static func _canonicalize_character_id_array(value: Variant, section: String) -> Dictionary:
	if not value is Array:
		return {"ok": false, "reason": "invalid_identity_keyed_section", "section": section}
	var ids: Array[String] = []
	for saved_id_value in value:
		var canonical_id := _canonical_saved_character_id(String(saved_id_value))
		if not ids.has(canonical_id):
			ids.append(canonical_id)
	return {"ok": true, "ids": ids}

static func _canonicalize_character_reference_fields(record: Dictionary) -> void:
	# These CharacterState fields refer to other live character identities. Do not
	# rewrite skill, quest, dialogue, item, or event identifiers.
	for field in ["summoned_by_id", "poison_source_id", "wither_source_id", "mounted_animal_id", "mounted_by_id"]:
		if record.has(field):
			record[field] = _canonical_saved_character_id(String(record[field]))

static func _get_saved_character_state(simulation: WorldSimulation, character_id: String) -> CharacterState:
	if simulation == null:
		return null
	var state := simulation.get_character(character_id)
	if state != null:
		return state
	# The save migrator can run against the #1045 compatibility fallback or
	# against an older WorldSimulation that still stores only the legacy key.
	if character_id == "companion_reyna_fletcher":
		return simulation.characters.get("reyna_fletcher") as CharacterState
	return null

static func _canonicalize_camp_simulation_identity_fields(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {"ok": false, "reason": "invalid_section", "section": "camp_simulation"}
	var camp: Dictionary = value.duplicate(true)
	for section in ["assignments", "default_assignments", "conditions", "evening_activity_history", "companion_profiles"]:
		if not camp.has(section):
			continue
		var keyed_result := _canonicalize_identity_keyed_dictionary(camp[section], "camp_simulation." + section)
		if not bool(keyed_result.get("ok", false)):
			return keyed_result
		camp[section] = keyed_result["records"]
	if camp.has("party_ids"):
		var party_result := _canonicalize_character_id_array(camp["party_ids"], "camp_simulation.party_ids")
		if not bool(party_result.get("ok", false)):
			return party_result
		camp["party_ids"] = party_result["ids"]
	if camp.has("occupants"):
		var occupants_result := _canonicalize_identity_keyed_dictionary(camp["occupants"], "camp_simulation.occupants")
		if not bool(occupants_result.get("ok", false)):
			return occupants_result
		var occupants: Dictionary = occupants_result["records"]
		for occupant_id_value in occupants.keys():
			var occupant: Variant = occupants[occupant_id_value]
			if not occupant is Dictionary:
				continue
			var occupant_id := String(occupant_id_value)
			occupant["occupant_id"] = occupant_id
			if occupant.has("character_id"):
				occupant["character_id"] = _canonical_saved_character_id(String(occupant["character_id"]))
			if occupant.has("handler_id"):
				occupant["handler_id"] = _canonical_saved_character_id(String(occupant["handler_id"]))
			_canonicalize_character_reference_fields(occupant)
		camp["occupants"] = occupants
	if camp.get("sleeping_arrangements", null) is Array:
		var sleeping_arrangements: Array = camp["sleeping_arrangements"].duplicate(true)
		for arrangement in sleeping_arrangements:
			if not arrangement is Dictionary:
				return {"ok": false, "reason": "invalid_camp_sleeping_arrangement"}
			for field in ["character_ids", "sleeping_bag_character_ids"]:
				if arrangement.get(field, null) is Array:
					var ids_result := _canonicalize_character_id_array(arrangement[field], "camp_simulation.sleeping_arrangements." + field)
					if not bool(ids_result.get("ok", false)):
						return ids_result
					arrangement[field] = ids_result["ids"]
		camp["sleeping_arrangements"] = sleeping_arrangements
	var watch_result := _canonicalize_camp_watch_schedule(camp.get("night_watch_schedule", []), "camp_simulation.night_watch_schedule")
	if not bool(watch_result.get("ok", false)):
		return watch_result
	if camp.has("night_watch_schedule"):
		camp["night_watch_schedule"] = watch_result["schedule"]
	if camp.get("animal_care_tasks", null) is Array:
		var tasks: Array = camp["animal_care_tasks"].duplicate(true)
		for task in tasks:
			if not task is Dictionary:
				return {"ok": false, "reason": "invalid_camp_animal_care_task"}
			if task.has("handler_id"):
				task["handler_id"] = _canonical_saved_character_id(String(task["handler_id"]))
		camp["animal_care_tasks"] = tasks
	if camp.get("animal_care", null) is Dictionary:
		var animal_care: Dictionary = camp["animal_care"].duplicate(true)
		for animal_id in animal_care:
			if animal_care[animal_id] is Dictionary and animal_care[animal_id].has("handler_id"):
				animal_care[animal_id]["handler_id"] = _canonical_saved_character_id(String(animal_care[animal_id]["handler_id"]))
		camp["animal_care"] = animal_care
	if camp.get("environment", null) is Dictionary:
		var environment: Dictionary = camp["environment"].duplicate(true)
		for field in ["player_character_id", "meal_cook_character_id", "tent_setup_character_id"]:
			if environment.has(field):
				environment[field] = _canonical_saved_character_id(String(environment[field]))
		if environment.get("meal_recipient_ids", null) is Array:
			var recipients_result := _canonicalize_character_id_array(environment["meal_recipient_ids"], "camp_simulation.environment.meal_recipient_ids")
			if not bool(recipients_result.get("ok", false)):
				return recipients_result
			environment["meal_recipient_ids"] = recipients_result["ids"]
		if environment.get("companion_profiles", null) is Dictionary:
			var profiles_result := _canonicalize_identity_keyed_dictionary(environment["companion_profiles"], "camp_simulation.environment.companion_profiles")
			if not bool(profiles_result.get("ok", false)):
				return profiles_result
			environment["companion_profiles"] = profiles_result["records"]
		if environment.get("camp_occupants", null) is Array:
			var camp_occupants_result := _canonicalize_camp_occupants_array(environment["camp_occupants"], "camp_simulation.environment.camp_occupants")
			if not bool(camp_occupants_result.get("ok", false)):
				return camp_occupants_result
			environment["camp_occupants"] = camp_occupants_result["occupants"]
		camp["environment"] = environment
	if camp.get("night_encounter_result", null) is Dictionary:
		var encounter: Dictionary = camp["night_encounter_result"].duplicate(true)
		if encounter.has("watcher_id"):
			encounter["watcher_id"] = _canonical_saved_character_id(String(encounter["watcher_id"]))
		camp["night_encounter_result"] = encounter
	if camp.get("morning_summary", null) is Dictionary:
		var morning: Dictionary = camp["morning_summary"].duplicate(true)
		for field in ["characters", "overnight_guests"]:
			if morning.get(field, null) is Dictionary:
				var results := _canonicalize_identity_keyed_dictionary(morning[field], "camp_simulation.morning_summary." + field)
				if not bool(results.get("ok", false)):
					return results
				morning[field] = results["records"]
		if morning.get("guests_departed_at_dawn", null) is Array:
			var departed_result := _canonicalize_character_id_array(morning["guests_departed_at_dawn"], "camp_simulation.morning_summary.guests_departed_at_dawn")
			if not bool(departed_result.get("ok", false)):
				return departed_result
			morning["guests_departed_at_dawn"] = departed_result["ids"]
		var morning_watch_result := _canonicalize_camp_watch_schedule(morning.get("watch_schedule", []), "camp_simulation.morning_summary.watch_schedule")
		if not bool(morning_watch_result.get("ok", false)):
			return morning_watch_result
		if morning.has("watch_schedule"):
			morning["watch_schedule"] = morning_watch_result["schedule"]
		if morning.get("night_encounter", null) is Dictionary:
			var morning_encounter: Dictionary = morning["night_encounter"].duplicate(true)
			if morning_encounter.has("watcher_id"):
				morning_encounter["watcher_id"] = _canonical_saved_character_id(String(morning_encounter["watcher_id"]))
			morning["night_encounter"] = morning_encounter
		camp["morning_summary"] = morning
	return {"ok": true, "camp_simulation": camp}


static func _canonicalize_camp_watch_schedule(value: Variant, section: String) -> Dictionary:
	if not value is Array:
		return {"ok": false, "reason": "invalid_identity_keyed_section", "section": section}
	var schedule: Array = value.duplicate(true)
	for shift in schedule:
		if not shift is Dictionary or not shift.get("watcher_ids", []) is Array:
			return {"ok": false, "reason": "invalid_camp_watch_schedule", "section": section}
		var watcher_result := _canonicalize_character_id_array(shift.get("watcher_ids", []), section + ".watcher_ids")
		if not bool(watcher_result.get("ok", false)):
			return watcher_result
		shift["watcher_ids"] = watcher_result["ids"]
	return {"ok": true, "schedule": schedule}


static func _canonicalize_camp_occupants_array(value: Variant, section: String) -> Dictionary:
	if not value is Array:
		return {"ok": false, "reason": "invalid_identity_keyed_section", "section": section}
	var occupants: Array = value.duplicate(true)
	var seen: Dictionary = {}
	for occupant in occupants:
		if not occupant is Dictionary:
			return {"ok": false, "reason": "invalid_camp_occupant", "section": section}
		var occupant_id := String(occupant.get("occupant_id", occupant.get("id", "")))
		if occupant_id.is_empty():
			return {"ok": false, "reason": "missing_camp_occupant_id", "section": section}
		var canonical_id := _canonical_saved_character_id(occupant_id)
		if seen.has(canonical_id):
			return {"ok": false, "reason": "duplicate_camp_occupant_alias_state", "character_id": canonical_id}
		seen[canonical_id] = true
		occupant["occupant_id"] = canonical_id
		if occupant.has("character_id"):
			occupant["character_id"] = _canonical_saved_character_id(String(occupant["character_id"]))
		if occupant.has("handler_id"):
			occupant["handler_id"] = _canonical_saved_character_id(String(occupant["handler_id"]))
		_canonicalize_character_reference_fields(occupant)
	return {"ok": true, "occupants": occupants}

static func _canonicalize_clothing_order_identity_fields(value: Variant) -> Dictionary:
	if not value is Array:
		return {"ok": false, "reason": "invalid_section", "section": "clothing_orders"}
	var orders: Array = value.duplicate(true)
	var seen_order_ids: Dictionary = {}
	for order in orders:
		if not order is Dictionary:
			return {"ok": false, "reason": "invalid_clothing_order"}
		if order.has("buyer_id"):
			var buyer_id := String(order["buyer_id"])
			order["buyer_id"] = _canonical_saved_character_id(buyer_id)
		var order_id := String(order.get("order_id", ""))
		var legacy_order_prefix := "tailor:reyna_fletcher:"
		if order_id.begins_with(legacy_order_prefix):
			order_id = "tailor:companion_reyna_fletcher:" + order_id.trim_prefix(legacy_order_prefix)
			order["order_id"] = order_id
		if not order_id.is_empty():
			if seen_order_ids.has(order_id):
				return {"ok": false, "reason": "duplicate_clothing_order_id", "order_id": order_id}
			seen_order_ids[order_id] = true
	return {"ok": true, "orders": orders}

