class_name Facility3D
extends Node3D
## Builds the full 3D environment: the Security Office (with animated blast doors,
## UV hallway spotlights, desk fan, and clickable 3D buttons) and all 6 3D CCTV rooms.

var left_door_mesh: MeshInstance3D
var right_door_mesh: MeshInstance3D
var vent_hatch_mesh: MeshInstance3D
var _vent_gate_v2_mesh: MeshInstance3D
var _vent_gate_v1_mesh: MeshInstance3D
var left_light: SpotLight3D
var right_light: SpotLight3D
var office_lamp: SpotLight3D
var office_fill: OmniLight3D
var blackout_light: OmniLight3D
var emergency_light: OmniLight3D
var threat_alert_active: bool = false
var _emergency_time: float = 0.0
var _lamp_stutter: int = 0

var _left_door_btn_mesh: MeshInstance3D
var _left_light_btn_mesh: MeshInstance3D
var _right_door_btn_mesh: MeshInstance3D
var _right_light_btn_mesh: MeshInstance3D
var _vent_btn_mesh: MeshInstance3D

var _fan_blades: Node3D
var _exhaust_fan: Node3D
var _office_flicker_timer: float = 0.0
var _cam_mounts: Dictionary = {}  # room_id -> Transform3D
var _entity_spots: Dictionary = {} # room_id -> Transform3D
var _room_lights: Dictionary = {}  # room_id -> OmniLight3D
var _room_nodes: Dictionary = {}   # room_id -> Node3D
var _office_root: Node3D
var _world_env: Environment
var _substation_faulted: bool = false
var _is_web: bool = false

var left_door_closed: bool = false
var right_door_closed: bool = false
var vent_sealed: bool = false
var vent_gate_closed: bool = false
var left_light_on: bool = false
var right_light_on: bool = false
var power_out: bool = false

var _left_door_anim: float = 0.0
var _right_door_anim: float = 0.0
var _vent_anim: float = 0.0
var _vent_gate_anim: float = 0.0
var _hollow_room: String = ""

var _mat_steel: StandardMaterial3D
var _mat_wall: StandardMaterial3D
var _mat_floor: StandardMaterial3D
var _mat_hazard: StandardMaterial3D
var _mat_glass: StandardMaterial3D
var _mat_copper: StandardMaterial3D


func _ready() -> void:
	_is_web = OS.has_feature("web")
	_init_materials()
	_build_world_environment()
	_build_office()
	_build_cameras_and_rooms()
	set_monitor_view(false, "CAM_01")

	EventBus.door_toggled.connect(_on_door_toggled)
	EventBus.vent_toggled.connect(_on_vent_toggled)
	EventBus.vent_gate_toggled.connect(_on_vent_gate_toggled)
	EventBus.light_toggled.connect(_on_light_toggled)
	EventBus.power_depleted.connect(_on_power_depleted)
	EventBus.substation_fault_changed.connect(func(faulted: bool) -> void: _substation_faulted = faulted)
	EventBus.settings_changed.connect(func() -> void: apply_quality_preset(SaveManager.graphics_quality))
	apply_quality_preset(SaveManager.graphics_quality)


func _process(delta: float) -> void:
	_left_door_anim = move_toward(_left_door_anim, 1.0 if left_door_closed else 0.0, delta * 8.5)
	_right_door_anim = move_toward(_right_door_anim, 1.0 if right_door_closed else 0.0, delta * 8.5)
	_vent_anim = move_toward(_vent_anim, 1.0 if vent_sealed else 0.0, delta * 9.0)
	_vent_gate_anim = move_toward(_vent_gate_anim, 1.0 if vent_gate_closed else 0.0, delta * 8.0)

	# Weighted hydraulic slam easing (fast drop, firm stop)
	if left_door_mesh:
		var l_eased := 1.0 - pow(1.0 - _left_door_anim, 2.4)
		left_door_mesh.position.y = lerpf(3.75, 1.35, l_eased)
	if right_door_mesh:
		var r_eased := 1.0 - pow(1.0 - _right_door_anim, 2.4)
		right_door_mesh.position.y = lerpf(3.75, 1.35, r_eased)
	if vent_hatch_mesh:
		var v_eased := 1.0 - pow(1.0 - _vent_anim, 2.2)
		vent_hatch_mesh.position.z = lerpf(-2.85, -1.55, v_eased)
	var g_eased := 1.0 - pow(1.0 - _vent_gate_anim, 2.2)
	if _vent_gate_v2_mesh:
		_vent_gate_v2_mesh.position.y = lerpf(2.85, 0.95, g_eased)
	if _vent_gate_v1_mesh:
		_vent_gate_v1_mesh.position.y = lerpf(2.85, 0.95, g_eased)

	if left_light:
		var flicker := 1.0 if randf() > 0.07 else 0.55
		left_light.light_energy = (7.5 * flicker) if (left_light_on and not power_out) else 0.0
	if right_light:
		var flicker_r := 1.0 if randf() > 0.07 else 0.55
		right_light.light_energy = (7.5 * flicker_r) if (right_light_on and not power_out) else 0.0

	if _fan_blades and not power_out:
		_fan_blades.rotate_z(delta * 9.0)
	if _exhaust_fan and not power_out:
		_exhaust_fan.rotate_z(delta * 1.8)
	if office_lamp and not power_out:
		_office_flicker_timer -= delta
		if _office_flicker_timer <= 0.0:
			if _lamp_stutter > 0:
				_lamp_stutter -= 1
				_office_flicker_timer = 0.045
				office_lamp.light_energy = 1.1 if (_lamp_stutter % 2 == 0) else 4.35
			elif randf() < (0.28 if threat_alert_active else 0.12):
				_lamp_stutter = randi_range(2, 5)
				_office_flicker_timer = 0.05
				office_lamp.light_energy = 1.4
			else:
				_office_flicker_timer = randf_range(0.18, 0.55)
				office_lamp.light_energy = 4.25
	if emergency_light:
		_emergency_time += delta
		if power_out:
			emergency_light.light_energy = 1.4 + sin(_emergency_time * 7.5) * 1.1
		elif threat_alert_active:
			emergency_light.light_energy = maxf(0.0, sin(_emergency_time * 6.5)) * 2.6
		else:
			emergency_light.light_energy = 0.25 + sin(_emergency_time * 1.8) * 0.12
	if _substation_faulted and _room_lights.has("CAM_06"):
		var sl: OmniLight3D = _room_lights["CAM_06"]
		var flash := 0.55 if sin(_emergency_time * 9.0) > 0.0 else 4.2
		sl.light_color = Color(1.0, 0.25, 0.16)
		sl.light_energy = flash
	elif _room_lights.has("CAM_06") and _hollow_room != "CAM_06":
		var sl_ok: OmniLight3D = _room_lights["CAM_06"]
		sl_ok.light_color = Color(1.0, 0.82, 0.22)
		sl_ok.light_energy = 3.2


func apply_quality_preset(preset: String) -> void:
	var allow_shadows := (preset == "high" and not _is_web) or (preset == "medium" and not _is_web)
	var allow_glow := (preset == "high" and not _is_web)
	if office_lamp:
		office_lamp.shadow_enabled = allow_shadows
	if left_light:
		left_light.shadow_enabled = (preset == "high" and not _is_web)
	if right_light:
		right_light.shadow_enabled = (preset == "high" and not _is_web)
	for r_id: String in _room_lights.keys():
		(_room_lights[r_id] as OmniLight3D).shadow_enabled = (preset == "high" and not _is_web)
	if _world_env:
		_world_env.glow_enabled = allow_glow
		var is_fwd := RenderingServer.get_current_rendering_method() == "forward_plus"
		if is_fwd:
			_world_env.ssao_enabled = (preset != "low")
			_world_env.volumetric_fog_enabled = (preset == "high")


func get_camera_transform(cam_id: String) -> Transform3D:
	return _cam_mounts.get(cam_id, Transform3D.IDENTITY)


func get_entity_transform(room_id: String, slot_index: int = 0) -> Transform3D:
	var base: Transform3D = _entity_spots.get(room_id, Transform3D.IDENTITY)
	if slot_index > 0:
		base.origin += base.basis.x * (0.9 * float(slot_index))
	return base


func set_hollow_room(room_id: String) -> void:
	_hollow_room = room_id
	for r_id: String in _room_lights.keys():
		var l: OmniLight3D = _room_lights[r_id]
		# ENTITY-002 dims the room light where it hides to camouflage in darkness!
		l.light_energy = 0.28 if (r_id == _hollow_room) else 3.2


func set_monitor_view(is_monitor_open: bool, active_cam: String, hide_office: bool = false) -> void:
	if _office_root:
		_office_root.visible = not (is_monitor_open and hide_office)
	for r_id: String in _room_nodes.keys():
		var r_node: Node3D = _room_nodes[r_id]
		var show_room := is_monitor_open and (r_id == active_cam)
		r_node.visible = show_room
		if _room_lights.has(r_id):
			(_room_lights[r_id] as OmniLight3D).visible = show_room


func _on_door_toggled(side: String, closed: bool) -> void:
	if side == "left":
		left_door_closed = closed
		_update_btn_color(_left_door_btn_mesh, Color(0.9, 0.15, 0.15) if closed else Color(0.15, 0.85, 0.35))
	else:
		right_door_closed = closed
		_update_btn_color(_right_door_btn_mesh, Color(0.9, 0.15, 0.15) if closed else Color(0.15, 0.85, 0.35))


func _on_vent_toggled(closed: bool) -> void:
	vent_sealed = closed
	_update_btn_color(_vent_btn_mesh, Color(0.9, 0.15, 0.15) if closed else Color(0.25, 0.72, 0.88))


func _on_vent_gate_toggled(gate_id: String, closed: bool) -> void:
	if gate_id == "v2_v1":
		vent_gate_closed = closed


func _on_light_toggled(side: String, is_on: bool) -> void:
	if side == "left":
		left_light_on = is_on
		_update_btn_color(_left_light_btn_mesh, Color(0.95, 0.85, 0.25) if is_on else Color(0.25, 0.28, 0.32))
	else:
		right_light_on = is_on
		_update_btn_color(_right_light_btn_mesh, Color(0.95, 0.85, 0.25) if is_on else Color(0.25, 0.28, 0.32))


func _on_power_depleted() -> void:
	power_out = true
	left_door_closed = false
	right_door_closed = false
	vent_sealed = false
	vent_gate_closed = false
	left_light_on = false
	right_light_on = false
	if office_lamp:
		office_lamp.light_energy = 0.0
	if office_fill:
		office_fill.light_energy = 0.0
	if blackout_light:
		blackout_light.light_energy = 0.85


func _update_btn_color(mi: MeshInstance3D, col: Color) -> void:
	if mi and mi.material_override is StandardMaterial3D:
		var mat := mi.material_override as StandardMaterial3D
		mat.albedo_color = col
		mat.emission = col


func _init_materials() -> void:
	var steel_maps := _gen_panel_maps(Color(0.19, 0.22, 0.26), Color(0.09, 0.11, 0.13), 256)
	var wall_maps := _gen_grunge_maps(Color(0.11, 0.13, 0.16), 256)
	var floor_maps := _gen_wet_grate_maps(256)
	var hazard_tex := _gen_hazard_texture(128)

	_mat_steel = _mat(Color.WHITE, 0.82, 0.34, steel_maps["albedo"], Vector3(2, 2, 1), steel_maps["normal"], steel_maps["rough"], 1.1)
	_mat_wall = _mat(Color.WHITE, 0.28, 0.78, wall_maps["albedo"], Vector3(3, 2, 1), wall_maps["normal"], wall_maps["rough"], 1.25)
	_mat_floor = _mat(Color.WHITE, 0.62, 1.0, floor_maps["albedo"], Vector3(6, 6, 1), floor_maps["normal"], floor_maps["rough"], 1.35)
	_mat_hazard = _mat(Color.WHITE, 0.25, 0.55, hazard_tex, Vector3(4, 1, 1))
	_mat_copper = _mat(Color(0.62, 0.34, 0.16), 0.88, 0.28)

	_mat_glass = StandardMaterial3D.new()
	_mat_glass.albedo_color = Color(0.28, 0.75, 0.82, 0.45)
	_mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_glass.roughness = 0.15
	_mat_glass.metallic = 0.2


func _build_world_environment() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.014, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.045, 0.07, 0.09)
	env.ambient_light_energy = 0.26

	# Cinematic Forward+ HDR Post-Processing (gracefully simplified on WebGL2/Compatibility for 60 FPS)
	var is_web := OS.has_feature("web")
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	env.glow_enabled = not is_web
	env.glow_intensity = 0.65
	env.glow_bloom = 0.18
	env.glow_hdr_threshold = 1.05

	var is_forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"
	if is_forward_plus:
		env.ssao_enabled = true
		env.ssao_radius = 0.85
		env.ssao_intensity = 2.2
		# Volumetric Fog for 3D flashlight & spotlight shafts
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.042
		env.volumetric_fog_albedo = Color(0.22, 0.34, 0.38)
		env.volumetric_fog_emission_energy = 0.0
	else:
		# Subtle standard fog fallback for WebGL2 / Compatibility browsers
		env.fog_enabled = true
		env.fog_light_color = Color(0.025, 0.042, 0.052)
		env.fog_density = 0.038

	_world_env = env
	env_node.environment = env
	add_child(env_node)


func _build_office() -> void:
	var office := Node3D.new()
	office.name = "SecurityOffice3D"
	_office_root = office
	add_child(office)

	# Floor, ceiling (with Overhead Vent opening at x=-0.7..0.7, z=-2.2..-0.9), back & front walls
	_box_mesh(office, Vector3(7.6, 0.2, 6.2), Vector3(0, -0.1, -0.8), _mat_floor)
	_box_mesh(office, Vector3(7.6, 0.2, 1.8), Vector3(0, 3.2, -3.0), _mat_wall)
	_box_mesh(office, Vector3(7.6, 0.2, 3.1), Vector3(0, 3.2, 0.65), _mat_wall)
	_box_mesh(office, Vector3(3.1, 0.2, 1.3), Vector3(-2.25, 3.2, -1.55), _mat_wall)
	_box_mesh(office, Vector3(3.1, 0.2, 1.3), Vector3(2.25, 3.2, -1.55), _mat_wall)
	# Hollow Ceiling Vent Shaft (4 walls + top cap + eerie inner vent light) & sliding steel seal hatch
	_box_mesh(office, Vector3(1.5, 0.16, 0.12), Vector3(0, 3.15, -2.2), _mat_hazard)
	_box_mesh(office, Vector3(1.5, 0.16, 0.12), Vector3(0, 3.15, -0.9), _mat_hazard)
	_box_mesh(office, Vector3(1.5, 1.3, 0.12), Vector3(0, 3.85, -2.25), _mat_wall)
	_box_mesh(office, Vector3(1.5, 1.3, 0.12), Vector3(0, 3.85, -0.85), _mat_wall)
	_box_mesh(office, Vector3(0.12, 1.3, 1.4), Vector3(-0.75, 3.85, -1.55), _mat_wall)
	_box_mesh(office, Vector3(0.12, 1.3, 1.4), Vector3(0.75, 3.85, -1.55), _mat_wall)
	_box_mesh(office, Vector3(1.6, 0.14, 1.5), Vector3(0, 4.5, -1.55), _mat_wall)
	var vent_light := OmniLight3D.new()
	vent_light.position = Vector3(0.0, 3.95, -1.55)
	vent_light.light_color = Color(0.85, 0.35, 0.25)
	vent_light.light_energy = 1.4
	vent_light.omni_range = 3.2
	office.add_child(vent_light)
	vent_hatch_mesh = _box_mesh(office, Vector3(1.36, 0.10, 1.26), Vector3(0, 3.08, -2.85), _mat_steel)

	_box_mesh(office, Vector3(7.6, 3.2, 0.25), Vector3(0, 1.6, -3.7), _mat_wall)
	_box_mesh(office, Vector3(7.6, 3.2, 0.25), Vector3(0, 1.6, 2.2), _mat_wall)

	# Side walls with doorway cutouts (Doorway opening at z = -2.2 .. -0.4)
	for sx in [-3.7, 3.7]:
		_box_mesh(office, Vector3(0.25, 3.2, 1.6), Vector3(sx, 1.6, -3.0), _mat_wall)
		_box_mesh(office, Vector3(0.25, 3.2, 2.8), Vector3(sx, 1.6, 0.9), _mat_wall)
		_box_mesh(office, Vector3(0.25, 0.7, 1.8), Vector3(sx, 2.85, -1.3), _mat_wall)
		# Doorway steel frame + hazard trim
		_box_mesh(office, Vector3(0.32, 2.55, 0.14), Vector3(sx, 1.28, -2.15), _mat_steel)
		_box_mesh(office, Vector3(0.32, 2.55, 0.14), Vector3(sx, 1.28, -0.45), _mat_steel)
		_box_mesh(office, Vector3(0.32, 0.16, 1.84), Vector3(sx, 2.55, -1.3), _mat_hazard)

	# Left & Right Hallway Extensions (z = -1.3, extending out along -X and +X)
	for side_dir: float in [-1.0, 1.0]:
		var hall_x: float = side_dir * 6.5
		_box_mesh(office, Vector3(5.6, 0.2, 2.4), Vector3(hall_x, -0.1, -1.3), _mat_floor)
		_box_mesh(office, Vector3(5.6, 0.2, 2.4), Vector3(hall_x, 2.9, -1.3), _mat_wall)
		_box_mesh(office, Vector3(5.6, 3.0, 0.2), Vector3(hall_x, 1.4, -2.4), _mat_wall)
		_box_mesh(office, Vector3(5.6, 3.0, 0.2), Vector3(hall_x, 1.4, -0.2), _mat_wall)
		_box_mesh(office, Vector3(0.2, 3.0, 2.4), Vector3(side_dir * 9.3, 1.4, -1.3), _mat_wall)

	# Animated Blast Doors
	left_door_mesh = _box_mesh(office, Vector3(0.16, 2.6, 1.66), Vector3(-3.7, 3.75, -1.3), _mat_steel)
	right_door_mesh = _box_mesh(office, Vector3(0.16, 2.6, 1.66), Vector3(3.7, 3.75, -1.3), _mat_steel)

	# Security Desk & Twin Monitors
	_box_mesh(office, Vector3(3.2, 0.12, 1.1), Vector3(0, 0.85, -2.35), _mat_steel)
	_box_mesh(office, Vector3(0.15, 0.85, 0.9), Vector3(-1.4, 0.42, -2.35), _mat_wall)
	_box_mesh(office, Vector3(0.15, 0.85, 0.9), Vector3(1.4, 0.42, -2.35), _mat_wall)

	var scr_mat := _emissive_mat(Color(0.18, 0.72, 0.70), 1.4)
	_box_mesh(office, Vector3(0.82, 0.56, 0.35), Vector3(-0.65, 1.22, -2.45), _mat_wall)
	_box_mesh(office, Vector3(0.72, 0.44, 0.04), Vector3(-0.65, 1.22, -2.26), scr_mat)
	_box_mesh(office, Vector3(0.82, 0.56, 0.35), Vector3(0.65, 1.22, -2.45), _mat_wall)
	_box_mesh(office, Vector3(0.72, 0.44, 0.04), Vector3(0.65, 1.22, -2.26), scr_mat)

	# Spinning 3D Desk Fan
	_box_mesh(office, Vector3(0.22, 0.06, 0.22), Vector3(1.22, 0.94, -2.15), _mat_steel)
	_box_mesh(office, Vector3(0.06, 0.24, 0.06), Vector3(1.22, 1.08, -2.15), _mat_steel)
	_fan_blades = Node3D.new()
	_fan_blades.position = Vector3(1.22, 1.22, -2.10)
	office.add_child(_fan_blades)
	_box_mesh(_fan_blades, Vector3(0.32, 0.05, 0.02), Vector3.ZERO, _mat_steel)
	_box_mesh(_fan_blades, Vector3(0.05, 0.32, 0.02), Vector3.ZERO, _mat_steel)

	# Desk Keyboard, Mug, & Hanging Ceiling Cables for lived-in 3D realism
	_box_mesh(office, Vector3(0.75, 0.03, 0.24), Vector3(0.0, 0.92, -2.02), _mat_wall)
	_cyl_mesh(office, 0.065, 0.14, Vector3(-1.18, 0.98, -2.08), _mat(Color(0.55, 0.14, 0.16), 0.15, 0.35))
	var cable_mat := _mat(Color(0.04, 0.045, 0.055), 0.2, 0.8)
	for cx in [-2.6, -2.2, 2.3, 2.7]:
		var c := _cyl_mesh(office, 0.022, 1.15, Vector3(cx, 2.68, -2.75), cable_mat)
		c.rotation.z = cx * 0.04
	# Overhead fluorescent light tubes flanking left & right (keeps Ceiling Vent Shaft completely clear!)
	_box_mesh(office, Vector3(1.3, 0.08, 0.20), Vector3(-2.1, 3.06, -1.55), _emissive_mat(Color(0.72, 0.94, 0.96), 2.0))
	_box_mesh(office, Vector3(1.3, 0.08, 0.20), Vector3(2.1, 3.06, -1.55), _emissive_mat(Color(0.72, 0.94, 0.96), 2.0))

	# Clickable 3D Door & Light Panels
	_left_door_btn_mesh = _create_3d_button(office, "btn_left_door", Vector3(-3.50, 1.50, -0.25), Color(0.15, 0.85, 0.35))
	_left_light_btn_mesh = _create_3d_button(office, "btn_left_light", Vector3(-3.50, 1.18, -0.25), Color(0.25, 0.28, 0.32))
	_right_door_btn_mesh = _create_3d_button(office, "btn_right_door", Vector3(3.50, 1.50, -0.25), Color(0.15, 0.85, 0.35))
	_right_light_btn_mesh = _create_3d_button(office, "btn_right_light", Vector3(3.50, 1.18, -0.25), Color(0.25, 0.28, 0.32))
	_vent_btn_mesh = _create_3d_button(office, "btn_vent_seal", Vector3(0.0, 0.96, -1.85), Color(0.25, 0.72, 0.88))

	# Overhead industrial ceiling pipes for SSAO depth
	for py in [2.95, 2.78]:
		var pipe := _cyl_mesh(office, 0.055, 7.2, Vector3(0.0, py, -3.45), _mat_steel)
		pipe.rotation.z = PI * 0.5

	# Office & Hallway Lights (Focused Volumetric Spotlight + Soft Ambient Fill)
	office_lamp = SpotLight3D.new()
	office_lamp.position = Vector3(0, 2.95, -1.65)
	office_lamp.light_color = Color(0.75, 0.94, 0.98)
	office_lamp.light_energy = 4.2
	office_lamp.spot_range = 7.2
	office_lamp.spot_angle = 58.0
	office_lamp.light_volumetric_fog_energy = 1.6
	office_lamp.shadow_enabled = not OS.has_feature("web")
	office.add_child(office_lamp)
	office_lamp.look_at(Vector3(0, 0.8, -2.2), Vector3.UP)

	office_fill = OmniLight3D.new()
	office_fill.position = Vector3(0, 2.1, -0.5)
	office_fill.light_color = Color(0.28, 0.55, 0.62)
	office_fill.light_energy = 0.55
	office_fill.omni_range = 6.5
	office.add_child(office_fill)

	# Overhead crimson emergency beacon (pulses gently normally, flashes urgently on threat/blackout!)
	emergency_light = OmniLight3D.new()
	emergency_light.position = Vector3(0.0, 2.95, -0.35)
	emergency_light.light_color = Color(1.0, 0.14, 0.14)
	emergency_light.light_energy = 0.25
	emergency_light.omni_range = 8.5
	emergency_light.light_volumetric_fog_energy = 1.8
	office.add_child(emergency_light)

	blackout_light = OmniLight3D.new()
	blackout_light.position = Vector3(0, 2.6, -1.2)
	blackout_light.light_color = Color(0.95, 0.15, 0.15)
	blackout_light.light_energy = 0.0
	blackout_light.omni_range = 6.0
	office.add_child(blackout_light)

	left_light = SpotLight3D.new()
	left_light.position = Vector3(-3.0, 1.85, -1.3)
	left_light.light_color = Color(0.78, 0.94, 1.0)
	left_light.spot_range = 9.5
	left_light.spot_angle = 40.0
	left_light.light_volumetric_fog_energy = 2.8
	left_light.light_energy = 0.0
	left_light.shadow_enabled = not _is_web
	office.add_child(left_light)
	left_light.look_at(Vector3(-6.2, 1.1, -1.3), Vector3.UP)

	right_light = SpotLight3D.new()
	right_light.position = Vector3(3.0, 1.85, -1.3)
	right_light.light_color = Color(0.78, 0.94, 1.0)
	right_light.spot_range = 9.5
	right_light.spot_angle = 40.0
	right_light.light_volumetric_fog_energy = 2.8
	right_light.light_energy = 0.0
	right_light.shadow_enabled = not _is_web
	office.add_child(right_light)
	right_light.look_at(Vector3(6.2, 1.1, -1.3), Vector3.UP)

	# Doorway & overhead vent entity transforms
	_entity_spots["LEFT_DOOR"] = _entity_look_xform(Vector3(-4.85, 0.0, -1.3), Vector3(0.0, 0.0, -0.5))
	_entity_spots["RIGHT_DOOR"] = _entity_look_xform(Vector3(4.85, 0.0, -1.3), Vector3(0.0, 0.0, -0.5))
	_entity_spots["OVERHEAD_VENT"] = _entity_look_xform(Vector3(0.0, 1.65, -1.55), Vector3(0.0, 1.48, 0.55))


func _create_3d_button(parent: Node, btn_name: String, pos: Vector3, initial_col: Color) -> MeshInstance3D:
	var area := Area3D.new()
	area.name = btn_name
	area.position = pos
	parent.add_child(area)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.24, 0.24, 0.24)
	col.shape = shape
	area.add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.20, 0.20)
	mi.mesh = bm
	mi.material_override = _emissive_mat(initial_col, 1.5)
	area.add_child(mi)
	return mi


func _build_cameras_and_rooms() -> void:
	# 1. CAM_01: Cryo Containment (0, 0, -24)
	_build_room_shell("CAM_01", Vector3(0, 0, -24), Vector3(8, 3.8, 8), Color(0.25, 0.88, 0.95), Vector3(-3.3, 3.2, 3.3))
	var cryo_root := get_node("Room_CAM_01")
	for i in 3:
		var px := -1.8 + i * 1.8
		_box_mesh(cryo_root, Vector3(0.95, 2.3, 0.95), Vector3(px, 1.15, -2.4), _mat_glass)
		_box_mesh(cryo_root, Vector3(1.1, 0.28, 1.1), Vector3(px, 2.4, -2.4), _mat_steel)
		_box_mesh(cryo_root, Vector3(1.1, 0.28, 1.1), Vector3(px, 0.14, -2.4), _mat_steel)
	_entity_spots["CAM_01"] = _entity_look_xform(Vector3(0.0, 0.0, -24.4), Vector3(-3.3, 0.0, -20.7))

	# 2. CAM_02: Bio-Lab Corridor (-18, 0, -24)
	_build_room_shell("CAM_02", Vector3(-18, 0, -24), Vector3(5.5, 3.6, 9.5), Color(0.25, 0.95, 0.55), Vector3(-1.9, 3.0, 3.9))
	var bio_root := get_node("Room_CAM_02")
	var bio_mat := _emissive_mat(Color(0.2, 0.85, 0.45), 0.7)
	for i in 3:
		_cyl_mesh(bio_root, 0.48, 2.2, Vector3(-1.6, 1.2, -3.0 + i * 2.2), bio_mat)
		_box_mesh(bio_root, Vector3(1.1, 0.25, 1.1), Vector3(-1.6, 2.4, -3.0 + i * 2.2), _mat_steel)
	_entity_spots["CAM_02"] = _entity_look_xform(Vector3(-17.8, 0.0, -24.5), Vector3(-19.9, 0.0, -20.1))

	# 3. CAM_03: Server Core (18, 0, -24)
	_build_room_shell("CAM_03", Vector3(18, 0, -24), Vector3(8.5, 3.8, 8.5), Color(0.35, 0.75, 1.0), Vector3(3.5, 3.2, 3.5))
	var srv_root := get_node("Room_CAM_03")
	var led_mat := _emissive_mat(Color(0.25, 0.75, 1.0), 2.5)
	for rx in [-2.4, 2.4]:
		for rz in [-2.2, 0.0, 2.2]:
			_box_mesh(srv_root, Vector3(1.0, 2.5, 1.3), Vector3(rx, 1.25, rz), _mat_steel)
			_box_mesh(srv_root, Vector3(0.05, 0.08, 0.4), Vector3(rx + (-0.52 if rx > 0 else 0.52), 1.8, rz), led_mat)
	_entity_spots["CAM_03"] = _entity_look_xform(Vector3(18.0, 0.0, -24.2), Vector3(21.5, 0.0, -20.5))

	# 4. CAM_04: West Airlock Hall (-18, 0, -42)
	_build_room_shell("CAM_04", Vector3(-18, 0, -42), Vector3(4.6, 3.4, 9.5), Color(0.95, 0.62, 0.25), Vector3(-1.6, 2.8, 3.8))
	var west_root := get_node("Room_CAM_04")
	_box_mesh(west_root, Vector3(2.4, 2.6, 0.3), Vector3(0, 1.3, -4.3), _mat_steel)
	_box_mesh(west_root, Vector3(2.6, 0.22, 0.35), Vector3(0, 2.6, -4.3), _mat_hazard)
	_entity_spots["CAM_04"] = _entity_look_xform(Vector3(-18.0, 0.0, -42.5), Vector3(-19.6, 0.0, -38.2))

	# 5. CAM_05: East Ventilation (18, 0, -42)
	_build_room_shell("CAM_05", Vector3(18, 0, -42), Vector3(4.6, 3.4, 9.5), Color(0.95, 0.45, 0.40), Vector3(1.6, 2.8, 3.8))
	var east_root := get_node("Room_CAM_05")
	_exhaust_fan = Node3D.new()
	_exhaust_fan.position = Vector3(0, 1.8, -4.2)
	east_root.add_child(_exhaust_fan)
	for b in 3:
		var blade := _box_mesh(_exhaust_fan, Vector3(2.3, 0.24, 0.08), Vector3.ZERO, _mat_steel)
		blade.rotation.z = float(b) * PI / 3.0
	_entity_spots["CAM_05"] = _entity_look_xform(Vector3(18.0, 0.0, -42.5), Vector3(19.6, 0.0, -38.2))

	# 6. CAM_06: Power Substation (0, 0, -42)
	_build_room_shell("CAM_06", Vector3(0, 0, -42), Vector3(8.5, 4.0, 8.5), Color(1.0, 0.82, 0.22), Vector3(-3.4, 3.3, 3.4))
	var sub_root := get_node("Room_CAM_06")
	for sx in [-2.0, 2.0]:
		_box_mesh(sub_root, Vector3(1.4, 1.9, 1.4), Vector3(sx, 0.95, -1.6), _mat_steel)
		_cyl_mesh(sub_root, 0.42, 1.4, Vector3(sx, 2.5, -1.6), _mat_copper)
	_entity_spots["CAM_06"] = _entity_look_xform(Vector3(0.0, 0.0, -42.2), Vector3(-3.4, 0.0, -38.6))

	# 7. CAM_07: Deep Containment Vault (0, 0, -64) — Farthest Spawn Room (fits all 3 entities!)
	_build_room_shell("CAM_07", Vector3(0, 0, -64), Vector3(10.5, 4.4, 9.0), Color(0.55, 0.76, 1.0), Vector3(0.0, 3.4, 3.9))
	var vault_root := get_node("Room_CAM_07")
	var v_cyan := _emissive_mat(Color(0.24, 0.86, 1.0), 1.6)
	var v_warn := _emissive_mat(Color(1.0, 0.24, 0.18), 2.0)
	# Heavy structural pillars, overhead gantry beam & blast vault header
	for px in [-3.6, 3.6]:
		_box_mesh(vault_root, Vector3(0.95, 4.4, 0.95), Vector3(px, 2.2, -3.1), _mat_steel)
		_box_mesh(vault_root, Vector3(1.12, 0.24, 1.12), Vector3(px, 0.12, -3.1), _mat_hazard)
		_box_mesh(vault_root, Vector3(0.18, 0.65, 0.12), Vector3(px, 3.2, -2.58), v_warn)
		# Heavy side wall conduit pipes
		_cyl_mesh(vault_root, 0.14, 7.8, Vector3(px * 1.38, 2.9, 0.0), _mat_copper).rotation.x = PI * 0.5
		_cyl_mesh(vault_root, 0.10, 7.8, Vector3(px * 1.38, 2.5, 0.0), _mat_steel).rotation.x = PI * 0.5
	_box_mesh(vault_root, Vector3(8.4, 0.36, 0.75), Vector3(0.0, 3.85, -3.1), _mat_steel)
	_box_mesh(vault_root, Vector3(6.2, 0.26, 0.45), Vector3(0.0, 3.62, -4.15), _mat_hazard)
	# Recessed circular blast vault door behind the pods
	_box_mesh(vault_root, Vector3(4.8, 3.3, 0.26), Vector3(0.0, 1.65, -4.28), _mat_steel)
	var v_wheel := _cyl_mesh(vault_root, 0.72, 0.18, Vector3(0.0, 1.65, -4.08), _mat_copper)
	v_wheel.rotation.x = PI * 0.5
	# 3 Breached Containment Stasis Pods (entity spawn origins!)
	for pod_x in [-1.85, 0.0, 1.85]:
		_cyl_mesh(vault_root, 0.62, 0.24, Vector3(pod_x, 0.12, -3.05), _mat_steel)
		_cyl_mesh(vault_root, 0.58, 0.08, Vector3(pod_x, 0.26, -3.05), v_cyan)
		_cyl_mesh(vault_root, 0.50, 2.15, Vector3(pod_x, 1.35, -3.05), _mat_glass)
		_cyl_mesh(vault_root, 0.62, 0.26, Vector3(pod_x, 2.52, -3.05), _mat_steel)
		_cyl_mesh(vault_root, 0.16, 1.05, Vector3(pod_x, 3.16, -3.05), _mat_copper)
	# Side containment crates & warning consoles (clear of center spawn row)
	_box_mesh(vault_root, Vector3(1.15, 0.85, 0.95), Vector3(-4.35, 0.42, 0.6), _mat_steel)
	_box_mesh(vault_root, Vector3(0.85, 0.62, 0.75), Vector3(-4.35, 1.16, 0.45), _mat_hazard)
	_box_mesh(vault_root, Vector3(1.05, 1.25, 0.72), Vector3(4.35, 0.62, -0.4), _mat_steel)
	_box_mesh(vault_root, Vector3(0.06, 0.42, 0.54), Vector3(3.80, 1.02, -0.4), v_cyan)
	_box_mesh(vault_root, Vector3(5.8, 0.08, 0.14), Vector3(0.0, 4.26, -1.2), _emissive_mat(Color(0.68, 0.90, 1.0), 1.8))
	_entity_spots["CAM_07"] = _entity_look_xform(Vector3(-0.9, 0.0, -64.8), Vector3(0.0, 0.0, -60.1))

	# 8. CAM_08: West Quarantine Wing (-20, 0, -64)
	_build_room_shell("CAM_08", Vector3(-20, 0, -64), Vector3(7.5, 3.8, 8.5), Color(0.30, 0.92, 0.78), Vector3(-2.9, 3.1, 3.4))
	var q_root := get_node("Room_CAM_08")
	var q_glass := _emissive_mat(Color(0.20, 0.78, 0.68), 0.75)
	var q_alert := _emissive_mat(Color(0.95, 0.25, 0.22), 1.8)
	# Framed glass isolation booths + decontamination tables + status headers
	for i in 2:
		var bx := -1.55 + i * 3.1
		_box_mesh(q_root, Vector3(0.14, 2.8, 2.9), Vector3(bx, 1.4, -1.3), _mat_glass)
		_box_mesh(q_root, Vector3(0.24, 0.18, 3.05), Vector3(bx, 2.82, -1.3), _mat_steel)
		_box_mesh(q_root, Vector3(0.24, 0.18, 3.05), Vector3(bx, 0.09, -1.3), _mat_hazard)
		for fz in [-2.75, 0.15]:
			_box_mesh(q_root, Vector3(0.22, 2.85, 0.18), Vector3(bx, 1.42, fz), _mat_steel)
		# Medical examination bed/table
		_box_mesh(q_root, Vector3(0.92, 0.14, 2.05), Vector3(bx, 0.88, -1.3), q_glass)
		for lx in [-0.36, 0.36]:
			for lz in [-2.1, -0.5]:
				_cyl_mesh(q_root, 0.04, 0.82, Vector3(bx + lx, 0.41, lz), _mat_steel)
		# Quarantine status light bar above each booth
		_box_mesh(q_root, Vector3(0.75, 0.14, 0.12), Vector3(bx, 3.05, -2.75), q_alert if i == 1 else q_glass)
	# Bio-hazard waste drums, medical cabinet & wall decon shower pipes
	for dx in [-2.85, -2.35]:
		_cyl_mesh(q_root, 0.28, 0.88, Vector3(dx, 0.44, -3.55), _mat_hazard)
	_box_mesh(q_root, Vector3(1.4, 1.8, 0.55), Vector3(2.45, 0.9, -3.82), _mat_steel)
	_box_mesh(q_root, Vector3(1.1, 0.08, 0.06), Vector3(2.45, 1.45, -3.52), q_glass)
	var shower_pipe := _cyl_mesh(q_root, 0.06, 2.9, Vector3(0.0, 1.45, -4.02), _mat_copper)
	_cyl_mesh(q_root, 0.24, 0.10, Vector3(0.0, 2.88, -3.65), _mat_steel)
	shower_pipe.rotation.z = 0.0
	# Floor quarantine zone hazard border + ceiling light strip
	_box_mesh(q_root, Vector3(7.2, 0.03, 0.22), Vector3(0.0, 0.02, 1.45), _mat_hazard)
	_box_mesh(q_root, Vector3(3.6, 0.08, 0.16), Vector3(0.0, 3.68, -0.8), _emissive_mat(Color(0.55, 0.96, 0.86), 1.7))
	_entity_spots["CAM_08"] = _entity_look_xform(Vector3(-20.0, 0.0, -64.5), Vector3(-22.9, 0.0, -60.6))

	# 9. CAM_09: East Reactor Bay (20, 0, -64)
	_build_room_shell("CAM_09", Vector3(20, 0, -64), Vector3(8.5, 4.2, 8.5), Color(1.0, 0.50, 0.24), Vector3(3.3, 3.3, 3.4))
	var rx_root := get_node("Room_CAM_09")
	var rx_glow := _emissive_mat(Color(1.0, 0.42, 0.14), 2.3)
	# Central heavy reactor core + collar rings + 4 vertical cooling fins
	_cyl_mesh(rx_root, 1.55, 0.28, Vector3(0.0, 0.14, -2.0), _mat_hazard)
	_cyl_mesh(rx_root, 1.15, 3.9, Vector3(0.0, 2.0, -2.0), _mat_copper)
	for ry in [0.95, 2.05, 3.15]:
		_cyl_mesh(rx_root, 1.42, 0.22, Vector3(0.0, ry, -2.0), rx_glow)
	for fin_i in 4:
		var ang := float(fin_i) * PI * 0.5 + PI * 0.25
		var fin := _box_mesh(rx_root, Vector3(0.20, 3.6, 0.52), Vector3(cos(ang) * 1.24, 1.95, -2.0 + sin(ang) * 1.24), _mat_steel)
		fin.rotation.y = -ang + PI * 0.5
	# Twin side coolant drums + overhead feeder pipes connecting into core
	for sx in [-3.1, 3.1]:
		_cyl_mesh(rx_root, 0.68, 2.35, Vector3(sx, 1.18, -2.35), _mat_steel)
		_cyl_mesh(rx_root, 0.72, 0.18, Vector3(sx, 2.35, -2.35), _mat_hazard)
		var feed := _cyl_mesh(rx_root, 0.16, 2.75, Vector3(sx * 0.55, 3.45, -2.18), _mat_copper)
		feed.rotation.z = PI * 0.5
		_cyl_mesh(rx_root, 0.16, 1.25, Vector3(sx, 2.95, -2.35), _mat_copper)
	# Reactor diagnostic control console (front-left corner, clear of camera & entity)
	_box_mesh(rx_root, Vector3(1.65, 0.92, 0.72), Vector3(-2.65, 0.46, 1.55), _mat_steel)
	var r_scr := _box_mesh(rx_root, Vector3(1.42, 0.48, 0.08), Vector3(-2.65, 1.12, 1.38), rx_glow)
	r_scr.rotation.x = -0.35
	# Safety floor bollards & overhead gantry ring strip
	for bx in [-1.85, 1.85]:
		_cyl_mesh(rx_root, 0.09, 0.85, Vector3(bx, 0.42, -0.35), _mat_hazard)
	_box_mesh(rx_root, Vector3(3.75, 0.06, 0.08), Vector3(0.0, 0.78, -0.35), _mat_steel)
	_box_mesh(rx_root, Vector3(4.6, 0.08, 0.14), Vector3(0.0, 4.06, -0.6), _emissive_mat(Color(1.0, 0.62, 0.30), 1.6))
	_entity_spots["CAM_09"] = _entity_look_xform(Vector3(20.0, 0.0, -63.0), Vector3(23.3, 0.0, -60.6))

	# 10. CAM_10: Upper Duct Relay (38, 0, -42)
	_build_room_shell("CAM_10", Vector3(38, 0, -42), Vector3(6.8, 3.8, 8.2), Color(0.96, 0.76, 0.30), Vector3(2.6, 3.0, 3.4))
	var dr_root := get_node("Room_CAM_10")
	var dr_amber := _emissive_mat(Color(1.0, 0.74, 0.24), 1.9)
	var dr_ok := _emissive_mat(Color(0.28, 0.94, 0.56), 2.0)
	# Heavy overhead ducts + steel flange collar rings + vertical drop chutes
	for dx in [-1.8, 1.8]:
		var dpipe := _cyl_mesh(dr_root, 0.38, 7.8, Vector3(dx, 2.85, 0.0), _mat_steel)
		dpipe.rotation.x = PI * 0.5
		for rz in [-2.6, -0.8, 1.0, 2.6]:
			var collar := _cyl_mesh(dr_root, 0.45, 0.16, Vector3(dx, 2.85, rz), _mat_copper)
			collar.rotation.x = PI * 0.5
		_cyl_mesh(dr_root, 0.24, 1.05, Vector3(dx, 3.35, -3.1), _mat_steel)
	# Large rear exhaust intake grille with horizontal louvre slats
	_box_mesh(dr_root, Vector3(2.55, 1.65, 0.24), Vector3(0.0, 2.45, -3.92), _mat_steel)
	_box_mesh(dr_root, Vector3(2.75, 0.18, 0.30), Vector3(0.0, 3.32, -3.86), _mat_hazard)
	for ly in [1.95, 2.25, 2.55, 2.85]:
		_box_mesh(dr_root, Vector3(2.25, 0.08, 0.30), Vector3(0.0, ly, -3.84), _mat_wall)
	_box_mesh(dr_root, Vector3(1.8, 0.10, 0.12), Vector3(0.0, 3.50, -3.82), dr_amber)
	# Relay electrical cabinet + indicator LEDs + maintenance ladder on left wall
	_box_mesh(dr_root, Vector3(0.95, 1.95, 0.55), Vector3(-2.68, 0.98, -2.55), _mat_steel)
	_box_mesh(dr_root, Vector3(0.18, 0.08, 0.06), Vector3(-2.45, 1.55, -2.26), dr_ok)
	_box_mesh(dr_root, Vector3(0.18, 0.08, 0.06), Vector3(-2.82, 1.55, -2.26), dr_amber)
	# Stacked industrial supply crates
	_box_mesh(dr_root, Vector3(1.05, 0.85, 1.05), Vector3(-2.55, 0.42, 0.95), _mat_steel)
	_box_mesh(dr_root, Vector3(0.75, 0.65, 0.75), Vector3(-2.55, 1.18, 0.95), _mat_hazard)
	_box_mesh(dr_root, Vector3(0.92, 0.72, 0.92), Vector3(2.55, 0.36, -2.45), _mat_copper)
	# Steel maintenance ladder climbing up toward right overhead duct
	for lx in [2.72, 3.16]:
		_cyl_mesh(dr_root, 0.032, 3.25, Vector3(lx, 1.62, -0.95), _mat_steel)
	for step_i in 7:
		_box_mesh(dr_root, Vector3(0.46, 0.04, 0.05), Vector3(2.94, 0.42 + float(step_i) * 0.40, -0.95), _mat_steel)
	_entity_spots["CAM_10"] = _entity_look_xform(Vector3(38.0, 0.0, -42.5), Vector3(40.6, 0.0, -38.6))

	# 11. VENT_02: Outer Vent Duct (-38, 0, -24) — connects CAM_10 / CAM_05 -> Gate V2-V1 -> VENT_01
	_build_vent_duct("VENT_02", Vector3(-38, 0, -24), Color(0.96, 0.65, 0.28), true)
	# 12. VENT_01: Mid Vent Junction (-38, 0, -42) — connects Gate V2-V1 -> VENT_01 -> OVERHEAD_VENT
	_build_vent_duct("VENT_01", Vector3(-38, 0, -42), Color(0.98, 0.45, 0.24), false)


func _build_vent_duct(room_id: String, center: Vector3, light_col: Color, is_outer: bool) -> void:
	_build_room_shell(room_id, center, Vector3(3.2, 2.4, 8.6), light_col, Vector3(0.0, 1.35, 3.85))
	var root := get_node("Room_%s" % room_id)
	var v_strip := _emissive_mat(Color(1.0, 0.42, 0.16) if not is_outer else Color(0.96, 0.68, 0.24), 1.6)
	# Industrial duct ribs, side conduit pipes, & dim maintenance marker strips
	for rz in [-3.0, -1.0, 1.0, 3.0]:
		_box_mesh(root, Vector3(3.15, 0.14, 0.18), Vector3(0.0, 2.30, rz), _mat_steel)
		_box_mesh(root, Vector3(0.14, 2.35, 0.18), Vector3(-1.50, 1.2, rz), _mat_steel)
		_box_mesh(root, Vector3(0.14, 2.35, 0.18), Vector3(1.50, 1.2, rz), _mat_steel)
		# Floor bolted steel seam ribs
		_box_mesh(root, Vector3(2.96, 0.04, 0.12), Vector3(0.0, 0.02, rz), _mat_steel)
	for sx in [-1.42, 1.42]:
		var side_pipe := _cyl_mesh(root, 0.075, 8.2, Vector3(sx, 0.45, 0.0), _mat_copper)
		side_pipe.rotation.x = PI * 0.5
		_box_mesh(root, Vector3(0.06, 0.08, 6.2), Vector3(sx * 0.99, 1.85, 0.0), v_strip)
	# Overhead grating slats along duct ceiling
	for gz in [-2.0, 0.0, 2.0]:
		_box_mesh(root, Vector3(1.85, 0.06, 0.14), Vector3(0.0, 2.36, gz), _mat_steel)
	_box_mesh(root, Vector3(3.1, 0.22, 0.22), Vector3(0.0, 2.25, -3.55), _mat_hazard)
	_box_mesh(root, Vector3(3.1, 0.10, 0.18), Vector3(0.0, 0.05, -3.55), _mat_hazard)
	if is_outer:
		# Rear intake louver bars behind Gate V2-V1 so VENT_02 looks like the outer duct
		for by in [0.55, 1.0, 1.45, 1.9]:
			_box_mesh(root, Vector3(2.85, 0.10, 0.12), Vector3(0.0, by, -4.10), _mat_steel)
	else:
		# Hazard ceiling hatch frame in VENT_01 leading straight into player's Overhead Vent
		_box_mesh(root, Vector3(1.65, 0.12, 1.65), Vector3(0.0, 2.32, 0.85), _mat_hazard)
		_box_mesh(root, Vector3(1.25, 0.10, 1.25), Vector3(0.0, 2.36, 0.85), _mat_wall)

	# Animated steel damper bulkhead (slides down when Vent Gate V2↔V1 is sealed!)
	var gate := _box_mesh(root, Vector3(2.96, 2.15, 0.16), Vector3(0.0, 2.85, -3.55), _mat_steel)
	if is_outer:
		_vent_gate_v2_mesh = gate
	else:
		_vent_gate_v1_mesh = gate
	_entity_spots[room_id] = _entity_look_xform(center + Vector3(0.0, 0.0, -1.2), center + Vector3(0.0, 0.0, 3.85))


func _build_room_shell(room_id: String, center: Vector3, sz: Vector3, light_col: Color, cam_local: Vector3) -> void:
	var root := Node3D.new()
	root.name = "Room_%s" % room_id
	root.position = center
	add_child(root)

	_box_mesh(root, Vector3(sz.x, 0.2, sz.z), Vector3(0, -0.1, 0), _mat_floor)
	_box_mesh(root, Vector3(sz.x, 0.2, sz.z), Vector3(0, sz.y + 0.1, 0), _mat_wall)
	_box_mesh(root, Vector3(sz.x, sz.y, 0.2), Vector3(0, sz.y * 0.5, -sz.z * 0.5), _mat_wall)
	_box_mesh(root, Vector3(sz.x, sz.y, 0.2), Vector3(0, sz.y * 0.5, sz.z * 0.5), _mat_wall)
	_box_mesh(root, Vector3(0.2, sz.y, sz.z), Vector3(-sz.x * 0.5, sz.y * 0.5, 0), _mat_wall)
	_box_mesh(root, Vector3(0.2, sz.y, sz.z), Vector3(sz.x * 0.5, sz.y * 0.5, 0), _mat_wall)

	var light := OmniLight3D.new()
	light.position = Vector3(0, sz.y - 0.5, 0)
	light.light_color = light_col
	light.light_energy = 3.2
	light.omni_range = 10.5
	# OmniLight3D shadows render 6 cube faces per light (36 extra passes for 6 rooms!) — disable on WebGL2!
	light.shadow_enabled = not _is_web
	root.add_child(light)
	_room_lights[room_id] = light
	_room_nodes[room_id] = root

	_cam_mounts[room_id] = _look_xform(center + cam_local, center + Vector3(0, 1.1, -0.5))


func _look_xform(from_pos: Vector3, target_pos: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(target_pos - from_pos, Vector3.UP), from_pos)


func _entity_look_xform(from_pos: Vector3, target_pos: Vector3) -> Transform3D:
	# Entities face +Z, so orient -Z away from target_pos.
	return Transform3D(Basis.looking_at(from_pos - target_pos, Vector3.UP), from_pos)


func _box_mesh(parent: Node, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _cyl_mesh(parent: Node, r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	mi.mesh = cm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _mat(
	col: Color,
	metal: float,
	rough: float,
	tex: Texture2D = null,
	uv_scale: Vector3 = Vector3.ONE,
	normal_tex: Texture2D = null,
	rough_tex: Texture2D = null,
	normal_scale: float = 1.0
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	if tex:
		m.albedo_texture = tex
		m.uv1_scale = uv_scale
	if normal_tex:
		m.normal_enabled = true
		m.normal_texture = normal_tex
		m.normal_scale = normal_scale
	if rough_tex:
		m.roughness_texture = rough_tex
	return m


func _height_to_normal(heights: PackedFloat32Array, sz: int, strength: float) -> ImageTexture:
	var n_img := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	for y in sz:
		var ym := (y - 1 + sz) % sz
		var yp := (y + 1) % sz
		for x in sz:
			var xm := (x - 1 + sz) % sz
			var xp := (x + 1) % sz
			var dx := (heights[y * sz + xp] - heights[y * sz + xm]) * strength
			var dy := (heights[yp * sz + x] - heights[ym * sz + x]) * strength
			var n := Vector3(-dx, -dy, 1.0).normalized()
			n_img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	n_img.generate_mipmaps()
	return ImageTexture.create_from_image(n_img)


func _gen_panel_maps(c_light: Color, c_seam: Color, sz: int) -> Dictionary:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var r_img := Image.create(sz, sz, false, Image.FORMAT_L8)
	var h := PackedFloat32Array()
	h.resize(sz * sz)
	for y in sz:
		for x in sz:
			var seam := (x < 5 or y < 5 or x > sz - 6 or y > sz - 6)
			var rivet := ((x == 14 or x == sz - 15) and (y % 48 < 4))
			var grit := randf_range(-0.025, 0.025)
			var c := (c_seam if seam else c_light) + Color(grit, grit, grit)
			img.set_pixel(x, y, c.clamp())
			var hv := 0.1 if seam else (0.95 if rivet else 0.65 + grit)
			h[y * sz + x] = hv
			var rv := 0.72 if seam else clampf(0.36 + grit * 2.0, 0.2, 0.8)
			r_img.set_pixel(x, y, Color(rv, rv, rv))
	img.generate_mipmaps()
	r_img.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(img),
		"normal": _height_to_normal(h, sz, 2.2),
		"rough": ImageTexture.create_from_image(r_img),
	}


func _gen_grunge_maps(base: Color, sz: int) -> Dictionary:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var r_img := Image.create(sz, sz, false, Image.FORMAT_L8)
	var h := PackedFloat32Array()
	h.resize(sz * sz)
	for y in sz:
		for x in sz:
			var streak := sin(float(x) * 0.08) * 0.02 + sin(float(y) * 0.14) * 0.015
			var n := randf_range(-0.03, 0.03) + streak
			img.set_pixel(x, y, (base + Color(n, n, n)).clamp())
			h[y * sz + x] = 0.5 + n * 4.0
			var rv := clampf(0.78 - streak * 4.0, 0.45, 0.95)
			r_img.set_pixel(x, y, Color(rv, rv, rv))
	img.generate_mipmaps()
	r_img.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(img),
		"normal": _height_to_normal(h, sz, 1.8),
		"rough": ImageTexture.create_from_image(r_img),
	}


func _gen_wet_grate_maps(sz: int) -> Dictionary:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var r_img := Image.create(sz, sz, false, Image.FORMAT_L8)
	var h := PackedFloat32Array()
	h.resize(sz * sz)
	for y in sz:
		for x in sz:
			var gx := x % 32
			var gy := y % 32
			var bar := (gx < 5 or gy < 5)
			# Procedural water puddle patches on floor grates
			var puddle_wave := sin(float(x) * 0.045) * cos(float(y) * 0.045) + 0.35 * sin(float(x + y) * 0.07)
			var is_wet := puddle_wave > 0.42
			var base := Color(0.14, 0.16, 0.19) if bar else Color(0.03, 0.038, 0.048)
			if is_wet:
				base = base * 0.65 + Color(0.01, 0.02, 0.025)
			var n := randf_range(-0.015, 0.015)
			img.set_pixel(x, y, (base + Color(n, n, n)).clamp())
			h[y * sz + x] = 0.85 if bar else (0.25 if is_wet else 0.15)
			var rv := 0.08 if is_wet else (0.42 if bar else 0.72)
			r_img.set_pixel(x, y, Color(rv, rv, rv))
	img.generate_mipmaps()
	r_img.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(img),
		"normal": _height_to_normal(h, sz, 2.8),
		"rough": ImageTexture.create_from_image(r_img),
	}


func _gen_hazard_texture(sz: int) -> ImageTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	for y in sz:
		for x in sz:
			var stripe := ((x + y) / 24) % 2 == 0
			var c := Color(0.78, 0.56, 0.10) if stripe else Color(0.07, 0.07, 0.08)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _emissive_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m
