extends RefCounted

# Doctrate Driving — Dr. Driving 1.73 Core Integration Layer
# Wraps DrWorld + DrSession + DrSave + DrEconomy + DrCars + DrMission + DrAutopilot
# preserving a clean API for main.gd, city_world.gd, hud.gd, and automated tests.

const Drive = preload("res://game/drive.gd")
const DrMath = preload("res://game/dr_math.gd")
const DrRandom = preload("res://game/dr_rng.gd")
const DrCars = preload("res://game/dr_cars.gd")
const DrMission = preload("res://game/dr_mission.gd")
const DrSave = preload("res://game/dr_save.gd")
const DrEconomy = preload("res://game/dr_economy.gd")
const DrTraffic = preload("res://game/dr_traffic.gd")
const DrWorld = preload("res://game/dr_world.gd")
const DrSession = preload("res://game/dr_session.gd")
const DrAutopilot = preload("res://game/dr_autopilot.gd")

const GRID: float = DrMath.BLOCK_F # 140.0
const ROAD_HALF: float = 10.0
const LANE_INNER: float = 1.6
const LANE_MID: float = 4.8
const LANE_OUTER: float = 8.0

const GEAR_P: int = DrWorld.GEAR_P # 0
const GEAR_R: int = DrWorld.GEAR_R # 1
const GEAR_N: int = DrWorld.GEAR_N # 2
const GEAR_D: int = DrWorld.GEAR_D # 3

# Mode IDs matching main.gd's 14-slot mission catalog
const M_HIGHWAY: int = 0
const M_CITY_TURN: int = 1
const M_LANE: int = 2
const M_PARK: int = 3
const M_FUEL: int = 4
const M_SPEED: int = 5
const M_TIME_TRIAL: int = 6
const M_HEAVY: int = 7
const M_PURSUIT: int = 8
const M_VIP: int = 9
const M_FREE_CITY: int = 10
const M_DUEL: int = 11
const M_BROKEN_BRAKE: int = 12
const M_DRIFT: int = 13

# Cardinal directions: 0=N (0,-1), 1=E (1,0), 2=S (0,1), 3=W (-1,0)
const DIRS := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]

# Authoritative Dr. Driving core objects
var dr_save: DrSave = DrSave.new()
var dr_world: DrWorld
var dr_session: DrSession

# Doctrate UI/meta configuration
var mode: int = M_CITY_TURN
var biome: int = Drive.BIOME_METRO
var vehicle_id: int = 0   # Doctrate 0..5 legacy index
var car_id: int = 0       # Dr. Driving 0..29 car catalogue index
var park_stage: int = 0
var difficulty: int = 1
var weather: int = 0
var traffic_density: int = 1
var manual_gear: bool = false
var upgrade: int = 0
var brake_lv: int = 0
var grip_lv: int = 0
var eco_lv: int = 0
var body_hp: int = 100
var engine_hp: int = 100
var tire_hp: int = 100
var condition: int = 100
var owned_truck_bonus: bool = false
var autopilot: bool = false

# Live mirrored state for rendering / HUD / audio
var wx: float = 1955.2
var wz: float = 2830.0
var yaw: float = PI
var speed: float = 0.0
var steering: float = 0.0
var wheel_angle: float = 0.0
var gear_mode: int = GEAR_D
var gear: int = 1
var braking: bool = false
var handbraking: bool = false
var headlights: bool = false
var signal_dir: int = 0 # -1 left, 0 off, +1 right
var emergency: bool = false
var drift_slip: float = 0.0
var drift_active: bool = false
var drift_chain: float = 0.0
var drift_total: float = 0.0
var drift_target: float = 40.0
var on_curb: bool = false
var body_roll: float = 0.0
var body_pitch: float = 0.0
var shake: float = 0.0
var impact: float = 0.0
var hitstop_req: float = 0.0
var prev_dir_idx: int = 2
var _prev_speed: float = 0.0
var _prev_yaw: float = PI

# Route & junction state (mirrored from dr_world)
var cur_cell: Vector2i = Vector2i(14, 20)
var dst_cell: Vector2i = Vector2i(14, 21)
var cur_dir: int = 2 # 0=N, 1=E, 2=S, 3=W
var route_nodes: Array = []
var route_turns: Array = []
var route_idx: int = 0
var target_turns: int = 6
var completed_turns: int = 0
var perfect_turns: int = 0
var missed_turns: int = 0
var red_violations: int = 0
var blocks_passed: int = 0
var blocks_for_mission: int = 6
var rel_dir_next: int = 0 # 0 straight, 1 right, 2 U-turn, 3 left
var rel_dir_cur: int = 0
var now_turning: bool = false

# Zones & parking
var parking_active: bool = false
var park_pos: Vector2 = Vector2.ZERO
var park_yaw: float = 0.0
var park_requires_rev: bool = false
var park_reversed: bool = false
var park_aligned: bool = false
var in_parking_lot: bool = false
var park_hold: float = 0.0
var next_park_beep: float = 0.0
var checkpoint_active: bool = false
var checkpoint_pos: Vector2 = Vector2.ZERO
var checkpoint_horiz: bool = true
var driver_active: bool = false
var driver_pos: Vector2 = Vector2.ZERO
var professor_active: bool = false
var professor_pos: Vector2 = Vector2.ZERO
var professor_horiz: bool = false
var brake_failed: bool = false

# Run stats & economy mirrors
var elapsed: float = 0.0
var travel_dist: float = 0.0
var max_speed_kmh: float = 0.0
var fuel: float = 1.0
var gas_left: float = 500.0
var gas_initial: float = 500.0
var score: float = 135.0
var score_last: float = 0.0
var comfort: float = 100.0
var cargo_hp: float = 100.0
var nitro: float = 1.0
var nitro_active: bool = false
var collisions: int = 0
var near_misses: int = 0
var combo: int = 0
var combo_timer: float = 0.0
var coins_acquired: int = 0
var sub_mission_count: int = 0
var sub_mission_lane: int = -1
var police_pos: Vector2 = Vector2(1955.2, 2790.0)
var police_yaw: float = PI
var police_gap: float = 34.0
var result: String = ""
var won: bool = false
var stars: int = 0
var reward: int = 0
var bonus_credits: int = 0
var star_notes: Array = []
var new_badges: Array = []
var events: Array = []
var started: bool = false
var phase: int = DrSession.Phase.STARTING
var mode_time: float = 0.0
var turn_rating_last: int = -1
var turn_rating_timer: float = 0.0

# Ghost recording (for Time Trial & 2P Duel)
var ghost_samples: Array = []
var _ghost_acc: float = 0.0
var last_seed: int = 1
var is_duel_second: bool = false
var duel_opp_ghost: Array = []

# One-shot edge inputs queued from HUD / keyboard
var _pending_horn: bool = false
var _pending_blinker_l: bool = false
var _pending_blinker_r: bool = false
var _pending_hazard: bool = false
var _pending_gear: int = -1
var _pending_camera: bool = false
var _pending_mirror_b: bool = false
var _pending_mirror_l: bool = false
var _pending_mirror_r: bool = false
var _last_drift_active: bool = false
var _last_lane_warn: float = 0.0

# Dynamic world entity mirrors
var traffic: Array = []
var barricades: Array = []
var centersplit: Array = []
var sub_kind: String = ""
var sub_prog: float = 0.0
var sub_goal: float = 1.0
var sub_done: bool = false

static func dr_mission_for_slot(slot: int) -> int:
	match slot:
		M_HIGHWAY: return DrMission.HIGHWAY
		M_CITY_TURN, M_SPEED, M_TIME_TRIAL, M_PURSUIT, M_FREE_CITY, M_DUEL: return DrMission.SPEED
		M_LANE: return DrMission.LANE
		M_PARK: return DrMission.PARKING
		M_FUEL: return DrMission.FUEL
		M_HEAVY: return DrMission.TRUCK
		M_VIP: return DrMission.VIP
		M_BROKEN_BRAKE: return DrMission.BROKEN_BRAKE
		M_DRIFT: return DrMission.DRIFT
		_: return DrMission.SPEED

func _init() -> void:
	dr_world = DrWorld.new(0, 1)
	dr_session = DrSession.new(dr_world)

func vspec() -> Dictionary:
	if dr_world != null:
		var cid: int = dr_world.car_mode
		var info: Dictionary = DrCars.car(cid)
		var vk: String = DrCars.visual_kind(cid)
		return {
			"id": vk,
			"name": str(info["name"]),
			"class": DrCars.CLASS_NAMES[cid % 4],
			"price": DrCars.price_amount(cid),
			"vmax": 26.0 + float(info["ability"][0]) * 0.45,
			"accel": (float(info["ability"][0]) * 0.029) + 2.9,
			"brake": (float(info["ability"][1]) * 0.08) + 7.0,
			"grip": (float(info["ability"][2]) * 0.12) + 15.5,
			"eco": float(info["ability"][3]) / 40.0,
			"armor": float(info["ability"][5]) / 20.0,
			"width": float(info["half_width"]) * 2.0,
			"length": float(info["half_length"]) * 2.0,
			"pitch": float(info["pitch"]),
			"truck": cid == DrCars.TRUCK_CAR,
			"patrol": (cid == 7 or vehicle_id == 4),
		}
	return Drive.VEHICLES[clampi(vehicle_id, 0, Drive.VEHICLES.size() - 1)]

func sync_condition() -> void:
	var dmg: int = clampi(int(dr_save.car_damage[clampi(car_id, 0, DrSave.MAX_SAVE_CAR - 1)]), 0, 10000)
	var hp_from_dmg: int = clampi(int((10000 - dmg) / 100), 0, 100)
	condition = hp_from_dmg
	body_hp = hp_from_dmg
	engine_hp = hp_from_dmg
	tire_hp = hp_from_dmg

func rpm() -> float:
	if gear_mode == GEAR_P:
		return 0.12
	if gear_mode == GEAR_N:
		return clampf(0.14 + absf(speed) / 42.0 * 0.35, 0.12, 0.55)
	if gear_mode == GEAR_R:
		return clampf(0.14 + absf(speed) / 9.5 * 0.86, 0.14, 1.0)
	var sp: float = absf(speed)
	var g_tops := [9.0, 16.5, 24.5, 33.0, 42.5, 64.0]
	if manual_gear and dr_world != null and gear_mode == GEAR_D:
		gear = clampi(gear, 1, 6)
		dr_world.manual_gear_enabled = true
		dr_world.manual_gear_sel = gear
		var prev_m: float = 0.0 if gear == 1 else g_tops[gear - 2]
		var frac_m: float = clampf((sp - prev_m) / maxf(1.0, g_tops[gear - 1] - prev_m), 0.0, 1.0)
		return clampf(0.16 + (0.24 if gear > 1 else 0.0) + frac_m * (0.80 if gear == 1 else 0.59), 0.14, 1.0)
	if dr_world != null:
		dr_world.manual_gear_enabled = false
	var prev_v: float = 0.0
	gear = 1
	for i in g_tops.size():
		if sp <= g_tops[i] or i == g_tops.size() - 1:
			gear = i + 1
			var frac: float = clampf((sp - prev_v) / maxf(1.0, g_tops[i] - prev_v), 0.0, 1.0)
			return clampf(0.16 + (0.24 if i > 0 else 0.0) + frac * (0.80 if i == 0 else 0.59), 0.14, 1.0)
		prev_v = g_tops[i]
	return 0.5

func toggle_signal(dir: int) -> void:
	if dir < 0:
		_pending_blinker_l = true
	elif dir > 0:
		_pending_blinker_r = true

func toggle_hazard() -> void:
	_pending_hazard = true

func honk() -> void:
	_pending_horn = true

func set_gear(mode_id: int) -> void:
	_pending_gear = clampi(mode_id, GEAR_P, GEAR_D)

func shift_up() -> void:
	if gear_mode == GEAR_R:
		set_gear(GEAR_N)
	elif gear_mode == GEAR_N or gear_mode == GEAR_P:
		set_gear(GEAR_D)
	elif gear < 6:
		gear += 1
		events.append({"type": "shift", "gear": gear})

func shift_down() -> void:
	if gear_mode == GEAR_D and gear > 1:
		gear -= 1
		events.append({"type": "shift", "gear": gear})
	elif gear_mode == GEAR_D and absf(speed) < 5.0:
		set_gear(GEAR_N)
	elif gear_mode == GEAR_N and absf(speed) < 5.0:
		set_gear(GEAR_R)

func cycle_prnd() -> void:
	if gear_mode == GEAR_D:
		set_gear(GEAR_N)
	elif gear_mode == GEAR_N and absf(speed) < 5.0:
		set_gear(GEAR_R)
	elif gear_mode == GEAR_R and absf(speed) < 5.0:
		set_gear(GEAR_P)
	else:
		set_gear(GEAR_D)

func toggle_mirror(which: String) -> void:
	match which:
		"back": _pending_mirror_b = true
		"left": _pending_mirror_l = true
		"right": _pending_mirror_r = true

func request_camera_cycle() -> void:
	_pending_camera = true

func light_state_for_axis(cell: Vector2i, axis_ew: bool) -> int:
	# Decorative intersection lights matching DrDriving-PC (scene.rs lights cycle visually,
	# while Dr. Driving traffic stops for barricades/cars/player rather than red lights)
	var phase_t: float = fmod(elapsed + float(absi(cell.x * 5 + cell.y * 7) % 14), 14.0)
	var active_ew: bool = phase_t >= 7.0
	var local_t: float = fmod(phase_t, 7.0)
	if axis_ew == active_ew:
		return 0 if local_t < 5.0 else 1
	return 2

func start(
	new_mode: int,
	biome_override: int = -1,
	new_park_stage: int = 0,
	seed_override: int = -1,
	duel_second: bool = false,
	opp_ghost: Array = []
) -> void:
	mode = new_mode
	park_stage = clampi(new_park_stage, 0, 2)
	is_duel_second = duel_second
	duel_opp_ghost = opp_ghost.duplicate()
	if seed_override >= 0:
		last_seed = seed_override
	elif not duel_second:
		last_seed = Time.get_ticks_usec() ^ int(Time.get_unix_time_from_system() * 1000.0)

	if biome_override >= 0:
		biome = clampi(biome_override, 0, Drive.BIOMES.size() - 1)
	else:
		match mode:
			M_HIGHWAY: biome = Drive.BIOME_COAST
			M_SPEED, M_PURSUIT, M_DRIFT: biome = Drive.BIOME_NIGHT
			M_FUEL, M_HEAVY, M_TIME_TRIAL: biome = Drive.BIOME_CANYON
			_: biome = Drive.BIOME_METRO

	var dm: int = dr_mission_for_slot(mode)
	var use_car: int = clampi(car_id, 0, DrCars.PLAYER_CARS - 1)
	if dm == DrMission.TRUCK:
		use_car = DrCars.TRUCK_CAR

	dr_world = DrWorld.new(use_car, last_seed)
	dr_world.mission = dm
	dr_world.endless = (mode == M_FREE_CITY)
	dr_world.difficulty = difficulty
	dr_world.traffic_density = traffic_density
	dr_world.weather_wet = (weather == 1)
	dr_world.manual_gear_enabled = manual_gear
	dr_world.manual_gear_sel = 1
	dr_world.park_stage = park_stage if mode == M_PARK else 0
	dr_world.park_reversed = false
	if mode == M_DUEL:
		var info := DrMission.MissionInfo.new(dm)
		var course_rng := DrRandom.new(last_seed)
		info.generate_directions(course_rng)
		dr_world.setup_online(info, use_car, "Driver 1" if duel_second else "Driver 2", dr_save.rating, 0)
	dr_world.init_map(dr_save)
	dr_world.prepare_race(dr_save)
	dr_session = DrSession.new(dr_world, mode == M_DUEL, true, dr_save.rating)

	# Clear one-shots & mirrors
	_pending_horn = false
	_pending_blinker_l = false
	_pending_blinker_r = false
	_pending_hazard = false
	_pending_gear = -1
	_pending_camera = false
	_pending_mirror_b = false
	_pending_mirror_l = false
	_pending_mirror_r = false
	_last_drift_active = false
	_last_lane_warn = 0.0

	headlights = (biome == Drive.BIOME_NIGHT or biome == Drive.BIOME_CANYON or weather == 1)
	wheel_angle = 0.0
	steering = 0.0
	drift_chain = 0.0
	drift_total = 0.0
	drift_target = 40.0
	drift_slip = 0.0
	drift_active = false
	body_roll = 0.0
	body_pitch = 0.0
	shake = 0.0
	impact = 0.0
	hitstop_req = 0.0
	collisions = 0
	near_misses = 0
	red_violations = 0
	missed_turns = 0
	completed_turns = 0
	combo = 0
	combo_timer = 0.0
	bonus_credits = 0
	comfort = 100.0
	cargo_hp = 100.0
	nitro = 1.0
	nitro_active = false
	result = ""
	won = false
	stars = 0
	reward = 0
	star_notes.clear()
	new_badges.clear()
	events.clear()
	ghost_samples.clear()
	_ghost_acc = 0.0
	turn_rating_last = -1
	turn_rating_timer = 0.0
	next_park_beep = 0.0
	park_hold = 0.0
	park_reversed = false
	park_requires_rev = false
	started = false

	police_pos = Vector2(dr_world.player.cx, dr_world.player.cy - 34.0)
	police_yaw = deg_to_rad(dr_world.player.angle)
	police_gap = 34.0

	_sync_from_world(0.016)
	_prev_speed = speed
	_prev_yaw = yaw

func step(dt: float, steer_in: float, gas_in: bool, brake_in: bool, hbrake_in: bool = false, nitro_in: bool = false, wheel_angle_override: float = NAN) -> void:
	if dr_session == null:
		return
	if dr_session.is_over():
		# Still advance DrSession so car coasts to a stop smoothly after Success / OppWin!
		var coast_in := DrSession.make_input()
		dr_session.frame(dt, coast_in, dr_save)
		_sync_from_world(dt)
		return

	# Build DrSession input frame
	var inp := DrSession.make_input()
	inp["accel"] = gas_in
	inp["brake"] = brake_in or hbrake_in
	inp["horn"] = _pending_horn
	inp["blinker_left"] = _pending_blinker_l
	inp["blinker_right"] = _pending_blinker_r
	inp["hazard"] = _pending_hazard
	inp["camera"] = _pending_camera
	inp["gear"] = _pending_gear
	inp["mirror_back"] = _pending_mirror_b
	inp["mirror_left"] = _pending_mirror_l
	inp["mirror_right"] = _pending_mirror_r
	_pending_horn = false
	_pending_blinker_l = false
	_pending_blinker_r = false
	_pending_hazard = false
	_pending_gear = -1
	_pending_camera = false
	_pending_mirror_b = false
	_pending_mirror_l = false
	_pending_mirror_r = false

	if autopilot:
		var ap: Dictionary = DrAutopilot.drive(dr_world, dr_save.right_driver)
		inp["accel"] = bool(ap["accel"])
		inp["brake"] = bool(ap["brake"])
		inp["wheel_held"] = false
		if dr_session.phase == DrSession.Phase.PLAYING:
			dr_session.wheel_angle = float(ap["wheel"])
	elif not is_nan(wheel_angle_override):
		dr_session.wheel_angle = clampf(wheel_angle_override, -DrSession.WHEEL_MAX, DrSession.WHEEL_MAX)
		inp["wheel_held"] = true
	else:
		# Keyboard / button discrete steer turns physical ±540° wheel at WHEEL_KEY_RATE
		if steer_in < -0.1:
			inp["steer"] = -1
			inp["wheel_held"] = true
		elif steer_in > 0.1:
			inp["steer"] = 1
			inp["wheel_held"] = true
		else:
			inp["steer"] = 0
			inp["wheel_held"] = false

	# Snapshot pre-step economy so reward reflects this run accurately
	var prev_blocks: int = dr_world.blocks_passed
	var was_over: bool = dr_session.is_over()
	var prev_coin: int = dr_save.coin
	var prev_sub: int = dr_world.sub_mission_count

	# Wait for game to transition STARTING -> PLAYING (2.4s in Dr. Driving!)
	var evs: Array = dr_session.frame(dt, inp, dr_save)

	# Handle optional Doctrate Time Trial (45s), Heavy Haul cargo HP, Parking stages & Pursuit
	if dr_session.phase == DrSession.Phase.PLAYING and not dr_session.is_over():
		if mode == M_PURSUIT and dr_world.travel_time > 0.1:
			_update_pursuit(dt)
			if police_gap < 3.6 and dr_world.travel_time > 3.5:
				dr_session.force_fail(DrEconomy.Outcome.ACCIDENT, dr_save, evs)
		if mode == M_HEAVY:
			var yaw_jerk := absf(wrapf(deg_to_rad(dr_world.player.angle) - _prev_yaw, -PI, PI)) / maxf(0.001, dt)
			var dmg_rate: float = 0.0
			if dr_world.drifting:
				dmg_rate += 16.0
			if dr_world.player.braking and dr_world.speed > 9.0:
				dmg_rate += 9.5
			if yaw_jerk > 0.55 and dr_world.speed > 4.0:
				dmg_rate += (yaw_jerk - 0.55) * 14.0
			cargo_hp = maxf(0.0, cargo_hp - dmg_rate * dt)
			if cargo_hp <= 0.0:
				dr_session.force_fail(DrEconomy.Outcome.NO_FUEL, dr_save, evs)
				events.append({"type": "warn", "msg": "CARGO DAMAGED!"})
		if mode == M_TIME_TRIAL and dr_world.travel_time > 45.0:
			dr_session.force_fail(DrEconomy.Outcome.NO_FUEL, dr_save, evs)
		if mode == M_PARK and park_stage == 1 and dr_world.parking["active"]:
			var dp_rev: float = Vector2(dr_world.player.cx, dr_world.player.cy).distance_to(dr_world.parking["rect"]["c"])
			if dp_rev < 18.0 and dr_world.gear == GEAR_R and dr_world.speed > 0.25:
				park_reversed = true
				dr_world.park_reversed = true
		if mode == M_PARK and dr_world.in_parking_lot:
			if elapsed >= next_park_beep:
				next_park_beep = elapsed + 0.25
				events.append({"type": "park_beep", "urgency": 1.0, "aligned": true})
		elif mode == M_PARK and parking_active and park_stage == 1 and not park_reversed:
			var pc_w: Vector2 = dr_world.parking["rect"]["c"]
			if absf(pc_w.x - dr_world.player.cx) <= 0.8 and absf(pc_w.y - dr_world.player.cy) <= 0.8 and elapsed >= next_park_beep:
				next_park_beep = elapsed + 0.55
				events.append({"type": "warn", "msg": "REVERSE IN [R]!"})
		elif mode == M_PARK and parking_active:
			var dp: float = Vector2(dr_world.player.cx, dr_world.player.cy).distance_to(dr_world.parking["rect"]["c"])
			if dp < 18.0 and elapsed >= next_park_beep and dr_world.speed > 0.12:
				var urgency: float = clampf(1.0 - dp / 18.0, 0.0, 1.0)
				next_park_beep = elapsed + lerpf(0.62, 0.16, urgency)
				events.append({"type": "park_beep", "urgency": urgency, "aligned": false})

	# Ghost sampling for Time Trial & 2P Duel
	if dr_session.phase == DrSession.Phase.PLAYING and mode in [M_TIME_TRIAL, M_DUEL]:
		_ghost_acc += dt
		if _ghost_acc >= 0.1 and ghost_samples.size() < 900:
			_ghost_acc = 0.0
			ghost_samples.append({
				"t": dr_world.travel_time,
				"cx": dr_world.player.cx,
				"cy": dr_world.player.cy,
				"angle": dr_world.player.angle,
				"dist": dr_world.player.mission_distance,
			})
		if mode == M_DUEL and is_duel_second and not duel_opp_ghost.is_empty():
			var gs: Dictionary = _sample_ghost(duel_opp_ghost, dr_world.travel_time)
			if not gs.is_empty():
				dr_world.apply_opponent_update(
					dr_world.travel_time, float(gs["dist"]),
					float(gs["cx"]), float(gs["cy"]),
					0.0, 0.0, float(gs["angle"])
				)

	if dr_world.blocks_passed > prev_blocks:
		completed_turns += 1

	# Translate DrSession events into Doctrate HUD/motor events
	for e in evs:
		var etype: String = str(e.get("type", ""))
		match etype:
			"horn":
				events.append({"type": "horn"})
			"brake_sound":
				events.append({"type": "warn", "msg": "BRAKES FAILED!"})
				events.append({"type": "brake_fail"})
			"shift":
				events.append({"type": "shift", "gear": int(e.get("gear", GEAR_D))})
			"blinker_sound":
				events.append({"type": "signal", "dir": dr_world.blinker})
			"drift_start":
				pass
			"drift_end":
				if drift_chain > 5.0:
					events.append({"type": "drift_bank", "meters": roundi(drift_chain)})
					drift_chain = 0.0
			"coin":
				var reason: String = str(e.get("reason", ""))
				if reason == "sub_mission":
					events.append({"type": "submission", "msg": "LANE SUBMISSION +1 COIN!"})
				elif reason == "lane_change":
					events.append({"type": "submission", "msg": "BLINKER LANE +1 COIN!"})
				elif reason == "turn_signal":
					events.append({"type": "submission", "msg": "TURN SIGNAL +1 COIN!"})
			"turn_rating":
				var rate: int = int(e.get("rate", 0))
				turn_rating_last = rate
				turn_rating_timer = 2.0
				if rate == 2:
					combo += 1
					combo_timer = 8.0
					events.append({"type": "perfect_turn", "gain": 1, "combo": combo})
				elif rate == 1:
					events.append({"type": "good_turn", "need_sig": false})
				else:
					events.append({"type": "good_turn", "need_sig": false})
			"crash":
				collisions += 1
				impact = 0.92
				shake = 1.0
				hitstop_req = 0.045
				events.append({"type": "crash", "strength": clampf(dr_world.speed / 25.0, 0.4, 1.0), "kind": "accident"})
			"out_of_fuel":
				events.append({"type": "warn", "msg": "OUT OF FUEL"})
			"won":
				events.append({"type": "win", "stars": 3})
			"go":
				events.append({"type": "go"})

	# Track drift chain cleanly
	if dr_world.drifting:
		drift_chain += maxf(0.0, dr_world.vec_inertia.length() - dr_world.tire_power * dt) * dt
	else:
		drift_chain = 0.0

	if turn_rating_timer > 0.0:
		turn_rating_timer = maxf(0.0, turn_rating_timer - dt)
	combo_timer = maxf(0.0, combo_timer - dt)
	if combo_timer <= 0.0:
		combo = 0
	impact = maxf(0.0, impact - dt)
	shake = maxf(0.0, shake - dt * 3.8)
	if dr_world.sub_mission_count > prev_sub:
		bonus_credits += 1

	_sync_from_world(dt)

	# Finish transition
	if not was_over and dr_session.is_over():
		var res_d: Dictionary = dr_session.result
		var out_code: int = int(res_d.get("outcome", DrEconomy.Outcome.ACCIDENT))
		if dr_session.phase == DrSession.Phase.SUCCESS:
			won = true
			var sr: Dictionary = res_d.get("success", {})
			if not sr.is_empty():
				reward = int(sr.get("reward_coins", 25))
			else:
				reward = maxi(0, dr_save.coin - prev_coin)
			result = "New Record!" if bool(sr.get("new_record", false)) else ("VIP Arrived" if mode == M_VIP else ("Perfect Park" if mode == M_PARK else "Mission Success"))
			if out_code == DrEconomy.Outcome.SUCCESS:
				stars = 3 if (dr_world.score >= 115.0 or dr_world.perfect_turns >= 2) else (2 if dr_world.score >= 85.0 else 1)
			else:
				stars = 1
			star_notes.clear()
			star_notes.append("SCORE %d" % int(dr_world.score * 100.0))
			if dr_world.perfect_turns > 0:
				star_notes.append("%d PERFECT" % dr_world.perfect_turns)
			if dr_world.coins_acquired > 0:
				star_notes.append("+%d BONUS" % dr_world.coins_acquired)
		else:
			won = false
			stars = 0
			reward = 0
			if out_code == DrEconomy.Outcome.ACCIDENT:
				result = "Caught by Patrol" if (mode == M_PURSUIT and police_gap < 3.8) else "Accident"
			elif out_code == DrEconomy.Outcome.NO_FUEL:
				if mode == M_HEAVY and cargo_hp <= 0.0:
					result = "Cargo Damaged"
				else:
					result = "Out of Time" if dr_world.travel_time >= DrWorld.MAX_RUN_SECONDS else "Out of Fuel"
			else:
				result = "Mission Failed"
		bonus_credits = dr_world.coins_acquired
		var unlocked_arr: Array = res_d.get("unlocked", [])
		for aid in unlocked_arr:
			new_badges.append("dr_ach_%d" % int(aid))
		sync_condition()

func _sample_ghost(samples: Array, t: float) -> Dictionary:
	if samples.is_empty():
		return {}
	if t <= float(samples[0]["t"]):
		return samples[0]
	var last_s: Dictionary = samples[samples.size() - 1]
	if t >= float(last_s["t"]):
		return last_s
	var lo: int = 0
	var hi: int = samples.size() - 1
	while lo < hi - 1:
		var mid: int = int((lo + hi) * 0.5)
		if float(samples[mid]["t"]) <= t:
			lo = mid
		else:
			hi = mid
	var a: Dictionary = samples[lo]
	var b: Dictionary = samples[hi]
	var span: float = maxf(0.001, float(b["t"]) - float(a["t"]))
	var f: float = clampf((t - float(a["t"])) / span, 0.0, 1.0)
	var da: float = DrMath.angle_diff_deg(float(b["angle"]), float(a["angle"]))
	return {
		"cx": lerpf(float(a["cx"]), float(b["cx"]), f),
		"cy": lerpf(float(a["cy"]), float(b["cy"]), f),
		"angle": float(a["angle"]) + da * f,
		"dist": lerpf(float(a["dist"]), float(b["dist"]), f),
	}

func _update_pursuit(dt: float) -> void:
	var p_pos := police_pos
	var target := Vector2(dr_world.player.cx, dr_world.player.cy)
	var p_dist: float = p_pos.distance_to(target)
	var p_spd: float = clampf(9.0 + float(difficulty) * 2.0 + (p_dist - 22.0) * 0.22, 8.0, 24.0)
	var pgx: float = roundf(p_pos.x / GRID) * GRID
	var pgz: float = roundf(p_pos.y / GRID) * GRID
	var on_ns: bool = absf(p_pos.x - pgx) <= ROAD_HALF
	var on_ew: bool = absf(p_pos.y - pgz) <= ROAD_HALF
	var tgx: float = roundf(target.x / GRID) * GRID
	var tgz: float = roundf(target.y / GRID) * GRID
	var wp := target
	if on_ns and on_ew:
		wp = Vector2(target.x, pgz) if absf(target.x - p_pos.x) > absf(target.y - p_pos.y) + 2.0 else Vector2(pgx, target.y)
	elif on_ns:
		wp = target if absf(target.x - pgx) <= ROAD_HALF else Vector2(pgx, tgz if absf(tgz - p_pos.y) > 4.0 else pgz)
	elif on_ew:
		wp = target if absf(target.y - pgz) <= ROAD_HALF else Vector2(tgx if absf(tgx - p_pos.x) > 4.0 else pgx, pgz)
	else:
		wp = Vector2(pgx, p_pos.y) if absf(p_pos.x - pgx) < absf(p_pos.y - pgz) else Vector2(p_pos.x, pgz)
	var to_wp := wp - p_pos
	if to_wp.length() > 0.35:
		var md := to_wp.normalized()
		police_yaw = lerp_angle(police_yaw, atan2(md.x, -md.y), 1.0 - exp(-dt * 6.0))
		police_pos += md * p_spd * dt
	police_gap = target.distance_to(police_pos)

func _sync_from_world(dt: float) -> void:
	var w: DrWorld = dr_world
	var p := w.player
	wx = p.cx
	wz = p.cy
	yaw = deg_to_rad(p.angle)
	speed = -w.speed if w.gear == GEAR_R else w.speed
	wheel_angle = dr_session.wheel_angle
	steering = DrSession.steer_from_wheel(wheel_angle, dr_save.wheel_sensitivity)
	gear_mode = w.gear
	braking = p.braking
	handbraking = false
	signal_dir = w.blinker
	emergency = w.emergency
	drift_active = w.drifting
	drift_total = w.drift_distance
	drift_slip = clampf(w.vec_inertia.length() * 0.045 * signf(steering if absf(steering) > 0.02 else 1.0), -0.55, 0.55) if w.drifting else lerpf(drift_slip, 0.0, 1.0 - exp(-dt * 8.0))
	on_curb = false
	phase = dr_session.phase
	mode_time = dr_session.phase_time
	started = (phase == DrSession.Phase.PLAYING or dr_session.is_over())
	elapsed = w.travel_time
	travel_dist = w.travel_distance
	max_speed_kmh = maxf(max_speed_kmh, w.speed_max * 3.6)
	gas_left = w.gas_left
	gas_initial = w.gas_initial
	fuel = clampf(w.gas_left / maxf(1.0, w.gas_initial), 0.0, 1.0)
	score = w.score
	score_last = w.score_last
	comfort = clampf((w.score / 150.0) * 100.0, 0.0, 100.0) if w.mission == DrMission.VIP else 100.0
	coins_acquired = w.coins_acquired
	perfect_turns = w.perfect_turns
	sub_mission_count = w.sub_mission_count
	sub_mission_lane = w.sub_mission_lane
	blocks_passed = w.blocks_passed
	blocks_for_mission = w.blocks_for_mission
	rel_dir_next = w.rel_dir_next
	rel_dir_cur = w.rel_dir_cur
	now_turning = w.now_turning
	brake_failed = (w.mission == DrMission.BROKEN_BRAKE)
	cur_cell = w.cur
	dst_cell = w.dst
	# Map DrWorld GridDir (0=N, 1=E, 2=S, 3=W) directly
	cur_dir = DrMath.grid_dir_index(w.curr_dir)
	prev_dir_idx = cur_dir

	# Visual body roll/pitch from actual lateral/longitudinal acceleration
	var yaw_rate: float = wrapf(yaw - _prev_yaw, -PI, PI) / maxf(0.001, dt)
	var accel_ms: float = (speed - _prev_speed) / maxf(0.001, dt)
	body_roll = lerpf(body_roll, clampf(-yaw_rate * absf(speed) * 0.006, -0.095, 0.095), 1.0 - exp(-dt * 12.0))
	body_pitch = lerpf(body_pitch, clampf(-accel_ms * 0.0065, -0.06, 0.05), 1.0 - exp(-dt * 10.0))
	_prev_speed = speed
	_prev_yaw = yaw

	# Parking, checkpoint & character flags
	parking_active = bool(w.parking["active"])
	park_pos = Vector2(w.parking["rect"]["c"])
	park_yaw = (PI * 0.5) if float(w.parking["rect"]["hy"]) > float(w.parking["rect"]["hx"]) else 0.0
	in_parking_lot = w.in_parking_lot
	park_aligned = w.in_parking_lot
	checkpoint_active = bool(w.checkpoint["active"])
	checkpoint_pos = Vector2(w.checkpoint["rect"]["c"])
	checkpoint_horiz = float(w.checkpoint["rect"]["hx"]) > float(w.checkpoint["rect"]["hy"])
	driver_active = bool(w.driver["active"])
	driver_pos = Vector2(w.driver["rect"]["c"])
	professor_active = bool(w.professor["active"])
	professor_pos = Vector2(w.professor["rect"]["c"])
	professor_horiz = float(w.professor["rect"]["hy"]) > float(w.professor["rect"]["hx"])

	# Sync route nodes for GPS minimap (next 3 junctions along DrWorld's pre-generated directions)
	route_nodes.clear()
	route_turns.clear()
	route_idx = 0
	var sim_cell: Vector2i = w.dst
	var sim_dir: Vector2i = w.curr_dir
	for step_i in 4:
		var rel: int = int(w.info_cur.directions[(w.blocks_passed + step_i) % 20])
		route_nodes.append(sim_cell)
		# Convert Dr. Driving rel (0 straight, 1 right, 2 U-turn, 3 left) -> -1 left, 0 straight, +1 right, 2 U-turn
		var t_disp: int = 0
		if rel == 1: t_disp = 1
		elif rel == 3: t_disp = -1
		elif rel == 2: t_disp = 2
		route_turns.append(t_disp)
		var next_idx: int = DrMath.grid_dir_turned_index(sim_dir, rel)
		sim_dir = DrMath.grid_dir_from_index(next_idx)
		sim_cell += sim_dir

	# Sync active barricades
	barricades.clear()
	for b in w.barricades:
		if bool(b["active"]):
			var br: Dictionary = b["rect"]
			var bc: Vector2 = br["c"]
			var hx: float = float(br["hx"])
			var hy: float = float(br["hy"])
			barricades.append({
				"x": bc.x,
				"z": bc.y,
				"hx": hx,
				"hy": hy,
				"axis": 1 if hy > hx else 0,
			})

	# Sync visible traffic cars
	traffic.clear()
	for tc in w.cars:
		if tc.visible:
			var tcc: Vector2 = tc.rec["c"]
			traffic.append({
				"id": tc.id,
				"x": tcc.x,
				"z": tcc.y,
				"dir": int(tc.angle / 90),
				"angle": tc.angle,
				"lane": tc.lane,
				"v": tc.v.length(),
				"v_base": tc.v_max,
				"kind": DrCars.visual_kind(tc.kind),
				"color_idx": tc.kind,
				"dr_kind": tc.kind,
				"braking": tc.braking,
				"wheel_height": tc.wheel_height,
				"ang_distance": tc.ang_distance,
				"passed": false,
			})

	# Sync lane sub-mission indicator
	sub_done = false
	if w.sub_mission_lane >= 0 and not parking_active:
		sub_kind = "lane"
		sub_prog = 0.0
		sub_goal = 1.0
	else:
		sub_kind = ""

	sync_condition()
	rpm()

func next_junction() -> Dictionary:
	var w: DrWorld = dr_world
	if parking_active:
		var dist_p: float = Vector2(w.player.cx, w.player.cy).distance_to(park_pos)
		return {
			"cell": w.dst,
			"pos": park_pos,
			"dist": dist_p,
			"turn": 0,
			"rel": 0,
			"state": 0,
			"label": "PARK • SHIFT P" if w.in_parking_lot else "YELLOW ZONE",
		}
	var cpos := Vector2(float(w.dst.x) * GRID, float(w.dst.y) * GRID)
	var dist_j: float = w.g_dy if w.cur.x == w.dst.x else w.g_dx
	var rel: int = w.rel_dir_next
	var lbl := "↑ STRAIGHT"
	var t_val: int = 0
	if rel == 1:
		lbl = "↱ RIGHT"
		t_val = 1
	elif rel == 3:
		lbl = "↰ LEFT"
		t_val = -1
	elif rel == 2:
		lbl = "↺ U-TURN"
		t_val = 2
	return {
		"cell": w.dst,
		"pos": cpos,
		"dist": maxf(0.0, dist_j - 9.0),
		"raw_dist": dist_j,
		"turn": t_val,
		"rel": rel,
		"state": 0 if not w.now_turning else 1,
		"label": lbl,
	}

func nav_distance_text(use_yards: bool) -> String:
	var w: DrWorld = dr_world
	var dist: float = w.g_dy if w.dst.x == w.cur.x else w.g_dx
	if dist <= 12.0:
		return ""
	if use_yards:
		var yds: int = int((float(int(dist) - 9) * 1.093613) / 10.0) * 10
		return "%dyard" % maxi(0, yds)
	return "%dm" % maxi(0, int((int(dist) - 9) / 10) * 10)

func chase_angle_deg(lag_secs: float = 0.09) -> float:
	return dr_world.poslist.last_angle(lag_secs)

func eye_pos_and_target(right_driver: bool) -> Dictionary:
	var p := dr_world.player
	var info: Dictionary = DrCars.car(p.kind)
	var eye: float = float(info["eye"])
	var eh: float = float(info["eye_height"])
	var e1: float = eye - 1.0
	var pos := Vector3(p.cx * eye - p.x * e1, eh, p.cy * eye - p.y * e1)
	var tgt := Vector3(p.x * -7.5 - p.cx * -8.5, eh, p.y * -7.5 - p.cy * -8.5)
	var sd := Vector2(p.cx - p.x, p.cy - p.y)
	sd = Vector2(-sd.y, sd.x)
	var sgn: float = 1.0 if right_driver else -1.0
	pos.x += sgn * sd.x * 0.12
	pos.z += sgn * sd.y * 0.12
	tgt.x += sgn * sd.x * 0.08
	tgt.z += sgn * sd.y * 0.08
	var up := Vector3(-dr_world.vec_inertia.x * 0.005, 1.0, -dr_world.vec_inertia.y * 0.005).normalized()
	return {"pos": pos, "target": tgt, "up": up}
