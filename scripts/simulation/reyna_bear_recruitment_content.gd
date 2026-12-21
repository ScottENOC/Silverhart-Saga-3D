class_name ReynaBearRecruitmentContent
extends RefCounted
## Source-authored, deadline-free Reyna recruitment encounter.
## The world adapter registers the neutral bear as a stable simulation character;
## this module owns dialogue and recruitment, not its map position or combat.

const BEAR_ID := "grain_raiding_bear"
const REYNA_ID := "companion_reyna_fletcher"
const COMPANION_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")

static func conversation(simulation: WorldSimulation, character_id: String) -> Dictionary:
	if simulation == null:
		return {}
	var bear := simulation.get_character(BEAR_ID)
	if bear == null:
		return {
			"speaker": "Reyna Fletcher",
			"text": "Reyna is keeping watch over the farm fields, following the grain-raider's trail.",
			"choices": [{"id":"continue","label":"I'll leave you to it."}]
		}
	var companion_id := character_id if not character_id.is_empty() else REYNA_ID
	if bear.alive:
		return {
			"speaker": "Reyna Fletcher",
			"text": "Careful — there's a bear gone bold, raiding the grain stores at night. I've been tracking it a few days now. Help me finish it and I might just travel on with you afterward.",
			"choices": [
				{"id":"reyna_bear_help","label":"I'll help.","companion_id":companion_id},
				{"id":"reyna_bear_decline","label":"Not my business.","companion_id":companion_id}
			]
		}
	return {
		"speaker": "Reyna Fletcher",
		"text": "That's the last of it dead, then. Good riddance — it's cost Old Mac more grain than he can spare. I owe you for the help. I've been meaning to travel further than these woods for a while now — mind the company?",
		"choices": [
			{"id":"reyna_bear_recruit","label":"Join me.","companion_id":companion_id},
			{"id":"reyna_bear_later","label":"Not right now.","companion_id":companion_id}
		]
	}


static func resolve_choice(simulation: WorldSimulation, choice: Dictionary) -> Dictionary:
	if simulation == null:
		return {"handled":true,"ok":false,"reason":"missing_simulation"}
	var choice_id := String(choice.get("id", ""))
	match choice_id:
		"reyna_bear_help", "reyna_bear_decline", "reyna_bear_later":
			return {"handled":true,"ok":true,"close":true,"action":"none"}
		"reyna_bear_recruit":
			var bear := simulation.get_character(BEAR_ID)
			if bear == null or bear.alive:
				return _failure("The grain-raiding bear must be defeated before Reyna can join.")
			var character_id := String(choice.get("companion_id", REYNA_ID))
			var recruited := COMPANION_CONTENT.recruit_staged_companion(simulation, character_id)
			if not bool(recruited.get("ok", false)):
				return _failure("Reyna cannot join just now: %s." % String(recruited.get("reason", "recruitment_failed")).replace("_", " "))
			return {
				"handled":true,
				"ok":true,
				"close":true,
				"action":"companion_recruited",
				"character_id":character_id,
				"name":String(recruited.get("name", "Reyna Fletcher"))
			}
		_:
			return {"handled":false}


static func _failure(message: String) -> Dictionary:
	return {
		"handled":true,
		"ok":false,
		"dialogue":{
			"speaker":"Reyna Fletcher",
			"text":message,
			"choices":[{"id":"continue","label":"Understood."}]
		}
	}
