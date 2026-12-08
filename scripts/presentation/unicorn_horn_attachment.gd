extends RefCounted
## Builds and attaches a lightweight spiral unicorn horn to the imported horse
## Head bone. The horse GLTF and its animation rig remain untouched.

const HEAD_BONE_NAME: StringName = &"Head"
const HORN_ATTACHMENT_NAME: StringName = &"UnicornHornAttachment"
const HORN_BONE_OFFSET := Vector3(0.0, -0.16, 0.055)
const HORN_LENGTH := 0.48
const HORN_BASE_RADIUS := 0.068
const HORN_RINGS := 18
const HORN_SEGMENTS := 32
const SPIRAL_TURNS := 5.0

static func attach_to_head(model_root: Node3D) -> bool:
	if model_root == null:
		return false
	var skeleton := _find_skeleton(model_root)
	if skeleton == null or skeleton.find_bone(HEAD_BONE_NAME) < 0:
		push_warning("Unicorn horn could not find the imported Head bone.")
		return false
	if skeleton.get_node_or_null(String(HORN_ATTACHMENT_NAME)) != null:
		return true
	var attachment := BoneAttachment3D.new()
	attachment.name = HORN_ATTACHMENT_NAME
	attachment.bone_name = HEAD_BONE_NAME
	attachment.position = HORN_BONE_OFFSET
	var horn := MeshInstance3D.new()
	horn.name = "SpiralIvoryHorn"
	horn.mesh = _build_horn_mesh()
	horn.material_override = _horn_material()
	horn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	attachment.add_child(horn)
	var collar := MeshInstance3D.new()
	collar.name = "GoldHornRoot"
	var collar_mesh := TorusMesh.new()
	collar_mesh.inner_radius = HORN_BASE_RADIUS * 0.86
	collar_mesh.outer_radius = HORN_BASE_RADIUS * 1.04
	collar_mesh.rings = 24
	collar_mesh.ring_segments = 10
	collar.mesh = collar_mesh
	collar.material_override = _collar_material()
	collar.position.z = 0.012
	attachment.add_child(collar)
	skeleton.add_child(attachment)
	return true

static func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for child in root.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

static func _build_horn_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in range(HORN_RINGS):
		var lower_t := float(ring) / float(HORN_RINGS)
		var upper_t := float(ring + 1) / float(HORN_RINGS)
		for segment in range(HORN_SEGMENTS):
			var lower_angle := TAU * float(segment) / float(HORN_SEGMENTS)
			var upper_angle := TAU * float(segment + 1) / float(HORN_SEGMENTS)
			var lower_a := _horn_point(lower_t, lower_angle)
			var lower_b := _horn_point(lower_t, upper_angle)
			var upper_b := _horn_point(upper_t, upper_angle)
			var upper_a := _horn_point(upper_t, lower_angle)
			surface.add_vertex(lower_a)
			surface.add_vertex(lower_b)
			surface.add_vertex(upper_b)
			surface.add_vertex(lower_a)
			surface.add_vertex(upper_b)
			surface.add_vertex(upper_a)
	surface.generate_normals()
	return surface.commit()

static func _horn_point(height_ratio: float, angle: float) -> Vector3:
	var taper := pow(1.0 - height_ratio, 0.86)
	var spiral_phase := angle - height_ratio * TAU * SPIRAL_TURNS
	var ridge := 1.0 + sin(spiral_phase) * 0.045 * (1.0 - height_ratio)
	var radius := HORN_BASE_RADIUS * taper * ridge
	var gentle_curve := 0.022 * height_ratio * height_ratio
	return Vector3(
		cos(angle) * radius + gentle_curve,
		sin(angle) * radius,
		HORN_LENGTH * height_ratio
	)

static func _horn_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.94, 0.88, 0.73)
	material.metallic = 0.28
	material.roughness = 0.3
	return material

static func _collar_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.68, 0.48, 0.19)
	material.metallic = 0.72
	material.roughness = 0.24
	return material
