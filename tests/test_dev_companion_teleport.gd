extends SceneTree
## Regression coverage for the differing profile/runtime IDs used by companions.

const TELEPORT_SERVICE = preload("res://scripts/world/dev_companion_teleport_service.gd")


class MockSimulation extends RefCounted:
	var characters: Dictionary = {}

	func get_character(character_id: String) -> CharacterState:
		return characters.get(character_id) as CharacterState


func _initialize() -> void:
	var simulation := MockSimulation.new()
	var reyna := CharacterState.new("runtime_npc_reyna", "Reyna Fletcher", Vector2i.ZERO)
	simulation.characters[reyna.id] = reyna

	# The profile/game ID is not the CharacterState ID; full display-name
	# fallback must still resolve the live character.
	var resolved := TELEPORT_SERVICE.find_companion(simulation, "reyna")
	if resolved != reyna:
		_fail("Reyna was not resolved by her full display name.")
		return

	var mirabel := CharacterState.new("mirabel_quill", "Mirabel Quill", Vector2i(1, 0))
	simulation.characters[mirabel.id] = mirabel
	if TELEPORT_SERVICE.find_companion(simulation, "mirabel") != mirabel:
		_fail("Mirabel was not resolved by her canonical runtime ID.")
		return

	var aldric := CharacterState.new("runtime_aldric", "Ser Aldric Thorne", Vector2i(2, 0))
	simulation.characters[aldric.id] = aldric
	if TELEPORT_SERVICE.find_companion(simulation, "aldric") != aldric:
		_fail("Aldric was not resolved by his full display name.")
		return

	if TELEPORT_SERVICE.find_companion(simulation, "dagna") != null:
		_fail("An absent companion unexpectedly resolved.")
		return

	print("DEV_COMPANION_TELEPORT_TEST: PASS")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
