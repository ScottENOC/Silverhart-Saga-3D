extends "res://tests/posing_test_base.gd"
## Geometric support-polygon evaluation and minimum-clearance correction.

const SupportPolygonSolver := preload("res://scripts/posing/support_polygon_solver.gd")

func _run() -> void:
	var square := [
		Vector3(-1.0, 0.0, -1.0),
		Vector3(1.0, 0.0, -1.0),
		Vector3(1.0, 0.0, 1.0),
		Vector3(-1.0, 0.0, 1.0),
		Vector3(-1.0, 0.0, -1.0),
	]
	var centred := SupportPolygonSolver.evaluate(Vector3(0.0, 1.0, 0.0), square)
	_check(bool(centred["valid"]), "four support corners build a valid polygon")
	_check(centred["status"] == "balanced", "projected centre inside support polygon is balanced")
	_near(float(centred["minimum_clearance_m"]), 1.0, 1e-4, "centre has one metre edge clearance")
	_check(centred["support_vertex_count"] == 4, "duplicate and interior points are removed from the hull")

	var outside := SupportPolygonSolver.evaluate(Vector3(2.0, 1.0, 0.0), square)
	_check(outside["status"] == "correction_required", "centre outside support polygon requests correction")
	_near_v(outside["correction_world"], Vector3(-1.0, 0.0, 0.0), 1e-4, "outside correction is the shortest horizontal shift")

	var margin := SupportPolygonSolver.evaluate(Vector3(0.0, 1.0, 0.0), square, Vector3.UP, 0.2)
	_check(margin["status"] == "balanced", "centre satisfies a positive stability margin")
	_near(float(margin["corrected_minimum_clearance_m"]), 1.0, 1e-4, "margin is retained after correction")
	var near_edge := SupportPolygonSolver.evaluate(Vector3(0.95, 1.0, 0.0), square, Vector3.UP, 0.2)
	_check(near_edge["status"] == "correction_required", "near-edge centre is moved inside requested margin")
	_near_v(near_edge["correction_world"], Vector3(-0.15, 0.0, 0.0), 1e-4, "margin correction is the minimum inward shift")

	var line := SupportPolygonSolver.evaluate(Vector3.ZERO, [Vector3.LEFT, Vector3.RIGHT])
	_check(not bool(line["valid"]) and line["status"] == "insufficient_support", "line support is not misreported as a stable area")
	var invalid_up := SupportPolygonSolver.evaluate(Vector3.ZERO, square, Vector3.ZERO)
	_check(not bool(invalid_up["valid"]) and invalid_up["status"] == "invalid_input", "zero up axis is rejected")
	var invalid_vertex := SupportPolygonSolver.evaluate(Vector3.ZERO, [Vector3.ZERO, Vector3.RIGHT, "bad"])
	_check(not bool(invalid_vertex["valid"]), "non-vector support vertices are rejected")
