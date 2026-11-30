extends SceneTree

const HOMESTEAD = preload("res://data/settlements/hollowmere/player_homestead.gd")
const FEATURES = preload("res://data/world/regions/silverhart_heartland/features.gd")

var failures := 0

func _initialize() -> void:
	_check(HOMESTEAD.PLOT == Vector2i(13, 27), "Player plot must retain source crossroads + (5,3)")
	_check(FEATURES.PLAYER_COTTAGE_PLOT == HOMESTEAD.PLOT, "Terrain marker and homestead definition must share one plot anchor")
	_check(HOMESTEAD.BUILDER_POSITION == Vector2i(11, 27), "Builder NPC must retain its source-relative placement")
	_check(HOMESTEAD.APPROACH_PATH.size() == 8, "Approach must preserve five eastbound and three northbound path cells")
	_check(HOMESTEAD.APPROACH_PATH[0] == Vector2i(9, 24) and HOMESTEAD.APPROACH_PATH[-1] == HOMESTEAD.PLOT, "Approach endpoints must match source layout")

	var base: Dictionary = HOMESTEAD.COTTAGE_STATES.base
	var upgraded: Dictionary = HOMESTEAD.COTTAGE_STATES.upgraded
	_check(base.building_id == upgraded.building_id, "Cottage upgrade must retain the same stable building identity")
	_check(base.centre == upgraded.centre, "Cottage upgrade must preserve the original plot centre")
	_check(base.half_q == 2 and base.half_r == 2, "Base cottage must retain source 2x2 carve dimensions")
	_check(upgraded.half_q == 3 and upgraded.half_r == 3, "Upgraded cottage must retain source 3x3 carve dimensions")
	_check(base.door == Vector2i(13, 29), "Base cottage door must retain source +2 south threshold")
	_check(base.exterior_approach == Vector2i(13, 30) and base.return_anchor == base.exterior_approach, "Base cottage must return to the adjacent exterior approach without teleporting")
	_check(upgraded.door == Vector2i(13, 30), "Upgraded cottage door must move to source +3 south threshold")
	_check(upgraded.exterior_approach == Vector2i(13, 31) and upgraded.return_anchor == upgraded.exterior_approach, "Upgraded cottage must move its physical return anchor with the door")
	_check(base.fixture_anchors.size() == 3, "Base cottage must include bed, fireplace and storage")
	_check(upgraded.fixture_anchors.size() == 5, "Upgrade must add table and bench while preserving core facilities")

	var fixture_ids: Dictionary = {}
	for fixture in upgraded.fixture_anchors:
		_check(not fixture_ids.has(fixture.id), "Upgraded fixture IDs must be unique: " + fixture.id)
		fixture_ids[fixture.id] = true
	_check(fixture_ids.has("player_cottage_storage"), "Upgrade must preserve the home storage fixture")
	_check(fixture_ids.has("player_cottage_fireplace"), "Upgrade must preserve the heat fixture")
	_check(fixture_ids.has("player_cottage_bed"), "Upgrade must preserve the rest fixture")

	var fences := HOMESTEAD.fence_segments()
	_check(fences.size() == 16, "Source field boundary must produce sixteen fenceable perimeter hexes")
	var fence_ids: Dictionary = {}
	var fence_positions: Dictionary = {}
	for fence in fences:
		_check(not fence_ids.has(fence.id), "Fence segment IDs must be unique")
		_check(not fence_positions.has(fence.position), "Fence perimeter must not duplicate a hex")
		fence_ids[fence.id] = true
		fence_positions[fence.position] = true
	_check(HOMESTEAD.field_interior_hexes().size() == 9, "Player field must retain its 3x3 interior planting/livestock area")
	_check(HOMESTEAD.FACILITY_SLOTS.size() == 6, "Homestead must reserve water, fuel and food-production facilities")
	var water_slot: Dictionary = {}
	var food_slot: Dictionary = {}
	for slot in HOMESTEAD.FACILITY_SLOTS:
		if String(slot.get("id", "")) == "player_homestead_water_supply":
			water_slot = slot
		if String(slot.get("id", "")) == "player_homestead_food_plot":
			food_slot = slot
	_check(water_slot.get("position", Vector2i.ZERO) == Vector2i(16, 24), "Water supply anchor must remain between cottage and field")
	_check(String(food_slot.get("field_id", "")) == HOMESTEAD.FIELD.id, "Food production must bind to the persistent field ID")

	if failures > 0:
		push_error("%d player homestead spatial test(s) failed." % failures)
		quit(1)
		return
	print("Player homestead spatial definition tests passed.")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
