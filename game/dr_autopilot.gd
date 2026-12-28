extends RefCounted
class_name DrAutopilot

# Exact port of Dr. Driving 1.73 two-phase junction autopilot (src/autopilot.rs)

const DrMath = preload("res://game/dr_math.gd")
const DrWorld = preload("res://game/dr_world.gd")

static func wheel_for(u: float) -> float:
	if absf(u) < 0.02:
		return 0.0
	return signf(u) * clampf(sqrt(absf(u)) * 620.0 - 80.0, 0.0, 540.0)

static func drive(w: DrWorld, rd: bool) -> Dictionary:
	var side: float = -1.0 if rd else 1.0
	var lane: float = 4.8 * side
	var d := Vector2(float(w.curr_dir.x), float(w.curr_dir.y))
	var p := Vector2(-d.y, d.x)
	var pos := Vector2(w.player.cx, w.player.cy)
	var dir_ang: float = rad_to_deg(atan2(d.x, -d.y))
	var herr: float = DrMath.angle_diff_deg(dir_ang, w.player.angle)
	var jc := Vector2(float(w.cur.x) * 140.0, float(w.cur.y) * 140.0)
	var near_j: bool = pos.distance_to(jc) < 22.0
	var turning_now: bool = absf(herr) > 12.0 and near_j

	var aim := Vector2.ZERO
	var hold_line: bool = true
	var target_speed: float = 9.0
	if turning_now:
		var ha: float = roundf(w.player.angle / 90.0) * 90.0
		var hr: float = deg_to_rad(ha)
		var hv := Vector2(sin(hr), -cos(hr))
		var ahead: float = (jc.x - pos.x) * hv.x + (jc.y - pos.y) * hv.y
		var thr: float = 2.5 if w.rel_dir_cur == 2 else 4.5
		target_speed = 3.2
		if ahead > thr and absf(herr) > 60.0:
			var a_lane := Vector2(-hv.y, hv.x)
			var lat: float = (pos.x - jc.x) * a_lane.x + (pos.y - jc.y) * a_lane.y
			var correct: float = clampf(side * 4.8 - lat, -2.0, 2.0)
			aim = pos + hv * 10.0 + a_lane * correct
			hold_line = true
		else:
			aim = jc + d * 22.0 + p * lane
			hold_line = false
	else:
		var dst_p := Vector2(float(w.dst.x) * 140.0, float(w.dst.y) * 140.0)
		var along: float = (pos.x - dst_p.x) * d.x + (pos.y - dst_p.y) * d.y
		var lat_target: Vector2 = dst_p + p * lane
		aim = lat_target + d * (along + 18.0)
		hold_line = true
		if w.rel_dir_next != 0 and -along < 50.0:
			target_speed = 4.0

	var want: float = rad_to_deg(atan2(aim.x - pos.x, -(aim.y - pos.y)))
	var err: float = DrMath.angle_diff_deg(want, w.player.angle)
	if not hold_line and absf(err) > 100.0:
		var a_rad: float = deg_to_rad(w.player.angle)
		var lateral: float = (aim.x - pos.x) * cos(a_rad) + (aim.y - pos.y) * sin(a_rad)
		err = absf(err) if lateral >= 0.0 else -absf(err)

	var v_eff: float = maxf(w.speed, 1.0)
	var omega: float = clampf(2.4 * err, -130.0, 130.0)
	var u: float = clampf(omega / (w.player.wheel_factor * v_eff), -1.0, 1.0)
	return {
		"accel": w.speed < target_speed,
		"brake": w.speed > target_speed + 2.5,
		"wheel": wheel_for(u),
	}
