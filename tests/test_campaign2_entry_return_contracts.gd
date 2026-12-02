extends SceneTree

const CONTRACTS = preload("res://scripts/world/campaign2_entry_return_contract_registry.gd")
const LOCATIONS = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const LINKS = preload("res://scripts/world/campaign2_interior_exterior_link_registry.gd")

var failures := 0

func _initialize() -> void:
	var registry = CONTRACTS.new()
	_check(registry.validation_errors.is_empty(), "All authored entry/return contracts must resolve against the source location and link registries")
	var locations = LOCATIONS.new()
	var links = LINKS.new()
	_check(registry.location_ids().size() == locations.location_ids().size(), "Every one of the 71 authored locations must have one entry/return classification")

	var status_counts: Dictionary = {}
	var single_floor_counts: Dictionary = {}
	for location_id in locations.location_ids():
		var location: Dictionary = locations.get_definition(location_id)
		var link: Dictionary = links.get_link(location_id)
		var contract: Dictionary = registry.get_contract(location_id)
		_check(not contract.is_empty(), "Location must have an entry/return contract: " + location_id)
		status_counts[String(link.get("status", "missing"))] = int(status_counts.get(String(link.get("status", "missing")), 0)) + 1
		if (location.get("floors", []) as Array).size() == 1:
			single_floor_counts[String(link.get("status", "missing"))] = int(single_floor_counts.get(String(link.get("status", "missing")), 0)) + 1
			_check(not String(contract.get("return_policy", "")).is_empty(), "Single-floor location must state its return policy: " + location_id)
	_check(status_counts.get("linked", 0) == 61, "Canonical registry must retain all 52 linked locations")
	_check(status_counts.get("site_transition", 0) == 6, "Canonical registry must retain all three active site transitions")
	_check(status_counts.get("exterior_missing", 0) == 3, "Only the three unsupported legacy Silverhart catalogue records remain exterior_missing")
	_check(status_counts.get("legacy_unreferenced", 0) == 1, "Canonical registry must retain its one legacy exception")
	# The registry itself must reject a future regression that labels a linked physical entry as missing.
	var mutated_manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONTRACTS.MANIFEST_PATH))
	for contract_variant in mutated_manifest.get("contracts", []):
		if contract_variant is Dictionary and String(contract_variant.get("location_id", "")) == "abandoned_house":
			contract_variant["entry_status"] = "exterior_missing"
	var invalid_missing_entry_registry = CONTRACTS.new()
	var invalid_missing_entry: Dictionary = invalid_missing_entry_registry.configure(mutated_manifest)
	_check(not bool(invalid_missing_entry.get("ok", true)), "Registry must reject exterior_missing when the identity is linked and a physical primary entry exists")

	# These six locations have source-backed physical entrances and linked site/building geometry.
	# They are not exterior gaps; keep the three genuinely unsupported legacy catalogue rows separate.
	var reconciled_modes := {
		"corvin_ashgrave_barrow": "physical_site",
		"vessel_seekers_crypt": "physical_site",
		"lich_chapterhouse": "continuous_building",
		"abandoned_house": "continuous_building",
		"northwatch_keep": "physical_site",
		"ridgehold_keep": "physical_site"
	}
	for location_id_variant in reconciled_modes:
		var location_id := String(location_id_variant)
		var contract: Dictionary = registry.get_contract(location_id)
		_check(contract.get("entry_status", "") == "entry_defined", "Source-backed entrance must not be classified as exterior_missing: " + location_id)
		_check(contract.get("entry_mode", "") == reconciled_modes[location_id], "Physical site/building entry mode must match its linked geometry: " + location_id)
		_check(contract.get("link_status", "") == "linked" and contract.get("primary_entry") is Dictionary, "Reconciled location must retain its linked identity and physical entrance: " + location_id)

	var general_store := registry.get_contract("hollowmere_general_store")
	_check(general_store.get("primary_entry", {}).get("object_id", "") == "hollowmere_general_store_north_door", "General Store must retain its physical door identity")
	var store_approach: Dictionary = general_store.get("exterior_approach", {})
	var store_return: Dictionary = general_store.get("return_anchor", {})
	_check(int(store_approach.get("q", 999999)) == 0 and int(store_approach.get("r", 999999)) == 14, "General Store approach must remain at the authored north-side exterior hex")
	_check(int(store_return.get("q", 999999)) == 0 and int(store_return.get("r", 999999)) == 14, "General Store return anchor must match its north-side exterior approach")
	var barracks := registry.get_contract("silverhart_palace_barracks")
	_check(barracks.get("link_status", "") == "linked" and barracks.get("entry_status", "") == "deferred_beyond_world_map_1_0", "Barracks entry work must be deferred with the remaining Silverhart backlog")
	_check(barracks.get("primary_entry", {}).get("object_id", "") == "barracks_front_door" and barracks.get("primary_entry", {}).get("object_type", "") == "door_open", "Barracks must retain its existing physical door while its wider Silverhart work stays deferred")
	_check(int(barracks.get("transition_count", 0)) == 2 and barracks.get("stair_objects", []).size() >= 2, "Barracks loft must retain its reciprocal stair data for later work")
	var builder_house := registry.get_contract("silverhart_builder_house")
	_check(builder_house.get("link_status", "") == "linked" and builder_house.get("entry_status", "") == "deferred_beyond_world_map_1_0", "Builder's House must remain outside the active 1.0 audit")
	_check(builder_house.get("candidate_entry_objects", []).size() == 2, "Builder's House must preserve both candidate doors until its room geometry is authored")
	var legacy := registry.get_contract("hollowmere_store")
	_check(legacy.get("return_policy", "") == "not_a_live_location" and legacy.get("primary_entry") == null, "Obsolete Hollowmere store carve must not become a second playable store")
	var palace_tunnel := registry.get_contract("silverhart_palace_tunnel")
	_check(palace_tunnel.get("entry_source_location", "") == "silverhart_palace_council_chamber", "Palace tunnel must retain its discovered source surface passage")
	_check(palace_tunnel.get("link_status", "") == "site_transition" and palace_tunnel.get("entry_status", "") == "deferred_beyond_world_map_1_0", "Palace tunnel entry work must be deferred with Silverhart")
	var city_tunnel := registry.get_contract("silverhart_city_tunnel")
	_check(city_tunnel.get("entry_source_location", "") == "silverhart_general_goods", "City tunnel must retain its discovered source surface passage")
	_check(city_tunnel.get("link_status", "") == "site_transition" and city_tunnel.get("entry_status", "") == "deferred_beyond_world_map_1_0", "City tunnel entry work must be deferred with Silverhart")

	var kragmoor := registry.get_contract("kragmoor")
	_check(kragmoor.get("link_status", "") == "site_transition" and kragmoor.get("entry_status", "") == "deferred_beyond_world_map_1_0", "Kragmoor entry work must remain deferred")
	var kragmoor_location: Dictionary = locations.get_definition("kragmoor")
	_check((kragmoor_location.get("floors", []) as Array).size() == 6, "Deferred Kragmoor must retain all six authored floors")
	_check(int(kragmoor.get("transition_count", 0)) == 10, "Deferred Kragmoor must retain all ten directed transitions across five reciprocal shafts, including the quest-gated descent")
	_check((kragmoor.get("stair_objects", []) as Array).size() == 9, "Deferred Kragmoor must retain its nine physical stair objects; the final descent is quest-gated")
	var kragmoor_gate_found := false
	for gate_variant in kragmoor_location.get("quest_gates", []):
		if gate_variant is Dictionary and String(gate_variant.get("quest_id", "")) == "deepholds_infestation" and int(gate_variant.get("from_floor", 999999)) == -4 and int(gate_variant.get("to_floor", 999999)) == -5:
			kragmoor_gate_found = true
	_check(kragmoor_gate_found, "Kragmoor's final descent must remain behind the source-authored Deepholds infestation quest gate")
	for location_id in ["emberlode_mine", "thieves_cove", "silthandriel"]:
		var contract := registry.get_contract(location_id)
		_check(int(contract.get("transition_count", 0)) > 0, "Multi-floor site must retain its reciprocal floor links: " + location_id)
		_check(String(contract.get("return_policy", "")).contains("return") or String(contract.get("return_policy", "")).contains("reciprocal"), "Multi-floor site must describe a return path: " + location_id)

	if failures > 0:
		push_error("%d entry/return contract test(s) failed." % failures)
		quit(1)
		return
	print("Campaign 2 entry/return contract tests passed.")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
