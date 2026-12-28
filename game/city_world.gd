extends Node3D

# Doctrate Driving v4.0 — PEAK Streaming 3D City Grid World Builder
# Streams 72m x 72m 4-way intersection tiles around the player (3x3 mobile, 5x5 desktop):
# - Zebra crosswalks, stop bars, double-yellow medians, dashed lanes, corner kerbs
# - 4 varied building archetypes per block corner (glass tower, cafe awning+sign, stepped midrise, office)
# - Live 4-way cantilevered traffic lights w/ glowing halos synced to CitySim
# - Animated floating 3D turn-arrow chevron, construction barricades, and glowing P parking bay!

const Geo = preload("res://game/geo.gd")
const Drive = preload("res://game/drive.gd")
const CitySim = preload("res://game/city_sim.gd")
const CityShader = preload("res://game/city_prop.gdshader")
const HorizonShader = preload("res://game/horizon.gdshader")
const FacadeTex = preload("res://assets/facade_v4.png")
const AsphaltTex = preload("res://assets/asphalt_v4.png")
const CloudsTex = preload("res://assets/clouds_v4.png")
const ParkingPadTex = preload("res://assets/parking_pad.png")

const GRID := CitySim.GRID # 72.0
const HALF := GRID * 0.5 # 36.0
const ROAD_H := CitySim.ROAD_HALF # 7.0

const C_ASPH := Color(0.155, 0.168, 0.200, 0.08)
const C_WALK := Color(0.68, 0.67, 0.65, 0.30)
const C_LINE := Color(0.96, 0.96, 0.92, 0.36)
const C_YEL := Color(0.98, 0.72, 0.18, 0.36)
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
var bar_nodes := []
var current_biome := -1
var _bulb_mesh: SphereMesh
var _bulb_mats := [] # Shared 6 immutable materials [ [r_off,r_on], [a_off,a_on], [g_off,g_on] ]
var _tile_radius := 2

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
	add_child(tiles_root)
	add_child(horizon_ring)
	add_child(dynamic_root)
	dynamic_root.add_child(turn_arrow)
	dynamic_root.add_child(park_decal)

func _build_turn_arrow() -> void:
	# Unmistakable upright illuminated opaque gantry arrow (zero transparent Z-sorting artifacts!)
	turn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	turn_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	turn_mat.albedo_color = Color("4ade80")
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	bg_mat.albedo_color = Color("0c1420")
	var rim_mat := StandardMaterial3D.new()
	rim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rim_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	rim_mat.albedo_color = Color("334155")
	var plate := BoxMesh.new()
	plate.size = Vector3(3.1, 2.7, 0.16)
	var p_mi := MeshInstance3D.new()
	p_mi.mesh = plate
	p_mi.material_override = bg_mat
	p_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	turn_arrow.add_child(p_mi)
	var rim := BoxMesh.new()
	rim.size = Vector3(3.32, 2.92, 0.10)
	var r_mi := MeshInstance3D.new()
	r_mi.mesh = rim
	r_mi.material_override = rim_mat
	r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	turn_arrow.add_child(r_mi)

	var shaft := BoxMesh.new()
	shaft.size = Vector3(0.56, 1.35, 0.40)
	var s_mi := MeshInstance3D.new()
	s_mi.mesh = shaft
	s_mi.material_override = turn_mat
	s_mi.position = Vector3(0.0, -0.32, 0.0)
	s_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	turn_head.add_child(s_mi)
	var wing := BoxMesh.new()
	wing.size = Vector3(0.48, 1.28, 0.40)
	for side in [-1.0, 1.0]:
		var w_mi := MeshInstance3D.new()
		w_mi.mesh = wing
		w_mi.material_override = turn_mat
		w_mi.position = Vector3(side * 0.42, 0.38, 0.0)
		w_mi.rotation.z = side * 0.78
		w_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		turn_head.add_child(w_mi)
	turn_arrow.add_child(turn_head)
	turn_arrow.visible = false

func _build_parking_decal() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(3.15, 5.55)
	park_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	park_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	park_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	park_mat.albedo_texture = ParkingPadTex
	park_mat.albedo_color = Color("38bdf8dd")
	park_decal.mesh = pm
	park_decal.material_override = park_mat
	park_decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	park_decal.visible = false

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
	# Rebuild tiles & distant horizon skyline ring for new biome palette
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
		var dist := hr.randf_range(168.0, 218.0)
		var bw := hr.randf_range(16.0, 34.0)
		var bd := hr.randf_range(14.0, 26.0)
		var bh := hr.randf_range(38.0, 96.0) if not is_canyon else hr.randf_range(32.0, 74.0)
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
				g.box(p + Vector3.UP * (bh + 6.0), Vector3(bw * 0.55, 12.0, bd * 0.55), col.darkened(0.12), false)
	var mi := Geo.instance(horizon_ring, g.mesh(city_mat))
	mi.extra_cull_margin = 60.0

func _tile_hash(gx: int, gz: int, s: int) -> int:
	return absi((gx * 73856093) ^ (gz * 19349663) ^ (s * 83492791))

func _build_tile(cell: Vector2i) -> Dictionary:
	var root := Node3D.new()
	root.position = Vector3(float(cell.x) * GRID, 0.0, float(cell.y) * GRID)
	var g := Geo.new()
	var is_night := current_biome == Drive.BIOME_NIGHT
	var is_canyon := current_biome == Drive.BIOME_CANYON

	# 1. Non-overlapping ground roadbed cross (eliminates center intersection z-fighting!)
	g.face(Vector3(-ROAD_H, 0, -ROAD_H), Vector3(ROAD_H, 0, -ROAD_H), Vector3(ROAD_H, 0, ROAD_H), Vector3(-ROAD_H, 0, ROAD_H), C_ASPH)
	g.face(Vector3(-ROAD_H, 0, -HALF), Vector3(ROAD_H, 0, -HALF), Vector3(ROAD_H, 0, -ROAD_H), Vector3(-ROAD_H, 0, -ROAD_H), C_ASPH)
	g.face(Vector3(-ROAD_H, 0, ROAD_H), Vector3(ROAD_H, 0, ROAD_H), Vector3(ROAD_H, 0, HALF), Vector3(-ROAD_H, 0, HALF), C_ASPH)
	g.face(Vector3(-HALF, 0, -ROAD_H), Vector3(-ROAD_H, 0, -ROAD_H), Vector3(-ROAD_H, 0, ROAD_H), Vector3(-HALF, 0, ROAD_H), C_ASPH)
	g.face(Vector3(ROAD_H, 0, -ROAD_H), Vector3(HALF, 0, -ROAD_H), Vector3(HALF, 0, ROAD_H), Vector3(ROAD_H, 0, ROAD_H), C_ASPH)

	# 2. Double-yellow centerlines + dashed white lane dividers + stop bars + zebra crosswalks!
	for s_dir in [-1.0, 1.0]:
		# N-S arm lines
		var z0: float = s_dir * 12.2
		var z1: float = s_dir * HALF
		var z_lo := minf(z0, z1); var z_hi := maxf(z0, z1)
		for yl in [-0.16, 0.16]:
			g.box(Vector3(yl, 0.014, (z_lo + z_hi) * 0.5), Vector3(0.11, 0.01, z_hi - z_lo), C_YEL, false)
		for side in [-1.0, 1.0]:
			var dz := z_lo + 2.0
			while dz < z_hi - 2.0:
				g.box(Vector3(side * 3.5, 0.014, dz + 1.5), Vector3(0.12, 0.01, 2.8), C_LINE, false)
				dz += 6.2
		# Stop bar
		g.box(Vector3(s_dir * 3.5, 0.016, s_dir * 11.4), Vector3(6.6, 0.01, 0.42), C_LINE, false)
		# Zebra crosswalk stripes across N-S arm
		for k in range(-5, 6):
			g.box(Vector3(float(k) * 1.18, 0.016, s_dir * 9.0), Vector3(0.62, 0.01, 2.8), C_LINE, false)

		# E-W arm lines
		var x0: float = s_dir * 12.2
		var x1: float = s_dir * HALF
		var x_lo := minf(x0, x1); var x_hi := maxf(x0, x1)
		for yl in [-0.16, 0.16]:
			g.box(Vector3((x_lo + x_hi) * 0.5, 0.014, yl), Vector3(x_hi - x_lo, 0.01, 0.11), C_YEL, false)
		for side in [-1.0, 1.0]:
			var dx := x_lo + 2.0
			while dx < x_hi - 2.0:
				g.box(Vector3(dx + 1.5, 0.014, side * 3.5), Vector3(2.8, 0.01, 0.12), C_LINE, false)
				dx += 6.2
		g.box(Vector3(s_dir * 11.4, 0.016, -s_dir * 3.5), Vector3(0.42, 0.01, 6.6), C_LINE, false)
		for k in range(-5, 6):
			g.box(Vector3(s_dir * 9.0, 0.016, float(k) * 1.18), Vector3(2.8, 0.01, 0.62), C_LINE, false)

	# 3. Four raised corner sidewalk blocks + red/white motorsport kerbs + architectural buildings!
	var block_span := HALF - ROAD_H # 29.0 m
	var b_center := ROAD_H + block_span * 0.5 # 21.5 m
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
			# Sidewalk slab inset cleanly behind kerb strip (zero coplanar vertical face z-fighting!)
			var walk_span := block_span - 0.44
			var walk_center := ROAD_H + 0.44 + walk_span * 0.5
			g.box(Vector3(sx * walk_center, 0.08, sz * walk_center), Vector3(walk_span, 0.16, walk_span), C_WALK, false)
			# Non-overlapping corner kerb cap + N-S / E-W alternating strips
			g.box(Vector3(sx * (ROAD_H + 0.22), 0.088, sz * (ROAD_H + 0.22)), Vector3(0.44, 0.176, 0.44), C_KERB_W, false)
			for ki in 6:
				var kc := C_KERB_R if (ki % 2 == 0) else C_KERB_W
				var seg_len := (block_span - 0.44) / 6.0
				var pos_t := ROAD_H + 0.44 + seg_len * (float(ki) + 0.5)
				g.box(Vector3(sx * (ROAD_H + 0.22), 0.088, sz * pos_t), Vector3(0.44, 0.176, seg_len - 0.01), kc, false)
				g.box(Vector3(sx * pos_t, 0.088, sz * (ROAD_H + 0.22)), Vector3(seg_len - 0.01, 0.176, 0.44), kc, false)

			# Multi-tier varied architecture OR lush canyon mesas!
			var bx: float = sx * (ROAD_H + 15.2)
			var bz: float = sz * (ROAD_H + 15.2)
			if is_canyon and (hval % 3 != 0):
				var mh := 14.0 + float(hval % 18)
				g.box(Vector3(bx, mh * 0.5, bz), Vector3(19.0, mh, 19.0), wall_pal[hval % wall_pal.size()], false)
				g.box(Vector3(bx, mh + 3.0, bz), Vector3(13.5, 6.0, 13.5), wall_pal[(hval + 1) % wall_pal.size()], false)
			else:
				var arch := hval % 4
				var bw := 17.5 + float((hval >> 2) % 4)
				var bd := 17.5 + float((hval >> 4) % 4)
				var bh := 18.0 + float((hval >> 6) % 24)
				var wcol: Color = wall_pal[hval % wall_pal.size()]
				g.box(Vector3(bx, bh * 0.5, bz), Vector3(bw, bh, bd), wcol, false)
				# Ground-floor shopfront podium + bracketed awning + glowing sign!
				g.box(Vector3(bx, 2.1, bz), Vector3(bw + 0.7, 4.2, bd + 0.7), wcol.darkened(0.28), false)
				g.box(Vector3(bx - sx * (bw * 0.5 + 0.9), 3.7, bz), Vector3(1.5, 0.22, bd * 0.72), awning_pal[hval % awning_pal.size()], false)
				g.box(Vector3(bx, 3.7, bz - sz * (bd * 0.5 + 0.9)), Vector3(bw * 0.72, 0.22, 1.5), awning_pal[(hval + 1) % awning_pal.size()], false)
				# Structural awning support poles grounding awnings into the sidewalk!
				for az_off in [-bd * 0.30, bd * 0.30]:
					g.pole(Vector3(bx - sx * (bw * 0.5 + 1.5), 0.16, bz + az_off), Vector3(bx - sx * (bw * 0.5 + 1.5), 3.62, bz + az_off), 0.07, Color(0.20, 0.22, 0.26, C_PROP), 0.06, 6)
				for ax_off in [-bw * 0.30, bw * 0.30]:
					g.pole(Vector3(bx + ax_off, 0.16, bz - sz * (bd * 0.5 + 1.5)), Vector3(bx + ax_off, 3.62, bz - sz * (bd * 0.5 + 1.5)), 0.07, Color(0.20, 0.22, 0.26, C_PROP), 0.06, 6)
				if is_night or arch == 1:
					var nc: Color = neon_pal[hval % neon_pal.size()]
					# Recessed dark fascia sign frame mounted flush on podium wall (zero floating butter sticks!)
					g.box(Vector3(bx - sx * (bw * 0.5 + 0.36), 4.32, bz), Vector3(0.14, 0.54, bd * 0.62), Color(0.08, 0.10, 0.14, C_PROP), false)
					g.box(Vector3(bx - sx * (bw * 0.5 + 0.44), 4.32, bz), Vector3(0.06, 0.28, bd * 0.54), nc, false)
					g.box(Vector3(bx, 4.32, bz - sz * (bd * 0.5 + 0.36)), Vector3(bw * 0.62, 0.54, 0.14), Color(0.08, 0.10, 0.14, C_PROP), false)
					g.box(Vector3(bx, 4.32, bz - sz * (bd * 0.5 + 0.44)), Vector3(bw * 0.54, 0.28, 0.06), nc, false)
				if arch == 0:
					# Glass tower setback crown + glowing night strip + roof antenna
					var th := 9.0 + float((hval >> 8) % 10)
					g.box(Vector3(bx, bh + th * 0.5, bz), Vector3(bw * 0.66, th, bd * 0.66), wcol.lightened(0.08), false)
					if is_night:
						g.box(Vector3(bx, bh + th + 0.3, bz), Vector3(bw * 0.68, 0.48, bd * 0.68), neon_pal[(hval + 1) % neon_pal.size()], false)
					g.pole(Vector3(bx, bh + th, bz), Vector3(bx, bh + th + 6.5, bz), 0.14, Color(0.32, 0.34, 0.38, C_PROP), 0.06, 6)
				elif arch == 2:
					# Stepped midrise with parapet coping + rooftop AC unit box
					g.box(Vector3(bx, bh + 0.45, bz), Vector3(bw + 0.5, 0.9, bd + 0.5), Color(0.26, 0.28, 0.32, C_PROP), false)
					g.box(Vector3(bx + 3.0, bh + 1.4, bz - 2.0), Vector3(3.4, 1.8, 2.8), Color(0.46, 0.48, 0.52, C_PROP), false)

			# Corner sidewalk tree planter & lush rounded broadleaf canopy (dark inner crown + airy outer clusters!)
			var tx: float = sx * (ROAD_H + 3.2)
			var tz: float = sz * (ROAD_H + 3.2)
			g.box(Vector3(tx, 0.28, tz), Vector3(2.2, 0.26, 2.2), Color(0.44, 0.43, 0.41, C_PROP), false)
			g.box(Vector3(tx, 0.42, tz), Vector3(1.75, 0.10, 1.75), Color(0.16, 0.12, 0.09, C_PROP), false)
			var trunk_c := Color(0.28, 0.20, 0.14, C_PROP)
			g.pole(Vector3(tx, 0.42, tz), Vector3(tx, 2.95, tz), 0.21, trunk_c, 0.13, 7)
			g.pole(Vector3(tx, 2.25, tz), Vector3(tx + sx * 0.85, 3.65, tz - sz * 0.35), 0.11, trunk_c, 0.06, 5)
			g.pole(Vector3(tx, 2.35, tz), Vector3(tx - sx * 0.72, 3.55, tz + sz * 0.58), 0.10, trunk_c, 0.06, 5)
			var leaf_c := Color(0.14, 0.38, 0.18, C_PROP) if not is_canyon else Color(0.24, 0.40, 0.16, C_PROP)
			if hval % 2 == 0 and not is_canyon:
				leaf_c = Color(0.19, 0.43, 0.19, C_PROP)
			# Rounded multi-lobe botanical crown (eliminates flat cone/mushroom look!)
			for lobe in [
				[Vector3(0.0, 4.10, 0.0), 1.62, 1.50, -0.14],
				[Vector3(sx * 0.96, 3.85, -sz * 0.42), 1.24, 1.15, -0.06],
				[Vector3(-sx * 0.84, 3.92, sz * 0.64), 1.18, 1.10, 0.04],
				[Vector3(sx * 0.34, 5.05, sz * 0.30), 1.16, 1.05, 0.12],
				[Vector3(-sx * 0.46, 4.78, -sz * 0.56), 1.04, 0.96, 0.08],
				[Vector3(sx * 0.58, 4.60, sz * 0.80), 0.92, 0.88, 0.06],
			]:
				var lc: Color = leaf_c.lightened(float(lobe[3])) if float(lobe[3]) > 0.0 else leaf_c.darkened(-float(lobe[3]))
				lc.a = C_PROP
				var lp: Vector3 = Vector3(tx, 0.0, tz) + lobe[0]
				var lr: float = float(lobe[1])
				var lh: float = float(lobe[2])
				g.pole(lp + Vector3.DOWN * lh * 0.52, lp + Vector3.UP * lh * 0.02, lr * 0.66, lc.darkened(0.18), lr * 0.98, 8)
				g.pole(lp + Vector3.UP * lh * 0.02, lp + Vector3.UP * lh * 0.42, lr * 0.98, lc, lr * 0.72, 8)
				g.pole(lp + Vector3.UP * lh * 0.42, lp + Vector3.UP * lh * 0.66, lr * 0.72, lc.lightened(0.08), lr * 0.24, 8)

			# Sidewalk cobra-head streetlamp
			var lx: float = sx * (ROAD_H + 1.2)
			var lz: float = sz * 21.5
			g.pole(Vector3(lx, 0.16, lz), Vector3(lx, 6.6, lz), 0.11, Color(0.20, 0.23, 0.28, C_PROP), 0.08, 6)
			g.pole(Vector3(lx, 6.5, lz), Vector3(lx - sx * 2.2, 6.7, lz), 0.08, Color(0.20, 0.23, 0.28, C_PROP), 0.06, 6)
			g.box(Vector3(lx - sx * 2.2, 6.62, lz), Vector3(0.75, 0.14, 0.36), Color(1.0, 0.88, 0.62, C_EMIS), false)
			corner_idx += 1

	# 4. Overhead cantilevered traffic-light gantry masts with directional black visor housings!
	var pole_c := Color(0.14, 0.16, 0.20, C_PROP)
	var back_c := Color(0.06, 0.07, 0.09, C_PROP)
	for axis in [0, 1]:
		if axis == 0:
			# Controls N-S traffic (mounted along south/north edge)
			g.pole(Vector3(8.2, 0.16, -7.8), Vector3(8.2, 6.5, -7.8), 0.16, pole_c, 0.13, 6)
			g.pole(Vector3(8.2, 6.3, -7.8), Vector3(-6.0, 6.3, -7.8), 0.11, pole_c, 0.10, 6)
			for hx in [-2.0, 2.0]:
				g.box(Vector3(hx, 5.9, -7.8), Vector3(0.76, 1.92, 0.44), pole_c, false)
				g.box(Vector3(hx, 5.9, -7.8), Vector3(1.00, 2.12, 0.08), back_c, false)
		else:
			g.pole(Vector3(-7.8, 0.16, 8.2), Vector3(-7.8, 6.5, 8.2), 0.16, pole_c, 0.13, 6)
			g.pole(Vector3(-7.8, 6.3, 8.2), Vector3(-7.8, 6.3, -6.0), 0.11, pole_c, 0.10, 6)
			for hz in [-2.0, 2.0]:
				g.box(Vector3(-7.8, 5.9, hz), Vector3(0.44, 1.92, 0.76), pole_c, false)
				g.box(Vector3(-7.8, 5.9, hz), Vector3(0.08, 2.12, 1.00), back_c, false)

	var mi := Geo.instance(root, g.mesh(city_mat))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Dynamic traffic-light signal bulbs (share 6 immutable materials across ALL tiles!)
	var lights := []
	for spec in [
		[Vector3(2.0, 5.9, -7.56), false],
		[Vector3(-2.0, 5.9, -7.56), false],
		[Vector3(2.0, 5.9, -8.04), false],
		[Vector3(-2.0, 5.9, -8.04), false],
		[Vector3(-7.56, 5.9, 2.0), true],
		[Vector3(-7.56, 5.9, -2.0), true],
		[Vector3(-8.04, 5.9, 2.0), true],
		[Vector3(-8.04, 5.9, -2.0), true],
	]:
		var bp: Vector3 = spec[0]
		var ew: bool = bool(spec[1])
		var bulbs := []
		for bi in 3: # 0=R, 1=A, 2=G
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
	while bar_nodes.size() < csim.barricades.size():
		var holder := Node3D.new()
		var bg := Geo.new()
		# Soft grounded contact shadow base plate under legs + weighted rubber feet
		bg.box(Vector3(0.0, 0.02, 0.0), Vector3(2.9, 0.01, 0.72), Color(0.04, 0.05, 0.07, 0.08), false)
		for k in [-1, 1]:
			bg.box(Vector3(k * 1.15, 0.04, 0.0), Vector3(0.32, 0.08, 0.46), Color(0.10, 0.11, 0.13, C_PROP), false)
			bg.pole(Vector3(k * 1.15, 0.06, 0.0), Vector3(k * 1.15, 1.05, 0.0), 0.06, Color(0.25, 0.27, 0.30, C_PROP), 0.05, 6)
		bg.box(Vector3(0, 0.85, 0), Vector3(2.8, 0.34, 0.14), Color(0.96, 0.38, 0.08, C_PROP), false)
		bg.box(Vector3(0, 0.85, 0.08), Vector3(0.5, 0.32, 0.04), Color(0.96, 0.96, 0.96, C_PROP), false)
		bg.box(Vector3(-0.85, 0.85, 0.08), Vector3(0.45, 0.32, 0.04), Color(0.96, 0.96, 0.96, C_PROP), false)
		bg.box(Vector3(0.85, 0.85, 0.08), Vector3(0.45, 0.32, 0.04), Color(0.96, 0.96, 0.96, C_PROP), false)
		bg.box(Vector3(-1.15, 1.14, 0), Vector3(0.22, 0.22, 0.22), Color(1.0, 0.72, 0.08, C_EMIS), false)
		bg.box(Vector3(1.15, 1.14, 0), Vector3(0.22, 0.22, 0.22), Color(1.0, 0.72, 0.08, C_EMIS), false)
		Geo.instance(holder, bg.mesh(city_mat))
		dynamic_root.add_child(holder)
		bar_nodes.append(holder)
	for i in bar_nodes.size():
		var bn: Node3D = bar_nodes[i]
		bn.visible = i < csim.barricades.size()
		if bn.visible:
			var b: Dictionary = csim.barricades[i]
			bn.position = Vector3(float(b.x), 0.0, float(b.z))
			bn.rotation.y = PI * 0.5 if int(b.axis) == 1 else 0.0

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

	# Stream 3x3 (mobile) / 5x5 (desktop) tiles around player cell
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
			# Update live traffic light materials via shared 6-material pool (zero per-frame alloc!)
			for linfo in tiles[k].lights:
				var st := csim.light_state_for_axis(k, bool(linfo.ew)) # 0=G, 1=A, 2=R
				if int(linfo.state) == st:
					continue
				linfo.state = st
				var bulbs: Array = linfo.bulbs
				(bulbs[0] as MeshInstance3D).material_override = _bulb_mats[0][1 if st == 2 else 0]
				(bulbs[1] as MeshInstance3D).material_override = _bulb_mats[1][1 if st == 1 else 0]
				(bulbs[2] as MeshInstance3D).material_override = _bulb_mats[2][1 if st == 0 else 0]

	_sync_barricades(csim)

	# Floating upright illuminated gantry chevron arrow facing approaching driver!
	var nj := csim.next_junction()
	if csim.mode != CitySim.M_FREE_CITY and nj.has("pos"):
		var np: Vector2 = nj.pos
		turn_arrow.visible = true
		turn_arrow.position = Vector3(np.x, 4.1 + sin(time_sec * 4.5) * 0.28, np.y)
		turn_arrow.rotation = Vector3(0.0, -float(csim.cur_dir) * PI * 0.5, 0.0)
		var turn_i: int = int(nj.turn)
		turn_head.rotation.z = float(-turn_i) * PI * 0.5
		turn_mat.albedo_color = Color("4ade80") if int(nj.state) == 0 else (Color("fbbf24") if int(nj.state) == 1 else Color("ff5238"))
	else:
		turn_arrow.visible = false

	# Illuminated P parking bay floor pad!
	if csim.mode == CitySim.M_PARK:
		park_decal.visible = true
		park_decal.position = Vector3(csim.park_pos.x, 0.04, csim.park_pos.y)
		park_decal.rotation.y = -csim.park_yaw
		park_mat.albedo_color = Color("4ade80ee") if csim.park_aligned else (Color("f59e0bdd") if (csim.park_requires_rev and not csim.park_reversed) else Color("38bdf8dd"))
	else:
		park_decal.visible = false
