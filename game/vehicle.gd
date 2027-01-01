extends Node3D

# Doctrate Driving v5.0 — Photoreal PBR Real-GLB Vehicle System
# Uses verified CC-BY 4.0 hero supercars (Ferrari 458 Spider, Porsche 911 GT3 RS 992,
# BMW M4 Competition, Khronos CarConcept) & CC0 1.0 street traffic/utility vehicles
# (hatch, sedan, taxi, coupe, suv, police, van, truck, bus).

const DecalShader = preload("res://game/decal.gdshader")
const GhostShader = preload("res://game/ghost.gdshader")
const BeamShader = preload("res://game/beam.gdshader")
const Geo = preload("res://game/geo.gd")

const PALETTE := [
	Color("0984f8"), # Electric Azure
	Color("d62828"), # Rosso Corsa
	Color("b6ef18"), # Volt Lime
	Color("eef2f7"), # Pearl Frost
	Color("6d28d9"), # Midnight Violet
	Color("15803d"), # British Emerald
	Color("f59e0b"), # Solar Gold
	Color("27313f"), # Titanium Slate
]
const PALETTE_NAMES := ["Azure", "Corsa", "Volt", "Pearl", "Violet", "Emerald", "Solar", "Slate"]

const RIM_PALETTE := [
	Color("d6dce5"), # Alloy Silver
	Color("1b2028"), # Matte Black
	Color("cfa14a"), # Bronze Gold
	Color("b6ef18"), # Lime Accent
]
const RIM_NAMES := ["Silver", "Matte", "Bronze", "Lime"]

const UNDERGLOW_PALETTE := [
	Color("000000"), # Off
	Color("b6ef18"), # Volt Lime
	Color("22d3ee"), # Neon Cyan
	Color("f43f5e"), # Hot Rose
	Color("a855f7"), # Electric Violet
]
const UNDERGLOW_NAMES := ["Off", "Volt", "Cyan", "Rose", "Violet"]

const PLATE_PRESETS := ["AZURE GT", "DRIFT", "APEX 01", "NITRO", "NIGHT", "BOSS", "SOLAR", "PRO"]

# Shared caches to eliminate load/allocation stutter on traffic spawns
static var _scene_cache := {}
static var _shadow_tex: ImageTexture = null
static var _glow_tex: ImageTexture = null
static var _shared_shadow_mat: ShaderMaterial = null
static var _shared_glow_quad: QuadMesh = null
static var _shared_beam_mesh: PlaneMesh = null
static var _shared_beam_mat: ShaderMaterial = null
static var _shared_ghost_mat: ShaderMaterial = null
static var _shadow_meshes := {}
static var _traffic_mat_cache := {} # key -> StandardMaterial3D

var body_node := Node3D.new()
var tires: Array[Node3D] = []
var front_hubs: Array[Node3D] = []
var layer_nodes: Array[GeometryInstance3D] = []
var paint_mats: Array[StandardMaterial3D] = []
var rim_mats: Array[StandardMaterial3D] = []
var head_mats: Array[StandardMaterial3D] = []
var tail_mats: Array[StandardMaterial3D] = []
var sig_mats: Array[StandardMaterial3D] = []
var glow_tail_mats: Array[StandardMaterial3D] = []
var glow_head_mats: Array[StandardMaterial3D] = []
var glow_bar_r: StandardMaterial3D
var glow_bar_b: StandardMaterial3D
var spot_lights: Array[SpotLight3D] = []
var underglow_mat: StandardMaterial3D
var underglow_strip: MeshInstance3D
var beam_nodes: Array[MeshInstance3D] = []
var plate_label: Label3D
var kind_name := "coupe"
var cur_layer := 1
var wheel_r := 0.35
var is_detailed := false
var is_patrol := false
var is_ghost := false
var _fast_mode := false
var _wetness := 0.14
var _night_amt := 0.0
var _rain_amt := 0.0
var _base_tint := Color.WHITE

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
			var dist := pow(pow(absf(nx) / 0.90, 3.0) + pow(absf(ny) / 0.90, 3.6), 1.0 / 3.2)
			var body_ao := clampf(1.0 - smoothstep(0.45, 1.02, dist), 0.0, 1.0)
			var core_d := pow(pow(absf(nx) / 0.76, 3.6) + pow(absf(ny) / 0.78, 4.2), 1.0 / 3.8)
			var core_ao := clampf(1.0 - smoothstep(0.46, 0.96, core_d), 0.0, 1.0)
			var tire_ao := 0.0
			for wx_c in [-0.72, 0.72]:
				for wy_c in [-0.55, 0.55]:
					var td := Vector2((nx - wx_c) / 0.18, (ny - wy_c) / 0.16).length()
					tire_ao = maxf(tire_ao, clampf(1.0 - smoothstep(0.36, 1.10, td), 0.0, 1.0))
			var alpha := clampf(body_ao * 0.52 + core_ao * 0.44 + tire_ao * 0.66, 0.0, 0.90)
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
			var core := pow(clampf(1.0 - d, 0.0, 1.0), 3.4)
			var halo := pow(clampf(1.0 - d, 0.0, 1.0), 1.6) * 0.32
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(core + halo, 0.0, 1.0)))
	_glow_tex = ImageTexture.create_from_image(img)
	return _glow_tex

static func _get_shared_shadow_mat() -> ShaderMaterial:
	if _shared_shadow_mat == null:
		_shared_shadow_mat = ShaderMaterial.new()
		_shared_shadow_mat.shader = DecalShader
		_shared_shadow_mat.set_shader_parameter("tex", get_shadow_tex())
		_shared_shadow_mat.set_shader_parameter("tint", Color(1.0, 1.0, 1.0, 0.92))
	return _shared_shadow_mat

static func _get_shared_glow_quad() -> QuadMesh:
	if _shared_glow_quad == null:
		_shared_glow_quad = QuadMesh.new()
		_shared_glow_quad.size = Vector2.ONE
	return _shared_glow_quad

static func _get_shared_beam_mesh() -> PlaneMesh:
	if _shared_beam_mesh == null:
		_shared_beam_mesh = PlaneMesh.new()
		_shared_beam_mesh.size = Vector2(2.4, 14.5)
	return _shared_beam_mesh

static func _get_shared_beam_mat() -> ShaderMaterial:
	if _shared_beam_mat == null:
		_shared_beam_mat = ShaderMaterial.new()
		_shared_beam_mat.shader = BeamShader
		_shared_beam_mat.set_shader_parameter("tint", Color(1.0, 0.94, 0.78, 0.028))
	return _shared_beam_mat

static func _get_shared_ghost_mat() -> ShaderMaterial:
	if _shared_ghost_mat == null:
		_shared_ghost_mat = ShaderMaterial.new()
		_shared_ghost_mat.shader = GhostShader
		_shared_ghost_mat.set_shader_parameter("tint", Color(0.28, 0.92, 1.0, 0.72))
	return _shared_ghost_mat

static func _get_shadow_mesh(key: String, sx: float, sz: float) -> PlaneMesh:
	if not _shadow_meshes.has(key):
		var m := PlaneMesh.new()
		m.size = Vector2(sx, sz)
		_shadow_meshes[key] = m
	return _shadow_meshes[key]

static func _load_car_scene(model_key: String) -> PackedScene:
	if _scene_cache.has(model_key):
		return _scene_cache[model_key]
	var path := "res://assets/v5/cars/%s.glb" % model_key
	if ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		_scene_cache[model_key] = ps
		return ps
	push_warning("Missing v5 car GLB: " + path)
	_scene_cache[model_key] = null
	return null

static func clear_caches() -> void:
	_scene_cache.clear()
	_traffic_mat_cache.clear()
	_shadow_meshes.clear()
	_shared_shadow_mat = null
	_shared_glow_quad = null
	_shared_beam_mesh = null
	_shared_beam_mat = null
	_shared_ghost_mat = null
	_shadow_tex = null
	_glow_tex = null

static func hero_model_for_car_id(car_id: int, kind: String) -> String:
	if kind == "truck": return "truck"
	if kind == "bus": return "bus"
	if kind == "van": return "van"
	if kind == "police" or car_id == 7: return "police"
	match posmod(car_id, 4):
		0: return "ferrari_458"
		1: return "m4"
		2: return "super_hero"
		_: return "gt3rs"

func set_layer_mask(mask: int) -> void:
	if cur_layer == mask:
		return
	cur_layer = mask
	for n in layer_nodes:
		if is_instance_valid(n):
			n.layers = mask

func set_fast_mode(flag: bool) -> void:
	_fast_mode = flag
	if is_instance_valid(body_node):
		var is_mob_f := flag and OS.has_feature("mobile") and (not is_detailed)
		for ln in layer_nodes:
			if is_instance_valid(ln) and ln is MeshInstance3D:
				if not is_detailed and not is_ghost:
					ln.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_mob_f else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for sp in spot_lights:
		if is_instance_valid(sp):
			sp.visible = (not flag) and (_night_amt > 0.25 or _rain_amt > 0.35)

func set_rain(r: float) -> void:
	_rain_amt = clampf(r, 0.0, 1.0)
	_refresh_coat_wetness()

func set_beacon(v: float) -> void:
	if glow_bar_r != null and glow_bar_b != null:
		glow_bar_r.albedo_color = Color(1.0, 0.06, 0.14, 0.96 if v > 0.0 else 0.08)
		glow_bar_b.albedo_color = Color(0.08, 0.44, 1.0, 0.96 if v <= 0.0 else 0.08)

func _refresh_coat_wetness() -> void:
	var w := clampf(_wetness + _rain_amt * 0.65, 0.0, 1.0)
	var cr := lerpf(0.09, 0.03, w)
	for pm in paint_mats:
		if is_instance_valid(pm):
			pm.clearcoat_roughness = cr

func apply_biome(cfg: Dictionary, rain_amt := 0.0) -> void:
	if is_ghost:
		return
	_night_amt = float(cfg.get("night_amt", 0.0))
	_wetness = float(cfg.get("wetness", 0.14))
	_rain_amt = clampf(rain_amt, 0.0, 1.0)
	_refresh_coat_wetness()

func apply_style(color: Color, rim_idx := 0, _stripe_on := false, dmg := 0.0, underglow_idx := 0, plate_text := "") -> void:
	if is_ghost:
		return
	_base_tint = color
	for pm in paint_mats:
		if is_instance_valid(pm):
			var c_use := color.darkened(dmg * 0.16)
			pm.albedo_color = c_use
			pm.roughness = clampf(0.22 + dmg * 0.24, 0.16, 0.62)
	var rc: Color = RIM_PALETTE[clampi(rim_idx, 0, RIM_PALETTE.size() - 1)]
	for rm in rim_mats:
		if is_instance_valid(rm):
			rm.albedo_color = rc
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

func _add_led_box(parent: Node3D, pos: Vector3, sz: Vector3, col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	var bm := BoxMesh.new()
	bm.size = sz
	var inst := MeshInstance3D.new()
	inst.mesh = bm
	inst.material_override = m
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	layer_nodes.append(inst)
	return m

func _collect_meshes(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node)
	for c in node.get_children():
		_collect_meshes(c, out_list)

func _upgrade_materials(root: Node, model_key: String, color: Color, rim_idx: int) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	var is_traffic_baked := model_key in ["hatch", "sedan", "taxi", "coupe", "suv", "police", "van", "truck", "bus"]
	var rim_col: Color = RIM_PALETTE[clampi(rim_idx, 0, RIM_PALETTE.size() - 1)]
	var mat_remap := {}

	for mi in meshes:
		layer_nodes.append(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if (is_ghost or (not is_detailed and OS.has_feature("mobile") and _fast_mode and is_traffic_baked)) else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if is_ghost:
			mi.material_override = _get_shared_ghost_mat()
			continue
		if mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var src := mi.get_active_material(si)
			if src == null:
				continue
			if not (src is StandardMaterial3D):
				continue
			var sm := src as StandardMaterial3D
			var mname := sm.resource_name.to_lower()

			if is_traffic_baked:
				# Single baked material covers body AND rubber tires: keep low metallic/clearcoat
				# so tires stay dark matte rubber instead of mirroring bright blue sky!
				var cache_key := "%s_%d_%d" % [model_key, int(color.r * 5.0), int(color.b * 5.0)]
				if not _traffic_mat_cache.has(cache_key):
					var tm := sm.duplicate() as StandardMaterial3D
					tm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					tm.metallic = 0.04
					tm.roughness = 0.56 if model_key != "truck" and model_key != "suv" else 0.64
					tm.clearcoat_enabled = true
					tm.clearcoat = 0.22 if model_key in ["sedan", "hatch", "coupe", "taxi", "police"] else 0.10
					tm.clearcoat_roughness = 0.30
					if model_key in ["sedan", "hatch", "coupe", "suv"]:
						tm.albedo_color = Color.WHITE.lerp(color, 0.24)
					_traffic_mat_cache[cache_key] = tm
				mi.set_surface_override_material(si, _traffic_mat_cache[cache_key])
				continue

			var id_key := src.get_instance_id()
			if mat_remap.has(id_key):
				mi.set_surface_override_material(si, mat_remap[id_key])
				continue

			var dm := sm.duplicate() as StandardMaterial3D
			dm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

			# Hero CC-BY 4.0 supercar PBR calibration!
			if mname.contains("mat_paint") or mname.contains("body_color") or mname.contains("id12_paint"):
				dm.albedo_color = color
				dm.metallic = 0.74
				dm.roughness = 0.22
				dm.clearcoat_enabled = true
				dm.clearcoat = 1.0
				dm.clearcoat_roughness = 0.07
				paint_mats.append(dm)
			elif mname.contains("mat_glass") or mname.contains("glass_gray") or mname.contains("glass"):
				dm.albedo_color = Color(0.04, 0.07, 0.11, 0.90)
				dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if mname.contains("gray") else BaseMaterial3D.TRANSPARENCY_DISABLED
				dm.metallic = 0.35
				dm.roughness = 0.05
				dm.clearcoat_enabled = true
				dm.clearcoat = 1.0
				dm.clearcoat_roughness = 0.03
			elif mname.contains("mat_taillight") or mname.contains("taillight"):
				dm.albedo_color = Color(0.70, 0.03, 0.03)
				dm.roughness = 0.14
				dm.emission_enabled = true
				dm.emission = Color(1.0, 0.06, 0.02)
				dm.emission_energy_multiplier = 0.5
				tail_mats.append(dm)
			elif mname.contains("mat_headlight") or mname.contains("projector") or mname.contains("headlight_high") or mname.contains("led111"):
				dm.albedo_color = Color(0.95, 0.97, 1.0)
				dm.roughness = 0.08
				dm.emission_enabled = true
				dm.emission = Color(1.0, 0.96, 0.86)
				dm.emission_energy_multiplier = 0.0
				head_mats.append(dm)
			elif mname.contains("mat_signal") or mname.contains("turn_signal"):
				dm.emission_enabled = true
				dm.emission = Color(1.0, 0.60, 0.05)
				dm.emission_energy_multiplier = 0.0
				sig_mats.append(dm)
			elif mname.contains("mat_alloy") or mname.contains("metal_chrome") or mname.contains("rim"):
				if not mname.contains("m8rim"):
					dm.albedo_color = rim_col
					rim_mats.append(dm)
				dm.metallic = 0.82
				dm.roughness = 0.30
			elif mname.contains("tire") or mname.contains("rubber"):
				dm.metallic = 0.0
				dm.roughness = 0.78
			elif mname.contains("carbon"):
				dm.metallic = 0.28
				dm.roughness = 0.30
				dm.clearcoat_enabled = true
				dm.clearcoat = 0.80
				dm.clearcoat_roughness = 0.12
			elif mname.contains("body") or mname.contains("livery"):
				dm.clearcoat_enabled = true
				dm.clearcoat = 0.92
				dm.clearcoat_roughness = 0.09
				dm.roughness = minf(dm.roughness, 0.26)

			mat_remap[id_key] = dm
			mi.set_surface_override_material(si, dm)

func _setup_wheels(root: Node) -> void:
	for wk in ["FL", "FR", "RL", "RR"]:
		var wn := root.find_child("Wheel_" + wk, true, false) as Node3D
		if wn == null:
			continue
		if wk == "FL" or wk == "FR":
			var par := wn.get_parent()
			var hub := Node3D.new()
			hub.name = "SteerHub_" + wk
			hub.position = wn.position
			hub.rotation = wn.rotation
			par.add_child(hub)
			wn.reparent(hub, false)
			wn.position = Vector3.ZERO
			wn.rotation = Vector3.ZERO
			front_hubs.append(hub)
		tires.append(wn)

func make(color: Color, kind := "coupe", patrol := false, detailed := false, rim_idx := 0, stripe_on := false, ghost := false, underglow_idx := 0, plate_text := "", hero_id := -1) -> void:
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
	paint_mats.clear()
	rim_mats.clear()
	head_mats.clear()
	tail_mats.clear()
	sig_mats.clear()
	glow_tail_mats.clear()
	glow_head_mats.clear()
	spot_lights.clear()
	beam_nodes.clear()
	glow_bar_r = null
	glow_bar_b = null
	underglow_mat = null
	underglow_strip = null
	plate_label = null

	body_node = Node3D.new()
	add_child(body_node)

	var model_key := kind
	if model_key == "super":
		model_key = "coupe"
	if is_ghost:
		model_key = "ferrari_458"
	elif detailed and hero_id >= 0:
		model_key = hero_model_for_car_id(hero_id, "police" if is_patrol else kind)
	elif detailed:
		model_key = hero_model_for_car_id(0, "police" if is_patrol else kind)
	elif is_patrol:
		model_key = "police"

	var half_w := 1.00
	var half_l := 2.28
	var tail_y := 0.78
	var head_y := 0.64
	wheel_r = 0.35
	match model_key:
		"hatch": half_w = 0.94; half_l = 1.98; tail_y = 0.80; head_y = 0.64; wheel_r = 0.32
		"sedan", "taxi": half_w = 0.96; half_l = 2.28; tail_y = 0.82; head_y = 0.65; wheel_r = 0.34
		"coupe": half_w = 1.04; half_l = 2.23; tail_y = 0.78; head_y = 0.62; wheel_r = 0.35
		"suv": half_w = 1.10; half_l = 2.42; tail_y = 0.96; head_y = 0.82; wheel_r = 0.41
		"police": half_w = 0.99; half_l = 2.39; tail_y = 0.82; head_y = 0.64; wheel_r = 0.35
		"van": half_w = 1.10; half_l = 2.65; tail_y = 1.02; head_y = 0.78; wheel_r = 0.38
		"truck": half_w = 1.24; half_l = 3.28; tail_y = 0.62; head_y = 0.84; wheel_r = 0.46
		"bus": half_w = 1.14; half_l = 3.55; tail_y = 0.92; head_y = 0.68; wheel_r = 0.45
		"ferrari_458": half_w = 1.06; half_l = 2.26; tail_y = 0.76; head_y = 0.60; wheel_r = 0.35
		"gt3rs": half_w = 1.01; half_l = 2.28; tail_y = 0.78; head_y = 0.62; wheel_r = 0.36
		"m4": half_w = 1.04; half_l = 2.39; tail_y = 0.80; head_y = 0.62; wheel_r = 0.35
		"super_hero": half_w = 1.04; half_l = 2.21; tail_y = 0.76; head_y = 0.58; wheel_r = 0.34

	if not is_ghost:
		var sh_node := MeshInstance3D.new()
		sh_node.mesh = _get_shadow_mesh(model_key, half_w * 2.48, half_l * 2.36)
		sh_node.material_override = _get_shared_shadow_mat()
		sh_node.position = Vector3(0, 0.022, 0.0)
		sh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sh_node)
		layer_nodes.append(sh_node)

	var ps := _load_car_scene(model_key)
	if ps != null:
		var inst := ps.instantiate() as Node3D
		body_node.add_child(inst)
		_upgrade_materials(inst, model_key, color, rim_idx)
		_setup_wheels(inst)
	else:
		# Fallback visible proxy (never silent invisible node)
		var g := Geo.new()
		g.box(Vector3(0, 0.65, 0), Vector3(half_w * 1.9, 1.0, half_l * 1.9), Color(color.r, color.g, color.b, 1.0), false)
		var fbm := StandardMaterial3D.new()
		fbm.albedo_color = color
		var fb := Geo.instance(body_node, g.mesh(fbm))
		layer_nodes.append(fb)

	if not is_ghost and detailed:
		# Underglow sill tubes
		underglow_mat = StandardMaterial3D.new()
		underglow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		underglow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		underglow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		underglow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var ug_g := Geo.new()
		for k in [-1, 1]:
			ug_g.box(Vector3(k * (half_w * 0.86), 0.13, 0.0), Vector3(0.055, 0.028, half_l * 1.12), Color.WHITE, false)
		underglow_strip = Geo.instance(body_node, ug_g.mesh(underglow_mat))
		underglow_strip.visible = underglow_idx > 0
		layer_nodes.append(underglow_strip)

		var def_plate := "458 GT" if model_key == "ferrari_458" else ("GT3 RS" if model_key == "gt3rs" else ("M4 COMP" if model_key == "m4" else "APEX GT"))
		var py := 0.45 if model_key == "ferrari_458" else (0.50 if model_key in ["super_hero", "truck"] else (0.56 if model_key == "m4" else 0.52))
		var pz := (half_l + 0.008) if model_key == "ferrari_458" else (half_l + 0.018)
		var pbm := BoxMesh.new()
		pbm.size = Vector3(0.40, 0.095, 0.016)
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color("e8edf3")
		pmat.roughness = 0.35
		pmat.metallic = 0.05
		var p_back := MeshInstance3D.new()
		p_back.mesh = pbm
		p_back.material_override = pmat
		p_back.position = Vector3(0.0, py, pz)
		p_back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body_node.add_child(p_back)
		layer_nodes.append(p_back)
		plate_label = Label3D.new()
		plate_label.text = plate_text if not plate_text.is_empty() else def_plate
		plate_label.font = preload("res://assets/Barlow-SemiBold.ttf")
		plate_label.font_size = 56
		plate_label.modulate = Color("0f172a")
		plate_label.outline_size = 0
		plate_label.pixel_size = 0.00105
		plate_label.position = Vector3(0.0, py, pz + 0.011)
		body_node.add_child(plate_label)
		layer_nodes.append(plate_label)

		# Real GPU SpotLight3D headlight projectors (night/rain wet specular pop, no shadows!)
		for k in [-1, 1]:
			var sp := SpotLight3D.new()
			sp.position = Vector3(k * (half_w * 0.62), head_y + 0.08, -half_l - 0.06)
			sp.rotation_degrees = Vector3(-9.0, 0.0, 0.0)
			sp.spot_range = 42.0
			sp.spot_angle = 30.0
			sp.spot_attenuation = 1.4
			sp.light_color = Color(1.0, 0.94, 0.80)
			sp.light_energy = 0.0
			sp.shadow_enabled = false
			sp.visible = false
			body_node.add_child(sp)
			spot_lights.append(sp)

	if not is_ghost:
		# Crisp optical HDR glow quads + physical headlamp lenses on traffic/truck/police
		var tail_sz := 0.72 if detailed else 0.58
		var is_baked := model_key in ["hatch", "sedan", "taxi", "coupe", "suv", "police", "van", "truck", "bus"]
		var gx_frac := 0.54 if is_baked else 0.64
		var tz_off := (half_l - 0.04) if is_baked else (half_l + 0.05)
		var hz_off := (-half_l + 0.04) if is_baked else (-half_l - 0.08)
		for k in [-1, 1]:
			glow_tail_mats.append(_add_glow_quad(body_node, Vector3(k * (half_w * gx_frac), tail_y, tz_off), tail_sz, Color(1.0, 0.08, 0.04, 0.22)))
			if detailed or is_patrol or is_baked:
				glow_head_mats.append(_add_glow_quad(body_node, Vector3(k * (half_w * gx_frac), head_y, hz_off), 0.78 if detailed else 0.58, Color(1.0, 0.94, 0.76, 0.0)))
			if model_key == "truck":
				head_mats.append(_add_led_box(body_node, Vector3(k * (half_w * 0.58), head_y, -half_l + 0.05), Vector3(0.32, 0.10, 0.05), Color(1.0, 0.96, 0.88)))
			if detailed or is_patrol:
				var bm := MeshInstance3D.new()
				bm.mesh = _get_shared_beam_mesh()
				bm.material_override = _get_shared_beam_mat()
				bm.position = Vector3(k * (half_w * 0.60), 0.25, -half_l - 7.1)
				bm.rotation.x = -0.025
				bm.visible = false
				bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				body_node.add_child(bm)
				beam_nodes.append(bm)
				layer_nodes.append(bm)
		if is_patrol:
			var by_bar := 1.56 if model_key == "police" else 1.58
			glow_bar_r = _add_glow_quad(body_node, Vector3(0.42, by_bar, 0.04), 1.75, Color(1.0, 0.06, 0.14, 0.90))
			glow_bar_b = _add_glow_quad(body_node, Vector3(-0.42, by_bar, 0.04), 1.75, Color(0.08, 0.44, 1.0, 0.90))
		apply_style(color, rim_idx, stripe_on, 0.0, underglow_idx, plate_text)

func animate(distance: float, steer_yaw: float, is_braking: bool, _is_reversing := false, lights_on := false, sig_dir := 0, blink_phase := 0.0, roll := 0.0, pitch := 0.0, beacon_v := 0.0) -> void:
	for hub in front_hubs:
		if is_instance_valid(hub):
			hub.rotation.y = -steer_yaw
	var spin := -distance / maxf(0.1, wheel_r)
	for tire in tires:
		if is_instance_valid(tire):
			tire.rotate_x(spin)
	body_node.rotation.z = roll
	body_node.rotation.x = pitch

	var hl_e := 3.6 if lights_on else 0.0
	var tl_e := 4.4 if is_braking else (1.3 if lights_on else 0.35)
	var sg_e := 3.2 if (sig_dir != 0 and blink_phase > 0.0) else 0.0
	for hm in head_mats:
		if is_instance_valid(hm):
			if hm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				hm.albedo_color = Color(1.0, 0.96, 0.85) if lights_on else Color(0.46, 0.48, 0.52)
			else:
				hm.emission_energy_multiplier = hl_e
	for tm in tail_mats:
		if is_instance_valid(tm):
			if tm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				tm.albedo_color = Color(1.0, 0.14, 0.06) if is_braking else (Color(0.85, 0.06, 0.04) if lights_on else Color(0.38, 0.03, 0.03))
			else:
				tm.emission_energy_multiplier = tl_e
	for sm in sig_mats:
		if is_instance_valid(sm):
			sm.emission_energy_multiplier = sg_e

	for tm_g in glow_tail_mats:
		tm_g.albedo_color = Color(1.0, 0.12, 0.05, 0.88 if is_braking else (0.38 if lights_on else 0.16))
	for hm_g in glow_head_mats:
		hm_g.albedo_color = Color(1.0, 0.94, 0.78, 0.65 if lights_on else 0.0)
	for bm in beam_nodes:
		bm.visible = lights_on
	for sp in spot_lights:
		var use_sp := lights_on and not _fast_mode
		sp.visible = use_sp
		if use_sp:
			sp.light_energy = 2.0 if _night_amt > 0.35 else 0.9
	if is_patrol:
		set_beacon(beacon_v)
