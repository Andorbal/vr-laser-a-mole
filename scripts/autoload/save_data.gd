extends Node
## Persistent settings and high scores (autoload "Save").

const PATH := "user://laser_a_mole.cfg"
const TEST_PATH := "user://laser_a_mole_test.cfg"

var music_enabled := true
var sfx_volume := 1.0
var _best: Dictionary = {}
var _cfg := ConfigFile.new()
var _path := PATH


func _ready() -> void:
	if _cfg.load(PATH) == OK:
		music_enabled = bool(_cfg.get_value("settings", "music", true))
		sfx_volume = float(_cfg.get_value("settings", "sfx_volume", 1.0))
		if _cfg.has_section("best"):
			for key in _cfg.get_section_keys("best"):
				_best[key] = int(_cfg.get_value("best", key, 0))


## Switches to a throwaway save that starts empty, so automated tests never
## touch (or depend on) the player's real settings and best scores.
func use_test_profile() -> void:
	_path = TEST_PATH
	_cfg = ConfigFile.new()
	_best.clear()
	music_enabled = true
	sfx_volume = 1.0
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)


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


func set_music_enabled(on: bool) -> void:
	music_enabled = on
	_cfg.set_value("settings", "music", on)
	_write()


func _write() -> void:
	_cfg.set_value("settings", "sfx_volume", sfx_volume)
	var err := _cfg.save(_path)
	if err != OK:
		push_warning("Could not save settings: %s" % error_string(err))
