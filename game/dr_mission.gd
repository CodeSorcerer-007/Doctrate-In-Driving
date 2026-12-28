extends RefCounted
class_name DrMission

# Exact port of Dr. Driving 1.73 mission types and route generation (src/mission.rs / tool.k)

const DrRandom = preload("res://game/dr_rng.gd")

enum {
	SPEED = 0,
	HIGHWAY = 1,
	DRIFT = 2,
	FUEL = 3,
	VIP = 4,
	PARKING = 5,
	BROKEN_BRAKE = 6,
	TRUCK = 7,
	LANE = 8,
}

const NAMES: Array[String] = [
	"SPEED", "HIGHWAY", "DRIFT", "FUEL", "VIP ESCORT", "PARKING", "BROKEN BRAKE", "TRUCK", "LANE"
]

const REL_STRAIGHT: int = 0
const REL_RIGHT: int = 1
const REL_UTURN: int = 2
const REL_LEFT: int = 3

static func blocks_for_mission(m: int) -> int:
	match m:
		TRUCK: return 5
		SPEED: return 6
		HIGHWAY: return 9
		LANE: return 8
		PARKING: return 2
		BROKEN_BRAKE: return 6
		_: return 5

static func start_fuel(m: int) -> float:
	return 100.0 if m == FUEL else 500.0

static func mission_name(m: int) -> String:
	return NAMES[clampi(m, 0, NAMES.size() - 1)]

# MissionInfo (tool.k): one generated course with 20 relative directions + 40 AI traffic picks
class MissionInfo:
	var mission: int = VIP
	var directions: Array[int] = []
	var aicar: Array[int] = []
	var _last: int = -1
	var _last_last: int = -1
	var _last_last_last: int = -1

	func _init(m: int = VIP) -> void:
		mission = m
		directions.resize(20)
		directions.fill(0)
		aicar.resize(40)
		aicar.fill(0)

	# generate(current): pick a different random mission (not Fuel/VIP, not last 3)
	func generate(current: int, rng: DrRandom) -> void:
		var n: int = current
		while true:
			n = ((n + 1) + rng.next_int_bound(8)) % 9
			if n != current and n != _last and n != _last_last and n != _last_last_last and n != FUEL and n != VIP:
				_last_last_last = _last_last
				_last_last = _last
				_last = mission
				mission = n
				generate_directions(rng)
				return

	# generateMissionDirections() — ported statement-for-statement from mission.rs
	func generate_directions(rng: DrRandom) -> void:
		var m: int = mission
		var i4: int = 6 if m == 0 else 5
		if m == 1:
			i4 = 9
		if m == 5:
			i4 = 2
		var i5: int = 6 if m == 6 else i4

		var idx: int = 0
		var z2: bool = false
		var count: int = 0
		var last: int = 0
		var last_last: int = 2
		while idx < 20:
			var chosen: int = 0
			while true:
				var n: int = rng.next_int_bound(4)
				if m == 1 or m == 8:
					chosen = 0
					break
				if m == 5:
					if n != 0 and n != 2 and n != last and (n != 2 or (not z2 and last_last != 2 and m != 5 and m != 2)):
						chosen = n
						break
				elif m != 4 or count < i5 or (n != 0 and n != 2):
					if n != last:
						chosen = n
						break
			directions[idx] = chosen
			if chosen == 2:
				z2 = true
			count += 1
			idx += 1
			last_last = last
			last = chosen

		var n_ai: int = rng.next_int_bound(3)
		for i in 40:
			aicar[i] = n_ai
			n_ai = ((n_ai + 1) + rng.next_int_bound(2)) % 3
