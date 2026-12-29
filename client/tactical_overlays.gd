class_name TacticalOverlays
extends Node3D

## Hierarchical Z-Ordered tactical overlays for the greybox 3D pitch
## (GDD v1.7 Sections 2, 3, 5, 8.2 — Compatibility WebGL safe, zero 3D physics nodes).

signal space_peek_changed(active: bool)

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const SimGeometryScript: GDScript = preload("res://core_sim/sim_geometry.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")
const SkillHooksScript: GDScript = preload("res://core_sim/skill_hooks.gd")
const SkillEngineScript: GDScript = preload("res://core_sim/skill_engine.gd")
const InputControllerScript: GDScript = preload("res://client/input_controller.gd")

# Strict Z-Order Layers (Y height + render_priority)
const LAYER_1_GK_Y: float = 0.020
const LAYER_2_EXCLUSION_Y: float = 0.030
const LAYER_3_ZONES_Y: float = 0.040
const LAYER_4_ARROWS_P1_Y: float = 0.055
const LAYER_4_ARROWS_P2_Y: float = 0.062
const LAYER_4_TOP_Y: float = 0.072

const PRIORITY_LAYER_1_GK: int = 1
const PRIORITY_LAYER_2_EXCLUSION: int = 2
const PRIORITY_LAYER_3_ZONES: int = 3
const PRIORITY_LAYER_4_ARROWS: int = 4
const PRIORITY_LAYER_4_TOP: int = 5

const ALPHA_ARROW_INACTIVE: float = 0.35
const ALPHA_ARROW_ACTIVE: float = 1.00
const ALPHA_TEAMMATE_DRAFT: float = 0.50
const ALPHA_ZONE_SUBTLE: float = 0.15
const ALPHA_ZONE_HIGHLIGHT: float = 0.55

var _layers: Dictionary = {} # layer_idx (int) -> Node3D
var _space_peek_active: bool = false
var _last_overlay_data: Dictionary = {}
var _hover_marker: MeshInstance3D = null
var _drag_preview_root: Node3D = null
var _mov_range_tiles_root: Node3D = null
var _int_zone_roots: Dictionary = {} # player_id (int) -> Node3D
var _bote_ring_roots: Dictionary = {} # player_id (int) -> Node3D
var _jdc_ring_roots: Dictionary = {} # player_id (int) -> Node3D
var _offside_flag_roots: Dictionary = {} # player_id (int) -> Node3D
var _gk_zone_root: Node3D = null
var _gk_zone_player_id: int = -1
var _last_drag_preview_tiles_count: int = 0


func _ready() -> void:
	_ensure_layers()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if handle_key_event(key_ev):
			var vp: Viewport = get_viewport()
			if vp != null:
				vp.set_input_as_handled()


func handle_key_event(key_ev: InputEventKey) -> bool:
	if key_ev == null or key_ev.echo:
		return false
	if key_ev.keycode == KEY_SPACE:
		set_space_peek(key_ev.pressed)
		return true
	return false


func set_space_peek(active: bool) -> void:
	if _space_peek_active == active:
		return
	_space_peek_active = active
	space_peek_changed.emit(_space_peek_active)


func is_space_peek_active() -> bool:
	return _space_peek_active


func get_last_overlay_data() -> Dictionary:
	return _last_overlay_data


func get_last_drag_preview_tiles_count() -> int:
	return _last_drag_preview_tiles_count


func set_hover_cell(cell_pos: Variant) -> void:
	if cell_pos == null or not (cell_pos is Vector2):
		if _hover_marker != null:
			_hover_marker.visible = false
		return
	var sim_pos: Vector2 = cell_pos as Vector2
	var snapped: Vector2 = Vector2(
		float(clampi(int(round(sim_pos.x)), SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X)),
		float(clampi(int(round(sim_pos.y)), SimConstantsScript.GRID_MIN_Y, SimConstantsScript.GRID_MAX_Y))
	)
	if _hover_marker == null:
		var ring_mesh: TorusMesh = TorusMesh.new()
		ring_mesh.inner_radius = 0.35
		ring_mesh.outer_radius = 0.43
		ring_mesh.rings = 24
		ring_mesh.ring_segments = 12
		_hover_marker = MeshInstance3D.new()
		_hover_marker.name = "HoverCellMarker"
		_hover_marker.mesh = ring_mesh
		_hover_marker.material_override = _make_overlay_mat(Color(0.50, 0.88, 1.0, 0.45), PRIORITY_LAYER_4_TOP)
		_hover_marker.scale = Vector3(1.0, 0.14, 1.0)
		_hover_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_hover_marker)
	_hover_marker.position = Vector3(snapped.x, LAYER_4_TOP_Y + 0.004, snapped.y)
	_hover_marker.visible = true


func set_drag_preview(preview: Dictionary) -> void:
	if _drag_preview_root == null:
		_drag_preview_root = Node3D.new()
		_drag_preview_root.name = "DragPreviewRoot"
		add_child(_drag_preview_root)

	for child: Node in _drag_preview_root.get_children():
		_drag_preview_root.remove_child(child)
		child.free()

	_last_drag_preview_tiles_count = 0
	var is_active: bool = bool(preview.get("active", false))
	if _mov_range_tiles_root != null and is_instance_valid(_mov_range_tiles_root):
		_mov_range_tiles_root.visible = not is_active

	if not is_active:
		return

	var from_pos: Vector2 = preview.get("from_pos", Vector2.ZERO) as Vector2
	var to_pos: Vector2 = preview.get("to_pos", Vector2.ZERO) as Vector2
	var kind: String = str(preview.get("kind", "move"))
	var phase: int = int(preview.get("phase", 1))
	var clamped: bool = bool(preview.get("clamped", false))

	if kind == "cancel":
		var mat_cancel: StandardMaterial3D = _make_overlay_mat(Color(1.0, 0.35, 0.35, 0.90), PRIORITY_LAYER_4_TOP)
		_add_circle_ring(_drag_preview_root, from_pos, 0.45, 24, 0.06, LAYER_4_TOP_Y + 0.006, mat_cancel, "DragCancelRing")
		return

	var col: Color = Color(0.25, 0.88, 1.0, 0.98)
	var dashed: bool = (phase == 2)
	if kind == "slide":
		var in_range_s: bool = bool(preview.get("in_range", true))
		col = Color(1.0, 0.56, 0.14, 0.98) if in_range_s else Color(1.0, 0.28, 0.24, 0.96)
		dashed = false
	elif phase == 2:
		col = Color(1.0, 0.86, 0.22, 0.98)
		dashed = true
	elif kind == "shoot":
		var g_chance: float = float(preview.get("goal_chance", 0.5))
		col = _goal_chance_color(g_chance)
		dashed = true
	elif kind == "pass":
		col = Color(0.25, 0.98, 0.55, 0.98)
		dashed = true

	var mat_prev: StandardMaterial3D = _make_overlay_mat(col, PRIORITY_LAYER_4_TOP)
	if from_pos.distance_squared_to(to_pos) > 1e-6:
		if dashed:
			_add_dashed_arrow(_drag_preview_root, from_pos, to_pos, 0.08, LAYER_4_TOP_Y + 0.005, mat_prev, "DragPreviewArrow")
		else:
			_add_arrow(_drag_preview_root, from_pos, to_pos, 0.09, LAYER_4_TOP_Y + 0.005, mat_prev, "DragPreviewArrow")

	_add_circle_ring(_drag_preview_root, to_pos, 0.34, 24, 0.055, LAYER_4_TOP_Y + 0.006, mat_prev, "DragPreviewTargetRing")
	_add_handle_disc(_drag_preview_root, to_pos, 0.20, LAYER_4_TOP_Y + 0.006, mat_prev, "DragPreviewHandle")

	if kind == "slide":
		var max_slide_dist: float = float(preview.get("max_dist", 0.0))
		if max_slide_dist > 0.1:
			var slide_fill: Color = Color(1.0, 0.56, 0.14, 0.24)
			var slide_border: Color = Color(1.0, 0.72, 0.24, 0.65)
			_last_drag_preview_tiles_count = _add_reachable_tiles_grid(
				_drag_preview_root,
				from_pos,
				max_slide_dist,
				slide_fill,
				slide_border,
				LAYER_3_ZONES_Y + 0.004,
				PRIORITY_LAYER_3_ZONES,
				"DragSlideTiles",
				true
			)
		_add_single_tile_highlight(
			_drag_preview_root,
			to_pos,
			Color(col.r, col.g, col.b, 0.40),
			LAYER_3_ZONES_Y + 0.005,
			PRIORITY_LAYER_3_ZONES,
			"SlideTargetTile"
		)
		var in_range_d: bool = bool(preview.get("in_range", true))
		if in_range_d and preview.has("deflection_end"):
			var defl_end: Vector2 = preview["deflection_end"] as Vector2
			if to_pos.distance_squared_to(defl_end) > 1e-6:
				var mat_defl: StandardMaterial3D = _make_overlay_mat(Color(1.0, 0.78, 0.22, 0.88), PRIORITY_LAYER_4_TOP)
				_add_dashed_arrow(_drag_preview_root, to_pos, defl_end, 0.06, LAYER_4_TOP_Y + 0.004, mat_defl, "SlideDeflPreview")
	elif kind == "move":
		var max_dist: float = float(preview.get("max_dist", 0.0))
		if max_dist > 0.1:
			var tile_fill: Color = Color(1.0, 0.82, 0.18, 0.24) if phase == 2 else Color(0.18, 0.78, 1.0, 0.24)
			var tile_border: Color = Color(1.0, 0.90, 0.35, 0.62) if phase == 2 else Color(0.35, 0.92, 1.0, 0.62)
			_last_drag_preview_tiles_count = _add_reachable_tiles_grid(
				_drag_preview_root,
				from_pos,
				max_dist,
				tile_fill,
				tile_border,
				LAYER_3_ZONES_Y + 0.004,
				PRIORITY_LAYER_3_ZONES,
				"DragMovTiles",
				true
			)
		_add_single_tile_highlight(
			_drag_preview_root,
			to_pos,
			Color(col.r, col.g, col.b, 0.42),
			LAYER_3_ZONES_Y + 0.005,
			PRIORITY_LAYER_3_ZONES,
			"DragMovTargetTile"
		)
	elif kind == "pass" or kind == "shoot":
		var max_pass_dist: float = float(preview.get("max_dist", 0.0))
		if max_pass_dist > 0.1:
			var is_high_p: bool = bool(preview.get("is_high_pass", false))
			var pass_fill: Color = Color(1.0, 0.84, 0.20, 0.22) if phase == 2 else (Color(0.25, 0.90, 0.95, 0.20) if is_high_p else Color(0.22, 0.95, 0.50, 0.20))
			var pass_border: Color = Color(1.0, 0.92, 0.40, 0.62) if phase == 2 else (Color(0.45, 0.95, 1.0, 0.56) if is_high_p else Color(0.35, 1.0, 0.60, 0.56))
			_last_drag_preview_tiles_count = _add_reachable_tiles_grid(
				_drag_preview_root,
				from_pos,
				max_pass_dist,
				pass_fill,
				pass_border,
				LAYER_3_ZONES_Y + 0.004,
				PRIORITY_LAYER_3_ZONES,
				"DragPassTiles",
				true
			)
		if kind == "shoot":
			var drag_goal_pct: int = int(preview.get("goal_chance_pct", int(round(float(preview.get("goal_chance", 0.0)) * 100.0))))
			_add_goal_chance_badge_3d(_drag_preview_root, to_pos, drag_goal_pct, col, "DragShotGoalLabel")
			if preview.has("gk_pos") and preview.has("gk_dive_end_pos"):
				var d_gk_pos: Vector2 = preview["gk_pos"] as Vector2
				var d_gk_end: Vector2 = preview["gk_dive_end_pos"] as Vector2
				if d_gk_pos.distance_to(d_gk_end) > 0.10:
					var mat_gk_dive: StandardMaterial3D = _make_overlay_mat(Color(0.35, 0.85, 1.0, 0.72), PRIORITY_LAYER_4_TOP)
					_add_dashed_arrow(_drag_preview_root, d_gk_pos, d_gk_end, 0.055, LAYER_4_TOP_Y + 0.004, mat_gk_dive, "DragGkDivePreview")
		elif kind == "pass":
			var target_tile_col: Color = Color(1.0, 0.86, 0.22, 0.44) if phase == 2 else Color(0.25, 0.98, 0.55, 0.42)
			_add_single_tile_highlight(
				_drag_preview_root,
				to_pos,
				target_tile_col,
				LAYER_3_ZONES_Y + 0.005,
				PRIORITY_LAYER_3_ZONES,
				"DragPassTargetTile"
			)
			var disp_r: int = int(preview.get("dispersion_radius", 0))
			if disp_r > 0:
				var mat_disp: StandardMaterial3D = _make_overlay_mat(Color(1.0, 0.80, 0.20, 0.78), PRIORITY_LAYER_4_TOP)
				_add_circle_ring(_drag_preview_root, to_pos, float(disp_r), 28, 0.06, LAYER_4_TOP_Y + 0.004, mat_disp, "DragDispersionRing")
			else:
				var exact_ring_col: Color = Color(1.0, 0.88, 0.28, 0.90) if phase == 2 else Color(0.20, 0.95, 0.55, 0.85)
				var mat_exact: StandardMaterial3D = _make_overlay_mat(exact_ring_col, PRIORITY_LAYER_4_TOP)
				_add_circle_ring(_drag_preview_root, to_pos, 0.35, 20, 0.06, LAYER_4_TOP_Y + 0.004, mat_exact, "DragExactPassRing")

	if clamped and preview.has("raw_pos"):
		var raw_pos: Vector2 = preview["raw_pos"] as Vector2
		if to_pos.distance_to(raw_pos) > 0.25:
			var mat_clamp: StandardMaterial3D = _make_overlay_mat(Color(0.95, 0.42, 0.35, 0.45), PRIORITY_LAYER_4_TOP)
			_add_dashed_arrow(_drag_preview_root, to_pos, raw_pos, 0.035, LAYER_4_TOP_Y + 0.003, mat_clamp, "DragClampTether")


func get_layer_node(layer_index: int) -> Node3D:
	_ensure_layers()
	return _layers.get(layer_index, null) as Node3D


func _ensure_layers() -> void:
	if not _layers.is_empty():
		return
	for idx: int in [1, 2, 3, 4]:
		var node: Node3D = Node3D.new()
		node.name = "ZLayer_%d" % idx
		add_child(node)
		_layers[idx] = node


func _clear_layers() -> void:
	_ensure_layers()
	_mov_range_tiles_root = null
	_int_zone_roots.clear()
	_bote_ring_roots.clear()
	_jdc_ring_roots.clear()
	_offside_flag_roots.clear()
	_gk_zone_root = null
	_gk_zone_player_id = -1
	for idx_var: Variant in _layers.keys():
		var layer_node: Node3D = _layers[idx_var] as Node3D
		if layer_node == null:
			continue
		for child: Node in layer_node.get_children():
			layer_node.remove_child(child)
			child.free()


func sync_live_positions(players_pos: Dictionary) -> void:
	for pid_var: Variant in players_pos.keys():
		var pos_var: Variant = players_pos[pid_var]
		if not (pos_var is Vector2):
			continue
		var pos: Vector2 = pos_var as Vector2
		var pid: int = int(pid_var)
		var world_xz: Vector3 = Vector3(pos.x, 0.0, pos.y)

		var z_root: Node3D = _int_zone_roots.get(pid, null) as Node3D
		if z_root != null and is_instance_valid(z_root):
			z_root.position = world_xz

		var b_root: Node3D = _bote_ring_roots.get(pid, null) as Node3D
		if b_root != null and is_instance_valid(b_root):
			b_root.position = world_xz

		var j_root: Node3D = _jdc_ring_roots.get(pid, null) as Node3D
		if j_root != null and is_instance_valid(j_root):
			j_root.position = world_xz

		var f_root: Node3D = _offside_flag_roots.get(pid, null) as Node3D
		if f_root != null and is_instance_valid(f_root):
			f_root.position = world_xz

		if pid == _gk_zone_player_id and _gk_zone_root != null and is_instance_valid(_gk_zone_root):
			_gk_zone_root.position = world_xz


func set_playback_visual_mode(playing: bool) -> void:
	_ensure_layers()
	if _mov_range_tiles_root != null and is_instance_valid(_mov_range_tiles_root):
		_mov_range_tiles_root.visible = not playing
	if playing:
		if _hover_marker != null and is_instance_valid(_hover_marker):
			_hover_marker.visible = false
		if _drag_preview_root != null and is_instance_valid(_drag_preview_root):
			_drag_preview_root.visible = false
	else:
		if _drag_preview_root != null and is_instance_valid(_drag_preview_root):
			_drag_preview_root.visible = true
	var layer4: Node3D = _layers.get(4, null) as Node3D
	if layer4 != null and is_instance_valid(layer4):
		layer4.visible = not playing


# ------------------------------------------------------------------------------
# Main Rebuild
# ------------------------------------------------------------------------------
func rebuild(
	state: MatchStateScript,
	orders: TurnOrdersScript,
	selected_player_id: int,
	controlled_team_id: int,
	slide_tackle_armed: bool = false,
	teammate_orders: TurnOrdersScript = null
) -> Dictionary:
	_clear_layers()
	var layer4_node: Node3D = _layers.get(4, null) as Node3D
	if layer4_node != null:
		layer4_node.visible = true
	if state == null:
		_last_overlay_data = {}
		return _last_overlay_data

	var sel_p: PlayerStateScript = state.get_player(selected_player_id) if selected_player_id >= 0 else null
	var sel_p1: PhaseOrderScript = orders.get_phase1(selected_player_id) if (orders != null and selected_player_id >= 0) else null
	var sel_p2: PhaseOrderScript = orders.get_phase2(selected_player_id) if (orders != null and selected_player_id >= 0) else null

	# Collect ball trajectories planned by selected player (for highlighting zones & computing metrics)
	var planned_ball_segments: Array[Dictionary] = _collect_planned_ball_segments(sel_p, sel_p1, sel_p2)

	# --------------------------------------------------------------------------
	# LAYER 1: Opposing GK Defense Zone
	# --------------------------------------------------------------------------
	var gk_zone_info: Dictionary = _build_layer1_gk_zone(state, controlled_team_id, sel_p, sel_p1, sel_p2)

	# --------------------------------------------------------------------------
	# LAYER 2: Set-Piece Exclusion Zone (<= 2.5 casas)
	# --------------------------------------------------------------------------
	var exclusion_info: Dictionary = _build_layer2_exclusion_zone(state)

	# --------------------------------------------------------------------------
	# LAYER 3: Interception Zones & Block Shadow (~15% subtle, highlighted on select/cross)
	# --------------------------------------------------------------------------
	var zones_info: Dictionary = _build_layer3_zones(state, orders, selected_player_id, planned_ball_segments)
	var reachable_mov_tiles_count: int = 0
	if sel_p != null and sel_p.team_id == controlled_team_id:
		var total_mov: float = _get_effective_mov_budget(state, orders, sel_p)
		var dist_1: float = sel_p1.compute_movement_distance(sel_p.position) if sel_p1 != null else 0.0
		var center_1: Vector2 = sel_p1.get_end_position(sel_p.position) if sel_p1 != null else sel_p.position
		var mov_origin: Vector2 = Vector2.ZERO
		var mov_range: float = 0.0
		var mov_phase: int = 0
		var is_slide_grid: bool = false
		if slide_tackle_armed:
			is_slide_grid = true
			if sel_p1 == null or not sel_p1.has_movement():
				mov_origin = sel_p.position
				mov_range = sel_p.get_slide_tackle_distance()
				mov_phase = 1
			elif not sel_p1.is_slide_tackle():
				var rem_s: float = total_mov - dist_1
				mov_origin = center_1
				mov_range = minf(rem_s, sel_p.get_slide_tackle_distance())
				mov_phase = 2
		elif sel_p1 == null or not sel_p1.has_movement():
			mov_origin = sel_p.position
			mov_range = total_mov
			mov_phase = 1
		elif (sel_p2 == null or not sel_p2.has_movement()) and not sel_p1.is_slide_tackle():
			var rem_mov: float = total_mov - dist_1
			if rem_mov >= 1.0 - SimConstantsScript.EPSILON:
				mov_origin = center_1
				mov_range = rem_mov
				mov_phase = 2
		if mov_phase > 0 and mov_range >= 1.0 - SimConstantsScript.EPSILON:
			_mov_range_tiles_root = Node3D.new()
			_mov_range_tiles_root.name = "MovRangeTilesRoot"
			get_layer_node(3).add_child(_mov_range_tiles_root)
			var m_fill: Color = Color(1.0, 0.56, 0.14, 0.24) if is_slide_grid else (Color(1.0, 0.82, 0.18, 0.22) if mov_phase == 2 else Color(0.18, 0.78, 1.0, 0.22))
			var m_border: Color = Color(1.0, 0.72, 0.24, 0.65) if is_slide_grid else (Color(1.0, 0.90, 0.32, 0.55) if mov_phase == 2 else Color(0.32, 0.90, 1.0, 0.55))
			reachable_mov_tiles_count = _add_reachable_tiles_grid(
				_mov_range_tiles_root,
				mov_origin,
				mov_range,
				m_fill,
				m_border,
				LAYER_3_ZONES_Y + 0.002,
				PRIORITY_LAYER_3_ZONES,
				"MovRangeTiles",
				true
			)

	# --------------------------------------------------------------------------
	# LAYER 4: 2-Phase Arrows (35%/100%), 1v1 DEF vs DRI, Dispersion, FIN%+GK, Slide Vector, Offside, Space Cooldowns
	# --------------------------------------------------------------------------
	var involved_pass_ids: Dictionary = _compute_involved_pass_ids(orders, selected_player_id)
	var arrows_info: Dictionary = _build_layer4_arrows(state, orders, selected_player_id, controlled_team_id, involved_pass_ids)
	if teammate_orders != null:
		var mate_opacities: Dictionary = _build_layer4_teammate_draft_arrows(state, teammate_orders, orders, controlled_team_id)
		arrows_info["teammate_opacities"] = mate_opacities
	var duel_info: Dictionary = _compute_and_draw_duels(state, sel_p, sel_p1, sel_p2)
	var dispersion_info: Dictionary = _compute_and_draw_dispersion(sel_p, sel_p1, sel_p2)
	var shot_info: Dictionary = _compute_and_draw_shot_projection(state, controlled_team_id, sel_p, sel_p1, sel_p2)
	var slide_info: Dictionary = _compute_and_draw_slide_deflection(sel_p, sel_p1, sel_p2)
	var offside_info: Dictionary = _compute_and_draw_offside(state, selected_player_id, involved_pass_ids)
	var wave3_info: Dictionary = _build_wave3_reactive_overlays(state, orders, controlled_team_id, selected_player_id)
	var wave4_info: Dictionary = _build_wave4_defense_overlays(state, orders, controlled_team_id, selected_player_id)
	var wave5_info: Dictionary = _build_wave5_gk_overlays(state, orders, controlled_team_id, selected_player_id)
	var interactive_handles: Array[Dictionary] = _build_interactive_handle_overlays(state, orders, selected_player_id, controlled_team_id)
	var cooldown_details: Array[Dictionary] = _collect_cooldown_details(state)

	_last_overlay_data = {
		"z_order": {
			"layer_1_y": LAYER_1_GK_Y,
			"layer_2_y": LAYER_2_EXCLUSION_Y,
			"layer_3_y": LAYER_3_ZONES_Y,
			"layer_4_y": LAYER_4_TOP_Y,
			"layer_1_priority": PRIORITY_LAYER_1_GK,
			"layer_2_priority": PRIORITY_LAYER_2_EXCLUSION,
			"layer_3_priority": PRIORITY_LAYER_3_ZONES,
			"layer_4_priority": PRIORITY_LAYER_4_TOP,
		},
		"gk_zone": gk_zone_info,
		"exclusion_zone": exclusion_info,
		"zones": zones_info,
		"arrows": arrows_info,
		"duel_indicator": duel_info,
		"dispersion": dispersion_info,
		"shot_projection": shot_info,
		"slide_deflection": slide_info,
		"offside": offside_info,
		"wave3_reactive": wave3_info,
		"wave4_defense": wave4_info,
		"wave5_gk": wave5_info,
		"interactive_handles": interactive_handles,
		"reachable_mov_tiles_count": reachable_mov_tiles_count,
		"space_peek_active": _space_peek_active,
		"cooldown_details": cooldown_details,
	}
	return _last_overlay_data


func get_hud_summary_text() -> String:
	if _last_overlay_data.is_empty():
		return ""
	var parts: Array[String] = []
	var shot_d: Dictionary = _last_overlay_data.get("shot_projection", {}) as Dictionary
	if bool(shot_d.get("active", false)):
		var gpct: int = int(shot_d.get("goal_chance_pct", int(round(float(shot_d.get("goal_chance", 0.0)) * 100.0))))
		var pct: int = int(round(float(shot_d.get("fin_accuracy", 0.0)) * 100.0))
		var sk_tag: String = " [%s]" % str(shot_d.get("skill_id", "")) if not str(shot_d.get("skill_id", "")).is_empty() else ""
		parts.append("GOL: %d%% | FIN: %d%% -> %s%s" % [gpct, pct, str(shot_d.get("gk_outcome_label", "")), sk_tag])

	var disp_d: Dictionary = _last_overlay_data.get("dispersion", {}) as Dictionary
	if bool(disp_d.get("active", false)):
		var dpct: int = int(round(float(disp_d.get("exact_accuracy", 0.0)) * 100.0))
		var psk: String = str(disp_d.get("skill_id", ""))
		var psk_tag: String = " [%s]" % psk if not psk.is_empty() else ""
		parts.append("Passe: %d%% (r=%d)%s" % [dpct, int(disp_d.get("dispersion_radius", 0)), psk_tag])

	var duel_d: Dictionary = _last_overlay_data.get("duel_indicator", {}) as Dictionary
	if bool(duel_d.get("active", false)):
		var win_str: String = "DRI Vence" if bool(duel_d.get("dribbler_wins", false)) else "DEF Rouba"
		parts.append("1v1 DEF %d vs DRI %d (%s)" % [
			int(duel_d.get("defender_def", 0)),
			int(duel_d.get("dribbler_dri", 0)),
			win_str,
		])

	var off_d: Dictionary = _last_overlay_data.get("offside", {}) as Dictionary
	if not (off_d.get("flagged_visible_ids", []) as Array).is_empty():
		parts.append("IMPEDIMENTO")

	var w3_d: Dictionary = _last_overlay_data.get("wave3_reactive", {}) as Dictionary
	var ant_count: int = (w3_d.get("antecipacao_strips", []) as Array).size()
	var mark_count: int = (w3_d.get("marcacao_links", []) as Array).size()
	var pivo_count: int = (w3_d.get("pivo_shields", []) as Array).size()
	if ant_count > 0:
		parts.append("Antecipação(%d)" % ant_count)
	if mark_count > 0:
		parts.append("Marcação(%d)" % mark_count)
	if pivo_count > 0:
		parts.append("Pivô(%d)" % pivo_count)

	var w4_d: Dictionary = _last_overlay_data.get("wave4_defense", {}) as Dictionary
	var esp_count: int = (w4_d.get("espelhamento_links", []) as Array).size()
	var jdc_count: int = (w4_d.get("jogo_de_corpo_ids", []) as Array).size()
	var bl_count: int = (w4_d.get("bote_limpo_zones", []) as Array).size()
	if esp_count > 0:
		parts.append("Espelhamento(%d)" % esp_count)
	if jdc_count > 0:
		parts.append("Jogo de Corpo(%d)" % jdc_count)
	if bl_count > 0:
		parts.append("Bote Limpo(%d)" % bl_count)

	var w5_d: Dictionary = _last_overlay_data.get("wave5_gk", {}) as Dictionary
	if bool(w5_d.get("ponte_active", false)):
		parts.append("Ponte(%.1f)" % float(w5_d.get("ponte_zone_width", 0.0)))
	if bool(w5_d.get("saida_de_libero_active", false)):
		parts.append("Líbero(+2 MOV)")
	if bool(w5_d.get("reposicao_relampago_active", false)):
		parts.append("Reposição")
	if bool(w5_d.get("lancamento_teleguiado_active", false)):
		parts.append("Teleguiado")

	if _space_peek_active:
		parts.append("Espaço: Linha Impedimento + Cooldowns (12)")

	return " | ".join(parts)


# ------------------------------------------------------------------------------
# Layer 1: GK Defense Zone
# ------------------------------------------------------------------------------
func _build_layer1_gk_zone(
	state: MatchStateScript,
	controlled_team_id: int,
	sel_p: PlayerStateScript,
	sel_p1: PhaseOrderScript,
	sel_p2: PhaseOrderScript
) -> Dictionary:
	var opp_team: int = 1 - controlled_team_id
	var opp_gk: PlayerStateScript = state.get_goalkeeper(opp_team)
	if opp_gk == null:
		return {"visible": false, "width": 0.0}

	var own_pa: Rect2 = (
		SimConstantsScript.PENALTY_AREA_LEFT
		if opp_team == SimConstantsScript.TeamSide.LEFT
		else SimConstantsScript.PENALTY_AREA_RIGHT
	)
	if not _point_in_rect(opp_gk.position, own_pa):
		return {"visible": false, "width": 0.0}

	var shot_origin: Vector2 = sel_p.position if sel_p != null else state.ball.position
	var opp_goal_x: float = SimConstantsScript.GOAL_RIGHT_X if controlled_team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.GOAL_LEFT_X
	var shot_target: Vector2 = Vector2(opp_goal_x, SimConstantsScript.CENTER_Y)
	var has_aimed_shot: bool = false

	for po: PhaseOrderScript in [sel_p1, sel_p2]:
		if po != null and po.action_type == SimConstantsScript.ActionType.SHOOT:
			if po == sel_p1 and sel_p != null:
				shot_origin = sel_p.position
				if sel_p1.has_movement():
					shot_origin = sel_p1.get_end_position(sel_p.position)
			elif po == sel_p2 and sel_p != null:
				var end1: Vector2 = sel_p1.get_end_position(sel_p.position) if sel_p1 != null else sel_p.position
				shot_origin = sel_p2.get_end_position(end1)
			shot_target = po.action_target
			has_aimed_shot = true
			break

	var shot_vec: Vector2 = shot_target - shot_origin
	var shot_dist: float = maxf(0.1, shot_vec.length())
	var zone_width: float = AttributeFormulasScript.gk_effective_zone_width(opp_gk.alc, shot_dist, false)
	var seg: PackedVector2Array = SimGeometryScript.build_gk_defense_segment(
		opp_gk.position,
		shot_vec,
		zone_width,
		own_pa
	)
	if seg.size() < 2:
		return {"visible": false, "width": 0.0}

	var alpha: float = 0.55 if has_aimed_shot else 0.25
	var mat: StandardMaterial3D = _make_overlay_mat(Color(0.20, 0.78, 0.96, alpha), PRIORITY_LAYER_1_GK)
	_gk_zone_root = Node3D.new()
	_gk_zone_root.name = "GKZoneRoot"
	_gk_zone_root.position = Vector3(opp_gk.position.x, 0.0, opp_gk.position.y)
	get_layer_node(1).add_child(_gk_zone_root)
	_gk_zone_player_id = opp_gk.player_id
	_add_line_segment(_gk_zone_root, seg[0] - opp_gk.position, seg[1] - opp_gk.position, 0.22, LAYER_1_GK_Y, mat, "GKZoneSeg")

	return {
		"visible": true,
		"width": zone_width,
		"seg_a": seg[0],
		"seg_b": seg[1],
		"scaled_by_shot": has_aimed_shot,
	}


# ------------------------------------------------------------------------------
# Layer 2: Set-Piece Exclusion Zone (<= 2.5 casas)
# ------------------------------------------------------------------------------
func _build_layer2_exclusion_zone(state: MatchStateScript) -> Dictionary:
	var radius: float = 0.0
	if (
		state.current_set_piece == SimConstantsScript.SetPieceType.THROW_IN
		or state.current_set_piece == SimConstantsScript.SetPieceType.CORNER
	):
		radius = SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS
	elif state.current_set_piece == SimConstantsScript.SetPieceType.KICKOFF:
		radius = SimConstantsScript.KICKOFF_OPPONENT_EXCLUSION_RADIUS

	if radius <= 0.0:
		return {"visible": false, "radius": 0.0}

	var mat: StandardMaterial3D = _make_overlay_mat(Color(0.95, 0.35, 0.25, 0.32), PRIORITY_LAYER_2_EXCLUSION)
	_add_circle_ring(get_layer_node(2), state.set_piece_spot, radius, 32, 0.08, LAYER_2_EXCLUSION_Y, mat, "ExclusionRing")
	return {
		"visible": true,
		"radius": radius,
		"spot": state.set_piece_spot,
	}


# ------------------------------------------------------------------------------
# Layer 3: Interception Zones & Block Shadow (~15% default, sharp on select/cross)
# ------------------------------------------------------------------------------
func _build_layer3_zones(
	state: MatchStateScript,
	orders: TurnOrdersScript,
	selected_player_id: int,
	planned_ball_segments: Array[Dictionary]
) -> Dictionary:
	var highlighted_ids: Array[int] = []
	var subtle_ids: Array[int] = []
	var block_shadow_ids: Array[int] = []

	for p: PlayerStateScript in state.players:
		if p == null:
			continue
		var radius: float = p.get_interception_radius()
		if orders != null and orders.team_id == p.team_id:
			var p1_z: PhaseOrderScript = orders.get_phase1(p.player_id)
			var p2_z: PhaseOrderScript = orders.get_phase2(p.player_id)
			if (p1_z != null and p1_z.skill_id == "bote_limpo") or (p2_z != null and p2_z.skill_id == "bote_limpo"):
				radius += SkillEngineScript.BOTE_LIMPO_RADIUS_BONUS
		var is_sel: bool = (p.player_id == selected_player_id)
		var crossed_by_ball: bool = false
		var crosses_block_shadow: bool = false

		for seg: Dictionary in planned_ball_segments:
			var shooter_team: int = int(seg["team_id"])
			if p.team_id == shooter_team:
				continue
			var a: Vector2 = seg["a"] as Vector2
			var b: Vector2 = seg["b"] as Vector2
			var hit_int: SimGeometryScript.HitResult = SimGeometryScript.segment_circle_intersect(a, b, p.position, radius)
			if hit_int.hit:
				crossed_by_ball = true
			if bool(seg["is_shot"]):
				var hit_blk: SimGeometryScript.HitResult = SimGeometryScript.ball_segment_vs_defender_block_shadow(
					a, b, p.position, a, b - a
				)
				if hit_blk.hit:
					crosses_block_shadow = true

		var highlighted: bool = is_sel or crossed_by_ball
		var alpha: float = ALPHA_ZONE_HIGHLIGHT if highlighted else ALPHA_ZONE_SUBTLE
		var col: Color = Color(0.25, 0.70, 1.0, alpha) if p.team_id == SimConstantsScript.TeamSide.LEFT else Color(1.0, 0.40, 0.30, alpha)
		var mat: StandardMaterial3D = _make_overlay_mat(col, PRIORITY_LAYER_3_ZONES)
		var z_root: Node3D = Node3D.new()
		z_root.name = "IntZoneRoot_%d" % p.player_id
		z_root.position = Vector3(p.position.x, 0.0, p.position.y)
		get_layer_node(3).add_child(z_root)
		_int_zone_roots[p.player_id] = z_root
		_add_circle_ring(z_root, Vector2.ZERO, radius, 24, 0.045, LAYER_3_ZONES_Y, mat, "IntZone_%d" % p.player_id)

		if highlighted:
			highlighted_ids.append(p.player_id)
		else:
			subtle_ids.append(p.player_id)

		if crosses_block_shadow:
			block_shadow_ids.append(p.player_id)
			var blk_mat: StandardMaterial3D = _make_overlay_mat(Color(1.0, 0.65, 0.15, ALPHA_ZONE_HIGHLIGHT), PRIORITY_LAYER_3_ZONES)
			_add_circle_ring(z_root, Vector2.ZERO, SimConstantsScript.BLOCK_SHADOW_WIDTH * 0.5, 16, 0.07, LAYER_3_ZONES_Y + 0.002, blk_mat, "BlkShadow_%d" % p.player_id)

	return {
		"subtle_alpha": ALPHA_ZONE_SUBTLE,
		"highlight_alpha": ALPHA_ZONE_HIGHLIGHT,
		"highlighted_ids": highlighted_ids,
		"subtle_ids": subtle_ids,
		"block_shadow_ids": block_shadow_ids,
	}


# ------------------------------------------------------------------------------
# Layer 4: 2-Phase Arrows (35% Inactive / 100% Selected & Pass Targets)
# ------------------------------------------------------------------------------
func _build_layer4_arrows(
	state: MatchStateScript,
	orders: TurnOrdersScript,
	selected_player_id: int,
	controlled_team_id: int,
	involved_pass_ids: Dictionary
) -> Dictionary:
	var arrow_opacities: Dictionary = {} # player_id -> float
	if orders == null:
		return {"opacities": arrow_opacities}

	var p1_base: Color = Color(0.22, 0.68, 1.0, 1.0) if controlled_team_id == SimConstantsScript.TeamSide.LEFT else Color(0.96, 0.36, 0.28, 1.0)
	var p2_base: Color = Color(1.0, 0.86, 0.20, 1.0)

	for pid: int in orders.get_ordered_player_ids():
		var p: PlayerStateScript = state.get_player(pid)
		if p == null:
			continue
		var is_active: bool = (selected_player_id < 0) or (pid == selected_player_id) or involved_pass_ids.has(pid)
		var alpha: float = ALPHA_ARROW_ACTIVE if is_active else ALPHA_ARROW_INACTIVE
		arrow_opacities[pid] = alpha

		var p1: PhaseOrderScript = orders.get_phase1(pid)
		var p2: PhaseOrderScript = orders.get_phase2(pid)
		var cur_pos: Vector2 = p.position

		if p1 != null:
			var mat1: StandardMaterial3D = _make_overlay_mat(Color(p1_base.r, p1_base.g, p1_base.b, alpha), PRIORITY_LAYER_4_ARROWS)
			var mat1_handle: StandardMaterial3D = _make_overlay_mat(Color(0.86, 0.96, 1.0, alpha), PRIORITY_LAYER_4_TOP)
			for wp_idx: int in range(p1.waypoints.size()):
				var wp: Vector2 = p1.waypoints[wp_idx]
				_add_arrow(get_layer_node(4), cur_pos, wp, 0.08, LAYER_4_ARROWS_P1_Y, mat1, "P1_%d_%d" % [pid, wp_idx])
				_add_handle_disc(get_layer_node(4), wp, 0.24 if is_active else 0.17, LAYER_4_TOP_Y, mat1, "P1Handle_%d_%d" % [pid, wp_idx])
				if is_active:
					_add_circle_ring(get_layer_node(4), wp, 0.27, 18, 0.035, LAYER_4_TOP_Y + 0.001, mat1_handle, "P1HandleRing_%d_%d" % [pid, wp_idx])
				cur_pos = wp
			if p1.has_ball_action():
				var act_col: Color = Color(1.0, 0.35, 0.20, alpha) if p1.action_type == SimConstantsScript.ActionType.SHOOT else Color(0.25, 0.95, 0.55, alpha)
				var mat_act1: StandardMaterial3D = _make_overlay_mat(act_col, PRIORITY_LAYER_4_ARROWS)
				_add_dashed_arrow(get_layer_node(4), cur_pos, p1.action_target, 0.06, LAYER_4_ARROWS_P1_Y + 0.002, mat_act1, "P1Act_%d" % pid)

		if p2 != null:
			var mat2: StandardMaterial3D = _make_overlay_mat(Color(p2_base.r, p2_base.g, p2_base.b, alpha), PRIORITY_LAYER_4_ARROWS)
			var mat2_handle: StandardMaterial3D = _make_overlay_mat(Color(1.0, 0.96, 0.72, alpha), PRIORITY_LAYER_4_TOP)
			for wp2_idx: int in range(p2.waypoints.size()):
				var wp2: Vector2 = p2.waypoints[wp2_idx]
				_add_dashed_arrow(get_layer_node(4), cur_pos, wp2, 0.07, LAYER_4_ARROWS_P2_Y, mat2, "P2_%d_%d" % [pid, wp2_idx])
				_add_handle_disc(get_layer_node(4), wp2, 0.22 if is_active else 0.16, LAYER_4_TOP_Y + 0.002, mat2, "P2Handle_%d_%d" % [pid, wp2_idx])
				if is_active:
					_add_circle_ring(get_layer_node(4), wp2, 0.25, 18, 0.035, LAYER_4_TOP_Y + 0.003, mat2_handle, "P2HandleRing_%d_%d" % [pid, wp2_idx])
				cur_pos = wp2
			if p2.has_ball_action():
				var act_col2: Color = Color(p2_base.r, p2_base.g, p2_base.b, alpha)
				var mat_act2: StandardMaterial3D = _make_overlay_mat(act_col2, PRIORITY_LAYER_4_ARROWS)
				_add_dashed_arrow(get_layer_node(4), cur_pos, p2.action_target, 0.06, LAYER_4_ARROWS_P2_Y + 0.002, mat_act2, "P2Act_%d" % pid)

	return {"opacities": arrow_opacities}


func _build_layer4_teammate_draft_arrows(
	state: MatchStateScript,
	teammate_orders: TurnOrdersScript,
	local_orders: TurnOrdersScript,
	controlled_team_id: int
) -> Dictionary:
	var out: Dictionary = {}
	if state == null or teammate_orders == null:
		return out
	var p1_base: Color = Color(0.55, 0.90, 1.0, 1.0) if controlled_team_id == SimConstantsScript.TeamSide.LEFT else Color(1.0, 0.62, 0.56, 1.0)
	var p2_base: Color = Color(0.95, 0.88, 0.45, 1.0)
	var mat1: StandardMaterial3D = _make_overlay_mat(Color(p1_base.r, p1_base.g, p1_base.b, ALPHA_TEAMMATE_DRAFT), PRIORITY_LAYER_4_ARROWS)
	var mat2: StandardMaterial3D = _make_overlay_mat(Color(p2_base.r, p2_base.g, p2_base.b, ALPHA_TEAMMATE_DRAFT), PRIORITY_LAYER_4_ARROWS)

	for pid: int in teammate_orders.get_ordered_player_ids():
		if local_orders != null and (local_orders.get_phase1(pid) != null or local_orders.get_phase2(pid) != null):
			continue
		var p: PlayerStateScript = state.get_player(pid)
		if p == null or p.team_id != controlled_team_id:
			continue
		out[pid] = ALPHA_TEAMMATE_DRAFT
		var cur_pos: Vector2 = p.position
		var p1: PhaseOrderScript = teammate_orders.get_phase1(pid)
		var p2: PhaseOrderScript = teammate_orders.get_phase2(pid)
		if p1 != null:
			for wp_idx: int in range(p1.waypoints.size()):
				var wp: Vector2 = p1.waypoints[wp_idx]
				_add_dashed_arrow(get_layer_node(4), cur_pos, wp, 0.065, LAYER_4_ARROWS_P1_Y, mat1, "MateP1_%d_%d" % [pid, wp_idx])
				cur_pos = wp
			if p1.has_ball_action():
				var act_col: Color = Color(1.0, 0.45, 0.35, ALPHA_TEAMMATE_DRAFT) if p1.action_type == SimConstantsScript.ActionType.SHOOT else Color(0.35, 0.95, 0.65, ALPHA_TEAMMATE_DRAFT)
				var mat_a1: StandardMaterial3D = _make_overlay_mat(act_col, PRIORITY_LAYER_4_ARROWS)
				_add_dashed_arrow(get_layer_node(4), cur_pos, p1.action_target, 0.055, LAYER_4_ARROWS_P1_Y + 0.002, mat_a1, "MateP1Act_%d" % pid)
		if p2 != null:
			for wp2_idx: int in range(p2.waypoints.size()):
				var wp2: Vector2 = p2.waypoints[wp2_idx]
				_add_dashed_arrow(get_layer_node(4), cur_pos, wp2, 0.06, LAYER_4_ARROWS_P2_Y, mat2, "MateP2_%d_%d" % [pid, wp2_idx])
				cur_pos = wp2
			if p2.has_ball_action():
				_add_dashed_arrow(get_layer_node(4), cur_pos, p2.action_target, 0.055, LAYER_4_ARROWS_P2_Y + 0.002, mat2, "MateP2Act_%d" % pid)
	return out


# ------------------------------------------------------------------------------
# Layer 4 Metrics: 1v1 DEF vs DRI, Dispersion Circle, FIN% + GK, Slide Vector, Offside
# ------------------------------------------------------------------------------
func _compute_and_draw_duels(
	state: MatchStateScript,
	sel_p: PlayerStateScript,
	sel_p1: PhaseOrderScript,
	sel_p2: PhaseOrderScript
) -> Dictionary:
	if sel_p == null:
		return {"active": false}

	var path_segs: Array[PackedVector2Array] = []
	var cursor: Vector2 = sel_p.position
	for po: PhaseOrderScript in [sel_p1, sel_p2]:
		if po == null:
			continue
		for wp: Vector2 in po.waypoints:
			if cursor.distance_squared_to(wp) > 1e-8:
				path_segs.append(PackedVector2Array([cursor, wp]))
				cursor = wp

	if path_segs.is_empty():
		return {"active": false}

	var engaging: Array[Dictionary] = []
	for opp: PlayerStateScript in state.players:
		if opp == null or opp.team_id == sel_p.team_id:
			continue
		var int_r: float = opp.get_interception_radius()
		for seg: PackedVector2Array in path_segs:
			var hit: SimGeometryScript.HitResult = SimGeometryScript.segment_circle_intersect(seg[0], seg[1], opp.position, int_r)
			if hit.hit:
				var move_dir: Vector2 = (seg[1] - seg[0]).normalized()
				if not SimGeometryScript.is_in_rear_blind_cone(sel_p.position, move_dir, opp.position):
					engaging.append({
						"id": opp.player_id,
						"def": opp.get_effective_def(),
						"pos": opp.position,
					})
				break

	if engaging.is_empty():
		return {"active": false}

	engaging.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["def"]) > int(b["def"])
	)
	var primary_def: int = int(engaging[0]["def"])
	var total_def: int = primary_def
	if engaging.size() >= 2:
		total_def = AttributeFormulasScript.double_team_def(primary_def, int(engaging[1]["def"]))

	var dri_val: int = sel_p.get_effective_dri()
	var dribbler_wins: bool = AttributeFormulasScript.dribbler_wins_duel(dri_val, total_def)
	var ind_col: Color = Color(0.20, 0.95, 0.45, 0.90) if dribbler_wins else Color(0.98, 0.25, 0.25, 0.90)
	var mat: StandardMaterial3D = _make_overlay_mat(ind_col, PRIORITY_LAYER_4_TOP)
	_add_circle_ring(get_layer_node(4), (engaging[0]["pos"] as Vector2), 0.52, 20, 0.08, LAYER_4_TOP_Y, mat, "DuelIndicator")

	return {
		"active": true,
		"dribbler_dri": dri_val,
		"defender_def": total_def,
		"double_teamed": engaging.size() >= 2,
		"dribbler_wins": dribbler_wins,
	}


func _compute_and_draw_dispersion(
	sel_p: PlayerStateScript,
	sel_p1: PhaseOrderScript,
	sel_p2: PhaseOrderScript
) -> Dictionary:
	if sel_p == null:
		return {"active": false}
	var pass_origin: Vector2 = sel_p.position
	var pass_order: PhaseOrderScript = null

	if sel_p1 != null and (sel_p1.action_type == SimConstantsScript.ActionType.PASS_LOW or sel_p1.action_type == SimConstantsScript.ActionType.PASS_HIGH):
		pass_origin = sel_p1.get_end_position(sel_p.position)
		pass_order = sel_p1
	elif sel_p2 != null and (sel_p2.action_type == SimConstantsScript.ActionType.PASS_LOW or sel_p2.action_type == SimConstantsScript.ActionType.PASS_HIGH):
		var end1: Vector2 = sel_p1.get_end_position(sel_p.position) if sel_p1 != null else sel_p.position
		pass_origin = sel_p2.get_end_position(end1)
		pass_order = sel_p2

	if pass_order == null:
		return {"active": false}

	var is_high: bool = (pass_order.action_type == SimConstantsScript.ActionType.PASS_HIGH)
	var dist: float = pass_origin.distance_to(pass_order.action_target)
	var acc: float = AttributeFormulasScript.pass_exact_accuracy(sel_p.pas, dist, is_high)
	var disp_r: int = AttributeFormulasScript.pass_dispersion_radius(sel_p.pas, dist, is_high)
	var skill_id: String = pass_order.skill_id
	var eps: float = SimConstantsScript.EPSILON

	if (skill_id == "lancamento_cirurgico" or skill_id == "lancamento_teleguiado") and disp_r > 0:
		acc = clampf(acc + 0.15, 0.0, 1.0)
		if dist > 10.0 + eps:
			acc = minf(0.50, acc)
		if disp_r >= 2:
			disp_r = maxi(1, disp_r - 1)

	var is_curved: bool = (skill_id == "passe_de_trivela")
	var sagitta: float = 0.0
	var crosses_sideline: bool = false
	if is_curved:
		var curve_side: int = int(pass_order.skill_params.get("curve_side", 1))
		var traj: SkillHooksScript.TrajectorySpec = SkillEngineScript.build_passe_de_trivela_trajectory(
			pass_origin, pass_order.action_target, curve_side
		)
		sagitta = traj.sagitta
		var mat_triv: StandardMaterial3D = _make_overlay_mat(Color(0.35, 0.90, 1.0, 0.90), PRIORITY_LAYER_4_TOP)
		var prev_pt: Vector2 = traj.evaluate_bezier(0.0)
		for step: int in range(1, 13):
			var cur_pt: Vector2 = traj.evaluate_bezier(float(step) / 12.0)
			if cur_pt.y < SimConstantsScript.FIELD_MIN_Y - eps or cur_pt.y > SimConstantsScript.FIELD_MAX_Y + eps:
				crosses_sideline = true
			_add_line_segment(get_layer_node(4), prev_pt, cur_pt, 0.055, LAYER_4_TOP_Y, mat_triv, "TrivelaSeg_%d" % step)
			prev_pt = cur_pt

	if disp_r > 0:
		var mat: StandardMaterial3D = _make_overlay_mat(Color(1.0, 0.80, 0.20, 0.78), PRIORITY_LAYER_4_TOP)
		_add_circle_ring(get_layer_node(4), pass_order.action_target, float(disp_r), 28, 0.06, LAYER_4_TOP_Y, mat, "DispersionCircle")
	else:
		var mat_ok: StandardMaterial3D = _make_overlay_mat(Color(0.20, 0.95, 0.55, 0.85), PRIORITY_LAYER_4_TOP)
		_add_circle_ring(get_layer_node(4), pass_order.action_target, 0.35, 20, 0.06, LAYER_4_TOP_Y, mat_ok, "ExactPassCircle")

	return {
		"active": true,
		"skill_id": skill_id,
		"is_curved": is_curved,
		"sagitta": sagitta,
		"crosses_sideline": crosses_sideline,
		"distance": dist,
		"is_high_pass": is_high,
		"exact_accuracy": acc,
		"dispersion_radius": disp_r,
		"target": pass_order.action_target,
	}


func _compute_and_draw_shot_projection(
	state: MatchStateScript,
	controlled_team_id: int,
	sel_p: PlayerStateScript,
	sel_p1: PhaseOrderScript,
	sel_p2: PhaseOrderScript
) -> Dictionary:
	if sel_p == null:
		return {"active": false}
	var shot_origin: Vector2 = sel_p.position
	var shot_order: PhaseOrderScript = null

	if sel_p1 != null and sel_p1.action_type == SimConstantsScript.ActionType.SHOOT:
		shot_origin = sel_p1.get_end_position(sel_p.position)
		shot_order = sel_p1
	elif sel_p2 != null and sel_p2.action_type == SimConstantsScript.ActionType.SHOOT:
		var end1: Vector2 = sel_p1.get_end_position(sel_p.position) if sel_p1 != null else sel_p.position
		shot_origin = sel_p2.get_end_position(end1)
		shot_order = sel_p2

	if shot_order == null:
		return {"active": false}

	var dist: float = shot_origin.distance_to(shot_order.action_target)
	var skill_id: String = shot_order.skill_id
	var curve_side: int = int(shot_order.skill_params.get("curve_side", 1))
	var prob: Dictionary = MatchRulesScript.estimate_shot_goal_probability(
		state,
		sel_p,
		shot_origin,
		shot_order.action_target,
		skill_id,
		curve_side
	)
	var acc: float = float(prob.get("shot_accuracy", 0.0))
	var fin_eff: int = int(prob.get("fin_effective", 0))
	var goal_chance: float = float(prob.get("goal_chance", 0.0))
	var goal_chance_pct: int = int(prob.get("goal_chance_pct", 0))
	var block_pass_prob: float = float(prob.get("block_pass_prob", 1.0))
	var gk_beat_prob: float = float(prob.get("gk_beat_prob", 1.0))
	var gk_will_reach: bool = bool(prob.get("gk_will_reach", false))
	var gk_dive_target: Vector2 = prob.get("gk_dive_target", shot_order.action_target) as Vector2
	var gk_dive_end_pos: Vector2 = prob.get("gk_dive_end_pos", shot_order.action_target) as Vector2

	var opp_team: int = 1 - controlled_team_id
	var opp_gk: PlayerStateScript = state.get_goalkeeper(opp_team)
	var fir_val: int = int(prob.get("gk_fir", opp_gk.fir if opp_gk != null else 0))
	var outcome: int = int(prob.get("gk_outcome", AttributeFormulasScript.resolve_gk_vs_fin(fin_eff, fir_val)))
	var outcome_label: String = _gk_outcome_to_label(outcome)
	var reb_dist: float = AttributeFormulasScript.gk_rebound_distance(fin_eff, fir_val) if outcome == SimConstantsScript.GkSaveOutcome.REBOUND else 0.0

	var is_curved: bool = (skill_id == "chute_colocado")
	var sagitta: float = 0.0
	var intersects_gk: bool = false
	var gk_w: float = 0.0
	var own_pa: Rect2 = SimConstantsScript.PENALTY_AREA_LEFT if opp_team == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.PENALTY_AREA_RIGHT
	var own_ga: Rect2 = SimConstantsScript.GOAL_AREA_LEFT if opp_team == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.GOAL_AREA_RIGHT

	if is_curved:
		var traj: SkillHooksScript.TrajectorySpec = SkillEngineScript.build_chute_colocado_trajectory(
			shot_origin, shot_order.action_target, curve_side
		)
		sagitta = traj.sagitta
		var mat_curve: StandardMaterial3D = _make_overlay_mat(Color(0.25, 0.85, 1.0, 0.90), PRIORITY_LAYER_4_TOP)
		var prev_pt: Vector2 = traj.evaluate_bezier(0.0)
		var chord_dir: Vector2 = shot_order.action_target - shot_origin
		if opp_gk != null:
			gk_w = AttributeFormulasScript.gk_effective_zone_width(opp_gk.alc, dist, false)
		for step: int in range(1, 13):
			var cur_pt: Vector2 = traj.evaluate_bezier(float(step) / 12.0)
			_add_line_segment(get_layer_node(4), prev_pt, cur_pt, 0.055, LAYER_4_TOP_Y, mat_curve, "CurvedShotSeg_%d" % step)
			if opp_gk != null and not intersects_gk:
				var seg_hit: SimGeometryScript.HitResult = SimGeometryScript.segment_gk_zone_intersect(
					prev_pt, cur_pt, opp_gk.position, chord_dir, gk_w, own_pa
				)
				if seg_hit.hit:
					intersects_gk = true
			prev_pt = cur_pt
	elif opp_gk != null:
		var check_rect: Rect2 = own_ga if skill_id == "cavadinha" else own_pa
		var gk_inside: bool = true if skill_id != "cavadinha" else _point_in_rect(opp_gk.position, own_ga)
		if gk_inside:
			gk_w = AttributeFormulasScript.gk_effective_zone_width(opp_gk.alc, dist, false)
			var gk_hit: SimGeometryScript.HitResult = SimGeometryScript.segment_gk_zone_intersect(
				shot_origin,
				shot_order.action_target,
				opp_gk.position,
				shot_order.action_target - shot_origin,
				gk_w,
				check_rect
			)
			intersects_gk = gk_hit.hit

	var marker_col: Color = _goal_chance_color(goal_chance)
	var mat: StandardMaterial3D = _make_overlay_mat(marker_col, PRIORITY_LAYER_4_TOP)
	_add_circle_ring(get_layer_node(4), shot_order.action_target, 0.32, 20, 0.08, LAYER_4_TOP_Y, mat, "ShotFinMarker")
	_add_goal_chance_badge_3d(get_layer_node(4), shot_order.action_target, goal_chance_pct, marker_col, "ShotGoalChanceLabel")
	if opp_gk != null and opp_gk.position.distance_to(gk_dive_end_pos) > 0.10:
		var mat_dive: StandardMaterial3D = _make_overlay_mat(Color(0.35, 0.85, 1.0, 0.65), PRIORITY_LAYER_4_TOP)
		_add_dashed_arrow(get_layer_node(4), opp_gk.position, gk_dive_end_pos, 0.055, LAYER_4_TOP_Y, mat_dive, "ShotGkDivePreview")

	return {
		"active": true,
		"skill_id": skill_id,
		"is_curved": is_curved,
		"sagitta": sagitta,
		"distance": dist,
		"goal_chance": goal_chance,
		"goal_chance_pct": goal_chance_pct,
		"block_pass_prob": block_pass_prob,
		"gk_beat_prob": gk_beat_prob,
		"gk_will_reach": gk_will_reach,
		"gk_dive_target": gk_dive_target,
		"gk_dive_end_pos": gk_dive_end_pos,
		"fin_accuracy": acc,
		"fin_effective": fin_eff,
		"gk_fir": fir_val,
		"gk_outcome": outcome,
		"gk_outcome_label": outcome_label,
		"rebound_distance": reb_dist,
		"intersects_gk_zone": intersects_gk,
	}


static func _goal_chance_color(goal_chance: float) -> Color:
	if goal_chance >= 0.60:
		return Color(0.25, 0.95, 0.45, 0.95)
	if goal_chance >= 0.30:
		return Color(1.0, 0.78, 0.15, 0.95)
	return Color(0.95, 0.30, 0.30, 0.95)


func _add_goal_chance_badge_3d(
	parent: Node3D,
	sim_pos: Vector2,
	goal_pct: int,
	accent_col: Color,
	node_name: String
) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.name = node_name
	lbl.text = "GOL %d%%" % goal_pct
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.double_sided = true
	lbl.no_depth_test = true
	lbl.render_priority = 12
	lbl.font_size = 40
	lbl.outline_size = 10
	lbl.pixel_size = 0.0075
	lbl.modulate = accent_col
	lbl.outline_modulate = Color(0.03, 0.05, 0.08, 0.96)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lbl.position = Vector3(sim_pos.x, 1.05, sim_pos.y)
	parent.add_child(lbl)
	return lbl


func _compute_and_draw_slide_deflection(
	sel_p: PlayerStateScript,
	sel_p1: PhaseOrderScript,
	sel_p2: PhaseOrderScript
) -> Dictionary:
	if sel_p == null:
		return {"active": false}

	var slide_start: Vector2 = sel_p.position
	var slide_end: Vector2 = Vector2.ZERO
	var has_slide: bool = false

	if sel_p1 != null and sel_p1.is_slide_tackle() and sel_p1.has_movement():
		slide_end = sel_p1.waypoints[0]
		has_slide = true
	elif sel_p2 != null and sel_p2.is_slide_tackle() and sel_p2.has_movement():
		slide_start = sel_p1.get_end_position(sel_p.position) if sel_p1 != null else sel_p.position
		slide_end = sel_p2.waypoints[0]
		has_slide = true

	if not has_slide:
		return {"active": false}

	var dir: Vector2 = (slide_end - slide_start).normalized()
	if dir.length_squared() <= 1e-9:
		return {"active": false}
	var defl_end: Vector2 = slide_end + dir * SimConstantsScript.SLIDE_TACKLE_DEFLECTION_DIST
	var mat: StandardMaterial3D = _make_overlay_mat(Color(1.0, 0.50, 0.10, 0.95), PRIORITY_LAYER_4_TOP)
	_add_arrow(get_layer_node(4), slide_end, defl_end, 0.08, LAYER_4_TOP_Y, mat, "SlideDeflectionVec")

	return {
		"active": true,
		"origin": slide_end,
		"end": defl_end,
		"length": SimConstantsScript.SLIDE_TACKLE_DEFLECTION_DIST,
	}


func _compute_and_draw_offside(
	state: MatchStateScript,
	selected_player_id: int,
	involved_pass_ids: Dictionary
) -> Dictionary:
	var line_left: float = MatchRulesScript.compute_offside_line(state, SimConstantsScript.TeamSide.LEFT)
	var line_right: float = MatchRulesScript.compute_offside_line(state, SimConstantsScript.TeamSide.RIGHT)
	var eps: float = SimConstantsScript.EPSILON

	var flagged_all_ids: Array[int] = []
	var flagged_visible_ids: Array[int] = []

	for p: PlayerStateScript in state.players:
		if p == null or p.has_ball:
			continue
		var is_off: bool = false
		if p.team_id == SimConstantsScript.TeamSide.LEFT:
			is_off = p.position.x > line_left + eps
		else:
			is_off = p.position.x < line_right - eps
		if is_off:
			flagged_all_ids.append(p.player_id)
			var show_flag: bool = _space_peek_active or (p.player_id == selected_player_id) or involved_pass_ids.has(p.player_id)
			if show_flag:
				flagged_visible_ids.append(p.player_id)
				_add_offside_flag(get_layer_node(4), p.position, p.player_id)

	if _space_peek_active:
		var mat_off: StandardMaterial3D = _make_overlay_mat(Color(1.0, 0.25, 0.25, 0.80), PRIORITY_LAYER_4_TOP)
		_add_dashed_arrow(
			get_layer_node(4),
			Vector2(line_left, SimConstantsScript.FIELD_MIN_Y),
			Vector2(line_left, SimConstantsScript.FIELD_MAX_Y),
			0.07,
			LAYER_4_TOP_Y,
			mat_off,
			"OffsideLineLeft"
		)
		var mat_off_r: StandardMaterial3D = _make_overlay_mat(Color(0.30, 0.70, 1.0, 0.80), PRIORITY_LAYER_4_TOP)
		_add_dashed_arrow(
			get_layer_node(4),
			Vector2(line_right, SimConstantsScript.FIELD_MIN_Y),
			Vector2(line_right, SimConstantsScript.FIELD_MAX_Y),
			0.07,
			LAYER_4_TOP_Y,
			mat_off_r,
			"OffsideLineRight"
		)

	return {
		"line_left_x": line_left,
		"line_right_x": line_right,
		"line_drawn": _space_peek_active,
		"flagged_all_ids": flagged_all_ids,
		"flagged_visible_ids": flagged_visible_ids,
	}


func _collect_cooldown_details(state: MatchStateScript) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for p: PlayerStateScript in state.players:
		if p == null:
			continue
		var slide_cd: int = maxi(0, p.slide_tackle_available_turn - state.turn_number)
		var sk_cds: Dictionary = {}
		for sk: String in p.equipped_skills:
			var ready_t: int = int(p.skill_available_turn.get(sk, 0))
			sk_cds[sk] = maxi(0, ready_t - state.turn_number)
		list.append({
			"player_id": p.player_id,
			"team_id": p.team_id,
			"player_name": p.player_name,
			"slide_tackle_remaining_turns": slide_cd,
			"skill_remaining_turns": sk_cds,
		})
	return list


# ------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------
func _collect_planned_ball_segments(
	sel_p: PlayerStateScript,
	sel_p1: PhaseOrderScript,
	sel_p2: PhaseOrderScript
) -> Array[Dictionary]:
	var segs: Array[Dictionary] = []
	if sel_p == null:
		return segs
	var end1: Vector2 = sel_p.position
	if sel_p1 != null:
		end1 = sel_p1.get_end_position(sel_p.position)
		if sel_p1.has_ball_action():
			segs.append({
				"a": end1,
				"b": sel_p1.action_target,
				"team_id": sel_p.team_id,
				"is_shot": sel_p1.action_type == SimConstantsScript.ActionType.SHOOT,
			})
	if sel_p2 != null:
		var end2: Vector2 = sel_p2.get_end_position(end1)
		if sel_p2.has_ball_action():
			segs.append({
				"a": end2,
				"b": sel_p2.action_target,
				"team_id": sel_p.team_id,
				"is_shot": sel_p2.action_type == SimConstantsScript.ActionType.SHOOT,
			})
	return segs


func _compute_involved_pass_ids(orders: TurnOrdersScript, selected_player_id: int) -> Dictionary:
	var involved: Dictionary = {}
	if orders == null or selected_player_id < 0:
		return involved

	for po: PhaseOrderScript in [orders.get_phase1(selected_player_id), orders.get_phase2(selected_player_id)]:
		if po != null and (po.action_type == SimConstantsScript.ActionType.PASS_LOW or po.action_type == SimConstantsScript.ActionType.PASS_HIGH):
			if po.target_player_id >= 0:
				involved[po.target_player_id] = true

	for pid: int in orders.get_ordered_player_ids():
		for po_other: PhaseOrderScript in [orders.get_phase1(pid), orders.get_phase2(pid)]:
			if po_other != null and (po_other.action_type == SimConstantsScript.ActionType.PASS_LOW or po_other.action_type == SimConstantsScript.ActionType.PASS_HIGH):
				if po_other.target_player_id == selected_player_id:
					involved[pid] = true

	return involved


static func _gk_outcome_to_label(outcome: int) -> String:
	if outcome == SimConstantsScript.GkSaveOutcome.PIERCE_GOAL:
		return "Fura-Luva"
	if outcome == SimConstantsScript.GkSaveOutcome.REBOUND:
		return "Rebote"
	return "Encaixe"


static func _point_in_rect(pos: Vector2, rect: Rect2) -> bool:
	var eps: float = SimConstantsScript.EPSILON
	return (
		pos.x >= rect.position.x - eps
		and pos.x <= rect.end.x + eps
		and pos.y >= rect.position.y - eps
		and pos.y <= rect.end.y + eps
	)


func _add_handle_disc(
	parent: Node3D,
	pos: Vector2,
	radius: float,
	y_h: float,
	mat: Material,
	h_name: String
) -> void:
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.012
	disc.radial_segments = 18
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = h_name
	mi.mesh = disc
	mi.material_override = mat
	mi.position = Vector3(pos.x, y_h, pos.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _get_effective_mov_budget(
	state: MatchStateScript,
	orders: TurnOrdersScript,
	p: PlayerStateScript
) -> float:
	if p == null:
		return 0.0
	var base: float = p.get_mov_budget()
	if state == null:
		return base
	var p1: PhaseOrderScript = orders.get_phase1(p.player_id) if orders != null else null
	var p2: PhaseOrderScript = orders.get_phase2(p.player_id) if orders != null else null
	var mods: SkillHooksScript.TurnStatModifiers = SkillEngineScript.new().get_turn_modifiers(state, p, p1, p2)
	return base + (mods.mov_bonus if mods != null else 0.0)


func _append_flat_quad_to_st(st: SurfaceTool, cx: float, cz: float, half_x: float, half_z: float, y_h: float) -> void:
	var v0: Vector3 = Vector3(cx - half_x, y_h, cz - half_z)
	var v1: Vector3 = Vector3(cx + half_x, y_h, cz - half_z)
	var v2: Vector3 = Vector3(cx + half_x, y_h, cz + half_z)
	var v3: Vector3 = Vector3(cx - half_x, y_h, cz + half_z)
	st.set_normal(Vector3.UP)
	st.add_vertex(v0)
	st.set_normal(Vector3.UP)
	st.add_vertex(v1)
	st.set_normal(Vector3.UP)
	st.add_vertex(v2)
	st.set_normal(Vector3.UP)
	st.add_vertex(v0)
	st.set_normal(Vector3.UP)
	st.add_vertex(v2)
	st.set_normal(Vector3.UP)
	st.add_vertex(v3)


func _add_reachable_tiles_grid(
	parent: Node3D,
	origin: Vector2,
	max_dist: float,
	fill_col: Color,
	border_col: Color,
	y_h: float,
	priority: int,
	node_name: String,
	exclude_origin: bool = false
) -> int:
	if parent == null or max_dist < 0.5:
		return 0
	var eps: float = SimConstantsScript.EPSILON
	var min_cx: int = maxi(SimConstantsScript.GRID_MIN_X, int(floor(origin.x - max_dist)))
	var max_cx: int = mini(SimConstantsScript.GRID_MAX_X, int(ceil(origin.x + max_dist)))
	var min_cy: int = maxi(SimConstantsScript.GRID_MIN_Y, int(floor(origin.y - max_dist)))
	var max_cy: int = mini(SimConstantsScript.GRID_MAX_Y, int(ceil(origin.y + max_dist)))

	var st_fill: SurfaceTool = SurfaceTool.new()
	st_fill.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_border: SurfaceTool = SurfaceTool.new()
	st_border.begin(Mesh.PRIMITIVE_TRIANGLES)

	var tile_count: int = 0
	var fill_half: float = 0.43
	var outer_half: float = 0.45
	var thickness: float = 0.045
	var inner_half: float = outer_half - thickness
	var bar_half_t: float = thickness * 0.5
	var mid_half: float = outer_half - bar_half_t

	for cx: int in range(min_cx, max_cx + 1):
		for cy: int in range(min_cy, max_cy + 1):
			var cell: Vector2 = Vector2(float(cx), float(cy))
			if exclude_origin and absf(cell.x - origin.x) < 0.01 and absf(cell.y - origin.y) < 0.01:
				continue
			if origin.distance_to(cell) > max_dist + eps:
				continue
			tile_count += 1
			_append_flat_quad_to_st(st_fill, cell.x, cell.y, fill_half, fill_half, y_h)
			_append_flat_quad_to_st(st_border, cell.x, cell.y - mid_half, outer_half, bar_half_t, y_h + 0.001)
			_append_flat_quad_to_st(st_border, cell.x, cell.y + mid_half, outer_half, bar_half_t, y_h + 0.001)
			_append_flat_quad_to_st(st_border, cell.x - mid_half, cell.y, bar_half_t, inner_half, y_h + 0.001)
			_append_flat_quad_to_st(st_border, cell.x + mid_half, cell.y, bar_half_t, inner_half, y_h + 0.001)

	if tile_count == 0:
		return 0

	var fill_mi: MeshInstance3D = MeshInstance3D.new()
	fill_mi.name = "%s_Fill" % node_name
	fill_mi.mesh = st_fill.commit()
	fill_mi.material_override = _make_overlay_mat(fill_col, priority)
	fill_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(fill_mi)

	var border_mi: MeshInstance3D = MeshInstance3D.new()
	border_mi.name = "%s_Border" % node_name
	border_mi.mesh = st_border.commit()
	border_mi.material_override = _make_overlay_mat(border_col, priority)
	border_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(border_mi)

	return tile_count


func _add_single_tile_highlight(
	parent: Node3D,
	cell_pos: Vector2,
	fill_col: Color,
	y_h: float,
	priority: int,
	node_name: String
) -> void:
	if parent == null:
		return
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.90, 0.004, 0.90)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = box
	mi.material_override = _make_overlay_mat(fill_col, priority)
	mi.position = Vector3(cell_pos.x, y_h, cell_pos.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _make_overlay_mat(col: Color, priority: int) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = priority
	return mat


func _add_line_segment(
	parent: Node3D,
	a: Vector2,
	b: Vector2,
	width: float,
	y_h: float,
	mat: Material,
	seg_name: String
) -> void:
	var diff: Vector2 = b - a
	var length: float = diff.length()
	if length <= 1e-4:
		return
	var mid: Vector2 = (a + b) * 0.5
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(length, 0.004, width)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = seg_name
	mi.mesh = box
	mi.material_override = mat
	mi.position = Vector3(mid.x, y_h, mid.y)
	mi.rotation.y = -diff.angle()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _add_arrow(
	parent: Node3D,
	a: Vector2,
	b: Vector2,
	width: float,
	y_h: float,
	mat: Material,
	arr_name: String
) -> void:
	var diff: Vector2 = b - a
	var length: float = diff.length()
	if length <= 1e-4:
		return
	_add_line_segment(parent, a, b, width, y_h, mat, "%s_Shaft" % arr_name)

	var head: CylinderMesh = CylinderMesh.new()
	head.top_radius = 0.0
	head.bottom_radius = width * 1.9
	head.height = 0.24
	var head_mi: MeshInstance3D = MeshInstance3D.new()
	head_mi.name = "%s_Head" % arr_name
	head_mi.mesh = head
	head_mi.material_override = mat
	head_mi.position = Vector3(b.x, y_h + 0.005, b.y)
	head_mi.rotation = Vector3(0.0, -diff.angle(), -PI * 0.5)
	head_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(head_mi)


func _add_dashed_arrow(
	parent: Node3D,
	a: Vector2,
	b: Vector2,
	width: float,
	y_h: float,
	mat: Material,
	arr_name: String
) -> void:
	var diff: Vector2 = b - a
	var length: float = diff.length()
	if length <= 1e-4:
		return
	var dir: Vector2 = diff / length
	var dash_len: float = 0.30
	var gap_len: float = 0.20
	var cursor: float = 0.0
	var idx: int = 0
	while cursor < length:
		var seg_end: float = minf(length, cursor + dash_len)
		_add_line_segment(
			parent,
			a + dir * cursor,
			a + dir * seg_end,
			width,
			y_h,
			mat,
			"%s_D%d" % [arr_name, idx]
		)
		cursor += dash_len + gap_len
		idx += 1


func _add_circle_ring(
	parent: Node3D,
	center: Vector2,
	radius: float,
	segments: int,
	thickness: float,
	y_h: float,
	mat: Material,
	ring_name: String
) -> void:
	for i: int in range(segments):
		var a0: float = (float(i) / float(segments)) * TAU
		var a1: float = (float(i + 1) / float(segments)) * TAU
		var p0: Vector2 = center + Vector2(cos(a0), sin(a0)) * radius
		var p1: Vector2 = center + Vector2(cos(a1), sin(a1)) * radius
		_add_line_segment(parent, p0, p1, thickness, y_h, mat, "%s_%d" % [ring_name, i])


func _add_offside_flag(parent: Node3D, pos: Vector2, pid: int) -> void:
	var f_root: Node3D = Node3D.new()
	f_root.name = "OffsideFlagRoot_%d" % pid
	f_root.position = Vector3(pos.x, 0.0, pos.y)
	parent.add_child(f_root)
	_offside_flag_roots[pid] = f_root
	var mat_flag: StandardMaterial3D = _make_overlay_mat(Color(1.0, 0.20, 0.20, 0.95), PRIORITY_LAYER_4_TOP)
	var pole: BoxMesh = BoxMesh.new()
	pole.size = Vector3(0.04, 0.45, 0.04)
	var pole_mi: MeshInstance3D = MeshInstance3D.new()
	pole_mi.name = "OffsideFlag_%d" % pid
	pole_mi.mesh = pole
	pole_mi.material_override = mat_flag
	pole_mi.position = Vector3(0.35, LAYER_4_TOP_Y + 0.22, -0.35)
	pole_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f_root.add_child(pole_mi)


func _build_wave3_reactive_overlays(
	state: MatchStateScript,
	orders: TurnOrdersScript,
	controlled_team_id: int,
	selected_player_id: int
) -> Dictionary:
	var strips: Array[Dictionary] = []
	var links: Array[Dictionary] = []
	var shields: Array[Dictionary] = []
	if state == null or orders == null:
		return {"antecipacao_strips": strips, "marcacao_links": links, "pivo_shields": shields}

	var layer3: Node3D = _layers.get(3, null) as Node3D
	var layer4: Node3D = _layers.get(4, null) as Node3D
	if layer3 == null or layer4 == null:
		return {"antecipacao_strips": strips, "marcacao_links": links, "pivo_shields": shields}

	for p: PlayerStateScript in state.get_team_players(controlled_team_id):
		var is_sel: bool = (p.player_id == selected_player_id)
		var alpha: float = ALPHA_ARROW_ACTIVE if is_sel else ALPHA_ARROW_INACTIVE
		var p1: PhaseOrderScript = orders.get_phase1(p.player_id)
		var p2: PhaseOrderScript = orders.get_phase2(p.player_id)
		var phase_orders: Array[PhaseOrderScript] = []
		if p1 != null:
			phase_orders.append(p1)
		if p2 != null:
			phase_orders.append(p2)

		for ord: PhaseOrderScript in phase_orders:
			if ord.skill_id == "antecipacao":
				var seg: Dictionary = SkillEngineScript.get_antecipacao_segment(p, ord)
				if bool(seg["ok"]):
					var s0: Vector2 = seg["start"]
					var s1: Vector2 = seg["end"]
					var sdir: Vector2 = seg["dir"]
					var half_w: float = SkillEngineScript.ANTECIPACAO_WIDTH * 0.5
					var perp: Vector2 = Vector2(-sdir.y, sdir.x) * half_w
					var mat_fill: StandardMaterial3D = _make_overlay_mat(Color(0.20, 0.90, 0.95, alpha * 0.30), PRIORITY_LAYER_3_ZONES)
					var mat_edge: StandardMaterial3D = _make_overlay_mat(Color(0.25, 0.95, 1.0, alpha * 0.90), PRIORITY_LAYER_4_TOP)
					_add_line_segment(layer3, s0, s1, SkillEngineScript.ANTECIPACAO_WIDTH, LAYER_3_ZONES_Y + 0.004, mat_fill, "AntStrip_%d_%d" % [p.player_id, ord.phase_index])
					_add_line_segment(layer4, s0 + perp, s1 + perp, 0.04, LAYER_4_TOP_Y, mat_edge, "AntEdgeA_%d_%d" % [p.player_id, ord.phase_index])
					_add_line_segment(layer4, s0 - perp, s1 - perp, 0.04, LAYER_4_TOP_Y, mat_edge, "AntEdgeB_%d_%d" % [p.player_id, ord.phase_index])
					strips.append({"player_id": p.player_id, "phase": ord.phase_index, "start": s0, "end": s1, "length": float(seg["length"])})
			elif ord.skill_id == "marcacao_cerrada":
				var tid: int = ord.target_player_id if ord.target_player_id >= 0 else int(ord.skill_params.get("target_player_id", -1))
				var target_p: PlayerStateScript = state.get_player(tid)
				if target_p != null:
					var d_mark: float = p.position.distance_to(target_p.position)
					var in_range: bool = d_mark <= SkillEngineScript.MARCACAO_CERRADA_MAX_DISTANCE + SimConstantsScript.EPSILON
					var col: Color = Color(0.98, 0.72, 0.18, alpha * 0.88) if in_range else Color(0.95, 0.35, 0.25, alpha * 0.80)
					var mat_m: StandardMaterial3D = _make_overlay_mat(col, PRIORITY_LAYER_4_TOP)
					_add_circle_ring(layer4, p.position, SkillEngineScript.MARCACAO_CERRADA_MAX_DISTANCE, 24, 0.035, LAYER_4_TOP_Y, mat_m, "MarkRing_%d" % p.player_id)
					_add_dashed_arrow(layer4, p.position, target_p.position, 0.04, LAYER_4_TOP_Y + 0.002, mat_m, "MarkLink_%d" % p.player_id)
					links.append({"player_id": p.player_id, "target_id": tid, "distance": d_mark, "in_range": in_range})
			elif ord.skill_id == "parede_pivo":
				var fwd: Vector2 = p.facing if p.facing.length_squared() > 1e-12 else (Vector2.RIGHT if p.team_id == SimConstantsScript.TeamSide.LEFT else Vector2.LEFT)
				var base_ang: float = fwd.angle()
				var mat_pivo: StandardMaterial3D = _make_overlay_mat(Color(0.95, 0.85, 0.30, alpha * 0.85), PRIORITY_LAYER_4_TOP)
				var arc_steps: int = 12
				var arc_start: float = base_ang + deg_to_rad(45.0)
				var arc_span: float = deg_to_rad(270.0)
				for k: int in range(arc_steps):
					var a0: float = arc_start + arc_span * (float(k) / float(arc_steps))
					var a1: float = arc_start + arc_span * (float(k + 1) / float(arc_steps))
					_add_line_segment(
						layer4,
						p.position + Vector2(cos(a0), sin(a0)) * 0.58,
						p.position + Vector2(cos(a1), sin(a1)) * 0.58,
						0.05,
						LAYER_4_TOP_Y,
						mat_pivo,
						"PivoArc_%d_%d" % [p.player_id, k]
					)
				shields.append({"player_id": p.player_id, "phase": ord.phase_index})

	return {
		"antecipacao_strips": strips,
		"marcacao_links": links,
		"pivo_shields": shields,
	}


func _build_wave4_defense_overlays(
	state: MatchStateScript,
	orders: TurnOrdersScript,
	controlled_team_id: int,
	selected_player_id: int
) -> Dictionary:
	var esp_links: Array[Dictionary] = []
	var jdc_ids: Array[int] = []
	var bote_zones: Array[Dictionary] = []
	if state == null or orders == null:
		return {
			"espelhamento_links": esp_links,
			"jogo_de_corpo_ids": jdc_ids,
			"bote_limpo_zones": bote_zones,
		}

	var layer3: Node3D = _layers.get(3, null) as Node3D
	var layer4: Node3D = _layers.get(4, null) as Node3D
	if layer3 == null or layer4 == null:
		return {
			"espelhamento_links": esp_links,
			"jogo_de_corpo_ids": jdc_ids,
			"bote_limpo_zones": bote_zones,
		}

	for p: PlayerStateScript in state.get_team_players(controlled_team_id):
		var is_sel: bool = (p.player_id == selected_player_id)
		var alpha: float = ALPHA_ARROW_ACTIVE if is_sel else ALPHA_ARROW_INACTIVE
		var p1: PhaseOrderScript = orders.get_phase1(p.player_id)
		var p2: PhaseOrderScript = orders.get_phase2(p.player_id)
		var phase_orders: Array[PhaseOrderScript] = []
		if p1 != null:
			phase_orders.append(p1)
		if p2 != null:
			phase_orders.append(p2)

		for ord: PhaseOrderScript in phase_orders:
			if ord.skill_id == "espelhamento":
				var tid: int = ord.target_player_id if ord.target_player_id >= 0 else int(ord.skill_params.get("target_player_id", -1))
				var target_p: PlayerStateScript = state.get_player(tid)
				if target_p != null:
					var dist_esp: float = p.position.distance_to(target_p.position)
					var mat_esp: StandardMaterial3D = _make_overlay_mat(Color(0.25, 0.95, 0.72, alpha * 0.90), PRIORITY_LAYER_4_TOP)
					_add_circle_ring(layer4, p.position, SkillEngineScript.ESPELHAMENTO_MAX_INIT_DIST, 28, 0.03, LAYER_4_TOP_Y, mat_esp, "EspRange_%d" % p.player_id)
					_add_dashed_arrow(layer4, p.position, target_p.position, 0.05, LAYER_4_TOP_Y + 0.002, mat_esp, "EspLink_%d" % p.player_id)
					esp_links.append({"player_id": p.player_id, "target_id": tid, "distance": dist_esp})
			elif ord.skill_id == "jogo_de_corpo":
				if not jdc_ids.has(p.player_id):
					jdc_ids.append(p.player_id)
					var mat_jdc: StandardMaterial3D = _make_overlay_mat(Color(0.95, 0.55, 0.20, alpha * 0.85), PRIORITY_LAYER_4_TOP)
					var j_root: Node3D = Node3D.new()
					j_root.name = "JdcRingRoot_%d" % p.player_id
					j_root.position = Vector3(p.position.x, 0.0, p.position.y)
					layer4.add_child(j_root)
					_jdc_ring_roots[p.player_id] = j_root
					_add_circle_ring(j_root, Vector2.ZERO, SkillEngineScript.JOGO_DE_CORPO_CONTACT_RADIUS, 20, 0.04, LAYER_4_TOP_Y, mat_jdc, "JdcRing_%d" % p.player_id)
			elif ord.skill_id == "bote_limpo":
				var new_rad: float = p.get_interception_radius() + SkillEngineScript.BOTE_LIMPO_RADIUS_BONUS
				var mat_bl: StandardMaterial3D = _make_overlay_mat(Color(0.30, 0.85, 1.0, alpha * 0.80), PRIORITY_LAYER_3_ZONES)
				var b_root: Node3D = Node3D.new()
				b_root.name = "BoteRingRoot_%d" % p.player_id
				b_root.position = Vector3(p.position.x, 0.0, p.position.y)
				layer3.add_child(b_root)
				_bote_ring_roots[p.player_id] = b_root
				_add_circle_ring(b_root, Vector2.ZERO, new_rad, 28, 0.05, LAYER_3_ZONES_Y + 0.003, mat_bl, "BoteRing_%d" % p.player_id)
				bote_zones.append({
					"player_id": p.player_id,
					"radius": new_rad,
					"def_effective": p.get_effective_def() + SkillEngineScript.BOTE_LIMPO_DEF_BONUS,
				})

	return {
		"espelhamento_links": esp_links,
		"jogo_de_corpo_ids": jdc_ids,
		"bote_limpo_zones": bote_zones,
	}


func _build_wave5_gk_overlays(
	state: MatchStateScript,
	orders: TurnOrdersScript,
	controlled_team_id: int,
	selected_player_id: int
) -> Dictionary:
	var out: Dictionary = {
		"ponte_active": false,
		"ponte_zone_width": 0.0,
		"saida_de_libero_active": false,
		"mov_budget": 0.0,
		"def_gk_outside_pa": 0,
		"reposicao_relampago_active": false,
		"lancamento_teleguiado_active": false,
	}
	if state == null or orders == null:
		return out
	var gk: PlayerStateScript = state.get_goalkeeper(controlled_team_id)
	if gk == null:
		return out
	var layer4: Node3D = _layers.get(4, null) as Node3D
	if layer4 == null:
		return out

	var is_sel: bool = (gk.player_id == selected_player_id)
	var alpha: float = ALPHA_ARROW_ACTIVE if is_sel else ALPHA_ARROW_INACTIVE
	var p1: PhaseOrderScript = orders.get_phase1(gk.player_id)
	var p2: PhaseOrderScript = orders.get_phase2(gk.player_id)

	for ord: PhaseOrderScript in [p1, p2]:
		if ord == null:
			continue
		match ord.skill_id:
			"ponte":
				out["ponte_active"] = true
				var pw: float = AttributeFormulasScript.gk_effective_zone_width(gk.alc, 8.0, true)
				out["ponte_zone_width"] = pw
				var gk_dir: Vector2 = Vector2.RIGHT if controlled_team_id == SimConstantsScript.TeamSide.LEFT else Vector2.LEFT
				var own_pa: Rect2 = SimConstantsScript.PENALTY_AREA_LEFT if controlled_team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.PENALTY_AREA_RIGHT
				var seg: PackedVector2Array = SimGeometryScript.build_gk_defense_segment(gk.position, gk_dir, pw, own_pa)
				if seg.size() == 2:
					var mat_p: StandardMaterial3D = _make_overlay_mat(Color(0.20, 0.95, 0.90, alpha * 0.90), PRIORITY_LAYER_4_TOP)
					_add_line_segment(layer4, seg[0], seg[1], 0.14, LAYER_4_TOP_Y, mat_p, "PonteZone_%d" % gk.player_id)
			"saida_de_libero":
				out["saida_de_libero_active"] = true
				out["mov_budget"] = gk.get_mov_budget() + SkillEngineScript.SAIDA_LIBERO_MOV_BONUS
				out["def_gk_outside_pa"] = gk.get_effective_def() + SkillEngineScript.SAIDA_LIBERO_DEF_GK_BONUS
				var mat_lib: StandardMaterial3D = _make_overlay_mat(Color(0.35, 0.90, 1.0, alpha * 0.85), PRIORITY_LAYER_4_TOP)
				_add_circle_ring(layer4, gk.position, float(out["mov_budget"]), 28, 0.035, LAYER_4_TOP_Y, mat_lib, "LiberoRange_%d" % gk.player_id)
			"reposicao_relampago":
				out["reposicao_relampago_active"] = true
			"lancamento_teleguiado":
				out["lancamento_teleguiado_active"] = true

	return out


func _build_interactive_handle_overlays(
	state: MatchStateScript,
	orders: TurnOrdersScript,
	selected_player_id: int,
	controlled_team_id: int
) -> Array[Dictionary]:
	var handles: Array[Dictionary] = InputControllerScript.compute_interactive_handles(
		state,
		orders,
		selected_player_id,
		controlled_team_id
	)
	var layer4: Node3D = get_layer_node(4)
	if layer4 == null:
		return handles

	for idx: int in range(handles.size()):
		var h: Dictionary = handles[idx]
		var kind: String = str(h.get("kind", ""))
		var pos: Vector2 = h.get("pos", Vector2.ZERO) as Vector2
		var origin: Vector2 = h.get("origin", pos) as Vector2
		var pid: int = int(h.get("player_id", -1))

		if kind == "ball_handle":
			var is_chained: bool = bool(h.get("is_chained", false))
			var is_p2_ball_h: bool = is_chained or int(h.get("phase", 1)) == 2
			var col_ball: Color = Color(0.95, 0.88, 0.25, 0.96) if is_p2_ball_h else Color(0.32, 1.0, 0.48, 0.96)
			var mat_b: StandardMaterial3D = _make_overlay_mat(col_ball, PRIORITY_LAYER_4_TOP)
			var mat_ring: StandardMaterial3D = _make_overlay_mat(Color(1.0, 1.0, 1.0, 0.92), PRIORITY_LAYER_4_TOP)
			if origin.distance_squared_to(pos) > 1e-6:
				_add_line_segment(layer4, origin, pos, 0.04, LAYER_4_TOP_Y, mat_b, "BallHandleTether_%d_%d" % [pid, idx])
			_add_circle_ring(layer4, pos, 0.26, 20, 0.04, LAYER_4_TOP_Y + 0.002, mat_ring, "BallHandleRing_%d_%d" % [pid, idx])
			var sphere: SphereMesh = SphereMesh.new()
			sphere.radius = 0.17
			sphere.height = 0.34
			sphere.radial_segments = 14
			sphere.rings = 8
			var smi: MeshInstance3D = MeshInstance3D.new()
			smi.name = "BallHandleSphere_%d_%d" % [pid, idx]
			smi.mesh = sphere
			smi.material_override = mat_b
			smi.position = Vector3(pos.x, 0.24, pos.y)
			smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			layer4.add_child(smi)

	return handles
