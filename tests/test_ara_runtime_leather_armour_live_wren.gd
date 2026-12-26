extends SceneTree

const SUPPORT = preload("res://tests/support/wren_body.gd")
const BUILDER = preload("res://scripts/garments/ara_runtime_leather_armour_builder.gd")
const ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var live: Dictionary = SUPPORT.create_live_wren(root)
	assert(live.get("ok", false), String(live.get("error", "live Wren setup failed")))
	var built: Dictionary = BUILDER.build(live.body, ACTOR._default_leather_appearance("leather_armor"))
	assert(built.get("ok", false), String(built.get("error", "Wren leather armour geometry failed")))
	var regions: Array[String] = []
	for part in built.get("parts", []):
		var region := String(part.get("region", ""))
		regions.append(region)
		if region.ends_with("_panel_left") or region.ends_with("_panel_right"):
			var mesh: Dictionary = part.get("mesh", {})
			var positions: PackedFloat32Array = mesh.get("positions", PackedFloat32Array())
			var skin_at: PackedFloat32Array = part.get("skin_at", PackedFloat32Array())
			assert(not positions.is_empty() and skin_at.size() == positions.size(), "Every articulated Wren armour panel must be valid and skinned.")
	for expected in ["front_panel_left", "front_panel_right", "side_panel_left", "side_panel_right", "rear_panel_left", "rear_panel_right"]:
		assert(regions.has(expected), "Wren is missing articulated armour panel: " + expected)
	assert(not regions.has("cuirass_skirt"), "Wren must not receive a continuous 360-degree armour skirt.")
	print("ARA_RUNTIME_WREN_ARTICULATED_LEATHER_PANELS_OK panels=6")
	quit(0)
