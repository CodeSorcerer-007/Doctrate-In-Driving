extends RefCounted
class_name DrMath

# Exact port of Dr. Driving 1.73 package Q (math.rs)
# All numeric behavior mirrors f32/i32 from the decompiled Java original.

const VEC_DEG2RAD: float = 0.01745
const DEG2RAD: float = 0.017453292
const RAD2DEG: float = 57.29578

# Grid pitch of the city: one block is 140 world units.
const BLOCK: int = 140
const BLOCK_F: float = 140.0

static func java_round(x: float) -> int:
	return int(floor(x + 0.5))

static func vec2_rotate_deg(v: Vector2, deg: float) -> Vector2:
	var r: float = deg * VEC_DEG2RAD
	var c: float = cos(r)
	var s: float = sin(r)
	return Vector2(v.x * c - v.y * s, v.x * s + v.y * c)

static func vec2_norm(v: Vector2) -> Vector2:
	var d: float = v.length()
	if d != 0.0:
		return v / d
	return Vector2.ZERO

static func vec2_dist_sq(a: Vector2, bx: float, by: float) -> float:
	var dx: float = a.x - bx
	var dy: float = a.y - by
	return dx * dx + dy * dy

# Circle: {c: Vector2, r: float}
static func make_circle(cx: float = 0.0, cy: float = 0.0, r: float = 0.0) -> Dictionary:
	return {"c": Vector2(cx, cy), "r": r}

# Rect: axis-aligned box stored as center + half extents {c: Vector2, hx: float, hy: float}
static func make_rect(cx: float = 0.0, cy: float = 0.0, hx: float = 0.0, hy: float = 0.0) -> Dictionary:
	return {"c": Vector2(cx, cy), "hx": hx, "hy": hy}

# Zone: {active: bool, rect: Rect}
static func make_zone(hx: float = 0.0, hy: float = 0.0, active: bool = true) -> Dictionary:
	return {"active": active, "rect": make_rect(0.0, 0.0, hx, hy)}

# GridDir: unit grid direction. Index: 0 = -y (north), 1 = +x (east), 2 = +y (south), 3 = -x (west)
static func grid_dir_from_index(i: int) -> Vector2i:
	match posmod(i, 4):
		0: return Vector2i(0, -1)
		1: return Vector2i(1, 0)
		2: return Vector2i(0, 1)
		_: return Vector2i(-1, 0)

static func grid_dir_index(d: Vector2i) -> int:
	if d.y < 0:
		return 0
	elif d.y > 0:
		return 2
	elif d.x < 0:
		return 3
	return 1

static func grid_dir_turned_index(d: Vector2i, rel: int) -> int:
	var i: int = grid_dir_index(d) + rel
	while i < 0:
		i += 4
	while i > 3:
		i -= 4
	return i

# Elo-style expected score (logistic base 10, scale 4000)
static func expected_score(mine: float, opp: float) -> float:
	return 1.0 / (pow(10.0, (opp - mine) / 4000.0) + 1.0)

# Circle vs axis-aligned box overlap (Q.d.b)
static func circle_rect(c: Dictionary, r: Dictionary) -> bool:
	var cc: Vector2 = c["c"]
	var cr: float = float(c["r"])
	var rc: Vector2 = r["c"]
	var hx: float = float(r["hx"])
	var hy: float = float(r["hy"])
	if cc.x + cr < rc.x - hx or cc.x - cr > rc.x + hx:
		return false
	if cc.y + cr < rc.y - hy or cc.y - cr > rc.y + hy:
		return false
	var px: float = clampf(cc.x, rc.x - hx, rc.x + hx)
	var py: float = clampf(cc.y, rc.y - hy, rc.y + hy)
	return vec2_dist_sq(cc, px, py) < cr * cr

# Box vs box overlap (Q.d.c)
static func rect_rect(a: Dictionary, b: Dictionary) -> bool:
	var ac: Vector2 = a["c"]
	var ahx: float = float(a["hx"])
	var ahy: float = float(a["hy"])
	var bc: Vector2 = b["c"]
	var bhx: float = float(b["hx"])
	var bhy: float = float(b["hy"])
	return not (
		ac.x - ahx > bc.x + bhx
		or ac.x + ahx < bc.x - bhx
		or ac.y - ahy > bc.y + bhy
		or ac.y + ahy < bc.y - bhy
	)

static func angle_diff_deg(a: float, b: float) -> float:
	var d: float = fmod(a - b, 360.0)
	if d > 180.0:
		d -= 360.0
	if d < -180.0:
		d += 360.0
	return d

static func wrap_deg_360(a: float) -> float:
	while a > 360.0:
		a -= 360.0
	while a < 0.0:
		a += 360.0
	return a
