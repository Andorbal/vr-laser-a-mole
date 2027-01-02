class_name GameManager
extends Node
## Runs the game: menus -> countdown -> play -> results, scoring, combos,
## lives, and all the feedback that makes hits feel great.

## LAB: a prototype from the Experimental Lab has the arena (see Lab). Bots
## still pop and explode, but nothing here spawns them or keeps score.
enum State { MENU, COUNTDOWN, PLAYING, PAUSED, RESULTS, LAB }

const BOT_POOL := 12
const COMBO_STEP := 5 ## Hits per multiplier step.
const MAX_MULTIPLIER := 8
const QUICK_WINDOW := 0.8 ## Seconds after popping up that earn a reaction bonus.
const NEAR_MISS := 0.95 ## A beam passing this close (m) to a bot makes it flinch.
const STARTLE_RADIUS := 2.6 ## Bots this close (m) to an explosion look shocked.
const FLOOR_CENTER := Vector3(0.0, 0.07, 0.0) ## Just above the platform.

var dome: Dome
var player: PlayerRig
var menu: Menu
var announcer: Announcer
var hud: HudArrows
var radar: Radar
var platform_mat: ShaderMaterial
var lab: Lab
var modes: Array[GameMode] = []
var mode: GameMode
var state := State.MENU
var bots: Array[Bot] = []
var director: Director

# Current run.
var score := 0
var streak := 0
var best_streak := 0
var lives := 0
var time_left := 0.0
var elapsed := 0.0
var shots := 0
var shots_hit := 0
var spawned := 0
var whacked := 0
var escapes := 0

var _countdown := 0.0
var _countdown_step := 0
var _last_second := -1
var _danger := 0.0
var _shown_score := 0.0 ## What the blaster screens show; rolls toward the score.
var _fireworks_left := 0
var _firework_timer := 0.0
var _firework_yaw := 0.0


func setup(p_dome: Dome, p_player: PlayerRig, p_menu: Menu, p_announcer: Announcer, p_hud: HudArrows, p_radar: Radar, p_platform_mat: ShaderMaterial, p_lab: Lab) -> void:
	dome = p_dome
	player = p_player
	menu = p_menu
	announcer = p_announcer
	hud = p_hud
	radar = p_radar
	platform_mat = p_platform_mat
	lab = p_lab
	modes = GameMode.all()

	grow_bot_pool(BOT_POOL)
	hud.bots = bots
	radar.bots = bots

	for blaster in player.blasters:
		blaster.fired.connect(_on_fired)
	player.menu_pressed.connect(_on_menu_pressed)
	player.focus_lost.connect(_on_focus_lost)

	lab.setup(self)
	lab.exit_requested.connect(exit_experiment)
	menu.build(modes, lab.menu_entries())
	menu.experiment_chosen.connect(start_experiment)
	menu.mode_chosen.connect(start_mode)
	menu.recenter_requested.connect(_on_recenter_requested)
	menu.quit_run_requested.connect(quit_run)
	menu.quit_requested.connect(quit_game)
	menu.play_again_requested.connect(func() -> void: start_mode(mode))
	menu.menu_requested.connect(go_to_menu)
	menu.resume_requested.connect(resume)
	menu.rank_revealed.connect(_on_rank_revealed)

	director = Director.new(self)
	go_to_menu()


# --- Flow -------------------------------------------------------------------

func go_to_menu() -> void:
	state = State.MENU
	mode = null
	_fireworks_left = 0
	Juice.instance.reset()
	Sfx.set_muffled(false)
	_hide_all_bots()
	director.reset(true)
	menu.show_main()
	Sfx.play_music(&"music_menu")
	_update_display()


func start_mode(m: GameMode) -> void:
	if m == null:
		return
	mode = m
	score = 0
	streak = 0
	best_streak = 0
	lives = m.lives
	time_left = m.duration
	elapsed = 0.0
	shots = 0
	shots_hit = 0
	spawned = 0
	whacked = 0
	escapes = 0
	_last_second = -1
	_shown_score = 0.0
	_fireworks_left = 0
	Juice.instance.reset()
	Juice.instance.shock(m.color, 0.7)
	Sfx.set_muffled(false)
	_hide_all_bots()
	menu.hide_all()
	dome.fit_to_head_height(player.head_position().y)
	director.reset(false)
	state = State.COUNTDOWN
	_countdown = 0.0
	_countdown_step = 0
	Sfx.play_music(&"music_game")
	_update_display()


func pause() -> void:
	if state != State.PLAYING and state != State.COUNTDOWN:
		return
	state = State.PAUSED
	Juice.instance.reset()
	for b in bots:
		b.process_mode = Node.PROCESS_MODE_DISABLED
	menu.show_pause(_player_yaw(), mode.is_endless())
	Sfx.play(&"ui_select", -6.0, 0.8)
	Sfx.set_muffled(true)


func resume() -> void:
	if state != State.PAUSED:
		return
	for b in bots:
		b.process_mode = Node.PROCESS_MODE_INHERIT
	menu.hide_all()
	state = State.PLAYING
	announcer.announce("GO!", Palette.GREEN, 0.6)
	Sfx.play(&"go", -1.0)
	Sfx.set_muffled(false)
	Juice.instance.shock(Palette.GREEN, 0.5)


## Leaves a paused run. An endless mode (Zen) has no other way to finish, so
## its run ends properly, with results and a saved score. A timed or lives run
## is abandoned.
func quit_run() -> void:
	if state != State.PAUSED:
		return
	if mode.is_endless() and whacked > 0:
		Sfx.set_muffled(false)
		state = State.PLAYING
		end_run("NICE RUN!")
	else:
		go_to_menu()


func quit_game() -> void:
	Juice.instance.reset()
	get_tree().quit()


func end_run(title: String) -> void:
	if state != State.PLAYING:
		return
	state = State.RESULTS
	_hide_all_bots()
	var new_best := Save.submit_score(mode.id, score)
	var accuracy := 0 if shots == 0 else roundi(100.0 * float(shots_hit) / float(shots))
	var whack_pct := 0 if spawned == 0 else roundi(100.0 * float(whacked) / float(spawned))
	var stats := "WHACKED %d / %d (%d%%)   ACCURACY %d%%   BEST COMBO %d" % [whacked, spawned, whack_pct, accuracy, best_streak]
	menu.show_results(_player_yaw(), title, mode, score, new_best, stats)
	Sfx.play(&"game_over", 1.0)
	player.pulse_all(0.6, 0.3)
	# The final moment hangs in slow motion while the results fly in.
	Juice.instance.hitstop(0.25, 0.45, true)
	Juice.instance.shock(mode.color, 1.0)
	Fx.instance.ring(FLOOR_CENTER, mode.color, 9.0, 0.8, Vector3.UP)
	dome.boost = maxf(dome.boost, 0.8)
	director.reset(true)
	Sfx.play_music(&"music_menu")
	_update_display()


# --- Experimental lab ---------------------------------------------------------

## Hands the arena to one of the lab's prototypes.
func start_experiment(index: int) -> void:
	if state != State.MENU:
		return
	state = State.LAB
	mode = null
	_fireworks_left = 0
	Juice.instance.reset()
	Sfx.set_muffled(false)
	_hide_all_bots()
	menu.hide_all()
	dome.fit_to_head_height(player.head_position().y)
	director.reset(true) # Powers the whole dome; nothing updates it in the lab.
	lab.start(index)
	_update_display()


## Back to the lab's list of prototypes.
func exit_experiment() -> void:
	if state != State.LAB:
		return
	lab.stop()
	go_to_menu()
	menu.show_lab()


func _on_menu_pressed() -> void:
	if state == State.PLAYING or state == State.COUNTDOWN:
		pause()
	elif state == State.PAUSED:
		resume()
	elif state == State.LAB:
		exit_experiment()


## A prototype has nothing to pause, so losing focus (the headset coming off,
## say) just leaves it: whoever puts the headset on next starts at the list.
func _on_focus_lost() -> void:
	if state == State.LAB:
		exit_experiment()
	else:
		pause()


func _on_recenter_requested() -> void:
	player.recenter()
	announcer.announce("CENTERED", Palette.PURPLE, 0.8)



# --- Per-frame --------------------------------------------------------------

func _process(delta: float) -> void:
	_danger = maxf(_danger - delta * 1.8, 0.0)
	if state == State.PLAYING:
		Juice.instance.heat_target = float(multiplier() - 1) / float(MAX_MULTIPLIER - 1)
	else:
		Juice.instance.heat_target = lab.heat if state == State.LAB else 0.0
	# The displayed score rolls up toward the real one instead of jumping.
	var gap := absf(float(score) - _shown_score)
	_shown_score = move_toward(_shown_score, float(score), maxf(gap * 9.0, 300.0) * Juice.real_delta(delta))
	_update_fireworks(delta)
	if platform_mat:
		platform_mat.set_shader_parameter("now", dome.now)
		platform_mat.set_shader_parameter("danger", _danger)
	match state:
		State.MENU, State.RESULTS:
			director.update(delta, 0.05)
		State.COUNTDOWN:
			_update_countdown(delta)
		State.PLAYING:
			_update_playing(delta)
	_update_display()


func _update_countdown(delta: float) -> void:
	_countdown += delta
	var step := int(_countdown / 0.75)
	if step != _countdown_step or _countdown <= delta:
		_countdown_step = step
		if step < 3:
			announcer.announce(str(3 - step), mode.color, 0.7, mode.title if step == 0 else "")
			Sfx.play(&"countdown", -5.0, 1.0)
			# Each number lands like a stomp: a ring across the floor and a
			# wave climbing the pipes from the ground up.
			Juice.instance.shock(mode.color, 0.45)
			Fx.instance.ring(FLOOR_CENTER, mode.color, 4.5, 0.5, Vector3.UP)
			dome.ripple(dome.global_transform * Vector3(0.0, -0.6, 0.0), mode.color, 0.8)
			player.pulse_all(0.25, 0.04)
		else:
			state = State.PLAYING
			announcer.announce("GO!", Palette.GREEN, 0.8)
			Sfx.play(&"go", 1.0)
			player.pulse_all(0.4, 0.12)
			Juice.instance.shock(Palette.GREEN, 0.9)
			Fx.instance.ring(FLOOR_CENTER, Palette.GREEN, 8.0, 0.7, Vector3.UP)
			dome.ripple(dome.global_transform * Dome.apex_point(), Palette.GREEN, 1.5)
			dome.boost = maxf(dome.boost, 0.6)


func _update_playing(delta: float) -> void:
	elapsed += delta
	director.update(delta, mode.intensity_at(elapsed))
	if mode.duration > 0.0:
		time_left -= delta
		var sec := int(ceilf(time_left))
		if sec != _last_second:
			_last_second = sec
			if sec <= 10 and sec > 0:
				Sfx.play(&"tick", -4.0, 1.25 if sec <= 3 else 1.0)
				# The arena's pulse quickens: each tick is a heartbeat across
				# the floor, redder and harder as time runs out.
				var tension := float(10 - sec) / 9.0
				Juice.instance.shock(Palette.ORANGE.lerp(Palette.RED, tension), 0.22 + 0.4 * tension)
				if sec <= 3:
					dome.danger = maxf(dome.danger, 0.4)
					player.pulse_all(0.2, 0.03)
				if sec == 10:
					announcer.announce("10 SECONDS!", Palette.ORANGE, 1.0)
		if time_left <= 0.0:
			time_left = 0.0
			end_run("TIME UP!")


func _update_display() -> void:
	var main_text := ""
	var sub_text := ""
	match state:
		State.MENU:
			main_text = "READY"
			sub_text = "shoot a mode"
		State.RESULTS:
			main_text = Menu.format_score(score)
			sub_text = "final score"
		State.PAUSED:
			main_text = "PAUSED"
			sub_text = Menu.format_score(roundi(_shown_score))
		State.LAB:
			main_text = lab.display_main
			sub_text = lab.display_sub
		_:
			if mode.duration > 0.0:
				var t := maxi(0, int(ceilf(time_left)))
				main_text = "%d:%02d" % [floori(t / 60.0), t % 60]
			elif mode.lives > 0:
				main_text = "LIVES %d" % lives
			else:
				main_text = Menu.format_score(roundi(_shown_score))
			sub_text = Menu.format_score(roundi(_shown_score)) if mode.lives > 0 or mode.duration > 0.0 else ""
			var mult := multiplier()
			if mult > 1:
				sub_text += ("  " if sub_text != "" else "") + "x%d" % mult
	player.set_display(main_text, sub_text)


# --- Bots -------------------------------------------------------------------

## Makes sure at least [param count] bots exist and returns the new ones. The
## game itself never needs more than BOT_POOL; a lab prototype can ask for more.
func grow_bot_pool(count: int) -> Array[Bot]:
	var added: Array[Bot] = []
	while bots.size() < count:
		var b := Bot.new()
		b.name = "Bot%d" % bots.size()
		b.look_provider = _bot_look_target
		b.destroyed.connect(_on_bot_destroyed)
		b.armor_cracked.connect(_on_bot_armor_cracked)
		b.escaped.connect(_on_bot_escaped)
		dome.add_child(b)
		bots.append(b)
		added.append(b)
	return added


func active_bot_count() -> int:
	var n := 0
	for b in bots:
		if b.is_active():
			n += 1
	return n


func spawn_bot(h: Hatch, kind: BotModel.Kind, up_time: float, pre_time: float) -> void:
	if h == null or not h.is_free():
		return
	for b in bots:
		if not b.is_active():
			b.process_mode = Node.PROCESS_MODE_INHERIT
			b.spawn(h, kind, up_time, pre_time)
			if state == State.PLAYING and kind != BotModel.Kind.BOMB:
				spawned += 1
			return


func multiplier() -> int:
	return mini(1 + floori(float(streak) / float(COMBO_STEP)), MAX_MULTIPLIER)


func _bot_look_target(b: Bot) -> Vector3:
	return player.nearest_aim_point(b.head_global())


func _hide_all_bots() -> void:
	for b in bots:
		b.process_mode = Node.PROCESS_MODE_INHERIT
		b.force_hide()


func _on_bot_destroyed(bot: Bot, blaster: Blaster) -> void:
	var pos := bot.head_global()
	var color := BotModel.eye_color_for(bot.kind)
	if bot.kind == BotModel.Kind.BOMB:
		_on_bomb_hit(bot, blaster)
		return
	var golden := bot.kind == BotModel.Kind.GOLDEN
	# Shards spray out of the hatch mouth, toward the middle of the dome.
	var out := -bot.global_transform.basis.z
	Fx.instance.explode(pos, color, 1.25 if golden else 1.0, out)
	dome.ripple(pos, color, 1.5 if golden else 1.0)
	_startle_bots_near(bot, pos)
	if blaster:
		blaster.pulse(0.9, 0.09)
	if state != State.PLAYING:
		Sfx.play_at(&"hit", pos, 0.0, randf_range(0.95, 1.05))
		return

	whacked += 1
	streak += 1
	best_streak = maxi(best_streak, streak)
	var mult := multiplier()
	var base := 100
	match bot.kind:
		BotModel.Kind.GOLDEN:
			base = 500
		BotModel.Kind.ARMORED:
			base = 200
		BotModel.Kind.MEDIC:
			base = 150
	var quick := roundi(50.0 * clampf(1.0 - bot.time_fully_up / QUICK_WINDOW, 0.0, 1.0))
	var points := (base + quick) * mult
	score += points
	# Each hit in a combo step plays one note higher, so a streak is a rising run.
	Sfx.play_at(&"hit", pos, 0.0, Sfx.ladder_pitch((streak - 1) % COMBO_STEP) * randf_range(0.985, 1.015))
	Sfx.play_at(&"thump", pos, -2.0, randf_range(0.92, 1.05))
	if blaster:
		# The bot's energy flies into the gun that shot it.
		var orb_count := 3
		match bot.kind:
			BotModel.Kind.GOLDEN:
				orb_count = 8
			BotModel.Kind.ARMORED, BotModel.Kind.MEDIC:
				orb_count = 4
		Fx.instance.orbs(pos, blaster.screen, color, orb_count, blaster.absorb)
	var label := "+%d" % points
	Fx.instance.popup(pos + Vector3.UP * 0.35, label, color.lerp(Color.WHITE, 0.35), 1.0 + 0.08 * float(mult - 1))
	if platform_mat:
		platform_mat.set_shader_parameter("pulse_time", dome.now)

	match bot.kind:
		BotModel.Kind.GOLDEN:
			Sfx.play_at(&"gold", pos, 0.0)
			Fx.instance.popup(pos + Vector3.UP * 0.75, "GOLD!", Palette.GOLD, 1.3)
			Fx.instance.confetti(pos, out + Vector3.UP * 0.6, Palette.GOLD, 0.8)
			Fx.instance.ring(pos, Palette.GOLD, 4.2, 0.55, Vector3.ZERO, 0.06)
			Juice.instance.hitstop(0.12, 0.09)
			Juice.instance.shock(Palette.GOLD, 0.5)
			if blaster:
				blaster.pulse_pattern([Vector3(0.1, 0.6, 0.04), Vector3(0.08, 0.8, 0.06)])
		BotModel.Kind.MEDIC:
			if mode.lives > 0 and lives < mode.lives:
				lives += 1
				Sfx.play(&"heal", -2.0)
				Fx.instance.popup(pos + Vector3.UP * 0.75, "+1 LIFE", Palette.GREEN, 1.2)
	if streak % COMBO_STEP == 0 and mult > 1:
		_celebrate_combo(pos, out, mult)
	elif quick >= 40:
		Fx.instance.popup(pos + Vector3.UP * 0.75, "QUICK!", Palette.CYAN, 0.8, 0.7)


## A combo step: the multiplier just went up (or held at the maximum).
func _celebrate_combo(pos: Vector3, out: Vector3, mult: int) -> void:
	var tier := float(mult) / float(MAX_MULTIPLIER)
	var c := Palette.MAGENTA.lerp(Palette.GOLD, tier)
	Sfx.play(&"combo", -3.0, 1.0 + 0.06 * float(mult - 2))
	Fx.instance.popup(pos + Vector3.UP * 1.15, "COMBO x%d" % mult, c, 1.4, 1.2)
	Fx.instance.confetti(pos, out + Vector3.UP * 0.8, c, 0.7 + 0.5 * tier)
	Fx.instance.ring(FLOOR_CENTER, c, 3.5 + 4.0 * tier, 0.6, Vector3.UP)
	Juice.instance.shock(c, 0.35 + 0.45 * tier)
	Juice.instance.hitstop(0.3, 0.05)
	dome.boost = maxf(dome.boost, 0.3 + 0.4 * tier)
	player.punch_display(1.0)
	player.pulse_pattern_all([Vector3(0.0, 0.3, 0.05), Vector3(0.09, 0.5, 0.06)])
	player.kick(0.8)
	# Hitting the top multiplier for the first time in a streak is the big one.
	if mult == MAX_MULTIPLIER and streak == COMBO_STEP * (MAX_MULTIPLIER - 1):
		announcer.announce("MAX COMBO!", Palette.GOLD, 1.0)
		Fx.instance.confetti(FLOOR_CENTER + Vector3(0.0, 0.3, -1.6), Vector3.UP, Color(0.0, 0.0, 0.0, 0.0), 1.3)
		dome.ripple(dome.global_transform * Dome.apex_point(), Palette.GOLD, 2.0)
		dome.boost = 1.0


func _startle_bots_near(source: Bot, pos: Vector3) -> void:
	for b in bots:
		if b != source and b.is_out() and b.head_global().distance_to(pos) < STARTLE_RADIUS:
			b.startle()


## Bots that a missed beam passes close to flinch and duck.
func _flinch_bots_near(from: Vector3, to: Vector3) -> void:
	for b in bots:
		if not b.is_out():
			continue
		var p := b.head_global()
		if Geometry3D.get_closest_point_to_segment(p, from, to).distance_to(p) < NEAR_MISS:
			b.flinch()


func _on_bot_armor_cracked(bot: Bot, blaster: Blaster) -> void:
	var pos := bot.head_global()
	Sfx.play_at(&"armor", pos, 0.0, randf_range(0.95, 1.05))
	Fx.instance.spark(pos + Vector3.UP * 0.2, Palette.PURPLE)
	Fx.instance.ring(pos, Palette.PURPLE.lightened(0.3), 1.6, 0.25)
	dome.ripple(pos, Palette.PURPLE, 0.6)
	if blaster:
		blaster.pulse(0.6, 0.06)
	if state == State.PLAYING:
		score += 50 * multiplier()
		Fx.instance.popup(pos + Vector3.UP * 0.4, "CRACK!", Palette.PURPLE.lightened(0.3), 0.8, 0.6)


func _on_bomb_hit(bot: Bot, blaster: Blaster) -> void:
	var pos := bot.head_global()
	Fx.instance.explode(pos, Palette.RED, 1.8)
	Fx.instance.explode(pos + Vector3.UP * 0.1, Palette.ORANGE, 1.2)
	Sfx.play_at(&"bomb", pos, 0.0)
	Sfx.duck_music()
	player.pulse_all(1.0, 0.35)
	if blaster:
		blaster.pulse(1.0, 0.4)
	dome.danger = 1.0
	_danger = 1.0
	# The whole arena takes the blast: time stutters, the floor and pipes flash red.
	Fx.instance.ring(pos, Palette.RED, 7.0, 0.7)
	Fx.instance.ring(pos, Palette.ORANGE, 4.0, 0.45, Vector3.ZERO, 0.08)
	Fx.instance.ring(FLOOR_CENTER, Palette.RED, 9.0, 0.8, Vector3.UP)
	dome.ripple(pos, Palette.RED, 2.2)
	Juice.instance.shock(Palette.RED, 0.8)
	Juice.instance.hitstop(0.15, 0.22, true)
	_startle_bots_near(bot, pos)
	player.kick(3.0)
	if state != State.PLAYING:
		return
	_break_combo(pos)
	if mode.lives > 0:
		_lose_life(pos)
	elif mode.bomb_penalty > 0:
		score = maxi(0, score - mode.bomb_penalty)
		Fx.instance.popup(pos + Vector3.UP * 0.8, "-%d" % mode.bomb_penalty, Palette.RED, 1.3)
	else:
		Fx.instance.popup(pos + Vector3.UP * 0.8, "OOPS!", Palette.RED, 1.1)


func _on_bot_escaped(bot: Bot) -> void:
	if state != State.PLAYING:
		return
	if bot.kind == BotModel.Kind.BOMB:
		return
	escapes += 1
	var pos := bot.head_global()
	_break_combo(pos)
	if mode.lives > 0 and (bot.kind == BotModel.Kind.NORMAL or bot.kind == BotModel.Kind.ARMORED):
		_lose_life(pos)


func _on_fired(blaster: Blaster, hit: Targeting.Hit) -> void:
	var counts := state == State.PLAYING
	if hit.target is Bot:
		if counts and (hit.target as Bot).kind != BotModel.Kind.BOMB:
			shots += 1
			shots_hit += 1
		return
	if hit.target != null:
		return # Menu button.
	Fx.instance.spark(hit.point, blaster.color)
	_flinch_bots_near(blaster.muzzle_position(), hit.point)
	if hit.surface == Targeting.Surface.SHIELD:
		dome.add_impact(hit.point)
		Sfx.play_at(&"tink", hit.point, -10.0, randf_range(0.9, 1.2))
	if counts:
		shots += 1
		_break_combo(hit.point)


func _break_combo(pos: Vector3) -> void:
	if streak >= COMBO_STEP:
		Fx.instance.popup(pos + Vector3.UP * 0.3, "COMBO LOST", Color(0.75, 0.7, 0.9), 0.75, 0.8)
		# The heat drains out of the arena (see Juice.heat) with a power-down.
		Sfx.play(&"combo_lost", -5.0)
		dome.danger = maxf(dome.danger, 0.35)
		player.shake_display()
		player.pulse_pattern_all([Vector3(0.0, 0.5, 0.05), Vector3(0.07, 0.3, 0.05), Vector3(0.07, 0.15, 0.05)])
	streak = 0


## Flashes the platform and the dome red: something just hurt.
func alarm(amount := 1.0) -> void:
	_danger = maxf(_danger, amount)
	dome.danger = maxf(dome.danger, amount)


func _lose_life(pos: Vector3) -> void:
	lives -= 1
	_danger = 1.0
	dome.danger = 1.0
	Sfx.play(&"life_lost", -6.0)
	player.pulse_all(0.7, 0.2)
	player.kick(1.5)
	Juice.instance.shock(Palette.RED, 0.8)
	Juice.instance.hitstop(0.3, 0.1)
	Fx.instance.ring(FLOOR_CENTER, Palette.RED, 6.0, 0.6, Vector3.UP)
	Fx.instance.popup(pos + Vector3.UP * 0.8, "ESCAPED!" if lives > 0 else "LAST ONE!", Palette.RED, 1.1)
	if lives <= 0:
		lives = 0
		end_run("GAME OVER")


# --- Events from the director ----------------------------------------------

func on_dome_expanded(full: bool) -> void:
	announcer.announce("DOME EXPANDING", Palette.PURPLE, 1.4, "LOOK AROUND YOU!" if full else "MORE HATCHES ONLINE")
	Sfx.play(&"expand", 0.0)
	player.pulse_all(0.25, 0.25)
	Juice.instance.shock(Palette.PURPLE, 0.9)
	Fx.instance.ring(FLOOR_CENTER, Palette.PURPLE, 10.0, 0.9, Vector3.UP)


func announce_event(text: String, color: Color) -> void:
	announcer.announce(text, color, 1.2)
	Sfx.play(&"whoosh", -3.0)
	Juice.instance.shock(color, 0.6)
	dome.boost = maxf(dome.boost, 0.5)


# --- Results ceremony --------------------------------------------------------

## The rank letter has just slammed onto the results panel.
func _on_rank_revealed(rank: String, new_best: bool) -> void:
	if state != State.RESULTS:
		return
	# In a mode without ranks nothing lands, so only a new best is marked.
	if rank == "" and not new_best:
		return
	var c := Menu.rank_color(rank) if rank != "" else mode.color
	Juice.instance.shock(c, 1.0)
	Fx.instance.ring(FLOOR_CENTER, c, 8.0, 0.7, Vector3.UP)
	dome.boost = maxf(dome.boost, 0.7)
	player.pulse_pattern_all([Vector3(0.0, 1.0, 0.09), Vector3(0.14, 0.4, 0.05)])
	player.kick(1.5)
	if new_best:
		Sfx.play(&"new_best", 1.0)
	# A great run earns a fireworks show over the dome.
	var shells := 0
	if new_best:
		shells = 7
	elif rank == "S":
		shells = 5
	elif rank == "A":
		shells = 3
	if shells > 0:
		_fireworks_left = shells
		_firework_timer = 0.25
		_firework_yaw = _player_yaw()
		# Confetti cannons either side of the results panel, angled inward.
		var ahead := Dome.dir_from(0.0, -_firework_yaw)
		var right := ahead.cross(Vector3.UP)
		for side in [-1.0, 1.0]:
			var from: Vector3 = FLOOR_CENTER + ahead * 2.3 + right * (1.7 * float(side)) + Vector3.UP * 0.3
			Fx.instance.confetti(from, Vector3.UP * 2.0 - right * (0.5 * float(side)), Color(0.0, 0.0, 0.0, 0.0), 1.3)


func _update_fireworks(delta: float) -> void:
	if _fireworks_left <= 0:
		return
	_firework_timer -= delta
	if _firework_timer > 0.0:
		return
	_fireworks_left -= 1
	_firework_timer = randf_range(0.28, 0.5)
	# Out past the shield, spread across the sky the player is facing.
	var az := -_firework_yaw + randf_range(-0.9, 0.9)
	var pos := dome.center_global() + Dome.dir_from(randf_range(0.35, 0.8), az) * randf_range(13.0, 18.0)
	var colors: Array[Color] = [Palette.CYAN, Palette.MAGENTA, Palette.GOLD, Palette.GREEN, Palette.PURPLE]
	Fx.instance.firework(pos, colors[randi() % colors.size()], randf_range(0.9, 1.4))


func _player_yaw() -> float:
	var f := player.head_forward()
	return atan2(-f.x, -f.z)
