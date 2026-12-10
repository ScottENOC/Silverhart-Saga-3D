extends RefCounted
## Joint, deterministic contact constraints for any number of presentation anchors.
## Each participant supplies a Callable returning its desired world position. Pairwise minimum-separation
## constraints are projected together, so a group is not restricted to two actors.
## Presentation-only: feed target(id) to PoseDirector.reach() or another presentation goal.

const DEFAULT_ITERATIONS := 24
const DEFAULT_TOLERANCE_M := 0.0001
var _participants: Dictionary = {}
var _contacts: Array = []
var _rebound_contacts: Array = []

func register_participant(participant_id: String, desired_position: Callable, radius_m: float, mobility: float = 1.0) -> Dictionary:
	if participant_id.strip_edges().is_empty():
		return _fail("participant id must not be empty")
	if _participants.has(participant_id):
		return _fail("participant '%s' is already registered" % participant_id)
	if not desired_position.is_valid():
		return _fail("participant '%s' needs a valid desired-position Callable" % participant_id)
	if not is_finite(radius_m) or radius_m < 0.0:
		return _fail("participant radius must be finite and non-negative")
	if not is_finite(mobility) or mobility < 0.0:
		return _fail("participant mobility must be finite and non-negative")
	_participants[participant_id] = {"goal": desired_position, "radius_m": radius_m, "mobility": mobility}
	return _ok()

func unregister_participant(participant_id: String) -> Dictionary:
	if not _participants.has(participant_id):
		return _fail("participant '%s' is not registered" % participant_id)
	_participants.erase(participant_id)
	for index in range(_contacts.size() - 1, -1, -1):
		var contact: Dictionary = _contacts[index]
		if contact["a"] == participant_id or contact["b"] == participant_id:
			_contacts.remove_at(index)
	for index in range(_rebound_contacts.size() - 1, -1, -1):
		var rebound: Dictionary = _rebound_contacts[index]
		if rebound["a"] == participant_id or rebound["b"] == participant_id:
			_rebound_contacts.remove_at(index)
	return _ok()

func add_contact(first_id: String, second_id: String, minimum_separation_m: float = -1.0) -> Dictionary:
	if first_id == second_id:
		return _fail("a participant cannot contact itself")
	if not _participants.has(first_id) or not _participants.has(second_id):
		return _fail("both contact participants must be registered")
	if not is_finite(minimum_separation_m) or minimum_separation_m < -1.0:
		return _fail("minimum separation must be -1 (automatic) or finite and non-negative")
	for contact in _contacts:
		if (contact["a"] == first_id and contact["b"] == second_id) or (contact["a"] == second_id and contact["b"] == first_id):
			return _fail("contact between '%s' and '%s' already exists" % [first_id, second_id])
	_contacts.append({"a": first_id, "b": second_id, "minimum_separation_m": minimum_separation_m})
	return _ok()

func remove_contact(first_id: String, second_id: String) -> Dictionary:
	for index in range(_contacts.size() - 1, -1, -1):
		var contact: Dictionary = _contacts[index]
		if (contact["a"] == first_id and contact["b"] == second_id) or (contact["a"] == second_id and contact["b"] == first_id):
			_contacts.remove_at(index)
			return _ok()
	return _fail("contact edge does not exist")

func target(participant_id: String) -> Callable:
	if not _participants.has(participant_id):
		return Callable()
	return Callable(self, "_target_position").bind(participant_id)

func participant_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for participant_id in _participants.keys():
		ids.append(String(participant_id))
	ids.sort()
	return ids

func contact_count() -> int:
	return _contacts.size()


## Apply a short, deterministic separation impulse after a detected contact.
## The displacement decays smoothly to zero over duration_s while minimum-separation constraints remain active.
func trigger_rebound(first_id: String, second_id: String, displacement_m: float = 0.08, duration_s: float = 0.22) -> Dictionary:
	if not _has_contact(first_id, second_id):
		return _fail("rebound requires an existing contact edge")
	if not is_finite(displacement_m) or displacement_m <= 0.0:
		return _fail("rebound displacement must be finite and positive")
	if not is_finite(duration_s) or duration_s <= 0.0:
		return _fail("rebound duration must be finite and positive")
	var result := solve()
	if not bool(result.get("ok", false)):
		return _fail(String(result.get("reason", "could not solve contact before rebound")))
	var positions: Dictionary = result["positions"]
	var delta: Vector3 = positions[second_id] - positions[first_id]
	var normal := delta.normalized() if delta.length_squared() > 1e-10 else Vector3.RIGHT
	_rebound_contacts.append({"a": first_id, "b": second_id, "normal": normal, "displacement_m": displacement_m, "duration_s": duration_s, "elapsed_s": 0.0})
	return _ok()


func advance_rebounds(delta: float) -> Dictionary:
	if not is_finite(delta) or delta < 0.0:
		return _fail("rebound delta must be finite and non-negative")
	for index in range(_rebound_contacts.size() - 1, -1, -1):
		var rebound: Dictionary = _rebound_contacts[index]
		rebound["elapsed_s"] = float(rebound["elapsed_s"]) + delta
		if float(rebound["elapsed_s"]) >= float(rebound["duration_s"]):
			_rebound_contacts.remove_at(index)
	return _ok()


func _has_contact(first_id: String, second_id: String) -> bool:
	for contact in _contacts:
		if (contact["a"] == first_id and contact["b"] == second_id) or (contact["a"] == second_id and contact["b"] == first_id):
			return true
	return false


func _rebound_separation(first_id: String, second_id: String) -> float:
	var extra_separation := 0.0
	for rebound in _rebound_contacts:
		if not ((rebound["a"] == first_id and rebound["b"] == second_id) or (rebound["a"] == second_id and rebound["b"] == first_id)):
			continue
		var duration := float(rebound["duration_s"])
		var remaining := clampf(1.0 - float(rebound["elapsed_s"]) / duration, 0.0, 1.0)
		extra_separation = maxf(extra_separation, float(rebound["displacement_m"]) * remaining * remaining)
	return extra_separation
## Solve every participant and contact edge as one group. Mobility is inverse mass: zero stays fixed.
func solve(iterations: int = DEFAULT_ITERATIONS, tolerance_m: float = DEFAULT_TOLERANCE_M) -> Dictionary:
	if iterations < 1:
		return _fail_result("iterations must be at least one")
	if not is_finite(tolerance_m) or tolerance_m < 0.0:
		return _fail_result("tolerance must be finite and non-negative")
	var positions := {}
	for participant_id in _participants.keys():
		var participant: Dictionary = _participants[participant_id]
		var wanted: Variant = (participant["goal"] as Callable).call()
		if not (wanted is Vector3) or not _finite_vector(wanted):
			return _fail_result("participant '%s' returned an invalid world position" % participant_id)
		positions[participant_id] = wanted
	var completed_iterations := 0
	var maximum_violation := 0.0
	for iteration in range(iterations):
		maximum_violation = 0.0
		for contact in _contacts:
			var a_id := String(contact["a"])
			var b_id := String(contact["b"])
			var a: Vector3 = positions[a_id]
			var b: Vector3 = positions[b_id]
			var delta := b - a
			var distance := delta.length()
			var a_data: Dictionary = _participants[a_id]
			var b_data: Dictionary = _participants[b_id]
			var minimum := float(contact["minimum_separation_m"])
			if minimum < 0.0:
				minimum = float(a_data["radius_m"]) + float(b_data["radius_m"])
			minimum += _rebound_separation(a_id, b_id)
			var violation := minimum - distance
			maximum_violation = maxf(maximum_violation, violation)
			if violation <= tolerance_m:
				continue
			var mobility_a := float(a_data["mobility"])
			var mobility_b := float(b_data["mobility"])
			var total_mobility := mobility_a + mobility_b
			if total_mobility <= 0.0:
				continue
			var normal := delta / distance if distance > 1e-8 else Vector3.RIGHT
			var correction := normal * violation
			positions[a_id] = a - correction * (mobility_a / total_mobility)
			positions[b_id] = b + correction * (mobility_b / total_mobility)
		completed_iterations = iteration + 1
		if maximum_violation <= tolerance_m:
			break
	var contact_results: Array[Dictionary] = []
	maximum_violation = 0.0
	for contact in _contacts:
		var a_id := String(contact["a"])
		var b_id := String(contact["b"])
		var minimum := float(contact["minimum_separation_m"])
		if minimum < 0.0:
			minimum = float(_participants[a_id]["radius_m"]) + float(_participants[b_id]["radius_m"])
		minimum += _rebound_separation(a_id, b_id)
		var actual := (positions[b_id] as Vector3).distance_to(positions[a_id] as Vector3)
		var violation := maxf(0.0, minimum - actual)
		maximum_violation = maxf(maximum_violation, violation)
		contact_results.append({"a": a_id, "b": b_id, "minimum_separation_m": minimum, "actual_separation_m": actual, "penetration_m": violation})
	return {"ok": true, "positions": positions, "contacts": contact_results, "iterations": completed_iterations, "maximum_penetration_m": maximum_violation, "converged": maximum_violation <= tolerance_m}

func _target_position(participant_id: String) -> Variant:
	var result := solve()
	if not bool(result.get("ok", false)):
		return null
	return (result["positions"] as Dictionary).get(participant_id)

func _finite_vector(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)

func _ok() -> Dictionary:
	return {"ok": true, "reason": ""}

func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}

func _fail_result(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "positions": {}, "contacts": [], "converged": false}
