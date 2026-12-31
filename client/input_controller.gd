class_name InputController
extends Node

## TableTop Soccer style direct-manipulation 2-stage tactical turn controller:
## - Drag ally (LMB): Stage 1 movement / dribble (1 straight segment, clamped to MOV)
## - RMB drag (or Shift+LMB drag) on ally/p1_dest: Stage 2 movement within remaining MOV
## - Drag Ball handle (or double-click + hold & drag on empty pitch): Pass / Shoot
## - RMB on empty pitch (or MMB) + Scroll: Camera Pan & Zoom
## - F: toggle Low/High pass (live even while dragging the ball)
## - R: arm/disarm Slide Tackle
## - Q/W/E: arm/trigger equipped skills
## - Ctrl+Z / Backspace: undo last order (Stage 2 before Stage 1)
## - Esc / X / short click on empty pitch: clear selection (double Esc/X clears athlete orders)
## - Enter: confirm and validate turn orders

signal player_selected(player_id: int)
signal orders_changed(orders: RefCounted)
signal pass_height_toggled(is_high: bool)
signal slide_tackle_armed_changed(armed: bool)
signal skill_armed_changed(skill_id: String, curve_side: int)
signal turn_confirmed(orders: RefCounted)
signal input_rejected(code: String, message: String)
signal drag_preview_changed(preview: Dictionary)
signal pass_aim_armed_changed(armed: bool)
signal local_draft_changed(player_id: int, phase1: RefCounted, phase2: RefCounted)

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const MatchRulesScript: GDScript = preload("res://core_sim/match_rules.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const SkillHooksScript: GDScript = preload("res://core_sim/skill_hooks.gd")
const SkillEngineScript: GDScript = preload("res://core_sim/skill_engine.gd")
const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")
const CameraRigScript: GDScript = preload("res://client/camera_rig.gd")
const WebPlatformBridgeScript: GDScript = preload("res://client/web_platform_bridge.gd")

const PICK_PLAYER_RADIUS: float = 0.58
const HANDLE_PICK_RADIUS: float = 0.54
const BALL_HANDLE_OFFSET: float = 0.56
const DRAG_THRESHOLD_CELLS: float = 0.35
const DOUBLE_CLEAR_WINDOW_SEC: float = 0.45

enum DragMode {
	NONE = 0,
	DRAG_MOVE_P1 = 1,
	DRAG_MOVE_P2 = 2,
	DRAG_BALL_P1 = 3,
	DRAG_BALL_P2 = 4,
	CAMERA_PAN = 5,
}

var pitch_view: PitchViewScript = null
var camera_rig: CameraRigScript = null

var match_state: MatchStateScript = null
var controlled_team_id: int = SimConstantsScript.TeamSide.LEFT
var current_orders: TurnOrdersScript = TurnOrdersScript.new()
var coop_mode_enabled: bool = false
var owned_player_ids: Dictionary = {} # player_id (int) -> bool
var teammate_orders: TurnOrdersScript = null

var selected_player_id: int = -1
var high_pass_mode: bool = false
var slide_tackle_armed: bool = false
var pass_aim_armed: bool = false
var pass_aim_phase: int = 1
var pass_aim_immediate_p1: bool = false
var pass_aim_cancel_p2_move: bool = false
var armed_skill_id: String = ""
var armed_skill_slot: int = -1
var skill_curve_side: int = 1
var input_enabled: bool = true

var _last_edited_player_id: int = -1
var _last_cleared_player_id: int = -1
var _last_clear_time_sec: float = -10.0
var _antecipacao_pending_start: Variant = null

var _drag_mode: int = DragMode.NONE
var _drag_player_id: int = -1
var _drag_origin_sim: Vector2 = Vector2.ZERO
var _drag_press_sim: Vector2 = Vector2.ZERO
var _drag_moved: bool = false
var _drag_press_ally: PlayerStateScript = null
var _drag_is_secondary: bool = false
var _drag_editing_existing: bool = false
var _drag_from_double_click: bool = false
var _drag_immediate_p1_ball: bool = false
var _drag_cancel_p2_move_for_ball: bool = false
var _drag_press_handle_kind: String = ""
var _drag_last_sim_pos: Vector2 = Vector2.ZERO
var _drag_last_hovered_ally: PlayerStateScript = null
var _drag_last_preview: Dictionary = {"active": false}


func _ready() -> void:
	_install_web_context_menu_suppression()


func bind_scene(view: PitchViewScript, rig: CameraRigScript) -> void:
	pitch_view = view
	camera_rig = rig


func bind_match_state(state: MatchStateScript, p_team_id: int = SimConstantsScript.TeamSide.LEFT) -> void:
	match_state = state
	controlled_team_id = p_team_id
	current_orders = TurnOrdersScript.new()
	current_orders.team_id = controlled_team_id
	current_orders.turn_number = state.turn_number if state != null else 1
	if teammate_orders != null:
		teammate_orders = TurnOrdersScript.new()
		teammate_orders.team_id = controlled_team_id
		teammate_orders.turn_number = current_orders.turn_number
	selected_player_id = -1
	slide_tackle_armed = false
	armed_skill_id = ""
	armed_skill_slot = -1
	_antecipacao_pending_start = null
	_last_edited_player_id = -1
	_last_cleared_player_id = -1
	set_pass_aim_armed(false)
	cancel_drag()
	if pitch_view != null:
		pitch_view.set_selected_player(-1)
	skill_armed_changed.emit("", skill_curve_side)
	orders_changed.emit(current_orders)


func is_dragging() -> bool:
	return _drag_mode != DragMode.NONE


func cancel_drag() -> void:
	if _drag_mode == DragMode.CAMERA_PAN and camera_rig != null:
		camera_rig.end_pan()
	if _drag_mode == DragMode.NONE and not bool(_drag_last_preview.get("active", false)):
		return
	_drag_mode = DragMode.NONE
	_drag_player_id = -1
	_drag_origin_sim = Vector2.ZERO
	_drag_press_sim = Vector2.ZERO
	_drag_moved = false
	_drag_press_ally = null
	_drag_is_secondary = false
	_drag_editing_existing = false
	_drag_from_double_click = false
	_drag_immediate_p1_ball = false
	_drag_cancel_p2_move_for_ball = false
	_drag_press_handle_kind = ""
	_drag_last_sim_pos = Vector2.ZERO
	_drag_last_hovered_ally = null
	_drag_last_preview = {"active": false}
	drag_preview_changed.emit(_drag_last_preview)


func _install_web_context_menu_suppression() -> void:
	WebPlatformBridgeScript.install_web_guards()


func _input(event: InputEvent) -> void:
	if not input_enabled or not is_dragging():
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			if handle_mouse_button_event(mb):
				var vp: Viewport = get_viewport()
				if vp != null:
					vp.set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if handle_mouse_button_event(mb):
			var vp: Viewport = get_viewport()
			if vp != null:
				vp.set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if handle_mouse_motion_event(mm):
			var vp_m: Viewport = get_viewport()
			if vp_m != null:
				vp_m.set_input_as_handled()
		return

	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if handle_key_event(key_ev):
			var vp2: Viewport = get_viewport()
			if vp2 != null:
				vp2.set_input_as_handled()


func handle_mouse_button_event(mb: InputEventMouseButton) -> bool:
	if mb == null:
		return false
	if camera_rig == null:
		return false
	if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
		return false

	if not mb.pressed:
		if not is_dragging():
			return false
		if _drag_mode == DragMode.CAMERA_PAN:
			cancel_drag()
			return true
		var rel_info: Dictionary = _resolve_screen_point(mb.position)
		if not bool(rel_info.get("valid", false)):
			cancel_drag()
			return true
		return end_drag_at(
			rel_info["sim_pos"] as Vector2,
			rel_info["picked_ally"] as PlayerStateScript,
			rel_info["picked_opp"] as PlayerStateScript
		)

	var press_info: Dictionary = _resolve_screen_point(mb.position)
	if not bool(press_info.get("valid", false)):
		set_pass_aim_armed(false)
		if mb.button_index == MOUSE_BUTTON_RIGHT and not camera_rig.is_cinematic_mode():
			_drag_mode = DragMode.CAMERA_PAN
			camera_rig.begin_pan(mb.position, MOUSE_BUTTON_RIGHT)
			return true
		clear_selection()
		return true

	var sim_pos: Vector2 = press_info["sim_pos"] as Vector2
	var p_ally: PlayerStateScript = press_info["picked_ally"] as PlayerStateScript
	var p_opp: PlayerStateScript = press_info["picked_opp"] as PlayerStateScript
	var is_shift_secondary: bool = (mb.button_index == MOUSE_BUTTON_LEFT and mb.shift_pressed)
	var is_secondary: bool = (mb.button_index == MOUSE_BUTTON_RIGHT) or is_shift_secondary

	# Pass Mode armed: this click is the target selection (even if flagged as double-click).
	# Stage 1 pass (LMB double-click) is confirmed with LMB; Stage 2 pass (RMB double-click) with RMB.
	if pass_aim_armed:
		return handle_armed_pass_click(sim_pos, p_ally, is_secondary)

	if mb.double_click and not slide_tackle_armed and armed_skill_id.is_empty():
		if begin_ball_double_click_drag(sim_pos, p_ally, is_secondary):
			return true

	return begin_drag_at(
		sim_pos,
		is_secondary,
		p_ally,
		p_opp,
		mb.position,
		is_shift_secondary
	)


## Handles the target-selection click while Pass Mode is armed.
## The button must match the stage that armed it (Stage 1 = LMB, Stage 2 = RMB / Shift+LMB);
## the other button cancels. Pass Mode is ALWAYS disarmed afterwards (re-arm only via a new double-click).
func handle_armed_pass_click(
	sim_pos: Vector2,
	picked_ally_override: PlayerStateScript = null,
	is_secondary: bool = false
) -> bool:
	if not pass_aim_armed:
		return false
	var expects_secondary: bool = (pass_aim_phase == 2)
	if is_secondary != expects_secondary:
		set_pass_aim_armed(false)
		return true
	_commit_armed_pass_at(sim_pos, picked_ally_override)
	set_pass_aim_armed(false)
	return true


func handle_mouse_motion_event(mm: InputEventMouseMotion) -> bool:
	if mm == null or camera_rig == null:
		return false
	if is_dragging():
		if _drag_mode == DragMode.CAMERA_PAN:
			camera_rig.update_pan(mm.position)
			return true
		var info: Dictionary = _resolve_screen_point(mm.position)
		if not bool(info.get("valid", false)):
			return true
		return update_drag_at(
			info["sim_pos"] as Vector2,
			info["picked_ally"] as PlayerStateScript,
			info["picked_opp"] as PlayerStateScript
		)
	if pass_aim_armed and match_state != null and selected_player_id >= 0:
		var sel_p: PlayerStateScript = match_state.get_player(selected_player_id)
		if sel_p != null and sel_p.team_id == controlled_team_id:
			var info_p: Dictionary = _resolve_screen_point(mm.position)
			if bool(info_p.get("valid", false)):
				var aim_pos: Vector2 = info_p["sim_pos"] as Vector2
				var hov_ally: PlayerStateScript = info_p["picked_ally"] as PlayerStateScript
				if hov_ally == null:
					hov_ally = _find_ally_near(aim_pos)
				_emit_pass_aim_preview(sel_p, aim_pos, hov_ally)
			return true
	if slide_tackle_armed and match_state != null and selected_player_id >= 0:
		var sel_ps: PlayerStateScript = match_state.get_player(selected_player_id)
		if sel_ps != null and sel_ps.team_id == controlled_team_id:
			var info_s: Dictionary = _resolve_screen_point(mm.position)
			if bool(info_s.get("valid", false)):
				var raw_st_pos: Vector2 = info_s["sim_pos"] as Vector2
				var hov_opp: PlayerStateScript = info_s["picked_opp"] as PlayerStateScript
				_emit_slide_aim_preview(sel_ps, raw_st_pos, hov_opp)
			return true
	return false


func _resolve_screen_point(screen_pos: Vector2) -> Dictionary:
	var picked_ally: PlayerStateScript = null
	var picked_opp: PlayerStateScript = null
	if match_state != null and camera_rig != null:
		picked_ally = camera_rig.pick_player_from_screen(
			screen_pos,
			match_state.get_team_players(controlled_team_id)
		) as PlayerStateScript
		picked_opp = camera_rig.pick_player_from_screen(
			screen_pos,
			match_state.get_team_players(1 - controlled_team_id)
		) as PlayerStateScript

	var hit: Dictionary = camera_rig.screen_point_to_pitch(screen_pos) if camera_rig != null else {"hit": false}
	var has_hit: bool = bool(hit.get("hit", false))
	if not has_hit and picked_ally == null and picked_opp == null:
		return {"valid": false, "sim_pos": Vector2.ZERO, "picked_ally": null, "picked_opp": null}

	var sim_pos: Vector2 = hit["sim_pos"] as Vector2 if has_hit else (
		picked_ally.position if picked_ally != null else picked_opp.position
	)
	return {
		"valid": true,
		"sim_pos": sim_pos,
		"picked_ally": picked_ally,
		"picked_opp": picked_opp,
	}


func handle_key_event(key_ev: InputEventKey, now_sec: float = -1.0) -> bool:
	if key_ev == null or not key_ev.pressed or key_ev.echo:
		return false

	if key_ev.keycode == KEY_F:
		if armed_skill_id == "chute_colocado" or armed_skill_id == "passe_de_trivela":
			toggle_skill_curve_side()
		else:
			toggle_pass_height()
		return true
	if key_ev.keycode == KEY_Q:
		trigger_skill_slot(0)
		return true
	if key_ev.keycode == KEY_W:
		trigger_skill_slot(1)
		return true
	if key_ev.keycode == KEY_E:
		trigger_skill_slot(2)
		return true
	if key_ev.keycode == KEY_R:
		toggle_slide_tackle_mode()
		return true
	if key_ev.keycode == KEY_BACKSPACE or (key_ev.keycode == KEY_Z and (key_ev.ctrl_pressed or key_ev.meta_pressed)):
		undo_last_order()
		return true
	if key_ev.keycode == KEY_ESCAPE or key_ev.keycode == KEY_X:
		handle_cancel_or_clear(now_sec)
		return true
	if key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER:
		confirm_turn()
		return true

	return false


# ------------------------------------------------------------------------------
# Public Action Handlers (Web-Safe Controls)
# ------------------------------------------------------------------------------
func set_coop_ownership(enabled: bool, p_owned_ids: Array[int]) -> void:
	coop_mode_enabled = enabled
	owned_player_ids.clear()
	if enabled:
		for pid: int in p_owned_ids:
			owned_player_ids[pid] = true
		if teammate_orders == null:
			teammate_orders = TurnOrdersScript.new()
			teammate_orders.team_id = controlled_team_id
			teammate_orders.turn_number = current_orders.turn_number
		if selected_player_id >= 0 and not owned_player_ids.has(selected_player_id):
			clear_selection()
	else:
		teammate_orders = null


func can_control_player(player_id: int) -> bool:
	if not coop_mode_enabled:
		return true
	return owned_player_ids.has(player_id)


func set_teammate_draft(
	player_id: int,
	p1: PhaseOrderScript = null,
	p2: PhaseOrderScript = null,
	update_p1: bool = true,
	update_p2: bool = true
) -> void:
	if teammate_orders == null:
		teammate_orders = TurnOrdersScript.new()
		teammate_orders.team_id = controlled_team_id
		teammate_orders.turn_number = current_orders.turn_number
	if update_p1:
		teammate_orders.set_phase1(player_id, p1.clone() as PhaseOrderScript if p1 != null else null)
	if update_p2:
		teammate_orders.set_phase2(player_id, p2.clone() as PhaseOrderScript if p2 != null else null)


func clear_teammate_drafts() -> void:
	if teammate_orders != null:
		teammate_orders = TurnOrdersScript.new()
		teammate_orders.team_id = controlled_team_id
		teammate_orders.turn_number = current_orders.turn_number


func get_merged_team_orders() -> TurnOrdersScript:
	if teammate_orders == null:
		return _clone_turn_orders(current_orders)
	var merged: TurnOrdersScript = _clone_turn_orders(teammate_orders)
	merged.team_id = controlled_team_id
	merged.turn_number = current_orders.turn_number
	for pid: int in current_orders.get_ordered_player_ids():
		var p1: PhaseOrderScript = current_orders.get_phase1(pid)
		var p2: PhaseOrderScript = current_orders.get_phase2(pid)
		if p1 != null:
			merged.set_phase1(pid, p1.clone() as PhaseOrderScript)
		if p2 != null:
			merged.set_phase2(pid, p2.clone() as PhaseOrderScript)
	return merged


func select_player(player_id: int) -> void:
	if player_id >= 0 and coop_mode_enabled and not can_control_player(player_id):
		_reject("ERR_NOT_ATHLETE_OWNER", "Este atleta pertence a um colega de equipe.")
		return
	selected_player_id = player_id
	if player_id >= 0:
		_last_cleared_player_id = -1
	set_pass_aim_armed(false)
	set_slide_tackle_armed(false)
	clear_armed_skill()
	if pitch_view != null:
		pitch_view.set_selected_player(selected_player_id)
	player_selected.emit(selected_player_id)


func clear_selection() -> void:
	if selected_player_id >= 0:
		_last_cleared_player_id = selected_player_id
	selected_player_id = -1
	set_pass_aim_armed(false)
	set_slide_tackle_armed(false)
	clear_armed_skill()
	if pitch_view != null:
		pitch_view.set_selected_player(-1)
	player_selected.emit(-1)


func set_pass_aim_armed(
	armed: bool,
	phase: int = 1,
	immediate_p1: bool = false,
	cancel_p2_move: bool = false
) -> void:
	var target_phase: int = 2 if phase == 2 else 1
	var target_imm: bool = immediate_p1 if (armed and target_phase == 1) else false
	var target_cancel_p2: bool = cancel_p2_move if (armed and target_phase == 2) else false
	if (
		pass_aim_armed == armed
		and (not armed or (pass_aim_phase == target_phase and pass_aim_immediate_p1 == target_imm and pass_aim_cancel_p2_move == target_cancel_p2))
	):
		return
	pass_aim_armed = armed
	pass_aim_phase = target_phase if armed else 1
	pass_aim_immediate_p1 = target_imm
	pass_aim_cancel_p2_move = target_cancel_p2
	if not pass_aim_armed and _drag_mode == DragMode.NONE and bool(_drag_last_preview.get("active", false)):
		_drag_last_preview = {"active": false}
		drag_preview_changed.emit(_drag_last_preview)
	pass_aim_armed_changed.emit(pass_aim_armed)


func _emit_pass_aim_preview(sel_p: PlayerStateScript, aim_pos: Vector2, hov_ally: PlayerStateScript) -> void:
	if sel_p == null:
		return
	var p1: PhaseOrderScript = current_orders.get_phase1(sel_p.player_id)
	var end1: Vector2 = p1.get_end_position(sel_p.position) if p1 != null else sel_p.position
	var from_pos: Vector2 = sel_p.position if pass_aim_phase == 1 else end1

	var is_high: bool = high_pass_mode and armed_skill_id != "passe_de_trivela" and armed_skill_id != "passe_em_profundidade" and armed_skill_id != "toca_e_passa"
	var max_pass_dist: float = sel_p.get_max_pass_distance(is_high)
	if _is_aiming_at_opposing_goal(aim_pos):
		_drag_last_preview = _build_shoot_preview(sel_p, from_pos, aim_pos, pass_aim_phase, max_pass_dist, is_high)
		drag_preview_changed.emit(_drag_last_preview)
		return
	var valid_ally: PlayerStateScript = hov_ally if (hov_ally != null and hov_ally.player_id != sel_p.player_id) else null
	var dest_pos: Vector2 = Vector2.ZERO
	var clamped: bool = false
	if valid_ally != null:
		var mate_p1: PhaseOrderScript = current_orders.get_phase1(valid_ally.player_id)
		var ally_pos: Vector2 = mate_p1.get_end_position(valid_ally.position) if mate_p1 != null else valid_ally.position
		if from_pos.distance_to(ally_pos) <= max_pass_dist + SimConstantsScript.EPSILON:
			dest_pos = ally_pos
		else:
			valid_ally = null
	if valid_ally == null:
		var clamp_res: Dictionary = _clamp_cell_to_mov_budget(from_pos, aim_pos, max_pass_dist)
		dest_pos = clamp_res["cell"] as Vector2
		clamped = bool(clamp_res["clamped"])

	var pass_dist: float = from_pos.distance_to(dest_pos)
	var disp_r: int = AttributeFormulasScript.pass_dispersion_radius(sel_p.pas, pass_dist, is_high)
	var h_lbl: String = "ALTO" if is_high else "RASTEIRO"
	var target_txt: String = valid_ally.player_name if valid_ally != null else "(%d, %d)" % [int(dest_pos.x), int(dest_pos.y)]
	var lbl: String = "PASSE %s (Etapa %d) → %s%s" % [h_lbl, pass_aim_phase, target_txt, " (alcance máx)" if clamped else ""]
	_drag_last_preview = {
		"active": true,
		"kind": "pass",
		"phase": pass_aim_phase,
		"player_id": sel_p.player_id,
		"from_pos": from_pos,
		"to_pos": dest_pos,
		"raw_pos": aim_pos,
		"clamped": clamped,
		"max_dist": max_pass_dist,
		"is_high_pass": is_high,
		"dispersion_radius": disp_r,
		"label": lbl,
	}
	drag_preview_changed.emit(_drag_last_preview)


func clear_armed_skill() -> void:
	if armed_skill_id.is_empty() and armed_skill_slot == -1 and _antecipacao_pending_start == null:
		return
	armed_skill_id = ""
	armed_skill_slot = -1
	_antecipacao_pending_start = null
	skill_armed_changed.emit("", skill_curve_side)


func has_antecipacao_start_point() -> bool:
	return _antecipacao_pending_start != null


func toggle_skill_curve_side() -> int:
	skill_curve_side = -1 if skill_curve_side >= 0 else 1
	skill_armed_changed.emit(armed_skill_id, skill_curve_side)
	return skill_curve_side


func trigger_skill_slot(slot_idx: int) -> bool:
	if match_state == null or selected_player_id < 0:
		return false
	var p: PlayerStateScript = match_state.get_player(selected_player_id)
	if p == null or p.team_id != controlled_team_id or not can_control_player(p.player_id):
		return false
	if slot_idx < 0 or slot_idx >= p.equipped_skills.size():
		return false

	var skill_id: String = p.equipped_skills[slot_idx]
	if not p.is_skill_available(skill_id, match_state.turn_number):
		var ready_turn: int = int(p.skill_available_turn.get(skill_id, 0))
		_reject("ERR_SKILL_ON_COOLDOWN", "Skill '%s' on cooldown until turn %d." % [skill_id, ready_turn])
		return false

	if skill_id == "corte_seco" or skill_id == "arrancada" or skill_id == "parede_pivo" or skill_id == "jogo_de_corpo" or skill_id == "bote_limpo" or skill_id == "ponte" or skill_id == "saida_de_libero":
		clear_armed_skill()
		var p1: PhaseOrderScript = current_orders.get_phase1(p.player_id)
		var draft_p1: PhaseOrderScript = p1.clone() as PhaseOrderScript if p1 != null else PhaseOrderScript.new()
		draft_p1.phase_index = 1
		if draft_p1.skill_id == skill_id:
			draft_p1.skill_id = ""
		else:
			draft_p1.skill_id = skill_id
		return _try_commit_phase_order(p, 1, draft_p1)

	if skill_id == "dominio_orientado":
		clear_armed_skill()
		var p2_dom: PhaseOrderScript = current_orders.get_phase2(p.player_id)
		var draft_p2_dom: PhaseOrderScript = p2_dom.clone() as PhaseOrderScript if p2_dom != null else PhaseOrderScript.new()
		draft_p2_dom.phase_index = 2
		if draft_p2_dom.skill_id == skill_id:
			draft_p2_dom.skill_id = ""
		else:
			draft_p2_dom.skill_id = skill_id
		return _try_commit_phase_order(p, 2, draft_p2_dom)

	if skill_id == "marcacao_cerrada" and match_state.current_set_piece != SimConstantsScript.SetPieceType.NONE:
		_reject(SkillEngineScript.ERR_MARCACAO_BLOCKED_ON_SET_PIECE, "Marcação Cerrada is forbidden on all set pieces.")
		return false

	if armed_skill_slot == slot_idx and armed_skill_id == skill_id:
		clear_armed_skill()
		return false

	set_slide_tackle_armed(false)
	_antecipacao_pending_start = null
	armed_skill_id = skill_id
	armed_skill_slot = slot_idx
	if (skill_id == "lancamento_cirurgico" or skill_id == "lancamento_teleguiado") and not high_pass_mode:
		toggle_pass_height()
	skill_armed_changed.emit(armed_skill_id, skill_curve_side)
	return true


func toggle_pass_height() -> bool:
	high_pass_mode = not high_pass_mode
	pass_height_toggled.emit(high_pass_mode)
	_refresh_active_ball_preview()
	return high_pass_mode


func set_pass_height(is_high: bool) -> void:
	if high_pass_mode == is_high:
		return
	high_pass_mode = is_high
	pass_height_toggled.emit(high_pass_mode)
	_refresh_active_ball_preview()


func _refresh_active_ball_preview() -> void:
	if _drag_mode == DragMode.DRAG_BALL_P1 or _drag_mode == DragMode.DRAG_BALL_P2:
		_emit_drag_preview(_drag_last_sim_pos, _drag_last_hovered_ally)
	elif pass_aim_armed and match_state != null and selected_player_id >= 0:
		var sel_p: PlayerStateScript = match_state.get_player(selected_player_id)
		if sel_p != null and sel_p.team_id == controlled_team_id:
			_emit_pass_aim_preview(sel_p, _drag_last_sim_pos, _drag_last_hovered_ally)


func set_slide_tackle_armed(armed: bool) -> void:
	if slide_tackle_armed == armed:
		return
	if armed:
		set_pass_aim_armed(false)
	slide_tackle_armed = armed
	if not slide_tackle_armed and _drag_mode == DragMode.NONE and not pass_aim_armed and bool(_drag_last_preview.get("active", false)):
		_drag_last_preview = {"active": false}
		drag_preview_changed.emit(_drag_last_preview)
	slide_tackle_armed_changed.emit(slide_tackle_armed)


func _emit_slide_aim_preview(sel_p: PlayerStateScript, aim_pos: Vector2, hov_opp: PlayerStateScript) -> void:
	if sel_p == null:
		return
	var target_raw: Vector2 = hov_opp.position if hov_opp != null else aim_pos
	var snapped_st: Vector2 = Vector2(PitchViewScript.snap_sim_to_cell(target_raw))
	# O botão pressionado decide a etapa do carrinho: LMB = Etapa 1, RMB = Etapa 2.
	# O preview mostra a Etapa 1 (partida da posição atual, alcance total do carrinho);
	# a etapa NÃO é mais inferida a partir de ordens existentes no draft.
	var p1: PhaseOrderScript = current_orders.get_phase1(sel_p.player_id) if current_orders != null else null
	var from_pos: Vector2 = sel_p.position
	var max_slide_dist: float = sel_p.get_slide_tackle_distance()
	var phase_idx: int = 1
	var rmb_hint: String = ""
	if p1 != null and p1.has_movement() and not p1.is_slide_tackle():
		rmb_hint = " • RMB: Etapa 2 após o movimento"
	var diff: Vector2 = snapped_st - from_pos
	var dist: float = diff.length()
	var in_range: bool = dist > SimConstantsScript.EPSILON and dist <= max_slide_dist + SimConstantsScript.EPSILON
	var dir: Vector2 = diff / dist if dist > SimConstantsScript.EPSILON else Vector2.RIGHT
	var defl_end: Vector2 = snapped_st + dir * SimConstantsScript.SLIDE_TACKLE_DEFLECTION_DIST
	var status_txt: String = "%.1f/%.1fc" % [dist, max_slide_dist] if in_range else "FORA DO ALCANCE (%.1f/%.1fc)" % [dist, max_slide_dist]
	var opp_tag: String = " → %s" % hov_opp.player_name if hov_opp != null else ""
	var title_prefix: String = "CARRINHO (Etapa 1 • LMB)"
	_drag_last_preview = {
		"active": true,
		"kind": "slide",
		"phase": phase_idx,
		"player_id": sel_p.player_id,
		"from_pos": from_pos,
		"to_pos": snapped_st,
		"raw_pos": target_raw,
		"deflection_end": defl_end,
		"in_range": in_range,
		"clamped": false,
		"max_dist": max_slide_dist,
		"label": "%s%s • %s%s" % [title_prefix, opp_tag, status_txt, rmb_hint],
	}
	drag_preview_changed.emit(_drag_last_preview)


func toggle_slide_tackle_mode() -> bool:
	if slide_tackle_armed:
		set_slide_tackle_armed(false)
		return false
	if selected_player_id < 0 or match_state == null:
		return false
	var p: PlayerStateScript = match_state.get_player(selected_player_id)
	if p == null or p.team_id != controlled_team_id or not can_control_player(p.player_id):
		return false
	if not p.is_slide_tackle_available(match_state.turn_number):
		_reject(
			CoreSimScript.ERR_SLIDE_TACKLE_COOLDOWN,
			"Slide tackle on cooldown until turn %d." % p.slide_tackle_available_turn
		)
		return false
	set_slide_tackle_armed(true)
	return true


func handle_primary_click(
	sim_pos: Vector2,
	picked_ally_override: PlayerStateScript = null,
	picked_opp_override: PlayerStateScript = null
) -> void:
	if match_state == null:
		return

	var aiming_goal: bool = _is_aiming_at_opposing_goal(sim_pos)
	if not PitchViewScript.is_inside_pitch(sim_pos) and not aiming_goal and picked_ally_override == null and picked_opp_override == null:
		clear_selection()
		return

	if selected_player_id >= 0 and (armed_skill_id == "antecipacao" or armed_skill_id == "marcacao_cerrada" or armed_skill_id == "espelhamento"):
		var armed_p: PlayerStateScript = match_state.get_player(selected_player_id)
		if armed_p != null and armed_p.team_id == controlled_team_id:
			if _handle_wave3_aim_click(armed_p, 1, sim_pos, picked_opp_override):
				return

	var clicked_ally: PlayerStateScript = picked_ally_override if picked_ally_override != null else _find_ally_near(sim_pos)
	if clicked_ally != null and (selected_player_id < 0 or clicked_ally.player_id == selected_player_id or not slide_tackle_armed and not _can_selected_pass_to(clicked_ally)):
		select_player(clicked_ally.player_id)
		return

	if selected_player_id < 0:
		return

	var sel_p: PlayerStateScript = match_state.get_player(selected_player_id)
	if sel_p == null or sel_p.team_id != controlled_team_id:
		clear_selection()
		return

	var p1: PhaseOrderScript = current_orders.get_phase1(sel_p.player_id)
	var draft_p1: PhaseOrderScript = p1.clone() as PhaseOrderScript if p1 != null else PhaseOrderScript.new()
	draft_p1.phase_index = 1

	if slide_tackle_armed:
		var target_pos_1: Vector2 = picked_opp_override.position if picked_opp_override != null else sim_pos
		var snapped_st: Vector2 = Vector2(PitchViewScript.snap_sim_to_cell(target_pos_1))
		draft_p1.waypoints.clear()
		draft_p1.waypoints.append(snapped_st)
		draft_p1.action_type = SimConstantsScript.ActionType.SLIDE_TACKLE
		draft_p1.action_target = snapped_st
		draft_p1.target_player_id = -1
		if _try_commit_phase_order(sel_p, 1, draft_p1, true):
			set_slide_tackle_armed(false)
		return

	if aiming_goal:
		var had_p1_move_g: bool = (p1 != null and p1.has_movement())
		draft_p1.waypoints.clear()
		draft_p1.action_type = SimConstantsScript.ActionType.SHOOT
		draft_p1.action_target = _clamp_goal_aim(sim_pos)
		draft_p1.target_player_id = -1
		if not armed_skill_id.is_empty():
			draft_p1.skill_id = armed_skill_id
			if armed_skill_id == "chute_colocado":
				draft_p1.skill_params = {"curve_side": skill_curve_side}
			else:
				draft_p1.skill_params = {}
		elif not _is_ball_action_skill(draft_p1.skill_id):
			draft_p1.skill_id = ""
			draft_p1.skill_params = {}
		if _try_commit_phase_order(sel_p, 1, draft_p1, had_p1_move_g):
			clear_armed_skill()
		return

	if clicked_ally != null and _can_selected_pass_to(clicked_ally):
		var had_p1_move_a: bool = (p1 != null and p1.has_movement())
		draft_p1.waypoints.clear()
		var use_high_1: bool = high_pass_mode and armed_skill_id != "passe_de_trivela" and armed_skill_id != "passe_em_profundidade" and armed_skill_id != "toca_e_passa"
		draft_p1.action_type = SimConstantsScript.ActionType.PASS_HIGH if use_high_1 else SimConstantsScript.ActionType.PASS_LOW
		draft_p1.action_target = clicked_ally.position
		draft_p1.target_player_id = clicked_ally.player_id
		if _is_armed_pass_skill():
			draft_p1.skill_id = armed_skill_id
			draft_p1.skill_params = {"curve_side": skill_curve_side} if armed_skill_id == "passe_de_trivela" else {}
		elif not _is_ball_action_skill(draft_p1.skill_id):
			draft_p1.skill_id = ""
			draft_p1.skill_params = {}
		if _try_commit_phase_order(sel_p, 1, draft_p1, had_p1_move_a) and _is_armed_pass_skill():
			clear_armed_skill()
		return

	if _is_armed_pass_skill() and (sel_p.has_ball or not match_state.ball.is_owned()):
		var had_p1_move_s: bool = (p1 != null and p1.has_movement())
		draft_p1.waypoints.clear()
		var pass_cell: Vector2 = Vector2(PitchViewScript.snap_sim_to_cell(sim_pos))
		var use_high_empty_1: bool = high_pass_mode and (armed_skill_id == "lancamento_cirurgico" or armed_skill_id == "lancamento_teleguiado")
		draft_p1.action_type = SimConstantsScript.ActionType.PASS_HIGH if use_high_empty_1 else SimConstantsScript.ActionType.PASS_LOW
		draft_p1.action_target = pass_cell
		draft_p1.target_player_id = -1
		draft_p1.skill_id = armed_skill_id
		draft_p1.skill_params = {"curve_side": skill_curve_side} if armed_skill_id == "passe_de_trivela" else {}
		if _try_commit_phase_order(sel_p, 1, draft_p1, had_p1_move_s):
			clear_armed_skill()
		return

	# Empty pitch cell -> simplified single-segment Phase 1 movement (cancels prior actions & Stage 2)
	var snapped_wp: Vector2 = Vector2(PitchViewScript.snap_sim_to_cell(sim_pos))
	draft_p1.action_type = SimConstantsScript.ActionType.NONE
	draft_p1.action_target = Vector2.ZERO
	draft_p1.target_player_id = -1
	if _is_ball_action_skill(draft_p1.skill_id):
		draft_p1.skill_id = ""
		draft_p1.skill_params = {}
	draft_p1.waypoints.clear()
	draft_p1.waypoints.append(snapped_wp)
	_try_commit_phase_order(sel_p, 1, draft_p1, true)


func handle_secondary_click(
	sim_pos: Vector2,
	picked_ally_override: PlayerStateScript = null,
	picked_opp_override: PlayerStateScript = null
) -> void:
	if match_state == null or selected_player_id < 0:
		return

	var aiming_goal: bool = _is_aiming_at_opposing_goal(sim_pos)
	if not PitchViewScript.is_inside_pitch(sim_pos) and not aiming_goal and picked_ally_override == null and picked_opp_override == null:
		return

	var sel_p: PlayerStateScript = match_state.get_player(selected_player_id)
	if sel_p == null or sel_p.team_id != controlled_team_id:
		return

	if armed_skill_id == "antecipacao" or armed_skill_id == "marcacao_cerrada" or armed_skill_id == "espelhamento":
		if _handle_wave3_aim_click(sel_p, 2, sim_pos, picked_opp_override):
			return

	var p2: PhaseOrderScript = current_orders.get_phase2(sel_p.player_id)
	var draft_p2: PhaseOrderScript = p2.clone() as PhaseOrderScript if p2 != null else PhaseOrderScript.new()
	draft_p2.phase_index = 2

	if slide_tackle_armed:
		var target_pos_2: Vector2 = picked_opp_override.position if picked_opp_override != null else sim_pos
		var snapped_st: Vector2 = Vector2(PitchViewScript.snap_sim_to_cell(target_pos_2))
		draft_p2.waypoints.clear()
		draft_p2.waypoints.append(snapped_st)
		draft_p2.action_type = SimConstantsScript.ActionType.SLIDE_TACKLE
		draft_p2.action_target = snapped_st
		draft_p2.target_player_id = -1
		if _try_commit_phase_order(sel_p, 2, draft_p2):
			set_slide_tackle_armed(false)
		return

	if aiming_goal:
		draft_p2.waypoints.clear()
		draft_p2.action_type = SimConstantsScript.ActionType.SHOOT
		draft_p2.action_target = _clamp_goal_aim(sim_pos)
		draft_p2.target_player_id = -1
		if not armed_skill_id.is_empty():
			draft_p2.skill_id = armed_skill_id
			if armed_skill_id == "chute_colocado":
				draft_p2.skill_params = {"curve_side": skill_curve_side}
			else:
				draft_p2.skill_params = {}
		elif _is_direct_pass_receiver_in_p1(sel_p):
			if sel_p.equipped_skills.has("voleio") and sel_p.is_skill_available("voleio", match_state.turn_number):
				draft_p2.skill_id = "voleio"
				draft_p2.skill_params = {}
			else:
				_reject(CoreSimScript.ERR_VOLEIO_REQUIRED, "Phase 2 shot after direct pass requires ready Voleio skill.")
				return
		elif not _is_ball_action_skill(draft_p2.skill_id):
			draft_p2.skill_id = ""
			draft_p2.skill_params = {}
		if _try_commit_phase_order(sel_p, 2, draft_p2):
			clear_armed_skill()
		return

	var clicked_ally: PlayerStateScript = picked_ally_override if picked_ally_override != null else _find_ally_near(sim_pos)
	if clicked_ally != null and clicked_ally.player_id != sel_p.player_id:
		draft_p2.waypoints.clear()
		var use_high_2: bool = high_pass_mode and armed_skill_id != "passe_de_trivela" and armed_skill_id != "passe_em_profundidade" and armed_skill_id != "toca_e_passa"
		draft_p2.action_type = SimConstantsScript.ActionType.PASS_HIGH if use_high_2 else SimConstantsScript.ActionType.PASS_LOW
		draft_p2.action_target = clicked_ally.position
		draft_p2.target_player_id = clicked_ally.player_id
		if _is_armed_pass_skill():
			draft_p2.skill_id = armed_skill_id
			draft_p2.skill_params = {"curve_side": skill_curve_side} if armed_skill_id == "passe_de_trivela" else {}
		elif not _is_ball_action_skill(draft_p2.skill_id):
			draft_p2.skill_id = ""
			draft_p2.skill_params = {}
		if _try_commit_phase_order(sel_p, 2, draft_p2) and _is_armed_pass_skill():
			clear_armed_skill()
		return

	if _is_armed_pass_skill():
		draft_p2.waypoints.clear()
		var pass_cell_2: Vector2 = Vector2(PitchViewScript.snap_sim_to_cell(sim_pos))
		var use_high_empty_2: bool = high_pass_mode and (armed_skill_id == "lancamento_cirurgico" or armed_skill_id == "lancamento_teleguiado" or armed_skill_id == "reposicao_relampago")
		draft_p2.action_type = SimConstantsScript.ActionType.PASS_HIGH if use_high_empty_2 else SimConstantsScript.ActionType.PASS_LOW
		draft_p2.action_target = pass_cell_2
		draft_p2.target_player_id = -1
		draft_p2.skill_id = armed_skill_id
		draft_p2.skill_params = {"curve_side": skill_curve_side} if armed_skill_id == "passe_de_trivela" else {}
		if _try_commit_phase_order(sel_p, 2, draft_p2):
			clear_armed_skill()
		return

	# Empty pitch cell -> Phase 2 single movement segment (cancels prior Phase 2 ball action)
	var snapped_wp: Vector2 = Vector2(PitchViewScript.snap_sim_to_cell(sim_pos))
	draft_p2.action_type = SimConstantsScript.ActionType.NONE
	draft_p2.action_target = Vector2.ZERO
	draft_p2.target_player_id = -1
	if _is_ball_action_skill(draft_p2.skill_id):
		draft_p2.skill_id = ""
		draft_p2.skill_params = {}
	draft_p2.waypoints.clear()
	draft_p2.waypoints.append(snapped_wp)
	_try_commit_phase_order(sel_p, 2, draft_p2)


func undo_last_order() -> bool:
	var target_pid: int = selected_player_id if selected_player_id >= 0 else _last_edited_player_id
	if target_pid < 0 or not can_control_player(target_pid):
		return false

	# Always undo Phase 2 before Phase 1
	var p2: PhaseOrderScript = current_orders.get_phase2(target_pid)
	if p2 != null:
		if p2.has_ball_action() and p2.has_movement():
			var trimmed_p2: PhaseOrderScript = p2.clone() as PhaseOrderScript
			trimmed_p2.action_type = SimConstantsScript.ActionType.NONE
			trimmed_p2.action_target = Vector2.ZERO
			trimmed_p2.target_player_id = -1
			current_orders.set_phase2(target_pid, trimmed_p2)
		else:
			current_orders.set_phase2(target_pid, null)
		local_draft_changed.emit(target_pid, current_orders.get_phase1(target_pid), current_orders.get_phase2(target_pid))
		orders_changed.emit(current_orders)
		return true

	var p1: PhaseOrderScript = current_orders.get_phase1(target_pid)
	if p1 != null:
		if p1.has_ball_action() and p1.has_movement():
			var trimmed_p1: PhaseOrderScript = p1.clone() as PhaseOrderScript
			trimmed_p1.action_type = SimConstantsScript.ActionType.NONE
			trimmed_p1.action_target = Vector2.ZERO
			trimmed_p1.target_player_id = -1
			current_orders.set_phase1(target_pid, trimmed_p1)
		elif p1.waypoints.size() > 1:
			var pop_p1: PhaseOrderScript = p1.clone() as PhaseOrderScript
			pop_p1.waypoints.remove_at(pop_p1.waypoints.size() - 1)
			current_orders.set_phase1(target_pid, pop_p1)
		else:
			current_orders.set_phase1(target_pid, null)
		_cleanup_orphaned_chained_phase2_in(current_orders)
		local_draft_changed.emit(target_pid, current_orders.get_phase1(target_pid), current_orders.get_phase2(target_pid))
		orders_changed.emit(current_orders)
		return true

	return false


func handle_cancel_or_clear(now_sec: float = -1.0) -> void:
	var t_now: float = now_sec if now_sec >= 0.0 else float(Time.get_ticks_msec()) * 0.001

	if is_dragging():
		cancel_drag()
		return

	if pass_aim_armed:
		set_pass_aim_armed(false)
		return

	if slide_tackle_armed:
		set_slide_tackle_armed(false)
		return

	if not armed_skill_id.is_empty():
		clear_armed_skill()
		return

	if selected_player_id >= 0:
		_last_cleared_player_id = selected_player_id
		_last_clear_time_sec = t_now
		selected_player_id = -1
		if pitch_view != null:
			pitch_view.set_selected_player(-1)
		player_selected.emit(-1)
		return

	# Double Esc / X within window -> clear all orders of last cleared athlete
	if _last_cleared_player_id >= 0 and (t_now - _last_clear_time_sec) <= DOUBLE_CLEAR_WINDOW_SEC:
		current_orders.clear_player(_last_cleared_player_id)
		_last_cleared_player_id = -1
		_cleanup_orphaned_chained_phase2_in(current_orders)
		orders_changed.emit(current_orders)


func clear_selected_player_orders() -> bool:
	if selected_player_id < 0 or not can_control_player(selected_player_id):
		return false
	var cleared_pid: int = selected_player_id
	current_orders.clear_player(cleared_pid)
	clear_armed_skill()
	set_slide_tackle_armed(false)
	_cleanup_orphaned_chained_phase2_in(current_orders)
	local_draft_changed.emit(cleared_pid, null, null)
	orders_changed.emit(current_orders)
	return true


func confirm_turn() -> bool:
	if match_state == null:
		return false
	var validate_orders: TurnOrdersScript = get_merged_team_orders() if coop_mode_enabled else current_orders
	var val: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(match_state, validate_orders)
	if not val.is_valid:
		var code: String = val.error_codes[0] if not val.error_codes.is_empty() else "ERR_INVALID_ORDERS"
		var msg: String = val.errors[0] if not val.errors.is_empty() else "Invalid turn orders."
		_reject(code, msg)
		return false
	turn_confirmed.emit(current_orders)
	return true


# ------------------------------------------------------------------------------
# Internal Validation & Hit-Testing Helpers
# ------------------------------------------------------------------------------
func _cleanup_orphaned_chained_phase2_in(orders_obj: TurnOrdersScript) -> void:
	if match_state == null or orders_obj == null:
		return
	var carrier: PlayerStateScript = _find_controlled_ball_carrier_in(match_state, controlled_team_id)
	var active_recv: PlayerStateScript = _find_registered_pass_receiver_in(match_state, orders_obj, controlled_team_id)
	for mate: PlayerStateScript in match_state.get_team_players(controlled_team_id):
		if mate == null or mate == carrier or mate == active_recv or mate.is_goalkeeper():
			continue
		var p2_ord: PhaseOrderScript = orders_obj.get_phase2(mate.player_id)
		if p2_ord != null and p2_ord.has_ball_action():
			orders_obj.set_phase2(mate.player_id, null)


func _try_commit_phase_order(
	sel_p: PlayerStateScript,
	phase_idx: int,
	candidate: PhaseOrderScript,
	clear_phase2: bool = false
) -> bool:
	if not can_control_player(sel_p.player_id):
		_reject("ERR_NOT_ATHLETE_OWNER", "Este atleta pertence a um colega de equipe.")
		return false
	var temp_orders: TurnOrdersScript = get_merged_team_orders() if coop_mode_enabled else _clone_turn_orders(current_orders)
	if phase_idx == 1:
		temp_orders.set_phase1(sel_p.player_id, candidate)
		if clear_phase2:
			temp_orders.set_phase2(sel_p.player_id, null)
		_cleanup_orphaned_chained_phase2_in(temp_orders)
	else:
		temp_orders.set_phase2(sel_p.player_id, candidate)

	var val: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(match_state, temp_orders)
	if not val.is_valid:
		var code: String = val.error_codes[0] if not val.error_codes.is_empty() else "ERR_INVALID_ORDER"
		var msg: String = val.errors[0] if not val.errors.is_empty() else "Order violates match rules."
		_reject(code, msg)
		return false

	if phase_idx == 1:
		current_orders.set_phase1(sel_p.player_id, candidate)
		if clear_phase2:
			current_orders.set_phase2(sel_p.player_id, null)
		_cleanup_orphaned_chained_phase2_in(current_orders)
	else:
		current_orders.set_phase2(sel_p.player_id, candidate)
	_last_edited_player_id = sel_p.player_id
	local_draft_changed.emit(sel_p.player_id, current_orders.get_phase1(sel_p.player_id), current_orders.get_phase2(sel_p.player_id))
	orders_changed.emit(current_orders)
	return true


static func _is_ball_action_skill(skill_id: String) -> bool:
	return (
		skill_id == "chute_colocado"
		or skill_id == "cavadinha"
		or skill_id == "bombeta"
		or skill_id == "voleio"
		or skill_id == "passe_de_trivela"
		or skill_id == "passe_em_profundidade"
		or skill_id == "lancamento_cirurgico"
		or skill_id == "toca_e_passa"
		or skill_id == "reposicao_relampago"
		or skill_id == "lancamento_teleguiado"
	)


func _clone_turn_orders(src: TurnOrdersScript) -> TurnOrdersScript:
	var copy: TurnOrdersScript = TurnOrdersScript.new()
	copy.team_id = src.team_id
	copy.turn_number = src.turn_number
	for k: Variant in src.phase1_orders.keys():
		var po1: PhaseOrderScript = src.phase1_orders[k] as PhaseOrderScript
		if po1 != null:
			copy.set_phase1(int(k), po1.clone() as PhaseOrderScript)
	for k2: Variant in src.phase2_orders.keys():
		var po2: PhaseOrderScript = src.phase2_orders[k2] as PhaseOrderScript
		if po2 != null:
			copy.set_phase2(int(k2), po2.clone() as PhaseOrderScript)
	return copy


func _find_ally_near(sim_pos: Vector2) -> PlayerStateScript:
	if match_state == null:
		return null
	var best: PlayerStateScript = null
	var best_d: float = PICK_PLAYER_RADIUS
	for p: PlayerStateScript in match_state.get_team_players(controlled_team_id):
		var d: float = p.position.distance_to(sim_pos)
		if d <= best_d:
			best_d = d
			best = p
	return best


func _can_selected_pass_to(ally: PlayerStateScript) -> bool:
	if ally == null or match_state == null or selected_player_id < 0:
		return false
	if ally.player_id == selected_player_id:
		return false
	var sel_p: PlayerStateScript = match_state.get_player(selected_player_id)
	if sel_p == null:
		return false
	return sel_p.has_ball or not match_state.ball.is_owned()


func _is_aiming_at_opposing_goal(sim_pos: Vector2) -> bool:
	var eps: float = SimConstantsScript.EPSILON
	if sim_pos.y < SimConstantsScript.GOAL_MIN_Y - eps or sim_pos.y > SimConstantsScript.GOAL_MAX_Y + eps:
		return false
	if controlled_team_id == SimConstantsScript.TeamSide.LEFT:
		return sim_pos.x >= SimConstantsScript.GOAL_RIGHT_X - 0.55 and sim_pos.x <= SimConstantsScript.GOAL_RIGHT_X + 1.5
	return sim_pos.x <= SimConstantsScript.GOAL_LEFT_X + 0.55 and sim_pos.x >= SimConstantsScript.GOAL_LEFT_X - 1.5


func _clamp_goal_aim(sim_pos: Vector2) -> Vector2:
	var goal_x: float = SimConstantsScript.GOAL_RIGHT_X if controlled_team_id == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.GOAL_LEFT_X
	var goal_y: float = clampf(sim_pos.y, SimConstantsScript.GOAL_MIN_Y, SimConstantsScript.GOAL_MAX_Y)
	return Vector2(goal_x, goal_y)


func _is_armed_pass_skill() -> bool:
	return (
		armed_skill_id == "lancamento_cirurgico"
		or armed_skill_id == "passe_de_trivela"
		or armed_skill_id == "passe_em_profundidade"
		or armed_skill_id == "toca_e_passa"
		or armed_skill_id == "reposicao_relampago"
		or armed_skill_id == "lancamento_teleguiado"
	)


func _is_direct_pass_receiver_in_p1(sel_p: PlayerStateScript) -> bool:
	if match_state == null or sel_p == null or sel_p.has_ball or not match_state.ball.is_owned():
		return false
	var check_orders: TurnOrdersScript = get_merged_team_orders() if coop_mode_enabled else current_orders
	for mate: PlayerStateScript in match_state.get_team_players(controlled_team_id):
		if mate.player_id == sel_p.player_id:
			continue
		var mate_p1: PhaseOrderScript = check_orders.get_phase1(mate.player_id)
		if mate_p1 == null:
			continue
		if (
			(mate_p1.action_type == SimConstantsScript.ActionType.PASS_LOW or mate_p1.action_type == SimConstantsScript.ActionType.PASS_HIGH)
			and (mate_p1.target_player_id == sel_p.player_id or mate_p1.target_player_id < 0)
		):
			return true
	return false


func _find_opponent_near(sim_pos: Vector2) -> PlayerStateScript:
	if match_state == null:
		return null
	var best: PlayerStateScript = null
	var best_d: float = PICK_PLAYER_RADIUS
	for p: PlayerStateScript in match_state.get_team_players(1 - controlled_team_id):
		var d: float = p.position.distance_to(sim_pos)
		if d <= best_d:
			best_d = d
			best = p
	return best


func _handle_wave3_aim_click(
	sel_p: PlayerStateScript,
	phase_idx: int,
	sim_pos: Vector2,
	picked_opp_override: PlayerStateScript = null
) -> bool:
	if armed_skill_id == "antecipacao":
		if _antecipacao_pending_start == null:
			_antecipacao_pending_start = sim_pos
			skill_armed_changed.emit(armed_skill_id, skill_curve_side)
			return true
		var seg_start: Vector2 = _antecipacao_pending_start as Vector2
		var seg_end: Vector2 = sim_pos
		_antecipacao_pending_start = null
		var draft_ant: PhaseOrderScript = PhaseOrderScript.new()
		draft_ant.phase_index = phase_idx
		draft_ant.action_type = SimConstantsScript.ActionType.NONE
		draft_ant.skill_id = "antecipacao"
		draft_ant.skill_params = {"seg_start": seg_start, "seg_end": seg_end}
		if _try_commit_phase_order(sel_p, phase_idx, draft_ant):
			clear_armed_skill()
		else:
			skill_armed_changed.emit(armed_skill_id, skill_curve_side)
		return true

	if armed_skill_id == "marcacao_cerrada" or armed_skill_id == "espelhamento":
		var opp: PlayerStateScript = picked_opp_override if picked_opp_override != null else _find_opponent_near(sim_pos)
		if opp == null:
			var req_code: String = SkillEngineScript.ERR_ESPELHAMENTO_REQUIRES_OPPONENT if armed_skill_id == "espelhamento" else SkillEngineScript.ERR_MARCACAO_REQUIRES_OPPONENT
			_reject(req_code, "Click an opposing athlete.")
			return true
		var cur_ord: PhaseOrderScript = current_orders.get_phase1(sel_p.player_id) if phase_idx == 1 else current_orders.get_phase2(sel_p.player_id)
		var draft_mark: PhaseOrderScript = cur_ord.clone() as PhaseOrderScript if cur_ord != null else PhaseOrderScript.new()
		draft_mark.phase_index = phase_idx
		if armed_skill_id == "espelhamento":
			draft_mark.action_type = SimConstantsScript.ActionType.NONE
			draft_mark.waypoints.clear()
		draft_mark.skill_id = armed_skill_id
		draft_mark.target_player_id = opp.player_id
		draft_mark.skill_params = {"target_player_id": opp.player_id}
		if _try_commit_phase_order(sel_p, phase_idx, draft_mark):
			clear_armed_skill()
		return true

	return false


func _reject(code: String, message: String) -> void:
	input_rejected.emit(code, message)


# ------------------------------------------------------------------------------
# Interactive Tactile Handles (Shared by InputController & TacticalOverlays)
# ------------------------------------------------------------------------------
static func _clamp_handle_pos(pos: Vector2) -> Vector2:
	return Vector2(
		clampf(pos.x, SimConstantsScript.FIELD_MIN_X + 0.25, SimConstantsScript.FIELD_MAX_X - 0.25),
		clampf(pos.y, SimConstantsScript.FIELD_MIN_Y + 0.25, SimConstantsScript.FIELD_MAX_Y - 0.25)
	)


static func _ball_handle_pos(base_pos: Vector2, dir_hint: Vector2, team_id: int) -> Vector2:
	var dir: Vector2 = dir_hint.normalized() if dir_hint.length_squared() > 1e-6 else (
		Vector2.RIGHT if team_id == SimConstantsScript.TeamSide.LEFT else Vector2.LEFT
	)
	return _clamp_handle_pos(base_pos + dir * BALL_HANDLE_OFFSET)


static func _get_total_mov_budget_for(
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


static func _find_controlled_ball_carrier_in(
	state: MatchStateScript,
	team_id: int
) -> PlayerStateScript:
	if state == null:
		return null
	var team_players: Array[PlayerStateScript] = state.get_team_players(team_id)
	if state.ball.is_owned():
		var owner: PlayerStateScript = state.get_player(state.ball.owner_id)
		if owner != null and owner.team_id == team_id:
			return owner
		for p: PlayerStateScript in team_players:
			if p != null and p.has_ball:
				return p
		return null

	var best: PlayerStateScript = null
	var best_d: float = INF
	for p: PlayerStateScript in team_players:
		if p == null:
			continue
		var d: float = p.position.distance_to(state.ball.position)
		if d < best_d:
			best_d = d
			best = p
	return best


static func _find_registered_pass_receiver_in(
	state: MatchStateScript,
	orders: TurnOrdersScript,
	team_id: int
) -> PlayerStateScript:
	if state == null or orders == null:
		return null
	var team_players: Array[PlayerStateScript] = state.get_team_players(team_id)
	var ordered_candidates: Array[PlayerStateScript] = []
	for p: PlayerStateScript in team_players:
		if p != null and p.has_ball:
			ordered_candidates.append(p)
	for p: PlayerStateScript in team_players:
		if p != null and not p.has_ball:
			ordered_candidates.append(p)

	for passer: PlayerStateScript in ordered_candidates:
		var p1: PhaseOrderScript = orders.get_phase1(passer.player_id)
		if p1 == null:
			continue
		if p1.action_type != SimConstantsScript.ActionType.PASS_LOW and p1.action_type != SimConstantsScript.ActionType.PASS_HIGH:
			continue
		if p1.target_player_id >= 0:
			var direct_recv: PlayerStateScript = state.get_player(p1.target_player_id)
			if direct_recv != null and direct_recv.team_id == team_id and direct_recv.player_id != passer.player_id:
				return direct_recv

		var best_recv: PlayerStateScript = null
		var best_dist: float = 0.85
		for mate: PlayerStateScript in team_players:
			if mate == null or mate.player_id == passer.player_id:
				continue
			var mate_p1: PhaseOrderScript = orders.get_phase1(mate.player_id)
			var mate_end1: Vector2 = mate_p1.get_end_position(mate.position) if mate_p1 != null else mate.position
			var d: float = minf(p1.action_target.distance_to(mate.position), p1.action_target.distance_to(mate_end1))
			if d <= best_dist:
				best_dist = d
				best_recv = mate
		if best_recv != null:
			return best_recv

	return null


static func compute_interactive_handles(
	state: MatchStateScript,
	orders: TurnOrdersScript,
	selected_pid: int,
	team_id: int,
	owned_ids_filter: Dictionary = {}
) -> Array[Dictionary]:
	var handles: Array[Dictionary] = []
	if state == null:
		return handles

	var team_players: Array[PlayerStateScript] = state.get_team_players(team_id)

	# 1. Committed movement destination handles only (Stage 2 via RMB/Shift+LMB drag; passes via double-click)
	for p: PlayerStateScript in team_players:
		if p == null:
			continue
		if not owned_ids_filter.is_empty() and not owned_ids_filter.has(p.player_id):
			continue
		var p1: PhaseOrderScript = orders.get_phase1(p.player_id) if orders != null else null
		var p2: PhaseOrderScript = orders.get_phase2(p.player_id) if orders != null else null
		var end1: Vector2 = p1.get_end_position(p.position) if p1 != null else p.position

		if p1 != null and p1.has_movement():
			handles.append({
				"kind": "p1_dest",
				"player_id": p.player_id,
				"phase": 1,
				"pos": p1.waypoints[p1.waypoints.size() - 1],
				"origin": p.position,
				"height": 0.08,
				"priority": 1,
			})

		if p2 != null and p2.has_movement():
			handles.append({
				"kind": "p2_dest",
				"player_id": p.player_id,
				"phase": 2,
				"pos": p2.waypoints[p2.waypoints.size() - 1],
				"origin": end1,
				"height": 0.08,
				"priority": 2,
			})

	return handles


func get_interactive_handles() -> Array[Dictionary]:
	return compute_interactive_handles(match_state, current_orders, selected_player_id, controlled_team_id, owned_player_ids if coop_mode_enabled else {})


func _find_handle_near_sim(sim_pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_prio: int = -999999
	var best_dist: float = HANDLE_PICK_RADIUS
	for h: Dictionary in get_interactive_handles():
		var h_pos: Vector2 = h.get("pos", Vector2.ZERO) as Vector2
		var d: float = h_pos.distance_to(sim_pos)
		if d <= HANDLE_PICK_RADIUS:
			var prio: int = int(h.get("priority", 0))
			if prio > best_prio or (prio == best_prio and d < best_dist):
				best_prio = prio
				best_dist = d
				best = h
	return best


# ------------------------------------------------------------------------------
# Direct-Manipulation Click-and-Drag State Machine (TableTop Soccer + 2 Stages)
# ------------------------------------------------------------------------------
func begin_drag_at(
	sim_pos: Vector2,
	is_secondary: bool,
	picked_ally_override: PlayerStateScript = null,
	picked_opp_override: PlayerStateScript = null,
	screen_pos: Vector2 = Vector2(-1.0, -1.0),
	is_shift_secondary: bool = false
) -> bool:
	if match_state == null:
		return false

	if slide_tackle_armed or armed_skill_id == "antecipacao" or armed_skill_id == "marcacao_cerrada" or armed_skill_id == "espelhamento":
		if is_secondary:
			handle_secondary_click(sim_pos, picked_ally_override, picked_opp_override)
		else:
			handle_primary_click(sim_pos, picked_ally_override, picked_opp_override)
		return true

	var clicked_ally: PlayerStateScript = picked_ally_override if picked_ally_override != null else _find_ally_near(sim_pos)
	var handles: Array[Dictionary] = get_interactive_handles()
	var picked_handle: Dictionary = {}
	if screen_pos.x >= 0.0 and camera_rig != null:
		picked_handle = camera_rig.pick_handle_from_screen(screen_pos, handles)
	else:
		picked_handle = _find_handle_near_sim(sim_pos)

	if not is_secondary:
		if not picked_handle.is_empty():
			var h_kind: String = str(picked_handle.get("kind", ""))
			var h_pid: int = int(picked_handle.get("player_id", -1))
			var h_phase: int = int(picked_handle.get("phase", 1))
			var hp: PlayerStateScript = match_state.get_player(h_pid)
			if hp != null and hp.team_id == controlled_team_id:
				if selected_player_id != h_pid:
					select_player(h_pid)
				_drag_is_secondary = false
				_drag_player_id = h_pid
				_drag_press_ally = null
				_drag_press_sim = sim_pos
				_drag_origin_sim = picked_handle.get("origin", hp.position) as Vector2
				_drag_from_double_click = false
				_drag_immediate_p1_ball = false
				_drag_cancel_p2_move_for_ball = false
				_drag_press_handle_kind = h_kind
				if h_kind == "p2_dest":
					_drag_mode = DragMode.DRAG_MOVE_P2
					var cur_p2: PhaseOrderScript = current_orders.get_phase2(h_pid)
					_drag_editing_existing = (cur_p2 != null and cur_p2.has_movement())
					_drag_moved = false
				else:
					_drag_mode = DragMode.DRAG_MOVE_P1
					_drag_editing_existing = true
					_drag_moved = false
				_drag_last_sim_pos = sim_pos
				_drag_last_hovered_ally = clicked_ally
				return true

		if clicked_ally != null:
			if coop_mode_enabled and not can_control_player(clicked_ally.player_id):
				_reject("ERR_NOT_ATHLETE_OWNER", "Este atleta pertence a um colega de equipe.")
				return true
			_drag_mode = DragMode.DRAG_MOVE_P1
			_drag_is_secondary = false
			_drag_player_id = clicked_ally.player_id
			_drag_press_ally = clicked_ally
			_drag_origin_sim = clicked_ally.position
			_drag_press_sim = sim_pos
			_drag_moved = false
			_drag_from_double_click = false
			_drag_press_handle_kind = ""
			var existing_p1: PhaseOrderScript = current_orders.get_phase1(clicked_ally.player_id)
			_drag_editing_existing = (existing_p1 != null and existing_p1.has_movement())
			_drag_last_sim_pos = sim_pos
			_drag_last_hovered_ally = clicked_ally
			return true

		clear_selection()
		return true

	# Secondary press: RMB on handle/ally or Shift+LMB -> Stage 2 drag; RMB on empty pitch -> Camera Pan
	var sec_pid: int = -1
	var sec_handle_kind: String = str(picked_handle.get("kind", ""))
	if not picked_handle.is_empty():
		sec_pid = int(picked_handle.get("player_id", -1))
	elif clicked_ally != null:
		sec_pid = clicked_ally.player_id
	elif is_shift_secondary and selected_player_id >= 0:
		sec_pid = selected_player_id

	if sec_pid >= 0:
		var sel_p2: PlayerStateScript = match_state.get_player(sec_pid)
		if sel_p2 != null and sel_p2.team_id == controlled_team_id:
			if coop_mode_enabled and not can_control_player(sec_pid):
				_reject("ERR_NOT_ATHLETE_OWNER", "Este atleta pertence a um colega de equipe.")
				return true
			if selected_player_id != sec_pid:
				select_player(sec_pid)
			var p1_2: PhaseOrderScript = current_orders.get_phase1(sec_pid)
			var p2_2: PhaseOrderScript = current_orders.get_phase2(sec_pid)
			_drag_is_secondary = true
			_drag_player_id = sec_pid
			_drag_press_ally = clicked_ally
			_drag_press_sim = sim_pos
			_drag_moved = false
			_drag_from_double_click = false
			_drag_immediate_p1_ball = false
			_drag_cancel_p2_move_for_ball = false
			_drag_press_handle_kind = sec_handle_kind
			_drag_mode = DragMode.DRAG_MOVE_P2
			_drag_origin_sim = p1_2.get_end_position(sel_p2.position) if p1_2 != null else sel_p2.position
			_drag_editing_existing = (p2_2 != null and p2_2.has_movement())
			_drag_last_sim_pos = sim_pos
			_drag_last_hovered_ally = clicked_ally
			return true

	if camera_rig != null and not camera_rig.is_cinematic_mode():
		_drag_mode = DragMode.CAMERA_PAN
		_drag_is_secondary = true
		var pan_pt: Vector2 = screen_pos if screen_pos.x >= 0.0 else sim_pos
		camera_rig.begin_pan(pan_pt, MOUSE_BUTTON_RIGHT)
		return true

	return false


func begin_ball_double_click_drag(
	sim_pos: Vector2,
	picked_ally_override: PlayerStateScript = null,
	is_secondary: bool = false
) -> bool:
	if match_state == null:
		return false
	cancel_drag()

	var actor: PlayerStateScript = null
	var target_phase: int = 1
	if is_secondary:
		target_phase = 2
		actor = find_registered_pass_receiver()
		if actor == null:
			actor = _find_controlled_ball_carrier()
	else:
		actor = _find_controlled_ball_carrier()

	if actor == null:
		return false
	if coop_mode_enabled and not can_control_player(actor.player_id):
		_reject("ERR_NOT_ATHLETE_OWNER", "Este atleta pertence a um colega de equipe.")
		return false

	if selected_player_id != actor.player_id:
		select_player(actor.player_id)
	set_slide_tackle_armed(false)

	var p1: PhaseOrderScript = current_orders.get_phase1(actor.player_id)
	var end1: Vector2 = p1.get_end_position(actor.position) if p1 != null else actor.position
	var p2: PhaseOrderScript = current_orders.get_phase2(actor.player_id)
	var origin: Vector2 = actor.position
	var existing_ball: bool = (p1 != null and p1.has_ball_action())
	var immediate_p1: bool = (target_phase == 1)
	var cancel_p2_move: bool = false
	if target_phase == 2:
		origin = end1
		cancel_p2_move = true
		existing_ball = (p2 != null and p2.has_ball_action())

	_drag_mode = DragMode.DRAG_BALL_P2 if target_phase == 2 else DragMode.DRAG_BALL_P1
	_drag_is_secondary = is_secondary
	_drag_player_id = actor.player_id
	_drag_origin_sim = origin
	_drag_press_sim = sim_pos
	_drag_moved = false
	_drag_press_ally = null
	_drag_editing_existing = existing_ball
	_drag_from_double_click = true
	_drag_immediate_p1_ball = immediate_p1
	_drag_cancel_p2_move_for_ball = cancel_p2_move

	var hov: PlayerStateScript = picked_ally_override if picked_ally_override != null else _find_ally_near(sim_pos)
	_drag_last_sim_pos = sim_pos
	_drag_last_hovered_ally = hov
	_emit_drag_preview(sim_pos, hov)
	return true


func handle_double_click_at(
	sim_pos: Vector2,
	picked_ally_override: PlayerStateScript = null,
	_picked_opp_override: PlayerStateScript = null,
	is_secondary: bool = false
) -> bool:
	return begin_ball_double_click_drag(sim_pos, picked_ally_override, is_secondary)


func update_drag_at(
	sim_pos: Vector2,
	picked_ally_override: PlayerStateScript = null,
	_picked_opp_override: PlayerStateScript = null
) -> bool:
	if _drag_mode == DragMode.NONE:
		return false
	if _drag_mode == DragMode.CAMERA_PAN:
		if camera_rig != null:
			camera_rig.update_pan(sim_pos)
		return true
	if not _drag_moved and sim_pos.distance_to(_drag_press_sim) >= DRAG_THRESHOLD_CELLS:
		_drag_moved = true
		if _drag_player_id >= 0 and selected_player_id != _drag_player_id:
			select_player(_drag_player_id)
	var hovered_ally: PlayerStateScript = picked_ally_override if picked_ally_override != null else _find_ally_near(sim_pos)
	_drag_last_sim_pos = sim_pos
	_drag_last_hovered_ally = hovered_ally
	if _drag_moved or _drag_press_ally == null:
		_emit_drag_preview(sim_pos, hovered_ally)
	return true


func end_drag_at(
	sim_pos: Vector2,
	picked_ally_override: PlayerStateScript = null,
	_picked_opp_override: PlayerStateScript = null
) -> bool:
	if _drag_mode == DragMode.NONE:
		return false
	if _drag_mode == DragMode.CAMERA_PAN:
		cancel_drag()
		return true

	var mode_snap: int = _drag_mode
	var pid_snap: int = _drag_player_id
	var origin_snap: Vector2 = _drag_origin_sim
	var moved_snap: bool = _drag_moved or sim_pos.distance_to(_drag_press_sim) >= DRAG_THRESHOLD_CELLS
	var press_ally_snap: PlayerStateScript = _drag_press_ally
	var is_sec_snap: bool = _drag_is_secondary
	var from_dbl_snap: bool = _drag_from_double_click
	var immediate_p1_snap: bool = _drag_immediate_p1_ball
	var cancel_p2_move_snap: bool = _drag_cancel_p2_move_for_ball
	var press_handle_kind_snap: String = _drag_press_handle_kind

	var hovered_ally: PlayerStateScript = picked_ally_override if picked_ally_override != null else _find_ally_near(sim_pos)
	if moved_snap and pid_snap >= 0 and selected_player_id != pid_snap:
		select_player(pid_snap)

	var preview: Dictionary = _compute_drag_preview(sim_pos, hovered_ally)
	cancel_drag()

	if from_dbl_snap and not moved_snap:
		var actor: PlayerStateScript = match_state.get_player(pid_snap) if match_state != null else null
		if actor != null:
			var dbl_phase: int = 2 if mode_snap == DragMode.DRAG_BALL_P2 else 1
			set_pass_aim_armed(true, dbl_phase, immediate_p1_snap, cancel_p2_move_snap)
			_drag_last_sim_pos = sim_pos
			_drag_last_hovered_ally = hovered_ally
			_emit_pass_aim_preview(actor, sim_pos, hovered_ally)
		return true

	if is_sec_snap and not moved_snap and press_handle_kind_snap == "p2_dest":
		if current_orders.get_phase2(pid_snap) != null:
			current_orders.set_phase2(pid_snap, null)
			orders_changed.emit(current_orders)
		return true

	if is_sec_snap and not moved_snap and press_handle_kind_snap == "p1_dest":
		# Keep Stage 1 intact so RMB double-click on p1_dest starts Stage 2 pass from end1
		return true

	if not is_sec_snap and not moved_snap and press_ally_snap != null:
		select_player(press_ally_snap.player_id)
		return true

	if is_sec_snap and not moved_snap and press_ally_snap != null and press_ally_snap.player_id == pid_snap:
		return true

	return _commit_drag_preview(mode_snap, pid_snap, origin_snap, preview, immediate_p1_snap, cancel_p2_move_snap)


func _find_controlled_ball_carrier() -> PlayerStateScript:
	return _find_controlled_ball_carrier_in(match_state, controlled_team_id)


func find_registered_pass_receiver() -> PlayerStateScript:
	return _find_registered_pass_receiver_in(match_state, current_orders, controlled_team_id)


func _commit_armed_pass_at(sim_pos: Vector2, picked_ally_override: PlayerStateScript) -> bool:
	if match_state == null or selected_player_id < 0:
		set_pass_aim_armed(false)
		return false
	var passer: PlayerStateScript = match_state.get_player(selected_player_id)
	if passer == null or passer.team_id != controlled_team_id:
		set_pass_aim_armed(false)
		return false
	var phase_idx: int = pass_aim_phase
	var cancel_prior: bool = true
	if _is_aiming_at_opposing_goal(sim_pos):
		var shot_ok: bool = _commit_shoot_order(passer, _clamp_goal_aim(sim_pos), phase_idx, cancel_prior)
		set_pass_aim_armed(false)
		return shot_ok

	var p1_p: PhaseOrderScript = current_orders.get_phase1(passer.player_id)
	var end1_p: Vector2 = p1_p.get_end_position(passer.position) if p1_p != null else passer.position
	var pass_origin: Vector2 = passer.position if phase_idx == 1 else end1_p
	var is_high_armed: bool = high_pass_mode and armed_skill_id != "passe_de_trivela" and armed_skill_id != "passe_em_profundidade" and armed_skill_id != "toca_e_passa"
	var max_pass_dist: float = passer.get_max_pass_distance(is_high_armed)

	var target_ally: PlayerStateScript = picked_ally_override if picked_ally_override != null else _find_ally_near(sim_pos)
	if target_ally != null and target_ally.player_id == passer.player_id:
		set_pass_aim_armed(false)
		return true
	if target_ally != null:
		var t_p1: PhaseOrderScript = current_orders.get_phase1(target_ally.player_id)
		var t_pos: Vector2 = t_p1.get_end_position(target_ally.position) if t_p1 != null else target_ally.position
		if pass_origin.distance_to(t_pos) <= max_pass_dist + SimConstantsScript.EPSILON:
			_commit_pass_order(passer, t_pos, target_ally.player_id, phase_idx, cancel_prior)
		else:
			var clamp_a: Dictionary = _clamp_cell_to_mov_budget(pass_origin, sim_pos, max_pass_dist)
			_commit_pass_order(passer, clamp_a["cell"] as Vector2, -1, phase_idx, cancel_prior)
		set_pass_aim_armed(false)
		return true
	if PitchViewScript.is_inside_pitch(sim_pos):
		var clamp_s: Dictionary = _clamp_cell_to_mov_budget(pass_origin, sim_pos, max_pass_dist)
		_commit_pass_order(passer, clamp_s["cell"] as Vector2, -1, phase_idx, cancel_prior)
		set_pass_aim_armed(false)
		return true
	set_pass_aim_armed(false)
	return false


func _commit_pass_order(
	passer: PlayerStateScript,
	target_pos: Vector2,
	target_pid: int,
	phase_idx: int = 1,
	_cancel_prior_movement: bool = true
) -> bool:
	var cur_ord: PhaseOrderScript = current_orders.get_phase1(passer.player_id) if phase_idx == 1 else current_orders.get_phase2(passer.player_id)
	var draft: PhaseOrderScript = cur_ord.clone() as PhaseOrderScript if cur_ord != null else PhaseOrderScript.new()
	draft.phase_index = phase_idx
	var should_clear_p2: bool = (phase_idx == 1 and cur_ord != null and cur_ord.has_movement())
	draft.waypoints.clear()
	var use_high: bool = high_pass_mode and armed_skill_id != "passe_de_trivela" and armed_skill_id != "passe_em_profundidade" and armed_skill_id != "toca_e_passa"
	draft.action_type = SimConstantsScript.ActionType.PASS_HIGH if use_high else SimConstantsScript.ActionType.PASS_LOW
	draft.action_target = target_pos
	draft.target_player_id = target_pid
	if _is_armed_pass_skill():
		draft.skill_id = armed_skill_id
		draft.skill_params = {"curve_side": skill_curve_side} if armed_skill_id == "passe_de_trivela" else {}
	elif not _is_ball_action_skill(draft.skill_id):
		draft.skill_id = ""
		draft.skill_params = {}
	var ok: bool = _try_commit_phase_order(passer, phase_idx, draft, should_clear_p2)
	if ok and _is_armed_pass_skill():
		clear_armed_skill()
	return ok


func _commit_shoot_order(
	shooter: PlayerStateScript,
	goal_pt: Vector2,
	phase_idx: int = 1,
	_cancel_prior_movement: bool = true
) -> bool:
	var cur_ord: PhaseOrderScript = current_orders.get_phase1(shooter.player_id) if phase_idx == 1 else current_orders.get_phase2(shooter.player_id)
	var draft: PhaseOrderScript = cur_ord.clone() as PhaseOrderScript if cur_ord != null else PhaseOrderScript.new()
	draft.phase_index = phase_idx
	var should_clear_p2: bool = (phase_idx == 1 and cur_ord != null and cur_ord.has_movement())
	draft.waypoints.clear()
	draft.action_type = SimConstantsScript.ActionType.SHOOT
	draft.action_target = goal_pt
	draft.target_player_id = -1
	if not armed_skill_id.is_empty():
		draft.skill_id = armed_skill_id
		draft.skill_params = {"curve_side": skill_curve_side} if armed_skill_id == "chute_colocado" else {}
	elif phase_idx == 2 and _is_direct_pass_receiver_in_p1(shooter):
		if shooter.equipped_skills.has("voleio") and shooter.is_skill_available("voleio", match_state.turn_number):
			draft.skill_id = "voleio"
			draft.skill_params = {}
		else:
			_reject(CoreSimScript.ERR_VOLEIO_REQUIRED, "Phase 2 shot after direct pass requires ready Voleio skill.")
			return false
	elif not _is_ball_action_skill(draft.skill_id):
		draft.skill_id = ""
		draft.skill_params = {}
	var ok: bool = _try_commit_phase_order(shooter, phase_idx, draft, should_clear_p2)
	if ok:
		clear_armed_skill()
	return ok


func _emit_drag_preview(sim_pos: Vector2, hovered_ally: PlayerStateScript) -> void:
	_drag_last_preview = _compute_drag_preview(sim_pos, hovered_ally)
	drag_preview_changed.emit(_drag_last_preview)


func _build_shoot_preview(
	p: PlayerStateScript,
	from_pos: Vector2,
	sim_pos: Vector2,
	phase_idx: int,
	max_pass_dist: float,
	is_high: bool
) -> Dictionary:
	var goal_pt: Vector2 = _clamp_goal_aim(sim_pos)
	var prob: Dictionary = MatchRulesScript.estimate_shot_goal_probability(
		match_state,
		p,
		from_pos,
		goal_pt,
		armed_skill_id,
		skill_curve_side
	)
	var goal_pct: int = int(prob.get("goal_chance_pct", 0))
	var fin_acc: float = float(prob.get("shot_accuracy", 0.0))
	var fin_pct: int = int(round(fin_acc * 100.0))
	var gk_lbl: String = str(prob.get("gk_outcome_label", ""))
	var opp_gk: PlayerStateScript = match_state.get_goalkeeper(1 - controlled_team_id) if match_state != null else null
	var preview: Dictionary = {
		"active": true,
		"kind": "shoot",
		"phase": phase_idx,
		"player_id": p.player_id,
		"from_pos": from_pos,
		"to_pos": goal_pt,
		"raw_pos": sim_pos,
		"clamped": false,
		"max_dist": max_pass_dist,
		"is_high_pass": is_high,
		"goal_chance": float(prob.get("goal_chance", 0.0)),
		"goal_chance_pct": goal_pct,
		"fin_accuracy": fin_acc,
		"block_pass_prob": float(prob.get("block_pass_prob", 1.0)),
		"gk_beat_prob": float(prob.get("gk_beat_prob", 1.0)),
		"gk_outcome_label": gk_lbl,
		"gk_will_reach": bool(prob.get("gk_will_reach", false)),
		"gk_dive_target": prob.get("gk_dive_target", goal_pt),
		"gk_dive_end_pos": prob.get("gk_dive_end_pos", goal_pt),
		"label": "CHUTE (Etapa %d) • GOL %d%% (Alvo %d%% | %s)" % [phase_idx, goal_pct, fin_pct, gk_lbl],
	}
	if opp_gk != null:
		preview["gk_pos"] = opp_gk.position
	return preview


func _compute_drag_preview(sim_pos: Vector2, hovered_ally: PlayerStateScript) -> Dictionary:
	if match_state == null or _drag_player_id < 0:
		return {"active": false}
	if _drag_mode == DragMode.NONE or _drag_mode == DragMode.CAMERA_PAN:
		return {"active": false}

	var p: PlayerStateScript = match_state.get_player(_drag_player_id)
	if p == null or p.team_id != controlled_team_id:
		return {"active": false}

	var is_ball_drag: bool = (_drag_mode == DragMode.DRAG_BALL_P1 or _drag_mode == DragMode.DRAG_BALL_P2)
	var phase_idx: int = 2 if (_drag_mode == DragMode.DRAG_MOVE_P2 or _drag_mode == DragMode.DRAG_BALL_P2) else 1

	if is_ball_drag:
		var is_high: bool = high_pass_mode and armed_skill_id != "passe_de_trivela" and armed_skill_id != "passe_em_profundidade" and armed_skill_id != "toca_e_passa"
		var max_pass_dist: float = p.get_max_pass_distance(is_high)

		if sim_pos.distance_to(_drag_origin_sim) < 0.45:
			return {
				"active": true,
				"kind": "cancel",
				"phase": phase_idx,
				"player_id": p.player_id,
				"from_pos": _drag_origin_sim,
				"to_pos": _drag_origin_sim,
				"clamped": false,
				"max_dist": max_pass_dist,
				"is_high_pass": is_high,
				"label": "Soltar para cancelar passe/chute",
			}

		if _is_aiming_at_opposing_goal(sim_pos):
			return _build_shoot_preview(p, _drag_origin_sim, sim_pos, phase_idx, max_pass_dist, is_high)

		var target_ally: PlayerStateScript = hovered_ally if hovered_ally != null else _find_ally_near(sim_pos)
		if target_ally != null and target_ally.player_id == p.player_id:
			target_ally = null
		var dest_pos: Vector2 = Vector2.ZERO
		var target_pid: int = -1
		var target_lbl: String = ""
		var clamped_pass: bool = false
		if target_ally != null:
			var mate_p1: PhaseOrderScript = current_orders.get_phase1(target_ally.player_id)
			var ally_pos: Vector2 = mate_p1.get_end_position(target_ally.position) if mate_p1 != null else target_ally.position
			if _drag_origin_sim.distance_to(ally_pos) <= max_pass_dist + SimConstantsScript.EPSILON:
				dest_pos = ally_pos
				target_pid = target_ally.player_id
				target_lbl = target_ally.player_name
			else:
				target_ally = null
		if target_ally == null:
			var clamp_p: Dictionary = _clamp_cell_to_mov_budget(_drag_origin_sim, sim_pos, max_pass_dist)
			dest_pos = clamp_p["cell"] as Vector2
			clamped_pass = bool(clamp_p["clamped"])
			target_lbl = "(%d, %d)" % [int(dest_pos.x), int(dest_pos.y)]
		var pass_dist: float = _drag_origin_sim.distance_to(dest_pos)
		var acc: float = AttributeFormulasScript.pass_exact_accuracy(p.pas, pass_dist, is_high)
		var disp_r: int = AttributeFormulasScript.pass_dispersion_radius(p.pas, pass_dist, is_high)
		var h_lbl: String = "ALTO" if is_high else "RASTEIRO"
		return {
			"active": true,
			"kind": "pass",
			"phase": phase_idx,
			"player_id": p.player_id,
			"target_player_id": target_pid,
			"target_name": target_ally.player_name if target_ally != null else "",
			"from_pos": _drag_origin_sim,
			"to_pos": dest_pos,
			"raw_pos": sim_pos,
			"clamped": clamped_pass,
			"dist": pass_dist,
			"max_dist": max_pass_dist,
			"is_high_pass": is_high,
			"exact_accuracy": acc,
			"dispersion_radius": disp_r,
			"label": "PASSE %s (Etapa %d) → %s • %d%%%s" % [h_lbl, phase_idx, target_lbl, int(round(acc * 100.0)), " (alcance máx)" if clamped_pass else ""],
		}

	# Movement drag (DRAG_MOVE_P1 or DRAG_MOVE_P2) — never converts to pass/shoot
	var max_seg_dist: float = _get_remaining_mov_for_phase(p, phase_idx)
	var clamp_res: Dictionary = _clamp_cell_to_mov_budget(_drag_origin_sim, sim_pos, max_seg_dist)
	var dest_cell: Vector2 = clamp_res["cell"] as Vector2
	var clamped: bool = bool(clamp_res["clamped"])
	if sim_pos.distance_to(_drag_origin_sim) < 0.55 or dest_cell.distance_to(_drag_origin_sim) <= SimConstantsScript.EPSILON:
		return {
			"active": true,
			"kind": "cancel",
			"phase": phase_idx,
			"player_id": p.player_id,
			"from_pos": _drag_origin_sim,
			"to_pos": _drag_origin_sim,
			"clamped": false,
			"max_dist": max_seg_dist,
			"label": "Soltar para cancelar Etapa %d" % phase_idx,
		}

	var seg_dist: float = _drag_origin_sim.distance_to(dest_cell)
	return {
		"active": true,
		"kind": "move",
		"phase": phase_idx,
		"player_id": p.player_id,
		"from_pos": _drag_origin_sim,
		"to_pos": dest_cell,
		"raw_pos": sim_pos,
		"clamped": clamped,
		"dist": seg_dist,
		"max_dist": max_seg_dist,
		"label": "Etapa %d • %.1f/%.1f MOV%s" % [phase_idx, seg_dist, max_seg_dist, " (máx)" if clamped else ""],
	}


func _commit_drag_preview(
	mode_snap: int,
	pid: int,
	origin_snap: Vector2,
	preview: Dictionary,
	immediate_p1_snap: bool = false,
	cancel_p2_move_snap: bool = false
) -> bool:
	if match_state == null or pid < 0 or not bool(preview.get("active", false)):
		return false
	var p: PlayerStateScript = match_state.get_player(pid)
	if p == null or p.team_id != controlled_team_id:
		return false

	var kind: String = str(preview.get("kind", ""))
	var phase_idx: int = int(preview.get("phase", 1))
	var cur_ord: PhaseOrderScript = current_orders.get_phase1(pid) if phase_idx == 1 else current_orders.get_phase2(pid)
	var draft: PhaseOrderScript = cur_ord.clone() as PhaseOrderScript if cur_ord != null else PhaseOrderScript.new()
	draft.phase_index = phase_idx

	if kind == "cancel":
		if mode_snap == DragMode.DRAG_BALL_P1 or mode_snap == DragMode.DRAG_BALL_P2:
			if cur_ord == null:
				return true
			if cur_ord.has_movement():
				var kept_move: PhaseOrderScript = cur_ord.clone() as PhaseOrderScript
				kept_move.action_type = SimConstantsScript.ActionType.NONE
				kept_move.action_target = Vector2.ZERO
				kept_move.target_player_id = -1
				if _is_ball_action_skill(kept_move.skill_id):
					kept_move.skill_id = ""
					kept_move.skill_params = {}
				if phase_idx == 1:
					current_orders.set_phase1(pid, kept_move)
				else:
					current_orders.set_phase2(pid, kept_move)
			else:
				if phase_idx == 1:
					current_orders.set_phase1(pid, null)
				else:
					current_orders.set_phase2(pid, null)
			if phase_idx == 1:
				_cleanup_orphaned_chained_phase2_in(current_orders)
			orders_changed.emit(current_orders)
			return true

		if cur_ord == null:
			return true
		if cur_ord.has_ball_action() and not cur_ord.is_slide_tackle():
			var kept_ball: PhaseOrderScript = cur_ord.clone() as PhaseOrderScript
			kept_ball.waypoints.clear()
			if phase_idx == 1:
				current_orders.set_phase1(pid, kept_ball)
			else:
				current_orders.set_phase2(pid, kept_ball)
		else:
			if phase_idx == 1:
				current_orders.set_phase1(pid, null)
				if cur_ord.has_movement():
					current_orders.set_phase2(pid, null)
				_cleanup_orphaned_chained_phase2_in(current_orders)
			else:
				current_orders.set_phase2(pid, null)
		orders_changed.emit(current_orders)
		return true

	if kind == "shoot":
		var cancel_prior_s: bool = (immediate_p1_snap and phase_idx == 1) or (cancel_p2_move_snap and phase_idx == 2)
		return _commit_shoot_order(p, preview["to_pos"] as Vector2, phase_idx, cancel_prior_s)

	if kind == "pass":
		var tid: int = int(preview.get("target_player_id", -1))
		var cancel_prior_p: bool = (immediate_p1_snap and phase_idx == 1) or (cancel_p2_move_snap and phase_idx == 2)
		return _commit_pass_order(p, preview["to_pos"] as Vector2, tid, phase_idx, cancel_prior_p)

	if kind == "move":
		var dest_cell: Vector2 = preview["to_pos"] as Vector2
		if dest_cell.distance_to(origin_snap) <= SimConstantsScript.EPSILON:
			return true
		draft.action_type = SimConstantsScript.ActionType.NONE
		draft.action_target = Vector2.ZERO
		draft.target_player_id = -1
		if _is_ball_action_skill(draft.skill_id):
			draft.skill_id = ""
			draft.skill_params = {}
		draft.waypoints.clear()
		draft.waypoints.append(dest_cell)
		return _try_commit_phase_order(p, phase_idx, draft, phase_idx == 1)

	return false


func _get_total_mov_budget(p: PlayerStateScript) -> float:
	return _get_total_mov_budget_for(match_state, current_orders, p)


func _get_remaining_mov_for_phase(p: PlayerStateScript, phase_idx: int) -> float:
	var total: float = _get_total_mov_budget(p)
	if phase_idx == 1:
		return total
	var p1: PhaseOrderScript = current_orders.get_phase1(p.player_id)
	var dist_p1: float = p1.compute_movement_distance(p.position) if p1 != null else 0.0
	return maxf(0.0, total - dist_p1)


func _clamp_cell_to_mov_budget(origin: Vector2, target_sim: Vector2, max_dist: float) -> Dictionary:
	var eps: float = SimConstantsScript.EPSILON
	var snapped_raw: Vector2 = Vector2(PitchViewScript.snap_sim_to_cell(target_sim))
	if origin.distance_to(snapped_raw) <= max_dist + eps:
		return {"cell": snapped_raw, "clamped": false}

	var dir: Vector2 = target_sim - origin
	var ideal_pt: Vector2 = origin + dir.normalized() * max_dist if dir.length_squared() > 1e-8 else origin
	var best_cell: Vector2 = Vector2(PitchViewScript.snap_sim_to_cell(origin))
	var best_score: float = INF

	var min_cx: int = clampi(int(floor(ideal_pt.x)) - 1, SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X)
	var max_cx: int = clampi(int(ceil(ideal_pt.x)) + 1, SimConstantsScript.GRID_MIN_X, SimConstantsScript.GRID_MAX_X)
	var min_cy: int = clampi(int(floor(ideal_pt.y)) - 1, SimConstantsScript.GRID_MIN_Y, SimConstantsScript.GRID_MAX_Y)
	var max_cy: int = clampi(int(ceil(ideal_pt.y)) + 1, SimConstantsScript.GRID_MIN_Y, SimConstantsScript.GRID_MAX_Y)

	for cx: int in range(min_cx, max_cx + 1):
		for cy: int in range(min_cy, max_cy + 1):
			var cand: Vector2 = Vector2(float(cx), float(cy))
			if origin.distance_to(cand) <= max_dist + eps:
				var score: float = cand.distance_to(ideal_pt)
				if score < best_score:
					best_score = score
					best_cell = cand

	return {"cell": best_cell, "clamped": true}
