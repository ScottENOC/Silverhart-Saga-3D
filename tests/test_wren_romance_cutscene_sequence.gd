extends SceneTree

const WREN_ROMANCE = preload("res://scripts/simulation/wren_romance_cutscene_service.gd")
const RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_kiss_is_required_before_disguise()
	_test_final_nonsexual_relationship_choice()
	if _failures > 0:
		push_error("%d Wren romance assertion(s) failed." % _failures)
		quit(1)
		return
	print("Wren romance cutscene sequence tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _new_romance_simulation() -> WorldSimulation:
	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player")
	player.gender_presentation = "Feminine"
	simulation.register_character(player)
	var wren := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i(1, 0))
	simulation.register_character(wren)
	simulation.recruit_companion(wren.id)
	var relationships := RUNTIME_STORE.relationship_state_for(simulation)
	relationships.ensure("wren_talbot", "feminine")
	relationships.set_presentation("wren_talbot", "feminine")
	relationships.adjust("wren_talbot", {
		"friendship": 22.0,
		"romantic_bond": 60.0,
		"familiarity": 10.0,
		"trust": 10.0
	}, "prepare Wren romance progression test")
	return simulation


func _reach_unmasked_kiss(simulation: WorldSimulation) -> void:
	WREN_ROMANCE.next_cutscene(simulation)
	WREN_ROMANCE.resolve_choice(simulation, {"id":"wren_cutscene:love_try_relationship"})
	WREN_ROMANCE.resolve_choice(simulation, {"id":"wren_cutscene:continue"})
	simulation.clock.world_seconds += 86400.0
	var proposition := WREN_ROMANCE.next_cutscene(simulation)
	_check(String(proposition.get("scene_id", "")) == "wren_intimacy_proposition",
		"The kiss proposition follows the love/desire conversation")
	var choices: Array = proposition.get("choices", [])
	_check(choices.size() == 3, "The kiss proposition has exactly three player choices")
	if choices.size() == 3:
		_check(String(choices[0].get("label", "")) == "I don't know how I feel about you yet, I'm sorry.",
			"The uncertainty choice uses the approved wording")
		_check(String(choices[1].get("label", "")) == "I'm sorry, but I don't want that. I just want to be friends",
			"The friendship choice uses the approved wording")
		_check(String(choices[2].get("label", "")) == "I've been looking at you too, and it definitely wasn't something on your face. I'd love to kiss you, if you're sure you want to",
			"The consent choice uses the approved wording")


func _test_kiss_is_required_before_disguise() -> void:
	var declined := _new_romance_simulation()
	_reach_unmasked_kiss(declined)
	WREN_ROMANCE.resolve_choice(declined, {"id":"wren_cutscene:proposition_not_ever"})
	WREN_ROMANCE.resolve_choice(declined, {"id":"wren_cutscene:continue"})
	_check(WREN_ROMANCE.next_cutscene(declined).is_empty(),
		"Choosing friendship at the kiss proposition permanently closes the disguise path")
	_check(String(RUNTIME_STORE.relationship_state_for(declined).snapshot("wren_talbot").get("romance_state", "")) == "ended_mismatch",
		"Declining the kiss as friends ends the romantic agreement")
	declined.free()

	var deferred := _new_romance_simulation()
	_reach_unmasked_kiss(deferred)
	WREN_ROMANCE.resolve_choice(deferred, {"id":"wren_cutscene:proposition_not_now"})
	WREN_ROMANCE.resolve_choice(deferred, {"id":"wren_cutscene:continue"})
	_check(WREN_ROMANCE.next_cutscene(deferred).is_empty(),
		"An uncertain answer defers the kiss rather than advancing to disguise")
	deferred.clock.world_seconds += 86400.0
	_check(String(WREN_ROMANCE.next_cutscene(deferred).get("scene_id", "")) == "wren_intimacy_proposition",
		"A deferred kiss proposition can be revisited after its cooldown")
	WREN_ROMANCE.resolve_choice(deferred, {"id":"wren_cutscene:proposition_consent"})
	var kiss_state := WREN_ROMANCE.to_dict(deferred)
	_check(String(kiss_state.get("active_scene", "")) == "wren_intimacy_aftercare",
		"Accepting the proposition begins the unmasked kiss scene")
	_check(String(kiss_state.get("active_payload", {}).get("text", "")).contains("without a disguise"),
		"The scene explicitly records that the kiss happens without a disguise")
	_check(String(kiss_state.get("active_payload", {}).get("text", "")).contains("Could you stop?"),
		"Wren is able to stop when she realises she is uncomfortable")
	WREN_ROMANCE.resolve_choice(deferred, {"id":"wren_cutscene:continue"})
	_check(bool(WREN_ROMANCE.to_dict(deferred).get("unmasked_kiss_scene_completed", false)),
		"The unmasked kiss experience is recorded after Wren's boundary is respected")
	_check(WREN_ROMANCE.next_cutscene(deferred).is_empty(),
		"Disguise Self remains unavailable until the player has learned the spell")
	var player := deferred.get_character("player")
	player.unlocked_base_spells.append("disguise_self")
	var disguise := WREN_ROMANCE.next_cutscene(deferred)
	_check(String(disguise.get("scene_id", "")) == "wren_disguise_self",
		"Disguise Self unlocks only after the unmasked kiss experience and spell prerequisite")
	var disguise_choices: Array = disguise.get("choices", [])
	_check(disguise_choices.size() == 2 and String(disguise_choices[0].get("label", "")).contains("Describe your ideal man"),
		"The disguise offer asks the player to describe Wren's ideal man")
	var offered := WREN_ROMANCE.resolve_choice(deferred, {"id":"wren_cutscene:disguise_try"})
	_check(String(offered.get("dialogue", {}).get("text", "")).contains("I still want you to look like you, as much as possible."),
		"Wren immediately responds that she still wants the player to look like themself")
	var transformed := WREN_ROMANCE.resolve_choice(deferred, {"id":"wren_cutscene:continue"})
	_check(String(transformed.get("dialogue", {}).get("text", "")).contains("You looked very hot as a man. But, I love you, not the illusion."),
		"Wren responds to the transformation with the approved line")
	var final_choices: Array = transformed.get("dialogue", {}).get("choices", [])
	_check(final_choices.size() == 2,
		"The final relationship decision presents exactly two choices")
	var friendship := WREN_ROMANCE.resolve_choice(deferred, {"id":"wren_cutscene:disguise_end_romance"})
	_check(String(friendship.get("dialogue", {}).get("text", "")).contains("I'd like to stay friends"),
		"Wren responds to the decision to end the romance and remain friends")
	WREN_ROMANCE.resolve_choice(deferred, {"id":"wren_cutscene:continue"})
	_check(String(RUNTIME_STORE.relationship_state_for(deferred).snapshot("wren_talbot").get("romance_state", "")) == "ended_mismatch",
		"The final friendship decision persists as an ended romance")
	deferred.free()


func _test_final_nonsexual_relationship_choice() -> void:
	var simulation := _new_romance_simulation()
	_reach_unmasked_kiss(simulation)
	WREN_ROMANCE.resolve_choice(simulation, {"id":"wren_cutscene:proposition_consent"})
	WREN_ROMANCE.resolve_choice(simulation, {"id":"wren_cutscene:continue"})
	simulation.get_character("player").unlocked_base_spells.append("disguise_self")
	WREN_ROMANCE.next_cutscene(simulation)
	WREN_ROMANCE.resolve_choice(simulation, {"id":"wren_cutscene:disguise_try"})
	WREN_ROMANCE.resolve_choice(simulation, {"id":"wren_cutscene:continue"})
	var choice := WREN_ROMANCE.resolve_choice(simulation, {"id":"wren_cutscene:disguise_nonsexual_romance"})
	_check(String(choice.get("dialogue", {}).get("text", "")).contains("Perhaps we can work out what being together means for us"),
		"Wren responds to the choice to continue a romantic but sexless relationship")
	WREN_ROMANCE.resolve_choice(simulation, {"id":"wren_cutscene:continue"})
	_check(String(RUNTIME_STORE.relationship_state_for(simulation).snapshot("wren_talbot").get("romance_state", "")) == "nonsexual_romance",
		"The sexless romantic agreement persists as nonsexual romance")
	simulation.free()
