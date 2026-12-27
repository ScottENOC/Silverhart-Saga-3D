extends SceneTree

const WORLD_CHARACTER_REGISTRY = preload("res://scripts/world/campaign2_world_character_registry.gd")
const WORLD_SIMULATION = preload("res://scripts/simulation/world_simulation.gd")
const CHARACTER_DEFINITION_REGISTRY = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const HOLLOWMERE_PLACEMENTS = preload("res://data/settlements/hollowmere/placements.gd")
const COMPANION_CAMPAIGN_CONTENT = preload("res://scripts/simulation/companion_campaign_content.gd")

var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var simulation: WorldSimulation = WORLD_SIMULATION.new()
	var registry: Campaign2WorldCharacterRegistry = WORLD_CHARACTER_REGISTRY.new()
	var definition_registry: Campaign2CharacterDefinitionRegistry = CHARACTER_DEFINITION_REGISTRY.new()
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/characters/hollowmere_npcs.json"))
	var character_id_by_model_id: Dictionary = {}
	for profile_value in manifest.get("characters", []):
		var profile: Dictionary = profile_value
		character_id_by_model_id[String(profile.get("id", ""))] = String(profile.get("game_id", profile.get("id", "")))
	for model_id in HOLLOWMERE_PLACEMENTS.CHARACTER_STARTS:
		var character_id := String(character_id_by_model_id.get(String(model_id), ""))
		var definition := definition_registry.get_npc_definition(character_id)
		_check(not character_id.is_empty(), "Hollowmere model %s must map to a stable game_id" % String(model_id))
		_check(not definition.is_empty(), "Hollowmere stable character %s must have a canonical definition" % character_id)
		_check(String(definition.get("model_id", "")) == String(model_id), "Hollowmere model_id must remain presentation metadata for %s" % character_id)
	_check(definition_registry.get_npc_definition("elder_marta").is_empty(), "Ara model IDs must not resolve as runtime character definitions")
	var result: Dictionary = registry.populate_simulation(simulation)

	_check(bool(result.get("ok", false)), "world character registry should populate without validation errors: %s" % str(result.get("errors", [])))
	_check(int(result.get("placement_count", 0)) == 94, "expected 94 unique named world-character placements, got %d" % int(result.get("placement_count", 0)))
	_check(int(result.get("registered_count", 0)) == 94, "fresh simulation should register all 94 world characters, got %d" % int(result.get("registered_count", 0)))
	_check(simulation.characters.size() == 94 + registry.get_animal_ids().size(), "simulation should own all named world characters and authored settlement animals")
	_check(registry.get_character_ids().size() == 94, "registry should expose all 94 stable world-character IDs")
	_check(registry.get_animal_ids().has("animal_wildernessdeer"), "authored wilderness deer must be registered by stable animal ID during world population")
	_check(registry.get_animal_ids().has("animal_oldmacsheepa"), "authored settlement sheep must be registered by stable animal ID during world population")
	_check(simulation.get_character("animal_wildernessdeer") != null, "animal CharacterState must exist before any chunk presentation")
	_check(int(result.get("resolved_conflicts", []).size()) == 3, "campaign-owned placements should resolve the three known legacy placement conflicts")
	_check(simulation.world_cell_loader.loaded_chunk_count() == 0, "registering logical world population must not load presentation chunks")
	var marta: CharacterState = simulation.get_character("marta_wynfield")
	_check(marta != null, "Hollowmere Elder Marta must be registered by stable runtime ID before location presentation")
	if marta != null:
		_check(marta.axial == Vector2i(0, -9), "Elder Marta must use her authored Hollowmere home position")
	_check(simulation.get_character("elder_marta") == null, "Ara model IDs must not leak into the runtime CharacterState registry")
	var wren: CharacterState = simulation.get_character("companion_wren_talbot")
	_check(wren != null, "Wren must be registered by her stable game_id before Hollowmere presentation")
	if wren != null:
		_check(wren.axial == Vector2i(-2, 1), "Wren must use her authored Hollowmere starting position")
	_check(simulation.get_character("dray_coltayne") != null, "Dray must be registered using his stable runtime identity")
	_check(simulation.get_character("tomlin_brask") != null, "Tomlin must be registered using his stable runtime identity")
	_check(simulation.get_character("hask_greel") != null, "Hask must be registered using his stable runtime identity")
	var bram: CharacterState = simulation.get_character("tavern_patron")
	_check(bram != null, "Bram must be registered with a stable runtime identity")
	if bram != null:
		_check(bram.axial == Vector2i(4, -2), "Bram's authored start must resolve the Oskar collision without runtime spawn searching")
	_check(simulation.world_cell_loader.terrain_data.is_walkable_for_hex(Vector2i(4, -2)), "Bram's corrected authored start must be a walkable world cell")
	_check(simulation.get_character("player") == null, "the Hollowmere player-start marker must not be registered as an NPC")

	var old_mac: CharacterState = simulation.get_character("old_mac")
	_check(old_mac != null, "Old Mac must exist in the world simulation before his farmstead chunk loads")
	if old_mac != null:
		_check(old_mac.axial == Vector2i(1, 194), "Old Mac must use the canonical Old Mac Farmstead placement")
		_check(old_mac.gender_presentation == "Masculine", "String-authored male gender must normalize to the male character-state code")

	var thessaly_definition: Dictionary = definition_registry.get_npc_definition("court_wizard_thessaly")
	_check(not thessaly_definition.is_empty(), "Court Wizard Thessaly must resolve from the authoritative character definition catalogue.")
	_check(String(thessaly_definition.get("name", "")) == "Court Wizard Thessaly", "Thessaly's authoritative definition must retain her canonical display name.")
	var thessaly: CharacterState = simulation.get_character("court_wizard_thessaly")
	var thessaly_placement: Dictionary = registry.get_placement("court_wizard_thessaly")
	_check(thessaly != null, "Court Wizard Thessaly must be registered from the authored multi-story floor placement.")
	_check(registry.get_character_ids().has("court_wizard_thessaly"), "The world placement index must include Thessaly's stable character ID.")
	_check(thessaly_placement.get("position", Vector2i.ZERO) == Vector2i(-7, -481), "Thessaly's placement must remain her authored Wizard Tower position.")
	if thessaly != null:
		_check(thessaly.axial == Vector2i(-7, -481), "Thessaly's CharacterState must use her authored Wizard Tower position.")

	var reyna: CharacterState = simulation.get_character("companion_reyna_fletcher")
	var legacy_reyna: CharacterState = simulation.get_character("reyna_fletcher")
	_check(reyna != null, "Reyna must be registered under her canonical companion ID before her farmstead chunk loads")
	_check(simulation.characters.has("companion_reyna_fletcher"), "World population must register Reyna under her canonical companion ID")
	_check(not simulation.characters.has("reyna_fletcher"), "World population must not create a second legacy-ID Reyna state")
	_check(reyna == legacy_reyna, "Canonical and legacy Reyna lookups must resolve to the same CharacterState instance")
	_check(registry.get_character_ids().has("companion_reyna_fletcher"), "World placement index must expose Reyna's canonical identity")
	_check(not registry.get_character_ids().has("reyna_fletcher"), "World placement index must not retain Reyna's legacy identity as a second actor")
	_check(not simulation.is_party_member("companion_reyna_fletcher") and not simulation.is_party_member("reyna_fletcher"), "Unrecruited Reyna must not appear in the party through either identity")
	if reyna != null:
		_check(reyna.axial == Vector2i(6, 198), "Reyna must use her canonical Old Mac Farmstead placement")
		_check(reyna.gender_presentation == "Feminine", "String-authored female gender must normalize to the female character-state code")
		var recruitment_player := CharacterState.new("player", "Recruitment Test Player", Vector2i(500, 500))
		recruitment_player.side = "player"
		simulation.register_character(recruitment_player)
		var recruited_reyna := COMPANION_CAMPAIGN_CONTENT.recruit_staged_companion(simulation, "reyna_fletcher")
		_check(bool(recruited_reyna.get("ok", false)), "Recruiting through Reyna's legacy alias must resolve her canonical world character")
		_check(String(recruited_reyna.get("character_id", "")) == "companion_reyna_fletcher", "Staged recruitment must return Reyna's canonical live character ID")
		_check(simulation.party_member_ids.has("companion_reyna_fletcher"), "Alias-based recruitment must store the canonical Reyna party ID")
		_check(not simulation.party_member_ids.has("reyna_fletcher"), "Alias-based recruitment must not store the legacy ID in the party roster")
		_check(simulation.is_party_member("companion_reyna_fletcher") and simulation.is_party_member("reyna_fletcher"), "Canonical and legacy lookups must resolve the same recruited party member")
		var dismissed_reyna := simulation.dismiss_companion("reyna_fletcher", true)
		_check(bool(dismissed_reyna.get("ok", false)), "Dismissing through Reyna's legacy alias must resolve her canonical party entry")
		_check(not simulation.is_party_member("companion_reyna_fletcher") and not simulation.is_party_member("reyna_fletcher"), "Alias-based dismissal must remove the canonical party entry")

	var mirabel: CharacterState = simulation.get_character("mirabel_quill")
	var mirabel_placement: Dictionary = registry.get_placement("mirabel_quill")
	_check(mirabel != null, "Mirabel must exist in the world simulation at her authored recruitment location")
	if mirabel != null:
		_check(mirabel.axial == mirabel_placement.get("position", Vector2i.ZERO), "Mirabel's state must match her authored world placement")

	for character_id in [
		"guildmaster_petra_voss_human_female",
		"baron_corwin_aldervale_human_male",
		"high_cleric_adelram_human_male"
	]:
		var placement: Dictionary = registry.get_placement(character_id)
		_check(String(placement.get("primary_source", "")).begins_with("campaign:"), "%s should use its campaign-owned placement as the authoritative location" % character_id)

	var occupied_hexes: Dictionary = {}
	for character_id_variant in simulation.characters:
		var character_id := String(character_id_variant)
		var state: CharacterState = simulation.get_character(character_id)
		if state == null:
			_check(false, "registered character %s must resolve from WorldSimulation" % character_id)
			continue
		var key := "%d,%d" % [state.axial.x, state.axial.y]
		_check(not occupied_hexes.has(key), "world character starting positions must be unique; %s and %s share %s" % [String(occupied_hexes.get(key, "")), character_id, key])
		occupied_hexes[key] = character_id

	simulation.free()

	# Migrate only the exact obsolete Old Mac spawn coordinate from legacy saves.
	var legacy_simulation: WorldSimulation = WORLD_SIMULATION.new()
	var legacy_old_mac := CharacterState.new()
	legacy_old_mac.id = "old_mac"
	legacy_old_mac.axial = Vector2i(12, 58)
	var legacy_states: Array[CharacterState] = [legacy_old_mac]
	_check(legacy_simulation.restore_character_states(legacy_states), "test fixture should restore the legacy Old Mac state")
	var legacy_registry: Campaign2WorldCharacterRegistry = WORLD_CHARACTER_REGISTRY.new()
	var legacy_result: Dictionary = legacy_registry.populate_simulation(legacy_simulation)
	_check(bool(legacy_result.get("ok", false)), "legacy Old Mac save should migrate without blocking world population")
	_check(legacy_result.get("legacy_migrations", []).size() == 1, "exact obsolete Old Mac start should produce one targeted migration")
	_check(legacy_simulation.get_character("old_mac").axial == Vector2i(1, 194), "legacy Old Mac state should move to his canonical Farmstead placement")
	legacy_simulation.free()

	# A restored character may have moved since its authored starting placement.
	# Population must add missing people without resetting that saved position.
	var saved_simulation: WorldSimulation = WORLD_SIMULATION.new()
	var saved_old_mac := CharacterState.new()
	saved_old_mac.id = "old_mac"
	saved_old_mac.axial = Vector2i(500, 500)
	var saved_states: Array[CharacterState] = [saved_old_mac]
	_check(saved_simulation.restore_character_states(saved_states), "test fixture should restore the existing saved Old Mac state")
	var saved_registry: Campaign2WorldCharacterRegistry = WORLD_CHARACTER_REGISTRY.new()
	var saved_result: Dictionary = saved_registry.populate_simulation(saved_simulation)
	_check(bool(saved_result.get("ok", false)), "world population should add missing states around existing save data")
	_check(saved_result.get("already_present_ids", []).has("old_mac"), "existing Old Mac state should be recognised")
	_check(saved_result.get("position_mismatches", []).size() == 1, "existing moved Old Mac should be reported as a preserved saved position")
	_check(saved_simulation.get_character("old_mac").axial == Vector2i(500, 500), "world population must not reset a saved character to the authored start")
	_check(int(saved_result.get("registered_count", 0)) == 93, "only the 93 missing world characters should be added to this save")
	saved_simulation.free()

	if failures > 0:
		push_error("Campaign2 world character registry tests failed: %d" % failures)
		quit(1)
	else:
		print("Campaign2 world character registry tests passed.")
		quit(0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error(message)
