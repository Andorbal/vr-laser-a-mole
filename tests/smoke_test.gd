extends Node
## Automated play-through for testing without a headset.
##
##   godot --path . res://tests/smoke_test.tscn --fixed-fps 30 -- [--shots=/abs/dir] [--quick]
##
## Shoots the menu buttons, plays every mode with an auto-aiming "player",
## exercises pause/resume, prints a summary and exits with code 1 if any
## engine error was logged. With --shots it also saves screenshots
## (needs a real renderer, i.e. not --headless).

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
var counter := ErrorCounter.new()
var _summary: PackedStringArray = []
var _ranks_revealed := 0
var _fireworks_at_reveal := 0
var _quits := 0


func _ready() -> void:
	OS.add_logger(counter)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots_dir = arg.trim_prefix("--shots=")
			DirAccess.make_dir_recursive_absolute(shots_dir)
		elif arg == "--quick":
			quick = true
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
	_check(not player.xr_active, "desktop fallback active without a headset")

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

	# --- Blitz -------------------------------------------------------------
	await _shoot_button("BLITZ")
	_check(game.state == GameManager.State.COUNTDOWN, "BLITZ button starts the countdown")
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
	await _shoot_button("SURVIVAL")
	await _wait_game_time(2.6)
	await _hunt(10.0 if quick else 20.0, "10_survival")
	var lives_before := game.lives
	await _wait_until(func() -> bool: return game.state == GameManager.State.RESULTS, 120.0)
	_check(game.state == GameManager.State.RESULTS, "survival ends when lives run out (had %d)" % lives_before)
	_summary.append("SURVIVAL: score %d, whacked %d/%d, escapes %d" % [game.score, game.whacked, game.spawned, game.escapes])

	# --- Zen ----------------------------------------------------------------
	await _shoot_button("MENU")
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
	_check(game.state == GameManager.State.MENU, "QUIT RUN returns to menu")
	_check(Save.best_score("blitz") == blitz_best, "an abandoned run does not save its score")

	await _frames(10)
	_check(is_equal_approx(Engine.time_scale, 1.0), "time scale is back to 1 at the end")
	print("\n===== SMOKE TEST SUMMARY =====")
	for line in _summary:
		print(line)
	print("engine errors logged: %d" % counter.errors)
	for m in counter.messages:
		print("  ", m)
	get_tree().quit(1 if counter.errors > 0 or _failed else 0)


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


## The visible menu button with this label or node name, or null. Disabled
## buttons only count with [param include_disabled].
func _find_button(key: String, include_disabled := false) -> Button3D:
	for n in main.get_node("Menu").find_children("*", "", true, false):
		var b := n as Button3D
		if b and b.is_visible_in_tree() and (b.enabled or include_disabled) and (b.label.text == key or String(b.name) == key):
			return b
	return null


## Aims at the menu button with this label (or node name) and shoots it.
func _shoot_button(text: String) -> void:
	await _frames(2)
	var target := _find_button(text)
	_check(target != null, "found button '%s'" % text)
	if target == null:
		return
	_aim(target.global_position - player.head_position())
	await _frames(3)
	var hit := player.blasters[0].fire()
	_check(hit != null and hit.target == target, "shot hits button '%s'" % text)
	await _frames(3)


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
