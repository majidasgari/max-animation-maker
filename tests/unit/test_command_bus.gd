extends SceneTree


class SetValueCommand extends StudioCommand:
	var target_ref: Dictionary
	var key: String
	var new_val: Variant
	var old_val: Variant
	var should_validate: bool = true

	func _init(p_ref: Dictionary, p_key: String, p_new_val: Variant, p_valid: bool = true) -> void:
		command_name = "set_%s" % p_key
		source = "unit_test"
		target_ref = p_ref
		key = p_key
		new_val = p_new_val
		should_validate = p_valid

	func validate() -> Dictionary:
		if not should_validate:
			return {"ok": false, "error": "Invalid test value", "valid_values": [0.0, 1.0]}
		return {"ok": true, "error": "", "valid_values": []}

	func execute() -> Dictionary:
		old_val = target_ref.get(key, null)
		target_ref[key] = new_val
		return {"ok": true, "error": "", "data": {"value": new_val}}

	func undo() -> Dictionary:
		target_ref[key] = old_val
		return {"ok": true, "error": ""}


func _fail(msg: String) -> void:
	push_error("FAIL: " + msg)
	quit(1)


func _init() -> void:
	var bus := CommandBus.new()
	var state := {"height": 0.5}
	var executed_events: Array[String] = []
	var failed_events: Array[String] = []

	bus.command_executed.connect(func(cname: String, _src: String, _res: Dictionary) -> void:
		executed_events.append(cname)
	)
	bus.command_failed.connect(func(cname: String, _src: String, _err: String) -> void:
		failed_events.append(cname)
	)

	# 1. Valid command dispatch
	var cmd1 := SetValueCommand.new(state, "height", 0.8)
	var res1 := bus.dispatch(cmd1)
	if not bool(res1.get("ok", false)) or not is_equal_approx(float(state["height"]), 0.8):
		_fail("Valid command did not update state")
		return
	if bus.get_history().undo_count() != 1 or executed_events.size() != 1:
		_fail("History or signal count mismatch after dispatch")
		return

	# 2. Invalid command dispatch should fail and NOT pollute undo stack
	var invalid_cmd := SetValueCommand.new(state, "height", 99.0, false)
	var res_bad := bus.dispatch(invalid_cmd)
	if bool(res_bad.get("ok", true)) or failed_events.size() != 1:
		_fail("Invalid command should fail and emit command_failed")
		return
	if bus.get_history().undo_count() != 1 or not is_equal_approx(float(state["height"]), 0.8):
		_fail("Invalid command modified history or state")
		return

	# 3. Undo & Redo
	var undo_res := bus.undo()
	if not bool(undo_res.get("ok", false)) or not is_equal_approx(float(state["height"]), 0.5):
		_fail("Undo did not restore previous value")
		return
	if not bus.get_history().can_redo():
		_fail("Redo should be available after undo")
		return

	var redo_res := bus.redo()
	if not bool(redo_res.get("ok", false)) or not is_equal_approx(float(state["height"]), 0.8):
		_fail("Redo did not reapply value")
		return

	# 4. New dispatch after undo clears redo stack
	bus.undo()
	bus.dispatch(SetValueCommand.new(state, "height", 0.3))
	if bus.get_history().can_redo():
		_fail("Dispatching new command after undo should clear redo stack")
		return

	# 5. History trimming
	bus.get_history().clear()
	bus.get_history().max_history = 3
	for i in range(5):
		bus.dispatch(SetValueCommand.new(state, "height", float(i) * 0.1))
	if bus.get_history().undo_count() != 3:
		_fail("Undo history did not trim to max_history=3")
		return

	print("PASS: test_command_bus")
	quit(0)
