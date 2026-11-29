class_name GarmentAppearance
extends RefCounted
## Per-instance garment material overrides. Shared imported GLB materials are never mutated.

static func apply_to(meshes: Array, appearance: Dictionary) -> int:
	var material_id := String(appearance.get("material", "cotton"))
	var material_profile := GarmentCatalog.get_material(material_id)
	var parts: Dictionary = appearance.get("parts", {})
	var changed := 0
	for mesh_value in meshes:
		if not is_instance_valid(mesh_value) or not mesh_value is MeshInstance3D:
			continue
		var mesh_instance := mesh_value as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var source := mesh_instance.get_active_material(surface)
			if source == null:
				continue
			var slot := _surface_slot(mesh_instance, surface, source)
			var part: Dictionary = parts.get(slot, parts.get("default", {}))
			if part.is_empty() and material_profile.is_empty():
				continue
			var material := _duplicate_material(source)
			var colour_text := String(part.get("colour", part.get("color", "")))
			if not colour_text.is_empty():
				material.albedo_color = Color.from_string(colour_text, material.albedo_color)
			var opacity := clampf(float(part.get("opacity", material_profile.get("default_opacity", 1.0))), 0.0, 1.0)
			material.albedo_color.a = opacity
			material.roughness = float(material_profile.get("roughness", material.roughness))
			material.metallic = float(material_profile.get("metallic", material.metallic))
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if opacity < 0.999 else BaseMaterial3D.TRANSPARENCY_DISABLED
			if opacity < 0.999:
				material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			mesh_instance.set_surface_override_material(surface, material)
			changed += 1
	return changed

static func _surface_slot(mesh_instance: MeshInstance3D, surface: int, source: Material) -> String:
	var meta_key := "garment_surface_slot_%d" % surface
	if mesh_instance.has_meta(meta_key):
		return String(mesh_instance.get_meta(meta_key)).to_lower()
	var values := [
		mesh_instance.mesh.surface_get_name(surface).to_lower(),
		source.resource_name.to_lower(),
		mesh_instance.name.to_lower()
	]
	var combined := " ".join(values).replace("-", "_").replace(" ", "_")
	for slot in ["gusset", "lining", "lace", "net", "mesh", "trim", "strap", "band", "body", "default"]:
		if combined.contains(slot):
			return slot
	return "default"

static func _duplicate_material(source: Material) -> StandardMaterial3D:
	if source is StandardMaterial3D:
		return (source as StandardMaterial3D).duplicate() as StandardMaterial3D
	var result := StandardMaterial3D.new()
	if source is BaseMaterial3D:
		var base := source as BaseMaterial3D
		result.albedo_color = base.albedo_color
		result.roughness = base.roughness
		result.metallic = base.metallic
	return result
