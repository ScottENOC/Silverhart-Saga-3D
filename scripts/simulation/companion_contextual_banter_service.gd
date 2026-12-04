class_name CompanionContextualBanterService
extends RefCounted
## Companion-wide opinion topics and contextual dialogue helpers.
## Authored lines live in CompanionContextualBanterContent; relationship rules
## remain owned by CompanionBondState.

const CONTENT := preload("res://scripts/simulation/companion_contextual_banter_content.gd")
const CAMP_DIALOGUE_SERVICE := preload("res://scripts/simulation/camp_companion_dialogue_service.gd")
const OPINION_FAMILIARITY_THRESHOLD := 18.0


static func opinion_choices(simulation: WorldSimulation, speaker_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if simulation == null or speaker_id.is_empty() or simulation.companion_bonds == null:
		return result
	var speaker := simulation.get_character(speaker_id)
	if speaker == null:
		return result
	var speaker_name := String(speaker.display_name)
	var authored_opinions: Dictionary = CONTENT.OPINIONS.get(speaker_name, {})
	if authored_opinions.is_empty():
		return result
	for other_id_value in simulation.get_party_member_ids():
		var other_id := String(other_id_value)
		if other_id == speaker_id:
			continue
		var other := simulation.get_character(other_id)
		if other == null:
			continue
		var other_name := String(other.display_name)
		if not authored_opinions.has(other_name):
			continue
		var bond := simulation.companion_bonds.snapshot(speaker_id, other_id)
		if float(bond.get("familiarity", 0.0)) < OPINION_FAMILIARITY_THRESHOLD:
			continue
		result.append({
			"id": "companion_opinion:" + other_id,
			"label": "What do you make of %s?" % other_name,
			"companion_id": speaker_id,
			"other_id": other_id
		})
	return result


static func resolve_opinion(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null or simulation.companion_bonds == null:
		return {"handled": true, "ok": false, "reason": "missing_simulation"}
	var speaker_id := String(choice.get("companion_id", ""))
	var other_id := String(choice.get("other_id", ""))
	if speaker_id.is_empty() or other_id.is_empty() or speaker_id == other_id:
		return {"handled": true, "ok": false, "reason": "invalid_pair"}
	if not simulation.is_party_member(speaker_id) or not simulation.is_party_member(other_id):
		return {"handled": true, "ok": false, "reason": "companions_not_in_party"}
	var speaker := simulation.get_character(speaker_id)
	var other := simulation.get_character(other_id)
	if speaker == null or other == null:
		return {"handled": true, "ok": false, "reason": "missing_companion"}
	var bond := simulation.companion_bonds.snapshot(speaker_id, other_id)
	if float(bond.get("familiarity", 0.0)) < OPINION_FAMILIARITY_THRESHOLD:
		return {"handled": true, "ok": false, "reason": "insufficient_pair_familiarity"}
	var speaker_opinions: Dictionary = CONTENT.OPINIONS.get(String(speaker.display_name), {})
	var line := String(speaker_opinions.get(String(other.display_name), ""))
	if line.is_empty():
		return {"handled": true, "ok": false, "reason": "missing_authored_opinion"}
	return {
		"handled": true,
		"ok": true,
		"dialogue": {
			"speaker": String(speaker.display_name),
			"text": line,
			"choices": [{"id": "continue", "label": "Continue.", "text": ""}]
		}
	}
