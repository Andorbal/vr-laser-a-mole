extends Node
## Renders a fixed set of screenshots for reviewing the look (needs a real
## renderer, not --headless):
##
##   godot --path . res://tests/screenshots.tscn --fixed-fps 30 -- --shots=/abs/dir
##
## Add --minimized after the "--" to keep the window out of the way,
## --reduced-flashes to render with that comfort option on, and --lab-only to
## render just the Experimental Lab.

const WATCHDOG_SECONDS := 240.0

var _watchdog := WATCHDOG_SECONDS
var _step := "start" ## What the script is doing, for the watchdog's report.

var main: Node3D
var game: GameManager
var player: PlayerRig
var shots_dir := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots_dir = arg.trim_prefix("--shots=")
		if arg.begins_with("--watchdog="):
			_watchdog = float(arg.trim_prefix("--watchdog="))
		if arg == "--minimized":
			# Keeps the window out of the way; the shots come out the same.
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
	if shots_dir == "":
		shots_dir = OS.get_user_data_dir().path_join("screenshots")
	DirAccess.make_dir_recursive_absolute(shots_dir)
	Save.use_test_profile()
	if OS.get_cmdline_user_args().has("--reduced-flashes"):
		Save.set_reduced_flashes(true)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run.call_deferred()


## Watchdog. A script error stops _run without closing the window, so give up
## after WATCHDOG_SECONDS. Measured on the wall clock: engine timers follow the
## simulated clock, which --fixed-fps and hit-stop both detach from real time.
func _process(_delta: float) -> void:
	if Time.get_ticks_msec() > _watchdog * 1000.0:
		set_process(false)
		_fail("timed out after %d s at step '%s' (time scale %.2f, game state %s)" % [
				int(_watchdog), _step, Engine.time_scale, game.state if game else -1])


func _fail(why: String) -> void:
	printerr("SCREENSHOTS FAILED: ", why)
	get_tree().quit(1)


func _run() -> void:
	game = main.get_node("Game")
	player = main.get_node("Player")
	await _frames(40)
	if not OS.get_cmdline_user_args().has("--lab-only"):
		await _game_shots()
		await _campaign_shots()
	await _lab_shots()
	get_tree().quit()


func _game_shots() -> void:
	_aim(Vector3(0.0, -0.05, -1.0))
	await _shot("menu")
	(main.get_node("Menu") as Menu).show_options()
	await _wait(0.6)
	_aim(Vector3(0.0, -0.03, -1.0))
	await _shot("options")
	game.go_to_menu()

	game.start_mode(game.modes[0])
	await _wait(3.0)
	# Stage a busy moment in front of the player.
	var dome: Dome = main.get_node("Dome")
	var kinds: Array[BotModel.Kind] = [BotModel.Kind.NORMAL, BotModel.Kind.GOLDEN, BotModel.Kind.ARMORED, BotModel.Kind.BOMB, BotModel.Kind.MEDIC, BotModel.Kind.NORMAL]
	var spots: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 10), Vector2i(0, 1), Vector2i(0, 10), Vector2i(2, 0), Vector2i(0, 0)]
	# The spawner may already have put a bot in one of these hatches, and
	# spawn_bot skips a hatch that is taken. Evict until all six are free.
	for attempt in 150:
		var all_free := true
		for spot in spots:
			var h := dome.hatch_at(spot.x, spot.y)
			# Once per bot: force_hide restarts a retreat that is under way.
			if h.bot and h.bot.state != Bot.State.RETREAT and h.bot.state != Bot.State.DYING:
				print("staging: evicting a bot from hatch ", spot)
				h.bot.force_hide()
			h.cooldown = 0.0
			all_free = all_free and h.is_free()
		if all_free:
			break
		await get_tree().process_frame
	for i in spots.size():
		var h := dome.hatch_at(spots[i].x, spots[i].y)
		game.spawn_bot(h, kinds[i], 30.0, 0.2)
		if h.bot == null or h.bot.kind != kinds[i]:
			_fail("could not stage a bot in hatch %s" % spots[i])
			return
	await _wait(1.0)
	_aim(Vector3(0.0, 0.12, -1.0))
	await _shot("bots_front")
	# Close look at one bot.
	var close := dome.hatch_at(1, 0)
	_aim(close.bot.head_global() - player.head_position())
	var cam := player.camera
	var fov := cam.fov
	cam.fov = 22.0
	await _frames(2)
	await _shot("bot_closeup")
	var armored := dome.hatch_at(0, 1)
	_aim(armored.bot.head_global() - player.head_position())
	await _frames(2)
	await _shot("armored_closeup")
	cam.fov = fov
	_aim(close.bot.head_global() - player.head_position())
	await _frames(2)
	# Shoot it and catch the explosion.
	player.blasters[0].fire()
	await _frames(4)
	await _shot("explosion")
	await _frames(4)
	await _shot("orbs")
	await _frames(6)
	await _shot("popup")
	# Near miss: the beam passes beside a bot, which flinches.
	var low := dome.hatch_at(0, 0)
	var to_low := low.bot.head_global() - player.head_position()
	_aim(to_low + to_low.cross(Vector3.UP).normalized() * 0.7)
	await _frames(2)
	player.blasters[0].fire()
	await _frames(3)
	await _shot("near_miss")
	# Combo step on a golden bot: the fifth hit in a row.
	game.streak = GameManager.COMBO_STEP - 1
	var gold := dome.hatch_at(1, 10)
	_aim(gold.bot.head_global() - player.head_position())
	await _frames(2)
	player.blasters[0].fire()
	await _frames(6)
	await _shot("combo")
	_aim(Vector3(0.0, -0.1, -1.0))
	await _frames(14)
	await _shot("combo_wave")
	# A hot arena: what a x8 combo looks like.
	# (Held every frame, because a stray bot escaping would reset the streak.)
	for i in 40:
		game.streak = GameManager.COMBO_STEP * (GameManager.MAX_MULTIPLIER - 1)
		await get_tree().process_frame
	await _shot("heat")
	# Shooting a bomb.
	var bomb := dome.hatch_at(0, 10)
	_aim(bomb.bot.head_global() - player.head_position())
	await _frames(2)
	player.blasters[0].fire()
	await _frames(5)
	await _shot("bomb")
	await _wait(1.0)
	_aim(Vector3(0.0, 0.12, -1.0))
	# Bots behind the player: HUD arrows. (Blitz never powers those hatches.)
	dome.set_sector(PI, false)
	for k in [4, 5, 6]:
		var h := dome.hatch_at(1, k)
		if h.is_free():
			game.spawn_bot(h, BotModel.Kind.NORMAL, 30.0, 0.2)
	await _wait(0.8)
	_aim(Vector3(0.0, 0.0, -1.0))
	await _shot("hud_arrows")
	_aim(Vector3(0.0, -0.75, -0.66))
	await _shot("radar")
	_aim(Vector3(0.0, 0.0, 1.0))
	await _shot("behind")
	# Pause menu.
	_aim(Vector3(0.0, -0.12, -1.0))
	await _frames(3)
	_step = "pausing"
	game.pause()
	_step = "paused, waiting"
	await _wait(0.6)
	await _shot("pause")
	game.resume()
	await _wait(0.9)
	# Results screen.
	_aim(Vector3(0.0, -0.05, -1.0))
	game.score = 23456
	game.whacked = 51
	game.spawned = 63
	game.shots = 70
	game.shots_hit = 55
	game.best_streak = 19
	game.end_run("TIME UP!")
	await _wait(0.9)
	await _shot("results_rolling")
	await _wait(1.6)
	await _shot("results")
	_aim(Vector3(0.0, 0.42, -1.0))
	await _wait(0.8)
	await _shot("fireworks")
	# Zen results: no rank letter.
	game.go_to_menu()
	game.start_mode(game.modes[2])
	await _wait(3.0)
	_aim(Vector3(0.0, -0.05, -1.0))
	game.score = 12340
	game.whacked = 38
	game.spawned = 41
	game.shots = 52
	game.shots_hit = 38
	game.best_streak = 14
	game.pause()
	game.quit_run()
	await _wait(2.8)
	await _shot("results_zen")
	game.go_to_menu()


## The campaign: its list of stages part-way through, and one stage from
## briefing to results, won and lost.
func _campaign_shots() -> void:
	_step = "campaign"
	var stages := Campaign.stages()
	Save.submit_stage(stages[0].id, 3, 14.0, true)
	Save.submit_stage(stages[1].id, 2, 9200.0, false)
	Save.submit_stage(stages[2].id, 1, 7000.0, false)
	game.go_to_menu()
	await _wait(0.8)
	_aim(Vector3(0.0, -0.05, -1.0))
	await _shot("menu_progress")
	game.go_to_campaign()
	await _wait(0.8)
	_aim(Vector3(0.0, -0.03, -1.0))
	await _shot("campaign")
	var hats := stages[3]
	game.start_mode(hats)
	await _wait(1.0)
	await _shot("stage_briefing")
	await _wait(GameManager.BRIEFING_TIME + 4.0)
	_aim(Vector3(0.0, 0.05, -1.0))
	await _shot("stage_play")
	# Won with shots to spare: two stars.
	game.shots_left = 5
	game.shots = hats.shots - 5
	game.shots_hit = 18
	game.spawned = hats.roster_size() + 1
	game.best_streak = 11
	game.whacked = hats.roster_size()
	_aim(Vector3(0.0, -0.05, -1.0))
	await _wait(0.9)
	await _shot("stage_results_landing")
	await _wait(2.0)
	await _shot("stage_results")
	# Lost: out of shots.
	game.start_mode(hats)
	await _wait(GameManager.BRIEFING_TIME + 3.5)
	game.shots_left = 0
	await _wait(2.5)
	await _shot("stage_failed")
	game.go_to_menu()


## The Experimental Lab: its menu, then a few staged moments from each prototype.
func _lab_shots() -> void:
	var menu := main.get_node("Menu") as Menu
	var lab := main.get_node("Lab") as Lab
	var blaster := player.blasters[0]
	await _wait(0.8)
	_aim(Vector3(0.0, -0.2, -1.0))
	await _shot("lab_button")
	menu.show_lab()
	await _wait(0.8)
	_aim(Vector3(0.0, -0.05, -1.0))
	await _shot("lab_menu")

	# --- MEGA-MOLE ---------------------------------------------------------
	game.start_experiment(0)
	var boss := lab.current as LabBoss
	await _wait(0.5)
	await _shot("lab_intro")
	await _until(func() -> bool: return boss.phase == LabBoss.Phase.RISING, 5.0)
	await _wait(0.45)
	_aim(Vector3(0.0, 0.08, -1.0))
	await _shot("boss_rising")
	await _until(func() -> bool: return boss.phase == LabBoss.Phase.SHIELDED, 5.0)
	await _wait(1.3)
	await _shot("boss_shielded")
	await _until(func() -> bool: return not lab.active_orbs().is_empty(), 8.0)
	await _wait(1.6)
	await _shot("boss_orb")
	for cell: Bot in boss.cells.duplicate():
		cell.on_shot(cell.head_global(), blaster)
	await _wait(0.7)
	await _shot("boss_stunned")
	_aim(boss._boss.global_position - player.head_position())
	for i in 3:
		blaster.fire()
		await _frames(4)
	await _shot("boss_hit")
	boss.hp = 1
	blaster.fire()
	await _wait(1.3)
	_aim(Vector3(0.0, 0.14, -1.0))
	await _shot("boss_dying")
	await _wait(1.45)
	await _shot("boss_finale")
	await _wait(2.2)
	await _shot("boss_defeated")
	_aim(Vector3(0.0, -0.75, -0.66))
	await _shot("lab_exit")
	game.exit_experiment()

	# --- SERPENT -----------------------------------------------------------
	game.start_experiment(1)
	var serpent := lab.current as LabSerpent
	await _wait(4.2)
	_aim(serpent._head.global_position - player.head_position())
	await _shot("serpent")
	var seg := serpent._segments[3]
	_aim(seg.global_position - player.head_position())
	blaster.fire()
	await _frames(4)
	await _shot("serpent_pop")
	await _wait(1.5)
	for s in serpent._segments:
		if s.alive:
			s.on_shot(s.global_position, blaster)
			await _frames(3)
	await _wait(0.5)
	_aim(serpent._head.global_position - player.head_position())
	await _shot("serpent_head")
	game.exit_experiment()

	# --- DODGE! ------------------------------------------------------------
	game.start_experiment(2)
	var dodge := lab.current as LabDodge
	_aim(Vector3(0.0, 0.05, -1.0))
	await _until(func() -> bool: return dodge._shooters.any(func(s: LabDodge.Shooter) -> bool: return s.bot != null and not s.fired and s.bot.state == Bot.State.UP), 8.0)
	await _wait(0.45)
	for s in dodge._shooters:
		if s.bot and not s.fired:
			_aim(s.bot.head_global() - player.head_position())
	await _shot("dodge_charge")
	await _until(func() -> bool: return not lab.active_orbs().is_empty(), 8.0)
	await _wait(1.0)
	_aim(lab.active_orbs()[0].global_position - player.head_position())
	await _shot("dodge_orb")
	await _until(func() -> bool: return lab.active_orbs().any(func(o: LabOrb) -> bool: return o.armored), 12.0)
	await _wait(1.3)
	for o in lab.active_orbs():
		if o.armored:
			_aim(o.global_position - player.head_position())
	await _shot("dodge_spike")
	await _until(func() -> bool: return dodge.hearts < LabDodge.HEARTS, 8.0)
	await _frames(3)
	await _shot("dodge_hit")
	game.exit_experiment()

	# --- ARSENAL -----------------------------------------------------------
	game.start_experiment(3)
	var arsenal := lab.current as LabArsenal
	_aim(Vector3(0.0, 0.1, -1.0))
	await _wait(4.5)
	await _shot("arsenal")
	_aim_at_front_bot()
	blaster.fire()
	await _frames(5)
	await _shot("arsenal_chain")
	arsenal.select(LabArsenal.Weapon.SCATTER)
	await _wait(3.0)
	_aim_at_front_bot()
	blaster.fire()
	await _frames(2)
	await _shot("arsenal_scatter")
	arsenal.select(LabArsenal.Weapon.BLACK_HOLE)
	await _wait(3.0)
	# Off to one side, so the swirl is seen against the sky and not the sun.
	_aim(Vector3(-0.75, 0.3, -1.0))
	blaster.fire()
	await _wait(1.0)
	await _shot("arsenal_hole")
	await _until(func() -> bool: return arsenal._hole_t < 0.0, 6.0)
	await _frames(4)
	await _shot("arsenal_burst")
	_aim(Vector3(0.0, -0.45, -1.0))
	await _wait(0.6)
	await _shot("arsenal_pods")
	game.exit_experiment()

	# --- BOT CHOIR ---------------------------------------------------------
	game.start_experiment(4)
	_aim(Vector3(0.0, 0.16, -1.0))
	await _wait(3.6)
	await _shot("choir")
	_aim(Vector3(0.9, 0.2, -1.0))
	await _wait(0.5)
	await _shot("choir_side")
	_aim(Vector3(0.0, -0.5, -1.0))
	await _wait(0.4)
	await _shot("choir_controls")
	game.exit_experiment()
	await _wait(0.6)
	_aim(Vector3(0.0, -0.05, -1.0))
	await _shot("lab_menu_again")


## Points the camera at the bot nearest the middle of the front of the dome.
func _aim_at_front_bot() -> void:
	var best: Bot = null
	var best_angle := INF
	for b in game.bots:
		if b.is_target_active() and b.kind != BotModel.Kind.BOMB:
			var a := Vector3(0.0, 0.1, -1.0).angle_to(b.head_global() - player.head_position())
			if a < best_angle:
				best_angle = a
				best = b
	if best:
		_aim(best.head_global() - player.head_position())


func _until(cond: Callable, max_seconds: float) -> void:
	var t := 0.0
	while t < max_seconds and not cond.call():
		await get_tree().process_frame
		t += get_process_delta_time()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()


func _aim(dir: Vector3) -> void:
	var d := dir.normalized()
	player.camera.rotation = Vector3(asin(clampf(d.y, -1.0, 1.0)), atan2(-d.x, -d.z), 0.0)


func _shot(file_name: String) -> void:
	_step = "shot " + file_name
	await get_tree().process_frame
	# Draw now instead of waiting for the next frame to be drawn: macOS stops
	# drawing a window that is minimized or covered by other windows, and the
	# wait would never end. Nothing is presented, so the window can stay hidden.
	RenderingServer.force_draw(false)
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots_dir.path_join(file_name + ".png"))
	print("screenshot %s%s" % [file_name, "" if DisplayServer.window_can_draw() else "  (window hidden)"])
