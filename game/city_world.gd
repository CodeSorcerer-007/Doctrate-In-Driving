extends Node3D

# Doctrate Driving — Dr. Driving 1.73 Exact 140m City Grid 3D World Builder
# Matches DrWorld's exact geometry:
# - 140 x 140 m block pitch, 20 m wide roads (ROAD_HALF = 10.0), 3 lanes per side (3.2 m each)
# - Raised center split medians matching DrWorld.centersplit (x/z ±70, half-width 0.22, len 120)
# - Full-width twin-frame construction barricades matching DrWorld.barricades (half-width 9.5)
# - Illuminated CHECKPOINT finish gate matching DrWorld.checkpoint
# - Yellow/green PARKING BAY decal matching DrWorld.parking + in_parking_lot
# - 3D Driver (crash scene) & Professor (VIP/Parking completion) figures
# - Overhead cantilevered traffic lights & floating upright 3D turn-arrow chevron

const Geo = preload("res://game/geo.gd")
const Drive = preload("res://game/drive.gd")
const CitySim = preload("res://game/city_sim.gd")
const CityShader = preload("res://game/city_prop.gdshader")
const HorizonShader = preload("res://game/horizon.gdshader")
const FacadeTex = preload("res://assets/facade_v4.png")
const AsphaltTex = preload("res://assets/asphalt_v4.png")
const CloudsTex = preload("res://assets/clouds_v4.png")
const ParkingPadTex = preload("res://assets/parking_pad.png")

const GRID := CitySim.GRID # 140.0
const HALF := GRID * 0.5 # 70.0
const ROAD_H := CitySim.ROAD_HALF # 10.0

const C_ASPH := Color(0.155, 0.168, 0.200, 0.08)
const C_WALK := Color(0.68, 0.67, 0.65, 0.30)
const C_LINE := Color(0.96, 0.96, 0.92, 0.36)
const C_YEL := Color(0.98, 0.72, 0.18, 0.36)
const C_MEDIAN := Color(0.56, 0.58, 0.62, 0.34)
const C_KERB_R := Color(0.84, 0.20, 0.16, 0.34)
const C_KERB_W := Color(0.92, 0.92, 0.90, 0.34)
const C_EMIS := 0.82
const C_PROP := 0.96

var env_node := WorldEnvironment.new()
var sky_mat := ShaderMaterial.new()
var city_mat := ShaderMaterial.new()
var tiles := {} # Vector2i -> {node, lights: Array}
var tiles_root := Node3D.new()
var dynamic_root := Node3D.new()
var horizon_ring := Node3D.new()
var turn_arrow := Node3D.new()
var turn_head := Node3D.new()
var turn_mat := StandardMaterial3D.new()
var park_decal := MeshInstance3D.new()
var park_mat := StandardMaterial3D.new()
var checkpoint_gate := Node3D.new()
var driver_fig := Node3D.new()
var professor_fig := Node3D.new()
var bar_nodes := []
var current_biome := -1
var _bulb_mesh: SphereMesh
var _bulb_mats := [] # Shared 6 immutable materials
var _tile_radius := 1

func _ready() -> void:
	_tile_radius = 1 if OS.has_feature("mobile") else 2

func create() -> void:
	env_node.environment = Environment.new()
	env_node.environment.background_mode = Environment.BG_SKY
	env_node.environment.sky = Sky.new()
	sky_mat.shader = HorizonShader
	sky_mat.set_shader_parameter("clouds_tex", CloudsTex)
	env_node.environment.sky.sky_material = sky_mat
	env_node.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env_node.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	add_child(env_node)

	city_mat.shader = CityShader
	city_mat.set_shader_parameter("facade_tex", FacadeTex)
	city_mat.set_shader_parameter("grain_tex", AsphaltTex)
	city_mat.set_shader_parameter("grid_pitch", GRID)
	city_mat.set_shader_parameter("road_half", ROAD_H)

	_bulb_mesh = SphereMesh.new()
	_bulb_mesh.radius = 0.24
	_bulb_mesh.height = 0.48
	_bulb_mesh.radial_segments = 8
	_bulb_mesh.rings = 5

	_bulb_mats.clear()
	for pair in [
		[Color("2b1212"), Color("ff2e2e")],
		[Color("2b2412"), Color("ffbe1f")],
		[Color("122b1b"), Color("22e068")],
	]:
		var row := []
		for col_v in pair:
			var sm := StandardMaterial3D.new()
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sm.albedo_color = col_v
			row.append(sm)
		_bulb_mats.append(row)

	_build_turn_arrow()
	_build_parking_decal()
	_build_checkpoint_gate()
	_build_figures()
	add_child(tiles_root)
	add_child(horizon_ring)
	add_child(dynamic_root)
	dynamic_root.add_child(turn_arrow)
	dynamic_root.add_child(park_decal)
	dynamic_root.add_child(checkpoint_gate)
	dynamic_root.add_child(driver_fig)
	dynamic_root.add_child(professor_fig)

func _build_turn_arrow() -> void:
	turn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	turn_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	turn_mat.albedo_color = Color("4ade80")
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.albedo_color = Color("0c1420")
	var rim_mat := StandardMaterial3D.new()
	rim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rim_mat.albedo_color = Color("334155")
	var plate := BoxMesh.new()
	plate.size = Vector3(3.6, 3.1, 0.16)
	var p_mi := MeshInstance3D.new()
	p_mi.mesh = plate
	p_mi.material_override = bg_mat
	p_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	turn_arrow.add_child(p_mi)
	var rim := BoxMesh.new()
	rim.size = Vector3(3.85, 3.35, 0.10)
	var r_mi := MeshInstance3D.new()
	r_mi.mesh = rim
	r_mi.material_override = rim_mat
	r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	turn_arrow.add_child(r_mi)

	var shaft := BoxMesh.new()
	shaft.size = Vector3(0.64, 1.50, 0.40)
	var s_mi := MeshInstance3D.new()
	s_mi.mesh = shaft
	s_mi.material_override = turn_mat
	s_mi.position = Vector3(0.0, -0.35, 0.0)
	s_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	turn_head.add_child(s_mi)
	var wing := BoxMesh.new()
	wing.size = Vector3(0.54, 1.42, 0.40)
	for side in [-1.0, 1.0]:
		var w_mi := MeshInstance3D.new()
		w_mi.mesh = wing
		w_mi.material_override = turn_mat
		w_mi.position = Vector3(side * 0.48, 0.42, 0.0)
		w_mi.rotation.z = side * 0.78
		w_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		turn_head.add_child(w_mi)
	turn_arrow.add_child(turn_head)
	turn_arrow.visible = false

func _build_parking_decal() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(3.2, 5.6)
	park_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	park_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	park_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	park_mat.albedo_texture = ParkingPadTex
	park_mat.albedo_color = Color("facc15ee")
	park_decal.mesh = pm
	park_decal.material_override = park_mat
	park_decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	park_decal.visible = false

func _build_checkpoint_gate() -> void:
	var g := Geo.new()
	# Checkered finish strip spanning full 20m road width (DrWorld checkpoint hx=10, hy=2)
	for i in 20:
		var col := Color(0.98, 0.98, 0.98, C_LINE.a) if (i % 2 == 0) else Color(0.08, 0.09, 0.12, C_PROP)
		g.box(Vector3(-9.5 + float(i), 0.03, -0.5), Vector3(1.0, 0.02, 1.0), col, false)
		g.box(Vector3(-9.5 + float(i), 0.03, 0.5), Vector3(1.0, 0.02, 1.0), Color(0.08, 0.09, 0.12, C_PROP) if (i % 2 == 0) else Color(0.98, 0.98, 0.98, C_LINE.a), false)
	# Twin glowing finish pylons & overhead arch bar
	for sx in [-1.0, 1.0]:
		g.pole(Vector3(sx * 10.6, 0.0, 0.0), Vector3(sx * 10.6, 6.8, 0.0), 0.28, Color(0.18, 0.20, 0.24, C_PROP), 0.22, 8)
		g.box(Vector3(sx * 10.6, 3.4, 0.0), Vector3(0.42, 4.5, 0.42), Color(0.76, 1.0, 0.28, C_EMIS), false)
	g.box(Vector3(0.0, 6.7, 0.0), Vector3(21.8, 1.15, 0.52), Color(0.08, 0.11, 0.16, C_PROP), false)
	g.box(Vector3(0.0, 6.7, 0.0), Vector3(19.0, 0.36, 0.58), Color(0.76, 1.0, 0.28, C_EMIS), false)
	Geo.instance(checkpoint_gate, g.mesh(city_mat))
	checkpoint_gate.visible = false

func _build_figures() -> void:
	# Driver figure (shown beside crashed car in ENDING orbit camera)
	var dg := Geo.new()
	dg.box(Vector3(0, 0.45, 0), Vector3(0.32, 0.72, 0.22), Color(0.18, 0.26, 0.42, C_PROP), false)
	dg.box(Vector3(0, 1.05, 0), Vector3(0.44, 0.52, 0.28), Color(0.94, 0.34, 0.16, C_PROP), false)
	dg.box(Vector3(0, 1.50, 0), Vector3(0.28, 0.28, 0.28), Color(0.94, 0.78, 0.64, C_PROP), false)
	for sx in [-1.0, 1.0]:
		dg.box(Vector3(sx * 0.30, 1.18, 0), Vector3(0.14, 0.48, 0.14), Color(0.94, 0.34, 0.16, C_PROP), false)
	Geo.instance(driver_fig, dg.mesh(city_mat))
	driver_fig.visible = false

	# Professor / VIP figure (shown waving at parking bay on mission success!)
	var pg := Geo.new()
	pg.box(Vector3(0, 0.45, 0), Vector3(0.32, 0.72, 0.22), Color(0.16, 0.16, 0.19, C_PROP), false)
	pg.box(Vector3(0, 1.05, 0), Vector3(0.44, 0.52, 0.28), Color(0.95, 0.94, 0.90, C_PROP), false)
	pg.box(Vector3(0, 1.50, 0), Vector3(0.28, 0.28, 0.28), Color(0.94, 0.78, 0.64, C_PROP), false)
	for sx in [-1.0, 1.0]:
		pg.box(Vector3(sx * 0.30, 1.24, 0), Vector3(0.14, 0.48, 0.14), Color(0.95, 0.94, 0.90, C_PROP), false)
	Geo.instance(professor_fig, pg.mesh(city_mat))
	professor_fig.visible = false

func apply_biome(biome_id: int) -> void:
	if biome_id == current_biome:
		return
	current_biome = biome_id
	var cfg: Dictionary = Drive.BIOMES[clampi(biome_id, 0, Drive.BIOMES.size() - 1)]
	sky_mat.set_shader_parameter("biome", biome_id)
	city_mat.set_shader_parameter("fog_color", cfg.fog_color)
	city_mat.set_shader_parameter("sun_dir", cfg.sun_dir)
	city_mat.set_shader_parameter("sun_tint", cfg.sun_tint)
	city_mat.set_shader_parameter("ambient_tint", cfg.ambient_tint)
	city_mat.set_shader_parameter("fog_density", float(cfg.fog_density))
	city_mat.set_shader_parameter("wetness", float(cfg.wetness))
	city_mat.set_shader_parameter("night_amt", float(cfg.night_amt))
	city_mat.set_shader_parameter("canyon_amt", 1.0 if biome_id == Drive.BIOME_CANYON else 0.0)
	for k in tiles.keys():
		var nd: Node3D = tiles[k].node
		tiles_root.remove_child(nd)
		nd.queue_free()
	tiles.clear()
	for c in horizon_ring.get_children():
		horizon_ring.remove_child(c)
		c.queue_free()
	_build_city_horizon()

func _build_city_horizon() -> void:
	var g := Geo.new()
	var is_night := current_biome == Drive.BIOME_NIGHT
	var is_canyon := current_biome == Drive.BIOME_CANYON
	var hr := RandomNumberGenerator.new()
	hr.seed = 909 + current_biome * 41
	var count := 48
	for i in count:
		var ang := float(i) * TAU / float(count) + hr.randf_range(-0.04, 0.04)
		var dist := hr.randf_range(240.0, 320.0)
		var bw := hr.randf_range(22.0, 44.0)
		var bd := hr.randf_range(18.0, 32.0)
		var bh := hr.randf_range(46.0, 118.0) if not is_canyon else hr.randf_range(38.0, 88.0)
		var col := Color(0.54, 0.62, 0.72, 0.58)
		if is_night:
			col = Color(0.16, 0.22, 0.34, 0.58)
		elif is_canyon:
			col = Color(0.62, 0.36, 0.26, C_PROP)
		var p := Vector3(cos(ang) * dist, -0.5, sin(ang) * dist)
		if is_canyon:
			g.pole(p, p + Vector3.UP * bh, bw * 0.65, col, bw * 0.36, 8, false)
		else:
			g.box(p + Vector3.UP * bh * 0.5, Vector3(bw, bh, bd), col, false)
			if i % 3 == 0:
				g.box(p + Vector3.UP * (bh + 7.0), Vector3(bw * 0.55, 14.0, bd * 0.55), col.darkened(0.12), false)
	var mi := Geo.instance(horizon_ring, g.mesh(city_mat))
	mi.extra_cull_margin = 80.0

func _tile_hash(gx: int, gz: int, s: int) -> int:
	return absi((gx * 73856093) ^ (gz * 19349663) ^ (s * 83492791))

func _build_tile(cell: Vector2i) -> Dictionary:
	var root := Node3D.new()
	root.position = Vector3(float(cell.x) * GRID, 0.0, float(cell.y) * GRID)
	var g := Geo.new()
	var is_night := current_biome == Drive.BIOME_NIGHT
	var is_canyon := current_biome == Drive.BIOME_CANYON

	# 1. Non-overlapping ground roadbed cross (20m wide roads across 140m block!)
	g.face(Vector3(-ROAD_H, 0, -ROAD_H), Vector3(ROAD_H, 0, -ROAD_H), Vector3(ROAD_H, 0, ROAD_H), Vector3(-ROAD_H, 0, ROAD_H), C_ASPH)
	g.face(Vector3(-ROAD_H, 0, -HALF), Vector3(ROAD_H, 0, -HALF), Vector3(ROAD_H, 0, -ROAD_H), Vector3(-ROAD_H, 0, -ROAD_H), C_ASPH)
	g.face(Vector3(-ROAD_H, 0, ROAD_H), Vector3(ROAD_H, 0, ROAD_H), Vector3(ROAD_H, 0, HALF), Vector3(-ROAD_H, 0, HALF), C_ASPH)
	g.face(Vector3(-HALF, 0, -ROAD_H), Vector3(-ROAD_H, 0, -ROAD_H), Vector3(-ROAD_H, 0, ROAD_H), Vector3(-HALF, 0, ROAD_H), C_ASPH)
	g.face(Vector3(ROAD_H, 0, -ROAD_H), Vector3(HALF, 0, -ROAD_H), Vector3(HALF, 0, ROAD_H), Vector3(ROAD_H, 0, ROAD_H), C_ASPH)

	# 2. Raised physical center split barriers (exact match to DrWorld.centersplit ±70, hx=0.22, hy=60!)
	#    + 3-lane dashed dividers at ±3.2 & ±6.4 + stop bars + zebra crosswalks!
	for s_dir in [-1.0, 1.0]:
		# N-S arm (from 10.0 to 70.0)
		var z_lo: float = minf(s_dir * 10.2, s_dir * HALF)
		var z_hi: float = maxf(s_dir * 10.2, s_dir * HALF)
		var z_len: float = z_hi - z_lo
		var z_mid: float = (z_lo + z_hi) * 0.5
		g.box(Vector3(0.0, 0.14, z_mid), Vector3(0.44, 0.28, z_len), C_MEDIAN, false)
		for yl in [-0.30, 0.30]:
			g.box(Vector3(yl, 0.015, z_mid), Vector3(0.11, 0.01, z_len), C_YEL, false)
		for side in [-1.0, 1.0]:
			for lane_div in [3.2, 6.4]:
				var dz := z_lo + 4.0
				while dz < z_hi - 2.0:
					g.box(Vector3(side * lane_div, 0.014, dz + 1.5), Vector3(0.12, 0.01, 2.8), C_LINE, false)
					dz += 6.8
		# Stop bar & zebra crosswalk
		g.box(Vector3(s_dir * 5.0, 0.016, s_dir * 13.6), Vector3(9.4, 0.01, 0.44), C_LINE, false)
		for k in range(-7, 8):
			g.box(Vector3(float(k) * 1.24, 0.016, s_dir * 11.2), Vector3(0.64, 0.01, 2.8), C_LINE, false)

		# E-W arm
		var x_lo: float = minf(s_dir * 10.2, s_dir * HALF)
		var x_hi: float = maxf(s_dir * 10.2, s_dir * HALF)
		var x_len: float = x_hi - x_lo
		var x_mid: float = (x_lo + x_hi) * 0.5
		g.box(Vector3(x_mid, 0.14, 0.0), Vector3(x_len, 0.28, 0.44), C_MEDIAN, false)
		for yl in [-0.30, 0.30]:
			g.box(Vector3(x_mid, 0.015, yl), Vector3(x_len, 0.01, 0.11), C_YEL, false)
		for side in [-1.0, 1.0]:
			for lane_div in [3.2, 6.4]:
				var dx := x_lo + 4.0
				while dx < x_hi - 2.0:
					g.box(Vector3(dx + 1.5, 0.014, side * lane_div), Vector3(2.8, 0.01, 0.12), C_LINE, false)
					dx += 6.8
		g.box(Vector3(s_dir * 13.6, 0.016, -s_dir * 5.0), Vector3(0.44, 0.01, 9.4), C_LINE, false)
		for k in range(-7, 8):
			g.box(Vector3(s_dir * 11.2, 0.016, float(k) * 1.24), Vector3(2.8, 0.01, 0.64), C_LINE, false)

	# 3. Four raised corner sidewalk blocks (60x60m) + red/white motorsport kerbs + architectural buildings!
	var block_span := HALF - ROAD_H # 60.0 m
	var wall_pal := [
		Color(0.90, 0.84, 0.75, 0.58),
		Color(0.60, 0.74, 0.88, 0.58),
		Color(0.84, 0.58, 0.46, 0.58),
		Color(0.50, 0.66, 0.78, 0.58),
		Color(0.76, 0.74, 0.70, 0.58),
	]
	if is_canyon:
		wall_pal = [
			Color(0.78, 0.48, 0.34, 0.58),
			Color(0.68, 0.38, 0.26, 0.58),
			Color(0.84, 0.58, 0.40, 0.58),
			Color(0.62, 0.44, 0.36, 0.58),
			Color(0.76, 0.52, 0.38, 0.58),
		]
	var awning_pal := [Color(0.08, 0.54, 0.60, C_PROP), Color(0.82, 0.24, 0.20, C_PROP), Color(0.20, 0.44, 0.78, C_PROP), Color(0.88, 0.56, 0.14, C_PROP)]
	var neon_pal := [Color(0.14, 0.88, 1.0, C_EMIS), Color(1.0, 0.24, 0.62, C_EMIS), Color(0.76, 1.0, 0.28, C_EMIS), Color(1.0, 0.72, 0.22, C_EMIS)]

	var corner_idx := 0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var hval := _tile_hash(cell.x, cell.y, corner_idx + 3)
			var walk_span := block_span - 0.50
			var walk_center := ROAD_H + 0.50 + walk_span * 0.5
			g.box(Vector3(sx * walk_center, 0.09, sz * walk_center), Vector3(walk_span, 0.18, walk_span), C_WALK, false)
			g.box(Vector3(sx * (ROAD_H + 0.25), 0.10, sz * (ROAD_H + 0.25)), Vector3(0.50, 0.20, 0.50), C_KERB_W, false)
			for ki in 10:
				var kc := C_KERB_R if (ki % 2 == 0) else C_KERB_W
				var seg_len := (block_span - 0.50) / 10.0
				var pos_t := ROAD_H + 0.50 + seg_len * (float(ki) + 0.5)
				g.box(Vector3(sx * (ROAD_H + 0.25), 0.10, sz * pos_t), Vector3(0.50, 0.20, seg_len - 0.02), kc, false)
				g.box(Vector3(sx * pos_t, 0.10, sz * (ROAD_H + 0.25)), Vector3(seg_len - 0.02, 0.20, 0.50), kc, false)

			# Pair of varied buildings along the 60m block so avenues look dense & alive!
			for sub_b in 2:
				var bv := hval + sub_b * 131
				var bx: float = sx * (ROAD_H + (18.5 if sub_b == 0 else 44.0))
				var bz: float = sz * (ROAD_H + (18.5 if sub_b == 0 else 21.0))
				if sub_b == 1 and bv % 2 == 0:
					bx = sx * (ROAD_H + 20.5)
					bz = sz * (ROAD_H + 44.5)
				if is_canyon and (bv % 3 != 0):
					var mh := 18.0 + float(bv % 22)
					g.box(Vector3(bx, mh * 0.5, bz), Vector3(21.0, mh, 21.0), wall_pal[bv % wall_pal.size()], false)
					g.box(Vector3(bx, mh + 3.5, bz), Vector3(14.5, 7.0, 14.5), wall_pal[(bv + 1) % wall_pal.size()], false)
				else:
					var arch := bv % 4
					var bw := 20.0 + float((bv >> 2) % 5)
					var bd := 20.0 + float((bv >> 4) % 5)
					var bh := 22.0 + float((bv >> 6) % 28)
					var wcol: Color = wall_pal[bv % wall_pal.size()]
					g.box(Vector3(bx, bh * 0.5, bz), Vector3(bw, bh, bd), wcol, false)
					g.box(Vector3(bx, 2.2, bz), Vector3(bw + 0.7, 4.4, bd + 0.7), wcol.darkened(0.28), false)
					if sub_b == 0:
						g.box(Vector3(bx - sx * (bw * 0.5 + 0.9), 3.8, bz), Vector3(1.6, 0.22, bd * 0.72), awning_pal[bv % awning_pal.size()], false)
						g.box(Vector3(bx, 3.8, bz - sz * (bd * 0.5 + 0.9)), Vector3(bw * 0.72, 0.22, 1.6), awning_pal[(bv + 1) % awning_pal.size()], false)
						if is_night or arch == 1:
							var nc: Color = neon_pal[bv % neon_pal.size()]
							g.box(Vector3(bx - sx * (bw * 0.5 + 0.36), 4.4, bz), Vector3(0.14, 0.56, bd * 0.60), Color(0.08, 0.10, 0.14, C_PROP), false)
							g.box(Vector3(bx - sx * (bw * 0.5 + 0.44), 4.4, bz), Vector3(0.06, 0.28, bd * 0.52), nc, false)
							g.box(Vector3(bx, 4.4, bz - sz * (bd * 0.5 + 0.36)), Vector3(bw * 0.60, 0.56, 0.14), Color(0.08, 0.10, 0.14, C_PROP), false)
							g.box(Vector3(bx, 4.4, bz - sz * (bd * 0.5 + 0.44)), Vector3(bw * 0.52, 0.28, 0.06), nc, false)
					if arch == 0:
						var th := 10.0 + float((bv >> 8) % 12)
						g.box(Vector3(bx, bh + th * 0.5, bz), Vector3(bw * 0.66, th, bd * 0.66), wcol.lightened(0.08), false)
						if is_night:
							g.box(Vector3(bx, bh + th + 0.3, bz), Vector3(bw * 0.68, 0.50, bd * 0.68), neon_pal[(bv + 1) % neon_pal.size()], false)
						g.pole(Vector3(bx, bh + th, bz), Vector3(bx, bh + th + 7.0, bz), 0.15, Color(0.32, 0.34, 0.38, C_PROP), 0.06, 6)
					elif arch == 2:
						g.box(Vector3(bx, bh + 0.45, bz), Vector3(bw + 0.5, 0.9, bd + 0.5), Color(0.26, 0.28, 0.32, C_PROP), false)
						g.box(Vector3(bx + 3.0, bh + 1.4, bz - 2.0), Vector3(3.6, 1.8, 3.0), Color(0.46, 0.48, 0.52, C_PROP), false)

			# Corner sidewalk tree planter & lush rounded broadleaf canopy
			var tx: float = sx * (ROAD_H + 3.6)
			var tz: float = sz * (ROAD_H + 3.6)
			g.box(Vector3(tx, 0.30, tz), Vector3(2.3, 0.28, 2.3), Color(0.44, 0.43, 0.41, C_PROP), false)
			var trunk_c := Color(0.28, 0.20, 0.14, C_PROP)
			g.pole(Vector3(tx, 0.42, tz), Vector3(tx, 3.1, tz), 0.22, trunk_c, 0.14, 7)
			var leaf_c_corner := Color(0.14, 0.38, 0.18, C_PROP) if not is_canyon else Color(0.24, 0.40, 0.16, C_PROP)
			for lobe in [
				[Vector3(0.0, 4.30, 0.0), 1.72, 1.56, -0.14],
				[Vector3(sx * 1.0, 4.05, -sz * 0.45), 1.28, 1.18, -0.06],
				[Vector3(-sx * 0.88, 4.10, sz * 0.65), 1.22, 1.12, 0.04],
			]:
				var lc: Color = leaf_c_corner.lightened(float(lobe[3])) if float(lobe[3]) > 0.0 else leaf_c_corner.darkened(-float(lobe[3]))
				lc.a = C_PROP
				var lp: Vector3 = Vector3(tx, 0.0, tz) + lobe[0]
				var lr: float = float(lobe[1])
				var lh: float = float(lobe[2])
				g.pole(lp + Vector3.DOWN * lh * 0.50, lp + Vector3.UP * lh * 0.02, lr * 0.66, lc.darkened(0.18), lr * 0.98, 8)
				g.pole(lp + Vector3.UP * lh * 0.02, lp + Vector3.UP * lh * 0.44, lr * 0.98, lc, lr * 0.72, 8)
				g.pole(lp + Vector3.UP * lh * 0.44, lp + Vector3.UP * lh * 0.66, lr * 0.72, lc.lightened(0.08), lr * 0.24, 8)

			# Streetlamps spaced along BOTH N-S and E-W arms of the 140m block + mid-block avenue trees & bollards
			var leaf_c := Color(0.14, 0.38, 0.18, C_PROP) if not is_canyon else Color(0.24, 0.40, 0.16, C_PROP)
			var mid_hue := float((hval >> 5) % 5 - 2) * 0.025
			var mid_leaf := Color(clampf(leaf_c.r + mid_hue, 0.05, 0.9), clampf(leaf_c.g + mid_hue * 0.8, 0.08, 0.9), clampf(leaf_c.b, 0.05, 0.9), C_PROP)
			for mt in [Vector2(sx * (ROAD_H + 3.6), sz * 39.0), Vector2(sx * 39.0, sz * (ROAD_H + 3.6))]:
				g.box(Vector3(mt.x, 0.28, mt.y), Vector3(2.1, 0.24, 2.1), Color(0.42, 0.41, 0.39, C_PROP), false)
				g.pole(Vector3(mt.x, 0.38, mt.y), Vector3(mt.x, 2.85, mt.y), 0.19, trunk_c, 0.12, 6)
				var th_m := 3.9 + float((hval >> 3) % 3) * 0.35
				for lobe_m in [[Vector3(0.0, th_m, 0.0), 1.55, 1.40, -0.10], [Vector3(sx * 0.72, th_m - 0.2, -sz * 0.42), 1.15, 1.05, 0.04]]:
					var lcm: Color = mid_leaf.lightened(float(lobe_m[3])) if float(lobe_m[3]) > 0.0 else mid_leaf.darkened(-float(lobe_m[3]))
					lcm.a = C_PROP
					var lpm: Vector3 = Vector3(mt.x, 0.0, mt.y) + lobe_m[0]
					var lrm: float = float(lobe_m[1])
					var lhm: float = float(lobe_m[2])
					g.pole(lpm + Vector3.DOWN * lhm * 0.50, lpm + Vector3.UP * lhm * 0.04, lrm * 0.64, lcm.darkened(0.18), lrm * 0.96, 7)
					g.pole(lpm + Vector3.UP * lhm * 0.04, lpm + Vector3.UP * lhm * 0.46, lrm * 0.96, lcm, lrm * 0.68, 7)
					g.pole(lpm + Vector3.UP * lhm * 0.46, lpm + Vector3.UP * lhm * 0.66, lrm * 0.68, lcm.lightened(0.08), lrm * 0.22, 7)
			# Subtle sidewalk curb bollards between lamp posts (grounds bare 60m aprons, safe outside drivable road)
			var bollard_c := Color(0.20, 0.22, 0.26, C_PROP)
			for bd_pos in [18.5, 32.5, 45.5]:
				g.pole(Vector3(sx * (ROAD_H + 1.05), 0.18, sz * bd_pos), Vector3(sx * (ROAD_H + 1.05), 0.96, sz * bd_pos), 0.08, bollard_c, 0.07, 6)
				g.pole(Vector3(sx * bd_pos, 0.18, sz * (ROAD_H + 1.05)), Vector3(sx * bd_pos, 0.96, sz * (ROAD_H + 1.05)), 0.08, bollard_c, 0.07, 6)
			for lamp_d in [26.0, 52.0]:
				var lx: float = sx * (ROAD_H + 1.4)
				var lz: float = sz * lamp_d
				g.pole(Vector3(lx, 0.18, lz), Vector3(lx, 6.8, lz), 0.11, Color(0.20, 0.23, 0.28, C_PROP), 0.08, 6)
				g.pole(Vector3(lx, 6.7, lz), Vector3(lx - sx * 2.4, 6.9, lz), 0.08, Color(0.20, 0.23, 0.28, C_PROP), 0.06, 6)
				g.box(Vector3(lx - sx * 2.4, 6.82, lz), Vector3(0.75, 0.14, 0.36), Color(1.0, 0.88, 0.62, C_EMIS), false)
				var ex: float = sx * lamp_d
				var ez: float = sz * (ROAD_H + 1.4)
				g.pole(Vector3(ex, 0.18, ez), Vector3(ex, 6.8, ez), 0.11, Color(0.20, 0.23, 0.28, C_PROP), 0.08, 6)
				g.pole(Vector3(ex, 6.7, ez), Vector3(ex, 6.9, ez - sz * 2.4), 0.08, Color(0.20, 0.23, 0.28, C_PROP), 0.06, 6)
				g.box(Vector3(ex, 6.82, ez - sz * 2.4), Vector3(0.36, 0.14, 0.75), Color(1.0, 0.88, 0.62, C_EMIS), false)
			corner_idx += 1

	# 4. Overhead cantilevered traffic-light gantries at 20m intersection perimeter (±11.2m)
	var pole_c := Color(0.14, 0.16, 0.20, C_PROP)
	var back_c := Color(0.06, 0.07, 0.09, C_PROP)
	g.pole(Vector3(11.4, 0.18, -10.8), Vector3(11.4, 6.7, -10.8), 0.18, pole_c, 0.14, 6)
	g.pole(Vector3(11.4, 6.5, -10.8), Vector3(-7.6, 6.5, -10.8), 0.12, pole_c, 0.10, 6)
	for hx in [-3.2, 3.2]:
		g.box(Vector3(hx, 6.1, -10.8), Vector3(0.80, 1.96, 0.44), pole_c, false)
		g.box(Vector3(hx, 6.1, -10.8), Vector3(1.04, 2.16, 0.08), back_c, false)

	g.pole(Vector3(-10.8, 0.18, 11.4), Vector3(-10.8, 6.7, 11.4), 0.18, pole_c, 0.14, 6)
	g.pole(Vector3(-10.8, 6.5, 11.4), Vector3(-10.8, 6.5, -7.6), 0.12, pole_c, 0.10, 6)
	for hz in [-3.2, 3.2]:
		g.box(Vector3(-10.8, 6.1, hz), Vector3(0.44, 1.96, 0.80), pole_c, false)
		g.box(Vector3(-10.8, 6.1, hz), Vector3(0.08, 2.16, 1.04), back_c, false)

	var mi := Geo.instance(root, g.mesh(city_mat))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var lights := []
	for spec in [
		[Vector3(3.2, 6.1, -10.56), false],
		[Vector3(-3.2, 6.1, -10.56), false],
		[Vector3(3.2, 6.1, -11.04), false],
		[Vector3(-3.2, 6.1, -11.04), false],
		[Vector3(-10.56, 6.1, 3.2), true],
		[Vector3(-10.56, 6.1, -3.2), true],
		[Vector3(-11.04, 6.1, 3.2), true],
		[Vector3(-11.04, 6.1, -3.2), true],
	]:
		var bp: Vector3 = spec[0]
		var ew: bool = bool(spec[1])
		var bulbs := []
		for bi in 3:
			var inst := MeshInstance3D.new()
			inst.mesh = _bulb_mesh
			inst.material_override = _bulb_mats[bi][0]
			inst.position = bp + Vector3(0, (1 - bi) * 0.50, 0)
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(inst)
			bulbs.append(inst)
		lights.append({"bulbs": bulbs, "ew": ew, "state": -1})

	tiles_root.add_child(root)
	return {"node": root, "lights": lights}

func _sync_barricades(csim: CitySim) -> void:
	# Render full 19m roadblock (DrWorld barricade half-width = 9.5) with 4 striped frames + beacons
	while bar_nodes.size() < csim.barricades.size():
		var holder := Node3D.new()
		var bg := Geo.new()
		for off in [-6.8, -2.3, 2.3, 6.8]:
			bg.box(Vector3(off, 0.02, 0.0), Vector3(3.8, 0.01, 0.85), Color(0.04, 0.05, 0.07, 0.08), false)
			for k in [-1, 1]:
				var px: float = off + float(k) * 1.35
				bg.box(Vector3(px, 0.05, 0.0), Vector3(0.36, 0.10, 0.58), Color(0.10, 0.11, 0.13, C_PROP), false)
				bg.pole(Vector3(px, 0.08, 0.0), Vector3(px, 1.18, 0.0), 0.07, Color(0.25, 0.27, 0.30, C_PROP), 0.06, 6)
			bg.box(Vector3(off, 0.92, 0), Vector3(3.5, 0.42, 0.18), Color(0.96, 0.38, 0.08, C_PROP), false)
			bg.box(Vector3(off, 0.92, 0.10), Vector3(0.65, 0.38, 0.04), Color(0.96, 0.96, 0.96, C_PROP), false)
			bg.box(Vector3(off - 1.05, 0.92, 0.10), Vector3(0.55, 0.38, 0.04), Color(0.96, 0.96, 0.96, C_PROP), false)
			bg.box(Vector3(off + 1.05, 0.92, 0.10), Vector3(0.55, 0.38, 0.04), Color(0.96, 0.96, 0.96, C_PROP), false)
			bg.box(Vector3(off - 1.35, 1.28, 0), Vector3(0.24, 0.24, 0.24), Color(1.0, 0.72, 0.08, C_EMIS), false)
			bg.box(Vector3(off + 1.35, 1.28, 0), Vector3(0.24, 0.24, 0.24), Color(1.0, 0.72, 0.08, C_EMIS), false)
		Geo.instance(holder, bg.mesh(city_mat))
		dynamic_root.add_child(holder)
		bar_nodes.append(holder)
	for i in bar_nodes.size():
		var bn: Node3D = bar_nodes[i]
		bn.visible = i < csim.barricades.size()
		if bn.visible:
			var b: Dictionary = csim.barricades[i]
			bn.position = Vector3(float(b["x"]), 0.0, float(b["z"]))
			bn.rotation.y = PI * 0.5 if int(b["axis"]) == 1 else 0.0

func update_city(csim: CitySim, wx_vis: float, wz_vis: float, yaw_vis: float, rain_amt: float, time_sec: float) -> void:
	apply_biome(csim.biome)
	var fwd := Vector2(sin(yaw_vis), -cos(yaw_vis))
	sky_mat.set_shader_parameter("rain_amt", rain_amt)
	sky_mat.set_shader_parameter("time_sec", time_sec)
	city_mat.set_shader_parameter("rain_amt", rain_amt)
	city_mat.set_shader_parameter("player_x", wx_vis)
	city_mat.set_shader_parameter("player_z", wz_vis)
	city_mat.set_shader_parameter("player_fwd_x", fwd.x)
	city_mat.set_shader_parameter("player_fwd_z", fwd.y)
	city_mat.set_shader_parameter("headlights_on", 1.0 if csim.headlights else 0.0)
	city_mat.set_shader_parameter("player_braking", 1.0 if csim.braking else 0.0)
	city_mat.set_shader_parameter("time_sec", time_sec)

	horizon_ring.position = Vector3(wx_vis, 0.0, wz_vis)
	var cc := Vector2i(int(roundf(wx_vis / GRID)), int(roundf(wz_vis / GRID)))
	var keep := {}
	for dz in range(-_tile_radius, _tile_radius + 1):
		for dx in range(-_tile_radius, _tile_radius + 1):
			var key := Vector2i(cc.x + dx, cc.y + dz)
			keep[key] = true
			if not tiles.has(key):
				tiles[key] = _build_tile(key)
	for k in tiles.keys():
		if not keep.has(k):
			var nd: Node3D = tiles[k].node
			tiles_root.remove_child(nd)
			nd.queue_free()
			tiles.erase(k)
		else:
			for linfo in tiles[k].lights:
				var st := csim.light_state_for_axis(k, bool(linfo.ew))
				if int(linfo.state) == st:
					continue
				linfo.state = st
				var bulbs: Array = linfo.bulbs
				(bulbs[0] as MeshInstance3D).material_override = _bulb_mats[0][1 if st == 2 else 0]
				(bulbs[1] as MeshInstance3D).material_override = _bulb_mats[1][1 if st == 1 else 0]
				(bulbs[2] as MeshInstance3D).material_override = _bulb_mats[2][1 if st == 0 else 0]

	_sync_barricades(csim)

	# Floating upright gantry turn arrow at upcoming junction
	var nj := csim.next_junction()
	if csim.mode != CitySim.M_FREE_CITY and not csim.parking_active and nj.has("pos"):
		var np: Vector2 = nj["pos"]
		var rel_i: int = int(nj.get("rel", 0))
		turn_arrow.visible = true
		turn_arrow.position = Vector3(np.x, 4.6 + sin(time_sec * 4.5) * 0.28, np.y)
		turn_arrow.rotation = Vector3(0.0, -float(csim.cur_dir) * PI * 0.5, 0.0)
		if rel_i == 1:
			turn_head.rotation.z = -PI * 0.5
		elif rel_i == 3:
			turn_head.rotation.z = PI * 0.5
		elif rel_i == 2:
			turn_head.rotation.z = PI
		else:
			turn_head.rotation.z = 0.0
		turn_mat.albedo_color = Color("4ade80") if int(nj["state"]) == 0 else Color("fbbf24")
	else:
		turn_arrow.visible = false

	# Checkered finish gate (DrWorld.checkpoint)
	if csim.checkpoint_active:
		checkpoint_gate.visible = true
		checkpoint_gate.position = Vector3(csim.checkpoint_pos.x, 0.0, csim.checkpoint_pos.y)
		checkpoint_gate.rotation.y = 0.0 if csim.checkpoint_horiz else PI * 0.5
	else:
		checkpoint_gate.visible = false

	# Yellow/Green parking bay pad (DrWorld.parking)
	if csim.parking_active:
		park_decal.visible = true
		park_decal.position = Vector3(csim.park_pos.x, 0.04, csim.park_pos.y)
		park_decal.rotation.y = -csim.park_yaw
		park_mat.albedo_color = Color("4ade80ee") if csim.in_parking_lot else Color("facc15dd")
	else:
		park_decal.visible = false

	# Driver figure (crash scene) & Professor figure (VIP/Parking drop-off)
	driver_fig.visible = csim.driver_active
	if driver_fig.visible:
		driver_fig.position = Vector3(csim.driver_pos.x, absf(sin(time_sec * 4.0)) * 0.14, csim.driver_pos.y)
	professor_fig.visible = csim.professor_active
	if professor_fig.visible:
		professor_fig.position = Vector3(csim.professor_pos.x, absf(sin(time_sec * 3.5)) * 0.12, csim.professor_pos.y)
		professor_fig.rotation.y = PI * 0.5 if csim.professor_horiz else 0.0
