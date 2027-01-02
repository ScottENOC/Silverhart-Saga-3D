extends Node3D
class_name Campaign2RegionalWorldStream
## Shared source-derived regional terrain renderer and chunk streamer.
## Preview and campaign presentations provide their own camera, simulation and controls.

const TERRAIN_DATA_SCRIPT = preload("res://scripts/world/campaign2_world_terrain_data.gd")
const LOCAL_TERRAIN_RULES = preload("res://data/world/terrain/campaign2_local_terrain.gd")
const WORLD_VEGETATION_SCRIPT = preload("res://scripts/world/world_vegetation_generator.gd")
const HEARTLAND_BIOMES = preload("res://data/world/regions/silverhart_heartland/biomes.gd")
const REGIONAL_HYDROLOGY = preload("res://data/world/regions/silverhart_heartland/hydrology.gd")
const DUNGEON_SITE_INTEGRATOR = preload("res://scripts/world/campaign2_dungeon_site_integrator.gd")
const SETTLEMENT_BUILDER_SCRIPT = preload("res://scripts/world/campaign2_settlement_builder.gd")
const WORLD_ENTITY_CHUNK_PRESENTER_SCRIPT = preload("res://scripts/presentation/campaign2_world_entity_chunk_presenter.gd")
const WALL_FEATURE_FACTORY = preload("res://scripts/world/world_wall_feature_factory.gd")
const BORDER_FORT_PRESENTATION = preload("res://scripts/world/world_border_fort_presentation.gd")
const DRAGON_LAIR_PRESENTATION = preload("res://scripts/world/world_dragon_lair_presentation.gd")
const SPIDER_RUIN_PRESENTATION = preload("res://scripts/world/world_spider_ruin_presentation.gd")
const DRUID_GROVE_PRESENTATION = preload("res://scripts/world/world_druid_grove_presentation.gd")
const VAMPIRE_GRAVE_PRESENTATION = preload("res://scripts/world/world_vampire_grave_presentation.gd")
const UNICORN_TRACK_PRESENTATION = preload("res://scripts/world/world_unicorn_track_presentation.gd")
const WOLF_DEN_PRESENTATION = preload("res://scripts/world/world_wolf_den_presentation.gd")
const CAVE_ENTRANCE_PRESENTATION = preload("res://scripts/world/world_cave_entrance_presentation.gd")
const KRAGMOOR_SURFACE_PRESENTATION = preload("res://scripts/world/world_kragmoor_surface_presentation.gd")
const ABANDONED_HOUSE_APPROACH = preload("res://scripts/world/world_abandoned_house_approach_presentation.gd")
const MULTISTORY_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const CANOPY_PRESENTATION = preload("res://scripts/world/world_canopy_settlement_presentation.gd")
const HEX_RADIUS := HexGrid.DEFAULT_RADIUS_M
const CHUNK_SIZE := 24
const LOAD_RADIUS_CHUNKS := 1

var terrain_data: Campaign2WorldTerrainData
var settlement_builder: Campaign2SettlementBuilder
var _world_entity_chunk_presenter: Campaign2WorldEntityChunkPresenter
var multistory_registry
var ecology_simulation: WorldSimulation
var actor_presentation_registry: Dictionary = {}
var druid_grove_actor_runtime: Node
var chunk_nodes: Dictionary = {}
var target := Vector3.ZERO
var last_stream_centre := Vector2i(999999, 999999)
var _pending_chunk_queue: Array[Vector2i] = []
var _wanted_chunk_keys: Dictionary = {}
var _chunk_build_in_progress := false
var _chunk_building_key := ""
var materials: Dictionary = {}
var active_location_runtime: Campaign2MultiStoryLocationRuntime
var _perf_sample_elapsed := 0.0
var _perf_sample_frames := 0
var _perf_sample_frame_usec := 0
var _perf_sample_max_frame_usec := 0
var _perf_sample_slowest_stage := ""
var _perf_sample_slowest_usec := 0

func configure_actor_presentation_registry(registry: Dictionary) -> void:
	# The registry is owned by the campaign composition; this stream only
	# maintains entries for the disposable actors it presents.
	actor_presentation_registry = registry


func _process(_delta: float) -> void:
	_update_streamed_chunks(false)
	_process_chunk_stream_queue()

## Chunk membership follows the active presentation focus, not gameplay regions.
## Crossing a chunk boundary loads the new 3x3 neighbourhood and retires stale chunks.
func _ensure_multistory_registry() -> bool:
	if multistory_registry == null:
		multistory_registry = MULTISTORY_REGISTRY_SCRIPT.new()
	return multistory_registry != null

func _create_materials() -> void:
	materials = {
		"grass": _material(Color("#66864c")),
		"forest": _material(Color("#315d3b")),
		"hills": _material(Color("#9b8968")),
		"mountain": _material(Color("#858b8e")),
		"badlands": _material(Color("#a36f55")),
		"sand": _material(Color("#cbb77f")),
		"swamp": _material(Color("#56664a")),
		"rocky_outcrop": _material(Color("#77756e")),
		"dirt": _material(Color("#8b7453")),
		"wood_floor": _material(Color("#947a59")),
		"stone_floor": _material(Color("#77766f")),
		"cave_floor": _material(Color("#554a3c")),
		"climbable_wall": _material(Color("#4e5154")),
		"keep_wall": _material(Color("#34383b")),
		"water": _material(Color("#3d9fc2"), 0.28),
		"path": _material(Color("#b79b70"))
	}

func _material(colour: Color, roughness: float = 0.92) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	return material

func _record_chunk_stage(stage: String, started_usec: int) -> void:
	var elapsed_usec := Time.get_ticks_usec() - started_usec
	if elapsed_usec > _perf_sample_slowest_usec:
		_perf_sample_slowest_usec = elapsed_usec
		_perf_sample_slowest_stage = stage
	if elapsed_usec >= 50000:
		print("[WorldPerf] chunk_stage=%s elapsed=%.2fms" % [stage, float(elapsed_usec) / 1000.0])

## Chunk membership is keyed to the camera focus, not the map's gameplay regions.
## Crossing a chunk boundary loads the new 3x3 neighbourhood and retires stale chunks.

func _update_streamed_chunks(force: bool) -> void:
	var stream_started := Time.get_ticks_usec()
	var centre_hex := HexGrid.world_to_axial(Vector3(target.x, 0.0, target.z), HEX_RADIUS)
	var centre_chunk := terrain_data.chunk_for_hex(centre_hex, CHUNK_SIZE)
	if not force and centre_chunk == last_stream_centre:
		return
	last_stream_centre = centre_chunk
	_wanted_chunk_keys.clear()
	var candidates: Array[Vector2i] = []
	for dq in range(-LOAD_RADIUS_CHUNKS, LOAD_RADIUS_CHUNKS + 1):
		for dr in range(-LOAD_RADIUS_CHUNKS, LOAD_RADIUS_CHUNKS + 1):
			var chunk := centre_chunk + Vector2i(dq, dr)
			var key := _chunk_key(chunk)
			_wanted_chunk_keys[key] = true
			if not chunk_nodes.has(key) and key != _chunk_building_key:
				candidates.append(chunk)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var distance_a := absi(a.x - centre_chunk.x) + absi(a.y - centre_chunk.y)
		var distance_b := absi(b.x - centre_chunk.x) + absi(b.y - centre_chunk.y)
		if distance_a == distance_b:
			if a.x == b.x:
				return a.y < b.y
			return a.x < b.x
		return distance_a < distance_b
	)
	_pending_chunk_queue.clear()
	for chunk in candidates:
		var key := _chunk_key(chunk)
		_pending_chunk_queue.append(chunk)
	_record_chunk_stage("stream_enqueue", stream_started)


func _build_chunk(chunk: Vector2i) -> Node3D:
	var chunk_started := Time.get_ticks_usec()
	var root := Node3D.new()
	root.name = "TerrainChunk_%d_%d" % [chunk.x, chunk.y]
	add_child(root)
	var tools: Dictionary = {}
	for terrain in materials:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(materials[terrain])
		tools[terrain] = surface
	var chunk_min := chunk * CHUNK_SIZE
	var gameplay_started := Time.get_ticks_usec()
	_populate_chunk_gameplay_cells(chunk)
	var dungeon_site_result: Dictionary = DUNGEON_SITE_INTEGRATOR.integrate_loaded_cells(ecology_simulation)
	if not bool(dungeon_site_result.get("ok", false)):
		push_warning("Continuous dungeon site registration failed: %s" % dungeon_site_result)
	_record_chunk_stage("gameplay_cells", gameplay_started)
	var mesh_started := Time.get_ticks_usec()
	for q in range(chunk_min.x, chunk_min.x + CHUNK_SIZE):
		for r in range(chunk_min.y, chunk_min.y + CHUNK_SIZE):
			var hex := Vector2i(q, r)
			var terrain := terrain_data.terrain_for_hex(hex)
			if terrain == "authored" or terrain == "void" or not tools.has(terrain):
				continue
			var elevation := terrain_data.elevation_for_hex(hex)
			var wall_height := WALL_FEATURE_FACTORY.height_for_terrain(terrain)
			_add_hex_to_surface(tools[terrain] as SurfaceTool, hex, elevation + wall_height)

	for terrain in tools:
		var mesh := (tools[terrain] as SurfaceTool).commit()
		if mesh == null:
			continue
		var instance := MeshInstance3D.new()
		instance.name = "Terrain_" + String(terrain)
		instance.mesh = mesh
		instance.material_override = materials[terrain]
		root.add_child(instance)
	_record_chunk_stage("terrain_mesh", mesh_started)
	var vegetation_started := Time.get_ticks_usec()
	var vegetation_placements := _wilderness_vegetation_placements_for_chunk(chunk_min, CHUNK_SIZE)
	var vegetation_spawned := WORLD_VEGETATION_SCRIPT.generate_authored_placements(root, vegetation_placements)
	_record_chunk_stage("vegetation", vegetation_started)
	if vegetation_spawned != vegetation_placements.size():
		push_warning("Regional wilderness vegetation spawned %d of %d GLB models." % [vegetation_spawned, vegetation_placements.size()])
	var walls_started := Time.get_ticks_usec()
	var wall_result: Dictionary = WALL_FEATURE_FACTORY.present_chunk(root, terrain_data, chunk_min, CHUNK_SIZE, HEX_RADIUS, materials)
	_record_chunk_stage("walls", walls_started)
	if not bool(wall_result.get("ok", false)):
		push_warning("Regional wall presentation failed: %s" % wall_result)
	var fort_presentation: Dictionary = BORDER_FORT_PRESENTATION.present_chunk(root, terrain_data, chunk_min, CHUNK_SIZE, HEX_RADIUS)
	if not bool(fort_presentation.get("ok", false)):
		push_warning("Regional border fort presentation failed: %s" % fort_presentation)
	var dragon_lair_presentation: Dictionary = DRAGON_LAIR_PRESENTATION.present_chunk(root, terrain_data, chunk_min, CHUNK_SIZE, HEX_RADIUS)
	if not bool(dragon_lair_presentation.get("ok", false)):
		push_warning("Regional dragon lair presentation failed: %s" % dragon_lair_presentation)
	var spider_ruin_presentation: Dictionary = SPIDER_RUIN_PRESENTATION.present_chunk(root, terrain_data, chunk_min, CHUNK_SIZE, HEX_RADIUS)
	if not bool(spider_ruin_presentation.get("ok", false)):
		push_warning("Regional spider ruin presentation failed: %s" % spider_ruin_presentation)
	var vampire_grave_presentation: Dictionary = VAMPIRE_GRAVE_PRESENTATION.present_chunk(root, terrain_data, chunk_min, CHUNK_SIZE, HEX_RADIUS)
	if not bool(vampire_grave_presentation.get("ok", false)):
		push_warning("Regional Vampire Grave presentation failed: %s" % vampire_grave_presentation)
	var druid_grove_presentation: Dictionary = DRUID_GROVE_PRESENTATION.present_chunk(root, terrain_data, chunk_min, CHUNK_SIZE, HEX_RADIUS)
	var unicorn_track_presentation: Dictionary = UNICORN_TRACK_PRESENTATION.present_chunk(root, terrain_data, chunk_min, CHUNK_SIZE, HEX_RADIUS, ecology_simulation)
	if druid_grove_actor_runtime != null:
		var actor_result: Dictionary = druid_grove_actor_runtime.call("present_chunk", root, chunk_min, CHUNK_SIZE)
		if not bool(actor_result.get("ok", false)):
			push_warning("Druid Grove actor runtime could not present this chunk: %s" % actor_result)
	var wolf_den_presentation: Dictionary = WOLF_DEN_PRESENTATION.present_chunk(root, terrain_data, chunk_min, CHUNK_SIZE, HEX_RADIUS)
	if not bool(wolf_den_presentation.get("ok", false)):
		push_warning("Regional Old Mac wolf den presentation failed: %s" % wolf_den_presentation)
	if not bool(unicorn_track_presentation.get("ok", false)):
		push_warning("Regional unicorn track presentation failed: %s" % unicorn_track_presentation)
	if not bool(druid_grove_presentation.get("ok", false)):
		push_warning("Regional Druid Grove presentation failed: %s" % druid_grove_presentation)
	var cave_entrance_presentation: Dictionary = CAVE_ENTRANCE_PRESENTATION.present_chunk(root, terrain_data, chunk_min, CHUNK_SIZE, HEX_RADIUS)
	if not bool(cave_entrance_presentation.get("ok", false)):
		push_warning("Regional source cave entrance presentation failed: %s" % cave_entrance_presentation)
	var kragmoor_presentation: Dictionary = KRAGMOOR_SURFACE_PRESENTATION.present_chunk(root, terrain_data, chunk_min, CHUNK_SIZE, HEX_RADIUS)
	if not bool(kragmoor_presentation.get("ok", false)):
		push_warning("Regional Kragmoor surface presentation failed: %s" % kragmoor_presentation)
	var abandoned_house_approach: Dictionary = ABANDONED_HOUSE_APPROACH.present_chunk(root, terrain_data, chunk_min, CHUNK_SIZE, HEX_RADIUS)
	if not bool(abandoned_house_approach.get("ok", false)):
		push_warning("Regional abandoned-house approach presentation failed: %s" % abandoned_house_approach)
	var elven_capital: Dictionary = multistory_registry.get_definition("silthandriel")
	var canopy_presentation: Dictionary = CANOPY_PRESENTATION.present_chunk(root, elven_capital, chunk_min, CHUNK_SIZE, HEX_RADIUS)
	if not bool(canopy_presentation.get("ok", false)):
		push_warning("Regional canopy settlement presentation failed: %s" % canopy_presentation)
	_add_chunk_locations(root, chunk)
	var settlement_started := Time.get_ticks_usec()
	settlement_builder.add_settlements_in_chunk(root, chunk_min, CHUNK_SIZE, "chunked")
	if ecology_simulation != null:
		if _world_entity_chunk_presenter == null:
			_world_entity_chunk_presenter = WORLD_ENTITY_CHUNK_PRESENTER_SCRIPT.new() as Campaign2WorldEntityChunkPresenter
		var entity_presentation: Dictionary = _world_entity_chunk_presenter.present_chunk(root, ecology_simulation, chunk, CHUNK_SIZE, actor_presentation_registry)
		if not bool(entity_presentation.get("ok", false)):
			push_warning("Persistent world entity presentation failed for chunk %s: %s" % [chunk, entity_presentation])
	_record_chunk_stage("settlements", settlement_started)
	_record_chunk_stage("chunk_total_%d_%d" % [chunk.x, chunk.y], chunk_started)
	return root

func _wilderness_vegetation_placements_for_chunk(chunk_min: Vector2i, chunk_size: int) -> Array[Dictionary]:
	var placements: Array[Dictionary] = []
	for q in range(chunk_min.x, chunk_min.x + chunk_size):
		for r in range(chunk_min.y, chunk_min.y + chunk_size):
			var hex := Vector2i(q, r)
			if not terrain_data.has_tree(hex) or not terrain_data.settlement_definition_registry.resolve(hex).is_empty():
				continue
			var centre := HexGrid.axial_to_world(hex, HEX_RADIUS, terrain_data.elevation_for_hex(hex))
			var size_roll := LOCAL_TERRAIN_RULES.stable_roll(hex, 2909)
			var near_stream := HEARTLAND_BIOMES.is_near_stream(
				hex,
				6.0,
				REGIONAL_HYDROLOGY.stream_centre_r(hex.x)
			)
			var family := HEARTLAND_BIOMES.select_tree_family(hex, near_stream)
			var seed_value := int(LOCAL_TERRAIN_RULES.stable_roll(hex, 3047) * 2147483646.0)
			placements.append({
				"name": "WildernessTree_%d_%d" % [hex.x, hex.y],
				"position": centre,
				"family": family,
				"seed": seed_value,
				"scale": 0.72 + size_roll * 0.5,
				"rotation_y": LOCAL_TERRAIN_RULES.stable_roll(hex, 2909) * TAU
			})
	return placements

func _populate_chunk_gameplay_cells(chunk: Vector2i) -> void:
	if ecology_simulation == null or ecology_simulation.world_cell_loader == null:
		push_error("Regional terrain stream cannot request gameplay cells without the simulation cell loader.")
		return
	# The simulation owns gameplay cells. Share this stream's terrain provider
	# with that loader so presentation and pathfinding use the same query cache
	# and the same registration contract, regardless of which requests first.
	ecology_simulation.world_cell_loader.terrain_data = terrain_data
	ecology_simulation.world_cell_loader.load_chunk(ecology_simulation.map_data, chunk)

func _world_position_for_hex(hex: Vector2i) -> Vector3:
	var base_position := HexGrid.axial_to_world(hex, HEX_RADIUS, terrain_data.elevation_for_hex(hex))
	if active_location_runtime != null and active_location_runtime.get_current_floor() != 0:
		base_position.y = active_location_runtime.global_position.y + float(active_location_runtime.get_current_floor()) * 3.2 + 0.1
	return base_position

func _add_hex_to_surface(surface: SurfaceTool, hex: Vector2i, elevation: float) -> void:
	var centre_elevation := terrain_data.WATER_SURFACE_ELEVATION if terrain_data.terrain_for_hex(hex) == "water" else elevation
	var centre := HexGrid.axial_to_world(hex, HEX_RADIUS, centre_elevation)
	var corners := HexGrid.corner_offsets(HEX_RADIUS)
	for index in range(HexGrid.SIDE_COUNT):
		var next_index := (index + 1) % HexGrid.SIDE_COUNT
		var next_vertex := Vector3(corners[next_index].x, terrain_data.shared_vertex_elevation(hex, next_index), corners[next_index].y)
		var current_vertex := Vector3(corners[index].x, terrain_data.shared_vertex_elevation(hex, index), corners[index].y)
		surface.set_normal(Vector3.UP)
		surface.add_vertex(centre)
		surface.add_vertex(HexGrid.axial_to_world(hex, HEX_RADIUS) + next_vertex)
		surface.add_vertex(HexGrid.axial_to_world(hex, HEX_RADIUS) + current_vertex)

func _add_chunk_locations(parent: Node3D, chunk: Vector2i) -> void:
	var chunk_min := chunk * CHUNK_SIZE
	for location in terrain_data.locations:
		if not terrain_data.is_location_marker_visible(location):
			continue
		var hex := Vector2i(int(location.get("q", 8)), int(location.get("r", 24)))
		if hex.x < chunk_min.x or hex.x >= chunk_min.x + CHUNK_SIZE or hex.y < chunk_min.y or hex.y >= chunk_min.y + CHUNK_SIZE:
			continue
		var marker := MeshInstance3D.new()
		marker.name = "POI_" + String(location.get("id", "site"))
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.28
		mesh.bottom_radius = 0.28
		mesh.height = 1.0
		mesh.radial_segments = 8
		marker.mesh = mesh
		marker.material_override = _material(_location_colour(String(location.get("kind", ""))))
		var position := HexGrid.axial_to_world(hex, HEX_RADIUS, terrain_data.elevation_for_hex(hex))
		marker.position = position + Vector3(0.0, 1.5, 0.0)
		parent.add_child(marker)
		var label := Label3D.new()
		label.text = String(location.get("name", location.get("id", "Site")))
		label.font_size = 34
		label.pixel_size = 0.012
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.modulate = Color("#fff0d0")
		label.outline_size = 7
		label.outline_modulate = Color("#17212a")
		label.position = position + Vector3(0.0, 3.0, 0.0)
		parent.add_child(label)

func _location_colour(kind: String) -> Color:
	match kind:
		"capital", "dwarven_capital", "elven_capital": return Color("#f0ce79")
		"town", "village", "village_mine", "starting_village": return Color("#e8d7a9")
		"farmstead": return Color("#9bc17c")
		"fort": return Color("#d97861")
		"goblin_camp", "orc_stronghold": return Color("#d68b65")
		"dungeon", "haunted_house", "chapterhouse", "dragon_lair": return Color("#bd91d2")
		_: return Color("#a9c0cb")

static func _chunk_key(chunk: Vector2i) -> String:
	return "%d,%d" % [chunk.x, chunk.y]

func _process_chunk_stream_queue() -> void:
	if _chunk_build_in_progress:
		return
	if _pending_chunk_queue.is_empty():
		_prune_stale_chunks()
		return
	var chunk: Vector2i = _pending_chunk_queue.pop_front()
	var key := _chunk_key(chunk)
	if not _wanted_chunk_keys.has(key) or chunk_nodes.has(key):
		return
	_chunk_build_in_progress = true
	_chunk_building_key = key
	var built_chunk: Node3D = await _build_chunk(chunk)
	_chunk_build_in_progress = false
	_chunk_building_key = ""
	if is_instance_valid(built_chunk):
		if _wanted_chunk_keys.has(key):
			chunk_nodes[key] = built_chunk
			built_chunk.visible = true
		else:
			built_chunk.queue_free()
	if _pending_chunk_queue.is_empty():
		_prune_stale_chunks()



func _prune_stale_chunks() -> void:
	if _chunk_build_in_progress or not _pending_chunk_queue.is_empty():
		return
	var stale: Array[String] = []
	for key in chunk_nodes:
		if not _wanted_chunk_keys.has(key):
			stale.append(String(key))
	for key in stale:
		var node: Node = chunk_nodes[key]
		if is_instance_valid(node):
			node.queue_free()
		chunk_nodes.erase(key)

