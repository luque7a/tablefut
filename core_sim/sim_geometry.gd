class_name SimGeometry
extends RefCounted

## Pure 2D continuous geometry (swept intersections, blind cone, reflections)
## and deterministic end-of-turn Snap for Projeto Tabletop Soccer (GDD v1.7).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")

enum BorderEvent {
	NONE = 0,
	GOAL_LEFT = 1,
	GOAL_RIGHT = 2,
	GOAL_LINE_LEFT = 3,
	GOAL_LINE_RIGHT = 4,
	SIDELINE_TOP = 5,
	SIDELINE_BOTTOM = 6,
}


class HitResult:
	extends RefCounted

	var hit: bool = false
	var t: float = 1.0
	var point: Vector2 = Vector2.ZERO
	var normal: Vector2 = Vector2.ZERO


class BorderHit:
	extends RefCounted

	var hit: bool = false
	var event: int = BorderEvent.NONE
	var t: float = 1.0
	var point: Vector2 = Vector2.ZERO

	func is_goal() -> bool:
		return event == BorderEvent.GOAL_LEFT or event == BorderEvent.GOAL_RIGHT

	func is_goal_line() -> bool:
		return event == BorderEvent.GOAL_LINE_LEFT or event == BorderEvent.GOAL_LINE_RIGHT

	func is_sideline() -> bool:
		return event == BorderEvent.SIDELINE_TOP or event == BorderEvent.SIDELINE_BOTTOM

	func get_nearest_corner() -> Vector2i:
		var corner_y: int = SimConstantsScript.GRID_MIN_Y if point.y <= SimConstantsScript.CENTER_Y else SimConstantsScript.GRID_MAX_Y
		if event == BorderEvent.GOAL_LINE_LEFT or event == BorderEvent.GOAL_LEFT:
			return Vector2i(SimConstantsScript.GRID_MIN_X, corner_y)
		if event == BorderEvent.GOAL_LINE_RIGHT or event == BorderEvent.GOAL_RIGHT:
			return Vector2i(SimConstantsScript.GRID_MAX_X, corner_y)
		var corner_x: int = SimConstantsScript.GRID_MIN_X if point.x <= SimConstantsScript.MIDFIELD_X else SimConstantsScript.GRID_MAX_X
		return Vector2i(corner_x, corner_y)


class SnapAthlete:
	extends RefCounted

	var player_id: int = 0
	var team_id: int = SimConstantsScript.TeamSide.LEFT
	var position: Vector2 = Vector2.ZERO
	var arrival_time: float = 0.0
	var fis: int = 0
	var has_ball: bool = false


class SnapResult:
	extends RefCounted

	var player_cells: Dictionary = {} # player_id (int) -> Vector2i
	var ball_cell: Vector2i = SimConstantsScript.KICKOFF_CELL


static func make_snap_athlete(
	p_id: int,
	p_team_id: int,
	p_pos: Vector2,
	p_arrival: float,
	p_fis: int,
	p_has_ball: bool = false
) -> SnapAthlete:
	var a: SnapAthlete = SnapAthlete.new()
	a.player_id = p_id
	a.team_id = p_team_id
	a.position = p_pos
	a.arrival_time = p_arrival
	a.fis = p_fis
	a.has_ball = p_has_ball
	return a


# ------------------------------------------------------------------------------
# 1. Swept Segment vs Circle
# ------------------------------------------------------------------------------
static func segment_circle_intersect(
	p0: Vector2,
	p1: Vector2,
	center: Vector2,
	radius: float
) -> HitResult:
	var result: HitResult = HitResult.new()
	if radius < 0.0:
		return result

	var eps: float = SimConstantsScript.EPSILON
	var r_eff: float = radius + eps
	var f: Vector2 = p0 - center
	var r_sq: float = r_eff * r_eff

	if f.length_squared() <= r_sq:
		result.hit = true
		result.t = 0.0
		result.point = p0
		if f.length_squared() > 1e-12:
			result.normal = f.normalized()
		elif p1.distance_squared_to(p0) > 1e-12:
			result.normal = (p0 - p1).normalized()
		return result

	var d: Vector2 = p1 - p0
	var a: float = d.length_squared()
	if a <= 1e-12:
		return result

	var b: float = 2.0 * f.dot(d)
	var c: float = f.length_squared() - r_sq
	var disc: float = b * b - 4.0 * a * c
	if disc < 0.0:
		return result

	var sqrt_disc: float = sqrt(disc)
	var denom: float = 2.0 * a
	var t1: float = (-b - sqrt_disc) / denom
	var t2: float = (-b + sqrt_disc) / denom

	if t2 < 0.0 or t1 > 1.0:
		return result

	var t_hit: float = clampf(t1, 0.0, 1.0)
	result.hit = true
	result.t = t_hit
	result.point = p0.lerp(p1, t_hit)
	var outward: Vector2 = result.point - center
	if outward.length_squared() > 1e-12:
		result.normal = outward.normalized()
	else:
		result.normal = -d.normalized()
	return result


static func swept_circles_intersect(
	a0: Vector2,
	a1: Vector2,
	b0: Vector2,
	b1: Vector2,
	radius: float
) -> HitResult:
	var rel_p0: Vector2 = a0 - b0
	var rel_p1: Vector2 = a1 - b1
	var rel_hit: HitResult = segment_circle_intersect(rel_p0, rel_p1, Vector2.ZERO, radius)
	if not rel_hit.hit:
		return rel_hit
	var result: HitResult = HitResult.new()
	result.hit = true
	result.t = rel_hit.t
	result.point = a0.lerp(a1, rel_hit.t)
	result.normal = rel_hit.normal
	return result


# ------------------------------------------------------------------------------
# 2. Segment Clipping, Segment vs Segment & GK Defense Zone
# ------------------------------------------------------------------------------
static func clip_segment_to_rect(a: Vector2, b: Vector2, rect: Rect2) -> PackedVector2Array:
	var eps: float = SimConstantsScript.EPSILON
	var min_x: float = rect.position.x
	var max_x: float = rect.end.x
	var min_y: float = rect.position.y
	var max_y: float = rect.end.y

	var d: Vector2 = b - a
	var t0: float = 0.0
	var t1: float = 1.0

	var p_vals: Array[float] = [-d.x, d.x, -d.y, d.y]
	var q_vals: Array[float] = [
		a.x - min_x,
		max_x - a.x,
		a.y - min_y,
		max_y - a.y,
	]

	for i: int in range(4):
		var p_i: float = p_vals[i]
		var q_i: float = q_vals[i]
		if absf(p_i) <= 1e-12:
			if q_i < -eps:
				return PackedVector2Array()
		else:
			var r_i: float = q_i / p_i
			if p_i < 0.0:
				if r_i > t1 + 1e-9:
					return PackedVector2Array()
				if r_i > t0:
					t0 = r_i
			else:
				if r_i < t0 - 1e-9:
					return PackedVector2Array()
				if r_i < t1:
					t1 = r_i

	if t0 > t1 + 1e-9:
		return PackedVector2Array()

	t0 = clampf(t0, 0.0, 1.0)
	t1 = clampf(t1, 0.0, 1.0)
	if t0 > t1:
		t0 = t1

	var ca: Vector2 = a.lerp(b, t0)
	var cb: Vector2 = a.lerp(b, t1)
	ca.x = clampf(ca.x, min_x, max_x)
	ca.y = clampf(ca.y, min_y, max_y)
	cb.x = clampf(cb.x, min_x, max_x)
	cb.y = clampf(cb.y, min_y, max_y)
	return PackedVector2Array([ca, cb])


static func build_gk_defense_segment(
	gk_pos: Vector2,
	shot_dir: Vector2,
	zone_width: float,
	penalty_area: Rect2
) -> PackedVector2Array:
	if zone_width <= 0.0 or shot_dir.length_squared() <= 1e-12:
		return PackedVector2Array()

	var eps: float = SimConstantsScript.EPSILON
	if (
		gk_pos.x < penalty_area.position.x - eps
		or gk_pos.x > penalty_area.end.x + eps
		or gk_pos.y < penalty_area.position.y - eps
		or gk_pos.y > penalty_area.end.y + eps
	):
		return PackedVector2Array()

	var dir_n: Vector2 = shot_dir.normalized()
	var perp: Vector2 = Vector2(-dir_n.y, dir_n.x)
	var half_w: float = 0.5 * zone_width
	var seg_a: Vector2 = gk_pos - perp * half_w
	var seg_b: Vector2 = gk_pos + perp * half_w
	return clip_segment_to_rect(seg_a, seg_b, penalty_area)


static func segment_segment_intersect(
	p0: Vector2,
	p1: Vector2,
	q0: Vector2,
	q1: Vector2
) -> HitResult:
	var result: HitResult = HitResult.new()
	var eps: float = SimConstantsScript.EPSILON
	var r: Vector2 = p1 - p0
	var s: Vector2 = q1 - q0
	var r_len: float = r.length()
	var s_len: float = s.length()

	if r_len <= 1e-12:
		var closest_q: Vector2 = _closest_point_on_segment(p0, q0, q1)
		if p0.distance_to(closest_q) <= eps:
			result.hit = true
			result.t = 0.0
			result.point = p0
			if s_len > 1e-12:
				var s_n: Vector2 = s / s_len
				result.normal = Vector2(-s_n.y, s_n.x)
		return result

	if s_len <= 1e-12:
		return segment_circle_intersect(p0, p1, q0, 0.0)

	var denom: float = r.cross(s)
	var q_minus_p: Vector2 = q0 - p0
	var s_n: Vector2 = s / s_len
	var r_n: Vector2 = r / r_len

	if absf(denom) > 1e-9 * r_len * s_len:
		var t: float = q_minus_p.cross(s) / denom
		var u: float = q_minus_p.cross(r) / denom
		var t_tol: float = eps / r_len
		var u_tol: float = eps / s_len
		if t >= -t_tol and t <= 1.0 + t_tol and u >= -u_tol and u <= 1.0 + u_tol:
			var t_clamped: float = clampf(t, 0.0, 1.0)
			var u_clamped: float = clampf(u, 0.0, 1.0)
			var p_at: Vector2 = p0.lerp(p1, t_clamped)
			var q_at: Vector2 = q0.lerp(q1, u_clamped)
			if t >= -1e-9 and t <= 1.0 + 1e-9 and u >= -1e-9 and u <= 1.0 + 1e-9:
				result.hit = true
				result.t = t_clamped
				result.point = p_at
			elif p_at.distance_to(q_at) <= eps:
				result.hit = true
				result.t = t_clamped
				result.point = p_at
			if result.hit:
				var seg_norm: Vector2 = Vector2(-s_n.y, s_n.x)
				if seg_norm.dot(r_n) > 0.0:
					seg_norm = -seg_norm
				result.normal = seg_norm
				return result

	# Parallel or near-parallel overlap / grazing check within EPSILON
	var perp_dist: float = absf(q_minus_p.cross(r_n))
	if absf(denom) <= 1e-9 * r_len * s_len and perp_dist <= eps:
		var proj_q0: float = (q0 - p0).dot(r_n)
		var proj_q1: float = (q1 - p0).dot(r_n)
		var q_min: float = minf(proj_q0, proj_q1) - eps
		var q_max: float = maxf(proj_q0, proj_q1) + eps
		if q_max >= 0.0 and q_min <= r_len:
			var hit_dist: float = clampf(maxf(0.0, q_min), 0.0, r_len)
			result.hit = true
			result.t = hit_dist / r_len
			result.point = p0.lerp(p1, result.t)
			var seg_norm_p: Vector2 = Vector2(-s_n.y, s_n.x)
			if seg_norm_p.dot(r_n) > 0.0:
				seg_norm_p = -seg_norm_p
			result.normal = seg_norm_p
			return result

	return result


static func segment_gk_zone_intersect(
	p0: Vector2,
	p1: Vector2,
	gk_pos: Vector2,
	shot_dir: Vector2,
	zone_width: float,
	penalty_area: Rect2
) -> HitResult:
	var seg: PackedVector2Array = build_gk_defense_segment(gk_pos, shot_dir, zone_width, penalty_area)
	if seg.size() < 2:
		return HitResult.new()
	return segment_segment_intersect(p0, p1, seg[0], seg[1])


# ------------------------------------------------------------------------------
# 3. Segment vs Oriented Strip (Block Shadow 0.6 x 2.5)
# ------------------------------------------------------------------------------
static func segment_oriented_strip_intersect(
	p0: Vector2,
	p1: Vector2,
	strip_origin: Vector2,
	strip_dir: Vector2,
	strip_length: float,
	strip_width: float
) -> HitResult:
	var result: HitResult = HitResult.new()
	if strip_length < 0.0 or strip_width < 0.0 or strip_dir.length_squared() <= 1e-12:
		return result

	var eps: float = SimConstantsScript.EPSILON
	var axis: Vector2 = strip_dir.normalized()
	var perp: Vector2 = Vector2(-axis.y, axis.x)
	var half_w: float = 0.5 * strip_width

	var rel0: Vector2 = p0 - strip_origin
	var rel1: Vector2 = p1 - strip_origin
	var a_local: Vector2 = Vector2(rel0.dot(axis), rel0.dot(perp))
	var b_local: Vector2 = Vector2(rel1.dot(axis), rel1.dot(perp))

	var min_u: float = -eps
	var max_u: float = strip_length + eps
	var min_v: float = -(half_w + eps)
	var max_v: float = half_w + eps

	var d_local: Vector2 = b_local - a_local
	var t0: float = 0.0
	var t1: float = 1.0
	var hit_normal_local: Vector2 = Vector2.ZERO

	var p_vals: Array[float] = [-d_local.x, d_local.x, -d_local.y, d_local.y]
	var q_vals: Array[float] = [
		a_local.x - min_u,
		max_u - a_local.x,
		a_local.y - min_v,
		max_v - a_local.y,
	]
	var normals_local: Array[Vector2] = [
		Vector2(-1.0, 0.0),
		Vector2(1.0, 0.0),
		Vector2(0.0, -1.0),
		Vector2(0.0, 1.0),
	]

	for i: int in range(4):
		var p_i: float = p_vals[i]
		var q_i: float = q_vals[i]
		if absf(p_i) <= 1e-12:
			if q_i < 0.0:
				return result
		else:
			var r_i: float = q_i / p_i
			if p_i < 0.0:
				if r_i > t1 + 1e-9:
					return result
				if r_i > t0:
					t0 = r_i
					hit_normal_local = normals_local[i]
			else:
				if r_i < t0 - 1e-9:
					return result
				if r_i < t1:
					t1 = r_i

	if t0 > t1 + 1e-9:
		return result

	t0 = clampf(t0, 0.0, 1.0)
	result.hit = true
	result.t = t0
	result.point = p0.lerp(p1, t0)
	if hit_normal_local.length_squared() > 1e-12:
		result.normal = (axis * hit_normal_local.x + perp * hit_normal_local.y).normalized()
	elif d_local.length_squared() > 1e-12:
		result.normal = -(p1 - p0).normalized()
	return result


static func segment_block_shadow_intersect(
	p0: Vector2,
	p1: Vector2,
	shooter_pos: Vector2,
	shot_dir: Vector2
) -> HitResult:
	return segment_oriented_strip_intersect(
		p0,
		p1,
		shooter_pos,
		shot_dir,
		SimConstantsScript.BLOCK_SHADOW_MAX_DIST,
		SimConstantsScript.BLOCK_SHADOW_WIDTH
	)


static func ball_segment_vs_defender_block_shadow(
	ball_p0: Vector2,
	ball_p1: Vector2,
	defender_pos: Vector2,
	shooter_pos: Vector2,
	shot_dir: Vector2
) -> HitResult:
	var result: HitResult = HitResult.new()
	if shot_dir.length_squared() <= 1e-12:
		return result

	var eps: float = SimConstantsScript.EPSILON
	var axis: Vector2 = shot_dir.normalized()
	var perp: Vector2 = Vector2(-axis.y, axis.x)
	var rel_def: Vector2 = defender_pos - shooter_pos
	var u_def: float = rel_def.dot(axis)
	var v_def: float = rel_def.dot(perp)

	var half_w: float = 0.5 * SimConstantsScript.BLOCK_SHADOW_WIDTH
	if u_def < -eps or u_def > SimConstantsScript.BLOCK_SHADOW_MAX_DIST + eps:
		return result
	if absf(v_def) > half_w + eps:
		return result

	var plane_center: Vector2 = shooter_pos + axis * u_def
	var q0: Vector2 = plane_center - perp * (half_w + eps)
	var q1: Vector2 = plane_center + perp * (half_w + eps)
	return segment_segment_intersect(ball_p0, ball_p1, q0, q1)


# ------------------------------------------------------------------------------
# 4. Segment vs Pitch Borders (Goal vs Goal Line vs Sideline)
# ------------------------------------------------------------------------------
static func segment_pitch_border_intersect(p0: Vector2, p1: Vector2) -> BorderHit:
	var best: BorderHit = BorderHit.new()
	var eps: float = SimConstantsScript.EPSILON
	var dx: float = p1.x - p0.x
	var dy: float = p1.y - p0.y

	var candidates: Array[BorderHit] = []

	# Left Goal / Left Goal Line (x = -0.5)
	if p1.x <= SimConstantsScript.GOAL_LEFT_X + eps or p0.x <= SimConstantsScript.GOAL_LEFT_X + eps:
		var t_left: float = 0.0
		if absf(dx) > 1e-12:
			t_left = (SimConstantsScript.GOAL_LEFT_X - p0.x) / dx
		elif p0.x <= SimConstantsScript.GOAL_LEFT_X + eps:
			t_left = 0.0
		else:
			t_left = 2.0

		if t_left >= -eps and t_left <= 1.0 + eps:
			var t_c: float = clampf(t_left, 0.0, 1.0)
			var y_at: float = lerpf(p0.y, p1.y, t_c)
			var in_goal_y: bool = (
				y_at >= SimConstantsScript.GOAL_MIN_Y - eps
				and y_at <= SimConstantsScript.GOAL_MAX_Y + eps
			)
			if in_goal_y and (dx < -1e-12 or p0.x <= SimConstantsScript.GOAL_LEFT_X + eps or p1.x <= SimConstantsScript.GOAL_LEFT_X + eps):
				var hit_gl: BorderHit = BorderHit.new()
				hit_gl.hit = true
				hit_gl.event = BorderEvent.GOAL_LEFT
				hit_gl.t = t_c
				hit_gl.point = Vector2(SimConstantsScript.GOAL_LEFT_X, y_at)
				candidates.append(hit_gl)
			elif not in_goal_y and (p1.x < SimConstantsScript.GOAL_LEFT_X - eps or p0.x < SimConstantsScript.GOAL_LEFT_X - eps):
				var hit_ll: BorderHit = BorderHit.new()
				hit_ll.hit = true
				hit_ll.event = BorderEvent.GOAL_LINE_LEFT
				hit_ll.t = t_c
				hit_ll.point = Vector2(SimConstantsScript.GOAL_LEFT_X, y_at)
				candidates.append(hit_ll)

	# Right Goal / Right Goal Line (x = 22.5)
	if p1.x >= SimConstantsScript.GOAL_RIGHT_X - eps or p0.x >= SimConstantsScript.GOAL_RIGHT_X - eps:
		var t_right: float = 0.0
		if absf(dx) > 1e-12:
			t_right = (SimConstantsScript.GOAL_RIGHT_X - p0.x) / dx
		elif p0.x >= SimConstantsScript.GOAL_RIGHT_X - eps:
			t_right = 0.0
		else:
			t_right = 2.0

		if t_right >= -eps and t_right <= 1.0 + eps:
			var t_c: float = clampf(t_right, 0.0, 1.0)
			var y_at: float = lerpf(p0.y, p1.y, t_c)
			var in_goal_y: bool = (
				y_at >= SimConstantsScript.GOAL_MIN_Y - eps
				and y_at <= SimConstantsScript.GOAL_MAX_Y + eps
			)
			if in_goal_y and (dx > 1e-12 or p0.x >= SimConstantsScript.GOAL_RIGHT_X - eps or p1.x >= SimConstantsScript.GOAL_RIGHT_X - eps):
				var hit_gr: BorderHit = BorderHit.new()
				hit_gr.hit = true
				hit_gr.event = BorderEvent.GOAL_RIGHT
				hit_gr.t = t_c
				hit_gr.point = Vector2(SimConstantsScript.GOAL_RIGHT_X, y_at)
				candidates.append(hit_gr)
			elif not in_goal_y and (p1.x > SimConstantsScript.GOAL_RIGHT_X + eps or p0.x > SimConstantsScript.GOAL_RIGHT_X + eps):
				var hit_lr: BorderHit = BorderHit.new()
				hit_lr.hit = true
				hit_lr.event = BorderEvent.GOAL_LINE_RIGHT
				hit_lr.t = t_c
				hit_lr.point = Vector2(SimConstantsScript.GOAL_RIGHT_X, y_at)
				candidates.append(hit_lr)

	# Top Sideline (y < -0.5)
	if p1.y < SimConstantsScript.FIELD_MIN_Y - eps or p0.y < SimConstantsScript.FIELD_MIN_Y - eps:
		var t_top: float = 0.0
		if absf(dy) > 1e-12:
			t_top = clampf((SimConstantsScript.FIELD_MIN_Y - p0.y) / dy, 0.0, 1.0)
		var hit_top: BorderHit = BorderHit.new()
		hit_top.hit = true
		hit_top.event = BorderEvent.SIDELINE_TOP
		hit_top.t = t_top
		hit_top.point = Vector2(lerpf(p0.x, p1.x, t_top), SimConstantsScript.FIELD_MIN_Y)
		candidates.append(hit_top)

	# Bottom Sideline (y > 12.5)
	if p1.y > SimConstantsScript.FIELD_MAX_Y + eps or p0.y > SimConstantsScript.FIELD_MAX_Y + eps:
		var t_bot: float = 0.0
		if absf(dy) > 1e-12:
			t_bot = clampf((SimConstantsScript.FIELD_MAX_Y - p0.y) / dy, 0.0, 1.0)
		var hit_bot: BorderHit = BorderHit.new()
		hit_bot.hit = true
		hit_bot.event = BorderEvent.SIDELINE_BOTTOM
		hit_bot.t = t_bot
		hit_bot.point = Vector2(lerpf(p0.x, p1.x, t_bot), SimConstantsScript.FIELD_MAX_Y)
		candidates.append(hit_bot)

	if candidates.is_empty():
		return best

	best = candidates[0]
	for i: int in range(1, candidates.size()):
		var cand: BorderHit = candidates[i]
		if cand.t < best.t - eps:
			best = cand
		elif absf(cand.t - best.t) <= eps:
			if _border_priority(cand.event) < _border_priority(best.event):
				best = cand

	return best


# ------------------------------------------------------------------------------
# 5. Pure Tactical Geometry: Blind Cone (90 deg, +/-45 deg) & Reflections
# ------------------------------------------------------------------------------
static func is_in_rear_blind_cone(
	carrier_pos: Vector2,
	carrier_forward: Vector2,
	defender_pos: Vector2,
	team_side_fallback: int = SimConstantsScript.TeamSide.LEFT
) -> bool:
	var eps: float = SimConstantsScript.EPSILON
	var to_def: Vector2 = defender_pos - carrier_pos
	if to_def.length_squared() <= eps * eps:
		return false

	var fwd: Vector2 = _resolve_forward(carrier_forward, team_side_fallback)
	var cos_half: float = cos(deg_to_rad(SimConstantsScript.BLIND_CONE_HALF_ANGLE_DEG))
	return (-fwd).dot(to_def.normalized()) >= cos_half - eps


static func is_in_front_cone(
	carrier_pos: Vector2,
	carrier_forward: Vector2,
	defender_pos: Vector2,
	team_side_fallback: int = SimConstantsScript.TeamSide.LEFT
) -> bool:
	var eps: float = SimConstantsScript.EPSILON
	var to_def: Vector2 = defender_pos - carrier_pos
	if to_def.length_squared() <= eps * eps:
		return false

	var fwd: Vector2 = _resolve_forward(carrier_forward, team_side_fallback)
	var cos_half: float = cos(deg_to_rad(SimConstantsScript.BLIND_CONE_HALF_ANGLE_DEG))
	return fwd.dot(to_def.normalized()) >= cos_half - eps


static func reflect_vector(incoming_dir: Vector2, surface_normal: Vector2) -> Vector2:
	if incoming_dir.length_squared() <= 1e-12 or surface_normal.length_squared() <= 1e-12:
		return Vector2.ZERO
	var d: Vector2 = incoming_dir.normalized()
	var n: Vector2 = surface_normal.normalized()
	var reflected: Vector2 = d - 2.0 * d.dot(n) * n
	if reflected.length_squared() <= 1e-12:
		return -d
	return reflected.normalized()


static func compute_gk_rebound_direction(
	incoming_dir: Vector2,
	gk_zone_normal: Vector2,
	gk_velocity: Vector2 = Vector2.ZERO
) -> Vector2:
	var base: Vector2 = reflect_vector(incoming_dir, gk_zone_normal)
	if base.length_squared() <= 1e-12:
		return Vector2.ZERO
	if gk_velocity.length_squared() <= 1e-12:
		return base

	var n: Vector2 = gk_zone_normal.normalized()
	var tangent: Vector2 = Vector2(-n.y, n.x)
	var tang_speed: float = gk_velocity.dot(tangent)
	if absf(tang_speed) <= SimConstantsScript.EPSILON:
		return base

	var bias_dir: Vector2 = tangent * signf(tang_speed)
	var blended: Vector2 = base + bias_dir * 0.35
	if blended.length_squared() <= 1e-12:
		return base
	return blended.normalized()


static func compute_block_deflection_direction(
	shot_dir: Vector2,
	contact_point: Vector2,
	defender_pos: Vector2
) -> Vector2:
	if shot_dir.length_squared() <= 1e-12:
		return Vector2.ZERO
	var d: Vector2 = shot_dir.normalized()
	var perp: Vector2 = Vector2(-d.y, d.x)
	var side: float = (contact_point - defender_pos).dot(perp)
	if absf(side) <= SimConstantsScript.EPSILON:
		return -d
	var side_dir: Vector2 = perp * signf(side)
	var normal: Vector2 = (-d + side_dir).normalized()
	return reflect_vector(d, normal)


# ------------------------------------------------------------------------------
# 6. End-of-Turn Snap & Deterministic Occupancy Resolution
# ------------------------------------------------------------------------------
static func snap_coord_toward(val: float, target: float, min_val: int, max_val: int) -> int:
	var clamped: float = clampf(val, float(min_val), float(max_val))
	var fl: float = floor(clamped)
	var frac: float = clamped - fl
	var snapped: int = 0
	if absf(frac - 0.5) <= SimConstantsScript.EPSILON:
		if target < clamped - SimConstantsScript.EPSILON:
			snapped = int(fl)
		elif target > clamped + SimConstantsScript.EPSILON:
			snapped = int(fl) + 1
		else:
			snapped = int(fl)
	else:
		snapped = int(round(clamped))
	return clampi(snapped, min_val, max_val)


static func snap_athlete_cell(pos: Vector2, team_side: int) -> Vector2i:
	var target_x: float = float(SimConstantsScript.GRID_MIN_X) if team_side == SimConstantsScript.TeamSide.LEFT else float(SimConstantsScript.GRID_MAX_X)
	var target_y: float = SimConstantsScript.CENTER_Y
	var sx: int = snap_coord_toward(pos.x, target_x, SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X)
	var sy: int = snap_coord_toward(pos.y, target_y, SimConstantsScript.GRID_MIN_Y, SimConstantsScript.GRID_MAX_Y)
	return Vector2i(sx, sy)


static func snap_ball_cell(pos: Vector2) -> Vector2i:
	var sx: int = snap_coord_toward(pos.x, SimConstantsScript.MIDFIELD_X, SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X)
	var sy: int = snap_coord_toward(pos.y, SimConstantsScript.CENTER_Y, SimConstantsScript.GRID_MIN_Y, SimConstantsScript.GRID_MAX_Y)
	return Vector2i(sx, sy)


static func resolve_end_of_turn_snap(
	athletes: Array[SnapAthlete],
	ball_pos: Vector2,
	ball_owner_id: int = -1
) -> SnapResult:
	var result: SnapResult = SnapResult.new()
	var buckets: Dictionary = {} # Vector2i -> Array[SnapAthlete]

	for a: SnapAthlete in athletes:
		if a == null:
			continue
		var desired: Vector2i = snap_athlete_cell(a.position, a.team_id)
		if not buckets.has(desired):
			var arr: Array[SnapAthlete] = []
			buckets[desired] = arr
		(buckets[desired] as Array[SnapAthlete]).append(a)

	var occupied: Dictionary = {} # Vector2i -> bool
	var displaced: Array[SnapAthlete] = []

	for cell_key: Variant in buckets.keys():
		var cell: Vector2i = cell_key as Vector2i
		var group: Array[SnapAthlete] = buckets[cell_key] as Array[SnapAthlete]
		group.sort_custom(func(a: SnapAthlete, b: SnapAthlete) -> bool:
			return _is_higher_snap_priority(a, b)
		)
		var winner: SnapAthlete = group[0]
		result.player_cells[winner.player_id] = cell
		occupied[cell] = true
		for i: int in range(1, group.size()):
			displaced.append(group[i])

	displaced.sort_custom(func(a: SnapAthlete, b: SnapAthlete) -> bool:
		return _is_higher_snap_priority(a, b)
	)

	for d: SnapAthlete in displaced:
		var origin: Vector2i = snap_athlete_cell(d.position, d.team_id)
		var fallback: Vector2i = _find_fallback_cell(origin, d.team_id, occupied)
		result.player_cells[d.player_id] = fallback
		occupied[fallback] = true

	if ball_owner_id >= 0 and result.player_cells.has(ball_owner_id):
		result.ball_cell = result.player_cells[ball_owner_id] as Vector2i
	else:
		result.ball_cell = snap_ball_cell(ball_pos)

	return result


# ------------------------------------------------------------------------------
# Private Helpers
# ------------------------------------------------------------------------------
static func _closest_point_on_segment(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq <= 1e-12:
		return a
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return a + ab * t


static func _resolve_forward(carrier_forward: Vector2, team_side_fallback: int) -> Vector2:
	if carrier_forward.length_squared() > 1e-12:
		return carrier_forward.normalized()
	if team_side_fallback == SimConstantsScript.TeamSide.RIGHT:
		return Vector2.LEFT
	return Vector2.RIGHT


static func _border_priority(event: int) -> int:
	if event == BorderEvent.GOAL_LEFT or event == BorderEvent.GOAL_RIGHT:
		return 0
	if event == BorderEvent.GOAL_LINE_LEFT or event == BorderEvent.GOAL_LINE_RIGHT:
		return 1
	return 2


static func _is_higher_snap_priority(a: SnapAthlete, b: SnapAthlete) -> bool:
	var eps: float = SimConstantsScript.EPSILON
	if absf(a.arrival_time - b.arrival_time) > eps:
		return a.arrival_time < b.arrival_time
	if a.fis != b.fis:
		return a.fis > b.fis
	return a.player_id < b.player_id


static func _find_fallback_cell(
	origin: Vector2i,
	team_side: int,
	occupied: Dictionary
) -> Vector2i:
	# Circular formation: displaced athletes surround the contested cell ring
	# by ring (Chebyshev rings) instead of queuing in a straight line toward
	# their own goal. Each ring is scanned clockwise starting at the corner
	# nearest the defensive side, so the first displaced athlete lands just
	# behind the winner and the others fan out around the cell, forming a
	# circle around the occupied square.
	var def_dx: int = -1 if team_side == SimConstantsScript.TeamSide.LEFT else 1
	var max_r: int = maxi(
		maxi(SimConstantsScript.GRID_MAX_X - origin.x, origin.x - SimConstantsScript.GRID_MIN_X),
		maxi(SimConstantsScript.GRID_MAX_Y - origin.y, origin.y - SimConstantsScript.GRID_MIN_Y)
	)
	for r: int in range(1, max_r + 1):
		for cand: Vector2i in _ring_cells_around(origin, r, def_dx):
			if SimConstantsScript.is_valid_grid_cell(cand) and not occupied.has(cand):
				return cand
	return origin


static func _ring_cells_around(origin: Vector2i, r: int, def_dx: int) -> Array[Vector2i]:
	# Deterministic perimeter walk of the square ring at Chebyshev distance r
	# (exactly 8r cells), starting at the corner closest to the defensive side.
	var cells: Array[Vector2i] = []
	var ox: int = origin.x
	var oy: int = origin.y
	if def_dx < 0:
		# Top-left corner, clockwise: top -> right -> bottom -> left
		for dx: int in range(-r, r + 1):
			cells.append(Vector2i(ox + dx, oy - r))
		for dy: int in range(-r + 1, r + 1):
			cells.append(Vector2i(ox + r, oy + dy))
		for dx: int in range(r - 1, -r - 1, -1):
			cells.append(Vector2i(ox + dx, oy + r))
		for dy: int in range(r - 1, -r, -1):
			cells.append(Vector2i(ox - r, oy + dy))
	else:
		# Top-right corner, clockwise: top -> left -> bottom -> right
		for dx: int in range(r, -r - 1, -1):
			cells.append(Vector2i(ox + dx, oy - r))
		for dy: int in range(-r + 1, r + 1):
			cells.append(Vector2i(ox - r, oy + dy))
		for dx: int in range(-r + 1, r + 1):
			cells.append(Vector2i(ox + dx, oy + r))
		for dy: int in range(r - 1, -r, -1):
			cells.append(Vector2i(ox + r, oy + dy))
	return cells
