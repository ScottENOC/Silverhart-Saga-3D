extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const FEMALE_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"


func _initialize() -> void:
	call_deferred("_run")


func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false


func _assert_visible_skinned_attachments(actor: AraCharacterActor, garment_ids: Array[String], label: String) -> bool:
	var attachments: Dictionary = actor.get("garment_attachments")
	for garment_id in garment_ids:
		if not _require(attachments.has(garment_id), "%s did not create the equipped runtime garment: %s" % [label, garment_id]):
			return false
		if not _require(not attachments[garment_id].is_empty(), "%s garment has no meshes: %s" % [label, garment_id]):
			return false
		for mesh in attachments[garment_id]:
			if not _require(is_instance_valid(mesh) and mesh.visible and mesh.skin != null, "%s garment is not visibly skinned: %s" % [label, garment_id]):
				return false
	return true


func _run() -> void:
	if not _require(ResourceLoader.exists(FEMALE_BODY), "Missing Ara runtime female body: %s" % FEMALE_BODY):
		return
	var female := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(female)
	female.character_id = "ara_equipment_test_female"
	if not _require(female.configure(FEMALE_BODY), "Could not configure female Ara body"):
		return
	female.apply_player_profile({"body_variant": "female"})
	female.apply_equipment_visuals({
		"underTop": {"id": "bra", "garment_visual": "bra"},
		"underBottom": {"id": "briefs", "garment_visual": "briefs"},
		"shirt": {"id": "shirt", "garment_visual": "shirt", "garment_appearance": {"colour": "#111111", "material_id": "solid", "opacity": 0.9}},
		"pants": {"id": "trousers", "garment_visual": "trousers", "garment_appearance": {"colour": "#222222", "material_id": "solid", "opacity": 0.9}}
	})
	await process_frame
	if not _assert_visible_skinned_attachments(female, ["bra", "briefs", "shirt", "trousers"], "Female base outfit"):
		return

	# Freshly generated layers are not extractor "existing fitting meshes".
	# Verify each completed garment enters the cumulative fitting surface,
	# before dependent outer layers are generated.
	var diagnostics: Dictionary = female.get_meta("ara_runtime_garment_diagnostics", {})
	var layer_order: Array = diagnostics.get("fitting_layer_order", [])
	var layer_triangles: Dictionary = diagnostics.get("fitting_triangles_by_layer", {})
	var fitting_dependencies: Dictionary = diagnostics.get("fitting_dependencies_by_layer", {})
	var collision_reports: Array = diagnostics.get("collision_correction", [])
	var shirt_surface_sources: Dictionary = {}
	for collision_report_value in collision_reports:
		if not collision_report_value is Dictionary:
			continue
		var collision_report: Dictionary = collision_report_value
		if String(collision_report.get("garment_id", "")) != "shirt":
			continue
		var source_counts: Dictionary = collision_report.get("nearest_surface_vertex_counts_by_layer", {})
		for source_layer in source_counts.keys():
			shirt_surface_sources[String(source_layer)] = int(shirt_surface_sources.get(String(source_layer), 0)) + int(source_counts[source_layer])
		var unresolved_by_layer: Dictionary = collision_report.get("unresolved_penetrations_by_surface_layer", {})
		var unresolved_total := 0
		for count in unresolved_by_layer.values():
			unresolved_total += int(count)
		if not _require(unresolved_total == int(collision_report.get("unresolved_penetrations", 0)), "Collision diagnostics must attribute every unresolved shirt penetration to a source layer."):
			return
	if not _require(not shirt_surface_sources.has("unknown"), "Shirt collision diagnostics must identify the source of every nearest fitting surface."):
		return
	if not _require(not shirt_surface_sources.is_empty(), "Shirt collision diagnostics must report which surfaces it fitted against."):
		return
	for required_id in ["bra", "briefs", "shirt", "trousers"]:
		if not _require(int(layer_triangles.get(required_id, 0)) > 0, "Generated garment was not added to the cumulative fitting surface: %s" % required_id):
			return
	if not _require(layer_order == ["bra", "briefs", "trousers", "shirt"], "Four-layer outfit must be generated in underwear, trousers, shirt order; got %s." % str(layer_order)):
		return
	var trouser_dependencies: Array = fitting_dependencies.get("trousers", [])
	var shirt_dependencies: Array = fitting_dependencies.get("shirt", [])
	if not _require(trouser_dependencies.has("briefs"), "Trousers must explicitly fit over briefs."):
		return
	for inner_layer in ["bra", "briefs", "trousers"]:
		if not _require(shirt_dependencies.has(inner_layer), "Shirt must explicitly fit over %s." % inner_layer):
			return
	var shirt_material := female.garment_attachments["shirt"][0].get_active_material(0) as BaseMaterial3D
	var trousers_material := female.garment_attachments["trousers"][0].get_active_material(0) as BaseMaterial3D
	if not _require(shirt_material != null and is_equal_approx(shirt_material.albedo_color.a, 0.9), "Shirt opacity must survive layered rendering."):
		return
	if not _require(trousers_material != null and is_equal_approx(trousers_material.albedo_color.a, 0.9), "Trousers opacity must survive layered rendering."):
		return
	if not _require(shirt_material.render_priority == 30 and trousers_material.render_priority == 25, "Clothing materials must retain catalogue render priorities after appearance overrides."):
		return

	female.queue_free()
	await process_frame
	print("ARA_RUNTIME_FEMALE_LAYERED_EQUIPMENT_TEST: PASS")
	quit(0)
