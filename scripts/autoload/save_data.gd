extends Node
## Persistent settings, high scores and campaign progress (autoload "Save").

signal settings_changed

const PATH := "user://laser_a_mole.cfg"
const TEST_PATH := "user://laser_a_mole_test.cfg"

var music_volume := 1.0 ## 0..1. Zero turns the music off.
var sfx_volume := 1.0 ## 0..1.
var slow_motion := true ## Comfort: brief slow motion on big hits (see Juice).
var reduced_flashes := false ## Comfort: dims shockwaves and explosion flashes.
var music_enabled: bool:
	get:
		return music_volume > 0.0

var _best: Dictionary = {}
var _stars: Dictionary = {} ## Stage id -> most stars earned on it (1..3).
var _stage_best: Dictionary = {} ## Stage id -> best measure on a completed run.
var _cfg := ConfigFile.new()
var _path := PATH


func _ready() -> void:
	_load(PATH)


func _load(path: String) -> void:
	_cfg = ConfigFile.new()
	_best.clear()
	_stars.clear()
	_stage_best.clear()
	if _cfg.load(path) == OK:
		music_volume = clampf(float(_cfg.get_value("settings", "music_volume", 1.0)), 0.0, 1.0)
		# Saves from before the volume setting only stored music on/off.
		if not _cfg.has_section_key("settings", "music_volume") and not bool(_cfg.get_value("settings", "music", true)):
			music_volume = 0.0
		sfx_volume = clampf(float(_cfg.get_value("settings", "sfx_volume", 1.0)), 0.0, 1.0)
		slow_motion = bool(_cfg.get_value("settings", "slow_motion", true))
		reduced_flashes = bool(_cfg.get_value("settings", "reduced_flashes", false))
		if _cfg.has_section("best"):
			for key in _cfg.get_section_keys("best"):
				_best[key] = int(_cfg.get_value("best", key, 0))
		if _cfg.has_section("stars"):
			for key in _cfg.get_section_keys("stars"):
				_stars[key] = clampi(int(_cfg.get_value("stars", key, 0)), 0, 3)
		if _cfg.has_section("stage_best"):
			for key in _cfg.get_section_keys("stage_best"):
				_stage_best[key] = float(_cfg.get_value("stage_best", key, 0.0))


## Switches to a throwaway save that starts empty, so automated tests never
## touch (or depend on) the player's real settings and best scores.
func use_test_profile() -> void:
	_path = TEST_PATH
	_cfg = ConfigFile.new()
	_best.clear()
	_stars.clear()
	_stage_best.clear()
	music_volume = 1.0
	sfx_volume = 1.0
	slow_motion = true
	reduced_flashes = false
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)
	settings_changed.emit()


func best_score(mode_id: String) -> int:
	return int(_best.get(mode_id, 0))


## Records a score; returns true if it is a new best.
func submit_score(mode_id: String, score: int) -> bool:
	if score <= best_score(mode_id):
		return false
	_best[mode_id] = score
	_cfg.set_value("best", mode_id, score)
	_write()
	return true


## Most stars earned on a campaign stage; 0 if it has never been completed.
func stage_stars(stage_id: String) -> int:
	return int(_stars.get(stage_id, 0))


func has_stage_best(stage_id: String) -> bool:
	return _stage_best.has(stage_id)


func stage_best(stage_id: String) -> float:
	return float(_stage_best.get(stage_id, 0.0))


## Records a completed run of a campaign stage: its stars, and [param value]
## on the stage's measure. Neither ever gets worse. Returns true if the value
## is a new best.
func submit_stage(stage_id: String, stars: int, value: float, lower_is_better: bool) -> bool:
	var new_best := not has_stage_best(stage_id) \
			or (value < stage_best(stage_id) if lower_is_better else value > stage_best(stage_id))
	if new_best:
		_stage_best[stage_id] = value
		_cfg.set_value("stage_best", stage_id, value)
	if stars > stage_stars(stage_id):
		_stars[stage_id] = clampi(stars, 0, 3)
		_cfg.set_value("stars", stage_id, _stars[stage_id])
	_write()
	return new_best


func set_music_volume(volume: float) -> void:
	music_volume = clampf(volume, 0.0, 1.0)
	_write()
	settings_changed.emit()


func set_sfx_volume(volume: float) -> void:
	sfx_volume = clampf(volume, 0.0, 1.0)
	_write()
	settings_changed.emit()


func set_slow_motion(on: bool) -> void:
	slow_motion = on
	_write()
	settings_changed.emit()


func set_reduced_flashes(on: bool) -> void:
	reduced_flashes = on
	_write()
	settings_changed.emit()


func _write() -> void:
	_cfg.set_value("settings", "music_volume", music_volume)
	_cfg.set_value("settings", "sfx_volume", sfx_volume)
	_cfg.set_value("settings", "slow_motion", slow_motion)
	_cfg.set_value("settings", "reduced_flashes", reduced_flashes)
	# Replaced by music_volume.
	if _cfg.has_section_key("settings", "music"):
		_cfg.erase_section_key("settings", "music")
	var err := _cfg.save(_path)
	if err != OK:
		push_warning("Could not save settings: %s" % error_string(err))
