extends Node3D

# Pooled particles, rain streaks, tire water spray & ground skidmarks (Adreno 615 GLES3 friendly).
const MAX_PARTICLES := 52
const MAX_SKIDS := 60
const MAX_RAIN := 54

var soft_tex: ImageTexture
var quad_mesh: QuadMesh
var skid_mesh: PlaneMesh
var rain_mesh: BoxMesh
var rain_mat: StandardMaterial3D

var particles := []
var skids := []
var drops := []
var skid_cursor := 0
var skid_timer := 0.0
var smoke_timer := 0.0

func _ready() -> void:
	var sz := 48
	var img := Image.create_empty(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz - 1) * 0.5
	for y in sz:
		for x in sz:
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var a := clampf(1.0 - sqrt(dx * dx + dy * dy), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
	soft_tex = ImageTexture.create_from_image(img)

	quad_mesh = QuadMesh.new()
	quad_mesh.size = Vector2.ONE
	skid_mesh = PlaneMesh.new()
	skid_mesh.size = Vector2(0.28, 1.35)
	rain_mesh = BoxMesh.new()
	rain_mesh.size = Vector3(0.025, 1.15, 0.025)

	rain_mat = StandardMaterial3D.new()
	rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_mat.albedo_color = Color(0.78, 0.88, 1.0, 0.42)
	rain_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	for i in MAX_PARTICLES:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_texture = soft_tex
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var inst := MeshInstance3D.new()
		inst.mesh = quad_mesh
		inst.material_override = m
		inst.visible = false
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		particles.append({"node": inst, "mat": m, "vel": Vector3.ZERO, "life": 0.0, "max_life": 1.0, "s0": 0.3, "s1": 1.0, "col": Color.WHITE, "grav": 0.0})

	for i in MAX_SKIDS:
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.albedo_color = Color(0.05, 0.05, 0.07, 0.0)
		sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var sinst := MeshInstance3D.new()
		sinst.mesh = skid_mesh
		sinst.material_override = sm
		sinst.visible = false
		sinst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sinst)
		skids.append({"node": sinst, "mat": sm, "life": 0.0})

	for i in MAX_RAIN:
		var dnode := MeshInstance3D.new()
		dnode.mesh = rain_mesh
		dnode.material_override = rain_mat
		dnode.visible = false
		dnode.rotation.x = 0.24
		dnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(dnode)
		drops.append({"node": dnode, "off": Vector3(randf_range(-13.0, 13.0), randf_range(0.0, 15.0), randf_range(-26.0, 4.0)), "spd": randf_range(21.0, 29.0)})

func reset() -> void:
	for p in particles:
		p.life = 0.0
		p.node.visible = false
	for s in skids:
		s.life = 0.0
		s.node.visible = false
	for d in drops:
		d.node.visible = false

func _spawn(pos: Vector3, vel: Vector3, col: Color, life: float, s0: float, s1: float, grav := 0.0) -> void:
	for p in particles:
		if float(p.life) <= 0.0:
			p.life = life
			p.max_life = life
			p.vel = vel
			p.s0 = s0
			p.s1 = s1
			p.col = col
			p.grav = grav
			var node: MeshInstance3D = p.node
			node.position = pos
			node.scale = Vector3.ONE * s0
			node.visible = true
			p.mat.albedo_color = col
			return

func burst_sparks(pos: Vector3, strength := 1.0) -> void:
	var n := int(clampf(8.0 + strength * 12.0, 6.0, 20.0))
	for i in n:
		var v := Vector3(randf_range(-5.8, 5.8), randf_range(2.2, 7.2), randf_range(-4.0, 5.8)) * (0.6 + strength * 0.6)
		var c := Color(1.0, randf_range(0.55, 0.92), 0.18, 1.0)
		_spawn(pos + Vector3(randf_range(-0.5, 0.5), randf_range(0.2, 0.6), randf_range(-0.4, 0.4)), v, c, randf_range(0.28, 0.58), 0.36, 0.06, -12.0)
	for i in 5:
		var v := Vector3(randf_range(-1.5, 1.5), randf_range(1.0, 2.6), randf_range(-1.0, 1.5))
		_spawn(pos + Vector3(randf_range(-0.6, 0.6), 0.5, randf_range(-0.3, 0.3)), v, Color(0.75, 0.75, 0.78, 0.45), randf_range(0.55, 0.95), 0.68, 2.0, 0.4)

func emit_driving(car_pos: Vector3, yaw: float, speed: float, slip: float, braking: bool, nitro: bool, body_hp: int, rain_amt: float, dt: float) -> void:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	smoke_timer += dt
	skid_timer += dt

	# Tire drift / brake smoke + skidmarks
	if absf(speed) > 4.5 and (absf(slip) > 0.28 or (braking and absf(speed) > 10.0)):
		if smoke_timer > 0.055:
			smoke_timer = 0.0
			for side in [-1.0, 1.0]:
				var wp: Vector3 = car_pos - fwd * 1.42 + right * (float(side) * 0.85) + Vector3.UP * 0.18
				_spawn(wp, Vector3(randf_range(-0.4, 0.4), randf_range(0.45, 1.05), randf_range(-0.4, 0.4)), Color(0.86, 0.86, 0.88, 0.36), 0.55, 0.42, 1.45, 0.5)
		if skid_timer > 0.045:
			skid_timer = 0.0
			for side in [-1.0, 1.0]:
				var sp: Vector3 = car_pos - fwd * 1.38 + right * (float(side) * 0.84) + Vector3.UP * 0.028
				var sk: Dictionary = skids[skid_cursor % MAX_SKIDS]
				skid_cursor += 1
				sk.life = 3.4
				sk.node.position = sp
				sk.node.rotation.y = -yaw
				sk.node.visible = true
				sk.mat.albedo_color = Color(0.06, 0.06, 0.08, 0.42)

	# Rain tire water spray rooster-tails!
	if rain_amt > 0.15 and absf(speed) > 11.0 and smoke_timer > 0.05:
		smoke_timer = 0.0
		for side in [-1.0, 1.0]:
			var rp: Vector3 = car_pos - fwd * 1.55 + right * (float(side) * 0.88) + Vector3.UP * 0.24
			_spawn(rp, -fwd * (speed * 0.18) + Vector3(float(side) * 0.6, randf_range(0.8, 1.8), 0.0), Color(0.82, 0.88, 0.96, 0.30 * rain_amt), 0.38, 0.38, 1.25, -1.5)

	# Nitro exhaust flames
	if nitro and smoke_timer > 0.022:
		smoke_timer = 0.0
		for side in [-1.0, 1.0]:
			var ep: Vector3 = car_pos - fwd * 2.38 + right * (float(side) * 0.64) + Vector3.UP * 0.32
			_spawn(ep, -fwd * 6.2 + Vector3(randf_range(-0.2, 0.2), randf_range(-0.1, 0.2), 0.0), Color(0.76, 1.0, 0.28, 0.92), 0.18, 0.44, 0.12, 0.0)

	# Hood smoke when body damaged
	if body_hp < 55 and randf() < dt * 7.5:
		var hp := car_pos + fwd * 1.5 + Vector3(randf_range(-0.28, 0.28), 1.02, 0.0)
		var darkness := clampf(float(body_hp) / 55.0, 0.18, 0.62)
		_spawn(hp, Vector3(randf_range(-0.5, 0.5), randf_range(1.6, 2.8), 0.0) + fwd * (speed * 0.18), Color(darkness, darkness, darkness + 0.03, 0.46), 0.72, 0.38, 1.55, 0.9)

	# Update 3D rain streaks around camera / player!
	var show_rain := rain_amt > 0.1
	for d in drops:
		var dn: MeshInstance3D = d.node
		dn.visible = show_rain
		if not show_rain:
			continue
		var off: Vector3 = d.off
		off.y -= float(d.spd) * dt
		off.z += (speed * 0.45 + 3.0) * dt
		if off.y < 0.0:
			off.y = 14.5
		if off.z > 5.0:
			off.z = randf_range(-26.0, -14.0)
		d.off = off
		dn.position = car_pos + off

func step(dt: float) -> void:
	for p in particles:
		var life: float = float(p.life)
		if life <= 0.0:
			continue
		life -= dt
		p.life = life
		var node: MeshInstance3D = p.node
		if life <= 0.0:
			node.visible = false
			continue
		var frac := 1.0 - life / float(p.max_life)
		var vel: Vector3 = p.vel
		vel.y += float(p.grav) * dt
		p.vel = vel
		node.position += vel * dt
		node.scale = Vector3.ONE * lerpf(float(p.s0), float(p.s1), frac)
		var col: Color = p.col
		col.a *= (1.0 - frac)
		p.mat.albedo_color = col

	for sk in skids:
		var sl: float = float(sk.life)
		if sl <= 0.0:
			continue
		sl -= dt
		sk.life = sl
		if sl <= 0.0:
			sk.node.visible = false
		else:
			sk.mat.albedo_color = Color(0.06, 0.06, 0.08, 0.42 * clampf(sl / 3.4, 0.0, 1.0))
