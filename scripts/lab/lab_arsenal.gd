class_name LabArsenal
extends Experiment
## Prototype: weapon toys. Bots keep popping up with nothing at stake, and the
## pods in front of you switch what your blasters do.
##
## * CHAIN: lightning jumps from the bot you hit to its neighbours.
## * SCATTER: every shot is a cone of beams.
## * BLACK HOLE: a shot opens a singularity that drags every bot nearby out
##   of its hatch, swallows them, and bursts.
##
## Tries out the "power-ups" idea (docs/ideas.md), minus the part where you
## have to earn them.

enum Weapon { CHAIN, SCATTER, BLACK_HOLE }

const NAMES: Array[String] = ["CHAIN", "SCATTER", "BLACK HOLE"]
const COLORS: Array[Color] = [Palette.CYAN, Palette.GOLD, Palette.PURPLE]
const MAX_BOTS := 10
const SPAWN_INTERVAL := 0.45
const CHAIN_JUMPS := 5 ## Bots the lightning can reach after the one you hit.
const CHAIN_RANGE := 4.6 ## Metres one jump can cover: a hatch and a half.
const CHAIN_STEP := 0.075 ## Seconds per jump.
const PELLETS := 8 ## Extra beams per scatter shot.
const SCATTER_CONE := 0.13 ## Radians from the aim to the edge of the cone.
const HOLE_RANGE := 5.2 ## Bots this close to the hole get dragged in.
const HOLE_TIME := 2.1 ## Seconds it stays open.
const HOLE_COOLDOWN := 0.8
const HOLE_SIZE := 1.9 ## Width of the swirl, in metres.
const GHOSTS := 12

## A bot on its way into the black hole. The real bot has already left its
## hatch (Bot.vanish); this is a stand-in model that can fly.
class Ghost:
	var model: BotModel
	var active := false
	var t := 0.0
	var delay := 0.0
	var from := Vector3.ZERO
	var size := 1.0
	var color := Color.WHITE

var weapon := Weapon.CHAIN
var zapped := 0
var best_chain := 0
var swallowed := 0 ## By the hole that is open now, or the last one.

var _pods: Array[Button3D] = []
var _spawn_timer := 0.0
var _zaps: Array[Dictionary] = []
var _chain_size := 0
var _hole: Node3D
var _hole_swirl: MeshInstance3D
var _hole_core: MeshInstance3D
var _hole_halo: MeshInstance3D
var _hole_dust: CPUParticles3D
var _hole_t := -1.0 ## Seconds the hole has been open; negative when there is none.
var _hole_cooldown := 0.0
var _hole_blaster: Blaster
var _ghosts: Array[Ghost] = []


func _init() -> void:
	title = "ARSENAL"
	blurb = "Weapon toys: chain lightning, scatter shot, and a black hole that eats bots."
	hint = "SHOOT A POD TO SWITCH WEAPON"
	color = Palette.CYAN


func build() -> void:
	var caption := GameFonts.make_label("WEAPON", 40, GameFonts.display(), Color(0.85, 0.85, 1.0))
	caption.position = Vector3(0.0, 0.97, -2.0)
	add_child(caption)
	for i in NAMES.size():
		var pos := Menu._polar(float(i - 1) * 0.36, 2.0, 0.8)
		var pod := Button3D.new(NAMES[i], "", Vector2(0.6, 0.2), COLORS[i], 50)
		pod.name = "Pod%d" % i
		Menu._face_player(pod, pos)
		pod.pressed.connect(func(_b: Button3D) -> void: select(i as Weapon))
		add_child(pod)
		_pods.append(pod)
	_build_hole()
	for i in GHOSTS:
		var g := Ghost.new()
		g.model = BotModel.new()
		g.model.visible = false
		add_child(g.model)
		_ghosts.append(g)


func _build_hole() -> void:
	_hole = Node3D.new()
	_hole.name = "BlackHole"
	_hole.visible = false
	add_child(_hole)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	black.disable_fog = true
	_hole_core = Mat.add_mesh(_hole, Mat.sphere(0.5, -1.0, 24, 12), black)
	_hole_swirl = Mat.add_mesh(_hole, Mat.quad(Vector2(1.0, 1.0)), Mat.shader_material("res://shaders/lab_vortex.gdshader"))
	var halo_mat := Mat.shader_material("res://shaders/glow_sprite.gdshader", {"energy": 0.35, "sharpness": 2.0, "core_amount": 0.0})
	_hole_halo = Mat.add_mesh(_hole, Mat.quad(Vector2(1.0, 1.0)), halo_mat)
	_hole_halo.set_instance_shader_parameter("tint", Palette.PURPLE)
	# Dust falling in from all around, curving as it goes.
	var mote := Mat.box(Vector3(0.012, 0.09, 0.012))
	mote.material = Mat.shader_material("res://shaders/debris.gdshader", {"energy": 4.0})
	_hole_dust = CPUParticles3D.new()
	_hole_dust.mesh = mote
	_hole_dust.amount = 26 if WorldBuilder.is_low_power() else 56
	_hole_dust.lifetime = 0.7
	_hole_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	_hole_dust.emission_sphere_radius = 2.1
	_hole_dust.spread = 180.0
	_hole_dust.gravity = Vector3.ZERO
	_hole_dust.initial_velocity_min = 0.2
	_hole_dust.initial_velocity_max = 0.6
	_hole_dust.radial_accel_min = -16.0
	_hole_dust.radial_accel_max = -11.0
	_hole_dust.tangential_accel_min = 3.0
	_hole_dust.tangential_accel_max = 7.0
	_hole_dust.particle_flag_align_y = true
	_hole_dust.color = Palette.PURPLE.lerp(Palette.CYAN, 0.4)
	_hole_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hole_dust.emitting = false
	_hole.add_child(_hole_dust)


func begin() -> void:
	zapped = 0
	best_chain = 0
	swallowed = 0
	_zaps.clear()
	_chain_size = 0
	_spawn_timer = 0.3
	_close_hole()
	_hole_cooldown = 0.0
	select(Weapon.CHAIN)


func end() -> void:
	_zaps.clear()
	_close_hole()


func select(w: Weapon) -> void:
	weapon = w
	for i in _pods.size():
		var on := i == int(w)
		_pods[i].color = COLORS[i] if on else COLORS[i].darkened(0.6)
		_pods[i].set_text(NAMES[i], "ARMED" if on else "")
		_pods[i].label.position.y = 0.03 if on else 0.0
	color = COLORS[int(w)]


func tick(delta: float) -> void:
	_spawn(delta)
	_update_zaps(delta)
	_update_hole(delta)
	lab.heat = 1.0 if _hole_t >= 0.0 else 0.0
	lab.display_main = NAMES[int(weapon)]
	lab.display_sub = "ZAPPED %d" % zapped


## Keeps the dome stocked with things to shoot: plenty of them, and quickly.
func _spawn(delta: float) -> void:
	_spawn_timer -= delta
	if _spawn_timer > 0.0:
		return
	var out := game.active_bot_count()
	# Restock fast when the dome is nearly empty (a black hole just ate).
	_spawn_timer = SPAWN_INTERVAL * randf_range(0.7, 1.3) * (0.35 if out < 4 else 1.0)
	if out >= MAX_BOTS:
		return
	# Mostly in front, where a cluster makes a better chain.
	var h := pick_hatch(1.7 if randf() < 0.7 else PI)
	if h == null:
		return
	var roll := randf()
	var kind := BotModel.Kind.NORMAL
	if roll < 0.12:
		kind = BotModel.Kind.GOLDEN
	elif roll < 0.24:
		kind = BotModel.Kind.ARMORED
	game.spawn_bot(h, kind, randf_range(5.0, 7.0), 0.3)


func on_fired(blaster: Blaster, hit: Targeting.Hit) -> void:
	if hit.target is Button3D:
		return
	match weapon:
		Weapon.CHAIN:
			if hit.target is Bot:
				_start_chain(hit.target as Bot, blaster)
		Weapon.SCATTER:
			_scatter(blaster)
		Weapon.BLACK_HOLE:
			_open_hole(blaster, hit)


func on_bot_destroyed(_bot: Bot, _blaster: Blaster) -> void:
	zapped += 1


# --- Chain lightning ----------------------------------------------------------

## Plans the lightning's route from the bot that was just shot: at each step
## it jumps to the nearest bot it has not visited.
func _start_chain(first: Bot, blaster: Blaster) -> void:
	var visited: Array[Bot] = [first]
	var from := first.head_global()
	for jump in CHAIN_JUMPS:
		var next: Bot = null
		var best := CHAIN_RANGE
		for b in out_bots():
			if visited.has(b):
				continue
			var d := b.head_global().distance_to(from)
			if d < best:
				best = d
				next = b
		if next == null:
			break
		visited.append(next)
		_zaps.append({"t": CHAIN_STEP * float(jump + 1), "bot": next, "from": from, "blaster": blaster, "n": jump + 1, "last": false})
		from = next.head_global()
	if not _zaps.is_empty():
		_zaps[_zaps.size() - 1]["last"] = true
	_chain_size = 1


func _update_zaps(delta: float) -> void:
	var i := 0
	while i < _zaps.size():
		var z: Dictionary = _zaps[i]
		z["t"] = float(z["t"]) - delta
		if float(z["t"]) > 0.0:
			i += 1
			continue
		_zaps.remove_at(i)
		var bot: Bot = z["bot"]
		if bot.is_out():
			var pos := bot.head_global()
			var n: int = z["n"]
			lab.bolt(z["from"], pos, Palette.CYAN.lerp(Color.WHITE, 0.3))
			Sfx.play_at(&"orb", pos, -1.0, Sfx.ladder_pitch(n))
			Fx.instance.spark(pos, Palette.CYAN)
			bot.on_shot(pos, z["blaster"])
			_chain_size += 1
		if z["last"]:
			_finish_chain(bot.head_global())


func _finish_chain(pos: Vector3) -> void:
	best_chain = maxi(best_chain, _chain_size)
	if _chain_size < 3:
		return
	var big := float(_chain_size) / float(CHAIN_JUMPS + 1)
	Fx.instance.popup(pos + Vector3.UP * 0.7, "CHAIN x%d" % _chain_size, Palette.CYAN.lerp(Palette.GOLD, big), 1.0 + 0.5 * big, 1.1)
	Sfx.play(&"combo", -5.0, 1.0 + 0.3 * big)
	Juice.instance.shock(Palette.CYAN, 0.3 + 0.5 * big)
	game.player.pulse_pattern_all([Vector3(0.0, 0.4, 0.04), Vector3(0.07, 0.6, 0.05)])


# --- Scatter shot -------------------------------------------------------------

## The blaster's own beam has already gone down the middle; this adds the cone.
func _scatter(blaster: Blaster) -> void:
	var origin := blaster.aim_origin()
	var dir := blaster.aim_dir()
	var muzzle := blaster.muzzle_position()
	var frame := Mat.basis_y_to(dir)
	for i in PELLETS:
		var around := randf() * TAU
		# The square root spreads the beams evenly over the cone's disc.
		var off := tan(SCATTER_CONE * sqrt(randf()))
		var d := (dir + (frame.x * cos(around) + frame.z * sin(around)) * off).normalized()
		var h := Targeting.instance.cast(origin, d)
		lab.beam(muzzle, h.point, COLORS[Weapon.SCATTER], 0.014, 0.2)
		if h.target is Bot:
			h.target.on_shot(h.point, blaster)
		elif h.target == null and i < 3:
			Fx.instance.spark(h.point, COLORS[Weapon.SCATTER])
	Sfx.play_at(&"thump", muzzle, -2.0, 1.5)
	blaster.pulse(0.9, 0.09)
	game.player.kick(0.8)


# --- Black hole ---------------------------------------------------------------

func _open_hole(blaster: Blaster, hit: Targeting.Hit) -> void:
	if _hole_t >= 0.0 or _hole_cooldown > 0.0:
		return
	# In the air along the aim, short of whatever the beam hit.
	var reach := clampf(hit.distance - 0.5, 1.6, 4.0)
	_hole.global_position = blaster.aim_origin() + blaster.aim_dir() * reach
	_hole_t = 0.0
	_hole_blaster = blaster
	swallowed = 0
	_hole.visible = true
	_hole_dust.restart()
	_hole_dust.emitting = true
	Sfx.play_at(&"expand", _hole.global_position, -3.0, 1.5)
	Sfx.play_at(&"whoosh", _hole.global_position, 0.0, 0.6)
	game.dome.ripple(_hole.global_position, Palette.PURPLE, 1.5)
	Juice.instance.shock(Palette.PURPLE, 0.5)
	_update_hole(0.0)


func _close_hole() -> void:
	_hole_t = -1.0
	_hole.visible = false
	_hole_dust.emitting = false
	for g in _ghosts:
		g.active = false
		g.model.visible = false


func _update_hole(delta: float) -> void:
	_hole_cooldown = maxf(_hole_cooldown - delta, 0.0)
	if _hole_t < 0.0:
		return
	_hole_t += delta
	var pos := _hole.global_position
	# Swells open with a little overshoot, and throbs as it feeds.
	var x := clampf(_hole_t / 0.3, 0.0, 1.0) - 1.0
	var open := maxf(0.001, 1.0 + 2.7 * x * x * x + 1.7 * x * x)
	var s := open * (1.0 + 0.05 * sin(_hole_t * 17.0))
	_hole_swirl.scale = Vector3.ONE * HOLE_SIZE * s
	_hole_core.scale = Vector3.ONE * HOLE_SIZE * 0.27 * s
	_hole_halo.scale = Vector3.ONE * HOLE_SIZE * 1.7 * s
	_hole_swirl.set_instance_shader_parameter("power", clampf(_hole_t / 0.2, 0.0, 1.0))

	if _hole_t < HOLE_TIME:
		for b in out_bots():
			if b.head_global().distance_to(pos) < HOLE_RANGE:
				_capture(b)
	var busy := false
	for g in _ghosts:
		if g.active:
			_update_ghost(g, delta, pos)
			busy = true
	if _hole_t >= HOLE_TIME and not busy:
		_burst(pos)


## Pulls a bot out of its hatch: a flying stand-in takes its place.
func _capture(bot: Bot) -> void:
	var g: Ghost = null
	for candidate in _ghosts:
		if not candidate.active:
			g = candidate
			break
	if g == null:
		return
	g.active = true
	g.t = 0.0
	g.from = bot.head_global()
	g.delay = 0.05 + 0.04 * g.from.distance_to(_hole.global_position)
	g.size = Bot.BOT_SCALE
	g.color = BotModel.eye_color_for(bot.kind)
	g.model.set_kind(bot.kind)
	g.model.set_face(BotModel.FACE_SURPRISED)
	g.model.set_body_visible(false)
	g.model.global_transform = bot.model.global_transform
	g.model.visible = true
	bot.vanish()


func _update_ghost(g: Ghost, delta: float, hole_pos: Vector3) -> void:
	if g.delay > 0.0:
		# Hangs at the hatch for a beat, shaking, before it loses its grip.
		g.delay -= delta
		g.model.global_position = g.from + Fx._random_dir() * 0.02
		return
	g.t += delta / 0.8
	if g.t >= 1.0:
		g.active = false
		g.model.visible = false
		swallowed += 1
		zapped += 1
		Sfx.play_at(&"orb", hole_pos, -2.0, Sfx.ladder_pitch(swallowed))
		Fx.instance.spark(hole_pos, g.color)
		if _hole_blaster:
			_hole_blaster.pulse(0.3, 0.03)
		return
	# Spirals in around the line of sight, so the player sees the whole swirl.
	var k := g.t * g.t
	var axis := (head() - hole_pos).normalized()
	var arm := (g.from - hole_pos).rotated(axis, k * 7.0) * (1.0 - k)
	g.model.global_position = hole_pos + arm
	g.model.scale = Vector3.ONE * g.size * (1.0 - 0.85 * k)
	g.model.head.rotate_object_local(Vector3.BACK, delta * 14.0)
	if g.t > 0.35:
		g.model.set_face(BotModel.FACE_DIZZY)


func _burst(pos: Vector3) -> void:
	var count := swallowed
	_close_hole()
	_hole_cooldown = HOLE_COOLDOWN
	var big := clampf(float(count) / 6.0, 0.0, 1.0)
	Fx.instance.explode(pos, Palette.PURPLE, 1.4 + 1.0 * big)
	Fx.instance.explode(pos, Palette.CYAN, 0.9 + 0.6 * big)
	Fx.instance.ring(pos, Color.WHITE, 4.0 + 3.0 * big, 0.55)
	Fx.instance.ring(GameManager.FLOOR_CENTER, Palette.PURPLE, 9.0, 0.8, Vector3.UP)
	game.dome.ripple(pos, Palette.PURPLE, 1.2 + big)
	game.dome.boost = maxf(game.dome.boost, 0.4 + 0.5 * big)
	Juice.instance.shock(Palette.PURPLE, 0.5 + 0.5 * big)
	Sfx.play_at(&"bomb", pos, -5.0, 1.35)
	game.player.pulse_all(0.5 + 0.5 * big, 0.2)
	game.player.kick(1.0 + 1.5 * big)
	if count > 0:
		Fx.instance.confetti(pos, Vector3.UP, Color(0.0, 0.0, 0.0, 0.0), 0.7 + 0.5 * big)
		Fx.instance.popup(pos + Vector3.UP * 0.5, "SWALLOWED x%d" % count, Palette.PURPLE.lerp(Palette.GOLD, big), 1.1 + 0.5 * big, 1.3)
		Sfx.play(&"combo", -4.0, 0.8 + 0.4 * big)
		Juice.instance.hitstop(0.2, 0.06 + 0.1 * big)
