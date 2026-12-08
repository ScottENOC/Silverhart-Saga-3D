class_name CampNightAmbushSpawnSelector
extends RefCounted
## Selects legal, reachable ambush cells from authoritative world state.
## The presentation scene consumes the result; it does not own spatial rules.

const MIN_SPAWN_DISTANCE := 4
const MAX_SPAWN_DISTANCE := 24
const CHUNK_LOAD_RADIUS := 1
const WOLVES_PER_AMBUSH := 2


static func select_spawn_hexes(
	simulation: WorldSimulation,
	camp_hex: Vector2i,
	party_ids: Array[String],
	min_distance: int = MIN_SPAWN_DISTANCE,
	max_distance: int = MAX_SPAWN_DISTANCE
) -> Dictionary:
	if simulation == null or simulation.map_data == null:
		return {"ok": false, "reason": "missing_world"}
	if min_distance < 1 or max_distance < min_distance:
		return {"ok": false, "reason": "invalid_search_range"}
	if _is_protected_site(simulation, camp_hex):
		return {"ok": false, "reason": "protected_campsite"}

	var route_state: CharacterState
	for character_id in party_ids:
		var member := simulation.get_character(character_id)
		if member != null and member.can_act():
			route_state = member
			break
	if route_state == null:
		route_state = simulation.get_character(simulation.player_character_id)
	if route_state == null or not route_state.can_act():
		return {"ok": false, "reason": "missing_route_actor"}

	# A single 3x3 chunk load covers the full 24-hex search radius even when
	# the campsite lies near a chunk edge. Existing cells are never replaced.
	simulation.ensure_exploration_region(camp_hex, CHUNK_LOAD_RADIUS)
	if not simulation.map_data.has_cell(camp_hex) or not simulation.map_data.is_walkable(camp_hex):
		return {"ok": false, "reason": "camp_hex_not_walkable"}

	var candidates: Array[Vector2i] = []
	for cell_value in simulation.map_data.cells.keys():
		var candidate: Vector2i = cell_value
		var distance := HexGrid.distance(camp_hex, candidate)
		if distance < min_distance or distance > max_distance:
			continue
		if not simulation.map_data.is_walkable(candidate) or simulation.is_hex_occupied(candidate):
			continue
		candidates.append(candidate)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var distance_a := HexGrid.distance(camp_hex, a)
		var distance_b := HexGrid.distance(camp_hex, b)
		if distance_a != distance_b:
			return distance_a < distance_b
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y
	)

	var reachable: Array[Vector2i] = []
	for candidate in candidates:
		# Wolves must have a real walkable route towards the campsite, not
		# merely a legal-looking spawn coordinate on an isolated island.
		var route := HexPathfinder.find_path(
			simulation.map_data,
			simulation.occupied_hexes,
			candidate,
			camp_hex,
			route_state,
			simulation.characters
		)
		if route.size() < 2:
			continue
		reachable.append(candidate)
		if reachable.size() >= WOLVES_PER_AMBUSH:
			break

	if reachable.size() < WOLVES_PER_AMBUSH:
		return {
			"ok": false,
			"reason": "insufficient_reachable_spawn_cells",
			"found": reachable.size(),
			"required": WOLVES_PER_AMBUSH,
			"search_radius": max_distance
		}
	return {
		"ok": true,
		"spawn_hexes": reachable,
		"search_radius": max_distance
	}


static func _is_protected_site(simulation: WorldSimulation, camp_hex: Vector2i) -> bool:
	var site: Dictionary = simulation.camp_simulation.site
	var dwelling_profile: Variant = site.get("dwelling_profile", {})
	var lodging_profile: Dictionary = simulation.camp_simulation.lodging_profile
	if dwelling_profile is Dictionary and not dwelling_profile.is_empty():
		return true
	if not lodging_profile.is_empty():
		return true
	if bool(site.get("is_secure_settlement", false)):
		return true
	if not String(site.get("dwelling_id", "")).is_empty() or bool(site.get("is_dwelling", false)):
		return true

	# Settlement footprints are protected from wilderness predator ambushes.
	# The current settlement contract has no finer-grained security rating, so
	# conservatively suppress attacks throughout an authored settlement.
	var loader := simulation.world_cell_loader
	if loader != null and loader.terrain_data != null:
		var registry := loader.terrain_data.settlement_definition_registry
		if registry != null and not registry.resolve(camp_hex).is_empty():
			return true
	return false
