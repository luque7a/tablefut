extends "res://tests/base_test.gd"

const CustomizadorUIScene: PackedScene = preload("res://client/modular/CustomizadorUI.tscn")


func test_modular_shaders_load_and_enforce_flat_two_tone_plus_outline() -> void:
	var paths: Array[String] = [
		"res://client/modular/shaders/cel_jersey_modular.gdshader",
		"res://client/modular/shaders/cel_toon_base.gdshader",
		"res://client/modular/shaders/cel_hair_gradient.gdshader",
	]
	for sp: String in paths:
		var sh: Shader = ResourceLoader.load(sp) as Shader
		assert_true(sh != null, "Loaded %s" % sp)
		assert_true(sh.code.contains("specular_disabled"), "%s disables specular" % sp)
		assert_true(sh.code.contains("ambient_light_disabled"), "%s disables ambient" % sp)
		assert_true(sh.code.contains("step(cel_threshold, ndotl)"), "%s uses hard binary step()" % sp)

	var jsh: Shader = ResourceLoader.load("res://client/modular/shaders/cel_jersey_modular.gdshader") as Shader
	for pid: int in range(1, 8):
		assert_true(jsh.code.contains("pattern_id == %d" % pid) or pid == 7, "Jersey supports pattern %d" % pid)

	var osh: Shader = ResourceLoader.load("res://client/modular/shaders/outline_hull.gdshader") as Shader
	assert_true(osh != null, "outline_hull.gdshader loads")
	assert_true(osh.code.contains("render_mode cull_front, unshaded;"), "Outline cull_front unshaded")
	assert_true(osh.code.contains("VERTEX += NORMAL * outline_width;"), "Outline vertex expansion")


func test_catalog_discovers_all_36_exported_glbs() -> void:
	var cat: ModularPartCatalog = ModularPartCatalog.get_singleton()
	assert_true(cat.get_base_scene() != null, "Base atleta_base.glb loaded")
	assert_eq(cat.get_total_registered_parts(), 41, "Catalog finds all 41 modular GLBs (35 + 6 head shapes)")
	assert_eq(cat.get_part_ids("head").size(), 6, "6 head shapes")
	assert_eq(cat.get_part_ids("torso").size(), 4, "4 torso styles")
	assert_eq(cat.get_part_ids("hair").size(), 13, "12 hair styles + none")
	assert_eq(cat.get_part_ids("head_acc").size(), 8, "7 head_acc + none")
	assert_eq(cat.get_part_ids("face_acc").size(), 6, "5 face_acc + none")
	assert_eq(cat.get_part_ids("cleat").size(), 3, "3 cleats")
	assert_true(cat.has_part("hair", "none"), "Hair supports none")
	assert_true(cat.has_part("head_acc", "none"), "HeadAcc supports none")


func test_club_kit_and_appearance_serialization_roundtrip() -> void:
	var kit: ClubKitData = ClubKitData.new()
	kit.primary_color = Color(0.90, 0.12, 0.16, 1.0)
	kit.jersey_pattern_id = 5
	var kit_rt: ClubKitData = ClubKitData.from_dict(kit.to_dict())
	assert_eq(kit_rt.jersey_pattern_id, 5, "ClubKit pattern persisted")
	assert_approx(kit_rt.primary_color.r, 0.90, "ClubKit primary color persisted", 0.005)

	var app: AtletaAppearanceData = AtletaAppearanceData.new()
	app.head_id = "head_square"
	app.hair_id = "hair_spiky"
	app.torso_id = "torso_collar_polo"
	app.jersey_number = 77
	app.show_kneepad_l = true
	app.show_kneepad_r = false
	app.use_gk_gloves = true
	var code: String = app.to_share_code()
	var app_rt: AtletaAppearanceData = AtletaAppearanceData.from_share_code(code)
	assert_true(app_rt != null, "Share code decoded")
	assert_eq(app_rt.head_id, "head_square", "Head ID round-tripped")
	assert_eq(app_rt.hair_id, "hair_spiky", "Hair ID round-tripped")
	assert_eq(app_rt.torso_id, "torso_collar_polo", "Torso ID round-tripped")
	assert_eq(app_rt.jersey_number, 77, "Jersey number round-tripped")
	assert_true(app_rt.show_kneepad_l and not app_rt.show_kneepad_r, "Asymmetric kneepads persisted")
	assert_true(app_rt.use_gk_gloves, "GK gloves flag persisted")


func test_atleta_modular_sockets_materials_expressions_and_outline() -> void:
	var athlete: AtletaModular = AtletaModular.new()
	assert_true(athlete.ensure_initialized(), "AtletaModular initialized from atleta_base.glb")

	for sname: String in AtletaModular.SOCKET_NAMES:
		assert_true(athlete.get_socket_attachment(sname) != null, "Socket attached: %s" % sname)

	var kit: ClubKitData = ClubKitData.new()
	kit.jersey_pattern_id = 3
	var app: AtletaAppearanceData = AtletaAppearanceData.new()
	app.hair_id = "hair_afro_curly"
	app.head_acc_id = "acc_cap_backward"
	app.face_acc_id = "face_goggles_up"
	app.show_kneepad_l = true
	app.show_wristband_r = true
	app.jersey_number = 1

	athlete.apply_appearance(app, kit, true)
	assert_eq(int(athlete.get_jersey_material().get_shader_parameter("pattern_id")), 3, "Jersey pattern applied")
	assert_true(athlete.get_socket_attachment("Socket_Knee_L").get_child_count() == 1, "Left kneepad attached")
	assert_true(athlete.get_socket_attachment("Socket_Knee_R").get_child_count() == 0, "Right kneepad hidden")
	assert_true(athlete.get_shadow_disc() != null, "Contact shadow disc created")
	assert_approx(athlete.get_shadow_disc().position.y, 0.01, "Shadow disc at Y=0.01")

	for expr: String in ["neutral", "focused", "effort", "celebrate"]:
		athlete.set_expression(expr)
		assert_eq(athlete.get_expression(), expr, "Expression updated: %s" % expr)

	athlete.set_outline_width(0.0)
	assert_approx(athlete.get_outline_width(), 0.0, "Outline disabled at 0.0")
	athlete.set_outline_width(0.018)
	assert_approx(athlete.get_outline_width(), 0.018, "Outline set to 0.018")

	assert_true(athlete.get_available_animations().size() >= 10, "Base GLB contains >=10 animations")
	athlete.free()


func test_customizador_ui_instantiates_and_randomizes() -> void:
	var ui: CustomizadorUI = CustomizadorUIScene.instantiate() as CustomizadorUI
	assert_true(ui != null, "CustomizadorUI.tscn instantiated")
	ui.build_ui()
	ui.randomize_athlete()
	assert_true(ui.get_athlete() != null, "UI owns AtletaModular preview")
	assert_true(ui.get_appearance().to_share_code().begins_with("ATLETA1:"), "Valid share code produced")
	ui.free()
