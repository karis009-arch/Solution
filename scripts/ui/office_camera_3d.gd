class_name OfficeCamera3D
extends Camera3D
## First-person seated 3D Security Office camera with smooth yaw/pitch look,
## 3D raycast interaction for wall buttons, and camera shake feedback.

const MAX_YAW_DEG := 64.0
const MAX_PITCH_UP := 34.0
const MAX_PITCH_DOWN := -14.0
const YAW_SPEED := 115.0

var yaw_deg: float = 0.0
var pitch_deg: float = -4.0
var monitor_open: bool = false
var power_out: bool = false
var is_jumpscaring: bool = false

var _left_door_closed: bool = false
var _right_door_closed: bool = false
var _vent_sealed: bool = false
var _left_light_on: bool = false
var _right_light_on: bool = false
var _shake: float = 0.0
var _time: float = 0.0
var _base_pos := Vector3(0.0, 1.48, 0.55)
var _using_touch: bool = false
var _has_mouse_moved: bool = false
var _touch_idx: int = -1
var _touch_drag_dist: float = 0.0
var _target_pitch_touch: float = -4.0


func _ready() -> void:
	position = _base_pos
	fov = 62.0
	EventBus.monitor_toggled.connect(func(is_open: bool) -> void:
		monitor_open = is_open
		if is_open:
			_set_light("left", false)
			_set_light("right", false)
	)
	EventBus.specimen_blocked.connect(func(_id: String, _side: String) -> void:
		_shake = 0.16
	)
	EventBus.door_toggled.connect(func(_side: String, closed: bool) -> void:
		if closed:
			_shake = maxf(_shake, 0.035)
	)
	EventBus.vent_toggled.connect(func(closed: bool) -> void:
		if closed:
			_shake = maxf(_shake, 0.035)
	)
	EventBus.power_depleted.connect(func() -> void:
		power_out = true
		_left_door_closed = false
		_right_door_closed = false
		_vent_sealed = false
		_left_light_on = false
		_right_light_on = false
	)


func _process(delta: float) -> void:
	_time += delta
	if not monitor_open and not is_jumpscaring:
		_handle_look(delta)

	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 0.45)

	var j_amt := 0.08 if is_jumpscaring else _shake
	var shake_vec := Vector3.ZERO
	if j_amt > 0.0:
		shake_vec = Vector3(randf_range(-j_amt, j_amt), randf_range(-j_amt, j_amt), 0.0)

	var target_fov := 78.0 if is_jumpscaring else 62.0
	fov = lerpf(fov, target_fov, minf(1.0, delta * 14.0))

	var breathe := Vector3(0.0, sin(_time * 1.4) * 0.012, 0.0)
	position = _base_pos + breathe + shake_vec
	rotation_degrees = Vector3(pitch_deg, yaw_deg, 0.0)


func _handle_look(delta: float) -> void:
	var sens := SaveManager.look_sensitivity
	# Use physical keys directly so A/D and Arrow keys work reliably on Thai & English layouts!
	var dir := Input.get_axis("pan_right", "pan_left")
	if is_zero_approx(dir):
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			dir += 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			dir -= 1.0
	var vp := get_viewport()
	var vp_size := vp.get_visible_rect().size
	var mouse := vp.get_mouse_position()

	if not _using_touch and _has_mouse_moved:
		if mouse.x < 210.0:
			dir += (210.0 - mouse.x) / 210.0
		elif mouse.x > vp_size.x - 210.0:
			dir -= (mouse.x - (vp_size.x - 210.0)) / 210.0
		var norm_y: float = mouse.y / maxf(1.0, vp_size.y)
		var target_pitch := lerpf(MAX_PITCH_UP, MAX_PITCH_DOWN, clampf(norm_y, 0.0, 1.0))
		pitch_deg = lerpf(pitch_deg, target_pitch, minf(1.0, delta * 7.0))
	elif _using_touch:
		pitch_deg = lerpf(pitch_deg, _target_pitch_touch, minf(1.0, delta * 10.0))
	else:
		pitch_deg = lerpf(pitch_deg, -4.0, minf(1.0, delta * 5.0))

	yaw_deg = clampf(yaw_deg + clampf(dir, -1.2, 1.2) * YAW_SPEED * sens * delta, -MAX_YAW_DEG, MAX_YAW_DEG)


func _input(event: InputEvent) -> void:
	if power_out or monitor_open or is_jumpscaring or get_tree().paused:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			var key := ke.physical_keycode if ke.physical_keycode != KEY_NONE else ke.keycode
			if key == KEY_Q:
				toggle_door("left")
				get_viewport().set_input_as_handled()
			elif key == KEY_E:
				toggle_door("right")
				get_viewport().set_input_as_handled()
			elif key == KEY_1 or key == KEY_F:
				toggle_light("left")
				get_viewport().set_input_as_handled()
			elif key == KEY_2 or key == KEY_G:
				toggle_light("right")
				get_viewport().set_input_as_handled()
			elif key == KEY_V:
				toggle_vent()
				get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if power_out or monitor_open or is_jumpscaring or get_tree().paused:
		return

	if event is InputEventMouseMotion:
		_using_touch = false
		_has_mouse_moved = true
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_using_touch = true
		if st.pressed and _touch_idx == -1:
			_touch_idx = st.index
			_touch_drag_dist = 0.0
		elif not st.pressed and st.index == _touch_idx:
			if _touch_drag_dist < 14.0:
				_raycast_button(st.position)
			_touch_idx = -1
		return
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_using_touch = true
		if sd.index == _touch_idx:
			var sens := SaveManager.look_sensitivity
			_touch_drag_dist += sd.relative.length()
			# Swipe left -> look right (-yaw), swipe down -> look up (+pitch to check ceiling vent)
			yaw_deg = clampf(yaw_deg - sd.relative.x * 0.22 * sens, -MAX_YAW_DEG, MAX_YAW_DEG)
			_target_pitch_touch = clampf(_target_pitch_touch + sd.relative.y * 0.16 * sens, MAX_PITCH_DOWN, MAX_PITCH_UP)
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_using_touch = false
		_raycast_button(event.position)


func _raycast_button(screen_pos: Vector2) -> void:
	var origin := project_ray_origin(screen_pos)
	var end := origin + project_ray_normal(screen_pos) * 14.0
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var collider: Object = hit.get("collider", null)
	if collider is Node:
		match (collider as Node).name:
			"btn_left_door":
				toggle_door("left")
			"btn_left_light":
				toggle_light("left")
			"btn_right_door":
				toggle_door("right")
			"btn_right_light":
				toggle_light("right")
			"btn_vent_seal":
				toggle_vent()


func toggle_door(side: String) -> void:
	if power_out:
		return
	if side == "left":
		_left_door_closed = not _left_door_closed
		EventBus.door_toggled.emit("left", _left_door_closed)
	else:
		_right_door_closed = not _right_door_closed
		EventBus.door_toggled.emit("right", _right_door_closed)


func toggle_vent() -> void:
	if power_out:
		return
	_vent_sealed = not _vent_sealed
	EventBus.vent_toggled.emit(_vent_sealed)


func toggle_light(side: String) -> void:
	if power_out:
		return
	if side == "left":
		_set_light("left", not _left_light_on)
		if _left_light_on:
			_set_light("right", false)
	else:
		_set_light("right", not _right_light_on)
		if _right_light_on:
			_set_light("left", false)


func _set_light(side: String, state: bool) -> void:
	if side == "left":
		if _left_light_on != state:
			_left_light_on = state
			EventBus.light_toggled.emit("left", _left_light_on)
	else:
		if _right_light_on != state:
			_right_light_on = state
			EventBus.light_toggled.emit("right", _right_light_on)
