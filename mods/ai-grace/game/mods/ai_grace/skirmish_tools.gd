extends RefCounted

var _original_speed := 0.0
var _fog: Node3D
var _fog_visible := true
var _fog_process := false
var _fog_physics := false
var _roster_world := 0
var _full_rosters := {}


func set_speed(multiplier: float) -> void:
	if is_equal_approx(multiplier, 1.0):
		restore_speed()
		return
	if _original_speed == 0.0:
		_original_speed = Engine.time_scale
	Engine.time_scale = _original_speed * multiplier


func restore_speed() -> void:
	if _original_speed > 0.0:
		Engine.time_scale = _original_speed
		_original_speed = 0.0


func reveal_fog(fog: Node3D) -> void:
	if _fog != fog:
		restore_fog()
		_fog = fog
		_fog_visible = fog.visible
		_fog_process = fog.is_processing()
		_fog_physics = fog.is_physics_processing()
	fog.set_process(false)
	fog.set_physics_process(false)
	fog.call(&"reveal_all")
	fog.hide()


func restore_fog() -> void:
	if is_instance_valid(_fog):
		_fog.visible = _fog_visible
		_fog.set_process(_fog_process)
		_fog.set_physics_process(_fog_physics)
	_fog = null


static func player_seat(game: Node) -> Vector2i:
	var command := game.get("command") as Node
	var supply := game.get("supply") as Node
	if not is_instance_valid(command) or not is_instance_valid(supply) \
			or command.get("spectating") or command.get("out_watching"):
		return Vector2i(-1, -1)
	var team := int(command.get("team"))
	var force := int(command.get("force"))
	if team < 0 or not game.call(&"human_team", team) or force < 0:
		return Vector2i(-1, -1)
	if supply.call(&"split", team) and force >= int(supply.call(&"forces_of", team)):
		return Vector2i(-1, -1)
	return Vector2i(team, force)


static func player_unit(game: Node, unit: Node) -> bool:
	if not is_instance_valid(unit) or unit.is_queued_for_deletion() or unit.get("dead"):
		return false
	var seat := player_seat(game)
	if seat.x < 0 or unit.get("team") != seat.x:
		return false
	var supply: Node = game.get("supply")
	return not supply.call(&"split", seat.x) or unit.get("force") == seat.y


static func _player_infantry(game: Node, soldier: Node) -> bool:
	return player_unit(game, soldier) and not soldier.get("downed") and soldier.get("captor") == null \
		and float(soldier.get("hp")) > 0.0


static func heal_infantry(game: Node) -> int:
	var count := 0
	for soldier: Node in game.get("soldiers"):
		if not player_unit(game, soldier) or soldier.get("captor") != null:
			continue
		var script := soldier.get_script() as Script
		var limit := float(script.get_script_constant_map().get("MAX_HP", 0.0)) if script != null else 0.0
		var health := float(soldier.get("hp"))
		var downed := bool(soldier.get("downed"))
		if limit <= 0.0 or (not downed and health <= 0.0):
			continue
		if downed and soldier.has_method(&"revive"):
			soldier.call(&"revive")
		if downed or health < limit:
			soldier.set("hp", limit)
			count += 1
	return count


static func repair_vehicles(game: Node) -> int:
	var count := 0
	for vehicle: Node in game.get("vehicles"):
		if not player_unit(game, vehicle) or not vehicle.has_method(&"max_hp") or not vehicle.has_method(&"repair_gear"):
			continue
		var health := float(vehicle.get("hp"))
		if health <= 0.0:
			continue
		var limit := float(vehicle.call(&"max_hp"))
		var gear_damaged := bool(vehicle.call(&"gear_damaged"))
		if health < limit or gear_damaged:
			vehicle.set("hp", maxf(health, limit))
			if gear_damaged:
				vehicle.call(&"repair_gear")
			count += 1
	return count


static func steady_infantry(game: Node) -> int:
	var count := 0
	for soldier: Node in game.get("soldiers"):
		if not _player_infantry(game, soldier):
			continue
		var suppressed := float(soldier.get("suppression")) > 0.0
		var jammed := soldier.has_method(&"jammed") and bool(soldier.call(&"jammed"))
		if suppressed:
			soldier.set("suppression", 0.0)
		if jammed:
			soldier.call(&"clear_jam")
		if suppressed or jammed:
			count += 1
	return count


static func refill_magazines(game: Node, minimum: int) -> void:
	for soldier: Node in game.get("soldiers"):
		if not _player_infantry(game, soldier) or soldier.get("rifle_down"):
			continue
		var magazines: Variant = soldier.get("spare_mags")
		if magazines is int and magazines < minimum:
			soldier.set("spare_mags", minimum)


static func keep_infinite_ammo(game: Node) -> void:
	# 1) Infantry: full magazine, spare mags, RPG rockets, grenades, smokes, MANPADS, ATGM, mortar, no jams
	var soldiers: Variant = game.get("soldiers")
	if soldiers is Array:
		for soldier: Node in soldiers:
			if not _player_infantry(game, soldier):
				continue
			var cls: Variant = soldier.get("cls")
			var mag_cap := 30
			var spare_cap := 10
			var rocket_cap := 0
			var nade_cap := 0
			if cls is Object:
				var cm: Variant = cls.get("mag_size")
				if not (cm is int) or int(cm) <= 0:
					cm = cls.get("mag")
				if cm is int and int(cm) > 0:
					mag_cap = int(cm)
				var csm: Variant = cls.get("mags")
				if csm is int and int(csm) > 0:
					spare_cap = maxi(int(csm), 8)
				var cr: Variant = cls.get("rockets")
				if cr is int and int(cr) > 0:
					rocket_cap = maxi(int(cr), 4)
				var cg: Variant = cls.get("grenades")
				if cg is int and int(cg) > 0:
					nade_cap = maxi(int(cg), 2)
				if cls.has_method(&"kit_extra"):
					var ke := int(cls.call(&"kit_extra"))
					var cur_kn: Variant = soldier.get("kit_nades")
					if ke > 0 and cur_kn is int and int(cur_kn) < ke:
						soldier.set("kit_nades", ke)
			var cur_ammo: Variant = soldier.get("ammo")
			if cur_ammo is int and int(cur_ammo) < mag_cap:
				soldier.set("ammo", mag_cap)
			var cur_mags: Variant = soldier.get("spare_mags")
			if cur_mags is int and int(cur_mags) < spare_cap:
				soldier.set("spare_mags", spare_cap)
			if soldier.has_method(&"jammed") and bool(soldier.call(&"jammed")):
				soldier.call(&"clear_jam")
			if rocket_cap > 0:
				var cur_r: Variant = soldier.get("rockets")
				if cur_r is int and int(cur_r) < rocket_cap:
					soldier.set("rockets", rocket_cap)
			if nade_cap > 0:
				var cur_g: Variant = soldier.get("grenades")
				if cur_g is int and int(cur_g) < nade_cap:
					soldier.set("grenades", nade_cap)
			var issued_smokes: Variant = soldier.get("smokes_issued")
			if issued_smokes is int and int(issued_smokes) > 0:
				var cur_sm: Variant = soldier.get("smokes")
				if cur_sm is int and int(cur_sm) < maxi(int(issued_smokes), 2):
					soldier.set("smokes", maxi(int(issued_smokes), 2))
			for sub_key: String in ["manpads", "atgm_team", "mortar_team"]:
				var sub: Variant = soldier.get(sub_key)
				if sub is Object and is_instance_valid(sub):
					_top_up_weapon_obj(sub)

	# 2) Vehicles, Artillery, AA, Flak, Helicopters & APS — 所有己方单位完全不消耗弹药
	var vehicles: Variant = game.get("vehicles")
	if vehicles is Array:
		for veh: Node in vehicles:
			if not player_unit(game, veh):
				continue
			# 2a) 主炮/机枪/反坦克导弹弹药舱（hull_ammo）：直接补满 shells / stow / tows（绝不误调带参 refill(size)！）
			var hull_ammo: Variant = veh.get("hull_ammo")
			if hull_ammo is Object:
				var ext_atgm := veh.has_meta(&"defilade_external_atgm")
				var s_max: Variant = hull_ammo.get("shells_max")
				if s_max is int and int(s_max) > 0 and not (ext_atgm and int(s_max) == 0):
					if int(hull_ammo.get("shells")) < int(s_max):
						hull_ammo.set("shells", int(s_max))
				var st_max: Variant = hull_ammo.get("stow_max")
				if st_max is int and int(st_max) > 0 and int(hull_ammo.get("stow")) < int(st_max):
					hull_ammo.set("stow", int(st_max))
				var t_max: Variant = hull_ammo.get("tows_max")
				if t_max is int and int(t_max) > 0 and int(hull_ammo.get("tows")) < int(t_max):
					hull_ammo.set("tows", int(t_max))
				if hull_ammo.get("net_dry") is bool and bool(hull_ammo.get("net_dry")):
					hull_ammo.set("net_dry", false)
				if int(hull_ammo.get("phase")) != 0 and hull_ammo.has_method(&"cancel"):
					hull_ammo.call(&"cancel")
			# 2b) 载具已装填机枪/机炮弹链（_mg_belt）实时保持满链
			if veh.has_method(&"_mg_belt_capacity") and veh.get("_mg_belt") is int:
				var belt_cap := int(veh.call(&"_mg_belt_capacity"))
				if belt_cap > 0 and int(veh.get("_mg_belt")) < belt_cap:
					veh.set("_mg_belt", belt_cap)
			# 2c) 火炮/火箭炮/战术导弹发射器（launcher）与防空导弹/自行高炮（aad / flak）
			for comp_key: String in ["launcher", "aad", "flak"]:
				var comp: Variant = veh.get(comp_key)
				if comp is Object and is_instance_valid(comp):
					_top_up_weapon_obj(comp)
					if comp.has_method(&"full_rounds"):
						var fr := int(comp.call(&"full_rounds"))
						var cur_fr: Variant = comp.get("rounds")
						if fr > 0 and cur_fr is int and int(cur_fr) < fr:
							comp.set("rounds", fr)
					var res_r: Variant = comp.get("reserve_rounds")
					if res_r is int and int(res_r) < 30:
						comp.set("reserve_rounds", 30)
					if comp_key == "aad" and int(comp.get("state")) == 1:
						comp.set("state", 0)
						comp.set("_rearm_t", 0.0)
			# 2d) 武装/运输直升机：火箭巢、地狱火导弹、干扰弹与视觉外挂实时满额
			var heli: Variant = veh.get("heli")
			if heli is Object and is_instance_valid(heli):
				var visual_changed := false
				var r_max: Variant = heli.get("rockets_max")
				if r_max is int and int(r_max) > 0 and int(heli.get("rockets")) < int(r_max):
					heli.set("rockets", int(r_max))
					visual_changed = true
				var hf_max: Variant = heli.get("hellfires_max")
				if hf_max is int and int(hf_max) > 0 and int(heli.get("hellfires")) < int(hf_max):
					heli.set("hellfires", int(hf_max))
					visual_changed = true
				var fl: Variant = heli.get("flares")
				if fl is int and int(fl) < 6:
					heli.set("flares", 6)
				if heli.get("rearm_short") is bool and bool(heli.get("rearm_short")):
					heli.set("rearm_short", false)
				if visual_changed and heli.has_method(&"_show_stores"):
					heli.call(&"_show_stores")
			if veh.has_meta(&"defilade_aps_charges") and int(veh.get_meta(&"defilade_aps_charges")) < 4:
				veh.set_meta(&"defilade_aps_charges", 4)


static func _top_up_weapon_obj(obj: Object) -> void:
	var pairs := [
		["rounds", "max_rounds"],
		["shells", "shells_max"],
		["stow", "stow_max"],
		["tows", "tows_max"],
		["missiles", "max_missiles"],
		["missiles", "missiles_max"],
		["bombs", "max_bombs"],
		["rockets", "rockets_max"],
		["ammo", "max_ammo"],
		["ammo", "ammo_max"],
	]
	for pair: Array in pairs:
		var cur: Variant = obj.get(pair[0])
		var cap: Variant = obj.get(pair[1])
		if cur is int and cap is int and int(cap) > 0 and int(cur) < int(cap):
			obj.set(pair[0], int(cap))
	var spec: Variant = obj.get("spec")
	if spec is Dictionary and (spec as Dictionary).has("rounds"):
		var sc: int = int((spec as Dictionary)["rounds"])
		var cur_r: Variant = obj.get("rounds")
		if sc > 0 and cur_r is int and int(cur_r) < sc:
			obj.set("rounds", sc)
	var scr := obj.get_script() as Script
	if scr != null:
		var cm := scr.get_script_constant_map()
		for cname: String in ["LOAD", "ROUNDS"]:
			if cm.has(cname):
				var load_cap := int(cm[cname])
				var cur_r2: Variant = obj.get("rounds")
				if load_cap > 0 and cur_r2 is int and int(cur_r2) < load_cap:
					obj.set("rounds", load_cap)
		if cm.has("MISSILES"):
			var m_cap := int(cm["MISSILES"])
			var cur_m: Variant = obj.get("missiles")
			if m_cap > 0 and cur_m is int and int(cur_m) < m_cap:
				obj.set("missiles", m_cap)


func observe_squads(game: Node) -> void:
	var supply: Node = game.get("supply")
	if supply.get_instance_id() != _roster_world:
		_roster_world = supply.get_instance_id()
		_full_rosters.clear()
	var active := {}
	for squad: Node in game.get("squads"):
		var living := _living_members(squad)
		if not _owned_foot_squad(game, squad, living):
			continue
		var id := squad.get_instance_id()
		active[id] = true
		var old: PackedInt32Array = _full_rosters.get(id, PackedInt32Array())
		if living.size() > old.size():
			var kinds := PackedInt32Array()
			for soldier in living:
				kinds.append(_infantry_kind(soldier))
			_full_rosters[id] = kinds
	for id in _full_rosters.keys():
		if not active.has(id):
			_full_rosters.erase(id)


func reinforce_squads(game: Node) -> int:
	if not game.has_method(&"_spawn_rts_man"):
		return 0
	observe_squads(game)
	var count := 0
	var squads: Array = game.get("squads").duplicate()
	for squad: Node in squads:
		var living := _living_members(squad)
		if not _owned_foot_squad(game, squad, living):
			continue
		var missing: PackedInt32Array = _full_rosters.get(squad.get_instance_id(), PackedInt32Array()).duplicate()
		var needed := missing.size() - living.size()
		if living.is_empty() or needed <= 0:
			continue
		var anchor: Node3D
		for soldier in living:
			var kind := _infantry_kind(soldier)
			var i := missing.find(kind)
			if i >= 0:
				missing.remove_at(i)
			if anchor == null and not soldier.get("downed") and soldier.get("captor") == null:
				anchor = soldier
		if anchor == null:
			continue
		for i in mini(needed, missing.size()):
			var angle := TAU * float(i) / float(needed)
			var at := anchor.global_position + Vector3(cos(angle), 0.0, sin(angle)) * 3.5
			if _reinforce_one(game, squad, at, missing[i], int(anchor.get("force"))):
				count += 1
	return count


static func _owned_foot_squad(game: Node, squad: Node, living: Array[Node3D]) -> bool:
	return is_instance_valid(squad) and not squad.is_queued_for_deletion() and bool(squad.get("player")) \
		and not living.is_empty() and living.all(func(soldier: Node): return player_unit(game, soldier)) and not game.get("_crew_squads").values().has(squad)


static func _infantry_kind(soldier: Node) -> int:
	var cls := soldier.get("cls") as RefCounted
	return int(cls.get("kind")) if cls != null else -1


static func _living_members(squad: Node) -> Array[Node3D]:
	var living: Array[Node3D] = []
	if not is_instance_valid(squad) or squad.is_queued_for_deletion():
		return living
	for brain: Node in squad.get("members"):
		if not is_instance_valid(brain) or brain.get("squad") != squad:
			continue
		var soldier := brain.get("body") as Node3D
		if is_instance_valid(soldier) and not soldier.is_queued_for_deletion() and not soldier.get("dead"):
			living.append(soldier)
	return living


static func _reinforce_one(game: Node, squad: Node, at: Vector3, kind: int, force: int) -> bool:
	var supply := game.get("supply") as Node
	var supply_script := supply.get_script() as Script
	var previous: Variant = supply_script.get("ordering_force")
	if previous is int:
		supply_script.set("ordering_force", force)
	var brain := game.call(&"_spawn_rts_man", int(squad.get("team")), at, kind) as Node
	if previous is int:
		supply_script.set("ordering_force", previous)
	if not is_instance_valid(brain):
		return false
	var temporary := brain.get("squad") as Node
	if is_instance_valid(temporary) and temporary != squad:
		var drafted: Array = temporary.get("members")
		drafted.erase(brain)
		if drafted.is_empty():
			var squads: Array = game.get("squads")
			squads.erase(temporary)
			temporary.queue_free()
		elif temporary.get("leader") == brain:
			var alive: Array = temporary.call(&"alive")
			temporary.set("leader", alive[0] if not alive.is_empty() else null)
	var members: Array = squad.get("members")
	if not members.has(brain):
		members.append(brain)
	brain.set("squad", squad)
	return true
