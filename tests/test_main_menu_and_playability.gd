extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")
const PhaseOrderScript: GDScript = preload("res://core_sim/phase_order.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const CoreSimScript: GDScript = preload("res://core_sim/core_sim.gd")
const BotBaseScript: GDScript = preload("res://bots/bot_base.gd")
const MainMenuScript: GDScript = preload("res://client/main_menu.gd")
const CameraRigScript: GDScript = preload("res://client/camera_rig.gd")
const TacticalAudioScript: GDScript = preload("res://client/tactical_audio.gd")
const GreyboxMatchScript: GDScript = preload("res://client/greybox_match.gd")


func test_main_menu_ui_and_signals() -> void:
	var menu: MainMenuScript = MainMenuScript.new()
	menu.build_ui()

	var bot_opt: OptionButton = menu.find_child("BotProfileOption", true, false) as OptionButton
	assert_true(bot_opt != null, "BotProfileOption created")
	assert_eq(bot_opt.item_count, 3, "All 3 bot profiles listed in MainMenu")

	var emitted_bots: Array[String] = []
	var emitted_tutorials: Array[int] = []
	var counts: Array[int] = [0, 0]

	menu.play_bot_requested.connect(func(pid: String) -> void: emitted_bots.append(pid))
	menu.tutorial_requested.connect(func(num: int) -> void: emitted_tutorials.append(num))
	menu.sandbox_requested.connect(func() -> void: counts[0] += 1)
	menu.customize_requested.connect(func() -> void: counts[1] += 1)

	menu.set_selected_bot_profile(BotBaseScript.PROFILE_POSSESSION_TIKI_TAKA)
	assert_eq(menu.get_selected_bot_profile(), BotBaseScript.PROFILE_POSSESSION_TIKI_TAKA, "Bot selection updates profile")

	var play_btn: Button = menu.find_child("PlayBotButton", true, false) as Button
	assert_true(play_btn != null, "PlayBotButton created")
	play_btn.pressed.emit()
	assert_eq(emitted_bots.size(), 1, "PlayBotButton emits play_bot_requested")
	assert_eq(emitted_bots[0], BotBaseScript.PROFILE_POSSESSION_TIKI_TAKA, "Emits selected bot profile")

	for lesson_num: int in [1, 2, 3]:
		var tb: Button = menu.find_child("TutorialBtn%d" % lesson_num, true, false) as Button
		assert_true(tb != null, "TutorialBtn%d created" % lesson_num)
		tb.pressed.emit()
	assert_eq(emitted_tutorials.size(), 3, "All 3 tutorial buttons emit tutorial_requested")
	assert_eq(emitted_tutorials[0], 1, "Lesson 1 emitted")
	assert_eq(emitted_tutorials[1], 2, "Lesson 2 emitted")
	assert_eq(emitted_tutorials[2], 3, "Lesson 3 emitted")

	var sb_btn: Button = menu.find_child("SandboxButton", true, false) as Button
	var cu_btn: Button = menu.find_child("CustomizeButton", true, false) as Button
	sb_btn.pressed.emit()
	cu_btn.pressed.emit()
	assert_eq(counts[0], 1, "SandboxButton emits sandbox_requested")
	assert_eq(counts[1], 1, "CustomizeButton emits customize_requested")

	menu.free()


func test_greybox_match_bot_mode_full_turn_and_menu_flow() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	assert_true(packed != null, "greybox_match.tscn loaded")
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()

	inst.show_main_menu()
	assert_true(inst.main_menu != null and inst.main_menu.visible, "MainMenu visible on show_main_menu")
	assert_true(not inst.input_controller.input_enabled, "Match input disabled while MainMenu is open")

	var profiles: Array[String] = [
		BotBaseScript.PROFILE_DEFENSIVE_COUNTER,
		BotBaseScript.PROFILE_POSSESSION_TIKI_TAKA,
		BotBaseScript.PROFILE_PRESS_SWEEPER_GK,
	]
	for pid: String in profiles:
		var ok_start: bool = inst.start_bot_match(pid)
		assert_true(ok_start, "start_bot_match succeeds for %s" % pid)
		assert_true(not inst.main_menu.visible, "MainMenu closes when bot match starts")
		assert_true(inst.input_controller.input_enabled, "Input enabled in bot match")
		assert_eq(inst.match_mode, GreyboxMatchScript.MatchMode.BOT_MATCH, "MatchMode set to BOT_MATCH")
		assert_eq(inst.pitch_view.get_piece_count(), 12, "12 pieces spawned in bot match")

	# Re-start defensive counter and play 1 full turn via confirm_turn()
	assert_true(inst.start_bot_match(BotBaseScript.PROFILE_DEFENSIVE_COUNTER), "Re-start bot match")
	var st_before := inst.get_active_match_state()
	assert_true(st_before != null, "Active match state present")
	var turn_before: int = st_before.turn_number

	# Give player 3 a legal Phase 1 movement order
	inst.input_controller.select_player(3)
	inst.input_controller.handle_primary_click(Vector2(8.0, 6.0))
	var ok_confirm: bool = inst.input_controller.confirm_turn()
	assert_true(ok_confirm, "confirm_turn emits turn_confirmed")

	# Complete playback immediately in headless mode
	if inst.playback_controller != null:
		inst.playback_controller.stop()
	inst._on_playback_finished(turn_before)

	var st_after := inst.get_active_match_state()
	assert_true(st_after.turn_number > turn_before, "Bot match advances turn after confirm_turn")
	assert_true(inst.input_controller.input_enabled, "Input re-enabled after playback finishes")

	inst.free()


func test_greybox_match_tutorial_mode_playable() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()

	assert_true(inst.start_tutorial_lesson(1), "Lesson 1 starts cleanly")
	assert_eq(inst.match_mode, GreyboxMatchScript.MatchMode.TUTORIAL, "MatchMode set to TUTORIAL")
	var tut_panel: PanelContainer = inst.find_child("TutorialPanel", true, false) as PanelContainer
	assert_true(tut_panel != null and tut_panel.visible, "TutorialPanel visible during tutorial")
	assert_true(inst.input_controller.input_enabled, "Input enabled in tutorial")

	var st := inst.get_active_match_state()
	assert_true(st != null, "Tutorial MatchState active")
	# Submit a legal empty/move order through confirm_turn -> TutorialManager resolves cleanly
	var ok_confirm: bool = inst.input_controller.confirm_turn()
	assert_true(ok_confirm, "Tutorial confirm_turn succeeds")

	inst.free()


func test_3d_ray_player_picking_handles_torso_parallax() -> void:
	# Camera at Tactical 3D (~53 deg angle) looking down at a player standing at (3.0, 0.0, 3.0)
	# Ray passes directly through player's torso at y=0.7 -> (3.0, 0.7, 3.0)
	var torso_pt: Vector3 = Vector3(3.0, 0.70, 3.0)
	var ray_dir: Vector3 = Vector3(0.0, -0.75, -0.66).normalized()
	var ray_origin: Vector3 = torso_pt - ray_dir * 12.0

	# Where does this ray intersect the ground plane y = 0?
	var t_ground: float = -ray_origin.y / ray_dir.y
	var ground_hit: Vector3 = ray_origin + ray_dir * t_ground
	var ground_dist: float = Vector2(ground_hit.x, ground_hit.z).distance_to(Vector2(3.0, 3.0))
	assert_true(ground_dist > 0.58, "Ground-plane parallax miss exceeds old 0.58 radius (got %.3f)" % ground_dist)

	# Ray-to-vertical-segment distance must be ~0.0, well within 0.62 pick radius
	var seg_dist: float = CameraRigScript.distance_ray_to_vertical_segment(
		ray_origin,
		ray_dir,
		Vector3(3.0, 0.0, 3.0),
		1.0
	)
	assert_true(seg_dist <= 0.01, "3D vertical segment ray pick hits torso with ~0 distance (got %.4f)" % seg_dist)


func test_hud_focus_none_and_rejection_toast() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()
	inst._start_local_sandbox_match()

	var btn_names: Array[String] = [
		"MenuButton",
		"ConfirmTurnButton",
		"UndoButton",
		"ClearPlayerButton",
		"PassHeightButton",
		"SlideTackleButton",
		"CameraToggleButton",
		"GhostToggleButton",
		"OpenCustomizerButton",
		"ReplayButton",
	]
	for b_name: String in btn_names:
		var btn: Button = inst.find_child(b_name, true, false) as Button
		assert_true(btn != null, "Button %s exists" % b_name)
		assert_eq(btn.focus_mode, Control.FOCUS_NONE, "Button %s has FOCUS_NONE so Enter/Space reach gameplay" % b_name)

	var toast_panel: PanelContainer = inst.find_child("ToastPanel", true, false) as PanelContainer
	var toast_lbl: Label = inst.find_child("ToastLabel", true, false) as Label
	assert_true(toast_panel != null and not toast_panel.visible, "Toast starts hidden")

	inst.input_controller.input_rejected.emit("ERR_MOV_BUDGET_EXCEEDED", "Too far")
	assert_true(toast_panel.visible, "Toast shows on input_rejected")
	assert_true(toast_lbl.text.find("MOV") != -1, "Toast displays translated Portuguese MOV error")

	inst.free()


func test_drag_arrows_move_pass_shoot_handle_edit_and_mov_clamp() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()
	inst._start_local_sandbox_match()

	var state: MatchStateScript = inst.get_active_match_state()
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	state.get_player(1).position = Vector2(3.0, 3.0) # mov=10 -> budget 4.0
	state.get_player(2).position = Vector2(3.0, 9.0)
	state.get_player(4).position = Vector2(15.0, 6.0)
	state.get_player(5).position = Vector2(18.0, 6.0)
	state.get_player(5).has_ball = true
	state.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(18.0, 6.0))
	inst.pitch_view.sync_from_match_state(state)
	inst.input_controller.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)

	var ic := inst.input_controller
	var previews: Array[Dictionary] = []
	var rejected: Array[String] = []
	ic.drag_preview_changed.connect(func(d: Dictionary) -> void: previews.append(d.duplicate(true)))
	ic.input_rejected.connect(func(code: String, _m: String) -> void: rejected.append(code))

	# Select ball carrier (player 5) first
	ic.select_player(5)
	assert_eq(ic.selected_player_id, 5, "Ball carrier 5 selected")

	# 1. Short-click teammate 2 while ball carrier 5 is selected -> selects teammate 2 (no forced pass)
	assert_true(ic.begin_drag_at(Vector2(3.0, 9.0), false), "Begin press on teammate 2")
	assert_true(ic.end_drag_at(Vector2(3.1, 9.0)), "Release without drag on teammate 2")
	assert_eq(ic.selected_player_id, 2, "Short-click teammate 2 selects 2 instead of forcing pass")
	assert_true(ic.current_orders.get_phase1(5) == null, "No accidental pass order on player 5")

	# 2. Drag teammate 1 far past MOV budget (3,3) -> (15,3) -> clamps smoothly to (7,3), zero rejection
	previews.clear()
	assert_true(ic.begin_drag_at(Vector2(3.0, 3.0), false), "Begin drag on player 1")
	assert_true(ic.update_drag_at(Vector2(15.0, 3.0)), "Drag far right")
	assert_true(not previews.is_empty(), "Live drag preview emitted")
	var last_prev: Dictionary = previews[previews.size() - 1]
	assert_true(bool(last_prev.get("active", false)), "Preview active during drag")
	assert_eq(str(last_prev.get("kind", "")), "move", "Preview kind is move")
	assert_true(bool(last_prev.get("clamped", false)), "Preview marks MOV clamping")
	assert_eq(last_prev.get("to_pos", Vector2.ZERO), Vector2(7.0, 3.0), "Preview clamped to exact max MOV (7, 3)")
	assert_true(ic.end_drag_at(Vector2(15.0, 3.0)), "Release clamped drag")
	assert_eq(ic.selected_player_id, 1, "Dragged player 1 stays selected")
	var p1_ord: PhaseOrderScript = ic.current_orders.get_phase1(1)
	assert_true(p1_ord != null and p1_ord.waypoints.size() == 1, "Phase 1 waypoint committed")
	assert_eq(p1_ord.waypoints[0], Vector2(7.0, 3.0), "Committed waypoint clamped to (7, 3)")
	assert_eq(rejected.size(), 0, "Zero rejections when dragging past MOV")

	# 3. Grab arrow tip handle at (7,3) and drag to (6,4) -> updates waypoint
	assert_true(ic.begin_drag_at(Vector2(7.05, 3.05), false), "Grab arrow handle near (7, 3)")
	assert_true(ic.update_drag_at(Vector2(6.0, 4.0)), "Drag handle to (6, 4)")
	assert_true(ic.end_drag_at(Vector2(6.0, 4.0)), "Release handle at (6, 4)")
	assert_eq(ic.current_orders.get_phase1(1).waypoints[0], Vector2(6.0, 4.0), "Handle drag updated waypoint to (6, 4)")

	# 4. Grab arrow tip handle at (6,4) and drag back onto origin (3,3) -> cancels/removes waypoint
	assert_true(ic.begin_drag_at(Vector2(6.0, 4.0), false), "Grab handle at (6, 4)")
	assert_true(ic.update_drag_at(Vector2(3.1, 3.0)), "Drag handle back to player origin")
	assert_eq(str(previews[previews.size() - 1].get("kind", "")), "cancel", "Preview shows cancel near origin")
	assert_true(ic.end_drag_at(Vector2(3.1, 3.0)), "Release at origin cancels waypoint")
	assert_true(ic.current_orders.get_phase1(1) == null, "Dragging arrow back to origin removed Phase 1 order")

	# 5. Dragging ball carrier 5 onto teammate 4 stays "move" (dribble, no accidental pass)
	previews.clear()
	assert_true(ic.begin_drag_at(Vector2(18.0, 6.0), false), "Begin drag on ball carrier 5")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Drag carrier onto teammate 4")
	assert_eq(str(previews[previews.size() - 1].get("kind", "")), "move", "Dragging athlete onto teammate stays move/dribble")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Release dribble at (15, 6)")
	var p5_move: PhaseOrderScript = ic.current_orders.get_phase1(5)
	assert_true(p5_move != null and p5_move.has_movement() and not p5_move.has_ball_action(), "Dragging athlete creates pure dribble without pass")
	ic.clear_selected_player_orders()

	# 6. No ball_handle/ball_tip handles exposed; single click-and-drag near carrier only moves.
	# Double-click LMB and drag from carrier 5 onto teammate 4 -> PASS_LOW, live F toggle -> PASS_HIGH
	for h: Dictionary in ic.get_interactive_handles():
		var hk: String = str(h.get("kind", ""))
		assert_true(hk != "ball_handle" and hk != "ball_tip", "No single-click ball handle '%s' exposed" % hk)
	previews.clear()
	assert_true(ic.begin_drag_at(Vector2(18.4, 6.0), false), "Single LMB press near carrier 5")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Single LMB drag near carrier onto teammate 4")
	assert_eq(str(previews[previews.size() - 1].get("kind", "")), "move", "Single LMB drag near carrier always moves, never passes")
	ic.cancel_drag()

	previews.clear()
	assert_true(ic.handle_double_click_at(Vector2(18.0, 6.0), null, null, false), "Begin LMB double-click pass drag on carrier 5")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Drag double-click onto teammate 4")
	assert_eq(str(previews[previews.size() - 1].get("kind", "")), "pass", "LMB double-click drag preview kind is pass")
	assert_true(not bool(previews[previews.size() - 1].get("is_high_pass", true)), "Starts as low pass")
	ic.toggle_pass_height()
	assert_true(bool(previews[previews.size() - 1].get("is_high_pass", false)), "Pressing F during ball drag updates live preview to high pass")
	ic.set_pass_height(false)
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Release LMB double-click pass on teammate 4")
	var p5_pass: PhaseOrderScript = ic.current_orders.get_phase1(5)
	assert_true(p5_pass != null and p5_pass.action_type == SimConstantsScript.ActionType.PASS_LOW, "Pass order created")
	assert_eq(p5_pass.target_player_id, 4, "Pass targets teammate 4")
	assert_true(not ic.pass_aim_armed, "Pass mode is never left armed after committing pass")

	# 7. LMB double-click and drag from carrier 5 into goal (22.5, 5.0) -> SHOOT with live FIN%
	previews.clear()
	assert_true(ic.handle_double_click_at(Vector2(18.0, 6.0), null, null, false), "Begin LMB double-click drag for shot")
	assert_true(ic.update_drag_at(Vector2(22.5, 5.0)), "Drag into opposing goal")
	assert_eq(str(previews[previews.size() - 1].get("kind", "")), "shoot", "Preview kind is shoot")
	assert_true(previews[previews.size() - 1].has("fin_accuracy"), "Shot preview includes live FIN%")
	assert_true(ic.end_drag_at(Vector2(22.5, 5.0)), "Release shot into goal")
	var p5_shoot: PhaseOrderScript = ic.current_orders.get_phase1(5)
	assert_true(p5_shoot != null and p5_shoot.action_type == SimConstantsScript.ActionType.SHOOT, "Shoot order created")
	assert_approx(p5_shoot.action_target.y, 5.0, "Shot aims at y=5.0")

	# 8. No auto-generated upward p2_handle pin is exposed when selecting or moving in Stage 1;
	# Stage 2 movement is created via Shift+LMB drag (or RMB drag in #9) clamped to remaining MOV.
	ic.select_player(1)
	inst._refresh_views_and_labels()
	for h2: Dictionary in ic.get_interactive_handles():
		assert_true(str(h2.get("kind", "")) != "p2_handle", "Selected player 1 must not expose p2_handle")
	assert_true(inst.tactical_overlays.find_child("P2HandleTether*", true, false) == null, "No P2HandleTether rendered for selected player")
	assert_true(inst.tactical_overlays.find_child("P2PinDisc*", true, false) == null, "No P2PinDisc rendered for selected player")
	assert_true(inst.tactical_overlays.find_child("P2PinRing*", true, false) == null, "No P2PinRing rendered for selected player")

	assert_true(ic.begin_drag_at(Vector2(3.0, 3.0), false), "Start Stage 1 move on player 1")
	assert_true(ic.update_drag_at(Vector2(5.0, 3.0)), "Drag Stage 1 to (5, 3)")
	assert_true(ic.end_drag_at(Vector2(5.0, 3.0)), "Commit Stage 1 move at (5, 3)")
	inst._refresh_views_and_labels()
	for h2m: Dictionary in ic.get_interactive_handles():
		assert_true(str(h2m.get("kind", "")) != "p2_handle", "Moved player 1 with remaining MOV must not expose p2_handle")
	assert_true(inst.tactical_overlays.find_child("P2HandleTether*", true, false) == null, "No P2HandleTether rendered after Stage 1 move")
	assert_true(inst.tactical_overlays.find_child("P2PinDisc*", true, false) == null, "No P2PinDisc rendered after Stage 1 move")
	assert_true(inst.tactical_overlays.find_child("P2PinRing*", true, false) == null, "No P2PinRing rendered after Stage 1 move")

	previews.clear()
	assert_true(ic.begin_drag_at(Vector2(5.0, 3.0), true, null, null, Vector2(-1.0, -1.0), true), "Begin Shift+LMB Stage 2 drag from p1_dest")
	assert_true(ic.update_drag_at(Vector2(10.0, 3.0)), "Drag Stage 2 far right")
	assert_eq(int(previews[previews.size() - 1].get("phase", 0)), 2, "Shift+LMB drag from p1_dest previews Stage 2")
	assert_true(ic.end_drag_at(Vector2(10.0, 3.0)), "Release Stage 2 drag")
	var p1_p2_shift: PhaseOrderScript = ic.current_orders.get_phase2(1)
	assert_true(p1_p2_shift != null and p1_p2_shift.waypoints.size() == 1, "Stage 2 movement committed via Shift+LMB drag")
	assert_eq(p1_p2_shift.waypoints[0], Vector2(7.0, 3.0), "Stage 2 movement clamped to (7, 3)")
	ic.clear_selected_player_orders()

	# 9. RMB drag on ally creates Stage 2 movement; RMB drag on empty pitch pans CameraRig without mutating orders
	previews.clear()
	assert_true(ic.begin_drag_at(Vector2(3.0, 3.0), true), "Begin secondary RMB drag on player 1")
	assert_true(ic.update_drag_at(Vector2(10.0, 3.0)), "Drag Phase 2 far right")
	assert_eq(int(previews[previews.size() - 1].get("phase", 0)), 2, "Preview phase is 2")
	assert_true(ic.end_drag_at(Vector2(10.0, 3.0)), "Release Phase 2 drag")
	var p1_p2: PhaseOrderScript = ic.current_orders.get_phase2(1)
	assert_true(p1_p2 != null and p1_p2.waypoints.size() == 1, "Phase 2 waypoint committed")
	assert_eq(p1_p2.waypoints[0], Vector2(7.0, 3.0), "Phase 2 movement clamped to (7, 3)")
	assert_eq(rejected.size(), 0, "Still zero rejections")

	inst.camera_rig.reset_view()
	assert_true(ic.begin_drag_at(Vector2(11.0, 6.0), true), "RMB on empty pitch starts camera pan")
	assert_true(inst.camera_rig.is_panning(), "CameraRig enters panning state on empty-pitch RMB")
	assert_true(ic.update_drag_at(Vector2(14.0, 7.0)), "Drag RMB on empty pitch pans camera")
	assert_true(ic.end_drag_at(Vector2(14.0, 7.0)), "Release RMB ends camera pan")
	assert_true(not inst.camera_rig.is_panning(), "CameraRig exits panning state on release")
	assert_true(inst.camera_rig.get_pan_offset() != Vector2.ZERO, "CameraRig pan offset updated without mutating orders")
	assert_eq(ic.current_orders.get_phase2(1).waypoints[0], Vector2(7.0, 3.0), "Orders unchanged after camera pan")

	inst.free()


func test_customization_menu_layering_hides_match_hud_and_column2_width() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()
	inst._start_local_sandbox_match()

	var cust_layer: CanvasLayer = inst.customization_menu.get_parent() as CanvasLayer
	var hud_layer: CanvasLayer = inst.find_child("GreyboxHUD", true, false) as CanvasLayer
	assert_true(cust_layer != null, "CustomizationMenu is mounted inside its own CanvasLayer")
	assert_true(cust_layer.layer > inst.match_hud.layer, "CustomizationMenu layer sits above MatchHUD layer")
	assert_true(cust_layer.layer > hud_layer.layer, "CustomizationMenu layer sits above GreyboxHUD layer")

	assert_approx(inst.customization_menu.anchor_right, 1.0, "CustomizationMenu full rect anchor_right")
	assert_approx(inst.customization_menu.anchor_bottom, 1.0, "CustomizationMenu full rect anchor_bottom")
	assert_approx(inst.customization_menu.offset_right, 0.0, "CustomizationMenu offset_right zeroed")
	assert_approx(inst.customization_menu.offset_bottom, 0.0, "CustomizationMenu offset_bottom zeroed")

	var alloc_scroll: ScrollContainer = inst.customization_menu.find_child("AllocatorScroll", true, false) as ScrollContainer
	assert_true(alloc_scroll != null, "AllocatorScroll exists")
	assert_true(alloc_scroll.custom_minimum_size.x >= 400.0, "Column 2 AllocatorScroll has >=400px minimum width")
	assert_true(inst.customization_menu.get_combined_minimum_size().x <= 1260.0, "CustomizationMenu min width fits cleanly within 1280px (%s)" % str(inst.customization_menu.get_combined_minimum_size()))

	# Mid-match customization must be hidden and blocked
	var open_btn: Button = inst.find_child("OpenCustomizerButton", true, false) as Button
	assert_true(open_btn != null and not open_btn.visible, "OpenCustomizerButton hidden mid-match")
	inst.toggle_customization_menu()
	assert_true(not inst.customization_menu.visible, "Cannot open CustomizationMenu mid-match")

	# Opening from MainMenu works and hides match HUDs
	inst.show_main_menu()
	inst._on_menu_customize_requested()
	assert_true(inst.customization_menu.visible, "CustomizationMenu opens from MainMenu")
	assert_true(not inst.match_hud.visible, "MatchHUD hidden while CustomizationMenu is open")
	assert_true(not hud_layer.visible, "GreyboxHUD hidden while CustomizationMenu is open")
	assert_true(not inst.input_controller.input_enabled, "Match input disabled while CustomizationMenu is open")

	inst._on_customizer_closed()
	assert_true(not inst.customization_menu.visible, "CustomizationMenu closed back to MainMenu")
	assert_true(inst.main_menu.visible, "MainMenu restored on close")

	inst.start_sandbox_mode()
	assert_true(inst.match_hud.visible, "MatchHUD visible in Sandbox")
	assert_true(hud_layer.visible, "GreyboxHUD visible in Sandbox")
	assert_true(inst.input_controller.input_enabled, "Match input enabled in Sandbox")

	inst.free()


func test_distinct_uniforms_no_white_plinth_and_click_pass_modes() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()
	inst._start_local_sandbox_match()

	# 1. Distinct uniforms enforced even when both presets have identical blue kits
	var blue_l: TeamPresetScript = PresetSerializerScript.create_default_preset("BlueL", SimConstantsScript.TeamSide.LEFT)
	var blue_r: TeamPresetScript = PresetSerializerScript.create_default_preset("BlueR", SimConstantsScript.TeamSide.RIGHT)
	blue_l.primary_color = Color(0.14, 0.44, 0.92, 1.0)
	blue_r.primary_color = Color(0.14, 0.44, 0.92, 1.0)
	inst.pitch_view.apply_team_presets(blue_l, blue_r)
	var cols: Dictionary = inst.pitch_view.get_team_colors()
	var lp: Color = cols["left_primary"] as Color
	var rp: Color = cols["right_primary"] as Color
	var rgb_dist: float = Vector3(lp.r - rp.r, lp.g - rp.g, lp.b - rp.b).length()
	assert_true(rgb_dist >= 0.52, "Clashing uniforms automatically separated (dist=%.3f)" % rgb_dist)

	# 2. Bot match also starts with distinct uniforms
	assert_true(inst.start_bot_match(BotBaseScript.PROFILE_DEFENSIVE_COUNTER), "Start bot match")
	var bot_cols: Dictionary = inst.pitch_view.get_team_colors()
	var blp: Color = bot_cols["left_primary"] as Color
	var brp: Color = bot_cols["right_primary"] as Color
	var bot_dist: float = Vector3(blp.r - brp.r, blp.g - brp.g, blp.b - brp.b).length()
	assert_true(bot_dist >= 0.52, "Bot match enforces distinct uniforms (dist=%.3f)" % bot_dist)

	# 3. No white plinth discs under miniatures; hollow TorusMesh rings used instead
	var m1 := inst.pitch_view.get_miniature(1)
	assert_true(m1 != null, "Miniature 1 exists")
	assert_true(m1.get_node_or_null("PlinthBase") == null, "PlinthBase removed")
	assert_true(m1.get_node_or_null("PlinthRim") == null, "PlinthRim removed")
	var sel_ring: MeshInstance3D = m1.get_node_or_null("SelectionRing") as MeshInstance3D
	var own_ring: MeshInstance3D = m1.get_node_or_null("BallOwnerRing") as MeshInstance3D
	assert_true(sel_ring != null and sel_ring.mesh is TorusMesh, "SelectionRing uses hollow TorusMesh")
	assert_true(own_ring != null and own_ring.mesh is TorusMesh, "BallOwnerRing uses hollow TorusMesh")

	# 4. Short-click on empty pitch clears selection without creating moves or arming Pass Mode
	var state: MatchStateScript = inst.get_active_match_state()
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	state.get_player(1).position = Vector2(9.0, 6.0)
	state.get_player(4).position = Vector2(15.0, 6.0)
	state.get_player(5).position = Vector2(18.0, 6.0)
	state.get_player(5).has_ball = true
	state.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(18.0, 6.0))
	inst.pitch_view.sync_from_match_state(state)

	var ic := inst.input_controller
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	ic.select_player(5)
	assert_true(ic.begin_drag_at(Vector2(14.0, 4.0), false), "Click empty pitch")
	assert_true(not ic.is_dragging(), "Empty pitch click does NOT start a drag")
	assert_true(not ic.end_drag_at(Vector2(14.0, 4.0)), "No active drag on empty pitch")
	assert_eq(ic.selected_player_id, -1, "Short click on empty pitch clears selection")
	assert_true(not ic.pass_aim_armed, "Short click on empty pitch does NOT arm Pass Mode")
	assert_true(ic.current_orders.get_phase1(5) == null, "Short click on empty pitch creates zero orders")

	# 5. TableTop Soccer double-click-and-hold + drag commits pass directly; quick double-click arms PassConfigPanel
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	ic.select_player(1)
	assert_true(ic.begin_drag_at(Vector2(14.0, 4.0), false), "Click 1 on empty cell (14,4)")
	assert_true(not ic.is_dragging(), "Click 1 on empty cell does NOT start a drag")
	assert_true(not ic.end_drag_at(Vector2(14.0, 4.0)), "No active drag on empty cell (14,4)")
	assert_true(ic.current_orders.get_phase1(1) == null, "Click 1 creates zero accidental moves on player 1")
	assert_true(ic.handle_double_click_at(Vector2(14.0, 4.0), null, null, false), "Double-click & hold enters ball drag on carrier 5")
	assert_eq(ic.selected_player_id, 5, "Double-click auto-selects ball carrier 5")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Drag while holding double-click onto teammate 4")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Release commits pass directly")
	assert_eq(ic.current_orders.get_phase1(5).action_type, SimConstantsScript.ActionType.PASS_LOW, "Double-click-and-hold drag commits PASS_LOW")
	assert_eq(ic.current_orders.get_phase1(5).target_player_id, 4, "Double-click-and-hold pass targets teammate 4")

	# Quick double-click without drag arms Pass Mode + PassConfigPanel fallback
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	assert_true(ic.handle_double_click_at(Vector2(14.0, 4.0), null, null, false), "Quick double-click start")
	assert_true(ic.end_drag_at(Vector2(14.0, 4.0)), "Release without dragging arms pass mode")
	assert_true(ic.pass_aim_armed and ic.pass_aim_phase == 1, "Quick double-click arms Phase 1 Pass Mode")
	var pass_cfg_panel: PanelContainer = inst.find_child("PassConfigPanel", true, false) as PanelContainer
	assert_true(pass_cfg_panel != null and pass_cfg_panel.visible, "PassConfigPanel opens when double-click arms pass")
	var btn_high: Button = inst.find_child("PassConfigHighButton", true, false) as Button
	assert_true(btn_high != null, "PassConfigHighButton exists")
	btn_high.pressed.emit()
	assert_true(ic.high_pass_mode, "PassConfigPanel toggles high pass mode")
	ic.set_pass_height(false)
	assert_true(ic._commit_armed_pass_at(Vector2(15.0, 6.0), null), "Target click commits Phase 1 pass to teammate 4")
	assert_true(not ic.pass_aim_armed and not pass_cfg_panel.visible, "Pass mode and PassConfigPanel close after pass")

	# 6. Registered Phase 1 pass allows receiver 4 to chain a Phase 2 pass via RMB double-click-and-drag
	assert_true(ic.handle_double_click_at(Vector2(15.0, 6.0), null, null, true), "RMB double-click selects receiver 4 for chained Phase 2 pass")
	assert_eq(ic.selected_player_id, 4, "Chained RMB double-click selects receiver 4")
	assert_true(ic.update_drag_at(Vector2(9.0, 6.0)), "Aim chained Phase 2 pass at teammate 1")
	assert_true(ic.end_drag_at(Vector2(9.0, 6.0)), "Release commits chained Phase 2 pass from 4 to teammate 1")
	var p2_chain_ord: PhaseOrderScript = ic.current_orders.get_phase2(4)
	assert_true(p2_chain_ord != null and p2_chain_ord.action_type == SimConstantsScript.ActionType.PASS_LOW, "Receiver 4 Phase 2 PASS_LOW created")
	assert_eq(p2_chain_ord.target_player_id, 1, "Chained Phase 2 pass targets teammate 1")
	var val_chain: CoreSimScript.OrderValidationResult = CoreSimScript.validate_turn_orders(state, ic.current_orders)
	assert_true(val_chain.is_valid, "Chained Phase 1 -> Phase 2 pass orders pass CoreSim validation")

	# Space pass at teammate 4's cell also triggers chained selection on RMB double-click
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	ic.select_player(5)
	assert_true(ic._commit_pass_order(state.get_player(5), Vector2(15.0, 6.0), -1, 1), "Space pass to teammate 4 cell")
	assert_true(ic.handle_double_click_at(Vector2(8.0, 6.0), null, null, true), "RMB double-click picks receiver at space-pass target")
	assert_true(ic.end_drag_at(Vector2(8.0, 6.0)), "Quick RMB double-click release arms Phase 2")
	assert_eq(ic.selected_player_id, 4, "Space-pass at teammate feet selects teammate 4 on RMB double-click")
	assert_true(ic.pass_aim_armed and ic.pass_aim_phase == 2, "Phase 2 armed after space-pass chain")

	# 7. RMB double-click with NO registered Phase 1 pass auto-selects carrier 5 & arms Phase 2
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	ic.select_player(1)
	assert_true(ic.handle_double_click_at(Vector2(5.0, 3.0), null, null, true), "RMB double-click auto-selects carrier 5 for Phase 2")
	assert_true(ic.end_drag_at(Vector2(5.0, 3.0)), "Quick RMB double-click release arms Phase 2")
	assert_eq(ic.selected_player_id, 5, "RMB double-click without registered pass auto-selects ball carrier 5")
	assert_true(ic.pass_aim_armed and ic.pass_aim_phase == 2, "Pass Mode armed for Phase 2")
	assert_true(ic.current_orders.get_phase2(1) == null, "Zero accidental Phase 2 move on player 1")
	assert_true(ic._commit_armed_pass_at(Vector2(15.0, 6.0), null), "Target click commits carrier Phase 2 pass")
	assert_eq(ic.current_orders.get_phase2(5).action_type, SimConstantsScript.ActionType.PASS_LOW, "Armed carrier Phase 2 pass committed")

	inst.free()


func test_ball_possession_indicators_and_double_click_pass() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()
	inst._start_local_sandbox_match()

	var state: MatchStateScript = inst.get_active_match_state()
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	state.get_player(1).position = Vector2(3.0, 3.0)
	state.get_player(4).position = Vector2(15.0, 6.0)
	state.get_player(5).position = Vector2(18.0, 6.0)
	state.get_player(5).has_ball = true
	state.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(18.0, 6.0))

	inst.pitch_view.sync_from_match_state(state)
	inst._refresh_status_label()

	# 1. Visual possession indicators on miniature 5 + forward ball visual offset + loose state
	var m5 := inst.pitch_view.get_miniature(5)
	var m1 := inst.pitch_view.get_miniature(1)
	assert_true(m5 != null and m5.has_ball_indicator(), "Carrier miniature 5 has ball indicator ON")
	assert_true(m1 != null and not m1.has_ball_indicator(), "Non-carrier miniature 1 has ball indicator OFF")
	var ring5: MeshInstance3D = m5.get_node_or_null("BallOwnerRing") as MeshInstance3D
	var beacon5: MeshInstance3D = m5.get_node_or_null("BallBeacon") as MeshInstance3D
	var ring1: MeshInstance3D = m1.get_node_or_null("BallOwnerRing") as MeshInstance3D
	assert_true(ring5 != null and ring5.visible, "Carrier BallOwnerRing visible")
	assert_true(beacon5 != null and beacon5.visible, "Carrier BallBeacon visible")
	assert_true(ring1 != null and not ring1.visible, "Non-carrier BallOwnerRing hidden")

	var ball_node: Node3D = inst.pitch_view.get_ball_node()
	var ball_vis: Node3D = ball_node.get_node_or_null("BallVisual") as Node3D
	assert_approx(ball_node.position.x, 18.0, "Ball node keeps exact sim x")
	assert_approx(ball_node.position.z, 6.0, "Ball node keeps exact sim z")
	assert_true(ball_vis != null and ball_vis.position.length() > 0.30, "BallVisual offset in front of carrier feet")
	assert_true(inst.status_label.text.find("Bola:") != -1, "StatusLabel displays ball carrier")

	state.get_player(5).has_ball = false
	state.ball.set_loose_at(Vector2(11.0, 6.0))
	inst.pitch_view.sync_from_match_state(state)
	assert_true(not m5.has_ball_indicator(), "Carrier indicator clears when ball is loose")
	assert_approx(ball_vis.position.length(), 0.0, "BallVisual recenters when ball is loose")

	# Restore possession to player 5 for double-click pass tests
	state.get_player(5).has_ball = true
	state.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(18.0, 6.0))
	inst.pitch_view.sync_from_match_state(state)

	var ic := inst.input_controller
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)

	# Flow A: Non-carrier 1 selected -> Click 1 on teammate 4 (selects 4) -> LMB double-click & hold drag onto teammate 4 -> passes 5 -> 4
	ic.select_player(1)
	assert_true(ic.begin_drag_at(Vector2(15.0, 6.0), false), "Click 1 press on teammate 4")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Click 1 release on teammate 4")
	assert_eq(ic.selected_player_id, 4, "Click 1 selects teammate 4")
	assert_true(ic.handle_double_click_at(Vector2(12.0, 6.0), null, null, false), "LMB double-click & hold auto-selects ball carrier 5")
	assert_eq(ic.selected_player_id, 5, "Double-click automatically selected ball carrier 5")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Drag double-click onto teammate 4")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Release commits pass from 5 -> 4")
	var ord_a: PhaseOrderScript = ic.current_orders.get_phase1(5)
	assert_true(ord_a != null and ord_a.action_type == SimConstantsScript.ActionType.PASS_LOW, "Flow A creates PASS_LOW")
	assert_eq(ord_a.target_player_id, 4, "Flow A pass targets teammate 4")

	# Flow B: Click 1 on empty cell (14,4) (clears selection, zero move) -> LMB double-click & hold drag to (14,4) -> passes into space
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	ic.select_player(1)
	assert_true(ic.begin_drag_at(Vector2(14.0, 4.0), false), "Click 1 press on empty cell (14,4)")
	assert_true(not ic.is_dragging(), "Flow B Click 1 on empty cell does NOT start a drag")
	assert_true(not ic.end_drag_at(Vector2(14.0, 4.0)), "Flow B no drag to end on empty cell (14,4)")
	assert_true(ic.current_orders.get_phase1(1) == null, "Flow B Click 1 creates zero accidental movement on player 1")
	assert_true(ic.handle_double_click_at(Vector2(12.0, 4.0), null, null, false), "Double-click & hold starts ball drag on carrier 5")
	assert_eq(ic.selected_player_id, 5, "Flow B auto-selected carrier 5")
	assert_true(ic.update_drag_at(Vector2(14.0, 4.0)), "Drag double-click to space (14,4)")
	assert_true(ic.end_drag_at(Vector2(14.0, 4.0)), "Release commits space pass to (14,4)")
	var ord_b: PhaseOrderScript = ic.current_orders.get_phase1(5)
	assert_true(ord_b != null and ord_b.action_type == SimConstantsScript.ActionType.PASS_LOW, "Flow B creates PASS_LOW into space")
	assert_eq(ord_b.action_target, Vector2(14.0, 4.0), "Flow B passes to (14,4)")
	assert_eq(ord_b.target_player_id, -1, "Flow B space pass has target_player_id = -1")

	# Flow C: Quick double-click with NO prior selection & no drag arms Pass Mode -> click teammate 4 passes and disarms
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	ic.clear_selection()
	assert_true(ic.handle_double_click_at(Vector2(18.0, 6.0), null, null, false), "Double-click with no selection auto-selects carrier 5")
	assert_true(ic.end_drag_at(Vector2(18.0, 6.0)), "Quick double-click release without drag arms Pass Mode")
	assert_eq(ic.selected_player_id, 5, "Flow C auto-selected ball carrier 5")
	assert_true(ic.pass_aim_armed, "pass_aim_armed is true after quick double-click")
	assert_true(ic._commit_armed_pass_at(Vector2(15.0, 6.0), null), "Clicking teammate 4 while armed commits pass")
	assert_true(not ic.pass_aim_armed, "pass_aim_armed disarms after pass")
	var ord_c: PhaseOrderScript = ic.current_orders.get_phase1(5)
	assert_true(ord_c != null and ord_c.action_type == SimConstantsScript.ActionType.PASS_LOW, "Flow C creates PASS_LOW")
	assert_eq(ord_c.target_player_id, 4, "Flow C pass targets teammate 4")

	# Flow D: LMB double-click cancels prior Phase 1 run & Phase 2 move and passes immediately from current position
	var previews_d: Array[Dictionary] = []
	ic.drag_preview_changed.connect(func(d: Dictionary) -> void: previews_d.append(d.duplicate(true)))
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	assert_true(ic.begin_drag_at(Vector2(18.0, 6.0), false), "Give carrier 5 Phase 1 move")
	assert_true(ic.update_drag_at(Vector2(16.0, 6.0)), "Drag carrier 5 to (16,6)")
	assert_true(ic.end_drag_at(Vector2(16.0, 6.0)), "Commit carrier 5 Phase 1 move to (16,6)")
	assert_true(ic.begin_drag_at(Vector2(16.0, 6.0), true), "Give carrier 5 Phase 2 move")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Drag carrier 5 Phase 2 to (15,6)")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Commit carrier 5 Phase 2 move")
	previews_d.clear()
	assert_true(ic.handle_double_click_at(Vector2(10.0, 4.0), null, null, false), "LMB double-click starts immediate pass")
	assert_true(not previews_d.is_empty(), "LMB double-click emits preview")
	assert_eq(previews_d[previews_d.size() - 1].get("from_pos", Vector2.ZERO), Vector2(18.0, 6.0), "LMB double-click preview originates at carrier start (18,6), not (16,6)")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Drag LMB double-click to teammate 4")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Release commits immediate pass")
	var ord_d_p1: PhaseOrderScript = ic.current_orders.get_phase1(5)
	assert_true(ord_d_p1 != null and ord_d_p1.action_type == SimConstantsScript.ActionType.PASS_LOW, "Flow D creates PASS_LOW")
	assert_eq(ord_d_p1.target_player_id, 4, "Flow D pass targets teammate 4")
	assert_true(ord_d_p1.waypoints.is_empty(), "Flow D cancels prior Phase 1 run so pass happens immediately")
	assert_true(ic.current_orders.get_phase2(5) == null, "Flow D clears stale Phase 2 move anchored to canceled Phase 1")

	# Flow E: LMB quick double-click (no drag) + target click also passes immediately without prior run
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	assert_true(ic.begin_drag_at(Vector2(18.0, 6.0), false), "Give carrier 5 Phase 1 move for Flow E")
	assert_true(ic.update_drag_at(Vector2(16.0, 6.0)), "Drag carrier 5 to (16,6)")
	assert_true(ic.end_drag_at(Vector2(16.0, 6.0)), "Commit carrier 5 Phase 1 move")
	previews_d.clear()
	assert_true(ic.handle_double_click_at(Vector2(10.0, 4.0), null, null, false), "LMB quick double-click start")
	assert_true(ic.end_drag_at(Vector2(10.0, 4.0)), "Release without dragging arms immediate pass mode")
	assert_eq(previews_d[previews_d.size() - 1].get("from_pos", Vector2.ZERO), Vector2(18.0, 6.0), "Armed pass preview starts from (18,6)")
	assert_true(ic._commit_armed_pass_at(Vector2(15.0, 6.0), null), "Target click commits immediate pass")
	var ord_e_p1: PhaseOrderScript = ic.current_orders.get_phase1(5)
	assert_true(ord_e_p1 != null and ord_e_p1.action_type == SimConstantsScript.ActionType.PASS_LOW, "Flow E creates PASS_LOW")
	assert_true(ord_e_p1.waypoints.is_empty(), "Flow E quick double-click cancels prior run")

	# Flow F: RMB double-click preserves prior Phase 1 run and passes in Phase 2 (after running)
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	assert_true(ic.begin_drag_at(Vector2(18.0, 6.0), false), "Give carrier 5 Phase 1 move for Flow F")
	assert_true(ic.update_drag_at(Vector2(16.0, 6.0)), "Drag carrier 5 to (16,6)")
	assert_true(ic.end_drag_at(Vector2(16.0, 6.0)), "Commit carrier 5 Phase 1 move")
	previews_d.clear()
	assert_true(ic.handle_double_click_at(Vector2(10.0, 4.0), null, null, true), "RMB double-click starts Phase 2 pass after run")
	assert_eq(previews_d[previews_d.size() - 1].get("from_pos", Vector2.ZERO), Vector2(16.0, 6.0), "RMB double-click preview starts at end of Phase 1 run (16,6)")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Drag RMB double-click to teammate 4")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Release commits Phase 2 pass after run")
	var ord_f_p1: PhaseOrderScript = ic.current_orders.get_phase1(5)
	var ord_f_p2: PhaseOrderScript = ic.current_orders.get_phase2(5)
	assert_true(ord_f_p1 != null and ord_f_p1.waypoints == [Vector2(16.0, 6.0)], "Flow F preserves Phase 1 run")
	assert_true(ord_f_p2 != null and ord_f_p2.action_type == SimConstantsScript.ActionType.PASS_LOW and ord_f_p2.target_player_id == 4, "Flow F commits Phase 2 pass after run")

	# Flow G: Placing a new Phase 1 movement cancels previous Phase 2 move (full MOV budget) and previous Phase 1 ball action
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	assert_true(ic.begin_drag_at(Vector2(3.0, 3.0), false), "Start player 1 P1 drag")
	assert_true(ic.update_drag_at(Vector2(5.0, 3.0)), "Drag player 1 to (5,3)")
	assert_true(ic.end_drag_at(Vector2(5.0, 3.0)), "Commit player 1 P1 to (5,3)")
	assert_true(ic.begin_drag_at(Vector2(5.0, 3.0), true), "Start player 1 P2 drag")
	assert_true(ic.update_drag_at(Vector2(7.0, 3.0)), "Drag player 1 P2 to (7,3)")
	assert_true(ic.end_drag_at(Vector2(7.0, 3.0)), "Commit player 1 P2 to (7,3)")
	assert_true(ic.current_orders.get_phase2(1) != null, "Player 1 has Phase 2 move before overwrite")
	assert_true(ic.begin_drag_at(Vector2(3.0, 3.0), false), "Re-drag player 1 for new Phase 1 move")
	assert_true(ic.update_drag_at(Vector2(7.0, 3.0)), "Drag player 1 full 4.0 MOV to (7,3)")
	assert_true(ic.end_drag_at(Vector2(7.0, 3.0)), "Commit new Phase 1 move at (7,3)")
	assert_eq(ic.current_orders.get_phase1(1).waypoints, [Vector2(7.0, 3.0)], "New Phase 1 move gets full 4.0 MOV without old P2 clamping")
	assert_true(ic.current_orders.get_phase2(1) == null, "New Phase 1 movement canceled previous Phase 2 movement")

	assert_true(ic._commit_pass_order(state.get_player(5), Vector2(15.0, 6.0), 4, 1), "Give carrier 5 a Phase 1 pass")
	assert_true(ic.current_orders.get_phase1(5).has_ball_action(), "Carrier 5 has Phase 1 pass before move")
	assert_true(ic.begin_drag_at(Vector2(18.0, 6.0), false), "Drag carrier 5 to place a new movement")
	assert_true(ic.update_drag_at(Vector2(16.0, 6.0)), "Drag carrier 5 to (16,6)")
	assert_true(ic.end_drag_at(Vector2(16.0, 6.0)), "Commit new movement on carrier 5")
	assert_true(not ic.current_orders.get_phase1(5).has_ball_action(), "New Phase 1 movement cleared previous Phase 1 pass")
	assert_eq(ic.current_orders.get_phase1(5).waypoints, [Vector2(16.0, 6.0)], "Carrier 5 has new Phase 1 movement at (16,6)")

	# Flow H: Stage 1 Pass Mode (LMB double-click) confirms with LMB and disarms until next double-click
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	assert_true(ic.handle_double_click_at(Vector2(10.0, 4.0), null, null, false), "LMB double-click (Flow H)")
	assert_true(ic.end_drag_at(Vector2(10.0, 4.0)), "Quick release arms Stage 1 Pass Mode")
	assert_true(ic.pass_aim_armed and ic.pass_aim_phase == 1, "Stage 1 Pass Mode armed")
	assert_true(ic.handle_armed_pass_click(Vector2(15.0, 6.0), null, false), "LMB target click confirms Stage 1 pass")
	assert_true(not ic.pass_aim_armed, "Pass Mode disarmed after finishing Stage 1 pass")
	assert_eq(ic.current_orders.get_phase1(5).target_player_id, 4, "Stage 1 pass targets teammate 4")
	assert_true(not ic.handle_armed_pass_click(Vector2(3.0, 3.0), null, false), "Further clicks do not re-use Pass Mode")
	assert_eq(ic.current_orders.get_phase1(5).target_player_id, 4, "Stage 1 pass unchanged by later click")

	# Flow I: Stage 2 Pass Mode (RMB double-click) ignores LMB (cancels) and requires RMB to confirm
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	assert_true(ic.handle_double_click_at(Vector2(10.0, 4.0), null, null, true), "RMB double-click (Flow I)")
	assert_true(ic.end_drag_at(Vector2(10.0, 4.0)), "Quick release arms Stage 2 Pass Mode")
	assert_true(ic.pass_aim_armed and ic.pass_aim_phase == 2, "Stage 2 Pass Mode armed")
	assert_true(ic.handle_armed_pass_click(Vector2(15.0, 6.0), null, false), "LMB click while Stage 2 armed is consumed")
	assert_true(not ic.pass_aim_armed, "LMB click cancels Stage 2 Pass Mode")
	assert_true(ic.current_orders.get_phase2(5) == null, "LMB click does NOT commit a Stage 2 pass")

	assert_true(ic.handle_double_click_at(Vector2(10.0, 4.0), null, null, true), "RMB double-click again")
	assert_true(ic.end_drag_at(Vector2(10.0, 4.0)), "Quick release re-arms Stage 2 Pass Mode")
	assert_true(ic.handle_armed_pass_click(Vector2(15.0, 6.0), null, true), "RMB target click confirms Stage 2 pass")
	assert_true(not ic.pass_aim_armed, "Pass Mode disarmed after finishing Stage 2 pass")
	var ord_i_p2: PhaseOrderScript = ic.current_orders.get_phase2(5)
	assert_true(ord_i_p2 != null and ord_i_p2.action_type == SimConstantsScript.ActionType.PASS_LOW and ord_i_p2.target_player_id == 4, "RMB confirms Stage 2 pass to teammate 4")

	inst.free()


func test_stage2_deselect_max_two_actions_pass_limit_and_explicit_tiles() -> void:
	# 1. AttributeFormulas POT pass range scaling
	assert_approx(AttributeFormulasScript.max_ground_pass_distance(0), 6.0, "POT 0 ground max = 6.0")
	assert_approx(AttributeFormulasScript.max_ground_pass_distance(10), 9.0, "POT 10 ground max = 9.0")
	assert_approx(AttributeFormulasScript.max_ground_pass_distance(20), 12.0, "POT 20 ground max = 12.0")
	assert_approx(AttributeFormulasScript.max_high_pass_distance(0), 9.0, "POT 0 high max = 9.0")
	assert_approx(AttributeFormulasScript.max_high_pass_distance(10), 12.5, "POT 10 high max = 12.5")
	assert_approx(AttributeFormulasScript.max_high_pass_distance(20), 16.0, "POT 20 high max = 16.0")

	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()
	inst._start_local_sandbox_match()

	var state: MatchStateScript = inst.get_active_match_state()
	state.current_set_piece = SimConstantsScript.SetPieceType.NONE
	for p: PlayerStateScript in state.players:
		p.has_ball = false
	state.get_player(1).position = Vector2(3.0, 3.0)
	state.get_player(1).mov = 10 # budget 4.0
	state.get_player(4).position = Vector2(15.0, 6.0)
	state.get_player(5).position = Vector2(18.0, 6.0)
	state.get_player(5).pot = 8 # ground max = 8.4, high max = 11.8
	state.get_player(5).has_ball = true
	state.ball.set_owned_by(5, SimConstantsScript.TeamSide.LEFT, Vector2(18.0, 6.0))
	inst.pitch_view.sync_from_match_state(state)

	var ic := inst.input_controller
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	var previews: Array[Dictionary] = []
	ic.drag_preview_changed.connect(func(d: Dictionary) -> void: previews.append(d.duplicate(true)))

	# 2. Stage 2 creation & deselection (no p2_handle exposed):
	# (a) Selecting player 1 or short RMB click on athlete / p1_dest does NOT commit any Stage 2 order
	ic.select_player(1)
	for h: Dictionary in ic.get_interactive_handles():
		assert_true(str(h.get("kind", "")) != "p2_handle", "No p2_handle exposed on selected player 1")
	assert_true(ic.begin_drag_at(Vector2(3.0, 3.0), true), "Short RMB press on player 1")
	assert_true(ic.end_drag_at(Vector2(3.0, 3.0)), "Short RMB release on player 1")
	assert_true(ic.current_orders.get_phase2(1) == null, "Short RMB click on athlete does not commit Stage 2 move")

	# Commit Stage 1 to (4,3) so we can also test short RMB click on p1_dest
	assert_true(ic.begin_drag_at(Vector2(3.0, 3.0), false), "Start Stage 1 move on player 1")
	assert_true(ic.update_drag_at(Vector2(4.0, 3.0)), "Drag Stage 1 to (4,3)")
	assert_true(ic.end_drag_at(Vector2(4.0, 3.0)), "Commit Stage 1 at (4,3)")
	for hm: Dictionary in ic.get_interactive_handles():
		assert_true(str(hm.get("kind", "")) != "p2_handle", "No p2_handle exposed after Stage 1 move")
	assert_true(ic.begin_drag_at(Vector2(4.0, 3.0), true), "Short RMB press on p1_dest")
	assert_true(ic.end_drag_at(Vector2(4.0, 3.0)), "Short RMB release on p1_dest")
	assert_true(ic.current_orders.get_phase2(1) == null, "Short RMB click on p1_dest does not commit Stage 2 move")

	# (b) First-time RMB Stage 2 drag returned to origin previews "cancel" and leaves Phase 2 empty
	previews.clear()
	assert_true(ic.begin_drag_at(Vector2(4.0, 3.0), true), "Start first-time Stage 2 drag via RMB on p1_dest")
	assert_true(ic.update_drag_at(Vector2(6.0, 3.0)), "Drag Stage 2 away")
	assert_eq(str(previews[previews.size() - 1].get("kind", "")), "move", "Dragging away previews move")
	assert_true(ic.update_drag_at(Vector2(4.48, 3.0)), "Drag Stage 2 back to origin cell (0.48 dist)")
	assert_eq(str(previews[previews.size() - 1].get("kind", "")), "cancel", "First-time Stage 2 drag back to origin previews cancel")
	assert_true(ic.end_drag_at(Vector2(4.48, 3.0)), "Release on origin cancels first-time Stage 2")
	assert_true(ic.current_orders.get_phase2(1) == null, "First-time Stage 2 deselected cleanly")

	# (c) Existing Stage 2 p2_dest dragged back near origin (0.48) or short RMB click removes Stage 2
	assert_true(ic.begin_drag_at(Vector2(4.0, 3.0), true), "RMB drag from p1_dest again")
	assert_true(ic.update_drag_at(Vector2(6.0, 3.0)), "Drag Stage 2 to (6,3)")
	assert_true(ic.end_drag_at(Vector2(6.0, 3.0)), "Commit Stage 2 at (6,3)")
	assert_true(ic.current_orders.get_phase2(1) != null, "Stage 2 committed at (6,3)")
	assert_true(ic.begin_drag_at(Vector2(6.0, 3.0), false), "Grab p2_dest")
	assert_true(ic.update_drag_at(Vector2(4.48, 3.0)), "Drag p2_dest back to origin cell")
	assert_eq(str(previews[previews.size() - 1].get("kind", "")), "cancel", "Dragging p2_dest back to origin previews cancel")
	assert_true(ic.end_drag_at(Vector2(4.48, 3.0)), "Release cancels existing Stage 2")
	assert_true(ic.current_orders.get_phase2(1) == null, "Existing Stage 2 removed via drag back")

	ic.clear_selected_player_orders()
	assert_true(ic.begin_drag_at(Vector2(3.0, 3.0), true), "RMB drag on player 1")
	assert_true(ic.update_drag_at(Vector2(5.0, 3.0)), "Drag Stage 2 to (5,3)")
	assert_true(ic.end_drag_at(Vector2(5.0, 3.0)), "Commit Stage 2 at (5,3)")
	assert_true(ic.current_orders.get_phase2(1) != null, "Stage 2 present before short RMB click")
	assert_true(ic.begin_drag_at(Vector2(5.0, 3.0), true), "Short RMB click on p2_dest")
	assert_true(ic.end_drag_at(Vector2(5.0, 3.0)), "Release short RMB click on p2_dest")
	assert_true(ic.current_orders.get_phase2(1) == null, "Short RMB click on p2_dest removes Stage 2")

	# 3. 1 action per phase (max 2 actions per turn): Move + Ball Action in SAME phase is forbidden
	var bad_p1_mp: TurnOrdersScript = TurnOrdersScript.new()
	bad_p1_mp.team_id = SimConstantsScript.TeamSide.LEFT
	var po1_mp: PhaseOrderScript = PhaseOrderScript.new()
	po1_mp.waypoints = [Vector2(17.0, 6.0)]
	po1_mp.action_type = SimConstantsScript.ActionType.PASS_LOW
	po1_mp.action_target = Vector2(15.0, 6.0)
	po1_mp.target_player_id = 4
	bad_p1_mp.set_phase1(5, po1_mp)
	assert_true(CoreSimScript.validate_turn_orders(state, bad_p1_mp).has_error_code(CoreSimScript.ERR_MAX_TWO_ACTIONS_PER_TURN), "CoreSim rejects Move P1 + Pass P1")

	var bad_p1_ms: TurnOrdersScript = TurnOrdersScript.new()
	bad_p1_ms.team_id = SimConstantsScript.TeamSide.LEFT
	var po1_ms: PhaseOrderScript = PhaseOrderScript.new()
	po1_ms.waypoints = [Vector2(17.0, 6.0)]
	po1_ms.action_type = SimConstantsScript.ActionType.SHOOT
	po1_ms.action_target = Vector2(22.5, 6.0)
	bad_p1_ms.set_phase1(5, po1_ms)
	assert_true(CoreSimScript.validate_turn_orders(state, bad_p1_ms).has_error_code(CoreSimScript.ERR_MAX_TWO_ACTIONS_PER_TURN), "CoreSim rejects Move P1 + Shoot P1")

	var bad_p2_mp: TurnOrdersScript = TurnOrdersScript.new()
	bad_p2_mp.team_id = SimConstantsScript.TeamSide.LEFT
	var po2_mp: PhaseOrderScript = PhaseOrderScript.new()
	po2_mp.waypoints = [Vector2(16.0, 6.0)]
	po2_mp.action_type = SimConstantsScript.ActionType.PASS_LOW
	po2_mp.action_target = Vector2(15.0, 6.0)
	po2_mp.target_player_id = 4
	bad_p2_mp.set_phase2(5, po2_mp)
	assert_true(CoreSimScript.validate_turn_orders(state, bad_p2_mp).has_error_code(CoreSimScript.ERR_MAX_TWO_ACTIONS_PER_TURN), "CoreSim rejects Move P2 + Pass P2 (even without P1 move)")

	var bad_p2_ms: TurnOrdersScript = TurnOrdersScript.new()
	bad_p2_ms.team_id = SimConstantsScript.TeamSide.LEFT
	var po2_ms: PhaseOrderScript = PhaseOrderScript.new()
	po2_ms.waypoints = [Vector2(16.0, 6.0)]
	po2_ms.action_type = SimConstantsScript.ActionType.SHOOT
	po2_ms.action_target = Vector2(22.5, 6.0)
	bad_p2_ms.set_phase2(5, po2_ms)
	assert_true(CoreSimScript.validate_turn_orders(state, bad_p2_ms).has_error_code(CoreSimScript.ERR_MAX_TWO_ACTIONS_PER_TURN), "CoreSim rejects Move P2 + Shoot P2 (even without P1 move)")

	# Valid 2-action combo: Move P1 + Shoot P2 (no P2 move)
	var ok_2act: TurnOrdersScript = TurnOrdersScript.new()
	ok_2act.team_id = SimConstantsScript.TeamSide.LEFT
	var po1_only: PhaseOrderScript = PhaseOrderScript.new()
	po1_only.waypoints = [Vector2(17.0, 6.0)]
	ok_2act.set_phase1(5, po1_only)
	var po2_s: PhaseOrderScript = PhaseOrderScript.new()
	po2_s.action_type = SimConstantsScript.ActionType.SHOOT
	po2_s.action_target = Vector2(22.5, 6.0)
	ok_2act.set_phase2(5, po2_s)
	assert_true(CoreSimScript.validate_turn_orders(state, ok_2act).is_valid, "Move P1 + Shoot P2 (2 actions) remains valid")

	# Interactive handles & auto-cancel rules:
	# (a) No ball handles exposed; single click-and-drag ALWAYS moves.
	# RMB double-click directly on p1_dest keeps Stage 1 and starts Stage 2 pass from end1 (17,6) with yellow dashed arrow.
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	assert_true(ic.begin_drag_at(Vector2(18.0, 6.0), false), "Carrier 5 P1 move before double-click passes")
	assert_true(ic.update_drag_at(Vector2(17.0, 6.0)), "Drag carrier 5 to (17,6)")
	assert_true(ic.end_drag_at(Vector2(17.0, 6.0)), "Commit carrier 5 P1 move")
	for hb: Dictionary in ic.get_interactive_handles():
		var hbk: String = str(hb.get("kind", ""))
		assert_true(hbk != "ball_handle" and hbk != "ball_tip", "No pass handle '%s' exposed after P1 move" % hbk)

	# Simulate real RMB double-click sequence on p1_dest (17,6): Click 1 must NOT delete Stage 1!
	assert_true(ic.begin_drag_at(Vector2(17.0, 6.0), true), "RMB double-click press 1 on p1_dest (17,6)")
	assert_true(ic.end_drag_at(Vector2(17.0, 6.0)), "RMB double-click release 1 on p1_dest (17,6)")
	assert_true(ic.current_orders.get_phase1(5) != null and ic.current_orders.get_phase1(5).waypoints == [Vector2(17.0, 6.0)], "Short RMB click on p1_dest preserves Stage 1 move")
	previews.clear()
	assert_true(ic.handle_double_click_at(Vector2(17.0, 6.0), null, null, true), "RMB double-click starts Stage 2 pass from end1 (17,6)")
	assert_eq(previews[previews.size() - 1].get("from_pos", Vector2.ZERO), Vector2(17.0, 6.0), "Stage 2 pass originates from end1 (17,6), not (18,6)")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Aim P2 pass at teammate 4")
	var p2_dash0: MeshInstance3D = inst.tactical_overlays.find_child("DragPreviewArrow_D0", true, false) as MeshInstance3D
	assert_true(p2_dash0 != null, "Stage 2 RMB double-click preview renders dashed arrow")
	if p2_dash0 != null:
		var p2_mat: StandardMaterial3D = p2_dash0.material_override as StandardMaterial3D
		assert_true(p2_mat != null and p2_mat.albedo_color.r > 0.9 and p2_mat.albedo_color.g > 0.75 and p2_mat.albedo_color.b < 0.35, "Stage 2 pass preview arrow is yellow")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Release P2 pass")
	assert_true(not ic.pass_aim_armed, "Pass mode is disarmed after committing Stage 2 pass")
	assert_true(ic.current_orders.get_phase1(5).has_movement() and not ic.current_orders.get_phase1(5).has_ball_action(), "P2 double-click pass preserves P1 movement")
	assert_true(ic.current_orders.get_phase2(5) != null and not ic.current_orders.get_phase2(5).has_movement() and ic.current_orders.get_phase2(5).action_type == SimConstantsScript.ActionType.PASS_LOW, "P2 double-click commits Phase 2 pass with empty P2 waypoints")
	var p2_act_dash0: MeshInstance3D = inst.tactical_overlays.find_child("P2Act_5_D0", true, false) as MeshInstance3D
	assert_true(p2_act_dash0 != null, "Committed Stage 2 pass renders dashed arrow")
	if p2_act_dash0 != null:
		var p2_act_mat: StandardMaterial3D = p2_act_dash0.material_override as StandardMaterial3D
		assert_true(p2_act_mat != null and p2_act_mat.albedo_color.r > 0.9 and p2_act_mat.albedo_color.g > 0.75 and p2_act_mat.albedo_color.b < 0.35, "Committed Stage 2 pass arrow is yellow")

	# LMB double-click pass cancels prior P1 move AND stale P2 order
	assert_true(ic.handle_double_click_at(Vector2(18.0, 6.0), null, null, false), "LMB double-click pass when P1 move + P2 order exist")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Aim P1 pass at teammate 4")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Release P1 pass")
	assert_true(ic.current_orders.get_phase1(5).waypoints.is_empty() and ic.current_orders.get_phase1(5).action_type == SimConstantsScript.ActionType.PASS_LOW, "LMB double-click pass cancels prior P1 movement")
	assert_true(ic.current_orders.get_phase2(5) == null, "Canceling P1 movement clears stale P2 order")

	# handle_primary_click pass also cancels existing P1 move
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	assert_true(ic.begin_drag_at(Vector2(18.0, 6.0), false), "Carrier 5 P1 move before click pass")
	assert_true(ic.update_drag_at(Vector2(17.0, 6.0)), "Drag carrier 5 to (17,6)")
	assert_true(ic.end_drag_at(Vector2(17.0, 6.0)), "Commit carrier 5 P1 move")
	ic.select_player(5)
	ic.handle_primary_click(Vector2(15.0, 6.0), state.get_player(4))
	assert_true(ic.current_orders.get_phase1(5).waypoints.is_empty() and ic.current_orders.get_phase1(5).action_type == SimConstantsScript.ActionType.PASS_LOW, "handle_primary_click pass cancels prior P1 movement")

	# (b) RMB double-click when only P2 move exists replaces P2 move with P2 pass from origin (18,6)
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	assert_true(ic.begin_drag_at(Vector2(18.0, 6.0), true), "Carrier 5 P2-only move")
	assert_true(ic.update_drag_at(Vector2(16.0, 6.0)), "Drag carrier 5 P2 to (16,6)")
	assert_true(ic.end_drag_at(Vector2(16.0, 6.0)), "Commit carrier 5 P2-only move")
	assert_true(ic.handle_double_click_at(Vector2(10.0, 4.0), null, null, true), "RMB double-click over P2-only move")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Drag RMB pass to teammate 4")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Release commits Stage 2 pass")
	var p2_replaced: PhaseOrderScript = ic.current_orders.get_phase2(5)
	assert_true(p2_replaced != null and p2_replaced.waypoints.is_empty() and p2_replaced.action_type == SimConstantsScript.ActionType.PASS_LOW, "RMB double-click replaces existing P2 movement with P2 pass")

	# 4. Pass distance limit (POT) in CoreSim + live drag clamping & F expansion
	var bad_gpass: TurnOrdersScript = TurnOrdersScript.new()
	bad_gpass.team_id = SimConstantsScript.TeamSide.LEFT
	var po_gp: PhaseOrderScript = PhaseOrderScript.new()
	po_gp.action_type = SimConstantsScript.ActionType.PASS_LOW
	po_gp.action_target = Vector2(7.0, 6.0) # dist = 11.0 > 8.4 (POT=8)
	bad_gpass.set_phase1(5, po_gp)
	assert_true(CoreSimScript.validate_turn_orders(state, bad_gpass).has_error_code(CoreSimScript.ERR_PASS_RANGE_EXCEEDED), "CoreSim rejects ground pass exceeding POT limit")

	var bad_hpass: TurnOrdersScript = TurnOrdersScript.new()
	bad_hpass.team_id = SimConstantsScript.TeamSide.LEFT
	var po_hp: PhaseOrderScript = PhaseOrderScript.new()
	po_hp.action_type = SimConstantsScript.ActionType.PASS_HIGH
	po_hp.action_target = Vector2(4.0, 6.0) # dist = 14.0 > 11.8 (POT=8)
	bad_hpass.set_phase1(5, po_hp)
	assert_true(CoreSimScript.validate_turn_orders(state, bad_hpass).has_error_code(CoreSimScript.ERR_PASS_RANGE_EXCEEDED), "CoreSim rejects high pass exceeding POT limit")

	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	previews.clear()
	assert_true(ic.handle_double_click_at(Vector2(18.0, 6.0), null, null, false), "LMB double-click pass on carrier 5")
	assert_true(ic.update_drag_at(Vector2(2.0, 6.0)), "Drag far past ground max range (8.4)")
	var prev_low: Dictionary = previews[previews.size() - 1]
	assert_true(bool(prev_low.get("clamped", false)), "Ground pass preview clamped at POT max range")
	assert_true((prev_low.get("to_pos", Vector2.ZERO) as Vector2).distance_to(Vector2(18.0, 6.0)) <= 8.4 + 1e-4, "Clamped ground pass stays <= 8.4")
	ic.toggle_pass_height()
	var prev_high: Dictionary = previews[previews.size() - 1]
	assert_true(bool(prev_high.get("is_high_pass", false)), "F toggles live to high pass")
	assert_true((prev_high.get("to_pos", Vector2.ZERO) as Vector2).distance_to(Vector2(18.0, 6.0)) > 8.4, "High pass expands reachable max range to 11.8")
	assert_true(ic.end_drag_at(Vector2(2.0, 6.0)), "Release clamped high pass")
	assert_true(CoreSimScript.validate_turn_orders(state, ic.current_orders).is_valid, "Clamped pass passes CoreSim validation")

	# 5. Explicit reachable grid squares in TacticalOverlays (idle mov tiles, drag mov tiles, drag pass tiles)
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	ic.select_player(1)
	var ov_data: Dictionary = inst.tactical_overlays.get_last_overlay_data()
	assert_true(int(ov_data.get("reachable_mov_tiles_count", 0)) > 0, "Selected athlete renders explicit reachable movement tiles")
	var layer3: Node3D = inst.tactical_overlays.get_layer_node(3)
	assert_true(layer3.find_child("MovRangeTiles_Fill", true, false) != null, "MovRangeTiles_Fill batched mesh built")
	assert_true(layer3.find_child("MovRangeTiles_Border", true, false) != null, "MovRangeTiles_Border batched mesh built")
	assert_true(layer3.find_child("MovRange_1", true, false) == null, "Old circle MovRange ring removed")

	assert_true(ic.handle_double_click_at(Vector2(18.0, 6.0), null, null, false), "Double-click pass to verify pass tiles")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Update ball drag")
	assert_true(inst.tactical_overlays.get_last_drag_preview_tiles_count() > 0, "Ball drag renders explicit reachable pass tiles")
	assert_true(inst.tactical_overlays.find_child("DragPassTiles_Fill", true, false) != null, "DragPassTiles_Fill present during ball drag")
	ic.cancel_drag()

	# 6. Changing/canceling Stage 1 automatically invalidates/clears dependent Stage 2 pass (own or chained)
	# (a) Stage 2 pass set first (no Stage 1 move) -> dragging Stage 1 move clears Stage 2 pass
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	assert_true(ic.handle_double_click_at(Vector2(10.0, 4.0), null, null, true), "RMB double-click starts Stage 2 pass")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Drag Stage 2 pass to teammate 4")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Commit Stage 2 pass on carrier 5")
	assert_true(ic.current_orders.get_phase2(5) != null and ic.current_orders.get_phase2(5).has_ball_action(), "Carrier 5 has Stage 2 pass")
	assert_true(ic.begin_drag_at(Vector2(18.0, 6.0), false), "Grab carrier 5 for Stage 1 movement")
	assert_true(ic.update_drag_at(Vector2(17.0, 6.0)), "Drag carrier 5 Stage 1 to (17,6)")
	assert_true(ic.end_drag_at(Vector2(17.0, 6.0)), "Commit carrier 5 Stage 1 move")
	assert_true(ic.current_orders.get_phase2(5) == null, "Moving in Stage 1 automatically clears prior Stage 2 pass")

	# (b) Stage 1 move + Stage 2 pass -> updating OR canceling Stage 1 move (drag back) clears Stage 2 pass
	assert_true(ic.handle_double_click_at(Vector2(10.0, 4.0), null, null, true), "RMB double-click commits Stage 2 pass from (17,6)")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Drag Stage 2 pass to teammate 4")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Commit Stage 2 pass")
	assert_true(ic.current_orders.get_phase2(5) != null, "Stage 2 pass present before Stage 1 re-edit")
	assert_true(ic.begin_drag_at(Vector2(17.0, 6.0), false), "Grab p1_dest at (17,6) to update Stage 1")
	assert_true(ic.update_drag_at(Vector2(16.0, 6.0)), "Drag p1_dest to (16,6)")
	assert_true(ic.end_drag_at(Vector2(16.0, 6.0)), "Commit updated Stage 1 move")
	assert_true(ic.current_orders.get_phase2(5) == null, "Updating Stage 1 move clears Stage 2 pass anchored to old end1")

	assert_true(ic.handle_double_click_at(Vector2(10.0, 4.0), null, null, true), "Re-add Stage 2 pass from (16,6)")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Aim Stage 2 pass")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Commit Stage 2 pass")
	assert_true(ic.begin_drag_at(Vector2(16.0, 6.0), false), "Grab p1_dest at (16,6) to cancel via drag back")
	assert_true(ic.update_drag_at(Vector2(18.0, 6.0)), "Drag p1_dest back to origin (18,6)")
	assert_true(ic.end_drag_at(Vector2(18.0, 6.0)), "Release cancels Stage 1 move")
	assert_true(ic.current_orders.get_phase1(5) == null and ic.current_orders.get_phase2(5) == null, "Canceling Stage 1 move by dragging back clears Stage 2 pass")

	# (c) Stage 1 pass + chained Stage 2 pass on receiver 4 -> moving carrier 5 OR receiver 4 in Stage 1 clears receiver 4's chained Stage 2 pass
	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	assert_true(ic.handle_double_click_at(Vector2(18.0, 6.0), null, null, false), "LMB double-click pass carrier 5 -> 4")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Pass to teammate 4")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Commit Stage 1 pass to teammate 4")
	assert_true(ic.handle_double_click_at(Vector2(15.0, 6.0), null, null, true), "RMB double-click chained pass on receiver 4")
	assert_true(ic.update_drag_at(Vector2(12.0, 6.0)), "Aim chained Stage 2 pass")
	assert_true(ic.end_drag_at(Vector2(12.0, 6.0)), "Commit chained Stage 2 pass on receiver 4")
	assert_true(ic.current_orders.get_phase2(4) != null and ic.current_orders.get_phase2(4).has_ball_action(), "Receiver 4 has chained Stage 2 pass")

	assert_true(ic.begin_drag_at(Vector2(18.0, 6.0), false), "Grab carrier 5 to move in Stage 1 instead of passing")
	assert_true(ic.update_drag_at(Vector2(17.0, 6.0)), "Drag carrier 5 to (17,6)")
	assert_true(ic.end_drag_at(Vector2(17.0, 6.0)), "Commit carrier 5 Stage 1 move")
	assert_true(ic.current_orders.get_phase2(4) == null, "Replacing carrier 5 Stage 1 pass with movement clears receiver 4's orphaned chained Stage 2 pass")

	ic.bind_match_state(state, SimConstantsScript.TeamSide.LEFT)
	assert_true(ic.handle_double_click_at(Vector2(18.0, 6.0), null, null, false), "Re-pass carrier 5 -> receiver 4")
	assert_true(ic.update_drag_at(Vector2(15.0, 6.0)), "Aim at receiver 4")
	assert_true(ic.end_drag_at(Vector2(15.0, 6.0)), "Commit Stage 1 pass")
	assert_true(ic.handle_double_click_at(Vector2(15.0, 6.0), null, null, true), "RMB double-click chained pass on receiver 4 again")
	assert_true(ic.update_drag_at(Vector2(12.0, 6.0)), "Aim chained Stage 2 pass")
	assert_true(ic.end_drag_at(Vector2(12.0, 6.0)), "Commit chained Stage 2 pass on receiver 4")
	assert_true(ic.begin_drag_at(Vector2(15.0, 6.0), false), "Grab receiver 4 to move in Stage 1")
	assert_true(ic.update_drag_at(Vector2(13.0, 6.0)), "Drag receiver 4 Stage 1 move to (13,6)")
	assert_true(ic.end_drag_at(Vector2(13.0, 6.0)), "Commit receiver 4 Stage 1 move")
	assert_true(ic.current_orders.get_phase2(4) == null, "Moving receiver 4 in Stage 1 clears receiver 4's chained Stage 2 pass")

	inst.free()


func test_audio_settings_tab_persistence_and_1280x720_hud_bounds() -> void:
	# 1. TacticalAudio volume categories & persistence round-trip
	var tmp_cfg_path: String = "user://test_audio_settings_tmp.cfg"
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_cfg_path)
	if FileAccess.file_exists(abs_tmp):
		DirAccess.remove_absolute(abs_tmp)

	var audio: TacticalAudioScript = TacticalAudioScript.new()
	audio.build_audio_bank()
	audio.apply_audio_settings({
		"muted": false,
		"master": 0.5,
		"sfx": 0.8,
		"crowd": 0.25,
		"ui_alerts": 0.6,
	}, false)
	assert_approx(audio.get_effective_cue_linear(TacticalAudioScript.CUE_BALL_TOUCH), 0.4, "SFX effective linear = master * sfx")
	assert_approx(audio.get_effective_cue_linear(TacticalAudioScript.CUE_GOAL_CHEER), 0.125, "Crowd effective linear = master * crowd")
	assert_approx(audio.get_effective_cue_linear(TacticalAudioScript.CUE_WHISTLE), 0.3, "UI Alerts effective linear = master * ui_alerts")
	assert_true(audio.save_settings(tmp_cfg_path), "Saves audio settings to temporary ConfigFile")

	var audio_reloaded: TacticalAudioScript = TacticalAudioScript.new()
	audio_reloaded.build_audio_bank()
	assert_true(audio_reloaded.load_settings(tmp_cfg_path), "Loads audio settings from temporary ConfigFile")
	var loaded_cfg: Dictionary = audio_reloaded.get_audio_settings()
	assert_approx(float(loaded_cfg["master"]), 0.5, "Reloaded master volume")
	assert_approx(float(loaded_cfg["sfx"]), 0.8, "Reloaded sfx volume")
	assert_approx(float(loaded_cfg["crowd"]), 0.25, "Reloaded crowd volume")
	assert_approx(float(loaded_cfg["ui_alerts"]), 0.6, "Reloaded ui_alerts volume")

	audio.set_muted(true)
	assert_approx(audio.get_effective_cue_linear(TacticalAudioScript.CUE_BALL_TOUCH), 0.0, "Muted returns 0 effective linear gain")
	assert_true(not audio.play_cue(TacticalAudioScript.CUE_WHISTLE), "Muted suppresses playback")
	audio.free()
	audio_reloaded.free()
	if FileAccess.file_exists(abs_tmp):
		DirAccess.remove_absolute(abs_tmp)

	# 2. MainMenu "Configurações" tab & GreyboxMatch 1280x720 bounds + in-match audio modal
	var packed: PackedScene = ResourceLoader.load("res://client/greybox_match.tscn") as PackedScene
	var inst: GreyboxMatchScript = packed.instantiate() as GreyboxMatchScript
	inst._build_nodes()
	inst._start_local_sandbox_match()
	inst.show_main_menu()

	assert_eq(inst.main_menu.get_active_tab(), "play", "MainMenu starts on 'Jogar' tab")
	inst.main_menu.select_tab("settings")
	assert_eq(inst.main_menu.get_active_tab(), "settings", "MainMenu switches to 'Configurações' tab")
	var menu_card: PanelContainer = inst.main_menu.find_child("MenuCard", true, false) as PanelContainer
	assert_true(menu_card != null, "MenuCard exists")
	var menu_card_min: Vector2 = menu_card.get_combined_minimum_size()
	assert_true(menu_card_min.x <= 640.0 and menu_card_min.y <= 690.0, "MainMenu settings tab fits within 1280x720 (min=%s)" % str(menu_card_min))
	inst.main_menu.select_tab("play")
	var play_card_min: Vector2 = menu_card.get_combined_minimum_size()
	assert_true(play_card_min.x <= 640.0 and play_card_min.y <= 690.0, "MainMenu play tab fits within 1280x720 (min=%s)" % str(play_card_min))

	var settings_panel := inst.main_menu.get_audio_settings_panel()
	settings_panel.bind_audio(inst.tactical_audio, false)
	var master_slider: HSlider = settings_panel.find_child("MasterVolumeSlider", true, false) as HSlider
	var mute_cb: CheckBox = settings_panel.find_child("MuteCheckBox", true, false) as CheckBox
	assert_true(master_slider != null and mute_cb != null, "Audio settings controls exist in MainMenu")
	master_slider.value = 40.0
	master_slider.value_changed.emit(40.0)
	assert_approx(float(inst.tactical_audio.get_audio_settings()["master"]), 0.40, "Slider updates TacticalAudio master volume")
	mute_cb.button_pressed = true
	assert_true(inst.tactical_audio.is_muted(), "Mute checkbox mutes TacticalAudio")
	inst.tactical_audio.reset_audio_settings(false)

	# Enter Bot Match with long opponent name ("Defensivo Contra-Ataque Club") and test 1280x720 bounds
	assert_true(inst.start_bot_match(BotBaseScript.PROFILE_DEFENSIVE_COUNTER), "Start bot match for HUD bounds verification")
	var sb_panel: PanelContainer = inst.match_hud.find_child("ScoreboardPanel", true, false) as PanelContainer
	assert_true(sb_panel != null, "ScoreboardPanel exists")
	assert_eq(sb_panel.grow_horizontal, Control.GROW_DIRECTION_BEGIN, "ScoreboardPanel grows left from right edge")
	var sb_min: Vector2 = sb_panel.get_combined_minimum_size()
	assert_true(sb_min.x <= 460.0, "ScoreboardPanel min width <= 460 (got %.1f)" % sb_min.x)
	assert_true(sb_panel.offset_right <= -14.0, "ScoreboardPanel right offset stays inside 1280px")

	var action_bar: PanelContainer = inst.find_child("ActionBarPanel", true, false) as PanelContainer
	assert_true(action_bar != null, "ActionBarPanel exists")
	var ab_min: Vector2 = action_bar.get_combined_minimum_size()
	assert_true(ab_min.x <= 1252.0, "ActionBarPanel fits inside 1280px viewport (got %.1f)" % ab_min.x)

	var pass_cfg: PanelContainer = inst.find_child("PassConfigPanel", true, false) as PanelContainer
	assert_true(pass_cfg != null, "PassConfigPanel exists")
	var pc_min: Vector2 = pass_cfg.get_combined_minimum_size()
	assert_true(pc_min.x <= 720.0, "PassConfigPanel min width <= 720px (got %.1f)" % pc_min.x)

	assert_true(inst.status_label.position.x + inst.status_label.size.x <= 810.0, "StatusLabel does not overlap ScoreboardPanel (right=%.1f)" % (inst.status_label.position.x + inst.status_label.size.x))

	var sb_toolbar: HBoxContainer = inst.find_child("SandboxToolbar", true, false) as HBoxContainer
	assert_true(sb_toolbar != null, "SandboxToolbar exists")
	assert_true(sb_toolbar.position.x + sb_toolbar.get_combined_minimum_size().x <= 810.0, "SandboxToolbar stays clear of ScoreboardPanel (right=%.1f)" % (sb_toolbar.position.x + sb_toolbar.get_combined_minimum_size().x))

	# In-match audio settings modal disables input while open and restores on close
	inst.toggle_audio_settings_modal()
	var modal: PanelContainer = inst.find_child("AudioSettingsModal", true, false) as PanelContainer
	assert_true(modal != null and modal.visible, "AudioSettingsModal opens mid-match")
	assert_true(not inst.input_controller.input_enabled, "Input disabled while audio modal open")
	inst.close_audio_settings_modal()
	assert_true(not modal.visible and inst.input_controller.input_enabled, "Closing audio modal restores match input")

	inst.free()
