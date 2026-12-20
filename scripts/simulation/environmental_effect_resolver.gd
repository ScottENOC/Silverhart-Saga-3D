class_name EnvironmentalEffectResolver
extends RefCounted
## Deterministic, single-object environmental reactions.
## Callers supply a stable object ID; this resolver never scans world chunks.

const MAX_INTENSITY := 100


func resolve_object_effect(
	world_objects: CampaignWorldObjectState,
	location_id: String,
	object_id: String,
	intent: Dictionary
) -> Dictionary:
	if world_objects == null or location_id.strip_edges().is_empty() or object_id.strip_edges().is_empty():
		return {"ok": false, "reason": "invalid_object_reference"}
	var object_state := world_objects.get_object(location_id, object_id)
	if object_state.is_empty():
		return {"ok": false, "reason": "world_object_missing"}
	if bool(object_state.get("destroyed", false)):
		return {"ok": false, "reason": "world_object_destroyed"}
	var kind := String(intent.get("kind", "")).strip_edges().to_lower()
	var intensity := clampi(int(intent.get("intensity", 50)), 1, MAX_INTENSITY)
	var capabilities: Array = object_state.get("interaction_capabilities", [])
	var material_tags: Array = object_state.get("material_tags", [])
	var environmental: Dictionary = object_state.get("environmental_state", {})
	var patch: Dictionary = {}
	var outcome := "no_effect"

	match kind:
		"fire":
			if not _has_capability(capabilities, "heat") and not _has_capability(capabilities, "ignite"):
				return {"ok": true, "changed": false, "outcome": "unsupported"}
			if int(environmental.get("wetness", 0)) >= 80:
				return {"ok": true, "changed": false, "outcome": "too_wet_to_ignite"}
			patch["heat"] = maxi(int(environmental.get("heat", 0)), intensity)
			if _has_tag(material_tags, "combustible") and _has_capability(capabilities, "ignite"):
				patch["burning"] = true
				outcome = "ignited"
			else:
				outcome = "heated"
		"water":
			if not _has_capability(capabilities, "wet"):
				return {"ok": true, "changed": false, "outcome": "unsupported"}
			patch["wetness"] = mini(MAX_INTENSITY, int(environmental.get("wetness", 0)) + intensity)
			if bool(environmental.get("burning", false)):
				patch["burning"] = false
				outcome = "extinguished"
			else:
				outcome = "wetted"
		"freeze":
			if not _has_capability(capabilities, "freeze"):
				return {"ok": true, "changed": false, "outcome": "unsupported"}
			patch["frozen"] = true
			patch["burning"] = false
			outcome = "frozen"
		"extinguish":
			if not _has_capability(capabilities, "wet") and not _has_capability(capabilities, "extinguish"):
				return {"ok": true, "changed": false, "outcome": "unsupported"}
			patch["burning"] = false
			patch["wetness"] = mini(MAX_INTENSITY, int(environmental.get("wetness", 0)) + intensity / 2)
			outcome = "extinguished" if bool(environmental.get("burning", false)) else "already_extinguished"
		"illuminate":
			if not _has_capability(capabilities, "illuminate"):
				return {"ok": true, "changed": false, "outcome": "unsupported"}
			patch["illuminated"] = true
			outcome = "illuminated"
		"damage":
			if not _has_capability(capabilities, "damage"):
				return {"ok": true, "changed": false, "outcome": "unsupported"}
			var damage := clampi(int(intent.get("amount", intensity)), 1, MAX_INTENSITY)
			var damage_result := world_objects.damage_object(location_id, object_id, damage)
			if not bool(damage_result.get("ok", false)):
				return damage_result
			return {"ok": true, "changed": true, "outcome": "damaged", "damage": damage, "object_state": world_objects.get_object(location_id, object_id)}
		_:
			return {"ok": false, "reason": "unknown_environmental_effect", "kind": kind}

	if patch.is_empty():
		return {"ok": true, "changed": false, "outcome": outcome}
	if not world_objects.update_environmental_state(location_id, object_id, patch):
		return {"ok": false, "reason": "environmental_state_update_rejected"}
	return {
		"ok": true,
		"changed": true,
		"outcome": outcome,
		"patch": patch,
		"object_state": world_objects.get_object(location_id, object_id)
	}


func _has_capability(capabilities: Array, capability: String) -> bool:
	return capabilities.has(capability)


func _has_tag(tags: Array, tag: String) -> bool:
	return tags.has(tag)
