class_name DelAshworthDialogueContent
extends RefCounted
## Shared source-faithful fence conversation for Del Ashworth and Tessa Nightshade.
## The source's Sunken Cache offer is exposed at the source reputation gate.
## Its current completion is an explicit, journaled placeholder until the
## sea-cave location and visibility-aware stealth/combat encounter are ready.

const NPC_ID := "del_ashworth_human_male"
const TESSA_ID := "tessa_nightshade"
const FACTION_ID := "thieves_guild"
const BASE_MERCHANT_ID := "del_ashworth"
const TESSA_MERCHANT_ID := "tessa_nightshade"
const TESSA_MEMBER_MERCHANT_ID := "tessa_nightshade_member"


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String = NPC_ID) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var speaker := "Tessa Nightshade" if npc_id == TESSA_ID else "Del Ashworth"
	var standing := simulation.campaign_journal.faction_standing(FACTION_ID)
	if standing < 0.0:
		return {
			"speaker": speaker,
			"text": "You're not welcome here. Corvin's word, not mine — take it up with him if you've got a death wish.",
			"choices": [{"id": "conversation_end", "label": "...", "text": ""}]
		}

	var has_heavy_rogue := _party_max_class_level(simulation, "rogue") >= 3
	if standing < 20.0:
		var guarded_text := "I don't know you. Whatever you're after, you won't find it from me."
		if has_heavy_rogue:
			guarded_text = "I don't know you. But I know the look — you've spent real time in this trade. Doesn't buy you anything here, though."
		return {
			"speaker": speaker,
			"text": guarded_text,
			"choices": [{"id": "conversation_end", "label": "Fair enough.", "text": ""}]
		}

	var member := npc_id == TESSA_ID and standing >= 50.0
	var greeting := "Keep your voice down. I don't ask where coin comes from, and you don't ask where my stock comes from."
	if member:
		greeting = "Corvin vouches for you now. Good — that means you actually get to see what I keep in the back."
		if has_heavy_rogue:
			greeting = "Corvin vouches for you now, and honestly, he didn't need to sell me on it — anyone can see you've done this before. Good, that means you actually get to see what I keep in the back."
	var shop_choice_id := "tessa_fence_open_shop" if npc_id == TESSA_ID else "del_ashworth_open_shop"
	var choices: Array[Dictionary] = [
		{"id": shop_choice_id, "label": "Show me what you've got.", "text": ""}
	]
	var cache_state := simulation.campaign_journal.quest_state("guild_sunken_cache")
	var cache_status := String(cache_state.get("status", ""))
	var cache_offer_choice_id := "tessa_sunken_cache_offer" if npc_id == TESSA_ID else "del_ashworth_sunken_cache_offer"
	var cache_status_choice_id := "tessa_sunken_cache_status" if npc_id == TESSA_ID else "del_ashworth_sunken_cache_status"
	if cache_status.is_empty() or cache_status in ["available", "not_started"]:
		choices.append({"id": cache_offer_choice_id, "label": "Got any special work?", "text": ""})
	elif cache_status == "active":
		choices.append({"id": cache_status_choice_id, "label": "About that cache...", "text": ""})
	choices.append({"id": "conversation_end", "label": "Just passing through.", "text": ""})
	return {
		"speaker": speaker,
		"text": greeting,
		"choices": choices
	}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	var speaker := "Tessa Nightshade" if choice_id.begins_with("tessa_sunken_cache_") else "Del Ashworth"
	if choice_id in ["del_ashworth_sunken_cache_offer", "tessa_sunken_cache_offer"]:
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": speaker,
				"text": "There's a job, if you're feeling bold. A crew calling themselves free of the Guild is squatting some old sea-caves out past the western road, sitting on a stash that's rightfully ours. Rook Talvane runs it. Get it back — quietly if you can manage it, or through the front door if you can't. Either way, it comes back to us.",
				"choices": [
					{"id": "thieves_guild_sunken_cache_accept", "label": "I'll handle it.", "text": ""},
					{"id": "conversation_end", "label": "Not interested.", "text": ""}
				]
			}
		}
	if choice_id in ["del_ashworth_sunken_cache_status", "tessa_sunken_cache_status"]:
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": speaker,
				"text": "Sea-caves west of the road. Rook Talvane and whatever's left of his crew. You'll know it when you smell the brine.",
				"choices": [{"id": "conversation_end", "label": "Working on it.", "text": ""}]
			}
		}
	if choice_id in ["del_ashworth_open_shop", "tessa_fence_open_shop"]:
		var merchant_id := BASE_MERCHANT_ID
		if choice_id == "tessa_fence_open_shop":
			merchant_id = TESSA_MEMBER_MERCHANT_ID if simulation.campaign_journal.faction_standing(FACTION_ID) >= 50.0 else TESSA_MERCHANT_ID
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
