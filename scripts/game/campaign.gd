class_name Campaign
## The campaign: its stages in order, and which of them are open.
##
## A stage opens when the one before it has been completed (one star is
## enough), so stars are never needed to get further.

const CHAPTER_TITLES: Array[String] = ["POWER ON"]

static var _stages: Array[Stage] = []


static func stages() -> Array[Stage]:
	if _stages.is_empty():
		_stages = _chapter_1()
		for i in _stages.size():
			var s := _stages[i]
			s.chapter = 1
			s.number = i + 1
			s.id = "stage_%d_%d" % [s.chapter, s.number]
			s.rng_seed = 1000 * s.chapter + s.number
	return _stages


static func chapter_title(chapter: int) -> String:
	return CHAPTER_TITLES[clampi(chapter - 1, 0, CHAPTER_TITLES.size() - 1)]


## The stage after [param stage], or null after the last one.
static func next_after(stage: Stage) -> Stage:
	var list := stages()
	var i := list.find(stage)
	return list[i + 1] if i >= 0 and i + 1 < list.size() else null


static func is_open(stage: Stage) -> bool:
	var list := stages()
	var i := list.find(stage)
	return i == 0 or (i > 0 and Save.stage_stars(list[i - 1].id) > 0)


static func stars_earned() -> int:
	var n := 0
	for s in stages():
		n += Save.stage_stars(s.id)
	return n


static func stars_possible() -> int:
	return stages().size() * 3


## Chapter 1, "Power On": the bots the game started with, and only the front
## of the dome. Each stage is there to teach one thing.
static func _chapter_1() -> Array[Stage]:
	# Aiming. Nothing can go wrong here: the bots wait, and come back if missed.
	var boot := Stage.new()
	boot.title = "BOOT UP"
	boot.briefing = "Zap all 10 bots."
	boot.color = Palette.CYAN
	boot.goal = Stage.Goal.CLEAR
	boot.roster = {BotModel.Kind.NORMAL: 10}
	boot.fixed_intensity = 0.0
	boot.reach = [GameMode.Reach.new(0.0, 100.0, 2)]
	boot.two_stars = 30.0
	boot.three_stars = 20.0

	# Combos: the same bots are worth far more without a miss in between.
	var combo := Stage.new()
	combo.title = "ON A ROLL"
	combo.briefing = "Hits in a row multiply your score.\nReach 3,000 points."
	combo.color = Palette.MAGENTA
	combo.goal = Stage.Goal.SCORE
	combo.duration = 40.0
	combo.ramp_time = 40.0
	combo.intensity_from = 0.05
	combo.intensity_to = 0.25
	combo.reach = [GameMode.Reach.new(0.0, 120.0, 3)]
	combo.target = 3000
	combo.two_stars = 8000.0
	combo.three_stars = 15000.0

	# Speed: golden bots are worth five times as much, and do not wait.
	var gold := Stage.new()
	gold.title = "GOLD RUSH"
	gold.briefing = "Golden bots are worth 500, and hide fast.\nReach 6,000 points."
	gold.color = Palette.GOLD
	gold.goal = Stage.Goal.SCORE
	gold.duration = 40.0
	gold.ramp_time = 40.0
	gold.intensity_from = 0.1
	gold.intensity_to = 0.3
	gold.odds = {BotModel.Kind.GOLDEN: 0.35}
	gold.reach = [GameMode.Reach.new(0.0, 120.0, 3)]
	gold.target = 6000
	gold.two_stars = 14000.0
	gold.three_stars = 26000.0

	# Accuracy, and armor: 18 hits are needed, which leaves 8 shots to spare.
	var hats := Stage.new()
	hats.title = "HARD HATS"
	hats.briefing = "Armored bots take two hits.\n12 bots, 26 shots."
	hats.color = Palette.PURPLE
	hats.goal = Stage.Goal.SHARPSHOOTER
	hats.roster = {BotModel.Kind.NORMAL: 6, BotModel.Kind.ARMORED: 6}
	hats.shots = 26
	hats.fixed_intensity = 0.1
	hats.reach = [GameMode.Reach.new(0.0, 120.0, 3)]
	hats.two_stars = 3.0
	hats.three_stars = 6.0

	# Everything so far, under pressure: a bot that gets away costs a life.
	var hold := Stage.new()
	hold.title = "HOLD THE LINE"
	hold.briefing = "Don't let them escape.\nLast 60 seconds on 5 lives."
	hold.color = Palette.GREEN
	hold.goal = Stage.Goal.HOLD_OUT
	hold.duration = 60.0
	hold.ramp_time = 60.0
	hold.lives = 5
	hold.intensity_from = 0.15
	hold.intensity_to = 0.5
	hold.odds = {BotModel.Kind.ARMORED: 0.2, BotModel.Kind.GOLDEN: 0.08}
	hold.reach = [GameMode.Reach.new(0.0, 120.0, 3), GameMode.Reach.new(0.32, 160.0, 3)]
	hold.two_stars = 3.0
	hold.three_stars = 5.0

	var boss := Stage.new()
	boss.title = "MEGA-MOLE"
	boss.briefing = "Zap its power cells,\nthen blast the boss."
	boss.color = Palette.RED
	boss.goal = Stage.Goal.BOSS
	boss.reach = [GameMode.Reach.new(0.0, 160.0, 3)]
	boss.boss_roam = 40.0
	boss.two_stars = 120.0
	boss.three_stars = 75.0

	var list: Array[Stage] = [boot, combo, gold, hats, hold, boss]
	return list
