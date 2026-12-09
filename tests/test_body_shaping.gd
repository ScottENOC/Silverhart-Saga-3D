extends SceneTree

func _initialize() -> void:
	_run()
	quit(0)


func _run() -> void:
	var support_spec := {
		"sides": [{"nipple": [0.08, 0.5, 0.12], "R": 0.08, "zw": 0.02}, {"nipple": [-0.08, 0.5, 0.12], "R": 0.08, "zw": 0.02}],
		"support": 1.0,
		"compression": 0.0,
		"firmness": 0.5
	}
	var chest := PackedVector3Array([Vector3(0.08, 0.5, 0.16), Vector3(0.08, 0.5, 0.16), Vector3(2.0, 2.0, 2.0)])
	var pushed := BodyShaping.displace(chest, support_spec)
	assert(pushed[0].y > 0.0, "Support should lift the lower breast tissue")
	assert(pushed[0].x < 0.0, "Support should move tissue toward the midline")
	assert(pushed[0].z > 0.0, "Support should move tissue slightly forward")
	assert(pushed[2].length_squared() < 1.0e-12, "The displacement field must be zero outside its compact footprint")

	var compression_spec := support_spec.duplicate(true)
	compression_spec["support"] = 0.0
	compression_spec["compression"] = 1.0
	var compression_points := PackedVector3Array([Vector3(0.11, 0.5, 0.16), Vector3(2.0, 2.0, 2.0)])
	var compressed := BodyShaping.displace(compression_points, compression_spec)
	assert(compressed[0].z < 0.0, "Compression should flatten tissue toward the chest wall")
	assert(compressed[0].x > 0.0, "Compression should spread tissue laterally away from the chest centre")
	var neutral_spec := support_spec.duplicate(true)
	neutral_spec["support"] = 0.0
	var neutral := BodyShaping.displace(chest, neutral_spec)
	assert(neutral[0].length_squared() < 1.0e-12, "A neutral bra should not deform the body")
	assert(BodyShaping.validate_spec(support_spec).is_empty(), "Valid bilateral body-shape spec should pass validation")
	print("BODY_SHAPING_TEST: PASS")
