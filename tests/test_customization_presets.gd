extends "res://tests/base_test.gd"

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const AttributeFormulasScript: GDScript = preload("res://core_sim/attribute_formulas.gd")
const PlayerPresetScript: GDScript = preload("res://core_sim/player_preset.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetValidatorScript: GDScript = preload("res://core_sim/preset_validator.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")

const PresetStoreScript: GDScript = preload("res://client/preset_store.gd")
const FormationBoard2DScript: GDScript = preload("res://client/formation_board_2d.gd")
const CustomizationMenuScript: GDScript = preload("res://client/customization_menu.gd")

const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const WsServerScript: GDScript = preload("res://server/ws_server.gd")
const PresetPersistenceScript: GDScript = preload("res://server/preset_persistence.gd")

const TMP_STORE_PATH: String = "res://tests/.tmp_preset_store_test.json"
const TMP_MENU_PATH: String = "res://tests/.tmp_menu_store_test.json"
const TMP_SERVER_PATH: String = "res://tests/.tmp_server_presets_test.json"


func after_each() -> void:
	for p: String in [TMP_STORE_PATH, TMP_MENU_PATH, TMP_SERVER_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _find_msg(msgs: Array[Dictionary], msg_type: String) -> Dictionary:
	for m: Dictionary in msgs:
		if str(m.get("type", "")) == msg_type:
			return m
	return {}


# ------------------------------------------------------------------------------
# 1. PresetSerializer: JSON, Share Code, Validation & Side Mirroring
# ------------------------------------------------------------------------------
func test_preset_serializer_json_share_code_and_mirroring() -> void:
	var preset: TeamPresetScript = PresetSerializerScript.create_default_preset("Atletico Tatico", SimConstantsScript.TeamSide.LEFT)
	preset.club_name = "Real Grid FC"
	preset.primary_color = Color(0.85, 0.15, 0.20, 1.0)
	preset.secondary_color = Color(0.98, 0.90, 0.12, 1.0)
	preset.badge_id = "crown_fc"
	preset.uniform_pattern = "diagonal_sash"
	preset.players[0].player_name = "Muralha"
	preset.players[5].player_name = "Camisa 9"
	# Lower some points on players 1..4 to make room for chute_colocado (18) + ponte (18) within 310 pts
	preset.players[1].mov = 6
	preset.players[2].mov = 6
	preset.players[3].mov = 6
	preset.players[4].mov = 6
	preset.players[5].skills.append("chute_colocado")
	preset.players[0].skills.append("ponte")
	assert_true(PresetValidatorScript.validate_preset(preset, false).is_valid, "Test preset is within 310 pts and valid")

	var json_str: String = PresetSerializerScript.to_json(preset, false)
	var from_json_res: Dictionary = PresetSerializerScript.from_json(json_str)
	assert_true(bool(from_json_res["ok"]), "JSON roundtrip succeeds")
	var decoded_json: TeamPresetScript = from_json_res["preset"] as TeamPresetScript
	assert_eq(decoded_json.club_name, "Real Grid FC", "Club name preserved")
	assert_eq(decoded_json.uniform_pattern, "diagonal_sash", "Uniform pattern preserved")
	assert_eq(decoded_json.badge_id, "crown_fc", "Badge ID preserved")
	assert_eq(decoded_json.players[0].player_name, "Muralha", "GK name preserved")
	assert_eq(decoded_json.players[5].player_name, "Camisa 9", "Outfield name preserved")
	assert_approx(decoded_json.primary_color.r, 0.85, "Primary red preserved")

	var code: String = PresetSerializerScript.export_share_code(preset)
	assert_true(code.begins_with(PresetSerializerScript.SHARE_CODE_PREFIX), "Share code uses TTS1: prefix")
	var imp_res: Dictionary = PresetSerializerScript.import_share_code(code, true)
	assert_true(bool(imp_res["ok"]), "Valid share code imports cleanly")
	var imp_preset: TeamPresetScript = imp_res["preset"] as TeamPresetScript
	assert_eq(imp_preset.players[5].skills, ["chute_colocado"] as Array[String], "Outfield skill preserved")
	assert_eq(imp_preset.players[0].skills, ["ponte"] as Array[String], "GK skill preserved")

	# Reject malformed share codes
	assert_eq(str(PresetSerializerScript.import_share_code("")["error_code"]), PresetSerializerScript.ERR_EMPTY_CODE, "Empty code rejected")
	assert_eq(str(PresetSerializerScript.import_share_code("BAD:abc")["error_code"]), PresetSerializerScript.ERR_INVALID_PREFIX, "Wrong prefix rejected")
	assert_eq(str(PresetSerializerScript.import_share_code("TTS1:not_base64!")["error_code"]), PresetSerializerScript.ERR_INVALID_BASE64, "Invalid base64 rejected")
	var bad_json_code: String = PresetSerializerScript.SHARE_CODE_PREFIX + Marshalls.utf8_to_base64("{not json")
	assert_eq(str(PresetSerializerScript.import_share_code(bad_json_code)["error_code"]), PresetSerializerScript.ERR_INVALID_JSON, "Corrupt JSON rejected")

	# Reject valid-JSON share code containing an exploit (>310 pts / <= 2.5 corner defense)
	var exploit: TeamPresetScript = PresetSerializerScript.create_default_preset("Exploit", SimConstantsScript.TeamSide.LEFT)
	exploit.players[1].corner_defense_position = Vector2i(2, 1) # dist to (0,0) = sqrt(5) ~ 2.236 <= 2.5
	var exploit_code: String = PresetSerializerScript.export_share_code(exploit)
	var exploit_imp: Dictionary = PresetSerializerScript.import_share_code(exploit_code, true)
	assert_true(not bool(exploit_imp["ok"]), "Exploit share code rejected when require_valid=true")
	assert_true((exploit_imp["error_codes"] as Array).has(PresetValidatorScript.ERR_CORNER_DEFENSE_EXCLUSION_ZONE), "Exclusion zone violation surfaced")

	# Mirror LEFT -> RIGHT preserves full validity
	var mirrored: TeamPresetScript = PresetSerializerScript.mirror_preset_to_side(preset, SimConstantsScript.TeamSide.RIGHT)
	assert_eq(mirrored.team_side, SimConstantsScript.TeamSide.RIGHT, "Mirrored team_side is RIGHT")
	assert_eq(mirrored.players[0].kickoff_position, Vector2i(22, 6), "GK kickoff mirrored x=0 -> 22")
	assert_eq(mirrored.corner_defense_corner, Vector2i(22, 0), "Defensive corner mirrored (0,0) -> (22,0)")
	assert_true(PresetValidatorScript.validate_preset(mirrored, false).is_valid, "Mirrored RIGHT preset passes PresetValidator")


# ------------------------------------------------------------------------------
# 2. PresetStore: Up to 3 Presets in JSON, Duplication & Share Code Import/Export
# ------------------------------------------------------------------------------
func test_preset_store_three_slots_duplication_import_export_and_disk_json() -> void:
	var store: PresetStoreScript = PresetStoreScript.new(TMP_STORE_PATH)
	assert_eq(store.get_slot_count(), 1, "Starts with 1 default preset")

	var active: TeamPresetScript = store.get_active_preset()
	active.club_name = "Original Club"
	store.save_preset_at(0, active, false)

	var dup1: Dictionary = store.duplicate_preset(0, "Preset Duplicado", false)
	assert_true(bool(dup1["ok"]), "2nd slot created via duplication")
	assert_eq(store.get_slot_count(), 2, "Slot count is 2")
	assert_eq(store.get_active_preset().club_name, "Original Club", "Duplicated preset preserves club identity")
	assert_eq(store.get_active_preset().preset_name, "Preset Duplicado", "Duplicated preset applies new name")

	var create3: Dictionary = store.create_preset("Terceiro Tatico", false)
	assert_true(bool(create3["ok"]), "3rd slot created")
	assert_eq(store.get_slot_count(), 3, "Slot count is 3")

	# 4th preset creation/duplication/import without target slot must be blocked
	var create4: Dictionary = store.create_preset("Quarto Bloqueado", false)
	assert_true(not bool(create4["ok"]), "4th preset creation blocked")
	assert_eq(str(create4["error_code"]), PresetStoreScript.ERR_MAX_PRESETS_REACHED, "Returns ERR_MAX_PRESETS_REACHED")

	var dup4: Dictionary = store.duplicate_preset(0, "", false)
	assert_true(not bool(dup4["ok"]), "4th preset duplication blocked")
	assert_eq(str(dup4["error_code"]), PresetStoreScript.ERR_MAX_PRESETS_REACHED, "Duplication enforces max 3 slots")

	# Save to JSON on disk and reload in fresh PresetStore instance
	var save_res: Dictionary = store.save_to_disk()
	assert_true(bool(save_res["ok"]), "Saved 3 presets to JSON file")
	assert_true(FileAccess.file_exists(TMP_STORE_PATH), "JSON file exists on disk")

	var reloaded: PresetStoreScript = PresetStoreScript.new(TMP_STORE_PATH)
	var load_res: Dictionary = reloaded.load_from_disk()
	assert_true(bool(load_res["ok"]), "Reloaded JSON file from disk")
	assert_eq(reloaded.get_slot_count(), 3, "Reloaded exact 3 preset slots")
	assert_eq(reloaded.get_preset(0).club_name, "Original Club", "Slot 0 club restored")
	assert_eq(reloaded.get_preset(1).preset_name, "Preset Duplicado", "Slot 1 name restored")
	assert_eq(reloaded.get_preset(2).preset_name, "Terceiro Tatico", "Slot 2 name restored")

	# Export code from slot 1, delete slot 2, re-import into slot 2 (or new slot)
	var code_1: String = reloaded.export_slot_code(1)
	assert_true(not code_1.is_empty(), "Exported code for slot 1")
	var del_res: Dictionary = reloaded.delete_preset(2, false)
	assert_true(bool(del_res["ok"]), "Deleted slot 2")
	assert_eq(reloaded.get_slot_count(), 2, "Slot count reduced to 2")

	var imp_new: Dictionary = reloaded.import_share_code(code_1, -1, true, false)
	assert_true(bool(imp_new["ok"]), "Imported share code into 3rd slot")
	assert_eq(reloaded.get_slot_count(), 3, "Slot count back to 3")

	# Cannot delete down to 0 presets
	reloaded.delete_preset(2, false)
	reloaded.delete_preset(1, false)
	var del_last: Dictionary = reloaded.delete_preset(0, false)
	assert_true(not bool(del_last["ok"]), "Cannot delete last remaining preset")
	assert_eq(str(del_last["error_code"]), PresetStoreScript.ERR_CANNOT_DELETE_LAST_PRESET, "Last preset deletion blocked")


# ------------------------------------------------------------------------------
# 3. Real-Time Attribute Effects (all 9 attrs) + 310 pts / 95 cap / 2 Legendaries
# ------------------------------------------------------------------------------
func test_realtime_attribute_effects_and_310_cap_rules() -> void:
	# Verify AttributeFormulas live effect text/metrics for all 9 attributes
	var mov_txt: String = AttributeFormulasScript.format_attribute_effect("mov", 10, false, {})
	assert_true(mov_txt.contains("4.00 casas/turno") and mov_txt.contains("3.00 casas"), "MOV effect shows 4.00 budget & 3.00 slide")

	var pas_txt: String = AttributeFormulasScript.format_attribute_effect("pas", 20, false, {})
	assert_true(pas_txt.contains("10.0c") and pas_txt.contains("95%"), "PAS effect shows 10.0c comfortable range & 95%")

	var pot_txt: String = AttributeFormulasScript.format_attribute_effect("pot", 10, false, {})
	assert_true(pot_txt.contains("9.00 c/s") and pot_txt.contains("9.0/12.5c"), "POT effect shows 9.00 c/s & pass reach 9.0/12.5c")

	var fin_txt: String = AttributeFormulasScript.format_attribute_effect("fin", 18, false, {})
	assert_true(fin_txt.contains("FIR <= 8"), "FIN 18 shows Fura-Luva FIR <= 8")

	var dri_txt: String = AttributeFormulasScript.format_attribute_effect("dri", 14, false, {"fis": 20})
	assert_true(dri_txt.contains("DRI > DEF") and dri_txt.contains("-1/duelo"), "DRI effect reflects FIS 20 fatigue -1")

	var def_txt: String = AttributeFormulasScript.format_attribute_effect("def", 16, false, {})
	assert_true(def_txt.contains("1.40 c") and def_txt.contains("DRI <= 16"), "DEF 16 shows 1.40c radius & steals <= 16")

	var fis_gk_txt: String = AttributeFormulasScript.format_attribute_effect("fis", 12, true, {"alc": 10})
	assert_true(fis_gk_txt.contains("DEF_GK: 11"), "GK FIS shows derived DEF_GK = floor(0.5*(10+12)) = 11")

	var alc_txt: String = AttributeFormulasScript.format_attribute_effect("alc", 20, true, {"fis": 10})
	assert_true(alc_txt.contains("2.60c") and alc_txt.contains("2.21c"), "GK ALC 20 shows 2.60c base & 2.21c penalty width")

	var fir_txt: String = AttributeFormulasScript.format_attribute_effect("fir", 10, true, {})
	assert_true(fir_txt.contains("Encaixe <= 12") and fir_txt.contains("Fura-Luva >= 20"), "GK FIR 10 shows clean <=12 & pierce >=20")

	# Test allocator limits via CustomizationMenu
	var menu: CustomizationMenuScript = CustomizationMenuScript.new()
	menu.set_storage_path(TMP_MENU_PATH, false)
	menu.build_ui()

	# Zero out players to isolate single-player 95 pts cap & 2 legendaries test
	var team: TeamPresetScript = menu.get_active_preset()
	for idx: int in range(team.players.size()):
		var pl: PlayerPresetScript = team.players[idx]
		pl.mov = 0
		pl.pas = 0
		pl.pot = 0
		pl.fis = 0
		pl.fin = 0
		pl.dri = 0
		pl.def = 0
		pl.alc = 0
		pl.fir = 0
	menu.refresh_all()

	# 1) 2 legendary attributes (18 -> 35 pts each = 70 pts) allowed
	assert_true(bool(menu.set_player_attribute(1, "mov", 18, true)["ok"]), "1st legendary (18) allowed")
	assert_true(bool(menu.set_player_attribute(1, "fin", 18, true)["ok"]), "2nd legendary (18) allowed")
	# 3rd legendary blocked even though total cost would be 105? Let's make sure cost <= 95: set mov=18 (35), fin=18 (35) -> 70; wait 35+35+35=105, so test 18+18=70 + 18 violates either legendary or cost;
	# Test pure 3rd legendary with lower cost? Minimum legendary cost is 18 -> 35 pts, 3 * 35 = 105 > 95,
	# so verify at least one of ERR_TOO_MANY_LEGENDARY_ATTRS or ERR_PLAYER_COST_EXCEEDED blocks it, AND test validator directly for 3 legendaries:
	var third_leg_res: Dictionary = menu.set_player_attribute(1, "pas", 18, true)
	assert_true(not bool(third_leg_res["ok"]), "3rd legendary attribute blocked")
	assert_true(
		str(third_leg_res["error_code"]) == PresetValidatorScript.ERR_TOO_MANY_LEGENDARY_ATTRS
		or str(third_leg_res["error_code"]) == PresetValidatorScript.ERR_PLAYER_COST_EXCEEDED,
		"3rd legendary rejected with proper error code"
	)

	# 2) Player 95 pts cap: mov=20 (45) + fin=20 (45) = 90 pts -> pas=5 (+5 = 95) ok, pas=6 (+6 = 96) blocked
	assert_true(bool(menu.set_player_attribute(1, "mov", 20, true)["ok"]), "MOV 20 (45 pts) allowed")
	assert_true(bool(menu.set_player_attribute(1, "fin", 20, true)["ok"]), "FIN 20 (45 pts) allowed (total 90)")
	assert_true(bool(menu.set_player_attribute(1, "pas", 5, true)["ok"]), "PAS 5 reaches exact 95 pts cap")
	var over_95: Dictionary = menu.set_player_attribute(1, "pas", 6, true)
	assert_true(not bool(over_95["ok"]), "96 pts on single player blocked")
	assert_eq(str(over_95["error_code"]), PresetValidatorScript.ERR_PLAYER_COST_EXCEEDED, "Returns ERR_PLAYER_COST_EXCEEDED")

	# 3) Global 310 pts Salary Cap across roster: 95 (p1) + 95 (p2) + 95 (p3) = 285 -> 25 remaining
	assert_true(bool(menu.set_player_attribute(2, "mov", 20, true)["ok"]), "p2 mov 20")
	assert_true(bool(menu.set_player_attribute(2, "pas", 20, true)["ok"]), "p2 pas 20")
	assert_true(bool(menu.set_player_attribute(2, "pot", 5, true)["ok"]), "p2 pot 5 -> 95")
	assert_true(bool(menu.set_player_attribute(3, "mov", 20, true)["ok"]), "p3 mov 20")
	assert_true(bool(menu.set_player_attribute(3, "def", 20, true)["ok"]), "p3 def 20")
	assert_true(bool(menu.set_player_attribute(3, "fis", 5, true)["ok"]), "p3 fis 5 -> 95 (team=285)")
	assert_true(bool(menu.set_player_attribute(4, "mov", 15, true)["ok"]), "p4 mov 15 (24 pts -> team=309)")
	assert_true(bool(menu.set_player_attribute(4, "pas", 1, true)["ok"]), "p4 pas 1 (+1 -> team=310)")
	var over_310: Dictionary = menu.set_player_attribute(4, "pas", 2, true)
	assert_true(not bool(over_310["ok"]), "311 pts global blocked")
	assert_eq(str(over_310["error_code"]), PresetValidatorScript.ERR_SALARY_CAP_EXCEEDED, "Returns ERR_SALARY_CAP_EXCEEDED")

	# 4) GK cannot equip outfield attributes or outfield skills
	var gk_fin: Dictionary = menu.set_player_attribute(0, "fin", 5, true)
	assert_eq(str(gk_fin["error_code"]), PresetValidatorScript.ERR_WRONG_ROLE_ATTRIBUTE, "GK cannot invest in FIN")
	var gk_out_skill: Dictionary = menu.toggle_player_skill(0, "voleio")
	assert_eq(str(gk_out_skill["error_code"]), PresetValidatorScript.ERR_WRONG_SKILL_SLOT, "GK cannot equip outfield skill")

	# 5) Live effect readout matches team state
	assert_true(menu.get_attribute_effect_text(1, "mov").contains("6.00 casas/turno"), "Live menu readout shows MOV 20 = 6.00 casas/turno")

	menu.free()


# ------------------------------------------------------------------------------
# 4. FormationBoard2D: Own Half Kickoff & Corner Defense <= 2.5 Exclusion
# ------------------------------------------------------------------------------
func test_formation_board_kickoff_corner_attack_and_corner_defense_exclusion() -> void:
	var preset: TeamPresetScript = PresetSerializerScript.create_default_preset("Formacoes", SimConstantsScript.TeamSide.LEFT)
	var board: FormationBoard2DScript = FormationBoard2DScript.new()
	board.bind_preset(preset)

	# Kickoff mode: own half is x in [0, 10]
	board.set_edit_mode(FormationBoard2DScript.EditMode.KICKOFF)
	var ok_ko: Dictionary = board.try_place_player(5, Vector2i(10, 6))
	assert_true(bool(ok_ko["ok"]), "Player 5 can be placed at x=10 (own half)")
	assert_eq(preset.players[5].kickoff_position, Vector2i(10, 6), "Kickoff position updated")

	var bad_mid: Dictionary = board.try_place_player(5, Vector2i(11, 6))
	assert_true(not bool(bad_mid["ok"]), "Midline (11,6) blocked in kickoff editor")
	assert_eq(str(bad_mid["error_code"]), PresetValidatorScript.ERR_FORMATION_NOT_IN_OWN_HALF, "Own half error code returned")

	var bad_opp: Dictionary = board.try_place_player(5, Vector2i(14, 6))
	assert_true(not bool(bad_opp["ok"]), "Opponent half blocked in kickoff editor")

	var bad_dup: Dictionary = board.try_place_player(5, Vector2i(0, 6))
	assert_true(not bool(bad_dup["ok"]), "Occupied cell blocked")
	assert_eq(str(bad_dup["error_code"]), PresetValidatorScript.ERR_DUPLICATE_FORMATION_CELL, "Duplicate cell error returned")

	# Corner Attack mode: free valid unoccupied cell anywhere on pitch
	board.set_edit_mode(FormationBoard2DScript.EditMode.CORNER_ATTACK)
	var ok_ca: Dictionary = board.try_place_player(5, Vector2i(19, 5))
	assert_true(bool(ok_ca["ok"]), "Offensive corner placement allowed in attacking box")
	assert_eq(preset.players[5].corner_attack_position, Vector2i(19, 5), "Corner attack cell updated")

	# Corner Defense mode: block <= 2.5 cells around defensive corner (0,0)
	board.set_edit_mode(FormationBoard2DScript.EditMode.CORNER_DEFENSE)
	board.set_defensive_corner(SimConstantsScript.CORNER_TOP_LEFT)

	var forbidden: Array[Vector2i] = board.get_forbidden_cells()
	assert_true(forbidden.has(Vector2i(0, 0)), "(0,0) in exclusion zone")
	assert_true(forbidden.has(Vector2i(2, 1)), "(2,1) dist=2.236 in exclusion zone")
	assert_true(forbidden.has(Vector2i(0, 2)), "(0,2) dist=2.0 in exclusion zone")
	assert_true(not forbidden.has(Vector2i(2, 2)), "(2,2) dist=2.828 outside exclusion zone")
	assert_true(not forbidden.has(Vector2i(3, 0)), "(3,0) dist=3.0 outside exclusion zone")

	var rej_1: Dictionary = board.try_place_player(1, Vector2i(2, 1))
	assert_true(not bool(rej_1["ok"]), "Placement at (2,1) blocked by <= 2.5 exclusion")
	assert_eq(str(rej_1["error_code"]), PresetValidatorScript.ERR_CORNER_DEFENSE_EXCLUSION_ZONE, "Exclusion zone error code")
	assert_eq(preset.players[1].corner_defense_position, Vector2i(2, 2), "Original legal position preserved on rejection")

	var ok_cd: Dictionary = board.try_place_player(1, Vector2i(2, 3))
	assert_true(bool(ok_cd["ok"]), "Placement at (2,3) dist=3.605 > 2.5 allowed")
	assert_eq(preset.players[1].corner_defense_position, Vector2i(2, 3), "Corner defense cell updated")

	board.free()


# ------------------------------------------------------------------------------
# 5. Remote Preset Persistence (JSON) & PvP Pre-Matchmaking Lock + Kickoff Reveal
# ------------------------------------------------------------------------------
func test_remote_preset_persistence_and_pvp_queue_pre_lock_kickoff_reveal() -> void:
	var persistence: PresetPersistenceScript = PresetPersistenceScript.new(TMP_SERVER_PATH)
	var p_a: TeamPresetScript = PresetSerializerScript.create_default_preset("Alpha", SimConstantsScript.TeamSide.LEFT)
	p_a.club_name = "Alpha United"
	p_a.primary_color = Color(0.10, 0.70, 0.30, 1.0)
	p_a.players[5].player_name = "Alpha Striker"

	var p_b: TeamPresetScript = PresetSerializerScript.create_default_preset("Beta", SimConstantsScript.TeamSide.LEFT)
	p_b.club_name = "Beta Athletic"
	p_b.primary_color = Color(0.90, 0.25, 0.15, 1.0)
	p_b.players[5].player_name = "Beta Striker"

	# Save & reload server JSON persistence
	var save_res: Dictionary = persistence.save_player_presets("uid_alpha", [PresetSerializerScript.to_dict(p_a)])
	assert_true(bool(save_res["ok"]), "Server persistence saved valid preset")
	assert_true(FileAccess.file_exists(TMP_SERVER_PATH), "Server JSON file created")

	var persistence_reloaded: PresetPersistenceScript = PresetPersistenceScript.new(TMP_SERVER_PATH)
	var loaded_alpha: Array[Dictionary] = persistence_reloaded.load_player_presets("uid_alpha")
	assert_eq(loaded_alpha.size(), 1, "Reloaded 1 preset for uid_alpha")
	assert_eq(str(loaded_alpha[0]["club_name"]), "Alpha United", "Reloaded club_name matches")

	# Reject > 3 presets on server persistence
	var d_a: Dictionary = PresetSerializerScript.to_dict(p_a)
	var too_many: Dictionary = persistence_reloaded.save_player_presets("uid_alpha", [d_a, d_a, d_a, d_a])
	assert_true(not bool(too_many["ok"]), "Server persistence rejects > 3 presets")
	assert_eq(str(too_many["error_code"]), PresetPersistenceScript.ERR_MAX_PRESETS_REACHED, "Returns ERR_MAX_PRESETS_REACHED")

	# WsServer remote save/load & PvP Queue Pre-Lock
	var server: WsServerScript = WsServerScript.new()
	var peer_a: int = server.register_virtual_peer()
	var peer_b: int = server.register_virtual_peer()

	server.send_virtual_message(peer_a, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_SAVE_PRESETS,
		{"player_uid": "uid_alpha", "presets": [d_a]}
	))
	var a_save_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_a)
	assert_true(not _find_msg(a_save_msgs, ServerProtocolScript.MSG_PRESETS_SAVED).is_empty(), "Remote save_presets acknowledged")

	server.send_virtual_message(peer_a, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_LOAD_PRESETS,
		{"player_uid": "uid_alpha"}
	))
	var a_load_msgs: Array[Dictionary] = server.pop_virtual_messages(peer_a)
	var loaded_msg: Dictionary = _find_msg(a_load_msgs, ServerProtocolScript.MSG_PRESETS_LOADED)
	assert_eq((loaded_msg["payload"]["presets"] as Array).size(), 1, "Remote load_presets returns saved preset")

	# Invalid preset entering PvP queue is rejected before matchmaking
	var invalid_p: TeamPresetScript = PresetSerializerScript.create_default_preset("Cheat", SimConstantsScript.TeamSide.LEFT)
	invalid_p.players[1].corner_defense_position = Vector2i(0, 1) # <= 2.5 exclusion
	server.send_virtual_message(peer_a, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_QUEUE_ENTER,
		{"player_uid": "uid_alpha", "preset": PresetSerializerScript.to_dict(invalid_p)}
	))
	var rej_q: Dictionary = _find_msg(server.pop_virtual_messages(peer_a), ServerProtocolScript.MSG_QUEUE_REJECTED)
	assert_true(not rej_q.is_empty(), "Invalid preset rejected at queue entry")
	assert_true((rej_q["payload"]["error_codes"] as Array).has(PresetValidatorScript.ERR_CORNER_DEFENSE_EXCLUSION_ZONE), "Queue rejection includes exclusion error")

	# Peer A locks valid preset into queue -> only gets QUEUE_JOINED (no opponent info yet)
	server.send_virtual_message(peer_a, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_QUEUE_ENTER,
		{"player_uid": "uid_alpha", "preset": PresetSerializerScript.to_dict(p_a)}
	))
	var q_msgs_a: Array[Dictionary] = server.pop_virtual_messages(peer_a)
	var joined_q_a: Dictionary = _find_msg(q_msgs_a, ServerProtocolScript.MSG_QUEUE_JOINED)
	assert_true(not joined_q_a.is_empty() and bool(joined_q_a["payload"]["locked"]), "Peer A preset locked in queue")
	assert_true(_find_msg(q_msgs_a, ServerProtocolScript.MSG_MATCH_STARTED).is_empty(), "No match started or preset revealed while waiting")

	# Duplicate queue entry rejected
	server.send_virtual_message(peer_a, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_QUEUE_ENTER,
		{"player_uid": "uid_alpha", "preset": PresetSerializerScript.to_dict(p_a)}
	))
	var dup_q: Dictionary = _find_msg(server.pop_virtual_messages(peer_a), ServerProtocolScript.MSG_QUEUE_REJECTED)
	assert_true((dup_q["payload"]["error_codes"] as Array).has(ServerProtocolScript.ERR_ALREADY_IN_QUEUE), "Duplicate queue entry rejected")

	# Peer B locks valid preset (also built on LEFT -> auto-mirrored to RIGHT!) -> match starts & reveals both presets at kickoff
	server.send_virtual_message(peer_b, ServerProtocolScript.make_message(
		ServerProtocolScript.MSG_QUEUE_ENTER,
		{"player_uid": "uid_beta", "preset": PresetSerializerScript.to_dict(p_b)}
	))
	var match_msgs_a: Array[Dictionary] = server.pop_virtual_messages(peer_a)
	var match_msgs_b: Array[Dictionary] = server.pop_virtual_messages(peer_b)

	assert_true(not _find_msg(match_msgs_a, ServerProtocolScript.MSG_MATCH_FOUND).is_empty(), "Peer A received MATCH_FOUND")
	assert_true(not _find_msg(match_msgs_b, ServerProtocolScript.MSG_MATCH_FOUND).is_empty(), "Peer B received MATCH_FOUND")

	var start_a: Dictionary = _find_msg(match_msgs_a, ServerProtocolScript.MSG_MATCH_STARTED)
	var start_b: Dictionary = _find_msg(match_msgs_b, ServerProtocolScript.MSG_MATCH_STARTED)
	assert_true(not start_a.is_empty() and not start_b.is_empty(), "Both peers received MATCH_STARTED at kickoff")

	var revealed_presets: Dictionary = start_a["payload"]["presets"] as Dictionary
	assert_eq(str(revealed_presets["left"]["club_name"]), "Alpha United", "Left preset revealed at kickoff")
	assert_eq(str(revealed_presets["right"]["club_name"]), "Beta Athletic", "Right preset revealed at kickoff")
	assert_eq(int(revealed_presets["right"]["team_side"]), SimConstantsScript.TeamSide.RIGHT, "Right preset mirrored to RIGHT side")


# ------------------------------------------------------------------------------
# 6. CustomizationMenu Scene Load & Pre-Matchmaking Lock Behavior
# ------------------------------------------------------------------------------
func test_customization_menu_scene_loads_headless_and_locks_editing_in_queue() -> void:
	var packed: PackedScene = ResourceLoader.load("res://client/customization_menu.tscn") as PackedScene
	assert_true(packed != null, "customization_menu.tscn loaded")
	var menu: CustomizationMenuScript = packed.instantiate() as CustomizationMenuScript
	assert_true(menu != null, "CustomizationMenu instantiated")
	menu.set_storage_path(TMP_MENU_PATH, false)
	menu.build_ui()
	menu.refresh_all()

	assert_true(menu.set_club_identity("Meu Tatico", "Estrela FC", Color(0.2, 0.3, 0.8, 1.0), Color(1.0, 1.0, 1.0, 1.0), "diamond_star", "vertical_stripes"), "Club identity edited")
	assert_true(menu.set_player_name(5, "Artilheiro 9"), "Player 5 name edited")

	# Lock for PvP queue -> produces valid MSG_QUEUE_ENTER and freezes all mutations
	var lock_res: Dictionary = menu.lock_preset_for_pvp_queue("player_test")
	assert_true(bool(lock_res["ok"]), "Preset locked for PvP queue")
	assert_true(menu.is_locked_for_queue, "is_locked_for_queue set to true")
	assert_eq(str((lock_res["message"] as Dictionary)["type"]), ServerProtocolScript.MSG_QUEUE_ENTER, "Produces MSG_QUEUE_ENTER message")

	assert_true(not menu.set_club_identity("Hacker", "Hack FC", Color.RED, Color.BLACK, "default", "solid"), "Club editing blocked while locked in queue")
	assert_true(not menu.set_player_name(5, "HackName"), "Player rename blocked while locked in queue")
	assert_true(not bool(menu.set_player_attribute(5, "fin", 10, true)["ok"]), "Attribute change blocked while locked in queue")
	assert_true(not bool(menu.duplicate_current_preset()["ok"]), "Preset duplication blocked while locked in queue")

	# Unlock restores editing
	var unlock_res: Dictionary = menu.unlock_from_pvp_queue()
	assert_true(bool(unlock_res["ok"]), "Queue cancelled")
	assert_true(not menu.is_locked_for_queue, "is_locked_for_queue cleared")
	assert_true(menu.set_player_name(5, "Camisa 9"), "Player rename re-enabled after leaving queue")

	menu.free()


# ------------------------------------------------------------------------------
# 7. Dual Kickoff Formations: Com Bola (11,6 taker) & Sem Bola (circle >= 2.0)
# ------------------------------------------------------------------------------
func test_dual_kickoff_formations_validation_board_match_and_migration() -> void:
	var left: TeamPresetScript = PresetSerializerScript.create_default_preset("DualL", SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = PresetSerializerScript.create_default_preset("DualR", SimConstantsScript.TeamSide.RIGHT)

	# 1. Defaults are valid and properly configured
	assert_eq(left.players[5].kickoff_attack_position, Vector2i(11, 6), "Left striker starts on (11,6) for kickoff with ball")
	assert_eq(right.players[5].kickoff_attack_position, Vector2i(11, 6), "Right striker mirrored stays on (11,6)")
	for p: PlayerPresetScript in left.players:
		assert_true(not PresetValidatorScript.is_in_kickoff_exclusion_zone(Vector2(p.kickoff_defense_position)), "Default kickoff_defense clears central circle (<2.0)")
	assert_true(PresetValidatorScript.validate_preset(left).is_valid, "Default left preset passes dual kickoff validation")
	assert_true(PresetValidatorScript.validate_preset(right).is_valid, "Default right preset passes dual kickoff validation")

	# 2. FormationBoard2D: KICKOFF_ATTACK swaps taker & blocks GK; KICKOFF_DEFENSE blocks < 2.0
	var board: FormationBoard2DScript = FormationBoard2DScript.new()
	board.bind_preset(left)
	board.set_edit_mode(FormationBoard2DScript.EditMode.KICKOFF_ATTACK)
	var gk_center: Dictionary = board.try_place_player(0, Vector2i(11, 6))
	assert_true(not bool(gk_center["ok"]), "GK blocked on (11,6) in KICKOFF_ATTACK")
	assert_eq(str(gk_center["error_code"]), PresetValidatorScript.ERR_GK_AT_KICKOFF_SPOT, "ERR_GK_AT_KICKOFF_SPOT returned")

	var swap_res: Dictionary = board.try_place_player(4, Vector2i(11, 6))
	assert_true(bool(swap_res["ok"]), "Outfield player 4 swaps into (11,6)")
	assert_eq(left.players[4].kickoff_attack_position, Vector2i(11, 6), "Player 4 now kickoff taker")
	assert_eq(left.players[5].kickoff_attack_position, Vector2i(9, 4), "Player 5 moved to player 4's old cell")

	board.set_edit_mode(FormationBoard2DScript.EditMode.KICKOFF_DEFENSE)
	var forb: Array[Vector2i] = board.get_forbidden_cells()
	assert_true(forb.has(Vector2i(10, 6)), "(10,6) dist=1.0 inside central exclusion")
	assert_true(forb.has(Vector2i(10, 5)), "(10,5) dist=1.414 inside central exclusion")
	assert_true(not forb.has(Vector2i(9, 6)), "(9,6) dist=2.0 allowed outside central exclusion")
	var bad_def: Dictionary = board.try_place_player(4, Vector2i(10, 6))
	assert_true(not bool(bad_def["ok"]), "Placement inside central circle blocked")
	assert_eq(str(bad_def["error_code"]), PresetValidatorScript.ERR_KICKOFF_DEFENSE_EXCLUSION_ZONE, "ERR_KICKOFF_DEFENSE_EXCLUSION_ZONE returned")
	board.free()

	# 3. MatchState.create_from_presets applies kickoff_attack for kicking team & kickoff_defense for defending team
	var match_state_script: GDScript = load("res://core_sim/match_state.gd") as GDScript
	var match_rules_script: GDScript = load("res://core_sim/match_rules.gd") as GDScript
	var st: Variant = match_state_script.create_from_presets(left, right, 15, SimConstantsScript.TeamSide.LEFT)
	assert_eq(st.players[4].position, Vector2(11.0, 6.0), "Kicking team uses kickoff_attack_position (player 4 at 11,6)")
	assert_true(st.players[4].has_ball, "Taker starts with ball")
	assert_eq(st.players[10].position, Vector2(right.players[4].kickoff_defense_position), "Defending team uses kickoff_defense_position")

	# Flip kickoff to RIGHT via setup_kickoff
	match_rules_script.setup_kickoff(st, SimConstantsScript.TeamSide.RIGHT)
	assert_eq(st.players[11].position, Vector2(11.0, 6.0), "RIGHT striker takes kickoff at (11,6)")
	assert_true(st.players[11].has_ball, "RIGHT taker starts with ball")
	assert_eq(st.players[4].position, Vector2(left.players[4].kickoff_defense_position), "LEFT switches to kickoff_defense_position")

	# 4. Legacy JSON without kickoff_attack_position / kickoff_defense_position auto-migrates cleanly
	var leg_dict: Dictionary = PresetSerializerScript.to_dict(left)
	for pd: Dictionary in leg_dict["players"] as Array:
		pd.erase("kickoff_attack_position")
		pd.erase("kickoff_defense_position")
	var mig_res: Dictionary = PresetSerializerScript.from_json(JSON.stringify(leg_dict))
	assert_true(bool(mig_res["ok"]), "Legacy JSON auto-migrates dual kickoff formations")
	var mig_preset: TeamPresetScript = mig_res["preset"] as TeamPresetScript
	assert_true(PresetValidatorScript.validate_preset(mig_preset).is_valid, "Migrated preset passes full validation")


# ------------------------------------------------------------------------------
# 8. Badge & Uniform expansion: new IDs round-trip + backward compat + PT-BR labels
# ------------------------------------------------------------------------------
func test_badge_uniform_expansion_roundtrip_and_backward_compat() -> void:
	# All new IDs are registered in the serializer arrays
	for bid: String in ["roundel", "winged_crest", "star_spangled", "chevron_shield"]:
		assert_true(PresetSerializerScript.BADGE_IDS.has(bid), "New badge id %s is registered" % bid)
	for pat: String in ["halves", "chest_band", "chevron", "raglan_sleeves"]:
		assert_true(PresetSerializerScript.UNIFORM_PATTERNS.has(pat), "New uniform pattern %s is registered" % pat)

	# JSON round-trip preserves every registered badge and pattern
	var preset: TeamPresetScript = PresetSerializerScript.create_default_preset("Expansao", SimConstantsScript.TeamSide.LEFT)
	for bid: String in PresetSerializerScript.BADGE_IDS:
		preset.badge_id = bid
		var res: Dictionary = PresetSerializerScript.from_json(PresetSerializerScript.to_json(preset, false))
		assert_true(bool(res["ok"]), "JSON roundtrip ok for badge %s" % bid)
		assert_eq((res["preset"] as TeamPresetScript).badge_id, bid, "Badge %s preserved in roundtrip" % bid)
	for pat: String in PresetSerializerScript.UNIFORM_PATTERNS:
		preset.uniform_pattern = pat
		var res2: Dictionary = PresetSerializerScript.from_json(PresetSerializerScript.to_json(preset, false))
		assert_true(bool(res2["ok"]), "JSON roundtrip ok for pattern %s" % pat)
		assert_eq((res2["preset"] as TeamPresetScript).uniform_pattern, pat, "Pattern %s preserved in roundtrip" % pat)

	# Share code round-trip preserves new IDs too
	preset.badge_id = "star_spangled"
	preset.uniform_pattern = "raglan_sleeves"
	var code: String = PresetSerializerScript.export_share_code(preset)
	var imp: Dictionary = PresetSerializerScript.import_share_code(code, false)
	assert_true(bool(imp["ok"]), "Share code with new ids imports cleanly")
	var imp_preset: TeamPresetScript = imp["preset"] as TeamPresetScript
	assert_eq(imp_preset.badge_id, "star_spangled", "Share code preserves new badge id")
	assert_eq(imp_preset.uniform_pattern, "raglan_sleeves", "Share code preserves new uniform pattern")

	# Backward compat: legacy "color_block" pattern is not in the list and falls back to "solid"
	preset.uniform_pattern = "color_block"
	var legacy: Dictionary = PresetSerializerScript.from_json(PresetSerializerScript.to_json(preset, false))
	assert_true(bool(legacy["ok"]), "Legacy color_block JSON still parses")
	assert_eq((legacy["preset"] as TeamPresetScript).uniform_pattern, "solid", "Legacy color_block falls back to solid")

	# Backward compat: unknown badge id is preserved as-is (renderer falls back gracefully)
	preset.badge_id = "mystery_badge"
	var legacy_badge: Dictionary = PresetSerializerScript.from_json(PresetSerializerScript.to_json(preset, false))
	assert_true(bool(legacy_badge["ok"]), "Unknown badge id JSON still parses")
	assert_eq((legacy_badge["preset"] as TeamPresetScript).badge_id, "mystery_badge", "Unknown badge id preserved as-is")

	# Menu label helpers return PT-BR labels for registered ids and pass through unknown ones
	assert_eq(CustomizationMenuScript._badge_label("shield_classic"), "Escudo Clássico", "PT-BR badge label for shield_classic")
	assert_eq(CustomizationMenuScript._badge_label("star_spangled"), "Espangado de Estrelas", "PT-BR badge label for star_spangled")
	assert_eq(CustomizationMenuScript._badge_label("default"), "Padrão", "PT-BR badge label for default")
	assert_eq(CustomizationMenuScript._badge_label("mystery_badge"), "mystery_badge", "Unknown badge id passes through")
	assert_eq(CustomizationMenuScript._uniform_pattern_label("solid"), "Sólido", "PT-BR pattern label for solid")
	assert_eq(CustomizationMenuScript._uniform_pattern_label("raglan_sleeves"), "Mangas Raglan", "PT-BR pattern label for raglan_sleeves")
	assert_eq(CustomizationMenuScript._uniform_pattern_label("color_block"), "color_block", "Legacy pattern id passes through")
