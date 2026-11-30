extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
const FACTORY_SCRIPT = preload("res://scripts/presentation/campaign_character_actor_factory.gd")
const WREN_BODY := "res://art/characters/companions/wren.glb"

func _initialize() -> void:
	call_deferred("_run")

func _has_baked_piercing(node: Node) -> bool:
	if node.name.begins_with("Piercing_"):
		return true
	for child in node.get_children():
		if _has_baked_piercing(child):
			return true
	return false

func _run() -> void:
	assert(ResourceLoader.exists(WREN_BODY), "Accepted Wren companion body is missing")
	var actor := ACTOR_SCRIPT.new() as AraCharacterActor
	root.add_child(actor)
	assert(actor.configure(WREN_BODY), "Could not load accepted Wren body")
	assert(not _has_baked_piercing(actor.model_root), "Wren body GLB still contains a baked piercing")
	actor.apply_character_details({"piercings": ["nipple_left"]})
	await process_frame
	var socket := actor.model_root.find_child("SOCKET_Nipple_L", true, false) as Node3D
	assert(socket != null, "Accepted Wren rig is missing its left nipple socket")
	var runtime_count := 0
	for child in socket.get_children():
		if child is Node3D and String(child.get_meta("accessory_id", "")) == "nipple_piercing_left":
			runtime_count += 1
			assert(child.get_child_count() == 3, "Wren runtime barbell must have one shaft and two beads")
			assert(String(child.get_meta("piercing_fit_mode", "")) == "body_surface_proportional", "Wren's barbell must fit to the measured body surface")
			assert(is_equal_approx(float(child.get_meta("shaft_embed_percent", -1.0)), 0.8), "Wren's profile must supply an 80 percent embed ratio")
			var shaft_radius := float(child.get_meta("shaft_radius", 0.0))
			var embed_ratio := float(child.get_meta("shaft_embed_percent", 0.0))
			assert(is_equal_approx(float(child.get_meta("shaft_embed_depth", -1.0)), shaft_radius * embed_ratio), "Wren's embed depth must be derived from its shaft radius and profile ratio")
			var surface_point: Vector3 = child.get_meta("body_surface_point")
			var surface_normal: Vector3 = child.get_meta("body_surface_normal")
			var socket_probe := actor.model_root.to_local(socket.global_position)
			assert(surface_point.distance_to(socket_probe) < 0.05, "Wren's fitted skin point must be local to the nipple socket")
			var socket_outward := (actor.model_root.global_basis.inverse() * socket.global_basis.z).normalized()
			assert(surface_normal.dot(socket_outward) > 0.25, "Wren's fitted surface normal must point out of the skin")
			var fitted_centre := actor.model_root.to_local(child.global_position)
			assert(absf((surface_point - fitted_centre).dot(surface_normal) - shaft_radius * embed_ratio) < 0.00001, "Wren's shaft must be buried by the configured proportion of its radius")
	assert(runtime_count == 1, "Wren should have exactly one runtime-fitted left nipple barbell")
	var details := actor.get_node_or_null("CharacterAppearanceDetails") as AraCharacterDetails
	assert(details != null, "Wren appearance details were not created")
	details.configure(actor.model_root, {"piercings": ["nipple_left"]})
	await process_frame
	runtime_count = 0
	for child in socket.get_children():
		if child is Node3D and String(child.get_meta("accessory_id", "")) == "nipple_piercing_left":
			runtime_count += 1
	assert(runtime_count == 1, "Refreshing Wren details must not duplicate the piercing")
	# Exercise the real campaign actor factory: Wren's config supplies the
	# left bar, while an authored NPC profile can independently request the right.
	var wren_state := CampaignCharacterFactory.create_npc_state(
		"companion_wren_talbot", "Wren Talbot", Vector2i(0, 0),
		{"params": {"gender": 0, "piercings": ["nipple_right"]}, "party": {"starts_in_party": true, "never_voluntarily_leaves": true}},
		{}
	)
	var campaign_actor := FACTORY_SCRIPT.create_actor(
		wren_state, Vector3.ZERO, false, {},
		{"params": {"gender": 0, "piercings": ["nipple_right"]}},
		"", ""
	) as Node3D
	assert(campaign_actor != null, "Campaign factory should create Wren's accepted actor")
	root.add_child(campaign_actor)
	await process_frame
	var campaign_model := campaign_actor.get_node_or_null("CharacterModel") as AraCharacterActor
	assert(campaign_model != null, "Campaign factory should use the shared Ara actor")
	var wren_garments: Dictionary = campaign_model.get("garment_attachments")
	for garment_id in ["bikini_top", "bikini_bottom"]:
		assert(wren_garments.has(garment_id), "Campaign factory should render Wren's equipped %s" % garment_id)
		for mesh in wren_garments[garment_id]:
			assert(is_instance_valid(mesh) and mesh.visible and mesh.skin != null, "Wren's equipped bikini piece must be visibly skinned")
	for socket_name in ["SOCKET_Nipple_L", "SOCKET_Nipple_R"]:
		var campaign_socket := campaign_model.model_root.find_child(socket_name, true, false) as Node3D
		assert(campaign_socket != null, "Wren rig should expose %s" % socket_name)
		var bar_count := 0
		for child in campaign_socket.get_children():
			if child is Node3D and String(child.get_meta("accessory_id", "")).begins_with("nipple_piercing_"):
				bar_count += 1
		assert(bar_count == 1, "Campaign actor factory should attach one barbell to %s" % socket_name)
	campaign_actor.queue_free()

	print("WREN_RUNTIME_PIERCING_TEST: PASS")
	actor.queue_free()
	quit(0)
