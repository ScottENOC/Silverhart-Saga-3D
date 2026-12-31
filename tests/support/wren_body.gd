class_name WrenBodyTestSupport
extends RefCounted
## Loads the shipped Wren GLB and creates the same live-body surface used at runtime.

const WREN_SCENE := "res://art/characters/companions/wren.glb"
const EXTRACTOR := preload("res://scripts/garments/ara_runtime_garment_surface_extractor.gd")
const ASSEMBLER := preload("res://scripts/garments/ara_runtime_body_surface_assembler.gd")
const BODY := preload("res://scripts/garments/ara_runtime_body.gd")


static func create_live_wren(parent: Node) -> Dictionary:
	var packed := load(WREN_SCENE) as PackedScene
	if packed == null:
		return _failure("Could not load the shipped Wren GLB: " + WREN_SCENE)
	var wearer := packed.instantiate() as Node3D
	if wearer == null:
		return _failure("The shipped Wren GLB did not instantiate as a Node3D.")
	parent.add_child(wearer)
	var extracted: Dictionary = EXTRACTOR.new().extract(wearer, "female")
	if extracted.has("error"):
		wearer.queue_free()
		return _failure("Wren surface extraction failed: " + String(extracted.error))
	var assembled: Dictionary = ASSEMBLER.assemble(extracted)
	if not assembled.get("ok", false):
		wearer.queue_free()
		return _failure("Wren body surface assembly failed: " + String(assembled.get("error", "unknown error")))
	var created: Dictionary = BODY.create(assembled.surface)
	if not created.get("ok", false):
		wearer.queue_free()
		return _failure("Wren Ara body model failed: " + String(created.get("error", "unknown error")))
	return {
		"ok": true,
		"wearer": wearer,
		"body": created.body,
		"surface": assembled.surface,
		"extracted": extracted,
		"anatomy_vertex_count": assembled.get("anatomy_vertex_count", 0)
	}


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
