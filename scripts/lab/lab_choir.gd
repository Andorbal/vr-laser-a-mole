class_name LabChoir
extends Experiment
## Prototype: the dome as a musical instrument. Every hatch is a step in a
## loop. Shoot an empty hatch and a bot pops up to stay; a bar of light sweeps
## round the dome, and each bot sings as it passes. Shoot a bot to send it
## home. The sounds come from where the bots are, so the tune circles you.
##
## The four rows are four instruments, bottom to top: drums, bass, voices,
## bells. Every hatch has a fixed note from the same five-note scale, so
## whatever you pick sounds like it belongs together.
##
## The loop is kept when you leave, until the game closes. Nothing to win.

const STEPS := 16 ## Sixteenth notes in the loop, which is one lap of the dome.
const TEMPOS: Array[int] = [90, 110, 130]
const PAD_RADIUS := 0.42

enum Row { DRUMS, BASS, VOICE, BELL }

const ROW_KINDS: Array[BotModel.Kind] = [BotModel.Kind.NORMAL, BotModel.Kind.MEDIC, BotModel.Kind.ARMORED, BotModel.Kind.GOLDEN]
## Which drum each hatch of the bottom row plays, going round from the front.
const DRUMS: Array[StringName] = [
	&"choir_kick", &"choir_hat", &"choir_snare", &"choir_hat", &"choir_kick", &"choir_hat",
	&"choir_snare", &"choir_hat", &"choir_kick", &"choir_hat", &"choir_snare",
]
## Notes for the other rows, in semitones above each sample's own A. All are
## from A minor pentatonic (A C D E G), so any mix of them is in tune.
const BASS_NOTES: Array[int] = [0, 0, 3, 0, 5, 5, 7, 5, 10, 7, 3]
const VOICE_NOTES: Array[int] = [0, 3, 5, 7, 5, 3, 0, -2, -5]
const BELL_NOTES: Array[int] = [0, -5, -2, 0, 3, 7]
## What plays the first time you walk in: [row, hatch] pairs.
const DEMO: Array[Vector2i] = [
	Vector2i(0, 0), Vector2i(0, 4), Vector2i(0, 8), Vector2i(0, 2), Vector2i(0, 6), Vector2i(0, 1), Vector2i(0, 5), Vector2i(0, 9),
	Vector2i(1, 0), Vector2i(1, 4), Vector2i(1, 8),
	Vector2i(2, 0), Vector2i(2, 2), Vector2i(2, 4), Vector2i(2, 6),
	Vector2i(3, 0), Vector2i(3, 3),
]

## The empty hatch itself, as something to shoot.
class Pad:
	extends Shootable
	var choir: LabChoir
	var hatch: Hatch

	func is_target_active() -> bool:
		return hatch.bot == null and hatch.cooldown <= 0.0

	func ray_test(origin: Vector3, dir: Vector3) -> float:
		return Shootable.ray_sphere(origin, dir, global_position, LabChoir.PAD_RADIUS)

	func on_shot(_point: Vector3, blaster: Blaster) -> void:
		choir.place(hatch, blaster)

var pattern: Array[bool] = [] ## Per hatch: is a singer wanted there?
var tempo_index := 1
var notes_played := 0

var _pads: Array[Pad] = []
var _steps: Array[int] = [] ## Per hatch: the step it sings on.
var _beat := 0.0 ## Position in the loop, in steps.
var _last_step := -1
var _restock := 0.0
var _playhead: Node3D
var _pointer: MeshInstance3D
var _tempo_button: Button3D
var _visited := false


func _init() -> void:
	title = "BOT CHOIR"
	blurb = "The dome is a loop machine. Shoot a hatch and its bot sings in time."
	hint = "SHOOT HATCHES TO BUILD A TUNE"
	color = Palette.GOLD
	wants_music = false


func build() -> void:
	var dome := game.dome
	for h in dome.hatches:
		pattern.append(false)
		_steps.append(roundi(wrapf(h.azimuth, 0.0, TAU) / TAU * float(STEPS)) % STEPS)
		var pad := Pad.new()
		pad.choir = self
		pad.hatch = h
		pad.name = "Pad%d" % h.index
		add_child(pad)
		_pads.append(pad)
	_build_playhead()
	var specs: Array[Array] = [["TEMPO", Palette.CYAN, _next_tempo], ["SHUFFLE", Palette.MAGENTA, shuffle], ["CLEAR", Palette.PURPLE, clear]]
	for i in specs.size():
		var b := Button3D.new(specs[i][0], "", Vector2(0.56, 0.2), specs[i][1], 50)
		b.name = String(specs[i][0]).capitalize()
		Menu._face_player(b, Menu._polar(float(i - 1) * 0.34, 2.0, 0.8))
		var action: Callable = specs[i][2]
		b.pressed.connect(func(_b: Button3D) -> void: action.call())
		add_child(b)
		if i == 0:
			_tempo_button = b


## The bar of light that sweeps round the dome, and a marker for it on the
## floor ring, so a glance down shows where the beat is.
func _build_playhead() -> void:
	_playhead = Node3D.new()
	_playhead.name = "Playhead"
	add_child(_playhead)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var pieces := 14
	var prev := Vector3.ZERO
	for i in pieces + 1:
		var elevation := deg_to_rad(lerpf(-20.0, 72.0, float(i) / float(pieces)))
		var p := Dome.dir_from(elevation, 0.0) * (Dome.RADIUS - 0.35)
		if i > 0:
			Dome._add_tube(verts, normals, uvs, colors, indices, prev, p, 0.022, 0.0)
		prev = p
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	Mat.add_mesh(_playhead, mesh, Mat.neon(Color(1.0, 0.9, 0.6), 2.2))
	var marker := Mat.shader_material("res://shaders/glow_sprite.gdshader", {"billboard": false, "energy": 2.4, "sharpness": 2.5})
	_pointer = Mat.add_mesh(self, Mat.quad(Vector2(0.2, 0.55)), marker)
	_pointer.set_instance_shader_parameter("tint", Color(1.0, 0.9, 0.6))


func begin() -> void:
	lab.need_bots(game.dome.hatches.size())
	# A dome full of singers would bury the view in arrows and blips.
	game.hud.visible = false
	game.radar.visible = false
	for pad in _pads:
		pad.global_position = pad.hatch.mouth_global(game.dome)
	_beat = 0.0
	_last_step = -1
	_restock = 0.6
	notes_played = 0
	if not _visited:
		_visited = true
		for spot in DEMO:
			pattern[game.dome.hatch_at(spot.x, spot.y).index] = true
	_show_tempo()


func end() -> void:
	for h in game.dome.hatches:
		if h.bot == null:
			h.open_target = 0.0


func bpm() -> int:
	return TEMPOS[tempo_index]


func singers() -> int:
	return pattern.count(true)


func tick(delta: float) -> void:
	_reconcile(delta)
	_beat += delta * float(bpm()) / 60.0 * 4.0
	var now := floori(_beat)
	while _last_step < now:
		_last_step += 1
		_play_step(posmod(_last_step, STEPS))
	var azimuth := fmod(_beat, float(STEPS)) / float(STEPS) * TAU
	_playhead.global_position = center()
	_playhead.rotation = Vector3(0.0, -azimuth, 0.0)
	var flat := Dome.dir_from(0.0, azimuth)
	_pointer.global_position = Vector3(flat.x, 0.07, flat.z) * Vector3(1.14, 1.0, 1.14)
	_pointer.rotation = Vector3(-PI * 0.5, -azimuth, 0.0)
	lab.display_main = "%d BPM" % bpm()
	lab.display_sub = "%d SINGING" % singers()


## Makes the dome match the pattern: a singer where one is wanted, none where
## one is not. Everything else (shooting a hatch, SHUFFLE, CLEAR, coming back
## to a saved loop) only edits the pattern.
func _reconcile(delta: float) -> void:
	_restock -= delta
	for h in game.dome.hatches:
		var want := pattern[h.index]
		if h.bot == null:
			# An empty hatch peeks open and glows when you aim at it.
			var aimed := _pads[h.index].hover_count > 0
			h.open_target = 0.45 if aimed else 0.0
			if aimed:
				h.color = _row_color(h.row)
				h.glow = maxf(h.glow, 0.55)
			if want and h.is_free() and _restock <= 0.0:
				# One at a time, so a whole loop ripples into place.
				_restock = 0.035
				game.spawn_bot(h, ROW_KINDS[h.row], 1.0e9, 0.1)
				if h.bot:
					h.bot.hp = 1 # Even the helmeted ones leave after one shot.
					h.bot.beacon = false # A singer is not a target to hunt for.
		elif not want and h.bot.state == Bot.State.UP:
			h.bot.force_hide()


static func _row_color(row: int) -> Color:
	return BotModel.eye_color_for(ROW_KINDS[row])


func _play_step(step: int) -> void:
	var dome := game.dome
	for h in dome.hatches:
		if _steps[h.index] != step or h.bot == null or h.bot.state != Bot.State.UP:
			continue
		_sing(h)
	# Everyone nods along on the beat.
	if step % 4 == 0:
		for h in dome.hatches:
			if h.bot and h.bot.state == Bot.State.UP and _steps[h.index] != step:
				h.bot.bounce(1.6)


## Plays a hatch's note from where it is, and makes its bot perform it.
func _sing(h: Hatch) -> void:
	var dome := game.dome
	var pos := h.mouth_global(dome)
	var k := h.index - dome.hatch_at(h.row, 0).index
	notes_played += 1
	match h.row:
		Row.DRUMS:
			var drum := DRUMS[k % DRUMS.size()]
			Sfx.play_at(drum, pos, -7.0 if drum == &"choir_hat" else 0.0)
			if drum == &"choir_kick":
				# The kick drum thumps the whole arena.
				Juice.instance.shock(_row_color(h.row), 0.22)
				dome.ripple(pos, _row_color(h.row), 0.5)
		Row.BASS:
			Sfx.play_at(&"choir_bass", pos, 0.0, _pitch(BASS_NOTES[k % BASS_NOTES.size()]))
		Row.VOICE:
			Sfx.play_at(&"choir_voice", pos, -1.0, _pitch(VOICE_NOTES[k % VOICE_NOTES.size()]))
		Row.BELL:
			Sfx.play_at(&"choir_bell", pos, -4.0, _pitch(BELL_NOTES[k % BELL_NOTES.size()]))
			Fx.instance.ring(pos, _row_color(h.row), 1.1, 0.3)
	if h.bot:
		h.bot.sing()


static func _pitch(semitones: int) -> float:
	return pow(2.0, float(semitones) / 12.0)


## Adds a singer to an empty hatch.
func place(h: Hatch, blaster: Blaster) -> void:
	pattern[h.index] = true
	_restock = 0.0
	# Hear what you just picked, straight away.
	_sing(h)
	notes_played -= 1
	Fx.instance.ring(h.mouth_global(game.dome), _row_color(h.row), 1.6, 0.3)
	if blaster:
		blaster.pulse(0.5, 0.05)


## A shot singer leaves the loop.
func on_bot_destroyed(bot: Bot, _blaster: Blaster) -> void:
	if bot.hatch:
		pattern[bot.hatch.index] = false


func clear() -> void:
	pattern.fill(false)
	Sfx.play(&"whoosh", -4.0, 1.3)


## A random loop that is still a groove: a steady beat, and a few of each.
func shuffle() -> void:
	pattern.fill(false)
	var dome := game.dome
	for k in [0, 4, 8, 2, 6]:
		pattern[dome.hatch_at(Row.DRUMS, k).index] = true
	for k in [1, 3, 5, 7, 9]:
		if randf() < 0.6:
			pattern[dome.hatch_at(Row.DRUMS, k).index] = true
	var picks: Array[int] = [4, 4, 2]
	for i in picks.size():
		var row := i + 1
		var ks := range(Dome.ROW_COUNTS[row])
		ks.shuffle()
		for j in picks[i]:
			pattern[dome.hatch_at(row, ks[j]).index] = true
	_restock = 0.3
	Sfx.play(&"whoosh", -4.0, 1.0)


func _next_tempo() -> void:
	tempo_index = (tempo_index + 1) % TEMPOS.size()
	_show_tempo()


func _show_tempo() -> void:
	_tempo_button.set_text("TEMPO", "%d BPM" % bpm())
	_tempo_button.label.position.y = 0.03
