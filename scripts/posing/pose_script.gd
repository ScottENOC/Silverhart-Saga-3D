extends RefCounted
## A pose script is a timeline of steps for one character, written as plain data (a Dictionary, or JSON):
##   {"name": "greet", "duration": 3.0, "steps": [
##       {"at": 0.0, "do": "look_at", "target": "stage.door"},
##       {"at": 0.5, "do": "reach", "side": "right", "target": "stage.door", "touch": ["head"]},
##       {"at": 2.0, "do": "stop_reach", "side": "right"}]}
## `at` is seconds from the start of the script. `duration` is optional (default: the last step's time).
## validate() checks a script BEFORE it runs and says exactly what is wrong, so a mistake (a typo in a verb or an argument,
## a missing side) is reported at once instead of silently doing nothing. PoseDirector.play() calls it.
##
## Targets are: a registry name ("wren.head"), a world point [x, y, z], or (in code, not JSON) a Node3D or Callable.

## verb -> {required: [...], optional: [...]}
const VERBS := {
	"look_at": {"required": ["target"], "optional": []},
	"stop_looking": {"required": [], "optional": []},
	"lean": {"required": [], "optional": ["forward_deg", "side_deg", "twist_deg"]},
	"reach": {"required": ["side", "target"], "optional": ["offset", "hand_dir", "touch", "clamp_to_reach"]},
	"stop_reach": {"required": ["side"], "optional": []},
	"grip": {"required": ["side"], "optional": ["amount"]},
	"release_grip": {"required": ["side"], "optional": []},
	"plant_foot": {"required": ["side"], "optional": []},
	"step_foot": {"required": ["side", "target"], "optional": ["duration", "foot_forward"]},
	"release_foot": {"required": ["side"], "optional": []},
	"relax": {"required": [], "optional": []},
}
const SIDES := ["right", "left"]
## Words that mean the script is asking for legs or feet, which are not implemented yet.
const LEG_WORDS := ["leg", "walk", "run", "kick", "crouch", "kneel", "sit", "stand", "hip", "knee", "jump"]


## Returns {"ok": bool, "errors": Array[String], "warnings": Array[String]}.
## `known_targets` (optional Array): names the registry knows now, possibly none. A name outside it is a warning, not an
## error, because a target may be registered later. null skips the check.
static func validate(script: Variant, known_targets: Variant = null) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	if not (script is Dictionary):
		return {"ok": false, "errors": ["a script must be a Dictionary like {\"steps\": [...]}"], "warnings": warnings}
	var data: Dictionary = script
	for key in data:
		if not (key in ["name", "duration", "steps"]):
			errors.append("unknown script field '%s' (allowed: name, duration, steps)" % key)
	if not data.has("steps") or not (data["steps"] is Array):
		errors.append("a script needs a 'steps' list")
		return {"ok": false, "errors": errors, "warnings": warnings}
	var latest := 0.0
	var index := 0
	for step in data["steps"]:
		var where := "step %d" % index
		index += 1
		if not (step is Dictionary):
			errors.append("%s: must be a Dictionary" % where)
			continue
		var s: Dictionary = step
		if not s.has("at") or not (s["at"] is float or s["at"] is int) or float(s["at"]) < 0.0:
			errors.append("%s: 'at' must be a number of seconds, 0 or more" % where)
		else:
			latest = maxf(latest, float(s["at"]))
		if not s.has("do") or not (s["do"] is String):
			errors.append("%s: needs a 'do' verb" % where)
			continue
		var verb: String = s["do"]
		where = "step %d (%s)" % [index - 1, verb]
		if not VERBS.has(verb):
			errors.append("%s: unknown verb. %s" % [where, _unknown_verb_hint(verb)])
			continue
		var spec: Dictionary = VERBS[verb]
		for key in s:
			if key != "at" and key != "do" and not (key in spec["required"]) and not (key in spec["optional"]):
				errors.append("%s: unknown argument '%s' (allowed: %s)" % [where, key, ", ".join((spec["required"] as Array) + (spec["optional"] as Array))])
		for key in spec["required"]:
			if not s.has(key):
				errors.append("%s: missing required argument '%s'" % [where, key])
		if s.has("side") and not (str(s["side"]) in SIDES):
			errors.append("%s: side must be \"right\" or \"left\"" % where)
		if s.has("target"):
			var problem := _target_problem(s["target"], known_targets)
			if problem.begins_with("warning:"):
				warnings.append("%s: %s" % [where, problem.trim_prefix("warning:")])
			elif problem != "":
				errors.append("%s: %s" % [where, problem])
		for key in ["amount", "speed", "duration", "forward_deg", "side_deg", "twist_deg"]:
			if s.has(key) and not (s[key] is float or s[key] is int):
				errors.append("%s: '%s' must be a number" % [where, key])
		if s.has("duration") and float(s["duration"]) < 0.0:
			errors.append("%s: 'duration' cannot be negative" % where)
		if s.has("foot_forward"):
			var direction_problem := _vector_problem(s["foot_forward"], "foot_forward")
			if direction_problem != "":
				errors.append("%s: %s" % [where, direction_problem])
	if data.has("duration") and (not (data["duration"] is float or data["duration"] is int) or float(data["duration"]) < latest):
		errors.append("'duration' must be a number at least as long as the last step (%.2f s)" % latest)
	return {"ok": errors.is_empty(), "errors": errors, "warnings": warnings}


## Total length in seconds: `duration` if given, otherwise the time of the last step.
static func duration_of(script: Dictionary) -> float:
	if script.has("duration"):
		return float(script["duration"])
	var latest := 0.0
	for step in script.get("steps", []):
		latest = maxf(latest, float((step as Dictionary).get("at", 0.0)))
	return latest


## The steps in time order (steps with the same time keep their written order).
static func sorted_steps(script: Dictionary) -> Array:
	var indexed: Array = []
	var n := 0
	for step in script.get("steps", []):
		indexed.append([float((step as Dictionary)["at"]), n, step])
		n += 1
	indexed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array = []
	for entry in indexed:
		out.append(entry[2])
	return out


static func load_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}


static func _vector_problem(value: Variant, label: String) -> String:
	if value is Vector3:
		return ""
	if not (value is Array) or (value as Array).size() != 3:
		return "'%s' must be a Vector3 or three-number array" % label
	for component in value:
		if not (component is float or component is int):
			return "'%s' must contain three numbers" % label
	return ""


static func _target_problem(target: Variant, known_targets: Variant) -> String:
	if target is String:
		if (target as String).is_empty():
			return "the target name is empty"
		if known_targets is Array and not (target in known_targets):
			return "warning:target '%s' is not registered (yet)" % target
		return ""
	if target is Array:
		var point: Array = target
		if point.size() != 3:
			return "a world point must be [x, y, z]"
		for value in point:
			if not (value is float or value is int):
				return "a world point must be three numbers"
		return ""
	if target is Vector3 or target is Node3D or target is Callable:
		return ""
	return "the target must be a registry name, a world point [x, y, z], a Node3D or a Callable"


static func _unknown_verb_hint(verb: String) -> String:
	var lower := verb.to_lower()
	for word in LEG_WORDS:
		if lower.contains(word):
			return "Legs and feet are not implemented yet, so there are no leg verbs. Supported verbs: %s" % ", ".join(VERBS.keys())
	return "Supported verbs: %s" % ", ".join(VERBS.keys())
