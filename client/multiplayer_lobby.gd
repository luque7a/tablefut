class_name MultiplayerLobby
extends Control

## Private-Room Online Multiplayer Lobby overlay matching MainMenu's visual style.
## Supports Hosting (cloudflared WSS Quick Tunnel / LAN / Dedicated Server),
## Joining via unified invite code ("TTS1:..." or ws(s)://...#CODE),
## and the Waiting Room with blind preset selection before kickoff.

signal close_requested()
signal open_customizer_requested()
signal team_coop_mode_requested()
signal host_room_requested(options: Dictionary)
signal join_room_requested(ws_url: String, room_code: String)
signal lock_preset_requested(preset: TeamPresetScript)
signal leave_room_requested()
signal update_rules_requested(rules: Dictionary)
signal download_cloudflared_requested()
signal nickname_changed(new_nick: String)

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
const PlayerProfileLocalScript: GDScript = preload("res://client/player_profile_local.gd")
const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")
const FuticLogoControlScript: GDScript = preload("res://client/visuals/futic_logo_control.gd")

var _ui_built: bool = false
var _in_waiting_room: bool = false
var _is_host: bool = false
var _presets_cache: Array[TeamPresetScript] = []

var _nickname_edit: LineEdit = null
var _status_label: Label = null

# Mode branching hub + Entry tabs container (Create / Join)
var _mode_hub_box: VBoxContainer = null
var _branch_1v1_btn: Button = null
var _branch_coop_btn: Button = null
var _entry_box: VBoxContainer = null
var _tab_create_btn: Button = null
var _tab_join_btn: Button = null
var _create_panel: VBoxContainer = null
var _join_panel: VBoxContainer = null

# Create room controls
var _net_mode_option: OptionButton = null
var _external_url_row: HBoxContainer = null
var _external_url_edit: LineEdit = null
var _cf_status_row: HBoxContainer = null
var _cf_status_label: Label = null
var _cf_download_btn: Button = null
var _cf_progress_bar: ProgressBar = null
var _turns_option: OptionButton = null
var _clock_option: OptionButton = null
var _tiebreaker_option: OptionButton = null
var _create_btn: Button = null

# Join room controls
var _invite_input_edit: LineEdit = null
var _code_override_edit: LineEdit = null
var _join_btn: Button = null

# Waiting room controls
var _waiting_box: VBoxContainer = null
var _invite_display_edit: LineEdit = null
var _copy_invite_btn: Button = null
var _room_code_label: Label = null
var _rules_summary_label: Label = null
var _host_slot_label: Label = null
var _guest_slot_label: Label = null
var _preset_option: OptionButton = null
var _preset_info_label: Label = null
var _lock_preset_btn: Button = null
var _leave_room_btn: Button = null

var _active_turn_choices: Array[int] = [5, 10, 12, 15, 20]
var _active_tb_choices: Array[String] = [
	"ranked",
	"draw",
	"golden_goal",
	"tactical_penalties",
	"auto_penalties",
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

	var backdrop: ColorRect = ColorRect.new()
	backdrop.name = "LobbyBackdrop"
	backdrop.color = Color(FuticBrandScript.NIGHT_TURF, 0.88)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.name = "LobbyCard"
	card.custom_minimum_size = Vector2(650.0, 0.0)
	var card_style: StyleBoxFlat = FuticBrandScript.make_panel_style(Color(FuticBrandScript.NIGHT_TURF, 0.97), FuticBrandScript.BRONZE, 2, 3, 22, 16)
	card.add_theme_stylebox_override("panel", card_style)
	center.add_child(card)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	card.add_child(root_vbox)

	# Header
	var header_row: HBoxContainer = HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(header_row)

	var logo: FuticLogoControlScript = FuticLogoControlScript.new(
		FuticLogoControlScript.Mode.SYMBOL,
		FuticBrandScript.CHALK,
		FuticBrandScript.GOLD
	)
	logo.custom_minimum_size = Vector2(40.0, 28.0)
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_row.add_child(logo)

	var title_lbl: Label = Label.new()
	title_lbl.text = "FUTIC — SALAS PRIVADAS"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 19)
	title_lbl.modulate = FuticBrandScript.CHALK
	header_row.add_child(title_lbl)

	var back_btn: Button = Button.new()
	back_btn.name = "LobbyBackButton"
	back_btn.text = "← Voltar"
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.pressed.connect(func() -> void: close_requested.emit())
	header_row.add_child(back_btn)

	# Profile Bar
	var profile_row: HBoxContainer = HBoxContainer.new()
	profile_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(profile_row)

	var nick_lbl: Label = Label.new()
	nick_lbl.text = "Apelido:"
	nick_lbl.modulate = Color(0.80, 0.88, 0.96, 1.0)
	profile_row.add_child(nick_lbl)

	_nickname_edit = LineEdit.new()
	_nickname_edit.name = "NicknameEdit"
	_nickname_edit.placeholder_text = "Seu apelido"
	_nickname_edit.max_length = 24
	_nickname_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nickname_edit.text_changed.connect(func(new_t: String) -> void:
		nickname_changed.emit(new_t)
	)
	profile_row.add_child(_nickname_edit)

	var cust_btn: Button = Button.new()
	cust_btn.name = "LobbyCustomizeButton"
	cust_btn.text = "Customizar Times (310 pts)"
	cust_btn.focus_mode = Control.FOCUS_NONE
	cust_btn.pressed.connect(func() -> void: open_customizer_requested.emit())
	profile_row.add_child(cust_btn)

	root_vbox.add_child(HSeparator.new())

	# Mode Branching Hub (Unified Multiplayer entry -> 1v1 or Team Co-op)
	_build_mode_hub(root_vbox)

	# Entry Box (Create / Join)
	_entry_box = VBoxContainer.new()
	_entry_box.name = "LobbyEntryBox"
	_entry_box.add_theme_constant_override("separation", 10)
	root_vbox.add_child(_entry_box)

	var back_hub_row: HBoxContainer = HBoxContainer.new()
	_entry_box.add_child(back_hub_row)
	var back_hub_btn: Button = Button.new()
	back_hub_btn.name = "BackToModeHubButton"
	back_hub_btn.text = "← Trocar Modo (1v1 / Equipes)"
	back_hub_btn.focus_mode = Control.FOCUS_NONE
	back_hub_btn.pressed.connect(func() -> void: show_mode_hub())
	back_hub_row.add_child(back_hub_btn)

	var tabs_row: HBoxContainer = HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 8)
	_entry_box.add_child(tabs_row)

	_tab_create_btn = Button.new()
	_tab_create_btn.name = "TabCreateRoomButton"
	_tab_create_btn.text = "Criar Sala"
	_tab_create_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_create_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_tab_create_btn.focus_mode = Control.FOCUS_NONE
	_tab_create_btn.pressed.connect(func() -> void: select_entry_tab("create"))
	tabs_row.add_child(_tab_create_btn)

	_tab_join_btn = Button.new()
	_tab_join_btn.name = "TabJoinRoomButton"
	_tab_join_btn.text = "Entrar em Sala"
	_tab_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_join_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_tab_join_btn.focus_mode = Control.FOCUS_NONE
	_tab_join_btn.pressed.connect(func() -> void: select_entry_tab("join"))
	tabs_row.add_child(_tab_join_btn)

	_build_create_panel()
	_build_join_panel()
	_build_waiting_room(root_vbox)

	# Status / Error Label
	_status_label = Label.new()
	_status_label.name = "LobbyStatusLabel"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.modulate = Color(0.84, 0.90, 0.98, 1.0)
	_status_label.text = ""
	root_vbox.add_child(_status_label)
	root_vbox.add_child(FuticBrandScript.create_scarf_bar(3.0))

	if OS.has_feature("web"):
		select_entry_tab("join")
	else:
		select_entry_tab("create")
	show_mode_hub()


func _build_mode_hub(parent: VBoxContainer) -> void:
	_mode_hub_box = VBoxContainer.new()
	_mode_hub_box.name = "MultiplayerModeHub"
	_mode_hub_box.add_theme_constant_override("separation", 12)
	parent.add_child(_mode_hub_box)

	var hub_sub: Label = Label.new()
	hub_sub.text = "Escolha o modo Multiplayer Online:"
	hub_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hub_sub.modulate = FuticBrandScript.GOLD
	hub_sub.add_theme_font_size_override("font_size", 15)
	_mode_hub_box.add_child(hub_sub)

	_branch_1v1_btn = Button.new()
	_branch_1v1_btn.name = "Branch1v1Button"
	_branch_1v1_btn.text = "⚔️ 1v1 — Sala Privada\nDuelo tático 1x1 • Criar sala ou entrar com convite"
	_branch_1v1_btn.custom_minimum_size = Vector2(0.0, 74.0)
	_branch_1v1_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_primary_cta(_branch_1v1_btn, 15, 10)
	_branch_1v1_btn.pressed.connect(func() -> void: show_entry_view())
	_mode_hub_box.add_child(_branch_1v1_btn)

	_branch_coop_btn = Button.new()
	_branch_coop_btn.name = "BranchTeamCoopButton"
	_branch_coop_btn.text = "👥 Equipes Co-op (2v2 / 3v3 / 6v6)\nDivida os 6 atletas do time entre amigos"
	_branch_coop_btn.custom_minimum_size = Vector2(0.0, 74.0)
	_branch_coop_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_field_button(_branch_coop_btn, 15, 10)
	_branch_coop_btn.pressed.connect(func() -> void: team_coop_mode_requested.emit())
	_mode_hub_box.add_child(_branch_coop_btn)


func _build_create_panel() -> void:
	_create_panel = VBoxContainer.new()
	_create_panel.name = "CreateRoomPanel"
	_create_panel.add_theme_constant_override("separation", 8)
	_entry_box.add_child(_create_panel)

	var web_notice: Label = Label.new()
	web_notice.visible = OS.has_feature("web")
	web_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	web_notice.modulate = Color(0.96, 0.80, 0.34, 1.0)
	web_notice.text = "No navegador Web, conecte-se a um Servidor Dedicado WSS externo ou entre com o convite enviado por um amigo no Desktop."
	_create_panel.add_child(web_notice)

	var net_lbl: Label = Label.new()
	net_lbl.text = "Modo de Rede:"
	net_lbl.modulate = Color(0.85, 0.92, 1.0, 1.0)
	_create_panel.add_child(net_lbl)

	_net_mode_option = OptionButton.new()
	_net_mode_option.name = "NetworkModeOption"
	_net_mode_option.focus_mode = Control.FOCUS_NONE
	_net_mode_option.add_item("Internet sem Port Forwarding (Túnel WSS automático)", 0)
	_net_mode_option.add_item("LAN / Localhost (Rede Local ou 2 janelas no PC)", 1)
	_net_mode_option.add_item("Servidor Dedicado Externo (wss://...)", 2)
	_net_mode_option.add_item("VPN Direta (Radmin VPN / Tailscale / Hamachi)", 3)
	_net_mode_option.select(2 if OS.has_feature("web") else 0)
	_net_mode_option.item_selected.connect(func(_idx: int) -> void: _refresh_network_mode_ui())
	_create_panel.add_child(_net_mode_option)

	_external_url_row = HBoxContainer.new()
	_external_url_row.add_theme_constant_override("separation", 6)
	_create_panel.add_child(_external_url_row)
	var ext_lbl: Label = Label.new()
	ext_lbl.text = "URL:"
	_external_url_row.add_child(ext_lbl)
	_external_url_edit = LineEdit.new()
	_external_url_edit.name = "ExternalServerUrlEdit"
	_external_url_edit.placeholder_text = "wss://seu-servidor.exemplo.com"
	_external_url_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_external_url_row.add_child(_external_url_edit)

	_cf_status_row = HBoxContainer.new()
	_cf_status_row.add_theme_constant_override("separation", 8)
	_create_panel.add_child(_cf_status_row)
	_cf_status_label = Label.new()
	_cf_status_label.name = "CloudflaredStatusLabel"
	_cf_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cf_status_label.text = "cloudflared: verificando..."
	_cf_status_row.add_child(_cf_status_label)
	_cf_download_btn = Button.new()
	_cf_download_btn.name = "DownloadCloudflaredButton"
	_cf_download_btn.text = "Baixar cloudflared (1 clique)"
	_cf_download_btn.focus_mode = Control.FOCUS_NONE
	_cf_download_btn.visible = false
	_cf_download_btn.pressed.connect(func() -> void: download_cloudflared_requested.emit())
	_cf_status_row.add_child(_cf_download_btn)

	_cf_progress_bar = ProgressBar.new()
	_cf_progress_bar.name = "CloudflaredDownloadProgress"
	_cf_progress_bar.visible = false
	_cf_progress_bar.custom_minimum_size = Vector2(0.0, 12.0)
	_create_panel.add_child(_cf_progress_bar)

	# Room rules grid
	var rules_grid: GridContainer = GridContainer.new()
	rules_grid.columns = 2
	rules_grid.add_theme_constant_override("h_separation", 12)
	rules_grid.add_theme_constant_override("v_separation", 6)
	_create_panel.add_child(rules_grid)

	var t_lbl: Label = Label.new()
	t_lbl.text = "Turnos por Tempo:"
	rules_grid.add_child(t_lbl)
	_turns_option = OptionButton.new()
	_turns_option.name = "TurnsPerHalfOption"
	_turns_option.focus_mode = Control.FOCUS_NONE
	for tc: int in _active_turn_choices:
		_turns_option.add_item("%d turnos por tempo (%d totais)" % [tc, tc * 2], tc)
	_turns_option.select(3) # 15
	rules_grid.add_child(_turns_option)

	var c_lbl: Label = Label.new()
	c_lbl.text = "Relógio:"
	rules_grid.add_child(c_lbl)
	_clock_option = OptionButton.new()
	_clock_option.name = "ClockPresetOption"
	_clock_option.focus_mode = Control.FOCUS_NONE
	_clock_option.add_item("Sem Relógio (Livre)", 0)
	_clock_option.add_item("Ranqueado (50s + 120s banco)", 1)
	_clock_option.add_item("Relaxado (90s + 120s banco)", 2)
	_clock_option.add_item("Rápido (30s + 60s banco)", 3)
	_clock_option.select(1)
	rules_grid.add_child(_clock_option)

	var tb_lbl: Label = Label.new()
	tb_lbl.text = "Desempate:"
	rules_grid.add_child(tb_lbl)
	_tiebreaker_option = OptionButton.new()
	_tiebreaker_option.name = "TiebreakerOption"
	_tiebreaker_option.focus_mode = Control.FOCUS_NONE
	_tiebreaker_option.add_item("Gol de Ouro (3t) → Pênaltis Táticos", 0)
	_tiebreaker_option.add_item("Empate (Sem Prorrogação)", 1)
	_tiebreaker_option.add_item("Apenas Gol de Ouro (3t)", 2)
	_tiebreaker_option.add_item("Pênaltis Táticos Direto", 3)
	_tiebreaker_option.add_item("Pênaltis Automáticos", 4)
	_tiebreaker_option.select(0)
	rules_grid.add_child(_tiebreaker_option)

	_create_btn = Button.new()
	_create_btn.name = "CreateRoomButton"
	_create_btn.text = "Criar Sala Privada"
	_create_btn.custom_minimum_size = Vector2(0.0, 40.0)
	_create_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_primary_cta(_create_btn, 16, 6)
	_create_btn.pressed.connect(_on_create_pressed)
	_create_panel.add_child(_create_btn)

	_refresh_network_mode_ui()


func _build_join_panel() -> void:
	_join_panel = VBoxContainer.new()
	_join_panel.name = "JoinRoomPanel"
	_join_panel.add_theme_constant_override("separation", 8)
	_entry_box.add_child(_join_panel)

	var inv_lbl: Label = Label.new()
	inv_lbl.text = "Cole o Convite (TTS1:...) ou URL do servidor (ws:// / wss://):"
	inv_lbl.modulate = Color(0.85, 0.92, 1.0, 1.0)
	_join_panel.add_child(inv_lbl)

	var inv_row: HBoxContainer = HBoxContainer.new()
	inv_row.add_theme_constant_override("separation", 6)
	_join_panel.add_child(inv_row)

	_invite_input_edit = LineEdit.new()
	_invite_input_edit.name = "InviteInputEdit"
	_invite_input_edit.placeholder_text = "TTS1:... ou wss://...trycloudflare.com#ABC123"
	_invite_input_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_invite_input_edit.text_changed.connect(_on_invite_input_changed)
	inv_row.add_child(_invite_input_edit)

	var paste_btn: Button = Button.new()
	paste_btn.name = "PasteInviteButton"
	paste_btn.text = "Colar"
	paste_btn.focus_mode = Control.FOCUS_NONE
	paste_btn.pressed.connect(func() -> void:
		var clip: String = DisplayServer.clipboard_get()
		if not clip.is_empty():
			_invite_input_edit.text = clip.strip_edges()
			_on_invite_input_changed(_invite_input_edit.text)
	)
	inv_row.add_child(paste_btn)

	var code_row: HBoxContainer = HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 6)
	_join_panel.add_child(code_row)
	var c_lbl: Label = Label.new()
	c_lbl.text = "Código da Sala (auto-preenchido pelo convite):"
	code_row.add_child(c_lbl)
	_code_override_edit = LineEdit.new()
	_code_override_edit.name = "RoomCodeEdit"
	_code_override_edit.placeholder_text = "ABC123"
	_code_override_edit.max_length = 6
	_code_override_edit.custom_minimum_size = Vector2(110.0, 0.0)
	code_row.add_child(_code_override_edit)

	_join_btn = Button.new()
	_join_btn.name = "JoinRoomButton"
	_join_btn.text = "Entrar na Sala"
	_join_btn.custom_minimum_size = Vector2(0.0, 40.0)
	_join_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_primary_cta(_join_btn, 16, 6)
	_join_btn.pressed.connect(_on_join_pressed)
	_join_panel.add_child(_join_btn)


func _build_waiting_room(parent: VBoxContainer) -> void:
	_waiting_box = VBoxContainer.new()
	_waiting_box.name = "WaitingRoomBox"
	_waiting_box.visible = false
	_waiting_box.add_theme_constant_override("separation", 9)
	parent.add_child(_waiting_box)

	var inv_row: HBoxContainer = HBoxContainer.new()
	inv_row.add_theme_constant_override("separation", 6)
	_waiting_box.add_child(inv_row)

	var inv_lbl: Label = Label.new()
	inv_lbl.text = "Convite:"
	inv_row.add_child(inv_lbl)

	_invite_display_edit = LineEdit.new()
	_invite_display_edit.name = "InviteDisplayEdit"
	_invite_display_edit.editable = false
	_invite_display_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inv_row.add_child(_invite_display_edit)

	_copy_invite_btn = Button.new()
	_copy_invite_btn.name = "CopyInviteButton"
	_copy_invite_btn.text = "Copiar Convite"
	_copy_invite_btn.focus_mode = Control.FOCUS_NONE
	_copy_invite_btn.pressed.connect(func() -> void:
		if _invite_display_edit != null and not _invite_display_edit.text.is_empty():
			DisplayServer.clipboard_set(_invite_display_edit.text)
			set_status("Convite copiado! Envie para o seu amigo.", false)
	)
	inv_row.add_child(_copy_invite_btn)

	_room_code_label = Label.new()
	_room_code_label.name = "WaitingRoomCodeLabel"
	_room_code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_code_label.modulate = FuticBrandScript.GOLD
	_room_code_label.text = "SALA: ------"
	_waiting_box.add_child(_room_code_label)

	_rules_summary_label = Label.new()
	_rules_summary_label.name = "WaitingRulesSummaryLabel"
	_rules_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rules_summary_label.modulate = FuticBrandScript.PARCHMENT
	_waiting_box.add_child(_rules_summary_label)

	var slots_panel: PanelContainer = PanelContainer.new()
	var s_style: StyleBoxFlat = FuticBrandScript.make_panel_style(Color(FuticBrandScript.NIGHT_TURF_CARD, 0.96), FuticBrandScript.BRONZE, 1, 3, 10, 10)
	slots_panel.add_theme_stylebox_override("panel", s_style)
	_waiting_box.add_child(slots_panel)

	var slots_row: HBoxContainer = HBoxContainer.new()
	slots_row.add_theme_constant_override("separation", 12)
	slots_panel.add_child(slots_row)

	_host_slot_label = Label.new()
	_host_slot_label.name = "HostSlotLabel"
	_host_slot_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host_slot_label.modulate = Color(0.42, 0.78, 1.0, 1.0)
	_host_slot_label.text = "ESQUERDA (Azul)\nHost — Escolhendo..."
	slots_row.add_child(_host_slot_label)

	_guest_slot_label = Label.new()
	_guest_slot_label.name = "GuestSlotLabel"
	_guest_slot_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guest_slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_guest_slot_label.modulate = Color(1.0, 0.48, 0.42, 1.0)
	_guest_slot_label.text = "DIREITA (Vermelho)\nAguardando convidado..."
	slots_row.add_child(_guest_slot_label)

	var p_hdr: Label = Label.new()
	p_hdr.text = "Escolha seu time (secreto até o kickoff):"
	_waiting_box.add_child(p_hdr)

	_preset_option = OptionButton.new()
	_preset_option.name = "LobbyPresetOption"
	_preset_option.focus_mode = Control.FOCUS_NONE
	_preset_option.item_selected.connect(func(_idx: int) -> void: _refresh_selected_preset_info())
	_waiting_box.add_child(_preset_option)

	_preset_info_label = Label.new()
	_preset_info_label.name = "LobbyPresetInfoLabel"
	_preset_info_label.modulate = Color(0.82, 0.90, 0.96, 1.0)
	_waiting_box.add_child(_preset_info_label)

	var act_row: HBoxContainer = HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 10)
	_waiting_box.add_child(act_row)

	_lock_preset_btn = Button.new()
	_lock_preset_btn.name = "LockPresetButton"
	_lock_preset_btn.text = "Travar Time & Ficar Pronto"
	_lock_preset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lock_preset_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_lock_preset_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_primary_cta(_lock_preset_btn, 16, 6)
	_lock_preset_btn.pressed.connect(_on_lock_preset_pressed)
	act_row.add_child(_lock_preset_btn)

	_leave_room_btn = Button.new()
	_leave_room_btn.name = "LeaveRoomButton"
	_leave_room_btn.text = "Sair da Sala"
	_leave_room_btn.custom_minimum_size = Vector2(128.0, 38.0)
	_leave_room_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_alert_button(_leave_room_btn, 12, 6)
	_leave_room_btn.pressed.connect(func() -> void: leave_room_requested.emit())
	act_row.add_child(_leave_room_btn)


# ------------------------------------------------------------------------------
# Public API
# ------------------------------------------------------------------------------
func open_lobby(nickname: String, presets: Array[TeamPresetScript]) -> void:
	build_ui()
	if _nickname_edit != null:
		_nickname_edit.text = nickname
	set_available_presets(presets)
	visible = true


func set_available_presets(presets: Array[TeamPresetScript]) -> void:
	build_ui()
	_presets_cache.clear()
	_preset_option.clear()
	for i: int in range(presets.size()):
		var p: TeamPresetScript = presets[i]
		if p == null:
			continue
		_presets_cache.append(p)
		var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(p, false)
		var tag: String = "OK" if val.is_valid else "INVÁLIDO"
		_preset_option.add_item("%s — %s (%d/310 pts • %s)" % [
			p.preset_name,
			p.club_name,
			val.total_cost,
			tag,
		], i)
	if _preset_option.item_count > 0:
		_preset_option.select(0)
	_refresh_selected_preset_info()


func select_entry_tab(tab_name: String) -> void:
	build_ui()
	var is_join: bool = (tab_name == "join")
	_create_panel.visible = not is_join
	_join_panel.visible = is_join
	_tab_create_btn.modulate = FuticBrandScript.PARCHMENT if is_join else FuticBrandScript.GOLD
	_tab_join_btn.modulate = FuticBrandScript.GOLD if is_join else FuticBrandScript.PARCHMENT


func show_mode_hub() -> void:
	build_ui()
	_in_waiting_room = false
	if _mode_hub_box != null:
		_mode_hub_box.visible = true
	_entry_box.visible = false
	_waiting_box.visible = false
	_create_btn.disabled = false
	_join_btn.disabled = false
	set_status("", false)


func show_entry_view() -> void:
	build_ui()
	_in_waiting_room = false
	if _mode_hub_box != null:
		_mode_hub_box.visible = false
	_entry_box.visible = true
	_waiting_box.visible = false
	_create_btn.disabled = false
	_join_btn.disabled = false


func show_waiting_room(is_host: bool, room_code: String, invite_text: String) -> void:
	build_ui()
	_in_waiting_room = true
	_is_host = is_host
	if _mode_hub_box != null:
		_mode_hub_box.visible = false
	_entry_box.visible = false
	_waiting_box.visible = true
	_room_code_label.text = "CÓDIGO DA SALA: %s" % room_code.to_upper()
	_invite_display_edit.text = invite_text
	_lock_preset_btn.disabled = false
	_lock_preset_btn.text = "Travar Time & Ficar Pronto"


func update_waiting_room_state(payload: Dictionary, self_locked: bool) -> void:
	build_ui()
	var code: String = str(payload.get("code", "")).to_upper()
	var host_name: String = str(payload.get("host_name", "Host"))
	var guest_name: String = str(payload.get("guest_name", ""))
	var host_joined: bool = bool(payload.get("host_joined", true))
	var guest_joined: bool = bool(payload.get("guest_joined", false))
	var host_locked: bool = bool(payload.get("host_locked", false))
	var guest_locked: bool = bool(payload.get("guest_locked", false))
	var cfg: Dictionary = payload.get("config", {}) as Dictionary

	if not code.is_empty():
		_room_code_label.text = "CÓDIGO DA SALA: %s" % code

	var h_status: String = "PRONTO ✓" if host_locked else ("Escolhendo time..." if host_joined else "Offline")
	_host_slot_label.text = "ESQUERDA (Azul →)\n%s\n%s" % [host_name, h_status]

	if not guest_joined and guest_name.is_empty():
		_guest_slot_label.text = "DIREITA (← Vermelho)\nAguardando convidado..."
	else:
		var g_status: String = "PRONTO ✓" if guest_locked else ("Escolhendo time..." if guest_joined else "Offline")
		_guest_slot_label.text = "DIREITA (← Vermelho)\n%s\n%s" % [guest_name if not guest_name.is_empty() else "Visitante", g_status]

	var tph: int = int(cfg.get("turns_per_half", 15))
	var clk_on: bool = bool(cfg.get("clocks_enabled", true))
	var clk_txt: String = "Sem Relógio" if not clk_on else "%ds + %ds banco" % [int(cfg.get("turn_time_seconds", 50)), int(cfg.get("bank_time_seconds", 120))]
	var tb_txt: String = _tiebreaker_label(str(cfg.get("tiebreaker_mode", "ranked")))
	_rules_summary_label.text = "%d turnos/tempo  •  %s  •  %s" % [tph, clk_txt, tb_txt]

	_lock_preset_btn.disabled = self_locked
	_lock_preset_btn.text = "Time Travado — Aguardando..." if self_locked else "Travar Time & Ficar Pronto"


func set_invite_text(invite_text: String) -> void:
	build_ui()
	if _invite_display_edit != null:
		_invite_display_edit.text = invite_text


func prefill_invite(raw_invite: String) -> void:
	build_ui()
	show_entry_view()
	select_entry_tab("join")
	if _invite_input_edit != null:
		_invite_input_edit.text = raw_invite.strip_edges()
		_on_invite_input_changed(_invite_input_edit.text)


func set_cloudflared_status(found: bool, source_desc: String = "") -> void:
	build_ui()
	if OS.has_feature("web"):
		_cf_status_label.text = "Túnel cloudflared: apenas Desktop"
		_cf_download_btn.visible = false
		return
	if found:
		_cf_status_label.text = "Túnel WSS: Pronto ✓ (%s)" % source_desc
		_cf_status_label.modulate = Color(0.55, 1.0, 0.65, 1.0)
		_cf_download_btn.visible = false
	else:
		_cf_status_label.text = "Túnel WSS: Ausente (baixe cloudflared ou use modo LAN)"
		_cf_status_label.modulate = Color(1.0, 0.80, 0.38, 1.0)
		_cf_download_btn.visible = true


func set_cloudflared_download_progress(received: int, total: int, active: bool) -> void:
	build_ui()
	_cf_progress_bar.visible = active
	_cf_download_btn.disabled = active
	if active and total > 0:
		_cf_progress_bar.max_value = float(total)
		_cf_progress_bar.value = float(received)
	elif active:
		_cf_progress_bar.max_value = 100.0
		_cf_progress_bar.value = 50.0


func set_status(text: String, is_error: bool = false) -> void:
	build_ui()
	if _status_label == null:
		return
	_status_label.text = text
	_status_label.modulate = Color(1.0, 0.45, 0.42, 1.0) if is_error else Color(0.84, 0.92, 1.0, 1.0)


func set_busy(busy: bool) -> void:
	build_ui()
	if _create_btn != null:
		_create_btn.disabled = busy
	if _join_btn != null:
		_join_btn.disabled = busy


func get_selected_rules() -> Dictionary:
	build_ui()
	var t_idx: int = clampi(_turns_option.selected, 0, _active_turn_choices.size() - 1)
	var tph: int = _active_turn_choices[t_idx]
	var clk_sel: int = _clock_option.selected
	var clocks_enabled: bool = (clk_sel != 0)
	var turn_sec: float = 50.0
	var bank_sec: float = 120.0
	if clk_sel == 2:
		turn_sec = 90.0
		bank_sec = 120.0
	elif clk_sel == 3:
		turn_sec = 30.0
		bank_sec = 60.0
	var tb_idx: int = clampi(_tiebreaker_option.selected, 0, _active_tb_choices.size() - 1)
	return {
		"turns_per_half": tph,
		"clocks_enabled": clocks_enabled,
		"afk_enabled": clocks_enabled,
		"turn_time_seconds": turn_sec,
		"bank_time_seconds": bank_sec,
		"tiebreaker_mode": _active_tb_choices[tb_idx],
		"golden_goal_turns": 3,
	}


func _refresh_network_mode_ui() -> void:
	var mode_id: int = _net_mode_option.get_selected_id()
	_cf_status_row.visible = (mode_id == 0 and not OS.has_feature("web"))
	if mode_id != 0:
		_cf_progress_bar.visible = false
	_external_url_row.visible = (mode_id == 2)


func _on_create_pressed() -> void:
	var mode_id: int = _net_mode_option.get_selected_id()
	if mode_id == 0 and OS.has_feature("web"):
		set_status("No navegador Web, use 'Servidor Dedicado Externo' ou entre via convite.", true)
		return
	var opts: Dictionary = {
		"mode": mode_id, # 0=tunnel, 1=lan, 2=external
		"external_url": _external_url_edit.text.strip_edges(),
		"rules": get_selected_rules(),
	}
	host_room_requested.emit(opts)


func _on_invite_input_changed(new_text: String) -> void:
	var dec: Dictionary = PlayerProfileLocalScript.decode_invite(new_text)
	if bool(dec.get("ok", false)):
		var parsed_code: String = str(dec.get("room_code", ""))
		if not parsed_code.is_empty():
			_code_override_edit.text = parsed_code


func _on_join_pressed() -> void:
	var raw: String = _invite_input_edit.text.strip_edges()
	var dec: Dictionary = PlayerProfileLocalScript.decode_invite(raw)
	if not bool(dec.get("ok", false)):
		set_status(str(dec.get("error", "Convite inválido.")), true)
		return
	var ws_url: String = str(dec.get("ws_url", ""))
	var code: String = _code_override_edit.text.strip_edges().to_upper()
	if code.is_empty():
		code = str(dec.get("room_code", "")).to_upper()
	if ws_url.is_empty():
		set_status("Cole o convite completo (TTS1:...) ou inclua a URL ws(s):// do servidor.", true)
		return
	if code.is_empty():
		set_status("Informe o código de 6 caracteres da sala.", true)
		return
	join_room_requested.emit(ws_url, code)


func _on_lock_preset_pressed() -> void:
	var idx: int = _preset_option.selected
	if idx < 0 or idx >= _presets_cache.size():
		set_status("Selecione um preset válido.", true)
		return
	var p: TeamPresetScript = _presets_cache[idx]
	var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(p, false)
	if not val.is_valid:
		var reason: String = val.errors[0] if not val.errors.is_empty() else "Preset inválido (310 pts)."
		set_status(reason, true)
		return
	lock_preset_requested.emit(p)


func _refresh_selected_preset_info() -> void:
	if _preset_info_label == null:
		return
	var idx: int = _preset_option.selected
	if idx < 0 or idx >= _presets_cache.size():
		_preset_info_label.text = ""
		return
	var p: TeamPresetScript = _presets_cache[idx]
	var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(p, false)
	if val.is_valid:
		_preset_info_label.text = "Clube: %s  •  Custo: %d / 310 pts  •  Pronto para partida online ✓" % [p.club_name, val.total_cost]
		_preset_info_label.modulate = Color(0.55, 1.0, 0.65, 1.0)
	else:
		var err_txt: String = val.errors[0] if not val.errors.is_empty() else "Preset inválido"
		_preset_info_label.text = "Inválido (%d/310 pts): %s" % [val.total_cost, err_txt]
		_preset_info_label.modulate = Color(1.0, 0.48, 0.42, 1.0)


static func _tiebreaker_label(tb: String) -> String:
	match tb:
		"draw":
			return "Empate"
		"golden_goal":
			return "Gol de Ouro"
		"tactical_penalties":
			return "Pênaltis Táticos"
		"auto_penalties":
			return "Pênaltis Automáticos"
		_:
			return "Gol de Ouro → Pênaltis"
