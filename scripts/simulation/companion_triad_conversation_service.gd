class_name CompanionTriadConversationService
extends RefCounted
## Offers opt-in three-person discussions between active party companions.
## Pair familiarity and any earned friendship change use WorldSimulation.companion_bonds.

const CONTENT := preload("res://scripts/simulation/companion_triad_conversation_content.gd")
const CONTEXTUAL_BANTER := preload("res://scripts/simulation/companion_contextual_banter_service.gd")
const BEHAVIOUR_DIALOGUE := preload("res://scripts/simulation/companion_behaviour_dialogue_service.gd")
const PARTY_REACTIONS := preload("res://scripts/simulation/companion_party_reaction_service.gd")
const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const META_KEY := "companion_triad_conversation_state"
const MINUTE := 60.0
const HOUR := 3600.0
const OFFER_COOLDOWN := 6.0 * HOUR
const PENDING_TTL := 2.0 * HOUR
const PARTY_MOVE_SETTLE_SECONDS := 30.0
const MAX_HISTORY := 60


static func state_for(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {}
	if simulation.has_meta(META_KEY):
		var existing: Variant = simulation.get_meta(META_KEY)
		if existing is Dictionary:
			return existing
	var state := {
		"pending": {},
		"last_offer_at": -999999.0,
		"last_minute": -1,
		"last_camp_at": -1.0,
		"seen": {},
		"history": []
	}
	simulation.set_meta(META_KEY, state)
	return state


static func to_dict(simulation: WorldSimulation) -> Dictionary:
	return state_for(simulation).duplicate(true)


static func restore(simulation: WorldSimulation, saved: Dictionary) -> bool:
	if simulation == null:
		return false
	var restored := {
		"pending": {},
		"last_offer_at": -999999.0,
		"last_minute": -1,
		"last_camp_at": -1.0,
		"seen": {},
		"history": []
	}
	for key in restored:
		if saved.has(key):
			restored[key] = saved[key].duplicate(true) if saved[key] is Dictionary or saved[key] is Array else saved[key]
	if not restored.pending is Dictionary or not restored.seen is Dictionary or not restored.history is Array:
		return false
	while restored.history.size() > MAX_HISTORY:
		restored.history.pop_front()
	simulation.set_meta(META_KEY, restored)
	return true


static func pair_familiarity(simulation: WorldSimulation, first_id: String, second_id: String) -> float:
	if simulation == null or simulation.companion_bonds == null:
		return 0.0
	var first := simulation.companion_bonds.snapshot(first_id, second_id)
	var second := simulation.companion_bonds.snapshot(second_id, first_id)
	return (float(first.get("familiarity", 0.0)) + float(second.get("familiarity", 0.0))) * 0.5


static func pair_warmth(simulation: WorldSimulation, first_id: String, second_id: String) -> float:
	if simulation == null or simulation.companion_bonds == null:
		return 0.0
	var first := simulation.companion_bonds.snapshot(first_id, second_id)
	var second := simulation.companion_bonds.snapshot(second_id, first_id)
	var friendship := (float(first.get("friendship", 30.0)) + float(second.get("friendship", 30.0))) * 0.5
	return friendship - 30.0


static func _party_is_idle(simulation: WorldSimulation, now: float) -> bool:
	if simulation == null or simulation.is_in_combat:
		return false
	var banter_state := CONTEXTUAL_BANTER.state_for(simulation)
	return now - float(banter_state.get("last_party_move_at", -999999.0)) >= PARTY_MOVE_SETTLE_SECONDS


static func _camp_is_active(simulation: WorldSimulation) -> bool:
	return simulation != null and simulation.camp_simulation != null and simulation.camp_simulation.phase not in ["inactive", "resolved"]


static func _scene_ready(simulation: WorldSimulation, scene: Dictionary) -> bool:
	if simulation == null or simulation.is_in_combat or simulation.get_character(simulation.player_character_id) == null:
		return false
	var members := CONTEXTUAL_BANTER.party_companions(simulation)
	var first_id := String(scene.get("a", ""))
	var second_id := String(scene.get("b", ""))
	if not members.has(first_id) or not members.has(second_id):
		return false
	if pair_familiarity(simulation, first_id, second_id) < float(scene.get("min_familiarity", 12.0)):
		return false
	return _camp_is_active(simulation) or _party_is_idle(simulation, simulation.clock.world_seconds)


static func pending(simulation: WorldSimulation) -> Dictionary:
	var state := state_for(simulation)
	var pending_data: Dictionary = state.get("pending", {})
	if pending_data.is_empty():
		return {}
	if simulation.clock.world_seconds - float(pending_data.get("offered_at", -999999.0)) > PENDING_TTL:
		state["pending"] = {}
		simulation.set_meta(META_KEY, state)
		return {}
	var scene := CONTENT.scene_for(String(pending_data.get("scene_id", "")))
	if scene.is_empty():
		state["pending"] = {}
		simulation.set_meta(META_KEY, state)
		return {}
	if not _scene_ready(simulation, scene):
		return {}
	var seen: Dictionary = state.get("seen", {})
	if bool(seen.get(String(scene.id), false)):
		state["pending"] = {}
		simulation.set_meta(META_KEY, state)
		return {}
	return {"scene": scene, "offered_at": float(pending_data.offered_at), "from_camp": bool(pending_data.get("from_camp", false))}


static func eligible_scenes(simulation: WorldSimulation) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if simulation == null:
		return result
	var state := state_for(simulation)
	var seen: Dictionary = state.get("seen", {})
	for scene_value in CONTENT.SCENES:
		var scene: Dictionary = scene_value
		if bool(seen.get(String(scene.id), false)) or not _scene_ready(simulation, scene):
			continue
		result.append(scene.duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_familiarity := pair_familiarity(simulation, String(a.a), String(a.b))
		var b_familiarity := pair_familiarity(simulation, String(b.a), String(b.b))
		if not is_equal_approx(a_familiarity, b_familiarity):
			return a_familiarity > b_familiarity
		return String(a.id) < String(b.id)
	)
	return result


static func offer(simulation: WorldSimulation, force: bool = false, from_camp: bool = false) -> Dictionary:
	if simulation == null or simulation.is_in_combat:
		return {}
	var existing := pending(simulation)
	if not existing.is_empty():
		return existing
	var state := state_for(simulation)
	var now := simulation.clock.world_seconds
	if not force and now - float(state.get("last_offer_at", -999999.0)) < OFFER_COOLDOWN:
		return {}
	var scenes := eligible_scenes(simulation)
	if scenes.is_empty():
		return {}
	var scene: Dictionary = scenes[0]
	state["pending"] = {
		"scene_id": String(scene.id),
		"a": String(scene.a),
		"b": String(scene.b),
		"offered_at": now,
		"from_camp": from_camp
	}
	state["last_offer_at"] = now
	simulation.set_meta(META_KEY, state)
	return {
		"offered": true,
		"scene_id": String(scene.id),
		"a": String(scene.a),
		"b": String(scene.b),
		"message": "%s and %s have drifted into a discussion. You can join them while the party is stopped." % [_first_name(String(scene.a_name)), _first_name(String(scene.b_name))]
	}


static func tick(simulation: WorldSimulation, world_seconds: float, force: bool = false) -> Dictionary:
	if simulation == null:
		return {}
	var state := state_for(simulation)
	var minute_index := int(floor(world_seconds / MINUTE))
	if not force and minute_index == int(state.get("last_minute", -1)):
		return {}
	state["last_minute"] = minute_index
	simulation.set_meta(META_KEY, state)
	if not pending(simulation).is_empty() or simulation.is_in_combat:
		return {}
	if not _camp_is_active(simulation) and not _party_is_idle(simulation, world_seconds):
		return {}
	if not force and int(floor(world_seconds / HOUR)) == int(floor((world_seconds - MINUTE) / HOUR)):
		return {}
	return offer(simulation, force, _camp_is_active(simulation))


static func on_camp_started(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {}
	var state := state_for(simulation)
	var started_at := float(simulation.camp_simulation.site.get("started_at", simulation.clock.world_seconds))
	if is_equal_approx(started_at, float(state.get("last_camp_at", -1.0))):
		return {}
	state["last_camp_at"] = started_at
	simulation.set_meta(META_KEY, state)
	return offer(simulation, true, true)


static func choices_for_companion(simulation: WorldSimulation, companion_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var current := pending(simulation)
	if current.is_empty():
		return result
	var scene: Dictionary = current.scene
	var id := CONTEXTUAL_BANTER.canonical_id(companion_id)
	if id not in [String(scene.a), String(scene.b)]:
		return result
	result.append({
		"id": "companion_triad:join",
		"companion_id": id,
		"scene_id": String(scene.id),
		"label": "Join %s and %s's discussion." % [String(scene.a_name), String(scene.b_name)],
		"priority": 70
	})
	return result


static func is_triad_choice(choice_id: String) -> bool:
	return choice_id.begins_with("companion_triad:")


static func resolve_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null:
		return {"handled": true, "ok": false, "reason": "missing_simulation"}
	var choice_id := String(choice.get("id", ""))
	if not is_triad_choice(choice_id):
		return {"handled": false}
	var current := pending(simulation)
	if current.is_empty():
		return {"handled": true, "ok": false, "reason": "discussion_expired"}
	var scene: Dictionary = current.scene
	if choice_id == "companion_triad:join":
		var participant_id := CONTEXTUAL_BANTER.canonical_id(String(choice.get("companion_id", "")))
		if participant_id not in [String(scene.a), String(scene.b)]:
			return {"handled": true, "ok": false, "reason": "not_a_discussion_participant"}
		var base_options: Array[Dictionary] = [
			{"id":"companion_triad:%s:a" % String(scene.id),"label":String(scene.option_a)},
			{"id":"companion_triad:%s:b" % String(scene.id),"label":String(scene.option_b)},
			{"id":"companion_triad:%s:mediate" % String(scene.id),"label":String(scene.option_mediate)},
			{"id":"companion_triad:%s:leave" % String(scene.id),"label":"Keep going. I want to hear where this ends."}
		]
		var variants: Array[Dictionary] = [
			{"id":"companion_triad:%s:take_over" % String(scene.id),"label":"“Enough. We are doing it my way.”","min_behaviour":{"hierarchical":3.0},"tags":["hierarchical","centralising"]},
			{"id":"companion_triad:%s:delegate" % String(scene.id),"label":"“You two can work this out without me.”","min_behaviour":{"delegates_judgement":3.0},"tags":["delegates_judgement","open_to_dissent"]}
		]
		var options := BEHAVIOUR_DIALOGUE.shape_player_options(simulation, base_options, variants, 1)
		var opening_a := _sentence_start(String(scene.opening_a))
		var opening_b := _sentence_start(String(scene.opening_b))
		var opening_text := "%s: “%s.”\n\n%s: “%s.”" % [_first_name(String(scene.a_name)), opening_a, _first_name(String(scene.b_name)), opening_b]
		var warmth := pair_warmth(simulation, String(scene.a), String(scene.b))
		if warmth >= 25.0:
			opening_text += "\n\nThe disagreement has the ease of people who know they can disagree safely."
		elif warmth <= -10.0:
			opening_text += "\n\nNeither sounds entirely relaxed; this subject has history between them."
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": _first_name(String(scene.a_name)) + " & " + _first_name(String(scene.b_name)),
				"text": opening_text,
				"choices": options
			}
		}
	var prefix := "companion_triad:%s:" % String(scene.id)
	if not choice_id.begins_with(prefix):
		return {"handled": true, "ok": false, "reason": "discussion_choice_mismatch"}
	var outcome_id := choice_id.trim_prefix(prefix)
	if outcome_id not in ["a", "b", "mediate", "leave", "take_over", "delegate"]:
		return {"handled": true, "ok": false, "reason": "unknown_discussion_choice"}
	var text := _outcome_text(scene, outcome_id)
	var choice_tags: Array = []
	match outcome_id:
		"a":
			choice_tags = Array(scene.get("tags_a", [])).duplicate()
		"b":
			choice_tags = Array(scene.get("tags_b", [])).duplicate()
		"mediate":
			choice_tags = ["mediating", "pluralism", "proportionality"]
		"leave":
			choice_tags = ["open_to_dissent", "delegates_judgement"]
		"take_over":
			choice_tags = ["hierarchical", "centralising"]
		"delegate":
			choice_tags = ["delegates_judgement", "open_to_dissent"]
	var pair_delta := -1.0 if outcome_id == "take_over" else (1.0 if outcome_id in ["mediate", "leave", "delegate"] else 0.0)
	var evidence_tags: Dictionary = {}
	for tag_value in choice_tags:
		evidence_tags[String(tag_value)] = 1.0
	if not evidence_tags.is_empty():
		RUNTIME_STORE.record_player_choice(
			simulation,
			"triad:%s:%s" % [String(scene.id), outcome_id],
			"triad_conversation",
			"%s:%s" % [String(scene.id), outcome_id],
			evidence_tags,
			{"scene_id":String(scene.id),"participants":[String(scene.a),String(scene.b)]},
			PARTY_REACTIONS.verified_witness_ids(simulation)
		)
	if pair_delta > 0.0:
		var event_key := "triad:%s:%s" % [String(scene.id), outcome_id]
		simulation.companion_bonds.record_interaction(String(scene.a), String(scene.b), "triad_conversation", {"friendship": pair_delta}, event_key + ":a_to_b")
		simulation.companion_bonds.record_interaction(String(scene.b), String(scene.a), "triad_conversation", {"friendship": pair_delta}, event_key + ":b_to_a")
	var state := state_for(simulation)
	var seen: Dictionary = state.get("seen", {})
	seen[String(scene.id)] = true
	state["seen"] = seen
	state["pending"] = {}
	var history: Array = state.get("history", [])
	history.append({"scene_id":String(scene.id),"choice_id":outcome_id,"at":simulation.clock.world_seconds,"a":String(scene.a),"b":String(scene.b),"pair_delta":pair_delta,"tags":choice_tags})
	while history.size() > MAX_HISTORY:
		history.pop_front()
	state["history"] = history
	simulation.set_meta(META_KEY, state)
	return {
		"handled": true,
		"ok": true,
		"dialogue": {
			"speaker": String(scene.a_name) + " & " + String(scene.b_name),
			"text": text,
			"choices": [{"id":"continue","label":"Continue.","text":""}]
		}
	}


static func _first_name(full_name: String) -> String:
	var normalized := full_name.trim_prefix("Ser ")
	var parts := normalized.split(" ", false)
	return String(parts[0]) if not parts.is_empty() else full_name


static func _sentence_start(value: String) -> String:
	var trimmed := value.strip_edges()
	if trimmed.is_empty():
		return trimmed
	return trimmed.left(1).to_upper() + trimmed.substr(1)


static func _outcome_text(scene: Dictionary, outcome_id: String) -> String:
	if outcome_id == "take_over":
		return "You cut across them and make the decision yourself. Both companions fall quiet; neither looks persuaded."
	if outcome_id == "delegate":
		return "You leave the decision with the two of them. They exchange a look and continue working toward an answer together."
	if outcome_id == "mediate":
		return "%s and %s both pause. Neither looks wholly converted, but the argument has moved somewhere more useful." % [String(scene.a_name), String(scene.b_name)]
	if outcome_id == "leave":
		return "%s glances at %s, then continues. The discussion carries on without requiring you to become its referee." % [String(scene.a_name), _first_name(String(scene.b_name))]
	var chosen := String(scene.a_name) if outcome_id == "a" else String(scene.b_name)
	var other := String(scene.b_name) if outcome_id == "a" else String(scene.a_name)
	return "%s nods at your answer. %s does not concede the point, but answers it rather than dismissing it." % [chosen, other]
