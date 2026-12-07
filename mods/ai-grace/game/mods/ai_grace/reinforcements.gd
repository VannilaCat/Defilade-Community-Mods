extends RefCounted

const INFANTRY_NAMES := {
	"RIFLEMAN": "步枪兵", "LMG": "机枪手", "MARKSMAN": "精确射手", "MEDIC": "医疗兵",
	"SUPPORT": "支援兵", "ROCKET": "火箭筒兵", "DRONE": "无人机操作员",
	"MORTAR": "迫击炮组", "MORTAR_AMMO": "迫击炮弹药手", "MEDEVAC": "医疗后送兵",
	"ENGINEER": "工兵", "CREW": "载具乘员", "PORTER": "搬运兵", "MANPADS": "便携防空导弹兵",
	"ATGM": "反坦克导弹组", "ATGM_AMMO": "反坦克导弹副射手", "SNIPER": "狙击手", "SPOTTER": "观察员",
}
const VEHICLE_NAMES := {
	"TANK": "当前阵营的默认坦克", "APC": "M113 多用途装甲车", "TRUCK": "补给卡车",
	"GRAD": "冰雹系火箭炮", "TECHNICAL": "武装皮卡", "ARTILLERY": "榴弹炮",
	"HIND": "Mi-24 雌鹿", "LEOPARD": "豹式坦克", "BMP": "BMP-3 步兵战车",
	"BRADLEY": "布雷德利步兵战车", "AMMO": "弹药卡车", "RADAR": "雷达车",
	"T90": "T-90 坦克", "SAM": "防空载具", "BRIDGE": "架桥车", "APACHE": "AH-64 阿帕奇",
	"BLACKHAWK": "UH-60 黑鹰", "MTLB": "MT-LB 多用途装甲车", "TOS": "TOS-1A 重型火箭炮",
	"STRYKER": "斯特赖克装甲车", "BTR": "BTR-80 装甲车", "KOZAK": "Kozak-5 装甲车",
	"MAXXPRO": "MaxxPro 防地雷反伏击车", "JEEP": "吉普车", "EXCAVATOR": "挖掘机",
	"UGV": "地面无人车", "SCUD": "飞毛腿导弹车", "T72": "T-72 坦克", "BM13": "BM-13 喀秋莎",
}
const SPAWN_ATTEMPTS := 24

var _vehicle: Script
var _soldier: Script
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
	var names := VEHICLE_NAMES if vehicles else INFANTRY_NAMES
	var kinds := _vehicle_kinds if vehicles else _infantry_kinds
	for key: String in names:
		if kinds.has(key):
			var missing := vehicles and key == "TECHNICAL" and not _pickup_available
			picker.add_item(names[key] + ("（Demo 缺模型）" if missing else ""), int(kinds[key]))
			if missing:
				picker.set_item_disabled(picker.item_count - 1, true)


func advance_production(game: Node) -> void:
	var team := int(game.get("player_team"))
	var force := int(game.get("player_force"))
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
		if split and not owners.is_empty() and owners[0] >= 0 and owners[0] != force:
			continue
		# Only move the timer. The native tick owns payment, dequeue, factory doors and rally orders.
		facility.set("_cycle_t", float(facility.call(&"cycle_time")))
	var calls: Array = supply.get("_calls").get(team, [])
	if not calls.is_empty():
		var head: Dictionary = calls[0]
		var buyer := int(head.get("force", -1))
		if not split or buyer < 0 or buyer == force:
			head["t"] = maxf(float(head["t"]), float(_supply.call(&"call_lead")))


func summon(game: Node, vehicle: bool, kind: int) -> String:
	if game.get("map") == null or game.get("arena") == null:
		return "地图仍在加载"
	var team := int(game.get("player_team"))
	if team < 0 or not game.call(&"human_team", team):
		return "当前没有可控制的队伍"
	if vehicle and kind == _vehicle_kinds.get("TECHNICAL", -1) and not _pickup_available:
		return "当前 Demo 缺少武装皮卡模型"
	if not vehicle and kind == _infantry_kinds.get("DRONE", -1) and not game.get("cfg").get("drones"):
		return "本局关闭了无人机，无法召唤无人机操作员"
	var point := _spawn_point(game, team, vehicle)
	if not point.is_finite():
		return "出生区附近没有空位"
	var old_force := int(_supply.get("ordering_force"))
	_supply.set("ordering_force", int(game.get("player_force")))
	var unit: Node
	if vehicle:
		unit = _spawn_vehicle(game, team, kind, point)
	else:
		unit = _spawn_infantry(game, team, kind, point)
	_supply.set("ordering_force", old_force)
	return "" if is_instance_valid(unit) else "单位未能生成"


func _spawn_point(game: Node, team: int, vehicle: bool) -> Vector3:
	var home: Vector3 = game.call(&"_home", team)
	var inward: Vector3 = game.call(&"inward_of", team)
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
		if vehicle:
			point = game.call(&"_free_vehicle_spot", point, taken)
		else:
			point = game.call(&"_free_spot", point)
		if not point.is_finite() or absf(point.x) > half or absf(point.z) > half:
			continue
		if taken.any(func(other): return point.distance_squared_to(other) < clear_sq):
			continue
		if not vehicle and (game.get("soldiers") as Array).any(func(body):
			return is_instance_valid(body) and not body.get("dead") and point.distance_squared_to(body.global_position) < 1.0):
			continue
		_spawn_index = index + 1
		return point
	return Vector3.INF


func _spawn_vehicle(game: Node, team: int, kind: int, point: Vector3) -> Node:
	var roles: Array = _vehicle.get_script_constant_map().ROLE
	if roles[kind] == _vehicle_kinds.HIND:
		return game.call(&"spawn_helicopter", team, point, Vector3.INF, kind)
	if kind == _vehicle_kinds.TANK:
		kind = int(_vehicle.call(&"tank_of", kind, team))
	var vehicles: Array = game.get("vehicles")
	var hull := _vehicle.new() as Node3D
	hull.name = "TrainerVehicle_%d" % vehicles.size()
	game.add_child(hull)
	# Vehicle.setup normally replaces some chassis with the faction's production variant.
	# Hide just this team's entry during synchronous setup, then restore the original array.
	var faction_id := int(game.call(&"faction_of", team))
	var artillery_roles: Array = _faction.get_script_constant_map().ARTY_ROLES
	var game_script := game.get_script() as Script
	var arsenal: Array = game_script.get("factions")
	var substituted := int(_faction.call(&"hull_for", faction_id, kind)) != kind
	var remapped := substituted and (bool(_vehicle.call(&"utility_kind", kind)) \
		or kind in [_vehicle_kinds.STRYKER, _vehicle_kinds.BTR] or artillery_roles.has(kind))
	if remapped:
		game_script.set("factions", arsenal.slice(0, team))
	# Use the legacy pickup only if this build includes it.
	var legacy_pickup: bool = kind == _vehicle_kinds.TECHNICAL and _legacy_pickup and bool(_zu.get("enabled"))
	if legacy_pickup:
		_zu.set("enabled", false)
	hull.call(&"setup", game, kind, team, point, game.call(&"inward_of", team))
	if legacy_pickup:
		_zu.set("enabled", true)
	if remapped:
		game_script.set("factions", arsenal)
	hull.set("player", true)
	vehicles.append(hull)
	if hull.call(&"is_jeep"):
		var jeep: Script = _vehicle.get_script_constant_map().JEEP
		jeep.call(&"crew_up", hull, game)
	return hull


func _spawn_infantry(game: Node, team: int, kind: int, point: Vector3) -> Node:
	var kinds: Array = [kind]
	if kind == _infantry_kinds.MORTAR:
		kinds.append(_infantry_kinds.MORTAR_AMMO)
	elif kind == _infantry_kinds.ATGM:
		kinds.append(_infantry_kinds.ATGM_AMMO)
	var index: int = game.get("squads").size()
	var state: Dictionary = game.call(&"_spawn_squad_begin", team, index, point, kinds)
	var squad: Node = state.sq
	squad.set("player", true)
	squad.set("objective", point)
	var inward: Vector3 = game.call(&"inward_of", team)
	for i in kinds.size():
		var body: Node = game.call(&"_make_soldier", team, "TrainerInfantry_%d_%d" % [index, i],
			point + inward.cross(Vector3.UP) * float(i) * 1.6, inward, _soldier.call(&"make", kinds[i]), i == 0)
		var brain: Node = game.call(&"_attach_brain", body, squad)
		if i == 0:
			squad.set("leader", brain)
	return game.call(&"_spawn_squad_end", state)
