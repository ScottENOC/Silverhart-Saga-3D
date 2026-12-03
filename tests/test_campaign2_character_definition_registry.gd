extends SceneTree

const REGISTRY = preload("res://scripts/world/campaign2_character_definition_registry.gd")

func _initialize() -> void:
	var registry = REGISTRY.new()
	if not registry.validation_errors.is_empty():
		push_error("Character definition registry failed: %s" % registry.validation_errors)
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
	for location in multistory_manifest.get("locations", []):
		for floor in location.get("floors", []):
			for actor in floor.get("actors", []):
				var actor_id := String(actor.get("character_id", actor.get("id", "")))
				if actor_id.is_empty() or registry.get_character(actor_id).is_empty():
					push_error("Multi-story floor actor %s in %s floor %s has no character definition." % [actor_id, String(location.get("id", "")), str(floor.get("floor", 0))])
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
	var bone_trader := registry.get_character("bone_trader")
	if bone_trader.is_empty():
		push_error("The Bone Trader must resolve as a character-owned identity without a settlement placement.")
		quit(1)
		return
	if String(bone_trader.get("name", "")) != "The Bone Trader" or String(bone_trader.get("title", "")) != "Grave-Goods Merchant" or String(bone_trader.get("dialogue_id", "")) != "bone_trader":
		push_error("The Bone Trader must preserve the source-authored merchant identity and dialogue ID.")
		quit(1)
		return
	if String(bone_trader.get("race", "")) != "human" or String(bone_trader.get("gender", "")) != "male" or String(bone_trader.get("side", "")) != "neutral" or bone_trader.has("faction_id"):
		push_error("The Bone Trader must remain a neutral human merchant without a faction.")
		quit(1)
		return
	if bone_trader.has("position"):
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

	var legacy_roster_file := FileAccess.open("res://data/characters/legacy_named_npcs.json", FileAccess.READ)
	if legacy_roster_file == null:
		push_error("The Hex-crpg named NPC source roster must be available to the registry.")
		quit(1)
		return
	var legacy_roster_data: Variant = JSON.parse_string(legacy_roster_file.get_as_text())
	if not legacy_roster_data is Dictionary:
		push_error("The Hex-crpg named NPC source roster must parse as an object.")
		quit(1)
		return
	var legacy_roster: Variant = legacy_roster_data.get("named_npcs", [])
	if not legacy_roster is Array or legacy_roster.size() != 98:
		push_error("Expected all 98 source named NPC identities; got %s." % (legacy_roster.size() if legacy_roster is Array else "invalid roster"))
		quit(1)
		return
	for source_entry_value in legacy_roster:
		if not source_entry_value is Dictionary:
			push_error("Every source named NPC entry must be an object.")
			quit(1)
			return
		var source_entry: Dictionary = source_entry_value
		var source_id := String(source_entry.get("id", ""))
		var source_name := String(source_entry.get("display_name", ""))
		var resolved := registry.get_character(source_id)
		if source_id.is_empty() or source_name.is_empty() or resolved.is_empty():
			push_error("Source named NPC did not resolve through the campaign registry: %s (%s)." % [source_id, source_name])
			quit(1)
			return
		if String(resolved.get("name", resolved.get("display_name", ""))) != source_name:
			push_error("Source named NPC identity mismatch for %s." % source_id)
			quit(1)
			return
		if String(resolved.get("race", "")) != String(source_entry.get("race", "")) or String(resolved.get("gender", "")) != String(source_entry.get("gender", "")):
			push_error("Source race/gender identity was not retained for %s." % source_id)
			quit(1)
			return
		var source_appearance: Dictionary = source_entry.get("appearance", {})
		var resolved_appearance: Dictionary = resolved.get("appearance", {})
		if source_appearance.is_empty() or resolved_appearance.is_empty():
			push_error("Source-authored appearance must be available for %s." % source_id)
			quit(1)
			return
		for appearance_key in source_appearance:
			if resolved_appearance.get(appearance_key) != source_appearance[appearance_key]:
				push_error("Source-authored appearance field %s was not retained for %s." % [appearance_key, source_id])
				quit(1)
				return
	var supplemental_file := FileAccess.open("res://data/characters/campaign2_named_npc_profiles.json", FileAccess.READ)
	var hollowmere_file := FileAccess.open("res://data/characters/hollowmere_npcs.json", FileAccess.READ)
	if supplemental_file == null or hollowmere_file == null:
		push_error("Both supplemental and Hollowmere identity catalogues must be available.")
		quit(1)
		return
	var supplemental_data: Variant = JSON.parse_string(supplemental_file.get_as_text())
	var hollowmere_data: Variant = JSON.parse_string(hollowmere_file.get_as_text())
	if not supplemental_data is Dictionary or not hollowmere_data is Dictionary:
		push_error("Supplemental and Hollowmere identity catalogues must parse as objects.")
		quit(1)
		return
	var supplemental_entries: Variant = supplemental_data.get("characters", [])
	var hollowmere_entries: Variant = hollowmere_data.get("characters", [])
	if not supplemental_entries is Array or supplemental_entries.size() != 52 or not hollowmere_entries is Array or hollowmere_entries.size() != 22:
		push_error("Expected 52 supplemental and 22 Hollowmere identity profiles.")
		quit(1)
		return
	for profile_value in supplemental_entries + hollowmere_entries:
		if not profile_value is Dictionary:
			push_error("Every supplemental identity profile must be an object.")
			quit(1)
			return
		var profile_entry: Dictionary = profile_value
		var profile_id := String(profile_entry.get("id", ""))
		var profile_name := String(profile_entry.get("name", ""))
		var resolved_profile := registry.get_character(profile_id)
		if profile_id.is_empty() or profile_name.is_empty() or resolved_profile.is_empty():
			push_error("Supplemental/Hollowmere NPC did not resolve through the registry: %s." % profile_id)
			quit(1)
			return
		if String(resolved_profile.get("name", resolved_profile.get("display_name", ""))) != profile_name:
			push_error("Supplemental/Hollowmere NPC identity mismatch for %s." % profile_id)
			quit(1)
			return

	var corvin_elf := registry.get_character("corvin_ashe_elf_male")
	var corvin_human := registry.get_character("corvin_ashe_human_male")
	if String(corvin_elf.get("id", "")) != "corvin_ashe" or String(corvin_elf.get("race", "")) != "elf" or String(corvin_elf.get("gender", "")) != "male":
		push_error("The elf Corvin Ashe must resolve to his own canonical actor, not the human guildmaster with the same name.")
		quit(1)
		return
	if String(corvin_human.get("id", "")) != "corvin_ashe_guildmaster" or String(corvin_human.get("race", "")) != "human" or String(corvin_human.get("gender", "")) != "male":
		push_error("The human Corvin Ashe guildmaster must remain distinct from the elf rare-goods dealer.")
		quit(1)
		return
	var hall_guard_male := registry.get_character("hall_guard_dwarf_male")
	var hall_guard_female := registry.get_character("hall_guard_dwarf_female")
	if String(hall_guard_male.get("id", "")) != "hall_guard_01" or String(hall_guard_male.get("gender", "")) != "male":
		push_error("The male dwarf Hall Guard alias must resolve to the male actor.")
		quit(1)
		return
	if String(hall_guard_female.get("id", "")) != "hall_guard_02" or String(hall_guard_female.get("gender", "")) != "female":
		push_error("The female dwarf Hall Guard alias must resolve to the female actor.")
		quit(1)
		return

	var garrick_legacy_alias := registry.get_character("garrick_holt_human_male")
	if String(garrick_legacy_alias.get("id", "")) != "garrick_holt":
		push_error("Legacy roster IDs must resolve to the existing canonical Hollowmere actor ID.")
		quit(1)
		return

	print("Campaign 2 character definition registry tests passed.")
	quit(0)
