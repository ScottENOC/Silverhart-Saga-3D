extends "res://tests/posing_test_base.gd"
## Weighted skeletal COM proxy: validation, aliases, world transforms and current pose sampling.

const Fixtures := preload("res://tests/posing_fixtures.gd")
const ComProxy := preload("res://scripts/posing/skeleton_com_proxy.gd")

func _run() -> void:
	var actor := Node3D.new()
	root.add_child(actor)
	var skeleton := Fixtures.make_skeleton(Fixtures.adult(), [], actor, {"legs": true})
	var profile := [
		{"bones": ["Pelvis", "Hips"], "weight": 2.0},
		{"bones": ["UpperChest", "Spine2"], "weight": 3.0},
		{"bones": ["Head"], "weight": 1.0},
	]
	var result := ComProxy.estimate(skeleton, profile)
	_check(bool(result["valid"]), "a profile resolves its first available bone aliases")
	_check(result["sample_count"] == 3, "each weighted landmark is reported")
	var hips := skeleton.get_bone_global_pose(skeleton.find_bone("Hips")).origin
	var chest := skeleton.get_bone_global_pose(skeleton.find_bone("Spine2")).origin
	var head := skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin
	var expected := (hips * 2.0 + chest * 3.0 + head) / 6.0
	_near_v(result["centre_of_mass_world"], expected, 1e-4, "COM proxy is the weighted landmark average")

	actor.global_position = Vector3(3.0, 2.0, -4.0)
	var moved := ComProxy.estimate(skeleton, profile)
	_check(bool(moved["valid"]), "proxy remains valid after actor movement")
	_near_v(moved["centre_of_mass_world"], expected + actor.global_position, 1e-4, "landmarks are returned in world space")

	_check(not bool(ComProxy.estimate(skeleton, []).get("valid", false)), "empty profile is rejected")
	_check(not bool(ComProxy.estimate(skeleton, [{"bones": ["Missing"], "weight": 1.0}]).get("valid", false)), "unresolved aliases are rejected")
	_check(not bool(ComProxy.estimate(skeleton, [{"bones": ["Hips"], "weight": 0.0}]).get("valid", false)), "zero mass weights are rejected")
	_check(not bool(ComProxy.estimate(skeleton, [{"bones": ["Hips"], "weight": 1.0, "offset": Vector2.ONE}]).get("valid", false)), "non-vector offsets are rejected")
	actor.queue_free()
