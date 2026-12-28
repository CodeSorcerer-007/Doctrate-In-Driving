extends RefCounted
class_name DrCars

# Exact port of Dr. Driving 1.73 car catalogue (src/cars.rs + src/cars_table.rs)

const ABILITY_ENGINE: int = 0
const ABILITY_BRAKE: int = 1
const ABILITY_TIRE: int = 2
const ABILITY_FUEL: int = 3
const ABILITY_COMFORT: int = 4
const ABILITY_DURABILITY: int = 5

const ABILITY_NAMES: Array[String] = ["Engine", "Brake", "Tire", "Fuel", "Comfort", "Durability"]
const CLASS_NAMES: Array[String] = ["A CLASS", "B CLASS", "C CLASS", "S CLASS"]

const PURCHASABLE_CARS: int = 16
const PLAYER_CARS: int = 28
const BUS_CAR: int = 28
const TRUCK_CAR: int = 29
const CAR_COUNT: int = 30

# Price sign convention matches original: 0 = free, < 0 = coins (-price), > 0 = gold (price)
const CAR_TABLE: Array[Dictionary] = [
	{"no": 0, "name": "KOS", "ability": [10, 10, 10, 40, 10, 20], "half_length": 1.62, "half_width": 0.70, "eye": 0.95, "eye_height": 1.18, "wheel_factor": 19.2, "pitch": 0.80, "repair_cost": 100, "price": 0, "wheel_height": 0.248, "wheel_front": 1.11, "wheel_back": 1.25, "wheel_width_ratio": 1.00},
	{"no": 1, "name": "AYH", "ability": [30, 20, 30, 20, 40, 30], "half_length": 2.38, "half_width": 0.83, "eye": 1.10, "eye_height": 1.30, "wheel_factor": 18.0, "pitch": 1.00, "repair_cost": 200, "price": -2000, "wheel_height": 0.275, "wheel_front": 1.391, "wheel_back": 1.547, "wheel_width_ratio": 1.15},
	{"no": 2, "name": "SH", "ability": [20, 30, 20, 30, 30, 40], "half_length": 2.24, "half_width": 0.85, "eye": 1.15, "eye_height": 1.60, "wheel_factor": 18.2, "pitch": 1.00, "repair_cost": 160, "price": -2000, "wheel_height": 0.330, "wheel_front": 1.580, "wheel_back": 1.354, "wheel_width_ratio": 1.19},
	{"no": 3, "name": "ESDAS", "ability": [40, 40, 40, 10, 20, 10], "half_length": 2.15, "half_width": 0.86, "eye": 1.05, "eye_height": 1.30, "wheel_factor": 18.6, "pitch": 0.90, "repair_cost": 240, "price": -5000, "wheel_height": 0.317, "wheel_front": 1.352, "wheel_back": 1.472, "wheel_width_ratio": 1.20},
	{"no": 4, "name": "JUNO", "ability": [15, 15, 15, 45, 15, 25], "half_length": 1.66, "half_width": 0.72, "eye": 1.05, "eye_height": 1.31, "wheel_factor": 19.2, "pitch": 0.80, "repair_cost": 160, "price": -5000, "wheel_height": 0.253, "wheel_front": 1.253, "wheel_back": 1.216, "wheel_width_ratio": 0.96},
	{"no": 5, "name": "SHC", "ability": [35, 25, 35, 25, 45, 35], "half_length": 2.42, "half_width": 0.85, "eye": 1.30, "eye_height": 1.40, "wheel_factor": 18.0, "pitch": 1.00, "repair_cost": 260, "price": -9000, "wheel_height": 0.326, "wheel_front": 1.599, "wheel_back": 1.571, "wheel_width_ratio": 1.19},
	{"no": 6, "name": "SJ", "ability": [25, 35, 25, 35, 35, 45], "half_length": 2.13, "half_width": 0.88, "eye": 1.15, "eye_height": 1.52, "wheel_factor": 18.0, "pitch": 1.00, "repair_cost": 220, "price": -9000, "wheel_height": 0.322, "wheel_front": 1.347, "wheel_back": 1.556, "wheel_width_ratio": 1.23},
	{"no": 7, "name": "JIO", "ability": [45, 45, 45, 15, 25, 15], "half_length": 1.93, "half_width": 0.84, "eye": 1.00, "eye_height": 1.22, "wheel_factor": 18.6, "pitch": 0.90, "repair_cost": 300, "price": 100, "wheel_height": 0.286, "wheel_front": 1.284, "wheel_back": 1.382, "wheel_width_ratio": 1.15},
	{"no": 8, "name": "BKS", "ability": [20, 20, 20, 50, 20, 30], "half_length": 1.76, "half_width": 0.79, "eye": 1.20, "eye_height": 1.34, "wheel_factor": 19.2, "pitch": 0.80, "repair_cost": 220, "price": 100, "wheel_height": 0.297, "wheel_front": 1.108, "wheel_back": 1.371, "wheel_width_ratio": 1.10},
	{"no": 9, "name": "RHS", "ability": [40, 30, 40, 30, 50, 40], "half_length": 2.51, "half_width": 0.89, "eye": 1.30, "eye_height": 1.55, "wheel_factor": 17.8, "pitch": 1.10, "repair_cost": 320, "price": 200, "wheel_height": 0.352, "wheel_front": 1.792, "wheel_back": 1.626, "wheel_width_ratio": 1.28},
	{"no": 10, "name": "YMJ", "ability": [30, 40, 30, 40, 40, 50], "half_length": 2.34, "half_width": 0.88, "eye": 1.15, "eye_height": 1.60, "wheel_factor": 18.6, "pitch": 0.90, "repair_cost": 280, "price": 200, "wheel_height": 0.325, "wheel_front": 1.660, "wheel_back": 1.155, "wheel_width_ratio": 1.24},
	{"no": 11, "name": "KEJ", "ability": [50, 50, 50, 20, 30, 20], "half_length": 2.16, "half_width": 0.90, "eye": 1.00, "eye_height": 1.35, "wheel_factor": 18.6, "pitch": 0.90, "repair_cost": 360, "price": 300, "wheel_height": 0.326, "wheel_front": 1.250, "wheel_back": 1.505, "wheel_width_ratio": 1.32},
	{"no": 12, "name": "ISHS", "ability": [25, 25, 25, 55, 25, 35], "half_length": 1.81, "half_width": 0.80, "eye": 1.20, "eye_height": 1.44, "wheel_factor": 19.2, "pitch": 0.80, "repair_cost": 280, "price": 300, "wheel_height": 0.305, "wheel_front": 1.256, "wheel_back": 1.385, "wheel_width_ratio": 1.10},
	{"no": 13, "name": "KAIST", "ability": [45, 35, 45, 35, 55, 45], "half_length": 2.35, "half_width": 0.89, "eye": 1.00, "eye_height": 1.50, "wheel_factor": 17.8, "pitch": 1.10, "repair_cost": 380, "price": 400, "wheel_height": 0.322, "wheel_front": 1.771, "wheel_back": 1.552, "wheel_width_ratio": 1.24},
	{"no": 14, "name": "JBU", "ability": [35, 45, 35, 45, 45, 55], "half_length": 2.21, "half_width": 0.93, "eye": 1.10, "eye_height": 1.64, "wheel_factor": 18.6, "pitch": 0.90, "repair_cost": 340, "price": 400, "wheel_height": 0.325, "wheel_front": 1.505, "wheel_back": 1.553, "wheel_width_ratio": 1.23},
	{"no": 15, "name": "MANE", "ability": [55, 55, 55, 25, 35, 25], "half_length": 2.20, "half_width": 0.91, "eye": 1.00, "eye_height": 1.30, "wheel_factor": 18.6, "pitch": 1.00, "repair_cost": 420, "price": 500, "wheel_height": 0.309, "wheel_front": 1.496, "wheel_back": 1.430, "wheel_width_ratio": 1.23},
	{"no": 16, "name": "KYUBIN", "ability": [30, 30, 30, 60, 30, 40], "half_length": 1.86, "half_width": 0.84, "eye": 1.00, "eye_height": 1.36, "wheel_factor": 19.2, "pitch": 0.90, "repair_cost": 340, "price": 10, "wheel_height": 0.270, "wheel_front": 1.283, "wheel_back": 1.417, "wheel_width_ratio": 1.10},
	{"no": 17, "name": "SUBIN", "ability": [50, 40, 50, 40, 60, 50], "half_length": 2.44, "half_width": 0.92, "eye": 1.00, "eye_height": 1.50, "wheel_factor": 18.0, "pitch": 1.05, "repair_cost": 440, "price": 20, "wheel_height": 0.340, "wheel_front": 1.768, "wheel_back": 1.439, "wheel_width_ratio": 1.23},
	{"no": 18, "name": "MINHA", "ability": [40, 50, 40, 50, 50, 60], "half_length": 2.49, "half_width": 0.92, "eye": 1.25, "eye_height": 1.70, "wheel_factor": 17.8, "pitch": 1.10, "repair_cost": 400, "price": 20, "wheel_height": 0.365, "wheel_front": 1.758, "wheel_back": 1.751, "wheel_width_ratio": 1.23},
	{"no": 19, "name": "BORAM", "ability": [60, 60, 60, 30, 40, 30], "half_length": 2.22, "half_width": 0.93, "eye": 0.90, "eye_height": 1.35, "wheel_factor": 18.4, "pitch": 0.95, "repair_cost": 480, "price": 30, "wheel_height": 0.329, "wheel_front": 1.361, "wheel_back": 1.487, "wheel_width_ratio": 1.31},
	{"no": 20, "name": "RANI", "ability": [35, 35, 35, 65, 35, 45], "half_length": 2.09, "half_width": 0.89, "eye": 1.00, "eye_height": 1.40, "wheel_factor": 19.2, "pitch": 0.95, "repair_cost": 400, "price": 30, "wheel_height": 0.290, "wheel_front": 1.449, "wheel_back": 1.442, "wheel_width_ratio": 1.21},
	{"no": 21, "name": "AERO", "ability": [55, 45, 55, 45, 65, 55], "half_length": 2.61, "half_width": 0.99, "eye": 1.00, "eye_height": 1.58, "wheel_factor": 18.0, "pitch": 1.20, "repair_cost": 500, "price": 40, "wheel_height": 0.340, "wheel_front": 1.834, "wheel_back": 1.603, "wheel_width_ratio": 1.33},
	{"no": 22, "name": "JANGGI", "ability": [45, 55, 45, 55, 55, 65], "half_length": 2.90, "half_width": 1.08, "eye": 1.60, "eye_height": 2.05, "wheel_factor": 17.8, "pitch": 1.40, "repair_cost": 460, "price": 40, "wheel_height": 0.375, "wheel_front": 2.181, "wheel_back": 1.435, "wheel_width_ratio": 1.33},
	{"no": 23, "name": "KOREA", "ability": [65, 65, 65, 35, 45, 35], "half_length": 2.34, "half_width": 0.97, "eye": 1.05, "eye_height": 1.31, "wheel_factor": 18.4, "pitch": 1.00, "repair_cost": 540, "price": 50, "wheel_height": 0.329, "wheel_front": 1.338, "wheel_back": 1.758, "wheel_width_ratio": 1.34},
	{"no": 24, "name": "NAR", "ability": [40, 40, 40, 70, 40, 50], "half_length": 1.70, "half_width": 0.73, "eye": 1.00, "eye_height": 1.56, "wheel_factor": 19.2, "pitch": 0.95, "repair_cost": 460, "price": 50, "wheel_height": 0.298, "wheel_front": 1.160, "wheel_back": 1.309, "wheel_width_ratio": 0.99},
	{"no": 25, "name": "CHOCO", "ability": [60, 50, 60, 50, 70, 60], "half_length": 2.63, "half_width": 1.09, "eye": 1.00, "eye_height": 1.52, "wheel_factor": 18.0, "pitch": 1.20, "repair_cost": 560, "price": 60, "wheel_height": 0.355, "wheel_front": 1.860, "wheel_back": 1.517, "wheel_width_ratio": 1.45},
	{"no": 26, "name": "WON.H", "ability": [50, 60, 50, 60, 60, 70], "half_length": 2.80, "half_width": 1.02, "eye": 1.60, "eye_height": 1.75, "wheel_factor": 17.8, "pitch": 1.40, "repair_cost": 520, "price": 60, "wheel_height": 0.355, "wheel_front": 1.687, "wheel_back": 1.548, "wheel_width_ratio": 1.38},
	{"no": 27, "name": "CHESS", "ability": [70, 70, 70, 40, 50, 40], "half_length": 1.96, "half_width": 0.93, "eye": 1.00, "eye_height": 1.17, "wheel_factor": 18.4, "pitch": 1.00, "repair_cost": 600, "price": 80, "wheel_height": 0.330, "wheel_front": 1.214, "wheel_back": 1.352, "wheel_width_ratio": 1.38},
	{"no": 28, "name": "BUS", "ability": [10, 10, 30, 10, 10, 10], "half_length": 3.42, "half_width": 0.98, "eye": 2.00, "eye_height": 1.90, "wheel_factor": 14.0, "pitch": 2.00, "repair_cost": 0, "price": 0, "wheel_height": 0.375, "wheel_front": 1.693, "wheel_back": 1.363, "wheel_width_ratio": 1.44},
	{"no": 29, "name": "TRUCK", "ability": [10, 10, 30, 10, 10, 10], "half_length": 4.10, "half_width": 1.10, "eye": 2.00, "eye_height": 2.00, "wheel_factor": 12.0, "pitch": 3.00, "repair_cost": 0, "price": 0, "wheel_height": 0.471, "wheel_front": 2.801, "wheel_back": 2.954, "wheel_width_ratio": 1.63},
]

static func car(i: int) -> Dictionary:
	return CAR_TABLE[clampi(i, 0, CAR_COUNT - 1)]

# Returns "free", "coins", or "gold"
static func price_kind(i: int) -> String:
	var p: int = int(car(i)["price"])
	if p == 0:
		return "free"
	elif p < 0:
		return "coins"
	return "gold"

static func price_amount(i: int) -> int:
	return absi(int(car(i)["price"]))

static func visual_kind(i: int) -> String:
	if i == BUS_CAR:
		return "bus"
	if i == TRUCK_CAR:
		return "truck"
	if i == 22 or i == 26:
		return "van"
	match posmod(i, 4):
		0: return "hatch"
		1: return "sedan"
		2: return "suv"
		_: return "super" if i >= 11 else "coupe"

static func visual_color(i: int) -> Color:
	var pal := [
		Color("d6dbe2"), Color("1e3a5f"), Color("2f6f4e"), Color("c83e2b"),
		Color("e2b714"), Color("3b444e"), Color("0984f8"), Color("ff4518"),
		Color("7c3aed"), Color("16a34a"), Color("f59e0b"), Color("27313f"),
	]
	if i == TRUCK_CAR:
		return Color("e9eef5")
	if i == BUS_CAR:
		return Color("2563eb")
	return pal[i % pal.size()]

# Map Doctrate's 6 garage vehicle IDs to sensible Dr. Driving catalogue defaults
static func from_doctrate_id(vid: int) -> int:
	match vid:
		0: return 0  # Azure GT -> KOS
		1: return 4  # Solara RS -> JUNO
		2: return 2  # Kodiak X -> SH
		3: return 29 # Titan Haul -> TRUCK
		4: return 7  # Spectre PD -> JIO
		5: return 15 # Vortex GT-R -> MANE
		_: return 0
