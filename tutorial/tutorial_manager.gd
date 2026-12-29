class_name TutorialManager
extends RefCounted

## Interactive 3-lesson Tutorial runner built cleanly on top of LocalMatchHost Sandbox
## (GDD v1.7 Section 8.3).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TeamPresetScript: GDScript = preload("res://core_sim/team_preset.gd")
const PresetSerializerScript: GDScript = preload("res://core_sim/preset_serializer.gd")
const TurnOrdersScript: GDScript = preload("res://core_sim/turn_orders.gd")
const ServerProtocolScript: GDScript = preload("res://server/protocol.gd")
const LocalMatchHostScript: GDScript = preload("res://server/local_match_host.gd")
const TutorialLessonScript: GDScript = preload("res://tutorial/tutorial_lesson.gd")
const Lesson1Script: GDScript = preload("res://tutorial/lesson_1_two_phases.gd")
const Lesson2Script: GDScript = preload("res://tutorial/lesson_2_duel_slide_windup.gd")
const Lesson3Script: GDScript = preload("res://tutorial/lesson_3_offside_dispersion_fin.gd")

var host: LocalMatchHostScript = LocalMatchHostScript.new()
var lessons: Array[TutorialLessonScript] = []
var current_lesson_index: int = -1


func _init() -> void:
	lessons = [
		Lesson1Script.new(),
		Lesson2Script.new(),
		Lesson3Script.new(),
	]


func get_lesson(lesson_number: int) -> TutorialLessonScript:
	var idx: int = lesson_number - 1
	if idx < 0 or idx >= lessons.size():
		return null
	return lessons[idx]


func get_active_lesson() -> TutorialLessonScript:
	if current_lesson_index < 0 or current_lesson_index >= lessons.size():
		return null
	return lessons[current_lesson_index]


func start_lesson(lesson_number: int) -> Dictionary:
	var idx: int = lesson_number - 1
	if idx < 0 or idx >= lessons.size():
		return {"ok": false, "error": "Invalid lesson number %d." % lesson_number}

	var left: TeamPresetScript = PresetSerializerScript.create_default_preset("TutorialPlayer", SimConstantsScript.TeamSide.LEFT)
	var right: TeamPresetScript = PresetSerializerScript.create_default_preset("TutorialCoach", SimConstantsScript.TeamSide.RIGHT)
	# Keep control_both_teams=true cleanly inside Sandbox so TutorialManager feeds scripted opponent orders
	var setup_res: Dictionary = host.setup_sandbox(left, right, true)
	if not bool(setup_res.get("ok", false)):
		return setup_res

	current_lesson_index = idx
	var lesson: TutorialLessonScript = lessons[idx]
	lesson.reset_progress()
	var step_res: Dictionary = lesson.setup_current_step(host)
	return {
		"ok": bool(step_res.get("ok", true)),
		"prompt": lesson.get_current_step_prompt(),
	}


func reset_current_step() -> Dictionary:
	var lesson: TutorialLessonScript = get_active_lesson()
	if lesson == null:
		return {"ok": false}
	var reset_res: Dictionary = host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(ServerProtocolScript.MSG_SANDBOX_RESET_CHECKPOINT)
	)
	host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	host.pop_messages(SimConstantsScript.TeamSide.RIGHT)
	if not bool(reset_res.get("ok", false)):
		return lesson.setup_current_step(host)
	return {"ok": true, "prompt": lesson.get_current_step_prompt()}


func submit_player_orders(player_orders: TurnOrdersScript) -> Dictionary:
	var lesson: TutorialLessonScript = get_active_lesson()
	if lesson == null or host.get_match_state() == null:
		return {"ok": false, "error": "No active tutorial lesson."}

	player_orders.team_id = SimConstantsScript.TeamSide.LEFT
	player_orders.turn_number = host.get_match_state().turn_number
	var left_res: Dictionary = host.send_client_message(
		SimConstantsScript.TeamSide.LEFT,
		ServerProtocolScript.make_message(
			ServerProtocolScript.MSG_SUBMIT_ORDERS,
			{"orders": ServerProtocolScript.turn_orders_to_dict(player_orders)}
		)
	)
	if not bool(left_res.get("ok", false)):
		host.pop_messages(SimConstantsScript.TeamSide.LEFT)
		return {
			"ok": false,
			"error_code": str(left_res.get("error_code", "")),
			"errors": left_res.get("errors", []),
		}

	var opp_orders: TurnOrdersScript = lesson.get_scripted_opponent_orders(host.get_match_state())
	opp_orders.team_id = SimConstantsScript.TeamSide.RIGHT
	opp_orders.turn_number = host.get_match_state().turn_number
	host.send_client_message(
		SimConstantsScript.TeamSide.RIGHT,
		ServerProtocolScript.make_message(
			ServerProtocolScript.MSG_SUBMIT_ORDERS,
			{"orders": ServerProtocolScript.turn_orders_to_dict(opp_orders)}
		)
	)

	var msgs: Array[Dictionary] = host.pop_messages(SimConstantsScript.TeamSide.LEFT)
	host.pop_messages(SimConstantsScript.TeamSide.RIGHT)

	var resolved_packet: Dictionary = {}
	for m: Dictionary in msgs:
		if str(m.get("type", "")) == ServerProtocolScript.MSG_TURN_RESOLVED:
			resolved_packet = (m.get("payload", {}) as Dictionary).get("packet", {}) as Dictionary
			break

	var eval_res: Dictionary = lesson.evaluate_step_result(host.get_match_state(), player_orders, resolved_packet)
	var passed: bool = bool(eval_res.get("passed", false))
	var lesson_done: bool = bool(eval_res.get("lesson_completed", false))
	if passed and not lesson_done:
		lesson.setup_current_step(host)

	return {
		"ok": true,
		"passed": passed,
		"lesson_completed": lesson_done,
		"feedback": str(eval_res.get("feedback", "")),
		"prompt": lesson.get_current_step_prompt(),
		"packet": resolved_packet,
	}


func get_progress_summary() -> Dictionary:
	var completed_count: int = 0
	var statuses: Array[Dictionary] = []
	for l: TutorialLessonScript in lessons:
		if l.completed:
			completed_count += 1
		statuses.append({
			"lesson_number": l.lesson_number,
			"lesson_id": l.lesson_id,
			"title": l.title,
			"step_index": l.step_index,
			"step_count": l.step_count,
			"completed": l.completed,
		})
	return {
		"completed_count": completed_count,
		"total_lessons": lessons.size(),
		"all_completed": completed_count == lessons.size(),
		"lessons": statuses,
	}
