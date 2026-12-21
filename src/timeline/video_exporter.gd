class_name VideoExporter
extends Node
## Deterministic frame-by-frame MP4 exporter backed by the external FFmpeg binary.
## Frames are streamed to ffmpeg stdin as raw RGBA with an optional mixed audio track.

const RESOLUTIONS := {"720p": Vector2i(1280, 720), "1080p": Vector2i(1920, 1080)}
const FPS_OPTIONS := [24, 30]
const QUALITY_PRESETS := ["draft", "standard", "high"]
const RENDERS_ROOT := "user://renders/"
const QUALITY_SETTINGS := {
	"draft": {"preset": "faster", "crf": 28},
	"standard": {"preset": "medium", "crf": 23},
	"high": {"preset": "slow", "crf": 17},
}
const FFMPEG_TIMEOUT_MS := 180000

var _serializer: ProjectSerializer = ProjectSerializer.new()


static func resolve_ffmpeg_path() -> String:
	var env_path := OS.get_environment("STUDIO_FFMPEG").strip_edges()
	if not env_path.is_empty() and ProjectSerializer.is_safe_process_argument(env_path):
		if FileAccess.file_exists(env_path) or _command_works(env_path):
			return env_path
	var bundled := "res://tools/ffmpeg/ffmpeg"
	if FileAccess.file_exists(bundled):
		return ProjectSettings.globalize_path(bundled)
	var executable_dir := OS.get_executable_path().get_base_dir()
	for candidate_name in ["ffmpeg", "ffmpeg.exe", "tools/ffmpeg/ffmpeg", "tools/ffmpeg/ffmpeg.exe"]:
		var candidate := executable_dir.path_join(candidate_name)
		if FileAccess.file_exists(candidate):
			return candidate
	if _command_works("ffmpeg"):
		return "ffmpeg"
	return ""


static func _command_works(command: String) -> bool:
	var output: Array = []
	var code := OS.execute(command, PackedStringArray(["-version"]), output, true)
	return code == 0


static func parse_resolution(value: Variant) -> Vector2i:
	if value is String:
		var key := str(value).strip_edges().to_lower()
		if RESOLUTIONS.has(key):
			return RESOLUTIONS[key]
		return Vector2i.ZERO
	if value is Vector2i:
		return value if value.x > 0 and value.y > 0 else Vector2i.ZERO
	if value is Vector2:
		return Vector2i(int(value.x), int(value.y)) if value.x > 0 and value.y > 0 else Vector2i.ZERO
	if value is Array and (value as Array).size() == 2:
		var arr: Array = value
		if (arr[0] is int or arr[0] is float) and (arr[1] is int or arr[1] is float):
			var w := int(arr[0])
			var h := int(arr[1])
			if w > 0 and h > 0:
				return Vector2i(w, h)
	return Vector2i.ZERO


func render_frames_async(
	frame_provider: Callable,
	total_frames: int,
	fps: int,
	size: Vector2i,
	output_path: String,
	audio_inputs: Array = [],
	quality: String = "standard",
	progress_cb: Callable = Callable(),
	yield_cb: Callable = Callable()
) -> Dictionary:
	if not frame_provider.is_valid():
		return {"ok": false, "error": "frame_provider Callable is invalid."}
	if total_frames <= 0:
		return {"ok": false, "error": "total_frames must be greater than zero."}
	if fps <= 0:
		return {"ok": false, "error": "fps must be greater than zero."}
	if size.x <= 0 or size.y <= 0:
		return {"ok": false, "error": "Render size must be positive."}
	if quality not in QUALITY_PRESETS:
		return {
			"ok": false,
			"error": "Invalid quality '%s'. Valid: %s" % [quality, ", ".join(QUALITY_PRESETS)],
			"valid_values": QUALITY_PRESETS.duplicate(),
		}
	if not _serializer.is_safe_path(output_path, PackedStringArray([RENDERS_ROOT])):
		return {
			"ok": false,
			"error": "Output path must stay under user://renders/: %s" % output_path,
			"valid_values": [RENDERS_ROOT],
		}
	if not ProjectSerializer.is_safe_process_argument(output_path):
		return {
			"ok": false,
			"error": "Output path contains characters that are unsafe for the render process.",
			"valid_values": [RENDERS_ROOT],
		}
	var ffmpeg := resolve_ffmpeg_path()
	if ffmpeg.is_empty():
		return {
			"ok": false,
			"error": "FFmpeg was not found. Set STUDIO_FFMPEG, add tools/ffmpeg/ffmpeg, or install ffmpeg on PATH.",
		}
	var audio_specs: Array = []
	for item in audio_inputs:
		if not (item is Dictionary):
			return {"ok": false, "error": "audio_inputs entries must be dictionaries with path/start_sec/volume/loop."}
		var spec: Dictionary = item
		var raw_path := str(spec.get("path", "")).strip_edges()
		if raw_path.is_empty():
			return {"ok": false, "error": "Audio input path is required."}
		if not FileAccess.file_exists(raw_path):
			return {
				"ok": false,
				"error": "Audio input file not found: %s" % raw_path,
				"valid_values": [],
			}
		if not ProjectSerializer.is_safe_process_argument(raw_path):
			return {
				"ok": false,
				"error": "Audio input path contains characters that are unsafe for the render process: %s" % raw_path,
				"valid_values": [],
			}
		var start_sec := float(spec.get("start_sec", 0.0))
		var volume := float(spec.get("volume", 1.0))
		var loop := bool(spec.get("loop", false))
		if start_sec < 0.0:
			return {"ok": false, "error": "Audio input start_sec cannot be negative."}
		if not is_finite(volume):
			return {"ok": false, "error": "Audio input volume must be a finite number."}
		audio_specs.append({
			"path": ProjectSettings.globalize_path(raw_path) if raw_path.begins_with("res://") or raw_path.begins_with("user://") else raw_path,
			"start_sec": start_sec,
			"volume": clampf(volume, 0.0, 4.0),
			"loop": loop,
		})

	var absolute_output := ProjectSettings.globalize_path(output_path)
	DirAccess.make_dir_recursive_absolute(absolute_output.get_base_dir())
	var total_duration := float(total_frames) / float(fps)
	var args := _build_ffmpeg_args("pipe:0", total_duration, fps, size, audio_specs, quality, absolute_output)

	# Preferred path: stream raw RGBA frames directly into ffmpeg stdin.
	var pipe_result := OS.execute_with_pipe(ffmpeg, args, true)
	if not pipe_result.is_empty() and pipe_result.has("stdio") and pipe_result.get("stdio") != null:
		return await _render_through_pipe(
			frame_provider, total_frames, fps, size, output_path, absolute_output,
			pipe_result, progress_cb, yield_cb
		)

	# Fallback: write a temporary rawvideo file, then let ffmpeg read it synchronously.
	return await _render_through_temp_file(
		frame_provider, total_frames, fps, size, output_path, absolute_output,
		ffmpeg, total_duration, audio_specs, quality, progress_cb, yield_cb
	)


func render_project_async(stage_director: Variant, opts: Dictionary) -> Dictionary:
	if stage_director == null:
		return {"ok": false, "error": "StageDirector is null."}
	if not stage_director.has_method("prepare_beat"):
		return {"ok": false, "error": "stage_director does not look like a StageDirector."}
	var synthetic_frame_provider := Callable()
	var frame_provider_value: Variant = opts.get("frame_provider", null)
	if frame_provider_value is Callable:
		synthetic_frame_provider = frame_provider_value
	if DisplayServer.get_name() == "headless" and not synthetic_frame_provider.is_valid():
		return {"ok": false, "error": "Video rendering requires a display; headless mode has no renderable stage viewport."}
	var project: Dictionary = stage_director.studio_core.project_state if stage_director.studio_core != null else {}
	var beats_value: Variant = project.get("beats", [])
	if not (beats_value is Array) or (beats_value as Array).is_empty():
		return {"ok": false, "error": "Project has no Beats to render."}
	var beats: Array = (beats_value as Array).duplicate(true)
	var size := parse_resolution(opts.get("resolution", "720p"))
	if size == Vector2i.ZERO:
		return {
			"ok": false,
			"error": "Invalid resolution. Valid: %s or [width, height]." % ", ".join(RESOLUTIONS.keys()),
			"valid_values": RESOLUTIONS.keys(),
		}
	var fps := int(opts.get("fps", 30))
	if fps not in FPS_OPTIONS:
		return {
			"ok": false,
			"error": "Invalid fps '%s'. Valid: %s" % [str(opts.get("fps", "")), ", ".join(FPS_OPTIONS.map(func(v): return str(v)))],
			"valid_values": FPS_OPTIONS.duplicate(),
		}
	var quality := str(opts.get("quality", "standard")).strip_edges().to_lower()
	if quality not in QUALITY_PRESETS:
		return {
			"ok": false,
			"error": "Invalid quality '%s'. Valid: %s" % [quality, ", ".join(QUALITY_PRESETS)],
			"valid_values": QUALITY_PRESETS.duplicate(),
		}
	var output_path := str(opts.get("output_path", "")).strip_edges()
	if output_path.is_empty():
		output_path = "%smovie_%d.mp4" % [RENDERS_ROOT, Time.get_ticks_msec()]
	if not _serializer.is_safe_path(output_path, PackedStringArray([RENDERS_ROOT])):
		return {
			"ok": false,
			"error": "Output path must stay under user://renders/: %s" % output_path,
			"valid_values": [RENDERS_ROOT],
		}
	var viewport: Variant = opts.get("viewport", null)
	if viewport == null:
		viewport = stage_director.render_viewport
	if viewport == null or not (viewport is Viewport) or not is_instance_valid(viewport):
		return {"ok": false, "error": "No render viewport is available. Call set_render_viewport() first."}
	var render_viewport: Viewport = viewport

	var total_duration := 0.0
	for beat in beats:
		if beat is Dictionary:
			total_duration += maxf(float(beat.get("duration_sec", 0.0)), 0.05)
	if total_duration <= 0.0:
		return {"ok": false, "error": "Total Beat duration is zero."}
	var total_frames := maxi(1, int(round(total_duration * float(fps))))
	var audio_inputs := _collect_audio_inputs(stage_director, project, beats)
	var progress_cb: Callable = opts.get("progress_cb", Callable()) if opts.get("progress_cb", null) is Callable else Callable()
	var yield_cb: Callable = opts.get("yield_cb", Callable()) if opts.get("yield_cb", null) is Callable else Callable()

	var scene_manager = stage_director.scene_manager
	var camera_director = stage_director.camera_director
	var environment: Environment = null
	var sun: DirectionalLight3D = null
	if scene_manager != null:
		if scene_manager.has_method("get_environment"):
			environment = scene_manager.get_environment()
		if scene_manager.has_method("get_sun"):
			sun = scene_manager.get_sun()
	var profile_viewport := render_viewport as SubViewport
	var profile_result := {"ok": true, "error": ""}
	if profile_viewport != null:
		profile_result = PerformanceProfiles.apply_profile(profile_viewport, environment, sun, "export")
	if not bool(profile_result.get("ok", false)):
		return {"ok": false, "error": str(profile_result.get("error", "Could not apply the export performance profile."))}

	var original_size: Vector2i = render_viewport.size
	render_viewport.size = size
	if not synthetic_frame_provider.is_valid():
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw

	var state := {"beat_index": -1, "base_camera": {}}
	var frame_provider: Callable
	if synthetic_frame_provider.is_valid():
		frame_provider = synthetic_frame_provider
	else:
		frame_provider = func(frame_index: int) -> Image:
			var t := float(frame_index) / float(fps)
			var cursor := 0.0
			var beat_index := -1
			var beat_start := 0.0
			var beat_duration := 1.0
			for j in range(beats.size()):
				if not (beats[j] is Dictionary):
					continue
				var duration := maxf(float(beats[j].get("duration_sec", 0.0)), 0.05)
				if t < cursor + duration or j == beats.size() - 1:
					beat_index = j
					beat_start = cursor
					beat_duration = duration
					break
				cursor += duration
			if beat_index < 0:
				return null
			var beat: Dictionary = beats[beat_index]
			if beat_index != int(state.get("beat_index", -1)):
				state["beat_index"] = beat_index
				var prep: Dictionary = stage_director.prepare_beat(beat)
				state["base_camera"] = prep.get("camera", {}) if prep is Dictionary else {}
			var base_camera: Dictionary = state.get("base_camera", {}) if state.get("base_camera", {}) is Dictionary else {}
			var local_t := clampf((t - beat_start) / maxf(beat_duration, 0.05), 0.0, 1.0)
			var camera: Dictionary = beat.get("camera", {}) if beat.get("camera", {}) is Dictionary else {}
			var movement := str(camera.get("movement", "static"))
			if bool(base_camera.get("ok", false)):
				var moved: Dictionary = camera_director.apply_movement(base_camera, movement, local_t)
				if bool(moved.get("ok", false)):
					stage_director._apply_camera_pose(moved.get("position", Vector3.ZERO), moved.get("look_at", Vector3.ZERO), float(moved.get("fov", 42.0)))
			await RenderingServer.frame_post_draw
			if scene_manager == null:
				return null
			return render_viewport.get_texture().get_image()

	var render_result := await render_frames_async(
		frame_provider,
		total_frames,
		fps,
		size,
		output_path,
		audio_inputs,
		quality,
		progress_cb,
		yield_cb
	)
	if profile_viewport != null:
		PerformanceProfiles.apply_profile(profile_viewport, environment, sun, "live")
	render_viewport.size = original_size
	if not synthetic_frame_provider.is_valid():
		await RenderingServer.frame_post_draw
	render_result["profile_applied"] = "export"
	render_result["profile_restored"] = "live"
	if bool(render_result.get("ok", false)):
		render_result["duration_sec"] = total_duration
		render_result["total_frames"] = total_frames
		render_result["fps"] = fps
		render_result["resolution"] = [size.x, size.y]
		render_result["audio_inputs"] = audio_inputs.size()
	return render_result


func _collect_audio_inputs(stage_director: Variant, project: Dictionary, beats: Array) -> Array:
	var out: Array = []
	var cursor := 0.0
	for beat in beats:
		if not (beat is Dictionary):
			continue
		var duration := maxf(float(beat.get("duration_sec", 0.0)), 0.05)
		var dialogue: Variant = beat.get("dialogue", null)
		if dialogue is Dictionary:
			var text := str(dialogue.get("text", "")).strip_edges()
			var path := _resolve_audio_path(str(dialogue.get("audio_cache_path", "")))
			if path.is_empty() and not text.is_empty():
				var profile: Dictionary = stage_director.build_voice_profile(
					str(dialogue.get("actor_id", "")),
					{
						"emotion": str(dialogue.get("emotion", "neutral")),
						"voice_id": str(dialogue.get("voice_id", "")),
						"speed": dialogue.get("speed", null),
						"pitch": dialogue.get("pitch", null),
					}
				)
				var synth: Dictionary = stage_director.audio_tts.synthesize(text, profile)
				if bool(synth.get("ok", false)):
					path = str(synth.get("path", ""))
			if not path.is_empty():
				out.append({"path": path, "start_sec": cursor, "volume": 1.0, "loop": false})
		cursor += duration
	var music: Variant = project.get("music", null)
	if music is Dictionary:
		var asset := _resolve_audio_path(str(music.get("asset", "")))
		if not asset.is_empty():
			out.append({
				"path": asset,
				"start_sec": 0.0,
				"volume": clampf(float(music.get("volume", 0.35)), 0.0, 1.0),
				"loop": true,
			})
	return out


func _resolve_audio_path(raw_path: String) -> String:
	var path := raw_path.strip_edges()
	if path.is_empty():
		return ""
	if FileAccess.file_exists(path):
		return path
	if not path.begins_with("res://") and not path.begins_with("user://") and not path.begins_with("/"):
		var cached := "user://audio_cache/" + path.get_file()
		if FileAccess.file_exists(cached):
			return cached
	return ""


func _render_through_pipe(
	frame_provider: Callable,
	total_frames: int,
	fps: int,
	size: Vector2i,
	output_path: String,
	absolute_output: String,
	pipe_result: Dictionary,
	progress_cb: Callable,
	yield_cb: Callable
) -> Dictionary:
	var stdin: FileAccess = pipe_result.get("stdio")
	var pid := int(pipe_result.get("pid", -1))
	var expected_bytes := size.x * size.y * 4
	if progress_cb.is_valid():
		progress_cb.call(0.0, "Starting FFmpeg...")
	for frame_index in range(total_frames):
		var frame: Variant = await frame_provider.call(frame_index)
		if not (frame is Image):
			_close_and_kill(stdin, pid)
			_remove_if_exists(absolute_output)
			return {"ok": false, "error": "Frame %d provider did not return an Image." % frame_index}
		var image := frame as Image
		if image.get_size() != size:
			_close_and_kill(stdin, pid)
			_remove_if_exists(absolute_output)
			return {
				"ok": false,
				"error": "Frame %d size %s does not match requested size %s." % [frame_index, str(image.get_size()), str(size)],
			}
		var rgba := image
		if rgba.get_format() != Image.FORMAT_RGBA8:
			rgba = Image.new()
			rgba.copy_from(image)
			rgba.convert(Image.FORMAT_RGBA8)
		var bytes := rgba.get_data()
		if bytes.size() != expected_bytes:
			_close_and_kill(stdin, pid)
			_remove_if_exists(absolute_output)
			return {"ok": false, "error": "Frame %d raw byte size is invalid." % frame_index}
		stdin.store_buffer(bytes)
		if progress_cb.is_valid():
			progress_cb.call(float(frame_index + 1) / float(total_frames), "Rendering frame %d/%d" % [frame_index + 1, total_frames])
		if yield_cb.is_valid():
			await yield_cb.call()
	stdin.close()
	var finished := _wait_for_process(pid)
	var exit_code := OS.get_process_exit_code(pid) if pid > 0 and finished else -1
	var stderr_text := _read_pipe_stderr(pipe_result)
	if not finished:
		return {"ok": false, "error": "FFmpeg timed out while rendering."}
	if exit_code != 0:
		_remove_if_exists(absolute_output)
		return {
			"ok": false,
			"error": "FFmpeg failed (exit %d): %s" % [exit_code, _truncate(stderr_text, 1200)],
		}
	if not FileAccess.file_exists(absolute_output) or FileAccess.get_file_as_bytes(absolute_output).is_empty():
		return {"ok": false, "error": "FFmpeg did not produce a valid output file."}
	if progress_cb.is_valid():
		progress_cb.call(1.0, "Video ready")
	return {
		"ok": true,
		"error": "",
		"output_path": output_path,
		"absolute_output_path": absolute_output,
		"total_frames": total_frames,
		"fps": fps,
		"size": size,
	}


func _render_through_temp_file(
	frame_provider: Callable,
	total_frames: int,
	fps: int,
	size: Vector2i,
	output_path: String,
	absolute_output: String,
	ffmpeg: String,
	total_duration: float,
	audio_specs: Array,
	quality: String,
	progress_cb: Callable,
	yield_cb: Callable
) -> Dictionary:
	var raw_path := "user://renders/.frame_stream_%d.rgba" % Time.get_ticks_msec()
	var raw_absolute := ProjectSettings.globalize_path(raw_path)
	DirAccess.make_dir_recursive_absolute(raw_absolute.get_base_dir())
	var file := FileAccess.open(raw_absolute, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Failed to open temporary raw frame file."}
	var expected_bytes := size.x * size.y * 4
	for frame_index in range(total_frames):
		var frame: Variant = await frame_provider.call(frame_index)
		if not (frame is Image):
			file.close()
			_remove_if_exists(raw_absolute)
			return {"ok": false, "error": "Frame %d provider did not return an Image." % frame_index}
		var image := frame as Image
		if image.get_size() != size:
			file.close()
			_remove_if_exists(raw_absolute)
			return {"ok": false, "error": "Frame %d size does not match requested size." % frame_index}
		var rgba := image
		if rgba.get_format() != Image.FORMAT_RGBA8:
			rgba = Image.new()
			rgba.copy_from(image)
			rgba.convert(Image.FORMAT_RGBA8)
		var bytes := rgba.get_data()
		if bytes.size() != expected_bytes:
			file.close()
			_remove_if_exists(raw_absolute)
			return {"ok": false, "error": "Frame %d raw byte size is invalid." % frame_index}
		file.store_buffer(bytes)
		if progress_cb.is_valid():
			progress_cb.call(float(frame_index + 1) / float(total_frames) * 0.8, "Rendering frame %d/%d" % [frame_index + 1, total_frames])
		if yield_cb.is_valid():
			await yield_cb.call()
	file.close()
	var args := _build_ffmpeg_args(raw_absolute, total_duration, fps, size, audio_specs, quality, absolute_output)
	var output: Array = []
	var code := OS.execute(ffmpeg, args, output, true)
	_remove_if_exists(raw_absolute)
	if code != 0:
		_remove_if_exists(absolute_output)
		var detail := ""
		for line in output:
			detail += str(line)
		return {"ok": false, "error": "FFmpeg failed (exit %d): %s" % [code, _truncate(detail.strip_edges(), 1200)]}
	if progress_cb.is_valid():
		progress_cb.call(1.0, "Video ready")
	return {
		"ok": true,
		"error": "",
		"output_path": output_path,
		"absolute_output_path": absolute_output,
		"total_frames": total_frames,
		"fps": fps,
		"size": size,
	}


func _build_ffmpeg_args(
	video_input: String,
	total_duration: float,
	fps: int,
	size: Vector2i,
	audio_specs: Array,
	quality: String,
	absolute_output: String
) -> PackedStringArray:
	var args := PackedStringArray()
	args.append("-y")
	args.append("-hide_banner")
	args.append("-loglevel")
	args.append("error")
	args.append("-nostats")
	if video_input == "pipe:0":
		args.append("-f")
		args.append("rawvideo")
		args.append("-pix_fmt")
		args.append("rgba")
		args.append("-s")
		args.append("%dx%d" % [size.x, size.y])
		args.append("-r")
		args.append(str(fps))
		args.append("-i")
		args.append(video_input)
	else:
		args.append("-f")
		args.append("rawvideo")
		args.append("-pix_fmt")
		args.append("rgba")
		args.append("-s")
		args.append("%dx%d" % [size.x, size.y])
		args.append("-r")
		args.append(str(fps))
		args.append("-i")
		args.append(video_input)
	for spec in audio_specs:
		if bool(spec.get("loop", false)):
			args.append("-stream_loop")
			args.append("-1")
		args.append("-i")
		args.append(str(spec.get("path", "")))
	var quality_cfg: Dictionary = QUALITY_SETTINGS.get(quality, QUALITY_SETTINGS["standard"])
	args.append("-map")
	args.append("0:v:0")
	if not audio_specs.is_empty():
		args.append("-filter_complex")
		args.append(_build_audio_filter(audio_specs))
		args.append("-map")
		args.append("[aout]")
		args.append("-c:a")
		args.append("aac")
		args.append("-b:a")
		args.append("192k")
	else:
		args.append("-an")
	args.append("-c:v")
	args.append("libx264")
	args.append("-preset")
	args.append(str(quality_cfg.get("preset", "medium")))
	args.append("-crf")
	args.append(str(quality_cfg.get("crf", 23)))
	args.append("-pix_fmt")
	args.append("yuv420p")
	args.append("-movflags")
	args.append("+faststart")
	args.append("-t")
	args.append("%.3f" % total_duration)
	args.append(absolute_output)
	return args


func _build_audio_filter(audio_specs: Array) -> String:
	var chains: Array[String] = []
	var labels: Array[String] = []
	for i in range(audio_specs.size()):
		var spec: Dictionary = audio_specs[i]
		var delay_ms := int(round(float(spec.get("start_sec", 0.0)) * 1000.0))
		var label := "[a%d]" % i
		chains.append(
			"[%d:a]aresample=async=1:first_pts=0,volume=%.4f,adelay=%d|%d%s" % [
				i + 1,
				float(spec.get("volume", 1.0)),
				delay_ms,
				delay_ms,
				label,
			]
		)
		labels.append(label)
	if labels.size() == 1:
		chains.append("%sapad[aout]" % labels[0])
	else:
		chains.append(
			"%samix=inputs=%d:duration=longest:normalize=0,apad[aout]" % [
				"".join(labels),
				labels.size(),
			]
		)
	return ";".join(chains)


func _wait_for_process(pid: int) -> bool:
	if pid <= 0:
		return false
	var deadline := Time.get_ticks_msec() + FFMPEG_TIMEOUT_MS
	while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(5)
	if OS.is_process_running(pid):
		OS.kill(pid)
		return false
	return true


func _read_pipe_stderr(pipe_result: Dictionary) -> String:
	if not pipe_result.has("stderr") or pipe_result.get("stderr") == null:
		return ""
	var stderr_file: FileAccess = pipe_result.get("stderr")
	return stderr_file.get_as_text().strip_edges()


func _close_and_kill(stdin: FileAccess, pid: int) -> void:
	if stdin != null:
		stdin.close()
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)


func _remove_if_exists(path: String) -> void:
	if not path.is_empty() and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _truncate(text: String, max_chars: int) -> String:
	if text.length() <= max_chars:
		return text
	return text.substr(text.length() - max_chars)
