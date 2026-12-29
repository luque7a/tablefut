class_name TurnRecorder
extends RefCounted

## Records 20 Hz quantized position samples (int16 x1000) and sub-tick (1/60s)
## discrete events during a CoreSim turn (GDD v1.7 Sections 7.2 & 8.1).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const MatchStateScript: GDScript = preload("res://core_sim/match_state.gd")
const PlayerStateScript: GDScript = preload("res://core_sim/player_state.gd")


class PlayerSample:
	extends RefCounted

	var player_id: int = -1
	var x_q: int = 0
	var y_q: int = 0
	var has_ball: bool = false


class SampleFrame:
	extends RefCounted

	var tick: int = 0
	var time: float = 0.0
	var ball_x_q: int = 0
	var ball_y_q: int = 0
	var ball_owner_id: int = -1
	var ball_airborne: bool = false
	var players: Array[PlayerSample] = []


class RecordedEvent:
	extends RefCounted

	var tick: int = 0
	var time: float = 0.0
	var seq: int = 0
	var event_type: String = ""
	var actor_id: int = -1
	var target_id: int = -1
	var x_q: int = 0
	var y_q: int = 0


var turn_number: int = 1
var half: int = 1
var turn_seed: int = 0
var ticks_simulated: int = 0
var duration: float = 0.0
var score_left: int = 0
var score_right: int = 0
var ended_by_stoppage: bool = false
var stoppage_reason: String = ""
var next_set_piece: int = SimConstantsScript.SetPieceType.NONE

var samples: Array[SampleFrame] = []
var events: Array[RecordedEvent] = []


static func quantize_coord(val: float) -> int:
	return clampi(int(round(val * SimConstantsScript.POSITION_QUANT_SCALE)), -32768, 32767)


static func dequantize_coord(q: int) -> float:
	return float(q) / SimConstantsScript.POSITION_QUANT_SCALE


func clear() -> void:
	samples.clear()
	events.clear()
	ticks_simulated = 0
	duration = 0.0
	ended_by_stoppage = false
	stoppage_reason = ""
	next_set_piece = SimConstantsScript.SetPieceType.NONE


func begin_turn(state: MatchStateScript) -> void:
	clear()
	if state == null:
		return
	turn_number = state.turn_number
	half = state.half
	turn_seed = state.turn_seed
	score_left = state.score_left
	score_right = state.score_right
	record_tick_if_due(0, state, true)


func record_tick_if_due(tick: int, state: MatchStateScript, force: bool = false) -> void:
	if state == null:
		return
	if not force and (tick % SimConstantsScript.TICKS_PER_SAMPLE) != 0:
		return
	if not samples.is_empty() and samples[samples.size() - 1].tick == tick:
		return

	var frame: SampleFrame = SampleFrame.new()
	frame.tick = tick
	frame.time = float(tick) * SimConstantsScript.FIXED_DT
	frame.ball_x_q = quantize_coord(state.ball.position.x)
	frame.ball_y_q = quantize_coord(state.ball.position.y)
	frame.ball_owner_id = state.ball.owner_id
	frame.ball_airborne = state.ball.is_airborne

	for p: PlayerStateScript in state.players:
		if p == null:
			continue
		var ps: PlayerSample = PlayerSample.new()
		ps.player_id = p.player_id
		ps.x_q = quantize_coord(p.position.x)
		ps.y_q = quantize_coord(p.position.y)
		ps.has_ball = p.has_ball
		frame.players.append(ps)

	samples.append(frame)


func finish_turn(state: MatchStateScript, turn_result: RefCounted) -> void:
	if state == null or turn_result == null:
		return

	ticks_simulated = int(turn_result.get("ticks_simulated"))
	duration = float(turn_result.get("duration"))
	score_left = state.score_left
	score_right = state.score_right
	ended_by_stoppage = bool(turn_result.get("ended_by_stoppage"))
	stoppage_reason = str(turn_result.get("stoppage_reason"))
	next_set_piece = int(turn_result.get("next_set_piece"))

	# Ensure final tick sample is captured
	record_tick_if_due(ticks_simulated, state, true)

	events.clear()
	var raw_events: Array = turn_result.get("events") as Array
	for idx: int in range(raw_events.size()):
		var ev: Variant = raw_events[idx]
		if ev == null:
			continue
		var rec: RecordedEvent = RecordedEvent.new()
		rec.tick = int(ev.get("tick"))
		rec.time = float(ev.get("time"))
		rec.seq = idx
		rec.event_type = str(ev.get("event_type"))
		rec.actor_id = int(ev.get("actor_id"))
		rec.target_id = int(ev.get("target_id"))
		var pos: Vector2 = ev.get("position") as Vector2
		rec.x_q = quantize_coord(pos.x)
		rec.y_q = quantize_coord(pos.y)
		events.append(rec)

	var eps: float = SimConstantsScript.EPSILON * 0.01
	events.sort_custom(func(a: RecordedEvent, b: RecordedEvent) -> bool:
		if absf(a.time - b.time) > eps:
			return a.time < b.time
		if a.tick != b.tick:
			return a.tick < b.tick
		return a.seq < b.seq
	)
