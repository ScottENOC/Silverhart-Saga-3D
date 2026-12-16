extends SceneTree
## Captures Garrick's live Hollow Tankard bar-wiping activity from the real
## campaign scene. The resulting frames are assembled into a review GIF by CI.

const FRAME_COUNT := 96 # One 3.2-second wipe cycle at 30 fps.
const CAPTURE_DIR := "res://artifacts/garrick-bar-wipe-frames"
const WORLD_SCENE := "res://scenes/main.tscn"
const CAPTURE_SIZE := Vector2i(960, 540)

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	Engine.max_fps = 30
	root.size = CAPTURE_SIZE

	var packed := load(WORLD_SCENE) as PackedScene
	if packed == null:
		_fail("Could not load the campaign WorldRoot scene.")
		return

	var world := packed.instantiate() as Node3D
	if world == null:
		_fail("Campaign WorldRoot did not instantiate as Node3D.")
		return
	root.add_child(world)

	# Complete the ordinary character-creator flow with its default profile.
	# This exercises the same WorldRoot campaign construction used in-game,
	# without requiring mouse input in the capture runner.
	var creator: Node
	for _frame in range(1800):
		await process_frame
		creator = world.find_child("PlayerCharacterCreator", true, false)
		if creator != null:
			break
	if creator == null:
		_fail("Timed out waiting for the campaign character creator.")
		return
	creator.call("_finish")

	# Wait for the actual tavern presenter to create Garrick's controller and
	# for the shared reach layer to take ownership of his wiping arm.
	var controller: GarrickBarWipeController
	for _frame in range(3600):
		await process_frame
		controller = world.find_child("GarrickBarWipeController", true, false) as GarrickBarWipeController
		if controller != null and controller.choreography != null and controller.pose_director != null:
			if controller.choreography.state() == "playing" and controller.pose_director.reach_layer != null:
				if controller.pose_director.reach_layer.is_reaching(&"right"):
					break
	if controller == null or controller.choreography == null or controller.pose_director == null:
		_fail("Garrick's live bar-wipe controller did not initialise.")
		return
	if controller.choreography.state() != "playing" or not controller.pose_director.reach_layer.is_reaching(&"right"):
		_fail("Garrick's shared choreography did not enter its active wiping pose.")
		return

	# Frame the real actor, tracked wipe path and bar from a three-quarter view.
	var actor := controller.get("_actor_root") as Node3D
	var wipe_start: Vector3 = controller.get("_wipe_start_world")
	var wipe_end: Vector3 = controller.get("_wipe_end_world")
	var wipe_midpoint := wipe_start.lerp(wipe_end, 0.5)
	var camera := Camera3D.new()
	camera.name = "GarrickBarWipeReviewCamera"
	camera.fov = 43.0
	camera.position = wipe_midpoint + Vector3(2.8, 2.2, -5.2)
	root.add_child(camera)
	camera.look_at(wipe_midpoint + Vector3(0.0, 0.25, 0.0), Vector3.UP)
	camera.make_current()

	# Remove menus/HUD from the review capture while retaining the tavern scene.
	for canvas in root.find_children("*", "CanvasLayer", true, false):
		canvas.visible = false

	for _frame in range(8):
		await process_frame
	await RenderingServer.frame_post_draw

	var output_dir := ProjectSettings.globalize_path(CAPTURE_DIR)
	var mkdir_error := DirAccess.make_dir_recursive_absolute(output_dir)
	if mkdir_error != OK:
		_fail("Could not create capture output directory: %s" % output_dir)
		return

	for frame_index in range(FRAME_COUNT):
		await process_frame
		await RenderingServer.frame_post_draw
		var frame_image := root.get_texture().get_image()
		if frame_image.is_empty():
			_fail("Viewport returned an empty image at frame %d." % frame_index)
			return
		var filename := "frame_%04d.png" % frame_index
		var save_error := frame_image.save_png(output_dir.path_join(filename))
		if save_error != OK:
			_fail("Could not save %s (error %d)." % [filename, save_error])
			return

	print("GARRICK_BAR_WIPE_CAPTURE=PASS")
	print("GARRICK_BAR_WIPE_ACTOR=", actor.get_path() if actor != null else "missing")
	print("GARRICK_BAR_WIPE_FRAMES=", FRAME_COUNT)
	print("GARRICK_BAR_WIPE_OUTPUT=", output_dir)
	quit(0)

func _fail(message: String) -> void:
	push_error("GARRICK BAR WIPE GIF CAPTURE: " + message)
	quit(1)
