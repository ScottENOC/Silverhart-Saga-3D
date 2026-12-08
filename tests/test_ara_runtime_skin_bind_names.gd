extends SceneTree
## Exercises named Skin binds against Wren's shipped imported GLB, not a synthetic indexed skin.

const WREN_SCENE := "res://art/characters/companions/wren.glb"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load(WREN_SCENE) as PackedScene
	if packed == null:
		printerr("WREN_SKIN_BIND_FAILED: could not load ", WREN_SCENE)
		quit(1)
		return
	var wearer := packed.instantiate() as Node3D
	if wearer == null:
		printerr("WREN_SKIN_BIND_FAILED: imported Wren scene is not a Node3D")
		quit(1)
		return
	root.add_child(wearer)
	var extracted: Dictionary = AraRuntimeGarmentSurfaceExtractor.new().extract(wearer, "female")
	if extracted.has("error"):
		printerr("WREN_SKIN_BIND_FAILED: extraction: ", extracted.error)
		quit(1)
		return
	var assembled: Dictionary = AraRuntimeBodySurfaceAssembler.assemble(extracted)
	if not assembled.get("ok", false):
		printerr("WREN_SKIN_BIND_FAILED: assembly: ", assembled.get("error", "unknown"))
		quit(1)
		return
	print("WREN_SKIN_BIND_OK vertices=", assembled.surface.coords.size() / 3)
	quit(0)
