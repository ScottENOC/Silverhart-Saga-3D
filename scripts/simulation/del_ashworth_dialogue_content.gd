class_name DelAshworthDialogueContent
extends RefCounted
## Source-faithful Thieves' Guild fence conversation for Del Ashworth.
## The source's tunnel-reveal and Sunken Cache options are intentionally not
## exposed until their continuous-world and stealth-quest consequences exist.

const NPC_ID := "del_ashworth_human_male"
const FACTION_ID := "thieves_guild"
const BASE_MERCHANT_ID := "del_ashworth"
const MEMBER_MERCHANT_ID := "del_ashworth_member"


static func dialogue_for_npc(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var standing := simulation.campaign_journal.faction_standing(FACTION_ID)
	if standing < 0.0:
		return {
			"speaker": "Del Ashworth",
			"text": "You're not welcome here. Corvin's word, not mine — take it up with him if you've got a death wish.",
			"choices": [{"id": "conversation_end", "label": "...", "text": ""}]
		}

	var has_heavy_rogue := _party_max_class_level(simulation, "rogue") >= 3
	if standing < 20.0:
		var guarded_text := "I don't know you. Whatever you're after, you won't find it from me."
		if has_heavy_rogue:
			guarded_text = "I don't know you. But I know the look — you've spent real time in this trade. Doesn't buy you anything here, though."
		return {
			"speaker": "Del Ashworth",
			"text": guarded_text,
			"choices": [{"id": "conversation_end", "label": "Fair enough.", "text": ""}]
		}

	var member := standing >= 50.0
	var greeting := "Keep your voice down. I don't ask where coin comes from, and you don't ask where my stock comes from."
	if member:
		greeting = "Corvin vouches for you now. Good — that means you actually get to see what I keep in the back."
		if has_heavy_rogue:
			greeting = "Corvin vouches for you now, and honestly, he didn't need to sell me on it — anyone can see you've done this before. Good, that means you actually get to see what I keep in the back."
	return {
		"speaker": "Del Ashworth",
		"text": greeting,
		"choices": [
			{"id": "del_ashworth_open_shop", "label": "Show me what you've got.", "text": ""},
			{"id": "conversation_end", "label": "Just passing through.", "text": ""}
		]
	}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	if choice_id == "del_ashworth_open_shop":
		var merchant_id := MEMBER_MERCHANT_ID if simulation.campaign_journal.faction_standing(FACTION_ID) >= 50.0 else BASE_MERCHANT_ID
		return {
			"handled": true,
			"ok": true,
			"open_merchant": true,
			"merchant_id": merchant_id
		}
	if choice_id == "conversation_end":
		return {"handled": true, "ok": true, "close": true}
	return {"handled": false, "ok": false, "reason": "unknown_choice"}


static func _party_max_class_level(simulation: WorldSimulation, class_id: String) -> int:
	var maximum := 0
	var player := simulation.get_character(simulation.player_character_id)
	if player != null:
		maximum = maxi(maximum, int(player.class_levels.get(class_id, 0)))
	for member in simulation.party_members():
		if member != null:
			maximum = maxi(maximum, int(member.class_levels.get(class_id, 0)))
	return maximum
