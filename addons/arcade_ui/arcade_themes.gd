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
		"de": "Classic Dungeon",
		"en": "Classic Dungeon",
		"accent": Color(1.0, 0.78, 0.2),
	},
	ID_KINGSTON: {
		"de": "Kingston Yard (Jamaika)",
		"en": "Kingston Yard (Jamaica)",
		"accent": Color(0.25, 0.85, 0.40),
	},
	ID_SOUNDSYSTEM: {
		"de": "Soundsystem Yard (Dancehall)",
		"en": "Soundsystem Yard (Dancehall)",
		"accent": Color(1.0, 0.58, 0.14),
	},
	ID_CYBER: {
		"de": "Cyber Neon",
		"en": "Cyber Neon",
		"accent": Color(0.0, 0.92, 1.0),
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
