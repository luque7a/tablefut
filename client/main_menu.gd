class_name MainMenu
extends Control

## Dedicated Main Menu UI with clean 4-section navigation:
## - "play": Jogar (Online, Bot, Tutorial, Sandbox, Reconnect)
## - "customize": Customização do Jogo ("club": CustomizationMenu 310 pts, "gameplay": Regras & Gameplay)
## - "settings": Configurações ("video": Vídeo & Gráficos, "audio": Áudio, "controls": Controles & Interface)
## - "how_to_play": Como Jogar (Guia tático estruturado)

signal play_bot_requested(bot_profile_id: String)
signal tutorial_requested(lesson_number: int)
signal sandbox_requested()
signal customize_requested()
signal multiplayer_requested()
signal team_coop_requested()
signal reconnect_session_requested()
signal quit_requested()
signal launch_bot_with_preset_requested(preset: TeamPresetScript)
signal launch_sandbox_with_preset_requested(preset: TeamPresetScript)
signal preset_changed(preset: TeamPresetScript)

const BotBaseScript: GDScript = preload("res://bots/bot_base.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const TacticalAudioScript: GDScript = preload("res://client/tactical_audio.gd")
const AudioSettingsPanelScript: GDScript = preload("res://client/audio_settings_panel.gd")
const SystemSettingsPanelScript: GDScript = preload("res://client/system_settings_panel.gd")
const GameplaySettingsPanelScript: GDScript = preload("res://client/gameplay_settings_panel.gd")
const CustomizationMenuScript: GDScript = preload("res://client/customization_menu.gd")
const GameSettingsScript: GDScript = preload("res://client/game_settings.gd")
const PlayerProfileLocalScript: GDScript = preload("res://client/player_profile_local.gd")
const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")
const FuticLogoControlScript: GDScript = preload("res://client/visuals/futic_logo_control.gd")

var _ui_built: bool = false
var _use_embedded_customizer: bool = true
var _active_tab: String = "play"
var _active_customize_subtab: String = "club"
var _game_settings: GameSettingsScript = null

var _backdrop: ColorRect = null
var _top_bar: PanelContainer = null
var _nav_play_btn: Button = null
var _nav_customize_btn: Button = null
var _nav_settings_btn: Button = null
var _nav_howto_btn: Button = null
var _quit_btn: Button = null

# Play tab
var _play_tab_root: CenterContainer = null
var _card: PanelContainer = null
var _bot_option: OptionButton = null
var _bot_rules_summary_lbl: Label = null
var _play_bot_btn: Button = null
var _tutorial_buttons: Array[Button] = []
var _sandbox_btn: Button = null
var _customize_btn: Button = null
var _multiplayer_btn: Button = null
var _team_coop_btn: Button = null
var _reconnect_btn: Button = null

# Customize tab
var _customize_tab_root: VBoxContainer = null
var _subtab_club_btn: Button = null
var _subtab_gameplay_btn: Button = null
var _club_container: Control = null
var _customization_menu: CustomizationMenuScript = null
var _gameplay_center: CenterContainer = null
var _gameplay_panel: GameplaySettingsPanelScript = null

# Settings tab
var _settings_tab_root: CenterContainer = null
var _system_settings_panel: SystemSettingsPanelScript = null

# How to Play tab
var _howto_tab_root: CenterContainer = null

var _bot_profiles: Array[Dictionary] = [
	{"id": BotBaseScript.PROFILE_DEFENSIVE_COUNTER, "label": "Bot Defensivo & Contra-Ataque"},
	{"id": BotBaseScript.PROFILE_POSSESSION_TIKI_TAKA, "label": "Bot Posse & Tiki-Taka"},
	{"id": BotBaseScript.PROFILE_PRESS_SWEEPER_GK, "label": "Bot Pressão & Goleiro-Linha"},
]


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

	_backdrop = ColorRect.new()
	_backdrop.name = "MenuBackdrop"
	_backdrop.color = Color(FuticBrandScript.NIGHT_TURF, 0.42)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.offset_left = 0.0
	_backdrop.offset_top = 0.0
	_backdrop.offset_right = 0.0
	_backdrop.offset_bottom = 0.0
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.name = "MainMenuRootVBox"
	root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_vbox.offset_left = 0.0
	root_vbox.offset_top = 0.0
	root_vbox.offset_right = 0.0
	root_vbox.offset_bottom = 0.0
	root_vbox.add_theme_constant_override("separation", 0)
	add_child(root_vbox)

	_build_top_nav_bar(root_vbox)

	var content_root: Control = Control.new()
	content_root.name = "MainMenuContent"
	content_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(content_root)

	_build_play_tab(content_root)
	_build_customize_tab(content_root)
	_build_settings_tab(content_root)
	_build_howto_tab(content_root)

	select_tab("play")
	select_customize_subtab("club")


func _build_top_nav_bar(parent: VBoxContainer) -> void:
	_top_bar = PanelContainer.new()
	_top_bar.name = "MainMenuTopBar"
	_top_bar.custom_minimum_size = Vector2(0.0, 54.0)
	var bar_style: StyleBoxFlat = StyleBoxFlat.new()
	bar_style.bg_color = Color(FuticBrandScript.NIGHT_TURF, 0.96)
	bar_style.border_color = FuticBrandScript.GOLD
	bar_style.border_width_bottom = 2
	bar_style.content_margin_left = 18
	bar_style.content_margin_right = 18
	bar_style.content_margin_top = 8
	bar_style.content_margin_bottom = 8
	_top_bar.add_theme_stylebox_override("panel", bar_style)
	parent.add_child(_top_bar)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.name = "TopNavHBox"
	hbox.add_theme_constant_override("separation", 10)
	_top_bar.add_child(hbox)

	var top_logo: FuticLogoControlScript = FuticLogoControlScript.new(
		FuticLogoControlScript.Mode.SYMBOL,
		FuticBrandScript.CHALK,
		FuticBrandScript.GOLD
	)
	top_logo.name = "TopBarFuticLogo"
	top_logo.custom_minimum_size = Vector2(40.0, 28.0)
	top_logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(top_logo)

	var brand_lbl: Label = Label.new()
	brand_lbl.name = "MenuTitleLabel"
	brand_lbl.text = FuticBrandScript.BRAND_NAME
	brand_lbl.add_theme_font_size_override("font_size", 19)
	brand_lbl.modulate = FuticBrandScript.CHALK
	brand_lbl.custom_minimum_size = Vector2(96.0, 0.0)
	hbox.add_child(brand_lbl)

	_nav_play_btn = _make_nav_button("NavPlayButton", "▶ Jogar", "play")
	hbox.add_child(_nav_play_btn)

	_nav_customize_btn = _make_nav_button("NavCustomizeButton", "Customização do Jogo", "customize")
	hbox.add_child(_nav_customize_btn)

	_nav_settings_btn = _make_nav_button("NavSettingsButton", "Configurações", "settings")
	hbox.add_child(_nav_settings_btn)

	_nav_howto_btn = _make_nav_button("NavHowToPlayButton", "Como Jogar", "how_to_play")
	hbox.add_child(_nav_howto_btn)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	_quit_btn = Button.new()
	_quit_btn.name = "QuitButton"
	_quit_btn.text = "Sair"
	_quit_btn.custom_minimum_size = Vector2(78.0, 34.0)
	_quit_btn.focus_mode = Control.FOCUS_NONE
	_quit_btn.visible = not OS.has_feature("web")
	FuticBrandScript.apply_alert_button(_quit_btn, 12, 4)
	_quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	hbox.add_child(_quit_btn)


func _make_nav_button(btn_name: String, text_label: String, tab_id: String) -> Button:
	var btn: Button = Button.new()
	btn.name = btn_name
	btn.text = text_label
	btn.custom_minimum_size = Vector2(126.0, 34.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(func() -> void: select_tab(tab_id))
	return btn


func _build_play_tab(parent: Control) -> void:
	_play_tab_root = CenterContainer.new()
	_play_tab_root.name = "PlayTabContent"
	_play_tab_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_play_tab_root.offset_left = 0.0
	_play_tab_root.offset_top = 0.0
	_play_tab_root.offset_right = 0.0
	_play_tab_root.offset_bottom = 0.0
	parent.add_child(_play_tab_root)

	var card: PanelContainer = PanelContainer.new()
	card.name = "MenuCard"
	card.custom_minimum_size = Vector2(560.0, 0.0)
	_card = card
	card.add_theme_stylebox_override("panel", _make_card_style(Color(FuticBrandScript.NIGHT_TURF, 0.96), FuticBrandScript.BRONZE, 22, 18))
	_play_tab_root.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "MenuVBox"
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	var hero_lockup: FuticLogoControlScript = FuticLogoControlScript.new(
		FuticLogoControlScript.Mode.LOCKUP_VERTICAL,
		FuticBrandScript.CHALK,
		FuticBrandScript.GOLD
	)
	hero_lockup.name = "HeroFuticLockup"
	hero_lockup.custom_minimum_size = Vector2(240.0, 112.0)
	hero_lockup.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(hero_lockup)

	var sub_lbl: Label = Label.new()
	sub_lbl.name = "MenuSubtitleLabel"
	sub_lbl.text = "%s • Futebol Tático 6x6" % FuticBrandScript.TAGLINE
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.modulate = FuticBrandScript.PARCHMENT
	vbox.add_child(sub_lbl)

	vbox.add_child(HSeparator.new())

	_reconnect_btn = Button.new()
	_reconnect_btn.name = "ReconnectSessionButton"
	_reconnect_btn.text = "↻ Reconectar à Partida em Andamento"
	_reconnect_btn.custom_minimum_size = Vector2(0.0, 36.0)
	_reconnect_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_primary_cta(_reconnect_btn, 14, 6)
	_reconnect_btn.visible = false
	_reconnect_btn.pressed.connect(func() -> void: reconnect_session_requested.emit())
	vbox.add_child(_reconnect_btn)

	_multiplayer_btn = Button.new()
	_multiplayer_btn.name = "MultiplayerButton"
	_multiplayer_btn.text = "🌐 Multiplayer Online"
	_multiplayer_btn.custom_minimum_size = Vector2(0.0, 42.0)
	_multiplayer_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_field_button(_multiplayer_btn, 14, 6)
	_multiplayer_btn.pressed.connect(func() -> void: multiplayer_requested.emit())
	vbox.add_child(_multiplayer_btn)

	vbox.add_child(HSeparator.new())

	# 1. Play vs Bot
	var bot_header_row: HBoxContainer = HBoxContainer.new()
	bot_header_row.add_theme_constant_override("separation", 8)
	vbox.add_child(bot_header_row)

	var bot_header: Label = Label.new()
	bot_header.text = "Jogar vs Bot"
	bot_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_header.modulate = FuticBrandScript.GOLD
	bot_header_row.add_child(bot_header)

	var adjust_rules_btn: Button = Button.new()
	adjust_rules_btn.name = "AdjustBotRulesButton"
	adjust_rules_btn.text = "Ajustar Regras"
	adjust_rules_btn.focus_mode = Control.FOCUS_NONE
	adjust_rules_btn.add_theme_font_size_override("font_size", 12)
	adjust_rules_btn.pressed.connect(func() -> void:
		select_tab("customize")
		select_customize_subtab("gameplay")
	)
	bot_header_row.add_child(adjust_rules_btn)

	_bot_rules_summary_lbl = Label.new()
	_bot_rules_summary_lbl.name = "BotRulesSummaryLabel"
	_bot_rules_summary_lbl.text = "2x15 turnos • Ranked (Prorr. + Pênaltis) • Sem relógio"
	_bot_rules_summary_lbl.modulate = FuticBrandScript.PARCHMENT
	_bot_rules_summary_lbl.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_bot_rules_summary_lbl)

	_bot_option = OptionButton.new()
	_bot_option.name = "BotProfileOption"
	_bot_option.focus_mode = Control.FOCUS_NONE
	for idx: int in range(_bot_profiles.size()):
		var entry: Dictionary = _bot_profiles[idx]
		_bot_option.add_item(str(entry["label"]), idx)
	_bot_option.select(0)
	vbox.add_child(_bot_option)

	_play_bot_btn = Button.new()
	_play_bot_btn.name = "PlayBotButton"
	_play_bot_btn.text = "JOGAR"
	_play_bot_btn.custom_minimum_size = Vector2(0.0, 44.0)
	_play_bot_btn.add_theme_font_size_override("font_size", 17)
	_play_bot_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_primary_cta(_play_bot_btn, 24, 8)
	_play_bot_btn.pressed.connect(func() -> void:
		play_bot_requested.emit(get_selected_bot_profile())
	)
	vbox.add_child(_play_bot_btn)

	vbox.add_child(HSeparator.new())

	# 2. Interactive Tutorial
	var tut_header: Label = Label.new()
	tut_header.text = "Tutorial Interativo"
	tut_header.modulate = FuticBrandScript.GOLD
	vbox.add_child(tut_header)

	var tut_row: HBoxContainer = HBoxContainer.new()
	tut_row.name = "TutorialButtonsRow"
	tut_row.add_theme_constant_override("separation", 8)
	vbox.add_child(tut_row)

	var tut_labels: Array[String] = [
		"Lição 1: 2 Fases",
		"Lição 2: Duelo & Carrinho",
		"Lição 3: Impedimento & FIN%",
	]
	for i: int in range(tut_labels.size()):
		var lesson_num: int = i + 1
		var tb: Button = Button.new()
		tb.name = "TutorialBtn%d" % lesson_num
		tb.text = tut_labels[i]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0.0, 34.0)
		tb.focus_mode = Control.FOCUS_NONE
		tb.pressed.connect(func() -> void:
			tutorial_requested.emit(lesson_num)
		)
		tut_row.add_child(tb)
		_tutorial_buttons.append(tb)

	# 3. Training Sandbox & Quick Link to Club Customizer
	var mode_header: Label = Label.new()
	mode_header.text = "Treino & Clube"
	mode_header.modulate = FuticBrandScript.GOLD
	vbox.add_child(mode_header)

	var mode_row: HBoxContainer = HBoxContainer.new()
	mode_row.name = "TrainingAndClubRow"
	mode_row.add_theme_constant_override("separation", 8)
	vbox.add_child(mode_row)

	_sandbox_btn = Button.new()
	_sandbox_btn.name = "SandboxButton"
	_sandbox_btn.text = "Modo Treino (Sandbox)"
	_sandbox_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sandbox_btn.custom_minimum_size = Vector2(0.0, 36.0)
	_sandbox_btn.focus_mode = Control.FOCUS_NONE
	_sandbox_btn.pressed.connect(func() -> void:
		sandbox_requested.emit()
	)
	mode_row.add_child(_sandbox_btn)

	_customize_btn = Button.new()
	_customize_btn.name = "CustomizeButton"
	_customize_btn.text = "Customizar Clube & Elenco (310 pts)"
	_customize_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_customize_btn.custom_minimum_size = Vector2(0.0, 36.0)
	_customize_btn.focus_mode = Control.FOCUS_NONE
	_customize_btn.pressed.connect(func() -> void:
		if _use_embedded_customizer:
			select_tab("customize")
			select_customize_subtab("club")
		customize_requested.emit()
	)
	mode_row.add_child(_customize_btn)
	vbox.add_child(FuticBrandScript.create_scarf_bar(3.0))


func _build_customize_tab(parent: Control) -> void:
	_customize_tab_root = VBoxContainer.new()
	_customize_tab_root.name = "CustomizeTabContent"
	_customize_tab_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_customize_tab_root.offset_left = 0.0
	_customize_tab_root.offset_top = 0.0
	_customize_tab_root.offset_right = 0.0
	_customize_tab_root.offset_bottom = 0.0
	_customize_tab_root.add_theme_constant_override("separation", 0)
	_customize_tab_root.visible = false
	parent.add_child(_customize_tab_root)

	var sub_bar: PanelContainer = PanelContainer.new()
	sub_bar.name = "CustomizeSubTabBar"
	var sub_style: StyleBoxFlat = StyleBoxFlat.new()
	sub_style.bg_color = Color(FuticBrandScript.NIGHT_TURF_PRESSED, 0.95)
	sub_style.border_color = FuticBrandScript.BRONZE
	sub_style.border_width_bottom = 1
	sub_style.content_margin_left = 18
	sub_style.content_margin_right = 18
	sub_style.content_margin_top = 8
	sub_style.content_margin_bottom = 8
	sub_bar.add_theme_stylebox_override("panel", sub_style)
	_customize_tab_root.add_child(sub_bar)

	var sub_row: HBoxContainer = HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 12)
	sub_bar.add_child(sub_row)

	_subtab_club_btn = Button.new()
	_subtab_club_btn.name = "SubTabClubButton"
	_subtab_club_btn.text = "Clube & Elenco (310 pts)"
	_subtab_club_btn.custom_minimum_size = Vector2(220.0, 30.0)
	_subtab_club_btn.focus_mode = Control.FOCUS_NONE
	_subtab_club_btn.pressed.connect(func() -> void: select_customize_subtab("club"))
	sub_row.add_child(_subtab_club_btn)

	_subtab_gameplay_btn = Button.new()
	_subtab_gameplay_btn.name = "SubTabGameplayButton"
	_subtab_gameplay_btn.text = "Regras & Gameplay"
	_subtab_gameplay_btn.custom_minimum_size = Vector2(200.0, 30.0)
	_subtab_gameplay_btn.focus_mode = Control.FOCUS_NONE
	_subtab_gameplay_btn.pressed.connect(func() -> void: select_customize_subtab("gameplay"))
	sub_row.add_child(_subtab_gameplay_btn)

	var body: Control = Control.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_customize_tab_root.add_child(body)

	# Sub-tab 1: Embedded Club & Roster Customizer
	_club_container = Control.new()
	_club_container.name = "ClubCustomizerContainer"
	_club_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_club_container.offset_left = 0.0
	_club_container.offset_top = 0.0
	_club_container.offset_right = 0.0
	_club_container.offset_bottom = 0.0
	body.add_child(_club_container)

	_customization_menu = CustomizationMenuScript.new()
	_customization_menu.name = "EmbeddedCustomizationMenu"
	_customization_menu.set_embedded_mode(true)
	_customization_menu.build_ui()
	_customization_menu.refresh_all()
	_customization_menu.preset_changed.connect(func(p: TeamPresetScript) -> void:
		preset_changed.emit(p)
	)
	_customization_menu.launch_bot_match_requested.connect(func(p: TeamPresetScript) -> void:
		launch_bot_with_preset_requested.emit(p)
	)
	_customization_menu.launch_sandbox_requested.connect(func(p: TeamPresetScript) -> void:
		launch_sandbox_with_preset_requested.emit(p)
	)
	_club_container.add_child(_customization_menu)

	# Sub-tab 2: Rules & Gameplay Preferences
	_gameplay_center = CenterContainer.new()
	_gameplay_center.name = "GameplaySettingsContainer"
	_gameplay_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_gameplay_center.offset_left = 0.0
	_gameplay_center.offset_top = 0.0
	_gameplay_center.offset_right = 0.0
	_gameplay_center.offset_bottom = 0.0
	_gameplay_center.visible = false
	body.add_child(_gameplay_center)

	var gp_card: PanelContainer = PanelContainer.new()
	gp_card.name = "GameplaySettingsCard"
	gp_card.custom_minimum_size = Vector2(780.0, 530.0)
	gp_card.add_theme_stylebox_override("panel", _make_card_style(Color(FuticBrandScript.NIGHT_TURF, 0.97), FuticBrandScript.BRONZE, 22, 18))
	_gameplay_center.add_child(gp_card)

	_gameplay_panel = GameplaySettingsPanelScript.new()
	_gameplay_panel.name = "GameplaySettingsPanel"
	_gameplay_panel.build_ui()
	_gameplay_panel.set_in_match_mode(false)
	_gameplay_panel.gameplay_settings_changed.connect(_refresh_bot_rules_summary)
	gp_card.add_child(_gameplay_panel)


func _build_settings_tab(parent: Control) -> void:
	_settings_tab_root = CenterContainer.new()
	_settings_tab_root.name = "SettingsTabContent"
	_settings_tab_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_tab_root.offset_left = 0.0
	_settings_tab_root.offset_top = 0.0
	_settings_tab_root.offset_right = 0.0
	_settings_tab_root.offset_bottom = 0.0
	_settings_tab_root.visible = false
	parent.add_child(_settings_tab_root)

	var settings_card: PanelContainer = PanelContainer.new()
	settings_card.name = "SettingsCard"
	settings_card.custom_minimum_size = Vector2(740.0, 560.0)
	settings_card.add_theme_stylebox_override("panel", _make_card_style(Color(FuticBrandScript.NIGHT_TURF, 0.97), FuticBrandScript.BRONZE, 22, 16))
	_settings_tab_root.add_child(settings_card)

	_system_settings_panel = SystemSettingsPanelScript.new()
	_system_settings_panel.name = "SystemSettingsPanel"
	_system_settings_panel.build_ui()
	_system_settings_panel.set_close_button_visible(false)
	settings_card.add_child(_system_settings_panel)


func _build_howto_tab(parent: Control) -> void:
	_howto_tab_root = CenterContainer.new()
	_howto_tab_root.name = "HowToPlayTabContent"
	_howto_tab_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_howto_tab_root.offset_left = 0.0
	_howto_tab_root.offset_top = 0.0
	_howto_tab_root.offset_right = 0.0
	_howto_tab_root.offset_bottom = 0.0
	_howto_tab_root.visible = false
	parent.add_child(_howto_tab_root)

	var card: PanelContainer = PanelContainer.new()
	card.name = "HowToPlayCard"
	card.custom_minimum_size = Vector2(720.0, 520.0)
	card.add_theme_stylebox_override("panel", _make_card_style(Color(FuticBrandScript.NIGHT_TURF, 0.97), FuticBrandScript.BRONZE, 22, 18))
	_howto_tab_root.add_child(card)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(scroll)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(vbox)

	var title_lbl: Label = Label.new()
	title_lbl.text = "Como Jogar — Guia Tático"
	title_lbl.add_theme_font_size_override("font_size", 20)
	title_lbl.modulate = FuticBrandScript.GOLD
	vbox.add_child(title_lbl)

	_add_help_section(vbox, "1. Turnos Simultâneos em 2 Fases",
		"• Ambos os técnicos planejam suas ordens em segredo e confirmam em Enter ou no botão CONFIRMAR TURNO.\n"
		+ "• Cada atleta pode executar no máximo 1 ação por fase (andar OU passar/chutar), totalizando até 2 ações por turno.\n"
		+ "• Na simulação, as duas fases são resolvidas simultaneamente com física contínua determinística.")

	_add_help_section(vbox, "2. Movimentação & Setas",
		"• Arraste qualquer atleta com o botão ESQUERDO para traçar o movimento da Etapa 1 (limitado pelo MOV).\n"
		+ "• Arraste com o botão DIREITO (ou Shift+Esq) para traçar o movimento da Etapa 2.\n"
		+ "• Arraste a ponta da seta para ajustar o destino, ou traga de volta à origem para cancelar.")

	_add_help_section(vbox, "3. Passe, Chute & Passe Encadeado",
		"• Duplo clique (Esq. ou Dir.) no portador da bola abre o modo de Passe/Chute.\n"
		+ "• Pressione F para alternar entre passe Rasteiro e Alto (maior alcance, pula marcação baixa).\n"
		+ "• Com um passe cadastrado no pé de um colega, duplo clique DIREITO no receptor permite encadear um passe na Fase 2.")

	_add_help_section(vbox, "4. Duelo, Carrinho & Skills",
		"• Carrinho (R): deslize defensivo agressivo com tempo de recarga (cooldown).\n"
		+ "• Use as teclas Q, W e E para armar as skills equipadas do atleta selecionado.\n"
		+ "• Segure Espaço para espiar rapidamente os cooldowns em campo.")

	_add_help_section(vbox, "5. Câmera, Replay & Atalhos",
		"• V: Alterna entre câmera Tática 3D inclinada e Top-Down ortográfica.\n"
		+ "• Scroll do mouse: Zoom | Botão do meio: Mover câmera (Pan).\n"
		+ "• G: Liga/desliga Ghost Preview | C: Replay cinematográfico | Tab: Câmera lenta 0.25x | M: Mudo | Esc: Pausa | F11 / Alt+Enter: Tela Cheia.")


func _add_help_section(parent: VBoxContainer, heading: String, body_text: String) -> void:
	var h: Label = Label.new()
	h.text = heading
	h.add_theme_font_size_override("font_size", 15)
	h.modulate = FuticBrandScript.GOLD
	parent.add_child(h)

	var b: Label = Label.new()
	b.text = body_text
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.modulate = FuticBrandScript.CHALK
	parent.add_child(b)


func _make_card_style(bg_col: Color, border_col: Color, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = FuticBrandScript.make_panel_style(bg_col, border_col, 2, 3, pad_x, pad_y)
	return style


func set_use_embedded_customizer(enabled: bool) -> void:
	_use_embedded_customizer = enabled


func open_menu() -> void:
	build_ui()
	if _system_settings_panel != null:
		_system_settings_panel.sync_from_settings()
	if _gameplay_panel != null:
		_gameplay_panel.sync_from_settings()
	_refresh_bot_rules_summary()
	visible = true


func close_menu() -> void:
	visible = false


func is_menu_open() -> bool:
	return visible


func bind_audio(audio: TacticalAudioScript) -> void:
	build_ui()
	if _system_settings_panel != null:
		_system_settings_panel.bind_audio(audio, true)


func bind_settings(
	settings: GameSettingsScript,
	profile: PlayerProfileLocalScript = null,
	auto_save: bool = true
) -> void:
	build_ui()
	if _game_settings != null and _game_settings.gameplay_changed.is_connected(_refresh_bot_rules_summary):
		_game_settings.gameplay_changed.disconnect(_refresh_bot_rules_summary)
	_game_settings = settings
	if _game_settings != null:
		_game_settings.gameplay_changed.connect(_refresh_bot_rules_summary)
	if _system_settings_panel != null:
		_system_settings_panel.bind(settings, null, auto_save)
	if _gameplay_panel != null:
		_gameplay_panel.bind(settings, profile, auto_save)
	_refresh_bot_rules_summary()


func _refresh_bot_rules_summary() -> void:
	if _bot_rules_summary_lbl == null:
		return
	if _game_settings != null:
		_bot_rules_summary_lbl.text = _game_settings.format_bot_rules_summary()
	else:
		_bot_rules_summary_lbl.text = "2x15 turnos • Ranked (Prorr. + Pênaltis) • Sem relógio"


func select_tab(tab_name: String) -> void:
	build_ui()
	var target: String = tab_name
	if target != "play" and target != "customize" and target != "settings" and target != "how_to_play":
		target = "play"
	_active_tab = target

	if _play_tab_root != null:
		_play_tab_root.visible = (target == "play")
	if _customize_tab_root != null:
		_customize_tab_root.visible = (target == "customize")
	if _settings_tab_root != null:
		_settings_tab_root.visible = (target == "settings")
		if target == "settings" and _system_settings_panel != null:
			_system_settings_panel.sync_from_settings()
	if _howto_tab_root != null:
		_howto_tab_root.visible = (target == "how_to_play")

	var active_col: Color = FuticBrandScript.GOLD
	var play_active_col: Color = FuticBrandScript.GOLD
	var inactive_col: Color = FuticBrandScript.PARCHMENT
	if _nav_play_btn != null:
		_nav_play_btn.modulate = play_active_col if target == "play" else inactive_col
	if _nav_customize_btn != null:
		_nav_customize_btn.modulate = active_col if target == "customize" else inactive_col
	if _nav_settings_btn != null:
		_nav_settings_btn.modulate = active_col if target == "settings" else inactive_col
	if _nav_howto_btn != null:
		_nav_howto_btn.modulate = active_col if target == "how_to_play" else inactive_col

	if _backdrop != null:
		_backdrop.color = Color(FuticBrandScript.NIGHT_TURF, 0.42 if target == "play" else 0.84)


func select_customize_subtab(subtab_name: String) -> void:
	build_ui()
	var target: String = "gameplay" if subtab_name == "gameplay" else "club"
	_active_customize_subtab = target
	if _club_container != null:
		_club_container.visible = (target == "club")
	if _gameplay_center != null:
		_gameplay_center.visible = (target == "gameplay")
		if target == "gameplay" and _gameplay_panel != null:
			_gameplay_panel.sync_from_settings()

	var active_col: Color = FuticBrandScript.GOLD
	var inactive_col: Color = FuticBrandScript.PARCHMENT
	if _subtab_club_btn != null:
		_subtab_club_btn.modulate = active_col if target == "club" else inactive_col
	if _subtab_gameplay_btn != null:
		_subtab_gameplay_btn.modulate = active_col if target == "gameplay" else inactive_col


func select_settings_subtab(subtab_name: String) -> void:
	build_ui()
	if _system_settings_panel != null:
		_system_settings_panel.select_subtab(subtab_name)


func get_active_tab() -> String:
	return _active_tab


func get_active_customize_subtab() -> String:
	return _active_customize_subtab


func get_active_settings_subtab() -> String:
	return _system_settings_panel.get_active_subtab() if _system_settings_panel != null else "video"


func get_audio_settings_panel() -> AudioSettingsPanelScript:
	build_ui()
	return _system_settings_panel.get_audio_settings_panel() if _system_settings_panel != null else null


func get_system_settings_panel() -> SystemSettingsPanelScript:
	build_ui()
	return _system_settings_panel


func get_gameplay_settings_panel() -> GameplaySettingsPanelScript:
	build_ui()
	return _gameplay_panel


func get_customization_menu() -> CustomizationMenuScript:
	build_ui()
	return _customization_menu


func set_reconnect_banner_visible(visible_flag: bool, detail_text: String = "") -> void:
	build_ui()
	if _reconnect_btn == null:
		return
	_reconnect_btn.visible = visible_flag
	if not detail_text.is_empty():
		_reconnect_btn.text = detail_text
	else:
		_reconnect_btn.text = "↻ Reconectar à Partida em Andamento"


func get_selected_bot_profile() -> String:
	build_ui()
	if _bot_option == null:
		return BotBaseScript.PROFILE_DEFENSIVE_COUNTER
	var idx: int = clampi(_bot_option.selected, 0, _bot_profiles.size() - 1)
	return str(_bot_profiles[idx]["id"])


func set_selected_bot_profile(profile_id: String) -> void:
	build_ui()
	if _bot_option == null:
		return
	for i: int in range(_bot_profiles.size()):
		if str(_bot_profiles[i]["id"]) == profile_id:
			_bot_option.select(i)
			return
