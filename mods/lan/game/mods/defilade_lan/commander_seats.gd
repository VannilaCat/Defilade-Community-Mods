extends RefCounted

# Each seat owns its sector, planning clock and production rotation. The
# original commander retains its picture, mounted groups, aircraft and fires.
var sectors := {}
var _next := {}
var _turn := {}
var _purchases := {}
var _lead := {}

func reset() -> void:
	sectors.clear()
	_next.clear()
	_turn.clear()
	_purchases.clear()
	_lead.clear()

func direction(game: Node, team: int, force: int, origin: Vector3) -> Vector3:
	var front: Vector3 = game.call("inward_of", team)
	var aim: Vector3 = sectors.get(Vector2i(team, force), Vector3.INF)
	if not aim.is_finite() or origin.distance_squared_to(aim) < 25.0:
		return front
	return Vector3(aim.x-origin.x, 0, aim.z-origin.z).normalized()

func _sector(game: Node, supply: Node, team: int, force: int, seats: int) -> Vector3:
	var front: Vector3 = game.call("inward_of", team)
	var side := Vector3(-front.z, 0, front.x).normalized()
	var half: float = game.get("arena").get("half")
	var centre := side * ((float(force)+0.5)/seats-0.5) * half * 1.4
	var best := Vector3.INF
	var score := INF
	var points: Object = supply.get("points")
	if points != null:
		for flag: Object in points.get("points"):
			if flag.get("holder") == team:
				continue
			var at: Vector3 = flag.get("at")
			var d := absf((at-centre).dot(side))
			if d < score:
				best = at
				score = d
	if not best.is_finite():
		return centre + front * half * 0.55
	# Different approaches remain distinct even on a one-flag map.
	return best + side * clampf((centre-best).dot(side)*0.22,-half*0.19,half*0.19)

func assign_sector(battle: Node, commander: Node, team: int, free: Array) -> void:
	var game: Node = commander.get("game")
	var supply: Node = game.get("supply")
	var force := maxi(0,int(supply.get_script().get("ordering_force")))
	var key := Vector2i(team,force)
	if (int(game.get("cfg").get_meta("community_improved_masks",{}).get(team,0)) & (1 << force)) == 0:
		return
	var seats := maxi(1, int(supply.call("forces_of", team)))
	var opening: Dictionary = battle.get("_opening").get("_seats").get(key, {})
	if not opening.is_empty() and float(game.get("sim_time")) < float(opening.start) + 180.0:
		sectors[key] = opening.flag
	else:
		sectors[key] = _sector(game,supply,team,force,seats)
	if free.is_empty():
		return
	var goal: Vector3 = battle.call("_clamp_arena", game, sectors[key])
	var lead: Node
	var distance := INF
	for squad: Node in free:
		var men: Array = squad.call("alive")
		if men.is_empty() or men.any(func(m: Node): return m.get("build_ordered") or m.get("body").get("downed")):
			continue
		var d: float = goal.distance_squared_to(squad.call("centre"))
		if squad.get_instance_id() == _lead.get(key,0):
			d *= 0.5
		if d < distance:
			lead = squad
			distance = d
	if lead != null:
		free.erase(lead)
		_lead[key] = lead.get_instance_id()
		commander.call("_assign",lead,{"task":RtsCommander.Task.CAPTURE,"at":goal,"ref":null,"score":1.0})

func tick(battle: Node, game: Node, supply: Node, commander: Node, team: int, seats: int) -> void:
	var now := float(game.get("sim_time"))
	# Spread five economic evaluations across updates. Engine orders are synchronous.
	var mask := int(game.get("cfg").get_meta("community_improved_masks",{}).get(team,0))
	if mask == 0 or seats <= 0:
		return
	var force := int(_turn.get(team,0)) % seats
	for offset in seats:
		var candidate := (force+offset) % seats
		if mask & (1 << candidate):
			force = candidate
			break
	_turn[team] = (force+1) % seats
	var key := Vector2i(team,force)
	if now < float(_next.get(key,0.0)):
		return
	_next[key] = now + 6.0
	var opening: Dictionary = battle.get("_opening").get("_seats").get(key, {})
	if not opening.is_empty() and float(game.get("sim_time")) < float(opening.start) + 180.0:
		sectors[key] = opening.flag
	else:
		sectors[key] = _sector(game,supply,team,force,seats)
	# Human-led teams have a single seat economy in Battle. The improved
	# commander adds sector planning on top of it instead of buying twice.
	if game.call("human_team", team):
		return
	var script: Script = supply.get_script()
	var previous := int(script.get("ordering_force"))
	script.set("ordering_force",force)
	_develop(battle,game,supply,commander,key)
	script.set("ordering_force",previous)

func _develop(battle: Node, game: Node, supply: Node, commander: Node, key: Vector2i) -> void:
	var team := key.x
	var force := key.y
	var bases: Array[Node3D] = []
	var shared: Array[Node3D] = []
	var sites: Array[Node3D] = []
	var contacts: Array[Dictionary] = []
	var mixed := bool(game.call("human_team",team))
	contacts.assign(battle.call("_scan_enemies",game,supply,team) if mixed else commander.call("intel",team))
	var own_bases := 0
	var has_outpost := false
	var has_bunker := false
	for base: Node3D in supply.get("fobs"):
		if not is_instance_valid(base) or base.get("team") != team or float(base.get("hp")) <= 0:
			continue
		if int(base.get("force")) == force or int(supply.call("forces_of",team))==1:
			own_bases += 1
			if not base.get("built"):
				sites.append(base)
			elif supply.call("is_live",base):
				bases.append(base)
		elif base.get("built") and supply.call("is_live",base):
			shared.append(base)
	if bases.is_empty() and not shared.is_empty():
		bases.append(shared[force % shared.size()])
	if bases.is_empty():
		return
	var goal: Vector3 = sectors[key]
	if mixed:
		for hull: Node3D in game.get("vehicles"):
			if not is_instance_valid(hull) or hull.get("team") != team or hull.get("force") != force or hull.get("dead"):
				continue
			var heli: Node = hull.get("heli")
			if heli == null or heli.get("door_gun") != null or heli.call("dry") or heli.call("damaged") or heli.call("has_orders"):
				continue
			var state := int(heli.get("state"))
			if state in [Helicopter.State.GROUNDED, Helicopter.State.HOVER] and hull.global_position.distance_squared_to(goal)>45.0*45.0:
				heli.call("order_to",battle.call("_clamp_arena",game,goal))
	bases.sort_custom(func(a: Node3D,b: Node3D): return a.global_position.distance_squared_to(goal) < b.global_position.distance_squared_to(goal))
	var sheds := {}
	var single: bool = int(supply.call("forces_of",team)) == 1
	for shed: Node3D in supply.get("facilities"):
		if not is_instance_valid(shed) or shed.get("team") != team or float(shed.get("hp")) <= 0:
			continue
		if not single and int(shed.get("force")) != force:
			continue
		var kind: int = shed.get("kind")
		if not sheds.has(kind):
			sheds[kind] = []
		sheds[kind].append(shed)
		if not shed.get("built"):
			sites.append(shed)
	for post: Node3D in supply.get("posts"):
		if is_instance_valid(post) and post.get("team")==team and (single or int(post.get("force"))==force) and float(post.get("hp"))>0:
			if post.get("outpost") != null:
				has_outpost = true
			else:
				has_bunker = true
			if not post.get("built"):
				sites.append(post)
	var squads: Array[Node] = battle.call("_seat_squads",game,team,force)
	var mounted: Object = commander.get("mounted")
	if mounted != null:
		for held: Node in mounted.call("held",team):
			squads.erase(held)
	var available := squads.duplicate()
	var money := float(supply.call("balance",team,force))
	var barracks: Array = sheds.get(Facility.Kind.BARRACKS,[])
	var factories: Array = sheds.get(Facility.Kind.FACTORY,[])
	var pads: Array = sheds.get(Facility.Kind.HELIPAD,[])
	if sites.is_empty() and money >= 220.0:
		var site: Node3D
		var desired := -1
		if barracks.is_empty():
			desired = Facility.Kind.BARRACKS
		elif factories.is_empty():
			desired = Facility.Kind.FACTORY
		elif own_bases < 2 and squads.size() >= 2 and money >= 850.0:
			var forward_bases: Array[Node3D] = [bases[0]]
			site = battle.call("_expand_allied_fob",game,supply,forward_bases,team,force,contacts)
		if site == null and desired < 0:
			if not has_outpost and squads.size() >= 2 and money >= 650.0:
				site = battle.call("_place_allied_outpost",game,supply,bases,team,force)
			if site == null:
				if not supply.call("tech_open",team) and not sheds.has(Facility.Kind.RESEARCH) and money>=950.0:
					desired = Facility.Kind.RESEARCH
				elif pads.is_empty() and money>=1450.0:
					desired = Facility.Kind.HELIPAD
				elif barracks.size()<2 and money>=1150.0:
					desired = Facility.Kind.BARRACKS
				elif factories.size()<2 and money>=1500.0:
					desired = Facility.Kind.FACTORY
				elif not has_bunker and own_bases >= 2 and money>=950.0:
					var towards := direction(game,team,force,bases[0].global_position)
					for dist: float in [32.0,43.0,54.0]:
						var at: Vector3 = battle.call("_clamp_arena",game,bases[0].global_position+towards*dist)
						if battle.call("_clear_base_lane",supply,at,7.0) and str(supply.call("post_error",at,team)).is_empty():
							site = supply.call("build_post",at,team)
							if site != null:
								site.set("force",force)
								break
				if site == null and desired < 0 and own_bases < 3 and squads.size()>=3 and money>=1600.0:
					var tip: Array[Node3D] = [bases[0]]
					site = battle.call("_expand_allied_fob",game,supply,tip,team,force,contacts)
		if desired >= 0:
			site = battle.call("_place_shed",game,supply,commander,bases,team,desired)
		if site != null:
			sites.append(site)
	if not sites.is_empty() and not squads.is_empty():
		battle.call("_assign_builders",game,sites[0],squads)
	battle.call("_fortify",game,supply,team,force,bases[0],squads,not sites.is_empty())
	for worker: Node in available:
		if not squads.has(worker):
			worker.set_meta("community_build_until",float(game.get("sim_time"))+12.0)
	if mixed and not factories.is_empty() and squads.size() >= 2 and money >= 850.0:
		battle.call("_ensure_allied_radar",game,supply,bases[0],team,money)
	for pad: Node in pads:
		if battle.call("_can_queue",pad) and not supply.call("hinds_over_pads",team,force):
			var air: int = commander.call("pad_aircraft",team)
			_train(supply,commander,team,force,pad,air,380.0)
	for factory: Node in factories:
		if not battle.call("_can_queue",factory):
			continue
		var rotation := int(_purchases.get(key,force))
		var roles := [Vehicle.Kind.APC,Vehicle.Kind.TANK,Vehicle.Kind.ARTILLERY,Vehicle.Kind.APC,Vehicle.Kind.TANK,Vehicle.Kind.GRAD]
		for i in roles.size():
			var index := (rotation+i)%roles.size()
			var unit := int(game.call("rts_hull_kind",roles[index],team,rotation%2,true))
			if unit < 0 or battle.call("_fire_at_cap",team,Facility.Kind.FACTORY,unit):
				continue
			if Faction.calls_in(game.call("faction_of",team),unit):
				if not str(supply.call("tank_call_error",team,unit)).is_empty() or not commander.call("_unit_allowed",team,Facility.Kind.FACTORY,unit):
					continue
				var cost := float(commander.call("_unit_cost",Facility.Kind.FACTORY,unit,team))
				if cost<=0 or float(supply.call("balance",team,force))<cost+250.0 or not supply.call("call_tank",team,unit,cost):
					continue
			elif not _train(supply,commander,team,force,factory,unit,250.0):
				continue
			_purchases[key] = rotation+i+1
			break
	for barrack: Node in barracks:
		if mixed and battle.call("_can_queue",barrack):
			var need_repair := false
			var need_at := contacts.any(func(contact: Dictionary): return contact.get("armour",false))
			for hull: Node in game.get("vehicles"):
				if is_instance_valid(hull) and not hull.get("dead") and hull.get("team")==team and hull.get("force")==force and float(hull.get("hp")) < float(hull.call("max_hp"))*0.8:
					need_repair = true
					break
			for squad: Node in available:
				for man: Node in squad.call("alive"):
					var cls: Object = man.get("body").get("cls")
					if cls != null:
						if cls.get("repairs"): need_repair = false
						if cls.get("rockets"): need_at = false
			if need_repair or need_at:
				battle.call("_request_specialist",commander,supply,team,barrack,4 if need_repair else 2)
		if battle.call("_can_queue",barrack) and (squads.size()<2 or float(supply.call("balance",team,force))>650.0):
			battle.call("_train_infantry",supply,commander,team,force,barrack)

func _train(supply: Node, commander: Node, team: int, force: int, shed: Node, unit: int, reserve: float) -> bool:
	var kind: int = shed.get("kind")
	if not commander.call("_unit_allowed",team,kind,unit):
		return false
	var cost := float(commander.call("_unit_cost",kind,unit,team))
	return cost>0 and float(supply.call("balance",team,force))>=cost+reserve and bool(supply.call("train_at",team,shed,unit,cost))

