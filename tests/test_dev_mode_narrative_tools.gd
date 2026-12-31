extends SceneTree

const CHARACTER_STATE_SCRIPT = preload("res://scripts/simulation/character_state.gd")
const RELATIONSHIP_STATE_SCRIPT = preload("res://scripts/simulation/companion_relationship_state.gd")
const DEV_MODE_ACCESS = preload("res://scripts/autoload/dev_mode_access.gd")
const ARA_CHARACTER_ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")
const SKILL_PROGRESSION_SCRIPT = preload("res://scripts/simulation/skill_progression.gd")
const DEV_COMPANION_TELEPORT = preload("res://scripts/world/dev_companion_teleport_service.gd")

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not OS.is_debug_build():
		print("Developer narrative tool tests skipped outside debug builds.")
		quit(0)
		return
	DEV_MODE_ACCESS.set_enabled(true)
	var dev_settings := DEV_MODE_ACCESS.settings_node()
	dev_settings.call("set_hide_npc_outer_clothing", true)
	dev_settings.call("set_hide_npc_underwear", true)
	_check(bool(dev_settings.get("hide_npc_outer_clothing")), "Dev Mode should retain the NPC outer-clothing visibility toggle.")
	_check(bool(dev_settings.get("hide_npc_underwear")), "Dev Mode should retain the NPC underwear visibility toggle.")
	dev_settings.call("set_hide_npc_outer_clothing", false)
	dev_settings.call("set_hide_npc_underwear", false)
	_test_npc_garment_visibility_slots()
	_test_relationship_overrides()
	_test_real_class_level_grant()
	_test_companion_teleport_resolution()
	DEV_MODE_ACCESS.set_enabled(false)
	if _failures > 0:
		push_error("%d developer narrative tool assertion(s) failed." % _failures)
		quit(1)
		return
	print("Developer narrative tool tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)



func _test_npc_garment_visibility_slots() -> void:
	_check(not ARA_CHARACTER_ACTOR.is_dev_hidden_npc_equipment_slot("player", "shirt", true, true), "Dev garment visibility must never hide the player's outer clothing.")
	_check(not ARA_CHARACTER_ACTOR.is_dev_hidden_npc_equipment_slot("player", "underTop", true, true), "Dev garment visibility must never hide the player's underwear.")
	_check(ARA_CHARACTER_ACTOR.is_dev_hidden_npc_equipment_slot("elder_marta", "shirt", true, false), "Hide top should hide NPC shirt slots.")
	_check(ARA_CHARACTER_ACTOR.is_dev_hidden_npc_equipment_slot("elder_marta", "pants", true, false), "Hide pants should hide NPC pants/skirt slots.")
	_check(not ARA_CHARACTER_ACTOR.is_dev_hidden_npc_equipment_slot("elder_marta", "underTop", true, false), "Hiding outer clothing should leave NPC underwear visible.")
	_check(ARA_CHARACTER_ACTOR.is_dev_hidden_npc_equipment_slot("companion_reyna_fletcher", "underTop", false, true), "Hide bra should include named companion actors.")
	_check(ARA_CHARACTER_ACTOR.is_dev_hidden_npc_equipment_slot("companion_reyna_fletcher", "underBottom", false, true), "Hide briefs should include named companion actors.")
	_check(not ARA_CHARACTER_ACTOR.is_dev_hidden_npc_equipment_slot("elder_marta", "helmet", true, true), "Dev garment visibility must not hide unrelated equipment slots.")


func _test_relationship_overrides() -> void:
	var relationships = RELATIONSHIP_STATE_SCRIPT.new()
	relationships.set_presentation("wren_talbot", "feminine")
	var result: Dictionary = relationships.set_developer_values(
		"wren_talbot",
		{"trust": 100, "friendship": 100, "attraction": 0, "romantic_bond": 0},
		"automated developer relationship test"
	)
	_check(bool(result.get("ok", false)), "Dev Mode should allow a relationship test override.")
	var state: Dictionary = result.get("state", {})
	_check(float(state.get("trust", -1)) == 100.0, "Developer trust override should apply exactly.")
	_check(float(state.get("friendship", -1)) == 100.0, "Developer friendship override should apply exactly.")
	_check(float(state.get("attraction", -1)) == 0.0, "Developer attraction override should apply exactly.")
	_check(float(state.get("romantic_bond", -1)) == 0.0, "Developer romantic bond override should apply exactly.")
	var capped := relationships.adjust("wren_talbot", {"attraction": 100.0})
	_check(float(capped.state.get("attraction", -1)) == 30.0, "Ordinary relationship changes must retain authored attraction caps.")
	DEV_MODE_ACCESS.set_enabled(false)
	var rejected: Dictionary = relationships.set_developer_values("wren_talbot", {"trust": 1})
	_check(not bool(rejected.get("ok", true)), "Developer overrides must reject edits while Dev Mode is disabled.")
	DEV_MODE_ACCESS.set_enabled(true)


func _test_real_class_level_grant() -> void:
	var character = CHARACTER_STATE_SCRIPT.new("dev_level_test", "Developer Test")
	character.attributes = {"strength": 0, "endurance": 0, "weapons": 0, "fighter": 0}
	SKILL_PROGRESSION_SCRIPT.initialise(character)
	var result: Dictionary = SKILL_PROGRESSION_SCRIPT.grant_level(character, "fighter", "dev_test_fighter_level")
	_check(bool(result.get("ok", false)), "The developer progression action should use the real class-level grant.")
	_check(character.level == 2, "A granted class level should increment character level.")
	_check(int(character.class_levels.get("fighter", 0)) == 1, "The selected class should be recorded in class history.")
	_check(character.class_level_sequence.has("fighter"), "The class-level sequence should record the selected class.")
	_check(int(result.get("race_pools", {}).get("strength", 0)) == 1, "The level-up should grant the Human race Strength allocation.")
	_check(int(result.get("class_pools", {}).get("strength", 0)) == 2, "The level-up should grant the Fighter class Strength allocation.")
	_check(int(character.attributes.get("strength", 0)) == 3, "The real race and class Strength bonuses should both be granted.")

class MockCompanionSimulation extends RefCounted:
	var characters: Dictionary = {}

	func get_character(character_id: String) -> CharacterState:
		return characters.get(character_id) as CharacterState


func _test_companion_teleport_resolution() -> void:
	var simulation := MockCompanionSimulation.new()
	var reyna = CHARACTER_STATE_SCRIPT.new("runtime_npc_reyna", "Reyna Fletcher")
	simulation.characters[reyna.id] = reyna
	_check(DEV_COMPANION_TELEPORT.find_companion(simulation, "reyna") == reyna, "Reyna teleport should resolve the full display name when the runtime ID differs.")

	var mirabel = CHARACTER_STATE_SCRIPT.new("mirabel_quill", "Mirabel Quill")
	simulation.characters[mirabel.id] = mirabel
	_check(DEV_COMPANION_TELEPORT.find_companion(simulation, "mirabel") == mirabel, "Mirabel teleport should resolve her canonical runtime ID.")

	var aldric = CHARACTER_STATE_SCRIPT.new("runtime_aldric", "Ser Aldric Thorne")
	simulation.characters[aldric.id] = aldric
	_check(DEV_COMPANION_TELEPORT.find_companion(simulation, "aldric") == aldric, "Aldric teleport should resolve his full display name.")

	_check(DEV_COMPANION_TELEPORT.find_companion(simulation, "dagna") == null, "An absent companion must not resolve to an unrelated character.")
