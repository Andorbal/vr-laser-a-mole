class_name Menu
extends Node3D
## All 3D menus: title screen, the campaign's stages, the arcade modes,
## results, pause, options and the Experimental Lab's list of prototypes.
## Everything is shot with the lasers, like the bots.

signal mode_chosen(mode: GameMode)
signal stage_chosen(stage: Stage) ## A card on the campaign page, or NEXT on a stage's results.
signal campaign_requested ## STAGES on a stage's results.
## The last star has landed on a stage's results (at once, if there are none).
signal stars_revealed(stars: int, new_best: bool)
signal recenter_requested
signal play_again_requested
signal menu_requested
signal resume_requested
signal quit_run_requested ## QUIT RUN / FINISH on the pause menu.
signal quit_requested ## QUIT on the main menu, after confirming.
signal experiment_chosen(index: int) ## A card on the Experimental Lab page.
## The results ceremony reached its last beat: the rank letter has landed.
## [param rank] is "" in a mode without ranks.
signal rank_revealed(rank: String, new_best: bool)

const BUTTON_DIST := 2.5
const SIDE_ANGLE := 0.9
const SIDE_DIST := 2.15
const PANEL_ALPHA := 0.88
const RESULT_SCORE_X := -0.12 ## Score sits left of centre to leave room for the rank.
# Results ceremony timeline, in seconds after the panel appears.
const ROLL_AT := 0.4 ## The score starts counting up...
const ROLL_TIME := 1.1 ## ...and takes this long.
const STATS_AT := 1.7
const RANK_AT := 2.1
const RANK_SLAM := 0.16 ## How long the rank letter takes to slam down.
const TALLY_INTERVAL := 0.055
const VOLUME_STEP := 0.1
const QUIT_CONFIRM_TIME := 3.0 ## Seconds the QUIT button stays armed.
const LAB_CARD_STEP := 0.36 ## Radians between the lab's cards, which curve around the player.
const STAGE_COLUMNS := 3 ## The campaign's cards are laid out in rows of this many.
# Stage results: when the first star lands, and how long after it each next one does.
const STAR_AT := 0.55
const STAR_STEP := 0.38

var _modes: Array[GameMode] = []
var _stages: Array[Stage] = []
var _main: Node3D
var _arcade: Node3D
var _campaign: Node3D
var _stage_results: Node3D
var _campaign_button: Button3D
var _campaign_total: Label3D
var _stage_cards: Array[Button3D] = []
var _stage_card_stars: Array[StarRow] = []
var _sr_root: Node3D
var _sr_title: Label3D
var _sr_name: Label3D
var _sr_detail: Label3D
var _sr_hint: Label3D
var _sr_stats: Label3D
var _sr_stars: StarRow
var _sr_next: Button3D
var _sr_next_stage: Stage
var _sr_t := 0.0
var _sr_count := 0
var _sr_landed := 0
var _sr_done := false
var _sr_new_best := false
var _results: Node3D
var _pause: Node3D
var _options: Node3D
var _lab: Node3D
var _options_return: Node3D ## The menu OPTIONS was opened from.
var _mode_buttons: Array[Button3D] = []
var _quit_button: Button3D
var _quit_armed := 0.0
var _pause_quit: Button3D
var _music_row: VolumeRow
var _sfx_row: VolumeRow
var _slow_button: Button3D
var _flash_button: Button3D
var _title: Label3D
var _bestiary: Array[BotModel] = []
var _result_title: Label3D
var _result_score: Label3D
var _result_best: Label3D
var _result_stats: Label3D
var _result_rank: Label3D
var _new_best := false
var _t := 0.0
var _results_root: Node3D
var _res_t := 0.0
var _res_score := 0
var _res_shown := -1
var _res_rank := ""
var _res_rank_color := Color.WHITE
var _res_score_done := false
var _res_rank_done := false
var _res_punch := 0.0
var _res_tally := 0.0


## One volume setting on the options panel: label, - and + buttons, a
## percentage and a level bar.
class VolumeRow:
	var down: Button3D
	var up: Button3D
	var value: Label3D
	var bar: MeshInstance3D
	var bar_x := 0.0
	var bar_width := 0.0

	func show_volume(volume: float) -> void:
		value.text = "%d%%" % roundi(volume * 100.0) if volume > 0.0 else "OFF"
		down.enabled = volume > 0.0
		up.enabled = volume < 1.0
		bar.visible = volume > 0.0
		bar.scale.x = maxf(volume, 0.001)
		# Keep the bar's left end fixed as it shrinks.
		bar.position.x = bar_x - bar_width * 0.5 * (1.0 - volume)


## [param experiments]: one entry per lab prototype, with "title", "blurb"
## and "color" (see Lab.menu_entries). [param stages]: the campaign, in order.
func build(modes: Array[GameMode], experiments: Array[Dictionary] = [], stages: Array[Stage] = []) -> void:
	_modes = modes
	_stages = stages
	_main = Node3D.new()
	_main.name = "Main"
	add_child(_main)
	_arcade = Node3D.new()
	_arcade.name = "Arcade"
	add_child(_arcade)
	_campaign = Node3D.new()
	_campaign.name = "Campaign"
	add_child(_campaign)
	_stage_results = Node3D.new()
	_stage_results.name = "StageResults"
	add_child(_stage_results)
	_results = Node3D.new()
	_results.name = "Results"
	add_child(_results)
	_pause = Node3D.new()
	_pause.name = "Pause"
	add_child(_pause)
	_options = Node3D.new()
	_options.name = "Options"
	add_child(_options)
	_lab = Node3D.new()
	_lab.name = "Lab"
	add_child(_lab)
	_build_main()
	_build_arcade()
	_build_campaign()
	_build_stage_results()
	_build_results()
	_build_pause()
	_build_options()
	_build_lab(experiments)
	show_main()


## Places a node at [param pos] (relative to the menu) facing the player.
static func _face_player(node: Node3D, pos: Vector3) -> void:
	node.position = pos
	node.rotation = Vector3(0.0, atan2(-pos.x, -pos.z), 0.0)


static func _polar(angle: float, dist: float, height: float) -> Vector3:
	return Vector3(sin(angle) * dist, height, -cos(angle) * dist)


func _panel(parent: Node3D, size: Vector2, color: Color, alpha := 0.6) -> MeshInstance3D:
	var mat := Mat.shader_material("res://shaders/panel.gdshader", {"fill_alpha": alpha})
	var p := Mat.add_mesh(parent, Mat.quad(size), mat)
	p.set_instance_shader_parameter("panel_color", color)
	p.set_instance_shader_parameter("panel_size", size)
	return p


func _label(parent: Node3D, text: String, size: int, font: Font, color: Color, pos: Vector3) -> Label3D:
	var l := GameFonts.make_label(text, size, font, color)
	l.position = pos
	l.render_priority = 3
	l.outline_render_priority = 2
	parent.add_child(l)
	return l


func _button(parent: Node3D, text: String, sub_text: String, size: Vector2, color: Color, pos: Vector3, font_size := 72) -> Button3D:
	var b := Button3D.new(text, sub_text, size, color, font_size)
	_face_player(b, pos)
	parent.add_child(b)
	return b


func _build_main() -> void:
	# Title.
	var title_root := Node3D.new()
	_face_player(title_root, Vector3(0.0, 2.28, -3.0))
	_main.add_child(title_root)
	var marquee := _panel(title_root, Vector2(2.75, 0.7), Palette.MAGENTA, 0.9)
	marquee.position = Vector3(0.0, -0.08, -0.01)
	_title = _label(title_root, "LASER-A-MOLE", 240, GameFonts.title(), Color(1.0, 0.86, 0.97), Vector3(0.0, 0.03, 0.0))
	_title.outline_size = 42
	_title.outline_modulate = Color(1.0, 0.1, 0.7, 0.75)
	var underline := Mat.add_mesh(title_root, Mat.box(Vector3(2.4, 0.014, 0.014)), Mat.neon(Palette.CYAN, 3.0), Vector3(0.0, -0.15, 0.0))
	underline.name = "Underline"
	var tag := _label(title_root, "POINT.  SHOOT.  WHACK.", 70, GameFonts.display(), Palette.CYAN, Vector3(0.0, -0.29, 0.0))
	tag.outline_size = 10
	tag.outline_modulate = Color(0.0, 0.2, 0.4, 0.8)

	# The two ways to play.
	_campaign_button = _button(_main, "CAMPAIGN", "", Vector2(1.1, 0.46), Palette.CYAN, Vector3(-0.6, 1.42, -BUTTON_DIST), 84)
	_campaign_button.label.position.y = 0.09
	_campaign_button.sub_label.position.y = -0.07
	_campaign_button.pressed.connect(func(_b: Button3D) -> void: show_campaign())
	var arcade := _button(_main, "ARCADE", "Blitz, Survival and Zen\nPlay for a high score", Vector2(1.1, 0.46), Palette.MAGENTA, Vector3(0.6, 1.42, -BUTTON_DIST), 84)
	arcade.label.position.y = 0.09
	arcade.sub_label.position.y = -0.07
	arcade.pressed.connect(func(_b: Button3D) -> void: show_arcade())

	var recenter := _button(_main, "RECENTER", "", Vector2(0.5, 0.15), Palette.PURPLE, Vector3(-0.56, 0.98, -BUTTON_DIST + 0.1), 40)
	recenter.pressed.connect(func(_b: Button3D) -> void: recenter_requested.emit())
	var options := _button(_main, "OPTIONS", "", Vector2(0.5, 0.15), Palette.PURPLE, Vector3(0.0, 0.98, -BUTTON_DIST + 0.1), 40)
	options.pressed.connect(func(_b: Button3D) -> void: show_options())
	_quit_button = _button(_main, "QUIT", "", Vector2(0.5, 0.15), Palette.RED, Vector3(0.56, 0.98, -BUTTON_DIST + 0.1), 40)
	_quit_button.pressed.connect(_on_quit_pressed)
	# Set apart below the rest: what is in there is not part of the game proper.
	var lab := _button(_main, "EXPERIMENTAL", "prototypes and wild ideas", Vector2(0.92, 0.23), Palette.ORANGE, Vector3(0.0, 0.72, -BUTTON_DIST + 0.2), 54)
	lab.pressed.connect(func(_b: Button3D) -> void: show_lab())

	_build_bestiary()
	_build_instructions()


## A wide banner above a page of cards, with a title and a line under it.
func _page_header(page: Node3D, text: String, color: Color, height := 2.2) -> Label3D:
	var head := Node3D.new()
	_face_player(head, Vector3(0.0, height, -3.0))
	page.add_child(head)
	_panel(head, Vector2(2.7, 0.52), color, 0.9)
	var title := _label(head, text, 150, GameFonts.title(), color.lerp(Color.WHITE, 0.82), Vector3(0.0, 0.06, 0.005))
	title.outline_size = 26
	title.outline_modulate = Color(color.r, color.g, color.b, 0.7)
	return _label(head, "", 46, GameFonts.display(), color.lightened(0.25), Vector3(0.0, -0.15, 0.005))


## The three score-attack modes.
func _build_arcade() -> void:
	_page_header(_arcade, "ARCADE", Palette.MAGENTA).text = "PLAY FOR A HIGH SCORE"
	var xs: Array[float] = [-0.8, 0.0, 0.8]
	for i in _modes.size():
		var m := _modes[i]
		var b := _button(_arcade, m.title, "", Vector2(0.72, 0.46), m.color, Vector3(xs[i], 1.42, -BUTTON_DIST), 84)
		b.label.position.y = 0.09
		b.sub_label.position.y = -0.07
		b.pressed.connect(func(_b: Button3D) -> void: mode_chosen.emit(m))
		_mode_buttons.append(b)
	refresh_bests()
	var back := _button(_arcade, "BACK", "", Vector2(0.5, 0.15), Palette.GREEN, Vector3(0.0, 0.9, -BUTTON_DIST + 0.15), 44)
	back.pressed.connect(func(_b: Button3D) -> void: show_main())


## The campaign: one card per stage, with its goal and the stars earned on it.
func _build_campaign() -> void:
	# Higher than the other pages' banners: there are two rows of cards under it.
	_campaign_total = _page_header(_campaign, "CAMPAIGN", Palette.CYAN, 2.5)
	var rows := ceili(float(_stages.size()) / float(STAGE_COLUMNS))
	for i in _stages.size():
		var stage := _stages[i]
		var column := i % STAGE_COLUMNS
		@warning_ignore("integer_division")
		var row := i / STAGE_COLUMNS
		var pos := Vector3((float(column) - float(STAGE_COLUMNS - 1) * 0.5) * 0.94, 1.68 - 0.6 * float(row), -BUTTON_DIST)
		var card := _button(_campaign, stage.title, stage.briefing, Vector2(0.88, 0.54), stage.color, pos, 60)
		card.name = "Stage%s" % stage.code()
		card.label.position.y = 0.15
		card.sub_label.position.y = -0.02
		card.sub_label.font_size = 44
		var number := _label(card, stage.code(), 40, GameFonts.display(), stage.color.lightened(0.4), Vector3(-0.37, 0.23, 0.004))
		number.render_priority = 2
		var stars := StarRow.new(0.045, 0.115)
		stars.position = Vector3(0.0, -0.195, 0.006)
		card.add_child(stars)
		card.pressed.connect(func(_b: Button3D) -> void: stage_chosen.emit(stage))
		_stage_cards.append(card)
		_stage_card_stars.append(stars)
	var back := _button(_campaign, "BACK", "", Vector2(0.5, 0.15), Palette.GREEN, Vector3(0.0, 1.68 - 0.6 * float(rows) + 0.18, -BUTTON_DIST + 0.15), 44)
	back.pressed.connect(func(_b: Button3D) -> void: show_main())
	refresh_campaign()


## Results of a campaign stage: stars in place of a score and a rank.
func _build_stage_results() -> void:
	var root := Node3D.new()
	_face_player(root, Vector3(0.0, 1.62, -BUTTON_DIST - 0.1))
	_stage_results.add_child(root)
	_sr_root = root
	_panel(root, Vector2(1.7, 1.0), Palette.CYAN, 0.96)
	_sr_title = _label(root, "STAGE CLEAR!", 90, GameFonts.title(), Palette.CYAN, Vector3(0.0, 0.38, 0.005))
	_sr_name = _label(root, "", 44, GameFonts.display(), Color(0.9, 0.9, 1.0), Vector3(0.0, 0.28, 0.005))
	_sr_stars = StarRow.new(0.125, 0.33)
	_sr_stars.position = Vector3(0.0, 0.1, 0.01)
	root.add_child(_sr_stars)
	_sr_detail = _label(root, "", 110, GameFonts.title(), Color.WHITE, Vector3(0.0, -0.13, 0.005))
	_sr_detail.outline_size = 18
	_sr_detail.outline_modulate = Color(0.0, 0.6, 1.0, 0.6)
	_sr_hint = _label(root, "", 46, GameFonts.display(), Palette.GOLD, Vector3(0.0, -0.27, 0.005))
	_sr_stats = _label(root, "", 40, GameFonts.body(), Color(0.9, 0.9, 1.0), Vector3(0.0, -0.39, 0.005))
	_sr_next = _button(_stage_results, "NEXT STAGE", "", Vector2(0.58, 0.17), Palette.GREEN, Vector3(-0.64, 0.92, -BUTTON_DIST + 0.15), 44)
	_sr_next.pressed.connect(func(_b: Button3D) -> void: stage_chosen.emit(_sr_next_stage))
	var retry := _button(_stage_results, "RETRY", "", Vector2(0.58, 0.17), Palette.CYAN, Vector3(0.0, 0.92, -BUTTON_DIST + 0.15), 44)
	retry.pressed.connect(func(_b: Button3D) -> void: play_again_requested.emit())
	var back := _button(_stage_results, "STAGES", "", Vector2(0.58, 0.17), Palette.PURPLE, Vector3(0.64, 0.92, -BUTTON_DIST + 0.15), 44)
	back.pressed.connect(func(_b: Button3D) -> void: campaign_requested.emit())


func _build_bestiary() -> void:
	var root := Node3D.new()
	_face_player(root, _polar(-SIDE_ANGLE, SIDE_DIST, 1.42))
	_main.add_child(root)
	_panel(root, Vector2(1.6, 0.95), Palette.CYAN, PANEL_ALPHA)
	_label(root, "KNOW YOUR BOTS", 72, GameFonts.display(), Palette.CYAN, Vector3(0.0, 0.37, 0.005))
	var kinds: Array[BotModel.Kind] = [BotModel.Kind.NORMAL, BotModel.Kind.GOLDEN, BotModel.Kind.ARMORED, BotModel.Kind.MEDIC, BotModel.Kind.BOMB]
	var names: Array[String] = ["BOT\n+100", "GOLDEN\n+500 FAST!", "ARMORED\n2 HITS", "MEDIC\n+1 LIFE", "BOMB\nDON'T SHOOT"]
	for i in kinds.size():
		var x := (float(i) - 2.0) * 0.3
		var bot := BotModel.new(kinds[i])
		bot.scale = Vector3.ONE * 0.44
		bot.position = Vector3(x, 0.08, 0.06)
		bot.rotation = Vector3(0.0, PI, 0.0)
		root.add_child(bot)
		_bestiary.append(bot)
		var c := BotModel.eye_color_for(kinds[i])
		var cap := _label(root, names[i], 44, GameFonts.body(), c.lightened(0.3), Vector3(x, -0.3, 0.005))
		cap.line_spacing = -4.0


func _build_instructions() -> void:
	var root := Node3D.new()
	_face_player(root, _polar(SIDE_ANGLE, SIDE_DIST, 1.42))
	_main.add_child(root)
	_panel(root, Vector2(1.6, 0.95), Palette.MAGENTA, PANEL_ALPHA)
	_label(root, "HOW TO PLAY", 72, GameFonts.display(), Palette.MAGENTA, Vector3(0.0, 0.37, 0.005))
	var text := "\n".join(PackedStringArray([
		"•  TRIGGER fires. You have a blaster in each hand.",
		"•  Zap bots before they duck back in.",
		"•  Hits in a row build a COMBO. Misses break it.",
		"•  Arrows and floor blips point to bots you can't see. Look behind you!",
		"•  Never shoot a BOMB.",
		"•  MENU / B / Y pauses.",
	]))
	var body := _label(root, text, 42, GameFonts.body(), Color(0.95, 0.9, 1.0), Vector3(0.0, -0.08, 0.005))
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.width = 1.48 / body.pixel_size
	body.line_spacing = 2.0


func _build_results() -> void:
	var root := Node3D.new()
	_face_player(root, Vector3(0.0, 1.62, -BUTTON_DIST - 0.1))
	_results.add_child(root)
	_results_root = root
	_panel(root, Vector2(1.7, 1.0), Palette.CYAN, 0.96)
	_result_title = _label(root, "TIME UP!", 96, GameFonts.title(), Palette.CYAN, Vector3(0.0, 0.36, 0.005))
	_result_score = _label(root, "0", 220, GameFonts.title(), Color.WHITE, Vector3(RESULT_SCORE_X, 0.1, 0.005))
	_result_score.outline_size = 30
	_result_score.outline_modulate = Color(0.0, 0.6, 1.0, 0.6)
	_result_best = _label(root, "", 52, GameFonts.display(), Palette.GOLD, Vector3(RESULT_SCORE_X, -0.1, 0.005))
	_result_stats = _label(root, "", 44, GameFonts.body(), Color(0.9, 0.9, 1.0), Vector3(0.0, -0.33, 0.005))
	_result_rank = _label(root, "S", 300, GameFonts.title(), Palette.GOLD, Vector3(0.62, 0.06, 0.005))
	_result_rank.outline_size = 40
	var again := _button(_results, "PLAY AGAIN", "", Vector2(0.62, 0.17), Palette.GREEN, Vector3(-0.4, 0.92, -BUTTON_DIST + 0.15), 48)
	again.pressed.connect(func(_b: Button3D) -> void: play_again_requested.emit())
	var back := _button(_results, "MENU", "", Vector2(0.62, 0.17), Palette.PURPLE, Vector3(0.4, 0.92, -BUTTON_DIST + 0.15), 48)
	back.pressed.connect(func(_b: Button3D) -> void: menu_requested.emit())


func _build_pause() -> void:
	var root := Node3D.new()
	_face_player(root, Vector3(0.0, 1.55, -2.2))
	_pause.add_child(root)
	_panel(root, Vector2(1.1, 0.42), Palette.PURPLE, PANEL_ALPHA)
	_label(root, "PAUSED", 120, GameFonts.title(), Color.WHITE, Vector3(0.0, 0.04, 0.005))
	var resume := _button(_pause, "RESUME", "", Vector2(0.5, 0.17), Palette.GREEN, Vector3(-0.56, 1.1, -2.1), 48)
	resume.pressed.connect(func(_b: Button3D) -> void: resume_requested.emit())
	var options := _button(_pause, "OPTIONS", "", Vector2(0.5, 0.17), Palette.PURPLE, Vector3(0.0, 1.1, -2.1), 48)
	options.pressed.connect(func(_b: Button3D) -> void: show_options())
	_pause_quit = _button(_pause, "QUIT RUN", "", Vector2(0.5, 0.17), Palette.RED, Vector3(0.56, 1.1, -2.1), 48)
	_pause_quit.pressed.connect(func(_b: Button3D) -> void: quit_run_requested.emit())


## Volume and comfort settings. Opened from the main menu or the pause menu;
## BACK returns to whichever it was. Every change is saved at once.
func _build_options() -> void:
	var root := Node3D.new()
	_face_player(root, Vector3(0.0, 1.5, -2.3))
	_options.add_child(root)
	_panel(root, Vector2(1.5, 1.08), Palette.PURPLE, 0.93)
	_label(root, "OPTIONS", 96, GameFonts.title(), Color.WHITE, Vector3(0.0, 0.41, 0.005))
	_music_row = _volume_row(root, "MUSIC", "Music", 0.2, Palette.CYAN,
			func(dir: int) -> void: Save.set_music_volume(_step_volume(Save.music_volume, dir)))
	_sfx_row = _volume_row(root, "EFFECTS", "Sfx", 0.01, Palette.MAGENTA,
			func(dir: int) -> void: Save.set_sfx_volume(_step_volume(Save.sfx_volume, dir)))

	_label(root, "COMFORT", 40, GameFonts.display(), Palette.GOLD, Vector3(0.0, -0.14, 0.005))
	_slow_button = _panel_button(root, "SlowMotion", "", Vector2(0.66, 0.15), Palette.GOLD, Vector3(-0.35, -0.26, 0.01), 36)
	_slow_button.pressed.connect(func(_b: Button3D) -> void:
		Save.set_slow_motion(not Save.slow_motion)
		_refresh_options())
	_flash_button = _panel_button(root, "Flashes", "", Vector2(0.66, 0.15), Palette.GOLD, Vector3(0.35, -0.26, 0.01), 36)
	_flash_button.pressed.connect(func(_b: Button3D) -> void:
		Save.set_reduced_flashes(not Save.reduced_flashes)
		_refresh_options())

	var back := _panel_button(root, "Back", "BACK", Vector2(0.5, 0.15), Palette.GREEN, Vector3(0.0, -0.43, 0.01), 44)
	back.pressed.connect(func(_b: Button3D) -> void: _close_options())
	_refresh_options()


## The Experimental Lab: one card per prototype, in an arc around the player.
func _build_lab(experiments: Array[Dictionary]) -> void:
	_page_header(_lab, "EXPERIMENTAL LAB", Palette.ORANGE).text = "PROTOTYPES     NOT THE REAL GAME     ANYTHING GOES"
	for i in experiments.size():
		var info := experiments[i]
		var color: Color = info["color"]
		var angle := (float(i) - float(experiments.size() - 1) * 0.5) * LAB_CARD_STEP
		var card := _button(_lab, info["title"], info["blurb"], Vector2(0.8, 0.62), color, _polar(angle, BUTTON_DIST, 1.4), 66)
		card.name = "Experiment%d" % i
		card.label.position.y = 0.15
		card.sub_label.position.y = -0.07
		var number := _label(card, "%02d" % (i + 1), 44, GameFonts.display(), color.lightened(0.4), Vector3(-0.31, 0.255, 0.004))
		number.render_priority = 2
		card.pressed.connect(func(_b: Button3D) -> void: experiment_chosen.emit(i))
	var back := _button(_lab, "BACK", "", Vector2(0.5, 0.15), Palette.GREEN, Vector3(0.0, 0.9, -BUTTON_DIST + 0.15), 44)
	back.pressed.connect(func(_b: Button3D) -> void: show_main())


## A button that sits on a panel (placed in the panel's own space, unlike
## _button, which turns each button toward the player).
func _panel_button(root: Node3D, node_name: String, text: String, size: Vector2, color: Color, pos: Vector3, font_size: int) -> Button3D:
	var b := Button3D.new(text, "", size, color, font_size)
	b.name = node_name
	b.position = pos
	root.add_child(b)
	return b


func _volume_row(root: Node3D, text: String, node_name: String, y: float, color: Color, change: Callable) -> VolumeRow:
	var row := VolumeRow.new()
	_label(root, text, 52, GameFonts.display(), Color(0.9, 0.9, 1.0), Vector3(-0.47, y, 0.005))
	row.down = _panel_button(root, node_name + "Down", "-", Vector2(0.2, 0.15), color, Vector3(-0.12, y, 0.01), 64)
	row.down.pressed.connect(func(_b: Button3D) -> void:
		change.call(-1)
		_refresh_options())
	row.up = _panel_button(root, node_name + "Up", "+", Vector2(0.2, 0.15), color, Vector3(0.56, y, 0.01), 64)
	row.up.pressed.connect(func(_b: Button3D) -> void:
		change.call(1)
		_refresh_options())
	row.bar_x = 0.22
	row.bar_width = 0.36
	row.value = _label(root, "", 52, GameFonts.display(), Color.WHITE, Vector3(row.bar_x, y + 0.015, 0.005))
	Mat.add_mesh(root, Mat.box(Vector3(row.bar_width, 0.012, 0.002)), Mat.neon(color.darkened(0.7), 0.6), Vector3(row.bar_x, y - 0.05, 0.004))
	row.bar = Mat.add_mesh(root, Mat.box(Vector3(row.bar_width, 0.014, 0.004)), Mat.neon(color, 2.5), Vector3(row.bar_x, y - 0.05, 0.005))
	return row


static func _step_volume(volume: float, dir: int) -> float:
	return clampf(snappedf(volume + VOLUME_STEP * float(dir), VOLUME_STEP), 0.0, 1.0)


func _refresh_options() -> void:
	_music_row.show_volume(Save.music_volume)
	_sfx_row.show_volume(Save.sfx_volume)
	_slow_button.set_text("SLOW MOTION: %s" % ("ON" if Save.slow_motion else "OFF"))
	_flash_button.set_text("FLASHES: %s" % ("REDUCED" if Save.reduced_flashes else "FULL"))


func show_options() -> void:
	_options_return = _pause if _pause.visible else _main
	_refresh_options()
	_show_only(_options)


func _close_options() -> void:
	_show_only(_options_return if _options_return else _main)


## QUIT has to be shot twice, so a stray laser cannot close the game.
func _on_quit_pressed(_b: Button3D) -> void:
	if _quit_armed > 0.0:
		_disarm_quit()
		quit_requested.emit()
		return
	_quit_armed = QUIT_CONFIRM_TIME
	_quit_button.set_text("SURE?")


func _disarm_quit() -> void:
	_quit_armed = 0.0
	_quit_button.set_text("QUIT")


func refresh_bests() -> void:
	for i in _mode_buttons.size():
		var m := _modes[i]
		var best := Save.best_score(m.id)
		var best_text := "BEST  %s" % format_score(best) if best > 0 else "NEW!"
		_mode_buttons[i].set_text(m.title, "%s\n%s" % [m.subtitle, best_text])



## Turns the whole menu to face [param yaw] (so results appear where the player looks).
func face_yaw(yaw: float) -> void:
	rotation = Vector3(0.0, yaw, 0.0)


## Stars and locks on the campaign's cards, and the total on the main menu.
func refresh_campaign() -> void:
	var total := "%d of %d stars" % [Campaign.stars_earned(), Campaign.stars_possible()]
	_campaign_button.set_text("CAMPAIGN", "Chapter 1: %s\n%s" % [Campaign.chapter_title(1).capitalize(), total])
	_campaign_total.text = "CHAPTER 1: %s     %s" % [Campaign.chapter_title(1), total.to_upper()]
	for i in _stage_cards.size():
		var stage := _stages[i]
		var open := Campaign.is_open(stage)
		var card := _stage_cards[i]
		card.enabled = open
		card.set_text(stage.title, stage.briefing if open else "LOCKED\nFinish stage %s first" % _stages[i - 1].code())
		_stage_card_stars[i].visible = open
		_stage_card_stars[i].show_stars(Save.stage_stars(stage.id))


func show_main() -> void:
	face_yaw(0.0)
	_disarm_quit()
	_show_only(_main)
	refresh_campaign()


func show_arcade() -> void:
	face_yaw(0.0)
	_show_only(_arcade)
	refresh_bests()


func show_campaign() -> void:
	face_yaw(0.0)
	refresh_campaign()
	_show_only(_campaign)


func show_lab() -> void:
	face_yaw(0.0)
	_disarm_quit()
	_show_only(_lab)


## [param finish]: the run can only end from here (Zen), so the last button
## finishes it and keeps the score instead of abandoning it.
func show_pause(yaw: float, finish := false) -> void:
	face_yaw(yaw)
	_pause_quit.set_text("FINISH" if finish else "QUIT RUN")
	_pause_quit.color = Palette.GOLD if finish else Palette.RED
	_show_only(_pause)


func show_results(yaw: float, title: String, mode: GameMode, score: int, new_best: bool, stats: String) -> void:
	face_yaw(yaw)
	_result_title.text = title
	_result_title.modulate = mode.color
	_new_best = new_best
	if new_best:
		_result_best.text = "NEW BEST!"
	else:
		_result_best.text = "BEST  %s" % format_score(Save.best_score(mode.id))
	_result_stats.text = stats
	var rank := mode.rank_for(score)
	_result_rank.text = rank
	# Without a rank the score takes the middle of the panel.
	var score_x := RESULT_SCORE_X if rank != "" else 0.0
	_result_score.position.x = score_x
	_result_best.position.x = score_x
	# Everything below is revealed step by step in _update_results.
	_res_t = 0.0
	_res_score = score
	_res_shown = -1
	_res_rank = rank
	_res_rank_color = rank_color(rank)
	_res_score_done = false
	_res_rank_done = false
	_res_punch = 0.0
	_res_tally = 0.0
	_show_only(_results)
	_update_results(0.0)


## [param stars]: 0 for a stage that was not completed, with [param title]
## saying why. [param detail] is the big line: the measure, or how close it was.
func show_stage_results(yaw: float, stage: Stage, title: String, stars: int, detail: String, new_best: bool, stats: String) -> void:
	face_yaw(yaw)
	_sr_title.text = title
	_sr_title.modulate = stage.color.lightened(0.2) if stars > 0 else Palette.RED
	_sr_name.text = "%s   %s" % [stage.code(), stage.title]
	_sr_detail.text = detail
	if stars <= 0:
		_sr_hint.text = "TO PASS: %s" % stage.requirement_text(1)
	elif stars < 3:
		_sr_hint.text = "NEXT STAR: %s" % stage.requirement_text(stars + 1)
	elif new_best:
		_sr_hint.text = "NEW BEST!"
	else:
		_sr_hint.text = "BEST  %s" % stage.measure_text(Save.stage_best(stage.id))
	_sr_stats.text = stats
	# NEXT is there whenever the next stage is open, even after a failed retry.
	var next := Campaign.next_after(stage)
	_sr_next_stage = next if next and Campaign.is_open(next) else null
	_sr_next.visible = _sr_next_stage != null
	_sr_t = 0.0
	_sr_count = stars
	_sr_landed = 0
	_sr_done = false
	_sr_new_best = new_best
	_show_only(_stage_results)
	_update_stage_results(0.0)


func hide_all() -> void:
	_show_only(null)


## Shows one menu (or none) and replays its buttons' pop-in.
func _show_only(group: Node3D) -> void:
	for g: Node3D in [_main, _arcade, _campaign, _stage_results, _results, _pause, _options, _lab]:
		_set_group(g, g == group)
	if group:
		_pop_buttons(group)


func _set_group(group: Node3D, on: bool) -> void:
	group.visible = on
	group.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


## Replays the pop-in of every button in [param group], one after another.
func _pop_buttons(group: Node3D) -> void:
	var i := 0
	for n in group.find_children("*", "", true, false):
		if n is Button3D:
			(n as Button3D).pop_in(0.05 * float(i))
			i += 1


## Results ceremony: the panel pops in, the score counts up with a rising
## tally, the stats fade in, and the rank letter slams down last.
func _update_results(delta: float) -> void:
	_res_t += delta
	var x := clampf(_res_t / 0.22, 0.0, 1.0) - 1.0
	var s := maxf(0.001, 1.0 + 2.7 * x * x * x + 1.7 * x * x)
	_results_root.scale = Vector3(s, s, s)

	var k := clampf((_res_t - ROLL_AT) / ROLL_TIME, 0.0, 1.0)
	var shown := roundi(float(_res_score) * (1.0 - pow(1.0 - k, 3.0)))
	if shown != _res_shown:
		_res_shown = shown
		_result_score.text = format_score(shown)
		_res_tally -= delta
		if _res_tally <= 0.0 and k > 0.0 and k < 1.0:
			_res_tally = TALLY_INTERVAL
			Sfx.play(&"tally", -9.0, 0.8 + 0.9 * k)
	if k >= 1.0 and not _res_score_done:
		_res_score_done = true
		_res_punch = 1.0
		Sfx.play(&"ui_select", -3.0, 1.3)
	_res_punch = maxf(_res_punch - delta * 4.0, 0.0)
	var ss := 1.0 + 0.22 * _res_punch
	_result_score.scale = Vector3(ss, ss, ss)

	var best := Palette.GOLD
	if _new_best:
		best = Palette.GOLD.lerp(Color.WHITE, 0.5 + 0.5 * sin(_t * 8.0))
	best.a = 1.0 if _res_score_done else 0.0
	_result_best.modulate = best
	_result_stats.modulate = Color(0.9, 0.9, 1.0, clampf((_res_t - STATS_AT) / 0.3, 0.0, 1.0))

	var r := (_res_t - RANK_AT) / RANK_SLAM
	if r < 0.0 or _res_rank == "":
		_result_rank.visible = false
		# No rank to slam down: the ceremony still ends on the same beat.
		if r >= 0.0 and not _res_rank_done:
			_res_rank_done = true
			rank_revealed.emit("", _new_best)
		return
	_result_rank.visible = true
	var rs := 1.0
	var ra := 1.0
	if r < 1.0:
		# Falls toward the panel from in front of it, accelerating.
		rs = lerpf(4.0, 1.0, r * r)
		ra = r
	else:
		if not _res_rank_done:
			_res_rank_done = true
			Sfx.play(&"slam", 0.0)
			if Fx.instance:
				var n := _results_root.global_transform.basis.z.normalized()
				Fx.instance.ring(_result_rank.global_position + n * 0.03, _res_rank_color, 1.5, 0.45, n)
				Fx.instance.spark(_result_rank.global_position + n * 0.05, _res_rank_color)
			rank_revealed.emit(_res_rank, _new_best)
		# Rings like a struck bell, then settles.
		var since := _res_t - RANK_AT - RANK_SLAM
		rs = 1.0 - 0.18 * exp(-since * 9.0) * cos(since * 30.0)
	_result_rank.scale = Vector3(rs, rs, rs)
	_result_rank.modulate = Color(_res_rank_color, ra)
	_result_rank.outline_modulate = Color(_res_rank_color, 0.4 * ra)


## Stage results ceremony: the panel pops in, the stars land one at a time,
## and the rest fades in once the last one is down.
func _update_stage_results(delta: float) -> void:
	_sr_t += delta
	var x := clampf(_sr_t / 0.22, 0.0, 1.0) - 1.0
	var s := maxf(0.001, 1.0 + 2.7 * x * x * x + 1.7 * x * x)
	_sr_root.scale = Vector3(s, s, s)
	for i in 3:
		var since := _sr_t - (STAR_AT + STAR_STEP * float(i))
		var lit := i < _sr_count and since >= 0.0
		# Lands big, then settles.
		_sr_stars.set_star(i, lit, 1.0 + 0.9 * exp(-since * 9.0) if lit else 1.0)
		if lit and _sr_landed <= i:
			_sr_landed = i + 1
			Sfx.play(&"slam", -3.0, 0.9 + 0.16 * float(i))
			if Fx.instance:
				var n := _sr_root.global_transform.basis.z.normalized()
				var at := _sr_stars.stars[i].global_position + n * 0.03
				Fx.instance.ring(at, Palette.GOLD, 0.9, 0.4, n)
				Fx.instance.spark(at, Palette.GOLD)
	var settled := STAR_AT + STAR_STEP * float(maxi(_sr_count - 1, 0)) + 0.2
	if _sr_t >= settled and not _sr_done:
		_sr_done = true
		stars_revealed.emit(_sr_count, _sr_new_best)
	var a := clampf((_sr_t - settled) / 0.3, 0.0, 1.0)
	_sr_detail.modulate = Color(1.0, 1.0, 1.0, clampf(_sr_t / 0.3, 0.0, 1.0))
	var hint := Palette.GOLD
	if _sr_new_best and _sr_count >= 3:
		hint = Palette.GOLD.lerp(Color.WHITE, 0.5 + 0.5 * sin(_t * 8.0))
	_sr_hint.modulate = Color(hint, a)
	_sr_stats.modulate = Color(0.9, 0.9, 1.0, a)


static func rank_color(rank: String) -> Color:
	match rank:
		"S":
			return Palette.GOLD
		"A":
			return Palette.MAGENTA
		"B":
			return Palette.CYAN
		"C":
			return Palette.GREEN
	return Palette.PURPLE


static func format_score(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if n < 0 else "") + out


func _process(delta: float) -> void:
	_t += delta
	if _quit_armed > 0.0:
		_quit_armed -= delta
		if _quit_armed <= 0.0:
			_disarm_quit()
	if _main.visible:
		var glow := 0.65 + 0.2 * sin(_t * 2.2) + 0.1 * sin(_t * 7.3)
		_title.outline_modulate = Color(1.0, 0.1, 0.7, glow)
		for i in _bestiary.size():
			var bot := _bestiary[i]
			var t := _t + float(i) * 1.3
			bot.head.rotation = Vector3(0.0, sin(t * 0.9) * 0.3, sin(t * 2.0) * 0.12)
			bot.position.y = 0.05 + sin(t * 2.4) * 0.012
			var blink := maxf(0.0, 1.0 - absf(fmod(t, 3.7) - 0.1) * 12.0)
			bot.set_blink(blink)
	if _results.visible:
		_update_results(delta)
	if _stage_results.visible:
		_update_stage_results(delta)
