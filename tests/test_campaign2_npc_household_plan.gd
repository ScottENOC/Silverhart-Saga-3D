extends SceneTree

const PLAN_PATH := "res://data/campaign/campaign2_npc_household_plan.json"
const VALID_BED_TYPES := ["single", "double", "bunk"]

func _initialize() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLAN_PATH))
	var failures: Array[String] = []
	if not parsed is Dictionary:
		push_error("NPC household plan must parse as a JSON object.")
		quit(1)
		return
	if int(parsed.get("schema_version", 0)) != 1:
		failures.append("Unsupported household plan schema.")
	if String(parsed.get("status", "")) != "proposed_not_runtime":
		failures.append("Plan must remain explicitly non-runtime until building/interior integration is complete.")
	var seen_settlements: Dictionary = {}
	var seen_accommodations: Dictionary = {}
	var seen_occupants: Dictionary = {}
	for settlement in parsed.get("settlements", []):
		if not settlement is Dictionary:
			failures.append("Settlement entry must be an object.")
			continue
		var settlement_id := String(settlement.get("id", ""))
		if settlement_id.is_empty() or seen_settlements.has(settlement_id):
			failures.append("Settlement ID is empty or duplicated: " + settlement_id)
		seen_settlements[settlement_id] = true
		for accommodation in settlement.get("accommodations", []):
			if not accommodation is Dictionary:
				failures.append("%s contains a non-object accommodation." % settlement_id)
				continue
			var accommodation_id := String(accommodation.get("id", ""))
			if accommodation_id.is_empty() or seen_accommodations.has(accommodation_id):
				failures.append("Accommodation ID is empty or duplicated: " + accommodation_id)
			seen_accommodations[accommodation_id] = true
			var occupants: Array = accommodation.get("occupants", [])
			if occupants.is_empty():
				failures.append("%s has no occupants." % accommodation_id)
			for occupant_value in occupants:
				var occupant_id := String(occupant_value)
				if occupant_id.is_empty() or seen_occupants.has(occupant_id):
					failures.append("Occupant ID is empty or assigned more than once: " + occupant_id)
				seen_occupants[occupant_id] = accommodation_id
			var status := String(accommodation.get("status", ""))
			var building_id := String(accommodation.get("building_id", ""))
			var kind := String(accommodation.get("kind", ""))
			if status == "unknown":
				if not building_id.is_empty() or accommodation.get("sleeping_capacity") != null or not accommodation.get("beds", []).is_empty():
					failures.append("%s must not invent a building or bed allocation while unknown." % accommodation_id)
				continue
			if building_id.is_empty():
				failures.append("%s requires a stable building ID." % accommodation_id)
			var bed_capacity := 0
			for bed in accommodation.get("beds", []):
				if not bed is Dictionary or String(bed.get("type", "")) not in VALID_BED_TYPES or int(bed.get("count", 0)) <= 0:
					failures.append("%s has an invalid bed definition." % accommodation_id)
					continue
				var capacity_per_bed := 1 if String(bed.type) == "single" else 2
				bed_capacity += capacity_per_bed * int(bed.count)
			if int(accommodation.get("sleeping_capacity", -1)) != bed_capacity:
				failures.append("%s sleeping capacity must equal its bed capacity." % accommodation_id)
			if occupants.size() > bed_capacity:
				failures.append("%s has more occupants than beds." % accommodation_id)
			if kind == "shared_household" and occupants.size() < 2:
				failures.append("%s is a single-person house; consolidate it or explain the exception." % accommodation_id)
			if kind in ["shared_household", "shared_lodging", "communal_lodging"] and String(accommodation.get("relationship", "")).is_empty():
				failures.append("%s must state whether occupants are family, housemates or unknown." % accommodation_id)
	if failures.is_empty():
		print("Campaign 2 NPC household plan validation passed.")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
