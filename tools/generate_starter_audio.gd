extends SceneTree
## Generates the in-house CC0 ambient loop used as the optional background music asset.
## Procedural, dependency-free, seamless 10s loop at 22050 Hz mono 16-bit PCM.

const OUT_PATH := "res://assets/audio/ambient_loop.wav"
const SAMPLE_RATE := 22050
const DURATION_SEC := 10.0


func _init() -> void:
	_generate()
	quit(0)


func _generate() -> void:
	var frame_count := int(round(SAMPLE_RATE * DURATION_SEC))
	var data := PackedByteArray()
	data.resize(frame_count * 2)
	var two_pi := TAU
	for i in range(frame_count):
		var t := float(i) / float(SAMPLE_RATE)
		var lfo_slow := 0.5 + 0.5 * sin(two_pi * 0.1 * t)
		var lfo_fast := 0.5 + 0.5 * sin(two_pi * 0.2 * t + 1.2)
		var sample := 0.0
		sample += sin(two_pi * 110.0 * t) * 0.16 * (0.82 + 0.18 * lfo_slow)
		sample += sin(two_pi * 165.0 * t) * 0.07 * (0.70 + 0.30 * lfo_fast)
		sample += sin(two_pi * 220.0 * t) * 0.09 * (0.78 + 0.22 * lfo_slow)
		sample += sin(two_pi * 330.0 * t) * 0.035 * (0.65 + 0.35 * lfo_fast)
		sample += sin(two_pi * 440.0 * t) * 0.018 * (0.60 + 0.40 * lfo_slow)
		sample = clampf(sample, -0.95, 0.95)
		data.encode_s16(i * 2, int(round(sample * 32767.0)))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/audio"))
	var file := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Failed to open %s for writing." % OUT_PATH)
		return
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + data.size())
	file.store_buffer("WAVE".to_ascii_buffer())
	file.store_buffer("fmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(1)
	file.store_16(1)
	file.store_32(SAMPLE_RATE)
	file.store_32(SAMPLE_RATE * 2)
	file.store_16(2)
	file.store_16(16)
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(data.size())
	file.store_buffer(data)
	file.close()
	print("Generated CC0 ambient loop: %s (%d frames, %.1fs)" % [OUT_PATH, frame_count, DURATION_SEC])
