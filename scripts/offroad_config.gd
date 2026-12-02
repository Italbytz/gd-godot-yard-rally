class_name OffroadConfig
extends RefCounted

# --- Collision Layers ---
const COLLISION_LAYER_WORLD: int = 1
const COLLISION_LAYER_TRUCKS: int = 2
const COLLISION_LAYER_CHECKPOINTS: int = 4
const COLLISION_LAYER_PICKUPS: int = 8

# --- Surface Types ---
enum SurfaceType {
	DIRT,
	MUD,
	WATER,
	RAMP,
	ASPHALT,
	WASTELAND,
	OIL,
	GRASS,
	SNOW,
	ICE
}

const ASPHALT_SPEED_MULT: float = 1.22
const ASPHALT_GRIP_MULT: float = 1.15
const WASTELAND_SPEED_MULT: float = 1.08
const WASTELAND_GRIP_MULT: float = 0.90
const OIL_GRIP_MULT: float = 0.08
const SNOW_SPEED_MULT: float = 0.86
const SNOW_GRIP_MULT: float = 0.42
const ICE_SPEED_MULT: float = 0.96
const ICE_GRIP_MULT: float = 0.14

# --- Badlands Weapons ---
const BADLANDS_STARTING_AMMO: int = 5
const BADLANDS_SHOT_SPEED: float = 46.0
const BADLANDS_SHOT_COOLDOWN: float = 0.45
const BADLANDS_STUN_DURATION: float = 1.0

# --- 3D GridMap Dimensions ---
const TILE_SIZE: float = 10.0

# --- Base Truck Physics (3D Meter/Sekunde) ---
const BASE_ACCEL: float = 40.0
const BASE_MAX_SPEED: float = 25.0
const BASE_REVERSE_SPEED: float = 10.0
const BASE_BRAKE_FORCE: float = 52.0
const BASE_STEER_SPEED: float = 3.5 # Radian pro Sekunde
const BASE_TIRE_GRIP: float = 0.86 # 0.0 = pure ice, 1.0 = on rails
const TRUCK_BUMP_IMPULSE: float = 11.0

# --- Nitro Turbo ---
const NITRO_BOOST_SPEED: float = 36.0
const NITRO_ACCEL_BOOST: float = 68.0
const NITRO_DURATION: float = 1.3
const NITRO_PRICE: int = 5000
const STARTING_NITROS: int = 3

# --- Z-Elevation Jump Physics (Schanzen auf Y-Achse) ---
const GRAVITY_Z: float = 28.0
const RAMP_LAUNCH_VEL_Z: float = 11.5

# --- Race Settings ---
const DEFAULT_TOTAL_LAPS: int = 3
const WARMUP_DURATION_SECONDS: float = 2.6

# --- Upgrade System ---
const UPGRADE_PRICE: int = 10000
const MAX_UPGRADE_LEVEL: int = 5

# --- Truck Visual Colors & Kenney Models ---
const TRUCK_COLORS: Array[Color] = [
	Color(0.92, 0.22, 0.24), # P1: Red
	Color(0.96, 0.72, 0.20), # P2: Yellow
	Color(0.20, 0.78, 0.36), # P3: Green
	Color(0.68, 0.32, 0.88)  # P4: Purple (The Ironman)
]

const TRUCK_MODEL_PATHS: Array[String] = [
	"res://models/vehicle-truck-red.glb",
	"res://models/vehicle-truck-yellow.glb",
	"res://models/vehicle-truck-green.glb",
	"res://models/vehicle-truck-purple.glb"
]

const TRUCK_NAMES: Array[String] = [
	"RED DEVIL",
	"YELLOW THUNDER",
	"GREEN MACHINE",
	"THE IRONMAN"
]
