extends SceneTree
## Deterministic tests for N-participant contact constraints.
const CONTACT_GROUP := preload("res://scripts/posing/pose_contact_group.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_two_participant_contact()
	_test_three_participant_group()
	_test_shared_participant_multiple_contacts()
	_test_rebound_and_recovery()
	_test_fixed_participant_and_validation()
	_test_cleanup()
	_finish()

func _test_two_participant_contact() -> void:
	var group = CONTACT_GROUP.new()
	var goal_a := func() -> Vector3: return Vector3.ZERO
	var goal_b := func() -> Vector3: return Vector3.ZERO
	_check(group.register_participant("wren.hand", goal_a, 0.08).ok, "register first hand")
	_check(group.register_participant("reyna.hand", goal_b, 0.08).ok, "register second hand")
	_check(group.add_contact("wren.hand", "reyna.hand").ok, "add two-hand contact")
	var result: Dictionary = group.solve()
	_check(bool(result.get("ok", false)), "two-participant solve succeeds")
	var positions: Dictionary = result.get("positions", {})
	var distance := (positions["wren.hand"] as Vector3).distance_to(positions["reyna.hand"] as Vector3)
	_check(distance >= 0.159, "two hands remain at least their combined radius apart")
	_check(bool(result.get("converged", false)), "two-hand contact converges")

func _test_three_participant_group() -> void:
	var group = CONTACT_GROUP.new()
	var goals := {"one": func() -> Vector3: return Vector3.ZERO, "two": func() -> Vector3: return Vector3.ZERO, "three": func() -> Vector3: return Vector3.ZERO}
	for participant_id in ["one", "two", "three"]:
		_check(group.register_participant(participant_id, goals[participant_id], 0.25).ok, "register group participant " + participant_id)
	_check(group.add_contact("one", "two", 0.5).ok, "add first group edge")
	_check(group.add_contact("two", "three", 0.5).ok, "add second group edge")
	_check(group.add_contact("one", "three", 1.0).ok, "add closing group edge")
	var result: Dictionary = group.solve(48, 0.001)
	_check(bool(result.get("ok", false)), "three-participant solve succeeds")
	_check(group.participant_ids().size() == 3, "group has no two-actor cap")
	_check(bool(result.get("converged", false)), "three-participant contact graph converges")
	_check(float(result.get("maximum_penetration_m", 1.0)) <= 0.001, "all three pair constraints are satisfied")

func _test_shared_participant_multiple_contacts() -> void:
	var group = CONTACT_GROUP.new()
	var zero := func() -> Vector3: return Vector3.ZERO
	for participant_id in ["centre", "left", "right", "rear"]:
		_check(group.register_participant(participant_id, zero, 0.1).ok, "register " + participant_id)
	_check(group.add_contact("centre", "left").ok, "centre-left contact")
	_check(group.add_contact("centre", "right").ok, "centre-right contact")
	_check(group.add_contact("centre", "rear").ok, "centre-rear contact")
	var result: Dictionary = group.solve(64, 0.001)
	_check(bool(result.get("ok", false)), "multi-contact solve succeeds")
	_check(result["contacts"].size() == 3, "one participant can take part in multiple contacts")

func _test_rebound_and_recovery() -> void:
	var group = CONTACT_GROUP.new()
	var zero := func() -> Vector3: return Vector3.ZERO
	group.register_participant("first", zero, 0.1)
	group.register_participant("second", zero, 0.1)
	group.add_contact("first", "second")
	var base: Dictionary = group.solve()
	var base_distance := (base["positions"]["first"] as Vector3).distance_to(base["positions"]["second"] as Vector3)
	_check(group.trigger_rebound("first", "second", 0.12, 0.2).ok, "trigger impact rebound")
	var impact: Dictionary = group.solve()
	var impact_distance := (impact["positions"]["first"] as Vector3).distance_to(impact["positions"]["second"] as Vector3)
	_check(impact_distance > base_distance + 0.1, "rebound separates the contact anchors")
	_check(group.advance_rebounds(0.1).ok, "advance rebound envelope")
	var recovery: Dictionary = group.solve()
	var recovery_distance := (recovery["positions"]["first"] as Vector3).distance_to(recovery["positions"]["second"] as Vector3)
	_check(recovery_distance < impact_distance and recovery_distance > base_distance, "rebound smoothly recovers toward contact")
	_check(group.advance_rebounds(0.2).ok, "finish rebound envelope")
	var settled: Dictionary = group.solve()
	var settled_distance := (settled["positions"]["first"] as Vector3).distance_to(settled["positions"]["second"] as Vector3)
	_check(absf(settled_distance - base_distance) < 0.001, "contact constraint remains after rebound recovery")


func _test_fixed_participant_and_validation() -> void:
	var group = CONTACT_GROUP.new()
	var fixed := func() -> Vector3: return Vector3.ZERO
	var moving := func() -> Vector3: return Vector3(0.05, 0.0, 0.0)
	_check(group.register_participant("fixed", fixed, 0.1, 0.0).ok, "register immovable participant")
	_check(group.register_participant("moving", moving, 0.1, 1.0).ok, "register movable participant")
	_check(group.add_contact("fixed", "moving").ok, "add fixed/movable contact")
	var result: Dictionary = group.solve()
	var positions: Dictionary = result.get("positions", {})
	_check((positions["fixed"] as Vector3).is_equal_approx(Vector3.ZERO), "zero-mobility participant stays fixed")
	_check((positions["moving"] as Vector3).distance_to(Vector3.ZERO) >= 0.199, "movable participant absorbs the correction")
	_check(not group.register_participant("", fixed, 0.1).ok, "reject empty participant id")
	_check(not group.register_participant("bad", Callable(), 0.1).ok, "reject invalid goal Callable")
	_check(not group.register_participant("negative", fixed, -0.1).ok, "reject negative radius")
	_check(not group.add_contact("fixed", "missing").ok, "reject unknown contact participant")
	_check(not group.solve(0).ok, "reject zero solver iterations")

func _test_cleanup() -> void:
	var group = CONTACT_GROUP.new()
	var zero := func() -> Vector3: return Vector3.ZERO
	group.register_participant("a", zero, 0.1)
	group.register_participant("b", zero, 0.1)
	group.add_contact("a", "b")
	_check(group.unregister_participant("a").ok, "unregister participant")
	_check(group.participant_ids().size() == 1, "participant cleanup updates registry")
	_check(group.contact_count() == 0, "unregister removes attached contact edges")
	_check(not group.target("a").is_valid(), "removed participant has no target Callable")

func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)

func _finish() -> void:
	if failures.is_empty():
		print("POSE_CONTACT_GROUP_TEST: PASS")
		quit(0)
	else:
		push_error("POSE_CONTACT_GROUP_TEST: %d failure(s)" % failures.size())
		for failure in failures:
			push_error(failure)
		quit(1)
