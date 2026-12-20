class_name StudioCore
extends RefCounted
## Central studio state container wiring CommandBus and ProjectSerializer.

var command_bus: CommandBus = CommandBus.new()
var serializer: ProjectSerializer = ProjectSerializer.new()
var project_state: Dictionary = {}


func _init() -> void:
	project_state = serializer.create_default_project()


func new_project(project_name: String = "Untitled Studio Project") -> void:
	command_bus.get_history().clear()
	project_state = serializer.create_default_project(project_name)
