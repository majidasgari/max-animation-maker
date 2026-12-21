class_name PerformanceProfiles
extends RefCounted
## Laptop-friendly Live Preview and full-quality Export rendering profiles.
##
## Both profiles only touch portable Viewport/Environment/DirectionalLight3D
## properties so they are safe to apply on the Mobile and Compatibility
## renderers. Applying "live" always restores every value changed by "export".

const SETTINGS_PATH := "user://studio_settings.cfg"
const SETTINGS_SECTION := "performance"
const SETTINGS_KEY := "preview_profile"
const PROFILES := ["live", "export"]

const LIVE_SETTINGS := {
	"scaling_3d_scale": 0.85,
	"msaa_3d": Viewport.MSAA_DISABLED,
	"screen_space_aa": Viewport.SCREEN_SPACE_AA_DISABLED,
	"shadow_enabled": true,
	"directional_shadow_max_distance": 18.0,
	"directional_shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
	"ssao_enabled": false,
	"glow_enabled": false,
	"volumetric_fog_enabled": false,
	"fog_enabled": true,
}

const EXPORT_SETTINGS := {
	"scaling_3d_scale": 1.0,
	"msaa_3d": Viewport.MSAA_4X,
	"screen_space_aa": Viewport.SCREEN_SPACE_AA_FXAA,
	"shadow_enabled": true,
	"directional_shadow_max_distance": 45.0,
	"directional_shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
	"ssao_enabled": true,
	"glow_enabled": true,
	"volumetric_fog_enabled": false,
	"fog_enabled": true,
}


static func supports_ssao() -> bool:
	var method := RenderingServer.get_current_rendering_method()
	return method == "forward_plus" or method == "gl_compatibility"


static func get_profile_settings(profile: String) -> Dictionary:
	match profile.strip_edges().to_lower():
		"live":
			return LIVE_SETTINGS.duplicate(true)
		"export":
			return EXPORT_SETTINGS.duplicate(true)
	return {}


static func apply_profile(
	viewport: SubViewport,
	environment: Environment,
	sun: DirectionalLight3D,
	profile: String
) -> Dictionary:
	var clean_profile := profile.strip_edges().to_lower()
	if clean_profile not in PROFILES:
		return {
			"ok": false,
			"error": "Invalid performance profile '%s'. Valid: %s" % [profile, ", ".join(PROFILES)],
			"valid_values": PROFILES.duplicate(),
		}
	var settings := get_profile_settings(clean_profile)
	if viewport != null and is_instance_valid(viewport):
		viewport.scaling_3d_scale = float(settings["scaling_3d_scale"])
		viewport.msaa_3d = int(settings["msaa_3d"])
		viewport.screen_space_aa = int(settings["screen_space_aa"])
	if sun != null and is_instance_valid(sun):
		sun.shadow_enabled = bool(settings["shadow_enabled"])
		sun.directional_shadow_max_distance = float(settings["directional_shadow_max_distance"])
		sun.directional_shadow_mode = int(settings["directional_shadow_mode"])
	if environment != null and is_instance_valid(environment):
		# Godot 4.7's Mobile renderer does not support SSAO and logs a warning
		# when the property is enabled. Keep the requested export setting in
		# get_profile_settings(), but only apply SSAO where the renderer supports it.
		environment.ssao_enabled = bool(settings["ssao_enabled"]) and supports_ssao()
		environment.glow_enabled = bool(settings["glow_enabled"])
		environment.volumetric_fog_enabled = bool(settings["volumetric_fog_enabled"])
		environment.fog_enabled = bool(settings["fog_enabled"])
	return {
		"ok": true,
		"error": "",
		"profile": clean_profile,
		"settings": settings,
		"applied_to": {
			"viewport": viewport != null and is_instance_valid(viewport),
			"environment": environment != null and is_instance_valid(environment),
			"sun": sun != null and is_instance_valid(sun),
			"ssao_supported": supports_ssao(),
		},
	}


static func get_saved_preview_profile() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK and cfg.has_section_key(SETTINGS_SECTION, SETTINGS_KEY):
		var value := str(cfg.get_value(SETTINGS_SECTION, SETTINGS_KEY, "live")).strip_edges().to_lower()
		if value in PROFILES:
			return value
	return "live"


static func save_preview_profile(profile: String) -> Dictionary:
	var clean_profile := profile.strip_edges().to_lower()
	if clean_profile not in PROFILES:
		return {
			"ok": false,
			"error": "Invalid performance profile '%s'. Valid: %s" % [profile, ", ".join(PROFILES)],
			"valid_values": PROFILES.duplicate(),
		}
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value(SETTINGS_SECTION, SETTINGS_KEY, clean_profile)
	var err := cfg.save(SETTINGS_PATH)
	if err != OK:
		return {"ok": false, "error": "Could not save performance profile (code %d)." % err}
	return {"ok": true, "error": "", "profile": clean_profile}
