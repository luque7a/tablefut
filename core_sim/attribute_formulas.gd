class_name AttributeFormulas
extends RefCounted

## Explicit 0-20 -> pitch formulas for Outfield (MOV, PAS, POT, FIN, DRI, DEF, FIS)
## and Goalkeeper (MOV, ALC, FIR, PAS, POT, FIS, plus DEF_GK & DRI_GK) per GDD v1.7.

const SimConstantsScript: GDScript = preload("res://core_sim/sim_constants.gd")


static func mov_budget(mov: int) -> float:
	return 2.0 + 0.20 * float(mov)


static func slide_tackle_distance(mov: int) -> float:
	return mov_budget(mov) - 1.0


static func ground_pass_comfortable_range(pas: int) -> float:
	return minf(10.0, 4.0 + 0.3 * float(pas))


static func pass_dispersion_short_accuracy(pas: int) -> float:
	return lerpf(0.75, 0.95, float(pas) / 20.0)


static func pass_dispersion_medium_accuracy(pas: int) -> float:
	return lerpf(0.45, 0.80, float(pas) / 20.0)


static func pass_dispersion_extreme_accuracy(pas: int) -> float:
	return lerpf(0.10, 0.35, float(pas) / 20.0)


static func pass_exact_accuracy(pas: int, distance: float, is_high_pass: bool) -> float:
	var eps: float = SimConstantsScript.EPSILON
	if not is_high_pass and distance <= ground_pass_comfortable_range(pas) + eps:
		return 1.0
	if distance <= 4.0 + eps:
		return pass_dispersion_short_accuracy(pas)
	if distance <= 10.0 + eps:
		return pass_dispersion_medium_accuracy(pas)
	return pass_dispersion_extreme_accuracy(pas)


static func pass_dispersion_radius(pas: int, distance: float, is_high_pass: bool) -> int:
	var eps: float = SimConstantsScript.EPSILON
	if not is_high_pass and distance <= ground_pass_comfortable_range(pas) + eps:
		return 0
	if distance <= 10.0 + eps:
		return 1
	return 2


static func ball_speed(pot: int) -> float:
	return 6.0 + 0.30 * float(pot)


static func high_pass_ball_speed(pot: int) -> float:
	return 0.70 * ball_speed(pot)


static func max_ground_pass_distance(pot: int) -> float:
	return 6.0 + 0.30 * float(pot)


static func max_high_pass_distance(pot: int) -> float:
	return 9.0 + 0.35 * float(pot)


static func max_pass_distance(pot: int, is_high_pass: bool) -> float:
	return max_high_pass_distance(pot) if is_high_pass else max_ground_pass_distance(pot)


static func shot_accuracy(fin: int, distance: float) -> float:
	var eps: float = SimConstantsScript.EPSILON
	if distance <= 5.0 + eps:
		return lerpf(0.85, 1.00, float(fin) / 20.0)
	if distance <= 10.0 + eps:
		return lerpf(0.60, 0.95, float(fin) / 20.0)
	return lerpf(0.25, 0.65, float(fin) / 20.0)


static func effective_fin(fin_base: int, distance: float) -> int:
	var excess: float = maxf(0.0, distance - 6.0)
	var penalty: int = int(floor((excess + 1e-9) / 2.0))
	return maxi(0, fin_base - penalty)


static func resolve_gk_vs_fin(fin_eff: int, fir: int) -> int:
	if fin_eff >= fir + 10:
		return SimConstantsScript.GkSaveOutcome.PIERCE_GOAL
	if fin_eff > fir + 2:
		return SimConstantsScript.GkSaveOutcome.REBOUND
	return SimConstantsScript.GkSaveOutcome.CLEAN_CATCH


static func gk_rebound_distance(fin_eff: int, fir: int) -> float:
	return minf(4.0, 2.0 + 0.25 * float(fin_eff - fir))


static func interception_radius(def_val: int) -> float:
	if def_val <= 4:
		return 0.8
	if def_val <= 9:
		return 1.0
	if def_val <= 15:
		return 1.25
	if def_val <= 18:
		return 1.4
	return 1.5


static func dribbler_wins_duel(effective_dri: int, defender_def: int) -> bool:
	return effective_dri > defender_def


static func double_team_def(primary_def: int, secondary_def: int) -> int:
	return primary_def + int(floor(0.5 * float(secondary_def)))


static func dribble_fatigue_per_duel(fis: int) -> int:
	if fis < 10:
		return 3
	if fis < 20:
		return 2
	return 1


static func effective_dri_after_duels(dri: int, fis: int, duels_won_this_turn: int) -> int:
	var fatigue: int = maxi(0, duels_won_this_turn) * dribble_fatigue_per_duel(fis)
	return maxi(0, dri - fatigue)


static func gk_base_zone_width(alc: int) -> float:
	return 1.0 + 0.08 * float(alc)


static func gk_effective_zone_width(alc: int, shot_distance: float, has_ponte: bool = false) -> float:
	var scale: float = clampf(shot_distance / 8.0, 0.45, 1.10)
	var raw_width: float = gk_base_zone_width(alc) * scale
	if has_ponte:
		return minf(3.4, raw_width * 1.30)
	return minf(2.8, raw_width)


static func gk_dive_reaction_time(alc: int) -> float:
	return lerpf(0.16, 0.06, float(clampi(alc, 0, 20)) / 20.0)


static func gk_dive_speed(alc: int, mov: int, has_ponte: bool = false) -> float:
	var base: float = 2.60 + 0.09 * float(clampi(alc, 0, 20)) + 0.05 * float(clampi(mov, 0, 20))
	return base * (1.20 if has_ponte else 1.0)


static func gk_dive_max_distance(alc: int, has_ponte: bool = false) -> float:
	var base: float = 0.85 + 0.055 * float(clampi(alc, 0, 20))
	return base * (1.30 if has_ponte else 1.0)


static func gk_diving_zone_width(
	alc: int,
	shot_distance: float,
	has_ponte: bool = false,
	dive_distance_moved: float = 0.0
) -> float:
	var min_w: float = 1.10 if has_ponte else 0.90
	var base_w: float = gk_effective_zone_width(alc, shot_distance, has_ponte)
	return maxf(min_w, base_w - 2.0 * maxf(0.0, dive_distance_moved))


static func compute_gk_dive_target(
	gk_pos: Vector2,
	shot_origin: Vector2,
	shot_target: Vector2,
	own_pa: Rect2
) -> Vector2:
	var ab: Vector2 = shot_target - shot_origin
	var ab_len_sq: float = ab.length_squared()
	var proj: Vector2 = shot_target
	if ab_len_sq > 1e-12:
		var t: float = clampf((gk_pos - shot_origin).dot(ab) / ab_len_sq, 0.0, 1.0)
		proj = shot_origin + ab * t
	proj.y = clampf(proj.y, SimConstantsScript.GOAL_MIN_Y - 0.25, SimConstantsScript.GOAL_MAX_Y + 0.25)
	proj.x = clampf(proj.x, own_pa.position.x, own_pa.end.x)
	proj.y = clampf(proj.y, own_pa.position.y, own_pa.end.y)
	return proj


static func gk_penalty_zone_width(alc: int) -> float:
	return 0.85 * gk_base_zone_width(alc)


static func gk_derived_def(alc: int, fis: int) -> int:
	return int(floor(0.5 * float(alc + fis)))


static func gk_derived_dri(pas: int, mov: int) -> int:
	return int(floor(0.5 * float(pas + mov)))


static func get_attribute_effect_metrics(
	attr_key: String,
	value: int,
	is_goalkeeper: bool,
	peer_attrs: Dictionary = {}
) -> Dictionary:
	var key: String = attr_key.to_lower()
	var v: int = clampi(value, SimConstantsScript.ATTR_MIN, SimConstantsScript.ATTR_MAX)
	var pas_val: int = clampi(int(peer_attrs.get("pas", 0)), SimConstantsScript.ATTR_MIN, SimConstantsScript.ATTR_MAX)
	var mov_val: int = clampi(int(peer_attrs.get("mov", 0)), SimConstantsScript.ATTR_MIN, SimConstantsScript.ATTR_MAX)
	var alc_val: int = clampi(int(peer_attrs.get("alc", 0)), SimConstantsScript.ATTR_MIN, SimConstantsScript.ATTR_MAX)
	var fis_val: int = clampi(int(peer_attrs.get("fis", 0)), SimConstantsScript.ATTR_MIN, SimConstantsScript.ATTR_MAX)

	match key:
		"mov":
			var metrics: Dictionary = {
				"attribute": "mov",
				"value": v,
				"mov_budget": mov_budget(v),
				"slide_tackle_distance": slide_tackle_distance(v),
			}
			if is_goalkeeper:
				metrics["dri_gk"] = gk_derived_dri(pas_val, v)
			return metrics
		"pas":
			var metrics_pas: Dictionary = {
				"attribute": "pas",
				"value": v,
				"comfortable_ground_range": ground_pass_comfortable_range(v),
				"short_accuracy_pct": pass_dispersion_short_accuracy(v) * 100.0,
				"medium_accuracy_pct": pass_dispersion_medium_accuracy(v) * 100.0,
				"extreme_accuracy_pct": pass_dispersion_extreme_accuracy(v) * 100.0,
			}
			if is_goalkeeper:
				metrics_pas["dri_gk"] = gk_derived_dri(v, mov_val)
			return metrics_pas
		"pot":
			return {
				"attribute": "pot",
				"value": v,
				"ball_speed": ball_speed(v),
				"high_pass_speed": high_pass_ball_speed(v),
				"max_ground_pass_distance": max_ground_pass_distance(v),
				"max_high_pass_distance": max_high_pass_distance(v),
			}
		"fin":
			return {
				"attribute": "fin",
				"value": v,
				"short_shot_pct": shot_accuracy(v, 4.0) * 100.0,
				"medium_shot_pct": shot_accuracy(v, 8.0) * 100.0,
				"long_shot_pct": shot_accuracy(v, 12.0) * 100.0,
				"pierce_max_fir": v - 10,
				"decay_per_2_cells_after_6": 1,
			}
		"dri":
			return {
				"attribute": "dri",
				"value": v,
				"beats_def_up_to": v - 1,
				"fatigue_per_duel": dribble_fatigue_per_duel(fis_val),
			}
		"def":
			return {
				"attribute": "def",
				"value": v,
				"interception_radius": interception_radius(v),
				"steals_dri_up_to": v,
			}
		"fis":
			var metrics_fis: Dictionary = {
				"attribute": "fis",
				"value": v,
				"contest_window_s": SimConstantsScript.FIS_CONTEST_WINDOW,
				"dribble_fatigue_per_duel": dribble_fatigue_per_duel(v),
			}
			if is_goalkeeper:
				metrics_fis["def_gk"] = gk_derived_def(alc_val, v)
			return metrics_fis
		"alc":
			return {
				"attribute": "alc",
				"value": v,
				"gk_base_width": gk_base_zone_width(v),
				"gk_width_at_8": gk_effective_zone_width(v, 8.0, false),
				"gk_width_cap": 2.8,
				"gk_ponte_cap": 3.4,
				"gk_penalty_width": gk_penalty_zone_width(v),
				"def_gk": gk_derived_def(v, fis_val),
			}
		"fir":
			return {
				"attribute": "fir",
				"value": v,
				"clean_catch_max_fin_ef": v + 2,
				"rebound_min_fin_ef": v + 3,
				"rebound_max_fin_ef": v + 9,
				"pierce_min_fin_ef": v + 10,
				"rebound_speed": SimConstantsScript.SPEED_BALL_DEFLECTION,
			}
		_:
			return {"attribute": key, "value": v}


static func format_attribute_effect(
	attr_key: String,
	value: int,
	is_goalkeeper: bool,
	peer_attrs: Dictionary = {}
) -> String:
	var m: Dictionary = get_attribute_effect_metrics(attr_key, value, is_goalkeeper, peer_attrs)
	match attr_key.to_lower():
		"mov":
			var base_txt: String = "%.2f casas/turno | Carrinho: %.2f casas" % [
				float(m.get("mov_budget", 2.0)),
				float(m.get("slide_tackle_distance", 1.0)),
			]
			if is_goalkeeper:
				return "%s | DRI_GK: %d" % [base_txt, int(m.get("dri_gk", 0))]
			return base_txt
		"pas":
			var pas_txt: String = "Rasteiro 100%% <= %.1fc | Disp C/M/E: %.0f%%/%.0f%%/%.0f%%" % [
				float(m.get("comfortable_ground_range", 4.0)),
				float(m.get("short_accuracy_pct", 75.0)),
				float(m.get("medium_accuracy_pct", 45.0)),
				float(m.get("extreme_accuracy_pct", 10.0)),
			]
			if is_goalkeeper:
				return "%s | DRI_GK: %d" % [pas_txt, int(m.get("dri_gk", 0))]
			return pas_txt
		"pot":
			return "Bola: %.2f c/s | Passe R/A: %.1f/%.1fc" % [
				float(m.get("ball_speed", 6.0)),
				float(m.get("max_ground_pass_distance", 6.0)),
				float(m.get("max_high_pass_distance", 9.0)),
			]
		"fin":
			var pierce_txt: String = "FIR <= %d" % int(m.get("pierce_max_fir", -10)) if int(m.get("pierce_max_fir", -10)) >= 0 else "N/A (FIN < 10)"
			return "Alvo C/M/L: %.0f%%/%.0f%%/%.0f%% | Fura-Luva: %s | -1/2c >6c" % [
				float(m.get("short_shot_pct", 85.0)),
				float(m.get("medium_shot_pct", 60.0)),
				float(m.get("long_shot_pct", 25.0)),
				pierce_txt,
			]
		"dri":
			return "Vence duelo se DRI > DEF (<= %d) | Fadiga: -%d/duelo" % [
				int(m.get("beats_def_up_to", -1)),
				int(m.get("fatigue_per_duel", 3)),
			]
		"def":
			return "Raio Intercep.: %.2f c | Rouba DRI <= %d" % [
				float(m.get("interception_radius", 0.8)),
				int(m.get("steals_dri_up_to", 0)),
			]
		"fis":
			if is_goalkeeper:
				return "Dividida 0,20s | DEF_GK: %d" % [int(m.get("def_gk", 0))]
			return "Dividida 0,20s | Fadiga drible: -%d/duelo" % [int(m.get("dribble_fatigue_per_duel", 3))]
		"alc":
			return "Zona GK: %.2fc (8c: %.2fc, teto 2.8/3.4) | Pen: %.2fc | DEF_GK: %d" % [
				float(m.get("gk_base_width", 1.0)),
				float(m.get("gk_width_at_8", 1.0)),
				float(m.get("gk_penalty_width", 0.85)),
				int(m.get("def_gk", 0)),
			]
		"fir":
			return "Encaixe <= %d | Rebote %d..%d (6,0 c/s) | Fura-Luva >= %d" % [
				int(m.get("clean_catch_max_fin_ef", 2)),
				int(m.get("rebound_min_fin_ef", 3)),
				int(m.get("rebound_max_fin_ef", 9)),
				int(m.get("pierce_min_fin_ef", 10)),
			]
		_:
			return str(m.get("value", 0))
