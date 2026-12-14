class_name GarmentAppearance
extends RefCounted
## Applies per-item, per-region appearance to duplicated garment surface materials.

static func apply_to(meshes: Array, appearance: Dictionary, apply_geometry_parameters: bool = true) -> int:
	if apply_geometry_parameters:
		_apply_skirt_length(meshes, appearance)
	var regions: Dictionary = appearance.get("regions", {})
	# Geometry-only appearance updates (for example skirt length) do not need
	# to inspect or duplicate surface materials. Flat item colour/opacity and
	# material settings are also valid when a prebake has no region dictionary.
	var has_flat_material_appearance := (
		appearance.has("colour")
		or appearance.has("opacity")
		or appearance.has("material_id")
	)
	if regions.is_empty() and not has_flat_material_appearance:
		return 0
	var changed := 0
	for mesh_value in meshes:
		if not mesh_value is MeshInstance3D:
			continue
		var mesh_instance := mesh_value as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var base_key := "garment_base_material_%d" % surface
			var source: Material
			if mesh_instance.has_meta(base_key):
				source = mesh_instance.get_meta(base_key) as Material
			else:
				source = mesh_instance.get_active_material(surface)
				if source == null:
					# Generated/prebaked garment surfaces may intentionally ship without
					# an authored material. They still need a real material so the
					# equipped item's colour, opacity and fabric profile can be applied.
					source = StandardMaterial3D.new()
					source.resource_name = "GarmentAppearanceFallback"
				# Keep the unmodified source. get_active_material() can return our
				# previous per-item override on later calls; using that as the next
				# source compounds alpha and transparency across outfit changes.
				mesh_instance.set_meta(base_key, source)
			if appearance.is_empty():
				mesh_instance.set_surface_override_material(surface, null)
				continue
			var region_id := _region_for_surface(mesh_instance, source, surface)
			var region: Dictionary = regions.get(region_id, regions.get("body", {}))
			if region.is_empty():
				region = appearance
			var material_id := String(region.get("material_id", appearance.get("material_id", "solid")))
			var profile := GarmentCatalog.get_material(material_id)
			var material := _duplicate_standard(source)
			var colour := String(region.get("colour", appearance.get("colour", "#E9E5D9")))
			var opacity := clampf(float(region.get("opacity", appearance.get("opacity", 1.0))), 0.0, 1.0)
			var source_base := source as BaseMaterial3D
			var source_alpha := source_base.albedo_color.a if source_base != null else 1.0
			var source_transparency := source_base.transparency if source_base != null else BaseMaterial3D.TRANSPARENCY_DISABLED
			var tinted_colour := Color.from_string(colour, material.albedo_color)
			var shade := float(mesh_instance.get_meta("garment_shade", 1.0))
			tinted_colour = Color(tinted_colour.r * shade, tinted_colour.g * shade, tinted_colour.b * shade)
			tinted_colour.a = source_alpha * opacity
			material.albedo_color = tinted_colour
			material.roughness = clampf(float(profile.get("roughness", material.roughness)), 0.0, 1.0)
			material.metallic = clampf(float(profile.get("metallic", material.metallic)), 0.0, 1.0)
			var texture_path := String(profile.get("texture_path", ""))
			if not texture_path.is_empty() and ResourceLoader.exists(texture_path):
				material.albedo_texture = load(texture_path) as Texture2D
			else:
				material.albedo_texture = GarmentFabricPatterns.get_texture(material_id)
			var normal_texture_path := String(profile.get("normal_texture_path", ""))
			if not normal_texture_path.is_empty() and ResourceLoader.exists(normal_texture_path):
				material.normal_enabled = true
				material.normal_texture = load(normal_texture_path) as Texture2D
				material.normal_scale = float(profile.get("normal_scale", 0.35))
			if opacity < 1.0 or bool(profile.get("uses_alpha_pattern", false)) or source_transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			else:
				material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			mesh_instance.set_surface_override_material(surface, material)
			changed += 1
	return changed

static func _region_for_surface(mesh_instance: MeshInstance3D, source: Material, surface: int) -> String:
	var surface_meta := "garment_surface_region_%d" % surface
	if mesh_instance.has_meta(surface_meta):
		return String(mesh_instance.get_meta(surface_meta)).to_lower()
	if mesh_instance.has_meta("garment_region"):
		return String(mesh_instance.get_meta("garment_region")).to_lower()
	var label := source.resource_name.to_lower() + " " + mesh_instance.name.to_lower()
	for token in ["gusset", "waistband", "lining", "strap", "cup", "band", "trim"]:
		if label.contains(token):
			return "straps" if token == "strap" else ("cups" if token == "cup" else token)
	return "body"

static func _duplicate_standard(source: Material) -> StandardMaterial3D:
	if source is StandardMaterial3D:
		return (source as StandardMaterial3D).duplicate() as StandardMaterial3D
	var result := StandardMaterial3D.new()
	if source is BaseMaterial3D:
		var base := source as BaseMaterial3D
		result.albedo_color = base.albedo_color
		result.roughness = base.roughness
		result.metallic = base.metallic
	return result

static func _apply_skirt_length(meshes: Array, appearance: Dictionary) -> void:
	if not appearance.has("skirt_length_cm"):
		return
	var length_cm := clampf(float(appearance.get("skirt_length_cm", 45.0)), 30.0, 70.0)
	var length_scale := length_cm / 45.0
	for mesh_value in meshes:
		if not mesh_value is MeshInstance3D:
			continue
		var mesh_instance := mesh_value as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		if not mesh_instance.has_meta("ara_skirt_base_scale"):
			mesh_instance.set_meta("ara_skirt_base_scale", mesh_instance.scale)
			mesh_instance.set_meta("ara_skirt_base_position", mesh_instance.position)
		var base_scale: Vector3 = mesh_instance.get_meta("ara_skirt_base_scale")
		var base_position: Vector3 = mesh_instance.get_meta("ara_skirt_base_position")
		var bounds := mesh_instance.mesh.get_aabb()
		var top_y := bounds.position.y + bounds.size.y
		mesh_instance.scale = Vector3(base_scale.x, base_scale.y * length_scale, base_scale.z)
		# Anchor the waistband at its original height while moving only the hem.
		mesh_instance.position = base_position + Vector3(0.0, top_y * base_scale.y * (1.0 - length_scale), 0.0)
