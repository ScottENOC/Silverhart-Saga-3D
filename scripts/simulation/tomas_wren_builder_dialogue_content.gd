class_name TomasWrenBuilderDialogueContent
extends RefCounted
## Source-authored builder interaction, backed by the existing dwelling state.
## The source's buy-field order has no matching target dwelling action, so it
## is not advertised. The three supported construction orders retain their
## source gates, material costs and payment alternatives.

const NPC_ID := "tomas_wren_human_male"
const BUILD_ORDER_IDS: Array[String] = [
	"upgrade_country_house",
	"restore_abandoned_house",
	"fortify_silverhart_manor"
]
const ORDER_NAMES := {
	"upgrade_country_house": "Expand the cottage into a proper country house",
	"restore_abandoned_house": "Fortify the abandoned house into a safe rest house",
	"fortify_silverhart_manor": "Fortify the manor into a livable home"
}
const ORDER_SITES := {
	"upgrade_country_house": "crossroads_plot",
	"restore_abandoned_house": "abandoned_house",
	"fortify_silverhart_manor": "silverhart_manor"
}


static func dialogue_for_npc(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var player := simulation.get_character(simulation.player_character_id)
	if player == null:
		return {}
	var choices: Array[Dictionary] = []
	for action_id in BUILD_ORDER_IDS:
		if not _order_available(simulation, player, action_id):
			continue
		choices.append({
			"id": "tomas_order:" + action_id,
			"label": _order_label(simulation, action_id),
			"text": ""
		})
	if choices.is_empty():
		var has_done_order := _has_completed_order(simulation.campaign_dwellings)
		var body := "Get yourself a plot or a place worth fixing up, and I'll see what I can do."
		if has_done_order:
			body = "Nothing more for me to build right now — come back if you clear or claim somewhere new."
		return {
			"speaker": "Tomas Wren",
			"text": body,
			"choices": [{"id": "conversation_end", "label": "Understood.", "text": ""}]
		}
	choices.append({"id": "conversation_end", "label": "Nothing right now.", "text": ""})
	return {
		"speaker": "Tomas Wren",
		"text": "Name it and I'll build it, so long as you bring the materials — or the coin to cover them.",
		"choices": choices
	}


static func resolve_choice(simulation: WorldSimulation, choice_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	if choice_id.begins_with("tomas_order:"):
		var action_id := choice_id.trim_prefix("tomas_order:")
		if not BUILD_ORDER_IDS.has(action_id):
			return {"handled": false, "ok": false, "reason": "unknown_build_order"}
		var definition := simulation.campaign_dwellings.action_definition(action_id)
		if definition.is_empty():
			return {"handled": false, "ok": false, "reason": "missing_build_order_definition"}
		var site_id := String(ORDER_SITES.get(action_id, ""))
		var subchoices: Array[Dictionary] = [
			{"id": "tomas_pay:%s:materials" % action_id, "label": "Pay with materials (%s)" % _materials_label(definition.get("materials", {})), "text": ""}
		]
		var gold_alternative := int(definition.get("gold_alternative", -1))
		if gold_alternative >= 0:
			subchoices.append({
				"id": "tomas_pay:%s:gold" % action_id,
				"label": "Pay %d gold instead" % gold_alternative,
				"text": ""
			})
		subchoices.append({"id": "tomas_cancel", "label": "Never mind.", "text": ""})
		var prompt := "%s. This one needs real materials — no shortcut with coin." % String(ORDER_NAMES[action_id])
		if gold_alternative >= 0:
			prompt = "%s. Pay with gathered materials, or just gold?" % String(ORDER_NAMES[action_id])
		return {
			"handled": true,
			"ok": true,
			"dialogue": {"speaker": "Tomas Wren", "text": prompt, "choices": subchoices}
		}
	if choice_id.begins_with("tomas_pay:"):
		var parts := choice_id.split(":")
		if parts.size() != 3 or not BUILD_ORDER_IDS.has(String(parts[1])):
			return {"handled": true, "ok": false, "reason": "invalid_build_payment"}
		var action_id := String(parts[1])
		var payment := String(parts[2])
		if payment not in ["materials", "gold"]:
			return {"handled": true, "ok": false, "reason": "invalid_payment_method"}
		var site_id := String(ORDER_SITES[action_id])
		var result := simulation.campaign_dwellings.complete_action(
			action_id,
			simulation.campaign_journal,
			simulation.get_character(simulation.player_character_id),
			payment,
			site_id
		)
		if not bool(result.get("ok", false)):
			return {
				"handled": true,
				"ok": false,
				"dialogue": {
					"speaker": "Tomas Wren",
					"text": "I can't start that work yet: %s." % String(result.get("reason", "requirements_not_met")).replace("_", " "),
					"choices": [{"id": "tomas_return", "label": "Show me the available work.", "text": ""}]
				}
			}
		return {
			"handled": true,
			"ok": true,
			"refresh_dwelling_world": true,
			"status_message": "The work is done.",
			"dialogue": dialogue_for_npc(simulation)
		}
	if choice_id in ["tomas_cancel", "tomas_return"]:
		return {"handled": true, "ok": true, "dialogue": dialogue_for_npc(simulation)}
	return {"handled": false, "ok": false, "reason": "unknown_choice"}


static func _order_available(simulation: WorldSimulation, player: CharacterState, action_id: String) -> bool:
	var site_id := String(ORDER_SITES.get(action_id, ""))
	var requirements := simulation.campaign_dwellings.requirements_for_action(
		action_id,
		simulation.campaign_journal,
		player,
		"materials",
		site_id
	)
	for requirement in requirements:
		if String(requirement.get("id", "")).begins_with("payment:"):
			continue
		if not bool(requirement.get("met", false)):
			return false
	return true


static func _has_completed_order(state: CampaignDwellingState) -> bool:
	if state == null:
		return false
	return (
		String(state.upgrades.get("crossroads_cottage", "")) == "upgrade_country_house"
		or bool(state.owned.get("abandoned_house", false))
		or String(state.upgrades.get("silverhart_manor", "")) == "fortify_silverhart_manor"
	)


static func _order_label(simulation: WorldSimulation, action_id: String) -> String:
	var definition := simulation.campaign_dwellings.action_definition(action_id)
	var material_label := _materials_label(definition.get("materials", {}))
	var gold_alternative := int(definition.get("gold_alternative", -1))
	if gold_alternative >= 0:
		return "%s (%s, or %d gold)" % [String(ORDER_NAMES[action_id]), material_label, gold_alternative]
	return "%s (%s — materials only)" % [String(ORDER_NAMES[action_id]), material_label]


static func _materials_label(materials: Variant) -> String:
	if not materials is Dictionary or materials.is_empty():
		return "materials"
	var parts: PackedStringArray = []
	for material_id in materials.keys():
		parts.append("%d %s" % [int(materials[material_id]), String(material_id)])
	return ", ".join(parts)
