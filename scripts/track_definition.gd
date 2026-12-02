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
	BADLANDS_WASTELAND
}

static func get_arena_count() -> int:
	return ArenaType.size()

static func get_arena_data(arena_type: int) -> Dictionary:
	match arena_type:
		ArenaType.DOUBLE_JUMP:
			return {
				"id": ArenaType.DOUBLE_JUMP,
				"name": "DOUBLE JUMP STADIUM",
				"desc": "High-Speed-Oval mit doppelten Schanzen auf beiden Geraden.",
				"grid": [
					".......",
					".1-R-2.",
					".|...|.",
					".|...|.",
					".4-F-3.",
					"......."
				],
				"start_cell": Vector2i(3, 4),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(4.0, 4.0), Vector2(5.0, 4.0),
					Vector2(5.0, 3.0), Vector2(5.0, 2.0), Vector2(5.0, 1.0),
					Vector2(3.5, 1.0), Vector2(2.0, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 2.0), Vector2(1.0, 3.0), Vector2(1.0, 4.0),
					Vector2(2.5, 4.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(3.2, 4.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(5.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(3.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(5.0, 3.3)],
				"water_cells": [Vector2(1.0, 1.7)],
				"pickup_cells": [Vector2(4.3, 4.0), Vector2(5.0, 2.0), Vector2(2.5, 1.0), Vector2(1.0, 3.0)]
			}
		ArenaType.MUD_BOWL:
			return {
				"id": ArenaType.MUD_BOWL,
				"name": "MUD BOWL",
				"desc": "Breite Schlammpassagen und Wasserfurten bremsen unvorsichtige Drifts.",
				"grid": [
					".......",
					".1---2.",
					".|...|.",
					".r...R.",
					".|...|.",
					".4-F-3.",
					"......."
				],
				"start_cell": Vector2i(3, 5),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(4.2, 5.0), Vector2(5.0, 5.0),
					Vector2(5.0, 3.5), Vector2(5.0, 2.0), Vector2(5.0, 1.0),
					Vector2(3.0, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 2.5), Vector2(1.0, 4.0), Vector2(1.0, 5.0),
					Vector2(2.3, 5.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(3.2, 5.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(5.0, 3.0), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(3.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 3.0), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(5.0, 4.2), Vector2(2.0, 1.0)],
				"water_cells": [Vector2(4.0, 1.0), Vector2(1.0, 4.2)],
				"pickup_cells": [Vector2(4.5, 5.0), Vector2(5.0, 2.2), Vector2(3.0, 1.0), Vector2(1.0, 2.2)]
			}
		ArenaType.SERPENTINE:
			return {
				"id": ArenaType.SERPENTINE,
				"name": "SERPENTINE CANYON",
				"desc": "Technische Innenkurve fordert sauberes Anbremsen und Nitro-Timing.",
				"grid": [
					"........",
					".1----2.",
					".|....|.",
					".|..1-3.",
					".|..|...",
					".4F-3...",
					"........"
				],
				"start_cell": Vector2i(2, 5),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(3.5, 5.0), Vector2(4.0, 5.0), Vector2(4.0, 4.0), Vector2(4.0, 3.0),
					Vector2(5.2, 3.0), Vector2(6.0, 3.0), Vector2(6.0, 1.0),
					Vector2(3.5, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 3.0), Vector2(1.0, 5.0), Vector2(1.6, 5.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(2.2, 5.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(5.0, 3.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(3.5, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 3.0), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(4.0, 3.8)],
				"water_cells": [Vector2(2.5, 1.0)],
				"pickup_cells": [Vector2(4.0, 4.5), Vector2(6.0, 2.0), Vector2(2.0, 1.0), Vector2(1.0, 4.0)]
			}
		ArenaType.TWIN_LOOPS:
			return {
				"id": ArenaType.TWIN_LOOPS,
				"name": "SPEEDWAY CHICANE",
				"desc": "Kompakter Stadionsprint mit schneller West-Schikane.",
				"grid": [
					"........",
					"...1--2.",
					".1-3..|.",
					".|....|.",
					".4--F-3.",
					"........"
				],
				"start_cell": Vector2i(4, 4),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(5.5, 4.0), Vector2(6.0, 4.0),
					Vector2(6.0, 2.5), Vector2(6.0, 1.0),
					Vector2(4.5, 1.0), Vector2(3.0, 1.0), Vector2(3.0, 2.0),
					Vector2(1.5, 2.0), Vector2(1.0, 2.0), Vector2(1.0, 4.0),
					Vector2(3.0, 4.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(4.2, 4.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(6.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(4.5, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 3.0), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(3.0, 2.0)],
				"water_cells": [Vector2(6.0, 3.0)],
				"pickup_cells": [Vector2(5.5, 4.0), Vector2(6.0, 1.5), Vector2(2.0, 2.0), Vector2(2.0, 4.0)]
			}
		ArenaType.IRONMAN_FINALE:
			return {
				"id": ArenaType.IRONMAN_FINALE,
				"name": "IRONMAN FINALE",
				"desc": "Großer Meisterschaftskurs mit Schanzen, Schikane, Schlamm und Wasser.",
				"grid": [
					".........",
					".1-R---2.",
					".|.....|.",
					".r...1-3.",
					".|...|...",
					".4-F-3...",
					"........."
				],
				"start_cell": Vector2i(3, 5),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(4.3, 5.0), Vector2(5.0, 5.0), Vector2(5.0, 4.0), Vector2(5.0, 3.0),
					Vector2(6.2, 3.0), Vector2(7.0, 3.0), Vector2(7.0, 1.0),
					Vector2(4.5, 1.0), Vector2(2.5, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 3.0), Vector2(1.0, 5.0), Vector2(2.2, 5.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(3.2, 5.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(6.0, 3.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(4.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 3.0), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(5.5, 1.0), Vector2(5.0, 4.0)],
				"water_cells": [Vector2(1.0, 4.2)],
				"pickup_cells": [Vector2(4.5, 5.0), Vector2(7.0, 2.0), Vector2(4.5, 1.0), Vector2(1.0, 2.0)]
			}
		ArenaType.SPRINT_SPEEDWAY:
			return {
				"id": ArenaType.SPRINT_SPEEDWAY,
				"name": "SUPER SPRINT SPEEDWAY",
				"desc": "Reiner High-Speed-Asphalt ohne Matsch und Sprünge – voller Grip!",
				"mode": "sprint",
				"grid": [
					".......",
					".1---2.",
					".|...|.",
					".|...|.",
					".4-F-3.",
					"......."
				],
				"start_cell": Vector2i(3, 4),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(4.2, 4.0), Vector2(5.0, 4.0),
					Vector2(5.0, 3.0), Vector2(5.0, 2.0), Vector2(5.0, 1.0),
					Vector2(3.5, 1.0), Vector2(2.0, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 2.0), Vector2(1.0, 3.0), Vector2(1.0, 4.0),
					Vector2(2.2, 4.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(3.2, 4.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(5.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(3.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [],
				"water_cells": [],
				"pickup_cells": [Vector2(4.5, 4.0), Vector2(5.0, 2.0), Vector2(3.0, 1.0), Vector2(1.0, 2.5)]
			}
		ArenaType.SPRINT_CHICANE_GP:
			return {
				"id": ArenaType.SPRINT_CHICANE_GP,
				"name": "ASPHALT CHICANE GP",
				"desc": "Technischer Super-Sprint-Kurs mit schneller Schikane und engem Scheitelpunkt.",
				"mode": "sprint",
				"grid": [
					"........",
					".1--2...",
					".|..4-2.",
					".|....|.",
					".4--F-3.",
					"........"
				],
				"start_cell": Vector2i(4, 4),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(5.2, 4.0), Vector2(6.0, 4.0), Vector2(6.0, 3.0), Vector2(6.0, 2.0),
					Vector2(5.0, 2.0), Vector2(4.0, 2.0), Vector2(4.0, 1.0),
					Vector2(2.5, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 2.5),
					Vector2(1.0, 4.0), Vector2(2.5, 4.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(4.2, 4.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(6.0, 3.0), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(2.5, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [],
				"water_cells": [],
				"pickup_cells": [Vector2(6.0, 2.5), Vector2(4.0, 1.5), Vector2(1.0, 2.0), Vector2(2.5, 4.0)]
			}
		ArenaType.SPRINT_LONG_CIRCUIT:
			return {
				"id": ArenaType.SPRINT_LONG_CIRCUIT,
				"name": "GRAND PRIX CIRCUIT",
				"desc": "Weiter Asphalt-Grand-Prix mit langen Vollgas-Geraden.",
				"mode": "sprint",
				"grid": [
					".........",
					".1-2.....",
					".|.|.....",
					".|.4---2.",
					".|.....|.",
					".4--F--3.",
					"........."
				],
				"start_cell": Vector2i(4, 5),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(5.5, 5.0), Vector2(7.0, 5.0), Vector2(7.0, 4.0), Vector2(7.0, 3.0),
					Vector2(5.0, 3.0), Vector2(3.0, 3.0), Vector2(3.0, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 3.0), Vector2(1.0, 5.0), Vector2(2.5, 5.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(4.2, 5.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(7.0, 4.0), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(5.0, 3.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 3.0), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [],
				"water_cells": [],
				"pickup_cells": [Vector2(6.0, 5.0), Vector2(5.0, 3.0), Vector2(2.0, 1.0), Vector2(1.0, 4.0)]
			}
		ArenaType.BADLANDS_CANYON:
			return {
				"id": ArenaType.BADLANDS_CANYON,
				"name": "BADLANDS CANYON",
				"desc": "Endzeit-Ödland mit Plasmakanonen (Aktionstaste) und Säurepfützen.",
				"mode": "badlands",
				"grid": [
					".......",
					".1-R-2.",
					".|...|.",
					".|...|.",
					".4-F-3.",
					"......."
				],
				"start_cell": Vector2i(3, 4),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(4.2, 4.0), Vector2(5.0, 4.0),
					Vector2(5.0, 3.0), Vector2(5.0, 2.0), Vector2(5.0, 1.0),
					Vector2(3.5, 1.0), Vector2(2.0, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 2.0), Vector2(1.0, 3.0), Vector2(1.0, 4.0),
					Vector2(2.2, 4.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(3.2, 4.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(5.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(3.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(5.0, 3.2)],
				"water_cells": [Vector2(1.0, 2.0)],
				"pickup_cells": [Vector2(4.5, 4.0), Vector2(5.0, 2.0), Vector2(3.0, 1.0), Vector2(1.0, 3.0)]
			}
		ArenaType.BADLANDS_REACTOR:
			return {
				"id": ArenaType.BADLANDS_REACTOR,
				"name": "REACTOR RING",
				"desc": "Futuristischer Reaktorkurs mit Bordwaffen und Schikane.",
				"mode": "badlands",
				"grid": [
					"........",
					".1--2...",
					".|..4-2.",
					".|....|.",
					".4--F-3.",
					"........"
				],
				"start_cell": Vector2i(4, 4),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(5.2, 4.0), Vector2(6.0, 4.0), Vector2(6.0, 3.0), Vector2(6.0, 2.0),
					Vector2(5.0, 2.0), Vector2(4.0, 2.0), Vector2(4.0, 1.0),
					Vector2(2.5, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 2.5),
					Vector2(1.0, 4.0), Vector2(2.5, 4.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(4.2, 4.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(6.0, 3.0), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(2.5, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(4.0, 2.0)],
				"water_cells": [Vector2(1.0, 3.2)],
				"pickup_cells": [Vector2(6.0, 2.5), Vector2(4.0, 1.5), Vector2(1.0, 2.0), Vector2(2.5, 4.0)]
			}
		ArenaType.BADLANDS_WASTELAND:
			return {
				"id": ArenaType.BADLANDS_WASTELAND,
				"name": "WASTELAND ARENA",
				"desc": "Langer Ödland-Parcours mit Feuergefechten auf den Geraden.",
				"mode": "badlands",
				"grid": [
					".........",
					".1-2.....",
					".|.|.....",
					".|.4---2.",
					".|.....|.",
					".4--F--3.",
					"........."
				],
				"start_cell": Vector2i(4, 5),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(5.5, 5.0), Vector2(7.0, 5.0), Vector2(7.0, 4.0), Vector2(7.0, 3.0),
					Vector2(5.0, 3.0), Vector2(3.0, 3.0), Vector2(3.0, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 3.0), Vector2(1.0, 5.0), Vector2(2.5, 5.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(4.2, 5.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(7.0, 4.0), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(5.0, 3.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 3.0), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(5.5, 3.0)],
				"water_cells": [Vector2(1.0, 3.5)],
				"pickup_cells": [Vector2(6.0, 5.0), Vector2(5.0, 3.0), Vector2(2.0, 1.0), Vector2(1.0, 4.0)]
			}
		_:
			# OVAL_CLASSIC
			return {
				"id": ArenaType.OVAL_CLASSIC,
				"name": "CLASSIC STADIUM OVAL",
				"desc": "Das klassische Lehm-Oval mit Sprungschanze, Schlammkurve und Wasserpfütze.",
				"grid": [
					".......",
					".1-R-2.",
					".|...|.",
					".|...|.",
					".4-F-3.",
					"......."
				],
				"start_cell": Vector2i(3, 4),
				"start_yaw": PI * 0.5,
				"waypoints_grid": [
					Vector2(4.2, 4.0), Vector2(5.0, 4.0),
					Vector2(5.0, 3.0), Vector2(5.0, 2.0), Vector2(5.0, 1.0),
					Vector2(3.5, 1.0), Vector2(2.0, 1.0), Vector2(1.0, 1.0),
					Vector2(1.0, 2.0), Vector2(1.0, 3.0), Vector2(1.0, 4.0),
					Vector2(2.2, 4.0)
				],
				"checkpoints_grid": [
					{"cell": Vector2(3.2, 4.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(5.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)},
					{"cell": Vector2(3.0, 1.0), "size": Vector3(2.0, 4.0, 9.0)},
					{"cell": Vector2(1.0, 2.5), "size": Vector3(9.0, 4.0, 2.0)}
				],
				"mud_cells": [Vector2(4.8, 4.0)],
				"water_cells": [Vector2(1.2, 1.3)],
				"pickup_cells": [Vector2(4.3, 4.0), Vector2(5.0, 2.0), Vector2(2.5, 1.0), Vector2(1.0, 3.0)]
			}
