class_name LabDodge
extends Experiment
## Prototype: bots that shoot back, and a reason to move your body. Bots pop
## up in front of you, charge for a moment, and spit a slow orb at where your
## head is. Blue orbs can be shot down. Red ones shrug lasers off: lean, step
## or duck out of the way. Zap a bot while it is still charging and it never
## gets its shot off.
##
## Three hits and the round is over. On the desktop, A / D lean and S ducks.
##
## Tries out the "shooter" bot idea (docs/ideas.md).

const SECTOR := 1.45 ## Radians either side of straight ahead that bots use.
const HEARTS := 3
const HIT_RADIUS := 0.27 ## An orb's centre this close to the head is a hit (m).
const GRAZE_RADIUS := 0.55 ## Closer than this without a hit earns a bonus.
const RAMP_TIME := 50.0 ## Seconds to reach full difficulty.
const CHARGE_TIME := 0.7 ## How long the glow builds before a bot fires.
const MAX_SHOOTERS := 4
const SAFE_COLOR := Palette.CYAN
const SPIKE_COLOR := Palette.RED

## A bot that is up and about to fire.
class Shooter:
	var bot: Bot
	var fire_in := 0.0
	var armored := false
	var fired := false
	var glow: MeshInstance3D

var hearts := HEARTS
var score := 0
var best := 0 ## Best score since the game started.
var dodged := 0
var elapsed := 0.0
var over := false

var _shooters: Array[Shooter] = []
var _spawn_timer := 0.0
var _shots := 0
var _hurt := 0.0 ## Seconds of safety after a hit.


func _init() -> void:
	title = "DODGE!"
	blurb = "The bots shoot back. Zap the blue orbs; lean away from the red ones."
	hint = "SHOOT BLUE, DODGE RED"
	color = Palette.ORANGE


func build() -> void:
	var mat := Mat.shader_material("res://shaders/glow_sprite.gdshader", {"energy": 2.6, "sharpness": 4.0, "star": 0.8})
	for i in MAX_SHOOTERS:
		var s := Shooter.new()
		s.glow = Mat.add_mesh(self, Mat.quad(Vector2(1.0, 1.0)), mat)
		s.glow.visible = false
		_shooters.append(s)


func begin() -> void:
	hearts = HEARTS
	score = 0
	dodged = 0
	elapsed = 0.0
	over = false
	_shots = 0
	_hurt = 0.0
	_spawn_timer = 1.6
	for s in _shooters:
		s.bot = null
		s.glow.visible = false
	for orb in lab.orbs:
		orb.kill()
	for b in game.bots:
		b.force_hide()
	# Only the front of the dome is live: nothing comes from behind.
	game.dome.set_sector(SECTOR, false)
	lab.hide_again()


func end() -> void:
	for s in _shooters:
		s.bot = null
		s.glow.visible = false
	game.dome.set_sector(PI, false)


## 0 at the start of a round, 1 once it is as hard as it gets.
func level() -> float:
	return clampf(elapsed / RAMP_TIME, 0.0, 1.0)


func tick(delta: float) -> void:
	lab.display_main = "LIVES %d" % hearts if not over else "ZAPPED"
	lab.display_sub = Menu.format_score(score)
	lab.heat = 0.0 if over else level() * 0.7
	if over:
		return
	elapsed += delta
	_hurt = maxf(_hurt - delta, 0.0)
	_spawn(delta)
	_update_shooters(delta)
	_update_orbs()


func _spawn(delta: float) -> void:
	_spawn_timer -= delta
	if _spawn_timer > 0.0:
		return
	var k := level()
	_spawn_timer = lerpf(2.5, 0.95, k) * randf_range(0.8, 1.2)
	var busy := 0
	var slot: Shooter = null
	for s in _shooters:
		if s.bot:
			busy += 1
		elif slot == null:
			slot = s
	if slot == null or busy >= roundi(lerpf(1.0, float(MAX_SHOOTERS), k)):
		return
	var h := pick_hatch(SECTOR, 2)
	if h == null:
		return
	var pre := 0.4
	game.spawn_bot(h, BotModel.Kind.NORMAL, 0.9 + CHARGE_TIME + 1.0, pre)
	if h.bot == null:
		return
	slot.bot = h.bot
	slot.fire_in = pre + Bot.RISE_TIME + 0.25 + CHARGE_TIME
	slot.fired = false
	# The first two shots of a round show one of each kind.
	slot.armored = randf() < lerpf(0.4, 0.62, k) if _shots >= 2 else _shots == 1
	_shots += 1


func _update_shooters(delta: float) -> void:
	for s in _shooters:
		if s.bot == null:
			continue
		var bot := s.bot
		if bot.state == Bot.State.IDLE or bot.state == Bot.State.DYING or bot.state == Bot.State.RETREAT:
			s.bot = null
			s.glow.visible = false
			continue
		if s.fired:
			continue
		s.fire_in -= delta
		var orb_color := SPIKE_COLOR if s.armored else SAFE_COLOR
		# The charge glow is the tell: its colour says what is coming.
		var charge := 1.0 - clampf(s.fire_in / CHARGE_TIME, 0.0, 1.0)
		var mouth := bot.head_global() + (head() - bot.head_global()).normalized() * 0.42
		s.glow.visible = charge > 0.0
		s.glow.global_position = mouth
		s.glow.scale = Vector3.ONE * (0.15 + 0.75 * charge) * (1.0 + 0.15 * sin(elapsed * 40.0))
		s.glow.set_instance_shader_parameter("tint", orb_color)
		if s.fire_in <= 0.0:
			s.fired = true
			s.glow.visible = false
			var speed := lerpf(1.9, 3.3, level()) * (0.9 if s.armored else 1.0)
			if lab.launch_orb(mouth, head(), speed, orb_color, s.armored, 0.17):
				bot.bounce(-7.0)
				bot.hatch.flash = 1.0
				Sfx.play_at(&"shot", mouth, -1.0, 0.5 if s.armored else 0.7)
				Fx.instance.ring(mouth, orb_color, 0.9, 0.25)


func _update_orbs() -> void:
	var eye := head()
	for orb in lab.active_orbs():
		var to_head := eye - orb.global_position
		var d := to_head.length()
		orb.closest = minf(orb.closest, d)
		if d < HIT_RADIUS and _hurt <= 0.0:
			orb.kill(true)
			_hit()
			if over:
				return
		elif to_head.dot(orb.velocity) < 0.0 and d > 0.7 and orb.is_target_active():
			# It has gone past: that one missed.
			_dodged(orb)
			orb.fade()


func _dodged(orb: LabOrb) -> void:
	dodged += 1
	var graze := orb.closest < GRAZE_RADIUS
	var points := (150 if orb.armored else 50) + (150 if graze else 0)
	score += points
	var fwd := game.player.head_forward()
	var at := head() + fwd * 1.6 + Vector3.DOWN * 0.25
	Fx.instance.popup(at, ("CLOSE ONE!  +%d" if graze else "DODGED  +%d") % points, Palette.GOLD if graze else Palette.GREEN, 0.55 if graze else 0.45, 0.8)
	Sfx.play_at(&"whoosh", orb.global_position, 2.0, 1.6)
	if graze:
		game.player.pulse_all(0.4, 0.05)


func _hit() -> void:
	hearts -= 1
	_hurt = 0.8
	game.alarm()
	Juice.instance.shock(Palette.RED, 0.9)
	Juice.instance.hitstop(0.3, 0.12)
	Sfx.play(&"life_lost", -3.0)
	game.player.pulse_all(1.0, 0.3)
	game.player.kick(2.5)
	if hearts > 0:
		say("OUCH!", "%d LEFT" % hearts, 0.8, Palette.RED)
		return
	hearts = 0
	over = true
	var new_best := score > best
	best = maxi(best, score)
	for orb in lab.orbs:
		orb.kill(true)
	for s in _shooters:
		s.bot = null
		s.glow.visible = false
	for b in game.bots:
		b.force_hide()
	Sfx.play(&"game_over", -1.0)
	if new_best and score > 0:
		Sfx.play(&"new_best", -2.0)
	say("ZAPPED OUT!", "SCORE %s   %s" % [Menu.format_score(score), "NEW BEST!" if new_best else "BEST %s" % Menu.format_score(best)], 4.0, Palette.RED)
	lab.show_again("AGAIN", begin)


func on_orb_shot(orb: LabOrb, _blaster: Blaster) -> void:
	if over:
		return
	score += 75
	Fx.instance.popup(orb.global_position + Vector3.UP * 0.25, "+75", SAFE_COLOR.lerp(Color.WHITE, 0.3), 0.7, 0.7)


func on_bot_destroyed(bot: Bot, _blaster: Blaster) -> void:
	if over:
		return
	for s in _shooters:
		if s.bot == bot:
			if s.fired:
				score += 50
				Fx.instance.popup(bot.head_global() + Vector3.UP * 0.4, "+50", Palette.CYAN, 0.8, 0.7)
			else:
				# Got it before it could fire.
				score += 150
				Fx.instance.popup(bot.head_global() + Vector3.UP * 0.4, "DENIED!  +150", Palette.GOLD, 0.9, 0.9)
				Sfx.play(&"ui_select", -6.0, 1.5)
			s.bot = null
			s.glow.visible = false
			return
