extends SceneTree


func _initialize() -> void:
	await process_frame
	var rig := OrbitCameraRig.new()
	var pitch_pivot := Node3D.new()
	pitch_pivot.name = "PitchPivot"
	rig.add_child(pitch_pivot)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	pitch_pivot.add_child(camera)

	root.add_child(rig)
	await process_frame

	assert(rig.pitch_pivot == pitch_pivot, "OrbitCameraRig resolves its required pitch pivot.")
	assert(rig.camera == camera, "OrbitCameraRig resolves its required camera.")
	assert(is_equal_approx(camera.position.z, rig.zoom_distance), "The rig applies its initial zoom distance.")
	assert(is_equal_approx(pitch_pivot.rotation_degrees.x, -52.0), "The rig applies its initial downward pitch.")

	rig.queue_free()
	await process_frame
	print("Orbit camera rig hierarchy test passed.")
	quit(0)
