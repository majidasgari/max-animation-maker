extends SceneTree


func _fail(msg: String) -> void:
	push_error("FAIL: " + msg)
	quit(1)


func _init() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var core := StudioCore.new()
	var engine := CharacterEngine.new(core)
	var guard := MCPSecurityGuard.new()
	var registry := MCPToolRegistry.new(engine, guard)
	var resources := MCPResources.new(engine)

	# 1. Security guard checks
	if guard.validate_bind_host("0.0.0.0"):
		_fail("SecurityGuard allowed non-loopback 0.0.0.0")
		return
	if not guard.validate_bind_host("127.0.0.1"):
		_fail("SecurityGuard rejected 127.0.0.1")
		return
	if guard.is_tool_allowed("eval_gdscript") or guard.is_tool_allowed("shell_exec"):
		_fail("SecurityGuard allowed dangerous arbitrary execution tool")
		return

	guard.auth_token = "secret_test_token_123"
	if bool(guard.check_auth({"Authorization": "Bearer wrong"}).get("ok", true)):
		_fail("SecurityGuard accepted wrong Bearer token")
		return
	if not bool(guard.check_auth({"Authorization": "Bearer secret_test_token_123"}).get("ok", false)):
		_fail("SecurityGuard rejected valid Bearer token")
		return

	var sanitized := MCPSecurityGuard.sanitize_for_log({"api_key": "sk-1234567890", "model": "flash"})
	if str(sanitized.get("api_key", "")) != "[REDACTED]":
		_fail("sanitize_for_log did not redact api_key")
		return

	# 2. Tool calls & actionable error guidance
	var cat_res := registry.call_tool("list_character_catalog", {})
	if not bool(cat_res.get("ok", false)):
		_fail("list_character_catalog failed")
		return

	var bad_equip := registry.call_tool("create_or_update_character", {
		"equipment": {"hair": "nonexistent_hair_xyz"},
	})
	if bool(bad_equip.get("ok", true)) or (bad_equip.get("valid_values", []) as Array).is_empty():
		_fail("Expected invalid equipment to return ok=false with valid_values")
		return

	var upd_res := registry.call_tool("create_or_update_character", {
		"name": "MCP Detective",
		"morphology": {"gender": 0.95, "age": 0.72, "height": 0.85},
		"equipment": {"top": "Shirt-SuitTop", "hat": "Hat-fedora01"},
		"expression": "serious",
	})
	if not bool(upd_res.get("ok", false)):
		_fail("create_or_update_character failed: " + str(upd_res.get("error", "")))
		return
	if str(engine.active_recipe["name"]) != "MCP Detective":
		_fail("Character name did not update via MCP")
		return

	var prev_res := registry.call_tool("preview_character", {"animation": "wave", "expression": "happy"})
	if not bool(prev_res.get("ok", false)) or engine.active_animation != "wave":
		_fail("preview_character failed")
		return

	var undo_res := registry.call_tool("undo_last_action", {"direction": "undo"})
	if not bool(undo_res.get("ok", false)) or engine.active_animation != "idle":
		_fail("undo_last_action did not revert preview animation")
		return

	# 3. MCP Resources
	var res_read := resources.read_resource("studio://characters/library")
	if not bool(res_read.get("ok", false)):
		_fail("resources.read_resource failed for studio://characters/library")
		return

	# 4. Real TCP/HTTP server round-trip on 127.0.0.1
	guard.auth_token = ""
	var server := MCPHttpServer.new()
	root.add_child(server)
	server.configure(registry, resources, guard, 18799)
	var start_res := server.start_server()
	if not bool(start_res.get("ok", false)):
		server.queue_free()
		_fail("MCPHttpServer failed to start: " + str(start_res.get("error", "")))
		return

	var port := int(start_res["port"])
	var rpc_body := JSON.stringify({"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {}})
	var http := HTTPRequest.new()
	root.add_child(http)
	var url := "http://127.0.0.1:%d/mcp" % port
	var req_err := http.request(url, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, rpc_body)
	if req_err != OK:
		http.queue_free()
		server.stop_server()
		server.queue_free()
		_fail("HTTPRequest failed to start: %d" % req_err)
		return

	var resp: Array = await http.request_completed
	var result_code: int = int(resp[0])
	var http_code: int = int(resp[1])
	var resp_body: String = (resp[3] as PackedByteArray).get_string_from_utf8()
	http.queue_free()
	if http_code != 200 or not resp_body.contains("create_or_update_character"):
		server.stop_server()
		server.queue_free()
		_fail("HTTP POST /mcp tools/list failed (port=%d result=%d code=%d): %s" % [port, result_code, http_code, resp_body])
		return

	server.stop_server()
	server.queue_free()
	print("PASS: test_mcp_server")
	quit(0)
