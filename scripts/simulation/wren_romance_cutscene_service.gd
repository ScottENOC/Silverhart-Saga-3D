class_name WrenRomanceCutsceneService
extends RefCounted
## Campaign-persistent, automatically triggered Wren romance story scenes.
## Presentation is deliberately separate: the campaign HUD renders the returned dialogue.

const META_KEY := "wren_romance_cutscene_state"
const RELATIONSHIP_META_KEY := "companion_relationship_state"

const LOVE_FRIENDS := "wren_cutscene:love_friends"
const LOVE_ACCEPT := "wren_cutscene:love_accept_undefined"
const LOVE_TRY := "wren_cutscene:love_try_relationship"
const PROPOSITION_NOT_NOW := "wren_cutscene:proposition_not_now"
const PROPOSITION_NOT_EVER := "wren_cutscene:proposition_not_ever"
const PROPOSITION_CONSENT := "wren_cutscene:proposition_consent"
const DISGUISE_TRY := "wren_cutscene:disguise_try"
const DISGUISE_DECLINE := "wren_cutscene:disguise_decline"
const CONTINUE := "wren_cutscene:continue"

const DEFAULT_STATE := {
	"love_scene_seen": false,
	"love_choice": "",
	"proposition_status": "locked",
	"proposition_retry_at": 0.0,
	"proposition_available_at": 0.0,
	"unmasked_kiss_scene_completed": false,
	"disguise_available_at": 0.0,
	"disguise_scene_completed": false,
	"active_scene": "",
	"active_payload": {},
	"scene_pending": false
}


static func state_for(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {}
	if simulation.has_meta(META_KEY):
		var existing: Variant = simulation.get_meta(META_KEY)
		if existing is Dictionary:
			return existing
	var state: Dictionary = DEFAULT_STATE.duplicate(true)
	simulation.set_meta(META_KEY, state)
	return state


static func to_dict(simulation: WorldSimulation) -> Dictionary:
	return state_for(simulation).duplicate(true)


static func restore(simulation: WorldSimulation, saved_state: Dictionary) -> bool:
	if simulation == null:
		return false
	var restored: Dictionary = DEFAULT_STATE.duplicate(true)
	for key in DEFAULT_STATE:
		if saved_state.has(key):
			restored[key] = saved_state[key]
	if not String(restored.get("active_scene", "")).is_empty() and not [
		"wren_love_attraction",
		"wren_love_response",
		"wren_intimacy_proposition",
		"wren_intimacy_scene",
		"wren_intimacy_aftercare",
		"wren_disguise_description",
		"wren_relationship_resolution",
		"wren_disguise_self",
		"wren_disguise_response"
	].has(String(restored["active_scene"])):
		restored["active_scene"] = ""
		restored["active_payload"] = {}
	restored["scene_pending"] = not String(restored.get("active_scene", "")).is_empty()
	simulation.set_meta(META_KEY, restored)
	return true


## Called by the campaign world-tick coordinator. Returns a scene only when its
## complete set of relationship, party and story prerequisites is satisfied.
static func next_cutscene(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var state := state_for(simulation)
	if not String(state.get("active_scene", "")).is_empty():
		if bool(state.get("scene_pending", false)) and state.get("active_payload", {}) is Dictionary:
			state["scene_pending"] = false
			simulation.set_meta(META_KEY, state)
			var active_payload: Dictionary = state.get("active_payload", {})
			return active_payload.duplicate(true)
		return {}
	if not _wren_is_in_party(simulation):
		return {}

	var player := simulation.get_character("player")
	if player == null:
		return {}
	var presentation := _player_presentation(player)
	var relationships := _relationship_state_for(simulation)
	if relationships == null or not relationships.has_profile("wren_talbot"):
		return {}
	relationships.ensure("wren_talbot", presentation)
	var current := relationships.snapshot("wren_talbot")
	if String(current.get("presentation", "unknown")) != presentation:
		relationships.set_presentation("wren_talbot", presentation)
		current = relationships.snapshot("wren_talbot")

	var feminine := presentation == "feminine"
	var friendship := float(current.get("friendship", 0.0))
	var romantic_bond := float(current.get("romantic_bond", 0.0))
	var familiarity := float(current.get("familiarity", 0.0))
	var trust := float(current.get("trust", 0.0))
	var shared_prerequisites := feminine and friendship >= 60.0 and romantic_bond >= 60.0 and familiarity >= 45.0 and trust >= 35.0

	if not bool(state.get("love_scene_seen", false)) and shared_prerequisites:
		return _begin_scene(simulation, "wren_love_attraction", {
			"scene_id": "wren_love_attraction",
			"speaker": "Wren Talbot",
			"expression": "uncertain",
			"text": "Wren is unusually quiet. When she finally speaks, she keeps looking away and then making herself meet your eyes. Her voice catches; she looks angry with herself for being upset, then gives up trying to hide it.\n\n“I’ve always thought of myself as straight. I’ve wanted men. That part of me has never been confusing. And then there’s you. I love you — I know that much — and I keep finding myself wanting to be close to you in ways I can’t explain away as friendship. But I don’t really feel the kind of attraction I’ve always expected to feel. I don’t know what that means, or what I’m supposed to do with it.\n\n“I don’t want to be just friends. I don’t want to lose what’s happening between us. But I don’t know what I want, and it isn’t fair to ask you to wait while I work that out. I’m sorry. You deserve someone who knows they can offer you a whole relationship. I don’t know if I can.”",
			"choices": [
				{"id": LOVE_FRIENDS, "label": "“I couldn't handle half a relationship — we should just be friends.”"},
				{"id": LOVE_ACCEPT, "label": "“I have feelings for you too. I don't need labels. Let's enjoy this and see what happens.”"},
				{"id": LOVE_TRY, "label": "“Let's give a relationship a go and see whether attraction develops.”"}
			]
		})

	var love_choice := String(state.get("love_choice", ""))
	var relationship_continues := bool(state.get("love_scene_seen", false)) and love_choice in ["accept_undefined", "try_relationship"]
	if relationship_continues and not bool(state.get("unmasked_kiss_scene_completed", false)) and String(state.get("proposition_status", "locked")) != "declined_never":
		var retry_at := float(state.get("proposition_retry_at", 0.0))
		if simulation.clock.world_seconds >= maxf(retry_at, float(state.get("proposition_available_at", 0.0))) and romantic_bond >= 60.0:
			return _begin_scene(simulation, "wren_intimacy_proposition", {
				"scene_id": "wren_intimacy_proposition",
				"speaker": "Wren Talbot",
				"expression": "hopeful",
				"text": "Wren finds a moment when the two of you are alone. She reaches for your hand, then hesitates.\n\n“I've been thinking about kissing you. Quite a lot, actually. I keep catching myself looking at your mouth and then pretending I was checking whether you had something on your face.” She gives a nervous little laugh. “I still don't have all the answers I promised to be honest about. But I want to be close to you, if you want that too. Would you?”",
				"choices": [
					{"id": PROPOSITION_NOT_NOW, "label": "I don't know how I feel about you yet, I'm sorry."},
					{"id": PROPOSITION_NOT_EVER, "label": "I'm sorry, but I don't want that. I just want to be friends"},
					{"id": PROPOSITION_CONSENT, "label": "I've been looking at you too, and it definitely wasn't something on your face. I'd love to kiss you, if you're sure you want to"}
				]
			})

	if relationship_continues and bool(state.get("unmasked_kiss_scene_completed", false)) and simulation.clock.world_seconds >= float(state.get("disguise_available_at", 0.0)) and not bool(state.get("disguise_scene_completed", false)) and feminine and simulation.clock.world_seconds >= float(state.get("disguise_not_before", 0.0)) and _knows_disguise_self(player):
		return _begin_scene(simulation, "wren_disguise_self", {
			"scene_id": "wren_disguise_self",
			"speaker": "Wren Talbot",
			"expression": "vulnerable",
			"text": "Wren has been turning something over in her mind for days. “There’s a spell you know. Disguise Self. Would you ever consider using it to look like a man? For me, I mean. I keep wondering whether that would make things simpler. Whether I could feel what I’ve always felt with men if I saw you that way.” She looks uncomfortable with the request. “I know that's a lot to ask.”",
			"choices": [
				{"id": DISGUISE_TRY, "label": "If you want to understand how you feel, we can try it. Describe your ideal man and I'll transform as close to that as I can"},
				{"id": DISGUISE_DECLINE, "label": "“I don't think changing how I look will solve this.”"}
			]
		})
	return {}


static func resolve_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null:
		return {"handled": true, "ok": false, "reason": "missing_simulation"}
	var state := state_for(simulation)
	var active_scene := String(state.get("active_scene", ""))
	var choice_id := String(choice.get("id", ""))
	var relationships := RELATIONSHIP_STORE.relationship_state_for(simulation)
	if relationships == null:
		return {"handled": true, "ok": false, "reason": "missing_relationship_state"}

	match active_scene:
		"wren_love_attraction":
			match choice_id:
				LOVE_FRIENDS:
					state["love_scene_seen"] = true
					state["love_choice"] = "friends_only"
					relationships.set_agreement("wren_talbot", {"state": "ended"}, simulation.clock.world_seconds)
					relationships.set_romance_state("wren_talbot", "ended_mismatch", "the player chose friendship rather than an uncertain romance")
					return _continue_with_response(simulation, state, "wren_love_response", "Wren's expression falls, but she nods. “I understand. It hurts, but I won't ask you to accept something that would leave you feeling alone inside the relationship. I do want you in my life. I just need to work out what I'd like that to mean”")
				LOVE_ACCEPT:
					state["love_scene_seen"] = true
					state["love_choice"] = "accept_undefined"
					state["proposition_available_at"] = simulation.clock.world_seconds + 86400.0
					relationships.set_agreement("wren_talbot", {"state": "dating"}, simulation.clock.world_seconds)
					relationships.set_romance_state("wren_talbot", "accepted_undefined", "the player accepted a relationship without demanding a label or promise of attraction")
					return _continue_with_response(simulation, state, "wren_love_response", "Wren lets out a breath she seemed to be holding. “Thank you. I don't know what to call us yet. I only know I want to keep choosing this, honestly, and not pretend I can promise something I can't.”")
				LOVE_TRY:
					state["love_scene_seen"] = true
					state["love_choice"] = "try_relationship"
					state["proposition_available_at"] = simulation.clock.world_seconds + 86400.0
					relationships.set_agreement("wren_talbot", {"state": "dating"}, simulation.clock.world_seconds)
					relationships.set_romance_state("wren_talbot", "trying_attraction", "the pair agreed to try a relationship and see whether attraction develops")
					return _continue_with_response(simulation, state, "wren_love_response", "Wren looks relieved, then serious. “All right. We can try. But if the attraction doesn't come, we have to be brave enough to admit it. I don't want either of us pretending forever.”")
			return {"handled": true, "ok": false, "reason": "invalid_love_choice"}

		"wren_love_response":
			if choice_id != CONTINUE:
				return {"handled": true, "ok": false, "reason": "invalid_continue"}
			state["active_scene"] = ""
			state["active_payload"] = {}
			state["scene_pending"] = false
			simulation.set_meta(META_KEY, state)
			return {"handled": true, "ok": true, "close": true}

		"wren_intimacy_proposition":
			match choice_id:
				PROPOSITION_NOT_NOW:
					state["proposition_status"] = "deferred"
					state["proposition_retry_at"] = simulation.clock.world_seconds + 86400.0
					return _continue_with_response(simulation, state, "wren_love_response", "Wren nods at once. “Of course. Thank you for telling me plainly. I don't want you to feel hurried. We can leave it there.”")
				PROPOSITION_NOT_EVER:
					state["proposition_status"] = "declined_never"
					relationships.set_agreement("wren_talbot", {"state": "ended"}, simulation.clock.world_seconds)
					relationships.set_romance_state("wren_talbot", "ended_mismatch", "the player chose friendship rather than intimacy")
					return _continue_with_response(simulation, state, "wren_love_response", "Wren nods, accepting the boundary. “All right. I won't ask again. I care about you, not about getting you to agree to something you don't want.”")
				PROPOSITION_CONSENT:
					state["proposition_status"] = "consented"
					state["active_scene"] = "wren_intimacy_aftercare"
					var aftercare_payload := {
						"scene_id": "wren_intimacy_aftercare",
						"speaker": "Wren Talbot",
						"expression": "tender",
						"text": "You kiss without a disguise. For a moment Wren leans into it, trying to let the closeness carry her further. But when the kiss deepens, she falters, gently takes your hands and draws back. “I'm sorry. I thought I wanted this, but I'm not enjoying it. Could you stop?” You stop immediately. She is not asked to continue, explain herself, or reassure you.",
						"choices": [{"id": CONTINUE, "label": "Stay with Wren."}]
					}
					state["active_payload"] = aftercare_payload
					state["scene_pending"] = false
					simulation.set_meta(META_KEY, state)
					return {"handled": true, "ok": true, "dialogue": aftercare_payload}
			return {"handled": true, "ok": false, "reason": "invalid_proposition_choice"}

		"wren_intimacy_aftercare":
			if choice_id != CONTINUE:
				return {"handled": true, "ok": false, "reason": "invalid_continue"}
			state["unmasked_kiss_scene_completed"] = true
			state["disguise_available_at"] = simulation.clock.world_seconds
			state["active_scene"] = ""
			state["active_payload"] = {}
			state["scene_pending"] = false
			relationships.set_romance_state("wren_talbot", "intimacy_mismatch", "Wren asked to stop and the player immediately respected that boundary")
			simulation.set_meta(META_KEY, state)
			return {"handled": true, "ok": true, "close": true}

		"wren_disguise_self":
			match choice_id:
				DISGUISE_TRY:
					state["disguise_scene_completed"] = true
					state["active_scene"] = "wren_disguise_description"
					var disguise_offer_response := {
						"scene_id": "wren_disguise_description",
						"speaker": "Wren Talbot",
						"expression": "vulnerable",
						"text": "Wren looks at you carefully. “I still want you to look like you, as much as possible.”",
						"choices": [{"id": CONTINUE, "label": "Cast Disguise Self."}]
					}
					state["active_payload"] = disguise_offer_response
					state["scene_pending"] = false
					simulation.set_meta(META_KEY, state)
					return {"handled": true, "ok": true, "dialogue": disguise_offer_response}
				DISGUISE_DECLINE:
					state["disguise_scene_completed"] = true
					state["active_scene"] = "wren_disguise_response"
					var disguise_decline_response := {
						"scene_id": "wren_disguise_response",
						"speaker": "Wren Talbot",
						"expression": "sad",
						"text": "Wren nods. “You're right. I think I wanted the spell to answer a question it can't answer. I love you, but I won't ask you to keep pretending.”",
						"choices": [
							{"id": "wren_cutscene:disguise_end_romance", "label": "I think we should end the romance and stay friends."},
							{"id": "wren_cutscene:disguise_nonsexual_romance", "label": "I still want to be with you, even if our relationship is sexless."}
						]
					}
					state["active_payload"] = disguise_decline_response
					state["scene_pending"] = false
					simulation.set_meta(META_KEY, state)
					return {"handled": true, "ok": true, "dialogue": disguise_decline_response}
			return {"handled": true, "ok": false, "reason": "invalid_disguise_choice"}

		"wren_disguise_description":
			if choice_id != CONTINUE:
				return {"handled": true, "ok": false, "reason": "invalid_continue"}
			state["active_scene"] = "wren_disguise_response"
			var transformed_response := {
				"scene_id": "wren_disguise_response",
				"speaker": "Wren Talbot",
				"expression": "pained",
				"text": "You cast Disguise Self, shaping the illusion as closely as you can to Wren's description. Wren studies you for a long moment. “Thank you for doing that for me. You looked very hot as a man. But, I love you, not the illusion. I don't think I want to keep doing that.”",
				"choices": [
					{"id": "wren_cutscene:disguise_end_romance", "label": "I think we should end the romance and stay friends."},
					{"id": "wren_cutscene:disguise_nonsexual_romance", "label": "I still want to be with you, even if our relationship is sexless."}
				]
			}
			state["active_payload"] = transformed_response
			state["scene_pending"] = false
			simulation.set_meta(META_KEY, state)
			return {"handled": true, "ok": true, "dialogue": transformed_response}

		"wren_disguise_response":
			if choice_id == "wren_cutscene:disguise_end_romance":
				relationships.set_agreement("wren_talbot", {"state": "ended"}, simulation.clock.world_seconds)
				relationships.set_romance_state("wren_talbot", "ended_mismatch", "the player chose to end the romance and remain friends")
				return _continue_with_response(simulation, state, "wren_relationship_resolution", "Wren nods, looking sad but relieved that neither of you has to pretend. “I understand. I don't want to lose you, and I don't want you to feel that you have to settle for something that isn't enough for you. I'd like to stay friends, if you can. I think I'd like that very much.”")
			if choice_id == "wren_cutscene:disguise_nonsexual_romance":
				relationships.set_agreement("wren_talbot", {"state": "dating"}, simulation.clock.world_seconds)
				relationships.set_romance_state("wren_talbot", "nonsexual_romance", "the pair chose to continue romantically without sexual intimacy")
				return _continue_with_response(simulation, state, "wren_relationship_resolution", "Wren searches your face. “You really mean that? I don't want you to feel you're giving something up for me. But if you're sure, then I'd like that. I love being with you. Perhaps we can work out what being together means for us, without trying to force it into something it isn't.”")
			return {"handled": true, "ok": false, "reason": "invalid_disguise_relationship_choice"}

		"wren_relationship_resolution":
			if choice_id != CONTINUE:
				return {"handled": true, "ok": false, "reason": "invalid_continue"}
			state["active_scene"] = ""
			state["active_payload"] = {}
			state["scene_pending"] = false
			simulation.set_meta(META_KEY, state)
			return {"handled": true, "ok": true, "close": true}
	return {"handled": false}


static func _begin_scene(simulation: WorldSimulation, scene_id: String, payload: Dictionary) -> Dictionary:
	var state := state_for(simulation)
	state["active_scene"] = scene_id
	state["active_payload"] = payload.duplicate(true)
	state["scene_pending"] = false
	if scene_id == "wren_love_attraction":
		state["love_scene_seen"] = true
	simulation.set_meta(META_KEY, state)
	return payload


static func _continue_with_response(simulation: WorldSimulation, state: Dictionary, response_scene: String, text: String) -> Dictionary:
	state["active_scene"] = response_scene
	var payload := {
		"scene_id": response_scene,
		"speaker": "Wren Talbot",
		"text": text,
		"choices": [{"id": CONTINUE, "label": "Continue."}]
	}
	state["active_payload"] = payload
	state["scene_pending"] = false
	simulation.set_meta(META_KEY, state)
	return {"handled": true, "ok": true, "dialogue": payload}


static func _wren_is_in_party(simulation: WorldSimulation) -> bool:
	for member_id_value in simulation.get_party_member_ids():
		var member_id := String(member_id_value)
		if member_id == "wren_talbot" or member_id == "companion_wren_talbot":
			return true
	return false


static func _player_presentation(player: CharacterState) -> String:
	var presentation := player.gender_presentation.strip_edges().to_lower()
	if presentation in ["feminine", "female", "woman"]:
		return "feminine"
	if presentation in ["masculine", "male", "man"]:
		return "masculine"
	if presentation in ["androgynous", "nonbinary", "non-binary"]:
		return "androgynous"
	return "unknown"


static func _knows_disguise_self(player: CharacterState) -> bool:
	return player.unlocked_base_spells.has("disguise_self")



static func _relationship_state_for(simulation: WorldSimulation) -> CompanionRelationshipState:
	if simulation == null:
		return null
	if simulation.has_meta(RELATIONSHIP_META_KEY):
		var existing: Variant = simulation.get_meta(RELATIONSHIP_META_KEY)
		if existing is CompanionRelationshipState:
			return existing
	var state := CompanionRelationshipState.new()
	simulation.set_meta(RELATIONSHIP_META_KEY, state)
	return state
