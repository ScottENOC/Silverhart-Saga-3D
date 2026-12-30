extends SceneTree

const PARTY_REACTIONS = preload("res://scripts/simulation/companion_party_reaction_service.gd")
const WORLD_ADAPTER = preload("res://scripts/presentation/campaign_party_reaction_world_adapter.gd")
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

var _failures := 0


func _initialize() -> void:
	_test_source_privacy_distance_bands()
	_test_unknown_perception_defers_without_inventing_witnesses()
	_test_verified_public_channel_routes_immediate_reaction_once()
	_test_companion_profile_can_prefer_deferral()
	_test_private_follow_up_requires_verified_private_space()
	_test_privacy_bark_processes_once_per_game_minute()
	_test_queue_survives_save_restore()
	if _failures > 0:
		push_error("%d companion party reaction assertion(s) failed." % _failures)
		quit(1)
		return
	print("Companion party reaction tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_source_privacy_distance_bands() -> void:
	_check(WORLD_ADAPTER.privacy_level_from_nearest_listener_distance(3) == 0, "A listener within three hexes is the source's crowded privacy level")
	_check(WORLD_ADAPTER.privacy_level_from_nearest_listener_distance(4) == 1, "The source's second privacy band begins after three hexes")
	_check(WORLD_ADAPTER.privacy_level_from_nearest_listener_distance(7) == 1, "The source's second privacy band includes seven hexes")
	_check(WORLD_ADAPTER.privacy_level_from_nearest_listener_distance(8) == 2, "The source's third privacy band begins after seven hexes")
	_check(WORLD_ADAPTER.privacy_level_from_nearest_listener_distance(12) == 2, "The source's third privacy band includes twelve hexes")
	_check(WORLD_ADAPTER.privacy_level_from_nearest_listener_distance(13) == 3, "Beyond twelve hexes is private")


func _test_unknown_perception_defers_without_inventing_witnesses() -> void:
	var simulation := WorldSimulation.new()
	simulation.clock.world_seconds = 100.0
	simulation.party_member_ids = ["companion_fenn_oakheart"]
	var reactions: Array[Dictionary] = [{
		"companion_id":"fenn_oakheart",
		"companion_name":"Fenn Oakheart",
		"merge_key":"boundary:test",
		"topic":"the boundary",
		"urgency":2,
		"deferred_text":"Fenn wants to discuss the boundary."
	}]
	var result := PARTY_REACTIONS.route_reactions(simulation, reactions, "quest:test:resolution")
	_check(result.get("immediate", []).is_empty(), "Unknown perception must never trigger an immediate reaction")
	_check(result.get("queued", []).size() == 1, "Unknown perception queues the reaction")
	_check(PARTY_REACTIONS.verified_witness_ids(simulation).is_empty(), "Party membership alone does not establish witnesses")
	_check(PARTY_REACTIONS.pending_for_companion(simulation, "fenn_oakheart").is_empty(), "A queued reaction is not exposed as private until privacy is verified")


	simulation.free()
func _test_verified_public_channel_routes_immediate_reaction_once() -> void:
	var simulation := WorldSimulation.new()
	simulation.clock.world_seconds = 200.0
	simulation.party_member_ids = ["companion_wren_talbot"]
	var snapshot := {
		"verified":true,
		"captured_at":200.0,
		"recipients":{
			"wren_talbot":{
				"channels":["public"],
				"private_conversation_allowed":false,
				"witnessed_choice":true
			}
		}
	}
	_check(simulation.set_dialogue_perception_snapshot(snapshot), "A fresh verified perception snapshot is accepted")
	var reactions: Array[Dictionary] = [{
		"companion_id":"wren_talbot",
		"companion_name":"Wren Talbot",
		"merge_key":"paid_silence:test",
		"public_text":"We found out people were abandoned for money."
	}]
	var first := PARTY_REACTIONS.route_reactions(simulation, reactions, "quest:test:public")
	var second := PARTY_REACTIONS.route_reactions(simulation, reactions, "quest:test:public")
	_check(first.get("immediate", []).size() == 1, "A verified public channel delivers its authored public line")
	if not first.get("immediate", []).is_empty():
		_check(String(first.immediate[0].get("channel", "")) == "public", "The public channel is explicit in presentation data")
		_check(String(first.immediate[0].get("speaker_id", "")) == "companion_wren_talbot", "Ambient presentation receives the actual actor ID")
	_check(second.get("immediate", []).is_empty(), "An immediate reaction is not replayed")
	_check(PARTY_REACTIONS.verified_witness_ids(simulation) == ["wren_talbot"], "Only explicitly witnessed party members are recorded")


	simulation.free()
func _test_companion_profile_can_prefer_deferral() -> void:
	var simulation := WorldSimulation.new()
	simulation.clock.world_seconds = 250.0
	simulation.party_member_ids = ["companion_fenn_oakheart"]
	simulation.set_dialogue_perception_snapshot({
		"verified":true,
		"captured_at":250.0,
		"recipients":{
			"fenn_oakheart":{
				"channels":["public","whisper"],
				"private_conversation_allowed":false,
				"privacy_level":0,
				"witnessed_choice":false
			}
		}
	})
	var result := PARTY_REACTIONS.route_reactions(simulation, [{
		"companion_id":"fenn_oakheart",
		"companion_name":"Fenn Oakheart",
		"merge_key":"stewardship:profile",
		"urgency":0,
		"public_text":"This should not be spoken in public.",
		"whisper_text":"This should not be whispered.",
		"deferred_text":"Fenn will wait for a private moment."
	}], "quest:test:profile")
	_check(result.get("immediate", []).is_empty(), "Fenn's authored preference can choose deferral even when channels are technically available")
	_check(result.get("queued", []).size() == 1, "Profile-driven deferral enters the private queue")


	simulation.free()
func _test_private_follow_up_requires_verified_private_space() -> void:
	var simulation := WorldSimulation.new()
	simulation.clock.world_seconds = 300.0
	simulation.party_member_ids = ["companion_mirabel_quill"]
	var reaction: Array[Dictionary] = [{
		"companion_id":"mirabel_quill",
		"companion_name":"Mirabel Quill",
		"merge_key":"sealed_books:test",
		"topic":"the sealed books",
		"deferred_text":"Mirabel wants to discuss the sealed books."
	}]
	PARTY_REACTIONS.route_reactions(simulation, reaction, "quest:test:private")
	simulation.set_dialogue_perception_snapshot({
		"verified":true,
		"captured_at":300.0,
		"recipients":{
			"mirabel_quill":{
				"channels":[],
				"private_conversation_allowed":true,
				"privacy_level":3,
				"witnessed_choice":false
			}
		}
	})
	var pending := PARTY_REACTIONS.pending_for_companion(simulation, "mirabel_quill")
	_check(pending.size() == 1, "A deferred topic becomes available in a verified private conversation")
	if pending.is_empty():
		simulation.free()
		return
	_check(bool(pending[0].get("bark_required", false)), "The first private availability requests the authored one-time whisper bark")
	var repeated_pending := PARTY_REACTIONS.pending_for_companion(simulation, "mirabel_quill")
	_check(not bool(repeated_pending[0].get("bark_required", true)), "The privacy bark is not repeated")
	var entry_id := String(pending[0].get("id", ""))
	var opened := PARTY_REACTIONS.resolve_private_reaction_choice(simulation, "companion_private_reaction:%s" % entry_id)
	_check(bool(opened.get("ok", false)), "The private reaction opens through the shared dialogue service")
	var choices: Array = opened.get("dialogue", {}).get("choices", [])
	_check(choices.size() == 3, "The private reaction offers listen, later and close responses")
	var later := PARTY_REACTIONS.resolve_private_reaction_choice(simulation, "companion_private_reaction:%s:later" % entry_id)
	_check(bool(later.get("ok", false)) and bool(later.get("pending", false)), "The player can defer the private discussion")
	var memory := RUNTIME_STORE.behaviour_memory_for(simulation)
	_check(memory.has_evidence("private_reaction:%s:later" % entry_id), "Deferring is recorded as explicit discretion")
	simulation.set_dialogue_perception_snapshot({
		"verified":true,
		"captured_at":300.0,
		"recipients":{
			"mirabel_quill":{
				"channels":[],
				"private_conversation_allowed":true,
				"privacy_level":1,
				"witnessed_choice":false
			}
		}
	})
	_check(PARTY_REACTIONS.pending_for_companion(simulation, "mirabel_quill").is_empty(), "A deferred topic respects its raised privacy threshold")
	simulation.set_dialogue_perception_snapshot({
		"verified":true,
		"captured_at":300.0,
		"recipients":{
			"mirabel_quill":{
				"channels":[],
				"private_conversation_allowed":true,
				"privacy_level":2,
				"witnessed_choice":false
			}
		}
	})
	var private_again := PARTY_REACTIONS.pending_for_companion(simulation, "mirabel_quill")
	_check(private_again.size() == 1, "The topic becomes available again when the stricter privacy level is met")
	if not private_again.is_empty():
		_check(bool(private_again[0].get("bark_required", false)), "Deferring resets the one-time privacy bark for the next safer moment")
	var reopened := PARTY_REACTIONS.resolve_private_reaction_choice(simulation, "companion_private_reaction:%s" % entry_id)
	_check(bool(reopened.get("ok", false)), "The deferred topic can be reopened in a more private setting")
	var resolved := PARTY_REACTIONS.resolve_private_reaction_choice(simulation, "companion_private_reaction:%s:listen" % entry_id)
	_check(bool(resolved.get("ok", false)), "A private response resolves")
	_check(memory.has_evidence("private_reaction:%s:listen" % entry_id), "The response is recorded as explicit player behaviour")


	simulation.free()
func _test_privacy_bark_processes_once_per_game_minute() -> void:
	var simulation := WorldSimulation.new()
	simulation.clock.world_seconds = 500.0
	simulation.party_member_ids = ["companion_brother_alden"]
	PARTY_REACTIONS.route_reactions(simulation, [{
		"companion_id":"brother_alden",
		"companion_name":"Brother Alden",
		"merge_key":"justice:privacy_bark",
		"urgency":2,
		"deferred_text":"Alden wants to discuss the evidence."
	}], "quest:test:privacy_bark")
	simulation.set_dialogue_perception_snapshot({
		"verified":true,
		"captured_at":500.0,
		"recipients":{
			"brother_alden":{
				"channels":[],
				"private_conversation_allowed":true,
				"privacy_level":3,
				"witnessed_choice":false
			}
		}
	})
	var first := PARTY_REACTIONS.process_pending_privacy(simulation)
	var second := PARTY_REACTIONS.process_pending_privacy(simulation)
	_check(first.get("barks", []).size() == 1, "The first eligible privacy minute produces one whisper bark")
	_check(second.get("barks", []).is_empty(), "Privacy processing is idempotent within the same game minute")


	simulation.free()
func _test_queue_survives_save_restore() -> void:
	var simulation := WorldSimulation.new()
	simulation.clock.world_seconds = 400.0
	simulation.party_member_ids = ["companion_brother_alden"]
	var reaction: Array[Dictionary] = [{
		"companion_id":"brother_alden",
		"companion_name":"Brother Alden",
		"merge_key":"justice:test",
		"topic":"the evidence",
		"deferred_text":"Alden wants to talk about the evidence."
	}]
	PARTY_REACTIONS.route_reactions(simulation, reaction, "quest:test:restore")
	var saved := RUNTIME_STORE.to_dict(simulation)
	var restored := WorldSimulation.new()
	_check(RUNTIME_STORE.restore(restored, saved), "Campaign runtime restores reaction state")
	var restored_state := PARTY_REACTIONS.state_for(restored)
	_check(restored_state.pending.size() == 1, "The deferred conversation survives save and load")
	_check(restored_state.routed_event_keys.size() == 1, "The idempotency key survives save and load")

	simulation.free()
	restored.free()