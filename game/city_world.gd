extends Node3D

# Doctrate Driving v5.0 — Photorealistic PBR 140m City Grid World Builder
# - Real Poly Haven CC0 HDRI skies + Sky IBL + Reflections + ACES/AgX Tonemap + HDR Glow
# - Real DirectionalLight3D with crisp soft PCF shadows (tuned distance for mobile vs desktop)
# - Real scanned CC0 Asphalt033 + Concrete048 + puddle_mask via game/v5_road.gdshader
# - 6 modular AAA Blender buildings (bldg_*.glb) with window-pane-masked night emissive maps
# - Real branching botanical broadleaf trees (tree_urban_a/b.glb) with photographic alpha cards
# - Curved LED streetlamps (streetlamp.glb) & decimated Poly Haven scanned street props
#   (concrete_road_barrier, fire_hydrant, metal_trash_can, modular_street_seating)

const Geo = preload("res://game/geo.gd")
const Drive = preload("res://game/drive.gd")
const CitySim = preload("res://game/city_sim.gd")
const RoadShader = preload("res://game/v5_road.gdshader")
const ParkingPadTex = preload("res://assets/parking_pad.png")

const AsphaltAlb = preload("res://assets/v5/pbr/asphalt_dark_albedo.jpg")
const AsphaltNrm = preload("res://assets/v5/pbr/asphalt_dark_normal.jpg")
const AsphaltOrm = preload("res://assets/v5/pbr/asphalt_dark_orm.jpg")
const WalkAlb = preload("res://assets/v5/pbr/concrete_walk_albedo.jpg")
const WalkNrm = preload("res://assets/v5/pbr/concrete_walk_normal.jpg")
const PuddleMask = preload("res://assets/v5/pbr/puddle_mask.png")
const ShopGlassAlb = preload("res://assets/v5/pbr/facade_dark_glass_albedo.jpg")
const ShopGlassNrm = preload("res://assets/v5/pbr/facade_dark_glass_normal.jpg")
const ShopGlassEm = preload("res://assets/v5/pbr/facade_dark_glass_emissive.jpg")

const HdriPaths := [
	"res://assets/v5/hdri/sky_sunset.hdr",
	"res://assets/v5/hdri/sky_day.hdr",
	"res://assets/v5/hdri/sky_night.hdr",
	"res://assets/v5/hdri/sky_canyon.hdr",
	"res://assets/v5/hdri/sky_rain.hdr",
]
var _hdri_cache := {}

const GRID := CitySim.GRID # 140.0
const HALF := GRID * 0.5 # 70.0
const ROAD_H := CitySim.ROAD_HALF # 10.0

var env_node := WorldEnvironment.new()
var sun_light := DirectionalLight3D.new()
var player_lamp_pool := OmniLight3D.new()
var sky_mat := PanoramaSkyMaterial.new()
var road_mat := ShaderMaterial.new()
var kerb_r_mat := StandardMaterial3D.new()
var kerb_w_mat := StandardMaterial3D.new()
var median_mat := StandardMaterial3D.new()
var dark_steel_mat := StandardMaterial3D.new()
var pole_mat := StandardMaterial3D.new()
var horizon_mat := StandardMaterial3D.new()
var canyon_hor_mat := StandardMaterial3D.new()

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
var bar_nodes: Array[Node3D] = []

var _scene_cache := {}
var _facade_em_mats: Array[StandardMaterial3D] = []
var _shop_glass_mats: Array[StandardMaterial3D] = []
var _lamp_lens_mats: Array[StandardMaterial3D] = []
var _bulb_mesh: SphereMesh
var _bulb_mats := []
var _road_cross_mesh: ArrayMesh
var _median_mesh: BoxMesh
var _kerb_mesh: BoxMesh
var current_biome := -1
var _tile_radius := 1
var _mobile_fast := false
var _rain_amt := 0.0
var _night_amt := 0.0

func _get_hdri(idx: int) -> Texture2D:
	var p: String = HdriPaths[clampi(idx, 0, HdriPaths.size() - 1)]
	if not _hdri_cache.has(p):
		# Keep only 1 active HDRI resident in mobile VRAM at a time!
		if OS.has_feature("mobile"):
			_hdri_cache.clear()
		_hdri_cache[p] = load(p)
	return _hdri_cache[p]

func apply_quality_profile(prof: Dictionary) -> void:
	var fast_f := bool(prof.get("fast_mode", _mobile_fast))
	var changed_rad := (_tile_radius != int(prof.get("tile_radius", _tile_radius)))
	_tile_radius = int(prof.get("tile_radius", _tile_radius))
	_mobile_fast = fast_f
	road_mat.set_shader_parameter("fast_mode", 1.0 if fast_f else 0.0)
	if is_instance_valid(sun_light):
		sun_light.directional_shadow_mode = int(prof.get("shadow_splits", sun_light.directional_shadow_mode))
		sun_light.directional_shadow_max_distance = float(prof.get("shadow_dist", 52.0))
		sun_light.directional_shadow_fade_start = 0.74
		sun_light.shadow_blur = float(prof.get("shadow_blur", 1.2))
	if env_node.environment != null:
		var use_glow := bool(prof.get("glow", true))
		env_node.environment.glow_enabled = use_glow
		env_node.environment.glow_intensity = 0.28 if use_glow else 0.0
		env_node.environment.glow_bloom = 0.04 if use_glow else 0.0
		env_node.environment.fog_aerial_perspective = 0.45 if bool(prof.get("aerial_fog", false)) else 0.0
	if changed_rad and tiles_root.get_child_count() > 0:
		for k in tiles.keys():
			var nd: Node3D = tiles[k].node
			tiles_root.remove_child(nd)
			nd.queue_free()
		tiles.clear()

func set_mobile_fast(flag: bool) -> void:
	_mobile_fast = flag
	road_mat.set_shader_parameter("fast_mode", 1.0 if flag else 0.0)
	if is_instance_valid(sun_light):
		var is_mob := OS.has_feature("mobile")
		sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if (flag and is_mob) else (DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if is_mob else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
		sun_light.directional_shadow_max_distance = 44.0 if (flag and is_mob) else (58.0 if flag else (74.0 if is_mob else 118.0))
		sun_light.directional_shadow_fade_start = 0.72
		sun_light.shadow_blur = 0.7 if flag else 1.6
	if env_node.environment != null:
		# Full-screen multi-pass HDR bloom is heavy on Adreno 615 GLES3; keep crisp ACES+IBL on quality 0
		env_node.environment.glow_enabled = not (flag and OS.has_feature("mobile"))
		env_node.environment.glow_intensity = 0.20 if flag else 0.28
		env_node.environment.glow_bloom = 0.02 if flag else 0.04

func _ready() -> void:
	_tile_radius = 1 if OS.has_feature("mobile") else 2

func _load_city_glb(key: String) -> PackedScene:
	if _scene_cache.has(key):
		return _scene_cache[key]
	var path := "res://assets/v5/city/%s.glb" % key
	if ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		_scene_cache[key] = ps
		return ps
	push_warning("Missing v5 city GLB: " + path)
	_scene_cache[key] = null
	return null

func _setup_shared_pbr_mats() -> void:
	kerb_r_mat.albedo_color = Color("8c2b24")
	kerb_r_mat.roughness = 0.84
	kerb_w_mat.albedo_color = Color("b6b2a8")
	kerb_w_mat.roughness = 0.84
	median_mat.albedo_texture = WalkAlb
	median_mat.normal_enabled = true
	median_mat.normal_texture = WalkNrm
	median_mat.normal_scale = 0.75
	median_mat.uv1_triplanar = false
	median_mat.uv1_scale = Vector3(0.5, 6.0, 1.0)
	median_mat.albedo_color = Color("868b94")
	median_mat.roughness = 0.86
	dark_steel_mat.albedo_color = Color("181c22")
	dark_steel_mat.metallic = 0.82
	dark_steel_mat.roughness = 0.34
	pole_mat.albedo_color = Color("262c34")
	pole_mat.metallic = 0.78
	pole_mat.roughness = 0.38
	horizon_mat.albedo_color = Color("394352")
	horizon_mat.roughness = 0.88
	canyon_hor_mat.albedo_color = Color("9e5f45")
	canyon_hor_mat.roughness = 0.94

func _build_road_cross_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	# Entire 140x140m tile plane at y=0 (v5_road.gdshader seamlessly renders road + concrete sidewalks!)
	var p := [
		Vector3(-HALF, 0.0, -HALF),
		Vector3(HALF, 0.0, -HALF),
		Vector3(HALF, 0.0, HALF),
		Vector3(-HALF, 0.0, HALF),
	]
	for idx in [0, 1, 2, 0, 2, 3]:
		var v: Vector3 = p[idx]
		st.set_uv(Vector2(v.x * 0.2, v.z * 0.2))
		st.add_vertex(v)
	return st.commit()

func _patch_city_materials(root: Node, is_tree: bool, is_lamp: bool, is_bldg: bool) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		var cast_sh := is_tree or (is_bldg and not _mobile_fast)
		if is_bldg and OS.has_feature("mobile"):
			cast_sh = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if is_tree:
			mi.visibility_range_end = 115.0 if _mobile_fast else 210.0
			mi.visibility_range_end_margin = 16.0
		elif is_lamp:
			mi.visibility_range_end = 120.0 if _mobile_fast else 220.0
			mi.visibility_range_end_margin = 16.0
		elif not is_bldg:
			mi.visibility_range_end = 68.0 if _mobile_fast else 145.0
			mi.visibility_range_end_margin = 12.0
		if mi.mesh != null:
			for si in mi.mesh.get_surface_count():
				var sm := mi.get_active_material(si) as StandardMaterial3D
				if sm == null:
					continue
				var mn := sm.resource_name.to_lower()
				if is_tree and (mn.contains("leave") or mn.contains("leaf")):
					sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					sm.alpha_scissor_threshold = 0.44
					sm.cull_mode = BaseMaterial3D.CULL_DISABLED
					sm.roughness = 0.56
					sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				elif is_lamp and mn.contains("lamplens"):
					sm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
					sm.emission_enabled = true
					sm.emission = Color(1.0, 0.86, 0.60)
					sm.emission_energy_multiplier = 4.2 if _night_amt > 0.25 else 0.4
					if not _lamp_lens_mats.has(sm):
						_lamp_lens_mats.append(sm)
				elif is_bldg and mn.contains("facade"):
					sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					if sm.emission_texture != null:
						sm.emission_enabled = true
						sm.emission_energy_multiplier = 1.65 if _night_amt > 0.35 else 0.0
						if not _facade_em_mats.has(sm):
							_facade_em_mats.append(sm)
				elif is_bldg and mn.contains("shopglass"):
					sm.albedo_texture = ShopGlassAlb
					sm.albedo_color = Color(0.24, 0.28, 0.35)
					sm.normal_enabled = true
					sm.normal_texture = ShopGlassNrm
					sm.normal_scale = 0.60
					sm.uv1_triplanar = false
					sm.uv1_scale = Vector3(4.0, 1.2, 1.0)
					sm.metallic = 0.58
					sm.roughness = 0.14
					sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					sm.emission_enabled = true
					sm.emission = Color(0.55, 0.42, 0.26)
					sm.emission_texture = ShopGlassEm
					sm.emission_energy_multiplier = 0.16 if _night_amt > 0.35 else 0.0
					if not _shop_glass_mats.has(sm):
						_shop_glass_mats.append(sm)
				else:
					sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	for c in root.get_children():
		_patch_city_materials(c, is_tree, is_lamp, is_bldg)

func create() -> void:
	_setup_shared_pbr_mats()

	# 1. Real HDRI Environment + Tonemapper + Subtle HDR Bloom + Exponential Fog
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.radiance_size = Sky.RADIANCE_SIZE_128 if OS.has_feature("mobile") else Sky.RADIANCE_SIZE_256
	sky_mat.panorama = _get_hdri(0)
	env.sky.sky_material = sky_mat
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.28
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.35
	env.glow_hdr_scale = 2.0
	env.fog_enabled = true
	env.fog_density = 0.0022
	env.fog_aerial_perspective = 0.0 if OS.has_feature("mobile") else 0.45
	env.fog_sky_affect = 0.24
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.06
	env_node.environment = env
	add_child(env_node)

	# 2. Primary Sun / Moon DirectionalLight3D with real soft PCF shadows
	sun_light.shadow_enabled = true
	sun_light.shadow_bias = 0.04
	sun_light.shadow_normal_bias = 1.8
	sun_light.shadow_blur = 1.6
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if OS.has_feature("mobile") else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.directional_shadow_max_distance = 62.0 if OS.has_feature("mobile") else 118.0
	add_child(sun_light)

	# Warm overhead streetlamp pool that gently tracks player at night (1 cheap OmniLight3D, no shadows!)
	player_lamp_pool.light_color = Color(1.0, 0.84, 0.56)
	player_lamp_pool.light_energy = 0.0
	player_lamp_pool.omni_range = 24.0
	player_lamp_pool.omni_attenuation = 1.6
	player_lamp_pool.shadow_enabled = false
	add_child(player_lamp_pool)

	# 3. Scanned PBR roadbed shader
	road_mat.shader = RoadShader
	road_mat.set_shader_parameter("asphalt_albedo", AsphaltAlb)
	road_mat.set_shader_parameter("asphalt_normal", AsphaltNrm)
	road_mat.set_shader_parameter("asphalt_orm", AsphaltOrm)
	road_mat.set_shader_parameter("walk_albedo", WalkAlb)
	road_mat.set_shader_parameter("walk_normal", WalkNrm)
	road_mat.set_shader_parameter("puddle_mask", PuddleMask)
	road_mat.set_shader_parameter("grid_pitch", GRID)
	road_mat.set_shader_parameter("road_half", ROAD_H)

	_road_cross_mesh = _build_road_cross_mesh()
	_median_mesh = BoxMesh.new()
	_median_mesh.size = Vector3(0.44, 0.28, HALF - 10.2)
	_kerb_mesh = BoxMesh.new()
	_kerb_mesh.size = Vector3(0.46, 0.22, 6.0)

	_bulb_mesh = SphereMesh.new()
	_bulb_mesh.radius = 0.23
	_bulb_mesh.height = 0.46
	_bulb_mesh.radial_segments = 10
	_bulb_mesh.rings = 6

	_bulb_mats.clear()
	for pair in [
		[Color("2b1212"), Color("ff2e2e")],
		[Color("2b2412"), Color("ffbe1f")],
		[Color("122b1b"), Color("22e068")],
	]:
		var row := []
		for bi_i in 2:
			var col_v: Color = pair[bi_i]
			var sm := StandardMaterial3D.new()
			sm.albedo_color = col_v
			sm.roughness = 0.16
			if bi_i == 1:
				sm.emission_enabled = true
				sm.emission = col_v
				sm.emission_energy_multiplier = 3.8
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
	turn_mat.albedo_color = Color("4ade80")
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color("0c1420")
	bg_mat.roughness = 0.45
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
	r_mi.material_override = dark_steel_mat
	r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	turn_arrow.add_child(r_mi)
	turn_arrow.scale = Vector3.ONE * 0.68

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
	var lime_m := StandardMaterial3D.new()
	lime_m.albedo_color = Color("b6ef18")
	lime_m.emission_enabled = true
	lime_m.emission = Color("b6ef18")
	lime_m.emission_energy_multiplier = 3.2
	var chk_w := StandardMaterial3D.new()
	chk_w.albedo_color = Color("f1f5f9")
	chk_w.roughness = 0.6
	for i in 20:
		for rz in [-0.5, 0.5]:
			var sq := BoxMesh.new()
			sq.size = Vector3(1.0, 0.02, 1.0)
			var smi := MeshInstance3D.new()
			smi.mesh = sq
			smi.position = Vector3(-9.5 + float(i), 0.03, rz)
			smi.material_override = chk_w if ((i + (0 if rz < 0 else 1)) % 2 == 0) else dark_steel_mat
			smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			checkpoint_gate.add_child(smi)
	for sx in [-1.0, 1.0]:
		var col_m := CylinderMesh.new()
		col_m.top_radius = 0.22; col_m.bottom_radius = 0.28; col_m.height = 6.8; col_m.radial_segments = 10
		var cmi := MeshInstance3D.new()
		cmi.mesh = col_m; cmi.position = Vector3(sx * 10.6, 3.4, 0.0); cmi.material_override = pole_mat
		checkpoint_gate.add_child(cmi)
		var strip := BoxMesh.new(); strip.size = Vector3(0.42, 4.5, 0.42)
		var stmi := MeshInstance3D.new()
		stmi.mesh = strip; stmi.position = Vector3(sx * 10.6, 3.4, 0.0); stmi.material_override = lime_m
		checkpoint_gate.add_child(stmi)
	var bar := BoxMesh.new(); bar.size = Vector3(21.8, 1.15, 0.52)
	var bmi := MeshInstance3D.new(); bmi.mesh = bar; bmi.position = Vector3(0, 6.7, 0); bmi.material_override = dark_steel_mat
	checkpoint_gate.add_child(bmi)
	var bglow := BoxMesh.new(); bglow.size = Vector3(19.0, 0.36, 0.58)
	var gmi := MeshInstance3D.new(); gmi.mesh = bglow; gmi.position = Vector3(0, 6.7, 0); gmi.material_override = lime_m
	checkpoint_gate.add_child(gmi)
	checkpoint_gate.visible = false

func _build_figures() -> void:
	var dg := Geo.new()
	dg.box(Vector3(0, 0.45, 0), Vector3(0.32, 0.72, 0.22), Color(0.18, 0.26, 0.42, 1.0), false)
	dg.box(Vector3(0, 1.05, 0), Vector3(0.44, 0.52, 0.28), Color(0.94, 0.34, 0.16, 1.0), false)
	dg.box(Vector3(0, 1.50, 0), Vector3(0.28, 0.28, 0.28), Color(0.94, 0.78, 0.64, 1.0), false)
	var dm := StandardMaterial3D.new(); dm.vertex_color_use_as_albedo = true; dm.roughness = 0.72
	Geo.instance(driver_fig, dg.mesh(dm))
	driver_fig.visible = false

	var pg := Geo.new()
	pg.box(Vector3(0, 0.45, 0), Vector3(0.32, 0.72, 0.22), Color(0.16, 0.16, 0.19, 1.0), false)
	pg.box(Vector3(0, 1.05, 0), Vector3(0.44, 0.52, 0.28), Color(0.95, 0.94, 0.90, 1.0), false)
	pg.box(Vector3(0, 1.50, 0), Vector3(0.28, 0.28, 0.28), Color(0.94, 0.78, 0.64, 1.0), false)
	Geo.instance(professor_fig, pg.mesh(dm))
	professor_fig.visible = false

func _sync_sky_and_lights() -> void:
	var b := current_biome
	var env := env_node.environment
	if env == null:
		return
	var is_rain := _rain_amt > 0.35
	if b == Drive.BIOME_NIGHT:
		sky_mat.panorama = _get_hdri(2)
		sun_light.light_color = Color("9fb8ff")
		sun_light.light_energy = 0.36
		sun_light.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
		env.ambient_light_energy = 0.78
		env.tonemap_exposure = 1.06
		env.fog_light_color = Color("131b2c")
		env.fog_density = 0.0038 if is_rain else 0.0026
	elif is_rain:
		sky_mat.panorama = _get_hdri(4)
		sun_light.light_color = Color("d8e2ee")
		sun_light.light_energy = 0.88
		sun_light.rotation_degrees = Vector3(-55.0, -28.0, 0.0)
		env.ambient_light_energy = 0.92
		env.tonemap_exposure = 0.92
		env.fog_light_color = Color("5d6876")
		env.fog_density = 0.0042
	elif b == Drive.BIOME_METRO:
		sky_mat.panorama = _get_hdri(1)
		sun_light.light_color = Color("fff3de")
		sun_light.light_energy = 1.92
		sun_light.rotation_degrees = Vector3(-46.0, -34.0, 0.0)
		env.ambient_light_energy = 0.76
		env.tonemap_exposure = 0.84
		env.fog_light_color = Color("b2c6d9")
		env.fog_density = 0.0016
	elif b == Drive.BIOME_CANYON:
		sky_mat.panorama = _get_hdri(3)
		sun_light.light_color = Color("ffc48c")
		sun_light.light_energy = 1.48
		sun_light.rotation_degrees = Vector3(-24.0, 48.0, 0.0)
		env.ambient_light_energy = 0.72
		env.tonemap_exposure = 0.80
		env.fog_light_color = Color("c28e72")
		env.fog_density = 0.0019
	else: # BIOME_COAST / Golden Sunset
		sky_mat.panorama = _get_hdri(0)
		sun_light.light_color = Color("ffc994")
		sun_light.light_energy = 1.72
		sun_light.rotation_degrees = Vector3(-22.0, -52.0, 0.0)
		env.ambient_light_energy = 0.76
		env.tonemap_exposure = 0.85
		env.fog_light_color = Color("c49782")
		env.fog_density = 0.0018

	for fm in _facade_em_mats:
		if is_instance_valid(fm):
			fm.emission_energy_multiplier = 1.85 if _night_amt > 0.35 else (0.35 if is_rain else 0.0)
	for sgm in _shop_glass_mats:
		if is_instance_valid(sgm):
			sgm.emission_energy_multiplier = 0.16 if _night_amt > 0.35 else (0.08 if is_rain else 0.0)
	for lm in _lamp_lens_mats:
		if is_instance_valid(lm):
			lm.emission_energy_multiplier = 4.6 if _night_amt > 0.25 else (2.4 if is_rain else 0.4)

func apply_biome(biome_id: int) -> void:
	if biome_id == current_biome:
		return
	current_biome = biome_id
	var cfg: Dictionary = Drive.BIOMES[clampi(biome_id, 0, Drive.BIOMES.size() - 1)]
	_night_amt = float(cfg.night_amt)
	road_mat.set_shader_parameter("wetness", float(cfg.wetness))
	road_mat.set_shader_parameter("night_amt", _night_amt)
	road_mat.set_shader_parameter("canyon_amt", 1.0 if biome_id == Drive.BIOME_CANYON else 0.0)
	_sync_sky_and_lights()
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
	var is_canyon := current_biome == Drive.BIOME_CANYON
	var hr := RandomNumberGenerator.new()
	hr.seed = 909 + current_biome * 41
	var count := 40
	var g := Geo.new()
	for i in count:
		var ang := float(i) * TAU / float(count) + hr.randf_range(-0.04, 0.04)
		var dist := hr.randf_range(245.0, 325.0)
		var bw := hr.randf_range(22.0, 44.0)
		var bd := hr.randf_range(18.0, 32.0)
		var bh := hr.randf_range(48.0, 118.0) if not is_canyon else hr.randf_range(38.0, 86.0)
		var p := Vector3(cos(ang) * dist, -0.5, sin(ang) * dist)
		if is_canyon:
			g.pole(p, p + Vector3.UP * bh, bw * 0.65, Color.WHITE, bw * 0.36, 7, false)
		else:
			g.box(p + Vector3.UP * bh * 0.5, Vector3(bw, bh, bd), Color.WHITE, false)
			if i % 3 == 0:
				g.box(p + Vector3.UP * (bh + 7.0), Vector3(bw * 0.55, 14.0, bd * 0.55), Color.WHITE, false)
	var mi := Geo.instance(horizon_ring, g.mesh(canyon_hor_mat if is_canyon else horizon_mat))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 90.0

func _tile_hash(gx: int, gz: int, s: int) -> int:
	return absi((gx * 73856093) ^ (gz * 19349663) ^ (s * 83492791))

func _place_glb(parent: Node3D, key: String, pos: Vector3, yaw_rad: float, sc: float, is_tree: bool, is_lamp: bool, is_bldg: bool) -> void:
	var ps := _load_city_glb(key)
	if ps == null:
		return
	var n := ps.instantiate() as Node3D
	n.position = pos
	n.rotation.y = yaw_rad
	if absf(sc - 1.0) > 0.005:
		n.scale = Vector3.ONE * sc
	_patch_city_materials(n, is_tree, is_lamp, is_bldg)
	parent.add_child(n)

func _build_tile(cell: Vector2i) -> Dictionary:
	var root := Node3D.new()
	root.position = Vector3(float(cell.x) * GRID, 0.0, float(cell.y) * GRID)
	var is_canyon := current_biome == Drive.BIOME_CANYON

	# 1. Full 140x140m PBR scanned asphalt + sidewalk ground mesh
	var rmi := MeshInstance3D.new()
	rmi.mesh = _road_cross_mesh
	rmi.material_override = road_mat
	rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(rmi)

	# 2. Raised concrete center split medians (exact match to DrWorld.centersplit ±70, hx=0.22!)
	#    Batched into 1 single draw call with cast_shadow OFF (tiny 0.28m strip barely projects shadow).
	var med_g := Geo.new()
	for s_dir in [-1.0, 1.0]:
		var sd_f: float = float(s_dir)
		var z_mid: float = sd_f * (10.2 + HALF) * 0.5
		med_g.box(Vector3(0.0, 0.14, z_mid), Vector3(0.44, 0.28, HALF - 10.2), Color.WHITE, false)
		med_g.box(Vector3(z_mid, 0.14, 0.0), Vector3(HALF - 10.2, 0.28, 0.44), Color.WHITE, false)
	var med_mi := Geo.instance(root, med_g.mesh(median_mat))
	med_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 3. Four 60x60m corner urban blocks: BATCH ALL 80 kerbs into 2 draw calls (red/white) instead of 80!
	var kerb_r_g := Geo.new()
	var kerb_w_g := Geo.new()
	var bldg_keys := ["bldg_tower_glass", "bldg_tower_stone", "bldg_brick_mod", "bldg_steel_grid", "bldg_warm_stone"]
	var corner_idx := 0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var hval := _tile_hash(cell.x, cell.y, corner_idx + 3)
			for ki in 10:
				var kg := kerb_r_g if (ki % 2 == 0) else kerb_w_g
				var pos_t := ROAD_H + 0.5 + 6.0 * (float(ki) + 0.5)
				kg.box(Vector3(sx * (ROAD_H + 0.23), 0.11, sz * pos_t), Vector3(0.46, 0.22, 6.0), Color.WHITE, false)
				kg.box(Vector3(sx * pos_t, 0.11, sz * (ROAD_H + 0.23)), Vector3(6.0, 0.22, 0.46), Color.WHITE, false)

			# Pair of varied AAA modular buildings per corner block
			for sub_b in 2:
				var bv := hval + sub_b * 131
				var bx: float = sx * (ROAD_H + (19.5 if sub_b == 0 else 44.5))
				var bz: float = sz * (ROAD_H + (19.5 if sub_b == 0 else 21.5))
				if sub_b == 1 and bv % 2 == 0:
					bx = sx * (ROAD_H + 21.5)
					bz = sz * (ROAD_H + 44.5)
				var bkey: String = "bldg_canyon_mesa" if (is_canyon and bv % 3 != 0) else bldg_keys[bv % bldg_keys.size()]
				var sc_b := 0.90 + float(bv % 32) * 0.01
				var rot_b := float((bv >> 3) % 4) * PI * 0.5
				_place_glb(root, bkey, Vector3(bx, 0.16, bz), rot_b, sc_b, false, false, true)

			# Real branching botanical oak trees along avenues
			var tkey_c := "tree_urban_a" if (hval % 2 == 0) else "tree_urban_b"
			_place_glb(root, tkey_c, Vector3(sx * (ROAD_H + 3.6), 0.16, sz * (ROAD_H + 3.6)), float(hval % 6) * 1.05, 0.96 + float(hval % 4) * 0.06, true, false, false)
			for mt in [Vector2(sx * (ROAD_H + 3.6), sz * 39.0), Vector2(sx * 39.0, sz * (ROAD_H + 3.6))]:
				var tkey_m := "tree_urban_b" if ((hval + int(mt.x)) % 2 == 0) else "tree_urban_a"
				_place_glb(root, tkey_m, Vector3(mt.x, 0.16, mt.y), float(hval % 7) * 0.9, 0.88 + float((hval >> 2) % 4) * 0.05, true, false, false)

			# Curved architectural LED streetlamps arching over the road
			var lamp_ds := [32.0] if _mobile_fast else [26.0, 52.0]
			for lamp_d in lamp_ds:
				var ld_f: float = float(lamp_d)
				var lx: float = float(sx) * (ROAD_H + 1.25)
				var lz: float = float(sz) * ld_f
				# Blender streetlamp arm extends +X -> yaw 0 arches +X, yaw PI arches -X
				_place_glb(root, "streetlamp", Vector3(lx, 0.16, lz), PI if float(sx) > 0.0 else 0.0, 1.0, false, true, false)
				var ex: float = float(sx) * ld_f
				var ez: float = float(sz) * (ROAD_H + 1.25)
				_place_glb(root, "streetlamp", Vector3(ex, 0.16, ez), (PI * 0.5) if float(sz) > 0.0 else (-PI * 0.5), 1.0, false, true, false)

			# Poly Haven CC0 scanned street props (skip extra benches/hydrants on mobile fast mode for draw budget!)
			if not is_canyon:
				_place_glb(root, "prop_hydrant", Vector3(sx * (ROAD_H + 1.8), 0.16, sz * 15.5), 0.0, 1.0, false, false, false)
				if not _mobile_fast or corner_idx % 2 == 0:
					_place_glb(root, "prop_trashcan", Vector3(sx * (ROAD_H + 2.2), 0.16, sz * 29.0), float(hval % 4) * 1.57, 1.0, false, false, false)
				if not _mobile_fast:
					_place_glb(root, "prop_bench", Vector3(sx * (ROAD_H + 5.2), 0.16, sz * 33.0), (PI * 0.5) if sx < 0 else (-PI * 0.5), 1.0, false, false, false)
			corner_idx += 1

	var kr_mi := Geo.instance(root, kerb_r_g.mesh(kerb_r_mat))
	kr_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var kw_mi := Geo.instance(root, kerb_w_g.mesh(kerb_w_mat))
	kw_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 4. Cantilevered steel traffic-signal gantries at ±10.8m
	var g := Geo.new()
	g.pole(Vector3(11.4, 0.16, -10.8), Vector3(11.4, 6.7, -10.8), 0.18, Color.WHITE, 0.14, 8)
	g.pole(Vector3(11.4, 6.5, -10.8), Vector3(-7.6, 6.5, -10.8), 0.12, Color.WHITE, 0.10, 8)
	for hx in [-3.2, 3.2]:
		g.box(Vector3(hx, 6.1, -10.8), Vector3(0.80, 1.96, 0.44), Color.WHITE, false)
		g.box(Vector3(hx, 6.1, -10.8), Vector3(1.04, 2.16, 0.08), Color.WHITE, false)
	g.pole(Vector3(-10.8, 0.16, 11.4), Vector3(-10.8, 6.7, 11.4), 0.18, Color.WHITE, 0.14, 8)
	g.pole(Vector3(-10.8, 6.5, 11.4), Vector3(-10.8, 6.5, -7.6), 0.12, Color.WHITE, 0.10, 8)
	for hz in [-3.2, 3.2]:
		g.box(Vector3(-10.8, 6.1, hz), Vector3(0.44, 1.96, 0.80), Color.WHITE, false)
		g.box(Vector3(-10.8, 6.1, hz), Vector3(0.08, 2.16, 1.04), Color.WHITE, false)
	var gmi := Geo.instance(root, g.mesh(dark_steel_mat))
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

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
	while bar_nodes.size() < csim.barricades.size():
		var holder := Node3D.new()
		# Place 5 scanned Poly Haven CC0 concrete jersey roadblocks across the 19m road!
		for off in [-7.6, -3.8, 0.0, 3.8, 7.6]:
			_place_glb(holder, "prop_barrier", Vector3(off, 0.0, 0.0), 0.0, 1.35, false, false, false)
			var amber_m := StandardMaterial3D.new()
			amber_m.albedo_color = Color("ffb703")
			amber_m.emission_enabled = true
			amber_m.emission = Color("ff9e00")
			amber_m.emission_energy_multiplier = 3.6
			var bm := BoxMesh.new(); bm.size = Vector3(0.24, 0.24, 0.24)
			var ami := MeshInstance3D.new()
			ami.mesh = bm; ami.position = Vector3(off, 1.36, 0.0); ami.material_override = amber_m
			holder.add_child(ami)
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
	if absf(rain_amt - _rain_amt) > 0.04:
		_rain_amt = rain_amt
		_sync_sky_and_lights()
	var fwd := Vector2(sin(yaw_vis), -cos(yaw_vis))
	road_mat.set_shader_parameter("rain_amt", rain_amt)
	road_mat.set_shader_parameter("player_x", wx_vis)
	road_mat.set_shader_parameter("player_z", wz_vis)
	road_mat.set_shader_parameter("player_fwd_x", fwd.x)
	road_mat.set_shader_parameter("player_fwd_z", fwd.y)
	road_mat.set_shader_parameter("headlights_on", 1.0 if csim.headlights else 0.0)
	road_mat.set_shader_parameter("player_braking", 1.0 if csim.braking else 0.0)
	road_mat.set_shader_parameter("time_sec", time_sec)

	player_lamp_pool.position = Vector3(wx_vis, 7.8, wz_vis)
	player_lamp_pool.light_energy = 1.8 if _night_amt > 0.3 else (0.6 if rain_amt > 0.4 else 0.0)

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
			var tile_dist := Vector2(float(k.x) * GRID - wx_vis, float(k.y) * GRID - wz_vis).length()
			var show_bulbs := tile_dist < (155.0 if _mobile_fast else 290.0)
			for linfo in tiles[k].lights:
				var bulbs: Array = linfo.bulbs
				if not show_bulbs:
					if linfo.state != -2:
						linfo.state = -2
						for b_mi in bulbs:
							(b_mi as MeshInstance3D).visible = false
					continue
				var st := csim.light_state_for_axis(k, bool(linfo.ew))
				if int(linfo.state) == st:
					continue
				var was_hidden := (int(linfo.state) == -2)
				linfo.state = st
				if was_hidden:
					for b_mi in bulbs:
						(b_mi as MeshInstance3D).visible = true
				(bulbs[0] as MeshInstance3D).material_override = _bulb_mats[0][1 if st == 2 else 0]
				(bulbs[1] as MeshInstance3D).material_override = _bulb_mats[1][1 if st == 1 else 0]
				(bulbs[2] as MeshInstance3D).material_override = _bulb_mats[2][1 if st == 0 else 0]

	_sync_barricades(csim)

	var nj := csim.next_junction()
	if csim.mode != CitySim.M_FREE_CITY and not csim.parking_active and nj.has("pos"):
		var np: Vector2 = nj["pos"]
		var rel_i: int = int(nj.get("rel", 0))
		turn_arrow.visible = true
		turn_arrow.position = Vector3(np.x, 4.65 + sin(time_sec * 4.5) * 0.16, np.y)
		turn_arrow.rotation = Vector3(0.0, -float(csim.cur_dir) * PI * 0.5, 0.0)
		if rel_i == 1: turn_head.rotation.z = -PI * 0.5
		elif rel_i == 3: turn_head.rotation.z = PI * 0.5
		elif rel_i == 2: turn_head.rotation.z = PI
		else: turn_head.rotation.z = 0.0
		turn_mat.albedo_color = Color("4ade80") if int(nj["state"]) == 0 else Color("fbbf24")
	else:
		turn_arrow.visible = false

	if csim.checkpoint_active:
		checkpoint_gate.visible = true
		checkpoint_gate.position = Vector3(csim.checkpoint_pos.x, 0.0, csim.checkpoint_pos.y)
		checkpoint_gate.rotation.y = 0.0 if csim.checkpoint_horiz else PI * 0.5
	else:
		checkpoint_gate.visible = false

	if csim.parking_active:
		park_decal.visible = true
		park_decal.position = Vector3(csim.park_pos.x, 0.04, csim.park_pos.y)
		park_decal.rotation.y = -csim.park_yaw
		park_mat.albedo_color = Color("4ade80ee") if csim.in_parking_lot else Color("facc15dd")
	else:
		park_decal.visible = false

	driver_fig.visible = csim.driver_active
	if driver_fig.visible:
		driver_fig.position = Vector3(csim.driver_pos.x, absf(sin(time_sec * 4.0)) * 0.14, csim.driver_pos.y)
	professor_fig.visible = csim.professor_active
	if professor_fig.visible:
		professor_fig.position = Vector3(csim.professor_pos.x, absf(sin(time_sec * 3.5)) * 0.12, csim.professor_pos.y)
		professor_fig.rotation.y = PI * 0.5 if csim.professor_horiz else 0.0
