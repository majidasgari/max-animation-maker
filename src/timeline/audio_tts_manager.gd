class_name AudioTTSManager
extends Node
## Synchronous, cache-first text-to-speech manager for Phase 3.
## Backends: local espeak-ng (default), optional piper, optional OpenAI-compatible
## /audio/speech API. All synthesis is synchronous so MCP tool calls never await.

const SETTINGS_PATH := "user://studio_settings.cfg"
const SETTINGS_SECTION := "tts"
const DEFAULT_DEST_DIR := "user://audio_cache/"
const ALLOWED_CACHE_ROOTS := ["user://audio_cache/"]
const BACKENDS := ["espeak", "piper", "openai_audio"]
const REQUEST_TIMEOUT_MS := 15000
const MAX_RESPONSE_BYTES := 32 * 1024 * 1024
const DEFAULT_SETTINGS := {
	"backend": "espeak",
	"voice": "en-us",
	"speed": 1.0,
	"pitch": 50,
	"model": "",
	"api_voice": "alloy",
	"piper_command": "",
	"piper_model": "",
}

var _settings: Dictionary = {}
var _serializer: ProjectSerializer = ProjectSerializer.new()


func _init() -> void:
	load_settings()


func get_backends() -> Array:
	return BACKENDS.duplicate()


func load_settings() -> Dictionary:
	_settings = DEFAULT_SETTINGS.duplicate(true)
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		for key in DEFAULT_SETTINGS.keys():
			if cfg.has_section_key(SETTINGS_SECTION, key):
				_settings[key] = _coerce_setting(str(key), cfg.get_value(SETTINGS_SECTION, key))
	return get_settings()


func save_settings(patch: Dictionary) -> Dictionary:
	if not (patch is Dictionary):
		return get_settings()
	for key in DEFAULT_SETTINGS.keys():
		if patch.has(key):
			_settings[key] = _coerce_setting(str(key), patch.get(key))
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	for key in DEFAULT_SETTINGS.keys():
		cfg.set_value(SETTINGS_SECTION, str(key), _settings[key])
	cfg.save(SETTINGS_PATH)
	return get_settings()


func get_settings() -> Dictionary:
	return _settings.duplicate(true)


func is_backend_available(backend_name: String) -> bool:
	var name := backend_name.strip_edges().to_lower()
	match name:
		"espeak":
			return _probe_command("espeak-ng", ["--version"])
		"piper":
			var command := str(_settings.get("piper_command", "")).strip_edges()
			var model := str(_settings.get("piper_model", "")).strip_edges()
			if command.is_empty() or model.is_empty():
				return false
			if not ProjectSerializer.is_safe_process_argument(command) or not ProjectSerializer.is_safe_process_argument(model):
				return false
			if not FileAccess.file_exists(model):
				return false
			if command.contains("/") and not FileAccess.file_exists(command):
				return false
			return true
		"openai_audio":
			var llm := _get_llm_section()
			var base_url := str(llm.get("base_url", "")).strip_edges()
			if base_url.is_empty() or not _is_allowed_audio_url(base_url):
				return false
			if str(llm.get("api_key", "")).strip_edges().is_empty():
				return false
			if str(_settings.get("model", "")).strip_edges().is_empty():
				return false
			return true
	return false


func synthesize(text: String, voice_profile: Dictionary = {}, dest_dir: String = DEFAULT_DEST_DIR) -> Dictionary:
	var clean_text := text.strip_edges()
	if clean_text.is_empty():
		return {"ok": false, "error": "TTS text must be a non-empty string.", "valid_values": []}
	if clean_text.length() > 2000:
		return {"ok": false, "error": "TTS text is too long (maximum 2000 characters).", "valid_values": [2000]}

	var directory := dest_dir.strip_edges()
	if directory.is_empty():
		directory = DEFAULT_DEST_DIR
	if not directory.ends_with("/"):
		directory += "/"

	var backend := _select_backend(voice_profile)
	if backend.is_empty() or backend not in BACKENDS:
		return {
			"ok": false,
			"error": "No valid TTS backend configured. Valid backends: %s" % ", ".join(BACKENDS),
			"valid_values": BACKENDS.duplicate(),
		}

	var provider := str(voice_profile.get("provider", voice_profile.get("backend", ""))).strip_edges().to_lower()
	var profile_matches_provider := provider.is_empty() or _provider_matches_backend(provider, backend)
	var voice_value: Variant = _profile_value(voice_profile, "voice_id", "voice", "voice") if profile_matches_provider else null
	var voice := str(voice_value).strip_edges() if voice_value != null else ""
	if voice.is_empty():
		voice = str(_settings.get("voice", "en-us"))
	var speed_value: Variant = _profile_value(voice_profile, "speed", "speed", "speed")
	var speed := float(speed_value) if speed_value != null else float(_settings.get("speed", 1.0))
	if speed <= 0.0:
		speed = float(_settings.get("speed", 1.0))
	speed = clampf(speed, 0.25, 4.0)
	var pitch_value: Variant = _profile_value(voice_profile, "pitch", "pitch", "pitch") if profile_matches_provider else null
	var pitch := int(round(float(pitch_value))) if pitch_value != null else int(_settings.get("pitch", 50))
	pitch = clampi(pitch, 0, 99)
	var emotion_value: Variant = _profile_value(voice_profile, "emotion", "emotion", "emotion")
	var emotion := str(emotion_value).strip_edges().to_lower() if emotion_value != null else ""
	var model := str(_settings.get("model", ""))

	if not is_backend_available(backend):
		var hint := ""
		match backend:
			"espeak":
				hint = "Install espeak-ng or switch the TTS backend to piper/openai_audio in Settings."
			"piper":
				hint = "Set tts.piper_command and tts.piper_model to an existing executable/model in Settings."
			"openai_audio":
				hint = "Configure llm.base_url, llm.api_key in Settings and tts.model for the audio API."
		return {
			"ok": false,
			"error": "TTS backend '%s' is not available. %s" % [backend, hint],
			"valid_values": BACKENDS.duplicate(),
		}

	var key_source := "%s|%s|%.4f|%d|%s|%s|%s" % [backend, voice, speed, pitch, model, emotion, clean_text]
	var cache_hash := _short_hash(key_source)
	var path := directory + cache_hash + ".wav"
	if not _serializer.is_safe_path(path, PackedStringArray(ALLOWED_CACHE_ROOTS)):
		return {
			"ok": false,
			"error": "TTS destination must stay under user://audio_cache/: %s" % directory,
			"valid_values": ALLOWED_CACHE_ROOTS,
		}

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	if FileAccess.file_exists(path):
		return {
			"ok": true,
			"error": "",
			"path": path,
			"duration_sec": wav_duration_sec(path),
			"cached": true,
			"backend": backend,
		}

	var output_path := ProjectSettings.globalize_path(path)
	var result: Dictionary
	match backend:
		"espeak":
			result = _synthesize_espeak(clean_text, voice, speed, pitch, output_path)
		"piper":
			result = _synthesize_piper(clean_text, output_path)
		"openai_audio":
			result = _synthesize_openai(clean_text, voice, speed, output_path)
		_:
			result = {"ok": false, "error": "Unsupported TTS backend: %s" % backend}

	if not bool(result.get("ok", false)):
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(output_path)
		return {
			"ok": false,
			"error": str(result.get("error", "TTS synthesis failed.")),
			"valid_values": result.get("valid_values", []),
		}

	var duration := wav_duration_sec(path)
	if duration <= 0.0:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(output_path)
		return {"ok": false, "error": "TTS produced an invalid or empty WAV file.", "valid_values": []}
	return {
		"ok": true,
		"error": "",
		"path": path,
		"duration_sec": duration,
		"cached": false,
		"backend": backend,
	}


static func wav_duration_sec(wav_path: String) -> float:
	if wav_path.is_empty():
		return 0.0
	var file := FileAccess.open(wav_path, FileAccess.READ)
	if file == null:
		return 0.0
	var file_size := file.get_length()
	if file_size < 44:
		file.close()
		return 0.0
	var riff := file.get_buffer(4).get_string_from_ascii()
	file.seek(8)
	var wave := file.get_buffer(4).get_string_from_ascii()
	if riff != "RIFF" or wave != "WAVE":
		file.close()
		return 0.0
	var byte_rate := 0.0
	var data_size := 0
	var fmt_found := false
	var data_found := false
	while file.get_position() + 8 <= file_size:
		var chunk_id := file.get_buffer(4).get_string_from_ascii()
		var chunk_size := int(file.get_32())
		if chunk_id == "fmt ":
			if chunk_size < 16:
				break
			var fmt_start := file.get_position()
			var audio_format := int(file.get_16())
			var channels := int(file.get_16())
			var sample_rate := int(file.get_32())
			var declared_byte_rate := int(file.get_32())
			file.get_16()
			var bits_per_sample := int(file.get_16())
			if channels > 0 and sample_rate > 0 and bits_per_sample in [8, 16, 24, 32]:
				if audio_format == 1:
					byte_rate = float(declared_byte_rate)
					if byte_rate <= 0.0:
						byte_rate = float(sample_rate * channels * bits_per_sample / 8)
					fmt_found = true
				elif audio_format == 3 and bits_per_sample in [32]:
					byte_rate = float(declared_byte_rate)
					if byte_rate <= 0.0:
						byte_rate = float(sample_rate * channels * 4)
					fmt_found = true
			file.seek(fmt_start + chunk_size + (chunk_size & 1))
		elif chunk_id == "data":
			data_size = chunk_size
			data_found = true
			if fmt_found:
				break
			file.seek(file.get_position() + chunk_size + (chunk_size & 1))
		else:
			file.seek(file.get_position() + chunk_size + (chunk_size & 1))
	file.close()
	if not fmt_found or not data_found or byte_rate <= 0.0:
		return 0.0
	if data_size <= 0 or data_size > file_size:
		data_size = maxi(file_size - 44, 0)
	return float(data_size) / byte_rate


func _provider_matches_backend(provider: String, backend: String) -> bool:
	match provider:
		"espeak", "espeak_ng", "local", "local_espeak":
			return backend == "espeak"
		"local_piper", "piper", "piper_cpu":
			return backend == "piper"
		"openai_audio", "openai", "api", "tts_api":
			return backend == "openai_audio"
	return true


func _select_backend(voice_profile: Dictionary) -> String:
	var requested := str(voice_profile.get("provider", voice_profile.get("backend", ""))).strip_edges().to_lower()
	var configured := str(_settings.get("backend", "espeak")).strip_edges().to_lower()
	match requested:
		"local_piper", "piper", "piper_cpu":
			if is_backend_available("piper"):
				return "piper"
			if configured in BACKENDS and is_backend_available(configured):
				return configured
			# Respect an explicit piper selection so a missing model/command surfaces a clear error.
			if configured == "piper":
				return "piper"
			return "espeak"
		"espeak", "espeak_ng", "local", "local_espeak":
			return "espeak"
		"openai_audio", "openai", "api", "tts_api":
			return "openai_audio"
		"":
			return configured if configured in BACKENDS else "espeak"
	if requested in BACKENDS:
		return requested
	return configured if configured in BACKENDS else "espeak"


func _profile_value(profile: Dictionary, primary: String, fallback: String, _unused: String) -> Variant:
	if profile.has(primary) and profile.get(primary) != null:
		var value: Variant = profile.get(primary)
		if value is String and str(value).strip_edges().is_empty():
			pass
		else:
			return value
	if profile.has(fallback) and profile.get(fallback) != null:
		return profile.get(fallback)
	return null


func _synthesize_espeak(text: String, voice: String, speed: float, pitch: int, output_path: String) -> Dictionary:
	if voice.is_empty():
		voice = "en-us"
	if not _is_safe_espeak_voice(voice):
		return {"ok": false, "error": "Unsafe espeak-ng voice name.", "valid_values": ["en-us", "en-gb", "en-us+m3"]}
	var wpm := int(round(175.0 * speed))
	# Text is delivered through stdin, never as a process argument. This keeps
	# MCP dialogue text from being interpreted by the host command runner.
	var args := PackedStringArray([
		"-v", voice,
		"-s", str(wpm),
		"-p", str(pitch),
		"-w", output_path,
	])
	var pipe := OS.execute_with_pipe("espeak-ng", args, true)
	if pipe.is_empty() or not pipe.has("stdio") or pipe.get("stdio") == null:
		return {"ok": false, "error": "Failed to start espeak-ng."}
	var stdio: FileAccess = pipe.get("stdio")
	stdio.store_string(text)
	stdio.close()
	var pid := int(pipe.get("pid", -1))
	var deadline := Time.get_ticks_msec() + 60000
	while pid > 0 and OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(10)
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
		return {"ok": false, "error": "espeak-ng timed out."}
	var exit_code := OS.get_process_exit_code(pid) if pid > 0 else -1
	if exit_code != 0:
		var stderr_text := ""
		if pipe.has("stderr") and pipe.get("stderr") != null:
			stderr_text = (pipe.get("stderr") as FileAccess).get_as_text().strip_edges()
		return {"ok": false, "error": "espeak-ng failed (exit %d). %s" % [exit_code, stderr_text]}
	if not FileAccess.file_exists(output_path):
		return {"ok": false, "error": "espeak-ng did not write an audio file."}
	return {"ok": true, "error": ""}


func _is_safe_espeak_voice(voice: String) -> bool:
	if voice.is_empty() or voice.length() > 64:
		return false
	for i in range(voice.length()):
		var c := voice.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or c == 45 or c == 43 or c == 46
		if not ok:
			return false
	return true


func _synthesize_piper(text: String, output_path: String) -> Dictionary:
	var command := str(_settings.get("piper_command", "")).strip_edges()
	var model := str(_settings.get("piper_model", "")).strip_edges()
	if not ProjectSerializer.is_safe_process_argument(command) or not ProjectSerializer.is_safe_process_argument(model):
		return {"ok": false, "error": "Piper command/model contains characters that are unsafe for the process runner."}
	var args := PackedStringArray(["--model", model, "--output_file", output_path])
	var pipe := OS.execute_with_pipe(command, args, true)
	if pipe.is_empty() or not pipe.has("stdio") or pipe.get("stdio") == null:
		return {"ok": false, "error": "Failed to start piper command '%s'." % command}
	var stdio: FileAccess = pipe.get("stdio")
	stdio.store_string(text)
	stdio.close()
	var pid := int(pipe.get("pid", -1))
	var deadline := Time.get_ticks_msec() + 60000
	while pid > 0 and OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(10)
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
		return {"ok": false, "error": "piper timed out."}
	var exit_code := OS.get_process_exit_code(pid) if pid > 0 else -1
	if exit_code != 0:
		var stderr_text := ""
		if pipe.has("stderr") and pipe.get("stderr") != null:
			stderr_text = (pipe.get("stderr") as FileAccess).get_as_text().strip_edges()
		return {"ok": false, "error": "piper failed (exit %d). %s" % [exit_code, stderr_text]}
	if not FileAccess.file_exists(output_path):
		return {"ok": false, "error": "piper did not write an audio file."}
	return {"ok": true, "error": ""}


func _synthesize_openai(text: String, voice: String, speed: float, output_path: String) -> Dictionary:
	var llm := _get_llm_section()
	var base_url := str(llm.get("base_url", "")).strip_edges()
	var api_key := str(llm.get("api_key", "")).strip_edges()
	var model := str(_settings.get("model", "")).strip_edges()
	var api_voice := str(_settings.get("api_voice", "alloy")).strip_edges()
	if api_voice.is_empty():
		api_voice = "alloy"
	var parsed_url := _parse_http_url(base_url)
	if parsed_url.is_empty() or not _is_allowed_audio_url(base_url):
		return {
			"ok": false,
			"error": "Invalid OpenAI-compatible base_url. Use https://<host>/v1 (HTTP is allowed only for localhost).",
			"valid_values": ["llm.base_url"],
		}
	var endpoint_path := str(parsed_url["path"]).trim_suffix("/") + "/audio/speech"
	var payload := {
		"model": model,
		"input": text,
		"voice": api_voice,
		"response_format": "wav",
		"speed": speed,
	}
	var body := JSON.stringify(payload)
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + api_key,
	])
	var response := _http_post_sync(
		str(parsed_url["host"]),
		int(parsed_url["port"]),
		bool(parsed_url["tls"]),
		endpoint_path,
		headers,
		body
	)
	if not bool(response.get("ok", false)):
		return {"ok": false, "error": str(response.get("error", "Audio API request failed."))}
	var status := int(response.get("status", 0))
	var response_body: PackedByteArray = response.get("body", PackedByteArray())
	if status < 200 or status >= 300:
		var snippet := response_body.slice(0, 300).get_string_from_utf8().strip_edges()
		return {
			"ok": false,
			"error": "Audio API returned HTTP %d. %s" % [status, snippet],
			"valid_values": ["llm.base_url", "llm.api_key", "tts.model"],
		}
	if response_body.size() < 44:
		return {"ok": false, "error": "Audio API returned an empty or invalid WAV response."}
	if response_body.slice(0, 4).get_string_from_ascii() != "RIFF":
		return {"ok": false, "error": "Audio API response is not a RIFF/WAVE file."}
	var file := FileAccess.open(output_path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Failed to write TTS output file."}
	file.store_buffer(response_body)
	file.close()
	return {"ok": true, "error": ""}


func _http_post_sync(
	host: String,
	port: int,
	use_tls: bool,
	path: String,
	headers: PackedStringArray,
	body: String
) -> Dictionary:
	var client := HTTPClient.new()
	var tls_options: TLSOptions = TLSOptions.client() if use_tls else null
	var connect_err := client.connect_to_host(host, port, tls_options)
	if connect_err != OK:
		return {"ok": false, "error": "Failed to connect to audio API host (code %d)." % connect_err}
	var deadline := Time.get_ticks_msec() + REQUEST_TIMEOUT_MS
	var connected := false
	while Time.get_ticks_msec() < deadline:
		client.poll()
		var status := client.get_status()
		if status == HTTPClient.STATUS_CONNECTED:
			connected = true
			break
		if status == HTTPClient.STATUS_RESOLVING or status == HTTPClient.STATUS_CONNECTING:
			OS.delay_msec(5)
			continue
		if status == HTTPClient.STATUS_CANT_RESOLVE or status == HTTPClient.STATUS_CANT_CONNECT:
			client.close()
			return {"ok": false, "error": "Audio API host could not be reached (status %d)." % status}
		OS.delay_msec(5)
	if not connected:
		client.close()
		return {"ok": false, "error": "Audio API connection timed out after %.0fs." % (REQUEST_TIMEOUT_MS / 1000.0)}

	var request_err := client.request(HTTPClient.METHOD_POST, path, headers, body)
	if request_err != OK:
		client.close()
		return {"ok": false, "error": "Audio API request failed to start (code %d)." % request_err}
	var response_code := 0
	var content_length := -1
	var header_received := false
	var body_bytes := PackedByteArray()
	var failed_status := 0
	deadline = Time.get_ticks_msec() + REQUEST_TIMEOUT_MS
	while Time.get_ticks_msec() < deadline:
		client.poll()
		var status := client.get_status()
		if not header_received and client.has_response():
			response_code = client.get_response_code()
			content_length = client.get_response_body_length()
			header_received = true
			if content_length == 0:
				break
		if not header_received:
			if status in [HTTPClient.STATUS_REQUESTING, HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING]:
				OS.delay_msec(2)
				continue
			if status == HTTPClient.STATUS_BODY:
				OS.delay_msec(2)
				continue
			if status != HTTPClient.STATUS_CONNECTED:
				failed_status = status
				break
			OS.delay_msec(2)
			continue
		if status == HTTPClient.STATUS_BODY:
			var chunk := client.read_response_body_chunk()
			if chunk.size() > 0:
				body_bytes.append_array(chunk)
				if body_bytes.size() > MAX_RESPONSE_BYTES:
					client.close()
					return {"ok": false, "error": "Audio API response exceeds the maximum size."}
			if content_length >= 0 and body_bytes.size() >= content_length:
				break
			OS.delay_msec(1)
			continue
		if status == HTTPClient.STATUS_CONNECTED:
			if content_length < 0:
				break
			if body_bytes.size() >= content_length:
				break
			OS.delay_msec(2)
			continue
		if status == HTTPClient.STATUS_REQUESTING or status == HTTPClient.STATUS_CONNECTING or status == HTTPClient.STATUS_RESOLVING:
			OS.delay_msec(2)
			continue
		if status == HTTPClient.STATUS_DISCONNECTED or status == HTTPClient.STATUS_CONNECTION_ERROR or status == HTTPClient.STATUS_CANT_CONNECT or status == HTTPClient.STATUS_CANT_RESOLVE or status == HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			if content_length < 0 and body_bytes.size() > 0:
				break
			if content_length >= 0 and body_bytes.size() >= content_length:
				break
			failed_status = status
			break
		OS.delay_msec(2)
	client.close()
	if not header_received:
		if failed_status != 0:
			return {"ok": false, "error": "Audio API request failed (status %d)." % failed_status}
		return {"ok": false, "error": "Audio API request timed out after %.0fs." % (REQUEST_TIMEOUT_MS / 1000.0)}
	if failed_status != 0 and body_bytes.is_empty():
		return {"ok": false, "error": "Audio API response failed (status %d)." % failed_status}
	return {"ok": true, "error": "", "status": response_code, "body": body_bytes}


func _is_allowed_audio_url(url: String) -> bool:
	var clean := url.strip_edges().to_lower()
	if clean.begins_with("https://"):
		return true
	if clean.begins_with("http://"):
		var host := clean.substr(7).split("/")[0].split(":")[0]
		return host == "127.0.0.1" or host == "localhost" or host == "[::1]"
	return false


func _parse_http_url(url: String) -> Dictionary:
	var trimmed := url.strip_edges().trim_suffix("/")
	var use_tls := false
	var rest := ""
	if trimmed.begins_with("https://"):
		use_tls = true
		rest = trimmed.substr(8)
	elif trimmed.begins_with("http://"):
		rest = trimmed.substr(7)
	else:
		return {}
	var slash := rest.find("/")
	var host_port := rest if slash < 0 else rest.substr(0, slash)
	var path := "" if slash < 0 else rest.substr(slash)
	if host_port.is_empty():
		return {}
	var host := host_port
	var port := 443 if use_tls else 80
	var colon := host_port.rfind(":")
	if colon > 0 and not host_port.substr(colon + 1).contains("]"):
		var port_text := host_port.substr(colon + 1)
		if not port_text.is_valid_int():
			return {}
		port = int(port_text)
		host = host_port.substr(0, colon)
	if host.is_empty():
		return {}
	return {"host": host, "port": port, "tls": use_tls, "path": path}


func _get_llm_section() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return {}
	return {
		"base_url": str(cfg.get_value("llm", "base_url", "")),
		"api_key": str(cfg.get_value("llm", "api_key", "")),
		"model": str(cfg.get_value("llm", "model", "")),
	}


func _probe_command(command: String, args: Array) -> bool:
	var output: Array = []
	var code := OS.execute(command, PackedStringArray(args), output, true)
	return code == 0


func _coerce_setting(key: String, value: Variant) -> Variant:
	match key:
		"backend":
			var backend := str(value).strip_edges().to_lower()
			return backend if backend in BACKENDS else "espeak"
		"voice":
			var voice := str(value).strip_edges()
			return voice if not voice.is_empty() else "en-us"
		"speed":
			if value is int or value is float:
				return clampf(float(value), 0.25, 4.0)
			return 1.0
		"pitch":
			if value is int or value is float:
				return clampi(int(round(float(value))), 0, 99)
			return 50
		"model", "api_voice", "piper_command", "piper_model":
			return str(value).strip_edges()
	return value


func _short_hash(text: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(text.to_utf8_buffer())
	return ctx.finish().hex_encode().substr(0, 16)
