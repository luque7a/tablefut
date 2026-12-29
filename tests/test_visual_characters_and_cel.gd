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
		assert_true(not code.contains("render_mode cull_front"), "%s has no thick outline pass inside base pass" % sp)

	# Hard 2-tone step() cel shading on the 4 athlete shaders
	for asp: String in [
		"res://client/shaders/cel_matte_2tone.gdshader",
		"res://client/shaders/cel_hair_gradient.gdshader",
		"res://client/shaders/cel_face_atlas.gdshader",
		"res://client/shaders/cel_uniform.gdshader",
	]:
		var ash: Shader = ResourceLoader.load(asp) as Shader
		assert_true(ash.code.contains("step(cel_threshold, ndotl)"), "%s uses hard 2-tone step()" % asp)

	# Dedicated inverted-hull outline shader
	var outline_sh: Shader = ResourceLoader.load("res://client/shaders/cel_outline.gdshader") as Shader
	assert_true(outline_sh != null, "cel_outline.gdshader loads cleanly")
	assert_true(outline_sh.code.contains("render_mode cull_front, unshaded;"), "Outline uses cull_front unshaded")
	assert_true(outline_sh.code.contains("VERTEX += NORMAL * outline_width;"), "Outline expands vertices along NORMAL")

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
		var jmat: ShaderMaterial = mini.get_appearance_manager().get_jersey_shader_material()
		assert_true(jmat != null and jmat.next_pass is ShaderMaterial, "Athlete materials attach next_pass outline")
		assert_true((jmat.next_pass as ShaderMaterial).shader.resource_path.ends_with("cel_outline.gdshader"), "next_pass uses cel_outline.gdshader")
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
		assert_approx(h_sock.position.y, 0.195 + 0.05, "HeadAccessorySocket Y base + offset applied")
		assert_approx(h_sock.rotation_degrees.y, 25.0, "HeadAccessorySocket Y rotation applied")
		assert_approx(h_sock.scale.x, 1.12, "HeadAccessorySocket scale applied")
		assert_approx(f_sock.position.y, 0.195 + 0.09, "FaceAccessorySocket Y base + offset applied")

		# Zero offset must keep both sockets at head/eye center (0.195), never chin/mouth (0.0)
		mini.apply_appearance({
			"head_accessory": "headband",
			"head_acc_offset": Vector3.ZERO,
			"face_accessory": "sunglasses",
			"face_acc_offset": Vector3.ZERO,
		}, slot)
		assert_approx(h_sock.position.y, 0.195, "HeadAccessorySocket zero offset stays at head center (0.195)")
		assert_approx(f_sock.position.y, 0.195, "FaceAccessorySocket zero offset stays at head/eye center (0.195)")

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


func test_miniature_name_label_below_feet_and_shadow_budget() -> void:
	var mini: AthleteMiniatureScript = AthleteMiniatureScene.instantiate() as AthleteMiniatureScript
	mini.setup(2, 0, false, 2)
	var lbl: Label3D = mini.get_node_or_null("NameLabel") as Label3D
	assert_true(lbl != null, "NameLabel (Label3D) created on miniature")
	assert_true(not lbl.visible, "NameLabel hidden when display name is empty")
	assert_eq(lbl.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "NameLabel does not cast shadows")

	mini.set_display_name("Camisa 10")
	assert_true(lbl.visible, "NameLabel visible when display name is set")
	assert_eq(lbl.text, "Camisa 10", "NameLabel displays exact athlete name")

	# Rotate miniature 180° (facing left) and verify label stays at world +Z (under feet)
	mini.rotation.y = PI
	var world_offset_pi: Vector3 = mini.transform.basis * lbl.position
	assert_true(world_offset_pi.z > 0.3, "NameLabel stays due South (+Z) in world space at yaw=PI (z=%.3f)" % world_offset_pi.z)

	# Rotate miniature 90° and verify again
	mini.rotation.y = PI * 0.5
	var world_offset_half: Vector3 = mini.transform.basis * lbl.position
	assert_true(world_offset_half.z > 0.3, "NameLabel stays due South (+Z) in world space at yaw=PI/2 (z=%.3f)" % world_offset_half.z)

	mini.free()


func test_live_modular_glb_wired_in_miniature_preview_and_appearance_tab() -> void:
	var mini: AthleteMiniatureScript = AthleteMiniatureScene.instantiate() as AthleteMiniatureScript
	mini.setup(1, 0, false, 1)
	var mv: Node3D = mini.get_modular_visual()
	assert_true(mv != null, "AthleteMiniature mounts live ModularVisual (AtletaModular)")
	assert_approx(mv.rotation.y, -PI * 0.5, "ModularVisual rotated -PI/2 so Blender -Z forward faces +X")
	var bp: Node3D = mini.get_node_or_null("BodyPivot") as Node3D
	assert_true(bp != null and not bp.visible, "Legacy BodyPivot hidden when live ModularVisual is active")
	var bp_shadow_casters: int = 0
	var stack: Array[Node] = [bp]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			bp_shadow_casters += 1
		for ch: Node in cur.get_children():
			stack.append(ch)
	assert_eq(bp_shadow_casters, 0, "Legacy BodyPivot has 0 shadow casters when hidden")
	var disc: MeshInstance3D = mv.call("get_shadow_disc") as MeshInstance3D
	assert_true(disc == null or not disc.visible, "ModularVisual internal shadow disc hidden inside AthleteMiniature")
	mini.free()

	# Verify CustomizationMenu Aparência 3D tab exposes full modular catalog and round-trips new IDs
	var menu: CustomizationMenuScript = CustomizationMenuScript.new()
	menu.build_ui()
	menu.set_center_tab(1)
	var hair_opt: OptionButton = menu.find_child("HairStyleOption", true, false) as OptionButton
	var torso_opt: OptionButton = menu.find_child("TorsoStyleOption", true, false) as OptionButton
	var head_opt: OptionButton = menu.find_child("HeadAccOption", true, false) as OptionButton
	var face_opt: OptionButton = menu.find_child("FaceAccOption", true, false) as OptionButton
	var cleat_opt: OptionButton = menu.find_child("CleatStyleOption", true, false) as OptionButton
	assert_true(hair_opt != null and hair_opt.item_count >= 13, "Hair dropdown lists all 12 modular hairs + none")
	assert_true(torso_opt != null and torso_opt.item_count == 4, "Torso dropdown lists all 4 jersey cuts")
	assert_true(head_opt != null and head_opt.item_count >= 8, "Head acc dropdown lists all 7 items + none")
	assert_true(face_opt != null and face_opt.item_count >= 6, "Face acc dropdown lists all 5 items + none")
	assert_true(cleat_opt != null and cleat_opt.item_count == 3, "Cleat dropdown lists all 3 cleat models")

	menu.selected_player_idx = 2
	assert_true(menu.set_player_appearance_field(2, "hair_style", "hair_pompadour"), "Applied hair_pompadour")
	assert_true(menu.set_player_appearance_field(2, "torso_style", "torso_collar_polo"), "Applied torso_collar_polo")
	assert_true(menu.set_player_appearance_field(2, "head_accessory", "acc_beanie"), "Applied acc_beanie")
	assert_true(menu.set_player_appearance_field(2, "cleat_style", "cleat_hightop"), "Applied cleat_hightop")
	assert_true(menu.set_player_appearance_field(2, "cleat_color", Color(0.92, 0.25, 0.18, 1.0)), "Applied cleat_color")

	var preview_stage: Node = menu.find_child("AthletePreviewStage", true, false)
	assert_true(preview_stage != null, "AthletePreviewStage present in Aparência 3D tab")
	var preview_mini: AthleteMiniatureScript = preview_stage.get("_miniature") as AthleteMiniatureScript
	assert_true(preview_mini != null and preview_mini.get_modular_visual() != null, "Preview stage drives live ModularVisual")
	var attached: Dictionary = preview_mini.get_modular_visual().call("get_attached_part_ids") as Dictionary
	assert_eq(str(attached.get("hair", "")), "hair_pompadour", "Preview shows hair_pompadour live")
	assert_eq(str(attached.get("torso", "")), "torso_collar_polo", "Preview shows torso_collar_polo live")
	assert_eq(str(attached.get("head_acc", "")), "acc_beanie", "Preview shows acc_beanie live")
	assert_eq(str(attached.get("cleat", "")), "cleat_hightop", "Preview shows cleat_hightop live")

	# Layout bounds remain safe
	var alloc_scroll: ScrollContainer = menu.find_child("AllocatorScroll", true, false) as ScrollContainer
	assert_true(alloc_scroll != null and alloc_scroll.custom_minimum_size.x >= 400.0, "AllocatorScroll width >= 400px")
	assert_true(menu.get_combined_minimum_size().x <= 1260.0, "CustomizationMenu min width <= 1260px (%s)" % str(menu.get_combined_minimum_size()))

	# Round-trip modular IDs through TTS1 share code
	var preset: TeamPresetScript = menu.get_active_preset()
	var code: String = PresetSerializerScript.export_share_code(preset)
	var imp: Dictionary = PresetSerializerScript.import_share_code(code, true)
	assert_true(bool(imp["ok"]), "Share code with modular IDs round-trips cleanly")
	var dec: TeamPresetScript = imp["preset"] as TeamPresetScript
	var app2: Dictionary = dec.players[2].appearance
	assert_eq(str(app2.get("hair_style", "")), "hair_pompadour", "hair_pompadour persisted")
	assert_eq(str(app2.get("torso_style", "")), "torso_collar_polo", "torso_collar_polo persisted")
	assert_eq(str(app2.get("head_accessory", "")), "acc_beanie", "acc_beanie persisted")
	assert_eq(str(app2.get("cleat_style", "")), "cleat_hightop", "cleat_hightop persisted")
	assert_approx((app2.get("cleat_color", Color.BLACK) as Color).r, 0.92, "cleat_color persisted")

	menu.free()


func test_lowpoly_cel_decal_normals_sleeves_and_full_hair_coverage() -> void:
	var mini: AthleteMiniatureScript = AthleteMiniatureScene.instantiate() as AthleteMiniatureScript
	mini.setup(1, 0, false, 1)
	var mv: Node3D = mini.get_modular_visual()
	assert_true(mv != null, "ModularVisual mounted")

	# 1. Verify outward-facing normals for Face_Decal, Number_Front (-Z), Number_Back (+Z)
	var decal_checks: Array[Array] = [
		["Face_Decal", Vector3(0.0, 0.0, -1.0)],
		["Number_Front", Vector3(0.0, 0.0, -1.0)],
		["Number_Back", Vector3(0.0, 0.0, 1.0)],
	]
	for entry: Array in decal_checks:
		var dname: String = str(entry[0])
		var expected_dir: Vector3 = entry[1] as Vector3
		var mi: MeshInstance3D = mv.find_child(dname, true, false) as MeshInstance3D
		assert_true(mi != null and mi.mesh != null, "%s present in atleta_base.glb" % dname)
		var arr: Array = mi.mesh.surface_get_arrays(0)
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] as PackedVector3Array
		var avg_n: Vector3 = Vector3.ZERO
		for n: Vector3 in norms:
			avg_n += n
		avg_n = avg_n.normalized()
		var dot_val: float = avg_n.dot(expected_dir)
		assert_true(dot_val > 0.3, "%s normals face outward (dot=%.3f > 0.3)" % [dname, dot_val])

	# 2. Verify articulated sleeve toggling across short, long, and sleeveless torso cuts
	var ss_l: Node3D = mv.find_child("SleeveShort_L", true, false) as Node3D
	var sl_l: Node3D = mv.find_child("SleeveLong_L", true, false) as Node3D
	assert_true(ss_l != null and sl_l != null, "Articulated SleeveShort_L and SleeveLong_L present")

	mini.apply_appearance({"torso_style": "torso_short_sleeve"}, 1)
	assert_true(ss_l.visible and not sl_l.visible, "short_sleeve shows SleeveShort and hides SleeveLong")

	mini.apply_appearance({"torso_style": "torso_long_sleeve"}, 1)
	assert_true(ss_l.visible and sl_l.visible, "long_sleeve shows both SleeveShort and SleeveLong")

	mini.apply_appearance({"torso_style": "torso_sleeveless"}, 1)
	assert_true(not ss_l.visible and not sl_l.visible, "sleeveless hides both sleeves")

	# 3. Verify pompadour & swept_back hair cover full head front (-Z) to back (+Z)
	for hid: String in ["hair_pompadour", "hair_swept_back"]:
		mini.apply_appearance({"hair_style": hid}, 1)
		var h_node: Node3D = mv.find_child(hid, true, false) as Node3D
		assert_true(h_node is MeshInstance3D, "%s mesh instantiated" % hid)
		var h_mesh: Mesh = (h_node as MeshInstance3D).mesh
		var verts: PackedVector3Array = h_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var min_z: float = 999.0
		var max_z: float = -999.0
		for v: Vector3 in verts:
			min_z = minf(min_z, v.z)
			max_z = maxf(max_z, v.z)
		assert_true(verts.size() >= 150, "%s has full geometry (%d verts)" % [hid, verts.size()])
		assert_true(min_z < -0.14 and max_z > 0.14, "%s covers front & back skull (z=[%.3f..%.3f])" % [hid, min_z, max_z])

	mini.free()


func test_separated_face_controls_transforms_aa_and_hi_res_preview() -> void:
	# 1. Verify analytical fwidth() anti-aliasing in cel_jersey_modular.gdshader and mipmaps in cel_toon_base.gdshader
	var jersey_sh: Shader = ResourceLoader.load("res://client/modular/shaders/cel_jersey_modular.gdshader") as Shader
	assert_true(jersey_sh != null and jersey_sh.code.contains("fwidth("), "Jersey shader uses fwidth() analytical AA")
	var toon_sh: Shader = ResourceLoader.load("res://client/modular/shaders/cel_toon_base.gdshader") as Shader
	assert_true(toon_sh != null and toon_sh.code.contains("filter_linear_mipmap"), "Toon base shader uses mipmapped linear filtering")
	assert_eq(int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 0)), 2, "Project enables MSAA 4x globally")

	# 2. Verify CustomizationMenu exposes separated eyes/brows/nose/mouth + colors + 9 sliders
	var menu: CustomizationMenuScript = CustomizationMenuScript.new()
	menu.build_ui()
	menu.set_center_tab(1)
	var eye_opt: OptionButton = menu.find_child("EyeStyleOption", true, false) as OptionButton
	var brow_opt: OptionButton = menu.find_child("BrowStyleOption", true, false) as OptionButton
	var nose_opt: OptionButton = menu.find_child("NoseStyleOption", true, false) as OptionButton
	var mouth_opt: OptionButton = menu.find_child("MouthStyleOption", true, false) as OptionButton
	var adj_box: VBoxContainer = menu.find_child("FaceAdjustBox", true, false) as VBoxContainer
	assert_true(eye_opt != null and eye_opt.item_count == 6, "EyeStyleOption lists 6 styles")
	assert_true(brow_opt != null and brow_opt.item_count == 5, "BrowStyleOption lists 5 styles")
	assert_true(nose_opt != null and nose_opt.item_count == 5, "NoseStyleOption lists 5 styles")
	assert_true(mouth_opt != null and mouth_opt.item_count == 6, "MouthStyleOption lists 6 styles")
	assert_true(adj_box != null and adj_box.get_child_count() == 9, "FaceAdjustBox contains all 9 size/position sliders")

	# Verify Preview SubViewport renders at high resolution with MSAA 4x
	var pv_vp: SubViewport = menu.find_child("PreviewViewport", true, false) as SubViewport
	assert_true(pv_vp != null and pv_vp.size.x >= 512 and pv_vp.size.y >= 512, "PreviewViewport renders >= 512x512")
	assert_eq(pv_vp.msaa_3d, Viewport.MSAA_4X, "PreviewViewport enables MSAA 4x")

	# 3. Verify all separated face fields apply live and round-trip through TTS1 share codes
	menu.selected_player_idx = 3
	assert_true(menu.set_player_appearance_field(3, "eye_style", 4), "eye_style set")
	assert_true(menu.set_player_appearance_field(3, "brow_style", 3), "brow_style set")
	assert_true(menu.set_player_appearance_field(3, "nose_style", 2), "nose_style set")
	assert_true(menu.set_player_appearance_field(3, "mouth_style", 3), "mouth_style set")
	assert_true(menu.set_player_appearance_field(3, "eye_color", Color(0.18, 0.78, 0.36, 1.0)), "eye_color set")
	assert_true(menu.set_player_appearance_field(3, "brow_color", Color(0.45, 0.16, 0.08, 1.0)), "brow_color set")
	assert_true(menu.set_player_appearance_field(3, "eye_scale", 1.24), "eye_scale set")
	assert_true(menu.set_player_appearance_field(3, "eye_pos_y", 0.08), "eye_pos_y set")
	assert_true(menu.set_player_appearance_field(3, "eye_spacing", 0.10), "eye_spacing set")
	assert_true(menu.set_player_appearance_field(3, "brow_scale", 1.15), "brow_scale set")
	assert_true(menu.set_player_appearance_field(3, "brow_pos_y", -0.05), "brow_pos_y set")
	assert_true(menu.set_player_appearance_field(3, "nose_scale", 0.85), "nose_scale set")
	assert_true(menu.set_player_appearance_field(3, "nose_pos_y", 0.04), "nose_pos_y set")
	assert_true(menu.set_player_appearance_field(3, "mouth_scale", 1.30), "mouth_scale set")
	assert_true(menu.set_player_appearance_field(3, "mouth_pos_y", -0.06), "mouth_pos_y set")

	# Layout constraints remain intact
	var alloc_scroll: ScrollContainer = menu.find_child("AllocatorScroll", true, false) as ScrollContainer
	assert_true(alloc_scroll != null and alloc_scroll.custom_minimum_size.x >= 400.0, "AllocatorScroll width >= 400px")
	assert_true(menu.get_combined_minimum_size().x <= 1260.0, "CustomizationMenu min width <= 1260px (%s)" % str(menu.get_combined_minimum_size()))

	var code: String = PresetSerializerScript.export_share_code(menu.get_active_preset())
	var imp: Dictionary = PresetSerializerScript.import_share_code(code, true)
	assert_true(bool(imp["ok"]), "Share code with separated face fields round-trips cleanly")
	var app3: Dictionary = (imp["preset"] as TeamPresetScript).players[3].appearance
	assert_eq(int(app3.get("eye_style", -1)), 4, "eye_style persisted")
	assert_eq(int(app3.get("brow_style", -1)), 3, "brow_style persisted")
	assert_eq(int(app3.get("nose_style", -1)), 2, "nose_style persisted")
	assert_eq(int(app3.get("mouth_style", -1)), 3, "mouth_style persisted")
	assert_approx((app3.get("eye_color", Color.BLACK) as Color).g, 0.78, "eye_color persisted")
	assert_approx((app3.get("brow_color", Color.BLACK) as Color).r, 0.45, "brow_color persisted")
	assert_approx(float(app3.get("eye_scale", 0.0)), 1.24, "eye_scale persisted")
	assert_approx(float(app3.get("mouth_pos_y", 0.0)), -0.06, "mouth_pos_y persisted")

	# 4. Verify Shorts & Arm_L/R remain single-mesh continuous geometry
	var preview_stage: Node = menu.find_child("AthletePreviewStage", true, false)
	var preview_mini: AthleteMiniatureScript = preview_stage.get("_miniature") as AthleteMiniatureScript
	var mv: Node3D = preview_mini.get_modular_visual()
	assert_true(mv.find_child("Shorts", true, false) != null and mv.find_child("Arm_L", true, false) != null, "Shorts and Arm_L present")

	menu.free()


func test_preview_no_overflow_and_height_weight_proportions() -> void:
	var menu: CustomizationMenuScript = CustomizationMenuScript.new()
	menu.build_ui()
	menu.set_center_tab(1)

	# 1. SubViewport mounted directly (no overflowing SubViewportContainer) + clipped TextureRect display
	var preview_stage: Control = menu.find_child("AthletePreviewStage", true, false) as Control
	assert_true(preview_stage != null and preview_stage.clip_contents, "AthletePreviewStage clips contents")
	assert_true(preview_stage.get_node_or_null("PreviewViewportContainer") == null, "Overflowing SubViewportContainer removed")
	var pv_vp: SubViewport = preview_stage.get_node_or_null("PreviewViewport") as SubViewport
	var pv_disp: TextureRect = preview_stage.get_node_or_null("PreviewDisplay") as TextureRect
	assert_true(pv_vp != null and pv_vp.size == Vector2i(560, 560) and pv_vp.msaa_3d == Viewport.MSAA_4X, "PreviewViewport 560x560 MSAA 4x direct child")
	assert_true(pv_disp != null, "PreviewDisplay TextureRect mounted cleanly")

	# 2. Height & Weight sliders deform body visually, keep feet at Y=0, compensate Head bone scale
	var h_sl: HSlider = menu.find_child("HeightSlider", true, false) as HSlider
	var w_sl: HSlider = menu.find_child("WeightSlider", true, false) as HSlider
	assert_true(h_sl != null and w_sl != null, "HeightSlider and WeightSlider present")

	menu.selected_player_idx = 2
	assert_true(menu.set_player_appearance_field(2, "body_height", 1.12), "body_height set")
	assert_true(menu.set_player_appearance_field(2, "body_weight", 1.20), "body_weight set")

	var preview_mini: AthleteMiniatureScript = preview_stage.get("_miniature") as AthleteMiniatureScript
	var mv: Node3D = preview_mini.get_modular_visual()
	var base_rig: Node3D = mv.get_node_or_null("BaseRig") as Node3D
	assert_true(base_rig != null, "BaseRig node present")
	assert_approx(base_rig.scale.y, 1.12, "BaseRig Y scale matches body_height")
	assert_true(base_rig.scale.x > 1.18, "BaseRig X scale widens with body_weight (%.3f)" % base_rig.scale.x)
	assert_approx(base_rig.position.y, 0.0, "Feet stay grounded at Y=0")

	var skel: Skeleton3D = mv.get("_skeleton") as Skeleton3D
	var head_idx: int = int(mv.call("get_head_bone_index"))
	assert_true(head_idx >= 0, "Head bone exists")
	var h_scl: Vector3 = skel.get_bone_pose_scale(head_idx)
	assert_true(h_scl.x < 0.90, "Head bone compensated horizontally to stay round (%.3f)" % h_scl.x)

	# 3. Round-trip height & weight via TTS1 share code
	var code: String = PresetSerializerScript.export_share_code(menu.get_active_preset())
	var imp: Dictionary = PresetSerializerScript.import_share_code(code, true)
	assert_true(bool(imp["ok"]), "Share code with height/weight round-trips")
	var app2: Dictionary = (imp["preset"] as TeamPresetScript).players[2].appearance
	assert_approx(float(app2.get("body_height", 0.0)), 1.12, "body_height persisted")
	assert_approx(float(app2.get("body_weight", 0.0)), 1.20, "body_weight persisted")

	menu.free()


func test_monolithic_hairs_six_head_shapes_neck_nose_and_clean_labels() -> void:
	var cat: ModularPartCatalog = ModularPartCatalog.get_singleton()

	# 0. Base GLB includes stylized Neck and Nose_3D
	var base_inst: Node = cat.get_base_scene().instantiate()
	assert_true(base_inst.find_child("Neck", true, false) != null, "Base GLB includes Neck")
	assert_true(base_inst.find_child("Nose_3D", true, false) != null, "Base GLB includes Nose_3D")
	base_inst.free()

	# 1. All 12 hairs exist with non-empty single-surface MAT_Hair geometry
	var expected_hairs: Array[String] = [
		"hair_fringe", "hair_spiky", "hair_afro_curly", "hair_mohawk",
		"hair_pompadour", "hair_ponytail", "hair_topknot", "hair_buzz",
		"hair_parted_mid", "hair_twin_buns", "hair_dreads_block", "hair_swept_back",
	]
	for hid: String in expected_hairs:
		var h_scene: PackedScene = cat.get_part_scene("hair", hid)
		assert_true(h_scene != null, "Hair GLB loaded: %s" % hid)
		var h_inst: Node = h_scene.instantiate()
		var meshes: Array[Node] = h_inst.find_children("*", "MeshInstance3D", true, false)
		assert_eq(meshes.size(), 1, "Hair %s is 1 single mesh node" % hid)
		var mi: MeshInstance3D = meshes[0] as MeshInstance3D
		assert_true(mi != null and mi.mesh != null and mi.mesh.get_surface_count() == 1, "Hair %s has 1 surface" % hid)
		h_inst.free()

	# 2. All 6 head shapes exist, include Nose_3D, and have outward-facing Face_Decal normals
	var expected_heads: Array[String] = [
		"head_oval", "head_round", "head_square", "head_long", "head_wide", "head_pointed",
	]
	for hsid: String in expected_heads:
		var hs_scene: PackedScene = cat.get_part_scene("head", hsid)
		assert_true(hs_scene != null, "Head GLB loaded: %s" % hsid)
		var hs_inst: Node = hs_scene.instantiate()
		var decal: MeshInstance3D = null
		var nose_node: MeshInstance3D = null
		for n: Node in hs_inst.find_children("*", "MeshInstance3D", true, false):
			if n.name.begins_with("Face_Decal"):
				decal = n as MeshInstance3D
			elif n.name.begins_with("Nose_3D"):
				nose_node = n as MeshInstance3D
		assert_true(decal != null and decal.mesh != null, "Head %s includes Face_Decal" % hsid)
		assert_true(nose_node != null and nose_node.mesh != null, "Head %s includes Nose_3D" % hsid)
		var arr: Array = decal.mesh.surface_get_arrays(0)
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] as PackedVector3Array
		var avg_dot: float = 0.0
		for nv: Vector3 in norms:
			avg_dot += nv.dot(Vector3(0.0, 0.0, -1.0))
		avg_dot /= maxf(1.0, float(norms.size()))
		assert_true(avg_dot > 0.70, "Head %s Face_Decal faces outward -Z (%.3f)" % [hsid, avg_dot])
		hs_inst.free()

	# 3. Default 6 archetypes showcase varied head shapes and blush=false; legacy omits/unknown -> head_oval
	var seen_shapes: Dictionary = {}
	for slot: int in range(6):
		var arch: Dictionary = AthleteAppearanceScript.resolve_appearance({}, slot, slot == 0)
		seen_shapes[str(arch.get("head_shape", ""))] = true
		assert_true(not bool(arch.get("show_blush", true)), "Default slot %d has blush off" % slot)
	assert_eq(seen_shapes.size(), 6, "All 6 head shapes distributed across default roster")

	var legacy: Dictionary = AthleteAppearanceScript.resolve_appearance({"hair_style": "bob"}, 3, false)
	assert_eq(str(legacy.get("head_shape", "")), "head_oval", "Legacy appearance defaults to head_oval")
	var legacy_old_id: Dictionary = AthleteAppearanceScript.resolve_appearance({"head_shape": "head_mii_oval"}, 3, false)
	assert_eq(str(legacy_old_id.get("head_shape", "")), "head_oval", "Unknown legacy head_shape falls back to head_oval")

	# 4. Zero "Mii" references in player-facing labels
	for val: Variant in AthleteAppearanceScript.HEAD_SHAPE_LABELS.values():
		assert_true(not str(val).to_lower().contains("mii"), "HEAD_SHAPE_LABELS free of trademark ref: %s" % str(val))
	for list_arr: Array in [
		AthleteAppearanceScript.NOSE_STYLES,
		AthleteAppearanceScript.EYE_STYLES,
		AthleteAppearanceScript.BROW_STYLES,
		AthleteAppearanceScript.MOUTH_STYLES,
		AthleteAppearanceScript.FACE_STYLES,
	]:
		for item: Variant in list_arr:
			assert_true(not str(item).to_lower().contains("mii"), "Face label free of trademark ref: %s" % str(item))

	# 5. CustomizationMenu HeadShapeOption swaps head live, hides base fallback head, syncs Nose_3D, round-trips TTS1
	var menu: CustomizationMenuScript = CustomizationMenuScript.new()
	menu.build_ui()
	menu.set_center_tab(1)
	var hs_opt: OptionButton = menu.find_child("HeadShapeOption", true, false) as OptionButton
	assert_true(hs_opt != null and hs_opt.item_count == 6, "HeadShapeOption has all 6 head shapes")

	menu.selected_player_idx = 2
	assert_true(menu.set_player_appearance_field(2, "head_shape", "head_square"), "Applied head_square")
	var preview_stage: Node = menu.find_child("AthletePreviewStage", true, false)
	var preview_mini: AthleteMiniatureScript = preview_stage.get("_miniature") as AthleteMiniatureScript
	var mv: Node3D = preview_mini.get_modular_visual()
	var attached: Dictionary = mv.call("get_attached_part_ids") as Dictionary
	assert_eq(str(attached.get("head", "")), "head_square", "Modular head_square attached live")
	var base_rig: Node = mv.get_node_or_null("BaseRig")
	var fallback_head: Node3D = base_rig.find_child("Head", true, false) as Node3D if base_rig != null else null
	if fallback_head != null:
		assert_true(not fallback_head.visible, "Fallback base Head hidden when modular head attached")

	# Nose_3D tracks sliders and hides on style 4 ("Sem Nariz")
	assert_true(menu.set_player_appearance_field(2, "nose_style", 0), "Set nose_style 0")
	assert_true(menu.set_player_appearance_field(2, "nose_scale", 1.32), "Set nose_scale 1.32")
	assert_true(menu.set_player_appearance_field(2, "nose_pos_y", 0.08), "Set nose_pos_y 0.08")
	var active_nose: Node3D = mv.call("_find_active_nose_3d") as Node3D
	assert_true(active_nose != null and active_nose.visible, "Nose_3D visible for style 0")
	assert_approx(active_nose.scale.x, 1.32, "Nose_3D tracks nose_scale")
	var nose_rest: Vector3 = active_nose.get_meta("rest_pos") as Vector3
	assert_true(active_nose.position.y > nose_rest.y + 0.008, "Nose_3D moves upward with nose_pos_y")

	assert_true(menu.set_player_appearance_field(2, "nose_style", 4), "Set nose_style 4 (Sem Nariz)")
	var active_nose_hidden: Node3D = mv.call("_find_active_nose_3d") as Node3D
	assert_true(active_nose_hidden != null and not active_nose_hidden.visible, "Nose_3D hidden when Sem Nariz selected")

	var code: String = PresetSerializerScript.export_share_code(menu.get_active_preset())
	var imp: Dictionary = PresetSerializerScript.import_share_code(code, true)
	assert_true(bool(imp["ok"]), "TTS1 share code round-trips head_shape")
	var app2: Dictionary = (imp["preset"] as TeamPresetScript).players[2].appearance
	assert_eq(str(app2.get("head_shape", "")), "head_square", "head_square persisted in TTS1")

	# Verify shadow_budget_mode keeps <= 2 shadow casters per athlete with modular head
	var budget_atleta: AtletaModular = AtletaModular.new()
	budget_atleta.shadow_budget_mode = true
	budget_atleta.apply_legacy_appearance_dict(app2, Color.BLUE, Color.WHITE, "solid", false)
	var casters: int = 0
	for n: Node in budget_atleta.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = n as MeshInstance3D
		if m.visible and m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			casters += 1
	assert_true(casters <= 2, "Shadow budget <= 2 casters with modular head (got %d)" % casters)
	budget_atleta.free()
	menu.free()


func test_smooth_polish_1024_aa_proportional_outlines_and_crisp_shadow() -> void:
	# 1. Decal alpha shader enforces mipmapped linear filtering, blend_mix, matte 2-tone cel
	var decal_sh: Shader = ResourceLoader.load("res://client/modular/shaders/cel_decal_alpha.gdshader") as Shader
	assert_true(decal_sh != null, "cel_decal_alpha.gdshader loads")
	assert_true(decal_sh.code.contains("filter_linear_mipmap"), "Decal shader uses filter_linear_mipmap")
	assert_true(decal_sh.code.contains("blend_mix"), "Decal shader uses smooth blend_mix")
	assert_true(decal_sh.code.contains("specular_disabled"), "Decal shader disables specular")
	assert_true(decal_sh.code.contains("step(cel_threshold, ndotl)"), "Decal shader uses binary step()")

	# 2. Legacy textured shaders also enforce filter_linear_mipmap (zero filter_nearest anywhere)
	for sp: String in [
		"res://client/shaders/cel_face_atlas.gdshader",
		"res://client/shaders/cel_uniform.gdshader",
	]:
		var sh: Shader = ResourceLoader.load(sp) as Shader
		assert_true(sh != null and sh.code.contains("filter_linear_mipmap"), "%s uses filter_linear_mipmap" % sp)
		assert_true(not sh.code.contains("filter_nearest"), "%s does not use filter_nearest" % sp)

	# 3. Proportional outlines (~35% thinner default, thinner for small details, zero double contour on Nose_3D)
	var atleta: AtletaModular = AtletaModular.new()
	assert_true(atleta.ensure_initialized(), "AtletaModular initializes")
	assert_true(atleta.get_outline_width() > 0.006 and atleta.get_outline_width() < 0.0085, "Default outline_width reduced ~35%% (%.4f)" % atleta.get_outline_width())
	var main_ol: ShaderMaterial = atleta.get("_outline_mat") as ShaderMaterial
	var det_ol: ShaderMaterial = atleta.get("_outline_mat_detail") as ShaderMaterial
	assert_true(main_ol != null and det_ol != null, "Main and detail outline materials exist")
	assert_true(float(det_ol.get_shader_parameter("outline_width")) < float(main_ol.get_shader_parameter("outline_width")), "Detail outline thinner than main outline")
	var nose_mat: ShaderMaterial = atleta.get("_mat_nose_3d") as ShaderMaterial
	assert_true(nose_mat != null and nose_mat.next_pass == null, "Nose_3D has no hull outline (zero double contour)")

	# 4. High-res 1024x1024 face and jersey number textures
	var app: AtletaAppearanceData = AtletaAppearanceData.new()
	var kit: ClubKitData = ClubKitData.new()
	atleta.apply_appearance(app, kit, false)
	var face_tex: Texture2D = atleta.get_face_material().get_shader_parameter("albedo_tex") as Texture2D
	var num_tex: Texture2D = atleta.get_number_material().get_shader_parameter("albedo_tex") as Texture2D
	assert_true(face_tex != null and face_tex.get_width() == 1024 and face_tex.get_height() == 1024, "Face texture is 1024x1024")
	assert_true(num_tex != null and num_tex.get_width() == 1024 and num_tex.get_height() == 1024, "Jersey number texture is 1024x1024")
	atleta.free()

	# 5. Crisp flat contact shadow disc (alpha ~0.38 center, 0.0 edge)
	var sh_tex: ImageTexture = preload("res://client/visuals/athlete_atlas_generator.gd").get_contact_shadow_texture()
	assert_true(sh_tex != null and sh_tex.get_width() == 256, "Contact shadow texture is 256x256")
	var sh_img: Image = sh_tex.get_image()
	assert_approx(sh_img.get_pixel(128, 128).a, 0.38, "Contact shadow center alpha ~0.38", 0.02)
	assert_approx(sh_img.get_pixel(128, 226).a, 0.38, "Contact shadow stays flat inside disc (alpha ~0.38)", 0.02)
	assert_approx(sh_img.get_pixel(2, 2).a, 0.0, "Contact shadow edge is clean 0.0", 0.01)

	# 6. MSAA 3D 4x enabled globally in project.godot (msaa_3d=2)
	assert_eq(int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 0)), 2, "Project MSAA 3D set to 4x (2)")
