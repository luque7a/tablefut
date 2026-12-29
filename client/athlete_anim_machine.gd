class_name AthleteAnimMachine
extends RefCounted

## Sub-tick synchronized procedural animation state machine for stylized 3D miniatures
## (GDD v1.7 Sections 2, 8.4 — purely visual, zero CoreSim dependency).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")

enum AnimState {
	IDLE = 0,
	RUN = 1,
	DRIBBLE = 2,
	WINDUP = 3,
	PASS = 4,
	SHOOT = 5,
	RECEIVE_PAUSE_020S = 6,
	SLIDE_TACKLE = 7,
	GK_DIVE = 8,
}

const STATE_NAMES: Array[String] = [
	"idle",
	"run",
	"dribble",
	"windup",
	"pass",
	"shoot",
	"receive_pause_020s",
	"slide_tackle",
	"gk_dive",
]

const STATE_PRIORITIES: Dictionary = {
	AnimState.IDLE: 0,
	AnimState.RUN: 1,
	AnimState.DRIBBLE: 2,
	AnimState.WINDUP: 3,
	AnimState.PASS: 4,
	AnimState.SHOOT: 5,
	AnimState.RECEIVE_PAUSE_020S: 6,
	AnimState.SLIDE_TACKLE: 7,
	AnimState.GK_DIVE: 8,
}

const SPEED_MOVE_THRESHOLD: float = 0.12
const SPEED_SLIDE_THRESHOLD: float = 3.25
const PASS_CLIP_DURATION: float = 0.32
const SHOOT_CLIP_DURATION: float = 0.42
const SLIDE_TAIL_DURATION: float = 0.22
const GK_DIVE_LEAD_TIME: float = 0.10
const GK_DIVE_FOLLOW_TIME: float = 0.45


class PoseResult:
	extends RefCounted

	var state: int = AnimState.IDLE
	var state_name: String = "idle"
	var progress: float = 0.0
	var body_offset: Vector3 = Vector3.ZERO
	var body_rot: Vector3 = Vector3.ZERO
	var torso_rot: Vector3 = Vector3.ZERO
	var head_rot: Vector3 = Vector3.ZERO
	var left_arm_rot: Vector3 = Vector3.ZERO
	var right_arm_rot: Vector3 = Vector3.ZERO
	var left_leg_rot: Vector3 = Vector3.ZERO
	var right_leg_rot: Vector3 = Vector3.ZERO
	var aura_visible: bool = false
	var aura_color: Color = Color(1.0, 0.85, 0.2, 0.6)
	var aura_scale: float = 1.0


var player_id: int = -1
var team_id: int = 0
var is_goalkeeper: bool = false

var current_state: int = AnimState.IDLE
var state_start_time: float = 0.0
var state_duration: float = 0.25
var dive_side: float = 1.0

var _intervals: Array[Dictionary] = [] # { "state": int, "start": float, "end": float, "dive_side": float }


static func state_to_name(p_state: int) -> String:
	if p_state >= 0 and p_state < STATE_NAMES.size():
		return STATE_NAMES[p_state]
	return "idle"


func reset() -> void:
	_intervals.clear()
	current_state = AnimState.IDLE
	state_start_time = 0.0
	state_duration = 0.25
	dive_side = 1.0


func get_state_name() -> String:
	return state_to_name(current_state)


func get_intervals() -> Array[Dictionary]:
	return _intervals.duplicate(true)


func has_interval_for_state(p_state: int) -> bool:
	for iv: Dictionary in _intervals:
		if int(iv.get("state", -1)) == p_state:
			return true
	return false


func bind_packet_timeline(
	frames: Array[Dictionary],
	events: Array[Dictionary],
	stoppage_reason: String,
	p_player_id: int,
	p_is_goalkeeper: bool
) -> void:
	player_id = p_player_id
	is_goalkeeper = p_is_goalkeeper
	_intervals.clear()

	# Track whether player used Antecipacao (4.0 casas/s sprint that is NOT a slide tackle)
	var antecipacao_windows: Array[Vector2] = []
	for ev: Dictionary in events:
		if str(ev.get("type", "")) == "skill_triggered" and int(ev.get("actor_id", -1)) == player_id:
			var ev_t: float = float(ev.get("time", 0.0))
			# Distinguish Antecipacao vs sprint safely: check if player never holds ball during high-speed burst
			# We also confirm against slide events below.
			antecipacao_windows.append(Vector2(ev_t, ev_t + 0.80))

	# 1. Analyze sub-tick events for windup, pass/shoot, receive_pause_020s, slide_tackle, gk_dive
	var active_windup_start: float = -1.0
	var launch_indices: Array[int] = []
	for idx: int in range(events.size()):
		var ev: Dictionary = events[idx]
		var ev_type: String = str(ev.get("type", ""))
		var ev_t: float = float(ev.get("time", 0.0))
		var actor_id: int = int(ev.get("actor_id", -1))
		var target_id: int = int(ev.get("target_id", -1))

		if ev_type == "windup_started" and actor_id == player_id:
			active_windup_start = ev_t
		elif (ev_type == "windup_stolen_run" or ev_type == "windup_stolen_slide") and target_id == player_id:
			if active_windup_start >= 0.0:
				_add_interval(AnimState.WINDUP, active_windup_start, maxf(active_windup_start + 0.04, ev_t))
				active_windup_start = -1.0
		elif ev_type == "ball_launched" and actor_id == player_id:
			var wu_start: float = active_windup_start
			if wu_start >= 0.0:
				_add_interval(AnimState.WINDUP, wu_start, maxf(wu_start + 0.04, ev_t))
				active_windup_start = -1.0
			launch_indices.append(idx)
		elif ev_type == "control_pause_started" and actor_id == player_id:
			_add_interval(
				AnimState.RECEIVE_PAUSE_020S,
				ev_t,
				ev_t + SimConstantsScript.RECEPTION_CONTROL_PAUSE
			)
		elif (ev_type == "slide_tackle_deflection" or ev_type == "windup_stolen_slide") and actor_id == player_id:
			var s_start: float = _find_high_speed_start(frames, ev_t)
			_add_interval(AnimState.SLIDE_TACKLE, s_start, ev_t + SLIDE_TAIL_DURATION)
		elif ev_type == "slide_tackle_dodged" and target_id == player_id:
			var sd_start: float = _find_high_speed_start(frames, ev_t)
			_add_interval(AnimState.SLIDE_TACKLE, sd_start, ev_t + SLIDE_TAIL_DURATION)
		elif (
			is_goalkeeper
			and actor_id == player_id
			and ev_type == "gk_dive"
		):
			var gk_pos_d: Vector2 = _sample_player_pos_at(frames, ev_t)
			var dive_target_pos: Vector2 = ev.get("pos", gk_pos_d) as Vector2
			var dive_side_val: float = _compute_gk_dive_side(gk_pos_d, dive_target_pos, frames, ev_t)
			_add_interval(
				AnimState.GK_DIVE,
				ev_t + 0.04,
				ev_t + 0.65,
				dive_side_val
			)
		elif (
			is_goalkeeper
			and actor_id == player_id
			and (
				ev_type == "gk_clean_catch"
				or ev_type == "gk_rebound"
				or ev_type == "gk_pierced"
				or ev_type == "gk_high_pass_intercept"
			)
		):
			var gk_pos: Vector2 = _sample_player_pos_at(frames, ev_t)
			var impact_pos: Vector2 = ev.get("pos", gk_pos) as Vector2
			var side_val: float = _compute_gk_dive_side(gk_pos, impact_pos, frames, ev_t)
			_add_interval(
				AnimState.GK_DIVE,
				maxf(0.0, ev_t - GK_DIVE_LEAD_TIME),
				ev_t + GK_DIVE_FOLLOW_TIME,
				side_val
			)

	if active_windup_start >= 0.0:
		var fallback_end: float = active_windup_start + 0.50
		if not frames.is_empty():
			fallback_end = minf(fallback_end, float((frames[frames.size() - 1] as Dictionary).get("time", fallback_end)))
		_add_interval(AnimState.WINDUP, active_windup_start, maxf(active_windup_start + 0.05, fallback_end))

	# Classify each ball_launched event as PASS vs SHOOT using downstream sub-tick events
	for l_i: int in range(launch_indices.size()):
		var ev_idx: int = launch_indices[l_i]
		var launch_ev: Dictionary = events[ev_idx]
		var launch_t: float = float(launch_ev.get("time", 0.0))
		var next_launch_t: float = 9999.0
		if l_i + 1 < launch_indices.size():
			next_launch_t = float((events[launch_indices[l_i + 1]] as Dictionary).get("time", 9999.0))
		var is_shot: bool = _classify_launch_is_shot(launch_ev, events, ev_idx, next_launch_t, stoppage_reason, frames)
		var clip_state: int = AnimState.SHOOT if is_shot else AnimState.PASS
		var clip_dur: float = SHOOT_CLIP_DURATION if is_shot else PASS_CLIP_DURATION
		_add_interval(clip_state, launch_t, launch_t + clip_dur)

	# 2. Detect pure slide tackles from 20 Hz velocity bursts (~4.0 casas/s without ball ownership)
	if frames.size() >= 2:
		var burst_start: float = -1.0
		var burst_end: float = -1.0
		for f_idx: int in range(frames.size() - 1):
			var f0: Dictionary = frames[f_idx]
			var f1: Dictionary = frames[f_idx + 1]
			var t0: float = float(f0.get("time", 0.0))
			var t1: float = float(f1.get("time", t0))
			var dt: float = t1 - t0
			if dt <= 1e-5:
				continue
			var p0_map: Dictionary = f0.get("players", {}) as Dictionary
			var p1_map: Dictionary = f1.get("players", {}) as Dictionary
			if not p0_map.has(player_id) or not p1_map.has(player_id):
				continue
			var pos0: Vector2 = p0_map[player_id] as Vector2
			var pos1: Vector2 = p1_map[player_id] as Vector2
			var seg_speed: float = pos0.distance_to(pos1) / dt
			var owns_ball: bool = (int(f0.get("ball_owner_id", -1)) == player_id or int(f1.get("ball_owner_id", -1)) == player_id)
			var is_slide_burst: bool = (seg_speed >= SPEED_SLIDE_THRESHOLD and not owns_ball)
			if is_slide_burst:
				var suppressed_by_skill: bool = false
				for win: Vector2 in antecipacao_windows:
					if t0 >= win.x - 0.05 and t0 <= win.y:
						# Only treat as non-slide if an interception event matches, or keep safe:
						# check if any pass_intercepted event happened for player_id
						for ev: Dictionary in events:
							if str(ev.get("type", "")) == "pass_intercepted" and int(ev.get("actor_id", -1)) == player_id:
								suppressed_by_skill = true
								break
				if not suppressed_by_skill:
					if burst_start < 0.0:
						burst_start = t0
					burst_end = t1
					continue
			if burst_start >= 0.0:
				_add_interval(AnimState.SLIDE_TACKLE, burst_start, burst_end + 0.18)
				burst_start = -1.0
				burst_end = -1.0
		if burst_start >= 0.0:
			_add_interval(AnimState.SLIDE_TACKLE, burst_start, burst_end + 0.18)


func on_subtick_event(
	ev: Dictionary,
	is_shot_hint: bool = false,
	gk_pos: Vector2 = Vector2.ZERO,
	facing: Vector2 = Vector2.RIGHT
) -> void:
	var ev_type: String = str(ev.get("type", ""))
	var ev_t: float = float(ev.get("time", 0.0))
	var actor_id: int = int(ev.get("actor_id", -1))
	var target_id: int = int(ev.get("target_id", -1))

	if ev_type == "windup_started" and actor_id == player_id:
		_add_interval(AnimState.WINDUP, ev_t, ev_t + 0.50)
	elif ev_type == "ball_launched" and actor_id == player_id:
		_trim_active_windup(ev_t)
		var st: int = AnimState.SHOOT if (is_shot_hint or target_id < 0) else AnimState.PASS
		var dur: float = SHOOT_CLIP_DURATION if st == AnimState.SHOOT else PASS_CLIP_DURATION
		_add_interval(st, ev_t, ev_t + dur)
	elif ev_type == "control_pause_started" and actor_id == player_id:
		_add_interval(AnimState.RECEIVE_PAUSE_020S, ev_t, ev_t + SimConstantsScript.RECEPTION_CONTROL_PAUSE)
	elif (ev_type == "slide_tackle_deflection" or ev_type == "windup_stolen_slide") and actor_id == player_id:
		_add_interval(AnimState.SLIDE_TACKLE, maxf(0.0, ev_t - 0.16), ev_t + SLIDE_TAIL_DURATION)
	elif ev_type == "slide_tackle_dodged" and target_id == player_id:
		_add_interval(AnimState.SLIDE_TACKLE, maxf(0.0, ev_t - 0.16), ev_t + SLIDE_TAIL_DURATION)
	elif is_goalkeeper and actor_id == player_id and ev_type == "gk_dive":
		var dive_tgt: Vector2 = ev.get("pos", gk_pos) as Vector2
		var dive_diff: Vector2 = dive_tgt - gk_pos
		var dive_sign: float = 1.0 if facing.cross(dive_diff) >= 0.0 else -1.0
		_add_interval(AnimState.GK_DIVE, ev_t + 0.04, ev_t + 0.65, dive_sign)
	elif (
		is_goalkeeper
		and actor_id == player_id
		and (
			ev_type == "gk_clean_catch"
			or ev_type == "gk_rebound"
			or ev_type == "gk_pierced"
			or ev_type == "gk_high_pass_intercept"
		)
	):
		var impact_pos: Vector2 = ev.get("pos", gk_pos) as Vector2
		var diff: Vector2 = impact_pos - gk_pos
		var side_sign: float = 1.0 if facing.cross(diff) >= 0.0 else -1.0
		_add_interval(AnimState.GK_DIVE, maxf(0.0, ev_t - GK_DIVE_LEAD_TIME), ev_t + GK_DIVE_FOLLOW_TIME, side_sign)


func evaluate_at_time(t: float, speed: float, has_ball: bool) -> int:
	var best_state: int = -1
	var best_prio: int = -1
	var best_start: float = 0.0
	var best_dur: float = 0.25
	var best_dive: float = 1.0
	var eps: float = SimConstantsScript.EPSILON

	for iv: Dictionary in _intervals:
		var s_t: float = float(iv["start"])
		var e_t: float = float(iv["end"])
		if t >= s_t - eps and t <= e_t + eps:
			var st: int = int(iv["state"])
			var prio: int = int(STATE_PRIORITIES.get(st, 0))
			if prio > best_prio or (prio == best_prio and s_t >= best_start):
				best_prio = prio
				best_state = st
				best_start = s_t
				best_dur = maxf(0.04, e_t - s_t)
				best_dive = float(iv.get("dive_side", 1.0))

	if best_state >= 0:
		current_state = best_state
		state_start_time = best_start
		state_duration = best_dur
		dive_side = best_dive
		return current_state

	if speed >= SPEED_MOVE_THRESHOLD:
		current_state = AnimState.DRIBBLE if has_ball else AnimState.RUN
	else:
		current_state = AnimState.IDLE
	state_start_time = 0.0
	state_duration = 1.0
	return current_state


func compute_pose(t: float, speed: float, has_ball: bool) -> PoseResult:
	var st: int = evaluate_at_time(t, speed, has_ball)
	var pose: PoseResult = PoseResult.new()
	pose.state = st
	pose.state_name = state_to_name(st)

	var u: float = clampf((t - state_start_time) / maxf(0.04, state_duration), 0.0, 1.0)
	pose.progress = u

	match st:
		AnimState.IDLE:
			var breath: float = sin(t * 2.6)
			pose.body_offset = Vector3(0.0, breath * 0.014, 0.0)
			pose.torso_rot = Vector3(0.0, 0.0, breath * 0.025)
			pose.left_arm_rot = Vector3(0.08, 0.0, 0.14)
			pose.right_arm_rot = Vector3(0.08, 0.0, -0.14)
		AnimState.RUN:
			var stride_phase: float = t * 12.0
			var swing: float = sin(stride_phase) * 0.78
			var bounce: float = absf(cos(stride_phase)) * 0.055
			pose.body_offset = Vector3(0.0, bounce, 0.0)
			pose.torso_rot = Vector3(0.0, 0.0, -0.18) # Lean forward (+X is forward)
			pose.head_rot = Vector3(0.0, 0.0, 0.08)
			pose.left_leg_rot = Vector3(0.0, 0.0, swing)
			pose.right_leg_rot = Vector3(0.0, 0.0, -swing)
			pose.left_arm_rot = Vector3(0.0, 0.0, -swing * 0.85)
			pose.right_arm_rot = Vector3(0.0, 0.0, swing * 0.85)
		AnimState.DRIBBLE:
			var drib_phase: float = t * 15.0
			var drib_swing: float = sin(drib_phase) * 0.56
			var drib_bob: float = absf(cos(drib_phase)) * 0.035
			pose.body_offset = Vector3(0.0, -0.04 + drib_bob, 0.0)
			pose.torso_rot = Vector3(0.0, sin(drib_phase * 0.5) * 0.12, -0.26)
			pose.head_rot = Vector3(0.0, 0.0, 0.16)
			pose.left_leg_rot = Vector3(0.0, 0.0, drib_swing)
			pose.right_leg_rot = Vector3(0.0, 0.0, -drib_swing)
			pose.left_arm_rot = Vector3(0.32, 0.0, -drib_swing * 0.65)
			pose.right_arm_rot = Vector3(-0.32, 0.0, drib_swing * 0.65)
		AnimState.WINDUP:
			var coil: float = sin(u * PI * 0.5)
			pose.body_offset = Vector3(0.0, -0.05 * coil, 0.0)
			pose.torso_rot = Vector3(0.0, -0.35 * coil, 0.22 * coil) # Coil back
			pose.right_leg_rot = Vector3(0.0, 0.0, -0.98 * coil) # Kicking leg pulled back
			pose.left_leg_rot = Vector3(0.0, 0.0, 0.26 * coil)
			pose.left_arm_rot = Vector3(0.45 * coil, 0.0, 0.35 * coil)
			pose.right_arm_rot = Vector3(-0.35 * coil, 0.0, -0.45 * coil)
			pose.aura_visible = true
			pose.aura_color = Color(1.0, 0.72, 0.18, 0.72)
			pose.aura_scale = 0.88 + 0.22 * coil
		AnimState.PASS:
			var kick: float = sin(minf(1.0, u * 1.45) * PI)
			pose.body_offset = Vector3(0.0, 0.03 * kick, 0.0)
			pose.torso_rot = Vector3(0.0, 0.28 * kick, -0.14 * kick)
			pose.right_leg_rot = Vector3(0.18 * kick, 0.0, 0.92 * kick) # Crisp follow-through forward
			pose.left_leg_rot = Vector3(0.0, 0.0, -0.22 * kick)
			pose.left_arm_rot = Vector3(0.28 * kick, 0.0, -0.32 * kick)
			pose.right_arm_rot = Vector3(-0.22 * kick, 0.0, 0.28 * kick)
		AnimState.SHOOT:
			var strike: float = sin(minf(1.0, u * 1.35) * PI)
			pose.body_offset = Vector3(0.0, 0.09 * strike, 0.0)
			pose.torso_rot = Vector3(0.0, 0.48 * strike, 0.24 * strike) # Powerful lean-back & twist
			pose.right_leg_rot = Vector3(0.0, 0.0, 1.32 * strike) # High follow-through leg swing
			pose.left_leg_rot = Vector3(0.0, 0.0, -0.36 * strike)
			pose.left_arm_rot = Vector3(0.65 * strike, 0.0, 0.55 * strike)
			pose.right_arm_rot = Vector3(-0.55 * strike, 0.0, -0.65 * strike)
		AnimState.RECEIVE_PAUSE_020S:
			var trap: float = sin(u * PI)
			pose.body_offset = Vector3(0.0, -0.07 * trap, 0.0)
			pose.torso_rot = Vector3(0.0, 0.0, -0.20 * trap)
			pose.head_rot = Vector3(0.0, 0.0, 0.22 * trap)
			pose.right_leg_rot = Vector3(0.0, 0.0, 0.58 * trap) # Cushioned raised trapping foot
			pose.left_leg_rot = Vector3(0.0, 0.0, -0.18 * trap)
			pose.left_arm_rot = Vector3(0.58 * trap, 0.0, 0.15)
			pose.right_arm_rot = Vector3(-0.58 * trap, 0.0, -0.15)
			pose.aura_visible = true
			pose.aura_color = Color(0.24, 0.88, 1.0, 0.75)
			pose.aura_scale = 0.92 + 0.15 * trap
		AnimState.SLIDE_TACKLE:
			var slide_curve: float = sin(minf(1.0, u * 1.15) * PI * 0.85)
			pose.body_offset = Vector3(0.0, -0.34 * slide_curve, 0.0)
			pose.body_rot = Vector3(0.0, 0.0, 1.08 * slide_curve) # Recline backward along +X travel
			pose.torso_rot = Vector3(0.0, 0.0, -0.18 * slide_curve)
			pose.right_leg_rot = Vector3(0.0, 0.0, 0.42 * slide_curve) # Lead leg extended forward
			pose.left_leg_rot = Vector3(0.0, 0.0, -0.72 * slide_curve) # Trail leg tucked
			pose.left_arm_rot = Vector3(0.45 * slide_curve, 0.0, -0.55 * slide_curve)
			pose.right_arm_rot = Vector3(-0.45 * slide_curve, 0.0, -0.45 * slide_curve)
		AnimState.GK_DIVE:
			var dive_arc: float = sin(u * PI)
			pose.body_offset = Vector3(0.0, 0.18 * dive_arc, 0.0)
			pose.body_rot = Vector3(1.32 * dive_side * dive_arc, 0.0, 0.0) # Full horizontal lateral dive
			pose.left_arm_rot = Vector3(0.25 * dive_arc, 0.0, 1.45 * dive_arc) # Arms stretched overhead
			pose.right_arm_rot = Vector3(-0.25 * dive_arc, 0.0, 1.45 * dive_arc)
			pose.left_leg_rot = Vector3(0.0, 0.0, -0.35 * dive_arc)
			pose.right_leg_rot = Vector3(0.0, 0.0, -0.25 * dive_arc)

	return pose


func _add_interval(p_state: int, p_start: float, p_end: float, p_dive_side: float = 1.0) -> void:
	if p_end <= p_start:
		return
	_intervals.append({
		"state": p_state,
		"start": p_start,
		"end": p_end,
		"dive_side": p_dive_side,
	})


func _trim_active_windup(launch_t: float) -> void:
	for i: int in range(_intervals.size() - 1, -1, -1):
		var iv: Dictionary = _intervals[i]
		if int(iv["state"]) == AnimState.WINDUP and float(iv["start"]) <= launch_t:
			iv["end"] = maxf(float(iv["start"]) + 0.03, launch_t)
			return


func _find_high_speed_start(frames: Array[Dictionary], event_time: float) -> float:
	var best_start: float = maxf(0.0, event_time - 0.25)
	if frames.size() < 2:
		return best_start
	for f_idx: int in range(frames.size() - 2, -1, -1):
		var f0: Dictionary = frames[f_idx]
		var f1: Dictionary = frames[f_idx + 1]
		var t0: float = float(f0.get("time", 0.0))
		var t1: float = float(f1.get("time", t0))
		if t0 > event_time + SimConstantsScript.EPSILON:
			continue
		var dt: float = t1 - t0
		if dt <= 1e-5:
			continue
		var p0_map: Dictionary = f0.get("players", {}) as Dictionary
		var p1_map: Dictionary = f1.get("players", {}) as Dictionary
		if not p0_map.has(player_id) or not p1_map.has(player_id):
			break
		var seg_speed: float = (p0_map[player_id] as Vector2).distance_to(p1_map[player_id] as Vector2) / dt
		if seg_speed >= SPEED_SLIDE_THRESHOLD:
			best_start = t0
		elif t1 < event_time - 0.05:
			break
	return best_start


func _classify_launch_is_shot(
	launch_ev: Dictionary,
	events: Array[Dictionary],
	launch_ev_idx: int,
	next_launch_t: float,
	stoppage_reason: String,
	frames: Array[Dictionary]
) -> bool:
	var target_id: int = int(launch_ev.get("target_id", -1))
	if target_id >= 0:
		return false

	var launch_t: float = float(launch_ev.get("time", 0.0))
	for idx: int in range(launch_ev_idx + 1, events.size()):
		var ev: Dictionary = events[idx]
		var ev_t: float = float(ev.get("time", 0.0))
		if ev_t > next_launch_t + SimConstantsScript.EPSILON:
			break
		var ev_type: String = str(ev.get("type", ""))
		var actor_id: int = int(ev.get("actor_id", -1))
		if ev_type == "shot_off_target" and actor_id == player_id:
			return true
		if (
			ev_type == "gk_clean_catch"
			or ev_type == "gk_rebound"
			or ev_type == "gk_pierced"
			or ev_type == "shot_blocked"
			or ev_type == "cavadinha_intercepted"
		):
			return true
		if ev_type == "pass_deviated" and actor_id == player_id:
			return false
		if ev_type == "pass_received" or ev_type == "pass_intercepted" or ev_type == "gk_high_pass_intercept":
			if int(ev.get("target_id", -1)) == player_id:
				return false
		if ev_type == "border_hit":
			if stoppage_reason == "goal":
				return true
			var bpos: Vector2 = ev.get("pos", Vector2.ZERO) as Vector2
			if (
				(bpos.x <= SimConstantsScript.FIELD_MIN_X + 0.02 or bpos.x >= SimConstantsScript.FIELD_MAX_X - 0.02)
				and bpos.y >= SimConstantsScript.GOAL_MIN_Y - 0.05
				and bpos.y <= SimConstantsScript.GOAL_MAX_Y + 0.05
			):
				return true

	# Fallback using windup duration & airborne status
	for iv: Dictionary in _intervals:
		if int(iv["state"]) == AnimState.WINDUP and absf(float(iv["end"]) - launch_t) <= 0.02:
			var wu_dur: float = float(iv["end"]) - float(iv["start"])
			if absf(wu_dur - SimConstantsScript.WINDUP_SHOT) <= 0.04:
				return true
			if absf(wu_dur - SimConstantsScript.WINDUP_SHORT_PASS) <= 0.04:
				return false
			break

	# If ball is airborne after launch, it is a high pass rather than a shot
	for f: Dictionary in frames:
		var ft: float = float(f.get("time", 0.0))
		if ft >= launch_t - 0.02 and ft <= launch_t + 0.12:
			if bool(f.get("ball_airborne", false)):
				return false

	return false


func _sample_player_pos_at(frames: Array[Dictionary], t: float) -> Vector2:
	if frames.is_empty():
		return Vector2.ZERO
	var best_f: Dictionary = frames[0]
	var best_dt: float = absf(float(best_f.get("time", 0.0)) - t)
	for f: Dictionary in frames:
		var dt: float = absf(float(f.get("time", 0.0)) - t)
		if dt < best_dt:
			best_dt = dt
			best_f = f
	var p_map: Dictionary = best_f.get("players", {}) as Dictionary
	if p_map.has(player_id):
		return p_map[player_id] as Vector2
	return Vector2.ZERO


func _compute_gk_dive_side(
	gk_pos: Vector2,
	impact_pos: Vector2,
	frames: Array[Dictionary],
	ev_t: float
) -> float:
	var diff: Vector2 = impact_pos - gk_pos
	var facing: Vector2 = Vector2.RIGHT if gk_pos.x < SimConstantsScript.MIDFIELD_X else Vector2.LEFT
	# Try deriving actual GK travel direction just before impact
	var prev_pos: Vector2 = _sample_player_pos_at(frames, maxf(0.0, ev_t - 0.12))
	var delta: Vector2 = gk_pos - prev_pos
	if delta.length_squared() > 0.0025:
		return 1.0 if facing.cross(delta) >= 0.0 else -1.0
	if diff.length_squared() > 0.0004:
		return 1.0 if facing.cross(diff) >= 0.0 else -1.0
	return 1.0
