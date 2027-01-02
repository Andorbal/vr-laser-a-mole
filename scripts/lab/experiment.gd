class_name Experiment
extends Node3D
## One prototype in the Experimental Lab (see Lab). A subclass sets its name
## and blurb in _init, builds its nodes in build(), and is then started and
## stopped by the lab any number of times.
##
## While a prototype is not running the lab hides it and stops its processing,
## so everything it owns should be a child of it. Whatever it changes outside
## itself (the dome, the HUD, the music) it has to put back in end().

## The prototype has been won. [param value] is what it measures (the boss:
## seconds taken). A campaign stage built on a prototype ends on this.
signal completed(value: float)

var lab: Lab
var game: GameManager
var title := ""
var blurb := "" ## One or two lines for the lab's menu card.
var hint := "" ## Shown under the title as the prototype starts.
var color := Palette.CYAN
var wants_music := true ## False for a prototype that makes its own music.


## Creates the prototype's nodes. Called once, with lab and game set.
func build() -> void:
	pass


## Called before begin(). [param stage] is the campaign stage this run
## belongs to, or null when it was started from the lab's own menu.
func set_stage(_stage: Stage) -> void:
	pass


## Starts (or restarts) from a clean slate.
func begin() -> void:
	pass


## Stops. The lab hides the prototype and retreats every bot afterwards.
func end() -> void:
	pass


## Called every frame while running.
func tick(_delta: float) -> void:
	pass


## A blaster fired. [param hit] is what its own beam hit, already dealt with.
func on_fired(_blaster: Blaster, _hit: Targeting.Hit) -> void:
	pass


## A bot took its final hit. [param blaster] is null if no gun did it.
func on_bot_destroyed(_bot: Bot, _blaster: Blaster) -> void:
	pass


## A bot went back into its hatch without being shot.
func on_bot_escaped(_bot: Bot) -> void:
	pass


## One of the lab's energy orbs was shot down.
func on_orb_shot(_orb: LabOrb, _blaster: Blaster) -> void:
	pass


# --- Helpers ------------------------------------------------------------------

## The middle of the dome: roughly where the player's head is.
func center() -> Vector3:
	return game.dome.center_global()


func head() -> Vector3:
	return game.player.head_position()


## Big text in front of the player.
func say(text: String, sub_text := "", life := 1.3, text_color := Color(0.0, 0.0, 0.0, 0.0)) -> void:
	game.announcer.announce(text, color if text_color.a <= 0.0 else text_color, life, sub_text)


## A random hatch a bot could pop out of now, or null. [param max_azimuth]
## keeps it within that many radians of straight ahead, [param max_row] below
## the upper rows, and [param near] (with [param near_range]) close to one
## direction.
func pick_hatch(max_azimuth := PI, max_row := 3, near := 0.0, near_range := PI) -> Hatch:
	var free: Array[Hatch] = []
	for h in game.dome.hatches:
		if h.is_free() and h.row <= max_row and absf(h.azimuth) <= max_azimuth + 0.001 \
				and absf(angle_difference(h.azimuth, near)) <= near_range + 0.001:
			free.append(h)
	return null if free.is_empty() else free[randi() % free.size()]


## Bots that are out of their hatch and can be shot.
func out_bots() -> Array[Bot]:
	var out: Array[Bot] = []
	for b in game.bots:
		if b.is_out():
			out.append(b)
	return out


static func format_time(seconds: float) -> String:
	var s := maxi(0, floori(seconds))
	return "%d:%02d" % [floori(s / 60.0), s % 60]
