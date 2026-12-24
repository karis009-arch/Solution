class_name SecurityMonitor
extends Control
## Real-time 3D CCTV Surveillance Tablet using a shared-World3D SubViewport,
## interactive tactical facility map, Audio Lure, and Substation Reset Breaker.

var selected_cam: String = "CAM_01"
var lure_cooldown: float = 0.0
var reset_cooldown: float = 0.0

var _facility_map: FacilityMap
var _facility_3d: Facility3D
var _agents: Array[SpecimenAgent] = []
var _crt_overlay: ColorRect

var _cctv_viewport: SubViewport
var _cctv_camera: Camera3D
var _cctv_ir_light: SpotLight3D
var _feed_rect: TextureRect
var _feed_frame: Control
var _map_canvas: Control
var _cam_label: Label
var _status_label: Label
var _lure_btn: Button
var _flash_btn: Button
var _vent_gate_btn: Button
var _reboot_btn: Button
var _vent_gate_closed: bool = false
var _substation_faulted: bool = false
var _cam_buttons: Dictionary = {}

var _glitch_timer: float = 0.0
var _flash_timer: float = 0.0
var _static_sfx_cd: float = 0.0
var _hollow_on_cam: bool = false
var _cam_pan_time: float = 0.0
var _ui_refresh_timer: float = 0.0
var _last_glitch_u: float = -1.0
var _last_noise_u: float = -1.0
var _is_web: bool = false
var _sb_cam_sel_n: StyleBoxFlat
var _sb_cam_sel_h: StyleBoxFlat
var _sb_cam_sel_p: StyleBoxFlat
var _sb_cam_idle_n: StyleBoxFlat
var _sb_cam_idle_h: StyleBoxFlat
var _sb_cam_idle_p: StyleBoxFlat
var _sb_empty: StyleBoxEmpty
var _flip_tween: Tween
var _base_cam_xform: Transform3D = Transform3D.IDENTITY


func setup(facility_map: FacilityMap, facility_3d: Facility3D, agents: Array[SpecimenAgent], crt_overlay: ColorRect) -> void:
	_facility_map = facility_map
	_facility_3d = facility_3d
	_agents = agents
	_crt_overlay = crt_overlay
	_populate_minimap_buttons()


func _ready() -> void:
	_is_web = OS.has_feature("web")
	_sb_empty = StyleBoxEmpty.new()
	_sb_cam_sel_n = UITheme.make_button_box(Color(0.09, 0.20, 0.22), UITheme.COL_CYAN, 5)
	_sb_cam_sel_h = UITheme.make_button_box(Color(0.09, 0.20, 0.22).lightened(0.12), UITheme.COL_CYAN.lightened(0.2), 7)
	_sb_cam_sel_p = UITheme.make_button_box(UITheme.COL_CYAN * 0.35, Color.WHITE, 7)
	_sb_cam_idle_n = UITheme.make_button_box(Color(0.04, 0.07, 0.09), UITheme.COL_BORDER, 5)
	_sb_cam_idle_h = UITheme.make_button_box(Color(0.04, 0.07, 0.09).lightened(0.12), UITheme.COL_BORDER.lightened(0.2), 7)
	_sb_cam_idle_p = UITheme.make_button_box(UITheme.COL_BORDER * 0.35, Color.WHITE, 7)

	visible = false
	_build_ui()
	EventBus.specimen_moved.connect(_on_specimen_moved)
	EventBus.monitor_toggled.connect(_on_monitor_toggled)
	EventBus.vent_gate_toggled.connect(func(gate_id: String, closed: bool) -> void:
		if gate_id == "v2_v1":
			_vent_gate_closed = closed
			_update_buttons()
			if _map_canvas:
				_map_canvas.queue_redraw()
	)
	EventBus.substation_fault_changed.connect(func(faulted: bool) -> void:
		_substation_faulted = faulted
		_update_buttons()
		if _map_canvas:
			_map_canvas.queue_redraw()
	)
	EventBus.settings_changed.connect(_apply_quality_preset)
	_apply_quality_preset()
	EventBus.power_depleted.connect(func() -> void:
		if _flip_tween and _flip_tween.is_valid():
			_flip_tween.kill()
		_vent_gate_closed = false
		if _cctv_viewport:
			_cctv_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if _facility_3d:
			_facility_3d.set_monitor_view(false, selected_cam, false)
		visible = false
	)


func _on_monitor_toggled(is_open: bool) -> void:
	if _flip_tween and _flip_tween.is_valid():
		_flip_tween.kill()

	if is_open:
		visible = true
		if _cctv_viewport:
			_cctv_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		if _facility_3d:
			_facility_3d.set_monitor_view(true, selected_cam, false)
		position.y = 720.0
		modulate.a = 0.4
		_flip_tween = create_tween().set_parallel(true)
		_flip_tween.tween_property(self, "position:y", 0.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_flip_tween.tween_property(self, "modulate:a", 1.0, 0.12)
		_flip_tween.chain().tween_callback(func() -> void:
			# Once tablet covers the full screen, hide the office so WebGL2 doesn't render 2 scenes!
			if visible and _facility_3d:
				_facility_3d.set_monitor_view(true, selected_cam, true)
		)
		_trigger_glitch(0.45)
		_select_camera(selected_cam)
		AudioManager.set_monitor_room_audio(true, selected_cam)
	else:
		AudioManager.set_monitor_room_audio(false, "")
		if _facility_3d:
			_facility_3d.set_monitor_view(false, selected_cam, false)
		_flip_tween = create_tween().set_parallel(true)
		_flip_tween.tween_property(self, "position:y", 720.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_flip_tween.tween_property(self, "modulate:a", 0.2, 0.12)
		_flip_tween.chain().tween_callback(func() -> void:
			visible = false
			if _cctv_viewport:
				_cctv_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		)


func _process(delta: float) -> void:
	_cam_pan_time += delta
	if lure_cooldown > 0.0:
		lure_cooldown = maxf(0.0, lure_cooldown - delta)
	if reset_cooldown > 0.0:
		reset_cooldown = maxf(0.0, reset_cooldown - delta)

	if _glitch_timer > 0.0:
		_glitch_timer = maxf(0.0, _glitch_timer - delta)
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
	if _static_sfx_cd > 0.0:
		_static_sfx_cd = maxf(0.0, _static_sfx_cd - delta)

	# Detect if ENTITY-002 (THE HOLLOW) is lurking in the currently viewed CCTV camera
	_hollow_on_cam = false
	if visible:
		for agent in _agents:
			if agent.data.silent_camo and agent.current_room == selected_cam:
				_hollow_on_cam = true
				break
		if _hollow_on_cam and _flash_timer <= 0.0 and randf() < delta * 2.2:
			_trigger_glitch(0.24)
			if _static_sfx_cd <= 0.0:
				_static_sfx_cd = 1.6
				AudioManager.play_sfx("hollow_static", -10.0, 0.12)

	if _cctv_ir_light:
		_cctv_ir_light.light_energy = 12.0 if _flash_timer > 0.0 else (1.3 if _hollow_on_cam else 2.2)
	if _crt_overlay and _crt_overlay.material is ShaderMaterial:
		var mat := _crt_overlay.material as ShaderMaterial
		var g := clampf(_glitch_timer * 2.4 + (0.28 if (_hollow_on_cam and visible) else 0.0), 0.0, 1.0) if visible else 0.0
		var n := (0.22 if _hollow_on_cam else 0.10) if visible else 0.035
		if absf(g - _last_glitch_u) > 0.01:
			_last_glitch_u = g
			mat.set_shader_parameter("glitch_strength", g)
		if absf(n - _last_noise_u) > 0.005:
			_last_noise_u = n
			mat.set_shader_parameter("noise_intensity", n)
			if not _is_web:
				mat.set_shader_parameter("curvature", 0.065 if visible else 0.028)

	if visible:
		if _cctv_camera:
			var pan_angle := sin(_cam_pan_time * 0.45) * 0.18
			_cctv_camera.global_transform = _base_cam_xform.rotated_local(Vector3.UP, pan_angle)
		_ui_refresh_timer -= delta
		if _ui_refresh_timer <= 0.0:
			_ui_refresh_timer = 0.12
			_update_buttons()
			_feed_frame.queue_redraw()


func _build_ui() -> void:
	theme = UITheme.build_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.025, 0.028, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Real-time 3D SubViewport sharing the main World3D (lower gritty res on WebGL2 for smooth FPS!)
	_cctv_viewport = SubViewport.new()
	_cctv_viewport.size = Vector2i(480, 344) if _is_web else Vector2i(780, 560)
	_cctv_viewport.own_world_3d = false
	_cctv_viewport.msaa_3d = Viewport.MSAA_DISABLED if _is_web else Viewport.MSAA_2X
	_cctv_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_cctv_viewport)

	_cctv_camera = Camera3D.new()
	_cctv_camera.fov = 56.0
	_cctv_camera.current = true
	_cctv_viewport.add_child(_cctv_camera)

	_cctv_ir_light = SpotLight3D.new()
	_cctv_ir_light.light_color = Color(0.75, 0.98, 0.90)
	_cctv_ir_light.light_energy = 2.6
	_cctv_ir_light.spot_range = 14.0
	_cctv_ir_light.spot_angle = 65.0
	_cctv_camera.add_child(_cctv_ir_light)

	_feed_rect = TextureRect.new()
	_feed_rect.position = Vector2(28, 74)
	_feed_rect.size = Vector2(780, 560)
	_feed_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_feed_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_feed_rect.texture = _cctv_viewport.get_texture()
	add_child(_feed_rect)

	_feed_frame = Control.new()
	_feed_frame.position = Vector2(28, 74)
	_feed_frame.size = Vector2(780, 560)
	_feed_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_frame.draw.connect(_draw_feed_overlay)
	add_child(_feed_frame)

	_cam_label = Label.new()
	_cam_label.position = Vector2(46, 90)
	_cam_label.add_theme_font_size_override("font_size", 22)
	_cam_label.add_theme_color_override("font_color", Color(0.5, 1.0, 0.85))
	add_child(_cam_label)

	_status_label = Label.new()
	_status_label.position = Vector2(46, 122)
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.add_theme_color_override("font_color", Color(0.85, 0.9, 0.9))
	add_child(_status_label)

	# Right panel: Minimap & tactical tools
	var side_panel := Panel.new()
	side_panel.position = Vector2(828, 74)
	side_panel.size = Vector2(424, 560)
	add_child(side_panel)

	var map_title := Label.new()
	map_title.text = "FACILITY SURVEILLANCE MAP (LIVE 3D)"
	map_title.position = Vector2(18, 12)
	map_title.add_theme_font_size_override("font_size", 15)
	map_title.add_theme_color_override("font_color", Color(0.55, 0.95, 0.85))
	side_panel.add_child(map_title)

	_map_canvas = Control.new()
	_map_canvas.position = Vector2(18, 38)
	_map_canvas.size = Vector2(388, 356)
	_map_canvas.draw.connect(_draw_minimap)
	side_panel.add_child(_map_canvas)

	_lure_btn = Button.new()
	_lure_btn.position = Vector2(18, 404)
	_lure_btn.size = Vector2(388, 44)
	UITheme.style_accent_button(_lure_btn, UITheme.COL_AMBER, Color(0.14, 0.10, 0.03))
	_lure_btn.pressed.connect(_on_lure_pressed)
	side_panel.add_child(_lure_btn)

	_flash_btn = Button.new()
	_flash_btn.position = Vector2(18, 456)
	_flash_btn.size = Vector2(388, 44)
	UITheme.style_accent_button(_flash_btn, UITheme.COL_CYAN, Color(0.04, 0.12, 0.14))
	_flash_btn.pressed.connect(_on_flash_pressed)
	side_panel.add_child(_flash_btn)

	_vent_gate_btn = Button.new()
	_vent_gate_btn.position = Vector2(18, 508)
	_vent_gate_btn.size = Vector2(388, 44)
	UITheme.style_accent_button(_vent_gate_btn, UITheme.COL_AMBER, Color(0.10, 0.08, 0.03))
	_vent_gate_btn.pressed.connect(func() -> void: EventBus.vent_gate_toggled.emit("v2_v1", not _vent_gate_closed))
	side_panel.add_child(_vent_gate_btn)

	# Contextual CAM 06 Substation Breaker Reboot button overlaid cleanly on feed bottom when faulted!
	_reboot_btn = Button.new()
	_reboot_btn.visible = false
	_reboot_btn.position = Vector2(218, 564)
	_reboot_btn.size = Vector2(400, 52)
	_reboot_btn.text = "[R] REBOOT CAM 06 SUBSTATION (+4% PWR)"
	UITheme.style_accent_button(_reboot_btn, UITheme.COL_CRIMSON, Color(0.22, 0.05, 0.06))
	_reboot_btn.pressed.connect(func() -> void: EventBus.substation_reset_triggered.emit())
	add_child(_reboot_btn)


func _apply_quality_preset() -> void:
	if _cctv_viewport == null:
		return
	var q := SaveManager.graphics_quality
	if q == "low":
		_cctv_viewport.size = Vector2i(384, 276)
		_cctv_viewport.msaa_3d = Viewport.MSAA_DISABLED
	elif q == "high" and not _is_web:
		_cctv_viewport.size = Vector2i(780, 560)
		_cctv_viewport.msaa_3d = Viewport.MSAA_2X
	else:
		_cctv_viewport.size = Vector2i(480, 344) if _is_web else Vector2i(640, 460)
		_cctv_viewport.msaa_3d = Viewport.MSAA_DISABLED


func _populate_minimap_buttons() -> void:
	for btn in _cam_buttons.values():
		btn.queue_free()
	_cam_buttons.clear()

	if _facility_map:
		for cam_id in _facility_map.camera_order:
			var r := _facility_map.get_room(cam_id)
			var btn := Button.new()
			btn.text = r.cam_code
			btn.focus_mode = Control.FOCUS_NONE
			btn.size = Vector2(72, 26)
			btn.add_theme_font_size_override("font_size", 11)
			btn.position = Vector2(
				r.map_position.x * _map_canvas.size.x - 36,
				r.map_position.y * _map_canvas.size.y - 13
			)
			btn.pressed.connect(_select_camera.bind(cam_id))
			_map_canvas.add_child(btn)
			_cam_buttons[cam_id] = btn

	_select_camera("CAM_07")


func _select_camera(cam_id: String) -> void:
	selected_cam = cam_id
	if _facility_3d:
		_base_cam_xform = _facility_3d.get_camera_transform(cam_id)
		if visible:
			var hide_off := (_flip_tween == null or not _flip_tween.is_running())
			_facility_3d.set_monitor_view(true, cam_id, hide_off)
	_refresh_cam_button_styles()
	_update_buttons()
	if _map_canvas:
		_map_canvas.queue_redraw()
	if visible:
		AudioManager.set_monitor_room_audio(true, cam_id)
	_trigger_glitch(0.28)
	EventBus.camera_switched.emit(cam_id)


func _refresh_cam_button_styles() -> void:
	for cam_id: String in _cam_buttons.keys():
		var btn: Button = _cam_buttons[cam_id]
		var is_sel: bool = (cam_id == selected_cam)
		var label_short := cam_id.replace("CAM_", "C").replace("VENT_0", "V")
		btn.text = (">%s" % label_short) if is_sel else label_short
		btn.add_theme_stylebox_override("normal", _sb_cam_sel_n if is_sel else _sb_cam_idle_n)
		btn.add_theme_stylebox_override("hover", _sb_cam_sel_h if is_sel else _sb_cam_idle_h)
		btn.add_theme_stylebox_override("pressed", _sb_cam_sel_p if is_sel else _sb_cam_idle_p)
		btn.add_theme_stylebox_override("focus", _sb_empty)


func _on_lure_pressed() -> void:
	if lure_cooldown > 0.0:
		return
	lure_cooldown = 3.0
	EventBus.audio_lure_triggered.emit(selected_cam)


func _on_flash_pressed() -> void:
	if reset_cooldown > 0.0:
		return
	reset_cooldown = 4.5
	_flash_timer = 0.45
	EventBus.cctv_flash_triggered.emit(selected_cam)


func _on_specimen_moved(_id: String, from_room: String, to_room: String, is_silent: bool) -> void:
	if not is_silent and visible and (from_room == selected_cam or to_room == selected_cam):
		_trigger_glitch(0.65)


func _trigger_glitch(duration: float) -> void:
	_glitch_timer = maxf(_glitch_timer, duration)


func _update_buttons() -> void:
	var room := _facility_map.get_room(selected_cam) if _facility_map else null
	if room:
		_cam_label.text = "[REC] %s - %s" % [room.cam_code, room.display_name]

	var occupants: PackedStringArray = PackedStringArray()
	var hollow_here := false
	for agent in _agents:
		if agent.current_room == selected_cam:
			if agent.data.silent_camo and _flash_timer <= 0.0:
				# THE HOLLOW camouflages in darkness unless revealed by CCTV Flash!
				continue
			occupants.append(agent.data.codename)
			if agent.data.silent_camo:
				hollow_here = true

	if occupants.is_empty():
		_status_label.text = "STATUS: SECTOR CLEAR (SHADOWS UNVERIFIED)"
		_status_label.add_theme_color_override("font_color", Color(0.55, 0.9, 0.72))
	else:
		_status_label.text = "ALERT: MOTION DETECTED (%s)" % ", ".join(occupants)
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.42))

	var lure_in_range := _is_lure_in_range(selected_cam)
	if lure_cooldown > 0.0:
		_lure_btn.text = "AUDIO LURE RECHARGING (%.1fs)" % lure_cooldown
		_lure_btn.disabled = true
	elif lure_in_range:
		_lure_btn.text = "PLAY AUDIO LURE AT %s  [IN RANGE!]" % selected_cam.replace("_", " ")
		_lure_btn.disabled = false
	else:
		_lure_btn.text = "PLAY AUDIO LURE AT %s (Distracts 001)" % selected_cam.replace("_", " ")
		_lure_btn.disabled = false

	if _reboot_btn:
		_reboot_btn.visible = _substation_faulted and selected_cam == "CAM_06"

	if reset_cooldown > 0.0:
		_flash_btn.text = "UV FLASH RECHARGING (%.1fs)" % reset_cooldown
		_flash_btn.disabled = true
	elif hollow_here:
		_flash_btn.text = "UV FLASH: EXPOSED THE HOLLOW!"
		_flash_btn.disabled = false
	else:
		_flash_btn.text = "TRIGGER CCTV UV FLASH (Reveals & Stuns 002)"
		_flash_btn.disabled = false

	if _vent_gate_btn:
		if _vent_gate_closed:
			_vent_gate_btn.text = "[B] VENT GATE V2-V1: SEALED (BLOCKS VENT)"
			UITheme.style_accent_button(_vent_gate_btn, UITheme.COL_CRIMSON, Color(0.18, 0.04, 0.05))
		else:
			_vent_gate_btn.text = "[B] SEAL VENT GATE BETWEEN V2 & V1"
			UITheme.style_accent_button(_vent_gate_btn, UITheme.COL_AMBER, Color(0.10, 0.08, 0.03))


func _draw_feed_overlay() -> void:
	var w := _feed_frame.size.x
	var h := _feed_frame.size.y
	var corner := 22.0
	var bcol := Color(0.55, 0.95, 0.85, 0.75)
	_feed_frame.draw_line(Vector2(10, 10), Vector2(10 + corner, 10), bcol, 2.0)
	_feed_frame.draw_line(Vector2(10, 10), Vector2(10, 10 + corner), bcol, 2.0)
	_feed_frame.draw_line(Vector2(w - 10, 10), Vector2(w - 10 - corner, 10), bcol, 2.0)
	_feed_frame.draw_line(Vector2(w - 10, 10), Vector2(w - 10, 10 + corner), bcol, 2.0)
	_feed_frame.draw_line(Vector2(10, h - 10), Vector2(10 + corner, h - 10), bcol, 2.0)
	_feed_frame.draw_line(Vector2(10, h - 10), Vector2(10, h - 10 - corner), bcol, 2.0)
	_feed_frame.draw_line(Vector2(w - 10, h - 10), Vector2(w - 10 - corner, h - 10), bcol, 2.0)
	_feed_frame.draw_line(Vector2(w - 10, h - 10), Vector2(w - 10, h - 10 - corner), bcol, 2.0)

	if int(Time.get_ticks_msec() / 500) % 2 == 0:
		_feed_frame.draw_circle(Vector2(w - 36, 30), 8.0, Color(0.95, 0.2, 0.2))
	_feed_frame.draw_string(ThemeDB.fallback_font, Vector2(w - 86, 35), "REC", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.95, 0.35, 0.35))
	_feed_frame.draw_rect(Rect2(0, 0, w, h), Color(0.25, 0.75, 0.65, 0.65), false, 2.0)

	# CCTV Static / Signal Dropout tear bars (intensifies during glitches or when THE HOLLOW lurks!)
	var tear_chance := 0.72 if _glitch_timer > 0.05 else (0.38 if _hollow_on_cam else 0.06)
	if randf() < tear_chance:
		var bar_count := 8 if _glitch_timer > 0.05 else (4 if _hollow_on_cam else 1)
		for _b in bar_count:
			var by := randf_range(0.0, h - 18.0)
			var bh := randf_range(2.0, 16.0 if _glitch_timer > 0.05 else 6.0)
			var alpha := randf_range(0.14, 0.42 if _glitch_timer > 0.05 else 0.22)
			_feed_frame.draw_rect(Rect2(0, by, w, bh), Color(0.75, 0.92, 0.95, alpha))
		if _glitch_timer > 0.22:
			_feed_frame.draw_string(ThemeDB.fallback_font, Vector2(w * 0.5 - 92, h * 0.5), "[ SIGNAL INTERRUPTED ]", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.38, 0.38, 0.85))


func _is_lure_in_range(cam_id: String) -> bool:
	if _facility_map == null or cam_id == "LEFT_DOOR":
		return false
	for agent in _agents:
		if agent.data.detects_sound and _facility_map.are_adjacent(agent.current_room, cam_id):
			return true
	return false


func _draw_minimap() -> void:
	if _facility_map == null:
		return
	var sz := _map_canvas.size
	_map_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.03, 0.045, 0.055))

	for room_id: String in _facility_map.rooms.keys():
		var r := _facility_map.get_room(room_id)
		var p1 := Vector2(r.map_position.x * sz.x, r.map_position.y * sz.y)
		for nb_id: String in r.adjacent_rooms:
			var nb := _facility_map.get_room(nb_id)
			if nb:
				var p2 := Vector2(nb.map_position.x * sz.x, nb.map_position.y * sz.y)
				var is_vent_link: bool = (room_id.begins_with("VENT_") or nb_id.begins_with("VENT_") or room_id == "OVERHEAD_VENT" or nb_id == "OVERHEAD_VENT")
				var link_col := Color(0.85, 0.55, 0.22, 0.85) if is_vent_link else Color(0.22, 0.52, 0.48, 0.7)
				_map_canvas.draw_line(p1, p2, link_col, 2.5 if is_vent_link else 2.0)

	# Visual barrier indicator for Inter-Vent Gate between VENT_02 and VENT_01
	var r_v2 := _facility_map.get_room("VENT_02")
	var r_v1 := _facility_map.get_room("VENT_01")
	if r_v2 and r_v1:
		var mid := Vector2(r_v2.map_position.x * sz.x, (r_v2.map_position.y + r_v1.map_position.y) * 0.5 * sz.y)
		var gcol := Color(1.0, 0.22, 0.24) if _vent_gate_closed else Color(0.32, 0.88, 0.76)
		_map_canvas.draw_line(mid + Vector2(-28, 0), mid + Vector2(28, 0), gcol, 4.0 if _vent_gate_closed else 2.0)
		if _vent_gate_closed:
			_map_canvas.draw_string(ThemeDB.fallback_font, mid + Vector2(32, 4), "SEALED", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, gcol)

	# Highlight Audio Lure range (adjacent rooms around ENTITY-001) + CAM_06 Substation Fault beacon!
	for agent in _agents:
		if agent.data.detects_sound:
			var e1_room := _facility_map.get_room(agent.current_room)
			if e1_room:
				for nb_id: String in e1_room.adjacent_rooms:
					if nb_id == "LEFT_DOOR":
						continue
					var nb := _facility_map.get_room(nb_id)
					if nb:
						var npos := Vector2(nb.map_position.x * sz.x, nb.map_position.y * sz.y)
						_map_canvas.draw_arc(npos, 22.0, 0, TAU, 24, Color(1.0, 0.72, 0.22, 0.65), 2.0)
	if _substation_faulted:
		var r6 := _facility_map.get_room("CAM_06")
		if r6:
			var p6 := Vector2(r6.map_position.x * sz.x, r6.map_position.y * sz.y)
			_map_canvas.draw_arc(p6, 26.0, 0, TAU, 24, Color(1.0, 0.22, 0.22, 0.92), 3.0)
			_map_canvas.draw_string(ThemeDB.fallback_font, p6 + Vector2(-24, -18), "FAULT!", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.3, 0.3))

	var you_rect := Rect2(sz.x * 0.5 - 42, sz.y * 0.91 - 14, 84, 28)
	_map_canvas.draw_rect(you_rect, Color(0.14, 0.35, 0.42))
	_map_canvas.draw_rect(you_rect, Color(0.45, 0.95, 0.85), false, 2.0)
	_map_canvas.draw_string(ThemeDB.fallback_font, you_rect.position + Vector2(18, 19), "OFFICE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
