class_name CustomizationMenu
extends Control

## Pre-match customization screen (GDD v1.7 Sections 6.1-6.4, 7.1):
## - Club identity (name, primary/secondary colors, uniform pattern, badge) + 6 player names
## - 310 pts progressive allocator with live AttributeFormulas readout, 95 pts cap & max 2 legendaries
## - Visual formation editor (own half kickoff, offensive corner, defensive corner <= 2.5 exclusion)
## - Up to 3 JSON presets, duplication, shareable import/export code & pre-matchmaking PvP lock.

signal preset_changed(preset: TeamPresetScript)
signal queue_lock_requested(preset: TeamPresetScript, lock_message: Dictionary)
signal queue_leave_requested(leave_message: Dictionary)
signal launch_sandbox_requested(preset: TeamPresetScript)
signal launch_bot_match_requested(preset: TeamPresetScript)
signal close_requested()

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const PresetStoreScript: GDScript = preload("res://client/preset_store.gd")
const ClubBadgePreviewScript: GDScript = preload("res://client/club_badge_preview.gd")
const FormationBoard2DScript: GDScript = preload("res://client/formation_board_2d.gd")
const AthleteAppearanceScript: GDScript = preload("res://client/visuals/athlete_appearance.gd")
const AthletePreviewStageScript: GDScript = preload("res://client/visuals/preview/athlete_preview_stage.gd")
const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")

const OUTFIELD_ATTR_KEYS: Array[String] = ["mov", "pas", "pot", "fin", "dri", "def", "fis"]
const GK_ATTR_KEYS: Array[String] = ["mov", "alc", "fir", "pas", "pot", "fis"]
const ATTR_DISPLAY_NAMES: Dictionary = {
	"mov": "MOV (Movimento)",
	"pas": "PAS (Passe)",
	"pot": "POT (Potência)",
	"fin": "FIN (Finalização)",
	"dri": "DRI (Drible)",
	"def": "DEF (Defesa)",
	"fis": "FIS (Físico)",
	"alc": "ALC (Alcance/Reflexo)",
	"fir": "FIR (Firmeza)",
}
const ATTR_DESCRIPTIONS: Dictionary = {
	"mov": "Governa quantas casas o atleta percorre no turno e o alcance do carrinho.",
	"pas": "Governa o alcance máximo e a precisão (menor dispersão) de passes rasteiros e altos.",
	"pot": "Governa a distância máxima de chute ao gol e o alcance sem perda de precisão (FIN).",
	"fin": "Governa a chance de marcar e a pressão sobre o goleiro (Encaixe, Rebote ou Fura-Luva).",
	"dri": "Governa a capacidade de escapar de desarmes no duelo 1x1 contra marcadores.",
	"def": "Governa o raio da zona de interceptação de passes, o bote e a força de desarme.",
	"fis": "Governa o raio de jogo de corpo, disputas divididas/aéreas e proteção da bola.",
	"alc": "Governa a largura da zona de cobertura do goleiro e o alcance para defender chutes.",
	"fir": "Governa a firmeza das defesas do goleiro: segurar firme (Encaixe) vs. ceder Rebote ou Fura-Luva.",
}

var store: PresetStoreScript = PresetStoreScript.new()
var selected_player_idx: int = 1
var is_locked_for_queue: bool = false
var auto_save_to_disk: bool = false
var last_error_code: String = ""
var last_status_message: String = ""

var _ui_built: bool = false
var _refreshing_ui: bool = false
var _embedded_mode: bool = false
var _bg_rect: ColorRect = null

# Top bar widgets
var _slot_buttons: Array[Button] = []
var _btn_new_preset: Button = null
var _btn_dup_preset: Button = null
var _btn_del_preset: Button = null
var _btn_save_local: Button = null
var _share_code_edit: LineEdit = null
var _btn_export_code: Button = null
var _btn_import_code: Button = null
var _budget_card: PanelContainer = null
var _budget_bar: ProgressBar = null
var _budget_remaining_label: Label = null
var _btn_reset_budget: Button = null
var _salary_cap_label: Label = null
var _validation_label: Label = null
var _btn_lock_queue: Button = null
var _btn_leave_queue: Button = null
var _btn_launch_bot: Button = null
var _btn_launch_sandbox: Button = null
var _btn_close: Button = null

# Club & Roster column widgets
var _sidebar_swatch_primary: ColorRect = null
var _sidebar_swatch_secondary: ColorRect = null
var _sidebar_club_name_lbl: Label = null
var _preset_name_edit: LineEdit = null
var _club_name_edit: LineEdit = null
var _primary_color_btn: ColorPickerButton = null
var _secondary_color_btn: ColorPickerButton = null
var _uniform_option: OptionButton = null
var _badge_option: OptionButton = null
var _badge_preview: ClubBadgePreviewScript = null
var _roster_buttons: Array[Button] = []
var _player_name_edit: LineEdit = null

# Allocator & Skills column widgets
var _player_summary_label: Label = null
var _player_cost_bar: ProgressBar = null
var _player_leg_badge_label: Label = null
var _skills_count_label: Label = null
var _gk_derived_label: Label = null
var _attr_rows_container: VBoxContainer = null
var _attr_row_widgets: Dictionary = {} # attr_key -> Dictionary of nodes
var _skills_container: VBoxContainer = null
var _skill_buttons: Dictionary = {} # skill_id -> Button

# Workspace tabs & 3D Appearance / Formation / Club widgets
var _center_tab: int = 0 # 0 = Atributos & Skills, 1 = Aparência 3D, 2 = Formação 2D, 3 = Clube & Código
var _btn_tab_attrs: Button = null
var _btn_tab_appearance: Button = null
var _btn_tab_formation: Button = null
var _btn_tab_club: Button = null
var _attrs_tab_box: VBoxContainer = null
var _appearance_tab_box: HBoxContainer = null
var _formation_tab_box: PanelContainer = null
var _club_tab_box: HBoxContainer = null
var _appearance_controls_box: VBoxContainer = null
var _preview_stage: AthletePreviewStageScript = null
var _app_number_spin: SpinBox = null
var _app_skin_btn: ColorPickerButton = null
var _app_height_slider: HSlider = null
var _app_weight_slider: HSlider = null
var _app_head_shape_opt: OptionButton = null
var _app_eye_opt: OptionButton = null
var _app_eye_color_btn: ColorPickerButton = null
var _app_brow_opt: OptionButton = null
var _app_brow_color_btn: ColorPickerButton = null
var _app_nose_opt: OptionButton = null
var _app_mouth_opt: OptionButton = null
var _app_face_adjust_toggle: Button = null
var _app_face_adjust_box: VBoxContainer = null
var _app_eye_scale_sl: HSlider = null
var _app_eye_y_sl: HSlider = null
var _app_eye_sep_sl: HSlider = null
var _app_brow_scale_sl: HSlider = null
var _app_brow_y_sl: HSlider = null
var _app_nose_scale_sl: HSlider = null
var _app_nose_y_sl: HSlider = null
var _app_mouth_scale_sl: HSlider = null
var _app_mouth_y_sl: HSlider = null
var _app_blush_check: CheckBox = null
var _app_bandage_opt: OptionButton = null
var _app_hair_opt: OptionButton = null
var _app_torso_opt: OptionButton = null
var _app_cleat_opt: OptionButton = null
var _app_cleat_color: ColorPickerButton = null
var _app_hair_base_btn: ColorPickerButton = null
var _app_hair_tip_btn: ColorPickerButton = null
var _app_hair_height_slider: HSlider = null
var _app_hair_soft_slider: HSlider = null
var _app_head_acc_opt: OptionButton = null
var _app_head_acc_color: ColorPickerButton = null
var _app_head_off_y: HSlider = null
var _app_head_scale: HSlider = null
var _app_head_rot_y: HSlider = null
var _app_face_acc_opt: OptionButton = null
var _app_face_acc_color: ColorPickerButton = null
var _app_face_lens_color: ColorPickerButton = null
var _app_face_off_y: HSlider = null
var _app_face_scale: HSlider = null
var _app_knee_l_check: CheckBox = null
var _app_knee_r_check: CheckBox = null
var _app_wrist_l_check: CheckBox = null
var _app_wrist_r_check: CheckBox = null
var _app_sock_l_color: ColorPickerButton = null
var _app_sock_r_color: ColorPickerButton = null
var _app_gk_gloves_row: HBoxContainer = null
var _app_glove_l_color: ColorPickerButton = null
var _app_glove_r_color: ColorPickerButton = null

# Formation column widgets
var _btn_mode_kickoff_atk: Button = null
var _btn_mode_kickoff_def: Button = null
var _btn_mode_corner_atk: Button = null
var _btn_mode_corner_def: Button = null
var _def_corner_option: OptionButton = null
var _formation_board: FormationBoard2DScript = null
var _formation_status_label: Label = null


func _ready() -> void:
	build_ui()
	refresh_all()


func set_embedded_mode(embedded: bool) -> void:
	_embedded_mode = embedded
	if _btn_close != null:
		_btn_close.visible = not embedded
	if _bg_rect != null:
		_bg_rect.color = Color(0.06, 0.08, 0.12, 0.88 if embedded else 1.0)


func is_embedded_mode() -> bool:
	return _embedded_mode


func set_storage_path(path: String, load_existing: bool = true) -> Dictionary:
	store.storage_path = path
	if load_existing:
		var res: Dictionary = store.load_from_disk(path)
		refresh_all()
		return res
	return {"ok": true}


func save_presets() -> Dictionary:
	var res: Dictionary = store.save_to_disk()
	if bool(res.get("ok", false)):
		last_error_code = ""
		last_status_message = "Presets salvos em JSON (%d/%d)." % [store.get_slot_count(), PresetStoreScript.MAX_SLOTS]
	else:
		last_error_code = str(res.get("error_code", PresetStoreScript.ERR_IO_ERROR))
		last_status_message = str(res.get("error", "Erro ao salvar presets."))
	_update_status_labels()
	return res


func load_presets() -> Dictionary:
	var res: Dictionary = store.load_from_disk()
	refresh_all()
	return res


func get_active_preset() -> TeamPresetScript:
	return store.get_active_preset()


func select_slot(index: int) -> bool:
	if is_locked_for_queue:
		return false
	var ok: bool = store.set_active_index(index)
	if ok:
		selected_player_idx = clampi(selected_player_idx, 0, SimConstantsScript.TEAM_SIZE - 1)
		refresh_all()
		preset_changed.emit(get_active_preset())
	return ok


func create_new_preset(p_name: String = "") -> Dictionary:
	if is_locked_for_queue:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED}
	var res: Dictionary = store.create_preset(p_name, auto_save_to_disk)
	_apply_store_op_feedback(res, "Novo preset criado.")
	refresh_all()
	if bool(res.get("ok", false)):
		preset_changed.emit(get_active_preset())
	return res


func duplicate_current_preset(new_name: String = "") -> Dictionary:
	if is_locked_for_queue:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED}
	var res: Dictionary = store.duplicate_preset(store.active_index, new_name, auto_save_to_disk)
	_apply_store_op_feedback(res, "Preset duplicado.")
	refresh_all()
	if bool(res.get("ok", false)):
		preset_changed.emit(get_active_preset())
	return res


func delete_current_preset() -> Dictionary:
	if is_locked_for_queue:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED}
	var res: Dictionary = store.delete_preset(store.active_index, auto_save_to_disk)
	_apply_store_op_feedback(res, "Preset removido.")
	refresh_all()
	if bool(res.get("ok", false)):
		preset_changed.emit(get_active_preset())
	return res


func export_current_share_code() -> String:
	var code: String = store.export_slot_code(store.active_index)
	if _share_code_edit != null:
		_share_code_edit.text = code
	last_error_code = ""
	last_status_message = "Código de compartilhamento exportado."
	_update_status_labels()
	return code


func import_share_code(code: String, target_slot: int = -1) -> Dictionary:
	if is_locked_for_queue:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED}
	var res: Dictionary = store.import_share_code(code, target_slot, true, auto_save_to_disk)
	_apply_store_op_feedback(res, "Preset importado com sucesso.")
	refresh_all()
	if bool(res.get("ok", false)):
		preset_changed.emit(get_active_preset())
	return res


func set_club_identity(
	p_preset_name: String,
	p_club_name: String,
	p_primary: Color,
	p_secondary: Color,
	p_badge_id: String,
	p_uniform_pattern: String = "solid"
) -> bool:
	if is_locked_for_queue:
		last_error_code = ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED
		return false
	var p: TeamPresetScript = get_active_preset()
	if p == null:
		return false
	p.preset_name = p_preset_name
	p.club_name = p_club_name
	p.primary_color = p_primary
	p.secondary_color = p_secondary
	p.badge_id = p_badge_id
	p.uniform_pattern = p_uniform_pattern if PresetSerializerScript.UNIFORM_PATTERNS.has(p_uniform_pattern) else "solid"
	if auto_save_to_disk:
		store.save_to_disk()
	refresh_all()
	preset_changed.emit(p)
	return true


func set_player_name(player_idx: int, new_name: String) -> bool:
	if is_locked_for_queue:
		last_error_code = ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED
		return false
	var p: TeamPresetScript = get_active_preset()
	if p == null or player_idx < 0 or player_idx >= p.players.size():
		return false
	var pp: PlayerPresetScript = p.players[player_idx]
	if pp == null:
		return false
	pp.player_name = new_name
	if auto_save_to_disk:
		store.save_to_disk()
	refresh_all()
	preset_changed.emit(p)
	return true


func set_player_attribute(
	player_idx: int,
	attr_key: String,
	new_value: int,
	enforce_limits: bool = true
) -> Dictionary:
	if is_locked_for_queue:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED}

	var team: TeamPresetScript = get_active_preset()
	if team == null or player_idx < 0 or player_idx >= team.players.size():
		return {"ok": false, "error_code": PresetValidatorScript.ERR_NULL_PLAYER}
	var pp: PlayerPresetScript = team.players[player_idx]
	if pp == null:
		return {"ok": false, "error_code": PresetValidatorScript.ERR_NULL_PLAYER}

	var key: String = attr_key.to_lower()
	var valid_keys: Array[String] = GK_ATTR_KEYS if pp.is_goalkeeper() else OUTFIELD_ATTR_KEYS
	if not valid_keys.has(key):
		return {
			"ok": false,
			"error_code": PresetValidatorScript.ERR_WRONG_ROLE_ATTRIBUTE,
			"error": "Atributo '%s' não pertence ao papel do atleta." % key,
		}

	if new_value < SimConstantsScript.ATTR_MIN or new_value > SimConstantsScript.ATTR_MAX:
		return {
			"ok": false,
			"error_code": PresetValidatorScript.ERR_ATTR_OUT_OF_RANGE,
			"error": "Atributo deve ficar entre 0 e 20.",
		}

	var old_value: int = int(pp.get(key))
	pp.set(key, new_value)

	if enforce_limits:
		var val_res: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team, false)
		var blocked_codes: Array[String] = [
			PresetValidatorScript.ERR_PLAYER_COST_EXCEEDED,
			PresetValidatorScript.ERR_SALARY_CAP_EXCEEDED,
			PresetValidatorScript.ERR_TOO_MANY_LEGENDARY_ATTRS,
			PresetValidatorScript.ERR_ATTR_OUT_OF_RANGE,
			PresetValidatorScript.ERR_WRONG_ROLE_ATTRIBUTE,
		]
		for bc: String in blocked_codes:
			if val_res.has_error_code(bc):
				pp.set(key, old_value)
				last_error_code = bc
				last_status_message = val_res.errors[0] if not val_res.errors.is_empty() else bc
				_update_status_labels()
				return {
					"ok": false,
					"error_code": bc,
					"error": last_status_message,
				}

	last_error_code = ""
	last_status_message = ""
	if auto_save_to_disk:
		store.save_to_disk()
	refresh_all()
	preset_changed.emit(team)
	return {"ok": true, "value": new_value}


func toggle_player_skill(player_idx: int, skill_id: String) -> Dictionary:
	if is_locked_for_queue:
		return {"ok": false, "error_code": ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED}

	var team: TeamPresetScript = get_active_preset()
	if team == null or player_idx < 0 or player_idx >= team.players.size():
		return {"ok": false, "error_code": PresetValidatorScript.ERR_NULL_PLAYER}
	var pp: PlayerPresetScript = team.players[player_idx]
	if pp == null:
		return {"ok": false, "error_code": PresetValidatorScript.ERR_NULL_PLAYER}

	if pp.skills.has(skill_id):
		pp.skills.erase(skill_id)
		last_error_code = ""
		last_status_message = ""
		if auto_save_to_disk:
			store.save_to_disk()
		refresh_all()
		preset_changed.emit(team)
		return {"ok": true, "equipped": false}

	if not SimConstantsScript.is_valid_skill(skill_id):
		return {"ok": false, "error_code": PresetValidatorScript.ERR_UNKNOWN_SKILL}

	pp.skills.append(skill_id)
	var val_res: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team, false)
	var skill_blockers: Array[String] = [
		PresetValidatorScript.ERR_TOO_MANY_SKILLS_PER_PLAYER,
		PresetValidatorScript.ERR_WRONG_SKILL_SLOT,
		PresetValidatorScript.ERR_SKILL_TEAM_LIMIT_EXCEEDED,
		PresetValidatorScript.ERR_PLAYER_COST_EXCEEDED,
		PresetValidatorScript.ERR_SALARY_CAP_EXCEEDED,
		PresetValidatorScript.ERR_DUPLICATE_SKILL_ON_PLAYER,
	]
	for sb: String in skill_blockers:
		if val_res.has_error_code(sb):
			pp.skills.erase(skill_id)
			last_error_code = sb
			last_status_message = val_res.errors[0] if not val_res.errors.is_empty() else sb
			_update_status_labels()
			return {"ok": false, "error_code": sb, "error": last_status_message}

	last_error_code = ""
	last_status_message = ""
	if auto_save_to_disk:
		store.save_to_disk()
	refresh_all()
	preset_changed.emit(team)
	return {"ok": true, "equipped": true}


func get_attribute_effect_text(player_idx: int, attr_key: String) -> String:
	var team: TeamPresetScript = get_active_preset()
	if team == null or player_idx < 0 or player_idx >= team.players.size():
		return ""
	var pp: PlayerPresetScript = team.players[player_idx]
	if pp == null:
		return ""
	var attrs: Dictionary = pp.get_active_attributes()
	var val: int = int(attrs.get(attr_key.to_lower(), 0))
	return AttributeFormulasScript.format_attribute_effect(
		attr_key,
		val,
		pp.is_goalkeeper(),
		attrs
	)


func get_validation_result() -> PresetValidatorScript.ValidationResult:
	return PresetValidatorScript.validate_preset(get_active_preset(), false)


func lock_preset_for_pvp_queue(player_uid: String = "local_player") -> Dictionary:
	var preset: TeamPresetScript = get_active_preset()
	var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(preset, false)
	if not val.is_valid:
		last_error_code = val.error_codes[0] if not val.error_codes.is_empty() else "ERR_INVALID_PRESET"
		last_status_message = val.errors[0] if not val.errors.is_empty() else "Preset inválido."
		_update_status_labels()
		return {
			"ok": false,
			"error_code": last_error_code,
			"error_codes": val.error_codes,
			"errors": val.errors,
		}

	is_locked_for_queue = true
	last_error_code = ""
	last_status_message = "Preset travado pré-matchmaking (revelação total no kickoff)."
	var locked_copy: TeamPresetScript = preset.duplicate_preset() as TeamPresetScript
	var msg: Dictionary = ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_QUEUE_ENTER,
		{
			"player_uid": player_uid,
			"preset": PresetSerializerScript.to_dict(locked_copy),
		}
	)
	refresh_all()
	queue_lock_requested.emit(locked_copy, msg)
	return {
		"ok": true,
		"preset": locked_copy,
		"message": msg,
		"total_cost": val.total_cost,
	}


func unlock_from_pvp_queue() -> Dictionary:
	is_locked_for_queue = false
	last_error_code = ""
	last_status_message = "Fila PvP cancelada. Edição liberada."
	var msg: Dictionary = ServerProtocolScript.make_message(ServerProtocolScript.MSG_QUEUE_LEAVE, {})
	refresh_all()
	queue_leave_requested.emit(msg)
	return {"ok": true, "message": msg}


func build_remote_save_presets_message(player_uid: String) -> Dictionary:
	var storage_dict: Dictionary = store.to_storage_dict()
	return ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SAVE_PRESETS,
		{
			"player_uid": player_uid,
			"presets": storage_dict.get("presets", []),
		}
	)


func build_remote_load_presets_message(player_uid: String) -> Dictionary:
	return ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_LOAD_PRESETS,
		{"player_uid": player_uid}
	)


# ------------------------------------------------------------------------------
# Programmatic UI Construction (Safe Headless & WebGL)
# ------------------------------------------------------------------------------
func _make_card_style(bg_col: Color, border_col: Color, radius: int = 10, pad_x: int = 14, pad_y: int = 12, border_w: int = 1) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = bg_col
	st.border_color = border_col
	st.set_border_width_all(border_w)
	st.set_corner_radius_all(radius)
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	return st


func _make_button_style(bg_col: Color, border_col: Color, radius: int = 8, pad_x: int = 10, pad_y: int = 6, border_w: int = 1) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = bg_col
	st.border_color = border_col
	st.set_border_width_all(border_w)
	st.set_corner_radius_all(radius)
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	return st


func _apply_btn_state_style(btn: Button, bg: Color, border: Color, hover_bg: Color, radius: int = 8, pad_x: int = 10, pad_y: int = 6, border_w: int = 1) -> void:
	btn.add_theme_stylebox_override("normal", _make_button_style(bg, border, radius, pad_x, pad_y, border_w))
	btn.add_theme_stylebox_override("hover", _make_button_style(hover_bg, border.lightened(0.18), radius, pad_x, pad_y, border_w))
	btn.add_theme_stylebox_override("pressed", _make_button_style(bg.darkened(0.12), border.lightened(0.25), radius, pad_x, pad_y, border_w))
	btn.add_theme_stylebox_override("disabled", _make_button_style(Color(0.10, 0.12, 0.16, 0.65), Color(0.20, 0.24, 0.30, 0.65), radius, pad_x, pad_y, 1))


func build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = FuticBrandScript.get_theme()

	var bg: ColorRect = ColorRect.new()
	bg.name = "Backdrop"
	bg.color = Color(FuticBrandScript.NIGHT_TURF, 0.92 if _embedded_mode else 0.98)
	_bg_rect = bg
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.offset_left = 0.0
	bg.offset_top = 0.0
	bg.offset_right = 0.0
	bg.offset_bottom = 0.0
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	var root_margin: MarginContainer = MarginContainer.new()
	root_margin.name = "RootMargin"
	root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_margin.offset_left = 0.0
	root_margin.offset_top = 0.0
	root_margin.offset_right = 0.0
	root_margin.offset_bottom = 0.0
	root_margin.mouse_filter = Control.MOUSE_FILTER_STOP
	root_margin.add_theme_constant_override("margin_left", 18)
	root_margin.add_theme_constant_override("margin_right", 18)
	root_margin.add_theme_constant_override("margin_top", 12)
	root_margin.add_theme_constant_override("margin_bottom", 12)
	add_child(root_margin)

	var main_vbox: VBoxContainer = VBoxContainer.new()
	main_vbox.name = "MainVBox"
	main_vbox.add_theme_constant_override("separation", 10)
	root_margin.add_child(main_vbox)

	_build_top_bar(main_vbox)

	var body_hbox: HBoxContainer = HBoxContainer.new()
	body_hbox.name = "BodyHBox"
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override("separation", 16)
	main_vbox.add_child(body_hbox)

	_build_club_and_roster_column(body_hbox)
	_build_allocator_and_skills_column(body_hbox)


func _build_top_bar(parent: VBoxContainer) -> void:
	var header_card: PanelContainer = PanelContainer.new()
	header_card.name = "PresetBarCard"
	header_card.add_theme_stylebox_override("panel", _make_card_style(Color(FuticBrandScript.NIGHT_TURF, 0.97), FuticBrandScript.BRONZE, 3, 12, 8, 1))
	parent.add_child(header_card)

	var bar_1: HBoxContainer = HBoxContainer.new()
	bar_1.name = "PresetBar"
	bar_1.add_theme_constant_override("separation", 6)
	header_card.add_child(bar_1)

	for i: int in range(PresetStoreScript.MAX_SLOTS):
		var slot_btn: Button = Button.new()
		slot_btn.name = "SlotBtn%d" % i
		slot_btn.text = "Slot %d" % (i + 1)
		slot_btn.custom_minimum_size = Vector2(88.0, 32.0)
		slot_btn.clip_text = true
		slot_btn.focus_mode = Control.FOCUS_NONE
		slot_btn.pressed.connect(func() -> void: select_slot(i))
		bar_1.add_child(slot_btn)
		_slot_buttons.append(slot_btn)

	_btn_new_preset = Button.new()
	_btn_new_preset.text = "+ Novo"
	_btn_new_preset.custom_minimum_size = Vector2(68.0, 32.0)
	_btn_new_preset.focus_mode = Control.FOCUS_NONE
	_btn_new_preset.pressed.connect(func() -> void: create_new_preset())
	bar_1.add_child(_btn_new_preset)

	_btn_dup_preset = Button.new()
	_btn_dup_preset.text = "Duplicar"
	_btn_dup_preset.custom_minimum_size = Vector2(72.0, 32.0)
	_btn_dup_preset.focus_mode = Control.FOCUS_NONE
	_btn_dup_preset.pressed.connect(func() -> void: duplicate_current_preset())
	bar_1.add_child(_btn_dup_preset)

	_btn_del_preset = Button.new()
	_btn_del_preset.text = "Excluir"
	_btn_del_preset.custom_minimum_size = Vector2(66.0, 32.0)
	_btn_del_preset.focus_mode = Control.FOCUS_NONE
	_btn_del_preset.pressed.connect(func() -> void: delete_current_preset())
	bar_1.add_child(_btn_del_preset)

	_btn_save_local = Button.new()
	_btn_save_local.text = "Salvar"
	_btn_save_local.custom_minimum_size = Vector2(64.0, 32.0)
	_btn_save_local.focus_mode = Control.FOCUS_NONE
	_btn_save_local.pressed.connect(func() -> void: save_presets())
	bar_1.add_child(_btn_save_local)

	var bar_spacer: Control = Control.new()
	bar_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_1.add_child(bar_spacer)

	var status_row: HBoxContainer = HBoxContainer.new()
	status_row.name = "ValidationRow"
	status_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_theme_constant_override("separation", 10)
	bar_1.add_child(status_row)

	_validation_label = Label.new()
	_validation_label.name = "ValidationLabel"
	_validation_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_validation_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_validation_label.clip_text = true
	_validation_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_validation_label.add_theme_font_size_override("font_size", 12)
	status_row.add_child(_validation_label)

	_btn_lock_queue = Button.new()
	_btn_lock_queue.name = "LockQueueButton"
	_btn_lock_queue.text = "Travar p/ Fila PvP"
	_btn_lock_queue.custom_minimum_size = Vector2(138.0, 26.0)
	_btn_lock_queue.add_theme_font_size_override("font_size", 12)
	_btn_lock_queue.focus_mode = Control.FOCUS_NONE
	_btn_lock_queue.pressed.connect(func() -> void: lock_preset_for_pvp_queue())
	status_row.add_child(_btn_lock_queue)

	_btn_leave_queue = Button.new()
	_btn_leave_queue.name = "LeaveQueueButton"
	_btn_leave_queue.text = "Cancelar Fila PvP"
	_btn_leave_queue.custom_minimum_size = Vector2(138.0, 26.0)
	_btn_leave_queue.add_theme_font_size_override("font_size", 12)
	_btn_leave_queue.focus_mode = Control.FOCUS_NONE
	_btn_leave_queue.visible = false
	_btn_leave_queue.pressed.connect(func() -> void: unlock_from_pvp_queue())
	status_row.add_child(_btn_leave_queue)

	_btn_launch_bot = Button.new()
	_btn_launch_bot.name = "LaunchBotMatchButton"
	_btn_launch_bot.text = "▶ Jogar vs Bot"
	_btn_launch_bot.custom_minimum_size = Vector2(124.0, 32.0)
	_btn_launch_bot.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_primary_cta(_btn_launch_bot, 10, 4)
	_btn_launch_bot.pressed.connect(func() -> void: launch_bot_match_requested.emit(get_active_preset().duplicate_preset() as TeamPresetScript))
	bar_1.add_child(_btn_launch_bot)

	_btn_launch_sandbox = Button.new()
	_btn_launch_sandbox.text = "Sandbox"
	_btn_launch_sandbox.custom_minimum_size = Vector2(80.0, 32.0)
	_btn_launch_sandbox.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_field_button(_btn_launch_sandbox, 10, 4)
	_btn_launch_sandbox.pressed.connect(func() -> void: launch_sandbox_requested.emit(get_active_preset().duplicate_preset() as TeamPresetScript))
	bar_1.add_child(_btn_launch_sandbox)

	_btn_close = Button.new()
	_btn_close.name = "CloseCustomizerButton"
	_btn_close.text = "Fechar"
	_btn_close.custom_minimum_size = Vector2(72.0, 32.0)
	_btn_close.focus_mode = Control.FOCUS_NONE
	_btn_close.visible = not _embedded_mode
	_btn_close.pressed.connect(func() -> void: close_requested.emit())
	bar_1.add_child(_btn_close)

	_budget_card = PanelContainer.new()
	_budget_card.name = "BudgetCard"
	_budget_card.add_theme_stylebox_override("panel", _make_card_style(Color(FuticBrandScript.FIELD, 0.94), FuticBrandScript.GOLD, 3, 14, 8, 2))
	parent.add_child(_budget_card)

	var budget_row: HBoxContainer = HBoxContainer.new()
	budget_row.name = "BudgetRow"
	budget_row.add_theme_constant_override("separation", 14)
	_budget_card.add_child(budget_row)

	_salary_cap_label = Label.new()
	_salary_cap_label.name = "SalaryCapLabel"
	_salary_cap_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_salary_cap_label.add_theme_font_size_override("font_size", 19)
	budget_row.add_child(_salary_cap_label)

	_budget_bar = ProgressBar.new()
	_budget_bar.name = "SalaryCapBar"
	_budget_bar.min_value = 0.0
	_budget_bar.max_value = float(SimConstantsScript.SALARY_CAP_TOTAL)
	_budget_bar.show_percentage = false
	_budget_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_budget_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_budget_bar.custom_minimum_size = Vector2(180.0, 14.0)
	budget_row.add_child(_budget_bar)

	_budget_remaining_label = Label.new()
	_budget_remaining_label.name = "SalaryCapRemainingLabel"
	_budget_remaining_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_budget_remaining_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_budget_remaining_label.add_theme_font_size_override("font_size", 14)
	budget_row.add_child(_budget_remaining_label)

	_btn_reset_budget = Button.new()
	_btn_reset_budget.name = "ResetBudgetButton"
	_btn_reset_budget.text = "↺ Resetar"
	_btn_reset_budget.tooltip_text = "Zera todos os atributos e remove todas as skills do elenco atual (0 / %d pts)." % SimConstantsScript.SALARY_CAP_TOTAL
	_btn_reset_budget.custom_minimum_size = Vector2(96.0, 30.0)
	_btn_reset_budget.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_alert_button(_btn_reset_budget, 10, 4)
	_btn_reset_budget.pressed.connect(func() -> void: reset_all_budget())
	budget_row.add_child(_btn_reset_budget)

func _build_club_and_roster_column(parent: HBoxContainer) -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "ClubRosterScroll"
	scroll.custom_minimum_size = Vector2(252.0, 0.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var card: PanelContainer = PanelContainer.new()
	card.name = "ClubRosterCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_card_style(Color(0.08, 0.11, 0.17, 0.95), Color(0.22, 0.36, 0.56, 0.85), 10, 12, 12, 1))
	scroll.add_child(card)

	var col: VBoxContainer = VBoxContainer.new()
	col.name = "ClubRosterColumn"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)

	# Compact club header summary
	var club_row: HBoxContainer = HBoxContainer.new()
	club_row.add_theme_constant_override("separation", 8)
	col.add_child(club_row)

	var swatch_box: HBoxContainer = HBoxContainer.new()
	swatch_box.add_theme_constant_override("separation", 2)
	club_row.add_child(swatch_box)

	_sidebar_swatch_primary = ColorRect.new()
	_sidebar_swatch_primary.custom_minimum_size = Vector2(12.0, 26.0)
	swatch_box.add_child(_sidebar_swatch_primary)

	_sidebar_swatch_secondary = ColorRect.new()
	_sidebar_swatch_secondary.custom_minimum_size = Vector2(8.0, 26.0)
	swatch_box.add_child(_sidebar_swatch_secondary)

	_sidebar_club_name_lbl = Label.new()
	_sidebar_club_name_lbl.text = "Clube"
	_sidebar_club_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sidebar_club_name_lbl.clip_text = true
	_sidebar_club_name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_sidebar_club_name_lbl.add_theme_font_size_override("font_size", 14)
	club_row.add_child(_sidebar_club_name_lbl)

	var edit_club_btn: Button = Button.new()
	edit_club_btn.name = "SidebarEditClubButton"
	edit_club_btn.text = "Editar"
	edit_club_btn.custom_minimum_size = Vector2(56.0, 26.0)
	edit_club_btn.add_theme_font_size_override("font_size", 12)
	edit_club_btn.focus_mode = Control.FOCUS_NONE
	edit_club_btn.pressed.connect(func() -> void: set_center_tab(3))
	club_row.add_child(edit_club_btn)

	col.add_child(HSeparator.new())

	var roster_lbl: Label = Label.new()
	roster_lbl.text = "ELENCO (6 ATLETAS)"
	roster_lbl.add_theme_font_size_override("font_size", 12)
	roster_lbl.modulate = Color(0.95, 0.86, 0.48, 1.0)
	col.add_child(roster_lbl)

	for i: int in range(SimConstantsScript.TEAM_SIZE):
		var rb: Button = Button.new()
		rb.name = "RosterBtn%d" % i
		rb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		rb.custom_minimum_size = Vector2(0.0, 44.0)
		rb.clip_text = true
		rb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		rb.focus_mode = Control.FOCUS_NONE
		rb.add_theme_font_size_override("font_size", 13)
		rb.pressed.connect(func() -> void: _select_player(i))
		col.add_child(rb)
		_roster_buttons.append(rb)

	col.add_child(HSeparator.new())

	var name_hdr: Label = Label.new()
	name_hdr.text = "Nome do Atleta Selecionado"
	name_hdr.add_theme_font_size_override("font_size", 12)
	name_hdr.modulate = Color(0.76, 0.84, 0.94, 1.0)
	col.add_child(name_hdr)

	_player_name_edit = LineEdit.new()
	_player_name_edit.placeholder_text = "Nome do atleta"
	_player_name_edit.custom_minimum_size = Vector2(0.0, 34.0)
	_player_name_edit.text_changed.connect(func(txt: String) -> void:
		if not _refreshing_ui:
			set_player_name(selected_player_idx, txt)
	)
	col.add_child(_player_name_edit)


func _build_allocator_and_skills_column(parent: HBoxContainer) -> void:
	var workspace: VBoxContainer = VBoxContainer.new()
	workspace.name = "WorkspaceVBox"
	workspace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace.add_theme_constant_override("separation", 10)
	parent.add_child(workspace)

	# 4-Tab Workspace Navigation Bar
	var tab_row: HBoxContainer = HBoxContainer.new()
	tab_row.name = "CenterTabRow"
	tab_row.add_theme_constant_override("separation", 8)
	workspace.add_child(tab_row)

	_btn_tab_attrs = _make_workspace_tab_btn("TabAttrsButton", "Atributos & Skills", 0)
	tab_row.add_child(_btn_tab_attrs)

	_btn_tab_formation = _make_workspace_tab_btn("TabFormationButton", "Formação 2D", 2)
	tab_row.add_child(_btn_tab_formation)

	_btn_tab_appearance = _make_workspace_tab_btn("TabAppearanceButton", "Aparência 3D", 1)
	tab_row.add_child(_btn_tab_appearance)

	_btn_tab_club = _make_workspace_tab_btn("TabClubButton", "Clube & Código", 3)
	tab_row.add_child(_btn_tab_club)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "AllocatorScroll"
	scroll.custom_minimum_size = Vector2(600.0, 0.0)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	workspace.add_child(scroll)

	var col: VBoxContainer = VBoxContainer.new()
	col.name = "AllocatorColumn"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 12)
	scroll.add_child(col)

	_build_attrs_and_skills_tab(col)
	_build_appearance_tab(col)
	_build_formation_tab(col)
	_build_club_and_code_tab(col)


func _make_workspace_tab_btn(btn_name: String, label_txt: String, tab_idx: int) -> Button:
	var btn: Button = Button.new()
	btn.name = btn_name
	btn.text = label_txt
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 38.0)
	btn.add_theme_font_size_override("font_size", 14)
	btn.clip_text = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(func() -> void: set_center_tab(tab_idx))
	return btn


func _build_attrs_and_skills_tab(col: VBoxContainer) -> void:
	_attrs_tab_box = VBoxContainer.new()
	_attrs_tab_box.name = "AttrsTabBox"
	_attrs_tab_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_attrs_tab_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_attrs_tab_box.add_theme_constant_override("separation", 12)
	col.add_child(_attrs_tab_box)

	# Compact Athlete Overview Card
	var overview_card: PanelContainer = PanelContainer.new()
	overview_card.name = "AthleteOverviewCard"
	overview_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.08, 0.12, 0.19, 0.96), Color(0.24, 0.46, 0.78, 0.85), 10, 14, 10, 1))
	_attrs_tab_box.add_child(overview_card)

	var ov_vbox: VBoxContainer = VBoxContainer.new()
	ov_vbox.add_theme_constant_override("separation", 6)
	overview_card.add_child(ov_vbox)

	var ov_top: HBoxContainer = HBoxContainer.new()
	ov_top.add_theme_constant_override("separation", 12)
	ov_vbox.add_child(ov_top)

	_player_summary_label = Label.new()
	_player_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_player_summary_label.add_theme_font_size_override("font_size", 16)
	_player_summary_label.clip_text = true
	ov_top.add_child(_player_summary_label)

	_player_leg_badge_label = Label.new()
	_player_leg_badge_label.add_theme_font_size_override("font_size", 13)
	_player_leg_badge_label.modulate = Color(1.0, 0.86, 0.36, 1.0)
	ov_top.add_child(_player_leg_badge_label)

	_player_cost_bar = ProgressBar.new()
	_player_cost_bar.min_value = 0.0
	_player_cost_bar.max_value = float(SimConstantsScript.MAX_POINTS_PER_PLAYER)
	_player_cost_bar.show_percentage = false
	_player_cost_bar.custom_minimum_size = Vector2(0.0, 8.0)
	ov_vbox.add_child(_player_cost_bar)

	_gk_derived_label = Label.new()
	_gk_derived_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gk_derived_label.add_theme_font_size_override("font_size", 12)
	_gk_derived_label.modulate = Color(0.66, 0.88, 1.0, 1.0)
	ov_vbox.add_child(_gk_derived_label)

	# Side-by-side Split: Attributes (left) | Skills (right)
	var split: HBoxContainer = HBoxContainer.new()
	split.name = "AttrsSkillsSplit"
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	_attrs_tab_box.add_child(split)

	var attrs_card: PanelContainer = PanelContainer.new()
	attrs_card.name = "AttributesCard"
	attrs_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attrs_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	attrs_card.size_flags_stretch_ratio = 1.24
	attrs_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.07, 0.10, 0.16, 0.94), Color(0.22, 0.36, 0.56, 0.85), 10, 14, 12, 1))
	split.add_child(attrs_card)

	var attrs_vbox: VBoxContainer = VBoxContainer.new()
	attrs_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attrs_vbox.add_theme_constant_override("separation", 10)
	attrs_card.add_child(attrs_vbox)

	var attrs_hdr: Label = Label.new()
	attrs_hdr.text = "ATRIBUTOS DO ATLETA"
	attrs_hdr.add_theme_font_size_override("font_size", 14)
	attrs_hdr.modulate = Color(0.95, 0.86, 0.48, 1.0)
	attrs_vbox.add_child(attrs_hdr)

	var attrs_scroll: ScrollContainer = ScrollContainer.new()
	attrs_scroll.name = "AttrsScroll"
	attrs_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attrs_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	attrs_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	attrs_vbox.add_child(attrs_scroll)
	_attr_rows_container = VBoxContainer.new()
	_attr_rows_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_attr_rows_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_attr_rows_container.add_theme_constant_override("separation", 10)
	attrs_scroll.add_child(_attr_rows_container)

	var skills_card: PanelContainer = PanelContainer.new()
	skills_card.name = "SkillsCard"
	skills_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skills_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	skills_card.size_flags_stretch_ratio = 0.86
	skills_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.07, 0.10, 0.16, 0.94), Color(0.22, 0.36, 0.56, 0.85), 10, 14, 12, 1))
	split.add_child(skills_card)

	var skills_vbox: VBoxContainer = VBoxContainer.new()
	skills_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skills_vbox.add_theme_constant_override("separation", 8)
	skills_card.add_child(skills_vbox)

	var sk_hdr_row: HBoxContainer = HBoxContainer.new()
	sk_hdr_row.add_theme_constant_override("separation", 8)
	skills_vbox.add_child(sk_hdr_row)

	var skills_title: Label = Label.new()
	skills_title.text = "SKILLS EQUIPÁVEIS"
	skills_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skills_title.add_theme_font_size_override("font_size", 14)
	skills_title.modulate = Color(0.95, 0.86, 0.48, 1.0)
	sk_hdr_row.add_child(skills_title)

	_skills_count_label = Label.new()
	_skills_count_label.text = "0 / 3"
	_skills_count_label.add_theme_font_size_override("font_size", 13)
	_skills_count_label.modulate = Color(0.55, 0.90, 1.0, 1.0)
	sk_hdr_row.add_child(_skills_count_label)

	var sk_sub: Label = Label.new()
	sk_sub.text = "Máx 3 por atleta • Máx 2 cópias no time"
	sk_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sk_sub.add_theme_font_size_override("font_size", 12)
	sk_sub.modulate = Color(0.68, 0.78, 0.90, 1.0)
	skills_vbox.add_child(sk_sub)

	var skills_scroll: ScrollContainer = ScrollContainer.new()
	skills_scroll.name = "SkillsScroll"
	skills_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skills_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	skills_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	skills_vbox.add_child(skills_scroll)
	_skills_container = VBoxContainer.new()
	_skills_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skills_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_skills_container.add_theme_constant_override("separation", 8)
	skills_scroll.add_child(_skills_container)


func _build_formation_tab(parent: VBoxContainer) -> void:
	_formation_tab_box = PanelContainer.new()
	_formation_tab_box.name = "FormationTabBox"
	_formation_tab_box.visible = false
	_formation_tab_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_formation_tab_box.add_theme_stylebox_override("panel", _make_card_style(Color(0.07, 0.10, 0.16, 0.95), Color(0.22, 0.36, 0.56, 0.85), 10, 16, 14, 1))
	parent.add_child(_formation_tab_box)

	var col: VBoxContainer = VBoxContainer.new()
	col.name = "FormationColumn"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 12)
	_formation_tab_box.add_child(col)

	var title_form: Label = Label.new()
	title_form.text = "Formação & Bolas Paradas"
	title_form.add_theme_font_size_override("font_size", 16)
	title_form.modulate = Color(0.95, 0.86, 0.48, 1.0)
	col.add_child(title_form)

	var mode_row: HBoxContainer = HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	col.add_child(mode_row)

	_btn_mode_kickoff_atk = Button.new()
	_btn_mode_kickoff_atk.name = "BtnModeKickoffAtk"
	_btn_mode_kickoff_atk.text = "Kickoff c/ Bola"
	_btn_mode_kickoff_atk.custom_minimum_size = Vector2(114.0, 34.0)
	_btn_mode_kickoff_atk.focus_mode = Control.FOCUS_NONE
	_btn_mode_kickoff_atk.pressed.connect(func() -> void: _set_board_mode(FormationBoard2DScript.EditMode.KICKOFF_ATTACK))
	mode_row.add_child(_btn_mode_kickoff_atk)

	_btn_mode_kickoff_def = Button.new()
	_btn_mode_kickoff_def.name = "BtnModeKickoffDef"
	_btn_mode_kickoff_def.text = "Kickoff s/ Bola"
	_btn_mode_kickoff_def.custom_minimum_size = Vector2(114.0, 34.0)
	_btn_mode_kickoff_def.focus_mode = Control.FOCUS_NONE
	_btn_mode_kickoff_def.pressed.connect(func() -> void: _set_board_mode(FormationBoard2DScript.EditMode.KICKOFF_DEFENSE))
	mode_row.add_child(_btn_mode_kickoff_def)

	_btn_mode_corner_atk = Button.new()
	_btn_mode_corner_atk.text = "Esc. Ofensivo"
	_btn_mode_corner_atk.custom_minimum_size = Vector2(106.0, 34.0)
	_btn_mode_corner_atk.focus_mode = Control.FOCUS_NONE
	_btn_mode_corner_atk.pressed.connect(func() -> void: _set_board_mode(FormationBoard2DScript.EditMode.CORNER_ATTACK))
	mode_row.add_child(_btn_mode_corner_atk)

	_btn_mode_corner_def = Button.new()
	_btn_mode_corner_def.text = "Esc. Defensivo"
	_btn_mode_corner_def.custom_minimum_size = Vector2(108.0, 34.0)
	_btn_mode_corner_def.focus_mode = Control.FOCUS_NONE
	_btn_mode_corner_def.pressed.connect(func() -> void: _set_board_mode(FormationBoard2DScript.EditMode.CORNER_DEFENSE))
	mode_row.add_child(_btn_mode_corner_def)

	_def_corner_option = OptionButton.new()
	_def_corner_option.custom_minimum_size = Vector2(128.0, 34.0)
	_def_corner_option.focus_mode = Control.FOCUS_NONE
	_def_corner_option.add_item("Canto Sup (0,0)")
	_def_corner_option.add_item("Canto Inf (0,12)")
	_def_corner_option.item_selected.connect(_on_def_corner_selected)
	mode_row.add_child(_def_corner_option)

	_formation_board = FormationBoard2DScript.new()
	_formation_board.edit_mode = FormationBoard2DScript.EditMode.KICKOFF_ATTACK
	_formation_board.custom_minimum_size = Vector2(460.0, 340.0)
	_formation_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_formation_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_formation_board.player_selected.connect(func(idx: int) -> void: _select_player(idx))
	_formation_board.formation_changed.connect(_on_board_formation_changed)
	_formation_board.placement_rejected.connect(_on_board_placement_rejected)
	col.add_child(_formation_board)

	_formation_status_label = Label.new()
	_formation_status_label.text = "Selecione um atleta na esquerda (ou no campo) e clique na casa desejada."
	_formation_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_formation_status_label.modulate = Color(0.76, 0.85, 0.94, 1.0)
	col.add_child(_formation_status_label)


func _build_club_and_code_tab(parent: VBoxContainer) -> void:
	_club_tab_box = HBoxContainer.new()
	_club_tab_box.name = "ClubTabBox"
	_club_tab_box.visible = false
	_club_tab_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_club_tab_box.add_theme_constant_override("separation", 16)
	parent.add_child(_club_tab_box)

	# Left card: Club Identity
	var id_card: PanelContainer = PanelContainer.new()
	id_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.07, 0.10, 0.16, 0.95), Color(0.22, 0.36, 0.56, 0.85), 10, 16, 14, 1))
	_club_tab_box.add_child(id_card)

	var id_col: VBoxContainer = VBoxContainer.new()
	id_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_col.add_theme_constant_override("separation", 10)
	id_card.add_child(id_col)

	var id_hdr: Label = Label.new()
	id_hdr.text = "Identidade do Clube"
	id_hdr.add_theme_font_size_override("font_size", 16)
	id_hdr.modulate = Color(0.95, 0.86, 0.48, 1.0)
	id_col.add_child(id_hdr)

	var p_lbl: Label = Label.new()
	p_lbl.text = "Nome do Preset:"
	p_lbl.modulate = Color(0.76, 0.84, 0.94, 1.0)
	id_col.add_child(p_lbl)
	_preset_name_edit = LineEdit.new()
	_preset_name_edit.placeholder_text = "Nome do Preset"
	_preset_name_edit.custom_minimum_size = Vector2(0.0, 34.0)
	_preset_name_edit.text_changed.connect(_on_club_field_changed)
	id_col.add_child(_preset_name_edit)

	var c_lbl: Label = Label.new()
	c_lbl.text = "Nome do Clube:"
	c_lbl.modulate = Color(0.76, 0.84, 0.94, 1.0)
	id_col.add_child(c_lbl)
	_club_name_edit = LineEdit.new()
	_club_name_edit.placeholder_text = "Nome do Clube"
	_club_name_edit.custom_minimum_size = Vector2(0.0, 34.0)
	_club_name_edit.text_changed.connect(_on_club_field_changed)
	id_col.add_child(_club_name_edit)

	var colors_row: HBoxContainer = HBoxContainer.new()
	colors_row.add_theme_constant_override("separation", 12)
	id_col.add_child(colors_row)

	var lbl_c1: Label = Label.new()
	lbl_c1.text = "Cor 1:"
	colors_row.add_child(lbl_c1)
	_primary_color_btn = ColorPickerButton.new()
	_primary_color_btn.custom_minimum_size = Vector2(64.0, 32.0)
	_primary_color_btn.color_changed.connect(func(_c: Color) -> void: _on_club_controls_committed())
	colors_row.add_child(_primary_color_btn)

	var lbl_c2: Label = Label.new()
	lbl_c2.text = "Cor 2:"
	colors_row.add_child(lbl_c2)
	_secondary_color_btn = ColorPickerButton.new()
	_secondary_color_btn.custom_minimum_size = Vector2(64.0, 32.0)
	_secondary_color_btn.color_changed.connect(func(_c: Color) -> void: _on_club_controls_committed())
	colors_row.add_child(_secondary_color_btn)

	var u_lbl: Label = Label.new()
	u_lbl.text = "Padrão do Uniforme:"
	u_lbl.modulate = Color(0.76, 0.84, 0.94, 1.0)
	id_col.add_child(u_lbl)
	_uniform_option = OptionButton.new()
	_uniform_option.custom_minimum_size = Vector2(0.0, 34.0)
	for pat: String in PresetSerializerScript.UNIFORM_PATTERNS:
		_uniform_option.add_item(_uniform_pattern_label(pat))
	_uniform_option.item_selected.connect(func(_idx: int) -> void: _on_club_controls_committed())
	id_col.add_child(_uniform_option)

	var b_lbl: Label = Label.new()
	b_lbl.text = "Escudo:"
	b_lbl.modulate = Color(0.76, 0.84, 0.94, 1.0)
	id_col.add_child(b_lbl)
	_badge_option = OptionButton.new()
	_badge_option.custom_minimum_size = Vector2(0.0, 34.0)
	for bid: String in PresetSerializerScript.BADGE_IDS:
		_badge_option.add_item(_badge_label(bid))
	_badge_option.item_selected.connect(func(_idx: int) -> void: _on_club_controls_committed())
	id_col.add_child(_badge_option)

	var preview_center: CenterContainer = CenterContainer.new()
	id_col.add_child(preview_center)
	_badge_preview = ClubBadgePreviewScript.new()
	preview_center.add_child(_badge_preview)

	# Right card: Share Code Import / Export
	var share_card: PanelContainer = PanelContainer.new()
	share_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	share_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.07, 0.10, 0.16, 0.95), Color(0.22, 0.36, 0.56, 0.85), 10, 16, 14, 1))
	_club_tab_box.add_child(share_card)

	var sh_col: VBoxContainer = VBoxContainer.new()
	sh_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh_col.add_theme_constant_override("separation", 10)
	share_card.add_child(sh_col)

	var sh_hdr: Label = Label.new()
	sh_hdr.text = "Compartilhar Preset (TTS1)"
	sh_hdr.add_theme_font_size_override("font_size", 16)
	sh_hdr.modulate = Color(0.95, 0.86, 0.48, 1.0)
	sh_col.add_child(sh_hdr)

	var sh_desc: Label = Label.new()
	sh_desc.text = "Exporte seu elenco completo em um código curto ou cole o código de um amigo para importar neste preset."
	sh_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sh_desc.modulate = Color(0.76, 0.85, 0.94, 1.0)
	sh_col.add_child(sh_desc)

	_share_code_edit = LineEdit.new()
	_share_code_edit.name = "ShareCodeEdit"
	_share_code_edit.placeholder_text = "Cole aqui um código TTS1:..."
	_share_code_edit.custom_minimum_size = Vector2(0.0, 36.0)
	sh_col.add_child(_share_code_edit)

	var sh_btns: HBoxContainer = HBoxContainer.new()
	sh_btns.add_theme_constant_override("separation", 10)
	sh_col.add_child(sh_btns)

	_btn_export_code = Button.new()
	_btn_export_code.text = "Exportar Código"
	_btn_export_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_export_code.custom_minimum_size = Vector2(0.0, 36.0)
	_btn_export_code.focus_mode = Control.FOCUS_NONE
	_btn_export_code.pressed.connect(func() -> void: export_current_share_code())
	sh_btns.add_child(_btn_export_code)

	_btn_import_code = Button.new()
	_btn_import_code.text = "Importar Código"
	_btn_import_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_import_code.custom_minimum_size = Vector2(0.0, 36.0)
	_btn_import_code.focus_mode = Control.FOCUS_NONE
	_btn_import_code.pressed.connect(func() -> void: import_share_code(_share_code_edit.text, -1))
	sh_btns.add_child(_btn_import_code)


# ------------------------------------------------------------------------------
# UI Refresh & Event Handlers
# ------------------------------------------------------------------------------
func refresh_all() -> void:
	if not _ui_built:
		return
	_refreshing_ui = true

	var team: TeamPresetScript = get_active_preset()
	var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(team, false)

	for i: int in range(_slot_buttons.size()):
		var btn: Button = _slot_buttons[i]
		if i < store.get_slot_count():
			var p_slot: TeamPresetScript = store.get_preset(i)
			var nm: String = p_slot.preset_name if p_slot != null and not p_slot.preset_name.is_empty() else "Slot %d" % (i + 1)
			var is_active_slot: bool = (i == store.active_index)
			btn.text = nm
			btn.disabled = is_locked_for_queue
			btn.visible = true
			if is_active_slot:
				_apply_btn_state_style(btn, Color(0.16, 0.36, 0.62, 0.98), Color(0.42, 0.78, 1.0, 1.0), Color(0.20, 0.42, 0.72, 1.0), 8, 10, 4, 2)
			else:
				_apply_btn_state_style(btn, Color(0.11, 0.15, 0.22, 0.92), Color(0.24, 0.34, 0.48, 0.85), Color(0.16, 0.22, 0.32, 0.96), 8, 10, 4, 1)
		else:
			btn.visible = false

	_btn_new_preset.disabled = is_locked_for_queue or store.get_slot_count() >= PresetStoreScript.MAX_SLOTS
	_btn_dup_preset.disabled = is_locked_for_queue or store.get_slot_count() >= PresetStoreScript.MAX_SLOTS
	_btn_del_preset.disabled = is_locked_for_queue or store.get_slot_count() <= 1
	_btn_save_local.disabled = is_locked_for_queue
	_btn_import_code.disabled = is_locked_for_queue
	_share_code_edit.editable = not is_locked_for_queue

	_btn_lock_queue.visible = not is_locked_for_queue
	_btn_lock_queue.disabled = not val.is_valid
	_btn_leave_queue.visible = is_locked_for_queue

	_salary_cap_label.text = "ORÇAMENTO DO TIME: %d / %d pts" % [val.total_cost, SimConstantsScript.SALARY_CAP_TOTAL]
	var remaining_pts: int = SimConstantsScript.SALARY_CAP_TOTAL - val.total_cost
	var budget_accent: Color = Color(0.36, 0.94, 0.60, 1.0)
	var budget_bg: Color = Color(0.06, 0.14, 0.12, 0.96)
	var budget_bar_bg: Color = Color(0.06, 0.10, 0.14, 0.96)
	if val.total_cost > SimConstantsScript.SALARY_CAP_TOTAL:
		budget_accent = Color(1.0, 0.36, 0.34, 1.0)
		budget_bg = Color(0.20, 0.06, 0.08, 0.96)
		if _budget_remaining_label != null:
			_budget_remaining_label.text = "EXCEDIDO EM +%d pts!" % (val.total_cost - SimConstantsScript.SALARY_CAP_TOTAL)
	elif val.total_cost == SimConstantsScript.SALARY_CAP_TOTAL:
		budget_accent = Color(1.0, 0.84, 0.28, 1.0)
		budget_bg = Color(0.18, 0.14, 0.05, 0.96)
		if _budget_remaining_label != null:
			_budget_remaining_label.text = "ORÇAMENTO COMPLETO (0 pts restantes)"
	else:
		budget_accent = Color(0.36, 0.94, 0.60, 1.0)
		budget_bg = Color(0.06, 0.14, 0.12, 0.96)
		if _budget_remaining_label != null:
			_budget_remaining_label.text = "Disponível: %d pts  •  Máx/atleta: %d pts" % [remaining_pts, SimConstantsScript.MAX_POINTS_PER_PLAYER]
	_salary_cap_label.modulate = budget_accent
	if _budget_remaining_label != null:
		_budget_remaining_label.modulate = budget_accent.lightened(0.18)
	if _budget_card != null:
		_budget_card.add_theme_stylebox_override("panel", _make_card_style(budget_bg, budget_accent, 10, 14, 8, 2))
	if _budget_bar != null:
		_budget_bar.value = float(clampi(val.total_cost, 0, SimConstantsScript.SALARY_CAP_TOTAL))
		var bar_bg_style: StyleBoxFlat = StyleBoxFlat.new()
		bar_bg_style.bg_color = budget_bar_bg
		bar_bg_style.border_color = budget_accent.darkened(0.35)
		bar_bg_style.set_border_width_all(1)
		bar_bg_style.set_corner_radius_all(6)
		var bar_fill_style: StyleBoxFlat = StyleBoxFlat.new()
		bar_fill_style.bg_color = budget_accent
		bar_fill_style.set_corner_radius_all(6)
		_budget_bar.add_theme_stylebox_override("background", bar_bg_style)
		_budget_bar.add_theme_stylebox_override("fill", bar_fill_style)
	if _btn_reset_budget != null:
		_btn_reset_budget.disabled = is_locked_for_queue or val.total_cost == 0

	if team != null:
		if _sidebar_swatch_primary != null:
			_sidebar_swatch_primary.color = team.primary_color
		if _sidebar_swatch_secondary != null:
			_sidebar_swatch_secondary.color = team.secondary_color
		if _sidebar_club_name_lbl != null:
			_sidebar_club_name_lbl.text = team.club_name if not team.club_name.is_empty() else "Clube"

		if _preset_name_edit.text != team.preset_name:
			_preset_name_edit.text = team.preset_name
		if _club_name_edit.text != team.club_name:
			_club_name_edit.text = team.club_name
		_preset_name_edit.editable = not is_locked_for_queue
		_club_name_edit.editable = not is_locked_for_queue

		_primary_color_btn.color = team.primary_color
		_secondary_color_btn.color = team.secondary_color
		_primary_color_btn.disabled = is_locked_for_queue
		_secondary_color_btn.disabled = is_locked_for_queue

		_select_option_by_id(_uniform_option, PresetSerializerScript.UNIFORM_PATTERNS, team.uniform_pattern)
		_select_option_by_id(_badge_option, PresetSerializerScript.BADGE_IDS, team.badge_id)
		_uniform_option.disabled = is_locked_for_queue
		_badge_option.disabled = is_locked_for_queue

		_badge_preview.configure(team.primary_color, team.secondary_color, team.badge_id, team.uniform_pattern)

		selected_player_idx = clampi(selected_player_idx, 0, maxi(0, team.players.size() - 1))
		for i: int in range(_roster_buttons.size()):
			var rb: Button = _roster_buttons[i]
			if i < team.players.size() and team.players[i] != null:
				var pl: PlayerPresetScript = team.players[i]
				var p_cost: int = PresetValidatorScript.calculate_player_cost(pl)
				var role_tag: String = "GK" if pl.is_goalkeeper() else "L%d" % i
				var is_sel: bool = (i == selected_player_idx)
				rb.text = "[%s] %s  •  %d/%d pts" % [
					role_tag,
					pl.player_name,
					p_cost,
					SimConstantsScript.MAX_POINTS_PER_PLAYER,
				]
				if is_sel:
					_apply_btn_state_style(rb, Color(0.14, 0.34, 0.58, 0.98), Color(0.40, 0.78, 1.0, 1.0), Color(0.18, 0.40, 0.68, 1.0), 8, 10, 6, 2)
				else:
					_apply_btn_state_style(rb, Color(0.10, 0.14, 0.21, 0.90), Color(0.20, 0.28, 0.40, 0.80), Color(0.14, 0.20, 0.30, 0.96), 8, 10, 6, 1)

		var sel_p: PlayerPresetScript = team.players[selected_player_idx] if selected_player_idx < team.players.size() else null
		if sel_p != null:
			if _player_name_edit.text != sel_p.player_name:
				_player_name_edit.text = sel_p.player_name
			_player_name_edit.editable = not is_locked_for_queue
			if _center_tab == 0:
				_rebuild_allocator_rows(team, sel_p)
				_rebuild_skill_buttons(team, sel_p)
			elif _center_tab == 1:
				_refresh_appearance_panel(team, sel_p)

		_sync_workspace_tabs_visual()

		if _center_tab == 2:
			_formation_board.read_only = is_locked_for_queue
			_formation_board.selected_player_idx = selected_player_idx
			_formation_board.bind_preset(team)
			_def_corner_option.disabled = is_locked_for_queue
			var def_corner: Vector2i = team.get_effective_defensive_corner()
			_def_corner_option.select(1 if def_corner.y == SimConstantsScript.GRID_MAX_Y else 0)
			_refresh_formation_mode_buttons()

	_update_status_labels(val)
	_refreshing_ui = false


func _sync_workspace_tabs_visual() -> void:
	if _attrs_tab_box != null:
		_attrs_tab_box.visible = (_center_tab == 0)
	if _appearance_tab_box != null:
		_appearance_tab_box.visible = (_center_tab == 1)
	if _formation_tab_box != null:
		_formation_tab_box.visible = (_center_tab == 2)
	if _club_tab_box != null:
		_club_tab_box.visible = (_center_tab == 3)
	if _preview_stage != null:
		_preview_stage.set_preview_active(_center_tab == 1 and is_visible_in_tree())

	var tab_pairs: Array[Array] = [
		[_btn_tab_attrs, 0],
		[_btn_tab_appearance, 1],
		[_btn_tab_formation, 2],
		[_btn_tab_club, 3],
	]
	for pair: Array in tab_pairs:
		var btn: Button = pair[0] as Button
		var tidx: int = int(pair[1])
		if btn == null:
			continue
		if _center_tab == tidx:
			_apply_btn_state_style(btn, Color(0.16, 0.34, 0.56, 0.98), Color(1.0, 0.84, 0.36, 1.0), Color(0.20, 0.40, 0.64, 1.0), 8, 12, 6, 2)
			btn.modulate = Color(1.0, 0.96, 0.80, 1.0)
		else:
			_apply_btn_state_style(btn, Color(0.09, 0.13, 0.19, 0.90), Color(0.22, 0.34, 0.48, 0.80), Color(0.14, 0.20, 0.30, 0.96), 8, 12, 6, 1)
			btn.modulate = Color(0.80, 0.86, 0.94, 1.0)


func _refresh_formation_mode_buttons() -> void:
	if _formation_board == null:
		return
	var cur_mode: int = _formation_board.edit_mode
	var mode_pairs: Array[Array] = [
		[_btn_mode_kickoff_atk, FormationBoard2DScript.EditMode.KICKOFF_ATTACK],
		[_btn_mode_kickoff_def, FormationBoard2DScript.EditMode.KICKOFF_DEFENSE],
		[_btn_mode_corner_atk, FormationBoard2DScript.EditMode.CORNER_ATTACK],
		[_btn_mode_corner_def, FormationBoard2DScript.EditMode.CORNER_DEFENSE],
	]
	for pair: Array in mode_pairs:
		var btn: Button = pair[0] as Button
		var m_id: int = int(pair[1])
		if btn == null:
			continue
		if cur_mode == m_id:
			_apply_btn_state_style(btn, Color(0.16, 0.36, 0.60, 0.98), Color(0.45, 0.80, 1.0, 1.0), Color(0.20, 0.42, 0.68, 1.0), 8, 10, 5, 2)
		else:
			_apply_btn_state_style(btn, Color(0.10, 0.14, 0.21, 0.92), Color(0.22, 0.32, 0.46, 0.82), Color(0.15, 0.21, 0.30, 0.96), 8, 10, 5, 1)


func _rebuild_allocator_rows(team: TeamPresetScript, pp: PlayerPresetScript) -> void:
	var p_cost: int = PresetValidatorScript.calculate_player_cost(pp)
	var leg_cnt: int = PresetValidatorScript.count_legendary_attributes(pp)
	var role_txt: String = "Goleiro" if pp.is_goalkeeper() else "Linha"
	_player_summary_label.text = "%s (%s)  •  %d / %d pts" % [
		pp.player_name,
		role_txt,
		p_cost,
		SimConstantsScript.MAX_POINTS_PER_PLAYER,
	]
	if _player_leg_badge_label != null:
		_player_leg_badge_label.text = "Lendários: %d / %d" % [leg_cnt, SimConstantsScript.MAX_LEGENDARY_ATTRS_PER_PLAYER]
		_player_leg_badge_label.modulate = Color(1.0, 0.84, 0.32, 1.0) if leg_cnt > 0 else Color(0.76, 0.84, 0.92, 1.0)
	if _player_cost_bar != null:
		_player_cost_bar.value = float(clampi(p_cost, 0, SimConstantsScript.MAX_POINTS_PER_PLAYER))

	if pp.is_goalkeeper():
		_gk_derived_label.visible = true
		_gk_derived_label.text = "Atributos GK fora da área → DEF_GK: %d  |  DRI_GK: %d" % [
			pp.get_effective_def(),
			pp.get_effective_dri(),
		]
	else:
		_gk_derived_label.visible = false

	for child: Node in _attr_rows_container.get_children():
		child.queue_free()
	_attr_row_widgets.clear()

	var keys: Array[String] = GK_ATTR_KEYS if pp.is_goalkeeper() else OUTFIELD_ATTR_KEYS
	var attrs: Dictionary = pp.get_active_attributes()

	for attr_key: String in keys:
		var val: int = int(attrs.get(attr_key, 0))
		var tier_lbl_str: String = PresetValidatorScript.attribute_tier_label(val)
		var tier_color: Color = Color(0.92, 0.96, 1.0, 1.0)
		var card_border: Color = Color(0.22, 0.34, 0.50, 0.82)
		if val >= 18:
			tier_color = Color(1.0, 0.84, 0.30, 1.0)
			card_border = Color(0.96, 0.78, 0.28, 0.92)
		elif val >= 15:
			tier_color = Color(0.46, 0.88, 1.0, 1.0)
			card_border = Color(0.32, 0.72, 0.96, 0.90)

		var attr_card: PanelContainer = PanelContainer.new()
		attr_card.name = "AttrCard_%s" % attr_key
		attr_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.09, 0.13, 0.20, 0.94), card_border, 8, 10, 8, 1))
		_attr_rows_container.add_child(attr_card)

		var row_box: VBoxContainer = VBoxContainer.new()
		row_box.add_theme_constant_override("separation", 5)
		attr_card.add_child(row_box)

		var top_line: HBoxContainer = HBoxContainer.new()
		top_line.add_theme_constant_override("separation", 8)
		row_box.add_child(top_line)

		var label_stack: VBoxContainer = VBoxContainer.new()
		label_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label_stack.add_theme_constant_override("separation", 1)
		top_line.add_child(label_stack)

		var name_lbl: Label = Label.new()
		name_lbl.text = str(ATTR_DISPLAY_NAMES.get(attr_key, attr_key.to_upper()))
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.clip_text = true
		label_stack.add_child(name_lbl)

		var tier_lbl: Label = Label.new()
		tier_lbl.text = "%s • %d pts" % [tier_lbl_str, PresetValidatorScript.attribute_cost(val)]
		tier_lbl.add_theme_font_size_override("font_size", 11)
		tier_lbl.modulate = tier_color
		label_stack.add_child(tier_lbl)

		var controls_row: HBoxContainer = HBoxContainer.new()
		controls_row.add_theme_constant_override("separation", 6)
		top_line.add_child(controls_row)

		var btn_minus: Button = Button.new()
		btn_minus.name = "AttrMinus_%s" % attr_key
		btn_minus.text = "−"
		btn_minus.custom_minimum_size = Vector2(42.0, 36.0)
		btn_minus.add_theme_font_size_override("font_size", 18)
		btn_minus.focus_mode = Control.FOCUS_NONE
		btn_minus.disabled = is_locked_for_queue or val <= SimConstantsScript.ATTR_MIN
		_apply_btn_state_style(btn_minus, Color(0.24, 0.16, 0.18, 0.96), Color(0.72, 0.36, 0.40, 0.88), Color(0.36, 0.20, 0.24, 1.0), 7, 6, 4, 1)
		btn_minus.pressed.connect(func() -> void:
			set_player_attribute(selected_player_idx, attr_key, val - 1, true)
		)
		controls_row.add_child(btn_minus)

		var val_lbl: Label = Label.new()
		val_lbl.custom_minimum_size = Vector2(40.0, 36.0)
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		val_lbl.add_theme_font_size_override("font_size", 18)
		val_lbl.modulate = tier_color
		val_lbl.text = "%d" % val
		controls_row.add_child(val_lbl)

		var btn_plus: Button = Button.new()
		btn_plus.name = "AttrPlus_%s" % attr_key
		var step_cost: int = PresetValidatorScript.attribute_step_cost(val)
		btn_plus.text = "+ (%d)" % step_cost if val < SimConstantsScript.ATTR_MAX else "MAX"
		btn_plus.custom_minimum_size = Vector2(78.0, 36.0)
		btn_plus.add_theme_font_size_override("font_size", 14)
		btn_plus.focus_mode = Control.FOCUS_NONE
		btn_plus.disabled = is_locked_for_queue or val >= SimConstantsScript.ATTR_MAX
		_apply_btn_state_style(btn_plus, Color(0.12, 0.36, 0.28, 0.96), Color(0.32, 0.84, 0.62, 0.90), Color(0.16, 0.46, 0.36, 1.0), 7, 8, 4, 1)
		btn_plus.pressed.connect(func() -> void:
			set_player_attribute(selected_player_idx, attr_key, val + 1, true)
		)
		controls_row.add_child(btn_plus)

		var lvl_bar: ProgressBar = ProgressBar.new()
		lvl_bar.min_value = float(SimConstantsScript.ATTR_MIN)
		lvl_bar.max_value = float(SimConstantsScript.ATTR_MAX)
		lvl_bar.value = float(val)
		lvl_bar.show_percentage = false
		lvl_bar.custom_minimum_size = Vector2(0.0, 5.0)
		row_box.add_child(lvl_bar)

		var desc_txt: String = str(ATTR_DESCRIPTIONS.get(attr_key, ""))
		if not desc_txt.is_empty():
			var desc_lbl: Label = Label.new()
			desc_lbl.name = "AttrDesc_%s" % attr_key
			desc_lbl.text = desc_txt
			desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc_lbl.add_theme_font_size_override("font_size", 11)
			desc_lbl.modulate = Color(0.84, 0.90, 0.98, 0.95)
			row_box.add_child(desc_lbl)

		var effect_lbl: Label = Label.new()
		effect_lbl.text = AttributeFormulasScript.format_attribute_effect(
			attr_key,
			val,
			pp.is_goalkeeper(),
			attrs
		)
		effect_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		effect_lbl.add_theme_font_size_override("font_size", 12)
		effect_lbl.modulate = Color(0.56, 0.86, 0.96, 1.0)
		row_box.add_child(effect_lbl)

		_attr_row_widgets[attr_key] = {
			"minus": btn_minus,
			"plus": btn_plus,
			"value": val_lbl,
			"effect": effect_lbl,
		}


func _rebuild_skill_buttons(team: TeamPresetScript, pp: PlayerPresetScript) -> void:
	for child: Node in _skills_container.get_children():
		child.queue_free()
	_skill_buttons.clear()

	if _skills_count_label != null:
		_skills_count_label.text = "%d / %d" % [pp.skills.size(), SimConstantsScript.MAX_SKILLS_PER_PLAYER]
		_skills_count_label.modulate = Color(0.45, 0.96, 0.65, 1.0) if pp.skills.size() > 0 else Color(0.70, 0.80, 0.90, 1.0)

	var team_counts: Dictionary = PresetValidatorScript.get_team_skill_counts(team)
	var skill_ids: Array[String] = []
	for sid_var: Variant in SimConstantsScript.SKILL_CATALOG.keys():
		var sid: String = str(sid_var)
		if SimConstantsScript.get_skill_role(sid) == pp.role:
			skill_ids.append(sid)
	skill_ids.sort()

	for sid: String in skill_ids:
		var info: Dictionary = SimConstantsScript.get_skill_info(sid)
		var equipped: bool = pp.skills.has(sid)
		var team_cnt: int = int(team_counts.get(sid, 0))
		var at_team_cap: bool = (not equipped and team_cnt >= SimConstantsScript.MAX_SKILL_COPIES_PER_TEAM)
		var skill_name: String = str(info.get("name", sid))
		var skill_cost: int = int(info.get("cost", 0))
		var skill_cd: int = int(info.get("cooldown", 0))
		var skill_desc: String = str(info.get("description", ""))

		var card_bg: Color = Color(0.08, 0.13, 0.20, 0.96)
		var card_border: Color = Color(0.22, 0.36, 0.56, 0.85)
		if equipped:
			card_bg = Color(0.08, 0.20, 0.15, 0.96)
			card_border = Color(0.32, 0.86, 0.54, 0.95)
		elif at_team_cap:
			card_bg = Color(0.14, 0.10, 0.12, 0.90)
			card_border = Color(0.46, 0.26, 0.28, 0.82)

		var skill_card: PanelContainer = PanelContainer.new()
		skill_card.name = "SkillCard_%s" % sid
		skill_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		skill_card.add_theme_stylebox_override("panel", _make_card_style(card_bg, card_border, 8, 8, 6, 1))
		_skills_container.add_child(skill_card)

		var card_vbox: VBoxContainer = VBoxContainer.new()
		card_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_vbox.add_theme_constant_override("separation", 4)
		skill_card.add_child(card_vbox)

		var btn: Button = Button.new()
		btn.name = "SkillBtn_%s" % sid
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0.0, 48.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 13)
		btn.tooltip_text = "%s (%d pts • CD %d)\n%s" % [skill_name, skill_cost, skill_cd, skill_desc]
		var prefix: String = "★ " if equipped else ("✕ " if at_team_cap else "+ ")
		btn.text = "%s%s\n%d pts • CD %d • Time %d/%d" % [
			prefix,
			skill_name,
			skill_cost,
			skill_cd,
			team_cnt,
			SimConstantsScript.MAX_SKILL_COPIES_PER_TEAM,
		]
		if equipped:
			_apply_btn_state_style(btn, Color(0.14, 0.38, 0.28, 0.96), Color(0.36, 0.90, 0.58, 1.0), Color(0.18, 0.46, 0.34, 1.0), 7, 10, 5, 2)
			btn.modulate = Color(0.92, 1.0, 0.94, 1.0)
		elif at_team_cap:
			_apply_btn_state_style(btn, Color(0.16, 0.12, 0.14, 0.85), Color(0.50, 0.28, 0.30, 0.80), Color(0.22, 0.15, 0.17, 0.92), 7, 10, 5, 1)
			btn.modulate = Color(0.76, 0.68, 0.70, 1.0)
		else:
			_apply_btn_state_style(btn, Color(0.10, 0.15, 0.23, 0.94), Color(0.26, 0.44, 0.66, 0.88), Color(0.15, 0.22, 0.34, 0.98), 7, 10, 5, 1)
			btn.modulate = Color(0.92, 0.96, 1.0, 1.0)
		btn.disabled = is_locked_for_queue
		btn.pressed.connect(func() -> void: toggle_player_skill(selected_player_idx, sid))
		card_vbox.add_child(btn)
		_skill_buttons[sid] = btn

		if not skill_desc.is_empty():
			var desc_lbl: Label = Label.new()
			desc_lbl.name = "SkillDesc_%s" % sid
			desc_lbl.text = skill_desc
			desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			desc_lbl.add_theme_font_size_override("font_size", 11)
			desc_lbl.modulate = Color(0.74, 0.84, 0.94, 1.0)
			card_vbox.add_child(desc_lbl)


func _update_status_labels(val: PresetValidatorScript.ValidationResult = null) -> void:
	if _validation_label == null:
		return
	var v: PresetValidatorScript.ValidationResult = val if val != null else get_validation_result()
	if is_locked_for_queue:
		_validation_label.text = "STATUS: TRAVADO PARA FILA PvP (revelação total apenas no kickoff)"
		_validation_label.modulate = Color(1.0, 0.86, 0.36, 1.0)
		return
	if not v.is_valid:
		_validation_label.text = "INVÁLIDO: " + v.errors[0]
		_validation_label.modulate = Color(1.0, 0.48, 0.44, 1.0)
	elif not last_status_message.is_empty():
		_validation_label.text = "VÁLIDO • " + last_status_message
		_validation_label.modulate = Color(0.58, 0.94, 0.70, 1.0)
	else:
		_validation_label.text = "VÁLIDO • Pronto para jogar ou travar na fila PvP."
		_validation_label.modulate = Color(0.58, 0.94, 0.70, 1.0)


func _select_player(idx: int) -> void:
	selected_player_idx = clampi(idx, 0, SimConstantsScript.TEAM_SIZE - 1)
	refresh_all()


func _set_board_mode(mode: int) -> void:
	if _formation_board != null:
		_formation_board.set_edit_mode(mode)
	_refresh_formation_mode_buttons()
	if _formation_status_label != null:
		if mode == FormationBoard2DScript.EditMode.CORNER_DEFENSE:
			_formation_status_label.text = "Escanteio Defensivo: posicionamento bloqueado na zona <= 2,5 casas do canto."
		elif mode == FormationBoard2DScript.EditMode.CORNER_ATTACK:
			_formation_status_label.text = "Escanteio Ofensivo: posicione cobrador e receptores."
		else:
			_formation_status_label.text = "Formação Inicial: atletas devem ficar na própria metade (x: 0..10)."


func _on_def_corner_selected(index: int) -> void:
	if _refreshing_ui or is_locked_for_queue or _formation_board == null:
		return
	var team: TeamPresetScript = get_active_preset()
	if team == null:
		return
	var corners: Array[Vector2i] = SimConstantsScript.get_defensive_corners(team.team_side)
	if index >= 0 and index < corners.size():
		_formation_board.set_defensive_corner(corners[index])
		refresh_all()
		preset_changed.emit(team)


func _on_board_formation_changed(_mode: int, _player_idx: int, cell: Vector2i) -> void:
	if _formation_status_label != null:
		_formation_status_label.text = "Atleta posicionado em %s." % [str(cell)]
	if auto_save_to_disk:
		store.save_to_disk()
	refresh_all()
	preset_changed.emit(get_active_preset())


func _on_board_placement_rejected(_player_idx: int, _cell: Vector2i, error_code: String, error_msg: String) -> void:
	last_error_code = error_code
	last_status_message = error_msg
	if _formation_status_label != null:
		_formation_status_label.text = "BLOQUEADO [%s]: %s" % [error_code, error_msg]
	_update_status_labels()


func _on_club_field_changed(_new_text: String) -> void:
	if not _refreshing_ui:
		_on_club_controls_committed()


func _on_club_controls_committed() -> void:
	if _refreshing_ui or is_locked_for_queue:
		return
	var pat: String = PresetSerializerScript.UNIFORM_PATTERNS[_uniform_option.selected] if _uniform_option.selected >= 0 and _uniform_option.selected < PresetSerializerScript.UNIFORM_PATTERNS.size() else "solid"
	var bid: String = PresetSerializerScript.BADGE_IDS[_badge_option.selected] if _badge_option.selected >= 0 and _badge_option.selected < PresetSerializerScript.BADGE_IDS.size() else "shield_classic"
	set_club_identity(
		_preset_name_edit.text,
		_club_name_edit.text,
		_primary_color_btn.color,
		_secondary_color_btn.color,
		bid,
		pat
	)


func _select_option_by_id(opt: OptionButton, ids: Array[String], target: String) -> void:
	for i: int in range(opt.item_count):
		if i < ids.size() and ids[i] == target:
			opt.select(i)
			return
	if opt.item_count > 0:
		opt.select(0)


static func _uniform_pattern_label(pattern_id: String) -> String:
	match pattern_id:
		"solid":
			return "Sólido"
		"vertical_stripes":
			return "Listras Verticais"
		"horizontal_hoops":
			return "Cercados Horizontais"
		"diagonal_sash":
			return "Faixa Diagonal"
		"halves":
			return "Metades"
		"chest_band":
			return "Faixa no Peito"
		"chevron":
			return "Chevron"
		"raglan_sleeves":
			return "Mangas Raglan"
		_:
			return pattern_id


static func _badge_label(badge_id: String) -> String:
	match badge_id:
		"shield_classic":
			return "Escudo Clássico"
		"crest_stripes":
			return "Faixas de Cresta"
		"diamond_star":
			return "Estrela Diamante"
		"crown_fc":
			return "Coroa FC"
		"hex_tactical":
			return "Hex Tático"
		"roundel":
			return "Roundel"
		"winged_crest":
			return "Cresta Alada"
		"star_spangled":
			return "Espangado de Estrelas"
		"chevron_shield":
			return "Escudo Chevron"
		"default":
			return "Padrão"
		_:
			return badge_id


func _apply_store_op_feedback(res: Dictionary, success_msg: String) -> void:
	if bool(res.get("ok", false)):
		last_error_code = ""
		last_status_message = success_msg
	else:
		last_error_code = str(res.get("error_code", ""))
		var errs: Variant = res.get("errors", [])
		if errs is Array and not (errs as Array).is_empty():
			last_status_message = str((errs as Array)[0])
		else:
			last_status_message = str(res.get("error", last_error_code))


# ------------------------------------------------------------------------------
# Modular Athlete Appearance Public API & 3D Preview Panel
# ------------------------------------------------------------------------------
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _preview_stage != null:
		_preview_stage.set_preview_active(_center_tab == 1 and is_visible_in_tree())


func reset_all_budget() -> bool:
	if is_locked_for_queue:
		last_error_code = ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED
		return false
	var team: TeamPresetScript = get_active_preset()
	if team == null:
		return false
	for pp: PlayerPresetScript in team.players:
		if pp == null:
			continue
		pp.mov = 0
		pp.pas = 0
		pp.pot = 0
		pp.fin = 0
		pp.dri = 0
		pp.def = 0
		pp.fis = 0
		pp.alc = 0
		pp.fir = 0
		pp.skills.clear()
	last_error_code = ""
	last_status_message = "Orçamento resetado (0 / %d pts)." % SimConstantsScript.SALARY_CAP_TOTAL
	if auto_save_to_disk:
		store.save_to_disk()
	refresh_all()
	preset_changed.emit(team)
	return true


func set_center_tab(tab_idx: int) -> void:
	var next_tab: int = clampi(tab_idx, 0, 3)
	_center_tab = next_tab
	_sync_workspace_tabs_visual()
	var team: TeamPresetScript = get_active_preset()
	if team != null:
		var sel_p: PlayerPresetScript = team.players[selected_player_idx] if selected_player_idx < team.players.size() else null
		if _center_tab == 0 and sel_p != null:
			_rebuild_allocator_rows(team, sel_p)
			_rebuild_skill_buttons(team, sel_p)
		elif _center_tab == 1 and sel_p != null:
			_refresh_appearance_panel(team, sel_p)
		elif _center_tab == 2:
			_formation_board.read_only = is_locked_for_queue
			_formation_board.selected_player_idx = selected_player_idx
			_formation_board.bind_preset(team)
			_def_corner_option.disabled = is_locked_for_queue
			var def_corner: Vector2i = team.get_effective_defensive_corner()
			_def_corner_option.select(1 if def_corner.y == SimConstantsScript.GRID_MAX_Y else 0)
			_refresh_formation_mode_buttons()
	if _preview_stage != null:
		_preview_stage.set_preview_active(_center_tab == 1 and is_visible_in_tree())


func set_player_appearance_field(player_idx: int, key: String, value: Variant) -> bool:
	if is_locked_for_queue:
		last_error_code = ServerProtocolScript.ERR_PRESET_ALREADY_LOCKED
		return false
	var team: TeamPresetScript = get_active_preset()
	if team == null or player_idx < 0 or player_idx >= team.players.size():
		return false
	var pp: PlayerPresetScript = team.players[player_idx]
	if pp == null:
		return false
	var resolved: Dictionary = AthleteAppearanceScript.resolve_appearance(pp.appearance, player_idx, pp.is_goalkeeper())
	resolved[key] = value
	pp.appearance = AthleteAppearanceScript.resolve_appearance(resolved, player_idx, pp.is_goalkeeper())
	if auto_save_to_disk:
		store.save_to_disk()
	refresh_all()
	preset_changed.emit(team)
	return true


func _select_option_by_metadata(opt: OptionButton, target_id: String) -> void:
	if opt == null:
		return
	for i: int in range(opt.item_count):
		if str(opt.get_item_metadata(i)) == target_id:
			opt.select(i)
			return
	if opt.item_count > 0:
		opt.select(0)


func randomize_player_appearance(player_idx: int) -> bool:
	if is_locked_for_queue:
		return false
	var team: TeamPresetScript = get_active_preset()
	if team == null or player_idx < 0 or player_idx >= team.players.size():
		return false
	var pp: PlayerPresetScript = team.players[player_idx]
	if pp == null:
		return false
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var hair_palette: Array[Color] = [
		Color(0.14, 0.10, 0.08, 1.0),
		Color(0.38, 0.22, 0.12, 1.0),
		Color(0.84, 0.62, 0.22, 1.0),
		Color(0.84, 0.24, 0.22, 1.0),
		Color(0.12, 0.62, 0.72, 1.0),
		Color(0.56, 0.26, 0.82, 1.0),
	]
	var acc_palette: Array[Color] = [
		Color(0.98, 0.82, 0.16, 1.0),
		Color(0.96, 0.97, 0.98, 1.0),
		Color(0.96, 0.42, 0.40, 1.0),
		Color(0.18, 0.74, 0.48, 1.0),
		Color(0.18, 0.22, 0.26, 1.0),
	]
	var h_base: Color = hair_palette[rng.randi() % hair_palette.size()]
	var h_tip: Color = h_base.lerp(hair_palette[rng.randi() % hair_palette.size()], 0.65).lightened(0.15)
	var new_app: Dictionary = {
		"jersey_number": rng.randi_range(1, 99),
		"skin_color": AthleteAppearanceScript.SKIN_PALETTE[rng.randi() % AthleteAppearanceScript.SKIN_PALETTE.size()],
		"eye_style": rng.randi() % AthleteAppearanceScript.EYE_STYLES.size(),
		"eye_color": acc_palette[rng.randi() % acc_palette.size()],
		"brow_style": rng.randi() % AthleteAppearanceScript.BROW_STYLES.size(),
		"brow_color": h_base,
		"nose_style": rng.randi() % AthleteAppearanceScript.NOSE_STYLES.size(),
		"mouth_style": rng.randi() % AthleteAppearanceScript.MOUTH_STYLES.size(),
		"eye_scale": rng.randf_range(0.88, 1.18),
		"eye_pos_y": rng.randf_range(-0.06, 0.06),
		"eye_spacing": rng.randf_range(-0.06, 0.06),
		"brow_scale": rng.randf_range(0.88, 1.18),
		"brow_pos_y": rng.randf_range(-0.05, 0.05),
		"nose_scale": rng.randf_range(0.85, 1.20),
		"nose_pos_y": rng.randf_range(-0.04, 0.04),
		"mouth_scale": rng.randf_range(0.88, 1.18),
		"mouth_pos_y": rng.randf_range(-0.04, 0.04),
		"body_height": rng.randf_range(0.90, 1.10),
		"body_weight": rng.randf_range(0.88, 1.16),
		"head_shape": AthleteAppearanceScript.MODULAR_HEAD_SHAPES[rng.randi() % AthleteAppearanceScript.MODULAR_HEAD_SHAPES.size()],
		"show_blush": rng.randf() < 0.18,
		"bandage_mode": rng.randi() % AthleteAppearanceScript.BANDAGE_MODES.size() if rng.randf() > 0.55 else 0,
		"torso_style": AthleteAppearanceScript.MODULAR_TORSO_STYLES[rng.randi() % AthleteAppearanceScript.MODULAR_TORSO_STYLES.size()],
		"hair_style": AthleteAppearanceScript.MODULAR_HAIR_STYLES[rng.randi() % AthleteAppearanceScript.MODULAR_HAIR_STYLES.size()],
		"hair_base_color": h_base,
		"hair_tip_color": h_tip,
		"hair_grad_height": rng.randf_range(-0.05, 0.25),
		"hair_grad_softness": rng.randf_range(0.04, 0.18),
		"head_accessory": AthleteAppearanceScript.MODULAR_HEAD_ACCESSORIES[rng.randi() % AthleteAppearanceScript.MODULAR_HEAD_ACCESSORIES.size()],
		"head_accessory_color": acc_palette[rng.randi() % acc_palette.size()],
		"head_acc_offset": Vector3.ZERO,
		"head_acc_rot_deg": Vector3.ZERO,
		"head_acc_scale": Vector3.ONE,
		"face_accessory": AthleteAppearanceScript.MODULAR_FACE_ACCESSORIES[rng.randi() % AthleteAppearanceScript.MODULAR_FACE_ACCESSORIES.size()],
		"face_accessory_color": acc_palette[rng.randi() % acc_palette.size()],
		"face_lens_color": acc_palette[rng.randi() % acc_palette.size()],
		"face_acc_offset": Vector3.ZERO,
		"face_acc_rot_deg": Vector3.ZERO,
		"face_acc_scale": Vector3.ONE,
		"left_knee_pad": rng.randf() > 0.55,
		"right_knee_pad": rng.randf() > 0.55,
		"left_wristband": rng.randf() > 0.55,
		"right_wristband": rng.randf() > 0.55,
		"cleat_style": AthleteAppearanceScript.MODULAR_CLEAT_STYLES[rng.randi() % AthleteAppearanceScript.MODULAR_CLEAT_STYLES.size()],
		"cleat_color": acc_palette[rng.randi() % acc_palette.size()],
	}
	pp.appearance = AthleteAppearanceScript.resolve_appearance(new_app, player_idx, pp.is_goalkeeper())
	if auto_save_to_disk:
		store.save_to_disk()
	refresh_all()
	preset_changed.emit(team)
	return true


func reset_player_appearance(player_idx: int) -> bool:
	if is_locked_for_queue:
		return false
	var team: TeamPresetScript = get_active_preset()
	if team == null or player_idx < 0 or player_idx >= team.players.size():
		return false
	var pp: PlayerPresetScript = team.players[player_idx]
	if pp == null:
		return false
	pp.appearance = {}
	if auto_save_to_disk:
		store.save_to_disk()
	refresh_all()
	preset_changed.emit(team)
	return true


func _build_appearance_tab(parent: VBoxContainer) -> void:
	_appearance_tab_box = HBoxContainer.new()
	_appearance_tab_box.name = "AppearanceTabBox"
	_appearance_tab_box.visible = false
	_appearance_tab_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_appearance_tab_box.add_theme_constant_override("separation", 16)
	parent.add_child(_appearance_tab_box)

	var left_card: PanelContainer = PanelContainer.new()
	left_card.custom_minimum_size = Vector2(300.0, 0.0)
	left_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.07, 0.10, 0.16, 0.95), Color(0.22, 0.36, 0.56, 0.85), 10, 14, 12, 1))
	_appearance_tab_box.add_child(left_card)

	var left_col: VBoxContainer = VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 10)
	left_card.add_child(left_col)

	var prev_hdr: Label = Label.new()
	prev_hdr.text = "Pré-visualização 3D"
	prev_hdr.add_theme_font_size_override("font_size", 14)
	prev_hdr.modulate = Color(0.95, 0.86, 0.48, 1.0)
	left_col.add_child(prev_hdr)

	_preview_stage = AthletePreviewStageScript.new()
	_preview_stage.name = "AthletePreviewStage"
	_preview_stage.custom_minimum_size = Vector2(260.0, 260.0)
	left_col.add_child(_preview_stage)

	var expr_row: HBoxContainer = HBoxContainer.new()
	expr_row.add_theme_constant_override("separation", 4)
	left_col.add_child(expr_row)
	var expr_labels: Array[String] = ["Neutro", "Foco", "Carrinho", "Def.", "Gol"]
	for e_i: int in range(expr_labels.size()):
		var eb: Button = Button.new()
		eb.text = expr_labels[e_i]
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eb.add_theme_font_size_override("font_size", 12)
		eb.focus_mode = Control.FOCUS_NONE
		eb.pressed.connect(func() -> void:
			if _preview_stage != null:
				_preview_stage.set_preview_expression(e_i)
		)
		expr_row.add_child(eb)

	var btn_randomize_app: Button = Button.new()
	btn_randomize_app.name = "RandomizeAthleteBtn"
	btn_randomize_app.text = "Aleatorizar Atleta"
	btn_randomize_app.custom_minimum_size = Vector2(0.0, 34.0)
	btn_randomize_app.focus_mode = Control.FOCUS_NONE
	btn_randomize_app.pressed.connect(func() -> void: randomize_player_appearance(selected_player_idx))
	left_col.add_child(btn_randomize_app)

	var btn_reset_app: Button = Button.new()
	btn_reset_app.text = "Restaurar Arquétipo Padrão"
	btn_reset_app.custom_minimum_size = Vector2(0.0, 34.0)
	btn_reset_app.focus_mode = Control.FOCUS_NONE
	btn_reset_app.pressed.connect(func() -> void: reset_player_appearance(selected_player_idx))
	left_col.add_child(btn_reset_app)

	var right_card: PanelContainer = PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.07, 0.10, 0.16, 0.95), Color(0.22, 0.36, 0.56, 0.85), 10, 14, 12, 1))
	_appearance_tab_box.add_child(right_card)

	var ctrl_scroll: ScrollContainer = ScrollContainer.new()
	ctrl_scroll.name = "AppearanceControlsScroll"
	ctrl_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ctrl_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ctrl_scroll.custom_minimum_size = Vector2(0.0, 360.0)
	right_card.add_child(ctrl_scroll)

	var ctrl_col: VBoxContainer = VBoxContainer.new()
	ctrl_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl_col.add_theme_constant_override("separation", 8)
	ctrl_scroll.add_child(ctrl_col)
	_appearance_controls_box = ctrl_col

	var ctrl_hdr: Label = Label.new()
	ctrl_hdr.text = "Personalização Visual"
	ctrl_hdr.add_theme_font_size_override("font_size", 14)
	ctrl_hdr.modulate = Color(0.95, 0.86, 0.48, 1.0)
	ctrl_col.add_child(ctrl_hdr)

	# Jersey number + Skin color
	var row_num: HBoxContainer = HBoxContainer.new()
	row_num.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_num)
	var lbl_num: Label = Label.new()
	lbl_num.text = "Camisa (0-99):"
	row_num.add_child(lbl_num)
	_app_number_spin = SpinBox.new()
	_app_number_spin.min_value = 0
	_app_number_spin.max_value = 99
	_app_number_spin.step = 1
	_app_number_spin.value_changed.connect(func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "jersey_number", int(v))
	)
	row_num.add_child(_app_number_spin)
	var lbl_skin: Label = Label.new()
	lbl_skin.text = "Pele:"
	row_num.add_child(lbl_skin)
	_app_skin_btn = ColorPickerButton.new()
	_app_skin_btn.custom_minimum_size = Vector2(44.0, 26.0)
	_app_skin_btn.color_changed.connect(func(c: Color) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "skin_color", c)
	)
	row_num.add_child(_app_skin_btn)

	# Visual-only Body Height & Weight sliders (head stays round/unstretched)
	_app_height_slider = _add_slider_row("Altura:", 0.85, 1.15, 0.02, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "body_height", v)
	)
	_app_height_slider.name = "HeightSlider"
	_app_weight_slider = _add_slider_row("Peso:", 0.82, 1.24, 0.02, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "body_weight", v)
	)
	_app_weight_slider.name = "WeightSlider"

	# Modular head shape selector (6 stylized shapes with unified cranium)
	var row_head_shape: HBoxContainer = HBoxContainer.new()
	row_head_shape.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_head_shape)
	var lbl_hshape: Label = Label.new()
	lbl_hshape.text = "Formato Cabeça:"
	lbl_hshape.custom_minimum_size = Vector2(92.0, 0.0)
	row_head_shape.add_child(lbl_hshape)
	_app_head_shape_opt = OptionButton.new()
	_app_head_shape_opt.name = "HeadShapeOption"
	_app_head_shape_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for hsid: String in AthleteAppearanceScript.MODULAR_HEAD_SHAPES:
		var hs_idx: int = _app_head_shape_opt.item_count
		_app_head_shape_opt.add_item(str(AthleteAppearanceScript.HEAD_SHAPE_LABELS.get(hsid, hsid)))
		_app_head_shape_opt.set_item_metadata(hs_idx, hsid)
	_app_head_shape_opt.item_selected.connect(func(idx: int) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "head_shape", str(_app_head_shape_opt.get_item_metadata(idx)))
	)
	row_head_shape.add_child(_app_head_shape_opt)

	# Separated modular face: Eyes, Eyebrows, Nose, Mouth + colors + collapsible transform sliders
	var row_eye: HBoxContainer = HBoxContainer.new()
	row_eye.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_eye)
	var lbl_eye: Label = Label.new()
	lbl_eye.text = "Olhos:"
	lbl_eye.custom_minimum_size = Vector2(92.0, 0.0)
	row_eye.add_child(lbl_eye)
	_app_eye_opt = OptionButton.new()
	_app_eye_opt.name = "EyeStyleOption"
	_app_eye_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for es: String in AthleteAppearanceScript.EYE_STYLES:
		_app_eye_opt.add_item(es)
	_app_eye_opt.item_selected.connect(func(idx: int) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "eye_style", idx)
	)
	row_eye.add_child(_app_eye_opt)
	_app_eye_color_btn = ColorPickerButton.new()
	_app_eye_color_btn.name = "EyeColorPicker"
	_app_eye_color_btn.custom_minimum_size = Vector2(40.0, 26.0)
	_app_eye_color_btn.color_changed.connect(func(c: Color) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "eye_color", c)
	)
	row_eye.add_child(_app_eye_color_btn)

	var row_brow: HBoxContainer = HBoxContainer.new()
	row_brow.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_brow)
	var lbl_brow: Label = Label.new()
	lbl_brow.text = "Sobrancelhas:"
	lbl_brow.custom_minimum_size = Vector2(92.0, 0.0)
	row_brow.add_child(lbl_brow)
	_app_brow_opt = OptionButton.new()
	_app_brow_opt.name = "BrowStyleOption"
	_app_brow_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for bs: String in AthleteAppearanceScript.BROW_STYLES:
		_app_brow_opt.add_item(bs)
	_app_brow_opt.item_selected.connect(func(idx: int) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "brow_style", idx)
	)
	row_brow.add_child(_app_brow_opt)
	_app_brow_color_btn = ColorPickerButton.new()
	_app_brow_color_btn.name = "BrowColorPicker"
	_app_brow_color_btn.custom_minimum_size = Vector2(40.0, 26.0)
	_app_brow_color_btn.color_changed.connect(func(c: Color) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "brow_color", c)
	)
	row_brow.add_child(_app_brow_color_btn)

	var row_nose: HBoxContainer = HBoxContainer.new()
	row_nose.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_nose)
	var lbl_nose: Label = Label.new()
	lbl_nose.text = "Nariz:"
	lbl_nose.custom_minimum_size = Vector2(92.0, 0.0)
	row_nose.add_child(lbl_nose)
	_app_nose_opt = OptionButton.new()
	_app_nose_opt.name = "NoseStyleOption"
	_app_nose_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for ns: String in AthleteAppearanceScript.NOSE_STYLES:
		_app_nose_opt.add_item(ns)
	_app_nose_opt.item_selected.connect(func(idx: int) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "nose_style", idx)
	)
	row_nose.add_child(_app_nose_opt)

	var row_mouth: HBoxContainer = HBoxContainer.new()
	row_mouth.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_mouth)
	var lbl_mouth: Label = Label.new()
	lbl_mouth.text = "Boca:"
	lbl_mouth.custom_minimum_size = Vector2(92.0, 0.0)
	row_mouth.add_child(lbl_mouth)
	_app_mouth_opt = OptionButton.new()
	_app_mouth_opt.name = "MouthStyleOption"
	_app_mouth_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for ms: String in AthleteAppearanceScript.MOUTH_STYLES:
		_app_mouth_opt.add_item(ms)
	_app_mouth_opt.item_selected.connect(func(idx: int) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "mouth_style", idx)
	)
	row_mouth.add_child(_app_mouth_opt)

	_app_face_adjust_toggle = Button.new()
	_app_face_adjust_toggle.name = "FaceAdjustToggleBtn"
	_app_face_adjust_toggle.text = "Ajustar Tamanho e Posição do Rosto ▸"
	_app_face_adjust_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_app_face_adjust_toggle.focus_mode = Control.FOCUS_NONE
	_app_face_adjust_toggle.pressed.connect(func() -> void:
		if _app_face_adjust_box != null:
			_app_face_adjust_box.visible = not _app_face_adjust_box.visible
			_app_face_adjust_toggle.text = (
				"Ajustar Tamanho e Posição do Rosto ▾"
				if _app_face_adjust_box.visible
				else "Ajustar Tamanho e Posição do Rosto ▸"
			)
	)
	ctrl_col.add_child(_app_face_adjust_toggle)

	_app_face_adjust_box = VBoxContainer.new()
	_app_face_adjust_box.name = "FaceAdjustBox"
	_app_face_adjust_box.visible = false
	_app_face_adjust_box.add_theme_constant_override("separation", 4)
	ctrl_col.add_child(_app_face_adjust_box)

	_app_eye_scale_sl = _add_slider_row_in(_app_face_adjust_box, "Olhos Tamanho:", 0.65, 1.45, 0.02, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "eye_scale", v)
	)
	_app_eye_y_sl = _add_slider_row_in(_app_face_adjust_box, "Olhos Altura Y:", -0.22, 0.22, 0.01, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "eye_pos_y", v)
	)
	_app_eye_sep_sl = _add_slider_row_in(_app_face_adjust_box, "Olhos Distância X:", -0.18, 0.22, 0.01, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "eye_spacing", v)
	)
	_app_brow_scale_sl = _add_slider_row_in(_app_face_adjust_box, "Sobr. Tamanho:", 0.65, 1.45, 0.02, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "brow_scale", v)
	)
	_app_brow_y_sl = _add_slider_row_in(_app_face_adjust_box, "Sobr. Altura Y:", -0.22, 0.22, 0.01, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "brow_pos_y", v)
	)
	_app_nose_scale_sl = _add_slider_row_in(_app_face_adjust_box, "Nariz Tamanho:", 0.55, 1.55, 0.02, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "nose_scale", v)
	)
	_app_nose_y_sl = _add_slider_row_in(_app_face_adjust_box, "Nariz Altura Y:", -0.22, 0.22, 0.01, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "nose_pos_y", v)
	)
	_app_mouth_scale_sl = _add_slider_row_in(_app_face_adjust_box, "Boca Tamanho:", 0.65, 1.45, 0.02, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "mouth_scale", v)
	)
	_app_mouth_y_sl = _add_slider_row_in(_app_face_adjust_box, "Boca Altura Y:", -0.22, 0.22, 0.01, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "mouth_pos_y", v)
	)

	var row_blush_band: HBoxContainer = HBoxContainer.new()
	row_blush_band.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_blush_band)
	_app_blush_check = CheckBox.new()
	_app_blush_check.text = "Blush"
	_app_blush_check.toggled.connect(func(on: bool) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "show_blush", on)
	)
	row_blush_band.add_child(_app_blush_check)

	_app_bandage_opt = OptionButton.new()
	_app_bandage_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for bm: String in AthleteAppearanceScript.BANDAGE_MODES:
		_app_bandage_opt.add_item("Esparadrapo: " + bm)
	_app_bandage_opt.item_selected.connect(func(idx: int) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "bandage_mode", idx)
	)
	row_blush_band.add_child(_app_bandage_opt)

	# Torso style (modular GLB jersey cut)
	var row_torso: HBoxContainer = HBoxContainer.new()
	row_torso.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_torso)
	var lbl_torso: Label = Label.new()
	lbl_torso.text = "Corte Camisa:"
	row_torso.add_child(lbl_torso)
	_app_torso_opt = OptionButton.new()
	_app_torso_opt.name = "TorsoStyleOption"
	_app_torso_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for ts: String in AthleteAppearanceScript.MODULAR_TORSO_STYLES:
		var t_idx: int = _app_torso_opt.item_count
		_app_torso_opt.add_item(str(AthleteAppearanceScript.TORSO_LABELS.get(ts, ts)))
		_app_torso_opt.set_item_metadata(t_idx, ts)
	_app_torso_opt.item_selected.connect(func(idx: int) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "torso_style", str(_app_torso_opt.get_item_metadata(idx)))
	)
	row_torso.add_child(_app_torso_opt)

	# Hair style + 2-color gradient
	var row_hair: HBoxContainer = HBoxContainer.new()
	row_hair.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_hair)
	var lbl_hair: Label = Label.new()
	lbl_hair.text = "Cabelo:"
	row_hair.add_child(lbl_hair)
	_app_hair_opt = OptionButton.new()
	_app_hair_opt.name = "HairStyleOption"
	_app_hair_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for hs: String in AthleteAppearanceScript.MODULAR_HAIR_STYLES:
		var h_idx: int = _app_hair_opt.item_count
		_app_hair_opt.add_item(str(AthleteAppearanceScript.HAIR_LABELS.get(hs, hs)))
		_app_hair_opt.set_item_metadata(h_idx, hs)
	_app_hair_opt.item_selected.connect(func(idx: int) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "hair_style", str(_app_hair_opt.get_item_metadata(idx)))
	)
	row_hair.add_child(_app_hair_opt)
	_app_hair_base_btn = ColorPickerButton.new()
	_app_hair_base_btn.custom_minimum_size = Vector2(40.0, 26.0)
	_app_hair_base_btn.color_changed.connect(func(c: Color) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "hair_base_color", c)
	)
	row_hair.add_child(_app_hair_base_btn)
	_app_hair_tip_btn = ColorPickerButton.new()
	_app_hair_tip_btn.custom_minimum_size = Vector2(40.0, 26.0)
	_app_hair_tip_btn.color_changed.connect(func(c: Color) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "hair_tip_color", c)
	)
	row_hair.add_child(_app_hair_tip_btn)

	_app_hair_height_slider = _add_slider_row("Gradiente Altura:", -0.20, 0.35, 0.01, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "hair_grad_height", v)
	)
	_app_hair_soft_slider = _add_slider_row("Gradiente Suav.:", 0.01, 0.30, 0.01, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "hair_grad_softness", v)
	)

	# Head accessory socket
	var row_hacc: HBoxContainer = HBoxContainer.new()
	row_hacc.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_hacc)
	var lbl_hacc: Label = Label.new()
	lbl_hacc.text = "Cabeça:"
	row_hacc.add_child(lbl_hacc)
	_app_head_acc_opt = OptionButton.new()
	_app_head_acc_opt.name = "HeadAccOption"
	_app_head_acc_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for ha: String in AthleteAppearanceScript.MODULAR_HEAD_ACCESSORIES:
		var ha_idx: int = _app_head_acc_opt.item_count
		_app_head_acc_opt.add_item(str(AthleteAppearanceScript.HEAD_ACC_LABELS.get(ha, ha)))
		_app_head_acc_opt.set_item_metadata(ha_idx, ha)
	_app_head_acc_opt.item_selected.connect(func(idx: int) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "head_accessory", str(_app_head_acc_opt.get_item_metadata(idx)))
	)
	row_hacc.add_child(_app_head_acc_opt)
	_app_head_acc_color = ColorPickerButton.new()
	_app_head_acc_color.custom_minimum_size = Vector2(40.0, 26.0)
	_app_head_acc_color.color_changed.connect(func(c: Color) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "head_accessory_color", c)
	)
	row_hacc.add_child(_app_head_acc_color)

	_app_head_off_y = _add_slider_row("Cabeça Offset Y:", -0.12, 0.18, 0.005, func(v: float) -> void:
		if not _refreshing_ui:
			var cur: Dictionary = _current_resolved_appearance()
			var off: Vector3 = cur.get("head_acc_offset", Vector3.ZERO) as Vector3
			set_player_appearance_field(selected_player_idx, "head_acc_offset", Vector3(off.x, v, off.z))
	)
	_app_head_rot_y = _add_slider_row("Cabeça Rot Y:", -180.0, 180.0, 5.0, func(v: float) -> void:
		if not _refreshing_ui:
			var cur: Dictionary = _current_resolved_appearance()
			var rot: Vector3 = cur.get("head_acc_rot_deg", Vector3.ZERO) as Vector3
			set_player_appearance_field(selected_player_idx, "head_acc_rot_deg", Vector3(rot.x, v, rot.z))
	)
	_app_head_scale = _add_slider_row("Cabeça Escala:", 0.80, 1.30, 0.02, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "head_acc_scale", Vector3(v, v, v))
	)

	# Face accessory socket
	var row_facc: HBoxContainer = HBoxContainer.new()
	row_facc.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_facc)
	var lbl_facc: Label = Label.new()
	lbl_facc.text = "Rosto:"
	row_facc.add_child(lbl_facc)
	_app_face_acc_opt = OptionButton.new()
	_app_face_acc_opt.name = "FaceAccOption"
	_app_face_acc_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for fa: String in AthleteAppearanceScript.MODULAR_FACE_ACCESSORIES:
		var fa_idx: int = _app_face_acc_opt.item_count
		_app_face_acc_opt.add_item(str(AthleteAppearanceScript.FACE_ACC_LABELS.get(fa, fa)))
		_app_face_acc_opt.set_item_metadata(fa_idx, fa)
	_app_face_acc_opt.item_selected.connect(func(idx: int) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "face_accessory", str(_app_face_acc_opt.get_item_metadata(idx)))
	)
	row_facc.add_child(_app_face_acc_opt)
	_app_face_acc_color = ColorPickerButton.new()
	_app_face_acc_color.custom_minimum_size = Vector2(36.0, 26.0)
	_app_face_acc_color.color_changed.connect(func(c: Color) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "face_accessory_color", c)
	)
	row_facc.add_child(_app_face_acc_color)
	_app_face_lens_color = ColorPickerButton.new()
	_app_face_lens_color.custom_minimum_size = Vector2(36.0, 26.0)
	_app_face_lens_color.color_changed.connect(func(c: Color) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "face_lens_color", c)
	)
	row_facc.add_child(_app_face_lens_color)

	_app_face_off_y = _add_slider_row("Rosto Offset Y:", -0.10, 0.20, 0.005, func(v: float) -> void:
		if not _refreshing_ui:
			var cur: Dictionary = _current_resolved_appearance()
			var off: Vector3 = cur.get("face_acc_offset", Vector3.ZERO) as Vector3
			set_player_appearance_field(selected_player_idx, "face_acc_offset", Vector3(off.x, v, off.z))
	)
	_app_face_scale = _add_slider_row("Rosto Escala:", 0.80, 1.30, 0.02, func(v: float) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "face_acc_scale", Vector3(v, v, v))
	)

	# Asymmetric gear
	var row_asym: HBoxContainer = HBoxContainer.new()
	row_asym.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_asym)
	_app_knee_l_check = CheckBox.new()
	_app_knee_l_check.text = "Joel. E"
	_app_knee_l_check.toggled.connect(func(on: bool) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "left_knee_pad", on)
	)
	row_asym.add_child(_app_knee_l_check)
	_app_knee_r_check = CheckBox.new()
	_app_knee_r_check.text = "Joel. D"
	_app_knee_r_check.toggled.connect(func(on: bool) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "right_knee_pad", on)
	)
	row_asym.add_child(_app_knee_r_check)
	_app_wrist_l_check = CheckBox.new()
	_app_wrist_l_check.text = "Munh. E"
	_app_wrist_l_check.toggled.connect(func(on: bool) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "left_wristband", on)
	)
	row_asym.add_child(_app_wrist_l_check)
	_app_wrist_r_check = CheckBox.new()
	_app_wrist_r_check.text = "Munh. D"
	_app_wrist_r_check.toggled.connect(func(on: bool) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "right_wristband", on)
	)
	row_asym.add_child(_app_wrist_r_check)

	var row_socks: HBoxContainer = HBoxContainer.new()
	row_socks.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_socks)
	var lbl_sl: Label = Label.new()
	lbl_sl.text = "Meia E:"
	row_socks.add_child(lbl_sl)
	_app_sock_l_color = ColorPickerButton.new()
	_app_sock_l_color.custom_minimum_size = Vector2(40.0, 26.0)
	_app_sock_l_color.color_changed.connect(func(c: Color) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "left_sock_color", c)
	)
	row_socks.add_child(_app_sock_l_color)
	var lbl_sr: Label = Label.new()
	lbl_sr.text = "Meia D:"
	row_socks.add_child(lbl_sr)
	_app_sock_r_color = ColorPickerButton.new()
	_app_sock_r_color.custom_minimum_size = Vector2(40.0, 26.0)
	_app_sock_r_color.color_changed.connect(func(c: Color) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "right_sock_color", c)
	)
	row_socks.add_child(_app_sock_r_color)

	_app_gk_gloves_row = HBoxContainer.new()
	_app_gk_gloves_row.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(_app_gk_gloves_row)
	var lbl_gl: Label = Label.new()
	lbl_gl.text = "Luva E:"
	_app_gk_gloves_row.add_child(lbl_gl)
	_app_glove_l_color = ColorPickerButton.new()
	_app_glove_l_color.custom_minimum_size = Vector2(40.0, 26.0)
	_app_glove_l_color.color_changed.connect(func(c: Color) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "left_glove_color", c)
	)
	_app_gk_gloves_row.add_child(_app_glove_l_color)
	var lbl_gr: Label = Label.new()
	lbl_gr.text = "Luva D:"
	_app_gk_gloves_row.add_child(lbl_gr)
	_app_glove_r_color = ColorPickerButton.new()
	_app_glove_r_color.custom_minimum_size = Vector2(40.0, 26.0)
	_app_glove_r_color.color_changed.connect(func(c: Color) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "right_glove_color", c)
	)
	_app_gk_gloves_row.add_child(_app_glove_r_color)

	# Cleat style + color
	var row_cleat: HBoxContainer = HBoxContainer.new()
	row_cleat.add_theme_constant_override("separation", 8)
	ctrl_col.add_child(row_cleat)
	var lbl_cleat: Label = Label.new()
	lbl_cleat.text = "Chuteira:"
	row_cleat.add_child(lbl_cleat)
	_app_cleat_opt = OptionButton.new()
	_app_cleat_opt.name = "CleatStyleOption"
	_app_cleat_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for cs: String in AthleteAppearanceScript.MODULAR_CLEAT_STYLES:
		var c_idx: int = _app_cleat_opt.item_count
		_app_cleat_opt.add_item(str(AthleteAppearanceScript.CLEAT_LABELS.get(cs, cs)))
		_app_cleat_opt.set_item_metadata(c_idx, cs)
	_app_cleat_opt.item_selected.connect(func(idx: int) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "cleat_style", str(_app_cleat_opt.get_item_metadata(idx)))
	)
	row_cleat.add_child(_app_cleat_opt)
	_app_cleat_color = ColorPickerButton.new()
	_app_cleat_color.custom_minimum_size = Vector2(40.0, 26.0)
	_app_cleat_color.color_changed.connect(func(c: Color) -> void:
		if not _refreshing_ui:
			set_player_appearance_field(selected_player_idx, "cleat_color", c)
	)
	row_cleat.add_child(_app_cleat_color)


func _add_slider_row(label_text: String, min_v: float, max_v: float, step_v: float, cb: Callable) -> HSlider:
	return _add_slider_row_in(_appearance_controls_box, label_text, min_v, max_v, step_v, cb)


func _add_slider_row_in(parent_box: VBoxContainer, label_text: String, min_v: float, max_v: float, step_v: float, cb: Callable) -> HSlider:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	if parent_box != null:
		parent_box.add_child(row)
	var lbl: Label = Label.new()
	lbl.custom_minimum_size = Vector2(124.0, 0.0)
	lbl.text = label_text
	row.add_child(lbl)
	var sl: HSlider = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value_changed.connect(cb)
	row.add_child(sl)
	return sl


func _current_resolved_appearance() -> Dictionary:
	var team: TeamPresetScript = get_active_preset()
	if team == null or selected_player_idx < 0 or selected_player_idx >= team.players.size():
		return AthleteAppearanceScript.get_default_archetype(selected_player_idx, false)
	var pp: PlayerPresetScript = team.players[selected_player_idx]
	return AthleteAppearanceScript.resolve_appearance(pp.appearance, selected_player_idx, pp.is_goalkeeper())


func _refresh_appearance_panel(team: TeamPresetScript, pp: PlayerPresetScript) -> void:
	if _appearance_tab_box == null or team == null or pp == null:
		return
	var app: Dictionary = AthleteAppearanceScript.resolve_appearance(pp.appearance, selected_player_idx, pp.is_goalkeeper())
	var dis: bool = is_locked_for_queue

	_app_number_spin.value = int(app.get("jersey_number", 10))
	_app_number_spin.editable = not dis
	_app_skin_btn.color = app.get("skin_color", Color(0.96, 0.80, 0.67)) as Color
	_app_skin_btn.disabled = dis
	if _app_height_slider != null:
		_app_height_slider.value = float(app.get("body_height", 1.0))
		_app_height_slider.editable = not dis
	if _app_weight_slider != null:
		_app_weight_slider.value = float(app.get("body_weight", 1.0))
		_app_weight_slider.editable = not dis
	if _app_head_shape_opt != null:
		_select_option_by_metadata(_app_head_shape_opt, AthleteAppearanceScript.resolve_modular_head_id(str(app.get("head_shape", "head_oval"))))
		_app_head_shape_opt.disabled = dis
	_app_eye_opt.select(int(app.get("eye_style", 0)))
	_app_eye_opt.disabled = dis
	_app_eye_color_btn.color = app.get("eye_color", Color(0.14, 0.13, 0.44, 1.0)) as Color
	_app_eye_color_btn.disabled = dis
	_app_brow_opt.select(int(app.get("brow_style", 0)))
	_app_brow_opt.disabled = dis
	_app_brow_color_btn.color = app.get("brow_color", Color(0.06, 0.05, 0.06, 1.0)) as Color
	_app_brow_color_btn.disabled = dis
	_app_nose_opt.select(int(app.get("nose_style", 0)))
	_app_nose_opt.disabled = dis
	_app_mouth_opt.select(int(app.get("mouth_style", 0)))
	_app_mouth_opt.disabled = dis
	_app_eye_scale_sl.value = float(app.get("eye_scale", 1.0))
	_app_eye_scale_sl.editable = not dis
	_app_eye_y_sl.value = float(app.get("eye_pos_y", 0.0))
	_app_eye_y_sl.editable = not dis
	_app_eye_sep_sl.value = float(app.get("eye_spacing", 0.0))
	_app_eye_sep_sl.editable = not dis
	_app_brow_scale_sl.value = float(app.get("brow_scale", 1.0))
	_app_brow_scale_sl.editable = not dis
	_app_brow_y_sl.value = float(app.get("brow_pos_y", 0.0))
	_app_brow_y_sl.editable = not dis
	_app_nose_scale_sl.value = float(app.get("nose_scale", 1.0))
	_app_nose_scale_sl.editable = not dis
	_app_nose_y_sl.value = float(app.get("nose_pos_y", 0.0))
	_app_nose_y_sl.editable = not dis
	_app_mouth_scale_sl.value = float(app.get("mouth_scale", 1.0))
	_app_mouth_scale_sl.editable = not dis
	_app_mouth_y_sl.value = float(app.get("mouth_pos_y", 0.0))
	_app_mouth_y_sl.editable = not dis
	_app_blush_check.button_pressed = bool(app.get("show_blush", true))
	_app_blush_check.disabled = dis
	_app_bandage_opt.select(int(app.get("bandage_mode", 0)))
	_app_bandage_opt.disabled = dis

	_select_option_by_metadata(_app_torso_opt, AthleteAppearanceScript.resolve_modular_torso_id(str(app.get("torso_style", "")), pp.is_goalkeeper()))
	_app_torso_opt.disabled = dis
	_select_option_by_metadata(_app_hair_opt, AthleteAppearanceScript.resolve_modular_hair_id(str(app.get("hair_style", "bob"))))
	_app_hair_opt.disabled = dis
	_app_hair_base_btn.color = app.get("hair_base_color", Color(0.36, 0.21, 0.12)) as Color
	_app_hair_base_btn.disabled = dis
	_app_hair_tip_btn.color = app.get("hair_tip_color", Color(0.56, 0.34, 0.19)) as Color
	_app_hair_tip_btn.disabled = dis
	_app_hair_height_slider.value = float(app.get("hair_grad_height", 0.12))
	_app_hair_height_slider.editable = not dis
	_app_hair_soft_slider.value = float(app.get("hair_grad_softness", 0.10))
	_app_hair_soft_slider.editable = not dis

	_select_option_by_metadata(_app_head_acc_opt, AthleteAppearanceScript.resolve_modular_head_acc_id(str(app.get("head_accessory", "none"))))
	_app_head_acc_opt.disabled = dis
	_app_head_acc_color.color = app.get("head_accessory_color", Color(0.98, 0.82, 0.16)) as Color
	_app_head_acc_color.disabled = dis
	var h_off: Vector3 = app.get("head_acc_offset", Vector3.ZERO) as Vector3
	var h_rot: Vector3 = app.get("head_acc_rot_deg", Vector3.ZERO) as Vector3
	var h_scl: Vector3 = app.get("head_acc_scale", Vector3.ONE) as Vector3
	_app_head_off_y.value = h_off.y
	_app_head_off_y.editable = not dis
	_app_head_rot_y.value = h_rot.y
	_app_head_rot_y.editable = not dis
	_app_head_scale.value = h_scl.x
	_app_head_scale.editable = not dis

	_select_option_by_metadata(_app_face_acc_opt, AthleteAppearanceScript.resolve_modular_face_acc_id(str(app.get("face_accessory", "none"))))
	_app_face_acc_opt.disabled = dis
	_app_face_acc_color.color = app.get("face_accessory_color", Color(0.18, 0.22, 0.24)) as Color
	_app_face_acc_color.disabled = dis
	_app_face_lens_color.color = app.get("face_lens_color", Color(0.95, 0.46, 0.10)) as Color
	_app_face_lens_color.disabled = dis
	var f_off: Vector3 = app.get("face_acc_offset", Vector3.ZERO) as Vector3
	var f_scl: Vector3 = app.get("face_acc_scale", Vector3.ONE) as Vector3
	_app_face_off_y.value = f_off.y
	_app_face_off_y.editable = not dis
	_app_face_scale.value = f_scl.x
	_app_face_scale.editable = not dis

	_app_knee_l_check.button_pressed = bool(app.get("left_knee_pad", false))
	_app_knee_l_check.disabled = dis
	_app_knee_r_check.button_pressed = bool(app.get("right_knee_pad", false))
	_app_knee_r_check.disabled = dis
	_app_wrist_l_check.button_pressed = bool(app.get("left_wristband", false))
	_app_wrist_l_check.disabled = dis
	_app_wrist_r_check.button_pressed = bool(app.get("right_wristband", false))
	_app_wrist_r_check.disabled = dis

	var l_sock: Color = app.get("left_sock_color", Color(0, 0, 0, 0)) as Color
	var r_sock: Color = app.get("right_sock_color", Color(0, 0, 0, 0)) as Color
	_app_sock_l_color.color = l_sock if l_sock.a > 0.5 else team.primary_color
	_app_sock_r_color.color = r_sock if r_sock.a > 0.5 else team.primary_color
	_app_sock_l_color.disabled = dis
	_app_sock_r_color.disabled = dis

	_app_gk_gloves_row.visible = pp.is_goalkeeper()
	_app_glove_l_color.color = app.get("left_glove_color", Color(0.96, 0.44, 0.10)) as Color
	_app_glove_r_color.color = app.get("right_glove_color", Color(0.98, 0.86, 0.14)) as Color
	_app_glove_l_color.disabled = dis
	_app_glove_r_color.disabled = dis

	if _app_cleat_opt != null:
		_select_option_by_metadata(_app_cleat_opt, AthleteAppearanceScript.resolve_modular_cleat_id(str(app.get("cleat_style", "cleat_classic"))))
		_app_cleat_opt.disabled = dis
	if _app_cleat_color != null:
		_app_cleat_color.color = app.get("cleat_color", Color(0.20, 0.22, 0.28, 1.0)) as Color
		_app_cleat_color.disabled = dis

	if _preview_stage != null:
		_preview_stage.update_preview(
			selected_player_idx,
			pp.is_goalkeeper(),
			team.primary_color,
			team.secondary_color,
			team.uniform_pattern,
			app
		)
