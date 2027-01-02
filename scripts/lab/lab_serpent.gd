class_name LabSerpent
extends Experiment
## Prototype: a target that is not in a hatch. A rainbow robo-serpent flies a
## lazy figure of eight around you inside the dome. Shoot its body segments
## (in any order; the ones behind close the gap) and then, once it has no body
## left and panics, its head. Every wave it comes back longer and faster.
##
## Gold segments set off their neighbours. Hits in a row without a miss climb
## the note ladder and multiply the score.
##
## Tries out the "chain" and "drones" bot ideas (docs/ideas.md).

const MAX_SEGMENTS := 26
const START_SEGMENTS := 8
const SEGMENTS_PER_WAVE := 4
const SPACING := 0.46 ## Metres between segments.
const SEGMENT_RADIUS := 0.22
const HEAD_SIZE := 1.4 ## Times a normal bot's head.
const SPEED := 2.0 ## Metres per second on the first wave...
const SPEED_PER_WAVE := 0.35 ## ...and how much each wave adds...
const MAX_SPEED := 4.2
const PANIC := 1.8 ## ...and how much faster a bodiless head flees.
const GOLD_EVERY := 4
const MAX_COMBO := 8

class Segment:
	extends Shootable
	var serpent: LabSerpent
	var alive := false
	var golden := false
	var tint := Color.WHITE
	var gap := 0.46 ## Metres to the segment in front (more while closing up).
	var grow := 0.0 ## Pop-in, 0..1.
	var grow_delay := 0.0
	var shell: MeshInstance3D
	var shell_mat: StandardMaterial3D
	var ring: MeshInstance3D
	var ring_mat: StandardMaterial3D

	func is_target_active() -> bool:
		return alive and grow > 0.5

	func ray_test(origin: Vector3, dir: Vector3) -> float:
		return Shootable.ray_sphere(origin, dir, global_position, LabSerpent.SEGMENT_RADIUS * 1.4)

	func on_shot(_point: Vector3, blaster: Blaster) -> void:
		serpent._segment_shot(self, blaster)


class Head:
	extends Shootable
	var serpent: LabSerpent
	var model: BotModel

	func is_target_active() -> bool:
		return serpent._head_alive

	func ray_test(origin: Vector3, dir: Vector3) -> float:
		return Shootable.ray_sphere(origin, dir, global_position, BotModel.HEAD_RADIUS * LabSerpent.HEAD_SIZE * 1.15)

	func on_shot(point: Vector3, blaster: Blaster) -> void:
		serpent._head_shot(point, blaster)

var wave := 0
var score := 0
var combo := 0

var _segments: Array[Segment] = []
var _head: Head
var _head_alive := false
var _s := 0.0 ## Where the head is along the path.
var _t := 0.0
var _respawn := 0.0
var _body_note := 0.0
var _taunt := 0.0
var _chain: Array[Dictionary] = []
var _gold_mat: StandardMaterial3D


func _init() -> void:
	title = "SERPENT"
	blurb = "A rainbow robo-serpent flies around you. Shoot its body, then its head."
	hint = "BODY FIRST, THEN THE HEAD"
	color = Palette.GREEN


func build() -> void:
	# Glossy plastic, not the golden bot's mirror finish: a mirror that is
	# not facing the player mostly reflects the night sky, and looks black.
	_gold_mat = Mat.plastic(Color(1.0, 0.72, 0.16), 0.22)
	var shell_mesh := Mat.sphere(SEGMENT_RADIUS, -1.0, 20, 10)
	var ring_mesh := Mat.torus(SEGMENT_RADIUS * 0.86, SEGMENT_RADIUS * 1.16, 24, 6)
	for i in MAX_SEGMENTS:
		var seg := Segment.new()
		seg.serpent = self
		seg.name = "Segment%d" % i
		seg.shell_mat = Mat.plastic(Color.WHITE)
		seg.shell = Mat.add_mesh(seg, shell_mesh, seg.shell_mat)
		seg.ring_mat = Mat.neon(Palette.CYAN, 3.0)
		seg.ring = Mat.add_mesh(seg, ring_mesh, seg.ring_mat)
		seg.visible = false
		add_child(seg)
		BotModel._put_on_bot_layer(seg)
		_segments.append(seg)
	_head = Head.new()
	_head.serpent = self
	_head.name = "Head"
	_head.model = BotModel.new(BotModel.Kind.GOLDEN)
	_head.model.scale = Vector3.ONE * HEAD_SIZE
	_head.model.set_body_visible(false)
	_head.model.set_shell_material(_gold_mat)
	_head.add_child(_head.model)
	_head.visible = false
	add_child(_head)


func begin() -> void:
	wave = 0
	score = 0
	combo = 0
	_t = 0.0
	_chain.clear()
	_hide_all()
	_respawn = 1.0


func end() -> void:
	_chain.clear()
	_hide_all()


func _hide_all() -> void:
	_head_alive = false
	_head.visible = false
	for seg in _segments:
		seg.alive = false
		seg.visible = false


func _spawn_wave() -> void:
	wave += 1
	var count := mini(START_SEGMENTS + (wave - 1) * SEGMENTS_PER_WAVE, MAX_SEGMENTS)
	# Starts off to one side, so it sweeps in across the front.
	_s = PI * (1.5 if wave % 2 == 1 else 0.5) / 0.5
	for i in _segments.size():
		var seg := _segments[i]
		seg.alive = i < count
		seg.visible = false
		seg.golden = i % GOLD_EVERY == GOLD_EVERY - 1
		seg.gap = SPACING * (1.35 if i == 0 else 1.0) # Room behind the bigger head.
		seg.grow = 0.0
		seg.grow_delay = 0.15 + 0.045 * float(i)
		seg.tint = Palette.GOLD if seg.golden else Color.from_hsv(fmod(0.5 + 0.06 * float(i), 1.0), 0.85, 1.0)
		seg.shell_mat.albedo_color = seg.tint.lerp(Color.WHITE, 0.25)
		seg.shell.material_override = _gold_mat if seg.golden else seg.shell_mat
		seg.ring_mat.albedo_color = Color(seg.tint.r * 3.0, seg.tint.g * 3.0, seg.tint.b * 3.0)
	_head_alive = true
	_head.visible = true
	_head.model.head.rotation = Vector3.ZERO
	say("WAVE %d" % wave, "%d SEGMENTS" % count, 1.2)
	Sfx.play(&"whoosh", -2.0, 0.8)
	_update_body(0.0)


## The serpent's route: a figure of eight across the front of the dome, whose
## width, height and distance drift so it never quite repeats.
func _path(s: float) -> Vector3:
	var azimuth := (2.1 + 0.35 * sin(s * 0.13)) * sin(s * 0.5)
	var elevation := 0.32 + 0.07 * sin(s * 0.21) + 0.26 * sin(s)
	var radius := 3.5 + 0.4 * sin(s * 0.7)
	return center() + Dome.dir_from(elevation, azimuth) * radius


## Metres the path covers per unit of s, at s.
func _pace(s: float) -> float:
	return maxf(_path(s + 0.01).distance_to(_path(s - 0.01)) / 0.02, 0.3)


func body_left() -> int:
	var n := 0
	for seg in _segments:
		if seg.alive:
			n += 1
	return n


func tick(delta: float) -> void:
	_t += delta
	_body_note = maxf(_body_note - delta, 0.0)
	_taunt = maxf(_taunt - delta, 0.0)
	lab.heat = clampf(float(combo) / 12.0, 0.0, 1.0)
	lab.display_main = "WAVE %d" % maxi(wave, 1)
	lab.display_sub = Menu.format_score(score) + ("  x%d" % _multiplier() if _multiplier() > 1 else "")
	_update_chain(delta)
	if not _head_alive:
		_respawn -= delta
		if _respawn <= 0.0:
			_spawn_wave()
		return
	var left := body_left()
	var speed := minf(SPEED + SPEED_PER_WAVE * float(wave - 1), MAX_SPEED) * (PANIC if left == 0 else 1.0)
	# Advance by distance, not by s, so it flies at a steady speed.
	_s += speed * delta / _pace(_s)
	_update_head(left)
	_update_body(delta)


func _update_head(left: int) -> void:
	var pos := _path(_s)
	var ahead := (_path(_s + 0.02) - pos).normalized()
	# Mostly watches the player while it flies, like a dragon on a parade.
	var facing := ahead.lerp((head() - pos).normalized(), 0.55).normalized()
	_head.global_transform = Transform3D(Basis.looking_at(facing, Vector3.UP), pos)
	var model := _head.model
	var face := BotModel.FACE_STARS
	if left == 0:
		face = BotModel.FACE_SCARED
		model.head.rotation = Vector3(0.0, 0.0, sin(_t * 22.0) * 0.12)
	else:
		if _taunt > 0.0:
			face = BotModel.FACE_HAPPY
		model.head.rotation = Vector3(0.0, 0.0, sin(_t * 2.4) * 0.1)
	model.set_face(face)
	var local := model.head.global_transform.affine_inverse() * game.player.nearest_aim_point(pos)
	model.set_look((Vector2(local.x, local.y) / maxf(absf(local.z), 0.5)).limit_length(1.0))


## Lays the body out along the path behind the head.
func _update_body(delta: float) -> void:
	var s := _s
	for i in _segments.size():
		var seg := _segments[i]
		if not seg.alive:
			continue
		seg.gap = move_toward(seg.gap, SPACING * (1.35 if s == _s else 1.0), delta * 1.8)
		# Two half steps follow the path's bends better than one.
		for step in 2:
			s -= seg.gap * 0.5 / _pace(s)
		if seg.grow_delay > 0.0:
			seg.grow_delay -= delta
			continue
		seg.grow = minf(seg.grow + delta / 0.25, 1.0)
		seg.visible = true
		var pos := _path(s)
		var along := (_path(s + 0.02) - pos).normalized()
		# A wave of swelling runs down the body.
		var x := seg.grow - 1.0
		var size := maxf(0.001, 1.0 + 2.7 * x * x * x + 1.7 * x * x) * (1.0 + 0.1 * sin(_t * 7.0 - float(i) * 0.9))
		seg.global_transform = Transform3D(Mat.basis_y_to(along) * Basis.from_scale(Vector3.ONE * size), pos)
		var glow := 3.0 + (1.5 if seg.hover_count > 0 else 0.0) + (1.0 + sin(_t * 9.0) if seg.golden else 0.0)
		seg.ring_mat.albedo_color = Color(seg.tint.r * glow, seg.tint.g * glow, seg.tint.b * glow)


func _multiplier() -> int:
	return mini(1 + floori(float(combo) / 4.0), MAX_COMBO)


func on_fired(_blaster: Blaster, hit: Targeting.Hit) -> void:
	if hit.target == null and combo > 0:
		if combo >= 4:
			Fx.instance.popup(hit.point.lerp(head(), 0.4), "COMBO LOST", Color(0.75, 0.7, 0.9), 0.7, 0.7)
			Sfx.play(&"combo_lost", -8.0)
		combo = 0


func _segment_shot(seg: Segment, blaster: Blaster) -> void:
	if not seg.alive:
		return
	_pop(seg, blaster, true)
	if seg.golden:
		# Sets off the segment on each side, one after the other.
		var i := _segments.find(seg)
		var order := 0
		for step in [-1, 1]:
			var j := i + int(step)
			while j >= 0 and j < _segments.size() and not _segments[j].alive:
				j += int(step)
			if j >= 0 and j < _segments.size():
				order += 1
				_chain.append({"t": 0.11 * float(order), "segment": _segments[j], "blaster": blaster})
	if body_left() == 0 and _chain.is_empty():
		_body_gone()


func _update_chain(delta: float) -> void:
	var i := 0
	while i < _chain.size():
		var c: Dictionary = _chain[i]
		c["t"] = float(c["t"]) - delta
		if float(c["t"]) > 0.0:
			i += 1
			continue
		_chain.remove_at(i)
		var seg: Segment = c["segment"]
		if seg.alive:
			_pop(seg, c["blaster"], false)
		if body_left() == 0 and _chain.is_empty() and _head_alive:
			_body_gone()


## Destroys one segment. [param direct]: the player shot it (not a chain).
func _pop(seg: Segment, blaster: Blaster, direct: bool) -> void:
	var pos := seg.global_position
	seg.alive = false
	seg.visible = false
	seg.hover_count = 0
	# Whoever was behind it inherits its gap, then closes up.
	var i := _segments.find(seg)
	for j in range(i + 1, _segments.size()):
		if _segments[j].alive:
			_segments[j].gap += seg.gap
			break
	combo += 1
	var points := (300 if seg.golden else 100) * _multiplier()
	score += points
	Fx.instance.explode(pos, seg.tint, 1.0 if seg.golden else 0.75)
	Fx.instance.popup(pos + Vector3.UP * 0.3, "+%d" % points, seg.tint.lerp(Color.WHITE, 0.35), 0.8 + 0.06 * float(_multiplier()))
	Sfx.play_at(&"hit", pos, -1.0, Sfx.ladder_pitch(combo - 1) * randf_range(0.99, 1.01))
	Sfx.play_at(&"thump", pos, -3.0, randf_range(0.95, 1.1))
	game.dome.ripple(pos, seg.tint, 0.6)
	if seg.golden:
		Sfx.play_at(&"gold", pos, -3.0)
		Fx.instance.ring(pos, Palette.GOLD, 3.0, 0.45, Vector3.ZERO, 0.05)
	if blaster:
		blaster.pulse(0.8 if direct else 0.4, 0.07)
		Fx.instance.orbs(pos, blaster.screen, seg.tint, 3 if seg.golden else 1, blaster.absorb)


func _body_gone() -> void:
	Fx.instance.popup(_head.global_position + Vector3.UP * 0.7, "GET THE HEAD!", Palette.GOLD, 1.2, 1.2)
	Sfx.play(&"escape", -2.0, 1.3)
	Juice.instance.shock(Palette.GOLD, 0.5)


func _head_shot(point: Vector3, blaster: Blaster) -> void:
	if not _head_alive:
		return
	if body_left() > 0:
		# Still wearing its body: shots bounce off and it grins at you.
		_taunt = 0.8
		Sfx.play_at(&"tink", point, -2.0, 0.8)
		Fx.instance.spark(point, Palette.GOLD)
		if blaster:
			blaster.pulse(0.3, 0.03)
		if _body_note <= 0.0:
			_body_note = 1.5
			Fx.instance.popup(point + Vector3.UP * 0.5, "BODY FIRST!", Palette.GOLD, 0.8, 0.8)
		return
	var pos := _head.global_position
	_head_alive = false
	_head.visible = false
	_head.hover_count = 0
	combo += 1
	var points := 1000 * wave
	score += points
	Fx.instance.explode(pos, Palette.GOLD, 1.8)
	Fx.instance.explode(pos, Palette.GREEN, 1.1)
	Fx.instance.confetti(pos, Vector3.UP, Color(0.0, 0.0, 0.0, 0.0), 1.0)
	Fx.instance.ring(pos, Palette.GOLD, 5.0, 0.6, Vector3.ZERO, 0.05)
	Fx.instance.ring(GameManager.FLOOR_CENTER, Palette.GOLD, 9.0, 0.8, Vector3.UP)
	Fx.instance.popup(pos + Vector3.UP * 0.5, "+%s" % Menu.format_score(points), Palette.GOLD, 1.5, 1.3)
	Sfx.play_at(&"gold", pos, 2.0)
	Sfx.play_at(&"thump", pos, 2.0, 0.8)
	Sfx.play(&"combo", -3.0, 1.1)
	Juice.instance.hitstop(0.15, 0.14)
	Juice.instance.shock(Palette.GOLD, 0.9)
	game.dome.ripple(pos, Palette.GOLD, 2.0)
	game.dome.boost = 1.0
	game.player.pulse_pattern_all([Vector3(0.0, 0.8, 0.08), Vector3(0.12, 0.5, 0.06)])
	game.player.kick(1.5)
	if blaster:
		Fx.instance.orbs(pos, blaster.screen, Palette.GOLD, 8, blaster.absorb)
	_respawn = 2.2
