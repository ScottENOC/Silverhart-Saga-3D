extends Node3D
## Multi-character proof of reusable Ara choreography.
## Wren and Reyna move around Aldric on one shared timeline; press R to replay.

const ARA_ACTOR := preload("res://scripts/presentation/ara_character_actor.gd")
const POSE_DIRECTOR := preload("res://scripts/posing/pose_director.gd")
const CHOREOGRAPHY_DIRECTOR := preload("res://scripts/posing/choreography_director.gd")
const ACTOR_CONFIG := {
	"wren": {"body": "res://art/characters/ara_runtime/ara_player_female_body.glb", "variant": "female", "start": Vector3(-1.8, 0.0, 0.0)},
	"reyna": {"body": "res://art/characters/ara_runtime/ara_player_female_body.glb", "variant": "female", "start": Vector3(1.8, 0.0, 0.0)},
	"aldric": {"body": "res://art/characters/ara_runtime/ara_player_male_body.glb", "variant": "male", "start": Vector3(0.0, 0.0, 0.0)},
}

var character_actor: Node3D
var pose_director: Node
var choreography_director: Node
var status_label: Label
var actors: Dictionary = {}
var pose_directors: Dictionary = {}
var animation_clip_names: Dictionary = {}
var _demo_ready := false
var _demo_error := ""
var _demo_sequence: Dictionary = {}

func _ready() -> void:
	_create_stage()
	call_deferred("_setup_characters")

func _process(_delta: float) -> void:
	if status_label == null:
		return
	if not _demo_ready:
		status_label.text = "MULTI-CHARACTER CHOREOGRAPHY\n" + (_demo_error if not _demo_error.is_empty() else "Loading three Ara characters…")
		return
	status_label.text = "WREN + REYNA / ALDRIC\nR: replay    Timeline: %s  %.2fs\nActors: %s" % [
		String(choreography_director.call("state")),
		float(choreography_director.call("sequence_time")),
		", ".join(PackedStringArray(choreography_director.call("registered_actor_ids")))
	]

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R and _demo_ready:
		replay()

func is_demo_ready() -> bool:
	return _demo_ready

func get_demo_error() -> String:
	return _demo_error

func get_character_actor() -> Node3D:
	return character_actor

func get_pose_director() -> Node:
	return pose_director

func get_choreography_director() -> Node:
	return choreography_director

func get_actor(actor_id: String) -> Node3D:
	return actors.get(actor_id) as Node3D

func get_pose(actor_id: String) -> Node:
	return pose_directors.get(actor_id) as Node

func replay() -> void:
	if not _demo_ready:
		return
	for pose in pose_directors.values():
		pose.call("stop_script")
		pose.call("relax")
	var result: Dictionary = choreography_director.call("start", _demo_sequence)
	if not bool(result.get("ok", false)):
		_demo_error = "Could not start choreography: " + str(result)
		push_error(_demo_error)

func _setup_characters() -> void:
	choreography_director = CHOREOGRAPHY_DIRECTOR.new() as Node
	choreography_director.name = "ChoreographyDirector"
	add_child(choreography_director)
	for actor_id in ["aldric", "wren", "reyna"]:
		if not await _setup_actor(actor_id):
			return
	character_actor = actors["wren"]
	pose_director = pose_directors["wren"]
	_demo_sequence = _sequence_data()
	if _demo_sequence.is_empty():
		_fail(_demo_error if not _demo_error.is_empty() else "Could not build the multi-character sequence.")
		return
	_demo_ready = true
	replay()

func _setup_actor(actor_id: String) -> bool:
	var config: Dictionary = ACTOR_CONFIG[actor_id]
	var actor := ARA_ACTOR.new() as Node3D
	actor.name = actor_id.capitalize()
	actor.set("character_id", actor_id)
	actor.set("body_variant", config["variant"])
	actor.position = config["start"]
	add_child(actor)
	if not bool(actor.call("configure", String(config["body"]))):
		_fail("Ara could not load the %s body for %s." % [config["variant"], actor_id])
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
	var capabilities: Dictionary = pose.call("setup", skeleton, {"id": actor_id + "_choreography_demo"})
	if not bool(capabilities.get("reach_right", false)) or not bool(capabilities.get("reach_left", false)):
		_fail("%s rig does not expose both arm reaches: %s" % [actor_id.capitalize(), str(capabilities)])
		return false
	var registered: Dictionary = choreography_director.call("register_actor", actor_id, actor, pose, actor)
	if not bool(registered.get("ok", false)):
		_fail("Could not register %s with choreography: %s" % [actor_id, str(registered)])
		return false
	var clip := _find_idle_clip(actor)
	if clip.is_empty():
		_fail("%s animation carrier has no usable idle/standing clip." % actor_id.capitalize())
		return false
	actors[actor_id] = actor
	pose_directors[actor_id] = pose
	animation_clip_names[actor_id] = clip
	return true

func _find_idle_clip(actor: Node3D) -> String:
	var animation_player: AnimationPlayer = actor.get("animation_player")
	if animation_player == null:
		return ""
	for clip_value in animation_player.get_animation_list():
		var normalized := String(clip_value).to_lower().replace("_", "").replace("-", "").replace(" ", "")
		if normalized.contains("idle") or normalized.contains("standing"):
			return String(clip_value)
	if not animation_player.get_animation_list().is_empty():
		return String(animation_player.get_animation_list()[0])
	return ""

func _sequence_data() -> Dictionary:
	var wren_pose := {
		"name": "Wren reaches toward Reyna",
		"duration": 2.65,
		"steps": [
			{"at": 0.0, "do": "look_at", "target": [0.0, 1.55, -2.5]},
			{"at": 0.18, "do": "lean", "forward_deg": 4.0, "side_deg": -2.0, "twist_deg": -3.0},
			{"at": 0.35, "do": "reach", "side": "right", "target": [0.0, 1.30, -0.55]},
			{"at": 1.0, "do": "grip", "side": "right", "amount": 0.75},
			{"at": 1.75, "do": "release_grip", "side": "right"},
			{"at": 1.9, "do": "stop_reach", "side": "right"},
			{"at": 2.15, "do": "lean", "forward_deg": 0.0, "side_deg": 0.0, "twist_deg": 0.0},
			{"at": 2.4, "do": "stop_looking"},
			{"at": 2.45, "do": "relax"}
		]
	}
	var reyna_pose := {
		"name": "Reyna answers Wren",
		"duration": 2.65,
		"steps": [
			{"at": 0.0, "do": "look_at", "target": [-0.85, 1.55, -2.5]},
			{"at": 0.3, "do": "lean", "forward_deg": 3.0, "side_deg": 1.0, "twist_deg": 3.0},
			{"at": 0.5, "do": "reach", "side": "left", "target": [0.0, 1.30, -0.55]},
			{"at": 1.1, "do": "grip", "side": "left", "amount": 0.65},
			{"at": 1.8, "do": "release_grip", "side": "left"},
			{"at": 1.95, "do": "stop_reach", "side": "left"},
			{"at": 2.2, "do": "lean", "forward_deg": 0.0, "side_deg": 0.0, "twist_deg": 0.0},
			{"at": 2.45, "do": "stop_looking"},
			{"at": 2.5, "do": "relax"}
		]
	}
	var events: Array[Dictionary] = []
	for actor_id in ["aldric", "wren", "reyna"]:
		events.append({"at": 0.0, "actor": actor_id, "action": "play_clip", "payload": {"tokens": [animation_clip_names[actor_id]], "fade": 0.18}})
	events.append({"at": 0.0, "actor": "wren", "action": "set_root_relative", "payload": {"target_actor": "aldric", "offset": [-0.85, 0.0, 0.0], "duration": 0.8, "easing": "smoothstep"}})
	events.append({"at": 0.0, "actor": "reyna", "action": "set_root_relative", "payload": {"target_actor": "aldric", "offset": [0.85, 0.0, 0.0], "duration": 0.8, "easing": "smoothstep"}})
	events.append({"at": 0.15, "actor": "wren", "action": "pose_script", "payload": {"script": wren_pose}})
	events.append({"at": 0.15, "actor": "reyna", "action": "pose_script", "payload": {"script": reyna_pose}})
	return {"name": "wren-reyna-aldric-three-person-interaction", "duration": 3.2, "events": events}

func _fail(reason: String) -> void:
	_demo_error = reason
	push_error("Multi-character choreography demo: " + reason)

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
	fill.omni_range = 8.0
	fill.shadow_enabled = false
	add_child(fill)
	var floor := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(7.0, 7.0)
	floor.mesh = floor_mesh
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#42484d")
	floor_material.roughness = 0.92
	floor.material_override = floor_material
	floor.position.y = -0.025
	add_child(floor)
	var camera := Camera3D.new()
	camera.name = "DemoCamera"
	camera.position = Vector3(0.0, 1.9, -5.4)
	camera.fov = 42.0
	camera.current = true
	add_child(camera)
	camera.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)
	var overlay := CanvasLayer.new()
	add_child(overlay)
	status_label = Label.new()
	status_label.position = Vector2(24.0, 20.0)
	status_label.add_theme_font_size_override("font_size", 20)
	status_label.add_theme_color_override("font_color", Color("#f3f0e8"))
	overlay.add_child(status_label)
