class_name CompanionPartyReactionService
extends RefCounted
## Routes authored companion reactions using only a verified scene perception snapshot.
## Unknown perception is deferred; this service never guesses hearing or line of sight.

const STATE_META_KEY := "companion_party_reaction_state"
const CAMPAIGN_CONTENT := preload("res://scripts/simulation/companion_campaign_content.gd")

const PROFILES := {
	"wren_talbot":{"public":0.68,"whisper":0.14,"defer":0.18},
	"ser_aldric_thorne":{"public":0.56,"whisper":0.12,"defer":0.32},
	"mirabel_quill":{"public":0.38,"whisper":0.43,"defer":0.19},
	"fenn_oakheart":{"public":0.14,"whisper":0.20,"defer":0.66},
	"reyna_fletcher":{"public":0.14,"whisper":0.68,"defer":0.18},
	"brother_alden":{"public":0.10,"whisper":0.16,"defer":0.74}
}
const MAX_PER_EVENT := 12


static func state_for(simulation: WorldSimulation) -> CompanionPartyReactionState:
	if simulation == null:
		return null
	if simulation.has_meta(STATE_META_KEY):
		var existing: Variant = simulation.get_meta(STATE_META_KEY)
		if existing is CompanionPartyReactionState:
			return existing
	var state := CompanionPartyReactionState.new()
	simulation.set_meta(STATE_META_KEY, state)
	return state


static func route_reactions(
	simulation: WorldSimulation,
	reactions: Array,
	event_id: String,
	perception_snapshot: Dictionary = {}
) -> Dictionary:
	if simulation == null:
		return {"ok":false,"reason":"missing_simulation","immediate":[],"queued":[]}
	var state := state_for(simulation)
	if state == null:
		return {"ok":false,"reason":"missing_reaction_state","immediate":[],"queued":[]}
	var now := simulation.clock.world_seconds
	var immediate: Array[Dictionary] = []
	var queued: Array[Dictionary] = []
	var skipped: Array[String] = []
	var source_snapshot := perception_snapshot if not perception_snapshot.is_empty() else simulation.get_dialogue_perception_snapshot()
	var clean_snapshot := _validated_snapshot(source_snapshot, now)
	var count := mini(reactions.size(), MAX_PER_EVENT)
	for index in range(count):
		var value: Variant = reactions[index]
		if not value is Dictionary:
			continue
		var reaction: Dictionary = value
		var companion_id := _canonical_companion_id(String(reaction.get("companion_id", "")))
		if companion_id.is_empty() or not _party_contains(simulation, companion_id):
			skipped.append(companion_id if not companion_id.is_empty() else "unknown_companion")
			continue
		var merge_key := String(reaction.get("merge_key", event_id)).strip_edges()
		var routed_event_id := String(reaction.get("event_id", event_id)).strip_edges()
		if routed_event_id.is_empty():
			routed_event_id = event_id
		var entry := reaction.duplicate(true)
		entry["event_id"] = routed_event_id
		entry["companion_id"] = companion_id
		entry["companion_name"] = String(reaction.get("companion_name", _display_name(companion_id)))
		entry["merge_key"] = merge_key
		var channel := _choose_channel(companion_id, reaction, clean_snapshot)
		var line := _line_for_channel(reaction, channel)
		if channel != "defer" and not line.is_empty():
			var routed_key := "%s:%s:%s" % [routed_event_id, companion_id, merge_key]
			if state.routed_event_keys.has(routed_key):
				continue
			state.routed_event_keys.append(routed_key)
			while state.routed_event_keys.size() > CompanionPartyReactionState.MAX_ROUTED_KEYS:
				state.routed_event_keys.pop_front()
			var immediate_entry := {
				"event_id":routed_event_id,
				"companion_id":companion_id,
				"speaker_id":_party_actor_id(simulation, companion_id),
				"companion_name":String(entry.get("companion_name", "Companion")),
				"channel":channel,
				"text":line,
				"topic":String(reaction.get("topic", "the decision"))
			}
			immediate.append(immediate_entry)
		else:
			var deferred_text := String(reaction.get("deferred_text", "")).strip_edges()
			if deferred_text.is_empty():
				deferred_text = String(reaction.get("whisper_text", reaction.get("public_text", "I wanted to talk about what happened earlier."))).strip_edges()
			entry["deferred_text"] = deferred_text
			entry["privacy_threshold"] = int(reaction.get("privacy_threshold", 1))
			var result := state.enqueue(entry, now)
			if bool(result.get("ok", false)):
				queued.append(result.get("entry", {}))
	return {"ok":true,"immediate":immediate,"queued":queued,"skipped":skipped}


static func pending_for_companion(
	simulation: WorldSimulation,
	companion_id: String,
	perception_snapshot: Dictionary = {}
) -> Array[Dictionary]:
	if simulation == null:
		return []
	var canonical_id := _canonical_companion_id(companion_id)
	var source_snapshot := perception_snapshot if not perception_snapshot.is_empty() else simulation.get_dialogue_perception_snapshot()
	var snapshot := _validated_snapshot(source_snapshot, simulation.clock.world_seconds)
	var recipient: Dictionary = snapshot.get("recipients", {}).get(canonical_id, {})
	var private_verified := bool(snapshot.get("verified", false)) and bool(recipient.get("private_conversation_allowed", false))
	var entries := state_for(simulation).pending_for(canonical_id, simulation.clock.world_seconds, private_verified, int(recipient.get("privacy_level", 0)))
	for entry in entries:
		entry["speaker_id"] = _party_actor_id(simulation, canonical_id)
	return entries


static func process_pending_privacy(simulation: WorldSimulation, perception_snapshot: Dictionary = {}) -> Dictionary:
	if simulation == null:
		return {"checked":false,"reason":"missing_simulation","barks":[]}
	var snapshot := _validated_snapshot(perception_snapshot if not perception_snapshot.is_empty() else simulation.get_dialogue_perception_snapshot(), simulation.clock.world_seconds)
	if snapshot.is_empty():
		return {"checked":false,"reason":"perception_unavailable","barks":[]}
	var minute := floori(simulation.clock.world_seconds / 60.0)
	var last_minute := int(simulation.get_meta("companion_party_reaction_last_privacy_minute", -1))
	if minute == last_minute:
		return {"checked":false,"reason":"same_minute","barks":[]}
	simulation.set_meta("companion_party_reaction_last_privacy_minute", minute)
	var barks: Array[Dictionary] = []
	for member_id_value in simulation.get_party_member_ids():
		var member_id := String(member_id_value)
		if member_id == simulation.player_character_id:
			continue
		var companion_id := _canonical_companion_id(member_id)
		for entry in pending_for_companion(simulation, companion_id, snapshot):
			if not bool(entry.get("bark_required", false)):
				continue
			var bark_text := "We need to talk about what just happened when you have a moment." if int(entry.get("urgency", 0)) >= 2 else "When you have a moment, I would like a word."
			barks.append({
				"speaker_id":String(entry.get("speaker_id", member_id)),
				"companion_id":companion_id,
				"channel":"whisper",
				"text":bark_text
			})
	return {"checked":true,"privacy_level":_privacy_level_from_snapshot(snapshot),"barks":barks}


static func _privacy_level_from_snapshot(snapshot: Dictionary) -> int:
	var highest := 0
	for recipient_value in snapshot.get("recipients", {}).values():
		if recipient_value is Dictionary:
			highest = maxi(highest, int(recipient_value.get("privacy_level", 0)))
	return highest


static func private_reaction_dialogue(simulation: WorldSimulation, entry_id: String) -> Dictionary:
	if simulation == null:
		return {"ok":false,"reason":"missing_simulation"}
	var state := state_for(simulation)
	var entry := state.entry_for_id(entry_id)
	if entry.is_empty() or not ["available", "in_conversation"].has(String(entry.get("status", ""))):
		return {"ok":false,"reason":"reaction_not_available"}
	if simulation.clock.world_seconds > float(entry.get("expires_at", 0.0)):
		entry["status"] = "expired"
		return {"ok":false,"reason":"reaction_expired"}
	entry["status"] = "in_conversation"
	var speaker := String(entry.get("companion_name", "Companion"))
	var body := String(entry.get("deferred_text", "I wanted to talk about what happened earlier."))
	if body.is_empty():
		body = "I wanted to talk about what happened earlier."
	return {
		"ok":true,
		"dialogue":{
			"speaker":speaker,
			"text":body,
			"choices":[
				{"id":"companion_private_reaction:%s:listen" % entry_id,"label":"Speak freely.","text":""},
				{"id":"companion_private_reaction:%s:later" % entry_id,"label":"Not here. We will discuss this later.","text":""},
				{"id":"companion_private_reaction:%s:close" % entry_id,"label":"I have made my decision.","text":""}
			]
		}
	}


static func resolve_private_reaction_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or not choice_id.begins_with("companion_private_reaction:"):
		return {"handled":false}
	var payload := choice_id.trim_prefix("companion_private_reaction:")
	var entry_id := payload
	var response_id := ""
	for candidate in ["listen", "later", "close"]:
		var suffix: String = ":" + candidate
		if payload.ends_with(suffix):
			entry_id = payload.trim_suffix(suffix)
			response_id = candidate
			break
	if response_id.is_empty():
		var opened := private_reaction_dialogue(simulation, entry_id)
		if not bool(opened.get("ok", false)):
			return {"handled":true,"ok":false,"reason":String(opened.get("reason", "reaction_not_available"))}
		return {"handled":true,"ok":true,"dialogue":opened.get("dialogue", {})}
	var state := state_for(simulation)
	var result := state.resolve(entry_id, response_id, simulation.clock.world_seconds)
	if not bool(result.get("ok", false)):
		return {"handled":true,"ok":false,"reason":String(result.get("reason", "reaction_not_available"))}
	var entry: Dictionary = result.get("entry", {})
	var response_tag_options := {
		"listen":{"open_to_dissent":1.0},
		"later":{"discretion":1.0},
		"close":{"closed_to_dissent":1.0,"hierarchical":1.0}
	}
	var response_tags: Dictionary = response_tag_options.get(response_id, {})
	if not response_tags.is_empty():
		load("res://scripts/simulation/companion_campaign_runtime_store.gd").record_player_choice(
			simulation,
			"private_reaction:%s:%s" % [entry_id, response_id],
			"private_reaction:%s" % entry_id,
			response_id,
			response_tags,
			{"context":String(entry.get("topic", "private_companion_reaction")),"companion_id":String(entry.get("companion_id", ""))},
			[String(entry.get("companion_id", ""))]
		)
	return {
		"handled":true,
		"ok":true,
		"close":true,
		"pending":not bool(result.get("resolved", false)),
		"dialogue":{
			"speaker":String(entry.get("companion_name", "Companion")),
			"text":"All right. We can return to this when the moment is right." if response_id == "later" else ("Thank you for hearing me." if response_id == "listen" else "I understand. I will not press you."),
			"choices":[{"id":"continue","label":"Continue","text":""}]
		}
	}


static func _validated_snapshot(snapshot: Dictionary, now: float) -> Dictionary:
	if not bool(snapshot.get("verified", false)):
		return {}
	var captured_at := float(snapshot.get("captured_at", -1000000000.0))
	if captured_at < 0.0 or absf(now - captured_at) > 3.0:
		return {}
	var raw_recipients: Variant = snapshot.get("recipients", {})
	if not raw_recipients is Dictionary:
		return {}
	var recipients: Dictionary = {}
	for key_value in raw_recipients:
		var companion_id := _canonical_companion_id(String(key_value))
		var value: Variant = raw_recipients[key_value]
		if companion_id.is_empty() or not value is Dictionary:
			continue
		var channels: Array[String] = []
		var raw_channels: Variant = value.get("channels", [])
		if raw_channels is Array:
			for channel_value in raw_channels:
				var channel := String(channel_value)
				if ["public", "whisper"].has(channel) and not channels.has(channel):
					channels.append(channel)
		recipients[companion_id] = {
			"channels":channels,
			"private_conversation_allowed":bool(value.get("private_conversation_allowed", false)),
			"privacy_level":clampi(int(value.get("privacy_level", 0)), 0, 3),
			"witnessed_choice":bool(value.get("witnessed_choice", false))
		}
	return {"verified":true,"captured_at":captured_at,"recipients":recipients}


static func verified_witness_ids(simulation: WorldSimulation) -> Array[String]:
	if simulation == null:
		return []
	var snapshot := simulation.get_dialogue_perception_snapshot()
	if snapshot.is_empty():
		return []
	var witnesses: Array[String] = []
	for companion_id_value in snapshot.get("recipients", {}):
		var companion_id := _canonical_companion_id(String(companion_id_value))
		var recipient: Dictionary = snapshot.recipients[companion_id_value]
		if bool(recipient.get("witnessed_choice", false)) and _party_contains(simulation, companion_id) and not witnesses.has(companion_id):
			witnesses.append(companion_id)
	return witnesses


static func _choose_channel(companion_id: String, reaction: Dictionary, snapshot: Dictionary) -> String:
	var recipient: Dictionary = snapshot.get("recipients", {}).get(companion_id, {})
	if not bool(snapshot.get("verified", false)):
		return "defer"
	var allowed: Array = recipient.get("channels", [])
	var scores: Dictionary = PROFILES.get(companion_id, {"public":0.33,"whisper":0.33,"defer":0.34}).duplicate(true)
	var urgency := float(reaction.get("urgency", 0))
	scores["public"] = float(scores.get("public", 0.0)) + urgency * 0.08
	scores["defer"] = float(scores.get("defer", 0.0)) - urgency * 0.05
	if bool(reaction.get("criticism_of_player", false)):
		scores["public"] = float(scores.get("public", 0.0)) - 0.18
		scores["defer"] = float(scores.get("defer", 0.0)) + 0.16
	if bool(reaction.get("sensitive", false)):
		scores["public"] = float(scores.get("public", 0.0)) - 0.20
		scores["whisper"] = float(scores.get("whisper", 0.0)) + 0.18
	var reaction_channels: Array = reaction.get("channels", ["public", "whisper", "defer"])
	if bool(reaction.get("defer", false)) and reaction_channels.has("defer"):
		return "defer"
	var candidates: Array[String] = []
	for channel in ["public", "whisper"]:
		if reaction_channels.has(channel) and allowed.has(channel) and not _line_for_channel(reaction, channel).is_empty():
			candidates.append(channel)
	if reaction_channels.has("defer"):
		candidates.append("defer")
	if candidates.is_empty():
		return "defer"
	if not String(reaction.get("public_text", "")).strip_edges().is_empty():
		scores["public"] = float(scores.get("public", 0.0)) + 0.08
	if not String(reaction.get("whisper_text", "")).strip_edges().is_empty():
		scores["whisper"] = float(scores.get("whisper", 0.0)) + 0.08
	var preferred_channel := String(reaction.get("preferred_channel", ""))
	if scores.has(preferred_channel):
		scores[preferred_channel] = float(scores[preferred_channel]) + 0.5
	candidates.sort_custom(func(a: String, b: String) -> bool: return float(scores.get(a, 0.0)) > float(scores.get(b, 0.0)))
	return candidates[0]


static func _line_for_channel(reaction: Dictionary, channel: String) -> String:
	if channel == "public":
		return String(reaction.get("public_text", "")).strip_edges()
	if channel == "whisper":
		return String(reaction.get("whisper_text", "")).strip_edges()
	return ""


static func _party_actor_id(simulation: WorldSimulation, companion_id: String) -> String:
	for member_id_value in simulation.get_party_member_ids():
		var member_id := String(member_id_value)
		if _canonical_companion_id(member_id) == companion_id:
			return member_id
	return companion_id


static func _party_contains(simulation: WorldSimulation, companion_id: String) -> bool:
	for member_id_value in simulation.get_party_member_ids():
		if _canonical_companion_id(String(member_id_value)) == companion_id:
			return true
	return false


static func _canonical_companion_id(character_id: String) -> String:
	return String(CAMPAIGN_CONTENT.CANONICAL_IDS.get(character_id, character_id.trim_prefix("companion_")))


static func _display_name(companion_id: String) -> String:
	return String(CAMPAIGN_CONTENT.PROFILES.get(companion_id, {}).get("name", companion_id.replace("_", " ").capitalize()))
