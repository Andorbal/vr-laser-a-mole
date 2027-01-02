extends Node
## Automated play-through for testing without a headset.
##
##   godot --path . res://tests/smoke_test.tscn --fixed-fps 30 -- [--shots=/abs/dir] [--quick] [--lab-only]
##
## Shoots the menu buttons, plays every mode and every campaign stage with an
## auto-aiming "player", exercises pause/resume, runs every prototype in the
## Experimental Lab,
## prints a summary and exits with code 1 if any check failed or any engine
## error was logged. With --shots it also saves screenshots (needs a real
## renderer, i.e. not --headless). --lab-only skips straight to the lab.

class ErrorCounter:
	extends Logger
	var errors := 0
	var messages: PackedStringArray = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		errors += 1
		if messages.size() < 40:
			messages.append("%s:%d %s(): %s %s" % [file, line, function, code, rationale])

	func _log_message(_message: String, _error: bool) -> void:
		pass

var main: Node3D
var game: GameManager
var player: PlayerRig
var shots_dir := ""
var quick := false
var lab_only := false
var counter := ErrorCounter.new()
var _summary: PackedStringArray = []
var _ranks_revealed := 0
var _fireworks_at_reveal := 0
var _quits := 0
var _stars_revealed := -1


func _ready() -> void:
	OS.add_logger(counter)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots_dir = arg.trim_prefix("--shots=")
			DirAccess.make_dir_recursive_absolute(shots_dir)
		elif arg == "--quick":
			quick = true
		elif arg == "--lab-only":
			lab_only = true
	Save.use_test_profile()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run.call_deferred()


func _run() -> void:
	game = main.get_node("Game")
	player = main.get_node("Player")
	# Connected after the game's own handler, so the fireworks are already queued.
	(main.get_node("Menu") as Menu).rank_revealed.connect(func(_rank: String, _new_best: bool) -> void:
		_ranks_revealed += 1
		_fireworks_at_reveal = game._fireworks_left)
	(main.get_node("Menu") as Menu).stars_revealed.connect(func(stars: int, _new_best: bool) -> void: _stars_revealed = stars)
	_check(not player.xr_active, "desktop fallback active without a headset")
	if lab_only:
		await _frames(45)
	else:
		await _game_checks()
		await _campaign_checks()
	await _lab_checks()

	await _frames(10)
	_check(is_equal_approx(Engine.time_scale, 1.0), "time scale is back to 1 at the end")
	print("\n===== SMOKE TEST SUMMARY =====")
	for line in _summary:
		print(line)
	print("engine errors logged: %d" % counter.errors)
	for m in counter.messages:
		print("  ", m)
	get_tree().quit(1 if counter.errors > 0 or _failed else 0)


## The game proper: menus, options, and a run of every mode.
func _game_checks() -> void:
	# A save from before the volume setting stored music as on/off.
	var old_save := ConfigFile.new()
	old_save.set_value("settings", "music", false)
	old_save.set_value("best", "blitz", 1234)
	old_save.save(Save.TEST_PATH)
	Save._load(Save.TEST_PATH)
	_check(is_zero_approx(Save.music_volume) and not Save.music_enabled, "an old save with music off loads as volume 0")
	_check(Save.best_score("blitz") == 1234, "an old save keeps its best scores")
	Save.use_test_profile()
	_check(is_equal_approx(Save.music_volume, 1.0) and Save.best_score("blitz") == 0, "the test profile starts clean")
	await _frames(45)
	await _shot("01_menu_front")
	await _look_at_dir(Dome.dir_from(deg_to_rad(-6.0), deg_to_rad(-56.0)))
	await _shot("02_menu_bestiary")
	await _look_at_dir(Dome.dir_from(deg_to_rad(-6.0), deg_to_rad(56.0)))
	await _shot("03_menu_howto")

	# Attract mode: bots should pop up behind the menu.
	await _wait_game_time(4.0)
	_check(game.active_bot_count() > 0, "attract mode spawns bots")

	await _shoot_button("RECENTER")
	await _options_checks()
	await _quit_checks()

	# Every mode says how much of the dome it uses, from the start of a run on.
	var dome: Dome = main.get_node("Dome")
	for m in game.modes:
		var ordered := not m.reach.is_empty() and is_zero_approx(m.reach[0].at)
		for i in range(1, m.reach.size()):
			ordered = ordered and m.reach[i].at > m.reach[i - 1].at and m.reach[i].arc >= m.reach[i - 1].arc and m.reach[i].rows >= m.reach[i - 1].rows
		_check(ordered, "%s lists the dome's reach from the start, each step wider than the last" % m.title)

	# --- Blitz -------------------------------------------------------------
	_check(_find_button("CAMPAIGN") != null and _find_button("BLITZ") == null, "the main menu offers CAMPAIGN and ARCADE, not the modes themselves")
	await _shoot_button("ARCADE")
	_check(_find_button("BLITZ") != null and _find_button("CAMPAIGN") == null, "ARCADE opens the three modes")
	await _shoot_button("BACK")
	_check(_find_button("CAMPAIGN") != null, "BACK returns from the arcade page")
	await _shoot_button("ARCADE")
	await _shot("03c_arcade")
	await _shoot_button("BLITZ")
	_check(game.state == GameManager.State.COUNTDOWN, "BLITZ button starts the countdown")
	var blitz := game.mode
	_check(is_equal_approx(dome.sector_half, deg_to_rad(blitz.reach[0].arc * 0.5)) and dome.sector_half < PI * 0.5,
			"blitz starts with only the front of the dome live (%d degrees)" % roundi(blitz.reach[0].arc))
	var top := Dome.ROW_COUNTS.size() - 1
	_check(not dome.powered_hatches().is_empty() and not dome.powered_hatches().any(func(h: Hatch) -> bool: return h.row == top),
			"and nothing overhead (%d hatches live)" % dome.powered_hatches().size())
	await _wait_game_time(2.6)
	_check(game.state == GameManager.State.PLAYING, "countdown reaches PLAYING")
	await _hunt(14.0, "04_blitz_early")
	game.pause()
	_check(game.state == GameManager.State.PAUSED, "pause")
	await _frames(5)
	await _shot("05_paused")
	var paused_score := game.score
	await _wait_game_time(1.0)
	_check(game.score == paused_score, "nothing scores while paused")
	_check(_find_button("QUIT RUN") != null, "a timed run offers QUIT RUN, not FINISH")
	await _shoot_button("OPTIONS")
	_check(_find_button("MusicDown") != null, "OPTIONS opens from the pause menu")
	await _shot("05b_pause_options")
	await _shoot_button("BACK")
	_check(_find_button("RESUME") != null, "BACK returns to the pause menu")
	_check(game.state == GameManager.State.PAUSED, "still paused after visiting options")
	await _shoot_button("RESUME")
	_check(game.state == GameManager.State.PLAYING, "RESUME button resumes")
	await _hunt(28.0, "06_blitz_mid")
	# (Checked while the run is on: the whole dome comes back with the results.)
	var widest: GameMode.Reach = blitz.reach[blitz.reach.size() - 1]
	_check(game.state == GameManager.State.PLAYING and game.mode.intensity_at(game.elapsed) > widest.at, "42 seconds in, blitz is on its last step")
	_check(is_equal_approx(dome.sector_half, deg_to_rad(widest.arc * 0.5)) and dome.sector_rows == widest.rows,
			"the dome has widened as far as blitz takes it (%d degrees)" % roundi(widest.arc))
	_check(dome.sector_half < PI and not dome.hatch_at(1, 5).powered, "which is never all the way round behind you")
	await _look_back()
	await _shot("07_behind_you")
	await _hunt(30.0, "08_blitz_late")
	await _wait_until(func() -> bool: return game.state == GameManager.State.RESULTS, 10.0)
	_check(game.state == GameManager.State.RESULTS, "blitz ends with results")
	_summary.append("BLITZ: score %d, whacked %d/%d, shots %d (hit %d), best combo %d" % [
			game.score, game.whacked, game.spawned, game.shots, game.shots_hit, game.best_streak])
	_check(game.whacked > 15, "aimbot whacked a reasonable number of bots")
	await _frames(20)
	await _look_at_dir(player.head_forward())
	await _shot("09_results")
	# Results ceremony: the score counts up, then the rank slams down. On a
	# fresh save the first score is a new best, which earns fireworks.
	await _wait_game_time(3.2)
	_check(_ranks_revealed == 1, "results ceremony reveals the rank")
	var rank_label := (main.get_node("Menu") as Menu)._result_rank
	_check(rank_label.visible and rank_label.text.length() == 1, "blitz results show a rank letter ('%s')" % rank_label.text)
	_check(_fireworks_at_reveal > 0, "a new best launches fireworks")
	_check(is_equal_approx(Engine.time_scale, 1.0), "time runs normally on the results screen")
	await _shot("09b_results_done")

	# --- Survival: play a bit, then stop shooting until the run is over. -----
	await _shoot_button("MENU")
	_check(game.state == GameManager.State.MENU, "MENU button returns to menu")
	await _shoot_button("ARCADE")
	await _shoot_button("SURVIVAL")
	await _wait_game_time(2.6)
	await _hunt(10.0 if quick else 20.0, "10_survival")
	var lives_before := game.lives
	await _wait_until(func() -> bool: return game.state == GameManager.State.RESULTS, 120.0)
	_check(game.state == GameManager.State.RESULTS, "survival ends when lives run out (had %d)" % lives_before)
	_summary.append("SURVIVAL: score %d, whacked %d/%d, escapes %d" % [game.score, game.whacked, game.spawned, game.escapes])

	# --- Zen ----------------------------------------------------------------
	await _shoot_button("MENU")
	await _shoot_button("ARCADE")
	await _shoot_button("ZEN")
	await _wait_game_time(2.6)
	await _hunt(12.0, "11_zen")
	_check(game.state == GameManager.State.PLAYING, "zen never ends on its own")
	_summary.append("ZEN: score %d, whacked %d/%d" % [game.score, game.whacked, game.spawned])
	await _juice_checks()
	# Zen can only end from the pause menu, and that has to save the score.
	_check(Save.best_score("zen") == 0, "zen has no best score yet")
	game.pause()
	await _frames(3)
	var zen_score := game.score
	_check(zen_score > 0, "the zen run has a score to save")
	_fireworks_at_reveal = 0
	var reveals_before := _ranks_revealed
	await _shoot_button("FINISH")
	_check(game.state == GameManager.State.RESULTS, "FINISH ends a zen run on the results screen")
	_check(Save.best_score("zen") == zen_score, "a finished zen run saves its score")
	await _wait_game_time(3.2)
	# Zen is not graded: no rank letter, but a new best is still celebrated.
	_check(game.mode.rank_for(1000000) == "", "zen has no rank, whatever the score")
	_check(not (main.get_node("Menu") as Menu)._result_rank.visible, "zen results show no rank letter")
	_check(_ranks_revealed == reveals_before + 1, "the zen results ceremony still finishes")
	_check(_fireworks_at_reveal > 0, "a new zen best still launches fireworks")
	await _shot("12_zen_results")
	await _shoot_button("MENU")
	_check(game.state == GameManager.State.MENU, "MENU returns from zen results")
	await _shoot_button("ARCADE")
	var zen_button := _find_button("ZEN")
	_check(zen_button != null and zen_button.sub_label.text.contains("BEST"), "the ZEN button shows its best score")

	# Quitting a timed run abandons it: no results, no score saved.
	await _shoot_button("BLITZ")
	await _wait_game_time(2.6)
	var blitz_best := Save.best_score("blitz")
	game.score = blitz_best + 1000
	game.pause()
	await _frames(3)
	await _shoot_button("QUIT RUN")
	_check(game.state == GameManager.State.MENU and _find_button("CAMPAIGN") != null, "QUIT RUN returns to the main menu")
	_check(Save.best_score("blitz") == blitz_best, "an abandoned run does not save its score")


# --- The campaign ---------------------------------------------------------------

## Every stage is played through by the aimbot, which proves each one can be
## finished and reports what it got against the star thresholds. Starts and
## ends on the main menu.
func _campaign_checks() -> void:
	var menu := main.get_node("Menu") as Menu
	var dome: Dome = main.get_node("Dome")
	var stages := Campaign.stages()
	_check(stages.size() == 6, "chapter 1 has six stages")
	for stage in stages:
		var harder := stage.three_stars < stage.two_stars if stage.lower_is_better() else stage.three_stars > stage.two_stars
		_check(stage.id != "" and stage.briefing != "" and harder and stage.rng_seed != 0,
				"%s %s has an id, a briefing, a seed, and a third star that is harder than the second" % [stage.code(), stage.title])
		_check(stage.reach[0].arc <= 160.0 and stage.reach[0].rows < Dome.ROW_COUNTS.size(), "%s keeps to the front of the dome, with nothing overhead" % stage.code())
		# The briefing is written by hand: its numbers have to be the stage's own.
		var numbers: Array[String] = []
		match stage.goal:
			Stage.Goal.SCORE:
				numbers = [Menu.format_score(stage.target)]
			Stage.Goal.HOLD_OUT:
				numbers = [str(roundi(stage.duration)), str(stage.lives)]
			Stage.Goal.CLEAR:
				numbers = [str(stage.roster_size())]
			Stage.Goal.SHARPSHOOTER:
				numbers = [str(stage.roster_size()), str(stage.shots)]
		_check(numbers.all(func(n: String) -> bool: return stage.briefing.contains(n)), "%s's briefing gives the stage's real numbers %s" % [stage.code(), numbers])
	_check(Campaign.stars_earned() == 0, "a new save has no stars")

	await _shoot_button("CAMPAIGN")
	_check(_find_button("BOOT UP") != null and _find_button("ARCADE") == null, "CAMPAIGN opens the list of stages")
	_check(_find_button("ON A ROLL") == null and _find_button("ON A ROLL", true) != null, "only the first stage is open")
	await _shot("13_campaign")
	await _shoot_button("BACK")
	_check(_find_button("ARCADE") != null, "BACK returns from the campaign")
	await _shoot_button("CAMPAIGN")

	# 1-1, clear the board. The briefing comes before the countdown.
	var boot := stages[0]
	await _shoot_button(boot.title)
	_check(game.state == GameManager.State.COUNTDOWN and game.mode == boot, "a stage's card starts it")
	await _wait_game_time(1.0)
	var announcer := main.get_node("Announcer") as Announcer
	_check(announcer.visible and announcer._label.text == boot.title and announcer._sub.text == boot.briefing.to_upper(), "it opens with its title and what to do")
	await _shot("14_briefing")
	await _wait_game_time(GameManager.BRIEFING_TIME - 1.0 + 2.6)
	_check(game.state == GameManager.State.PLAYING, "then counts down and starts")
	_check(is_equal_approx(dome.sector_half, deg_to_rad(boot.reach[0].arc * 0.5)) and dome.sector_rows == boot.reach[0].rows, "in the part of the dome the stage asks for")
	# A bot that gets away has to come back: the board is only clear at ten.
	await _wait_until(func() -> bool: return game.escapes > 0, 12.0)
	_check(game.escapes > 0 and game.state == GameManager.State.PLAYING, "a bot left alone gets away, and nothing is lost")
	_check(player.blasters[0]._display.text.ends_with(" LEFT"), "the blaster shows how many bots are left ('%s')" % player.blasters[0]._display.text)
	# Pausing a stage offers QUIT RUN, which goes back to the list of stages.
	game.pause()
	await _frames(3)
	await _shoot_button("QUIT RUN")
	_check(game.state == GameManager.State.MENU and _find_button(boot.title) != null, "QUIT RUN on a stage returns to the list of stages")
	_check(Save.stage_stars(boot.id) == 0, "and earns nothing")
	await _play_stage(boot, "15_stage_clear")
	_check(game.whacked == boot.roster_size(), "the stage ends when all %d bots are down" % boot.roster_size())
	_check(_find_button("NEXT STAGE") != null and _find_button("RETRY") != null and _find_button("STAGES") != null, "the results offer NEXT STAGE, RETRY and STAGES")
	await _wait_game_time(2.5)
	_check(_stars_revealed == Save.stage_stars(boot.id), "the stars land on the results (%d)" % _stars_revealed)
	await _shot("15b_stage_results")
	var cfg := ConfigFile.new()
	_check(cfg.load(Save.TEST_PATH) == OK and int(cfg.get_value("stars", boot.id, 0)) == Save.stage_stars(boot.id), "the stars are saved")
	await _shoot_button("STAGES")
	_check(_find_button("ON A ROLL") != null and _find_button("GOLD RUSH") == null, "completing a stage opens the next one, and only that")
	await _shot("16_campaign_progress")

	# 1-2 and 1-3, score rushes, straight from NEXT STAGE.
	await _play_stage(stages[1], "")
	_check(game._target_reached, "reaching the target is called out during the run")
	await _shoot_button("NEXT STAGE")
	_check(game.mode == stages[2], "NEXT STAGE starts the next stage")
	await _play_stage(stages[2], "", false)

	# 1-4, sharpshooter. Wasting the shots fails it.
	var hats := stages[3]
	await _shoot_button("NEXT STAGE")
	await _wait_until(func() -> bool: return game.state == GameManager.State.PLAYING, 8.0)
	_check(game.shots_left == hats.shots, "a sharpshooter stage starts with its shots (%d)" % hats.shots)
	for i in hats.shots:
		if game.state == GameManager.State.PLAYING:
			await _shoot_at(player.head_position() + Vector3(0.0, 8.0, -1.0))
	await _frames(3)
	_check(game.state == GameManager.State.RESULTS and Save.stage_stars(hats.id) == 0, "running out of shots fails the stage")
	var sr_title := menu._sr_title.text
	_check(sr_title == "OUT OF SHOTS" and menu._sr_hint.text.begins_with("TO PASS"), "the results say why, and what it takes ('%s')" % menu._sr_hint.text)
	_check(_find_button("NEXT STAGE") == null, "a failed stage does not offer the next one")
	await _wait_game_time(2.0)
	await _shot("17_stage_failed")
	await _shoot_button("RETRY")
	_check(game.mode == hats and game.state == GameManager.State.COUNTDOWN, "RETRY starts the stage again")
	await _play_stage(hats, "", false)
	_check(game.shots_left == hats.shots - game.shots, "every shot fired came off the count (%d left)" % game.shots_left)

	# 1-5, hold out.
	await _shoot_button("NEXT STAGE")
	await _play_stage(stages[4], "", false)
	_check(game.lives > 0 and is_zero_approx(game.time_left), "holding out means lasting the clock with a life left")

	# 1-6, the boss: the lab's Mega-Mole, kept in front, with the campaign's results.
	var lab := main.get_node("Lab") as Lab
	var boss_stage := stages[5]
	await _shoot_button("NEXT STAGE")
	var boss := lab.current as LabBoss
	_check(game.state == GameManager.State.LAB and boss != null and game.boss_stage == boss_stage, "the last stage is the boss fight")
	_check(dome.sector_half < PI * 0.5 and boss.roam < PI * 0.5, "in the front of the dome only")
	# Leaving it goes back to the stages, not to the lab.
	player.menu_pressed.emit()
	await _frames(3)
	_check(game.state == GameManager.State.MENU and _find_button(boss_stage.title) != null and lab.current == null, "the pause button leaves the boss for the list of stages")
	await _shoot_button(boss_stage.title)
	boss = lab.current as LabBoss
	var widest := 0.0
	for attempt in 40:
		if boss.phase == LabBoss.Phase.DEAD or game.state != GameManager.State.LAB:
			break
		await _wait_until(func() -> bool: return boss.phase == LabBoss.Phase.SHIELDED or boss.phase == LabBoss.Phase.STUNNED or boss.phase == LabBoss.Phase.DEAD, 8.0)
		widest = maxf(widest, absf(boss._azimuth))
		if boss.phase == LabBoss.Phase.SHIELDED:
			await _wait_game_time(0.6)
			await _zap_cells(lab, boss)
		while boss.phase == LabBoss.Phase.STUNNED:
			await _shoot_at(boss._boss.global_position)
	_check(boss.phase == LabBoss.Phase.DEAD, "the boss can be beaten")
	_check(widest > 0.0 and widest <= deg_to_rad(boss_stage.boss_roam) + 0.001, "and never came up further round than the stage allows (%d degrees)" % roundi(rad_to_deg(widest)))
	_check(_find_button("AGAIN", false, lab) == null, "no AGAIN button: the stage has results of its own")
	var boss_time := boss.elapsed
	await _wait_until(func() -> bool: return game.state == GameManager.State.RESULTS, 8.0)
	_check(game.state == GameManager.State.RESULTS and lab.current == null, "its results follow the fireworks")
	_check(Save.stage_stars(boss_stage.id) == boss_stage.stars_for(boss_time) and is_equal_approx(Save.stage_best(boss_stage.id), boss_time), "with stars for the time taken")
	_report_stage(boss_stage, boss_time)
	_check(_find_button("NEXT STAGE") == null, "there is nothing after the last stage")
	await _wait_game_time(2.5)
	await _shot("18_boss_results")
	_check(is_equal_approx(Engine.time_scale, 1.0), "time runs normally on a stage's results")
	await _shoot_button("RETRY")
	_check(game.state == GameManager.State.LAB and game.boss_stage == boss_stage, "RETRY starts the boss again")
	player.focus_lost.emit()
	await _frames(3)

	# Progress survives a restart.
	var earned := Campaign.stars_earned()
	_check(earned >= stages.size(), "every stage has at least one star (%d of %d)" % [earned, Campaign.stars_possible()])
	Save._load(Save.TEST_PATH)
	_check(Campaign.stars_earned() == earned and Save.has_stage_best(boot.id), "stars and best results load from the save")
	await _shoot_button("BACK")
	_check(_find_button("CAMPAIGN").sub_label.text.contains("%d of %d" % [earned, Campaign.stars_possible()]), "the main menu shows the stars earned")


## Plays a stage from its countdown (or from its card, if [param from_card])
## to its results, and checks that the aimbot completed it.
func _play_stage(stage: Stage, shot_name: String, from_card := true) -> void:
	if from_card and game.state == GameManager.State.MENU:
		await _shoot_button(stage.title)
	await _wait_until(func() -> bool: return game.state == GameManager.State.PLAYING, 8.0)
	_check(game.state == GameManager.State.PLAYING and game.mode == stage, "%s %s is under way" % [stage.code(), stage.title])
	await _hunt(240.0, shot_name)
	await _wait_until(func() -> bool: return game.state == GameManager.State.RESULTS, 5.0)
	var value := game._stage_value(stage)
	_check(game.state == GameManager.State.RESULTS and Save.stage_stars(stage.id) > 0, "the aimbot completes %s" % stage.code())
	_report_stage(stage, value)


func _report_stage(stage: Stage, value: float) -> void:
	_summary.append("STAGE %s %s: %d stars with %s (two: %s, three: %s)" % [stage.code(), stage.title, Save.stage_stars(stage.id),
			stage.measure_text(value), stage.requirement_text(2), stage.requirement_text(3)])


var _failed := false


## Game feel: things the aimbot never does on its own (missing, hitting a
## combo step on cue, shooting a bomb), checked through their side effects.
## Options panel: volumes, comfort toggles, and that they are saved.
func _options_checks() -> void:
	var music_bus := AudioServer.get_bus_index(&"Music")
	var sfx_bus := AudioServer.get_bus_index(&"SFX")
	var music_db := AudioServer.get_bus_volume_db(music_bus)
	var sfx_db := AudioServer.get_bus_volume_db(sfx_bus)
	await _shoot_button("OPTIONS")
	_check(_find_button("BACK") != null and _find_button("RECENTER") == null, "OPTIONS replaces the main menu")
	await _shot("03b_options")

	await _shoot_button("MusicDown")
	await _shoot_button("MusicDown")
	_check(is_equal_approx(Save.music_volume, 0.8), "music volume steps down (now %.2f)" % Save.music_volume)
	_check(AudioServer.get_bus_volume_db(music_bus) < music_db - 1.0, "the music bus gets quieter")
	await _shoot_button("SfxDown")
	_check(is_equal_approx(Save.sfx_volume, 0.9), "effects volume steps down (now %.2f)" % Save.sfx_volume)
	_check(AudioServer.get_bus_volume_db(sfx_bus) < sfx_db - 0.5, "the effects bus gets quieter")

	# All the way down turns the music off; one step up brings it back.
	for i in 8:
		await _shoot_button("MusicDown")
	_check(not Save.music_enabled, "music volume 0 turns the music off")
	_check(not (_find_button("MusicDown", true) as Button3D).enabled, "the - button is disabled at 0")
	await _shoot_button("MusicUp")
	await _frames(5)
	_check(Save.music_enabled and is_equal_approx(Save.music_volume, 0.1), "one step up turns the music back on")

	await _shoot_button("SlowMotion")
	_check(not Save.slow_motion, "SLOW MOTION toggles off")
	Juice.instance.hitstop(0.2, 0.3)
	_check(is_equal_approx(Engine.time_scale, 1.0), "no hit-stop while slow motion is off")
	await _shoot_button("Flashes")
	_check(Save.reduced_flashes and Juice.flash_scale() < 1.0, "FLASHES toggles to reduced")

	# Everything above must be on disk already.
	var cfg := ConfigFile.new()
	_check(cfg.load(Save.TEST_PATH) == OK, "the settings file was written")
	_check(is_equal_approx(float(cfg.get_value("settings", "music_volume", -1.0)), 0.1), "music volume is saved")
	_check(is_equal_approx(float(cfg.get_value("settings", "sfx_volume", -1.0)), 0.9), "effects volume is saved")
	_check(cfg.get_value("settings", "slow_motion", true) == false, "slow motion is saved")
	_check(cfg.get_value("settings", "reduced_flashes", false) == true, "reduced flashes is saved")

	# Put everything back for the rest of the run.
	await _shoot_button("SlowMotion")
	await _shoot_button("Flashes")
	await _shoot_button("SfxUp")
	for i in 9:
		await _shoot_button("MusicUp")
	_check(Save.slow_motion and not Save.reduced_flashes, "comfort toggles switch back")
	_check(is_equal_approx(Save.music_volume, 1.0) and is_equal_approx(Save.sfx_volume, 1.0), "volumes step back up to full")
	_check(not (_find_button("MusicUp", true) as Button3D).enabled, "the + button is disabled at 100%")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(music_bus), music_db), "the music bus is back at its full level")
	Juice.instance.hitstop(0.2, 0.3)
	_check(Engine.time_scale < 0.5, "hit-stop works again with slow motion on")
	Juice.instance.reset()
	await _shoot_button("BACK")
	_check(_find_button("RECENTER") != null and _find_button("BACK") == null, "BACK returns to the main menu")


## QUIT must be shot twice. The real handler would close the test, so it is
## swapped for a counter; GameManager.quit_game itself is not exercised.
func _quit_checks() -> void:
	var menu := main.get_node("Menu") as Menu
	menu.quit_requested.disconnect(game.quit_game)
	menu.quit_requested.connect(func() -> void: _quits += 1)
	await _shoot_button("QUIT")
	_check(_quits == 0, "the first shot at QUIT does not quit")
	_check(_find_button("SURE?") != null, "QUIT asks for confirmation")
	await _wait_game_time(Menu.QUIT_CONFIRM_TIME + 0.4)
	_check(_find_button("QUIT") != null and _quits == 0, "the confirmation times out")
	await _shoot_button("QUIT")
	await _shoot_button("SURE?")
	_check(_quits == 1, "the second shot quits")
	_check(_find_button("QUIT") != null, "QUIT is disarmed afterwards")


func _juice_checks() -> void:
	var dome: Dome = main.get_node("Dome")
	var juice: Juice = main.get_node("Juice")
	var blaster := player.blasters[0]

	# Near miss: a beam passing just beside a bot makes it flinch.
	var bot := await _stage_bot(dome, BotModel.Kind.NORMAL)
	_check(bot != null, "staged a bot for the near miss")
	if bot == null:
		return
	# Finding it: its hatch lights a beacon, and no empty hatch looks like one.
	_check(bot.hatch.halo > 0.9, "a bot that is out lights the beacon behind its hatch")
	var empty: Hatch = null
	for h in dome.hatches:
		if h.powered and h.bot == null and h.glow <= 0.0:
			empty = h
	_check(empty != null and is_zero_approx(empty.halo) and not empty.color.is_equal_approx(bot.hatch.color),
			"an empty hatch has none, and is not the color of a bot's")
	# A bot behind you stays up longer than one in front, to give you time to turn.
	_aim(Vector3.FORWARD)
	await _frames(2)
	var ahead := game.director._turn_allowance(dome.hatch_at(1, 0))
	var behind := game.director._turn_allowance(dome.hatch_at(1, 5))
	_check(ahead < 0.2 * Director.TURN_ALLOWANCE and behind > 0.8 * Director.TURN_ALLOWANCE,
			"a bot behind you gets longer than one in front (+%.2f s against +%.2f s)" % [behind, ahead])

	var to_bot := bot.head_global() - player.head_position()
	_aim(to_bot + to_bot.cross(Vector3.UP).normalized() * 0.7)
	await _frames(2)
	game.streak = GameManager.COMBO_STEP
	var hit := blaster.fire()
	_check(hit != null and hit.target == null, "near-miss shot hits nothing")
	_check(bot._duck > 0.0, "a near miss makes the bot flinch")
	_check(game.streak == 0, "a miss breaks the combo")
	await _wait_game_time(0.7)

	# Combo step: the fifth hit in a row stops time for a beat and heats the arena.
	game.streak = GameManager.COMBO_STEP - 1
	_aim(bot.head_global() - player.head_position())
	await _frames(2)
	hit = blaster.fire()
	_check(hit != null and hit.target == bot, "staged bot is hit")
	_check(Engine.time_scale < 1.0, "a combo step triggers hit-stop")
	_check(game.multiplier() == 2, "multiplier went up")
	var flying := 0
	for o in Fx.instance._orbs:
		if o.active:
			flying += 1
	_check(flying > 0, "a kill sends score orbs toward the blaster")
	await _frames(3)
	_check(juice.heat_target > 0.0, "a combo heats the arena")
	await _wait_game_time(1.0)
	_check(is_equal_approx(Engine.time_scale, 1.0), "hit-stop ends by itself")
	_check(flying > 0 and not Fx.instance._orbs.any(func(o: Fx.Orb) -> bool: return o.active), "score orbs all land")

	# Bomb: the big one. Time lurches, the arena flashes red, the combo dies.
	var bomb := await _stage_bot(dome, BotModel.Kind.BOMB)
	_check(bomb != null, "staged a bomb")
	if bomb == null:
		return
	_aim(bomb.head_global() - player.head_position())
	await _frames(2)
	_check(is_zero_approx(bomb.hatch.halo), "a bomb gets no beacon")
	hit = blaster.fire()
	_check(hit != null and hit.target == bomb, "bomb is hit")
	_check(Engine.time_scale < 0.5, "a bomb triggers a heavy hit-stop")
	_check(dome.danger > 0.5, "a bomb flashes the dome red")
	_check(game.streak == 0, "a bomb breaks the combo")
	await _wait_game_time(1.0)
	_check(is_equal_approx(Engine.time_scale, 1.0), "time recovers after the bomb")


## Pops a bot of [param kind] out of a free hatch in front and waits until it is up.
func _stage_bot(dome: Dome, kind: BotModel.Kind) -> Bot:
	for attempt in 40:
		for h in dome.hatches:
			if h.is_free() and h.row <= 1 and absf(h.azimuth) < 1.0:
				game.spawn_bot(h, kind, 30.0, 0.1)
				var bot := h.bot
				await _wait_game_time(0.8)
				return bot
		await _frames(5)
	return null


func _check(ok: bool, what: String) -> void:
	_summary.append(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_failed = true


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait_game_time(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()


func _wait_until(cond: Callable, max_seconds: float) -> void:
	var t := 0.0
	while t < max_seconds and not cond.call():
		await get_tree().process_frame
		t += get_process_delta_time()


func _shot(file_name: String) -> void:
	if shots_dir == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots_dir.path_join(file_name + ".png"))
	print("screenshot ", file_name)


func _aim(dir: Vector3) -> void:
	var d := dir.normalized()
	var yaw := atan2(-d.x, -d.z)
	var pitch := asin(clampf(d.y, -1.0, 1.0))
	player.camera.rotation = Vector3(pitch, yaw, 0.0)


func _look_at_dir(dir: Vector3) -> void:
	_aim(dir)
	await _frames(3)


func _look_back() -> void:
	var f := player.head_forward()
	_aim(Vector3(-f.x, 0.15, -f.z))
	await _frames(4)


## The visible button with this label or node name, or null. Disabled buttons
## only count with [param include_disabled]. Looks in the menus unless
## [param root] says where else (the lab has buttons of its own).
func _find_button(key: String, include_disabled := false, root: Node = null) -> Button3D:
	for n in (root if root else main.get_node("Menu")).find_children("*", "", true, false):
		var b := n as Button3D
		if b and b.is_visible_in_tree() and (b.enabled or include_disabled) and (b.label.text == key or String(b.name) == key):
			return b
	return null


## Aims at the button with this label (or node name) and shoots it.
func _shoot_button(text: String, root: Node = null) -> void:
	await _frames(2)
	var target := _find_button(text, false, root)
	_check(target != null, "found button '%s'" % text)
	if target == null:
		return
	_aim(target.global_position - player.head_position())
	await _frames(3)
	var hit := player.blasters[0].fire()
	_check(hit != null and hit.target == target, "shot hits button '%s'" % text)
	await _frames(3)


## Snaps the aim to a point in the world and fires at once (so it works on
## things that move). Returns what the shot hit.
func _shoot_at(pos: Vector3) -> Targeting.Hit:
	var hit := await _snap_shot(pos)
	await _frames(4)
	return hit


## The same, but returns the moment the shot has landed.
func _snap_shot(pos: Vector3) -> Targeting.Hit:
	# The blaster refuses to fire again straight after a shot.
	while player.blasters[0]._cooldown > 0.0:
		await get_tree().process_frame
	_aim(pos - player.head_position())
	return player.blasters[0].fire()


## Shoots a bot until it is gone (armored ones take two).
func _zap(bot: Bot) -> void:
	for attempt in 3:
		if bot.is_out():
			await _shoot_at(bot.head_global())


func _bots_out(kind := -1) -> int:
	var n := 0
	for b in game.bots:
		if b.is_out() and (kind < 0 or int(b.kind) == kind):
			n += 1
	return n


# --- The Experimental Lab ------------------------------------------------------

## Its menu, the three ways out, and one pass through what makes each
## prototype tick. Starts and ends on the main menu.
func _lab_checks() -> void:
	var lab := main.get_node("Lab") as Lab
	await _shoot_button("EXPERIMENTAL")
	_check(_find_button("MEGA-MOLE") != null and _find_button("ARCADE") == null, "EXPERIMENTAL opens the lab's list of prototypes")
	_check(game.state == GameManager.State.MENU, "the lab's list is a menu: nothing is running yet")
	_check(lab.experiments.size() == 5, "the lab has five prototypes")
	await _shot("20_lab_menu")
	await _shoot_button("BACK")
	_check(_find_button("ARCADE") != null and _find_button("MEGA-MOLE") == null, "BACK returns from the lab to the main menu")
	await _shoot_button("EXPERIMENTAL")

	await _lab_boss(lab)
	await _lab_serpent(lab)
	await _lab_dodge(lab)
	await _lab_arsenal(lab)
	await _lab_choir(lab)
	await _lab_short_player(lab)

	_check(lab.current == null, "no prototype is left running")
	for e in lab.experiments:
		_check(not e.visible and not e.can_process(), "%s is switched off" % e.title)
	_check(game.hud.visible and game.radar.visible, "the arrows and the radar are back")
	await _shoot_button("BACK")
	_check(_find_button("ARCADE") != null, "back on the main menu after the lab")
	# The game proper still works after a tour of the lab.
	await _shoot_button("ARCADE")
	await _shoot_button("ZEN")
	await _wait_game_time(2.6)
	_check(game.state == GameManager.State.PLAYING, "a normal run starts after the lab")
	await _hunt(4.0, "26_after_lab")
	_check(game.whacked > 0, "and bots can be whacked in it")
	game.pause()
	await _frames(3)
	game.go_to_menu()


## Starts a prototype from its card and checks that it took over the arena.
func _enter(lab: Lab, title: String) -> Experiment:
	await _shoot_button(title)
	_check(game.state == GameManager.State.LAB and lab.current != null and lab.current.title == title, "%s starts from its card" % title)
	_check(_find_button("BACK") == null and _find_button("EXIT", false, lab) != null, "%s: the menu is gone and EXIT is up" % title)
	return lab.current


## A child's head height: the dome and the lab slide down to fit, but the
## EXIT button must stay above the floor.
func _lab_short_player(lab: Lab) -> void:
	var dome: Dome = main.get_node("Dome")
	player.scripted_lean = Vector2(0.0, -1.0)
	await _wait_game_time(0.8)
	var eye := player.head_position().y
	_check(eye < 1.15, "ducked to a child's eye height (%.2f m)" % eye)
	await _enter(lab, "ARSENAL")
	_check(dome.position.y < -0.4, "the dome comes down to a short player (%.2f m)" % dome.position.y)
	_check(is_equal_approx(lab.position.y, dome.position.y), "and the lab with it")
	var exit_button := _find_button("EXIT", false, lab)
	_check(exit_button != null and is_equal_approx(exit_button.global_position.y, Lab.EXIT_HEIGHT), "but EXIT stays above the floor (%.2f m)" % (exit_button.global_position.y if exit_button else -1.0))
	await _shoot_button("EXIT", lab)
	await _shoot_button("SURE?", lab)
	_check(game.state == GameManager.State.MENU, "and a short player can shoot it")
	player.scripted_lean = Vector2.ZERO
	await _wait_game_time(0.8)


func _lab_boss(lab: Lab) -> void:
	var boss := await _enter(lab, "MEGA-MOLE") as LabBoss
	_check(is_equal_approx(boss.roam, PI) and lab.stage == null, "from the lab, the boss may come up anywhere")
	var full := LabBoss.STAGES * LabBoss.HITS_PER_STAGE
	await _wait_until(func() -> bool: return boss.phase == LabBoss.Phase.SHIELDED, 6.0)
	await _wait_game_time(1.0)
	_check(boss.phase == LabBoss.Phase.SHIELDED, "the boss comes up shielded")
	_check(boss.cells.size() == LabBoss.CELLS[0] and _bots_out() == LabBoss.CELLS[0], "with %d power cells out" % LabBoss.CELLS[0])
	await _shot("21_boss")
	var hit: Targeting.Hit = await _shoot_at(boss._boss.global_position)
	_check(hit != null and hit.target == boss._target and boss.hp == full, "a shot at the shielded boss does no damage")

	# Its orbs: one shot down, then one let through.
	await _wait_until(func() -> bool: return not lab.active_orbs().is_empty(), 8.0)
	_check(not lab.active_orbs().is_empty(), "the shielded boss throws an orb")
	await _wait_game_time(0.5)
	var orb := lab.active_orbs()[0]
	hit = await _shoot_at(orb.global_position)
	_check(hit != null and hit.target == orb and not orb.active, "the orb can be shot down")
	var cells := boss.cells.size()
	await _wait_until(func() -> bool: return boss.cells.size() > cells, 12.0)
	_check(boss.cells.size() == cells + 1, "an orb that lands gives the shield another cell")
	_check(game.dome.danger > 0.0, "and flashes the arena")

	# Zap every cell: the shield drops.
	await _zap_cells(lab, boss)
	_check(boss.phase == LabBoss.Phase.STUNNED, "zapping every cell stuns the boss")
	for i in 3:
		await _shoot_at(boss._boss.global_position)
	_check(boss.hp == full - 3, "each shot on the stunned boss takes a hit point (%d left)" % boss.hp)
	for i in LabBoss.HITS_PER_STAGE - 3:
		await _shoot_at(boss._boss.global_position)
	_check(boss.stage == 1 and boss.phase == LabBoss.Phase.DUCKING, "%d hits end the stage and it ducks" % LabBoss.HITS_PER_STAGE)
	var was := boss._azimuth
	await _wait_until(func() -> bool: return boss.phase == LabBoss.Phase.SHIELDED, 8.0)
	await _wait_game_time(1.2)
	_check(absf(angle_difference(was, boss._azimuth)) > 1.0, "it comes back up somewhere else")
	_check(boss.cells.size() >= LabBoss.CELLS[1], "with more cells")
	_check(_bots_out(BotModel.Kind.BOMB) == LabBoss.BOMBS[1], "and a bomb among them")

	# Shooting the bomb recharges the shield.
	cells = boss.cells.size()
	for b in game.bots:
		if b.is_out() and b.kind == BotModel.Kind.BOMB:
			await _zap(b)
	await _wait_game_time(1.0)
	_check(boss.cells.size() == cells + 1, "shooting the bomb adds a cell")

	# Finish it.
	boss.hp = 1
	await _zap_cells(lab, boss)
	await _shoot_at(boss._boss.global_position)
	_check(boss.phase == LabBoss.Phase.DYING, "the last hit point brings it down")
	await _wait_until(func() -> bool: return boss.phase == LabBoss.Phase.DEAD, 8.0)
	_check(boss.phase == LabBoss.Phase.DEAD and boss.best_time > 0.0, "it dies and the time is kept (%s)" % Experiment.format_time(boss.best_time))
	await _wait_game_time(1.5)
	_check(is_equal_approx(Engine.time_scale, 1.0), "time runs normally after the finale")
	_check(_find_button("AGAIN", false, lab) != null, "AGAIN is offered")
	await _shot("21b_boss_defeated")
	await _shoot_button("AGAIN", lab)
	_check(boss.hp == full and boss.stage == 0 and _find_button("AGAIN", false, lab) == null, "AGAIN starts the fight over")

	# EXIT has to be shot twice.
	await _shoot_button("EXIT", lab)
	_check(game.state == GameManager.State.LAB and _find_button("SURE?", false, lab) != null, "the first shot at EXIT only arms it")
	await _wait_game_time(Lab.EXIT_CONFIRM_TIME + 0.4)
	_check(_find_button("EXIT", false, lab) != null, "and it disarms again")
	await _shoot_button("EXIT", lab)
	await _shoot_button("SURE?", lab)
	_check(game.state == GameManager.State.MENU and _find_button("MEGA-MOLE") != null, "the second shot returns to the lab's list")
	_check(not boss._boss.is_visible_in_tree() and lab.active_orbs().is_empty(), "nothing of the boss is left behind")


## Shoots power cells until none are left (the boss may add more meanwhile).
func _zap_cells(lab: Lab, boss: LabBoss) -> void:
	for attempt in 30:
		if boss.cells.is_empty() or boss.phase != LabBoss.Phase.SHIELDED:
			break
		# Orbs on their way in would land and add cells: clear them first.
		for orb in lab.active_orbs():
			await _shoot_at(orb.global_position)
		if not boss.cells.is_empty():
			await _zap(boss.cells[0])
	await _frames(3)


func _lab_serpent(lab: Lab) -> void:
	var serpent := await _enter(lab, "SERPENT") as LabSerpent
	await _wait_until(func() -> bool: return serpent._head_alive and serpent._segments[LabSerpent.START_SEGMENTS - 1].grow >= 1.0, 6.0)
	_check(serpent.wave == 1 and serpent.body_left() == LabSerpent.START_SEGMENTS, "the first serpent has %d segments" % LabSerpent.START_SEGMENTS)
	var head_pos := serpent._head.global_position
	await _wait_game_time(1.0)
	_check(serpent._head.global_position.distance_to(head_pos) > 1.0, "and it flies")
	var spread := serpent._segments[0].global_position.distance_to(serpent._segments[1].global_position)
	_check(absf(spread - LabSerpent.SPACING) < 0.12, "its segments keep their spacing (%.2f m)" % spread)
	await _shot("22_serpent")

	var hit: Targeting.Hit = await _shoot_at(serpent._head.global_position)
	_check(hit != null and hit.target == serpent._head and serpent._head_alive, "the head shrugs shots off while it has a body")

	# Two hits build a combo, a miss loses it.
	await _shoot_at(serpent._segments[0].global_position)
	await _shoot_at(serpent._segments[1].global_position)
	_check(serpent.combo == 2 and serpent.score == 200, "two segments: combo 2, 200 points")
	_check(serpent.body_left() == LabSerpent.START_SEGMENTS - 2, "shot segments are gone")
	await _shoot_at(player.head_position() + Vector3(0.0, 5.0, 0.3))
	_check(serpent.combo == 0, "a miss breaks the combo")
	await _wait_game_time(0.8)
	spread = serpent._head.global_position.distance_to(serpent._segments[2].global_position)
	_check(spread < LabSerpent.SPACING * 1.6, "the body closes the gap behind the head (%.2f m)" % spread)

	# A gold segment takes its neighbours with it.
	var gold := serpent._segments[LabSerpent.GOLD_EVERY - 1]
	var left := serpent.body_left()
	_check(gold.golden and gold.alive, "every fourth segment is gold")
	await _shoot_at(gold.global_position)
	await _wait_game_time(0.5)
	_check(serpent.body_left() == left - 3, "a gold segment sets off the one on each side")

	for seg in serpent._segments:
		if seg.alive:
			await _shoot_at(seg.global_position)
	await _wait_game_time(0.4)
	_check(serpent.body_left() == 0 and serpent._head_alive, "with its body gone the head is left")
	hit = await _snap_shot(serpent._head.global_position)
	_check(hit != null and hit.target == serpent._head and not serpent._head_alive, "and now one shot finishes it")
	_check(Engine.time_scale < 1.0, "with a beat of slow motion")
	await _wait_until(func() -> bool: return serpent.wave == 2, 5.0)
	_check(serpent.wave == 2 and serpent.body_left() == LabSerpent.START_SEGMENTS + LabSerpent.SEGMENTS_PER_WAVE, "the next serpent is longer")

	# Out through the pause button.
	player.menu_pressed.emit()
	await _frames(3)
	_check(game.state == GameManager.State.MENU and _find_button("SERPENT") != null, "the pause button leaves a prototype")
	_check(not serpent._head.is_visible_in_tree(), "and the serpent is gone")


func _lab_dodge(lab: Lab) -> void:
	var dome: Dome = main.get_node("Dome")
	var dodge := await _enter(lab, "DODGE!") as LabDodge
	_check(dome.sector_half < PI, "only the front of the dome is live")
	dodge.hearts = 50 # Room to stage things without the round ending.

	# The first orb is a plain one: shoot it down.
	await _wait_until(func() -> bool: return not lab.active_orbs().is_empty(), 10.0)
	_check(not lab.active_orbs().is_empty(), "a bot fires an orb at the player")
	await _wait_game_time(0.4)
	var orb := lab.active_orbs()[0]
	var away := orb.global_position.distance_to(player.head_position())
	await _wait_game_time(0.3)
	_check(not orb.armored and orb.global_position.distance_to(player.head_position()) < away, "the first one is blue, and on its way")
	var score := dodge.score
	var hit: Targeting.Hit = await _shoot_at(orb.global_position)
	_check(hit != null and hit.target == orb and not orb.active and dodge.score > score, "a blue orb can be shot down, for points")

	# The second is a red one: shots bounce off, so lean out of its way.
	await _wait_until(func() -> bool: return lab.active_orbs().any(func(o: LabOrb) -> bool: return o.armored), 12.0)
	var spikes := lab.active_orbs().filter(func(o: LabOrb) -> bool: return o.armored)
	_check(not spikes.is_empty(), "the second orb is a red one")
	if spikes.is_empty():
		return
	var spike: LabOrb = spikes[0]
	await _shot("23_dodge")
	hit = await _shoot_at(spike.global_position)
	_check(hit != null and hit.target == spike and spike.active, "a red orb shrugs the shot off")
	var hearts := dodge.hearts
	var dodged := dodge.dodged
	player.scripted_lean = Vector2(1.0, 0.0)
	await _wait_until(func() -> bool: return dodge.dodged > dodged, 8.0)
	_check(dodge.dodged == dodged + 1 and dodge.hearts == hearts, "leaning aside dodges it")
	# Sideways as the camera sees it, so measure along the floor.
	var moved := Vector2(player.head_position().x, player.head_position().z).length()
	_check(moved > 0.4, "(the head really moved: %.2f m)" % moved)
	player.scripted_lean = Vector2.ZERO
	await _wait_game_time(0.6)

	# Standing still gets you hit.
	hearts = dodge.hearts
	await _wait_until(func() -> bool: return dodge.hearts < hearts, 15.0)
	_check(dodge.hearts == hearts - 1, "an orb that reaches the head costs a life")
	_check(dome.danger > 0.5, "and flashes the arena red")
	await _wait_game_time(1.0)

	# Zap a bot before it fires.
	var early: Bot = null
	for attempt in 600:
		for s in dodge._shooters:
			if s.bot and not s.fired and s.bot.is_target_active():
				early = s.bot
		if early:
			break
		await get_tree().process_frame
	_check(early != null, "caught a bot still charging")
	if early:
		score = dodge.score
		await _zap(early)
		_check(dodge.score >= score + 150, "zapping it first is worth a bonus")

	# Out of lives: the round ends and AGAIN restarts it.
	dodge.hearts = 1
	await _wait_until(func() -> bool: return dodge.over, 25.0)
	_check(dodge.over and dodge.hearts == 0, "the last life ends the round")
	_check(dodge.best == dodge.score and lab.active_orbs().is_empty(), "the score is kept and the orbs are cleared")
	await _wait_game_time(1.0)
	await _shoot_button("AGAIN", lab)
	_check(not dodge.over and dodge.hearts == LabDodge.HEARTS and dodge.score == 0, "AGAIN starts a fresh round")

	# Out by losing focus (the headset coming off).
	player.focus_lost.emit()
	await _frames(3)
	_check(game.state == GameManager.State.MENU and _find_button("DODGE!") != null, "losing focus leaves a prototype")
	_check(is_equal_approx(dome.sector_half, PI), "and the whole dome is live again")


func _lab_arsenal(lab: Lab) -> void:
	var arsenal := await _enter(lab, "ARSENAL") as LabArsenal
	await _wait_until(func() -> bool: return _bots_out() >= 7, 10.0)
	_check(_bots_out() >= 7, "the dome fills with bots to shoot (%d)" % _bots_out())
	_check(arsenal.weapon == LabArsenal.Weapon.CHAIN, "it starts on chain lightning")

	# Chain lightning, on a staged row of four bots with nothing else out.
	var dome: Dome = main.get_node("Dome")
	arsenal._spawn_timer = 1.0e9
	for b in game.bots:
		b.force_hide()
	await _wait_until(func() -> bool: return game.active_bot_count() == 0, 5.0)
	var row: Array[Hatch] = []
	for k in 4:
		row.append(dome.hatch_at(2, k))
	# A hatch rests for a moment after its bot leaves.
	await _wait_until(func() -> bool: return row.all(func(h: Hatch) -> bool: return h.is_free()), 8.0)
	for h in row:
		game.spawn_bot(h, BotModel.Kind.NORMAL, 30.0, 0.1)
	await _wait_until(func() -> bool: return _bots_out() == 4, 5.0)
	await _wait_game_time(0.5)
	_check(_bots_out() == 4 and row.all(func(h: Hatch) -> bool: return h.bot != null), "four bots staged side by side")
	if row.any(func(h: Hatch) -> bool: return h.bot == null):
		return
	var step := row[0].mouth_global(dome).distance_to(row[1].mouth_global(dome))
	_check(step < LabArsenal.CHAIN_RANGE and step * 2.0 > LabArsenal.CHAIN_RANGE, "a chain reaches the next hatch but not the one after (%.1f m apart)" % step)
	var zapped := arsenal.zapped
	await _snap_shot(row[0].bot.head_global())
	_check(arsenal.zapped == zapped + 1, "the shot itself zaps one bot")
	await _frames(4)
	await _shot("24_arsenal_chain")
	await _wait_game_time(0.7)
	_check(arsenal.zapped == zapped + 4, "and chain lightning jumps down the row to the rest (%d zapped)" % (arsenal.zapped - zapped))
	_check(arsenal.best_chain == 4, "the chain is counted")
	arsenal._spawn_timer = 0.0

	await _shoot_button("SCATTER", lab)
	_check(arsenal.weapon == LabArsenal.Weapon.SCATTER, "shooting a pod switches weapon")
	await _wait_until(func() -> bool: return _bots_out() >= 5 and _front_bot() != null, 10.0)
	var live := func() -> int:
		var n := 0
		for b in lab._beams:
			if b.age < b.life:
				n += 1
		return n
	await _wait_game_time(0.4)
	await _snap_shot(_front_bot().head_global())
	_check(live.call() >= LabArsenal.PELLETS, "a scatter shot is a cone of beams (%d)" % live.call())
	await _frames(4)

	await _shoot_button("BLACK HOLE", lab)
	_check(arsenal._hole_t < 0.0, "shooting the pod itself opens no black hole")
	await _wait_until(func() -> bool: return _bots_out() >= 6, 8.0)
	zapped = arsenal.zapped
	await _shoot_at(player.head_position() + Vector3(0.1, 0.6, -4.0))
	_check(arsenal._hole_t >= 0.0 and arsenal._hole.is_visible_in_tree(), "a shot opens a black hole")
	var where := arsenal._hole.global_position
	await _shoot_at(player.head_position() + Vector3(2.0, 0.6, -3.0))
	_check(arsenal._hole.global_position.is_equal_approx(where), "only one at a time")
	await _wait_game_time(0.5)
	await _shot("24b_arsenal_hole")
	await _wait_until(func() -> bool: return arsenal._hole_t < 0.0, 6.0)
	_check(arsenal._hole_t < 0.0 and not arsenal._hole.visible, "it closes by itself")
	_check(arsenal.swallowed >= 4, "having swallowed the bots around it (%d)" % arsenal.swallowed)
	_check(arsenal.zapped >= zapped + arsenal.swallowed, "which all count")
	_check(not arsenal._ghosts.any(func(g: LabArsenal.Ghost) -> bool: return g.active or g.model.visible), "none are left hanging in the air")
	await _wait_game_time(1.0)
	_check(is_equal_approx(Engine.time_scale, 1.0), "time runs normally after the burst")

	await _shoot_button("EXIT", lab)
	await _shoot_button("SURE?", lab)
	_check(game.state == GameManager.State.MENU, "EXIT leaves the arsenal")


func _front_bot() -> Bot:
	var best: Bot = null
	var best_angle := INF
	for b in game.bots:
		if b.is_target_active() and b.kind == BotModel.Kind.NORMAL:
			var a := Vector3(0.0, 0.1, -1.0).angle_to(b.head_global() - player.head_position())
			if a < best_angle:
				best_angle = a
				best = b
	return best


func _lab_choir(lab: Lab) -> void:
	var dome: Dome = main.get_node("Dome")
	var choir := await _enter(lab, "BOT CHOIR") as LabChoir
	_check(not game.hud.visible and not game.radar.visible, "the choir hides the arrows and the radar")
	_check(game.bots.size() >= dome.hatches.size(), "there is a bot for every hatch (%d)" % game.bots.size())
	_check(Sfx._music_name == &"", "the game's music stops for it")
	for sound in LabChoir.DRUMS + [&"choir_bass", &"choir_voice", &"choir_bell"]:
		_check(Sfx.has_sound(sound), "sound '%s' is loaded" % sound)
	await _wait_game_time(2.5)
	_check(choir.singers() == LabChoir.DEMO.size() and _bots_out() == LabChoir.DEMO.size(), "the first visit starts with a demo loop (%d singers)" % choir.singers())
	var played := choir.notes_played
	await _wait_game_time(60.0 / float(choir.bpm()) * 4.0)
	_check(choir.notes_played - played == LabChoir.DEMO.size(), "one lap of the dome plays every singer once (%d notes)" % (choir.notes_played - played))
	await _shot("25_choir")

	# Shoot an empty hatch: a singer moves in. Shoot it: it leaves.
	var h := dome.hatch_at(LabChoir.Row.VOICE, 1)
	_check(not choir.pattern[h.index] and h.bot == null, "a hatch that is empty")
	var pad := choir._pads[h.index]
	var hit: Targeting.Hit = await _shoot_at(pad.global_position)
	_check(hit != null and hit.target == pad and choir.pattern[h.index], "shooting it adds it to the loop")
	await _wait_game_time(0.8)
	_check(h.bot != null and h.bot.state == Bot.State.UP, "and a bot pops up to stay")
	await _wait_game_time(3.0)
	_check(h.bot != null and h.bot.state == Bot.State.UP, "(it is still there later)")
	var singer := h.bot
	hit = await _shoot_at(singer.head_global())
	_check(hit != null and hit.target == singer and not choir.pattern[h.index], "shooting a singer takes it out of the loop")
	await _wait_game_time(1.0)
	_check(h.bot == null, "and it is gone, helmet and all, after one shot")

	await _shoot_button("TEMPO", lab)
	_check(choir.bpm() == LabChoir.TEMPOS[2], "TEMPO speeds the loop up (%d BPM)" % choir.bpm())
	await _shoot_button("CLEAR", lab)
	_check(choir.singers() == 0, "CLEAR empties the loop")
	await _wait_game_time(1.0)
	_check(_bots_out() == 0, "and every singer goes home")
	await _shoot_button("SHUFFLE", lab)
	var picked := choir.singers()
	_check(picked >= 15, "SHUFFLE picks a new loop (%d singers)" % picked)
	await _wait_game_time(2.5)
	_check(_bots_out() == picked, "and they all turn up")

	# The loop is still there after leaving and coming back.
	player.menu_pressed.emit()
	await _wait_game_time(1.0)
	_check(game.state == GameManager.State.MENU and Sfx._music_name == &"music_menu", "leaving brings the menu music back")
	await _shoot_button("BOT CHOIR")
	await _wait_game_time(3.0)
	_check(choir.singers() == picked and _bots_out() == picked, "the loop is kept between visits")
	player.menu_pressed.emit()
	await _wait_game_time(0.8)


## Plays like a (slightly too good) human: turns toward the nearest bot that
## isn't a bomb and fires when lined up. Grabs one screenshot mid-way.
func _hunt(seconds: float, shot_name: String) -> void:
	var t := 0.0
	var shot_taken := false
	var turn_speed := 5.0
	while t < seconds and game.state == GameManager.State.PLAYING:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		var head := player.head_position()
		var fwd := player.head_forward()
		var best: Bot = null
		var best_angle := INF
		for b in game.bots:
			if not b.is_target_active() or b.kind == BotModel.Kind.BOMB:
				continue
			var a := fwd.angle_to(b.head_global() - head)
			if a < best_angle:
				best_angle = a
				best = b
		if best == null:
			continue
		var want := (best.head_global() - head).normalized()
		var dir := fwd.slerp(want, clampf(turn_speed * dt / maxf(best_angle, 0.001), 0.0, 1.0))
		_aim(dir)
		if not shot_taken and t > seconds * 0.5 and best_angle < 0.6:
			await _shot(shot_name)
			shot_taken = true
		if fwd.angle_to(want) < 0.03:
			player.blasters[0].fire()
