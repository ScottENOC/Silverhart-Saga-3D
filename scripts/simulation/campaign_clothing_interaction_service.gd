class_name CampaignClothingInteractionService
extends RefCounted
## Dialogue routing for the authored Silverhart clothier. The service supplies
## NPC content and an action key; the world/UI adapters open the shared tailor
## interface without putting clothing transaction rules in the location scene.

const TAILOR_CHARACTER_IDS := ["mirelle_sondhe"]
const OPEN_TAILOR_CHOICE := "campaign_tailor_open"


static func greeting_for_character(character_id: String, display_name: String = "Mirelle Sondhe") -> Dictionary:
	if not TAILOR_CHARACTER_IDS.has(character_id):
		return {}
	return {
		"ok": true,
		"speaker": display_name,
		"text": "Welcome. I am Mirelle Sondhe, clothier of Silverhart. I can make a garment to your chosen fabric, colour and fit. I currently work with bras, tops, briefs and skirts; a commission takes time, and I will keep it ready for you here.",
		"choices": [
			{
				"id": OPEN_TAILOR_CHOICE,
				"label": "I'd like to commission a garment.",
				"text": "",
				"ends_conversation": true
			},
			{
				"id": "continue",
				"label": "Not now.",
				"text": "",
				"ends_conversation": true
			}
		]
	}


static func handles_choice(choice_id: String) -> bool:
	return choice_id == OPEN_TAILOR_CHOICE
