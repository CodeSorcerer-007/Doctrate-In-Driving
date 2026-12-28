extends Node3D

const Drive = preload("res://game/drive.gd")
const Coast = preload("res://game/coast.gd")
const CitySim = preload("res://game/city_sim.gd")
const CityWorld = preload("res://game/city_world.gd")
const Vehicle = preload("res://game/vehicle.gd")
const Hud = preload("res://game/hud.gd")
const Fx = preload("res://game/fx.gd")
const Motor = preload("res://game/motor.gd")

const PROFILE := "user://driver.cfg"
const SAVE_VER := 3
const FPS_CAPS := [0, 60, 90, 120, 144, 40] # 0 = AUTO (Display Hz with VSync ON, uncapped with VSync OFF)
const M_BROKEN_BRAKE_SLOT := 12
const M_DRIFT_KING_SLOT := 13
const SOLO_SLOTS := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 12, 13]
const CITY_SLOT_MAP := {
	1: CitySim.M_CITY_TURN,
	2: CitySim.M_LANE,
	3: CitySim.M_PARK,
	4: CitySim.M_FUEL,
	7: CitySim.M_HEAVY,
	8: CitySim.M_PURSUIT,
	9: CitySim.M_VIP,
	10: CitySim.M_FREE_CITY,
	12: CitySim.M_BROKEN_BRAKE,
	13: CitySim.M_DRIFT,
}

var road := Coast.new()
var city := CityWorld.new()
var sim := Drive.new()
var city_sim := CitySim.new()
var in_city := false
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
var cars := []
var car_kinds := []
var cross_cars := []
var cone_nodes := []
var cones_root := Node3D.new()

# View & settings
var cam_mode := 0 # 0 Chase, 1 Cockpit, 2 Hood
var cockpit := false
var quality := 0 if OS.has_feature("mobile") else 2
var fps_cap := 0
var vsync_enabled := true
var control_mode := 0 # 0 Wheel, 1 Buttons, 2 Tilt
var tilt_offset := 0.0
var left_handed := false
var control_opacity := 0.92
var shake_scale := 1.0
var reduce_flash := false
var colorblind := 0 # 0 Off, 1 Protanopia, 2 Deuteranopia, 3 Tritanopia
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
var sound_cue := ""
var sound_cue_until := 0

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

# Perf stats & sub-tick interpolation state (silky 120/144 Hz visual motion over 60 Hz deterministic physics)
var fps_smooth := 60.0
var frame_ms_smooth := 16.6
var has_prev_tick := false
var prev_s := 0.0
var prev_x := 0.0
var prev_yaw := 0.0
var prev_police_gap := 0.0
var prev_police_x := 0.0
var prev_traffic: Array[Vector2] = []
var prev_cross_x := PackedFloat32Array()
var prev_c_wx := 0.0
var prev_c_wz := 0.0
var prev_c_yaw := 0.0
var prev_c_police_pos := Vector2.ZERO
var prev_c_police_yaw := 0.0
var prev_c_traffic: Array[Vector3] = [] # x, z, dir
var _cone_mesh: CylinderMesh
var _cone_stripe_mesh: CylinderMesh
var _cone_mat: StandardMaterial3D
var _cone_white_mat: StandardMaterial3D

func _ready() -> void:
	load_profile()
	backfill_badges()
	add_child(sound)
	sound.apply_volumes()
	add_child(road)
	road.create()
	add_child(city)
	city.create()
	city.visible = false
	city.remove_child(city.env_node)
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
	_cone_white_mat.emission_energy_multiplier = 0.55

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
	var is_mob := OS.has_feature("mobile")
	# Tuned for locked 40 FPS LOW and high-fps crispness on Adreno 615 (mobile) + native MSAA desktop!
	get_viewport().scaling_3d_scale = [0.72 if is_mob else 0.80, 0.82 if is_mob else 0.88, 0.90 if is_mob else 1.0][quality]
	get_viewport().msaa_3d = Viewport.MSAA_4X if (quality == 2 and not is_mob) else Viewport.MSAA_DISABLED
	far = [165.0 if is_mob else 175.0, 200.0 if is_mob else 210.0, 225.0 if is_mob else 290.0][quality]
	camera.far = 520.0
	if is_mob:
		mirror.size = [Vector2i(480, 84), Vector2i(560, 96), Vector2i(640, 112)][quality]
	else:
		mirror.size = [Vector2i(640, 112), Vector2i(896, 144), Vector2i(1280, 192)][quality]
	apply_display_pacing()

func apply_display_pacing() -> void:
	Engine.max_fps = fps_cap
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)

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

func _set_world_city(flag: bool) -> void:
	if in_city == flag and road.visible == (not flag) and city.visible == flag:
		return
	in_city = flag
	road.visible = not flag
	city.visible = flag
	cones_root.visible = not flag
	if flag:
		if road.env_node.get_parent() == road:
			road.remove_child(road.env_node)
		if city.env_node.get_parent() != city:
			city.add_child(city.env_node)
	else:
		if city.env_node.get_parent() == city:
			city.remove_child(city.env_node)
		if road.env_node.get_parent() != road:
			road.add_child(road.env_node)

func _rebuild_city_traffic_meshes() -> void:
	for c in cars:
		if is_instance_valid(c):
			remove_child(c)
			c.queue_free()
	cars.clear()
	car_kinds.clear()
	var bcfg: Dictionary = Drive.BIOMES[clampi(city_sim.biome, 0, Drive.BIOMES.size() - 1)]
	var t_palette := [
		Color("d6dbe2"), Color("c83e2b"), Color("1e3a5f"), Color("e2b714"),
		Color("3b444e"), Color("2f6f4e"), Color("6d3b96"), Color("ea7628"),
	]
	for i in city_sim.traffic.size():
		var t: Dictionary = city_sim.traffic[i]
		var k: String = str(t.kind)
		var col: Color = Color("f4c41c") if k == "taxi" else t_palette[int(t.color_idx) % t_palette.size()]
		var car := Vehicle.new()
		add_child(car)
		car.make(col, k, false, false, 0, false)
		car.apply_biome(bcfg, rain_amt)
		cars.append(car)
		car_kinds.append(k)

func _snapshot_prev_state() -> void:
	if in_city:
		prev_c_wx = city_sim.wx
		prev_c_wz = city_sim.wz
		prev_c_yaw = city_sim.yaw
		prev_c_police_pos = city_sim.police_pos
		prev_c_police_yaw = city_sim.police_yaw
		prev_police_gap = city_sim.police_gap
		var tn_c := city_sim.traffic.size()
		if prev_c_traffic.size() != tn_c:
			prev_c_traffic.resize(tn_c)
		for i in tn_c:
			var t: Dictionary = city_sim.traffic[i]
			prev_c_traffic[i] = Vector3(float(t.x), float(t.z), float(t.dir))
		has_prev_tick = true
		return
	prev_s = sim.s
	prev_x = sim.x
	prev_yaw = sim.yaw
	prev_police_gap = sim.police_gap
	prev_police_x = sim.police_x
	var tn := sim.traffic.size()
	if prev_traffic.size() != tn:
		prev_traffic.resize(tn)
	for i in tn:
		var t: Dictionary = sim.traffic[i]
		prev_traffic[i] = Vector2(float(t.s), float(t.x))
	var cn := sim.cross_traffic.size()
	if prev_cross_x.size() != cn:
		prev_cross_x.resize(cn)
	for i in cn:
		prev_cross_x[i] = float(sim.cross_traffic[i].x)
	has_prev_tick = true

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
	return int(SOLO_SLOTS[seed_val % SOLO_SLOTS.size()])

func is_daily_complete() -> bool:
	return daily_done_date == today_key()

func current_plate_text() -> String:
	return Vehicle.PLATE_PRESETS[clampi(plate_idx, 0, Vehicle.PLATE_PRESETS.size() - 1)]

func apply_showroom_env() -> void:
	if hud.page == "garage":
		_set_world_city(false)
	elif active_slot in CITY_SLOT_MAP and not (active_slot == 10 and free_biome == Drive.BIOME_COAST) and hud.page != "title":
		_set_world_city(true)
	var target_biome: int = city_sim.biome if in_city else sim.biome
	if hud.page == "garage":
		target_biome = [Drive.BIOME_COAST, Drive.BIOME_METRO, Drive.BIOME_NIGHT, Drive.BIOME_NIGHT][clampi(showroom_env, 0, 3)]
		if showroom_env != 3:
			rain_amt = 0.0
			fx.reset()
		else:
			rain_amt = 1.0
	else:
		rain_amt = 1.0 if (city_sim.weather if in_city else sim.weather) == 1 else 0.0
		fx.reset()
	var bcfg: Dictionary = Drive.BIOMES[clampi(target_biome, 0, Drive.BIOMES.size() - 1)]
	if in_city:
		city.apply_biome(target_biome)
	else:
		road.build_biome(target_biome)
	if player and is_instance_valid(player):
		player.apply_biome(bcfg, rain_amt)

func _rebuild_traffic_meshes() -> void:
	for c in cars:
		if is_instance_valid(c):
			remove_child(c)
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
			remove_child(c)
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
			cones_root.remove_child(n)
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
		remove_child(player)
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

func sync_career_to_city() -> void:
	city_sim.vehicle_id = sim.vehicle_id
	city_sim.difficulty = sim.difficulty
	city_sim.weather = sim.weather
	city_sim.traffic_density = sim.traffic_density
	city_sim.manual_gear = sim.manual_gear
	city_sim.upgrade = sim.upgrade
	city_sim.brake_lv = sim.brake_lv
	city_sim.grip_lv = sim.grip_lv
	city_sim.eco_lv = sim.eco_lv
	city_sim.body_hp = sim.body_hp
	city_sim.engine_hp = sim.engine_hp
	city_sim.tire_hp = sim.tire_hp
	city_sim.sync_condition()
	city_sim.owned_truck_bonus = owned.has(3)

func begin(mode: int, second := false, stay_silent := false, override_biome := -1, park_stage := -1) -> void:
	active_slot = mode
	var use_city: bool = CITY_SLOT_MAP.has(mode) and not (mode == 10 and free_biome == Drive.BIOME_COAST) and not stay_silent
	if use_city:
		_set_world_city(true)
		var c_mode: int = int(CITY_SLOT_MAP[mode])
		sync_career_to_city()
		var bo := override_biome if override_biome >= 0 else (free_biome if mode == 10 else -1)
		var ps := park_stage if park_stage >= 0 else sim.park_stage
		city_sim.start(c_mode, bo, ps)
		# Keep Drive sim header metadata synced AND clear stale highway run state!
		sim.mode = mode if mode < 12 else Drive.FREE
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
		sim.fuel = 1.0; sim.comfort = 100.0; sim.cargo_hp = 100.0
		sim.nitro = 1.0; sim.nitro_active = false
		sim.impact = 0.0; sim.shake = 0.0; sim.police_x = 0.0; sim.police_gap = city_sim.police_gap
		sim.star_notes.clear(); sim.new_badges.clear(); sim.ghost_samples.clear()
		rain_amt = 1.0 if city_sim.weather == 1 else 0.0
		city.apply_biome(city_sim.biome)
		patrol.apply_biome(Drive.BIOMES[clampi(city_sim.biome, 0, Drive.BIOMES.size() - 1)], rain_amt)
		rebuild_player_mesh()
		_rebuild_city_traffic_meshes()
		for c in cross_cars:
			if is_instance_valid(c): c.visible = false
		fx.reset()
		visual_yaw = 0.0; visual_roll = 0.0; visual_pitch = 0.0; cam_x_lag = 0.0
		has_prev_tick = false; _snapshot_prev_state()
		hitstop_timer = 0.0; cam_flash = 0.0; countdown = 0.0; last_cd_int = 0
		last_best_flag = false; last_daily_bonus = 0; sound_cue = ""; sound_cue_until = 0
		if not stay_silent:
			hud.page = ""; hud.actions.clear(); hud.release()
		update_view(0.0)
		return

	_set_world_city(false)
	if not second:
		first_time = 0.0
		first_collisions = 0
		first_ghost.clear()
	var b_override := override_biome if override_biome >= 0 else (free_biome if mode == Drive.FREE else -1)
	var p_stage := park_stage if park_stage >= 0 else sim.park_stage
	sim.owned_truck_bonus = owned.has(3)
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
	has_prev_tick = false
	_snapshot_prev_state()
	hitstop_timer = 0.0
	cam_flash = 0.0
	countdown = 0.0
	last_cd_int = 0
	last_best_flag = false
	last_daily_bonus = 0
	sound_cue = ""
	sound_cue_until = 0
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

func flash_sound_cue(text: String, ms := 950) -> void:
	sound_cue = text
	sound_cue_until = Time.get_ticks_msec() + ms

func backfill_badges() -> void:
	# Reconcile historical stars_map & owned vehicles so badges never stay falsely locked!
	var unlock_ids := []
	if not best.is_empty() or total_stars() > 0:
		unlock_ids.append("first_win")
	for k in stars_map:
		var st := int(stars_map[k])
		if st >= 3:
			unlock_ids.append("three_star")
			if int(k) == Drive.PARK:
				unlock_ids.append("park_pro")
		if int(k) == Drive.PURSUIT and st >= 1:
			unlock_ids.append("escape")
	if owned.size() >= 3:
		unlock_ids.append("collector")
	for bid in unlock_ids:
		if not badges.has(bid):
			badges.append(bid)

func check_badges(on_finish := false) -> void:
	var unlock_ids := []
	var is_solo_mission: bool = active_slot != 10 and active_slot != 11
	var run_won: bool = city_sim.won if in_city else sim.won
	var run_hits: int = city_sim.collisions if in_city else sim.collisions
	var run_stars: int = city_sim.stars if in_city else sim.stars
	var run_wx: int = city_sim.weather if in_city else sim.weather
	var run_red: int = city_sim.red_violations if in_city else sim.red_violations
	var run_comf: float = city_sim.comfort if in_city else sim.comfort
	var run_near: int = city_sim.near_misses if in_city else sim.near_misses

	if on_finish and run_won and is_solo_mission:
		unlock_ids.append("first_win")
		if run_hits == 0:
			unlock_ids.append("clean_run")
		if run_stars >= 3:
			unlock_ids.append("three_star")
		if run_wx == 1:
			unlock_ids.append("rain_pro")
		if active_slot == Drive.PARK and run_stars >= 3:
			unlock_ids.append("park_pro")
		if active_slot == Drive.CITY and run_red == 0:
			unlock_ids.append("city_law")
		if active_slot == Drive.TAXI and run_comf >= 85.0:
			unlock_ids.append("taxi_vip")
		if active_slot == Drive.PURSUIT:
			unlock_ids.append("escape")
	if not in_city and sim.draft_count >= 1:
		unlock_ids.append("draft_ace")
	if not in_city and sim.traps_hit >= 1:
		unlock_ids.append("speed_trap")
	if run_near >= 3:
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
		["badges", badges],
		["best_ghosts", best_ghosts],
		["hints_done", hints_done],
		["daily_done_date", daily_done_date],
	]:
		cfg.set_value("driver", pair[0], pair[1])
	var tmp := PROFILE + ".tmp"
	var bak := PROFILE + ".bak"
	var gp := ProjectSettings.globalize_path(PROFILE)
	var gt := ProjectSettings.globalize_path(tmp)
	var gb := ProjectSettings.globalize_path(bak)
	if cfg.save(tmp) == OK:
		if FileAccess.file_exists(PROFILE):
			DirAccess.copy_absolute(gp, gb)
		var err := DirAccess.rename_absolute(gt, gp)
		if err != OK:
			cfg.save(PROFILE)

func load_profile() -> void:
	if OS.get_cmdline_user_args().has("--test"):
		practice = true
		return
	var cfg := ConfigFile.new()
	var loaded_ok := cfg.load(PROFILE) == OK
	if not loaded_ok and FileAccess.file_exists(PROFILE + ".bak"):
		loaded_ok = cfg.load(PROFILE + ".bak") == OK
	if not loaded_ok:
		return

	var ver := int(cfg.get_value("meta", "version", 1))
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
	var loaded_cap := int(cfg.get_value("driver", "fps_cap", 0))
	fps_cap = loaded_cap if FPS_CAPS.has(loaded_cap) else 0
	vsync_enabled = bool(cfg.get_value("driver", "vsync_enabled", true))
	control_mode = clampi(int(cfg.get_value("driver", "control_mode", 0)), 0, 2)
	tilt_offset = clampf(float(cfg.get_value("driver", "tilt_offset", 0.0)), -4.0, 4.0)
	left_handed = bool(cfg.get_value("driver", "left_handed", false))
	control_opacity = clampf(float(cfg.get_value("driver", "control_opacity", 0.92)), 0.55, 1.0)
	shake_scale = clampf(float(cfg.get_value("driver", "shake_scale", 1.0)), 0.0, 1.0)
	reduce_flash = bool(cfg.get_value("driver", "reduce_flash", false))
	colorblind = clampi(int(cfg.get_value("driver", "colorblind", 0)), 0, 3)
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
	sound.ambience_vol = clampf(float(cfg.get_value("driver", "ambience_vol", 0.72)), 0.0, 1.0)
	sound.ui_vol = clampf(float(cfg.get_value("driver", "ui_vol", 0.85)), 0.0, 1.0)
	sound.muted = bool(cfg.get_value("driver", "muted", false))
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
	# Schema migration from legacy v1/v2 saves
	if ver < SAVE_VER:
		backfill_badges()
		save_profile()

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
	sim.park_stage = 0
	sim.sync_condition()
	city_sim.park_stage = 0
	sync_career_to_city()
	best.clear()
	stars_map.clear()
	badges.clear()
	best_ghosts.clear()
	hints_done.clear()
	daily_done_date = ""
	save_profile()
	rebuild_player_mesh()

func _exit_tree() -> void:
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
	var brake: bool = hud.brake or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_SPACE)
	var hbrake: bool = hud.hbrake or Input.is_key_pressed(KEY_H)
	var use_nitro: bool = hud.nitro_held or Input.is_key_pressed(KEY_SHIFT)

	if absf(steer) > 0.25:
		hints_done["steer"] = true
	if gas:
		hints_done["gas"] = true
	if use_nitro:
		hints_done["nitro"] = true

	_snapshot_prev_state()
	if in_city:
		city_sim.step(dt, steer, gas, brake, hbrake, use_nitro)
		if city_sim.hitstop_req > 0.0:
			hitstop_timer = city_sim.hitstop_req
			city_sim.hitstop_req = 0.0
		# Sync headline metadata back onto sim for compatibility across HUD/badges/result!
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
		while city_sim.events.size() > 0:
			var cev: Dictionary = city_sim.events.pop_front()
			sound.handle_event(cev)
			match str(cev.get("type", "")):
				"crash":
					fx.burst_sparks(Vector3(city_sim.wx, 0.55, city_sim.wz), float(cev.get("strength", 0.7)))
					vibrate(85); flash_sound_cue("IMPACT!", 900); apply_player_style()
				"perfect_turn":
					hud.popup("PERFECT TURN ×%d  +%d CR" % [int(cev.get("combo", 1)), int(cev.get("gain", 60))], Hud.LIME)
					vibrate(28)
				"good_turn":
					hud.popup("GOOD TURN" + (" • USE BLINKER!" if bool(cev.get("need_sig", false)) else ""), Hud.CYAN)
				"submission":
					hud.popup(str(cev.get("msg", "BONUS +40 CR")), Hud.AMBER)
					vibrate(22)
				"drift_bank":
					hud.popup("DRIFT  %d M!" % int(cev.get("meters", 20)), Hud.CYAN)
				"reroute":
					hud.popup("WRONG TURN — REROUTING", Hud.AMBER)
				"warn":
					hud.tell(str(cev.get("msg", "")))
				"red_light":
					hud.popup("RED LIGHT VIOLATION!", Hud.ALERT)
					flash_sound_cue("ALERT: RED LIGHT", 1100); vibrate(60)
				"near_miss":
					hud.popup("NEAR MISS ×%d  +%d CR" % [int(cev.get("combo", 1)), int(cev.get("gain", 25))], Hud.LIME)
					vibrate(25)
					check_badges(false)
				"park_beep":
					if bool(cev.get("aligned", false)):
						flash_sound_cue("ALIGNED — SHIFT P!", 450)
					else:
						flash_sound_cue("BAY BEEP", 280)
				"horn":
					flash_sound_cue("HONK!", 650); vibrate(20)
				"shift":
					vibrate(18)
		if not city_sim.result.is_empty():
			sim.result = city_sim.result
			sim.won = city_sim.won
			sim.stars = city_sim.stars
			sim.reward = city_sim.reward
			sim.bonus_credits = city_sim.bonus_credits
			sim.star_notes = city_sim.star_notes.duplicate()
			sim.new_badges = city_sim.new_badges.duplicate()
			check_badges(true)
			credits += sim.reward
			last_daily_bonus = 0
			last_best_flag = false
			if sim.won and active_slot == daily_mode() and not is_daily_complete():
				daily_done_date = today_key()
				last_daily_bonus = 120
				credits += last_daily_bonus
			if sim.won:
				var prev_best_c: float = float(best.get(active_slot, INF))
				if sim.elapsed < prev_best_c:
					best[active_slot] = sim.elapsed
					last_best_flag = prev_best_c < INF
				var prev_st_c: int = int(stars_map.get(active_slot, 0))
				if sim.stars > prev_st_c:
					stars_map[active_slot] = sim.stars
			save_profile()
			hud.open("result")
		return

	sim.step(dt, steer, gas, brake, hbrake, use_nitro)
	if sim.hitstop_req > 0.0:
		hitstop_timer = sim.hitstop_req
		sim.hitstop_req = 0.0

	while sim.events.size() > 0:
		var ev: Dictionary = sim.events.pop_front()
		sound.handle_event(ev)
		match str(ev.get("type", "")):
			"crash":
				var pos := Vector3(Drive.bend_for(sim.s, sim.biome) + sim.x, 0.55, -sim.s)
				fx.burst_sparks(pos, float(ev.get("strength", 0.7)))
				vibrate(85)
				flash_sound_cue("IMPACT!", 900)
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
				flash_sound_cue("RADAR FLASH", 950)
				vibrate(22)
				check_badges(false)
			"cone":
				vibrate(15)
			"checkpoint":
				hud.popup("CHECKPOINT  %d / 2" % int(ev.get("index", 1)), Hud.CYAN)
			"park_beep":
				if bool(ev.get("aligned", false)):
					flash_sound_cue("ALIGNED — STOP", 450)
				else:
					flash_sound_cue("BAY BEEP", 280)
			"red_light":
				hud.popup("RED LIGHT VIOLATION!", Hud.ALERT)
				flash_sound_cue("ALERT: RED LIGHT", 1100)
				vibrate(60)
			"shift":
				vibrate(18)
			"horn":
				flash_sound_cue("HONK!", 650)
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
		last_best_flag = false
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
		var smooth_a := 1.0 - exp(-dt * 5.0)
		fps_smooth = lerpf(fps_smooth, 1.0 / dt, smooth_a)
		frame_ms_smooth = lerpf(frame_ms_smooth, dt * 1000.0, smooth_a)
	cam_flash = maxf(0.0, cam_flash - dt * 3.8)
	if hud.page == "" and countdown <= 0.0 and hitstop_timer <= 0.0:
		var t_yaw: float = city_sim.yaw if in_city else sim.yaw
		var t_roll: float = city_sim.body_roll if in_city else sim.body_roll
		var t_pitch: float = city_sim.body_pitch if in_city else sim.body_pitch
		var t_str: float = city_sim.steering if in_city else sim.steering
		visual_yaw = lerpf(visual_yaw, t_yaw, 1.0 - exp(-dt * 8.0))
		visual_roll = lerpf(visual_roll, t_roll, 1.0 - exp(-dt * 11.0))
		visual_pitch = lerpf(visual_pitch, t_pitch, 1.0 - exp(-dt * 10.0))
		cam_x_lag = lerpf(cam_x_lag, t_str * 0.45, 1.0 - exp(-dt * 4.5))

	var wx_on: int = city_sim.weather if in_city else sim.weather
	var target_rain := 1.0 if ((hud.page == "garage" and showroom_env == 3) or (hud.page != "garage" and wx_on == 1)) else 0.0
	rain_amt = lerpf(rain_amt, target_rain, 1.0 - exp(-dt * 4.0))
	if player and is_instance_valid(player) and not player.is_ghost:
		player.enamel.set_shader_parameter("rain_amt", rain_amt)

	var paused := hud.page != "" or countdown > 0.0
	var blink_on := sin(time_sec * 8.5) > 0.0
	var spec := sim.vspec()
	sound.update(
		city_sim.rpm() if in_city else sim.rpm(),
		absf(city_sim.speed if in_city else sim.speed),
		(city_sim.drift_slip if in_city else sim.slip),
		(city_sim.braking if in_city else sim.braking) and absf(city_sim.speed if in_city else sim.speed) > 9.0,
		city_sim.on_curb if in_city else sim.on_rumble,
		rain_amt if hud.page == "" else 0.0,
		float(spec.pitch),
		city_sim.police_gap if in_city else sim.police_gap,
		((city_sim.mode == CitySim.M_PURSUIT) if in_city else (sim.mode == Drive.PURSUIT)) and not paused,
		city_sim.signal_dir if in_city else sim.signal_dir,
		blink_on,
		paused,
		dt
	)

	if hud.page == "" or hud.page in ["title", "garage"]:
		update_view(dt if hud.page == "" and countdown <= 0.0 and hitstop_timer <= 0.0 else 0.0)
	if in_city and hud.page != "":
		city.turn_arrow.visible = false
	if hud.page == "":
		var fx_pos := Vector3(city_sim.wx, 0.0, city_sim.wz) if in_city else Vector3(Drive.bend_for(sim.s, sim.biome) + sim.x, 0.0, -sim.s)
		var fx_yaw := (city_sim.yaw + city_sim.drift_slip * 0.45) if in_city else (Drive.heading_for(sim.s, sim.biome) + sim.yaw)
		if countdown <= 0.0 and hitstop_timer <= 0.0:
			fx.emit_driving(fx_pos, fx_yaw, city_sim.speed if in_city else sim.speed, city_sim.drift_slip if in_city else sim.slip, city_sim.braking if in_city else sim.braking, city_sim.nitro_active if in_city else sim.nitro_active, city_sim.body_hp if in_city else sim.body_hp, rain_amt, dt, city_sim.biome if in_city else sim.biome)
		fx.step(dt)
	elif hud.page == "garage":
		if rain_amt > 0.1:
			var pos := Vector3(Drive.bend_for(sim.s, sim.biome) + sim.x, 0.0, -sim.s)
			fx.emit_driving(pos, sim.yaw, 0.0, 0.0, false, false, 100, rain_amt, dt, sim.biome)
		fx.step(dt)
	hud.queue_redraw()

func update_view(dt: float) -> void:
	frame += 1
	if in_city and hud.page == "":
		var c_interp := has_prev_tick and countdown <= 0.0 and hitstop_timer <= 0.0 and is_physics_processing() and DisplayServer.get_name() != "headless" and Vector2(city_sim.wx - prev_c_wx, city_sim.wz - prev_c_wz).length() < 18.0
		var ca := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0) if c_interp else 1.0
		var wx_v := lerpf(prev_c_wx, city_sim.wx, ca) if c_interp else city_sim.wx
		var wz_v := lerpf(prev_c_wz, city_sim.wz, ca) if c_interp else city_sim.wz
		var y_v := lerp_angle(prev_c_yaw, city_sim.yaw, ca) if c_interp else city_sim.yaw
		var c_spec := city_sim.vspec()
		var c_truck := bool(c_spec.truck)
		var c_pos := Vector3(wx_v, 0.0, wz_v)
		var c_blink := 1.0 if sin(time_sec * 8.5) > 0.0 else -1.0

		city.update_city(city_sim, wx_v, wz_v, y_v, rain_amt, time_sec)
		var ug_col_c: Color = Vehicle.UNDERGLOW_PALETTE[clampi(underglow, 0, Vehicle.UNDERGLOW_PALETTE.size() - 1)]
		var ug_on_c := underglow > 0 and (city_sim.headlights or city_sim.biome == Drive.BIOME_NIGHT or rain_amt > 0.2)
		city.city_mat.set_shader_parameter("underglow_col", ug_col_c)
		city.city_mat.set_shader_parameter("underglow_on", 1.0 if ug_on_c else 0.0)

		player.visible = cam_mode != 1
		player.position = c_pos
		player.rotation.y = -y_v - city_sim.drift_slip * 0.45
		player.animate(city_sim.speed * dt, city_sim.steering * 0.48, city_sim.braking, city_sim.gear_mode == CitySim.GEAR_R, city_sim.headlights, city_sim.signal_dir, c_blink, visual_roll, visual_pitch, sin(time_sec * 18.0) if bool(c_spec.patrol) else 0.0)

		patrol.visible = city_sim.mode == CitySim.M_PURSUIT and city_sim.police_gap < 135.0
		if patrol.visible:
			var pb := sin(time_sec * 18.0)
			var ppos_v := prev_c_police_pos.lerp(city_sim.police_pos, ca) if (c_interp and prev_c_police_pos.distance_to(city_sim.police_pos) < 16.0) else city_sim.police_pos
			var pyaw_v := lerp_angle(prev_c_police_yaw, city_sim.police_yaw, ca) if c_interp else city_sim.police_yaw
			patrol.position = Vector3(ppos_v.x, 0.0, ppos_v.y)
			patrol.rotation.y = -pyaw_v
			patrol.enamel.set_shader_parameter("beacon", pb)
			patrol.animate(city_sim.speed * dt if city_sim.started else 0.0, 0.0, false, false, true, 0, c_blink, 0.0, 0.0, pb)
		ghost_car.visible = false

		for i in cars.size():
			var car_c: Vehicle = cars[i]
			if i >= city_sim.traffic.size():
				car_c.visible = false; continue
			var tc: Dictionary = city_sim.traffic[i]
			var tcx := float(tc.x); var tcz := float(tc.z)
			if c_interp and i < prev_c_traffic.size() and int(prev_c_traffic[i].z) == int(tc.dir) and Vector2(tcx - prev_c_traffic[i].x, tcz - prev_c_traffic[i].y).length() < 16.0:
				tcx = lerpf(prev_c_traffic[i].x, tcx, ca)
				tcz = lerpf(prev_c_traffic[i].y, tcz, ca)
			var d_c := Vector2(tcx - wx_v, tcz - wz_v).length()
			car_c.visible = d_c < far
			if car_c.visible:
				car_c.position = Vector3(tcx, 0.0, tcz)
				car_c.rotation.y = -float(int(tc.dir)) * PI * 0.5
				car_c.set_layer_mask(1)
				car_c.animate(float(tc.v) * dt, 0.0, bool(tc.braking), false, city_sim.biome == Drive.BIOME_NIGHT or rain_amt > 0.25, 0, c_blink)

		var c_follow := y_v
		var c_off := Vector3(cam_x_lag * 0.4, 5.25 if c_truck else 2.65, 11.8 if c_truck else 7.1)
		var c_pitch := -0.23 if c_truck else -0.155
		if cam_mode == 1:
			c_off = Vector3(-0.30, 2.25 if c_truck else 1.48, -2.55 if c_truck else -0.58)
			c_pitch = -0.075
		elif cam_mode == 2:
			c_off = Vector3(0.0, 2.35 if c_truck else 1.12, -2.95 if c_truck else -1.55)
			c_pitch = -0.045
		var c_shk := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * city_sim.shake * shake_scale * 0.22 if (city_sim.shake > 0.005 and shake_scale > 0.0) else Vector3.ZERO
		camera.position = c_pos + c_off.rotated(Vector3.UP, -c_follow) + c_shk
		camera.rotation = Vector3(c_pitch, -c_follow, -visual_roll * (0.30 if cam_mode == 1 else 0.16))
		camera.fov = (62.0 if cam_mode == 1 else (66.0 if cam_mode == 2 else 55.0)) + absf(city_sim.speed) * 0.12 + (7.5 if city_sim.nitro_active else 0.0)
		rear.position = c_pos + Vector3(0, 2.1 if c_truck else 1.65, 3.6 if c_truck else 2.55).rotated(Vector3.UP, -y_v)
		rear.rotation = Vector3(-0.045, PI - y_v, 0.0)
		var ms_c := 3 if (OS.has_feature("mobile") and quality == 0) else (2 if (OS.has_feature("mobile") or quality == 0) else 1)
		if frame % ms_c == 0 or dt == 0.0:
			mirror.render_target_update_mode = SubViewport.UPDATE_ONCE
		return

	var do_interp := hud.page == "" and has_prev_tick and countdown <= 0.0 and hitstop_timer <= 0.0 and is_physics_processing() and DisplayServer.get_name() != "headless" and absf(sim.s - prev_s) < 20.0
	var alpha := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0) if do_interp else 1.0
	var s := lerpf(prev_s, sim.s, alpha) if do_interp else sim.s
	var x_vis := lerpf(prev_x, sim.x, alpha) if do_interp else sim.x
	var yaw_vis := lerp_angle(prev_yaw, sim.yaw, alpha) if do_interp else sim.yaw
	var spec := sim.vspec()
	var truck := bool(spec.truck)
	var angle := Drive.heading_for(s, sim.biome)
	var pos := Vector3(Drive.bend_for(s, sim.biome) + x_vis, 0.0, -s)
	var blink_phase := 1.0 if sin(time_sec * 8.5) > 0.0 else -1.0

	var patrol_z := 9999.0
	var patrol_beacon := 0.0
	var beacon_player := sin(time_sec * 18.0) if (bool(spec.patrol) and (sim.headlights or sim.nitro_active or hud.page == "garage")) else 0.0
	var pgap_vis := lerpf(prev_police_gap, sim.police_gap, alpha) if (do_interp and absf(sim.police_gap - prev_police_gap) < 20.0) else sim.police_gap
	var px_vis := lerpf(prev_police_x, sim.police_x, alpha) if (do_interp and absf(sim.police_x - prev_police_x) < 6.0) else sim.police_x
	patrol.visible = sim.mode == Drive.PURSUIT and pgap_vis < 135.0
	if patrol.visible:
		var pd := s - pgap_vis
		patrol_z = -pd
		patrol_beacon = sin(time_sec * 18.0)
		patrol.position = Vector3(Drive.bend_for(pd, sim.biome) + px_vis, 0.0, -pd)
		patrol.rotation.y = -Drive.heading_for(pd, sim.biome)
		patrol.enamel.set_shader_parameter("beacon", patrol_beacon)
		patrol.animate(sim.speed * dt, 0.0, false, false, true, 0, blink_phase, 0.0, 0.0, patrol_beacon)
	elif bool(spec.patrol) and hud.page == "":
		patrol_z = -s
		patrol_beacon = beacon_player

	# Find nearest ahead braking traffic car so its red brake glow spills onto wet asphalt!
	var t_tail_z := 9999.0
	var t_tail_x := 0.0
	var t_tail_on := 0.0
	var best_ds := 999.0
	for t in sim.traffic:
		var ds := float(t.s) - s
		if ds > 1.0 and ds < 36.0 and ds < best_ds:
			best_ds = ds
			t_tail_z = -float(t.s)
			t_tail_x = Drive.bend_for(float(t.s), sim.biome) + float(t.x)
			t_tail_on = 1.0 if bool(t.braking) else (0.45 if (sim.biome == Drive.BIOME_NIGHT or rain_amt > 0.25) else 0.0)

	var ug_col: Color = Vehicle.UNDERGLOW_PALETTE[clampi(underglow, 0, Vehicle.UNDERGLOW_PALETTE.size() - 1)]
	var ug_on := underglow > 0 and (hud.page in ["title", "garage"] or sim.headlights or sim.biome == Drive.BIOME_NIGHT or rain_amt > 0.2)
	road.update_road(s, x_vis, sim.headlights, ug_col, ug_on, rain_amt, sim.mode == Drive.PARK, sim.goal_distance(), far, time_sec, sim.elapsed, patrol_z, patrol_beacon, sim.braking, t_tail_z, t_tail_x, t_tail_on, not reduce_flash)

	player.visible = cam_mode != 1 or hud.page in ["title", "garage"]
	player.position = pos
	player.rotation.y = -angle - yaw_vis
	player.animate(sim.speed * dt, sim.steering * 0.42, sim.braking, sim.reverse, sim.headlights, sim.signal_dir, blink_phase, visual_roll, visual_pitch, beacon_player)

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
		var ts := float(t.s)
		var tx := float(t.x)
		if do_interp and i < prev_traffic.size() and absf(ts - prev_traffic[i].x) < 18.0:
			ts = lerpf(prev_traffic[i].x, ts, alpha)
			tx = lerpf(prev_traffic[i].y, tx, alpha)
		var dist := absf(ts - s)
		car.visible = dist < far
		if car.visible:
			car.position = Vector3(Drive.bend_for(ts, sim.biome) + tx, 0.0, -ts)
			car.rotation.y = -Drive.heading_for(ts, sim.biome)
			car.set_layer_mask(2 if ts < s - 3.6 else 1)
			car.animate(float(t.v) * dt, 0.0, bool(t.braking), false, sim.biome == Drive.BIOME_NIGHT or rain_amt > 0.25, int(t.signal_dir), blink_phase)

	for i in cross_cars.size():
		var ccar: Vehicle = cross_cars[i]
		if i >= sim.cross_traffic.size():
			ccar.visible = false
			continue
		var ct: Dictionary = sim.cross_traffic[i]
		var cx := float(ct.x)
		if do_interp and i < prev_cross_x.size() and absf(cx - prev_cross_x[i]) < 8.0:
			cx = lerpf(prev_cross_x[i], cx, alpha)
		var cdist := absf(float(ct.s) - s)
		ccar.visible = cdist < far and absf(cx) < 25.0
		if ccar.visible:
			ccar.position = Vector3(cx, 0.0, -float(ct.s))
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

	rear.position = pos + Vector3(0, 2.1 if truck else 1.65, 3.6 if truck else 2.55).rotated(Vector3.UP, -angle - yaw_vis)
	rear.rotation = Vector3(-0.045, PI - angle - yaw_vis, 0.0)

	var mirror_stride := 3 if (OS.has_feature("mobile") and quality == 0) else (2 if (OS.has_feature("mobile") or quality == 0) else 1)
	if frame % mirror_stride == 0 or dt == 0.0:
		mirror.render_target_update_mode = SubViewport.UPDATE_ONCE
