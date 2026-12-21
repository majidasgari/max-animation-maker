class_name MCPSecurityGuard
extends RefCounted
## Enforces 127.0.0.1 binding, optional Bearer auth, rate limits, and tool allowlists.

const ALLOWED_BIND_HOST := "127.0.0.1"
const ALLOWED_TOOLS := [
	"list_character_catalog",
	"create_or_update_character",
	"preview_character",
	"save_character",
	"undo_last_action",
	"list_locations_and_actions",
	"setup_scene",
	"add_or_update_beat",
	"set_camera_shot",
	"add_dialogue",
	"reorder_or_delete_beat",
	"render_video",
	"build_room_layout",
	"search_and_place_prop",
]

var auth_token: String = ""
var max_requests_per_minute: int = 60
var _request_timestamps_ms: Array[int] = []


func validate_bind_host(host: String) -> bool:
	return host.strip_edges() == ALLOWED_BIND_HOST


func check_auth(headers: Dictionary) -> Dictionary:
	if auth_token.strip_edges().is_empty():
		return {"ok": true, "error": ""}
	var auth_val := ""
	for k in headers.keys():
		if str(k).to_lower() == "authorization":
			auth_val = str(headers[k]).strip_edges()
			break
	if not auth_val.begins_with("Bearer "):
		return {"ok": false, "error": "Missing or invalid Authorization Bearer token."}
	var provided := auth_val.substr(7).strip_edges()
	if provided != auth_token.strip_edges():
		return {"ok": false, "error": "Unauthorized Bearer token."}
	return {"ok": true, "error": ""}


func check_rate_limit(now_ms: int = -1) -> Dictionary:
	var t := now_ms if now_ms >= 0 else Time.get_ticks_msec()
	var cutoff := t - 60000
	while not _request_timestamps_ms.is_empty() and _request_timestamps_ms[0] < cutoff:
		_request_timestamps_ms.remove_at(0)
	if _request_timestamps_ms.size() >= max_requests_per_minute:
		return {"ok": false, "error": "Rate limit exceeded (%d req/min)." % max_requests_per_minute}
	_request_timestamps_ms.append(t)
	return {"ok": true, "error": ""}


func is_tool_allowed(tool_name: String) -> bool:
	return tool_name in ALLOWED_TOOLS


static func sanitize_for_log(data: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in data.keys():
		var low := str(k).to_lower()
		if low.contains("api_key") or low.contains("token") or low.contains("secret") or low.contains("password") or low.contains("authorization"):
			out[k] = "[REDACTED]"
		elif data[k] is Dictionary:
			out[k] = sanitize_for_log(data[k])
		else:
			out[k] = data[k]
	return out
