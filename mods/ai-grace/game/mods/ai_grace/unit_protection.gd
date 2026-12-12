extends RefCounted

const DAMAGE_RESERVE := 1_000_000.0
const SkirmishTools := preload("skirmish_tools.gd")

var _protected := {}


func apply(game: Node, all_sides := false) -> void:
	var supply: Node = game.get("supply")
	var active := {}
	for units: Variant in [game.get("soldiers"), game.get("vehicles"), supply.get("fobs"), supply.get("facilities")]:
		if not units is Array:
			continue
		for unit: Node in units:
			if not is_instance_valid(unit) or (not all_sides and not SkirmishTools.player_unit(game, unit)):
				continue
			var hp: Variant = unit.get("hp")
			if not (hp is float or hp is int):
				continue
			if not all_sides and unit.get("downed") and unit.get("captor") == null and unit.has_method(&"revive"):
				unit.call(&"revive")
				hp = unit.get("hp")
			if float(hp) <= 0.0:
				continue
			var id := unit.get_instance_id()
			active[id] = true
			if not _protected.has(id):
				_protected[id] = [unit, hp, unit.get("invulnerable")]
			if _protected[id][2] is bool:
				unit.set("invulnerable", true)
			elif float(hp) < DAMAGE_RESERVE:
				unit.set("hp", DAMAGE_RESERVE)
			if not all_sides and unit.has_method(&"gear_damaged") and bool(unit.call(&"gear_damaged")):
				unit.call(&"repair_gear")
	for id in _protected.keys():
		if not active.has(id):
			_restore(_protected[id])
			_protected.erase(id)


func clear() -> void:
	for record: Array in _protected.values():
		_restore(record)
	_protected.clear()


static func _restore(record: Array) -> void:
	var unit: Node = record[0]
	if not is_instance_valid(unit) or unit.is_queued_for_deletion():
		return
	if record[2] is bool:
		unit.set("invulnerable", record[2])
	elif not bool(unit.get("dead")):
		unit.set("hp", record[1])
