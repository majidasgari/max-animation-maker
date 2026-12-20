extends SceneTree
## Phase 3 acceptance tests: timeline dialogue/music operations, Core-First commands + Undo/Redo,
## espeak TTS cache, deterministic lip-sync, Smart Snap, FFmpeg MP4 export, MCP tools and resources.

const CAFE := "loc_cozy_cafe_01"


func _fail(message: String) -> void:
	push_error("FAIL: " + message)
	quit(1)


func _require(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
		return false
	return true


func _init() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	if not _test_timeline_operations():
		return
	if not await _test_audio_tts_and_lipsync():
		return
	if not await _test_video_exporter():
		return
	if not await _test_stage_director_phase3():
		return
	if not await _test_mcp_phase3():
		return
	if not _test_smart_snap():
		return
	print("PASS: test_phase3_timeline_audio_export")
	quit(0)


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await process_frame
		await physics_frame


func _anchor_of_kind(location: Dictionary, kind: String) -> Dictionary:
	for anchor in location.get("anchors", []):
		if anchor is Dictionary and str(anchor.get("kind", "")) == kind:
			return anchor
	return {}


func _beat_project() -> Dictionary:
	var serializer := ProjectSerializer.new()
	var project := serializer.create_default_project("Phase 3 Timeline Test")
	var catalog := LocationCatalog.new()
	var location := catalog.get_location(CAFE)
	project["location_id"] = CAFE
	project["lighting_preset"] = "sunset"
	project["cast"] = [
		{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "door_entrance"},
		{"actor_id": "ali", "character_id": "char_ali_01", "spawn_anchor": "wall_near_window"},
	]
	BeatTimeline.upsert_beat(project, {
		"title": "Ali leans",
		"duration_sec": 4.0,
		"camera": {"shot": "medium", "subject": "ali", "movement": "slow_dolly_in"},
		"actions": [{"actor_id": "ali", "action": "lean_back", "target_anchor": "wall_near_window"}],
	}, location)
	BeatTimeline.upsert_beat(project, {
		"title": "Sara greets",
		"duration_sec": 3.5,
		"camera": {"shot": "wide", "subject": "sara", "movement": "static"},
		"actions": [{"actor_id": "sara", "action": "wave", "expression": "happy"}],
	}, location)
	return project


func _test_timeline_operations() -> bool:
	var serializer := ProjectSerializer.new()
	var default_project := serializer.create_default_project("Defaults")
	if not _require(default_project.get("music", null) is Dictionary and is_equal_approx(float(default_project["music"].get("volume", -1.0)), 0.35), "create_default_project must include music with default volume 0.35"):
		return false
	var without_music := default_project.duplicate(true)
	without_music.erase("music")
	BeatTimeline.ensure_optional_defaults(without_music)
	if not _require(without_music.has("music") and str(without_music["music"].get("asset", "x")) == "", "ensure_optional_defaults must add the optional music key"):
		return false

	var catalog := LocationCatalog.new()
	var location := catalog.get_location(CAFE)
	var project := _beat_project()
	var beat_count_before := (project["beats"] as Array).size()

	var bad_beat := BeatTimeline.set_dialogue(project, {"beat_id": "beat_999", "actor_id": "sara", "text": "Hi"}, location)
	if not _require(not bool(bad_beat.get("ok", true)) and (bad_beat.get("valid_values", []) as Array).has("beat_01"), "set_dialogue on unknown Beat must list valid beat ids"):
		return false
	var bad_actor := BeatTimeline.set_dialogue(project, {"beat_id": "beat_01", "actor_id": "ghost", "text": "Hi"}, location)
	if not _require(not bool(bad_actor.get("ok", true)) and (bad_actor.get("valid_values", []) as Array).has("sara"), "set_dialogue on unknown actor must list valid actor ids"):
		return false
	var empty_text := BeatTimeline.set_dialogue(project, {"beat_id": "beat_01", "actor_id": "sara", "text": "   "}, location)
	if not _require(not bool(empty_text.get("ok", true)), "set_dialogue must reject empty text"):
		return false
	var huge_text := BeatTimeline.set_dialogue(project, {"beat_id": "beat_01", "actor_id": "sara", "text": "x".repeat(2001)}, location)
	if not _require(not bool(huge_text.get("ok", true)), "set_dialogue must reject text longer than 2000 characters"):
		return false
	var bad_emotion := BeatTimeline.set_dialogue(project, {"beat_id": "beat_01", "actor_id": "sara", "text": "Hi", "emotion": "sleepy"}, location)
	if not _require(not bool(bad_emotion.get("ok", true)) and (bad_emotion.get("valid_values", []) as Array) == BeatTimeline.DIALOGUE_EMOTIONS, "set_dialogue must validate emotions and return DIALOGUE_EMOTIONS"):
		return false
	var bad_audio_path := BeatTimeline.set_dialogue(project, {"beat_id": "beat_01", "actor_id": "sara", "text": "Hi", "audio_cache_path": "user://audio_cache/../escape.wav"}, location)
	if not _require(not bool(bad_audio_path.get("ok", true)), "set_dialogue must reject unsafe audio_cache_path"):
		return false

	var dialogue_ok := BeatTimeline.set_dialogue(project, {
		"beat_id": "beat_01",
		"actor_id": "sara",
		"text": "Hello Ali, you are early today!",
		"emotion": "cheerful",
		"voice_id": "en-us",
		"speed": 1.1,
		"pitch": 55,
	}, location)
	if not _require(bool(dialogue_ok.get("ok", false)), "set_dialogue failed: " + str(dialogue_ok.get("error", ""))):
		return false
	var stored_dialogue: Dictionary = project["beats"][0]["dialogue"]
	if not _require(str(stored_dialogue.get("text", "")) == "Hello Ali, you are early today!" and str(stored_dialogue.get("emotion", "")) == "cheerful" and is_equal_approx(float(stored_dialogue.get("speed", 0.0)), 1.1), "set_dialogue did not store/merge dialogue fields"):
		return false
	var merge_ok := BeatTimeline.set_dialogue(project, {
		"beat_id": "beat_01",
		"audio_cache_path": "res://assets/audio/ambient_loop.wav",
	}, location)
	if not _require(bool(merge_ok.get("ok", false)) and str(project["beats"][0]["dialogue"].get("text", "")) == "Hello Ali, you are early today!" and str(project["beats"][0]["dialogue"].get("audio_cache_path", "")) == "res://assets/audio/ambient_loop.wav", "set_dialogue must merge with previous dialogue on the same Beat"):
		return false

	var bad_skip_emotion := BeatTimeline.set_dialogue(project, {"beat_id": "beat_01", "emotion": "sad"}, location)
	if not _require(bool(bad_skip_emotion.get("ok", false)) and str(project["beats"][0]["dialogue"].get("emotion", "")) == "sad", "set_dialogue should merge emotion without re-sending text"):
		return false

	var summary := BeatTimeline.build_scene_summary(project, location, {})
	if not _require(summary.contains("dlg: sara") and summary.contains("[voice ok]") and summary.contains("Hello Ali"), "Scene summary must include compact dialogue and voice status"):
		return false

	var bad_operation := BeatTimeline.reorder_or_delete(project, "beat_01", "teleport")
	if not _require(not bool(bad_operation.get("ok", true)) and (bad_operation.get("valid_values", []) as Array) == ["delete", "move_up", "move_down", "move_to"], "reorder_or_delete must return valid operations for unknown operations"):
		return false
	var bad_reorder_beat := BeatTimeline.reorder_or_delete(project, "beat_404", "move_up")
	if not _require(not bool(bad_reorder_beat.get("ok", true)) and (bad_reorder_beat.get("valid_values", []) as Array).has("beat_01") and (bad_reorder_beat.get("valid_values", []) as Array).has("delete"), "reorder_or_delete must return valid beat ids and operations"):
		return false
	var bad_move_to := BeatTimeline.reorder_or_delete(project, "beat_02", "move_to", 9)
	if not _require(not bool(bad_move_to.get("ok", true)) and (bad_move_to.get("valid_values", []) as Array) == [0, 1], "move_to must validate the target index range"):
		return false
	var move_to_res := BeatTimeline.reorder_or_delete(project, "beat_02", "move_to", 0)
	if not _require(bool(move_to_res.get("ok", false)) and str(project["beats"][0]["id"]) == "beat_02" and str(project["beats"][1]["id"]) == "beat_01", "move_to did not reorder beats"):
		return false
	var move_down_res := BeatTimeline.reorder_or_delete(project, "beat_02", "move_down")
	if not _require(bool(move_down_res.get("ok", false)) and str(project["beats"][0]["id"]) == "beat_01", "move_down did not reorder beats"):
		return false
	var move_up_res := BeatTimeline.reorder_or_delete(project, "beat_01", "move_up")
	if not _require(bool(move_up_res.get("ok", false)) and str(project["beats"][0]["id"]) == "beat_01", "move_up at the first position must be a safe no-op"):
		return false
	var delete_res := BeatTimeline.reorder_or_delete(project, "beat_02", "delete")
	if not _require(bool(delete_res.get("ok", false)) and (project["beats"] as Array).size() == 1, "delete did not remove the Beat"):
		return false
	project = _beat_project()
	beat_count_before = (project["beats"] as Array).size()

	var anchor_ok := BeatTimeline.set_actor_anchor(project, "sara", "stand_center", location)
	if not _require(bool(anchor_ok.get("ok", false)) and str(project["cast"][0]["spawn_anchor"]) == "stand_center", "set_actor_anchor did not update cast spawn_anchor"):
		return false
	var bad_anchor_actor := BeatTimeline.set_actor_anchor(project, "ghost", "stand_center", location)
	if not _require(not bool(bad_anchor_actor.get("ok", true)) and (bad_anchor_actor.get("valid_values", []) as Array).has("sara"), "set_actor_anchor must validate actor_id"):
		return false
	var look_target := _anchor_of_kind(location, "look_target")
	if not _require(not look_target.is_empty(), "Cafe location must have a look_target anchor"):
		return false
	var bad_anchor_kind := BeatTimeline.set_actor_anchor(project, "ali", str(look_target.get("id", "")), location)
	if not _require(not bool(bad_anchor_kind.get("ok", true)) and (bad_anchor_kind.get("valid_values", []) as Array).has("door_entrance"), "set_actor_anchor must reject non-walkable anchors with the walkable valid_values"):
		return false

	var bad_music_volume := BeatTimeline.set_music(project, {"volume": 1.5})
	if not _require(not bool(bad_music_volume.get("ok", true)) and (bad_music_volume.get("valid_values", []) as Array) == [0.0, 1.0], "set_music must validate volume in 0..1"):
		return false
	var bad_music_asset := BeatTimeline.set_music(project, {"asset": "/etc/passwd"})
	if not _require(not bool(bad_music_asset.get("ok", true)), "set_music must reject assets outside the allowed roots"):
		return false
	var missing_music_asset := BeatTimeline.set_music(project, {"asset": "res://assets/audio/does_not_exist.wav"})
	if not _require(not bool(missing_music_asset.get("ok", true)), "set_music must reject a missing asset file"):
		return false
	var music_ok := BeatTimeline.set_music(project, {"asset": "res://assets/audio/ambient_loop.wav", "volume": 0.5})
	if not _require(bool(music_ok.get("ok", false)) and str(project["music"].get("asset", "")) == "res://assets/audio/ambient_loop.wav" and is_equal_approx(float(project["music"].get("volume", 0.0)), 0.5), "set_music failed: " + str(music_ok.get("error", ""))):
		return false
	# Timeline validation helpers must not start TTS or mutate the Beat count.
	if not _require((project["beats"] as Array).size() == beat_count_before, "Pure timeline operations must not add/remove Beats unexpectedly"):
		return false
	print("  timeline dialogue/reorder/anchor/music validation + summary OK")
	return true


func _write_silence_wav(path: String, seconds: float, sample_rate: int = 16000) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var frame_count := int(round(seconds * float(sample_rate)))
	var data_size := frame_count * 2
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + data_size)
	file.store_buffer("WAVE".to_ascii_buffer())
	file.store_buffer("fmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(1)
	file.store_16(1)
	file.store_32(sample_rate)
	file.store_32(sample_rate * 2)
	file.store_16(2)
	file.store_16(16)
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(data_size)
	var data := PackedByteArray()
	data.resize(data_size)
	file.store_buffer(data)
	file.close()
	return true


func _test_audio_tts_and_lipsync() -> bool:
	var manager := AudioTTSManager.new()
	var original_settings := manager.get_settings()
	manager.save_settings({"backend": "espeak", "piper_command": "", "piper_model": ""})
	if not _require(manager.get_backends() == ["espeak", "piper", "openai_audio"], "get_backends must return espeak/piper/openai_audio"):
		return false
	if not _require(manager.is_backend_available("espeak"), "espeak-ng must be installed for the default local TTS backend"):
		return false
	var unique_text := "Phase three audio acceptance %d-%d." % [int(Time.get_unix_time_from_system() * 1000.0), OS.get_process_id()]
	var first := manager.synthesize(unique_text, {})
	if not _require(bool(first.get("ok", false)), "AudioTTSManager.synthesize failed: " + str(first.get("error", ""))):
		return false
	if not _require(bool(first.get("cached", false)) == false and str(first.get("backend", "")) == "espeak", "First synthesis must not be cached and must use espeak"):
		return false
	var wav_path := str(first.get("path", ""))
	if not _require(wav_path.begins_with("user://audio_cache/") and FileAccess.file_exists(wav_path), "TTS output must be cached under user://audio_cache/ and exist"):
		return false
	var first_duration := float(first.get("duration_sec", 0.0))
	if not _require(first_duration > 0.3, "TTS duration must be a positive valid value"):
		return false
	var parsed_duration := AudioTTSManager.wav_duration_sec(wav_path)
	if not _require(absf(parsed_duration - first_duration) < 0.01 and parsed_duration > 0.3, "wav_duration_sec must parse the generated RIFF/WAVE header"):
		return false
	var second := manager.synthesize(unique_text, {})
	if not _require(bool(second.get("ok", false)) and bool(second.get("cached", false)) and str(second.get("path", "")) == wav_path, "Second synthesis must use the cache without producing a new file"):
		return false
	var bad_dest := manager.synthesize("Outside cache root", {}, "res://assets/audio/")
	if not _require(not bool(bad_dest.get("ok", true)) and not (bad_dest.get("valid_values", []) as Array).is_empty(), "TTS must reject destinations outside user://audio_cache/"):
		return false
	var empty_text := manager.synthesize("   ", {})
	if not _require(not bool(empty_text.get("ok", true)), "TTS must reject empty text"):
		return false

	# Incomplete openai_audio config must fail before any network access.
	manager.save_settings({"backend": "openai_audio", "model": ""})
	if not _require(not manager.is_backend_available("openai_audio"), "openai_audio must report unavailable when tts.model is empty"):
		return false
	var openai_missing := manager.synthesize("No network call should happen.", {})
	if not _require(not bool(openai_missing.get("ok", true)) and str(openai_missing.get("error", "")).contains("openai_audio"), "Missing openai_audio config must return a clear error"):
		return false
	manager.save_settings({"piper_command": "", "piper_model": ""})
	if not _require(not manager.is_backend_available("piper"), "piper must report unavailable when unconfigured"):
		return false
	manager.save_settings({"backend": "piper"})
	var piper_missing := manager.synthesize("Piper is not configured.", {})
	if not _require(not bool(piper_missing.get("ok", true)) and str(piper_missing.get("error", "")).contains("piper") and (piper_missing.get("valid_values", []) as Array).has("espeak"), "Unavailable piper backend must return a clear error and alternative backends"):
		return false
	manager.save_settings(original_settings)

	# WAV duration parser supports 8/16/24/32-bit PCM, mono and stereo headers.
	var silence_path := "user://audio_cache/phase3_silence.wav"
	if not _require(_write_silence_wav(silence_path, 0.5), "Failed to write silence WAV fixture"):
		return false
	var silence_track := LipsyncDriver.generate_viseme_track(silence_path, 30)
	if not _require(bool(silence_track.get("ok", false)) and (silence_track.get("frames", []) as Array).size() == 15, "Silence track must contain 15 frames at 30fps for 0.5s"):
		return false
	for frame in silence_track.get("frames", []):
		if not _require(frame is Dictionary and str(frame.get("viseme", "")) == "X" and float(frame.get("weight", 1.0)) < 0.001, "Silent frames must use viseme X with weight 0"):
			return false

	var speech_track := LipsyncDriver.generate_viseme_track(wav_path, 30)
	if not _require(bool(speech_track.get("ok", false)) and (speech_track.get("frames", []) as Array).size() >= 10, "Speech viseme track generation failed: " + str(speech_track.get("error", ""))):
		return false
	var speech_track_2 := LipsyncDriver.generate_viseme_track(wav_path, 30)
	if not _require(JSON.stringify(speech_track.get("frames", [])) == JSON.stringify(speech_track_2.get("frames", [])), "Viseme track generation must be deterministic for the same WAV"):
		return false
	var non_x := 0
	var x_frames := 0
	for frame in speech_track.get("frames", []):
		if str((frame as Dictionary).get("viseme", "X")) != "X":
			non_x += 1
		else:
			x_frames += 1
	if not _require(non_x > 0 and x_frames > 0, "Speech track must contain both silence (X) and non-X vowel visemes; got non_x=%d x=%d" % [non_x, x_frames]):
		return false
	var fake_actor := Node3D.new()
	if not _require(LipsyncDriver.apply_viseme(fake_actor, "A", 0.5) == false, "apply_viseme on a plain Node3D without mouth targets must gracefully return false"):
		return false
	fake_actor.free()
	print("  espeak TTS cache + WAV duration + deterministic visemes OK")
	return true


func _run_ffprobe(path: String) -> Dictionary:
	var output: Array = []
	var args := PackedStringArray([
		"-v", "error",
		"-show_entries", "stream=codec_type,codec_name,width,height,r_frame_rate",
		"-show_entries", "format=duration",
		"-of", "json",
		ProjectSettings.globalize_path(path),
	])
	var code := OS.execute("ffprobe", args, output, true)
	if code != 0:
		return {"ok": false, "error": "ffprobe failed (exit %d)" % code}
	var text := ""
	for line in output:
		text += str(line)
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {"ok": false, "error": "ffprobe returned invalid JSON"}
	return {"ok": true, "data": parsed}


func _test_video_exporter() -> bool:
	var manager := AudioTTSManager.new()
	var original_settings := manager.get_settings()
	manager.save_settings({"backend": "espeak"})
	var synth := manager.synthesize("Video export acceptance %d-%d." % [int(Time.get_unix_time_from_system() * 1000.0), OS.get_process_id()], {})
	if not _require(bool(synth.get("ok", false)), "TTS fixture for video export failed: " + str(synth.get("error", ""))):
		return false
	if not _require(not VideoExporter.resolve_ffmpeg_path().is_empty(), "resolve_ffmpeg_path must find ffmpeg"):
		return false
	var exporter := VideoExporter.new()
	var frames := 24
	var provider := func(frame_index: int) -> Image:
		var image := Image.create(320, 180, false, Image.FORMAT_RGBA8)
		var color := Color(float(frame_index) / float(frames), 0.35, 0.65, 1.0)
		image.fill(color)
		return image
	var progress := [0.0]
	var progress_cb := func(fraction: float, _label: String) -> void:
		progress[0] = fraction
	var audio_output := "user://renders/test_phase3_audio.mp4"
	var audio_result := await exporter.render_frames_async(
		provider, frames, 24, Vector2i(320, 180), audio_output,
		[{"path": str(synth.get("path", "")), "start_sec": 0.0, "volume": 1.0, "loop": false}],
		"draft", progress_cb
	)
	if not _require(bool(audio_result.get("ok", false)), "Video export with audio failed: " + str(audio_result.get("error", ""))):
		return false
	if not _require(FileAccess.file_exists(audio_output) and FileAccess.get_file_as_bytes(audio_output).size() > 4000, "Rendered MP4 with audio is missing or tiny"):
		return false
	if not _require(is_equal_approx(float(progress[0]), 1.0), "Progress callback must reach 1.0"):
		return false
	var probe := _run_ffprobe(audio_output)
	if not _require(bool(probe.get("ok", false)), "ffprobe failed on rendered MP4: " + str(probe.get("error", ""))):
		return false
	var probe_data: Dictionary = probe.get("data", {})
	var video_stream: Dictionary = {}
	var audio_stream: Dictionary = {}
	for stream in probe_data.get("streams", []):
		if stream is Dictionary:
			if str(stream.get("codec_type", "")) == "video" and video_stream.is_empty():
				video_stream = stream
			elif str(stream.get("codec_type", "")) == "audio" and audio_stream.is_empty():
				audio_stream = stream
	if not _require(str(video_stream.get("codec_name", "")) == "h264" and int(video_stream.get("width", 0)) == 320 and int(video_stream.get("height", 0)) == 180 and str(video_stream.get("r_frame_rate", "")) == "24/1", "MP4 video stream must be h264 320x180 @24fps; got " + str(video_stream)):
		return false
	if not _require(str(audio_stream.get("codec_name", "")) == "aac", "MP4 audio stream must be AAC; got " + str(audio_stream)):
		return false
	var duration := float(probe_data.get("format", {}).get("duration", 0.0))
	if not _require(absf(duration - 1.0) < 0.12, "MP4 duration must be approximately 1 second; got %.3f" % duration):
		return false

	var silent_output := "user://renders/test_phase3_silent.mp4"
	var silent_result := await exporter.render_frames_async(
		provider, frames, 24, Vector2i(320, 180), silent_output, [], "draft"
	)
	if not _require(bool(silent_result.get("ok", false)), "Video export without audio failed: " + str(silent_result.get("error", ""))):
		return false
	var silent_probe := _run_ffprobe(silent_output)
	if not _require(bool(silent_probe.get("ok", false)), "ffprobe failed on silent MP4"):
		return false
	var has_audio := false
	var has_video := false
	for stream in silent_probe.get("data", {}).get("streams", []):
		if stream is Dictionary:
			if str(stream.get("codec_type", "")) == "audio":
				has_audio = true
			elif str(stream.get("codec_type", "")) == "video":
				has_video = true
	if not _require(has_video and not has_audio, "Silent MP4 must be produced with -an and contain no audio stream"):
		return false

	var forbidden := await exporter.render_frames_async(provider, 2, 24, Vector2i(320, 180), "/tmp/phase3_forbidden.mp4", [], "draft")
	if not _require(not bool(forbidden.get("ok", true)) and str(forbidden.get("error", "")).contains("user://renders/"), "VideoExporter must reject output paths outside user://renders/"):
		return false
	var bad_quality := await exporter.render_frames_async(provider, 2, 24, Vector2i(320, 180), "user://renders/phase3_bad_quality.mp4", [], "ultra")
	if not _require(not bool(bad_quality.get("ok", true)) and (bad_quality.get("valid_values", []) as Array).has("standard"), "VideoExporter must validate quality presets"):
		return false
	manager.save_settings(original_settings)
	print("  FFmpeg MP4 export with h264/aac, 320x180@24, ~1s + silent -an + path safety OK")
	return true


func _test_stage_director_phase3() -> bool:
	var core := StudioCore.new()
	var engine := CharacterEngine.new(core)
	var director := StageDirector.new(core, engine)
	var original_tts_settings := director.audio_tts.get_settings()
	director.audio_tts.save_settings({"backend": "espeak"})
	var stage := Node3D.new()
	root.add_child(stage)
	director.attach_stage_root(stage)
	var setup := director.setup_scene({
		"location_id": CAFE,
		"cast": [
			{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "door_entrance"},
			{"actor_id": "ali", "character_id": "char_ali_01", "spawn_anchor": "wall_near_window"},
		],
	}, "ui")
	if not _require(bool(setup.get("ok", false)), "StageDirector setup failed: " + str(setup.get("error", ""))):
		return false
	var beat_one := director.add_or_update_beat({
		"title": "Dialogue Beat",
		"duration_sec": 1.0,
		"camera": {"shot": "medium", "subject": "sara", "movement": "static"},
		"actions": [{"actor_id": "sara", "action": "wave", "expression": "happy"}],
	}, "ui")
	if not _require(bool(beat_one.get("ok", false)), "Beat creation failed: " + str(beat_one.get("error", ""))):
		return false
	var beat_two := director.add_or_update_beat({
		"title": "Second Beat",
		"duration_sec": 1.0,
		"camera": {"shot": "wide", "subject": "ali", "movement": "static"},
		"actions": [{"actor_id": "ali", "action": "idle"}],
	}, "ui")
	if not _require(bool(beat_two.get("ok", false)), "Second Beat creation failed"):
		return false

	var dialogue_args := {
		"beat_id": "beat_01",
		"actor_id": "sara",
		"text": "Hello stage. This is a dialogue command test.",
		"emotion": "cheerful",
	}
	var dialogue := director.add_dialogue(dialogue_args, "mcp")
	if not _require(bool(dialogue.get("ok", false)), "StageDirector.add_dialogue failed: " + str(dialogue.get("error", ""))):
		return false
	var dialogue_data: Dictionary = dialogue.get("data", {})
	var audio_data: Dictionary = dialogue_data.get("audio", {})
	var audio_path := str(audio_data.get("path", ""))
	if not _require(audio_path.begins_with("user://audio_cache/") and FileAccess.file_exists(audio_path), "add_dialogue must synthesize and cache a WAV"):
		return false
	var stored_beat: Dictionary = dialogue_data.get("beat", {})
	if not _require(stored_beat.get("dialogue", null) is Dictionary and str(stored_beat["dialogue"].get("audio_cache_path", "")) == audio_path, "add_dialogue must store audio_cache_path on the Beat dialogue"):
		return false
	if not _require(float(stored_beat.get("duration_sec", 0.0)) >= float(audio_data.get("duration_sec", 0.0)) + 0.399 and float(stored_beat.get("duration_sec", 0.0)) >= 1.0, "add_dialogue must extend duration_sec to audio_duration + 0.4"):
		return false
	if not _require(core.command_bus.get_history().undo_count() >= 4, "Dialogue and Beat commands must be on the Undo history"):
		return false

	var undo_dialogue := core.command_bus.undo()
	if not _require(bool(undo_dialogue.get("ok", false)) and core.project_state["beats"][0].get("dialogue", null) == null and is_equal_approx(float(core.project_state["beats"][0].get("duration_sec", 0.0)), 1.0), "Undo add_dialogue must restore dialogue=null and the original duration"):
		return false
	var redo_dialogue := core.command_bus.redo()
	if not _require(bool(redo_dialogue.get("ok", false)) and str(core.project_state["beats"][0]["dialogue"].get("audio_cache_path", "")) == audio_path and core.project_state["beats"][0]["dialogue"] is Dictionary, "Redo add_dialogue must restore the cached dialogue"):
		return false

	# A failing TTS backend must not save the Beat or add Undo history.
	var tts_settings := director.audio_tts.get_settings()
	director.audio_tts.save_settings({"backend": "piper", "piper_command": "", "piper_model": ""})
	var history_before_failed_tts := core.command_bus.get_history().undo_count()
	var failed_tts := director.add_dialogue({
		"beat_id": "beat_02",
		"actor_id": "ali",
		"text": "This line cannot be voiced without piper.",
	}, "mcp")
	if not _require(not bool(failed_tts.get("ok", true)) and core.command_bus.get_history().undo_count() == history_before_failed_tts and core.project_state["beats"][1].get("dialogue", null) == null, "A TTS failure in add_dialogue must leave the Beat unsaved and history unchanged"):
		return false
	director.audio_tts.save_settings(tts_settings)

	var move_res := director.reorder_or_delete_beat({"beat_id": "beat_02", "operation": "move_to", "new_index": 0}, "ui")
	if not _require(bool(move_res.get("ok", false)) and str(core.project_state["beats"][0]["id"]) == "beat_02", "reorder_or_delete_beat command failed"):
		return false
	var undo_move := core.command_bus.undo()
	if not _require(bool(undo_move.get("ok", false)) and str(core.project_state["beats"][0]["id"]) == "beat_01", "Undo reorder must restore Beat order"):
		return false
	var redo_move := core.command_bus.redo()
	if not _require(bool(redo_move.get("ok", false)) and str(core.project_state["beats"][0]["id"]) == "beat_02", "Redo reorder must restore Beat order"):
		return false
	var delete_res := director.reorder_or_delete_beat({"beat_id": "beat_02", "operation": "delete"}, "ui")
	if not _require(bool(delete_res.get("ok", false)) and (core.project_state.get("beats", []) as Array).size() == 1, "Delete Beat command failed"):
		return false
	var undo_delete := core.command_bus.undo()
	if not _require(bool(undo_delete.get("ok", false)) and (core.project_state.get("beats", []) as Array).size() == 2, "Undo delete Beat must restore it"):
		return false
	var redo_delete := core.command_bus.redo()
	if not _require(bool(redo_delete.get("ok", false)) and (core.project_state.get("beats", []) as Array).size() == 1, "Redo delete Beat must remove it again"):
		return false
	var undo_delete_again := core.command_bus.undo()
	if not _require(bool(undo_delete_again.get("ok", false)) and (core.project_state.get("beats", []) as Array).size() == 2, "Second Undo delete Beat must restore it"):
		return false

	var anchor_res := director.set_actor_anchor({"actor_id": "sara", "anchor_id": "stand_center"}, "ui")
	if not _require(bool(anchor_res.get("ok", false)), "set_actor_anchor command failed: " + str(anchor_res.get("error", ""))):
		return false
	var sara_entry: Dictionary = {}
	for entry in core.project_state.get("cast", []):
		if str(entry.get("actor_id", "")) == "sara":
			sara_entry = entry
	if not _require(str(sara_entry.get("spawn_anchor", "")) == "stand_center" and director.scene_manager.get_actor_node("sara").position.is_equal_approx(director.anchor_system.resolve_position("stand_center")), "set_actor_anchor must update project cast and move the scene actor"):
		return false
	var undo_anchor := core.command_bus.undo()
	if not _require(bool(undo_anchor.get("ok", false)) and str(core.project_state["cast"][0]["spawn_anchor"]) == "door_entrance" and director.scene_manager.get_actor_node("sara").position.is_equal_approx(director.anchor_system.resolve_position("door_entrance")), "Undo set_actor_anchor must restore project and scene position"):
		return false
	var redo_anchor := core.command_bus.redo()
	if not _require(bool(redo_anchor.get("ok", false)) and str(core.project_state["cast"][0]["spawn_anchor"]) == "stand_center" and director.scene_manager.get_actor_node("sara").position.is_equal_approx(director.anchor_system.resolve_position("stand_center")), "Redo set_actor_anchor must reapply project and scene position"):
		return false

	var music_res := director.set_music({"asset": "res://assets/audio/ambient_loop.wav", "volume": 0.4}, "ui")
	if not _require(bool(music_res.get("ok", false)) and str(core.project_state["music"].get("asset", "")) == "res://assets/audio/ambient_loop.wav", "set_music command failed: " + str(music_res.get("error", ""))):
		return false
	var undo_music := core.command_bus.undo()
	if not _require(bool(undo_music.get("ok", false)) and str(core.project_state["music"].get("asset", "x")) == "", "Undo set_music must restore the optional music defaults"):
		return false
	var redo_music := core.command_bus.redo()
	if not _require(bool(redo_music.get("ok", false)) and str(core.project_state["music"].get("asset", "")) == "res://assets/audio/ambient_loop.wav", "Redo set_music must restore music"):
		return false

	var bad_resolution := director.render_video({"resolution": "4k"}, "mcp")
	if not _require(not bool(bad_resolution.get("ok", true)) and (bad_resolution.get("valid_values", []) as Array).has("720p"), "render_video must return valid resolutions for bad input"):
		return false
	var bad_fps := director.render_video({"fps": 25}, "mcp")
	if not _require(not bool(bad_fps.get("ok", true)) and (bad_fps.get("valid_values", []) as Array) == [24, 30], "render_video must return valid fps values for bad input"):
		return false
	var headless_render := director.render_video({"resolution": "720p", "fps": 24, "quality": "standard", "output_name": "phase3_headless"}, "mcp")
	if not _require(not bool(headless_render.get("ok", true)) and str(headless_render.get("error", "")).contains("headless"), "render_video in headless mode must return a clear error"):
		return false
	var unknown_job := director.render_video({"job_id": "missing_job"}, "mcp")
	if not _require(not bool(unknown_job.get("ok", true)), "render_video with an unknown job_id must fail clearly"):
		return false

	# Play from a specific Beat (dialogue audio/lip-sync path, safe in headless).
	director.playback_speed_scale = 5.0
	var play_res := director.play_from_beat("beat_01")
	if not _require(bool(play_res.get("ok", false)), "play_from_beat failed: " + str(play_res.get("error", ""))):
		return false
	var finished := [false]
	var on_finish := func() -> void: finished[0] = true
	director.playback_finished.connect(on_finish)
	for _i in range(120):
		if finished[0]:
			break
		await create_timer(0.05).timeout
	if not _require(finished[0], "play_from_beat must reach playback_finished"):
		return false
	director.stop_playback()
	director.playback_speed_scale = 1.0
	director.audio_tts.save_settings(original_tts_settings)
	stage.queue_free()
	await _wait_frames(1)
	print("  StageDirector add_dialogue/reorder/anchor/music commands + Undo/Redo + play_from_beat + render errors OK")
	return true


func _test_mcp_phase3() -> bool:
	var core := StudioCore.new()
	var engine := CharacterEngine.new(core)
	var guard := MCPSecurityGuard.new()
	var director := StageDirector.new(core, engine)
	var original_tts_settings := director.audio_tts.get_settings()
	director.audio_tts.save_settings({"backend": "espeak"})
	var stage := Node3D.new()
	root.add_child(stage)
	director.attach_stage_root(stage)
	var registry := MCPToolRegistry.new(engine, guard, director)
	var resources := MCPResources.new(engine, director, director.location_catalog)

	if not _require(MCPSecurityGuard.ALLOWED_TOOLS.size() == 12, "MCPSecurityGuard must allow exactly 12 semantic tools"):
		return false
	for tool_name in ["add_dialogue", "reorder_or_delete_beat", "render_video"]:
		if not _require(guard.is_tool_allowed(tool_name), "MCPSecurityGuard must allow " + tool_name):
			return false
	if not _require(registry.get_all_mcp_tools().size() == 12, "MCP registry must expose 12 tools through get_all_mcp_tools()"):
		return false
	if not _require(registry.get_mcp_tools().size() == 9, "Legacy get_mcp_tools() must keep returning the 9 Phase 1-2 tools for compatibility"):
		return false
	var tool_names: Array = []
	for tool in registry.get_all_mcp_tools():
		tool_names.append(str(tool.get("name", "")))
	for tool_name in ["add_dialogue", "reorder_or_delete_beat", "render_video"]:
		if not _require(tool_name in tool_names, "Missing Phase 3 MCP tool schema: " + tool_name):
			return false
	if not _require(not guard.is_tool_allowed("shell_exec") and not guard.is_tool_allowed("eval_gdscript"), "MCPSecurityGuard must keep rejecting dangerous tools"):
		return false
	var legacy_registry := MCPToolRegistry.new(engine, guard)
	if not _require(legacy_registry.get_all_mcp_tools().size() == 12, "Legacy MCPToolRegistry constructor must work with 12 tools"):
		return false

	var setup := registry.call_tool("setup_scene", {
		"location_id": CAFE,
		"lighting_preset": "morning",
		"cast": [
			{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "door_entrance"},
			{"actor_id": "ali", "character_id": "char_ali_01", "spawn_anchor": "wall_near_window"},
		],
	}, "mcp")
	if not _require(bool(setup.get("ok", false)), "MCP setup_scene failed: " + str(setup.get("error", ""))):
		return false
	var beat := registry.call_tool("add_or_update_beat", {
		"title": "MCP dialogue beat",
		"duration_sec": 1.0,
		"camera": {"shot": "medium", "subject": "sara", "movement": "static"},
		"actions": [{"actor_id": "sara", "action": "talk"}],
	}, "mcp")
	if not _require(bool(beat.get("ok", false)), "MCP add_or_update_beat failed: " + str(beat.get("error", ""))):
		return false
	var dialogue := registry.call_tool("add_dialogue", {
		"beat_id": "beat_01",
		"actor_id": "sara",
		"text": "MCP voice acceptance %d-%d." % [int(Time.get_unix_time_from_system() * 1000.0), OS.get_process_id()],
		"emotion": "cheerful",
	}, "mcp")
	if not _require(bool(dialogue.get("ok", false)), "MCP add_dialogue failed: " + str(dialogue.get("error", ""))):
		return false
	var dialogue_data: Dictionary = dialogue.get("data", {})
	var audio: Dictionary = dialogue_data.get("audio", {})
	var audio_path := str(audio.get("path", ""))
	if not _require(FileAccess.file_exists(audio_path) and float(dialogue_data.get("beat", {}).get("duration_sec", 0.0)) > 1.0, "MCP add_dialogue must produce a cached WAV and extend the Beat duration"):
		return false
	var bad_dialogue := registry.call_tool("add_dialogue", {"beat_id": "beat_404", "actor_id": "sara", "text": "x"}, "mcp")
	if not _require(not bool(bad_dialogue.get("ok", true)) and (bad_dialogue.get("valid_values", []) as Array).has("beat_01"), "MCP add_dialogue must return valid Beat ids on error"):
		return false

	var summary_resource := resources.read_resource("studio://scene/summary")
	if not _require(bool(summary_resource.get("ok", false)), "Reading scene summary resource failed"):
		return false
	var summary_text := str((summary_resource.get("contents", []) as Array)[0].get("text", ""))
	if not _require(summary_text.contains("dlg: sara") and summary_text.contains("MCP voice acceptance"), "Scene summary resource must include the dialogue line"):
		return false

	var add_second := registry.call_tool("add_or_update_beat", {
		"title": "Second",
		"duration_sec": 1.0,
		"camera": {"shot": "wide", "subject": "ali", "movement": "static"},
		"actions": [{"actor_id": "ali", "action": "idle"}],
	}, "mcp")
	if not _require(bool(add_second.get("ok", false)), "MCP second Beat creation failed"):
		return false
	var reorder := registry.call_tool("reorder_or_delete_beat", {
		"beat_id": "beat_02",
		"operation": "move_to",
		"new_index": 0,
	}, "mcp")
	if not _require(bool(reorder.get("ok", false)) and str(core.project_state["beats"][0]["id"]) == "beat_02", "MCP reorder_or_delete_beat move_to failed: " + str(reorder.get("error", ""))):
		return false
	var bad_reorder := registry.call_tool("reorder_or_delete_beat", {"beat_id": "beat_01", "operation": "explode"}, "mcp")
	if not _require(not bool(bad_reorder.get("ok", true)) and (bad_reorder.get("valid_values", []) as Array).has("move_to"), "MCP reorder_or_delete_beat must return valid operations"):
		return false
	var delete := registry.call_tool("reorder_or_delete_beat", {"beat_id": "beat_02", "operation": "delete"}, "mcp")
	if not _require(bool(delete.get("ok", false)) and (core.project_state["beats"] as Array).size() == 1, "MCP reorder_or_delete_beat delete failed"):
		return false

	var render_bad := registry.call_tool("render_video", {"resolution": "4k"}, "mcp")
	if not _require(not bool(render_bad.get("ok", true)) and (render_bad.get("valid_values", []) as Array).has("1080p"), "MCP render_video must return valid resolutions for bad input"):
		return false
	var render_headless := registry.call_tool("render_video", {"resolution": "720p", "fps": 24, "quality": "standard"}, "mcp")
	if not _require(not bool(render_headless.get("ok", true)) and str(render_headless.get("error", "")).contains("headless"), "MCP render_video in headless mode must return a clear error"):
		return false
	var render_job := registry.call_tool("render_video", {"job_id": "does_not_exist"}, "mcp")
	if not _require(not bool(render_job.get("ok", true)), "MCP render_video with unknown job_id must return an error"):
		return false
	director.audio_tts.save_settings(original_tts_settings)
	stage.queue_free()
	await _wait_frames(1)
	print("  MCP 12 tools + security + add_dialogue via espeak + reorder + summary dialogue + render errors OK")
	return true


func _test_smart_snap() -> bool:
	var core := StudioCore.new()
	var engine := CharacterEngine.new(core)
	var director := StageDirector.new(core, engine)
	var setup := director.setup_scene({
		"location_id": CAFE,
		"cast": [{"actor_id": "sara", "character_id": "char_sara_01", "spawn_anchor": "door_entrance"}],
	}, "ui")
	if not _require(bool(setup.get("ok", false)), "Smart Snap setup_scene failed"):
		return false
	var view_script: GDScript = load("res://src/ui/stage_viewport/stage_viewport.gd")
	var view = view_script.new()
	view.call("configure", director)
	var anchor_ids: Array = []
	for anchor in director.anchor_system.location.get("anchors", []):
		if anchor is Dictionary and AnchorSystem.is_walkable_kind(str(anchor.get("kind", ""))):
			anchor_ids.append(str(anchor.get("id", "")))
	var target_id := "stand_center"
	var target_pos: Vector3 = director.anchor_system.resolve_position(target_id)
	var near: Dictionary = view.call("compute_snap", target_pos + Vector3(0.4, 0.0, 0.3), anchor_ids)
	if not _require(bool(near.get("ok", false)) and str(near.get("anchor_id", "")) == target_id, "compute_snap must choose the nearest walkable anchor within 1.6m"):
		return false
	var far: Dictionary = view.call("compute_snap", Vector3(100.0, 0.0, 100.0), anchor_ids)
	if not _require(not bool(far.get("ok", true)), "compute_snap must return ok=false when no anchor is within 1.6m"):
		return false
	var with_non_walkable: Dictionary = view.call("compute_snap", target_pos, [str(_anchor_of_kind(director.anchor_system.location, "look_target").get("id", "")), target_id])
	if not _require(bool(with_non_walkable.get("ok", false)) and str(with_non_walkable.get("anchor_id", "")) == target_id, "compute_snap must ignore non-walkable anchors"):
		return false
	view.free()
	director.scene_manager.free()
	print("  Smart Snap pure compute_snap nearest-anchor/radius behavior OK")
	return true
