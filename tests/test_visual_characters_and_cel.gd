extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PitchViewScript: GDScript = preload("res://client/pitch_view.gd")
const AthleteMiniatureScene: PackedScene = preload("res://client/visuals/athlete_miniature.tscn")
const AthleteMiniatureScript: GDScript = preload("res://client/athlete_miniature.gd")
const AthleteAppearanceScript: GDScript = preload("res://client/visuals/athlete_appearance.gd")
const AthleteAppearanceManagerScript: GDScript = preload("res://client/visuals/athlete_appearance_manager.gd")
const AthleteAnimMachineScript: GDScript = preload("res://client/athlete_anim_machine.gd")
const CustomizationMenuScript: GDScript = preload("res://client/customization_menu.gd")


func test_cel_shaders_compile_and_enforce_matte_two_tone() -> void:
	var shader_paths: Array[String] = [
		"res://client/shaders/cel_matte_2tone.gdshader",
		"res://client/shaders/cel_hair_gradient.gdshader",
		"res://client/shaders/cel_face_atlas.gdshader",
		"res://client/shaders/cel_uniform.gdshader",
		"res://client/shaders/cel_soccer_ball.gdshader",
		"res://client/shaders/diorama_turf.gdshader",
		"res://client/shaders/diorama_net.gdshader",
	]
	for sp: String in shader_paths:
		var sh: Shader = ResourceLoader.load(sp) as Shader
		assert_true(sh != null, "Shader loads cleanly: %s" % sp)
		var code: String = sh.code
		assert_true(code.contains("specular_disabled"), "%s disables specular (zero vinyl gloss)" % sp)
		assert_true(code.contains("ambient_light_disabled"), "%s disables ambient washout" % sp)
		assert_true(code.contains("LIGHT_IS_DIRECTIONAL"), "%s uses clean directional light() cel path" % sp)
		assert_true(not code.contains("render_mode cull_front"), "%s has no thick outline pass" % sp)

	var hair_sh: Shader = ResourceLoader.load("res://client/shaders/cel_hair_gradient.gdshader") as Shader
	for u_name: String in ["base_color", "tip_color", "gradient_height", "gradient_softness"]:
		assert_true(hair_sh.code.contains(u_name), "Hair shader exposes %s" % u_name)

	var face_sh: Shader = ResourceLoader.load("res://client/shaders/cel_face_atlas.gdshader") as Shader
	for u_name: String in ["expression_id", "face_style", "bandage_mode", "show_blush"]:
		assert_true(face_sh.code.contains(u_name), "Face shader exposes %s" % u_name)

	var uni_sh: Shader = ResourceLoader.load("res://client/shaders/cel_uniform.gdshader") as Shader
	for u_name: String in ["jersey_number", "digits_atlas", "pattern_mode", "number_color"]:
		assert_true(uni_sh.code.contains(u_name), "Uniform shader exposes %s" % u_name)


func test_athlete_modular_scene_proportions_sockets_and_six_archetypes() -> void:
	var expected_numbers: Array[int] = [1, 4, 8, 6, 10, 9]
	var seen_hairs: Dictionary = {}

	for slot: int in range(6):
		var is_gk: bool = (slot == 0)
		var mini: AthleteMiniatureScript = AthleteMiniatureScene.instantiate() as AthleteMiniatureScript
		assert_true(mini != null, "athlete_miniature.tscn instantiates for slot %d" % slot)
		mini.setup(slot, 0, is_gk, slot)
		mini.apply_club_style(Color(0.14, 0.48, 0.92), Color(0.96, 0.97, 0.98), "diagonal_sash")

		# Required modular nodes & legacy rig contracts
		assert_true(mini.get_node_or_null("ContactShadow") != null, "ContactShadow present")
		assert_true(mini.get_node_or_null("AnimationPlayer") != null, "AnimationPlayer present")
		assert_true(mini.get_node_or_null("AppearanceManager") != null, "AppearanceManager present")
		assert_true(mini.get_node_or_null("BodyPivot/LeftLegPivot/LeftKneePad") != null, "LeftKneePad present")
		assert_true(mini.get_node_or_null("BodyPivot/RightLegPivot/RightKneePad") != null, "RightKneePad present")
		assert_true(mini.get_node_or_null("BodyPivot/TorsoPivot/LeftArmPivot/LeftWristband") != null, "LeftWristband present")
		assert_true(mini.get_node_or_null("BodyPivot/TorsoPivot/RightArmPivot/RightWristband") != null, "RightWristband present")
		assert_true(mini.get_node_or_null("BodyPivot/TorsoPivot/HeadPivot/HairSocket") != null, "HairSocket present")
		assert_true(mini.get_node_or_null("BodyPivot/TorsoPivot/HeadPivot/HeadAccessorySocket") != null, "HeadAccessorySocket present")
		assert_true(mini.get_node_or_null("BodyPivot/TorsoPivot/HeadPivot/FaceAccessorySocket") != null, "FaceAccessorySocket present")

		var snap: Dictionary = mini.get_appearance_manager().get_appearance_snapshot()
		assert_eq(int(snap["jersey_number"]), expected_numbers[slot], "Slot %d default jersey number matches archetype" % slot)
		seen_hairs[str(snap["hair_style"])] = true

		if is_gk:
			var lg: Color = snap["left_glove_color"] as Color
			var rg: Color = snap["right_glove_color"] as Color
			assert_true(not lg.is_equal_approx(rg), "Goalkeeper has asymmetric left/right glove colors")

		# Test free socket transforms (offset, rotation, scale)
		mini.apply_appearance({
			"head_accessory": "cap_back",
			"head_acc_offset": Vector3(0.02, 0.05, -0.01),
			"head_acc_rot_deg": Vector3(5.0, 25.0, -8.0),
			"head_acc_scale": Vector3(1.12, 1.12, 1.12),
			"face_accessory": "sport_goggles",
			"face_acc_offset": Vector3(0.01, 0.09, 0.0),
			"face_acc_scale": Vector3(1.05, 1.05, 1.05),
		}, slot)
		var h_sock: Node3D = mini.get_node_or_null("BodyPivot/TorsoPivot/HeadPivot/HeadAccessorySocket") as Node3D
		var f_sock: Node3D = mini.get_node_or_null("BodyPivot/TorsoPivot/HeadPivot/FaceAccessorySocket") as Node3D
		assert_approx(h_sock.position.y, 0.05, "HeadAccessorySocket Y offset applied")
		assert_approx(h_sock.rotation_degrees.y, 25.0, "HeadAccessorySocket Y rotation applied")
		assert_approx(h_sock.scale.x, 1.12, "HeadAccessorySocket scale applied")
		assert_approx(f_sock.position.y, 0.09, "FaceAccessorySocket Y offset applied")

		mini.free()

	assert_eq(seen_hairs.size(), 6, "All 6 distinct blocky hair styles represented in default squad")


func test_facial_expressions_and_animation_player_sync_with_coresim_timings() -> void:
	var mini: AthleteMiniatureScript = AthleteMiniatureScene.instantiate() as AthleteMiniatureScript
	mini.setup(1, 0, true, 0)
	var ap: AnimationPlayer = mini.get_animation_player()
	var am: AthleteAnimMachineScript = mini.get_anim_machine()

	# Verify exact CoreSim timing clip lengths exist in AnimationLibrary
	assert_approx(ap.get_animation("receive_pause_020s").length, 0.20, "Receive pause clip is exact 0.20s")
	assert_approx(ap.get_animation("windup_pass_low").length, 0.28, "Low pass windup clip is exact 0.28s")
	assert_approx(ap.get_animation("windup_shoot").length, 0.35, "Shot windup clip is exact 0.35s")
	assert_approx(ap.get_animation("windup_pass_high").length, 0.50, "High pass windup clip is exact 0.50s")

	# Bind synthetic events for each facial expression & animation state
	var events: Array[Dictionary] = [
		{"type": "windup_started", "time": 0.10, "actor_id": 1, "target_id": -1, "pos": Vector2(5, 6)},
		{"type": "ball_launched", "time": 0.45, "actor_id": 1, "target_id": -1, "pos": Vector2(5, 6)},
		{"type": "slide_tackle_deflection", "time": 1.20, "actor_id": 1, "target_id": -1, "pos": Vector2(8, 6)},
		{"type": "gk_rebound", "time": 2.00, "actor_id": 1, "target_id": -1, "pos": Vector2(1, 7)},
	]
	mini.bind_packet_timeline([], events, "")

	mini.update_animation(0.0, 0.0, false)
	assert_eq(mini.get_expression(), AthleteAppearanceManagerScript.FaceExpression.NEUTRAL, "Idle uses NEUTRAL expression")
	assert_eq(str(ap.assigned_animation), "idle", "Idle clip selected")

	mini.update_animation(0.25, 0.0, true)
	assert_eq(mini.get_expression(), AthleteAppearanceManagerScript.FaceExpression.FOCUSED_WINDUP, "Windup switches to FOCUSED_WINDUP")
	assert_eq(str(ap.assigned_animation), "windup_shoot", "0.35s windup selects windup_shoot")

	mini.update_animation(1.22, 4.0, false)
	assert_eq(mini.get_expression(), AthleteAppearanceManagerScript.FaceExpression.SLIDE_TACKLE, "Slide switches to SLIDE_TACKLE")
	assert_eq(str(ap.assigned_animation), "slide_tackle", "Slide tackle clip selected")

	mini.update_animation(2.05, 0.0, false)
	assert_eq(mini.get_expression(), AthleteAppearanceManagerScript.FaceExpression.GK_SAVE, "GK dive switches to GK_SAVE")
	assert_true(ap.assigned_animation.begins_with("gk_dive_"), "GK dive clip selected")

	mini.set_celebrating_goal(true)
	mini.update_animation(3.0, 0.0, false)
	assert_eq(mini.get_expression(), AthleteAppearanceManagerScript.FaceExpression.GOAL_CELEBRATE, "Goal sets GOAL_CELEBRATE")
	assert_eq(str(ap.assigned_animation), "goal_celebrate", "Goal celebration clip selected")

	# Scrubbing backward deterministically restores FOCUSED_WINDUP
	mini.set_celebrating_goal(false)
	mini.update_animation(0.25, 0.0, true)
	assert_eq(mini.get_expression(), AthleteAppearanceManagerScript.FaceExpression.FOCUSED_WINDUP, "Backward scrub restores FOCUSED_WINDUP")

	mini.free()


func test_appearance_preset_serialization_and_legacy_backwards_compatibility() -> void:
	var menu: CustomizationMenuScript = CustomizationMenuScript.new()
	menu.build_ui()
	menu.set_center_tab(1)

	assert_true(menu.set_player_appearance_field(1, "jersey_number", 77), "Updated jersey number to 77")
	assert_true(menu.set_player_appearance_field(1, "hair_style", "afro"), "Updated hair style to afro")
	assert_true(menu.set_player_appearance_field(1, "hair_base_color", Color(0.10, 0.50, 0.90, 1.0)), "Updated hair base color")
	assert_true(menu.set_player_appearance_field(1, "hair_tip_color", Color(0.20, 0.95, 0.85, 1.0)), "Updated hair tip color")
	assert_true(menu.set_player_appearance_field(1, "head_acc_offset", Vector3(0.0, 0.04, 0.0)), "Updated head socket offset")
	assert_true(menu.set_player_appearance_field(1, "left_knee_pad", true), "Enabled left knee pad")
	assert_true(menu.set_player_appearance_field(1, "bandage_mode", 1), "Enabled nose bandage")

	# Ensure CustomizationMenu layout constraints remain satisfied
	var alloc_scroll: ScrollContainer = menu.find_child("AllocatorScroll", true, false) as ScrollContainer
	assert_true(alloc_scroll != null and alloc_scroll.custom_minimum_size.x >= 400.0, "AllocatorScroll width >= 400px")
	assert_true(menu.get_combined_minimum_size().x <= 1260.0, "CustomizationMenu min width <= 1260px (%s)" % str(menu.get_combined_minimum_size()))

	# Round-trip through JSON & TTS1 share code
	var preset: TeamPresetScript = menu.get_active_preset()
	var code: String = PresetSerializerScript.export_share_code(preset)
	var imp: Dictionary = PresetSerializerScript.import_share_code(code, true)
	assert_true(bool(imp["ok"]), "Share code with appearance round-trips cleanly")
	var dec: TeamPresetScript = imp["preset"] as TeamPresetScript
	var app1: Dictionary = dec.players[1].appearance
	assert_eq(int(app1["jersey_number"]), 77, "Jersey number persisted")
	assert_eq(str(app1["hair_style"]), "afro", "Hair style persisted")
	assert_approx((app1["hair_tip_color"] as Color).g, 0.95, "Hair tip color persisted")
	assert_approx((app1["head_acc_offset"] as Vector3).y, 0.04, "Socket offset Vector3 persisted")
	assert_true(bool(app1["left_knee_pad"]), "Asymmetric knee pad persisted")
	assert_eq(int(app1["bandage_mode"]), 1, "Bandage mode persisted")

	# Legacy preset JSON with NO "appearance" field loads cleanly and resolves defaults
	var legacy_dict: Dictionary = PresetSerializerScript.to_dict(preset)
	for pd: Dictionary in legacy_dict["players"] as Array:
		pd.erase("appearance")
	var legacy_res: Dictionary = PresetSerializerScript.from_json(JSON.stringify(legacy_dict))
	assert_true(bool(legacy_res["ok"]), "Legacy preset without appearance loads cleanly")
	var leg_preset: TeamPresetScript = legacy_res["preset"] as TeamPresetScript
	var resolved_leg: Dictionary = AthleteAppearanceScript.resolve_appearance(leg_preset.players[1].appearance, 1, false)
	assert_eq(int(resolved_leg["jersey_number"]), 4, "Legacy player 1 gets archetype default #4")

	menu.free()


func test_diorama_single_clean_light_and_webgl_shadow_budget() -> void:
	var left: TeamPresetScript = PresetSerializerScript.create_default_preset("CelL", SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = PresetSerializerScript.create_default_preset("CelR", SimConstantsScript.TeamSide.RIGHT)
	var state: MatchStateScript = MatchStateScript.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)

	var pv: PitchViewScript = PitchViewScript.new()
	pv.build_pitch()
	pv.apply_team_presets(left, right)
	pv.sync_from_match_state(state)

	assert_true(pv.get_node_or_null("DioramaFillLight") == null, "Secondary fill light removed for clean 2-tone cel-shading")
	var perf: Dictionary = pv.get_diorama_performance_report()
	assert_true(bool(perf["single_pass_orthogonal_shadow"]), "Exactly 1 orthogonal shadow-casting light")
	assert_true(int(perf["shadow_casting_meshes"]) <= 40, "Shadow casters within WebGL budget (<=40, got %d)" % int(perf["shadow_casting_meshes"]))
	assert_true(not bool(perf["has_physics_3d_nodes"]), "Zero 3D physics nodes")

	var ball_mesh: MeshInstance3D = pv.get_node_or_null("PiecesRoot/Ball/BallVisual/BallMesh") as MeshInstance3D
	assert_true(ball_mesh != null and ball_mesh.material_override is ShaderMaterial, "Ball uses ShaderMaterial")
	var ball_sh: Shader = (ball_mesh.material_override as ShaderMaterial).shader
	assert_true(ball_sh.resource_path.ends_with("cel_soccer_ball.gdshader"), "Ball uses cel_soccer_ball.gdshader")

	pv.free()


func test_procedural_meshes_have_outward_cw_winding() -> void:
	var factory: GDScript = preload("res://client/visuals/athlete_mesh_factory.gd")
	var dummy_mat: StandardMaterial3D = StandardMaterial3D.new()
	var named_meshes: Array[Array] = [
		["ears", factory.get_ears_mesh()],
		["hand", factory.get_hand_mesh()],
		["gk_glove_l", factory.get_gk_glove_mesh(true)],
		["gk_glove_r", factory.get_gk_glove_mesh(false)],
		["knee_pad", factory.get_knee_pad_mesh()],
		["sock", factory.get_sock_mesh()],
		["cleat", factory.get_cleat_mesh()],
	]
	for hs: String in AthleteAppearanceScript.HAIR_STYLES:
		named_meshes.append(["hair_" + hs, factory.get_hair_mesh(hs)])

	var acc_nodes: Array[Node3D] = []
	for ha: String in ["headband", "headband_knot", "cap_back", "visor"]:
		var hn: Node3D = factory.build_head_accessory(ha, dummy_mat)
		acc_nodes.append(hn)
		var mi: MeshInstance3D = hn.get_node_or_null("HeadAccMesh") as MeshInstance3D
		if mi != null and mi.mesh != null:
			named_meshes.append(["head_acc_" + ha, mi.mesh])
	for fa: String in ["sport_goggles", "sunglasses"]:
		var fn: Node3D = factory.build_face_accessory(fa, dummy_mat, dummy_mat)
		acc_nodes.append(fn)
		var fm: MeshInstance3D = fn.get_node_or_null("Frames") as MeshInstance3D
		var lm: MeshInstance3D = fn.get_node_or_null("Lenses") as MeshInstance3D
		if fm != null and fm.mesh != null:
			named_meshes.append(["face_frames_" + fa, fm.mesh])
		if lm != null and lm.mesh != null:
			named_meshes.append(["face_lenses_" + fa, lm.mesh])

	var bad_tris: int = 0
	for entry: Array in named_meshes:
		var mesh_name: String = str(entry[0])
		var mesh: Mesh = entry[1] as Mesh
		assert_true(mesh is ArrayMesh, "%s is ArrayMesh" % mesh_name)
		var am: ArrayMesh = mesh as ArrayMesh
		for s_i: int in range(am.get_surface_count()):
			var arr: Array = am.surface_get_arrays(s_i)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] as PackedVector3Array
			for t: int in range(0, verts.size(), 3):
				var geo_n: Vector3 = (verts[t + 2] - verts[t]).cross(verts[t + 1] - verts[t])
				var avg_n: Vector3 = norms[t] + norms[t + 1] + norms[t + 2]
				if geo_n.length_squared() > 1e-10 and geo_n.dot(avg_n) < -1e-5:
					bad_tris += 1
	assert_eq(bad_tris, 0, "All procedural miniature triangles use outward CW winding for Godot cull_back")

	for n: Node3D in acc_nodes:
		n.free()
