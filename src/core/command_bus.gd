class_name CommandBus
extends RefCounted
## Central validated command dispatcher for all state mutations.

signal command_executed(command_name: String, source: String, result: Dictionary)
signal command_failed(command_name: String, source: String, error: String)
signal command_undone(command_name: String)
signal command_redone(command_name: String)

var _history: UndoRedoManager = UndoRedoManager.new()


func dispatch(cmd: StudioCommand) -> Dictionary:
	if cmd == null:
		var err := "Command cannot be null."
		command_failed.emit("", "unknown", err)
		return {"ok": false, "error": err, "data": {}}

	var validation := cmd.validate()
	if not bool(validation.get("ok", false)):
		var val_err := str(validation.get("error", "Validation failed."))
		command_failed.emit(cmd.command_name, cmd.source, val_err)
		return {
			"ok": false,
			"error": val_err,
			"valid_values": validation.get("valid_values", []),
			"data": {},
		}

	var result := cmd.execute()
	if bool(result.get("ok", false)):
		_history.push_executed(cmd)
		command_executed.emit(cmd.command_name, cmd.source, result)
	else:
		var exec_err := str(result.get("error", "Execution failed."))
		command_failed.emit(cmd.command_name, cmd.source, exec_err)
	return result


func undo() -> Dictionary:
	var result := _history.undo()
	if bool(result.get("ok", false)):
		command_undone.emit(str(result.get("command_name", "")))
	return result


func redo() -> Dictionary:
	var result := _history.redo()
	if bool(result.get("ok", false)):
		command_redone.emit(str(result.get("command_name", "")))
	return result


func get_history() -> UndoRedoManager:
	return _history
