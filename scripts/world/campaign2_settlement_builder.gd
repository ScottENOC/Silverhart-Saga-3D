class_name Campaign2SettlementBuilder
extends RefCounted
## Presents canonical settlement layout and placement data in streamed chunks.
## Character identity/profile resolution is delegated to the character catalogue.

const HEX_RADIUS := HexGrid.DEFAULT_RADIUS_M
const FEATURE_COMPOSER = preload("res://scripts/world/world_settlement_feature_composer.gd")
const VEGETATION_GENERATOR = preload("res://scripts/world/world_vegetation_generator.gd")
const CHARACTER_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const MONSTER_STATE_FACTORY = preload("res://scripts/simulation/campaign_monster_character_factory.gd")
const INTERIOR_LINK_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_interior_exterior_link_registry.gd")
const LOCATION_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const LOCATION_STATE_SCRIPT = preload("res://scripts/simulation/campaign2_multistory_location_state.gd")
const CONTINUOUS_INTERIOR_INTEGRATOR = preload("res://scripts/world/campaign2_continuous_interior_integrator.gd")

var settlements: Array = []
var character_registry: Campaign2CharacterDefinitionRegistry
var simulation: WorldSimulation
var _interior_links: Campaign2InteriorExteriorLinkRegistry
var _interior_locations: Campaign2MultiStoryLocationRegistry
var _location_id_by_building: Dictionary = {}
var _interior_boundary_cache: Dictionary = {}

func _init(
	canonical_entries: Array = [],
	source_character_registry: Campaign2CharacterDefinitionRegistry = null,
	source_simulation: WorldSimulation = null
) -> void:
	settlements = canonical_entries.duplicate(true)
	character_registry = source_character_registry
	simulation = source_simulation
	if character_registry == null:
		character_registry = CHARACTER_REGISTRY_SCRIPT.new()
	_configure_interior_catalogues()

## The simulation outlives chunk nodes. Reattaching it here restores animal
## positions after a chunk is rebuilt instead of resetting them to authored starts.
func configure_simulation(source_simulation: WorldSimulation) -> void:
	simulation = source_simulation

## Authored features, vegetation and actor placements are attached only to the
## chunk owning their canonical anchor/candidate. Chunk unloads retire presentation,
## not authored data or persistent simulation state.
func add_settlements_in_chunk(parent: Node3D, chunk_min: Vector2i, chunk_size: int, presentation_mode_override: String = "") -> void:
	for entry in settlements:
		if not entry is Dictionary:
			continue
		var settlement_id := str(entry.get("id", ""))
		var origin: Vector2i = entry.get("origin", Vector2i.ZERO)
		var definition: Dictionary = entry.get("definition", {})
		var presentation: Dictionary = definition.get("presentation", {})
		var presentation_mode := str(presentation.get("mode", "chunked"))
		if presentation_mode != "chunked" and presentation_mode_override != "chunked":
			continue
		# The explicit override is the regional streamer's ownership decision.
		# Pass that decision through to the composer as well; otherwise its
		# canonical-mode guard silently skips location-presenter settlements.
		var composition_entry: Dictionary = entry
		if presentation_mode_override == "chunked" and presentation_mode != "chunked":
			composition_entry = entry.duplicate(true)
			var composition_definition: Dictionary = composition_entry.get("definition", {}).duplicate(true)
			var composition_presentation: Dictionary = composition_definition.get("presentation", {}).duplicate(true)
			composition_presentation["mode"] = "chunked"
			composition_definition["presentation"] = composition_presentation
			composition_entry["definition"] = composition_definition
		var composition := FEATURE_COMPOSER.compose_chunk(
			parent,
			composition_entry,
			chunk_min,
			chunk_size,
			HEX_RADIUS
		)
		if not bool(composition.get("ok", false)):
			push_warning("Settlement feature composition failed for %s: %s" % [settlement_id, composition])
		_integrate_continuous_interiors(definition, origin, chunk_min, chunk_size)

		var vegetation: Dictionary = presentation.get("vegetation", {})
		var vegetation_result: Dictionary = VEGETATION_GENERATOR.generate_settlement_chunk(
			parent, chunk_min, chunk_size, HEX_RADIUS, vegetation, origin
		)
		if not bool(vegetation_result.get("ok", false)):
			push_warning("Settlement vegetation generation failed for %s: %s" % [settlement_id, vegetation_result])



## The regional map owns eligible ground-floor interiors. Only explicit stable-ID
## links with one room/building and no floor transitions are integrated here;
## multi-room compounds and vertical sites remain on their dedicated path.
func _configure_interior_catalogues() -> void:
	if _interior_links != null and _interior_locations != null:
		return
	_interior_links = INTERIOR_LINK_REGISTRY_SCRIPT.new() as Campaign2InteriorExteriorLinkRegistry
	_interior_locations = LOCATION_REGISTRY_SCRIPT.new() as Campaign2MultiStoryLocationRegistry
	_location_id_by_building.clear()
	_interior_boundary_cache.clear()
	if not _interior_links.validation_errors.is_empty() or not _interior_locations.validation_errors.is_empty():
		push_warning("Continuous interior catalogues are invalid; no building interiors will be integrated.")
		return
	for location_id in _interior_links.location_ids():
		var link: Dictionary = _interior_links.get_link(location_id)
		for building_id_variant in link.get("building_ids", []):
			_location_id_by_building[String(building_id_variant)] = location_id


func _integrate_continuous_interiors(
	definition: Dictionary,
	origin: Vector2i,
	chunk_min: Vector2i,
	chunk_size: int
) -> void:
	if simulation == null or _interior_links == null or _interior_locations == null or not _location_id_by_building.size():
		return
	var layout: Dictionary = definition.get("layout", {})
	var cache_identity := String(definition.get("id", ""))
	if cache_identity.is_empty() and not layout.get("buildings", []).is_empty():
		cache_identity = String(layout.get("buildings", [])[0].get("id", ""))
	var cache_key := "%s:%d:%d" % [cache_identity, origin.x, origin.y]
	if not _interior_boundary_cache.has(cache_key):
		var boundary_result: Dictionary = CONTINUOUS_INTERIOR_INTEGRATOR.resolve_catalogue_boundaries(
			layout.get("buildings", []),
			_interior_links,
			_interior_locations
		)
		if not bool(boundary_result.get("ok", false)):
			push_warning("Continuous interior boundary resolution failed for %s: %s" % [cache_identity, boundary_result])
			return
		_interior_boundary_cache[cache_key] = boundary_result
	var boundary_data: Dictionary = _interior_boundary_cache[cache_key]
	CONTINUOUS_INTERIOR_INTEGRATOR.apply_boundary_data(simulation, boundary_data)
	var processed_compounds: Dictionary = {}
	for building_variant in layout.get("buildings", []):
		if not building_variant is Dictionary:
			continue
		var source_building: Dictionary = building_variant
		var building_id := String(source_building.get("id", "")).strip_edges()
		if building_id.is_empty() or not _location_id_by_building.has(building_id):
			continue
		var location_id := String(_location_id_by_building[building_id])
		var link := _interior_links.get_link(location_id)
		var location_definition := _interior_locations.get_definition(location_id)
		if location_definition.is_empty():
			continue
		var linked_building_ids: Array = link.get("building_ids", [])
		if linked_building_ids.size() > 1:
			if processed_compounds.has(location_id):
				continue
			processed_compounds[location_id] = true
			var compound_buildings: Array[Dictionary] = []
			var compound_in_chunk := false
			var all_compound_buildings_integrated := true
			for compound_id_variant in linked_building_ids:
				var compound_id := String(compound_id_variant)
				var matched_source: Dictionary = {}
				for candidate_variant in layout.get("buildings", []):
					if candidate_variant is Dictionary and String(candidate_variant.get("id", "")) == compound_id:
						matched_source = candidate_variant
						break
				if matched_source.is_empty():
					push_warning("Compound interior %s is missing exterior building definition %s." % [location_id, compound_id])
					compound_buildings.clear()
					break
				var world_building := _world_building_definition(matched_source, origin)
				compound_buildings.append(world_building)
				var world_centre: Vector2i = world_building.get("center", Vector2i.ZERO)
				if _contains_chunk(world_centre, chunk_min, chunk_size):
					compound_in_chunk = true
				if not simulation.building_registry.definitions.has(compound_id):
					all_compound_buildings_integrated = false
			if compound_buildings.is_empty() or all_compound_buildings_integrated or not compound_in_chunk:
				continue
			var compound_state := LOCATION_STATE_SCRIPT.new() as Campaign2MultiStoryLocationState
			var compound_state_result: Dictionary = compound_state.configure(location_definition)
			if not bool(compound_state_result.get("ok", false)):
				push_warning("Could not configure compound interior state %s: %s" % [location_id, compound_state_result])
				continue
			var compound_result: Dictionary = CONTINUOUS_INTERIOR_INTEGRATOR.integrate_compound_location(
				simulation, compound_buildings, link, location_definition, compound_state, boundary_data
			)
			if not bool(compound_result.get("ok", false)):
				push_warning("Continuous compound interior integration skipped %s: %s" % [location_id, compound_result])
			continue

		var building_centre := _read_hex(source_building.get("center", Vector2i.ZERO)) + origin
		if not _contains_chunk(building_centre, chunk_min, chunk_size):
			continue
		var building := _world_building_definition(source_building, origin)
		var location_state := LOCATION_STATE_SCRIPT.new() as Campaign2MultiStoryLocationState
		var state_result: Dictionary = location_state.configure(location_definition)
		if not bool(state_result.get("ok", false)):
			push_warning("Could not configure interior state %s: %s" % [location_id, state_result])
			continue
		var result: Dictionary = CONTINUOUS_INTERIOR_INTEGRATOR.integrate_building(
			simulation, building, link, location_definition, location_state, boundary_data
		)
		if not bool(result.get("ok", false)) and not String(result.get("reason", "")).begins_with("requires_") and String(result.get("reason", "")) not in ["link_not_eligible"]:
			push_warning("Continuous interior integration skipped %s: %s" % [location_id, result])


func _world_building_definition(source_building: Dictionary, origin: Vector2i) -> Dictionary:
	var building := source_building.duplicate(true)
	building["center"] = _read_hex(building.get("center", Vector2i.ZERO)) + origin
	if building.has("door"):
		building["door"] = _read_hex(building["door"]) + origin
	var footprint_geometry: Variant = building.get("footprint_geometry", {})
	if footprint_geometry is Dictionary and not footprint_geometry.is_empty():
		footprint_geometry = footprint_geometry.duplicate(true)
		if footprint_geometry.has("door"):
			footprint_geometry["door"] = _read_hex(footprint_geometry["door"]) + origin
		var footprint_doors: Variant = footprint_geometry.get("doors", [])
		if footprint_doors is Array:
			for door_index in range(footprint_doors.size()):
				if not footprint_doors[door_index] is Dictionary:
					continue
				var footprint_door: Dictionary = footprint_doors[door_index]
				if footprint_door.has("position"):
					footprint_door["position"] = _read_hex(footprint_door["position"]) + origin
				footprint_doors[door_index] = footprint_door
			footprint_geometry["doors"] = footprint_doors
		building["footprint_geometry"] = footprint_geometry
	return building

func _contains_chunk(hex: Vector2i, chunk_min: Vector2i, chunk_size: int) -> bool:
	return hex.x >= chunk_min.x and hex.x < chunk_min.x + chunk_size and hex.y >= chunk_min.y and hex.y < chunk_min.y + chunk_size

func _read_hex(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Dictionary:
		return Vector2i(int(value.get("q", 0)), int(value.get("r", 0)))
	return Vector2i.ZERO
