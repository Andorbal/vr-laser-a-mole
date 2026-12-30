class_name Juice
extends Node
## The game-feel conductor. Owns the effects that span the whole game rather
## than one object:
##
## * Hit-stop: a few frames of slow motion that give big hits weight. Head and
##   hand tracking keep running at full speed, so it is comfortable in VR
##   (unlike camera shake, which this game never does in a headset).
## * Heat: 0..1, how hot the current combo is. Published as the global shader
##   parameter "heat", so the pipes, floor, core, platform and blasters all
##   glow hotter together.
## * Shock: a ring of light that rolls across the floor grid out to the
##   mountains (global shader parameters "shock_color" and "shock_age").

static var instance: Juice

const HEAT_RISE := 2.5 ## Per second, when the combo grows.
const HEAT_FALL := 1.6 ## Per second, when it breaks.
const MIN_TIME_SCALE := 0.05
const REDUCED_FLASH := 0.4 ## Brightness of big flashes with "reduced flashes" on.
const SLOW_AUDIO_SPEED := 0.72 ## Playback speed at the bottom of an audible slow-mo.

var heat := 0.0
var heat_target := 0.0
var enabled := true ## Code switch for hit-stop. Players use Save.slow_motion.

var _stop_left := 0.0
var _stop_total := 0.0
var _stop_scale := 1.0
var _stop_audio := false
var _shock_age := 100.0


func _init() -> void:
	instance = self
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	_restore_time()
	if instance == self:
		instance = null


## Brightness multiplier for the flashes that fill the view (shockwaves,
## rings, explosion and firework flashes, the dome's red alarm). Below 1 when
## the player has turned on the "reduced flashes" comfort option.
static func flash_scale() -> float:
	return REDUCED_FLASH if Save.reduced_flashes else 1.0


## Converts a frame delta back to real seconds, ignoring hit-stop. Use it for
## anything the player's hands drive directly (trigger cooldowns, haptics).
static func real_delta(delta: float) -> float:
	return delta / maxf(Engine.time_scale, MIN_TIME_SCALE)


## Slows time to [param time_scale] for [param seconds] of real time, easing
## back to full speed at the end. With [param audio] the sound bends down too.
func hitstop(time_scale: float, seconds: float, audio := false) -> void:
	if not enabled or not Save.slow_motion or seconds <= 0.0:
		return
	var scale := clampf(time_scale, MIN_TIME_SCALE, 1.0)
	# A hit-stop already running only gets replaced by a stronger one.
	var running := _stop_left > 0.0
	if running and scale > _stop_scale and seconds <= _stop_left:
		return
	_stop_audio = audio or (running and _stop_audio)
	_stop_scale = scale
	_stop_total = seconds
	_stop_left = seconds
	Engine.time_scale = scale


## Sends a shockwave across the floor. [param strength] is 0..1+.
func shock(color: Color, strength := 1.0) -> void:
	strength *= flash_scale()
	_shock_age = 0.0
	RenderingServer.global_shader_parameter_set(&"shock_color", Color(color.r, color.g, color.b, strength))
	RenderingServer.global_shader_parameter_set(&"shock_age", 0.0)


## Drops everything back to normal at once (leaving a run, pausing).
func reset() -> void:
	_stop_left = 0.0
	_restore_time()


func _process(delta: float) -> void:
	var real := real_delta(delta)
	if _stop_left > 0.0:
		_stop_left -= real
		if _stop_left <= 0.0:
			_restore_time()
		else:
			# Hold, then ease back up over the last third.
			var k := clampf(_stop_left / (_stop_total * 0.35), 0.0, 1.0)
			Engine.time_scale = lerpf(1.0, _stop_scale, k)
			if _stop_audio:
				AudioServer.playback_speed_scale = lerpf(1.0, SLOW_AUDIO_SPEED, k)

	var rate := HEAT_RISE if heat_target > heat else HEAT_FALL
	heat = move_toward(heat, heat_target, real * rate)
	_shock_age += delta
	RenderingServer.global_shader_parameter_set(&"heat", heat)
	RenderingServer.global_shader_parameter_set(&"shock_age", _shock_age)


func _restore_time() -> void:
	_stop_left = 0.0
	_stop_audio = false
	Engine.time_scale = 1.0
	AudioServer.playback_speed_scale = 1.0
