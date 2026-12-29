class_name SystemSettingsPanel
extends VBoxContainer

## Unified System Settings Panel with 3 sub-tabs:
## - "video": Vídeo & Gráficos (Display, FPS, Shadows, MSAA, Scale, Stadium Details, Menu 3D)
## - "audio": Áudio (reuses AudioSettingsPanel)
## - "controls": Controles & Interface (Default Camera, Sensitivity, Grid, Shortcuts Reference)

signal settings_applied(category: String)
signal close_requested()

const GameSettingsScript: GDScript = preload("res://client/game_settings.gd")
const TacticalAudioScript: GDScript = preload("res://client/tactical_audio.gd")
const AudioSettingsPanelScript: GDScript = preload("res://client/audio_settings_panel.gd")
const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")

var show_close_button: bool = false

var _ui_built: bool = false
var _syncing: bool = false
var _auto_save: bool = true
var _active_subtab: String = "video"
var _settings: GameSettingsScript = null
var _audio: TacticalAudioScript = null

# Sub-tab bar
var _subtab_video_btn: Button = null
var _subtab_audio_btn: Button = null
var _subtab_controls_btn: Button = null

# Tab containers
var _video_scroll: ScrollContainer = null
var _audio_scroll: ScrollContainer = null
var _controls_scroll: ScrollContainer = null

# Video controls
var _window_mode_opt: OptionButton = null
var _resolution_opt: OptionButton = null
var _vsync_check: CheckBox = null
var _fps_limit_opt: OptionButton = null
var _shadows_check: CheckBox = null
var _msaa_opt: OptionButton = null
var _render_scale_opt: OptionButton = null
var _stadium_details_check: CheckBox = null
var _menu_bg_3d_check: CheckBox = null
var _menu_bg_orbit_check: CheckBox = null
var _reset_video_btn: Button = null

# Audio panel
var _audio_panel: AudioSettingsPanelScript = null

# Controls & Interface controls
var _default_camera_opt: OptionButton = null
var _cam_sens_slider: HSlider = null
var _cam_sens_lbl: Label = null
var _grid_visible_check: CheckBox = null
var _grid_opacity_slider: HSlider = null
var _grid_opacity_lbl: Label = null
var _reset_controls_btn: Button = null

var _close_btn: Button = null


func _ready() -> void:
	build_ui()


func build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	theme = FuticBrandScript.get_theme()

	var tabs_row: HBoxContainer = HBoxContainer.new()
	tabs_row.name = "SystemSettingsSubTabsRow"
	tabs_row.add_theme_constant_override("separation", 6)
	add_child(tabs_row)

	_subtab_video_btn = Button.new()
	_subtab_video_btn.name = "VideoSubTabButton"
	_subtab_video_btn.text = "Vídeo & Gráficos"
	_subtab_video_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_subtab_video_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_subtab_video_btn.focus_mode = Control.FOCUS_NONE
	_subtab_video_btn.pressed.connect(func() -> void: select_subtab("video"))
	tabs_row.add_child(_subtab_video_btn)

	_subtab_audio_btn = Button.new()
	_subtab_audio_btn.name = "AudioSubTabButton"
	_subtab_audio_btn.text = "Áudio"
	_subtab_audio_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_subtab_audio_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_subtab_audio_btn.focus_mode = Control.FOCUS_NONE
	_subtab_audio_btn.pressed.connect(func() -> void: select_subtab("audio"))
	tabs_row.add_child(_subtab_audio_btn)

	_subtab_controls_btn = Button.new()
	_subtab_controls_btn.name = "ControlsSubTabButton"
	_subtab_controls_btn.text = "Controles & Interface"
	_subtab_controls_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_subtab_controls_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_subtab_controls_btn.focus_mode = Control.FOCUS_NONE
	_subtab_controls_btn.pressed.connect(func() -> void: select_subtab("controls"))
	tabs_row.add_child(_subtab_controls_btn)

	add_child(HSeparator.new())

	_build_video_tab()
	_build_audio_tab()
	_build_controls_tab()

	_close_btn = Button.new()
	_close_btn.name = "CloseSystemSettingsButton"
	_close_btn.text = "Fechar"
	_close_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.visible = show_close_button
	_close_btn.pressed.connect(func() -> void: close_requested.emit())
	add_child(_close_btn)

	select_subtab("video")
	sync_from_settings()


func _build_video_tab() -> void:
	_video_scroll = ScrollContainer.new()
	_video_scroll.name = "VideoTabContent"
	_video_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_video_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_video_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_video_scroll)

	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	_video_scroll.add_child(box)

	var title_lbl: Label = Label.new()
	title_lbl.text = "Vídeo & Gráficos"
	title_lbl.add_theme_font_size_override("font_size", 17)
	title_lbl.modulate = FuticBrandScript.GOLD
	box.add_child(title_lbl)

	var is_web: bool = OS.has_feature("web")

	var r_wm: HBoxContainer = _make_option_row(box, "Modo de Tela:")
	_window_mode_opt = OptionButton.new()
	_window_mode_opt.name = "WindowModeOption"
	_window_mode_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_window_mode_opt.focus_mode = Control.FOCUS_NONE
	_window_mode_opt.add_item("Janela", 0)
	_window_mode_opt.add_item("Tela Cheia", 1)
	_window_mode_opt.add_item("Sem Bordas", 2)
	_window_mode_opt.disabled = is_web
	_window_mode_opt.item_selected.connect(func(idx: int) -> void:
		_on_video_changed("window_mode", idx)
		_refresh_resolution_enabled()
	)
	r_wm.add_child(_window_mode_opt)

	var r_res: HBoxContainer = _make_option_row(box, "Resolução:")
	_resolution_opt = OptionButton.new()
	_resolution_opt.name = "ResolutionOption"
	_resolution_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_resolution_opt.focus_mode = Control.FOCUS_NONE
	for i: int in range(GameSettingsScript.VALID_RESOLUTIONS.size()):
		_resolution_opt.add_item(GameSettingsScript.VALID_RESOLUTIONS[i], i)
	_resolution_opt.disabled = is_web
	_resolution_opt.item_selected.connect(func(idx: int) -> void:
		var clamped: int = clampi(idx, 0, GameSettingsScript.VALID_RESOLUTIONS.size() - 1)
		_on_video_changed("resolution", GameSettingsScript.VALID_RESOLUTIONS[clamped])
	)
	r_res.add_child(_resolution_opt)

	if is_web:
		var web_note: Label = Label.new()
		web_note.text = "Modo de tela e resolução são controlados pelo navegador na versão Web."
		web_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		web_note.modulate = FuticBrandScript.PARCHMENT
		box.add_child(web_note)

	var r_fps: HBoxContainer = _make_option_row(box, "Limite de FPS:")
	_fps_limit_opt = OptionButton.new()
	_fps_limit_opt.name = "FpsLimitOption"
	_fps_limit_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fps_limit_opt.focus_mode = Control.FOCUS_NONE
	var fps_labels: Array[String] = ["Sem Limite", "60 FPS", "120 FPS", "144 FPS"]
	for i: int in range(GameSettingsScript.VALID_FPS_LIMITS.size()):
		_fps_limit_opt.add_item(fps_labels[i], i)
	_fps_limit_opt.item_selected.connect(func(idx: int) -> void:
		var clamped: int = clampi(idx, 0, GameSettingsScript.VALID_FPS_LIMITS.size() - 1)
		_on_video_changed("fps_limit", GameSettingsScript.VALID_FPS_LIMITS[clamped])
	)
	r_fps.add_child(_fps_limit_opt)

	_vsync_check = CheckBox.new()
	_vsync_check.name = "VsyncCheckBox"
	_vsync_check.text = "Ativar V-Sync (reduz rasgos de imagem)"
	_vsync_check.focus_mode = Control.FOCUS_NONE
	_vsync_check.disabled = is_web
	_vsync_check.toggled.connect(func(pressed: bool) -> void: _on_video_changed("vsync", pressed))
	box.add_child(_vsync_check)

	box.add_child(HSeparator.new())

	_shadows_check = CheckBox.new()
	_shadows_check.name = "ShadowsCheckBox"
	_shadows_check.text = "Sombras 3D da luz principal"
	_shadows_check.focus_mode = Control.FOCUS_NONE
	_shadows_check.toggled.connect(func(pressed: bool) -> void: _on_video_changed("shadows_enabled", pressed))
	box.add_child(_shadows_check)

	var r_msaa: HBoxContainer = _make_option_row(box, "Anti-Aliasing (MSAA 3D):")
	_msaa_opt = OptionButton.new()
	_msaa_opt.name = "MsaaOption"
	_msaa_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_msaa_opt.focus_mode = Control.FOCUS_NONE
	_msaa_opt.add_item("Desligado", 0)
	_msaa_opt.add_item("2x (Equilibrado)", 1)
	_msaa_opt.add_item("4x (Alto)", 2)
	_msaa_opt.item_selected.connect(func(idx: int) -> void: _on_video_changed("msaa_3d", idx))
	r_msaa.add_child(_msaa_opt)

	var r_scale: HBoxContainer = _make_option_row(box, "Escala de Renderização 3D:")
	_render_scale_opt = OptionButton.new()
	_render_scale_opt.name = "RenderScaleOption"
	_render_scale_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_render_scale_opt.focus_mode = Control.FOCUS_NONE
	_render_scale_opt.add_item("75% (Desempenho)", 0)
	_render_scale_opt.add_item("85% (Balanceado)", 1)
	_render_scale_opt.add_item("100% (Nativo)", 2)
	_render_scale_opt.item_selected.connect(func(idx: int) -> void:
		var clamped: int = clampi(idx, 0, GameSettingsScript.VALID_RENDER_SCALES.size() - 1)
		_on_video_changed("render_scale", GameSettingsScript.VALID_RENDER_SCALES[clamped])
	)
	r_scale.add_child(_render_scale_opt)

	_stadium_details_check = CheckBox.new()
	_stadium_details_check.name = "StadiumDetailsCheckBox"
	_stadium_details_check.text = "Exibir torcida e detalhes do estádio (refletores/bandeirinhas)"
	_stadium_details_check.focus_mode = Control.FOCUS_NONE
	_stadium_details_check.toggled.connect(func(pressed: bool) -> void: _on_video_changed("stadium_details_enabled", pressed))
	box.add_child(_stadium_details_check)

	box.add_child(HSeparator.new())

	_menu_bg_3d_check = CheckBox.new()
	_menu_bg_3d_check.name = "MenuBg3DCheckBox"
	_menu_bg_3d_check.text = "Renderizar estádio 3D no fundo do Menu Principal"
	_menu_bg_3d_check.focus_mode = Control.FOCUS_NONE
	_menu_bg_3d_check.toggled.connect(func(pressed: bool) -> void:
		_on_video_changed("menu_bg_3d_enabled", pressed)
		if _menu_bg_orbit_check != null:
			_menu_bg_orbit_check.disabled = not pressed
	)
	box.add_child(_menu_bg_3d_check)

	_menu_bg_orbit_check = CheckBox.new()
	_menu_bg_orbit_check.name = "MenuBgOrbitCheckBox"
	_menu_bg_orbit_check.text = "Câmera orbital suave no fundo do Menu Principal"
	_menu_bg_orbit_check.focus_mode = Control.FOCUS_NONE
	_menu_bg_orbit_check.toggled.connect(func(pressed: bool) -> void: _on_video_changed("menu_bg_orbit_enabled", pressed))
	box.add_child(_menu_bg_orbit_check)

	box.add_child(HSeparator.new())

	_reset_video_btn = Button.new()
	_reset_video_btn.name = "ResetVideoDefaultsButton"
	_reset_video_btn.text = "Restaurar Padrões de Vídeo"
	_reset_video_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_reset_video_btn.focus_mode = Control.FOCUS_NONE
	_reset_video_btn.pressed.connect(func() -> void:
		if _settings != null:
			_settings.reset_video_defaults(_auto_save)
			_apply_engine_if_possible()
		sync_from_settings()
		settings_applied.emit("video")
	)
	box.add_child(_reset_video_btn)


func _build_audio_tab() -> void:
	_audio_scroll = ScrollContainer.new()
	_audio_scroll.name = "AudioTabContent"
	_audio_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_audio_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_audio_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_audio_scroll)

	_audio_panel = AudioSettingsPanelScript.new()
	_audio_panel.name = "EmbeddedAudioSettingsPanel"
	_audio_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_audio_panel.build_ui()
	_audio_panel.set_close_button_visible(false)
	_audio_scroll.add_child(_audio_panel)


func _build_controls_tab() -> void:
	_controls_scroll = ScrollContainer.new()
	_controls_scroll.name = "ControlsTabContent"
	_controls_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_controls_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_controls_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_controls_scroll)

	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	_controls_scroll.add_child(box)

	var title_lbl: Label = Label.new()
	title_lbl.text = "Controles & Interface"
	title_lbl.add_theme_font_size_override("font_size", 17)
	title_lbl.modulate = FuticBrandScript.GOLD
	box.add_child(title_lbl)

	var r_cam: HBoxContainer = _make_option_row(box, "Câmera Padrão da Partida:")
	_default_camera_opt = OptionButton.new()
	_default_camera_opt.name = "DefaultCameraOption"
	_default_camera_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_default_camera_opt.focus_mode = Control.FOCUS_NONE
	_default_camera_opt.add_item("Tática 3D (Inclinada)", 0)
	_default_camera_opt.add_item("Top-Down 2D (Ortográfica)", 1)
	_default_camera_opt.item_selected.connect(func(idx: int) -> void: _on_controls_changed("default_camera_mode", idx))
	r_cam.add_child(_default_camera_opt)

	var sens_dict: Dictionary = _make_slider_row(box, "CameraSensitivitySlider", "Sensibilidade da Câmera (Zoom / Pan)", 50.0, 200.0, 5.0)
	_cam_sens_slider = sens_dict["slider"] as HSlider
	_cam_sens_lbl = sens_dict["value_label"] as Label
	_cam_sens_slider.value_changed.connect(func(val: float) -> void:
		if _cam_sens_lbl != null:
			_cam_sens_lbl.text = "%d%%" % int(round(val))
		_on_controls_changed("camera_sensitivity", val / 100.0)
	)

	box.add_child(HSeparator.new())

	_grid_visible_check = CheckBox.new()
	_grid_visible_check.name = "GridVisibleCheckBox"
	_grid_visible_check.text = "Exibir grade tática do gramado"
	_grid_visible_check.focus_mode = Control.FOCUS_NONE
	_grid_visible_check.toggled.connect(func(pressed: bool) -> void:
		_on_controls_changed("grid_visible", pressed)
		if _grid_opacity_slider != null:
			_grid_opacity_slider.editable = pressed
	)
	box.add_child(_grid_visible_check)

	var op_dict: Dictionary = _make_slider_row(box, "GridOpacitySlider", "Opacidade da Grade", 5.0, 50.0, 1.0)
	_grid_opacity_slider = op_dict["slider"] as HSlider
	_grid_opacity_lbl = op_dict["value_label"] as Label
	_grid_opacity_slider.value_changed.connect(func(val: float) -> void:
		if _grid_opacity_lbl != null:
			_grid_opacity_lbl.text = "%d%%" % int(round(val))
		_on_controls_changed("grid_opacity", val / 100.0)
	)

	var shortcuts_panel: PanelContainer = PanelContainer.new()
	shortcuts_panel.name = "ShortcutsSummaryPanel"
	var s_style: StyleBoxFlat = StyleBoxFlat.new()
	s_style.bg_color = Color(FuticBrandScript.NIGHT_TURF_CARD, 0.96)
	s_style.border_color = FuticBrandScript.BRONZE
	s_style.set_border_width_all(1)
	s_style.set_corner_radius_all(8)
	s_style.content_margin_left = 12
	s_style.content_margin_right = 12
	s_style.content_margin_top = 8
	s_style.content_margin_bottom = 8
	shortcuts_panel.add_theme_stylebox_override("panel", s_style)
	box.add_child(shortcuts_panel)

	var s_vbox: VBoxContainer = VBoxContainer.new()
	s_vbox.add_theme_constant_override("separation", 3)
	shortcuts_panel.add_child(s_vbox)

	var s_title: Label = Label.new()
	s_title.text = "Atalhos de Teclado:"
	s_title.modulate = FuticBrandScript.GOLD
	s_vbox.add_child(s_title)

	var s_body: Label = Label.new()
	s_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s_body.modulate = FuticBrandScript.CHALK
	s_body.text = (
		"Enter: Confirmar turno  |  Ctrl+Z: Desfazer  |  Esc: Menu de pausa / Cancelar modo\n"
		+ "F: Alternar passe rasteiro/alto  |  R: Carrinho  |  Q / W / E: Skills do atleta\n"
		+ "V: Alternar câmera 3D/Topo  |  G: Ghost Preview  |  Espaço: Espiar cooldowns\n"
		+ "C: Replay cinematográfico  |  Tab: Câmera lenta 0.25x  |  M: Silenciar áudio\n"
		+ "F11 / Alt+Enter: Alternar Tela Cheia"
	)
	s_vbox.add_child(s_body)

	_reset_controls_btn = Button.new()
	_reset_controls_btn.name = "ResetControlsDefaultsButton"
	_reset_controls_btn.text = "Restaurar Padrões de Controles"
	_reset_controls_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_reset_controls_btn.focus_mode = Control.FOCUS_NONE
	_reset_controls_btn.pressed.connect(func() -> void:
		if _settings != null:
			_settings.reset_controls_defaults(_auto_save)
		sync_from_settings()
		settings_applied.emit("controls")
	)
	box.add_child(_reset_controls_btn)


func bind(settings: GameSettingsScript, audio: TacticalAudioScript = null, auto_save: bool = true) -> void:
	build_ui()
	_auto_save = auto_save
	if _settings != null:
		if _settings.video_changed.is_connected(_on_external_settings_changed):
			_settings.video_changed.disconnect(_on_external_settings_changed)
		if _settings.controls_changed.is_connected(_on_external_settings_changed):
			_settings.controls_changed.disconnect(_on_external_settings_changed)
	_settings = settings
	if _settings != null:
		_settings.video_changed.connect(_on_external_settings_changed)
		_settings.controls_changed.connect(_on_external_settings_changed)
	if audio != null:
		bind_audio(audio, auto_save)
	sync_from_settings()


func bind_audio(audio: TacticalAudioScript, auto_save: bool = true) -> void:
	build_ui()
	_audio = audio
	if _audio_panel != null:
		_audio_panel.bind_audio(audio, auto_save)


func get_audio_settings_panel() -> AudioSettingsPanelScript:
	build_ui()
	return _audio_panel


func set_close_button_visible(vis: bool) -> void:
	show_close_button = vis
	build_ui()
	if _close_btn != null:
		_close_btn.visible = vis


func select_subtab(tab_name: String) -> void:
	build_ui()
	var target: String = tab_name
	if target != "video" and target != "audio" and target != "controls":
		target = "video"
	_active_subtab = target
	if _video_scroll != null:
		_video_scroll.visible = (target == "video")
	if _audio_scroll != null:
		_audio_scroll.visible = (target == "audio")
		if target == "audio" and _audio_panel != null:
			_audio_panel.sync_from_audio()
	if _controls_scroll != null:
		_controls_scroll.visible = (target == "controls")

	var active_col: Color = FuticBrandScript.GOLD
	var inactive_col: Color = FuticBrandScript.PARCHMENT
	if _subtab_video_btn != null:
		_subtab_video_btn.modulate = active_col if target == "video" else inactive_col
	if _subtab_audio_btn != null:
		_subtab_audio_btn.modulate = active_col if target == "audio" else inactive_col
	if _subtab_controls_btn != null:
		_subtab_controls_btn.modulate = active_col if target == "controls" else inactive_col


func get_active_subtab() -> String:
	return _active_subtab


func sync_from_settings() -> void:
	build_ui()
	var s: GameSettingsScript = _settings if _settings != null else GameSettingsScript.new()
	_syncing = true

	if _window_mode_opt != null:
		_window_mode_opt.select(clampi(s.window_mode, 0, 2))
	if _resolution_opt != null:
		var r_idx: int = GameSettingsScript.VALID_RESOLUTIONS.find(s.resolution)
		_resolution_opt.select(maxi(0, r_idx))
	if _vsync_check != null:
		_vsync_check.button_pressed = s.vsync
	if _fps_limit_opt != null:
		var f_idx: int = GameSettingsScript.VALID_FPS_LIMITS.find(s.fps_limit)
		_fps_limit_opt.select(maxi(0, f_idx))
	if _shadows_check != null:
		_shadows_check.button_pressed = s.shadows_enabled
	if _msaa_opt != null:
		_msaa_opt.select(clampi(s.msaa_3d, 0, 2))
	if _render_scale_opt != null:
		var sc_idx: int = GameSettingsScript.VALID_RENDER_SCALES.find(s.render_scale)
		_render_scale_opt.select(maxi(0, sc_idx))
	if _stadium_details_check != null:
		_stadium_details_check.button_pressed = s.stadium_details_enabled
	if _menu_bg_3d_check != null:
		_menu_bg_3d_check.button_pressed = s.menu_bg_3d_enabled
	if _menu_bg_orbit_check != null:
		_menu_bg_orbit_check.button_pressed = s.menu_bg_orbit_enabled
		_menu_bg_orbit_check.disabled = not s.menu_bg_3d_enabled
	_refresh_resolution_enabled()

	if _default_camera_opt != null:
		_default_camera_opt.select(clampi(s.default_camera_mode, 0, 1))
	var sens_pct: int = clampi(int(round(s.camera_sensitivity * 100.0)), 50, 200)
	if _cam_sens_slider != null:
		_cam_sens_slider.value = float(sens_pct)
	if _cam_sens_lbl != null:
		_cam_sens_lbl.text = "%d%%" % sens_pct
	if _grid_visible_check != null:
		_grid_visible_check.button_pressed = s.grid_visible
	var op_pct: int = clampi(int(round(s.grid_opacity * 100.0)), 5, 50)
	if _grid_opacity_slider != null:
		_grid_opacity_slider.value = float(op_pct)
		_grid_opacity_slider.editable = s.grid_visible
	if _grid_opacity_lbl != null:
		_grid_opacity_lbl.text = "%d%%" % op_pct

	if _audio_panel != null:
		_audio_panel.sync_from_audio()

	_syncing = false


func _refresh_resolution_enabled() -> void:
	if _resolution_opt == null:
		return
	var is_web: bool = OS.has_feature("web")
	var is_windowed: bool = (_window_mode_opt == null or _window_mode_opt.selected == 0)
	_resolution_opt.disabled = is_web or not is_windowed


func _on_video_changed(key: String, value: Variant) -> void:
	if _syncing or _settings == null:
		return
	_settings.set_video_setting(key, value, _auto_save)
	_apply_engine_if_possible()
	settings_applied.emit("video")


func _on_controls_changed(key: String, value: Variant) -> void:
	if _syncing or _settings == null:
		return
	_settings.set_controls_setting(key, value, _auto_save)
	settings_applied.emit("controls")


func _apply_engine_if_possible() -> void:
	if _settings != null:
		var vp: Viewport = get_viewport() if is_inside_tree() else null
		_settings.apply_to_engine(vp)


func _on_external_settings_changed() -> void:
	if not _syncing:
		sync_from_settings()


func _make_option_row(parent: VBoxContainer, label_text: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(190.0, 0.0)
	row.add_child(lbl)
	return row


func _make_slider_row(
	parent: VBoxContainer,
	slider_name: String,
	label_text: String,
	min_v: float,
	max_v: float,
	step_v: float
) -> Dictionary:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	parent.add_child(box)

	var top: HBoxContainer = HBoxContainer.new()
	box.add_child(top)

	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(lbl)

	var val_lbl: Label = Label.new()
	val_lbl.custom_minimum_size = Vector2(52.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.modulate = FuticBrandScript.GOLD
	top.add_child(val_lbl)

	var slider: HSlider = HSlider.new()
	slider.name = slider_name
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(slider)

	return {"slider": slider, "value_label": val_lbl}
