class_name FormationBoard2D
extends Control

## Interactive 23x13 grid formation editor for Initial Kickoff (own half),
## Offensive Corner, and Defensive Corner (blocking <= 2.5 exclusion zone)
## (GDD v1.7 Sections 3, 5.6, 6.1).

signal player_selected(player_idx: int)
signal formation_changed(mode: int, player_idx: int, cell: Vector2i)
signal placement_rejected(player_idx: int, cell: Vector2i, error_code: String, error_msg: String)

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")

enum EditMode {
	KICKOFF = 0,
	CORNER_ATTACK = 1,
	CORNER_DEFENSE = 2,
}

const PADDING: float = 14.0

var preset: TeamPresetScript = null
var edit_mode: int = EditMode.KICKOFF
var selected_player_idx: int = 0
var read_only: bool = false
var last_rejection_code: String = ""
var last_rejection_message: String = ""

var _dragging: bool = false


func _init() -> void:
	custom_minimum_size = Vector2(420.0, 260.0)


func bind_preset(p_preset: TeamPresetScript) -> void:
	preset = p_preset
	if preset != null and preset.players.size() > 0:
		selected_player_idx = clampi(selected_player_idx, 0, preset.players.size() - 1)
	queue_redraw()


func set_edit_mode(mode: int) -> void:
	edit_mode = clampi(mode, EditMode.KICKOFF, EditMode.CORNER_DEFENSE)
	last_rejection_code = ""
	last_rejection_message = ""
	queue_redraw()


func get_mode_key() -> String:
	match edit_mode:
		EditMode.CORNER_ATTACK:
			return "corner_attack"
		EditMode.CORNER_DEFENSE:
			return "corner_defense"
		_:
			return "kickoff"


func set_defensive_corner(corner_cell: Vector2i) -> bool:
	if preset == null or read_only:
		return false
	var valid_corners: Array[Vector2i] = SimConstantsScript.get_defensive_corners(preset.team_side)
	if not valid_corners.has(corner_cell):
		return false
	preset.corner_defense_corner = corner_cell
	queue_redraw()
	return true


func set_selected_player(idx: int) -> void:
	if preset == null or idx < 0 or idx >= preset.players.size():
		return
	if selected_player_idx != idx:
		selected_player_idx = idx
		player_selected.emit(idx)
	queue_redraw()


func get_player_cell(player_idx: int) -> Vector2i:
	if preset == null or player_idx < 0 or player_idx >= preset.players.size():
		return Vector2i(-1, -1)
	var p: PlayerPresetScript = preset.players[player_idx]
	if p == null:
		return Vector2i(-1, -1)
	match edit_mode:
		EditMode.CORNER_ATTACK:
			return p.corner_attack_position
		EditMode.CORNER_DEFENSE:
			return p.corner_defense_position
		_:
			return p.kickoff_position


func is_cell_allowed(player_idx: int, cell: Vector2i) -> Dictionary:
	if preset == null:
		return {"ok": false, "error_code": PresetValidatorScript.ERR_NULL_PRESET, "error": "Preset nulo."}
	return PresetValidatorScript.validate_formation_cell(preset, player_idx, get_mode_key(), cell)


func try_place_player(player_idx: int, cell: Vector2i) -> Dictionary:
	if read_only:
		var lock_msg: String = "Preset travado pré-matchmaking."
		last_rejection_code = "ERR_PRESET_LOCKED"
		last_rejection_message = lock_msg
		placement_rejected.emit(player_idx, cell, "ERR_PRESET_LOCKED", lock_msg)
		return {"ok": false, "error_code": "ERR_PRESET_LOCKED", "error": lock_msg}

	var check: Dictionary = is_cell_allowed(player_idx, cell)
	if not bool(check.get("ok", false)):
		last_rejection_code = str(check.get("error_code", ""))
		last_rejection_message = str(check.get("error", "Posição inválida."))
		placement_rejected.emit(player_idx, cell, last_rejection_code, last_rejection_message)
		queue_redraw()
		return check

	var p: PlayerPresetScript = preset.players[player_idx]
	match edit_mode:
		EditMode.CORNER_ATTACK:
			p.corner_attack_position = cell
		EditMode.CORNER_DEFENSE:
			p.corner_defense_position = cell
		_:
			p.kickoff_position = cell

	last_rejection_code = ""
	last_rejection_message = ""
	formation_changed.emit(edit_mode, player_idx, cell)
	queue_redraw()
	return {"ok": true, "cell": cell}


func get_forbidden_cells() -> Array[Vector2i]:
	var forbidden: Array[Vector2i] = []
	if preset == null:
		return forbidden
	var def_corner: Vector2i = preset.get_effective_defensive_corner()
	for x: int in range(SimConstantsScript.GRID_COLS):
		for y: int in range(SimConstantsScript.GRID_ROWS):
			var c: Vector2i = Vector2i(x, y)
			if edit_mode == EditMode.KICKOFF:
				if not PresetValidatorScript.is_in_own_half(c, preset.team_side):
					forbidden.append(c)
			elif edit_mode == EditMode.CORNER_DEFENSE:
				if PresetValidatorScript.is_in_exclusion_zone(Vector2(c), Vector2(def_corner)):
					forbidden.append(c)
	return forbidden


func _get_board_rect() -> Rect2:
	var avail_w: float = maxf(230.0, size.x - PADDING * 2.0)
	var avail_h: float = maxf(130.0, size.y - PADDING * 2.0)
	var cell_sz: float = minf(avail_w / float(SimConstantsScript.GRID_COLS), avail_h / float(SimConstantsScript.GRID_ROWS))
	var bw: float = cell_sz * float(SimConstantsScript.GRID_COLS)
	var bh: float = cell_sz * float(SimConstantsScript.GRID_ROWS)
	var bx: float = (size.x - bw) * 0.5
	var by: float = (size.y - bh) * 0.5
	return Rect2(bx, by, bw, bh)


func _screen_to_cell(local_pos: Vector2) -> Vector2i:
	var r: Rect2 = _get_board_rect()
	if not r.has_point(local_pos):
		return Vector2i(-1, -1)
	var cell_w: float = r.size.x / float(SimConstantsScript.GRID_COLS)
	var cell_h: float = r.size.y / float(SimConstantsScript.GRID_ROWS)
	var cx: int = clampi(int(floor((local_pos.x - r.position.x) / cell_w)), 0, SimConstantsScript.GRID_MAX_X)
	var cy: int = clampi(int(floor((local_pos.y - r.position.y) / cell_h)), 0, SimConstantsScript.GRID_MAX_Y)
	return Vector2i(cx, cy)


func _cell_center_screen(cell: Vector2i) -> Vector2:
	var r: Rect2 = _get_board_rect()
	var cell_w: float = r.size.x / float(SimConstantsScript.GRID_COLS)
	var cell_h: float = r.size.y / float(SimConstantsScript.GRID_ROWS)
	return Vector2(
		r.position.x + (float(cell.x) + 0.5) * cell_w,
		r.position.y + (float(cell.y) + 0.5) * cell_h
	)


func _gui_input(event: InputEvent) -> void:
	if preset == null:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var cell: Vector2i = _screen_to_cell(mb.position)
				if not SimConstantsScript.is_valid_grid_cell(cell):
					return
				var hit_idx: int = _find_player_at_cell(cell)
				if hit_idx >= 0:
					set_selected_player(hit_idx)
					_dragging = true
				else:
					try_place_player(selected_player_idx, cell)
					_dragging = true
				accept_event()
			else:
				_dragging = false
	elif event is InputEventMouseMotion and _dragging and not read_only:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var cell_m: Vector2i = _screen_to_cell(mm.position)
		if SimConstantsScript.is_valid_grid_cell(cell_m) and cell_m != get_player_cell(selected_player_idx):
			try_place_player(selected_player_idx, cell_m)
			accept_event()


func _find_player_at_cell(cell: Vector2i) -> int:
	if preset == null:
		return -1
	for i: int in range(preset.players.size()):
		if get_player_cell(i) == cell:
			return i
	return -1


func _draw() -> void:
	var r: Rect2 = _get_board_rect()
	var cw: float = r.size.x / float(SimConstantsScript.GRID_COLS)
	var ch: float = r.size.y / float(SimConstantsScript.GRID_ROWS)

	# Turf background
	draw_rect(r, Color(0.14, 0.36, 0.18, 1.0), true)

	# Forbidden cells overlay
	var forbidden: Array[Vector2i] = get_forbidden_cells()
	for fc: Vector2i in forbidden:
		var cr: Rect2 = Rect2(r.position.x + float(fc.x) * cw, r.position.y + float(fc.y) * ch, cw, ch)
		var shade: Color = Color(0.75, 0.18, 0.18, 0.36) if edit_mode == EditMode.CORNER_DEFENSE else Color(0.08, 0.10, 0.12, 0.48)
		draw_rect(cr, shade, true)

	# Grid lines
	var grid_col: Color = Color(0.85, 0.92, 0.85, 0.22)
	for x: int in range(SimConstantsScript.GRID_COLS + 1):
		var px: float = r.position.x + float(x) * cw
		draw_line(Vector2(px, r.position.y), Vector2(px, r.position.y + r.size.y), grid_col, 1.0)
	for y: int in range(SimConstantsScript.GRID_ROWS + 1):
		var py: float = r.position.y + float(y) * ch
		draw_line(Vector2(r.position.x, py), Vector2(r.position.x + r.size.x, py), grid_col, 1.0)

	# Pitch markings: outer border, midfield, penalty areas, goals (y in [3.5, 8.5])
	var line_col: Color = Color(0.95, 0.97, 0.95, 0.88)
	draw_rect(r, line_col, false, 2.0)
	var mid_x: float = r.position.x + 11.5 * cw
	draw_line(Vector2(mid_x, r.position.y), Vector2(mid_x, r.position.y + r.size.y), line_col, 1.5)
	draw_arc(Vector2(mid_x, r.position.y + 6.5 * ch), 2.0 * cw, 0.0, TAU, 32, line_col, 1.5)

	# Left & Right Penalty Areas (4 x 9 cells: x 0..3 / 19..22, y 2..10)
	draw_rect(Rect2(r.position.x, r.position.y + 2.0 * ch, 4.0 * cw, 9.0 * ch), line_col, false, 1.5)
	draw_rect(Rect2(r.position.x + 19.0 * cw, r.position.y + 2.0 * ch, 4.0 * cw, 9.0 * ch), line_col, false, 1.5)

	# Left & Right Goal Mouths (5 cells: y 4..8 -> [3.5..8.5] around centers 4..8)
	var goal_col: Color = Color(0.98, 0.86, 0.25, 0.95)
	draw_rect(Rect2(r.position.x - 5.0, r.position.y + 4.0 * ch, 5.0, 5.0 * ch), goal_col, true)
	draw_rect(Rect2(r.position.x + r.size.x, r.position.y + 4.0 * ch, 5.0, 5.0 * ch), goal_col, true)

	if preset == null:
		return

	# Corner markers & <= 2.5 exclusion circle in Corner Defense mode
	if edit_mode == EditMode.CORNER_DEFENSE:
		var def_corner: Vector2i = preset.get_effective_defensive_corner()
		var c_screen: Vector2 = _cell_center_screen(def_corner)
		draw_circle(c_screen, 5.0, Color(0.98, 0.30, 0.25, 1.0))
		draw_arc(c_screen, SimConstantsScript.SET_PIECE_EXCLUSION_RADIUS * cw, 0.0, TAU, 48, Color(0.98, 0.25, 0.22, 0.92), 2.0)
	elif edit_mode == EditMode.CORNER_ATTACK:
		var atk_corner: Vector2i = SimConstantsScript.CORNER_TOP_RIGHT if preset.team_side == SimConstantsScript.TeamSide.LEFT else SimConstantsScript.CORNER_TOP_LEFT
		draw_circle(_cell_center_screen(atk_corner), 5.0, Color(0.25, 0.90, 0.98, 1.0))

	# Draw 6 players
	var font: Font = ThemeDB.fallback_font
	for i: int in range(preset.players.size()):
		var p: PlayerPresetScript = preset.players[i]
		if p == null:
			continue
		var cell: Vector2i = get_player_cell(i)
		if not SimConstantsScript.is_valid_grid_cell(cell):
			continue
		var pos: Vector2 = _cell_center_screen(cell)
		var rad: float = minf(cw, ch) * 0.38
		var fill_col: Color = preset.secondary_color if p.is_goalkeeper() else preset.primary_color
		var ring_col: Color = preset.primary_color if p.is_goalkeeper() else preset.secondary_color

		if i == selected_player_idx:
			draw_circle(pos, rad + 3.5, Color(1.0, 0.92, 0.20, 0.95))
		draw_circle(pos, rad, fill_col)
		draw_arc(pos, rad, 0.0, TAU, 24, ring_col, 2.0)

		if font != null:
			var tag: String = "GK" if p.is_goalkeeper() else str(i)
			draw_string(font, pos + Vector2(-rad * 0.55, rad * 0.35), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ring_col)
