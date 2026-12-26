extends Control

const Drive = preload("res://game/drive.gd")
const Vehicle = preload("res://game/vehicle.gd")
const TITLE = preload("res://assets/BarlowCondensed-ExtraBoldItalic.ttf")
const TYPE = preload("res://assets/Barlow-SemiBold.ttf")

const LIME := Color("c2ff49")
const CYAN := Color("38bdf8")
const AMBER := Color("fbbf24")
const INK := Color("0a0f17")
const GLASS := Color("0b111ce8")
const PANEL := Color("161f2ce8")
const MUTED := Color("9fb1c2")
const ALERT := Color("ff5238")
const WHITE := Color.WHITE
const RIM := Color("ffffff38")
const PAD := 26.0

var game
var sim: Drive
var page := "title"
var parent_page := "title"
var previous_result := "result"
var garage_tab := 0 # 0 Cars, 1 Style, 2 Tuning, 3 Service
var settings_tab := 0 # 0 Display, 1 Controls, 2 Audio, 3 Gameplay
var confirm_reset := false

# Touch controls state
var gas := false
var brake := false
var hbrake := false
var nitro_held := false
var steer := 0.0
var fingers := {}
var actions := {}
var styles := {}
var w := 1280.0
var h := 720.0

var wheel := Vector2.ZERO
var last_touch := Vector2.ZERO
var wheel_drag := 0.0
var garage_drag_id := -999
var garage_drag_x := 0.0

var pedal_a: Rect2
var pedal_b: Rect2
var btn_left: Rect2
var btn_right: Rect2
var btn_hbrake: Rect2
var btn_nitro: Rect2

var toast := ""
var toast_until := 0
var pop_msg := ""
var pop_col := LIME
var pop_until := 0

var _rain_drops := []

func setup(owner_game) -> void:
	game = owner_game
	sim = game.sim
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	_rain_drops.clear()
	for i in 26:
		_rain_drops.append(Vector3(rng.randf(), rng.randf(), rng.randf_range(0.35, 0.95)))
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(layout)
	layout()

func layout() -> void:
	w = size.x
	h = size.y
	var lh: bool = bool(game.left_handed) if game else false
	if not lh:
		wheel = Vector2(158.0, h - 144.0)
		btn_left = Rect2(PAD, h - 186.0, 114.0, 126.0)
		btn_right = Rect2(PAD + 132.0, h - 186.0, 114.0, 126.0)
		pedal_a = Rect2(w - 128.0, h - 216.0, 106.0, 194.0)
		pedal_b = Rect2(w - 252.0, h - 168.0, 108.0, 146.0)
		btn_hbrake = Rect2(w - 252.0, h - 246.0, 108.0, 62.0)
		btn_nitro = Rect2(w - 128.0, h - 294.0, 106.0, 62.0)
	else:
		wheel = Vector2(w - 158.0, h - 144.0)
		btn_left = Rect2(w - PAD - 246.0, h - 186.0, 114.0, 126.0)
		btn_right = Rect2(w - PAD - 114.0, h - 186.0, 114.0, 126.0)
		pedal_a = Rect2(22.0, h - 216.0, 106.0, 194.0)
		pedal_b = Rect2(144.0, h - 168.0, 108.0, 146.0)
		btn_hbrake = Rect2(144.0, h - 246.0, 108.0, 62.0)
		btn_nitro = Rect2(22.0, h - 294.0, 106.0, 62.0)

func release() -> void:
	fingers.clear()
	gas = false
	brake = false
	hbrake = false
	nitro_held = false
	steer = 0.0
	wheel_drag = 0.0
	garage_drag_id = -999

func open(next: String) -> void:
	var was_garage := page == "garage"
	if next in ["routes", "garage", "settings", "badges"] and page in ["title", "pause", "result", "handoff", "duel_result"]:
		parent_page = page
	release()
	page = next
	if page in ["handoff", "duel_result", "result"]:
		previous_result = next
	if page != "settings":
		confirm_reset = false
	actions.clear()
	layout()
	if was_garage or page == "garage":
		game.apply_showroom_env()
	game.save_profile()
	queue_redraw()

func back() -> void:
	match page:
		"title": pass
		"": open("pause")
		"pause":
			open("")
			if sim.result.is_empty() and sim.started:
				game.start_countdown(1.55)
		"result", "handoff", "duel_result": open("routes")
		"garage", "settings", "routes", "badges":
			open(parent_page if parent_page != page else ("title" if not sim.started else "pause"))
		_: open("pause" if sim.result.is_empty() else previous_result)

func tell(message: String) -> void:
	toast = message
	toast_until = Time.get_ticks_msec() + 1850

func popup(message: String, col := LIME) -> void:
	pop_msg = message
	pop_col = col
	pop_until = Time.get_ticks_msec() + 1450

func _ca(col: Color) -> Color:
	var a: float = clampf(float(game.control_opacity), 0.55, 1.0) if game else 1.0
	return Color(col.r, col.g, col.b, col.a * a)

func act(id: String) -> void:
	game.sound.ui_click()
	match id:
		"play":
			game.begin(sim.mode)
		"daily":
			game.begin(game.daily_mode())
		"resume":
			open("")
			if sim.result.is_empty() and sim.started:
				game.start_countdown(1.55)
		"back": back()
		"title": open("title")
		"routes", "garage", "pause", "settings", "badges": open(id)
		"again": game.begin(sim.mode)
		"next_mode":
			var nxt := (sim.mode + 1) % Drive.FREE
			game.begin(nxt)
		"handoff": game.begin(Drive.DUEL, true)
		"camera":
			game.set_cam_mode(game.cam_mode + 1)
			game.hints_done["cam"] = true
			tell(["CHASE CAMERA", "COCKPIT VIEW", "HOOD CAMERA"][game.cam_mode])
		"lights":
			sim.headlights = not sim.headlights
			tell("HEADLIGHTS ON" if sim.headlights else "HEADLIGHTS OFF")
		"sig_l": sim.toggle_signal(-1)
		"sig_r": sim.toggle_signal(1)
		"horn": sim.honk()
		"shift":
			if absf(sim.speed) >= 1.2:
				tell("STOP TO CHANGE GEAR")
			else:
				sim.shift()
		"gear_up": sim.shift_up()
		"gear_down": sim.shift_down()
		"quality":
			game.set_quality((game.quality + 1) % 3)
			game.save_profile()
		"control_mode":
			game.control_mode = (game.control_mode + 1) % 3
			release()
			game.save_profile()
		"left_handed":
			game.left_handed = not game.left_handed
			layout()
			game.save_profile()
		"control_opacity":
			var steps := [0.60, 0.75, 0.90, 1.0]
			var next_o := 0.60
			for st_v in steps:
				if float(st_v) > float(game.control_opacity) + 0.04:
					next_o = float(st_v)
					break
			game.control_opacity = next_o
			game.save_profile()
		"manual_gear":
			sim.manual_gear = not sim.manual_gear
			game.save_profile()
		"difficulty":
			sim.difficulty = (sim.difficulty + 1) % 3
			game.save_profile()
		"weather":
			sim.weather = (sim.weather + 1) % 2
			game.save_profile()
		"show_fps":
			game.show_fps = not game.show_fps
			game.save_profile()
		"shake_scale":
			var s_steps := [0.0, 0.5, 1.0]
			var next_s := 0.0
			for sv in s_steps:
				if float(sv) > float(game.shake_scale) + 0.1:
					next_s = float(sv)
					break
			game.shake_scale = next_s
			game.save_profile()
		"reduce_flash":
			game.reduce_flash = not game.reduce_flash
			game.save_profile()
		"showroom_env":
			game.showroom_env = (game.showroom_env + 1) % 4
			game.apply_showroom_env()
			game.save_profile()
		"calibrate_tilt":
			if OS.has_feature("mobile"):
				game.tilt_offset = Input.get_accelerometer().y
				game.save_profile()
				tell("TILT CENTERED")
		"traffic_density":
			sim.traffic_density = (sim.traffic_density + 1) % 3
			game.save_profile()
		"free_biome":
			game.free_biome = (game.free_biome + 1) % Drive.BIOMES.size()
			game.save_profile()
		"haptics":
			game.haptics = not game.haptics
			game.save_profile()
		"reset_profile":
			if not confirm_reset:
				confirm_reset = true
				tell("TAP AGAIN TO RESET SAVE")
			else:
				game.reset_profile()
				confirm_reset = false
				tell("PROFILE RESET")
		"service_all":
			var cost := _repair_cost(100 - sim.body_hp) + _repair_cost(100 - sim.engine_hp) + _repair_cost(100 - sim.tire_hp)
			cost = maxi(25, int(cost * 0.8)) if sim.condition < 100 else 0
			if cost == 0:
				tell("ALREADY AT 100%")
			elif game.credits < cost:
				tell("NEED %d CR" % cost)
			else:
				game.credits -= cost
				sim.body_hp = 100; sim.engine_hp = 100; sim.tire_hp = 100; sim.sync_condition()
				game.apply_player_style()
				game.save_profile()
				tell("FULL SERVICE COMPLETE")
		"service_body": _repair_part("body")
		"service_engine": _repair_part("engine")
		"service_tire": _repair_part("tire")
		"stripe":
			game.stripe = not game.stripe
			game.apply_player_style()
			game.save_profile()
		"plate_cycle":
			game.plate_idx = (game.plate_idx + 1) % Vehicle.PLATE_PRESETS.size()
			game.apply_player_style()
			game.save_profile()
		"upg_engine": _buy_upgrade("engine")
		"upg_brake": _buy_upgrade("brake")
		"upg_grip": _buy_upgrade("grip")
		"upg_eco": _buy_upgrade("eco")
		_:
			if id.begins_with("gtab"):
				garage_tab = id.trim_prefix("gtab").to_int()
			elif id.begins_with("stab"):
				settings_tab = id.trim_prefix("stab").to_int()
			elif id.begins_with("route"):
				var mid := id.trim_prefix("route").to_int()
				game.begin(mid)
			elif id.begins_with("parkstage"):
				var st := id.trim_prefix("parkstage").to_int()
				game.begin(Drive.PARK, false, false, -1, st)
			elif id.begins_with("paint"):
				game.paint = clampi(id.trim_prefix("paint").to_int(), 0, Vehicle.PALETTE.size() - 1)
				game.apply_player_style()
				game.save_profile()
			elif id.begins_with("rim"):
				game.rim = clampi(id.trim_prefix("rim").to_int(), 0, Vehicle.RIM_PALETTE.size() - 1)
				game.rebuild_player_mesh()
				game.save_profile()
			elif id.begins_with("uglow"):
				game.underglow = clampi(id.trim_prefix("uglow").to_int(), 0, Vehicle.UNDERGLOW_PALETTE.size() - 1)
				game.apply_player_style()
				game.save_profile()
			elif id.begins_with("car"):
				var cid := id.trim_prefix("car").to_int()
				if game.owned.has(cid):
					sim.vehicle_id = cid
					game.rebuild_player_mesh()
					game.save_profile()
				else:
					var price := int(Drive.VEHICLES[cid].price)
					if game.credits < price:
						tell("NEED %d CR TO BUY" % price)
					else:
						game.credits -= price
						game.owned.append(cid)
						sim.vehicle_id = cid
						game.rebuild_player_mesh()
						game.check_badges(false)
						game.save_profile()
						tell("PURCHASED %s!" % str(Drive.VEHICLES[cid].name).to_upper())
			elif id.begins_with("vol_"):
				_cycle_vol(id.trim_prefix("vol_"))

func _repair_cost(missing: int) -> int:
	return 0 if missing <= 0 else maxi(10, int(ceilf(missing * 0.7)))

func _repair_part(part: String) -> void:
	var cur := sim.body_hp if part == "body" else (sim.engine_hp if part == "engine" else sim.tire_hp)
	var cost := _repair_cost(100 - cur)
	if cost == 0:
		tell("ALREADY HEALTHY")
	elif game.credits < cost:
		tell("NEED %d CR" % cost)
	else:
		game.credits -= cost
		if part == "body": sim.body_hp = 100
		elif part == "engine": sim.engine_hp = 100
		else: sim.tire_hp = 100
		sim.sync_condition()
		game.apply_player_style()
		game.save_profile()
		tell("REPAIRED!")

func _buy_upgrade(kind: String) -> void:
	var lv := sim.upgrade if kind == "engine" else (sim.brake_lv if kind == "brake" else (sim.grip_lv if kind == "grip" else sim.eco_lv))
	if lv >= 3:
		tell("MAX LEVEL")
		return
	var cost := 160 + lv * 140
	if game.credits < cost:
		tell("NEED %d CR" % cost)
		return
	game.credits -= cost
	if kind == "engine": sim.upgrade += 1
	elif kind == "brake": sim.brake_lv += 1
	elif kind == "grip": sim.grip_lv += 1
	else: sim.eco_lv += 1
	game.save_profile()
	tell("UPGRADED TO LV %d!" % (lv + 1))

func _cycle_vol(bus: String) -> void:
	var steps := [0.0, 0.35, 0.70, 1.0]
	var cur: float = game.sound.master_vol
	if bus == "music": cur = game.sound.music_vol
	elif bus == "engine": cur = game.sound.engine_vol
	elif bus == "sfx": cur = game.sound.sfx_vol
	var next_v := 0.0
	for sv in steps:
		if float(sv) > cur + 0.05:
			next_v = float(sv)
			break
	if bus == "master": game.sound.master_vol = next_v
	elif bus == "music": game.sound.music_vol = next_v
	elif bus == "engine": game.sound.engine_vol = next_v
	else: game.sound.sfx_vol = next_v
	game.sound.apply_volumes()
	game.save_profile()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE, KEY_P: back()
			KEY_R:
				if page == "" or page == "result": act("again")
			KEY_C: act("camera")
			KEY_M: open("routes")
			KEY_L: act("lights")
			KEY_Q: act("sig_l")
			KEY_E: act("sig_r")
			KEY_B: act("horn")
			KEY_G:
				if page == "": act("shift")
			KEY_BRACKETRIGHT:
				if page == "" and sim.manual_gear: act("gear_up")
			KEY_BRACKETLEFT:
				if page == "" and sim.manual_gear: act("gear_down")
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		pointer(event.index, event.position, event.pressed and not event.canceled)
	elif event is InputEventScreenDrag:
		drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer(-1, event.position, event.pressed)
	elif event is InputEventMouseMotion:
		drag(-1, event.position)

func pointer(id: int, p: Vector2, down: bool) -> void:
	if not down:
		if id == garage_drag_id:
			garage_drag_id = -999
		if fingers.get(id, "") == "wheel":
			steer = 0.0
			wheel_drag = 0.0
		elif fingers.get(id, "") in ["left", "right"]:
			steer = 0.0
		fingers.erase(id)
		var vals := fingers.values()
		gas = vals.has("gas")
		brake = vals.has("brake")
		hbrake = vals.has("hbrake")
		nitro_held = vals.has("nitro")
		if vals.has("left"): steer = -1.0
		elif vals.has("right"): steer = 1.0
		return

	for key in actions:
		if actions[key].has_point(p):
			act(key)
			return

	if page == "garage" and p.y < h * 0.62:
		garage_drag_id = id
		garage_drag_x = p.x
		return
	if page != "":
		return

	if game.control_mode == 0 and wheel.distance_to(p) < 156.0 and not fingers.values().has("wheel"):
		fingers[id] = "wheel"
		last_touch = p - wheel
	elif game.control_mode == 1 and btn_left.has_point(p):
		fingers[id] = "left"
		steer = -1.0
	elif game.control_mode == 1 and btn_right.has_point(p):
		fingers[id] = "right"
		steer = 1.0
	elif pedal_a.has_point(p):
		fingers[id] = "gas"
		gas = true
	elif pedal_b.has_point(p):
		fingers[id] = "brake"
		brake = true
	elif btn_hbrake.has_point(p):
		fingers[id] = "hbrake"
		hbrake = true
	elif btn_nitro.has_point(p):
		fingers[id] = "nitro"
		nitro_held = true

func drag(id: int, p: Vector2) -> void:
	if id == garage_drag_id and page == "garage":
		game.orbit_angle -= (p.x - garage_drag_x) * 0.0085
		garage_drag_x = p.x
		return
	if fingers.get(id, "") == "wheel":
		var current := p - wheel
		if last_touch.length() < 46.0 or current.length() < 46.0:
			wheel_drag += (current.x - last_touch.x) / 72.0
		else:
			wheel_drag += last_touch.angle_to(current)
		last_touch = current
		wheel_drag = clampf(wheel_drag, -1.25, 1.25)
		steer = wheel_drag / 1.25

func panel(box: Rect2, bg: Color, radius := 12, border := Color.TRANSPARENT) -> void:
	var key := "%s|%d|%s" % [bg, radius, border]
	if not styles.has(key):
		var st := StyleBoxFlat.new()
		st.bg_color = bg
		st.set_corner_radius_all(radius)
		st.border_color = border
		st.set_border_width_all(1 if border.a > 0.0 else 0)
		styles[key] = st
	draw_style_box(styles[key], box)

func label(msg: String, x: float, y: float, sz: int, col := WHITE, bold := false, align := 0.0) -> void:
	var font: Font = TITLE if bold else TYPE
	var px := x - align * font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	draw_string(font, Vector2(px, y), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

func line(a: Vector2, b: Vector2, col: Color, thickness := 2.0) -> void:
	draw_line(a, b, col, thickness, true)

func poly(verts: PackedVector2Array, col: Color) -> void:
	draw_colored_polygon(verts, col)

func star_shape(center: Vector2, r: float, filled: bool, fill_col := LIME) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + float(i) * TAU / 10.0
		var rr := r if i % 2 == 0 else r * 0.44
		pts.append(center + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, fill_col if filled else Color("3a4756"))

func _draw() -> void:
	if not game:
		return
	actions.clear()
	if page == "" and game.cam_mode == 1:
		dash()
	if page != "":
		menu()
	else:
		driving()
	if page == "" and game.cam_flash > 0.02 and not game.reduce_flash:
		draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.99, 0.92, game.cam_flash * 0.55))
	if Time.get_ticks_msec() < pop_until and page == "":
		var frac := clampf(float(pop_until - Time.get_ticks_msec()) / 1450.0, 0.0, 1.0)
		var py := h * 0.25 - (1.0 - frac) * 18.0
		panel(Rect2(w * 0.5 - 175, py - 24, 350, 44), Color(INK.r, INK.g, INK.b, 0.88 * frac), 22, Color(pop_col.r, pop_col.g, pop_col.b, frac))
		label(pop_msg, w * 0.5, py + 6, 19, Color(pop_col.r, pop_col.g, pop_col.b, frac), true, 0.5)
	if Time.get_ticks_msec() < toast_until:
		panel(Rect2(w * 0.5 - 170, 114, 340, 38), Color(INK.r, INK.g, INK.b, 0.90), 19, RIM)
		label(toast, w * 0.5, 140, 16, LIME, true, 0.5)

func driving() -> void:
	var kmh := absf(sim.speed) * 3.6
	var lh: bool = bool(game.left_handed)

	# Speed lines + subtle cyan slipstream wind lines!
	if kmh > 125.0 or sim.slipstream > 0.25:
		var str_v := maxf(clampf((kmh - 125.0) / 70.0, 0.0, 1.0), sim.slipstream * 0.72)
		var sc: Color = CYAN if (sim.slipstream > 0.35 and kmh <= 150.0) else WHITE
		for i in 12:
			var ang := float(i) * TAU / 12.0 + sin(game.time_sec * 16.0 + i) * 0.08
			var dir := Vector2(cos(ang), sin(ang))
			var center := Vector2(w * 0.5, h * 0.5)
			var r0 := minf(w, h) * 0.52
			var r1 := maxf(w, h) * 0.72
			line(center + dir * r0, center + dir * r1, Color(sc.r, sc.g, sc.b, 0.16 * str_v), 2.0)

	# Pursuit flashing red/blue edge alert
	if sim.mode == Drive.PURSUIT:
		var prox := clampf(1.0 - sim.police_gap / 36.0, 0.0, 1.0)
		if prox > 0.08:
			var flash := sin(game.time_sec * 14.0)
			var pcol := Color(1.0, 0.12, 0.18, prox * 0.24) if flash > 0.0 else Color(0.12, 0.45, 1.0, prox * 0.24)
			draw_rect(Rect2(0, 0, 22, h), pcol)
			draw_rect(Rect2(w - 22, 0, 22, h), pcol)

	if sim.impact > 0.60:
		draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.14, 0.04, (sim.impact - 0.60) * 0.52))

	# Mission card top-left
	var goal := sim.goal_distance()
	var title: String = Drive.MODES[sim.mode][0].to_upper()
	var sub: String = Drive.MODES[sim.mode][1]
	var remaining := "%d M" % maxi(0, ceili(goal - sim.s))
	match sim.mode:
		Drive.CLOCK: sub = "%.1f s left" % maxf(0.0, 29.0 - sim.elapsed)
		Drive.ECO: sub = "Fuel %d%%  •  Coast to save" % int(sim.fuel * 100)
		Drive.SPEED: sub = "130 km/h   %.1f / 7 s" % sim.streak
		Drive.PURSUIT: sub = "Patrol  %d m behind" % int(sim.police_gap)
		Drive.TAXI: sub = "Comfort %d%%  •  Smooth ride" % int(sim.comfort)
		Drive.TRUCK: sub = "Cargo %d%%  •  Stay steady" % int(sim.cargo_hp)
		Drive.CITY:
			var inter := sim.next_intersection_ahead()
			if not inter.is_empty() and float(inter.dist) < 120.0:
				var st_name: String = ["GREEN LIGHT", "SLOW / AMBER", "RED LIGHT — STOP"][int(inter.state)]
				sub = "%s  (%d m)" % [st_name, int(inter.dist)]
			elif sim.red_violations > 0:
				sub = "Violations: %d" % sim.red_violations
		Drive.PARK:
			if sim.s > goal - 28.0:
				parking_guide()
				if absf(sim.s - goal) < 1.55 and absf(sim.x - sim.park_target_x()) < 0.62:
					sub = "Aligned — STOP now!"
				elif sim.s > goal + 1.55:
					sub = "Overshot — shift to R"
				else:
					sub = "Ease into the bay"
				remaining = "%+.1f M" % (goal - sim.s)
		Drive.FREE:
			remaining = Drive.BIOMES[sim.biome].name.to_upper()
		Drive.DUEL:
			sub = "Driver %d   •   %.2f s" % [2 if game.first_time > 0.0 else 1, sim.elapsed]

	if sim.impact > 0.0:
		sub = "Impact!  Condition %d%%" % sim.condition

	var route := Rect2(PAD, 22, 338, 86)
	actions["routes"] = route
	panel(route, GLASS, 14, RIM)
	panel(Rect2(PAD + 12, 36, 48, 48), LIME, 10)
	var flag := Vector2(PAD + 26, 49)
	line(flag, flag + Vector2(0, 24), INK, 2.5)
	for i in 4:
		for j in 3:
			if (i + j) % 2 == 0:
				draw_rect(Rect2(flag.x + i * 5, flag.y + j * 5, 5, 5), INK)
	label(title, PAD + 74, 58, 28, WHITE, true)
	label(remaining, PAD + 320, 56, 17, LIME, true, 1.0)
	label(sub, PAD + 74, 83, 15, MUTED)
	panel(Rect2(PAD + 12, 96, 312, 4), Color("334155"), 2)
	var prog := minf(1.0, sim.s / maxf(1.0, goal)) if goal > 0.0 else 1.0
	panel(Rect2(PAD + 12, 96, maxf(12.0, 312.0 * prog), 4), LIME, 2)

	# Contextual top-left status badges (Traffic light / Fuel / Comfort / Cargo / Slipstream)
	var badge_y := 120.0
	if sim.has_intersections():
		var inter := sim.next_intersection_ahead()
		if not inter.is_empty() and float(inter.dist) < 110.0:
			var st: int = int(inter.state)
			var lbox := Rect2(PAD, badge_y, 96, 34)
			panel(lbox, GLASS, 17, RIM)
			for c_i in 3:
				var cx := lbox.position.x + 22 + c_i * 26
				var on := (c_i == 0 and st == 2) or (c_i == 1 and st == 1) or (c_i == 2 and st == 0)
				var base: Color = [ALERT, AMBER, Color("22c55e")][c_i]
				draw_circle(Vector2(cx, lbox.get_center().y), 7.5, base if on else Color("28303b"), true, -1, true)
			badge_y += 42.0

	if sim.mode == Drive.ECO and game.cam_mode != 1:
		_mini_bar(Rect2(PAD, badge_y, 196, 28), "FUEL", sim.fuel, LIME if sim.fuel > 0.25 else ALERT)
		badge_y += 36.0
	elif sim.mode == Drive.TAXI:
		_mini_bar(Rect2(PAD, badge_y, 206, 28), "COMFORT", sim.comfort * 0.01, CYAN if sim.comfort > 50.0 else ALERT)
		badge_y += 36.0
	elif sim.mode == Drive.TRUCK:
		_mini_bar(Rect2(PAD, badge_y, 206, 28), "CARGO", sim.cargo_hp * 0.01, AMBER if sim.cargo_hp > 45.0 else ALERT)
		badge_y += 36.0
	if sim.slipstream > 0.08:
		_mini_bar(Rect2(PAD, badge_y, 206, 28), "DRAFT", sim.slipstream, CYAN)

	# Live panoramic rear-view mirror
	var mirror_box := Rect2(w * 0.5 - 182, 22, 364, 76)
	panel(mirror_box.grow(5), INK, 12, Color("64748b"))
	mirror_region(mirror_box, 0.20, 0.60)
	if game.cam_mode == 1:
		for k in [-1, 1]:
			var wing := Rect2(22 if k < 0 else w - 186, h * 0.61 - 122, 164, 82)
			panel(wing.grow(5), INK, 14, RIM)
			mirror_region(wing, 0.72 if k < 0 else 0.0, 0.28)

	# Optional FPS & frame-time diagnostic pill
	if game.show_fps:
		panel(Rect2(w * 0.5 - 78, 108, 156, 24), Color(INK.r, INK.g, INK.b, 0.78), 12, RIM)
		label("%d FPS • %.1fms" % [roundi(game.fps_smooth), game.frame_ms_smooth], w * 0.5, 125, 12, LIME, true, 0.5)

	# Top-right circular buttons: Pause, Camera, Headlights
	var top_btns := [["pause", 0], ["camera", 1], ["lights", 2]]
	for pair in top_btns:
		var p := Vector2(w - PAD - 30 - pair[1] * 72, 54)
		actions[pair[0]] = Rect2(p - Vector2(32, 32), Vector2(64, 64))
		draw_circle(p, 29, GLASS, true, -1, true)
		draw_circle(p, 29, LIME if (pair[0] == "lights" and sim.headlights) else RIM, false, 1.5, true)
		if pair[0] == "pause":
			for j in [-1, 1]:
				panel(Rect2(p.x + 6 * j - 3.2, p.y - 10, 6.4, 20), WHITE, 2)
		elif pair[0] == "camera":
			panel(Rect2(p.x - 13, p.y - 8, 26, 17), WHITE, 4)
			panel(Rect2(p.x - 6, p.y - 12, 12, 6), WHITE, 2)
			draw_circle(p + Vector2(0, 1), 6, INK, true, -1, true)
			draw_circle(p + Vector2(0, 1), 3.6, LIME if game.cam_mode == 1 else WHITE, true, -1, true)
		else:
			draw_circle(p + Vector2(-4, 0), 8, LIME if sim.headlights else MUTED, true, -1, true)
			for j in [-1, 0, 1]:
				line(p + Vector2(6, j * 5), p + Vector2(14, j * 6), LIME if sim.headlights else MUTED, 2.0)

	# Consistent crisp live GPS radar top-right beneath Pause/Cam/Lights in ALL views!
	draw_minimap(Rect2(w - PAD - 124, 98, 124, 152))

	# Steering controls (Wheel / Buttons / Tilt)
	if game.control_mode == 0:
		steering_wheel()
	elif game.control_mode == 1:
		steer_arrows()
	else:
		tilt_badge()

	# Turn signals & Horn tucked next to steering side
	var util_y := h - 78.0
	var util_x := (w - 462.0) if lh else (290.0 if game.control_mode == 0 else 282.0)
	var blink := sin(game.time_sec * 8.5) > 0.0
	for pair in [["sig_l", "◄", sim.signal_dir < 0 and blink], ["horn", "H", false], ["sig_r", "►", sim.signal_dir > 0 and blink]]:
		var ub := Rect2(util_x, util_y, 50, 48)
		actions[pair[0]] = ub
		panel(ub, _ca(AMBER if pair[2] else GLASS), 14, _ca(RIM))
		label(pair[1], ub.get_center().x, ub.get_center().y + 7, 19, _ca(INK if pair[2] else WHITE), true, 0.5)
		util_x += 58.0

	# Pedals, Shifter, Handbrake, Nitro, Manual Paddles
	pedal(pedal_b, brake, false)
	pedal(pedal_a, gas, true)

	actions["hbrake"] = btn_hbrake
	panel(btn_hbrake, _ca(ALERT if hbrake else GLASS), 14, _ca(ALERT if hbrake else RIM))
	label("HB", btn_hbrake.get_center().x, btn_hbrake.get_center().y + 7, 19, _ca(WHITE), true, 0.5)

	if not bool(sim.vspec().truck) and sim.mode not in [Drive.PARK, Drive.ECO, Drive.TAXI]:
		actions["nitro"] = btn_nitro
		panel(btn_nitro, _ca(LIME if sim.nitro_active else GLASS), 14, _ca(LIME if sim.nitro > 0.15 else RIM))
		panel(Rect2(btn_nitro.position.x + 10, btn_nitro.end.y - 11, (btn_nitro.size.x - 20) * sim.nitro, 5), _ca(INK if sim.nitro_active else LIME), 2)
		label("NITRO", btn_nitro.get_center().x, btn_nitro.get_center().y + 4, 17, _ca(INK if sim.nitro_active else WHITE), true, 0.5)

	var shift_x := 268.0 if lh else (w - 332.0)
	var shift := Rect2(shift_x, h - 122, 64, 92)
	actions["shift"] = shift
	panel(shift, _ca(GLASS), 20, _ca(RIM))
	for j in 2:
		var active := sim.reverse == (j == 1)
		if active:
			panel(Rect2(shift.position + Vector2(6, 6 + j * 40), Vector2(52, 39)), _ca(LIME), 14)
		label("D" if j == 0 else "R", shift.get_center().x, h - 89 + j * 40, 24, _ca(INK if active else MUTED), true, 0.5)

	if sim.manual_gear:
		var gm_box := Rect2(shift_x, h - 222, 64, 42)
		var gp_box := Rect2(shift_x, h - 174, 64, 42)
		actions["gear_up"] = gm_box
		actions["gear_down"] = gp_box
		panel(gm_box, _ca(GLASS), 12, _ca(CYAN))
		panel(gp_box, _ca(GLASS), 12, _ca(RIM))
		label("+", gm_box.get_center().x, gm_box.get_center().y + 8, 24, _ca(CYAN), true, 0.5)
		label("−", gp_box.get_center().x, gp_box.get_center().y + 8, 24, _ca(WHITE), true, 0.5)

	# Speedometer ONLY outside Cockpit
	if game.cam_mode != 1:
		speed_panel()

	# First-run gentle micro-hints that dismiss forever once tried
	if sim.elapsed < 12.0 and game.countdown <= 0.0:
		if not game.hints_done.get("gas", false):
			label("HOLD GAS", pedal_a.get_center().x, pedal_a.position.y - 12, 13, LIME, true, 0.5)
		elif not game.hints_done.get("steer", false):
			label("DRAG WHEEL" if game.control_mode == 0 else "STEER", wheel.x, wheel.y - 126, 13, LIME, true, 0.5)
		elif not game.hints_done.get("nitro", false) and actions.has("nitro") and sim.speed > 18.0:
			label("BOOST!", btn_nitro.get_center().x, btn_nitro.position.y - 10, 13, CYAN, true, 0.5)
		elif not game.hints_done.get("cam", false) and sim.elapsed > 4.0:
			label("CAM", w - PAD - 102, 102, 11, MUTED, true, 0.5)

	# Resume countdown overlay
	if game.countdown > 0.0:
		var ci := int(ceilf(game.countdown / 0.55))
		var txt := "GO!" if ci <= 0 else str(ci)
		panel(Rect2(w * 0.5 - 88, h * 0.5 - 64, 176, 128), Color(INK.r, INK.g, INK.b, 0.85), 24, LIME)
		label(txt, w * 0.5, h * 0.5 + 26, 72, LIME, true, 0.5)

func _mini_bar(box: Rect2, title: String, frac: float, col: Color) -> void:
	panel(box, GLASS, 14, RIM)
	label(title, box.position.x + 12, box.position.y + 19, 12, col, true)
	var bx := box.position.x + 74
	var bw := box.size.x - 86
	panel(Rect2(bx, box.position.y + 9, bw, 10), Color("334155"), 5)
	panel(Rect2(bx, box.position.y + 9, maxf(4.0, bw * clampf(frac, 0.0, 1.0)), 10), col, 5)

func draw_minimap(box: Rect2) -> void:
	panel(box, Color(INK.r, INK.g, INK.b, 0.82), 14, RIM)
	label("GPS", box.position.x + 10, box.position.y + 16, 10, CYAN, true)
	var cx := box.get_center().x
	var py := box.end.y - 30.0
	var scale_z := 1.05 # 1px ~ 1m ahead
	var scale_x := 4.4
	var base_b := Drive.bend_for(sim.s, sim.biome)

	# Curved road ribbon ahead (-25m to +110m)
	var last_pt := Vector2.ZERO
	for k in range(-2, 12):
		var ds := float(k) * 10.0
		var rx := cx + (Drive.bend_for(sim.s + ds, sim.biome) - base_b) * 0.35
		var ry := clampf(py - ds * scale_z, box.position.y + 20.0, box.end.y - 10.0)
		var pt := Vector2(rx, ry)
		if k > -2:
			line(last_pt, pt, Color("334155"), 32.0)
			line(last_pt, pt, Color("475569"), 2.0)
		last_pt = pt

	# Finish line marker
	var goal := sim.goal_distance()
	if goal > 0.0 and sim.mode != Drive.FREE:
		var dg := goal - sim.s
		if dg > -10.0 and dg < 115.0:
			var gx := cx + (Drive.bend_for(goal, sim.biome) - base_b) * 0.35
			var gy := py - dg * scale_z
			if sim.mode == Drive.PARK:
				draw_rect(Rect2(gx + sim.park_target_x() * scale_x - 8, gy - 10, 16, 20), Color("c2ff4988"))
			else:
				line(Vector2(gx - 18, gy), Vector2(gx + 18, gy), LIME, 3.0)

	# Next intersection live signal dot
	if sim.has_intersections():
		var inter := sim.next_intersection_ahead()
		if not inter.is_empty() and float(inter.dist) < 115.0:
			var iy := py - float(inter.dist) * scale_z
			var st_col: Color = [Color("22c55e"), AMBER, ALERT][int(inter.state)]
			line(Vector2(cx - 22, iy), Vector2(cx + 22, iy), st_col, 3.0)

	# Speed cameras
	if sim.mode in [Drive.SPEED, Drive.FREE, Drive.HIGHWAY]:
		for cs in Drive.SPEED_CAMS:
			var dc := float(cs) - sim.s
			if dc > -5.0 and dc < 115.0:
				var sx := cx + (Drive.bend_for(float(cs), sim.biome) - base_b) * 0.35 + 16.0
				draw_circle(Vector2(sx, py - dc * scale_z), 3.2, AMBER, true, -1, true)

	# Traffic cars
	for car in sim.traffic:
		var ds := float(car.s) - sim.s
		if ds > -22.0 and ds < 110.0:
			var tx := clampf(cx + float(car.x) * scale_x + (Drive.bend_for(float(car.s), sim.biome) - base_b) * 0.35, box.position.x + 12, box.end.x - 12)
			var ty := clampf(py - ds * scale_z, box.position.y + 20, box.end.y - 10)
			draw_rect(Rect2(tx - 3, ty - 4.5, 6, 9), Color("f4c41c") if str(car.kind) == "taxi" else Color("cbd5e1"))

	# Ghost rival dot
	if game.ghost_car and game.ghost_car.visible:
		var gs_d: float = -game.ghost_car.position.z - sim.s
		if gs_d > -20.0 and gs_d < 110.0:
			var g_dx: float = game.ghost_car.position.x - Drive.bend_for(-game.ghost_car.position.z, sim.biome)
			draw_circle(Vector2(clampf(cx + g_dx * scale_x, box.position.x + 10, box.end.x - 10), clampf(py - gs_d * scale_z, box.position.y + 20, box.end.y - 10)), 4.0, CYAN, true, -1, true)

	# Pursuit patrol flashing dot
	if sim.mode == Drive.PURSUIT and sim.police_gap < 30.0:
		var p_col := ALERT if sin(game.time_sec * 16.0) > 0.0 else Color("3b82f6")
		draw_circle(Vector2(cx + sim.police_x * scale_x, clampf(py + sim.police_gap * scale_z, box.position.y + 20, box.end.y - 10)), 4.5, p_col, true, -1, true)

	# Player chevron arrow
	var px := clampf(cx + sim.x * scale_x, box.position.x + 14, box.end.x - 14)
	var tip := Vector2(px, py - 7)
	poly([tip, Vector2(px - 5.5, py + 5.5), Vector2(px, py + 2.5), Vector2(px + 5.5, py + 5.5)], LIME)

func mirror_region(box: Rect2, start: float, fraction: float) -> void:
	var tex: Texture2D = game.mirror.get_texture()
	if not tex:
		return
	var src := Rect2(start * tex.get_width(), 0, fraction * tex.get_width(), tex.get_height())
	draw_texture_rect_region(tex, Rect2(box.position, Vector2(-box.size.x, box.size.y)), src)

func parking_guide() -> void:
	var box := Rect2(PAD, 124, 176, 192)
	var center := box.get_center()
	panel(box, GLASS, 16, RIM)
	var goal := sim.goal_distance()
	var tx := sim.park_target_x()
	var d_long := absf(sim.s - goal)
	var d_lat := absf(sim.x - tx)
	var aligned := d_lat < 0.62 and d_long < 1.55 and absf(sim.yaw) < 0.22
	var delta := clampf(sim.s - goal, -4.8, 4.8)
	var spot := center + Vector2(46, delta * 11.0)
	panel(Rect2(spot - Vector2(18, 40), Vector2(36, 80)), Color("c2ff4955") if aligned else Color("38bdf833"), 4, LIME if aligned else CYAN)
	line(spot - Vector2(14, 0), spot + Vector2(14, 0), LIME if aligned else CYAN, 1.5)
	draw_set_transform(center + Vector2(46 + (sim.x - tx) * 11.0, 0), sim.yaw)
	panel(Rect2(-11, -24, 22, 48), WHITE, 5)
	panel(Rect2(-9, -15, 18, 8), INK, 2)
	panel(Rect2(-8, 8, 16, 6), INK, 2)
	draw_set_transform(Vector2.ZERO)
	label("OK!" if aligned else "%+.1fm" % (goal - sim.s), box.position.x + 14, box.end.y - 12, 16, LIME if aligned else MUTED, true)

func steering_wheel() -> void:
	draw_set_transform(wheel, sim.steering * 1.22)
	var o := Vector2.ZERO
	draw_circle(o, 118, _ca(Color("03091242")), true, -1, true)
	draw_arc(o, 107, 0, TAU, 48, _ca(Color("090c11")), 32, true)
	draw_arc(o, 107, 0, TAU, 48, _ca(Color("343d48")), 25, true)
	draw_arc(o, 106, 0, TAU, 48, _ca(Color("161d26")), 19, true)
	draw_arc(o, 106, -PI * 0.5 - 0.07, -PI * 0.5 + 0.07, 8, _ca(LIME), 25, true)
	for k in [-1, 1]:
		var a := Vector2(k * 106, -15)
		line(Vector2(k * 24, 10), a, _ca(Color("080b0f")), 40)
		line(Vector2(k * 24, 10), a, _ca(Color("5a6676")), 28)
		line(Vector2(k * 24, 9), a, _ca(Color("1a212b")), 21)
		draw_arc(o, 105, -0.34 if k > 0 else PI - 0.34, 0.34 if k > 0 else PI + 0.34, 12, _ca(Color("0b1017")), 29, true)
	line(Vector2(0, 24), Vector2(0, 105), _ca(Color("070b10")), 32)
	line(Vector2(0, 25), Vector2(0, 101), _ca(Color("687382")), 22)
	line(Vector2(0, 25), Vector2(0, 99), _ca(Color("191f28")), 14)
	draw_circle(o, 46, _ca(Color("070b0f")), true, -1, true)
	draw_circle(o, 41, _ca(Color("2a333e")), true, -1, true)
	draw_circle(o, 39, _ca(Color("151b23")), true, -1, true)
	for k in [-1, 1]:
		line(Vector2(k * 16, -6), Vector2(0, 8), _ca(LIME), 5)
	draw_set_transform(Vector2.ZERO)

func steer_arrows() -> void:
	for pair in [[btn_left, "◄", steer < -0.1], [btn_right, "►", steer > 0.1]]:
		var b: Rect2 = pair[0]
		panel(b, _ca(LIME if pair[2] else GLASS), 22, _ca(LIME if pair[2] else RIM))
		label(pair[1], b.get_center().x, b.get_center().y + 18, 52, _ca(INK if pair[2] else WHITE), true, 0.5)

func tilt_badge() -> void:
	var bx := w - PAD - 220.0 if bool(game.left_handed) else PAD
	var b := Rect2(bx, h - 126, 220, 62)
	panel(b, _ca(GLASS), 20, _ca(RIM))
	label("TILT STEER", b.get_center().x, b.position.y + 23, 13, _ca(MUTED), true, 0.5)
	var mid := b.get_center().x
	panel(Rect2(mid - 80, b.position.y + 38, 160, 8), _ca(Color("334155")), 4)
	draw_circle(Vector2(mid + sim.steering * 72.0, b.position.y + 42), 9, _ca(LIME), true, -1, true)

func pedal(rect: Rect2, held: bool, throttle: bool) -> void:
	var center := rect.get_center() + Vector2(0, 5 if held else 0)
	draw_set_transform(center, 0.10 if throttle else -0.08)
	var sz := Vector2(86, 166) if throttle else Vector2(92, 108)
	var box := Rect2(-sz * 0.5, sz)
	var metal := LIME if throttle else Color("ccd3d8")
	if held:
		metal = WHITE if throttle else ALERT
	panel(box.grow(6), _ca(Color("080c12ca")), 22, _ca(RIM))
	panel(box, _ca(metal.darkened(0.45)), 16)
	box.size.y -= 5 if not held else 1
	panel(box, _ca(metal), 16, _ca(Color("ffffff8a")))
	if throttle:
		for i in 4:
			panel(Rect2(-26 + i * 15, -36, 7, 94), _ca(INK), 3)
		for j in 2:
			for k in [-1, 1]:
				line(Vector2(0, -62 + j * 10), Vector2(11 * k, -55 + j * 10), _ca(INK), 3)
	else:
		for i in 5:
			panel(Rect2(-33, -34 + i * 14, 66, 7), _ca(INK), 3)
	draw_set_transform(Vector2.ZERO)

func speed_panel() -> void:
	var x := w * 0.5
	var y := h - 20.0
	panel(Rect2(x - 134, y - 82, 268, 82), GLASS, 18, RIM)
	var km := roundi(absf(sim.speed) * 3.6)
	label("%03d" % km, x + 22, y - 24, 56, WHITE, true, 1.0)
	label("KM/H", x + 32, y - 40, 16, LIME, true)
	label("R" if sim.reverse else "D%d" % sim.gear, x + 32, y - 20, 16, CYAN if not sim.reverse else AMBER, true)
	for i in 18:
		var tint := Color("3e4b59")
		if i <= sim.rpm() * 17:
			tint = LIME if i < 14 else ALERT
		draw_rect(Rect2(x - 110 + i * 12, y - 13, 9, 4), tint)

func dash() -> void:
	var mid := w * 0.5
	var y := h * 0.615
	var is_truck := bool(sim.vspec().truck)
	var dash_col := Color("1f242b") if is_truck else Color("2a2e36")
	var accent := AMBER if is_truck else LIME

	# Windshield rain droplets & sweeping animated wipers!
	if game.rain_amt > 0.12:
		var ra: float = float(game.rain_amt)
		for i in _rain_drops.size():
			var d: Vector3 = _rain_drops[i]
			var dx := d.x * w
			var dy := fmod(d.y * y + game.time_sec * (70.0 + d.z * 90.0 + absf(sim.speed) * 2.2), y)
			line(Vector2(dx, dy), Vector2(dx - 3.0, dy + 16.0 + d.z * 14.0), Color(0.84, 0.92, 1.0, 0.28 * ra), 1.8)
		var sweep := sin(game.time_sec * 4.4) * 0.65 - 0.55
		for pivot_x in [w * 0.28, w * 0.66]:
			var pv := Vector2(pivot_x, y - 8.0)
			var ang := -PI * 0.5 + sweep * 0.95
			var tip := pv + Vector2(cos(ang), sin(ang)) * (y * 0.68)
			line(pv, tip, Color("0d1218"), 7.0)
			line(pv, tip, Color("475569"), 2.0)

	# A-pillars framing the windshield
	for k in [-1, 1]:
		var edge: float = mid + k * mid
		poly([Vector2(edge, 0), Vector2(edge - k * 84, 0), Vector2(edge - k * 16, y), Vector2(edge, y)], INK)
		line(Vector2(edge - k * 84, 0), Vector2(edge - k * 16, y), Color("4f5866"), 7)

	# Hood peeking over the cowl
	var hood_col: Color = Vehicle.PALETTE[clampi(game.paint, 0, Vehicle.PALETTE.size() - 1)]
	poly([Vector2(0, y), Vector2(w * 0.22, y - (14 if is_truck else 36)), Vector2(w * 0.78, y - (14 if is_truck else 36)), Vector2(w, y), Vector2(w, h), Vector2(0, h)], hood_col)

	# Steering column stalks (turn signal & wiper levers)
	line(Vector2(mid - 205, y + 65), Vector2(mid - 275, y + 48), Color("161c24"), 11.0)
	line(Vector2(mid + 205, y + 65), Vector2(mid + 275, y + 48), Color("161c24"), 11.0)

	# Contoured dashboard coaming & stitched trim + air vents
	panel(Rect2(-12, y - 14, w + 24, h), dash_col, 42)
	panel(Rect2(-12, y + 14, w + 24, h), Color("14181e"), 32)
	for i in 28:
		line(Vector2(40 + i * 24, y - 2), Vector2(52 + i * 24, y - 2), Color("6b7280"), 1.2)
	for vx in [mid - 355.0, mid + 295.0]:
		panel(Rect2(vx, y + 28, 60, 26), Color("0a0d12"), 6, Color("374151"))
		for sl in 3:
			line(Vector2(vx + 6, y + 35 + sl * 6), Vector2(vx + 54, y + 35 + sl * 6), Color("4b5563"), 1.5)

	# Right-side air vent is drawn above; GPS radar sits cleanly top-right in ALL views!

	# Central instrument binnacle
	var bw := 580.0
	panel(Rect2(mid - bw * 0.5, y - 40, bw, 260), Color("3c434d"), 78)
	panel(Rect2(mid - bw * 0.5 + 8, y - 32, bw - 16, 250), INK, 72)

	# Dual analog dials
	for k in [-1, 1]:
		var center := Vector2(mid + k * 165, y + 72)
		draw_circle(center, 82, Color("171e27"), true, -1, true)
		draw_circle(center, 80, Color("4b5563"), false, 2, true)
		var max_spd := 180.0 if is_truck else 240.0
		var value := clampf(absf(sim.speed) * 3.6 / max_spd, 0.0, 1.0) if k < 0 else sim.rpm()
		for i in 37:
			var v := Vector2.RIGHT.rotated(2.32 + i * 4.78 / 36.0)
			var col := ALERT if i >= 30 and k > 0 else WHITE
			line(center + v * 72, center + v * (61 if i % 6 == 0 else 68), col, 2.0 if i % 6 == 0 else 1.0)
			if i % 6 == 0:
				var at := center + v * 48
				var txt := str(int(roundf(i * max_spd / 36.0))) if k < 0 else str(int(roundf(i / 4.5)))
				label(txt, at.x, at.y + 4, 11, col, false, 0.5)
		line(center, center + Vector2.RIGHT.rotated(2.32 + value * 4.78) * 66, accent, 3.5)
		draw_circle(center, 7, Color("05080c"))
		label("KM/H" if k < 0 else "RPM × 1K", center.x, center.y + 34, 11, MUTED, false, 0.5)

	# Center crisp digital telemetry
	var gear_txt := "R" if sim.reverse else "D%d" % sim.gear
	label(gear_txt, mid, y + 40, 36, accent, true, 0.5)
	label("%03d KM/H" % roundi(absf(sim.speed) * 3.6), mid, y + 72, 22, WHITE, true, 0.5)
	label("FUEL  %d%%" % int(sim.fuel * 100), mid, y + 102, 13, LIME if sim.fuel > 0.25 else ALERT, true, 0.5)
	label("COND  %d%%" % sim.condition, mid, y + 122, 13, CYAN if sim.condition > 55 else ALERT, true, 0.5)

	var blink := sin(game.time_sec * 8.5) > 0.0
	label("◄", mid - 58, y + 36, 20, AMBER if (sim.signal_dir < 0 and blink) else Color("2a3441"), true, 0.5)
	label("►", mid + 58, y + 36, 20, AMBER if (sim.signal_dir > 0 and blink) else Color("2a3441"), true, 0.5)
	label("BEAM" if sim.headlights else "DRL", mid, y + 144, 11, LIME if sim.headlights else Color("475569"), true, 0.5)

func button(id: String, box: Rect2, caption: String, active := false, sz := 22, danger := false) -> void:
	actions[id] = box
	var bg := ALERT if danger else (LIME if active else Color("1f2b3a"))
	var fg := WHITE if danger else (INK if active else WHITE)
	panel(box, bg, 12, Color.TRANSPARENT if active else RIM)
	label(caption, box.get_center().x, box.get_center().y + int(sz * 0.34), sz, fg, true, 0.5)

func _stat_bar(x: float, y: float, bw: float, tag: String, val: float, cur_val: float) -> void:
	label(tag, x, y + 8, 9, MUTED, true)
	panel(Rect2(x + 28, y + 2, bw - 28, 6), Color("334155"), 3)
	var col := LIME if val > cur_val + 0.03 else (ALERT if val < cur_val - 0.03 else CYAN)
	panel(Rect2(x + 28, y + 2, maxf(4.0, (bw - 28) * clampf(val, 0.0, 1.0)), 6), col, 3)

func menu() -> void:
	var x := w * 0.5
	var y := h * 0.5

	if page == "title":
		# Completely open sunset boulevard showcase (NO harsh top rectangle bar!)
		panel(Rect2(PAD, 24, 344, 88), GLASS, 16, RIM)
		label("DOCTRATE", PAD + 22, 68, 42, WHITE, true)
		label("DRIVING", PAD + 206, 68, 42, LIME, true)
		label("OFFLINE  •  VERSION 2.0", PAD + 24, 94, 14, MUTED, true)

		# Daily Drive offline challenge pill below logo
		var dm: int = int(game.daily_mode())
		var d_done: bool = game.is_daily_complete()
		var daily_box := Rect2(PAD, 122, 290, 38)
		actions["daily"] = daily_box
		panel(daily_box, GLASS, 19, Color("334155") if d_done else AMBER)
		var d_txt := ("DAILY DONE  •  " if d_done else "DAILY: +120 CR  •  ") + str(Drive.MODES[dm][0]).to_upper()
		label(d_txt, daily_box.position.x + 14, daily_box.position.y + 24, 13, MUTED if d_done else AMBER, true)

		# Currency, Stars & Badges pill top-right
		panel(Rect2(w - PAD - 332, 26, 332, 56), GLASS, 28, RIM)
		label("★ %d" % game.total_stars(), w - PAD - 302, 62, 20, LIME, true)
		label("◆ %d/%d" % [game.badges.size(), Drive.BADGES.size()], w - PAD - 210, 62, 18, AMBER, true)
		label("%d CR" % game.credits, w - PAD - 26, 62, 20, WHITE, true, 1.0)

		# Sleek 6-button bottom launch dock
		var dock_w := minf(w - 52.0, 1080.0)
		var dock := Rect2(x - dock_w * 0.5, h - 104, dock_w, 80)
		panel(dock, GLASS, 22, RIM)
		var items := [["play", "PLAY", true], ["routes", "MISSIONS", false], ["garage", "GARAGE", false], ["badges", "BADGES", false], ["route11", "2P DUEL", false], ["settings", "SETTINGS", false]]
		var bw := (dock_w - 74.0) / float(items.size())
		for i in items.size():
			var bx := dock.position.x + 12 + i * (bw + 10)
			button(items[i][0], Rect2(bx, dock.position.y + 12, bw, 56), items[i][1], items[i][2], 19)
		return

	if page == "garage":
		panel(Rect2(PAD, 22, 290, 62), GLASS, 16, RIM)
		label("GARAGE", PAD + 20, 64, 34, WHITE, true)
		label("%d CR" % game.credits, PAD + 268, 62, 24, LIME, true, 1.0)

		var env_name: String = ["SUNSET", "DAY", "NIGHT", "RAIN"][clampi(game.showroom_env, 0, 3)]
		button("showroom_env", Rect2(w - PAD - 304, 22, 168, 56), "ENV: " + env_name, false, 17)
		button("back", Rect2(w - PAD - 122, 22, 122, 56), "DONE", true, 21)
		panel(Rect2(x - 86, 26, 172, 32), GLASS, 16, RIM)
		label("DRAG TO ORBIT", x, 47, 13, WHITE, true, 0.5)

		var pan_w := minf(w - 44.0, 1100.0)
		var pan := Rect2(x - pan_w * 0.5, h - 262, pan_w, 240)
		panel(pan, GLASS, 22, RIM)
		var tabs := ["CARS", "STYLE", "TUNING", "SERVICE"]
		var tw := (pan_w - 40.0) / 4.0
		for i in 4:
			button("gtab" + str(i), Rect2(pan.position.x + 14 + i * (tw + 4), pan.position.y + 12, tw, 42), tabs[i], garage_tab == i, 18)

		var cy := pan.position.y + 66
		if garage_tab == 0:
			var n := Drive.VEHICLES.size()
			var cw := (pan_w - 28.0 - (n - 1) * 8.0) / float(n)
			var cur_v: Dictionary = Drive.VEHICLES[clampi(sim.vehicle_id, 0, n - 1)]
			for i in n:
				var v: Dictionary = Drive.VEHICLES[i]
				var box := Rect2(pan.position.x + 14 + i * (cw + 8), cy, cw, 158)
				var is_owned: bool = game.owned.has(i)
				var active: bool = sim.vehicle_id == i
				actions["car" + str(i)] = box
				panel(box, Color("20343a") if active else PANEL, 14, LIME if active else RIM)
				label(str(v.name).to_upper(), box.position.x + 10, box.position.y + 24, 16, WHITE, true)
				label(str(v.class), box.position.x + 10, box.position.y + 40, 10, MUTED)
				_stat_bar(box.position.x + 10, box.position.y + 52, cw - 20, "SPD", float(v.vmax) / 56.0, float(cur_v.vmax) / 56.0)
				_stat_bar(box.position.x + 10, box.position.y + 68, cw - 20, "ACC", float(v.accel) / 11.2, float(cur_v.accel) / 11.2)
				_stat_bar(box.position.x + 10, box.position.y + 84, cw - 20, "GRP", float(v.grip) / 1.30, float(cur_v.grip) / 1.30)
				_stat_bar(box.position.x + 10, box.position.y + 100, cw - 20, "ARM", float(v.armor) / 1.88, float(cur_v.armor) / 1.88)
				var tag := "EQUIPPED" if active else ("SELECT" if is_owned else "%d CR" % int(v.price))
				label(tag, box.get_center().x, box.end.y - 12, 14, LIME if (active or not is_owned) else WHITE, true, 0.5)
		elif garage_tab == 1:
			label("PAINT", pan.position.x + 22, cy + 16, 12, MUTED, true)
			for i in Vehicle.PALETTE.size():
				var sb := Rect2(pan.position.x + 22 + i * 68, cy + 24, 58, 42)
				actions["paint" + str(i)] = sb
				if i == game.paint:
					panel(sb.grow(4), WHITE, 12)
				panel(sb, Vehicle.PALETTE[i], 9, Color("ffffff44"))
			label("RIMS", pan.position.x + 22, cy + 88, 12, MUTED, true)
			for i in Vehicle.RIM_PALETTE.size():
				var rb := Rect2(pan.position.x + 22 + i * 68, cy + 96, 58, 30)
				actions["rim" + str(i)] = rb
				if i == game.rim:
					panel(rb.grow(3), LIME, 9)
				panel(rb, Vehicle.RIM_PALETTE[i], 8, RIM)
			label("UNDERGLOW NEON", pan.position.x + 318, cy + 88, 12, MUTED, true)
			for i in Vehicle.UNDERGLOW_PALETTE.size():
				var ub := Rect2(pan.position.x + 318 + i * 54, cy + 96, 46, 30)
				actions["uglow" + str(i)] = ub
				if i == game.underglow:
					panel(ub.grow(3), WHITE, 9)
				var ucol: Color = Vehicle.UNDERGLOW_PALETTE[i]
				panel(ub, Color("1e293b") if i == 0 else ucol, 8, RIM)
				if i == 0:
					label("OFF", ub.get_center().x, ub.get_center().y + 5, 10, MUTED, true, 0.5)
			button("stripe", Rect2(pan.end.x - 246, cy + 18, 224, 54), "STRIPE: " + ("ON" if game.stripe else "OFF"), game.stripe, 18)
			button("plate_cycle", Rect2(pan.end.x - 246, cy + 84, 224, 54), "PLATE: " + game.current_plate_text(), false, 16)
		elif garage_tab == 2:
			var upgs := [
				["upg_engine", "ENGINE", sim.upgrade],
				["upg_brake", "BRAKES", sim.brake_lv],
				["upg_grip", "TIRES / GRIP", sim.grip_lv],
				["upg_eco", "NITRO / ECO", sim.eco_lv],
			]
			var uw := (pan_w - 58.0) / 4.0
			for i in 4:
				var u: Array = upgs[i]
				var ub := Rect2(pan.position.x + 14 + i * (uw + 10), cy, uw, 148)
				var lv: int = int(u[2])
				var cost := 160 + lv * 140
				panel(ub, PANEL, 14, RIM)
				label(u[1], ub.get_center().x, ub.position.y + 34, 19, WHITE, true, 0.5)
				for k in 3:
					panel(Rect2(ub.position.x + 18 + k * ((uw - 48) / 3.0 + 6), ub.position.y + 54, (uw - 48) / 3.0, 10), LIME if k < lv else Color("334155"), 5)
				button(u[0], Rect2(ub.position.x + 14, ub.end.y - 54, uw - 28, 42), "MAXED" if lv >= 3 else "%d CR" % cost, lv < 3, 18)
		else:
			var parts := [
				["service_body", "BODY", sim.body_hp],
				["service_engine", "ENGINE", sim.engine_hp],
				["service_tire", "TIRES", sim.tire_hp],
			]
			var pw := (pan_w - 64.0) / 4.0
			for i in 3:
				var pt: Array = parts[i]
				var pb := Rect2(pan.position.x + 14 + i * (pw + 10), cy, pw, 148)
				var hp: int = int(pt[2])
				var cost := _repair_cost(100 - hp)
				panel(pb, PANEL, 14, RIM)
				label("%s  %d%%" % [pt[1], hp], pb.get_center().x, pb.position.y + 36, 19, LIME if hp > 70 else (AMBER if hp > 40 else ALERT), true, 0.5)
				panel(Rect2(pb.position.x + 16, pb.position.y + 56, pw - 32, 10), Color("334155"), 5)
				panel(Rect2(pb.position.x + 16, pb.position.y + 56, (pw - 32) * hp * 0.01, 10), LIME if hp > 70 else (AMBER if hp > 40 else ALERT), 5)
				button(pt[0], Rect2(pb.position.x + 14, pb.end.y - 54, pw - 28, 42), "OK" if cost == 0 else "%d CR" % cost, cost > 0, 18)
			var all_cost := _repair_cost(100 - sim.body_hp) + _repair_cost(100 - sim.engine_hp) + _repair_cost(100 - sim.tire_hp)
			all_cost = maxi(25, int(all_cost * 0.8)) if sim.condition < 100 else 0
			var ab := Rect2(pan.position.x + 14 + 3 * (pw + 10), cy, pw, 148)
			panel(ab, PANEL, 14, LIME if all_cost > 0 else RIM)
			label("FULL SERVICE", ab.get_center().x, ab.position.y + 36, 18, WHITE, true, 0.5)
			label("20% BUNDLE", ab.get_center().x, ab.position.y + 62, 13, LIME, true, 0.5)
			button("service_all", Rect2(ab.position.x + 14, ab.end.y - 54, pw - 28, 42), "OK" if all_cost == 0 else "%d CR" % all_cost, all_cost > 0, 18)
		return

	draw_rect(Rect2(0, 0, w, h), Color("060b13b8"))

	if page == "routes":
		var mw := minf(w - 40.0, 1180.0)
		var mh := 616.0
		panel(Rect2(x - mw * 0.5, y - mh * 0.5, mw, mh), GLASS, 24, RIM)
		label("SELECT DRIVE", x - mw * 0.5 + 30, y - mh * 0.5 + 56, 40, WHITE, true)
		label("★ %d / %d" % [game.total_stars(), Drive.FREE * 3], x - mw * 0.5 + 270, y - mh * 0.5 + 52, 21, LIME, true)
		button("badges", Rect2(x + mw * 0.5 - 270, y - mh * 0.5 + 22, 130, 46), "BADGES", false, 18)
		button("back", Rect2(x + mw * 0.5 - 128, y - mh * 0.5 + 22, 98, 46), "BACK", false, 18)

		# 6 x 2 crisp grid fitting ALL 12 modes (11 solo + 2P Duel)!
		var cols := 6
		var card_w := (mw - 60.0 - (cols - 1) * 10.0) / float(cols)
		var card_h := 204.0
		for i in Drive.MODES.size():
			var row: Array = Drive.MODES[i]
			var cx := x - mw * 0.5 + 30 + (i % cols) * (card_w + 10)
			var cy := y - mh * 0.5 + 88 + int(i / float(cols)) * (card_h + 14)
			var box := Rect2(cx, cy, card_w, card_h)
			var selected := sim.mode == i
			actions["route" + str(i)] = box
			panel(box, Color("20343a") if selected else PANEL, 14, LIME if selected else (CYAN if i == Drive.DUEL else RIM))
			label("%02d" % (i + 1), box.position.x + 12, box.position.y + 26, 15, CYAN if i == Drive.DUEL else LIME, true)
			label(Drive.BIOMES[int(row[3])].name.to_upper(), box.end.x - 12, box.position.y + 25, 9, CYAN, true, 1.0)
			label(str(row[0]).to_upper(), box.position.x + 12, box.position.y + 62, 22, WHITE, true)
			label(str(row[1]), box.position.x + 12, box.position.y + 88, 11, MUTED)
			if i == Drive.FREE:
				label("OPEN ROAD", box.position.x + 12, box.end.y - 20, 12, LIME, true)
			elif i == Drive.DUEL:
				label("PASS & PLAY", box.position.x + 12, box.end.y - 20, 12, CYAN, true)
			else:
				var st := int(game.stars_map.get(i, 0))
				for s_i in 3:
					star_shape(Vector2(box.position.x + 22 + s_i * 20, box.end.y - 25), 7.8, s_i < st)
			var dist_txt := "%d M" % int(row[2]) if int(row[2]) > 0 else "ENDLESS"
			if game.best.has(i) and i < Drive.FREE:
				dist_txt = "%.1fs" % float(game.best[i])
			label(dist_txt, box.end.x - 12, box.end.y - 20, 13, WHITE, true, 1.0)

		# Bottom options strip: Parking Bays + Difficulty + Weather + Free Biome
		var sy := y + mh * 0.5 - 78
		for p_i in Drive.PARK_STAGES.size():
			button("parkstage" + str(p_i), Rect2(x - mw * 0.5 + 30 + p_i * 158, sy, 148, 44), str(Drive.PARK_STAGES[p_i].name).to_upper(), sim.mode == Drive.PARK and sim.park_stage == p_i, 12)
		button("difficulty", Rect2(x + mw * 0.5 - 600, sy, 166, 44), "DIFF: " + ["ROOKIE", "PRO", "MASTER"][sim.difficulty], false, 13)
		button("weather", Rect2(x + mw * 0.5 - 424, sy, 150, 44), "WX: " + ["CLEAR", "RAIN"][sim.weather], sim.weather == 1, 13)
		button("free_biome", Rect2(x + mw * 0.5 - 264, sy, 234, 44), "FREE: " + Drive.BIOMES[game.free_biome].name.to_upper(), false, 12)

	elif page == "badges":
		var bw := minf(w - 60.0, 1020.0)
		var bh := 560.0
		panel(Rect2(x - bw * 0.5, y - bh * 0.5, bw, bh), GLASS, 24, RIM)
		label("BADGES", x - bw * 0.5 + 34, y - bh * 0.5 + 56, 40, WHITE, true)
		label("◆ %d / %d UNLOCKED" % [game.badges.size(), Drive.BADGES.size()], x - bw * 0.5 + 204, y - bh * 0.5 + 52, 19, AMBER, true)
		button("back", Rect2(x + bw * 0.5 - 134, y - bh * 0.5 + 22, 102, 46), "DONE", true, 19)

		var cols := 4
		var cw := (bw - 68.0 - (cols - 1) * 12.0) / float(cols)
		var ch := 134.0
		for i in Drive.BADGES.size():
			var bd: Dictionary = Drive.BADGES[i]
			var bx := x - bw * 0.5 + 34 + (i % cols) * (cw + 12)
			var by := y - bh * 0.5 + 94 + int(i / float(cols)) * (ch + 14)
			var box := Rect2(bx, by, cw, ch)
			var unlocked: bool = game.badges.has(str(bd.id))
			panel(box, Color("243023") if unlocked else PANEL, 14, AMBER if unlocked else RIM)
			star_shape(Vector2(box.position.x + 28, box.position.y + 32), 14.0, unlocked, AMBER)
			label(str(bd.name).to_upper(), box.position.x + 52, box.position.y + 39, 17, WHITE if unlocked else MUTED, true)
			label(str(bd.desc), box.position.x + 16, box.position.y + 82, 12, MUTED)
			label("UNLOCKED" if unlocked else "LOCKED", box.end.x - 14, box.end.y - 16, 11, AMBER if unlocked else Color("475569"), true, 1.0)

	elif page == "settings":
		panel(Rect2(x - 390, y - 275, 780, 550), GLASS, 24, RIM)
		label("SETTINGS", x - 348, y - 216, 40, WHITE, true)
		button("back", Rect2(x + 240, y - 252, 110, 46), "DONE", true, 20)

		var tabs := ["DISPLAY", "CONTROLS", "AUDIO", "GAMEPLAY"]
		var stw := (700.0 - 18.0) / 4.0
		for i in 4:
			button("stab" + str(i), Rect2(x - 350 + i * (stw + 6), y - 184, stw, 40), tabs[i], settings_tab == i, 16)

		var rows := []
		match settings_tab:
			0:
				rows = [
					["quality", "GRAPHICS", ["LOW  (0.8× / 40 FPS)", "MEDIUM  (0.9× / 45 FPS)", "HIGH  (NATIVE / 60 FPS)"][game.quality]],
					["weather", "WEATHER", ["CLEAR SKY", "DYNAMIC RAIN"][sim.weather]],
					["show_fps", "FPS COUNTER", "ON" if game.show_fps else "OFF"],
					["free_biome", "FREE DRIVE MAP", Drive.BIOMES[game.free_biome].name.to_upper()],
				]
			1:
				rows = [
					["control_mode", "STEERING", ["TOUCH WHEEL", "LEFT / RIGHT ARROWS", "TILT / ACCELEROMETER"][game.control_mode]],
					["manual_gear", "TRANSMISSION", "MANUAL PADDLES" if sim.manual_gear else "AUTOMATIC"],
					["left_handed", "CONTROL LAYOUT", "LEFT-HANDED" if game.left_handed else "STANDARD"],
					["control_opacity", "HUD OPACITY", "%d%%" % roundi(game.control_opacity * 100)],
				]
			2:
				rows = [
					["vol_master", "MASTER AUDIO", "%d%%" % roundi(game.sound.master_vol * 100)],
					["vol_music", "SYNTHWAVE MUSIC", "%d%%" % roundi(game.sound.music_vol * 100)],
					["vol_engine", "ENGINE AUDIO", "%d%%" % roundi(game.sound.engine_vol * 100)],
					["vol_sfx", "SFX & SIRENS", "%d%%" % roundi(game.sound.sfx_vol * 100)],
				]
			_:
				rows = [
					["difficulty", "DIFFICULTY", ["ROOKIE", "PRO", "MASTER"][sim.difficulty]],
					["traffic_density", "TRAFFIC", ["LIGHT", "NORMAL", "HEAVY"][sim.traffic_density]],
					["haptics", "HAPTICS", "ON" if game.haptics else "OFF"],
					["shake_scale", "CAMERA SHAKE", ["OFF", "LOW (50%)", "FULL (100%)"][0 if game.shake_scale < 0.1 else (1 if game.shake_scale < 0.8 else 2)]],
					["reduce_flash", "REDUCE FLASH", "ON" if game.reduce_flash else "OFF"],
				]

		for i in rows.size():
			var r: Array = rows[i]
			var ry := y - 122 + i * 56
			label(r[1], x - 348, ry + 28, 17, MUTED, true)
			button(r[0], Rect2(x - 10, ry, 360, 44), r[2], false, 16)

		button("reset_profile", Rect2(x - 348, y + 204, 290, 44), "CONFIRM RESET?" if confirm_reset else "RESET PROGRESS", false, 17, confirm_reset)
		if game.control_mode == 2:
			button("calibrate_tilt", Rect2(x + 20, y + 204, 330, 44), "CALIBRATE TILT", true, 17)
		else:
			label("PIXEL 3A XL  •  ~%d FPS  •  OFFLINE" % roundi(game.fps_smooth), x + 348, y + 232, 14, LIME, true, 1.0)

	elif page in ["handoff", "duel_result"]:
		var swap := page == "handoff"
		var title := "DRIVER 1 WINS" if game.first_time < sim.elapsed else "DRIVER 2 WINS"
		if is_equal_approx(game.first_time, sim.elapsed):
			title = "DEAD HEAT"
		panel(Rect2(x - 320, y - 208, 640, 416), GLASS, 24, RIM)
		label("800 M  •  PASS & PLAY", x, y - 148, 18, CYAN, true, 0.5)
		label("PASS TO DRIVER 2" if swap else title, x, y - 76, 48, WHITE, true, 0.5)
		var times := "Driver 1   %.2f s  (%d hits)" % [game.first_time, game.first_collisions]
		if not swap:
			times += "\nDriver 2   %.2f s  (%d hits)" % [sim.elapsed, sim.collisions]
		label(times.split("\n")[0], x, y - 28, 21, MUTED, false, 0.5)
		if not swap:
			label(times.split("\n")[1], x, y + 4, 21, MUTED, false, 0.5)
		button("handoff" if swap else "again", Rect2(x - 240, y + 36, 480, 58), "START RUN 2" if swap else "REMATCH", true, 23)
		button("routes", Rect2(x - 240, y + 106, 480, 54), "MISSIONS", false, 21)

	elif page == "result":
		panel(Rect2(x - 320, y - 294, 640, 588), GLASS, 24, RIM)
		label(Drive.MODES[sim.mode][0].to_upper(), x, y - 240, 18, LIME, true, 0.5)
		label(sim.result.to_upper(), x, y - 180, 46, LIME if sim.won else ALERT, true, 0.5)
		for s_i in 3:
			star_shape(Vector2(x - 58 + s_i * 58, y - 130), 22.0, s_i < sim.stars)
		label("%.2f s  •  %d KM/H  •  %d NEAR  •  %d HITS" % [sim.elapsed, roundi(sim.max_speed_kmh), sim.near_misses, sim.collisions], x, y - 82, 15, MUTED, true, 0.5)
		var sub_info := "+%d CR EARNED  (+%d BONUS)" % [sim.reward, sim.bonus_credits]
		if game.last_daily_bonus > 0:
			sub_info += "  •  +%d DAILY!" % game.last_daily_bonus
		elif game.last_best_flag:
			sub_info += "  •  NEW BEST!"
		label(sub_info, x, y - 54, 17, AMBER if (game.last_daily_bonus > 0 or game.last_best_flag) else WHITE, true, 0.5)
		if sim.star_notes.size() > 0:
			label(" • ".join(sim.star_notes), x, y - 28, 12, CYAN, true, 0.5)
		if sim.new_badges.size() > 0:
			label("NEW BADGE UNLOCKED  (+%d)" % sim.new_badges.size(), x, y - 6, 13, AMBER, true, 0.5)
		var has_next: bool = sim.won and sim.mode < Drive.TAXI
		button("next_mode" if has_next else "again", Rect2(x - 248, y + 14, 496, 56), "NEXT MISSION" if has_next else "DRIVE AGAIN", true, 22)
		button("again", Rect2(x - 248, y + 80, 240, 52), "RETRY", false, 19)
		button("garage", Rect2(x + 8, y + 80, 240, 52), "GARAGE", false, 19)
		button("routes", Rect2(x - 248, y + 144, 240, 50), "MISSIONS", false, 19)
		button("title", Rect2(x + 8, y + 144, 240, 50), "TITLE", false, 19)
		label("Progress saved locally  •  Condition %d%%  •  Offline" % sim.condition, x, y + 238, 14, MUTED, false, 0.5)

	else: # pause
		panel(Rect2(x - 290, y - 278, 580, 556), GLASS, 24, RIM)
		label("DOCTRATE  /  DRIVING", x, y - 224, 17, LIME, true, 0.5)
		label("PAUSED", x, y - 156, 52, WHITE, true, 0.5)
		label("%s   •   %d CR   •   ★ %d" % [Drive.MODES[sim.mode][0], game.credits, game.total_stars()], x, y - 114, 18, MUTED, false, 0.5)
		button("resume", Rect2(x - 236, y - 82, 472, 60), "RESUME", true, 24)
		button("routes", Rect2(x - 236, y - 8, 228, 56), "MISSIONS", false, 20)
		button("garage", Rect2(x + 8, y - 8, 228, 56), "GARAGE", false, 20)
		button("settings", Rect2(x - 236, y + 62, 228, 56), "SETTINGS", false, 20)
		button("again", Rect2(x + 8, y + 62, 228, 56), "RESTART", false, 20)
		button("quality", Rect2(x - 236, y + 132, 472, 52), "GRAPHICS  /  " + ["LOW", "MEDIUM", "HIGH"][game.quality], false, 19)
		button("title", Rect2(x - 236, y + 196, 472, 48), "MAIN MENU", false, 18)
