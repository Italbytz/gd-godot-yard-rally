class_name ArcadeI18n
extends RefCounted
## Lightweight i18n helper for arcade_ui (DE/EN) with TranslationServer + ConfigFile persistence.

const SETTINGS_PATH := "user://arcade_settings.cfg"

const STRINGS := {
	"MENU_START": {"de": "SPIEL STARTEN", "en": "START GAME"},
	"MENU_PLAYERS": {"de": "SPIELER & STEUERUNG", "en": "PLAYERS & CONTROLS"},
	"MENU_ARENA": {"de": "ARENA", "en": "ARENA"},
	"MENU_MATCH": {"de": "MATCH & REGELN", "en": "MATCH & RULES"},
	"MENU_SETTINGS": {"de": "EINSTELLUNGEN", "en": "SETTINGS"},
	"MENU_LEADERBOARD": {"de": "BESTENLISTE", "en": "LEADERBOARD"},
	"MENU_QUIT": {"de": "BEENDEN", "en": "QUIT"},
	"MENU_BACK": {"de": "ZURÜCK", "en": "BACK"},
	"SET_MASTER": {"de": "MASTER", "en": "MASTER"},
	"SET_MUSIC": {"de": "MUSIK", "en": "MUSIC"},
	"SET_SFX": {"de": "SFX", "en": "SFX"},
	"SET_FS_ON": {"de": "VOLLBILD: AN", "en": "FULLSCREEN: ON"},
	"SET_FS_OFF": {"de": "VOLLBILD: AUS", "en": "FULLSCREEN: OFF"},
	"SET_TOUCH": {"de": "TOUCH-BUTTONS UMSCHALTEN", "en": "TOGGLE TOUCH BUTTONS"},
	"SET_LANG": {"de": "SPRACHE: DEUTSCH", "en": "LANGUAGE: ENGLISH"},
	"PAUSE_TITLE": {"de": "PAUSE", "en": "PAUSE"},
	"PAUSE_RESUME": {"de": "FORTSETZEN", "en": "RESUME"},
	"PAUSE_RESTART": {"de": "NEUSTART", "en": "RESTART"},
	"PAUSE_LOBBY": {"de": "ZURÜCK ZUR LOBBY", "en": "BACK TO LOBBY"},
	"PAUSE_HINT": {"de": "[D-Pad / ↑↓] Wählen  |  [←→] Regler  |  [A] OK  |  [B/Esc] Weiter", "en": "[D-Pad / ↑↓] Select  |  [←→] Slider  |  [A] OK  |  [B/Esc] Resume"},
	"OVER_REMATCH": {"de": "▶ REMATCH", "en": "▶ REMATCH"},
	"OVER_LOBBY": {"de": "ZURÜCK ZUR LOBBY", "en": "BACK TO LOBBY"},
	"CARD_PLAYER_FMT": {"de": "SPIELER %d", "en": "PLAYER %d"},
	"CARD_TEAM": {"de": "TEAM", "en": "TEAM"},
	"CARD_CONTROLS": {"de": "STEUERUNG", "en": "CONTROLS"},
	"MODAL_ENTER_NAME": {"de": "SPIELERNAME EINGEBEN", "en": "ENTER PLAYER NAME"},
	"MODAL_CANCEL": {"de": "ABBRECHEN", "en": "CANCEL"},
	"PICKER_FILTER_TITLE": {"de": "FILTER WÄHLEN", "en": "CHOOSE FILTER"},
	"PICKER_CLOSE": {"de": "SCHLIESSEN", "en": "CLOSE"},
	"PICKER_ALL": {"de": "ALLE", "en": "ALL"},
	"PICKER_ACTIVE": {"de": "AKTIV", "en": "ACTIVE"},
	"PICKER_EMPTY": {"de": "Keine Arenen in diesem Filter.", "en": "No arenas in this filter."},
	"PICKER_NO_ARENA": {"de": "KEINE ARENA", "en": "NO ARENA"},
	"PICKER_IN_POOL_FMT": {"de": "Im Pool: %d / %d", "en": "In Pool: %d / %d"},
	"PICKER_POOL_ON": {"de": "IM POOL: AN", "en": "IN POOL: ON"},
	"PICKER_POOL_OFF": {"de": "IM POOL: AUS", "en": "IN POOL: OFF"},
	"PICKER_ON": {"de": "AN", "en": "ON"},
	"PICKER_OFF": {"de": "AUS", "en": "OFF"},
	"PICKER_FILTER_FMT": {"de": "FILTER: %s (%d)", "en": "FILTER: %s (%d)"},
	"SERIES_ROUND_OVER_FMT": {"de": "RUNDE %d BEENDET", "en": "ROUND %d COMPLETE"},
	"SERIES_NEXT_ROUND": {"de": "▶ NÄCHSTE RUNDE", "en": "▶ NEXT ROUND"},
	"SERIES_CHAMPION_FMT": {"de": "🏆 TURNIERSIEGER: %s", "en": "🏆 CHAMPION: %s"},
	"SERIES_ROUND_FMT": {"de": "RUNDE %d / %d", "en": "ROUND %d / %d"},
	"SERIES_TARGET_FMT": {"de": "RUNDE %d  •  ZIEL: %d", "en": "ROUND %d  •  TARGET: %d"},
	"SERIES_MODE_SINGLE": {"de": "MODUS: EINZELMATCH", "en": "MODE: SINGLE MATCH"},
	"SERIES_MODE_FIRST_TO": {"de": "MODUS: FIRST TO N", "en": "MODE: FIRST TO N"},
	"SERIES_MODE_CUP": {"de": "MODUS: CUP (N RUNDEN)", "en": "MODE: CUP (N ROUNDS)"},
	"SERIES_TARGET_WINS_FMT": {"de": "◀ SIEGE ZUM WIN: %d ▶", "en": "◀ WINS TO WIN: %d ▶"},
	"SERIES_TARGET_ROUNDS_FMT": {"de": "◀ RUNDEN: %d ▶", "en": "◀ ROUNDS: %d ▶"}
}

static func is_english() -> bool:
	return not TranslationServer.get_locale().to_lower().begins_with("de")

static func t(key: String) -> String:
	var entry: Dictionary = STRINGS.get(key, {})
	if not entry.is_empty():
		return str(entry.get("en" if is_english() else "de", key))
	var tr_res := TranslationServer.translate(key)
	if tr_res != key and tr_res != "":
		return tr_res
	return key

static func init_locale() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var saved := str(cfg.get_value("general", "locale", ""))
		if saved == "de" or saved == "en":
			TranslationServer.set_locale(saved)
			return saved
	var cur := TranslationServer.get_locale().to_lower()
	var loc := "de" if cur.begins_with("de") else "en"
	TranslationServer.set_locale(loc)
	return loc

static func set_locale(loc: String) -> void:
	var clean := "en" if loc.to_lower().begins_with("en") else "de"
	TranslationServer.set_locale(clean)
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("general", "locale", clean)
	cfg.save(SETTINGS_PATH)

static func toggle_locale() -> String:
	var next_loc := "de" if is_english() else "en"
	set_locale(next_loc)
	return next_loc
