class_name Button3D
extends Shootable
## A holographic menu button. Aim at it to highlight, shoot it to press.

signal pressed(button: Button3D)

var size := Vector2(0.6, 0.3)
var color := Palette.CYAN
var enabled := true
var label: Label3D
var sub_label: Label3D
var _panel: MeshInstance3D
var _highlight := 0.0
var _press := 0.0
var _appear := 1.0 ## 0..1 pop-in progress.
var _appear_delay := 0.0


func _init(text: String, sub_text: String, p_size: Vector2, p_color: Color, font_size := 72) -> void:
	size = p_size
	color = p_color
	var mat := Mat.shader_material("res://shaders/panel.gdshader", {"fill_alpha": 0.88})
	# Always drawn after a backing panel (priority 0) that the button sits on.
	# Sorting two see-through surfaces by distance alone gets it wrong for
	# buttons below eye level, which then look dimmed.
	mat.render_priority = 1
	_panel = Mat.add_mesh(self, Mat.quad(p_size), mat)
	_panel.set_instance_shader_parameter("panel_color", p_color)
	_panel.set_instance_shader_parameter("panel_size", p_size)
	label = GameFonts.make_label(text, font_size, GameFonts.display())
	label.position = Vector3(0.0, 0.03 if sub_text != "" else 0.0, 0.004)
	label.render_priority = 2
	label.outline_render_priority = 1
	label.width = p_size.x / label.pixel_size
	add_child(label)
	sub_label = GameFonts.make_label(sub_text, int(font_size * 0.58), GameFonts.body(), p_color.lightened(0.45))
	sub_label.position = Vector3(0.0, -p_size.y * 0.24, 0.004)
	sub_label.render_priority = 2
	sub_label.outline_render_priority = 1
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_label.width = (p_size.x - 0.04) / sub_label.pixel_size
	add_child(sub_label)


func set_text(text: String, sub_text := "") -> void:
	label.text = text
	sub_label.text = sub_text


func is_target_active() -> bool:
	return enabled


## Replays the pop-in animation after [param delay] seconds. Only the visuals
## scale, so the button can be shot from the first frame.
func pop_in(delay := 0.0) -> void:
	_appear = 0.0
	_appear_delay = delay
	_apply_appear()


func ray_test(origin: Vector3, dir: Vector3) -> float:
	var n := global_transform.basis.z.normalized()
	var denom := dir.dot(n)
	if absf(denom) < 0.0001:
		return -1.0
	var t := (global_position - origin).dot(n) / denom
	if t < 0.0:
		return -1.0
	var local := global_transform.affine_inverse() * (origin + dir * t)
	if absf(local.x) <= size.x * 0.5 and absf(local.y) <= size.y * 0.5:
		return t
	return -1.0


func hover_changed(hovered: bool) -> void:
	if hovered and enabled:
		Sfx.play(&"ui_hover", -16.0, 1.2)


func on_shot(point: Vector3, blaster: Blaster) -> void:
	if not enabled:
		return
	_press = 1.0
	Sfx.play(&"ui_select", -4.0)
	if blaster:
		blaster.pulse(0.6, 0.07)
	if Fx.instance:
		Fx.instance.spark(point, color)
		var n := global_transform.basis.z.normalized()
		Fx.instance.ring(global_position + n * 0.03, color, maxf(size.x, size.y) * 2.2, 0.35, n)
	pressed.emit(self)


func _process(delta: float) -> void:
	var target := 1.0 if hover_count > 0 and enabled else 0.0
	_highlight = move_toward(_highlight, target, delta * 8.0)
	_press = move_toward(_press, 0.0, delta * 4.0)
	_panel.set_instance_shader_parameter("highlight", _highlight + _press)
	if _appear < 1.0:
		if _appear_delay > 0.0:
			_appear_delay -= delta
		else:
			_appear = minf(_appear + delta / 0.24, 1.0)
	var s := (1.0 + _highlight * 0.04 - _press * 0.06) * _apply_appear()
	_panel.scale = Vector3(s, s, 1.0)
	var c := color if enabled else color.darkened(0.6)
	_panel.set_instance_shader_parameter("panel_color", c)
	label.modulate = Color.WHITE if enabled else Color(0.6, 0.6, 0.7)


## Scales the labels for the pop-in and returns the scale for the panel.
func _apply_appear() -> float:
	# Ease-out-back: overshoots a little, then settles.
	var x := _appear - 1.0
	# Never exactly zero: a zero scale makes the transform non-invertible.
	var a := maxf(0.001, 1.0 + 2.7 * x * x * x + 1.7 * x * x) if _appear > 0.0 else 0.001
	label.scale = Vector3(a, a, a)
	sub_label.scale = Vector3(a, a, a)
	if _appear <= 0.0:
		_panel.scale = Vector3(a, a, 1.0)
	return a
