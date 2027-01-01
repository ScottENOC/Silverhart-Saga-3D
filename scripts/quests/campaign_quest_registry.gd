class_name CampaignQuestRegistry
extends RefCounted
## Central catalogue of campaign quest content modules.
##
## Quest content remains independently testable. The registry is the only
## place that knows which modules contribute definitions to a campaign.

const COMPANION_RUNTIME_STORE = preload("res://scripts/simulation/companion_campaign_runtime_store.gd")
const COMPANION_CAMPAIGN_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")
const HOLLOWMERE_CONTENT = preload("res://scripts/simulation/hollowmere_campaign_content.gd")
const FARM_WOLVES = preload("res://scripts/simulation/farm_wolves_quest.gd")
const MISSING_CHILD = preload("res://scripts/simulation/missing_child_quest_content.gd")
const ELDER_MARTA = preload("res://scripts/simulation/elder_marta_content.gd")
const ALDENREACH_MESSAGE = preload("res://scripts/simulation/aldenreach_message_content.gd")
const ABANDONED_HOUSE = preload("res://scripts/simulation/abandoned_house_clearing_quest.gd")
const TOLL_TAKER = preload("res://scripts/simulation/toll_taker_quest_content.gd")
const REDDALE_INNKEEPER = preload("res://scripts/simulation/reddale_innkeeper_content.gd")
const IRONBOND_MISSING_COURIER = preload("res://scripts/simulation/ironbond_missing_courier_content.gd")
const BARON_TRIBUTE = preload("res://scripts/simulation/baron_tribute_content.gd")
const DWARVEN_AMBASSADOR = preload("res://scripts/simulation/dwarven_ambassador_content.gd")
const DEEPHOLDS_LETTER = preload("res://scripts/simulation/deepholds_letter_content.gd")
const DEEPHOLDS_QUESTS = preload("res://scripts/simulation/deepholds_quest_content.gd")
const KRAGMOOR_RUNESMITH = preload("res://scripts/simulation/kragmoor_runesmith_content.gd")
const CRIMSON_COURT = preload("res://scripts/simulation/crimson_court_content.gd")
const ESPIONAGE_QUESTS = preload("res://scripts/simulation/espionage_quest_content.gd")
const MILLBROOK_DRAGON = preload("res://scripts/simulation/millbrook_dragon_content.gd")
const CORVANE_AMBASSADOR = preload("res://scripts/simulation/corvane_ambassador_content.gd")
const ORE_ROAD_REOPENED = preload("res://scripts/simulation/ore_road_reopened_content.gd")
const STOLEN_DELIVERY = preload("res://scripts/simulation/stolen_delivery_quest_content.gd")
const IRONBOND_PITCH = preload("res://scripts/simulation/ironbond_pitch_quest_content.gd")
const OSKARS_WAGER = preload("res://scripts/simulation/oskars_wager_quest_content.gd")
const TAVERN_BRAWL = preload("res://scripts/simulation/tavern_brawl_quest_content.gd")
const HIDDEN_BODIES = preload("res://scripts/simulation/hidden_bodies_quest_content.gd")
const REDDALE_CUT = preload("res://scripts/simulation/reddale_cut_quest_content.gd")
const SILVERLEAF_TONIC = preload("res://scripts/simulation/silverleaf_tonic_content.gd")
const ELVEN_GIFT = preload("res://scripts/simulation/elven_gift_content.gd")
const SYLVAN_BOWMASTER = preload("res://scripts/simulation/sylvan_bowmaster_teach_content.gd")
const SILVER_ACCORD = preload("res://scripts/simulation/silver_accord_content.gd")
const AELWEN_LIVING_ACCORD = preload("res://scripts/simulation/aelwen_living_accord_content.gd")
const SERAPHINE_GOVERNANCE_ARC = preload("res://scripts/simulation/seraphine_governance_arc_content.gd")
const DISCIPLE_EXPOSED = preload("res://scripts/simulation/disciple_exposed_quest_content.gd")
const NECROMANCER_HUNT = preload("res://scripts/simulation/necromancer_hunt_quest_content.gd")
const REDDALE_WATCH = preload("res://scripts/simulation/reddale_watch_quest_content.gd")
const GOBLIN_THREAT = preload("res://scripts/simulation/goblin_threat_campaign_content.gd")
const NORTHWATCH_BORDER_WAR = preload("res://scripts/simulation/northwatch_border_war_content.gd")
const THIEVES_GUILD = preload("res://scripts/simulation/thieves_guild_campaign_content.gd")
const DRUID_GROVE = preload("res://scripts/simulation/druid_grove_quest_content.gd")
const ORC_STRONGHOLD_TROLL = preload("res://scripts/simulation/orc_stronghold_troll_quest_content.gd")
const WIZARD_VENDETTA = preload("res://scripts/simulation/wizard_vendetta_quest_content.gd")

# Keep quest IDs explicit here so duplicate registration can be prevented
# without relying on implementation-specific Script reflection.
const QUEST_CONTENT_MODULES: Array[Dictionary] = [
	{"id": "hollowmere_ironbond_shakedown", "register": Callable(CampaignQuestRegistry, "_register_hollowmere")},
	{"id": "farm_wolves", "register": Callable(FARM_WOLVES, "register_definition")},
	{"id": "missing_child", "register": Callable(MISSING_CHILD, "register_definition")},
	{"id": "elder_locket", "register": Callable(ELDER_MARTA, "register_definition")},
	{"id": "goblin_spy_for_humans", "register": Callable(ELDER_MARTA, "register_spy_definition")},
	{"id": "aldenreach_message", "register": Callable(ALDENREACH_MESSAGE, "register_definition")},
	{"id": "abandoned_house_cleared", "register": Callable(ABANDONED_HOUSE, "register_definition")},
	{"id": "toll_ogre", "register": Callable(TOLL_TAKER, "register_definition")},
	{"id": "a_stone_for_nella", "register": Callable(REDDALE_INNKEEPER, "register_definition")},
	{"id": "ironbond_missing_courier", "register": Callable(IRONBOND_MISSING_COURIER, "register_definition")},
	{"id": "baron_tribute", "register": Callable(BARON_TRIBUTE, "register_definition")},
	{"id": "dwarven_toll", "register": Callable(DWARVEN_AMBASSADOR, "register_definition")},
	{"id": "deepholds_letter", "register": Callable(DEEPHOLDS_LETTER, "register_definition")},
	{"id": "deepholds_infestation", "register": Callable(DEEPHOLDS_QUESTS, "register_infestation_definition")},
	{"id": "balrik_last_hold", "register": Callable(DEEPHOLDS_QUESTS, "register_last_hold_definition")},
	{"id": "kragmoor_runesmith_trust", "register": Callable(KRAGMOOR_RUNESMITH, "register_trust_definition")},
	{"id": "kragmoor_runesmith_teach", "register": Callable(KRAGMOOR_RUNESMITH, "register_teach_definition")},
	{"id": "crimson_court", "register": Callable(CRIMSON_COURT, "register_definitions")},
	{"id": "spy_on_baron", "register": Callable(ESPIONAGE_QUESTS, "register_definitions")},
	{"id": "spy_on_guild", "register": Callable(ESPIONAGE_QUESTS, "register_definitions")},
	{"id": "millbrook_dragon", "register": Callable(MILLBROOK_DRAGON, "register_definitions")},
	{"id": "corvane_watch", "register": Callable(CORVANE_AMBASSADOR, "register_definition")},
	{"id": "ore_road_reopened", "register": Callable(ORE_ROAD_REOPENED, "register_definition")},
	{"id": "buried_road", "register": Callable(ORE_ROAD_REOPENED, "register_buried_road_definition")},
	{"id": "stolen_delivery", "register": Callable(STOLEN_DELIVERY, "register_definition")},
	{"id": "ironbond_pitch", "register": Callable(IRONBOND_PITCH, "register_definition")},
	{"id": "oskars_wager", "register": Callable(OSKARS_WAGER, "register_definition")},
	{"id": "tavern_brawl", "register": Callable(TAVERN_BRAWL, "register_definition")},
	{"id": "hidden_bodies", "register": Callable(HIDDEN_BODIES, "register_definition")},
	{"id": "reddale_cut", "register": Callable(REDDALE_CUT, "register_definition")},
	{"id": "silverleaf_tonic", "register": Callable(SILVERLEAF_TONIC, "register_definition")},
	{"id": "elven_gift", "register": Callable(ELVEN_GIFT, "register_definition")},
	{"id": "sylvan_bowmaster_teach", "register": Callable(SYLVAN_BOWMASTER, "register_definition")},
	{"id": "silver_accord", "register": Callable(SILVER_ACCORD, "register_definition")},
	{"id": "aelwen_living_accord", "register": Callable(AELWEN_LIVING_ACCORD, "register_definition")},
	{"id": "seraphine_crown_and_company", "register": Callable(SERAPHINE_GOVERNANCE_ARC, "register_definitions")},
	{"id": "seraphine_border_decree", "register": Callable(SERAPHINE_GOVERNANCE_ARC, "register_definitions")},
	{"id": "seraphine_what_crown_may_hide", "register": Callable(SERAPHINE_GOVERNANCE_ARC, "register_definitions")},
	{"id": "disciple_exposed", "register": Callable(DISCIPLE_EXPOSED, "register_definition")},
	{"id": "necromancer_hunt", "register": Callable(NECROMANCER_HUNT, "register_definition")},
	{"id": "necromancer_lichdom", "register": Callable(NECROMANCER_HUNT, "register_lichdom_definition")},
	{"id": "reddale_missing_watch", "register": Callable(REDDALE_WATCH, "register_missing_watch_definition")},
	{"id": "eyes_on_border", "register": Callable(REDDALE_WATCH, "register_eyes_on_border_definition")},
	{"id": "goblin_mine_raid", "register": Callable(GOBLIN_THREAT, "register_mine_raid_definition")},
	{"id": "greenskin_spy", "register": Callable(GOBLIN_THREAT, "register_greenskin_spy_definition")},
	{"id": "border_war", "register": Callable(NORTHWATCH_BORDER_WAR, "register_definition")},
	{"id": "thieves_guild_chain", "register": Callable(THIEVES_GUILD, "register_definitions")},
	{"id": "druid_grove", "register": Callable(DRUID_GROVE, "register_definitions")},
	{"id": "orc_stronghold_trust", "register": Callable(ORC_STRONGHOLD_TROLL, "register_definition")},
	{"id": "wizard_vendetta", "register": Callable(WIZARD_VENDETTA, "register_definition")},
]


static func _register_hollowmere(journal: CampaignJournal) -> Dictionary:
	if journal == null:
		return {"ok": false, "reason": "missing_journal"}
	if journal.quest_definitions.has(HOLLOWMERE_CONTENT.QUEST_ID):
		return {"ok": true, "already_registered": true}
	return journal.register_quest_definition(HOLLOWMERE_CONTENT.shakedown_quest_definition())


static func register_definitions(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign_journal"}

	# The two companion systems own different content: chapter/prerequisite
	# chains and the original recruitment/first-contact quest definitions.
	# Both must be registered centrally before any location presentation loads.
	COMPANION_RUNTIME_STORE.register_quest_definitions(simulation)
	COMPANION_CAMPAIGN_CONTENT.register_quest_definitions(simulation.campaign_journal)

	var registered: Array[String] = []
	var failed: Array[Dictionary] = []
	for module_entry in QUEST_CONTENT_MODULES:
		var quest_id := String(module_entry.get("id", ""))
		var register_callable: Callable = module_entry.get("register", Callable())
		if not register_callable.is_valid() or quest_id.is_empty():
			failed.append({"module": quest_id, "reason": "invalid_registry_entry"})
			continue
		if simulation.campaign_journal.quest_definitions.has(quest_id):
			registered.append(quest_id)
			continue
		var result: Variant = register_callable.call(simulation.campaign_journal)
		if result is Dictionary and bool(result.get("ok", false)):
			registered.append(quest_id)
		else:
			failed.append({
				"quest_id": quest_id,
				"result": result if result is Dictionary else {"reason": "invalid_registration_result"}
			})

	return {
		"ok": failed.is_empty(),
		"registered_quest_ids": registered,
		"failed_quests": failed
	}
