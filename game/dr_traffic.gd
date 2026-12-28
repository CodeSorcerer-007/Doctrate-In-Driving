extends RefCounted
class_name DrTraffic

# Exact port of Dr. Driving 1.73 AI traffic (src/traffic.rs / drdriving.e)
# 50-slot pool; straight-lane driving with "future" lookahead box braking against
# player collision circles, barricades, and other visible traffic cars.

const DrMath = preload("res://game/dr_math.gd")
const DrCars = preload("res://game/dr_cars.gd")

const MAX_TRAFFIC: int = 50

var visible: bool = false
var id: int = -1
var kind: int = 0
var angle: int = 0 # 0, 90, 180, 270
var braking: bool = false
var dir: Vector2 = Vector2.ZERO
var rec: Dictionary = DrMath.make_rect()
var future: Dictionary = DrMath.make_rect()
var v: Vector2 = Vector2.ZERO
var a: Vector2 = Vector2.ZERO
var v_max: float = 12.0
var lane: int = 0
var ang_distance: float = 0.0
var ang_velocity: float = 100.0
var wheel_height: float = 0.375
var wheel_front: float = 0.0
var wheel_back: float = 0.0
var wheel_width_ratio: float = 0.0

func setup(
	p_id: int,
	p_kind: int,
	cell_x: int,
	cell_y: int,
	grid_dir: Vector2i,
	offset: float,
	p_lane: int,
	accel_kmh: int,
	init_kmh: int,
	vmax_kmh: int,
	right_driver: bool
) -> void:
	visible = true
	id = p_id
	v_max = float(vmax_kmh) / 3.6
	lane = p_lane
	var idx: int = DrMath.grid_dir_index(grid_dir)
	kind = p_kind
	var info: Dictionary = DrCars.car(p_kind)
	wheel_height = float(info["wheel_height"])
	wheel_front = float(info["wheel_front"])
	wheel_back = float(info["wheel_back"])
	wheel_width_ratio = float(info["wheel_width_ratio"])
	ang_distance = 0.0
	ang_velocity = 50.0 / wheel_height

	var rcx: float = float(cell_x * DrMath.BLOCK) + float(grid_dir.x) * offset
	var rcy: float = float(cell_y * DrMath.BLOCK) + float(grid_dir.y) * offset
	var acc: float = float(accel_kmh) / 3.6
	a = Vector2(float(grid_dir.x) * acc, float(grid_dir.y) * acc)
	var v0: float = float(init_kmh) / 3.6
	v = Vector2(float(grid_dir.x) * v0, float(grid_dir.y) * v0)
	dir = Vector2(float(grid_dir.x), float(grid_dir.y))
	angle = idx * 90
	braking = false

	var hl: float = float(info["half_length"])
	var hw: float = float(info["half_width"])
	var hx: float = hw if grid_dir.x == 0 else hl
	var hy: float = hl if grid_dir.x == 0 else hw
	var side: float = -1.0 if right_driver else 1.0
	var lane_off: float = float(p_lane) * 3.2 + 1.6
	rcx -= float(grid_dir.y) * lane_off * side
	rcy += lane_off * float(grid_dir.x) * side
	rec = DrMath.make_rect(rcx, rcy, hx, hy)
	future = DrMath.make_rect(rcx, rcy, hx + absf(dir.x) * 3.0, hy + absf(dir.y) * 3.0)

func _front_safe(player_circles: Array, barricades: Array, cars: Array) -> bool:
	var rc: Vector2 = rec["c"]
	future["c"] = Vector2(rc.x + dir.x * 3.0 + v.x * 0.3, rc.y + dir.y * 3.0 + v.y * 0.3)
	if DrMath.circle_rect(player_circles[0], future) and (
		DrMath.circle_rect(player_circles[1], future)
		or DrMath.circle_rect(player_circles[2], future)
		or DrMath.circle_rect(player_circles[3], future)
	):
		return false
	for b in barricades:
		if bool(b["active"]) and DrMath.rect_rect(b["rect"], future):
			return false
	for o in cars:
		if o.visible and o.id != id and DrMath.rect_rect(o.rec, future):
			return false
	return true

func _brake(dt: float) -> void:
	braking = true
	v.x -= dir.x * 7.0 * dt
	v.y -= dir.y * 7.0 * dt
	if absf(v.x) < 1.0:
		v.x = 0.0
	if absf(v.y) < 1.0:
		v.y = 0.0

func update(dt: float, player_circles: Array, barricades: Array, cars: Array) -> void:
	if not visible:
		return
	braking = false
	if v_max < 1.0:
		return
	if _front_safe(player_circles, barricades, cars):
		v.x = clampf(v.x + a.x * dt, -v_max, v_max)
		v.y = clampf(v.y + a.y * dt, -v_max, v_max)
	else:
		_brake(dt)
	var rc: Vector2 = rec["c"]
	rec["c"] = Vector2(rc.x + v.x * dt, rc.y + v.y * dt)
	ang_distance += absf(v.x + v.y) * dt * ang_velocity
	if ang_distance > 360.0:
		ang_distance -= 360.0

func duplicate_car() -> DrTraffic:
	var c := DrTraffic.new()
	c.visible = visible
	c.id = id
	c.kind = kind
	c.angle = angle
	c.braking = braking
	c.dir = dir
	c.rec = {"c": Vector2(rec["c"]), "hx": float(rec["hx"]), "hy": float(rec["hy"])}
	c.future = {"c": Vector2(future["c"]), "hx": float(future["hx"]), "hy": float(future["hy"])}
	c.v = v
	c.a = a
	c.v_max = v_max
	c.lane = lane
	c.ang_distance = ang_distance
	c.ang_velocity = ang_velocity
	c.wheel_height = wheel_height
	c.wheel_front = wheel_front
	c.wheel_back = wheel_back
	c.wheel_width_ratio = wheel_width_ratio
	return c
