extends Node3D
## Standalone visual proof that Ara animation, procedural posing and the
## choreography timeline can drive one real character together.
## Open this scene and press R to replay.

const ARA_ACTOR := preload("res://scripts/presentation/ara_character_actor.gd")
const POSE_DIRECTOR := preload("res://scripts/posing/pose_director.gd")
const CHOREOGRAPHY_DIRECTOR := preload("res://scripts/posing/choreography_director.gd")
const WREN_BODY_PATH := "res://art/characters/ara_runtime/ara_player_female_body.glb"

var character_actor: Node3D
var pose_director: Node
var choreography_director: Node
var status_label: Label
var _demo_ready := false
var _demo_error := ""
var animation_clip_name := ""
var _demo_sequence: Dictionary = {}

func _ready() -> void:
	_create_stage()
	call_deferred("_setup_character")

func _process(_delta: float) -> void:
	if status_label == null:
		return
	if not _demo_ready:
		status_label.text = "WREN CHOREOGRAPHY TEST\n" + (_demo_error if not _demo_error.is_empty() else "Loading Ara character…")
		return
	var owners: Dictionary = pose_director.call("limb_owners")
	var owner_names := PackedStringArray()
	for owner in owners.keys():
		owner_names.append(String(owner))
	status_label.text = "WREN — REACH & GRASP\nR: replay    Timeline: %s  %.2fs\nActive controls: %s" % [
		String(choreography_director.call("state")),
		float(choreography_director.call("sequence_time")),
		", ".join(owner_names)
	]

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R and _demo_ready:
		replay()

func is_demo_ready() -> bool:
	return _demo_ready

func get_demo_error() -> String:
	return _demo_error

func replay() -> void:
	if not _demo_ready:
		return
	pose_director.call("stop_script")
	pose_director.call("relax")
	character_actor.call("play_idle")
	var result: Dictionary = choreography_director.call("start", _demo_sequence)
	if not bool(result.get("ok", false)):
		_demo_error = "Could not start choreography: " + str(result)
		push_error(_demo_error)

func _setup_character() -> void:
	character_actor = ARA_ACTOR.new() as Node3D
	character_actor.name = "Wren"
	character_actor.set("character_id", "wren")
	character_actor.set("body_variant", "female")
	add_child(character_actor)
	if not bool(character_actor.call("configure", WREN_BODY_PATH)):
		_fail("Ara could not load Wren's female character body.")
		return
	await get_tree().process_frame
	var model_root: Node3D = character_actor.get("model_root")
	if not is_instance_valid(model_root):
		_fail("Ara character loaded without a model root.")
		return
	var skeleton := _find_skeleton(model_root)
	if skeleton == null:
		_fail("Ara character body has no Skeleton3D.")
		return
	pose_director = POSE_DIRECTOR.new() as Node
	pose_director.name = "WrenPoseDirector"
	character_actor.add_child(pose_director)
	var capabilities: Dictionary = pose_director.call("setup", skeleton, {"id": "wren_demo"})
	if not bool(capabilities.get("reach_right", false)):
		_fail("Wren's Ara rig does not expose a usable right-arm reach: " + str(capabilities))
		return
	choreography_director = CHOREOGRAPHY_DIRECTOR.new() as Node
	choreography_director.name = "WrenChoreographyDirector"
	add_child(choreography_director)
	var registered: Dictionary = choreography_director.call(
		"register_actor", "wren", character_actor, pose_director, character_actor
	)
	if not bool(registered.get("ok", false)):
		_fail("Could not register Wren with choreography: " + str(registered))
		return
	_demo_sequence = _sequence_data()
	if _demo_sequence.is_empty():
		_fail(_demo_error if not _demo_error.is_empty() else "Could not build the Wren demo sequence.")
		return
	_demo_ready = true
	replay()

func _sequence_data() -> Dictionary:
	var animation_player: AnimationPlayer = character_actor.get("animation_player")
	var idle_clip := ""
	if animation_player != null:
		for clip_value in animation_player.get_animation_list():
			var normalized := String(clip_value).to_lower().replace("_", "").replace("-", "").replace(" ", "")
			if normalized.contains("idle") or normalized.contains("standing"):
				idle_clip = String(clip_value)
				break
		if idle_clip.is_empty() and not animation_player.get_animation_list().is_empty():
			idle_clip = String(animation_player.get_animation_list()[0])
	if idle_clip.is_empty():
		_demo_error = "Ara's animation carrier has no usable animation clips."
		return {}
	animation_clip_name = idle_clip
	var pose_script := {
		"name": "Wren reach and grasp",
		"duration": 2.55,
		"steps": [
			{"at": 0.0, "do": "look_at", "target": [0.0, 1.55, -2.5]},
			{"at": 0.18, "do": "lean", "forward_deg": 5.0, "side_deg": 0.0, "twist_deg": -3.0},
			{"at": 0.35, "do": "reach", "side": "right", "target": [0.22, 1.15, -0.38]},
			{"at": 0.95, "do": "grip", "side": "right", "amount": 0.85},
			{"at": 1.55, "do": "release_grip", "side": "right"},
			{"at": 1.7, "do": "stop_reach", "side": "right"},
			{"at": 2.0, "do": "lean", "forward_deg": 0.0, "side_deg": 0.0, "twist_deg": 0.0},
			{"at": 2.2, "do": "stop_looking"},
			{"at": 2.25, "do": "relax"}
		]
	}
	return {
		"name": "wren-reach-and-grasp",
		"duration": 2.7,
		"events": [
			{"at": 0.0, "actor": "wren", "action": "play_clip", "payload": {"tokens": [idle_clip], "fade": 0.15}},
			{"at": 0.0, "actor": "wren", "action": "pose_script", "payload": {"script": pose_script}}
		]
	}

func _fail(reason: String) -> void:
	_demo_error = reason
	push_error("Wren choreography demo: " + reason)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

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
	fill.light_energy = 1.0
	fill.omni_range = 6.0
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
	camera.name = "DemoCamera"
	camera.position = Vector3(1.35, 1.65, -3.65)
	camera.fov = 38.0
	camera.current = true
	add_child(camera)
	camera.look_at(Vector3(0.0, 0.9, 0.0), Vector3.UP)
	var overlay := CanvasLayer.new()
	add_child(overlay)
	status_label = Label.new()
	status_label.position = Vector2(24.0, 20.0)
	status_label.add_theme_font_size_override("font_size", 20)
	status_label.add_theme_color_override("font_color", Color("#f3f0e8"))
	overlay.add_child(status_label)
