extends SceneTree
## End-to-end multi-character proof: three live Ara rigs, shared choreography,
## simultaneous root motion, authored clips and procedural two-person posing.

const DEMO_SCENE := "res://scenes/dev/choreography_wren_demo.tscn"
const OUTPUT_DIR := "res://build/choreography-wren-preview/"
const VIEW_SIZE := Vector2i(1280, 720)
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = VIEW_SIZE
	var packed := load(DEMO_SCENE) as PackedScene
	_check(packed != null, "multi-character choreography demo scene imports")
	if packed == null:
		_finish()
		return
	var demo := packed.instantiate()
	root.add_child(demo)
	var ready := false
	for frame in range(360):
		await process_frame
		if bool(demo.call("is_demo_ready")):
			ready = true
			break
		var reason := String(demo.call("get_demo_error"))
		if not reason.is_empty():
			_check(false, reason)
			_finish()
			return
	_check(ready, "three real Ara characters and choreography adapters initialise")
	if not ready:
		_finish()
		return

	var director: Node = demo.call("get_choreography_director")
	var wren: Node3D = demo.call("get_actor", "wren")
	var reyna: Node3D = demo.call("get_actor", "reyna")
	var aldric: Node3D = demo.call("get_actor", "aldric")
	var wren_pose: Node = demo.call("get_pose", "wren")
	var reyna_pose: Node = demo.call("get_pose", "reyna")
	_check(director != null and wren != null and reyna != null and aldric != null, "Wren, Reyna and Aldric are registered live presentation actors")
	if director == null or wren == null or reyna == null or aldric == null:
		_finish()
		return
	var registered: PackedStringArray = director.call("registered_actor_ids")
	_check(registered.size() == 3 and registered.has("wren") and registered.has("reyna") and registered.has("aldric"), "director registers all three stable actor IDs")
	for actor_id in ["wren", "reyna", "aldric"]:
		var actor: Node3D = demo.call("get_actor", actor_id)
		var animation_player: AnimationPlayer = actor.get("animation_player")
		var skeleton := _find_skeleton(actor.get("model_root"))
		_check(skeleton != null, actor_id.capitalize() + " uses a live Ara Skeleton3D")
		_check(animation_player != null and not animation_player.get_animation_list().is_empty(), actor_id.capitalize() + " has imported Ara animation clips")
		_check(animation_player != null and animation_player.is_playing(), actor_id.capitalize() + " plays an authored clip on the shared timeline")
	_capture("01-three-actors")

	# Let both root trajectories reach their positions relative to Aldric.
	for frame in range(70):
		await process_frame
	_check(wren.global_position.distance_to(Vector3(-0.85, 0.0, 0.0)) < 0.08, "Wren moves to a position relative to Aldric")
	_check(reyna.global_position.distance_to(Vector3(0.85, 0.0, 0.0)) < 0.08, "Reyna moves simultaneously to the opposite relative position")
	_check(aldric.global_position.distance_to(Vector3.ZERO) < 0.01, "Aldric remains the stable visual anchor")
	_capture("02-relative-formation")

	# Both actors should own their respective reach controls during the overlap.
	var both_reaching := false
	for frame in range(120):
		var wren_owners: Dictionary = wren_pose.call("limb_owners")
		var reyna_owners: Dictionary = reyna_pose.call("limb_owners")
		if wren_owners.get(&"arm_right", "") == "reach" and reyna_owners.get(&"arm_left", "") == "reach":
			both_reaching = true
			break
		await process_frame
	_check(both_reaching, "Wren and Reyna run overlapping procedural reaches on one timeline")
	_capture("03-shared-reach")
	var both_gripping := false
	for frame in range(100):
		var wren_owners: Dictionary = wren_pose.call("limb_owners")
		var reyna_owners: Dictionary = reyna_pose.call("limb_owners")
		if wren_owners.get(&"hand_right", "") == "grip" and reyna_owners.get(&"hand_left", "") == "grip":
			both_gripping = true
			break
		await process_frame
	_check(both_gripping, "both actors perform procedural hand grips during the same sequence")
	_capture("04-interaction")

	for frame in range(240):
		if String(director.call("state")) == "completed":
			break
		await process_frame
	_check(String(director.call("state")) == "completed", "shared choreography timeline completes")
	var wren_final_owners: Dictionary = wren_pose.call("limb_owners")
	var reyna_final_owners: Dictionary = reyna_pose.call("limb_owners")
	_check(wren_final_owners.is_empty(), "Wren releases procedural limb ownership at completion")
	_check(reyna_final_owners.is_empty(), "Reyna releases procedural limb ownership at completion")
	_capture("05-returned")

	# Cancellation must also return both rigs to ordinary presentation control.
	demo.call("replay")
	for frame in range(55):
		await process_frame
	_check(bool(director.call("cancel")), "active multi-character choreography can be cancelled")
	await process_frame
	_check(String(director.call("state")) == "cancelled", "cancellation is reflected by the shared timeline")
	var wren_cancelled_owners: Dictionary = wren_pose.call("limb_owners")
	var reyna_cancelled_owners: Dictionary = reyna_pose.call("limb_owners")
	_check(wren_cancelled_owners.is_empty(), "cancellation releases Wren's procedural controls")
	_check(reyna_cancelled_owners.is_empty(), "cancellation releases Reyna's procedural controls")
	demo.queue_free()
	await process_frame
	_finish()

func _capture(name: String) -> void:
	var absolute_dir := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(absolute_dir)
	var image := root.get_texture().get_image()
	_check(image != null and not image.is_empty(), "viewport render exists for " + name)
	if image == null or image.is_empty():
		return
	var path := absolute_dir.path_join(name + ".png")
	var error := image.save_png(path)
	_check(error == OK, "saved " + name + " render")
	if error == OK:
		print("MULTI_CHARACTER_CHOREOGRAPHY_RENDER " + path)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)

func _finish() -> void:
	if failures.is_empty():
		print("MULTI_CHARACTER_CHOREOGRAPHY_INTEGRATION_TEST: PASS")
		quit(0)
	else:
		push_error("MULTI_CHARACTER_CHOREOGRAPHY_INTEGRATION_TEST: %d failure(s)" % failures.size())
		for failure in failures:
			push_error(failure)
		quit(1)
