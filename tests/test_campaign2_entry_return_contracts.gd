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
	_check(single_floor_counts.get("linked", 0) == 50, "Fifty linked single-floor interiors must retain their explicit physical-entry classification")
	_check(single_floor_counts.get("exterior_missing", 0) == 9, "Nine single-floor sites must remain visible as missing exterior geometry")
	_check(single_floor_counts.get("geometry_incomplete", 0) == 2, "Two single-floor sites must remain visible as incomplete room geometry")
	_check(single_floor_counts.get("legacy_unreferenced", 0) == 1, "One obsolete source carve must remain a documented non-playable exception")

	var general_store := registry.get_contract("hollowmere_general_store")
	_check(general_store.get("primary_entry", {}).get("object_id", "") == "hollowmere_general_store_north_door", "General Store must retain its physical door identity")
	_check(general_store.get("exterior_approach", {}) == {"q": 0, "r": 14}, "General Store return/approach anchor must remain outside its north threshold")
	var barracks := registry.get_contract("silverhart_palace_barracks")
	_check(barracks.get("primary_entry", {}).get("object_id", "") == "silverhart_barracks_front_door", "Barracks must have a physical front door at its existing exterior threshold")
	_check(barracks.get("primary_entry", {}).get("object_type", "") == "door_open", "Barracks front door should preserve the source-open state")
	_check(int(barracks.get("transition_count", 0)) == 2 and barracks.get("stair_objects", []).size() == 2, "Barracks loft must have reciprocal physical stairs on both floors")
	_check(barracks.get("exterior_approach", {}) == {"q": 17, "r": -494}, "Barracks return path must lead to the west-side exterior approach")
	var builder_house := registry.get_contract("silverhart_builder_house")
	_check(builder_house.get("candidate_entry_objects", []).size() == 2, "Builder's House must preserve both candidate doors until its room geometry is authored")
	var legacy := registry.get_contract("hollowmere_store")
	_check(legacy.get("return_policy", "") == "not_a_live_location" and legacy.get("primary_entry") == null, "Obsolete Hollowmere store carve must not become a second playable store")
	var palace_tunnel := registry.get_contract("silverhart_palace_tunnel")
	_check(palace_tunnel.get("entry_source_location", "") == "silverhart_palace_council_chamber", "Palace tunnel must return through the discovered source surface passage")
	var city_tunnel := registry.get_contract("silverhart_city_tunnel")
	_check(city_tunnel.get("entry_source_location", "") == "silverhart_general_goods", "City tunnel must return through the discovered source surface passage")

	for location_id in ["kragmoor", "emberlode_mine", "thieves_cove", "silthandriel"]:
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
