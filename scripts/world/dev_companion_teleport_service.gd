extends RefCounted
## Resolves developer teleport targets without coupling the UI to NPC spawn IDs.
## The campaign profile ID and the runtime CharacterState ID are not always the
## same value; display-name matching is the final fallback.

const COMPANION_LOOKUPS := {
	"dagna": {
		"display_name": "Dagna",
		"ids": ["dagna", "companion_dagna"],
		"names": ["dagna"]
	},
	"reyna": {
		"display_name": "Reyna",
		"ids": ["reyna_fletcher", "companion_reyna_fletcher"],
		"names": ["reyna", "reyna fletcher"]
	},
	"mirabel": {
		"display_name": "Mirabel",
		"ids": ["mirabel_quill", "companion_mirabel_quill"],
		"names": ["mirabel", "mirabel quill"]
	},
	"aldric": {
		"display_name": "Aldric",
		"ids": ["ser_aldric_thorne", "companion_ser_aldric_thorne", "aldric"],
		"names": ["aldric", "ser aldric", "ser aldric thorne"]
	}
}


static func companion_display_name(companion_key: String) -> String:
	var lookup: Dictionary = COMPANION_LOOKUPS.get(companion_key, {})
	return String(lookup.get("display_name", companion_key.capitalize()))


static func find_companion(simulation: Object, companion_key: String) -> CharacterState:
	if simulation == null or not simulation.has_method("get_character"):
		return null
	var lookup: Dictionary = COMPANION_LOOKUPS.get(companion_key, {})
	if lookup.is_empty():
		return null

	for candidate_id in lookup.get("ids", []):
		var candidate: Variant = simulation.call("get_character", String(candidate_id))
		if candidate is CharacterState:
			return candidate

	var characters: Variant = simulation.get("characters")
	if not characters is Dictionary:
		return null
	var wanted_ids: Dictionary = {}
	for candidate_id in lookup.get("ids", []):
		wanted_ids[String(candidate_id)] = true
	var wanted_names: Array[String] = []
	for candidate_name in lookup.get("names", []):
		wanted_names.append(_normalise_name(String(candidate_name)))

	for value in characters.values():
		if not value is CharacterState:
			continue
		var state := value as CharacterState
		if wanted_ids.has(state.id):
			return state
		var actual_name := _normalise_name(state.display_name)
		if wanted_names.has(actual_name):
			return state
		# Dagna's authored display name may include a family name or title.
		if companion_key == "dagna" and actual_name.begins_with("dagna "):
			return state
	return null


static func _normalise_name(value: String) -> String:
	return value.strip_edges().to_lower().replace(".", "")
