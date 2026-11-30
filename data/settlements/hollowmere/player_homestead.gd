extends RefCounted
## Source-faithful player-owned homestead layout.
##
## This is authored spatial data, not the survival/inventory simulation. Runtime
## systems consume stable feature IDs and facility roles; meshes never own state.
## Fixture anchors preserve the source positions, but do not auto-furnish the
## target cottage: CampaignDwellingState remains authoritative for furniture
## ownership/placement. The source upgrade overwrites the base chest with its
## table; this layout reserves a nearby upgraded chest socket so storage can
## persist through the upgrade without being baked into the building mesh.

const CROSSROADS := Vector2i(8, 24)
const PLOT := Vector2i(13, 27)
const BUILDER_POSITION := Vector2i(11, 27)

const APPROACH_PATH: Array[Vector2i] = [
	Vector2i(9, 24), Vector2i(10, 24), Vector2i(11, 24),
	Vector2i(12, 24), Vector2i(13, 24),
	Vector2i(13, 25), Vector2i(13, 26), Vector2i(13, 27)
]

const COTTAGE_STATES := {
	"base": {
		"building_id": "player_cottage",
		"centre": PLOT,
		"half_q": 2,
		"half_r": 2,
		"door_id": "player_cottage_front_door",
		"door": Vector2i(13, 29),
		"door_side": "south",
		"exterior_approach": Vector2i(13, 30),
		"return_anchor": Vector2i(13, 30),
		"fixture_anchors": [
			{"id": "player_cottage_bed", "kind": "bed", "position": Vector2i(13, 27), "facility_role": "rest"},
			{"id": "player_cottage_fireplace", "kind": "fireplace", "position": Vector2i(12, 27), "facility_role": "heat"},
			{"id": "player_cottage_storage", "kind": "storage_chest", "position": Vector2i(14, 27), "facility_role": "home_storage"}
		]
	},
	"upgraded": {
		"building_id": "player_cottage",
		"centre": PLOT,
		"half_q": 3,
		"half_r": 3,
		"door_id": "player_cottage_front_door",
		"door": Vector2i(13, 30),
		"door_side": "south",
		"exterior_approach": Vector2i(13, 31),
		"return_anchor": Vector2i(13, 31),
		"fixture_anchors": [
			{"id": "player_cottage_bed", "kind": "bed", "position": Vector2i(13, 27), "facility_role": "rest"},
			{"id": "player_cottage_fireplace", "kind": "fireplace", "position": Vector2i(12, 27), "facility_role": "heat"},
			{"id": "player_cottage_storage", "kind": "storage_chest", "position": Vector2i(12, 28), "facility_role": "home_storage"},
			{"id": "player_cottage_table", "kind": "table", "position": Vector2i(14, 27), "facility_role": "work_surface"},
			{"id": "player_cottage_bench", "kind": "bench", "position": Vector2i(14, 26), "facility_role": "seating"}
		]
	}
}

const FIELD := {
	"id": "player_homestead_field",
	"bounds": {"min_q": 16, "max_q": 20, "min_r": 25, "max_r": 29},
	"interior_min": Vector2i(17, 26),
	"interior_max": Vector2i(19, 28),
	"fence_id_prefix": "player_field_fence",
	"fence_material": "fence",
	"livestock_role": "small_livestock",
	"cultivation_role": "food_production"
}

## Stable slots are reserved in the map now; future simulation services may
## attach well/rainwater, fuel and storage behaviour without moving the house.
const FACILITY_SLOTS := [
	{"id": "player_cottage_bed", "role": "rest", "base_position": Vector2i(13, 27), "upgraded_position": Vector2i(13, 27), "state": "furniture_anchor"},
	{"id": "player_cottage_fireplace", "role": "heat", "base_position": Vector2i(12, 27), "upgraded_position": Vector2i(12, 27), "state": "facility_anchor"},
	{"id": "player_cottage_storage", "role": "home_storage", "base_position": Vector2i(14, 27), "upgraded_position": Vector2i(12, 28), "state": "container_anchor"},
	{"id": "player_homestead_water_supply", "role": "water_supply", "position": Vector2i(16, 24), "state": "reserved"},
	{"id": "player_homestead_fuel_store", "role": "fuel_storage", "position": Vector2i(9, 27), "state": "reserved"},
	{"id": "player_homestead_food_plot", "role": "food_production", "field_id": "player_homestead_field", "state": "available"}
]

static func fence_segments() -> Array[Dictionary]:
	var bounds: Dictionary = FIELD.bounds
	var min_q := int(bounds.min_q)
	var max_q := int(bounds.max_q)
	var min_r := int(bounds.min_r)
	var max_r := int(bounds.max_r)
	var result: Array[Dictionary] = []
	for q in range(min_q, max_q + 1):
		result.append(_fence_record(Vector2i(q, min_r), "h"))
		result.append(_fence_record(Vector2i(q, max_r), "h"))
	for r in range(min_r + 1, max_r):
		result.append(_fence_record(Vector2i(min_q, r), "v"))
		result.append(_fence_record(Vector2i(max_q, r), "v"))
	return result

static func field_interior_hexes() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for q in range(int(FIELD.interior_min.x), int(FIELD.interior_max.x) + 1):
		for r in range(int(FIELD.interior_min.y), int(FIELD.interior_max.y) + 1):
			result.append(Vector2i(q, r))
	return result

static func _fence_record(position: Vector2i, orientation: String) -> Dictionary:
	return {
		"id": "%s_%d_%d" % [FIELD.fence_id_prefix, position.x, position.y],
		"kind": "fence_v" if orientation == "v" else "fence_h",
		"position": position,
		"orientation": orientation
	}
