class_name PlaybackController
extends Node

## Authoritative 20 Hz (int16 x1000) + sub-tick (1/60s) packet playback controller
## with Catmull-Rom / Hermite smooth interpolation and normal / slow-motion speed,
## running ZERO local physics simulation (GDD v1.7 Sections 2, 7.2, 8.2, 8.4).

signal frame_updated(frame_data: Dictionary)
signal subtick_event_triggered(event_data: Dictionary)
signal playback_finished(turn_number: int)

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TurnRecorderScript: GDScript = preload("res://core_sim/turn_recorder.gd")
const PacketCodecScript: GDScript = preload("res://core_sim/packet_codec.gd")
const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")

const NORMAL_SPEED: float = 1.0
const SLOW_MOTION_SPEED: float = 0.25
const MIN_SPEED: float = 0.05
const MAX_SPEED: float = 4.0

const BALL_GROUND_Y: float = 0.18
const BALL_AIRBORNE_PEAK_Y: float = 1.65

const DEFLECTION_EVENT_TYPES: Array[String] = [
	"gk_rebound",
	"shot_blocked",
	"slide_tackle_deflection",
	"windup_stolen_slide",
]

var pitch_view: PitchViewScript = null

var _recorder: TurnRecorderScript = null
var _frames: Array[Dictionary] = []
var _events: Array[Dictionary] = []
var _duration: float = 0.0
var _turn_number: int = 0
var _stoppage_reason: String = ""
var _clip_end_time: float = -1.0

var _playing: bool = false
var _playback_speed: float = NORMAL_SPEED
var _current_time: float = 0.0
var _next_event_idx: int = 0
var _last_frame: Dictionary = {}


func _process(delta: float) -> void:
	if _playing:
		step(delta)


func bind_pitch_view(view: PitchViewScript) -> void:
	pitch_view = view


# ------------------------------------------------------------------------------
# Hermite & Catmull-Rom Smooth Splines
# ------------------------------------------------------------------------------
static func catmull_rom(
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	p3: Vector2,
	t: float
) -> Vector2:
	var u: float = clampf(t, 0.0, 1.0)
	var u2: float = u * u
	var u3: float = u2 * u
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * u
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3
	)


static func hermite(
	p0: Vector2,
	m0: Vector2,
	p1: Vector2,
	m1: Vector2,
	t: float
) -> Vector2:
	var u: float = clampf(t, 0.0, 1.0)
	var u2: float = u * u
	var u3: float = u2 * u
	var h00: float = 2.0 * u3 - 3.0 * u2 + 1.0
	var h10: float = u3 - 2.0 * u2 + u
	var h01: float = -2.0 * u3 + 3.0 * u2
	var h11: float = u3 - u2
	return h00 * p0 + h10 * m0 + h01 * p1 + h11 * m1


# ------------------------------------------------------------------------------
# Packet Loading (20 Hz + Sub-Tick Events)
# ------------------------------------------------------------------------------
func load_packet_bytes(bytes: PackedByteArray) -> bool:
	var rec: TurnRecorderScript = PacketCodecScript.decode_turn_packet(bytes)
	return load_recorder(rec)


func load_packet_b64(b64: String) -> bool:
	if b64.is_empty():
		return false
	var raw: PackedByteArray = Marshalls.base64_to_raw(b64)
	return load_packet_bytes(raw)


func load_packet_dict(data: Dictionary) -> bool:
	var rec: TurnRecorderScript = PacketCodecScript.from_dict(data)
	return load_recorder(rec)


func load_recorder(rec: TurnRecorderScript) -> bool:
	_playing = false
	_current_time = 0.0
	_next_event_idx = 0
	_clip_end_time = -1.0
	_frames.clear()
	_events.clear()
	_recorder = rec
	if rec == null or rec.samples.is_empty():
		_duration = 0.0
		_turn_number = 0
		_stoppage_reason = ""
		return false

	_turn_number = rec.turn_number
	_duration = maxf(0.0, rec.duration)
	_stoppage_reason = rec.stoppage_reason

	for s: TurnRecorderScript.SampleFrame in rec.samples:
		var p_map: Dictionary = {}
		for ps: TurnRecorderScript.PlayerSample in s.players:
			p_map[ps.player_id] = Vector2(
				PacketCodecScript.dequantize_coord(ps.x_q),
				PacketCodecScript.dequantize_coord(ps.y_q)
			)
		var frame_time: float = float(s.tick) * SimConstantsScript.FIXED_DT
		_frames.append({
			"tick": s.tick,
			"time": frame_time,
			"ball_pos": Vector2(
				PacketCodecScript.dequantize_coord(s.ball_x_q),
				PacketCodecScript.dequantize_coord(s.ball_y_q)
			),
			"ball_owner_id": s.ball_owner_id,
			"ball_airborne": s.ball_airborne,
			"players": p_map,
		})

	if _duration <= 0.0 and _frames.size() > 0:
		_duration = float((_frames[_frames.size() - 1] as Dictionary)["time"])

	for ev: TurnRecorderScript.RecordedEvent in rec.events:
		_events.append({
			"tick": ev.tick,
			"time": ev.time,
			"seq": ev.seq,
			"type": ev.event_type,
			"actor_id": ev.actor_id,
			"target_id": ev.target_id,
			"pos": Vector2(
				PacketCodecScript.dequantize_coord(ev.x_q),
				PacketCodecScript.dequantize_coord(ev.y_q)
			),
		})

	if pitch_view != null:
		pitch_view.bind_playback_timeline(_frames, _events, _stoppage_reason)

	_last_frame = sample_at_time(0.0)
	if pitch_view != null:
		pitch_view.apply_interpolated_frame(_last_frame)
	return true


# ------------------------------------------------------------------------------
# Playback Controls & Stepping
# ------------------------------------------------------------------------------
func play() -> void:
	if _frames.is_empty():
		return
	var effective_end: float = _clip_end_time if _clip_end_time >= 0.0 else _duration
	if _current_time >= effective_end - SimConstantsScript.EPSILON:
		seek(0.0)
	_playing = true


func pause() -> void:
	_playing = false


func stop() -> void:
	_playing = false
	_clip_end_time = -1.0
	seek(0.0)


func set_clip_window(start_time: float, end_time: float) -> void:
	var s_t: float = clampf(start_time, 0.0, _duration)
	var e_t: float = clampf(maxf(s_t + 0.05, end_time), 0.0, _duration)
	_clip_end_time = e_t
	seek(s_t)


func clear_clip_window() -> void:
	_clip_end_time = -1.0


func seek(time_sec: float) -> void:
	_current_time = clampf(time_sec, 0.0, _duration)
	_next_event_idx = 0
	while _next_event_idx < _events.size():
		var ev: Dictionary = _events[_next_event_idx]
		if float(ev["time"]) <= _current_time + SimConstantsScript.EPSILON:
			_next_event_idx += 1
		else:
			break
	_last_frame = sample_at_time(_current_time)
	if pitch_view != null:
		pitch_view.apply_interpolated_frame(_last_frame)
	frame_updated.emit(_last_frame)


func set_speed(speed: float) -> void:
	_playback_speed = clampf(speed, MIN_SPEED, MAX_SPEED)


func get_speed() -> float:
	return _playback_speed


func set_slow_motion(enabled: bool, factor: float = SLOW_MOTION_SPEED) -> void:
	if enabled:
		set_speed(factor)
	else:
		set_speed(NORMAL_SPEED)


func is_slow_motion() -> bool:
	return _playback_speed < NORMAL_SPEED - SimConstantsScript.EPSILON


func is_playing() -> bool:
	return _playing


func get_current_time() -> float:
	return _current_time


func get_duration() -> float:
	return _duration


func get_turn_number() -> int:
	return _turn_number


func get_stoppage_reason() -> String:
	return _stoppage_reason


func get_event_count() -> int:
	return _events.size()


func get_sample_count() -> int:
	return _frames.size()


func get_frames() -> Array[Dictionary]:
	return _frames


func get_events() -> Array[Dictionary]:
	return _events


func get_recorder() -> TurnRecorderScript:
	return _recorder


func get_last_frame() -> Dictionary:
	return _last_frame


func step(delta: float) -> Dictionary:
	if _frames.is_empty():
		return {}

	var effective_end: float = _clip_end_time if _clip_end_time >= 0.0 else _duration
	var clamped_delta: float = maxf(0.0, delta)
	_current_time = minf(effective_end, _current_time + clamped_delta * _playback_speed)

	# Fire sub-tick events in strict monotonic order up to _current_time
	while _next_event_idx < _events.size():
		var ev: Dictionary = _events[_next_event_idx]
		if float(ev["time"]) <= _current_time + SimConstantsScript.EPSILON:
			_next_event_idx += 1
			subtick_event_triggered.emit(ev)
		else:
			break

	_last_frame = sample_at_time(_current_time)
	if pitch_view != null:
		pitch_view.apply_interpolated_frame(_last_frame)
	frame_updated.emit(_last_frame)

	if _current_time >= effective_end - SimConstantsScript.EPSILON:
		_playing = false
		playback_finished.emit(_turn_number)

	return _last_frame


func sample_at_time(t: float) -> Dictionary:
	if _frames.is_empty():
		return {}
	if _frames.size() == 1:
		var single: Dictionary = _frames[0]
		var single_players: Dictionary = single["players"] as Dictionary
		var zero_vels: Dictionary = {}
		for pid_var: Variant in single_players.keys():
			zero_vels[pid_var] = Vector2.ZERO
		return {
			"time": float(single["time"]),
			"ball_pos": single["ball_pos"] as Vector2,
			"ball_airborne": bool(single["ball_airborne"]),
			"ball_height": BALL_AIRBORNE_PEAK_Y if bool(single["ball_airborne"]) else BALL_GROUND_Y,
			"ball_owner_id": int(single["ball_owner_id"]),
			"players": single_players.duplicate(),
			"player_velocities": zero_vels,
		}

	var clamped_t: float = clampf(t, 0.0, _duration)
	var i1: int = 0
	for idx: int in range(_frames.size() - 1):
		var f_next: Dictionary = _frames[idx + 1]
		if clamped_t <= float(f_next["time"]) + SimConstantsScript.EPSILON:
			i1 = idx
			break
		i1 = idx

	var i2: int = mini(i1 + 1, _frames.size() - 1)
	var i0: int = maxi(i1 - 1, 0)
	var i3: int = mini(i2 + 1, _frames.size() - 1)

	var f0: Dictionary = _frames[i0]
	var f1: Dictionary = _frames[i1]
	var f2: Dictionary = _frames[i2]
	var f3: Dictionary = _frames[i3]

	var t1: float = float(f1["time"])
	var t2: float = float(f2["time"])
	var span: float = maxf(1e-6, t2 - t1)
	var u: float = clampf((clamped_t - t1) / span, 0.0, 1.0)

	var ball_pos: Vector2 = _interpolate_ball(f0, f1, f2, f3, t1, t2, clamped_t, u)
	var ball_airborne: bool = bool(f1["ball_airborne"]) or bool(f2["ball_airborne"])
	var ball_height: float = _compute_ball_height(clamped_t, ball_airborne)

	var players_interp: Dictionary = {}
	var player_vels: Dictionary = {}
	var p1_map: Dictionary = f1["players"] as Dictionary
	var p2_map: Dictionary = f2["players"] as Dictionary
	var p0_map: Dictionary = f0["players"] as Dictionary
	var p3_map: Dictionary = f3["players"] as Dictionary

	for pid_var: Variant in p1_map.keys():
		var pid: int = int(pid_var)
		var q1: Vector2 = p1_map[pid_var] as Vector2
		var q2: Vector2 = p2_map.get(pid_var, q1) as Vector2
		var q0: Vector2 = p0_map.get(pid_var, q1) as Vector2
		var q3: Vector2 = p3_map.get(pid_var, q2) as Vector2
		players_interp[pid] = catmull_rom(q0, q1, q2, q3, u)
		player_vels[pid] = (q2 - q1) / span if t2 > t1 + 1e-6 else Vector2.ZERO

	return {
		"time": clamped_t,
		"ball_pos": ball_pos,
		"ball_airborne": ball_airborne,
		"ball_height": ball_height,
		"ball_owner_id": int(f1["ball_owner_id"]) if u < 0.5 else int(f2["ball_owner_id"]),
		"players": players_interp,
		"player_velocities": player_vels,
	}


func _interpolate_ball(
	f0: Dictionary,
	f1: Dictionary,
	f2: Dictionary,
	f3: Dictionary,
	t1: float,
	t2: float,
	clamped_t: float,
	u: float
) -> Vector2:
	var b0: Vector2 = f0["ball_pos"] as Vector2
	var b1: Vector2 = f1["ball_pos"] as Vector2
	var b2: Vector2 = f2["ball_pos"] as Vector2
	var b3: Vector2 = f3["ball_pos"] as Vector2

	# Anchor sharp sub-tick deflection/rebound events inside (t1, t2) to avoid spline overshoot
	for ev: Dictionary in _events:
		var ev_t: float = float(ev["time"])
		if ev_t > t1 + SimConstantsScript.EPSILON and ev_t < t2 - SimConstantsScript.EPSILON:
			var ev_type: String = str(ev["type"])
			if DEFLECTION_EVENT_TYPES.has(ev_type):
				var ev_pos: Vector2 = ev["pos"] as Vector2
				if clamped_t <= ev_t:
					var sub_u0: float = clampf((clamped_t - t1) / maxf(1e-6, ev_t - t1), 0.0, 1.0)
					return b1.lerp(ev_pos, sub_u0)
				var sub_u1: float = clampf((clamped_t - ev_t) / maxf(1e-6, t2 - ev_t), 0.0, 1.0)
				return ev_pos.lerp(b2, sub_u1)

	return catmull_rom(b0, b1, b2, b3, u)


func _compute_ball_height(clamped_t: float, is_airborne: bool) -> float:
	if not is_airborne:
		return BALL_GROUND_Y
	# Find contiguous airborne window around clamped_t for smooth parabolic arc
	var start_t: float = clamped_t
	var end_t: float = clamped_t
	var cur_idx: int = 0
	for idx: int in range(_frames.size()):
		if float((_frames[idx] as Dictionary)["time"]) <= clamped_t + SimConstantsScript.EPSILON:
			cur_idx = idx
	var s_idx: int = cur_idx
	while s_idx > 0 and bool((_frames[s_idx - 1] as Dictionary)["ball_airborne"]):
		s_idx -= 1
	var e_idx: int = cur_idx
	while e_idx < _frames.size() - 1 and bool((_frames[e_idx + 1] as Dictionary)["ball_airborne"]):
		e_idx += 1
	start_t = float((_frames[s_idx] as Dictionary)["time"])
	end_t = float((_frames[e_idx] as Dictionary)["time"])
	var span: float = maxf(0.1, end_t - start_t)
	var arc_u: float = clampf((clamped_t - start_t) / span, 0.0, 1.0)
	var arc: float = 4.0 * arc_u * (1.0 - arc_u)
	return BALL_GROUND_Y + arc * (BALL_AIRBORNE_PEAK_Y - BALL_GROUND_Y)
