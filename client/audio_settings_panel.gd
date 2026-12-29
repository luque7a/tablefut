class_name AudioSettingsPanel
extends VBoxContainer

## Reusable Audio Configuration Panel for both MainMenu ("Configurações" tab)
## and the in-match audio modal (Headless / Desktop / Web safe).

signal close_requested()

const TacticalAudioScript: GDScript = preload("res://client/tactical_audio.gd")
const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")

var show_close_button: bool = false

var _ui_built: bool = false
var _syncing: bool = false
var _auto_save: bool = true
var _audio: TacticalAudioScript = null

var _mute_check: CheckBox = null
var _master_slider: HSlider = null
var _master_val_lbl: Label = null
var _sfx_slider: HSlider = null
var _sfx_val_lbl: Label = null
var _crowd_slider: HSlider = null
var _crowd_val_lbl: Label = null
var _ui_slider: HSlider = null
var _ui_val_lbl: Label = null
var _close_btn: Button = null


func _ready() -> void:
	build_ui()


func build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	add_theme_constant_override("separation", 10)
	theme = FuticBrandScript.get_theme()

	var header: Label = Label.new()
	header.name = "AudioSettingsTitle"
	header.text = "Configurações de Áudio"
	header.add_theme_font_size_override("font_size", 18)
	header.modulate = FuticBrandScript.GOLD
	add_child(header)

	_mute_check = CheckBox.new()
	_mute_check.name = "MuteCheckBox"
	_mute_check.text = "Silenciar todo o áudio (tecla M)"
	_mute_check.focus_mode = Control.FOCUS_NONE
	_mute_check.toggled.connect(_on_mute_toggled)
	add_child(_mute_check)

	add_child(HSeparator.new())

	var r_master: Dictionary = _add_slider_row("MasterVolumeSlider", "Volume Geral")
	_master_slider = r_master["slider"] as HSlider
	_master_val_lbl = r_master["value_label"] as Label
	_master_slider.value_changed.connect(func(v: float) -> void:
		_on_volume_slider_changed("master", v, _master_val_lbl)
	)

	var r_sfx: Dictionary = _add_slider_row("SfxVolumeSlider", "Efeitos de Campo (Bola / Carrinho / Defesa)")
	_sfx_slider = r_sfx["slider"] as HSlider
	_sfx_val_lbl = r_sfx["value_label"] as Label
	_sfx_slider.value_changed.connect(func(v: float) -> void:
		_on_volume_slider_changed("sfx", v, _sfx_val_lbl)
	)

	var r_crowd: Dictionary = _add_slider_row("CrowdVolumeSlider", "Torcida & Gol")
	_crowd_slider = r_crowd["slider"] as HSlider
	_crowd_val_lbl = r_crowd["value_label"] as Label
	_crowd_slider.value_changed.connect(func(v: float) -> void:
		_on_volume_slider_changed("crowd", v, _crowd_val_lbl)
	)

	var r_ui: Dictionary = _add_slider_row("UiAlertsVolumeSlider", "Apito, Relógio & Alertas")
	_ui_slider = r_ui["slider"] as HSlider
	_ui_val_lbl = r_ui["value_label"] as Label
	_ui_slider.value_changed.connect(func(v: float) -> void:
		_on_volume_slider_changed("ui_alerts", v, _ui_val_lbl)
	)

	add_child(HSeparator.new())

	var test_lbl: Label = Label.new()
	test_lbl.text = "Pré-visualização & Padrões"
	test_lbl.modulate = FuticBrandScript.GOLD
	add_child(test_lbl)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.name = "AudioTestButtonsRow"
	btn_row.add_theme_constant_override("separation", 6)
	add_child(btn_row)

	var btn_ball: Button = Button.new()
	btn_ball.name = "TestBallAudioButton"
	btn_ball.text = "Testar Bola"
	btn_ball.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_ball.focus_mode = Control.FOCUS_NONE
	btn_ball.pressed.connect(func() -> void: _preview_cue(TacticalAudioScript.CUE_BALL_TOUCH))
	btn_row.add_child(btn_ball)

	var btn_whistle: Button = Button.new()
	btn_whistle.name = "TestWhistleAudioButton"
	btn_whistle.text = "Testar Apito"
	btn_whistle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_whistle.focus_mode = Control.FOCUS_NONE
	btn_whistle.pressed.connect(func() -> void: _preview_cue(TacticalAudioScript.CUE_WHISTLE))
	btn_row.add_child(btn_whistle)

	var btn_goal: Button = Button.new()
	btn_goal.name = "TestGoalAudioButton"
	btn_goal.text = "Testar Gol"
	btn_goal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_goal.focus_mode = Control.FOCUS_NONE
	btn_goal.pressed.connect(func() -> void: _preview_cue(TacticalAudioScript.CUE_GOAL_CHEER))
	btn_row.add_child(btn_goal)

	var btn_reset: Button = Button.new()
	btn_reset.name = "ResetAudioDefaultsButton"
	btn_reset.text = "Restaurar Padrão"
	btn_reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_reset.focus_mode = Control.FOCUS_NONE
	btn_reset.pressed.connect(_on_reset_defaults_pressed)
	btn_row.add_child(btn_reset)

	_close_btn = Button.new()
	_close_btn.name = "CloseAudioSettingsButton"
	_close_btn.text = "Fechar"
	_close_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.visible = show_close_button
	_close_btn.pressed.connect(func() -> void: close_requested.emit())
	add_child(_close_btn)

	sync_from_audio()


func set_close_button_visible(vis: bool) -> void:
	show_close_button = vis
	build_ui()
	if _close_btn != null:
		_close_btn.visible = vis


func bind_audio(audio: TacticalAudioScript, auto_save: bool = true) -> void:
	build_ui()
	_auto_save = auto_save
	if _audio != null and _audio.settings_changed.is_connected(_on_audio_settings_changed):
		_audio.settings_changed.disconnect(_on_audio_settings_changed)
	_audio = audio
	if _audio != null and not _audio.settings_changed.is_connected(_on_audio_settings_changed):
		_audio.settings_changed.connect(_on_audio_settings_changed)
	sync_from_audio()


func sync_from_audio() -> void:
	build_ui()
	var s: Dictionary = _audio.get_audio_settings() if _audio != null else {
		"muted": false,
		"master": 0.85,
		"sfx": 0.90,
		"crowd": 0.85,
		"ui_alerts": 0.85,
	}
	_syncing = true
	if _mute_check != null:
		_mute_check.button_pressed = bool(s.get("muted", false))
	_set_slider_display(_master_slider, _master_val_lbl, float(s.get("master", 0.85)))
	_set_slider_display(_sfx_slider, _sfx_val_lbl, float(s.get("sfx", 0.90)))
	_set_slider_display(_crowd_slider, _crowd_val_lbl, float(s.get("crowd", 0.85)))
	_set_slider_display(_ui_slider, _ui_val_lbl, float(s.get("ui_alerts", 0.85)))
	_syncing = false


func _add_slider_row(slider_name: String, label_text: String) -> Dictionary:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	add_child(box)

	var top: HBoxContainer = HBoxContainer.new()
	box.add_child(top)

	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(lbl)

	var val_lbl: Label = Label.new()
	val_lbl.text = "85%"
	val_lbl.custom_minimum_size = Vector2(46.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.modulate = FuticBrandScript.GOLD
	top.add_child(val_lbl)

	var slider: HSlider = HSlider.new()
	slider.name = slider_name
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.value = 85.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(slider)

	return {"slider": slider, "value_label": val_lbl}


func _set_slider_display(slider: HSlider, lbl: Label, normalized_val: float) -> void:
	var pct: int = clampi(int(round(normalized_val * 100.0)), 0, 100)
	if slider != null:
		slider.value = float(pct)
	if lbl != null:
		lbl.text = "%d%%" % pct


func _on_mute_toggled(pressed: bool) -> void:
	if _syncing or _audio == null:
		return
	_audio.set_muted(pressed, _auto_save)


func _on_volume_slider_changed(key: String, raw_pct: float, lbl: Label) -> void:
	var pct: int = clampi(int(round(raw_pct)), 0, 100)
	if lbl != null:
		lbl.text = "%d%%" % pct
	if _syncing or _audio == null:
		return
	var norm: float = float(pct) / 100.0
	match key:
		"master":
			_audio.set_master_volume(norm, _auto_save)
		"sfx":
			_audio.set_sfx_volume(norm, _auto_save)
		"crowd":
			_audio.set_crowd_volume(norm, _auto_save)
		"ui_alerts":
			_audio.set_ui_alerts_volume(norm, _auto_save)


func _on_reset_defaults_pressed() -> void:
	if _audio != null:
		_audio.reset_audio_settings(_auto_save)
	sync_from_audio()


func _preview_cue(cue_name: String) -> void:
	if _audio != null:
		_audio.play_cue(cue_name, 1.0, {"source": "audio_settings_preview"})


func _on_audio_settings_changed(_settings: Dictionary) -> void:
	if not _syncing:
		sync_from_audio()
