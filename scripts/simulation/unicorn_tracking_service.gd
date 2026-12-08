class_name UnicornTrackingService
extends RefCounted
## Source-faithful Knowledge: Nature rules for the Silver Trail.
## Physical track meshes are authored by WorldUnicornTrackPresentation.

const VISIBILITY_BY_NATURE_RANK := {0: 0.0, 1: 0.05, 2: 0.35, 3: 0.7}
const PATROL_WAYPOINTS: Array[Vector2i] = [
	Vector2i(-274, 24), Vector2i(-277, 32), Vector2i(-286, 36), Vector2i(-294, 32),
	Vector2i(-298, 24), Vector2i(-295, 16), Vector2i(-286, 12), Vector2i(-278, 16)
]

static func nature_rank_for_character(character: CharacterState) -> int:
	if character == null:
		return 0
	return clampi(maxi(int(character.skills.get("druid_knowledge_nature", 0)), int(character.skills.get("elf_knowledge_nature", 0))), 0, 3)


static func track_is_visible(hex: Vector2i, nature_rank: int) -> bool:
	var fraction := float(VISIBILITY_BY_NATURE_RANK.get(clampi(nature_rank, 0, 3), 0.0))
	if fraction <= 0.0:
		return false
	return _hash_hex_01(hex) < fraction


static func track_detail(direction: Vector2i, segment_index: int, current_waypoint_index: int, nature_rank: int) -> Dictionary:
	var rank := clampi(nature_rank, 0, 3)
	if rank <= 1:
		return {"visible": true, "text": "Faint hoofprints, half-obscured — hard to say which way they lead."}
	var message := "Hoofprints lead %s." % _direction_label(direction)
	if rank >= 3 and current_waypoint_index >= 0:
		message += " They look %s." % _age_label(segment_index, current_waypoint_index)
	return {"visible": true, "text": message, "direction": _direction_label(direction), "age": _age_label(segment_index, current_waypoint_index) if rank >= 3 and current_waypoint_index >= 0 else ""}


static func current_waypoint_index(simulation: WorldSimulation) -> int:
	if simulation == null or simulation.campaign_journal == null:
		return -1
	var unicorn := simulation.get_character("wild_unicorn")
	if unicorn == null or not unicorn.alive:
		return -1
	var flags: Dictionary = simulation.campaign_journal.world_flags
	if not flags.has("wild_unicorn_patrol_target_index"):
		return -1
	return posmod(int(flags["wild_unicorn_patrol_target_index"]), PATROL_WAYPOINTS.size())


static func nearest_waypoint_index(hex: Vector2i) -> int:
	var nearest_index := 0
	var nearest_distance := 2147483647
	for index in range(PATROL_WAYPOINTS.size()):
		var delta: Vector2i = hex - PATROL_WAYPOINTS[index]
		var distance: int = floori(float(absi(delta.x) + absi(delta.y) + absi(delta.x + delta.y)) / 2.0)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_index = index
	return nearest_index


static func can_earn_trust(simulation: WorldSimulation, proximity: int = 1) -> bool:
	if simulation == null:
		return false
	var player := simulation.get_character(simulation.player_character_id)
	var unicorn := simulation.get_character("wild_unicorn")
	return player != null and unicorn != null and unicorn.alive and simulation.is_character_within_hex_range(player.id, unicorn.axial, proximity)


static func _hash_hex_01(hex: Vector2i) -> float:
	var value := sin(float(hex.x) * 127.1 + float(hex.y) * 311.7) * 43758.5453
	return value - floor(value)


static func _direction_label(delta: Vector2i) -> String:
	var x := 1.5 * float(delta.x)
	var y := sqrt(3.0) * float(delta.y) + (sqrt(3.0) / 2.0) * float(delta.x)
	var degrees := fposmod(rad_to_deg(atan2(y, x)) + 360.0, 360.0)
	var directions := ["east", "southeast", "south", "southwest", "west", "northwest", "north", "northeast"]
	return directions[posmod(roundi(degrees / 45.0), 8)]


static func _age_label(segment_index: int, current_waypoint_index: int) -> String:
	var behind := posmod(current_waypoint_index - segment_index, PATROL_WAYPOINTS.size())
	if behind <= 1:
		return "fresh — the trail is warm"
	if behind <= 3:
		return "a day or so old"
	return "old, gone cold"
