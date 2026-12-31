extends Node3D

const Geo = preload("res://game/geo.gd")
const DecalShader = preload("res://game/decal.gdshader")
const EnamelShader = preload("res://game/enamel.gdshader")
const GhostShader = preload("res://game/ghost.gdshader")
const BeamShader = preload("res://game/beam.gdshader")
const EnvSunset = preload("res://assets/env_sunset.png")
const EnvDay = preload("res://assets/env_day.png")
const EnvNight = preload("res://assets/env_night.png")
const EnvCanyon = preload("res://assets/env_canyon.png")

const MAT_GLASS := Color(0.15, 0.22, 0.30, 0.12)
const MAT_RUBBER := Color(0.07, 0.08, 0.10, 0.30)
const MAT_TRIM := Color(0.13, 0.15, 0.20, 0.32)
const MAT_PAINT := Color(1.0, 1.0, 1.0, 0.48)
const MAT_TAIL := Color(1.0, 0.04, 0.04, 0.64)
const MAT_HEAD := Color(1.0, 0.96, 0.85, 0.74)
const MAT_SIG_L := Color(1.0, 0.62, 0.05, 0.82)
const MAT_SIG_R := Color(1.0, 0.62, 0.05, 0.89)
const MAT_BAR_R := Color(1.0, 0.04, 0.08, 0.94)
const MAT_BAR_B := Color(0.05, 0.34, 1.0, 0.94)
const MAT_CHROME := Color(0.86, 0.88, 0.92, 0.98)
const MAT_ROTOR := Color(0.46, 0.48, 0.52, 0.98)
const MAT_CARGO := Color(0.89, 0.90, 0.87, 0.98)
const MAT_CALIPER := Color(0.95, 0.20, 0.14, 0.98)
const MAT_PLATE := Color(0.95, 0.93, 0.86, 0.98)

const PALETTE := [
	Color("0984f8"), # Electric Azure
	Color("ff4518"), # Sunset Corsa
	Color("c5ff38"), # Volt Lime
	Color("e9eef5"), # Pearl Frost
	Color("7c3aed"), # Midnight Violet
	Color("16a34a"), # Emerald GT
	Color("f59e0b"), # Solar Gold
	Color("27313f"), # Titanium Slate
]
const PALETTE_NAMES := ["Azure", "Corsa", "Volt", "Pearl", "Violet", "Emerald", "Solar", "Slate"]

const RIM_PALETTE := [
	Color("cfd5de"), # Alloy Silver
	Color("1b2028"), # Matte Black
	Color("d4a74a"), # Bronze Gold
	Color("c2ff49"), # Lime Accent
]
const RIM_NAMES := ["Silver", "Matte", "Bronze", "Lime"]

const UNDERGLOW_PALETTE := [
	Color("000000"), # Off
	Color("c2ff49"), # Volt Lime
	Color("22d3ee"), # Neon Cyan
	Color("f43f5e"), # Hot Rose
	Color("a855f7"), # Electric Violet
]
const UNDERGLOW_NAMES := ["Off", "Volt", "Cyan", "Rose", "Violet"]

const PLATE_PRESETS := ["AZURE GT", "DRIFT", "APEX 01", "NITRO", "NIGHT", "BOSS", "SOLAR", "PRO"]

# Shared static caches to prevent GPU material/mesh churn across traffic spawns!
static var _shadow_tex: ImageTexture = null
static var _glow_tex: ImageTexture = null
static var _shared_shadow_mat: ShaderMaterial = null
static var _shared_glow_quad: QuadMesh = null
static var _shared_beam_mesh: PlaneMesh = null
static var _shared_beam_mat: ShaderMaterial = null
static var _shared_ghost_mat: ShaderMaterial = null
static var _shadow_meshes := {}

var enamel := ShaderMaterial.new()
var body_node := Node3D.new()
var tires := []
var front_hubs := []
var layer_nodes := []
var glow_tail_mats := []
var glow_head_mats := []
var glow_bar_r: StandardMaterial3D
var glow_bar_b: StandardMaterial3D
var underglow_mat: StandardMaterial3D
var underglow_strip: MeshInstance3D
var beam_nodes := []
var plate_label: Label3D
var kind_name := "coupe"
var cur_layer := 1
var wheel_r := 0.36
var is_detailed := false
var is_patrol := false
var is_ghost := false

static func get_shadow_tex() -> ImageTexture:
	if _shadow_tex != null:
		return _shadow_tex
	var w := 96
	var h := 128
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var nx := (float(x) / float(w - 1) * 2.0 - 1.0)
			var ny := (float(y) / float(h - 1) * 2.0 - 1.0)
			# Soft wide chassis ambient occlusion
			var dist := pow(pow(absf(nx) / 0.92, 3.0) + pow(absf(ny) / 0.92, 3.6), 1.0 / 3.2)
			var body_ao := clampf(1.0 - smoothstep(0.46, 1.04, dist), 0.0, 1.0)
			# Tight dark core right under floor pan and bumpers
			var core_d := pow(pow(absf(nx) / 0.78, 3.6) + pow(absf(ny) / 0.80, 4.2), 1.0 / 3.8)
			var core_ao := clampf(1.0 - smoothstep(0.48, 0.98, core_d), 0.0, 1.0)
			# Four crisp tire contact patches (grounds wheels directly onto asphalt!)
			var tire_ao := 0.0
			for wx_c in [-0.74, 0.74]:
				for wy_c in [-0.56, 0.56]:
					var td := Vector2((nx - wx_c) / 0.18, (ny - wy_c) / 0.16).length()
					tire_ao = maxf(tire_ao, clampf(1.0 - smoothstep(0.38, 1.12, td), 0.0, 1.0))
			var alpha := clampf(body_ao * 0.58 + core_ao * 0.48 + tire_ao * 0.70, 0.0, 0.94)
			img.set_pixel(x, y, Color(0.008, 0.010, 0.018, alpha))
	_shadow_tex = ImageTexture.create_from_image(img)
	return _shadow_tex

static func get_glow_tex() -> ImageTexture:
	if _glow_tex != null:
		return _glow_tex
	var sz := 96
	var img := Image.create_empty(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz - 1) * 0.5
	for y in sz:
		for x in sz:
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var d := sqrt(dx * dx + dy * dy)
			var core := pow(clampf(1.0 - d, 0.0, 1.0), 3.2)
			var halo := pow(clampf(1.0 - d, 0.0, 1.0), 1.5) * 0.35
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(core + halo, 0.0, 1.0)))
	_glow_tex = ImageTexture.create_from_image(img)
	return _glow_tex

static func _get_shared_shadow_mat() -> ShaderMaterial:
	if _shared_shadow_mat == null:
		_shared_shadow_mat = ShaderMaterial.new()
		_shared_shadow_mat.shader = DecalShader
		_shared_shadow_mat.set_shader_parameter("tex", get_shadow_tex())
		_shared_shadow_mat.set_shader_parameter("tint", Color(1.0, 1.0, 1.0, 0.96))
	return _shared_shadow_mat

static func _get_shared_glow_quad() -> QuadMesh:
	if _shared_glow_quad == null:
		_shared_glow_quad = QuadMesh.new()
		_shared_glow_quad.size = Vector2.ONE
	return _shared_glow_quad

static func _get_shared_beam_mesh() -> PlaneMesh:
	if _shared_beam_mesh == null:
		_shared_beam_mesh = PlaneMesh.new()
		_shared_beam_mesh.size = Vector2(2.6, 15.0)
	return _shared_beam_mesh

static func _get_shared_beam_mat() -> ShaderMaterial:
	if _shared_beam_mat == null:
		_shared_beam_mat = ShaderMaterial.new()
		_shared_beam_mat.shader = BeamShader
		_shared_beam_mat.set_shader_parameter("tint", Color(1.0, 0.94, 0.78, 0.08))
	return _shared_beam_mat

static func _get_shared_ghost_mat() -> ShaderMaterial:
	if _shared_ghost_mat == null:
		_shared_ghost_mat = ShaderMaterial.new()
		_shared_ghost_mat.shader = GhostShader
		_shared_ghost_mat.set_shader_parameter("tint", Color(0.28, 0.92, 1.0, 0.72))
	return _shared_ghost_mat

static func _get_shadow_mesh(kind: String, sx: float, sz: float) -> PlaneMesh:
	if not _shadow_meshes.has(kind):
		var m := PlaneMesh.new()
		m.size = Vector2(sx, sz)
		_shadow_meshes[kind] = m
	return _shadow_meshes[kind]

func set_layer_mask(mask: int) -> void:
	if cur_layer == mask:
		return
	cur_layer = mask
	for n in layer_nodes:
		if is_instance_valid(n):
			n.layers = mask

func apply_biome(cfg: Dictionary, rain_amt := 0.0) -> void:
	if is_ghost:
		return
	var bname := str(cfg.get("name", ""))
	var env_t: Texture2D = EnvSunset
	if bname.contains("Metro"):
		env_t = EnvDay
	elif bname.contains("Night"):
		env_t = EnvNight
	elif bname.contains("Canyon"):
		env_t = EnvCanyon
	enamel.set_shader_parameter("env_map", env_t)
	enamel.set_shader_parameter("fog_color", cfg.fog_color)
	enamel.set_shader_parameter("sun_dir", cfg.sun_dir)
	enamel.set_shader_parameter("sun_tint", cfg.sun_tint)
	enamel.set_shader_parameter("fog_density", float(cfg.fog_density) * 1.12)
	enamel.set_shader_parameter("night_amt", float(cfg.night_amt))
	enamel.set_shader_parameter("wetness", clampf(float(cfg.wetness) + rain_amt * 0.65, 0.0, 1.0))
	enamel.set_shader_parameter("rain_amt", clampf(rain_amt, 0.0, 1.0))

func apply_style(color: Color, rim_idx := 0, stripe_on := false, dmg := 0.0, underglow_idx := 0, plate_text := "") -> void:
	if is_ghost:
		return
	enamel.set_shader_parameter("paint", color)
	enamel.set_shader_parameter("rim_color", RIM_PALETTE[clampi(rim_idx, 0, RIM_PALETTE.size() - 1)])
	enamel.set_shader_parameter("stripe", 1.0 if stripe_on else 0.0)
	enamel.set_shader_parameter("damage", clampf(dmg, 0.0, 1.0))
	if plate_label != null and not plate_text.is_empty():
		plate_label.text = plate_text
	if underglow_mat != null and underglow_strip != null:
		var u_idx := clampi(underglow_idx, 0, UNDERGLOW_PALETTE.size() - 1)
		underglow_strip.visible = u_idx > 0
		if u_idx > 0:
			var uc: Color = UNDERGLOW_PALETTE[u_idx]
			underglow_mat.albedo_color = Color(uc.r, uc.g, uc.b, 0.85)

func _add_glow_quad(parent: Node3D, pos: Vector3, sz: float, col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.albedo_texture = get_glow_tex()
	m.albedo_color = col
	var inst := MeshInstance3D.new()
	inst.mesh = _get_shared_glow_quad()
	inst.scale = Vector3.ONE * sz
	inst.material_override = m
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	layer_nodes.append(inst)
	return m

func make(color: Color, kind := "coupe", patrol := false, detailed := false, rim_idx := 0, stripe_on := false, ghost := false, underglow_idx := 0, plate_text := "") -> void:
	kind_name = kind
	is_detailed = detailed
	is_patrol = patrol or kind == "police"
	is_ghost = ghost
	cur_layer = 1

	for c in get_children():
		c.queue_free()
	layer_nodes.clear()
	tires.clear()
	front_hubs.clear()
	glow_tail_mats.clear()
	glow_head_mats.clear()
	beam_nodes.clear()
	glow_bar_r = null
	glow_bar_b = null
	underglow_mat = null
	underglow_strip = null
	plate_label = null

	body_node = Node3D.new()
	add_child(body_node)

	var mat_use: Material
	if is_ghost:
		mat_use = _get_shared_ghost_mat()
	else:
		enamel = ShaderMaterial.new()
		enamel.shader = EnamelShader
		enamel.set_shader_parameter("env_map", EnvSunset)
		mat_use = enamel

	var half_w := 1.0
	var half_l := 2.35
	var z_front := -1.42
	var z_rear := 1.44
	wheel_r = 0.36

	match kind:
		"hatch":
			half_w = 0.92; half_l = 1.98; z_front = -1.24; z_rear = 1.24; wheel_r = 0.33
		"suv":
			half_w = 1.05; half_l = 2.42; z_front = -1.52; z_rear = 1.50; wheel_r = 0.42
		"super":
			half_w = 1.07; half_l = 2.36; z_front = -1.46; z_rear = 1.48; wheel_r = 0.36
		"truck":
			half_w = 1.19; half_l = 3.28; z_front = -2.20; z_rear = 1.95; wheel_r = 0.48
		"van":
			half_w = 1.06; half_l = 2.65; z_front = -1.68; z_rear = 1.66; wheel_r = 0.38
		"bus":
			half_w = 1.20; half_l = 3.55; z_front = -2.25; z_rear = 2.25; wheel_r = 0.46
		_:
			half_w = 1.00; half_l = 2.28; z_front = -1.44; z_rear = 1.45; wheel_r = 0.36

	if not is_ghost:
		var sh_node := MeshInstance3D.new()
		sh_node.mesh = _get_shadow_mesh(kind, half_w * 2.54, half_l * 2.42)
		sh_node.material_override = _get_shared_shadow_mat()
		sh_node.position = Vector3(0, 0.022, 0.03)
		sh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sh_node)
		layer_nodes.append(sh_node)

	var g := Geo.new()
	match kind:
		"hatch": _build_hatch(g, half_w)
		"suv": _build_suv(g, half_w)
		"super": _build_super(g, half_w)
		"truck": _build_truck(g, half_w)
		"van": _build_van(g, half_w)
		"bus": _build_bus(g, half_w)
		"taxi":
			_build_coupe(g, half_w, false)
			g.box(Vector3(0, 1.50, 0.14), Vector3(0.58, 0.15, 0.25), MAT_SIG_L, false)
			g.box(Vector3(0, 1.42, 0.14), Vector3(0.64, 0.04, 0.29), MAT_TRIM, false)
		_:
			_build_coupe(g, half_w, kind == "sedan")

	if is_patrol:
		# Police heavy push-bar + twin lightbar + spotlight pods + side trim + rear whip antenna
		g.box(Vector3(0, 0.56, -half_l - 0.07), Vector3(1.22, 0.44, 0.13), MAT_TRIM, false)
		for k in [-1, 1]:
			g.box(Vector3(k * 0.44, 0.54, -half_l - 0.11), Vector3(0.09, 0.50, 0.14), MAT_RUBBER, false)
			g.box(Vector3(k * (half_w + 0.01), 0.72, 0.0), Vector3(0.03, 0.12, 2.35), MAT_CHROME, false)
		g.box(Vector3(0, 1.47, 0.05), Vector3(1.34, 0.08, 0.36), MAT_RUBBER, false)
		g.box(Vector3(0.38, 1.57, 0.05), Vector3(0.58, 0.14, 0.30), MAT_BAR_R, false)
		g.box(Vector3(-0.38, 1.57, 0.05), Vector3(0.58, 0.14, 0.30), MAT_BAR_B, false)
		g.box(Vector3(0, 1.57, 0.05), Vector3(0.16, 0.15, 0.32), MAT_CHROME, false)
		g.pole(Vector3(-0.62, 1.05, 1.98), Vector3(-0.62, 1.92, 2.10), 0.015, MAT_TRIM, 0.008, 6)

	var body_inst := Geo.instance(body_node, g.mesh(mat_use))
	layer_nodes.append(body_inst)

	# Glowing under-sill neon tubes on player vehicle (linked to underglow_mat!)
	if not is_ghost and detailed:
		underglow_mat = StandardMaterial3D.new()
		underglow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		underglow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		underglow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		underglow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var ug_g := Geo.new()
		for k in [-1, 1]:
			ug_g.box(Vector3(k * (half_w * 0.86), 0.13, 0.0), Vector3(0.06, 0.03, half_l * 1.15), Color.WHITE, false)
		underglow_strip = Geo.instance(body_node, ug_g.mesh(underglow_mat))
		underglow_strip.visible = underglow_idx > 0
		layer_nodes.append(underglow_strip)

		var def_plate := "AZURE GT"
		match kind:
			"hatch": def_plate = "SOLARA"
			"suv": def_plate = "KODIAK"
			"super": def_plate = "VORTEX"
			"truck": def_plate = "TITAN"
			"police": def_plate = "UNIT 07"
		plate_label = Label3D.new()
		plate_label.text = plate_text if not plate_text.is_empty() else def_plate
		plate_label.font = preload("res://assets/Barlow-SemiBold.ttf")
		plate_label.font_size = 56
		plate_label.modulate = Color("10151d")
		plate_label.outline_size = 0
		plate_label.pixel_size = 0.0017
		plate_label.position = Vector3(0, 0.58 if kind != "truck" else 0.52, half_l + 0.048 if kind != "truck" else 3.374)
		body_node.add_child(plate_label)
		layer_nodes.append(plate_label)

		if kind == "truck":
			var brand := Label3D.new()
			brand.text = "TITAN\nFREIGHT"
			brand.font = preload("res://assets/BarlowCondensed-ExtraBoldItalic.ttf")
			brand.font_size = 86
			brand.modulate = Color("1e293b")
			brand.outline_size = 0
			brand.pixel_size = 0.0046
			brand.position = Vector3(0, 2.55, 3.295)
			body_node.add_child(brand)
			layer_nodes.append(brand)

	# Additive bloom halos on taillights (EVERY vehicle for unmistakable night/brake readability!) + headlights/patrol
	if not is_ghost:
		var t_y := 0.80 if kind != "truck" else (0.58 if kind != "bus" else 0.86)
		var t_z := half_l + 0.07 if kind != "truck" else 3.40
		var tail_sz := 0.82 if detailed else 0.68
		for k in [-1, 1]:
			glow_tail_mats.append(_add_glow_quad(body_node, Vector3(k * (half_w * 0.65), t_y, t_z), tail_sz, Color(1.0, 0.08, 0.05, 0.24)))
			if detailed or is_patrol:
				glow_head_mats.append(_add_glow_quad(body_node, Vector3(k * (half_w * 0.65), 0.66 if kind != "truck" else 0.78, -half_l - 0.10), 0.96, Color(1.0, 0.94, 0.74, 0.0)))
				# Soft volumetric headlight shafts projecting ahead on road at night/rain!
				var bm := MeshInstance3D.new()
				bm.mesh = _get_shared_beam_mesh()
				bm.material_override = _get_shared_beam_mat()
				bm.position = Vector3(k * (half_w * 0.62), 0.26, -half_l - 7.4)
				bm.rotation.x = -0.025
				bm.visible = false
				bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				body_node.add_child(bm)
				beam_nodes.append(bm)
				layer_nodes.append(bm)
		if is_patrol:
			glow_bar_r = _add_glow_quad(body_node, Vector3(0.42, 1.59, 0.05), 1.72, Color(1.0, 0.08, 0.14, 0.88))
			glow_bar_b = _add_glow_quad(body_node, Vector3(-0.42, 1.59, 0.05), 1.72, Color(0.08, 0.44, 1.0, 0.88))

	# High-segment rounded wheels with slotted brake rotors, calipers & concave twin-spoke alloys
	var tire_sides := 20 if detailed else 14
	var rim_col: Color = RIM_PALETTE[clampi(rim_idx, 0, RIM_PALETTE.size() - 1)]
	var tire_w := 0.32 if detailed else 0.26
	for axle in [-1, 1]:
		var wz := z_front if axle < 0 else z_rear
		for side in [-1, 1]:
			var wp := Vector3(side * (half_w - 0.095 if kind != "truck" else half_w - 0.14), wheel_r, wz)
			_add_wheel(wp, side, axle < 0, wheel_r, tire_w, tire_sides, rim_col, mat_use)

	if not is_ghost:
		apply_style(color, rim_idx, stripe_on, 0.0, underglow_idx, plate_text)

func _add_wheel(p: Vector3, side: int, steer: bool, radius: float, width: float, sides: int, rim_col: Color, mat_use: Material) -> void:
	var hub := Node3D.new()
	add_child(hub)
	hub.position = p
	if steer:
		front_hubs.append(hub)
	var g := Geo.new()
	# Deep sidewall tire cylinder
	g.pole(Vector3(-width * 0.5, 0, 0), Vector3(width * 0.5, 0, 0), radius, MAT_RUBBER, -1.0, sides, true)
	var off := Vector3.RIGHT * float(side) * (width * 0.504)
	var rim_off := Vector3.RIGHT * float(side) * (width * 0.514)
	var inset := Vector3.RIGHT * float(side) * (width * 0.28)
	var alloy_tint := Color(rim_col.r, rim_col.g, rim_col.b, 0.98)
	var r_in := radius * 0.58
	var r_out := radius * 0.72
	var step_spoke := maxi(2, int(sides / 5))
	for i in sides:
		var a0 := float(i) * TAU / float(sides)
		var a1 := float(i + 1) * TAU / float(sides)
		var u := Vector3(0.0, cos(a0), sin(a0))
		var v := Vector3(0.0, cos(a1), sin(a1))
		# Outer rubber sidewall ring (r_out -> radius) leaving hollow rim opening
		g.face(off + u * r_out, off + u * radius, off + v * radius, off + v * r_out, MAT_RUBBER)
		# Dark recessed rotor backing disc tucked cleanly inside rim barrel
		if is_detailed and not is_ghost:
			g.face(inset + u * (radius * 0.16), inset + u * (radius * 0.52), inset + v * (radius * 0.52), inset + v * (radius * 0.16), MAT_ROTOR)
		# Proud crisp outer rim lip ring
		g.face(rim_off + u * r_in, rim_off + u * (r_out + 0.004), rim_off + v * (r_out + 0.004), rim_off + v * r_in, alloy_tint)
		# Concave barrel wall connecting lip to rotor depth (eliminates flat-sticker wheel look!)
		g.face(inset + u * r_in, rim_off + u * r_in, rim_off + v * r_in, inset + v * r_in, MAT_TRIM)
		# Bold twin-spoke sport alloy layout visible at all camera angles
		if i % step_spoke == 0:
			var sp_a := u.lerp(v, 0.18).normalized()
			var sp_b := u.lerp(v, 0.82).normalized()
			g.face(inset + sp_a * (radius * 0.18), rim_off + sp_a * r_in, rim_off + sp_b * r_in, inset + sp_b * (radius * 0.18), alloy_tint)
	g.pole(inset - Vector3.RIGHT * float(side) * 0.01, rim_off + Vector3.RIGHT * float(side) * 0.014, radius * 0.18, MAT_CHROME, -1.0, 10, true)
	var w_inst := Geo.instance(hub, g.mesh(mat_use))
	tires.append(w_inst)
	layer_nodes.append(w_inst)
	# Stationary sport brake caliper attached to hub (steers, NEVER spins, recessed inside rim barrel!)
	if is_detailed and not is_ghost:
		var cg := Geo.new()
		cg.box(Vector3(float(side) * (width * 0.31), 0.06, -radius * 0.34), Vector3(0.065, radius * 0.34, radius * 0.21), MAT_CALIPER, false)
		var c_inst := Geo.instance(hub, cg.mesh(mat_use))
		layer_nodes.append(c_inst)

func animate(distance: float, steer_yaw: float, is_braking: bool, is_reversing := false, lights_on := false, sig_dir := 0, blink_phase := 0.0, roll := 0.0, pitch := 0.0, beacon_v := 0.0) -> void:
	for hub in front_hubs:
		hub.rotation.y = -steer_yaw
	for tire in tires:
		tire.rotate_x(-distance / maxf(0.1, wheel_r))
	body_node.rotation.z = roll
	body_node.rotation.x = pitch
	if not is_ghost:
		enamel.set_shader_parameter("braking", is_braking)
		enamel.set_shader_parameter("reversing", is_reversing)
		enamel.set_shader_parameter("headlights", lights_on)
		enamel.set_shader_parameter("signal_dir", sig_dir)
		enamel.set_shader_parameter("blink_phase", blink_phase)
		if is_patrol:
			enamel.set_shader_parameter("beacon", beacon_v)
	for tm in glow_tail_mats:
		tm.albedo_color = Color(1.0, 0.14, 0.07, 0.86 if is_braking else (0.36 if lights_on else 0.16))
	for hm in glow_head_mats:
		hm.albedo_color = Color(1.0, 0.94, 0.76, 0.68 if lights_on else 0.0)
	for bm in beam_nodes:
		bm.visible = lights_on
	if glow_bar_r != null and glow_bar_b != null:
		glow_bar_r.albedo_color = Color(1.0, 0.06, 0.14, 0.96 if beacon_v > 0.0 else 0.10)
		glow_bar_b.albedo_color = Color(0.08, 0.44, 1.0, 0.96 if beacon_v <= 0.0 else 0.10)

func _build_profile_body(g: Geo, rows: Array, mat_codes: Array, closed := false) -> void:
	var rings := []
	for row in rows:
		var z: float = row[0]
		var w: float = row[1]
		var h: float = row[2]
		var b: float = row[3] if row.size() > 3 else 0.22
		var flare: float = row[4] if row.size() > 4 else 0.0
		rings.append([
			Vector3(-w * 0.92, b, z),
			Vector3(-(w + flare), b + 0.15, z),
			Vector3(-(w + flare * 0.6), h - 0.14, z),
			Vector3(-w * 0.92, h, z),
			Vector3(-w * 0.42, h + 0.048, z),
			Vector3(w * 0.42, h + 0.048, z),
			Vector3(w * 0.92, h, z),
			Vector3(w + flare * 0.6, h - 0.14, z),
			Vector3(w + flare, b + 0.15, z),
			Vector3(w * 0.92, b, z),
		])
	g.loft(rings, mat_codes, closed, true)

func _build_coupe(g: Geo, w: float, sedan: bool) -> void:
	var rows := [
		[-2.25, w * 0.78, 0.66, 0.22, 0.00],
		[-2.02, w * 0.90, 0.79, 0.21, 0.01],
		[-1.82, w * 0.92, 0.86, 0.42, 0.02], # curved front arch
		[-1.64, w * 0.92, 0.89, 0.60, 0.03],
		[-1.44, w * 0.92, 0.91, 0.68, 0.03],
		[-1.24, w * 0.92, 0.92, 0.60, 0.03],
		[-1.06, w * 0.92, 0.92, 0.42, 0.02],
		[-0.90, w * 0.92, 0.93, 0.20, 0.00],
		[0.05,  w * 0.91, 0.91, 0.20, 0.00],
		[0.92,  w * 0.93, 0.96, 0.20, 0.00],
		[1.08,  w * 0.94, 0.98, 0.42, 0.02], # curved rear arch
		[1.26,  w * 0.94, 1.00, 0.60, 0.04],
		[1.45,  w * 0.94, 1.02, 0.68, 0.04],
		[1.64,  w * 0.94, 1.03, 0.60, 0.04],
		[1.84,  w * 0.94, 1.03, 0.42, 0.02],
		[2.02,  w * 0.93, 1.04, 0.22, 0.01],
		[2.24,  w * 0.88, 0.99, 0.23, 0.00],
	]
	var codes := []
	codes.resize(rows.size())
	codes.fill(MAT_PAINT)
	_build_profile_body(g, rows, codes, true)
	for wz in [-1.44, 1.45]:
		g.box(Vector3(0, 0.42, wz), Vector3(w * 1.44, 0.48, 0.82), MAT_RUBBER, false)
	g.box(Vector3(0, 0.19, -2.27), Vector3(w * 1.66, 0.06, 0.20), MAT_RUBBER, false)
	for k in [-1, 1]:
		g.box(Vector3(k * (w * 0.91), 0.21, 0.0), Vector3(0.11, 0.07, 1.84), MAT_RUBBER, false)
		if is_detailed:
			g.box(Vector3(k * 0.36, 1.06, 0.12), Vector3(0.28, 0.28, 0.12), MAT_RUBBER, false)
	var roof_a := -0.34 if not sedan else -0.40
	var roof_b := 0.64 if not sedan else 0.72
	var roof_h := 1.40 if not sedan else 1.48
	g.smooth_face(Vector3(-0.82, 0.92, -1.04), Vector3(0.82, 0.92, -1.04), Vector3(0.66, roof_h, roof_a), Vector3(-0.66, roof_h, roof_a),
		Vector3(0, 0.55, -0.84), Vector3(0, 0.55, -0.84), Vector3(0, 0.75, -0.66), Vector3(0, 0.75, -0.66), MAT_GLASS)
	g.smooth_face(Vector3(-0.66, roof_h, roof_b), Vector3(0.66, roof_h, roof_b), Vector3(0.79, 1.02, 1.56), Vector3(-0.79, 1.02, 1.56),
		Vector3(0, 0.72, 0.68), Vector3(0, 0.72, 0.68), Vector3(0, 0.55, 0.84), Vector3(0, 0.55, 0.84), MAT_GLASS)
	g.box(Vector3(0, roof_h, (roof_a + roof_b) * 0.5), Vector3(1.34, 0.055, roof_b - roof_a + 0.06), MAT_PAINT, false)
	# Sleek tapered aero shark-fin antenna
	g.pole(Vector3(0, roof_h + 0.025, roof_b - 0.10), Vector3(0, roof_h + 0.105, roof_b - 0.19), 0.026, MAT_TRIM, 0.010, 5)
	for k in [-1, 1]:
		var a := Vector3(0.85 * k, 0.90, -1.04)
		var b := Vector3(0.66 * k, roof_h, roof_a)
		var c := Vector3(0.66 * k, roof_h, roof_b)
		var d := Vector3(0.86 * k, 0.99, 1.50)
		g.face(a, b, c, d, MAT_GLASS)
		g.pole(a, b, 0.042, MAT_PAINT, 0.036, 6)
		g.pole(b, c, 0.042, MAT_PAINT, 0.042, 6)
		g.pole(c, d, 0.072, MAT_PAINT, 0.095, 6)
		g.pole(a.lerp(d, 0.52), b.lerp(c, 0.62), 0.034, MAT_TRIM, 0.034, 6)
		# Sleek angled side mirror stalk + aero housing
		g.pole(Vector3(k * (w - 0.04), 0.98, -0.78), Vector3(k * (w + 0.12), 1.04, -0.78), 0.030, MAT_TRIM, 0.025, 6)
		g.box(Vector3(k * (w + 0.15), 1.05, -0.78), Vector3(0.20, 0.11, 0.14), MAT_PAINT, false)
		g.box(Vector3(k * 0.64, 0.66, -2.24), Vector3(0.42, 0.075, 0.04), MAT_HEAD, false)
		g.box(Vector3(k * 0.85, 0.66, -2.18), Vector3(0.10, 0.08, 0.08), MAT_SIG_L if k < 0 else MAT_SIG_R, false)
		g.box(Vector3(k * 0.60, 0.81, 2.275), Vector3(0.48, 0.055, 0.03), MAT_TAIL, false)
		g.box(Vector3(k * 0.87, 0.81, 2.255), Vector3(0.11, 0.065, 0.06), MAT_SIG_L if k < 0 else MAT_SIG_R, false)
		g.box(Vector3(k * 0.42, 0.74, 2.275), Vector3(0.18, 0.032, 0.03), MAT_HEAD, false)
		g.box(Vector3(k * 0.64, 0.30, 2.265), Vector3(0.28, 0.095, 0.06), MAT_CHROME, false)
		g.box(Vector3(k * 0.64, 0.30, 2.295), Vector3(0.22, 0.065, 0.03), MAT_RUBBER, false)
		# Mounted spoiler uprights + endplates
		g.box(Vector3(k * 0.56, 1.06, 2.13), Vector3(0.055, 0.15, 0.14), MAT_TRIM, false)
		g.box(Vector3(k * 0.90, 1.13, 2.15), Vector3(0.035, 0.11, 0.24), MAT_TRIM, false)
		# Windshield wipers
		if is_detailed:
			g.box(Vector3(k * 0.28 - 0.12, 0.94, -1.03), Vector3(0.44, 0.025, 0.03), MAT_RUBBER, false)
	g.box(Vector3(0, 0.81, 2.255), Vector3(1.78, 0.095, 0.04), MAT_TRIM, false)
	g.box(Vector3(0, 0.81, 2.275), Vector3(0.84, 0.024, 0.02), MAT_TAIL, false)
	# Mounted rear wing + third high-mount LED brake strip
	g.box(Vector3(0, 1.13, 2.15), Vector3(1.80, 0.045, 0.20), MAT_TRIM, false)
	g.box(Vector3(0, roof_h - 0.025, roof_b + 0.04), Vector3(0.48, 0.035, 0.04), MAT_TAIL, false)
	g.box(Vector3(0, 0.30, 2.215), Vector3(1.74, 0.20, 0.12), MAT_RUBBER, false)
	for f in range(-2, 3):
		g.box(Vector3(float(f) * 0.16, 0.27, 2.28), Vector3(0.032, 0.14, 0.08), MAT_TRIM, false)
	g.box(Vector3(0, 0.58, 2.28), Vector3(0.58, 0.18, 0.03), MAT_PLATE, false)
	g.box(Vector3(0, 0.40, -2.23), Vector3(1.26, 0.24, 0.08), MAT_RUBBER, false)
	# Sculpted v4.0 coupe details: grille slats, fog pockets, hood power crease, door handles & fuel cap
	for gs in [-0.07, 0.0, 0.07]:
		g.box(Vector3(0, 0.40 + gs, -2.275), Vector3(1.16, 0.02, 0.03), MAT_CHROME, false)
	g.box(Vector3(0, 0.90, -1.62), Vector3(0.68, 0.035, 0.92), MAT_PAINT, false)
	for k in [-1, 1]:
		g.box(Vector3(k * 0.72, 0.36, -2.24), Vector3(0.24, 0.12, 0.07), MAT_TRIM, false)
		g.box(Vector3(k * (w - 0.028), 0.78, 0.30), Vector3(0.024, 0.026, 0.15), MAT_TRIM, false)
		g.box(Vector3(k * (w - 0.028), 0.78, -0.34), Vector3(0.024, 0.026, 0.14), MAT_TRIM, false)

func _build_hatch(g: Geo, w: float) -> void:
	# Fixed curved wheel arches + SOLID rear bumper & diffuser (eliminates the V-shaped rear notch!).
	var rows := [
		[-1.96, w * 0.80, 0.66, 0.22, 0.00],
		[-1.68, w * 0.90, 0.79, 0.21, 0.01],
		[-1.56, w * 0.92, 0.85, 0.42, 0.02],
		[-1.40, w * 0.92, 0.88, 0.58, 0.025],
		[-1.24, w * 0.92, 0.90, 0.62, 0.025],
		[-1.08, w * 0.92, 0.91, 0.58, 0.025],
		[-0.90, w * 0.92, 0.91, 0.42, 0.02],
		[-0.65, w * 0.92, 0.92, 0.20, 0.00],
		[0.45,  w * 0.93, 0.96, 0.20, 0.00],
		[0.92,  w * 0.93, 0.97, 0.42, 0.02],
		[1.08,  w * 0.93, 0.98, 0.58, 0.025],
		[1.24,  w * 0.93, 0.98, 0.62, 0.025],
		[1.40,  w * 0.93, 0.98, 0.58, 0.025],
		[1.56,  w * 0.93, 0.98, 0.42, 0.02],
		[1.72,  w * 0.91, 0.97, 0.22, 0.01],
		[1.92,  w * 0.88, 0.96, 0.22, 0.00],
	]
	var codes := []
	codes.resize(rows.size())
	codes.fill(MAT_PAINT)
	_build_profile_body(g, rows, codes, true)
	for wz in [-1.24, 1.24]:
		g.box(Vector3(0, 0.39, wz), Vector3(w * 1.44, 0.44, 0.72), MAT_RUBBER, false)
	g.face(Vector3(-0.76, 0.91, -0.82), Vector3(0.76, 0.91, -0.82), Vector3(0.64, 1.44, -0.22), Vector3(-0.64, 1.44, -0.22), MAT_GLASS)
	g.face(Vector3(-0.64, 1.44, 1.32), Vector3(0.64, 1.44, 1.32), Vector3(0.76, 0.96, 1.84), Vector3(-0.76, 0.96, 1.84), MAT_GLASS)
	g.box(Vector3(0, 1.44, 0.55), Vector3(1.28, 0.06, 1.56), MAT_PAINT, false)
	g.box(Vector3(0, 1.49, 1.42), Vector3(1.40, 0.055, 0.28), MAT_TRIM, false)
	# Rear bumper valence, diffuser & wiper blade + hatch tailgate backing
	g.box(Vector3(0, 0.58, 1.92), Vector3(w * 1.76, 0.72, 0.14), MAT_PAINT, false)
	g.box(Vector3(0, 0.28, 1.94), Vector3(w * 1.72, 0.18, 0.14), MAT_RUBBER, false)
	g.box(Vector3(0.10, 1.04, 1.85), Vector3(0.38, 0.03, 0.04), MAT_RUBBER, false)
	g.box(Vector3(0, 0.38, -1.94), Vector3(1.12, 0.22, 0.08), MAT_RUBBER, false)
	for k in [-1, 1]:
		g.face(Vector3(k * 0.80, 0.90, -0.80), Vector3(k * 0.64, 1.44, -0.22), Vector3(k * 0.64, 1.44, 1.32), Vector3(k * 0.78, 0.96, 1.82), MAT_GLASS)
		g.pole(Vector3(k * 0.80, 0.90, -0.80), Vector3(k * 0.64, 1.44, -0.22), 0.04, MAT_PAINT, 0.04, 6)
		g.pole(Vector3(k * 0.64, 1.44, 1.32), Vector3(k * 0.78, 0.96, 1.82), 0.065, MAT_PAINT, 0.075, 6)
		g.box(Vector3(k * 0.64, 0.82, 1.99), Vector3(0.38, 0.09, 0.04), MAT_TAIL, false)
		g.box(Vector3(k * 0.76, 0.74, 1.99), Vector3(0.14, 0.06, 0.04), MAT_SIG_L if k < 0 else MAT_SIG_R, false)
		g.box(Vector3(k * 0.48, 0.28, 2.00), Vector3(0.18, 0.07, 0.06), MAT_CHROME, false)
		g.box(Vector3(k * 0.58, 0.62, -1.96), Vector3(0.32, 0.08, 0.04), MAT_HEAD, false)
		g.box(Vector3(k * (w + 0.12), 1.01, -0.58), Vector3(0.20, 0.11, 0.14), MAT_PAINT, false)
	g.box(Vector3(0, 0.58, 2.00), Vector3(0.56, 0.18, 0.03), MAT_PLATE, false)

func _build_suv(g: Geo, w: float) -> void:
	var rows := [
		[-2.38, w * 0.86, 0.86, 0.30, 0.00],
		[-2.08, w * 0.92, 1.02, 0.28, 0.01],
		[-1.92, w * 0.93, 1.07, 0.52, 0.02],
		[-1.72, w * 0.93, 1.10, 0.72, 0.03],
		[-1.52, w * 0.93, 1.12, 0.78, 0.03],
		[-1.32, w * 0.93, 1.13, 0.72, 0.03],
		[-1.10, w * 0.93, 1.13, 0.52, 0.02],
		[-0.85, w * 0.93, 1.14, 0.28, 0.00],
		[0.55,  w * 0.93, 1.16, 0.28, 0.00],
		[1.08,  w * 0.94, 1.16, 0.52, 0.02],
		[1.30,  w * 0.94, 1.16, 0.72, 0.03],
		[1.50,  w * 0.94, 1.16, 0.78, 0.03],
		[1.70,  w * 0.94, 1.16, 0.72, 0.03],
		[1.92,  w * 0.94, 1.15, 0.52, 0.02],
		[2.12,  w * 0.92, 1.14, 0.29, 0.01],
		[2.38,  w * 0.90, 1.12, 0.30, 0.00],
	]
	var codes := []
	codes.resize(rows.size())
	codes.fill(MAT_PAINT)
	_build_profile_body(g, rows, codes, true)
	for wz in [-1.52, 1.50]:
		g.box(Vector3(0, 0.48, wz), Vector3(w * 1.46, 0.56, 0.88), MAT_RUBBER, false)
	g.face(Vector3(-0.88, 1.12, -1.04), Vector3(0.88, 1.12, -1.04), Vector3(0.78, 1.78, -0.34), Vector3(-0.78, 1.78, -0.34), MAT_GLASS)
	g.face(Vector3(-0.78, 1.78, 1.95), Vector3(0.78, 1.78, 1.95), Vector3(0.88, 1.12, 2.34), Vector3(-0.88, 1.12, 2.34), MAT_GLASS)
	g.box(Vector3(0, 1.78, 0.80), Vector3(1.56, 0.07, 2.32), MAT_PAINT, false)
	# Roof rack crossbars + skid plates
	for cz in [0.15, 1.35]:
		g.box(Vector3(0, 1.90, cz), Vector3(1.36, 0.05, 0.12), MAT_TRIM, false)
	g.box(Vector3(0, 0.36, -2.38), Vector3(1.42, 0.22, 0.10), MAT_CHROME, false)
	for k in [-1, 1]:
		g.face(Vector3(k * 0.90, 1.12, -0.96), Vector3(k * 0.78, 1.78, -0.34), Vector3(k * 0.78, 1.78, 1.95), Vector3(k * 0.90, 1.12, 2.28), MAT_GLASS)
		g.pole(Vector3(k * 0.90, 1.12, -0.96), Vector3(k * 0.78, 1.78, -0.34), 0.05, MAT_PAINT, 0.05, 6)
		g.pole(Vector3(k * 0.78, 1.78, 1.95), Vector3(k * 0.90, 1.12, 2.28), 0.08, MAT_PAINT, 0.09, 6)
		g.box(Vector3(k * 0.66, 1.87, 0.78), Vector3(0.06, 0.06, 2.08), MAT_CHROME, false)
		g.box(Vector3(k * 0.76, 0.92, 2.40), Vector3(0.42, 0.14, 0.04), MAT_TAIL, false)
		g.box(Vector3(k * 0.90, 0.80, 2.40), Vector3(0.14, 0.08, 0.04), MAT_SIG_L if k < 0 else MAT_SIG_R, false)
		g.box(Vector3(k * 0.68, 0.34, 2.41), Vector3(0.22, 0.09, 0.07), MAT_CHROME, false)
		g.box(Vector3(k * 0.72, 0.82, -2.39), Vector3(0.38, 0.12, 0.04), MAT_HEAD, false)
		g.box(Vector3(k * (w + 0.16), 1.24, -0.78), Vector3(0.24, 0.15, 0.18), MAT_PAINT, false)
	g.box(Vector3(0, 0.36, 2.38), Vector3(1.86, 0.20, 0.14), MAT_CHROME, false)
	g.box(Vector3(0, 0.58, 2.42), Vector3(0.60, 0.18, 0.03), MAT_PLATE, false)

func _build_super(g: Geo, w: float) -> void:
	var rows := [
		[-2.36, w * 0.82, 0.54, 0.16, 0.00],
		[-2.06, w * 0.92, 0.66, 0.16, 0.02],
		[-1.82, w * 0.94, 0.74, 0.42, 0.03],
		[-1.64, w * 0.94, 0.78, 0.58, 0.04],
		[-1.46, w * 0.94, 0.80, 0.64, 0.04],
		[-1.26, w * 0.94, 0.81, 0.58, 0.04],
		[-1.08, w * 0.94, 0.82, 0.42, 0.03],
		[-0.90, w * 0.93, 0.83, 0.16, 0.01],
		[0.12,  w * 0.91, 0.84, 0.16, 0.00],
		[0.98,  w * 0.95, 0.92, 0.17, 0.03],
		[1.14,  w * 0.95, 0.94, 0.42, 0.04],
		[1.30,  w * 0.95, 0.95, 0.58, 0.05],
		[1.48,  w * 0.95, 0.96, 0.66, 0.05],
		[1.66,  w * 0.95, 0.96, 0.58, 0.05],
		[1.84,  w * 0.95, 0.96, 0.42, 0.04],
		[2.05,  w * 0.94, 0.94, 0.19, 0.02],
		[2.28,  w * 0.91, 0.91, 0.20, 0.00],
	]
	var codes := []
	codes.resize(rows.size())
	codes.fill(MAT_PAINT)
	_build_profile_body(g, rows, codes, true)
	for wz in [-1.46, 1.48]:
		g.box(Vector3(0, 0.42, wz), Vector3(w * 1.48, 0.46, 0.80), MAT_RUBBER, false)
	g.box(Vector3(0, 0.14, -2.38), Vector3(w * 1.76, 0.05, 0.26), MAT_RUBBER, false)
	g.face(Vector3(-0.76, 0.82, -1.06), Vector3(0.76, 0.82, -1.06), Vector3(0.58, 1.24, -0.26), Vector3(-0.58, 1.24, -0.26), MAT_GLASS)
	g.face(Vector3(-0.58, 1.24, 0.54), Vector3(0.58, 1.24, 0.54), Vector3(0.72, 0.92, 1.56), Vector3(-0.72, 0.92, 1.56), MAT_GLASS)
	g.box(Vector3(0, 1.24, 0.14), Vector3(1.16, 0.05, 0.82), MAT_PAINT, false)
	# Rear engine louver slats + twin-pylon swan-neck GT rear wing
	for lz in [0.95, 1.15, 1.35]:
		g.box(Vector3(0, 1.00 - (lz - 0.95) * 0.20, lz), Vector3(0.84, 0.04, 0.09), MAT_TRIM, false)
	g.box(Vector3(0, 1.31, 2.08), Vector3(2.18, 0.06, 0.38), MAT_TRIM, false)
	for k in [-1, 1]:
		# Side air intakes + splitter endplates
		g.box(Vector3(k * (w + 0.01), 0.56, 0.56), Vector3(0.08, 0.32, 0.52), MAT_RUBBER, false)
		g.box(Vector3(k * 0.56, 1.11, 2.06), Vector3(0.06, 0.40, 0.24), MAT_TRIM, false)
		g.box(Vector3(k * 1.08, 1.32, 2.08), Vector3(0.04, 0.24, 0.44), MAT_PAINT, false)
		g.face(Vector3(k * 0.78, 0.82, -0.96), Vector3(k * 0.58, 1.24, -0.26), Vector3(k * 0.58, 1.24, 0.54), Vector3(k * 0.78, 0.90, 1.44), MAT_GLASS)
		g.box(Vector3(k * 0.70, 0.58, -2.35), Vector3(0.42, 0.055, 0.04), MAT_HEAD, false)
		g.box(Vector3(k * 0.66, 0.76, 2.30), Vector3(0.54, 0.06, 0.04), MAT_TAIL, false)
		g.box(Vector3(k * 0.94, 0.76, 2.28), Vector3(0.11, 0.06, 0.04), MAT_SIG_L if k < 0 else MAT_SIG_R, false)
		g.box(Vector3(k * 0.30, 0.30, 2.30), Vector3(0.14, 0.10, 0.08), MAT_CHROME, false)
		g.box(Vector3(k * 0.52, 0.30, 2.30), Vector3(0.14, 0.10, 0.08), MAT_CHROME, false)
		g.box(Vector3(k * (w + 0.14), 0.92, -0.78), Vector3(0.24, 0.10, 0.16), MAT_TRIM, false)
	g.box(Vector3(0, 0.30, 2.24), Vector3(1.88, 0.22, 0.14), MAT_RUBBER, false)
	g.box(Vector3(0, 0.58, 2.36), Vector3(0.56, 0.18, 0.03), MAT_PLATE, false)

func _build_truck(g: Geo, w: float) -> void:
	g.box(Vector3(0, 0.64, 0.10), Vector3(w * 1.72, 0.44, 6.22), MAT_RUBBER, false)
	for k in [-1, 1]:
		g.box(Vector3(k * 1.00, 0.68, -0.72), Vector3(0.32, 0.42, 1.15), MAT_CHROME, false)
		g.box(Vector3(k * 1.08, 0.78, 1.95), Vector3(0.32, 0.76, 1.10), MAT_RUBBER, false)
		g.pole(Vector3(k * 1.24, 1.15, -1.32), Vector3(k * 1.24, 3.68, -1.32), 0.078, MAT_CHROME, 0.072, 8)
		g.box(Vector3(k * 1.20, 3.63, 0.96), Vector3(0.07, 0.14, 4.58), MAT_CHROME, false)
		g.box(Vector3(k * 1.20, 0.88, 0.96), Vector3(0.07, 0.14, 4.58), MAT_CHROME, false)
		g.box(Vector3(k * 1.21, 1.12, 0.96), Vector3(0.03, 0.08, 4.35), MAT_TAIL, false)
		g.box(Vector3(k * 0.56, 2.24, 3.25), Vector3(1.06, 2.66, 0.06), Color(0.92, 0.93, 0.91, 0.98), false)
		for ry in [1.4, 2.2, 3.1]:
			g.box(Vector3(k * 1.08, ry, 3.29), Vector3(0.14, 0.09, 0.04), MAT_TRIM, false)
		g.box(Vector3(k * 0.22, 2.24, 3.31), Vector3(0.055, 2.58, 0.06), MAT_CHROME, false)
		g.box(Vector3(k * 0.44, 2.24, 3.31), Vector3(0.055, 2.58, 0.06), MAT_CHROME, false)
		g.box(Vector3(k * 0.96, 3.62, 3.29), Vector3(0.24, 0.10, 0.05), MAT_TAIL, false)
		g.box(Vector3(k * 0.78, 0.58, 3.34), Vector3(0.44, 0.17, 0.06), MAT_TAIL, false)
		g.box(Vector3(k * 1.06, 0.58, 3.34), Vector3(0.15, 0.17, 0.06), MAT_SIG_L if k < 0 else MAT_SIG_R, false)
		g.box(Vector3(k * 0.94, 0.28, 3.24), Vector3(0.32, 0.30, 0.04), MAT_RUBBER, false)
		g.box(Vector3(k * 1.14, 2.06, -2.35), Vector3(0.06, 0.84, 1.15), MAT_GLASS, false)
		g.box(Vector3(k * 1.36, 2.08, -2.86), Vector3(0.16, 0.54, 0.22), MAT_RUBBER, false)
		g.box(Vector3(k * 0.82, 0.78, -3.22), Vector3(0.42, 0.16, 0.05), MAT_HEAD, false)
		g.box(Vector3(k * 1.06, 0.78, -3.22), Vector3(0.14, 0.16, 0.05), MAT_SIG_L if k < 0 else MAT_SIG_R, false)
	g.box(Vector3(0, 1.66, -2.26), Vector3(2.26, 2.08, 1.88), MAT_PAINT, false)
	g.box(Vector3(0, 2.92, -1.96), Vector3(2.20, 0.52, 1.32), MAT_PAINT, false)
	for mx in [-0.75, -0.25, 0.25, 0.75]:
		g.box(Vector3(mx, 3.18, -2.56), Vector3(0.12, 0.07, 0.06), MAT_SIG_L, false)
	g.box(Vector3(0, 2.08, -3.20), Vector3(2.04, 0.94, 0.08), MAT_GLASS, false)
	g.box(Vector3(0, 1.08, -3.22), Vector3(1.66, 0.50, 0.06), MAT_RUBBER, false)
	g.box(Vector3(0, 2.24, 0.96), Vector3(2.38, 2.86, 4.56), MAT_CARGO, false)
	for rz in range(-1, 4):
		g.box(Vector3(0, 2.24, float(rz) * 0.85), Vector3(2.41, 2.66, 0.08), Color(0.80, 0.82, 0.80, 0.98), false)
	g.box(Vector3(0, 0.52, 3.29), Vector3(2.34, 0.28, 0.12), MAT_TRIM, false)
	g.box(Vector3(0, 0.52, 3.35), Vector3(0.58, 0.18, 0.03), MAT_PLATE, false)
	g.box(Vector3(0, 1.02, 3.315), Vector3(2.28, 0.14, 0.04), MAT_SIG_L, false)

func _build_van(g: Geo, w: float) -> void:
	g.box(Vector3(0, 1.24, 0.15), Vector3(w * 2.0, 1.66, 5.05), MAT_PAINT, false)
	g.box(Vector3(0, 0.44, 0.15), Vector3(w * 2.02, 0.32, 5.02), MAT_RUBBER, false)
	g.box(Vector3(0, 2.09, 0.18), Vector3(w * 1.92, 0.08, 4.92), MAT_TRIM, false)
	g.box(Vector3(0, 2.20, -0.45), Vector3(1.18, 0.18, 1.35), MAT_CARGO, false)
	for rz in [-1.5, 0.0, 1.5]:
		g.box(Vector3(0, 2.16, rz), Vector3(w * 1.72, 0.05, 0.08), MAT_TRIM, false)
	g.box(Vector3(0, 0.76, -2.50), Vector3(w * 1.94, 0.72, 0.45), MAT_PAINT, false)
	g.box(Vector3(0, 1.50, -2.42), Vector3(w * 1.76, 0.68, 0.10), MAT_GLASS, false)
	# Rear double-door glass panels, recessed taillight clusters, amber turns & mudflaps
	for k in [-1, 1]:
		g.box(Vector3(k * (w + 0.01), 1.50, -1.65), Vector3(0.05, 0.62, 1.22), MAT_GLASS, false)
		g.box(Vector3(k * (w + 0.01), 0.76, 0.25), Vector3(0.04, 0.10, 4.60), MAT_TRIM, false)
		g.box(Vector3(k * (w - 0.08), 0.28, 2.38), Vector3(0.28, 0.26, 0.04), MAT_RUBBER, false)
		g.box(Vector3(k * 0.46, 1.54, 2.68), Vector3(0.68, 0.56, 0.04), MAT_GLASS, false)
		g.box(Vector3(k * 0.88, 0.96, 2.67), Vector3(0.24, 0.60, 0.05), MAT_TRIM, false)
		g.box(Vector3(k * 0.88, 1.06, 2.70), Vector3(0.16, 0.24, 0.04), MAT_TAIL, false)
		g.box(Vector3(k * 0.88, 0.84, 2.70), Vector3(0.16, 0.10, 0.04), MAT_SIG_L if k < 0 else MAT_SIG_R, false)
		g.box(Vector3(k * 0.88, 0.72, 2.70), Vector3(0.16, 0.08, 0.04), MAT_HEAD, false)
		g.box(Vector3(k * 0.72, 0.62, -2.74), Vector3(0.32, 0.12, 0.04), MAT_HEAD, false)
		g.box(Vector3(k * 0.78, 2.02, 2.67), Vector3(0.16, 0.06, 0.04), MAT_TAIL, false)
	g.box(Vector3(0, 1.24, 2.68), Vector3(0.07, 1.62, 0.05), MAT_TRIM, false)
	g.box(Vector3(0, 0.62, 2.70), Vector3(0.56, 0.18, 0.03), MAT_PLATE, false)
	g.box(Vector3(0, 0.40, 2.69), Vector3(w * 2.02, 0.24, 0.16), MAT_RUBBER, false)
	g.box(Vector3(0, 0.40, -2.70), Vector3(w * 1.96, 0.22, 0.16), MAT_RUBBER, false)

func _build_bus(g: Geo, w: float) -> void:
	g.box(Vector3(0, 1.66, 0.0), Vector3(w * 2.0, 2.48, 7.05), MAT_CARGO, false)
	g.box(Vector3(0, 0.88, 0.0), Vector3(w * 2.02, 0.92, 7.08), MAT_PAINT, false)
	g.box(Vector3(0, 0.44, 0.0), Vector3(w * 2.04, 0.26, 7.04), MAT_RUBBER, false)
	g.box(Vector3(0, 1.94, 0.0), Vector3(w * 2.03, 0.88, 6.45), MAT_GLASS, false)
	# Side window pillars + luggage bay seams
	for pz in [-2.2, -0.8, 0.6, 2.0]:
		for k in [-1, 1]:
			g.box(Vector3(k * (w + 0.02), 1.94, pz), Vector3(0.05, 0.92, 0.14), MAT_TRIM, false)
			g.box(Vector3(k * (w + 0.02), 0.78, pz), Vector3(0.04, 0.56, 0.06), MAT_TRIM, false)
	g.box(Vector3(0, 1.76, -3.54), Vector3(w * 1.88, 1.48, 0.08), MAT_GLASS, false)
	g.box(Vector3(0, 2.78, 0.0), Vector3(w * 1.94, 0.14, 7.00), MAT_TRIM, false)
	g.box(Vector3(0, 2.98, 0.3), Vector3(1.52, 0.24, 2.6), MAT_CARGO, false)
	g.box(Vector3(0, 2.98, -0.95), Vector3(1.42, 0.18, 0.36), MAT_TRIM, false)
	# Rear engine louver slats, destination sign, third brake strip, mudflaps & multi-lamp tail clusters
	g.box(Vector3(0, 2.40, 3.55), Vector3(1.56, 0.28, 0.04), MAT_TRIM, false)
	g.box(Vector3(0, 2.40, 3.575), Vector3(0.92, 0.10, 0.03), MAT_SIG_L, false)
	g.box(Vector3(0, 1.98, 3.54), Vector3(1.96, 0.66, 0.04), MAT_GLASS, false)
	g.box(Vector3(0, 2.72, 3.56), Vector3(0.82, 0.07, 0.04), MAT_TAIL, false)
	for ly in [0.68, 0.80, 0.92, 1.04]:
		g.box(Vector3(0, ly, 3.555), Vector3(1.12, 0.06, 0.04), MAT_RUBBER, false)
	g.box(Vector3(0, 0.50, 3.56), Vector3(0.56, 0.18, 0.03), MAT_PLATE, false)
	for k in [-1, 1]:
		g.box(Vector3(k * 0.96, 0.90, 3.54), Vector3(0.32, 0.72, 0.05), MAT_TRIM, false)
		g.box(Vector3(k * 0.96, 1.08, 3.57), Vector3(0.22, 0.26, 0.04), MAT_TAIL, false)
		g.box(Vector3(k * 0.96, 0.82, 3.57), Vector3(0.22, 0.14, 0.04), MAT_SIG_L if k < 0 else MAT_SIG_R, false)
		g.box(Vector3(k * 0.96, 0.66, 3.57), Vector3(0.22, 0.10, 0.04), MAT_HEAD, false)
		g.box(Vector3(k * 0.98, 2.74, 3.56), Vector3(0.18, 0.08, 0.04), MAT_TAIL, false)
		g.box(Vector3(k * 0.95, 0.26, 3.30), Vector3(0.32, 0.26, 0.04), MAT_RUBBER, false)
		g.box(Vector3(k * 0.86, 0.72, -3.56), Vector3(0.34, 0.16, 0.05), MAT_HEAD, false)
	g.box(Vector3(0, 0.42, 3.54), Vector3(w * 2.02, 0.24, 0.14), MAT_RUBBER, false)
	g.box(Vector3(0, 0.42, -3.54), Vector3(w * 2.02, 0.24, 0.14), MAT_RUBBER, false)
