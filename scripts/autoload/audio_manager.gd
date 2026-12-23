extends Node
## Procedural SFX synthesizer using AudioStreamWAV so the project has crisp,
## zero-dependency sound effects out of the box (doors, cameras, alarms, jumpscare).

const SAMPLE_RATE := 22050

var _sounds: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _ambient_player: AudioStreamPlayer
var _room_amb_player: AudioStreamPlayer
var _heartbeat_player: AudioStreamPlayer
var _active_room_amb_key: String = ""
var _threat_level: float = 0.0


func _ready() -> void:
	for i in 8:
		var player := AudioStreamPlayer.new()
		player.bus = "Master"
		add_child(player)
		_pool.append(player)

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.volume_db = -18.0
	add_child(_ambient_player)

	_room_amb_player = AudioStreamPlayer.new()
	_room_amb_player.volume_db = -20.0
	add_child(_room_amb_player)

	_heartbeat_player = AudioStreamPlayer.new()
	_heartbeat_player.volume_db = -40.0
	add_child(_heartbeat_player)

	_build_procedural_library()
	_connect_signals()
	EventBus.settings_changed.connect(_apply_live_volumes)
	_apply_live_volumes()


func _connect_signals() -> void:
	EventBus.door_toggled.connect(func(_side: String, is_closed: bool) -> void:
		play_sfx("door_close" if is_closed else "door_open", -4.0)
	)
	EventBus.vent_toggled.connect(func(is_closed: bool) -> void:
		play_sfx("door_close" if is_closed else "door_open", -5.0, 0.12)
	)
	EventBus.vent_gate_toggled.connect(func(_gate_id: String, is_closed: bool) -> void:
		play_sfx("door_close" if is_closed else "door_open", -4.5, 0.16)
	)
	EventBus.cctv_flash_triggered.connect(func(_cam_id: String) -> void:
		play_sfx("uv_flash", -2.0)
	)
	EventBus.light_toggled.connect(func(_side: String, is_on: bool) -> void:
		if is_on:
			play_sfx("light_hum", -10.0)
	)
	EventBus.monitor_toggled.connect(func(is_open: bool) -> void:
		play_sfx("monitor_open" if is_open else "monitor_close", -5.0)
	)
	EventBus.camera_switched.connect(func(_cam_id: String) -> void:
		play_sfx("cam_blip", -6.0)
	)
	EventBus.audio_lure_triggered.connect(func(_cam_id: String) -> void:
		play_sfx("audio_lure", -4.0)
	)
	EventBus.substation_reset_triggered.connect(func() -> void:
		play_sfx("system_reset", -4.0)
	)
	EventBus.specimen_blocked.connect(func(id: String, _side: String) -> void:
		if id == "entity_003":
			play_sfx("mutant_vent_drop", -2.0, 0.08)
		else:
			play_sfx("door_thud", -1.5, 0.08)
	)
	EventBus.specimen_moved.connect(func(id: String, _from: String, to_room: String, is_silent: bool) -> void:
		if is_silent:
			if to_room == "RIGHT_DOOR":
				play_sfx("hollow_static", -14.0, 0.12)
			return
		var near := to_room in ["CAM_04", "CAM_05", "VENT_01", "VENT_02", "LEFT_DOOR", "RIGHT_DOOR", "OVERHEAD_VENT"]
		if id == "entity_001":
			if to_room == "LEFT_DOOR":
				play_sfx("distorted_sprint", -3.0, 0.10)
			elif near:
				play_sfx("distorted_step", -5.0, 0.12)
			else:
				play_sfx("distorted_step", -13.0, 0.15)
		elif id == "entity_003":
			if to_room == "OVERHEAD_VENT":
				play_sfx("mutant_vent_drop", -2.5, 0.08)
			elif near:
				play_sfx("mutant_scrape", -5.0, 0.14)
			else:
				play_sfx("mutant_scrape", -12.0, 0.16)
		elif to_room == "OVERHEAD_VENT":
			play_sfx("vent_clank", -4.0)
		elif near:
			play_sfx("footstep", -8.0, 0.14)
		else:
			play_sfx("footstep", -16.0, 0.16)
	)
	EventBus.power_depleted.connect(func() -> void:
		stop_ambient()
		play_sfx("power_down", -1.5)
	)
	EventBus.jumpscare_triggered.connect(func(id: String, _name: String) -> void:
		stop_ambient()
		var key := "jumpscare_001"
		if id == "entity_002":
			key = "jumpscare_002"
		elif id == "entity_003":
			key = "jumpscare_003"
		play_sfx(key, 0.5, 0.03)
	)
	EventBus.night_completed.connect(func(_night: int) -> void:
		stop_ambient()
		play_sfx("shift_clear", -3.0)
	)


func start_ambient() -> void:
	if _sounds.has("ambient") and not _ambient_player.playing:
		_ambient_player.stream = _sounds["ambient"]
		_ambient_player.play()
	_apply_live_volumes()


func stop_ambient() -> void:
	if _ambient_player.playing:
		_ambient_player.stop()
	if _room_amb_player.playing:
		_room_amb_player.stop()
	if _heartbeat_player.playing:
		_heartbeat_player.stop()
	_active_room_amb_key = ""


func set_monitor_room_audio(is_open: bool, cam_id: String) -> void:
	var key := ""
	if is_open:
		if cam_id == "CAM_09" or cam_id == "CAM_06":
			key = "amb_reactor"
		elif cam_id in ["VENT_01", "VENT_02", "CAM_05", "CAM_10"]:
			key = "amb_vent"
		elif cam_id in ["CAM_01", "CAM_07", "CAM_08"]:
			key = "amb_cryo"
	if key == _active_room_amb_key:
		return
	_active_room_amb_key = key
	if key.is_empty() or not _sounds.has(key):
		_room_amb_player.stop()
	else:
		_room_amb_player.stream = _sounds[key]
		_room_amb_player.play()
	_apply_live_volumes()


func set_threat_level(level: float) -> void:
	_threat_level = clampf(level, 0.0, 1.0)
	if _threat_level > 0.28 and _sounds.has("heartbeat"):
		if not _heartbeat_player.playing:
			_heartbeat_player.stream = _sounds["heartbeat"]
			_heartbeat_player.play()
		_heartbeat_player.pitch_scale = lerpf(0.92, 1.38, _threat_level)
		var hb_db := lerpf(-26.0, -3.5, _threat_level) + linear_to_db(maxf(0.001, SaveManager.ambient_volume))
		_heartbeat_player.volume_db = hb_db
	elif _heartbeat_player.playing:
		_heartbeat_player.stop()


func _apply_live_volumes() -> void:
	var amb_off := linear_to_db(maxf(0.001, SaveManager.ambient_volume))
	if _ambient_player:
		_ambient_player.volume_db = -18.0 + amb_off
	if _room_amb_player:
		_room_amb_player.volume_db = -14.0 + amb_off
	if _heartbeat_player and _heartbeat_player.playing:
		_heartbeat_player.volume_db = lerpf(-26.0, -3.5, _threat_level) + amb_off


func play_sfx(sound_name: String, volume_db: float = 0.0, pitch_jitter: float = 0.05) -> void:
	if not _sounds.has(sound_name) or SaveManager.sfx_volume <= 0.01:
		return
	for player in _pool:
		if not player.playing:
			player.stream = _sounds[sound_name]
			player.volume_db = volume_db + linear_to_db(maxf(0.001, SaveManager.sfx_volume))
			player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
			player.play()
			return


func _build_procedural_library() -> void:
	_sounds["door_close"] = _synth_sweep(175.0, 44.0, 0.26, true, 0.62)
	_sounds["door_open"] = _synth_sweep(62.0, 195.0, 0.20, true, 0.40)
	_sounds["light_hum"] = _synth_tone(120.0, 0.16, true, 0.28)
	_sounds["monitor_open"] = _synth_sweep(240.0, 680.0, 0.14, false, 0.35)
	_sounds["monitor_close"] = _synth_sweep(620.0, 210.0, 0.12, false, 0.30)
	_sounds["cam_blip"] = _synth_tone(920.0, 0.06, false, 0.30)
	_sounds["audio_lure"] = _synth_ping_pair(740.0, 980.0, 0.35)
	_sounds["system_reset"] = _synth_ping_pair(440.0, 880.0, 0.28)
	_sounds["uv_flash"] = _synth_uv_flash(0.32)
	_sounds["door_thud"] = _synth_sweep(115.0, 28.0, 0.38, true, 0.85)
	_sounds["footstep"] = _synth_heavy_step_scrape(0.34, false)
	_sounds["distorted_step"] = _synth_heavy_step_scrape(0.46, false)
	_sounds["distorted_sprint"] = _synth_heavy_step_scrape(0.54, true)
	_sounds["distorted_listen"] = _synth_sweep(145.0, 42.0, 0.38, true, 0.48)
	_sounds["hollow_static"] = _synth_static_burst(0.52)
	_sounds["hollow_shriek"] = _synth_hollow_shriek(0.72)
	_sounds["mutant_scrape"] = _synth_vent_scrape(0.58)
	_sounds["mutant_vent_drop"] = _synth_vent_drop(0.68)
	_sounds["vent_clank"] = _synth_vent_drop(0.44)
	_sounds["power_down"] = _synth_sweep(240.0, 28.0, 1.25, true, 0.58)
	_sounds["jumpscare"] = _synth_jumpscare_variant(0.95, 1)
	_sounds["jumpscare_001"] = _synth_jumpscare_variant(1.15, 1)
	_sounds["jumpscare_002"] = _synth_jumpscare_variant(1.15, 2)
	_sounds["jumpscare_003"] = _synth_jumpscare_variant(1.15, 3)
	_sounds["shift_clear"] = _synth_chime([523.25, 659.25, 783.99, 1046.5], 0.18)
	_sounds["ambient"] = _synth_ambient_loop(4.0)
	_sounds["amb_reactor"] = _synth_reactor_hum(2.5)
	_sounds["amb_vent"] = _synth_vent_wind(3.0)
	_sounds["amb_cryo"] = _synth_cryo_hum(3.0)
	_sounds["heartbeat"] = _synth_heartbeat(0.95)


func _make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var clamped := clampf(samples[i], -1.0, 1.0)
		var pcm := int(round(clamped * 32767.0))
		bytes.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _synth_tone(freq: float, duration: float, add_noise: bool, gain: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var env := (1.0 - float(i) / count)
		var s := sin(TAU * freq * t)
		if add_noise:
			s = s * 0.65 + randf_range(-0.35, 0.35)
		buf[i] = s * env * gain
	return _make_wav(buf)


func _synth_sweep(f_start: float, f_end: float, duration: float, add_noise: bool, gain: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var phase := 0.0
	for i in count:
		var p := float(i) / count
		var freq := lerpf(f_start, f_end, p)
		phase += TAU * freq / SAMPLE_RATE
		var env := sin(PI * minf(p * 8.0, 1.0)) * (1.0 - p)
		var s := sin(phase)
		if add_noise:
			s = s * 0.6 + randf_range(-0.4, 0.4)
		buf[i] = s * env * gain
	return _make_wav(buf)


func _synth_ping_pair(f1: float, f2: float, duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var half := count / 2
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var freq := f1 if i < half else f2
		var local_p := float(i % half) / maxf(1.0, float(half))
		var env := 1.0 - local_p
		buf[i] = sin(TAU * freq * t) * env * 0.45
	return _make_wav(buf)


func _synth_heavy_step_scrape(duration: float, double_sprint: bool) -> AudioStreamWAV:
	# ENTITY-001: Heavy concrete sub-thud + gritty dragging claw scrape tail
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lp := 0.0
	var ph := 0.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var p := float(i) / count
		var thud_env := exp(-t * 14.0)
		if double_sprint and p > 0.42:
			thud_env += exp(-(t - duration * 0.42) * 16.0) * 0.95
		var freq := lerpf(82.0, 26.0, minf(1.0, p * 2.2))
		ph += TAU * freq / SAMPLE_RATE
		var thud := sin(ph) * thud_env * 0.85
		# Granular dragging scrape filtered noise
		var n := randf_range(-1.0, 1.0)
		lp = lp * 0.82 + n * 0.18
		var scrape_env := sin(PI * clampf((p - 0.12) / 0.82, 0.0, 1.0)) * (0.5 + 0.5 * sin(t * 48.0))
		buf[i] = clampf(thud + lp * scrape_env * 0.65, -1.0, 1.0) * 0.82
	return _make_wav(buf)


func _synth_static_burst(duration: float) -> AudioStreamWAV:
	# ENTITY-002: Harsh choppy radio/CCTV static interference burst
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var prev := 0.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var p := float(i) / count
		var chop := 1.0 if sin(t * 74.0) > -0.25 else 0.15
		var hp := randf_range(-1.0, 1.0) - prev * 0.65
		prev = hp
		var hum := sin(TAU * 60.0 * t) * 0.22 + sin(TAU * 1850.0 * t) * 0.09
		var env := sin(PI * minf(p * 12.0, 1.0)) * (1.0 - p * 0.7)
		buf[i] = clampf((hp * 0.55 + hum) * chop * env, -1.0, 1.0) * 0.70
	return _make_wav(buf)


func _synth_hollow_shriek(duration: float) -> AudioStreamWAV:
	# ENTITY-002: Eerie high-frequency FM dissonant shriek + cold air whisper
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var ph := 0.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var p := float(i) / count
		var env := sin(PI * minf(p * 3.5, 1.0)) * (1.0 - p * 0.8)
		var mod := sin(TAU * 137.0 * t) * 420.0
		ph += TAU * (1480.0 + sin(t * 14.0) * 180.0 + mod) / SAMPLE_RATE
		var tone := sin(ph) * 0.42 + sin(TAU * 2110.0 * t) * 0.24
		var whisper := randf_range(-1.0, 1.0) * 0.26
		buf[i] = clampf((tone + whisper) * env, -1.0, 1.0) * 0.62
	return _make_wav(buf)


func _synth_vent_scrape(duration: float) -> AudioStreamWAV:
	# ENTITY-003: Metallic duct clanks + rapid skittering claw ticks (tink-scritch!)
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var ticks := [0.02, 0.11, 0.19, 0.29, 0.37, 0.46]
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var s := 0.0
		for tk_idx in ticks.size():
			var dt := t - float(ticks[tk_idx])
			if dt >= 0.0 and dt < 0.11:
				var f1 := 410.0 + float(tk_idx % 3) * 185.0
				var env := exp(-dt * 42.0)
				s += (sin(TAU * f1 * dt) + sin(TAU * f1 * 2.37 * dt) * 0.55) * env * 0.34
				s += randf_range(-0.4, 0.4) * exp(-dt * 65.0)
		buf[i] = clampf(s, -1.0, 1.0) * 0.78
	return _make_wav(buf)


func _synth_vent_drop(duration: float) -> AudioStreamWAV:
	# ENTITY-003: Heavy hollow sheet-metal boom + ringing overhead duct rattle
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var boom := sin(TAU * lerpf(130.0, 42.0, minf(1.0, t * 3.0)) * t) * exp(-t * 6.5) * 0.75
		var ring := (sin(TAU * 285.0 * t) * 0.30 + sin(TAU * 612.0 * t) * 0.18) * exp(-t * 8.0)
		var rattle := randf_range(-1.0, 1.0) * exp(-t * 11.0) * 0.42
		buf[i] = clampf(boom + ring + rattle, -1.0, 1.0) * 0.85
	return _make_wav(buf)


func _synth_uv_flash(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var p := float(i) / count
		var pop := randf_range(-1.0, 1.0) * exp(-t * 28.0) * 0.75
		var whine := sin(TAU * lerpf(2800.0, 920.0, p) * t) * (1.0 - p) * 0.28
		buf[i] = clampf(pop + whine, -1.0, 1.0) * 0.72
	return _make_wav(buf)


func _synth_jumpscare_variant(duration: float, variant: int) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var ph := 0.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var p := float(i) / count
		var env := (1.0 - p * 0.58)
		var s := 0.0
		if variant == 1:
			# ENTITY-001: Guttural sub-roar + jagged distorted brass slam
			var roar := sin(TAU * 92.0 * t) + sin(TAU * 138.0 * t) + sin(TAU * 277.0 * t)
			var scream := sin(TAU * 415.0 * t + sin(t * 95.0) * 3.0) + sin(TAU * 622.0 * t)
			s = tanh(roar * 1.4 + scream * 0.8 + randf_range(-1.2, 1.2))
		elif variant == 2:
			# ENTITY-002: Piercing high-frequency FM tinnitus shriek + TV static blast
			ph += TAU * (1620.0 + sin(TAU * 68.0 * t) * 760.0) / SAMPLE_RATE
			var static_blast := randf_range(-1.3, 1.3) * (0.75 + 0.25 * sin(t * 140.0))
			s = clampf(sin(ph) * 0.55 + sin(TAU * 2410.0 * t) * 0.35 + static_blast * 0.60, -1.0, 1.0)
		else:
			# ENTITY-003: Metallic duct crash + snarling monstrous multi-pitch scream
			var crash := (sin(TAU * 340.0 * t) + sin(TAU * 710.0 * t)) * exp(-t * 4.5) * 0.55
			var snarl := sin(TAU * 185.0 * t + sin(t * 62.0) * 4.5) + sin(TAU * 545.0 * t) + sin(TAU * 932.0 * t)
			s = tanh(crash + snarl * 0.65 + randf_range(-1.1, 1.1))
		buf[i] = clampf(s * env, -1.0, 1.0) * 0.85
	return _make_wav(buf)


func _synth_chime(notes: Array, note_len: float) -> AudioStreamWAV:
	var step := int(SAMPLE_RATE * note_len)
	var total := step * notes.size()
	var buf := PackedFloat32Array()
	buf.resize(total)
	for n_idx in notes.size():
		var freq := float(notes[n_idx])
		for i in step:
			var idx := n_idx * step + i
			var t := float(i) / SAMPLE_RATE
			var env := 1.0 - float(i) / step
			buf[idx] = sin(TAU * freq * t) * env * 0.4
	return _make_wav(buf)


func _synth_ambient_loop(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lp := 0.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var lfo := 0.72 + 0.28 * sin(TAU * t / duration)
		var drone := (sin(TAU * 42.0 * t) * 0.34 + sin(TAU * 63.0 * t) * 0.18 + sin(TAU * 84.5 * t) * 0.10) * lfo
		lp = lp * 0.90 + randf_range(-0.18, 0.18) * 0.10
		buf[i] = clampf(drone + lp, -1.0, 1.0) * 0.62
	return _make_wav(buf, true)


func _synth_reactor_hum(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var pulse := 0.78 + 0.22 * sin(TAU * 2.0 * t / duration)
		var hum := sin(TAU * 55.0 * t) * 0.42 + sin(TAU * 110.0 * t) * 0.22 + sin(TAU * 165.0 * t) * 0.10
		buf[i] = clampf(hum * pulse, -1.0, 1.0) * 0.65
	return _make_wav(buf, true)


func _synth_vent_wind(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lp := 0.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var gust := 0.60 + 0.40 * sin(TAU * t / duration)
		lp = lp * 0.88 + randf_range(-1.0, 1.0) * 0.12
		var moan := sin(TAU * 92.0 * t + sin(TAU * t / duration) * 1.6) * 0.12
		buf[i] = clampf((lp * 0.85 + moan) * gust, -1.0, 1.0) * 0.58
	return _make_wav(buf, true)


func _synth_cryo_hum(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var swell := 0.75 + 0.25 * sin(TAU * t / duration)
		var tone := sin(TAU * 148.0 * t) * 0.24 + sin(TAU * 222.0 * t) * 0.14 + sin(TAU * 296.0 * t) * 0.06
		buf[i] = clampf(tone * swell, -1.0, 1.0) * 0.48
	return _make_wav(buf, true)


func _synth_heartbeat(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var b1 := exp(-pow((t - 0.12) * 28.0, 2.0)) * sin(TAU * 52.0 * t)
		var b2 := exp(-pow((t - 0.31) * 32.0, 2.0)) * sin(TAU * 46.0 * t) * 0.78
		buf[i] = clampf((b1 + b2) * 0.92, -1.0, 1.0)
	return _make_wav(buf, true)
