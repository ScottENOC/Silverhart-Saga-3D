extends Node3D
## In-game two-character high-five proof using the reusable N-participant contact group.
## The contact layer itself has no actor-count limit; this scene is the first two-anchor interaction.

const ARA_ACTOR := preload("res://scripts/presentation/ara_character_actor.gd")
const POSE_DIRECTOR := preload("res://scripts/posing/pose_director.gd")
const CHOREOGRAPHY_DIRECTOR := preload("res://scripts/posing/choreography_director.gd")
const POSE_TARGET_REGISTRY := preload("res://scripts/posing/pose_target_registry.gd")
const POSE_CONTACT_GROUP := preload("res://scripts/posing/pose_contact_group.gd")
const FEMALE_BODY := "res://art/characters/ara_runtime/ara_player_female_body.glb"
const MALE_BODY := "res://art/characters/ara_runtime/ara_player_male_body.glb"

var shared_registry: RefCounted
var contact_group: RefCounted
var choreography_director: Node
var actors: Dictionary = {}
var poses: Dictionary = {}
var idle_clips: Dictionary = {}
var status_label: Label
var _demo_ready := false
var _demo_error := ""
var _rebound_triggered := false
var _contact_distance_at_impact := -1.0
var _demo_sequence: Dictionary = {}

func _ready() -> void:
	_create_stage()
	call_deferred("_setup_demo")

func _process(delta: float) -> void:
	if contact_group != null:
		contact_group.call("advance_rebounds", delta)
		_check_for_hand_contact()
	if status_label == null:
		return
	if not _demo_ready:
		status_label.text = "CONTACT-AWARE HIGH-FIVE\n" + (_demo_error if not _demo_error.is_empty() else "Loading two Ara characters…")
		return
	status_label.text = "WREN + REYNA — HIGH-FIVE\nR: replay    Timeline: %s  %.2fs\nContact: %s  Rebound: %s" % [
		String(choreography_director.call("state")),
		float(choreography_director.call("sequence_time")),
		"met" if _rebound_triggered else "approaching",
		"triggered" if _rebound_triggered else "waiting"
	]

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R and _demo_ready:
		replay()

func is_demo_ready() -> bool:
	return _demo_ready

func get_demo_error() -> String:
	return _demo_error

func get_actor(actor_id: String) -> Node3D:
	return actors.get(actor_id) as Node3D

func get_pose(actor_id: String) -> Node:
	return poses.get(actor_id) as Node

func get_choreography_director() -> Node:
	return choreography_director

func get_contact_group() -> RefCounted:
	return contact_group

func get_shared_registry() -> RefCounted:
	return shared_registry

func is_rebound_triggered() -> bool:
	return _rebound_triggered

## True only once both arm solvers have a valid, fully blended live reach.
## Contact must not be inferred from the characters' idle hand positions.
func are_both_hands_reaching() -> bool:
	return _hand_reach_is_ready("wren", "right") and _hand_reach_is_ready("reyna", "right")

func _hand_reach_is_ready(actor_id: String, side: String) -> bool:
	if not poses.has(actor_id):
		return false
	var snapshot: Dictionary = poses[actor_id].call("status")
	var reaches: Dictionary = snapshot.get("reach", {})
	var reach: Dictionary = reaches.get(side, {})
	return bool(reach.get("valid", false)) and float(reach.get("blend", 0.0)) >= 0.9

func get_contact_distance_at_impact() -> float:
	return _contact_distance_at_impact

func current_hand_distance() -> float:
	if shared_registry == null:
		return -1.0
	# Measure the PoseDirector's post-modifier fingertip anchors, never the desired
	# contact targets. The latter can be coincident while the rendered hands remain apart.
	var a: Variant = shared_registry.call("position", "wren_highfive.fingertip_right")
	var b: Variant = shared_registry.call("position", "reyna_highfive.fingertip_right")
	if not (a is Vector3) or not (b is Vector3):
		return -1.0
	return (a as Vector3).distance_to(b as Vector3)

func replay() -> void:
	if not _demo_ready:
		return
	# A replay can be requested while the previous sequence is still active
	# (for example, by pressing R). Cancel it before starting the replacement.
	if choreography_director != null and choreography_director.call("state") in ["playing", "paused"]:
		choreography_director.call("cancel")
	_rebound_triggered = false
	_contact_distance_at_impact = -1.0
	for pose in poses.values():
		pose.call("stop_script")
		pose.call("relax")
	for actor in actors.values():
		actor.call("play_idle")
	var result: Dictionary = choreography_director.call("start", _demo_sequence)
	if not bool(result.get("ok", false)):
		_fail("Could not start high-five choreography: " + str(result))

func _setup_demo() -> void:
	shared_registry = POSE_TARGET_REGISTRY.new()
	contact_group = POSE_CONTACT_GROUP.new()
	choreography_director = CHOREOGRAPHY_DIRECTOR.new() as Node
	choreography_director.name = "HighFiveChoreographyDirector"
	add_child(choreography_director)
	if not await _setup_actor("wren", FEMALE_BODY, "female", Vector3(-0.48, 0.0, 0.0), -PI * 0.5):
		return
	if not await _setup_actor("reyna", MALE_BODY, "male", Vector3(0.48, 0.0, 0.0), PI * 0.5):
		return
	var wren_goal := func() -> Vector3: return Vector3(0.0, 1.45, 0.0)
	var reyna_goal := func() -> Vector3: return Vector3(0.0, 1.45, 0.0)
	# Fingertip anchors are points, not palm-sized collision volumes. A 1 mm radius per tip
	# leaves a 2 mm target separation; live-bone contact is independently checked within 5 mm.
	var first: Dictionary = contact_group.call("register_participant", "wren.right", wren_goal, 0.001)
	var second: Dictionary = contact_group.call("register_participant", "reyna.right", reyna_goal, 0.001)
	if not bool(first.get("ok", false)) or not bool(second.get("ok", false)):
		_fail("Could not register high-five contact anchors: " + str([first, second]))
		return
	var edge: Dictionary = contact_group.call("add_contact", "wren.right", "reyna.right")
	if not bool(edge.get("ok", false)):
		_fail("Could not create high-five contact constraint: " + str(edge))
		return
	shared_registry.call("set_getter", "highfive.wren_right", contact_group.call("target", "wren.right"))
	shared_registry.call("set_getter", "highfive.reyna_right", contact_group.call("target", "reyna.right"))
	_demo_sequence = _build_sequence()
	if _demo_sequence.is_empty():
		_fail("Could not build the high-five choreography sequence.")
		return
	_demo_ready = true
	replay()

func _setup_actor(actor_id: String, body_path: String, variant: String, start: Vector3, yaw: float) -> bool:
	var actor := ARA_ACTOR.new() as Node3D
	actor.name = actor_id.capitalize()
	actor.set("character_id", actor_id)
	actor.set("body_variant", variant)
	actor.position = start
	actor.rotation.y = yaw
	add_child(actor)
	if not bool(actor.call("configure", body_path)):
		_fail("Ara could not load the %s body for %s." % [variant, actor_id])
		return false
	await get_tree().process_frame
	var model_root: Node3D = actor.get("model_root")
	if not is_instance_valid(model_root):
		_fail("%s loaded without an Ara model root." % actor_id.capitalize())
		return false
	var skeleton := _find_skeleton(model_root)
	if skeleton == null:
		_fail("%s Ara body has no Skeleton3D." % actor_id.capitalize())
		return false
	var pose := POSE_DIRECTOR.new() as Node
	pose.name = actor_id.capitalize() + "PoseDirector"
	actor.add_child(pose)
	var capabilities: Dictionary = pose.call("setup", skeleton, {"id": actor_id + "_highfive", "registry": shared_registry, "reach": {"goal_speed_m_s": 0.45, "blend_seconds": 0.65}})
	var side := &"right"
	if not bool(capabilities.get("reach_" + String(side), false)):
		_fail("%s rig cannot reach with the required hand: %s" % [actor_id.capitalize(), str(capabilities)])
		return false
	var registered: Dictionary = choreography_director.call("register_actor", actor_id, actor, pose, actor)
	if not bool(registered.get("ok", false)):
		_fail("Could not register %s with choreography: %s" % [actor_id, str(registered)])
		return false
	var animation_player: AnimationPlayer = actor.get("animation_player")
	var idle_clip := _find_idle_clip(animation_player)
	if idle_clip.is_empty():
		_fail("%s animation carrier has no usable idle/standing clip." % actor_id.capitalize())
		return false
	actors[actor_id] = actor
	poses[actor_id] = pose
	idle_clips[actor_id] = idle_clip
	return true

func _find_idle_clip(animation_player: AnimationPlayer) -> String:
	if animation_player == null:
		return ""
	for clip_value in animation_player.get_animation_list():
		var normalized := String(clip_value).to_lower().replace("_", "").replace("-", "").replace(" ", "")
		if normalized.contains("idle") or normalized.contains("standing"):
			return String(clip_value)
	if not animation_player.get_animation_list().is_empty():
		return String(animation_player.get_animation_list()[0])
	return ""

func _build_sequence() -> Dictionary:
	var wren_pose := {
		"name": "Wren high-five reach",
		"duration": 4.45,
		"steps": [
			{"at": 0.0, "do": "look_at", "target": "reyna_highfive.head"},
			{"at": 0.3, "do": "lean", "forward_deg": 3.0, "side_deg": 0.0, "twist_deg": -2.0},
			{"at": 0.55, "do": "reach", "side": "right", "target": "highfive.wren_right"},
			{"at": 3.55, "do": "stop_reach", "side": "right"},
			{"at": 3.9, "do": "lean", "forward_deg": 0.0, "side_deg": 0.0, "twist_deg": 0.0},
			{"at": 4.2, "do": "stop_looking"}
		]
	}
	var reyna_pose := {
		"name": "Reyna high-five reach",
		"duration": 4.45,
		"steps": [
			{"at": 0.0, "do": "look_at", "target": "wren_highfive.head"},
			{"at": 0.3, "do": "lean", "forward_deg": 3.0, "side_deg": 0.0, "twist_deg": 2.0},
			{"at": 0.55, "do": "reach", "side": "right", "target": "highfive.reyna_right"},
			{"at": 3.55, "do": "stop_reach", "side": "right"},
			{"at": 3.9, "do": "lean", "forward_deg": 0.0, "side_deg": 0.0, "twist_deg": 0.0},
			{"at": 4.2, "do": "stop_looking"}
		]
	}
	var events: Array[Dictionary] = [
		{"at": 0.0, "actor": "wren", "action": "play_clip", "payload": {"tokens": [idle_clips["wren"]], "fade": 0.15}},
		{"at": 0.0, "actor": "reyna", "action": "play_clip", "payload": {"tokens": [idle_clips["reyna"]], "fade": 0.15}},
		{"at": 0.15, "actor": "wren", "action": "pose_script", "payload": {"script": wren_pose}},
		{"at": 0.15, "actor": "reyna", "action": "pose_script", "payload": {"script": reyna_pose}}
	]
	return {"name": "wren-reyna-contact-aware-high-five", "duration": 4.8, "events": events}

func _check_for_hand_contact() -> void:
	if not _demo_ready or _rebound_triggered or not are_both_hands_reaching():
		return
	var distance := current_hand_distance()
	# Trigger only when the recorded live skeleton fingertips are genuinely touching.
	if distance < 0.0 or distance > 0.005:
		return
	_contact_distance_at_impact = distance
	var result: Dictionary = contact_group.call("trigger_rebound", "wren.right", "reyna.right", 0.04, 0.35)
	if bool(result.get("ok", false)):
		_rebound_triggered = true
	else:
		_fail("Contact was detected but rebound failed: " + str(result))

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _fail(reason: String) -> void:
	_demo_error = reason
	push_error("Contact-aware high-five demo: " + reason)

func _create_stage() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#252a30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c4ccd4")
	environment.ambient_light_energy = 0.72
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-32.0, -28.0, 0.0)
	key.light_energy = 1.25
	key.shadow_enabled = true
	add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-2.0, 2.3, -1.8)
	fill.light_energy = 0.8
	fill.omni_range = 7.0
	fill.shadow_enabled = false
	add_child(fill)
	var floor := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(6.0, 6.0)
	floor.mesh = floor_mesh
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#42484d")
	floor_material.roughness = 0.92
	floor.material_override = floor_material
	floor.position.y = -0.025
	add_child(floor)
	var camera := Camera3D.new()
	camera.name = "HighFiveCamera"
	camera.position = Vector3(0.0, 1.9, -4.8)
	camera.fov = 42.0
	camera.current = true
	add_child(camera)
	camera.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
	var overlay := CanvasLayer.new()
	add_child(overlay)
	status_label = Label.new()
	status_label.position = Vector2(24.0, 20.0)
	status_label.add_theme_font_size_override("font_size", 20)
	status_label.add_theme_color_override("font_color", Color("#f3f0e8"))
	overlay.add_child(status_label)
