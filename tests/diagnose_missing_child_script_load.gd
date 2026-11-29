extends SceneTree

func _initialize() -> void:
	var path := "res://scripts/simulation/missing_child_quest_content.gd"
	print("MISSING CHILD SCRIPT EXISTS: ", FileAccess.file_exists(path))
	var source := FileAccess.get_file_as_string(path)
	print("MISSING CHILD SCRIPT SOURCE LENGTH: ", source.length())
	var script := GDScript.new()
	script.source_code = source
	var reload_result := script.reload()
	print("MISSING CHILD SCRIPT RELOAD RESULT: ", reload_result)
	if reload_result != OK:
		quit(1)
		return
	quit(0)
