class_name MatchHUD
extends CanvasLayer

## Polished match HUD overlay for Desktop & Web (Compatibility renderer):
## scoreboard, 25s + 60s reserve clocks, smooth phase transitions, 45s technical pause /
## reconnect / AFK feedback, 20 Hz packet statistics, and end-of-match screen
## (GDD v1.7 Sections 1, 2, 7.3, 8.4).

signal mute_toggled(muted: bool)
signal rematch_requested()
signal watch_highlight_requested()
signal close_end_screen_requested()

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const TurnRecorderScript: GDScript = preload("res://core_sim/turn_recorder.gd")
const PacketCodecScript: GDScript = preload("res://core_sim/packet_codec.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const TacticalAudioScript: GDScript = preload("res://client/tactical_audio.gd")
const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")
const FuticLogoControlScript: GDScript = preload("res://client/visuals/futic_logo_control.gd")

const PHASE_FADE_IN_SEC: float = 0.18
const PHASE_FADE_OUT_SEC: float = 0.30

var _built: bool = false
var _audio: TacticalAudioScript = null

var _left_club_name: String = "Atlético Azul"
var _right_club_name: String = "Rubro F.C."
var _left_color: Color = Color(0.16, 0.45, 0.92, 1.0)
var _right_color: Color = Color(0.88, 0.24, 0.22, 1.0)
var _player_team_map: Dictionary = {}

# Scoreboard & Clock UI
var _scoreboard_panel: PanelContainer = null
var _left_swatch: ColorRect = null
var _right_swatch: ColorRect = null
var _score_label: Label = null
var _phase_meta_label: Label = null
var _clock_label: Label = null
var _clock_bar: ProgressBar = null
var _mute_btn: Button = null

# Smooth Phase Transition Banner
var _phase_panel: PanelContainer = null
var _phase_style: StyleBoxFlat = null
var _phase_title_label: Label = null
var _phase_sub_label: Label = null
var _phase_active: bool = false
var _phase_elapsed: float = 0.0
var _phase_hold_sec: float = 1.6
var _phase_alpha: float = 0.0

# Connection / 45s Tech Pause / Reconnect / AFK Banner
var _conn_panel: PanelContainer = null
var _conn_style: StyleBoxFlat = null
var _conn_title_label: Label = null
var _conn_detail_label: Label = null
var _conn_bar: ProgressBar = null
var _pause_active: bool = false
var _pause_remaining: float = 0.0
var _pause_max: float = 45.0
var _disconnected_active: bool = false
var _reconnect_remaining: float = 0.0
var _afk_warning_count: int = 0
var _conn_toast_timer: float = 0.0

# End-of-Match & Statistics Overlay
var _end_overlay: PanelContainer = null
var _end_headline_label: Label = null
var _end_score_label: Label = null
var _end_reason_label: Label = null
var _end_stats_label: Label = null
var _btn_rematch: Button = null
var _end_summary: Dictionary = {}

var _stats: Dictionary = {}


func _ready() -> void:
	layer = 5
	build_hud()
	reset_stats()


func _process(delta: float) -> void:
	step_animations(delta)


func bind_audio(audio: TacticalAudioScript) -> void:
	if _audio != null:
		if _audio.mute_changed.is_connected(_on_audio_mute_or_settings_changed):
			_audio.mute_changed.disconnect(_on_audio_mute_or_settings_changed)
		if _audio.settings_changed.is_connected(_on_audio_mute_or_settings_changed):
			_audio.settings_changed.disconnect(_on_audio_mute_or_settings_changed)
	_audio = audio
	if _audio != null:
		if not _audio.mute_changed.is_connected(_on_audio_mute_or_settings_changed):
			_audio.mute_changed.connect(_on_audio_mute_or_settings_changed)
		if not _audio.settings_changed.is_connected(_on_audio_mute_or_settings_changed):
			_audio.settings_changed.connect(_on_audio_mute_or_settings_changed)
	_sync_mute_button()


func _on_audio_mute_or_settings_changed(_arg: Variant = null) -> void:
	_sync_mute_button()


func build_hud() -> void:
	if _built:
		return
	_built = true
	reset_stats()

	# 1. Top-Right Scoreboard & 25s + 60s Reserve Clock Panel
	_scoreboard_panel = PanelContainer.new()
	_scoreboard_panel.name = "ScoreboardPanel"
	_scoreboard_panel.anchor_left = 1.0
	_scoreboard_panel.anchor_right = 1.0
	_scoreboard_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_scoreboard_panel.offset_left = -460.0
	_scoreboard_panel.offset_right = -14.0
	_scoreboard_panel.offset_top = 10.0
	_scoreboard_panel.offset_bottom = 98.0
	_scoreboard_panel.custom_minimum_size = Vector2(446.0, 0.0)
	_scoreboard_panel.theme = FuticBrandScript.get_theme()
	var sb_style: StyleBoxFlat = _make_panel_style(Color(FuticBrandScript.NIGHT_TURF, 0.94), FuticBrandScript.GOLD, 3)
	_scoreboard_panel.add_theme_stylebox_override("panel", sb_style)
	add_child(_scoreboard_panel)

	var sb_vbox: VBoxContainer = VBoxContainer.new()
	sb_vbox.add_theme_constant_override("separation", 4)
	_scoreboard_panel.add_child(sb_vbox)

	var score_row: HBoxContainer = HBoxContainer.new()
	score_row.add_theme_constant_override("separation", 6)
	sb_vbox.add_child(score_row)

	_left_swatch = ColorRect.new()
	_left_swatch.custom_minimum_size = Vector2(12.0, 20.0)
	_left_swatch.color = _left_color
	score_row.add_child(_left_swatch)

	_score_label = Label.new()
	_score_label.name = "ScoreboardLabel"
	_score_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_label.clip_text = true
	_score_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_score_label.add_theme_font_size_override("font_size", 14)
	_score_label.text = "%s  0 x 0  %s" % [_abbreviate_club_name(_left_club_name), _abbreviate_club_name(_right_club_name)]
	score_row.add_child(_score_label)

	_right_swatch = ColorRect.new()
	_right_swatch.custom_minimum_size = Vector2(12.0, 20.0)
	_right_swatch.color = _right_color
	score_row.add_child(_right_swatch)

	_mute_btn = Button.new()
	_mute_btn.name = "MuteSfxButton"
	_mute_btn.text = "SFX: ON"
	_mute_btn.custom_minimum_size = Vector2(74.0, 24.0)
	_mute_btn.add_theme_font_size_override("font_size", 12)
	_mute_btn.focus_mode = Control.FOCUS_NONE
	_mute_btn.pressed.connect(_on_mute_button_pressed)
	score_row.add_child(_mute_btn)

	var meta_row: HBoxContainer = HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 8)
	sb_vbox.add_child(meta_row)

	_phase_meta_label = Label.new()
	_phase_meta_label.name = "PhaseMetaLabel"
	_phase_meta_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_phase_meta_label.clip_text = true
	_phase_meta_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_phase_meta_label.add_theme_font_size_override("font_size", 12)
	_phase_meta_label.text = "1º Tempo • Turno 1/15"
	meta_row.add_child(_phase_meta_label)

	_clock_label = Label.new()
	_clock_label.name = "ClockLabel"
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock_label.add_theme_font_size_override("font_size", 12)
	_clock_label.text = "Rel: 50s | Bco: 120s"
	meta_row.add_child(_clock_label)

	_clock_bar = ProgressBar.new()
	_clock_bar.name = "ClockProgressBar"
	_clock_bar.min_value = 0.0
	_clock_bar.max_value = 50.0
	_clock_bar.value = 50.0
	_clock_bar.show_percentage = false
	_clock_bar.custom_minimum_size = Vector2(0.0, 8.0)
	sb_vbox.add_child(_clock_bar)
	sb_vbox.add_child(FuticBrandScript.create_scarf_bar(2.0))

	# 2. Smooth Phase Transition Banner (Top-Center)
	_phase_panel = PanelContainer.new()
	_phase_panel.name = "PhaseTransitionPanel"
	_phase_panel.anchor_left = 0.5
	_phase_panel.anchor_right = 0.5
	_phase_panel.offset_left = -220.0
	_phase_panel.offset_right = 220.0
	_phase_panel.offset_top = 112.0
	_phase_panel.offset_bottom = 174.0
	_phase_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_panel.visible = false
	_phase_panel.theme = FuticBrandScript.get_theme()
	_phase_style = _make_panel_style(Color(FuticBrandScript.NIGHT_TURF, 0.95), FuticBrandScript.GOLD, 3)
	_phase_panel.add_theme_stylebox_override("panel", _phase_style)
	add_child(_phase_panel)

	var p_vbox: VBoxContainer = VBoxContainer.new()
	p_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_phase_panel.add_child(p_vbox)

	_phase_title_label = Label.new()
	_phase_title_label.name = "PhaseTitleLabel"
	_phase_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_vbox.add_child(_phase_title_label)

	_phase_sub_label = Label.new()
	_phase_sub_label.name = "PhaseSubtitleLabel"
	_phase_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_phase_sub_label.modulate = Color(0.84, 0.90, 0.98, 1.0)
	p_vbox.add_child(_phase_sub_label)

	# 3. Connection / 45s Technical Pause / Reconnect / AFK Banner
	_conn_panel = PanelContainer.new()
	_conn_panel.name = "ConnectionStatusPanel"
	_conn_panel.anchor_left = 1.0
	_conn_panel.anchor_right = 1.0
	_conn_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_conn_panel.offset_left = -460.0
	_conn_panel.offset_right = -14.0
	_conn_panel.offset_top = 112.0
	_conn_panel.offset_bottom = 198.0
	_conn_panel.visible = false
	_conn_panel.theme = FuticBrandScript.get_theme()
	_conn_style = _make_panel_style(Color(FuticBrandScript.NIGHT_TURF, 0.95), FuticBrandScript.GOLD, 3)
	_conn_panel.add_theme_stylebox_override("panel", _conn_style)
	add_child(_conn_panel)

	var c_vbox: VBoxContainer = VBoxContainer.new()
	c_vbox.add_theme_constant_override("separation", 4)
	_conn_panel.add_child(c_vbox)

	_conn_title_label = Label.new()
	_conn_title_label.name = "ConnectionTitleLabel"
	_conn_title_label.text = "PAUSA TÉCNICA"
	c_vbox.add_child(_conn_title_label)

	_conn_detail_label = Label.new()
	_conn_detail_label.name = "ConnectionDetailLabel"
	_conn_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c_vbox.add_child(_conn_detail_label)

	_conn_bar = ProgressBar.new()
	_conn_bar.name = "ConnectionProgressBar"
	_conn_bar.min_value = 0.0
	_conn_bar.max_value = 45.0
	_conn_bar.value = 45.0
	_conn_bar.show_percentage = false
	_conn_bar.custom_minimum_size = Vector2(0.0, 8.0)
	c_vbox.add_child(_conn_bar)

	# 4. End-of-Match & Statistics Modal Overlay
	_end_overlay = PanelContainer.new()
	_end_overlay.name = "EndMatchOverlay"
	_end_overlay.anchor_left = 0.5
	_end_overlay.anchor_right = 0.5
	_end_overlay.anchor_top = 0.5
	_end_overlay.anchor_bottom = 0.5
	_end_overlay.offset_left = -310.0
	_end_overlay.offset_right = 310.0
	_end_overlay.offset_top = -230.0
	_end_overlay.offset_bottom = 230.0
	_end_overlay.visible = false
	_end_overlay.theme = FuticBrandScript.get_theme()
	var end_style: StyleBoxFlat = _make_panel_style(Color(FuticBrandScript.NIGHT_TURF, 0.97), FuticBrandScript.GOLD, 3)
	_end_overlay.add_theme_stylebox_override("panel", end_style)
	add_child(_end_overlay)

	var e_vbox: VBoxContainer = VBoxContainer.new()
	e_vbox.add_theme_constant_override("separation", 10)
	_end_overlay.add_child(e_vbox)

	var end_logo: FuticLogoControlScript = FuticLogoControlScript.new(
		FuticLogoControlScript.Mode.SYMBOL,
		FuticBrandScript.CHALK,
		FuticBrandScript.GOLD
	)
	end_logo.custom_minimum_size = Vector2(62.0, 44.0)
	end_logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	e_vbox.add_child(end_logo)

	_end_headline_label = Label.new()
	_end_headline_label.name = "EndHeadlineLabel"
	_end_headline_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	e_vbox.add_child(_end_headline_label)

	_end_score_label = Label.new()
	_end_score_label.name = "EndScoreLabel"
	_end_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	e_vbox.add_child(_end_score_label)

	_end_reason_label = Label.new()
	_end_reason_label.name = "EndReasonLabel"
	_end_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_reason_label.modulate = Color(0.80, 0.86, 0.94, 1.0)
	e_vbox.add_child(_end_reason_label)

	_end_stats_label = Label.new()
	_end_stats_label.name = "EndStatsLabel"
	_end_stats_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_end_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	e_vbox.add_child(_end_stats_label)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	e_vbox.add_child(btn_row)

	_btn_rematch = Button.new()
	_btn_rematch.name = "RematchButton"
	_btn_rematch.text = "Revanche"
	_btn_rematch.focus_mode = Control.FOCUS_NONE
	FuticBrandScript.apply_primary_cta(_btn_rematch, 16, 6)
	_btn_rematch.pressed.connect(func() -> void: rematch_requested.emit())
	btn_row.add_child(_btn_rematch)

	var btn_replay: Button = Button.new()
	btn_replay.name = "EndWatchReplayButton"
	btn_replay.text = "Melhor Replay"
	btn_replay.focus_mode = Control.FOCUS_NONE
	btn_replay.pressed.connect(func() -> void: watch_highlight_requested.emit())
	btn_row.add_child(btn_replay)

	var btn_close: Button = Button.new()
	btn_close.name = "EndCloseButton"
	btn_close.text = "Fechar"
	btn_close.focus_mode = Control.FOCUS_NONE
	btn_close.pressed.connect(func() -> void:
		hide_match_finished()
		close_end_screen_requested.emit()
	)
	btn_row.add_child(btn_close)
	e_vbox.add_child(FuticBrandScript.create_scarf_bar(3.0))


# ------------------------------------------------------------------------------
# Scoreboard, Clocks & Phase Transition Feedback
# ------------------------------------------------------------------------------
func set_club_info(
	left_preset: TeamPresetScript,
	right_preset: TeamPresetScript
) -> void:
	build_hud()
	if left_preset != null:
		_left_club_name = left_preset.club_name if not left_preset.club_name.is_empty() else "Time Esq."
		_left_color = left_preset.primary_color
	if right_preset != null:
		_right_club_name = right_preset.club_name if not right_preset.club_name.is_empty() else "Time Dir."
		_right_color = right_preset.primary_color
	if _left_swatch != null:
		_left_swatch.color = _left_color
	if _right_swatch != null:
		_right_swatch.color = _right_color
	_refresh_scoreboard_labels(0, 0, 1, 1, 15, SimConstantsScript.MatchPhase.FIRST_HALF)


func sync_match_state(state: MatchStateScript) -> void:
	build_hud()
	if state == null:
		return
	for p: PlayerStateScript in state.players:
		if p != null:
			_player_team_map[p.player_id] = p.team_id
	_refresh_scoreboard_labels(
		state.score_left,
		state.score_right,
		state.half,
		state.turn_number,
		state.turns_per_half,
		state.phase
	)


func update_clocks(
	turn_remaining: float,
	bank_remaining: float,
	is_planning: bool = true,
	turn_max: float = 50.0,
	bank_max: float = 120.0
) -> void:
	build_hud()
	var t_clamped: float = maxf(0.0, turn_remaining)
	var b_clamped: float = maxf(0.0, bank_remaining)
	var using_bank: bool = (t_clamped <= 0.0 and b_clamped > 0.0)
	if _clock_label != null:
		if using_bank:
			_clock_label.text = "Banco: %ds (Turno 0s)" % int(ceil(b_clamped))
		else:
			_clock_label.text = "Rel: %ds | Bco: %ds" % [int(ceil(t_clamped)), int(ceil(b_clamped))]
		var active_rem: float = b_clamped if using_bank else t_clamped
		if not is_planning:
			_clock_label.modulate = Color(0.75, 0.82, 0.90, 1.0)
		elif active_rem <= 5.0:
			_clock_label.modulate = Color(1.0, 0.34, 0.30, 1.0)
		elif active_rem <= 10.0:
			_clock_label.modulate = Color(1.0, 0.78, 0.24, 1.0)
		else:
			_clock_label.modulate = Color(0.94, 0.96, 1.0, 1.0)

	if _clock_bar != null:
		if using_bank:
			_clock_bar.max_value = maxf(1.0, bank_max)
			_clock_bar.value = clampf(b_clamped, 0.0, _clock_bar.max_value)
		else:
			_clock_bar.max_value = maxf(1.0, turn_max)
			_clock_bar.value = clampf(t_clamped, 0.0, _clock_bar.max_value)

	if _audio != null:
		_audio.update_turn_clock(t_clamped, b_clamped, is_planning)


func set_clocks_disabled_display() -> void:
	build_hud()
	if _clock_label != null:
		_clock_label.text = "Rel: Livre"
		_clock_label.modulate = Color(0.82, 0.92, 0.98, 1.0)
	if _clock_bar != null:
		_clock_bar.max_value = 1.0
		_clock_bar.value = 1.0


func set_rematch_status(text: String, disabled: bool = false) -> void:
	build_hud()
	if _btn_rematch != null:
		_btn_rematch.text = text
		_btn_rematch.disabled = disabled


func show_phase_transition(
	title: String,
	subtitle: String = "",
	accent: Color = Color(0.24, 0.62, 1.0, 1.0),
	hold_sec: float = 1.6
) -> void:
	build_hud()
	_phase_active = true
	_phase_elapsed = 0.0
	_phase_hold_sec = maxf(0.2, hold_sec)
	_phase_alpha = 0.05
	if _phase_title_label != null:
		_phase_title_label.text = title
	if _phase_sub_label != null:
		_phase_sub_label.text = subtitle
		_phase_sub_label.visible = not subtitle.is_empty()
	if _phase_style != null:
		_phase_style.border_color = accent
	if _phase_panel != null:
		_phase_panel.visible = true
		_phase_panel.modulate.a = _phase_alpha


func get_phase_banner_state() -> Dictionary:
	return {
		"visible": _phase_panel != null and _phase_panel.visible,
		"active": _phase_active,
		"alpha": _phase_alpha,
		"title": _phase_title_label.text if _phase_title_label != null else "",
		"subtitle": _phase_sub_label.text if _phase_sub_label != null else "",
	}


func step_animations(delta: float) -> void:
	var dt: float = maxf(0.0, delta)

	if _phase_active and _phase_panel != null:
		_phase_elapsed += dt
		var total_dur: float = PHASE_FADE_IN_SEC + _phase_hold_sec + PHASE_FADE_OUT_SEC
		if _phase_elapsed >= total_dur:
			_phase_active = false
			_phase_alpha = 0.0
			_phase_panel.visible = false
		elif _phase_elapsed < PHASE_FADE_IN_SEC:
			_phase_alpha = clampf(_phase_elapsed / PHASE_FADE_IN_SEC, 0.0, 1.0)
			_phase_panel.modulate.a = _phase_alpha
		elif _phase_elapsed < PHASE_FADE_IN_SEC + _phase_hold_sec:
			_phase_alpha = 1.0
			_phase_panel.modulate.a = 1.0
		else:
			var out_u: float = (_phase_elapsed - PHASE_FADE_IN_SEC - _phase_hold_sec) / PHASE_FADE_OUT_SEC
			_phase_alpha = clampf(1.0 - out_u, 0.0, 1.0)
			_phase_panel.modulate.a = _phase_alpha

	if _pause_active:
		_pause_remaining = maxf(0.0, _pause_remaining - dt)
		_refresh_connection_panel()
	elif _disconnected_active:
		_reconnect_remaining = maxf(0.0, _reconnect_remaining - dt)
		_refresh_connection_panel()
	elif _conn_toast_timer > 0.0:
		_conn_toast_timer = maxf(0.0, _conn_toast_timer - dt)
		if _conn_toast_timer <= 0.0 and _conn_panel != null:
			_conn_panel.visible = false


# ------------------------------------------------------------------------------
# Server Message Handling (45s Tech Pause, Reconnect, AFK Warnings, Match End)
# ------------------------------------------------------------------------------
func handle_server_message(msg: Dictionary) -> void:
	build_hud()
	var msg_type: String = str(msg.get("type", ""))
	var payload: Dictionary = msg.get("payload", {}) as Dictionary

	match msg_type:
		ServerProtocolScript.MSG_MATCH_STARTED:
			reset_stats()
			hide_match_finished()
			show_phase_transition("INÍCIO DA PARTIDA", "Kickoff — Planejamento Simultâneo", FuticBrandScript.FIELD)
			if _audio != null:
				_audio.on_match_whistle("kickoff")
		ServerProtocolScript.MSG_TURN_RESOLVED:
			var b64: String = str(payload.get("packet_b64", ""))
			if not b64.is_empty():
				record_turn_packet_b64(b64)
			else:
				var pkt_dict: Variant = payload.get("packet", {})
				if pkt_dict is Dictionary and not (pkt_dict as Dictionary).is_empty():
					record_turn_packet_dict(pkt_dict as Dictionary)
			var turn_num: int = int(payload.get("turn_number", 1))
			show_phase_transition("RESOLUÇÃO", "Turno %d em execução" % turn_num, FuticBrandScript.GOLD, 1.2)
		ServerProtocolScript.MSG_TECH_PAUSE_STARTED:
			var paused_team: int = int(payload.get("team_id", 0))
			_pause_remaining = float(payload.get("tech_pause_remaining", payload.get("duration_seconds", 45.0)))
			_pause_max = maxf(1.0, _pause_remaining)
			_pause_active = true
			_conn_toast_timer = 0.0
			_refresh_connection_panel(paused_team)
			if _audio != null:
				_audio.on_tech_pause_started(paused_team, _pause_remaining)
		ServerProtocolScript.MSG_PLAYER_DISCONNECTED:
			_disconnected_active = true
			_reconnect_remaining = float(payload.get("reconnect_window_seconds", 60.0))
			_conn_toast_timer = 0.0
			_refresh_connection_panel(int(payload.get("team_id", 0)))
		ServerProtocolScript.MSG_TECH_PAUSE_ENDED, ServerProtocolScript.MSG_PLAYER_RECONNECTED:
			_pause_active = false
			_disconnected_active = false
			_show_connection_restored_toast("Conexão restaurada! Retomando partida.")
		ServerProtocolScript.MSG_RECONNECT_SNAPSHOT:
			_pause_active = false
			_disconnected_active = false
			reset_stats()
			var hist: Array = payload.get("turn_history", []) as Array
			for item: Variant in hist:
				if item is Dictionary:
					var hd: Dictionary = item as Dictionary
					var hb64: String = str(hd.get("packet_b64", ""))
					if not hb64.is_empty():
						record_turn_packet_b64(hb64)
					elif hd.get("packet", {}) is Dictionary:
						record_turn_packet_dict(hd["packet"] as Dictionary)
			_show_connection_restored_toast("Reconectado — Estado e histórico sincronizados.")
		ServerProtocolScript.MSG_AFK_WARNING:
			_afk_warning_count = int(payload.get("consecutive_timeouts", _afk_warning_count + 1))
			_show_afk_warning_toast(_afk_warning_count, int(payload.get("wo_threshold", payload.get("max_before_wo", 3))))
		ServerProtocolScript.MSG_PENALTY_STARTED:
			show_phase_transition("PÊNALTIS TÁTICOS", "Escolha o canto da cobrança/defesa (10s)", Color(0.98, 0.76, 0.18), 2.0)
			if _audio != null:
				_audio.on_match_whistle("penalties")
		ServerProtocolScript.MSG_MATCH_FINISHED:
			_pause_active = false
			_disconnected_active = false
			if _conn_panel != null:
				_conn_panel.visible = false
			show_match_finished(payload)
			if _audio != null:
				_audio.on_match_whistle("full_time")


func get_connection_status() -> Dictionary:
	return {
		"panel_visible": _conn_panel != null and _conn_panel.visible,
		"pause_active": _pause_active,
		"pause_remaining": _pause_remaining,
		"disconnected_active": _disconnected_active,
		"reconnect_remaining": _reconnect_remaining,
		"afk_warning_count": _afk_warning_count,
		"title_text": _conn_title_label.text if _conn_title_label != null else "",
		"detail_text": _conn_detail_label.text if _conn_detail_label != null else "",
	}


# ------------------------------------------------------------------------------
# Match Statistics & End-of-Match Screen
# ------------------------------------------------------------------------------
func reset_stats() -> void:
	_stats = {
		"turns_recorded": 0,
		"left": _empty_team_stats(),
		"right": _empty_team_stats(),
	}


func _empty_team_stats() -> Dictionary:
	return {
		"goals": 0,
		"shots": 0,
		"shots_on_target": 0,
		"passes_attempted": 0,
		"passes_completed": 0,
		"pass_accuracy_pct": 0,
		"gk_saves": 0,
		"interceptions": 0,
		"slide_tackles_won": 0,
		"duels_won": 0,
		"skills_used": 0,
		"possession_samples": 0,
		"possession_pct": 50,
	}


func record_turn_packet_b64(packet_b64: String) -> void:
	if packet_b64.is_empty():
		return
	var raw: PackedByteArray = Marshalls.base64_to_raw(packet_b64)
	var rec: TurnRecorderScript = PacketCodecScript.decode_turn_packet(raw)
	record_turn_recorder(rec)


func record_turn_packet_dict(packet_dict: Dictionary) -> void:
	var rec: TurnRecorderScript = PacketCodecScript.from_dict(packet_dict)
	record_turn_recorder(rec)


func record_turn_recorder(rec: TurnRecorderScript) -> void:
	if rec == null:
		return
	if _stats.is_empty():
		reset_stats()

	_stats["turns_recorded"] = int(_stats["turns_recorded"]) + 1
	var left_st: Dictionary = _stats["left"] as Dictionary
	var right_st: Dictionary = _stats["right"] as Dictionary

	for s: TurnRecorderScript.SampleFrame in rec.samples:
		if s.ball_owner_id >= 0:
			var side_key: String = _team_key_for_player(s.ball_owner_id)
			var team_d: Dictionary = _stats[side_key] as Dictionary
			team_d["possession_samples"] = int(team_d["possession_samples"]) + 1

	var evs: Array[TurnRecorderScript.RecordedEvent] = rec.events
	for idx: int in range(evs.size()):
		var ev: TurnRecorderScript.RecordedEvent = evs[idx]
		var actor_side: String = _team_key_for_player(ev.actor_id)
		var target_side: String = _team_key_for_player(ev.target_id)
		var actor_d: Dictionary = _stats[actor_side] as Dictionary

		match ev.event_type:
			"ball_launched":
				if ev.actor_id >= 0:
					if ev.target_id >= 0:
						actor_d["passes_attempted"] = int(actor_d["passes_attempted"]) + 1
					elif _is_launch_a_shot(evs, idx, rec.stoppage_reason):
						actor_d["shots"] = int(actor_d["shots"]) + 1
						if not _has_shot_off_target_for_launch(evs, idx, ev.actor_id):
							actor_d["shots_on_target"] = int(actor_d["shots_on_target"]) + 1
					else:
						actor_d["passes_attempted"] = int(actor_d["passes_attempted"]) + 1
			"pass_received":
				if ev.target_id >= 0:
					var passer_d: Dictionary = _stats[target_side] as Dictionary
					passer_d["passes_completed"] = int(passer_d["passes_completed"]) + 1
			"gk_clean_catch", "gk_rebound", "gk_high_pass_intercept":
				if ev.actor_id >= 0:
					actor_d["gk_saves"] = int(actor_d["gk_saves"]) + 1
			"pass_intercepted", "cavadinha_intercepted":
				if ev.actor_id >= 0:
					actor_d["interceptions"] = int(actor_d["interceptions"]) + 1
			"slide_tackle_deflection", "windup_stolen_slide":
				if ev.actor_id >= 0:
					actor_d["slide_tackles_won"] = int(actor_d["slide_tackles_won"]) + 1
			"duel_won_defender", "duel_won_dribbler", "loose_contest_won":
				if ev.actor_id >= 0:
					actor_d["duels_won"] = int(actor_d["duels_won"]) + 1
			"skill_activated", "skill_triggered":
				if ev.actor_id >= 0:
					actor_d["skills_used"] = int(actor_d["skills_used"]) + 1

	left_st["goals"] = rec.score_left
	right_st["goals"] = rec.score_right
	_recompute_derived_percentages()


func get_match_stats() -> Dictionary:
	if _stats.is_empty():
		reset_stats()
	return _stats.duplicate(true)


func show_match_finished(summary: Dictionary) -> void:
	build_hud()
	_end_summary = summary.duplicate(true)
	var winner_team: int = int(summary.get("winner_team", -1))
	var s_left: int = int(summary.get("score_left", (_stats.get("left", {}) as Dictionary).get("goals", 0)))
	var s_right: int = int(summary.get("score_right", (_stats.get("right", {}) as Dictionary).get("goals", 0)))
	var reason: String = str(summary.get("reason", "regular_time"))

	var headline: String = "FIM DE JOGO — EMPATE"
	if winner_team == SimConstantsScript.TeamSide.LEFT:
		headline = "VITÓRIA — %s!" % _left_club_name
	elif winner_team == SimConstantsScript.TeamSide.RIGHT:
		headline = "VITÓRIA — %s!" % _right_club_name

	if _end_headline_label != null:
		_end_headline_label.text = headline
	if _end_score_label != null:
		_end_score_label.text = "%s  %d  x  %d  %s" % [_left_club_name, s_left, s_right, _right_club_name]
	if _end_reason_label != null:
		_end_reason_label.text = _format_finish_reason(reason)
	if _end_stats_label != null:
		_end_stats_label.text = _format_stats_table(s_left, s_right)
	if _btn_rematch != null:
		_btn_rematch.text = "Revanche"
		_btn_rematch.disabled = false
	if _end_overlay != null:
		_end_overlay.visible = true


func hide_match_finished() -> void:
	if _end_overlay != null:
		_end_overlay.visible = false


func is_end_screen_visible() -> bool:
	return _end_overlay != null and _end_overlay.visible


func get_end_screen_summary() -> Dictionary:
	return _end_summary.duplicate(true)


# ------------------------------------------------------------------------------
# Internal Helpers
# ------------------------------------------------------------------------------
func _on_mute_button_pressed() -> void:
	if _audio != null:
		var muted_now: bool = _audio.toggle_mute()
		_sync_mute_button()
		mute_toggled.emit(muted_now)


func _sync_mute_button() -> void:
	if _mute_btn == null:
		return
	var is_m: bool = _audio != null and _audio.is_muted()
	_mute_btn.text = "SFX: OFF" if is_m else "SFX: ON"


static func _abbreviate_club_name(name_str: String, max_chars: int = 14) -> String:
	var trimmed: String = name_str.strip_edges()
	if trimmed.length() <= max_chars:
		return trimmed
	return trimmed.substr(0, maxi(3, max_chars - 1)) + "…"


func _refresh_scoreboard_labels(
	score_left: int,
	score_right: int,
	half: int,
	turn_number: int,
	turns_per_half: int,
	phase: int
) -> void:
	if _score_label != null:
		_score_label.text = "%s  %d x %d  %s" % [
			_abbreviate_club_name(_left_club_name),
			score_left,
			score_right,
			_abbreviate_club_name(_right_club_name),
		]
	if _phase_meta_label != null:
		var half_txt: String = "%dº Tempo" % half if half <= 2 else "Prorrogação"
		if phase == SimConstantsScript.MatchPhase.PENALTY_SHOOTOUT:
			half_txt = "Pênaltis Táticos"
		elif phase == SimConstantsScript.MatchPhase.GOLDEN_GOAL:
			half_txt = "Gol de Ouro"
		elif phase == SimConstantsScript.MatchPhase.HALF_TIME:
			half_txt = "Intervalo"
		elif phase == SimConstantsScript.MatchPhase.FINISHED:
			half_txt = "Encerrada"
		_phase_meta_label.text = "%s • Turno %d/%d" % [half_txt, turn_number, turns_per_half]


func _refresh_connection_panel(team_id: int = 0) -> void:
	if _conn_panel == null:
		return
	var side_name: String = _left_club_name if team_id == SimConstantsScript.TeamSide.LEFT else _right_club_name
	_conn_panel.visible = true
	if _pause_active:
		if _conn_style != null:
			_conn_style.bg_color = Color(0.20, 0.14, 0.04, 0.94)
			_conn_style.border_color = Color(0.96, 0.72, 0.16, 1.0)
		_conn_title_label.text = "PAUSA TÉCNICA AUTOMÁTICA (45s)"
		_conn_detail_label.text = "%s desconectou — %ds restantes para reconexão." % [side_name, int(ceil(_pause_remaining))]
		_conn_bar.visible = true
		_conn_bar.max_value = _pause_max
		_conn_bar.value = _pause_remaining
	elif _disconnected_active:
		if _conn_style != null:
			_conn_style.bg_color = Color(0.22, 0.08, 0.08, 0.94)
			_conn_style.border_color = Color(0.96, 0.32, 0.28, 1.0)
		_conn_title_label.text = "AGUARDANDO RECONEXÃO"
		_conn_detail_label.text = "%s offline (pausa técnica esgotada) — %ds da janela de 60s." % [side_name, int(ceil(_reconnect_remaining))]
		_conn_bar.visible = true
		_conn_bar.max_value = 60.0
		_conn_bar.value = _reconnect_remaining


func _show_connection_restored_toast(detail_msg: String) -> void:
	if _conn_panel == null:
		return
	_conn_panel.visible = true
	_conn_toast_timer = 2.5
	if _conn_style != null:
		_conn_style.bg_color = Color(0.06, 0.18, 0.10, 0.94)
		_conn_style.border_color = Color(0.26, 0.85, 0.44, 1.0)
	_conn_title_label.text = "CONEXÃO RESTAURADA"
	_conn_detail_label.text = detail_msg
	_conn_bar.visible = false


func _show_afk_warning_toast(warnings: int, max_before_wo: int) -> void:
	if _conn_panel == null:
		return
	_conn_panel.visible = true
	_conn_toast_timer = 3.2
	if _conn_style != null:
		_conn_style.bg_color = Color(0.22, 0.13, 0.04, 0.94)
		_conn_style.border_color = Color(0.98, 0.56, 0.14, 1.0)
	_conn_title_label.text = "AVISO DE INATIVIDADE (%d/%d)" % [warnings, max_before_wo]
	_conn_detail_label.text = "%d timeouts consecutivos — %d resulta em W.O." % [warnings, max_before_wo]
	_conn_bar.visible = false


func _team_key_for_player(pid: int) -> String:
	if _player_team_map.has(pid):
		return "left" if int(_player_team_map[pid]) == SimConstantsScript.TeamSide.LEFT else "right"
	return "left" if pid < 6 else "right"


func _is_launch_a_shot(
	evs: Array[TurnRecorderScript.RecordedEvent],
	launch_idx: int,
	stoppage_reason: String
) -> bool:
	var launch_ev: TurnRecorderScript.RecordedEvent = evs[launch_idx]
	for j: int in range(launch_idx + 1, evs.size()):
		var nxt: TurnRecorderScript.RecordedEvent = evs[j]
		if nxt.event_type == "ball_launched":
			break
		if (
			nxt.event_type == "shot_off_target"
			or nxt.event_type == "gk_clean_catch"
			or nxt.event_type == "gk_rebound"
			or nxt.event_type == "gk_pierced"
			or nxt.event_type == "shot_blocked"
			or nxt.event_type == "cavadinha_intercepted"
		):
			return true
		if nxt.event_type == "pass_deviated" and nxt.actor_id == launch_ev.actor_id:
			return false
		if nxt.event_type == "pass_received" or nxt.event_type == "pass_intercepted" or nxt.event_type == "gk_high_pass_intercept":
			if nxt.target_id == launch_ev.actor_id:
				return false
		if nxt.event_type == "border_hit" and stoppage_reason == "goal":
			return true
	return false


func _has_shot_off_target_for_launch(
	evs: Array[TurnRecorderScript.RecordedEvent],
	launch_idx: int,
	shooter_id: int
) -> bool:
	for j: int in range(launch_idx + 1, evs.size()):
		var nxt: TurnRecorderScript.RecordedEvent = evs[j]
		if nxt.event_type == "ball_launched":
			break
		if nxt.event_type == "shot_off_target" and nxt.actor_id == shooter_id:
			return true
	return false


func _recompute_derived_percentages() -> void:
	var l_st: Dictionary = _stats["left"] as Dictionary
	var r_st: Dictionary = _stats["right"] as Dictionary

	var l_pa: int = int(l_st["passes_attempted"])
	var r_pa: int = int(r_st["passes_attempted"])
	l_st["pass_accuracy_pct"] = int(round(100.0 * float(l_st["passes_completed"]) / float(l_pa))) if l_pa > 0 else 0
	r_st["pass_accuracy_pct"] = int(round(100.0 * float(r_st["passes_completed"]) / float(r_pa))) if r_pa > 0 else 0

	var l_pos: int = int(l_st["possession_samples"])
	var r_pos: int = int(r_st["possession_samples"])
	var tot_pos: int = l_pos + r_pos
	if tot_pos > 0:
		var l_pct: int = int(round(100.0 * float(l_pos) / float(tot_pos)))
		l_st["possession_pct"] = l_pct
		r_st["possession_pct"] = 100 - l_pct
	else:
		l_st["possession_pct"] = 50
		r_st["possession_pct"] = 50


func _format_finish_reason(reason: String) -> String:
	match reason:
		"golden_goal":
			return "Encerrada por Gol de Ouro"
		"tactical_penalties":
			return "Decidida nos Pênaltis Táticos"
		"auto_penalties":
			return "Decidida nos Pênaltis Automáticos"
		"forfeit":
			return "Encerrada por Desistência"
		"afk_wo", "walkover":
			return "Encerrada por W.O. / Inatividade"
		_:
			return "Tempo Regulamentar Concluído"


func _format_stats_table(s_left: int, s_right: int) -> String:
	var l_st: Dictionary = _stats.get("left", _empty_team_stats()) as Dictionary
	var r_st: Dictionary = _stats.get("right", _empty_team_stats()) as Dictionary
	var lines: Array[String] = [
		"ESTATÍSTICAS DA PARTIDA (%d turnos)" % int(_stats.get("turns_recorded", 0)),
		"--------------------------------------------",
		"%d   | Gols |   %d" % [s_left, s_right],
		"%d%% | Posse de Bola | %d%%" % [int(l_st["possession_pct"]), int(r_st["possession_pct"])],
		"%d (%d no alvo) | Finalizações | %d (%d no alvo)" % [
			int(l_st["shots"]), int(l_st["shots_on_target"]),
			int(r_st["shots"]), int(r_st["shots_on_target"]),
		],
		"%d/%d (%d%%) | Passes | %d/%d (%d%%)" % [
			int(l_st["passes_completed"]), int(l_st["passes_attempted"]), int(l_st["pass_accuracy_pct"]),
			int(r_st["passes_completed"]), int(r_st["passes_attempted"]), int(r_st["pass_accuracy_pct"]),
		],
		"%d   | Defesas do GK |   %d" % [int(l_st["gk_saves"]), int(r_st["gk_saves"])],
		"%d   | Interceptações |   %d" % [int(l_st["interceptions"]), int(r_st["interceptions"])],
		"%d   | Carrinhos Limpos |   %d" % [int(l_st["slide_tackles_won"]), int(r_st["slide_tackles_won"])],
		"%d   | Duelos Vencidos |   %d" % [int(l_st["duels_won"]), int(r_st["duels_won"])],
		"%d   | Skills Ativadas |   %d" % [int(l_st["skills_used"]), int(r_st["skills_used"])],
	]
	return "\n".join(lines)


static func _make_panel_style(
	bg_col: Color,
	border_col: Color,
	radius: int
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(10)
	return sb
