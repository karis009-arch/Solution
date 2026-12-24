class_name MainMenu
extends Control
## Bespoke "CRT-OS v7.4" Title Screen featuring a live 3D rotating Entity Showcase
## in a SubViewport, interactive Dossier Tabs (Briefing, Entity Database, Custom Shift),
## Night Selector pills, and custom tactical HUD framing.

enum TabMode { BRIEFING, ENTITIES, CUSTOM, SETTINGS }

var _active_tab: TabMode = TabMode.BRIEFING
var _preview_entity_idx: int = 0
var _time: float = 0.0

var _bg_canvas: Control
var _tab_briefing: Control
var _tab_entities: Control
var _tab_custom: Control
var _tab_settings: Control
var _tab_btns: Array[Button] = []
var _night_btns: Array[Button] = []
var _quality_btns: Array[Button] = []

var _preview_vp: SubViewport
var _preview_pivot: Node3D
var _preview_actors: Array[EntityActor3D] = []
var _entity_title_lbl: Label
var _entity_desc_lbl: Label
var _entity_stats_canvas: Control

var _sliders: Array[HSlider] = []
var _continue_btn: Button
var _fullscreen_btn: Button

const ENTITY_INFO := [
	{
		"id": "entity_001",
		"code": "ENTITY-001 // THE DISTORTED",
		"entry": "WEST AIRLOCK (LEFT DOOR)",
		"ability": "SOUND DETECTION — Patrols slowly until facility noise spikes above 65%, then sprints aggressively.",
		"counter": "Minimize unnecessary door/lure noise. Check West Light [F] and seal West Door [Q] when spotted.",
		"color": Color(0.55, 0.85, 1.0),
		"stats": [0.35, 0.95, 0.85], # Patrol Speed, Chase Speed, Sound Sensitivity
		"stat_names": ["PATROL", "CHASE", "AUDIO"],
	},
	{
		"id": "entity_002",
		"code": "ENTITY-002 // THE HOLLOW",
		"entry": "EAST VENTILATION (RIGHT DOOR)",
		"ability": "SHADOW CAMOUFLAGE — Moves silently without CCTV glitching and dims room lights where it hides.",
		"counter": "Trigger CCTV UV Flash to expose & push it back, or inspect Right Light [G] before sealing [E].",
		"color": Color(0.62, 0.90, 1.0),
		"stats": [0.65, 0.98, 0.90],
		"stat_names": ["SPEED", "STEALTH", "CAMO"],
	},
	{
		"id": "entity_003",
		"code": "ENTITY-003 // THE MUTANT",
		"entry": "OVERHEAD CEILING VENT",
		"ability": "CEILING AMBUSH — Fast 6-limbed climber that scales CAM 05 to hang upside-down above your desk.",
		"counter": "Look UP with the mouse or monitor CAM 05, then seal the Ceiling Vent [V] before it drops.",
		"color": Color(0.45, 0.82, 1.0),
		"stats": [0.85, 0.90, 0.95],
		"stat_names": ["CLIMB", "AGILITY", "AMBUSH"],
	},
]


func _ready() -> void:
	theme = UITheme.build_theme()
	if OS.has_feature("web") and has_node("MenuCRT") and ResourceLoader.exists("res://shaders/cctv_crt_web.gdshader"):
		var web_mat := ShaderMaterial.new()
		web_mat.shader = load("res://shaders/cctv_crt_web.gdshader")
		(get_node("MenuCRT") as ColorRect).material = web_mat
	_build_3d_showcase()
	_build_ui()
	_switch_tab(TabMode.BRIEFING)
	_select_entity_preview(0)


func _process(delta: float) -> void:
	_time += delta
	if _preview_pivot:
		_preview_pivot.rotation.y = _time * 0.26
	_bg_canvas.queue_redraw()
	if _entity_stats_canvas and _tab_entities.visible:
		_entity_stats_canvas.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			var key: Key = ke.physical_keycode if ke.physical_keycode != KEY_NONE else ke.keycode
			if key == KEY_F11:
				_on_toggle_fullscreen()


func _on_toggle_fullscreen() -> void:
	var is_full := UITheme.toggle_fullscreen()
	if _fullscreen_btn:
		_fullscreen_btn.text = "EXIT FULL [F11]" if is_full else "FULLSCREEN [F11]"


func _build_3d_showcase() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Fullscreen subtle 3D entity diorama viewport in background
	var is_web := OS.has_feature("web")
	_preview_vp = SubViewport.new()
	_preview_vp.size = Vector2i(380, 450) if is_web else Vector2i(520, 620)
	_preview_vp.own_world_3d = true
	_preview_vp.transparent_bg = true
	_preview_vp.msaa_3d = Viewport.MSAA_DISABLED if is_web else Viewport.MSAA_2X
	add_child(_preview_vp)
	EventBus.settings_changed.connect(func() -> void:
		var q := SaveManager.graphics_quality
		_preview_vp.size = Vector2i(300, 360) if q == "low" else (Vector2i(380, 450) if is_web else Vector2i(520, 620))
		_preview_vp.msaa_3d = Viewport.MSAA_2X if (q == "high" and not is_web) else Viewport.MSAA_DISABLED
	)

	var stage := Node3D.new()
	_preview_vp.add_child(stage)

	var env_n := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.05, 0.08, 0.11)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = not is_web
	env.glow_intensity = 0.65
	env.glow_bloom = 0.18
	env.glow_hdr_threshold = 1.1
	env_n.environment = env
	stage.add_child(env_n)

	var cam := Camera3D.new()
	cam.fov = 36.0
	stage.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.35, 3.65), Vector3(0.0, 1.25, 0.0), Vector3.UP)

	var key := SpotLight3D.new()
	key.position = Vector3(1.2, 2.8, 2.5)
	key.light_color = Color(0.75, 0.94, 1.0)
	key.light_energy = 4.6
	key.spot_range = 10.0
	key.spot_angle = 46.0
	stage.add_child(key)
	key.look_at(Vector3(0.0, 1.2, 0.0), Vector3.UP)

	var rim := OmniLight3D.new()
	rim.position = Vector3(-1.3, 1.8, -1.5)
	rim.light_color = Color(0.95, 0.25, 0.30)
	rim.light_energy = 3.2
	rim.omni_range = 6.0
	stage.add_child(rim)

	_preview_pivot = Node3D.new()
	stage.add_child(_preview_pivot)

	for info: Dictionary in ENTITY_INFO:
		var actor := EntityActor3D.new()
		actor.setup(info["id"], info["color"])
		_preview_pivot.add_child(actor)
		_preview_actors.append(actor)


func _build_ui() -> void:
	_bg_canvas = Control.new()
	_bg_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_canvas.draw.connect(_draw_background)
	add_child(_bg_canvas)

	# Header Branding Bar
	var sys_tag := Label.new()
	sys_tag.text = "BIO-CONTAINMENT OS v7.4  //  SUB-LEVEL 07 TERMINAL  //  STATUS: BREACH DETECTED"
	sys_tag.position = Vector2(52, 24)
	sys_tag.add_theme_font_size_override("font_size", 12)
	sys_tag.add_theme_color_override("font_color", UITheme.COL_AMBER)
	add_child(sys_tag)

	var title := Label.new()
	title.text = "SOLUTION"
	title.position = Vector2(48, 46)
	title.add_theme_font_size_override("font_size", 60)
	title.add_theme_color_override("font_color", UITheme.COL_CYAN)
	add_child(title)

	var subtitle := Label.new()
	subtitle.text = "SECTOR-07  —  3D SURVEILLANCE HORROR"
	subtitle.position = Vector2(52, 114)
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", Color(0.68, 0.82, 0.84))
	add_child(subtitle)

	_fullscreen_btn = Button.new()
	_fullscreen_btn.position = Vector2(1056, 48)
	_fullscreen_btn.size = Vector2(172, 42)
	_fullscreen_btn.text = "EXIT FULL [F11]" if UITheme.is_fullscreen() else "FULLSCREEN [F11]"
	_fullscreen_btn.add_theme_font_size_override("font_size", 12)
	UITheme.style_accent_button(_fullscreen_btn, UITheme.COL_CYAN, Color(0.05, 0.11, 0.13))
	_fullscreen_btn.pressed.connect(_on_toggle_fullscreen)
	add_child(_fullscreen_btn)

	# Left Column: Shift Launcher + Night Selector
	var launch_panel := Panel.new()
	launch_panel.position = Vector2(50, 160)
	launch_panel.size = Vector2(360, 496)
	add_child(launch_panel)

	var lp_head := Label.new()
	lp_head.text = "01 // DEPLOYMENT"
	lp_head.position = Vector2(20, 18)
	lp_head.add_theme_font_size_override("font_size", 14)
	lp_head.add_theme_color_override("font_color", UITheme.COL_CYAN)
	launch_panel.add_child(lp_head)

	_continue_btn = Button.new()
	_continue_btn.position = Vector2(20, 52)
	_continue_btn.size = Vector2(320, 54)
	_continue_btn.text = "▶  RESUME SHIFT (NIGHT %d)" % SaveManager.unlocked_night
	UITheme.style_accent_button(_continue_btn, UITheme.COL_CYAN, Color(0.06, 0.16, 0.16))
	_continue_btn.pressed.connect(func() -> void:
		SaveManager.is_custom_night = false
		SaveManager.selected_night = SaveManager.unlocked_night
		get_tree().change_scene_to_file("res://scenes/game.tscn")
	)
	launch_panel.add_child(_continue_btn)

	var new_btn := Button.new()
	new_btn.position = Vector2(20, 118)
	new_btn.size = Vector2(320, 46)
	new_btn.text = "NEW SHIFT (NIGHT 1)"
	new_btn.pressed.connect(func() -> void:
		SaveManager.is_custom_night = false
		SaveManager.selected_night = 1
		get_tree().change_scene_to_file("res://scenes/game.tscn")
	)
	launch_panel.add_child(new_btn)

	# Night Selector Pills (1..5)
	var night_lbl := Label.new()
	night_lbl.text = "SELECT CLEARANCE NIGHT"
	night_lbl.position = Vector2(20, 184)
	night_lbl.add_theme_font_size_override("font_size", 12)
	night_lbl.add_theme_color_override("font_color", Color(0.62, 0.74, 0.76))
	launch_panel.add_child(night_lbl)

	var night_row := HBoxContainer.new()
	night_row.position = Vector2(20, 208)
	night_row.size = Vector2(320, 40)
	night_row.add_theme_constant_override("separation", 6)
	launch_panel.add_child(night_row)

	for n in range(1, SaveManager.MAX_NIGHTS + 1):
		var nb := Button.new()
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nb.text = "N%d" % n
		nb.disabled = n > SaveManager.unlocked_night
		nb.pressed.connect(func() -> void:
			SaveManager.is_custom_night = false
			SaveManager.selected_night = n
			get_tree().change_scene_to_file("res://scenes/game.tscn")
		)
		night_row.add_child(nb)
		_night_btns.append(nb)

	# Entity quick-cycle preview buttons on Left Panel bottom
	var prev_lbl := Label.new()
	prev_lbl.text = "HOLOGRAM SPECIMEN PREVIEW"
	prev_lbl.position = Vector2(20, 272)
	prev_lbl.add_theme_font_size_override("font_size", 12)
	prev_lbl.add_theme_color_override("font_color", Color(0.62, 0.74, 0.76))
	launch_panel.add_child(prev_lbl)

	for idx in ENTITY_INFO.size():
		var info: Dictionary = ENTITY_INFO[idx]
		var eb := Button.new()
		eb.position = Vector2(20, 296 + idx * 44)
		eb.size = Vector2(320, 38)
		eb.text = info["code"]
		eb.pressed.connect(func() -> void:
			_select_entity_preview(idx)
			_switch_tab(TabMode.ENTITIES)
		)
		launch_panel.add_child(eb)

	var reset_btn := Button.new()
	reset_btn.position = Vector2(20, 442)
	reset_btn.size = Vector2(320, 36)
	reset_btn.text = "WIPE SHIFT LOGS (RESET SAVE)"
	UITheme.style_accent_button(reset_btn, UITheme.COL_CRIMSON, Color(0.10, 0.04, 0.05))
	reset_btn.pressed.connect(func() -> void:
		SaveManager.reset_progress()
		_refresh_night_pills()
	)
	launch_panel.add_child(reset_btn)

	# Center-Right Terminal Frame with 3 Interactive Tabs
	var tab_bar := HBoxContainer.new()
	tab_bar.position = Vector2(438, 160)
	tab_bar.size = Vector2(790, 42)
	tab_bar.add_theme_constant_override("separation", 8)
	add_child(tab_bar)

	var tab_titles := ["01 // KEYS", "02 // ENTITIES", "03 // CUSTOM", "04 // SETTINGS"]
	for t_i in tab_titles.size():
		var tb := Button.new()
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.text = tab_titles[t_i]
		tb.pressed.connect(_switch_tab.bind(t_i))
		tab_bar.add_child(tb)
		_tab_btns.append(tb)

	var term_panel := Panel.new()
	term_panel.position = Vector2(438, 208)
	term_panel.size = Vector2(790, 448)
	add_child(term_panel)

	_build_briefing_tab(term_panel)
	_build_entities_tab(term_panel)
	_build_custom_tab(term_panel)
	_build_settings_tab(term_panel)

	# Live 3D Hologram Specimen Bay inside the right half of the Terminal
	var showcase_rect := TextureRect.new()
	showcase_rect.position = Vector2(900, 206)
	showcase_rect.size = Vector2(318, 440)
	showcase_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	showcase_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	showcase_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	showcase_rect.texture = _preview_vp.get_texture()
	add_child(showcase_rect)


func _build_briefing_tab(parent: Control) -> void:
	_tab_briefing = Control.new()
	_tab_briefing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_tab_briefing)

	var head := Label.new()
	head.text = "SURVIVE 12:00 AM TO 06:00 AM // MANAGE POWER & ACOUSTIC SIGNATURE"
	head.position = Vector2(24, 20)
	head.add_theme_font_size_override("font_size", 15)
	head.add_theme_color_override("font_color", UITheme.COL_AMBER)
	_tab_briefing.add_child(head)

	var keys := [
		["A / D / MOUSE", "Rotate 3D Office view (move mouse UP to check Ceiling Vent)"],
		["Q  /  E", "Seal West [Q] & East [E] Blast Doors (or click 3D wall buttons)"],
		["F  /  G", "Toggle Hallway UV Floodlights (Left [F] / Right [G])"],
		["V  /  B", "Seal Overhead Vent [V] or Inter-Vent Gate V2-V1 [B]"],
		["SPACE / F11", "Toggle 3D CCTV Terminal [SPACE] or Fullscreen [F11]"],
	]
	for i in keys.size():
		var y := 64 + i * 48
		var badge := Panel.new()
		badge.position = Vector2(24, y)
		badge.size = Vector2(142, 36)
		badge.add_theme_stylebox_override("panel", UITheme.make_box(Color(0.08, 0.16, 0.18), UITheme.COL_CYAN, 1, 4))
		_tab_briefing.add_child(badge)

		var k_lbl := Label.new()
		k_lbl.text = keys[i][0]
		k_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		k_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		k_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		k_lbl.add_theme_font_size_override("font_size", 13)
		k_lbl.add_theme_color_override("font_color", Color.WHITE)
		badge.add_child(k_lbl)

		var d_lbl := Label.new()
		d_lbl.text = keys[i][1]
		d_lbl.position = Vector2(180, y + 2)
		d_lbl.size = Vector2(266, 38)
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		d_lbl.add_theme_font_size_override("font_size", 12)
		d_lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 0.92))
		_tab_briefing.add_child(d_lbl)

	var tip := Label.new()
	tip.position = Vector2(24, 326)
	tip.size = Vector2(418, 106)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 13)
	tip.add_theme_color_override("font_color", Color(0.70, 0.85, 0.84))
	tip.text = (
		"TACTICAL TIP:\n"
		+ "• Watch the NOISE waveform! Loud doors & lures provoke 001 THE DISTORTED.\n"
		+ "• Use CCTV UV Flash to expose 002 THE HOLLOW hiding in darkened rooms.\n"
		+ "• Keep an eye on the Ceiling Grate above your desk for 003 THE MUTANT."
	)
	_tab_briefing.add_child(tip)


func _build_entities_tab(parent: Control) -> void:
	_tab_entities = Control.new()
	_tab_entities.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_tab_entities)

	_entity_title_lbl = Label.new()
	_entity_title_lbl.position = Vector2(24, 22)
	_entity_title_lbl.add_theme_font_size_override("font_size", 22)
	_entity_title_lbl.add_theme_color_override("font_color", UITheme.COL_CYAN)
	_tab_entities.add_child(_entity_title_lbl)

	_entity_desc_lbl = Label.new()
	_entity_desc_lbl.position = Vector2(24, 66)
	_entity_desc_lbl.size = Vector2(390, 210)
	_entity_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_entity_desc_lbl.add_theme_font_size_override("font_size", 14)
	_entity_desc_lbl.add_theme_color_override("font_color", Color(0.86, 0.93, 0.92))
	_tab_entities.add_child(_entity_desc_lbl)

	_entity_stats_canvas = Control.new()
	_entity_stats_canvas.position = Vector2(24, 286)
	_entity_stats_canvas.size = Vector2(380, 140)
	_entity_stats_canvas.draw.connect(_draw_entity_stats)
	_tab_entities.add_child(_entity_stats_canvas)


func _build_custom_tab(parent: Control) -> void:
	_tab_custom = Control.new()
	_tab_custom.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_tab_custom)

	var c_head := Label.new()
	c_head.text = "CUSTOM NIGHT AI MATRIX (00 = INACTIVE  //  20 = MAXIMUM THREAT)"
	c_head.position = Vector2(24, 22)
	c_head.add_theme_font_size_override("font_size", 15)
	c_head.add_theme_color_override("font_color", UITheme.COL_AMBER)
	_tab_custom.add_child(c_head)

	var ids := ["entity_001", "entity_002", "entity_003"]
	for i in ENTITY_INFO.size():
		var info: Dictionary = ENTITY_INFO[i]
		var y := 72 + i * 94
		var lbl := Label.new()
		lbl.text = info["code"]
		lbl.position = Vector2(24, y)
		lbl.add_theme_font_size_override("font_size", 15)
		_tab_custom.add_child(lbl)

		var val_lbl := Label.new()
		var initial := int(SaveManager.custom_ai_levels.get(ids[i], 5))
		val_lbl.text = "%02d" % initial
		val_lbl.position = Vector2(400, y)
		val_lbl.add_theme_font_size_override("font_size", 18)
		val_lbl.add_theme_color_override("font_color", UITheme.COL_CYAN)
		_tab_custom.add_child(val_lbl)

		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = 20
		slider.step = 1
		slider.value = initial
		slider.position = Vector2(24, y + 32)
		slider.size = Vector2(410, 26)
		slider.value_changed.connect(func(v: float) -> void: val_lbl.text = "%02d" % int(v))
		_tab_custom.add_child(slider)
		_sliders.append(slider)

	var launch := Button.new()
	launch.text = "▶  LAUNCH CUSTOM SIMULATION"
	launch.position = Vector2(24, 370)
	launch.size = Vector2(320, 50)
	UITheme.style_accent_button(launch, UITheme.COL_AMBER, Color(0.16, 0.11, 0.04))
	launch.pressed.connect(func() -> void:
		SaveManager.custom_ai_levels["entity_001"] = int(_sliders[0].value)
		SaveManager.custom_ai_levels["entity_002"] = int(_sliders[1].value)
		SaveManager.custom_ai_levels["entity_003"] = int(_sliders[2].value)
		SaveManager.is_custom_night = true
		SaveManager.selected_night = 5
		get_tree().change_scene_to_file("res://scenes/game.tscn")
	)
	_tab_custom.add_child(launch)


func _build_settings_tab(parent: Control) -> void:
	_tab_settings = Control.new()
	_tab_settings.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_tab_settings)

	var head := Label.new()
	head.text = "SYSTEM SETTINGS // AUDIO, CONTROLS & PERFORMANCE"
	head.position = Vector2(24, 20)
	head.add_theme_font_size_override("font_size", 14)
	head.add_theme_color_override("font_color", UITheme.COL_AMBER)
	_tab_settings.add_child(head)

	var slider_specs := [
		["MASTER VOLUME", SaveManager.master_volume, 0.0, 1.0, 0.05, "pct", "master"],
		["SFX VOLUME", SaveManager.sfx_volume, 0.0, 1.0, 0.05, "pct", "sfx"],
		["AMBIENT / HEARTBEAT", SaveManager.ambient_volume, 0.0, 1.0, 0.05, "pct", "amb"],
		["LOOK SENSITIVITY", SaveManager.look_sensitivity, 0.5, 2.0, 0.05, "mul", "sens"],
	]
	for i in slider_specs.size():
		var spec: Array = slider_specs[i]
		var y := 58 + i * 62
		var lbl := Label.new()
		lbl.text = spec[0]
		lbl.position = Vector2(24, y)
		lbl.add_theme_font_size_override("font_size", 13)
		_tab_settings.add_child(lbl)

		var val_lbl := Label.new()
		val_lbl.text = ("%d%%" % int(round(float(spec[1]) * 100.0))) if spec[5] == "pct" else ("%.2fx" % float(spec[1]))
		val_lbl.position = Vector2(328, y)
		val_lbl.size = Vector2(68, 20)
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.add_theme_color_override("font_color", UITheme.COL_CYAN)
		_tab_settings.add_child(val_lbl)

		var s := HSlider.new()
		s.min_value = float(spec[2])
		s.max_value = float(spec[3])
		s.step = float(spec[4])
		s.value = float(spec[1])
		s.position = Vector2(24, y + 24)
		s.size = Vector2(370, 24)
		var kind: String = spec[6]
		var fmt: String = spec[5]
		s.value_changed.connect(func(v: float) -> void:
			val_lbl.text = ("%d%%" % int(round(v * 100.0))) if fmt == "pct" else ("%.2fx" % v)
			var m := SaveManager.master_volume
			var sx := SaveManager.sfx_volume
			var am := SaveManager.ambient_volume
			var se := SaveManager.look_sensitivity
			match kind:
				"master": m = v
				"sfx": sx = v
				"amb": am = v
				"sens": se = v
			SaveManager.update_settings(m, sx, am, se, SaveManager.graphics_quality)
		)
		_tab_settings.add_child(s)

	var q_lbl := Label.new()
	q_lbl.text = "GRAPHICS QUALITY PRESET (OPTIMIZATION TRADE-OFF)"
	q_lbl.position = Vector2(24, 316)
	q_lbl.add_theme_font_size_override("font_size", 13)
	q_lbl.add_theme_color_override("font_color", Color(0.75, 0.88, 0.88))
	_tab_settings.add_child(q_lbl)

	var q_row := HBoxContainer.new()
	q_row.position = Vector2(24, 344)
	q_row.size = Vector2(370, 42)
	q_row.add_theme_constant_override("separation", 8)
	_tab_settings.add_child(q_row)

	var q_info := Label.new()
	q_info.position = Vector2(24, 396)
	q_info.size = Vector2(375, 42)
	q_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	q_info.add_theme_font_size_override("font_size", 12)
	q_info.add_theme_color_override("font_color", Color(0.66, 0.82, 0.82))
	_tab_settings.add_child(q_info)

	for q_key in ["low", "medium", "high"]:
		var qb := Button.new()
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.text = q_key.to_upper()
		qb.pressed.connect(func() -> void:
			SaveManager.update_settings(
				SaveManager.master_volume,
				SaveManager.sfx_volume,
				SaveManager.ambient_volume,
				SaveManager.look_sensitivity,
				q_key
			)
			_refresh_quality_buttons(q_info)
		)
		q_row.add_child(qb)
		_quality_btns.append(qb)
	_refresh_quality_buttons(q_info)


func _refresh_quality_buttons(info_lbl: Label) -> void:
	var keys: Array[String] = ["low", "medium", "high"]
	for i in _quality_btns.size():
		var active: bool = (keys[i] == SaveManager.graphics_quality)
		UITheme.style_accent_button(
			_quality_btns[i],
			UITheme.COL_CYAN if active else UITheme.COL_BORDER,
			Color(0.08, 0.20, 0.22) if active else Color(0.04, 0.07, 0.09)
		)
	match SaveManager.graphics_quality:
		"low":
			info_lbl.text = "LOW: Fastest FPS for older phones. Minimal particles & lower CCTV resolution."
		"medium":
			info_lbl.text = "MEDIUM: Balanced speed & atmosphere. Recommended default for WebGL2."
		_:
			info_lbl.text = "HIGH: Sharpest CCTV & full desktop Forward+ shadows/glow/fog (PC best)."


func _switch_tab(tab_idx: int) -> void:
	_active_tab = tab_idx as TabMode
	_tab_briefing.visible = (_active_tab == TabMode.BRIEFING)
	_tab_entities.visible = (_active_tab == TabMode.ENTITIES)
	_tab_custom.visible = (_active_tab == TabMode.CUSTOM)
	if _tab_settings:
		_tab_settings.visible = (_active_tab == TabMode.SETTINGS)

	for i in _tab_btns.size():
		var active := (i == tab_idx)
		var col := UITheme.COL_CYAN if active else Color(0.18, 0.36, 0.38)
		var fill := Color(0.08, 0.18, 0.20, 0.96) if active else Color(0.04, 0.06, 0.08, 0.90)
		UITheme.style_accent_button(_tab_btns[i], col, fill)


func _select_entity_preview(idx: int) -> void:
	_preview_entity_idx = clampi(idx, 0, ENTITY_INFO.size() - 1)
	for i in _preview_actors.size():
		var active := (i == _preview_entity_idx)
		_preview_actors[i].visible = active
		# Disable hidden actors so WebGL2 only skins & animates the 1 visible showcase model!
		_preview_actors[i].process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	var info: Dictionary = ENTITY_INFO[_preview_entity_idx]
	_entity_title_lbl.text = info["code"]
	_entity_desc_lbl.text = (
		"ENTRY VECTOR: %s\n\n" % info["entry"]
		+ "ABILITY:\n%s\n\n" % info["ability"]
		+ "COUNTERMEASURE:\n%s" % info["counter"]
	)


func _refresh_night_pills() -> void:
	var crown := " ★" if SaveManager.ending_unlocked else ""
	_continue_btn.text = "▶  RESUME SHIFT (NIGHT %d)%s" % [SaveManager.unlocked_night, crown]
	for i in _night_btns.size():
		var n := i + 1
		var g := str(SaveManager.best_grades.get("night_%d" % n, ""))
		_night_btns[i].text = ("N%d·%s" % [n, g]) if not g.is_empty() else ("N%d" % n)
		_night_btns[i].disabled = n > SaveManager.unlocked_night


func _draw_entity_stats() -> void:
	var info: Dictionary = ENTITY_INFO[_preview_entity_idx]
	var stats: Array = info["stats"]
	var names: Array = info["stat_names"]
	var col: Color = info["color"]
	for i in stats.size():
		var y := 12.0 + i * 38.0
		_entity_stats_canvas.draw_string(ThemeDB.fallback_font, Vector2(0, y + 14), names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.75, 0.88, 0.88))
		var bar_bg := Rect2(86, y, 270, 18)
		_entity_stats_canvas.draw_rect(bar_bg, Color(0.04, 0.07, 0.09))
		_entity_stats_canvas.draw_rect(bar_bg, Color(0.20, 0.40, 0.42), false, 1.0)
		_entity_stats_canvas.draw_rect(Rect2(88, y + 2, 266.0 * float(stats[i]), 14), col)


func _draw_background() -> void:
	_bg_canvas.draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.028, 0.038))

	# Blueprint tactical grid
	for x in range(0, 1280, 48):
		_bg_canvas.draw_line(Vector2(x, 0), Vector2(x, 720), Color(0.07, 0.14, 0.16, 0.30), 1.0)
	for y in range(0, 720, 48):
		_bg_canvas.draw_line(Vector2(0, y), Vector2(1280, y), Color(0.07, 0.14, 0.16, 0.30), 1.0)

	# Sweeping radar / hologram pedestal inside the right side of the terminal
	var ped_center := Vector2(1059, 612)
	_bg_canvas.draw_circle(ped_center, 145.0, Color(0.06, 0.18, 0.20, 0.25))
	_bg_canvas.draw_arc(ped_center, 136.0, 0, TAU, 48, Color(0.28, 0.82, 0.76, 0.45), 1.5)
	_bg_canvas.draw_arc(ped_center, 102.0, _time * 0.6, _time * 0.6 + PI * 1.2, 32, Color(0.38, 0.95, 0.82, 0.65), 2.0)

	# Top & bottom OS hairline accents
	_bg_canvas.draw_line(Vector2(48, 144), Vector2(1228, 144), Color(0.22, 0.62, 0.58, 0.75), 1.5)
	_bg_canvas.draw_line(Vector2(48, 676), Vector2(1228, 676), Color(0.22, 0.62, 0.58, 0.45), 1.0)
	_bg_canvas.draw_string(ThemeDB.fallback_font, Vector2(52, 698), "SECTOR-07 CONTAINMENT NETWORK // ALL FEEDS ENCRYPTED", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.45, 0.65, 0.68))
