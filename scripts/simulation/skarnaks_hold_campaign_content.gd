class_name SkarnaksHoldCampaignContent
extends RefCounted
## Source dialogue and merchant gate for Kesh at Skarnak's Hold.

const ENCOUNTER = preload("res://scripts/simulation/prove_your_strength_encounter.gd")
const MERCHANT_ID := "skarnaks_hold_kesh"
const TRADER_ID := "kesh_orc_trader"

static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null or npc_id not in [TRADER_ID, "kesh"]:
		return {}
	var standing := simulation.campaign_journal.faction_standing("orc_raiders")
	if standing < 20.0:
		return {
			"speaker": "Kesh",
			"text": "Nothing for you here, human.",
			"choices": [{"id": "kesh_leave", "label": "...", "text": ""}]
		}
	return {
		"speaker": "Kesh",
		"text": "Coin's coin. What do you need?",
		"choices": [
			{"id": "kesh_open_shop", "label": "Let me see your wares.", "text": ""},
			{"id": "kesh_leave", "label": "Just looking.", "text": ""}
		]
	}


static func resolve_choice(choice_id: String) -> Dictionary:
	match choice_id:
		"kesh_open_shop":
			return {"handled": true, "ok": true, "open_merchant": true, "merchant_id": MERCHANT_ID}
		"kesh_leave":
			return {"handled": true, "ok": true, "close": true}
		_:
			return {"handled": false}
