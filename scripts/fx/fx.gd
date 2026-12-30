class_name Fx
extends Node3D
## Pooled visual effects: bot explosions, impact sparks, shockwave rings,
## score orbs that fly into the blaster, confetti, fireworks and floating
## score text. Everything is pooled, so nothing is allocated mid-game.

static var instance: Fx

const EXPLOSIONS := 8
const SPARKS := 8
const POPUPS := 12
const RINGS := 14
const ORBS := 18
const CONFETTI := 3
const FIREWORKS := 5
const ORB_SIZE := 0.13
const ORB_STAGGER := 0.045 ## Seconds between orbs leaving a bot.

class Burst:
	var root: Node3D
	var debris: CPUParticles3D
	var sparks: CPUParticles3D
	var flash: MeshInstance3D
	var light: OmniLight3D
	var age := 99.0
	var size := 1.0
	var color := Color.WHITE

class TextPopup:
	var label: Label3D
	var age := 99.0
	var life := 1.0
	var start := Vector3.ZERO
	var rise := 0.6
	var size := 1.0
	var color := Color.WHITE

class Ring:
	var mesh: MeshInstance3D
	var orient := Basis.IDENTITY
	var gain := 1.0
	var age := 99.0
	var life := 0.4
	var delay := 0.0
	var from := 0.2
	var to := 1.5
	var color := Color.WHITE

class Orb:
	var root: Node3D
	var glow: MeshInstance3D
	var trail: Trail3D
	var active := false
	var delay := 0.0
	var age := 0.0
	var life := 0.45
	var from := Vector3.ZERO
	var ctrl := Vector3.ZERO
	var target: Node3D
	var color := Color.WHITE
	var on_arrive := Callable()
	var index := 0

var _bursts: Array[Burst] = []
var _sparks: Array[Burst] = []
var _fireworks: Array[Burst] = []
var _popups: Array[TextPopup] = []
var _rings: Array[Ring] = []
var _orbs: Array[Orb] = []
var _confetti: Array[CPUParticles3D] = []
var _next_burst := 0
var _next_spark := 0
var _next_firework := 0
var _next_popup := 0
var _next_ring := 0
var _next_orb := 0
var _next_confetti := 0
var _use_lights := true
var _low_power := false
var _ring_mat: ShaderMaterial
var _ring_flat_mat: ShaderMaterial
var _rainbow: Gradient


func _init() -> void:
	instance = self


func _ready() -> void:
	_low_power = WorldBuilder.is_low_power()
	_use_lights = not _low_power
	var debris_mat := Mat.shader_material("res://shaders/debris.gdshader", {"energy": 2.2})
	var spark_mat := Mat.shader_material("res://shaders/debris.gdshader", {"energy": 6.0})
	var confetti_mat := Mat.shader_material("res://shaders/debris.gdshader", {"energy": 1.4})
	var firework_mat := Mat.shader_material("res://shaders/debris.gdshader", {"energy": 3.2})
	var glow_mat := Mat.shader_material("res://shaders/glow_sprite.gdshader", {"energy": 2.5, "sharpness": 3.5})
	var orb_mat := Mat.shader_material("res://shaders/glow_sprite.gdshader", {"energy": 3.0, "sharpness": 4.5, "star": 0.6})
	_ring_mat = Mat.shader_material("res://shaders/ring.gdshader")
	_ring_flat_mat = Mat.shader_material("res://shaders/ring.gdshader", {"billboard": false})
	var shard := Mat.box(Vector3(0.08, 0.08, 0.04))
	shard.material = debris_mat
	var streak := Mat.box(Vector3(0.012, 0.11, 0.012))
	streak.material = spark_mat
	var big_streak := Mat.box(Vector3(0.05, 0.42, 0.05))
	big_streak.material = firework_mat
	var flake := Mat.box(Vector3(0.03, 0.045, 0.003))
	flake.material = confetti_mat
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.7, 0.8))
	shrink.add_point(Vector2(1.0, 0.0))
	var quad := Mat.quad(Vector2(1.0, 1.0))

	for i in EXPLOSIONS:
		var b := Burst.new()
		b.root = Node3D.new()
		add_child(b.root)
		b.debris = _make_particles(shard, 22, 0.9, 2.5, 6.0, shrink)
		b.debris.gravity = Vector3(0.0, -7.0, 0.0)
		b.debris.angular_velocity_min = -720.0
		b.debris.angular_velocity_max = 720.0
		b.debris.particle_flag_rotate_y = true
		b.root.add_child(b.debris)
		b.sparks = _make_particles(streak, 28, 0.45, 4.0, 10.0, shrink)
		b.sparks.particle_flag_align_y = true
		b.sparks.damping_min = 4.0
		b.sparks.damping_max = 8.0
		b.sparks.gravity = Vector3(0.0, -3.0, 0.0)
		b.root.add_child(b.sparks)
		b.flash = Mat.add_mesh(b.root, quad, glow_mat)
		b.flash.visible = false
		if _use_lights:
			b.light = OmniLight3D.new()
			b.light.omni_range = 3.5
			b.light.light_energy = 0.0
			b.light.shadow_enabled = false
			b.root.add_child(b.light)
		_bursts.append(b)

	for i in SPARKS:
		var s := Burst.new()
		s.root = Node3D.new()
		add_child(s.root)
		s.sparks = _make_particles(streak, 12, 0.35, 2.0, 5.0, shrink)
		s.sparks.particle_flag_align_y = true
		s.sparks.damping_min = 4.0
		s.sparks.damping_max = 6.0
		s.sparks.gravity = Vector3(0.0, -4.0, 0.0)
		s.root.add_child(s.sparks)
		s.flash = Mat.add_mesh(s.root, quad, glow_mat)
		s.flash.visible = false
		_sparks.append(s)

	for i in FIREWORKS:
		var f := Burst.new()
		f.root = Node3D.new()
		add_child(f.root)
		f.sparks = _make_particles(big_streak, 36 if _low_power else 70, 1.5, 5.0, 12.0, shrink)
		f.sparks.particle_flag_align_y = true
		f.sparks.damping_min = 2.5
		f.sparks.damping_max = 4.0
		f.sparks.gravity = Vector3(0.0, -2.4, 0.0)
		f.root.add_child(f.sparks)
		f.flash = Mat.add_mesh(f.root, quad, glow_mat)
		f.flash.visible = false
		_fireworks.append(f)

	_rainbow = Gradient.new()
	_rainbow.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	_rainbow.offsets = PackedFloat32Array([0.0, 0.18, 0.36, 0.54, 0.72, 0.88])
	_rainbow.colors = PackedColorArray([Palette.CYAN, Palette.MAGENTA, Palette.GOLD, Palette.GREEN, Palette.PURPLE, Color.WHITE])
	for i in CONFETTI:
		var c := _make_particles(flake, 28 if _low_power else 60, 2.1, 3.0, 7.5, shrink)
		c.spread = 38.0
		c.gravity = Vector3(0.0, -3.4, 0.0)
		c.damping_min = 1.4
		c.damping_max = 2.6
		c.angular_velocity_min = -900.0
		c.angular_velocity_max = 900.0
		c.particle_flag_rotate_y = true
		c.randomness = 0.6
		add_child(c)
		_confetti.append(c)

	for i in RINGS:
		var r := Ring.new()
		r.mesh = Mat.add_mesh(self, quad, _ring_mat)
		r.mesh.visible = false
		_rings.append(r)

	# The trail fades from the orb's color at the head to nothing at the tail.
	var trail_fade := Gradient.new()
	trail_fade.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	trail_fade.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	var trail_taper := Curve.new()
	trail_taper.add_point(Vector2(0.0, 1.0))
	trail_taper.add_point(Vector2(1.0, 0.0))
	for i in ORBS:
		var o := Orb.new()
		o.root = Node3D.new()
		add_child(o.root)
		o.glow = Mat.add_mesh(o.root, quad, orb_mat)
		o.glow.visible = false
		o.trail = Trail3D.new()
		o.trail.width = 0.016
		o.trail.lifetime = 0.2
		o.trail.min_section_length = 0.05
		o.trail.material_mode = LineBase3D.MATERIAL_MODE_ADD
		o.trail.width_curve = trail_taper
		o.trail.color_gradient = trail_fade
		o.trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		o.trail.emitting = false
		o.root.add_child(o.trail)
		_orbs.append(o)

	for i in POPUPS:
		var p := TextPopup.new()
		p.label = GameFonts.make_label("", 120, GameFonts.title())
		p.label.pixel_size = 0.0022
		p.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		p.label.no_depth_test = true
		p.label.render_priority = 10
		p.label.outline_render_priority = 9
		p.label.outline_size = 28
		p.label.visible = false
		add_child(p.label)
		_popups.append(p)


func _make_particles(mesh: Mesh, amount: int, lifetime: float, v_min: float, v_max: float, scale_curve: Curve) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = amount
	p.lifetime = lifetime
	p.explosiveness = 1.0
	p.randomness = 0.3
	p.mesh = mesh
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.12
	p.direction = Vector3(0.0, 0.0, 1.0)
	p.spread = 180.0
	p.initial_velocity_min = v_min
	p.initial_velocity_max = v_max
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	p.scale_amount_curve = scale_curve
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Big colorful pop when a bot is destroyed. With [param dir] the shards
## spray that way (out of the hatch) instead of in every direction.
func explode(pos: Vector3, color: Color, size := 1.0, dir := Vector3.ZERO) -> void:
	var b := _bursts[_next_burst]
	_next_burst = (_next_burst + 1) % _bursts.size()
	b.root.global_position = pos
	b.age = 0.0
	b.size = size
	b.color = color
	b.debris.color = color
	b.debris.amount = int(22.0 * size)
	if dir.length_squared() > 0.0001:
		b.debris.direction = dir.normalized()
		b.debris.spread = 95.0
	else:
		b.debris.direction = Vector3(0.0, 0.0, 1.0)
		b.debris.spread = 180.0
	b.debris.restart()
	b.debris.emitting = true
	b.sparks.color = color.lerp(Color.WHITE, 0.6)
	b.sparks.restart()
	b.sparks.emitting = true
	b.flash.visible = true
	b.flash.set_instance_shader_parameter("tint", color)
	if b.light:
		b.light.light_color = color
	ring(pos, color, 2.7 * size, 0.4)
	ring(pos, color.lerp(Color.WHITE, 0.7), 1.3 * size, 0.2)


## Small spark burst where a beam hits a surface.
func spark(pos: Vector3, color: Color) -> void:
	var s := _sparks[_next_spark]
	_next_spark = (_next_spark + 1) % _sparks.size()
	s.root.global_position = pos
	s.age = 0.0
	s.size = 0.35
	s.color = color
	s.sparks.color = color.lerp(Color.WHITE, 0.5)
	s.sparks.restart()
	s.sparks.emitting = true
	s.flash.visible = true
	s.flash.set_instance_shader_parameter("tint", color)


## Expanding shockwave ring that grows to [param size] meters across.
## It faces the camera unless [param normal] is given (e.g. Vector3.UP for a
## ring spreading across the floor).
func ring(pos: Vector3, color: Color, size: float, life := 0.4, normal := Vector3.ZERO, delay := 0.0) -> void:
	var r := _rings[_next_ring]
	_next_ring = (_next_ring + 1) % _rings.size()
	r.age = 0.0
	r.life = maxf(life, 0.01)
	r.delay = delay
	r.from = size * 0.12
	r.to = size
	r.color = color
	if normal.length_squared() > 0.0001:
		var n := normal.normalized()
		r.orient = Basis.looking_at(-n, Vector3.FORWARD if absf(n.y) > 0.9 else Vector3.UP)
		r.mesh.material_override = _ring_flat_mat
		# Flat rings fill much more of the view (the floor ones pass right
		# under the player), so they are drawn dimmer.
		r.gain = 0.4
	else:
		r.orient = Basis.IDENTITY
		r.mesh.material_override = _ring_mat
		r.gain = 1.0
	r.mesh.global_position = pos
	r.mesh.visible = false


## Energy orbs that burst out of [param from] and home in on [param target]
## (a blaster's screen), each leaving a ribbon trail. [param on_arrive] is
## called with (color, index) as every orb lands.
func orbs(from: Vector3, target: Node3D, color: Color, count: int, on_arrive := Callable()) -> void:
	if target == null:
		return
	if _low_power:
		count = mini(count, 2)
	for i in count:
		var o := _orbs[_next_orb]
		_next_orb = (_next_orb + 1) % _orbs.size()
		o.active = true
		o.delay = 0.04 + ORB_STAGGER * float(i)
		o.age = 0.0
		o.life = randf_range(0.36, 0.5)
		o.from = from + _random_dir() * 0.12
		# Burst outward first, then curve home.
		var to_target := target.global_position - from
		o.ctrl = from + _random_dir() * randf_range(0.6, 1.3) + Vector3.UP * 0.35 + to_target * 0.3
		o.target = target
		o.color = color
		o.on_arrive = on_arrive
		o.index = i
		o.glow.visible = false
		o.trail.emitting = false


## A burst of tumbling paper bits. A transparent [param color] gives rainbow confetti.
func confetti(pos: Vector3, dir: Vector3, color := Color(0.0, 0.0, 0.0, 0.0), power := 1.0) -> void:
	var c := _confetti[_next_confetti]
	_next_confetti = (_next_confetti + 1) % _confetti.size()
	c.global_position = pos
	c.direction = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.UP
	c.initial_velocity_min = 3.0 * power
	c.initial_velocity_max = 7.5 * power
	if color.a <= 0.0:
		c.color_initial_ramp = _rainbow
	else:
		var ramp := Gradient.new()
		ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		ramp.offsets = PackedFloat32Array([0.0, 0.4, 0.65, 0.85])
		ramp.colors = PackedColorArray([color, color.lightened(0.45), Color.WHITE, Palette.GOLD])
		c.color_initial_ramp = ramp
	c.restart()
	c.emitting = true


## A firework shell bursting at [param pos] (meant for the sky outside the dome).
func firework(pos: Vector3, color: Color, size := 1.0) -> void:
	var f := _fireworks[_next_firework]
	_next_firework = (_next_firework + 1) % _fireworks.size()
	f.root.global_position = pos
	f.age = 0.0
	f.size = size
	f.color = color
	f.sparks.color = color
	f.sparks.initial_velocity_min = 5.0 * size
	f.sparks.initial_velocity_max = 12.0 * size
	f.sparks.restart()
	f.sparks.emitting = true
	f.flash.visible = true
	f.flash.set_instance_shader_parameter("tint", color)
	ring(pos, color, 9.0 * size, 0.7)
	Sfx.play_at(&"firework", pos, 9.0, randf_range(0.85, 1.15))


## Floating text (scores, combo callouts) that pops in, rises and fades.
func popup(pos: Vector3, text: String, color: Color, size := 1.0, life := 0.95) -> void:
	var p := _popups[_next_popup]
	_next_popup = (_next_popup + 1) % _popups.size()
	p.label.text = text
	p.start = pos
	p.age = 0.0
	p.life = life
	p.size = size
	p.color = color
	p.label.visible = true
	p.label.global_position = pos


static func _random_dir() -> Vector3:
	var v := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	if v.length_squared() < 0.0001:
		return Vector3.UP
	return v.normalized()


func _process(delta: float) -> void:
	_update_bursts(delta)
	_update_rings(delta)
	_update_orbs(delta)
	_update_popups(delta)


func _update_bursts(delta: float) -> void:
	for b in _bursts:
		if b.age > 1.0:
			continue
		b.age += delta
		var k := clampf(b.age / 0.4, 0.0, 1.0)
		if k >= 1.0:
			b.flash.visible = false
		else:
			var s := (0.6 + 2.2 * sqrt(k)) * b.size
			b.flash.scale = Vector3(s, s, s)
			var c := b.color
			c.a = 1.6 * pow(1.0 - k, 1.5) * Juice.flash_scale()
			b.flash.set_instance_shader_parameter("tint", c)
		if b.light:
			b.light.light_energy = maxf(0.0, 1.0 - b.age / 0.3) * 4.0 * b.size
	for s in _sparks:
		if s.age > 1.0:
			continue
		s.age += delta
		var k := clampf(s.age / 0.15, 0.0, 1.0)
		if k >= 1.0:
			s.flash.visible = false
		else:
			var sc := 0.25 * (1.0 - k * 0.5)
			s.flash.scale = Vector3(sc, sc, sc)
			var c := s.color
			c.a = 1.0 - k
			s.flash.set_instance_shader_parameter("tint", c)
	for f in _fireworks:
		if f.age > 1.0:
			continue
		f.age += delta
		var k := clampf(f.age / 0.55, 0.0, 1.0)
		if k >= 1.0:
			f.flash.visible = false
		else:
			var sc := (1.5 + 7.0 * sqrt(k)) * f.size
			f.flash.scale = Vector3(sc, sc, sc)
			var c := f.color
			c.a = 1.4 * pow(1.0 - k, 1.5) * Juice.flash_scale()
			f.flash.set_instance_shader_parameter("tint", c)


func _update_rings(delta: float) -> void:
	for r in _rings:
		if r.age > r.life:
			continue
		if r.delay > 0.0:
			r.delay -= delta
			continue
		r.age += delta
		var k := r.age / r.life
		if k >= 1.0:
			r.mesh.visible = false
			continue
		r.mesh.visible = true
		var grow := 1.0 - pow(1.0 - k, 3.0)
		var s := lerpf(r.from, r.to, grow)
		r.mesh.basis = r.orient * Basis.from_scale(Vector3(s, s, s))
		var c := r.color
		c.a = pow(1.0 - k, 1.5) * r.gain * Juice.flash_scale()
		r.mesh.set_instance_shader_parameter("tint", c)
		r.mesh.set_instance_shader_parameter("thickness", lerpf(0.4, 0.07, grow))


func _update_orbs(delta: float) -> void:
	for o in _orbs:
		if not o.active:
			continue
		if o.delay > 0.0:
			o.delay -= delta
			if o.delay <= 0.0:
				o.root.global_position = o.from
				# A pooled trail still holds its last flight; drop it before reuse.
				o.trail.clear()
				o.trail.color = Color(o.color.r * 1.5, o.color.g * 1.5, o.color.b * 1.5)
				o.trail.emitting = true
				o.glow.visible = true
				o.glow.set_instance_shader_parameter("tint", o.color.lerp(Color.WHITE, 0.25))
			continue
		o.age += delta
		var t := o.age / o.life
		if t >= 1.0 or not is_instance_valid(o.target):
			o.active = false
			o.glow.visible = false
			o.trail.emitting = false
			if o.on_arrive.is_valid() and is_instance_valid(o.target):
				o.on_arrive.call(o.color, o.index)
			continue
		# Quadratic Bezier toward a moving target, accelerating as it homes in.
		var e := pow(t, 1.7)
		var goal := o.target.global_position
		o.root.global_position = o.from.lerp(o.ctrl, e).lerp(o.ctrl.lerp(goal, e), e)
		var s := ORB_SIZE * (1.0 - 0.45 * t)
		o.glow.scale = Vector3(s, s, s)


func _update_popups(delta: float) -> void:
	for p in _popups:
		if not p.label.visible:
			continue
		p.age += delta
		var k := p.age / p.life
		if k >= 1.0:
			p.label.visible = false
			continue
		# Springy pop: overshoots, then settles.
		var pop := 1.0 + 0.7 * exp(-p.age * 9.0) * cos(p.age * 26.0)
		var s := p.size * pop
		p.label.scale = Vector3(s, s, s)
		p.label.global_position = p.start + Vector3.UP * (p.rise * (1.0 - pow(1.0 - k, 2.0)))
		var a := 1.0 - smoothstep(0.65, 1.0, k)
		# Starts white-hot and cools to its own color.
		var c := Color.WHITE.lerp(p.color, clampf(p.age / 0.12, 0.0, 1.0))
		p.label.modulate = Color(c.r, c.g, c.b, a)
		p.label.outline_modulate = Color(0.05, 0.0, 0.12, a * 0.85)
