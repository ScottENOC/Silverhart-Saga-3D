extends SceneTree
## End-to-end visual integration test: real Ara body, real skeleton, real animation
## carrier, procedural pose script and choreography director. Saves review renders.

const DEMO_SCENE := "res://scenes/dev/choreography_wren_demo.tscn"
const OUTPUT_DIR := "res://build/choreography-wren-preview/"
const VIEW_SIZE := Vector2i(960, 720)
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = VIEW_SIZE
	var packed := load(DEMO_SCENE) as PackedScene
	_check(packed != null, "Wren choreography demo scene imports")
	if packed == null:
		_finish()
		return
	var demo := packed.instantiate()
	root.add_child(demo)
	var ready := false
	for frame in range(240):
		await process_frame
		if bool(demo.call("is_demo_ready")):
			ready = true
			break
		var reason := String(demo.call("get_demo_error"))
		if not reason.is_empty():
			_check(false, reason)
			_finish()
			return
	_check(ready, "real Ara character and choreography adapters initialise")
	if not ready:
		_finish()
		return
	var actor: Node = demo.get("character_actor")
	var pose: Node = demo.get("pose_director")
	var director: Node = demo.get("choreography_director")
	_check(actor != null and pose != null and director != null, "demo exposes live character, pose and choreography directors")
	if actor == null or pose == null or director == null:
		_finish()
		return
	var animation_player: AnimationPlayer = actor.get("animation_player")
	var skeleton := _find_skeleton(actor.get("model_root"))
	_check(animation_player != null and not animation_player.get_animation_list().is_empty(), "Ara animation carrier has imported clips")
	_check(skeleton != null, "Wren uses a live Ara Skeleton3D")
	if animation_player == null or skeleton == null:
		_finish()
		return
	_check(not animation_player.current_animation.is_empty() and animation_player.is_playing(), "choreography starts an authored Ara animation clip")
	for frame in range(12):
		await process_frame
	# Diagnose the live skeleton modifier chain and the exact fingertip hierarchy.
	var modifier_order := PackedStringArray()
	for child in skeleton.get_children():
		if child is SkeletonModifier3D:
			modifier_order.append(" %s(active=%s)" % [child.name, str(child.active)])
	print("WREN_SKELETON_MODIFIER_ORDER " + " -> ".join(modifier_order))
	var rig_bones: Dictionary = preload("res://scripts/posing/arm_rig_builder.gd").arm_bones(skeleton, &"right")
	var finger_tip_bone := int(rig_bones.get("finger_tip", -1))
	var hierarchy := PackedStringArray()
	var cursor := finger_tip_bone
	while cursor >= 0:
		hierarchy.append("%d:%s" % [cursor, skeleton.get_bone_name(cursor)])
		cursor = skeleton.get_bone_parent(cursor)
	print("WREN_RIGHT_FINGERTIP_ANCESTRY " + " <- ".join(hierarchy))
	var recorder: Node = pose.get("anchor_recorder")
	print("WREN_RECORDER_STATE " + str(recorder.get("bones")) + " poses=" + str(recorder.get("poses")))
	var registry: RefCounted = pose.get("registry")
	var hand_before: Variant = registry.call("position", "wren_demo.fingertip_right")
	print("WREN_FINGERTIP_BEFORE " + str(hand_before))
	_check(hand_before is Vector3, "PoseDirector registers Wren's live right fingertip anchor")
	_capture("01-ready")
	var reached := await _wait_for_owner(pose, &"arm_right", "reach", 120)
	_check(reached, "reach control becomes active during the choreography")
	for frame in range(12):
		await process_frame
	var hand_reaching: Variant = registry.call("position", "wren_demo.fingertip_right")
	print("WREN_FINGERTIP_DURING_REACH " + str(hand_reaching))
	if hand_before is Vector3 and hand_reaching is Vector3:
		print("WREN_FINGERTIP_REACH_DELTA " + str((hand_reaching as Vector3).distance_to(hand_before as Vector3)))
	var owners: Dictionary = pose.call("limb_owners")
	print("WREN_POSE_SCRIPT_LOG_AFTER_REACH " + JSON.stringify(pose.call("script_log")))
	print("WREN_POSE_STATUS_AFTER_REACH " + JSON.stringify(pose.call("status")))
	var reach_layer: Node = pose.get("reach_layer")
	print("WREN_ARM_APPLICATION_DEBUG " + JSON.stringify(reach_layer.call("result", &"right").get("application_debug", {})))
	_check(owners.get(&"arm_right", "") == "reach", "choreography dispatches right-arm reach on the live rig")
	if hand_before is Vector3 and hand_reaching is Vector3:
		var before_position: Vector3 = hand_before
		var reaching_position: Vector3 = hand_reaching
		_check(reaching_position.distance_to(before_position) > 0.04, "procedural reach visibly changes the live fingertip position")
	_capture("02-reaching")
	var gripping := await _wait_for_owner(pose, &"hand_right", "grip", 120)
	_check(gripping, "grip control becomes active during the choreography")
	owners = pose.call("limb_owners")
	print("WREN_POSE_SCRIPT_LOG_AFTER_GRIP " + JSON.stringify(pose.call("script_log")))
	print("WREN_POSE_STATUS_AFTER_GRIP " + JSON.stringify(pose.call("status")))
	_check(owners.get(&"hand_right", "") == "grip", "the hand closes under procedural finger control")
	_capture("03-grasp")
	for frame in range(100):
		await process_frame
	_check(String(director.call("state")) == "completed", "the choreography timeline completes")
	var final_owners: Dictionary = pose.call("limb_owners")
	_check(final_owners.is_empty(), "pose script releases limb ownership and returns control to idle")
	_capture("04-returned")
	demo.queue_free()
	await process_frame
	_finish()

## Wait for the live pose owner rather than a fixed frame count. CI frame
## duration varies, so fixed waits can skip over short-lived choreography states.
func _wait_for_owner(pose: Node, limb: StringName, owner: String, max_frames: int) -> bool:
	for frame in range(max_frames):
		var owners: Dictionary = pose.call("limb_owners")
		if String(owners.get(limb, "")) == owner:
			return true
		await process_frame
	return false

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
		print("WREN_CHOREOGRAPHY_RENDER " + path)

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
		print("WREN_CHOREOGRAPHY_INTEGRATION_TEST: PASS")
		quit(0)
	else:
		push_error("WREN_CHOREOGRAPHY_INTEGRATION_TEST: %d failure(s)" % failures.size())
		for failure in failures:
			push_error(failure)
		quit(1)
