extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const SimGeometryScript: GDScript = preload("res://core_sim/sim_geometry.gd")


func test_segment_circle_tangency_and_tunneling() -> void:
	var eps: float = SimConstantsScript.EPSILON

	# 1. Exact tangency and EPSILON thresholds across radii (0.20, 0.35, 1.25, 1.5)
	var radii: Array[float] = [
		SimConstantsScript.WINDUP_STEAL_RADIUS,
		SimConstantsScript.RECEPTION_RADIUS,
		1.25,
		SimConstantsScript.GK_HIGH_PASS_INTERCEPT_RADIUS,
	]
	for r: float in radii:
		var center: Vector2 = Vector2(10.0, 6.0)
		var hit_exact: SimGeometryScript.HitResult = SimGeometryScript.segment_circle_intersect(
			Vector2(8.0, 6.0 + r),
			Vector2(12.0, 6.0 + r),
			center,
			r
		)
		assert_true(hit_exact.hit, "Exact tangency at r=%.2f must hit" % r)
		assert_approx(hit_exact.point.x, 10.0, "Tangency point x at r=%.2f" % r, 0.02)

		var hit_within_eps: SimGeometryScript.HitResult = SimGeometryScript.segment_circle_intersect(
			Vector2(8.0, 6.0 + r + 0.5 * eps),
			Vector2(12.0, 6.0 + r + 0.5 * eps),
			center,
			r
		)
		assert_true(hit_within_eps.hit, "Within +0.5*EPSILON at r=%.2f must hit" % r)

		var miss_outside_eps: SimGeometryScript.HitResult = SimGeometryScript.segment_circle_intersect(
			Vector2(8.0, 6.0 + r + 2.0 * eps),
			Vector2(12.0, 6.0 + r + 2.0 * eps),
			center,
			r
		)
		assert_true(not miss_outside_eps.hit, "Outside +2*EPSILON at r=%.2f must miss" % r)

	# 2. Tunneling prevention at 12 casas/s (dt = 1/60 -> step = 0.20; or 4 ticks = 0.80)
	# Ball starts at (9.6, 6.0) outside wind-up contact radius 0.20 around (10.0, 6.0),
	# ends at (10.4, 6.0) — both endpoints outside, segment passes straight through!
	var tunnel_12_per_s: SimGeometryScript.HitResult = SimGeometryScript.segment_circle_intersect(
		Vector2(9.6, 6.0),
		Vector2(10.4, 6.0),
		Vector2(10.0, 6.0),
		SimConstantsScript.WINDUP_STEAL_RADIUS
	)
	assert_true(tunnel_12_per_s.hit, "Tunneling through 0.20 radius must hit")
	assert_approx(tunnel_12_per_s.t, 0.25, "Entry at x=9.8 -> t=0.25", 0.001)
	assert_approx(tunnel_12_per_s.point.x, 9.8, "Entry x=9.8", 0.001)

	# Single 1/60s tick at 12 casas/s (step = 0.20) crossing a 0.05 radius point
	var single_tick_tunnel: SimGeometryScript.HitResult = SimGeometryScript.segment_circle_intersect(
		Vector2(9.9, 6.0),
		Vector2(10.1, 6.0),
		Vector2(10.0, 6.0),
		0.05
	)
	assert_true(single_tick_tunnel.hit, "Single 1/60s tick at 12 casas/s cannot tunnel past 0.05 circle")
	assert_approx(single_tick_tunnel.t, 0.25, "Entry at 9.95 -> t=0.25", 0.002)

	# 3. Swept circles moving in opposite directions
	var swept_hit: SimGeometryScript.HitResult = SimGeometryScript.swept_circles_intersect(
		Vector2(9.0, 6.0),
		Vector2(10.0, 6.0),
		Vector2(10.2, 6.0),
		Vector2(9.2, 6.0),
		0.20
	)
	assert_true(swept_hit.hit, "Opposing moving circles must collide mid-step")
	assert_approx(swept_hit.t, 0.5, "Collision at t=0.5 when relative distance reaches 0.20", 0.001)


func test_gk_defense_segment_clipping_and_intersection() -> void:
	var eps: float = SimConstantsScript.EPSILON

	# 1. GK near top boundary of right penalty area (y=10.5): segment must clip to y <= 10.5
	var gk_pos: Vector2 = Vector2(21.5, 10.0)
	var shot_dir: Vector2 = Vector2(1.0, 0.0)
	var clipped: PackedVector2Array = SimGeometryScript.build_gk_defense_segment(
		gk_pos,
		shot_dir,
		2.8,
		SimConstantsScript.PENALTY_AREA_RIGHT
	)
	assert_eq(clipped.size(), 2, "Clipped GK segment has 2 endpoints")
	assert_approx(clipped[0].x, 21.5, "Vertical GK segment x=21.5")
	assert_approx(clipped[0].y, 8.6, "Lower endpoint y=10.0 - 1.4 = 8.6")
	assert_approx(clipped[1].y, 10.5, "Upper endpoint clipped to penalty area end y=10.5")

	# 2. GK outside penalty area produces empty segment (no hand save zone)
	var outside_gk: PackedVector2Array = SimGeometryScript.build_gk_defense_segment(
		Vector2(17.5, 6.0),
		shot_dir,
		2.8,
		SimConstantsScript.PENALTY_AREA_RIGHT
	)
	assert_eq(outside_gk.size(), 0, "GK outside penalty area has no defense segment")

	# 3. Tunneling shot at 12 casas/s (0.20 step) crossing GK zone
	var shot_hit: SimGeometryScript.HitResult = SimGeometryScript.segment_gk_zone_intersect(
		Vector2(21.4, 6.0),
		Vector2(21.6, 6.0),
		Vector2(21.5, 6.0),
		Vector2(1.0, 0.0),
		2.8,
		SimConstantsScript.PENALTY_AREA_RIGHT
	)
	assert_true(shot_hit.hit, "Shot at 12 casas/s cannot tunnel through GK zone")
	assert_approx(shot_hit.t, 0.5, "Crosses x=21.5 at t=0.5")
	assert_approx(shot_hit.point.x, 21.5, "Contact x=21.5")
	assert_approx(shot_hit.normal.x, -1.0, "Normal opposes shot direction")

	# 4. Grazing endpoint within EPSILON vs outside EPSILON
	var edge_hit: SimGeometryScript.HitResult = SimGeometryScript.segment_gk_zone_intersect(
		Vector2(21.0, 7.4 + 0.5 * eps),
		Vector2(22.0, 7.4 + 0.5 * eps),
		Vector2(21.5, 6.0),
		Vector2(1.0, 0.0),
		2.8,
		SimConstantsScript.PENALTY_AREA_RIGHT
	)
	assert_true(edge_hit.hit, "Shot grazing GK zone tip within EPSILON must be saved")

	var edge_miss: SimGeometryScript.HitResult = SimGeometryScript.segment_gk_zone_intersect(
		Vector2(21.0, 7.4 + 2.0 * eps),
		Vector2(22.0, 7.4 + 2.0 * eps),
		Vector2(21.5, 6.0),
		Vector2(1.0, 0.0),
		2.8,
		SimConstantsScript.PENALTY_AREA_RIGHT
	)
	assert_true(not edge_miss.hit, "Shot passing 2*EPSILON beyond GK zone tip must score")


func test_block_shadow_oriented_strip() -> void:
	var eps: float = SimConstantsScript.EPSILON
	var shooter: Vector2 = Vector2(18.0, 6.0)
	var shot_dir: Vector2 = Vector2(1.0, 0.0)

	# Strip covers x in [18.0, 20.5], y in [5.7, 6.3]
	var hit_inside: SimGeometryScript.HitResult = SimGeometryScript.segment_block_shadow_intersect(
		Vector2(19.2, 5.0),
		Vector2(19.2, 6.0),
		shooter,
		shot_dir
	)
	assert_true(hit_inside.hit, "Defender crossing into 0.6 strip enters block shadow")
	assert_approx(hit_inside.point.y, 5.7, "Enters strip at y=5.7", 0.001)

	# Lateral EPSILON boundary (half_width = 0.3)
	var hit_lat_eps: SimGeometryScript.HitResult = SimGeometryScript.segment_block_shadow_intersect(
		Vector2(19.0, 6.3 + 0.5 * eps),
		Vector2(20.0, 6.3 + 0.5 * eps),
		shooter,
		shot_dir
	)
	assert_true(hit_lat_eps.hit, "Within +0.5*EPSILON of 0.3 half-width hits")

	var miss_lat_eps: SimGeometryScript.HitResult = SimGeometryScript.segment_block_shadow_intersect(
		Vector2(19.0, 6.3 + 2.0 * eps),
		Vector2(20.0, 6.3 + 2.0 * eps),
		shooter,
		shot_dir
	)
	assert_true(not miss_lat_eps.hit, "Beyond +2*EPSILON of 0.3 half-width misses")

	# Longitudinal max distance = 2.5
	var miss_beyond_25: SimGeometryScript.HitResult = SimGeometryScript.segment_block_shadow_intersect(
		Vector2(20.5 + 2.0 * eps, 6.0),
		Vector2(21.5, 6.0),
		shooter,
		shot_dir
	)
	assert_true(not miss_beyond_25.hit, "Defender beyond 2.5 casas of shooter does not block")

	# Behind shooter misses
	var miss_behind: SimGeometryScript.HitResult = SimGeometryScript.segment_block_shadow_intersect(
		Vector2(17.0, 6.0),
		Vector2(18.0 - 2.0 * eps, 6.0),
		shooter,
		shot_dir
	)
	assert_true(not miss_behind.hit, "Defender behind shooter does not block")

	# Diagonal shot and ball_segment_vs_defender_block_shadow
	var diag_dir: Vector2 = Vector2(1.0, 1.0).normalized()
	var def_pos: Vector2 = shooter + diag_dir * 1.5 + Vector2(-diag_dir.y, diag_dir.x) * 0.2
	var ball_block: SimGeometryScript.HitResult = SimGeometryScript.ball_segment_vs_defender_block_shadow(
		shooter,
		shooter + diag_dir * 2.0,
		def_pos,
		shooter,
		diag_dir
	)
	assert_true(ball_block.hit, "Defender inside diagonal 0.6 x 2.5 shadow blocks ball")
	assert_approx(ball_block.point.distance_to(shooter), 1.5, "Blocked at defender's projection u=1.5", 0.001)


func test_pitch_border_goal_vs_goal_line_vs_sideline() -> void:
	var eps: float = SimConstantsScript.EPSILON

	# 1. Right goal (including exact post y=3.5 and y=8.5, and tunneling at 12 casas/s)
	var goal_right: SimGeometryScript.BorderHit = SimGeometryScript.segment_pitch_border_intersect(
		Vector2(22.4, 6.0),
		Vector2(22.6, 6.0)
	)
	assert_true(goal_right.hit and goal_right.is_goal(), "Tunneling across right goal line scores")
	assert_eq(goal_right.event, SimGeometryScript.BorderEvent.GOAL_RIGHT, "GOAL_RIGHT")
	assert_approx(goal_right.t, 0.5, "Crosses x=22.5 at t=0.5")
	assert_approx(goal_right.point.x, 22.5, "Goal x=22.5")

	var goal_post_top: SimGeometryScript.BorderHit = SimGeometryScript.segment_pitch_border_intersect(
		Vector2(21.0, 3.5),
		Vector2(22.5, 3.5)
	)
	assert_true(goal_post_top.hit and goal_post_top.is_goal(), "Exact post y=3.5 at x=22.5 is goal")

	var goal_post_bot: SimGeometryScript.BorderHit = SimGeometryScript.segment_pitch_border_intersect(
		Vector2(1.0, 8.5),
		Vector2(-0.5, 8.5)
	)
	assert_true(goal_post_bot.hit and goal_post_bot.is_goal(), "Exact post y=8.5 at x=-0.5 is left goal")
	assert_eq(goal_post_bot.event, SimGeometryScript.BorderEvent.GOAL_LEFT, "GOAL_LEFT")

	# 2. Just outside goalposts -> GOAL_LINE + nearest corner
	var wide_top: SimGeometryScript.BorderHit = SimGeometryScript.segment_pitch_border_intersect(
		Vector2(22.0, 3.5 - 2.0 * eps),
		Vector2(22.6, 3.5 - 2.0 * eps)
	)
	assert_true(wide_top.hit and wide_top.is_goal_line(), "Wide shot at y=3.5-2*eps is goal line")
	assert_eq(wide_top.event, SimGeometryScript.BorderEvent.GOAL_LINE_RIGHT, "GOAL_LINE_RIGHT")
	assert_eq(wide_top.get_nearest_corner(), Vector2i(22, 0), "y <= 6.0 -> top-right corner (22, 0)")

	var wide_bot: SimGeometryScript.BorderHit = SimGeometryScript.segment_pitch_border_intersect(
		Vector2(0.0, 8.5 + 2.0 * eps),
		Vector2(-0.6, 8.5 + 2.0 * eps)
	)
	assert_true(wide_bot.hit and wide_bot.is_goal_line(), "Left wide shot is goal line")
	assert_eq(wide_bot.event, SimGeometryScript.BorderEvent.GOAL_LINE_LEFT, "GOAL_LINE_LEFT")
	assert_eq(wide_bot.get_nearest_corner(), Vector2i(0, 12), "y > 6.0 -> bottom-left corner (0, 12)")

	# 3. Sidelines
	var top_side: SimGeometryScript.BorderHit = SimGeometryScript.segment_pitch_border_intersect(
		Vector2(10.0, 0.0),
		Vector2(10.0, -0.5 - 2.0 * eps)
	)
	assert_true(top_side.hit and top_side.is_sideline(), "Top sideline crossed")
	assert_eq(top_side.event, SimGeometryScript.BorderEvent.SIDELINE_TOP, "SIDELINE_TOP")

	var bot_side: SimGeometryScript.BorderHit = SimGeometryScript.segment_pitch_border_intersect(
		Vector2(10.0, 12.0),
		Vector2(10.0, 12.6)
	)
	assert_true(bot_side.hit and bot_side.is_sideline(), "Bottom sideline crossed")
	assert_eq(bot_side.event, SimGeometryScript.BorderEvent.SIDELINE_BOTTOM, "SIDELINE_BOTTOM")

	# 4. Short of border (22.49) stays in bounds
	var in_bounds: SimGeometryScript.BorderHit = SimGeometryScript.segment_pitch_border_intersect(
		Vector2(21.0, 6.0),
		Vector2(22.49, 6.0)
	)
	assert_true(not in_bounds.hit, "Ball stopping at x=22.49 is still in bounds")

	# 5. Diagonal crossing sideline before goal line reports earliest border
	var diag_out: SimGeometryScript.BorderHit = SimGeometryScript.segment_pitch_border_intersect(
		Vector2(21.0, 0.0),
		Vector2(23.0, -1.0)
	)
	assert_true(diag_out.hit, "Diagonal crossing must hit")
	assert_eq(diag_out.event, SimGeometryScript.BorderEvent.SIDELINE_TOP, "Crosses y=-0.5 at t=0.5 before x=22.5 at t=0.75")
	assert_approx(diag_out.t, 0.5, "Earliest t=0.5")


func test_rear_blind_cone_and_reflections() -> void:
	var carrier: Vector2 = Vector2(10.0, 6.0)
	var forward: Vector2 = Vector2(1.0, 0.0)

	# Straight behind (-1, 0) -> in rear blind cone
	assert_true(
		SimGeometryScript.is_in_rear_blind_cone(carrier, forward, Vector2(9.0, 6.0)),
		"Directly behind is in 90-deg rear cone"
	)
	# Exactly 45 deg behind (-1, 1) -> inside rear blind cone (<= 45 deg)
	assert_true(
		SimGeometryScript.is_in_rear_blind_cone(carrier, forward, Vector2(9.0, 7.0)),
		"Exactly 45 deg behind is in rear blind cone"
	)
	# Slightly wider toward side (e.g. (-0.95, 1.0) -> ~46.5 deg from -forward) -> outside blind cone (front/lateral!)
	assert_true(
		not SimGeometryScript.is_in_rear_blind_cone(carrier, forward, Vector2(9.05, 7.0)),
		"46.5 deg from rear is lateral, outside blind cone"
	)
	# Stationary fallback uses team_side
	assert_true(
		SimGeometryScript.is_in_rear_blind_cone(carrier, Vector2.ZERO, Vector2(11.0, 6.0), SimConstantsScript.TeamSide.RIGHT),
		"RIGHT stationary faces (-1,0), so (+1,0) is behind"
	)

	# Reflections
	var refl: Vector2 = SimGeometryScript.reflect_vector(Vector2(1.0, 1.0), Vector2(-1.0, 0.0))
	assert_approx(refl.x, -sqrt(0.5), "Reflected x")
	assert_approx(refl.y, sqrt(0.5), "Reflected y")

	# GK rebound biased toward GK movement
	var reb_static: Vector2 = SimGeometryScript.compute_gk_rebound_direction(Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2.ZERO)
	assert_approx(reb_static.x, -1.0, "Static perpendicular rebound goes straight back")
	var reb_moving: Vector2 = SimGeometryScript.compute_gk_rebound_direction(Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 2.0))
	assert_true(reb_moving.x < 0.0 and reb_moving.y > 0.0, "GK moving +y biases rebound toward +y")
	assert_approx(reb_moving.length(), 1.0, "Rebound direction is normalized")

	# Block deflection symmetric sides & dead center
	var blk_dead: Vector2 = SimGeometryScript.compute_block_deflection_direction(Vector2(1.0, 0.0), Vector2(19.0, 6.0), Vector2(19.0, 6.0))
	assert_approx(blk_dead.x, -1.0, "Dead center block reflects straight back")
	var blk_side: Vector2 = SimGeometryScript.compute_block_deflection_direction(Vector2(1.0, 0.0), Vector2(19.0, 6.2), Vector2(19.0, 6.0))
	assert_true(blk_side.y > 0.0, "Contact on +y side deflects toward +y")
	assert_approx(blk_side.length(), 1.0, "Block deflection is normalized")


func test_snap_half_rounding_ties() -> void:
	# 1. Athlete .5 ties push toward own defensive half (x=0 for LEFT, x=22 for RIGHT, y=6 for both)
	assert_eq(
		SimGeometryScript.snap_athlete_cell(Vector2(10.5, 5.5), SimConstantsScript.TeamSide.LEFT),
		Vector2i(10, 6),
		"LEFT x=10.5 -> 10 (toward 0), y=5.5 -> 6 (toward 6)"
	)
	assert_eq(
		SimGeometryScript.snap_athlete_cell(Vector2(10.5, 9.5), SimConstantsScript.TeamSide.LEFT),
		Vector2i(10, 9),
		"LEFT x=10.5 -> 10, y=9.5 -> 9 (toward 6)"
	)
	# Wait: verify y=5.5 toward target y=6.0 -> 6, and y=6.5 toward target y=6.0 -> 6!
	assert_eq(
		SimGeometryScript.snap_athlete_cell(Vector2(10.5, 6.5), SimConstantsScript.TeamSide.LEFT),
		Vector2i(10, 6),
		"LEFT x=10.5 -> 10, y=6.5 -> 6"
	)
	assert_eq(
		SimGeometryScript.snap_athlete_cell(Vector2(10.5, 5.5), SimConstantsScript.TeamSide.RIGHT),
		Vector2i(11, 6),
		"RIGHT x=10.5 -> 11 (toward 22), y=5.5 -> 6 (toward 6)"
	)
	assert_eq(
		SimGeometryScript.snap_athlete_cell(Vector2(10.5, 6.5), SimConstantsScript.TeamSide.RIGHT),
		Vector2i(11, 6),
		"RIGHT x=10.5 -> 11, y=6.5 -> 6"
	)

	# 2. Loose ball .5 ties push toward center (11, 6)
	assert_eq(SimGeometryScript.snap_ball_cell(Vector2(10.5, 5.5)), Vector2i(11, 6), "Ball (10.5, 5.5) -> (11, 6)")
	assert_eq(SimGeometryScript.snap_ball_cell(Vector2(11.5, 6.5)), Vector2i(11, 6), "Ball (11.5, 6.5) -> (11, 6)")
	assert_eq(SimGeometryScript.snap_ball_cell(Vector2(22.7, -0.4)), Vector2i(22, 0), "Ball clamped to grid [0..22]x[0..12]")


func test_snap_occupancy_ties_and_cascade() -> void:
	# 1. Earlier arrival wins; 2nd retreats toward own defensive half and takes ball if carrier
	var a1: SimGeometryScript.SnapAthlete = SimGeometryScript.make_snap_athlete(
		1, SimConstantsScript.TeamSide.LEFT, Vector2(10.1, 6.0), 0.5, 5, false
	)
	var a2: SimGeometryScript.SnapAthlete = SimGeometryScript.make_snap_athlete(
		2, SimConstantsScript.TeamSide.LEFT, Vector2(10.2, 6.0), 1.0, 20, true
	)
	var list_1: Array[SimGeometryScript.SnapAthlete] = [a1, a2]
	var res_1: SimGeometryScript.SnapResult = SimGeometryScript.resolve_end_of_turn_snap(list_1, Vector2(10.2, 6.0), 2)
	assert_eq(res_1.player_cells[1], Vector2i(10, 6), "Earlier arrival (id=1) stays at (10,6)")
	assert_eq(res_1.player_cells[2], Vector2i(9, 6), "Later arrival (id=2, LEFT) retreats to (9,6)")
	assert_eq(res_1.ball_cell, Vector2i(9, 6), "Ball follows displaced carrier id=2 to (9,6)")

	# 2. Simultaneous arrival -> higher FIS wins; equal FIS -> lower ID wins; uncontested bystander not evicted
	var b1: SimGeometryScript.SnapAthlete = SimGeometryScript.make_snap_athlete(
		10, SimConstantsScript.TeamSide.RIGHT, Vector2(12.0, 6.0), 1.0, 8, false
	)
	var b2: SimGeometryScript.SnapAthlete = SimGeometryScript.make_snap_athlete(
		11, SimConstantsScript.TeamSide.RIGHT, Vector2(12.0, 6.0), 1.0, 15, false
	)
	var b3: SimGeometryScript.SnapAthlete = SimGeometryScript.make_snap_athlete(
		12, SimConstantsScript.TeamSide.RIGHT, Vector2(13.0, 6.0), 2.0, 1, false
	)
	var list_2: Array[SimGeometryScript.SnapAthlete] = [b1, b2, b3]
	var res_2: SimGeometryScript.SnapResult = SimGeometryScript.resolve_end_of_turn_snap(list_2, Vector2(11.0, 6.0), -1)
	assert_eq(res_2.player_cells[11], Vector2i(12, 6), "Higher FIS (15 vs 8) stays at (12,6)")
	assert_eq(res_2.player_cells[12], Vector2i(13, 6), "Uncontested bystander at (13,6) stays put")
	assert_eq(res_2.player_cells[10], Vector2i(14, 6), "Displaced RIGHT athlete skips occupied (13,6) to (14,6)")

	# Equal FIS tiebreak -> lower player_id wins
	var c1: SimGeometryScript.SnapAthlete = SimGeometryScript.make_snap_athlete(
		4, SimConstantsScript.TeamSide.LEFT, Vector2(5.0, 6.0), 1.0, 12, false
	)
	var c2: SimGeometryScript.SnapAthlete = SimGeometryScript.make_snap_athlete(
		3, SimConstantsScript.TeamSide.LEFT, Vector2(5.0, 6.0), 1.0, 12, false
	)
	var list_3: Array[SimGeometryScript.SnapAthlete] = [c1, c2]
	var res_3: SimGeometryScript.SnapResult = SimGeometryScript.resolve_end_of_turn_snap(list_3, Vector2(5.0, 6.0), -1)
	assert_eq(res_3.player_cells[3], Vector2i(5, 6), "Lower player_id=3 wins equal FIS tie")
	assert_eq(res_3.player_cells[4], Vector2i(4, 6), "Higher player_id=4 retreats to (4,6)")

	# 3. Goal-line Stage 2 adjacent y fallback (LEFT at x=0, y=6 cannot step left -> moves to (0,5))
	var g1: SimGeometryScript.SnapAthlete = SimGeometryScript.make_snap_athlete(
		20, SimConstantsScript.TeamSide.LEFT, Vector2(0.0, 6.0), 0.5, 10, false
	)
	var g2: SimGeometryScript.SnapAthlete = SimGeometryScript.make_snap_athlete(
		21, SimConstantsScript.TeamSide.LEFT, Vector2(0.0, 6.0), 1.0, 10, false
	)
	var list_4: Array[SimGeometryScript.SnapAthlete] = [g1, g2]
	var res_4: SimGeometryScript.SnapResult = SimGeometryScript.resolve_end_of_turn_snap(list_4, Vector2(0.0, 6.0), -1)
	assert_eq(res_4.player_cells[20], Vector2i(0, 6), "Winner stays at (0,6)")
	assert_eq(res_4.player_cells[21], Vector2i(0, 5), "Displaced at goal line x=0 uses Stage 2 adjacent y=(0,5)")

	# 4. Corner Stage 3 spiral fallback when Stage 1 (no cells left) and Stage 2 ((0,1) occupied) are blocked
	var k0: SimGeometryScript.SnapAthlete = SimGeometryScript.make_snap_athlete(
		30, SimConstantsScript.TeamSide.LEFT, Vector2(0.0, 0.0), 0.1, 10, false
	)
	var k1: SimGeometryScript.SnapAthlete = SimGeometryScript.make_snap_athlete(
		31, SimConstantsScript.TeamSide.LEFT, Vector2(0.0, 1.0), 0.2, 10, false
	)
	var k_disp: SimGeometryScript.SnapAthlete = SimGeometryScript.make_snap_athlete(
		32, SimConstantsScript.TeamSide.LEFT, Vector2(0.0, 0.0), 1.0, 10, false
	)
	var list_5: Array[SimGeometryScript.SnapAthlete] = [k0, k1, k_disp]
	var res_5: SimGeometryScript.SnapResult = SimGeometryScript.resolve_end_of_turn_snap(list_5, Vector2(0.0, 0.0), -1)
	assert_eq(res_5.player_cells[32], Vector2i(1, 0), "Corner spiral picks nearest free cell (1,0)")
