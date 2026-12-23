class_name SpecimenAgent
extends Node
## Finite State Machine (FSM) for the 3 distinct entities:
## - ENTITY-001 THE DISTORTED: slow patrol, fast CHASE when player noise is high
## - ENTITY-002 THE HOLLOW: silent movement & shadow camouflage, stunned by CCTV flash
## - ENTITY-003 THE MUTANT: fast climber, ambushes from OVERHEAD_VENT above the desk

enum State {
	PATROL,
	CHASE,
	AT_ENTRY,
	BREACHED,
}

@export var data: SpecimenData

var current_room: String = "CAM_07"
var _prev_room: String = "CAM_07"
var state: State = State.PATROL
var ai_level: int = 3
var current_hour: int = 0
var is_active: bool = true

var _move_timer: float = 0.0
var _entry_timer: float = 0.0
var _route_index: int = 0
var _chase_timer: float = 0.0
var _noise_level: float = 0.0

var _door_states: Dictionary = {"left": false, "right": false, "vent": false}
var _vent_gate_closed: bool = false
var _watched_camera: String = ""
var _is_monitor_open: bool = false


func setup(profile: SpecimenData, night_number: int, override_ai: int = -1) -> void:
	data = profile
	current_room = data.start_room
	_prev_room = data.start_room
	state = State.PATROL
	_route_index = 0
	if override_ai >= 0:
		ai_level = clampi(override_ai, 0, 20)
	else:
		var idx := clampi(night_number - 1, 0, data.base_ai_by_night.size() - 1)
		ai_level = data.base_ai_by_night[idx]
	_move_timer = randf_range(data.move_interval * 0.65, data.move_interval * 1.15)


func _ready() -> void:
	EventBus.door_toggled.connect(func(side: String, closed: bool) -> void: _door_states[side] = closed)
	EventBus.vent_toggled.connect(func(closed: bool) -> void: _door_states["vent"] = closed)
	EventBus.vent_gate_toggled.connect(func(gate_id: String, closed: bool) -> void:
		if gate_id == "v2_v1":
			_vent_gate_closed = closed
	)
	EventBus.camera_switched.connect(func(cam_id: String) -> void: _watched_camera = cam_id)
	EventBus.monitor_toggled.connect(func(is_open: bool) -> void: _is_monitor_open = is_open)
	EventBus.noise_level_changed.connect(_on_noise_changed)
	EventBus.audio_lure_triggered.connect(_on_audio_lure)
	EventBus.cctv_flash_triggered.connect(_on_cctv_flash)
	EventBus.hour_changed.connect(func(hr: int, _txt: String) -> void: current_hour = hr)
	EventBus.power_depleted.connect(_on_power_depleted)
	EventBus.night_completed.connect(func(_n: int) -> void: is_active = false)
	EventBus.jumpscare_triggered.connect(func(_id: String, _name: String) -> void: is_active = false)


func _process(delta: float) -> void:
	if not is_active or data == null or ai_level <= 0:
		return

	match state:
		State.PATROL:
			_move_timer -= delta
			if _move_timer <= 0.0:
				_move_timer = data.move_interval
				_attempt_movement_opportunity(false)
		State.CHASE:
			_chase_timer -= delta
			_move_timer -= delta
			if _move_timer <= 0.0:
				_move_timer = data.chase_move_interval
				_attempt_movement_opportunity(true)
			if _chase_timer <= 0.0 and _noise_level < 0.45:
				state = State.PATROL
		State.AT_ENTRY:
			_entry_timer -= delta
			if _entry_timer <= 0.0:
				_resolve_entry_check()
		State.BREACHED:
			pass


func get_effective_ai(is_chasing: bool = false) -> int:
	var hour_bonus := 0
	if current_hour >= 2:
		hour_bonus += 1
	if current_hour >= 4:
		hour_bonus += 2
	if is_chasing:
		hour_bonus += 5
	return clampi(ai_level + hour_bonus, 0, 20)


func _attempt_movement_opportunity(is_chasing: bool) -> void:
	if randi_range(1, 20) > get_effective_ai(is_chasing):
		return

	# THE HOLLOW slows slightly when directly caught in an active camera feed.
	if data.silent_camo and _is_monitor_open and _watched_camera == current_room:
		if randf() < 0.35:
			return

	var next_room := _choose_next_room()
	if next_room == current_room or next_room.is_empty():
		return

	# Check sealed duct bulkhead between VENT_02 and VENT_01, or sealed ceiling hatch between VENT_01 and OVERHEAD_VENT.
	if _is_vent_transition_blocked(current_room, next_room):
		var gate_key := "vent_gate" if (current_room == "VENT_02" and next_room == "VENT_01") else "vent"
		EventBus.specimen_blocked.emit(data.specimen_id, gate_key)
		_retreat_to_previous_room(next_room)
		return

	var prev := current_room
	_prev_room = prev
	current_room = next_room
	EventBus.specimen_moved.emit(data.specimen_id, prev, current_room, data.silent_camo)

	if current_room == "LEFT_DOOR" or current_room == "RIGHT_DOOR" or current_room == "OVERHEAD_VENT":
		state = State.AT_ENTRY
		_entry_timer = data.door_patience


func _is_vent_transition_blocked(from_room: String, to_room: String) -> bool:
	if from_room == "VENT_02" and to_room == "VENT_01" and _vent_gate_closed:
		return true
	if from_room == "VENT_01" and to_room == "OVERHEAD_VENT" and bool(_door_states.get("vent", false)):
		return true
	return false


func _retreat_to_previous_room(blocked_room: String) -> void:
	# Retreat back to the exact previous room the entity came from (never forward into the sealed duct).
	var from_room := current_room
	var target := _prev_room
	if target.is_empty() or target == from_room or target == blocked_room:
		var idx := maxi(0, data.route_rooms.find(from_room) - 1)
		target = data.route_rooms[idx] if not data.route_rooms.is_empty() else from_room
	current_room = target
	_route_index = maxi(0, data.route_rooms.find(current_room))
	state = State.PATROL
	_move_timer = data.move_interval * 1.35
	EventBus.specimen_moved.emit(data.specimen_id, from_room, current_room, data.silent_camo)


func _choose_next_room() -> String:
	if data.route_rooms.is_empty():
		return current_room
	# Occasional dynamic side-branching across the 12-camera facility so patrol routes stay fresh!
	if state == State.PATROL and randf() < 0.24:
		if data.specimen_id == "entity_001" and current_room == "CAM_02":
			return "CAM_06"
		elif data.specimen_id == "entity_002" and current_room == "CAM_09":
			return "CAM_10"
		elif data.specimen_id == "entity_003" and current_room == "CAM_10":
			return "CAM_03"
	# Recover cleanly back onto the primary route after a side detour
	if current_room == "CAM_06" and data.specimen_id == "entity_001":
		return "CAM_02"
	if current_room == "CAM_10" and data.specimen_id == "entity_002":
		return "CAM_03"
	if current_room == "CAM_03" and data.specimen_id == "entity_003":
		return "CAM_05"
	if current_room == "CAM_05" and data.specimen_id == "entity_003":
		return "VENT_02"
	var idx := data.route_rooms.find(current_room)
	if idx == -1:
		_route_index = 0
		return data.route_rooms[0]
	if idx < data.route_rooms.size() - 1:
		_route_index = idx + 1
		return data.route_rooms[_route_index]
	return current_room


func _resolve_entry_check() -> void:
	var entry_key := "left"
	if current_room == "RIGHT_DOOR":
		entry_key = "right"
	elif current_room == "OVERHEAD_VENT":
		entry_key = "vent"

	var is_sealed: bool = _door_states.get(entry_key, false)
	if is_sealed:
		EventBus.specimen_blocked.emit(data.specimen_id, entry_key)
		_retreat_from_entry()
	else:
		state = State.BREACHED
		EventBus.jumpscare_triggered.emit(data.specimen_id, data.codename)


func _retreat_from_entry() -> void:
	state = State.PATROL
	var prev := current_room
	if current_room == "OVERHEAD_VENT" and not _prev_room.is_empty() and _prev_room != current_room:
		current_room = _prev_room
		_route_index = maxi(0, data.route_rooms.find(current_room))
	else:
		var fallback_idx := maxi(0, data.route_rooms.size() - 3)
		current_room = data.route_rooms[fallback_idx]
		_route_index = fallback_idx
	_move_timer = data.move_interval * 1.25
	EventBus.specimen_moved.emit(data.specimen_id, prev, current_room, data.silent_camo)


func _on_noise_changed(level: float) -> void:
	_noise_level = level
	if not is_active or data == null or not data.detects_sound:
		return
	if state == State.PATROL and level >= 0.65 and ai_level > 0:
		# ENTITY-001 hears loud facility noise and switches from slow patrol to fast CHASE!
		state = State.CHASE
		_chase_timer = 7.5
		_move_timer = minf(_move_timer, data.chase_move_interval)


func _on_audio_lure(cam_id: String) -> void:
	if not is_active or data == null:
		return
	# Audio Lure calmly distracts THE DISTORTED to an adjacent camera room without raising
	# office noise — now with a chance to follow or ignore (higher AI = slightly harder to trick).
	if data.detects_sound and state != State.BREACHED:
		var facility := get_parent().get_node_or_null("FacilityMap") as FacilityMap
		if facility and facility.are_adjacent(current_room, cam_id) and cam_id != "LEFT_DOOR":
			var follow_chance := clampf(0.78 - float(ai_level) * 0.012, 0.52, 0.76)
			if state == State.CHASE:
				follow_chance *= 0.75
			if randf() <= follow_chance:
				var prev := current_room
				_prev_room = prev
				current_room = cam_id
				_route_index = maxi(0, data.route_rooms.find(cam_id))
				state = State.PATROL
				_chase_timer = 0.0
				_move_timer = data.move_interval * 1.8
				EventBus.specimen_moved.emit(data.specimen_id, prev, current_room, false)
				EventBus.audio_lure_resolved.emit(cam_id, true)
			else:
				EventBus.audio_lure_resolved.emit(cam_id, false)


func _on_cctv_flash(cam_id: String) -> void:
	if not is_active or data == null or not data.silent_camo:
		return
	if state != State.BREACHED and current_room == cam_id:
		# Flashing THE HOLLOW in darkness forces it to recoil backward one room.
		var prev := current_room
		var idx := maxi(0, data.route_rooms.find(current_room) - 1)
		current_room = data.route_rooms[idx]
		_route_index = idx
		state = State.PATROL
		_move_timer = data.move_interval * 1.4
		EventBus.specimen_moved.emit(data.specimen_id, prev, current_room, true)


func _on_power_depleted() -> void:
	_door_states["left"] = false
	_door_states["right"] = false
	_door_states["vent"] = false
	_vent_gate_closed = false
