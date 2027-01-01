extends "res://tests/posing_test_base.gd"
## Foot-support patch geometry and PoseDirector integration.

const Builder := preload("res://scripts/posing/foot_support_patch_builder.gd")
const Fixtures := preload("res://tests/posing_fixtures.gd")
const PoseDirector := preload("res://scripts/posing/pose_director.gd")

const PROFILE := {"heel_extent_m": 0.07, "toe_extent_m": 0.16, "half_width_m": 0.045}

func _run() -> void:
	var patch := Builder.build(Vector3.ZERO, Vector3.FORWARD, Vector3.UP, PROFILE)
	_check(bool(patch["valid"]), "an authored foot profile builds a support patch")
	_check(patch["vertices_world"].size() == 4, "a sole patch has four heel/toe corners")
	var vertices: Array = patch["vertices_world"]
	_near((vertices[0] as Vector3).distance_to(vertices[1]), 0.09, 1e-4, "heel edge uses the authored full width")
	_near((vertices[1] as Vector3).distance_to(vertices[2]), 0.23, 1e-4, "side edge spans authored heel and toe extents")
	var rotated := Builder.build(Vector3(2, 0, 3), Vector3.RIGHT, Vector3.UP, PROFILE)
	_check(bool(rotated["valid"]), "support patch follows the foot's world-facing direction")
	var rotated_vertices: Array = rotated["vertices_world"]
	_near((rotated_vertices[0] as Vector3).distance_to(rotated_vertices[1]), 0.09, 1e-4, "rotated patch preserves its width")
	_check(not bool(Builder.build(Vector3.ZERO, Vector3.UP, Vector3.UP, PROFILE)["valid"]), "vertical foot-forward is rejected against a horizontal support plane")
	_check(not bool(Builder.build(Vector3.ZERO, Vector3.FORWARD, Vector3.UP, {})["valid"]), "missing footwear dimensions are not guessed")
	_check(not bool(Builder.build(Vector3.ZERO, Vector3.FORWARD, Vector3.ZERO, PROFILE)["valid"]), "zero up axis is rejected")
	_test_director_support_geometry()


func _test_director_support_geometry() -> void:
	var actor := Node3D.new()
	root.add_child(actor)
	var skeleton := Fixtures.make_skeleton(Fixtures.adult(), [], actor, {"legs": true})
	var director: Node = PoseDirector.new()
	actor.add_child(director)
	var caps: Dictionary = director.setup(skeleton)
	_check(bool(caps.get("feet", false)), "director exposes support geometry when the bilateral foot layer is ready")
	var empty: Dictionary = director.support_geometry(PROFILE)
	_check(not bool(empty["valid"]), "unplanted feet do not fabricate a support area")
	_check(bool(director.plant_foot(&"left")["ok"]), "left foot can be planted")
	var one_foot: Dictionary = director.support_geometry(PROFILE)
	_check(bool(one_foot["valid"]) and one_foot["support_vertices_world"].size() == 4, "one planted foot contributes its sole patch")
	_check(bool(director.plant_foot(&"right")["ok"]), "right foot can also be planted")
	var two_feet: Dictionary = director.support_geometry(PROFILE)
	_check(bool(two_feet["valid"]) and two_feet["support_vertices_world"].size() == 8, "two planted feet contribute both patches")
	_check(not bool(director.support_geometry({})["valid"]), "invalid footwear profiles fail without fabricating dimensions")
	actor.free()
