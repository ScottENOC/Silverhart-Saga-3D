extends SceneTree

const RUNTIME_HOST = preload("res://scripts/world/campaign2_regional_world_runtime_host.gd")
const TERRAIN_DATA = preload("res://scripts/world/campaign2_world_terrain_data.gd")


var _failures := 0


func _initialize() -> void:
	_test_runtime_stream_shares_the_campaign_simulation()
	if _failures > 0:
		push_error("%d regional runtime host assertion(s) failed." % _failures)
		quit(1)
		return
	print("Campaign 2 regional runtime host tests passed.")
	quit(0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _test_runtime_stream_shares_the_campaign_simulation() -> void:
	var simulation := WorldSimulation.new()
	simulation.player_character_id = "player"
	simulation.register_character(CharacterState.new("player", "Player", Vector2i(8, 24)))
	var terrain := TERRAIN_DATA.new()
	var host := RUNTIME_HOST.new()
	root.add_child(host)
	var configured: Dictionary = host.configure(simulation, terrain, "player")
	_check(bool(configured.get("ok", false)), "The regional host should configure against the live campaign simulation.")
	_check(host.ecology_simulation == simulation, "Regional NPCs and terrain must use the authoritative campaign simulation.")
	_check(simulation.world_cell_loader.terrain_data == terrain, "The campaign cell loader and presentation stream must share one terrain provider.")
	_check(host.is_initial_chunk_preloaded(Vector2i(0, 0)), "The authored Hollowmere start chunk must remain owned by its existing scene.")
	_check(host.is_initial_chunk_preloaded(Vector2i(4, -4)), "The full preloaded 9x9 start area must be protected from duplicate terrain.")
	_check(not host.is_initial_chunk_preloaded(Vector2i(5, 0)), "Chunks beyond the opening area must be streamed.")
	var settlement_ids: Array[String] = []
	for settlement in host.settlement_builder.settlements:
		settlement_ids.append(String(settlement.get("id", "")))
	_check(settlement_ids.has("millbrook"), "Millbrook and Quartermaster Rurik Voss must be available to the runtime stream.")
	_check(settlement_ids.has("northwatch_keep_site"), "Northwatch and Commander Ysolde Hart must be available to the runtime stream.")
	_check(settlement_ids.has("skarn_tooth_camp"), "The Skarn-tooth camp must be part of the same continuous world stream.")
	host.set_process(false)
	var preloaded_root := host._build_chunk(Vector2i.ZERO)
	_check(preloaded_root.name == "PreloadedGameplayChunk_0_0", "The opening authored chunk must not receive a duplicate regional terrain mesh.")
	_check(preloaded_root.get_child_count() == 0, "The opening authored chunk placeholder must remain presentation-empty.")
	host.free()
	simulation.free()
