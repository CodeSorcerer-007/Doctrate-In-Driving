extends Node3D

const Drive = preload("res://game/drive.gd")
const Coast = preload("res://game/coast.gd")
const Vehicle = preload("res://game/vehicle.gd")
const Hud = preload("res://game/hud.gd")
const Fx = preload("res://game/fx.gd")
const Motor = preload("res://game/motor.gd")

const PROFILE := "user://driver.cfg"
const SAVE_VER := 3

var road := Coast.new()
var sim := Drive.new()
var fx := Fx.new()
var sound := Motor.new()
var camera := Camera3D.new()
var mirror := SubViewport.new()
var rear := Camera3D.new()
var hud := Hud.new()

var player: Vehicle
var patrol: Vehicle
var ghost_car: Vehicle
var cars := []
var car_kinds := []
var cross_cars := []
var cone_nodes := []
var cones_root := Node3D.new()

# View & settings
var cam_mode := 0 # 0 Chase, 1 Cockpit, 2 Hood
var cockpit := false
var quality := 0 if OS.has_feature("mobile") else 2
var control_mode := 0 # 0 Wheel, 1 Buttons, 2 Tilt
var tilt_offset := 0.0
var left_handed := false
var control_opacity := 0.92
var shake_scale := 1.0
var reduce_flash := false
var show_fps := false
var haptics := true
var free_biome := Drive.BIOME_COAST
var showroom_env := 0 # 0 Sunset, 1 Day, 2 Night, 3 Rain
var far := 220.0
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
var countdown := 0.0
var last_cd_int := 0
var last_best_flag := false
var last_daily_bonus := 0

# Career profile
var practice := false
var credits := 150
var owned := [0]
var paint := 0
var rim := 0
var stripe := false
var underglow := 0
var plate_idx := 0
var best := {}
var stars_map := {}
var badges := []
var best_ghosts := {}
var first_ghost := []
var hints_done := {}
var daily_done_date := ""

# Duel state
var first_time := 0.0
var first_collisions := 0

# Perf stats
var fps_smooth := 60.0
var frame_ms_smooth := 16.6
var _cone_mesh: CylinderMesh
var _cone_stripe_mesh: CylinderMesh
var _cone_mat: StandardMaterial3D
var _cone_white_mat: StandardMaterial3D

func _ready() -> void:
	load_profile()
	add_child(sound)
	sound.apply_volumes()
	add_child(road)
	road.create()
	add_child(fx)
	add_child(cones_root)

	_cone_mesh = CylinderMesh.new()
	_cone_mesh.top_radius = 0.08
	_cone_mesh.bottom_radius = 0.24
	_cone_mesh.height = 0.68
	_cone_mesh.radial_segments = 8
	_cone_stripe_mesh = CylinderMesh.new()
	_cone_stripe_mesh.top_radius = 0.13
	_cone_stripe_mesh.bottom_radius = 0.17
	_cone_stripe_mesh.height = 0.14
	_cone_stripe_mesh.radial_segments = 8
	_cone_mat = StandardMaterial3D.new()
	_cone_mat.albedo_color = Color("f97316")
	_cone_mat.roughness = 0.45
	_cone_white_mat = StandardMaterial3D.new()
	_cone_white_mat.albedo_color = Color("f8fafc")
	_cone_white_mat.emission_enabled = true
	_cone_white_mat.emission = Color("e2e8f0")
	_cone_white_mat.emission_energy_multiplier = 0.45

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

	ghost_car = Vehicle.new()
	add_child(ghost_car)
	ghost_car.make(Vehicle.PALETTE[2], "coupe", false, false, 0, false, true)
	ghost_car.visible = false

	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(hud)
	hud.setup(self)

	begin(Drive.HIGHWAY, false, true)
	hud.open("title")

func set_quality(value: int) -> void:
	quality = clampi(value, 0, 2)
	get_viewport().scaling_3d_scale = [0.80, 0.90, 1.0][quality]
	get_viewport().msaa_3d = Viewport.MSAA_2X if quality == 2 else Viewport.MSAA_DISABLED
	Engine.max_fps = [40, 45, 60][quality]
	far = [175.0, 215.0, 275.0][quality]
	camera.far = 520.0
	mirror.size = [Vector2i(640, 112), Vector2i(896, 144), Vector2i(1280, 192)][quality]

func set_cam_mode(mode_id: int) -> void:
	cam_mode = posmod(mode_id, 3)
	cockpit = cam_mode == 1

func total_stars() -> int:
	var sum := 0
	for k in stars_map:
		sum += int(stars_map[k])
	return sum

func today_key() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [int(d.year), int(d.month), int(d.day)]

func daily_mode() -> int:
	var d := Time.get_date_dict_from_system()
	var seed_val := int(d.year) * 372 + int(d.month) * 31 + int(d.day)
	return seed_val % Drive.FREE

func is_daily_complete() -> bool:
	return daily_done_date == today_key()

func current_plate_text() -> String:
	return Vehicle.PLATE_PRESETS[clampi(plate_idx, 0, Vehicle.PLATE_PRESETS.size() - 1)]

func apply_showroom_env() -> void:
	var target_biome: int = sim.biome
	if hud.page == "garage":
		target_biome = [Drive.BIOME_COAST, Drive.BIOME_METRO, Drive.BIOME_NIGHT, Drive.BIOME_NIGHT][clampi(showroom_env, 0, 3)]
	var bcfg: Dictionary = Drive.BIOMES[clampi(target_biome, 0, Drive.BIOMES.size() - 1)]
	road.build_biome(target_biome)
	if player and is_instance_valid(player):
		player.apply_biome(bcfg, 1.0 if (hud.page == "garage" and showroom_env == 3) else rain_amt)

func _rebuild_traffic_meshes() -> void:
	for c in cars:
		if is_instance_valid(c):
			c.queue_free()
	cars.clear()
	car_kinds.clear()
	var bcfg: Dictionary = Drive.BIOMES[clampi(sim.biome, 0, Drive.BIOMES.size() - 1)]
	var t_palette := [
		Color("d6dbe2"), Color("c83e2b"), Color("1e3a5f"), Color("e2b714"),
		Color("3b444e"), Color("2f6f4e"), Color("6d3b96"), Color("ea7628"),
	]
	for i in sim.traffic.size():
		var t: Dictionary = sim.traffic[i]
		var k: String = str(t.kind)
		var col: Color = Color("f4c41c") if k == "taxi" else t_palette[int(t.color_idx) % t_palette.size()]
		var car := Vehicle.new()
		add_child(car)
		car.make(col, k, false, false, 0, false)
		car.apply_biome(bcfg, rain_amt)
		cars.append(car)
		car_kinds.append(k)

func _rebuild_cross_meshes() -> void:
	for c in cross_cars:
		if is_instance_valid(c):
			c.queue_free()
	cross_cars.clear()
	var bcfg: Dictionary = Drive.BIOMES[clampi(sim.biome, 0, Drive.BIOMES.size() - 1)]
	var cols := [Color("cbd5e1"), Color("f59e0b"), Color("ef4444"), Color("3b82f6"), Color("10b981"), Color("94a3b8")]
	for i in sim.cross_traffic.size():
		var car := Vehicle.new()
		add_child(car)
		car.make(cols[i % cols.size()], "taxi" if i % 3 == 1 else "sedan", false, false, 0, false)
		car.apply_biome(bcfg, rain_amt)
		cross_cars.append(car)

func _rebuild_cone_meshes() -> void:
	for n in cone_nodes:
		if is_instance_valid(n):
			n.queue_free()
	cone_nodes.clear()
	for i in sim.cones.size():
		var holder := Node3D.new()
		var body := MeshInstance3D.new()
		body.mesh = _cone_mesh
		body.material_override = _cone_mat
		body.position = Vector3(0.0, 0.34, 0.0)
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var stripe_n := MeshInstance3D.new()
		stripe_n.mesh = _cone_stripe_mesh
		stripe_n.material_override = _cone_white_mat
		stripe_n.position = Vector3(0.0, 0.42, 0.0)
		stripe_n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(body)
		holder.add_child(stripe_n)
		cones_root.add_child(holder)
		cone_nodes.append(holder)

func rebuild_player_mesh() -> void:
	if player and is_instance_valid(player):
		player.queue_free()
	var spec := sim.vspec()
	player = Vehicle.new()
	add_child(player)
	var col: Color = Vehicle.PALETTE[clampi(paint, 0, Vehicle.PALETTE.size() - 1)]
	var p_text := current_plate_text()
	player.make(col, str(spec.id), bool(spec.patrol), true, rim, stripe, false, underglow, p_text)
	var active_b: int = sim.biome
	if hud.page == "garage":
		active_b = [Drive.BIOME_COAST, Drive.BIOME_METRO, Drive.BIOME_NIGHT, Drive.BIOME_NIGHT][clampi(showroom_env, 0, 3)]
	var bcfg: Dictionary = Drive.BIOMES[clampi(active_b, 0, Drive.BIOMES.size() - 1)]
	player.apply_biome(bcfg, 1.0 if (hud.page == "garage" and showroom_env == 3) else rain_amt)
	player.apply_style(col, rim, stripe, 1.0 - float(sim.body_hp) * 0.01, underglow, p_text)

func apply_player_style() -> void:
	if player and is_instance_valid(player):
		player.apply_style(
			Vehicle.PALETTE[clampi(paint, 0, Vehicle.PALETTE.size() - 1)],
			rim,
			stripe,
			1.0 - float(sim.body_hp) * 0.01,
			underglow,
			current_plate_text()
		)

func begin(mode: int, second := false, stay_silent := false, override_biome := -1, park_stage := -1) -> void:
	if not second:
		first_time = 0.0
		first_collisions = 0
		first_ghost.clear()
	var b_override := override_biome if override_biome >= 0 else (free_biome if mode == Drive.FREE else -1)
	var p_stage := park_stage if park_stage >= 0 else sim.park_stage
	sim.start(mode, b_override, p_stage)
	rain_amt = 1.0 if sim.weather == 1 else 0.0
	road.build_biome(sim.biome)
	road.setup_route_markers(sim.mode, sim.goal_distance(), sim.biome, sim.park_target_x())
	patrol.apply_biome(Drive.BIOMES[clampi(sim.biome, 0, Drive.BIOMES.size() - 1)], rain_amt)
	rebuild_player_mesh()
	_rebuild_traffic_meshes()
	_rebuild_cross_meshes()
	_rebuild_cone_meshes()
	fx.reset()

	visual_yaw = 0.0
	visual_roll = 0.0
	visual_pitch = 0.0
	cam_x_lag = 0.0
	hitstop_timer = 0.0
	cam_flash = 0.0
	countdown = 0.0
	last_cd_int = 0
	last_best_flag = false
	last_daily_bonus = 0
	if not stay_silent:
		hud.page = ""
		hud.actions.clear()
		hud.release()
	update_view(0.0)

func start_countdown(secs := 1.65) -> void:
	countdown = secs
	last_cd_int = int(ceilf(secs / 0.55))

func vibrate(ms: int) -> void:
	if haptics and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)

func check_badges(on_finish := false) -> void:
	var unlock_ids := []
	if on_finish and sim.won and sim.mode < Drive.FREE:
		unlock_ids.append("first_win")
		if sim.collisions == 0:
			unlock_ids.append("clean_run")
		if sim.stars >= 3:
			unlock_ids.append("three_star")
		if sim.weather == 1:
			unlock_ids.append("rain_pro")
		if sim.mode == Drive.PARK and sim.stars >= 3:
			unlock_ids.append("park_pro")
		if sim.mode == Drive.CITY and sim.red_violations == 0:
			unlock_ids.append("city_law")
		if sim.mode == Drive.TAXI and sim.comfort >= 85.0:
			unlock_ids.append("taxi_vip")
		if sim.mode == Drive.PURSUIT:
			unlock_ids.append("escape")
	if sim.draft_count >= 1:
		unlock_ids.append("draft_ace")
	if sim.traps_hit >= 1:
		unlock_ids.append("speed_trap")
	if sim.near_misses >= 3:
		unlock_ids.append("near_5")
	if owned.size() >= 3:
		unlock_ids.append("collector")

	for bid in unlock_ids:
		if not badges.has(bid):
			badges.append(bid)
			sim.new_badges.append(bid)
			sound.handle_event({"type": "badge"})
			var bname := str(bid).to_upper()
			for bd in Drive.BADGES:
				if str(bd.id) == bid:
					bname = str(bd.name).to_upper()
					break
			hud.popup("BADGE: " + bname, Hud.AMBER)

func _active_ghost() -> Array:
	if sim.mode == Drive.DUEL and first_time > 0.0:
		return first_ghost
	if sim.mode == Drive.CLOCK and best_ghosts.has(Drive.CLOCK):
		var g_raw = best_ghosts[Drive.CLOCK]
		return g_raw if g_raw is Array else []
	return []

func _sample_ghost(samples: Array, t: float) -> Dictionary:
	if samples.is_empty():
		return {}
	if t <= float(samples[0].t):
		return samples[0]
	var last: Dictionary = samples[samples.size() - 1]
	if t >= float(last.t):
		return last
	var lo := 0
	var hi := samples.size() - 1
	while lo < hi - 1:
		var mid := int((lo + hi) * 0.5)
		if float(samples[mid].t) <= t:
			lo = mid
		else:
			hi = mid
	var a: Dictionary = samples[lo]
	var b: Dictionary = samples[hi]
	var span := maxf(0.001, float(b.t) - float(a.t))
	var f := clampf((t - float(a.t)) / span, 0.0, 1.0)
	return {
		"s": lerpf(float(a.s), float(b.s), f),
		"x": lerpf(float(a.x), float(b.x), f),
		"yaw": lerpf(float(a.yaw), float(b.yaw), f),
	}

func save_profile() -> void:
	if practice:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", SAVE_VER)
	for pair in [
		["credits", credits],
		["owned", owned],
		["vehicle_id", sim.vehicle_id],
		["paint", paint],
		["rim", rim],
		["stripe", stripe],
		["underglow", underglow],
		["plate_idx", plate_idx],
		["upgrade", sim.upgrade],
		["brake_lv", sim.brake_lv],
		["grip_lv", sim.grip_lv],
		["eco_lv", sim.eco_lv],
		["body_hp", sim.body_hp],
		["engine_hp", sim.engine_hp],
		["tire_hp", sim.tire_hp],
		["condition", sim.condition],
		["quality", quality],
		["control_mode", control_mode],
		["tilt_offset", tilt_offset],
		["left_handed", left_handed],
		["control_opacity", control_opacity],
		["shake_scale", shake_scale],
		["reduce_flash", reduce_flash],
		["show_fps", show_fps],
		["manual_gear", sim.manual_gear],
		["difficulty", sim.difficulty],
		["weather", sim.weather],
		["traffic_density", sim.traffic_density],
		["free_biome", free_biome],
		["showroom_env", showroom_env],
		["haptics", haptics],
		["master_vol", sound.master_vol],
		["music_vol", sound.music_vol],
		["engine_vol", sound.engine_vol],
		["sfx_vol", sound.sfx_vol],
		["best", best],
		["stars", stars_map],
		["badges", badges],
		["best_ghosts", best_ghosts],
		["hints_done", hints_done],
		["daily_done_date", daily_done_date],
	]:
		cfg.set_value("driver", pair[0], pair[1])
	var tmp := PROFILE + ".tmp"
	if cfg.save(tmp) == OK:
		var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(PROFILE))
		if err != OK:
			cfg.save(PROFILE)

func load_profile() -> void:
	if OS.get_cmdline_user_args().has("--test"):
		practice = true
		return
	var cfg := ConfigFile.new()
	if cfg.load(PROFILE) == OK:
		credits = maxi(0, int(cfg.get_value("driver", "credits", 150)))
		var loaded_owned = cfg.get_value("driver", "owned", [0])
		owned = loaded_owned if (loaded_owned is Array and loaded_owned.size() > 0) else [0]
		sim.vehicle_id = clampi(int(cfg.get_value("driver", "vehicle_id", 0)), 0, Drive.VEHICLES.size() - 1)
		if not owned.has(sim.vehicle_id):
			sim.vehicle_id = 0
		paint = clampi(int(cfg.get_value("driver", "paint", 0)), 0, Vehicle.PALETTE.size() - 1)
		rim = clampi(int(cfg.get_value("driver", "rim", 0)), 0, Vehicle.RIM_PALETTE.size() - 1)
		stripe = bool(cfg.get_value("driver", "stripe", false))
		underglow = clampi(int(cfg.get_value("driver", "underglow", 0)), 0, Vehicle.UNDERGLOW_PALETTE.size() - 1)
		plate_idx = clampi(int(cfg.get_value("driver", "plate_idx", 0)), 0, Vehicle.PLATE_PRESETS.size() - 1)
		sim.upgrade = clampi(int(cfg.get_value("driver", "upgrade", 0)), 0, 3)
		sim.brake_lv = clampi(int(cfg.get_value("driver", "brake_lv", 0)), 0, 3)
		sim.grip_lv = clampi(int(cfg.get_value("driver", "grip_lv", 0)), 0, 3)
		sim.eco_lv = clampi(int(cfg.get_value("driver", "eco_lv", 0)), 0, 3)
		var fallback_cond := clampi(int(cfg.get_value("driver", "condition", 100)), 0, 100)
		sim.body_hp = clampi(int(cfg.get_value("driver", "body_hp", fallback_cond)), 0, 100)
		sim.engine_hp = clampi(int(cfg.get_value("driver", "engine_hp", fallback_cond)), 0, 100)
		sim.tire_hp = clampi(int(cfg.get_value("driver", "tire_hp", fallback_cond)), 0, 100)
		sim.sync_condition()
		quality = clampi(int(cfg.get_value("driver", "quality", quality)), 0, 2)
		control_mode = clampi(int(cfg.get_value("driver", "control_mode", 0)), 0, 2)
		tilt_offset = clampf(float(cfg.get_value("driver", "tilt_offset", 0.0)), -4.0, 4.0)
		left_handed = bool(cfg.get_value("driver", "left_handed", false))
		control_opacity = clampf(float(cfg.get_value("driver", "control_opacity", 0.92)), 0.55, 1.0)
		shake_scale = clampf(float(cfg.get_value("driver", "shake_scale", 1.0)), 0.0, 1.0)
		reduce_flash = bool(cfg.get_value("driver", "reduce_flash", false))
		show_fps = bool(cfg.get_value("driver", "show_fps", false))
		sim.manual_gear = bool(cfg.get_value("driver", "manual_gear", false))
		sim.difficulty = clampi(int(cfg.get_value("driver", "difficulty", 1)), 0, 2)
		sim.weather = clampi(int(cfg.get_value("driver", "weather", 0)), 0, 1)
		sim.traffic_density = clampi(int(cfg.get_value("driver", "traffic_density", 1)), 0, 2)
		free_biome = clampi(int(cfg.get_value("driver", "free_biome", Drive.BIOME_COAST)), 0, Drive.BIOMES.size() - 1)
		showroom_env = clampi(int(cfg.get_value("driver", "showroom_env", 0)), 0, 3)
		haptics = bool(cfg.get_value("driver", "haptics", true))
		sound.master_vol = clampf(float(cfg.get_value("driver", "master_vol", 0.85)), 0.0, 1.0)
		sound.music_vol = clampf(float(cfg.get_value("driver", "music_vol", 0.45)), 0.0, 1.0)
		sound.engine_vol = clampf(float(cfg.get_value("driver", "engine_vol", 0.78)), 0.0, 1.0)
		sound.sfx_vol = clampf(float(cfg.get_value("driver", "sfx_vol", 0.85)), 0.0, 1.0)
		var b_raw = cfg.get_value("driver", "best", {})
		best = b_raw if b_raw is Dictionary else {}
		var s_raw = cfg.get_value("driver", "stars", {})
		stars_map = s_raw if s_raw is Dictionary else {}
		var bg_raw = cfg.get_value("driver", "badges", [])
		badges = bg_raw if bg_raw is Array else []
		var g_raw = cfg.get_value("driver", "best_ghosts", {})
		best_ghosts = g_raw if g_raw is Dictionary else {}
		var h_raw = cfg.get_value("driver", "hints_done", {})
		hints_done = h_raw if h_raw is Dictionary else {}
		daily_done_date = str(cfg.get_value("driver", "daily_done_date", ""))

func reset_profile() -> void:
	credits = 150
	owned = [0]
	sim.vehicle_id = 0
	paint = 0
	rim = 0
	stripe = false
	underglow = 0
	plate_idx = 0
	sim.upgrade = 0
	sim.brake_lv = 0
	sim.grip_lv = 0
	sim.eco_lv = 0
	sim.body_hp = 100
	sim.engine_hp = 100
	sim.tire_hp = 100
	sim.sync_condition()
	best.clear()
	stars_map.clear()
	badges.clear()
	best_ghosts.clear()
	hints_done.clear()
	daily_done_date = ""
	save_profile()
	rebuild_player_mesh()

func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		hud.back()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		if hud.page == "":
			hud.open("pause")
		save_profile()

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
	var brake: bool = hud.brake or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_SPACE)
	var hbrake: bool = hud.hbrake or Input.is_key_pressed(KEY_H)
	var use_nitro: bool = hud.nitro_held or Input.is_key_pressed(KEY_SHIFT)

	if absf(steer) > 0.25:
		hints_done["steer"] = true
	if gas:
		hints_done["gas"] = true
	if use_nitro:
		hints_done["nitro"] = true

	sim.step(dt, steer, gas, brake, hbrake, use_nitro)
	if sim.hitstop_req > 0.0:
		hitstop_timer = sim.hitstop_req
		sim.hitstop_req = 0.0

	visual_yaw = lerpf(visual_yaw, sim.yaw, 1.0 - exp(-dt * 8.0))
	visual_roll = lerpf(visual_roll, sim.body_roll, 1.0 - exp(-dt * 11.0))
	visual_pitch = lerpf(visual_pitch, sim.body_pitch, 1.0 - exp(-dt * 10.0))
	cam_x_lag = lerpf(cam_x_lag, sim.steering * 0.45, 1.0 - exp(-dt * 4.5))

	while sim.events.size() > 0:
		var ev: Dictionary = sim.events.pop_front()
		sound.handle_event(ev)
		match str(ev.get("type", "")):
			"crash":
				var pos := Vector3(Drive.bend_for(sim.s, sim.biome) + sim.x, 0.55, -sim.s)
				fx.burst_sparks(pos, float(ev.get("strength", 0.7)))
				vibrate(85)
				apply_player_style()
			"near_miss":
				hud.popup("NEAR MISS ×%d   +%d CR" % [int(ev.get("combo", 1)), int(ev.get("gain", 25))], Hud.LIME)
				vibrate(25)
				check_badges(false)
			"slipstream":
				hud.popup("SLIPSTREAM  +%d CR" % int(ev.get("gain", 20)), Hud.CYAN)
				vibrate(18)
				check_badges(false)
			"speed_cam":
				if not reduce_flash:
					cam_flash = 0.85
				hud.popup("SPEED CAM %d KM/H  +%d CR" % [int(ev.get("kmh", 130)), int(ev.get("gain", 35))], Hud.AMBER)
				vibrate(22)
				check_badges(false)
			"cone":
				vibrate(15)
			"checkpoint":
				hud.popup("CHECKPOINT  %d / 2" % int(ev.get("index", 1)), Hud.CYAN)
			"red_light":
				hud.popup("RED LIGHT VIOLATION!", Hud.ALERT)
				vibrate(60)
			"shift":
				vibrate(18)
			"horn":
				vibrate(20)

	if not sim.result.is_empty():
		if sim.mode == Drive.DUEL:
			if first_time == 0.0:
				first_time = sim.elapsed
				first_collisions = sim.collisions
				first_ghost = sim.ghost_samples.duplicate()
				hud.open("handoff")
			else:
				hud.open("duel_result")
			return
		check_badges(true)
		credits += sim.reward
		last_daily_bonus = 0
		if sim.won and sim.mode == daily_mode() and not is_daily_complete():
			daily_done_date = today_key()
			last_daily_bonus = 120
			credits += last_daily_bonus
		if sim.won:
			var prev_best: float = float(best.get(sim.mode, INF))
			if sim.elapsed < prev_best:
				best[sim.mode] = sim.elapsed
				last_best_flag = prev_best < INF
				if sim.mode == Drive.CLOCK and sim.ghost_samples.size() > 2:
					best_ghosts[Drive.CLOCK] = sim.ghost_samples.duplicate()
			var prev_st: int = int(stars_map.get(sim.mode, 0))
			if sim.stars > prev_st:
				stars_map[sim.mode] = sim.stars
		save_profile()
		hud.open("result")

func _process(dt: float) -> void:
	time_sec += dt
	if dt > 0.0001:
		fps_smooth = lerpf(fps_smooth, 1.0 / dt, 0.08)
		frame_ms_smooth = lerpf(frame_ms_smooth, dt * 1000.0, 0.08)
	cam_flash = maxf(0.0, cam_flash - dt * 3.8)

	var target_rain := 1.0 if ((hud.page == "garage" and showroom_env == 3) or (hud.page != "garage" and sim.weather == 1)) else 0.0
	rain_amt = lerpf(rain_amt, target_rain, 1.0 - exp(-dt * 4.0))

	var paused := hud.page != "" or countdown > 0.0
	var blink_on := sin(time_sec * 8.5) > 0.0
	var spec := sim.vspec()
	sound.update(
		sim.rpm(),
		absf(sim.speed),
		sim.slip,
		sim.braking and absf(sim.speed) > 9.0,
		sim.on_rumble,
		rain_amt if hud.page == "" else 0.0,
		float(spec.pitch),
		sim.police_gap,
		sim.mode == Drive.PURSUIT and not paused,
		sim.signal_dir,
		blink_on,
		paused,
		dt
	)

	if hud.page == "" or hud.page in ["title", "garage"]:
		update_view(dt if hud.page == "" and countdown <= 0.0 and hitstop_timer <= 0.0 else 0.0)
	if hud.page == "":
		var pos := Vector3(Drive.bend_for(sim.s, sim.biome) + sim.x, 0.0, -sim.s)
		if countdown <= 0.0 and hitstop_timer <= 0.0:
			fx.emit_driving(pos, sim.yaw, sim.speed, sim.slip, sim.braking, sim.nitro_active, sim.body_hp, rain_amt, dt)
		fx.step(dt)
	elif hud.page == "garage" and rain_amt > 0.1:
		var pos := Vector3(Drive.bend_for(sim.s, sim.biome) + sim.x, 0.0, -sim.s)
		fx.emit_driving(pos, sim.yaw, 0.0, 0.0, false, false, 100, rain_amt, dt)
		fx.step(dt)
	hud.queue_redraw()

func update_view(dt: float) -> void:
	frame += 1
	var s := sim.s
	var spec := sim.vspec()
	var truck := bool(spec.truck)
	var angle := Drive.heading_for(s, sim.biome)
	var pos := Vector3(Drive.bend_for(s, sim.biome) + sim.x, 0.0, -s)
	var blink_phase := 1.0 if sin(time_sec * 8.5) > 0.0 else -1.0

	var patrol_z := 9999.0
	var patrol_beacon := 0.0
	var beacon_player := sin(time_sec * 18.0) if (bool(spec.patrol) and (sim.headlights or sim.nitro_active or hud.page == "garage")) else 0.0
	patrol.visible = sim.mode == Drive.PURSUIT and sim.police_gap < 135.0
	if patrol.visible:
		var pd := s - sim.police_gap
		patrol_z = -pd
		patrol_beacon = sin(time_sec * 18.0)
		patrol.position = Vector3(Drive.bend_for(pd, sim.biome) + sim.police_x, 0.0, -pd)
		patrol.rotation.y = -Drive.heading_for(pd, sim.biome)
		patrol.enamel.set_shader_parameter("beacon", patrol_beacon)
		patrol.animate(sim.speed * dt, 0.0, false, false, true, 0, blink_phase, 0.0, 0.0, patrol_beacon)
	elif bool(spec.patrol) and hud.page == "":
		patrol_z = -s
		patrol_beacon = beacon_player

	var ug_col: Color = Vehicle.UNDERGLOW_PALETTE[clampi(underglow, 0, Vehicle.UNDERGLOW_PALETTE.size() - 1)]
	var ug_on := underglow > 0 and (hud.page in ["title", "garage"] or sim.headlights or sim.biome == Drive.BIOME_NIGHT or rain_amt > 0.2)
	road.update_road(s, sim.x, sim.headlights, ug_col, ug_on, rain_amt, sim.mode == Drive.PARK, sim.goal_distance(), far, time_sec, sim.elapsed, patrol_z, patrol_beacon)

	player.visible = cam_mode != 1 or hud.page in ["title", "garage"]
	player.position = pos
	player.rotation.y = -angle - sim.yaw
	player.animate(sim.speed * dt, sim.steering * 0.42, sim.braking, sim.reverse, sim.headlights, sim.signal_dir, blink_phase, visual_roll, visual_pitch, beacon_player)

	# Ghost rival interpolation
	var g_samples := _active_ghost()
	ghost_car.visible = hud.page == "" and not g_samples.is_empty() and sim.started
	if ghost_car.visible:
		var gs := _sample_ghost(g_samples, sim.elapsed)
		if not gs.is_empty():
			var g_s := float(gs.s)
			ghost_car.position = Vector3(Drive.bend_for(g_s, sim.biome) + float(gs.x), 0.0, -g_s)
			ghost_car.rotation.y = -Drive.heading_for(g_s, sim.biome) - float(gs.yaw)

	for i in cars.size():
		var car: Vehicle = cars[i]
		if i >= sim.traffic.size():
			car.visible = false
			continue
		var t: Dictionary = sim.traffic[i]
		var dist := absf(float(t.s) - s)
		car.visible = dist < far
		if car.visible:
			car.position = Vector3(Drive.bend_for(float(t.s), sim.biome) + float(t.x), 0.0, -float(t.s))
			car.rotation.y = -Drive.heading_for(float(t.s), sim.biome)
			car.set_layer_mask(2 if float(t.s) < s - 3.6 else 1)
			car.animate(float(t.v) * dt, 0.0, bool(t.braking), false, sim.biome == Drive.BIOME_NIGHT or rain_amt > 0.25, int(t.signal_dir), blink_phase)

	for i in cross_cars.size():
		var ccar: Vehicle = cross_cars[i]
		if i >= sim.cross_traffic.size():
			ccar.visible = false
			continue
		var ct: Dictionary = sim.cross_traffic[i]
		var cdist := absf(float(ct.s) - s)
		ccar.visible = cdist < far and absf(float(ct.x)) < 25.0
		if ccar.visible:
			ccar.position = Vector3(float(ct.x), 0.0, -float(ct.s))
			ccar.rotation.y = -PI * 0.5 if float(ct.dir) > 0.0 else PI * 0.5
			ccar.animate(float(ct.v) * dt, 0.0, false, false, rain_amt > 0.25, 0, blink_phase)

	for i in cone_nodes.size():
		var cn_node: Node3D = cone_nodes[i]
		if i >= sim.cones.size():
			cn_node.visible = false
			continue
		var cn: Dictionary = sim.cones[i]
		var c_s := float(cn.s)
		cn_node.visible = absf(c_s - s) < far
		if cn_node.visible:
			cn_node.position = Vector3(Drive.bend_for(c_s, sim.biome) + float(cn.x), float(cn.y), -c_s)
			cn_node.rotation = Vector3(float(cn.rot), 0.0, float(cn.rot) * 0.7) if bool(cn.hit) else Vector3.ZERO

	if hud.page == "title":
		var ang := 0.58 + sin(time_sec * 0.24) * 0.32
		var dist := 9.2 if truck else 7.0
		camera.position = pos + Vector3(sin(ang) * dist, 2.55 if truck else 1.88, cos(ang) * dist)
		camera.look_at(pos + Vector3(0, 1.15 if truck else 0.62, -0.5), Vector3.UP)
		camera.fov = 48.0
	elif hud.page == "garage":
		var dist := 10.6 if truck else 7.6
		camera.position = pos + Vector3(sin(orbit_angle) * dist, 3.2 if truck else 2.18, cos(orbit_angle) * dist)
		camera.look_at(pos + Vector3(0, 0.90 if truck else 0.16, 0.0), Vector3.UP)
		camera.fov = 45.0
	else:
		var follow := angle + visual_yaw * (0.85 if cam_mode == 1 else (0.75 if cam_mode == 2 else 0.26))
		var offset := Vector3(cam_x_lag * 0.45, 2.45, 6.7)
		var pitch := -0.14
		if truck:
			offset = Vector3(cam_x_lag * 0.4, 5.15, 11.4)
			pitch = -0.23
		if cam_mode == 1:
			offset = Vector3(-0.30, 2.25 if truck else 1.48, -2.55 if truck else -0.58)
			pitch = -0.075
		elif cam_mode == 2:
			offset = Vector3(0.0, 2.35 if truck else 1.12, -2.95 if truck else -1.55)
			pitch = -0.045

		var shake_vec := Vector3.ZERO
		if sim.shake > 0.005 and shake_scale > 0.0:
			shake_vec = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * sim.shake * shake_scale * 0.24
		camera.position = pos + offset.rotated(Vector3.UP, -follow) + shake_vec
		camera.rotation = Vector3(pitch, -follow, -visual_roll * (0.35 if cam_mode == 1 else 0.18))
		camera.fov = (62.0 if cam_mode == 1 else (66.0 if cam_mode == 2 else 54.0)) + absf(sim.speed) * 0.11 + (7.5 if sim.nitro_active else 0.0) + sim.slipstream * 3.0

	rear.position = pos + Vector3(0, 2.1 if truck else 1.65, 3.6 if truck else 2.55).rotated(Vector3.UP, -angle - sim.yaw)
	rear.rotation = Vector3(-0.045, PI - angle - sim.yaw, 0.0)

	var mirror_stride := 2 if quality == 0 else 1
	if frame % mirror_stride == 0 or dt == 0.0:
		mirror.render_target_update_mode = SubViewport.UPDATE_ONCE
