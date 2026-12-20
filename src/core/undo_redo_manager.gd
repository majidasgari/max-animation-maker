class_name UndoRedoManager
extends RefCounted
## Unified Undo/Redo history stack shared by UI and MCP commands.

signal history_changed(can_undo: bool, can_redo: bool, undo_count: int, redo_count: int)

var max_history: int = 100
var _undo_stack: Array[StudioCommand] = []
var _redo_stack: Array[StudioCommand] = []


func push_executed(cmd: StudioCommand) -> void:
	if cmd == null:
		return
	_undo_stack.append(cmd)
	_redo_stack.clear()
	while _undo_stack.size() > max_history:
		_undo_stack.remove_at(0)
	_emit_changed()


func undo() -> Dictionary:
	if _undo_stack.is_empty():
		return {"ok": false, "error": "Nothing to undo.", "command_name": ""}
	var cmd: StudioCommand = _undo_stack.pop_back()
	var res: Dictionary = cmd.undo()
	if bool(res.get("ok", false)):
		_redo_stack.append(cmd)
		_emit_changed()
		res["command_name"] = cmd.command_name
		return res
	# Restore command on stack if undo itself failed.
	_undo_stack.append(cmd)
	res["command_name"] = cmd.command_name
	return res


func redo() -> Dictionary:
	if _redo_stack.is_empty():
		return {"ok": false, "error": "Nothing to redo.", "command_name": ""}
	var cmd: StudioCommand = _redo_stack.pop_back()
	var res: Dictionary = cmd.execute()
	if bool(res.get("ok", false)):
		_undo_stack.append(cmd)
		_emit_changed()
		res["command_name"] = cmd.command_name
		return res
	_redo_stack.append(cmd)
	res["command_name"] = cmd.command_name
	return res


func can_undo() -> bool:
	return not _undo_stack.is_empty()


func can_redo() -> bool:
	return not _redo_stack.is_empty()


func undo_count() -> int:
	return _undo_stack.size()


func redo_count() -> int:
	return _redo_stack.size()


func clear() -> void:
	_undo_stack.clear()
	_redo_stack.clear()
	_emit_changed()


func get_undo_summary() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cmd in _undo_stack:
		out.append(cmd.to_dict())
	return out


func get_redo_summary() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cmd in _redo_stack:
		out.append(cmd.to_dict())
	return out


func _emit_changed() -> void:
	history_changed.emit(can_undo(), can_redo(), _undo_stack.size(), _redo_stack.size())
