class_name VisualCritic
extends RefCounted
## Optional multimodal framing critic (Phase 6).
##
## Captures a compact 512x288 JPEG viewport snapshot and, only when the
## `[visual_critic] enabled=true` setting is present, asks an
## OpenAI-compatible multimodal model to report framing issues. The model may
## call a deliberately tiny subset of stage tools through the synchronous
## MCPToolRegistry; at most two correction rounds are ever performed.

const SETTINGS_PATH := "user://studio_settings.cfg"
const SETTINGS_SECTION := "visual_critic"
const SNAPSHOT_SIZE := Vector2i(512, 288)
const MAX_RETRIES := 2
const JPEG_QUALITY := 0.70
const MAX_SNAPSHOT_BYTES := 512 * 1024
const SNAPSHOT_DISPLAY_ERROR := "Viewport snapshot requires the desktop app window (no display in headless mode)."
const ALLOWED_TOOL_NAMES := ["set_camera_shot", "add_or_update_beat", "list_locations_and_actions"]

const SYSTEM_PROMPT := (
	"You are a strict visual framing critic for a 3D animation studio. "
	+ "Inspect only the supplied 512x288 viewport image for visible framing problems: "
	+ "a character's face hidden behind an object, a badly composed frame, or obvious visual clipping/overlap. "
	+ "Do not invent story, style, or performance issues. "
	+ "Reply with a single JSON object and no markdown: "
	+ "{\"issues\":[{\"type\":\"blocked_face|bad_framing|visual_overlap\",\"description\":\"...\"}],"
	+ "\"tool_calls\":[{\"name\":\"set_camera_shot|add_or_update_beat|list_locations_and_actions\",\"arguments\":{}}]}. "
	+ "Only use those three tools. If the frame is acceptable, return {\"issues\":[],\"tool_calls\":[]}."
)

var tool_registry: MCPToolRegistry = null
## Optional Callable returning a fresh capture_viewport_snapshot()-shaped
## dictionary. The DirectorAgent wires this to StageDirector so each applied
## correction is checked against a new frame.
var snapshot_provider: Callable = Callable()


func configure(p_tool_registry: MCPToolRegistry) -> void:
	tool_registry = p_tool_registry


static func get_settings() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	var enabled := false
	if cfg.has_section_key(SETTINGS_SECTION, "enabled"):
		enabled = bool(cfg.get_value(SETTINGS_SECTION, "enabled"))
	var retries := MAX_RETRIES
	if cfg.has_section_key(SETTINGS_SECTION, "max_retries"):
		var raw: Variant = cfg.get_value(SETTINGS_SECTION, "max_retries")
		if raw is int or raw is float:
			retries = clampi(int(raw), 0, MAX_RETRIES)
	return {"enabled": enabled, "max_retries": retries}


static func save_settings(enabled: bool, max_retries: int = MAX_RETRIES) -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value(SETTINGS_SECTION, "enabled", enabled)
	cfg.set_value(SETTINGS_SECTION, "max_retries", clampi(max_retries, 0, MAX_RETRIES))
	var err := cfg.save(SETTINGS_PATH)
	if err != OK:
		return {"ok": false, "error": "Could not save Visual Critic settings (code %d)." % err}
	return {"ok": true, "error": ""}


static func encode_snapshot_image(image: Image) -> Dictionary:
	if image == null or image.is_empty():
		return {"ok": false, "error": "Snapshot image is empty."}
	var working: Image = image.duplicate()
	if working.get_width() != SNAPSHOT_SIZE.x or working.get_height() != SNAPSHOT_SIZE.y:
		working.resize(SNAPSHOT_SIZE.x, SNAPSHOT_SIZE.y, Image.INTERPOLATE_BILINEAR)
	if working.get_format() != Image.FORMAT_RGB8:
		working.convert(Image.FORMAT_RGB8)
	var jpeg := working.save_jpg_to_buffer(JPEG_QUALITY)
	if jpeg.is_empty():
		return {"ok": false, "error": "Could not encode the viewport snapshot as JPEG."}
	if jpeg.size() > MAX_SNAPSHOT_BYTES:
		return {
			"ok": false,
			"error": "Viewport snapshot exceeds the %d byte limit." % MAX_SNAPSHOT_BYTES,
			"size_bytes": jpeg.size(),
		}
	return {
		"ok": true,
		"width": SNAPSHOT_SIZE.x,
		"height": SNAPSHOT_SIZE.y,
		"size_bytes": jpeg.size(),
		"jpeg_base64": Marshalls.raw_to_base64(jpeg),
		"mime": "image/jpeg",
	}


static func capture_snapshot(viewport: SubViewport) -> Dictionary:
	if DisplayServer.get_name() == "headless":
		return {"ok": false, "error": SNAPSHOT_DISPLAY_ERROR}
	if viewport == null or not is_instance_valid(viewport):
		return {"ok": false, "error": "Viewport snapshot requires a valid SubViewport."}
	var texture := viewport.get_texture()
	if texture == null:
		return {"ok": false, "error": "Viewport snapshot is unavailable: the viewport has no render texture."}
	var image := texture.get_image()
	if image == null or image.is_empty():
		return {"ok": false, "error": "Viewport snapshot is unavailable: the viewport render texture is empty."}
	return encode_snapshot_image(image)


## Review the snapshot and optionally apply up to `max_retries` (clamped to 2)
## allowed stage corrections. The LLM call is asynchronous because
## OpenAICompatibleLLMClient.chat_completion awaits HTTPRequest; the MCP tool
## calls themselves remain strictly synchronous.
func review(
	issue_snapshot: Dictionary,
	context: Dictionary,
	llm_client: OpenAICompatibleLLMClient,
	max_retries: int = MAX_RETRIES
) -> Dictionary:
	var settings := get_settings()
	if not bool(settings.get("enabled", false)):
		return {"ok": true, "skipped": true, "reason": "disabled", "applied": [], "rounds": 0, "issues": []}

	var settings_retries := int(settings.get("max_retries", MAX_RETRIES))
	var effective_rounds := clampi(mini(max_retries, settings_retries), 1, MAX_RETRIES)

	var snapshot_check := _validate_snapshot(issue_snapshot)
	if not bool(snapshot_check.get("ok", false)):
		return {
			"ok": false,
			"error": str(snapshot_check.get("error", "Invalid viewport snapshot.")),
			"applied": [],
			"rounds": 0,
			"issues": [],
			"rejected": [],
		}
	if llm_client == null:
		return {
			"ok": false,
			"error": "Visual Critic requires an OpenAI-compatible LLM client.",
			"applied": [],
			"rounds": 0,
			"issues": [],
			"rejected": [],
		}
	if not llm_client.is_configured():
		return {
			"ok": false,
			"error": "Visual Critic requires a configured Flash LLM API (Settings > AI & MCP).",
			"applied": [],
			"rounds": 0,
			"issues": [],
			"rejected": [],
		}

	var current_jpeg := str(issue_snapshot.get("jpeg_base64", "")).strip_edges()
	var tools := _allowed_openai_tools()
	var applied: Array = []
	var issues: Array = []
	var rejected: Array = []
	var warnings: Array = []
	var rounds := 0
	var usage_before := llm_client.get_usage_summary()
	var context_text := JSON.stringify(context)
	if context_text.length() > 4000:
		context_text = context_text.substr(0, 4000)

	while rounds < effective_rounds:
		rounds += 1
		var messages: Array = [
			{"role": "system", "content": SYSTEM_PROMPT},
			{
				"role": "user",
				"content": [
					{
						"type": "text",
						"text": "Context: %s\nReview the current viewport snapshot and return only the JSON object." % context_text,
					},
					{
						"type": "image_url",
						"image_url": {"url": "data:image/jpeg;base64," + current_jpeg},
					},
				],
			},
		]
		var response: Variant = await llm_client.chat_completion(messages, tools)
		if not (response is Dictionary):
			return _error_result("Visual Critic received an invalid LLM response.", applied, rounds, issues, rejected, warnings, llm_client, usage_before)
		var resp: Dictionary = response
		if not bool(resp.get("ok", false)):
			return _error_result(
				str(resp.get("error", "LLM request failed.")),
				applied, rounds, issues, rejected, warnings, llm_client, usage_before
			)

		var parsed := _parse_message(resp.get("message", {}))
		if not str(parsed.get("warning", "")).is_empty():
			warnings.append(str(parsed.get("warning", "")))
		for issue_value in parsed.get("issues", []):
			if issue_value is Dictionary:
				var issue: Dictionary = (issue_value as Dictionary).duplicate(true)
				if not issue.has("round"):
					issue["round"] = rounds
				issues.append(issue)
			elif not str(issue_value).strip_edges().is_empty():
				issues.append({"round": rounds, "description": str(issue_value)})

		var tool_calls: Array = parsed.get("tool_calls", []) if parsed.get("tool_calls", []) is Array else []
		if tool_calls.is_empty():
			break

		var allowed_this_round := 0
		for tool_call_value in tool_calls:
			if not (tool_call_value is Dictionary):
				rejected.append({"round": rounds, "reason": "Tool call is not an object."})
				continue
			var tool_call: Dictionary = tool_call_value
			var tool_name := str(tool_call.get("name", "")).strip_edges()
			if tool_name not in ALLOWED_TOOL_NAMES:
				rejected.append({"round": rounds, "name": tool_name, "reason": "Tool is not allowed for Visual Critic."})
				continue
			var args := _normalise_arguments(tool_call.get("arguments", {}))
			if not bool(args.get("ok", false)):
				rejected.append({"round": rounds, "name": tool_name, "reason": str(args.get("error", "Invalid tool arguments."))})
				continue
			if tool_registry == null:
				return _error_result(
					"Visual Critic tool registry is not configured; cannot apply '%s'." % tool_name,
					applied, rounds, issues, rejected, warnings, llm_client, usage_before
				)
			var tool_result: Dictionary = tool_registry.call_tool(tool_name, args.get("arguments", {}), "visual_critic")
			applied.append({
				"round": rounds,
				"name": tool_name,
				"arguments": (args.get("arguments", {}) as Dictionary).duplicate(true),
				"ok": bool(tool_result.get("ok", false)),
				"result": tool_result.duplicate(true),
			})
			allowed_this_round += 1

		if allowed_this_round == 0:
			break
		if rounds >= effective_rounds:
			break

		if snapshot_provider.is_valid():
			var refreshed: Variant = await snapshot_provider.call()
			if refreshed is Dictionary and _validate_snapshot(refreshed).get("ok", false):
				current_jpeg = str((refreshed as Dictionary).get("jpeg_base64", "")).strip_edges()
			else:
				warnings.append("Could not refresh the viewport snapshot after the correction round.")

	var usage_after := llm_client.get_usage_summary()
	return {
		"ok": true,
		"error": "",
		"applied": applied,
		"rounds": rounds,
		"issues": issues,
		"rejected": rejected,
		"warnings": warnings,
		"usage": usage_after,
		"usage_delta": _usage_delta(usage_before, usage_after),
	}


func _allowed_openai_tools() -> Array:
	var out: Array = []
	if tool_registry == null:
		return out
	for tool in tool_registry.get_openai_tools():
		if not (tool is Dictionary):
			continue
		var fn: Dictionary = (tool as Dictionary).get("function", {}) if (tool as Dictionary).get("function", null) is Dictionary else {}
		if str(fn.get("name", "")) in ALLOWED_TOOL_NAMES:
			out.append((tool as Dictionary).duplicate(true))
	return out


func _validate_snapshot(snapshot: Variant) -> Dictionary:
	if not (snapshot is Dictionary):
		return {"ok": false, "error": "Snapshot must be a dictionary with jpeg_base64."}
	var data: Dictionary = snapshot
	if data.has("ok") and not bool(data.get("ok", false)):
		return {"ok": false, "error": str(data.get("error", "Viewport snapshot failed."))}
	var b64 := str(data.get("jpeg_base64", "")).strip_edges()
	if b64.is_empty():
		return {"ok": false, "error": "Snapshot is missing jpeg_base64."}
	var raw := Marshalls.base64_to_raw(b64)
	if raw.size() < 4 or raw.size() > MAX_SNAPSHOT_BYTES:
		return {"ok": false, "error": "Snapshot JPEG size is outside the allowed range."}
	if raw[0] != 0xFF or raw[1] != 0xD8 or raw[2] != 0xFF:
		return {"ok": false, "error": "Snapshot is not a valid JPEG payload."}
	return {"ok": true, "error": ""}


func _parse_message(raw_message: Variant) -> Dictionary:
	var message: Dictionary = raw_message if raw_message is Dictionary else {}
	var issues: Array = []
	var tool_calls: Array = []
	var warning := ""
	var content: Variant = message.get("content", "")
	var text := _content_to_text(content).strip_edges()
	if not text.is_empty():
		var json_text := _strip_code_fence(text)
		var parsed: Variant = _parse_json_safe(json_text)
		if parsed is Dictionary:
			var data: Dictionary = parsed
			if data.get("issues", null) is Array:
				issues = (data.get("issues", []) as Array).duplicate(true)
			if data.get("tool_calls", null) is Array:
				tool_calls = _normalise_tool_calls(data.get("tool_calls", []))
		elif content != "":
			warning = "Visual Critic reply was not valid JSON; treating the frame as having no actionable issue."
	elif content != "":
		warning = "Visual Critic reply was empty."

	if tool_calls.is_empty() and message.get("tool_calls", null) is Array:
		tool_calls = _normalise_openai_tool_calls(message.get("tool_calls", []))
	return {"issues": issues, "tool_calls": tool_calls, "warning": warning}


func _content_to_text(content: Variant) -> String:
	if content is String:
		return content
	if content is Array:
		var parts: Array = []
		for item in content:
			if item is Dictionary and str((item as Dictionary).get("type", "")) == "text":
				parts.append(str((item as Dictionary).get("text", "")))
			elif item is String:
				parts.append(str(item))
		return "\n".join(parts)
	return str(content)


func _strip_code_fence(text: String) -> String:
	var value := text.strip_edges()
	if value.begins_with("```"):
		var first_newline := value.find("\n")
		if first_newline >= 0:
			value = value.substr(first_newline + 1)
		value = value.strip_edges()
		if value.ends_with("```"):
			value = value.substr(0, value.length() - 3).strip_edges()
	var start := value.find("{")
	var end := value.rfind("}")
	if start >= 0 and end > start:
		return value.substr(start, end - start + 1)
	return value


func _normalise_tool_calls(raw_calls: Variant) -> Array:
	var out: Array = []
	if not (raw_calls is Array):
		return out
	for raw in raw_calls:
		if not (raw is Dictionary):
			continue
		var call: Dictionary = raw
		var name := str(call.get("name", call.get("function", ""))).strip_edges()
		if name.is_empty():
			continue
		var args: Variant = call.get("arguments", {})
		out.append({"name": name, "arguments": args})
	return out


func _normalise_openai_tool_calls(raw_calls: Variant) -> Array:
	var out: Array = []
	if not (raw_calls is Array):
		return out
	for raw in raw_calls:
		if not (raw is Dictionary):
			continue
		var call: Dictionary = raw
		var fn: Dictionary = call.get("function", {}) if call.get("function", null) is Dictionary else {}
		var name := str(fn.get("name", "")).strip_edges()
		if name.is_empty():
			continue
		out.append({"name": name, "arguments": fn.get("arguments", {})})
	return out


func _normalise_arguments(raw_arguments: Variant) -> Dictionary:
	var args: Dictionary = {}
	if raw_arguments == null:
		return {"ok": true, "arguments": args}
	if raw_arguments is Dictionary:
		args = (raw_arguments as Dictionary).duplicate(true)
	elif raw_arguments is String:
		var text := str(raw_arguments).strip_edges()
		if text.is_empty():
			return {"ok": true, "arguments": args}
		var parsed: Variant = _parse_json_safe(text)
		if not (parsed is Dictionary):
			return {"ok": false, "error": "Tool arguments must be a JSON object."}
		args = (parsed as Dictionary).duplicate(true)
	else:
		return {"ok": false, "error": "Tool arguments must be an object or JSON object string."}
	return {"ok": true, "arguments": args}


static func _parse_json_safe(text: String) -> Variant:
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return null
	return parser.data


func _usage_delta(before: Dictionary, after: Dictionary) -> Dictionary:
	return {
		"prompt_tokens": int(after.get("prompt_tokens", 0)) - int(before.get("prompt_tokens", 0)),
		"completion_tokens": int(after.get("completion_tokens", 0)) - int(before.get("completion_tokens", 0)),
		"total_tokens": int(after.get("total_tokens", 0)) - int(before.get("total_tokens", 0)),
		"estimated_usd": float(after.get("estimated_usd", 0.0)) - float(before.get("estimated_usd", 0.0)),
	}


func _error_result(
	error_text: String,
	applied: Array,
	rounds: int,
	issues: Array,
	rejected: Array,
	warnings: Array,
	llm_client: OpenAICompatibleLLMClient,
	usage_before: Dictionary
) -> Dictionary:
	var usage_after := llm_client.get_usage_summary()
	return {
		"ok": false,
		"error": error_text,
		"applied": applied,
		"rounds": rounds,
		"issues": issues,
		"rejected": rejected,
		"warnings": warnings,
		"usage": usage_after,
		"usage_delta": _usage_delta(usage_before, usage_after),
	}
