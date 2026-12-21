class_name CloudHttpProvider
extends CloudAssetProvider
## Default Phase 5 cloud provider: synchronous HTTP pipeline backed by the
## `[cloud]` section of user://studio_settings.cfg.
##
## Pipelines (all synchronous so MCP tool calls never await):
##   prop:   POST {image_base_url}/images/generations -> POST {mesh_base_url}
##           -> optional POST {rig_base_url} (auto_rig)
##   motion: POST {motion_base_url} -> motion.<bvh|glb>
##
## The module is disabled by default. API keys are sent only in Authorization
## headers and are never returned in results, errors or logs.

const SETTINGS_PATH := "user://studio_settings.cfg"
const SETTINGS_SECTION := "cloud"
const CACHE_ROOT := "user://cloud_cache/"
const DISABLED_ERROR := "Cloud module is disabled. Enable it in Settings to allow optional cloud asset generation."
const IMAGE_SIZE := "1024x1024"
const DEFAULT_SETTINGS := {
	"enabled": false,
	"provider": "http",
	"image_base_url": "",
	"image_api_key": "",
	"image_model": "",
	"mesh_base_url": "",
	"mesh_api_key": "",
	"mesh_model": "",
	"rig_base_url": "",
	"rig_api_key": "",
	"motion_base_url": "",
	"motion_api_key": "",
	"motion_model": "",
	"timeout_sec": 120.0,
	"prop_cost_usd": 0.05,
	"motion_cost_usd": 0.02,
	"output_license": "CC0-1.0",
	"max_download_mb": 80.0,
}
const REQUIRED_PROP_KEYS := [
	"image_base_url", "image_api_key", "image_model",
	"mesh_base_url", "mesh_api_key", "mesh_model",
]
const URL_KEYS := ["image_base_url", "mesh_base_url", "rig_base_url", "motion_base_url"]

var _settings: Dictionary = {}
var _serializer: ProjectSerializer = ProjectSerializer.new()


func _init() -> void:
	load_settings()


func get_id() -> String:
	return "http"


func load_settings() -> Dictionary:
	_settings = DEFAULT_SETTINGS.duplicate(true)
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		for key in DEFAULT_SETTINGS.keys():
			if cfg.has_section_key(SETTINGS_SECTION, str(key)):
				_settings[key] = _coerce_setting(str(key), cfg.get_value(SETTINGS_SECTION, str(key)))
	return get_settings()


func save_settings(patch: Dictionary) -> Dictionary:
	if patch is Dictionary:
		for key in DEFAULT_SETTINGS.keys():
			if patch.has(key):
				_settings[key] = _coerce_setting(str(key), patch[key])
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	for key in DEFAULT_SETTINGS.keys():
		cfg.set_value(SETTINGS_SECTION, str(key), _settings[key])
	cfg.save(SETTINGS_PATH)
	return get_settings()


func get_settings() -> Dictionary:
	return _settings.duplicate(true)


func is_enabled() -> bool:
	return bool(_settings.get("enabled", false))


func is_configured() -> bool:
	return get_config_errors().is_empty()


func get_config_errors() -> Array[String]:
	var errors: Array[String] = []
	for key in REQUIRED_PROP_KEYS:
		if str(_settings.get(key, "")).strip_edges().is_empty():
			errors.append("cloud.%s is required." % key)
	for key in ["image_base_url", "mesh_base_url"]:
		var value := str(_settings.get(key, "")).strip_edges()
		if not value.is_empty() and not is_allowed_url(value):
			errors.append("cloud.%s must use https:// (http:// is only allowed for localhost/127.0.0.1)." % key)
	return errors


func get_motion_config_errors() -> Array[String]:
	var errors: Array[String] = []
	for key in ["motion_base_url", "motion_api_key", "motion_model"]:
		if str(_settings.get(key, "")).strip_edges().is_empty():
			errors.append("cloud.%s is required." % key)
	var base_url := str(_settings.get("motion_base_url", "")).strip_edges()
	if not base_url.is_empty() and not is_allowed_url(base_url):
		errors.append("cloud.motion_base_url must use https:// (http:// is only allowed for localhost/127.0.0.1).")
	return errors


func estimate_prop_cost(_query: String, _options: Dictionary = {}) -> Dictionary:
	return {
		"ok": true,
		"estimated_usd": _cost_value("prop_cost_usd", 0.05),
		"currency": "USD",
		"source": "configured_estimate",
		"error": "",
	}


func estimate_motion_cost(_prompt: String, _options: Dictionary = {}) -> Dictionary:
	return {
		"ok": true,
		"estimated_usd": _cost_value("motion_cost_usd", 0.02),
		"currency": "USD",
		"source": "configured_estimate",
		"error": "",
	}


func build_image_request(prompt: String, options: Dictionary = {}) -> Dictionary:
	var base_url := str(_settings.get("image_base_url", "")).strip_edges()
	if base_url.is_empty():
		return {"ok": false, "error": "cloud.image_base_url is required."}
	var url := join_url(base_url, "/images/generations")
	if not is_allowed_url(url):
		return {"ok": false, "error": "cloud.image_base_url must use https:// (http:// is only allowed for localhost/127.0.0.1)."}
	var model := str(options.get("model", _settings.get("image_model", ""))).strip_edges()
	if model.is_empty():
		return {"ok": false, "error": "cloud.image_model is required."}
	var body := {
		"model": model,
		"prompt": prompt,
		"size": str(options.get("size", IMAGE_SIZE)),
		"response_format": "b64_json",
	}
	return {
		"ok": true,
		"url": url,
		"method": "POST",
		"headers": _headers(str(_settings.get("image_api_key", ""))),
		"body": body,
		"error": "",
	}


func build_mesh_request(image_base64: String, options: Dictionary = {}) -> Dictionary:
	var base_url := str(_settings.get("mesh_base_url", "")).strip_edges()
	if base_url.is_empty():
		return {"ok": false, "error": "cloud.mesh_base_url is required."}
	if not is_allowed_url(base_url):
		return {"ok": false, "error": "cloud.mesh_base_url must use https:// (http:// is only allowed for localhost/127.0.0.1)."}
	var model := str(options.get("model", _settings.get("mesh_model", ""))).strip_edges()
	if model.is_empty():
		return {"ok": false, "error": "cloud.mesh_model is required."}
	var body := {
		"image_base64": image_base64,
		"format": "glb",
		"model": model,
	}
	return {
		"ok": true,
		"url": base_url,
		"method": "POST",
		"headers": _headers(str(_settings.get("mesh_api_key", ""))),
		"body": body,
		"error": "",
	}


func build_rig_request(glb_base64: String) -> Dictionary:
	var base_url := str(_settings.get("rig_base_url", "")).strip_edges()
	if base_url.is_empty():
		return {"ok": false, "error": "cloud.rig_base_url is required."}
	if not is_allowed_url(base_url):
		return {"ok": false, "error": "cloud.rig_base_url must use https:// (http:// is only allowed for localhost/127.0.0.1)."}
	var body := {
		"glb_base64": glb_base64,
		"target_profile": "SkeletonProfileHumanoid",
	}
	return {
		"ok": true,
		"url": base_url,
		"method": "POST",
		"headers": _headers(str(_settings.get("rig_api_key", ""))),
		"body": body,
		"error": "",
	}


func build_motion_request(prompt: String, options: Dictionary = {}) -> Dictionary:
	var base_url := str(_settings.get("motion_base_url", "")).strip_edges()
	if base_url.is_empty():
		return {"ok": false, "error": "cloud.motion_base_url is required."}
	if not is_allowed_url(base_url):
		return {"ok": false, "error": "cloud.motion_base_url must use https:// (http:// is only allowed for localhost/127.0.0.1)."}
	var model := str(options.get("model", _settings.get("motion_model", ""))).strip_edges()
	if model.is_empty():
		return {"ok": false, "error": "cloud.motion_model is required."}
	var body := {
		"prompt": prompt,
		"model": model,
		"format": "glb",
	}
	if options.has("duration_sec") and options.get("duration_sec") != null:
		body["duration_sec"] = float(options.get("duration_sec", 0.0))
	return {
		"ok": true,
		"url": base_url,
		"method": "POST",
		"headers": _headers(str(_settings.get("motion_api_key", ""))),
		"body": body,
		"error": "",
	}


func parse_image_response(raw_response: Variant) -> Dictionary:
	var parsed := _as_dictionary(raw_response)
	if parsed.is_empty():
		return {"ok": false, "error": "Image API returned invalid JSON.", "image_base64": "", "image_url": ""}
	var item: Dictionary = parsed
	var data: Variant = parsed.get("data", null)
	if data is Array and not (data as Array).is_empty() and (data as Array)[0] is Dictionary:
		item = (data as Array)[0]
	elif data is Dictionary:
		item = data
	elif parsed.get("result", null) is Dictionary:
		item = parsed.get("result")
	var image_base64 := str(item.get("b64_json", item.get("image_base64", ""))).strip_edges()
	var image_url := str(item.get("url", item.get("image_url", ""))).strip_edges()
	if image_base64.is_empty() and image_url.is_empty():
		return {"ok": false, "error": "Image API response did not contain data[0].b64_json or data[0].url.", "image_base64": "", "image_url": ""}
	return {"ok": true, "image_base64": image_base64, "image_url": image_url, "error": ""}


func parse_mesh_response(raw_response: Variant) -> Dictionary:
	var parsed := _as_dictionary(raw_response)
	if parsed.is_empty():
		return {"ok": false, "error": "Mesh API returned invalid JSON.", "glb_base64": "", "glb_url": "", "has_blendshapes": null}
	var item: Dictionary = parsed
	if parsed.get("data", null) is Dictionary:
		item = parsed.get("data")
	elif parsed.get("result", null) is Dictionary:
		item = parsed.get("result")
	var glb_base64 := str(item.get("glb_base64", item.get("glb_b64", item.get("model_base64", "")))).strip_edges()
	var glb_url := str(item.get("glb_url", item.get("model_url", ""))).strip_edges()
	if glb_base64.is_empty() and glb_url.is_empty():
		return {"ok": false, "error": "Mesh API response did not contain glb_base64 or glb_url.", "glb_base64": "", "glb_url": "", "has_blendshapes": null}
	var has_blendshapes: Variant = null
	if item.has("has_blendshapes"):
		has_blendshapes = bool(item.get("has_blendshapes"))
	return {"ok": true, "glb_base64": glb_base64, "glb_url": glb_url, "has_blendshapes": has_blendshapes, "error": ""}


func parse_rig_response(raw_response: Variant) -> Dictionary:
	var parsed := _as_dictionary(raw_response)
	if parsed.is_empty():
		return {"ok": false, "error": "Rig API returned invalid JSON.", "glb_base64": "", "glb_url": "", "has_blendshapes": null}
	var item: Dictionary = parsed
	if parsed.get("data", null) is Dictionary:
		item = parsed.get("data")
	elif parsed.get("result", null) is Dictionary:
		item = parsed.get("result")
	var glb_base64 := str(item.get("glb_base64", item.get("glb_b64", ""))).strip_edges()
	var glb_url := str(item.get("glb_url", "")).strip_edges()
	if glb_base64.is_empty() and glb_url.is_empty():
		return {"ok": false, "error": "Rig API response did not contain glb_base64 or glb_url.", "glb_base64": "", "glb_url": "", "has_blendshapes": null}
	var has_blendshapes: Variant = null
	if item.has("has_blendshapes"):
		has_blendshapes = bool(item.get("has_blendshapes"))
	return {"ok": true, "glb_base64": glb_base64, "glb_url": glb_url, "has_blendshapes": has_blendshapes, "error": ""}


func parse_motion_response(raw_response: Variant) -> Dictionary:
	var parsed := _as_dictionary(raw_response)
	if parsed.is_empty():
		return {"ok": false, "motion_base64": "", "motion_url": "", "format": "", "error": "Motion API returned invalid JSON."}
	var item: Dictionary = parsed
	if parsed.get("data", null) is Dictionary:
		item = parsed.get("data")
	elif parsed.get("result", null) is Dictionary:
		item = parsed.get("result")
	var motion_base64 := str(item.get("motion_base64", item.get("motion_b64", ""))).strip_edges()
	var motion_url := str(item.get("motion_url", "")).strip_edges()
	var inferred_format := ""
	if motion_base64.is_empty() and motion_url.is_empty() and item.has("bvh_base64"):
		motion_base64 = str(item.get("bvh_base64", "")).strip_edges()
		inferred_format = "bvh"
	if motion_base64.is_empty() and motion_url.is_empty() and item.has("bvh_url"):
		motion_url = str(item.get("bvh_url", "")).strip_edges()
		inferred_format = "bvh"
	if motion_base64.is_empty() and motion_url.is_empty() and item.has("glb_base64"):
		motion_base64 = str(item.get("glb_base64", "")).strip_edges()
		inferred_format = "glb"
	if motion_base64.is_empty() and motion_url.is_empty() and item.has("glb_url"):
		motion_url = str(item.get("glb_url", "")).strip_edges()
		inferred_format = "glb"
	if motion_base64.is_empty() and motion_url.is_empty():
		return {"ok": false, "motion_base64": "", "motion_url": "", "format": "", "error": "Motion API response did not contain motion_base64 or motion_url."}
	var format_value := str(item.get("format", parsed.get("format", ""))).strip_edges().to_lower()
	if format_value.is_empty():
		format_value = inferred_format if not inferred_format.is_empty() else "glb"
	if format_value not in ["bvh", "glb"]:
		return {"ok": false, "motion_base64": "", "motion_url": "", "format": format_value, "error": "Motion API returned unsupported motion format '%s'." % format_value}
	return {"ok": true, "motion_base64": motion_base64, "motion_url": motion_url, "format": format_value, "error": ""}


func decode_base64(base64_text: String, max_bytes: int = 0) -> Dictionary:
	var clean := base64_text.replace("\n", "").replace("\r", "").replace(" ", "").strip_edges()
	if clean.is_empty():
		return {"ok": false, "bytes": PackedByteArray(), "error": "Base64 payload is empty."}
	var decoded := Marshalls.base64_to_raw(clean)
	if decoded.is_empty():
		return {"ok": false, "bytes": PackedByteArray(), "error": "Base64 payload could not be decoded."}
	var limit := max_bytes if max_bytes > 0 else _max_download_bytes()
	if decoded.size() > limit:
		return {"ok": false, "bytes": PackedByteArray(), "error": "Decoded payload exceeds the configured download limit (%d MB)." % int(limit / (1024 * 1024))}
	return {"ok": true, "bytes": decoded, "error": ""}


func generate_prop(query: String, options: Dictionary = {}) -> Dictionary:
	if not is_enabled():
		return _prop_error(DISABLED_ERROR, true)
	var clean_query := query.strip_edges()
	if clean_query.is_empty():
		return _prop_error("Cloud prop generation requires a non-empty query.", false)
	var config_errors := get_config_errors()
	if not config_errors.is_empty():
		return _prop_error("Cloud provider 'http' is not configured: %s" % "; ".join(config_errors), false)

	var image_request := build_image_request(clean_query, options)
	if not bool(image_request.get("ok", false)):
		return _prop_error(str(image_request.get("error", "Could not build the image request.")), false)
	var image_http := _post_json(
		str(image_request.get("url", "")),
		image_request.get("body", {}) as Dictionary,
		str(_settings.get("image_api_key", "")),
		_max_json_bytes()
	)
	if not bool(image_http.get("ok", false)):
		return _prop_error(str(image_http.get("error", "Image API request failed.")), false)
	var image_parsed := parse_image_response(image_http.get("json", {}))
	if not bool(image_parsed.get("ok", false)):
		return _prop_error(str(image_parsed.get("error", "Image API response was invalid.")), false)
	var image_bytes := PackedByteArray()
	var image_base64_value := str(image_parsed.get("image_base64", ""))
	if not image_base64_value.is_empty():
		var decoded_image := decode_base64(image_base64_value, _max_download_bytes())
		if not bool(decoded_image.get("ok", false)):
			return _prop_error("Image API base64 payload is invalid: %s" % str(decoded_image.get("error", "")), false)
		image_bytes = decoded_image.get("bytes", PackedByteArray())
	else:
		var image_download := _download_bytes(str(image_parsed.get("image_url", "")), _max_download_bytes())
		if not bool(image_download.get("ok", false)):
			return _prop_error("Image download failed: %s" % str(image_download.get("error", "")), false)
		image_bytes = image_download.get("body", PackedByteArray())
	if image_bytes.is_empty():
		return _prop_error("Image API returned an empty image.", false)

	var mesh_request := build_mesh_request(Marshalls.raw_to_base64(image_bytes), options)
	if not bool(mesh_request.get("ok", false)):
		return _prop_error(str(mesh_request.get("error", "Could not build the mesh request.")), false)
	var mesh_http := _post_json(
		str(mesh_request.get("url", "")),
		mesh_request.get("body", {}) as Dictionary,
		str(_settings.get("mesh_api_key", "")),
		_max_json_bytes()
	)
	if not bool(mesh_http.get("ok", false)):
		return _prop_error(str(mesh_http.get("error", "Mesh API request failed.")), false)
	var mesh_parsed := parse_mesh_response(mesh_http.get("json", {}))
	if not bool(mesh_parsed.get("ok", false)):
		return _prop_error(str(mesh_parsed.get("error", "Mesh API response was invalid.")), false)
	var glb_bytes := PackedByteArray()
	var mesh_base64_value := str(mesh_parsed.get("glb_base64", ""))
	if not mesh_base64_value.is_empty():
		var decoded_mesh := decode_base64(mesh_base64_value, _max_download_bytes())
		if not bool(decoded_mesh.get("ok", false)):
			return _prop_error("Mesh API base64 payload is invalid: %s" % str(decoded_mesh.get("error", "")), false)
		glb_bytes = decoded_mesh.get("bytes", PackedByteArray())
	else:
		var mesh_download := _download_bytes(str(mesh_parsed.get("glb_url", "")), _max_download_bytes())
		if not bool(mesh_download.get("ok", false)):
			return _prop_error("Mesh download failed: %s" % str(mesh_download.get("error", "")), false)
		glb_bytes = mesh_download.get("body", PackedByteArray())
	if glb_bytes.is_empty():
		return _prop_error("Mesh API returned an empty GLB.", false)

	var warnings: Array[String] = []
	var has_blendshapes: Variant = mesh_parsed.get("has_blendshapes", null)
	if bool(options.get("auto_rig", false)):
		var rig_base_url := str(_settings.get("rig_base_url", "")).strip_edges()
		if rig_base_url.is_empty():
			warnings.append("Auto-rig was requested but cloud.rig_base_url is not configured; returning the unrigged model.")
		else:
			var rig_request := build_rig_request(Marshalls.raw_to_base64(glb_bytes))
			if not bool(rig_request.get("ok", false)):
				warnings.append("Auto-rig was skipped: %s" % str(rig_request.get("error", "invalid rig configuration")))
			else:
				var rig_http := _post_json(
					str(rig_request.get("url", "")),
					rig_request.get("body", {}) as Dictionary,
					str(_settings.get("rig_api_key", "")),
					_max_json_bytes()
				)
				if not bool(rig_http.get("ok", false)):
					warnings.append("Auto-rig failed: %s Returning the unrigged model." % str(rig_http.get("error", "Rig API request failed.")))
				else:
					var rig_parsed := parse_rig_response(rig_http.get("json", {}))
					if not bool(rig_parsed.get("ok", false)):
						warnings.append("Auto-rig failed: %s Returning the unrigged model." % str(rig_parsed.get("error", "Rig API response was invalid.")))
					else:
						var rig_bytes := PackedByteArray()
						var rig_base64_value := str(rig_parsed.get("glb_base64", ""))
						if not rig_base64_value.is_empty():
							var decoded_rig := decode_base64(rig_base64_value, _max_download_bytes())
							if bool(decoded_rig.get("ok", false)):
								rig_bytes = decoded_rig.get("bytes", PackedByteArray())
						else:
							var rig_download := _download_bytes(str(rig_parsed.get("glb_url", "")), _max_download_bytes())
							if bool(rig_download.get("ok", false)):
								rig_bytes = rig_download.get("body", PackedByteArray())
						if rig_bytes.is_empty():
							warnings.append("Auto-rig failed: the rig API returned no GLB. Returning the unrigged model.")
						else:
							glb_bytes = rig_bytes
							has_blendshapes = rig_parsed.get("has_blendshapes", null)
							if has_blendshapes != null and not bool(has_blendshapes):
								warnings.append("Model has a skeleton but no facial BlendShapes.")
			if has_blendshapes != null and not bool(has_blendshapes) and not _warnings_contain_blendshapes(warnings):
				warnings.append("Model has a skeleton but no facial BlendShapes.")

	var saved := _write_temp_file(glb_bytes, "glb", "assets")
	if not bool(saved.get("ok", false)):
		return _prop_error(str(saved.get("error", "Could not save the generated GLB.")), false)
	var metadata: Dictionary = {
		"license": str(_settings.get("output_license", "CC0-1.0")).strip_edges(),
		"source": "cloud:http:%s" % host_from_url(str(_settings.get("mesh_base_url", ""))),
		"provider_id": get_id(),
		"warnings": warnings.duplicate(),
	}
	if has_blendshapes != null:
		metadata["has_blendshapes"] = bool(has_blendshapes)
	return {
		"ok": true,
		"glb_path": str(saved.get("path", "")),
		"format": "glb",
		"metadata": metadata,
		"cost_usd": _cost_value("prop_cost_usd", 0.05),
		"error": "",
	}


func generate_motion(prompt: String, options: Dictionary = {}) -> Dictionary:
	if not is_enabled():
		return _motion_error(DISABLED_ERROR, true)
	var clean_prompt := prompt.strip_edges()
	if clean_prompt.is_empty():
		return _motion_error("Cloud motion generation requires a non-empty prompt.", false)
	var config_errors := get_motion_config_errors()
	if not config_errors.is_empty():
		return _motion_error("Cloud motion provider is not configured: %s" % "; ".join(config_errors), false)
	var request := build_motion_request(clean_prompt, options)
	if not bool(request.get("ok", false)):
		return _motion_error(str(request.get("error", "Could not build the motion request.")), false)
	var http := _post_json(
		str(request.get("url", "")),
		request.get("body", {}) as Dictionary,
		str(_settings.get("motion_api_key", "")),
		_max_json_bytes()
	)
	if not bool(http.get("ok", false)):
		return _motion_error(str(http.get("error", "Motion API request failed.")), false)
	var parsed := parse_motion_response(http.get("json", {}))
	if not bool(parsed.get("ok", false)):
		return _motion_error(str(parsed.get("error", "Motion API response was invalid.")), false)
	var motion_bytes := PackedByteArray()
	var motion_base64_value := str(parsed.get("motion_base64", ""))
	if not motion_base64_value.is_empty():
		var decoded := decode_base64(motion_base64_value, _max_download_bytes())
		if not bool(decoded.get("ok", false)):
			return _motion_error("Motion API base64 payload is invalid: %s" % str(decoded.get("error", "")), false)
		motion_bytes = decoded.get("bytes", PackedByteArray())
	else:
		var download := _download_bytes(str(parsed.get("motion_url", "")), _max_download_bytes())
		if not bool(download.get("ok", false)):
			return _motion_error("Motion download failed: %s" % str(download.get("error", "")), false)
		motion_bytes = download.get("body", PackedByteArray())
	if motion_bytes.is_empty():
		return _motion_error("Motion API returned an empty motion file.", false)
	var motion_format := str(parsed.get("format", "glb")).strip_edges().to_lower()
	var saved := _write_temp_file(motion_bytes, motion_format, "motions")
	if not bool(saved.get("ok", false)):
		return _motion_error(str(saved.get("error", "Could not save the generated motion.")), false)
	var metadata: Dictionary = {
		"license": str(_settings.get("output_license", "CC0-1.0")).strip_edges(),
		"source": "cloud:http:%s" % host_from_url(str(_settings.get("motion_base_url", ""))),
		"provider_id": get_id(),
		"warnings": [],
	}
	return {
		"ok": true,
		"motion_path": str(saved.get("path", "")),
		"format": motion_format,
		"metadata": metadata,
		"cost_usd": _cost_value("motion_cost_usd", 0.02),
		"error": "",
	}


static func join_url(base_url: String, suffix: String) -> String:
	var trimmed := base_url.strip_edges().trim_suffix("/")
	if suffix.is_empty():
		return trimmed
	if not suffix.begins_with("/"):
		suffix = "/" + suffix
	return trimmed + suffix


static func host_from_url(url: String) -> String:
	var parsed := parse_url_parts(url)
	return str(parsed.get("host", ""))


static func parse_url_parts(url: String) -> Dictionary:
	var regex := RegEx.new()
	regex.compile("^(https?)://([^/:?#]+)(?::([0-9]{1,5}))?([^#]*)$")
	var match_result := regex.search(url.strip_edges())
	if match_result == null:
		return {"ok": false, "error": "Invalid URL."}
	var scheme := match_result.get_string(1).to_lower()
	var host := match_result.get_string(2).to_lower()
	if host.contains("@"):
		return {"ok": false, "error": "URL credentials are not allowed."}
	if host.is_empty():
		return {"ok": false, "error": "URL host is missing."}
	var port := 443 if scheme == "https" else 80
	if not match_result.get_string(3).is_empty():
		port = int(match_result.get_string(3))
	var path := match_result.get_string(4)
	if path.is_empty():
		path = "/"
	elif not path.begins_with("/"):
		path = "/" + path
	return {"ok": true, "scheme": scheme, "host": host, "port": port, "path": path, "tls": scheme == "https", "error": ""}


static func is_allowed_url(url: String) -> bool:
	var parsed := parse_url_parts(url)
	if not bool(parsed.get("ok", false)):
		return false
	if str(parsed.get("scheme", "")) == "https":
		return true
	var host := str(parsed.get("host", ""))
	return host == "127.0.0.1" or host == "localhost" or host == "::1"


func _headers(api_key: String) -> PackedStringArray:
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	var clean_key := api_key.strip_edges()
	if not clean_key.is_empty():
		headers.append("Authorization: Bearer " + clean_key)
	return headers


func _post_json(url: String, body: Dictionary, api_key: String, max_bytes: int) -> Dictionary:
	var headers := _headers(api_key)
	var http := _http_request_sync(
		HTTPClient.METHOD_POST,
		url,
		headers,
		JSON.stringify(body),
		_timeout_ms(),
		max_bytes
	)
	if not bool(http.get("ok", false)):
		return {"ok": false, "status": int(http.get("status", 0)), "json": {}, "error": str(http.get("error", "Cloud API request failed."))}
	var status := int(http.get("status", 0))
	var bytes: PackedByteArray = http.get("body", PackedByteArray())
	var text := bytes.get_string_from_utf8()
	if status < 200 or status >= 300:
		var snippet := text.strip_edges().substr(0, 300)
		return {"ok": false, "status": status, "json": {}, "error": "Cloud API returned HTTP %d. %s" % [status, snippet]}
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {"ok": false, "status": status, "json": {}, "error": "Cloud API returned invalid JSON."}
	return {"ok": true, "status": status, "json": parsed, "error": ""}


func _download_bytes(url: String, max_bytes: int) -> Dictionary:
	if not is_allowed_url(url):
		return {"ok": false, "body": PackedByteArray(), "error": "Download URL must use https:// (http:// is only allowed for localhost/127.0.0.1)."}
	var http := _http_request_sync(
		HTTPClient.METHOD_GET,
		url,
		PackedStringArray(["Accept: */*"]),
		"",
		_timeout_ms(),
		max_bytes
	)
	if not bool(http.get("ok", false)):
		return {"ok": false, "body": PackedByteArray(), "error": str(http.get("error", "Download failed."))}
	var status := int(http.get("status", 0))
	if status < 200 or status >= 300:
		return {"ok": false, "body": PackedByteArray(), "error": "Download returned HTTP %d." % status}
	var body: PackedByteArray = http.get("body", PackedByteArray())
	if body.is_empty():
		return {"ok": false, "body": PackedByteArray(), "error": "Download returned an empty response."}
	return {"ok": true, "body": body, "error": ""}


func _http_request_sync(
	method: int,
	url: String,
	headers: PackedStringArray,
	body: String,
	timeout_ms: int,
	max_bytes: int
) -> Dictionary:
	if not is_allowed_url(url):
		return {"ok": false, "error": "Refusing to call a non-HTTPS or invalid cloud URL.", "status": 0, "body": PackedByteArray()}
	var parsed := parse_url_parts(url)
	if not bool(parsed.get("ok", false)):
		return {"ok": false, "error": str(parsed.get("error", "Invalid cloud URL.")), "status": 0, "body": PackedByteArray()}
	var host := str(parsed.get("host", ""))
	var port := int(parsed.get("port", 443))
	var path := str(parsed.get("path", "/"))
	var use_tls := bool(parsed.get("tls", true))
	var client := HTTPClient.new()
	var tls_options: TLSOptions = TLSOptions.client() if use_tls else null
	var connect_err := client.connect_to_host(host, port, tls_options)
	if connect_err != OK:
		return {"ok": false, "error": "Could not connect to cloud host '%s' (code %d)." % [host, connect_err], "status": 0, "body": PackedByteArray()}
	var deadline := Time.get_ticks_msec() + maxi(timeout_ms, 50)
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
		if status == HTTPClient.STATUS_CANT_RESOLVE or status == HTTPClient.STATUS_CANT_CONNECT or status == HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			client.close()
			return {"ok": false, "error": "Cloud host '%s' could not be reached (status %d)." % [host, status], "status": 0, "body": PackedByteArray()}
		OS.delay_msec(5)
	if not connected:
		client.close()
		return {"ok": false, "error": "Cloud connection timed out after %.1fs." % (float(maxi(timeout_ms, 50)) / 1000.0), "status": 0, "body": PackedByteArray()}
	var request_err := OK
	if method == HTTPClient.METHOD_POST:
		request_err = client.request(HTTPClient.METHOD_POST, path, headers, body)
	else:
		request_err = client.request(HTTPClient.METHOD_GET, path, headers)
	if request_err != OK:
		client.close()
		return {"ok": false, "error": "Cloud request failed to start (code %d)." % request_err, "status": 0, "body": PackedByteArray()}
	var response_code := 0
	var content_length := -1
	var header_received := false
	var body_bytes := PackedByteArray()
	var failed_status := 0
	deadline = Time.get_ticks_msec() + maxi(timeout_ms, 50)
	while Time.get_ticks_msec() < deadline:
		client.poll()
		var status := client.get_status()
		if not header_received and client.has_response():
			response_code = client.get_response_code()
			content_length = client.get_response_body_length()
			header_received = true
			if content_length > max_bytes:
				client.close()
				return {"ok": false, "error": "Cloud response exceeds the configured size limit.", "status": response_code, "body": PackedByteArray()}
			if content_length == 0:
				break
		if not header_received:
			if status in [HTTPClient.STATUS_REQUESTING, HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_BODY]:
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
				if body_bytes.size() > max_bytes:
					client.close()
					return {"ok": false, "error": "Cloud response exceeds the configured size limit.", "status": response_code, "body": PackedByteArray()}
			if content_length >= 0 and body_bytes.size() >= content_length:
				break
			OS.delay_msec(1)
			continue
		if status == HTTPClient.STATUS_CONNECTED:
			if content_length < 0 or body_bytes.size() >= content_length:
				break
			OS.delay_msec(2)
			continue
		if status in [HTTPClient.STATUS_REQUESTING, HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING]:
			OS.delay_msec(2)
			continue
		if status in [HTTPClient.STATUS_DISCONNECTED, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR]:
			if (content_length < 0 and body_bytes.size() > 0) or (content_length >= 0 and body_bytes.size() >= content_length):
				break
			failed_status = status
			break
		OS.delay_msec(2)
	client.close()
	if not header_received:
		if failed_status != 0:
			return {"ok": false, "error": "Cloud request failed (status %d)." % failed_status, "status": 0, "body": PackedByteArray()}
		return {"ok": false, "error": "Cloud request timed out after %.1fs." % (float(maxi(timeout_ms, 50)) / 1000.0), "status": 0, "body": PackedByteArray()}
	if failed_status != 0 and body_bytes.is_empty():
		return {"ok": false, "error": "Cloud response failed (status %d)." % failed_status, "status": response_code, "body": body_bytes}
	return {"ok": true, "error": "", "status": response_code, "body": body_bytes}


func _write_temp_file(bytes: PackedByteArray, extension: String, category: String) -> Dictionary:
	var clean_ext := extension.strip_edges().to_lower()
	if clean_ext not in ["glb", "bvh"]:
		return {"ok": false, "path": "", "error": "Unsupported cloud asset extension: %s" % extension}
	var directory := CACHE_ROOT + category + "/"
	var filename := "cloud_%s_%d_%d.%s" % [category, OS.get_process_id(), Time.get_ticks_usec(), clean_ext]
	var path := directory + filename
	if not _serializer.is_safe_path(path, PackedStringArray([CACHE_ROOT])):
		return {"ok": false, "path": "", "error": "Cloud cache path escaped %s." % CACHE_ROOT}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "path": "", "error": "Could not write cloud cache file: %s" % path}
	file.store_buffer(bytes)
	file.close()
	return {"ok": true, "path": path, "error": ""}


func _prop_error(message: String, disabled: bool) -> Dictionary:
	var result: Dictionary = {
		"ok": false,
		"glb_path": "",
		"format": "glb",
		"metadata": {},
		"cost_usd": 0.0,
		"error": message,
	}
	if disabled:
		result["disabled"] = true
	return result


func _motion_error(message: String, disabled: bool) -> Dictionary:
	var result: Dictionary = {
		"ok": false,
		"motion_path": "",
		"format": "glb",
		"metadata": {},
		"cost_usd": 0.0,
		"error": message,
	}
	if disabled:
		result["disabled"] = true
	return result


func _warnings_contain_blendshapes(warnings: Array[String]) -> bool:
	for warning in warnings:
		if warning.to_lower().contains("blendshapes"):
			return true
	return false


func _timeout_ms() -> int:
	return int(clampf(_to_float(_settings.get("timeout_sec", 120.0), 120.0), 1.0, 600.0) * 1000.0)


func _max_download_bytes() -> int:
	var megabytes := clampf(_to_float(_settings.get("max_download_mb", 80.0), 80.0), 1.0, 1024.0)
	return int(megabytes * 1024.0 * 1024.0)


func _max_json_bytes() -> int:
	return maxi(_max_download_bytes() * 2, 8 * 1024 * 1024)


func _cost_value(key: String, fallback: float) -> float:
	return maxf(_to_float(_settings.get(key, fallback), fallback), 0.0)


func _to_float(value: Variant, fallback: float) -> float:
	if value is int or value is float:
		return float(value)
	if value is String and str(value).strip_edges().is_valid_float():
		return float(str(value))
	return fallback


func _coerce_setting(key: String, value: Variant) -> Variant:
	match key:
		"enabled":
			if value is bool:
				return value
			return str(value).strip_edges().to_lower() in ["1", "true", "yes", "on"]
		"timeout_sec":
			return clampf(_to_float(value, 120.0), 1.0, 600.0)
		"prop_cost_usd":
			return maxf(_to_float(value, 0.05), 0.0)
		"motion_cost_usd":
			return maxf(_to_float(value, 0.02), 0.0)
		"max_download_mb":
			return clampf(_to_float(value, 80.0), 1.0, 1024.0)
		"output_license":
			var license := str(value).strip_edges()
			return license if not license.is_empty() else "CC0-1.0"
		_:
			return str(value).strip_edges()


func _as_dictionary(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	if raw is String or raw is StringName:
		var parsed: Variant = JSON.parse_string(str(raw))
		if parsed is Dictionary:
			return parsed
	return {}
