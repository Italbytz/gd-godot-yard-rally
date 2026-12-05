class_name ArcadeThemes
extends RefCounted

## Gemeinsame Theme-Registry für die Yard-Spieleserie (kanonische IDs, Namen, Akzentfarben).

const ArcadeI18n = preload("res://addons/arcade_ui/arcade_i18n.gd")

const ID_CLASSIC := "classic"
const ID_KINGSTON := "kingston_yard"
const ID_SOUNDSYSTEM := "soundsystem_yard"
const ID_CYBER := "cyber_neon"

const YARD_IDS: Array[String] = [ID_CLASSIC, ID_KINGSTON, ID_SOUNDSYSTEM, ID_CYBER]

const META := {
	ID_CLASSIC: {
		"de": "Standard",
		"en": "Standard",
		"accent": Color(1.0, 0.78, 0.2),
		"sun_color": Color(1.0, 0.96, 0.88),
		"sun_energy": 1.15,
		"ambient_color": Color(0.55, 0.62, 0.75),
		"ambient_energy": 0.95,
		"glow_intensity": 0.45,
		"glow_bloom": 0.12,
		"bg_color": Color(0.12, 0.14, 0.18),
	},
	ID_KINGSTON: {
		"de": "Negril",
		"en": "Negril",
		"accent": Color(0.25, 0.85, 0.40),
		"sun_color": Color(1.0, 0.92, 0.72),
		"sun_energy": 1.35,
		"ambient_color": Color(0.75, 0.78, 0.64),
		"ambient_energy": 1.05,
		"glow_intensity": 0.55,
		"glow_bloom": 0.10,
		"bg_color": Color(0.10, 0.18, 0.16),
	},
	ID_SOUNDSYSTEM: {
		"de": "Kingston",
		"en": "Kingston",
		"accent": Color(1.0, 0.58, 0.14),
		"sun_color": Color(1.0, 0.78, 0.50),
		"sun_energy": 1.20,
		"ambient_color": Color(0.58, 0.44, 0.36),
		"ambient_energy": 1.0,
		"glow_intensity": 0.75,
		"glow_bloom": 0.16,
		"bg_color": Color(0.10, 0.08, 0.12),
	},
	ID_CYBER: {
		"de": "Shibuya",
		"en": "Shibuya",
		"accent": Color(0.0, 0.92, 1.0),
		"sun_color": Color(0.70, 0.52, 0.95),
		"sun_energy": 1.05,
		"ambient_color": Color(0.24, 0.20, 0.52),
		"ambient_energy": 1.05,
		"glow_intensity": 0.85,
		"glow_bloom": 0.18,
		"bg_color": Color(0.03, 0.03, 0.09),
	},
}


static func all_ids() -> Array[String]:
	return YARD_IDS.duplicate()


static func display_name(theme_id: String) -> String:
	var entry: Dictionary = META.get(theme_id, {})
	if entry.is_empty():
		return theme_id.capitalize()
	return str(entry.get("en" if ArcadeI18n.is_english() else "de", theme_id))


static func accent_color(theme_id: String) -> Color:
	var entry: Dictionary = META.get(theme_id, {})
	return entry.get("accent", Color(1.0, 0.78, 0.2)) as Color


## Wendet die gemeinsame Licht- und Umgebungsstimmung eines Yard-Themes auf Environment + DirectionalLight3D an.
static func apply_to_environment(env: Environment, light: DirectionalLight3D, theme_id: String) -> void:
	var entry: Dictionary = META.get(theme_id, META[ID_CLASSIC])
	if light != null:
		light.light_color = entry.get("sun_color", Color.WHITE) as Color
		light.light_energy = float(entry.get("sun_energy", 1.0))
	if env != null:
		env.background_color = entry.get("bg_color", Color(0.12, 0.14, 0.18)) as Color
		env.ambient_light_color = entry.get("ambient_color", Color(0.5, 0.5, 0.6)) as Color
		env.ambient_light_energy = float(entry.get("ambient_energy", 1.0))
		env.glow_enabled = true
		env.glow_intensity = float(entry.get("glow_intensity", 0.5))
		env.glow_bloom = float(entry.get("glow_bloom", 0.12))
