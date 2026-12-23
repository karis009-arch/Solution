extends Node
## Persists shift progression and custom night settings using Godot's ConfigFile.

const SAVE_PATH := "user://sector07_save.cfg"
const MAX_NIGHTS := 5

var unlocked_night: int = 1
var selected_night: int = 1
var ending_unlocked: bool = false
var best_grades: Dictionary = {}
var custom_ai_levels: Dictionary = {
	"entity_001": 5,
	"entity_002": 4,
	"entity_003": 4,
}
var is_custom_night: bool = false


func _ready() -> void:
	load_progress()


func load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		unlocked_night = clampi(int(cfg.get_value("progress", "unlocked_night", 1)), 1, MAX_NIGHTS)
		ending_unlocked = bool(cfg.get_value("progress", "ending_unlocked", false))
		best_grades = cfg.get_value("progress", "best_grades", {})
	else:
		unlocked_night = 1
		ending_unlocked = false
		best_grades = {}


func save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "unlocked_night", unlocked_night)
	cfg.set_value("progress", "ending_unlocked", ending_unlocked)
	cfg.set_value("progress", "best_grades", best_grades)
	cfg.save(SAVE_PATH)


func unlock_next_night(completed_night: int) -> void:
	if completed_night >= MAX_NIGHTS:
		ending_unlocked = true
	elif completed_night >= unlocked_night and unlocked_night < MAX_NIGHTS:
		unlocked_night = completed_night + 1
	save_progress()


func record_grade(night_key: String, grade: String) -> void:
	const RANK := {"C": 1, "B": 2, "A": 3, "S": 4, "S+": 5}
	var prev := str(best_grades.get(night_key, ""))
	if int(RANK.get(grade, 0)) > int(RANK.get(prev, 0)):
		best_grades[night_key] = grade
		save_progress()


func reset_progress() -> void:
	unlocked_night = 1
	selected_night = 1
	ending_unlocked = false
	best_grades = {}
	save_progress()
