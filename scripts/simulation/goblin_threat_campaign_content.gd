class_name GoblinThreatCampaignContent
extends RefCounted
## Source-authored Skarn-tooth campaign dialogue and Chief Skarnub's persistent
## relationship hooks. Scene nodes and resource mutation stay in the caller.

const QUEST_ID := "goblin_threat"
const MINE_RAID_QUEST_ID := "goblin_mine_raid"
const GREENSKIN_SPY_QUEST_ID := "greenskin_spy"
const CHIEF_ID := "chief_skarnub"
const GIFT_EVENT_KEY := "skarnub:gift:60_gold"
const GIFT_COST := 60
const FACTION_SIMULATION_SCRIPT = preload("res://scripts/simulation/campaign_faction_simulation.gd")
const COMPANION_RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const PERSISTENT_RELATIONSHIP_STORE = preload("res://scripts/simulation/persistent_character_relationship_store.gd")

const OPENING_GREETING := "Another human, come to gawk or to fight? Speak quick."
const GIFT_RESPONSE := "Huh. Didn't expect that. Maybe you're not just another human come to run us off."
const TRUSTED_STAY_RESPONSE := "You've shown good faith. You don't have to leave this land to us — stay, if that's what you want."
const HIGH_STANDING_DIPLOMACY := "You've done right by us. Truth told, this land's more trouble than it's worth — humans always come eventually. Guarantee us safe passage and supplies, and we'll move on. No more blood spilled, on either side."

static func quest_definition() -> Dictionary:
	return {
		"id":QUEST_ID,
		"title":"The Skarn-tooth Tribe",
		"giver":"Elder Marta Wynfield",
		"description":"Resolve the threat posed by the Skarn-tooth tribe.",
		"objectives":[{"id":"resolved","description":"Resolve the Skarn-tooth threat to Hollowmere.","target":1.0,"required":true}]
	}


func chief_greeting(relationships: PersistentCharacterRelationshipState, context: Dictionary) -> Dictionary:
	if relationships == null:
		return {"ok":false,"reason":"missing_relationship_state"}
	var quest_resolution := str(context.get("quest_resolution", ""))
	if not quest_resolution.is_empty() and quest_resolution != "goblin_alliance":
		return _conversation("We have nothing left to discuss.", [{"id":"skarnub_leave","label":"..."}])
	if quest_resolution == "goblin_alliance":
		return _alliance_greeting(context)
	var options: Array[Dictionary] = []
	if relationships.has_recorded_event(CHIEF_ID, GIFT_EVENT_KEY):
		options.append({"id":"skarnub_offer_alliance","label":"You don't have to leave. Stay.","kind":"goblin_alliance_offer"})
	else:
		options.append({"id":"skarnub_gift_60_gold","label":"Offer him a 60-gold gift.","kind":"goblin_chief_gift"})
	options.append({"id":"skarnub_offer_favour","label":"I could help you, for the right price.","kind":"goblin_favour_offer"})
	options.append({"id":"skarnub_read_chief","label":"Try to read him.","kind":"relationship_read"})
	options.append({"id":"skarnub_threaten","label":"Leave this land, or face us.","kind":"threat"})
	options.append({"id":"skarnub_leave","label":"Just looking.","kind":"leave"})
	if float(context.get("goblin_standing", 0.0)) >= 40.0:
		return _conversation(HIGH_STANDING_DIPLOMACY, [
			{"id":"skarnub_offer_diplomacy","label":"Agreed. Take what you need and go.","kind":"goblin_diplomacy_offer"},
			{"id":"skarnub_leave","label":"Not yet.","kind":"leave"}
		])
	return _conversation(OPENING_GREETING, options)


func give_chief_gift(relationships: PersistentCharacterRelationshipState, player_gold: int) -> Dictionary:
	if relationships == null:
		return {"ok":false,"reason":"missing_relationship_state"}
	if relationships.has_recorded_event(CHIEF_ID, GIFT_EVENT_KEY):
		return {"ok":false,"reason":"gift_already_given","gold_remaining":player_gold}
	if player_gold < GIFT_COST:
		return {"ok":false,"reason":"insufficient_gold","gold_required":GIFT_COST,"gold_remaining":player_gold}
	var updated := relationships.record_event(CHIEF_ID, GIFT_EVENT_KEY, {"familiarity":2,"trust":20})
	if updated.is_empty():
		return {"ok":false,"reason":"relationship_update_failed","gold_remaining":player_gold}
	return {
		"ok":true,
		"gifted":true,
		"gold_spent":GIFT_COST,
		"gold_remaining":player_gold - GIFT_COST,
		"relationship":updated,
		"speaker":"Chief Skarnub",
		"text":GIFT_RESPONSE,
		"unlocked_choice":"skarnub_offer_alliance"
	}


func begin_favour_negotiation(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_campaign_journal"}
	if not journal.quest_definitions.has(QUEST_ID):
		var registered := journal.register_quest_definition(quest_definition())
		if not bool(registered.get("ok", false)):
			return registered
	if not journal.quests.has(QUEST_ID):
		var started := journal.start_quest(QUEST_ID)
		if not bool(started.get("ok", false)):
			return started
	return {
		"ok":true,
		"speaker":"Chief Skarnub",
		"text":"Hah. A human with sense. Bring me what I ask, and we'll get along fine.",
		"choices":[{"id":"skarnub_offer_favours","label":"What do you need?","kind":"goblin_favour_menu"}]
	}


static func mine_raid_quest_definition() -> Dictionary:
	return {
		"id": MINE_RAID_QUEST_ID,
		"title": "A Favor for the Tribe",
		"giver": "Chief Skarnub",
		"description": "Help the Skarn-tooth tribe raid Emberlode's gold mine.",
		"objectives": [{"id": "raid_emberlode", "description": "Lead the Skarn-tooth raiding party against Emberlode.", "target": 1.0, "required": true}]
	}


static func register_mine_raid_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_campaign_journal"}
	if journal.quest_definitions.has(MINE_RAID_QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(mine_raid_quest_definition())


static func begin_mine_raid(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	var threat := journal.quest_state(QUEST_ID)
	if String(threat.get("status", "")) != "completed" or String(threat.get("decisions", {}).get("resolution", "")) != "goblin_alliance":
		return {"ok": false, "reason": "goblin_alliance_required"}
	if not journal.quest_state(MINE_RAID_QUEST_ID).is_empty():
		return {"ok": false, "reason": "mine_raid_already_started"}
	var registered := register_mine_raid_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	var started := journal.start_quest(MINE_RAID_QUEST_ID)
	if not bool(started.get("ok", false)):
		return started
	return {"ok": true, "quest_started": true, "quest_id": MINE_RAID_QUEST_ID}


static func resolve_mine_raid(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {"ok": false, "reason": "missing_player"}
	var state := journal.quest_state(MINE_RAID_QUEST_ID)
	if String(state.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_not_active"}
	var decision := journal.record_decision(MINE_RAID_QUEST_ID, "resolution", "raid_mine")
	if not bool(decision.get("ok", false)):
		return decision
	var progress := journal.set_objective_progress(MINE_RAID_QUEST_ID, "raid_emberlode", 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	var completed := journal.complete_quest(MINE_RAID_QUEST_ID)
	if not bool(completed.get("ok", false)):
		return completed
	journal.adjust_faction_reputation("goblin_tribe", 15.0, 15.0, "Helped Skarn-tooth raid Emberlode")
	journal.adjust_faction_reputation("silverhart_kingdom", -15.0, 15.0, "Helped Skarn-tooth raid Emberlode")
	journal.adjust_region_stat("emberlode", "security", -20.0, "Skarn-tooth raid on Emberlode")
	journal.adjust_region_stat("emberlode", "prosperity", -25.0, "Skarn-tooth raid on Emberlode")
	journal.world_flags["emberlode_raided"] = true
	player.gold += 60
	player.experience += 50
	var companion_relationships := COMPANION_RUNTIME_STORE.relationship_state_for(simulation)
	var aldric_change := companion_relationships.record_event(
		"ser_aldric_thorne",
		"goblin_mine_raid:aldric_attitude",
		{"approval": -15.0},
		"Helped goblins raid a mining camp for plunder"
	)
	if not bool(aldric_change.get("ok", false)):
		return {"ok": false, "reason": "aldric_relationship_update_failed"}
	return {
		"ok": true,
		"quest_completed": true,
		"rewards": {"gold": 60, "experience": 50},
		"world_effects": {"emberlode_raided": true},
		"status_message": "You lead a raiding party down the west road. Emberlode's strongbox and ore stores are picked clean before anyone can raise the alarm. (+60 gold)"
	}


func dialogue_for_allied_chief(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var threat := journal.quest_state(QUEST_ID)
	if String(threat.get("status", "")) != "completed" or String(threat.get("decisions", {}).get("resolution", "")) != "goblin_alliance":
		return {}
	var mine := journal.quest_state(MINE_RAID_QUEST_ID)
	var spy := journal.quest_state("greenskin_spy")
	var context := {
		"quest_resolution": "goblin_alliance",
		"mine_raid_started": String(mine.get("status", "")) == "active",
		"mine_raid_completed": String(mine.get("status", "")) == "completed",
		"goblin_scout_note_read": bool(journal.world_flags.get("goblin_scout_note_read", false)),
		"greenskin_spy_started": not spy.is_empty(),
		"greenskin_spy_completed": String(spy.get("status", "")) == "completed"
	}
	return chief_greeting(PersistentCharacterRelationshipState.new(), context)


## Build the live chief conversation from authoritative campaign and relationship state.
## The same persistent relationship store is used by the save/load bridge.
func dialogue_for_chief(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var journal := simulation.campaign_journal
	var threat := journal.quest_state(QUEST_ID)
	var resolution := str(threat.get("decisions", {}).get("resolution", ""))
	if resolution == "goblin_alliance":
		return dialogue_for_allied_chief(simulation)
	var relationships := PERSISTENT_RELATIONSHIP_STORE.state_for(simulation)
	var dialogue := chief_greeting(relationships, {
		"quest_resolution": resolution,
		"goblin_standing": journal.faction_standing("goblin_tribe")
	})
	if bool(dialogue.get("ok", false)):
		dialogue["handled"] = true
	return dialogue


## Resolve every non-allied Chief Skarnub dialogue branch. Resource mutation is
## limited to authoritative simulation/journal state; scene presentation is
## returned as dialogue, status and effect descriptors.
func resolve_chief_dialogue_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": true, "ok": false, "reason": "missing_campaign"}
	var journal := simulation.campaign_journal
	var relationships := PERSISTENT_RELATIONSHIP_STORE.state_for(simulation)
	match choice_id:
		"skarnub_leave":
			return {"handled": true, "ok": true, "close": true}
		"skarnub_offer_favour":
			var negotiation := begin_favour_negotiation(journal)
			if not bool(negotiation.get("ok", false)):
				return {"handled": true, "ok": false, "reason": str(negotiation.get("reason", "negotiation_failed"))}
			return {"handled": true, "ok": true, "dialogue": {
				"speaker": "Chief Skarnub",
				"text": str(negotiation.get("text", "")),
				"choices": negotiation.get("choices", [])
			}, "quest_started": true}
		"skarnub_offer_favours":
			return {"handled": true, "ok": true, "dialogue": {
				"speaker": "Chief Skarnub",
				"text": "Plenty a human could do for us, if they've the stomach for it.",
				"choices": favour_options(journal.faction_standing("goblin_tribe"))
			}}
		"skarnub_gift_60_gold":
			var player := simulation.get_character(simulation.player_character_id)
			if player == null:
				return {"handled": true, "ok": false, "reason": "missing_player"}
			var gift := give_chief_gift(relationships, player.gold)
			if not bool(gift.get("ok", false)):
				var failure_text := "You don't have the 60 gold Skarnub expects." if str(gift.get("reason", "")) == "insufficient_gold" else "Skarnub has already accepted your gift."
				return {"handled": true, "ok": false, "reason": str(gift.get("reason", "gift_failed")), "dialogue": {
					"speaker": "Chief Skarnub", "text": failure_text,
					"choices": [{"id": "skarnub_leave", "label": "Understood."}]
				}}
			player.gold = int(gift.get("gold_remaining", player.gold))
			simulation.action_committed.emit(SimulationEvent.new("npc_gift_given", player.id, CHIEF_ID, {"gold_spent": GIFT_COST, "event_key": GIFT_EVENT_KEY}))
			return {"handled": true, "ok": true, "gold_spent": GIFT_COST, "status_message": "You give Chief Skarnub 60 gold.", "dialogue": dialogue_for_chief(simulation)}
		"skarnub_read_chief":
			var read := read_chief(relationships)
			if not bool(read.get("ok", false)):
				return {"handled": true, "ok": false, "reason": str(read.get("reason", "relationship_unavailable"))}
			return {"handled": true, "ok": true, "dialogue": {
				"speaker": "Chief Skarnub", "text": str(read.get("text", "")),
				"choices": [{"id": "skarnub_leave", "label": "Walk away."}]
			}}
		"skarnub_threaten":
			return {"handled": true, "ok": true, "close": true, "status_message": "Chief Skarnub bares his teeth. \"Face us, then — see how far that gets you.\""}
		"skarnub_offer_alliance":
			var alliance := resolve_threat(journal, "goblin_alliance", relationships)
			return _chief_resolution_result(simulation, alliance, "The Skarn-tooth tribe stays, with your blessing.")
		"skarnub_offer_diplomacy":
			var diplomacy := resolve_threat(journal, "goblin_diplomacy", relationships)
			return _chief_resolution_result(simulation, diplomacy, "The Skarn-tooth tribe breaks camp and moves on.")
		_:
			if choice_id.begins_with("skarnub_favour_"):
				var favour := choice_id.trim_prefix("skarnub_favour_")
				var favour_result := resolve_favour(journal, favour)
				if not bool(favour_result.get("ok", false)):
					return {"handled": true, "ok": false, "reason": str(favour_result.get("reason", "favour_failed"))}
				var effects: Dictionary = favour_result.get("effects", {})
				var message := str(effects.get("message", "You complete the favour for Chief Skarnub."))
				return {
					"handled": true, "ok": true,
					"quest_completed": str(favour_result.get("resolution", "")) == "betrayal",
					"status_message": message,
					"world_effects": _world_effects_from_campaign_effects(effects),
					"campaign_effects": effects.duplicate(true),
					"resolution": str(favour_result.get("resolution", "")),
					"dialogue": dialogue_for_chief(simulation) if str(favour_result.get("resolution", "")) == "betrayal" else {}
				}
	return {"handled": false}


func _chief_resolution_result(simulation: WorldSimulation, resolution_result: Dictionary, message: String) -> Dictionary:
	if not bool(resolution_result.get("ok", false)):
		return {"handled": true, "ok": false, "reason": str(resolution_result.get("reason", "resolution_failed"))}
	if not bool(resolution_result.get("applied", false)):
		return {"handled": true, "ok": true, "quest_completed": false, "status_message": "The tribe's fate has already been decided."}
	var effects: Dictionary = resolution_result.get("effects", {})
	var world_effects := _world_effects_from_campaign_effects(effects)
	return {
		"handled": true, "ok": true, "quest_completed": true,
		"status_message": str(effects.get("message", message)),
		"world_effects": world_effects,
		"campaign_effects": effects.duplicate(true),
		"resolution": str(resolution_result.get("resolution", "")),
		"dialogue": dialogue_for_chief(simulation)
	}


static func _world_effects_from_campaign_effects(effects: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in ["region_security", "region_prosperity"]:
		if effects.has(key):
			result[key] = effects[key].duplicate(true)
	if effects.has("emberlode_raided"):
		result["emberlode_raided"] = bool(effects.get("emberlode_raided", false))
	return result


func resolve_mine_raid_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	match choice_id:
		"skarnub_start_mine_raid":
			var started := begin_mine_raid(simulation)
			return {"handled": true, "ok": bool(started.get("ok", false)), "quest_started": bool(started.get("quest_started", false)), "status_message": "Quest added: A Favor for the Tribe." if bool(started.get("ok", false)) else "", "reason": String(started.get("reason", ""))}
		"skarnub_resolve_mine_raid":
			var resolved := resolve_mine_raid(simulation)
			return {"handled": true, "ok": bool(resolved.get("ok", false)), "quest_completed": bool(resolved.get("quest_completed", false)), "status_message": "Quest complete: A Favor for the Tribe." if bool(resolved.get("ok", false)) else "", "world_effects": resolved.get("world_effects", {}), "reason": String(resolved.get("reason", ""))}
		_:
			return {"handled": false}


static func greenskin_spy_quest_definition() -> Dictionary:
	return {
		"id": GREENSKIN_SPY_QUEST_ID,
		"title": "A Hand on the Inside",
		"giver": "Chief Skarnub",
		"description": "Help the greenskin warband take Northwatch Fort.",
		"objectives": [{"id": "capture_northwatch_fort", "description": "Help the greenskin warband capture Northwatch Fort.", "target": 1.0, "required": true}]
	}


static func register_greenskin_spy_definition(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_campaign_journal"}
	if journal.quest_definitions.has(GREENSKIN_SPY_QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(greenskin_spy_quest_definition())


static func begin_greenskin_spy(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	var threat := journal.quest_state(QUEST_ID)
	if String(threat.get("status", "")) != "completed" or String(threat.get("decisions", {}).get("resolution", "")) != "goblin_alliance":
		return {"ok": false, "reason": "goblin_alliance_required"}
	if not bool(journal.world_flags.get("goblin_scout_note_read", false)):
		return {"ok": false, "reason": "scout_note_required"}
	if String(journal.quest_state(MINE_RAID_QUEST_ID).get("status", "")) != "completed":
		return {"ok": false, "reason": "mine_raid_required"}
	var current := journal.quest_state(GREENSKIN_SPY_QUEST_ID)
	if String(current.get("status", "")) == "active":
		return {"ok": true, "already_started": true, "quest_id": GREENSKIN_SPY_QUEST_ID}
	if String(current.get("status", "")) == "completed":
		return {"ok": true, "already_completed": true, "quest_id": GREENSKIN_SPY_QUEST_ID}
	var registered := register_greenskin_spy_definition(journal)
	if not bool(registered.get("ok", false)):
		return registered
	var started := journal.start_quest(GREENSKIN_SPY_QUEST_ID)
	if not bool(started.get("ok", false)):
		return started
	journal.world_flags["greenskin_spy_started"] = true
	journal.world_flags["player_aiding_greenskins"] = true
	return {"ok": true, "quest_started": true, "quest_id": GREENSKIN_SPY_QUEST_ID}


## Called by the Northwatch world/battle adapter after the siege resolves.
## The campaign layer owns quest state and the source's faction/region fallout;
## the adapter remains responsible for determining the actual battle outcome.
static func resolve_greenskin_spy_siege_outcome(simulation: WorldSimulation, outcome: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var journal := simulation.campaign_journal
	if outcome != "fort_fallen":
		return {"ok": true, "applied": false, "reason": "greenskins_did_not_capture_fort"}
	if not bool(journal.world_flags.get("player_aiding_greenskins", false)):
		return {"ok": false, "reason": "player_not_aiding_greenskins"}
	var state := journal.quest_state(GREENSKIN_SPY_QUEST_ID)
	if String(state.get("status", "")) == "completed":
		return {"ok": true, "applied": false, "already_completed": true}
	if String(state.get("status", "")) != "active":
		return {"ok": false, "reason": "greenskin_spy_not_active"}
	var decision := journal.record_decision(GREENSKIN_SPY_QUEST_ID, "resolution", "fort_fallen")
	if not bool(decision.get("ok", false)):
		return decision
	var progress := journal.set_objective_progress(GREENSKIN_SPY_QUEST_ID, "capture_northwatch_fort", 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	var completed := journal.complete_quest(GREENSKIN_SPY_QUEST_ID)
	if not bool(completed.get("ok", false)):
		return completed
	journal.world_flags["northwatch_taken_by_greenskins"] = true
	journal.adjust_faction_reputation("orc_raiders", 15.0, 15.0, "Northwatch fell to the greenskin assault")
	journal.adjust_region_stat("aldervale", "security", -15.0, "Northwatch fell to the greenskin assault")
	return {
		"ok": true,
		"applied": true,
		"quest_completed": true,
		"resolution": "fort_fallen",
		"world_effects": {"northwatch_taken_by_greenskins": true},
		"status_message": "Northwatch has fallen to the greenskins."
	}


func resolve_greenskin_spy_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	match choice_id:
		"skarnub_start_spy":
			var started := begin_greenskin_spy(simulation)
			return {"handled": true, "ok": bool(started.get("ok", false)), "quest_started": bool(started.get("quest_started", false)), "status_message": "Quest started: A Hand on the Inside." if bool(started.get("ok", false)) else "", "reason": String(started.get("reason", ""))}
		"skarnub_spy_status":
			return {"handled": true, "ok": true, "close": true}
		_:
			return {"handled": false}


func favour_options(goblin_standing: float) -> Array[Dictionary]:
	var options: Array[Dictionary] = [
		{"id":"skarnub_favour_scout","label":"Scout the human village's patrols for you.","kind":"goblin_favour","favour":"scout"},
		{"id":"skarnub_favour_steal","label":"\"Borrow\" supplies from the farm to the south.","kind":"goblin_favour","favour":"steal"},
		{"id":"skarnub_favour_raid_mine","label":"Help you raid the mining camp down the west road for its shinies.","kind":"goblin_favour","favour":"raid_mine"}
	]
	if goblin_standing >= 25.0:
		options.append({"id":"skarnub_favour_raid","label":"Help you take the fight to Hollowmere itself.","kind":"goblin_favour","favour":"raid"})
	options.append({"id":"skarnub_leave","label":"Actually, never mind.","kind":"leave"})
	return options


func read_chief(relationships: PersistentCharacterRelationshipState) -> Dictionary:
	if relationships == null:
		return {"ok":false,"reason":"missing_relationship_state"}
	var relationship := relationships.snapshot(CHIEF_ID)
	if relationship.is_empty():
		return {"ok":false,"reason":"unknown_chief"}
	var trust := int(relationship.get("trust", 0))
	var text := "Skarnub watches you carefully. He is weighing whether you are a threat, a useful tool, or both."
	if trust >= 20:
		text = "The chief's suspicion has eased. He still measures every word, but he now believes you may be useful to his tribe."
	return {"ok":true,"speaker":"Chief Skarnub","text":text,"relationship":relationship}



## Resolve one of the mutually exclusive campaign outcomes. Reputation changes
## are applied to CampaignJournal here; scene-level consequences are returned
## as descriptors for the campaign runtime to enact exactly once.
func resolve_threat(journal: CampaignJournal, resolution: String, relationships: PersistentCharacterRelationshipState = null) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_campaign_journal"}
	var outcomes := {
		"goblin_diplomacy":{
			"kingdom":-10.0,"goblin":15.0,
			"effects":{"region_security":{"hollowmere":8},"experience":150,"rescue_aldric":true,"aldric_attitude":-10,"message":"The Skarn-tooth tribe breaks camp and moves on."}
		},
		"goblin_alliance":{
			"kingdom":-20.0,"goblin":25.0,
			"effects":{"region_security":{"hollowmere":-10},"experience":100,"rescue_aldric":true,"aldric_attitude":-20,"message":"The Skarn-tooth tribe stays, with your blessing."}
		},
		"assault":{
			"kingdom":20.0,"goblin":-30.0,
			"effects":{"region_security":{"hollowmere":15},"experience":300,"rescue_aldric":true,"aldric_attitude":25,"message":"With Chief Skarnub fallen and the camp broken, the threat is over."}
		},
		"stealth_succession":{
			"kingdom":15.0,"goblin":5.0,
			"effects":{"region_security":{"hollowmere":12},"experience":250,"rescue_aldric":true,"aldric_attitude":20,"message":"Under Nix's lead, the tribe leaves the area peacefully."}
		},
		"betrayal":{
			"kingdom":-60.0,"goblin":30.0,
			"effects":{"region_security":{"hollowmere":-30},"region_prosperity":{"hollowmere":-30},"aldric_attitude":0,"aldric_leaves_if_recruited":true,"message":"You lead the goblins toward Hollowmere. There is no going back."}
		}
	}
	if not outcomes.has(resolution):
		return {"ok":false,"reason":"unknown_resolution"}
	if resolution == "goblin_diplomacy" and journal.faction_standing("goblin_tribe") < 40.0:
		return {"ok":false,"reason":"insufficient_goblin_standing","required":40}
	if resolution == "goblin_alliance" and (relationships == null or not relationships.has_recorded_event(CHIEF_ID, GIFT_EVENT_KEY)):
		return {"ok":false,"reason":"chief_gift_required"}
	var started := _ensure_threat_quest_started(journal)
	if not bool(started.get("ok", false)):
		return started
	var current := journal.quest_state(QUEST_ID)
	var decisions: Dictionary = current.get("decisions", {})
	if String(current.get("status", "")) == "completed":
		return {"ok":true,"applied":false,"reason":"already_resolved","resolution":String(decisions.get("resolution", ""))}
	var recorded := journal.record_decision(QUEST_ID, "resolution", resolution)
	if not bool(recorded.get("ok", false)):
		return recorded
	var progress := journal.set_objective_progress(QUEST_ID, "resolved", 1.0)
	if not bool(progress.get("ok", false)):
		return progress
	var outcome: Dictionary = outcomes[resolution]
	var effects: Dictionary = outcome.get("effects", {})
	var kingdom_change := journal.adjust_faction_reputation("silverhart_kingdom", float(outcome.kingdom), 15.0, "goblin_threat:" + resolution)
	var goblin_change := FACTION_SIMULATION_SCRIPT.adjust_goblin_reputation(journal, float(outcome.goblin), 20.0, "goblin_threat:" + resolution)
	var completed := journal.complete_quest(QUEST_ID)
	if not bool(completed.get("ok", false)):
		return completed
	return {
		"ok":true,"applied":true,"resolution":resolution,
		"reputation":{"silverhart_kingdom":kingdom_change,"goblin_tribe":goblin_change},
		"effects":effects.duplicate(true)
	}


func resolve_favour(journal: CampaignJournal, favour: String) -> Dictionary:
	if journal == null:
		return {"ok":false,"reason":"missing_campaign_journal"}
	var started := _ensure_threat_quest_started(journal)
	if not bool(started.get("ok", false)):
		return started
	var quest := journal.quest_state(QUEST_ID)
	if String(quest.get("status", "")) != "active":
		return {"ok":false,"reason":"quest_not_active"}
	if favour == "raid":
		if journal.faction_standing("goblin_tribe") < 25.0:
			return {"ok":false,"reason":"insufficient_goblin_standing","required":25}
		return resolve_threat(journal, "betrayal")
	var outcomes := {
		"scout":{"goblin":10.0,"kingdom":-8.0,"knowledge":10.0,"effects":{"region_security":{"hollowmere":-4},"experience":40,"aldric_attitude":-8,"message":"You pass word of Hollowmere's patrol routes to the goblins."}},
		"steal":{"goblin":8.0,"kingdom":-5.0,"knowledge":10.0,"effects":{"region_prosperity":{"hollowmere":-5},"experience":30,"aldric_attitude":-5,"message":"You raid Old Mac's stores and bring the goods back to the tribe."}},
		"raid_mine":{"goblin":15.0,"kingdom":-15.0,"knowledge":15.0,"effects":{"region_security":{"emberlode":-20},"region_prosperity":{"emberlode":-25},"emberlode_raided":true,"player_gold":60,"experience":50,"aldric_attitude":-15,"message":"You lead the raid on Emberlode. Its strongbox and ore stores are taken."}}
	}
	if not outcomes.has(favour):
		return {"ok":false,"reason":"unknown_favour"}
	var decision_id := "favour_" + favour
	var decisions: Dictionary = quest.get("decisions", {})
	if decisions.has(decision_id):
		return {"ok":true,"applied":false,"reason":"favour_already_resolved","favour":favour}
	var recorded := journal.record_decision(QUEST_ID, decision_id, favour)
	if not bool(recorded.get("ok", false)):
		return recorded
	var outcome: Dictionary = outcomes[favour]
	var effects: Dictionary = outcome.get("effects", {})
	var goblin_change := FACTION_SIMULATION_SCRIPT.adjust_goblin_reputation(journal, float(outcome.goblin), float(outcome.knowledge), "goblin_favour:" + favour)
	var kingdom_change := journal.adjust_faction_reputation("silverhart_kingdom", float(outcome.kingdom), float(outcome.knowledge), "goblin_favour:" + favour)
	return {"ok":true,"applied":true,"favour":favour,"reputation":{"goblin_tribe":goblin_change,"silverhart_kingdom":kingdom_change},"effects":effects.duplicate(true)}


func _ensure_threat_quest_started(journal: CampaignJournal) -> Dictionary:
	if not journal.quest_definitions.has(QUEST_ID):
		var registered := journal.register_quest_definition(quest_definition())
		if not bool(registered.get("ok", false)):
			return registered
	if not journal.quests.has(QUEST_ID):
		return journal.start_quest(QUEST_ID)
	return {"ok":true,"quest_id":QUEST_ID}


func _alliance_greeting(context: Dictionary) -> Dictionary:
	var mine_completed := bool(context.get("mine_raid_completed", false))
	var mine_started := bool(context.get("mine_raid_started", false))
	var scout_note_read := bool(context.get("goblin_scout_note_read", false))
	var spy_started := bool(context.get("greenskin_spy_started", false))
	var spy_completed := bool(context.get("greenskin_spy_completed", false))
	if scout_note_read and mine_completed and not spy_started:
		return _conversation(
			"You've proven useful, human. There's a bigger prize than a mine — the warband pressing Northwatch Fort could use eyes and a hand on the inside. Help us take it, and there'll be a place for you when it falls.",
			[
				{"id":"skarnub_start_spy","label":"I'll help you take Northwatch.","kind":"start_greenskin_spy"},
				{"id":"skarnub_leave","label":"Not yet.","kind":"leave"}
			]
		)
	if spy_started and not spy_completed:
		return _conversation("Northwatch still stands. Get in there and help our warband bring it down.", [{"id":"skarnub_spy_status","label":"On it.","kind":"leave"}])
	if mine_completed:
		return _conversation("We're settled here, thanks to you. That mine haul didn't hurt either.", [{"id":"skarnub_leave","label":"Good.","kind":"leave"}])
	if not mine_started:
		return _conversation(
			"Since you've let us stay... there's a mining camp down the west road. Rich pickings, if you're willing to lead us there.",
			[
				{"id":"skarnub_start_mine_raid","label":"I'll help you raid it.","kind":"start_goblin_mine_raid"},
				{"id":"skarnub_leave","label":"Not yet.","kind":"leave"}
			]
		)
	return _conversation("Well? Are we raiding that mine or not?", [
		{"id":"skarnub_resolve_mine_raid","label":"Lead the raid now.","kind":"resolve_goblin_mine_raid"},
		{"id":"skarnub_leave","label":"Not yet.","kind":"leave"}
	])


func _conversation(body: String, choices: Array[Dictionary]) -> Dictionary:
	return {"ok":true,"speaker":"Chief Skarnub","text":body,"choices":choices.duplicate(true)}
