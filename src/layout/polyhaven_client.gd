class_name PolyHavenClient
extends RefCounted
## Synchronous (MCP-safe) Poly Haven CC0 client with a local metadata cache.
##
## Parsing is exposed through parse_assets_response()/parse_files_response() so
## automated tests can use local JSON fixtures without network access.

const BASE_URL := "https://api.polyhaven.com"
const LICENSE := "CC0-1.0"
const SOURCE_PREFIX := "https://polyhaven.com/a/"
const CACHE_ROOT := "user://catalog/polyhaven/"
const ASSET_TYPES := ["models", "textures", "hdris"]
const MAX_DOWNLOAD_BYTES := 80 * 1024 * 1024
const MAX_RESPONSE_BYTES := 8 * 1024 * 1024
const ALLOWED_FILE_EXTENSIONS := ["glb", "gltf", "bin", "jpg", "jpeg", "png", "hdr", "exr", "webp", "tga", "ktx2"]
const MODEL_FORMAT_PRIORITY := ["glb", "gltf"]
const RESOLUTION_PRIORITY := ["2k", "1k", "0.5k", "4k", "8k", "16k"]

var base_url: String = BASE_URL
var cache_root: String = CACHE_ROOT
var cache_ttl_seconds: float = 86400.0
var timeout_ms: int = 15000
var max_download_bytes: int = MAX_DOWNLOAD_BYTES
var use_cache: bool = true
var allow_stale_cache: bool = false


func search_assets(query: String, asset_type: String = "models") -> Dictionary:
	var normalized_type := asset_type.strip_edges().to_lower()
	if normalized_type not in ASSET_TYPES:
		return {
			"ok": false,
			"items": [],
			"error": "Invalid Poly Haven asset type '%s'." % asset_type,
			"valid_values": ASSET_TYPES.duplicate(),
		}
	var cached := _read_cache(normalized_type)
	var raw_data: Dictionary = {}
	var stale := false
	if use_cache and not cached.is_empty() and float(cached.get("age", INF)) <= cache_ttl_seconds:
		raw_data = cached.get("data", {})
	else:
		var response := _http_get_bytes("%s/assets?t=%s" % [base_url.trim_suffix("/"), normalized_type], MAX_RESPONSE_BYTES)
		if bool(response.get("ok", false)):
			var parsed = JSON.parse_string((response.get("body", PackedByteArray()) as PackedByteArray).get_string_from_utf8())
			if parsed is Dictionary:
				raw_data = parsed
				_write_cache(normalized_type, raw_data)
			else:
				return {"ok": false, "items": [], "error": "Poly Haven returned invalid JSON for assets?t=%s." % normalized_type}
		elif allow_stale_cache and not cached.is_empty():
			raw_data = cached.get("data", {})
			stale = true
		else:
			return {
				"ok": false,
				"items": [],
				"error": "%s (asset type: %s)" % [str(response.get("error", "Poly Haven request failed.")), normalized_type],
			}
	var items := parse_assets_response(raw_data, query, normalized_type)
	return {
		"ok": true,
		"items": items,
		"error": "",
		"cached": use_cache and not stale and not cached.is_empty(),
		"stale": stale,
		"count": items.size(),
	}


func get_files(asset_id: String, asset_type: String = "auto") -> Dictionary:
	var safe_id := asset_id.strip_edges()
	if not _is_safe_asset_id(safe_id):
		return {"ok": false, "error": "Invalid Poly Haven asset id.", "asset_id": asset_id}
	var response := _http_get_bytes("%s/files/%s" % [base_url.trim_suffix("/"), safe_id], MAX_RESPONSE_BYTES)
	if not bool(response.get("ok", false)):
		return {"ok": false, "error": str(response.get("error", "Poly Haven files request failed.")), "asset_id": safe_id}
	var parsed = JSON.parse_string((response.get("body", PackedByteArray()) as PackedByteArray).get_string_from_utf8())
	if not (parsed is Dictionary):
		return {"ok": false, "error": "Poly Haven returned invalid JSON for files/%s." % safe_id, "asset_id": safe_id}
	var files: Dictionary = parse_files_response(parsed, asset_type)
	if not bool(files.get("ok", false)):
		files["asset_id"] = safe_id
		return files
	files["asset_id"] = safe_id
	files["license"] = LICENSE
	files["source"] = SOURCE_PREFIX + safe_id
	files["source_url"] = SOURCE_PREFIX + safe_id
	return files


func download_asset(asset_id: String, file_url: String, dest_dir: String = "", includes: Array = []) -> Dictionary:
	var safe_id := asset_id.strip_edges()
	if not _is_safe_asset_id(safe_id):
		return {"ok": false, "error": "Invalid Poly Haven asset id.", "path": "", "bytes": 0}
	if dest_dir.strip_edges().is_empty():
		dest_dir = cache_root + safe_id + "/"
	var target_dir := dest_dir.strip_edges()
	if not target_dir.ends_with("/"):
		target_dir += "/"
	var serializer := ProjectSerializer.new()
	if not serializer.is_safe_path(target_dir, PackedStringArray([cache_root])):
		return {"ok": false, "error": "Download destination must stay under %s." % cache_root, "path": "", "bytes": 0, "valid_values": [cache_root]}
	if not _is_allowed_download_url(file_url):
		return {"ok": false, "error": "Poly Haven download URL must be an HTTPS polyhaven.com/polyhaven.org URL.", "path": "", "bytes": 0}
	var filename := _safe_filename_from_url(file_url)
	if filename.is_empty() or not _is_allowed_asset_filename(filename):
		return {"ok": false, "error": "Unsafe or unsupported asset file name: %s" % file_url, "path": "", "bytes": 0}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target_dir))
	var primary_path := target_dir + filename
	if not serializer.is_safe_path(primary_path, PackedStringArray([cache_root])):
		return {"ok": false, "error": "Resolved asset path escapes the Poly Haven cache.", "path": "", "bytes": 0}
	var downloaded: Array[String] = []
	var primary := _download_to_file(file_url, primary_path, max_download_bytes)
	if not bool(primary.get("ok", false)):
		return primary
	downloaded.append(primary_path)
	var include_results: Array = []
	for include_variant in includes:
		if not (include_variant is Dictionary):
			_cleanup_files(downloaded)
			return {"ok": false, "error": "Invalid include entry from Poly Haven.", "path": "", "bytes": 0}
		var include: Dictionary = include_variant
		var relative_path := str(include.get("path", "")).replace("\\", "/")
		var include_url := str(include.get("url", ""))
		if relative_path.is_empty() or relative_path.begins_with("/") or relative_path.contains("..") or relative_path.contains("://") or relative_path.contains("\u0000"):
			_cleanup_files(downloaded)
			return {"ok": false, "error": "Unsafe include path in Poly Haven asset: %s" % relative_path, "path": "", "bytes": 0}
		if not _is_allowed_download_url(include_url):
			_cleanup_files(downloaded)
			return {"ok": false, "error": "Poly Haven include URL is not allowed: %s" % include_url, "path": "", "bytes": 0}
		var include_path := target_dir + relative_path
		if not serializer.is_safe_path(include_path, PackedStringArray([cache_root])):
			_cleanup_files(downloaded)
			return {"ok": false, "error": "Poly Haven include path escapes the cache.", "path": "", "bytes": 0}
		var include_name := include_path.get_file()
		if include_name.is_empty() or not _is_allowed_asset_filename(include_name):
			_cleanup_files(downloaded)
			return {"ok": false, "error": "Unsupported Poly Haven include file: %s" % relative_path, "path": "", "bytes": 0}
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(include_path.get_base_dir()))
		var include_result := _download_to_file(include_url, include_path, max_download_bytes)
		if not bool(include_result.get("ok", false)):
			_cleanup_files(downloaded)
			return include_result
		downloaded.append(include_path)
		include_results.append({"path": include_path, "bytes": int(include_result.get("bytes", 0)), "source_url": include_url})
	var primary_bytes := int(primary.get("bytes", 0))
	return {
		"ok": true,
		"error": "",
		"path": primary_path,
		"bytes": primary_bytes,
		"asset_id": safe_id,
		"files": include_results,
		"license": LICENSE,
		"source": SOURCE_PREFIX + safe_id,
	}


static func parse_assets_response(raw: Dictionary, query: String = "", asset_type: String = "models") -> Array:
	var tokens := _tokenize(query)
	var scored: Array = []
	for id_variant in raw.keys():
		var id := str(id_variant)
		var entry: Variant = raw[id_variant]
		if not (entry is Dictionary):
			continue
		var item := _asset_item(id, entry, asset_type)
		if tokens.is_empty():
			scored.append({"score": 0, "item": item})
			continue
		var score := 0
		var name := str(item.get("name", "")).to_lower()
		var tags: Array = item.get("tags", [])
		var categories: Array = item.get("categories", [])
		var matched_all := true
		for token in tokens:
			if token in name:
				score += 3
			elif _array_contains_token(tags, token):
				score += 2
			elif _array_contains_token(categories, token):
				score += 1
			else:
				matched_all = false
				break
		if matched_all:
			scored.append({"score": score, "item": item})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("score", 0)) != int(b.get("score", 0)):
			return int(a.get("score", 0)) > int(b.get("score", 0))
		var a_name := str((a.get("item", {}) as Dictionary).get("name", "")).to_lower()
		var b_name := str((b.get("item", {}) as Dictionary).get("name", "")).to_lower()
		if a_name != b_name:
			return a_name < b_name
		return str((a.get("item", {}) as Dictionary).get("id", "")) < str((b.get("item", {}) as Dictionary).get("id", ""))
	)
	var items: Array = []
	for entry in scored:
		items.append((entry as Dictionary).get("item", {}))
	return items


static func parse_files_response(files: Dictionary, asset_type: String = "auto") -> Dictionary:
	if files.is_empty():
		return {"ok": false, "error": "Poly Haven files response is empty."}
	var resolved_type := asset_type.strip_edges().to_lower()
	if resolved_type.is_empty() or resolved_type == "auto":
		resolved_type = _infer_asset_type(files)
	if resolved_type == "models":
		return _parse_model_files(files)
	if resolved_type == "textures":
		return _parse_texture_files(files)
	if resolved_type == "hdris":
		return _parse_hdri_files(files)
	return {
		"ok": false,
		"error": "Could not infer Poly Haven asset type from the files response.",
		"valid_values": ASSET_TYPES.duplicate(),
	}


static func dimensions_mm_to_godot_bounding_box(dimensions_mm: Array) -> Array:
	# Poly Haven's API dimensions are millimetres in Blender axes [X, Y(depth), Z(up)].
	# Godot is Y-up, so the metric bounding box is [X, Z(up), Y(depth)] / 1000.
	if dimensions_mm.size() < 3:
		return [0.5, 0.5, 0.5]
	var x := maxf(float(dimensions_mm[0]) / 1000.0, 0.01)
	var y := maxf(float(dimensions_mm[2]) / 1000.0, 0.01)
	var z := maxf(float(dimensions_mm[1]) / 1000.0, 0.01)
	return [x, y, z]


func _http_get_bytes(url: String, max_bytes: int) -> Dictionary:
	if not _is_allowed_api_url(url):
		return {"ok": false, "error": "Poly Haven API URL must use HTTPS (or loopback HTTP for local testing)."}
	var request := _http_request(url, "", max_bytes, "")
	return request


func _download_to_file(url: String, path: String, max_bytes: int) -> Dictionary:
	var request := _http_request(url, path, max_bytes, path)
	if not bool(request.get("ok", false)):
		return request
	return {"ok": true, "error": "", "path": path, "bytes": int(request.get("bytes", 0))}


func _http_request(url: String, output_path: String, max_bytes: int, _same_path: String) -> Dictionary:
	var parsed := _parse_http_url(url)
	if parsed.is_empty():
		return {"ok": false, "error": "Invalid URL: %s" % url}
	var host := str(parsed.get("host", ""))
	var port := int(parsed.get("port", 443))
	var use_tls := bool(parsed.get("tls", true))
	var path := str(parsed.get("path", "/"))
	if path.is_empty():
		path = "/"
	var client := HTTPClient.new()
	var tls_options: TLSOptions = TLSOptions.client() if use_tls else null
	var connect_err := client.connect_to_host(host, port, tls_options)
	if connect_err != OK:
		client.close()
		return {"ok": false, "error": "Failed to connect to Poly Haven host (code %d)." % connect_err}
	var deadline := Time.get_ticks_msec() + maxi(timeout_ms, 50)
	var connected := false
	while Time.get_ticks_msec() < deadline:
		client.poll()
		var status := client.get_status()
		if status == HTTPClient.STATUS_CONNECTED:
			connected = true
			break
		if status in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]:
			OS.delay_msec(5)
			continue
		if status in [HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR, HTTPClient.STATUS_CONNECTION_ERROR]:
			client.close()
			return {"ok": false, "error": "Poly Haven host could not be reached (status %d)." % status}
		OS.delay_msec(5)
	if not connected:
		client.close()
		return {"ok": false, "error": "Poly Haven connection timed out after %.1fs." % (float(timeout_ms) / 1000.0)}
	var headers := PackedStringArray(["Accept: application/json, */*", "User-Agent: max-animation-maker/1.0"])
	var request_err := client.request(HTTPClient.METHOD_GET, path, headers)
	if request_err != OK:
		client.close()
		return {"ok": false, "error": "Poly Haven request failed to start (code %d)." % request_err}
	var response_code := 0
	var content_length := -1
	var response_started := false
	var body := PackedByteArray()
	var total_written := 0
	var file: FileAccess = null
	if not output_path.is_empty():
		file = FileAccess.open(output_path, FileAccess.WRITE)
		if file == null:
			client.close()
			return {"ok": false, "error": "Could not open download destination: %s" % output_path}
	var completed := false
	deadline = Time.get_ticks_msec() + maxi(timeout_ms, 50)
	while Time.get_ticks_msec() < deadline:
		client.poll()
		var status := client.get_status()
		if not response_started and client.has_response():
			response_code = client.get_response_code()
			content_length = client.get_response_body_length()
			response_started = true
			if content_length > max_bytes:
				client.close()
				if file != null:
					file.close()
				if not output_path.is_empty():
					_remove_file(output_path)
				return {"ok": false, "error": "Poly Haven response exceeds the %d byte limit." % max_bytes}
		if response_started and status == HTTPClient.STATUS_BODY:
			var chunk := client.read_response_body_chunk()
			if chunk.size() > 0:
				if file != null:
					file.store_buffer(chunk)
					total_written += chunk.size()
				else:
					body.append_array(chunk)
				if (file != null and total_written > max_bytes) or (file == null and body.size() > max_bytes):
					client.close()
					if file != null:
						file.close()
					if not output_path.is_empty():
						_remove_file(output_path)
					return {"ok": false, "error": "Poly Haven response exceeds the %d byte limit." % max_bytes}
			if content_length >= 0:
				var received := total_written if file != null else body.size()
				if received >= content_length:
					completed = true
					break
			OS.delay_msec(1)
			continue
		if response_started and status == HTTPClient.STATUS_CONNECTED:
			var received := total_written if file != null else body.size()
			if content_length < 0 or received >= content_length:
				completed = true
				break
			OS.delay_msec(2)
			continue
		if status in [HTTPClient.STATUS_REQUESTING, HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING]:
			OS.delay_msec(2)
			continue
		if status in [HTTPClient.STATUS_DISCONNECTED, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR]:
			if response_started and (content_length < 0 or (total_written if file != null else body.size()) >= content_length):
				completed = true
			break
		OS.delay_msec(2)
	client.close()
	if file != null:
		file.close()
	if not response_started:
		if not output_path.is_empty():
			_remove_file(output_path)
		return {"ok": false, "error": "Poly Haven request timed out after %.1fs." % (float(timeout_ms) / 1000.0)}
	if not completed:
		if not output_path.is_empty():
			_remove_file(output_path)
		return {"ok": false, "error": "Poly Haven response was interrupted or timed out."}
	if response_code < 200 or response_code >= 300:
		var error_text := ""
		if file == null:
			error_text = body.get_string_from_utf8().substr(0, 300)
		else:
			_remove_file(output_path)
		return {"ok": false, "error": "Poly Haven API returned HTTP %d. %s" % [response_code, error_text.strip_edges()]}
	if file != null:
		return {"ok": true, "error": "", "status": response_code, "bytes": total_written, "path": output_path}
	return {"ok": true, "error": "", "status": response_code, "bytes": body.size(), "body": body}


static func _asset_item(id: String, entry: Dictionary, asset_type: String) -> Dictionary:
	var tags: Array = entry.get("tags", []) if entry.get("tags", []) is Array else []
	var categories: Array = entry.get("categories", []) if entry.get("categories", []) is Array else []
	var item := {
		"id": id,
		"name": str(entry.get("name", id)),
		"type": asset_type,
		"categories": categories.duplicate(),
		"tags": tags.duplicate(),
		"thumbnail_url": str(entry.get("thumbnail_url", "")),
		"source_url": SOURCE_PREFIX + id,
		"license": LICENSE,
	}
	if entry.get("dimensions", null) is Array and (entry.get("dimensions") as Array).size() == 3:
		item["dimensions_mm"] = (entry["dimensions"] as Array).duplicate()
	if entry.has("download_count"):
		item["download_count"] = int(entry.get("download_count", 0))
	if entry.has("description"):
		item["description"] = str(entry.get("description", ""))
	return item


static func _parse_model_files(files: Dictionary) -> Dictionary:
	for format_name in MODEL_FORMAT_PRIORITY:
		if not files.has(format_name) or not (files[format_name] is Dictionary):
			continue
		var resolution_map: Dictionary = files[format_name]
		var resolution := _select_resolution(resolution_map)
		if resolution.is_empty() or not (resolution_map[resolution] is Dictionary):
			continue
		var entry: Dictionary = resolution_map[resolution]
		var format_entry: Dictionary = entry
		if entry.get(format_name, null) is Dictionary:
			format_entry = entry[format_name]
		var url := str(format_entry.get("url", ""))
		if url.is_empty():
			continue
		var includes: Array = []
		var include_map: Variant = entry.get("include", null)
		if include_map == null and format_entry.get("include", null) is Dictionary:
			include_map = format_entry.get("include")
		if include_map is Dictionary:
			for include_path_variant in (include_map as Dictionary).keys():
				var include_path := str(include_path_variant)
				var include_entry: Variant = (include_map as Dictionary)[include_path_variant]
				if not (include_entry is Dictionary):
					continue
				includes.append({
					"path": include_path,
					"url": str((include_entry as Dictionary).get("url", "")),
					"size": int((include_entry as Dictionary).get("size", 0)),
					"md5": str((include_entry as Dictionary).get("md5", "")),
				})
		var file_name := _safe_filename_from_url(url)
		if file_name.is_empty():
			continue
		return {
			"ok": true,
			"error": "",
			"asset_type": "models",
			"format": format_name,
			"resolution": resolution,
			"file_url": url,
			"url": url,
			"file_name": file_name,
			"include": includes,
			"license": LICENSE,
		}
	return {
		"ok": false,
		"error": "No glb/gltf model file is available. Poly Haven blend/fbx files are intentionally not used.",
		"asset_type": "models",
		"valid_values": ["glb", "gltf"],
	}


static func _parse_texture_files(files: Dictionary) -> Dictionary:
	var preferred_keys := ["Diffuse", "diff", "diffuse", "Color", "col", "Rough", "rough", "arm", "nor_gl", "nor_dx"]
	for key in preferred_keys:
		if not files.has(key) or not (files[key] is Dictionary):
			continue
		var resolution_map: Dictionary = files[key]
		var resolution := _select_resolution(resolution_map)
		if resolution.is_empty():
			continue
		var entry: Dictionary = resolution_map[resolution]
		for format_name in ["jpg", "png", "exr"]:
			if entry.get(format_name, null) is Dictionary:
				var format_entry: Dictionary = entry[format_name]
				var url := str(format_entry.get("url", ""))
				if not url.is_empty():
					return {
						"ok": true,
						"error": "",
						"asset_type": "textures",
						"format": format_name,
						"resolution": resolution,
						"file_url": url,
						"url": url,
						"file_name": _safe_filename_from_url(url),
						"map": key,
						"license": LICENSE,
					}
		if entry.get("url", null) is String:
			var url := str(entry.get("url", ""))
			return {
				"ok": true,
				"error": "",
				"asset_type": "textures",
				"format": _extension_from_url(url),
				"resolution": resolution,
				"file_url": url,
				"url": url,
				"file_name": _safe_filename_from_url(url),
				"map": key,
				"license": LICENSE,
			}
	return {"ok": false, "error": "No usable texture map URL was found.", "asset_type": "textures"}


static func _parse_hdri_files(files: Dictionary) -> Dictionary:
	if not (files.get("hdri", null) is Dictionary):
		return {"ok": false, "error": "No HDRI resolution map was found.", "asset_type": "hdris"}
	var resolution_map: Dictionary = files["hdri"]
	var resolution := _select_resolution(resolution_map)
	if resolution.is_empty() or not (resolution_map[resolution] is Dictionary):
		return {"ok": false, "error": "No usable HDRI resolution was found.", "asset_type": "hdris"}
	var entry: Dictionary = resolution_map[resolution]
	for format_name in ["hdr", "exr"]:
		if entry.get(format_name, null) is Dictionary:
			var url := str((entry[format_name] as Dictionary).get("url", ""))
			if not url.is_empty():
				return {
					"ok": true,
					"error": "",
					"asset_type": "hdris",
					"format": format_name,
					"resolution": resolution,
					"file_url": url,
					"url": url,
					"file_name": _safe_filename_from_url(url),
					"license": LICENSE,
				}
	return {"ok": false, "error": "No usable HDRI file URL was found.", "asset_type": "hdris"}


static func _infer_asset_type(files: Dictionary) -> String:
	if files.has("hdri"):
		return "hdris"
	if files.has("glb"):
		return "models"
	if files.has("gltf"):
		if files.has("Displacement") or files.has("rough_ao") or files.has("mtlx"):
			return "textures"
		return "models"
	if files.has("fbx") or files.has("usd") or files.has("blend"):
		return "models"
	if files.has("Diffuse") or files.has("Rough") or files.has("nor_gl"):
		return "textures"
	return ""


static func _select_resolution(map: Dictionary) -> String:
	for candidate in RESOLUTION_PRIORITY:
		if map.has(candidate):
			return candidate
	var available: Array = []
	for key in map.keys():
		var text := str(key).to_lower().trim_suffix("k")
		if text.is_valid_float():
			available.append({"key": str(key), "value": float(text)})
	available.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("value", 0.0)) < float(b.get("value", 0.0)))
	if available.is_empty():
		return ""
	for entry in available:
		if float(entry.get("value", 0.0)) <= 2.0:
			return str(entry.get("key", ""))
	return str((available[0] as Dictionary).get("key", ""))


static func _is_safe_asset_id(value: String) -> bool:
	if value.is_empty() or value.length() > 128:
		return false
	for i in range(value.length()):
		var c := value.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or c == 45
		if not ok:
			return false
	return true


static func _is_allowed_api_url(url: String) -> bool:
	var parsed := _parse_http_url(url)
	if parsed.is_empty():
		return false
	var host := str(parsed.get("host", "")).to_lower()
	var use_tls := bool(parsed.get("tls", true))
	if use_tls and (host == "polyhaven.com" or host.ends_with(".polyhaven.com") or host == "polyhaven.org" or host.ends_with(".polyhaven.org")):
		return true
	if not use_tls and (host == "127.0.0.1" or host == "localhost" or host == "[::1]"):
		return true
	return false


static func _is_allowed_download_url(url: String) -> bool:
	var parsed := _parse_http_url(url)
	if parsed.is_empty() or not bool(parsed.get("tls", false)):
		return false
	var host := str(parsed.get("host", "")).to_lower()
	return host == "polyhaven.com" or host.ends_with(".polyhaven.com") or host == "polyhaven.org" or host.ends_with(".polyhaven.org")


static func _parse_http_url(url: String) -> Dictionary:
	var trimmed := url.strip_edges()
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
	var path := "/" if slash < 0 else rest.substr(slash)
	if host_port.is_empty() or host_port.contains(" ") or host_port.contains("@"):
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


static func _safe_filename_from_url(url: String) -> String:
	var parsed := _parse_http_url(url)
	if parsed.is_empty():
		return ""
	var path := str(parsed.get("path", ""))
	var query_index := path.find("?")
	if query_index >= 0:
		path = path.substr(0, query_index)
	var name := path.get_file()
	if name.is_empty() or name == "." or name == ".." or name.contains("\\"):
		return ""
	return name


static func _is_allowed_asset_filename(file_name: String) -> bool:
	var ext := file_name.get_extension().to_lower()
	return ext in ALLOWED_FILE_EXTENSIONS


static func _extension_from_url(url: String) -> String:
	var name := _safe_filename_from_url(url)
	return name.get_extension().to_lower()


static func _tokenize(value: String) -> Array:
	var tokens: Array = []
	var current := ""
	for i in range(value.length()):
		var c := value.unicode_at(i)
		if (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95:
			current += value.substr(i, 1).to_lower()
		elif not current.is_empty():
			tokens.append(current)
			current = ""
	if not current.is_empty():
		tokens.append(current)
	return tokens


static func _array_contains_token(values: Array, token: String) -> bool:
	for value in values:
		var text := str(value).to_lower()
		if token in text or text in token:
			return true
	return false


func _read_cache(asset_type: String) -> Dictionary:
	if not FileAccess.file_exists(_cache_path(asset_type)):
		return {}
	var file := FileAccess.open(_cache_path(asset_type), FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return {}
	var data: Variant = (parsed as Dictionary).get("data", null)
	if not (data is Dictionary):
		return {}
	var fetched_at := float((parsed as Dictionary).get("fetched_at", 0.0))
	var age := maxf(Time.get_unix_time_from_system() - fetched_at, 0.0)
	return {"data": data, "fetched_at": fetched_at, "age": age}


func _write_cache(asset_type: String, raw_data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cache_root))
	var file := FileAccess.open(_cache_path(asset_type), FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({
		"fetched_at": Time.get_unix_time_from_system(),
		"data": raw_data,
	}, "\t"))
	file.close()


func _cache_path(asset_type: String) -> String:
	return cache_root.trim_suffix("/") + "/cache_%s.json" % asset_type


func _cleanup_files(paths: Array) -> void:
	for path_variant in paths:
		_remove_file(str(path_variant))


static func _remove_file(path: String) -> void:
	if path.is_empty():
		return
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
