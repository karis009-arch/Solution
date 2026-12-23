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

# User Settings (Item 2: Audio, Sensitivity, Graphics Quality Preset)
var master_volume: float = 0.85
var sfx_volume: float = 0.90
var ambient_volume: float = 0.70
var look_sensitivity: float = 1.0
var graphics_quality: String = "medium"


func _ready() -> void:
	graphics_quality = "medium" if OS.has_feature("web") else "high"
	load_progress()
	apply_audio_settings()


func load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		unlocked_night = clampi(int(cfg.get_value("progress", "unlocked_night", 1)), 1, MAX_NIGHTS)
		ending_unlocked = bool(cfg.get_value("progress", "ending_unlocked", false))
		best_grades = cfg.get_value("progress", "best_grades", {})
		master_volume = clampf(float(cfg.get_value("settings", "master_volume", 0.85)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("settings", "sfx_volume", 0.90)), 0.0, 1.0)
		ambient_volume = clampf(float(cfg.get_value("settings", "ambient_volume", 0.70)), 0.0, 1.0)
		look_sensitivity = clampf(float(cfg.get_value("settings", "look_sensitivity", 1.0)), 0.5, 2.0)
		var def_q := "medium" if OS.has_feature("web") else "high"
		var saved_q := str(cfg.get_value("settings", "graphics_quality", def_q))
		graphics_quality = saved_q if saved_q in ["low", "medium", "high"] else def_q
	else:
		unlocked_night = 1
		ending_unlocked = false
		best_grades = {}


func save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "unlocked_night", unlocked_night)
	cfg.set_value("progress", "ending_unlocked", ending_unlocked)
	cfg.set_value("progress", "best_grades", best_grades)
	cfg.set_value("settings", "master_volume", master_volume)
	cfg.set_value("settings", "sfx_volume", sfx_volume)
	cfg.set_value("settings", "ambient_volume", ambient_volume)
	cfg.set_value("settings", "look_sensitivity", look_sensitivity)
	cfg.set_value("settings", "graphics_quality", graphics_quality)
	cfg.save(SAVE_PATH)


func apply_audio_settings() -> void:
	var bus_idx := AudioServer.get_bus_index("Master")
	if bus_idx >= 0:
		AudioServer.set_bus_mute(bus_idx, master_volume <= 0.01)
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(0.001, master_volume)))


func update_settings(m_vol: float, s_vol: float, a_vol: float, sens: float, quality: String) -> void:
	master_volume = clampf(m_vol, 0.0, 1.0)
	sfx_volume = clampf(s_vol, 0.0, 1.0)
	ambient_volume = clampf(a_vol, 0.0, 1.0)
	look_sensitivity = clampf(sens, 0.5, 2.0)
	if quality in ["low", "medium", "high"]:
		graphics_quality = quality
	apply_audio_settings()
	save_progress()
	EventBus.settings_changed.emit()


func cycle_graphics_quality() -> String:
	var order := ["low", "medium", "high"]
	var next_idx := (order.find(graphics_quality) + 1) % order.size()
	graphics_quality = order[next_idx]
	save_progress()
	EventBus.settings_changed.emit()
	return graphics_quality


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
