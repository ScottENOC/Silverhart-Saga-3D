extends SceneTree

const ACTOR_SCRIPT = preload("res://scripts/presentation/ara_character_actor.gd")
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
			assert(is_equal_approx(child.position.z, -0.00144), "The barbell shaft must be buried 80% of its 0.0018 m radius")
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
	print("WREN_RUNTIME_PIERCING_TEST: PASS")
	actor.queue_free()
	quit(0)
