extends Node3D

# Pooled particles, slim velocity-reactive rain streaks, tire water spray, ambient motes & skidmarks.
const SkidTex = preload("res://assets/skid_mark.png")
const MAX_PARTICLES := 64
const MAX_SKIDS := 60
const MAX_RAIN := 64
const MAX_MOTES := 20

var soft_tex: ImageTexture
var quad_mesh: QuadMesh
var skid_mesh: PlaneMesh
var rain_mesh: BoxMesh
var mote_mesh: QuadMesh
var rain_mat: StandardMaterial3D

var particles := []
var skids := []
var drops := []
var motes := []
var skid_cursor := 0
# Independent emit timers so Nitro NEVER starves drift smoke, skidmarks, or rain spray!
var smoke_timer := 0.0
var skid_timer := 0.0
var spray_timer := 0.0
var nitro_timer := 0.0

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
	skid_mesh.size = Vector2(0.32, 1.55)
	# Fine delicate slanted rain streaks (no thick pale sticks!)
	rain_mesh = BoxMesh.new()
	rain_mesh.size = Vector3(0.0085, 1.25, 0.0085)
	mote_mesh = QuadMesh.new()
	mote_mesh.size = Vector2(0.22, 0.22)

	rain_mat = StandardMaterial3D.new()
	rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_mat.albedo_color = Color(0.82, 0.90, 1.0, 0.26)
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
		sm.albedo_texture = SkidTex
		sm.albedo_color = Color(0.04, 0.04, 0.06, 0.0)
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
		dnode.rotation.x = 0.28
		dnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(dnode)
		drops.append({"node": dnode, "off": Vector3(randf_range(-13.0, 13.0), randf_range(0.0, 15.0), randf_range(-26.0, 4.0)), "spd": randf_range(24.0, 34.0)})

	for i in MAX_MOTES:
		var mm := StandardMaterial3D.new()
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mm.albedo_texture = soft_tex
		mm.albedo_color = Color(1.0, 0.88, 0.62, 0.26)
		mm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var mn := MeshInstance3D.new()
		mn.mesh = mote_mesh
		mn.material_override = mm
		mn.visible = false
		mn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mn)
		motes.append({"node": mn, "mat": mm, "off": Vector3(randf_range(-11.0, 11.0), randf_range(0.6, 5.2), randf_range(-28.0, 4.0)), "phase": randf() * TAU})

func reset() -> void:
	for p in particles:
		p.life = 0.0
		p.node.visible = false
	for s in skids:
		s.life = 0.0
		s.node.visible = false
	for d in drops:
		d.node.visible = false
	for mt in motes:
		mt.node.visible = false
	smoke_timer = 0.0
	skid_timer = 0.0
	spray_timer = 0.0
	nitro_timer = 0.0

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
	var n := int(clampf(10.0 + strength * 14.0, 8.0, 22.0))
	for i in n:
		var v := Vector3(randf_range(-6.2, 6.2), randf_range(2.5, 7.8), randf_range(-4.5, 6.2)) * (0.6 + strength * 0.6)
		var c := Color(1.0, randf_range(0.50, 0.94), 0.16, 1.0)
		_spawn(pos + Vector3(randf_range(-0.5, 0.5), randf_range(0.2, 0.6), randf_range(-0.4, 0.4)), v, c, randf_range(0.28, 0.58), 0.40, 0.06, -13.0)
	for i in 5:
		var v := Vector3(randf_range(-1.5, 1.5), randf_range(1.0, 2.6), randf_range(-1.0, 1.5))
		_spawn(pos + Vector3(randf_range(-0.6, 0.6), 0.5, randf_range(-0.3, 0.3)), v, Color(0.75, 0.75, 0.78, 0.45), randf_range(0.55, 0.95), 0.72, 2.2, 0.4)

func emit_driving(car_pos: Vector3, yaw: float, speed: float, slip: float, braking: bool, nitro: bool, body_hp: int, rain_amt: float, dt: float, biome_id := 0) -> void:
	# Match Godot player.rotation.y = -yaw (nose -Z rotates to +sin(yaw), -cos(yaw))
	var fwd := Vector3(sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, sin(yaw))
	smoke_timer += dt
	skid_timer += dt
	spray_timer += dt
	nitro_timer += dt
	var skid_hit := absf(speed) > 4.5 and (absf(slip) > 0.28 or (braking and absf(speed) > 10.0))

	if skid_hit:
		if smoke_timer > 0.055:
			smoke_timer = 0.0
			for side in [-1.0, 1.0]:
				var wp: Vector3 = car_pos - fwd * 1.42 + right * (float(side) * 0.85) + Vector3.UP * 0.18
				_spawn(wp, Vector3(randf_range(-0.4, 0.4), randf_range(0.45, 1.05), randf_range(-0.4, 0.4)), Color(0.86, 0.86, 0.88, 0.38), 0.58, 0.44, 1.55, 0.5)
		if skid_timer > 0.045:
			skid_timer = 0.0
			for side in [-1.0, 1.0]:
				var sp: Vector3 = car_pos - fwd * 1.38 + right * (float(side) * 0.84) + Vector3.UP * 0.028
				var sk: Dictionary = skids[skid_cursor % MAX_SKIDS]
				skid_cursor += 1
				sk.life = 3.6
				sk.node.position = sp
				sk.node.rotation.y = -yaw
				sk.node.visible = true
				sk.mat.albedo_color = Color(0.05, 0.05, 0.07, 0.46)

	if rain_amt > 0.15 and absf(speed) > 10.5 and spray_timer > 0.048:
		spray_timer = 0.0
		for side in [-1.0, 1.0]:
			var rp: Vector3 = car_pos - fwd * 1.55 + right * (float(side) * 0.88) + Vector3.UP * 0.24
			_spawn(rp, -fwd * (speed * 0.18) + Vector3(float(side) * 0.65, randf_range(0.8, 1.9), 0.0), Color(0.84, 0.90, 0.98, 0.34 * rain_amt), 0.40, 0.42, 1.35, -1.6)

	# Dual-tone Nitro afterburner (hot cyan-white inner core + volt-lime flame trail!)
	if nitro and nitro_timer > 0.022:
		nitro_timer = 0.0
		for side in [-1.0, 1.0]:
			var ep: Vector3 = car_pos - fwd * 2.38 + right * (float(side) * 0.64) + Vector3.UP * 0.32
			_spawn(ep, -fwd * 6.6 + Vector3(randf_range(-0.15, 0.15), randf_range(-0.08, 0.18), 0.0), Color(0.42, 0.92, 1.0, 0.96), 0.14, 0.36, 0.10, 0.0)
			_spawn(ep - fwd * 0.22, -fwd * 7.8 + Vector3(randf_range(-0.2, 0.2), randf_range(-0.1, 0.2), 0.0), Color(0.76, 1.0, 0.28, 0.88), 0.22, 0.52, 0.14, 0.0)

	if body_hp < 55 and randf() < dt * 7.5:
		var hp := car_pos + fwd * 1.5 + Vector3(randf_range(-0.28, 0.28), 1.02, 0.0)
		var darkness := clampf(float(body_hp) / 55.0, 0.18, 0.62)
		_spawn(hp, Vector3(randf_range(-0.5, 0.5), randf_range(1.6, 2.8), 0.0) + fwd * (speed * 0.18), Color(darkness, darkness, darkness + 0.03, 0.48), 0.74, 0.40, 1.65, 0.9)

	# Velocity-reactive slanted 3D rain streaks
	var show_rain := rain_amt > 0.1
	var tilt := clampf(0.24 + absf(speed) * 0.016, 0.24, 0.92)
	for d in drops:
		var dn: MeshInstance3D = d.node
		dn.visible = show_rain
		if not show_rain:
			continue
		var off: Vector3 = d.off
		off.y -= float(d.spd) * dt
		off.z += (speed * 0.50 + 3.2) * dt
		if off.y < 0.0:
			off.y = 14.5
		if off.z > 5.0:
			off.z = randf_range(-26.0, -14.0)
		d.off = off
		dn.position = car_pos + off
		dn.rotation.x = tilt

	# Subtle atmospheric sunlit dust / night bokeh motes!
	var m_col := Color(1.0, 0.82, 0.52, 0.22)
	if biome_id == 2:
		m_col = Color(0.28, 0.86, 1.0, 0.22)
	elif biome_id == 1:
		m_col = Color(0.95, 0.97, 1.0, 0.14)
	elif biome_id == 3:
		m_col = Color(1.0, 0.62, 0.34, 0.26)
	var show_motes := rain_amt < 0.45
	for mt in motes:
		var mn: MeshInstance3D = mt.node
		mn.visible = show_motes
		if not show_motes:
			continue
		var off: Vector3 = mt.off
		var ph: float = float(mt.phase) + dt * 1.4
		mt.phase = ph
		off.z += maxf(1.8, speed * 0.35) * dt
		off.x += sin(ph) * 0.35 * dt
		if off.z > 5.0:
			off.z = randf_range(-30.0, -18.0)
			off.x = randf_range(-11.0, 11.0)
		mt.off = off
		mn.position = car_pos + off
		mt.mat.albedo_color = Color(m_col.r, m_col.g, m_col.b, m_col.a * (0.65 + 0.35 * sin(ph * 2.0)))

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
			sk.mat.albedo_color = Color(0.05, 0.05, 0.07, 0.46 * clampf(sl / 3.6, 0.0, 1.0))
