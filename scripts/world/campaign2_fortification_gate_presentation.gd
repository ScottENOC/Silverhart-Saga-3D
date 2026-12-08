class_name Campaign2FortificationGatePresentation
extends RefCounted
## Instantiates interactive gate/lever assemblies in the chunk that owns each
## authored gate. The gate service registers authoritative simulation state.

const SERVICE = preload("res://scripts/world/campaign2_fortification_gate_service.gd")
const GATE_SCRIPT = preload("res://scripts/world/campaign2_fortification_gate.gd")

static func present_chunk(
	parent: Node3D,
	terrain_data: Campaign2WorldTerrainData,
	simulation: WorldSimulation,
	chunk_min: Vector2i,
	chunk_size: int,
	hex_radius: float
) -> Dictionary:
	if parent == null or terrain_data == null or simulation == null or chunk_size <= 0:
		return {"ok": false, "reason": "invalid_fortification_presentation_arguments"}
	var presented: Array[String] = []
	var skipped: Array[Dictionary] = []
	for gate in SERVICE.definitions():
		var gate_hex: Vector2i = gate.hex
		if not _contains(gate_hex, chunk_min, chunk_size):
			continue
		var registered: Dictionary = SERVICE.register_gate(simulation, String(gate.id))
		if not bool(registered.get("ok", false)):
			skipped.append({"gate_id": gate.id, "reason": registered.get("reason", "")})
			continue
		var controller := GATE_SCRIPT.new() as Campaign2FortificationGate
		parent.add_child(controller)
		controller.configure(simulation, gate, hex_radius, terrain_data)
		presented.append(String(gate.id))
	return {"ok": skipped.is_empty(), "presented": presented, "skipped": skipped}

static func _contains(hex: Vector2i, chunk_min: Vector2i, chunk_size: int) -> bool:
	return hex.x >= chunk_min.x and hex.x < chunk_min.x + chunk_size and hex.y >= chunk_min.y and hex.y < chunk_min.y + chunk_size
