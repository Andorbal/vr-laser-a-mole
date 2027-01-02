class_name Stage
extends GameMode
## One stage of the campaign: a short run with one clear goal, worth up to
## three stars. One star is for meeting the goal; the second and third are for
## doing it better, on a single measure that depends on the goal. No star ever
## rewards playing longer.
##
## The stages themselves are listed in Campaign.

enum Goal {
	SCORE, ## Reach [member target] points before time runs out. Stars: the score.
	HOLD_OUT, ## Still have a life when time runs out. Stars: lives left.
	CLEAR, ## Destroy every bot in [member roster]. Stars: time taken.
	SHARPSHOOTER, ## The same, with only [member shots] shots. Stars: shots left.
	BOSS, ## Beat the boss. Stars: time taken.
}

var chapter := 1
var number := 1 ## Within its chapter, from 1.
var goal := Goal.SCORE
var briefing := "" ## One line saying what to do. Shown on the card and before the countdown.
var target := 0 ## SCORE: the score that completes the stage.
var shots := 0 ## SHARPSHOOTER: shots allowed.
## CLEAR and SHARPSHOOTER: how many bots of each BotModel.Kind to destroy. A
## bot that gets away comes back later, so the whole roster has to go.
var roster: Dictionary = {}
var two_stars := 0.0 ## What the measure has to reach (or stay under) for two stars...
var three_stars := 0.0 ## ...and for three.
var boss_roam := 40.0 ## BOSS: how many degrees either side of straight ahead it may come up.


func _init() -> void:
	# A stage is the same every time: its own events are scripted, not rolled.
	allow_events = false
	allow_medics = false
	allow_bombs = false


## "1-3": chapter and number.
func code() -> String:
	return "%d-%d" % [chapter, number]


func roster_size() -> int:
	var n := 0
	for kind in roster:
		n += int(roster[kind])
	return n


func uses_roster() -> bool:
	return goal == Goal.CLEAR or goal == Goal.SHARPSHOOTER


## True when a smaller measure is the better one (a time).
func lower_is_better() -> bool:
	return goal == Goal.CLEAR or goal == Goal.BOSS


## A stage always ends by itself, even one with no clock and no lives.
func is_endless() -> bool:
	return false


## Stages are graded in stars, not letters.
func rank_for(_score: int) -> String:
	return ""


## Stars for a run that met the goal with [param value] on the measure.
func stars_for(value: float) -> int:
	var stars := 1
	# A time counts as the clock shows it, in whole seconds.
	var v := floorf(value) if lower_is_better() else value
	for threshold: float in [two_stars, three_stars]:
		if (v <= threshold) if lower_is_better() else (v >= threshold):
			stars += 1
		else:
			break
	return stars


## The measure, as shown on the results: "0:34", "4,200", "3 LIVES LEFT".
func measure_text(value: float) -> String:
	match goal:
		Goal.SCORE:
			return Menu.format_score(roundi(value))
		Goal.HOLD_OUT:
			return count_text(roundi(value), "LIFE LEFT", "LIVES LEFT")
		Goal.SHARPSHOOTER:
			return count_text(roundi(value), "SHOT LEFT", "SHOTS LEFT")
	return Experiment.format_time(value)


## What [param stars] stars take: "0:30 OR LESS", "8,000 POINTS".
func requirement_text(stars: int) -> String:
	if stars <= 1:
		match goal:
			Goal.SCORE:
				return "%s POINTS" % Menu.format_score(target)
			Goal.HOLD_OUT:
				return "SURVIVE"
			Goal.BOSS:
				return "WIN"
		return "CLEAR THE BOARD"
	var threshold := two_stars if stars == 2 else three_stars
	match goal:
		Goal.SCORE:
			return "%s POINTS" % Menu.format_score(roundi(threshold))
		Goal.HOLD_OUT, Goal.SHARPSHOOTER:
			return measure_text(threshold)
	return "%s OR LESS" % Experiment.format_time(threshold)


## "1 SHOT LEFT", "3 SHOTS LEFT".
static func count_text(n: int, one: String, many: String) -> String:
	return "%d %s" % [n, one if n == 1 else many]
