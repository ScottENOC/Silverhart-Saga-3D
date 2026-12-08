extends SceneTree

const COMPOSER = preload("res://scripts/world/world_settlement_feature_composer.gd")
const HOLLOWMERE_PRESENTATION = preload("res://data/settlements/hollowmere/presentation.gd")
const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")

func _initialize() -> void:
	_test_chunk_ownership_and_route_clipping()
	_test_empty_chunk_is_valid()
	_test_hollowmere_location_uses_shared_composer()
	_test_silverhart_city_composes_all_source_props()
	_test_goblin_scout_note_composes_as_streamed_prop()
	_test_shared_explicit_footprint_boundary_is_presented_once()
	_test_corstane_source_mask_reaches_building_factory()
	_test_hallis_polygon_and_both_doors_reach_building_factory()
	_test_integration_only_fort_buildings_do_not_duplicate_exterior_shells()
	print("World settlement feature composer tests passed.")
	quit(0)

func _test_hollowmere_location_uses_shared_composer() -> void:
	var parent := Node3D.new()
	var result: Dictionary = COMPOSER.compose_location(
		parent,
		HOLLOWMERE_PRESENTATION.DEFINITION,
		HexGrid.DEFAULT_RADIUS_M
	)
	assert(bool(result.get("ok", false)), "Hollowmere authored features should compose through the shared pipeline: %s" % result)
	assert(int(result.get("buildings", 0)) == HOLLOWMERE_PRESENTATION.FEATURE_DATA.buildings.size())
	assert(int(result.get("routes", 0)) == HOLLOWMERE_PRESENTATION.FEATURE_DATA.routes.size())
	assert(int(result.get("bridges", 0)) == 1)
	assert(parent.get_node_or_null("GeneralStore") != null)
	assert(parent.get_node_or_null("Chapel") != null)
	assert(parent.get_node_or_null("NarrowRiverBridge") != null)
	assert(parent.get_node_or_null("GeneralStore/StoreSignPresentation") != null)
	assert(parent.get_node_or_null("Chapel/ChapelBellTowerPresentation") != null)
	parent.free()


func _test_silverhart_city_composes_all_source_props() -> void:
	var terrain = TERRAIN_DATA.new()
	var silverhart_entry: Dictionary = {}
	for entry in terrain.settlement_layouts:
		if String(entry.get("id", "")) == "silverhart":
			silverhart_entry = entry
			break
	assert(not silverhart_entry.is_empty(), "Silverhart canonical layout must be available to the chunk composer")
	var buildings := 0
	var props := 0
	var curtain_wall_segments := 0
	var city_wall_segments := 0
	var palace_towers := 0
	var city_towers := 0
	var gate_arches := 0
	# Cover the complete source layout, including the Warrens beyond the
	# radius-60 wall. Each feature must be owned by exactly one 24-hex chunk.
	for chunk_q in range(-4, 4):
		for chunk_r in range(-24, -17):
			var parent := Node3D.new()
			var chunk_min := Vector2i(chunk_q, chunk_r) * 24
			var result: Dictionary = COMPOSER.compose_chunk(
				parent, silverhart_entry, chunk_min, 24, HexGrid.DEFAULT_RADIUS_M
			)
			assert(bool(result.get("ok", false)), "Silverhart chunk must compose without errors: %s" % result)
			buildings += int(result.get("buildings", 0))
			props += int(result.get("props", 0))
			for child in parent.get_children():
				var node_name := String(child.name)
				if node_name.begins_with("silverhart_curtain_wall_"):
					curtain_wall_segments += 1
				elif node_name.begins_with("silverhart_city_wall_watchtower_"):
					city_towers += 1
				elif node_name.begins_with("silverhart_city_wall_"):
					city_wall_segments += 1
				elif node_name.begins_with("silverhart_watchtower_"):
					palace_towers += 1
				elif node_name == "silverhart_city_gate_arch":
					gate_arches += 1
			parent.free()
	assert(buildings == 40, "All 40 source Silverhart buildings must be presented once across streamed chunks")
	assert(props == 512, "All 512 static Silverhart props must be presented once across streamed chunks")
	assert(curtain_wall_segments == 137, "Palace curtain wall must present 137 palisade segments plus the dynamic gate")
	assert(city_wall_segments == 357, "Outer city wall must present all 357 segments around its three-cell gate")
	assert(palace_towers == 7, "Palace curtain wall must present its seven source watchtowers")
	assert(city_towers == 2, "Outer city wall must present both source gate watchtowers")
	assert(gate_arches == 1, "Outer city gate must present its source arch")


func _test_goblin_scout_note_composes_as_streamed_prop() -> void:
	var terrain = TERRAIN_DATA.new()
	var camp_entry: Dictionary = {}
	for entry in terrain.settlement_layouts:
		if String(entry.get("id", "")) == "skarn_tooth_camp":
			camp_entry = entry
			break
	assert(not camp_entry.is_empty(), "Skarn-tooth Camp canonical layout must be available to the chunk composer")
	var parent := Node3D.new()
	var result: Dictionary = COMPOSER.compose_chunk(parent, camp_entry, Vector2i(192, 0), 24, HexGrid.DEFAULT_RADIUS_M)
	assert(bool(result.get("ok", false)), "Goblin camp chunk must compose without errors: %s" % result)
	assert(int(result.get("props", 0)) == 1, "Goblin camp chunk must present its single source scout-note prop")
	var note := parent.get_node_or_null("skarn_tooth_goblin_scout_note")
	assert(note != null, "Goblin scout note must be emitted by the streamed quest-prop presenter")
	assert(note.get_node_or_null("Parchment") != null, "Goblin scout note must include its parchment surface")
	assert(note.get_node_or_null("InkLineOne") != null, "Goblin scout note must include its ink marks")
	parent.free()

func _definition() -> Dictionary:
	return {
		"id": "composer_test",
		"origin": Vector2i.ZERO,
		"definition": {
			"presentation": {
				"mode": "chunked",
				"palette": {"timber": Color(0.3, 0.18, 0.1), "field": Color(0.3, 0.4, 0.2)},
				"materials": {"props": {"timber": "timber"}, "agriculture": {"field": "field"}}
			},
			"layout": {
				"buildings": [{
					"id": "HouseA", "kind": "house", "center": Vector2i(1, 1),
					"door": Vector2i(3, 1), "half_q": 1, "half_r": 1
				}],
				"paths": [{
					"id": "CrossChunkRoad", "feature_type": "route",
					"from": Vector2i(-2, 1), "to": Vector2i(6, 1), "width": 2.0
				}],
				"bridges": [],
				"fields": [{
					"id": "FieldA", "feature_type": "field",
					"corners": [Vector2i(0, 0), Vector2i(2, 0), Vector2i(2, 2)],
					"material": "field"
				}],
				"props": [{
					"id": "HouseSign", "feature_type": "landmark_props",
					"parent_node": "HouseA",
					"parts": [{
						"name": "SignBoard", "type": "box",
						"size": Vector3(1.0, 0.5, 0.1),
						"position": Vector3(0, 2, -1),
						"material": "timber"
					}]
				}]
			}
		}
	}

func _test_chunk_ownership_and_route_clipping() -> void:
	var entry := _definition()
	var first_chunk := Node3D.new()
	var first_result := COMPOSER.compose_chunk(first_chunk, entry, Vector2i.ZERO, 4)
	assert(bool(first_result.get("ok", false)), "First chunk should compose: %s" % first_result)
	assert(first_chunk.get_node_or_null("HouseA") != null, "Building anchor belongs to first chunk")
	assert(first_chunk.get_node_or_null("HouseA/HouseSign/SignBoard") != null, "Building-attached prop should follow its parent building")
	assert(first_chunk.get_node_or_null("FieldA") != null, "Field centroid belongs to first chunk")
	var first_routes := first_chunk.find_children("*", "MeshInstance3D", true, false).filter(func(node): return String(node.name).begins_with("CrossChunkRoad_chunk_"))
	assert(first_routes.size() == 1, "Only the route segment owned by this chunk should be emitted")
	var route_source: Dictionary = entry["definition"]["layout"]["paths"][0]
	var first_fragments: Array = COMPOSER._route_fragments_for_chunk(route_source, Vector2i.ZERO, Vector2i.ZERO, 4)
	assert(first_fragments.size() == 1 and first_fragments[0].get("points", []).back() == Vector2i(4, 1), "First chunk must carry the boundary-crossing segment to the shared endpoint")
	first_chunk.free()

	var second_chunk := Node3D.new()
	var second_result := COMPOSER.compose_chunk(second_chunk, entry, Vector2i(4, 0), 4)
	assert(bool(second_result.get("ok", false)), "Second chunk should compose: %s" % second_result)
	assert(second_chunk.get_node_or_null("HouseA") == null, "Building must not be duplicated in adjacent chunk")
	assert(second_chunk.get_node_or_null("FieldA") == null, "Field must not be duplicated in adjacent chunk")
	var second_routes := second_chunk.find_children("*", "MeshInstance3D", true, false).filter(func(node): return String(node.name).begins_with("CrossChunkRoad_chunk_"))
	assert(second_routes.size() == 1, "Adjacent chunk should receive only its own clipped route segment")
	var second_fragments: Array = COMPOSER._route_fragments_for_chunk(route_source, Vector2i.ZERO, Vector2i(4, 0), 4)
	assert(second_fragments.size() == 1 and second_fragments[0].get("points", []).front() == Vector2i(4, 1), "Adjacent chunk must start at the same boundary endpoint")
	second_chunk.free()

func _test_empty_chunk_is_valid() -> void:
	var parent := Node3D.new()
	var entry := _definition()
	var result := COMPOSER.compose_chunk(parent, entry, Vector2i(40, 40), 4)
	assert(bool(result.get("ok", false)), "A chunk with no settlement features should be a valid empty composition")
	assert(parent.get_child_count() == 0, "Empty chunks should not receive stray presentation nodes")
	parent.free()

func _test_shared_explicit_footprint_boundary_is_presented_once() -> void:
	var entry := {
		"id": "shared_wall_test",
		"origin": Vector2i.ZERO,
		"definition": {
			"presentation": {"mode": "chunked"},
			"layout": {
				"buildings": [
					{
						"id": "BuildingA", "archetype": "manor", "center": {"q": 0, "r": 0},
						"footprint_geometry": {
							"mode": "explicit_axial_mask",
							"floor_hexes": [{"q": 0, "r": 0}],
							"wall_hexes": [{"q": 1, "r": 0}]
						}
					},
					{
						"id": "BuildingB", "archetype": "manor", "center": {"q": 1, "r": 0},
						"footprint_geometry": {
							"mode": "explicit_axial_mask",
							"floor_hexes": [{"q": 1, "r": 0}],
							"wall_hexes": [{"q": 0, "r": 0}]
						}
					}
				],
				"paths": [], "bridges": [], "fields": [], "props": []
			}
		}
	}
	var parent := Node3D.new()
	var result: Dictionary = COMPOSER.compose_chunk(parent, entry, Vector2i.ZERO, 8)
	assert(bool(result.get("ok", false)), "Adjacent explicit building masks should compose: %s" % result)
	var shared_nodes := parent.find_children("FootprintSharedWall_*", "MeshInstance3D", true, false)
	var shared_faces := shared_nodes.filter(func(node: Node): return not String(node.name).ends_with("_Top") and not String(node.name).ends_with("_Base"))
	assert(shared_faces.size() == 1, "An adjoining floor/wall pair must produce exactly one shared wall face")
	assert(parent.find_children("FootprintWall_*", "MeshInstance3D", true, false).is_empty(), "The occupied perimeter wall cells must not also render as separate walls")
	parent.free()


func _test_integration_only_fort_buildings_do_not_duplicate_exterior_shells() -> void:
	var terrain = TERRAIN_DATA.new()
	for site_id in ["northwatch_keep_site", "ridgehold_keep_site"]:
		var site_entry: Dictionary = {}
		for entry in terrain.settlement_layouts:
			if String(entry.get("id", "")) == site_id:
				site_entry = entry
				break
		assert(not site_entry.is_empty(), site_id + " must be available to the chunk composer")
		var site_buildings: Array = site_entry.get("definition", {}).get("layout", {}).get("buildings", [])
		assert(site_buildings.size() == 1, site_id + " should expose exactly one integration-only keep identity")
		var centre_data: Dictionary = site_buildings[0].get("center", {})
		var centre := Vector2i(int(centre_data.get("q", 0)), int(centre_data.get("r", 0)))
		var parent := Node3D.new()
		var result: Dictionary = COMPOSER.compose_chunk(
			parent, site_entry, centre - Vector2i(12, 12), 24, HexGrid.DEFAULT_RADIUS_M
		)
		assert(bool(result.get("ok", false)), site_id + " should compose without a duplicate shell: %s" % result)
		assert(int(result.get("buildings", 0)) == 0, site_id + " should not render a second building shell over the source-authored fort terrain geometry")
		assert(parent.get_child_count() == 0, site_id + " should leave existing fort terrain presentation ownership unchanged")
		parent.free()


func _test_hallis_polygon_and_both_doors_reach_building_factory() -> void:
	var terrain = TERRAIN_DATA.new()
	var silverhart_entry: Dictionary = {}
	for entry in terrain.settlement_layouts:
		if String(entry.get("id", "")) == "silverhart":
			silverhart_entry = entry
			break
	assert(not silverhart_entry.is_empty(), "Silverhart canonical layout must be available")
	var hallis: Dictionary = {}
	for building_variant in silverhart_entry.get("definition", {}).get("layout", {}).get("buildings", []):
		if building_variant is Dictionary and String(building_variant.get("id", "")) == "silverhart_builder_house":
			hallis = building_variant
			break
	assert(not hallis.is_empty(), "Hallis's house must be in the canonical Silverhart building layout")
	var centre := Vector2i(int(hallis.get("center", {}).get("q", 0)), int(hallis.get("center", {}).get("r", 0)))
	var parent := Node3D.new()
	var result: Dictionary = COMPOSER.compose_chunk(
		parent,
		silverhart_entry,
		centre - Vector2i(8, 8),
		16,
		HexGrid.DEFAULT_RADIUS_M
	)
	assert(bool(result.get("ok", false)), "Hallis's polygon should compose through the shared building pipeline: %s" % result)
	var building := parent.get_node_or_null("silverhart_builder_house")
	assert(building != null, "Hallis's house should be owned by its centre chunk")
	assert(building.find_children("FootprintFloor_*", "MeshInstance3D", true, false).size() == 40, "All 40 source-authored Hallis floor cells must reach presentation")
	assert(building.find_children("FootprintWall_*", "MeshInstance3D", true, false).size() > 0, "Hallis's perimeter must be generated from its explicit polygon wall mask")
	assert(building.find_child("FootprintDoorFrame", true, false) != null, "Hallis's west entrance must be presented")
	assert(building.find_child("FootprintDoor_1Frame", true, false) != null, "Hallis's south entrance must also be presented")
	assert(building.find_child("NorthWall_Plaster", true, false) == null, "Hallis's house must not fall back to the rectangular manor shell")
	parent.free()


func _test_corstane_source_mask_reaches_building_factory() -> void:
	var terrain = TERRAIN_DATA.new()
	var silverhart_entry: Dictionary = {}
	for entry in terrain.settlement_layouts:
		if String(entry.get("id", "")) == "silverhart":
			silverhart_entry = entry
			break
	assert(not silverhart_entry.is_empty(), "Silverhart canonical layout must be available")
	var corstane: Dictionary = {}
	for building_variant in silverhart_entry.get("definition", {}).get("layout", {}).get("buildings", []):
		if building_variant is Dictionary and String(building_variant.get("id", "")) == "silverhart_corstane_manor":
			corstane = building_variant
			break
	assert(not corstane.is_empty(), "Corstane Manor must be in the canonical Silverhart building layout")
	var centre := Vector2i(int(corstane.get("center", {}).get("q", 0)), int(corstane.get("center", {}).get("r", 0)))
	var parent := Node3D.new()
	var result: Dictionary = COMPOSER.compose_chunk(
		parent,
		silverhart_entry,
		centre - Vector2i(8, 8),
		16,
		HexGrid.DEFAULT_RADIUS_M
	)
	assert(bool(result.get("ok", false)), "Corstane's source footprint should compose through the shared building pipeline: %s" % result)
	var manor := parent.get_node_or_null("silverhart_corstane_manor")
	assert(manor != null, "Corstane Manor should be owned by its centre chunk")
	assert(manor.find_children("FootprintFloor_*", "MeshInstance3D", true, false).size() == 31, "All 31 source-authored Corstane floor cells must reach presentation")
	assert(manor.find_children("FootprintWall_*", "MeshInstance3D", true, false).size() > 0, "Corstane perimeter walls must be generated from its explicit wall mask")
	assert(manor.find_child("FootprintDoorFrame", true, false) != null, "Corstane's source entrance must be presented")
	assert(manor.find_child("NorthWall_Plaster", true, false) == null, "Corstane must not fall back to the rectangular manor shell")
	parent.free()
