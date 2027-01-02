class_name GameMode
extends RefCounted
## Rules for one way to play.

## How much of the dome is live from a given intensity onward. A narrow, low
## dome is the gentlest setting there is: every bot is in front of you. The
## whole dome (360 degrees, all rows) is the hardest.
class Reach:
	extends RefCounted
	var at := 0.0 ## Intensity (see intensity_at) from which this applies.
	var arc := 360.0 ## Degrees of the dome that are powered, centered straight ahead.
	var rows := Dome.ROW_COUNTS.size() ## Rows of hatches powered, counted from the floor up.

	func _init(p_at: float, p_arc: float, p_rows: int) -> void:
		at = p_at
		arc = p_arc
		rows = p_rows

	func is_whole_dome() -> bool:
		return arc >= 360.0 and rows >= Dome.ROW_COUNTS.size()

var id := ""
var title := ""
var subtitle := ""
var color := Palette.CYAN
var duration := 0.0 ## Seconds; 0 = no time limit.
var lives := 0 ## 0 = no lives (escapes only break your combo).
var ramp_time := 60.0 ## Seconds to go from intensity_from to intensity_to.
var intensity_from := 0.0 ## Difficulty at the start of a run...
var intensity_to := 1.0 ## ...and after ramp_time.
var fixed_intensity := -1.0 ## >= 0 locks the difficulty (Zen).
## Chance of each special BotModel.Kind per spawn; the rest are normal bots.
## Empty leaves the mix to the Director, which changes it as a run heats up.
var odds: Dictionary = {}
var rng_seed := 0 ## Non-zero makes the spawner's dice the same on every run.
var bomb_penalty := 300 ## Points lost for shooting a bomb (when there are no lives).
var allow_medics := false
var allow_bombs := true
var allow_events := true
## The dome's reach, in order of [member Reach.at]. The first entry is where a
## run starts, and each later one switches on with a "DOME EXPANDING" sweep.
var reach: Array[Reach] = [Reach.new(0.0, 360.0, Dome.ROW_COUNTS.size())]


static func all() -> Array[GameMode]:
	var blitz := GameMode.new()
	blitz.id = "blitz"
	blitz.title = "BLITZ"
	blitz.subtitle = "60 seconds. Max score."
	blitz.color = Palette.CYAN
	blitz.duration = 60.0
	blitz.ramp_time = 60.0
	# A minute is too short to end up spinning on the spot: Blitz never powers
	# the part of the dome behind you.
	blitz.reach = [Reach.new(0.0, 140.0, 3), Reach.new(0.3, 200.0, 4), Reach.new(0.65, 260.0, 4)]

	var survival := GameMode.new()
	survival.id = "survival"
	survival.title = "SURVIVAL"
	survival.subtitle = "5 lives. Don't let them escape."
	survival.color = Palette.MAGENTA
	survival.lives = 5
	survival.ramp_time = 150.0
	survival.allow_medics = true
	survival.reach = [Reach.new(0.0, 140.0, 3), Reach.new(0.25, 200.0, 4), Reach.new(0.55, 260.0, 4), Reach.new(0.9, 360.0, 4)]

	var zen := GameMode.new()
	zen.id = "zen"
	zen.title = "ZEN"
	zen.subtitle = "No timer. No pressure."
	zen.color = Palette.GREEN
	zen.fixed_intensity = 0.32
	zen.bomb_penalty = 0
	zen.allow_events = false
	zen.reach = [Reach.new(0.0, 200.0, 4)]

	var modes: Array[GameMode] = [blitz, survival, zen]
	return modes


## True when nothing ends the run but the player (Zen).
func is_endless() -> bool:
	return duration <= 0.0 and lives <= 0


## Index into [member reach] of the entry that applies at [param intensity].
func reach_index_at(intensity: float) -> int:
	var index := 0
	for i in reach.size():
		if intensity >= reach[i].at:
			index = i
	return index


## Difficulty from 0 (gentle) to 1 (frantic); survival keeps creeping past 1.
func intensity_at(elapsed: float) -> float:
	if fixed_intensity >= 0.0:
		return fixed_intensity
	var k := elapsed / maxf(ramp_time, 1.0)
	var over := minf((k - 1.0) * 0.4, 0.4) if k > 1.0 else 0.0
	return lerpf(intensity_from, intensity_to, minf(k, 1.0)) + over


## Rank letter for a finished run, or "" for a mode that is not graded. An
## endless run (Zen) scores higher the longer it lasts, so a grade would only
## measure how long someone felt like playing.
func rank_for(score: int) -> String:
	if is_endless():
		return ""
	var thresholds: Array[int] = [55000, 35000, 20000, 10000, 4000]
	if id == "survival":
		thresholds = [80000, 45000, 22000, 10000, 4000]
	var letters: Array[String] = ["S", "A", "B", "C", "D"]
	for i in thresholds.size():
		if score >= thresholds[i]:
			return letters[i]
	return "E"
