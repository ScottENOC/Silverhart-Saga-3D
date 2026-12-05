class_name MirabelCharacterArcState
extends RefCounted
## Persistent scholarship/restraint and rootedness development for Mirabel Quill.

const META_KEY := "mirabel_character_arc_state"
var restraint: int = -20
var rootedness: int = -25
var known_event_keys: Array[String] = []
var dialogue_choice_keys: Array[String] = []
var history: Array[Dictionary] = []


static func state_for(simulation: WorldSimulation) -> MirabelCharacterArcState:
	if simulation == null:
		return null
	if simulation.has_meta(META_KEY):
		var existing: Variant = simulation.get_meta(META_KEY)
		if existing is MirabelCharacterArcState:
			return existing
	var state := MirabelCharacterArcState.new()
	simulation.set_meta(META_KEY, state)
	return state


func apply_change(key: String, delta: Dictionary, reason: String, world_seconds: float) -> Dictionary:
	if key.is_empty():
		return {"ok":false,"reason":"missing_event_key"}
	if known_event_keys.has(key):
		return {"ok":true,"changed":false,"state":snapshot()}
	known_event_keys.append(key)
	if known_event_keys.size() > 100:
		known_event_keys = known_event_keys.slice(known_event_keys.size() - 100)
	restraint = clampi(restraint + int(delta.get("restraint", 0)), -100, 100)
	rootedness = clampi(rootedness + int(delta.get("rootedness", 0)), -100, 100)
	history.append({
		"key":key,
		"reason":reason if not reason.is_empty() else key,
		"world_seconds":world_seconds,
		"restraint":restraint,
		"rootedness":rootedness
	})
	if history.size() > 80:
		history.pop_front()
	return {"ok":true,"changed":true,"state":snapshot()}


func apply_dialogue_choice(key: String, delta: Dictionary, world_seconds: float) -> Dictionary:
	if dialogue_choice_keys.has(key):
		return {"ok":true,"changed":false,"state":snapshot()}
	var result := apply_change("dialogue:" + key, delta, "Mirabel conversation: " + key, world_seconds)
	if bool(result.get("ok", false)):
		dialogue_choice_keys.append(key)
	return result


func arc_state() -> Dictionary:
	var scholarship := "curious_scholar"
	if restraint <= -45:
		scholarship = "unfettered_scholar"
	elif restraint >= 45:
		scholarship = "cautious_scholar"
	elif restraint >= 15:
		scholarship = "responsible_scholar"
	var attachment := "itinerant"
	if rootedness >= 35:
		attachment = "rooted"
	elif rootedness >= 5:
		attachment = "choosing_to_stay"
	elif rootedness <= -45:
		attachment = "flight_bound"
	return {"restraint":restraint,"rootedness":rootedness,"scholarship":scholarship,"attachment":attachment}


func snapshot() -> Dictionary:
	return {
		"restraint":restraint,
		"rootedness":rootedness,
		"scholarship":arc_state().scholarship,
		"attachment":arc_state().attachment,
		"known_event_keys":known_event_keys.duplicate(),
		"dialogue_choice_keys":dialogue_choice_keys.duplicate(),
		"history":history.duplicate(true)
	}
