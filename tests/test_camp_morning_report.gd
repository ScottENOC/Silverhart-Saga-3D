extends SceneTree

const CAMP_LIFECYCLE_CONTROLLER = preload("res://scripts/world/camp_lifecycle_controller.gd")


func _initialize() -> void:
	var summary := {
		"hours": 8.0,
		"average_comfort": 54.0,
		"ambush_chance": 0.12,
		"characters": {
			"wren_talbot": {
				"comfort": 42.0,
				"warmth": 31.0,
				"fatigue_recovered": 14.7,
				"sleep_quality": 62.0,
				"shelter_type": "open_air",
				"sleeping_surface": "ground",
				"watch_hours": 4.0,
				"watch_duty_penalty": 6.0,
				"weather_comfort_penalty": 5.0,
				"weather_warmth_penalty": 3.0,
				"sleep_arrangement_penalty": 8.0,
				"nutrition": 35.0,
				"hydration": 35.0
			}
		},
		"overnight_guests": {
			"rowan_fletcher": {
				"comfort": 68.0,
				"warmth": 70.0,
				"fatigue_recovered": 12.0
			}
		}
	}
	var report := CAMP_LIFECYCLE_CONTROLLER.format_morning_report(summary, {
		"wren_talbot": {"display_name": "Wren Talbot"},
		"rowan_fletcher": {"name": "Rowan Fletcher"}
	})
	assert(report.contains("Rest: 8.0 hours"))
	assert(report.contains("Wren Talbot — comfort 42/100"))
	assert(report.contains("watch 4.0h"))
	assert(report.contains("wind/rain exposure"))
	assert(report.contains("insufficient food"))
	assert(report.contains("insufficient water"))
	assert(report.contains("pitch a tent or use indoor shelter"))
	assert(report.contains("rotate watch shifts"))
	assert(report.contains("prepare a meal"))
	assert(report.contains("fetch water"))
	assert(report.contains("OVERNIGHT GUESTS"))
	assert(report.contains("Rowan Fletcher — comfort 68/100"))
	print("Camp morning comfort report tests passed.")
	quit()
