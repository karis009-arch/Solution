class_name PowerSystem
extends Node
## Simulates facility backup power consumption based on active subsystems
## (Doors, Floodlights, CCTV Monitor, and Substation Siphon).

@export var max_power: float = 100.0
@export var base_drain_per_second: float = 0.145 # Balanced 3m48s shift: ~33% idle, tight on high Nights

var night_drain_scale: float = 1.0

var current_power: float = 100.0
var is_depleted: bool = false
var is_active: bool = true

var _left_door: bool = false
var _right_door: bool = false
var _vent_sealed: bool = false
var _vent_gate_closed: bool = false
var _left_light: bool = false
var _right_light: bool = false
var _monitor_open: bool = false
var _substation_siphon: bool = false


func _ready() -> void:
	current_power = max_power
	EventBus.door_toggled.connect(func(side: String, closed: bool) -> void:
		if side == "left":
			_left_door = closed
		else:
			_right_door = closed
	)
	EventBus.vent_toggled.connect(func(closed: bool) -> void: _vent_sealed = closed)
	EventBus.vent_gate_toggled.connect(func(gate_id: String, closed: bool) -> void:
		if gate_id == "v2_v1":
			_vent_gate_closed = closed
	)
	EventBus.light_toggled.connect(func(side: String, on: bool) -> void:
		if side == "left":
			_left_light = on
		else:
			_right_light = on
	)
	EventBus.monitor_toggled.connect(func(open: bool) -> void: _monitor_open = open)
	EventBus.substation_siphon_changed.connect(func(active: bool) -> void: _substation_siphon = active)
	EventBus.night_completed.connect(func(_n: int) -> void: is_active = false)
	EventBus.jumpscare_triggered.connect(func(_id: String, _name: String) -> void: is_active = false)
	EventBus.power_changed.emit(current_power, get_usage_bars())


func _process(delta: float) -> void:
	if not is_active or is_depleted:
		return

	var bars := get_usage_bars()
	var drain_multiplier := 1.0 + float(bars - 1) * 0.72
	current_power = maxf(0.0, current_power - base_drain_per_second * night_drain_scale * drain_multiplier * delta)
	EventBus.power_changed.emit(current_power, bars)

	if current_power <= 0.0:
		is_depleted = true
		EventBus.power_depleted.emit()


func get_usage_bars() -> int:
	var bars := 1
	if _left_door:
		bars += 1
	if _right_door:
		bars += 1
	if _vent_sealed:
		bars += 1
	if _vent_gate_closed:
		bars += 1
	if _left_light or _right_light:
		bars += 1
	if _monitor_open:
		bars += 1
	if _substation_siphon:
		bars += 1
	return mini(bars, 6)
