class_name ProtagonistDevelopmentService
extends RefCounted
## Converts authored gameplay evidence into persistent protagonist tendencies and interests.
## Evidence is explicit and keyed; this service does not infer beliefs from dialogue prose.

const META_KEY := "protagonist_development_state"
const COMPANION_CAMPAIGN_CONTENT := preload("res://scripts/simulation/companion_campaign_content.gd")
const RUNTIME_STORE := preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const IDLE_TOPIC_COOLDOWN_SECONDS := 8.0 * 60.0 * 60.0


static func _canonical_companion_id(character_id: String) -> String:
	return String(COMPANION_CAMPAIGN_CONTENT.CANONICAL_IDS.get(character_id, character_id.trim_prefix("companion_")))


static func state_for(simulation: WorldSimulation) -> ProtagonistDevelopmentState:
	if simulation == null:
		return null
	if simulation.has_meta(META_KEY):
		var existing: Variant = simulation.get_meta(META_KEY)
		if existing is ProtagonistDevelopmentState:
			return existing
	var state := ProtagonistDevelopmentState.new()
	simulation.set_meta(META_KEY, state)
	return state


## Call only after a player-selected dialogue choice has actually resolved.
## evidence uses explicit authored axis names and positive weights, e.g.
## {"interests":{"arcane_magic":1.0},"tendencies":{"curiosity":0.5}}.
static func record_dialogue_choice(
	simulation: WorldSimulation,
	companion_id: String,
	topic: String,
	choice_id: String,
	evidence: Dictionary,
	event_key: String = ""
) -> Dictionary:
	if simulation == null or companion_id.strip_edges().is_empty() or choice_id.strip_edges().is_empty():
		return {"ok": false, "reason": "invalid_dialogue_evidence"}
	var state := state_for(simulation)
	if state == null:
		return {"ok": false, "reason": "missing_development_state"}
	var canonical := _canonical_companion_id(companion_id)
	var stable_key := event_key if not event_key.is_empty() else "dialogue_choice:%s:%s:%s" % [canonical, topic, choice_id]
	if state.applied_evidence_keys.has(stable_key):
		return {"ok": true, "changed": false}
	var changed := false
	var interests: Variant = evidence.get("interests", {})
	var tendencies: Variant = evidence.get("tendencies", {})
	if not interests is Dictionary or not tendencies is Dictionary:
		return {"ok": false, "reason": "invalid_evidence_shape"}
	for axis_value in interests:
		var result := state.add_evidence(String(axis_value), float(interests[axis_value]), stable_key + ":interest:" + String(axis_value), "dialogue:" + topic)
		changed = changed or bool(result.get("changed", false))
	for axis_value in tendencies:
		var result := state.add_evidence(String(axis_value), float(tendencies[axis_value]), stable_key + ":tendency:" + String(axis_value), "dialogue:" + topic)
		changed = changed or bool(result.get("changed", false))
	var shared_topic := String(evidence.get("shared_topic", topic))
	if not shared_topic.is_empty():
		var shared_result := state.add_shared_interest(canonical, shared_topic, float(evidence.get("shared_interest_weight", 1.0)), stable_key + ":shared")
		changed = changed or bool(shared_result.get("changed", false))
	# Mark the parent event too, including choices with no numeric evidence.
	state.applied_evidence_keys.append(stable_key)
	while state.applied_evidence_keys.size() > 500:
		state.applied_evidence_keys.pop_front()
	return {"ok": true, "changed": changed, "companion_id": canonical, "topic": topic}


static func record_skill_progression(simulation: WorldSimulation, class_id: String, event_key: String) -> Dictionary:
	var normalized := class_id.strip_edges().to_lower()
	var evidence := {}
	match normalized:
		"wizard", "mage", "arcane":
			evidence = {"interests": {"arcane_magic": 1.0}, "tendencies": {"curiosity": 0.15}}
		"cleric", "paladin", "divine":
			evidence = {"interests": {"divine_magic": 1.0, "faith": 0.5}, "tendencies": {"spirituality": 0.2}}
		"druid", "ranger", "nature":
			evidence = {"interests": {"nature_magic": 0.8, "wilderness": 0.5, "animals": 0.3}}
		_:
			return {"ok": false, "reason": "unmapped_class"}
	var state := state_for(simulation)
	if state == null:
		return {"ok": false, "reason": "missing_development_state"}
	var changed := false
	for axis_value in evidence.interests:
		var result := state.add_evidence(String(axis_value), float(evidence.interests[axis_value]), event_key + ":" + String(axis_value), "class_progression")
		changed = changed or bool(result.get("changed", false))
	for axis_value in evidence.tendencies:
		var result := state.add_evidence(String(axis_value), float(evidence.tendencies[axis_value]), event_key + ":" + String(axis_value), "class_progression")
		changed = changed or bool(result.get("changed", false))
	return {"ok": true, "changed": changed}


static func build_idle_exchange(simulation: WorldSimulation, companion_id: String, sequence: int) -> Dictionary:
	if simulation == null:
		return {}
	sync_class_levels(simulation)
	var development := state_for(simulation)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	if development == null or relationships == null:
		return {}
	var canonical := _canonical_companion_id(companion_id)
	var party_ids := simulation.get_party_member_ids()
	if not party_ids.has(companion_id) and not party_ids.has(canonical) and not party_ids.has("companion_" + canonical):
		return {}
	var bond := relationships.snapshot(canonical)
	if bond.is_empty():
		return {}
	if float(bond.get("familiarity", 0.0)) < 25.0 or float(bond.get("trust", 0.0)) < 25.0 or float(bond.get("friendship", 0.0)) < 30.0:
		return {}
	var candidates: Array[Dictionary] = []
	for topic in ["arcane_magic", "divine_magic", "nature_magic", "history", "wilderness", "faith", "combat", "craft", "animals", "lore", "people", "food", "weather"]:
		var global_score := development.score_for(topic)
		var shared_score := development.shared_interest_for(canonical, topic)
		var last_spoken := development.last_idle_exchange_seconds(canonical, topic)
		if last_spoken >= 0.0 and simulation.clock.world_seconds - last_spoken < IDLE_TOPIC_COOLDOWN_SECONDS:
			continue
		if global_score < 1.5 or shared_score < 1.5:
			continue
		var content := _dialogue_for(canonical, topic)
		if content.is_empty():
			continue
		candidates.append({
			"topic": topic,
			"score": global_score + shared_score,
			"content": content
		})
	if candidates.is_empty():
		return {}
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if is_equal_approx(float(a.score), float(b.score)):
			return String(a.topic) < String(b.topic)
		return float(a.score) > float(b.score)
	)
	var selected: Dictionary = candidates[posmod(sequence, candidates.size())]
	var content: Dictionary = selected.content
	var player_state := simulation.get_character(simulation.player_character_id)
	var companion_state := simulation.get_character(companion_id)
	if player_state == null or companion_state == null:
		return {}
	var player_line := String(content.get("player", "I have been thinking about that lately."))
	var companion_line := String(content.get("companion", "I had wondered when you would bring that up."))
	return {
		"kind": "protagonist_idle",
		"topic": String(selected.topic),
		"first_id": simulation.player_character_id,
		"second_id": companion_id,
		"lines": [
			{"character_id": simulation.player_character_id, "speaker": player_state.display_name, "text": player_line},
			{"character_id": companion_id, "speaker": companion_state.display_name, "text": companion_line}
		],
		"event_key": "protagonist_idle:%s:%s:%d:%d" % [canonical, String(selected.topic), int(simulation.clock.world_seconds), sequence]
	}


static func record_idle_exchange(simulation: WorldSimulation, exchange: Dictionary) -> Dictionary:
	if simulation == null or exchange.is_empty():
		return {"ok": false, "reason": "invalid_exchange"}
	var companion_id := _canonical_companion_id(String(exchange.get("second_id", "")))
	var state := state_for(simulation)
	if state == null:
		return {"ok": false, "reason": "missing_development_state"}
	var key := String(exchange.get("event_key", ""))
	var topic := String(exchange.get("topic", ""))
	if key.is_empty() or topic.is_empty():
		return {"ok": false, "reason": "missing_exchange_identity"}
	state.record_idle_exchange(companion_id, topic, simulation.clock.world_seconds, key)
	return {"ok": true, "changed": true}
## Class levels are authoritative build evidence. Synchronise them lazily at camp
## startup/conversation selection so existing saves gain the right interests without
## requiring a migration or a fragile hook in every class-level award path.
static func sync_class_levels(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	var player := simulation.get_character(simulation.player_character_id)
	var state := state_for(simulation)
	if player == null or state == null:
		return {"ok": false, "reason": "missing_player"}
	var changed := false
	for class_value in player.class_levels:
		var class_id := String(class_value).to_lower()
		var current_level := maxi(0, int(player.class_levels[class_value]))
		var observed_level := maxi(0, int(state.observed_class_levels.get(class_id, 0)))
		if current_level <= observed_level:
			continue
		for level in range(observed_level + 1, current_level + 1):
			var result := record_skill_progression(simulation, class_id, "class_level:%s:%d" % [class_id, level])
			changed = changed or bool(result.get("changed", false))
		state.observed_class_levels[class_id] = current_level
	return {"ok": true, "changed": changed}


static func _dialogue_for(companion_id: String, topic: String) -> Dictionary:
	var content: Dictionary = {
		"wren_talbot|combat": {
			"player": "Good practice seems to be as much about noticing a mistake early as it is about getting a movement right.",
			"companion": "That's why I like drills. You can make a small mistake here, learn from it, and not have it matter to anyone but us."
		},
		"wren_talbot|wilderness": {
			"player": "There is a lot to notice on the road. A broken branch, a change in birdsong, even a patch of ground that looks a little too tidy.",
			"companion": "You start to see a place differently after walking it a few times. The trick is not to let looking for tracks make you forget to enjoy the walk."
		},
		"wren_talbot|craft": {
			"player": "It is funny how a camp becomes comfortable because of a dozen tiny decisions rather than one big one.",
			"companion": "Exactly. Put the kettle where it won't get kicked over, keep the dry wood dry, and suddenly the whole evening feels easier."
		},
		"wren_talbot|animals": {
			"player": "I wonder how much an animal tells us before we get close enough to notice what it is trying to say.",
			"companion": "Watch the whole creature, not just its teeth. Ears, feet, and where it keeps looking can tell you quite a lot."
		},
		"wren_talbot|lore": {
			"player": "I like the little details in old stories. They make the people in them feel less like names in a book.",
			"companion": "Me too. I always wonder what they were doing on an ordinary day, before anyone thought their story was worth telling."
		},
		"wren_talbot|people": {
			"player": "The people we meet are often more complicated than the first impression they leave.",
			"companion": "Usually. I find it helps to leave a little room for someone to surprise you."
		},
		"wren_talbot|food": {
			"player": "A hot meal can make an ordinary evening feel rather special. I wonder what makes the difference between a decent camp meal and a memorable one.",
			"companion": "Mostly patience, I think. And remembering to take the pot off the fire before the bottom becomes part of the meal."
		},
		"wren_talbot|weather": {
			"player": "The sky can change so quickly out here. I wonder which signs are worth trusting.",
			"companion": "The wind is usually more honest than the clouds. Watch the treetops and you can sometimes see a change coming."
		},
		"wren_talbot|arcane_magic": {
			"player": "Magic seems to have a lot more to it than the flash when a spell goes off.",
			"companion": "I won't pretend to understand the workings. But I like hearing what you've noticed, especially the parts that aren't obvious."
		},
		"reyna_fletcher|arcane_magic": {
			"player": "There seems to be much more to spellcraft than the words themselves. The difficult part may be knowing what a spell can change — and what it cannot.",
			"companion": "I can follow a trail by what it leaves behind. I suppose you are learning to follow the marks magic leaves instead."
		},
		"mirabel_quill|arcane_magic": {
			"player": "Theory is fascinating, but knowing when not to cast seems just as important as knowing how.",
			"companion": "Restraint is an underrated discipline. Most old magical disasters began with someone certain they had one more experiment in them."
		},
		"brother_alden|divine_magic": {
			"player": "I wonder whether faith makes the magic possible, or whether it helps someone understand what they are asking for.",
			"companion": "Perhaps the distinction matters less than the honesty with which you ask. But I would not pretend to know the answer for you."
		},
		"fenn_oakheart|nature_magic": {
			"player": "Nature magic can seem less like commanding something and more like asking to be heard.",
			"companion": "That is a better beginning than most. The living world is not a tool waiting for a clever hand."
		},
		"mirabel_quill|history": {
			"player": "It is strange how much of history may simply be what happened to survive.",
			"companion": "A useful suspicion. Records are written by the people who had the time, ink and safety to write them."
		},
		"reyna_fletcher|wilderness": {
			"player": "A broken stem can sometimes say as much as a clear track, can it not?",
			"companion": "Now you are learning. The trick is noticing before you have walked straight past it."
		}
	}
	return content.get(companion_id + "|" + topic, {})
