extends Node3D

const Drive = preload("res://game/drive.gd")
const Coast = preload("res://game/coast.gd")
const CitySim = preload("res://game/city_sim.gd")
const CityWorld = preload("res://game/city_world.gd")
const DrCars = preload("res://game/dr_cars.gd")
const DrSave = preload("res://game/dr_save.gd")
const DrEconomy = preload("res://game/dr_economy.gd")
const DrSession = preload("res://game/dr_session.gd")
const DrWorld = preload("res://game/dr_world.gd")
const Vehicle = preload("res://game/vehicle.gd")
const Hud = preload("res://game/hud.gd")
const Fx = preload("res://game/fx.gd")
const Motor = preload("res://game/motor.gd")
const DeviceTier = preload("res://game/device_tier.gd")

const PROFILE := "user://driver.cfg"
const DR_SAVE_PATH := "user://drdriving_save.json"
const SAVE_VER := 5
const FPS_CAPS := [0, 30, 40, 60, 90, 120, 144]
const SOLO_SLOTS := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 12, 13]
const CITY_SLOT_MAP := {
	0: CitySim.M_HIGHWAY,
	1: CitySim.M_CITY_TURN,
	2: CitySim.M_LANE,
	3: CitySim.M_PARK,
	4: CitySim.M_FUEL,
	5: CitySim.M_SPEED,
	6: CitySim.M_TIME_TRIAL,
	7: CitySim.M_HEAVY,
	8: CitySim.M_PURSUIT,
	9: CitySim.M_VIP,
	10: CitySim.M_FREE_CITY,
	11: CitySim.M_DUEL,
	12: CitySim.M_BROKEN_BRAKE,
	13: CitySim.M_DRIFT,
}

var road := Coast.new()
var city := CityWorld.new()
var sim := Drive.new()
var city_sim := CitySim.new()
var in_city := true
var _road_created := false
var active_slot := 0
var fx := Fx.new()
var sound := Motor.new()
var camera := Camera3D.new()
var mirror := SubViewport.new()
var rear := Camera3D.new()
var hud := Hud.new()

var player: Vehicle
var patrol: Vehicle
var ghost_car: Vehicle
var city_car_pool := {} # slot_id -> {node: Vehicle, dr_kind: int}
var cars := []
var car_kinds := []
var cross_cars := []
var cone_nodes := []
var cones_root := Node3D.new()

# View & settings
var cam_mode := 0 # 0 Near Chase, 1 Cockpit (Driver's seat), 2 Far Chase
var cockpit := false
var device_spec: Dictionary = {}
var max_quality := 2
var allowed_fps: Array = [30, 40, 60]
var quality_prof: Dictionary = {}
var quality := 0
var fps_cap := 0
var _mirror_skip := 2
var _auto_scale_drop := 0.0
var _gov_timer := 0.0
var _gov_frames := 0
var _gov_applied := false
var vsync_enabled := true
var control_mode := 0 # 0 Wheel, 1 Buttons, 2 Tilt
var tilt_offset := 0.0
var left_handed := false
var control_opacity := 0.92
var shake_scale := 1.0
var reduce_flash := false
var colorblind := 0
var show_fps := false
var haptics := true
var free_biome := Drive.BIOME_METRO
var showroom_env := 0 # 0 Sunset, 1 Day, 2 Night, 3 Rain
var far := 280.0
var visual_yaw := 0.0
var visual_roll := 0.0
var visual_pitch := 0.0
var cam_x_lag := 0.0
var orbit_angle := 0.55
var time_sec := 0.0
var rain_amt := 0.0
var hitstop_timer := 0.0
var cam_flash := 0.0
var frame := 0
var countdown := 0.0 # resume countdown only (start countdown is DrSession.STARTING 2.4s)
var last_cd_int := 0
var last_best_flag := false
var last_daily_bonus := 0
var last_gold_bonus := 0
var sound_cue := ""
var sound_cue_until := 0
var success_cam_pos := Vector3.ZERO
var _result_opened := false
var _last_phase := -1

# Career profile (coins/gold/cars/upgrades/records/achievements live in city_sim.dr_save!)
var practice := false
var credits := 0 # kept mirrored with city_sim.dr_save.coin
var owned := [0]
var paint := 0
var rim := 0
var stripe := false
var underglow := 0
var plate_idx := 0
var garage_car := 0 # currently previewed car in Garage (0..27)
var best := {}
var stars_map := {}
var badges := []
var best_ghosts := {}
var first_ghost := []
var hints_done := {}
var daily_done_date := ""
var snap_coin := 0
var snap_exp := 0
var snap_gold := 0
var result_last_record := 0
var result_record := 0
var result_reward := 0
var result_new_record := false
var _pending_result_page := ""

# Duel state
var first_time := 0.0
var first_collisions := 0
var duel_seed := 1

# Perf stats & sub-tick interpolation
var fps_smooth := 60.0
var frame_ms_smooth := 16.6
var has_prev_tick := false
var prev_c_wx := 0.0
var prev_c_wz := 0.0
var prev_c_yaw := 0.0
var prev_c_police_pos := Vector2.ZERO
var prev_c_police_yaw := 0.0
var prev_police_gap := 0.0
var prev_c_traffic := {} # slot_id -> Vector3(x, z, angle)

func _ready() -> void:
	device_spec = DeviceTier.detect()
	max_quality = int(device_spec["max_quality"])
	allowed_fps = device_spec["allowed_fps"]
	quality = int(device_spec["default_quality"])
	fps_cap = int(device_spec["default_fps"])
	load_profile()
	quality = clampi(quality, 0, max_quality)
	fps_cap = DeviceTier.clamp_fps_to_allowed(fps_cap, allowed_fps)
	add_child(sound)
	sound.apply_volumes()
	add_child(city)
	city.create()
	city.visible = true
	add_child(fx)
	add_child(cones_root)
	cones_root.visible = false

	add_child(camera)
	camera.current = true
	camera.cull_mask = 1
	camera.near = 0.2
	camera.far = 520.0

	mirror.disable_3d = false
	mirror.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(mirror)
	mirror.add_child(rear)
	rear.current = true
	rear.fov = 30.0
	rear.far = 210.0

	set_quality(quality)

	patrol = Vehicle.new()
	add_child(patrol)
	patrol.make(Color("172338"), "coupe", true, false, 1, false)
	patrol.set_layer_mask(3)
	patrol.visible = false

	ghost_car = Vehicle.new()
	add_child(ghost_car)
	ghost_car.make(Vehicle.PALETTE[2], "coupe", false, false, 0, false, true)
	ghost_car.visible = false

	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(hud)
	hud.setup(self)

	begin(0, false, true)
	hud.open("title")

func set_quality(value: int) -> void:
	quality = clampi(value, 0, max_quality)
	var is_mob := OS.has_feature("mobile")
	quality_prof = DeviceTier.profile(quality, is_mob)
	var eff_scale := maxf(0.52, float(quality_prof["scale"]) - _auto_scale_drop)
	get_viewport().scaling_3d_scale = eff_scale
	get_viewport().msaa_3d = int(quality_prof["msaa"])
	far = float(quality_prof["far"])
	camera.far = float(quality_prof["cam_far"])
	rear.far = float(quality_prof["rear_far"])
	mirror.size = quality_prof["mirror_size"]
	_mirror_skip = int(quality_prof["mirror_skip"])
	var fast_f := bool(quality_prof["fast_mode"])
	city.apply_quality_profile(quality_prof)
	if _road_created and road and road.surface:
		road.surface.set_shader_parameter("fast_mode", 1.0 if fast_f else 0.0)
	if player and is_instance_valid(player) and not player.is_ghost:
		player.set_fast_mode(fast_f)
	if patrol and is_instance_valid(patrol):
		patrol.set_fast_mode(fast_f)
	for k in city_car_pool.keys():
		var vn: Vehicle = city_car_pool[k]["node"]
		if is_instance_valid(vn) and not vn.is_ghost:
			vn.set_fast_mode(fast_f)
	apply_display_pacing()

func apply_display_pacing() -> void:
	fps_cap = DeviceTier.clamp_fps_to_allowed(fps_cap, allowed_fps)
	Engine.max_fps = fps_cap
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)

func cycle_quality() -> void:
	if max_quality == 0:
		hud.tell("LOCKED TO LOW • %s (%.1f GB)" % [str(device_spec.get("gpu", "GPU")), float(device_spec.get("ram_gb", 0.0))])
		return
	var next_q := (quality + 1) % (max_quality + 1)
	set_quality(next_q)
	save_profile()
	if max_quality < 3 and next_q == max_quality:
		hud.tell("MAX FOR DEVICE: %s" % DeviceTier.TIER_NAMES[max_quality])

func cycle_fps_cap() -> void:
	if allowed_fps.size() <= 1:
		hud.tell("LOCKED TO %d FPS FOR THIS DEVICE" % int(allowed_fps[0]))
		return
	var ci := allowed_fps.find(fps_cap)
	fps_cap = int(allowed_fps[(ci + 1) % allowed_fps.size()])
	apply_display_pacing()
	save_profile()

func device_tier_summary() -> String:
	var ram := float(device_spec.get("ram_gb", 0.0))
	var ram_s := ("%.1f GB" % ram) if ram > 0.5 else "—"
	return "%s • %s • %s • %d HZ" % [str(device_spec.get("tier_name", "MID")), str(device_spec.get("gpu", "GPU")), ram_s, int(device_spec.get("hz", 60))]

func display_refresh_hz() -> int:
	if DisplayServer.get_name() == "headless":
		return 0
	var hz := DisplayServer.screen_get_refresh_rate()
	return roundi(hz) if hz > 1.0 else 0

func fps_cap_label() -> String:
	match fps_cap:
		0:
			var hz := display_refresh_hz()
			return "AUTO  (%d HZ)" % hz if (hz > 0 and vsync_enabled) else "UNCAPPED (MAX)"
		40:
			return "40 FPS  (SAVER)"
		_:
			return "%d FPS" % fps_cap

func _ensure_road() -> void:
	if _road_created:
		return
	_road_created = true
	add_child(road)
	road.create()
	road.visible = false
	var fast_r := (quality == 0) or (OS.has_feature("mobile") and quality <= 1)
	if road.surface:
		road.surface.set_shader_parameter("fast_mode", 1.0 if fast_r else 0.0)
	if road.env_node.get_parent() == road:
		road.remove_child(road.env_node)

func _set_world_city(flag: bool) -> void:
	if not flag:
		_ensure_road()
	if in_city == flag and (not _road_created or road.visible == (not flag)) and city.visible == flag:
		return
	in_city = flag
	if _road_created:
		road.visible = not flag
	city.visible = flag
	cones_root.visible = false
	if flag:
		if _road_created and road.env_node.get_parent() == road:
			road.remove_child(road.env_node)
		if city.env_node.get_parent() != city:
			city.add_child(city.env_node)
	else:
		if city.env_node.get_parent() == city:
			city.remove_child(city.env_node)
		if road.env_node.get_parent() != road:
			road.add_child(road.env_node)

func _clear_city_car_pool() -> void:
	for k in city_car_pool.keys():
		var entry: Dictionary = city_car_pool[k]
		var nd: Vehicle = entry["node"]
		if is_instance_valid(nd):
			remove_child(nd)
			nd.queue_free()
	city_car_pool.clear()

func _sync_city_traffic_meshes(dt: float, bcfg: Dictionary, c_interp: bool, ca: float, wx_v: float, wz_v: float, c_blink: float) -> void:
	var seen := {}
	for tc in city_sim.traffic:
		var tid: int = int(tc["id"])
		var dr_k: int = int(tc.get("dr_kind", 0))
		seen[tid] = true
		var entry: Dictionary
		if not city_car_pool.has(tid) or int(city_car_pool[tid]["dr_kind"]) != dr_k:
			if city_car_pool.has(tid):
				var old_n: Vehicle = city_car_pool[tid]["node"]
				if is_instance_valid(old_n):
					remove_child(old_n)
					old_n.queue_free()
			var vn := Vehicle.new()
			add_child(vn)
			vn.make(DrCars.visual_color(dr_k), str(tc["kind"]), false, false, 0, false)
			vn.apply_biome(bcfg, rain_amt)
			var fast_t := (quality == 0) or (OS.has_feature("mobile") and quality <= 1)
			vn.set_fast_mode(fast_t)
			entry = {"node": vn, "dr_kind": dr_k}
			city_car_pool[tid] = entry
		else:
			entry = city_car_pool[tid]
		var car_n: Vehicle = entry["node"]
		var tcx: float = float(tc["x"])
		var tcz: float = float(tc["z"])
		var tang: float = float(tc["angle"])
		if c_interp and prev_c_traffic.has(tid):
			var pv: Vector3 = prev_c_traffic[tid]
			if absf(pv.z - tang) < 1.0 and Vector2(tcx - pv.x, tcz - pv.y).length() < 16.0:
				tcx = lerpf(pv.x, tcx, ca)
				tcz = lerpf(pv.y, tcz, ca)
		var dist_c: float = Vector2(tcx - wx_v, tcz - wz_v).length()
		car_n.visible = dist_c < far
		if car_n.visible:
			car_n.position = Vector3(tcx, 0.0, tcz)
			car_n.rotation.y = -deg_to_rad(tang)
			car_n.set_layer_mask(1)
			car_n.animate(float(tc["v"]) * dt, 0.0, bool(tc["braking"]), false, city_sim.biome == Drive.BIOME_NIGHT or rain_amt > 0.25, 0, c_blink)
	for k in city_car_pool.keys():
		if not seen.has(k):
			var nd: Vehicle = city_car_pool[k]["node"]
			if is_instance_valid(nd):
				nd.visible = false

func _snapshot_prev_state() -> void:
	prev_c_wx = city_sim.wx
	prev_c_wz = city_sim.wz
	prev_c_yaw = city_sim.yaw
	prev_c_police_pos = city_sim.police_pos
	prev_c_police_yaw = city_sim.police_yaw
	prev_police_gap = city_sim.police_gap
	prev_c_traffic.clear()
	for tc in city_sim.traffic:
		prev_c_traffic[int(tc["id"])] = Vector3(float(tc["x"]), float(tc["z"]), float(tc["angle"]))
	has_prev_tick = true

func set_cam_mode(mode_id: int) -> void:
	cam_mode = posmod(mode_id, 3)
	cockpit = (cam_mode == 1)
	if city_sim.dr_session != null:
		city_sim.dr_session.camera_mode = 4 if cam_mode == 1 else (3 if cam_mode == 0 else 2)

func total_stars() -> int:
	var sum := 0
	for k in stars_map:
		sum += int(stars_map[k])
	return sum

func unlocked_achievement_count() -> int:
	var n := 0
	for b in city_sim.dr_save.achievement:
		if b: n += 1
	return n

func today_key() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [int(d.year), int(d.month), int(d.day)]

func daily_mode() -> int:
	var d := Time.get_date_dict_from_system()
	var seed_val := int(d.year) * 372 + int(d.month) * 31 + int(d.day)
	return int(SOLO_SLOTS[seed_val % SOLO_SLOTS.size()])

func is_daily_complete() -> bool:
	return daily_done_date == today_key()

func current_plate_text() -> String:
	return Vehicle.PLATE_PRESETS[clampi(plate_idx, 0, Vehicle.PLATE_PRESETS.size() - 1)]

func sync_owned_array() -> void:
	owned.clear()
	for i in DrCars.PLAYER_CARS:
		if DrEconomy.owns_or_rents(city_sim.dr_save, i):
			owned.append(i)
	if owned.is_empty():
		owned.append(0)
	credits = city_sim.dr_save.coin

func apply_showroom_env() -> void:
	# v5.0 Garage Showroom uses our real PBR HDRI city boulevard instead of legacy unshaded Coast!
	_set_world_city(true)
	if hud.page == "garage":
		for k in city_car_pool.keys():
			var nd: Vehicle = city_car_pool[k]["node"]
			if is_instance_valid(nd): nd.visible = false
	var target_biome: int = city_sim.biome
	if hud.page == "garage":
		target_biome = [Drive.BIOME_COAST, Drive.BIOME_METRO, Drive.BIOME_NIGHT, Drive.BIOME_NIGHT][clampi(showroom_env, 0, 3)]
		rain_amt = 1.0 if showroom_env == 3 else 0.0
		if showroom_env != 3:
			fx.reset()
	else:
		rain_amt = 1.0 if city_sim.weather == 1 else 0.0
		fx.reset()
	var bcfg: Dictionary = Drive.BIOMES[clampi(target_biome, 0, Drive.BIOMES.size() - 1)]
	city.apply_biome(target_biome)
	if player and is_instance_valid(player):
		player.apply_biome(bcfg, rain_amt)

func rebuild_player_mesh(car_override: int = -1) -> void:
	if player and is_instance_valid(player):
		remove_child(player)
		player.queue_free()
	var cid: int = car_override if car_override >= 0 else (garage_car if hud.page == "garage" else city_sim.car_id)
	if city_sim.mode == CitySim.M_HEAVY and hud.page != "garage":
		cid = DrCars.TRUCK_CAR
	var vk: String = DrCars.visual_kind(cid)
	var is_pat: bool = (cid == 7)
	player = Vehicle.new()
	add_child(player)
	var col: Color = Vehicle.PALETTE[clampi(paint, 0, Vehicle.PALETTE.size() - 1)]
	var p_text := current_plate_text()
	player.make(col, vk, is_pat, true, rim, stripe, false, underglow, p_text, cid)
	var active_b: int = city_sim.biome
	if hud.page == "garage":
		active_b = [Drive.BIOME_COAST, Drive.BIOME_METRO, Drive.BIOME_NIGHT, Drive.BIOME_NIGHT][clampi(showroom_env, 0, 3)]
	var bcfg: Dictionary = Drive.BIOMES[clampi(active_b, 0, Drive.BIOMES.size() - 1)]
	player.apply_biome(bcfg, 1.0 if (hud.page == "garage" and showroom_env == 3) else rain_amt)
	var fast_p := bool(quality_prof.get("fast_mode", quality == 0))
	player.set_fast_mode(fast_p)
	var dmg_frac: float = clampf(float(city_sim.dr_save.car_damage[clampi(cid, 0, 31)]) / 9000.0, 0.0, 1.0)
	player.apply_style(col, rim, stripe, dmg_frac, underglow, p_text)
	if sound and is_instance_valid(sound):
		sound.set_car_bank(Vehicle.hero_model_for_car_id(cid, "police" if is_pat else vk))

func apply_player_style() -> void:
	if player and is_instance_valid(player):
		var cid: int = garage_car if hud.page == "garage" else city_sim.car_id
		var dmg_frac: float = clampf(float(city_sim.dr_save.car_damage[clampi(cid, 0, 31)]) / 9000.0, 0.0, 1.0)
		player.apply_style(
			Vehicle.PALETTE[clampi(paint, 0, Vehicle.PALETTE.size() - 1)],
			rim,
			stripe,
			dmg_frac,
			underglow,
			current_plate_text()
		)

func sync_career_to_city() -> void:
	city_sim.difficulty = sim.difficulty
	city_sim.weather = sim.weather
	city_sim.traffic_density = sim.traffic_density
	city_sim.manual_gear = sim.manual_gear
	if city_sim.dr_world != null:
		city_sim.dr_world.difficulty = sim.difficulty
		city_sim.dr_world.traffic_density = sim.traffic_density
		city_sim.dr_world.weather_wet = (sim.weather == 1)
		city_sim.dr_world.manual_gear_enabled = sim.manual_gear
	city_sim.sync_condition()
	sync_owned_array()
	sim.condition = city_sim.condition
	sim.body_hp = city_sim.body_hp
	sim.engine_hp = city_sim.engine_hp
	sim.tire_hp = city_sim.tire_hp
	left_handed = city_sim.dr_save.left_wheel

func begin(mode: int, second: bool = false, stay_silent: bool = false, override_biome: int = -1, park_stage: int = -1) -> void:
	active_slot = clampi(mode, 0, 13)
	_set_world_city(true)
	if active_slot == 11 and not second:
		first_time = 0.0
		first_collisions = 0
		first_ghost.clear()
		duel_seed = Time.get_ticks_usec() ^ int(Time.get_unix_time_from_system() * 1000.0)
	elif active_slot != 11:
		first_time = 0.0
		first_collisions = 0
		first_ghost.clear()

	# If selected car is a rental that ran out, fall back to best owned car (Dr. Driving rule)
	if city_sim.car_id >= DrCars.PURCHASABLE_CARS and city_sim.dr_save.car_rent[city_sim.car_id] < 1:
		city_sim.car_id = DrEconomy.best_car_id(city_sim.dr_save)
	garage_car = city_sim.car_id

	var c_mode: int = int(CITY_SLOT_MAP.get(active_slot, CitySim.M_HIGHWAY))
	sync_career_to_city()
	var bo: int = override_biome if override_biome >= 0 else (free_biome if active_slot == 10 else -1)
	var ps: int = park_stage if park_stage >= 0 else sim.park_stage
	var seed_use: int = duel_seed if active_slot == 11 else -1
	city_sim.start(c_mode, bo, ps, seed_use, second, first_ghost if second else [])

	# Sync audio settings from DrSave without clobbering saved volume sliders
	sound.music_muted = city_sim.dr_save.music_disabled
	sound.sfx_muted = city_sim.dr_save.sound_disabled
	sound.apply_volumes()

	# Snapshot pre-race economy counters for Dr. Driving result animation
	snap_coin = city_sim.dr_save.coin
	snap_exp = city_sim.dr_save.driver_exp
	snap_gold = city_sim.dr_save.gold
	_result_opened = false
	_pending_result_page = ""
	_last_phase = city_sim.phase

	# Mirror key header metadata onto sim for compatibility across shared HUD bits
	sim.mode = active_slot if active_slot < 12 else Drive.FREE
	sim.biome = city_sim.biome
	sim.park_stage = ps
	sim.result = ""
	sim.won = false
	sim.started = false
	sim.speed = 0.0; sim.steering = 0.0; sim.yaw = 0.0
	sim.braking = false; sim.handbrake = false; sim.reverse = false
	sim.gear = 1; sim.signal_dir = 0; sim.on_rumble = false
	sim.headlights = city_sim.headlights
	sim.slip = 0.0; sim.slipstream = 0.0; sim.streak = 0.0
	sim.elapsed = 0.0; sim.max_speed_kmh = 0.0
	sim.collisions = 0; sim.near_misses = 0; sim.combo = 0; sim.combo_timer = 0.0
	sim.red_violations = 0; sim.traps_hit = 0; sim.draft_count = 0
	sim.bonus_credits = 0; sim.stars = 0; sim.reward = 0
	sim.fuel = city_sim.fuel; sim.comfort = 100.0; sim.cargo_hp = 100.0
	sim.nitro = 1.0; sim.nitro_active = false
	sim.impact = 0.0; sim.shake = 0.0; sim.police_x = 0.0; sim.police_gap = city_sim.police_gap
	sim.star_notes.clear(); sim.new_badges.clear(); sim.ghost_samples.clear()

	rain_amt = 1.0 if city_sim.weather == 1 else 0.0
	city.apply_biome(city_sim.biome)
	patrol.apply_biome(Drive.BIOMES[clampi(city_sim.biome, 0, Drive.BIOMES.size() - 1)], rain_amt)
	_clear_city_car_pool()
	rebuild_player_mesh()
	fx.reset()
	visual_yaw = city_sim.yaw
	visual_roll = 0.0; visual_pitch = 0.0; cam_x_lag = 0.0
	has_prev_tick = false; _snapshot_prev_state()
	hitstop_timer = 0.0; cam_flash = 0.0; countdown = 0.0; last_cd_int = 0
	last_best_flag = false; last_daily_bonus = 0; last_gold_bonus = 0; sound_cue = ""; sound_cue_until = 0
	if not stay_silent:
		hud.page = ""; hud.actions.clear(); hud.release()
		sound.countdown_beep(false)
	update_view(0.0)

func start_countdown(secs := 1.65) -> void:
	countdown = secs
	last_cd_int = int(ceilf(secs / 0.55))

func vibrate(ms: int) -> void:
	if haptics and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)

func flash_sound_cue(text: String, ms := 950) -> void:
	sound_cue = text
	sound_cue_until = Time.get_ticks_msec() + ms

func backfill_badges() -> void:
	badges.clear()
	for i in DrEconomy.ACHIEVEMENTS.size():
		if city_sim.dr_save.achievement[i]:
			badges.append("dr_ach_%d" % i)

func check_badges(_on_finish := false) -> void:
	backfill_badges()

func _active_ghost() -> Array:
	if active_slot == 11 and first_time > 0.0:
		return first_ghost
	if active_slot == 6 and best_ghosts.has(6):
		var g_raw = best_ghosts[6]
		return g_raw if g_raw is Array else []
	return []

func save_profile() -> void:
	if practice:
		return
	# 1. Save Dr. Driving compatible JSON (`save.json` format v1.0) atomically
	var dr_json: String = city_sim.dr_save.to_json_string()
	var dr_tmp := DR_SAVE_PATH + ".tmp"
	var dr_bak := DR_SAVE_PATH + ".bak"
	var fp := FileAccess.open(dr_tmp, FileAccess.WRITE)
	if fp != null:
		fp.store_string(dr_json)
		fp.close()
		var gp := ProjectSettings.globalize_path(DR_SAVE_PATH)
		var gt := ProjectSettings.globalize_path(dr_tmp)
		var gb := ProjectSettings.globalize_path(dr_bak)
		if FileAccess.file_exists(DR_SAVE_PATH):
			DirAccess.copy_absolute(gp, gb)
		DirAccess.rename_absolute(gt, gp)

	# 2. Save Doctrate visual/display/audio preferences
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", SAVE_VER)
	for pair in [
		["car_id", city_sim.car_id],
		["paint", paint],
		["rim", rim],
		["stripe", stripe],
		["underglow", underglow],
		["plate_idx", plate_idx],
		["quality", quality],
		["fps_cap", fps_cap],
		["vsync_enabled", vsync_enabled],
		["control_mode", control_mode],
		["tilt_offset", tilt_offset],
		["left_handed", left_handed],
		["control_opacity", control_opacity],
		["shake_scale", shake_scale],
		["reduce_flash", reduce_flash],
		["colorblind", colorblind],
		["show_fps", show_fps],
		["manual_gear", sim.manual_gear],
		["difficulty", sim.difficulty],
		["weather", sim.weather],
		["traffic_density", sim.traffic_density],
		["park_stage", sim.park_stage],
		["free_biome", free_biome],
		["showroom_env", showroom_env],
		["haptics", haptics],
		["master_vol", sound.master_vol],
		["music_vol", sound.music_vol],
		["engine_vol", sound.engine_vol],
		["sfx_vol", sound.sfx_vol],
		["ambience_vol", sound.ambience_vol],
		["ui_vol", sound.ui_vol],
		["muted", sound.muted],
		["best", best],
		["stars", stars_map],
		["best_ghosts", best_ghosts],
		["hints_done", hints_done],
		["daily_done_date", daily_done_date],
	]:
		cfg.set_value("driver", pair[0], pair[1])
	var tmp := PROFILE + ".tmp"
	var bak := PROFILE + ".bak"
	var gcp := ProjectSettings.globalize_path(PROFILE)
	var gct := ProjectSettings.globalize_path(tmp)
	var gcb := ProjectSettings.globalize_path(bak)
	if cfg.save(tmp) == OK:
		if FileAccess.file_exists(PROFILE):
			DirAccess.copy_absolute(gcp, gcb)
		if DirAccess.rename_absolute(gct, gcp) != OK:
			cfg.save(PROFILE)

func load_profile() -> void:
	if OS.get_cmdline_user_args().has("--test"):
		practice = true
		city_sim.dr_save = DrSave.new()
		sync_owned_array()
		return
	# 1. Load Dr. Driving JSON save if present (validate strict parse before skipping .bak!)
	var loaded_dr := false
	for path in [DR_SAVE_PATH, DR_SAVE_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			var txt := FileAccess.get_file_as_string(path)
			if not txt.strip_edges().is_empty():
				var res: Dictionary = DrSave.from_json_strict(txt)
				if bool(res["ok"]):
					city_sim.dr_save = res["save"]
					loaded_dr = true
					break
				push_warning("Corrupt Dr. Driving save at %s (%s); trying backup" % [path, str(res["error"])])
	if not loaded_dr:
		city_sim.dr_save = DrSave.new()

	# 2. Load Doctrate visual/display/audio preferences
	var cfg := ConfigFile.new()
	var loaded_ok := cfg.load(PROFILE) == OK
	if not loaded_ok and FileAccess.file_exists(PROFILE + ".bak"):
		loaded_ok = cfg.load(PROFILE + ".bak") == OK
	if loaded_ok:
		city_sim.car_id = clampi(int(cfg.get_value("driver", "car_id", DrEconomy.best_car_id(city_sim.dr_save))), 0, DrCars.PLAYER_CARS - 1)
		if not DrEconomy.owns_or_rents(city_sim.dr_save, city_sim.car_id):
			city_sim.car_id = DrEconomy.best_car_id(city_sim.dr_save)
		paint = clampi(int(cfg.get_value("driver", "paint", 0)), 0, Vehicle.PALETTE.size() - 1)
		rim = clampi(int(cfg.get_value("driver", "rim", 0)), 0, Vehicle.RIM_PALETTE.size() - 1)
		stripe = bool(cfg.get_value("driver", "stripe", false))
		underglow = clampi(int(cfg.get_value("driver", "underglow", 0)), 0, Vehicle.UNDERGLOW_PALETTE.size() - 1)
		plate_idx = clampi(int(cfg.get_value("driver", "plate_idx", 0)), 0, Vehicle.PLATE_PRESETS.size() - 1)
		quality = clampi(int(cfg.get_value("driver", "quality", quality)), 0, max_quality)
		var loaded_cap := int(cfg.get_value("driver", "fps_cap", fps_cap))
		fps_cap = DeviceTier.clamp_fps_to_allowed(loaded_cap, allowed_fps)
		vsync_enabled = bool(cfg.get_value("driver", "vsync_enabled", true))
		control_mode = 2 if not city_sim.dr_save.accel_disabled else clampi(int(cfg.get_value("driver", "control_mode", 0)), 0, 1)
		tilt_offset = clampf(float(cfg.get_value("driver", "tilt_offset", 0.0)), -4.0, 4.0)
		left_handed = city_sim.dr_save.left_wheel
		control_opacity = clampf(float(cfg.get_value("driver", "control_opacity", 0.92)), 0.55, 1.0)
		shake_scale = clampf(float(cfg.get_value("driver", "shake_scale", 1.0)), 0.0, 1.0)
		reduce_flash = bool(cfg.get_value("driver", "reduce_flash", false))
		colorblind = clampi(int(cfg.get_value("driver", "colorblind", 0)), 0, 3)
		show_fps = bool(cfg.get_value("driver", "show_fps", false))
		sim.manual_gear = bool(cfg.get_value("driver", "manual_gear", false))
		sim.difficulty = clampi(int(cfg.get_value("driver", "difficulty", 1)), 0, 2)
		sim.weather = clampi(int(cfg.get_value("driver", "weather", 0)), 0, 1)
		sim.traffic_density = clampi(int(cfg.get_value("driver", "traffic_density", 1)), 0, 2)
		sim.park_stage = clampi(int(cfg.get_value("driver", "park_stage", 0)), 0, 2)
		free_biome = clampi(int(cfg.get_value("driver", "free_biome", Drive.BIOME_METRO)), 0, Drive.BIOMES.size() - 1)
		showroom_env = clampi(int(cfg.get_value("driver", "showroom_env", 0)), 0, 3)
		haptics = bool(cfg.get_value("driver", "haptics", true))
		sound.master_vol = clampf(float(cfg.get_value("driver", "master_vol", 0.85)), 0.0, 1.0)
		sound.music_vol = clampf(float(cfg.get_value("driver", "music_vol", 0.45)), 0.0, 1.0)
		sound.engine_vol = clampf(float(cfg.get_value("driver", "engine_vol", 0.78)), 0.0, 1.0)
		sound.sfx_vol = clampf(float(cfg.get_value("driver", "sfx_vol", 0.85)), 0.0, 1.0)
		sound.ambience_vol = clampf(float(cfg.get_value("driver", "ambience_vol", 0.72)), 0.0, 1.0)
		sound.ui_vol = clampf(float(cfg.get_value("driver", "ui_vol", 0.85)), 0.0, 1.0)
		sound.muted = bool(cfg.get_value("driver", "muted", false))
		var b_raw = cfg.get_value("driver", "best", {})
		best = b_raw if b_raw is Dictionary else {}
		var s_raw = cfg.get_value("driver", "stars", {})
		stars_map = s_raw if s_raw is Dictionary else {}
		var g_raw = cfg.get_value("driver", "best_ghosts", {})
		best_ghosts = g_raw if g_raw is Dictionary else {}
		var h_raw = cfg.get_value("driver", "hints_done", {})
		hints_done = h_raw if h_raw is Dictionary else {}
		daily_done_date = str(cfg.get_value("driver", "daily_done_date", ""))
	if not loaded_dr and loaded_ok and total_stars() > 0:
		# One-time v4.1.1 -> v4.5.0 upgrade grant so legacy stars carry coins & starter gold!
		var old_st: int = total_stars()
		var grant_g: int = 0
		for k in stars_map:
			if int(stars_map[k]) >= 3:
				grant_g += 1
		city_sim.dr_save.coin = maxi(city_sim.dr_save.coin, old_st * 25)
		DrEconomy.award_offline_gold(city_sim.dr_save, maxi(1, grant_g))
		save_profile()
	sync_owned_array()
	backfill_badges()
	garage_car = city_sim.car_id

func reset_profile() -> void:
	city_sim.dr_save = DrSave.new()
	city_sim.car_id = 0
	garage_car = 0
	paint = 0
	rim = 0
	stripe = false
	underglow = 0
	plate_idx = 0
	sim.vehicle_id = 0
	sim.park_stage = 0
	best.clear()
	stars_map.clear()
	badges.clear()
	best_ghosts.clear()
	hints_done.clear()
	daily_done_date = ""
	sync_career_to_city()
	save_profile()
	rebuild_player_mesh()

func _exit_tree() -> void:
	Vehicle.clear_caches()
	if road and is_instance_valid(road.env_node) and road.env_node.get_parent() == null:
		road.env_node.queue_free()
	if city and is_instance_valid(city.env_node) and city.env_node.get_parent() == null:
		city.env_node.queue_free()

func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		hud.back()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		sound.pause_for_bg(true)
		if hud.page == "":
			hud.open("pause")
		save_profile()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
		sound.pause_for_bg(false)

func _physics_process(dt: float) -> void:
	if hud.page != "":
		return
	if countdown > 0.0:
		countdown = maxf(0.0, countdown - dt)
		var ci := int(ceilf(countdown / 0.55))
		if ci != last_cd_int:
			last_cd_int = ci
			sound.countdown_beep(ci == 0)
		return
	if hitstop_timer > 0.0:
		hitstop_timer = maxf(0.0, hitstop_timer - dt)
		return

	var steer: float = hud.steer
	if control_mode == 2 and OS.has_feature("mobile"):
		var acc := Input.get_accelerometer()
		steer = clampf(-(acc.y - tilt_offset) / 4.2, -1.0, 1.0)
		if absf(steer) < 0.08:
			steer = 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		steer = -1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		steer = 1.0

	var gas: bool = hud.gas or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var brake: bool = hud.brake or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	sound.set_throttle(gas and not brake)

	if absf(steer) > 0.25:
		hints_done["steer"] = true
	if gas:
		hints_done["gas"] = true

	var wheel_override: float = hud.wheel_angle_deg if hud.wheel_held else NAN
	_snapshot_prev_state()
	city_sim.step(dt, steer, gas, brake, false, false, wheel_override)
	if not hud.wheel_held:
		hud.wheel_angle_deg = city_sim.wheel_angle

	if city_sim.hitstop_req > 0.0:
		hitstop_timer = city_sim.hitstop_req
		city_sim.hitstop_req = 0.0

	# Mirror key telemetry onto sim for compatibility
	sim.speed = city_sim.speed
	sim.steering = city_sim.steering
	sim.braking = city_sim.braking
	sim.handbrake = city_sim.handbraking
	sim.on_rumble = city_sim.on_curb
	sim.slip = city_sim.drift_slip
	sim.reverse = (city_sim.gear_mode == CitySim.GEAR_R)
	sim.gear = city_sim.gear
	sim.headlights = city_sim.headlights
	sim.signal_dir = city_sim.signal_dir
	sim.fuel = city_sim.fuel
	sim.comfort = city_sim.comfort
	sim.cargo_hp = city_sim.cargo_hp
	sim.nitro = city_sim.nitro
	sim.nitro_active = city_sim.nitro_active
	sim.body_hp = city_sim.body_hp
	sim.engine_hp = city_sim.engine_hp
	sim.tire_hp = city_sim.tire_hp
	sim.condition = city_sim.condition
	sim.impact = city_sim.impact
	sim.shake = city_sim.shake
	sim.elapsed = city_sim.elapsed
	sim.max_speed_kmh = city_sim.max_speed_kmh
	sim.collisions = city_sim.collisions
	sim.near_misses = city_sim.near_misses
	sim.police_gap = city_sim.police_gap
	sim.red_violations = city_sim.red_violations
	sim.started = city_sim.started
	credits = city_sim.dr_save.coin

	# Countdown transition beep from DrSession
	if _last_phase == DrSession.Phase.STARTING and city_sim.phase == DrSession.Phase.PLAYING:
		sound.countdown_beep(true)
	_last_phase = city_sim.phase

	while city_sim.events.size() > 0:
		var cev: Dictionary = city_sim.events.pop_front()
		sound.handle_event(cev)
		match str(cev.get("type", "")):
			"crash":
				fx.burst_sparks(Vector3(city_sim.wx, 0.55, city_sim.wz), float(cev.get("strength", 0.7)))
				vibrate(85); flash_sound_cue("ACCIDENT!", 900); apply_player_style()
			"perfect_turn":
				hud.popup("PERFECT TURN!  +1 COIN", Hud.LIME)
				vibrate(28)
			"good_turn":
				var r_lbl: String = "GOOD TURN!" if city_sim.turn_rating_last == 1 else "NICE TURN"
				hud.popup(r_lbl, Hud.CYAN)
			"submission":
				hud.popup(str(cev.get("msg", "+1 COIN!")), Hud.AMBER)
				vibrate(22)
			"drift_bank":
				hud.popup("DRIFT  %d M!" % int(cev.get("meters", 10)), Hud.CYAN)
			"warn":
				hud.tell(str(cev.get("msg", "")))
			"park_beep":
				if bool(cev.get("aligned", false)):
					flash_sound_cue("CHANGE GEAR TO P!", 450)
				else:
					flash_sound_cue("BAY BEEP", 280)
			"horn":
				flash_sound_cue("HONK!", 650); vibrate(20)
			"shift":
				vibrate(18)
			"brake_fail":
				flash_sound_cue("BRAKES FAILED!", 650)

	# Capture finish & delay result modal like Dr. Driving (2.5s success, 1.5s ending)
	if not city_sim.result.is_empty() and not _result_opened:
		_result_opened = true
		var fwd_v := Vector2(sin(city_sim.yaw), -cos(city_sim.yaw))
		var right_v := Vector2(-fwd_v.y, fwd_v.x)
		success_cam_pos = Vector3(
			city_sim.wx + city_sim.dr_world.player.v.x * 0.9 + right_v.x * 16.0,
			4.0,
			city_sim.wz + city_sim.dr_world.player.v.y * 0.9 + right_v.y * 16.0
		)
		sim.result = city_sim.result
		sim.won = city_sim.won
		sim.stars = city_sim.stars
		sim.reward = city_sim.reward
		sim.bonus_credits = city_sim.bonus_credits
		sim.star_notes = city_sim.star_notes.duplicate()
		sim.new_badges = city_sim.new_badges.duplicate()
		var sr: Dictionary = city_sim.dr_session.result.get("success", {})
		result_last_record = int(sr.get("previous_record", 0))
		result_record = int(sr.get("record", 0))
		result_reward = int(sr.get("reward_coins", city_sim.reward))
		result_new_record = bool(sr.get("new_record", false))
		backfill_badges()
		credits = city_sim.dr_save.coin

		if active_slot == 11:
			# Do NOT pay fake +1 G on Run 1 handoff before P2 drives!
			city_sim.dr_save.gold = snap_gold
			if first_time == 0.0:
				first_time = city_sim.elapsed
				first_collisions = city_sim.collisions
				first_ghost = city_sim.ghost_samples.duplicate()
				_pending_result_page = "handoff"
			else:
				var diff_d: float = first_time - city_sim.elapsed
				var tie_d: bool = absf(diff_d) < 0.05 and first_collisions == city_sim.collisions
				if not tie_d:
					var run_d: Dictionary = city_sim.dr_world.run_stats()
					var mp_r: Dictionary = DrEconomy.finish_multiplayer(city_sim.dr_save, run_d, DrEconomy.Outcome.SUCCESS, city_sim.dr_save.rating, false)
					last_gold_bonus = 1 if bool(mp_r["gold_bonus"]) else 0
					for aid in mp_r["unlocked"]:
						sim.new_badges.append("dr_ach_%d" % int(aid))
				backfill_badges()
				credits = city_sim.dr_save.coin
				save_profile()
				_pending_result_page = "duel_result"
		else:
			last_daily_bonus = 0
			last_gold_bonus = 0
			last_best_flag = result_new_record
			if sim.won and active_slot == daily_mode() and not is_daily_complete():
				daily_done_date = today_key()
				last_daily_bonus = 120
				city_sim.dr_save.coin += last_daily_bonus
				DrEconomy.award_offline_gold(city_sim.dr_save, 2)
				last_gold_bonus += 2
				credits = city_sim.dr_save.coin
			if sim.won:
				var prev_best_c: float = float(best.get(active_slot, INF))
				if sim.elapsed < prev_best_c:
					best[active_slot] = sim.elapsed
					if active_slot == 6 and city_sim.ghost_samples.size() > 2:
						best_ghosts[6] = city_sim.ghost_samples.duplicate()
				var prev_st_c: int = int(stars_map.get(active_slot, 0))
				if sim.stars >= 3:
					var g_3s: int = 2 if prev_st_c < 3 else 1
					DrEconomy.award_offline_gold(city_sim.dr_save, g_3s)
					last_gold_bonus += g_3s
				if sim.stars > prev_st_c:
					stars_map[active_slot] = sim.stars
			save_profile()
			_pending_result_page = "result"

	if _result_opened and not _pending_result_page.is_empty() and city_sim.dr_session.can_continue():
		var pg := _pending_result_page
		_pending_result_page = ""
		hud.open(pg)

func _process(dt: float) -> void:
	time_sec += dt
	if dt > 0.0001:
		var smooth_a := 1.0 - exp(-dt * 5.0)
		fps_smooth = lerpf(fps_smooth, 1.0 / dt, smooth_a)
		frame_ms_smooth = lerpf(frame_ms_smooth, dt * 1000.0, smooth_a)
	cam_flash = maxf(0.0, cam_flash - dt * 3.8)
	if hud.page == "" and countdown <= 0.0 and hitstop_timer <= 0.0:
		visual_yaw = lerp_angle(visual_yaw, city_sim.yaw, 1.0 - exp(-dt * 12.0))
		visual_roll = lerpf(visual_roll, city_sim.body_roll, 1.0 - exp(-dt * 11.0))
		visual_pitch = lerpf(visual_pitch, city_sim.body_pitch, 1.0 - exp(-dt * 10.0))
		cam_x_lag = lerpf(cam_x_lag, city_sim.steering * 0.45, 1.0 - exp(-dt * 4.5))
		# Lightweight runtime governor for unknown mobile chipsets (drops scale smoothly if <17 FPS sustained)
		if OS.has_feature("mobile") and not _gov_applied and dt < 0.25:
			_gov_timer += dt
			_gov_frames += 1
			if _gov_timer >= 10.0:
				var avg_fps := float(_gov_frames) / _gov_timer
				_gov_timer = 0.0
				_gov_frames = 0
				if avg_fps < 17.0 and get_viewport().scaling_3d_scale > 0.54:
					_auto_scale_drop += 0.08
					_gov_applied = true
					set_quality(quality)
					hud.tell("AUTO-TUNED RESOLUTION FOR SMOOTH FPS")

	var target_rain := 1.0 if ((hud.page == "garage" and showroom_env == 3) or (hud.page != "garage" and city_sim.weather == 1)) else 0.0
	rain_amt = lerpf(rain_amt, target_rain, 1.0 - exp(-dt * 4.0))
	if player and is_instance_valid(player) and not player.is_ghost:
		player.set_rain(rain_amt)

	var audio_paused := hud.page != "" or countdown > 0.0 or city_sim.dr_save.sound_disabled
	var blink_on := sin(time_sec * 8.5) > 0.0
	var spec := city_sim.vspec()
	if sound.music_muted != city_sim.dr_save.music_disabled or sound.sfx_muted != city_sim.dr_save.sound_disabled:
		sound.music_muted = city_sim.dr_save.music_disabled
		sound.sfx_muted = city_sim.dr_save.sound_disabled
		sound.apply_volumes()
	sound.update(
		city_sim.rpm(),
		absf(city_sim.speed),
		city_sim.drift_slip,
		city_sim.braking and absf(city_sim.speed) > 9.0,
		city_sim.on_curb,
		rain_amt if hud.page == "" else 0.0,
		float(spec.pitch) * 0.6 + 0.4,
		city_sim.police_gap,
		city_sim.mode == CitySim.M_PURSUIT and not audio_paused and city_sim.phase == DrSession.Phase.PLAYING,
		city_sim.signal_dir if not city_sim.emergency else 1,
		blink_on,
		audio_paused,
		dt
	)

	if hud.page == "" or hud.page in ["title", "garage"]:
		update_view(dt if hud.page == "" and countdown <= 0.0 and hitstop_timer <= 0.0 else 0.0)
	if in_city and hud.page != "":
		city.turn_arrow.visible = false
	if hud.page == "":
		var fx_pos := Vector3(city_sim.wx, 0.0, city_sim.wz)
		if countdown <= 0.0 and hitstop_timer <= 0.0:
			fx.emit_driving(fx_pos, city_sim.yaw, city_sim.speed, city_sim.drift_slip, city_sim.braking, false, city_sim.body_hp, rain_amt, dt, city_sim.biome)
		fx.step(dt)
	elif hud.page == "garage":
		if rain_amt > 0.1:
			fx.emit_driving(Vector3.ZERO, 0.0, 0.0, 0.0, false, false, 100, rain_amt, dt, Drive.BIOME_NIGHT)
		fx.step(dt)
	hud.queue_redraw()

func update_view(dt: float) -> void:
	frame += 1
	if hud.page == "garage":
		var cid_g: int = garage_car
		var is_trk_g: bool = (cid_g == DrCars.TRUCK_CAR or cid_g == DrCars.BUS_CAR)
		var b_g: int = [Drive.BIOME_COAST, Drive.BIOME_METRO, Drive.BIOME_NIGHT, Drive.BIOME_NIGHT][clampi(showroom_env, 0, 3)]
		var g_pos := Vector3(4.8, 0.0, -28.0)
		var prev_bm := city_sim.biome
		city_sim.biome = b_g
		city.update_city(city_sim, g_pos.x, g_pos.z, 0.0, rain_amt, time_sec)
		city_sim.biome = prev_bm
		city.turn_arrow.visible = false
		city.checkpoint_gate.visible = false
		city.park_decal.visible = false
		city.road_mat.set_shader_parameter("underglow_col", Vehicle.UNDERGLOW_PALETTE[clampi(underglow, 0, 4)])
		city.road_mat.set_shader_parameter("underglow_on", 1.0 if underglow > 0 else 0.0)
		city.road_mat.set_shader_parameter("headlights_on", 1.0 if showroom_env >= 2 else 0.0)
		player.visible = true
		player.position = g_pos
		player.rotation.y = 0.0
		player.animate(0.0, 0.0, false, false, showroom_env >= 2, 0, 1.0, 0.0, 0.0, sin(time_sec * 18.0) if cid_g == 7 else 0.0)
		patrol.visible = false
		ghost_car.visible = false
		var dist_g: float = 10.6 if is_trk_g else 6.8
		camera.position = g_pos + Vector3(sin(orbit_angle) * dist_g, 2.9 if is_trk_g else 1.72, cos(orbit_angle) * dist_g)
		camera.look_at(g_pos + Vector3(0, 0.90 if is_trk_g else 0.56, 0.0), Vector3.UP)
		camera.fov = 44.0
		return

	var c_interp := hud.page == "" and has_prev_tick and countdown <= 0.0 and hitstop_timer <= 0.0 and is_physics_processing() and DisplayServer.get_name() != "headless" and Vector2(city_sim.wx - prev_c_wx, city_sim.wz - prev_c_wz).length() < 18.0
	var ca := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0) if c_interp else 1.0
	var wx_v := lerpf(prev_c_wx, city_sim.wx, ca) if c_interp else city_sim.wx
	var wz_v := lerpf(prev_c_wz, city_sim.wz, ca) if c_interp else city_sim.wz
	var y_v := lerp_angle(prev_c_yaw, city_sim.yaw, ca) if c_interp else city_sim.yaw
	var c_spec := city_sim.vspec()
	var c_truck := bool(c_spec.truck)
	var c_pos := Vector3(wx_v, 0.0, wz_v)
	var c_blink := 1.0 if sin(time_sec * 8.5) > 0.0 else -1.0
	var bcfg: Dictionary = Drive.BIOMES[clampi(city_sim.biome, 0, Drive.BIOMES.size() - 1)]

	city.update_city(city_sim, wx_v, wz_v, y_v, rain_amt, time_sec)
	var ug_col_c: Color = Vehicle.UNDERGLOW_PALETTE[clampi(underglow, 0, Vehicle.UNDERGLOW_PALETTE.size() - 1)]
	var ug_on_c := underglow > 0 and (hud.page == "title" or city_sim.headlights or city_sim.biome == Drive.BIOME_NIGHT or rain_amt > 0.2)
	city.road_mat.set_shader_parameter("underglow_col", ug_col_c)
	city.road_mat.set_shader_parameter("underglow_on", 1.0 if ug_on_c else 0.0)

	var sig_render: int = 2 if city_sim.emergency else city_sim.signal_dir
	player.visible = (cam_mode != 1) or hud.page == "title" or _result_opened
	player.position = c_pos
	player.rotation.y = -y_v
	player.animate(city_sim.speed * dt, city_sim.steering * 0.48, city_sim.braking, city_sim.gear_mode == CitySim.GEAR_R, city_sim.headlights, sig_render, c_blink, visual_roll, visual_pitch, sin(time_sec * 18.0) if bool(c_spec.patrol) else 0.0)

	patrol.visible = hud.page == "" and city_sim.mode == CitySim.M_PURSUIT and city_sim.police_gap < 135.0
	if patrol.visible:
		var pb := sin(time_sec * 18.0)
		var ppos_v := prev_c_police_pos.lerp(city_sim.police_pos, ca) if (c_interp and prev_c_police_pos.distance_to(city_sim.police_pos) < 16.0) else city_sim.police_pos
		var pyaw_v := lerp_angle(prev_c_police_yaw, city_sim.police_yaw, ca) if c_interp else city_sim.police_yaw
		patrol.position = Vector3(ppos_v.x, 0.0, ppos_v.y)
		patrol.rotation.y = -pyaw_v
		patrol.set_beacon(pb)
		patrol.animate(city_sim.speed * dt if city_sim.started else 0.0, 0.0, false, false, true, 0, c_blink, 0.0, 0.0, pb)

	# Opponent / Ghost car (Dr. Driving ghost: faint translucent car that never collides)
	var g_samples := _active_ghost()
	ghost_car.visible = hud.page == "" and not g_samples.is_empty() and city_sim.started
	if ghost_car.visible:
		var gs := city_sim._sample_ghost(g_samples, city_sim.elapsed)
		if not gs.is_empty():
			ghost_car.position = Vector3(float(gs["cx"]), 0.0, float(gs["cy"]))
			ghost_car.rotation.y = -deg_to_rad(float(gs["angle"]))

	_sync_city_traffic_meshes(dt, bcfg, c_interp, ca, wx_v, wz_v, c_blink)

	if hud.page == "title":
		var ang := 0.58 + sin(time_sec * 0.24) * 0.32
		var dist := 9.2 if c_truck else 7.2
		camera.position = c_pos + Vector3(sin(ang) * dist, 2.55 if c_truck else 1.88, cos(ang) * dist).rotated(Vector3.UP, -y_v)
		camera.look_at(c_pos + Vector3(0, 1.15 if c_truck else 0.62, 0.0), Vector3.UP)
		camera.fov = 48.0
		return

	# Dr. Driving camera rigs (ending orbit, success roadside, driver's seat, near/far chase w/ lagged angle)
	if _result_opened and city_sim.phase == DrSession.Phase.ENDING:
		var t_end: float = city_sim.mode_time
		var f4: float = minf(t_end + 15.0, 20.0)
		var ep := Vector3(c_pos.x - cos(0.3 * t_end) * f4, 0.2 * f4 + 1.2, c_pos.z + f4 * sin(0.3 * t_end))
		camera.position = ep
		camera.look_at(c_pos + Vector3(0, 1.0, 0), Vector3.UP)
		camera.fov = 26.0
		return
	if _result_opened and city_sim.phase == DrSession.Phase.SUCCESS:
		if city_sim.parking_active:
			var t_suc: float = city_sim.mode_time
			var f4_s: float = minf(t_suc + 15.0, 20.0)
			camera.position = Vector3(c_pos.x - cos(0.3 * t_suc) * f4_s, 0.2 * f4_s + 1.2, c_pos.z + f4_s * sin(0.3 * t_suc))
		else:
			camera.position = success_cam_pos
		camera.look_at(c_pos + Vector3(0, 1.0, 0), Vector3.UP)
		camera.fov = 28.0
		return

	var c_shk := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * city_sim.shake * shake_scale * 0.22 if (city_sim.shake > 0.005 and shake_scale > 0.0) else Vector3.ZERO
	if cam_mode == 1:
		# Exact Dr. Driving driver's-seat camera (eye, eye_height, LHD/RHD offset, inertia lean)
		var eye_d: Dictionary = city_sim.eye_pos_and_target(city_sim.dr_save.right_driver)
		camera.position = (eye_d["pos"] as Vector3) + c_shk
		camera.look_at(eye_d["target"] as Vector3, eye_d["up"] as Vector3)
		camera.fov = 48.0 + absf(city_sim.speed) * 0.08
	else:
		# Exact Dr. Driving lagged chase camera (AngleHistory.last_angle(0.09))
		var lag_a := deg_to_rad(city_sim.chase_angle_deg(0.09))
		var dist_c: float = 32.0 if cam_mode == 2 else (21.5 if c_truck else 18.0)
		var h_c: float = 9.2 if cam_mode == 2 else (5.6 if c_truck else 4.4)
		var cam_p := Vector3(c_pos.x - dist_c * sin(lag_a), h_c, c_pos.z + dist_c * cos(lag_a))
		camera.position = cam_p + c_shk
		camera.look_at(Vector3(c_pos.x, 1.0, c_pos.z), Vector3.UP)
		camera.fov = (26.0 if cam_mode == 2 else 30.0) + absf(city_sim.speed) * 0.12

	# Live rear-view mirror camera — skip SubViewport render completely when all mirrors are hidden!
	var in_rev_m: bool = (city_sim.gear_mode == CitySim.GEAR_R)
	var sess_m := city_sim.dr_session
	var need_mirror: bool = (cam_mode != 1) or in_rev_m or (sess_m != null and (sess_m.mirror_back or sess_m.mirror_left or sess_m.mirror_right))
	if not need_mirror:
		mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var dr_p := city_sim.dr_world.player
	var info_p: Dictionary = DrCars.car(dr_p.kind)
	var eh_m: float = float(info_p["eye_height"])
	if cam_mode == 1:
		rear.position = Vector3(dr_p.x * -1.5 + dr_p.cx * 2.5, eh_m, dr_p.y * -1.5 + dr_p.cy * 2.5)
		rear.look_at(Vector3(dr_p.cx * -1.5 + dr_p.x * 2.5, eh_m, dr_p.cy * -1.5 + dr_p.y * 2.5), Vector3.UP)
	else:
		var back_d := Vector2(dr_p.x - dr_p.cx, dr_p.y - dr_p.cy).normalized()
		var rh := maxf(eh_m + 0.55, 1.95)
		rear.position = Vector3(dr_p.cx + back_d.x * 3.0, rh, dr_p.cy + back_d.y * 3.0)
		rear.look_at(Vector3(dr_p.cx + back_d.x * 28.0, rh - 0.15, dr_p.cy + back_d.y * 28.0), Vector3.UP)
	var ms_c := maxi(1, _mirror_skip)
	if frame % ms_c == 0 or dt == 0.0:
		mirror.render_target_update_mode = SubViewport.UPDATE_ONCE
