extends SceneTree

const CHARACTER_STATE_SCRIPT = preload("res://scripts/simulation/character_state.gd")
const RELATIONSHIP_STATE_SCRIPT = preload("res://scripts/simulation/companion_relationship_state.gd")
const DEV_MODE_ACCESS = preload("res://scripts/autoload/dev_mode_access.gd")
const SKILL_PROGRESSION_SCRIPT = preload("res://scripts/simulation/skill_progression.gd")

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not OS.is_debug_build():
		print("Developer narrative tool tests skipped outside debug builds.")
		quit(0)
		return
	DEV_MODE_ACCESS.set_enabled(true)
	_test_relationship_overrides()
	_test_real_class_level_grant()
	_test_npc_garment_visibility_preferences()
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


func _test_npc_garment_visibility_preferences() -> void:
	DEV_MODE_ACCESS.set_npc_garment_visibility(true, false)
	var visibility := DEV_MODE_ACCESS.npc_garment_visibility()
	_check(bool(visibility.get("outerwear_hidden", false)), "Dev Mode should persist the NPC outerwear visibility toggle.")
	_check(not bool(visibility.get("underwear_hidden", true)), "NPC underwear visibility should remain independent of outerwear.")
	DEV_MODE_ACCESS.set_npc_garment_visibility(false, true)
	visibility = DEV_MODE_ACCESS.npc_garment_visibility()
	_check(not bool(visibility.get("outerwear_hidden", true)), "Outerwear visibility toggle should be independently reversible.")
	_check(bool(visibility.get("underwear_hidden", false)), "Dev Mode should persist the NPC underwear visibility toggle.")
	DEV_MODE_ACCESS.set_npc_garment_visibility(false, false)


func _test_real_class_level_grant() -> void:
	var character = CHARACTER_STATE_SCRIPT.new("dev_level_test", "Developer Test")
	character.attributes = {"strength": 0, "endurance": 0, "weapons": 0, "fighter": 0}
	SKILL_PROGRESSION_SCRIPT.initialise(character)
	var result: Dictionary = SKILL_PROGRESSION_SCRIPT.grant_level(character, "fighter", "dev_test_fighter_level")
	_check(bool(result.get("ok", false)), "The developer progression action should use the real class-level grant.")
	_check(character.level == 2, "A granted class level should increment character level.")
	_check(int(character.class_levels.get("fighter", 0)) == 1, "The selected class should be recorded in class history.")
	_check(character.class_level_sequence.has("fighter"), "The class-level sequence should record the selected class.")
	_check(int(character.attributes.get("strength", 0)) == 2, "The real class bonus should be granted.")
