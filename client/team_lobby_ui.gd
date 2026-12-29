class_name TeamLobbyUI
extends Control

## Team Co-op PvP Lobby UI (strictly separate from 1v1 MultiplayerLobby).
## Displays Time Azul (LEFT) vs Time Vermelho (RIGHT), the 6 athlete slots (0..4 outfield + 5 GK)
## with current owner name & color, Swap controls, shared GK on 5 toggle, and
## Captain-only club preset selection (310 pts cap from SimConstants.SALARY_CAP_TOTAL).

signal close_requested()
signal open_customizer_requested()
signal create_team_room_requested(options: Dictionary)
signal join_team_room_requested(ws_url: String, room_code: String)
signal switch_side_requested(target_team_id: int)
signal swap_athletes_requested(athlete_a: int, athlete_b: int)
signal toggle_shared_gk_requested(enabled: bool)
signal lock_team_preset_requested(preset: TeamPresetScript)
signal leave_room_requested()
signal download_cloudflared_requested()
signal nickname_changed(new_nick: String)

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
const PlayerProfileLocalScript: GDScript = preload("res://client/player_profile_local.gd")
const TeamRosterAllocatorScript: GDScript = preload("res://server/team_roster_allocator.gd")
const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")

const SLOT_LABELS: Array[String] = [
	"Atacante 1 (Setor 0)",
	"Atacante 2 (Setor 1)",
	"Meia (Setor 2)",
	"Zagueiro 1 (Setor 3)",
	"Zagueiro 2 (Setor 4)",
	"Goleiro (GK 5)",
]

var _ui_built: bool = false
var _presets_cache: Array[TeamPresetScript] = []
var _self_peer_id: int = -1
var _self_team_id: int = SimConstantsScript.TeamSide.LEFT
var _swap_first_idx: int = -1

var _nickname_edit: LineEdit = null
var _status_label: Label = null

var _entry_box: VBoxContainer = null
var _tab_create_btn: Button = null
var _tab_join_btn: Button = null
var _create_panel: VBoxContainer = null
var _join_panel: VBoxContainer = null

var _net_mode_option: OptionButton = null
var _external_url_row: HBoxContainer = null
var _external_url_edit: LineEdit = null
var _cf_status_row: HBoxContainer = null
var _cf_status_label: Label = null
var _cf_download_btn: Button = null
var _turns_option: OptionButton = null
var _clock_option: OptionButton = null
var _tiebreaker_option: OptionButton = null
var _shared_gk_entry_chk: CheckBox = null
var _create_btn: Button = null

var _invite_input_edit: LineEdit = null
var _code_override_edit: LineEdit = null
var _join_btn: Button = null

var _waiting_box: VBoxContainer = null
var _invite_display_edit: LineEdit = null
var _room_code_label: Label = null
var _rules_summary_label: Label = null
var _left_peers_label: Label = null
var _right_peers_label: Label = null
var _left_slots_vbox: VBoxContainer = null
var _right_slots_vbox: VBoxContainer = null
var _left_slot_buttons: Array[Button] = []
var _right_slot_buttons: Array[Button] = []
var _switch_side_btn: Button = null
var _shared_gk_lobby_chk: CheckBox = null
var _preset_option: OptionButton = null
var _preset_info_label: Label = null
var _lock_preset_btn: Button = null
var _leave_btn: Button = null

var _active_turn_choices: Array[int] = [5, 10, 12, 15, 20]
var _active_tb_choices: Array[String] = ["ranked", "draw", "golden_goal", "tactical_penalties", "auto_penalties"]


func _ready() -> void:
	build_ui()


func build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = FuticBrandScript.get_theme()

	var backdrop: ColorRect = ColorRect.new()
	backdrop.color = Color(FuticBrandScript.NIGHT_TURF, 0.86)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.name = "TeamLobbyCard"
	card.custom_minimum_size = Vector2(900.0, 0.0)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(FuticBrandScript.NIGHT_TURF, 0.98)
	style.border_color = FuticBrandScript.GOLD
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	card.add_theme_stylebox_override("panel", style)
	center.add_child(card)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	card.add_child(root_vbox)

	# Header
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root_vbox.add_child(header)

	var title_lbl: Label = Label.new()
	title_lbl.text = "MULTIPLAYER EM EQUIPES (CO-OP PvP — 2v2 / 3v3 / 6v6)"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.modulate = FuticBrandScript.GOLD
	header.add_child(title_lbl)

	var back_btn: Button = Button.new()
	back_btn.name = "TeamLobbyBackButton"
	back_btn.text = "← Voltar"
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(back_btn)

	# Profile Row
	var prof_row: HBoxContainer = HBoxContainer.new()
	prof_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(prof_row)

	var nick_lbl: Label = Label.new()
	nick_lbl.text = "Apelido:"
	prof_row.add_child(nick_lbl)

	_nickname_edit = LineEdit.new()
	_nickname_edit.name = "TeamNicknameEdit"
	_nickname_edit.max_length = 24
	_nickname_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nickname_edit.text_changed.connect(func(t: String) -> void: nickname_changed.emit(t))
	prof_row.add_child(_nickname_edit)

	var cust_btn: Button = Button.new()
	cust_btn.text = "Customizar Times (%d pts)" % SimConstantsScript.SALARY_CAP_TOTAL
	cust_btn.focus_mode = Control.FOCUS_NONE
	cust_btn.pressed.connect(func() -> void: open_customizer_requested.emit())
	prof_row.add_child(cust_btn)

	root_vbox.add_child(HSeparator.new())

	_build_entry_box(root_vbox)
	_build_waiting_room(root_vbox)

	_status_label = Label.new()
	_status_label.name = "TeamLobbyStatusLabel"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.modulate = Color(0.84, 0.92, 1.0, 1.0)
	root_vbox.add_child(_status_label)

	select_entry_tab("join" if OS.has_feature("web") else "create")
	show_entry_view()


func _build_entry_box(parent: VBoxContainer) -> void:
	_entry_box = VBoxContainer.new()
	_entry_box.add_theme_constant_override("separation", 8)
	parent.add_child(_entry_box)

	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	_entry_box.add_child(tabs)

	_tab_create_btn = Button.new()
	_tab_create_btn.text = "Criar Sala de Equipes"
	_tab_create_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_create_btn.focus_mode = Control.FOCUS_NONE
	_tab_create_btn.pressed.connect(func() -> void: select_entry_tab("create"))
	tabs.add_child(_tab_create_btn)

	_tab_join_btn = Button.new()
	_tab_join_btn.text = "Entrar com Convite"
	_tab_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_join_btn.focus_mode = Control.FOCUS_NONE
	_tab_join_btn.pressed.connect(func() -> void: select_entry_tab("join"))
	tabs.add_child(_tab_join_btn)

	_create_panel = VBoxContainer.new()
	_create_panel.add_theme_constant_override("separation", 6)
	_entry_box.add_child(_create_panel)

	_net_mode_option = OptionButton.new()
	_net_mode_option.focus_mode = Control.FOCUS_NONE
	_net_mode_option.add_item("Internet (Túnel WSS automático)", 0)
	_net_mode_option.add_item("LAN / Localhost", 1)
	_net_mode_option.add_item("Servidor Dedicado Externo (wss://...)", 2)
	_net_mode_option.add_item("VPN Direta (Radmin VPN / Tailscale / Hamachi)", 3)
	_net_mode_option.select(2 if OS.has_feature("web") else 0)
	_net_mode_option.item_selected.connect(func(_i: int) -> void: _refresh_net_mode_ui())
	_create_panel.add_child(_net_mode_option)

	_external_url_row = HBoxContainer.new()
	_create_panel.add_child(_external_url_row)
	_external_url_edit = LineEdit.new()
	_external_url_edit.placeholder_text = "wss://seu-servidor.exemplo.com"
	_external_url_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_external_url_row.add_child(_external_url_edit)

	_cf_status_row = HBoxContainer.new()
	_create_panel.add_child(_cf_status_row)
	_cf_status_label = Label.new()
	_cf_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cf_status_row.add_child(_cf_status_label)
	_cf_download_btn = Button.new()
	_cf_download_btn.text = "Baixar cloudflared"
	_cf_download_btn.visible = false
	_cf_download_btn.focus_mode = Control.FOCUS_NONE
	_cf_download_btn.pressed.connect(func() -> void: download_cloudflared_requested.emit())
	_cf_status_row.add_child(_cf_download_btn)

	var r_grid: GridContainer = GridContainer.new()
	r_grid.columns = 2
	r_grid.add_theme_constant_override("h_separation", 12)
	r_grid.add_theme_constant_override("v_separation", 4)
	_create_panel.add_child(r_grid)

	r_grid.add_child(_make_label("Turnos/Tempo:"))
	_turns_option = OptionButton.new()
	_turns_option.focus_mode = Control.FOCUS_NONE
	for tc: int in _active_turn_choices:
		_turns_option.add_item("%d turnos" % tc, tc)
	_turns_option.select(3)
	r_grid.add_child(_turns_option)

	r_grid.add_child(_make_label("Relógio:"))
	_clock_option = OptionButton.new()
	_clock_option.focus_mode = Control.FOCUS_NONE
	_clock_option.add_item("Sem Relógio (Livre)", 0)
	_clock_option.add_item("Ranqueado (50s + 120s)", 1)
	_clock_option.add_item("Relaxado (90s + 120s)", 2)
	_clock_option.add_item("Rápido (30s + 60s)", 3)
	_clock_option.select(1)
	r_grid.add_child(_clock_option)

	r_grid.add_child(_make_label("Desempate:"))
	_tiebreaker_option = OptionButton.new()
	_tiebreaker_option.focus_mode = Control.FOCUS_NONE
	_tiebreaker_option.add_item("Gol de Ouro → Pênaltis", 0)
	_tiebreaker_option.add_item("Empate", 1)
	_tiebreaker_option.add_item("Gol de Ouro", 2)
	_tiebreaker_option.add_item("Pênaltis Táticos", 3)
	_tiebreaker_option.add_item("Pênaltis Automáticos", 4)
	_tiebreaker_option.select(0)
	r_grid.add_child(_tiebreaker_option)

	_shared_gk_entry_chk = CheckBox.new()
	_shared_gk_entry_chk.text = "Goleiro compartilhado em times com 5 jogadores (shared_gk_on_five)"
	_shared_gk_entry_chk.focus_mode = Control.FOCUS_NONE
	_create_panel.add_child(_shared_gk_entry_chk)

	_create_btn = Button.new()
	_create_btn.name = "CreateTeamRoomButton"
	_create_btn.text = "Criar Sala TEAM_COOP"
	_create_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_create_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_primary_cta(_create_btn, 14, 6)
	_create_btn.pressed.connect(_on_create_pressed)
	_create_panel.add_child(_create_btn)

	_join_panel = VBoxContainer.new()
	_join_panel.add_theme_constant_override("separation", 6)
	_entry_box.add_child(_join_panel)

	var inv_row: HBoxContainer = HBoxContainer.new()
	_join_panel.add_child(inv_row)
	_invite_input_edit = LineEdit.new()
	_invite_input_edit.placeholder_text = "Cole TTS1:... ou wss://...#CODIGO"
	_invite_input_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_invite_input_edit.text_changed.connect(_on_invite_changed)
	inv_row.add_child(_invite_input_edit)
	var paste_btn: Button = Button.new()
	paste_btn.text = "Colar"
	paste_btn.focus_mode = Control.FOCUS_NONE
	paste_btn.pressed.connect(func() -> void:
		var clip: String = DisplayServer.clipboard_get()
		if not clip.is_empty():
			_invite_input_edit.text = clip.strip_edges()
			_on_invite_changed(_invite_input_edit.text)
	)
	inv_row.add_child(paste_btn)

	_code_override_edit = LineEdit.new()
	_code_override_edit.placeholder_text = "Código da sala (6 chars)"
	_code_override_edit.max_length = 6
	_join_panel.add_child(_code_override_edit)

	_join_btn = Button.new()
	_join_btn.name = "JoinTeamRoomButton"
	_join_btn.text = "Entrar na Sala de Equipes"
	_join_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_join_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_field_button(_join_btn, 14, 6)
	_join_btn.pressed.connect(_on_join_pressed)
	_join_panel.add_child(_join_btn)

	_refresh_net_mode_ui()


func _build_waiting_room(parent: VBoxContainer) -> void:
	_waiting_box = VBoxContainer.new()
	_waiting_box.visible = false
	_waiting_box.add_theme_constant_override("separation", 8)
	parent.add_child(_waiting_box)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	_waiting_box.add_child(top_row)

	_invite_display_edit = LineEdit.new()
	_invite_display_edit.editable = false
	_invite_display_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_invite_display_edit)

	var copy_btn: Button = Button.new()
	copy_btn.text = "Copiar Convite"
	copy_btn.focus_mode = Control.FOCUS_NONE
	copy_btn.pressed.connect(func() -> void:
		if not _invite_display_edit.text.is_empty():
			DisplayServer.clipboard_set(_invite_display_edit.text)
			set_status("Convite de equipe copiado!", false)
	)
	top_row.add_child(copy_btn)

	_room_code_label = Label.new()
	_room_code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_code_label.modulate = FuticBrandScript.GOLD
	_waiting_box.add_child(_room_code_label)

	_rules_summary_label = Label.new()
	_rules_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_box.add_child(_rules_summary_label)

	var teams_row: HBoxContainer = HBoxContainer.new()
	teams_row.add_theme_constant_override("separation", 14)
	_waiting_box.add_child(teams_row)

	var left_col: VBoxContainer = _build_team_column("TIME AZUL (ESQUERDA →)", Color(0.35, 0.78, 1.0, 1.0), SimConstantsScript.TeamSide.LEFT)
	var right_col: VBoxContainer = _build_team_column("TIME VERMELHO (← DIREITA)", Color(1.0, 0.45, 0.40, 1.0), SimConstantsScript.TeamSide.RIGHT)
	teams_row.add_child(left_col)
	teams_row.add_child(right_col)

	var opts_row: HBoxContainer = HBoxContainer.new()
	opts_row.add_theme_constant_override("separation", 10)
	_waiting_box.add_child(opts_row)

	_switch_side_btn = Button.new()
	_switch_side_btn.text = "⇄ Trocar de Time"
	_switch_side_btn.focus_mode = Control.FOCUS_NONE
	_switch_side_btn.pressed.connect(func() -> void:
		switch_side_requested.emit(1 - _self_team_id)
	)
	opts_row.add_child(_switch_side_btn)

	_shared_gk_lobby_chk = CheckBox.new()
	_shared_gk_lobby_chk.text = "GK compartilhado em 5 jogadores"
	_shared_gk_lobby_chk.focus_mode = Control.FOCUS_NONE
	_shared_gk_lobby_chk.toggled.connect(func(on: bool) -> void:
		toggle_shared_gk_requested.emit(on)
	)
	opts_row.add_child(_shared_gk_lobby_chk)

	_preset_option = OptionButton.new()
	_preset_option.focus_mode = Control.FOCUS_NONE
	_preset_option.item_selected.connect(func(_idx: int) -> void: _refresh_preset_info())
	_waiting_box.add_child(_preset_option)

	_preset_info_label = Label.new()
	_waiting_box.add_child(_preset_info_label)

	var act_row: HBoxContainer = HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 8)
	_waiting_box.add_child(act_row)

	_lock_preset_btn = Button.new()
	_lock_preset_btn.name = "TeamLockPresetButton"
	_lock_preset_btn.text = "Travar Time (Capitão)"
	_lock_preset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lock_preset_btn.custom_minimum_size = Vector2(0.0, 36.0)
	_lock_preset_btn.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_primary_cta(_lock_preset_btn, 14, 6)
	_lock_preset_btn.pressed.connect(_on_lock_preset_pressed)
	act_row.add_child(_lock_preset_btn)

	_leave_btn = Button.new()
	_leave_btn.text = "Sair da Sala"
	_leave_btn.custom_minimum_size = Vector2(120.0, 36.0)
	_leave_btn.focus_mode = Control.FOCUS_NONE
	_leave_btn.pressed.connect(func() -> void: leave_room_requested.emit())
	act_row.add_child(_leave_btn)


func _build_team_column(title_text: String, accent: Color, team_id: int) -> VBoxContainer:
	var panel_v: VBoxContainer = VBoxContainer.new()
	panel_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_v.add_theme_constant_override("separation", 4)

	var hdr: Label = Label.new()
	hdr.text = title_text
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.modulate = accent
	panel_v.add_child(hdr)

	var peers_lbl: Label = Label.new()
	peers_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	peers_lbl.add_theme_font_size_override("font_size", 12)
	panel_v.add_child(peers_lbl)

	var slots_box: VBoxContainer = VBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 3)
	panel_v.add_child(slots_box)

	var btn_arr: Array[Button] = []
	for i: int in range(TeamRosterAllocatorScript.ATHLETES_PER_TEAM):
		var slot_idx: int = i
		var b: Button = Button.new()
		b.text = "%s: —" % SLOT_LABELS[i]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: _on_slot_swap_clicked(team_id, slot_idx))
		slots_box.add_child(b)
		btn_arr.append(b)

	if team_id == SimConstantsScript.TeamSide.LEFT:
		_left_peers_label = peers_lbl
		_left_slots_vbox = slots_box
		_left_slot_buttons = btn_arr
	else:
		_right_peers_label = peers_lbl
		_right_slots_vbox = slots_box
		_right_slot_buttons = btn_arr
	return panel_v


func open_lobby(nickname: String, presets: Array[TeamPresetScript]) -> void:
	build_ui()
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
		_preset_option.add_item("%s — %s (%d/%d pts)" % [
			p.preset_name,
			p.club_name,
			val.total_cost,
			SimConstantsScript.SALARY_CAP_TOTAL,
		], i)
	if _preset_option.item_count > 0:
		_preset_option.select(0)
	_refresh_preset_info()


func select_entry_tab(tab_name: String) -> void:
	build_ui()
	var is_join: bool = (tab_name == "join")
	_create_panel.visible = not is_join
	_join_panel.visible = is_join


func show_entry_view() -> void:
	build_ui()
	_swap_first_idx = -1
	_entry_box.visible = true
	_waiting_box.visible = false
	_create_btn.disabled = false
	_join_btn.disabled = false


func show_waiting_room(self_peer_id: int, room_code: String, invite_text: String) -> void:
	build_ui()
	_self_peer_id = self_peer_id
	_swap_first_idx = -1
	_entry_box.visible = false
	_waiting_box.visible = true
	_room_code_label.text = "SALA DE EQUIPES: %s" % room_code.to_upper()
	_invite_display_edit.text = invite_text


func update_lobby_state(payload: Dictionary, self_peer_id: int) -> void:
	build_ui()
	_self_peer_id = self_peer_id
	var code: String = str(payload.get("code", "")).to_upper()
	if not code.is_empty():
		_room_code_label.text = "SALA DE EQUIPES: %s" % code

	var cfg: Dictionary = payload.get("config", {}) as Dictionary
	var clk_txt: String = "Sem Relógio" if not bool(cfg.get("clocks_enabled", true)) else "%ds + %ds" % [int(cfg.get("turn_time_seconds", 25)), int(cfg.get("bank_time_seconds", 60))]
	_rules_summary_label.text = "%d turnos/tempo  •  %s  •  Clique em 2 atletas do seu time para trocar (Swap)" % [int(cfg.get("turns_per_half", 15)), clk_txt]

	var left_d: Dictionary = payload.get("left", {}) as Dictionary
	var right_d: Dictionary = payload.get("right", {}) as Dictionary
	var self_is_cap: bool = false
	var self_locked: bool = false
	var self_shared_gk: bool = false

	for team_d: Dictionary in [left_d, right_d]:
		var tid: int = int(team_d.get("team_id", 0))
		var peers: Array = team_d.get("peers", []) as Array
		var owner_map: Dictionary = team_d.get("athlete_owner", {}) as Dictionary
		var shared_active: bool = bool(team_d.get("shared_gk_active", false))
		var peer_names: Dictionary = {}
		var peer_txt_parts: Array[String] = []
		for pv: Variant in peers:
			var pd: Dictionary = pv as Dictionary
			var pid: int = int(pd.get("peer_id", -1))
			var dn: String = str(pd.get("display_name", "P%d" % pid))
			var cap: bool = bool(pd.get("is_captain", false))
			peer_names[pid] = dn
			peer_txt_parts.append("%s%s" % ["★ " if cap else "", dn])
			if pid == _self_peer_id:
				_self_team_id = tid
				self_is_cap = cap
				self_locked = bool(team_d.get("preset_locked", false))
				self_shared_gk = bool(team_d.get("shared_gk_on_five", false))

		var peers_lbl: Label = _left_peers_label if tid == SimConstantsScript.TeamSide.LEFT else _right_peers_label
		peers_lbl.text = "Jogadores (%d/6): %s" % [peers.size(), ", ".join(peer_txt_parts) if not peer_txt_parts.is_empty() else "Nenhum"]

		var btns: Array[Button] = _left_slot_buttons if tid == SimConstantsScript.TeamSide.LEFT else _right_slot_buttons
		for i: int in range(btns.size()):
			var ow_pid: int = int(owner_map.get(i, owner_map.get(str(i), -1)))
			var ow_name: String = str(peer_names.get(ow_pid, "—"))
			var gk_tag: String = " [COMPARTILHADO]" if (i == TeamRosterAllocatorScript.GK_INDEX and shared_active) else ""
			var sel_mark: String = " [TROCAR?]" if (tid == _self_team_id and _swap_first_idx == i) else ""
			btns[i].text = "%s: %s%s%s" % [SLOT_LABELS[i], ow_name, gk_tag, sel_mark]
			btns[i].disabled = (tid != _self_team_id)

	_shared_gk_lobby_chk.set_pressed_no_signal(self_shared_gk)
	_shared_gk_lobby_chk.disabled = not self_is_cap
	_lock_preset_btn.disabled = (not self_is_cap or self_locked)
	_lock_preset_btn.text = "Time Travado ✓" if self_locked else ("Travar Time (Capitão)" if self_is_cap else "Aguardando Capitão...")


func set_invite_text(invite_text: String) -> void:
	build_ui()
	_invite_display_edit.text = invite_text


func set_cloudflared_status(found: bool, source_desc: String = "") -> void:
	build_ui()
	if found:
		_cf_status_label.text = "Túnel WSS: Pronto ✓ (%s)" % source_desc
		_cf_download_btn.visible = false
	else:
		_cf_status_label.text = "Túnel WSS: Ausente (baixe cloudflared ou use modo LAN)"
		_cf_download_btn.visible = not OS.has_feature("web")


func set_status(text: String, is_error: bool = false) -> void:
	build_ui()
	_status_label.text = text
	_status_label.modulate = Color(1.0, 0.45, 0.42, 1.0) if is_error else Color(0.84, 0.92, 1.0, 1.0)


func set_busy(busy: bool) -> void:
	build_ui()
	_create_btn.disabled = busy
	_join_btn.disabled = busy


func _on_slot_swap_clicked(team_id: int, slot_idx: int) -> void:
	if team_id != _self_team_id:
		return
	if _swap_first_idx < 0:
		_swap_first_idx = slot_idx
		set_status("Selecione outro atleta do seu time para trocar com %s." % SLOT_LABELS[slot_idx], false)
	elif _swap_first_idx == slot_idx:
		_swap_first_idx = -1
		set_status("Troca cancelada.", false)
	else:
		var a: int = _swap_first_idx
		_swap_first_idx = -1
		swap_athletes_requested.emit(a, slot_idx)


func _on_create_pressed() -> void:
	var clk_sel: int = _clock_option.selected
	var turn_sec: float = 50.0
	var bank_sec: float = 120.0
	if clk_sel == 2:
		turn_sec = 90.0
		bank_sec = 120.0
	elif clk_sel == 3:
		turn_sec = 30.0
		bank_sec = 60.0
	var rules: Dictionary = {
		"turns_per_half": _active_turn_choices[clampi(_turns_option.selected, 0, _active_turn_choices.size() - 1)],
		"clocks_enabled": clk_sel != 0,
		"afk_enabled": clk_sel != 0,
		"turn_time_seconds": turn_sec,
		"bank_time_seconds": bank_sec,
		"tiebreaker_mode": _active_tb_choices[clampi(_tiebreaker_option.selected, 0, _active_tb_choices.size() - 1)],
	}
	create_team_room_requested.emit({
		"mode": _net_mode_option.get_selected_id(),
		"external_url": _external_url_edit.text.strip_edges(),
		"rules": rules,
		"shared_gk_on_five": _shared_gk_entry_chk.button_pressed,
	})


func _on_invite_changed(text: String) -> void:
	var dec: Dictionary = PlayerProfileLocalScript.decode_invite(text)
	if bool(dec.get("ok", false)) and not str(dec.get("room_code", "")).is_empty():
		_code_override_edit.text = str(dec["room_code"])


func _on_join_pressed() -> void:
	var dec: Dictionary = PlayerProfileLocalScript.decode_invite(_invite_input_edit.text)
	if not bool(dec.get("ok", false)):
		set_status(str(dec.get("error", "Convite inválido.")), true)
		return
	var code: String = _code_override_edit.text.strip_edges().to_upper()
	if code.is_empty():
		code = str(dec.get("room_code", "")).to_upper()
	var url: String = str(dec.get("ws_url", ""))
	if url.is_empty() or code.is_empty():
		set_status("Informe o convite completo (TTS1:...) ou URL + código.", true)
		return
	join_team_room_requested.emit(url, code)


func _on_lock_preset_pressed() -> void:
	var idx: int = _preset_option.selected
	if idx < 0 or idx >= _presets_cache.size():
		return
	var p: TeamPresetScript = _presets_cache[idx]
	var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(p, false)
	if not val.is_valid:
		set_status(val.errors[0] if not val.errors.is_empty() else "Preset inválido.", true)
		return
	lock_team_preset_requested.emit(p)


func _refresh_net_mode_ui() -> void:
	var m: int = _net_mode_option.get_selected_id()
	_cf_status_row.visible = (m == 0 and not OS.has_feature("web"))
	_external_url_row.visible = (m == 2)


func _refresh_preset_info() -> void:
	var idx: int = _preset_option.selected
	if idx < 0 or idx >= _presets_cache.size():
		_preset_info_label.text = ""
		return
	var p: TeamPresetScript = _presets_cache[idx]
	var val: PresetValidatorScript.ValidationResult = PresetValidatorScript.validate_preset(p, false)
	_preset_info_label.text = "Clube: %s • %d/%d pts • %s" % [
		p.club_name,
		val.total_cost,
		SimConstantsScript.SALARY_CAP_TOTAL,
		"Válido ✓" if val.is_valid else "Inválido",
	]


static func _make_label(txt: String) -> Label:
	var l: Label = Label.new()
	l.text = txt
	return l
