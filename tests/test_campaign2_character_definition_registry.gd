extends SceneTree

const REGISTRY = preload("res://scripts/world/campaign2_character_definition_registry.gd")

func _initialize() -> void:
	var registry = REGISTRY.new()
	if not registry.validation_errors.is_empty():
		push_error("Character definition registry failed: " + str(registry.validation_errors))
		quit(1)
		return
	var bone_trader := registry.get_character("bone_trader")
	var legacy_bone_trader := registry.get_character("the_bone_trader_human_male")
	if bone_trader.is_empty() or legacy_bone_trader.is_empty() or bone_trader != legacy_bone_trader:
		push_error("The Bone Trader legacy ID must resolve to the same canonical authored profile.")
		quit(1)
		return
	if String(bone_trader.get("id", "")) != "bone_trader" or registry.character_ids().count("the_bone_trader_human_male") != 0:
		push_error("The Bone Trader must have one canonical registry identity, not two profile entries.")
		quit(1)
		return
	var wren := registry.get_character("wren_talbot")
	var dray := registry.get_character("dray_coltayne")
	var garrick := registry.get_character("garrick_holt")
	if wren.get("starting_equipment", []) != ["hunting_bow", "light_armor", "wooden_shield"]:
		push_error("Wren's starting equipment must be owned by her canonical character definition.")
		quit(1)
		return
	if dray.get("starting_equipment", []) != ["sword", "medium_armor", "wooden_shield"]:
		push_error("Dray's starting equipment must be owned by his canonical character definition.")
		quit(1)
		return
	if garrick.get("starting_equipment", null) != []:
		push_error("An explicitly empty starting loadout must remain distinct from missing equipment data.")
		quit(1)
		return
	var bone_appearance: Dictionary = bone_trader.get("appearance", {})
	if String(bone_appearance.get("hair_style", "")) != "long01" or String(bone_appearance.get("eye_colour", "")) != "green":
		push_error("Merging the Bone Trader alias must preserve the complete source-authored appearance.")
		quit(1)
		return
	var settlement_character_aliases := {
		"petra_voss": ["guildmaster_petra_voss_human_female", "Guildmaster Petra Voss", "reddale_guildmaster"],
		"baron_corwin_aldervale": ["baron_corwin_aldervale_human_male", "Baron Corwin Aldervale", "reddale_baron"],
		"high_cleric_adelram": ["high_cleric_adelram_human_male", "High Cleric Adelram", "high_cleric_adelram"]
	}
	for legacy_id in settlement_character_aliases:
		var expected: Array = settlement_character_aliases[legacy_id]
		var canonical_id := String(expected[0])
		var legacy_profile := registry.get_character(legacy_id)
		var canonical_profile := registry.get_character(canonical_id)
		if registry.canonical_character_id(legacy_id) != canonical_id or legacy_profile != canonical_profile:
			push_error("Settlement and campaign placements must resolve to one canonical NPC identity: %s" % legacy_id)
			quit(1)
			return
		if String(canonical_profile.get("id", "")) != canonical_id or String(canonical_profile.get("name", "")) != String(expected[1]) or String(canonical_profile.get("dialogue_id", "")) != String(expected[2]):
			push_error("Canonical NPC profile identity or dialogue route was not preserved: %s" % canonical_id)
			quit(1)
			return
		if registry.character_ids().count(legacy_id) != 0 or registry.character_ids().count(canonical_id) != 1:
			push_error("Aliased settlement placement must not create a second character registry entry: %s" % legacy_id)
			quit(1)
			return
	var petra := registry.get_character("petra_hollis")
	var quartermaster := registry.get_character("border_war_quartermaster")
	var mirabel := registry.get_character("mirabel_quill")
	var reyna := registry.get_character("reyna_fletcher")
	var hendra := registry.get_character("hendra_wells")
	var tam := registry.get_character("tam_wells")
	var renn := registry.get_character("renn_ashby")
	if hendra.is_empty() or tam.is_empty() or renn.is_empty():
		push_error("Hendra and Tam must resolve from supplemental named NPC profiles without settlement placements.")
		quit(1)
		return
	if String(hendra.get("dialogue_id", "")) != "hendra_wells" or String(tam.get("name", "")) != "Tam Wells" or String(renn.get("name", "")) != "Renn Ashby":
		push_error("The Missing Boy NPC identities and Hendra's dialogue ID must remain source-authored.")
		quit(1)
		return
	var renn_appearance: Dictionary = renn.get("appearance", {})
	if String(renn.get("dialogue_id", "")) != "guild_investigator" or String(renn.get("faction_id", "")) != "ironbond_company" or String(renn.get("color", "")) != "#7d8fa8":
		push_error("Renn must retain her Ironbond investigator dialogue and faction identity.")
		quit(1)
		return
	if String(renn_appearance.get("hair_style", "")) != "bob01" or String(renn_appearance.get("eye_colour", "")) != "blue" or String(renn_appearance.get("hair_colour", "")) != "#C6A16B":
		push_error("Renn's source-authored Ara appearance must remain intact.")
		quit(1)
		return
	if hendra.has("position") or tam.has("position") or renn.has("position"):
		push_error("Quest-spawned Hendra and Tam profiles must not invent world placement coordinates.")
		quit(1)
		return
	if petra.is_empty() or quartermaster.is_empty() or mirabel.is_empty() or reyna.is_empty():
		push_error("Millbrook character-owned profiles must resolve independently of settlement placements.")
		quit(1)
		return
	if String(petra.get("name", "")) != "Petra Hollis":
		push_error("Petra's character identity was not preserved.")
		quit(1)
		return
	if String(quartermaster.get("name", "")) != "Quartermaster Rurik Voss":
		push_error("Quartermaster identity was not preserved.")
		quit(1)
		return
	if petra.get("appearance", {}).is_empty() or quartermaster.get("appearance", {}).is_empty() or mirabel.get("appearance", {}).is_empty() or reyna.get("appearance", {}).is_empty():
		push_error("Character appearance must remain in character-owned definitions.")
		quit(1)
		return
	var mirabel_appearance: Dictionary = mirabel.get("appearance", {})
	if String(mirabel.get("dialogue_id", "")) != "mirabel_quill" or String(mirabel_appearance.get("hair_style", "")) != "long01":
		push_error("Mirabel identity, dialogue and long hairstyle must be preserved at the Reddale ruin.")
		quit(1)
		return
	var reyna_appearance: Dictionary = reyna.get("appearance", {})
	if String(reyna.get("dialogue_id", "")) != "reyna_fletcher" or String(reyna_appearance.get("hair_style", "")) != "braid01":
		push_error("Reyna identity, dialogue and braid hairstyle must be preserved at Old Mac’s Farmstead.")
		quit(1)
		return
	var brokk := registry.get_character("ambassador_brokk_stonehammer")
	var toren := registry.get_character("ambassador_toren_aldwyn")
	if brokk.is_empty() or toren.is_empty():
		push_error("Brokk and Toren must resolve from the authored Silverhart NPC catalogue.")
		quit(1)
		return
	if String(brokk.get("dialogue_id", "")) != "dwarven_ambassador" or String(toren.get("dialogue_id", "")) != "corvane_ambassador":
		push_error("The Silverhart ambassador profiles must preserve their source dialogue IDs.")
		quit(1)
		return
	var cassia := registry.get_character("ambassador_cassia_wren")
	var cassia_appearance: Dictionary = cassia.get("appearance", {})
	if cassia.is_empty() or String(cassia.get("dialogue_id", "")) != "aldenreach_ambassador":
		push_error("Cassia must remain an authored Silverhart ambassador with her dialogue route.")
		quit(1)
		return
	if String(cassia_appearance.get("hair_style", "")) != "cornrows" or String(cassia_appearance.get("hair_colour", "")) != "#241A16" or String(cassia_appearance.get("eye_colour", "")) != "hazel":
		push_error("Cassia's source-authored Ara hair, eye and colour profile must be applied to her streamed actor.")
		quit(1)
		return
	if not is_equal_approx(float(cassia_appearance.get("height", -1.0)), 0.46) or not is_equal_approx(float(cassia_appearance.get("muscle", -1.0)), 0.83):
		push_error("Cassia's source-authored Ara body proportions must be retained.")
		quit(1)
		return
	var northwatch_commander := registry.get_character("northwatch_commander")
	if northwatch_commander.is_empty():
		push_error("Commander Ysolde Hart must resolve from the authored Northwatch character catalogue.")
		quit(1)
		return
	var commander_appearance: Dictionary = northwatch_commander.get("appearance", {})
	if String(northwatch_commander.get("name", "")) != "Commander Ysolde Hart" or String(northwatch_commander.get("title", "")) != "Garrison Commander of Northwatch" or String(northwatch_commander.get("dialogue_id", "")) != "northwatch_commander":
		push_error("Commander Ysolde Hart must preserve her source-authored name, title and stable dialogue ID.")
		quit(1)
		return
	if String(northwatch_commander.get("race", "")) != "human" or String(northwatch_commander.get("gender", "")) != "female" or northwatch_commander.get("class_levels", []).size() != 2:
		push_error("Commander Ysolde Hart must retain her source-authored human female fighter progression.")
		quit(1)
		return
	if not northwatch_commander.get("equipment", []).has("bow") or not northwatch_commander.get("equipment", []).has("heavy_armor") or String(commander_appearance.get("body_variant", "")) != "female":
		push_error("Commander Ysolde Hart must retain her source-authored combat equipment and female Ara body variant.")
		quit(1)
		return
	var merged_commander_position: Dictionary = northwatch_commander.get("position", {})
	if int(merged_commander_position.get("q", 999999)) != 268 or int(merged_commander_position.get("r", 999999)) != -22:
		push_error("Merging Commander Hart's character-owned profile must preserve her authored Northwatch placement.")
		quit(1)
		return
	var bowmaster := registry.get_character("sylvan_bowmaster")
	if bowmaster.is_empty():
		push_error("Bowmaster Ellandrie must resolve from the supplemental character-owned NPC profiles.")
		quit(1)
		return
	var bowmaster_appearance: Dictionary = bowmaster.get("appearance", {})
	if String(bowmaster.get("name", "")) != "Bowmaster Ellandrie" or String(bowmaster.get("title", "")) != "Warden of the Silver Bow" or String(bowmaster.get("dialogue_id", "")) != "sylvan_bowmaster":
		push_error("Bowmaster Ellandrie must preserve the source identity and existing live dialogue-service ID.")
		quit(1)
		return
	if not bowmaster.get("class_levels", []).has("fighter") or not bowmaster.get("skill_picks", []).has("bow_hit"):
		push_error("Bowmaster Ellandrie must retain her source fighter and bow-skill setup.")
		quit(1)
		return
	if String(bowmaster.get("faction_id", "")) != "elven_realm" or String(bowmaster.get("race", "")) != "elf" or String(bowmaster.get("color", "")) != "#5a7a3a" or not bowmaster.get("equipment", []).has("bow"):
		push_error("Bowmaster Ellandrie must retain her source-authored Sylvan Court and bow-user identity.")
		quit(1)
		return
	if String(bowmaster_appearance.get("hair_style", "")) != "short02" or String(bowmaster_appearance.get("eye_colour", "")) != "bluegreen" or not is_equal_approx(float(bowmaster_appearance.get("height", 0.0)), 0.48) or not is_equal_approx(float(bowmaster_appearance.get("muscle", 0.0)), 0.37):
		push_error("Bowmaster Ellandrie's source-authored appearance must be preserved.")
		quit(1)
		return
	if bowmaster.has("position"):
		push_error("Bowmaster Ellandrie's character profile must not invent a Sil'thandriel world placement.")
		quit(1)
		return
	var elarion := registry.get_character("ambassador_elarion")
	if elarion.is_empty():
		push_error("Elarion must resolve from the Silverhart envoy catalogue.")
		quit(1)
		return
	var envoy_hair_styles := {
		"ambassador_elarion": "box_braids",
		"ambassador_brokk_stonehammer": "long01",
		"ambassador_toren_aldwyn": "buzz"
	}
	for envoy_id in envoy_hair_styles:
		var envoy := registry.get_character(envoy_id)
		var envoy_appearance: Dictionary = envoy.get("appearance", {})
		if String(envoy_appearance.get("hair_style", "")) != String(envoy_hair_styles[envoy_id]):
			push_error("Source-authored Ara hair profile missing for %s." % envoy_id)
			quit(1)
			return
	if String(brokk.get("appearance", {}).get("eye_colour", "")) != "green" or String(toren.get("appearance", {}).get("eye_colour", "")) != "darkbrown":
		push_error("Brokk and Toren must retain their source-authored eye colours.")
		quit(1)
		return
	var multistory_manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/campaign2_multistory_locations.json"))
	if not multistory_manifest is Dictionary:
		push_error("Multi-story location manifest must load while validating floor actor definitions.")
		quit(1)
		return
	var seraphine_palace_actor_found := false
	for location in multistory_manifest.get("locations", []):
		for floor in location.get("floors", []):
			for actor in floor.get("actors", []):
				var actor_id := String(actor.get("character_id", actor.get("id", "")))
				if actor_id == "queen_seraphine_corrin":
					var actor_position: Dictionary = actor.get("position", {})
					seraphine_palace_actor_found = String(location.get("id", "")) == "silverhart_palace" and String(actor.get("dialogue_id", "")) == "silverhart_queen" and int(actor_position.get("q", 999999)) == 8 and int(actor_position.get("r", 999999)) == -498
				if actor_id.is_empty() or registry.get_npc_definition(actor_id).is_empty():
					push_error("Multi-story floor actor %s in %s floor %s has no authored NPC definition." % [actor_id, String(location.get("id", "")), str(floor.get("floor", 0))])
					quit(1)
					return
	if not seraphine_palace_actor_found:
		push_error("Queen Seraphine must remain placed in the Silverhart Palace great hall at her source-authored hex and dialogue ID.")
		quit(1)
		return
	if registry.get_character("dwarf_king").get("race", "") != "dwarf" or registry.get_character("hall_guard_02").get("gender", "") != "female":
		push_error("Kragmoor's source-authored dwarf actor identity and gender profiles must be preserved.")
		quit(1)
		return
	var settlement_registry := Campaign2SettlementDefinitionRegistry.new()
	if not settlement_registry.validation_errors.is_empty():
		push_error("Settlement definitions failed while checking ambassador placements: %s" % settlement_registry.validation_errors)
		quit(1)
		return
	var northwatch_keep := settlement_registry.get_definition("northwatch_keep_site")
	if northwatch_keep.is_empty():
		push_error("Northwatch Keep must resolve as a streamed settlement site.")
		quit(1)
		return
	var northwatch_placements: Array = northwatch_keep.get("placements", {}).get("characters", [])
	var commander_placement: Dictionary = {}
	for placement_value in northwatch_placements:
		if placement_value is Dictionary and String(placement_value.get("character_id", placement_value.get("id", ""))) == "northwatch_commander":
			commander_placement = placement_value
			break
	var commander_position: Variant = commander_placement.get("position", {})
	var commander_at_authored_hex := false
	if commander_position is Vector2i:
		commander_at_authored_hex = commander_position == Vector2i(268, -22)
	elif commander_position is Dictionary:
		commander_at_authored_hex = int(commander_position.get("q", 999999)) == 268 and int(commander_position.get("r", 999999)) == -22
	if commander_placement.is_empty() or not commander_at_authored_hex:
		push_error("Commander Ysolde Hart must be placed inside the Northwatch Keep at her authored hex.")
		quit(1)
		return
	var silverhart := settlement_registry.get_definition("silverhart")
	if silverhart.is_empty():
		push_error("The canonical Silverhart settlement definition must resolve.")
		quit(1)
		return
	var placement_data: Dictionary = silverhart.get("placements", {})
	var placed_ids: Array[String] = []
	for placement_value in placement_data.get("characters", []):
		if not placement_value is Dictionary:
			continue
		var placement: Dictionary = placement_value
		placed_ids.append(String(placement.get("character_id", placement.get("id", ""))))
	if not placed_ids.has("ambassador_brokk_stonehammer") or not placed_ids.has("ambassador_toren_aldwyn"):
		push_error("Brokk and Toren must remain authored NPC placements in Silverhart.")
		quit(1)
		return
	var commander_dialogue_source := FileAccess.get_file_as_string("res://scripts/world/hollow_tankard.gd")
	if not commander_dialogue_source.contains('if dialogue_id == "northwatch_commander":'):
		push_error("Commander Hart must have a live streamed-NPC dialogue route.")
		quit(1)
		return
	var tavern_source := FileAccess.get_file_as_string("res://scripts/world/hollow_tankard.gd")
	for route in [
		'if dialogue_id == "dwarven_ambassador":',
		'if dialogue_id == "corvane_ambassador":'
	]:
		if not tavern_source.contains(route):
			push_error("Missing live streamed ambassador interaction route: %s" % route)
			quit(1)
			return
	var ambassador_service := FileAccess.get_file_as_string("res://scripts/quests/campaign_ambassador_dialogue_service.gd")
	for route in [
		'if choice_id.begins_with("brokk_"):',
		'elif choice_id.begins_with("toren_"):'
	]:
		if not ambassador_service.contains(route):
			push_error("Missing shared ambassador quest choice route: %s" % route)
			quit(1)
			return

	var tavern_patron := registry.get_character("tavern_patron_human_male")
	if String(tavern_patron.get("model_path", "")) != "res://art/characters/hollowmere/tavern_patron.glb" or not ResourceLoader.exists("res://art/characters/hollowmere/tavern_patron.glb"):
		push_error("Tavern Patron must resolve the existing authored Hollowmere model asset.")
		quit(1)
		return
	var newly_profiled_core_npcs := {
		"tavern_patron_human_male": "Tavern Patron",
		"guild_assassin_human_female": "Guild Assassin",
		"tomas_wren_human_male": "Tomas Wren",
		"del_ashworth_human_male": "Del Ashworth",
		"the_bone_trader_human_male": "The Bone Trader",
		"old_hessa_dwarf_female": "Old Hessa",
		"fort_soldier_halric_human_male": "Fort Soldier Halric",
		"fort_soldier_wenna_human_female": "Fort Soldier Wenna",
		"fort_soldier_dunstan_human_male": "Fort Soldier Dunstan",
		"fort_soldier_ysolt_human_female": "Fort Soldier Ysolt",
		"fort_soldier_bram_human_male": "Fort Soldier Bram",
		"fort_soldier_cadha_human_female": "Fort Soldier Cadha",
		"sentinel_ilyndra_elf_female": "Sentinel Ilyndra",
		"sentinel_thaeril_elf_male": "Sentinel Thaeril",
		"loremaster_faelan_elf_male": "Loremaster Faelan"
	}
	for profile_id in newly_profiled_core_npcs:
		var profile := registry.get_character(profile_id)
		if profile.is_empty() or String(profile.get("name", "")) != String(newly_profiled_core_npcs[profile_id]):
			push_error("Missing source-backed core NPC identity profile: %s" % profile_id)
			quit(1)
			return
		if profile.get("appearance", {}).is_empty() or profile.has("position"):
			push_error("Core NPC identity profile must preserve appearance without inventing world placement: %s" % profile_id)
			quit(1)
			return
	var expected_dialogue_routes := {
		"tomas_wren_human_male": "builder_tomas",
		"del_ashworth_human_male": "thieves_guild_fence",
		"the_bone_trader_human_male": "bone_trader",
		"old_hessa_dwarf_female": "silverhart_retrainer",
		"loremaster_faelan_elf_male": "elf_archivist"
	}
	for profile_id in expected_dialogue_routes:
		if String(registry.get_character(profile_id).get("dialogue_id", "")) != String(expected_dialogue_routes[profile_id]):
			push_error("Source dialogue ID mismatch for core NPC: %s" % profile_id)
			quit(1)
			return
	var halric := registry.get_character("fort_soldier_halric_human_male")
	var wenna := registry.get_character("fort_soldier_wenna_human_female")
	var dunstan := registry.get_character("fort_soldier_dunstan_human_male")
	var ysolt := registry.get_character("fort_soldier_ysolt_human_female")
	var bram := registry.get_character("fort_soldier_bram_human_male")
	var cadha := registry.get_character("fort_soldier_cadha_human_female")
	for soldier in [halric, wenna, dunstan, ysolt, bram, cadha]:
		if String(soldier.get("faction_id", "")) != "silverhart_kingdom" or not soldier.get("class_levels", []).has("fighter"):
			push_error("Northwatch soldier faction and fighter identity must remain source-authored.")
			quit(1)
			return
	if not halric.get("equipment", []).has("spear") or not wenna.get("equipment", []).has("bow") or not dunstan.get("equipment", []).has("wooden_shield") or not ysolt.get("equipment", []).has("bow") or not bram.get("equipment", []).has("spear") or not cadha.get("equipment", []).has("wooden_shield"):
		push_error("Northwatch soldier source equipment distinctions must be preserved.")
		quit(1)
		return
	var sentinel := registry.get_character("sentinel_ilyndra_elf_female")
	var thaeril := registry.get_character("sentinel_thaeril_elf_male")
	if String(sentinel.get("faction_id", "")) != "elven_realm" or String(thaeril.get("faction_id", "")) != "elven_realm" or String(sentinel.get("race", "")) != "elf" or String(thaeril.get("race", "")) != "elf":
		push_error("Sil'thandriel sentinels must retain their source elven faction and race.")
		quit(1)
		return
	var canonical_bone_trader := registry.get_character("bone_trader")
	if canonical_bone_trader.is_empty():
		push_error("The Bone Trader must resolve as a character-owned identity without a settlement placement.")
		quit(1)
		return
	if String(canonical_bone_trader.get("name", "")) != "The Bone Trader" or String(canonical_bone_trader.get("title", "")) != "Grave-Goods Merchant" or String(canonical_bone_trader.get("dialogue_id", "")) != "bone_trader":
		push_error("The Bone Trader must preserve the source-authored merchant identity and dialogue ID.")
		quit(1)
		return
	if String(canonical_bone_trader.get("race", "")) != "human" or String(canonical_bone_trader.get("gender", "")) != "male" or String(canonical_bone_trader.get("side", "")) != "neutral" or canonical_bone_trader.has("faction_id"):
		push_error("The Bone Trader must remain a neutral human merchant without a faction.")
		quit(1)
		return
	if canonical_bone_trader.has("position"):
		push_error("The Bone Trader profile must not invent a crypt/barrow placement.")
		quit(1)
		return
	var guild_assassin := registry.get_character("guild_assassin_human_female")
	if String(guild_assassin.get("faction_id", "")) != "ironbond_company" or not guild_assassin.get("equipment", []).has("bow"):
		push_error("Guild Assassin must retain the source Ironbond bow-ambush identity.")
		quit(1)
		return


	var millbrook_emberlode_profiles := {"millbrook_edda_crowl":"Edda Crowl","millbrook_bran_tallow":"Bran Tallow","millbrook_brother_cale":"Brother Cale","millbrook_marda_pell":"Marda Pell","millbrook_iven_noll":"Iven Noll","millbrook_rilla_noll":"Rilla Noll","millbrook_tom_ewer":"Tom Ewer","millbrook_mae_ewer":"Mae Ewer","millbrook_elsin_ward":"Elsin Ward","millbrook_pate_durn":"Pate Durn","millbrook_sella_durn":"Sella Durn","millbrook_nim_orrel":"Nim Orrel","emberlode_mara_quill":"Mara Quill","emberlode_hobb_fen":"Hobb Fen","emberlode_dorrin_slate":"Dorrin Slate","emberlode_tansy_pike":"Tansy Pike","emberlode_sister_anwen":"Sister Anwen","emberlode_jory_kest":"Jory Kest","emberlode_elka_marrow":"Elka Marrow","emberlode_perrin_doss":"Perrin Doss","emberlode_nessa_vane":"Nessa Vane","emberlode_cal_wren":"Cal Wren"}
	var millbrook_emberlode_dialogue_ids := {"millbrook_edda_crowl":"millbrook_innkeeper","millbrook_bran_tallow":"millbrook_smith","millbrook_brother_cale":"millbrook_chapel_keeper","millbrook_marda_pell":"millbrook_storehouse","millbrook_iven_noll":"millbrook_iven","millbrook_rilla_noll":"millbrook_rilla","millbrook_tom_ewer":"millbrook_tom","millbrook_mae_ewer":"millbrook_mae","millbrook_elsin_ward":"millbrook_elsin","millbrook_pate_durn":"millbrook_pate","millbrook_sella_durn":"millbrook_sella","millbrook_nim_orrel":"millbrook_nim","emberlode_mara_quill":"emberlode_assayer","emberlode_hobb_fen":"emberlode_toolsmith","emberlode_dorrin_slate":"emberlode_supply_keeper","emberlode_tansy_pike":"emberlode_alewife","emberlode_sister_anwen":"emberlode_shrine_keeper","emberlode_jory_kest":"emberlode_jory","emberlode_elka_marrow":"emberlode_elka","emberlode_perrin_doss":"emberlode_perrin","emberlode_nessa_vane":"emberlode_nessa","emberlode_cal_wren":"emberlode_cal"}
	for profile_id in millbrook_emberlode_profiles:
		var profile := registry.get_character(profile_id)
		if profile.is_empty() or String(profile.get("name", "")) != String(millbrook_emberlode_profiles[profile_id]):
			push_error("Missing Millbrook/Emberlode resident identity profile: %s" % profile_id)
			quit(1)
			return
		var female := String(profile.get("gender", "")) == "female"
		var expected_body := "female" if female else "male"
		var appearance: Dictionary = profile.get("appearance", {})
		if String(profile.get("race", "")) != "human" or String(profile.get("body_variant", "")) != expected_body:
			push_error("Millbrook/Emberlode resident race or body variant mismatch: %s" % profile_id)
			quit(1)
			return
		if String(profile.get("dialogue_id", "")) != String(millbrook_emberlode_dialogue_ids[profile_id]):
			push_error("Source dialogue ID mismatch for resident: %s" % profile_id)
			quit(1)
			return
		if String(profile.get("faction_id", "")) != "silverhart_kingdom" or String(profile.get("side", "")) != "neutral":
			push_error("Resident faction/side must match the source settlement builder: %s" % profile_id)
			quit(1)
			return
		if appearance.is_empty() or profile.has("position"):
			push_error("Resident identity must include presentation but must not invent map placement: %s" % profile_id)
			quit(1)
			return

	var aelwen := registry.get_character("queen_aelwen_silthandriel")
	var aelwen_appearance: Dictionary = aelwen.get("appearance", {})
	if aelwen.is_empty() or String(aelwen.get("name", "")) != "Queen Aelwen Sil'thandriel":
		push_error("Queen Aelwen must resolve as her source-authored named character identity.")
		quit(1)
		return
	if String(aelwen.get("title", "")) != "Queen of the Silver Leaf" or String(aelwen.get("dialogue_id", "")) != "elf_queen":
		push_error("Queen Aelwen's title and source dialogue ID must be preserved.")
		quit(1)
		return
	if String(aelwen.get("race", "")) != "elf" or String(aelwen.get("gender", "")) != "female" or String(aelwen.get("faction_id", "")) != "elven_realm":
		push_error("Queen Aelwen's source race, gender and faction must be preserved.")
		quit(1)
		return
	if aelwen.get("class_levels", []) != ["wizard", "wizard"] or aelwen.has("position"):
		push_error("Queen Aelwen's two wizard levels must be retained without inventing a physical placement.")
		quit(1)
		return
	if String(aelwen_appearance.get("gender_presentation", "")) != "Feminine" or String(aelwen_appearance.get("pronouns", "")) != "she/her":
		push_error("Queen Aelwen must have a valid character-owned appearance presentation.")
		quit(1)
		return
	var seraphine := registry.get_character("queen_seraphine_corrin")
	if seraphine.is_empty() or String(seraphine.get("name", "")) != "Queen Seraphine Corrin":
		push_error("Queen Seraphine must resolve from her source-authored named character identity.")
		quit(1)
		return
	if String(seraphine.get("title", "")) != "Queen of the Silverhart Kingdom" or String(seraphine.get("dialogue_id", "")) != "silverhart_queen":
		push_error("Queen Seraphine's title and recurring source dialogue ID must be preserved.")
		quit(1)
		return
	if String(seraphine.get("race", "")) != "human" or String(seraphine.get("gender", "")) != "female" or String(seraphine.get("faction_id", "")) != "silverhart_kingdom":
		push_error("Queen Seraphine's source race, gender and faction must be preserved.")
		quit(1)
		return
	if seraphine.get("class_levels", []) != ["fighter", "fighter"] or not seraphine.get("equipment", []).has("nasal_helm") or not bool(seraphine.get("gold_gear", false)):
		push_error("Queen Seraphine must retain her source fighter build, helmet and gold royal equipment.")
		quit(1)
		return

	var skarnub := registry.get_monster_profile("chief_skarnub")
	var gralk := registry.get_monster_profile("gralk_bonecaster")
	if skarnub.is_empty() or gralk.is_empty():
		push_error("Chief Skarnub and Gralk must resolve through the monster-backed NPC profile registry.")
		quit(1)
		return
	if String(skarnub.get("name", "")) != "Chief Skarnub" or String(skarnub.get("monster_type", "")) != "elite_goblin" or String(skarnub.get("dialogue_id", "")) != "chief_skarnub":
		push_error("Chief Skarnub must preserve his source identity, elite goblin template and dialogue route.")
		quit(1)
		return
	var skarnub_expected_skills := {"health": 3, "axe_hit": 2, "axe_dmg": 2, "stealth_rogue": 2}
	if not _monster_skills_match(skarnub.get("custom_skills", {}), skarnub_expected_skills) or skarnub.get("custom_equipment", []) != ["axe", "medium_armor", "wooden_shield"]:
		push_error("Chief Skarnub's source combat skills and equipment must remain intact. Actual skills: %s; equipment: %s" % [str(skarnub.get("custom_skills", {})), str(skarnub.get("custom_equipment", []))])
		quit(1)
		return
	if String(gralk.get("name", "")) != "Gralk the Bonecaster" or String(gralk.get("monster_type", "")) != "elite_goblin":
		push_error("Gralk must preserve his source-authored identity and elite goblin template.")
		quit(1)
		return
	var gralk_expected_skills := {"health": 2, "learn_heal": 1, "club_hit": 1}
	if not _monster_skills_match(gralk.get("custom_skills", {}), gralk_expected_skills) or gralk.get("custom_equipment", []) != ["club"]:
		push_error("Gralk's source shaman skills and equipment must remain intact. Actual skills: %s; equipment: %s" % [str(gralk.get("custom_skills", {})), str(gralk.get("custom_equipment", []))])
		quit(1)
		return
	var nix := registry.get_monster_profile("nix_sharpear")
	var grukk := registry.get_monster_profile("warlord_grukk_ironhide")
	var grondle := registry.get_monster_profile("grondle")
	var kesh := registry.get_monster_profile("kesh")
	for profile in [nix, grukk, grondle, kesh]:
		if profile.is_empty():
			push_error("Nix, Grukk, Grondle and Kesh must resolve through the monster-backed NPC profile registry.")
			quit(1)
			return
	if String(nix.get("name", "")) != "Nix Sharpear" or String(nix.get("monster_type", "")) != "elite_goblin" or String(nix.get("dialogue_id", "")) != "nix_sharpear" or String(nix.get("faction_id", "")) != "goblin_tribe":
		push_error("Nix must retain his source goblin lieutenant identity, template, faction and dialogue ID.")
		quit(1)
		return
	var nix_expected_skills := {"health": 1, "dagger_hit": 2, "stealth_rogue": 2, "stealth_agility": 1}
	if not _monster_skills_match(nix.get("custom_skills", {}), nix_expected_skills) or nix.get("custom_equipment", []) != ["dagger", "light_armor"]:
		push_error("Nix's source combat skills and equipment must remain intact.")
		quit(1)
		return
	if String(grukk.get("name", "")) != "Warlord Grukk Ironhide" or String(grukk.get("monster_type", "")) != "orc" or String(grukk.get("dialogue_id", "")) != "orc_warlord" or String(grukk.get("faction_id", "")) != "orc_raiders":
		push_error("Grukk must retain his source orc warlord identity, template, faction and dialogue ID.")
		quit(1)
		return
	var grukk_expected_skills := {"health": 4, "meleeDamage": 3, "axe_hit": 2, "axe_dmg": 2, "heavy_armor_training": 1}
	if not _monster_skills_match(grukk.get("custom_skills", {}), grukk_expected_skills) or grukk.get("custom_equipment", []) != ["axe", "heavy_armor", "wooden_shield"]:
		push_error("Grukk's source combat skills and equipment must remain intact.")
		quit(1)
		return
	if String(grondle.get("name", "")) != "Grondle" or String(grondle.get("monster_type", "")) != "goblin" or String(grondle.get("dialogue_id", "")) != "goblin_trader" or String(grondle.get("faction_id", "")) != "goblin_tribe":
		push_error("Grondle must retain his source goblin trader identity and faction/dialogue IDs.")
		quit(1)
		return
	if String(kesh.get("name", "")) != "Kesh" or String(kesh.get("monster_type", "")) != "orc" or String(kesh.get("dialogue_id", "")) != "orc_trader" or String(kesh.get("faction_id", "")) != "orc_raiders":
		push_error("Kesh must retain his source orc trader identity and faction/dialogue IDs.")
		quit(1)
		return
	if nix.has("position") or grukk.has("position") or grondle.has("position") or kesh.has("position"):
		push_error("Monster-backed actor identity profiles must not invent settlement placements.")
		quit(1)
		return
	var malachar := registry.get_monster_profile("malachar_vessel_seeker")
	var corvin := registry.get_monster_profile("corvin_ashgrave_lich")
	if malachar.is_empty() or corvin.is_empty():
		push_error("Malachar and Corvin must resolve through the monster-backed NPC profile registry.")
		quit(1)
		return
	var malachar_expected_skills := {"health": 8, "meleeDamage": 6, "sword_hit": 3, "sword_dmg": 3, "life_drain": 2, "spectral_form": 1, "heavy_armor_training": 1}
	if String(malachar.get("monster_type", "")) != "revenant" or int(malachar.get("health", 0)) != 90 or int(malachar.get("max_health", 0)) != 90 or not _monster_skills_match(malachar.get("custom_skills", {}), malachar_expected_skills) or malachar.get("custom_equipment", []) != ["sword", "heavy_armor"] or not malachar.get("runtime_tags", []).has("necromancer_boss"):
		push_error("Malachar must retain his source revenant build, explicit 90 HP and necromancer lifecycle tag.")
		quit(1)
		return
	var corvin_expected_skills := {"health": 12, "meleeDamage": 8, "sword_hit": 4, "sword_dmg": 4, "life_drain": 3, "spectral_form": 2, "heavy_armor_training": 2}
	if String(corvin.get("monster_type", "")) != "revenant" or int(corvin.get("health", 0)) != 130 or int(corvin.get("max_health", 0)) != 130 or String(corvin.get("dialogue_id", "")) != "corvin_ashgrave_lich" or not _monster_skills_match(corvin.get("custom_skills", {}), corvin_expected_skills) or corvin.get("custom_equipment", []) != ["sword", "heavy_armor"] or not corvin.get("runtime_tags", []).has("corvin_ashgrave_lich"):
		push_error("Corvin must retain his source revenant build, explicit 130 HP, dialogue route and lich lifecycle tag.")
		quit(1)
		return
	if skarnub.has("position") or gralk.has("position") or registry.get_character("chief_skarnub").size() > 0:
		push_error("Monster-backed NPC identities must remain separate from Ara character profiles and must not invent placement.")
		quit(1)
		return

	var merra := registry.get_character("crown_archivist_merra_vale")
	var elspeth := registry.get_character("elspeth_vane")
	for profile in [merra, elspeth]:
		if profile.is_empty() or String(profile.get("race", "")) != "human" or String(profile.get("gender", "")) != "female" or String(profile.get("faction_id", "")) != "silverhart_kingdom":
			push_error("Wren's Crown chapter archivist and former comptroller must resolve as named Silverhart NPCs.")
			quit(1)
			return
		if profile.get("appearance", {}).is_empty() or not placed_ids.has(String(profile.get("id", ""))):
			push_error("Wren's Crown chapter NPCs need character-owned appearance and authored Silverhart placements.")
			quit(1)
			return
	var merra_position: Dictionary = merra.get("position", {})
	var elspeth_position: Dictionary = elspeth.get("position", {})
	if String(merra.get("name", "")) != "Crown Archivist Merra Vale" or String(merra.get("dialogue_id", "")) != "wren_crown_archivist" or int(merra_position.get("q", 999999)) != 20 or int(merra_position.get("r", 999999)) != -535:
		push_error("Merra Vale must retain her source identity, archivist dialogue ID and civic-quarter placement.")
		quit(1)
		return
	if String(elspeth.get("name", "")) != "Elspeth Vane" or String(elspeth.get("dialogue_id", "")) != "wren_former_comptroller" or int(elspeth_position.get("q", 999999)) != 44 or int(elspeth_position.get("r", 999999)) != -508:
		push_error("Elspeth Vane must retain her source identity, comptroller dialogue ID and wealthy-quarter placement.")
		quit(1)
		return

	print("Campaign 2 character definition registry tests passed.")
	quit(0)


func _monster_skills_match(actual: Variant, expected: Dictionary) -> bool:
	if not actual is Dictionary or actual.size() != expected.size():
		return false
	for skill_id in expected:
		if not actual.has(skill_id) or not is_equal_approx(float(actual[skill_id]), float(expected[skill_id])):
			return false
	return true
