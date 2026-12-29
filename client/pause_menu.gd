class_name PauseMenu
extends Control

## In-match Pause Menu overlay with live System Settings (Vídeo/Áudio/Controles)
## and live Gameplay Preferences (with pre-match rules locked/annotated).

signal resume_requested()
signal restart_requested()
signal return_to_menu_requested()

const GameSettingsScript: GDScript = preload("res://client/game_settings.gd")
const TacticalAudioScript: GDScript = preload("res://client/tactical_audio.gd")
const PlayerProfileLocalScript: GDScript = preload("res://client/player_profile_local.gd")
const SystemSettingsPanelScript: GDScript = preload("res://client/system_settings_panel.gd")
const GameplaySettingsPanelScript: GDScript = preload("res://client/gameplay_settings_panel.gd")
const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")
const FuticLogoControlScript: GDScript = preload("res://client/visuals/futic_logo_control.gd")

var _ui_built: bool = false
var _active_tab: String = "pause"
var _is_online_pvp: bool = false
var _confirming_online_leave: bool = false

var _card: PanelContainer = null
var _tab_pause_btn: Button = null
var _tab_settings_btn: Button = null
var _tab_gameplay_btn: Button = null

var _pause_tab_box: VBoxContainer = null
var _mode_label: Label = null
var _resume_btn: Button = null
var _open_settings_btn: Button = null
var _open_gameplay_btn: Button = null
var _restart_btn: Button = null
var _return_menu_btn: Button = null

var _settings_tab_box: VBoxContainer = null
var _system_settings_panel: SystemSettingsPanelScript = null

var _gameplay_tab_box: VBoxContainer = null
var _gameplay_panel: GameplaySettingsPanelScript = null


func _ready() -> void:
	build_ui()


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

	var backdrop: ColorRect = ColorRect.new()
	backdrop.name = "PauseBackdrop"
	backdrop.color = Color(FuticBrandScript.NIGHT_TURF, 0.76)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)

	_card = PanelContainer.new()
	_card.name = "PauseMenuCard"
	_card.custom_minimum_size = Vector2(720.0, 520.0)
	var card_style: StyleBoxFlat = FuticBrandScript.make_panel_style(Color(FuticBrandScript.NIGHT_TURF, 0.97), FuticBrandScript.BRONZE, 2, 3, 20, 16)
	_card.add_theme_stylebox_override("panel", card_style)
	center.add_child(_card)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	_card.add_child(root_vbox)

	# Top tab row
	var tabs_row: HBoxContainer = HBoxContainer.new()
	tabs_row.name = "PauseTabsRow"
	tabs_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(tabs_row)

	_tab_pause_btn = Button.new()
	_tab_pause_btn.name = "PauseTabButton"
	_tab_pause_btn.text = "Pausa"
	_tab_pause_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_pause_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_tab_pause_btn.focus_mode = Control.FOCUS_NONE
	_tab_pause_btn.pressed.connect(func() -> void: select_tab("pause"))
	tabs_row.add_child(_tab_pause_btn)

	_tab_settings_btn = Button.new()
	_tab_settings_btn.name = "PauseSettingsTabButton"
	_tab_settings_btn.text = "Configurações"
	_tab_settings_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_settings_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_tab_settings_btn.focus_mode = Control.FOCUS_NONE
	_tab_settings_btn.pressed.connect(func() -> void: select_tab("settings"))
	tabs_row.add_child(_tab_settings_btn)

	_tab_gameplay_btn = Button.new()
	_tab_gameplay_btn.name = "PauseGameplayTabButton"
	_tab_gameplay_btn.text = "Gameplay"
	_tab_gameplay_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_gameplay_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_tab_gameplay_btn.focus_mode = Control.FOCUS_NONE
	_tab_gameplay_btn.pressed.connect(func() -> void: select_tab("gameplay"))
	tabs_row.add_child(_tab_gameplay_btn)

	root_vbox.add_child(HSeparator.new())

	# 1. Pause Actions Tab
	_pause_tab_box = VBoxContainer.new()
	_pause_tab_box.name = "PauseActionsContent"
	_pause_tab_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pause_tab_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_tab_box.add_theme_constant_override("separation", 12)
	root_vbox.add_child(_pause_tab_box)

	var lockup: FuticLogoControlScript = FuticLogoControlScript.new(
		FuticLogoControlScript.Mode.LOCKUP_HORIZONTAL,
		FuticBrandScript.CHALK,
		FuticBrandScript.GOLD
	)
	lockup.custom_minimum_size = Vector2(204.0, 42.0)
	lockup.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_pause_tab_box.add_child(lockup)

	var title_lbl: Label = Label.new()
	title_lbl.text = "JOGO PAUSADO"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 22)
	title_lbl.modulate = FuticBrandScript.CHALK
	_pause_tab_box.add_child(title_lbl)

	_mode_label = Label.new()
	_mode_label.name = "PauseModeLabel"
	_mode_label.text = "MODO DE JOGO"
	_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_label.modulate = FuticBrandScript.GOLD
	_pause_tab_box.add_child(_mode_label)

	_resume_btn = Button.new()
	_resume_btn.name = "ResumeMatchButton"
	_resume_btn.text = "▶ Continuar Partida (Esc)"
	_resume_btn.custom_minimum_size = Vector2(360.0, 42.0)
	_resume_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_resume_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_primary_cta(_resume_btn, 18, 6)
	_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	_pause_tab_box.add_child(_resume_btn)

	_open_settings_btn = Button.new()
	_open_settings_btn.name = "PauseOpenSettingsButton"
	_open_settings_btn.text = "⚙ Configurações (Vídeo / Áudio / Controles)"
	_open_settings_btn.custom_minimum_size = Vector2(360.0, 38.0)
	_open_settings_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_open_settings_btn.focus_mode = Control.FOCUS_NONE
	_open_settings_btn.pressed.connect(func() -> void: select_tab("settings"))
	_pause_tab_box.add_child(_open_settings_btn)

	_open_gameplay_btn = Button.new()
	_open_gameplay_btn.name = "PauseOpenGameplayButton"
	_open_gameplay_btn.text = "Preferências de Gameplay"
	_open_gameplay_btn.custom_minimum_size = Vector2(360.0, 38.0)
	_open_gameplay_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_open_gameplay_btn.focus_mode = Control.FOCUS_NONE
	_open_gameplay_btn.pressed.connect(func() -> void: select_tab("gameplay"))
	_pause_tab_box.add_child(_open_gameplay_btn)

	_restart_btn = Button.new()
	_restart_btn.name = "RestartMatchButton"
	_restart_btn.text = "↻ Reiniciar Partida"
	_restart_btn.custom_minimum_size = Vector2(360.0, 38.0)
	_restart_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_restart_btn.focus_mode = Control.FOCUS_NONE
	_restart_btn.pressed.connect(func() -> void: restart_requested.emit())
	_pause_tab_box.add_child(_restart_btn)

	_return_menu_btn = Button.new()
	_return_menu_btn.name = "ReturnMainMenuButton"
	_return_menu_btn.text = "⌂ Voltar ao Menu Principal"
	_return_menu_btn.custom_minimum_size = Vector2(360.0, 38.0)
	_return_menu_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_return_menu_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_alert_button(_return_menu_btn, 14, 6)
	_return_menu_btn.pressed.connect(_on_return_menu_pressed)
	_pause_tab_box.add_child(_return_menu_btn)

	# 2. System Settings Tab
	_settings_tab_box = VBoxContainer.new()
	_settings_tab_box.name = "PauseSettingsContent"
	_settings_tab_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_settings_tab_box.add_theme_constant_override("separation", 8)
	_settings_tab_box.visible = false
	root_vbox.add_child(_settings_tab_box)

	_system_settings_panel = SystemSettingsPanelScript.new()
	_system_settings_panel.name = "PauseSystemSettingsPanel"
	_system_settings_panel.build_ui()
	_system_settings_panel.set_close_button_visible(false)
	_settings_tab_box.add_child(_system_settings_panel)

	var back_from_settings: Button = Button.new()
	back_from_settings.text = "← Voltar"
	back_from_settings.custom_minimum_size = Vector2(0.0, 32.0)
	back_from_settings.focus_mode = Control.FOCUS_NONE
	back_from_settings.pressed.connect(func() -> void: select_tab("pause"))
	_settings_tab_box.add_child(back_from_settings)

	# 3. Gameplay Preferences Tab (in-match mode)
	_gameplay_tab_box = VBoxContainer.new()
	_gameplay_tab_box.name = "PauseGameplayContent"
	_gameplay_tab_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_gameplay_tab_box.add_theme_constant_override("separation", 8)
	_gameplay_tab_box.visible = false
	root_vbox.add_child(_gameplay_tab_box)

	_gameplay_panel = GameplaySettingsPanelScript.new()
	_gameplay_panel.name = "PauseGameplaySettingsPanel"
	_gameplay_panel.build_ui()
	_gameplay_panel.set_in_match_mode(true)
	_gameplay_tab_box.add_child(_gameplay_panel)

	var back_from_gp: Button = Button.new()
	back_from_gp.text = "← Voltar"
	back_from_gp.custom_minimum_size = Vector2(0.0, 32.0)
	back_from_gp.focus_mode = Control.FOCUS_NONE
	back_from_gp.pressed.connect(func() -> void: select_tab("pause"))
	_gameplay_tab_box.add_child(back_from_gp)

	select_tab("pause")


func bind(
	settings: GameSettingsScript,
	audio: TacticalAudioScript,
	profile: PlayerProfileLocalScript = null,
	auto_save: bool = true
) -> void:
	build_ui()
	if _system_settings_panel != null:
		_system_settings_panel.bind(settings, audio, auto_save)
	if _gameplay_panel != null:
		_gameplay_panel.bind(settings, profile, auto_save)
		_gameplay_panel.set_in_match_mode(true)


func open_pause(mode_label: String, is_online: bool, initial_tab: String = "pause") -> void:
	build_ui()
	_is_online_pvp = is_online
	_confirming_online_leave = false
	if _mode_label != null:
		_mode_label.text = mode_label
	if _restart_btn != null:
		_restart_btn.visible = not is_online
	_reset_return_button_text()
	if _system_settings_panel != null:
		_system_settings_panel.sync_from_settings()
	if _gameplay_panel != null:
		_gameplay_panel.sync_from_settings()
	select_tab(initial_tab)
	visible = true


func close_pause() -> void:
	_confirming_online_leave = false
	_reset_return_button_text()
	visible = false


func select_tab(tab_name: String) -> void:
	build_ui()
	var target: String = tab_name
	if target != "pause" and target != "settings" and target != "gameplay":
		target = "pause"
	_active_tab = target
	_confirming_online_leave = false
	_reset_return_button_text()

	if _pause_tab_box != null:
		_pause_tab_box.visible = (target == "pause")
	if _settings_tab_box != null:
		_settings_tab_box.visible = (target == "settings")
		if target == "settings" and _system_settings_panel != null:
			_system_settings_panel.sync_from_settings()
	if _gameplay_tab_box != null:
		_gameplay_tab_box.visible = (target == "gameplay")
		if target == "gameplay" and _gameplay_panel != null:
			_gameplay_panel.sync_from_settings()

	var active_col: Color = FuticBrandScript.GOLD
	var inactive_col: Color = FuticBrandScript.PARCHMENT
	if _tab_pause_btn != null:
		_tab_pause_btn.modulate = active_col if target == "pause" else inactive_col
	if _tab_settings_btn != null:
		_tab_settings_btn.modulate = active_col if target == "settings" else inactive_col
	if _tab_gameplay_btn != null:
		_tab_gameplay_btn.modulate = active_col if target == "gameplay" else inactive_col


func get_active_tab() -> String:
	return _active_tab


func is_confirming_online_leave() -> bool:
	return _confirming_online_leave


func get_system_settings_panel() -> SystemSettingsPanelScript:
	build_ui()
	return _system_settings_panel


func get_gameplay_settings_panel() -> GameplaySettingsPanelScript:
	build_ui()
	return _gameplay_panel


func _on_return_menu_pressed() -> void:
	if _is_online_pvp and not _confirming_online_leave:
		_confirming_online_leave = true
		if _return_menu_btn != null:
			_return_menu_btn.text = "⚠ Confirmar saída da partida online?"
			_return_menu_btn.modulate = Color(1.0, 0.42, 0.36, 1.0)
		return
	_confirming_online_leave = false
	_reset_return_button_text()
	return_to_menu_requested.emit()


func _reset_return_button_text() -> void:
	if _return_menu_btn != null:
		_return_menu_btn.text = "⌂ Voltar ao Menu Principal"
		FuticBrandScript.apply_alert_button(_return_menu_btn, 14, 6)
