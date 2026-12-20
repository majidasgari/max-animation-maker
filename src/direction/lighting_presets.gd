class_name LightingPresets
extends RefCounted
## Three portable lighting presets tuned for both Mobile and Compatibility renderers.

const PRESET_NAMES := ["morning", "sunset", "night"]


static func get_preset_names() -> Array:
	return PRESET_NAMES.duplicate()


static func apply_preset(environment: Environment, sun: DirectionalLight3D, preset: String) -> bool:
	if preset not in PRESET_NAMES:
		return false
	if environment == null and sun == null:
		return false

	var sun_color := Color("#FFE9C8")
	var sun_energy := 1.15
	var sun_rot := Vector3(-38.0, -35.0, 0.0)
	var bg_color := Color("#7893AE")
	var bg_energy := 0.85
	var ambient_color := Color("#FFE7C9")
	var ambient_energy := 0.55
	var fog_color := Color("#D8D2C0")
	var fog_energy := 0.55
	var fog_density := 0.008
	var fog_scatter := 0.20
	var tonemap_exposure := 1.0
	var saturation := 1.02
	match preset:
		"morning":
			pass
		"sunset":
			sun_color = Color("#FF9C5B")
			sun_energy = 1.35
			sun_rot = Vector3(-14.0, 55.0, 0.0)
			bg_color = Color("#D06A3E")
			bg_energy = 0.65
			ambient_color = Color("#FFB37A")
			ambient_energy = 0.45
			fog_color = Color("#E3A074")
			fog_energy = 0.65
			fog_density = 0.012
			fog_scatter = 0.35
			tonemap_exposure = 1.05
			saturation = 1.08
		"night":
			sun_color = Color("#7EA7D9")
			sun_energy = 0.32
			sun_rot = Vector3(-52.0, 25.0, 0.0)
			bg_color = Color("#08111F")
			bg_energy = 0.45
			ambient_color = Color("#35527F")
			ambient_energy = 0.30
			fog_color = Color("#29415E")
			fog_energy = 0.35
			fog_density = 0.018
			fog_scatter = 0.10
			tonemap_exposure = 0.95
			saturation = 0.92

	if _valid_sun(sun):
		sun.light_color = sun_color
		sun.light_energy = sun_energy
		sun.rotation_degrees = sun_rot
		sun.shadow_enabled = true
		sun.light_specular = 0.35
	if environment != null:
		environment.background_mode = Environment.BG_COLOR
		environment.background_color = bg_color
		environment.background_energy_multiplier = bg_energy
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_color = ambient_color
		environment.ambient_light_energy = ambient_energy
		environment.ambient_light_sky_contribution = 0.0
		environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		environment.tonemap_exposure = tonemap_exposure
		environment.fog_enabled = true
		environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		environment.fog_light_color = fog_color
		environment.fog_light_energy = fog_energy
		environment.fog_density = fog_density
		environment.fog_sun_scatter = fog_scatter
		environment.fog_sky_affect = 0.0
		environment.adjustment_enabled = true
		environment.adjustment_saturation = saturation
		environment.adjustment_brightness = 1.0
		environment.adjustment_contrast = 1.0
	return true


static func _valid_sun(sun: DirectionalLight3D) -> bool:
	return sun != null and is_instance_valid(sun)
