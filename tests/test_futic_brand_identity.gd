extends "res://tests/base_test.gd"

const FuticBrandScript: GDScript = preload("res://client/visuals/futic_brand.gd")
const FuticLogoControlScript: GDScript = preload("res://client/visuals/futic_logo_control.gd")
const MainMenuScript: GDScript = preload("res://client/main_menu.gd")
const PauseMenuScript: GDScript = preload("res://client/pause_menu.gd")
const MultiplayerLobbyScript: GDScript = preload("res://client/multiplayer_lobby.gd")
const CustomizationMenuScript: GDScript = preload("res://client/customization_menu.gd")
const MatchHUDScript: GDScript = preload("res://client/match_hud.gd")
const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")


func test_futic_brand_palette_hex_tokens_and_cached_theme() -> void:
	assert_eq(FuticBrandScript.NIGHT_TURF.to_html(false).to_upper(), "0E2A22", "Gramado noturno #0E2A22")
	assert_eq(FuticBrandScript.CHALK.to_html(false).to_upper(), "F2EFE6", "Cal #F2EFE6")
	assert_eq(FuticBrandScript.PARCHMENT.to_html(false).to_upper(), "E6E1D3", "Parchment #E6E1D3")
	assert_eq(FuticBrandScript.GOLD.to_html(false).to_upper(), "C9A45C", "Ouro #C9A45C")
	assert_eq(FuticBrandScript.BRONZE.to_html(false).to_upper(), "98743A", "Bronze #98743A")
	assert_eq(FuticBrandScript.FIELD.to_html(false).to_upper(), "2F6B52", "Campo #2F6B52")
	assert_eq(FuticBrandScript.ALERT.to_html(false).to_upper(), "A5462F", "Alerta #A5462F")

	var th: Theme = FuticBrandScript.get_theme()
	assert_true(th != null, "FuticBrand.get_theme() builds cached Theme")
	assert_true(th == FuticBrandScript.get_theme(), "FuticBrand theme is cached singleton")


func test_futic_svg_brand_assets_and_logo_control_modes() -> void:
	var svg_paths: Array[String] = [
		"res://client/assets/brand/futic_icon.svg",
		"res://client/assets/brand/futic_logo_symbol.svg",
		"res://client/assets/brand/icon_pass.svg",
		"res://client/assets/brand/icon_shoot.svg",
		"res://client/assets/brand/icon_mark.svg",
		"res://client/assets/brand/icon_end_turn.svg",
	]
	for path: String in svg_paths:
		assert_true(FileAccess.file_exists(path), "SVG asset exists: %s" % path)

	var icon_svg: String = FileAccess.get_file_as_string("res://client/assets/brand/futic_icon.svg")
	assert_true(icon_svg.contains('width="1024"') and icon_svg.contains('height="1024"'), "futic_icon.svg is high-res 1024x1024")
	assert_true(icon_svg.contains("scale(1.4,1.0)") or icon_svg.contains("scale(1.4,1)"), "futic_icon.svg stretches arcs 1.4x horizontally")
	var diam_idx: int = icon_svg.find("#C9A45C")
	var stretch_group_end: int = icon_svg.find("</g>")
	assert_true(diam_idx > stretch_group_end and stretch_group_end > 0, "Gold diamond sits outside horizontal stretch group in futic_icon.svg")

	assert_approx(FuticLogoControlScript.SYMBOL_STRETCH_X, 1.4, "FuticLogoControl stretches arcs 1.4x horizontally")
	var d_poly: PackedVector2Array = FuticLogoControlScript.get_diamond_polygon(Vector2.ZERO, 2.0)
	var min_x: float = d_poly[0].x
	var max_x: float = d_poly[0].x
	var min_y: float = d_poly[0].y
	var max_y: float = d_poly[0].y
	for pt: Vector2 in d_poly:
		min_x = minf(min_x, pt.x)
		max_x = maxf(max_x, pt.x)
		min_y = minf(min_y, pt.y)
		max_y = maxf(max_y, pt.y)
	assert_approx(max_x - min_x, max_y - min_y, "Central gold diamond remains strictly 1:1 unstretched")

	for m: int in [
		FuticLogoControlScript.Mode.SYMBOL,
		FuticLogoControlScript.Mode.WORDMARK,
		FuticLogoControlScript.Mode.LOCKUP_HORIZONTAL,
		FuticLogoControlScript.Mode.LOCKUP_VERTICAL,
		FuticLogoControlScript.Mode.TURN_PATTERN_BG,
	]:
		var ctrl: FuticLogoControlScript = FuticLogoControlScript.new(m, FuticBrandScript.CHALK, FuticBrandScript.GOLD)
		ctrl.size = Vector2(220.0, 100.0)
		assert_eq(ctrl.mode, m, "FuticLogoControl mode %d initialized cleanly" % m)
		ctrl.free()


func test_futic_theme_applied_to_all_screens_preserving_layout_bounds() -> void:
	var mm: MainMenuScript = MainMenuScript.new()
	mm.build_ui()
	assert_true(mm.theme == FuticBrandScript.get_theme(), "MainMenu uses FUTIC theme")
	var title_lbl: Label = mm.find_child("MenuTitleLabel", true, false) as Label
	assert_eq(title_lbl.text, "FUTIC", "MainMenu top bar shows FUTIC brand name")
	var play_btn: Button = mm.find_child("PlayBotButton", true, false) as Button
	assert_eq(play_btn.text, "JOGAR", "Primary Play button uses official JOGAR label")
	mm.free()

	var pm: PauseMenuScript = PauseMenuScript.new()
	pm.build_ui()
	assert_true(pm.theme == FuticBrandScript.get_theme(), "PauseMenu uses FUTIC theme")
	pm.free()

	var lobby: MultiplayerLobbyScript = MultiplayerLobbyScript.new()
	lobby.build_ui()
	assert_true(lobby.theme == FuticBrandScript.get_theme(), "MultiplayerLobby uses FUTIC theme")
	lobby.free()

	var cust: CustomizationMenuScript = CustomizationMenuScript.new()
	cust.build_ui()
	assert_true(cust.theme == FuticBrandScript.get_theme(), "CustomizationMenu uses FUTIC theme")
	var alloc_scroll: ScrollContainer = cust.find_child("AllocatorScroll", true, false) as ScrollContainer
	assert_true(alloc_scroll != null and alloc_scroll.custom_minimum_size.x >= 400.0, "AllocatorScroll min width preserved >= 400")
	assert_true(cust.get_combined_minimum_size().x <= 1260.0, "CustomizationMenu min width <= 1260px")
	cust.free()

	var hud: MatchHUDScript = MatchHUDScript.new()
	hud.build_hud()
	var sb_panel: PanelContainer = hud.find_child("ScoreboardPanel", true, false) as PanelContainer
	assert_true(sb_panel != null and sb_panel.theme == FuticBrandScript.get_theme(), "ScoreboardPanel uses FUTIC theme")
	assert_eq(sb_panel.grow_horizontal, Control.GROW_DIRECTION_BEGIN, "ScoreboardPanel anchor grow preserved")
	assert_true(sb_panel.get_combined_minimum_size().x <= 460.0, "ScoreboardPanel width <= 460px")
	hud.free()


func test_pitch_view_uses_futic_night_turf_and_respects_webgl_budget() -> void:
	var pv: PitchViewScript = PitchViewScript.new()
	pv.build_pitch()
	var w_env: WorldEnvironment = pv.get_node_or_null("DioramaEnvironment") as WorldEnvironment
	assert_true(w_env != null and w_env.environment != null, "WorldEnvironment present")
	assert_eq(w_env.environment.background_color.to_html(false).to_upper(), "0E2A22", "3D diorama background uses Gramado noturno #0E2A22")
	var perf: Dictionary = pv.get_diorama_performance_report()
	assert_true(bool(perf["single_pass_orthogonal_shadow"]), "Single orthogonal shadow preserved")
	assert_true(int(perf["shadow_casting_meshes"]) <= 40, "WebGL shadow budget <= 40 preserved")
	assert_true(not bool(perf["has_physics_3d_nodes"]), "Zero 3D physics nodes")
	pv.free()
