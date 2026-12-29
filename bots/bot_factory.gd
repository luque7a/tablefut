class_name BotFactory
extends RefCounted

## Factory returning one of the 3 scripted Offline Training bot profiles
## (GDD v1.7 Sections 1, 8.3).

const BotBaseScript: GDScript = preload("res://bots/bot_base.gd")
const BotDefensiveCounterScript: GDScript = preload("res://bots/bot_defensive_counter.gd")
const BotPossessionTikiTakaScript: GDScript = preload("res://bots/bot_possession_tiki_taka.gd")
const BotPressSweeperGkScript: GDScript = preload("res://bots/bot_press_sweeper_gk.gd")


static func list_profiles() -> Array[String]:
	return [
		BotBaseScript.PROFILE_DEFENSIVE_COUNTER,
		BotBaseScript.PROFILE_POSSESSION_TIKI_TAKA,
		BotBaseScript.PROFILE_PRESS_SWEEPER_GK,
	]


static func create_bot(profile_id: String) -> BotBaseScript:
	match profile_id:
		BotBaseScript.PROFILE_DEFENSIVE_COUNTER:
			return BotDefensiveCounterScript.new()
		BotBaseScript.PROFILE_POSSESSION_TIKI_TAKA:
			return BotPossessionTikiTakaScript.new()
		BotBaseScript.PROFILE_PRESS_SWEEPER_GK:
			return BotPressSweeperGkScript.new()
		_:
			return BotDefensiveCounterScript.new()
