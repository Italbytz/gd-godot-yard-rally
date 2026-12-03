class_name TrackDefinition
extends RefCounted

## Datengetriebene Strecken-Definition für 3D-GridMap-Arenen.
## Jede Zelle im ASCII-Grid hat die Größe TILE_SIZE x TILE_SIZE (10x10m).
## Symbole:
##   '.' = Dekoration (Wald/Zelte/Leer)
##   '-' = Gerade Ost-West
##   '|' = Gerade Nord-Süd
##   'F' = Start/Ziel Ost-West (Blickrichtung Ost = +X)
##   'R' = Rampe Ost-West
##   'r' = Rampe Nord-Süd
##   '1' = Kurve Nord-Ost (verbindet S+E, d.h. links-oben ┌)
##   '2' = Kurve Nord-West (verbindet S+W, d.h. rechts-oben ┐)
##   '3' = Kurve Süd-West (verbindet N+W, d.h. rechts-unten ┘)
##   '4' = Kurve Süd-Ost (verbindet N+E, d.h. links-unten └)

enum ArenaType {
	OVAL_CLASSIC,
	DOUBLE_JUMP,
	MUD_BOWL,
	SERPENTINE,
	TWIN_LOOPS,
	IRONMAN_FINALE,
	SPRINT_SPEEDWAY,
	SPRINT_CHICANE_GP,
	SPRINT_LONG_CIRCUIT,
	BADLANDS_CANYON,
	BADLANDS_REACTOR,
	BADLANDS_WASTELAND,
	SPLINE_ALPINE_RALLY,
	SPLINE_GP_HAIRPINS,
	SPLINE_SNOW_RALLY,
	SPLINE_DESERT_CANYON,
	KINGSTON_YARD
}

const GenerallyTrkLoader = preload("res://scripts/generally_trk_loader.gd")
const SplineTrackBuilder = preload("res://scripts/spline_track_builder.gd")

static var _custom_arenas: Array[Dictionary] = []
static var _spline_cache: Dictionary = {}

static func reload_custom_tracks(extra_dirs: Array[String] = []) -> int:
	_custom_arenas = GenerallyTrkLoader.load_from_dirs(extra_dirs)
	return _custom_arenas.size()

static func get_arena_count() -> int:
	return ArenaType.size() + _custom_arenas.size()

static func get_arena_data(arena_type: int) -> Dictionary:
	if arena_type >= ArenaType.size():
		var cidx := arena_type - ArenaType.size()
		if cidx >= 0 and cidx < _custom_arenas.size():
			var copy: Dictionary = _custom_arenas[cidx].duplicate()
			copy["id"] = arena_type
			return copy
	match arena_type:
		ArenaType.DOUBLE_JUMP:
			return {
				"id": ArenaType.DOUBLE_JUMP,
				"name": "DOUBLE JUMP STADIUM",
				"desc": "Breites 16:9-High-Speed-Oval mit doppelten Schanzen auf den Geraden.",
				"grid": [
					"...........",
					".1-R---R-2.",
					".|.......|.",
					".|.......|.",
					".4-R-F---3.",
					"..........."
				],
				"start_cell": Vector2i(5, 4),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(6.5, 4.0), Vector2(9.0, 4.0),
					Vector2(9.0, 2.5), Vector2(9.0, 1.0),
					Vector2(7.0, 1.0), Vector2(4.5, 1.0), Vector2(2.0, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 2.5), Vector2(1.0, 4.0), Vector2(3.0, 4.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(5.2, 4.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(9.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(5.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(9.0, 3.2)],
				"water_cells": [Vector2(1.0, 1.8)],
				"pickup_cells": [Vector2(7.5, 4.0), Vector2(9.0, 2.0), Vector2(5.0, 1.0), Vector2(1.0, 3.0)]
			}
		ArenaType.MUD_BOWL:
			return {
				"id": ArenaType.MUD_BOWL,
				"name": "MUD BOWL",
				"desc": "Breite Schlammpassagen und Wasserfurten bremsen unvorsichtige Drifts.",
				"grid": [
					"...........",
					".1-------2.",
					".|.......|.",
					".r.......R.",
					".|.......|.",
					".4---F---3.",
					"..........."
				],
				"start_cell": Vector2i(5, 5),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(6.5, 5.0), Vector2(9.0, 5.0),
					Vector2(9.0, 3.0), Vector2(9.0, 1.0),
					Vector2(6.0, 1.0), Vector2(3.0, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 3.0), Vector2(1.0, 5.0), Vector2(3.0, 5.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(5.2, 5.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(9.0, 3.0), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(5.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 3.0), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(9.0, 4.2), Vector2(3.0, 1.0)],
				"water_cells": [Vector2(7.0, 1.0), Vector2(1.0, 4.2)],
				"pickup_cells": [Vector2(7.5, 5.0), Vector2(9.0, 2.0), Vector2(5.0, 1.0), Vector2(1.0, 2.0)]
			}
		ArenaType.SERPENTINE:
			return {
				"id": ArenaType.SERPENTINE,
				"name": "SERPENTINE CANYON",
				"desc": "Technische 16:9-Strecke mit 45°-Diagonalen und abgeschrägten Kurven.",
				"grid": [
					"............",
					".a----2.....",
					".|....|.....",
					".|....d-2...",
					".|......d-2.",
					".d--F-----c.",
					"............"
				],
				"start_cell": Vector2i(4, 5),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(7.0, 5.0), Vector2(9.6, 5.0), Vector2(9.6, 4.2),
					Vector2(8.2, 4.0), Vector2(7.8, 3.2), Vector2(6.2, 3.0),
					Vector2(6.0, 1.0), Vector2(3.5, 1.0), Vector2(1.3, 1.3),
					Vector2(1.0, 3.0), Vector2(1.3, 4.7), Vector2(2.5, 5.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(4.2, 5.0), "size": Vector3(2.5, 4.0, 10.0)},
					{"cell": Vector2(7.0, 3.0), "size": Vector3(3.0, 4.0, 10.0)},
					{"cell": Vector2(3.5, 1.0), "size": Vector3(2.5, 4.0, 10.0)},
					{"cell": Vector2(1.0, 3.0), "size": Vector3(10.0, 4.0, 2.5)}
				],
				"mud_cells": [Vector2(8.0, 5.0)],
				"water_cells": [Vector2(3.0, 1.0)],
				"oil_cells": [Vector2(6.5, 3.0)],
				"tire_stacks": [Vector2(1.3, 1.3), Vector2(5.75, 3.25), Vector2(9.75, 4.75)],
				"pickup_cells": [Vector2(7.5, 5.0), Vector2(10.0, 4.0), Vector2(3.5, 1.0), Vector2(1.0, 3.0)]
			}
		ArenaType.TWIN_LOOPS:
			return {
				"id": ArenaType.TWIN_LOOPS,
				"name": "FIGURE-8 CROSSING",
				"desc": "Klassische Achter-Kreuzung im 16:9-Stadion – Kollisionsgefahr in der Mitte!",
				"grid": [
					".............",
					".....1-----2.",
					".....|.....|.",
					".1---+-----3.",
					".|...|.......",
					".4-F-3.......",
					"............."
				],
				"start_cell": Vector2i(3, 5),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(4.5, 5.0), Vector2(5.0, 5.0), Vector2(5.0, 3.0),
					Vector2(5.0, 1.0), Vector2(8.0, 1.0), Vector2(11.0, 1.0),
					Vector2(11.0, 3.0), Vector2(8.0, 3.0), Vector2(5.0, 3.0),
					Vector2(2.5, 3.0), Vector2(1.0, 3.0), Vector2(1.0, 5.0), Vector2(2.0, 5.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(3.2, 5.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(8.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(8.0, 3.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 4.0), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(8.0, 1.0)],
				"water_cells": [Vector2(11.0, 2.0)],
				"pickup_cells": [Vector2(5.0, 4.0), Vector2(11.0, 2.5), Vector2(3.0, 3.0), Vector2(1.0, 4.0)]
			}
		ArenaType.IRONMAN_FINALE:
			return {
				"id": ArenaType.IRONMAN_FINALE,
				"name": "IRONMAN FINALE",
				"desc": "Großer 16:9-Meisterschaftskurs mit 8 Kurven, Schanzen, Schlamm und Wasser.",
				"grid": [
					".............",
					".1-R----2....",
					".|......4--2.",
					".r....1----3.",
					".|....|......",
					".4--F-3......",
					"............."
				],
				"start_cell": Vector2i(4, 5),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(5.5, 5.0), Vector2(6.0, 5.0), Vector2(6.0, 3.0),
					Vector2(9.0, 3.0), Vector2(11.0, 3.0), Vector2(11.0, 2.0),
					Vector2(8.0, 2.0), Vector2(8.0, 1.0), Vector2(4.5, 1.0),
					Vector2(1.0, 1.0), Vector2(1.0, 3.0), Vector2(1.0, 5.0), Vector2(2.5, 5.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(4.2, 5.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(9.0, 3.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(5.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 3.5), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(6.0, 1.0), Vector2(6.0, 4.0)],
				"water_cells": [Vector2(1.0, 4.2)],
				"pickup_cells": [Vector2(6.0, 4.5), Vector2(11.0, 2.5), Vector2(5.0, 1.0), Vector2(1.0, 2.0)]
			}
		ArenaType.SPRINT_SPEEDWAY:
			return {
				"id": ArenaType.SPRINT_SPEEDWAY,
				"name": "SUPER SPRINT SPEEDWAY",
				"desc": "Breiter High-Speed-Asphalt ohne Matsch und Sprünge – voller Grip!",
				"mode": "sprint",
				"grid": [
					"...........",
					".1-------2.",
					".|.......|.",
					".|.......|.",
					".4---F---3.",
					"..........."
				],
				"start_cell": Vector2i(5, 4),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(6.5, 4.0), Vector2(9.0, 4.0),
					Vector2(9.0, 2.5), Vector2(9.0, 1.0),
					Vector2(6.0, 1.0), Vector2(3.0, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 2.5), Vector2(1.0, 4.0), Vector2(3.0, 4.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(5.2, 4.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(9.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(5.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [],
				"water_cells": [],
				"pickup_cells": [Vector2(7.5, 4.0), Vector2(9.0, 2.5), Vector2(5.0, 1.0), Vector2(1.0, 2.5)]
			}
		ArenaType.SPRINT_CHICANE_GP:
			return {
				"id": ArenaType.SPRINT_CHICANE_GP,
				"name": "ASPHALT CHICANE GP",
				"desc": "Technischer 16:9-Super-Sprint-Kurs mit zeitgesteuertem Tor und Kreuzung.",
				"mode": "sprint",
				"grid": [
					".............",
					".....1--G--2.",
					".....|.....|.",
					".1---+-----3.",
					".|...|.......",
					".4-F-3.......",
					"............."
				],
				"start_cell": Vector2i(3, 5),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(4.5, 5.0), Vector2(5.0, 5.0), Vector2(5.0, 3.0),
					Vector2(5.0, 1.0), Vector2(8.0, 1.0), Vector2(11.0, 1.0),
					Vector2(11.0, 3.0), Vector2(8.0, 3.0), Vector2(5.0, 3.0),
					Vector2(2.5, 3.0), Vector2(1.0, 3.0), Vector2(1.0, 5.0), Vector2(2.0, 5.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(3.2, 5.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(8.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(8.0, 3.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 4.0), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [],
				"water_cells": [],
				"oil_cells": [Vector2(8.0, 3.0)],
				"tire_stacks": [Vector2(4.75, 1.25), Vector2(10.75, 1.25), Vector2(1.25, 4.75)],
				"pickup_cells": [Vector2(5.0, 4.0), Vector2(11.0, 2.5), Vector2(3.0, 3.0), Vector2(1.0, 4.0)]
			}
		ArenaType.SPRINT_LONG_CIRCUIT:
			return {
				"id": ArenaType.SPRINT_LONG_CIRCUIT,
				"name": "GRAND PRIX CIRCUIT",
				"desc": "Weiter 16:9-Asphalt-Grand-Prix mit 45°-Kurven und Vollgas-Passagen.",
				"mode": "sprint",
				"grid": [
					".............",
					".a------2....",
					".|......d--b.",
					".|....a----c.",
					".|....|......",
					".d--F-c......",
					"............."
				],
				"start_cell": Vector2i(4, 5),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(5.5, 5.0), Vector2(6.0, 5.0), Vector2(6.0, 3.0),
					Vector2(9.0, 3.0), Vector2(11.0, 3.0), Vector2(11.0, 2.0),
					Vector2(8.0, 2.0), Vector2(8.0, 1.0), Vector2(4.5, 1.0),
					Vector2(1.0, 1.0), Vector2(1.0, 3.0), Vector2(1.0, 5.0), Vector2(2.5, 5.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(4.2, 5.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(9.0, 3.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(5.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 3.0), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [],
				"water_cells": [],
				"oil_cells": [Vector2(5.5, 1.0), Vector2(9.5, 3.0)],
				"tire_stacks": [Vector2(1.3, 1.3), Vector2(7.7, 1.3), Vector2(10.7, 2.7)],
				"pickup_cells": [Vector2(6.0, 4.0), Vector2(9.5, 3.0), Vector2(5.0, 1.0), Vector2(1.0, 3.0)]
			}
		ArenaType.BADLANDS_CANYON:
			return {
				"id": ArenaType.BADLANDS_CANYON,
				"name": "BADLANDS CANYON",
				"desc": "Breites Endzeit-Ödland mit Plasmakanonen (Aktionstaste) und Säurepfützen.",
				"mode": "badlands",
				"grid": [
					"...........",
					".1--R----2.",
					".|.......|.",
					".|.......|.",
					".4---F---3.",
					"..........."
				],
				"start_cell": Vector2i(5, 4),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(6.5, 4.0), Vector2(9.0, 4.0),
					Vector2(9.0, 2.5), Vector2(9.0, 1.0),
					Vector2(6.0, 1.0), Vector2(3.0, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 2.5), Vector2(1.0, 4.0), Vector2(3.0, 4.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(5.2, 4.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(9.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(5.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(9.0, 3.2)],
				"water_cells": [Vector2(1.0, 2.0)],
				"pickup_cells": [Vector2(7.5, 4.0), Vector2(9.0, 2.0), Vector2(5.0, 1.0), Vector2(1.0, 3.0)]
			}
		ArenaType.BADLANDS_REACTOR:
			return {
				"id": ArenaType.BADLANDS_REACTOR,
				"name": "REACTOR RING",
				"desc": "Futuristische Achter-Kreuzung mit Bordwaffen und Schranke.",
				"mode": "badlands",
				"grid": [
					".............",
					".....1--G--2.",
					".....|.....|.",
					".1---+-----3.",
					".|...|.......",
					".4-F-3.......",
					"............."
				],
				"start_cell": Vector2i(3, 5),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(4.5, 5.0), Vector2(5.0, 5.0), Vector2(5.0, 3.0),
					Vector2(5.0, 1.0), Vector2(8.0, 1.0), Vector2(11.0, 1.0),
					Vector2(11.0, 3.0), Vector2(8.0, 3.0), Vector2(5.0, 3.0),
					Vector2(2.5, 3.0), Vector2(1.0, 3.0), Vector2(1.0, 5.0), Vector2(2.0, 5.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(3.2, 5.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(8.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(8.0, 3.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 4.0), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(11.0, 2.0)],
				"water_cells": [Vector2(1.0, 4.0)],
				"pickup_cells": [Vector2(5.0, 4.0), Vector2(11.0, 2.5), Vector2(3.0, 3.0), Vector2(1.0, 4.0)]
			}
		ArenaType.BADLANDS_WASTELAND:
			return {
				"id": ArenaType.BADLANDS_WASTELAND,
				"name": "WASTELAND ARENA",
				"desc": "Langer 16:9-Ödland-Parcours mit 45°-Kurven und Feuergefechten.",
				"mode": "badlands",
				"grid": [
					".............",
					".a------2....",
					".|......d--b.",
					".|....a----c.",
					".|....|......",
					".d--F-c......",
					"............."
				],
				"start_cell": Vector2i(4, 5),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(5.5, 5.0), Vector2(6.0, 5.0), Vector2(6.0, 3.0),
					Vector2(9.0, 3.0), Vector2(11.0, 3.0), Vector2(11.0, 2.0),
					Vector2(8.0, 2.0), Vector2(8.0, 1.0), Vector2(4.5, 1.0),
					Vector2(1.0, 1.0), Vector2(1.0, 3.0), Vector2(1.0, 5.0), Vector2(2.5, 5.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(4.2, 5.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(9.0, 3.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(5.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 3.0), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(9.0, 3.0)],
				"water_cells": [Vector2(1.0, 3.5)],
				"oil_cells": [Vector2(5.0, 1.0)],
				"tire_stacks": [Vector2(1.3, 1.3), Vector2(5.75, 3.25), Vector2(10.7, 2.7)],
				"pickup_cells": [Vector2(6.0, 4.0), Vector2(9.5, 3.0), Vector2(5.0, 1.0), Vector2(1.0, 4.0)]
			}
		ArenaType.SPLINE_ALPINE_RALLY:
			if not _spline_cache.has(ArenaType.SPLINE_ALPINE_RALLY):
				var d := SplineTrackBuilder.build_track({
					"name": "ALPINE SPLINE RALLY",
					"desc": "Glatte 16:9-Spline-Rallyestrecke mit weichen S-Kurven und dichtem Tannenwald.",
					"theme": "rally",
					"road_half_width": 5.6,
					"control_points": [
						Vector2(55.0, 58.0), Vector2(90.0, 56.0), Vector2(96.0, 34.0),
						Vector2(76.0, 26.0), Vector2(72.0, 12.0), Vector2(36.0, 14.0),
						Vector2(16.0, 24.0), Vector2(20.0, 52.0)
					],
					"mud_cells": [Vector2(7.0, 2.0), Vector2(2.0, 4.0)],
					"tire_stacks": [Vector2(8.6, 5.1), Vector2(6.8, 1.3), Vector2(1.9, 2.4)]
				})
				d["id"] = ArenaType.SPLINE_ALPINE_RALLY
				_spline_cache[ArenaType.SPLINE_ALPINE_RALLY] = d
			return _spline_cache[ArenaType.SPLINE_ALPINE_RALLY]
		ArenaType.SPLINE_GP_HAIRPINS:
			if not _spline_cache.has(ArenaType.SPLINE_GP_HAIRPINS):
				var d := SplineTrackBuilder.build_track({
					"name": "VELODROME SPLINE GP",
					"desc": "Fließender Asphalt-Grand-Prix mit weichen Curbs, Haarnadeln und Ölflecken.",
					"theme": "sprint",
					"road_half_width": 5.8,
					"control_points": [
						Vector2(55.0, 58.0), Vector2(94.0, 56.0), Vector2(94.0, 16.0),
						Vector2(66.0, 14.0), Vector2(54.0, 34.0), Vector2(34.0, 14.0),
						Vector2(14.0, 20.0), Vector2(16.0, 54.0)
					],
					"oil_cells": [Vector2(5.0, 3.0)],
					"tire_stacks": [Vector2(8.8, 1.6), Vector2(3.3, 1.5), Vector2(1.7, 5.0)]
				})
				d["id"] = ArenaType.SPLINE_GP_HAIRPINS
				_spline_cache[ArenaType.SPLINE_GP_HAIRPINS] = d
			return _spline_cache[ArenaType.SPLINE_GP_HAIRPINS]
		ArenaType.SPLINE_SNOW_RALLY:
			if not _spline_cache.has(ArenaType.SPLINE_SNOW_RALLY):
				var d := SplineTrackBuilder.build_track({
					"name": "NORDIC ICE RALLY",
					"desc": "Verschneite 16:9-Winterrallye mit glatten Eispassagen und schnellen Drifts.",
					"theme": "rally",
					"biome": "snow",
					"road_half_width": 5.8,
					"control_points": [
						Vector2(56.0, 58.0), Vector2(96.0, 54.0), Vector2(98.0, 22.0),
						Vector2(70.0, 14.0), Vector2(48.0, 28.0), Vector2(26.0, 14.0),
						Vector2(14.0, 34.0), Vector2(22.0, 56.0)
					],
					"ice_cells": [Vector2(7.0, 1.5), Vector2(2.0, 4.5)],
					"tire_stacks": [Vector2(9.2, 4.8), Vector2(4.8, 2.2), Vector2(1.8, 2.8)]
				})
				d["id"] = ArenaType.SPLINE_SNOW_RALLY
				_spline_cache[ArenaType.SPLINE_SNOW_RALLY] = d
			return _spline_cache[ArenaType.SPLINE_SNOW_RALLY]
		ArenaType.SPLINE_DESERT_CANYON:
			if not _spline_cache.has(ArenaType.SPLINE_DESERT_CANYON):
				var d := SplineTrackBuilder.build_track({
					"name": "SAHARA DUNES",
					"desc": "Sonnige Wüstenpiste mit weiten Sandkurven und tiefen Dünen-Passagen.",
					"theme": "rally",
					"biome": "desert",
					"road_half_width": 5.8,
					"control_points": [
						Vector2(52.0, 58.0), Vector2(92.0, 56.0), Vector2(102.0, 32.0),
						Vector2(82.0, 14.0), Vector2(54.0, 18.0), Vector2(36.0, 36.0),
						Vector2(16.0, 20.0), Vector2(16.0, 52.0)
					],
					"mud_cells": [Vector2(8.0, 3.0), Vector2(3.0, 4.0)],
					"tire_stacks": [Vector2(8.4, 5.2), Vector2(6.0, 1.4), Vector2(1.8, 3.6)]
				})
				d["id"] = ArenaType.SPLINE_DESERT_CANYON
				_spline_cache[ArenaType.SPLINE_DESERT_CANYON] = d
			return _spline_cache[ArenaType.SPLINE_DESERT_CANYON]
		ArenaType.KINGSTON_YARD:
			return {
				"id": ArenaType.KINGSTON_YARD,
				"name": "KINGSTON YARD",
				"desc": "Tropischer Hinterhof-Schotterkurs mit Sprungschanze, Reggae-Schlammkurve und Wasserfurt.",
				"grid": [
					"...........",
					".1-R--2....",
					".|....|....",
					".|....4--2.",
					".4---F---3.",
					"..........."
				],
				"start_cell": Vector2i(5, 4),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(6.8, 4.0), Vector2(9.0, 4.0),
					Vector2(9.0, 3.0), Vector2(6.0, 3.0),
					Vector2(6.0, 1.0), Vector2(3.5, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 2.5), Vector2(1.0, 4.0), Vector2(3.0, 4.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(5.2, 4.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(7.5, 3.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(3.5, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(8.8, 3.3)],
				"water_cells": [Vector2(1.2, 1.6)],
				"pickup_cells": [Vector2(7.5, 4.0), Vector2(6.0, 2.0), Vector2(2.5, 1.0), Vector2(1.0, 3.2)]
			}
		_:
			# OVAL_CLASSIC
			return {
				"id": ArenaType.OVAL_CLASSIC,
				"name": "CLASSIC STADIUM OVAL",
				"desc": "Das klassische 16:9-Lehm-Oval mit Sprungschanze, Schlammkurve und Wasserpfütze.",
				"grid": [
					"...........",
					".1--R----2.",
					".|.......|.",
					".|.......|.",
					".4---F---3.",
					"..........."
				],
				"start_cell": Vector2i(5, 4),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(6.5, 4.0), Vector2(9.0, 4.0),
					Vector2(9.0, 2.5), Vector2(9.0, 1.0),
					Vector2(6.0, 1.0), Vector2(3.0, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 2.5), Vector2(1.0, 4.0), Vector2(3.0, 4.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(5.2, 4.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(9.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(5.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(8.8, 4.0)],
				"water_cells": [Vector2(1.2, 1.3)],
				"pickup_cells": [Vector2(7.5, 4.0), Vector2(9.0, 2.5), Vector2(5.0, 1.0), Vector2(1.0, 2.5)]
			}
