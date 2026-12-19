class_name WorldInteriorFeatureFactory
extends RefCounted
## Presents reusable interior features from authored data.
## Supports box furnishings, labels and reusable domestic bed forms. It does not
## own interaction, occupancy or simulation state.

const BED_TYPES := ["single", "double", "bunk"]

static func present(parent: Node3D, definition: Dictionary, materials: Dictionary) -> Node3D:
	if parent == null:
		return null
	var feature_id := String(definition.get("id", "")).strip_edges()
	var features: Variant = definition.get("features", [])
	if feature_id.is_empty() or not features is Array or features.is_empty():
		return null
	var validated: Array[Dictionary] = []
	var scene_resources: Dictionary = {}
	for item in features:
		if not item is Dictionary:
			return null
		var kind := String(item.get("kind", "box"))
		var item_name := String(item.get("name", "")).strip_edges()
		if item_name.is_empty():
			return null
		if kind == "box":
			var position: Variant = item.get("position")
			var size: Variant = item.get("size")
			var material_key := String(item.get("material", ""))
			if not position is Vector3 or not size is Vector3:
				return null
			if size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0:
				return null
			if not materials.has(material_key) or materials[material_key] == null:
				return null
		elif kind == "label":
			var position: Variant = item.get("position")
			if not position is Vector3 or String(item.get("text", "")).is_empty():
				return null
		elif kind == "scene":
			var scene_path := String(item.get("scene_path", "")).strip_edges()
			if not scene_path.begins_with("res://") or not ResourceLoader.exists(scene_path):
				return null
			if not item.get("position") is Vector3:
				return null
			var packed_scene := ResourceLoader.load(scene_path) as PackedScene
			if packed_scene == null:
				return null
			scene_resources[scene_path] = packed_scene
		elif kind == "bed":
			if not item.get("position") is Vector3:
				return null
			if not BED_TYPES.has(String(item.get("bed_type", "single"))):
				return null
			if not materials.has("timber") or materials["timber"] == null:
				return null
			if not materials.has("dark_wood") or materials["dark_wood"] == null:
				return null
			var width := float(item.get("width", 1.0 if String(item.get("bed_type", "single")) != "double" else 1.7))
			var length := float(item.get("length", 2.1))
			if width < 0.75 or width > 2.2 or length < 1.6 or length > 2.5:
				return null
		else:
			return null
		validated.append(item)
	var root := Node3D.new()
	root.name = feature_id
	for item in validated:
		var kind := String(item.get("kind", "box"))
		if kind == "label":
			var label := Label3D.new()
			label.name = String(item["name"])
			label.text = String(item["text"])
			label.position = item["position"]
			label.font_size = int(item.get("font_size", 24))
			label.outline_size = int(item.get("outline_size", 5))
			label.modulate = item.get("colour", Color(0.9, 0.82, 0.62))
			root.add_child(label)
		elif kind == "bed":
			_present_bed(root, item, materials)
		elif kind == "scene":
			var scene_path := String(item["scene_path"])
			var packed_scene: PackedScene = scene_resources[scene_path]
			var instance := packed_scene.instantiate() as Node3D
			if instance == null:
				return null
			instance.name = String(item["name"])
			instance.position = item["position"]
			instance.rotation_degrees = item.get("rotation_degrees", Vector3.ZERO)
			root.add_child(instance)
		else:
			var instance := MeshInstance3D.new()
			instance.name = String(item["name"])
			var mesh := BoxMesh.new()
			mesh.size = item["size"]
			instance.mesh = mesh
			instance.position = item["position"]
			instance.rotation_degrees = item.get("rotation_degrees", Vector3.ZERO)
			instance.material_override = materials[String(item["material"])]
			root.add_child(instance)
	parent.add_child(root)
	return root


static func _present_bed(parent: Node3D, definition: Dictionary, materials: Dictionary) -> void:
	var bed_type := String(definition.get("bed_type", "single"))
	var width := float(definition.get("width", 1.0 if bed_type != "double" else 1.7))
	var length := float(definition.get("length", 2.1))
	var origin: Vector3 = definition["position"]
	var timber: Material = materials["timber"]
	var dark_wood: Material = materials["dark_wood"]
	var blanket := StandardMaterial3D.new()
	blanket.albedo_color = definition.get("blanket_colour", Color(0.24, 0.34, 0.42))
	var linen := StandardMaterial3D.new()
	linen.albedo_color = definition.get("linen_colour", Color(0.88, 0.83, 0.70))
	var levels := 2 if bed_type == "bunk" else 1
	var bed_width := width
	for level in range(levels):
		var base_y := 0.34 + float(level) * 1.22
		var prefix := "Upper" if level == 1 else "Lower"
		_add_bed_box(parent, "%sBedFrame" % prefix, origin, Vector3(bed_width, 0.16, length), Vector3(0.0, base_y, 0.0), timber)
		_add_bed_box(parent, "%sMattress" % prefix, origin, Vector3(bed_width - 0.12, 0.18, length - 0.16), Vector3(0.0, base_y + 0.15, 0.0), linen)
		_add_bed_box(parent, "%sBlanket" % prefix, origin, Vector3(bed_width - 0.14, 0.075, length * 0.58), Vector3(0.0, base_y + 0.28, length * 0.18), blanket)
		_add_bed_box(parent, "%sHeadboard" % prefix, origin, Vector3(bed_width, 0.82, 0.12), Vector3(0.0, base_y + 0.40, -length * 0.46), dark_wood)
		_add_bed_box(parent, "%sFootboard" % prefix, origin, Vector3(bed_width, 0.42, 0.12), Vector3(0.0, base_y + 0.20, length * 0.46), timber)
		var pillow_count := 2 if bed_type == "double" else 1
		for pillow_index in range(pillow_count):
			var pillow_x := (float(pillow_index) - float(pillow_count - 1) * 0.5) * (bed_width * 0.42)
			_add_bed_box(parent, "%sPillow%d" % [prefix, pillow_index + 1], origin, Vector3(0.34, 0.09, 0.42), Vector3(pillow_x, base_y + 0.29, -length * 0.29), linen)
		if bed_type == "bunk":
			for side in [-1.0, 1.0]:
				_add_bed_box(parent, "BunkPost_%s_%s" % [prefix, "L" if side < 0.0 else "R"], origin, Vector3(0.11, 2.55, 0.11), Vector3(side * (bed_width * 0.5 - 0.05), 1.30, -length * 0.43), dark_wood)
			if level == 1:
				_add_bed_box(parent, "UpperSafetyRail", origin, Vector3(0.10, 0.30, length - 0.22), Vector3(bed_width * 0.5 - 0.05, base_y + 0.40, 0.0), dark_wood)
	if bed_type == "bunk":
		for rung in range(4):
			_add_bed_box(parent, "LadderRung%d" % rung, origin, Vector3(0.48, 0.07, 0.07), Vector3(bed_width * 0.5 + 0.12, 0.35 + float(rung) * 0.34, length * 0.38), timber)


static func _add_bed_box(parent: Node3D, part_name: String, origin: Vector3, size: Vector3, offset: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	part.name = part_name
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.position = origin + offset
	part.material_override = material
	parent.add_child(part)
