class_name OfficeView
extends Node2D
## Renders and controls the 2.5D pan-able Security Office, Blast Doors,
## Hallway UV Floodlights, and doorway specimen silhouettes.

const WORLD_WIDTH := 1800.0
const VIEW_WIDTH := 1280.0
const VIEW_HEIGHT := 720.0
const PAN_SPEED := 920.0

var pan_x: float = (WORLD_WIDTH - VIEW_WIDTH) * 0.5
var pan_y: float = 0.0
var left_door_closed: bool = false
var right_door_closed: bool = false
var left_light_on: bool = false
var right_light_on: bool = false
var monitor_open: bool = false
var power_out: bool = false
var blackout_eyes_visible: bool = false

var left_door_anim: float = 0.0  # 0.0 = open, 1.0 = closed
var right_door_anim: float = 0.0
var _shake_amount: float = 0.0
var _time: float = 0.0
var _dust_motes: Array[Dictionary] = []

var _agents: Array[SpecimenAgent] = []
var _stages: Dictionary = {}

# Clickable button rects in world coordinates (aligned to office_bg.png switches)
var _btn_left_door := Rect2(386, 286, 72, 58)
var _btn_left_light := Rect2(386, 358, 72, 58)
var _btn_right_door := Rect2(1342, 286, 72, 58)
var _btn_right_light := Rect2(1342, 358, 72, 58)


func set_agents(agents: Array[SpecimenAgent], stages: Dictionary = {}) -> void:
	_agents = agents
	_stages = stages


func _ready() -> void:
	for i in 36:
		_dust_motes.append({
			"pos": Vector2(randf_range(80.0, WORLD_WIDTH - 80.0), randf_range(60.0, VIEW_HEIGHT - 60.0)),
			"vel": Vector2(randf_range(-10.0, 10.0), randf_range(-14.0, -4.0)),
			"r": randf_range(1.2, 2.8),
			"alpha": randf_range(0.08, 0.28),
		})
	EventBus.monitor_toggled.connect(func(is_open: bool) -> void:
		monitor_open = is_open
		if is_open:
			_set_light("left", false)
			_set_light("right", false)
	)
	EventBus.specimen_blocked.connect(func(_id: String, _side: String) -> void:
		_shake_amount = 10.0
	)
	EventBus.power_depleted.connect(_on_power_depleted)


func _process(delta: float) -> void:
	_time += delta
	_handle_panning(delta)

	left_door_anim = move_toward(left_door_anim, 1.0 if left_door_closed else 0.0, delta * 7.5)
	right_door_anim = move_toward(right_door_anim, 1.0 if right_door_closed else 0.0, delta * 7.5)

	if _shake_amount > 0.0:
		_shake_amount = maxf(0.0, _shake_amount - delta * 28.0)

	for mote in _dust_motes:
		var pos: Vector2 = mote["pos"] + mote["vel"] * delta
		if pos.y < 40.0:
			pos = Vector2(randf_range(80.0, WORLD_WIDTH - 80.0), VIEW_HEIGHT - 40.0)
		mote["pos"] = pos

	var breathe := Vector2(0.0, sin(_time * 1.4) * 2.5)
	var shake_offset := Vector2.ZERO
	if _shake_amount > 0.0:
		shake_offset = Vector2(randf_range(-_shake_amount, _shake_amount), randf_range(-_shake_amount, _shake_amount))

	position = Vector2(-pan_x, -pan_y) + breathe + shake_offset
	queue_redraw()


func _handle_panning(delta: float) -> void:
	if monitor_open:
		return

	var move_dir := Input.get_axis("pan_left", "pan_right")
	var mouse := get_viewport().get_mouse_position()
	var mouse_x := mouse.x
	if mouse_x < 210.0:
		move_dir -= (210.0 - mouse_x) / 210.0
	elif mouse_x > VIEW_WIDTH - 210.0:
		move_dir += (mouse_x - (VIEW_WIDTH - 210.0)) / 210.0

	pan_x = clampf(pan_x + clampf(move_dir, -1.2, 1.2) * PAN_SPEED * delta, 0.0, WORLD_WIDTH - VIEW_WIDTH)
	var target_y := clampf(((mouse.y / VIEW_HEIGHT) - 0.5) * 24.0, -12.0, 12.0)
	pan_y = lerpf(pan_y, target_y, minf(1.0, delta * 6.0))


func _unhandled_input(event: InputEvent) -> void:
	if power_out or monitor_open:
		return

	if event.is_action_pressed("toggle_left_door"):
		_toggle_door("left")
	elif event.is_action_pressed("toggle_right_door"):
		_toggle_door("right")
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var world_pos := get_local_mouse_position()
		if _btn_left_door.has_point(world_pos):
			_toggle_door("left")
		elif _btn_left_light.has_point(world_pos):
			_toggle_light("left")
		elif _btn_right_door.has_point(world_pos):
			_toggle_door("right")
		elif _btn_right_light.has_point(world_pos):
			_toggle_light("right")


func _toggle_door(side: String) -> void:
	if side == "left":
		left_door_closed = not left_door_closed
		EventBus.door_toggled.emit("left", left_door_closed)
	else:
		right_door_closed = not right_door_closed
		EventBus.door_toggled.emit("right", right_door_closed)


func _toggle_light(side: String) -> void:
	if side == "left":
		_set_light("left", not left_light_on)
		if left_light_on:
			_set_light("right", false)
	else:
		_set_light("right", not right_light_on)
		if right_light_on:
			_set_light("left", false)


func _set_light(side: String, state: bool) -> void:
	if side == "left":
		if left_light_on != state:
			left_light_on = state
			EventBus.light_toggled.emit("left", left_light_on)
	else:
		if right_light_on != state:
			right_light_on = state
			EventBus.light_toggled.emit("right", right_light_on)


func _on_power_depleted() -> void:
	power_out = true
	left_door_closed = false
	right_door_closed = false
	_set_light("left", false)
	_set_light("right", false)


func _get_specimen_at_door(door_id: String) -> SpecimenAgent:
	for agent in _agents:
		if agent.current_room == door_id:
			return agent
	return null


func _draw() -> void:
	var bg_tex := TextureCache.get_texture("res://assets/textures/office/office_bg.png")
	if bg_tex:
		var tint := Color(0.22, 0.24, 0.30) if power_out else Color.WHITE
		# Slight extra vertical margin (-16 to +16) so 2.5D vertical tilt never exposes black borders
		draw_texture_rect(bg_tex, Rect2(0, -18, WORLD_WIDTH, VIEW_HEIGHT + 36), false, tint)
	else:
		var bg_col := Color(0.03, 0.035, 0.045) if power_out else Color(0.06, 0.075, 0.095)
		draw_rect(Rect2(0, 0, WORLD_WIDTH, VIEW_HEIGHT), bg_col)

		# Floor & Ceiling perspective bands
		draw_rect(Rect2(0, 0, WORLD_WIDTH, 85), Color(0.035, 0.04, 0.055))
		draw_rect(Rect2(0, 540, WORLD_WIDTH, 180), Color(0.04, 0.045, 0.055))

		# Wall panels
		for i in range(1, 9):
			var x := i * 200.0
			draw_line(Vector2(x, 85), Vector2(x, 540), Color(0.11, 0.14, 0.18), 2.0)

		# Center Security Desk & Lab Banner
		_draw_center_station()

	# Left & Right Hallway Doors
	var has_bg := bg_tex != null
	var left_rect := Rect2(126, 132, 198, 458) if has_bg else Rect2(90, 120, 175, 420)
	var right_rect := Rect2(1476, 132, 198, 458) if has_bg else Rect2(1535, 120, 175, 420)
	_draw_doorway(left_rect, "left", left_door_anim, left_light_on, has_bg)
	_draw_doorway(right_rect, "right", right_door_anim, right_light_on, has_bg)

	# Door control panels
	_draw_control_panel(_btn_left_door, _btn_left_light, left_door_closed, left_light_on)
	_draw_control_panel(_btn_right_door, _btn_right_light, right_door_closed, right_light_on)

	# Ambient overhead light cone when powered
	if not power_out and bg_tex == null:
		draw_colored_polygon(
			PackedVector2Array([Vector2(760, 85), Vector2(1040, 85), Vector2(1260, 560), Vector2(540, 560)]),
			Color(0.18, 0.35, 0.42, 0.09)
		)

	# Floating atmospheric dust motes & foreground parallax cables for 2.5D depth
	if not power_out:
		for mote in _dust_motes:
			draw_circle(mote["pos"], mote["r"], Color(0.75, 0.92, 0.95, mote["alpha"]))

	_draw_foreground_parallax()


func _draw_doorway(rect: Rect2, side: String, door_anim: float, light_on: bool, has_bg: bool) -> void:
	# Deep corridor interior
	var flicker := 1.0 if randf() > 0.08 else 0.65
	if has_bg:
		if light_on and not power_out:
			var beam_alpha := 0.24 * flicker
			draw_rect(rect, Color(0.32, 0.58, 0.64, beam_alpha))
			# Inner volumetric spotlight wash
			draw_colored_polygon(
				PackedVector2Array([
					Vector2(rect.position.x + rect.size.x * 0.2, rect.position.y),
					Vector2(rect.position.x + rect.size.x * 0.8, rect.position.y),
					Vector2(rect.end.x, rect.end.y),
					Vector2(rect.position.x, rect.end.y),
				]),
				Color(0.65, 0.90, 0.95, 0.14 * flicker)
			)
	else:
		var hall_col := Color(0.015, 0.018, 0.025)
		if light_on and not power_out:
			hall_col = Color(0.16, 0.24, 0.28) * flicker
		draw_rect(rect, hall_col)

	# Specimen silhouette visible when UV light is on or during blackout flicker
	var door_room := "LEFT_DOOR" if side == "left" else "RIGHT_DOOR"
	var threat := _get_specimen_at_door(door_room)
	if threat != null and ((light_on and not power_out) or (side == "left" and blackout_eyes_visible)):
		var stage: ModelStage3D = _stages.get(threat.data.specimen_id, null)
		var door_tex := TextureCache.get_texture("res://assets/textures/specimens/%s_door.png" % threat.data.specimen_id)
		if stage and light_on:
			var dw := rect.size.x * 1.05
			var dh := dw * (4.0 / 3.0)
			var spr_rect := Rect2(rect.position.x + (rect.size.x - dw) * 0.5, rect.end.y - dh - 10.0, dw, dh)
			draw_circle(Vector2(rect.position.x + rect.size.x * 0.5, rect.end.y - 16.0), rect.size.x * 0.42, Color(0, 0, 0, 0.58))
			draw_texture_rect(stage.get_texture(), spr_rect, false)
		elif door_tex and light_on:
			var dw := rect.size.x
			var dh := dw * (4.0 / 3.0)
			var spr_rect := Rect2(rect.position.x, rect.end.y - dh - 14.0, dw, dh)
			# Soft ground shadow & dark hallway rim so specimen blends into corridor depth
			draw_circle(Vector2(rect.position.x + dw * 0.5, rect.end.y - 16.0), dw * 0.42, Color(0, 0, 0, 0.55))
			draw_texture_rect(door_tex, spr_rect, false, Color(0.68, 0.84, 0.90, 0.94))
			# Subtle eye glow flare
			var eye_col := threat.data.eye_color
			var eye_y := spr_rect.position.y + dh * 0.22
			draw_circle(Vector2(rect.position.x + dw * 0.43, eye_y), 10.0, Color(eye_col.r, eye_col.g, eye_col.b, 0.24))
			draw_circle(Vector2(rect.position.x + dw * 0.57, eye_y), 10.0, Color(eye_col.r, eye_col.g, eye_col.b, 0.24))
		else:
			var cx := rect.position.x + rect.size.x * 0.5
			var cy := rect.position.y + 165.0
			if light_on:
				# Tall eerie lab silhouette
				draw_circle(Vector2(cx, cy), 34.0, Color(0.05, 0.06, 0.08))
				draw_rect(Rect2(cx - 46, cy + 28, 92, 225), Color(0.04, 0.05, 0.07))
			# Glowing eyes
			var eye_col := threat.data.eye_color
			draw_circle(Vector2(cx - 12, cy - 2), 5.5, eye_col)
			draw_circle(Vector2(cx + 12, cy - 2), 5.5, eye_col)
			draw_circle(Vector2(cx - 12, cy - 2), 11.0, Color(eye_col.r, eye_col.g, eye_col.b, 0.25))
			draw_circle(Vector2(cx + 12, cy - 2), 11.0, Color(eye_col.r, eye_col.g, eye_col.b, 0.25))

	# Heavy steel blast door shutter
	if door_anim > 0.01:
		var shutter_h := rect.size.y * door_anim
		var shutter_rect := Rect2(rect.position.x, rect.position.y, rect.size.x, shutter_h)
		var shutter_tex := TextureCache.get_texture("res://assets/textures/office/door_%s.png" % side)
		if shutter_tex:
			draw_texture_rect(shutter_tex, shutter_rect, false)
		else:
			# Armored steel ribs & drop shadow
			draw_rect(Rect2(shutter_rect.position + Vector2(0, 6), shutter_rect.size), Color(0, 0, 0, 0.55))
			draw_rect(shutter_rect, Color(0.11, 0.13, 0.15))
			draw_rect(Rect2(rect.position.x + 8, rect.position.y, rect.size.x - 16, shutter_h), Color(0.15, 0.17, 0.20))
			for y_step in range(36, int(shutter_h) - 22, 48):
				draw_line(Vector2(rect.position.x + 6, rect.position.y + y_step), Vector2(rect.end.x - 6, rect.position.y + y_step), Color(0.06, 0.07, 0.08), 3.0)
				draw_line(Vector2(rect.position.x + 6, rect.position.y + y_step + 2), Vector2(rect.end.x - 6, rect.position.y + y_step + 2), Color(0.24, 0.27, 0.31, 0.45), 1.0)
			if shutter_h > 26.0:
				var bar_y := rect.position.y + shutter_h - 20.0
				draw_rect(Rect2(rect.position.x, bar_y, rect.size.x, 20.0), Color(0.10, 0.10, 0.11))
				for sx in range(0, int(rect.size.x) - 18, 28):
					draw_rect(Rect2(rect.position.x + sx + 4, bar_y + 3, 14, 14), Color(0.62, 0.44, 0.10, 0.85))

	# Frame outline
	if not has_bg:
		draw_rect(rect, Color(0.24, 0.28, 0.34), false, 6.0)
	else:
		# Subtle inner doorway depth vignette around edges
		draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 28), Color(0, 0, 0, 0.45))
		draw_rect(Rect2(rect.position.x, rect.end.y - 24, rect.size.x, 24), Color(0, 0, 0, 0.40))


func _draw_foreground_parallax() -> void:
	# Foreground elements shift faster than the background wall when panning for 2.5D depth
	var center_pan := (WORLD_WIDTH - VIEW_WIDTH) * 0.5
	var p_shift := (pan_x - center_pan) * -0.22
	var sway := sin(_time * 1.1) * 4.0

	# Left & Right foreground hanging cables at top edge
	var c_col := Color(0.02, 0.025, 0.03, 0.92)
	draw_line(Vector2(260 + p_shift, -20), Vector2(310 + p_shift + sway, 95), c_col, 7.0)
	draw_line(Vector2(310 + p_shift + sway, 95), Vector2(220 + p_shift, 210), c_col, 5.0)
	draw_line(Vector2(1540 + p_shift, -20), Vector2(1480 + p_shift - sway, 110), c_col, 7.0)
	draw_line(Vector2(1480 + p_shift - sway, 110), Vector2(1590 + p_shift, 225), c_col, 5.0)

	# Bottom foreground dark desk edge shadow bar
	draw_rect(Rect2(-120 + p_shift, VIEW_HEIGHT - 16, WORLD_WIDTH + 240, 40), Color(0.015, 0.02, 0.025, 0.85))


func _draw_control_panel(door_rect: Rect2, light_rect: Rect2, is_closed: bool, is_light: bool) -> void:
	var panel_bg := Rect2(door_rect.position.x - 10, door_rect.position.y - 14, 92, 156)
	draw_rect(Rect2(panel_bg.position + Vector2(3, 4), panel_bg.size), Color(0, 0, 0, 0.55))
	draw_rect(panel_bg, Color(0.06, 0.07, 0.085, 0.92))
	draw_rect(panel_bg, Color(0.22, 0.26, 0.30), false, 2.0)

	var d_col := Color(0.75, 0.15, 0.15) if is_closed else Color(0.12, 0.45, 0.28)
	if power_out:
		d_col = Color(0.10, 0.10, 0.12)
	draw_rect(door_rect, d_col)
	draw_rect(door_rect, Color(0.45, 0.52, 0.58), false, 1.5)
	draw_circle(door_rect.position + Vector2(10, 10), 3.0, Color(1.0, 0.4, 0.4) if is_closed else Color(0.4, 1.0, 0.6))
	draw_string(ThemeDB.fallback_font, door_rect.position + Vector2(14, 38), "DOOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.92, 0.95, 0.96))

	var l_col := Color(0.78, 0.72, 0.24) if is_light else Color(0.14, 0.17, 0.21)
	if power_out:
		l_col = Color(0.10, 0.10, 0.12)
	draw_rect(light_rect, l_col)
	draw_rect(light_rect, Color(0.45, 0.52, 0.58), false, 1.5)
	draw_circle(light_rect.position + Vector2(10, 10), 3.0, Color(1.0, 0.95, 0.55) if is_light else Color(0.35, 0.4, 0.45))
	draw_string(ThemeDB.fallback_font, light_rect.position + Vector2(12, 38), "LIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.08, 0.08, 0.1) if is_light else Color(0.88, 0.92, 0.94))


func _draw_center_station() -> void:
	# Warning poster / Sector plaque
	draw_rect(Rect2(745, 145, 310, 155), Color(0.08, 0.10, 0.13))
	draw_rect(Rect2(745, 145, 310, 155), Color(0.22, 0.65, 0.58, 0.6), false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(775, 185), "SECTOR-07 BIO-CONTAINMENT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.45, 0.95, 0.82))
	draw_string(ThemeDB.fallback_font, Vector2(775, 215), "PROTOCOLS:", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.75, 0.82, 0.88))
	draw_string(ThemeDB.fallback_font, Vector2(775, 240), "1. [Q / E] Seal West & East Doors", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.65, 0.72, 0.78))
	draw_string(ThemeDB.fallback_font, Vector2(775, 262), "2. [SPACE] Open CCTV & Audio Lure", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.65, 0.72, 0.78))
	draw_string(ThemeDB.fallback_font, Vector2(775, 284), "3. Watch CAM 06 Substation for VOLT", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.82, 0.35))

	# Desk
	draw_rect(Rect2(560, 445, 680, 115), Color(0.11, 0.13, 0.16))
	draw_rect(Rect2(560, 445, 680, 12), Color(0.20, 0.24, 0.29))

	# Decorative desk monitors
	var screen_col := Color(0.03, 0.04, 0.05) if power_out else Color(0.06, 0.24, 0.22)
	draw_rect(Rect2(640, 345, 150, 95), Color(0.15, 0.17, 0.20))
	draw_rect(Rect2(650, 355, 130, 75), screen_col)
	draw_rect(Rect2(1010, 345, 150, 95), Color(0.15, 0.17, 0.20))
	draw_rect(Rect2(1020, 355, 130, 75), screen_col)

	if not power_out:
		var pulse := 0.5 + 0.5 * sin(_time * 4.0)
		draw_circle(Vector2(715, 392), 14.0, Color(0.2, 0.9, 0.7, 0.35 + pulse * 0.4))
		draw_line(Vector2(1030, 392), Vector2(1140, 392), Color(0.25, 0.95, 0.65), 2.0)
