extends RefCounted

# Road coordinates are metres. s increases along the boulevard, x to the right.
const LENGTH := 1280.0
const LANES := [-3.8, 0.0, 3.8]
enum { HIGHWAY, LANE, PARK, ECO, SPEED, CLOCK, TRUCK, PURSUIT, FREE, DUEL }
const MODES := [
	["Coastal run", "Pass traffic on the highway", 900],
	["Lane drive", "Stay in the centre lane", 500],
	["Parking", "Stop inside the bay on the right", 135],
	["Economy", "Finish with fuel to spare", 700],
	["Speed rush", "Hold 120 km/h for 8 seconds", 1000],
	["Time trial", "Beat the 32 second clock", 800],
	["Heavy haul", "Deliver the truck without a crash", 600],
	["Hot pursuit", "Keep ahead of the patrol car", 950],
	["Free drive", "Explore the coast at your pace", 0],
	["Two drivers", "Pass the phone after each run", 800]
]

var mode := HIGHWAY
var s := 0.0
var x := 0.0
var yaw := 0.0
var speed := 0.0
var steering := 0.0
var reverse := false
var braking := false
var started := false
var elapsed := 0.0
var fuel := 1.0
var streak := 0.0
var police_gap := 40.0
var impact := 0.0
var result := ""
var won := false
var reward := 0
var traffic := []
var condition := 100
var upgrade := 0

static func bend(d: float) -> float:
	return 12.0 * sin(d * TAU / 640.0) - 6.0 * sin(d * TAU / 320.0)

static func heading(d: float) -> float:
	return atan((bend(d + 0.5) - bend(d - 0.5)))

func start(id: int) -> void:
	mode = id
	s = 0.0
	x = 0.0
	speed = 0.0
	yaw = 0.0
	steering = 0.0
	reverse = false
	braking = false
	started = false
	elapsed = 0.0
	fuel = 1.0
	streak = 0.0
	police_gap = 40.0
	impact = 0.0
	result = ""
	won = false
	reward = 0
	traffic.clear()
	for i in 9:
		var lane: int = i % 3
		if mode == LANE and lane == 1:
			continue
		if mode == PARK and (lane != 0 or i > 3):
			continue
		var d: float = [33.0, 91.0, 49.0][lane] + 220.0 * (i / 3)
		if d > 470:
			d -= 660.0
		traffic.append({"x": LANES[lane], "s": d, "v": [20.0, 14.0, 17.0][lane], "id": i})

func shift() -> void:
	if absf(speed) < 0.8:
		speed = 0.0
		reverse = not reverse

func rpm() -> float:
	if reverse:
		return absf(speed) / 8.0
	if speed < 10.0:
		return speed / 12.0
	return minf(1.0, 0.37 + fmod(speed, 10.0) * 0.059)

func finish(success: bool, message: String) -> void:
	if result.is_empty():
		won = success
		result = message
		if success and mode != DUEL:
			reward = 120 + int(condition * 0.8)

func hit() -> void:
	if impact > 0.0:
		return
	impact = 1.15
	var damage := clampi(int(absf(speed) * 0.55), 2, 22)
	if mode != DUEL:
		condition = maxi(condition - damage, 0)
	speed *= 0.27
	yaw = 0.0
	if mode == TRUCK:
		finish(false, "Cargo damaged")

func step(dt: float, steer: float, gas: bool, brake: bool) -> void:
	if result:
		return
	steering = move_toward(steering, clampf(steer, -1, 1), dt * 4.6)
	braking = brake
	if not started and not gas:
		return
	started = true
	elapsed += dt
	impact = maxf(impact - dt, 0.0)
	var truck := mode == TRUCK
	var health := 1.0 if mode == DUEL else condition * 0.01
	var level := 0 if mode == DUEL else upgrade
	var vmax := (28.0 if truck else 45.0 + level * 3.0) * (0.82 + 0.18 * health)
	var acceleration := (5.0 if truck else 8.2 + level * 0.6) * (1.0 - 0.46 * absf(speed) / vmax)
	if brake:
		speed = move_toward(speed, 0, (12.0 if truck else 15.0) * dt)
	elif gas:
		speed = move_toward(speed, -7.5 if reverse else vmax, acceleration * dt)
	else:
		speed = move_toward(speed, 0, dt * (1.5 + 0.055 * absf(speed)))

	# Speed-sensitive steering assist. Release to align smoothly with the road.
	var max_yaw := atan(8.2 / (absf(speed) + 4.0))
	var target := steering * max_yaw * (0.76 if truck else 1.0)
	yaw = move_toward(yaw, target, dt * clampf(absf(speed) * 0.22, 0.65, 1.55))
	x += speed * sin(yaw) * dt
	if mode == LANE:
		# Weaken steering assist on bends for this precision challenge.
		x -= speed * sin(heading(s)) * 0.24 * dt
	s += speed * cos(yaw) * dt
	if s < 0.0:
		s = 0.0
		speed = 0.0
	var edge := 6.85 if mode == PARK else (5.9 if truck else 6.15)
	if x < -edge or x > edge:
		x = clampf(x, -edge, edge)
		hit()
	for car in traffic:
		car.s += dt * car.v
		if car.s < s - 190:
			car.s += 660.0
		elif car.s > s + 470:
			car.s -= 660.0
		if absf(car.x - x) >= (2.13 if truck else 1.91):
			continue
		var clearance := 5.65 if truck else 4.55
		if car.s >= s and car.s - s < clearance:
			hit()
			s = maxf(0.0, car.s - clearance)
		elif car.s < s and s - car.s < clearance:
			if speed < 0:
				hit()
			car.s = s - clearance
	if mode == FREE and s >= LENGTH:
		s -= LENGTH
		for car in traffic:
			car.s -= LENGTH
	check_objective(dt, gas and not brake)

func check_objective(dt: float, power: bool) -> void:
	var goal: int = MODES[mode][2]
	match mode:
		FREE:
			return
		PARK:
			if absf(x - 6.22) < 0.53 and absf(s - goal) < 1.36 and absf(speed) < 0.15 and absf(yaw) < 0.18:
				finish(true, "Perfect stop")
			elif s > goal + 55:
				finish(false, "Missed the bay")
			return
		LANE:
			if absf(x) > 1.05:
				finish(false, "Outside the lane")
		ECO:
			fuel -= dt * (0.004 + (0.014 + speed * speed * 0.000028 if power else 0.0))
			if fuel <= 0:
				finish(false, "Out of fuel")
		SPEED:
			streak = streak + dt if speed >= 120.0 / 3.6 else 0.0
			if streak >= 8:
				finish(true, "Speed sustained")
			elif s >= goal:
				finish(false, "Road ended")
			return
		CLOCK:
			if elapsed > 32:
				finish(false, "Time ran out")
		PURSUIT:
			police_gap += (speed * cos(yaw) - minf(30, elapsed * 6.4)) * dt
			if police_gap <= 5:
				finish(false, "Caught by patrol")
	if s >= goal:
		finish(true, "Route complete")
