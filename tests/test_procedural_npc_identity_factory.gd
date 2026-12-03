extends SceneTree

const IDENTITY_FACTORY = preload("res://scripts/simulation/procedural_npc_identity_factory.gd")


func _initialize() -> void:
	var first := IDENTITY_FACTORY.create_identity("silverhart", 1, "dwarf", "male", "Hall Guard")
	var repeat := IDENTITY_FACTORY.create_identity("silverhart", 1, "dwarf", "male", "Hall Guard")
	var next_person := IDENTITY_FACTORY.create_identity("silverhart", 2, "dwarf", "male", "Hall Guard")
	if not bool(first.get("ok", false)):
		_fail("Could not create a valid generated identity")
		return
	if first != repeat:
		_fail("Generated identity changed for the same settlement, sequence, race and gender")
		return
	if String(first.get("id", "")) != "generated_silverhart_resident_000001":
		_fail("Generated character ID is not stable and settlement-scoped")
		return
	if String(first.get("name", "")) == "Hall Guard" or String(first.get("name", "")).is_empty():
		_fail("An occupation was used as a personal name")
		return
	if String(first.get("title", "")) != "Hall Guard":
		_fail("Occupational role was not preserved separately as the title")
		return
	if String(first.get("race", "")) != "dwarf" or String(first.get("gender", "")) != "male":
		_fail("Generated identity did not preserve its requested race and gender")
		return
	if String(first.get("id", "")) == String(next_person.get("id", "")):
		_fail("Different residents received the same stable ID")
		return
	if String(first.get("name", "")) == String(next_person.get("name", "")):
		_fail("The deterministic name generator unexpectedly duplicated an unoccupied name")
		return

	var collision_avoided := IDENTITY_FACTORY.create_identity(
		"silverhart", 1, "dwarf", "male", "Hall Guard", [], [String(first.name)]
	)
	if not bool(collision_avoided.get("ok", false)) or String(collision_avoided.get("name", "")) == String(first.name):
		_fail("Generated name did not avoid an existing personal name")
		return
	var duplicate_id := IDENTITY_FACTORY.create_identity("silverhart", 1, "dwarf", "male", "Hall Guard", [String(first.id)])
	if bool(duplicate_id.get("ok", false)) or String(duplicate_id.get("reason", "")) != "duplicate_character_id":
		_fail("Generator did not reject a reused stable ID")
		return
	var invalid_role_only := IDENTITY_FACTORY.create_identity("silverhart", 3, "dwarf", "guard")
	if bool(invalid_role_only.get("ok", false)):
		_fail("Unsupported gender/role-only identity was accepted")
		return
	var unsupported_race := IDENTITY_FACTORY.create_identity("silverhart", 4, "dragon", "male")
	if bool(unsupported_race.get("ok", false)):
		_fail("Unsupported race was accepted")
		return

	print("PROCEDURAL_NPC_IDENTITY_TEST: PASS")
	quit(0)


func _fail(message: String) -> void:
	push_error("PROCEDURAL_NPC_IDENTITY_TEST: " + message)
	quit(1)
