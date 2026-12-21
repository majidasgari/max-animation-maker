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
	"capture_viewport_snapshot",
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
	if not _constant_time_equal(provided, auth_token.strip_edges()):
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
		else:
			out[k] = _sanitize_value(data[k])
	return out


static func _sanitize_value(value: Variant) -> Variant:
	if value is Dictionary:
		return sanitize_for_log(value)
	if value is Array:
		var out: Array = []
		for item in value:
			out.append(_sanitize_value(item))
		return out
	return value


static func _constant_time_equal(a: String, b: String) -> bool:
	var a_bytes := a.to_utf8_buffer()
	var b_bytes := b.to_utf8_buffer()
	if a_bytes.size() != b_bytes.size():
		return false
	var diff := 0
	for i in range(a_bytes.size()):
		diff |= int(a_bytes[i]) ^ int(b_bytes[i])
	return diff == 0


## Validate a tool's arguments against its compact JSON schema. The validator
## intentionally covers the subset used by this project's MCP schemas so
## unknown fields, wrong types, invalid enums and out-of-range values are
## rejected before any state mutation or filesystem access occurs.
static func validate_tool_arguments(schema: Dictionary, arguments: Dictionary) -> Dictionary:
	var result := _validate_schema_value(arguments, schema, "arguments")
	if bool(result.get("ok", false)):
		return {"ok": true, "error": "", "valid_values": []}
	return {
		"ok": false,
		"error": str(result.get("error", "Invalid tool arguments.")),
		"valid_values": result.get("valid_values", []),
	}


static func _validate_schema_value(value: Variant, schema: Dictionary, path: String) -> Dictionary:
	if schema.is_empty():
		return {"ok": true, "error": "", "valid_values": []}

	if schema.get("oneOf", null) is Array:
		var matched := false
		for option in schema.get("oneOf", []):
			if option is Dictionary and bool(_validate_schema_value(value, option, path).get("ok", false)):
				matched = true
				break
		if not matched:
			return {"ok": false, "error": "Value at %s does not match any allowed shape." % path, "valid_values": []}

	if schema.get("enum", null) is Array:
		var allowed: Array = schema.get("enum", [])
		if not (value in allowed):
			return {
				"ok": false,
				"error": "Invalid value at %s. Valid values: %s" % [path, ", ".join(allowed.map(func(v): return str(v)))],
				"valid_values": allowed.duplicate(),
			}

	if schema.has("type"):
		var expected := str(schema.get("type", ""))
		var type_ok := true
		match expected:
			"object":
				type_ok = value is Dictionary
			"array":
				type_ok = value is Array
			"string":
				type_ok = value is String
			"boolean":
				type_ok = value is bool
			"number":
				type_ok = (value is int or value is float) and is_finite(float(value))
			"integer":
				type_ok = (value is int or value is float) and is_finite(float(value)) and float(value) == floor(float(value))
		if not type_ok:
			return {"ok": false, "error": "Invalid type at %s: expected %s." % [path, expected], "valid_values": []}

	if value is String:
		var text := str(value)
		if schema.has("minLength") and text.length() < int(schema.get("minLength", 0)):
			return {"ok": false, "error": "Value at %s is shorter than the minimum length %d." % [path, int(schema.get("minLength", 0))], "valid_values": []}
		if schema.has("maxLength") and text.length() > int(schema.get("maxLength", 0)):
			return {"ok": false, "error": "Value at %s is longer than the maximum length %d." % [path, int(schema.get("maxLength", 0))], "valid_values": []}
		if schema.has("pattern"):
			var regex := RegEx.new()
			if regex.compile(str(schema.get("pattern", ""))) == OK and regex.search(text) == null:
				return {"ok": false, "error": "Value at %s does not match the required pattern." % path, "valid_values": []}

	if value is int or value is float:
		var number := float(value)
		if schema.has("minimum") and number < float(schema.get("minimum")):
			return {"ok": false, "error": "Value at %s is below the minimum %s." % [path, str(schema.get("minimum"))], "valid_values": []}
		if schema.has("maximum") and number > float(schema.get("maximum")):
			return {"ok": false, "error": "Value at %s is above the maximum %s." % [path, str(schema.get("maximum"))], "valid_values": []}
		if schema.has("exclusiveMinimum") and number <= float(schema.get("exclusiveMinimum")):
			return {"ok": false, "error": "Value at %s must be greater than %s." % [path, str(schema.get("exclusiveMinimum"))], "valid_values": []}
		if schema.has("exclusiveMaximum") and number >= float(schema.get("exclusiveMaximum")):
			return {"ok": false, "error": "Value at %s must be less than %s." % [path, str(schema.get("exclusiveMaximum"))], "valid_values": []}

	if value is Array:
		var arr: Array = value
		if schema.has("minItems") and arr.size() < int(schema.get("minItems", 0)):
			return {"ok": false, "error": "Array at %s has fewer than %d items." % [path, int(schema.get("minItems", 0))], "valid_values": []}
		if schema.has("maxItems") and arr.size() > int(schema.get("maxItems", 0)):
			return {"ok": false, "error": "Array at %s has more than %d items." % [path, int(schema.get("maxItems", 0))], "valid_values": []}
		if schema.get("items", null) is Dictionary:
			for i in range(arr.size()):
				var item_result := _validate_schema_value(arr[i], schema.get("items"), "%s[%d]" % [path, i])
				if not bool(item_result.get("ok", false)):
					return item_result

	if value is Dictionary:
		var data: Dictionary = value
		var properties: Dictionary = schema.get("properties", {}) if schema.get("properties", null) is Dictionary else {}
		if schema.get("required", null) is Array:
			for required_key in schema.get("required", []):
				if not data.has(str(required_key)):
					return {"ok": false, "error": "Missing required argument '%s'." % str(required_key), "valid_values": []}
		if schema.get("additionalProperties", true) == false:
			for key in data.keys():
				if not properties.has(str(key)):
					return {"ok": false, "error": "Unknown argument '%s' at %s." % [str(key), path], "valid_values": properties.keys()}
		for key in data.keys():
			if properties.has(str(key)) and properties[str(key)] is Dictionary:
				var prop_result := _validate_schema_value(data[key], properties[str(key)], "%s.%s" % [path, str(key)])
				if not bool(prop_result.get("ok", false)):
					return prop_result

	return {"ok": true, "error": "", "valid_values": []}
