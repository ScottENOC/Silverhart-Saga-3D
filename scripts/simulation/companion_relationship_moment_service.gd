class_name CompanionRelationshipMomentService
extends RefCounted
## Selects authored one-to-one relationship moments for the six core companions.
## Relationship bands and cooldowns mirror the source companionConversationMemory topic.

const MOMENT_CONTENT = preload("res://scripts/simulation/companion_relationship_moment_content.gd")
const COMPANION_CAMPAIGN_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

const TOPIC_ID := "companion_relationship_moment"
const MOMENT_COOLDOWN_SECONDS := 12.0 * 3600.0
const CLOSE_MOMENT_COOLDOWN_SECONDS := 8.0 * 3600.0
const COMPANION_NAMES := {
	"wren_talbot": "Wren Talbot",
	"ser_aldric_thorne": "Ser Aldric Thorne",
	"mirabel_quill": "Mirabel Quill",
	"fenn_oakheart": "Fenn Oakheart",
	"reyna_fletcher": "Reyna Fletcher",
	"brother_alden": "Brother Alden"
}


static func choice_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if simulation == null or not _is_party_companion(simulation, companion_id):
		return {}
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	if relationships == null or not relationships.has_profile(companion_id):
		return {}
	var band := relationship_band(relationships, companion_id)
	var state := relationships.snapshot(companion_id)
	var last_at := float(state.get("relationship_moment_last_at", -1.0))
	var cooldown := cooldown_seconds_for_band(band)
	if last_at >= 0.0 and simulation.clock.world_seconds - last_at < cooldown:
		return {}
	return {
		"id": TOPIC_ID,
		"companion_id": companion_id,
		"label": topic_label(companion_id, band)
	}


static func resolve_moment(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if simulation == null or not _is_party_companion(simulation, companion_id):
		return {"ok": false, "reason": "companion_not_in_party"}
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	if relationships == null or not relationships.has_profile(companion_id):
		return {"ok": false, "reason": "unknown_companion"}
	var band := relationship_band(relationships, companion_id)
	var state := relationships.snapshot(companion_id)
	var world_seconds := simulation.clock.world_seconds
	var last_at := float(state.get("relationship_moment_last_at", -1.0))
	if last_at >= 0.0 and world_seconds - last_at < cooldown_seconds_for_band(band):
		return {"ok": false, "reason": "moment_on_cooldown"}
	var use_index := int(state.get("relationship_moment_uses", 0))
	var camp_context := camp_context_for_companion(simulation, companion_id)
	var moment := choose_moment(relationships, companion_id, use_index, camp_context)
	if moment.is_empty():
		return {"ok": false, "reason": "no_authored_moment"}
	var recorded := relationships.record_relationship_moment(companion_id, world_seconds)
	if not bool(recorded.get("ok", false)):
		return recorded
	moment["ok"] = true
	moment["uses"] = int(recorded.get("uses", use_index + 1))
	return moment


static func relationship_band(relationships: CompanionRelationshipState, companion_id: String) -> String:
	if relationships == null or not relationships.has_profile(companion_id):
		return "early"
	var state := relationships.snapshot(companion_id)
	var agreement: Dictionary = state.get("agreement", {})
	var agreement_state := String(agreement.get("state", "none"))
	var romance_state := String(state.get("romance_state", ""))
	if romance_state == "strained" or agreement_state == "strained":
		return "strained"
	if agreement_state == "committed":
		return "committed"
	if agreement_state == "dating":
		return "romantic"
	var interpretation := relationships.interpret_relationship(companion_id)
	var mode := String(interpretation.get("mode", "early"))
	if mode in ["casual_hookup", "friends_with_benefits"]:
		return "casual"
	if mode in ["asexual_romance", "love_desire_conflict", "romantic", "romantic_low_desire"]:
		return "romantic"
	if mode == "close_friend" or float(interpretation.get("friendship", 0.0)) >= 55.0:
		return "friend"
	if mode in ["restrained_attraction", "attracted"]:
		return "attracted"
	return "early"


static func cooldown_seconds_for_band(band: String) -> float:
	if band in ["committed", "romantic", "casual", "strained"]:
		return CLOSE_MOMENT_COOLDOWN_SECONDS
	return MOMENT_COOLDOWN_SECONDS


static func topic_label(companion_id: String, band: String = "") -> String:
	var display_name := String(COMPANION_NAMES.get(companion_id, companion_id))
	var parts := display_name.split(" ", false)
	var first_name := parts[1] if parts.size() > 1 and parts[0] == "Ser" else (parts[0] if not parts.is_empty() else "them")
	var selected_band := band
	if selected_band.is_empty():
		selected_band = "early"
	match selected_band:
		"strained":
			return "Talk with %s about the distance between you." % first_name
		"committed", "romantic", "casual":
			return "Spend a quiet moment with %s." % first_name
		"attracted":
			return "See what %s is smiling about." % first_name
		_:
			return "Sit with %s for a while." % first_name


static func choose_moment(
	relationships: CompanionRelationshipState,
	companion_id: String,
	use_index: int,
	camp_context: Dictionary = {}
) -> Dictionary:
	var display_name := String(COMPANION_NAMES.get(companion_id, ""))
	if display_name.is_empty() or relationships == null:
		return {}
	var band := relationship_band(relationships, companion_id)
	var authored: Dictionary = MOMENT_CONTENT.POOLS.get(display_name, {})
	if authored.is_empty():
		return {}
	var pool: Array = []
	if bool(camp_context.get("active", false)):
		if bool(camp_context.get("on_guard", false)):
			pool = authored.get("campWatch", [])
		if pool.is_empty() and bool(camp_context.get("cold", false)):
			pool = authored.get("campCold", [])
		if pool.is_empty() and band == "committed":
			pool = authored.get("campCommitted", [])
		if pool.is_empty() and band in ["romantic", "casual", "attracted"]:
			pool = authored.get("campRomantic", [])
		if pool.is_empty() and band != "early":
			pool = authored.get("campFriend", [])
	if pool.is_empty():
		pool = authored.get(band, [])
	if pool.is_empty():
		var fallback_band := "attracted" if band == "casual" else ("romantic" if band == "committed" else "friend")
		pool = authored.get(fallback_band, [])
	if pool.is_empty():
		pool = authored.get("early", [])
	if pool.is_empty():
		return {}
	var index := posmod(maxi(0, use_index), pool.size())
	return {
		"companion_id": companion_id,
		"companion": display_name,
		"band": band,
		"text": String(pool[index]),
		"variant_index": index,
		"camp_context": camp_context.duplicate(true)
	}


static func camp_context_for_companion(simulation: WorldSimulation, companion_id: String) -> Dictionary:
	if simulation == null or simulation.camp_simulation == null:
		return {}
	var camp := simulation.camp_simulation
	if not ["evening", "night", "morning"].has(String(camp.phase)):
		return {}
	var assignment: Dictionary = camp.assignments.get(companion_id, {})
	if assignment.is_empty():
		for member_id_value in camp.party_ids:
			var member_id := String(member_id_value)
			if _canonical_companion_id(member_id) == companion_id:
				assignment = camp.assignments.get(member_id, {})
				break
	var temperature := float(camp.environment.get("night_temperature_c", camp.environment.get("temperature_c", 15.0)))
	return {
		"active": true,
		"on_guard": String(assignment.get("activity", "")) == "watch",
		"temperature": temperature,
		"cold": temperature <= 5.0
	}


static func _is_party_companion(simulation: WorldSimulation, companion_id: String) -> bool:
	for member_id_value in simulation.get_party_member_ids():
		if _canonical_companion_id(String(member_id_value)) == companion_id:
			return true
	return false


static func _canonical_companion_id(character_id: String) -> String:
	return String(COMPANION_CAMPAIGN_CONTENT.CANONICAL_IDS.get(character_id, character_id.trim_prefix("companion_")))
