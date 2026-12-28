extends RefCounted
class_name DrSession

# Exact port of Dr. Driving 1.73 race session state machine (src/session.rs / drdriving.d)

const DrMission = preload("res://game/dr_mission.gd")
const DrEconomy = preload("res://game/dr_economy.gd")
const DrSave = preload("res://game/dr_save.gd")
const DrWorld = preload("res://game/dr_world.gd")

const WHEEL_MAX: float = 540.0
const WHEEL_KEY_RATE: float = 700.0
const START_DELAY: float = 2.4
const SUCCESS_INPUT_DELAY: float = 2.5
const ENDING_INPUT_DELAY: float = 1.5

enum Phase {
	STARTING,
	PLAYING,
	PAUSED,
	SUCCESS,
	ENDING,
}

var world: DrWorld
var phase: int = Phase.STARTING
var outcome: int = DrEconomy.Outcome.SUCCESS
var phase_time: float = 0.0
var wheel_angle: float = 0.0
var _prev_steer: float = 0.0
var _was_brake: bool = false
var camera_mode: int = 4 # 2 = far chase, 3 = near chase, 4 = driver seat
var mirror_back: bool = false
var mirror_left: bool = false
var mirror_right: bool = false
var result: Dictionary = {}
var online: bool = false
var online_friendly: bool = false
var online_opp_rating: int = 0
var local_finish: int = -1 # -1 none, 0 lost, 1 won

static func steer_from_wheel(angle: float, sensitivity: int) -> float:
	var k: float = float(sensitivity * 10)
	if angle > 0.2:
		var f: float = (angle + k + 80.0) / (k + 620.0)
		return f * f
	elif angle < -0.2:
		var f: float = ((-angle) + k + 80.0) / (k + 620.0)
		return -(f * f)
	return 0.0

static func make_input() -> Dictionary:
	return {
		"accel": false,
		"brake": false,
		"steer": 0,          # -1, 0, +1 (held keys)
		"wheel_held": false, # drag/keys holding wheel: suppress self-center
		"horn": false,
		"blinker_left": false,
		"blinker_right": false,
		"hazard": false,
		"camera": false,
		"gear": -1,          # -1 = none, 0..3 = P/R/N/D
		"mirror_back": false,
		"mirror_left": false,
		"mirror_right": false,
		"pause": false,
	}

func _init(p_world: DrWorld, p_online: bool = false, friendly: bool = false, opp_rating: int = 0) -> void:
	world = p_world
	online = p_online
	online_friendly = friendly
	online_opp_rating = opp_rating
	phase = Phase.STARTING
	phase_time = 0.0
	wheel_angle = 0.0
	_prev_steer = 0.0
	_was_brake = false
	camera_mode = 4
	mirror_back = false
	mirror_left = false
	mirror_right = false
	result = {}
	local_finish = -1

func mode_number() -> int:
	match phase:
		Phase.STARTING: return DrWorld.MODE_STARTING
		Phase.PLAYING: return DrWorld.MODE_PLAYING
		Phase.PAUSED: return 4
		Phase.SUCCESS: return DrWorld.MODE_SUCCESS
		Phase.ENDING:
			return DrWorld.MODE_MULTI_ENDING if outcome == DrEconomy.Outcome.OPP_WIN else 6
	return 6

func is_over() -> bool:
	return phase == Phase.SUCCESS or phase == Phase.ENDING

func can_continue() -> bool:
	if phase == Phase.SUCCESS:
		return phase_time > SUCCESS_INPUT_DELAY
	if phase == Phase.ENDING:
		return phase_time > ENDING_INPUT_DELAY
	return false

func _set_phase(p: int) -> void:
	phase = p
	phase_time = 0.0

func _move_objects(dt: float, input: Dictionary, save: DrSave, ev: Array) -> void:
	if bool(input.get("horn", false)):
		ev.append({"type": "horn"})
	if bool(input.get("camera", false)):
		camera_mode += 1
		if camera_mode > 4:
			camera_mode = 2

	if bool(input.get("hazard", false)):
		var was: bool = world.emergency
		world.emergency = not was
		if not was:
			ev.append({"type": "blinker_sound", "on": true})
		elif world.blinker == 0:
			ev.append({"type": "blinker_sound", "on": false})

	for pair in [["blinker_left", -1], ["blinker_right", 1]]:
		if bool(input.get(pair[0], false)):
			if world.blinker == 0:
				world.blinker = int(pair[1])
				ev.append({"type": "blinker_sound", "on": true})
			else:
				world.blinker = 0
				if not world.emergency:
					ev.append({"type": "blinker_sound", "on": false})

	var g_in: int = int(input.get("gear", -1))
	if g_in >= 0 and world.speed < 5.0:
		if world.gear != g_in:
			world.gear = g_in
			ev.append({"type": "shift", "gear": g_in})

	var playing: bool = (phase == Phase.PLAYING)
	var steer_dir: int = int(input.get("steer", 0))
	if playing and steer_dir != 0:
		wheel_angle = clampf(wheel_angle + float(steer_dir) * WHEEL_KEY_RATE * dt, -WHEEL_MAX, WHEEL_MAX)
	var steer: float = steer_from_wheel(wheel_angle, save.wheel_sensitivity) if playing else 0.0

	var mode_no: int = mode_number()
	var brake_in: bool = bool(input.get("brake", false))
	var accel_in: bool = bool(input.get("accel", false))
	var was_brake: bool = _was_brake
	_was_brake = brake_in

	var drifting_before: bool = world.drifting
	var lane_before: int = world.current_lane()
	world.update(dt, mode_no, accel_in, brake_in, steer)
	if world.mission == DrMission.BROKEN_BRAKE and brake_in and not was_brake and playing:
		ev.append({"type": "brake_sound"})
	if not drifting_before and world.drifting:
		ev.append({"type": "drift_start"})
	if drifting_before and not world.drifting:
		ev.append({"type": "drift_end"})

	# Moving to an adjacent lane while signalling toward it pays one coin
	var lane_after: int = world.current_lane()
	var rd: bool = save.right_driver
	var b: int = world.blinker
	if b != 0 and not world.now_turning and lane_before != lane_after:
		var ok: bool
		if lane_before < lane_after:
			ok = ((not rd and b > 0) or (rd and b < 0))
		else:
			ok = ((not rd and b < 0) or (rd and b > 0))
		if ok:
			world.coins_acquired += 1
			ev.append({"type": "coin", "reason": "lane_change"})

	# Speed-dependent wheel self-centering when released
	if steer_dir == 0 and not bool(input.get("wheel_held", false)):
		var rate: float = minf(world.speed, 10.0) * 80.0 * dt
		if wheel_angle > rate:
			wheel_angle -= rate
		elif wheel_angle < -rate:
			wheel_angle += rate
		else:
			wheel_angle = 0.0

	# Blinker auto-cancels once the wheel returns back through center
	if _prev_steer > 0.1 and steer < 0.1 and world.blinker > 0:
		world.blinker = 0
		if not world.emergency:
			ev.append({"type": "blinker_sound", "on": false})
	if _prev_steer < -0.1 and steer > -0.1 and world.blinker < 0:
		world.blinker = 0
		if not world.emergency:
			ev.append({"type": "blinker_sound", "on": false})
	_prev_steer = steer

func _finish(p_outcome: int, save: DrSave) -> void:
	var run: Dictionary = world.run_stats()
	var unlocked: Array[int] = []
	var multi: Dictionary = {}
	if online:
		multi = DrEconomy.finish_multiplayer(save, run, p_outcome, online_opp_rating, online_friendly)
		unlocked = multi["unlocked"]
		if p_outcome == DrEconomy.Outcome.ACCIDENT or p_outcome == DrEconomy.Outcome.NO_FUEL:
			local_finish = 0
	else:
		unlocked = DrEconomy.finish_mission(save, run, p_outcome)
	outcome = p_outcome
	result = {"outcome": p_outcome, "success": {}, "unlocked": unlocked, "multi": multi}
	_set_phase(Phase.ENDING)

func force_fail(p_outcome: int, save: DrSave, ev: Array) -> void:
	world.driver["active"] = (p_outcome == DrEconomy.Outcome.ACCIDENT)
	ev.append({"type": "crash" if p_outcome == DrEconomy.Outcome.ACCIDENT else "out_of_fuel"})
	_finish(p_outcome, save)

func opponent_finished(opponent_won: bool, save: DrSave) -> Array:
	var ev: Array = []
	if not online or is_over():
		return ev
	if opponent_won:
		_finish(DrEconomy.Outcome.OPP_WIN, save)
	else:
		var run: Dictionary = world.run_stats()
		var multi: Dictionary = DrEconomy.finish_multiplayer(save, run, DrEconomy.Outcome.OPP_LOSE, online_opp_rating, online_friendly)
		outcome = DrEconomy.Outcome.OPP_LOSE
		result = {"outcome": outcome, "success": {}, "unlocked": multi["unlocked"], "multi": multi}
		_set_phase(Phase.SUCCESS)
		ev.append({"type": "won"})
	return ev

func forfeit(save: DrSave) -> Array:
	if not online or is_over():
		return []
	var run: Dictionary = world.run_stats()
	var multi: Dictionary = DrEconomy.finish_multiplayer(save, run, DrEconomy.Outcome.NO_FUEL, online_opp_rating, online_friendly)
	local_finish = 0
	outcome = DrEconomy.Outcome.NO_FUEL
	result = {"outcome": outcome, "success": {}, "unlocked": multi["unlocked"], "multi": multi}
	_set_phase(Phase.ENDING)
	return []

func frame(dt: float, input: Dictionary, save: DrSave) -> Array:
	var ev: Array = []
	phase_time += dt
	if phase == Phase.PAUSED:
		if bool(input.get("pause", false)):
			_set_phase(Phase.PLAYING)
			ev.append({"type": "paused", "paused": false})
		return ev
	if phase == Phase.ENDING:
		if outcome == DrEconomy.Outcome.OPP_WIN:
			_move_objects(dt, input, save, ev)
		return ev
	if phase == Phase.SUCCESS:
		_move_objects(dt, input, save, ev)
		return ev

	_move_objects(dt, input, save, ev)

	if bool(input.get("pause", false)) and not online:
		_set_phase(Phase.PAUSED)
		ev.append({"type": "paused", "paused": true})
		return ev
	if bool(input.get("mirror_back", false)) and camera_mode > 2:
		mirror_back = not mirror_back
	if bool(input.get("mirror_left", false)) and camera_mode == 4:
		mirror_left = not mirror_left
	if bool(input.get("mirror_right", false)) and camera_mode == 4:
		mirror_right = not mirror_right

	if phase == Phase.PLAYING:
		if world.check_accident():
			save.accident_no += 1
			world.driver["active"] = true
			ev.append({"type": "crash", "strength": clampf(world.speed / 25.0, 0.4, 1.0)})
			_finish(DrEconomy.Outcome.ACCIDENT, save)
			return ev
		if (not world.endless) and world.speed < 0.1 and (world.gas_left < 0.0 or world.travel_time > DrWorld.MAX_RUN_SECONDS):
			world.driver["active"] = false
			ev.append({"type": "out_of_fuel"})
			_finish(DrEconomy.Outcome.NO_FUEL, save)
			return ev

	if world.complete_sub_mission():
		ev.append({"type": "coin", "reason": "sub_mission"})
	if world.sub_mission_lane < 0:
		world.make_sub_mission()

	var was_turning: bool = world.now_turning
	if world.advance_block(save):
		world.find_next_mission(save)

	# Finishing a turn: score by how quickly it was taken relative to speed & engine_power
	if was_turning and not world.now_turning:
		var t: float = world.travel_time - world.turn_start_time
		if t < 6.0:
			var sc: int = int(((world.speed * 0.25) + 13.0) - (t * 5.0) - world.engine_power)
			var rel: int = world.rel_dir_cur
			if save.right_driver:
				if rel == 3: rel = 1
				elif rel == 1: rel = 3
			if rel == 3:
				sc += 1
			elif rel == 2:
				sc += 7
			if sc > 1:
				var rate: int = 0
				if sc > 7:
					world.perfect_turns += 1
					rate = 2
				elif sc > 4:
					rate = 1
				ev.append({"type": "turn_rating", "rate": rate})
				if rate > 0:
					world.coins_acquired += 1
					ev.append({"type": "coin", "reason": "turn"})

	# Signalling the right way as the turn starts pays one coin
	if not was_turning and world.now_turning and world.blinker != 0:
		var b: int = world.blinker
		var rd: bool = save.right_driver
		var good: bool = (
			(b < 0 and world.rel_dir_next == 3)
			or (b > 0 and world.rel_dir_next == 1)
			or (world.rel_dir_next == 2 and ((rd and b > 0) or (not rd and b < 0)))
		)
		if good:
			world.coins_acquired += 1
			ev.append({"type": "coin", "reason": "turn_signal"})

	if world.pass_check_point():
		var run: Dictionary = world.run_stats()
		if online:
			var multi: Dictionary = DrEconomy.finish_multiplayer(save, run, DrEconomy.Outcome.SUCCESS, online_opp_rating, online_friendly)
			outcome = DrEconomy.Outcome.SUCCESS
			result = {"outcome": outcome, "success": {}, "unlocked": multi["unlocked"], "multi": multi}
			local_finish = 1
		else:
			var sr: Dictionary = DrEconomy.complete_mission_success(save, run)
			outcome = DrEconomy.Outcome.SUCCESS
			result = {"outcome": outcome, "success": sr, "unlocked": sr["unlocked"], "multi": {}}
		_set_phase(Phase.SUCCESS)
		world.on_change_success()
		ev.append({"type": "won"})
		return ev

	if phase == Phase.STARTING and phase_time > START_DELAY:
		_set_phase(Phase.PLAYING)
		ev.append({"type": "go"})
	return ev
