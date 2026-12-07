extends RefCounted
## Ashveil is a world encounter; this module owns the quest and authoritative
## monster state while the world interaction controller owns its presentation.

const QUEST_ID := "millbrook_dragon"
const OBJECTIVE_ID := "dragon_slain"
const DRAGON_ID := "ashveil"
const DRAGON_NAME := "Ashveil"
const PETRA_ID := "petra_hollis"
const PETRA_PROFILE_ID := "petra_hollis_human_female"
const ITEM_CATALOG = preload("res://scripts/simulation/item_catalog.gd")
const MONSTER_STATE_FACTORY = preload("res://scripts/simulation/campaign_monster_character_factory.gd")


static func register_definitions(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_campaign_journal"}
	if journal.quest_definitions.has(QUEST_ID):
		return {"ok":true,"already_registered":true}
	return journal.register_quest_definition({
		"id":QUEST_ID,
		"title":"Ashveil of the Ashfall Peaks",
		"giver":"Petra Hollis",
		"description":"A dragon has been raiding livestock and burning outbuildings east of Millbrook. Petra marked its lair on the map — this is a dangerous, high-level fight, not a wolf hunt. Slay it and return to Petra.",
		"objectives":[{"id":OBJECTIVE_ID,"description":"Slay Ashveil, the ember-scaled dragon","target":1.0,"required":true}]
	})


static func decorate_resident_dialogue(simulation: WorldSimulation, npc_id: String, base_dialogue: Dictionary) -> Dictionary:
	var normalized_npc_id := npc_id.strip_edges().to_lower()
	if normalized_npc_id not in [PETRA_ID, PETRA_PROFILE_ID, "petra_hollis_human_female", "millbrook_petra_hollis"]:
		return base_dialogue
	var dialogue: Dictionary = base_dialogue.duplicate(true) if not base_dialogue.is_empty() else {
		"speaker":"Petra Hollis",
		"text":"Don't get many travelers this far. Word is something's stirred up trouble on the road south of here — a house gone quiet, no smoke from the chimney, that sort of thing. Folks are saying it's a dragon. Probably just frightened talk, but...",
		"choices":[]
	}
	var current_text := String(dialogue.get("text", ""))
	var journal = simulation.campaign_journal
	var state: Dictionary = journal.quest_state(QUEST_ID)
	var status := String(state.get("status", ""))
	var choices: Array = dialogue.get("choices", []).duplicate(true)
	if status == "active":
		var dragon := simulation.get_character(DRAGON_ID)
		if dragon != null and not dragon.alive:
			if not current_text.contains("You're back! Tell me you found it."):
				dialogue["text"] = current_text + ("\n\n" if not current_text.is_empty() else "") + "You're back! Tell me you found it."
			choices.append({"id":"millbrook_dragon_report_kill","label":"It's dead."})
		else:
			if not current_text.contains("Please tell me you're not going up there without a plan."):
				dialogue["text"] = current_text + ("\n\n" if not current_text.is_empty() else "") + "Please tell me you're not going up there without a plan. I marked the direction on your map."
			choices.append({"id":"millbrook_dragon_status","label":"Where was the lair again?"})
	elif status == "completed":
		if not current_text.contains("The valley owes you a debt."):
			dialogue["text"] = current_text + ("\n\n" if not current_text.is_empty() else "") + "The valley owes you a debt. Take care on the road."
		choices.append({"id":"millbrook_dragon_completed","label":"How's the valley doing?"})
	else:
		if not current_text.contains("house gone quiet"):
			dialogue["text"] = current_text + ("\n\n" if not current_text.is_empty() else "") + "Don't get many travelers this far. Word is something's stirred up trouble on the road south of here — a house gone quiet, no smoke from the chimney, that sort of thing. Folks are saying it's a dragon. Probably just frightened talk, but..."
		choices.append({"id":"millbrook_dragon_topic","label":"What was that about a dragon?"})
		choices.append({"id":"millbrook_dragon_house","label":"I've been to that house."})
	dialogue["choices"] = choices
	return dialogue


static func ensure_ashveil(simulation: WorldSimulation, character_registry: Campaign2CharacterDefinitionRegistry, site_hex: Vector2i) -> Dictionary:
	if simulation == null or character_registry == null:
		return {"ok":false,"reason":"missing_world_encounter_context"}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"ok":false,"reason":"missing_player"}
	if _hex_distance(player.axial, site_hex) > 2:
		return {"ok":false,"reason":"object_not_nearby"}
	var existing := simulation.get_character(DRAGON_ID)
	if existing != null:
		if not existing.alive:
			return {"ok":true,"already_defeated":true,"status_message":"The lair is quiet. Ashveil has already been slain."}
		return {"ok":true,"already_spawned":true,"state":existing,"profile":_ashveil_profile(character_registry),"site_hex":site_hex,"status_message":"Ashveil, the ember-scaled dragon, stirs in the lair and fixes its attention on you."}
	var profile := _ashveil_profile(character_registry)
	if profile.is_empty():
		return {"ok":false,"reason":"dragon_template_missing"}
	var spawn_hex := _find_spawn_hex(simulation, site_hex)
	if spawn_hex == Vector2i(2147483647, 2147483647):
		return {"ok":false,"reason":"no_free_spawn_hex"}
	var state := MONSTER_STATE_FACTORY.create_state(profile, spawn_hex)
	if state == null:
		return {"ok":false,"reason":"dragon_state_creation_failed"}
	# The shared monster factory applies combat-template data; named NPC
	# presentation traits remain profile-owned and must be copied onto the
	# live CharacterState explicitly.
	state.is_flying = bool(profile.get("is_flying", false))
	state.creature_size = int(profile.get("creature_size", 1))
	for spell_id_value in profile.get("known_spells", []):
		var spell_id := String(spell_id_value).strip_edges()
		if spell_id.is_empty():
			continue
		if not state.unlocked_base_spells.has(spell_id):
			state.unlocked_base_spells.append(spell_id)
		var prepared_spell := PreparedSpell.create(spell_id)
		if prepared_spell != null and prepared_spell.is_valid():
			state.prepared_spells.append(prepared_spell.to_dict())
	for tag_value in profile.get("source_tags", []):
		var tag := String(tag_value)
		if not state.tags.has(tag):
			state.tags.append(tag)
	state.gold = 750
	_add_hoard_item(state, "glowing_ring", 0)
	_add_hoard_item(state, "stormcaller_spear", 1)
	_add_hoard_item(state, "dragon_scale", 2)
	_add_hoard_item(state, "dragon_scale", 3)
	_add_hoard_item(state, "dragon_scale", 4)
	simulation.register_character(state)
	if simulation.get_character(DRAGON_ID) == null:
		return {"ok":false,"reason":"dragon_registration_failed"}
	return {
		"ok":true,
		"spawned":true,
		"state":state,
		"profile":profile,
		"site_hex":site_hex,
		"status_message":"Ashveil, an ember-scaled young dragon, emerges from the lair. The dragon is hostile; its hoard remains with it until it is defeated."
	}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled":true,"ok":false,"reason":"missing_campaign_journal"}
	match choice_id:
		"millbrook_dragon_topic":
			return {"handled":true,"ok":true,"dialogue":{
				"speaker":"Petra Hollis",
				"text":"You've heard, then. Something's nested out east in the high rocks — nobody's seen it up close and lived to draw it proper, but we've seen what it leaves behind. The Aldric barn's a scorch mark now. We've lost more sheep than I can count to something swooping down out of a clear sky. Whatever it is, it's not natural-sized, and it is not friendly.",
				"choices":[{"id":"millbrook_dragon_accept","label":"I'll go kill it."},{"id":"millbrook_dragon_leave","label":"That's not my problem."}]
			}}
		"millbrook_dragon_house":
			return {"handled":true,"ok":true,"dialogue":{
				"speaker":"Petra Hollis",
				"text":"Then you know more than I care to. Keep whatever you found to yourself, if you can.",
				"choices":[{"id":"millbrook_dragon_leave","label":"Noted."}]
			}}
		"millbrook_dragon_accept":
			return _start_quest(simulation)
		"millbrook_dragon_status":
			return {"handled":true,"ok":true,"dialogue":{
				"speaker":"Petra Hollis",
				"text":"Please tell me you're not going up there without a real plan. Ashveil's no wolf pack — that thing burned the Aldric barn to cinders and carried off half our flock in one night, and it barely noticed we were there at all. I marked the direction on your map. That's the most I can do for you.",
				"choices":[{"id":"millbrook_dragon_leave","label":"I'll be careful."}]
			}}
		"millbrook_dragon_report_kill":
			return _complete_quest(simulation)
		"millbrook_dragon_completed":
			return {"handled":true,"ok":true,"dialogue":{
				"speaker":"Petra Hollis",
				"text":"The valley owes you a debt. Take care on the road.",
				"choices":[{"id":"millbrook_dragon_leave","label":"Take care, Petra."}]
			}}
		"millbrook_dragon_leave":
			return {"handled":true,"ok":true,"close":true}
	return {"handled":false}


static func _start_quest(simulation: WorldSimulation) -> Dictionary:
	var started: Dictionary = simulation.campaign_journal.start_quest(QUEST_ID)
	if not bool(started.get("ok", false)):
		return _failure("Petra's dragon hunt could not be started.")
	simulation.campaign_journal.set_world_flag("millbrook_dragon_lair_revealed", true)
	simulation.campaign_journal.record_decision(QUEST_ID, "lair_reveal_radius", "10")
	var dragon := simulation.get_character(DRAGON_ID)
	if dragon != null and not dragon.alive:
		var completed := _complete_quest(simulation)
		completed["quest_started"] = true
		return completed
	return {
		"handled":true,
		"ok":true,
		"quest_started":true,
		"dialogue":{
			"speaker":"Petra Hollis",
			"text":"Brave, or mad — we'll see which. I've marked roughly where the smoke rises from, out past the ridgeline. Understand me: this isn't a bandit or a hungry wolf. Whole villages have burned to things smaller than what's living up there. Go in with everything you've got, or don't go at all.",
			"choices":[{"id":"millbrook_dragon_leave","label":"Understood."}]
		},
		"status_message":"The Ashveil hunt is active."
	}


static func _complete_quest(simulation: WorldSimulation) -> Dictionary:
	var journal = simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	var dragon := simulation.get_character(DRAGON_ID)
	if player == null or dragon == null or dragon.alive:
		return _failure("Ashveil has not been defeated.")
	if String(journal.quest_state(QUEST_ID).get("status", "")) != "active":
		return _failure("Petra has not yet given you the Ashveil hunt.")
	journal.set_objective_progress(QUEST_ID, OBJECTIVE_ID, 1.0)
	journal.record_decision(QUEST_ID, "resolution", "ashveil_slain")
	var completed: Dictionary = journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return _failure("Ashveil is dead, but the quest could not be closed.")
	journal.adjust_npc_reputation(PETRA_ID, 50.0, 40.0, "Slayed Ashveil and saved Millbrook")
	journal.adjust_faction_reputation("silverhart_kingdom", 50.0, 40.0, "Slayed Ashveil and saved Millbrook")
	journal.set_world_flag("millbrook_dragon_resolved", true)
	simulation.action_committed.emit(SimulationEvent.new("quest_completed", player.id, QUEST_ID, {"resolution":"ashveil_slain","dragon_id":DRAGON_ID}))
	return {
		"handled":true,
		"ok":true,
		"quest_completed":true,
		"status_message":"Gods above. You actually did it. I don't know how Millbrook thanks someone for that, but I'll make sure it does — and the crown will hear Ashveil's dead by nightfall, one way or another. Whatever you carried out of that cave, you earned every coin of it."
	}


static func _ashveil_profile(character_registry: Campaign2CharacterDefinitionRegistry) -> Dictionary:
	var template := character_registry.get_monster_template("dragon_young")
	if template.is_empty():
		return {}
	var skills: Dictionary = template.get("skills", {}).duplicate(true)
	return {
		"id":DRAGON_ID,
		"name":DRAGON_NAME,
		"title":"the Ember-Scaled",
		"monster_type":"dragon_young",
		"monster_template":template,
		"profile_kind":"monster_npc",
		"base_hp":int(template.get("base_hp", 70)),
		"exp_value":int(template.get("exp_value", 1500)),
		"custom_skills":skills,
		"custom_equipment":[],
		"known_spells":["dragon_breath"],
		"source_tags":["millbrook_dragon","stationary"],
		"side":"enemy",
		"is_flying":true,
		"creature_size":2
	}


static func _add_hoard_item(state: CharacterState, item_id: String, index: int) -> void:
	var item := ITEM_CATALOG.create_instance(item_id, "ashveil_hoard_%d" % index)
	if item.is_empty():
		push_warning("Ashveil's source hoard references missing item %s." % item_id)
		return
	state.add_inventory_item(item)


static func _find_spawn_hex(simulation: WorldSimulation, site_hex: Vector2i) -> Vector2i:
	var candidates: Array[Vector2i] = [
		site_hex,
		site_hex + Vector2i(1, 0),
		site_hex + Vector2i(0, 1),
		site_hex + Vector2i(-1, 1),
		site_hex + Vector2i(-1, 0),
		site_hex + Vector2i(0, -1),
		site_hex + Vector2i(1, -1)
	]
	for candidate in candidates:
		if not simulation.occupied_hexes.has(candidate):
			return candidate
	return Vector2i(2147483647, 2147483647)


static func _hex_distance(a: Vector2i, b: Vector2i) -> int:
	return int((absi(a.x - b.x) + absi(a.x + a.y - b.x - b.y) + absi(a.y - b.y)) / 2)


static func _failure(message: String) -> Dictionary:
	return {"handled":true,"ok":false,"reason":"invalid_millbrook_dragon_action","status_message":message}
