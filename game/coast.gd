extends Node3D

const Geo = preload("res://game/geo.gd")
const Drive = preload("res://game/drive.gd")
const Vehicle = preload("res://game/vehicle.gd")
const RoadShader = preload("res://game/road.gdshader")
const HorizonShader = preload("res://game/horizon.gdshader")
const WaterShader = preload("res://game/water.gdshader")
const DecalShader = preload("res://game/decal.gdshader")

const TILE := 64.0
const ASPHALT := Color(0.155, 0.170, 0.205, 0.08)
const CONCRETE := Color(0.76, 0.71, 0.65, 0.32)
const LINE_COL := Color(0.98, 0.96, 0.88, 0.36)
const YELLOW_LINE := Color(1.0, 0.74, 0.26, 0.36)
const GLASS_A := Color(0.26, 0.46, 0.60, 0.58)
const GLASS_B := Color(0.34, 0.30, 0.46, 0.58)
const GLASS_C := Color(0.20, 0.38, 0.50, 0.58)
const EMISSIVE := 0.82
const SOLID := 0.96

var surface := ShaderMaterial.new()
var distant_mat := ShaderMaterial.new()
var sky_mat := ShaderMaterial.new()
var water_mat := ShaderMaterial.new()
var shadow_mat := ShaderMaterial.new()

var env_node := WorldEnvironment.new()
var skyline := Node3D.new()
var ocean_node := MeshInstance3D.new()
var sailboats_root := Node3D.new()
var sections_root := Node3D.new()
var intersections_root := Node3D.new()
var arches_root := Node3D.new()
var bay := Node3D.new()

var sections := []
var intersection_lights := []
var sailboats := []
var marker: Label3D
var marker_base_pos := Vector3.ZERO
var rng := RandomNumberGenerator.new()
var current_biome := -1
const GrainTex = preload("res://assets/asphalt_v4.png")
const CloudsTex = preload("res://assets/clouds_v4.png")
const PalmShadowTex = preload("res://assets/palm_shadow.png")

var grain_tex: Texture2D
var palm_shadow_tex: Texture2D
var _palm_shadow_mesh: PlaneMesh
var _glow_quad_mesh: QuadMesh
var _bulb_sphere_mesh: SphereMesh
var _lightning := 0.0
var _next_lightning := 6.0

func _make_textures() -> void:
	# Pre-baked multi-channel 256x256 RGBA8 noise & 128x128 palm shadow (<5 ms mobile boot!)
	grain_tex = GrainTex
	palm_shadow_tex = PalmShadowTex

	# Shared reusable primitive meshes (eliminates per-tile / per-intersection allocations!)
	_palm_shadow_mesh = PlaneMesh.new()
	_palm_shadow_mesh.size = Vector2(11.5, 13.0)
	_glow_quad_mesh = QuadMesh.new()
	_glow_quad_mesh.size = Vector2(1.65, 1.65)
	_bulb_sphere_mesh = SphereMesh.new()
	_bulb_sphere_mesh.radius = 0.22
	_bulb_sphere_mesh.height = 0.44
	_bulb_sphere_mesh.radial_segments = 10
	_bulb_sphere_mesh.rings = 6

func create() -> void:
	_make_textures()

	env_node.environment = Environment.new()
	env_node.environment.background_mode = Environment.BG_SKY
	env_node.environment.sky = Sky.new()
	sky_mat.shader = HorizonShader
	sky_mat.set_shader_parameter("clouds_tex", CloudsTex)
	env_node.environment.sky.sky_material = sky_mat
	env_node.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env_node.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	add_child(env_node)

	surface.shader = RoadShader
	surface.set_shader_parameter("grain", grain_tex)
	distant_mat.shader = RoadShader
	distant_mat.set_shader_parameter("grain", grain_tex)
	distant_mat.set_shader_parameter("curve", false)

	water_mat.shader = WaterShader
	var wm := PlaneMesh.new()
	wm.size = Vector2(300.0, 640.0)
	wm.subdivide_width = 22
	wm.subdivide_depth = 44
	ocean_node.mesh = wm
	ocean_node.material_override = water_mat
	ocean_node.position = Vector3(-164.0, -1.05, -240.0)
	ocean_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean_node)

	shadow_mat.shader = DecalShader
	shadow_mat.set_shader_parameter("tex", palm_shadow_tex)
	shadow_mat.set_shader_parameter("tint", Color(1.0, 1.0, 1.0, 1.0))

	add_child(skyline)
	add_child(sailboats_root)
	add_child(sections_root)
	add_child(intersections_root)
	add_child(arches_root)
	add_child(bay)

	build_biome(Drive.BIOME_COAST, true)

func build_biome(biome_id: int, force := false) -> void:
	if biome_id == current_biome and not force:
		return
	current_biome = biome_id
	var cfg: Dictionary = Drive.BIOMES[clampi(biome_id, 0, Drive.BIOMES.size() - 1)]

	sky_mat.set_shader_parameter("biome", biome_id)
	for m in [surface, distant_mat]:
		m.set_shader_parameter("fog_color", cfg.fog_color)
		m.set_shader_parameter("sun_dir", cfg.sun_dir)
		m.set_shader_parameter("sun_tint", cfg.sun_tint)
		m.set_shader_parameter("ambient_tint", cfg.ambient_tint)
		m.set_shader_parameter("fog_density", float(cfg.fog_density))
		m.set_shader_parameter("wetness", float(cfg.wetness))
		m.set_shader_parameter("night_amt", float(cfg.night_amt))
		m.set_shader_parameter("canyon_amt", 1.0 if biome_id == Drive.BIOME_CANYON else 0.0)
		m.set_shader_parameter("coast_amt", 1.0 if biome_id == Drive.BIOME_COAST else 0.0)
		m.set_shader_parameter("curve_amp", float(cfg.curve_amp))
		m.set_shader_parameter("curve_amp2", float(cfg.curve_amp2))
	surface.set_shader_parameter("curve", true)
	distant_mat.set_shader_parameter("curve", false)

	water_mat.set_shader_parameter("curve_amp", float(cfg.curve_amp))
	water_mat.set_shader_parameter("curve_amp2", float(cfg.curve_amp2))
	water_mat.set_shader_parameter("fog_color", cfg.fog_color)
	water_mat.set_shader_parameter("sun_dir", cfg.sun_dir)
	water_mat.set_shader_parameter("sun_tint", cfg.sun_tint)
	water_mat.set_shader_parameter("night_amt", float(cfg.night_amt))
	ocean_node.visible = bool(cfg.water)

	for root in [skyline, sailboats_root, sections_root, intersections_root]:
		for c in root.get_children():
			root.remove_child(c)
			c.queue_free()
	sections.clear()
	intersection_lights.clear()
	sailboats.clear()

	rng.seed = 134 + biome_id * 97
	_build_backdrop(biome_id)

	if biome_id == Drive.BIOME_COAST:
		_build_sailboats()

	var tiles := []
	for i in 5:
		tiles.append(_build_section(i, biome_id))

	for i in range(-4, 26):
		var holder := Node3D.new()
		holder.position = Vector3(0, 0, -float(i) * TILE)
		sections_root.add_child(holder)
		var inst := Geo.instance(holder, tiles[posmod(i, 5)])
		inst.extra_cull_margin = 24.0
		if biome_id == Drive.BIOME_COAST:
			for k in 2:
				var ps := MeshInstance3D.new()
				ps.mesh = _palm_shadow_mesh
				ps.material_override = shadow_mat
				ps.position = Vector3(Drive.bend_for(float(i) * TILE + k * 24.0, biome_id) - 1.5, 0.022, -float(k * 24.0 + 10.0))
				ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(ps)
		sections.append(holder)

	if biome_id == Drive.BIOME_METRO:
		_build_intersections()

func _build_sailboats() -> void:
	for i in 6:
		var bg := Geo.new()
		# Sleek tapered hull, shaded cabin, mast, boom & realistic off-white sails (not emissive!)
		bg.pole(Vector3(0, 0.24, -2.9), Vector3(0, 0.42, 0.2), 0.30, Color(0.86, 0.84, 0.80, SOLID), 0.95, 7)
		bg.pole(Vector3(0, 0.42, 0.2), Vector3(0, 0.44, 3.1), 0.95, Color(0.86, 0.84, 0.80, SOLID), 0.72, 7)
		bg.box(Vector3(0, 0.90, -0.35), Vector3(1.18, 0.42, 2.05), Color(0.20, 0.28, 0.40, SOLID), false)
		bg.pole(Vector3(0, 0.85, 0), Vector3(0, 8.6, 0), 0.09, Color(0.36, 0.38, 0.40, SOLID), 0.05, 6)
		bg.pole(Vector3(0, 1.50, 0), Vector3(0, 1.50, 3.15), 0.06, Color(0.36, 0.38, 0.40, SOLID), 0.05, 6)
		bg.face(Vector3(0, 1.52, 0.12), Vector3(0, 8.2, 0.12), Vector3(0.22, 1.52, 3.15), Vector3(0.22, 1.52, 3.15), Color(0.95, 0.90, 0.84, SOLID))
		bg.face(Vector3(0, 1.60, -0.14), Vector3(0, 6.8, -0.14), Vector3(0.18, 1.60, -2.45), Vector3(0.18, 1.60, -2.45), Color(0.92, 0.85, 0.78, SOLID))
		var bnode := Geo.instance(sailboats_root, bg.mesh(distant_mat))
		bnode.position = Vector3(rng.randf_range(-145.0, -40.0), -0.86, -rng.randf_range(36.0, 310.0))
		bnode.rotation.y = rng.randf_range(-0.35, 0.35)
		sailboats.append({"node": bnode, "phase": randf() * TAU})

func setup_route_markers(mode: int, goal: float, biome_id: int, park_tx := 6.08) -> void:
	for c in bay.get_children():
		bay.remove_child(c)
		c.queue_free()
	for c in arches_root.get_children():
		arches_root.remove_child(c)
		c.queue_free()
	marker = null

	if mode == Drive.PARK:
		bay.visible = true
		var lime := Color("c2ff49")
		var g := Geo.new()
		_strip(g, park_tx, -4.4, 4.4, 3.25, Color(0.28, 0.56, 0.25, 0.34), 0.03)
		for side in [-1, 1]:
			_strip(g, park_tx + side * 1.56, -4.4, 4.4, 0.16, Color(lime.r, lime.g, lime.b, EMISSIVE), 0.04)
			_strip(g, park_tx, side * 4.2, side * 4.2 + 0.20, 3.25, Color(lime.r, lime.g, lime.b, EMISSIVE), 0.04)
		for k in 3:
			var cz := 7.0 + k * 5.0
			_strip(g, park_tx - 1.2 + k * -0.5, cz, cz + 1.6, 0.22, Color(lime.r, lime.g, lime.b, EMISSIVE), 0.035)
		var bx := Drive.bend_for(goal, biome_id)
		Geo.instance(bay, g.mesh(surface), Vector3(0, 0, -goal)).extra_cull_margin = 20.0
		marker = Label3D.new()
		marker_base_pos = Vector3(bx + 2.0, 3.5, -goal)
		marker.position = marker_base_pos
		marker.text = "P  %d m" % int(goal)
		marker.font = preload("res://assets/BarlowCondensed-ExtraBoldItalic.ttf")
		marker.font_size = 96
		marker.outline_size = 24
		marker.modulate = lime
		marker.pixel_size = 0.022
		marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		marker.no_depth_test = true
		bay.add_child(marker)
	else:
		bay.visible = false

	if goal > 0.0 and mode != Drive.PARK:
		_add_arch(goal, "FINISH", Color("c2ff49"), biome_id)
		for k in [1, 2]:
			_add_arch(goal * float(k) / 3.0, "CHECKPOINT", Color("38bdf8"), biome_id)

	if mode in [Drive.SPEED, Drive.FREE, Drive.HIGHWAY]:
		for cs in [280.0, 680.0, 1020.0]:
			_add_speed_cam_arch(cs, biome_id)

func _add_speed_cam_arch(s_pos: float, biome_id: int) -> void:
	var g := Geo.new()
	g.box(Vector3(8.5, 3.6, 0), Vector3(0.32, 7.2, 0.32), Color(0.28, 0.32, 0.38, SOLID), false)
	g.box(Vector3(6.8, 6.8, 0), Vector3(3.6, 0.28, 0.28), Color(0.28, 0.32, 0.38, SOLID), false)
	g.box(Vector3(5.8, 6.3, 0.2), Vector3(0.78, 0.68, 0.45), Color(0.96, 0.84, 0.16, SOLID), false)
	g.box(Vector3(5.8, 6.3, 0.44), Vector3(0.36, 0.36, 0.05), Color(1.0, 0.96, 0.85, EMISSIVE), false)
	var node := Geo.instance(arches_root, g.mesh(surface), Vector3(0, 0, -s_pos))
	node.extra_cull_margin = 16.0
	var lbl := Label3D.new()
	lbl.text = "CAM"
	lbl.font = preload("res://assets/BarlowCondensed-ExtraBoldItalic.ttf")
	lbl.font_size = 54
	lbl.modulate = Color("fbbf24")
	lbl.outline_size = 10
	lbl.pixel_size = 0.012
	lbl.position = Vector3(Drive.bend_for(s_pos, biome_id) + 5.8, 7.1, -s_pos + 0.3)
	arches_root.add_child(lbl)

func _add_arch(s_pos: float, text_str: String, accent_col: Color, biome_id: int) -> void:
	var g := Geo.new()
	var steel := Color(0.20, 0.24, 0.30, SOLID)
	var glow := Color(accent_col.r, accent_col.g, accent_col.b, EMISSIVE)
	for side in [-1, 1]:
		g.box(Vector3(side * 8.4, 4.1, 0), Vector3(0.48, 8.2, 0.48), steel, false)
		g.box(Vector3(side * 8.10, 4.1, 0), Vector3(0.12, 7.8, 0.16), glow, false)
	g.box(Vector3(0, 7.9, 0), Vector3(17.4, 1.42, 0.60), Color(0.06, 0.09, 0.14, SOLID), false)
	g.box(Vector3(0, 7.18, 0), Vector3(17.4, 0.15, 0.64), glow, false)
	g.box(Vector3(0, 8.62, 0), Vector3(17.4, 0.15, 0.64), glow, false)
	for j in 14:
		var cx := -6.5 + float(j) * 1.0
		_strip(g, cx, -0.5, 0.5, 1.0, Color(0.95, 0.96, 0.97, 0.36) if j % 2 == 0 else Color(0.08, 0.10, 0.14, 0.36), 0.025)
	var node := Geo.instance(arches_root, g.mesh(surface), Vector3(0, 0, -s_pos))
	node.extra_cull_margin = 20.0
	var lbl := Label3D.new()
	lbl.text = text_str
	lbl.font = preload("res://assets/BarlowCondensed-ExtraBoldItalic.ttf")
	lbl.font_size = 78
	lbl.modulate = accent_col
	lbl.outline_size = 14
	lbl.pixel_size = 0.015
	lbl.position = Vector3(Drive.bend_for(s_pos, biome_id), 7.9, -s_pos + 0.34)
	arches_root.add_child(lbl)

func _build_intersections() -> void:
	for idx in 6:
		var s_pos := Drive.FIRST_INTERSECTION + float(idx) * Drive.INTERSECTION_STEP
		var g := Geo.new()
		_strip(g, 0.0, 9.0, -9.0, 76.0, ASPHALT, 0.008)
		for z_bar in [9.4, -9.4]:
			_strip(g, 0.0, z_bar - 0.3, z_bar + 0.3, 14.5, LINE_COL, 0.022)
		for side in [-1, 1]:
			var cz := float(side) * 6.8
			for k in 9:
				_strip(g, -6.4 + float(k) * 1.6, cz - 1.35, cz + 1.35, 0.72, LINE_COL, 0.022)
		var steel := Color(0.20, 0.23, 0.28, SOLID)
		g.box(Vector3(8.6, 3.8, -6.2), Vector3(0.40, 7.6, 0.40), steel, false)
		g.box(Vector3(-8.6, 3.8, -6.2), Vector3(0.40, 7.6, 0.40), steel, false)
		g.box(Vector3(0.0, 7.1, -6.2), Vector3(17.6, 0.34, 0.34), steel, false)
		var holder := Node3D.new()
		holder.position = Vector3(0, 0, -s_pos)
		intersections_root.add_child(holder)
		Geo.instance(holder, g.mesh(surface)).extra_cull_margin = 20.0

		var bulbs := []
		var glows := []
		var housing := Geo.new()
		for lx in [-3.8, 0.0, 3.8]:
			housing.box(Vector3(lx, 6.45, -6.05), Vector3(0.60, 1.56, 0.46), Color(0.07, 0.08, 0.11, SOLID), false)
		Geo.instance(holder, housing.mesh(surface))
		for c_idx in 3:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(0.18, 0.18, 0.18)
			var node := MeshInstance3D.new()
			node.mesh = _bulb_sphere_mesh
			node.material_override = m
			node.position = Vector3(0.0, 6.92 - float(c_idx) * 0.46, -5.78)
			holder.add_child(node)
			bulbs.append(m)

			var gm := StandardMaterial3D.new()
			gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			gm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			gm.albedo_texture = Vehicle.get_glow_tex()
			gm.albedo_color = Color(0, 0, 0, 0)
			var gn := MeshInstance3D.new()
			gn.mesh = _glow_quad_mesh
			gn.material_override = gm
			gn.position = Vector3(0.0, 6.92 - float(c_idx) * 0.46, -5.65)
			holder.add_child(gn)
			glows.append(gm)
		intersection_lights.append({"idx": idx, "s": s_pos, "bulbs": bulbs, "glows": glows})

func update_road(d: float, player_x: float, lights_on: bool, underglow_col: Color, underglow_on: bool, rain_amt: float, parking: bool, park_goal: float, far: float, t_sec: float, elapsed: float, police_z: float, police_beacon: float, player_braking := false, traffic_tail_z := 9999.0, traffic_tail_x := 0.0, traffic_tail_on := 0.0, allow_flash := true) -> void:
	skyline.position.z = -d
	ocean_node.position.z = -d - 220.0
	sailboats_root.position.z = -d

	# Occasional distant sheet lightning in Rain (respects reduce_flash!)
	if rain_amt > 0.35 and allow_flash:
		if t_sec >= _next_lightning:
			_lightning = 1.0
			_next_lightning = t_sec + rng.randf_range(5.5, 13.0)
	_lightning = maxf(0.0, _lightning - 0.045)

	sky_mat.set_shader_parameter("rain_amt", rain_amt)
	sky_mat.set_shader_parameter("time_sec", t_sec)
	sky_mat.set_shader_parameter("lightning", _lightning if allow_flash else 0.0)

	surface.set_shader_parameter("player_z", -d)
	surface.set_shader_parameter("player_x", player_x + Drive.bend_for(d, current_biome))
	surface.set_shader_parameter("headlights_on", 1.0 if lights_on else 0.0)
	surface.set_shader_parameter("player_braking", 1.0 if player_braking else 0.0)
	surface.set_shader_parameter("underglow_col", underglow_col)
	surface.set_shader_parameter("underglow_on", 1.0 if underglow_on else 0.0)
	surface.set_shader_parameter("rain_amt", rain_amt)
	surface.set_shader_parameter("police_z", police_z)
	surface.set_shader_parameter("police_beacon", police_beacon)
	surface.set_shader_parameter("traffic_tail_z", traffic_tail_z)
	surface.set_shader_parameter("traffic_tail_x", traffic_tail_x)
	surface.set_shader_parameter("traffic_tail_on", traffic_tail_on)
	surface.set_shader_parameter("time_sec", t_sec)
	water_mat.set_shader_parameter("time_sec", t_sec)
	water_mat.set_shader_parameter("rain_amt", rain_amt)

	for sb in sailboats:
		sb.node.position.y = -0.82 + sin(t_sec * 1.4 + float(sb.phase)) * 0.14
		sb.node.rotation.z = sin(t_sec * 1.1 + float(sb.phase)) * 0.05

	for holder in sections:
		var offset: float = -holder.position.z - d
		holder.visible = offset > -TILE - 135.0 and offset < far

	for il in intersection_lights:
		var st_ph := fmod(maxf(0.0, elapsed + float(il.idx) * 4.5), Drive.LIGHT_CYCLE)
		var st := 0 if st_ph < 9.0 else (1 if st_ph < 11.5 else 2)
		var bs: Array = il.bulbs
		var gs: Array = il.glows
		bs[0].albedo_color = Color(1.0, 0.14, 0.12) if st == 2 else Color(0.20, 0.05, 0.05)
		bs[1].albedo_color = Color(1.0, 0.78, 0.12) if st == 1 else Color(0.20, 0.16, 0.04)
		bs[2].albedo_color = Color(0.18, 1.0, 0.42) if st == 0 else Color(0.05, 0.18, 0.08)
		gs[0].albedo_color = Color(1.0, 0.14, 0.12, 0.82 if st == 2 else 0.0)
		gs[1].albedo_color = Color(1.0, 0.78, 0.12, 0.76 if st == 1 else 0.0)
		gs[2].albedo_color = Color(0.18, 1.0, 0.42, 0.72 if st == 0 else 0.0)

	bay.visible = parking
	if parking and marker != null:
		var rem := park_goal - d
		marker.visible = d < park_goal + 14.0
		marker.text = "P  %+.0f m" % rem if rem < 0.0 else "P  %d m" % int(rem)
		marker.pixel_size = clampf(0.015 + absf(rem) * 0.00045, 0.016, 0.045)

func _strip(g: Geo, x: float, a: float, b: float, w: float, col: Color, y := 0.013) -> void:
	g.face(Vector3(x - w * 0.5, y, a), Vector3(x + w * 0.5, y, a), Vector3(x + w * 0.5, y, b), Vector3(x - w * 0.5, y, b), col)

func _build_section(id: int, biome_id: int) -> ArrayMesh:
	var g := Geo.new()
	var is_night := biome_id == Drive.BIOME_NIGHT
	var is_canyon := biome_id == Drive.BIOME_CANYON
	var is_coast := biome_id == Drive.BIOME_COAST
	var road_tint := Color(0.125, 0.140, 0.174, 0.08) if is_night else (Color(0.20, 0.178, 0.168, 0.08) if is_canyon else ASPHALT)
	var walk_col := Color(0.74, 0.48, 0.34, 0.32) if is_canyon else (Color(0.24, 0.26, 0.32, 0.32) if is_night else CONCRETE)

	for i in 16:
		var z := -float(i) * 4.0
		_strip(g, 0, z, z - 4.0, 15.9, road_tint, 0.0)
		_strip(g, 13.0, z, z - 4.0, 10.2, walk_col, -0.01)
		_strip(g, -9.8, z, z - 4.0, 3.8, walk_col, -0.02)
		if is_coast:
			_strip(g, -18.5, z, z - 4.0, 16.0, Color(0.92, 0.77, 0.54, 0.32), -0.92)
		if is_canyon:
			_strip(g, -22.0, z, z - 4.0, 22.0, Color(0.66, 0.40, 0.26, SOLID), -0.08)
			_strip(g, 26.0, z, z - 4.0, 24.0, Color(0.60, 0.36, 0.24, SOLID), -0.08)
		_strip(g, 0, z, z - 0.03, 15.9, Color(0.22, 0.22, 0.24, 0.14), 0.002)
		_strip(g, -5.85, z, z - 4.0, 0.16, YELLOW_LINE, 0.014)
		_strip(g, -6.12, z, z - 4.0, 0.09, YELLOW_LINE, 0.014)
		_strip(g, 5.83, z, z - 4.0, 0.16, LINE_COL, 0.014)
		for side in [-1, 1]:
			var sx: float = side * 7.98
			if i % 2 == 0:
				_strip(g, side * 1.9, z - 0.5, z - 3.65, 0.15, LINE_COL, 0.015)
				var stud_col := Color(1.0, 0.96, 0.65, EMISSIVE) if is_night else LINE_COL
				g.box(Vector3(side * 1.9, 0.022, z - 4.0), Vector3(0.14, 0.028, 0.14), stud_col, false)
			# Painted alternating motorsport kerb edge strips in Night/Coast
			var kerb_col := Color(0.88, 0.24, 0.20, 0.32) if (i % 2 == 0 and (is_night or is_canyon)) else walk_col
			g.box(Vector3(sx, 0.11, z - 2.0), Vector3(0.30, 0.24, 4.0), kerb_col, false)
		g.box(Vector3(-8.45, 0.28, z - 2.0), Vector3(0.42, 0.56, 4.0), Color(0.62, 0.58, 0.55, 0.32) if not is_night else Color(0.22, 0.25, 0.32, 0.32), false)
		g.box(Vector3(-8.45, 0.78, z), Vector3(0.12, 0.68, 0.12), Color(0.22, 0.25, 0.30, SOLID), false)
		g.box(Vector3(-8.45, 0.94, z - 2.0), Vector3(0.11, 0.09, 4.0), Color(0.32, 0.35, 0.42, SOLID), false)
		if i % 4 == 2:
			var ref_col := Color(1.0, 0.68, 0.18, EMISSIVE) if is_night else Color(1.0, 0.58, 0.15, SOLID)
			g.box(Vector3(-8.36, 0.94, z - 0.5), Vector3(0.05, 0.12, 0.34), ref_col, false)

		if is_coast:
			g.box(Vector3(11.8, 0.42, z - 2.0), Vector3(1.4, 0.86, 4.0), Color(0.18, 0.38, 0.24, SOLID), false)
			if i % 4 == 0:
				_palm(g, -9.2, z - 1.8, rng.randf_range(6.8, 10.8))
				_palm(g, 10.6, z - 5.2, rng.randf_range(7.2, 11.4))
			if i == 8 and (id % 2 == 0):
				_beach_umbrella(g, -14.5, z)
			if i == 12 and id == 2:
				_beach_cabana(g, -17.5, z)
			if i % 8 == 1:
				_lamp(g, 8.5, z, false)
			if i % 4 == 0:
				_building(g, Vector3(23.5, 0, z - 8.2), 14.5, rng.randf_range(16.0, 58.0), 14.0, i + id, biome_id)
		elif biome_id == Drive.BIOME_METRO:
			if i % 8 == 2:
				_lamp(g, 8.45, z, false)
				_lamp(g, -8.7, z, false, -1.0)
			if i == 6 and (id % 2 == 1):
				_bus_stop(g, 10.2, z)
			if i % 4 == 0:
				_building(g, Vector3(21.5, 0, z - 6.0), 14.0, rng.randf_range(24.0, 72.0), 13.5, i + id, biome_id)
				_building(g, Vector3(-20.0, 0, z - 6.0), 14.0, rng.randf_range(20.0, 62.0), 13.5, i + id + 2, biome_id)
			if i % 8 == 5:
				_street_tree(g, 10.0, z)
		elif is_night:
			if i % 4 == 0:
				_lamp(g, 8.55, z, true)
				_lamp(g, -8.65, z, true, -1.0)
			if i % 4 == 0:
				_building(g, Vector3(23.0, 0, z - 7.5), 14.0, rng.randf_range(28.0, 76.0), 14.0, i + id, biome_id)
				_building(g, Vector3(-24.0, 0, z - 7.5), 14.0, rng.randf_range(24.0, 68.0), 14.0, i + id + 3, biome_id)
			if i % 6 == 3:
				g.box(Vector3(-8.2, 0.85, z), Vector3(0.18, 0.45, 0.45), Color(0.18, 0.90, 1.0, EMISSIVE), false)
		elif is_canyon:
			if i % 4 == 0:
				_canyon_mesa(g, -20.5 - rng.randf_range(0.0, 7.0), z - 4.0, rng.randf_range(14.0, 29.0), i + id)
				_canyon_mesa(g, 21.0 + rng.randf_range(0.0, 7.0), z - 4.0, rng.randf_range(15.0, 31.0), i + id + 5)
			if i % 3 == 0:
				_pine(g, -11.4, z - 2.0, rng.randf_range(3.8, 6.4))
				_pine(g, 11.4, z - 6.0, rng.randf_range(4.2, 7.2))
			if i % 7 == 2:
				_cactus(g, -14.2, z - 1.0)
				_cactus(g, 14.4, z - 3.5)
			if i % 8 == 1:
				_lamp(g, 8.45, z, false)

	if id == 1 or id == 3:
		if is_night:
			_neon_arch(g, id)
		elif is_canyon:
			_canyon_arch(g)
		elif biome_id != Drive.BIOME_METRO:
			_gantry(g)
	return g.mesh(surface)

func _beach_cabana(g: Geo, x: float, z: float) -> void:
	for sx in [-1.5, 1.5]:
		for sz in [-1.2, 1.2]:
			g.pole(Vector3(x + sx, -0.92, z + sz), Vector3(x + sx, 1.35, z + sz), 0.09, Color(0.76, 0.64, 0.46, SOLID), 0.09, 6)
	g.box(Vector3(x, 1.48, z), Vector3(3.4, 0.24, 2.8), Color(0.96, 0.94, 0.88, SOLID), false)
	g.box(Vector3(x, 1.66, z), Vector3(2.8, 0.16, 2.2), Color(0.14, 0.56, 0.68, SOLID), false)

func _beach_umbrella(g: Geo, x: float, z: float) -> void:
	g.pole(Vector3(x, -0.92, z), Vector3(x, 1.55, z), 0.08, Color(0.85, 0.80, 0.72, SOLID), 0.07, 6)
	g.pole(Vector3(x, 1.35, z), Vector3(x, 1.98, z), 1.72, Color(0.96, 0.34, 0.24, SOLID), 0.12, 8, false)
	g.pole(Vector3(x, 1.42, z), Vector3(x, 1.90, z), 1.35, Color(0.98, 0.96, 0.90, SOLID), 0.10, 8, false)

func _bus_stop(g: Geo, x: float, z: float) -> void:
	g.box(Vector3(x, 1.45, z), Vector3(2.2, 0.14, 4.4), Color(0.14, 0.45, 0.56, SOLID), false)
	for sz in [-1.9, 1.9]:
		g.box(Vector3(x + 0.9, 0.72, z + sz), Vector3(0.14, 1.45, 0.14), Color(0.24, 0.28, 0.34, SOLID), false)
	g.box(Vector3(x + 0.95, 0.9, z), Vector3(0.08, 1.3, 3.6), Color(0.75, 0.90, 1.0, EMISSIVE), false)

func _street_tree(g: Geo, x: float, z: float) -> void:
	g.box(Vector3(x, 0.24, z), Vector3(1.4, 0.48, 1.4), Color(0.55, 0.54, 0.52, 0.32), false)
	g.pole(Vector3(x, 0.48, z), Vector3(x, 2.5, z), 0.18, Color(0.32, 0.23, 0.16, SOLID), 0.12, 6)
	g.pole(Vector3(x, 2.2, z), Vector3(x, 4.4, z), 1.35, Color(0.18, 0.44, 0.22, SOLID), 0.55, 8, false)

func _cactus(g: Geo, x: float, z: float) -> void:
	var c := Color(0.22, 0.42, 0.24, SOLID)
	g.pole(Vector3(x, -0.08, z), Vector3(x, 3.1, z), 0.22, c, 0.18, 6)
	g.pole(Vector3(x, 1.5, z), Vector3(x + 0.65, 1.7, z), 0.14, c, 0.12, 5)
	g.pole(Vector3(x + 0.65, 1.65, z), Vector3(x + 0.65, 2.45, z), 0.12, c, 0.10, 5)

func _canyon_arch(g: Geo) -> void:
	# Uniform base sandstone so road.gdshader procedural horizontal strata flows seamlessly across the arch!
	var stone := Color(0.68, 0.35, 0.22, SOLID)
	for seg in 12:
		var t0 := float(seg) / 12.0 * PI
		var t1 := float(seg + 1) / 12.0 * PI
		var p0 := Vector3(cos(t0) * 16.0, sin(t0) * 15.0 - 0.4, -32.0)
		var p1 := Vector3(cos(t1) * 16.0, sin(t1) * 15.0 - 0.4, -32.0)
		var r0 := lerpf(5.6, 2.35, sin(t0))
		var r1 := lerpf(5.6, 2.35, sin(t1))
		g.pole(p0, p1, r0, stone, r1, 12, true)

func _canyon_mesa(g: Geo, x: float, z: float, h: float, seed_i: int) -> void:
	var pal := [Color(0.70, 0.35, 0.23, SOLID), Color(0.56, 0.28, 0.21, SOLID), Color(0.78, 0.44, 0.27, SOLID)]
	var c1: Color = pal[seed_i % 3]
	var c2: Color = pal[(seed_i + 1) % 3]
	var p := Vector3(x, -0.25, z)
	# Broad talus apron + stepped stratified canyon cliff walls
	g.pole(p, p + Vector3.UP * (h * 0.22), 11.2, c2, 8.2, 10, false)
	g.pole(p + Vector3.UP * (h * 0.20), p + Vector3.UP * (h * 0.62), 8.3, c1, 5.4, 10, false)
	g.pole(p + Vector3.UP * (h * 0.60), p + Vector3.UP * (h * 0.90), 5.6, c2, 4.4, 10, false)
	g.pole(p + Vector3.UP * (h * 0.88), p + Vector3.UP * h, 4.6, c1, 3.8, 10, false)

func _lamp(g: Geo, x: float, z: float, bright: bool, dir := 1.0) -> void:
	var p := Vector3(x, 0, z)
	var metal := Color(0.22, 0.24, 0.28, SOLID)
	var bulb := Color(1.0, 0.90, 0.65, EMISSIVE) if not bright else Color(0.80, 0.95, 1.0, EMISSIVE)
	g.pole(p, p + Vector3.UP * 7.2, 0.11, metal, 0.055, 6)
	g.pole(p + Vector3.UP * 7.2, p + Vector3(-1.3 * dir, 7.9, 0), 0.058, metal, 0.05, 6)
	g.pole(p + Vector3(-1.3 * dir, 7.9, 0), p + Vector3(-3.4 * dir, 7.9, 0), 0.05, metal, 0.045, 6)
	g.box(p + Vector3(-3.4 * dir, 7.88, 0), Vector3(1.25, 0.14, 0.36), metal, false)
	g.box(p + Vector3(-3.4 * dir, 7.78, 0), Vector3(1.12, 0.07, 0.28), bulb, false)
	if dir > 0.0 and not bright:
		g.box(p + Vector3(-0.55, 4.65, 0), Vector3(0.92, 2.45, 0.07), Color(0.08, 0.48, 0.52, SOLID), false)
		for k in 3:
			g.box(p + Vector3(-0.55, 4.05 + k * 0.42, 0.06), Vector3(0.64, 0.16, 0.04), Color(0.76, 1.0, 0.29, EMISSIVE), false)

func _neon_arch(g: Geo, id: int) -> void:
	var steel := Color(0.14, 0.16, 0.22, SOLID)
	var accent := Color(0.18, 0.92, 1.0, EMISSIVE) if id == 1 else Color(1.0, 0.28, 0.72, EMISSIVE)
	for side in [-1, 1]:
		g.box(Vector3(side * 8.6, 4.2, -32.0), Vector3(0.55, 8.4, 0.75), steel, false)
		g.box(Vector3(side * 8.28, 4.2, -32.0), Vector3(0.14, 7.8, 0.24), accent, false)
	g.box(Vector3(0, 8.2, -32.0), Vector3(17.8, 0.58, 0.80), steel, false)
	g.box(Vector3(0, 7.86, -32.0), Vector3(17.2, 0.16, 0.26), accent, false)
	g.box(Vector3(0, 8.54, -32.0), Vector3(17.2, 0.10, 0.22), accent, false)

func _palm(g: Geo, x: float, z: float, h: float) -> void:
	var p := Vector3(x, 0, z)
	# Gentle coastal lean curved across 3 tapered bark segments
	var lean := rng.randf_range(-1.4, 1.4)
	var p1 := p + Vector3(lean * 0.28, h * 0.36, rng.randf_range(-0.18, 0.18))
	var p2 := p + Vector3(lean * 0.72, h * 0.72, rng.randf_range(-0.22, 0.22))
	var crown := p + Vector3(lean, h, 0.0)
	g.pole(p, p1, 0.27, Color(0.32, 0.24, 0.19, SOLID), 0.21, 7)
	g.pole(p1, p2, 0.21, Color(0.39, 0.29, 0.22, SOLID), 0.16, 7)
	g.pole(p2, crown, 0.16, Color(0.45, 0.34, 0.26, SOLID), 0.12, 7)
	for ck in 3:
		var ca := float(ck) * TAU / 3.0
		g.box(crown + Vector3(cos(ca) * 0.26, -0.22, sin(ca) * 0.26), Vector3(0.24, 0.24, 0.24), Color(0.30, 0.19, 0.10, SOLID), false)
	for i in 14:
		var a := float(i) * 2.4
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var length := rng.randf_range(2.5, 3.9)
		var up := 1.0 - float(i) * 0.15
		var col := Color(0.34, 0.52, 0.20, SOLID).lerp(Color(0.08, 0.22, 0.15, SOLID), float(i) / 14.0)
		var last := crown
		for j in range(1, 5):
			var t := float(j) / 4.0
			var tip := crown + dir * t * length + Vector3.UP * (up * t + sin(t * PI) * 0.90 - t * t * 0.55)
			var w := (1.08 - t) * 0.48
			for k in [-1, 1]:
				var leaf: Vector3 = side * float(k) * w - dir * 0.24 - Vector3.UP * 0.24
				g.face(last, tip, tip + leaf, last + leaf * 0.78, col if k < 0 else Color(col.r * 0.82, col.g * 0.82, col.b * 0.82, SOLID))
			last = tip

func _pine(g: Geo, x: float, z: float, h: float) -> void:
	var p := Vector3(x, 0, z)
	g.pole(p + Vector3.UP * 0.01, p + Vector3.UP * 0.04, 1.55 * (h / 5.0), Color(0.18, 0.12, 0.09, 0.32), 0.15, 8, false)
	g.pole(p, p + Vector3.UP * (h * 0.40), 0.23, Color(0.28, 0.19, 0.13, SOLID), 0.14, 6)
	var greens := [Color(0.10, 0.22, 0.14, SOLID), Color(0.13, 0.26, 0.16, SOLID), Color(0.16, 0.30, 0.18, SOLID), Color(0.19, 0.34, 0.21, SOLID), Color(0.22, 0.37, 0.23, SOLID)]
	var tilt := Vector3(rng.randf_range(-0.18, 0.18), 0.0, rng.randf_range(-0.18, 0.18))
	for layer in 5:
		var y0 := h * (0.20 + layer * 0.155)
		var y1 := y0 + h * 0.24
		var r := (2.05 - layer * 0.36) * (h / 5.2) * rng.randf_range(0.92, 1.08)
		g.pole(p + Vector3.UP * y0 + tilt * (float(layer) * 0.35), p + Vector3.UP * y1 + tilt * (float(layer + 1) * 0.35), r, greens[layer], 0.14 + (0.04 if layer < 4 else -0.06), 7, false)

func _building(g: Geo, p: Vector3, w: float, h: float, depth: float, kind: int, biome_id: int) -> void:
	var stones := [
		Color(0.89, 0.80, 0.70, 0.32),
		Color(0.76, 0.77, 0.74, 0.32),
		Color(0.84, 0.61, 0.48, 0.32),
		Color(0.92, 0.88, 0.82, 0.32),
	]
	if biome_id == Drive.BIOME_NIGHT:
		stones = [
			Color(0.20, 0.24, 0.32, 0.32),
			Color(0.16, 0.19, 0.27, 0.32),
			Color(0.23, 0.21, 0.31, 0.32),
			Color(0.15, 0.20, 0.28, 0.32),
		]
	var stone: Color = stones[kind % stones.size()]
	var glass: Color = [GLASS_A, GLASS_B, GLASS_C][kind % 3]
	g.box(p + Vector3.UP * h * 0.5, Vector3(w, h, depth), glass, false)
	g.box(p + Vector3.UP * (h + 0.9), Vector3(w * 0.62, 1.8, depth * 0.64), stone, false)
	# Glowing crown trim on Night skyscrapers + aviation spires on tall towers
	if biome_id == Drive.BIOME_NIGHT and h > 36.0:
		var crown_c: Color = [Color(0.18, 0.92, 1.0, EMISSIVE), Color(1.0, 0.32, 0.68, EMISSIVE), Color(0.76, 1.0, 0.29, EMISSIVE)][kind % 3]
		g.box(p + Vector3.UP * (h + 0.1), Vector3(w + 0.4, 0.32, depth + 0.4), crown_c, false)
	if h > 46.0:
		g.pole(p + Vector3.UP * (h + 1.8), p + Vector3.UP * (h + 11.2), 0.24, stone, 0.08, 6)
		g.box(p + Vector3.UP * (h + 11.4), Vector3(0.50, 0.50, 0.50), Color(1.0, 0.14, 0.12, EMISSIVE), false)
	for i in range(1, int(h / 3.4) + 1):
		var y := float(i) * 3.4
		g.box(p + Vector3.UP * y, Vector3(w + 0.22, 0.28, depth + 0.22), stone, false)
	for i in 5:
		var t := float(i) / 4.0 - 0.5
		var fin_x := -w * 0.5 if p.x > 0 else w * 0.5
		g.box(p + Vector3(fin_x, h * 0.5, t * depth), Vector3(0.22, h, 0.28), stone, false)
	var face_x := -w * 0.5 if p.x > 0 else w * 0.5
	var dir_in := -1.0 if p.x > 0 else 1.0
	var awning_col: Color = [Color(0.08, 0.56, 0.60, SOLID), Color(0.82, 0.32, 0.22, SOLID), Color(0.18, 0.32, 0.58, SOLID)][kind % 3]
	g.box(p + Vector3(face_x + dir_in * 1.3, 3.45, 0), Vector3(2.8, 0.42, depth * 0.94), awning_col, false)
	if biome_id == Drive.BIOME_NIGHT or kind % 2 == 0:
		var neon_c: Color = [Color(1.0, 0.78, 0.36, EMISSIVE), Color(0.20, 0.92, 1.0, EMISSIVE), Color(1.0, 0.34, 0.68, EMISSIVE)][kind % 3]
		g.box(p + Vector3(face_x + dir_in * 2.72, 3.55, 0), Vector3(0.08, 0.18, depth * 0.86), neon_c, false)
	for k in [-1, 1]:
		g.box(p + Vector3(face_x + dir_in * 2.1, 1.7, k * depth * 0.42), Vector3(0.42, 3.4, 0.42), stone, false)

func _gantry(g: Geo) -> void:
	var steel := Color(0.24, 0.28, 0.34, SOLID)
	g.box(Vector3(8.5, 4.0, -39.0), Vector3(0.42, 8.0, 0.42), steel, false)
	g.box(Vector3(1.4, 7.7, -39.0), Vector3(14.0, 0.40, 0.38), steel, false)
	for x in Drive.LANES:
		g.box(Vector3(x, 7.4, -38.7), Vector3(3.55, 1.75, 0.16), Color(0.88, 0.92, 0.88, 0.36), false)
		g.box(Vector3(x, 7.4, -38.58), Vector3(3.42, 1.62, 0.10), Color(0.06, 0.40, 0.40, SOLID), false)
		var base := Vector3(x, 6.85, -38.50)
		g.box(base + Vector3.UP * 0.54, Vector3(0.18, 1.04, 0.05), Color(1.0, 1.0, 1.0, EMISSIVE), false)
		for k in [-1, 1]:
			g.pole(base + Vector3(k * 0.48, 0.64, 0), base + Vector3.UP * 1.13, 0.10, Color(1.0, 1.0, 1.0, EMISSIVE), 0.10, 6)

func _build_backdrop(biome_id: int) -> void:
	var g := Geo.new()
	var is_night := biome_id == Drive.BIOME_NIGHT
	var is_canyon := biome_id == Drive.BIOME_CANYON
	for side in [-1, 1]:
		# Smooth rolling coastal headlands / canyon mesas (no spiky sawtooth triangles!)
		for layer in 2:
			var m_lit := Color(0.24, 0.22, 0.34, SOLID) if layer == 0 else Color(0.16, 0.17, 0.30, SOLID)
			var m_shd := Color(0.12, 0.13, 0.24, SOLID) if layer == 0 else Color(0.10, 0.12, 0.22, SOLID)
			if is_canyon:
				m_lit = Color(0.76, 0.40, 0.26, SOLID) if layer == 0 else Color(0.58, 0.29, 0.21, SOLID)
				m_shd = Color(0.42, 0.21, 0.20, SOLID) if layer == 0 else Color(0.30, 0.16, 0.17, SOLID)
			elif is_night:
				m_lit = Color(0.08, 0.10, 0.20, SOLID) if layer == 0 else Color(0.05, 0.07, 0.14, SOLID)
				m_shd = Color(0.03, 0.04, 0.09, SOLID) if layer == 0 else Color(0.02, 0.03, 0.07, SOLID)
			var z_ridge := float(side) * (360.0 - float(layer) * 78.0)
			var steps := 36
			var span := 1080.0 / float(steps)
			var heights := PackedFloat32Array()
			heights.resize(steps + 1)
			for j in (steps + 1):
				var t := float(j) * 0.42 + float(layer) * 2.1 + float(side) * 0.8
				var broad := 18.0 + (26.0 if is_canyon else 16.0) * (0.5 + 0.5 * sin(t))
				var mid := 8.5 * (0.5 + 0.5 * sin(t * 2.1 + 1.3))
				var roll := 4.5 * (0.5 + 0.5 * cos(t * 3.3 - 0.5))
				var h_val := (broad + mid + roll) * (0.68 if biome_id == Drive.BIOME_COAST else 1.0)
				# Broad low dip on Sunset Coast sea side for open Pacific sunset horizon feel
				if biome_id == Drive.BIOME_COAST and j < steps / 2:
					h_val *= lerpf(0.32, 1.0, float(j) / float(steps / 2))
				heights[j] = h_val
			for j in steps:
				var x0 := -540.0 + float(j) * span
				var x1 := x0 + span
				var h0 := heights[j]
				var h1 := heights[j + 1]
				var p0 := Vector3(x0, h0, z_ridge)
				var p1 := Vector3(x1, h1, z_ridge)
				var b0 := Vector3(x0, -18.0, z_ridge - float(side) * 28.0)
				var b1 := Vector3(x1, -18.0, z_ridge - float(side) * 28.0)
				# Shade by real slope direction facing sun vs shadow side!
				var face_col := m_lit if h1 >= h0 else m_shd
				var mix_c := m_lit.lerp(m_shd, clampf(0.5 - (h1 - h0) * 0.08, 0.15, 0.85))
				mix_c.a = SOLID
				g.face(b0, p0, p1, b1, mix_c if not is_canyon else face_col)
		if not is_canyon:
			for i in 48:
				var x := rng.randf_range(-138.0, 118.0)
				if biome_id == Drive.BIOME_COAST and x < 18.0:
					continue
				var h := rng.randf_range(16.0, 68.0) * (0.42 if x < -65.0 else 1.0)
				var p := Vector3(x, -6, side * rng.randf_range(158.0, 255.0))
				var tint := (Color(0.14, 0.19, 0.28, 0.58) if is_night else Color(0.26, 0.36, 0.46, 0.58)).lerp(
					Color(0.32, 0.28, 0.44, 0.58) if is_night else Color(0.62, 0.52, 0.58, 0.58), rng.randf())
				g.box(p + Vector3.UP * h * 0.5, Vector3(10.0, h, 10.0), tint, false)
				if i % 4 == 1:
					g.box(p + Vector3.UP * h, Vector3(5.0, h * 0.22, 5.0), tint, false)
					g.pole(p + Vector3.UP * h, p + Vector3.UP * (h + 15.0), 0.30, tint, 0.12, 6)
	Geo.instance(skyline, g.mesh(distant_mat))
