class_name GameplaySettingsPanel
extends VBoxContainer

## Game Customization / Gameplay & Rules preferences panel:
## Spacious rounded section cards for Manager Profile, Bot Match Rules,
## and live Tactical & HUD Preferences.

signal gameplay_settings_changed()
signal nickname_changed(new_nick: String)

const GameSettingsScript: GDScript = preload("res://client/game_settings.gd")
const PlayerProfileLocalScript: GDScript = preload("res://client/player_profile_local.gd")

var _ui_built: bool = false
var _syncing: bool = false
var _auto_save: bool = true
var _in_match_mode: bool = false
var _settings: GameSettingsScript = null
var _profile: PlayerProfileLocalScript = null

var _prematch_note: Label = null
var _nickname_edit: LineEdit = null
var _bot_turns_opt: OptionButton = null
var _bot_tb_opt: OptionButton = null
var _bot_clocks_check: CheckBox = null
var _ghost_default_check: CheckBox = null
var _auto_replay_check: CheckBox = null
var _slow_motion_check: CheckBox = null
var _show_hud_tips_check: CheckBox = null
var _reset_btn: Button = null


func _ready() -> void:
	build_ui()


func _make_section_card(parent: VBoxContainer, heading: String) -> VBoxContainer:
	var card: PanelContainer = PanelContainer.new()
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.09, 0.13, 0.20, 0.94)
	st.border_color = Color(0.22, 0.36, 0.54, 0.85)
	st.set_border_width_all(1)
	st.set_corner_radius_all(10)
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", st)
	parent.add_child(card)

	var inner: VBoxContainer = VBoxContainer.new()
	inner.add_theme_constant_override("separation", 10)
	card.add_child(inner)

	var hdr: Label = Label.new()
	hdr.text = heading
	hdr.add_theme_font_size_override("font_size", 14)
	hdr.modulate = Color(0.86, 0.92, 1.0, 1.0)
	inner.add_child(hdr)
	return inner


func build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "GameplaySettingsScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 14)
	scroll.add_child(box)

	var title_lbl: Label = Label.new()
	title_lbl.name = "GameplaySettingsTitle"
	title_lbl.text = "Regras & Preferências de Gameplay"
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.modulate = Color(0.95, 0.88, 0.55, 1.0)
	box.add_child(title_lbl)

	_prematch_note = Label.new()
	_prematch_note.name = "PreMatchLockedNote"
	_prematch_note.text = "Regras de partida e apelido só podem ser alterados no Menu Principal."
	_prematch_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prematch_note.modulate = Color(1.0, 0.82, 0.42, 1.0)
	_prematch_note.visible = _in_match_mode
	box.add_child(_prematch_note)

	# 1. Manager Profile Card
	var prof_card: VBoxContainer = _make_section_card(box, "PERFIL DO TÉCNICO")
	var nick_row: HBoxContainer = _make_option_row(prof_card, "Apelido:")
	_nickname_edit = LineEdit.new()
	_nickname_edit.name = "GameplayNicknameEdit"
	_nickname_edit.placeholder_text = "Seu apelido (até 24 caracteres)"
	_nickname_edit.max_length = 24
	_nickname_edit.custom_minimum_size = Vector2(0.0, 34.0)
	_nickname_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nickname_edit.text_changed.connect(func(new_text: String) -> void:
		if _syncing:
			return
		if _profile != null:
			_profile.set_nickname(new_text, _auto_save)
		nickname_changed.emit(new_text)
	)
	nick_row.add_child(_nickname_edit)

	# 2. Default Rules for Bot Matches Card
	var bot_card: VBoxContainer = _make_section_card(box, "REGRAS PADRÃO — PARTIDA VS BOT")

	var r_turns: HBoxContainer = _make_option_row(bot_card, "Turnos por Tempo:")
	_bot_turns_opt = OptionButton.new()
	_bot_turns_opt.name = "BotTurnsOption"
	_bot_turns_opt.custom_minimum_size = Vector2(0.0, 32.0)
	_bot_turns_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bot_turns_opt.focus_mode = Control.FOCUS_NONE
	for i: int in range(GameSettingsScript.VALID_TURNS_PER_HALF.size()):
		var t_val: int = GameSettingsScript.VALID_TURNS_PER_HALF[i]
		_bot_turns_opt.add_item("2x%d turnos" % t_val, i)
	_bot_turns_opt.item_selected.connect(func(idx: int) -> void:
		var clamped: int = clampi(idx, 0, GameSettingsScript.VALID_TURNS_PER_HALF.size() - 1)
		_on_gameplay_changed("bot_turns_per_half", GameSettingsScript.VALID_TURNS_PER_HALF[clamped])
	)
	r_turns.add_child(_bot_turns_opt)

	var r_tb: HBoxContainer = _make_option_row(bot_card, "Critério de Desempate:")
	_bot_tb_opt = OptionButton.new()
	_bot_tb_opt.name = "BotTiebreakerOption"
	_bot_tb_opt.custom_minimum_size = Vector2(0.0, 32.0)
	_bot_tb_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bot_tb_opt.focus_mode = Control.FOCUS_NONE
	for i: int in range(GameSettingsScript.VALID_TIEBREAKER_MODES.size()):
		var tb_id: String = GameSettingsScript.VALID_TIEBREAKER_MODES[i]
		_bot_tb_opt.add_item(GameSettingsScript.format_tiebreaker_label(tb_id), i)
	_bot_tb_opt.item_selected.connect(func(idx: int) -> void:
		var clamped: int = clampi(idx, 0, GameSettingsScript.VALID_TIEBREAKER_MODES.size() - 1)
		_on_gameplay_changed("bot_tiebreaker_mode", GameSettingsScript.VALID_TIEBREAKER_MODES[clamped])
	)
	r_tb.add_child(_bot_tb_opt)

	_bot_clocks_check = CheckBox.new()
	_bot_clocks_check.name = "BotClocksCheckBox"
	_bot_clocks_check.text = "Ativar relógios de turno (25s + 60s reserva) contra Bot"
	_bot_clocks_check.custom_minimum_size = Vector2(0.0, 32.0)
	_bot_clocks_check.focus_mode = Control.FOCUS_NONE
	_bot_clocks_check.toggled.connect(func(pressed: bool) -> void: _on_gameplay_changed("bot_clocks_enabled", pressed))
	bot_card.add_child(_bot_clocks_check)

	# 3. Tactical & HUD Preferences Card (Live in match too!)
	var tac_card: VBoxContainer = _make_section_card(box, "PREFERÊNCIAS TÁTICAS & INTERFACE")

	_ghost_default_check = CheckBox.new()
	_ghost_default_check.name = "GhostDefaultCheckBox"
	_ghost_default_check.text = "Ativar Ghost Preview por padrão (simulação local sem adversário)"
	_ghost_default_check.custom_minimum_size = Vector2(0.0, 32.0)
	_ghost_default_check.focus_mode = Control.FOCUS_NONE
	_ghost_default_check.toggled.connect(func(pressed: bool) -> void: _on_gameplay_changed("ghost_preview_default", pressed))
	tac_card.add_child(_ghost_default_check)

	_auto_replay_check = CheckBox.new()
	_auto_replay_check.name = "AutoReplayCheckBox"
	_auto_replay_check.text = "Replay cinematográfico automático em gols e grandes defesas"
	_auto_replay_check.custom_minimum_size = Vector2(0.0, 32.0)
	_auto_replay_check.focus_mode = Control.FOCUS_NONE
	_auto_replay_check.toggled.connect(func(pressed: bool) -> void: _on_gameplay_changed("auto_replay_goals", pressed))
	tac_card.add_child(_auto_replay_check)

	_slow_motion_check = CheckBox.new()
	_slow_motion_check.name = "SlowMotionDefaultCheckBox"
	_slow_motion_check.text = "Iniciar reprodução de turnos em câmera lenta (0.25x)"
	_slow_motion_check.custom_minimum_size = Vector2(0.0, 32.0)
	_slow_motion_check.focus_mode = Control.FOCUS_NONE
	_slow_motion_check.toggled.connect(func(pressed: bool) -> void: _on_gameplay_changed("slow_motion_default", pressed))
	tac_card.add_child(_slow_motion_check)

	_show_hud_tips_check = CheckBox.new()
	_show_hud_tips_check.name = "ShowHudTipsCheckBox"
	_show_hud_tips_check.text = "Exibir dicas rápidas de controle na barra inferior do HUD"
	_show_hud_tips_check.custom_minimum_size = Vector2(0.0, 32.0)
	_show_hud_tips_check.focus_mode = Control.FOCUS_NONE
	_show_hud_tips_check.toggled.connect(func(pressed: bool) -> void: _on_gameplay_changed("show_hud_tips", pressed))
	tac_card.add_child(_show_hud_tips_check)

	_reset_btn = Button.new()
	_reset_btn.name = "ResetGameplayDefaultsButton"
	_reset_btn.text = "Restaurar Padrões de Gameplay"
	_reset_btn.custom_minimum_size = Vector2(0.0, 36.0)
	_reset_btn.focus_mode = Control.FOCUS_NONE
	_reset_btn.pressed.connect(func() -> void:
		if _settings != null:
			_settings.reset_gameplay_defaults(_auto_save)
		sync_from_settings()
		gameplay_settings_changed.emit()
	)
	box.add_child(_reset_btn)

	_apply_in_match_state()
	sync_from_settings()


func bind(
	settings: GameSettingsScript,
	profile: PlayerProfileLocalScript = null,
	auto_save: bool = true
) -> void:
	build_ui()
	_auto_save = auto_save
	if _settings != null and _settings.gameplay_changed.is_connected(_on_external_gameplay_changed):
		_settings.gameplay_changed.disconnect(_on_external_gameplay_changed)
	_settings = settings
	if _settings != null:
		_settings.gameplay_changed.connect(_on_external_gameplay_changed)
	_profile = profile
	sync_from_settings()


func set_in_match_mode(in_match: bool) -> void:
	_in_match_mode = in_match
	build_ui()
	_apply_in_match_state()


func is_in_match_mode() -> bool:
	return _in_match_mode


func _apply_in_match_state() -> void:
	if _prematch_note != null:
		_prematch_note.visible = _in_match_mode
	if _nickname_edit != null:
		_nickname_edit.editable = not _in_match_mode
	if _bot_turns_opt != null:
		_bot_turns_opt.disabled = _in_match_mode
	if _bot_tb_opt != null:
		_bot_tb_opt.disabled = _in_match_mode
	if _bot_clocks_check != null:
		_bot_clocks_check.disabled = _in_match_mode


func sync_from_settings() -> void:
	build_ui()
	var s: GameSettingsScript = _settings if _settings != null else GameSettingsScript.new()
	_syncing = true

	if _nickname_edit != null:
		_nickname_edit.text = _profile.nickname if _profile != null else "Técnico"
	if _bot_turns_opt != null:
		var t_idx: int = GameSettingsScript.VALID_TURNS_PER_HALF.find(s.bot_turns_per_half)
		_bot_turns_opt.select(maxi(0, t_idx))
	if _bot_tb_opt != null:
		var tb_idx: int = GameSettingsScript.VALID_TIEBREAKER_MODES.find(s.bot_tiebreaker_mode)
		_bot_tb_opt.select(maxi(0, tb_idx))
	if _bot_clocks_check != null:
		_bot_clocks_check.button_pressed = s.bot_clocks_enabled
	if _ghost_default_check != null:
		_ghost_default_check.button_pressed = s.ghost_preview_default
	if _auto_replay_check != null:
		_auto_replay_check.button_pressed = s.auto_replay_goals
	if _slow_motion_check != null:
		_slow_motion_check.button_pressed = s.slow_motion_default
	if _show_hud_tips_check != null:
		_show_hud_tips_check.button_pressed = s.show_hud_tips

	_syncing = false


func _on_gameplay_changed(key: String, value: Variant) -> void:
	if _syncing or _settings == null:
		return
	_settings.set_gameplay_setting(key, value, _auto_save)
	gameplay_settings_changed.emit()


func _on_external_gameplay_changed() -> void:
	if not _syncing:
		sync_from_settings()


func _make_option_row(parent: VBoxContainer, label_text: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(190.0, 0.0)
	row.add_child(lbl)
	return row
