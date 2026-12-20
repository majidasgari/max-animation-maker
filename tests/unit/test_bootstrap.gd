extends SceneTree


func _init() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var scene_res := load("res://src/ui/app_shell.tscn")
	if scene_res == null or not (scene_res is PackedScene):
		push_error("FAIL: res://src/ui/app_shell.tscn could not be loaded as PackedScene")
		quit(1)
		return

	var packed := scene_res as PackedScene
	var instance := packed.instantiate()
	if instance == null or not (instance is Control):
		if instance != null:
			instance.free()
		push_error("FAIL: AppShell instance is not a Control")
		quit(1)
		return

	instance.free()
	print("PASS: test_bootstrap")
	quit(0)
