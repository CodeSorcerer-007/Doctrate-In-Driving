extends Control

const Drive = preload("res://game/drive.gd")
const CitySim = preload("res://game/city_sim.gd")
const Vehicle = preload("res://game/vehicle.gd")

const MISSION_CATALOG := [
	["Highway",      "Coast traffic weave",       "SUNSET COAST", false],
	["City Turn",    "4-way junctions & signals", "CITY GRID",    true],
	["Lane Drive",   "Center lane through turns", "CITY GRID",    true],
	["Parking",      "Bay lot • Shift to P",      "CITY GRID",    true],
	["Fuel Saver",   "Coast in N & save fuel",    "CANYON GRID",  true],
	["Speed Rush",   "Hold 130 km/h for 7 s",     "NIGHT HWY",    false],
	["Time Trial",   "Beat the 29s ghost sprint", "CANYON HWY",   false],
	["Heavy Haul",   "Wide-turn cargo delivery",  "CANYON GRID",  true],
	["Hot Pursuit",  "Shake patrol on turns",     "NIGHT GRID",   true],
	["VIP Escort",   "Smooth turns & stops",      "CITY GRID",    true],
	["Free Drive",   "Open 2D city grid",         "CITY GRID",    true],
	["2P Duel",      "Pass & play ghost duel",    "SUNSET COAST", false],
	["Broken Brake", "No brakes! Shift N & turn", "CITY GRID",    true],
	["Drift King",   "Drift corners to 120 m",    "NIGHT GRID",   true],
]
const TITLE = preload("res://assets/BarlowCondensed-ExtraBoldItalic.ttf")
const TYPE = preload("res://assets/Barlow-SemiBold.ttf")

const LIME := Color("c2ff49")
const CYAN := Color("38bdf8")
const AMBER := Color("fbbf24")
const INK := Color("080d14")
const GLASS := Color("0a111ce6")
const PANEL := Color("141e2ce8")
const MUTED := Color("a9bbd0")
const ALERT := Color("ff5238")
const WHITE := Color.WHITE
const RIM := Color("ffffff3c")
const SPECULAR := Color("ffffff26")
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
var sliders := {} # id -> {rect, val, min, max}
var active_slider := ""
var active_slider_id := -999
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
	for i in 30:
		_rain_drops.append(Vector3(rng.randf(), rng.randf(), rng.randf_range(0.35, 0.95)))
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(layout)
	layout()

func _cb(col: Color) -> Color:
	# Colorblind-safe palette adaptation (Protanopia / Deuteranopia / Tritanopia)
	var cb: int = int(game.colorblind) if game else 0
	if cb == 0:
		return col
	if col.is_equal_approx(ALERT):
		return Color("e66101") if cb in [1, 2] else Color("dc267f")
	if col.is_equal_approx(LIME):
		return Color("60a5fa") if cb in [1, 2] else Color("38bdf8")
	if col.is_equal_approx(Color("22c55e")):
		return Color("38bdf8") if cb in [1, 2] else Color("2dd4bf")
	return col

func _device_tag() -> String:
	if not OS.has_feature("mobile"):
		return "DESKTOP • GLES3"
	var m := OS.get_model_name().strip_edges().to_upper()
	if m.is_empty():
		return "ANDROID • GLES3"
	return m.substr(0, 18)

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
	active_slider = ""
	active_slider_id = -999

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
	if page == "badges":
		game.backfill_badges()
	actions.clear()
	sliders.clear()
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
	pop_col = _cb(col)
	pop_until = Time.get_ticks_msec() + 1450

func _ca(col: Color) -> Color:
	var a: float = clampf(float(game.control_opacity), 0.55, 1.0) if game else 1.0
	return Color(col.r, col.g, col.b, col.a * a)

func _apply_slider(sid: String, px: float) -> void:
	if not sliders.has(sid):
		return
	var sdef: Dictionary = sliders[sid]
	var r: Rect2 = sdef.rect
	var frac := clampf((px - r.position.x) / maxf(1.0, r.size.x), 0.0, 1.0)
	var v: float = lerpf(float(sdef.min), float(sdef.max), frac)
	match sid:
		"sld_opacity":
			game.control_opacity = v
		"sld_master":
			game.sound.master_vol = v
			game.sound.apply_volumes()
		"sld_music":
			game.sound.music_vol = v
			game.sound.apply_volumes()
		"sld_engine":
			game.sound.engine_vol = v
			game.sound.apply_volumes()
		"sld_sfx":
			game.sound.sfx_vol = v
			game.sound.apply_volumes()
		"sld_ambience":
			game.sound.ambience_vol = v
			game.sound.apply_volumes()
		"sld_ui":
			game.sound.ui_vol = v
			game.sound.apply_volumes()

func act(id: String) -> void:
	game.sound.ui_click()
	match id:
		"play":
			game.begin(game.active_slot if game.active_slot >= 0 else sim.mode)
		"daily":
			game.begin(game.daily_mode())
		"resume":
			open("")
			if sim.result.is_empty() and sim.started:
				game.start_countdown(1.55)
		"back": back()
		"title": open("title")
		"routes", "garage", "pause", "settings", "badges": open(id)
		"again": game.begin(game.active_slot)
		"next_mode":
			var nxt: int = int(game.active_slot) + 1
			while nxt in [10, 11]:
				nxt += 1
			if nxt >= MISSION_CATALOG.size():
				nxt = 0
			game.begin(nxt)
		"handoff": game.begin(Drive.DUEL, true)
		"camera":
			game.set_cam_mode(game.cam_mode + 1)
			game.hints_done["cam"] = true
			tell(["CHASE CAMERA", "COCKPIT VIEW", "HOOD CAMERA"][game.cam_mode])
		"lights":
			if game.in_city:
				game.city_sim.headlights = not game.city_sim.headlights
				sim.headlights = game.city_sim.headlights
			else:
				sim.headlights = not sim.headlights
			tell("HEADLIGHTS ON" if sim.headlights else "HEADLIGHTS OFF")
		"sig_l":
			if game.in_city:
				game.city_sim.toggle_signal(-1)
			else:
				sim.toggle_signal(-1)
		"sig_r":
			if game.in_city:
				game.city_sim.toggle_signal(1)
			else:
				sim.toggle_signal(1)
		"horn":
			if game.in_city:
				game.city_sim.honk()
			else:
				sim.honk()
		"shift":
			if game.in_city:
				game.city_sim.cycle_prnd()
			elif absf(sim.speed) >= 1.2:
				tell("STOP TO CHANGE GEAR")
			else:
				sim.shift()
		"gear_up":
			if game.in_city:
				game.city_sim.shift_up()
			else:
				sim.shift_up()
		"gear_down":
			if game.in_city:
				game.city_sim.shift_down()
			else:
				sim.shift_down()
		"quality":
			game.set_quality((game.quality + 1) % 3)
			game.save_profile()
		"fps_cap":
			var ci: int = int(game.FPS_CAPS.find(game.fps_cap))
			game.fps_cap = int(game.FPS_CAPS[(ci + 1) % game.FPS_CAPS.size()])
			game.apply_display_pacing()
			game.save_profile()
		"vsync":
			game.vsync_enabled = not game.vsync_enabled
			game.apply_display_pacing()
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
			game.sync_career_to_city()
			game.save_profile()
		"difficulty":
			sim.difficulty = (sim.difficulty + 1) % 3
			game.sync_career_to_city()
			game.save_profile()
		"weather":
			sim.weather = (sim.weather + 1) % 2
			game.sync_career_to_city()
			game.rain_amt = 1.0 if sim.weather == 1 else 0.0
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
		"colorblind":
			game.colorblind = (game.colorblind + 1) % 4
			game.save_profile()
		"mute_all":
			game.sound.muted = not game.sound.muted
			game.sound.apply_volumes()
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
			game.sync_career_to_city()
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
				game.sync_career_to_city()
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
			elif id.begins_with("prnd_"):
				var gm := id.trim_prefix("prnd_").to_int()
				if game.in_city:
					game.city_sim.set_gear(gm)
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
					game.sync_career_to_city()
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
						game.sync_career_to_city()
						game.rebuild_player_mesh()
						game.check_badges(false)
						game.save_profile()
						tell("PURCHASED %s!" % str(Drive.VEHICLES[cid].name).to_upper())
			elif id.begins_with("vol_"):
				_cycle_vol(id.trim_prefix("vol_"))

func _repair_cost(missing: int) -> int:
	return 0 if missing <= 0 else maxi(10, int(ceilf(missing * 0.65)))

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
		game.sync_career_to_city()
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
	game.sync_career_to_city()
	game.save_profile()
	tell("UPGRADED TO LV %d!" % (lv + 1))

func _cycle_vol(bus: String) -> void:
	var steps := [0.0, 0.35, 0.70, 1.0]
	var cur: float = game.sound.master_vol
	if bus == "music": cur = game.sound.music_vol
	elif bus == "engine": cur = game.sound.engine_vol
	elif bus == "sfx": cur = game.sound.sfx_vol
	elif bus == "ambience": cur = game.sound.ambience_vol
	elif bus == "ui": cur = game.sound.ui_vol
	var next_v := 0.0
	for sv in steps:
		if float(sv) > cur + 0.05:
			next_v = float(sv)
			break
	if bus == "master": game.sound.master_vol = next_v
	elif bus == "music": game.sound.music_vol = next_v
	elif bus == "engine": game.sound.engine_vol = next_v
	elif bus == "sfx": game.sound.sfx_vol = next_v
	elif bus == "ambience": game.sound.ambience_vol = next_v
	else: game.sound.ui_vol = next_v
	game.sound.apply_volumes()
	game.save_profile()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE, KEY_P: back()
			KEY_R:
				if page in ["", "pause", "result", "duel_result"]: act("again")
			KEY_M:
				if page != "routes": open("routes")
				else: back()
			KEY_C:
				if page == "": act("camera")
			KEY_L:
				if page == "": act("lights")
			KEY_Q:
				if page == "": act("sig_l")
			KEY_E:
				if page == "": act("sig_r")
			KEY_B:
				if page == "": act("horn")
			KEY_G:
				if page == "": act("shift")
			KEY_1:
				if page == "" and game.in_city: game.city_sim.set_gear(CitySim.GEAR_P)
			KEY_2:
				if page == "" and game.in_city: game.city_sim.set_gear(CitySim.GEAR_R)
			KEY_3:
				if page == "" and game.in_city: game.city_sim.set_gear(CitySim.GEAR_N)
			KEY_4:
				if page == "" and game.in_city: game.city_sim.set_gear(CitySim.GEAR_D)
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
		if id == active_slider_id:
			active_slider = ""
			active_slider_id = -999
			game.save_profile()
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

	# Interactive draggable slider hit test first
	for sid in sliders:
		var sr: Rect2 = sliders[sid].rect
		if sr.grow(10.0).has_point(p):
			active_slider = sid
			active_slider_id = id
			_apply_slider(sid, p.x)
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

	if game.control_mode == 0 and wheel.distance_to(p) < 128.0 and not fingers.values().has("wheel"):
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
	if id == active_slider_id and not active_slider.is_empty():
		_apply_slider(active_slider, p.x)
		return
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

func panel(box: Rect2, bg: Color, radius := 12, border := Color.TRANSPARENT, gloss := false) -> void:
	var key := "%s|%d|%s" % [bg, radius, border]
	if styles.size() > 160:
		styles.clear()
	if not styles.has(key):
		var st := StyleBoxFlat.new()
		st.bg_color = bg
		st.set_corner_radius_all(radius)
		st.border_color = border
		st.set_border_width_all(1 if border.a > 0.0 else 0)
		styles[key] = st
	draw_style_box(styles[key], box)
	if gloss and box.size.x > 40.0 and box.size.y > 26.0:
		line(Vector2(box.position.x + radius, box.position.y + 1.5), Vector2(box.end.x - radius, box.position.y + 1.5), SPECULAR, 1.0)

func label(msg: String, x: float, y: float, sz: int, col := WHITE, bold := false, align := 0.0) -> void:
	var font: Font = TITLE if bold else TYPE
	var px := x - align * font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	draw_string(font, Vector2(px, y), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

func line(a: Vector2, b: Vector2, col: Color, thickness := 2.0) -> void:
	draw_line(a, b, col, thickness, true)

func poly(verts: PackedVector2Array, col: Color) -> void:
	draw_colored_polygon(verts, col)

func star_shape(center: Vector2, r: float, filled: bool, fill_col := LIME) -> void:
	var fc := _cb(fill_col)
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + float(i) * TAU / 10.0
		var rr := r if i % 2 == 0 else r * 0.44
		pts.append(center + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, fc if filled else Color("3a4756"))

func _draw() -> void:
	if not game:
		return
	actions.clear()
	sliders.clear()
	if page == "" and game.cam_mode == 1:
		dash()
	if page != "":
		menu()
	else:
		driving()
	if page == "" and game.cam_flash > 0.02 and not game.reduce_flash:
		draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.99, 0.92, game.cam_flash * 0.52))
	if Time.get_ticks_msec() < pop_until and page == "":
		var frac := clampf(float(pop_until - Time.get_ticks_msec()) / 1450.0, 0.0, 1.0)
		var py := h * 0.25 - (1.0 - frac) * 18.0
		panel(Rect2(w * 0.5 - 180, py - 24, 360, 44), Color(INK.r, INK.g, INK.b, 0.90 * frac), 22, Color(pop_col.r, pop_col.g, pop_col.b, frac), true)
		label(pop_msg, w * 0.5, py + 6, 19, Color(pop_col.r, pop_col.g, pop_col.b, frac), true, 0.5)
	if Time.get_ticks_msec() < toast_until:
		var ty := 194.0 if (game.in_city and page == "") else (142.0 if game.show_fps else 114.0)
		panel(Rect2(w * 0.5 - 175, ty, 350, 38), Color(INK.r, INK.g, INK.b, 0.92), 19, RIM, true)
		label(toast, w * 0.5, ty + 26, 16, _cb(LIME), true, 0.5)

func driving() -> void:
	var kmh := absf(sim.speed) * 3.6
	var lh: bool = bool(game.left_handed)
	var accent := _cb(LIME)
	var alert_c := _cb(ALERT)

	# Soft cinematic edge vignette at high speed
	if kmh > 110.0:
		var va := clampf((kmh - 110.0) / 95.0, 0.0, 1.0) * 0.24
		draw_rect(Rect2(0, 0, 36, h), Color(0, 0, 0, va))
		draw_rect(Rect2(w - 36, 0, 36, h), Color(0, 0, 0, va))

	# Speed lines + cyan slipstream / lime-gold nitro streaks
	if kmh > 125.0 or sim.slipstream > 0.25 or sim.nitro_active:
		var str_v := maxf(clampf((kmh - 125.0) / 70.0, 0.0, 1.0), maxf(sim.slipstream * 0.72, 0.85 if sim.nitro_active else 0.0))
		var sc: Color = accent if sim.nitro_active else (CYAN if (sim.slipstream > 0.35 and kmh <= 150.0) else WHITE)
		for i in 14:
			var ang := float(i) * TAU / 14.0 + sin(game.time_sec * 16.0 + i) * 0.07
			var dir := Vector2(cos(ang), sin(ang))
			var center := Vector2(w * 0.5, h * 0.5)
			var r0 := minf(w, h) * 0.50
			var r1 := maxf(w, h) * 0.72
			line(center + dir * r0, center + dir * r1, Color(sc.r, sc.g, sc.b, 0.17 * str_v), 2.0)

	# Pursuit flashing red/blue edge alert
	if sim.mode == Drive.PURSUIT:
		var prox := clampf(1.0 - sim.police_gap / 36.0, 0.0, 1.0)
		if prox > 0.08:
			var flash := sin(game.time_sec * 14.0)
			var pcol := Color(alert_c.r, alert_c.g, alert_c.b, prox * 0.26) if flash > 0.0 else Color(0.12, 0.45, 1.0, prox * 0.26)
			draw_rect(Rect2(0, 0, 24, h), pcol)
			draw_rect(Rect2(w - 24, 0, 24, h), pcol)

	if sim.impact > 0.60:
		draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.14, 0.04, (sim.impact - 0.60) * 0.48))

	# Mission card top-left (supports both Highway Rail & 2D City Grid missions!)
	var in_c: bool = bool(game.in_city)
	var cs: CitySim = game.city_sim
	var slot_i := clampi(int(game.active_slot), 0, MISSION_CATALOG.size() - 1)
	var title: String = str(MISSION_CATALOG[slot_i][0]).to_upper()
	var sub: String = str(MISSION_CATALOG[slot_i][1])
	var remaining := ""
	var prog := 0.0
	if in_c:
		var nj := cs.next_junction()
		if cs.mode == CitySim.M_PARK:
			remaining = "%.1f M" % float(nj.dist)
			prog = clampf(1.0 - float(nj.dist) / 60.0, 0.05, 1.0)
			if cs.park_aligned:
				sub = "ALIGNED — SHIFT TO P!"
			elif cs.park_requires_rev and not cs.park_reversed:
				sub = "Pass bay, shift R & BACK IN"
			else:
				sub = "Ease into glowing bay"
		elif cs.mode == CitySim.M_DRIFT:
			remaining = "%d / %d M" % [roundi(cs.drift_total), roundi(cs.drift_target)]
			prog = clampf(cs.drift_total / maxf(1.0, cs.drift_target), 0.05, 1.0)
			sub = "Drift %d m chain!" % roundi(cs.drift_chain) if cs.drift_chain > 2.0 else "Hold HB + turn at junctions"
		elif cs.mode == CitySim.M_FREE_CITY:
			remaining = Drive.BIOMES[cs.biome].name.to_upper()
			prog = 1.0
			sub = "Open 2D city grid"
		else:
			remaining = "%d / %d" % [cs.completed_turns, cs.target_turns]
			prog = clampf(float(cs.completed_turns) / maxf(1.0, float(cs.target_turns)), 0.05, 1.0)
			if cs.mode == CitySim.M_BROKEN_BRAKE:
				sub = "NO BRAKES! Shift N & steer"
			elif cs.mode == CitySim.M_FUEL:
				sub = "Fuel %d%% • Coast in N" % int(cs.fuel * 100)
			elif cs.mode == CitySim.M_VIP:
				sub = "Comfort %d%% • Smooth turns" % int(cs.comfort)
			elif cs.mode == CitySim.M_HEAVY:
				sub = "Cargo %d%% • Wide turns" % int(cs.cargo_hp)
			elif cs.mode == CitySim.M_PURSUIT:
				sub = "Patrol %d m • Make sharp turns!" % int(cs.police_gap)
			else:
				sub = "%d Perfect • %d Red viol." % [cs.perfect_turns, cs.red_violations]
		if cs.impact > 0.0:
			sub = "Impact! Condition %d%%" % cs.condition
	else:
		var goal := sim.goal_distance()
		remaining = "%d M" % maxi(0, ceili(goal - sim.s))
		prog = minf(1.0, sim.s / maxf(1.0, goal)) if goal > 0.0 else 1.0
		match sim.mode:
			Drive.CLOCK: sub = "%.1f s left" % maxf(0.0, 29.0 - sim.elapsed)
			Drive.SPEED: sub = "130 km/h   %.1f / 7 s" % sim.streak
			Drive.FREE: remaining = Drive.BIOMES[sim.biome].name.to_upper()
			Drive.DUEL: sub = "Driver %d • %s" % [2 if game.first_time > 0.0 else 1, "Beat P1 ghost!" if game.first_time > 0.0 else "%.2f s" % sim.elapsed]
		if sim.impact > 0.0:
			sub = "Impact!  Condition %d%%" % sim.condition

	var route := Rect2(PAD, 22, 344, 86)
	actions["routes"] = route
	panel(route, GLASS, 14, RIM, true)
	panel(Rect2(PAD + 12, 36, 48, 48), accent, 10)
	var flag := Vector2(PAD + 26, 49)
	line(flag, flag + Vector2(0, 24), INK, 2.5)
	for i in 4:
		for j in 3:
			if (i + j) % 2 == 0:
				draw_rect(Rect2(flag.x + i * 5, flag.y + j * 5, 5, 5), INK)
	label(title, PAD + 74, 58, 26, WHITE, true)
	label(remaining, PAD + 326, 56, 17, accent, true, 1.0)
	label(sub, PAD + 74, 83, 13, MUTED)
	panel(Rect2(PAD + 12, 96, 318, 4), Color("334155"), 2)
	panel(Rect2(PAD + 12, 96, maxf(12.0, 318.0 * prog), 4), accent, 2)

	var badge_y := 120.0
	if in_c:
		var nj2 := cs.next_junction()
		if cs.mode != CitySim.M_PARK and cs.mode != CitySim.M_FREE_CITY and float(nj2.dist) < 95.0:
			var turn_v: int = int(nj2.turn)
			var st2: int = int(nj2.state)
			var bcol := _cb(Color("22c55e")) if st2 == 0 else (AMBER if st2 == 1 else _cb(ALERT))
			var sig_match := (turn_v == 0) or (cs.signal_dir == turn_v)
			# Prominent Dr. Driving-style Junction Turn Banner!
			var tb := Rect2(w * 0.5 - 122, 136 if game.show_fps else 108, 244, 48)
			panel(tb, Color(INK.r, INK.g, INK.b, 0.90), 16, bcol, true)
			label("%s  •  %d M" % [str(nj2.label), roundi(float(nj2.dist))], tb.get_center().x, tb.position.y + 24, 20, bcol, true, 0.5)
			var hint_t: String = "BLINKER ON ✓" if (sig_match and turn_v != 0) else (("LEFT BLINKER" if turn_v < 0 else "RIGHT BLINKER") if turn_v != 0 else str(["GREEN", "AMBER", "RED — STOP"][st2]))
			label(hint_t, tb.get_center().x, tb.position.y + 41, 10, accent if (sig_match and turn_v != 0) else (AMBER if st2 == 1 else (alert_c if st2 == 2 else MUTED)), true, 0.5)
		if cs.drift_active:
			_mini_bar(Rect2(PAD, badge_y, 240, 28), "DRIFT %dM" % roundi(cs.drift_chain), clampf(cs.drift_chain / 45.0, 0.1, 1.0), CYAN)
			badge_y += 36.0
		if cs.brake_failed:
			panel(Rect2(PAD, badge_y, 240, 28), Color("dc2626ea"), 14, AMBER, true)
			label("BRAKE FAILURE • SHIFT N", PAD + 14, badge_y + 19, 12, WHITE, true)
			badge_y += 36.0
		if not cs.sub_kind.is_empty() and not cs.sub_done:
			var slbl := "BLINKER" if cs.sub_kind == "signal" else ("DRIFT %dM" % roundi(cs.sub_goal) if cs.sub_kind == "drift" else "LANE %dM" % roundi(cs.sub_goal))
			_mini_bar(Rect2(PAD, badge_y, 240, 28), slbl, cs.sub_prog / maxf(1.0, cs.sub_goal), AMBER)
			badge_y += 36.0
	elif sim.has_intersections():
		var inter := sim.next_intersection_ahead()
		if not inter.is_empty() and float(inter.dist) < 110.0:
			var st: int = int(inter.state)
			var lbox := Rect2(PAD, badge_y, 118, 34)
			panel(lbox, GLASS, 17, RIM, true)
			for c_i in 3:
				var cx := lbox.position.x + 22 + c_i * 26
				var on := (c_i == 0 and st == 2) or (c_i == 1 and st == 1) or (c_i == 2 and st == 0)
				var base: Color = [_cb(ALERT), AMBER, _cb(Color("22c55e"))][c_i]
				draw_circle(Vector2(cx, lbox.get_center().y), 7.5, base if on else Color("28303b"), true, -1, true)
			label(["GO", "AM", "RD"][st], lbox.end.x - 12, badge_y + 22, 11, WHITE, true, 1.0)
			badge_y += 42.0

	if sim.mode == Drive.ECO and game.cam_mode != 1:
		_mini_bar(Rect2(PAD, badge_y, 206, 28), "FUEL", sim.fuel, accent if sim.fuel > 0.25 else alert_c)
		badge_y += 36.0
	elif sim.mode == Drive.TAXI:
		_mini_bar(Rect2(PAD, badge_y, 206, 28), "COMFORT", sim.comfort * 0.01, CYAN if sim.comfort > 50.0 else alert_c)
		badge_y += 36.0
	elif sim.mode == Drive.TRUCK:
		_mini_bar(Rect2(PAD, badge_y, 206, 28), "CARGO", sim.cargo_hp * 0.01, AMBER if sim.cargo_hp > 45.0 else alert_c)
		badge_y += 36.0
	if sim.slipstream > 0.08:
		_mini_bar(Rect2(PAD, badge_y, 206, 28), "DRAFT", sim.slipstream, CYAN)
		badge_y += 36.0

	# Visual audio-cue caption badge for hearing accessibility!
	if Time.get_ticks_msec() < int(game.sound_cue_until) and not str(game.sound_cue).is_empty():
		panel(Rect2(PAD, badge_y, 178, 28), Color(INK.r, INK.g, INK.b, 0.88), 14, AMBER)
		label("♪ " + str(game.sound_cue), PAD + 12, badge_y + 19, 12, AMBER, true)

	# Live panoramic rear-view mirror + sculpted wing mirror housings on cockpit A-pillars
	var mirror_box := Rect2(w * 0.5 - 182, 22, 364, 76)
	panel(mirror_box.grow(5), INK, 12, Color("64748b"))
	mirror_region(mirror_box, 0.20, 0.60)
	if game.cam_mode == 1:
		for k in [-1, 1]:
			var wing := Rect2(28 if k < 0 else w - 192, h * 0.61 - 122, 164, 82)
			# Stalk connecting wing mirror to A-pillar edge
			var stalk_x := wing.position.x - 18.0 if k < 0 else wing.end.x + 18.0
			line(Vector2(wing.get_center().x + k * 78.0, wing.end.y - 12.0), Vector2(stalk_x, wing.end.y + 8.0), Color("161c24"), 12.0)
			panel(wing.grow(6), Color("161c24"), 16, Color("475569"))
			mirror_region(wing, 0.72 if k < 0 else 0.0, 0.28)

	if game.show_fps:
		panel(Rect2(w * 0.5 - 82, 108, 164, 24), Color(INK.r, INK.g, INK.b, 0.82), 12, RIM)
		label("%d FPS • %.1fms" % [roundi(game.fps_smooth), game.frame_ms_smooth], w * 0.5, 125, 12, accent, true, 0.5)

	# Top-right circular buttons: Pause, Camera, Headlights
	var top_btns := [["pause", 0], ["camera", 1], ["lights", 2]]
	for pair in top_btns:
		var p := Vector2(w - PAD - 30 - pair[1] * 72, 54)
		actions[pair[0]] = Rect2(p - Vector2(32, 32), Vector2(64, 64))
		draw_circle(p, 29, GLASS, true, -1, true)
		draw_circle(p, 29, accent if (pair[0] == "lights" and sim.headlights) else RIM, false, 1.5, true)
		if pair[0] == "pause":
			for j in [-1, 1]:
				panel(Rect2(p.x + 6 * j - 3.2, p.y - 10, 6.4, 20), WHITE, 2)
		elif pair[0] == "camera":
			panel(Rect2(p.x - 13, p.y - 8, 26, 17), WHITE, 4)
			panel(Rect2(p.x - 6, p.y - 12, 12, 6), WHITE, 2)
			draw_circle(p + Vector2(0, 1), 6, INK, true, -1, true)
			draw_circle(p + Vector2(0, 1), 3.6, accent if game.cam_mode == 1 else WHITE, true, -1, true)
		else:
			draw_circle(p + Vector2(-4, 0), 8, accent if sim.headlights else MUTED, true, -1, true)
			for j in [-1, 0, 1]:
				line(p + Vector2(6, j * 5), p + Vector2(14, j * 6), accent if sim.headlights else MUTED, 2.0)

	if game.in_city:
		draw_city_minimap(Rect2(w - PAD - 144, 98, 144, 156))
	else:
		draw_minimap(Rect2(w - PAD - 128, 98, 128, 154))

	if game.control_mode == 0:
		steering_wheel()
	elif game.control_mode == 1:
		steer_arrows()
	else:
		tilt_badge()

	var util_y := h - 78.0
	var util_x := (w - 462.0) if lh else (290.0 if game.control_mode == 0 else 282.0)
	var blink := sin(game.time_sec * 8.5) > 0.0
	for pair in [["sig_l", "◄", sim.signal_dir < 0 and blink], ["horn", "H", false], ["sig_r", "►", sim.signal_dir > 0 and blink]]:
		var ub := Rect2(util_x, util_y, 50, 48)
		actions[pair[0]] = ub
		panel(ub, _ca(AMBER if pair[2] else GLASS), 14, _ca(RIM), true)
		label(pair[1], ub.get_center().x, ub.get_center().y + 7, 19, _ca(INK if pair[2] else WHITE), true, 0.5)
		util_x += 58.0

	pedal(pedal_b, brake, false)
	pedal(pedal_a, gas, true)

	actions["hbrake"] = btn_hbrake
	panel(btn_hbrake, _ca(alert_c if hbrake else GLASS), 14, _ca(alert_c if hbrake else RIM), true)
	label("HB", btn_hbrake.get_center().x, btn_hbrake.get_center().y + 7, 19, _ca(WHITE), true, 0.5)

	var show_nitro: bool = not bool(sim.vspec().truck) and (
		(cs.mode not in [CitySim.M_PARK, CitySim.M_FUEL, CitySim.M_VIP]) if in_c else (sim.mode not in [Drive.PARK, Drive.ECO, Drive.TAXI])
	)
	if show_nitro:
		actions["nitro"] = btn_nitro
		panel(btn_nitro, _ca(accent if sim.nitro_active else GLASS), 14, _ca(accent if sim.nitro > 0.15 else RIM), true)
		panel(Rect2(btn_nitro.position.x + 10, btn_nitro.end.y - 11, (btn_nitro.size.x - 20) * sim.nitro, 5), _ca(INK if sim.nitro_active else accent), 2)
		label("NITRO", btn_nitro.get_center().x, btn_nitro.get_center().y + 4, 17, _ca(INK if sim.nitro_active else WHITE), true, 0.5)

	var shift_x := 268.0 if lh else (w - 332.0)
	if game.in_city:
		# Authentic 4-position Dr. Driving-style P / R / N / D vertical automotive shifter!
		var p_box := Rect2(shift_x, h - 194, 62, 168)
		panel(p_box, _ca(GLASS), 18, _ca(accent if game.city_sim.park_aligned else RIM), true)
		var labels_prnd := ["P", "R", "N", "D"]
		for j in 4:
			var g_rect := Rect2(p_box.position + Vector2(6, 6 + j * 39), Vector2(50, 36))
			actions["prnd_" + str(j)] = g_rect
			var active: bool = int(game.city_sim.gear_mode) == j
			var hi := AMBER if (j == 0 and game.city_sim.park_aligned) else (accent if active else Color.TRANSPARENT)
			if active or (j == 0 and game.city_sim.park_aligned):
				panel(g_rect, _ca(hi), 11)
			label(labels_prnd[j], g_rect.get_center().x, g_rect.get_center().y + 7, 19, _ca(INK if (active or (j == 0 and game.city_sim.park_aligned)) else MUTED), true, 0.5)
		actions["shift"] = p_box
	else:
		var shift := Rect2(shift_x, h - 122, 64, 92)
		actions["shift"] = shift
		panel(shift, _ca(GLASS), 20, _ca(RIM), true)
		for j in 2:
			var active := sim.reverse == (j == 1)
			if active:
				panel(Rect2(shift.position + Vector2(6, 6 + j * 40), Vector2(52, 39)), _ca(accent), 14)
			label("D" if j == 0 else "R", shift.get_center().x, h - 89 + j * 40, 24, _ca(INK if active else MUTED), true, 0.5)

	if sim.manual_gear:
		var gm_y := h - 294.0 if game.in_city else h - 222.0
		var gp_y := h - 246.0 if game.in_city else h - 174.0
		var gm_box := Rect2(shift_x, gm_y, 64, 42)
		var gp_box := Rect2(shift_x, gp_y, 64, 42)
		actions["gear_up"] = gm_box
		actions["gear_down"] = gp_box
		panel(gm_box, _ca(GLASS), 12, _ca(CYAN), true)
		panel(gp_box, _ca(GLASS), 12, _ca(RIM), true)
		label("+", gm_box.get_center().x, gm_box.get_center().y + 8, 24, _ca(CYAN), true, 0.5)
		label("−", gp_box.get_center().x, gp_box.get_center().y + 8, 24, _ca(WHITE), true, 0.5)

	if game.cam_mode != 1:
		speed_panel()

	# First-run micro-hints (clear of NITRO button & right wing mirror!)
	if sim.elapsed < 12.0 and game.countdown <= 0.0:
		if not game.hints_done.get("gas", false):
			label("HOLD GAS", pedal_a.get_center().x, pedal_a.position.y - 4 if actions.has("nitro") else pedal_a.position.y - 14, 10 if actions.has("nitro") else 12, accent, true, 0.5)
		elif not game.hints_done.get("steer", false):
			label("DRAG WHEEL" if game.control_mode == 0 else "STEER", wheel.x, wheel.y - 126, 13, accent, true, 0.5)
		elif not game.hints_done.get("nitro", false) and actions.has("nitro") and sim.speed > 18.0:
			if game.cam_mode != 1:
				label("BOOST!", btn_nitro.get_center().x, btn_nitro.position.y - 10, 13, CYAN, true, 0.5)
			else:
				label("NITRO READY", w * 0.5, h * 0.56 - 24, 13, CYAN, true, 0.5)
		elif not game.hints_done.get("cam", false) and sim.elapsed > 4.0:
			label("CAM", w - PAD - 102, 102, 12, MUTED, true, 0.5)

	if game.countdown > 0.0:
		var ci := int(ceilf(game.countdown / 0.55))
		var txt := "GO!" if ci <= 0 else str(ci)
		panel(Rect2(w * 0.5 - 88, h * 0.5 - 64, 176, 128), Color(INK.r, INK.g, INK.b, 0.88), 24, accent, true)
		label(txt, w * 0.5, h * 0.5 + 26, 72, accent, true, 0.5)

func _mini_bar(box: Rect2, title: String, frac: float, col: Color) -> void:
	panel(box, GLASS, 14, RIM, true)
	label(title, box.position.x + 13, box.position.y + 19, 11, col, true)
	var bx := box.position.x + 96
	var bw := box.size.x - 108
	panel(Rect2(bx, box.position.y + 9, bw, 10), Color("334155"), 5)
	panel(Rect2(bx, box.position.y + 9, maxf(4.0, bw * clampf(frac, 0.0, 1.0)), 10), col, 5)

func draw_city_minimap(box: Rect2) -> void:
	# Real 2D City Grid Radar showing surrounding 72m avenues, neon route path, traffic, barricades & P bay!
	panel(box, Color(INK.r, INK.g, INK.b, 0.86), 14, RIM, true)
	label("CITY GPS", box.position.x + 11, box.position.y + 18, 10, CYAN, true)
	var cs: CitySim = game.city_sim
	var center := Vector2(box.get_center().x, box.position.y + 88.0)
	var sc := 0.82 # pixels per meter (~150m visible span)
	var accent := _cb(LIME)
	var cell_x := int(roundf(cs.wx / CitySim.GRID))
	var cell_z := int(roundf(cs.wz / CitySim.GRID))

	# Draw grid streets
	for g_off in range(-2, 3):
		var rx := center.x + (float(cell_x + g_off) * CitySim.GRID - cs.wx) * sc
		if rx > box.position.x + 6 and rx < box.end.x - 6:
			line(Vector2(rx, box.position.y + 22), Vector2(rx, box.end.y - 8), Color("334155"), 9.0)
		var rz := center.y + (float(cell_z + g_off) * CitySim.GRID - cs.wz) * sc
		if rz > box.position.y + 24 and rz < box.end.y - 8:
			line(Vector2(box.position.x + 6, rz), Vector2(box.end.x - 6, rz), Color("334155"), 9.0)

	# Glowing neon route line across upcoming junctions!
	if not cs.route_nodes.is_empty() and cs.route_idx < cs.route_nodes.size():
		var pts := [center]
		for k in range(cs.route_idx, mini(cs.route_nodes.size(), cs.route_idx + 3)):
			var nd: Vector2i = cs.route_nodes[k]
			var px := clampf(center.x + (float(nd.x) * CitySim.GRID - cs.wx) * sc, box.position.x + 8, box.end.x - 8)
			var pz := clampf(center.y + (float(nd.y) * CitySim.GRID - cs.wz) * sc, box.position.y + 24, box.end.y - 10)
			pts.append(Vector2(px, pz))
		for k in pts.size() - 1:
			line(pts[k], pts[k + 1], accent, 2.8)
		# Next junction traffic light dot
		var nj := cs.next_junction()
		var lc := _cb(Color("22c55e")) if int(nj.state) == 0 else (AMBER if int(nj.state) == 1 else _cb(ALERT))
		if pts.size() > 1:
			draw_circle(pts[1], 4.5, lc, true, -1, true)

	# Construction barricades (amber squares)
	for b in cs.barricades:
		var bx := center.x + (float(b.x) - cs.wx) * sc
		var bz := center.y + (float(b.z) - cs.wz) * sc
		if box.grow(-10).has_point(Vector2(bx, bz)):
			draw_rect(Rect2(bx - 3, bz - 3, 6, 6), AMBER)

	# Parking bay P marker
	if cs.mode == CitySim.M_PARK:
		var pbx := clampf(center.x + (cs.park_pos.x - cs.wx) * sc, box.position.x + 12, box.end.x - 12)
		var pbz := clampf(center.y + (cs.park_pos.y - cs.wz) * sc, box.position.y + 26, box.end.y - 12)
		draw_rect(Rect2(pbx - 6, pbz - 6, 12, 12), accent if cs.park_aligned else CYAN)

	# City traffic cars
	for tc in cs.traffic:
		var tx := center.x + (float(tc.x) - cs.wx) * sc
		var tz := center.y + (float(tc.z) - cs.wz) * sc
		if box.grow(-10).has_point(Vector2(tx, tz)):
			draw_circle(Vector2(tx, tz), 2.5, Color("f4c41c") if str(tc.kind) == "taxi" else Color("cbd5e1"), true, -1, true)

	# Pursuit patrol pulsing X
	if cs.mode == CitySim.M_PURSUIT:
		var px := clampf(center.x + (cs.police_pos.x - cs.wx) * sc, box.position.x + 10, box.end.x - 10)
		var pz := clampf(center.y + (cs.police_pos.y - cs.wz) * sc, box.position.y + 24, box.end.y - 10)
		var pc := _cb(ALERT) if sin(game.time_sec * 16.0) > 0.0 else Color("3b82f6")
		line(Vector2(px - 4, pz - 4), Vector2(px + 4, pz + 4), pc, 2.2)
		line(Vector2(px + 4, pz - 4), Vector2(px - 4, pz + 4), pc, 2.2)

	# Player rotated chevron heading arrow
	draw_set_transform(center, cs.yaw)
	poly([Vector2(0, -7), Vector2(-5.0, 5.5), Vector2(0, 2.5), Vector2(5.0, 5.5)], accent)
	draw_set_transform(Vector2.ZERO)

func draw_minimap(box: Rect2) -> void:
	panel(box, Color(INK.r, INK.g, INK.b, 0.84), 14, RIM, true)
	label("GPS", box.position.x + 10, box.position.y + 17, 11, CYAN, true)
	var cx := box.get_center().x
	var py := box.end.y - 30.0
	var scale_z := 1.05
	var scale_x := 4.4
	var base_b := Drive.bend_for(sim.s, sim.biome)
	var accent := _cb(LIME)

	var last_pt := Vector2.ZERO
	for k in range(-2, 12):
		var ds := float(k) * 10.0
		var rx := cx + (Drive.bend_for(sim.s + ds, sim.biome) - base_b) * 0.35
		var ry := clampf(py - ds * scale_z, box.position.y + 22.0, box.end.y - 10.0)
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
				draw_rect(Rect2(gx + sim.park_target_x() * scale_x - 8, gy - 10, 16, 20), Color(accent.r, accent.g, accent.b, 0.55))
			else:
				line(Vector2(gx - 18, gy), Vector2(gx + 18, gy), accent, 3.0)

	# Next intersection signal bar
	if sim.has_intersections():
		var inter := sim.next_intersection_ahead()
		if not inter.is_empty() and float(inter.dist) < 115.0:
			var iy := py - float(inter.dist) * scale_z
			var st_col: Color = [_cb(Color("22c55e")), AMBER, _cb(ALERT)][int(inter.state)]
			line(Vector2(cx - 22, iy), Vector2(cx + 22, iy), st_col, 3.0)

	# Shape-coded Speed cameras (triangle!) for colorblind clarity
	if sim.mode in [Drive.SPEED, Drive.FREE, Drive.HIGHWAY]:
		for cs in Drive.SPEED_CAMS:
			var dc := float(cs) - sim.s
			if dc > -5.0 and dc < 115.0:
				var sx := cx + (Drive.bend_for(float(cs), sim.biome) - base_b) * 0.35 + 16.0
				var sy := py - dc * scale_z
				poly([Vector2(sx, sy - 5), Vector2(sx - 4.5, sy + 4), Vector2(sx + 4.5, sy + 4)], AMBER)

	# Traffic cars (diamond = taxi, rect = regular car)
	for car in sim.traffic:
		var ds := float(car.s) - sim.s
		if ds > -22.0 and ds < 110.0:
			var tx := clampf(cx + float(car.x) * scale_x + (Drive.bend_for(float(car.s), sim.biome) - base_b) * 0.35, box.position.x + 12, box.end.x - 12)
			var ty := clampf(py - ds * scale_z, box.position.y + 22, box.end.y - 10)
			if str(car.kind) == "taxi":
				poly([Vector2(tx, ty - 5), Vector2(tx + 4.5, ty), Vector2(tx, ty + 5), Vector2(tx - 4.5, ty)], Color("f4c41c"))
			else:
				draw_rect(Rect2(tx - 3, ty - 4.5, 6, 9), Color("cbd5e1"))

	# Ghost rival ring
	if game.ghost_car and game.ghost_car.visible:
		var gs_d: float = -game.ghost_car.position.z - sim.s
		if gs_d > -20.0 and gs_d < 110.0:
			var g_dx: float = game.ghost_car.position.x - Drive.bend_for(-game.ghost_car.position.z, sim.biome)
			draw_circle(Vector2(clampf(cx + g_dx * scale_x, box.position.x + 10, box.end.x - 10), clampf(py - gs_d * scale_z, box.position.y + 22, box.end.y - 10)), 4.5, CYAN, false, 2.0, true)

	# Pursuit patrol pulsing X
	if sim.mode == Drive.PURSUIT and sim.police_gap < 30.0:
		var p_col := _cb(ALERT) if sin(game.time_sec * 16.0) > 0.0 else Color("3b82f6")
		var pc := Vector2(cx + sim.police_x * scale_x, clampf(py + sim.police_gap * scale_z, box.position.y + 22, box.end.y - 10))
		line(pc + Vector2(-4.5, -4.5), pc + Vector2(4.5, 4.5), p_col, 2.5)
		line(pc + Vector2(4.5, -4.5), pc + Vector2(-4.5, 4.5), p_col, 2.5)

	# Player chevron
	var px := clampf(cx + sim.x * scale_x, box.position.x + 14, box.end.x - 14)
	poly([Vector2(px, py - 7), Vector2(px - 5.5, py + 5.5), Vector2(px, py + 2.5), Vector2(px + 5.5, py + 5.5)], accent)

func mirror_region(box: Rect2, start: float, fraction: float) -> void:
	var tex: Texture2D = game.mirror.get_texture()
	if not tex:
		return
	var src := Rect2(start * tex.get_width(), 0, fraction * tex.get_width(), tex.get_height())
	draw_texture_rect_region(tex, Rect2(box.position, Vector2(-box.size.x, box.size.y)), src)

func parking_guide() -> void:
	var box := Rect2(PAD, 124, 178, 196)
	var center := box.get_center()
	panel(box, GLASS, 16, RIM, true)
	var goal := sim.goal_distance()
	var tx := sim.park_target_x()
	var d_long := absf(sim.s - goal)
	var d_lat := absf(sim.x - tx)
	var rev_ok := (not sim.park_requires_reverse()) or sim.park_reversed
	var aligned := d_lat < 0.62 and d_long < 1.55 and absf(sim.yaw) < 0.22 and rev_ok
	var accent := _cb(LIME)
	var delta := clampf(sim.s - goal, -4.8, 4.8)
	var spot := center + Vector2(46, delta * 11.0)
	panel(Rect2(spot - Vector2(18, 40), Vector2(36, 80)), Color(accent.r, accent.g, accent.b, 0.34) if aligned else Color("38bdf833"), 4, accent if aligned else CYAN)
	line(spot - Vector2(14, 0), spot + Vector2(14, 0), accent if aligned else CYAN, 1.5)
	draw_set_transform(center + Vector2(46 + (sim.x - tx) * 11.0, 0), sim.yaw)
	panel(Rect2(-11, -24, 22, 48), WHITE, 5)
	panel(Rect2(-9, -15, 18, 8), INK, 2)
	panel(Rect2(-8, 8, 16, 6), INK, 2)
	draw_set_transform(Vector2.ZERO)
	var foot := "OK! STOP" if aligned else ("REV IN!" if (sim.park_requires_reverse() and not sim.park_reversed) else "%+.1fm" % (goal - sim.s))
	label(foot, box.position.x + 14, box.end.y - 12, 15, accent if aligned else (AMBER if not rev_ok else MUTED), true)

func steering_wheel() -> void:
	var accent := _cb(LIME)
	draw_set_transform(wheel, sim.steering * 1.22)
	var o := Vector2.ZERO
	draw_circle(o, 118, _ca(Color("03091242")), true, -1, true)
	draw_arc(o, 107, 0, TAU, 48, _ca(Color("090c11")), 32, true)
	draw_arc(o, 107, 0, TAU, 48, _ca(Color("343d48")), 25, true)
	draw_arc(o, 106, 0, TAU, 48, _ca(Color("161d26")), 19, true)
	draw_arc(o, 106, -PI * 0.5 - 0.07, -PI * 0.5 + 0.07, 8, _ca(accent), 25, true)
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
		line(Vector2(k * 16, -6), Vector2(0, 8), _ca(accent), 5)
	draw_set_transform(Vector2.ZERO)

func steer_arrows() -> void:
	var accent := _cb(LIME)
	for pair in [[btn_left, "◄", steer < -0.1], [btn_right, "►", steer > 0.1]]:
		var b: Rect2 = pair[0]
		panel(b, _ca(accent if pair[2] else GLASS), 22, _ca(accent if pair[2] else RIM), true)
		label(pair[1], b.get_center().x, b.get_center().y + 18, 52, _ca(INK if pair[2] else WHITE), true, 0.5)

func tilt_badge() -> void:
	var accent := _cb(LIME)
	var bx := w - PAD - 220.0 if bool(game.left_handed) else PAD
	var b := Rect2(bx, h - 126, 220, 62)
	panel(b, _ca(GLASS), 20, _ca(RIM), true)
	label("TILT STEER", b.get_center().x, b.position.y + 23, 13, _ca(MUTED), true, 0.5)
	var mid := b.get_center().x
	panel(Rect2(mid - 80, b.position.y + 38, 160, 8), _ca(Color("334155")), 4)
	draw_circle(Vector2(mid + sim.steering * 72.0, b.position.y + 42), 9, _ca(accent), true, -1, true)

func pedal(rect: Rect2, held: bool, throttle: bool) -> void:
	var center := rect.get_center() + Vector2(0, 5 if held else 0)
	draw_set_transform(center, 0.10 if throttle else -0.08)
	var sz := Vector2(86, 166) if throttle else Vector2(92, 108)
	var box := Rect2(-sz * 0.5, sz)
	var metal := _cb(LIME) if throttle else Color("ccd3d8")
	if held:
		metal = WHITE if throttle else _cb(ALERT)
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

func _gear_label() -> String:
	if game.in_city:
		var gm: int = int(game.city_sim.gear_mode)
		if gm == CitySim.GEAR_P: return "P"
		if gm == CitySim.GEAR_R: return "R"
		if gm == CitySim.GEAR_N: return "N"
		return "D%d" % game.city_sim.gear
	return "R" if sim.reverse else "D%d" % sim.gear

func speed_panel() -> void:
	var x := w * 0.5
	var y := h - 20.0
	var accent := _cb(LIME)
	var alert_c := _cb(ALERT)
	panel(Rect2(x - 134, y - 82, 268, 82), GLASS, 18, RIM, true)
	var km := roundi(absf(sim.speed) * 3.6)
	var gtxt := _gear_label()
	label("%03d" % km, x + 22, y - 24, 56, WHITE, true, 1.0)
	label("KM/H", x + 32, y - 40, 16, accent, true)
	label(gtxt, x + 32, y - 20, 16, CYAN if gtxt.begins_with("D") else AMBER, true)
	var rpm_v: float = game.city_sim.rpm() if game.in_city else sim.rpm()
	for i in 18:
		var tint := Color("3e4b59")
		if i <= rpm_v * 17:
			tint = accent if i < 14 else alert_c
		draw_rect(Rect2(x - 110 + i * 12, y - 13, 9, 4), tint)

func dash() -> void:
	var mid := w * 0.5
	var y := h * 0.615
	var is_truck := bool(sim.vspec().truck)
	var dash_col := Color("1f242b") if is_truck else Color("252a33")
	var accent := AMBER if is_truck else _cb(LIME)
	var alert_c := _cb(ALERT)

	# Subtle windshield diagonal specular sheen
	line(Vector2(w * 0.14, 0), Vector2(w * 0.06, y), Color(1.0, 1.0, 1.0, 0.04), 28.0)

	# Windshield rain droplets & sleek wipers anchored cleanly at cowl (behind dash bezel!)
	if game.rain_amt > 0.12:
		var ra: float = float(game.rain_amt)
		for i in _rain_drops.size():
			var d: Vector3 = _rain_drops[i]
			var dx := d.x * w
			var dy := fmod(d.y * y + game.time_sec * (75.0 + d.z * 95.0 + absf(sim.speed) * 2.4), y)
			line(Vector2(dx, dy), Vector2(dx - 2.5, dy + 14.0 + d.z * 12.0), Color(0.84, 0.92, 1.0, 0.24 * ra), 1.4)
		var sweep := sin(game.time_sec * 4.4) * 0.52 + 0.36
		for pivot_x in [w * 0.28, w * 0.62]:
			var pv := Vector2(pivot_x, y - 4.0)
			var ang := -PI * 0.5 + sweep * 0.85
			var tip := pv + Vector2(cos(ang), sin(ang)) * (y * 0.50)
			line(pv, tip, Color("0d1218"), 6.0)
			line(pv, tip, Color("64748b"), 1.6)

	for k in [-1, 1]:
		var edge: float = mid + k * mid
		poly([Vector2(edge, 0), Vector2(edge - k * 84, 0), Vector2(edge - k * 16, y), Vector2(edge, y)], INK)
		line(Vector2(edge - k * 84, 0), Vector2(edge - k * 16, y), Color("4f5866"), 7)

	var hood_col: Color = Vehicle.PALETTE[clampi(game.paint, 0, Vehicle.PALETTE.size() - 1)]
	poly([Vector2(0, y), Vector2(w * 0.22, y - (14 if is_truck else 36)), Vector2(w * 0.78, y - (14 if is_truck else 36)), Vector2(w, y), Vector2(w, h), Vector2(0, h)], hood_col)

	line(Vector2(mid - 205, y + 65), Vector2(mid - 275, y + 48), Color("161c24"), 11.0)
	line(Vector2(mid + 205, y + 65), Vector2(mid + 275, y + 48), Color("161c24"), 11.0)

	panel(Rect2(-12, y - 14, w + 24, h), dash_col, 42, SPECULAR)
	panel(Rect2(-12, y + 14, w + 24, h), Color("12161c"), 32)
	for i in 28:
		line(Vector2(40 + i * 24, y - 2), Vector2(52 + i * 24, y - 2), Color("6b7280"), 1.2)
	for vx in [mid - 355.0, mid + 295.0]:
		panel(Rect2(vx, y + 28, 60, 26), Color("0a0d12"), 6, Color("374151"))
		for sl in 3:
			line(Vector2(vx + 6, y + 35 + sl * 6), Vector2(vx + 54, y + 35 + sl * 6), Color("4b5563"), 1.5)

	var bw := 580.0
	panel(Rect2(mid - bw * 0.5, y - 40, bw, 260), Color("3c434d"), 78)
	panel(Rect2(mid - bw * 0.5 + 8, y - 32, bw - 16, 250), INK, 72)

	for k in [-1, 1]:
		var center := Vector2(mid + k * 165, y + 72)
		draw_circle(center, 82, Color("171e27"), true, -1, true)
		draw_circle(center, 80, Color("4b5563"), false, 2, true)
		var max_spd := 180.0 if is_truck else 240.0
		var rpm_cur: float = game.city_sim.rpm() if game.in_city else sim.rpm()
		var value := clampf(absf(sim.speed) * 3.6 / max_spd, 0.0, 1.0) if k < 0 else rpm_cur
		for i in 37:
			var v := Vector2.RIGHT.rotated(2.32 + i * 4.78 / 36.0)
			var col := alert_c if i >= 30 and k > 0 else WHITE
			line(center + v * 72, center + v * (61 if i % 6 == 0 else 68), col, 2.0 if i % 6 == 0 else 1.0)
			if i % 6 == 0:
				var at := center + v * 48
				var txt := str(int(roundf(i * max_spd / 36.0))) if k < 0 else str(int(roundf(i / 4.5)))
				label(txt, at.x, at.y + 4, 11, col, false, 0.5)
		line(center, center + Vector2.RIGHT.rotated(2.32 + value * 4.78) * 66, accent, 3.5)
		draw_circle(center, 7, Color("05080c"))
		label("KM/H" if k < 0 else "RPM × 1K", center.x, center.y + 34, 11, MUTED, false, 0.5)

	# Context-relevant middle telemetry (replaces static FUEL 100% outside ECO mode!)
	var gear_txt := _gear_label()
	label(gear_txt, mid, y + 40, 36, accent, true, 0.5)
	label("%03d KM/H" % roundi(absf(sim.speed) * 3.6), mid, y + 72, 22, WHITE, true, 0.5)
	var mid_stat := "NITRO %d%%" % int(sim.nitro * 100)
	var mid_col := CYAN if sim.nitro > 0.25 else MUTED
	if game.in_city:
		match game.city_sim.mode:
			CitySim.M_FUEL:
				mid_stat = "FUEL  %d%%" % int(game.city_sim.fuel * 100)
				mid_col = accent if game.city_sim.fuel > 0.25 else alert_c
			CitySim.M_VIP:
				mid_stat = "COMF  %d%%" % int(game.city_sim.comfort)
				mid_col = CYAN if game.city_sim.comfort > 50 else alert_c
			CitySim.M_HEAVY:
				mid_stat = "CARGO %d%%" % int(game.city_sim.cargo_hp)
				mid_col = AMBER if game.city_sim.cargo_hp > 45 else alert_c
			CitySim.M_PURSUIT:
				mid_stat = "GAP  %d M" % int(game.city_sim.police_gap)
				mid_col = accent if game.city_sim.police_gap > 20 else alert_c
			CitySim.M_DRIFT:
				mid_stat = "DRIFT %dM" % roundi(game.city_sim.drift_total)
				mid_col = CYAN
			CitySim.M_PARK:
				mid_stat = "SHIFT P" if game.city_sim.park_aligned else "PARK BAY"
				mid_col = accent if game.city_sim.park_aligned else CYAN
	else:
		match sim.mode:
			Drive.ECO:
				mid_stat = "FUEL  %d%%" % int(sim.fuel * 100)
				mid_col = accent if sim.fuel > 0.25 else alert_c
			Drive.TAXI:
				mid_stat = "COMF  %d%%" % int(sim.comfort)
				mid_col = CYAN if sim.comfort > 50 else alert_c
			Drive.TRUCK:
				mid_stat = "CARGO %d%%" % int(sim.cargo_hp)
				mid_col = AMBER if sim.cargo_hp > 45 else alert_c
			Drive.PURSUIT:
				mid_stat = "GAP  %d M" % int(sim.police_gap)
				mid_col = accent if sim.police_gap > 20 else alert_c
	label(mid_stat, mid, y + 102, 13, mid_col, true, 0.5)
	label("COND  %d%%" % sim.condition, mid, y + 122, 13, CYAN if sim.condition > 55 else alert_c, true, 0.5)

	var blink := sin(game.time_sec * 8.5) > 0.0
	label("◄", mid - 58, y + 36, 20, AMBER if (sim.signal_dir < 0 and blink) else Color("2a3441"), true, 0.5)
	label("►", mid + 58, y + 36, 20, AMBER if (sim.signal_dir > 0 and blink) else Color("2a3441"), true, 0.5)
	label("BEAM" if sim.headlights else "DRL", mid, y + 144, 11, accent if sim.headlights else Color("475569"), true, 0.5)

func button(id: String, box: Rect2, caption: String, active := false, sz := 22, danger := false) -> void:
	actions[id] = box
	var accent := _cb(LIME)
	var bg := _cb(ALERT) if danger else (accent if active else Color("1d2938"))
	var fg := WHITE if danger else (INK if active else WHITE)
	panel(box, bg, 12, Color.TRANSPARENT if active else RIM, not active)
	label(caption, box.get_center().x, box.get_center().y + int(sz * 0.34), sz, fg, true, 0.5)

func _draw_slider(sid: String, box: Rect2, val: float, min_v := 0.0, max_v := 1.0, muted_flag := false) -> void:
	sliders[sid] = {"rect": box, "min": min_v, "max": max_v}
	var frac := clampf((val - min_v) / maxf(0.001, max_v - min_v), 0.0, 1.0)
	var accent := MUTED if muted_flag else _cb(LIME)
	panel(Rect2(box.position.x, box.get_center().y - 5, box.size.x, 10), Color("283445"), 5, RIM)
	panel(Rect2(box.position.x, box.get_center().y - 5, maxf(8.0, box.size.x * frac), 10), accent, 5)
	var kx := box.position.x + box.size.x * frac
	draw_circle(Vector2(kx, box.get_center().y), 13, INK, true, -1, true)
	draw_circle(Vector2(kx, box.get_center().y), 10, accent, true, -1, true)

func _stat_bar(x: float, y: float, bw: float, tag: String, val: float, cur_val: float, num_txt := "") -> void:
	label(tag, x, y + 9, 10, MUTED, true)
	var bar_x := x + 30
	var bar_w := bw - (62 if not num_txt.is_empty() else 30)
	panel(Rect2(bar_x, y + 2, bar_w, 6), Color("334155"), 3)
	var col := _cb(LIME) if val > cur_val + 0.02 else (_cb(ALERT) if val < cur_val - 0.02 else CYAN)
	panel(Rect2(bar_x, y + 2, maxf(4.0, bar_w * clampf(val, 0.0, 1.0)), 6), col, 3)
	if not num_txt.is_empty():
		label(num_txt, x + bw, y + 9, 10, WHITE, true, 1.0)

func menu() -> void:
	var x := w * 0.5
	var y := h * 0.5
	var accent := _cb(LIME)
	var alert_c := _cb(ALERT)

	if page == "title":
		panel(Rect2(PAD, 24, 348, 88), GLASS, 16, RIM, true)
		label("DOCTRATE", PAD + 22, 68, 42, WHITE, true)
		label("DRIVING", PAD + 206, 68, 42, accent, true)
		label("OFFLINE  •  VERSION 4.3.1", PAD + 24, 94, 14, MUTED, true)

		var dm: int = int(game.daily_mode())
		var d_done: bool = game.is_daily_complete()
		var daily_box := Rect2(PAD, 122, 304, 38)
		actions["daily"] = daily_box
		panel(daily_box, GLASS, 19, Color("334155") if d_done else AMBER, true)
		var d_txt := ("DAILY DONE  •  " if d_done else "DAILY: +120 CR  •  ") + str(MISSION_CATALOG[clampi(dm, 0, MISSION_CATALOG.size() - 1)][0]).to_upper()
		label(d_txt, daily_box.position.x + 14, daily_box.position.y + 24, 13, MUTED if d_done else AMBER, true)

		panel(Rect2(w - PAD - 332, 26, 332, 56), GLASS, 28, RIM, true)
		label("★ %d" % game.total_stars(), w - PAD - 302, 62, 20, accent, true)
		label("◆ %d/%d" % [game.badges.size(), Drive.BADGES.size()], w - PAD - 210, 62, 18, AMBER, true)
		label("%d CR" % game.credits, w - PAD - 26, 62, 20, WHITE, true, 1.0)

		var dock_w := minf(w - 52.0, 1080.0)
		var dock := Rect2(x - dock_w * 0.5, h - 104, dock_w, 80)
		panel(dock, GLASS, 22, RIM, true)
		var items := [["play", "PLAY", true], ["routes", "MISSIONS", false], ["garage", "GARAGE", false], ["badges", "BADGES", false], ["route11", "2P DUEL", false], ["settings", "SETTINGS", false]]
		var bw := (dock_w - 74.0) / float(items.size())
		for i in items.size():
			var bx := dock.position.x + 12 + i * (bw + 10)
			button(items[i][0], Rect2(bx, dock.position.y + 12, bw, 56), items[i][1], items[i][2], 19)
		return

	if page == "garage":
		panel(Rect2(PAD, 22, 290, 62), GLASS, 16, RIM, true)
		label("GARAGE", PAD + 20, 64, 34, WHITE, true)
		label("%d CR" % game.credits, PAD + 268, 62, 24, accent, true, 1.0)

		var env_name: String = ["SUNSET", "DAY", "NIGHT", "RAIN"][clampi(game.showroom_env, 0, 3)]
		button("showroom_env", Rect2(w - PAD - 304, 22, 168, 56), "ENV: " + env_name, false, 17)
		button("back", Rect2(w - PAD - 122, 22, 122, 56), "DONE", true, 21)
		panel(Rect2(x - 86, 26, 172, 32), GLASS, 16, RIM, true)
		label("DRAG TO ORBIT", x, 47, 13, WHITE, true, 0.5)

		var pan_w := minf(w - 44.0, 1140.0)
		var pan := Rect2(x - pan_w * 0.5, h - 270, pan_w, 248)
		panel(pan, GLASS, 22, RIM, true)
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
				var box := Rect2(pan.position.x + 14 + i * (cw + 8), cy, cw, 166)
				var is_owned: bool = game.owned.has(i)
				var active: bool = sim.vehicle_id == i
				actions["car" + str(i)] = box
				panel(box, Color("20343a") if active else PANEL, 14, accent if active else RIM, true)
				label(str(v.name).to_upper(), box.position.x + 10, box.position.y + 23, 15, WHITE, true)
				var cls_txt := str(v.class) + (" • +35%" if i == 3 else "")
				label(cls_txt, box.position.x + 10, box.position.y + 39, 11, AMBER if i == 3 else MUTED)
				_stat_bar(box.position.x + 10, box.position.y + 50, cw - 20, "SPD", float(v.vmax) / 56.0, float(cur_v.vmax) / 56.0, "%d" % roundi(float(v.vmax) * 3.6))
				_stat_bar(box.position.x + 10, box.position.y + 67, cw - 20, "ACC", float(v.accel) / 11.2, float(cur_v.accel) / 11.2, "%.1f" % float(v.accel))
				_stat_bar(box.position.x + 10, box.position.y + 84, cw - 20, "GRP", float(v.grip) / 1.30, float(cur_v.grip) / 1.30, "%.1f" % float(v.grip))
				_stat_bar(box.position.x + 10, box.position.y + 101, cw - 20, "ECO", float(v.eco) / 1.34, float(cur_v.eco) / 1.34, "%.1f" % float(v.eco))
				_stat_bar(box.position.x + 10, box.position.y + 118, cw - 20, "ARM", float(v.armor) / 1.92, float(cur_v.armor) / 1.92, "%.1f" % float(v.armor))
				var tag := "EQUIPPED" if active else ("SELECT" if is_owned else "%d CR" % int(v.price))
				label(tag, box.get_center().x, box.end.y - 10, 14, accent if (active or not is_owned) else WHITE, true, 0.5)
		elif garage_tab == 1:
			label("PAINT: %s" % Vehicle.PALETTE_NAMES[clampi(game.paint, 0, Vehicle.PALETTE_NAMES.size() - 1)].to_upper(), pan.position.x + 22, cy + 16, 12, MUTED, true)
			for i in Vehicle.PALETTE.size():
				var sb := Rect2(pan.position.x + 22 + i * 74, cy + 24, 66, 40)
				actions["paint" + str(i)] = sb
				if i == game.paint:
					panel(sb.grow(4), WHITE, 12)
				panel(sb, Vehicle.PALETTE[i], 9, Color("ffffff44"))
				label(Vehicle.PALETTE_NAMES[i], sb.get_center().x, sb.end.y + 13, 10, WHITE if i == game.paint else MUTED, i == game.paint, 0.5)
			label("RIMS: %s" % Vehicle.RIM_NAMES[clampi(game.rim, 0, Vehicle.RIM_NAMES.size() - 1)].to_upper(), pan.position.x + 22, cy + 96, 12, MUTED, true)
			for i in Vehicle.RIM_PALETTE.size():
				var rb := Rect2(pan.position.x + 22 + i * 74, cy + 104, 66, 32)
				actions["rim" + str(i)] = rb
				if i == game.rim:
					panel(rb.grow(3), accent, 9)
				panel(rb, Vehicle.RIM_PALETTE[i], 8, RIM)
				label(Vehicle.RIM_NAMES[i], rb.get_center().x, rb.end.y + 13, 10, WHITE if i == game.rim else MUTED, i == game.rim, 0.5)
			label("UNDERGLOW: %s" % Vehicle.UNDERGLOW_NAMES[clampi(game.underglow, 0, Vehicle.UNDERGLOW_NAMES.size() - 1)].to_upper(), pan.position.x + 340, cy + 96, 12, MUTED, true)
			for i in Vehicle.UNDERGLOW_PALETTE.size():
				var ub := Rect2(pan.position.x + 340 + i * 62, cy + 104, 54, 32)
				actions["uglow" + str(i)] = ub
				if i == game.underglow:
					panel(ub.grow(3), WHITE, 9)
				var ucol: Color = Vehicle.UNDERGLOW_PALETTE[i]
				panel(ub, Color("1e293b") if i == 0 else ucol, 8, RIM)
				label(Vehicle.UNDERGLOW_NAMES[i], ub.get_center().x, ub.end.y + 13, 10, WHITE if i == game.underglow else MUTED, i == game.underglow, 0.5)
			button("stripe", Rect2(pan.end.x - 252, cy + 20, 230, 56), "STRIPE: " + ("ON" if game.stripe else "OFF"), game.stripe, 18)
			button("plate_cycle", Rect2(pan.end.x - 252, cy + 90, 230, 56), "PLATE: " + game.current_plate_text(), false, 16)
		elif garage_tab == 2:
			label("GLOBAL TUNING — APPLIES TO ALL OWNED VEHICLES", pan.get_center().x, cy + 9, 11, CYAN, true, 0.5)
			var upgs := [
				["upg_engine", "ENGINE", sim.upgrade, "+10 km/h • +Accel"],
				["upg_brake", "BRAKES", sim.brake_lv, "+12% Stop Power"],
				["upg_grip", "TIRES / GRIP", sim.grip_lv, "+9% Cornering"],
				["upg_eco", "NITRO / ECO", sim.eco_lv, "-8% Fuel • +Boost"],
			]
			var uw := (pan_w - 58.0) / 4.0
			for i in 4:
				var u: Array = upgs[i]
				var ub := Rect2(pan.position.x + 14 + i * (uw + 10), cy + 20, uw, 136)
				var lv: int = int(u[2])
				var cost := 160 + lv * 140
				panel(ub, PANEL, 14, RIM, true)
				label(u[1], ub.get_center().x, ub.position.y + 28, 19, WHITE, true, 0.5)
				label(u[3], ub.get_center().x, ub.position.y + 46, 11, MUTED, false, 0.5)
				for k in 3:
					panel(Rect2(ub.position.x + 18 + k * ((uw - 48) / 3.0 + 6), ub.position.y + 58, (uw - 48) / 3.0, 10), accent if k < lv else Color("334155"), 5)
				button(u[0], Rect2(ub.position.x + 14, ub.end.y - 52, uw - 28, 40), "MAXED" if lv >= 3 else "%d CR" % cost, lv < 3, 18)
		else:
			var parts := [
				["service_body", "BODY", sim.body_hp, "Hood smoke < 55%"],
				["service_engine", "ENGINE", sim.engine_hp, "Up to -16% speed"],
				["service_tire", "TIRES", sim.tire_hp, "Up to -20% grip"],
			]
			var pw := (pan_w - 64.0) / 4.0
			for i in 3:
				var pt: Array = parts[i]
				var pb := Rect2(pan.position.x + 14 + i * (pw + 10), cy + 6, pw, 152)
				var hp: int = int(pt[2])
				var cost := _repair_cost(100 - hp)
				panel(pb, PANEL, 14, RIM, true)
				label("%s  %d%%" % [pt[1], hp], pb.get_center().x, pb.position.y + 32, 19, accent if hp > 70 else (AMBER if hp > 40 else alert_c), true, 0.5)
				label(pt[3], pb.get_center().x, pb.position.y + 52, 11, MUTED, false, 0.5)
				panel(Rect2(pb.position.x + 16, pb.position.y + 66, pw - 32, 10), Color("334155"), 5)
				panel(Rect2(pb.position.x + 16, pb.position.y + 66, (pw - 32) * hp * 0.01, 10), accent if hp > 70 else (AMBER if hp > 40 else alert_c), 5)
				button(pt[0], Rect2(pb.position.x + 14, pb.end.y - 54, pw - 28, 42), "OK" if cost == 0 else "%d CR" % cost, cost > 0, 18)
			var all_cost := _repair_cost(100 - sim.body_hp) + _repair_cost(100 - sim.engine_hp) + _repair_cost(100 - sim.tire_hp)
			all_cost = maxi(25, int(all_cost * 0.8)) if sim.condition < 100 else 0
			var ab := Rect2(pan.position.x + 14 + 3 * (pw + 10), cy + 6, pw, 152)
			panel(ab, PANEL, 14, accent if all_cost > 0 else RIM, true)
			label("FULL SERVICE", ab.get_center().x, ab.position.y + 34, 18, WHITE, true, 0.5)
			label("20% BUNDLE DISCOUNT", ab.get_center().x, ab.position.y + 58, 12, accent, true, 0.5)
			button("service_all", Rect2(ab.position.x + 14, ab.end.y - 54, pw - 28, 42), "OK" if all_cost == 0 else "%d CR" % all_cost, all_cost > 0, 18)
		return

	draw_rect(Rect2(0, 0, w, h), Color("050a12bc"))

	if page == "routes":
		var mw := minf(w - 40.0, 1180.0)
		var mh := 616.0
		panel(Rect2(x - mw * 0.5, y - mh * 0.5, mw, mh), GLASS, 24, RIM, true)
		label("SELECT DRIVE", x - mw * 0.5 + 30, y - mh * 0.5 + 56, 40, WHITE, true)
		label("★ %d / %d" % [game.total_stars(), 36], x - mw * 0.5 + 270, y - mh * 0.5 + 52, 21, accent, true)
		button("badges", Rect2(x + mw * 0.5 - 270, y - mh * 0.5 + 22, 130, 46), "BADGES", false, 18)
		button("back", Rect2(x + mw * 0.5 - 128, y - mh * 0.5 + 22, 98, 46), "BACK", false, 18)

		var cols := 7
		var card_w := (mw - 60.0 - (cols - 1) * 8.0) / float(cols)
		var card_h := 204.0
		for i in MISSION_CATALOG.size():
			var row: Array = MISSION_CATALOG[i]
			var cx := x - mw * 0.5 + 30 + (i % cols) * (card_w + 8)
			var cy := y - mh * 0.5 + 88 + int(i / float(cols)) * (card_h + 14)
			var box := Rect2(cx, cy, card_w, card_h)
			var selected: bool = int(game.active_slot) == i
			var is_city_card: bool = bool(row[3]) and not (i == 10 and game.free_biome == Drive.BIOME_COAST)
			actions["route" + str(i)] = box
			panel(box, Color("20343a") if selected else PANEL, 14, accent if selected else (CYAN if is_city_card else RIM), true)
			label("%02d" % (i + 1), box.position.x + 10, box.position.y + 25, 14, CYAN if is_city_card else accent, true)
			var env_tag: String = ("COAST HWY" if game.free_biome == Drive.BIOME_COAST else Drive.BIOMES[game.free_biome].name.to_upper().split(" ")[0] + " GRID") if i == 10 else str(row[2])
			label(env_tag, box.end.x - 10, box.position.y + 24, 9, CYAN if is_city_card else AMBER, true, 1.0)
			label(str(row[0]).to_upper(), box.position.x + 10, box.position.y + 60, 16, WHITE, true)
			label(str(row[1]), box.position.x + 10, box.position.y + 84, 10, MUTED)
			if i == 10:
				label("OPEN 2D" if is_city_card else "OPEN COAST", box.position.x + 10, box.end.y - 20, 11, accent, true)
			elif i == 11:
				label("PASS & PLAY", box.position.x + 10, box.end.y - 20, 11, CYAN, true)
			else:
				var st := int(game.stars_map.get(i, 0))
				for s_i in 3:
					star_shape(Vector2(box.position.x + 18 + s_i * 18, box.end.y - 25), 7.2, s_i < st)
			if game.best.has(i) and i != 10 and i != 11:
				label("%.1fs" % float(game.best[i]), box.end.x - 10, box.end.y - 20, 12, WHITE, true, 1.0)

		var sy := y + mh * 0.5 - 78
		label("QUICK PARK:", x - mw * 0.5 + 30, sy - 10, 11, MUTED, true)
		for p_i in Drive.PARK_STAGES.size():
			var pn := str(Drive.PARK_STAGES[p_i].name).to_upper()
			if bool(Drive.PARK_STAGES[p_i].reverse):
				pn = "REVERSE (R)"
			button("parkstage" + str(p_i), Rect2(x - mw * 0.5 + 30 + p_i * 158, sy, 148, 44), pn, sim.mode == Drive.PARK and sim.park_stage == p_i, 12)
		button("difficulty", Rect2(x + mw * 0.5 - 600, sy, 166, 44), "DIFF: " + ["ROOKIE", "PRO", "MASTER"][sim.difficulty], false, 13)
		button("weather", Rect2(x + mw * 0.5 - 424, sy, 150, 44), "WX: " + ["CLEAR", "RAIN"][sim.weather], sim.weather == 1, 13)
		button("free_biome", Rect2(x + mw * 0.5 - 264, sy, 234, 44), "FREE: " + Drive.BIOMES[game.free_biome].name.to_upper(), false, 12)

	elif page == "badges":
		var bw := minf(w - 60.0, 1020.0)
		var bh := 560.0
		panel(Rect2(x - bw * 0.5, y - bh * 0.5, bw, bh), GLASS, 24, RIM, true)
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
			panel(box, Color("243023") if unlocked else PANEL, 14, AMBER if unlocked else RIM, true)
			star_shape(Vector2(box.position.x + 28, box.position.y + 32), 14.0, unlocked, AMBER)
			label(str(bd.name).to_upper(), box.position.x + 52, box.position.y + 39, 17, WHITE if unlocked else MUTED, true)
			label(str(bd.desc), box.position.x + 16, box.position.y + 82, 12, MUTED)
			label("UNLOCKED" if unlocked else "LOCKED", box.end.x - 14, box.end.y - 16, 11, AMBER if unlocked else Color("475569"), true, 1.0)

	elif page == "settings":
		panel(Rect2(x - 400, y - 286, 800, 572), GLASS, 24, RIM, true)
		label("SETTINGS", x - 358, y - 226, 40, WHITE, true)
		button("back", Rect2(x + 248, y - 262, 110, 46), "DONE", true, 20)

		var tabs := ["DISPLAY", "CONTROLS", "AUDIO", "GAMEPLAY"]
		var stw := (716.0 - 18.0) / 4.0
		for i in 4:
			button("stab" + str(i), Rect2(x - 358 + i * (stw + 6), y - 194, stw, 40), tabs[i], settings_tab == i, 16)

		if settings_tab == 2:
			# 6-Bus Draggable Audio Sliders + Quick Mute All (preserves vol_* click compatibility too!)
			var a_rows := [
				["master", "MASTER AUDIO", game.sound.master_vol],
				["music", "SYNTHWAVE MUSIC", game.sound.music_vol],
				["engine", "ENGINE AUDIO", game.sound.engine_vol],
				["sfx", "SFX & SIRENS", game.sound.sfx_vol],
				["ambience", "RAIN & WIND", game.sound.ambience_vol],
				["ui", "UI CLICKS", game.sound.ui_vol],
			]
			for i in a_rows.size():
				var r: Array = a_rows[i]
				var ry := y - 134 + i * 50
				label(r[1], x - 358, ry + 26, 15, MUTED, true)
				_draw_slider("sld_" + str(r[0]), Rect2(x - 80, ry + 4, 340, 32), float(r[2]), 0.0, 1.0, game.sound.muted)
				button("vol_" + str(r[0]), Rect2(x + 276, ry + 2, 82, 36), "%d%%" % roundi(float(r[2]) * 100), false, 14)
			button("mute_all", Rect2(x + 120, y + 214, 238, 44), "UNMUTE AUDIO" if game.sound.muted else "MUTE ALL", game.sound.muted, 16, game.sound.muted)
		else:
			var rows := []
			match settings_tab:
				0:
					var q_labels := ["LOW  (0.72×)", "MEDIUM  (0.82×)", "HIGH  (0.90×)"] if OS.has_feature("mobile") else ["LOW  (0.80×)", "MEDIUM  (0.88×)", "HIGH  (NATIVE MSAA)"]
					rows = [
						["quality", "GRAPHICS", q_labels[game.quality]],
						["fps_cap", "FPS LIMIT", game.fps_cap_label()],
						["vsync", "VSYNC", "ON  (TEAR-FREE)" if game.vsync_enabled else "OFF  (UNCAPPED)"],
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
				_:
					rows = [
						["difficulty", "DIFFICULTY", ["ROOKIE", "PRO", "MASTER"][sim.difficulty]],
						["traffic_density", "TRAFFIC", ["LIGHT", "NORMAL", "HEAVY"][sim.traffic_density]],
						["haptics", "HAPTICS", "ON" if game.haptics else "OFF"],
						["shake_scale", "CAMERA SHAKE", ["OFF", "LOW (50%)", "FULL (100%)"][0 if game.shake_scale < 0.1 else (1 if game.shake_scale < 0.8 else 2)]],
						["reduce_flash", "REDUCE FLASH", "ON" if game.reduce_flash else "OFF"],
						["colorblind", "COLORBLIND MODE", ["OFF", "PROTANOPIA", "DEUTERANOPIA", "TRITANOPIA"][clampi(game.colorblind, 0, 3)]],
					]
			for i in rows.size():
				var r: Array = rows[i]
				var ry := y - 132 + i * 52
				label(r[1], x - 358, ry + 26, 16, MUTED, true)
				if r[0] == "control_opacity":
					_draw_slider("sld_opacity", Rect2(x - 10, ry + 4, 272, 32), float(game.control_opacity), 0.55, 1.0)
					button("control_opacity", Rect2(x + 276, ry + 2, 82, 36), "%d%%" % roundi(game.control_opacity * 100), false, 14)
				else:
					button(r[0], Rect2(x - 10, ry, 368, 42), r[2], false, 15)

		button("reset_profile", Rect2(x - 358, y + 214, 290, 44), "CONFIRM RESET?" if confirm_reset else "RESET PROGRESS", false, 17, confirm_reset)
		if game.control_mode == 2 and settings_tab != 2:
			button("calibrate_tilt", Rect2(x + 20, y + 214, 338, 44), "CALIBRATE TILT", true, 17)
		elif settings_tab != 2:
			label("%s  •  ~%d FPS  •  OFFLINE" % [_device_tag(), roundi(game.fps_smooth)], x + 358, y + 242, 14, accent, true, 1.0)

	elif page in ["handoff", "duel_result"]:
		var swap := page == "handoff"
		var diff: float = game.first_time - sim.elapsed
		var tie: bool = absf(diff) < 0.05 and game.first_collisions == sim.collisions
		var p1_win: bool = (diff <= -0.05) or (absf(diff) < 0.05 and game.first_collisions < sim.collisions)
		var title := "DEAD HEAT" if tie else ("DRIVER 1 WINS" if p1_win else "DRIVER 2 WINS")
		panel(Rect2(x - 320, y - 216, 640, 432), GLASS, 24, RIM, true)
		label("800 M  •  PASS & PLAY" + ("  •  RACE P1 GHOST!" if swap else ""), x, y - 156, 17, CYAN, true, 0.5)
		label("PASS TO DRIVER 2" if swap else title, x, y - 82, 48, WHITE, true, 0.5)
		var t1 := "Driver 1   %.2f s  (%d hits)" % [game.first_time, game.first_collisions]
		label(t1, x, y - 32, 21, MUTED, false, 0.5)
		if not swap:
			label("Driver 2   %.2f s  (%d hits)" % [sim.elapsed, sim.collisions], x, y + 4, 21, MUTED, false, 0.5)
		else:
			label("P1's holographic ghost leads run 2!", x, y + 4, 16, accent, true, 0.5)
		button("handoff" if swap else "again", Rect2(x - 240, y + 42, 480, 58), "START RUN 2" if swap else "REMATCH", true, 23)
		button("routes", Rect2(x - 240, y + 114, 480, 54), "MISSIONS", false, 21)

	elif page == "result":
		panel(Rect2(x - 320, y - 294, 640, 588), GLASS, 24, RIM, true)
		label(str(MISSION_CATALOG[clampi(int(game.active_slot), 0, MISSION_CATALOG.size() - 1)][0]).to_upper(), x, y - 240, 18, accent, true, 0.5)
		label(sim.result.to_upper(), x, y - 180, 46, accent if sim.won else alert_c, true, 0.5)
		for s_i in 3:
			star_shape(Vector2(x - 58 + s_i * 58, y - 130), 22.0, s_i < sim.stars)
		label("%.2f s  •  %d KM/H  •  %d NEAR  •  %d HITS" % [sim.elapsed, roundi(sim.max_speed_kmh), sim.near_misses, sim.collisions], x, y - 82, 15, MUTED, true, 0.5)
		var sub_info := "+%d CR EARNED  (+%d BONUS)" % [sim.reward, sim.bonus_credits] if sim.reward > 0 else "0 CR  (SHORT RUN)"
		if game.last_daily_bonus > 0:
			sub_info += "  •  +%d DAILY!" % game.last_daily_bonus
		elif game.last_best_flag:
			sub_info += "  •  NEW BEST!"
		label(sub_info, x, y - 54, 17, AMBER if (game.last_daily_bonus > 0 or game.last_best_flag) else WHITE, true, 0.5)
		if sim.star_notes.size() > 0:
			label(" • ".join(sim.star_notes), x, y - 28, 12, CYAN, true, 0.5)
		if sim.new_badges.size() > 0:
			label("NEW BADGE UNLOCKED  (+%d)" % sim.new_badges.size(), x, y - 6, 13, AMBER, true, 0.5)
		var has_next: bool = sim.won and int(game.active_slot) < MISSION_CATALOG.size() - 1 and int(game.active_slot) != 10 and int(game.active_slot) != 11
		if has_next:
			button("next_mode", Rect2(x - 248, y + 14, 496, 56), "NEXT MISSION", true, 22)
			button("again", Rect2(x - 248, y + 80, 240, 52), "RETRY", false, 19)
			button("garage", Rect2(x + 8, y + 80, 240, 52), "GARAGE", false, 19)
			button("routes", Rect2(x - 248, y + 144, 240, 50), "MISSIONS", false, 19)
			button("title", Rect2(x + 8, y + 144, 240, 50), "TITLE", false, 19)
		else:
			# Zero duplicate actions on failed runs or final mission!
			button("again", Rect2(x - 248, y + 14, 496, 56), "DRIVE AGAIN", true, 22)
			button("garage", Rect2(x - 248, y + 80, 240, 52), "GARAGE", false, 19)
			button("routes", Rect2(x + 8, y + 80, 240, 52), "MISSIONS", false, 19)
			button("badges", Rect2(x - 248, y + 144, 240, 50), "BADGES", false, 19)
			button("title", Rect2(x + 8, y + 144, 240, 50), "TITLE", false, 19)
		label("Progress saved locally  •  Condition %d%%  •  Offline" % sim.condition, x, y + 238, 14, MUTED, false, 0.5)

	else: # pause
		panel(Rect2(x - 290, y - 278, 580, 556), GLASS, 24, RIM, true)
		label("DOCTRATE  /  DRIVING", x, y - 224, 17, accent, true, 0.5)
		label("PAUSED", x, y - 156, 52, WHITE, true, 0.5)
		label("%s   •   %d CR   •   ★ %d" % [str(MISSION_CATALOG[clampi(int(game.active_slot), 0, MISSION_CATALOG.size() - 1)][0]), game.credits, game.total_stars()], x, y - 114, 18, MUTED, false, 0.5)
		button("resume", Rect2(x - 236, y - 82, 472, 60), "RESUME", true, 24)
		button("routes", Rect2(x - 236, y - 8, 228, 56), "MISSIONS", false, 20)
		button("garage", Rect2(x + 8, y - 8, 228, 56), "GARAGE", false, 20)
		button("settings", Rect2(x - 236, y + 62, 228, 56), "SETTINGS", false, 20)
		button("again", Rect2(x + 8, y + 62, 228, 56), "RESTART", false, 20)
		button("quality", Rect2(x - 236, y + 132, 472, 52), "GRAPHICS  /  " + ["LOW", "MEDIUM", "HIGH"][game.quality], false, 19)
		button("title", Rect2(x - 236, y + 196, 472, 48), "MAIN MENU", false, 18)
