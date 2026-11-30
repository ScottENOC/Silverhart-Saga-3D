extends SceneTree

func _initialize() -> void:
	var content_script: Script = load("res://scripts/simulation/missing_child_quest_content.gd")
	if content_script == null:
		push_error("Missing Boy content script did not compile.")
		quit(1)
		return
	print("Missing Boy content script loaded: ", content_script.resource_path)
	quit(0)
