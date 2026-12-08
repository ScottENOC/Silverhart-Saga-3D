class_name CampaignLocalQuestDialogueService
extends RefCounted

const WREN_PARENTS_DIALOGUE := preload("res://scripts/simulation/wren_parents_investigation_quest_dialogue_service.gd")
const WREN_PRICE_DIALOGUE := preload("res://scripts/simulation/wren_price_of_silence_quest_dialogue_service.gd")
const WREN_CROWN_DIALOGUE := preload("res://scripts/simulation/wren_crown_quiet_hand_quest_dialogue_service.gd")
const MIRABEL_CONCORDANCE_DIALOGUE := preload("res://scripts/simulation/mirabel_unquiet_concordance_content.gd")
const REDDALE_INNKEEPER_CONTENT := preload("res://scripts/simulation/reddale_innkeeper_content.gd")
## Routes local campaign quest choices through their existing content modules.
## World-specific consequences are returned as flags for the scene adapter; this
## service never creates actors, starts UI, or accesses scene nodes.

const FARM_WOLVES_CONTENT = preload("res://scripts/simulation/farm_wolves_quest.gd")
const MISSING_CHILD_CONTENT = preload("res://scripts/simulation/missing_child_quest_content.gd")
const MISSING_COURIER_CONTENT = preload("res://scripts/simulation/ironbond_missing_courier_content.gd")
const TOLL_TAKER_CONTENT = preload("res://scripts/simulation/toll_taker_quest_content.gd")
const ORE_ROAD_CONTENT = preload("res://scripts/simulation/ore_road_reopened_content.gd")
const ELDER_MARTA_CONTENT = preload("res://scripts/simulation/elder_marta_content.gd")
const STOLEN_DELIVERY_CONTENT = preload("res://scripts/simulation/stolen_delivery_quest_content.gd")
const IRONBOND_PITCH_CONTENT = preload("res://scripts/simulation/ironbond_pitch_quest_content.gd")
const OSKARS_WAGER_CONTENT = preload("res://scripts/simulation/oskars_wager_quest_content.gd")
const TAVERN_BRAWL_CONTENT = preload("res://scripts/simulation/tavern_brawl_quest_content.gd")
const HIDDEN_BODIES_CONTENT = preload("res://scripts/simulation/hidden_bodies_quest_content.gd")
const REDDALE_CUT_CONTENT = preload("res://scripts/simulation/reddale_cut_quest_content.gd")
const DISCIPLE_EXPOSED_CONTENT = preload("res://scripts/simulation/disciple_exposed_quest_content.gd")
const NECROMANCER_HUNT_CONTENT = preload("res://scripts/simulation/necromancer_hunt_quest_content.gd")
const REDDALE_WATCH_CONTENT = preload("res://scripts/simulation/reddale_watch_quest_content.gd")
const GOBLIN_THREAT_CONTENT = preload("res://scripts/simulation/goblin_threat_campaign_content.gd")
const NORTHWATCH_BORDER_WAR_CONTENT = preload("res://scripts/simulation/northwatch_border_war_content.gd")
const COMPANION_MAJOR_REACTIVITY = preload("res://scripts/simulation/companion_major_quest_reactivity_content.gd")
const SILVERLEAF_TONIC_CONTENT = preload("res://scripts/simulation/silverleaf_tonic_content.gd")
const ELVEN_GIFT_CONTENT = preload("res://scripts/simulation/elven_gift_content.gd")
const SYLVAN_BOWMASTER_CONTENT = preload("res://scripts/simulation/sylvan_bowmaster_teach_content.gd")
const SILVER_ACCORD_CONTENT = preload("res://scripts/simulation/silver_accord_content.gd")
const AELWEN_LIVING_ACCORD_CONTENT = preload("res://scripts/simulation/aelwen_living_accord_content.gd")
const SERAPHINE_GOVERNANCE_ARC := preload("res://scripts/simulation/seraphine_governance_arc_content.gd")
const DEEPHOLDS_LETTER_CONTENT = preload("res://scripts/simulation/deepholds_letter_content.gd")
const DEEPHOLDS_QUEST_CONTENT = preload("res://scripts/simulation/deepholds_quest_content.gd")
const CRIMSON_COURT_CONTENT = preload("res://scripts/simulation/crimson_court_content.gd")
const ESPIONAGE_QUEST_CONTENT = preload("res://scripts/simulation/espionage_quest_content.gd")
const MILLBROOK_DRAGON_CONTENT = preload("res://scripts/simulation/millbrook_dragon_content.gd")
const BARON_TRIBUTE_CONTENT = preload("res://scripts/simulation/baron_tribute_content.gd")
const KRAGMOOR_RUNESMITH_CONTENT = preload("res://scripts/simulation/kragmoor_runesmith_content.gd")
const CAMPAIGN_CRAFTING_SERVICE = preload("res://scripts/simulation/campaign_crafting_service.gd")
const ELF_ARCHIVIST_CONTENT = preload("res://scripts/simulation/elf_archivist_dialogue_content.gd")
const SKILL_PROGRESSION = preload("res://scripts/simulation/skill_progression.gd")
const MILLBROOK_RESIDENT_DIALOGUE = preload("res://scripts/simulation/millbrook_resident_dialogue_content.gd")
const EMBERLODE_RESIDENT_DIALOGUE = preload("res://scripts/simulation/emberlode_resident_dialogue_content.gd")
const DEL_ASHWORTH_DIALOGUE = preload("res://scripts/simulation/del_ashworth_dialogue_content.gd")
const TOMAS_WREN_DIALOGUE = preload("res://scripts/simulation/tomas_wren_builder_dialogue_content.gd")
const THIEVES_GUILD_CONTENT = preload("res://scripts/simulation/thieves_guild_campaign_content.gd")
const DRUID_GROVE_CONTENT = preload("res://scripts/simulation/druid_grove_quest_content.gd")
const WIZARD_VENDETTA_CONTENT = preload("res://scripts/simulation/wizard_vendetta_quest_content.gd")
const EVERGREEN_DIALOGUE = preload("res://scripts/simulation/companion_evergreen_dialogue_service.gd")
const COMPANION_CAMPAIGN_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")


static func greeting_for_character(simulation: WorldSimulation, character_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "handled": false, "reason": "missing_campaign"}
	if character_id in ["hendra_wells", "hendra"]:
		var greeting: Dictionary = MISSING_CHILD_CONTENT.greeting(simulation.campaign_journal)
		greeting["handled"] = true
		return greeting
	return {"ok": true, "handled": false}


static func encounter_for_approach(
	simulation: WorldSimulation,
	near_encounter_site: bool,
	knows_nature: bool = false
) -> Dictionary:
	return MISSING_CHILD_CONTENT.encounter_for_approach(simulation, near_encounter_site, knows_nature)


static func record_missing_child_encounter(simulation: WorldSimulation, encounter_state: String, encounter_resolved: bool) -> Dictionary:
	return MISSING_CHILD_CONTENT.record_encounter_state(simulation, encounter_state, encounter_resolved)


static func record_goblin_scout_note_read(simulation: WorldSimulation) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_campaign"}
	return REDDALE_WATCH_CONTENT.record_goblin_scout_note_read(simulation.campaign_journal)


static func read_goblin_scout_note(simulation: WorldSimulation) -> Dictionary:
	return REDDALE_WATCH_CONTENT.read_goblin_scout_note(simulation)


static func read_sunken_deep_warning(simulation: WorldSimulation) -> Dictionary:
	return DEEPHOLDS_QUEST_CONTENT.read_warning(simulation)


static func read_vampire_grave(simulation: WorldSimulation, site_hex: Vector2i) -> Dictionary:
	return CRIMSON_COURT_CONTENT.read_vampire_grave(simulation, site_hex)


static func read_spy_evidence(simulation: WorldSimulation, quest_id: String) -> Dictionary:
	return ESPIONAGE_QUEST_CONTENT.read_evidence(simulation, quest_id)


static func read_wizard_corruption_ledger(simulation: WorldSimulation) -> Dictionary:
	return WIZARD_VENDETTA_CONTENT.read_corruption_ledger(simulation)


static func register_reddale_missing_watch_encounter(simulation: WorldSimulation, spawn_hexes: Array[Vector2i]) -> Dictionary:
	return REDDALE_WATCH_CONTENT.register_missing_watch_goblins(simulation, spawn_hexes)


static func resolve_reddale_missing_watch_encounter(simulation: WorldSimulation) -> Dictionary:
	return REDDALE_WATCH_CONTENT.resolve_encounter(simulation, REDDALE_WATCH_CONTENT.MISSING_WATCH_ID)


static func register_reddale_border_scout(simulation: WorldSimulation, spawn_hex: Vector2i) -> Dictionary:
	return REDDALE_WATCH_CONTENT.register_border_scout(simulation, spawn_hex)


static func resolve_reddale_border_scout(simulation: WorldSimulation) -> Dictionary:
	return REDDALE_WATCH_CONTENT.resolve_encounter(simulation, REDDALE_WATCH_CONTENT.EYES_ON_BORDER_ID)


static func grant_disciple_evidence(simulation: WorldSimulation) -> Dictionary:
	return DISCIPLE_EXPOSED_CONTENT.grant_evidence(simulation)


static func resolve_oskar_duel(simulation: WorldSimulation, session: Dictionary = {}) -> Dictionary:
	return OSKARS_WAGER_CONTENT.resolve_duel(simulation, session)


static func resolve_tavern_brawl(simulation: WorldSimulation, session: Dictionary = {}) -> Dictionary:
	return TAVERN_BRAWL_CONTENT.resolve_brawl(simulation, session)


static func dialogue_for_npc(simulation: WorldSimulation, npc_id: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {}
	var crimson_dialogue := CRIMSON_COURT_CONTENT.dialogue_for_npc(simulation, npc_id)
	if not crimson_dialogue.is_empty():
		# High Cleric Adelram also serves as counsel in Seraphine's final
		# chapter. Keep the Crimson Court conversation as the base, but expose
		# the active governance consultation rather than letting either quest
		# shadow the other.
		var crimson_counsel_dialogue := SERAPHINE_GOVERNANCE_ARC.dialogue_for_counselor(simulation, npc_id)
		if not crimson_counsel_dialogue.is_empty():
			var combined_crimson_choices: Array = crimson_dialogue.get("choices", []).duplicate(true)
			for counsel_choice in crimson_counsel_dialogue.get("choices", []):
				var already_offered := false
				for existing_choice in combined_crimson_choices:
					if String(existing_choice.get("id", "")) == String(counsel_choice.get("id", "")):
						already_offered = true
						break
				if not already_offered:
					combined_crimson_choices.append(counsel_choice.duplicate(true))
			crimson_dialogue["choices"] = combined_crimson_choices
		return crimson_dialogue
	if npc_id in ["baron_corwin_aldervale_human_male", "baron_corwin_aldervale", "reddale_baron"]:
		var tribute_dialogue := BARON_TRIBUTE_CONTENT.greeting(
			simulation.campaign_journal,
			simulation.get_character(simulation.player_character_id)
		)
		var price_dialogue := WREN_PRICE_DIALOGUE.dialogue_for_npc(simulation, npc_id)
		var espionage_dialogue := ESPIONAGE_QUEST_CONTENT.dialogue_for_npc(simulation, npc_id)
		var merged_baron_dialogue: Dictionary = {}
		if not espionage_dialogue.is_empty():
			merged_baron_dialogue = espionage_dialogue.duplicate(true)
		elif not price_dialogue.is_empty():
			merged_baron_dialogue = price_dialogue.duplicate(true)
		elif bool(tribute_dialogue.get("ok", false)):
			merged_baron_dialogue = tribute_dialogue.duplicate(true)
		if not merged_baron_dialogue.is_empty():
			var merged_baron_choices: Array = merged_baron_dialogue.get("choices", []).duplicate(true)
			for additional_dialogue in [price_dialogue, espionage_dialogue, tribute_dialogue]:
				if additional_dialogue.is_empty():
					continue
				for additional_choice in additional_dialogue.get("choices", []):
					var duplicate_choice := false
					for existing_choice in merged_baron_choices:
						if String(existing_choice.get("id", "")) == String(additional_choice.get("id", "")):
							duplicate_choice = true
							break
					if not duplicate_choice:
						merged_baron_choices.append(additional_choice.duplicate(true))
			merged_baron_dialogue["choices"] = merged_baron_choices
			return merged_baron_dialogue
	if npc_id in ["guildmaster_petra_voss_human_female", "guildmaster_petra_voss", "petra_voss", "reddale_guildmaster"]:
		var guild_price_dialogue := WREN_PRICE_DIALOGUE.dialogue_for_npc(simulation, npc_id)
		var guild_espionage_dialogue := ESPIONAGE_QUEST_CONTENT.dialogue_for_npc(simulation, npc_id)
		var guild_seraphine_dialogue := SERAPHINE_GOVERNANCE_ARC.dialogue_for_npc(simulation, npc_id)
		var merged_guild_dialogue: Dictionary = guild_espionage_dialogue.duplicate(true) if not guild_espionage_dialogue.is_empty() else guild_price_dialogue.duplicate(true)
		if merged_guild_dialogue.is_empty() and not guild_seraphine_dialogue.is_empty():
			merged_guild_dialogue = guild_seraphine_dialogue.duplicate(true)
		if not merged_guild_dialogue.is_empty():
			var merged_guild_choices: Array = merged_guild_dialogue.get("choices", []).duplicate(true)
			for additional_dialogue in [guild_price_dialogue, guild_espionage_dialogue, guild_seraphine_dialogue]:
				for additional_choice in additional_dialogue.get("choices", []):
					var duplicate_choice := false
					for existing_choice in merged_guild_choices:
						if String(existing_choice.get("id", "")) == String(additional_choice.get("id", "")):
							duplicate_choice = true
							break
					if not duplicate_choice:
						merged_guild_choices.append(additional_choice.duplicate(true))
			merged_guild_dialogue["choices"] = merged_guild_choices
			return merged_guild_dialogue
	var seraphine_counsel_dialogue := SERAPHINE_GOVERNANCE_ARC.dialogue_for_npc(simulation, npc_id)
	var is_seraphine_queen := npc_id in [SERAPHINE_GOVERNANCE_ARC.QUEEN_ID, "silverhart_queen", "queen_seraphine", "silverhart_queen_human_female"]
	if not seraphine_counsel_dialogue.is_empty() and not is_seraphine_queen:
		return seraphine_counsel_dialogue
	var wren_crown_dialogue := WREN_CROWN_DIALOGUE.dialogue_for_npc(simulation, npc_id)
	if not wren_crown_dialogue.is_empty():
		if is_seraphine_queen and not seraphine_counsel_dialogue.is_empty():
			var combined_queen_choices: Array = wren_crown_dialogue.get("choices", []).duplicate(true)
			for counsel_choice in seraphine_counsel_dialogue.get("choices", []):
				var already_offered := false
				for existing_choice in combined_queen_choices:
					if String(existing_choice.get("id", "")) == String(counsel_choice.get("id", "")):
						already_offered = true
						break
				if String(counsel_choice.get("id", "")) != "conversation_end" and not already_offered:
					combined_queen_choices.append(counsel_choice.duplicate(true))
			wren_crown_dialogue["choices"] = combined_queen_choices
		return wren_crown_dialogue
	var mirabel_dialogue := MIRABEL_CONCORDANCE_DIALOGUE.dialogue_for_npc(simulation, npc_id)
	if not mirabel_dialogue.is_empty():
		var base_dialogue: Dictionary = {}
		if npc_id == THIEVES_GUILD_CONTENT.CORVIN_ID or npc_id in ["corvin_ashe", "thieves_guildmaster"]:
			base_dialogue = THIEVES_GUILD_CONTENT.dialogue_for_npc(simulation, npc_id)
		elif npc_id == "mirella_thorn":
			base_dialogue = DISCIPLE_EXPOSED_CONTENT.dialogue_for_disciple(simulation)
		if base_dialogue.is_empty():
			return mirabel_dialogue
		var merged_dialogue: Dictionary = base_dialogue.duplicate(true)
		var merged_choices: Array = merged_dialogue.get("choices", []).duplicate(true)
		for quest_choice in mirabel_dialogue.get("choices", []):
			var exists := false
			for existing_choice in merged_choices:
				if String(existing_choice.get("id", "")) == String(quest_choice.get("id", "")):
					exists = true
					break
			if not exists:
				merged_choices.append(quest_choice.duplicate(true))
		merged_dialogue["choices"] = merged_choices
		return merged_dialogue
	var wren_price_dialogue := WREN_PRICE_DIALOGUE.dialogue_for_npc(simulation, npc_id)
	if not wren_price_dialogue.is_empty():
		return wren_price_dialogue
	if npc_id.to_lower() in ["petra_hollis", "petra_hollis_human_female", "millbrook_petra_hollis"]:
		var petra_dialogue := MILLBROOK_RESIDENT_DIALOGUE.dialogue_for_npc(simulation, "millbrook_petra_hollis")
		var wren_parents_dialogue := WREN_PARENTS_DIALOGUE.dialogue_for_npc(simulation, npc_id)
		if not wren_parents_dialogue.is_empty():
			petra_dialogue = wren_parents_dialogue
		return MILLBROOK_DRAGON_CONTENT.decorate_resident_dialogue(simulation, npc_id, petra_dialogue)
	if npc_id in [AELWEN_LIVING_ACCORD_CONTENT.AELWEN_ID, "elf_queen_elf_female", "queen_aelwen", WIZARD_VENDETTA_CONTENT.QUEEN_ID, AELWEN_LIVING_ACCORD_CONTENT.SERAPHINE_ID, SERAPHINE_GOVERNANCE_ARC.QUEEN_ID, "silverhart_queen_human_female", "queen_seraphine"]:
		var living_accord_state := simulation.campaign_journal.quest_state(AELWEN_LIVING_ACCORD_CONTENT.QUEST_ID)
		var living_accord_status := String(living_accord_state.get("status", ""))
		# The elf queen also owns the earlier Silver Accord seal hand-off. Do not
		# shadow that conversation until The Living Accord is actually available.
		if living_accord_status in ["active", "completed"] or AELWEN_LIVING_ACCORD_CONTENT.can_start(simulation.campaign_journal):
			var aelwen_id := AELWEN_LIVING_ACCORD_CONTENT.AELWEN_ID if npc_id == WIZARD_VENDETTA_CONTENT.QUEEN_ID else npc_id
			var living_accord_dialogue := AELWEN_LIVING_ACCORD_CONTENT.dialogue_for_npc(simulation, aelwen_id)
			if not living_accord_dialogue.is_empty():
				var wizard_queen_dialogue := WIZARD_VENDETTA_CONTENT.dialogue_for_npc(simulation, WIZARD_VENDETTA_CONTENT.QUEEN_ID)
				if not wizard_queen_dialogue.is_empty():
					var combined_choices: Array = living_accord_dialogue.get("choices", [])
					combined_choices.append({
						"id": "wizard_vendetta_open_queen",
						"label": "I have another matter concerning Court Wizard Thessaly."
					})
					living_accord_dialogue["choices"] = combined_choices
				if not seraphine_counsel_dialogue.is_empty():
					var merged_choices: Array = living_accord_dialogue.get("choices", []).duplicate(true)
					for arc_choice in seraphine_counsel_dialogue.get("choices", []):
						var arc_choice_id := String(arc_choice.get("id", ""))
						var already_present := false
						for existing_choice in merged_choices:
							if String(existing_choice.get("id", "")) == arc_choice_id:
								already_present = true
								break
						if arc_choice_id != "conversation_end" and not already_present:
							merged_choices.append(arc_choice)
					living_accord_dialogue["choices"] = merged_choices
				return living_accord_dialogue
	if not seraphine_counsel_dialogue.is_empty():
		return seraphine_counsel_dialogue
	if npc_id in [WIZARD_VENDETTA_CONTENT.CORSTANE_ID, "lady_corstane", WIZARD_VENDETTA_CONTENT.THESSALY_ID, "court_wizard_thessaly", WIZARD_VENDETTA_CONTENT.QUEEN_ID, "elf_queen"]:
		var wizard_dialogue := WIZARD_VENDETTA_CONTENT.dialogue_for_npc(simulation, npc_id)
		if not wizard_dialogue.is_empty():
			return wizard_dialogue
	if npc_id in ["fenn_oakheart", "brother_alden"]:
		var npc_state := simulation.get_character(npc_id)
		var evergreen_choices := EVERGREEN_DIALOGUE.suggested_topics_for_character(simulation, npc_id)
		if npc_state == null or evergreen_choices.is_empty():
			return {}
		evergreen_choices.append({"id": "conversation_end", "label": "That's all for now.", "text": ""})
		return {"speaker": npc_state.display_name, "text": "", "choices": evergreen_choices}
	if npc_id in DRUID_GROVE_CONTENT.NESSA_IDS:
		var nessa_dialogue := DRUID_GROVE_CONTENT.dialogue_for_nessa(simulation)
		var accord_nessa_dialogue := AELWEN_LIVING_ACCORD_CONTENT.dialogue_for_npc(simulation, npc_id)
		if not accord_nessa_dialogue.is_empty():
			var nessa_choices: Array[Dictionary] = []
			for choice_value in nessa_dialogue.get("choices", []):
				if choice_value is Dictionary:
					nessa_choices.append(choice_value.duplicate(true))
			for choice_value in accord_nessa_dialogue.get("choices", []):
				if choice_value is Dictionary:
					nessa_choices.append(choice_value.duplicate(true))
			nessa_dialogue["choices"] = nessa_choices
		return nessa_dialogue
	if npc_id in [DRUID_GROVE_CONTENT.UNICORN_ID, "wild_unicorn_monster"]:
		return DRUID_GROVE_CONTENT.dialogue_for_unicorn(simulation)
	if npc_id in [DEL_ASHWORTH_DIALOGUE.NPC_ID, DEL_ASHWORTH_DIALOGUE.TESSA_ID, "del_ashworth", "thieves_guild_fence"]:
		return DEL_ASHWORTH_DIALOGUE.dialogue_for_npc(simulation, npc_id)
	if npc_id in [THIEVES_GUILD_CONTENT.CORVIN_ID, "corvin_ashe", "thieves_guildmaster"]:
		return THIEVES_GUILD_CONTENT.dialogue_for_npc(simulation, npc_id)
	if npc_id in [THIEVES_GUILD_CONTENT.MARSH_ID, "thieves_guild_debtor", THIEVES_GUILD_CONTENT.SILAS_ID, "thieves_guild_informant"]:
		return THIEVES_GUILD_CONTENT.dialogue_for_npc(simulation, npc_id)
	if npc_id in [TOMAS_WREN_DIALOGUE.NPC_ID, "tomas_wren", "builder_tomas"]:
		return TOMAS_WREN_DIALOGUE.dialogue_for_npc(simulation)
	if npc_id in [ELF_ARCHIVIST_CONTENT.NPC_ID, ELF_ARCHIVIST_CONTENT.DIALOGUE_ID, "loremaster_faelan"]:
		return ELF_ARCHIVIST_CONTENT.dialogue_for_npc(npc_id)
	if npc_id == NORTHWATCH_BORDER_WAR_CONTENT.QUARTERMASTER_ID:
		return NORTHWATCH_BORDER_WAR_CONTENT.quartermaster_dialogue(simulation)
	if npc_id == NORTHWATCH_BORDER_WAR_CONTENT.COMMANDER_ID:
		return NORTHWATCH_BORDER_WAR_CONTENT.commander_dialogue(simulation)
	if npc_id in ["marta_wynfield", "elder_marta"]:
		return ELDER_MARTA_CONTENT.greeting(simulation.campaign_journal, simulation.get_character(simulation.player_character_id))
	if npc_id == "corran_vale":
		return ORE_ROAD_CONTENT.greeting(simulation.campaign_journal, bool(simulation.campaign_journal.world_flags.get("emberlode_raided", false)))
	if npc_id.begins_with("emberlode_"):
		var emberlode_dialogue := EMBERLODE_RESIDENT_DIALOGUE.dialogue_for_npc(simulation, npc_id)
		if not emberlode_dialogue.is_empty():
			return emberlode_dialogue
	if npc_id.begins_with("millbrook_"):
		var millbrook_dialogue := MILLBROOK_RESIDENT_DIALOGUE.dialogue_for_npc(simulation, npc_id)
		if not millbrook_dialogue.is_empty():
			return millbrook_dialogue
	if npc_id in ["old_hessa_dwarf_female", "old_hessa"]:
		var player := simulation.get_character(simulation.player_character_id)
		if player == null:
			return {}
		var cost := 50 + player.level * 25
		return {
			"speaker": "Old Hessa",
			"text": "Spent your points somewhere you regret? For %d gold I'll set every skill you've bought back to points, keeping only what's outside my trade — your unnatural gifts, whatever the arena burned into you, that sort of thing. Race and the classes you've taken decide how many points you'll have to spend again." % cost,
			"choices": [
				{"id": "old_hessa_retrain", "label": "Retrain me (%dg)." % cost, "text": ""},
				{"id": "conversation_end", "label": "Not right now.", "text": ""}
			]
		}
	if npc_id in ["warlord_grukk_ironhide", "companion_warlord_grukk"]:
		COMPANION_CAMPAIGN_CONTENT.register_quest_definitions(simulation.campaign_journal)
		var grukk_player := simulation.get_character(simulation.player_character_id)
		if grukk_player == null:
			return {}
		return COMPANION_CAMPAIGN_CONTENT.conversation(
			npc_id,
			simulation.campaign_journal,
			grukk_player.inventory,
			simulation.get_party_member_ids()
		)
	if npc_id in ["kesh", "orc_trader"]:
		if simulation.campaign_journal.faction_standing("orc_raiders") < 20.0:
			return {
				"speaker": "Kesh",
				"text": "Nothing for you here, human.",
				"choices": [{"id": "conversation_end", "label": "...", "text": ""}]
			}
		return {
			"speaker": "Kesh",
			"text": "Coin's coin. What do you need?",
			"choices": [
				{"id": "kesh_open_shop", "label": "Let me see your wares.", "text": ""},
				{"id": "conversation_end", "label": "Just looking.", "text": ""}
			]
		}
	if npc_id in ["bone_trader", "the_bone_trader_human_male"]:
		return {
			"speaker": "The Bone Trader",
			"text": "Everything here came off someone who isn't using it anymore. Coin's coin, and I don't ask questions — you shouldn't either.",
			"choices": [
				{"id": "bone_trader_open_shop", "label": "Let me see your wares.", "text": ""},
				{"id": "conversation_end", "label": "Just looking.", "text": ""}
			]
		}
	if npc_id == SILVER_ACCORD_CONTENT.ELARION_ID:
		var accord_dialogue := SILVER_ACCORD_CONTENT.dialogue_for_npc(simulation, npc_id)
		if not accord_dialogue.is_empty():
			return accord_dialogue
		return ELVEN_GIFT_CONTENT.greeting(simulation, simulation.get_character(simulation.player_character_id))
	if npc_id == SILVER_ACCORD_CONTENT.QUEEN_ID:
		return SILVER_ACCORD_CONTENT.dialogue_for_npc(simulation, npc_id)
	if npc_id == SYLVAN_BOWMASTER_CONTENT.NPC_ID:
		return SYLVAN_BOWMASTER_CONTENT.greeting(simulation, simulation.get_character(simulation.player_character_id))
	if npc_id == ELVEN_GIFT_CONTENT.NPC_ID:
		return ELVEN_GIFT_CONTENT.greeting(simulation, simulation.get_character(simulation.player_character_id))
	if npc_id == SILVERLEAF_TONIC_CONTENT.NPC_ID:
		return SILVERLEAF_TONIC_CONTENT.greeting(
			simulation.campaign_journal,
			simulation.get_character(simulation.player_character_id)
		)
	if npc_id in ["ambassador_brokk_stonehammer_dwarf_male", "ambassador_brokk_stonehammer", "dwarven_ambassador"]:
		return DEEPHOLDS_LETTER_CONTENT.dialogue_for_npc(simulation, npc_id)
	if npc_id in ["king_balrik_deepholm_dwarf_male", "king_balrik_deepholm", "balrik_deepholm", "dwarf_king"]:
		var letter_dialogue := DEEPHOLDS_LETTER_CONTENT.dialogue_for_npc(simulation, npc_id)
		if not letter_dialogue.is_empty():
			return letter_dialogue
		return DEEPHOLDS_QUEST_CONTENT.dialogue_for_npc(simulation, npc_id)
	if npc_id in ["deepholds_foreman", "foreman_dornik_coalbeard", "dornik_coalbeard"]:
		return DEEPHOLDS_QUEST_CONTENT.dialogue_for_npc(simulation, npc_id)
	if npc_id in ["deepholds_runesmith", "thrain_emberhand"]:
		return KRAGMOOR_RUNESMITH_CONTENT.dialogue_for_npc(simulation, npc_id)
	if npc_id in ["hendra_wells", "hendra"]:
		return greeting_for_character(simulation, npc_id)
	if npc_id == "garrick_holt":
		return HIDDEN_BODIES_CONTENT.dialogue_for_garrick(simulation)
	if npc_id == HIDDEN_BODIES_CONTENT.INVESTIGATOR_ID:
		return HIDDEN_BODIES_CONTENT.dialogue_for_investigator(simulation.campaign_journal if simulation != null else null)
	if npc_id == "wick_hallow":
		var dialogue := STOLEN_DELIVERY_CONTENT.dialogue_for_npc(simulation, npc_id)
		var pitch := IRONBOND_PITCH_CONTENT.record_wick_visit(simulation.campaign_journal if simulation != null else null)
		if bool(pitch.get("recorded", false)):
			dialogue["status_message"] = String(pitch.get("status_message", "You put in a word for the Ironbond Company with Wick Hallow."))
		return dialogue
	if npc_id == "ironbond_envoy" or npc_id == "factor_willem_drass":
		return IRONBOND_PITCH_CONTENT.dialogue_for_npc(simulation, npc_id)
	if npc_id == "oskar_vinn":
		return OSKARS_WAGER_CONTENT.dialogue_for_npc(simulation, npc_id)
	if npc_id == "reeve_aldous_finch":
		return REDDALE_CUT_CONTENT.dialogue_for_npc(simulation, npc_id)
	if npc_id == "chief_skarnub":
		return GOBLIN_THREAT_CONTENT.new().dialogue_for_allied_chief(simulation)
	if npc_id in ["captain_ilsa_rennick", "reddale_captain"]:
		return _captain_dialogue_with_counsel(simulation)
	if npc_id in ["reddale_guard", "watchman_bram_oswick"]:
		return REDDALE_WATCH_CONTENT.dialogue_for_guard(simulation)
	if npc_id in ["corvin_ashgrave_lich", "corvin_ashgrave"]:
		return _with_companion_counsel(simulation, NECROMANCER_HUNT_CONTENT.dialogue_for_lich_boss(simulation), "parley")
	if npc_id == "mirella_thorn":
		return DISCIPLE_EXPOSED_CONTENT.dialogue_for_disciple(simulation)
	return {}



static func dialogue_for_world_object(simulation: WorldSimulation, object_id: String) -> Dictionary:
	if object_id == "rune_forge":
		return CAMPAIGN_CRAFTING_SERVICE.dialogue_for_rune_forge(simulation)
	if object_id in ["goblin_scout_note", "skarn_tooth_goblin_scout_note"]:
		return REDDALE_WATCH_CONTENT.dialogue_for_goblin_scout_note(simulation)
	if object_id == "lich_phylactery_core":
		return NECROMANCER_HUNT_CONTENT.dialogue_for_phylactery_core(simulation)
	if object_id in ["sunken_deep_warning", "sunken_warning"]:
		return DEEPHOLDS_QUEST_CONTENT.dialogue_for_world_object(simulation, object_id)
	return {}

## Single world/battle integration point for both sides of the Northwatch siege.
static func resolve_northwatch_siege_outcome(simulation: WorldSimulation, outcome: String) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok": false, "reason": "missing_simulation"}
	var border_result: Dictionary = NORTHWATCH_BORDER_WAR_CONTENT.resolve_siege_outcome(simulation, outcome)
	if not bool(border_result.get("ok", false)):
		return border_result
	var spy_result: Dictionary = {}
	var world_effects: Dictionary = border_result.get("world_effects", {}).duplicate(true)
	var spy_state := simulation.campaign_journal.quest_state(GOBLIN_THREAT_CONTENT.GREENSKIN_SPY_QUEST_ID)
	if outcome == "fort_fallen" and String(spy_state.get("status", "")) == "active":
		spy_result = GOBLIN_THREAT_CONTENT.resolve_greenskin_spy_siege_outcome(simulation, outcome)
		if not bool(spy_result.get("ok", false)):
			return spy_result
		var spy_effects: Dictionary = spy_result.get("world_effects", {})
		for effect_key in spy_effects.keys():
			world_effects[effect_key] = spy_effects[effect_key]
	return {
		"ok": true,
		"applied": bool(border_result.get("applied", false)) or bool(spy_result.get("applied", false)),
		"border_war": border_result,
		"greenskin_spy": spy_result,
		"world_effects": world_effects
	}


## World/battle integration point: call when Northwatch siege resolution is authoritative.
static func resolve_greenskin_spy_siege_outcome(simulation: WorldSimulation, outcome: String) -> Dictionary:
	return GOBLIN_THREAT_CONTENT.resolve_greenskin_spy_siege_outcome(simulation, outcome)


static func resolve_lich_chapterhouse_destroyed(simulation: WorldSimulation) -> Dictionary:
	if simulation == null:
		return {"ok": false, "reason": "missing_simulation"}
	return simulation.resolve_lich_chapterhouse_destroyed()




static func investigator_encounter_for_time(simulation: WorldSimulation, current_seconds: float) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"ok":false,"reason":"missing_campaign"}
	return HIDDEN_BODIES_CONTENT.investigator_encounter_for_time(
		simulation.campaign_journal,
		current_seconds,
		simulation.get_character(HIDDEN_BODIES_CONTENT.INVESTIGATOR_ID) != null
	)


static func resolve_choice(
	simulation: WorldSimulation,
	choice: Dictionary,
	ogre_alive: bool = true
) -> Dictionary:
	if simulation == null or simulation.campaign_journal == null:
		return {"handled": false, "ok": false, "reason": "missing_campaign"}
	var choice_id := String(choice.get("id", ""))
	if choice_id.begins_with("crimson_court_"):
		return CRIMSON_COURT_CONTENT.resolve_choice(simulation, choice_id)
	if choice_id.begins_with("spy_on_baron_") or choice_id.begins_with("spy_on_guild_") or choice_id == "espionage_leave":
		return ESPIONAGE_QUEST_CONTENT.resolve_choice(simulation, choice_id)
	if choice_id.begins_with("millbrook_dragon_"):
		return MILLBROOK_DRAGON_CONTENT.resolve_choice(simulation, choice_id)
	if choice_id.begins_with("baron_tribute_"):
		var tribute_result: Dictionary = BARON_TRIBUTE_CONTENT.resolve_choice(
			simulation.campaign_journal,
			simulation.get_character(simulation.player_character_id),
			choice_id
		)
		tribute_result["handled"] = true
		return tribute_result
	if choice_id.begins_with("rune_forge_craft_") or choice_id.begins_with("thrain_smith_craft_"):
		return CAMPAIGN_CRAFTING_SERVICE.resolve_choice(simulation, choice_id)
	if choice_id.begins_with("kragmoor_runesmith_"):
		return KRAGMOOR_RUNESMITH_CONTENT.resolve_choice(simulation, choice_id)
	if choice_id.begins_with("deepholds_infestation_") or choice_id.begins_with("balrik_last_hold_") or choice_id == "sunken_deep_warning_read":
		return DEEPHOLDS_QUEST_CONTENT.resolve_choice(simulation, choice_id)
	if choice_id == "wizard_vendetta_open_queen":
		var queen_dialogue := WIZARD_VENDETTA_CONTENT.dialogue_for_npc(simulation, WIZARD_VENDETTA_CONTENT.QUEEN_ID)
		if queen_dialogue.is_empty():
			return {"handled": true, "ok": false, "reason": "queen_evidence_dialogue_unavailable"}
		return {"handled": true, "ok": true, "dialogue": queen_dialogue}
	if choice_id.begins_with("seraphine_arc_"):
		return SERAPHINE_GOVERNANCE_ARC.resolve_choice(simulation, choice_id)
	if choice_id.begins_with("wizard_vendetta_"):
		return WIZARD_VENDETTA_CONTENT.resolve_choice(simulation, choice_id)
	if choice_id.begins_with("mirabel_concordance_"):
		return MIRABEL_CONCORDANCE_DIALOGUE.resolve_choice(simulation, choice)
	if choice_id.begins_with("wren_crown_"):
		return WREN_CROWN_DIALOGUE.resolve_choice(simulation, choice)
	if choice_id.begins_with("wren_price_"):
		return WREN_PRICE_DIALOGUE.resolve_choice(simulation, choice)
	if choice_id.begins_with("nella_"):
		var player: CharacterState = simulation.get_character(simulation.player_character_id)
		return REDDALE_INNKEEPER_CONTENT.resolve_choice(simulation.campaign_journal, player, choice_id)
	if choice_id.begins_with("wren_parents_"):
		return WREN_PARENTS_DIALOGUE.resolve_dialogue_choice(simulation, choice)
	if choice_id.begins_with("aelwen_living_accord_"):
		return AELWEN_LIVING_ACCORD_CONTENT.resolve_choice(simulation, choice)
	if choice_id.begins_with("companion_evergreen:"):
		var evergreen_result := EVERGREEN_DIALOGUE.resolve_topic(simulation, choice)
		if not bool(evergreen_result.get("ok", false)):
			return {"handled": true, "ok": false, "status_message": "That conversation is not available right now."}
		return {
			"handled": true,
			"ok": true,
			"dialogue": {
				"speaker": String(evergreen_result.get("speaker", "Companion")),
				"text": String(evergreen_result.get("text", "")),
				"choices": [{"id": "conversation_end", "label": "Continue.", "text": ""}]
			}
		}
	if choice_id == "conversation_end":
		return {"handled": true, "ok": true, "close": true}
	if choice_id.begins_with("druid_grove_") or choice_id.begins_with("unicorn_tracking_"):
		return DRUID_GROVE_CONTENT.resolve_choice(simulation, choice_id)
	if choice_id.begins_with("del_ashworth_") or choice_id.begins_with("tessa_sunken_cache_") or choice_id == "tessa_fence_open_shop":
		return DEL_ASHWORTH_DIALOGUE.resolve_choice(simulation, choice_id)
	if choice_id.begins_with("thieves_guild_"):
		return THIEVES_GUILD_CONTENT.resolve_choice(simulation, choice_id)
	if choice_id.begins_with("tomas_"):
		return TOMAS_WREN_DIALOGUE.resolve_choice(simulation, choice_id)
	var player := simulation.get_character(simulation.player_character_id)
	var result: Dictionary = {}
	var status_message := ""
	var spawn_ogre := false
	var spawn_goblins := false
	var start_duel := false
	var start_brawl := false
	var nonlethal := false
	var resolve_before_death := false
	var end_at_health_fraction := 0.0
	var ally_ai_controlled := false
	var ally_ids: Array = []
	var enemy_specs: Array = []
	var loose_item_specs: Array = []
	var wake_first_enemy_id := ""
	var world_effects: Dictionary = {}


	if choice_id.begins_with("marta_"):
		var marta_result := ELDER_MARTA_CONTENT.resolve_choice(simulation.campaign_journal, player, choice_id)
		marta_result["handled"] = true
		return marta_result
	if choice_id.begins_with("emberlode_"):
		return EMBERLODE_RESIDENT_DIALOGUE.resolve_choice(simulation, choice_id)
	if choice_id.begins_with("millbrook_"):
		# Resident replies are complete dialogue transitions, not campaign
		# transactions that need the shared quest-result adapter below.
		return MILLBROOK_RESIDENT_DIALOGUE.resolve_choice(simulation, choice_id)
	if choice_id == "old_hessa_retrain":
		if player == null:
			return {"handled": true, "ok": false, "reason": "missing_player"}
		var retraining_cost := 50 + player.level * 25
		if player.gold < retraining_cost:
			return _failure("Old Hessa", "You don't have enough gold.")
		var retrain_result := SKILL_PROGRESSION.respec(player)
		if not bool(retrain_result.get("ok", false)):
			return _failure("Old Hessa", "I can't safely reconcile your skill ledger just now. No gold has been taken.")
		player.gold -= retraining_cost
		simulation.action_committed.emit(SimulationEvent.new("character_retrained", player.id, "old_hessa", {
			"gold_cost": retraining_cost,
			"refunded_points": int(retrain_result.get("refunded_points", 0)),
			"refunded_by_pool": retrain_result.get("refunded_by_pool", {}),
			"removed_ranks": retrain_result.get("removed_ranks", {})
		}))
		return {
			"handled": true,
			"ok": true,
			"close": true,
			"status_message": "Your skills have been reset — visit the character screen to respend your points.",
			"gold_spent": retraining_cost,
			"refunded_points": int(retrain_result.get("refunded_points", 0))
		}
	if choice_id == "bone_trader_open_shop":
		return {"handled": true, "ok": true, "open_merchant": true, "merchant_id": "bone_trader"}
	if choice_id == "start:orc_stronghold_trust":
		COMPANION_CAMPAIGN_CONTENT.register_quest_definitions(simulation.campaign_journal)
		var started := simulation.campaign_journal.start_quest("orc_stronghold_trust")
		if not bool(started.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(started.get("reason", "quest_start_failed"))}
		var grukk_status_message := "Quest added: Prove Your Strength."
		var follow_up: Dictionary = {}
		if bool(simulation.campaign_journal.world_flag("orc_stronghold_denning_troll_defeated", false)):
			var objective_result := COMPANION_CAMPAIGN_CONTENT.complete_objective(
				simulation.campaign_journal, "orc_stronghold_trust", "troll_slain"
			)
			if not bool(objective_result.get("ok", false)):
				return {"handled": true, "ok": false, "reason": String(objective_result.get("reason", "objective_completion_failed"))}
			grukk_status_message = "The Denning Troll is already dead. Speak with Grukk to claim your reward."
			follow_up = dialogue_for_npc(simulation, "warlord_grukk_ironhide")
		return {"handled": true, "ok": true, "quest_started": true, "status_message": grukk_status_message, "dialogue": follow_up}
	if choice_id == "orc_stronghold_troll_claim_reward":
		var player_for_reward := simulation.get_character(simulation.player_character_id)
		if player_for_reward == null:
			return {"handled": true, "ok": false, "reason": "missing_player"}
		if not bool(simulation.campaign_journal.world_flag("orc_stronghold_denning_troll_defeated", false)):
			return {"handled": true, "ok": false, "reason": "troll_not_defeated"}
		if bool(simulation.campaign_journal.world_flag("orc_stronghold_trust_reward_claimed", false)):
			return {"handled": true, "ok": false, "reason": "reward_already_claimed"}
		COMPANION_CAMPAIGN_CONTENT.register_quest_definitions(simulation.campaign_journal)
		var quest_state := simulation.campaign_journal.quest_state("orc_stronghold_trust")
		if quest_state.is_empty():
			var quest_start := simulation.campaign_journal.start_quest("orc_stronghold_trust")
			if not bool(quest_start.get("ok", false)):
				return {"handled": true, "ok": false, "reason": String(quest_start.get("reason", "quest_start_failed"))}
			quest_state = simulation.campaign_journal.quest_state("orc_stronghold_trust")
		if String(quest_state.get("status", "")) == "active":
			var objective_result := COMPANION_CAMPAIGN_CONTENT.complete_objective(
				simulation.campaign_journal, "orc_stronghold_trust", "troll_slain"
			)
			if not bool(objective_result.get("ok", false)):
				return {"handled": true, "ok": false, "reason": String(objective_result.get("reason", "objective_completion_failed"))}
		elif String(quest_state.get("status", "")) != "completed":
			return {"handled": true, "ok": false, "reason": "quest_not_completable"}
		player_for_reward.gold += 40
		player_for_reward.experience += 150
		var reputation_result := simulation.campaign_journal.adjust_faction_reputation(
			"orc_raiders", 25.0, 25.0, "Prove Your Strength reward"
		)
		if not bool(reputation_result.get("ok", false)):
			player_for_reward.gold -= 40
			player_for_reward.experience -= 150
			return {"handled": true, "ok": false, "reason": String(reputation_result.get("reason", "reputation_award_failed"))}
		simulation.campaign_journal.set_world_flag("orc_stronghold_trust_reward_claimed", true)
		simulation.action_committed.emit(SimulationEvent.new("orc_stronghold_trust_reward_claimed", player_for_reward.id, "warlord_grukk_ironhide", {
			"quest_id": "orc_stronghold_trust",
			"gold_awarded": 40,
			"experience_awarded": 150,
			"reputation_awarded": float(reputation_result.get("delta", 0.0))
		}))
		return {
			"handled": true,
			"ok": true,
			"quest_completed": true,
			"gold_awarded": 40,
			"experience_awarded": 150,
			"reputation_awarded": float(reputation_result.get("delta", 0.0)),
			"status_message": "Quest complete: Prove Your Strength  ·  +40 gold  ·  +150 XP",
			"dialogue": dialogue_for_npc(simulation, "warlord_grukk_ironhide")
		}
	if choice_id == "kesh_open_shop":
		if simulation.campaign_journal.faction_standing("orc_raiders") < 20.0:
			return {"handled": true, "ok": false, "reason": "orc_trust_required"}
		return {"handled": true, "ok": true, "open_merchant": true, "merchant_id": "kesh"}
	if choice_id.begins_with("elf_archivist_"):
		result = ELF_ARCHIVIST_CONTENT.resolve_choice(choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return result
	elif choice_id.begins_with("silver_accord_"):
		result = SILVER_ACCORD_CONTENT.resolve_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return _failure("Ambassador Elarion", "I cannot complete the accord just yet: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
		status_message = String(result.get("status_message", ""))
	elif choice_id.begins_with("sylvan_bowmaster_"):
		result = SYLVAN_BOWMASTER_CONTENT.resolve_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return result
		if bool(result.get("quest_started", false)):
			status_message = "Quest added: The Bow Remembers the Hand."
		elif bool(result.get("quest_completed", false)):
			status_message = "Quest complete: The Bow Remembers the Hand."
	elif choice_id.begins_with("elven_gift_"):
		result = ELVEN_GIFT_CONTENT.resolve_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return _failure("Ambassador Elarion", "I cannot accept those herbs just yet: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
		if bool(result.get("quest_started", false)):
			status_message = "Quest added: A Gift of Green."
		elif bool(result.get("quest_completed", false)):
			status_message = "Quest complete: A Gift of Green  ·  +15 gold  ·  +60 XP"
	elif choice_id.begins_with("silverleaf_tonic_"):
		result = SILVERLEAF_TONIC_CONTENT.resolve_choice(simulation.campaign_journal, player, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return _failure("Healer Sylwen", "I cannot use those herbs just yet: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
		if bool(result.get("quest_started", false)):
			status_message = "Quest added: A Tonic for the Sickbed."
		elif bool(result.get("quest_completed", false)):
			status_message = "Quest complete: A Tonic for the Sickbed  ·  +20 gold  ·  +50 XP"
	elif choice_id.begins_with("brokk_") or choice_id.begins_with("deepholds_letter_"):
		result = DEEPHOLDS_LETTER_CONTENT.resolve_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return result
		status_message = String(result.get("status_message", ""))
	elif choice_id.begins_with("missing_child_"):
		result = MISSING_CHILD_CONTENT.resolve_choice(
			simulation.campaign_journal,
			player,
			choice_id,
			simulation.clock.world_seconds
		)
		if not bool(result.get("ok", false)):
			return _failure("Hendra Wells", "I cannot resolve that just now: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
		if bool(result.get("quest_started", false)):
			status_message = "Quest added: The Missing Boy."
			result["dialogue"] = MISSING_CHILD_CONTENT.greeting(simulation.campaign_journal)
		elif bool(result.get("quest_completed", false)):
			var gold_awarded := int(result.get("gold_awarded", 0))
			var experience_awarded := int(result.get("experience_awarded", 0))
			status_message = "Quest complete: The Missing Boy  ·  +%d gold  ·  +%d XP" % [gold_awarded, experience_awarded]
			result["dialogue"] = MISSING_CHILD_CONTENT.greeting(simulation.campaign_journal)
	elif choice_id.begins_with("farm_wolves_"):
		result = FARM_WOLVES_CONTENT.resolve_dialogue_choice(
			simulation.campaign_journal,
			simulation.get_character("player"),
			choice_id,
			String(choice.get("text", "Take care on the road."))
		)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if bool(result.get("quest_completed", false)):
			status_message = "Quest complete: Wolves at the Farm  ·  +25 gold  ·  +150 XP"
	elif choice_id.begins_with("ironbond_courier_"):
		result = MISSING_COURIER_CONTENT.resolve_choice(simulation.campaign_journal, choice_id)
		if not bool(result.get("ok", false)):
			return _failure("Dray Coltayne", "That job cannot be recorded just now: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
		if bool(result.get("quest_started", false)):
			status_message = "Quest added: The Missing Courier  ·  +10 Ironbond reputation"
	elif choice_id.begins_with("toll_ogre_"):
		result = TOLL_TAKER_CONTENT.resolve_choice(
			simulation.campaign_journal,
			player,
			choice_id,
			ogre_alive
		)
		if not bool(result.get("ok", false)):
			return _failure("Petra Hollis", "That cannot be resolved just now: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
		spawn_ogre = choice_id == "toll_ogre_accept"
		if spawn_ogre:
			status_message = "Quest added: The Toll-Taker. The ogre is beyond the abandoned house."
	elif choice_id.begins_with("ore_road_") or choice_id.begins_with("buried_road_"):
		var spawn_hexes: Array[Vector2i] = []
		for hex_value in choice.get("spawn_hexes", []):
			if hex_value is Vector2i:
				spawn_hexes.append(hex_value)
		result = ORE_ROAD_CONTENT.resolve_dialogue_choice(simulation, choice_id, spawn_hexes)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			var failure := _failure("Corran Vale", "That cannot be done just now: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
			failure["reason"] = String(result.get("reason", ""))
			return failure
		spawn_goblins = bool(result.get("spawn_goblins", false))
		world_effects = result.get("world_effects", {})
		if bool(result.get("quest_started", false)):
			status_message = String(result.get("status_message", "Quest added: Ore Road Reopened."))
		elif bool(result.get("quest_completed", false)):
			status_message = String(result.get("status_message", "The ore wagon reaches Hollowmere safely."))
		else:
			status_message = String(result.get("status_message", ""))
	elif choice_id.begins_with("hidden_bodies_") or choice_id.begins_with("guild_investigator_"):
		result = HIDDEN_BODIES_CONTENT.resolve_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return result
		status_message = String(result.get("status_message", ""))
	elif choice_id.begins_with("oskar_wager_"):
		result = OSKARS_WAGER_CONTENT.resolve_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return result
		start_duel = bool(result.get("start_duel", false))
		nonlethal = bool(result.get("nonlethal", false))
		resolve_before_death = bool(result.get("resolve_before_death", false))
		end_at_health_fraction = float(result.get("end_at_health_fraction", 0.0))
		if result.has("status_message"):
			status_message = String(result.get("status_message", ""))
	elif choice_id.begins_with("disciple_"):
		result = DISCIPLE_EXPOSED_CONTENT.resolve_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return result
		status_message = String(result.get("status_message", ""))
		world_effects = result.get("world_effects", {})
	elif choice_id.begins_with("necromancer_hunt_counsel_open:"):
		var open_stage := choice_id.trim_prefix("necromancer_hunt_counsel_open:")
		var menu := COMPANION_MAJOR_REACTIVITY.menu_dialogue(simulation, open_stage)
		result = {"handled":true,"ok":not menu.is_empty(),"dialogue":menu}
	elif choice_id.begins_with("necromancer_hunt_counsel_line:"):
		var parts := choice_id.split(":")
		if parts.size() != 3:
			return {"handled":true,"ok":false,"reason":"invalid_counsel_choice"}
		var line := COMPANION_MAJOR_REACTIVITY.line_dialogue(simulation, String(parts[1]), String(parts[2]))
		result = {"handled":true,"ok":not line.is_empty(),"dialogue":line}
	elif choice_id.begins_with("necromancer_hunt_counsel_done:"):
		var done_stage := choice_id.trim_prefix("necromancer_hunt_counsel_done:")
		var discussion := _with_companion_counsel(simulation, NECROMANCER_HUNT_CONTENT.dialogue_for_lich_boss(simulation), "parley") if done_stage == "parley" else _captain_dialogue_with_counsel(simulation)
		result = {"handled":true,"ok":not discussion.is_empty(),"dialogue":discussion}
	elif choice_id.begins_with("necromancer_hunt_") or choice_id.begins_with("necromancer_lichdom_") or choice_id.begins_with("lich_phylactery_") or choice_id.begins_with("lich_parley_"):
		result = NECROMANCER_HUNT_CONTENT.resolve_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return result
		status_message = String(result.get("status_message", ""))
		world_effects = result.get("world_effects", {})
	elif choice_id == "goblin_scout_note_read":
		result = REDDALE_WATCH_CONTENT.read_goblin_scout_note(simulation)
		if not bool(result.get("ok", false)):
			return {"handled": true, "ok": false, "reason": String(result.get("reason", "note_read_failed"))}
		status_message = String(result.get("status_message", ""))
	elif choice_id in ["skarnub_start_mine_raid", "skarnub_resolve_mine_raid"]:
		result = GOBLIN_THREAT_CONTENT.new().resolve_mine_raid_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return _failure("Chief Skarnub", "That arrangement cannot be completed: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
		status_message = String(result.get("status_message", ""))
		world_effects = result.get("world_effects", {})
	elif choice_id in ["skarnub_start_spy", "skarnub_spy_status"]:
		result = GOBLIN_THREAT_CONTENT.new().resolve_greenskin_spy_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return _failure("Chief Skarnub", "That arrangement cannot be completed: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
		status_message = String(result.get("status_message", ""))
	elif choice_id.begins_with("border_war_"):
		result = NORTHWATCH_BORDER_WAR_CONTENT.resolve_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return _failure("Northwatch", "That cannot be done just now: %s." % String(result.get("reason", "unknown error")).replace("_", " "))
		status_message = String(result.get("status_message", ""))
		world_effects = result.get("world_effects", {})
	elif choice_id.begins_with("reddale_missing_watch_") or choice_id.begins_with("eyes_on_border_"):
		result = REDDALE_WATCH_CONTENT.resolve_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			var speaker := "Watchman Bram Oswick" if choice_id == "eyes_on_border_bury" else "Captain Ilsa Rennick"
			var message := "You don't have enough gold." if String(result.get("reason", "")) == "insufficient_gold" else "That cannot be resolved just now: %s." % String(result.get("reason", "unknown error")).replace("_", " ")
			return _failure(speaker, message)
		status_message = String(result.get("status_message", ""))
	elif choice_id.begins_with("reddale_cut_"):
		result = REDDALE_CUT_CONTENT.resolve_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return result
		status_message = String(result.get("status_message", ""))
		world_effects = result.get("world_effects", {})
	elif choice_id == "tavern_brawl_start":
		var brawl_spawn_hexes: Array[Vector2i] = []
		for hex_value in choice.get("spawn_hexes", []):
			if hex_value is Vector2i:
				brawl_spawn_hexes.append(hex_value)
		var brawl_loose_hexes: Array[Vector2i] = []
		for hex_value in choice.get("loose_item_hexes", []):
			if hex_value is Vector2i:
				brawl_loose_hexes.append(hex_value)
		result = TAVERN_BRAWL_CONTENT.begin(simulation, brawl_spawn_hexes, brawl_loose_hexes)
		if not bool(result.get("ok", false)):
			return {"handled":true,"ok":false,"reason":String(result.get("reason", "brawl_unavailable"))}
		start_brawl = bool(result.get("start_brawl", false))
		ally_ai_controlled = bool(result.get("ally_ai_controlled", false))
		ally_ids = result.get("ally_ids", [])
		enemy_specs = result.get("enemy_specs", [])
		loose_item_specs = result.get("loose_item_specs", [])
		wake_first_enemy_id = String(result.get("wake_first_enemy_id", ""))
		status_message = String(result.get("status_message", ""))
	elif choice_id.begins_with("ironbond_pitch_"):
		result = IRONBOND_PITCH_CONTENT.resolve_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return result
		if bool(result.get("quest_started", false)) or bool(result.get("quest_completed", false)):
			status_message = String(result.get("status_message", ""))
	elif choice_id.begins_with("stolen_delivery_") or choice_id == "wick_donate_stores":
		result = STOLEN_DELIVERY_CONTENT.resolve_choice(simulation, choice_id)
		if not bool(result.get("handled", false)):
			return {"handled": false}
		if not bool(result.get("ok", false)):
			return result
		if bool(result.get("quest_started", false)):
			status_message = String(result.get("status_message", "Quest added: A Snatched Delivery."))
		elif bool(result.get("quest_completed", false)):
			status_message = String(result.get("status_message", "Quest complete: A Snatched Delivery."))
		elif result.has("status_message"):
			status_message = String(result.get("status_message", ""))
		world_effects = result.get("world_effects", {})
	else:
		return {"handled": false}

	if not world_effects.is_empty():
		simulation.campaign_journal.apply_world_effects(world_effects, choice_id)
	if bool(result.get("companion_fallout", false)):
		simulation.action_committed.emit(SimulationEvent.new("lich_companion_fallout_applied", player.id, "", {
			"source": "corvin_ashgrave",
			"departed_companion_ids": result.get("departed_companions", []),
			"wren_transformed": bool(result.get("wren_transformed", false)),
			"wren_id": String(result.get("wren_id", ""))
		}))
	if choice_id.begins_with("lich_parley_") and bool(result.get("quest_completed", false)):
		simulation.action_committed.emit(SimulationEvent.new("necromancer_lichdom_completed", "corvin_ashgrave_lich", player.id, {
			"resolution": String(result.get("resolution", "")),
			"world_effects": world_effects,
			"status_message": status_message
		}))
	var dialogue: Variant = result.get("dialogue", {})
	var has_dialogue: bool = dialogue is Dictionary and not dialogue.is_empty()
	var close_when_empty := choice_id.begins_with("brokk_") or choice_id.begins_with("ironbond_courier_") or choice_id.begins_with("toll_ogre_") or (choice_id == "ore_road_depart" and spawn_goblins) or (choice_id == "ore_road_check_ambush" and bool(result.get("quest_completed", false))) or bool(result.get("close", false)) or choice_id in ["missing_child_decline", "missing_child_wait", "buried_road_accept", "elf_archivist_leave", "elf_archivist_thanks"]
	return {
		"handled": bool(result.get("handled", true)),
		"ok": true,
		"dialogue": dialogue if has_dialogue else {},
		"status_message": status_message,
		"quest_started": bool(result.get("quest_started", false)),
		"quest_completed": bool(result.get("quest_completed", false)),
		"sally_started": bool(result.get("sally_started", false)),
		"reason": String(result.get("reason", "")),
		"spawn_ogre": spawn_ogre,
		"spawn_goblins": spawn_goblins,
		"enemy_ids": result.get("enemy_ids", []),
		"start_duel": start_duel,
		"nonlethal": nonlethal,
		"resolve_before_death": resolve_before_death,
		"end_at_health_fraction": end_at_health_fraction,
		"start_brawl": start_brawl,
		"brawl_triggered": bool(result.get("brawl_triggered", false)),
		"ally_ai_controlled": ally_ai_controlled,
		"required_party_member_id": String(result.get("required_party_member_id", "")),
		"ally_ids": ally_ids,
		"enemy_specs": enemy_specs,
		"loose_item_specs": loose_item_specs,
		"wake_first_enemy_id": wake_first_enemy_id,
		"world_effects": world_effects,
		"companion_fallout": bool(result.get("companion_fallout", false)),
		"departed_companions": result.get("departed_companions", []),
		"wren_transformed": bool(result.get("wren_transformed", false)),
		"wren_id": String(result.get("wren_id", "")),
		"close": close_when_empty and bool(result.get("handled", false)) and not has_dialogue
	}



static func _captain_dialogue_with_counsel(simulation: WorldSimulation) -> Dictionary:
	var disciple_dialogue := DISCIPLE_EXPOSED_CONTENT.dialogue_for_captain(simulation)
	if not disciple_dialogue.is_empty():
		return disciple_dialogue
	var dialogue := NECROMANCER_HUNT_CONTENT.dialogue_for_captain(simulation)
	if not dialogue.is_empty():
		var stage := ""
		for choice_value in dialogue.get("choices", []):
			var choice: Dictionary = choice_value
			var choice_id := String(choice.get("id", ""))
			if choice_id == "necromancer_hunt_accept":
				stage = "hunt"
				break
			if choice_id == "necromancer_lichdom_accept":
				stage = "lich"
				break
		return _with_companion_counsel(simulation, dialogue, stage)
	return REDDALE_WATCH_CONTENT.dialogue_for_captain(simulation)


static func _with_companion_counsel(simulation: WorldSimulation, dialogue: Dictionary, stage: String) -> Dictionary:
	if dialogue.is_empty() or stage.is_empty():
		return dialogue
	if COMPANION_MAJOR_REACTIVITY.counsel_lines(simulation, stage).is_empty():
		return dialogue
	var choices: Array[Dictionary] = []
	for choice_value in dialogue.get("choices", []):
		if choice_value is Dictionary:
			choices.append(choice_value.duplicate(true))
	choices.append({
		"id":"necromancer_hunt_counsel_open:%s" % stage,
		"label":"Look to your companions before answering." if stage == "parley" else "Ask the companions what they make of this."
	})
	dialogue["choices"] = choices
	return dialogue


static func _failure(speaker: String, message: String) -> Dictionary:
	return {
		"handled": true,
		"ok": false,
		"dialogue": {
			"speaker": speaker,
			"text": message,
			"choices": [{"id": "continue", "label": "Understood.", "text": ""}]
		}
	}
