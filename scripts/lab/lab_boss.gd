class_name LabBoss
extends Experiment
## Prototype: a boss fight. MEGA-MOLE is a bot the size of a house that pops
## out of the ground outside the dome, like the biggest mole of all.
##
## It hides inside a force field fed by power cells: ordinary bots in the
## hatches nearest to it, each joined to it by a beam. Zap every cell and the
## field drops, the boss is stunned, and for a few seconds every shot on it
## counts. Then it ducks and comes up somewhere else, angrier. While shielded
## it spits energy orbs that have to be shot down, and from the second stage
## it plants bombs among the cells.
##
## Nothing here can be lost; the score is how fast you bring it down.
## Tries out the "boss fights" idea (docs/ideas.md).

enum Phase { HIDDEN, RISING, SHIELDED, STUNNED, DUCKING, DYING, DEAD }

const SIZE := 9.5 ## Times a normal bot.
const DISTANCE := 13.0 ## Metres from the middle of the dome.
const UP_Y := 4.3 ## Height of the middle of its head when it is up...
const DOWN_Y := -8.5 ## ...and when it is underground, antenna and all.
const HEAD_RADIUS := 0.29 * SIZE
const BUBBLE_RADIUS := 0.5 * SIZE
const STAGES := 3
const HITS_PER_STAGE := 10
const STUN_TIME := 5.0
const RISE_TIME := 1.1
const DUCK_TIME := 0.7
const CELLS: Array[int] = [3, 4, 5] ## Power cells per stage.
const BOMBS: Array[int] = [0, 1, 2] ## Bombs planted among them.
const ORB_INTERVAL: Array[float] = [3.4, 2.7, 2.1]
const ORB_SPEED: Array[float] = [3.2, 3.8, 4.4]
const MAX_TETHERS := 7
const HP_WIDTH := 5.0 ## Metres: the health bar over its head.
const ZAP_RADIUS := 0.45 ## An orb this close to the player's head lands.

## The part of the boss that lasers hit: its force field, or its head.
class BossTarget:
	extends Shootable
	var boss: LabBoss

	func is_target_active() -> bool:
		return boss.phase == LabBoss.Phase.SHIELDED or boss.phase == LabBoss.Phase.STUNNED

	func ray_test(origin: Vector3, dir: Vector3) -> float:
		var r := LabBoss.BUBBLE_RADIUS if boss.phase == LabBoss.Phase.SHIELDED else LabBoss.HEAD_RADIUS
		return Shootable.ray_sphere(origin, dir, global_position, r)

	func on_shot(point: Vector3, blaster: Blaster) -> void:
		boss._on_boss_shot(point, blaster)

var phase := Phase.HIDDEN
var stage := 0
var hp := STAGES * HITS_PER_STAGE
var elapsed := 0.0
var best_time := 0.0 ## Fastest win since the game started; 0 = none yet.
## How far round from straight ahead it may come up, in radians. PI lets it go
## anywhere, which is what the lab does. A campaign stage keeps it in front.
var roam := PI
var cells: Array[Bot] = []

var _t := 0.0 ## Seconds in the current phase.
var _azimuth := 0.0
var _stage_hits := 0
var _orb_timer := 0.0
var _taunt := 0.0
var _flash := 0.0
var _squash := 0.0
var _shield_note := 0.0
var _boom_timer := 0.0
var _fireworks := 0
var _firework_timer := 0.0
var _finale_done := false
var _boss: Node3D
var _model: BotModel
var _target: BossTarget
var _bubble: MeshInstance3D
var _bubble_flash := 0.0
var _bubble_power := 0.0
var _hp_fill: MeshInstance3D
var _hp_root: Node3D
var _burrow: MeshInstance3D
var _tethers: Array[MeshInstance3D] = []


func _init() -> void:
	title = "MEGA-MOLE"
	blurb = "A boss fight. Zap its power cells to drop the shield, then let it have it."
	hint = "ZAP THE POWER CELLS"
	color = Palette.MAGENTA


func build() -> void:
	_boss = Node3D.new()
	_boss.name = "Boss"
	add_child(_boss)
	_model = BotModel.new(BotModel.Kind.BOMB)
	_model.scale = Vector3.ONE * SIZE
	_model.set_body_visible(false)
	_boss.add_child(_model)
	_build_crown()
	# The player's head light cannot reach out here, so the boss brings its own.
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.0, -6.0)
	light.light_color = Color(1.0, 0.85, 0.95)
	light.light_energy = 3.0
	light.omni_range = 13.0
	light.omni_attenuation = 0.5
	light.shadow_enabled = false
	light.light_cull_mask = BotModel.BOT_LAYER
	_boss.add_child(light)

	_bubble = Mat.add_mesh(_boss, Mat.sphere(BUBBLE_RADIUS, -1.0, 48, 24), Mat.shader_material("res://shaders/lab_bubble.gdshader"))
	_target = BossTarget.new()
	_target.boss = self
	_boss.add_child(_target)

	# Health bar floating over the crown.
	_hp_root = Node3D.new()
	_hp_root.position = Vector3(0.0, 0.62 * SIZE, 0.0)
	_boss.add_child(_hp_root)
	Mat.add_mesh(_hp_root, Mat.box(Vector3(HP_WIDTH + 0.12, 0.38, 0.05)), Mat.neon(Color(0.12, 0.02, 0.1), 1.0))
	_hp_fill = Mat.add_mesh(_hp_root, Mat.box(Vector3(HP_WIDTH, 0.26, 0.08)), Mat.neon(Palette.MAGENTA, 2.6))
	for i in range(1, STAGES):
		var x := HP_WIDTH * (float(i) / float(STAGES) - 0.5)
		Mat.add_mesh(_hp_root, Mat.box(Vector3(0.05, 0.44, 0.1)), Mat.neon(Color.WHITE, 1.5), Vector3(x, 0.0, 0.0))

	# The hole it comes out of.
	_burrow = Mat.add_mesh(self, Mat.torus(0.4 * SIZE, 0.44 * SIZE, 64, 8), Mat.neon(Palette.MAGENTA, 2.4))
	_burrow.scale = Vector3(1.0, 0.25, 1.0)

	# Beams from the power cells to the force field, with a pulse running up each.
	var tether_mat := Mat.shader_material("res://shaders/beam.gdshader", {"energy": 1.6, "core_power": 3.0, "slug": 2.5})
	var tether_mesh := Mat.cylinder(1.0, 1.0, 1.0, 8, false)
	for i in MAX_TETHERS:
		var t := Mat.add_mesh(self, tether_mesh, tether_mat)
		t.top_level = true
		t.visible = false
		_tethers.append(t)


## Every king needs one.
func _build_crown() -> void:
	var gold := Mat.pbr(Color(1.0, 0.74, 0.25), 1.0, 0.25, Color(1.0, 0.6, 0.1), 0.5)
	var top := BotModel.HEAD_RADIUS * 0.93
	var band := Mat.add_mesh(_model.head, Mat.torus(0.13, 0.17, 32, 8), gold, Vector3(0.0, top - 0.035, 0.02))
	band.scale = Vector3(1.0, 1.6, 1.0)
	for i in 6:
		var a := TAU * float(i) / 6.0
		Mat.add_mesh(_model.head, Mat.cylinder(0.0, 0.034, 0.11, 8), gold, Vector3(sin(a) * 0.15, top + 0.04, 0.02 + cos(a) * 0.15))
		Mat.add_mesh(_model.head, Mat.sphere(0.016, -1.0, 8, 4), Mat.neon(Palette.RED, 3.0), Vector3(sin(a) * 0.15, top + 0.1, 0.02 + cos(a) * 0.15))
	BotModel._put_on_bot_layer(_model)


func set_stage(p_stage: Stage) -> void:
	roam = deg_to_rad(p_stage.boss_roam) if p_stage else PI


func begin() -> void:
	stage = 0
	hp = STAGES * HITS_PER_STAGE
	elapsed = 0.0
	_stage_hits = 0
	_azimuth = 0.0
	_fireworks = 0
	_flash = 0.0
	_squash = 0.0
	_taunt = 0.0
	cells.clear()
	_model.head.rotation = Vector3.ZERO
	_enter(Phase.HIDDEN)
	_t = -0.9 # A moment for the title before the ground opens.


func end() -> void:
	cells.clear()
	_fireworks = 0
	for t in _tethers:
		t.visible = false


func _enter(p: Phase) -> void:
	phase = p
	_t = 0.0
	match p:
		Phase.HIDDEN:
			_boss.visible = false
			_burrow.visible = false
			_place(DOWN_Y)
		Phase.RISING:
			_boss.visible = true
			_burrow.visible = true
			_bubble_power = 0.0
			_place(DOWN_Y)
			var ground := _ground()
			Sfx.play_at(&"expand", ground, 6.0, 0.7)
			Sfx.play_at(&"bomb", ground, -2.0, 0.7)
			Fx.instance.ring(ground, Palette.MAGENTA, 14.0, 0.9, Vector3.UP)
			Juice.instance.shock(Palette.MAGENTA, 0.9)
			game.dome.ripple(game.dome.global_transform * Vector3(0.0, -0.6, 0.0), Palette.MAGENTA, 1.5)
			game.player.pulse_pattern_all([Vector3(0.0, 0.5, 0.2), Vector3(0.25, 0.8, 0.3)])
			if stage == 0 and _stage_hits == 0:
				say("MEGA-MOLE!", "ZAP ITS POWER CELLS", 1.6)
		Phase.SHIELDED:
			_orb_timer = ORB_INTERVAL[stage] * 0.8
			_spawn_cells()
		Phase.STUNNED:
			Sfx.play(&"combo_lost", -1.0, 0.8)
			Sfx.play_at(&"armor", _boss.global_position, 6.0, 0.6)
			Fx.instance.ring(_boss.global_position, Palette.MAGENTA, BUBBLE_RADIUS * 3.0, 0.5)
			Juice.instance.shock(Palette.GOLD, 0.8)
			Juice.instance.hitstop(0.25, 0.12)
			say("SHIELD DOWN!", "BLAST IT!", 1.0, Palette.GOLD)
			game.player.pulse_all(0.6, 0.15)
			for orb in lab.active_orbs():
				orb.kill(true)
		Phase.DUCKING:
			_clear_cells()
			Sfx.play_at(&"escape", _boss.global_position, 6.0, 0.5)
		Phase.DYING:
			_clear_cells()
			_boom_timer = 0.0
			_finale_done = false
			Sfx.duck_music()
			Juice.instance.hitstop(0.12, 0.5, true)
			say("KABOOM!", "", 1.0, Palette.GOLD)
		Phase.DEAD:
			_boss.visible = false
			_burrow.visible = false
			var new_best := best_time <= 0.0 or elapsed < best_time
			if new_best:
				best_time = elapsed
				Sfx.play(&"new_best", 0.0)
			say("MEGA-MOLE DEFEATED!", "TIME %s%s" % [format_time(elapsed), "   NEW BEST!" if new_best else "   BEST %s" % format_time(best_time)], 4.0, Palette.GOLD)
			lab.show_again("AGAIN", begin)
			completed.emit(elapsed)


func tick(delta: float) -> void:
	_t += delta
	_flash = maxf(_flash - delta * 5.0, 0.0)
	_squash = maxf(_squash - delta * 6.0, 0.0)
	_taunt = maxf(_taunt - delta, 0.0)
	_shield_note = maxf(_shield_note - delta, 0.0)
	_bubble_flash = maxf(_bubble_flash - delta * 4.0, 0.0)
	if phase != Phase.DEAD and phase != Phase.DYING:
		elapsed += delta
	match phase:
		Phase.HIDDEN:
			if _t >= 0.8:
				_enter(Phase.RISING)
		Phase.RISING:
			var x := clampf(_t / RISE_TIME, 0.0, 1.0) - 1.0
			_place(lerpf(DOWN_Y, UP_Y, 1.0 + 2.2 * x * x * x + 1.2 * x * x))
			if _t >= RISE_TIME:
				_enter(Phase.SHIELDED)
		Phase.SHIELDED:
			_place(UP_Y + sin(_t * 1.3) * 0.15)
			_update_orbs(delta)
			if cells.is_empty() and _t > 0.5:
				_enter(Phase.STUNNED)
		Phase.STUNNED:
			_place(UP_Y - 0.3 + sin(_t * 9.0) * 0.06)
			if _t >= STUN_TIME:
				say("IT'S BACK UP!", "", 0.8)
				_enter(Phase.DUCKING)
		Phase.DUCKING:
			var k := clampf(_t / DUCK_TIME, 0.0, 1.0)
			_place(lerpf(UP_Y, DOWN_Y, k * k))
			if _t >= DUCK_TIME:
				if roam >= PI:
					# Comes up somewhere else: far enough round that you have to turn.
					_azimuth = wrapf(_azimuth + (1.0 if randf() < 0.5 else -1.0) * randf_range(1.1, 2.3), -PI, PI)
				else:
					# Kept in front: it swaps sides instead.
					var side := -signf(_azimuth) if absf(_azimuth) > 0.01 else (1.0 if randf() < 0.5 else -1.0)
					_azimuth = side * randf_range(0.5, 1.0) * roam
				_enter(Phase.HIDDEN)
		Phase.DYING:
			_update_dying(delta)
	_update_look()
	_update_tethers()
	_update_fireworks(delta)
	_bubble_power = move_toward(_bubble_power, 1.0 if phase == Phase.SHIELDED else 0.0, delta * 5.0)
	_bubble.visible = _bubble_power > 0.01
	_bubble.set_instance_shader_parameter("power", _bubble_power)
	_bubble.set_instance_shader_parameter("flash", _bubble_flash)
	_hp_fill.scale.x = maxf(float(hp) / float(STAGES * HITS_PER_STAGE), 0.001)
	# The boss faces the player, so its +X is the player's left: the bar
	# empties from the right, as the player sees it.
	_hp_fill.position.x = HP_WIDTH * 0.5 * (1.0 - _hp_fill.scale.x)
	_hp_root.visible = phase != Phase.DYING
	lab.heat = 1.0 if phase == Phase.STUNNED else 0.25 * float(stage)
	lab.display_main = "HP %d" % hp if phase != Phase.DEAD else "WIN!"
	lab.display_sub = format_time(elapsed)


## Spot on the ground the boss comes out of.
func _ground() -> Vector3:
	var c := center()
	var d := Dome.dir_from(0.0, _azimuth)
	return Vector3(c.x + d.x * DISTANCE, 0.04, c.z + d.z * DISTANCE)


## Puts the boss at [param y] (relative to the dome), turned to the player.
func _place(y: float) -> void:
	var c := center()
	var ground := _ground()
	var pos := Vector3(ground.x, c.y - Palette.HEAD_CENTER.y + y, ground.z)
	_boss.global_transform = Transform3D(Basis.looking_at(c - pos, Vector3.UP), pos)
	_burrow.global_position = ground


func _update_look() -> void:
	var face := BotModel.FACE_ANGRY
	var head_rot := Vector3(0.0, sin(_t * 0.7) * 0.08, sin(_t * 1.1) * 0.04)
	match phase:
		Phase.STUNNED, Phase.DYING:
			face = BotModel.FACE_DIZZY
			head_rot = Vector3(sin(_t * 5.0) * 0.1, sin(_t * 3.1) * 0.25, sin(_t * 4.3) * 0.2)
		Phase.DUCKING:
			face = BotModel.FACE_SURPRISED
		_:
			if _taunt > 0.0:
				face = BotModel.FACE_HAPPY
	if _flash > 0.5:
		face = BotModel.FACE_SURPRISED
	_model.set_face(face)
	_model.set_flash(_flash)
	_model.head.rotation = head_rot
	var s := SIZE * (1.0 + 0.05 * _squash)
	_model.scale = Vector3(s * (1.0 + 0.06 * _squash), s * (1.0 - 0.08 * _squash), s)
	# Its eyes follow whatever you are pointing at it.
	var local := _model.head.global_transform.affine_inverse() * game.player.blasters[0].aim_point()
	_model.set_look((Vector2(local.x, local.y) * 3.0 / maxf(absf(local.z), 0.3)).limit_length(1.0))


# --- Power cells --------------------------------------------------------------

func _spawn_cells() -> void:
	cells.clear()
	var want := CELLS[stage]
	var bombs := BOMBS[stage]
	for i in want + bombs:
		# Near the boss first; further round the dome if that part is full.
		var h := pick_hatch(PI, 2, _azimuth, 0.95)
		if h == null:
			h = pick_hatch(PI, 2, _azimuth, 1.6)
		if h == null:
			continue
		var is_bomb := i >= want
		var kind := BotModel.Kind.BOMB if is_bomb else (BotModel.Kind.ARMORED if stage > 0 and i % 2 == 1 else BotModel.Kind.NORMAL)
		game.spawn_bot(h, kind, 1.0e6, 0.25 + 0.08 * float(i))
		if h.bot and not is_bomb:
			cells.append(h.bot)


func _clear_cells() -> void:
	cells.clear()
	for b in game.bots:
		b.force_hide()


func on_bot_destroyed(bot: Bot, _blaster: Blaster) -> void:
	if phase != Phase.SHIELDED:
		return
	if bot.kind == BotModel.Kind.BOMB:
		# The blast recharges the field: a fresh cell appears.
		Fx.instance.popup(bot.head_global() + Vector3.UP * 0.8, "RECHARGED!", Palette.RED, 1.1)
		_taunt = 1.2
		var h := pick_hatch(PI, 2, _azimuth, 1.6)
		if h:
			game.spawn_bot(h, BotModel.Kind.NORMAL, 1.0e6, 0.3)
			if h.bot:
				cells.append(h.bot)
		return
	if cells.has(bot):
		cells.erase(bot)
		var pos := bot.head_global()
		lab.bolt(pos, _field_point(pos), Palette.GOLD, 0.25, 0.5)
		_bubble_flash = 1.0
		Sfx.play_at(&"armor", _boss.global_position, 2.0, 0.8 + 0.15 * float(CELLS[stage] - cells.size()))
		if not cells.is_empty():
			Fx.instance.popup(pos + Vector3.UP * 0.8, "%d TO GO" % cells.size(), Palette.GOLD, 0.9)


## Where a line from [param from] to the boss meets its force field.
func _field_point(from: Vector3) -> Vector3:
	var c := _boss.global_position
	return c + (from - c).normalized() * BUBBLE_RADIUS


func _update_tethers() -> void:
	for i in _tethers.size():
		var t := _tethers[i]
		if phase != Phase.SHIELDED or i >= cells.size() or not cells[i].is_out():
			t.visible = false
			continue
		var from := cells[i].head_global()
		var to := _field_point(from)
		t.visible = true
		Blaster._orient_cylinder(t, from, to, 0.03)
		t.set_instance_shader_parameter("beam_color", Color(1.0, 0.3, 0.8, 0.55))
		t.set_instance_shader_parameter("age", fmod(_t * 0.9 + float(i) * 0.31, 1.0))
		t.set_instance_shader_parameter("beam_length", from.distance_to(to))


# --- Its attacks --------------------------------------------------------------

func _update_orbs(delta: float) -> void:
	_orb_timer -= delta
	if _orb_timer <= 0.0:
		_orb_timer = ORB_INTERVAL[stage] * randf_range(0.8, 1.2)
		var from := _boss.global_position + (head() - _boss.global_position).normalized() * (BUBBLE_RADIUS + 0.3)
		if lab.launch_orb(from, head(), ORB_SPEED[stage], Palette.MAGENTA, false, 0.3):
			_taunt = 0.7
			_squash = 1.0
			Sfx.play_at(&"shot", from, 8.0, 0.45)
	for orb in lab.active_orbs():
		if orb.global_position.distance_to(head()) < ZAP_RADIUS:
			orb.kill(true)
			_zapped()
		elif orb.velocity.dot(head() - orb.global_position) < 0.0:
			orb.fade()


## An orb got through. Nothing is lost but time: the field gets a new cell.
func _zapped() -> void:
	game.alarm(0.8)
	Juice.instance.shock(Palette.RED, 0.8)
	Sfx.play(&"life_lost", -4.0)
	game.player.pulse_all(1.0, 0.3)
	game.player.kick(2.0)
	say("ZAPPED!", "SHOOT THE ORBS DOWN", 0.9, Palette.RED)
	var h := pick_hatch(PI, 2, _azimuth, 1.6)
	if h and cells.size() < MAX_TETHERS:
		game.spawn_bot(h, BotModel.Kind.NORMAL, 1.0e6, 0.3)
		if h.bot:
			cells.append(h.bot)


func on_orb_shot(orb: LabOrb, _blaster: Blaster) -> void:
	Fx.instance.popup(orb.global_position + Vector3.UP * 0.3, "NICE!", Palette.CYAN, 0.8, 0.6)


# --- Shooting the boss --------------------------------------------------------

func _on_boss_shot(point: Vector3, blaster: Blaster) -> void:
	if phase == Phase.SHIELDED:
		_bubble_flash = 1.0
		_taunt = 0.6
		Sfx.play_at(&"tink", point, 4.0, 0.6)
		Fx.instance.spark(point, Palette.MAGENTA)
		if _shield_note <= 0.0:
			_shield_note = 1.5
			Fx.instance.popup(point.lerp(head(), 0.55), "SHIELDED!", Palette.MAGENTA, 1.0, 0.8)
		return
	if phase != Phase.STUNNED:
		return
	hp -= 1
	_stage_hits += 1
	_flash = 1.0
	_squash = 1.0
	Fx.instance.spark(point, Palette.GOLD)
	Fx.instance.ring(point, Palette.GOLD, 2.5, 0.25)
	Sfx.play_at(&"hit", point, 6.0, Sfx.ladder_pitch(_stage_hits - 1))
	Sfx.play_at(&"thump", point, 6.0, 0.7)
	if blaster:
		blaster.pulse(0.8, 0.07)
		Fx.instance.orbs(point.lerp(head(), 0.6), blaster.screen, Palette.GOLD, 2, blaster.absorb)
	if hp <= 0:
		hp = 0
		_enter(Phase.DYING)
	elif _stage_hits >= HITS_PER_STAGE:
		_stage_hits = 0
		stage = mini(stage + 1, STAGES - 1)
		Juice.instance.hitstop(0.2, 0.15)
		Fx.instance.popup(point.lerp(head(), 0.55) + Vector3.UP * 0.5, "OUCH!", Palette.GOLD, 1.6, 1.0)
		say("STAGE %d" % (stage + 1), "IT'S GETTING ANGRY", 1.0)
		_enter(Phase.DUCKING)


# --- The end ------------------------------------------------------------------

func _update_dying(delta: float) -> void:
	_place(UP_Y - 0.3 - maxf(_t - 2.4, 0.0) * 9.0)
	_boss.global_position += Fx._random_dir() * 0.12
	_model.head.rotate_object_local(Vector3.UP, delta * _t * 2.0)
	_boom_timer -= delta
	if _t < 2.4 and _boom_timer <= 0.0:
		_boom_timer = 0.17
		var at := _boss.global_position + Fx._random_dir() * HEAD_RADIUS
		var colors: Array[Color] = [Palette.RED, Palette.ORANGE, Palette.GOLD, Palette.MAGENTA]
		Fx.instance.explode(at, colors[randi() % colors.size()], randf_range(2.0, 3.2))
		Sfx.play_at(&"hit", at, 8.0, randf_range(0.6, 0.9))
		_flash = 1.0
		game.player.pulse_all(0.5, 0.05)
	if _t >= 2.4 and not _finale_done:
		# The big one.
		_finale_done = true
		var pos := _boss.global_position + Vector3.UP * 2.0
		Fx.instance.firework(pos, Palette.GOLD, 2.2)
		Sfx.play_at(&"bomb", pos, 10.0, 0.8)
		Juice.instance.shock(Palette.GOLD, 1.0)
		Juice.instance.hitstop(0.25, 0.3, true)
		Fx.instance.ring(_ground(), Palette.GOLD, 20.0, 1.0, Vector3.UP)
		Fx.instance.confetti(GameManager.FLOOR_CENTER + Vector3(0.0, 0.3, -1.6).rotated(Vector3.UP, -_azimuth), Vector3.UP, Color(0.0, 0.0, 0.0, 0.0), 1.3)
		game.dome.ripple(game.dome.global_transform * Dome.apex_point(), Palette.GOLD, 2.0)
		game.dome.boost = 1.0
		game.player.pulse_pattern_all([Vector3(0.0, 1.0, 0.3), Vector3(0.35, 0.6, 0.2)])
		game.player.kick(3.0)
		_fireworks = 6
		_firework_timer = 0.3
	if _t >= 3.4:
		_enter(Phase.DEAD)


func _update_fireworks(delta: float) -> void:
	if _fireworks <= 0:
		return
	_firework_timer -= delta
	if _firework_timer > 0.0:
		return
	_fireworks -= 1
	_firework_timer = randf_range(0.25, 0.45)
	var pos := center() + Dome.dir_from(randf_range(0.3, 0.7), _azimuth + randf_range(-0.8, 0.8)) * randf_range(13.0, 18.0)
	var colors: Array[Color] = [Palette.CYAN, Palette.MAGENTA, Palette.GOLD, Palette.GREEN, Palette.PURPLE]
	Fx.instance.firework(pos, colors[randi() % colors.size()], randf_range(0.9, 1.4))
