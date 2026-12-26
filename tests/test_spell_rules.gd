extends SceneTree

const SPELL_RULES = preload("res://scripts/simulation/spell_rules.gd")
const PREPARED_SPELL = preload("res://scripts/simulation/prepared_spell.gd")
const CHARACTER_STATE = preload("res://scripts/simulation/character_state.gd")
const SPELL_EFFECT_RULES = preload("res://scripts/simulation/spell_effect_rules.gd")
const SKILL_CATALOG = preload("res://scripts/simulation/skill_catalog.gd")

class TestClock:
	extends RefCounted
	var tick_index: int = 0

class TestSimulation:
	extends RefCounted
	var clock: TestClock = TestClock.new()
	var characters: Dictionary = {}
	func register_character(character: CharacterState) -> void:
		characters[character.id] = character

var _failures := 0


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    _test_catalogue_loads()
    _test_default_variant()
    _test_arcane_efficiency_and_modifiers()
    _test_slowed_subtle_heal()
    _test_touch_and_mana_floor()
    _test_summon_unlocks_costs_and_companion_eligibility()
    _test_haste_and_slow_spell_unlocks_removed()
    _test_invalid_combinations()
    _test_prepared_spell_round_trip()

    if _failures > 0:
        push_error("%d spell rules test assertion(s) failed." % _failures)
        quit(1)
        return
    print("Spell rules tests passed.")
    quit(0)


func _test_catalogue_loads() -> void:
    var catalogue := SPELL_RULES.base_spells()
    _check(catalogue.size() == 15, "The source-derived base spell catalogue should load all 15 spells")


func _test_default_variant() -> void:
    var result: Dictionary = SPELL_RULES.compute_variant("firebolt")
    _check(bool(result.get("ok", false)), "Default Firebolt should be calculable")
    _check(int(result.get("mana_cost", -1)) == 5, "Default Firebolt should cost 5 mana")
    _check(int(result.get("core_mana_cost", -1)) == 5, "Default Firebolt core cost should be 5")
    _check(int(result.get("time_point_cost", -1)) == 10, "Default spell should cost 10 TP")
    _check(float(result.get("magnitude", 0.0)) == 5.0, "Default Firebolt magnitude should be 5")
    _check(int(result.get("range", -1)) == 8, "Default Firebolt range should be 8")


func _test_arcane_efficiency_and_modifiers() -> void:
    var modifiers := {
        "speed": "quickened",
        "magnitude_bonus": 1,
        "range_bonus": 2,
        "radius_bonus": 1,
        "target_bonus": 1,
        "burst": true
    }
    var skills := {
        "arcane_eff_range": 1,
        "arcane_eff_magnitude": 1,
        "arcane_eff_speed": 2
    }
    var result: Dictionary = SPELL_RULES.compute_variant("firebolt", modifiers, skills)
    _check(bool(result.get("ok", false)), "Modified Firebolt should be calculable")
    _check(int(result.get("mana_cost", -1)) == 46, "Arcane efficiencies and modifiers should match the original formula")
    _check(int(result.get("core_mana_cost", -1)) == 43, "Core mana cost should preserve the original distinction")
    _check(int(result.get("time_point_cost", -1)) == 5, "Quickened casting should cost 5 TP")
    _check(float(result.get("magnitude", 0.0)) == 10.0, "One magnitude increment should double base magnitude")
    _check(int(result.get("radius", -1)) == 2, "Burst radius should start at one and accept radius increments")
    _check(String(result.get("type", "")) == "aoe_damage", "Burst Firebolt should resolve as area damage")


func _test_slowed_subtle_heal() -> void:
    var modifiers := {
        "speed": "slowed",
        "magnitude_bonus": 2,
        "radius_bonus": 1,
        "target_bonus": 1,
        "burst": true,
        "subtle": true
    }
    var result: Dictionary = SPELL_RULES.compute_variant("heal", modifiers)
    _check(bool(result.get("ok", false)), "Subtle burst Heal should be calculable")
    _check(int(result.get("mana_cost", -1)) == 51, "Slowed subtle burst Heal should match the original mana formula")
    _check(int(result.get("core_mana_cost", -1)) == 55, "Core cost should exclude the slowed mana discount")
    _check(int(result.get("time_point_cost", -1)) == 25, "Slowed subtle casting should cost 25 TP")
    _check(String(result.get("type", "")) == "aoe_heal", "Burst Heal should become area healing")


func _test_touch_and_mana_floor() -> void:
    var touch := SPELL_RULES.compute_variant("firebolt", {"touch": true})
    _check(bool(touch.get("ok", false)), "Touch Firebolt should be calculable")
    _check(int(touch.get("mana_cost", -1)) == 2, "Touch should discount Firebolt by three mana")
    _check(int(touch.get("range", -1)) == 1, "Touch should cap spell range at one")

    var floor_result := SPELL_RULES.compute_variant(
        "firebolt",
        {"speed": "slowed", "touch": true}
    )
    _check(int(floor_result.get("mana_cost", -1)) == 1, "Mana cost should never fall below one")


func _test_summon_unlocks_costs_and_companion_eligibility() -> void:
    var caster = CHARACTER_STATE.new("summoner", "Summoner")
    caster.skills["learn_summon_animal"] = 1
    var limits: Dictionary = SPELL_RULES.modifier_limits(caster, "summon_animal")
    _check(limits.get("summon_choices", []) == ["wolf"], "Wolf is the base summon; other animals remain locked until their own skills are learned")

    for entry in [
        ["learn_boar_summon", "boar"],
        ["learn_tiger_summon", "tiger"],
        ["learn_eagle_summon", "eagle"]
    ]:
        caster.skills[entry[0]] = 1
        limits = SPELL_RULES.modifier_limits(caster, "summon_animal")
        _check(limits.get("summon_choices", []).has(entry[1]), "%s unlocks only its matching summon form" % entry[0])

    caster.skills["learn_unicorn_summon"] = 1
    limits = SPELL_RULES.modifier_limits(caster, "summon_animal")
    _check(not limits.get("summon_choices", []).has("unicorn"), "Unicorn Bond alone must not expose a normal summon")
    caster.skills["animal_companion"] = 1
    limits = SPELL_RULES.modifier_limits(caster, "summon_animal")
    _check(limits.get("summon_choices", []).has("unicorn"), "Unicorn is available only when the companion skill and quest bond are both present")
    _check(limits.get("summon_companion_only_choices", []).has("unicorn"), "Spell rules identify Unicorn as companion-only")

    caster.skills["nature_quickened"] = 1
    caster.skills["nature_slowed"] = 1
    limits = SPELL_RULES.modifier_limits(caster, "summon_animal")
    _check(limits.get("speed_options", []).has("quickened"), "Nature Quickened unlocks faster Summon Animal casting")
    _check(limits.get("speed_options", []).has("slowed"), "Nature Slowed unlocks slower Summon Animal casting")
    var quickened_nature = SPELL_RULES.validate_prepared_spell(
        caster, PREPARED_SPELL.create("summon_animal", {"speed": "quickened"})
    )
    var slowed_nature = SPELL_RULES.validate_prepared_spell(
        caster, PREPARED_SPELL.create("summon_animal", {"speed": "slowed"})
    )
    _check(bool(quickened_nature.get("ok", false)), "Nature Quickened can be applied to Summon Animal")
    _check(bool(slowed_nature.get("ok", false)), "Nature Slowed can be applied to Summon Animal")
    var quickened_nature_cost: Dictionary = SPELL_RULES.compute_variant("summon_animal", {"speed": "quickened"})
    var slowed_nature_cost: Dictionary = SPELL_RULES.compute_variant("summon_animal", {"speed": "slowed"})
    _check(int(quickened_nature_cost.get("time_point_cost", -1)) == 5 and int(quickened_nature_cost.get("mana_cost", -1)) == 15, "Faster casting halves TP cost and adds 5 mana")
    _check(int(slowed_nature_cost.get("time_point_cost", -1)) == 20 and int(slowed_nature_cost.get("mana_cost", -1)) == 6, "Slower casting doubles TP cost and saves 4 mana")

    var locked_unicorn = PREPARED_SPELL.create("summon_animal", {"summon_id": "unicorn"})
    caster.skills.erase("animal_companion")
    _check(not bool(SPELL_RULES.validate_prepared_spell(caster, locked_unicorn).get("ok", false)), "Unicorn cannot be cast as an ordinary temporary summon")
    caster.skills["animal_companion"] = 1
    _check(bool(SPELL_RULES.validate_prepared_spell(caster, locked_unicorn).get("ok", false)), "Unicorn Bond plus Animal Companion permits the companion-only choice")

    var expected_costs := {"wolf": 10, "boar": 18, "tiger": 25, "eagle": 15, "unicorn": 10}
    for summon_id in expected_costs:
        var variant: Dictionary = SPELL_RULES.compute_variant("summon_animal", {"summon_id": summon_id})
        _check(bool(variant.get("ok", false)), "%s summon variant should calculate" % summon_id)
        _check(int(variant.get("mana_cost", -1)) == int(expected_costs[summon_id]), "%s should apply its defined mana cost" % summon_id)
        _check(int(variant.get("core_mana_cost", -1)) == int(expected_costs[summon_id]), "%s surcharge is part of the spell's core mana cost" % summon_id)

    var effect_rules = SPELL_EFFECT_RULES.new()
    for summon_id in ["wolf", "boar", "tiger", "eagle", "unicorn"]:
        var simulation = TestSimulation.new()
        var companion_caster = CHARACTER_STATE.new("caster_%s" % summon_id, "Caster")
        companion_caster.skills["animal_companion"] = 1
        companion_caster.skills["learn_unicorn_summon"] = 1
        var prepared = PREPARED_SPELL.create("summon_animal", {"summon_id": summon_id})
        var summoned: CharacterState = effect_rules._create_summon(simulation, companion_caster, prepared, Vector2i.ZERO)
        _check(summoned != null and summoned.is_animal_companion and not summoned.is_summoned, "%s can become the permanent animal companion" % summon_id)
        _check(summoned != null and summoned.creature_kind == summon_id, "The selected companion creature form is preserved")

    var temporary_simulation = TestSimulation.new()
    var temporary_caster = CHARACTER_STATE.new("temporary_caster", "Temporary Caster")
    var temporary = effect_rules._create_summon(
        temporary_simulation,
        temporary_caster,
        PREPARED_SPELL.create("summon_animal", {"summon_id": "wolf"}),
        Vector2i.ZERO
    )
    _check(temporary.is_summoned and not temporary.is_animal_companion, "Without Animal Companion, summons remain temporary")


func _test_haste_and_slow_spell_unlocks_removed() -> void:
    _check(SKILL_CATALOG.get_skill("learn_haste").is_empty(), "Haste spell unlock is removed")
    _check(SKILL_CATALOG.get_skill("learn_slow").is_empty(), "Slow spell unlock is removed")
    for skill_id in [
        "arcane_quickened", "arcane_slowed",
        "divine_quickened", "divine_slowed",
        "nature_quickened", "nature_slowed"
    ]:
        _check(not SKILL_CATALOG.get_skill(skill_id).is_empty(), "%s casting modifier skill is retained" % skill_id)


func _test_invalid_combinations() -> void:
    var unknown := SPELL_RULES.compute_variant("not_a_spell")
    _check(not bool(unknown.get("ok", true)), "Unknown base spell should be rejected")
    var invalid_burst := SPELL_RULES.compute_variant("sanctuary", {"burst": true})
    _check(not bool(invalid_burst.get("ok", true)), "Burst should reject unsupported base spell types")
    var invalid_subtle := SPELL_RULES.compute_variant("firebolt", {"subtle": true})
    _check(not bool(invalid_subtle.get("ok", true)), "Subtle direct damage should be rejected")
    var invalid_touch := SPELL_RULES.compute_variant("heal", {"touch": true})
    _check(not bool(invalid_touch.get("ok", true)), "Touch should reject spells without extended base range")


func _test_prepared_spell_round_trip() -> void:
    var spell = PREPARED_SPELL.create("firebolt", {
        "speed": "quickened",
        "magnitude_bonus": 2,
        "range_bonus": 1
    })
    spell.presentation = {
        "profile_id": "future-tradition",
        "verbal_component_ids": ["fire-root", "greater"],
        "somatic_component_ids": ["point-and-throw"]
    }
    var restored = PREPARED_SPELL.from_dict(spell.to_dict())
    _check(restored != null, "Prepared spell should survive serialisation round-trip")
    if restored == null:
        return
    _check(restored.base_spell_id == "firebolt", "Prepared spell should retain its base spell identity")
    _check(int(restored.modifiers.get("magnitude_bonus", 0)) == 2, "Prepared spell should retain its modifier choices")
    _check(restored.presentation.get("verbal_component_ids", []).size() == 2, "Prepared spell should retain future verbal component IDs")
    _check(restored.presentation.get("somatic_component_ids", []).size() == 1, "Prepared spell should retain future gesture component IDs")

    var character = CHARACTER_STATE.new("caster", "Caster")
    character.prepared_spells.append(spell.to_dict())
    character.blood_magic_active = true
    character.to_hit_spell = 12.5
    var restored_character = CHARACTER_STATE.from_dict(character.to_dict())
    _check(restored_character.prepared_spells.size() == 1, "Character save data should retain prepared spells")
    var restored_entry: Dictionary = restored_character.prepared_spells[0]
    _check(String(restored_entry.get("base_spell_id", "")) == "firebolt", "Character save data should retain the prepared spell base ID")
    _check(restored_character.blood_magic_active, "Blood Magic stance should survive character save data")
    _check(is_equal_approx(restored_character.to_hit_spell, 12.5), "Spell accuracy should survive character save data")


func _check(condition: bool, message: String) -> void:
    if condition:
        return
    _failures += 1
    push_error("FAIL: " + message)
