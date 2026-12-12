extends RefCounted

# 整编步兵小队列表（对齐原版兵营 SquadCards 编成，点一次直接出一整支小队）
const SQUAD_PRESETS := [
	[0, "Rifle Squad (Full)"],
	[1, "MG Team (Full)"],
	[2, "AT Team (Full)"],
	[3, "Recon Squad (Full)"],
	[4, "Engineer Squad (Full)"],
	[5, "MANPADS Team (Full)"],
	[6, "Mortar Team (Full)"],
	[7, "Sniper Pair (Full)"],
	[8, "ATGM Team (Full)"],
	[9, "Support Squad (Full)"],
	[10, "Special Forces (Full)"],
	[100, "Medevac Team (2)"],
	[101, "Drone Team (2)"],
]
const VEHICLE_NAMES := {
	"TANK": "Faction Default Tank", "APC": "M113 APC", "TRUCK": "Supply Truck",
	"GRAD": "Grad MLRS", "TECHNICAL": "Technical", "ARTILLERY": "Howitzer",
	"HIND": "Mi-24 Hind", "LEOPARD": "Leopard Tank", "BMP": "BMP-3 IFV",
	"BRADLEY": "Bradley IFV", "AMMO": "Ammo Truck", "RADAR": "Radar Vehicle",
	"T90": "T-90 Tank", "SAM": "Air Defence Vehicle", "BRIDGE": "Bridge Layer", "APACHE": "AH-64 Apache",
	"BLACKHAWK": "UH-60 Black Hawk", "MTLB": "MT-LB APC", "TOS": "TOS-1A Heavy MLRS",
	"STRYKER": "Stryker APC", "BTR": "BTR-80 APC", "KOZAK": "Kozak-5 Armoured Vehicle",
	"MAXXPRO": "MaxxPro MRAP", "JEEP": "Jeep", "EXCAVATOR": "Excavator",
	"UGV": "Ground Drone", "SCUD": "Scud Missile Launcher", "T72": "T-72 Tank", "BM13": "BM-13 Katyusha",
}
const SPAWN_ATTEMPTS := 24
const BMPT := 12075
const SkirmishTools := preload("skirmish_tools.gd")

var _vehicle: Script
var _soldier: Script
var _squad_cards: Script
var _facility: Script
var _supply: Script
var _faction: Script
var _zu: Script
var _legacy_pickup := false
var _pickup_available := false
var _vehicle_kinds := {}
var _infantry_kinds := {}
var _production_kinds := PackedInt32Array()
var _spawn_index := 0


func load_for_build() -> bool:
	_vehicle = load("res://scripts/vehicles/vehicle.gd") as Script
	_soldier = load("res://scripts/units/soldier_class.gd") as Script
	_squad_cards = load("res://scripts/logistics/squad_cards.gd") as Script
	_facility = load("res://scripts/logistics/facility.gd") as Script
	_supply = load("res://scripts/logistics/supply_net.gd") as Script
	_faction = load("res://scripts/core/faction.gd") as Script
	if null in [_vehicle, _soldier, _facility, _supply, _faction]:
		return false
	var vehicle_constants := _vehicle.get_script_constant_map()
	_vehicle_kinds = vehicle_constants.get("Kind", {})
	_zu = vehicle_constants.ZU
	_legacy_pickup = not bool(_zu.get("enabled")) or not ResourceLoader.exists("res://Assets/Vehicles/TechnicalZU/technical_glass.png")
	_pickup_available = ResourceLoader.exists(vehicle_constants.OLD_TECHNICAL_SCENE if _legacy_pickup else vehicle_constants.TECHNICAL_SCENE)
	_infantry_kinds = _soldier.get_script_constant_map().get("Kind", {})
	var facilities: Dictionary = _facility.get_script_constant_map().get("Kind", {})
	for kind in ["BARRACKS", "FACTORY", "HELIPAD", "MEDIC_TENT"]:
		if facilities.has(kind):
			_production_kinds.append(int(facilities[kind]))
	return not _vehicle_kinds.is_empty() and not _infantry_kinds.is_empty() and not _production_kinds.is_empty()


func fill_picker(picker: OptionButton, vehicles: bool) -> void:
	if vehicles:
		_refresh_vehicles(picker)
		picker.get_popup().about_to_popup.connect(_refresh_vehicles.bind(picker))
		return
	for entry: Array in SQUAD_PRESETS:
		var cid := int(entry[0])
		var label := str(entry[1])
		if cid < 100 and _squad_cards != null and _squad_cards.has_method(&"men_of"):
			var cnt := int(_squad_cards.call(&"men_of", cid))
			if cnt > 0:
				label = "%s · %d men" % [label, cnt]
		picker.add_item(label, cid)


func _refresh_vehicles(picker: OptionButton) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var game := tree.current_scene
	var team := -1
	if game != null and game.has_method("net_build_match"):
		team = _summon_seat(game, bool(picker.get_meta(&"trainer_enemy", false))).x
	var chinese: bool = team >= 0 and team in Engine.get_meta("community_china_teams",PackedByteArray())
	var mapped: Dictionary = Engine.get_meta("community_china_kinds",{})
	var russian := team >= 0 and int(game.call("faction_of", team)) == int(_faction.get_script_constant_map().Kind.RED) and not chinese
	var selected_id := picker.get_selected_id()
	if not picker.has_meta("china_roster") or picker.get_meta("china_roster") != chinese or picker.get_meta("bmpt_roster", false) != russian:
		picker.clear()
		for key: String in VEHICLE_NAMES:
			if not _vehicle_kinds.has(key): continue
			var id := int(_vehicle_kinds[key])
			if (chinese and mapped.has(id)) or (russian and key == "BRADLEY"): continue
			var missing := key == "TECHNICAL" and not _pickup_available
			picker.add_item(str(VEHICLE_NAMES[key]) + (" (model absent in demo)" if missing else ""), id)
			if missing: picker.set_item_disabled(picker.item_count - 1, true)
		picker.add_item("M142 HIMARS",12871)
		picker.add_item("D-30 Towed Howitzer",12873)
		picker.add_item("Pantsir-S1 air defence vehicle",12872)
		picker.add_item("T-64",12874)
		picker.add_item("BMPT Terminator", BMPT)
		picker.set_meta("china_roster",chinese)
		picker.set_meta("bmpt_roster",russian)
	if Engine.has_meta("community_china_trainer"):
		Engine.get_meta("community_china_trainer").call("add_trainer_models",picker)
	if selected_id >= 0 and picker.get_item_index(selected_id) >= 0:
		picker.select(picker.get_item_index(selected_id))


func set_picker_side(picker: OptionButton, enemy: bool) -> void:
	picker.set_meta(&"trainer_enemy", enemy)
	_refresh_vehicles(picker)

func advance_production(game: Node) -> void:
	var seat := SkirmishTools.player_seat(game)
	if seat.x < 0:
		return
	var team := seat.x
	var force := seat.y
	var supply: Node = game.get("supply")
	var split := bool(supply.call(&"split", team))
	for facility: Node in supply.get("facilities"):
		if not is_instance_valid(facility) or int(facility.get("team")) != team or not facility.get("built") \
				or float(facility.get("hp")) <= 0.0 or facility.get("auto") or not _production_kinds.has(int(facility.get("kind"))):
			continue
		var queue: Array = facility.get("queue")
		if queue.is_empty() or not facility.call(&"supplied"):
			continue
		var owners: PackedInt32Array = facility.get("queue_force")
		var buyer := owners[0] if not owners.is_empty() and owners[0] >= 0 else int(facility.get("force"))
		if split and buyer != force:
			continue
		facility.set("_cycle_t", float(facility.call(&"cycle_time")))
	var calls: Array = supply.get("_calls").get(team, [])
	if not calls.is_empty():
		var head: Dictionary = calls[0]
		var buyer := int(head.get("force", -1))
		if not split or buyer == force:
			head["t"] = maxf(float(head["t"]), float(_supply.call(&"call_lead")))


func _summon_seat(game: Node, enemy: bool) -> Vector2i:
	var local := SkirmishTools.player_seat(game)
	if not enemy or local.x < 0:
		return local
	var supply: Node = game.get("supply")
	if supply == null:
		return Vector2i(-1, -1)
	var home: Vector3 = game.call("_home", local.x)
	var nearest := INF
	var result := Vector2i(-1, -1)
	for base: Node3D in supply.get("fobs"):
		if not is_instance_valid(base) or int(base.get("team")) == local.x or not base.get("built") \
				or float(base.get("hp")) <= 0.0 or base.get("post"):
			continue
		var distance := base.global_position.distance_squared_to(home)
		if distance < nearest:
			nearest = distance
			result = Vector2i(int(base.get("team")), maxi(0, int(base.get("force"))))
	return result


func summon(game: Node, vehicle: bool, kind: int, enemy: bool = false, requested: Vector3 = Vector3.INF) -> String:
	if game.get("map") == null or game.get("arena") == null:
		return "The map is still loading"
	var seat := _summon_seat(game, enemy)
	if seat.x < 0:
		return "No eligible enemy base to spawn near" if enemy else "No team under your control"
	var team := seat.x
	if vehicle and kind == _vehicle_kinds.get("BRADLEY", -1) and int(game.call("faction_of", team)) == int(_faction.get_script_constant_map().Kind.RED) \
			and team not in Engine.get_meta("community_china_teams", PackedByteArray()):
		kind = BMPT
	if vehicle and kind == _vehicle_kinds.get("TECHNICAL", -1) and not _pickup_available:
		return "The technical model is absent in this demo build"
	if not vehicle and kind == 101 and not game.get("cfg").get("drones"):
		return "Drones are disabled in this match"
	var point := _spawn_point(game, seat, vehicle, requested)
	if not point.is_finite():
		return "No clear ground near the chosen location" if requested.is_finite() else "No free space near the starting area"
	var old_force := int(_supply.get("ordering_force"))
	_supply.set("ordering_force", seat.y)
	var unit: Node
	if vehicle:
		unit = _spawn_vehicle(game, team, kind, point, seat.y, not enemy)
	else:
		unit = _spawn_infantry_squad(game, team, kind, point, seat.y, not enemy)
	_supply.set("ordering_force", old_force)
	return "" if is_instance_valid(unit) else "Could not spawn the unit"


func _spawn_point(game: Node, seat: Vector2i, vehicle: bool, requested: Vector3 = Vector3.INF) -> Vector3:
	var home: Vector3 = requested if requested.is_finite() else game.call(&"_home", seat.x)
	var supply: Node = game.get("supply")
	if not requested.is_finite() and supply.call(&"split", seat.x):
		var base_distance := INF
		var own_home := Vector3.INF
		for base: Node3D in supply.get("fobs"):
			if not is_instance_valid(base) or base.get("team") != seat.x or base.get("force") != seat.y \
					or base.get("post") or not base.get("built") or float(base.get("hp")) <= 0.0:
				continue
			var distance := home.distance_squared_to(base.global_position)
			if distance < base_distance:
				base_distance = distance
				own_home = base.global_position
		if own_home.is_finite():
			home = own_home
		else:
			return Vector3.INF
	var inward: Vector3 = game.call(&"inward_of", seat.x)
	var half := float(game.get("arena").get("half")) - 8.0
	var vehicles: Array = game.get("vehicles")
	var taken: Array[Vector3] = []
	for hull: Node3D in vehicles:
		if is_instance_valid(hull) and hull.global_position.distance_squared_to(home) < 10000.0:
			taken.append(hull.global_position)
	var clear_sq := 36.0 if vehicle else 9.0
	for attempt in SPAWN_ATTEMPTS:
		var index := _spawn_index + attempt
		var angle := (float(index % 12) / 11.0 - 0.5) * PI
		var point := home + inward.rotated(Vector3.UP, angle) * (24.0 + 8.0 * float(posmod(index, 5)))
		if requested.is_finite():
			angle = TAU * float(attempt % 7) / 7.0
			point = home if attempt == 0 else home + Vector3(cos(angle), 0.0, sin(angle)) * (4.0 + 4.0 * floorf(float(attempt - 1) / 7.0))
		if vehicle:
			point = game.call(&"_free_vehicle_spot", point, taken)
		else:
			point = game.call(&"_free_spot", point)
		if not point.is_finite() or absf(point.x) > half or absf(point.z) > half:
			continue
		if requested.is_finite():
			var nearby: Array = game.get("arena").call("solids_near", point + Vector3.UP, 3.0 if vehicle else 1.8)
			if point.distance_squared_to(home) > 225.0 or not nearby.is_empty():
				continue
		if taken.any(func(other): return point.distance_squared_to(other) < clear_sq):
			continue
		if not vehicle and (game.get("soldiers") as Array).any(func(body):
			return is_instance_valid(body) and not body.get("dead") and point.distance_squared_to(body.global_position) < 1.0):
			continue
		_spawn_index = index + 1
		return point
	return Vector3.INF


func _spawn_vehicle(game: Node, team: int, kind: int, point: Vector3, force: int = -1, controlled: bool = true) -> Node:
	var support := kind in [BMPT,12871,12872,12873,12874]
	var support_id := kind
	if support:
		if not Engine.has_meta("community_china_trainer"):
			return null
		kind = int(_vehicle_kinds.T72 if kind == 12874 else _vehicle_kinds.BRADLEY if kind == BMPT else (_vehicle_kinds.GRAD if kind == 12871 else (_vehicle_kinds.ARTILLERY if kind == 12873 else _vehicle_kinds.SAM)))
	elif kind >= 10000:
		if not Engine.has_meta("community_china_trainer"):
			return null
		return Engine.get_meta("community_china_trainer").call("spawn_trainer_model",team,kind,
			func(chassis: int) -> Node: return _spawn_vehicle(game,team,chassis,point,force,controlled))
	var roles: Array = _vehicle.get_script_constant_map().ROLE
	if kind < 0 or kind >= roles.size():
		return null
	if roles[kind] == _vehicle_kinds.HIND:
		var aircraft := game.call(&"spawn_helicopter", team, point, Vector3.INF, kind) as Node
		if is_instance_valid(aircraft) and force >= 0:
			aircraft.set("force", force)
		if is_instance_valid(aircraft):
			aircraft.set("player", controlled)
		return aircraft
	if kind == _vehicle_kinds.TANK:
		kind = int(_vehicle.call(&"tank_of", kind, team))
	var vehicles: Array = game.get("vehicles")
	var hull: Node3D
	if support:
		hull = Engine.get_meta("community_china_trainer").call("_support_hull",support_id)
	elif (kind in [int(_vehicle_kinds.GRAD),int(_vehicle_kinds.T72)] and int(game.call("faction_of",team)) == 0 or kind == int(_vehicle_kinds.LEOPARD) and int(game.call("faction_of",team)) == 1) and not team in Engine.get_meta("community_china_teams",PackedByteArray()):
		hull = _vehicle.new()
	else:
		hull = (Engine.get_meta("community_vehicle_factory").call(team, kind) if Engine.has_meta("community_vehicle_factory") else _vehicle.new()) as Node3D
	hull.name = "TrainerVehicle_%d" % vehicles.size()
	game.add_child(hull)
	var faction_id := int(game.call(&"faction_of", team))
	var artillery_roles: Array = _faction.get_script_constant_map().ARTY_ROLES
	var game_script := game.get_script() as Script
	var arsenal: Array = game_script.get("factions")
	var substituted := int(_faction.call(&"hull_for", faction_id, kind)) != kind
	var remapped := substituted and (bool(_vehicle.call(&"utility_kind", kind)) \
		or kind in [_vehicle_kinds.STRYKER, _vehicle_kinds.BTR] or artillery_roles.has(kind))
	if remapped and not support and hull.get("china_type") == null:
		game_script.set("factions", arsenal.slice(0, team))
	var legacy_pickup: bool = kind == _vehicle_kinds.TECHNICAL and _legacy_pickup and bool(_zu.get("enabled"))
	if legacy_pickup:
		_zu.set("enabled", false)
	hull.call(&"setup", game, kind, team, point, game.call(&"inward_of", team))
	if legacy_pickup:
		_zu.set("enabled", true)
	if remapped and not support and hull.get("china_type") == null:
		game_script.set("factions", arsenal)
	if force >= 0:
		hull.set("force", force)
	hull.set("player", controlled)
	vehicles.append(hull)
	if hull.call(&"is_jeep"):
		var jeep: Script = _vehicle.get_script_constant_map().JEEP
		jeep.call(&"crew_up", hull, game)
	return hull


func _squad_roster(preset_id: int) -> Array[int]:
	var roster: Array[int] = []
	if preset_id < 100 and _squad_cards != null and _squad_cards.has_method(&"book_men"):
		var raw: PackedInt32Array = _squad_cards.call(&"book_men", preset_id)
		for k in raw:
			roster.append(int(k))
		if not roster.is_empty():
			return roster
	if preset_id == 100:
		var mv := int(_infantry_kinds.get("MEDEVAC", _infantry_kinds.get("MEDIC", 0)))
		return [mv, mv]
	if preset_id == 101:
		var dr := int(_infantry_kinds.get("DRONE", 0))
		return [dr, dr]
	var r := int(_infantry_kinds.get("RIFLEMAN", 0))
	return [r, r, r, r]


func _spawn_infantry_squad(game: Node, team: int, preset_id: int, point: Vector3, force: int = -1, controlled: bool = true) -> Node:
	var kinds := _squad_roster(preset_id)
	var index: int = game.get("squads").size()
	var state: Dictionary = game.call(&"_spawn_squad_begin", team, index, point, kinds)
	var squad: Node = state.sq
	squad.set("player", controlled)
	squad.set("objective", point)
	var inward: Vector3 = game.call(&"inward_of", team)
	var right: Vector3 = inward.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.1:
		right = Vector3.RIGHT
	var cols := mini(4, maxi(1, kinds.size()))
	for i in kinds.size():
		var col := i % cols
		var row := i / cols
		var offset := right * (float(col) - float(cols - 1) * 0.5) * 1.5 - inward * float(row) * 1.5
		var pos: Vector3 = game.call(&"_free_spot", point + offset)
		if not pos.is_finite():
			pos = point + offset
		var body: Node = game.call(&"_make_soldier", team, "TrainerSquad_%d_%d" % [index, i],
			pos, inward, _soldier.call(&"make", kinds[i]), i == 0)
		if force >= 0:
			body.set("force", force)
		var brain: Node = game.call(&"_attach_brain", body, squad)
		if i == 0:
			squad.set("leader", brain)
	var done: Node = game.call(&"_spawn_squad_end", state)
	if is_instance_valid(done) and preset_id < 100 and _squad_cards != null and _squad_cards.has_method(&"made"):
		var tool_id := int(_squad_cards.call(&"tool_of", preset_id))
		_squad_cards.call(&"made", game, done, tool_id, point, point)
	return done
