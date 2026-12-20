class_name StudioCommand
extends RefCounted
## Base command for deterministic Core-First execution and Undo/Redo.

var command_name: String = "unnamed_command"
var source: String = "ui"
var metadata: Dictionary = {}


func validate() -> Dictionary:
	return {
		"ok": true,
		"error": "",
		"valid_values": [],
	}


func execute() -> Dictionary:
	return {
		"ok": false,
		"error": "StudioCommand.execute() must be overridden.",
		"data": {},
	}


func undo() -> Dictionary:
	return {
		"ok": false,
		"error": "StudioCommand.undo() must be overridden.",
	}


func to_dict() -> Dictionary:
	return {
		"command_name": command_name,
		"source": source,
		"metadata": metadata.duplicate(true),
	}
