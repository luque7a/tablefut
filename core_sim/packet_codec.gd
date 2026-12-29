class_name PacketCodec
extends RefCounted

## Binary & Dictionary packet codec for 20 Hz quantized samples (int16 x1000)
## and sub-tick (1/60s) discrete events (GDD v1.7 Sections 7.2 & 8.1).

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")
const TurnRecorderScript: GDScript = preload("res://core_sim/turn_recorder.gd")

const PACKET_MAGIC: int = 0x54545331 # "TTS1"
const PACKET_VERSION: int = 1


static func quantize_coord(val: float) -> int:
	return TurnRecorderScript.quantize_coord(val)


static func dequantize_coord(q: int) -> float:
	return TurnRecorderScript.dequantize_coord(q)


static func quantize_vec2(v: Vector2) -> Vector2i:
	return Vector2i(quantize_coord(v.x), quantize_coord(v.y))


static func dequantize_vec2(q: Vector2i) -> Vector2:
	return Vector2(dequantize_coord(q.x), dequantize_coord(q.y))


static func encode_turn_packet(recorder: TurnRecorderScript) -> PackedByteArray:
	if recorder == null:
		return PackedByteArray()

	var peer: StreamPeerBuffer = StreamPeerBuffer.new()
	peer.big_endian = false

	# Header
	peer.put_u32(PACKET_MAGIC)
	peer.put_u8(PACKET_VERSION)
	peer.put_u16(clampi(recorder.turn_number, 0, 65535))
	peer.put_u8(clampi(recorder.half, 0, 255))
	peer.put_64(recorder.turn_seed)
	peer.put_u16(clampi(recorder.ticks_simulated, 0, 65535))
	peer.put_u32(maxi(0, int(round(recorder.duration * 1000000.0))))
	peer.put_u8(clampi(recorder.score_left, 0, 255))
	peer.put_u8(clampi(recorder.score_right, 0, 255))
	peer.put_u8(1 if recorder.ended_by_stoppage else 0)
	peer.put_u8(clampi(recorder.next_set_piece, 0, 255))
	peer.put_utf8_string(recorder.stoppage_reason)

	# 20 Hz Samples
	peer.put_u16(recorder.samples.size())
	for frame: TurnRecorderScript.SampleFrame in recorder.samples:
		peer.put_u16(clampi(frame.tick, 0, 65535))
		peer.put_16(clampi(frame.ball_x_q, -32768, 32767))
		peer.put_16(clampi(frame.ball_y_q, -32768, 32767))
		peer.put_8(clampi(frame.ball_owner_id, -128, 127))
		peer.put_u8(1 if frame.ball_airborne else 0)
		peer.put_u8(clampi(frame.players.size(), 0, 255))
		for ps: TurnRecorderScript.PlayerSample in frame.players:
			peer.put_8(clampi(ps.player_id, -128, 127))
			peer.put_16(clampi(ps.x_q, -32768, 32767))
			peer.put_16(clampi(ps.y_q, -32768, 32767))
			peer.put_u8(1 if ps.has_ball else 0)

	# Sub-tick Discrete Events
	peer.put_u16(recorder.events.size())
	for ev: TurnRecorderScript.RecordedEvent in recorder.events:
		peer.put_u16(clampi(ev.tick, 0, 65535))
		peer.put_u32(maxi(0, int(round(ev.time * 1000000.0))))
		peer.put_utf8_string(ev.event_type)
		peer.put_8(clampi(ev.actor_id, -128, 127))
		peer.put_8(clampi(ev.target_id, -128, 127))
		peer.put_16(clampi(ev.x_q, -32768, 32767))
		peer.put_16(clampi(ev.y_q, -32768, 32767))

	return peer.data_array


static func decode_turn_packet(bytes: PackedByteArray) -> TurnRecorderScript:
	if bytes.size() < 24:
		return null

	var peer: StreamPeerBuffer = StreamPeerBuffer.new()
	peer.big_endian = false
	peer.data_array = bytes

	var magic: int = peer.get_u32()
	if magic != PACKET_MAGIC:
		return null
	var version: int = peer.get_u8()
	if version != PACKET_VERSION:
		return null

	var rec: TurnRecorderScript = TurnRecorderScript.new()
	rec.turn_number = peer.get_u16()
	rec.half = peer.get_u8()
	rec.turn_seed = peer.get_64()
	rec.ticks_simulated = peer.get_u16()
	rec.duration = float(peer.get_u32()) / 1000000.0
	rec.score_left = peer.get_u8()
	rec.score_right = peer.get_u8()
	rec.ended_by_stoppage = (peer.get_u8() != 0)
	rec.next_set_piece = peer.get_u8()
	rec.stoppage_reason = peer.get_utf8_string()

	if peer.get_available_bytes() < 2:
		return null
	var sample_count: int = peer.get_u16()
	for _s_idx: int in range(sample_count):
		if peer.get_available_bytes() < 9:
			return null
		var frame: TurnRecorderScript.SampleFrame = TurnRecorderScript.SampleFrame.new()
		frame.tick = peer.get_u16()
		frame.time = float(frame.tick) * SimConstantsScript.FIXED_DT
		frame.ball_x_q = peer.get_16()
		frame.ball_y_q = peer.get_16()
		frame.ball_owner_id = peer.get_8()
		frame.ball_airborne = (peer.get_u8() != 0)
		var p_count: int = peer.get_u8()
		if peer.get_available_bytes() < p_count * 6:
			return null
		for _p_idx: int in range(p_count):
			var ps: TurnRecorderScript.PlayerSample = TurnRecorderScript.PlayerSample.new()
			ps.player_id = peer.get_8()
			ps.x_q = peer.get_16()
			ps.y_q = peer.get_16()
			ps.has_ball = (peer.get_u8() != 0)
			frame.players.append(ps)
		rec.samples.append(frame)

	if peer.get_available_bytes() < 2:
		return null
	var event_count: int = peer.get_u16()
	for e_idx: int in range(event_count):
		if peer.get_available_bytes() < 10:
			return null
		var ev: TurnRecorderScript.RecordedEvent = TurnRecorderScript.RecordedEvent.new()
		ev.tick = peer.get_u16()
		ev.time = float(peer.get_u32()) / 1000000.0
		ev.seq = e_idx
		ev.event_type = peer.get_utf8_string()
		if peer.get_available_bytes() < 6:
			return null
		ev.actor_id = peer.get_8()
		ev.target_id = peer.get_8()
		ev.x_q = peer.get_16()
		ev.y_q = peer.get_16()
		rec.events.append(ev)

	return rec


static func to_dict(recorder: TurnRecorderScript) -> Dictionary:
	if recorder == null:
		return {}
	var sample_list: Array[Dictionary] = []
	for frame: TurnRecorderScript.SampleFrame in recorder.samples:
		var p_list: Array[Dictionary] = []
		for ps: TurnRecorderScript.PlayerSample in frame.players:
			p_list.append({
				"id": ps.player_id,
				"x_q": ps.x_q,
				"y_q": ps.y_q,
				"has_ball": ps.has_ball,
			})
		sample_list.append({
			"tick": frame.tick,
			"time": frame.time,
			"ball_x_q": frame.ball_x_q,
			"ball_y_q": frame.ball_y_q,
			"ball_owner_id": frame.ball_owner_id,
			"ball_airborne": frame.ball_airborne,
			"players": p_list,
		})

	var event_list: Array[Dictionary] = []
	for ev: TurnRecorderScript.RecordedEvent in recorder.events:
		event_list.append({
			"tick": ev.tick,
			"time": ev.time,
			"seq": ev.seq,
			"type": ev.event_type,
			"actor_id": ev.actor_id,
			"target_id": ev.target_id,
			"x_q": ev.x_q,
			"y_q": ev.y_q,
		})

	return {
		"version": PACKET_VERSION,
		"turn_number": recorder.turn_number,
		"half": recorder.half,
		"turn_seed": recorder.turn_seed,
		"ticks_simulated": recorder.ticks_simulated,
		"duration": recorder.duration,
		"score_left": recorder.score_left,
		"score_right": recorder.score_right,
		"ended_by_stoppage": recorder.ended_by_stoppage,
		"stoppage_reason": recorder.stoppage_reason,
		"next_set_piece": recorder.next_set_piece,
		"samples": sample_list,
		"events": event_list,
	}


static func from_dict(data: Dictionary) -> TurnRecorderScript:
	if data.is_empty():
		return null
	var rec: TurnRecorderScript = TurnRecorderScript.new()
	rec.turn_number = int(data.get("turn_number", 1))
	rec.half = int(data.get("half", 1))
	rec.turn_seed = int(data.get("turn_seed", 0))
	rec.ticks_simulated = int(data.get("ticks_simulated", 0))
	rec.duration = float(data.get("duration", 0.0))
	rec.score_left = int(data.get("score_left", 0))
	rec.score_right = int(data.get("score_right", 0))
	rec.ended_by_stoppage = bool(data.get("ended_by_stoppage", false))
	rec.stoppage_reason = str(data.get("stoppage_reason", ""))
	rec.next_set_piece = int(data.get("next_set_piece", 0))

	var raw_samples: Array = data.get("samples", []) as Array
	for item: Variant in raw_samples:
		var sd: Dictionary = item as Dictionary
		var frame: TurnRecorderScript.SampleFrame = TurnRecorderScript.SampleFrame.new()
		frame.tick = int(sd.get("tick", 0))
		frame.time = float(sd.get("time", float(frame.tick) * SimConstantsScript.FIXED_DT))
		frame.ball_x_q = int(sd.get("ball_x_q", 0))
		frame.ball_y_q = int(sd.get("ball_y_q", 0))
		frame.ball_owner_id = int(sd.get("ball_owner_id", -1))
		frame.ball_airborne = bool(sd.get("ball_airborne", false))
		var raw_players: Array = sd.get("players", []) as Array
		for p_item: Variant in raw_players:
			var pd: Dictionary = p_item as Dictionary
			var ps: TurnRecorderScript.PlayerSample = TurnRecorderScript.PlayerSample.new()
			ps.player_id = int(pd.get("id", -1))
			ps.x_q = int(pd.get("x_q", 0))
			ps.y_q = int(pd.get("y_q", 0))
			ps.has_ball = bool(pd.get("has_ball", false))
			frame.players.append(ps)
		rec.samples.append(frame)

	var raw_events: Array = data.get("events", []) as Array
	for idx: int in range(raw_events.size()):
		var ed: Dictionary = raw_events[idx] as Dictionary
		var ev: TurnRecorderScript.RecordedEvent = TurnRecorderScript.RecordedEvent.new()
		ev.tick = int(ed.get("tick", 0))
		ev.time = float(ed.get("time", 0.0))
		ev.seq = int(ed.get("seq", idx))
		ev.event_type = str(ed.get("type", ""))
		ev.actor_id = int(ed.get("actor_id", -1))
		ev.target_id = int(ed.get("target_id", -1))
		ev.x_q = int(ed.get("x_q", 0))
		ev.y_q = int(ed.get("y_q", 0))
		rec.events.append(ev)

	return rec
