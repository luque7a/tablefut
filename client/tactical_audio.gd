class_name TacticalAudio
extends Node

## Procedural Web/Headless-safe tactical SFX synthesizer bound to sub-tick events,
## turn clock countdown (25s), and technical pause alerts (45s)
## (GDD v1.7 Sections 2, 7.3, 8.4 — zero CoreSim dependency).

signal sfx_triggered(cue_name: String, meta: Dictionary)
signal mute_changed(muted: bool)
signal settings_changed(settings: Dictionary)

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlaybackControllerScript: GDScript = preload("res://client/playback_controller.gd")

const SAMPLE_RATE: int = 22050
const PLAYER_POOL_SIZE: int = 6
const CLOCK_TICK_THRESHOLD_SEC: float = 5.0
const POST_HIT_MARGIN: float = 0.55
const DEFAULT_SETTINGS_PATH: String = "user://audio_settings.cfg"
const BASE_VOLUME_DB: float = -4.0

const CUE_WHISTLE: String = "whistle"
const CUE_BALL_TOUCH: String = "ball_touch"
const CUE_WINDUP: String = "windup"
const CUE_SLIDE_TACKLE: String = "slide_tackle"
const CUE_POST_HIT: String = "post_hit"
const CUE_SAVE_REBOUND: String = "save_rebound"
const CUE_GOAL_CHEER: String = "goal_cheer"
const CUE_CLOCK_TICK: String = "clock_tick"
const CUE_TECH_PAUSE_ALERT: String = "tech_pause_alert"

const ALL_CUES: Array[String] = [
	CUE_WHISTLE,
	CUE_BALL_TOUCH,
	CUE_WINDUP,
	CUE_SLIDE_TACKLE,
	CUE_POST_HIT,
	CUE_SAVE_REBOUND,
	CUE_GOAL_CHEER,
	CUE_CLOCK_TICK,
	CUE_TECH_PAUSE_ALERT,
]

var _built: bool = false
var _muted: bool = false
var _volume_db: float = BASE_VOLUME_DB
var _master_volume: float = 0.85
var _sfx_volume: float = 0.90
var _crowd_volume: float = 0.85
var _ui_alerts_volume: float = 0.85
var _settings_path: String = DEFAULT_SETTINGS_PATH
var _streams: Dictionary = {} # cue_name (String) -> AudioStreamWAV
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _playback: PlaybackControllerScript = null
var _last_clock_tick_sec: int = -1
var _triggered_log: Array[Dictionary] = []


func _ready() -> void:
	build_audio_bank()
	load_settings(_settings_path)


func build_audio_bank() -> void:
	if _built:
		return
	_built = true

	for idx: int in range(PLAYER_POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % idx
		player.volume_db = _volume_db
		add_child(player)
		_players.append(player)

	_streams[CUE_WHISTLE] = _synth_whistle()
	_streams[CUE_BALL_TOUCH] = _synth_ball_touch()
	_streams[CUE_WINDUP] = _synth_windup()
	_streams[CUE_SLIDE_TACKLE] = _synth_slide_tackle()
	_streams[CUE_POST_HIT] = _synth_post_hit()
	_streams[CUE_SAVE_REBOUND] = _synth_save_rebound()
	_streams[CUE_GOAL_CHEER] = _synth_goal_cheer()
	_streams[CUE_CLOCK_TICK] = _synth_clock_tick()
	_streams[CUE_TECH_PAUSE_ALERT] = _synth_tech_pause_alert()


func bind_playback_controller(pb: PlaybackControllerScript) -> void:
	if _playback != null and _playback.subtick_event_triggered.is_connected(_on_playback_subtick_event):
		_playback.subtick_event_triggered.disconnect(_on_playback_subtick_event)
	_playback = pb
	if _playback != null:
		_playback.subtick_event_triggered.connect(_on_playback_subtick_event)


func _on_playback_subtick_event(ev: Dictionary) -> void:
	var stop_reason: String = _playback.get_stoppage_reason() if _playback != null else ""
	handle_subtick_event(ev, stop_reason)


func handle_subtick_event(ev: Dictionary, stoppage_reason: String = "") -> String:
	build_audio_bank()
	var ev_type: String = str(ev.get("type", ""))
	var ev_pos: Vector2 = ev.get("pos", Vector2.ZERO) as Vector2
	var pitch_mod: float = 1.0
	if _playback != null and _playback.is_slow_motion():
		pitch_mod = 0.86

	var cue: String = ""
	match ev_type:
		"windup_started":
			cue = CUE_WINDUP
		"ball_launched", "pass_received", "pass_intercepted", "rebound_collected", "loose_contest_won", "duel_won_defender", "windup_stolen_run", "ball_landed":
			cue = CUE_BALL_TOUCH
		"slide_tackle_deflection", "windup_stolen_slide", "slide_tackle_dodged":
			cue = CUE_SLIDE_TACKLE
		"gk_clean_catch", "gk_rebound", "gk_high_pass_intercept", "shot_blocked", "cavadinha_intercepted":
			cue = CUE_SAVE_REBOUND
		"gk_pierced":
			cue = CUE_GOAL_CHEER
		"shot_off_target":
			if _is_near_goalpost(ev_pos):
				cue = CUE_POST_HIT
			else:
				cue = CUE_BALL_TOUCH
		"offside_called":
			cue = CUE_WHISTLE
		"border_hit":
			if _is_inside_goal_mouth(ev_pos) or stoppage_reason == "goal":
				cue = CUE_GOAL_CHEER
			elif _is_near_goalpost(ev_pos):
				cue = CUE_POST_HIT
			else:
				cue = CUE_WHISTLE

	if cue.is_empty():
		return ""

	play_cue(cue, pitch_mod, {
		"source": "subtick_event",
		"event_type": ev_type,
		"tick": int(ev.get("tick", 0)),
		"time": float(ev.get("time", 0.0)),
	})
	return cue


func update_turn_clock(
	turn_remaining: float,
	bank_remaining: float,
	is_planning: bool
) -> String:
	build_audio_bank()
	if not is_planning:
		_last_clock_tick_sec = -1
		return ""

	var active_rem: float = turn_remaining if turn_remaining > 0.0 else bank_remaining
	if active_rem <= 0.0 or active_rem > CLOCK_TICK_THRESHOLD_SEC:
		if active_rem > CLOCK_TICK_THRESHOLD_SEC + 0.5:
			_last_clock_tick_sec = -1
		return ""

	var sec_ceil: int = int(ceil(active_rem))
	if sec_ceil < 1 or sec_ceil > int(CLOCK_TICK_THRESHOLD_SEC):
		return ""
	if sec_ceil == _last_clock_tick_sec:
		return ""

	_last_clock_tick_sec = sec_ceil
	var tick_pitch: float = 1.18 if sec_ceil <= 3 else 1.0
	play_cue(CUE_CLOCK_TICK, tick_pitch, {
		"source": "turn_clock",
		"seconds_remaining": sec_ceil,
		"using_bank": turn_remaining <= 0.0,
	})
	return CUE_CLOCK_TICK


func on_tech_pause_started(team_id: int, remaining_sec: float = 45.0) -> void:
	play_cue(CUE_TECH_PAUSE_ALERT, 1.0, {
		"source": "tech_pause",
		"team_id": team_id,
		"remaining_sec": remaining_sec,
	})


func on_match_whistle(reason: String = "kickoff") -> void:
	play_cue(CUE_WHISTLE, 1.0, {
		"source": "match_whistle",
		"reason": reason,
	})


func play_cue(
	cue_name: String,
	pitch_scale: float = 1.0,
	meta: Dictionary = {}
) -> bool:
	build_audio_bank()
	if not _streams.has(cue_name):
		return false

	var entry: Dictionary = {
		"cue": cue_name,
		"pitch": pitch_scale,
		"muted": _muted,
		"meta": meta.duplicate(true),
	}
	_triggered_log.append(entry)
	sfx_triggered.emit(cue_name, entry)

	if _muted or _players.is_empty() or get_effective_cue_linear(cue_name) <= 0.001:
		return false

	var player: AudioStreamPlayer = _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	player.stream = _streams[cue_name] as AudioStreamWAV
	player.pitch_scale = clampf(pitch_scale, 0.5, 2.0)
	player.volume_db = get_effective_cue_db(cue_name)
	if player.is_inside_tree():
		player.play()
	return true


func set_muted(p_muted: bool, save_to_disk: bool = false) -> void:
	if _muted == p_muted:
		return
	_muted = p_muted
	if _muted:
		for player: AudioStreamPlayer in _players:
			if player != null and player.playing:
				player.stop()
	mute_changed.emit(_muted)
	settings_changed.emit(get_audio_settings())
	if save_to_disk:
		save_settings(_settings_path)


func is_muted() -> bool:
	return _muted


func toggle_mute() -> bool:
	set_muted(not _muted)
	return _muted


func get_audio_settings() -> Dictionary:
	return {
		"muted": _muted,
		"master": _master_volume,
		"sfx": _sfx_volume,
		"crowd": _crowd_volume,
		"ui_alerts": _ui_alerts_volume,
	}


func apply_audio_settings(settings: Dictionary, save_to_disk: bool = false) -> void:
	var prev_muted: bool = _muted
	var changed: bool = false
	if settings.has("muted"):
		var new_muted: bool = bool(settings["muted"])
		if _muted != new_muted:
			_muted = new_muted
			changed = true
			if _muted:
				for player: AudioStreamPlayer in _players:
					if player != null and player.playing:
						player.stop()
	if settings.has("master"):
		var nv: float = clampf(float(settings["master"]), 0.0, 1.0)
		if not is_equal_approx(_master_volume, nv):
			_master_volume = nv
			changed = true
	if settings.has("sfx"):
		var nsv: float = clampf(float(settings["sfx"]), 0.0, 1.0)
		if not is_equal_approx(_sfx_volume, nsv):
			_sfx_volume = nsv
			changed = true
	if settings.has("crowd"):
		var ncv: float = clampf(float(settings["crowd"]), 0.0, 1.0)
		if not is_equal_approx(_crowd_volume, ncv):
			_crowd_volume = ncv
			changed = true
	if settings.has("ui_alerts"):
		var nuv: float = clampf(float(settings["ui_alerts"]), 0.0, 1.0)
		if not is_equal_approx(_ui_alerts_volume, nuv):
			_ui_alerts_volume = nuv
			changed = true

	if prev_muted != _muted:
		mute_changed.emit(_muted)
	if changed or prev_muted != _muted:
		settings_changed.emit(get_audio_settings())
	if save_to_disk:
		save_settings(_settings_path)


func set_master_volume(v: float, save_to_disk: bool = false) -> void:
	apply_audio_settings({"master": v}, save_to_disk)


func set_sfx_volume(v: float, save_to_disk: bool = false) -> void:
	apply_audio_settings({"sfx": v}, save_to_disk)


func set_crowd_volume(v: float, save_to_disk: bool = false) -> void:
	apply_audio_settings({"crowd": v}, save_to_disk)


func set_ui_alerts_volume(v: float, save_to_disk: bool = false) -> void:
	apply_audio_settings({"ui_alerts": v}, save_to_disk)


func reset_audio_settings(save_to_disk: bool = false) -> void:
	apply_audio_settings({
		"muted": false,
		"master": 0.85,
		"sfx": 0.90,
		"crowd": 0.85,
		"ui_alerts": 0.85,
	}, save_to_disk)


func _get_category_volume(cue_name: String) -> float:
	match cue_name:
		CUE_GOAL_CHEER:
			return _crowd_volume
		CUE_WHISTLE, CUE_CLOCK_TICK, CUE_TECH_PAUSE_ALERT:
			return _ui_alerts_volume
		_:
			return _sfx_volume


func get_effective_cue_linear(cue_name: String) -> float:
	if _muted:
		return 0.0
	return clampf(_master_volume, 0.0, 1.0) * clampf(_get_category_volume(cue_name), 0.0, 1.0)


func get_effective_cue_db(cue_name: String) -> float:
	var lin: float = get_effective_cue_linear(cue_name)
	if lin <= 0.001:
		return -80.0
	return clampf(BASE_VOLUME_DB + linear_to_db(lin), -80.0, 0.0)


func save_settings(path: String = "") -> bool:
	var target_path: String = path if not path.is_empty() else _settings_path
	_settings_path = target_path
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("audio", "muted", _muted)
	cfg.set_value("audio", "master", _master_volume)
	cfg.set_value("audio", "sfx", _sfx_volume)
	cfg.set_value("audio", "crowd", _crowd_volume)
	cfg.set_value("audio", "ui_alerts", _ui_alerts_volume)
	return cfg.save(target_path) == OK


func load_settings(path: String = "") -> bool:
	var target_path: String = path if not path.is_empty() else _settings_path
	_settings_path = target_path
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(target_path) != OK:
		return false
	apply_audio_settings({
		"muted": bool(cfg.get_value("audio", "muted", _muted)),
		"master": float(cfg.get_value("audio", "master", _master_volume)),
		"sfx": float(cfg.get_value("audio", "sfx", _sfx_volume)),
		"crowd": float(cfg.get_value("audio", "crowd", _crowd_volume)),
		"ui_alerts": float(cfg.get_value("audio", "ui_alerts", _ui_alerts_volume)),
	}, false)
	return true


func get_stream(cue_name: String) -> AudioStreamWAV:
	build_audio_bank()
	return _streams.get(cue_name, null) as AudioStreamWAV


func get_cue_names() -> Array[String]:
	return ALL_CUES.duplicate()


func get_triggered_log() -> Array[Dictionary]:
	return _triggered_log.duplicate(true)


func clear_triggered_log() -> void:
	_triggered_log.clear()


func _is_inside_goal_mouth(pos: Vector2) -> bool:
	var on_goal_x: bool = (
		pos.x <= SimConstantsScript.GOAL_LEFT_X + 0.08
		or pos.x >= SimConstantsScript.GOAL_RIGHT_X - 0.08
	)
	if not on_goal_x:
		return false
	return (
		pos.y >= SimConstantsScript.GOAL_MIN_Y - SimConstantsScript.EPSILON
		and pos.y <= SimConstantsScript.GOAL_MAX_Y + SimConstantsScript.EPSILON
	)


func _is_near_goalpost(pos: Vector2) -> bool:
	var on_goal_x: bool = (
		pos.x <= SimConstantsScript.GOAL_LEFT_X + POST_HIT_MARGIN
		or pos.x >= SimConstantsScript.GOAL_RIGHT_X - POST_HIT_MARGIN
	)
	if not on_goal_x:
		return false
	return (
		absf(pos.y - SimConstantsScript.GOAL_MIN_Y) <= POST_HIT_MARGIN
		or absf(pos.y - SimConstantsScript.GOAL_MAX_Y) <= POST_HIT_MARGIN
	)


# ------------------------------------------------------------------------------
# Lightweight Procedural PCM WAV Synthesis (16-bit Mono @ 22050 Hz)
# ------------------------------------------------------------------------------
func _build_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var count: int = samples.size()
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(count * 2)
	for i: int in range(count):
		var s: float = clampf(samples[i], -1.0, 1.0)
		var q: int = clampi(int(round(s * 32767.0)), -32768, 32767)
		pcm.encode_s16(i * 2, q)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	return wav


func _pseudo_noise(idx: int) -> float:
	var x: float = sin(float(idx) * 12.9898 + 78.233) * 43758.5453
	return (x - floor(x)) * 2.0 - 1.0


func _synth_whistle() -> AudioStreamWAV:
	var dur: float = 0.34
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var phase: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = minf(1.0, t / 0.02) * minf(1.0, (dur - t) / 0.05)
		var trill: float = 0.5 + 0.5 * sin(TAU * 28.0 * t)
		var freq: float = lerpf(2780.0, 3140.0, trill)
		phase += TAU * freq / float(SAMPLE_RATE)
		var tone: float = sin(phase) * (0.65 + 0.35 * trill) + 0.15 * sin(phase * 2.0)
		buf[i] = tone * env * 0.42
	return _build_wav(buf)


func _synth_ball_touch() -> AudioStreamWAV:
	var dur: float = 0.12
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var phase: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / dur
		var env: float = exp(-t * 34.0)
		var freq: float = lerpf(155.0, 68.0, minf(1.0, u * 2.2))
		phase += TAU * freq / float(SAMPLE_RATE)
		var click: float = _pseudo_noise(i) * exp(-t * 140.0) * 0.35
		buf[i] = (sin(phase) * 0.80 + click) * env * 0.72
	return _build_wav(buf)


func _synth_windup() -> AudioStreamWAV:
	var dur: float = 0.24
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var phase: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / dur
		var env: float = sin(u * PI) * 0.45
		var freq: float = lerpf(240.0, 520.0, u * u)
		phase += TAU * freq / float(SAMPLE_RATE)
		buf[i] = (sin(phase) + 0.25 * sin(phase * 1.5)) * env
	return _build_wav(buf)


func _synth_slide_tackle() -> AudioStreamWAV:
	var dur: float = 0.28
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	var phase: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = minf(1.0, t / 0.025) * exp(-t * 7.5)
		lp = lerpf(lp, _pseudo_noise(i), 0.26)
		phase += TAU * lerpf(135.0, 52.0, t / dur) / float(SAMPLE_RATE)
		buf[i] = (lp * 0.65 + sin(phase) * exp(-t * 22.0) * 0.45) * env * 0.68
	return _build_wav(buf)


func _synth_post_hit() -> AudioStreamWAV:
	var dur: float = 0.42
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 9.5)
		var clang: float = (
			sin(TAU * 620.0 * t) * 0.50
			+ sin(TAU * 1185.0 * t) * 0.35
			+ sin(TAU * 1890.0 * t) * 0.22
		)
		buf[i] = clang * env * 0.62
	return _build_wav(buf)


func _synth_save_rebound() -> AudioStreamWAV:
	var dur: float = 0.16
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var phase: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 22.0)
		phase += TAU * lerpf(220.0, 108.0, t / dur) / float(SAMPLE_RATE)
		var slap: float = _pseudo_noise(i) * exp(-t * 70.0) * 0.55
		buf[i] = (sin(phase) * 0.65 + slap) * env * 0.72
	return _build_wav(buf)


func _synth_goal_cheer() -> AudioStreamWAV:
	var dur: float = 0.85
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var crowd_lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / dur
		var env: float = minf(1.0, t / 0.06) * minf(1.0, (dur - t) / 0.22)
		var chord: float = (
			sin(TAU * 523.25 * t) * 0.36
			+ sin(TAU * 659.25 * t) * 0.32
			+ sin(TAU * 783.99 * t) * 0.32
		)
		crowd_lp = lerpf(crowd_lp, _pseudo_noise(i), 0.18)
		var horn_fade: float = maxf(0.0, 1.0 - u * 1.1)
		buf[i] = (chord * horn_fade * 0.55 + crowd_lp * 0.45) * env * 0.58
	return _build_wav(buf)


func _synth_clock_tick() -> AudioStreamWAV:
	var dur: float = 0.055
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 68.0)
		buf[i] = sin(TAU * 1100.0 * t) * env * 0.52
	return _build_wav(buf)


func _synth_tech_pause_alert() -> AudioStreamWAV:
	var dur: float = 0.42
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var freq: float = 660.0 if t < 0.18 else 880.0
		var local_t: float = t if t < 0.18 else (t - 0.18)
		var env: float = minf(1.0, local_t / 0.015) * exp(-local_t * 10.0)
		buf[i] = (sin(TAU * freq * t) + 0.20 * sin(TAU * freq * 2.0 * t)) * env * 0.55
	return _build_wav(buf)
