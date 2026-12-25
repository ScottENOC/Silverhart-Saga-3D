extends SceneTree

const SUPPORT = preload("res://tests/support/wren_body.gd")
const BUILDER = preload("res://scripts/garments/ara_runtime_leather_armour_builder.gd")
const ACTOR = preload("res://scripts/presentation/ara_character_actor.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var live: Dictionary = SUPPORT.create_live_wren(root)
	assert(live.get("ok", false), String(live.get("error", "live Wren setup failed")))
	var appearance: Dictionary = ACTOR._default_leather_appearance("leather_armor")
	var built: Dictionary = BUILDER.build(live.body, appearance)
	assert(built.get("ok", false), String(built.get("error", "Wren leather armour geometry failed")))
	var diagnostics: Dictionary = built.get("diagnostics", {})
	assert(bool(diagnostics.get("continuous_skirt", false)), "Wren's cuirass must generate its continuous skirt extension.")
	var skirt_diagnostics: Dictionary = diagnostics.get("skirt", {})
	assert(float(skirt_diagnostics.get("length_cm", 0.0)) >= 30.0, "The leather skirt must extend beyond a short hip panel.")
	assert(int(skirt_diagnostics.get("rows", 0)) > 2, "The cuirass skirt must be a full loft, not a single flat panel.")
	assert(float(skirt_diagnostics.get("hip_width_dm", 0.0)) > 0.0, "The skirt must use Wren's actual hip landmarks.")

	var skirt_parts: Array[Dictionary] = []
	for part in built.get("parts", []):
		if String(part.get("region", "")) == "cuirass_skirt":
			skirt_parts.append(part)
	assert(skirt_parts.size() == 1, "The cuirass must have exactly one full-circumference skirt extension.")
	var skirt_mesh: Dictionary = skirt_parts[0].get("mesh", {})
	var positions: PackedFloat32Array = skirt_mesh.get("positions", PackedFloat32Array())
	var skin_at: PackedFloat32Array = skirt_parts[0].get("skin_at", PackedFloat32Array())
	assert(not positions.is_empty() and positions.size() % 3 == 0, "The continuous skirt must contain valid fitted geometry.")
	assert(skin_at.size() == positions.size(), "Every skirt vertex must retain a matching wearer-skin lookup position.")
	print("ARA_RUNTIME_WREN_CONTINUOUS_LEATHER_SKIRT_OK vertices=", positions.size() / 3, " length_cm=", skirt_diagnostics.get("length_cm", 0.0))
	quit(0)
