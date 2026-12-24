class_name EntityActor3D
extends Node3D
## 3D specimen entity with distinct appearances, hunting postures, and animations:
## - entity_001 (THE DISTORTED): unnaturally elongated limbs; slow sway patrol, frantic sprint chase
## - entity_002 (THE HOLLOW): faceless void-black silhouette; silent glide & darkness camouflage
## - entity_003 (THE MUTANT): multi-armed mutated creature; climbs & hangs upside-down from ceiling vent

var specimen_id: String = "entity_001"
var eye_color: Color = Color(1.0, 0.25, 0.25)
var anim_state: String = "patrol" # "patrol", "chase", "stealth", "ceiling", "jumpscare"
var is_exposed: bool = false

var _model_pivot: Node3D
var _head_pivot: Node3D
var _jaw_pivot: Node3D
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _eye_light: OmniLight3D
var _anim_player: AnimationPlayer
var _shadow_smoke: CPUParticles3D

static var _cached_detail_norm: NoiseTexture2D = null
static var _cached_detail_alb: NoiseTexture2D = null

var _time: float = 0.0
var _twitch_timer: float = 1.2
var _twitch_offset: Vector3 = Vector3.ZERO
var _is_web: bool = false


func setup(id: String, glow_col: Color) -> void:
	specimen_id = id
	eye_color = glow_col


func _ready() -> void:
	_is_web = OS.has_feature("web")
	_model_pivot = Node3D.new()
	add_child(_model_pivot)

	_eye_light = OmniLight3D.new()
	_eye_light.position = Vector3(0.0, 1.65, 0.45)
	_eye_light.light_color = eye_color
	_eye_light.light_energy = 0.0 if specimen_id == "entity_002" else 1.0
	_eye_light.omni_range = 2.4
	add_child(_eye_light)

	if specimen_id == "entity_002":
		_build_shadow_smoke_vfx()
	_load_or_build_model()


func set_behavior_state(new_state: String, exposed: bool = false) -> void:
	is_exposed = exposed
	if anim_state == new_state:
		return
	anim_state = new_state
	_sync_external_animation()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta

	# Horror head twitches (faster when chasing or jumpscaring, silent/still for HOLLOW)
	_twitch_timer -= delta
	if _twitch_timer <= 0.0:
		if anim_state == "jumpscare":
			_twitch_timer = 0.05
		elif anim_state == "chase":
			_twitch_timer = randf_range(0.14, 0.45)
		elif specimen_id == "entity_002":
			_twitch_timer = randf_range(1.8, 4.2)
		else:
			_twitch_timer = randf_range(0.55, 2.4)

		var mag := 0.08 if specimen_id == "entity_002" else (0.34 if anim_state == "chase" else 0.22)
		_twitch_offset = Vector3(randf_range(-mag, mag), randf_range(-mag, mag), randf_range(-mag * 1.3, mag * 1.3))
	_twitch_offset = _twitch_offset.lerp(Vector3.ZERO, minf(1.0, delta * 9.0))

	# Distinct per-entity animation handling
	if anim_state == "ceiling" or anim_state == "peep":
		# ENTITY-003 hangs upside-down peeking/scrambling from the overhead ceiling vent!
		var base_y := 2.02 if anim_state == "peep" else 2.15
		_model_pivot.position = Vector3(sin(_time * 1.4) * 0.035, base_y + sin(_time * 2.6) * 0.028, 0.0)
		_model_pivot.rotation = Vector3(PI + sin(_time * 1.9) * 0.04, sin(_time * 1.1) * 0.09, sin(_time * 1.6) * 0.05)
		_model_pivot.scale = Vector3.ONE
	elif _anim_player != null:
		# External Blender .glb drives silky skeletal acting; layer smooth organic secondary motion
		var breath := sin(_time * (2.4 if anim_state == "chase" else 1.35)) * 0.008
		if anim_state == "jumpscare":
			var punch := maxf(0.0, sin(_time * 26.0)) * 0.09
			_model_pivot.position = Vector3(randf_range(-0.045, 0.045), randf_range(-0.035, 0.045), punch)
			_model_pivot.rotation = Vector3(randf_range(-0.05, 0.05), randf_range(-0.06, 0.06), _twitch_offset.z * 0.42)
			_model_pivot.scale = Vector3.ONE
		elif anim_state == "glitch":
			# ENTITY-002 Static Glitch: eerie phase-shimmer flicker (signal disruption feel)
			var g := 1.0 if sin(_time * 34.0) > 0.65 else 0.0
			_model_pivot.position = Vector3(g * randf_range(-0.09, 0.09), 0.04 + sin(_time * 1.5) * 0.025, 0.0)
			_model_pivot.rotation = Vector3(0.0, g * randf_range(-0.14, 0.14), g * randf_range(-0.08, 0.08))
			_model_pivot.scale = Vector3(1.0 + g * 0.05, 1.0, 1.0)
		elif anim_state == "stealth" or anim_state == "drift":
			var d_amp := 0.065 if anim_state == "drift" else 0.038
			_model_pivot.position = Vector3(sin(_time * 0.72) * d_amp, 0.04 + sin(_time * 1.10) * 0.032, cos(_time * 0.52) * 0.022)
			_model_pivot.rotation = Vector3(0.04 if anim_state == "drift" else sin(_time * 0.85) * 0.025, sin(_time * 0.58) * 0.065, sin(_time * 0.65) * 0.020)
			_model_pivot.scale = Vector3(1.0, 1.0 + breath * 0.7, 1.0)
		elif anim_state == "peek":
			_model_pivot.position = Vector3(sin(_time * 0.65) * 0.028, 0.02, 0.0)
			_model_pivot.rotation = Vector3(0.0, sin(_time * 0.55) * 0.04, 0.0)
			_model_pivot.scale = Vector3.ONE
		elif anim_state == "loom":
			_model_pivot.position = Vector3(sin(_time * 0.7) * 0.015, 0.04, 0.0)
			_model_pivot.rotation = Vector3(0.03, sin(_time * 0.45) * 0.03, 0.0)
			_model_pivot.scale = Vector3(1.0, 1.02 + breath * 0.6, 1.0)
		elif anim_state == "ambush":
			_model_pivot.position = Vector3(0.0, -0.02 + sin(_time * 3.0) * 0.012, 0.0)
			_model_pivot.rotation = Vector3(0.03, sin(_time * 0.8) * 0.03, 0.0)
			_model_pivot.scale = Vector3.ONE
		elif anim_state == "chase":
			_model_pivot.position = Vector3(sin(_time * 9.5) * 0.02, absf(sin(_time * 9.5)) * 0.032, sin(_time * 4.8) * 0.018)
			_model_pivot.rotation = Vector3(0.045, _twitch_offset.y * 0.08, _twitch_offset.z * 0.14)
			_model_pivot.scale = Vector3.ONE
		elif anim_state == "listen":
			_model_pivot.position = Vector3.ZERO
			_model_pivot.rotation = Vector3(0.015, sin(_time * 1.4) * 0.025, _twitch_offset.z * 0.08)
			_model_pivot.scale = Vector3(1.0 - breath * 0.25, 1.0 + breath * 0.5, 1.0 - breath * 0.25)
		else:
			_model_pivot.position = Vector3(sin(_time * 0.85) * 0.012, 0.0, 0.0)
			_model_pivot.rotation = Vector3(0.0, sin(_time * 0.50) * 0.035, sin(_time * 0.72) * 0.012)
			_model_pivot.scale = Vector3(1.0 - breath * 0.35, 1.0 + breath * 0.85, 1.0 - breath * 0.35)
	elif anim_state == "jumpscare":
		_model_pivot.position = Vector3(0, sin(_time * 22.0) * 0.04, 0)
		_model_pivot.rotation = Vector3.ZERO
	else:
		var spd := 7.5 if anim_state == "chase" else (0.9 if specimen_id == "entity_002" else 2.2)
		var amp := 0.05 if anim_state == "chase" else 0.02
		_model_pivot.position = Vector3(0, sin(_time * spd) * amp, 0)
		_model_pivot.rotation = Vector3(0.12 if anim_state == "chase" else 0.0, 0.0, 0.0)

	# Dynamic state-reactive eye glow pulse
	if _eye_light:
		if specimen_id == "entity_002":
			var target_e := (0.65 + 0.22 * sin(_time * 5.0)) if (is_exposed or anim_state == "jumpscare" or anim_state == "peek") else 0.0
			if anim_state == "glitch":
				target_e = 1.2 if sin(_time * 28.0) > 0.35 else 0.05
			_eye_light.light_energy = lerpf(_eye_light.light_energy, target_e, minf(1.0, delta * 10.0))
		elif anim_state == "jumpscare":
			_eye_light.light_energy = 2.6 + randf_range(-0.6, 0.8)
		elif anim_state == "chase":
			_eye_light.light_energy = 1.65 + sin(_time * 18.0) * 0.45 + randf_range(-0.15, 0.15)
		elif anim_state == "listen":
			# Audio Trigger: blazing cyan-blue flash flare!
			_eye_light.light_energy = 2.10 + sin(_time * 9.0) * 0.45
		elif anim_state == "loom" or anim_state == "ambush" or anim_state == "peep":
			_eye_light.light_energy = 1.35 + sin(_time * 3.8) * 0.22
		else:
			_eye_light.light_energy = 0.92 + sin(_time * 2.1) * 0.14

	if _shadow_smoke:
		_shadow_smoke.emitting = true
		var q := SaveManager.graphics_quality
		var want_amt := 6 if q == "low" else (10 if q == "medium" else 20)
		if anim_state == "jumpscare" or anim_state == "glitch":
			want_amt = int(want_amt * 1.6)
		if _is_web:
			want_amt = mini(want_amt, 14)
		if _shadow_smoke.amount != want_amt:
			_shadow_smoke.amount = want_amt
		if anim_state == "jumpscare" or anim_state == "glitch":
			_shadow_smoke.spread = 85.0
			_shadow_smoke.initial_velocity_max = 1.4
		else:
			_shadow_smoke.spread = 52.0
			_shadow_smoke.initial_velocity_max = 0.65

	if _head_pivot:
		var crooked := 0.28 if specimen_id == "entity_001" else 0.0
		var idle_look := Vector3(sin(_time * 1.2) * 0.06, sin(_time * 0.7) * 0.14, crooked)
		if anim_state == "jumpscare":
			idle_look = Vector3(-0.08, 0.0, crooked * 0.5)
		_head_pivot.rotation = idle_look + _twitch_offset

	if _jaw_pivot:
		var jaw_open := 0.16 + 0.06 * sin(_time * 3.2)
		if anim_state == "chase":
			jaw_open = 0.42 + 0.12 * sin(_time * 12.0)
		elif anim_state == "jumpscare":
			jaw_open = 0.72 + randf_range(-0.12, 0.12)
		_jaw_pivot.rotation.x = jaw_open

	var arm_spd := 9.0 if anim_state == "chase" else 1.8
	var arm_amp := 0.42 if anim_state == "chase" else 0.08
	for i in _arms.size():
		var arm: Node3D = _arms[i]
		var sign_x := -1.0 if (i % 2 == 0) else 1.0
		var phase := float(i) * 0.85
		var reach := -1.15 if anim_state == "jumpscare" else (-0.45 if anim_state == "ceiling" else 0.0)
		arm.rotation = Vector3(reach + sin(_time * arm_spd + phase) * arm_amp, 0.0, sign_x * (0.20 + 0.06 * sin(_time * 1.5 + phase)))

	# HOLLOW fades slightly deeper into darkness unless exposed by UV light or CCTV Flash
	# (eye light pulse is now handled above for all three entities!)


func _load_or_build_model() -> void:
	var candidates := [
		"res://assets/models/%s.glb" % specimen_id,
		"res://assets/models/%s.gltf" % specimen_id,
		"res://assets/models/%s.glb" % _short_alias(),
		"res://assets/models/%s.gltf" % _short_alias(),
	]
	for path in candidates:
		if ResourceLoader.exists(path):
			var res: Resource = ResourceLoader.load(path)
			if res is PackedScene:
				var packed: PackedScene = res as PackedScene
				var inst: Node = packed.instantiate()
				_model_pivot.add_child(inst)
				_fit_external_model(inst)
				_enhance_entity_materials(inst)
				_anim_player = _find_animation_player(inst)
				_sync_external_animation()
				return

	match specimen_id:
		"entity_001":
			_build_distorted_rig()
		"entity_002":
			_build_hollow_rig()
		"entity_003":
			_build_mutant_rig()
		_:
			_build_distorted_rig()


static func _ensure_detail_textures() -> void:
	if _cached_detail_norm != null:
		return
	var is_web := OS.has_feature("web")
	var n_noise := FastNoiseLite.new()
	n_noise.frequency = 0.095
	if is_web:
		n_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		n_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		n_noise.fractal_octaves = 2
	else:
		n_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		n_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		n_noise.fractal_octaves = 4
		n_noise.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
		n_noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB

	var sz := 128 if is_web else 256
	_cached_detail_norm = NoiseTexture2D.new()
	_cached_detail_norm.width = sz
	_cached_detail_norm.height = sz
	_cached_detail_norm.seamless = true
	_cached_detail_norm.as_normal_map = true
	_cached_detail_norm.bump_strength = 9.0 if is_web else 10.5
	_cached_detail_norm.noise = n_noise

	_cached_detail_alb = NoiseTexture2D.new()
	_cached_detail_alb.width = sz
	_cached_detail_alb.height = sz
	_cached_detail_alb.seamless = true
	_cached_detail_alb.noise = n_noise


func _enhance_entity_materials(root_node: Node) -> void:
	# Boost PBR micro-detail across all 3 entities (uses shared cached textures for zero spawn hitch!)
	_ensure_detail_textures()
	var is_web := OS.has_feature("web")
	var is_fwd := RenderingServer.get_current_rendering_method() == "forward_plus"
	if root_node is MeshInstance3D:
		var mi := root_node as MeshInstance3D
		if mi.mesh:
			for s_idx in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s_idx)
				if mat is StandardMaterial3D:
					var std := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					if std.emission_enabled and std.emission_energy_multiplier > 1.5:
						continue
					std.normal_enabled = true
					std.normal_scale = (1.35 if not is_fwd else 2.2) if specimen_id != "entity_002" else (1.2 if not is_fwd else 1.9)
					std.rim_enabled = true
					std.rim = 0.42 if specimen_id == "entity_002" else 0.55
					std.rim_tint = 0.35
					std.metallic_specular = 0.52 if specimen_id != "entity_002" else 0.25

					if not is_web and is_fwd:
						std.detail_enabled = true
						std.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
						std.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
						std.detail_albedo = _cached_detail_alb
						std.detail_normal = _cached_detail_norm
						std.uv1_scale = Vector3(1.0, 1.0, 1.0)
					mi.set_surface_override_material(s_idx, std)

	for child in root_node.get_children():
		_enhance_entity_materials(child)


func _build_shadow_smoke_vfx() -> void:
	# Billowing obsidian/midnight-blue spectral shadow wisps rising around ENTITY-002
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var dx := (float(x) - 31.5) / 31.5
			var dy := (float(y) - 31.5) / 31.5
			var r := sqrt(dx * dx + dy * dy)
			var a := pow(clampf(1.0 - r, 0.0, 1.0), 1.9) * 0.52
			img.set_pixel(x, y, Color(0.05, 0.09, 0.14, a))
	var tex := ImageTexture.create_from_image(img)

	var pmat := StandardMaterial3D.new()
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pmat.vertex_color_use_as_albedo = true
	pmat.albedo_texture = tex
	pmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var q := QuadMesh.new()
	q.size = Vector2(0.72, 0.72)
	q.material = pmat

	_shadow_smoke = CPUParticles3D.new()
	_shadow_smoke.position = Vector3(0.0, 0.95, 0.0)
	_shadow_smoke.mesh = q
	_shadow_smoke.amount = 8 if _is_web else 24
	_shadow_smoke.lifetime = 2.1
	_shadow_smoke.randomness = 0.45
	_shadow_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_shadow_smoke.emission_box_extents = Vector3(0.28, 0.78, 0.22)
	_shadow_smoke.direction = Vector3(0.0, 1.0, 0.0)
	_shadow_smoke.spread = 52.0
	_shadow_smoke.gravity = Vector3(0.0, 0.28, 0.0)
	_shadow_smoke.initial_velocity_min = 0.15
	_shadow_smoke.initial_velocity_max = 0.65
	_shadow_smoke.scale_amount_min = 0.65
	_shadow_smoke.scale_amount_max = 1.55

	var grad := Gradient.new()
	grad.set_color(0, Color(0.06, 0.12, 0.20, 0.0))
	grad.add_point(0.28, Color(0.05, 0.11, 0.18, 0.78))
	grad.set_color(1, Color(0.02, 0.04, 0.08, 0.0))
	_shadow_smoke.color_ramp = grad
	add_child(_shadow_smoke)


func _short_alias() -> String:
	match specimen_id:
		"entity_001": return "distorted"
		"entity_002": return "hollow"
		"entity_003": return "mutant"
		_: return specimen_id


func _fit_external_model(model_root: Node) -> void:
	if not (model_root is Node3D):
		return
	var node3d := model_root as Node3D
	var bounds := _compute_merged_aabb(node3d, Transform3D.IDENTITY)
	if bounds.size.y > 0.001:
		var target_h := 2.28 if specimen_id == "entity_001" else 1.85
		var s := target_h / bounds.size.y
		node3d.scale = Vector3.ONE * s
		var center := bounds.get_center()
		node3d.position = Vector3(-center.x * s, -bounds.position.y * s, -center.z * s)


func _compute_merged_aabb(node: Node, parent_xform: Transform3D) -> AABB:
	var xform := parent_xform
	if node is Node3D:
		xform = parent_xform * (node as Node3D).transform
	var result := AABB()
	var has_box := false
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			result = xform * mi.mesh.get_aabb()
			has_box = true
	for child in node.get_children():
		var child_box := _compute_merged_aabb(child, xform)
		if child_box.size != Vector3.ZERO:
			result = result.merge(child_box) if has_box else child_box
			has_box = true
	return result


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found:
			return found
	return null


func _sync_external_animation() -> void:
	if _anim_player == null:
		return
	var list := _anim_player.get_animation_list()
	if list.is_empty():
		return
	var chosen := list[0]
	var keyword_map: Dictionary = {
		"patrol": ["idle", "walk", "patrol", "stealth"],
		"walk": ["walk", "idle", "patrol"],
		"listen": ["listen", "idle", "stealth"],
		"loom": ["loom", "idle", "walk"],
		"chase": ["chase", "run", "sprint", "climb"],
		"stealth": ["stealth", "stalk", "idle"],
		"drift": ["drift", "stealth", "idle"],
		"peek": ["peek", "stealth", "idle"],
		"glitch": ["glitch", "stealth", "idle"],
		"ambush": ["ambush", "idle", "climb"],
		"peep": ["peep", "climb", "idle"],
		"ceiling": ["climb", "crawl", "hang", "idle"],
		"jumpscare": ["jumpscare", "attack", "scream"],
	}
	var desired_keywords: Array = keyword_map.get(anim_state, ["idle"])

	var matched := false
	for kw: String in desired_keywords:
		for clip in list:
			if kw in clip.to_lower():
				chosen = clip
				matched = true
				break
		if matched:
			break

	var anim := _anim_player.get_animation(chosen)
	if anim:
		anim.loop_mode = Animation.LOOP_NONE if anim_state == "jumpscare" else Animation.LOOP_LINEAR

	var blend_time := 0.03 if anim_state == "jumpscare" else (0.14 if anim_state in ["listen", "glitch"] else 0.38)
	match anim_state:
		"chase":
			_anim_player.speed_scale = 1.35
		"walk":
			_anim_player.speed_scale = 1.05
		"jumpscare":
			_anim_player.speed_scale = 1.25
		"ceiling":
			_anim_player.speed_scale = 1.22
		"glitch":
			_anim_player.speed_scale = 1.45
		"stealth", "drift", "peek":
			_anim_player.speed_scale = 0.85
		"loom", "ambush", "peep":
			_anim_player.speed_scale = 0.95
		_:
			_anim_player.speed_scale = 1.0

	_anim_player.play(chosen, blend_time)
	if anim_state == "jumpscare":
		_anim_player.seek(0.0, true)


func _build_distorted_rig() -> void:
	# ENTITY-001: THE DISTORTED — towering dark desiccated humanoid, massive clawed arms, cold blue eyes
	var skin := _make_mat(Color(0.09, 0.09, 0.11), 0.18, 0.76)
	var dark := _make_mat(Color(0.05, 0.05, 0.07), 0.25, 0.85)
	var eye_mat := _make_emissive_mat(eye_color, 5.2)

	# Extra-long gaunt legs (~2.4m total height)
	_add_mesh(_model_pivot, _cyl(0.06, 0.045, 1.15), Vector3(-0.15, 0.58, 0), skin)
	_add_mesh(_model_pivot, _cyl(0.06, 0.045, 1.15), Vector3(0.15, 0.58, 0), skin)
	# Narrow waist + broad angular hunched shoulders
	_add_mesh(_model_pivot, _cyl(0.16, 0.10, 0.55), Vector3(0, 1.38, 0), dark)
	_add_mesh(_model_pivot, _box(Vector3(0.62, 0.24, 0.24)), Vector3(0, 1.66, 0.02), skin)

	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0, 1.88, 0.08)
	_model_pivot.add_child(_head_pivot)
	_add_mesh(_head_pivot, _sphere(1.0), Vector3(0, 0.06, 0), skin).scale = Vector3(0.15, 0.21, 0.17)
	_add_mesh(_head_pivot, _sphere(0.026), Vector3(-0.048, 0.07, 0.145), eye_mat)
	_add_mesh(_head_pivot, _sphere(0.026), Vector3(0.048, 0.07, 0.145), eye_mat)

	_jaw_pivot = Node3D.new()
	_jaw_pivot.position = Vector3(0, -0.03, 0.03)
	_head_pivot.add_child(_jaw_pivot)
	_add_mesh(_jaw_pivot, _box(Vector3(0.11, 0.08, 0.13)), Vector3(0, -0.03, 0.06), dark)

	# Ultra-long drooping arms past knees with 3 elongated claw fingers each
	for side_i in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side_i * 0.34, 1.68, 0)
		_model_pivot.add_child(arm)
		_add_mesh(arm, _cyl(0.052, 0.040, 0.78), Vector3(side_i * 0.04, -0.39, 0.02), skin)
		_add_mesh(arm, _cyl(0.040, 0.028, 0.82), Vector3(side_i * 0.06, -1.14, 0.08), skin).rotation.x = -0.15
		for c_i in 3:
			var claw := _add_mesh(arm, _cyl(0.012, 0.003, 0.36), Vector3(side_i * 0.06 + (c_i - 1) * 0.032, -1.66, 0.14), dark)
			claw.rotation.x = -0.18
		_arms.append(arm)


func _build_hollow_rig() -> void:
	# ENTITY-002: THE HOLLOW — hooded shadow wraith, tattered tendrils, single diamond void sigil
	var void_mat := _make_mat(Color(0.02, 0.022, 0.03), 0.08, 0.92)
	var cloak_mat := _make_mat(Color(0.05, 0.055, 0.07), 0.12, 0.88)
	var sigil_mat := _make_emissive_mat(eye_color, 4.0)

	_add_mesh(_model_pivot, _cyl(0.07, 0.03, 0.95), Vector3(-0.10, 0.48, 0), void_mat)
	_add_mesh(_model_pivot, _cyl(0.07, 0.03, 0.95), Vector3(0.10, 0.48, 0), void_mat)
	_add_mesh(_model_pivot, _cyl(0.18, 0.13, 0.82), Vector3(0, 1.32, 0), void_mat)
	# Tattered dark cloak wisps hanging down
	for w_i in 5:
		var ang := float(w_i) * 1.25
		var wisp := _add_mesh(_model_pivot, _cyl(0.05, 0.008, 0.95), Vector3(sin(ang) * 0.18, 0.62, cos(ang) * 0.14), cloak_mat)
		wisp.rotation.z = sin(ang) * 0.18

	# Hooded faceless head with single glowing diamond void slit
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0, 1.84, 0)
	_model_pivot.add_child(_head_pivot)
	_add_mesh(_head_pivot, _sphere(1.0), Vector3(0, 0.08, -0.02), cloak_mat).scale = Vector3(0.21, 0.29, 0.23)
	_add_mesh(_head_pivot, _sphere(1.0), Vector3(0, 0.07, 0.05), void_mat).scale = Vector3(0.15, 0.22, 0.16)
	var diamond := _add_mesh(_head_pivot, _box(Vector3(0.055, 0.055, 0.03)), Vector3(0, 0.08, 0.20), sigil_mat)
	diamond.rotation.z = PI * 0.25

	for side_i in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side_i * 0.24, 1.62, 0)
		_model_pivot.add_child(arm)
		_add_mesh(arm, _cyl(0.045, 0.022, 0.92), Vector3(side_i * 0.04, -0.46, 0.04), void_mat)
		for c_i in 3:
			_add_mesh(arm, _cyl(0.010, 0.003, 0.22), Vector3(side_i * 0.04 + (c_i - 1) * 0.025, -0.98, 0.08), cloak_mat)
		_arms.append(arm)


func _build_mutant_rig() -> void:
	# ENTITY-003: THE MUTANT — hunched chitin predator with 2 front arms + 4 dorsal spider limbs
	var body_mat := _make_mat(Color(0.11, 0.11, 0.13), 0.35, 0.62)
	var skull_mat := _make_mat(Color(0.26, 0.26, 0.29), 0.28, 0.55)
	var eye_mat := _make_emissive_mat(eye_color, 5.4)

	# Digitigrade crouched legs
	for side_i in [-1.0, 1.0]:
		_add_mesh(_model_pivot, _cyl(0.095, 0.075, 0.55), Vector3(side_i * 0.26, 0.58, 0.06), body_mat).rotation.x = -0.35
		_add_mesh(_model_pivot, _cyl(0.075, 0.055, 0.52), Vector3(side_i * 0.28, 0.24, -0.05), body_mat).rotation.x = 0.25

	# Hunched muscular torso
	var torso := _add_mesh(_model_pivot, _box(Vector3(0.56, 0.58, 0.38)), Vector3(0, 1.05, 0.05), body_mat)
	torso.rotation.x = 0.35

	# Pale hunched cranium + icy-blue eyes
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0, 1.24, 0.32)
	_model_pivot.add_child(_head_pivot)
	_add_mesh(_head_pivot, _sphere(1.0), Vector3(0, 0.04, 0), skull_mat).scale = Vector3(0.20, 0.22, 0.25)
	_add_mesh(_head_pivot, _sphere(0.032), Vector3(-0.065, 0.06, 0.21), eye_mat)
	_add_mesh(_head_pivot, _sphere(0.032), Vector3(0.065, 0.06, 0.21), eye_mat)

	_jaw_pivot = Node3D.new()
	_jaw_pivot.position = Vector3(0, -0.06, 0.06)
	_head_pivot.add_child(_jaw_pivot)
	_add_mesh(_jaw_pivot, _box(Vector3(0.16, 0.08, 0.18)), Vector3(0, -0.03, 0.06), body_mat)

	# 2 Massive Front Clawed Arms
	for side_i in [-1.0, 1.0]:
		var f_arm := Node3D.new()
		f_arm.position = Vector3(side_i * 0.34, 1.20, 0.16)
		_model_pivot.add_child(f_arm)
		_add_mesh(f_arm, _cyl(0.075, 0.055, 0.48), Vector3(side_i * 0.06, -0.22, 0.08), body_mat)
		_add_mesh(f_arm, _cyl(0.055, 0.035, 0.50), Vector3(side_i * 0.10, -0.60, 0.18), body_mat).rotation.x = -0.35
		for c_i in 3:
			_add_mesh(f_arm, _cyl(0.012, 0.003, 0.24), Vector3(side_i * 0.10 + (c_i - 1) * 0.03, -0.88, 0.28), skull_mat)
		_arms.append(f_arm)

	# 4 Dorsal Spider-like Limbs arching high from its back (6 limbs total!)
	for row_i in 2:
		for side_i in [-1.0, 1.0]:
			var d_arm := Node3D.new()
			d_arm.position = Vector3(side_i * 0.16, 1.32 - row_i * 0.18, -0.14)
			_model_pivot.add_child(d_arm)
			var seg1 := _add_mesh(d_arm, _cyl(0.045, 0.035, 0.65), Vector3(side_i * 0.26, 0.22, -0.06), body_mat)
			seg1.rotation.z = -side_i * 0.95
			var seg2 := _add_mesh(d_arm, _cyl(0.035, 0.015, 0.72), Vector3(side_i * 0.58, 0.08, 0.10), body_mat)
			seg2.rotation.z = side_i * 0.45
			seg2.rotation.x = 0.25
			_arms.append(d_arm)


func _add_mesh(parent: Node, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _box(sz: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = sz
	return m


func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	return m


func _cyl(top_r: float, bot_r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bot_r
	m.height = h
	return m


func _make_mat(col: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	return m


func _make_emissive_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m
