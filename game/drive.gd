extends RefCounted

const LENGTH := 1280.0
const LANES := [-3.8, 0.0, 3.8]
const FIRST_INTERSECTION := 95.0
const INTERSECTION_STEP := 200.0
const LIGHT_CYCLE := 18.0
const SPEED_CAMS := [280.0, 680.0, 1020.0]
const MAX_GHOST_SAMPLES := 600

enum { HIGHWAY, CITY, LANE, PARK, ECO, SPEED, CLOCK, TRUCK, PURSUIT, TAXI, FREE, DUEL }
enum { BIOME_COAST, BIOME_METRO, BIOME_NIGHT, BIOME_CANYON }

const BIOMES := [
	{
		"name": "Sunset Coast",
		"fog_color": Color(1.0, 0.72, 0.48),
		"sun_dir": Vector3(-0.51, 0.175, -1.0),
		"sun_tint": Color(1.0, 0.84, 0.58),
		"ambient_tint": Color(0.42, 0.46, 0.58),
		"fog_density": 0.0034,
		"wetness": 0.24,
		"night_amt": 0.0,
		"curve_amp": 12.0,
		"curve_amp2": 6.0,
		"water": true,
	},
	{
		"name": "Metro Downtown",
		"fog_color": Color(0.66, 0.82, 0.98),
		"sun_dir": Vector3(-0.46, 0.44, -0.78),
		"sun_tint": Color(1.0, 0.93, 0.78),
		"ambient_tint": Color(0.36, 0.46, 0.62),
		"fog_density": 0.0024,
		"wetness": 0.14,
		"night_amt": 0.0,
		"curve_amp": 0.0,
		"curve_amp2": 0.0,
		"water": false,
	},
	{
		"name": "Night Expressway",
		"fog_color": Color(0.08, 0.09, 0.20),
		"sun_dir": Vector3(-0.44, 0.28, -1.0),
		"sun_tint": Color(0.66, 0.78, 1.0),
		"ambient_tint": Color(0.24, 0.27, 0.42),
		"fog_density": 0.0038,
		"wetness": 0.72,
		"night_amt": 1.0,
		"curve_amp": 10.0,
		"curve_amp2": 4.0,
		"water": false,
	},
	{
		"name": "Canyon Dusk",
		"fog_color": Color(0.98, 0.58, 0.36),
		"sun_dir": Vector3(-0.58, 0.14, -1.0),
		"sun_tint": Color(1.0, 0.68, 0.40),
		"ambient_tint": Color(0.46, 0.34, 0.38),
		"fog_density": 0.0032,
		"wetness": 0.10,
		"night_amt": 0.12,
		"curve_amp": 16.0,
		"curve_amp2": 7.0,
		"water": false,
	},
]

# Rebalanced vehicle lineup (Kodiak X & Solara RS feel meaningfully rewarding vs Azure GT!)
const VEHICLES := [
	{"id": "coupe",  "name": "Azure GT",    "class": "Sport Coupe",   "price": 0,   "vmax": 46.5, "accel": 8.8,  "brake": 16.2, "grip": 1.02, "eco": 1.00, "armor": 1.00, "width": 1.92, "length": 4.50, "pitch": 1.00, "truck": false, "patrol": false},
	{"id": "hatch",  "name": "Solara RS",   "class": "Agile Compact", "price": 250, "vmax": 41.5, "accel": 8.4,  "brake": 18.8, "grip": 1.24, "eco": 1.34, "armor": 0.92, "width": 1.80, "length": 3.90, "pitch": 1.18, "truck": false, "patrol": false},
	{"id": "suv",    "name": "Kodiak X",    "class": "Luxury SUV",    "price": 450, "vmax": 45.2, "accel": 8.5,  "brake": 16.4, "grip": 1.04, "eco": 0.92, "armor": 1.56, "width": 2.08, "length": 4.82, "pitch": 0.82, "truck": false, "patrol": false},
	{"id": "truck",  "name": "Titan Haul",  "class": "Cargo Truck",   "price": 550, "vmax": 31.0, "accel": 5.8,  "brake": 13.5, "grip": 0.78, "eco": 0.80, "armor": 1.92, "width": 2.24, "length": 6.45, "pitch": 0.56, "truck": true,  "patrol": false},
	{"id": "police", "name": "Spectre PD",  "class": "Interceptor",   "price": 680, "vmax": 52.0, "accel": 10.2, "brake": 18.8, "grip": 1.18, "eco": 0.90, "armor": 1.34, "width": 1.96, "length": 4.55, "pitch": 1.10, "truck": false, "patrol": true},
	{"id": "super",  "name": "Vortex GT-R", "class": "Hyper Coupe",   "price": 850, "vmax": 56.0, "accel": 11.2, "brake": 20.0, "grip": 1.30, "eco": 0.82, "armor": 0.96, "width": 2.00, "length": 4.60, "pitch": 1.32, "truck": false, "patrol": false},
]

const MODES := [
	["Coastal run", "Overtake traffic along the coast", 1000, BIOME_COAST],
	["Downtown",    "Obey traffic lights ahead",        900,  BIOME_METRO],
	["Lane drive",  "Hold the centre lane cleanly",     600,  BIOME_COAST],
	["Parking",     "Park smoothly inside the bay",     145,  BIOME_METRO],
	["Economy",     "Reach the canyon finish on fuel",  850,  BIOME_CANYON],
	["Speed rush",  "Hold 130 km/h for 7 seconds",      1150, BIOME_NIGHT],
	["Time trial",  "Beat the 29 second sprint",        900,  BIOME_CANYON],
	["Heavy haul",  "Protect cargo to the finish",      700,  BIOME_CANYON],
	["Hot pursuit", "Escape the patrol interceptor",    1050, BIOME_NIGHT],
	["Taxi fare",   "Smooth ride for VIP passenger",    780,  BIOME_METRO],
	["Free drive",  "Cruise endless open roads",        0,    BIOME_COAST],
	["Two drivers", "Pass the phone for a duel",        800,  BIOME_COAST],
]

const PARK_STAGES := [
	{"name": "Pull-In Bay",   "goal": 135.0, "x": 6.08, "reverse": false},
	{"name": "Reverse Bay",   "goal": 165.0, "x": 6.08, "reverse": true},
	{"name": "Curb Parallel", "goal": 145.0, "x": 6.18, "reverse": false},
]

const BADGES := [
	{"id": "first_win",  "name": "First Keys",     "desc": "Finish any solo mission"},
	{"id": "clean_run",  "name": "Clean Slate",    "desc": "Finish a mission with 0 crashes"},
	{"id": "three_star", "name": "Gold Standard",  "desc": "Earn 3 stars on any drive"},
	{"id": "draft_ace",  "name": "Slipstream Ace", "desc": "Draft behind traffic"},
	{"id": "speed_trap", "name": "Radar Flash",    "desc": "Trigger a speed camera >125 km/h"},
	{"id": "near_5",     "name": "Thread Needle",  "desc": "Hit 3 near-misses in one run"},
	{"id": "rain_pro",   "name": "Storm Runner",   "desc": "Complete a mission in Rain"},
	{"id": "park_pro",   "name": "Valet Master",   "desc": "Get 3 stars in Parking"},
	{"id": "city_law",   "name": "Model Citizen",  "desc": "Finish Downtown with 0 violations"},
	{"id": "taxi_vip",   "name": "Five-Star Ride", "desc": "Finish Taxi Fare with 85%+ comfort"},
	{"id": "escape",     "name": "Outlaw",         "desc": "Escape Hot Pursuit cleanly"},
	{"id": "collector",  "name": "Car Collector",  "desc": "Own 3 or more vehicles"},
]

const TRAFFIC_KINDS := ["sedan", "coupe", "suv", "hatch", "taxi", "van", "bus"]

# Run configuration
var mode := HIGHWAY
var biome := BIOME_COAST
var vehicle_id := 0
var park_stage := 0
var traffic_density := 1
var difficulty := 1 # 0 Rookie, 1 Pro, 2 Master
var weather := 0    # 0 Clear, 1 Rain
var manual_gear := false

# Live simulation state
var s := 0.0
var x := 0.0
var yaw := 0.0
var speed := 0.0
var steering := 0.0
var reverse := false
var braking := false
var handbrake := false
var nitro_active := false
var nitro := 1.0
var headlights := false
var signal_dir := 0
var signal_timer := 0.0
var signal_lane_origin := 1
var gear := 1
var started := false
var elapsed := 0.0
var fuel := 1.0
var comfort := 100.0
var cargo_hp := 100.0
var slipstream := 0.0
var on_rumble := false
var streak := 0.0
var police_gap := 34.0
var police_x := 0.0
var impact := 0.0
var trauma := 0.0
var shake := 0.0
var body_roll := 0.0
var body_pitch := 0.0
var slip := 0.0
var max_speed_kmh := 0.0
var distance_total := 0.0
var collisions := 0
var near_misses := 0
var combo := 0
var combo_timer := 0.0
var bonus_credits := 0
var red_violations := 0
var traps_hit := 0
var draft_count := 0
var last_red_idx := -1
var last_cam_idx := -1
var last_checkpoint := 0
var next_park_beep := 0.0
var hitstop_req := 0.0
var park_reversed := false
var owned_truck_bonus := false

var result := ""
var won := false
var stars := 0
var reward := 0
var star_notes := []
var new_badges := []
var events := []
var traffic := []
var cross_traffic := []
var cones := []
var ghost_samples := [] # [{t, s, x, yaw}] recorded every 0.1s (capped at MAX_GHOST_SAMPLES)
var _ghost_acc := 0.0

# Persistent career state
var body_hp := 100
var engine_hp := 100
var tire_hp := 100
var condition := 100
var upgrade := 0
var brake_lv := 0
var grip_lv := 0
var eco_lv := 0

static func bend_for(d: float, b: int) -> float:
	var cfg: Dictionary = BIOMES[clampi(b, 0, BIOMES.size() - 1)]
	var a: float = d * TAU / 640.0
	return float(cfg.curve_amp) * sin(a) - float(cfg.curve_amp2) * sin(2.0 * a)

static func heading_for(d: float, b: int) -> float:
	return atan(bend_for(d + 0.5, b) - bend_for(d - 0.5, b))

static func bend(d: float) -> float:
	return bend_for(d, BIOME_COAST)

static func heading(d: float) -> float:
	return heading_for(d, BIOME_COAST)

func vspec(idx := -1) -> Dictionary:
	var id := vehicle_id if idx < 0 else idx
	if mode == TRUCK:
		return VEHICLES[3]
	if mode == DUEL:
		return VEHICLES[0]
	var chosen: Dictionary = VEHICLES[clampi(id, 0, VEHICLES.size() - 1)]
	if mode == SPEED and bool(chosen.truck):
		return VEHICLES[0]
	return chosen

func goal_distance() -> float:
	if mode == PARK:
		return float(PARK_STAGES[clampi(park_stage, 0, PARK_STAGES.size() - 1)].goal)
	return float(MODES[mode][2])

func park_target_x() -> float:
	return float(PARK_STAGES[clampi(park_stage, 0, PARK_STAGES.size() - 1)].x)

func park_requires_reverse() -> bool:
	return mode == PARK and bool(PARK_STAGES[clampi(park_stage, 0, PARK_STAGES.size() - 1)].reverse)

func sync_condition() -> void:
	condition = clampi(roundi((body_hp + engine_hp + tire_hp) / 3.0), 0, 100)

func has_intersections() -> bool:
	return mode in [CITY, TAXI] or (mode == FREE and biome == BIOME_METRO)

func light_state_at(t: float) -> int:
	var phase := fmod(maxf(0.0, t), LIGHT_CYCLE)
	if phase < 9.0:
		return 0
	if phase < 11.5:
		return 1
	return 2

func next_intersection_ahead() -> Dictionary:
	if not has_intersections():
		return {}
	var k := int(floor((s - FIRST_INTERSECTION - 8.0) / INTERSECTION_STEP)) + 1
	if k < 0:
		k = 0
	var pos := FIRST_INTERSECTION + float(k) * INTERSECTION_STEP
	if mode in [CITY, TAXI] and pos > goal_distance() - 35.0:
		return {}
	return {"index": k, "s": pos, "dist": pos - s, "state": light_state_at(elapsed + float(k) * 4.5)}

func start(id: int, override_biome := -1, stage := 0) -> void:
	mode = clampi(id, 0, MODES.size() - 1)
	if mode == FREE and override_biome >= 0:
		biome = clampi(override_biome, 0, BIOMES.size() - 1)
	else:
		biome = int(MODES[mode][3])
	park_stage = clampi(stage, 0, PARK_STAGES.size() - 1)
	s = 0.0; x = 0.0; speed = 0.0; yaw = 0.0; steering = 0.0
	reverse = false; braking = false; handbrake = false; nitro_active = false
	nitro = 1.0
	headlights = biome in [BIOME_NIGHT, BIOME_CANYON] or weather == 1
	signal_dir = 0; signal_timer = 0.0; signal_lane_origin = 1
	gear = 1; started = false; elapsed = 0.0; fuel = 1.0
	comfort = 100.0; cargo_hp = 100.0; slipstream = 0.0; on_rumble = false
	streak = 0.0; police_gap = 34.0; police_x = 0.0
	impact = 0.0; trauma = 0.0; shake = 0.0; hitstop_req = 0.0
	body_roll = 0.0; body_pitch = 0.0; slip = 0.0
	max_speed_kmh = 0.0; distance_total = 0.0
	collisions = 0; near_misses = 0; combo = 0; combo_timer = 0.0
	bonus_credits = 0; red_violations = 0; traps_hit = 0; draft_count = 0
	last_red_idx = -1; last_cam_idx = -1; last_checkpoint = 0; next_park_beep = 0.0
	park_reversed = false
	result = ""; won = false; stars = 0; reward = 0
	star_notes.clear(); new_badges.clear(); events.clear(); ghost_samples.clear()
	_ghost_acc = 0.0
	sync_condition()
	spawn_traffic()
	spawn_cross_traffic()
	spawn_cones()

func spawn_traffic() -> void:
	traffic.clear()
	var base_counts := [7, 10, 14]
	var count: int = base_counts[clampi(traffic_density, 0, 2)]
	if mode == PARK: count = 3
	elif mode == LANE: count = 6
	elif mode == DUEL: count = 9
	elif mode in [CITY, TAXI]: count = [6, 9, 12][clampi(traffic_density, 0, 2)]
	var diff_speed: float = [0.88, 1.0, 1.12][clampi(difficulty, 0, 2)]
	for i in count:
		var lane: int = i % 3
		if mode == LANE and lane == 1:
			lane = 0 if (i % 2 == 0) else 2
		if mode == PARK:
			lane = 0
		var band: int = i / 3
		var base_d: float = [38.0, 102.0, 58.0][lane] + (152.0 if count > 10 else 198.0) * band
		if base_d > 520.0:
			base_d -= 680.0
		var kind_idx: int = (i * 3 + mode) % TRAFFIC_KINDS.size()
		if mode == PARK: kind_idx = i % 3
		var kind: String = TRAFFIC_KINDS[kind_idx]
		var len_m := 6.8 if kind == "bus" else (5.2 if kind == "van" else (4.7 if kind == "suv" else 4.4))
		var wid_m := 2.30 if kind == "bus" else (2.06 if kind in ["van", "suv"] else 1.88)
		var cruise: float = [21.0, 14.5, 17.5][lane] * diff_speed
		if kind == "bus": cruise = minf(cruise, 13.0)
		elif kind == "coupe": cruise += 2.4
		if mode in [CITY, TAXI]: cruise *= 0.72
		elif mode == SPEED: cruise *= 1.08
		traffic.append({
			"x": LANES[lane], "target_x": LANES[lane], "lane": lane, "s": base_d,
			"v": cruise, "cruise": cruise, "id": i, "kind": kind,
			"len": len_m, "wid": wid_m, "braking": false, "signal_dir": 0,
			"signal_t": 0.0, "passed": false, "color_idx": (i * 5 + 2) % 8,
		})

func spawn_cross_traffic() -> void:
	cross_traffic.clear()
	if not has_intersections():
		return
	for idx in 6:
		var s_pos := FIRST_INTERSECTION + float(idx) * INTERSECTION_STEP
		cross_traffic.append({"idx": idx, "s": s_pos, "x": -18.0, "dir": 1.0 if idx % 2 == 0 else -1.0, "v": 11.5})

func spawn_cones() -> void:
	cones.clear()
	if mode == PARK:
		var goal := goal_distance()
		var tx := park_target_x()
		for side in [-1.0, 1.0]:
			for dz in [-4.5, 4.5]:
				cones.append({"x": tx + side * 1.72, "s": goal + dz, "hit": false, "vx": 0.0, "vz": 0.0, "vy": 0.0, "y": 0.0, "rot": 0.0})
	elif mode == PURSUIT:
		for rs in [260.0, 560.0, 820.0]:
			var gap_lane := -3.8 if int(rs) == 560 else 3.8
			for lx in [-5.0, -3.4, -1.8, 0.0, 1.8, 3.4, 5.0]:
				if absf(lx - gap_lane) < 2.2:
					continue
				cones.append({"x": lx, "s": rs, "hit": false, "vx": 0.0, "vz": 0.0, "vy": 0.0, "y": 0.0, "rot": 0.0})

func shift() -> void:
	if absf(speed) < 1.2:
		speed = 0.0
		reverse = not reverse
		events.append({"type": "shift", "reverse": reverse})

func shift_up() -> void:
	if reverse:
		shift()
	else:
		gear = mini(gear + 1, 6)
		events.append({"type": "shift", "gear": gear})

func shift_down() -> void:
	if gear > 1:
		gear -= 1
		events.append({"type": "shift", "gear": gear})
	elif absf(speed) < 1.2:
		shift()

func toggle_signal(dir: int) -> void:
	if signal_dir == dir:
		signal_dir = 0
	else:
		signal_dir = dir
		signal_timer = 0.0
		signal_lane_origin = nearest_lane(x)
	events.append({"type": "signal_toggle", "dir": signal_dir})

func nearest_lane(lx: float) -> int:
	var best_i := 1
	var best_d := 999.0
	for i in 3:
		var d := absf(lx - LANES[i])
		if d < best_d:
			best_d = d
			best_i = i
	return best_i

func honk() -> void:
	events.append({"type": "horn"})
	for car in traffic:
		var ds: float = float(car.s) - s
		if ds > 4.0 and ds < 34.0 and absf(float(car.x) - x) < 2.2:
			car.v = minf(float(car.cruise) + 3.2, float(car.v) + 2.8)

func rpm() -> float:
	if reverse:
		return clampf(absf(speed) / 9.5, 0.14, 1.0)
	var sp := absf(speed)
	var g_tops := [9.0, 16.5, 24.5, 33.0, 42.5, 64.0]
	if manual_gear:
		var idx := clampi(gear - 1, 0, 5)
		var prev: float = 0.0 if idx == 0 else float(g_tops[idx - 1])
		return clampf(0.18 + (sp - prev * 0.6) / maxf(4.0, g_tops[idx] - prev * 0.5) * 0.80, 0.14, 1.0)
	var prev_v := 0.0
	gear = 1
	for i in g_tops.size():
		if sp <= g_tops[i] or i == g_tops.size() - 1:
			gear = i + 1
			var frac := clampf((sp - prev_v) / maxf(1.0, g_tops[i] - prev_v), 0.0, 1.0)
			return clampf(0.16 + (0.24 if i > 0 else 0.0) + frac * (0.80 if i == 0 else 0.59), 0.14, 1.0)
		prev_v = g_tops[i]
	return 0.5

func _add_trauma(amt: float) -> void:
	trauma = clampf(trauma + amt, 0.0, 1.0)
	shake = trauma * trauma

func finish(success: bool, message: String) -> void:
	if not result.is_empty():
		return
	won = success
	result = message
	star_notes.clear()
	if not success:
		stars = 0
		# Fix AFK/4s fail-farming exploit: only award consolation after real driving effort!
		var meaningful := elapsed >= 10.0 or distance_total >= 250.0
		reward = 25 if (mode != DUEL and meaningful) else 0
		events.append({"type": "fail"})
		return
	if mode == DUEL:
		stars = 3; reward = 0
		events.append({"type": "win", "stars": 3})
		return
	stars = 1
	star_notes.append("Objective complete")
	if collisions == 0 and red_violations == 0:
		stars += 1
		star_notes.append("Clean driving")
	var bonus_ok := false
	match mode:
		HIGHWAY: bonus_ok = elapsed <= 28.5 or near_misses >= 2
		CITY:    bonus_ok = red_violations == 0 and elapsed <= 45.0
		LANE:    bonus_ok = elapsed <= 20.5
		PARK:    bonus_ok = elapsed <= (28.0 if park_requires_reverse() else 22.0) and absf(x - park_target_x()) < 0.36
		ECO:     bonus_ok = fuel >= 0.32
		SPEED:   bonus_ok = max_speed_kmh >= 160.0
		CLOCK:   bonus_ok = elapsed <= 24.5
		TRUCK:   bonus_ok = cargo_hp >= 85.0 and elapsed <= 33.0
		PURSUIT: bonus_ok = police_gap >= 24.0
		TAXI:    bonus_ok = comfort >= 85.0 and red_violations == 0
		_:       bonus_ok = true
	if bonus_ok:
		stars += 1
		star_notes.append("Master target")
	var diff_mult: float = [0.9, 1.0, 1.25][clampi(difficulty, 0, 2)]
	var haul_mult := 1.35 if (mode == TRUCK and owned_truck_bonus) else 1.0
	reward = int((100 + stars * 45 + bonus_credits + (35 if collisions == 0 else 0)) * diff_mult * haul_mult)
	if haul_mult > 1.0:
		star_notes.append("Owned Titan +35%")
	events.append({"type": "win", "stars": stars})

func hit(severity := 1.0) -> void:
	if impact > 0.0:
		return
	impact = 0.92
	collisions += 1
	combo = 0
	combo_timer = 0.0
	var sp := absf(speed)
	_add_trauma(clampf(0.42 + sp * 0.022, 0.35, 1.0))
	if sp > 14.0:
		hitstop_req = 0.045
	var armor: float = float(vspec().armor)
	# Gentler single-crash wear (~7-10% average instead of punishing -17% in one scrape)
	var dmg := clampi(int((sp * 0.30 * severity + 1.5) / armor), 2, 14)
	if mode != DUEL:
		body_hp = maxi(body_hp - dmg, 0)
		engine_hp = maxi(engine_hp - int(dmg * 0.50), 0)
		tire_hp = maxi(tire_hp - int(dmg * 0.42), 0)
		sync_condition()
	comfort = maxf(0.0, comfort - 22.0 * severity)
	cargo_hp = maxf(0.0, cargo_hp - 36.0 * severity)
	body_pitch = clampf(body_pitch - 0.14, -0.18, 0.18)
	speed *= 0.34
	yaw *= 0.25
	events.append({"type": "crash", "strength": clampf(sp / 28.0, 0.25, 1.0), "x": x, "s": s})
	if mode == TRUCK and cargo_hp <= 0.0:
		finish(false, "Cargo damaged")
	elif mode == TAXI and comfort <= 0.0:
		finish(false, "Passenger left")

func step(dt: float, steer: float, gas: bool, brake: bool, hbrake := false, use_nitro := false) -> void:
	if not result.is_empty():
		trauma = maxf(0.0, trauma - dt * 2.1)
		shake = trauma * trauma
		return
	var spec := vspec()
	var career := mode != DUEL
	var eng_lv := upgrade if career else 0
	var brk_lv := brake_lv if career else 0
	var grp_lv := grip_lv if career else 0
	var ec_lv := eco_lv if career else 0
	var eng_health := 1.0 if not career else (0.84 + 0.16 * float(engine_hp) * 0.01)
	var tire_health := 1.0 if not career else (0.80 + 0.20 * float(tire_hp) * 0.01)
	var wet_grip := 0.88 if weather == 1 else 1.0

	var steer_rate := (4.8 + grp_lv * 0.45) * (0.84 if bool(spec.truck) else 1.0)
	steering = move_toward(steering, clampf(steer, -1.0, 1.0), dt * steer_rate)
	braking = brake or hbrake
	handbrake = hbrake
	nitro_active = use_nitro and gas and not brake and not reverse and nitro > 0.04 and not bool(spec.truck) and mode not in [ECO, PARK, TAXI]

	if not started and not gas:
		body_roll = lerpf(body_roll, 0.0, 1.0 - exp(-dt * 8.0))
		body_pitch = lerpf(body_pitch, 0.0, 1.0 - exp(-dt * 8.0))
		return
	started = true
	elapsed += dt
	impact = maxf(impact - dt, 0.0)
	trauma = maxf(0.0, trauma - dt * 2.0)
	shake = trauma * trauma
	if combo_timer > 0.0:
		combo_timer = maxf(0.0, combo_timer - dt)
		if combo_timer == 0.0:
			combo = 0

	var prev_gear := gear
	var prev_speed := speed
	var was_nitro := nitro_active

	var drafting := false
	if speed * 3.6 >= 82.0 and not reverse:
		for car in traffic:
			var ds := float(car.s) - s
			if ds > 4.2 and ds < 23.0 and absf(float(car.x) - x) < 1.35:
				drafting = true
				break
	var prev_draft := slipstream
	slipstream = move_toward(slipstream, 1.0 if drafting else 0.0, dt * (1.2 if drafting else 2.2))
	if prev_draft < 0.75 and slipstream >= 0.75:
		draft_count += 1
		bonus_credits += 20
		nitro = minf(1.0, nitro + 0.14)
		events.append({"type": "slipstream", "gain": 20})

	var vmax: float = (float(spec.vmax) + eng_lv * 2.8) * eng_health * (1.0 + slipstream * 0.14)
	if manual_gear and not reverse:
		vmax = minf(vmax, [10.0, 18.0, 26.5, 35.5, 45.0, 72.0][clampi(gear - 1, 0, 5)])
	if nitro_active:
		vmax *= 1.24
		nitro = maxf(0.0, nitro - dt * (0.34 - ec_lv * 0.045))
	else:
		var regen := 0.036 + (0.042 if absf(slip) > 0.2 else 0.0) + (0.045 if drafting else 0.0)
		nitro = minf(1.0, nitro + dt * regen * (1.0 + ec_lv * 0.12))

	var accel: float = (float(spec.accel) + eng_lv * 0.72) * eng_health * (1.42 if nitro_active else 1.0) * (1.0 + slipstream * 0.22)
	accel *= (1.0 - 0.42 * minf(1.0, absf(speed) / maxf(1.0, vmax)))
	var decel: float = (float(spec.brake) + brk_lv * 1.9) * tire_health * wet_grip

	if hbrake:
		speed = move_toward(speed, 0.0, decel * 1.18 * dt)
	elif brake:
		speed = move_toward(speed, 0.0, decel * dt)
	elif gas:
		speed = move_toward(speed, -8.5 if reverse else vmax, accel * dt)
	else:
		speed = move_toward(speed, 0.0, dt * (1.35 + 0.048 * absf(speed)))

	var target_pitch := clampf(-(speed - prev_speed) / maxf(0.001, dt) * 0.0068, -0.08, 0.07)
	body_pitch = lerpf(body_pitch, target_pitch, 1.0 - exp(-dt * 9.0))

	if mode == TAXI and (braking and absf(speed) > 14.0 or absf(slip) > 0.55):
		comfort = maxf(0.0, comfort - dt * 11.0)
	if mode == TRUCK and (absf(slip) > 0.45 or on_rumble):
		cargo_hp = maxf(0.0, cargo_hp - dt * 7.0)

	var grip_mult: float = (float(spec.grip) + grp_lv * 0.09) * tire_health * wet_grip
	var max_yaw := atan((8.8 * grip_mult) / (absf(speed) + 4.4))
	var yaw_target := steering * max_yaw * (1.32 if hbrake else 1.0)
	yaw = move_toward(yaw, yaw_target, dt * clampf(absf(speed) * (0.26 * grip_mult), 0.75, 2.05))
	slip = clampf((yaw_target - yaw) * 1.9 + (steering * 0.65 if hbrake and absf(speed) > 4.0 else 0.0), -1.0, 1.0)
	var target_roll := clampf(-steering * clampf(absf(speed) / 28.0, 0.0, 1.0) * (0.095 if bool(spec.truck) else 0.068), -0.12, 0.12)
	body_roll = lerpf(body_roll, target_roll, 1.0 - exp(-dt * 10.0))

	var old_s := s
	x += speed * sin(yaw) * dt
	if mode == LANE:
		x -= speed * sin(heading_for(s, biome)) * 0.22 * dt
	s += speed * cos(yaw) * dt
	if s < 0.0:
		s = 0.0; speed = 0.0
	distance_total += maxf(0.0, s - old_s)
	max_speed_kmh = maxf(max_speed_kmh, absf(speed) * 3.6)

	if mode == PARK and speed < -0.15 and absf(s - goal_distance()) < 18.0:
		park_reversed = true

	on_rumble = absf(x) > 5.72 and absf(speed) > 4.5 and mode != PARK
	if on_rumble:
		trauma = maxf(trauma, 0.16)
		shake = trauma * trauma

	if signal_dir != 0:
		signal_timer += dt
		if nearest_lane(x) != signal_lane_origin and signal_timer > 0.7:
			signal_dir = 0
		elif signal_timer > 6.5:
			signal_dir = 0

	rpm()
	if not manual_gear and not reverse and gear != prev_gear and gas and absf(speed) > 6.0:
		events.append({"type": "shift_auto", "gear": gear})
	if was_nitro and not nitro_active:
		events.append({"type": "blowoff"})

	var edge := 6.75 if mode == PARK else (5.85 if bool(spec.truck) else 6.18)
	if x < -edge or x > edge:
		x = clampf(x, -edge, edge)
		if absf(speed) > 3.5:
			hit(0.6)
		else:
			yaw = 0.0

	_ghost_acc += dt
	if _ghost_acc >= 0.1 and mode in [CLOCK, DUEL] and ghost_samples.size() < MAX_GHOST_SAMPLES:
		_ghost_acc = 0.0
		ghost_samples.append({"t": elapsed, "s": s, "x": x, "yaw": yaw})

	update_traffic(dt, spec)
	update_cross_traffic(dt, spec)
	update_cones(dt)
	check_intersections()
	check_speed_cams()
	check_checkpoints()

	if mode == FREE and s >= LENGTH:
		s -= LENGTH
		last_checkpoint = 0
		last_red_idx = -1
		last_cam_idx = -1
		for car in traffic:
			car.s -= LENGTH

	check_objective(dt, gas and not brake)

func update_traffic(dt: float, spec: Dictionary) -> void:
	var has_lights := has_intersections()
	var inter := next_intersection_ahead() if has_lights else {}
	var half_p_len: float = float(spec.length) * 0.5
	var half_p_wid: float = float(spec.width) * 0.5

	for i in traffic.size():
		var car: Dictionary = traffic[i]
		var target_v: float = float(car.cruise)
		var wants_brake := false

		if has_lights and not inter.is_empty():
			var light_s: float = float(inter.s) - 7.0
			var dist_light: float = light_s - float(car.s)
			if int(inter.state) == 2 and dist_light > 0.0 and dist_light < 22.0:
				target_v = 0.0
				wants_brake = true

		var blocked := false
		for j in traffic.size():
			if i == j: continue
			var other: Dictionary = traffic[j]
			if absf(float(other.x) - float(car.x)) < 2.1:
				var gap: float = float(other.s) - float(car.s)
				if gap > 0.0 and gap < (float(other.len) + float(car.len)) * 0.5 + 11.0:
					if gap < (float(other.len) + float(car.len)) * 0.5 + 5.5:
						target_v = minf(target_v, maxf(0.0, float(other.v) - 1.5))
						wants_brake = true
					else:
						target_v = minf(target_v, float(other.v))
					blocked = true

		# Brake gently if player is directly ahead in the same lane (no ghost ramming into rear!)
		var p_gap: float = s - float(car.s)
		if p_gap > 0.0 and p_gap < (half_p_len + float(car.len) * 0.5 + 12.0) and absf(float(car.x) - x) < 2.15:
			if p_gap < half_p_len + float(car.len) * 0.5 + 4.5:
				target_v = minf(target_v, maxf(0.0, speed - 1.5))
				wants_brake = true
			else:
				target_v = minf(target_v, maxf(0.0, speed))
				if float(car.v) > target_v + 1.0:
					wants_brake = true
			blocked = true

		if blocked and mode not in [PARK, LANE] and float(car.signal_t) <= 0.0 and absf(float(car.s) - s) > 16.0:
			var cur_lane: int = int(car.lane)
			for nl in [cur_lane + 1, cur_lane - 1]:
				if nl < 0 or nl > 2: continue
				var clear := true
				# Never swerve blindly into the player!
				if absf(LANES[nl] - x) < 2.25 and absf(float(car.s) - s) < 18.0:
					clear = false
				if clear:
					for other in traffic:
						if absf(float(other.x) - LANES[nl]) < 1.9 and absf(float(other.s) - float(car.s)) < 18.0:
							clear = false; break
				if clear:
					car.lane = nl; car.target_x = LANES[nl]
					car.signal_dir = 1 if nl > cur_lane else -1; car.signal_t = 1.6
					break

		if float(car.signal_t) > 0.0:
			car.signal_t = maxf(0.0, float(car.signal_t) - dt)
			if float(car.signal_t) == 0.0:
				car.signal_dir = 0

		car.x = move_toward(float(car.x), float(car.target_x), dt * 2.1)
		car.v = move_toward(float(car.v), target_v, dt * (8.0 if wants_brake else 4.2))
		car.braking = wants_brake
		car.s = float(car.s) + dt * float(car.v)

		if float(car.s) < s - 190.0 or float(car.s) > s + 490.0:
			var wrapped_s: float = float(car.s) + (680.0 if float(car.s) < s - 190.0 else -680.0)
			var w_lane: int = int(car.lane)
			for _attempt in 10:
				var overlap := false
				for j in traffic.size():
					if i == j: continue
					var other_w: Dictionary = traffic[j]
					if absf(float(other_w.x) - LANES[w_lane]) < 2.0 and absf(float(other_w.s) - wrapped_s) < 20.0:
						overlap = true; break
				if not overlap:
					break
				wrapped_s += 26.0
				w_lane = (w_lane + 1) % 3
			car.s = wrapped_s
			car.lane = w_lane
			car.x = LANES[w_lane]
			car.target_x = LANES[w_lane]
			car.signal_dir = 0
			car.signal_t = 0.0
			car.passed = false

		var clear_x: float = half_p_wid + float(car.wid) * 0.48
		var clear_s: float = half_p_len + float(car.len) * 0.49
		var dx: float = absf(float(car.x) - x)
		var ds: float = float(car.s) - s
		if dx < clear_x:
			if ds >= 0.0 and ds < clear_s:
				hit(1.0)
				s = maxf(0.0, float(car.s) - clear_s)
				car.passed = true
			elif ds < 0.0 and -ds < clear_s:
				if speed < 0.0:
					hit(0.7)
				elif float(car.v) > speed + 2.0:
					hit(0.6)
				car.v = minf(float(car.v), maxf(0.0, speed))
				car.s = s - clear_s
		elif not bool(car.passed) and absf(ds) < clear_s * 0.8 and dx < clear_x + 0.96 and speed * 3.6 >= 60.0 and impact <= 0.0:
			car.passed = true
			near_misses += 1
			combo = mini(combo + 1, 5)
			combo_timer = 4.2
			var gain := 15 + combo * 10
			bonus_credits += gain
			nitro = minf(1.0, nitro + 0.16)
			events.append({"type": "near_miss", "combo": combo, "gain": gain})

func update_cross_traffic(dt: float, spec := {}) -> void:
	var half_p_len: float = float(spec.get("length", 4.5)) * 0.5
	var half_p_wid: float = float(spec.get("width", 1.92)) * 0.5
	for ct in cross_traffic:
		var st := light_state_at(elapsed + float(ct.idx) * 4.5)
		if st == 2:
			ct.x = float(ct.x) + float(ct.dir) * float(ct.v) * dt
			if absf(float(ct.x)) > 26.0:
				ct.x = -24.0 * float(ct.dir)
		else:
			if absf(float(ct.x)) < 14.0:
				ct.x = float(ct.x) + float(ct.dir) * float(ct.v) * 1.3 * dt
			else:
				ct.x = -22.0 * float(ct.dir)
		# Real bounding-box collision detection for perpendicular cross traffic (even when stopped!)
		var dx := absf(float(ct.x) - x)
		var ds := absf(float(ct.s) - s)
		if dx < half_p_wid + 2.15 and ds < half_p_len + 0.96:
			hit(1.1)
			s = float(ct.s) - (half_p_len + 1.05) if s <= float(ct.s) else float(ct.s) + (half_p_len + 1.05)

func update_cones(dt: float) -> void:
	for cn in cones:
		if not bool(cn.hit):
			if absf(float(cn.s) - s) < 2.2 and absf(float(cn.x) - x) < 1.25 and absf(speed) > 1.0:
				cn.hit = true
				cn.vx = randf_range(-4.0, 4.0) + (float(cn.x) - x) * 3.5
				cn.vz = speed * 0.65
				cn.vy = 3.8 + absf(speed) * 0.14
				events.append({"type": "cone"})
				_add_trauma(0.14)
				if mode == PARK:
					comfort = maxf(0.0, comfort - 15.0)
		else:
			cn.x = float(cn.x) + float(cn.vx) * dt
			cn.s = float(cn.s) + float(cn.vz) * dt
			cn.vy = float(cn.vy) - 14.0 * dt
			cn.y = maxf(0.0, float(cn.y) + float(cn.vy) * dt)
			cn.rot = float(cn.rot) + dt * 9.0

func check_intersections() -> void:
	if not has_intersections():
		return
	var inter := next_intersection_ahead()
	if inter.is_empty():
		return
	var idx: int = int(inter.index)
	var light_s: float = float(inter.s) - 3.5
	if s > light_s and s < light_s + 6.0 and int(inter.state) == 2 and idx != last_red_idx and speed > 3.5:
		last_red_idx = idx
		red_violations += 1
		comfort = maxf(0.0, comfort - 20.0)
		combo = 0
		events.append({"type": "red_light"})

func check_speed_cams() -> void:
	if mode not in [SPEED, FREE, HIGHWAY]:
		return
	for i in SPEED_CAMS.size():
		var cs: float = SPEED_CAMS[i]
		if s > cs and s < cs + 8.0 and last_cam_idx != i and speed * 3.6 >= 125.0:
			last_cam_idx = i
			traps_hit += 1
			var gain := 35
			bonus_credits += gain
			events.append({"type": "speed_cam", "gain": gain, "kmh": roundi(speed * 3.6)})

func check_checkpoints() -> void:
	if mode == FREE or mode == PARK:
		return
	var goal := goal_distance()
	var step_m := goal / 3.0
	var cp := int(floor(s / maxf(1.0, step_m)))
	if cp > last_checkpoint and cp < 3:
		last_checkpoint = cp
		events.append({"type": "checkpoint", "index": cp})

func check_objective(dt: float, power: bool) -> void:
	var goal := goal_distance()
	match mode:
		FREE:
			return
		PARK:
			var tx := park_target_x()
			var d_long := absf(s - goal)
			var d_lat := absf(x - tx)
			var aligned := d_lat < 0.62 and d_long < 1.55 and absf(yaw) < 0.22
			if d_long < 22.0 and elapsed >= next_park_beep and absf(speed) > 0.1:
				var urgency := clampf(1.0 - d_long / 22.0, 0.0, 1.0)
				next_park_beep = elapsed + lerpf(0.62, 0.14, urgency)
				events.append({"type": "park_beep", "urgency": urgency, "aligned": aligned})
			var rev_ok := (not park_requires_reverse()) or park_reversed
			if aligned and rev_ok and absf(speed) < 0.22:
				finish(true, "Perfect park")
			elif s > goal + 55.0:
				finish(false, "Missed the bay")
			return
		LANE:
			if absf(x) > 1.12:
				finish(false, "Outside the lane")
		ECO:
			var ec_mult := (1.0 / float(vspec().eco)) * (1.0 - eco_lv * 0.08)
			fuel -= dt * ec_mult * (0.0032 + (0.0125 + speed * speed * 0.000024 if power else 0.0))
			if fuel <= 0.0:
				fuel = 0.0
				finish(false, "Out of fuel")
		SPEED:
			streak = streak + dt if speed >= 130.0 / 3.6 else maxf(0.0, streak - dt * 0.4)
			if streak >= 7.0:
				finish(true, "Speed sustained")
			elif s >= goal:
				finish(false, "Road ended")
			return
		CLOCK:
			if elapsed > 29.0:
				finish(false, "Time ran out")
		PURSUIT:
			var diff_p: float = [0.85, 1.0, 1.15][clampi(difficulty, 0, 2)]
			var patrol_speed := minf(35.0 * diff_p, (16.0 + elapsed * 0.95) * diff_p)
			police_gap += (speed * cos(yaw) - patrol_speed) * dt
			police_gap = clampf(police_gap, 4.0, 90.0)
			police_x = lerpf(police_x, x * 0.92, 1.0 - exp(-dt * 2.6))
			if police_gap <= 5.2:
				finish(false, "Caught by patrol")
	if s >= goal:
		finish(true, "Route complete" if mode != TAXI else "VIP arrived")
