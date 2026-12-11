extends SceneTree
## Live Ara integration test for a contact-aware high-five between different body variants.
const DEMO_SCENE := "res://scenes/dev/choreography_highfive_demo.tscn"
const OUTPUT_DIR := "res://build/choreography-highfive-preview/"
const VIEW_SIZE := Vector2i(1280, 720)
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = VIEW_SIZE
	var packed := load(DEMO_SCENE) as PackedScene
	_check(packed != null, "high-five demo scene imports")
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
	_check(ready, "two live Ara characters and contact adapters initialise")
	if not ready:
		_finish()
		return
	var wren: Node3D = demo.call("get_actor", "wren")
	var reyna: Node3D = demo.call("get_actor", "reyna")
	var wren_pose: Node = demo.call("get_pose", "wren")
	var reyna_pose: Node = demo.call("get_pose", "reyna")
	var director: Node = demo.call("get_choreography_director")
	var group: RefCounted = demo.call("get_contact_group")
	var registry: RefCounted = demo.call("get_shared_registry")
	_check(wren != null and reyna != null and wren_pose != null and reyna_pose != null and director != null, "both characters expose live pose and choreography adapters")
	if wren == null or reyna == null or wren_pose == null or reyna_pose == null or director == null:
		_finish()
		return
	_check(String(wren.get("body_variant")) == "female", "Wren uses the female Ara body")
	_check(String(reyna.get("body_variant")) == "male", "Reyna uses the male Ara body")
	_check(group.call("participant_ids").size() == 2, "high-five registers two participants in the unrestricted contact group")
	_check(group.call("contact_count") == 1, "high-five uses one pairwise contact constraint")
	_check(registry.call("has", "wren_highfive.fingertip_right"), "shared registry exposes Wren's live fingertip")
	_check(registry.call("has", "reyna_highfive.fingertip_right"), "shared registry exposes Reyna's live fingertip")
	_check(registry.call("has", "wren_highfive.fingertip_right") and registry.call("has", "reyna_highfive.fingertip_right"), "contact measurement uses the PoseDirector post-modifier fingertip anchors")
	await _capture("01-ready", failures)
	# Restart from a clean timeline, then record exactly 100 evenly sampled frames
	# across the full 4.8-second in-game choreography at a 60 Hz simulation cadence.
	demo.call("replay")
	await process_frame
	var min_hand_distance := INF
	var contact_seen := false
	var contact_render_captured := false
	var rebound_render_captured := false
	var rebound_max := 0.0
	var captured_frames := 0
	var absolute_dir := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(absolute_dir)
	for tick in range(288):
		await process_frame
		var distance := float(demo.call("current_hand_distance"))
		if bool(demo.call("are_both_hands_reaching")) and distance >= 0.0:
			min_hand_distance = minf(min_hand_distance, distance)
		if bool(demo.call("is_rebound_triggered")):
			contact_seen = true
			if not contact_render_captured:
				await _capture("02-contact", failures)
				contact_render_captured = true
			rebound_max = maxf(rebound_max, distance)
			if not rebound_render_captured and distance > float(demo.call("get_contact_distance_at_impact")) + 0.015:
				await _capture("03-rebound", failures)
				rebound_render_captured = true
		# 100 samples distributed uniformly across 288 rendered simulation frames.
		if int(float(tick + 1) * 100.0 / 288.0) > int(float(tick) * 100.0 / 288.0):
			var image := root.get_texture().get_image()
			_check(image != null and not image.is_empty(), "captured high-five animation frame")
			if image != null and not image.is_empty():
				var frame_path := absolute_dir.path_join("highfive-%03d.png" % captured_frames)
				var save_error := image.save_png(frame_path)
				_check(save_error == OK, "saved high-five animation frame %d" % captured_frames)
				captured_frames += 1
	_check(captured_frames == 100, "exactly 100 frames captured for the review GIF")
	_check(contact_seen, "both live hands reach contact and trigger the rebound response")
	print("HIGHFIVE_MIN_LIVE_FINGERTIP_DISTANCE_M %.4f" % min_hand_distance)
	_check(min_hand_distance <= 0.005, "live skeleton fingertips reach genuine high-five contact within 5 mm")
	var impact_distance := float(demo.call("get_contact_distance_at_impact"))
	_check(impact_distance >= 0.0 and impact_distance <= 0.005, "rebound triggers only after live fingertips reach within 5 mm")
	_check(rebound_max > impact_distance + 0.015, "hands visibly separate after impact instead of sticking together")
	_check(contact_render_captured, "captured a render at the actual contact event")
	_check(rebound_render_captured, "captured a render after measurable rebound separation")
	var wren_owners: Dictionary = wren_pose.call("limb_owners")
	var reyna_owners: Dictionary = reyna_pose.call("limb_owners")
	_check(wren_owners.is_empty(), "Wren releases procedural limb ownership after recovery")
	_check(reyna_owners.is_empty(), "Reyna releases procedural limb ownership after recovery")
	await _capture("04-recovered", failures)
	demo.queue_free()
	await process_frame
	_finish()

func _capture(name: String, _unused: Array) -> void:
	# Wait for the next completed render, not merely the process-frame callback.
	# Otherwise two event captures can read the same previously presented viewport.
	await RenderingServer.frame_post_draw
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
		print("CONTACT_HIGHFIVE_RENDER " + path)

func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)

func _finish() -> void:
	if failures.is_empty():
		print("CONTACT_HIGHFIVE_INTEGRATION_TEST: PASS")
		quit(0)
	else:
		push_error("CONTACT_HIGHFIVE_INTEGRATION_TEST: %d failure(s)" % failures.size())
		for failure in failures:
			push_error(failure)
		quit(1)
