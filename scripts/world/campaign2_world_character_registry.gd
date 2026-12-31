class_name Campaign2WorldCharacterRegistry
extends RefCounted
## Canonical world-wide index of authored character and settlement-animal placements.
## This owns logical population registration only; presenters consume its authoritative states.
## Chunk and interior presenters never create logical population or load 3D models.

const CHARACTER_DEFINITION_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_character_definition_registry.gd")
const MULTISTORY_LOCATION_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_multistory_location_registry.gd")
const CAMPAIGN_NPC_PLACEMENT_REGISTRY_SCRIPT = preload("res://scripts/world/campaign2_campaign_npc_placement_registry.gd")
const CHARACTER_FACTORY = preload("res://scripts/simulation/campaign_character_factory.gd")
const MONSTER_FACTORY = preload("res://scripts/simulation/campaign_monster_character_factory.gd")
const ANIMAL_CATALOG_SCRIPT = preload("res://scripts/simulation/animal_catalog.gd")

const SETTLEMENT_PRIORITY := 1
const MULTISTORY_PRIORITY := 2
const CAMPAIGN_PRIORITY := 3
# Exact obsolete opening-world spawn used by HollowTankard before Old Mac's
# canonical Farmstead placement was streamed. Only this known stale position
# is migrated; all other saved character positions are preserved.
const LEGACY_OLD_MAC_OPENING_HEX := Vector2i(12, 58)

var placements_by_id: Dictionary = {}
var animal_placements_by_id: Dictionary = {}
var validation_errors: Array[String] = []
var resolved_conflicts: Array[Dictionary] = []
var applied_legacy_migrations: Array[Dictionary] = []


## Builds the canonical source/priority index without creating or mutating simulation state.
## Chunk presenters use this to distinguish overworld placements from interior-owned actors.
func rebuild_placement_index(terrain_data: Campaign2WorldTerrainData) -> Dictionary:
	placements_by_id.clear()
	animal_placements_by_id.clear()
	validation_errors.clear()
	resolved_conflicts.clear()
	applied_legacy_migrations.clear()
	if terrain_data == null:
		validation_errors.append("World character registry requires Campaign2WorldTerrainData.")
		return {"ok": false, "errors": validation_errors.duplicate(), "placement_count": 0}
	_collect_placements(terrain_data)
	return {
		"ok": validation_errors.is_empty(),
		"errors": validation_errors.duplicate(),
		"placement_count": placements_by_id.size()
	}


func populate_simulation(simulation: WorldSimulation) -> Dictionary:
	placements_by_id.clear()
	validation_errors.clear()
	resolved_conflicts.clear()
	applied_legacy_migrations.clear()
	if simulation == null:
		return _result(false, 0, [], [], [])

	var terrain_data: Campaign2WorldTerrainData = simulation.world_cell_loader.terrain_data
	var character_definitions: Campaign2CharacterDefinitionRegistry = CHARACTER_DEFINITION_REGISTRY_SCRIPT.new()
	_collect_placements(terrain_data)

	for error in character_definitions.validation_errors:
		validation_errors.append(String(error))
	if not validation_errors.is_empty():
		return _result(false, placements_by_id.size(), [], [], [])

	# Publish the character catalogue's legacy-ID aliases to the runtime world
	# registry before population. Authored placements are canonicalised below,
	# while old callers can still resolve the same state through historical IDs.
	for legacy_id_variant in CHARACTER_DEFINITION_REGISTRY_SCRIPT.CHARACTER_ID_ALIASES:
		var legacy_id := String(legacy_id_variant)
		var canonical_id := CHARACTER_DEFINITION_REGISTRY_SCRIPT.canonical_character_id(legacy_id)
		if not simulation.register_character_id_alias(legacy_id, canonical_id):
			validation_errors.append("Could not register world character ID alias %s -> %s." % [legacy_id, canonical_id])
	if not validation_errors.is_empty():
		return _result(false, placements_by_id.size(), [], [], [])

	_migrate_known_legacy_positions(simulation)
	if not validation_errors.is_empty():
		return _result(false, placements_by_id.size(), [], [], [])

	var starting_loadouts: Dictionary = CHARACTER_FACTORY.load_starting_loadouts()
	var states_to_register: Array[CharacterState] = []
	var already_present_ids: Array[String] = []
	var registered_animal_ids: Array[String] = []
	var already_present_animal_ids: Array[String] = []
	var position_mismatches: Array[Dictionary] = []

	var character_ids: Array[String] = []
	for character_id_variant in placements_by_id.keys():
		character_ids.append(String(character_id_variant))
	character_ids.sort()

	for character_id in character_ids:
		var placement: Dictionary = placements_by_id[character_id]
		var spawn_hex: Vector2i = placement.get("position", Vector2i.ZERO)
		var existing_state: CharacterState = simulation.get_character(character_id)
		if existing_state != null:
			already_present_ids.append(character_id)
			if existing_state.axial != spawn_hex:
				position_mismatches.append({
					"character_id": character_id,
					"authored_position": spawn_hex,
					"saved_position": existing_state.axial
				})
			continue

		var profile: Dictionary = character_definitions.get_npc_definition(character_id)
		if profile.is_empty():
			validation_errors.append("World character %s has a placement but no character or monster definition." % character_id)
			continue
		var state: CharacterState = _create_character_state(
			character_id,
			profile,
			spawn_hex,
			starting_loadouts
		)
		if state == null:
			validation_errors.append("Could not create world CharacterState for %s." % character_id)
			continue
		states_to_register.append(state)

	var animal_ids: Array[String] = []
	for animal_id_variant in animal_placements_by_id.keys():
		animal_ids.append(String(animal_id_variant))
	animal_ids.sort()
	for animal_id in animal_ids:
		var animal_placement: Dictionary = animal_placements_by_id[animal_id]
		var existing_animal: CharacterState = simulation.get_character(animal_id)
		if existing_animal != null:
			already_present_animal_ids.append(animal_id)
			continue
		var animal_state: CharacterState = ANIMAL_CATALOG_SCRIPT.create_state(
			String(animal_placement.get("kind", "")),
			animal_id,
			String(animal_placement.get("display_name", animal_id)),
			animal_placement.get("position", Vector2i.ZERO),
			0
		)
		if animal_state == null:
			validation_errors.append("Could not create world animal CharacterState for %s." % animal_id)
			continue
		animal_state.side = "neutral"
		animal_state.combat_dormant = true
		if not animal_state.tags.has("ambient_animal"):
			animal_state.tags.append("ambient_animal")
		states_to_register.append(animal_state)
		registered_animal_ids.append(animal_id)

	if not validation_errors.is_empty():
		return _result(false, placements_by_id.size(), [], already_present_ids, position_mismatches)

	# Batch restore validates occupancy for the entire world population before
	# committing any new state. Existing saved states are deliberately retained.
	if not states_to_register.is_empty() and not simulation.restore_character_states(states_to_register):
		validation_errors.append("World character population batch was rejected; check duplicate occupied hexes and existing saved characters.")
		return _result(false, placements_by_id.size(), [], already_present_ids, position_mismatches)

	var registered_ids: Array[String] = []
	for state in states_to_register:
		if not animal_placements_by_id.has(state.id):
			registered_ids.append(state.id)
	registered_ids.sort()
	registered_animal_ids.sort()
	var result := _result(true, placements_by_id.size(), registered_ids, already_present_ids, position_mismatches)
	result["animal_placement_count"] = animal_placements_by_id.size()
	result["registered_animal_count"] = registered_animal_ids.size()
	result["registered_animal_ids"] = registered_animal_ids.duplicate()
	result["already_present_animal_ids"] = already_present_animal_ids.duplicate()
	return result


func get_animal_ids() -> Array[String]:
	var result: Array[String] = []
	for animal_id in animal_placements_by_id:
		result.append(String(animal_id))
	result.sort()
	return result


func get_character_ids() -> Array[String]:
	var result: Array[String] = []
	for character_id in placements_by_id:
		result.append(String(character_id))
	result.sort()
	return result


func get_placement(character_id: String) -> Dictionary:
	var canonical_id := CHARACTER_DEFINITION_REGISTRY_SCRIPT.canonical_character_id(character_id)
	return (placements_by_id.get(canonical_id, {}) as Dictionary).duplicate(true)


func get_animal_placement(animal_id: String) -> Dictionary:
	return (animal_placements_by_id.get(animal_id, {}) as Dictionary).duplicate(true)


func _migrate_known_legacy_positions(simulation: WorldSimulation) -> void:
	var old_mac: CharacterState = simulation.get_character("old_mac")
	var placement: Dictionary = placements_by_id.get("old_mac", {})
	if old_mac == null or placement.is_empty():
		return
	if old_mac.axial != LEGACY_OLD_MAC_OPENING_HEX:
		return
	var previous_position := old_mac.axial
	var canonical_position: Vector2i = placement.get("position", Vector2i.ZERO)
	old_mac.axial = canonical_position
	var replacement_states: Array[CharacterState] = [old_mac]
	if not simulation.restore_character_states(replacement_states):
		old_mac.axial = previous_position
		validation_errors.append(
			"Could not migrate Old Mac from obsolete Hollowmere coordinate %s to Farmstead coordinate %s." %
			[previous_position, canonical_position]
		)
		return
	applied_legacy_migrations.append({
		"character_id": "old_mac",
		"from": previous_position,
		"to": canonical_position
	})


func _collect_placements(terrain_data: Campaign2WorldTerrainData) -> void:
	placements_by_id.clear()
	animal_placements_by_id.clear()
	if terrain_data == null:
		validation_errors.append("World character registry requires Campaign2WorldTerrainData.")
		return

	# Settlement-owned named actors use the settlement's explicit world transform.
	for entry_variant in terrain_data.settlement_layouts:
		if not entry_variant is Dictionary:
			continue
		var entry: Dictionary = entry_variant
		var definition: Dictionary = entry.get("definition", {})
		var settlement_id := String(entry.get("id", definition.get("id", "unknown")))
		var origin := _read_axial(entry.get("origin", Vector2i.ZERO))
		var authored_placements: Dictionary = definition.get("placements", {})
		var actors_value: Variant = authored_placements.get("characters", [])
		if not actors_value is Array:
			validation_errors.append("Settlement %s has a non-array NPC placement list." % settlement_id)
			continue
		for actor_value in actors_value:
			if not actor_value is Dictionary:
				continue
			var actor: Dictionary = actor_value
			var character_id := String(actor.get("character_id", actor.get("id", ""))).strip_edges()
			if character_id == "player" or character_id == "player_start":
				continue
			if character_id.is_empty() or not actor.has("position"):
				validation_errors.append("Settlement %s has an NPC placement missing id or position." % settlement_id)
				continue
			_add_placement(
				character_id,
				_read_axial(actor.get("position")) + origin,
				"settlement:%s" % settlement_id,
				SETTLEMENT_PRIORITY
			)

	# Multi-story actor positions are already authored in the global world frame.
	var multistory_registry: Campaign2MultiStoryLocationRegistry = MULTISTORY_LOCATION_REGISTRY_SCRIPT.new()
	for location_id in multistory_registry.location_ids():
		var location: Dictionary = multistory_registry.get_definition(location_id)
		for floor_value in location.get("floors", []):
			if not floor_value is Dictionary:
				continue
			var floor_definition: Dictionary = floor_value
			var floor_number := int(floor_definition.get("floor", 0))
			for actor_value in floor_definition.get("actors", []):
				if not actor_value is Dictionary:
					continue
				var actor: Dictionary = actor_value
				var character_id := String(actor.get("character_id", actor.get("id", ""))).strip_edges()
				if character_id.is_empty() or not actor.has("position"):
					validation_errors.append("Multi-story location %s floor %d has an actor missing id or position." % [location_id, floor_number])
					continue
				_add_placement(
					character_id,
					_read_axial(actor.get("position")),
					"multistory:%s:%d" % [location_id, floor_number],
					MULTISTORY_PRIORITY
				)

	# Campaign-owned floor placements take precedence over the older exterior/
	# settlement placement for the same stable identity.
	var campaign_registry: Campaign2CampaignNpcPlacementRegistry = CAMPAIGN_NPC_PLACEMENT_REGISTRY_SCRIPT.new()
	for placement_value in campaign_registry.all_placements():
		if not placement_value is Dictionary:
			continue
		var placement: Dictionary = placement_value
		var location_id := String(placement.get("location_id", "unknown"))
		var floor_number := int(placement.get("floor", 0))
		for actor_value in placement.get("actors", []):
			if not actor_value is Dictionary:
				continue
			var actor: Dictionary = actor_value
			var character_id := String(actor.get("character_id", actor.get("id", ""))).strip_edges()
			if character_id.is_empty() or not actor.has("position"):
				validation_errors.append("Campaign placement %s floor %d has an actor missing id or position." % [location_id, floor_number])
				continue
			_add_placement(
				character_id,
				_read_axial(actor.get("position")),
				"campaign:%s:%d" % [location_id, floor_number],
				CAMPAIGN_PRIORITY
			)

	_collect_animal_placements(terrain_data)
	_validate_unique_positions()


func _collect_animal_placements(terrain_data: Campaign2WorldTerrainData) -> void:
	for entry_variant in terrain_data.settlement_layouts:
		if not entry_variant is Dictionary:
			continue
		var entry: Dictionary = entry_variant
		var definition: Dictionary = entry.get("definition", {})
		var settlement_id := String(entry.get("id", definition.get("id", "unknown")))
		var origin := _read_axial(entry.get("origin", Vector2i.ZERO))
		var authored_placements: Dictionary = definition.get("placements", {})
		var creatures_value: Variant = authored_placements.get("creatures", [])
		if not creatures_value is Array:
			validation_errors.append("Settlement %s has a non-array creature placement list." % settlement_id)
			continue
		for creature_value in creatures_value:
			if not creature_value is Dictionary:
				continue
			var creature: Dictionary = creature_value
			var creature_id := String(creature.get("id", "")).strip_edges()
			var creature_kind := String(creature.get("kind", "")).strip_edges().to_lower()
			if creature_id.is_empty() or creature_kind.is_empty():
				validation_errors.append("Settlement %s has a creature placement missing ID or kind." % settlement_id)
				continue
			var animal_id := "animal_" + creature_id.to_lower()
			var record := {
				"id": animal_id,
				"creature_id": creature_id,
				"kind": creature_kind,
				"display_name": String(creature.get("display_name", creature_id)),
				"position": _read_axial(creature.get("position", creature.get("hex", Vector2i.ZERO))) + origin,
				"behaviour": String(creature.get("behaviour", "passive_wildlife")),
				"scale": float(creature.get("scale", 1.0)),
				"asset_path": String(creature.get("asset_path", "")),
				"asset": String(creature.get("asset", "")),
				"dialogue_id": String(creature.get("dialogue_id", "")),
				"source": "settlement:%s" % settlement_id
			}
			if animal_placements_by_id.has(animal_id):
				var existing: Dictionary = animal_placements_by_id[animal_id]
				if existing.get("kind") != creature_kind or existing.get("position") != record["position"]:
					validation_errors.append("Animal %s has conflicting authored placements in %s and %s." % [animal_id, String(existing.get("source", "unknown")), settlement_id])
				continue
			animal_placements_by_id[animal_id] = record


func _add_placement(character_id: String, position: Vector2i, source: String, priority: int) -> void:
	var canonical_id := CHARACTER_DEFINITION_REGISTRY_SCRIPT.canonical_character_id(character_id)
	if canonical_id.is_empty():
		validation_errors.append("World character placement from %s has an empty stable ID." % source)
		return

	if not placements_by_id.has(canonical_id):
		placements_by_id[canonical_id] = {
			"character_id": canonical_id,
			"position": position,
			"priority": priority,
			"primary_source": source,
			"sources": [source],
			"alternate_positions": []
		}
		return

	var record: Dictionary = placements_by_id[canonical_id]
	var sources: Array = record.get("sources", [])
	if not sources.has(source):
		sources.append(source)
	record["sources"] = sources
	if record.get("position", Vector2i.ZERO) == position:
		if priority > int(record.get("priority", 0)):
			record["priority"] = priority
			record["primary_source"] = source
		placements_by_id[canonical_id] = record
		return

	var existing_priority := int(record.get("priority", 0))
	var existing_position: Vector2i = record.get("position", Vector2i.ZERO)
	var existing_source := String(record.get("primary_source", "unknown"))
	if priority > existing_priority:
		(record["alternate_positions"] as Array).append({
			"position": existing_position,
			"source": existing_source
		})
		record["position"] = position
		record["priority"] = priority
		record["primary_source"] = source
		resolved_conflicts.append({
			"character_id": canonical_id,
			"kept_position": position,
			"kept_source": source,
			"superseded_position": existing_position,
			"superseded_source": existing_source
		})
	elif priority < existing_priority:
		(record["alternate_positions"] as Array).append({
			"position": position,
			"source": source
		})
		resolved_conflicts.append({
			"character_id": canonical_id,
			"kept_position": existing_position,
			"kept_source": existing_source,
			"superseded_position": position,
			"superseded_source": source
		})
	else:
		validation_errors.append(
			"Character %s has conflicting equal-priority placements at %s (%s) and %s (%s)." %
			[canonical_id, existing_position, existing_source, position, source]
		)
	placements_by_id[canonical_id] = record


func _validate_unique_positions() -> void:
	var owner_by_hex: Dictionary = {}
	for character_id_variant in placements_by_id:
		var character_id := String(character_id_variant)
		var position: Vector2i = placements_by_id[character_id].get("position", Vector2i.ZERO)
		var key := "%d,%d" % [position.x, position.y]
		if owner_by_hex.has(key) and String(owner_by_hex[key]) != character_id:
			validation_errors.append(
				"World characters %s and %s share authored starting hex %s." %
				[String(owner_by_hex[key]), character_id, key]
			)
		else:
			owner_by_hex[key] = character_id


func _create_character_state(
	character_id: String,
	profile: Dictionary,
	spawn_hex: Vector2i,
	base_starting_loadouts: Dictionary
) -> CharacterState:
	if String(profile.get("profile_kind", "character")) == "monster_npc":
		return MONSTER_FACTORY.create_state(profile, spawn_hex)

	var npc_profile := profile.duplicate(true)
	var progression_value: Variant = profile.get("progression", {})
	var progression: Dictionary = {}
	if progression_value is Dictionary and not progression_value.is_empty():
		progression = progression_value.duplicate(true)
	else:
		var class_levels: Variant = profile.get("class_levels", [])
		if class_levels is Array and not class_levels.is_empty():
			progression = {
				"race": String(profile.get("race", "human")),
				"class_levels": class_levels.duplicate(true),
				"skill_picks": _duplicate_collection(profile.get("skill_picks", [])),
				"seed": profile.get("seed", "world-population:" + character_id)
			}
	if progression.is_empty():
		npc_profile.erase("progression")
	else:
		npc_profile["progression"] = progression
	var params: Dictionary = {}
	var params_value: Variant = profile.get("params", {})
	if params_value is Dictionary:
		params = params_value.duplicate(true)
	var appearance: Dictionary = {}
	var appearance_value: Variant = profile.get("appearance", {})
	if appearance_value is Dictionary:
		appearance = appearance_value
	var gender_value: Variant = profile.get(
		"gender",
		params.get("gender", appearance.get("gender_presentation", appearance.get("body_variant", 1)))
	)
	var gender_code := _gender_code(gender_value)
	params["gender"] = gender_code
	npc_profile["params"] = params

	var starting_loadouts := base_starting_loadouts.duplicate(true)
	var equipment_value: Variant = profile.get("equipment", [])
	if equipment_value is Array and not (equipment_value as Array).is_empty():
		starting_loadouts[character_id] = (equipment_value as Array).duplicate(true)

	var state: CharacterState = CHARACTER_FACTORY.create_npc_state(
		character_id,
		String(profile.get("name", character_id)),
		spawn_hex,
		npc_profile,
		starting_loadouts
	)
	if state == null:
		return null

	var authored_side := String(profile.get("side", "")).strip_edges()
	if not authored_side.is_empty():
		state.side = authored_side
	state.combat_dormant = state.side == "neutral"
	state.time_points = state.max_time_points
	state.sync_skill_effects()
	return state


func _gender_code(value: Variant) -> int:
	if value is int or value is float:
		return clampi(int(value), 0, 1)
	var normalized := String(value).strip_edges().to_lower()
	if normalized in ["male", "masculine", "man", "he/him"]:
		return 1
	if normalized in ["female", "feminine", "woman", "she/her"]:
		return 0
	return 1


func _duplicate_collection(value: Variant) -> Variant:
	if value is Array:
		return (value as Array).duplicate(true)
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	return []


func _read_axial(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Vector2:
		return Vector2i(roundi(value.x), roundi(value.y))
	if value is Dictionary:
		return Vector2i(
			int(value.get("q", value.get("x", 0))),
			int(value.get("r", value.get("y", 0)))
		)
	if value is Array and value.size() >= 2:
		return Vector2i(int(value[0]), int(value[1]))
	return Vector2i.ZERO


func _result(
	ok: bool,
	placement_count: int,
	registered_ids: Array,
	already_present_ids: Array,
	position_mismatches: Array
) -> Dictionary:
	return {
		"ok": ok and validation_errors.is_empty(),
		"placement_count": placement_count,
		"registered_count": registered_ids.size(),
		"registered_ids": registered_ids.duplicate(),
		"already_present_ids": already_present_ids.duplicate(),
		"position_mismatches": position_mismatches.duplicate(true),
		"resolved_conflicts": resolved_conflicts.duplicate(true),
		"legacy_migrations": applied_legacy_migrations.duplicate(true),
		"errors": validation_errors.duplicate()
	}
