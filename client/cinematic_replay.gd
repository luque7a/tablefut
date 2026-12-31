class_name CinematicReplayController
extends Node

## Cinematic slow-motion Replay System driving dynamic camera arcs directly from
## stored 20 Hz (int16 x1000) packets + sub-tick events without running CoreSim
## (GDD v1.7 Sections 2, 7.2, 7.4, 8.4).

signal replay_started(highlight: Dictionary)
signal replay_camera_updated(cam_pos: Vector3, look_target: Vector3, speed: float)
signal replay_finished(highlight: Dictionary)

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TurnRecorderScript: GDScript = preload("res://core_sim/turn_recorder.gd")
const PacketCodecScript: GDScript = preload("res://core_sim/packet_codec.gd")
const PlaybackControllerScript: GDScript = preload("res://client/playback_controller.gd")
const CameraRigScript: GDScript = preload("res://client/camera_rig.gd")
const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")

const HIGHLIGHT_GOAL: String = "goal"
const HIGHLIGHT_HARD_SAVE: String = "hard_save"
const HIGHLIGHT_SAVING_SLIDE: String = "saving_slide_tackle"
const HIGHLIGHT_MANUAL: String = "manual_turn"

const PRIO_GOAL: int = 100
const PRIO_HARD_SAVE: int = 80
const PRIO_SAVING_SLIDE: int = 70
const PRIO_MANUAL: int = 10

var auto_replay_enabled: bool = true

var _playback: PlaybackControllerScript = null
var _camera_rig: CameraRigScript = null
var _pitch_view: PitchViewScript = null

var _history: Array[Dictionary] = [] # { "turn_number", "packet_bytes", "packet_b64", "packet_dict", "highlights" }
var _replaying: bool = false
var _active_highlight: Dictionary = {}
var _active_history_idx: int = -1
var _last_cam_pos: Vector3 = Vector3.ZERO
var _last_look_target: Vector3 = Vector3.ZERO


func bind_controllers(
	p_playback: PlaybackControllerScript,
	p_camera_rig: CameraRigScript,
	p_pitch_view: PitchViewScript = null
) -> void:
	if _playback != null:
		if _playback.frame_updated.is_connected(_on_playback_frame_updated):
			_playback.frame_updated.disconnect(_on_playback_frame_updated)
		if _playback.playback_finished.is_connected(_on_playback_finished):
			_playback.playback_finished.disconnect(_on_playback_finished)

	_playback = p_playback
	_camera_rig = p_camera_rig
	_pitch_view = p_pitch_view

	if _playback != null:
		_playback.frame_updated.connect(_on_playback_frame_updated)
		_playback.playback_finished.connect(_on_playback_finished)


# ------------------------------------------------------------------------------
# Turn Packet History & Reconnect Snapshot Ingestion
# ------------------------------------------------------------------------------
func clear_history() -> void:
	_history.clear()


func get_history_count() -> int:
	return _history.size()


func record_turn_packet_b64(packet_b64: String) -> Dictionary:
	if packet_b64.is_empty():
		return {}
	var raw: PackedByteArray = Marshalls.base64_to_raw(packet_b64)
	return record_turn_packet_bytes(raw, packet_b64)


func record_turn_packet_bytes(packet_bytes: PackedByteArray, optional_b64: String = "") -> Dictionary:
	var rec: TurnRecorderScript = PacketCodecScript.decode_turn_packet(packet_bytes)
	if rec == null:
		return {}
	var highlights: Array[Dictionary] = analyze_recorder_highlights(rec)
	var b64_val: String = optional_b64 if not optional_b64.is_empty() else Marshalls.raw_to_base64(packet_bytes)
	var entry: Dictionary = {
		"turn_number": rec.turn_number,
		"packet_bytes": packet_bytes,
		"packet_b64": b64_val,
		"packet_dict": {},
		"highlights": highlights,
	}
	_history.append(entry)
	return entry


func record_turn_packet_dict(packet_dict: Dictionary) -> Dictionary:
	var rec: TurnRecorderScript = PacketCodecScript.from_dict(packet_dict)
	if rec == null:
		return {}
	var packet_bytes: PackedByteArray = PacketCodecScript.encode_turn_packet(rec)
	var highlights: Array[Dictionary] = analyze_recorder_highlights(rec)
	var entry: Dictionary = {
		"turn_number": rec.turn_number,
		"packet_bytes": packet_bytes,
		"packet_b64": Marshalls.raw_to_base64(packet_bytes),
		"packet_dict": packet_dict,
		"highlights": highlights,
	}
	_history.append(entry)
	return entry


func load_turn_history(turn_history: Array) -> int:
	clear_history()
	var loaded: int = 0
	for item: Variant in turn_history:
		if not (item is Dictionary):
			continue
		var hd: Dictionary = item as Dictionary
		var b64: String = str(hd.get("packet_b64", ""))
		if not b64.is_empty():
			var e: Dictionary = record_turn_packet_b64(b64)
			if not e.is_empty():
				loaded += 1
				continue
		var pkt_var: Variant = hd.get("packet", {})
		if pkt_var is Dictionary and not (pkt_var as Dictionary).is_empty():
			var e2: Dictionary = record_turn_packet_dict(pkt_var as Dictionary)
			if not e2.is_empty():
				loaded += 1
	return loaded


func get_highlight_history() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for idx: int in range(_history.size()):
		var entry: Dictionary = _history[idx]
		var h_arr: Array = entry.get("highlights", []) as Array
		for h_var: Variant in h_arr:
			var h: Dictionary = (h_var as Dictionary).duplicate()
			h["history_index"] = idx
			h["turn_number"] = int(entry.get("turn_number", 0))
			list.append(h)
	return list


func has_highlights_for_index(history_index: int) -> bool:
	var idx: int = _resolve_history_index(history_index)
	if idx < 0:
		return false
	var entry: Dictionary = _history[idx]
	return not (entry.get("highlights", []) as Array).is_empty()


func has_any_highlights() -> bool:
	return not get_highlight_history().is_empty()


## Saving slide tackles stay in history for manual replays (KEY_C / HUD button),
## but they never trigger the automatic cinematic replay on their own: only
## goals and hard saves auto-play.
static func highlights_include_auto_replay(highlights: Array) -> bool:
	for h_var: Variant in highlights:
		if not (h_var is Dictionary):
			continue
		var kind: String = str((h_var as Dictionary).get("kind", ""))
		if kind != HIGHLIGHT_SAVING_SLIDE:
			return true
	return false


# ------------------------------------------------------------------------------
# Highlight Analyzer (Goals, Hard Saves, Saving Slide Tackles)
# ------------------------------------------------------------------------------
static func analyze_recorder_highlights(rec: TurnRecorderScript) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if rec == null or rec.samples.is_empty():
		return found

	var duration: float = maxf(0.1, rec.duration)
	var eps: float = SimConstantsScript.EPSILON

	# 1. Goals
	if rec.stoppage_reason == "goal":
		var goal_t: float = duration
		var goal_pos: Vector2 = Vector2(SimConstantsScript.GOAL_RIGHT_X, SimConstantsScript.CENTER_Y)
		var scorer_id: int = -1
		for ev: TurnRecorderScript.RecordedEvent in rec.events:
			if ev.event_type == "border_hit":
				var ep: Vector2 = Vector2(
					PacketCodecScript.dequantize_coord(ev.x_q),
					PacketCodecScript.dequantize_coord(ev.y_q)
				)
				if (
					(ep.x <= SimConstantsScript.FIELD_MIN_X + 0.05 or ep.x >= SimConstantsScript.FIELD_MAX_X - 0.05)
					and ep.y >= SimConstantsScript.GOAL_MIN_Y - 0.05
					and ep.y <= SimConstantsScript.GOAL_MAX_Y + 0.05
				):
					goal_t = ev.time
					goal_pos = ep
					scorer_id = ev.actor_id
					break
		found.append({
			"kind": HIGHLIGHT_GOAL,
			"priority": PRIO_GOAL,
			"label": "GOL!",
			"turn_number": rec.turn_number,
			"peak_time": goal_t,
			"clip_start": maxf(0.0, goal_t - 0.90),
			"clip_end": minf(duration, goal_t + 0.35),
			"focus_pos": goal_pos,
			"actor_id": scorer_id,
			"slow_min": 0.22,
		})

	# 2. Hard Saves (gk_rebound, gk_high_pass_intercept, or shot-stopping gk_clean_catch)
	var had_shot_event: bool = false
	for ev: TurnRecorderScript.RecordedEvent in rec.events:
		if ev.event_type == "ball_launched" and ev.target_id < 0:
			had_shot_event = true
		elif ev.event_type == "gk_rebound" or ev.event_type == "gk_high_pass_intercept" or (ev.event_type == "gk_clean_catch" and had_shot_event):
			var save_pos: Vector2 = Vector2(
				PacketCodecScript.dequantize_coord(ev.x_q),
				PacketCodecScript.dequantize_coord(ev.y_q)
			)
			found.append({
				"kind": HIGHLIGHT_HARD_SAVE,
				"priority": PRIO_HARD_SAVE,
				"label": "DEFESA DIFÍCIL!",
				"turn_number": rec.turn_number,
				"peak_time": ev.time,
				"clip_start": maxf(0.0, ev.time - 0.80),
				"clip_end": minf(duration, ev.time + 0.55),
				"focus_pos": save_pos,
				"actor_id": ev.actor_id,
				"slow_min": 0.25,
			})

	# 3. Saving Slide Tackles (windup_stolen_slide / slide_tackle_deflection)
	for ev: TurnRecorderScript.RecordedEvent in rec.events:
		if ev.event_type == "windup_stolen_slide" or ev.event_type == "slide_tackle_deflection":
			var slide_pos: Vector2 = Vector2(
				PacketCodecScript.dequantize_coord(ev.x_q),
				PacketCodecScript.dequantize_coord(ev.y_q)
			)
			found.append({
				"kind": HIGHLIGHT_SAVING_SLIDE,
				"priority": PRIO_SAVING_SLIDE,
				"label": "CARRINHO SALVADOR!",
				"turn_number": rec.turn_number,
				"peak_time": ev.time,
				"clip_start": maxf(0.0, ev.time - 0.70),
				"clip_end": minf(duration, ev.time + 0.55),
				"focus_pos": slide_pos,
				"actor_id": ev.actor_id,
				"slow_min": 0.28,
			})

	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = int(a.get("priority", 0))
		var pb: int = int(b.get("priority", 0))
		if pa != pb:
			return pa > pb
		return float(a.get("peak_time", 0.0)) < float(b.get("peak_time", 0.0)) - eps
	)
	return found


# ------------------------------------------------------------------------------
# Replay Playback Control & Dynamic Camera Choreography
# ------------------------------------------------------------------------------
func is_replaying() -> bool:
	return _replaying


func get_active_highlight() -> Dictionary:
	return _active_highlight.duplicate()


func get_last_camera_pose() -> Dictionary:
	return {
		"cam_pos": _last_cam_pos,
		"look_target": _last_look_target,
	}


func start_highlight_replay(history_index: int = -1, highlight_idx: int = 0) -> bool:
	if _playback == null or _camera_rig == null:
		return false
	var idx: int = _resolve_history_index(history_index)
	if idx < 0:
		return false
	var entry: Dictionary = _history[idx]
	var highlights: Array = entry.get("highlights", []) as Array
	if highlights.is_empty():
		return false
	var clamped_h: int = clampi(highlight_idx, 0, highlights.size() - 1)
	var chosen: Dictionary = (highlights[clamped_h] as Dictionary).duplicate()
	return _begin_replay_with_highlight(idx, entry, chosen)


func start_turn_replay(history_index: int = -1, slow_factor: float = 0.28) -> bool:
	if _playback == null or _camera_rig == null:
		return false
	var idx: int = _resolve_history_index(history_index)
	if idx < 0:
		return false
	var entry: Dictionary = _history[idx]
	var bytes: PackedByteArray = entry.get("packet_bytes", PackedByteArray()) as PackedByteArray
	var rec: TurnRecorderScript = PacketCodecScript.decode_turn_packet(bytes)
	if rec == null:
		return false
	var dur: float = maxf(0.1, rec.duration)
	var focus: Vector2 = SimConstantsScript.KICKOFF_POS
	if not rec.samples.is_empty():
		var mid_s: TurnRecorderScript.SampleFrame = rec.samples[rec.samples.size() / 2]
		focus = Vector2(
			PacketCodecScript.dequantize_coord(mid_s.ball_x_q),
			PacketCodecScript.dequantize_coord(mid_s.ball_y_q)
		)
	var manual_h: Dictionary = {
		"kind": HIGHLIGHT_MANUAL,
		"priority": PRIO_MANUAL,
		"label": "REPLAY TURNO %d" % rec.turn_number,
		"turn_number": rec.turn_number,
		"peak_time": dur * 0.5,
		"clip_start": 0.0,
		"clip_end": dur,
		"focus_pos": focus,
		"actor_id": -1,
		"slow_min": clampf(slow_factor, 0.15, 0.65),
	}
	return _begin_replay_with_highlight(idx, entry, manual_h)


func play_latest_highlight_or_turn() -> bool:
	if _history.is_empty():
		return false
	# Prefer most recent highlight turn if any exists
	for idx: int in range(_history.size() - 1, -1, -1):
		if has_highlights_for_index(idx):
			return start_highlight_replay(idx, 0)
	return start_turn_replay(_history.size() - 1)


func step_replay(delta: float) -> Dictionary:
	if not _replaying or _playback == null:
		return {}
	return _playback.step(delta)


func skip_replay() -> void:
	if not _replaying:
		return
	var finished_h: Dictionary = _active_highlight.duplicate()
	_replaying = false
	_active_highlight = {}
	_active_history_idx = -1
	if _playback != null:
		_playback.pause()
		_playback.clear_clip_window()
		_playback.set_speed(PlaybackControllerScript.NORMAL_SPEED)
	if _camera_rig != null:
		_camera_rig.exit_cinematic_mode()
	replay_finished.emit(finished_h)


func _begin_replay_with_highlight(
	history_idx: int,
	entry: Dictionary,
	highlight: Dictionary
) -> bool:
	var bytes: PackedByteArray = entry.get("packet_bytes", PackedByteArray()) as PackedByteArray
	if not _playback.load_packet_bytes(bytes):
		return false

	_active_history_idx = history_idx
	_active_highlight = highlight
	_replaying = true

	var clip_start: float = float(highlight.get("clip_start", 0.0))
	var clip_end: float = float(highlight.get("clip_end", _playback.get_duration()))
	_camera_rig.enter_cinematic_mode()
	_playback.set_clip_window(clip_start, clip_end)
	_update_dynamic_camera_and_speed(_playback.get_last_frame(), 1.0)
	_playback.play()

	replay_started.emit(_active_highlight.duplicate())
	return true


func _on_playback_frame_updated(frame_data: Dictionary) -> void:
	if not _replaying:
		return
	_update_dynamic_camera_and_speed(frame_data, 0.28)


func _on_playback_finished(_turn_num: int) -> void:
	if not _replaying:
		return
	var finished_h: Dictionary = _active_highlight.duplicate()
	_replaying = false
	_active_highlight = {}
	_active_history_idx = -1
	if _playback != null:
		_playback.clear_clip_window()
		_playback.set_speed(PlaybackControllerScript.NORMAL_SPEED)
	if _camera_rig != null:
		_camera_rig.exit_cinematic_mode()
	replay_finished.emit(finished_h)


func _update_dynamic_camera_and_speed(frame_data: Dictionary, smooth_weight: float) -> void:
	if _playback == null or _camera_rig == null:
		return

	var cur_t: float = _playback.get_current_time()
	var clip_start: float = float(_active_highlight.get("clip_start", 0.0))
	var clip_end: float = float(_active_highlight.get("clip_end", maxf(0.1, _playback.get_duration())))
	var peak_t: float = float(_active_highlight.get("peak_time", 0.5 * (clip_start + clip_end)))
	var progress: float = clampf((cur_t - clip_start) / maxf(0.05, clip_end - clip_start), 0.0, 1.0)

	# Variable slow-motion curve around peak moment
	var slow_min: float = float(_active_highlight.get("slow_min", 0.25))
	var dist_peak: float = absf(cur_t - peak_t)
	var dynamic_speed: float = slow_min
	if dist_peak > 0.26:
		var ease_t: float = clampf((dist_peak - 0.26) / 0.45, 0.0, 1.0)
		dynamic_speed = lerpf(slow_min, 0.56, ease_t)
	_playback.set_speed(dynamic_speed)

	var kind: String = str(_active_highlight.get("kind", HIGHLIGHT_MANUAL))
	var focus_sim: Vector2 = _active_highlight.get("focus_pos", SimConstantsScript.KICKOFF_POS) as Vector2
	var ball_sim: Vector2 = frame_data.get("ball_pos", focus_sim) as Vector2
	var look_sim: Vector2 = ball_sim.lerp(focus_sim, clampf(0.35 + progress * 0.45, 0.0, 1.0))

	var cam_pos: Vector3 = Vector3.ZERO
	var fov_deg: float = 34.0
	var dir_to_mid: float = 1.0 if focus_sim.x < SimConstantsScript.MIDFIELD_X else -1.0

	match kind:
		HIGHLIGHT_GOAL:
			var angle: float = lerpf(-0.65, 0.55, progress)
			var radius: float = lerpf(6.2, 4.3, progress)
			var cam_h: float = lerpf(3.5, 2.25, progress)
			var side_sign: float = -1.0 if focus_sim.y >= SimConstantsScript.CENTER_Y else 1.0
			cam_pos = Vector3(
				look_sim.x + dir_to_mid * cos(angle) * radius,
				cam_h,
				look_sim.y + side_sign * sin(angle * 0.8 + 0.55) * radius * 0.85
			)
			fov_deg = lerpf(36.0, 29.5, progress)
		HIGHLIGHT_HARD_SAVE:
			var sweep_z: float = lerpf(-3.2, 3.2, progress)
			var radius_s: float = lerpf(5.2, 3.8, progress)
			cam_pos = Vector3(
				focus_sim.x + dir_to_mid * radius_s,
				lerpf(3.2, 2.15, progress),
				clampf(focus_sim.y + sweep_z, 0.5, 11.5)
			)
			fov_deg = lerpf(34.0, 28.5, progress)
		HIGHLIGHT_SAVING_SLIDE:
			var orbit_ang: float = lerpf(-0.85, 0.85, progress)
			var radius_t: float = lerpf(4.9, 3.9, progress)
			var z_sign: float = 1.0 if look_sim.y < SimConstantsScript.CENTER_Y else -1.0
			cam_pos = Vector3(
				look_sim.x + sin(orbit_ang) * radius_t,
				lerpf(2.85, 2.10, progress),
				look_sim.y + z_sign * cos(orbit_ang * 0.65) * radius_t
			)
			fov_deg = lerpf(35.0, 30.5, progress)
		_:
			var m_ang: float = lerpf(-0.45, 0.45, progress)
			cam_pos = Vector3(
				look_sim.x + sin(m_ang) * 7.2,
				lerpf(5.2, 4.2, progress),
				look_sim.y + 7.2 * cos(m_ang * 0.5)
			)
			fov_deg = 36.0

	var look_target: Vector3 = Vector3(look_sim.x, 0.42, look_sim.y)
	_last_cam_pos = cam_pos
	_last_look_target = look_target
	_camera_rig.apply_cinematic_pose(cam_pos, look_target, fov_deg, smooth_weight)
	replay_camera_updated.emit(cam_pos, look_target, dynamic_speed)


func _resolve_history_index(history_index: int) -> int:
	if _history.is_empty():
		return -1
	if history_index < 0:
		return _history.size() - 1
	if history_index >= _history.size():
		return -1
	return history_index
