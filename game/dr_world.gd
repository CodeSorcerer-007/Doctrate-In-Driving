extends RefCounted
class_name DrWorld

# Exact port of Dr. Driving 1.73 World model, driving physics & mission state machine
# (src/world.rs / drdriving.l + tool.l + tool.c)

const DrMath = preload("res://game/dr_math.gd")
const DrRandom = preload("res://game/dr_rng.gd")
const DrCars = preload("res://game/dr_cars.gd")
const DrMission = preload("res://game/dr_mission.gd")
const DrSave = preload("res://game/dr_save.gd")
const DrTraffic = preload("res://game/dr_traffic.gd")

const MODE_STARTING: int = 2
const MODE_PLAYING: int = 3
const MODE_SUCCESS: int = 5
const MODE_MULTI_ENDING: int = 7

const GEAR_P: int = 0
const GEAR_R: int = 1
const GEAR_N: int = 2
const GEAR_D: int = 3

const MAX_RUN_SECONDS: float = 180.0

# 25-entry ring buffer for lagged chase camera (tool.c)
class AngleHistory:
	var _index: int = 0
	var _time: Array[float] = []
	var _angle: Array[float] = []

	func _init() -> void:
		clear()

	func clear() -> void:
		_index = 0
		_time.resize(25)
		_time.fill(0.15)
		_angle.resize(25)
		_angle.fill(180.0)

	func insert(dt: float, angle: float) -> void:
		_index = (_index + 1) % 25
		_time[_index] = dt
		_angle[_index] = angle

	func last_angle(t: float) -> float:
		var i: int = _index
		var acc: float = 0.0
		for k in 25:
			i = _index - k
			if i < 0:
				i += 25
			var ft: float = _time[i]
			if acc + ft > t:
				break
			acc += ft
		var j: int = i - 1
		if j < 0:
			j = i + 24
		var total: float = _time[i] + acc
		var w1: float = t - acc
		var w2: float = total - t
		var a: float = _angle[i]
		var b: float = _angle[j]
		if absf(b - a) > 180.0:
			if b > a:
				b -= 360.0
			else:
				a -= 360.0
		var r: float = (b * w1 + a * w2) / maxf(0.00001, w1 + w2)
		while r > 360.0:
			r -= 360.0
		while r < 0.0:
			r += 360.0
		return r

# Vehicle (tool.l)
class DrVehicle:
	var kind: int = 0
	var cx: float = 0.0
	var cy: float = 0.0
	var x: float = 0.0
	var y: float = 0.0
	var angle: float = 0.0
	var wheel_angle: float = 0.0
	var wheel_factor: float = 0.0
	var pitch: float = 0.0
	var half_width: float = 0.0
	var v: Vector2 = Vector2.ZERO
	var a: Vector2 = Vector2.ZERO
	var circle_org: Array = []
	var circle_cur: Array = []
	var circle_danger: Dictionary = DrMath.make_circle(0.0, 0.0, 2.5)
	var cell_x: int = 0
	var cell_y: int = 0
	var mission_distance: float = 0.0
	var ang_distance: float = 0.0
	var ang_velocity: float = 0.0
	var wheel_height: float = 0.0
	var braking: bool = false
	var travel_time: float = 0.0
	var rating: int = 0
	var country: int = 0
	var name: String = ""

	func _init() -> void:
		for _i in 4:
			circle_org.append(DrMath.make_circle())
			circle_cur.append(DrMath.make_circle())

	func set_car(p_kind: int, p_cx: float, p_cy: float, p_angle: float) -> void:
		var info: Dictionary = DrCars.car(p_kind)
		kind = p_kind
		cx = p_cx
		cy = p_cy
		cell_x = DrMath.java_round(p_cx / DrMath.BLOCK_F)
		cell_y = DrMath.java_round(p_cy / DrMath.BLOCK_F)
		angle = p_angle
		wheel_height = float(info["wheel_height"])
		ang_distance = 0.0
		ang_velocity = 50.0 / wheel_height
		pitch = float(info["pitch"])
		wheel_factor = float(info["wheel_factor"])
		var l: float = float(info["half_length"])
		var w: float = float(info["half_width"])
		circle_org[0] = DrMath.make_circle(0.0, 0.0, sqrt(l * l + w * w))
		circle_org[1] = DrMath.make_circle(0.0, 0.0, w)
		circle_org[2] = DrMath.make_circle(0.0, w - l, w)
		circle_org[3] = DrMath.make_circle(0.0, l - w, w)
		half_width = w
		braking = false
		var rad: float = DrMath.DEG2RAD * p_angle
		x = p_cx - pitch * sin(rad)
		y = p_cy + pitch * cos(rad)
		move_to()

	func change_type(p_kind: int) -> void:
		var k: int = mini(p_kind, 27)
		var info: Dictionary = DrCars.car(k)
		kind = k
		cell_x = DrMath.java_round(cx / DrMath.BLOCK_F)
		cell_y = DrMath.java_round(cy / DrMath.BLOCK_F)
		wheel_height = float(info["wheel_height"])
		ang_distance = 0.0
		ang_velocity = 50.0 / wheel_height
		pitch = float(info["pitch"])
		wheel_factor = float(info["wheel_factor"])

	func reset() -> void:
		angle = 0.0
		wheel_angle = 0.0
		for i in 4:
			circle_org[i] = DrMath.make_circle()
			circle_cur[i] = DrMath.make_circle()

	func move_to() -> void:
		for i in 4:
			var oc: Vector2 = circle_org[i]["c"]
			var rv: Vector2 = DrMath.vec2_rotate_deg(Vector2(oc.x, oc.y - pitch), angle)
			circle_cur[i] = DrMath.make_circle(x + rv.x, y + rv.y, float(circle_org[i]["r"]))
		var dv: Vector2 = DrMath.vec2_rotate_deg(Vector2(0.0, -pitch), angle)
		circle_danger = DrMath.make_circle(x + dv.x, y + dv.y, 2.5)

	# 20-unit-wide road corridor centered on each 140-unit grid line + diamond junction allowance
	func collides_building() -> bool:
		var b: float = DrMath.BLOCK_F
		var c0: Dictionary = circle_cur[0]
		var c0c: Vector2 = c0["c"]
		var c0r: float = float(c0["r"])
		var gx: float = float(cell_x) * b
		var gy: float = float(cell_y) * b
		if c0c.x - c0r > gx - 10.0 and c0c.x + c0r < gx + 10.0:
			return false
		if c0c.y - c0r > gy - 10.0 and c0c.y + c0r < gy + 10.0:
			return false
		for i in range(1, 4):
			var c: Dictionary = circle_cur[i]
			var cc: Vector2 = c["c"]
			var cr: float = float(c["r"])
			var in_x: bool = (cc.x - cr > gx - 10.0 and cc.x + cr < gx + 10.0)
			var in_y: bool = (cc.y - cr > gy - 10.0 and cc.y + cr < gy + 10.0)
			if not in_x and not in_y and absf(cc.x - gx) + absf(cc.y - gy) >= 20.0 - cr:
				return true
		return false

var mission: int = DrMission.VIP
var car_mode: int = 0
var online: bool = false
var endless: bool = false # Doctrate extra: Free Drive (no finish checkpoint)
var disable_accidents: bool = false # optional test/assist hook
var difficulty: int = 1 # 0 Rookie, 1 Pro (exact Dr. Driving), 2 Master
var traffic_density: int = 1 # 0 Light, 1 Normal (exact Dr. Driving), 2 Heavy
var weather_wet: bool = false # slight wet-road grip loss when raining
var manual_gear_enabled: bool = false
var manual_gear_sel: int = 1 # 1..6 when manual_gear_enabled
var park_stage: int = 0 # 0 Pull-in, 1 Reverse [R], 2 Tight parallel
var park_reversed: bool = false
var rng: DrRandom
var info_cur: DrMission.MissionInfo
var info_online: DrMission.MissionInfo

var player: DrVehicle = DrVehicle.new()
var opponent: DrVehicle = DrVehicle.new()

var barricades: Array = []
var centersplit: Array = []
var checkpoint: Dictionary = DrMath.make_zone(0.0, 0.0, false)
var parking: Dictionary = DrMath.make_zone(0.0, 0.0, false)
var professor: Dictionary = DrMath.make_zone(0.0, 0.0, false)
var driver: Dictionary = DrMath.make_zone(0.9, 0.9, false)
var cars: Array = []
var _cur_ai: int = 0
var poslist: AngleHistory = AngleHistory.new()
var vec_inertia: Vector2 = Vector2.ZERO
var _last_barricade: int = 0
var _next_barricade: int = 4

var curr_dir: Vector2i = Vector2i(1, 0)
var next_dir: Vector2i = Vector2i(1, 0)
var next_r_dir: Vector2i = Vector2i(-1, 0)

# Route progress
var cur: Vector2i = Vector2i.ZERO
var dst: Vector2i = Vector2i.ZERO
var nxt: Vector2i = Vector2i.ZERO
var blocks_passed: int = 0
var blocks_for_mission: int = 5
var rel_dir_last: int = 0
var rel_dir_cur: int = 0
var rel_dir_next: int = 0
var now_turning: bool = false
var turn_start_time: float = 0.0
var _prepared_for_next: bool = false
var _flipped_last_barricades: bool = false
var g_cx: float = 0.0
var g_cy: float = 0.0
var g_dx: float = 0.0
var g_dy: float = 0.0

# Dynamics
var gear: int = GEAR_D
var speed: float = 0.0
var speed_last: float = 0.0
var speed_max: float = 0.0
var engine_power: float = 2.0
var brake_power: float = 6.0
var tire_power: float = 11.0
var fuel_consume: float = 1.0
var comfort_consume: float = 1.0
var drifting: bool = false
var emergency: bool = false
var blinker: int = 0
var in_parking_lot: bool = false

# Run stats
var gas_left: float = 500.0
var gas_initial: float = 500.0
var score: float = 0.0
var score_last: float = 0.0
var travel_time: float = 0.0
var travel_distance: float = 0.0
var drift_distance: float = 0.0
var brake_time: float = 0.0
var coins_acquired: int = 0
var perfect_turns: int = 0
var sub_mission_count: int = 0
var sub_mission_lane: int = -1
var travel_distance_at_sub_mission: float = 0.0

func _init(p_car_mode: int = 0, seed_val: Variant = null) -> void:
	car_mode = p_car_mode
	barricades.clear()
	for i in 8:
		barricades.append(DrMath.make_zone(9.5, 2.2, true) if (i % 2 == 0) else DrMath.make_zone(2.2, 9.5, true))
	centersplit.clear()
	for i in 4:
		var cs := DrMath.make_zone(0.22 if i < 2 else 60.0, 60.0 if i < 2 else 0.22, true)
		centersplit.append(cs)
	rng = DrRandom.new(int(seed_val)) if seed_val != null else DrRandom.from_entropy()
	info_cur = DrMission.MissionInfo.new(DrMission.VIP)
	info_online = DrMission.MissionInfo.new(DrMission.VIP)
	cars.clear()
	for _i in DrTraffic.MAX_TRAFFIC:
		cars.append(DrTraffic.new())

static func _side(save: DrSave) -> float:
	return 1.0 if save.right_driver else -1.0

func setup_online(info: DrMission.MissionInfo, opp_car: int, opp_name: String, opp_rating: int, opp_country: int) -> void:
	online = true
	mission = info.mission
	info_online.mission = info.mission
	info_online.directions = info.directions.duplicate()
	info_online.aicar = info.aicar.duplicate()
	opponent.change_type(opp_car)
	opponent.name = opp_name
	opponent.rating = opp_rating
	opponent.country = opp_country

func clear_online() -> void:
	online = false

func apply_opponent_update(t: float, dist: float, p_cx: float, p_cy: float, vx: float, vy: float, ang: float) -> void:
	for val in [t, dist, p_cx, p_cy, vx, vy, ang]:
		if not is_finite(val):
			return
	var ex: float = p_cx - opponent.cx
	var ey: float = p_cy - opponent.cy
	var far_away: bool = (ex * ex + ey * ey) > (15.0 * 15.0)
	var fresh: bool = opponent.travel_time <= 0.0
	var k: float = 1.0 if (far_away or fresh) else 0.6
	opponent.cx += ex * k
	opponent.cy += ey * k
	var da: float = DrMath.angle_diff_deg(ang, opponent.angle)
	opponent.angle = ang if k >= 1.0 else (opponent.angle + da * k)
	opponent.v = Vector2(vx, vy)
	opponent.mission_distance = dist
	opponent.travel_time = t
	opponent.cell_x = DrMath.java_round(opponent.cx / DrMath.BLOCK_F)
	opponent.cell_y = DrMath.java_round(opponent.cy / DrMath.BLOCK_F)

func init_map(save: DrSave) -> void:
	checkpoint["active"] = false
	driver["active"] = false
	parking["active"] = false
	professor["active"] = false
	vec_inertia = Vector2.ZERO
	curr_dir = DrMath.grid_dir_from_index(0)
	for c in cars:
		c.visible = false
	for b in barricades:
		b["active"] = false
	player.set_car(car_mode, _side(save) * 4.8 + 1960.0, 1904.0, 180.0)
	player.braking = true

func change_mission(delta: int) -> void:
	var i: int = mission + delta
	if i > 8:
		i = 0
	mission = i if i >= 0 else 8

func change_mission_random() -> void:
	var cur_m: int = mission
	var n: int = cur_m
	while n == cur_m:
		n = ((cur_m + 1) + rng.next_int_bound(8)) % 9
	mission = n

func change_car(dir: int, save: DrSave) -> void:
	var i: int = car_mode
	for _k in 28:
		i += dir
		if i > 27:
			i = 0
		if i < 0:
			i = 27
		if (i < 16 and save.has_car[i]) or (i >= 16 and save.car_rent[i] > 0):
			break
	if i != car_mode:
		car_mode = i
		if online:
			player.change_type(car_mode)
		else:
			player.set_car(car_mode, _side(save) * 4.8 + 1960.0, 1904.0, 180.0)
			player.braking = true

func prepare_race(save: DrSave) -> void:
	now_turning = false
	emergency = false
	blinker = 0
	speed = 0.0
	speed_last = 0.0
	speed_max = 0.0
	brake_time = 0.0
	coins_acquired = 0
	perfect_turns = 0
	sub_mission_count = 0
	gear = GEAR_D
	travel_distance = 0.0
	drift_distance = 0.0
	travel_distance_at_sub_mission = 0.0
	checkpoint["active"] = false
	parking["active"] = false
	professor["active"] = false
	driver["active"] = false
	in_parking_lot = false
	park_reversed = false
	_prepared_for_next = false
	_flipped_last_barricades = false
	blocks_passed = 0
	travel_time = 0.0
	turn_start_time = 0.0

	if mission == DrMission.TRUCK:
		car_mode = DrCars.TRUCK_CAR
	blocks_for_mission = 999999 if endless else DrMission.blocks_for_mission(mission)
	gas_left = 999999.0 if endless else DrMission.start_fuel(mission)
	gas_initial = gas_left

	player.a = Vector2.ZERO
	player.v = Vector2.ZERO
	player.mission_distance = 0.0
	opponent.mission_distance = 0.0

	cur = Vector2i(14, 20)
	dst = Vector2i(14, 21)
	nxt = Vector2i(14, 22)
	curr_dir = DrMath.grid_dir_from_index(2)
	next_dir = DrMath.grid_dir_from_index(2)
	next_r_dir = Vector2i(-next_dir.x, -next_dir.y)
	rel_dir_last = 2
	rel_dir_cur = 0
	rel_dir_next = 0
	sub_mission_lane = -1

	var c: int = car_mode
	var damage: int = save.car_damage[c]
	var f3: float = 1.0
	if mission != DrMission.TRUCK:
		var d: int = mini(damage, 9000)
		if d > 1000:
			f3 = float(11000 - d) * 1.0e-4
	var ab: Array = DrCars.car(c)["ability"]
	var up: Array = save.upgrade[c]
	engine_power = (float(ab[0] + up[0]) * f3 * 0.029) + 2.9
	brake_power = (float(ab[1] + up[1]) * f3 * 0.08) + 7.0
	tire_power = ((float(ab[2] + up[2]) * f3 * 0.12) + 15.5) * (0.90 if weather_wet else 1.0)
	var diff_fuel: float = [0.82, 1.0, 1.18][clampi(difficulty, 0, 2)]
	fuel_consume = (60.0 / ((float(ab[3] + up[3]) * f3) + 20.0)) * diff_fuel
	comfort_consume = 170.0 / ((float(ab[4] + up[4]) * f3) + 40.0)

	if mission == DrMission.VIP or mission == DrMission.FUEL or mission == DrMission.BROKEN_BRAKE:
		score = 150.0
	else:
		score = 135.0
	score_last = float(save.record[clampi(mission, 0, 8)]) * 0.01

	player.reset()
	for tc in cars:
		tc.visible = false
	poslist.clear()
	var s_off: float = _side(save) * 4.8
	var y_off: float = 100.0 if (mission == DrMission.HIGHWAY or mission == DrMission.LANE) else 30.0
	player.set_car(c, float(cur.x) * 140.0 + s_off, float(cur.y) * 140.0 + y_off, 180.0)

	if mission == DrMission.TRUCK:
		opponent.kind = DrCars.TRUCK_CAR
	opponent.cx = player.cx
	opponent.cy = player.cy
	opponent.angle = 180.0
	opponent.v = Vector2.ZERO
	opponent.mission_distance = 0.0
	opponent.travel_time = 0.0

	update_center_split()
	var px: float = float(cur.x) * 140.0
	var py: float = float(cur.y) * 140.0
	barricades[_next_barricade]["rect"]["c"] = Vector2(px, py - 32.0)
	barricades[_next_barricade + 1]["rect"]["c"] = Vector2(px + 32.0, py)
	barricades[_next_barricade + 2]["rect"]["c"] = Vector2(px, py + 32.0)
	barricades[_next_barricade + 3]["rect"]["c"] = Vector2(px - 32.0, py)

	if online:
		info_cur.directions = info_online.directions.duplicate()
		info_cur.aicar = info_online.aicar.duplicate()
	else:
		info_cur.mission = DrMission.SPEED if endless else mission
		info_cur.generate_directions(rng)
	_cur_ai = 0
	blocks_passed = 0
	rel_dir_last = 2
	rel_dir_cur = 0
	rel_dir_next = 0
	find_next_mission(save)

# ------------------------------------------------------------ route / zones

func find_next_mission(save: DrSave) -> void:
	var rel: int = int(info_cur.directions[blocks_passed % 20])
	rel_dir_next = rel
	var idx: int = DrMath.grid_dir_turned_index(next_dir, rel)
	next_dir = DrMath.grid_dir_from_index(idx)
	next_r_dir = Vector2i(-next_dir.x, -next_dir.y)
	nxt = dst + next_dir
	_prepared_for_next = false
	_flipped_last_barricades = false
	update_barricade()
	clear_far_away_cars()
	if rel_dir_next == 0:
		prepare_cars_for_straight(save)

	if endless or blocks_passed <= blocks_for_mission:
		return
	var cx_i: int = cur.x
	var cy_i: int = cur.y
	var dx_i: int = dst.x
	var dy_i: int = dst.y
	var mid_x: float = float(((cx_i + dx_i) * 140) / 2)
	var mid_y: float = float(((cy_i + dy_i) * 140) / 2)
	if mission != DrMission.VIP and mission != DrMission.PARKING:
		checkpoint["active"] = true
		if mission == DrMission.DRIFT and drift_distance < 40.0:
			checkpoint["active"] = false
		if mission == DrMission.LANE and sub_mission_count < 12:
			checkpoint["active"] = false
		checkpoint["rect"]["c"] = Vector2(mid_x, mid_y)
		if cx_i == dx_i:
			checkpoint["rect"]["hy"] = 2.0
			checkpoint["rect"]["hx"] = 10.0
		else:
			checkpoint["rect"]["hy"] = 10.0
			checkpoint["rect"]["hx"] = 2.0
		return
	parking["active"] = true
	var pk_c := Vector2(mid_x, mid_y)
	var pr_c := Vector2(mid_x, mid_y)
	var side: float = 1.0 if save.right_driver else -1.0
	if cx_i == dx_i:
		var dir_v: float = -1.0 if cy_i > dy_i else 1.0
		pk_c.x += dir_v * 8.0 * side
		pr_c.x += dir_v * 5.0 * side
		parking["rect"]["hx"] = 10.0
		parking["rect"]["hy"] = 2.0
		professor["rect"]["hx"] = 10.0
		professor["rect"]["hy"] = 2.0
	else:
		var dir_v: float = 1.0 if cx_i > dx_i else -1.0
		pk_c.y += dir_v * 8.0 * side
		pr_c.y += dir_v * 5.0 * side
		parking["rect"]["hx"] = 2.0
		parking["rect"]["hy"] = 10.0
		professor["rect"]["hx"] = 2.0
		professor["rect"]["hy"] = 10.0
	parking["rect"]["c"] = pk_c
	professor["rect"]["c"] = pr_c

func update_barricade() -> void:
	var tmp: int = _next_barricade
	_next_barricade = _last_barricade
	_last_barricade = tmp
	for b in barricades:
		b["active"] = true
	var arrive: int = DrMath.grid_dir_index(curr_dir)
	barricades[_last_barricade + arrive]["active"] = false
	var parking_phase: bool = (not endless) and blocks_passed > blocks_for_mission and (mission == DrMission.VIP or mission == DrMission.PARKING)
	if not parking_phase:
		var leave: int = DrMath.grid_dir_index(next_dir)
		barricades[leave + _next_barricade]["active"] = false
		barricades[_next_barricade + ((arrive + 2) % 4)]["active"] = false
	var gx: float = float(dst.x) * 140.0
	var gy: float = float(dst.y) * 140.0
	barricades[_next_barricade]["rect"]["c"] = Vector2(gx, gy - 32.0)
	barricades[_next_barricade + 1]["rect"]["c"] = Vector2(gx + 32.0, gy)
	barricades[_next_barricade + 2]["rect"]["c"] = Vector2(gx, gy + 32.0)
	barricades[_next_barricade + 3]["rect"]["c"] = Vector2(gx - 32.0, gy)
	for b in barricades:
		if not bool(b["active"]):
			continue
		for tc in cars:
			if tc.visible and DrMath.rect_rect(tc.rec, b["rect"]):
				tc.visible = false

func flip_last_barricade() -> void:
	for i in 4:
		var z: Dictionary = barricades[_last_barricade + i]
		z["active"] = not bool(z["active"])
	for i in 4:
		var z: Dictionary = barricades[_last_barricade + i]
		if bool(z["active"]):
			for tc in cars:
				if tc.visible and DrMath.rect_rect(tc.rec, z["rect"]):
					tc.visible = false

func update_center_split() -> void:
	var x_v: float = float(player.cell_x * 140)
	var y_v: float = float(player.cell_y * 140)
	centersplit[0]["rect"]["c"] = Vector2(x_v, y_v - 70.0)
	centersplit[1]["rect"]["c"] = Vector2(x_v, y_v + 70.0)
	centersplit[2]["rect"]["c"] = Vector2(x_v - 70.0, y_v)
	centersplit[3]["rect"]["c"] = Vector2(x_v + 70.0, y_v)

func advance_block(save: DrSave) -> bool:
	if now_turning and g_dx < 122.0 and g_dy < 122.0:
		now_turning = false
	if not _prepared_for_next:
		if rel_dir_next == 2:
			if g_dx < 13.0 and g_dy < 13.0:
				_prepared_for_next = true
				var cd := Vector2(float(curr_dir.x), float(curr_dir.y))
				for tc in cars:
					if tc.visible and (tc.dir.x != cd.x or tc.dir.y != cd.y):
						tc.visible = false
				prepare_cars_except_straight(save)
		elif g_dx < 30.0 and g_dy < 30.0:
			_prepared_for_next = true
			prepare_cars_except_straight(save)
	if not _flipped_last_barricades and (g_cx > 50.0 or g_cy > 50.0):
		clear_across_cars()
		_flipped_last_barricades = true
		flip_last_barricade()
	if g_dx < 20.0 and g_dy < 20.0:
		if rel_dir_next != 0:
			if not now_turning:
				turn_start_time = travel_time
			now_turning = true
		else:
			now_turning = false
	if g_dx >= 10.0 or g_dy >= 10.0:
		return false
	blocks_passed += 1
	_prepared_for_next = false
	_flipped_last_barricades = false
	cur = dst
	dst = nxt
	curr_dir = next_dir
	rel_dir_last = rel_dir_cur
	rel_dir_cur = rel_dir_next
	update_center_split()
	return true

func current_lane() -> int:
	var d: float = g_dx if curr_dir.x == 0 else g_dy
	return clampi(int(d / 3.2), 0, 2)

func make_sub_mission() -> void:
	if (not bool(parking["active"])
		and sub_mission_lane < 0
		and travel_distance >= travel_distance_at_sub_mission + 20.0
		and (g_cx >= 12.0 or g_cy >= 12.0)
		and (g_dx >= 20.0 or g_dy >= 20.0)):
		sub_mission_lane = ((current_lane() + 1) + rng.next_int_bound(2)) % 3

func complete_sub_mission() -> bool:
	var lane: int = sub_mission_lane
	if bool(parking["active"]) or lane < 0 or lane > 2:
		return false
	if g_cx < 11.0 and g_cy < 11.0:
		return false
	if g_dx < 11.0 and g_dy < 11.0:
		return false
	var d: float = g_dy if curr_dir.x != 0 else g_dx
	if absf((float(lane) * 3.2 + 1.6) - d) > 1.5 - player.half_width:
		return false
	var a_v: float = player.angle
	while a_v > 90.0:
		a_v -= 90.0
	if a_v > 5.0 and a_v < 85.0:
		return false
	sub_mission_lane = -1
	travel_distance_at_sub_mission = travel_distance
	coins_acquired += 1
	sub_mission_count += 1
	return true

func pass_check_point() -> bool:
	if endless:
		return false
	if mission != DrMission.VIP and mission != DrMission.PARKING:
		return bool(checkpoint["active"]) and DrMath.circle_rect(player.circle_cur[0], checkpoint["rect"])
	if not bool(parking["active"]):
		return false
	in_parking_lot = false
	var pc: Vector2 = parking["rect"]["c"]
	var tol_pos: float = 0.55 if park_stage == 2 else 0.8
	if absf(pc.x - player.cx) > tol_pos or absf(pc.y - player.cy) > tol_pos:
		return false
	var a_v: float = player.angle
	var tol_a: float = 4.0 if park_stage == 2 else 8.0
	if curr_dir.x == 0 and ((a_v > 90.0 - tol_a - 2.0 and a_v < 90.0 + tol_a + 2.0) or (a_v > 270.0 - tol_a - 2.0 and a_v < 270.0 + tol_a + 2.0)):
		return false
	if curr_dir.y == 0 and (a_v < tol_a + 2.0 or a_v > 360.0 - tol_a - 2.0 or (a_v > 180.0 - tol_a - 2.0 and a_v < 180.0 + tol_a + 2.0)):
		return false
	while a_v > 90.0:
		a_v -= 90.0
	if a_v > tol_a and a_v < 90.0 - tol_a:
		return false
	if park_stage == 1 and not park_reversed:
		return false
	in_parking_lot = true
	if gear != GEAR_P:
		return false
	professor["active"] = true
	return true

func on_change_success() -> void:
	if mission == DrMission.VIP or mission == DrMission.PARKING:
		return
	if curr_dir.x == 0:
		player.v.x = 0.0
	if curr_dir.y == 0:
		player.v.y = 0.0
	player.angle = float(DrMath.grid_dir_index(curr_dir) * 90)
	var lane: int = current_lane()
	var fx: float = player.cx + player.v.x * 0.4
	var fy: float = player.cy + player.v.y * 0.4
	for tc in cars:
		var tc_c: Vector2 = tc.rec["c"]
		if tc.visible and tc.lane == lane and absf(fx - tc_c.x) <= 15.0 and absf(fy - tc_c.y) <= 15.0:
			tc.visible = false
	for b in barricades:
		b["active"] = false

# ------------------------------------------------------------ collisions

func _circles_hit(r: Dictionary) -> bool:
	if not DrMath.circle_rect(player.circle_cur[0], r):
		return false
	for i in range(1, 4):
		if DrMath.circle_rect(player.circle_cur[i], r):
			return true
	return false

func _collides_barricade() -> bool:
	for b in barricades:
		if bool(b["active"]) and _circles_hit(b["rect"]):
			return true
	for c in centersplit:
		if _circles_hit(c["rect"]):
			return true
	return false

func _collides_cars() -> bool:
	for tc in cars:
		if tc.visible and _circles_hit(tc.rec):
			return true
	return false

func check_danger() -> bool:
	var ang: int = DrMath.grid_dir_index(curr_dir) * 90
	for tc in cars:
		if tc.visible and tc.angle == ang and DrMath.circle_rect(player.circle_danger, tc.rec):
			return true
	return false

func check_collision() -> bool:
	if disable_accidents:
		return false
	return player.collides_building() or _collides_barricade() or _collides_cars()

func check_accident() -> bool:
	var hit: bool = check_collision()
	if hit:
		place_driver()
	return hit

func _driver_spot_free() -> bool:
	var d: Dictionary = driver["rect"]
	if _circles_hit(d):
		return false
	for b in barricades:
		if bool(b["active"]) and DrMath.rect_rect(d, b["rect"]):
			return false
	for c in centersplit:
		if DrMath.rect_rect(d, c["rect"]):
			return false
	for tc in cars:
		if tc.visible and DrMath.rect_rect(d, tc.rec):
			return false
	var gx: float = float(player.cell_x * 140)
	var gy: float = float(player.cell_y * 140)
	var dc: Vector2 = d["c"]
	var hx: float = float(d["hx"])
	var hy: float = float(d["hy"])
	if dc.x - hx > gx - 10.0 and dc.x + hx < gx + 10.0:
		return true
	return dc.y - hy > gy - 10.0 and dc.y + hy < gy + 10.0

func place_driver() -> void:
	for i in 20:
		var rad: float = DrMath.DEG2RAD * player.angle
		var v := Vector2(sin(rad), -cos(rad))
		v = DrMath.vec2_rotate_deg(v, float(270 - i * 18)) * 3.0
		driver["rect"]["c"] = Vector2(player.cx + v.x, player.cy + v.y)
		if _driver_spot_free():
			break
	driver["active"] = true

# ------------------------------------------------------------ physics step

func update(dt_in: float, game_mode: int, accel_in: bool, brake_in_raw: bool, steer_in: float) -> void:
	drifting = false
	var dt: float = minf(dt_in, 0.1)
	if game_mode == MODE_PLAYING:
		travel_time += dt
	var steer: float = steer_in if (game_mode == MODE_PLAYING or game_mode == MODE_STARTING) else 0.0

	player.braking = false
	var brake_in: bool = false if mission == DrMission.BROKEN_BRAKE else brake_in_raw

	var brake: bool = false
	var accel: bool = false
	if game_mode == MODE_PLAYING:
		if (not endless) and travel_time > MAX_RUN_SECONDS:
			brake = true
			accel = false
		else:
			brake = brake_in
			accel = accel_in
		if gas_left < 0.0:
			accel = false
		elif accel:
			var k: float = 1.0
			if speed_last < 5.0: k = 1.6
			elif speed_last < 10.0: k = 1.5
			elif speed_last < 15.0: k = 1.4
			elif speed_last < 20.0: k = 1.3
			elif speed_last < 25.0: k = 1.2
			elif speed_last < 30.0: k = 1.1
			if not endless:
				gas_left -= fuel_consume * dt_in * k
		elif not endless:
			gas_left -= 0.2 * dt_in * fuel_consume
	elif game_mode == MODE_STARTING:
		brake = brake_in
		accel = true
	elif game_mode == MODE_SUCCESS or game_mode == MODE_MULTI_ENDING:
		brake = true
		accel = false
	else:
		brake = brake_in
		accel = accel_in

	player.a = Vector2.ZERO
	var p_rad: float = DrMath.DEG2RAD * player.angle
	var car_dir: Vector2 = DrMath.vec2_norm(Vector2(sin(p_rad), -cos(p_rad)))
	var move_dir: Vector2 = DrMath.vec2_norm(player.v)
	speed_last = speed
	var sl: float = speed_last

	# Creep when nearly stopped
	if sl < 2.0 and gas_left > 0.0 and game_mode == MODE_PLAYING:
		if gear == GEAR_D:
			player.a += car_dir * 1.0
		elif gear == GEAR_R:
			player.a += car_dir * -1.0
		if not accel and not brake and not endless:
			gas_left -= 0.8 * dt_in * fuel_consume
	if gas_left < 0.0:
		player.a += move_dir * -2.0
	if brake:
		if game_mode == MODE_PLAYING and sl > 3.0:
			brake_time += dt
		if game_mode == MODE_SUCCESS or game_mode == MODE_MULTI_ENDING:
			player.a += move_dir * (-sl * 0.5)
		else:
			player.a += move_dir * (-brake_power)
		player.braking = true
	elif accel:
		var eng_eff: float = engine_power
		if manual_gear_enabled and gear == GEAR_D:
			var g_idx: int = clampi(manual_gear_sel, 1, 6) - 1
			var g_caps := [9.0, 16.5, 24.5, 33.0, 42.5, 64.0]
			var g_mult := [1.22, 1.10, 1.0, 0.92, 0.85, 0.80]
			eng_eff = 0.0 if sl >= float(g_caps[g_idx]) else engine_power * float(g_mult[g_idx])
		if gear == GEAR_D:
			player.a += car_dir * eng_eff
		elif gear == GEAR_R:
			player.a += car_dir * (-engine_power)

	# Rolling / air drag (plus online leader rubber-banding)
	var vv: Vector2 = player.v
	if sl > 0.1:
		if game_mode == MODE_PLAYING and online:
			var opp_d: float = opponent.mission_distance
			var me_d: float = player.mission_distance
			if opp_d > 10.0 and me_d > 10.0 and me_d > opp_d + 20.0:
				player.a += vv * (((-0.2 / sl) - 0.08) - sl * 0.0025)
		player.a += vv * (((-0.2 / sl) - 0.07) - sl * 0.0015)
	else:
		player.a += vv * (-0.07 - sl * 0.0015)

	# Tire grip / drift split: velocity correction beyond tire_power*dt becomes drift
	var heading: Vector2
	if gear == GEAR_R:
		heading = Vector2(-sin(p_rad) * sl, cos(p_rad) * sl)
	else:
		heading = Vector2(sin(p_rad) * sl, -cos(p_rad) * sl)
	var inertia: Vector2 = heading - player.v
	vec_inertia = inertia
	var drift_v: Vector2 = inertia
	var inertia_len: float = inertia.length()
	var grip: float = tire_power
	if inertia_len > grip * dt:
		drifting = true
		drift_v *= (grip * dt) / inertia_len
	player.v += player.a * dt + drift_v
	if brake and sl < 0.5:
		player.v = Vector2.ZERO

	if game_mode == MODE_PLAYING and online:
		var ov: Vector2 = opponent.v
		var ol: float = ov.length()
		opponent.cx += ov.x * dt
		opponent.cy += ov.y * dt
		var ostep: float = ol * dt
		opponent.mission_distance += ostep
		opponent.ang_distance += ostep * opponent.ang_velocity

	speed = player.v.length()

	if game_mode == MODE_PLAYING or game_mode == MODE_SUCCESS or game_mode == MODE_MULTI_ENDING:
		var wheel: float = steer * player.wheel_factor
		player.wheel_angle = wheel
		if sl > 0.3:
			if gear == GEAR_D:
				player.angle += wheel * sl * dt
			elif gear == GEAR_R:
				player.angle -= wheel * sl * dt
		player.angle = DrMath.wrap_deg_360(player.angle)
		player.x += player.v.x * dt
		player.y += player.v.y * dt
		player.ang_distance += speed * dt * player.ang_velocity

		var along: float = (float(dst.y * 140) - player.y) if curr_dir.x == 0 else (float(dst.x * 140) - player.x)
		player.mission_distance = float(blocks_passed * 140 + 130) - absf(along)
		travel_distance += speed * dt
		if drifting:
			drift_distance += (inertia_len - tire_power * dt) * dt
		player.move_to()
		var n_rad: float = DrMath.DEG2RAD * player.angle
		player.cx = player.x + sin(n_rad) * player.pitch
		player.cy = player.y - cos(n_rad) * player.pitch
		player.cell_x = DrMath.java_round(player.cx / DrMath.BLOCK_F)
		player.cell_y = DrMath.java_round(player.cy / DrMath.BLOCK_F)
	else:
		player.wheel_angle = 0.0

	if game_mode != MODE_STARTING:
		var snap_cars: Array = []
		for tc in cars:
			if tc.visible:
				snap_cars.append(tc.duplicate_car())
		if not snap_cars.is_empty():
			for i in cars.size():
				if cars[i].visible:
					cars[i].update(dt, player.circle_cur, barricades, snap_cars)

	g_cx = absf(float(cur.x * 140) - player.cx)
	g_cy = absf(float(cur.y * 140) - player.cy)
	g_dx = absf(float(dst.x * 140) - player.cx)
	g_dy = absf(float(dst.y * 140) - player.cy)

	if (not endless) and blocks_passed > blocks_for_mission and mission == DrMission.DRIFT and drift_distance > 40.0:
		checkpoint["active"] = true
	if speed > speed_max:
		speed_max = speed

	if mission == DrMission.VIP:
		score = 150.0 - (((travel_time * 0.4) + drift_distance) + (brake_time * 0.5)) * comfort_consume
	elif mission == DrMission.FUEL:
		score = (gas_left * 150.0) / maxf(1.0, gas_initial)
	elif mission == DrMission.BROKEN_BRAKE or mission == DrMission.TRUCK:
		score = 150.0 - travel_time
	elif mission == DrMission.PARKING:
		score = 135.0 - travel_time * 2.0
	else:
		score = 135.0 - travel_time
	poslist.insert(dt, player.angle)

# ------------------------------------------------------------ AI traffic management

func _add_cars(kind: int, cell: Vector2i, gdir: Vector2i, offset: float, lane: int, accel_kmh: int, init_kmh: int, vmax_kmh: int, rd: bool) -> void:
	for i in cars.size():
		if not cars[i].visible:
			var k: int = kind
			if k >= car_mode:
				k += 1
			k = clampi(k, 0, DrCars.CAR_COUNT - 1)
			cars[i].setup(i, k, cell.x, cell.y, gdir, offset, lane, accel_kmh, init_kmh, vmax_kmh, rd)
			return

func _next_ai_pick() -> int:
	var val: int = int(info_cur.aicar[_cur_ai % 40])
	_cur_ai += 1
	return val

static func _half_len(kind: int) -> float:
	return float(DrCars.car(kind)["half_length"])

func clear_across_cars() -> void:
	for tc in cars:
		if not tc.visible:
			continue
		if curr_dir.x == 0 and tc.dir.y == 0.0:
			tc.visible = false
		if curr_dir.y == 0 and tc.dir.x == 0.0:
			tc.visible = false

func clear_far_away_cars() -> void:
	var px: float = player.cx
	var py: float = player.cy
	for tc in cars:
		if tc.visible:
			var cc: Vector2 = tc.rec["c"]
			if absf(cc.x - px) + absf(cc.y - py) > 140.0:
				tc.visible = false

func clear_zone(cx_i: int, cy_i: int, gdir: Vector2i) -> void:
	var fx: float = float(((cx_i * 4) + gdir.x * 3) * 140) / 4.0
	var fy: float = float(((cy_i * 4) + gdir.y * 3) * 140) / 4.0
	for tc in cars:
		if tc.visible and tc.dir.x == float(gdir.x) and tc.dir.y == float(gdir.y):
			var cc: Vector2 = tc.rec["c"]
			if absf(fx - cc.x) + absf(fy - cc.y) < 70.0:
				tc.visible = false

func prepare_cars_except_straight(save: DrSave) -> void:
	if rel_dir_next == 0:
		return
	var rd: bool = save.right_driver
	var nd: Vector2i = next_dir
	var nrd: Vector2i = next_r_dir
	var lane_seed: int = rng.next_int_bound(3)
	var kind: int = rng.next_int_bound(29)
	var final_approach: bool = (not endless) and blocks_passed >= blocks_for_mission and (mission == DrMission.VIP or mission == DrMission.PARKING)
	if not final_approach:
		var last_lane: int = lane_seed
		var d_vdelta: int = [-4, 0, 5][clampi(difficulty, 0, 2)]
		var wave_n: int = maxi(1, 2 + (clampi(traffic_density, 0, 2) - 1))
		for i in wave_n:
			var pick: int = _next_ai_pick()
			var k1: int = ((kind + 1) + rng.next_int_bound(28)) % 29
			var base: float = float(i * 21 + 38)
			var jitter: float = (rng.next_float() - 0.5) * 4.0
			_add_cars(k1, dst, nd, base + jitter * (4.5 - _half_len(k1)), (pick + 1) % 3, 4, i + 10, maxi(12, i * 4 + 30 + d_vdelta), rd)
			kind = ((k1 + 1) + rng.next_int_bound(24)) % 25
			var j2: float = (rng.next_float() - 0.5) * 4.0 * (4.5 - _half_len(kind))
			_add_cars(kind, dst, nd, base + j2, (pick + 2) % 3, 4, i + 10, maxi(12, i * 4 + 32 + d_vdelta), rd)
			last_lane = pick
		kind = ((kind + 1) + rng.next_int_bound(28)) % 29
		var j: float = (rng.next_float() - 0.5) * 4.0 * (4.5 - _half_len(kind)) + 80.0
		_add_cars(kind, dst, nd, j, last_lane, 4, 12, maxi(14, 38 + d_vdelta), rd)
		lane_seed = last_lane
	else:
		for i in 9:
			if i == 4:
				continue # the gap where the player parks!
			kind = ((kind + 1) + rng.next_int_bound(22)) % 27
			_add_cars(kind, dst, nd, float(i) * 6.25 + 45.0, 2, 0, 0, 0, rd)
	for i in 4:
		var k: int = ((kind + 1) + rng.next_int_bound(28)) % 29
		lane_seed = 1 if lane_seed != 1 else (((lane_seed + 1) + rng.next_int_bound(2)) % 3)
		var base: float = float((i - 1) * 21 + 28)
		var jitter: float = (rng.next_float() - 0.5) * 4.0
		_add_cars(k, nxt, nrd, base + jitter * (4.5 - _half_len(k)), (lane_seed + 1) % 3, 4, i + 1, 32, rd)
		kind = ((k + 1) + rng.next_int_bound(28)) % 29
		var j2: float = (rng.next_float() - 0.5) * 4.0 * (4.5 - _half_len(kind))
		_add_cars(kind, nxt, nrd, base + j2, (lane_seed + 2) % 3, 4, i + 1, 32, rd)

func prepare_cars_for_straight(save: DrSave) -> void:
	var rd: bool = save.right_driver
	var nd: Vector2i = next_dir
	var nrd: Vector2i = next_r_dir
	clear_zone(dst.x, dst.y, nd)
	var kind: int = rng.next_int_bound(29)
	var lane: int = rng.next_int_bound(3)
	var d_vdelta_s: int = [-4, 0, 5][clampi(difficulty, 0, 2)]
	var dens_off: int = clampi(traffic_density, 0, 2) - 1
	if mission == DrMission.HIGHWAY or mission == DrMission.LANE:
		var hw_n: int = maxi(2, 4 + dens_off)
		for i in hw_n:
			var pick: int = _next_ai_pick()
			var k1: int = ((kind + 1) + rng.next_int_bound(28)) % 29
			var base: float = float(i * 21 + 28)
			var jitter: float = (rng.next_float() - 0.5) * 3.0
			_add_cars(k1, dst, nd, base + jitter * (4.5 - _half_len(k1)), (pick + 1) % 3, 4, i + 12, maxi(16, 38 + d_vdelta_s), rd)
			kind = ((k1 + 1) + rng.next_int_bound(28)) % 29
			var j2: float = (rng.next_float() - 0.5) * 3.0 * (4.5 - _half_len(kind))
			_add_cars(kind, dst, nd, base + j2, (pick + 2) % 3, 4, i + 12, maxi(16, 38 + d_vdelta_s), rd)
			lane = pick
	else:
		var st_n: int = maxi(1, 3 + dens_off)
		for i in st_n:
			var pick: int = _next_ai_pick()
			var k1: int = ((kind + 1) + rng.next_int_bound(28)) % 29
			var base: float = float(i * 21 - 10)
			var jitter: float = (rng.next_float() - 0.5) * 4.0
			_add_cars(k1, dst, nd, jitter * (4.5 - _half_len(k1)) + base, (pick + 1) % 3, 2, i + 18, maxi(16, 38 + d_vdelta_s), rd)
			kind = ((k1 + 1) + rng.next_int_bound(28)) % 29
			var j2: float = (rng.next_float() - 0.5) * 4.0 * (4.5 - _half_len(kind))
			_add_cars(kind, dst, nd, base + j2, (pick + 2) % 3, 2, i + 18, maxi(16, 38 + d_vdelta_s), rd)
			lane = pick
	for i in 3:
		var l5: int = 1 if lane != 1 else (((lane + 1) + rng.next_int_bound(2)) % 3)
		var k: int = ((kind + 1) + rng.next_int_bound(28)) % 29
		var base: float = float((i - 1) * 21 + 28)
		var jitter: float = (rng.next_float() - 0.5) * 4.0
		_add_cars(k, nxt, nrd, base + jitter * (4.5 - _half_len(k)), (l5 + 1) % 3, 4, i + 1, 30, rd)
		kind = ((k + 1) + rng.next_int_bound(28)) % 29
		var j2: float = (rng.next_float() - 0.5) * 4.0 * (4.5 - _half_len(kind))
		_add_cars(kind, nxt, nrd, base + j2, (l5 + 2) % 3, 4, i + 1, 30, rd)
		lane = l5

func run_stats() -> Dictionary:
	return {
		"mission": mission,
		"car": car_mode,
		"travel_distance": travel_distance,
		"drift_distance": drift_distance,
		"travel_time": travel_time,
		"coins_acquired": coins_acquired,
		"sub_missions": sub_mission_count,
		"perfect_turns": perfect_turns,
		"speed_max": speed_max,
		"speed": speed,
		"score": score,
	}
