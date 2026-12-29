class_name GhostPreview
extends Node3D

## Local Ghost Preview ("sem adversário") toggled with 'G':
## Runs CoreSim locally on an isolated clone containing only the controlled team
## with 100% nominal accuracy (no dispersion/miss), showing Phase 2 trigger timing,
## dispersion/FIN% destination markers, and diagonal adjacency wind-up alerts
## (GDD v1.7 Sections 2, 5.1, 7.2, 8.2).

signal toggled(enabled: bool)
signal preview_updated(preview_data: Dictionary)

const EXPLICIT_LABEL: String = "Ghost Preview (sem adversário)"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const TurnRecorderScript: GDScript = preload("res://core_sim/turn_recorder.gd")

const GHOST_PIECE_HEIGHT: float = 0.65
const GHOST_PIECE_RADIUS: float = 0.30
const GHOST_BALL_RADIUS: float = 0.16

var _enabled: bool = false
var _visual_root: Node3D = null
var _last_preview: Dictionary = {
	"enabled": false,
	"label": EXPLICIT_LABEL,
	"valid": false,
	"phase2_trigger_time": -1.0,
	"duration": 0.0,
	"final_positions": {},
	"ball_final_pos": Vector2.ZERO,
	"nominal_deviated": false,
	"dispersion_markers": [],
	"fin_markers": [],
	"diagonal_alerts": [],
}


func _ready() -> void:
	_ensure_visual_root()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if handle_key_event(key_ev):
			var vp: Viewport = get_viewport()
			if vp != null:
				vp.set_input_as_handled()


func handle_key_event(key_ev: InputEventKey) -> bool:
	if key_ev == null or not key_ev.pressed or key_ev.echo:
		return false
	if key_ev.keycode == KEY_G:
		toggle()
		return true
	return false


func toggle() -> bool:
	set_enabled(not _enabled)
	return _enabled


func set_enabled(active: bool) -> void:
	if _enabled == active:
		return
	_enabled = active
	_ensure_visual_root()
	_visual_root.visible = _enabled
	if not _enabled:
		_clear_visuals()
		_last_preview["enabled"] = false
	toggled.emit(_enabled)


func is_enabled() -> bool:
	return _enabled


func get_label_text() -> String:
	return EXPLICIT_LABEL if _enabled else ""


func get_last_preview() -> Dictionary:
	return _last_preview


func compute_preview(
	live_state: MatchStateScript,
	orders: TurnOrdersScript,
	controlled_team_id: int,
	teammate_orders: TurnOrdersScript = null
) -> Dictionary:
	_ensure_visual_root()
	_clear_visuals()

	if not _enabled or live_state == null:
		_last_preview = {
			"enabled": _enabled,
			"label": EXPLICIT_LABEL,
			"valid": false,
			"phase2_trigger_time": -1.0,
			"duration": 0.0,
			"final_positions": {},
			"ball_final_pos": Vector2.ZERO,
			"nominal_deviated": false,
			"dispersion_markers": [],
			"fin_markers": [],
			"diagonal_alerts": [],
		}
		preview_updated.emit(_last_preview)
		return _last_preview

	var ghost_state: MatchStateScript = _build_isolated_nominal_state(live_state, controlled_team_id)
	var team_orders: TurnOrdersScript = _clone_orders(orders, controlled_team_id, ghost_state.turn_number)
	if teammate_orders != null:
		for mate_pid: int in teammate_orders.get_ordered_player_ids():
			if team_orders.get_phase1(mate_pid) == null and teammate_orders.get_phase1(mate_pid) != null:
				team_orders.set_phase1(mate_pid, teammate_orders.get_phase1(mate_pid).clone() as PhaseOrderScript)
			if team_orders.get_phase2(mate_pid) == null and teammate_orders.get_phase2(mate_pid) != null:
				team_orders.set_phase2(mate_pid, teammate_orders.get_phase2(mate_pid).clone() as PhaseOrderScript)
	var opp_orders: TurnOrdersScript = TurnOrdersScript.new()
	opp_orders.team_id = 1 - controlled_team_id
	opp_orders.turn_number = ghost_state.turn_number

	var left_ord: TurnOrdersScript = team_orders if controlled_team_id == SimConstantsScript.TeamSide.LEFT else opp_orders
	var right_ord: TurnOrdersScript = opp_orders if controlled_team_id == SimConstantsScript.TeamSide.LEFT else team_orders

	var recorder: TurnRecorderScript = TurnRecorderScript.new()
	var sim_res: CoreSimScript.TurnResult = CoreSimScript.simulate_turn(
		ghost_state,
		left_ord,
		right_ord,
		true,
		recorder
	)

	var final_positions: Dictionary = {}
	for p: PlayerStateScript in ghost_state.players:
		if p != null and p.team_id == controlled_team_id:
			final_positions[p.player_id] = p.position

	var dispersion_markers: Array[Dictionary] = []
	var fin_markers: Array[Dictionary] = []
	_collect_destination_metrics(live_state, team_orders, controlled_team_id, dispersion_markers, fin_markers)

	var diagonal_alerts: Array[Dictionary] = compute_diagonal_adjacency_alerts(
		live_state,
		team_orders,
		controlled_team_id
	)

	var nominal_deviated: bool = sim_res.has_event("pass_deviated") or sim_res.has_event("shot_off_target")

	_render_ghost_visuals(
		live_state,
		ghost_state,
		recorder,
		controlled_team_id,
		dispersion_markers,
		fin_markers,
		diagonal_alerts
	)

	_last_preview = {
		"enabled": true,
		"label": EXPLICIT_LABEL,
		"valid": sim_res.valid,
		"phase2_trigger_time": sim_res.phase2_trigger_time,
		"duration": sim_res.duration,
		"final_positions": final_positions,
		"ball_final_pos": ghost_state.ball.position,
		"nominal_deviated": nominal_deviated,
		"dispersion_markers": dispersion_markers,
		"fin_markers": fin_markers,
		"diagonal_alerts": diagonal_alerts,
		"validation_errors": sim_res.validation_errors,
	}
	preview_updated.emit(_last_preview)
	return _last_preview


static func compute_diagonal_adjacency_alerts(
	live_state: MatchStateScript,
	orders: TurnOrdersScript,
	controlled_team_id: int
) -> Array[Dictionary]:
	var alerts: Array[Dictionary] = []
	if live_state == null or orders == null:
		return alerts

	var opp_team: int = 1 - controlled_team_id
	var eps: float = SimConstantsScript.EPSILON

	for pid: int in orders.get_ordered_player_ids():
		var ally: PlayerStateScript = live_state.get_player(pid)
		if ally == null or ally.team_id != controlled_team_id:
			continue
		var p1: PhaseOrderScript = orders.get_phase1(pid)
		if p1 == null or not p1.has_ball_action():
			continue

		var launch_pos: Vector2 = p1.get_end_position(ally.position)
		var move_time: float = 0.0
		if p1.has_movement():
			var speed: float = SimConstantsScript.SPEED_DRIBBLE if ally.has_ball else SimConstantsScript.SPEED_RUN
			move_time = p1.compute_movement_distance(ally.position) / speed
		var windup_dur: float = CoreSimScript.get_windup_duration(p1.action_type)
		var release_deadline: float = move_time + windup_dur

		for opp: PlayerStateScript in live_state.players:
			if opp == null or opp.team_id != opp_team:
				continue
			var dx: float = absf(opp.position.x - launch_pos.x)
			var dy: float = absf(opp.position.y - launch_pos.y)
			# Diagonal adjacency (~1.0 in x and ~1.0 in y -> ~1.414 distance)
			if absf(dx - 1.0) <= 0.35 and absf(dy - 1.0) <= 0.35:
				var dist: float = opp.position.distance_to(launch_pos)
				var reach_dist: float = maxf(0.0, dist - SimConstantsScript.WINDUP_STEAL_RADIUS)
				var slide_time: float = reach_dist / SimConstantsScript.SPEED_SLIDE_TACKLE
				var run_time: float = reach_dist / SimConstantsScript.SPEED_RUN
				var slide_threat: bool = (
					opp.is_slide_tackle_available(live_state.turn_number)
					and opp.get_slide_tackle_distance() >= reach_dist - eps
					and slide_time <= release_deadline + eps
				)
				var run_threat: bool = run_time <= release_deadline + eps
				alerts.append({
					"ally_id": ally.player_id,
					"opponent_id": opp.player_id,
					"position": opp.position,
					"ally_pos": launch_pos,
					"distance": dist,
					"windup_duration": windup_dur,
					"slide_reach_time": slide_time,
					"run_reach_time": run_time,
					"slide_threatens_windup": slide_threat,
					"run_threatens_windup": run_threat,
				})
	return alerts


# ------------------------------------------------------------------------------
# Internal Clone, Metrics & Visual Rendering
# ------------------------------------------------------------------------------
func _build_isolated_nominal_state(
	live_state: MatchStateScript,
	controlled_team_id: int
) -> MatchStateScript:
	var ghost: MatchStateScript = MatchStateScript.new()
	ghost.turn_number = live_state.turn_number
	ghost.half = live_state.half
	ghost.turns_per_half = live_state.turns_per_half
	ghost.half_turn_count = live_state.half_turn_count
	ghost.phase = live_state.phase
	ghost.score_left = live_state.score_left
	ghost.score_right = live_state.score_right
	ghost.current_set_piece = live_state.current_set_piece
	ghost.set_piece_team = live_state.set_piece_team
	ghost.set_piece_spot = live_state.set_piece_spot
	ghost.turn_seed = 424242

	for p: PlayerStateScript in live_state.players:
		if p == null or p.team_id != controlled_team_id:
			continue
		var cp: PlayerStateScript = PlayerStateScript.new()
		cp.player_id = p.player_id
		cp.team_id = p.team_id
		cp.slot_index = p.slot_index
		cp.player_name = p.player_name
		cp.role = p.role
		cp.mov = p.mov
		# Nominal 100% accuracy projection (never deviates or misses in Ghost Preview)
		cp.pas = 100
		cp.pot = p.pot
		cp.fin = 100
		cp.dri = p.dri
		cp.def = p.def
		cp.fis = p.fis
		cp.alc = p.alc
		cp.fir = p.fir
		cp.equipped_skills.assign(p.equipped_skills)
		cp.skill_available_turn = p.skill_available_turn.duplicate(true)
		cp.slide_tackle_available_turn = p.slide_tackle_available_turn
		cp.position = p.position
		cp.prev_position = p.position
		cp.facing = p.facing
		cp.has_ball = p.has_ball
		cp.is_offside_flagged = false
		cp.is_gk_zone_active = p.is_gk_zone_active
		ghost.players.append(cp)

	# Place non-interfering offside-line anchors far outside the field at y=-50
	# so CoreSim never flags our attackers offside due to absent defenders.
	var opp_team: int = 1 - controlled_team_id
	var anchor_x: float = 22.0 if controlled_team_id == SimConstantsScript.TeamSide.LEFT else 0.0
	for k: int in range(2):
		var anchor: PlayerStateScript = PlayerStateScript.new()
		anchor.player_id = 900 + k
		anchor.team_id = opp_team
		anchor.slot_index = k
		anchor.role = SimConstantsScript.PlayerRole.OUTFIELD
		anchor.position = Vector2(anchor_x, -50.0 - float(k) * 5.0)
		anchor.prev_position = anchor.position
		ghost.players.append(anchor)

	ghost.ball = live_state.ball.clone()
	if ghost.ball.owner_id >= 0:
		var owner_in_ghost: PlayerStateScript = ghost.get_player(ghost.ball.owner_id)
		if owner_in_ghost == null:
			ghost.ball.set_loose_at(live_state.ball.position)
	return ghost


func _clone_orders(
	src: TurnOrdersScript,
	team_id: int,
	turn_number: int
) -> TurnOrdersScript:
	var out: TurnOrdersScript = TurnOrdersScript.new()
	out.team_id = team_id
	out.turn_number = turn_number
	if src == null:
		return out
	for pid_var: Variant in src.phase1_orders.keys():
		var po1: PhaseOrderScript = src.phase1_orders[pid_var] as PhaseOrderScript
		if po1 != null:
			out.set_phase1(int(pid_var), po1.clone() as PhaseOrderScript)
	for pid_var2: Variant in src.phase2_orders.keys():
		var po2: PhaseOrderScript = src.phase2_orders[pid_var2] as PhaseOrderScript
		if po2 != null:
			out.set_phase2(int(pid_var2), po2.clone() as PhaseOrderScript)
	return out


func _collect_destination_metrics(
	live_state: MatchStateScript,
	orders: TurnOrdersScript,
	controlled_team_id: int,
	dispersion_markers: Array[Dictionary],
	fin_markers: Array[Dictionary]
) -> void:
	for pid: int in orders.get_ordered_player_ids():
		var p: PlayerStateScript = live_state.get_player(pid)
		if p == null or p.team_id != controlled_team_id:
			continue
		var p1: PhaseOrderScript = orders.get_phase1(pid)
		var p2: PhaseOrderScript = orders.get_phase2(pid)
		var end1: Vector2 = p1.get_end_position(p.position) if p1 != null else p.position
		var end2: Vector2 = p2.get_end_position(end1) if p2 != null else end1

		var pairs: Array[Array] = [[p1, end1], [p2, end2]]
		for pair: Array in pairs:
			var po: PhaseOrderScript = pair[0] as PhaseOrderScript
			var origin: Vector2 = pair[1] as Vector2
			if po == null or not po.has_ball_action():
				continue
			var d: float = origin.distance_to(po.action_target)
			if po.action_type == SimConstantsScript.ActionType.SHOOT:
				var curve_side: int = int(po.skill_params.get("curve_side", 1))
				var prob: Dictionary = MatchRulesScript.estimate_shot_goal_probability(
					live_state,
					p,
					origin,
					po.action_target,
					po.skill_id,
					curve_side
				)
				fin_markers.append({
					"player_id": pid,
					"target": po.action_target,
					"fin_accuracy": float(prob.get("shot_accuracy", AttributeFormulasScript.shot_accuracy(p.fin, d))),
					"fin_effective": int(prob.get("fin_effective", AttributeFormulasScript.effective_fin(p.fin, d))),
					"goal_chance": float(prob.get("goal_chance", 0.0)),
					"goal_chance_pct": int(prob.get("goal_chance_pct", 0)),
				})
			else:
				var is_high: bool = (po.action_type == SimConstantsScript.ActionType.PASS_HIGH)
				dispersion_markers.append({
					"player_id": pid,
					"target": po.action_target,
					"exact_accuracy": AttributeFormulasScript.pass_exact_accuracy(p.pas, d, is_high),
					"dispersion_radius": AttributeFormulasScript.pass_dispersion_radius(p.pas, d, is_high),
				})


func _render_ghost_visuals(
	live_state: MatchStateScript,
	ghost_state: MatchStateScript,
	recorder: TurnRecorderScript,
	controlled_team_id: int,
	dispersion_markers: Array[Dictionary],
	fin_markers: Array[Dictionary],
	diagonal_alerts: Array[Dictionary]
) -> void:
	var ghost_mat: StandardMaterial3D = _make_mat(Color(0.45, 0.92, 1.0, 0.38))
	var trail_mat: StandardMaterial3D = _make_mat(Color(0.95, 0.98, 1.0, 0.50))
	var alert_mat: StandardMaterial3D = _make_mat(Color(1.0, 0.28, 0.15, 0.88))

	for p: PlayerStateScript in ghost_state.players:
		if p == null or p.team_id != controlled_team_id:
			continue
		var live_p: PlayerStateScript = live_state.get_player(p.player_id)
		if live_p == null or live_p.position.distance_squared_to(p.position) <= 1e-4:
			continue
		var body: CylinderMesh = CylinderMesh.new()
		body.top_radius = GHOST_PIECE_RADIUS * 0.65
		body.bottom_radius = GHOST_PIECE_RADIUS * 0.85
		body.height = GHOST_PIECE_HEIGHT
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "GhostPiece_%d" % p.player_id
		mi.mesh = body
		mi.material_override = ghost_mat
		mi.position = Vector3(p.position.x, GHOST_PIECE_HEIGHT * 0.5, p.position.y)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_root.add_child(mi)

	# Nominal ball trail from 20 Hz recorder samples
	var ball_sphere: SphereMesh = SphereMesh.new()
	ball_sphere.radius = GHOST_BALL_RADIUS
	ball_sphere.height = GHOST_BALL_RADIUS * 2.0
	var b_mi: MeshInstance3D = MeshInstance3D.new()
	b_mi.name = "GhostBallFinal"
	b_mi.mesh = ball_sphere
	b_mi.material_override = trail_mat
	b_mi.position = Vector3(ghost_state.ball.position.x, GHOST_BALL_RADIUS, ghost_state.ball.position.y)
	b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(b_mi)

	if recorder != null:
		for s_idx: int in range(0, recorder.samples.size(), 2):
			var fr: TurnRecorderScript.SampleFrame = recorder.samples[s_idx]
			var bx: float = float(fr.ball_x_q) / SimConstantsScript.POSITION_QUANT_SCALE
			var by: float = float(fr.ball_y_q) / SimConstantsScript.POSITION_QUANT_SCALE
			var dot: SphereMesh = SphereMesh.new()
			dot.radius = 0.06
			dot.height = 0.12
			var d_mi: MeshInstance3D = MeshInstance3D.new()
			d_mi.name = "GhostTrail_%d" % s_idx
			d_mi.mesh = dot
			d_mi.material_override = trail_mat
			d_mi.position = Vector3(bx, 0.09, by)
			d_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_visual_root.add_child(d_mi)

	for dm: Dictionary in dispersion_markers:
		var r: int = int(dm["dispersion_radius"])
		var target: Vector2 = dm["target"] as Vector2
		if r > 0:
			_add_ring(target, float(r), _make_mat(Color(1.0, 0.85, 0.25, 0.55)), "GhostDisp_%d" % int(dm["player_id"]))

	for fm: Dictionary in fin_markers:
		var target_f: Vector2 = fm["target"] as Vector2
		_add_ring(target_f, 0.28, _make_mat(Color(0.30, 1.0, 0.55, 0.75)), "GhostFin_%d" % int(fm["player_id"]))

	for al: Dictionary in diagonal_alerts:
		if bool(al["slide_threatens_windup"]) or bool(al["run_threatens_windup"]):
			var opp_pos: Vector2 = al["position"] as Vector2
			_add_ring(opp_pos, 0.48, alert_mat, "DiagAlert_%d_%d" % [int(al["ally_id"]), int(al["opponent_id"])])


func _ensure_visual_root() -> void:
	if _visual_root != null:
		return
	_visual_root = Node3D.new()
	_visual_root.name = "GhostPreviewRoot"
	_visual_root.visible = _enabled
	add_child(_visual_root)


func _clear_visuals() -> void:
	if _visual_root == null:
		return
	for child: Node in _visual_root.get_children():
		_visual_root.remove_child(child)
		child.free()


func _make_mat(col: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.render_priority = 6
	return mat


func _add_ring(center: Vector2, radius: float, mat: Material, ring_name: String) -> void:
	var segs: int = 20
	for i: int in range(segs):
		var a0: float = (float(i) / float(segs)) * TAU
		var a1: float = (float(i + 1) / float(segs)) * TAU
		var p0: Vector2 = center + Vector2(cos(a0), sin(a0)) * radius
		var p1: Vector2 = center + Vector2(cos(a1), sin(a1)) * radius
		var diff: Vector2 = p1 - p0
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(diff.length(), 0.004, 0.05)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "%s_%d" % [ring_name, i]
		mi.mesh = box
		mi.material_override = mat
		var mid: Vector2 = (p0 + p1) * 0.5
		mi.position = Vector3(mid.x, 0.085, mid.y)
		mi.rotation.y = -diff.angle()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_root.add_child(mi)
