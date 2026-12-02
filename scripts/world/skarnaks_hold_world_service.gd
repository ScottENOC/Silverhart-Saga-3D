class_name SkarnaksHoldWorldService
extends RefCounted
## Streams Skarnak's Hold's named NPCs and denning troll with their owning
## regional terrain chunks. Campaign state remains in WorldSimulation.

const ENCOUNTER = preload("res://scripts/simulation/prove_your_strength_encounter.gd")
const MONSTER_ACTOR_FACTORY = preload("res://scripts/presentation/campaign_monster_actor_factory.gd")
const HEX_RADIUS := HexGrid.DEFAULT_RADIUS_M

static func present_chunk(
	simulation: WorldSimulation,
	chunk_root: Node3D,
	chunk_min: Vector2i,
	chunk_size: int,
	terrain_data: Campaign2WorldTerrainData
) -> Dictionary:
	if simulation == null or chunk_root == null or chunk_size <= 0:
		return {"ok": false, "reason": "missing_simulation_or_chunk"}
	var actor_specs := [
		{"id": ENCOUNTER.WARLORD_ID, "kind": "orc_warlord"},
		{"id": ENCOUNTER.TRADER_ID, "kind": "orc_trader"},
		{"id": ENCOUNTER.TROLL_ID, "kind": "troll"}
	]
	var relevant := false
	for spec in actor_specs:
		var hex := _hex_for_id(String(spec.id))
		if _hex_is_in_chunk(hex, chunk_min, chunk_size):
			relevant = true
			break
	if not relevant:
		return {"ok": true, "spawned_ids": []}
	var ensured := ENCOUNTER.ensure_location_characters(simulation)
	if not bool(ensured.get("ok", false)):
		return {"ok": false, "reason": "location_character_registration_failed", "detail": ensured}
	var spawned_ids: Array[String] = []
	for spec in actor_specs:
		var character_id := String(spec.id)
		var state := simulation.get_character(character_id)
		if state == null or not state.alive or not _hex_is_in_chunk(state.axial, chunk_min, chunk_size):
			continue
		if character_id == ENCOUNTER.WARLORD_ID and simulation.is_party_member(character_id):
			continue
		var actor := MONSTER_ACTOR_FACTORY.create_actor(state, String(spec.kind))
		if actor == null:
			return {"ok": false, "reason": "actor_creation_failed", "character_id": character_id}
		actor.name = character_id
		actor.set_meta("character_id", character_id)
		actor.set_meta("campaign2_npc_id", character_id)
		actor.set_meta("dialogue_id", "orc_warlord" if character_id == ENCOUNTER.WARLORD_ID else "orc_trader" if character_id == ENCOUNTER.TRADER_ID else "")
		actor.set_meta("title", "Warlord of Skarnak's Hold" if character_id == ENCOUNTER.WARLORD_ID else "Stronghold Trader" if character_id == ENCOUNTER.TRADER_ID else "Denning Troll")
		actor.set_meta("ambient_enabled", false)
		actor.add_to_group("campaign2_npc")
		var elevation := terrain_data.elevation_for_hex(state.axial) if terrain_data != null else 0.0
		actor.position = HexGrid.axial_to_world(state.axial, HEX_RADIUS, elevation)
		chunk_root.add_child(actor)
		spawned_ids.append(character_id)
	return {"ok": true, "spawned_ids": spawned_ids}


static func _hex_for_id(character_id: String) -> Vector2i:
	match character_id:
		ENCOUNTER.WARLORD_ID:
			return ENCOUNTER.WARLORD_HEX
		ENCOUNTER.TRADER_ID:
			return ENCOUNTER.TRADER_HEX
		ENCOUNTER.TROLL_ID:
			return ENCOUNTER.TROLL_HEX
		_:
			return Vector2i.ZERO


static func _hex_is_in_chunk(hex: Vector2i, chunk_min: Vector2i, chunk_size: int) -> bool:
	return hex.x >= chunk_min.x and hex.x < chunk_min.x + chunk_size and hex.y >= chunk_min.y and hex.y < chunk_min.y + chunk_size
