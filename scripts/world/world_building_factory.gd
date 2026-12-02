class_name WorldBuildingFactory
extends RefCounted
## Shared procedural building presentation.
## Location/settlement scripts provide definitions; this factory owns construction.

const HEX_RADIUS: float = HexGrid.DEFAULT_RADIUS_M
const DOOR_PRESENTER_SCRIPT = preload("res://scripts/world/campaign2_door_presenter.gd")

const ARCHETYPES := {
	"cottage": {
		"width": 13.0, "depth": 12.0, "wall_height": 3.1, "roof_rise": 1.95,
		"foundation_colour": "#81796d", "floor_colour": "#40291c",
		"wall_colour": "#c5ae86", "timber_colour": "#68462d",
		"door_colour": "#40291c", "roof_colour": "#424a47",
		"glass_colour": "#52717a", "roof_style": "gable"
	},
	"shop": {
		"width": 15.0, "depth": 13.0, "wall_height": 3.4, "roof_rise": 2.0,
		"foundation_colour": "#81796d", "floor_colour": "#40291c",
		"wall_colour": "#c5ae86", "timber_colour": "#68462d",
		"door_colour": "#40291c", "roof_colour": "#424a47",
		"glass_colour": "#52717a", "roof_style": "gable"
	},
	"chapel": {
		"width": 15.0, "depth": 21.0, "wall_height": 4.2, "roof_rise": 2.8,
		"foundation_colour": "#81796d", "floor_colour": "#514638",
		"wall_colour": "#b9b3a3", "timber_colour": "#55483b",
		"door_colour": "#34271f", "roof_colour": "#454b50",
		"glass_colour": "#52717a", "roof_style": "gable"
	},
	"barn": {
		"width": 18.0, "depth": 14.0, "wall_height": 3.5, "roof_rise": 2.2,
		"foundation_colour": "#716b5c", "floor_colour": "#493323",
		"wall_colour": "#8c6846", "timber_colour": "#54351f",
		"door_colour": "#382719", "roof_colour": "#48443a",
		"glass_colour": "#52717a", "roof_style": "gable"
	},
	"manor": {
		"width": 21.0, "depth": 18.0, "wall_height": 4.0, "roof_rise": 2.5,
		"foundation_colour": "#81796d", "floor_colour": "#40291c",
		"wall_colour": "#c5ae86", "timber_colour": "#68462d",
		"door_colour": "#40291c", "roof_colour": "#424a47",
		"glass_colour": "#52717a", "roof_style": "gable"
	},
	"inn": {
		"width": 19.0, "depth": 17.0, "wall_height": 3.8, "roof_rise": 2.3,
		"foundation_colour": "#716b5c", "floor_colour": "#493323",
		"wall_colour": "#a98560", "timber_colour": "#54351f",
		"door_colour": "#382719", "roof_colour": "#48443a",
		"glass_colour": "#52717a", "roof_style": "gable"
	},
	"guardhouse": {
		"width": 17.0, "depth": 15.0, "wall_height": 4.0, "roof_rise": 2.0,
		"foundation_colour": "#77766f", "floor_colour": "#514638",
		"wall_colour": "#aaa99f", "timber_colour": "#514b43",
		"door_colour": "#34271f", "roof_colour": "#454b50",
		"glass_colour": "#52717a", "roof_style": "gable"
	},
	"smithy": {
		"width": 16.0, "depth": 14.0, "wall_height": 3.6, "roof_rise": 2.0,
		"foundation_colour": "#716b5c", "floor_colour": "#493323",
		"wall_colour": "#8c6846", "timber_colour": "#54351f",
		"door_colour": "#382719", "roof_colour": "#48443a",
		"glass_colour": "#52717a", "roof_style": "gable"
	},
	"mine_entrance": {
		"width": 15.0, "depth": 13.0, "wall_height": 3.2, "roof_rise": 1.6,
		"foundation_colour": "#555b5c", "floor_colour": "#343638",
		"wall_colour": "#777b78", "timber_colour": "#514638",
		"door_colour": "#302a22", "roof_colour": "#424547",
		"glass_colour": "#52717a", "roof_style": "none"
	},
	"hut": {
		"width": 10.0, "depth": 8.5, "wall_height": 2.8, "roof_rise": 1.5,
		"foundation_colour": "#665a46", "floor_colour": "#493323",
		"wall_colour": "#8b7955", "timber_colour": "#4e3825",
		"door_colour": "#382719", "roof_colour": "#62523a",
		"glass_colour": "#52717a", "roof_style": "gable"
	},
	"hut_large": {
		"width": 14.0, "depth": 11.5, "wall_height": 3.2, "roof_rise": 1.8,
		"foundation_colour": "#665a46", "floor_colour": "#493323",
		"wall_colour": "#765c3d", "timber_colour": "#38291e",
		"door_colour": "#30251c", "roof_colour": "#493a2c",
		"glass_colour": "#52717a", "roof_style": "gable"
	},
	"campfire": {
		"width": 3.5, "depth": 3.5, "wall_height": 1.8, "roof_rise": 0.0,
		"foundation_colour": "#625b50", "floor_colour": "#343638",
		"wall_colour": "#e36c2f", "timber_colour": "#493020",
		"door_colour": "#302a22", "roof_colour": "#424547",
		"glass_colour": "#52717a", "roof_style": "none"
	}
}

const KIND_TO_ARCHETYPE := {
	"house": "cottage",
	"cottage": "cottage",
	"shop": "shop",
	"general_store": "shop",
	"chapel": "chapel",
	"barn": "barn",
	"manor": "manor",
	"foremans_hall": "manor",
	"bunkhouse": "cottage",
	"reeve_house": "cottage",
	"guildhouse": "shop",
	"inn": "inn",
	"guardhouse": "guardhouse",
	"smithy": "smithy",
	"mine_entrance": "mine_entrance",
	"hut": "hut",
	"hut_large": "hut_large",
	"campfire": "campfire"
}

## Returns null for an invalid/unsupported definition instead of silently
## creating a misleading generic house.
static func create_building(parent: Node3D, settlement: Dictionary, definition: Dictionary) -> Node3D:
	if parent == null or definition.is_empty():
		return null
	var building_id := String(definition.get("id", "")).strip_edges()
	if building_id.is_empty():
		return null

	var archetype := _resolve_archetype(definition)
	if not ARCHETYPES.has(archetype):
		return null
	var config: Dictionary = ARCHETYPES[archetype].duplicate(true)
	var overrides: Variant = definition.get("dimensions", {})
	if overrides is Dictionary:
		for key in ["width", "depth", "wall_height", "roof_rise"]:
			if overrides.has(key):
				config[key] = float(overrides[key])
	var material_overrides: Variant = definition.get("materials", {})
	if material_overrides is Dictionary:
		for key in ["foundation_colour", "floor_colour", "wall_colour", "timber_colour", "door_colour", "roof_colour", "glass_colour"]:
			if material_overrides.has(key) and material_overrides[key] is String:
				config[key] = String(material_overrides[key])
	if float(config.width) <= 2.0 or float(config.depth) <= 2.0 or float(config.wall_height) <= 1.5:
		return null
	if definition.has("footprint_geometry") and not _is_valid_explicit_footprint(definition.get("footprint_geometry", {})):
		return null

	var centre := _read_hex(definition.get("center", {}))
	var root := Node3D.new()
	root.name = String(definition.get("node_name", building_id))
	root.position = HexGrid.axial_to_world(centre, HEX_RADIUS)
	root.rotation.y = 0.0 if definition.has("footprint_geometry") else deg_to_rad(float(definition.get("rotation_degrees", -30.0)))
	parent.add_child(root)

	if archetype == "mine_entrance":
		_build_mine_portal(root, config, definition)
	elif archetype == "campfire":
		_build_campfire(root, config)
	elif definition.has("footprint_geometry"):
		_build_explicit_footprint(root, config, definition, definition.get("footprint_geometry", {}))
		_build_roof(root, config)
	else:
		_build_shell(root, config, definition)
		if bool(definition.get("door_enabled", true)) and definition.has("door"):
			_build_entrance(root, config, definition)
		_build_windows(root, config, definition)
		_build_roof(root, config)
		if _has_feature(definition, "fireplace"):
			_build_fireplace(root, config)

	root.set_meta("settlement_id", String(settlement.get("id", "")))
	root.set_meta("building_id", building_id)
	root.set_meta("archetype", archetype)
	root.set_meta("source_door_hex", _read_hex(definition.get("door", {})))
	return root

## Bind every chunk-owned door visual to the one authoritative door at its
## authored world hex. This is called after simulation registration completes.
static func bind_door_presentations(parent: Node, registry: BuildingRegistry) -> int:
	if parent == null or registry == null:
		return 0
	var bound := 0
	for node in parent.find_children("*", "Node", true, false):
		if node.has_method("bind_to_registry") and node is Campaign2DoorPresenter:
			if node.bind_to_registry(registry, "", 2):
				bound += 1
	return bound


static func supports_definition(definition: Dictionary) -> bool:
	if String(definition.get("id", "")).strip_edges().is_empty():
		return false
	return ARCHETYPES.has(_resolve_archetype(definition))

static func archetype_ids() -> Array[String]:
	var result: Array[String] = []
	for key in ARCHETYPES:
		result.append(String(key))
	return result

static func _resolve_archetype(definition: Dictionary) -> String:
	var explicit := String(definition.get("archetype", definition.get("style", ""))).to_lower().strip_edges()
	if not explicit.is_empty():
		if explicit in ["timber_cottage", "stone_cottage"]:
			return "cottage"
		return explicit if ARCHETYPES.has(explicit) else ""
	var kind := String(definition.get("kind", "house")).to_lower().strip_edges()
	return String(KIND_TO_ARCHETYPE.get(kind, ""))

static func _build_explicit_footprint(root: Node3D, config: Dictionary, definition: Dictionary, geometry: Dictionary) -> void:
	# Source-authored axial masks take precedence over the rectangular archetype
	# shell. Archetype dimensions still control wall height and roof scale.
	var floor_hexes: Dictionary = {}
	var wall_hexes: Dictionary = {}
	for value in geometry.get("floor_hexes", []):
		var hex := _footprint_hex(value)
		floor_hexes[hex] = true
	for value in geometry.get("wall_hexes", []):
		var hex := _footprint_hex(value)
		if not floor_hexes.has(hex):
			wall_hexes[hex] = true
	var origin := _read_hex(definition.get("center", {}))
	var origin_world := HexGrid.axial_to_world(origin, HEX_RADIUS)
	var foundation := _material(Color(config.foundation_colour))
	var floor_material := _material(Color(config.floor_colour))
	var plaster := _material(Color(config.wall_colour))
	var timber := _material(Color(config.timber_colour))
	var wall_height := float(config.wall_height)
	var sorted_floor: Array = floor_hexes.keys()
	sorted_floor.sort_custom(_footprint_hex_less)
	for hex_variant in sorted_floor:
		var hex: Vector2i = hex_variant
		var local_position := HexGrid.axial_to_world(hex, HEX_RADIUS) - origin_world
		var foundation_mesh := CylinderMesh.new()
		foundation_mesh.top_radius = HEX_RADIUS * 0.99
		foundation_mesh.bottom_radius = HEX_RADIUS * 0.99
		foundation_mesh.height = 0.36
		foundation_mesh.radial_segments = 6
		var foundation_node := MeshInstance3D.new()
		foundation_node.name = "FootprintFoundation_%d_%d" % [hex.x, hex.y]
		foundation_node.mesh = foundation_mesh
		foundation_node.position = local_position + Vector3.UP * 0.18
		foundation_node.material_override = foundation
		root.add_child(foundation_node)
		var floor_mesh := CylinderMesh.new()
		floor_mesh.top_radius = HEX_RADIUS * 0.94
		floor_mesh.bottom_radius = HEX_RADIUS * 0.94
		floor_mesh.height = 0.12
		floor_mesh.radial_segments = 6
		var floor_node := MeshInstance3D.new()
		floor_node.name = "FootprintFloor_%d_%d" % [hex.x, hex.y]
		floor_node.mesh = floor_mesh
		floor_node.position = local_position + Vector3.UP * 0.40
		floor_node.material_override = floor_material
		root.add_child(floor_node)

	var wall_edges: Dictionary = {}
	for floor_variant in sorted_floor:
		var floor_hex: Vector2i = floor_variant
		for neighbour in HexGrid.neighbors(floor_hex):
			if not wall_hexes.has(neighbour):
				continue
			var edge_key := "%d,%d|%d,%d" % [floor_hex.x, floor_hex.y, neighbour.x, neighbour.y]
			if wall_edges.has(edge_key):
				continue
			wall_edges[edge_key] = true
			var inside_world := HexGrid.axial_to_world(floor_hex, HEX_RADIUS)
			var outside_world := HexGrid.axial_to_world(neighbour, HEX_RADIUS)
			var normal := (outside_world - inside_world).normalized()
			var midpoint := (inside_world + outside_world) * 0.5 - origin_world
			_add_footprint_wall_face(root, "FootprintWall_%d_%d_%d_%d" % [floor_hex.x, floor_hex.y, neighbour.x, neighbour.y], midpoint, normal, wall_height, plaster, timber)
	for edge_variant in geometry.get("shared_wall_edges", []):
		if not edge_variant is Dictionary:
			continue
		var edge: Dictionary = edge_variant
		var inside_a := _footprint_hex(edge.get("inside_hex_a", {}))
		var inside_b := _footprint_hex(edge.get("inside_hex_b", {}))
		if inside_a.x == 2147483647 or inside_b.x == 2147483647:
			continue
		var edge_a_world := HexGrid.axial_to_world(inside_a, HEX_RADIUS)
		var edge_b_world := HexGrid.axial_to_world(inside_b, HEX_RADIUS)
		var edge_normal := (edge_b_world - edge_a_world).normalized()
		var edge_midpoint := (edge_a_world + edge_b_world) * 0.5 - origin_world
		_add_footprint_wall_face(root, "FootprintSharedWall_%d_%d_%d_%d" % [inside_a.x, inside_a.y, inside_b.x, inside_b.y], edge_midpoint, edge_normal, wall_height, plaster, timber)

	var door_records: Variant = geometry.get("doors", [])
	if door_records is Array and not door_records.is_empty():
		for index in range(door_records.size()):
			var door_record: Variant = door_records[index]
			if not door_record is Dictionary:
				continue
			var door_data: Dictionary = door_record
			var door_hex := _footprint_hex(door_data.get("position", {}))
			var door_side := String(door_data.get("side", definition.get("door_side", "east"))).to_lower()
			var node_prefix := "FootprintDoor" if index == 0 else "FootprintDoor_%d" % index
			_add_explicit_footprint_door(root, node_prefix, door_hex, door_side, origin_world, config)
	elif geometry.has("door") or definition.has("door"):
		var door_hex := _footprint_hex(geometry.get("door", definition.get("door", {})))
		if floor_hexes.has(door_hex):
			_add_explicit_footprint_door(
				root,
				"FootprintDoor",
				door_hex,
				String(definition.get("door_side", "east")).to_lower(),
				origin_world,
				config
			)


static func _add_explicit_footprint_door(
	root: Node3D,
	node_prefix: String,
	door_hex: Vector2i,
	door_side: String,
	origin_world: Vector3,
	config: Dictionary
) -> void:
	var outward := Vector3.RIGHT
	match door_side:
		"west":
			outward = Vector3.LEFT
		"north":
			outward = Vector3.FORWARD
		"south":
			outward = Vector3.BACK
	var door_local := HexGrid.axial_to_world(door_hex, HEX_RADIUS) - origin_world
	var presenter := DOOR_PRESENTER_SCRIPT.new() as Campaign2DoorPresenter
	presenter.name = node_prefix + "Presentation"
	presenter.position = door_local + outward * (HEX_RADIUS * 0.72)
	root.add_child(presenter)
	presenter.configure_visual(
		door_hex,
		door_side,
		1.25,
		2.75,
		Color(config.timber_colour),
		Color(config.door_colour)
	)

static func _add_footprint_wall_face(root: Node3D, node_prefix: String, midpoint: Vector3, normal: Vector3, wall_height: float, plaster: Material, timber: Material) -> void:
	var tangent := Vector3(-normal.z, 0.0, normal.x)
	var wall_centre := midpoint + Vector3.UP * (wall_height * 0.5 + 0.4)
	var wall := _add_box(root, node_prefix, wall_centre, Vector3(HEX_RADIUS * 1.015, wall_height, 0.18), plaster)
	wall.rotation.y = atan2(-tangent.z, tangent.x)
	var beam_height := 0.16
	var top_beam := _add_box(root, node_prefix + "_Top", wall_centre + Vector3.UP * (wall_height * 0.5 - beam_height * 0.5), Vector3(HEX_RADIUS * 1.04, beam_height, 0.22), timber)
	top_beam.rotation.y = wall.rotation.y
	var bottom_beam := _add_box(root, node_prefix + "_Base", wall_centre - Vector3.UP * (wall_height * 0.5 - beam_height * 0.5), Vector3(HEX_RADIUS * 1.04, beam_height, 0.22), timber)
	bottom_beam.rotation.y = wall.rotation.y

static func _is_valid_explicit_footprint(value: Variant) -> bool:
	if not value is Dictionary or String(value.get("mode", "")) != "explicit_axial_mask":
		return false
	var floor_values: Variant = value.get("floor_hexes", null)
	var wall_values: Variant = value.get("wall_hexes", null)
	if not floor_values is Array or not wall_values is Array or floor_values.is_empty():
		return false
	var floor_lookup: Dictionary = {}
	for hex_value in floor_values:
		var hex := _footprint_hex(hex_value)
		if hex.x == 2147483647 or hex.y == 2147483647:
			return false
		floor_lookup[hex] = true
	for hex_value in wall_values:
		var hex := _footprint_hex(hex_value)
		if hex.x == 2147483647 or hex.y == 2147483647:
			return false
	var doors: Variant = value.get("doors", [])
	if not doors is Array:
		return false
	for door_variant in doors:
		if not door_variant is Dictionary:
			return false
		var door_data: Dictionary = door_variant
		var door_hex := _footprint_hex(door_data.get("position", {}))
		var door_side := String(door_data.get("side", "")).to_lower()
		if not floor_lookup.has(door_hex) or door_side not in ["north", "south", "east", "west"]:
			return false
	if value.has("door"):
		var primary_door := _footprint_hex(value.get("door", {}))
		if not floor_lookup.has(primary_door):
			return false
	return true

static func _footprint_hex(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Dictionary and value.has("q") and value.has("r"):
		var q_value: Variant = value.q
		var r_value: Variant = value.r
		if typeof(q_value) in [TYPE_INT, TYPE_FLOAT] and typeof(r_value) in [TYPE_INT, TYPE_FLOAT]:
			return Vector2i(int(q_value), int(r_value))
	return Vector2i(2147483647, 2147483647)

static func _footprint_hex_less(a: Vector2i, b: Vector2i) -> bool:
	return a.x < b.x if a.x != b.x else a.y < b.y

static func _build_shell(root: Node3D, config: Dictionary, definition: Dictionary) -> void:
	var width := float(config.width)
	var depth := float(config.depth)
	var height := float(config.wall_height)
	var foundation := _material(Color(config.foundation_colour))
	var floor := _material(Color(config.floor_colour))
	var plaster := _material(Color(config.wall_colour))
	var timber := _material(Color(config.timber_colour))
	_add_box(root, "Foundation", Vector3(0.0, 0.18, 0.0), Vector3(width + 0.2, 0.36, depth + 0.2), foundation)
	_add_box(root, "Floor", Vector3(0.0, 0.40, 0.0), Vector3(width - 0.6, 0.12, depth - 0.6), floor)

	var has_door := definition.has("door") and bool(definition.get("door_enabled", true))
	var door_side := _resolve_door_side(definition) if has_door else ""
	var wall_span := depth if door_side in ["east", "west"] else width
	var door_width := clampf(float(definition.get("door_width", 2.1)), 0.8, wall_span * 0.45)
	var half_width := width * 0.5
	var half_depth := depth * 0.5
	var door_local := root.to_local(HexGrid.axial_to_world(_read_hex(definition["door"]), HEX_RADIUS)) if has_door else Vector3.ZERO
	var max_door_offset := maxf(0.0, (wall_span - door_width) * 0.5)
	var north_south_offset := clampf(door_local.x, -max_door_offset, max_door_offset)
	var east_west_offset := clampf(door_local.z, -max_door_offset, max_door_offset)
	_add_side(root, "NorthWall", Vector3(0.0, height * 0.5 + 0.4, -half_depth), width, 0.34, height, door_side == "north", door_width, plaster, timber, false, north_south_offset)
	_add_side(root, "SouthWall", Vector3(0.0, height * 0.5 + 0.4, half_depth), width, 0.34, height, door_side == "south", door_width, plaster, timber, false, north_south_offset)
	_add_side(root, "WestWall", Vector3(-half_width, height * 0.5 + 0.4, 0.0), depth, 0.34, height, door_side == "west", door_width, plaster, timber, true, east_west_offset)
	_add_side(root, "EastWall", Vector3(half_width, height * 0.5 + 0.4, 0.0), depth, 0.34, height, door_side == "east", door_width, plaster, timber, true, east_west_offset)

static func _add_side(
	parent: Node3D,
	label: String,
	centre: Vector3,
	length: float,
	thickness: float,
	height: float,
	has_door: bool,
	door_width: float,
	plaster: Material,
	timber: Material,
	along_z: bool = false,
	door_offset: float = 0.0
) -> void:
	if has_door:
		var max_offset := maxf(0.0, (length - door_width) * 0.5)
		var clamped_offset := clampf(door_offset, -max_offset, max_offset)
		var first_length := length * 0.5 + clamped_offset - door_width * 0.5
		var second_length := length - door_width - first_length
		if first_length > 0.05:
			var first_along := -length * 0.5 + first_length * 0.5
			var first_centre := centre + (Vector3(0.0, 0.0, first_along) if along_z else Vector3(first_along, 0.0, 0.0))
			_add_wall_segment(parent, label + "A", first_centre, Vector3(thickness, height, first_length) if along_z else Vector3(first_length, height, thickness), plaster, timber)
		if second_length > 0.05:
			var second_along := length * 0.5 - second_length * 0.5
			var second_centre := centre + (Vector3(0.0, 0.0, second_along) if along_z else Vector3(second_along, 0.0, 0.0))
			_add_wall_segment(parent, label + "B", second_centre, Vector3(thickness, height, second_length) if along_z else Vector3(second_length, height, thickness), plaster, timber)
		var lintel_height := maxf(0.0, height - 2.75)
		if lintel_height > 0.05:
			var lintel_size := Vector3(thickness, lintel_height, door_width) if along_z else Vector3(door_width, lintel_height, thickness)
			var lintel_centre := centre + (Vector3(0.0, 0.0, clamped_offset) if along_z else Vector3(clamped_offset, 0.0, 0.0)) + Vector3.UP * (height * 0.5 - lintel_height * 0.5)
			_add_box(parent, label + "_DoorLintel", lintel_centre, lintel_size, plaster)
	else:
		_add_wall_segment(parent, label, centre, Vector3(thickness, height, length) if along_z else Vector3(length, height, thickness), plaster, timber)

static func _add_wall_segment(parent: Node3D, label: String, centre: Vector3, size: Vector3, plaster: Material, timber: Material) -> void:
	_add_box(parent, label + "_Plaster", centre, size, plaster)
	var beam_height := 0.18
	_add_box(parent, label + "_TopBeam", centre + Vector3(0.0, size.y * 0.5 - beam_height * 0.5, 0.0), Vector3(size.x, beam_height, size.z + 0.04), timber)
	_add_box(parent, label + "_BottomBeam", centre - Vector3(0.0, size.y * 0.5 - beam_height * 0.5, 0.0), Vector3(size.x, beam_height, size.z + 0.04), timber)

static func _resolve_door_side(definition: Dictionary) -> String:
	var side := String(definition.get("door_side", "")).to_lower()
	if side in ["north", "south", "east", "west"]:
		return side
	if definition.has("door"):
		var centre := _read_hex(definition.get("center", Vector2i.ZERO))
		var door_hex := _read_hex(definition["door"])
		var delta := door_hex - centre
		if absi(delta.x) >= absi(delta.y) and delta.x != 0:
			return "east" if delta.x > 0 else "west"
		if delta.y != 0:
			return "south" if delta.y > 0 else "north"
	return "east"


static func _build_entrance(root: Node3D, config: Dictionary, definition: Dictionary) -> void:
	var side := _resolve_door_side(definition)
	var width := float(config.width)
	var depth := float(config.depth)
	var half_width := width * 0.5
	var half_depth := depth * 0.5
	var outward := Vector3.RIGHT if side == "east" else (Vector3.LEFT if side == "west" else (Vector3.FORWARD if side == "north" else Vector3.BACK))
	var door_span := depth if side in ["east", "west"] else width
	var frame_width := clampf(float(definition.get("door_width", 2.1)), 0.8, door_span * 0.45)
	var door_hex := _read_hex(definition["door"])
	var door_local := root.to_local(HexGrid.axial_to_world(door_hex, HEX_RADIUS))
	var max_door_offset := maxf(0.0, (door_span - frame_width) * 0.5)
	if side in ["east", "west"]:
		door_local.z = clampf(door_local.z, -max_door_offset, max_door_offset)
	else:
		door_local.x = clampf(door_local.x, -max_door_offset, max_door_offset)
	match side:
		"east": door_local.x = half_width
		"west": door_local.x = -half_width
		"north": door_local.z = -half_depth
		"south": door_local.z = half_depth
	var presenter := DOOR_PRESENTER_SCRIPT.new() as Campaign2DoorPresenter
	presenter.name = "DoorPresentation"
	presenter.position = door_local + outward * 0.13
	root.add_child(presenter)
	presenter.configure_visual(
		door_hex,
		side,
		frame_width,
		2.75,
		Color(config.timber_colour),
		Color(config.door_colour),
		_has_feature(definition, "double_door")
	)
	var step_size := Vector3(1.5, 0.3, 2.6) if side in ["east", "west"] else Vector3(2.6, 0.3, 1.5)
	_add_box(root, "PorchStep", door_local + outward * 0.75 + Vector3(0.0, 0.22, 0.0), step_size, _material(Color(config.foundation_colour)))

static func _build_windows(root: Node3D, config: Dictionary, definition: Dictionary) -> void:
	var count := maxi(0, int(definition.get("windows_per_side", 2)))
	var glass := _material(Color(config.glass_colour), 0.22)
	var timber := _material(Color(config.timber_colour))
	var width := float(config.width)
	var depth := float(config.depth)
	var height := float(config.wall_height)
	for side in ["north", "south", "west", "east"]:
		if definition.has("door") and bool(definition.get("door_enabled", true)) and side == _resolve_door_side(definition):
			continue
		var along_z: bool = side in ["west", "east"]
		var span := depth if along_z else width
		for index in range(count):
			var t := (float(index) + 1.0) / (float(count) + 1.0)
			var local := (t - 0.5) * (span - 2.0)
			var centre := Vector3(local, height * 0.67 + 0.4, -depth * 0.5 - 0.12) if side == "north" else Vector3(local, height * 0.67 + 0.4, depth * 0.5 + 0.12)
			if side == "west":
				centre = Vector3(-width * 0.5 - 0.12, height * 0.67 + 0.4, local)
			elif side == "east":
				centre = Vector3(width * 0.5 + 0.12, height * 0.67 + 0.4, local)
			var size := Vector3(1.45, 1.05, 0.08) if not along_z else Vector3(0.08, 1.05, 1.45)
			_add_box(root, "Window_%s_%d_Glass" % [side, index], centre, size, glass)
			var lintel_size := Vector3(size.x + 0.25, 0.16, size.z + 0.12)
			_add_box(root, "Window_%s_%d_Lintel" % [side, index], centre + Vector3.UP * 0.62, lintel_size, timber)

static func _build_roof(root: Node3D, config: Dictionary) -> void:
	if String(config.get("roof_style", "gable")) != "gable":
		return
	var width := float(config.width)
	var depth := float(config.depth)
	var rise := float(config.roof_rise)
	var half_run := width * 0.5 + 0.35
	var slope_length := Vector2(half_run, rise).length()
	var angle := atan2(rise, half_run)
	var roof := _material(Color(config.roof_colour))
	var ridge := _material(Color(config.timber_colour))
	var y := float(config.wall_height) + 0.4 + rise * 0.5
	var left := _add_box(root, "RoofLeftSlope", Vector3(-half_run * 0.5, y, 0.0), Vector3(slope_length, 0.3, depth + 0.8), roof)
	left.rotation.z = angle
	var right := _add_box(root, "RoofRightSlope", Vector3(half_run * 0.5, y, 0.0), Vector3(slope_length, 0.3, depth + 0.8), roof)
	right.rotation.z = -angle
	_add_box(root, "RoofRidge", Vector3(0.0, float(config.wall_height) + 0.4 + rise, 0.0), Vector3(0.3, 0.3, depth + 0.9), ridge)

static func _build_mine_portal(root: Node3D, config: Dictionary, definition: Dictionary) -> void:
	# A mine entrance is a cut portal in a rock face, not a timber house.
	# Keep the opening visually dark and frame it with stone piers and heavy
	# timber supports so the streamed exterior reads as a mine mouth.
	var width := float(config.width)
	var depth := float(config.depth)
	var height := float(config.wall_height) + 1.2
	var stone := _material(Color(config.wall_colour))
	var foundation := _material(Color(config.foundation_colour))
	var timber := _material(Color(config.timber_colour))
	var darkness := _material(Color("#101214"), 1.0)
	_add_box(root, "MineApron", Vector3(0.0, 0.18, 0.0), Vector3(width + 1.0, 0.36, depth + 1.0), foundation)
	var portal_local := Vector3(0.0, 0.0, depth * 0.5)
	var portal_hex := Vector2i.ZERO
	if definition.has("door"):
		portal_hex = _read_hex(definition["door"])
		portal_local = root.to_local(HexGrid.axial_to_world(portal_hex, HEX_RADIUS))
	var portal_x := portal_local.x
	var portal_z := portal_local.z
	var pier_width := 2.2
	var opening_width := width - pier_width * 2.0
	_add_box(root, "MineRockLeft", Vector3(portal_x - width * 0.5 + pier_width * 0.5, height * 0.5 + 0.35, portal_z), Vector3(pier_width, height, 1.25), stone)
	_add_box(root, "MineRockRight", Vector3(portal_x + width * 0.5 - pier_width * 0.5, height * 0.5 + 0.35, portal_z), Vector3(pier_width, height, 1.25), stone)
	_add_box(root, "MineRockLintel", Vector3(portal_x, height + 0.15, portal_z), Vector3(opening_width, 1.0, 1.45), stone)
	_add_box(root, "MineDarkOpening", Vector3(portal_x, 2.0, portal_z + 0.08), Vector3(opening_width - 0.3, 3.2, 0.12), darkness)
	_add_box(root, "MineTimberLeft", Vector3(portal_x - opening_width * 0.5 + 0.16, 2.05, portal_z + 0.22), Vector3(0.28, 3.8, 0.3), timber)
	_add_box(root, "MineTimberRight", Vector3(portal_x + opening_width * 0.5 - 0.16, 2.05, portal_z + 0.22), Vector3(0.28, 3.8, 0.3), timber)
	_add_box(root, "MineTimberHeader", Vector3(portal_x, 3.9, portal_z + 0.22), Vector3(opening_width, 0.3, 0.3), timber)
	_add_box(root, "MineThreshold", Vector3(portal_x, 0.42, portal_z + 0.65), Vector3(opening_width, 0.22, 1.4), foundation)
	if definition.has("door"):
		var presenter := DOOR_PRESENTER_SCRIPT.new() as Campaign2DoorPresenter
		presenter.name = "DoorPresentation"
		presenter.position = portal_local + Vector3(0.0, 0.0, 0.22)
		root.add_child(presenter)
		presenter.configure_visual(
			_read_hex(definition["door"]),
			"north",
			opening_width - 0.3,
			3.2,
			Color(config.timber_colour),
			Color("#302a22")
		)

static func _build_campfire(root: Node3D, config: Dictionary) -> void:
	var stone := _material(Color(config.foundation_colour))
	var timber := _material(Color(config.timber_colour))
	var flame := _material(Color(config.wall_colour), 0.45)
	for index in range(8):
		var angle := TAU * float(index) / 8.0
		var rock := _add_box(root, "FireStone_%02d" % index, Vector3(cos(angle) * 1.05, 0.22, sin(angle) * 1.05), Vector3(0.72, 0.42, 0.58), stone)
		rock.rotation.y = angle
	var log_a := _add_box(root, "FireLogA", Vector3(0.0, 0.48, 0.0), Vector3(1.65, 0.18, 0.22), timber)
	log_a.rotation.y = deg_to_rad(35.0)
	var log_b := _add_box(root, "FireLogB", Vector3(0.0, 0.50, 0.0), Vector3(1.55, 0.18, 0.22), timber)
	log_b.rotation.y = deg_to_rad(-35.0)
	var fire := MeshInstance3D.new()
	fire.name = "Flame"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.08
	cone.bottom_radius = 0.48
	cone.height = 1.25
	cone.radial_segments = 9
	fire.mesh = cone
	fire.position = Vector3(0.0, 1.0, 0.0)
	fire.material_override = flame
	root.add_child(fire)
	var light := OmniLight3D.new()
	light.name = "CampfireLight"
	light.position = Vector3(0.0, 1.0, 0.0)
	light.light_color = Color("#ff8a43")
	light.light_energy = 1.4
	light.omni_range = 8.0
	root.add_child(light)

static func _build_fireplace(root: Node3D, config: Dictionary) -> void:
	var stone := _material(Color(config.foundation_colour))
	var timber := _material(Color(config.timber_colour))
	var x := -float(config.width) * 0.36
	var z := -float(config.depth) * 0.36
	_add_box(root, "Chimney", Vector3(x, float(config.wall_height) + 1.2, z), Vector3(1.15, 3.1, 1.15), stone)
	_add_box(root, "FireplaceHearth", Vector3(x, 0.78, z - 0.95), Vector3(2.4, 0.55, 1.6), stone)
	_add_box(root, "FireplaceMantel", Vector3(x, 2.05, z - 1.55), Vector3(2.6, 0.20, 0.30), timber)

static func _has_feature(definition: Dictionary, feature: String) -> bool:
	var features: Variant = definition.get("features", [])
	return features is Array and features.has(feature)

static func _add_box(parent: Node3D, node_name: String, position: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	parent.add_child(instance)
	return instance

static func _material(colour: Color, roughness: float = 0.88) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	return material

static func _read_hex(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Dictionary:
		return Vector2i(int(value.get("q", 0)), int(value.get("r", 0)))
	return Vector2i.ZERO
