class_name SandboxMode
extends Node

## Offline Training Sandbox Mode running over LocalMatchHost
## (GDD v1.7 Sections 1, 8.2):
## - No turn clock / no AFK timeouts
## - Drag & freely place athletes and ball anywhere on the pitch
## - Toggle controlling both teams vs static dummy opponent
## - Instant play / corner checkpoint save & reset

signal state_changed(reason: String)
signal control_mode_changed(control_both_teams: bool, active_team_id: int)
signal placement_mode_changed(enabled: bool)
signal turn_packet_ready(packet_b64: String, turn_number: int)
signal ghost_toggle_requested()

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const LocalMatchHostScript: GDScript = preload("res://server/local_match_host.gd")
const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")

const DRAG_PICK_RADIUS: float = 0.65

var local_host: LocalMatchHostScript = LocalMatchHostScript.new()
var control_both_teams: bool = false
var active_team_id: int = SimConstantsScript.TeamSide.LEFT
var placement_mode: bool = false

var _dragging_kind: String = "" # "" | "ball" | "player"
var _dragging_id: int = -1

var _toolbar: HBoxContainer = null
var _btn_place: Button = null
var _btn_both_teams: Button = null
var _btn_switch_team: Button = null


func start_sandbox(
	left_preset: TeamPresetScript,
	right_preset: TeamPresetScript,
	p_control_both_teams: bool = false
) -> Dictionary:
	control_both_teams = p_control_both_teams
	active_team_id = SimConstantsScript.TeamSide.LEFT
	placement_mode = false
	_dragging_kind = ""
	_dragging_id = -1

	var res: Dictionary = local_host.setup_sandbox(left_preset, right_preset, control_both_teams)
	local_host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	local_host.pop_messages(SimConstantsScript.TeamSide.RIGHT)
	_refresh_toolbar_labels()
	state_changed.emit("sandbox_started")
	control_mode_changed.emit(control_both_teams, active_team_id)
	return res


func get_match_state() -> MatchStateScript:
	return local_host.get_match_state()


func get_host() -> LocalMatchHostScript:
	return local_host


func poll(delta: float) -> void:
	local_host.poll(delta)


# ------------------------------------------------------------------------------
# Control Mode: Both Teams vs Static Dummy Opponent
# ------------------------------------------------------------------------------
func set_control_both_teams(enabled: bool) -> void:
	control_both_teams = enabled
	local_host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(
			ServerProtocolScript.MSG_SANDBOX_SET_DUMMY_OPPONENT,
			{"enabled": not control_both_teams}
		)
	)
	local_host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	local_host.pop_messages(SimConstantsScript.TeamSide.RIGHT)
	if not control_both_teams:
		active_team_id = SimConstantsScript.TeamSide.LEFT
	_refresh_toolbar_labels()
	control_mode_changed.emit(control_both_teams, active_team_id)


func set_active_team(team_id: int) -> void:
	if team_id != SimConstantsScript.TeamSide.LEFT and team_id != SimConstantsScript.TeamSide.RIGHT:
		return
	if not control_both_teams and team_id != SimConstantsScript.TeamSide.LEFT:
		return
	active_team_id = team_id
	_refresh_toolbar_labels()
	control_mode_changed.emit(control_both_teams, active_team_id)


func switch_active_team() -> int:
	if not control_both_teams:
		return active_team_id
	set_active_team(1 - active_team_id)
	return active_team_id


func submit_active_team_orders(orders: TurnOrdersScript) -> Dictionary:
	var res: Dictionary = local_host.send_client_message(
		active_team_id,
		ServerProtocolScript.make_message(
			ServerProtocolScript.MSG_SUBMIT_ORDERS,
			{"orders": ServerProtocolScript.turn_orders_to_dict(orders)}
		)
	)
	var msgs: Array[Dictionary] = local_host.pop_messages(active_team_id)
	local_host.pop_messages(1 - active_team_id)

	for m: Dictionary in msgs:
		if str(m.get("type", "")) == ServerProtocolScript.MSG_TURN_RESOLVED:
			var payload: Dictionary = m.get("payload", {}) as Dictionary
			var b64: String = str(payload.get("packet_b64", ""))
			var t_num: int = int(payload.get("turn_number", 0))
			if control_both_teams:
				active_team_id = SimConstantsScript.TeamSide.LEFT
				_refresh_toolbar_labels()
				control_mode_changed.emit(control_both_teams, active_team_id)
			turn_packet_ready.emit(b64, t_num)
			return {"ok": true, "resolved": true, "turn_number": t_num, "packet_b64": b64}

	if bool(res.get("ok", false)) and control_both_teams:
		active_team_id = 1 - active_team_id
		_refresh_toolbar_labels()
		control_mode_changed.emit(control_both_teams, active_team_id)

	return {"ok": bool(res.get("ok", false)), "resolved": false, "raw": res}


# ------------------------------------------------------------------------------
# Free Placement / Dragging of Athletes & Ball
# ------------------------------------------------------------------------------
func set_placement_mode(enabled: bool) -> void:
	if placement_mode == enabled:
		return
	placement_mode = enabled
	_dragging_kind = ""
	_dragging_id = -1
	_refresh_toolbar_labels()
	placement_mode_changed.emit(placement_mode)


func toggle_placement_mode() -> bool:
	set_placement_mode(not placement_mode)
	return placement_mode


func begin_drag(sim_pos: Vector2) -> Dictionary:
	var state: MatchStateScript = get_match_state()
	if state == null:
		return {"picked": false}

	# Prefer picking ball first if loose and close, or check athletes
	if not state.ball.is_owned() and state.ball.position.distance_to(sim_pos) <= DRAG_PICK_RADIUS:
		_dragging_kind = "ball"
		_dragging_id = -1
		return {"picked": true, "kind": "ball", "id": -1}

	var best_p: PlayerStateScript = null
	var best_d: float = DRAG_PICK_RADIUS
	for p: PlayerStateScript in state.players:
		if p == null:
			continue
		var d: float = p.position.distance_to(sim_pos)
		if d <= best_d:
			best_d = d
			best_p = p

	if best_p != null:
		_dragging_kind = "player"
		_dragging_id = best_p.player_id
		return {"picked": true, "kind": "player", "id": best_p.player_id}

	if state.ball.position.distance_to(sim_pos) <= DRAG_PICK_RADIUS:
		_dragging_kind = "ball"
		_dragging_id = -1
		return {"picked": true, "kind": "ball", "id": -1}

	return {"picked": false}


func update_drag(sim_pos: Vector2) -> bool:
	if _dragging_kind.is_empty():
		return false
	var snapped: Vector2 = Vector2(PitchViewScript.snap_sim_to_cell(sim_pos))
	if _dragging_kind == "player" and _dragging_id >= 0:
		move_player(_dragging_id, snapped)
		return true
	if _dragging_kind == "ball":
		move_ball(snapped, -1)
		return true
	return false


func end_drag(sim_pos: Vector2) -> bool:
	if _dragging_kind.is_empty():
		return false
	var snapped: Vector2 = Vector2(PitchViewScript.snap_sim_to_cell(sim_pos))
	if _dragging_kind == "player" and _dragging_id >= 0:
		move_player(_dragging_id, snapped)
	elif _dragging_kind == "ball":
		var state: MatchStateScript = get_match_state()
		var attach_pid: int = -1
		if state != null:
			for p: PlayerStateScript in state.players:
				if p != null and p.position.distance_to(snapped) <= 0.35:
					attach_pid = p.player_id
					break
		move_ball(snapped, attach_pid)

	_dragging_kind = ""
	_dragging_id = -1
	return true


func move_player(player_id: int, target_pos: Vector2) -> Dictionary:
	var snapped: Vector2 = Vector2(PitchViewScript.snap_sim_to_cell(target_pos))
	var payload: Dictionary = {
		"players": [{"player_id": player_id, "pos": {"x": snapped.x, "y": snapped.y}}],
	}
	var state: MatchStateScript = get_match_state()
	if state != null:
		var p: PlayerStateScript = state.get_player(player_id)
		if p != null and p.has_ball:
			payload["ball_owner_id"] = player_id
	var res: Dictionary = local_host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(ServerProtocolScript.MSG_SANDBOX_SET_POSITIONS, payload)
	)
	local_host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	local_host.pop_messages(SimConstantsScript.TeamSide.RIGHT)
	state_changed.emit("player_moved")
	return res


func move_ball(target_pos: Vector2, owner_id: int = -1) -> Dictionary:
	var snapped: Vector2 = Vector2(PitchViewScript.snap_sim_to_cell(target_pos))
	var res: Dictionary = local_host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(
			ServerProtocolScript.MSG_SANDBOX_SET_POSITIONS,
			{
				"ball_pos": {"x": snapped.x, "y": snapped.y},
				"ball_owner_id": owner_id,
			}
		)
	)
	local_host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	local_host.pop_messages(SimConstantsScript.TeamSide.RIGHT)
	state_changed.emit("ball_moved")
	return res


# ------------------------------------------------------------------------------
# Instant Play / Corner Checkpoint Save & Reset
# ------------------------------------------------------------------------------
func save_checkpoint() -> Dictionary:
	var res: Dictionary = local_host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(ServerProtocolScript.MSG_SANDBOX_SAVE_CHECKPOINT)
	)
	local_host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	local_host.pop_messages(SimConstantsScript.TeamSide.RIGHT)
	state_changed.emit("checkpoint_saved")
	return res


func reset_play() -> Dictionary:
	var res: Dictionary = local_host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(ServerProtocolScript.MSG_SANDBOX_RESET_CHECKPOINT)
	)
	local_host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	local_host.pop_messages(SimConstantsScript.TeamSide.RIGHT)
	if control_both_teams:
		active_team_id = SimConstantsScript.TeamSide.LEFT
		_refresh_toolbar_labels()
		control_mode_changed.emit(control_both_teams, active_team_id)
	state_changed.emit("checkpoint_restored")
	return res


func setup_corner_drill(
	attacking_team: int = SimConstantsScript.TeamSide.LEFT,
	corner_cell: Vector2i = SimConstantsScript.CORNER_TOP_RIGHT,
	save_as_checkpoint: bool = true
) -> Dictionary:
	var res: Dictionary = local_host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(
			ServerProtocolScript.MSG_SANDBOX_SETUP_SET_PIECE,
			{
				"set_piece_type": SimConstantsScript.SetPieceType.CORNER,
				"team_id": attacking_team,
				"corner_cell": {"x": corner_cell.x, "y": corner_cell.y},
			}
		)
	)
	local_host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	local_host.pop_messages(SimConstantsScript.TeamSide.RIGHT)
	if save_as_checkpoint:
		save_checkpoint()
	state_changed.emit("corner_setup")
	return res


func setup_set_piece(
	set_piece_type: int,
	team_id: int,
	spot: Vector2 = SimConstantsScript.KICKOFF_POS
) -> Dictionary:
	var res: Dictionary = local_host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(
			ServerProtocolScript.MSG_SANDBOX_SETUP_SET_PIECE,
			{
				"set_piece_type": set_piece_type,
				"team_id": team_id,
				"spot": {"x": spot.x, "y": spot.y},
				"corner_cell": {"x": int(round(spot.x)), "y": int(round(spot.y))},
			}
		)
	)
	local_host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	local_host.pop_messages(SimConstantsScript.TeamSide.RIGHT)
	state_changed.emit("set_piece_setup")
	return res


# ------------------------------------------------------------------------------
# Minimal Greybox Sandbox Toolbar UI
# ------------------------------------------------------------------------------
func build_toolbar(hud_layer: Node) -> Control:
	if hud_layer == null:
		return null
	if _toolbar != null:
		return _toolbar

	_toolbar = HBoxContainer.new()
	_toolbar.name = "SandboxToolbar"
	_toolbar.position = Vector2(14.0, 42.0)
	_toolbar.add_theme_constant_override("separation", 4)
	hud_layer.add_child(_toolbar)

	_btn_place = Button.new()
	_btn_place.focus_mode = Control.FOCUS_NONE
	_btn_place.add_theme_font_size_override("font_size", 12)
	_btn_place.pressed.connect(func() -> void: toggle_placement_mode())
	_toolbar.add_child(_btn_place)

	_btn_both_teams = Button.new()
	_btn_both_teams.focus_mode = Control.FOCUS_NONE
	_btn_both_teams.add_theme_font_size_override("font_size", 12)
	_btn_both_teams.pressed.connect(func() -> void: set_control_both_teams(not control_both_teams))
	_toolbar.add_child(_btn_both_teams)

	_btn_switch_team = Button.new()
	_btn_switch_team.focus_mode = Control.FOCUS_NONE
	_btn_switch_team.add_theme_font_size_override("font_size", 12)
	_btn_switch_team.pressed.connect(func() -> void: switch_active_team())
	_toolbar.add_child(_btn_switch_team)

	var btn_save: Button = Button.new()
	btn_save.text = "Salvar"
	btn_save.add_theme_font_size_override("font_size", 12)
	btn_save.focus_mode = Control.FOCUS_NONE
	btn_save.pressed.connect(func() -> void: save_checkpoint())
	_toolbar.add_child(btn_save)

	var btn_reset: Button = Button.new()
	btn_reset.text = "Resetar"
	btn_reset.add_theme_font_size_override("font_size", 12)
	btn_reset.focus_mode = Control.FOCUS_NONE
	btn_reset.pressed.connect(func() -> void: reset_play())
	_toolbar.add_child(btn_reset)

	var btn_corner: Button = Button.new()
	btn_corner.text = "Escanteio"
	btn_corner.add_theme_font_size_override("font_size", 12)
	btn_corner.focus_mode = Control.FOCUS_NONE
	btn_corner.pressed.connect(func() -> void: setup_corner_drill(SimConstantsScript.TeamSide.LEFT, SimConstantsScript.CORNER_TOP_RIGHT, true))
	_toolbar.add_child(btn_corner)

	var btn_ghost: Button = Button.new()
	btn_ghost.text = "Ghost (G)"
	btn_ghost.add_theme_font_size_override("font_size", 12)
	btn_ghost.focus_mode = Control.FOCUS_NONE
	btn_ghost.pressed.connect(func() -> void: ghost_toggle_requested.emit())
	_toolbar.add_child(btn_ghost)

	_refresh_toolbar_labels()
	return _toolbar


func set_toolbar_visible(vis: bool) -> void:
	if _toolbar != null:
		_toolbar.visible = vis


func _refresh_toolbar_labels() -> void:
	if _btn_place != null:
		_btn_place.text = "Mover Peças: ON" if placement_mode else "Mover Peças: OFF"
	if _btn_both_teams != null:
		_btn_both_teams.text = "Ambos Times" if control_both_teams else "Bonecos Estáticos"
	if _btn_switch_team != null:
		_btn_switch_team.disabled = not control_both_teams
		_btn_switch_team.text = "Time: %s" % ("ESQ" if active_team_id == SimConstantsScript.TeamSide.LEFT else "DIR")
