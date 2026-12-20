class_name LipsyncDriver
extends RefCounted
## Deterministic viseme generation from WAV audio plus mouth-shape application.
## Uses only our own RIFF parser and simple signal analysis (no ffmpeg required).

const VISEMES := ["X", "A", "E", "I", "O", "U"]
const WINDOW_SEC := 0.03
const HUMANIZER_MOUTH_TARGETS := [
	"mouth-scale-vert-incr",
	"mouth-scale-horiz-incr",
	"mouth-scale-depth-incr",
]
const VRM_VISEME_ALIASES := {
	"A": ["a", "aa", "vrc.v_aa", "mouth_a", "moutha"],
	"I": ["i", "ih", "vrc.v_ih", "mouth_i", "mouthi"],
	"U": ["u", "ou", "vrc.v_ou", "mouth_u", "mouthu"],
	"E": ["e", "ee", "vrc.v_ee", "mouth_e", "mouthe"],
	"O": ["o", "oh", "vrc.v_oh", "mouth_o", "moutho"],
}
const VOWEL_FORMANTS := {
	"A": [730.0, 1090.0],
	"E": [530.0, 1840.0],
	"I": [270.0, 2290.0],
	"O": [570.0, 840.0],
	"U": [300.0, 870.0],
}


static func generate_viseme_track(wav_path: String, fps: int = 30) -> Dictionary:
	var safe_fps := fps if fps > 0 else 30
	var parsed := _read_wav_pcm(wav_path)
	if not bool(parsed.get("ok", false)):
		return {
			"ok": false,
			"error": str(parsed.get("error", "Unable to read WAV file.")),
			"fps": safe_fps,
			"duration_sec": 0.0,
			"frames": [],
			"valid_values": [],
		}
	var samples: PackedFloat32Array = parsed.get("samples", PackedFloat32Array())
	var sample_rate := int(parsed.get("sample_rate", 22050))
	if sample_rate <= 0 or samples.size() < 1:
		return {
			"ok": false,
			"error": "Empty WAV audio data.",
			"fps": safe_fps,
			"duration_sec": 0.0,
			"frames": [],
			"valid_values": [],
		}
	var duration := float(samples.size()) / float(sample_rate)
	var frame_count := maxi(1, int(round(duration * float(safe_fps))))
	var peak := 0.0
	for value in samples:
		peak = maxf(peak, absf(value))
	var silence_threshold := maxf(0.0025, peak * 0.035)
	var frames: Array = []
	var window_samples := maxi(16, int(round(WINDOW_SEC * float(sample_rate))))
	for i in range(frame_count):
		var t := float(i) / float(safe_fps)
		var center := int(round(t * float(sample_rate)))
		var start := clampi(center - window_samples / 2, 0, maxi(samples.size() - 1, 0))
		var end := clampi(start + window_samples, 0, samples.size())
		if end - start < 16:
			start = clampi(samples.size() - window_samples, 0, maxi(samples.size() - 1, 0))
			end = samples.size()
		var analysis := _analyse_window(samples, start, end, sample_rate, silence_threshold)
		frames.append({
			"t": t,
			"viseme": str(analysis.get("viseme", "X")),
			"weight": float(analysis.get("weight", 0.0)),
		})
	return {
		"ok": true,
		"error": "",
		"fps": safe_fps,
		"duration_sec": duration,
		"frames": frames,
	}


static func apply_viseme(actor_node: Node, viseme: String, weight: float) -> bool:
	if actor_node == null or not is_instance_valid(actor_node):
		return false
	var clean_viseme := viseme.strip_edges().to_upper()
	if clean_viseme not in VISEMES:
		clean_viseme = "X"
	var clean_weight := clampf(weight, 0.0, 1.0)
	var live := _find_live_humanizer(actor_node)
	if live != null:
		var targets := _humanizer_targets(clean_viseme, clean_weight)
		if live.has_method("set_targets"):
			live.call("set_targets", targets)
			return true
		return false

	return _apply_vrm_viseme(actor_node, clean_viseme, clean_weight)


static func _humanizer_targets(viseme: String, weight: float) -> Dictionary:
	var vert := 0.0
	var horiz := 0.0
	var depth := 0.0
	match viseme:
		"A":
			vert = 0.70
			horiz = 0.18
			depth = 0.15
		"E":
			vert = 0.28
			horiz = 0.48
			depth = 0.08
		"I":
			vert = 0.18
			horiz = 0.58
			depth = 0.04
		"O":
			vert = 0.45
			horiz = 0.06
			depth = 0.38
		"U":
			vert = 0.33
			horiz = 0.02
			depth = 0.46
		_:
			pass
	return {
		"mouth-scale-vert-incr": vert * weight,
		"mouth-scale-horiz-incr": horiz * weight,
		"mouth-scale-depth-incr": depth * weight,
	}


static func _apply_vrm_viseme(actor_node: Node, viseme: String, weight: float) -> bool:
	var shapes := VRMAdapter.collect_blendshapes(actor_node)
	if shapes.is_empty():
		return false
	var matched_any := false
	for key in VRM_VISEME_ALIASES.keys():
		var alias_found := ""
		for alias in VRM_VISEME_ALIASES[key]:
			for shape_name in shapes.keys():
				var normalized := str(shape_name).to_lower().replace(" ", "").replace("_", "")
				if normalized == str(alias).replace("_", "") or normalized == str(alias):
					alias_found = str(shape_name)
					break
			if not alias_found.is_empty():
				break
		if alias_found.is_empty():
			continue
		matched_any = true
		var target_weight := weight if key == viseme else 0.0
		if viseme == "X":
			target_weight = 0.0
		for mesh in shapes[alias_found]:
			if mesh is MeshInstance3D and is_instance_valid(mesh):
				var mi := mesh as MeshInstance3D
				var idx := mi.find_blend_shape_by_name(alias_found)
				if idx >= 0:
					mi.set_blend_shape_value(idx, target_weight)
	return matched_any


static func _find_live_humanizer(actor_node: Node) -> Node:
	if actor_node == null or not is_instance_valid(actor_node):
		return null
	var stack: Array[Node] = [actor_node]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current.has_meta("live"):
			var live: Variant = current.get_meta("live")
			if live != null and is_instance_valid(live) and (live as Object).has_method("set_targets"):
				return live as Node
		if current.has_method("set_targets"):
			return current
		for child in current.get_children():
			stack.append(child)
	return null


static func _analyse_window(
	samples: PackedFloat32Array,
	start: int,
	end: int,
	sample_rate: int,
	silence_threshold: float
) -> Dictionary:
	var count := end - start
	if count < 8:
		return {"viseme": "X", "weight": 0.0}
	var sum_sq := 0.0
	var crossings := 0
	var previous := samples[start]
	for i in range(start, end):
		var value := samples[i]
		sum_sq += value * value
		if (value >= 0.0) != (previous >= 0.0):
			crossings += 1
		previous = value
	var rms := sqrt(sum_sq / float(count))
	if rms < silence_threshold:
		return {"viseme": "X", "weight": 0.0}
	var zcr := float(crossings) / float(count)
	var dominant_hz := zcr * float(sample_rate) / 2.0
	var weight := clampf(rms / maxf(silence_threshold * 5.0, 0.002), 0.05, 1.0)
	# Score the five vowel prototypes with two Goertzel formant probes.
	var best_viseme := "A"
	var best_score := -1.0
	for vowel in VOWEL_FORMANTS.keys():
		var formants: Array = VOWEL_FORMANTS[vowel]
		var score := _goertzel(samples, start, count, sample_rate, float(formants[0]))
		score += _goertzel(samples, start, count, sample_rate, float(formants[1])) * 0.85
		# Blend a gentle zero-crossing prior: high ZCR leans front vowels, low leans back.
		if vowel in ["I", "E"]:
			score *= 0.85 + minf(zcr * 6.0, 0.35)
		elif vowel in ["O", "U"]:
			score *= 0.85 + minf((1.0 - minf(zcr * 4.0, 1.0)) * 0.35, 0.35)
		if score > best_score:
			best_score = score
			best_viseme = str(vowel)
	if dominant_hz <= 0.0:
		best_viseme = "A"
	return {"viseme": best_viseme, "weight": weight}


static func _goertzel(
	samples: PackedFloat32Array,
	start: int,
	count: int,
	sample_rate: int,
	frequency: float
) -> float:
	if frequency <= 0.0 or count <= 0 or sample_rate <= 0:
		return 0.0
	var omega := TAU * frequency / float(sample_rate)
	var coeff := 2.0 * cos(omega)
	var s1 := 0.0
	var s2 := 0.0
	var denominator := maxf(float(count - 1), 1.0)
	for i in range(count):
		var window := 0.5 - 0.5 * cos(TAU * float(i) / denominator)
		var s0 := samples[start + i] * window + coeff * s1 - s2
		s2 = s1
		s1 = s0
	var power := s1 * s1 + s2 * s2 - coeff * s1 * s2
	return maxf(power, 0.0) / float(count)


static func _read_wav_pcm(wav_path: String) -> Dictionary:
	var file := FileAccess.open(wav_path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "WAV file not found or unreadable: %s" % wav_path}
	var file_size := file.get_length()
	if file_size < 44:
		file.close()
		return {"ok": false, "error": "WAV file is too small."}
	var riff := file.get_buffer(4).get_string_from_ascii()
	if riff != "RIFF":
		file.close()
		return {"ok": false, "error": "Not a RIFF file."}
	file.seek(8)
	if file.get_buffer(4).get_string_from_ascii() != "WAVE":
		file.close()
		return {"ok": false, "error": "Not a WAVE file."}
	var audio_format := 0
	var channels := 0
	var sample_rate := 0
	var bits := 0
	var data_offset := -1
	var data_size := 0
	while file.get_position() + 8 <= file_size:
		var chunk_id := file.get_buffer(4).get_string_from_ascii()
		var chunk_size := int(file.get_32())
		var next := file.get_position() + chunk_size + (chunk_size & 1)
		if chunk_id == "fmt ":
			if chunk_size < 16:
				break
			audio_format = int(file.get_16())
			channels = int(file.get_16())
			sample_rate = int(file.get_32())
			file.get_32()
			file.get_16()
			bits = int(file.get_16())
		elif chunk_id == "data":
			data_offset = file.get_position()
			data_size = chunk_size
			break
		file.seek(next)
	if data_offset < 0 or channels <= 0 or sample_rate <= 0 or audio_format not in [1, 3]:
		file.close()
		return {"ok": false, "error": "Unsupported WAV format (PCM 8/16/24/32 required)."}
	var bytes_per_sample := bits / 8
	if bits not in [8, 16, 24, 32] or bytes_per_sample <= 0:
		file.close()
		return {"ok": false, "error": "Unsupported WAV bit depth: %d" % bits}
	var available := file_size - data_offset
	if data_size <= 0 or data_size > available:
		data_size = maxi(available, 0)
	var frame_bytes := bytes_per_sample * channels
	var frame_count := data_size / frame_bytes
	if frame_count <= 0:
		file.close()
		return {"ok": false, "error": "WAV contains no audio frames."}
	file.seek(data_offset)
	var raw := file.get_buffer(frame_count * frame_bytes)
	file.close()
	var samples := PackedFloat32Array()
	samples.resize(frame_count)
	for i in range(frame_count):
		var base := i * frame_bytes
		var mixed := 0.0
		for ch in range(channels):
			var offset := base + ch * bytes_per_sample
			var value := 0.0
			if audio_format == 3 and bits == 32:
				value = raw.decode_float(offset) if false else _read_float32_le(raw, offset)
			elif bits == 8:
				value = (float(raw[offset]) - 128.0) / 128.0
			elif bits == 16:
				var sample16 := int(raw[offset]) | (int(raw[offset + 1]) << 8)
				if sample16 >= 32768:
					sample16 -= 65536
				value = float(sample16) / 32768.0
			elif bits == 24:
				var sample24 := int(raw[offset]) | (int(raw[offset + 1]) << 8) | (int(raw[offset + 2]) << 16)
				if sample24 >= 8388608:
					sample24 -= 16777216
				value = float(sample24) / 8388608.0
			elif bits == 32:
				var sample32 := int(raw[offset]) | (int(raw[offset + 1]) << 8) | (int(raw[offset + 2]) << 16) | (int(raw[offset + 3]) << 24)
				if sample32 >= 2147483648:
					sample32 -= 4294967296
				value = float(sample32) / 2147483648.0
			mixed += value
		samples[i] = mixed / float(channels)
	return {"ok": true, "error": "", "sample_rate": sample_rate, "channels": channels, "bits": bits, "samples": samples}


static func _read_float32_le(raw: PackedByteArray, offset: int) -> float:
	var bits_int := int(raw[offset]) | (int(raw[offset + 1]) << 8) | (int(raw[offset + 2]) << 16) | (int(raw[offset + 3]) << 24)
	var buffer := PackedByteArray()
	buffer.resize(4)
	buffer.encode_u32(0, bits_int)
	return buffer.decode_float(0)
