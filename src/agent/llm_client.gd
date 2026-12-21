class_name OpenAICompatibleLLMClient
extends Node
## Model-agnostic OpenAI-Compatible API client with token & cost tracking.

signal usage_updated(usage: Dictionary)

const SETTINGS_PATH := "user://studio_settings.cfg"
const MAX_RESPONSE_BYTES := 8 * 1024 * 1024

var base_url: String = "https://api.deepseek.com/v1"
var api_key: String = ""
var model: String = "deepseek-chat"
var input_cost_per_million: float = 0.14
var output_cost_per_million: float = 0.28

var prompt_tokens: int = 0
var completion_tokens: int = 0
var total_tokens: int = 0
var estimated_usd: float = 0.0

var _http: HTTPRequest


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 45.0
	add_child(_http)
	load_settings()


func load_settings() -> void:
	_load_dotenv_defaults()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		base_url = str(cfg.get_value("llm", "base_url", base_url))
		var saved_key := str(cfg.get_value("llm", "api_key", ""))
		if not saved_key.is_empty():
			api_key = saved_key
		model = str(cfg.get_value("llm", "model", model))


func save_settings(p_base_url: String, p_api_key: String, p_model: String) -> void:
	base_url = p_base_url.strip_edges().trim_suffix("/")
	api_key = p_api_key.strip_edges()
	model = p_model.strip_edges()
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("llm", "base_url", base_url)
	cfg.set_value("llm", "api_key", api_key)
	cfg.set_value("llm", "model", model)
	cfg.save(SETTINGS_PATH)


func is_configured() -> bool:
	return not base_url.strip_edges().is_empty() and not api_key.strip_edges().is_empty() and not model.strip_edges().is_empty()


func get_usage_summary() -> Dictionary:
	return {
		"prompt_tokens": prompt_tokens,
		"completion_tokens": completion_tokens,
		"total_tokens": total_tokens,
		"estimated_usd": estimated_usd,
	}


static func is_allowed_endpoint_url(url: String) -> bool:
	var clean := url.strip_edges().to_lower()
	if clean.begins_with("https://"):
		var rest := clean.substr(8)
		return not rest.is_empty() and not rest.begins_with("/")
	if clean.begins_with("http://"):
		var rest := clean.substr(7)
		var host_port := rest.split("/", true, 1)[0]
		if host_port.is_empty() or host_port.contains("@"):
			return false
		var host := host_port
		if host.begins_with("["):
			var close := host.find("]")
			if close < 0:
				return false
			host = host.substr(0, close + 1)
		else:
			var colon := host.rfind(":")
			if colon > 0:
				host = host.substr(0, colon)
		return host == "127.0.0.1" or host == "localhost" or host == "[::1]"
	return false


static func build_chat_payload(p_model: String, messages: Array, tools: Array = []) -> Dictionary:
	var payload: Dictionary = {
		"model": p_model,
		"messages": messages,
		"temperature": 0.4,
	}
	if not tools.is_empty():
		payload["tools"] = tools
		payload["tool_choice"] = "auto"
	return payload


func chat_completion(messages: Array, tools: Array = []) -> Dictionary:
	if not is_configured():
		return {"ok": false, "error": "API Key, Base URL, or Model is not configured. Open Settings to set them."}
	if not is_allowed_endpoint_url(base_url):
		return {
			"ok": false,
			"error": "Invalid LLM base_url. Use https://<host>/v1 (HTTP is allowed only for localhost/127.0.0.1).",
			"valid_values": ["llm.base_url"],
		}

	var endpoint := base_url.trim_suffix("/") + "/chat/completions"
	var payload := build_chat_payload(model, messages, tools)

	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + api_key,
	])

	var err := _http.request(endpoint, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		return {"ok": false, "error": "HTTP request failed to start (code %d)." % err}

	var resp: Array = await _http.request_completed
	var result_code: int = int(resp[0])
	var http_status: int = int(resp[1])
	var body_bytes: PackedByteArray = resp[3]
	var body_text := body_bytes.get_string_from_utf8()

	if result_code != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "Network error (code %d)." % result_code}
	if body_bytes.size() > MAX_RESPONSE_BYTES:
		return {"ok": false, "error": "LLM response exceeds the maximum allowed size."}

	var parsed = JSON.parse_string(body_text)
	if http_status < 200 or http_status >= 300:
		var err_msg := "API returned HTTP %d" % http_status
		if parsed is Dictionary and parsed.has("error"):
			var eobj = parsed["error"]
			if eobj is Dictionary:
				err_msg += ": " + str(eobj.get("message", ""))
		return {"ok": false, "error": err_msg}

	if not (parsed is Dictionary):
		return {"ok": false, "error": "Invalid JSON response from LLM API."}

	var usage: Dictionary = parsed.get("usage", {}) if parsed.get("usage", {}) is Dictionary else {}
	var p_tok := int(usage.get("prompt_tokens", 0))
	var c_tok := int(usage.get("completion_tokens", 0))
	var t_tok := int(usage.get("total_tokens", p_tok + c_tok))
	prompt_tokens += p_tok
	completion_tokens += c_tok
	total_tokens += t_tok
	estimated_usd += (float(p_tok) / 1000000.0) * input_cost_per_million + (float(c_tok) / 1000000.0) * output_cost_per_million
	usage_updated.emit(get_usage_summary())

	var choices: Array = parsed.get("choices", [])
	if choices.is_empty() or not (choices[0] is Dictionary):
		return {"ok": false, "error": "LLM response contained no choices."}

	var msg: Dictionary = choices[0].get("message", {})
	return {"ok": true, "message": msg, "usage": get_usage_summary()}


func _load_dotenv_defaults() -> void:
	if not FileAccess.file_exists("res://.env"):
		return
	var f := FileAccess.open("res://.env", FileAccess.READ)
	if f == null:
		return
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line.is_empty() or line.begins_with("#") or not line.contains("="):
			continue
		var parts := line.split("=", false, 1)
		var k := parts[0].strip_edges()
		var v := parts[1].strip_edges().trim_prefix("\"").trim_suffix("\"")
		if v.is_empty():
			continue
		match k:
			"LLM_API_BASE_URL":
				base_url = v
			"LLM_API_KEY":
				api_key = v
			"LLM_MODEL":
				model = v
	f.close()
