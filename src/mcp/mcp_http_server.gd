class_name MCPHttpServer
extends Node
## Local Streamable HTTP MCP Server bound strictly to 127.0.0.1.

signal server_started(host: String, port: int)
signal server_error(message: String)
signal request_handled(method: String, ok: bool)

const MAX_HEADER_BYTES := 16 * 1024
const MAX_REQUEST_BODY_BYTES := 1024 * 1024
const MAX_ACTIVE_PEERS := 64

var bind_host: String = "127.0.0.1"
var bind_port: int = 18765
var security_guard: MCPSecurityGuard = MCPSecurityGuard.new()
var tool_registry: MCPToolRegistry
var resources: MCPResources

var _tcp: TCPServer = TCPServer.new()
var _is_running: bool = false
var _active_peers: Array[Dictionary] = []
var _closing_peers: Array[Dictionary] = []


func configure(p_registry: MCPToolRegistry, p_resources: MCPResources, p_guard: MCPSecurityGuard = null, p_port: int = 18765) -> void:
	tool_registry = p_registry
	resources = p_resources
	if p_guard != null:
		security_guard = p_guard
	bind_port = p_port


func start_server() -> Dictionary:
	if not security_guard.validate_bind_host(bind_host):
		var err_msg := "Refusing to bind MCP server to non-loopback host '%s'." % bind_host
		server_error.emit(err_msg)
		return {"ok": false, "error": err_msg}

	stop_server()
	for offset in range(10):
		var try_port := bind_port + offset
		var err := _tcp.listen(try_port, bind_host)
		if err == OK:
			bind_port = try_port
			_is_running = true
			server_started.emit(bind_host, bind_port)
			return {"ok": true, "host": bind_host, "port": bind_port}

	var fail_msg := "Failed to bind MCP server on %s:%d..%d" % [bind_host, bind_port, bind_port + 9]
	server_error.emit(fail_msg)
	return {"ok": false, "error": fail_msg}


func stop_server() -> void:
	for entry in _active_peers:
		(entry["peer"] as StreamPeerTCP).disconnect_from_host()
	_active_peers.clear()
	for entry in _closing_peers:
		var p: StreamPeerTCP = entry["peer"]
		p.disconnect_from_host()
	_closing_peers.clear()
	if _is_running:
		_tcp.stop()
		_is_running = false


func is_running() -> bool:
	return _is_running


func _process(_delta: float) -> void:
	poll_once()


func poll_once() -> void:
	var now := Time.get_ticks_msec()
	var ci := _closing_peers.size() - 1
	while ci >= 0:
		var centry: Dictionary = _closing_peers[ci]
		var cp: StreamPeerTCP = centry["peer"]
		cp.poll()
		if now >= int(centry["close_at"]) or cp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			cp.disconnect_from_host()
			_closing_peers.remove_at(ci)
		ci -= 1

	if not _is_running:
		return
	while _tcp.is_connection_available():
		var peer := _tcp.take_connection()
		if peer != null:
			if _active_peers.size() >= MAX_ACTIVE_PEERS:
				peer.disconnect_from_host()
			else:
				_active_peers.append({
					"peer": peer,
					"buf": PackedByteArray(),
					"deadline": now + 3000,
				})

	var ai := _active_peers.size() - 1
	while ai >= 0:
		var aentry: Dictionary = _active_peers[ai]
		var ap: StreamPeerTCP = aentry["peer"]
		ap.poll()
		var avail := ap.get_available_bytes()
		if avail > 0:
			var chunk := ap.get_data(avail)
			if chunk[0] == OK:
				var buf: PackedByteArray = aentry["buf"]
				buf.append_array(chunk[1])
				aentry["buf"] = buf
				if buf.size() > MAX_HEADER_BYTES + MAX_REQUEST_BODY_BYTES:
					_active_peers.remove_at(ai)
					_send_http_json(ap, 413, {"error": "Request exceeds the maximum allowed size."})
					_queue_close(ap)
					ai -= 1
					continue

		var parsed_req := _try_parse_http_request(aentry["buf"] as PackedByteArray)
		var st := ap.get_status()
		if bool(parsed_req.get("complete", false)):
			_active_peers.remove_at(ai)
			_handle_parsed_request(ap, parsed_req)
		elif now >= int(aentry["deadline"]) or st == StreamPeerTCP.STATUS_NONE or st == StreamPeerTCP.STATUS_ERROR:
			_active_peers.remove_at(ai)
			_send_http_json(ap, 400, {"error": "Incomplete HTTP headers"})
			_queue_close(ap)
		ai -= 1


func _queue_close(peer: StreamPeerTCP) -> void:
	_closing_peers.append({"peer": peer, "close_at": Time.get_ticks_msec() + 80})


func _handle_parsed_request(peer: StreamPeerTCP, req: Dictionary) -> void:
	if not bool(req.get("ok", false)):
		_send_http_json(peer, int(req.get("status", 400)), {"error": str(req.get("error", "Bad request"))})
		_queue_close(peer)
		return

	var method := str(req["method"])
	var path := str(req["path"])
	var headers: Dictionary = req["headers"]
	var body_str := str(req["body"])

	if method == "GET" and path == "/health":
		_send_http_json(peer, 200, {
			"ok": true,
			"service": "max-animation-maker-mcp",
			"host": bind_host,
			"port": bind_port,
		})
		_queue_close(peer)
		return

	if path != "/mcp":
		_send_http_json(peer, 404, {"error": "Not found"})
		_queue_close(peer)
		return

	if method != "POST":
		_send_http_json(peer, 405, {"error": "Method not allowed. Use POST /mcp."})
		_queue_close(peer)
		return

	var auth_res := security_guard.check_auth(headers)
	if not bool(auth_res.get("ok", false)):
		_send_http_json(peer, 401, {"error": str(auth_res.get("error", "Unauthorized"))})
		_queue_close(peer)
		return

	var rate_res := security_guard.check_rate_limit()
	if not bool(rate_res.get("ok", false)):
		_send_http_json(peer, 429, {"error": str(rate_res.get("error", "Rate limited"))})
		_queue_close(peer)
		return

	var parsed = JSON.parse_string(body_str)
	if not (parsed is Dictionary):
		_send_http_json(peer, 400, _rpc_error(null, -32700, "Parse error: invalid JSON"))
		_queue_close(peer)
		return

	var rpc_resp := _handle_json_rpc(parsed as Dictionary)
	_send_http_json(peer, 200, rpc_resp)
	_queue_close(peer)


func _handle_json_rpc(rpc: Dictionary) -> Dictionary:
	var rpc_id = rpc.get("id", null)
	var method := str(rpc.get("method", ""))
	var params: Dictionary = rpc.get("params", {}) if rpc.get("params", {}) is Dictionary else {}

	match method:
		"initialize":
			request_handled.emit(method, true)
			return _rpc_ok(rpc_id, {
				"protocolVersion": "2024-11-05",
				"capabilities": {
					"tools": {"listChanged": false},
					"resources": {"subscribe": false, "listChanged": false},
				},
				"serverInfo": {
					"name": "max-animation-maker",
					"version": "0.1.0",
				},
			})
		"notifications/initialized":
			request_handled.emit(method, true)
			return _rpc_ok(rpc_id, {})
		"ping":
			request_handled.emit(method, true)
			return _rpc_ok(rpc_id, {})
		"tools/list":
			var tools := tool_registry.get_all_mcp_tools() if tool_registry != null else []
			request_handled.emit(method, true)
			return _rpc_ok(rpc_id, {"tools": tools})
		"tools/call":
			var tname := str(params.get("name", ""))
			var targs: Dictionary = params.get("arguments", {}) if params.get("arguments", {}) is Dictionary else {}
			var res := tool_registry.call_tool(tname, targs, "mcp") if tool_registry != null else {"ok": false, "error": "Registry unavailable"}
			var is_ok := bool(res.get("ok", false))
			request_handled.emit("tools/call:" + tname, is_ok)
			return _rpc_ok(rpc_id, {
				"isError": not is_ok,
				"content": [{
					"type": "text",
					"text": JSON.stringify(res),
				}],
			})
		"resources/list":
			var res_list := resources.list_resources() if resources != null else []
			request_handled.emit(method, true)
			return _rpc_ok(rpc_id, {"resources": res_list})
		"resources/read":
			var uri := str(params.get("uri", ""))
			var read_res := resources.read_resource(uri) if resources != null else {"ok": false, "error": "Resources unavailable"}
			if not bool(read_res.get("ok", false)):
				request_handled.emit(method, false)
				return _rpc_error(rpc_id, -32602, str(read_res.get("error", "Resource not found")))
			request_handled.emit(method, true)
			return _rpc_ok(rpc_id, {"contents": read_res["contents"]})
		_:
			request_handled.emit(method, false)
			return _rpc_error(rpc_id, -32601, "Method not found: %s" % method)


func _rpc_ok(rpc_id: Variant, result: Dictionary) -> Dictionary:
	return {"jsonrpc": "2.0", "id": rpc_id, "result": result}


func _rpc_error(rpc_id: Variant, code: int, message: String) -> Dictionary:
	return {"jsonrpc": "2.0", "id": rpc_id, "error": {"code": code, "message": message}}


func _try_parse_http_request(raw_bytes: PackedByteArray) -> Dictionary:
	if raw_bytes.size() > MAX_HEADER_BYTES + MAX_REQUEST_BODY_BYTES:
		return {"complete": true, "ok": false, "status": 413, "error": "Request exceeds the maximum allowed size."}
	var full_text := raw_bytes.get_string_from_utf8()
	var header_end := full_text.find("\r\n\r\n")
	if header_end < 0:
		if raw_bytes.size() > MAX_HEADER_BYTES:
			return {"complete": true, "ok": false, "status": 431, "error": "HTTP headers exceed the maximum allowed size."}
		return {"complete": false}
	if header_end > MAX_HEADER_BYTES:
		return {"complete": true, "ok": false, "status": 431, "error": "HTTP headers exceed the maximum allowed size."}

	var hdr_block := full_text.substr(0, header_end)
	var header_lines := hdr_block.split("\r\n")
	if header_lines.is_empty():
		return {"complete": true, "ok": false, "status": 400, "error": "Empty HTTP request"}
	var req_parts := header_lines[0].split(" ")
	if req_parts.size() < 2:
		return {"complete": true, "ok": false, "status": 400, "error": "Malformed request line"}

	var content_length := -1
	var headers: Dictionary = {}
	for i in range(1, header_lines.size()):
		var line: String = header_lines[i]
		var colon := line.find(":")
		if colon <= 0:
			continue
		var hk := line.substr(0, colon).strip_edges()
		var hv := line.substr(colon + 1).strip_edges()
		var low_key := hk.to_lower()
		if low_key == "transfer-encoding":
			return {"complete": true, "ok": false, "status": 400, "error": "Chunked transfer encoding is not supported."}
		if low_key == "content-length":
			if content_length >= 0:
				return {"complete": true, "ok": false, "status": 400, "error": "Duplicate Content-Length header."}
			if not hv.is_valid_int() or int(hv) < 0:
				return {"complete": true, "ok": false, "status": 400, "error": "Invalid Content-Length header."}
			content_length = int(hv)
			if content_length > MAX_REQUEST_BODY_BYTES:
				return {"complete": true, "ok": false, "status": 413, "error": "Request body exceeds the maximum allowed size."}
		headers[hk] = hv

	if content_length < 0:
		content_length = 0
	var body_start := header_end + 4
	if raw_bytes.size() < body_start + content_length:
		return {"complete": false}

	var body_bytes := raw_bytes.slice(body_start, body_start + content_length)
	return {
		"complete": true,
		"ok": true,
		"method": req_parts[0].to_upper(),
		"path": req_parts[1].split("?")[0],
		"headers": headers,
		"body": body_bytes.get_string_from_utf8(),
	}

func _send_http_json(peer: StreamPeerTCP, status_code: int, payload: Dictionary) -> void:
	var body := JSON.stringify(payload).to_utf8_buffer()
	var reason := "OK"
	match status_code:
		400: reason = "Bad Request"
		401: reason = "Unauthorized"
		404: reason = "Not Found"
		405: reason = "Method Not Allowed"
		413: reason = "Payload Too Large"
		429: reason = "Too Many Requests"
		431: reason = "Request Header Fields Too Large"
	var hdr := (
		"HTTP/1.1 %d %s\r\n" % [status_code, reason]
		+ "Content-Type: application/json\r\n"
		+ "Content-Length: %d\r\n" % body.size()
		+ "Connection: close\r\n\r\n"
	).to_utf8_buffer()
	peer.set_no_delay(true)
	peer.put_data(hdr)
	peer.put_data(body)
	peer.poll()
	OS.delay_msec(15)
