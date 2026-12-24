class_name GameController
extends Node
## Main 3D Night Shift orchestrator: spawns ENTITY-001/002/003, manages facility noise
## for sound detection, syncs 3D postures/ceiling ambushes, and runs the 12 AM - 6 AM loop.

const SECONDS_PER_HOUR := 38.0 # 3m 48s per shift: punchy, tense, well-paced for Night 1-5

var current_hour: int = 0
var hour_timer: float = 0.0
var is_shift_running: bool = true
var is_monitor_open: bool = false
var is_blackout: bool = false
var noise_level: float = 0.0

var _blackout_timer: float = 0.0
var _jumpscare_timer: float = 0.0
var _jumpscare_id: String = ""
var _jumpscare_name: String = ""

@onready var facility_map: FacilityMap = $FacilityMap
@onready var facility_3d: Facility3D = $Facility3D
@onready var office_cam: OfficeCamera3D = $OfficeCamera3D
@onready var power_system: PowerSystem = $PowerSystem
@onready var monitor_ui: SecurityMonitor = $UILayer/SecurityMonitor
@onready var crt_overlay: ColorRect = $UILayer/CRTOverlay

var _agents: Array[SpecimenAgent] = []
var _actors: Dictionary = {} # specimen_id -> EntityActor3D

var _power_pct: float = 100.0
var _usage_bars: int = 1
var _hud_canvas: Control
var _time_label: Label
var _night_label: Label
var _power_label: Label
var _usage_label: Label
var _noise_label: Label
var _monitor_toggle_btn: Button
var _quick_controls_bar: Control
var _btn_l_door: Button
var _btn_l_light: Button
var _btn_r_door: Button
var _btn_r_light: Button
var _btn_vent: Button
var _btn_gate: Button
var _btn_fullscreen: Button
var _vent_gate_closed: bool = false
var _substation_faulted: bool = false
var _substation_timer: float = 54.0
var _substation_faults_triggered: int = 0
var _threat_level: float = 0.0
var _lures_followed: int = 0
var _lures_ignored: int = 0
var _vent_blocks: int = 0
var _reboots_done: int = 0
var _pause_quality_btn: Button
var _overlay_panel: ColorRect
var _overlay_title: Label
var _overlay_subtitle: Label
var _retry_btn: Button
var _menu_btn: Button
var _pause_panel: ColorRect
var _comms_label: Label
var _comms_timer: float = 0.0
var _shift_elapsed: float = 0.0
var _radio_stage: int = 0
var _blocks_count: int = 0
var _noise_alerts: int = 0
var _was_high_noise: bool = false
var _overlay_badge: Label
var _overlay_stats: Label
var _overlay_tween: Tween
var _hud_redraw_timer: float = 0.0
var _is_web: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	_is_web = OS.has_feature("web")
	if _is_web and crt_overlay and ResourceLoader.exists("res://shaders/cctv_crt_web.gdshader"):
		# Replace screen-reading shader with zero-copy overlay on WebGL2 / Mobile!
		var web_mat := ShaderMaterial.new()
		web_mat.shader = load("res://shaders/cctv_crt_web.gdshader")
		crt_overlay.material = web_mat
	_build_hud_and_overlays()
	_spawn_specimens()
	_sync_entity_states()

	monitor_ui.setup(facility_map, facility_3d, _agents, crt_overlay)

	EventBus.power_changed.connect(_on_power_changed)
	EventBus.power_depleted.connect(_on_power_depleted)
	EventBus.jumpscare_triggered.connect(_on_jumpscare_triggered)
	EventBus.camera_switched.connect(func(_cam_id: String) -> void: _update_entity_visibility())
	EventBus.monitor_toggled.connect(func(_is_open: bool) -> void: _update_entity_visibility())
	EventBus.specimen_moved.connect(func(_id: String, _from: String, to_room: String, _silent: bool) -> void:
		_sync_entity_states()
		if to_room == "OVERHEAD_VENT":
			_show_comms("[SENSOR // CEILING]: Metallic scraping detected in the Overhead Vent! Press [V] to seal!", 5.0, UITheme.COL_AMBER)
		elif to_room == "VENT_02" or to_room == "VENT_01":
			_show_comms("[SENSOR // DUCTS]: Movement inside %s! Toggle Vent Gate [B] on CCTV to block & push back!" % to_room.replace("_", " "), 4.5, UITheme.COL_AMBER)
	)
	EventBus.specimen_blocked.connect(func(id: String, side: String) -> void:
		_blocks_count += 1
		if side == "vent_gate":
			_vent_blocks += 1
			_show_comms("[VENT GATE LOCKED]: ENTITY-003 blocked between ducts and forced back!", 3.6, UITheme.COL_CYAN)
		elif id == "entity_003":
			_vent_blocks += 1
			_show_comms("[VENT LOCKED]: ENTITY-003 repelled from Overhead Vent!", 3.2, UITheme.COL_CYAN)
	)
	EventBus.vent_gate_toggled.connect(func(gate_id: String, closed: bool) -> void:
		if gate_id == "v2_v1":
			_vent_gate_closed = closed
			_add_noise(0.18)
			if _btn_gate:
				UITheme.style_accent_button(_btn_gate, UITheme.COL_CRIMSON if closed else UITheme.COL_AMBER, Color(0.16, 0.04, 0.05) if closed else Color(0.08, 0.06, 0.02))
				_btn_gate.text = "[B] GATE SEALED" if closed else "[B] GATE OPEN"
	)
	EventBus.audio_lure_resolved.connect(func(cam_id: String, followed: bool) -> void:
		if followed:
			_lures_followed += 1
			_show_comms("[AUDIO LURE // %s]: ENTITY-001 followed the lure!" % cam_id.replace("_", " "), 3.2, UITheme.COL_CYAN)
		else:
			_lures_ignored += 1
			_show_comms("[AUDIO LURE // %s]: ENTITY-001 ignored the sound!" % cam_id.replace("_", " "), 3.2, UITheme.COL_AMBER)
			AudioManager.play_sfx("distorted_listen", -7.0, 0.10)
	)
	EventBus.substation_reset_triggered.connect(_on_substation_reset)
	EventBus.door_toggled.connect(func(side: String, closed: bool) -> void:
		_add_noise(0.22)
		_refresh_quick_button(side, closed)
	)
	EventBus.vent_toggled.connect(func(closed: bool) -> void:
		_add_noise(0.22)
		UITheme.style_accent_button(_btn_vent, UITheme.COL_CRIMSON if closed else UITheme.COL_CYAN, Color(0.16, 0.04, 0.05) if closed else Color(0.05, 0.09, 0.11))
		_btn_vent.text = "[V] VENT SEALED" if closed else "[V] VENT OPEN"
	)
	EventBus.light_toggled.connect(func(side: String, is_on: bool) -> void:
		var target := _btn_l_light if side == "left" else _btn_r_light
		UITheme.style_accent_button(target, UITheme.COL_AMBER if is_on else UITheme.COL_BORDER, Color(0.16, 0.12, 0.03) if is_on else Color(0.05, 0.08, 0.10))
	)
	EventBus.cctv_flash_triggered.connect(func(_cam: String) -> void: _add_noise(0.18))

	_on_power_changed(power_system.current_power, power_system.get_usage_bars())
	_update_time_display()
	_update_noise_display()
	AudioManager.start_ambient()


func _process(delta: float) -> void:
	if get_tree().paused:
		return

	if _comms_timer > 0.0:
		_comms_timer -= delta
		if _comms_timer <= 0.0 and _comms_label:
			_comms_label.visible = false

	_update_radio_intro(delta)

	if _jumpscare_timer > 0.0:
		_jumpscare_timer -= delta
		_update_jumpscare_3d()
		if _jumpscare_timer <= 0.0:
			_show_game_over()
		return

	if not is_shift_running:
		return

	if noise_level > 0.0:
		noise_level = maxf(0.0, noise_level - delta * 0.14)
		EventBus.noise_level_changed.emit(noise_level)
		_update_noise_display()

	if _hud_canvas:
		if _is_web:
			_hud_redraw_timer -= delta
			if _hud_redraw_timer <= 0.0:
				_hud_redraw_timer = 0.065
				_hud_canvas.queue_redraw()
		else:
			_hud_canvas.queue_redraw()
	_sync_entity_behavior_states()
	_update_threat_audio_and_substation(delta)

	if is_blackout:
		_blackout_timer -= delta
		if facility_3d.blackout_light:
			facility_3d.blackout_light.light_energy = 1.6 if int(Time.get_ticks_msec() / 160) % 2 == 0 else 0.15
		if _blackout_timer <= 0.0:
			EventBus.jumpscare_triggered.emit("entity_001", "ENTITY-001: THE DISTORTED")
		return

	hour_timer += delta
	if hour_timer >= SECONDS_PER_HOUR:
		hour_timer -= SECONDS_PER_HOUR
		current_hour += 1
		_update_time_display()
		if current_hour == 2:
			_show_comms("[SYSTEM // 02:00 AM]: Specimen activity increasing. Conserve backup power.", 4.2, UITheme.COL_AMBER)
		elif current_hour == 4:
			_show_comms("[SYSTEM // 04:00 AM]: Final stretch — containment pressure CRITICAL!", 4.5, UITheme.COL_CRIMSON)
		elif current_hour >= 6:
			_complete_night()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	# Use physical_keycode so hotkeys work identically on Thai & English keyboard layouts!
	var key := ke.physical_keycode if ke.physical_keycode != KEY_NONE else ke.keycode
	if key == KEY_F11:
		_on_toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if key == KEY_ESCAPE:
		if is_shift_running and _jumpscare_timer <= 0.0:
			_toggle_pause()
			get_viewport().set_input_as_handled()
		return
	if get_tree().paused or not is_shift_running or is_blackout:
		return
	if key == KEY_SPACE:
		_toggle_monitor()
		get_viewport().set_input_as_handled()
	elif key == KEY_B:
		EventBus.vent_gate_toggled.emit("v2_v1", not _vent_gate_closed)
		get_viewport().set_input_as_handled()
	elif key == KEY_R and _substation_faulted and is_monitor_open and monitor_ui.selected_cam == "CAM_06":
		EventBus.substation_reset_triggered.emit()
		get_viewport().set_input_as_handled()


func _on_toggle_fullscreen() -> void:
	var is_full := UITheme.toggle_fullscreen()
	if _btn_fullscreen:
		_btn_fullscreen.text = "EXIT FULL [F11]" if is_full else "FULLSCREEN [F11]"


func _toggle_pause() -> void:
	var next_paused := not get_tree().paused
	get_tree().paused = next_paused
	_pause_panel.visible = next_paused


func _show_comms(msg: String, duration: float, col: Color = Color(0.68, 0.94, 0.88)) -> void:
	if _comms_label == null:
		return
	_comms_label.text = msg
	_comms_label.add_theme_color_override("font_color", col)
	_comms_label.visible = true
	_comms_timer = duration


func _update_radio_intro(delta: float) -> void:
	if SaveManager.is_custom_night:
		return
	_shift_elapsed += delta
	var n := SaveManager.selected_night
	if n == 1:
		if _radio_stage == 0 and _shift_elapsed >= 0.8:
			_radio_stage = 1
			_show_comms("[COMMS // SUPERVISOR]: Shift started. Keep NOISE low—001 tracks loud slams. Audio Lure distracts it.", 5.8)
		elif _radio_stage == 1 and _shift_elapsed >= 7.2:
			_radio_stage = 2
			_show_comms("[COMMS // SUPERVISOR]: Use CCTV UV Flash to expose 002 THE HOLLOW in dark rooms.", 5.5)
	elif n == 2 and _radio_stage == 0 and _shift_elapsed >= 0.8:
		_radio_stage = 1
		_show_comms("[COMMS // ALERT]: ENTITY-003 THE MUTANT is awake in the ducts! Watch CAM 05 & seal [V] when overhead.", 6.0, UITheme.COL_AMBER)
	elif n == 5 and _radio_stage == 0 and _shift_elapsed >= 0.8:
		_radio_stage = 1
		_show_comms("[COMMS // LOCKDOWN]: FINAL NIGHT. Hold all three specimens until 06:00 AM for dawn extraction.", 6.2, UITheme.COL_CRIMSON)


func _toggle_monitor() -> void:
	if is_blackout or not is_shift_running:
		return
	is_monitor_open = not is_monitor_open
	EventBus.monitor_toggled.emit(is_monitor_open)
	_monitor_toggle_btn.text = "[SPACE]  CLOSE CCTV TERMINAL" if is_monitor_open else "[SPACE]  OPEN CCTV TERMINAL"
	_quick_controls_bar.visible = not is_monitor_open


func _add_noise(amount: float) -> void:
	if not is_shift_running or is_blackout:
		return
	noise_level = clampf(noise_level + amount, 0.0, 1.0)
	if noise_level >= 0.65 and not _was_high_noise:
		_noise_alerts += 1
		_was_high_noise = true
	elif noise_level < 0.45:
		_was_high_noise = false
	EventBus.noise_level_changed.emit(noise_level)
	_update_noise_display()


func _spawn_specimens() -> void:
	var night := SaveManager.selected_night
	var custom := SaveManager.is_custom_night

	# Progressive battery drain scale (Night 1 gentle -> Night 5 tight)
	var drain_scales := [0.95, 1.00, 1.06, 1.12, 1.18]
	power_system.night_drain_scale = 1.10 if custom else drain_scales[clampi(night - 1, 0, 4)]

	# Fair door-reaction grace bonus on early nights, tighter on Night 4-5
	var patience_deltas := [1.2, 0.6, 0.0, -0.3, -0.5]
	var p_delta: float = 0.0 if custom else float(patience_deltas[clampi(night - 1, 0, 4)])

	# Compute the farthest room(s) from the player's office via BFS so every entity spawns there!
	var farthest := facility_map.get_farthest_rooms()
	var spawn_room: String = farthest[0] if not farthest.is_empty() else "CAM_07"

	# ENTITY-001: THE DISTORTED — slow patrol, fast chase via Sound Detection (West Door)
	var e001 := SpecimenData.new()
	e001.specimen_id = "entity_001"
	e001.codename = "ENTITY-001: THE DISTORTED"
	e001.start_room = spawn_room
	e001.preferred_entry = "left"
	e001.route_rooms = PackedStringArray(["CAM_07", "CAM_08", "CAM_02", "CAM_04", "LEFT_DOOR"])
	e001.base_ai_by_night = [4, 7, 10, 13, 16]
	e001.move_interval = 5.4
	e001.chase_move_interval = 1.90
	e001.door_patience = maxf(3.2, 4.2 + p_delta)
	e001.eye_color = Color(0.55, 0.85, 1.0)
	e001.detects_sound = true

	# ENTITY-002: THE HOLLOW — silent movement, camouflages in dark rooms (East Door)
	var e002 := SpecimenData.new()
	e002.specimen_id = "entity_002"
	e002.codename = "ENTITY-002: THE HOLLOW"
	e002.start_room = spawn_room
	e002.preferred_entry = "right"
	e002.route_rooms = PackedStringArray(["CAM_07", "CAM_09", "CAM_01", "CAM_03", "CAM_05", "RIGHT_DOOR"])
	e002.base_ai_by_night = [2, 5, 9, 12, 15]
	e002.move_interval = 4.4
	e002.door_patience = maxf(3.2, 4.4 + p_delta)
	e002.eye_color = Color(0.62, 0.90, 1.0)
	e002.silent_camo = true

	# ENTITY-003: THE MUTANT — fast multi-armed climber, crawls through VENT_02 -> VENT_01 -> OVERHEAD_VENT
	var e003 := SpecimenData.new()
	e003.specimen_id = "entity_003"
	e003.codename = "ENTITY-003: THE MUTANT"
	e003.start_room = spawn_room
	e003.preferred_entry = "vent"
	e003.route_rooms = PackedStringArray(["CAM_07", "CAM_09", "CAM_10", "VENT_02", "VENT_01", "OVERHEAD_VENT"])
	e003.base_ai_by_night = [0, 4, 8, 12, 15]
	e003.move_interval = 3.9
	e003.door_patience = maxf(3.4, 4.6 + p_delta)
	e003.eye_color = Color(0.45, 0.82, 1.0)
	e003.ambushes_from_above = true

	for profile in [e001, e002, e003]:
		var agent := SpecimenAgent.new()
		agent.name = "Agent_%s" % profile.specimen_id
		add_child(agent)
		var override_ai := int(SaveManager.custom_ai_levels.get(profile.specimen_id, 5)) if custom else -1
		agent.setup(profile, night, override_ai)
		_agents.append(agent)

		var actor := EntityActor3D.new()
		actor.name = "Entity3D_%s" % profile.specimen_id
		actor.setup(profile.specimen_id, profile.eye_color)
		facility_3d.add_child(actor)
		_actors[profile.specimen_id] = actor


func _sync_entity_states() -> void:
	var room_counts: Dictionary = {}
	var hollow_room := ""
	for agent in _agents:
		var r := agent.current_room
		var slot := int(room_counts.get(r, 0))
		room_counts[r] = slot + 1
		if agent.data.silent_camo:
			hollow_room = r
		var actor: EntityActor3D = _actors.get(agent.data.specimen_id, null)
		if actor and actor.anim_state != "jumpscare":
			actor.global_transform = facility_3d.get_entity_transform(r, slot)

	facility_3d.set_hollow_room(hollow_room)
	facility_3d.threat_alert_active = (
		_power_pct < 25.0
		or room_counts.has("LEFT_DOOR")
		or room_counts.has("RIGHT_DOOR")
		or room_counts.has("OVERHEAD_VENT")
	)
	_sync_entity_behavior_states()
	_update_entity_visibility()


func _update_entity_visibility() -> void:
	# Only render & CPU-skin entities that are actually visible in the active view!
	for agent in _agents:
		var id := agent.data.specimen_id
		var actor: EntityActor3D = _actors.get(id, null)
		if actor == null:
			continue
		var vis := false
		if _jumpscare_timer > 0.0:
			vis = (id == _jumpscare_id)
		elif is_monitor_open and monitor_ui:
			vis = (agent.current_room == monitor_ui.selected_cam)
		else:
			vis = (agent.current_room in ["LEFT_DOOR", "RIGHT_DOOR", "OVERHEAD_VENT"]) or (is_blackout and id == "entity_001")
		actor.visible = vis
		actor.process_mode = Node.PROCESS_MODE_INHERIT if vis else Node.PROCESS_MODE_DISABLED


func _sync_entity_behavior_states() -> void:
	for agent in _agents:
		var actor: EntityActor3D = _actors.get(agent.data.specimen_id, null)
		if actor == null or actor.anim_state == "jumpscare":
			continue
		if agent.data.detects_sound:
			# ENTITY-001: THE DISTORTED
			if agent.current_room == "LEFT_DOOR":
				actor.set_behavior_state("loom")
			elif agent.state == SpecimenAgent.State.CHASE:
				actor.set_behavior_state("chase")
			elif noise_level >= 0.30:
				actor.set_behavior_state("listen")
			elif agent.current_room != "CAM_01":
				actor.set_behavior_state("walk")
			else:
				actor.set_behavior_state("patrol")
		elif agent.data.silent_camo:
			# ENTITY-002: THE HOLLOW
			var exposed := (agent.current_room == "RIGHT_DOOR" and facility_3d.right_light_on)
			if agent.current_room == "RIGHT_DOOR":
				actor.set_behavior_state("glitch" if exposed else "peek", exposed)
			elif agent.current_room in ["CAM_03", "CAM_05"]:
				actor.set_behavior_state("drift", false)
			elif is_blackout:
				actor.set_behavior_state("glitch", false)
			else:
				actor.set_behavior_state("stealth", exposed)
		elif agent.data.specimen_id == "entity_003":
			# ENTITY-003: THE MUTANT
			if agent.current_room == "OVERHEAD_VENT":
				actor.set_behavior_state("peep")
			elif agent.current_room in ["VENT_01", "VENT_02"]:
				actor.set_behavior_state("ceiling")
			elif agent.current_room in ["CAM_05", "CAM_10"]:
				actor.set_behavior_state("ambush")
			elif agent.state == SpecimenAgent.State.CHASE:
				actor.set_behavior_state("ceiling")
			else:
				actor.set_behavior_state("patrol")
		else:
			actor.set_behavior_state("patrol")


func _update_threat_audio_and_substation(delta: float) -> void:
	# 1. Compute live tension/threat level for heartbeat audio + pulsing border vignette
	var target_threat := 0.0
	if _power_pct < 25.0:
		target_threat = maxf(target_threat, lerpf(0.35, 0.85, (25.0 - _power_pct) / 25.0))
	if _substation_faulted:
		target_threat = maxf(target_threat, 0.45)
	for agent in _agents:
		if agent.current_room in ["LEFT_DOOR", "RIGHT_DOOR", "OVERHEAD_VENT"]:
			target_threat = 1.0
			break
		elif agent.current_room == "VENT_01":
			target_threat = maxf(target_threat, 0.65)
		elif agent.current_room in ["CAM_04", "CAM_05", "VENT_02"]:
			target_threat = maxf(target_threat, 0.36)
	_threat_level = lerpf(_threat_level, target_threat, minf(1.0, delta * 3.5))
	AudioManager.set_threat_level(_threat_level)

	# 2. CAM 06 Power Substation Surge Event (Night 2+ or Custom Night, max 2 surges/shift)
	if not is_blackout and not _substation_faulted and _substation_faults_triggered < 2:
		if SaveManager.is_custom_night or SaveManager.selected_night >= 2:
			_substation_timer -= delta
			if _substation_timer <= 0.0:
				_substation_faulted = true
				_substation_faults_triggered += 1
				_substation_timer = randf_range(58.0, 74.0)
				EventBus.substation_fault_changed.emit(true)
				EventBus.substation_siphon_changed.emit(true)
				AudioManager.play_sfx("hollow_static", -6.0, 0.08)
				_show_comms("[ALERT // CAM 06]: Substation power surge! Open CAM 06 and press [R] REBOOT to stop drain!", 6.2, UITheme.COL_CRIMSON)


func _on_substation_reset() -> void:
	if not _substation_faulted:
		return
	_substation_faulted = false
	_reboots_done += 1
	power_system.current_power = minf(power_system.max_power, power_system.current_power + 4.0)
	EventBus.substation_fault_changed.emit(false)
	EventBus.substation_siphon_changed.emit(false)
	_show_comms("[CAM 06 ONLINE]: Substation stabilized! +4% emergency reserve restored.", 4.0, UITheme.COL_CYAN)


func _update_time_display() -> void:
	var display := "12:00 AM" if current_hour == 0 else "%d:00 AM" % current_hour
	_time_label.text = display
	EventBus.hour_changed.emit(current_hour, display)


func _update_noise_display() -> void:
	var pct := int(round(noise_level * 100.0))
	if noise_level >= 0.65:
		_noise_label.text = "NOISE: %d%% [ALERT: 001 HUNTING!]" % pct
		_noise_label.add_theme_color_override("font_color", Color(1.0, 0.30, 0.30))
	elif noise_level >= 0.30:
		_noise_label.text = "NOISE: %d%% [ELEVATED]" % pct
		_noise_label.add_theme_color_override("font_color", Color(1.0, 0.80, 0.28))
	else:
		_noise_label.text = "NOISE: %d%% [QUIET]" % pct
		_noise_label.add_theme_color_override("font_color", Color(0.55, 0.90, 0.78))


func _on_power_changed(percent: float, usage_bars: int) -> void:
	_power_pct = percent
	_usage_bars = usage_bars
	_power_label.text = "BATT // %d%%" % int(ceil(percent))
	_usage_label.text = "DRAW // %d AMP" % usage_bars
	if usage_bars >= 4:
		_usage_label.add_theme_color_override("font_color", UITheme.COL_CRIMSON)
	elif usage_bars == 3:
		_usage_label.add_theme_color_override("font_color", UITheme.COL_AMBER)
	else:
		_usage_label.add_theme_color_override("font_color", UITheme.COL_CYAN)


func _on_power_depleted() -> void:
	is_blackout = true
	is_monitor_open = false
	_vent_gate_closed = false
	_substation_faulted = false
	EventBus.substation_fault_changed.emit(false)
	EventBus.substation_siphon_changed.emit(false)
	AudioManager.set_threat_level(0.75)
	_monitor_toggle_btn.visible = false
	_quick_controls_bar.visible = false
	_power_label.text = "POWER: 0% [OFFLINE]"
	_usage_label.text = "USAGE: OFFLINE"
	_blackout_timer = randf_range(4.5, 7.5)

	var actor: EntityActor3D = _actors.get("entity_001", null)
	if actor:
		actor.global_transform = facility_3d.get_entity_transform("LEFT_DOOR", 0)
	_update_entity_visibility()


func _on_jumpscare_triggered(specimen_id: String, specimen_name: String) -> void:
	is_shift_running = false
	is_monitor_open = false
	monitor_ui.visible = false
	_monitor_toggle_btn.visible = false
	_quick_controls_bar.visible = false
	_jumpscare_id = specimen_id
	_jumpscare_name = specimen_name
	_jumpscare_timer = 0.95

	office_cam.is_jumpscaring = true
	office_cam.yaw_deg = 0.0
	office_cam.pitch_deg = 8.0

	var actor: EntityActor3D = _actors.get(_jumpscare_id, null)
	if actor:
		actor.set_behavior_state("jumpscare", true)
	if facility_3d:
		facility_3d.set_monitor_view(false, "", false)
	_update_entity_visibility()
	_update_jumpscare_3d()


func _update_jumpscare_3d() -> void:
	var actor: EntityActor3D = _actors.get(_jumpscare_id, null)
	if actor:
		var prog := clampf(1.0 - (_jumpscare_timer / 0.95), 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - prog, 3.0)
		var dist := lerpf(2.25, 1.28, eased)
		var j_pos: Vector3 = office_cam.global_position - office_cam.global_transform.basis.z * dist
		# ENTITY-003 drops down from the ceiling during overhead jumpscare!
		j_pos.y = lerpf(1.55, 0.05, eased) if _jumpscare_id == "entity_003" else 0.05
		actor.global_transform = Transform3D(Basis.looking_at(j_pos - office_cam.global_position, Vector3.UP), j_pos)

	if facility_3d.blackout_light:
		facility_3d.blackout_light.light_energy = 7.5 if (int(Time.get_ticks_msec() / 55) % 2 == 0) else 0.8


func _calculate_shift_grade(pwr: float, alerts: int, is_apex: bool) -> String:
	if is_apex:
		return "S+"
	var score := pwr + float(_blocks_count) * 4.0 - float(alerts) * 10.0
	if score >= 45.0:
		return "S"
	elif score >= 28.0:
		return "A"
	elif score >= 14.0:
		return "B"
	return "C"


func _reveal_overlay() -> void:
	_overlay_panel.visible = true
	_overlay_panel.modulate.a = 0.0
	if _overlay_tween and _overlay_tween.is_valid():
		_overlay_tween.kill()
	_overlay_tween = create_tween()
	_overlay_tween.tween_property(_overlay_panel, "modulate:a", 1.0, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _complete_night() -> void:
	is_shift_running = false
	is_monitor_open = false
	monitor_ui.visible = false
	_monitor_toggle_btn.visible = false
	_quick_controls_bar.visible = false

	var night := SaveManager.selected_night
	var custom := SaveManager.is_custom_night
	var c1 := int(SaveManager.custom_ai_levels.get("entity_001", 0))
	var c2 := int(SaveManager.custom_ai_levels.get("entity_002", 0))
	var c3 := int(SaveManager.custom_ai_levels.get("entity_003", 0))
	var is_apex := custom and c1 >= 20 and c2 >= 20 and c3 >= 20
	var pwr := power_system.current_power
	var grade := _calculate_shift_grade(pwr, _noise_alerts, is_apex)

	if not custom:
		SaveManager.unlock_next_night(night)
		SaveManager.record_grade("night_%d" % night, grade)
	elif is_apex:
		SaveManager.record_grade("apex_20", grade)
	EventBus.night_completed.emit(night)

	if is_apex:
		_overlay_badge.text = "★  SECRET ENDING // APEX WARDEN (20 / 20 / 20)  ★"
		_overlay_badge.add_theme_color_override("font_color", UITheme.COL_AMBER)
		_overlay_title.text = "06:00 AM — PROTOCOL MASTERED"
		_overlay_title.add_theme_color_override("font_color", UITheme.COL_AMBER)
		_overlay_subtitle.text = "Impossible odds defied. All three Sector-07 specimens neutralized at maximum aggression.\nYou are the definitive Night Shift Warden."
		_retry_btn.text = "PLAY AGAIN"
	elif custom:
		_overlay_badge.text = "CUSTOM SIMULATION // AI %02d - %02d - %02d" % [c1, c2, c3]
		_overlay_badge.add_theme_color_override("font_color", UITheme.COL_CYAN)
		_overlay_title.text = "06:00 AM — SIMULATION CLEARED"
		_overlay_title.add_theme_color_override("font_color", Color(0.45, 1.0, 0.78))
		_overlay_subtitle.text = "Containment simulation survived until dawn.\nTry pushing all three AI levels to 20/20/20 for the secret APEX WARDEN ending!"
		_retry_btn.text = "RUN AGAIN"
	elif night >= SaveManager.MAX_NIGHTS:
		_overlay_badge.text = "★  TRUE ENDING // SECTOR-07 SECURED  ★"
		_overlay_badge.add_theme_color_override("font_color", UITheme.COL_AMBER)
		_overlay_title.text = "06:00 AM — CONTAINMENT RESTORED"
		_overlay_title.add_theme_color_override("font_color", Color(0.45, 1.0, 0.78))
		_overlay_subtitle.text = "Dawn power rerouted. All three experimental entities locked back into cryo-stasis.\nYour five-night survival record has been archived. Custom Night (AI Sandbox) unlocked!"
		_retry_btn.text = "REPLAY NIGHT 5"
	else:
		_overlay_badge.text = "SHIFT %02d CLEARED  //  NIGHT %02d UNLOCKED" % [night, night + 1]
		_overlay_badge.add_theme_color_override("font_color", UITheme.COL_CYAN)
		_overlay_title.text = "06:00 AM — SHIFT COMPLETE"
		_overlay_title.add_theme_color_override("font_color", Color(0.42, 1.0, 0.74))
		_overlay_subtitle.text = "Backup generators held through the blackout threat. Prepare for increased specimen activity tomorrow night."
		_retry_btn.text = "NEXT NIGHT (%d)" % (night + 1)

	_overlay_stats.text = "GRADE: %s  |  BATT: %.0f%%  |  BLK: %d (VENT %d)  |  LURE: %d/%d  |  REBOOT: %d" % [grade, pwr, _blocks_count, _vent_blocks, _lures_followed, _lures_followed + _lures_ignored, _reboots_done]
	_overlay_stats.add_theme_color_override("font_color", UITheme.COL_AMBER if grade in ["S", "S+"] else Color(0.75, 0.92, 0.90))
	_reveal_overlay()


func _show_game_over() -> void:
	var tip := ""
	if _jumpscare_id == "entity_001":
		tip = "COUNTERMEASURE: Keep NOISE below 65%. Use Audio Lure in CAM 01/02 to pull 001 back calmly, and seal West Door [Q] if it rushes."
	elif _jumpscare_id == "entity_002":
		tip = "COUNTERMEASURE: 002 hides silently in dark CCTV rooms and dims room lights. Trigger CCTV UV Flash or check Right Light [G] before sealing [E]."
	else:
		tip = "COUNTERMEASURE: 003 climbs through ducts to ambush from above. Watch CAM 05 or look UP at the ceiling grate and press [V] to seal the Vent!"

	_overlay_badge.text = "INCIDENT REPORT // %s // %s" % [_time_label.text, "CUSTOM" if SaveManager.is_custom_night else "NIGHT %02d" % SaveManager.selected_night]
	_overlay_badge.add_theme_color_override("font_color", UITheme.COL_CRIMSON)
	_overlay_title.text = "CONTAINMENT BREACH"
	_overlay_title.add_theme_color_override("font_color", Color(1.0, 0.30, 0.30))
	_overlay_subtitle.text = "Terminated by %s.\n\n%s" % [_jumpscare_name, tip]
	_overlay_stats.text = "TIME: %s  |  BATT: %.0f%%  |  BLK: %d (VENT %d)  |  LURE: %d/%d  |  REBOOT: %d" % [_time_label.text, power_system.current_power, _blocks_count, _vent_blocks, _lures_followed, _lures_followed + _lures_ignored, _reboots_done]
	_overlay_stats.add_theme_color_override("font_color", Color(0.92, 0.62, 0.62))
	_retry_btn.text = "RETRY NIGHT"
	_reveal_overlay()


func _on_retry_or_next() -> void:
	if _overlay_title.text.begins_with("06:00 AM") and not SaveManager.is_custom_night and SaveManager.selected_night < SaveManager.MAX_NIGHTS:
		SaveManager.selected_night += 1
	get_tree().reload_current_scene()


func _refresh_quick_button(side: String, closed: bool) -> void:
	var btn := _btn_l_door if side == "left" else _btn_r_door
	var prefix := "L" if side == "left" else "R"
	var key := "Q" if side == "left" else "E"
	UITheme.style_accent_button(btn, UITheme.COL_CRIMSON if closed else UITheme.COL_CYAN, Color(0.18, 0.04, 0.05) if closed else Color(0.05, 0.09, 0.11))
	btn.text = "[%s] %s-SEALED" % [key, prefix] if closed else "[%s] %s-DOOR" % [key, prefix]


func _build_hud_and_overlays() -> void:
	var ui_layer := $UILayer
	var custom_theme := UITheme.build_theme()

	_hud_canvas = Control.new()
	_hud_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_canvas.draw.connect(_draw_hud_graphics)
	ui_layer.add_child(_hud_canvas)

	_time_label = Label.new()
	_time_label.position = Vector2(1058, 18)
	_time_label.size = Vector2(196, 36)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_time_label.add_theme_font_size_override("font_size", 28)
	_time_label.add_theme_color_override("font_color", UITheme.COL_CYAN)
	ui_layer.add_child(_time_label)

	_night_label = Label.new()
	_night_label.position = Vector2(1058, 54)
	_night_label.size = Vector2(196, 22)
	_night_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_night_label.text = "CUSTOM SHIFT" if SaveManager.is_custom_night else "NIGHT 0%d // SEC-07" % SaveManager.selected_night
	_night_label.add_theme_font_size_override("font_size", 13)
	_night_label.add_theme_color_override("font_color", Color(0.70, 0.85, 0.85))
	ui_layer.add_child(_night_label)

	_noise_label = Label.new()
	_noise_label.position = Vector2(28, 18)
	_noise_label.add_theme_font_size_override("font_size", 13)
	ui_layer.add_child(_noise_label)

	_power_label = Label.new()
	_power_label.position = Vector2(28, 636)
	_power_label.add_theme_font_size_override("font_size", 16)
	ui_layer.add_child(_power_label)

	_usage_label = Label.new()
	_usage_label.position = Vector2(28, 686)
	_usage_label.add_theme_font_size_override("font_size", 13)
	ui_layer.add_child(_usage_label)

	_btn_fullscreen = Button.new()
	_btn_fullscreen.theme = custom_theme
	_btn_fullscreen.position = Vector2(890, 18)
	_btn_fullscreen.size = Vector2(156, 36)
	_btn_fullscreen.text = "EXIT FULL [F11]" if UITheme.is_fullscreen() else "FULLSCREEN [F11]"
	_btn_fullscreen.add_theme_font_size_override("font_size", 12)
	UITheme.style_accent_button(_btn_fullscreen, UITheme.COL_BORDER, Color(0.04, 0.08, 0.10, 0.90))
	_btn_fullscreen.pressed.connect(_on_toggle_fullscreen)
	ui_layer.add_child(_btn_fullscreen)

	_monitor_toggle_btn = Button.new()
	_monitor_toggle_btn.theme = custom_theme
	_monitor_toggle_btn.position = Vector2(390, 650)
	_monitor_toggle_btn.size = Vector2(500, 54)
	_monitor_toggle_btn.text = "[SPACE]  OPEN CCTV TERMINAL"
	UITheme.style_accent_button(_monitor_toggle_btn, UITheme.COL_CYAN)
	_monitor_toggle_btn.pressed.connect(_toggle_monitor)
	ui_layer.add_child(_monitor_toggle_btn)

	_quick_controls_bar = Control.new()
	_quick_controls_bar.theme = custom_theme
	_quick_controls_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quick_controls_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(_quick_controls_bar)

	_btn_l_door = Button.new()
	_btn_l_door.text = "[Q] L-DOOR"
	_btn_l_door.position = Vector2(18, 286)
	_btn_l_door.size = Vector2(132, 52)
	UITheme.style_accent_button(_btn_l_door, UITheme.COL_CYAN)
	_btn_l_door.pressed.connect(func() -> void: office_cam.toggle_door("left"))
	_quick_controls_bar.add_child(_btn_l_door)

	_btn_l_light = Button.new()
	_btn_l_light.text = "[F] L-UV"
	_btn_l_light.position = Vector2(18, 348)
	_btn_l_light.size = Vector2(132, 50)
	UITheme.style_accent_button(_btn_l_light, UITheme.COL_BORDER)
	_btn_l_light.pressed.connect(func() -> void: office_cam.toggle_light("left"))
	_quick_controls_bar.add_child(_btn_l_light)

	_btn_r_door = Button.new()
	_btn_r_door.text = "[E] R-DOOR"
	_btn_r_door.position = Vector2(1130, 286)
	_btn_r_door.size = Vector2(132, 52)
	UITheme.style_accent_button(_btn_r_door, UITheme.COL_CYAN)
	_btn_r_door.pressed.connect(func() -> void: office_cam.toggle_door("right"))
	_quick_controls_bar.add_child(_btn_r_door)

	_btn_r_light = Button.new()
	_btn_r_light.text = "[G] R-UV"
	_btn_r_light.position = Vector2(1130, 348)
	_btn_r_light.size = Vector2(132, 50)
	UITheme.style_accent_button(_btn_r_light, UITheme.COL_BORDER)
	_btn_r_light.pressed.connect(func() -> void: office_cam.toggle_light("right"))
	_quick_controls_bar.add_child(_btn_r_light)

	_btn_vent = Button.new()
	_btn_vent.text = "[V] VENT OPEN"
	_btn_vent.position = Vector2(442, 18)
	_btn_vent.size = Vector2(194, 42)
	UITheme.style_accent_button(_btn_vent, UITheme.COL_CYAN)
	_btn_vent.pressed.connect(func() -> void: office_cam.toggle_vent())
	_quick_controls_bar.add_child(_btn_vent)

	_btn_gate = Button.new()
	_btn_gate.text = "[B] GATE OPEN"
	_btn_gate.position = Vector2(646, 18)
	_btn_gate.size = Vector2(194, 42)
	UITheme.style_accent_button(_btn_gate, UITheme.COL_AMBER, Color(0.08, 0.06, 0.02))
	_btn_gate.pressed.connect(func() -> void: EventBus.vent_gate_toggled.emit("v2_v1", not _vent_gate_closed))
	_quick_controls_bar.add_child(_btn_gate)

	_overlay_panel = ColorRect.new()
	_overlay_panel.theme = custom_theme
	_overlay_panel.visible = false
	_overlay_panel.color = Color(0.015, 0.022, 0.030, 0.95)
	_overlay_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(_overlay_panel)

	var vbox := VBoxContainer.new()
	vbox.position = Vector2(240, 175)
	vbox.size = Vector2(800, 380)
	vbox.add_theme_constant_override("separation", 18)
	_overlay_panel.add_child(vbox)

	_overlay_badge = Label.new()
	_overlay_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_badge.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_overlay_badge)

	_overlay_title = Label.new()
	_overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_title.add_theme_font_size_override("font_size", 38)
	vbox.add_child(_overlay_title)

	_overlay_subtitle = Label.new()
	_overlay_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay_subtitle.add_theme_font_size_override("font_size", 16)
	vbox.add_child(_overlay_subtitle)

	_overlay_stats = Label.new()
	_overlay_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_stats.add_theme_font_size_override("font_size", 15)
	vbox.add_child(_overlay_stats)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 20)
	vbox.add_child(hbox)

	_retry_btn = Button.new()
	_retry_btn.custom_minimum_size = Vector2(180, 48)
	_retry_btn.pressed.connect(_on_retry_or_next)
	hbox.add_child(_retry_btn)

	_menu_btn = Button.new()
	_menu_btn.text = "MAIN MENU"
	_menu_btn.custom_minimum_size = Vector2(180, 48)
	_menu_btn.pressed.connect(func() -> void:
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	hbox.add_child(_menu_btn)

	# Radio / Sensor Comms Subtitle Banner
	_comms_label = Label.new()
	_comms_label.visible = false
	_comms_label.position = Vector2(210, 610)
	_comms_label.size = Vector2(860, 36)
	_comms_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_comms_label.add_theme_font_size_override("font_size", 14)
	ui_layer.add_child(_comms_label)

	# ESC Pause Overlay
	_pause_panel = ColorRect.new()
	_pause_panel.theme = custom_theme
	_pause_panel.visible = false
	_pause_panel.color = Color(0.015, 0.022, 0.032, 0.88)
	_pause_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(_pause_panel)

	var p_box := Panel.new()
	p_box.position = Vector2(430, 155)
	p_box.size = Vector2(420, 410)
	_pause_panel.add_child(p_box)

	var p_title := Label.new()
	p_title.text = "SHIFT PAUSED  //  [ESC]"
	p_title.position = Vector2(0, 22)
	p_title.size = Vector2(420, 34)
	p_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_title.add_theme_font_size_override("font_size", 22)
	p_title.add_theme_color_override("font_color", UITheme.COL_CYAN)
	p_box.add_child(p_title)

	var p_resume := Button.new()
	p_resume.text = "RESUME SHIFT"
	p_resume.position = Vector2(50, 72)
	p_resume.size = Vector2(320, 44)
	UITheme.style_accent_button(p_resume, UITheme.COL_CYAN)
	p_resume.pressed.connect(_toggle_pause)
	p_box.add_child(p_resume)

	var p_restart := Button.new()
	p_restart.text = "RESTART NIGHT"
	p_restart.position = Vector2(50, 126)
	p_restart.size = Vector2(320, 42)
	p_restart.pressed.connect(func() -> void:
		get_tree().paused = false
		get_tree().reload_current_scene()
	)
	p_box.add_child(p_restart)

	var p_vol_lbl := Label.new()
	p_vol_lbl.text = "MASTER VOLUME: %d%%" % int(round(SaveManager.master_volume * 100.0))
	p_vol_lbl.position = Vector2(50, 184)
	p_vol_lbl.add_theme_font_size_override("font_size", 12)
	p_box.add_child(p_vol_lbl)

	var p_vol := HSlider.new()
	p_vol.min_value = 0.0
	p_vol.max_value = 1.0
	p_vol.step = 0.05
	p_vol.value = SaveManager.master_volume
	p_vol.position = Vector2(50, 206)
	p_vol.size = Vector2(320, 24)
	p_vol.value_changed.connect(func(v: float) -> void:
		p_vol_lbl.text = "MASTER VOLUME: %d%%" % int(round(v * 100.0))
		SaveManager.update_settings(v, SaveManager.sfx_volume, SaveManager.ambient_volume, SaveManager.look_sensitivity, SaveManager.graphics_quality)
	)
	p_box.add_child(p_vol)

	_pause_quality_btn = Button.new()
	_pause_quality_btn.text = "QUALITY: %s (CLICK TO CYCLE)" % SaveManager.graphics_quality.to_upper()
	_pause_quality_btn.position = Vector2(50, 244)
	_pause_quality_btn.size = Vector2(320, 42)
	UITheme.style_accent_button(_pause_quality_btn, UITheme.COL_AMBER, Color(0.10, 0.08, 0.03))
	_pause_quality_btn.pressed.connect(func() -> void:
		var next_q := SaveManager.cycle_graphics_quality()
		_pause_quality_btn.text = "QUALITY: %s (CLICK TO CYCLE)" % next_q.to_upper()
	)
	p_box.add_child(_pause_quality_btn)

	var p_sens_lbl := Label.new()
	p_sens_lbl.text = "LOOK SENSITIVITY: %.2fx" % SaveManager.look_sensitivity
	p_sens_lbl.position = Vector2(50, 298)
	p_sens_lbl.add_theme_font_size_override("font_size", 12)
	p_box.add_child(p_sens_lbl)

	var p_sens := HSlider.new()
	p_sens.min_value = 0.5
	p_sens.max_value = 2.0
	p_sens.step = 0.05
	p_sens.value = SaveManager.look_sensitivity
	p_sens.position = Vector2(50, 320)
	p_sens.size = Vector2(320, 22)
	p_sens.value_changed.connect(func(v: float) -> void:
		p_sens_lbl.text = "LOOK SENSITIVITY: %.2fx" % v
		SaveManager.update_settings(SaveManager.master_volume, SaveManager.sfx_volume, SaveManager.ambient_volume, v, SaveManager.graphics_quality)
	)
	p_box.add_child(p_sens)

	var p_menu := Button.new()
	p_menu.text = "RETURN TO TERMINAL"
	p_menu.position = Vector2(50, 354)
	p_menu.size = Vector2(320, 42)
	UITheme.style_accent_button(p_menu, UITheme.COL_CRIMSON)
	p_menu.pressed.connect(func() -> void:
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	p_box.add_child(p_menu)


func _draw_hud_graphics() -> void:
	# 1. Top-Left Live Acoustic Waveform Widget (for ENTITY-001 Sound Detection)
	var wave_rect := Rect2(26, 42, 236, 36)
	_hud_canvas.draw_rect(wave_rect, Color(0.03, 0.05, 0.07, 0.82))
	_hud_canvas.draw_rect(wave_rect, Color(0.18, 0.42, 0.44, 0.8), false, 1.0)
	var t_ms := float(Time.get_ticks_msec()) * 0.008
	var bar_col := UITheme.COL_CRIMSON if noise_level >= 0.65 else (UITheme.COL_AMBER if noise_level >= 0.30 else UITheme.COL_CYAN)
	for i in 22:
		var amp := 0.12 + noise_level * (0.45 + 0.45 * absf(sin(t_ms + float(i) * 0.9)))
		var bh := clampf(amp * 28.0, 3.0, 30.0)
		var bx := 32.0 + float(i) * 10.2
		_hud_canvas.draw_rect(Rect2(bx, 60.0 - bh * 0.5, 6.0, bh), bar_col)

	# 2. Bottom-Left Segmented Battery Cell & Power Draw Meter
	var batt_bg := Rect2(26, 660, 210, 20)
	_hud_canvas.draw_rect(batt_bg, Color(0.03, 0.05, 0.07, 0.85))
	_hud_canvas.draw_rect(batt_bg, Color(0.20, 0.45, 0.46), false, 1.0)
	var filled_segs := int(ceil((_power_pct / 100.0) * 10.0))
	for s in 10:
		var seg_col := Color(0.12, 0.16, 0.18)
		if s < filled_segs:
			seg_col = UITheme.COL_CRIMSON if _power_pct <= 20.0 else (UITheme.COL_AMBER if _power_pct <= 45.0 else UITheme.COL_CYAN)
		_hud_canvas.draw_rect(Rect2(30.0 + float(s) * 20.4, 664.0, 16.0, 12.0), seg_col)

	# Amp draw pips
	for u in 6:
		var u_col := Color(0.12, 0.16, 0.18)
		if u < _usage_bars:
			u_col = UITheme.COL_CRIMSON if u >= 3 else (UITheme.COL_AMBER if u == 2 else UITheme.COL_CYAN)
		_hud_canvas.draw_rect(Rect2(148.0 + float(u) * 14.0, 688.0, 10.0, 10.0), u_col)

	# 3. Top-Right Shift Progress Bar (12 AM -> 6 AM)
	var shift_prog := clampf((float(current_hour) + hour_timer / SECONDS_PER_HOUR) / 6.0, 0.0, 1.0)
	_hud_canvas.draw_rect(Rect2(1062, 78, 192, 5), Color(0.06, 0.10, 0.12))
	_hud_canvas.draw_rect(Rect2(1062, 78, 192.0 * shift_prog, 5), UITheme.COL_CYAN)

	# 4. Pulsing Crimson Threat Border when an Entity is near, vent breached, or power low
	if _threat_level > 0.35 and is_shift_running:
		var pulse := (0.55 + 0.45 * sin(t_ms * 1.4)) * ((_threat_level - 0.35) / 0.65)
		var tc := Color(0.95, 0.12, 0.16, clampf(pulse * 0.55, 0.0, 0.62))
		_hud_canvas.draw_rect(Rect2(0, 0, 1280, 720), tc, false, 18.0)
