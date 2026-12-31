class_name CompanionAffectionService
extends RefCounted
## Defines player-initiated affection options and their romance-state exclusions.
const PREFIX := "affection:"
const OPTIONS := [{
	"id": "affection:kiss",
	"companion_id": "wren_talbot",
	"label": "Can I kiss you?",
	"reply": "I thought you’d never ask.",
	"interaction": "kiss",
	"blocked_romance_states": ["ended_mismatch", "intimacy_mismatch"]
}]

static func choices_for(simulation: WorldSimulation, companion_id: String, actor_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if simulation == null or actor_id != "player" or simulation.is_in_combat:
		return out
	var canonical := companion_id.trim_prefix("companion_")
	var relationships := CompanionCampaignRuntimeStore.relationship_state_for(simulation)
	var romance := "" if relationships == null else String(relationships.snapshot(canonical).get("romance_state", ""))
	for option in OPTIONS:
		if option.companion_id == canonical and not romance in option.blocked_romance_states:
			out.append({"id": option.id, "label": option.label, "companion_id": companion_id, "ends_conversation": true, "available": true})
	return out

static func option(choice_id: String) -> Dictionary:
	for entry in OPTIONS:
		if entry.id == choice_id:
			return entry
	return {}
