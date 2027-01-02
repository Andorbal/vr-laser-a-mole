class_name Lab
extends Node3D
## The Experimental Lab: a place to try out mechanics that are not (yet, or
## ever) part of the game. It owns a list of prototypes (Experiment), runs one
## at a time while the GameManager is in its LAB state, and gives them a few
## shared toys: beams and lightning bolts, energy orbs, and an AGAIN button.
##
## Getting out is always the same: shoot EXIT twice, or press the pause button.
##
## To add a prototype, write an Experiment subclass and list it in _create().

signal exit_requested
signal completed(experiment: Experiment, value: float) ## See Experiment.completed.

const EXIT_CONFIRM_TIME := 3.0 ## Seconds the EXIT button stays armed.
const EXIT_HEIGHT := 0.34 ## Metres above the floor, whatever the player's height.
const BEAMS := 48
const ORBS := 10

class Beam:
	var mesh: MeshInstance3D
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var radius := 0.012
	var color := Color.WHITE
	var age := 99.0
	var life := 0.14

var game: GameManager
var experiments: Array[Experiment] = []
var current: Experiment
## The campaign stage the current prototype is running as, or null. The game
## shows that stage's results at the end, so nothing here offers AGAIN.
var stage: Stage
var heat := 0.0 ## 0..1: how hot the arena glows (the game's combo heat).
var display_main := "" ## Text for the screens on the blasters.
var display_sub := ""
var orbs: Array[LabOrb] = []

var _ui: Node3D
var _exit: Button3D
var _exit_armed := 0.0
var _again: Button3D
var _again_action := Callable()
var _beams: Array[Beam] = []
var _next_beam := 0


## The prototypes, in the order their cards appear on the menu.
static func _create() -> Array[Experiment]:
	var list: Array[Experiment] = [
		LabBoss.new(),
		LabSerpent.new(),
		LabDodge.new(),
		LabArsenal.new(),
		LabChoir.new(),
	]
	return list


func setup(p_game: GameManager) -> void:
	game = p_game
	_build_ui()
	_build_pools()
	for e in _create():
		e.lab = self
		e.game = game
		e.name = (e.get_script() as Script).get_global_name()
		add_child(e)
		e.build()
		e.completed.connect(func(value: float) -> void: completed.emit(e, value))
		_set_running(e, false)
		experiments.append(e)
	_watch_bots(game.bots)
	for blaster in game.player.blasters:
		blaster.fired.connect(_on_fired)


## What the menu needs to draw a card for each prototype.
func menu_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in experiments:
		out.append({"title": e.title, "blurb": e.blurb, "color": e.color})
	return out


## Index of the boss fight, which the campaign uses for its finales.
func boss_index() -> int:
	for i in experiments.size():
		if experiments[i] is LabBoss:
			return i
	return -1


## [param p_stage]: the campaign stage this run is, if any (see [member stage]).
func start(index: int, p_stage: Stage = null) -> void:
	stop()
	current = experiments[clampi(index, 0, experiments.size() - 1)]
	stage = p_stage
	current.set_stage(p_stage)
	# The dome slides to the player's head height, so everything here does too.
	position.y = game.dome.position.y
	# Except EXIT, which sits just above the floor: for a short player the
	# slide would take it under.
	_exit.position.y = EXIT_HEIGHT - position.y
	heat = 0.0
	display_main = current.title
	display_sub = ""
	_disarm_exit()
	hide_again()
	_set_running(_ui, true)
	_exit.pop_in(0.3)
	_set_running(current, true)
	if current.wants_music:
		Sfx.play_music(&"music_game")
	else:
		Sfx.stop_music()
	game.announcer.announce(current.title, current.color, 1.8, current.hint)
	Sfx.play(&"go", -2.0)
	Juice.instance.shock(current.color, 0.8)
	Fx.instance.ring(GameManager.FLOOR_CENTER, current.color, 8.0, 0.7, Vector3.UP)
	game.dome.boost = maxf(game.dome.boost, 0.6)
	current.begin()


func stop() -> void:
	if current == null:
		return
	current.end()
	_set_running(current, false)
	current = null
	stage = null
	for orb in orbs:
		orb.kill()
	for b in _beams:
		b.age = 99.0
		b.mesh.visible = false
	hide_again()
	_set_running(_ui, false)
	heat = 0.0
	# Prototypes may hide these; nothing else ever does.
	game.hud.visible = true
	game.radar.visible = true


## Makes sure the game has at least [param count] bots (see
## GameManager.grow_bot_pool) and listens to the new ones.
func need_bots(count: int) -> void:
	_watch_bots(game.grow_bot_pool(count))


# --- Shared toys --------------------------------------------------------------

## A straight flash of light from [param from] to [param to].
func beam(from: Vector3, to: Vector3, beam_color: Color, radius := 0.012, life := 0.14) -> void:
	var b := _beams[_next_beam]
	_next_beam = (_next_beam + 1) % _beams.size()
	b.from = from
	b.to = to
	b.radius = radius
	b.color = beam_color
	b.age = 0.0
	b.life = maxf(life, 0.01)


## A jagged lightning bolt between two points.
func bolt(from: Vector3, to: Vector3, bolt_color: Color, life := 0.2, jag := 0.22) -> void:
	var length := from.distance_to(to)
	var pieces := clampi(roundi(length / 0.5), 2, 6)
	var frame := Mat.basis_y_to(to - from) if length > 0.01 else Basis.IDENTITY
	var prev := from
	for i in range(1, pieces + 1):
		var p := from.lerp(to, float(i) / float(pieces))
		if i < pieces:
			p += (frame.x * randf_range(-1.0, 1.0) + frame.z * randf_range(-1.0, 1.0)) * jag
		beam(prev, p, bolt_color, 0.016, life)
		prev = p
	# A thin, straighter second strand makes it read as electricity.
	beam(from, to, bolt_color.lerp(Color.WHITE, 0.6), 0.006, life * 0.6)


## Throws an energy orb (see LabOrb). Returns null if they are all in flight.
func launch_orb(from: Vector3, to: Vector3, speed: float, orb_color: Color, armored: bool, radius := 0.18) -> LabOrb:
	for orb in orbs:
		if not orb.active:
			orb.launch(from, to, speed, orb_color, armored, radius)
			return orb
	return null


func active_orbs() -> Array[LabOrb]:
	var out: Array[LabOrb] = []
	for orb in orbs:
		if orb.active:
			out.append(orb)
	return out


## Shows a big button in front of the player that calls [param action] when
## shot (AGAIN after a round ends, say). It hides itself once used.
func show_again(text: String, action: Callable) -> void:
	if stage:
		return
	_again.set_text(text)
	_again_action = action
	_again.visible = true
	_again.pop_in(0.1)


func hide_again() -> void:
	_again.visible = false
	_again_action = Callable()


# --- Internals ----------------------------------------------------------------

func _build_ui() -> void:
	_ui = Node3D.new()
	_ui.name = "Ui"
	add_child(_ui)
	# Low in front, tipped up toward the player's face: easy to find, and out
	# of the way of anything worth shooting at.
	_exit = Button3D.new("EXIT", "", Vector2(0.58, 0.2), Palette.RED, 60)
	_exit.name = "Exit"
	_exit.position = Vector3(0.0, EXIT_HEIGHT, -1.35)
	_exit.rotation = Vector3(-0.75, 0.0, 0.0)
	_exit.pressed.connect(_on_exit_pressed)
	_ui.add_child(_exit)
	_again = Button3D.new("AGAIN", "", Vector2(0.7, 0.24), Palette.GREEN, 72)
	_again.name = "Again"
	_again.position = Vector3(0.0, 1.22, -2.2)
	_again.pressed.connect(_on_again_pressed)
	_ui.add_child(_again)
	_set_running(_ui, false)


func _build_pools() -> void:
	var mesh := Mat.cylinder(1.0, 1.0, 1.0, 8, false)
	var mat := Mat.shader_material("res://shaders/beam.gdshader", {"energy": 3.0, "core_power": 4.0})
	for i in BEAMS:
		var b := Beam.new()
		b.mesh = Mat.add_mesh(self, mesh, mat)
		b.mesh.top_level = true
		b.mesh.visible = false
		_beams.append(b)
	for i in ORBS:
		var orb := LabOrb.new()
		orb.name = "Orb%d" % i
		orb.shot_down.connect(_on_orb_shot)
		add_child(orb)
		orbs.append(orb)


static func _set_running(node: Node3D, on: bool) -> void:
	node.visible = on
	node.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _watch_bots(bots: Array[Bot]) -> void:
	for b in bots:
		b.destroyed.connect(_on_bot_destroyed)
		b.escaped.connect(_on_bot_escaped)


## EXIT has to be shot twice, so a stray laser cannot end a boss fight.
func _on_exit_pressed(_b: Button3D) -> void:
	if _exit_armed > 0.0:
		_disarm_exit()
		exit_requested.emit()
		return
	_exit_armed = EXIT_CONFIRM_TIME
	_exit.set_text("SURE?")


func _disarm_exit() -> void:
	_exit_armed = 0.0
	_exit.set_text("EXIT")


func _on_again_pressed(_b: Button3D) -> void:
	var action := _again_action
	hide_again()
	if action.is_valid():
		action.call()


func _on_fired(blaster: Blaster, hit: Targeting.Hit) -> void:
	if current:
		current.on_fired(blaster, hit)


func _on_bot_destroyed(bot: Bot, blaster: Blaster) -> void:
	if current:
		current.on_bot_destroyed(bot, blaster)


func _on_bot_escaped(bot: Bot) -> void:
	if current:
		current.on_bot_escaped(bot)


func _on_orb_shot(orb: LabOrb, blaster: Blaster) -> void:
	if current:
		current.on_orb_shot(orb, blaster)


func _process(delta: float) -> void:
	if current == null:
		return
	if _exit_armed > 0.0:
		# Real time: a slow-motion moment must not hold the button armed.
		_exit_armed -= Juice.real_delta(delta)
		if _exit_armed <= 0.0:
			_disarm_exit()
	current.tick(delta)
	for b in _beams:
		if b.age > b.life:
			continue
		b.age += delta
		var k := 1.0 - b.age / b.life
		if k <= 0.0:
			b.mesh.visible = false
			continue
		b.mesh.visible = true
		Blaster._orient_cylinder(b.mesh, b.from, b.to, b.radius * (0.35 + 0.65 * k))
		b.mesh.set_instance_shader_parameter("beam_color", Color(b.color.r, b.color.g, b.color.b, k))
