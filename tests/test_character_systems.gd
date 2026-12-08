extends SceneTree

var _failures: int = 0

func _initialize() -> void:
	_test_character_round_trip()
	_test_base_health_regeneration_and_legacy_migration()
	_test_skill_catalogue_and_progression()
	_test_npc_skill_spending_and_companion_boundary()
	_test_party_roster_ownership_and_wren_policy()
	_test_campaign_character_factory()
	_test_legacy_snapshot_progression_migration()
	_test_race_class_character_creation()
	_test_canonical_weapon_skill_runtime()
	_test_core_character_skill_runtime()
	_test_additional_skill_effects()
	if _failures > 0:
		push_error("%d test assertion(s) failed." % _failures)
		quit(1)
		return
	print("Character and progression tests passed.")
	quit(0)

func _check(condition: bool, message: String = "Assertion failed") -> void:
	if not condition:
		_failures += 1
		push_error(message)
func _test_character_round_trip() -> void:
	var original := CharacterState.new("npc_garrick_holt", "Garrick Holt", Vector2i(2, -1))
	original.base_health = 100
	original.max_health = 100
	original.health = 73
	original.time_points = 87.5
	original.total_time_points_spent = 42.0
	original.skills["fastMovement"] = 2
	original.skills["timePointRate"] = 5
	original.skills["quickRecovery"] = 4
	original.sync_skill_effects()
	original.equipment["armour"] = "light_armor"
	var restored := CharacterState.from_dict(original.to_dict())
	_check(restored.id == original.id)
	_check(restored.display_name == original.display_name)
	_check(restored.axial == original.axial)
	_check(restored.health == 73)
	_check(is_equal_approx(restored.time_points, 87.5))
	_check(is_equal_approx(restored.time_points_per_tick, 1.25))
	_check(is_equal_approx(restored.total_time_points_spent, 42.0))
	_check(restored.quick_recovery_rank == 4)
	_check(int(restored.skills["fastMovement"]) == 2)
	_check(String(restored.equipment["armour"]) == "light_armor")
	original.parries_remaining = 1
	original.sidesteps_remaining = 2
	restored = CharacterState.from_dict(original.to_dict())
	_check(restored.parries_remaining == 1, "Parry allowance must survive character serialization")
	_check(restored.sidesteps_remaining == 2, "Sidestep allowance must survive character serialization")
	var carried_sword := {
		"instance_id": "item_sword_001",
		"id": "sword",
		"name": "Short sword",
		"type": "weapon",
		"equipment_slot": "weapon",
		"quantity": 1,
		"description": "A practical one-handed blade."
	}
	_check(original.add_inventory_item(carried_sword), "Character should accept a valid item instance")
	_check(not original.add_inventory_item(carried_sword), "Duplicate item instance IDs must be rejected")
	_check(original.equip_inventory_item("item_sword_001"), "An item with an equipment slot should be equippable")
	_check(String(original.equipment.get("weapon", "")) == "sword")
	_check(original.inventory.is_empty())
	restored = CharacterState.from_dict(original.to_dict())
	_check(String(restored.equipment.get("weapon", "")) == "sword")
	_check(restored.equipped_item_data.has("weapon"), "Equipped item instance data must persist")
	_check(restored.unequip_equipment_slot("weapon"), "Equipped item should be unequippable")
	_check(restored.inventory.size() == 1, "Unequipped item should return to inventory")
	_check(restored.remove_inventory_item("item_sword_001"), "Inventory item should be removable")
	_check(restored.inventory.is_empty())

func _test_base_health_regeneration_and_legacy_migration() -> void:
	var normal := CharacterCreationRules.create_player_state({
		"name": "Normal", "race": "human", "character_class": "fighter",
		"game_mode": "campaign", "campaign_id": "2", "difficulty_mode": "normal"
	}, "normal_hp_test", Vector2i.ZERO)
	_check(normal.base_health == 10 and normal.max_health == 10, "Standard characters should start from the source 10 HP base")
	var easy := CharacterCreationRules.create_player_state({
		"name": "Easy", "race": "human", "character_class": "fighter",
		"game_mode": "campaign", "campaign_id": "2", "difficulty_mode": "easy"
	}, "easy_hp_test", Vector2i.ZERO)
	_check(int(easy.skills.get("health", 0)) == 1 and easy.max_health == 20, "Easy difficulty's free Health rank should add exactly 10 HP")

	var legacy := CharacterState.from_dict({
		"id": "legacy_humanoid", "health": 50, "max_health": 100,
		"skills": {"health": 2}, "tags": ["humanoid"],
		"skill_effect_ranks_applied": {"health": 2}
	})
	_check(legacy.base_health == 10 and legacy.max_health == 30 and legacy.health == 15, "Legacy humanoid saves should migrate to 10 base HP while preserving their health percentage")
	var legacy_monster := CharacterState.from_dict({
		"id": "legacy_monster", "health": 120, "max_health": 120,
		"skills": {"health": 2}, "tags": ["campaign2_monster_npc"],
		"skill_effect_ranks_applied": {"health": 2}
	})
	_check(legacy_monster.base_health == 10 and legacy_monster.max_health == 30 and legacy_monster.health == 30, "Legacy monster factory fallback HP should migrate without removing Health skill bonuses")
	var animal := CharacterState.from_dict({
		"id": "legacy_wolf", "health": 40, "max_health": 80,
		"skills": {}, "tags": ["animal"], "creature_kind": "wolf"
	})
	_check(animal.base_health == 80 and animal.max_health == 80 and animal.health == 40, "Creature-template health must not be forced onto the humanoid 10 HP baseline")

	var regen := CharacterState.new("regen_test", "Regeneration Test")
	_check(is_equal_approx(regen.health_regeneration_per_time_point(), 0.1), "Baseline regeneration should remain 0.1 HP per TP")
	regen.skills["health_regen"] = 1
	_check(is_equal_approx(regen.health_regeneration_per_time_point(), 0.2), "Health Regeneration rank one should add 0.1 HP per TP")
	regen.skills["health_regen"] = 2
	_check(is_equal_approx(regen.health_regeneration_per_time_point(), 0.3), "Health Regeneration rank two should add 0.2 HP per TP")

	var progression := CharacterState.new("rebuild_test", "Rebuild Test")
	var built := NPCSkillSpending.build_authored(progression, "human", ["fighter"], {"health": 1}, "rebuild-health-test")
	_check(bool(built.get("ok", false)), "Authored NPC progression should build through SkillProgression")
	_check(progression.max_health == progression.base_health + int(progression.skills.get("health", 0)) * 10, "Health ranks should derive max HP from the 10 HP base")
	var reset := NPCSkillSpending.build_civilian(progression, "human")
	_check(bool(reset.get("ok", false)) and progression.max_health == 10, "Rebuilding a character as a civilian should clear old Health bonuses")
	var rebuilt := NPCSkillSpending.build_authored(progression, "human", ["fighter"], {"health": 1}, "rebuild-health-test-again", {"force_rebuild": true})
	_check(bool(rebuilt.get("ok", false)) and progression.max_health == progression.base_health + int(progression.skills.get("health", 0)) * 10, "Rebuilding progression must not stack old Health bonuses")

	var bow_user := CharacterState.new("bow_user", "Bow User")
	bow_user.equipment["weapon"] = "hunting_bow"
	bow_user.equipped_item_data["weapon"] = ItemCatalog.get_definition("hunting_bow")
	bow_user.skills["bow_hit"] = 1
	bow_user.skills["bow_dmg"] = 1
	var bow_target := CharacterState.new("bow_target", "Bow Target")
	var bow_options := CombatRules.options_with_skill_ranks(bow_user, bow_target, {})
	_check(bool(bow_options.get("is_ranged", false)) and int(bow_options.get("weapon_skill_hit_rank", 0)) == 1, "Hunting bows should use the shared ranged attack and bow-hit rules")
	_check(CombatAI.attack_range_for(bow_user) == 16, "A hunting bow should have the source 1 + 15 hex attack range")
	bow_user.skills["elf_bow_range"] = 1
	_check(CombatAI.attack_range_for(bow_user) == 20, "Elf bow-range skill should extend the hunting bow range by four hexes")
	_check(CombatRules.raw_damage(bow_user, bow_options) == 5, "Hunting bow damage should combine base damage, weapon damage and bow damage skill ranks")
	var sword_user := CharacterState.new("sword_user", "Sword User")
	sword_user.equipment["weapon"] = "sword"
	sword_user.equipped_item_data["weapon"] = ItemCatalog.get_definition("sword")
	sword_user.skills["sword_dmg"] = 1
	sword_user.skills["meleeDamage"] = 1
	var sword_options := CombatRules.options_with_skill_ranks(sword_user, bow_target, {})
	_check(CombatRules.raw_damage(sword_user, sword_options) == 7, "Melee damage should add two per weapon-damage rank and one per meleeDamage rank")

	var ranged_simulation := WorldSimulation.new()
	for q in range(0, 19):
		ranged_simulation.map_data.add_cell(Vector2i(q, 0), 0.0, true, "grass")
	var high_ground_shooter := CharacterState.new("high_ground_bow", "High Ground Bow")
	high_ground_shooter.axial = Vector2i(0, 0)
	high_ground_shooter.equipment["weapon"] = "hunting_bow"
	high_ground_shooter.equipped_item_data["weapon"] = ItemCatalog.get_definition("hunting_bow")
	ranged_simulation.map_data.add_cell(Vector2i(0, 0), 2.0, true, "grass")
	var distant_target := CharacterState.new("distant_target", "Distant Target")
	distant_target.axial = Vector2i(18, 0)
	var high_ground_validation := CombatAI.validate_attack_target(ranged_simulation, high_ground_shooter, distant_target)
	_check(bool(high_ground_validation.get("ok", false)) and int(high_ground_validation.get("range", 0)) == 18, "Ranged high ground should add the source two-hex range bonus")
	distant_target.axial = Vector2i(19, 0)
	var out_of_range := CombatAI.validate_attack_target(ranged_simulation, high_ground_shooter, distant_target)
	_check(String(out_of_range.get("reason", "")) == "target_out_of_range", "The central attack validator should reject targets beyond weapon range")
	ranged_simulation.register_character(high_ground_shooter)
	ranged_simulation.register_character(distant_target)
	var authoritative_range_result := ranged_simulation._resolve_attack_action(high_ground_shooter.id, distant_target.id, {"time_point_cost": 0.0}, 42)
	_check(String(authoritative_range_result.get("reason", "")) == "target_out_of_range", "The authoritative simulation action must reject out-of-range bow attacks")
	distant_target.axial = Vector2i(18, 0)
	ranged_simulation.map_data.cells[Vector2i(9, 0)]["blocks_vision"] = true
	ranged_simulation.map_data.cells[Vector2i(9, 0)]["vision_block_height"] = 10.0
	var blocked_shot := CombatAI.validate_attack_target(ranged_simulation, high_ground_shooter, distant_target)
	_check(String(blocked_shot.get("reason", "")) == "line_of_sight_blocked", "Ranged attacks should require source-style line of sight")
	var authoritative_los_result := ranged_simulation._resolve_attack_action(high_ground_shooter.id, distant_target.id, {"time_point_cost": 0.0}, 43)
	_check(String(authoritative_los_result.get("reason", "")) == "line_of_sight_blocked", "The authoritative simulation action must reject shots through opaque terrain")
	ranged_simulation.free()

	var fragile_target := CharacterState.new("armoured_target", "Armoured Target")
	fragile_target.armour_reduction = 10
	var guaranteed_attacker := CharacterState.new("guaranteed_attacker", "Guaranteed Attacker")
	guaranteed_attacker.to_hit_melee = 100.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var minimum_damage := CombatRules.resolve_attack(guaranteed_attacker, fragile_target, {"time_point_cost": 0.0}, rng)
	_check(bool(minimum_damage.get("hit", false)) and int(minimum_damage.get("damage", 0)) == 1, "Armour must not reduce a successful hit below the one-damage minimum")

	var mortal := CharacterState.new("mortality_test", "Mortality Test")
	_check(mortal.apply_damage(10) == "downed" and mortal.alive, "Zero HP should mean unconsciousness, not immediate death")
	_check(mortal.apply_damage(5) == "died" and not mortal.alive, "True death should occur at the source negative-half-max-HP threshold")


func _test_skill_catalogue_and_progression() -> void:
	var definitions := SkillCatalog.definitions()
	_check(definitions.size() == 257, "The source skill catalogue should contain all 186 unique entries")
	_check(int(SkillCatalog.get_skill("health").get("max_ranks", -1)) == 0, "A zero rank cap means unlimited ranks")

	var character := CharacterState.new("skill_test", "Skill Test")
	character.attributes = {"endurance": 3, "strength": 0, "wildcard": 1, "nature": 1, "druid": 1, "elf": 1}
	SkillProgression.initialise(character)
	_check(bool(SkillProgression.purchase(character, "health").get("ok", false)))
	_check(bool(SkillProgression.purchase(character, "health").get("ok", false)))
	_check(bool(SkillProgression.purchase(character, "health").get("ok", false)))
	_check(int(character.skills.get("health", 0)) == 3, "Unlimited-rank skills can be purchased repeatedly while points remain")
	_check(bool(SkillProgression.purchase(character, "health").get("ok", false)), "Wildcard points may also fund a standard tree")
	_check(int(character.skills.get("health", 0)) == 4)
	_check(String(SkillProgression.purchase(character, "health").get("reason", "")) == "insufficient_skill_points")

	var prerequisite_character := CharacterState.new("prereq_test", "Prerequisite Test")
	prerequisite_character.attributes = {"strength": 2}
	SkillProgression.initialise(prerequisite_character)
	_check(String(SkillProgression.can_purchase(prerequisite_character, "medium_armor_training").get("reason", "")) == "prerequisite_missing")
	_check(bool(SkillProgression.purchase(prerequisite_character, "light_armor_training").get("ok", false)))
	_check(bool(SkillProgression.purchase(prerequisite_character, "medium_armor_training").get("ok", false)))
	_check(String(SkillProgression.can_purchase(prerequisite_character, "heavy_armor_training").get("reason", "")) == "insufficient_skill_points")

	var wildcard_character := CharacterState.new("wildcard_test", "Wildcard Test")
	wildcard_character.attributes = {"wildcard": 1}
	SkillProgression.initialise(wildcard_character)
	var wildcard_purchase := SkillProgression.purchase(wildcard_character, "shove")
	_check(bool(wildcard_purchase.get("ok", false)) and String(wildcard_purchase.get("funding_pool", "")) == "wildcard", "Wildcard points may fund standard trees")
	_check(String(SkillProgression.can_purchase(wildcard_character, "regeneration").get("reason", "")) != "ok", "Creature-only skills must not be purchasable from the player skill system")

	var misc_character := CharacterState.new("misc_test", "Misc Test")
	misc_character.attributes = {"endurance": 1, "agility": 1}
	SkillProgression.initialise(misc_character)
	var misc_check := SkillProgression.can_purchase(misc_character, "cooking")
	_check(String(misc_check.get("reason", "")) == "funding_pool_choice_required", "Misc skills ask which attribute pool should pay when several are available")
	var misc_purchase := SkillProgression.purchase(misc_character, "cooking", "agility")
	_check(bool(misc_purchase.get("ok", false)) and int(misc_character.attributes.get("agility", 0)) == 0, "Misc skill purchases deduct from the selected pool")

	var nature_character := CharacterState.new("nature_test", "Nature Test")
	nature_character.attributes = {"nature": 1}
	SkillProgression.initialise(nature_character)
	_check(String(SkillProgression.can_purchase(nature_character, "nature_butchery").get("reason", "")) == "dynamic_prerequisite_missing")
	nature_character.skills["druid_knowledge_nature"] = 1
	_check(bool(SkillProgression.purchase(nature_character, "nature_butchery").get("ok", false)), "Nature skills require either source Knowledge: Nature rank")

	var incompatible_character := CharacterState.new("anti_test", "Anti Test")
	incompatible_character.attributes = {"elf": 1}
	incompatible_character.skills["druid_foliage_expertise"] = 1
	SkillProgression.initialise(incompatible_character)
	_check(String(SkillProgression.can_purchase(incompatible_character, "elf_foliage_expertise").get("reason", "")) == "incompatible_skill_learned", "Anti-prerequisites prevent incompatible choices")

	var quest_character := CharacterState.new("quest_test", "Quest Test")
	quest_character.attributes = {"druid": 1}
	SkillProgression.initialise(quest_character)
	_check(String(SkillProgression.can_purchase(quest_character, "learn_unicorn_summon").get("reason", "")) == "quest_granted_only", "Quest-only skills cannot be purchased")

	var level_character := CharacterCreationRules.create_player_state({
		"name": "Level Test", "race": "human", "character_class": "fighter",
		"game_mode": "campaign", "campaign_id": "2", "difficulty_mode": "normal"
	}, "level_test", Vector2i.ZERO)
	var before_level_attributes := level_character.attributes.duplicate(true)
	var rogue_bonus: Dictionary = CharacterCreationRules.class_definition("rogue").get("bonus", {})
	var level_grant := SkillProgression.grant_level(level_character, "rogue", "level_2")
	_check(bool(level_grant.get("ok", false)) and level_character.level == 2, "A new class level should be granted")
	for pool in rogue_bonus:
		var expected := int(before_level_attributes.get(pool, 0)) + int(rogue_bonus.get(pool, 0))
		_check(int(level_character.attributes.get(pool, 0)) == expected, "Each level grants the selected class pools without repeating race bonuses")
	_check(int(level_character.class_levels.get("rogue", 0)) == 1, "Class-level history should retain multiclass progression")
	_check(String(SkillProgression.grant_level(level_character, "rogue", "level_2").get("reason", "")) == "grant_already_applied", "A level-up cannot award the same points twice")
	_check(int(level_character.skills.size()) == 0, "A level grant must leave new skill points unspent for the player")

	var grant := SkillProgression.grant_points(quest_character, "druid", 2, "level_2_druid")
	_check(bool(grant.get("ok", false)))
	_check(String(SkillProgression.grant_points(quest_character, "druid", 2, "level_2_druid").get("reason", "")) == "grant_already_applied", "A level grant identifier can only be applied once")
	var report := SkillProgression.accounting_report(quest_character)
	_check(bool(report.get("pools", {}).get("druid", {}).get("balanced", false)), "Earned, spent and remaining points must reconcile by pool")
	var restored := CharacterState.from_dict(quest_character.to_dict())
	_check(restored.skill_budget_by_pool == quest_character.skill_budget_by_pool)
	_check(restored.skill_spent_by_pool == quest_character.skill_spent_by_pool)
	_check(restored.skill_point_grants == quest_character.skill_point_grants)
	_check(restored.skill_progression_initialized, "Skill point accounting survives save/load")

func _test_npc_skill_spending_and_companion_boundary() -> void:
	var population_a := CharacterState.new("goblin_a", "Goblin A")
	var population_b := CharacterState.new("goblin_b", "Goblin B")
	var build_a := NPCSkillSpending.build_population(population_a, "goblin", 3, "hollowmere:spawn:12,8")
	var build_b := NPCSkillSpending.build_population(population_b, "goblin", 3, "hollowmere:spawn:12,8")
	_check(bool(build_a.get("ok", false)) and bool(build_b.get("ok", false)), "Generated humanoid NPCs should build successfully")
	_check(population_a.class_level_sequence == population_b.class_level_sequence, "Population class packages must be deterministic for the same seed")
	_check(population_a.skills == population_b.skills, "Population skill allocation must be deterministic for the same seed")
	_check(population_a.attributes == population_b.attributes, "Population point balances must be deterministic for the same seed")
	var population_report := SkillProgression.accounting_report(population_a)
	for pool in population_report.get("pools", {}):
		var row: Dictionary = population_report.pools[pool]
		_check(bool(row.get("balanced", false)), "Generated NPC point budgets must reconcile by pool")


	var troll := CharacterState.new("troll_npc", "Troll NPC")
	var troll_build := NPCSkillSpending.build_population(troll, "troll", 1, "troll:population")
	_check(bool(troll_build.get("ok", false)), "Non-player humanoid races should use the shared NPC progression rules")
	_check(int(troll.skills.get("regeneration", 0)) == 1 and int(troll.free_skill_ranks.get("regeneration", 0)) == 1, "Racial innate abilities are tracked separately from paid ranks")
	var troll_level := NPCSkillSpending.grant_npc_level(troll, "fighter", "troll:level2")
	_check(bool(troll_level.get("ok", false)), "Non-player humanoid races can progress through class levels")

	var authored := CharacterState.new("authored_guard", "Authored Guard")
	authored.equipment["weapon"] = "sword"
	var authored_build := NPCSkillSpending.build_authored(
		authored, "human", ["fighter", "fighter"],
		{"sword_hit": 1, "sword_dmg": 1}, "named:authored_guard"
	)
	_check(bool(authored_build.get("ok", false)), "Authored NPCs should use the shared legal skill spender")
	_check(int(authored.skills.get("sword_hit", 0)) >= 1 and int(authored.skills.get("sword_dmg", 0)) >= 1, "Authored weapon preferences should be purchased with their prerequisites")
	_check(authored.class_level_sequence == ["fighter", "fighter"], "Authored ordered class histories must be retained")

	var companion := CharacterState.new("companion_test", "Companion Test")
	companion.race = "human"
	companion.character_class = "fighter"
	companion.level = 1
	companion.class_levels = {"fighter": 1}
	companion.class_level_sequence = ["fighter"]
	companion.attributes = {"endurance": 2, "strength": 1, "agility": 1, "weapons": 1}
	companion.equipment["weapon"] = "sword"
	SkillProgression.initialise(companion)
	_check(bool(SkillProgression.purchase(companion, "health").get("ok", false)), "Pre-recruitment authored skill spending should be retained")
	companion.npc_preferred_skills = {"sword_hit": 1}
	var paid_health_before_recruitment := int(companion.skill_spent_by_id.get("health", 0))
	var recruited := NPCSkillSpending.recruit_companion(companion, {}, "companion:first_join")
	_check(bool(recruited.get("ok", false)), "First recruitment should initialise a companion's remaining build")
	_check(companion.companion_recruitment_initialized and companion.progression_mode == "companion")
	_check(int(companion.skills.get("health", 0)) >= 1, "Recruitment must preserve skills already earned or authored")
	_check(int(companion.skill_spent_by_id.get("health", 0)) >= paid_health_before_recruitment, "Recruitment must preserve and extend, not reset, the prior paid-point ledger")
	var ranks_at_recruitment := companion.skills.duplicate(true)
	var remaining_at_recruitment := SkillProgression.available_points(companion)
	var rejoin := NPCSkillSpending.recruit_companion(companion, {}, "companion:rejoin")
	_check(String(rejoin.get("reason", "")) == "already_recruited_once", "Leaving and rejoining must not run recruitment allocation again")
	_check(companion.skills == ranks_at_recruitment and SkillProgression.available_points(companion) == remaining_at_recruitment, "Rejoining must not rebuild skills or duplicate spending")

	var attributes_before_level := companion.attributes.duplicate(true)
	var ranks_before_level := companion.skills.duplicate(true)
	var level_up := SkillProgression.grant_level(companion, "rogue", "companion_level_2")
	_check(bool(level_up.get("ok", false)), "A recruited companion should receive normal class-level point grants")
	_check(companion.skills == ranks_before_level, "Post-recruitment level-ups must not auto-spend companion points")
	_check(int(companion.attributes.get("agility", 0)) == int(attributes_before_level.get("agility", 0)) + 3, "Level-up should grant the class bonus without re-awarding race bonuses")
	_check(int(companion.attributes.get("endurance", 0)) == int(attributes_before_level.get("endurance", 0)) + 2)
	_check(SkillProgression.available_points(companion) == remaining_at_recruitment + 7, "New companion points remain available for player allocation")
	var restored := CharacterState.from_dict(companion.to_dict())
	_check(restored.companion_recruitment_initialized and restored.progression_mode == "companion", "Recruitment state survives save/load")
	_check(restored.class_level_sequence == companion.class_level_sequence, "Ordered multiclass history survives save/load")


	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	simulation.register_character(player)
	var party_candidate := CharacterState.new("party_candidate", "Party Candidate", Vector2i(1, 0))
	party_candidate.race = "human"
	party_candidate.class_level_sequence = ["fighter"]
	party_candidate.class_levels = {"fighter": 1}
	party_candidate.attributes = {"endurance": 1, "strength": 1, "agility": 1, "weapons": 1}
	SkillProgression.initialise(party_candidate)
	simulation.register_character(party_candidate)
	var join_result := simulation.recruit_companion("party_candidate", {}, "party_candidate:first_join")
	_check(bool(join_result.get("ok", false)) and simulation.is_party_member("party_candidate"), "WorldSimulation should recruit and track a companion")
	_check(bool(simulation.dismiss_companion("party_candidate").get("ok", false)), "A companion can leave the active party without being deleted")
	var rejoin_result := simulation.recruit_companion("party_candidate", {}, "party_candidate:rejoin")
	_check(bool(rejoin_result.get("ok", false)) and String(rejoin_result.get("reason", "")) == "rejoined_existing_companion", "WorldSimulation should rejoin an existing companion without rebuilding")
	var party_ranks_before_level := party_candidate.skills.duplicate(true)
	var party_points_before_level := SkillProgression.available_points(party_candidate)
	var party_level := simulation.grant_character_level("party_candidate", "rogue", "party_candidate:level2")
	_check(bool(party_level.get("ok", false)), "WorldSimulation should grant a companion's class level")
	_check(party_candidate.skills == party_ranks_before_level, "WorldSimulation must not auto-spend post-recruitment companion points")
	_check(SkillProgression.available_points(party_candidate) == party_points_before_level + 7, "Companion level-up pools remain available for player allocation")

	var ordinary_npc := CharacterState.new("ordinary_npc", "Ordinary NPC", Vector2i(2, 0))
	var ordinary_build := NPCSkillSpending.build_population(ordinary_npc, "goblin", 1, "ordinary_npc:population")
	_check(bool(ordinary_build.get("ok", false)))
	simulation.register_character(ordinary_npc)
	var npc_spent_before := 0
	for value in ordinary_npc.skill_spent_by_pool.values():
		npc_spent_before += int(value)
	var npc_level := simulation.grant_character_level("ordinary_npc", "fighter", "ordinary_npc:level2")
	var npc_spent_after := 0
	for value in ordinary_npc.skill_spent_by_pool.values():
		npc_spent_after += int(value)
	_check(bool(npc_level.get("ok", false)) and String(npc_level.get("reason", "")) == "npc_level_granted_and_allocated", "Non-party NPC level-ups should automatically allocate their new points")
	_check(npc_spent_after > npc_spent_before, "Non-party NPCs should spend new level points automatically")
	var npc_report := SkillProgression.accounting_report(ordinary_npc)
	for pool in npc_report.get("pools", {}):
		_check(bool(npc_report.pools[pool].get("balanced", false)), "NPC level-up budgets must remain reconciled")

	var world_saved := simulation.to_dict()
	var world_restored := WorldSimulation.new()
	world_restored.load_dict(world_saved)
	_check(world_restored.is_party_member("party_candidate"), "Party membership survives world save/load")
	_check(world_restored.get_character("party_candidate").companion_recruitment_initialized, "Companion recruitment history survives world save/load")

	var civilian := CharacterState.new("civilian_test", "Civilian Test")
	var civilian_result := NPCSkillSpending.build_civilian(civilian)
	_check(bool(civilian_result.get("ok", false)) and SkillProgression.available_points(civilian) == 0, "Civilians use an explicit zero-class, zero-point progression mode")

func _test_party_roster_ownership_and_wren_policy() -> void:
	var manifest_file := FileAccess.open("res://data/characters/hollowmere_npcs.json", FileAccess.READ)
	_check(manifest_file != null, "Hollowmere NPC manifest should be available to party setup")
	if manifest_file == null:
		return
	var manifest: Variant = JSON.parse_string(manifest_file.get_as_text())
	_check(manifest is Dictionary, "Hollowmere NPC manifest should parse")
	if not manifest is Dictionary:
		return
	var wren_profile: Dictionary = {}
	for profile_value in manifest.get("characters", []):
		if profile_value is Dictionary and String(profile_value.get("game_id", "")) == "companion_wren_talbot":
			wren_profile = profile_value
			break
	var party_rules: Dictionary = wren_profile.get("party", {})
	_check(bool(party_rules.get("starts_in_party", false)), "Wren should be explicitly configured as a starting companion")
	_check(bool(party_rules.get("never_voluntarily_leaves", false)), "Wren should never voluntarily leave the party")

	var simulation := WorldSimulation.new()
	var player := CharacterState.new("player", "Player", Vector2i.ZERO)
	player.side = "player"
	simulation.register_character(player)
	var wren := CharacterState.new("companion_wren_talbot", "Wren Talbot", Vector2i(1, 0))
	wren.side = "player" if bool(party_rules.get("starts_in_party", false)) else "neutral"
	wren.companion_never_voluntarily_leaves = bool(party_rules.get("never_voluntarily_leaves", false))
	if bool(party_rules.get("starts_in_party", false)):
		wren.companion_recruitment_initialized = true
		wren.progression_mode = "companion"
	simulation.register_character(wren)
	_check(simulation.get_party_member_ids() == ["player", "companion_wren_talbot"], "Simulation should own the ordered starting party: player then Wren")
	_check(simulation.is_party_member("companion_wren_talbot"), "Wren should start in the simulation party")
	_check(wren.companion_recruitment_initialized and wren.progression_mode == "companion", "Starting Wren must already be treated as a recruited companion")
	var voluntary_departure := simulation.dismiss_companion("companion_wren_talbot")
	_check(not bool(voluntary_departure.get("ok", false)) and String(voluntary_departure.get("reason", "")) == "companion_will_not_voluntarily_leave", "Wren must refuse autonomous departure")
	_check(simulation.is_party_member("companion_wren_talbot"), "A refused voluntary departure must preserve Wren's membership")
	var saved_wren := CharacterState.from_dict(wren.to_dict())
	_check(saved_wren.companion_never_voluntarily_leaves, "Wren's no-voluntary-departure rule must survive character save/load")
	var player_dismissal := simulation.dismiss_companion("companion_wren_talbot", true)
	_check(bool(player_dismissal.get("ok", false)), "The player may still choose to dismiss Wren")
	var rejoin := simulation.recruit_companion("companion_wren_talbot")
	_check(bool(rejoin.get("ok", false)) and String(rejoin.get("reason", "")) == "rejoined_existing_companion", "Rejoining Wren must not rerun recruitment progression")
	_check(simulation.get_party_member_ids() == ["player", "companion_wren_talbot"], "Rejoining Wren should restore her place after the player in party order")
	simulation.free()

func _test_campaign_character_factory() -> void:
	var file := FileAccess.open("res://data/characters/hollowmere_npcs.json", FileAccess.READ)
	_check(file != null, "Campaign character factory test should read the NPC manifest")
	if file == null:
		return
	var manifest: Variant = JSON.parse_string(file.get_as_text())
	_check(manifest is Dictionary, "NPC manifest should be valid JSON")
	if not manifest is Dictionary:
		return
	var wren_profile: Dictionary = {}
	var aldric_profile: Dictionary = {}
	for profile_value in manifest.get("characters", []):
		if not profile_value is Dictionary:
			continue
		match String(profile_value.get("game_id", "")):
			"companion_wren_talbot":
				wren_profile = profile_value
			"companion_ser_aldric_thorne":
				aldric_profile = profile_value
	_check(not wren_profile.is_empty(), "Campaign character factory test should find Wren's authored profile")
	_check(not aldric_profile.is_empty(), "Campaign character factory test should find Aldric's authored progression profile")
	if wren_profile.is_empty() or aldric_profile.is_empty():
		return

	var loadouts := CampaignCharacterFactory.load_starting_loadouts()
	var wren := CampaignCharacterFactory.create_npc_state(
		"companion_wren_talbot",
		"Wren Talbot",
		Vector2i(-2, 1),
		wren_profile,
		loadouts
	)
	_check(wren.side == "player", "Factory should apply Wren's starting-party rule to her simulation state")
	_check(wren.companion_never_voluntarily_leaves, "Factory should apply Wren's permanent-loyalty rule")
	_check(wren.companion_recruitment_initialized and wren.progression_mode == "companion", "Factory should prevent starting Wren from being processed as a fresh recruit")
	_check(wren.time_points == wren.max_time_points, "Factory should initialise NPC action points")
	_check(wren.level == 1 and wren.character_class == "rogue" and wren.class_levels.get("rogue", 0) == 1, "Wren must retain her current level-one Rogue build")
	_check(wren.skill_progression_initialized and wren.max_health == wren.base_health + int(wren.skills.get("health", 0)) * 10, "Wren health must be derived from her Rogue skill-point build")
	var npc_manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/characters/hollowmere_npcs.json"))
	for companion_id in ["reyna_fletcher", "mirabel_quill", "ser_aldric_thorne"]:
		var companion_profile: Dictionary = {}
		for profile in npc_manifest.get("characters", []):
			if String(profile.get("id", "")) == companion_id:
				companion_profile = profile
				break
		var companion_state := CampaignCharacterFactory.create_npc_state(
			String(companion_profile.get("game_id", companion_id)),
			String(companion_profile.get("name", companion_id)),
			Vector2i.ZERO,
			companion_profile,
			loadouts
		)
		_check(companion_state.skill_progression_initialized and companion_state.level == companion_profile.get("progression", {}).get("class_levels", []).size(), "%s should use its authored companion class progression" % companion_id)
		_check(companion_state.max_health == companion_state.base_health + int(companion_state.skills.get("health", 0)) * 10, "%s health should derive from its purchased Health ranks" % companion_id)
	var nix_profile: Dictionary = {}
	var warlord_profile: Dictionary = {}
	for profile in npc_manifest.get("characters", []):
		if String(profile.get("id", "")) == "nix_sharpear":
			nix_profile = profile
		elif String(profile.get("id", "")) == "warlord_grukk_ironhide":
			warlord_profile = profile
	var nix := CampaignCharacterFactory.create_npc_state("companion_nix_sharpear", "Nix Sharpear", Vector2i.ZERO, nix_profile, loadouts)
	_check(nix.skill_progression_initialized and nix.tags.has("campaign2_monster_npc"), "Goblin NPC profiles should use the monster skill-rank rules")
	_check(int(nix.skills.get("dagger_hit", 0)) == 2 and int(nix.skills.get("stealth_rogue", 0)) == 2, "Nix should retain both authored second-rank skills through skill-point purchases; skills=%s pools=%s tags=%s warnings=%s" % [nix.skills, nix.attributes, nix.tags, nix.npc_progression_warnings])
	var warlord := CampaignCharacterFactory.create_npc_state("companion_warlord_grukk", "Warlord Grukk Ironhide", Vector2i.ZERO, warlord_profile, loadouts)
	_check(warlord.skill_progression_initialized and warlord.level == 4 and int(warlord.skills.get("axe_hit", 0)) == 2, "Warlord Grukk's four-level Fighter build should fund his authored axe skills; skills=%s pools=%s tags=%s equipment=%s warnings=%s" % [warlord.skills, warlord.attributes, warlord.tags, warlord.equipment, warlord.npc_progression_warnings])
	var old_mac := CampaignCharacterFactory.create_npc_state(
		"old_mac", "Old Mac", Vector2i.ZERO,
		{
			"params": {"gender": 1},
			"progression": {"race": "human", "class_levels": ["fighter"], "skill_picks": ["health"], "seed": "hollowmere-source:old_mac"}
		},
		loadouts
	)
	_check(old_mac.skill_progression_initialized and old_mac.character_class == "fighter" and old_mac.level == 1, "Old Mac should receive his authored level-one Fighter progression")
	_check(int(old_mac.skills.get("health", 0)) >= 1 and old_mac.max_health == old_mac.base_health + int(old_mac.skills.get("health", 0)) * 10, "Old Mac's health should come from purchased Health ranks")
	_check(String(old_mac.equipment.get("weapon", "")) == "club", "Old Mac should receive his source club loadout")
	_check(int(wren.skills.get("health", 0)) == 1 and int(wren.skills.get("bow_hit", 0)) == 1 and int(wren.skills.get("bow_dmg", 0)) == 1, "Wren's level-one Rogue build should purchase exactly Health, Bow Hit and Bow Damage")
	_check(String(wren.equipment.get("weapon", "")) == "hunting_bow", "Wren should start with the source hunting bow equipped and her sword in reserve")
	_check(bool(CombatAI.attack_options_for(wren).get("is_ranged", false)) and CombatAI.attack_range_for(wren) == 16, "Wren's equipped hunting bow should be a usable 16-hex ranged weapon")
	_check(String(wren.equipped_item_data.get("underTop", {}).get("id", "")) == "bikini_top" and String(wren.equipped_item_data.get("underBottom", {}).get("id", "")) == "bikini_bottom", "Factory should equip Wren's authored black bikini")
	_check(not wren.equipped_item_data.has("shirt") and String(wren.equipped_item_data.get("pants", {}).get("id", "")) == "skirt", "Wren should keep her fitted skirt while generic outer clothing remains unequipped")

	# Aldric's authored multiclass progression remains a separate companion path.
	var aldric := CampaignCharacterFactory.create_npc_state(
		"companion_ser_aldric_thorne",
		"Ser Aldric Thorne",
		Vector2i(-11, -5),
		aldric_profile,
		loadouts
	)
	_check(aldric.level == 2 and aldric.class_levels.size() > 0, "Factory should preserve authored companion class progression")
	_check(aldric.npc_authored_progression and aldric.skill_progression_initialized, "Factory should initialise authored companion skill progression")
	var civilian := CampaignCharacterFactory.create_npc_state("unprofiled_civilian", "Unprofiled Civilian", Vector2i.ZERO, {}, {})
	_check(civilian.skill_progression_initialized and civilian.progression_mode == "civilian" and civilian.max_health == 10, "NPCs without authored class levels should still receive the civilian progression baseline")
	var goblin := CampaignMonsterCharacterFactory.create_state({
		"id": "progression_goblin_test", "name": "Progression Goblin", "monster_type": "goblin",
		"monster_template": {"base_hp": 10, "tags": [], "default_equipment": []},
		"custom_skills": {"health": 1, "sword_hit": 1}, "custom_equipment": ["sword"]
	}, Vector2i.ZERO)
	_check(goblin != null and goblin.skill_progression_initialized, "Humanoid monster NPCs should use shared skill-point progression")
	var wolf := CampaignMonsterCharacterFactory.create_state({
		"id": "creature_template_wolf_test", "name": "Creature Template Wolf", "monster_type": "wolf",
		"monster_template": {"base_hp": 100, "tags": [], "default_equipment": []},
		"custom_skills": {}, "custom_equipment": []
	}, Vector2i.ZERO)
	_check(wolf != null and wolf.creature_kind == "wolf" and wolf.base_health == 100 and wolf.max_health == 100, "Non-humanoid creature templates must preserve their own base HP instead of inheriting the humanoid 10 HP baseline")
	var wolf_round_trip := CharacterState.from_dict(wolf.to_dict())
	_check(wolf_round_trip.creature_kind == "wolf" and wolf_round_trip.base_health == 100 and wolf_round_trip.max_health == 100, "Creature-template base HP must survive character save/load")
	if goblin != null:
		_check(goblin.base_health == 10 and goblin.max_health == goblin.base_health + int(goblin.skills.get("health", 0)) * 10, "Monster NPC health should use the same 10 HP base and Health skill formula")


func _test_legacy_snapshot_progression_migration() -> void:
	var loadouts := CampaignCharacterFactory.load_starting_loadouts()
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/characters/hollowmere_npcs.json"))
	var wren_profile: Dictionary = {}
	for profile in manifest.get("characters", []):
		if String(profile.get("id", "")) == "wren_talbot":
			wren_profile = profile
			break
	var base_wren := CampaignCharacterFactory.create_npc_state("companion_wren_talbot", "Wren Talbot", Vector2i.ZERO, wren_profile, loadouts)
	var simulation := WorldSimulation.new()
	simulation.register_character(base_wren)
	var legacy_diff := {
		"skill_progression_initialized": false,
		"class_level_sequence": ["fighter"],
		"class_levels": {"fighter": 1},
		"character_class": "fighter",
		"level": 1,
		"skills": {},
		"health": 50,
		"max_health": 100,
		"base_damage": 3,
		"to_hit_melee": 5
	}
	var restore_result := CampaignSimulationSnapshotRestorer.restore(simulation, {
		"character_diffs": {"companion_wren_talbot": legacy_diff},
		"party_member_ids": ["player", "companion_wren_talbot"]
	})
	var restored := simulation.get_character("companion_wren_talbot")
	_check(bool(restore_result.get("ok", false)) and restored != null, "Legacy campaign snapshots should restore successfully")
	_check(restored.skill_progression_initialized and restored.character_class == "rogue", "Legacy Wren saves should adopt her current Rogue progression")
	_check(int(restored.skills.get("bow_hit", 0)) == 1 and int(restored.skills.get("bow_dmg", 0)) == 1, "Legacy Wren saves should restore her authored bow skills")
	_check(restored.max_health == 20 and restored.health == 10, "Legacy Wren health should preserve its 50 percent ratio against her corrected 20 HP maximum")
	_check(restored.base_damage == 1 and is_zero_approx(restored.to_hit_melee), "Legacy Wren saves should discard encounter-era hard-coded attack bonuses")
	var stale_wren := CampaignCharacterFactory.create_npc_state("companion_wren_talbot", "Wren Talbot", Vector2i.ZERO, wren_profile, loadouts)
	var stale_simulation := WorldSimulation.new()
	stale_simulation.register_character(stale_wren)
	var old_fighter_diff := {
		"skill_progression_initialized": true,
		"class_level_sequence": ["fighter"],
		"class_levels": {"fighter": 1},
		"character_class": "fighter",
		"level": 1,
		"skills": {"sword_hit": 1, "sword_dmg": 1},
		"health": 10,
		"max_health": 100
	}
	CampaignSimulationSnapshotRestorer.restore(stale_simulation, {
		"character_diffs": {"companion_wren_talbot": old_fighter_diff},
		"party_member_ids": ["companion_wren_talbot"]
	})
	var refreshed_wren := stale_simulation.get_character("companion_wren_talbot")
	_check(refreshed_wren.character_class == "rogue" and int(refreshed_wren.skills.get("bow_hit", 0)) == 1, "Legacy Wren saves with her previous Fighter build should refresh to her current Rogue build")


func _test_race_class_character_creation() -> void:
	var profile := {"name":"Aldara","race":"human","character_class":"fighter","game_mode":"campaign","campaign_id":"2","difficulty_mode":"normal","gender_presentation":"Feminine","pronouns":"she/her"}
	var fighter := CharacterCreationRules.create_player_state(profile, "player", Vector2i(-1, 2))
	_check(fighter.display_name == "Aldara")
	_check(fighter.race == "human" and fighter.character_class == "fighter")
	_check(fighter.side == "player")
	_check(fighter.level == 1 and fighter.experience == 0)
	_check(int(fighter.attributes.get("strength", 0)) == 3)
	_check(int(fighter.attributes.get("endurance", 0)) == 3)
	_check(int(fighter.attributes.get("agility", 0)) == 1)
	_check(int(fighter.attributes.get("wildcard", 0)) == 1)
	_check(int(fighter.attributes.get("fighter", 0)) == 1)
	_check(int(fighter.attributes.get("weapons", 0)) == 2)
	_check(int(fighter.class_levels.get("fighter", 0)) == 1)
	_check(fighter.gold == 65)
	_check(String(fighter.equipment.get("weapon", "")) == "sword")
	_check(not fighter.inventory.is_empty(), "Unequipped starting armour should remain in inventory")
	_check(String(fighter.equipped_item_data.get("weapon", {}).get("id", "")) == "sword")
	_check(not fighter.equipped_item_data.has("armour"), "Female fighter bikini start should leave armour unequipped")
	_check(fighter.equipped_item_data.has("offhand"), "Female fighter should retain her equipped shield")
	var fighter_armour_in_inventory := false
	for item in fighter.inventory:
		if String(item.get("id", "")) == "reinforced_leather_armor":
			fighter_armour_in_inventory = true
	_check(fighter_armour_in_inventory, "Unequipped fighter armour should remain in inventory")
	var round_trip := CharacterState.from_dict(fighter.to_dict())
	_check(round_trip.race == "human" and round_trip.character_class == "fighter")
	_check(round_trip.attributes == fighter.attributes and round_trip.class_levels == fighter.class_levels)
	_check(round_trip.gold == 65 and round_trip.campaign_id == "2")

	var rogue_profile := profile.duplicate(true)
	rogue_profile["race"] = "dwarf"
	rogue_profile["character_class"] = "rogue"
	var rogue := CharacterCreationRules.create_player_state(rogue_profile, "rogue", Vector2i.ZERO)
	_check(int(rogue.attributes.get("dwarf", 0)) == 1 and int(rogue.attributes.get("rogue", 0)) == 1)
	_check(int(rogue.attributes.get("endurance", 0)) == 4 and int(rogue.attributes.get("agility", 0)) == 3)
	_check(String(rogue.equipment.get("weapon", "")) == "dagger")
	_check(rogue.inventory.size() == 2, "Rogue carries bow and torch")

	var cleric_profile := profile.duplicate(true)
	cleric_profile["character_class"] = "cleric"
	var cleric := CharacterCreationRules.create_player_state(cleric_profile, "cleric", Vector2i.ZERO)
	_check(String(cleric.equipment.get("weapon", "")) == "club")
	_check(String(cleric.equipment.get("offhand", "")) == "wooden_shield")
	_check(CombatRules.damage_reduction(cleric) == 1)


	var expected_races := {
		"human":{"agility":1,"strength":1,"endurance":1,"wildcard":1},
		"dwarf":{"dwarf":1,"endurance":2,"strength":1},
		"elf":{"elf":1,"agility":2,"arcane":1},
		"goblin":{"goblin":1,"agility":2,"weapons":1},
		"orc":{"orc":1,"strength":2,"endurance":1}
	}
	_check(CharacterCreationRules.race_ids().size() == 5, "Character creator matches the five races in the original 2D game")

	var fighter_bonuses: Dictionary = CharacterCreationRules.class_definition("fighter").get("bonus", {})
	for race_id in expected_races:
		var race_profile := profile.duplicate(true)
		race_profile["race"] = race_id
		var race_state := CharacterCreationRules.create_player_state(race_profile, "race_" + race_id, Vector2i.ZERO)
		for attribute in expected_races[race_id]:
			_check(int(race_state.attributes.get(attribute, 0)) == int(expected_races[race_id][attribute]) + int(fighter_bonuses.get(attribute, 0)), "Race bonus mismatch: %s / %s" % [race_id, attribute])

	var expected_classes := {
		"fighter":{"weapon":"sword","carried":1},
		"rogue":{"weapon":"dagger","carried":2},
		"cleric":{"weapon":"club","carried":0},
		"wizard":{"weapon":"dagger","carried":0},
		"druid":{"weapon":"club","carried":0},
		"monk":{"weapon":"dagger","carried":0}
	}
	for class_id in expected_classes:
		var class_profile := profile.duplicate(true)
		class_profile["character_class"] = class_id
		var class_state := CharacterCreationRules.create_player_state(class_profile, "class_" + class_id, Vector2i.ZERO)
		_check(String(class_state.equipment.get("weapon", "")) == String(expected_classes[class_id]["weapon"]), "Class starting weapon mismatch: %s" % class_id)
		_check(class_state.inventory.size() == int(expected_classes[class_id]["carried"]), "Class carried starting items mismatch: %s" % class_id)
		_check(int(class_state.class_levels.get(class_id, 0)) == 1, "Class level marker missing: %s" % class_id)

	var easy_profile := profile.duplicate(true)
	easy_profile["difficulty_mode"] = "easy"
	var easy := CharacterCreationRules.create_player_state(easy_profile, "easy", Vector2i.ZERO)
	_check(easy.gold == 98)
	_check(easy.max_health == 20 and easy.health == 20, "Easy-mode bonus Health should use the canonical 10 HP humanoid base")
	_check(int(easy.skills.get("health", 0)) == 1 and int(easy.free_skill_ranks.get("health", 0)) == 1)

	var hard_profile := profile.duplicate(true)
	hard_profile["difficulty_mode"] = "hard"
	var hard := CharacterCreationRules.create_player_state(hard_profile, "hard", Vector2i.ZERO)
	var target := CharacterState.new("hard_target", "Target")
	target.health = 100
	target.max_health = 100
	hard.to_hit_melee = 100.0
	hard.time_points = 10.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var result := CombatRules.resolve_attack(hard, target, {"time_point_cost":1.0, "bonus_damage":10}, rng)
	_check(int(result.get("damage", 0)) == 13, "Hard mode reduces player damage by 10 percent")
	var enemy := CharacterState.new("enemy", "Enemy")
	enemy.to_hit_melee = 100.0
	enemy.base_damage = 10
	enemy.time_points = 10.0
	var hard_target := CharacterCreationRules.create_player_state(hard_profile, "hard_target_player", Vector2i(1, 0))
	hard_target.health = 100
	hard_target.max_health = 100
	var incoming := CombatRules.resolve_attack(enemy, hard_target, {"time_point_cost":1.0}, rng)
	_check(int(incoming.get("damage", 0)) == 10, "Hard mode incoming damage reflects the fighter's equipped shield while starting armour remains in inventory under the bikini outfit")

func _test_canonical_weapon_skill_runtime() -> void:
	var attacker := CharacterState.new("weapon_skill_attacker", "Weapon Skill Attacker")
	attacker.base_damage = 1
	attacker.time_points = 20.0
	attacker.skills["sword_hit"] = 1
	attacker.skills["sword_dmg"] = 1
	var sword := ItemCatalog.create_instance("starforged_blade", "skill_sword")
	_check(attacker.add_inventory_item(sword) and attacker.equip_inventory_item("skill_sword"))
	var target := CharacterState.new("weapon_skill_target", "Target")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var result := CombatRules.resolve_attack(attacker, target, {"time_point_cost": 1.0}, rng)
	_check(is_equal_approx(float(result.get("hit_chance", 0.0)), 55.0), "Sword variants derive canonical sword_hit rank")
	_check(int(result.get("raw_damage", 0)) == 6, "Sword variants derive sword_dmg in the normal resolver")

	var axe_attacker := CharacterState.new("axe_skill_attacker", "Axe Skill Attacker")
	axe_attacker.time_points = 20.0
	axe_attacker.base_damage = 1
	axe_attacker.skills["axe_hit"] = 1
	axe_attacker.skills["axe_dmg"] = 3
	var axe := ItemCatalog.create_instance("axe", "skill_axe")
	_check(axe_attacker.add_inventory_item(axe) and axe_attacker.equip_inventory_item("skill_axe"))
	var axe_target := CharacterState.new("axe_skill_target", "Axe Target")
	rng.seed = 12
	var axe_result := CombatRules.resolve_attack(axe_attacker, axe_target, {"time_point_cost": 1.0}, rng)
	_check(is_equal_approx(float(axe_result.get("hit_chance", 0.0)), 55.0), "Axe proficiency adds five percentage points")
	_check(int(axe_result.get("raw_damage", 0)) == 10, "Axe damage mastery adds two damage per rank")

	var unarmed := CharacterState.new("unarmed_skill_attacker", "Unarmed Attacker")
	unarmed.base_damage = 1
	unarmed.time_points = 20.0
	unarmed.skills["unarmed_hit"] = 1
	unarmed.skills["unarmed_dmg"] = 1
	var unarmed_target := CharacterState.new("unarmed_skill_target", "Unarmed Target")
	# Use a deterministic seed that rolls a hit at the 55% test chance; a miss
	# correctly reports zero raw damage and would not exercise unarmed mastery.
	rng.seed = 11
	var unarmed_result := CombatRules.resolve_attack(unarmed, unarmed_target, {"time_point_cost": 1.0}, rng)
	_check(is_equal_approx(float(unarmed_result.get("hit_chance", 0.0)), 55.0), "Unarmed proficiency applies when no weapon is equipped")
	_check(int(unarmed_result.get("raw_damage", 0)) == 3, "Unarmed mastery adds two damage")

	var caught := CharacterState.new("caught_target", "Caught Target")
	caught.caught_off_guard = true
	var opportunist := CharacterState.new("opportunist", "Opportunist")
	opportunist.skills["goblin_opportunist"] = 1
	_check(CombatRules.raw_damage(opportunist, CombatRules.options_with_skill_ranks(opportunist, caught, {})) == 4, "Goblin Opportunist derives target caught-off-guard state")

	var shielded := CharacterState.new("shielded", "Shielded")
	shielded.skills["shield_proficiency"] = 1
	var shield := ItemCatalog.create_instance("wooden_shield", "skill_shield")
	_check(shielded.add_inventory_item(shield) and shielded.equip_inventory_item("skill_shield"))
	_check(CombatRules.damage_reduction(shielded) == 2, "Shield Proficiency adds one passive point with a shield equipped")

func _test_core_character_skill_runtime() -> void:
	var character := CharacterState.new("core_skill_character", "Core Skill Character")
	character.base_health = 100
	character.health = 60
	character.max_health = 100
	character.attributes = {"endurance": 3, "agility": 2, "rogue": 2}
	SkillProgression.initialise(character)
	_check(bool(SkillProgression.purchase(character, "health").get("ok", false)))
	_check(character.max_health == 110 and character.health == 70, "Health adds ten current and maximum HP per rank")
	_check(bool(SkillProgression.purchase(character, "health_regen").get("ok", false)))
	_check(is_equal_approx(character.health_regeneration_per_time_point(), 0.2), "Constitution adds 0.1 HP regeneration per TP")
	_check(bool(SkillProgression.purchase(character, "timePointRate").get("ok", false)))
	_check(is_equal_approx(character.time_points_per_tick, 1.05), "Time Point Rate adds 0.05 TP per tick per rank")
	_check(bool(SkillProgression.purchase(character, "quickRecovery").get("ok", false)))
	_check(character.quick_recovery_rank == 1, "Quick Recovery feeds the existing turn-end threshold")
	_check(bool(SkillProgression.purchase(character, "initiativeBonus").get("ok", false)))

	var simulation := WorldSimulation.new()
	character.time_points = 100.0
	simulation.register_character(character)
	simulation.start_combat()
	_check(is_equal_approx(character.time_points, 105.0), "Initiative Bonus grants five TP per rank at combat start")
	simulation.end_combat()
	character.health = 50
	character.time_points = 0.0
	simulation.advance_world_seconds(2.0)
	_check(character.health == 51, "Constitution accumulates fractional healing against TP gained")
	var restored := CharacterState.from_dict(character.to_dict())
	_check(restored.max_health == character.max_health and restored.health == character.health, "Derived HP and regeneration state survives save/load")
	_check(restored.quick_recovery_rank == 1 and is_equal_approx(restored.time_points_per_tick, 1.05), "Action-economy skill ranks survive save/load")
	simulation.free()

func _test_additional_skill_effects() -> void:
	var foliage_map := HexMapData.new()
	foliage_map.add_cell(Vector2i.ZERO, 0.0, true, "foliage")
	var untrained := CharacterState.new("untrained", "Untrained")
	_check(is_equal_approx(MovementRules.terrain_multiplier(foliage_map, Vector2i.ZERO, untrained), 1.5), "Foliage should retain its normal movement penalty without a relevant skill")

	var elf := CharacterState.new("woodland_elf", "Woodland Elf")
	elf.skills["elf_foliage_expertise"] = 1
	_check(is_equal_approx(MovementRules.terrain_multiplier(foliage_map, Vector2i.ZERO, elf), 1.0), "Woodland Stride should remove the foliage movement penalty")
	var druid := CharacterState.new("woodland_druid", "Woodland Druid")
	druid.skills["druid_foliage_expertise"] = 1
	_check(is_equal_approx(MovementRules.terrain_multiplier(foliage_map, Vector2i.ZERO, druid), 1.0), "Foliage Mastery should remove the foliage movement penalty")

	var fast := CharacterState.new("fast_mover", "Fast Mover")
	fast.skills["fastMovement"] = 1
	fast.equipment["armour"] = "light_armor"
	_check(is_equal_approx(MovementRules.base_cost_for(fast), 4.0), "Fast Movement should reduce movement cost by its rank in light armour")
	var swift := CharacterState.new("swift_mover", "Swift Mover")
	swift.skills["swift_step"] = 1
	_check(is_equal_approx(MovementRules.base_cost_for(swift), 4.0), "Swift Step should reduce unarmoured, unshielded movement cost by one")
	swift.equipment["offhand"] = "shield"
	_check(is_equal_approx(MovementRules.base_cost_for(swift), 5.0), "Swift Step should not apply while carrying a shield")

	var attacker := CharacterState.new("skill_attacker", "Skill Attacker")
	attacker.base_damage = 10
	attacker.max_health = 100
	attacker.health = 50
	attacker.skills["dwarf_axe_mastery"] = 1
	attacker.skills["orc_ferocity"] = 1
	attacker.skills["goblin_opportunist"] = 1
	var combined_damage := CombatRules.raw_damage(attacker, {
		"weapon_id": "axe",
		"target_caught_off_guard": true
	})
	_check(combined_damage == 19, "Axe Mastery, Orc Ferocity and Goblin Opportunist should contribute their documented damage bonuses")
	attacker.health = 51
	var above_ferocity_threshold := CombatRules.raw_damage(attacker, {
		"weapon_id": "axe",
		"target_caught_off_guard": false
	})
	_check(above_ferocity_threshold == 12, "Orc Ferocity should stop applying above half health")

	var spectral_target := CharacterState.new("spectral_target", "Spectral Target")
	spectral_target.skills["spectral_form"] = 1
	_check(CombatRules.damage_reduction(spectral_target) == 2, "Spectral Form should add two points of damage reduction")

	for weapon_id in ["sword", "dagger"]:
		var sim := WorldSimulation.new()
		sim.map_data.add_cell(Vector2i.ZERO)
		sim.map_data.add_cell(Vector2i(1, 0))
		var striker := CharacterState.new("striker_%s" % weapon_id, "Striker", Vector2i.ZERO)
		var parrier := CharacterState.new("parrier_%s" % weapon_id, "Parrier", Vector2i(1, 0))
		striker.to_hit_melee = 100.0
		striker.time_points = 30.0
		parrier.to_hit_melee = 100.0
		parrier.time_points = 20.0
		parrier.equipment["weapon"] = weapon_id
		parrier.skills[weapon_id + "_parry"] = 1
		parrier.skills[weapon_id + "_parry_cost"] = 1
		parrier.skills[weapon_id + "_parry_chance"] = 1
		var action_events: Array[Dictionary] = []
		sim.combat_action_resolved.connect(func(event: Dictionary) -> void:
			action_events.append(event)
		)
		sim.register_character(striker)
		sim.register_character(parrier)
		sim.start_combat()
		sim.turn_scheduler.current_character_id = striker.id
		var pending := sim.try_attack_character(striker.id, parrier.id, {"time_point_cost": 5.0}, 123)
		_check(bool(pending.get("pending", false)), "%s Parry should be offered when its weapon skill is present" % weapon_id.capitalize())
		var resolved := sim.resolve_reaction("parry")
		_check(bool(resolved.get("ok", false)), "%s Parry should resolve" % weapon_id.capitalize())
		_check(is_equal_approx(parrier.time_points, 18.0), "%s Parry Efficiency should reduce the reaction cost from 3 TP to 2 TP" % weapon_id.capitalize())
		_check(not action_events.is_empty(), "%s Parry should emit a resolved combat event" % weapon_id.capitalize())
		if not action_events.is_empty():
			_check(int(action_events[0].get("parry_chance", 0)) == 155, "%s Parry Mastery should add five percentage points per rank" % weapon_id.capitalize())
		sim.free()

	var sidestep_sim := WorldSimulation.new()
	for q in range(-1, 3):
		for r in range(-1, 3):
			sidestep_sim.map_data.add_cell(Vector2i(q, r))
	var mover := CharacterState.new("mastery_mover", "Mover", Vector2i.ZERO)
	var sidestepper := CharacterState.new("mastery_sidestepper", "Sidestepper", Vector2i(0, 1))
	mover.time_points = 100.0
	sidestepper.time_points = 20.0
	sidestepper.skills["sidestep"] = 1
	sidestepper.skills["sidestep_mastery"] = 1
	sidestep_sim.register_character(mover)
	sidestep_sim.register_character(sidestepper)
	sidestep_sim.start_combat()
	sidestep_sim.turn_scheduler.current_character_id = mover.id
	var movement_pending := sidestep_sim.try_move_character_step(mover.id, Vector2i(1, 0))
	_check(movement_pending and not sidestep_sim.pending_reaction.is_empty(), "Sidestep Mastery should retain the Sidestep reaction")
	var destination_stage := sidestep_sim.resolve_reaction("sidestep_mastery_sidestepper")
	_check(bool(destination_stage.get("pending", false)), "Sidestep Mastery should open the destination-selection stage")
	var destination_result := sidestep_sim.resolve_reaction("sidestep_to_1_1")
	_check(bool(destination_result.get("ok", false)), "A mastered Sidestep should resolve")
	_check(is_equal_approx(sidestepper.time_points, 15.0), "Sidestep Mastery should reduce Sidestep cost from 6 TP to 5 TP")
	sidestep_sim.free()
