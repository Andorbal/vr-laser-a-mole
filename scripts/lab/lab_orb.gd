class_name LabOrb
extends Shootable
## A slow ball of energy that flies in a straight line (lab prototypes throw
## these at the player). A plain orb can be shot down; an armored one shrugs
## shots off and has to be dodged. The lab keeps a pool of them; the prototype
## that launched one watches where it goes and decides what that means.

signal shot_down(orb: LabOrb, blaster: Blaster)

const MAX_AGE := 14.0

var active := false
var armored := false
var velocity := Vector3.ZERO
var radius := 0.18
var color := Palette.CYAN
var age := 0.0
var closest := INF ## Nearest it has come to the player's head (kept by the launcher).

var _glow: MeshInstance3D
var _spikes: MeshInstance3D
var _core: MeshInstance3D
var _core_mat: StandardMaterial3D
var _trail: Trail3D
var _flash := 0.0
var _dying := 0.0 ## > 0 while fading out after passing the player.

static var _glow_mat: ShaderMaterial
static var _spike_mat: ShaderMaterial


func _init() -> void:
	if _glow_mat == null:
		_glow_mat = Mat.shader_material("res://shaders/glow_sprite.gdshader", {"energy": 2.2, "sharpness": 3.0, "core_amount": 0.25})
		_spike_mat = Mat.shader_material("res://shaders/glow_sprite.gdshader", {"energy": 2.6, "sharpness": 7.0, "star": 1.8, "core_amount": 0.0})
	var quad := Mat.quad(Vector2(1.0, 1.0))
	_glow = Mat.add_mesh(self, quad, _glow_mat)
	_spikes = Mat.add_mesh(self, quad, _spike_mat)
	_core_mat = Mat.neon(color, 3.0)
	_core = Mat.add_mesh(self, Mat.sphere(1.0, -1.0, 16, 8), _core_mat)
	# The same ribbon the score orbs leave (see Fx).
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	fade.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	var taper := Curve.new()
	taper.add_point(Vector2(0.0, 1.0))
	taper.add_point(Vector2(1.0, 0.0))
	_trail = Trail3D.new()
	_trail.lifetime = 0.45
	_trail.min_section_length = 0.06
	_trail.material_mode = LineBase3D.MATERIAL_MODE_ADD
	_trail.width_curve = taper
	_trail.color_gradient = fade
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.emitting = false
	add_child(_trail)
	visible = false


## Sends the orb from [param from] through [param to] at [param speed] m/s.
func launch(from: Vector3, to: Vector3, speed: float, p_color: Color, p_armored: bool, p_radius := 0.18) -> void:
	active = true
	armored = p_armored
	color = p_color
	radius = p_radius
	age = 0.0
	closest = INF
	_flash = 0.0
	_dying = 0.0
	velocity = (to - from).normalized() * speed
	global_position = from
	# Armored orbs are a dark ball bristling with spikes of light.
	_core_mat.albedo_color = Color(0.03, 0.0, 0.01) if armored else Color(color.r * 3.0, color.g * 3.0, color.b * 3.0)
	_spikes.visible = armored
	_trail.clear()
	_trail.width = radius * 0.9
	_trail.color = Color(color.r * 1.4, color.g * 1.4, color.b * 1.4)
	_trail.emitting = true
	visible = true
	_apply(1.0)


## Removes the orb, with a pop of sparks if [param burst].
func kill(burst := false) -> void:
	if not active:
		return
	active = false
	visible = false
	_trail.emitting = false
	hover_count = 0
	if burst and Fx.instance:
		Fx.instance.spark(global_position, color)
		Fx.instance.ring(global_position, color, radius * 7.0, 0.3)


## Lets the orb fizzle out over a moment instead of vanishing.
func fade() -> void:
	if active and _dying <= 0.0:
		_dying = 0.35


func is_target_active() -> bool:
	return active and _dying <= 0.0


func ray_test(origin: Vector3, dir: Vector3) -> float:
	# A little generous: it is a small target that moves.
	return Shootable.ray_sphere(origin, dir, global_position, radius * 1.5)


func on_shot(point: Vector3, blaster: Blaster) -> void:
	if not active:
		return
	if armored:
		_flash = 1.0
		Sfx.play_at(&"tink", point, -4.0, randf_range(0.7, 0.85))
		if Fx.instance:
			Fx.instance.spark(point, color)
		if blaster:
			blaster.pulse(0.3, 0.03)
		return
	Sfx.play_at(&"hit", global_position, -5.0, randf_range(1.3, 1.5))
	if blaster:
		blaster.pulse(0.7, 0.06)
	kill(true)
	shot_down.emit(self, blaster)


func _process(delta: float) -> void:
	if not active:
		return
	age += delta
	_flash = maxf(_flash - delta * 5.0, 0.0)
	global_position += velocity * delta
	var k := 1.0
	if _dying > 0.0:
		_dying -= delta
		k = clampf(_dying / 0.35, 0.0, 1.0)
		if _dying <= 0.0:
			kill()
			return
	if age > MAX_AGE:
		kill()
		return
	_apply(k)


func _apply(k: float) -> void:
	var throb := 1.0 + 0.12 * sin(age * 14.0)
	var s := radius * throb * k
	_core.scale = Vector3.ONE * s * (0.75 if armored else 0.6)
	_glow.scale = Vector3.ONE * s * 3.8
	var tint := color.lerp(Color.WHITE, _flash)
	tint.a = k
	_glow.set_instance_shader_parameter("tint", tint)
	if armored:
		_spikes.scale = Vector3.ONE * s * (7.0 + 1.5 * sin(age * 9.0))
		_spikes.set_instance_shader_parameter("tint", tint)
