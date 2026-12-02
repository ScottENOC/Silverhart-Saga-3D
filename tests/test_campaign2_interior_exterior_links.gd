extends SceneTree

const REGISTRY = preload("res://scripts/world/campaign2_interior_exterior_link_registry.gd")
const LOCATION_REGISTRY = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const SETTLEMENT_LAYOUTS_PATH := "res://data/world/campaign2_settlement_layouts.json"
const HOLLOWMERE_BUILDINGS_PATH := "res://data/settlements/hollowmere/buildings.gd"
const LINK_MANIFEST_PATH := "res://data/world/campaign2_interior_exterior_links.json"
const HOLLOW_TANKARD_LAYOUT = preload("res://data/settlements/hollowmere/interiors/hollow_tankard_layout.gd")
const HOLLOWMERE_BUILDINGS = preload("res://data/settlements/hollowmere/buildings.gd")
const FLOOR_BUILDER = preload("res://scripts/world/campaign2_multistory_floor_map_builder.gd")
const DUNGEON_SITE_INTEGRATOR = preload("res://scripts/world/campaign2_dungeon_site_integrator.gd")

var failures: int = 0

func _initialize() -> void:
	var registry = REGISTRY.new()
	_check(registry.validation_errors.is_empty(), "Authored interior/exterior identity links must validate")
	var locations = LOCATION_REGISTRY.new()
	_check(locations.validation_errors.is_empty(), "Source interior locations must validate")
	_check(registry.location_ids() == locations.location_ids(), "Every interior location must have exactly one explicit reconciliation record")
	_check(registry.location_ids().size() == 71, "All 71 current interior locations must be classified")

	var settlement_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTLEMENT_LAYOUTS_PATH))
	_check(settlement_data is Dictionary, "Canonical settlement layout manifest must parse")
	var settlement_building_ids: Dictionary = {}
	if settlement_data is Dictionary:
		for settlement in settlement_data.get("settlements", []):
			for building in settlement.get("buildings", []):
				settlement_building_ids[String(building.get("id", ""))] = building
	var hollowmere_building_centres := {
		"chapel": Vector2i(-14, 0),
		"general_store": Vector2i(0, 18),
		"elder_house": Vector2i(0, -12),
		"mira_house": Vector2i(12, 9),
		"oskar_house": Vector2i(-6, 9),
		"hollowmere_guild_den": Vector2i(-12, -8)
	}
	var hollowmere_source := FileAccess.get_file_as_string(HOLLOWMERE_BUILDINGS_PATH)

	var all_building_ids: Dictionary = {}
	for location_id in registry.location_ids():
		var link: Dictionary = registry.get_link(location_id)
		for building_id_variant in link.get("building_ids", []):
			var building_id := String(building_id_variant)
			_check(not all_building_ids.has(building_id), "An exterior building may only be owned by one interior location: " + building_id)
			all_building_ids[building_id] = location_id
			if String(link.get("integration_kind", "")) == "dungeon_site":
				_check(building_id == location_id + "_site", "Dungeon site must use one stable site identity rather than one building per room: " + location_id)
			elif String(link.get("status", "")) == "site_transition" and String(link.get("transition_policy", "")) == "physical_surface_entrance_streamed_deep_floors":
				var expected_site_building_id := "kragmoor_gate_hall" if location_id == "kragmoor" else ("thieves_cove_entrance" if location_id == "thieves_cove" else "emberlode_mine_entrance")
				_check(building_id == expected_site_building_id, "Streamed cave site must retain its explicit stable entrance building ID: " + location_id)
			elif settlement_building_ids.has(building_id):
				_check(true, "Settlement catalogue ID resolves: " + building_id)
			elif building_id == HOLLOW_TANKARD_LAYOUT.BUILDING_ID:
				_check(true, "Bespoke Hollow Tankard building ID resolves to its authored shell layout")
			else:
				_check(hollowmere_source.contains('"id": "' + building_id + '"'), "Hollowmere building ID must resolve to its authored building definition: " + building_id)
		for room_link_variant in link.get("room_links", []):
			var room_link: Dictionary = room_link_variant
			var floor_definition := locations.get_floor_definition(location_id, int(room_link.get("floor", 999999)))
			var room_found := false
			var room_centre := Vector2i.ZERO
			for room in floor_definition.get("rooms", []):
				if String(room.get("id", "")) == String(room_link.get("room_id", "")):
					room_found = true
					var centre: Dictionary = room.get("center", {})
					room_centre = Vector2i(int(centre.get("q", 0)), int(centre.get("r", 0)))
					break
			_check(room_found, "Room link must resolve to a source-authored room: %s/%s" % [location_id, room_link.get("room_id", "")])
			var building_id := String(room_link.get("building_id", ""))
			if settlement_building_ids.has(building_id):
				var exterior_centre: Dictionary = settlement_building_ids[building_id].get("center", {})
				var expected_offset: Dictionary = room_link.get("origin_offset", {"q": 0, "r": 0})
				_check(room_centre - Vector2i(int(exterior_centre.get("q", 0)), int(exterior_centre.get("r", 0))) == Vector2i(int(expected_offset.get("q", 0)), int(expected_offset.get("r", 0))), "Stable-ID room join must retain its explicit authored origin offset: %s/%s" % [location_id, building_id])
			elif hollowmere_building_centres.has(building_id):
				_check(room_centre == hollowmere_building_centres[building_id], "Hollowmere stable-ID room join must retain its authored centre alignment: %s/%s" % [location_id, building_id])
			elif building_id == HOLLOW_TANKARD_LAYOUT.BUILDING_ID:
				_check(room_centre == Vector2i.ZERO, "Hollow Tankard interior room must retain its source origin")
				_check(HOLLOW_TANKARD_LAYOUT.DOOR_HEX == Vector2i(0, 4), "Hollow Tankard exterior identity must retain its source front-door threshold")

	var palace := registry.get_link("silverhart_palace")
	_check(palace.get("building_ids", []).has("silverhart_grand_hall"), "Palace grand hall must link by stable ID")
	_check(palace.get("building_ids", []).has("silverhart_queens_bedroom"), "Palace queen's chambers must link to their own exterior building ID")
	_check(palace.get("room_links", []).size() == 3, "Palace floor rooms must each have an explicit building join")
	var guild := registry.get_link("silverhart_thieves_guild")
	_check(guild.get("building_ids", []).has("silverhart_thieves_guild") and guild.get("building_ids", []).has("silverhart_thieves_guild_vault"), "Guild and hidden vault must retain separate stable exterior IDs")
	_check(guild.get("room_links", []).size() == 2, "Guild and vault rooms must each have an explicit building join")
	_check(registry.get_link("emberlode_mine").get("building_ids", []).has("emberlode_mine_entrance"), "Mine floors must remain linked to the physical surface entrance building")
	var corstane_link := registry.get_link("silverhart_corstane_manor")
	var corstane_floor := locations.get_floor_definition("silverhart_corstane_manor", 0)
	_check(corstane_link.get("status", "") == "linked", "Corstane must be fully linked now that its source-authored axial footprint is restored")
	_check(corstane_link.get("building_ids", []).has("silverhart_corstane_manor"), "Corstane interior must retain its exact exterior building identity")
	_check(corstane_floor.get("rooms", []).is_empty() and corstane_floor.get("floor_hexes", []).size() == 31 and corstane_floor.get("wall_hexes", []).size() == 24, "Corstane's roomless interior must retain its complete explicit floor and wall masks")
	var corstane_footprint_link: Dictionary = corstane_link.get("footprint_link", {})
	_check(corstane_footprint_link.get("building_id", "") == "silverhart_corstane_manor" and corstane_footprint_link.get("geometry_kind", "") == "explicit_axial_mask", "Corstane's explicit-mask join must identify its exact building and geometry kind")
	var corvane_link := registry.get_link("silverhart_corvane_embassy")
	_check(corvane_link.get("status", "") == "linked", "Corvane must resolve by its explicit source building ID despite the authored one-hex room offset")
	var corvane_offset: Dictionary = corvane_link.get("room_links", [])[0].get("origin_offset", {})
	_check(int(corvane_offset.get("q", 999)) == 0 and int(corvane_offset.get("r", 999)) == -1, "Corvane must retain its explicit source-authored room offset")
	var builder_link := registry.get_link("silverhart_builder_house")
	var builder_floor := locations.get_floor_definition("silverhart_builder_house", 0)
	_check(builder_link.get("status", "") == "linked", "Hallis's source polygon and exterior building identity must now be fully linked")
	_check(builder_link.get("building_ids", []).has("silverhart_builder_house"), "Hallis's interior must retain its exact exterior building identity")
	_check(builder_floor.get("floor_hexes", []).size() == 40 and builder_floor.get("wall_hexes", []).size() == 28, "Hallis's linked interior must retain its full polygon floor and wall masks")
	var builder_footprint_link: Dictionary = builder_link.get("footprint_link", {})
	_check(builder_footprint_link.get("building_id", "") == "silverhart_builder_house" and builder_footprint_link.get("geometry_kind", "") == "explicit_axial_mask", "Hallis's explicit-mask join must identify its exact building and geometry kind")
	var builder_offset: Dictionary = builder_link.get("anchor_offset", {})
	_check(int(builder_offset.get("q", 999)) == 0 and int(builder_offset.get("r", 999)) == -1, "Builder's House must retain its authored location anchor offset")

	var outlying_expected := {
		"silverhart_outlying_house_1": {"center": Vector2i(23, -546), "door": Vector2i(23, -544), "door_id": "silverhart_outlying_house_1_south_door"},
		"silverhart_outlying_house_2": {"center": Vector2i(48, -546), "door": Vector2i(48, -544), "door_id": "silverhart_outlying_house_2_south_door"},
		"silverhart_outlying_house_3": {"center": Vector2i(-32, -476), "door": Vector2i(-30, -476), "door_id": "silverhart_outlying_house_3_east_door"}
	}
	for outlying_id_variant in outlying_expected:
		var outlying_id := String(outlying_id_variant)
		var expected: Dictionary = outlying_expected[outlying_id]
		var outlying_link := registry.get_link(outlying_id)
		var outlying_location := locations.get_definition(outlying_id)
		var outlying_building: Dictionary = settlement_building_ids.get(outlying_id, {})
		var outlying_center: Dictionary = outlying_building.get("center", {})
		var outlying_door: Dictionary = outlying_building.get("door", {})
		_check(outlying_link.get("status", "") == "linked" and outlying_link.get("building_ids", []).has(outlying_id), "Outlying residence must have an explicit stable-ID exterior link: " + outlying_id)
		_check(Vector2i(int(outlying_center.get("q", 999999)), int(outlying_center.get("r", 999999))) == expected.center, "Outlying house exterior centre must match the source-authored Hex-crpg coordinate: " + outlying_id)
		_check(Vector2i(int(outlying_door.get("q", 999999)), int(outlying_door.get("r", 999999))) == expected.door, "Outlying house exterior door must match its source-authored threshold: " + outlying_id)
		var outlying_room: Dictionary = outlying_location.get("floors", [])[0].get("rooms", [])[0]
		var outlying_room_center: Dictionary = outlying_room.get("center", {})
		_check(Vector2i(int(outlying_room_center.get("q", 999999)), int(outlying_room_center.get("r", 999999))) == expected.center, "Outlying house interior and exterior must share the source-authored centre: " + outlying_id)
	var guild_den_link := registry.get_link("hollowmere_guild_den")
	_check(guild_den_link.get("status", "") == "linked" and guild_den_link.get("building_ids", []).has("hollowmere_guild_den"), "Hollowmere Guild Den must have a source-matched physical exterior identity")
	var guild_exterior: Dictionary = {}
	for building in HOLLOWMERE_BUILDINGS.BUILDINGS:
		if String(building.get("id", "")) == "hollowmere_guild_den":
			guild_exterior = building
			break
	_check(guild_exterior.get("center", Vector2i.ZERO) == Vector2i(-12, -8), "Guild Den exterior must preserve the original room centre")
	_check(guild_exterior.get("door", Vector2i.ZERO) == Vector2i(-12, -6), "Guild Den exterior threshold must match its source-authored south door")
	var guild_floor := locations.get_floor_definition("hollowmere_guild_den", 0)
	var guild_door_found := false
	for tile_object in guild_floor.get("tile_objects", []):
		if String(tile_object.get("id", "")) == "hollowmere_guild_den_door":
			guild_door_found = Vector2i(int(tile_object.get("position", {}).get("q", 0)), int(tile_object.get("position", {}).get("r", 0))) == guild_exterior.get("door", Vector2i.ZERO)
			break
	_check(guild_door_found, "Guild Den exterior door must coincide with the source-authored interior threshold")
	var tankard_link := registry.get_link("hollowmere_tavern")
	_check(tankard_link.get("status", "") == "linked" and tankard_link.get("building_ids", []).has(HOLLOW_TANKARD_LAYOUT.BUILDING_ID), "Hollow Tankard must resolve through its bespoke authored exterior identity")
	_check(tankard_link.get("room_links", []).size() == 1, "Hollow Tankard ground-floor room must have one explicit stable-ID join")
	_check(registry.get_link("hollowmere_store").get("status", "") == "legacy_unreferenced", "Obsolete Hollowmere store carve must not be mistaken for an active building interior")
	_check(registry.get_link("hollowmere_tavern").get("status", "") == "linked", "Hollow Tankard must not remain classified as missing exterior")
	_check(registry.get_link("silverhart_palace_tunnel").get("transition_policy", "") == "named_secret_tunnel_network_exception", "Secret tunnel network must remain an explicit special-case exception")
	_check(registry.get_link("northwatch_keep").get("transition_policy", "") == "physical_continuous_world" and registry.get_link("ridgehold_keep").get("transition_policy", "") == "physical_continuous_world", "Fort keeps must remain ordinary continuous-world buildings")
	_check(REGISTRY.VALID_TRANSITION_POLICIES.has("physical_entrance_streamed_dungeon_scene"), "Explicit streamed dungeon-scene transition must remain available for exceptional complex underground sites")
	for location_id in ["kragmoor", "emberlode_mine", "thieves_cove"]:
		_check(registry.get_link(location_id).get("transition_policy", "") == "physical_surface_entrance_streamed_deep_floors", "Deep cave sites may retain streamed lower floors: " + location_id)

	var invalid := registry.configure({
		"schema_version": 1,
		"coordinate_system": "campaign2_local_axial_qr",
		"links": [
			{"location_id": "duplicate", "integration_kind": "building", "status": "linked", "building_ids": ["same"], "room_links": [], "transition_policy": "physical_continuous_world"},
			{"location_id": "duplicate", "integration_kind": "building", "status": "linked", "building_ids": ["other"], "room_links": [], "transition_policy": "physical_continuous_world"}
		]
	})
	_check(not bool(invalid.get("ok", true)), "Registry must reject duplicate interior location IDs")
	var teleport_building := registry.configure({
		"schema_version": 1,
		"coordinate_system": "campaign2_local_axial_qr",
		"links": [
			{"location_id": "ordinary_house", "integration_kind": "building", "status": "linked", "building_ids": ["ordinary_house"], "room_links": [], "transition_policy": "physical_entrance_streamed_dungeon_scene"}
		]
	})
	_check(not bool(teleport_building.get("ok", true)), "Ordinary buildings must reject streamed dungeon-scene/teleport transitions")
	var exceptional_dungeon := registry.configure({
		"schema_version": 1,
		"coordinate_system": "campaign2_local_axial_qr",
		"links": [
			{"location_id": "complex_crypt", "integration_kind": "dungeon_site", "status": "site_transition", "building_ids": [], "room_links": [], "transition_policy": "physical_entrance_streamed_dungeon_scene"}
		]
	})
	_check(bool(exceptional_dungeon.get("ok", false)), "A complex underground dungeon may explicitly use a physical entrance and streamed dungeon-scene transition")
	var authored_registry = REGISTRY.new()
	var barrow_site_link := authored_registry.get_link("corvin_ashgrave_barrow")
	var crypt_site_link := authored_registry.get_link("vessel_seekers_crypt")
	_check(barrow_site_link.get("status", "") == "linked" and barrow_site_link.get("building_ids", []).size() == 1, "Corvin's Barrow must resolve to one continuous site identity")
	_check(barrow_site_link.get("room_links", []).size() == 2 and barrow_site_link.get("entrance_door_id", "") == "barrow_entrance_door", "Barrow rooms must share one site identity and preserve the cave-mouth entrance")
	_check(crypt_site_link.get("status", "") == "linked" and crypt_site_link.get("building_ids", []).size() == 1, "Vessel-Seeker's Crypt must resolve to one continuous site identity")
	_check(crypt_site_link.get("room_links", []).size() == 3 and crypt_site_link.get("entrance_door_id", "") == "crypt_entrance_door", "Crypt rooms must share one site identity and preserve the cave-mouth entrance")
	_check(barrow_site_link.get("transition_policy", "") == "physical_entrance_continuous_single_floor" and crypt_site_link.get("transition_policy", "") == "physical_entrance_continuous_single_floor", "Both single-floor crypt sites must remain continuous from their physical entrances")

	# The source regional terrain already owns these room/corridor cells. Register
	# stable site/door state against those cells without generating another floor.
	var site_simulation := WorldSimulation.new()
	var site_floor_maps: Dictionary = {}
	for site_id in ["corvin_ashgrave_barrow", "vessel_seekers_crypt"]:
		var site_location := locations.get_definition(site_id)
		var site_floor: Dictionary = FLOOR_BUILDER.build_floor_map(site_location, 0)
		_check(bool(site_floor.get("ok", false)), "Continuous dungeon site floor must build: " + site_id)
		var site_map: HexMapData = site_floor.get("map_data") as HexMapData
		_check(site_map != null, "Continuous dungeon site floor must expose its authored map: " + site_id)
		site_floor_maps[site_id] = site_map
		for hex_variant in site_map.cells.keys():
			var hex: Vector2i = hex_variant
			if hex.x >= 48:
				continue
			var cell: Dictionary = site_map.cells[hex]
			site_simulation.map_data.add_cell(hex, float(cell.get("elevation", 0.0)), bool(cell.get("walkable", false)), String(cell.get("terrain_id", "cave_floor")))
	var first_site_pass: Dictionary = DUNGEON_SITE_INTEGRATOR.integrate_loaded_cells(site_simulation)
	_check(bool(first_site_pass.get("ok", false)), "Loaded crypt cells must register against existing regional terrain")
	_check(site_simulation.building_registry.definitions.has("vessel_seekers_crypt_site"), "Crypt must register its one stable site building identity")
	_check(not site_simulation.building_registry.definitions.has("corvin_ashgrave_barrow_site"), "Barrow identity must wait for its physical entrance cell to stream in")
	for site_map_variant in site_floor_maps.values():
		var later_site_map: HexMapData = site_map_variant
		for later_hex_variant in later_site_map.cells.keys():
			var later_hex: Vector2i = later_hex_variant
			if later_hex.x < 48 or site_simulation.map_data.has_cell(later_hex):
				continue
			var later_cell: Dictionary = later_site_map.cells[later_hex]
			site_simulation.map_data.add_cell(later_hex, float(later_cell.get("elevation", 0.0)), bool(later_cell.get("walkable", false)), String(later_cell.get("terrain_id", "cave_floor")))
	var second_site_pass: Dictionary = DUNGEON_SITE_INTEGRATOR.integrate_loaded_cells(site_simulation)
	_check(bool(second_site_pass.get("ok", false)), "Barrow and crypt door registrations must complete as further cells stream in")
	_check(site_simulation.building_registry.definitions.has("corvin_ashgrave_barrow_site"), "Barrow must register one stable site identity once its cave mouth is loaded")
	for door_id in ["barrow_entrance_door", "lich_sanctum_door", "crypt_entrance_door", "crypt_entrance_east_opening", "crypt_ossuary_door", "crypt_ossuary_east_opening", "crypt_ritual_door"]:
		_check(site_simulation.building_registry.get_door(door_id) != null, "Every source-authored dungeon opening must register as a shared door: " + door_id)
	for door_id in ["barrow_entrance_door", "lich_sanctum_door"]:
		var barrow_door: BuildingDoorState = site_simulation.building_registry.get_door(door_id)
		_check(barrow_door != null and barrow_door.building_id == "corvin_ashgrave_barrow_site", "Every Barrow opening must belong to the one stable Barrow site identity: " + door_id)
	for door_id in ["crypt_entrance_door", "crypt_entrance_east_opening", "crypt_ossuary_door", "crypt_ossuary_east_opening", "crypt_ritual_door"]:
		var crypt_door: BuildingDoorState = site_simulation.building_registry.get_door(door_id)
		_check(crypt_door != null and crypt_door.building_id == "vessel_seekers_crypt_site", "Every Crypt opening must belong to the one stable Crypt site identity: " + door_id)
	_check(site_simulation.building_registry.get_door("barrow_entrance_door").hex == Vector2i(60, -160), "Barrow physical entrance must retain its authored cave-mouth hex")
	_check(site_simulation.building_registry.get_door("crypt_entrance_door").hex == Vector2i(29, -154), "Crypt physical entrance must retain its authored cave-mouth hex")
	_check(site_simulation.building_registry.set_door_open("crypt_entrance_door", false), "Crypt entrance state must be authoritative")
	_check(not site_simulation.map_data.is_walkable(Vector2i(29, -154)), "Closing the crypt entrance must block the existing regional terrain cell")
	_check(site_simulation.building_registry.set_door_open("crypt_entrance_door", true), "Crypt entrance must reopen through the shared door registry")
	_check(site_simulation.map_data.is_walkable(Vector2i(29, -154)), "Reopening the crypt entrance must restore its authored walkability")

	if failures > 0:
		push_error("%d interior/exterior identity test(s) failed." % failures)
		quit(1)
		return
	print("Campaign 2 interior/exterior identity tests passed.")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
