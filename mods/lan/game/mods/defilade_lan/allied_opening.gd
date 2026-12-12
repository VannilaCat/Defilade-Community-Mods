extends RefCounted

enum Phase { HOME_TRANSPORT, FORWARD_BASE, FORWARD_DEFENCES, THIRD_BASE, COMBINED_ARMS }

enum Style { FORWARD_FOB_FIRST, TRENCH_HOLD_FIRST, HOME_BARRACKS_RUSH }

const STAKE_DISTANCE := 30.0
const RETRY_SECONDS := 40.0
const BASE_TIMEOUT := 185.0
const DEFENCE_TIMEOUT := 150.0

var _seats := {}
var _next_raid := {}
var _next_air := {}


func reset() -> void:
	_seats.clear()
	_next_raid.clear()
	_next_air.clear()


func update(battle: Node, game: Node, supply: SupplyNet, commander: Node, team: int, force: int,
		bases: Array[Node3D], construction: Node3D, barracks: Node3D, squads: Array[Node], contacts: Array[Dictionary]) -> Dictionary:
	var key := Vector2i(team, force)
	var now := float(game.get("sim_time"))
	var home := bases.front() as Fob if not bases.is_empty() else null
	if not _seats.has(key):
		var seed_value := int(game.get("cfg").get("map_seed"))
		var flags: Array[Vector3] = []
		if supply.points != null and not game.get("cfg").get_meta("community_eliminate",false):
			for flag in supply.points.points:
				flags.append(flag.at)
		var axis: Vector3 = (game.call("inward_of", team) as Vector3).cross(Vector3.UP)
		flags.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.dot(axis) < b.dot(axis))
		var origin: Vector3 = game.call("_home", team)
		var mask := int(game.get("cfg").get_meta("community_opening_ai", {}).get(team, 0))
		var rank := 0
		for slot in force:
			rank += int(bool(mask & (1 << slot)))
		var slot_seed := absi(hash(Vector2i(seed_value, team))) + rank
		_seats[key] = {"phase": Phase.HOME_TRANSPORT, "since": now, "start": now, "target": Vector3.INF,
			"retry_at": 0.0, "front": null, "flag": flags[slot_seed % flags.size()] if not flags.is_empty() else battle.get("_operations").call("_sector", game, supply, team, force, maxi(1, supply.forces_of(team))),
			"style": slot_seed % 3, "rng": slot_seed, "unlocked": false, "cards": 0, "digger_buys": 0}
	var plan: Dictionary = _seats[key]
	var forward: Fob
	for base: Fob in bases:
		if base != home and battle.call("_force_matches",base,team,force):
			forward = base
			break
	plan.front = forward
	plan.staking298 = false
	var digger := _digger(battle, game, team, force)
	var elapsed := now - float(plan.since)
	var flag_at: Vector3 = plan.flag
	if home != null:
		if not plan.has("rush"):
			_split_opening(commander, squads, team, home.global_position, plan, now)
		_rush_fire(plan, now)
		_post_recruit(supply, team, force, forward, plan, now)
		var barracks_ready: bool = is_instance_valid(barracks) and barracks.get("built")
		var emergency: bool = supply.balance(team, force) >= 1000 or now - float(plan.start) >= 180
		for contact: Dictionary in contacts:
			if contact.armour and (contact.pos as Vector3).distance_to(home.global_position) <= 95:
				emergency = true
				break
		plan.unlocked = bool(plan.unlocked) or emergency or (forward != null and barracks_ready)
		match int(plan.phase):
			Phase.HOME_TRANSPORT:
				if int(plan.style) == Style.HOME_BARRACKS_RUSH:
					if barracks == null and construction == null:
						var anchors: Array[Node3D] = [home]
						construction = battle.call("_place_shed", game, supply, commander, anchors, team, Facility.Kind.BARRACKS)
					if barracks_ready:
						_queue_rush_card(battle, supply, commander, barracks, team, plan)
					if int(plan.cards) == 2 or elapsed >= 110:
						_enter(plan, Phase.FORWARD_BASE, now)
				elif int(plan.style) == Style.TRENCH_HOLD_FIRST:
					if digger == null and (home.force == force or supply.forces_of(team) == 1):
						_buy_digger(supply, home, team, plan)
					var nearby := 0
					var armour_close := false
					for report in contacts:
						if (report.pos as Vector3).distance_to(flag_at) < 42.0:
							nearby += 1
							armour_close = armour_close or bool(report.armour)
					if _dig_arc(battle, game, supply, team, digger, squads, plan) or now - float(plan.get("arc_progress", plan.since)) >= 110.0 or armour_close or nearby >= 4:
						_enter(plan, Phase.FORWARD_BASE, now)
				else:
					_enter(plan, Phase.FORWARD_BASE, now)
			Phase.FORWARD_BASE:
				if forward != null or elapsed >= BASE_TIMEOUT or supply.at_base_cap(team) and construction == null:
					_enter(plan, Phase.FORWARD_DEFENCES, now)
				elif not construction is Fob:
					var placed := _stake_forward(battle, game, supply, home, home, digger, team, force, contacts, plan, false)
					if placed != null:
						construction = placed
			Phase.FORWARD_DEFENCES:
				var front := forward if forward != null else home
				var anchors: Array[Node3D] = [front]
				var post_ready := _linked_posts(supply, front, team, force) > 0
				if construction == null and int(plan.style) != Style.TRENCH_HOLD_FIRST and not post_ready and elapsed < 70.0:
					construction = battle.call("_place_allied_outpost", game, supply, anchors, team, force)
				elif construction == null and barracks == null:
					construction = battle.call("_place_shed", game, supply, commander, anchors, team, Facility.Kind.BARRACKS)
				if barracks_ready and (post_ready or int(plan.style) == Style.TRENCH_HOLD_FIRST or elapsed >= 70):
					_enter(plan, Phase.THIRD_BASE, now)
			Phase.THIRD_BASE, Phase.COMBINED_ARMS:
				_fill_trucks(supply, commander, bases, team)
				if bases.size() >= 3 or supply.at_base_cap(team):
					plan.phase = Phase.COMBINED_ARMS
				elif construction == null and (forward == null or plan.get("factory_started",false) or (barracks_ready and supply.balance(team,force) > supply.fob_price(team)+850.0)) and (forward == null or _linked_posts(supply,forward,team,force) > 0 or now - float(plan.start) > 345.0):
					construction = _stake_forward(battle, game, supply, home, forward if forward != null else home, digger, team, force, contacts, plan, true)
		if int(plan.style) == Style.HOME_BARRACKS_RUSH and int(plan.cards) > 0 and now - float(plan.start) < 170:
			for squad: Node in squads:
				if int(plan.get("rush_reinforcements", 0)) >= int(plan.cards):
					break
				if squad.has_meta("community_construction_detail") or squad.has_meta("community_opening_rush_until"):
					continue
				plan.rush_reinforcements = int(plan.get("rush_reinforcements", 0)) + 1
				squad.set_meta("community_opening_rush_until", now + 30)
				squad.call("order_move", flag_at)
	var link_base := forward
	if forward != null and _linked_posts(supply,forward,team,force) >= 2:
		link_base = null
		for other: Fob in bases:
			if other != home and other != forward and battle.call("_force_matches",other,team,force) and _linked_posts(supply,other,team,force) < 2:
				link_base = other
				break
	if link_base != null and not plan.staking298 and supply.balance(team,force) >= RtsSettings.cost(CommandLayer.Tool.OUTPOST) + (240 if link_base!=forward else 0):
		var pending: Fob
		for post: Fob in supply.posts:
			if is_instance_valid(post) and post.team==team and not post.built and post.hp>0.0 and post.outpost!=null and battle.call("_force_matches",post,team,force):
				pending = post
				break
		var links: Array[Node3D] = [link_base]
		if pending == null and (construction == null or (construction is Facility and construction.get("kind") == Facility.Kind.HELIPAD)):
			pending = battle.call("_place_allied_outpost", game, supply, links, team, force)
		if pending != null and (construction == null or (construction is Facility and construction.get("kind") == Facility.Kind.HELIPAD)):
			construction = pending
	var works_phase: bool = int(plan.phase) >= Phase.THIRD_BASE or (int(plan.phase) == Phase.FORWARD_DEFENCES and forward != null and is_instance_valid(barracks) and barracks.built)
	if works_phase and digger == null and home != null and not plan.staking298 and construction == null and now >= float(plan.get("buy_next298",0.0)) and supply.balance(team,force) >= 900.0 and (home.force == force or supply.forces_of(team)==1):
		plan.buy_next298 = now+80.0
		if DiggerWork.enabled and home.digger_train_t < 0.0 and DiggerBook.buy(supply,team,home) != null:
			plan.digger_buys += 1
	if works_phase and construction == null and not plan.staking298 and now >= float(plan.get("next_line",0.0)) and (digger != null or squads.any(func(s:Node)->bool:return s.has_meta("community_construction_detail"))):
		plan.line_mode = true
		if _dig_arc(battle, game, supply, team, digger, squads, plan):
			plan.erase("front_line")
			plan.line_serial = int(plan.get("line_serial",0)) + 1
			plan.next_line = now + 7.0
		elif not plan.has("front_line") and int(plan.get("brush_attempt",0)) >= 5:
			plan.brush_attempt = 0
			plan.line_serial = int(plan.get("line_serial",0)) + 1
		plan.line_mode = false
	_dispatch_lifts(battle, game, commander, team, force, squads, contacts, plan, now)
	var uses_digger := false
	if digger != null and construction is Fob and not construction.get("built"):
		uses_digger = _work_with_digger(game, construction as Fob, digger, plan, now, not squads.is_empty())
	else:
		plan.erase("digger_progress")
	return {"site": construction, "digger": uses_digger, "front": forward if forward != null else home,
		"defences": int(plan.phase) >= Phase.FORWARD_DEFENCES, "motorize": bool(plan.unlocked), "opening": plan}


static func _buy_digger(supply: SupplyNet, home: Fob, team: int, plan: Dictionary) -> void:
	if DiggerWork.enabled and home.digger_train_t < 0.0 and int(plan.digger_buys) < 2:
		if DiggerBook.buy(supply, team, home) != null:
			plan.digger_buys += 1


static func _queue_rush_card(battle: Node, supply: SupplyNet, commander: Node, shed: Node, team: int, plan: Dictionary) -> void:
	if int(plan.cards) >= 2 or not battle.call("_can_queue", shed, 2):
		return
	var card := 2 if int(plan.cards) == 0 else 1
	var unit := int(battle.get("_cards").call("unit_of", card))
	var cost := float(commander.call("_unit_cost", Facility.Kind.BARRACKS, unit, team))
	if commander.call("_unit_allowed", team, Facility.Kind.BARRACKS, unit) and supply.train_at(team, shed, unit, cost):
		plan.cards += 1


static func _split_opening(commander: Node, squads: Array[Node], team: int, home: Vector3, plan: Dictionary, now: float) -> void:
	for sq: Squad in squads:
		var men := sq.alive()
		if men.size() < 8:
			continue
		var workers: Array = []
		for brain: SoldierBrain in men:
			if brain != sq.leader and not brain.body.downed and not brain.body.stowed():
				workers.append(brain)
				if workers.size() == 2:
					break
		if workers.size() != 2:
			return
		var builders: Squad = commander.get("war").call("party_of", team, workers, home, "home builders")
		if builders != null:
			builders.set_meta("community_construction_detail", true)
			builders.order_move(home)
			squads.append(builders)
			plan.rush = sq.get_instance_id()
			sq.set_meta("community_assault_squad", true)
			sq.set_meta("community_opening_rush_until", now + 50.0)
			for runner: SoldierBrain in sq.alive():
				SoldierBrain.DIRECT_STANCE.set_rule(runner, 2)
			plan.rush_silent = true
			sq.order_move(plan.flag)
		return


static func _rush_fire(plan: Dictionary, now: float) -> void:
	if not plan.get("rush_silent", false):
		return
	var id := int(plan.rush)
	var sq := instance_from_id(id) as Squad if is_instance_id_valid(id) else null
	if sq == null:
		plan.rush_silent = false
		return
	var gap := sq.centre().distance_to(plan.flag)
	if gap < float(plan.get("rush_gap",INF)) - 3.0:
		plan.rush_gap = gap
		plan.rush_progress = now
	if gap > 35.0 and now - float(plan.get("rush_progress",plan.start)) < 65.0:
		sq.set_meta("community_opening_rush_until", now + 8.0)
		return
	for runner: SoldierBrain in sq.alive():
		SoldierBrain.DIRECT_STANCE.set_rule(runner, 0)
	plan.rush_silent = false
	sq.set_meta("community_opening_rush_until", now + 6.0)


static func _post_recruit(supply: SupplyNet, team: int, force: int, front: Fob, plan: Dictionary, now: float) -> void:
	if front == null or now < float(plan.get("post_check", 0.0)):
		return
	plan.post_check = now + 10.0
	if supply.balance(team, force) < 180.0:
		return
	for post: Fob in supply.posts:
		if not is_instance_valid(post) or post.team != team or (post.force != force and not (post.force < 0 and force == 0 and supply.forces_of(team) == 1)) or not post.built or post.hp <= 0 or post.outpost == null:
			continue
		if post.outpost.link == null or post.outpost.link.to != front or not post.outpost.link.fed() or post.outpost.runners == null:
			continue
		var gr: Object = post.outpost.runners.garrison_of()
		var serial := int(post.get_meta("community_post_recruits", 0))
		if gr != null and gr.call("buy", serial % 2):
			post.set_meta("community_post_recruits", serial + 1)
			plan.post_check = now + 38.0
			return


static func _dig_arc(battle: Node, game: Node, supply: SupplyNet, team: int, vehicle: Vehicle, squads: Array[Node], plan: Dictionary) -> bool:
	var trench := game.get("trench") as TrenchNet
	if trench == null:
		return true
	var now := float(game.get("sim_time"))
	var later := bool(plan.get("line_mode", false))
	var key := "front_line" if later else "ring"
	var id := int(plan.get(key, 0))
	var stroke: TrenchNet.Stroke = trench.strokes.get(id)
	if stroke == null:
		if now < float(plan.get("brush_retry", 0.0)):
			return false
		plan.brush_retry = now + 6.0
		var flag: Vector3 = plan.flag
		var back: Vector3 = flag.direction_to(game.call("_home", team)).slide(Vector3.UP).normalized()
		var side := back.cross(Vector3.UP)
		var serial := int(plan.get("line_serial", 0))
		var attempt := int(plan.get("brush_attempt", 0))
		plan.brush_attempt = attempt + 1
		var half_size := float(game.get("arena").get("half"))
		var origin := flag + back * (20.0 + float(attempt % 3) * 5.0)
		var path := PackedVector2Array()
		if later and serial % 2 == 1:
			# Alternate the original cross-map lines with connected extensions.
			var tip: Vector3 = plan.get("tip298",flag + back * 24.0)
			var heading := -back
			if heading.is_zero_approx():
				heading = game.call("inward_of",team)
			var bend := float([0,1,-1,2,-2][attempt%5])
			var length := 32.0 if attempt < 3 else 21.0
			for i in 6:
				var t := float(i)/5.0
				var pt := tip + heading * (length*t) + side * (bend*9.0*t + float(i%2)*2.5)
				path.append(Vector2(pt.x,pt.z))
		elif later:
			serial = int(serial / 2)
			var lane := serial % 5
			if serial >= 5:
				var along := side * (1.0 if serial % 2 else -1.0)
				var lim := half_size - 32.0
				var tx := (signf(along.x)*lim-origin.x)/along.x if absf(along.x)>0.001 else INF
				var tz := (signf(along.z)*lim-origin.z)/along.z if absf(along.z)>0.001 else INF
				var room := maxf(0.0,minf(tx,tz)-24.0)
				var strip := int((serial-5)/2) % maxi(1,ceili(room/48.0))
				origin += along * minf(room, (strip+1)*48.0)
			elif lane == 1 or lane == 3:
				var along := side * (1.0 if lane == 1 else -1.0)
				var lim := half_size - 32.0
				var tx := (signf(along.x)*lim-origin.x)/along.x if absf(along.x)>0.001 else INF
				var tz := (signf(along.z)*lim-origin.z)/along.z if absf(along.z)>0.001 else INF
				origin += along * maxf(0.0,minf(tx,tz)-24.0)
			else:
				origin += side * (float(lane - 2) * 32.0)
			origin += back * float(serial / 5 % 3) * 12.0
			for i in 7:
				var pt := origin + side * float(i-3)*9.0 + back * float(i%2)*2.0
				path.append(Vector2(pt.x,pt.z))
		else:
			origin += side * float([0,1,-1,2,-2][attempt%5])*6.0
			for i in 17:
				var pt := origin + back.rotated(Vector3.UP,TAU * float(i%16)/16.0)*8.0
				path.append(Vector2(pt.x,pt.z))
		for pt in path:
			if maxf(absf(pt.x),absf(pt.y)) > half_size - 8.0 or not battle.call("_clear_base_lane",supply,Vector3(pt.x,0,pt.y),4.0):
				return false
		if later and vehicle != null and supply.river != null:
			for sample in path:
				if not battle.call("_dry_drive",supply,vehicle,Vector3(sample.x,0.0,sample.y)):
					return false
		var face := TrenchBrush.enemy_front(game.get("arena"), team)
		var fit := TrenchFit.new(trench, team)
		fit.begin()
		var result: Dictionary = fit.fit(path, FrontWorks.Style.DRAWN, face, FrontWorks.Kind.FIRE, false)
		var pieces: Array = result.get("lines", [])
		if pieces.size() != 1:
			return false
		var piece: PackedVector2Array = pieces[0]
		if piece.size() < 2 or (not later and piece[0].distance_to(piece[-1]) > 2.5):
			return false
		if later and piece[0].distance_to(piece[-1]) < 12.0:
			return false
		var price := TrenchBrush.sections(piece).size() * RtsSettings.cost(CommandLayer.Tool.TRENCH)
		if supply.balance(team) < price + (160 if later else 0):
			return false
		id = trench.plan_stroke(piece, FrontWorks.Kind.FIRE, face, team, {})
		if id == 0:
			return false
		if price > 0:
			supply.spend(team, price)
		plan[key] = id
		if later:
			plan.work_time298 = now
			plan.work_done298 = 0
			if int(plan.get("line_serial",0))%2 == 1:
				plan.end298 = Vector3(piece[-1].x,0,piece[-1].y)
		plan.brush_attempt = 0
		plan.dug_at = Vector3(piece[0].x,0,piece[0].y)
		stroke = trench.strokes[id]
	var done := stroke.dug_count()
	if not later and done > int(plan.get("arc_done",0)):
		plan.arc_done = done
		plan.arc_progress = now
	if later and done > int(plan.get("work_done298",0)):
		plan.work_time298 = now
		plan.work_done298 = done
	if done >= stroke.spans.size():
		if later and plan.has("end298"):
			plan.tip298 = plan.end298
			plan.follow298 = now + 35.0
			plan.erase("end298")
		if not later and is_instance_id_valid(int(plan.get("rush",0))):
			var sq := instance_from_id(int(plan.rush)) as Squad
			if sq != null:
				sq.order_move(plan.dug_at)
		return true
	if later and now - float(plan.get("work_time298",now)) > 100.0:
		# Resume the paid stroke after another job instead of buying duplicates.
		plan.next_line = now + 20.0
		plan.work_time298 = now
		if vehicle != null and vehicle.digger != null and vehicle.digger.order_stroke_id == id:
			vehicle.digger.on_order(vehicle.global_position)
		return false
	if vehicle != null and vehicle.digger != null:
		if vehicle.digger.order_stroke_id != id:
			vehicle.digger.order_stroke(id)
	else:
		for i in stroke.spans.size():
			if not trench.works.has(TrenchNet.section_key(id,i)):
				continue
			var mid := stroke.mid(i)
			for sq: Squad in squads:
				if sq.has_meta("community_construction_detail"):
					for brain: SoldierBrain in sq.alive():
						if not brain.build_ordered:
							brain.order_build_at(Vector3(mid.x,0,mid.y))
			break
	return false


func phase_of(team: int, force: int) -> int:
	return int(_seats.get(Vector2i(team, force), {}).get("phase", Phase.HOME_TRANSPORT))


func is_motorized(team: int, force: int) -> bool:
	return bool(_seats.get(Vector2i(team, force), {}).get("unlocked", false))


static func _enter(plan: Dictionary, phase: int, now: float) -> void:
	plan.phase = phase
	plan.since = now
	plan.target = Vector3.INF
	plan.erase("travel_left")
	plan.erase("travel_since")
	plan.retry_at = 0.0


static func _fill_trucks(supply: SupplyNet, commander: Node, bases: Array, team: int) -> bool:
	var missing := false
	for base: Fob in bases:
		if supply.lorries_of(base) >= 1 + SupplyNet.extra_lorries():
			continue
		missing = true
		if not commander.call("road_hot", team, base) and supply.truck_error(team, base).is_empty():
			supply.buy_truck(team, base)
			break
	return not missing


static func _work_with_digger(game: Node, site: Fob, vehicle: Vehicle, plan: Dictionary, now: float, has_builders: bool) -> bool:
	var digger: DiggerWork = vehicle.digger
	var work: Vector2i = site.get("site_cell")
	if digger == null or not digger.can_take(work):
		return false
	var trench := game.get("trench") as TrenchNet
	var done := float(trench.works[work].done)
	var progress: Dictionary = plan.get("digger_progress", {})
	if int(progress.get("site", 0)) != site.get_instance_id() or done > float(progress.get("done", 0.0)):
		progress = {"site": site.get_instance_id(), "done": done, "at": now}
		plan.digger_progress = progress
	if has_builders and now - float(progress.at) > 35.0:
		if digger.order_key == work:
			vehicle.stop()
			digger.on_order(vehicle.global_position)
		return false
	if digger.order_key != work:
		digger.order_work(work)
	return true


static func _linked_posts(supply: SupplyNet, front: Fob, team: int, force: int) -> int:
	var count := 0
	for post: Fob in supply.posts:
		if not is_instance_valid(post) or post.team != team or (post.force != force and not (post.force < 0 and force == 0 and supply.forces_of(team) == 1)) or not post.built or post.hp <= 0.0:
			continue
		if post.outpost != null and post.outpost.link != null and post.outpost.link.to == front and post.outpost.link.fed():
			count += 1
	return count


static func _digger(battle: Node, game: Node, team: int, force: int) -> Vehicle:
	for vehicle: Vehicle in game.get("vehicles"):
		if is_instance_valid(vehicle) and not vehicle.dead and vehicle.team == team and vehicle.is_digger() and battle.call("_force_matches", vehicle, team, force):
			return vehicle
	return null


func _stake_forward(battle: Node, game: Node, supply: SupplyNet, home: Fob,
		anchor: Fob, digger: Vehicle, team: int, force: int, contacts: Array[Dictionary], plan: Dictionary, flank: bool) -> Fob:
	if digger == null or plan.get("foot_fob", false):
		if not plan.get("foot_fob", false) and DiggerWork.enabled and int(plan.digger_buys) < 2 and (home.force == force or supply.forces_of(team) == 1):
			_buy_digger(supply, home, team, plan)
			return null
		var anchors: Array[Node3D] = [anchor]
		return battle.call("_expand_allied_fob", game, supply, anchors, team, force, contacts) as Fob
	if digger.digger == null or supply.balance(team, force) < supply.fob_price(team):
		return null
	var now := float(game.get("sim_time"))
	var at: Vector3 = plan.target
	if now >= float(plan.retry_at) and (not at.is_finite() or digger.global_position.distance_to(at) > STAKE_DISTANCE):
		plan.retry_at = now + RETRY_SECONDS
		at = _site(battle, game, supply, home, anchor, digger, team, force, contacts, flank, plan.flag)
		plan.target = at
	if not at.is_finite():
		return null
	if digger.global_position.distance_to(at) > STAKE_DISTANCE:
		plan.staking298 = true
		var left := digger.global_position.distance_to(at)
		if left < float(plan.get("travel_left", INF)) - 3.0:
			plan.travel_left = left
			plan.travel_since = now
		elif now - float(plan.get("travel_since", now)) > 35.0:
			plan.foot_fob = true
			return null
		if not digger.has_orders() or digger.order_point().distance_squared_to(at) > 30.0 * 30.0:
			digger.order_to(at)
		return null
	var fob := supply.build_fob(at, team, true)
	if fob == null:
		plan.target = Vector3.INF
		plan.retry_at = now + 4.0
		return null
	plan.target = Vector3.INF
	plan.erase("travel_since")
	plan.erase("travel_left")
	fob.set_meta("community_digger_fob", true)
	return fob


func _site(battle: Node, game: Node, supply: SupplyNet, home: Fob,
		anchor: Fob, digger: Vehicle, team: int, force: int, contacts: Array[Dictionary], flank: bool, line: Vector3) -> Vector3:
	var front: Vector3 = game.call("inward_of", team)
	var direction := front
	var spacing := maxf(supply.min_spacing(), supply.own_spacing())
	if flank:
		direction = front.rotated(Vector3.UP, (1.22 if force % 2 == 0 else -1.22))
	else:
		var to_line := line - anchor.global_position
		to_line.y = 0.0
		if to_line.length_squared() > 1.0:
			direction = to_line.normalized()
	var best := Vector3.INF
	var score := INF
	for radius: float in [spacing + 10.0, spacing + 30.0, spacing + 62.0, spacing + 100.0]:
		for angle: float in [0.0, 0.29, -0.29, 0.58, -0.58, 0.87, -0.87, 1.2, -1.2, 1.55, -1.55]:
			var at: Vector3 = battle.call("_clamp_arena", game, anchor.global_position + direction.rotated(Vector3.UP, angle) * radius)
			var setback := (line - at).dot(front)
			if not flank and game.get("cfg").get_meta("community_eliminate",false):
				# Keep the supply hub on our side of the centre even when the assault sector is far beyond it.
				setback = -at.dot(front)
			if not flank and (at - home.global_position).dot(front) < 0.0:
				continue
			if not (battle.call("_nearest_enemy", at, contacts, 72.0) as Dictionary).is_empty():
				continue
			if not supply.placement_error(at, team, true).is_empty() or (supply.river != null and not battle.call("_dry_drive",supply,digger,at)):
				continue
			var target_gap := setback if not flank and game.get("cfg").get_meta("community_eliminate",false) else at.distance_to(line)
			var cost := maxf(0.0, 20.0 - setback) * 5.0 + absf(target_gap - 100.0) + digger.global_position.distance_to(at) * 0.30 + absf(angle) * 18.0
			if flank and supply.points != null:
				var near_flag := INF
				for flag in supply.points.points:
					near_flag = minf(near_flag, at.distance_to(flag.at))
				cost += absf(near_flag - 46.0) * 2.0
			if cost < score:
				best = at
				score = cost
	return best


func advance_drives(battle: Node, game: Node, commander: Node, team: int, force: int,
		home: Node3D, front: Node3D, contacts: Array[Dictionary]) -> void:
	var now := float(game.get("sim_time"))
	var plan: Dictionary = _seats[Vector2i(team, force)]
	_continue_raid(battle, game, commander, plan, contacts, now)
	_air_sortie(battle, game, commander, team, force, plan, contacts, now)
	var guards: Array[Vehicle] = []
	var ai_mask := int(game.get("cfg").get_meta("community_opening_ai", {}).get(team, 0))
	for hull: Vehicle in game.get("vehicles"):
		if not is_instance_valid(hull) or hull.team != team or hull.dead or hull.force < 0 or (ai_mask & (1 << hull.force)) == 0:
			continue
		if hull.force == force and hull.get_meta("community_planned_drive", "") == "push" and now >= float(hull.get_meta("community_push_until", 0.0)):
			hull.remove_meta("community_planned_drive")
		if hull.aad != null:
			guards.append(hull)
	if home == null or front == null:
		return
	guards.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return a.get_instance_id() < b.get_instance_id())
	var inward: Vector3 = game.call("inward_of", team)
	var side := Vector3(-inward.z, 0.0, inward.x)
	for i in guards.size():
		var guard := guards[i]
		if guard.force != force or guard.factory_departing() or guard.has_meta("community_service"):
			continue
		var at := home.global_position + inward * 24.0 + side * 20.0
		if i > 0 and front != home:
			at = front.global_position - inward * 18.0 + side * (-22.0 if i % 2 == 1 else 22.0)
		guard.set_meta("community_planned_drive", "air cover")
		_order(battle, game, commander, guard, at)


func _dispatch_lifts(battle: Node, game: Node, commander: Node, team: int, force: int, squads: Array[Node], contacts: Array[Dictionary], plan: Dictionary, now: float) -> void:
	var trips: Dictionary = plan.get("lifts", {})
	plan.lifts = trips
	for id: int in trips.keys():
		var active: Dictionary = trips[id]
		_continue_raid(battle, game, commander, active, contacts, now)
		if not active.has("raid"):
			trips.erase(id)
	var candidates := _available_drives(commander, team, force, false)
	for car: Vehicle in game.get("vehicles"):
		if not is_instance_valid(car) or car.dead or car.player or car.team != team or car.force != force or car.heli != null or car.bay == null or not car.is_transport() or car.is_logistics():
			continue
		if car.tracks_dead or car.factory_departing() or car.hp < car.max_hp()*0.62 or car.has_meta("community_service") or car.has_meta("community_planned_drive") or car.bay.aboard() > 0 or car.bay.has_claims():
			continue
		if not car.has_orders() and not car in candidates:
			candidates.append(car)
	for car: Vehicle in candidates:
		if car.has_meta("community_first_lift") or car.bay.has_claims() or car.is_logistics():
			continue
		var best: Squad
		var closest := INF
		for sq: Squad in squads:
			if not battle.call("free_squad",sq) or sq.has_meta("community_service"):
				continue
			var men := sq.alive()
			if men.is_empty() or car.bay.free_seats() < mini(2,men.size()) or men.any(func(m: SoldierBrain): return m.build_ordered or m.body.stowed() or m.body.downed):
				continue
			var gap := sq.centre().distance_to(car.global_position)
			if gap < closest:
				closest = gap
				best = sq
		if best == null:
			continue
		if closest > 32.0:
			_order(battle,game,commander,car,best.centre())
			continue
		var goal: Vector3 = plan.flag
		if game.get("supply").points != null:
			var nearest := INF
			for point in game.get("supply").points.points:
				var gap: float = car.global_position.distance_to(point.at)
				if point.holder != team and gap < nearest:
					nearest = gap
					goal = point.at
			if nearest == INF:
				goal = commander.call("_enemy_ground",team)
		if not goal.is_finite():
			continue
		var group := best.alive()
		if group.size() > car.bay.free_seats():
			var passengers: Array = []
			for brain: SoldierBrain in group:
				if brain != best.leader and passengers.size() < mini(car.bay.free_seats(),group.size()-2):
					passengers.append(brain)
			if passengers.size() < 2:
				continue
			var detail: Squad = commander.get("war").call("party_of",team,passengers,car.global_position,"mounted detail")
			if detail == null:
				continue
			best = detail
		var boarded := 0
		car.stop()
		for brain: SoldierBrain in best.alive():
			boarded += int(car.bay.order_aboard(brain.body))
		if boarded == 0:
			continue
		car.set_meta("community_planned_drive","lift")
		best.set_meta("community_raid_until",now+165.0)
		trips[car.get_instance_id()] = {"raid":{"carrier":car,"squad":best,"route":[goal],"goal":goal,"prey":null,"leg":0,"boarded":boarded,"depart":now+17.0,"end":now+165.0,"delivery":true}}
		plan.lifts_started = int(plan.get("lifts_started",0)) + 1


func plan_attacks(battle: Node, commander: Node, team: int, force: int, free: Array) -> void:
	var game: Node = commander.get("game")
	var supply: SupplyNet = game.get("supply")
	var now := float(game.get("sim_time"))
	var plan: Dictionary = _seats[Vector2i(team, force)]
	if now >= 210.0 + force * 5.0 and now >= float(_next_raid.get(team, 0.0)) and not plan.has("raid"):
		_start_raid(battle, game, commander, team, force, free, plan, now)
	if free.is_empty():
		return
	# Let one spare squad occupy a completed extension, never an unfinished section.
	if free.size() >= 2 and now < float(plan.get("follow298",0.0)):
		var tip: Vector3 = plan.tip298
		var escort := commander.call("_nearest",free,tip) as Squad
		if is_instance_valid(escort) and not escort.in_contact() and escort.centre().distance_to(tip) < 130.0 and not escort.alive().any(func(m):return m.build_ordered or m.body.stowed()):
			free.erase(escort)
			plan.erase("follow298")
			escort.set_meta("community_build_until",now+12.0)
			commander.call("_assign",escort,{"task":RtsCommander.Task.CAPTURE,"at":tip,"ref":null,"score":1.0})
	var tanks := _available_drives(commander, team, force, true)
	if tanks.is_empty():
		return
	var objectives: Array[Vector3] = []
	if supply.points != null and not game.get("cfg").get_meta("community_eliminate",false):
		for point in supply.points.points:
			if point.holder != team:
				objectives.append(point.at)
	if objectives.is_empty():
		var sector: Vector3 = battle.get("_operations").get("sectors").get(Vector2i(team,force),plan.flag)
		for enemy: Fob in supply.fobs:
			if is_instance_valid(enemy) and enemy.team != team and enemy.built and enemy.hp > 0.0 and not enemy.post:
				objectives.append(enemy.global_position)
		objectives.sort_custom(func(a: Vector3,b: Vector3): return a.distance_squared_to(sector)<b.distance_squared_to(sector))
		if objectives.size()>1:
			objectives.resize(1)
		if objectives.is_empty():
			objectives.append(sector)
	var front: Vector3 = game.call("inward_of", team)
	var flank := Vector3(-front.z, 0.0, front.x)
	objectives.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.dot(flank) < b.dot(flank))
	var count := mini(objectives.size(), ceili(tanks.size() / 2.0))
	count = mini(count, free.size())
	for i in count:
		var target := objectives[(force + i) % objectives.size()]
		tanks.sort_custom(func(a: Vehicle, b: Vehicle) -> bool:
			return a.global_position.distance_squared_to(target) < b.global_position.distance_squared_to(target))
		var lead: Vehicle = tanks.pop_front()
		var wing: Vehicle = tanks.pop_front() if not tanks.is_empty() else null
		var direction := (target - lead.global_position).slide(Vector3.UP).normalized()
		if direction.is_zero_approx():
			direction = front
		var across := direction.cross(Vector3.UP)
		for tank: Vehicle in [lead, wing]:
			if tank == null:
				continue
			tank.set_meta("community_planned_drive", "push")
			tank.set_meta("community_push_until", now + 20.0)
			_order(battle, game, commander, tank, target - direction * 11.0 +
				across * (10.0 if tank == lead else -10.0))
		var cover := lead.global_position - direction * 20.0
		if lead.global_position.distance_to(target) < 56.0:
			cover = target - direction * 17.0
		var follow := commander.call("_nearest", free, cover) as Node
		if is_instance_valid(follow):
			free.erase(follow)
			commander.call("_assign", follow, {"task": RtsCommander.Task.CAPTURE,
				"at": battle.call("_clamp_arena", game, cover), "ref": null, "score": 1.0})


static func _available_drives(commander: Node, team: int, force: int, tanks: bool) -> Array[Vehicle]:
	var result: Array[Vehicle] = []
	var game: Node = commander.get("game")
	for hull: Vehicle in game.get("vehicles"):
		if not is_instance_valid(hull) or hull.dead or hull.team != team or hull.force != force or hull.player or hull.tracks_dead:
			continue
		if float(hull.get_meta("community_reverse_until", 0.0)) > float(game.get("sim_time")) or hull.factory_departing() or hull.hp < hull.max_hp() * 0.62 or hull.has_meta("community_service"):
			continue
		if tanks:
			if hull.get_meta("community_planned_drive","") == "push" and hull.has_orders() and float(hull.get_meta("community_push_until",0.0)) > float(game.get("sim_time")):
				continue
			if (not hull.is_tank() and hull.variant != 12075 and not hull.has_method("_launch_grenades")) or hull.get_meta("community_planned_drive", "push") != "push":
				continue
		elif hull.has_meta("community_planned_drive") or not hull.is_transport() or hull.heli != null or hull.bay == null or hull.bay.aboard() > 0:
			continue
		var mounted: Object = commander.get("mounted")
		var ops: Object = commander.get("ops")
		var armour: Object = commander.get("armour")
		var force_board: Object = armour.get("force")
		if (mounted != null and mounted.call("holds_hull", hull)) or (ops != null and ops.call("holds_hull", hull)) or armour.call("busy", hull) or (force_board != null and force_board.call("holds_hull", hull)):
			continue
		result.append(hull)
	return result


func _start_raid(battle: Node, game: Node, commander: Node, team: int, force: int, free: Array, plan: Dictionary, now: float) -> void:
	var carriers := _available_drives(commander, team, force, false)
	if free.size() < 2:
		return
	if carriers.is_empty():
		plan.want_carrier = now >= float(plan.get("carrier_after", 0.0))
		return
	var squad: Squad
	for section: Squad in free:
		if (section.alive() as Array).any(func(brain: SoldierBrain): return brain.body.cls.rockets):
			squad = section
			break
	if squad == null:
		plan.want_at = true
		squad = free.front() as Squad
	var carrier: Vehicle
	var men := squad.alive()
	var nearest := INF
	for candidate: Vehicle in carriers:
		var distance: float = candidate.global_position.distance_to(squad.centre())
		if distance > 75.0:
			continue
		if candidate.kind in [Vehicle.Kind.KOZAK, Vehicle.Kind.MAXXPRO, Vehicle.Kind.STRYKER, Vehicle.Kind.BTR, Vehicle.Kind.JEEP, Vehicle.Kind.APC]:
			distance *= 0.4
		if candidate.bay.free_seats() >= men.size() and distance < nearest:
			carrier = candidate
			nearest = distance
	if carrier == null:
		return
	var our_base: Vector3 = game.call("_home", team)
	var contacts: Array[Dictionary] = battle.call("_scan_enemies", game, game.get("supply"), team)
	var prey := _raid_target(contacts, our_base, false)
	var goal: Vector3 = prey.global_position if prey != null else commander.call("_enemy_ground", team)
	if prey is Facility:
		goal = (prey as Facility).target_centre()
	if not goal.is_finite():
		return
	var front := (goal - our_base).slide(Vector3.UP).normalized()
	var half := float(game.get("arena").get("half"))
	var sequence := int(plan.get("raid_count", 0))
	var style := posmod(int(plan.rng) + sequence, 3)
	var side := front.cross(Vector3.UP) * (-1.0 if (int(plan.rng) + sequence) % 2 else 1.0)
	var route: Array[Vector3] = []
	if style == 0:
		var edge := side / maxf(0.01, maxf(absf(side.x), absf(side.z))) * (half - 26.0)
		route.append(battle.call("_clamp_arena", game, our_base.lerp(goal, 0.2) + edge))
		route.append(battle.call("_clamp_arena", game, goal + edge))
	elif style == 1:
		route.append(battle.call("_clamp_arena", game, our_base.lerp(goal, 0.6) + side * half * 0.52))
	route.append(goal)
	carrier.stop()
	carrier.set_meta("community_planned_drive", "raid")
	var boarding := 0
	for brain: SoldierBrain in men:
		boarding += int(carrier.bay.order_aboard(brain.body))
	if boarding == 0:
		carrier.remove_meta("community_planned_drive")
		return
	free.erase(squad)
	squad.set_meta("community_raid_until", now + 165.0)
	plan.raid_count = sequence + 1
	plan.want_carrier = false
	_next_raid[team] = now + 95 + posmod(int(plan.rng) + 19 * sequence, 46)
	plan.raid = {"carrier": carrier, "squad": squad, "route": route, "prey": weakref(prey) if prey != null else null, "goal": goal,
		"boarded": boarding, "depart": now + 17.0, "end": now + 165.0, "leg": 0, "style": style}


func _continue_raid(battle: Node, game: Node, commander: Node, plan: Dictionary, contacts: Array[Dictionary], now: float) -> void:
	if not plan.has("raid"):
		return
	var raid: Dictionary = plan.raid
	var carrier := raid.get("carrier") as Vehicle if is_instance_valid(raid.get("carrier")) else null
	var squad := raid.get("squad") as Squad if is_instance_valid(raid.get("squad")) else null
	var timeout := now >= float(raid.end)
	if is_instance_valid(carrier) and not carrier.dead and is_instance_valid(squad) and not timeout:
		var riders: int = carrier.bay.aboard()
		if now < float(raid.depart) and riders < int(raid.boarded):
			return
		if riders > 0 or bool(raid.get("unloading", false)):
			var route: Array = raid.route
			var leg := int(raid.leg)
			if leg < route.size() - 1 and carrier.global_position.distance_to(route[leg]) < 32.0:
				raid.leg = leg + 1
			var target: Vector3 = route[int(raid.leg)]
			var distance := carrier.global_position.distance_to(raid.goal)
			if distance > 45.0 and (distance > 95.0 or (battle.call("_nearest_enemy", carrier.global_position, contacts, 48.0) as Dictionary).is_empty()):
				_order(battle, game, commander, carrier, target)
				return
			carrier.stop()
			if raid.get("delivery",false):
				carrier.set_meta("community_first_lift",true)
			raid.unloading = true
			carrier.bay.release_claims()
			carrier.bay.unload(raid.goal)
			if carrier.bay.aboard() > 0:
				return
			var prey: Node3D = raid.prey.get_ref() if raid.prey != null else null
			var focus: Variant = _attack_target(prey, squad.team)
			if focus != null:
				carrier.attack(focus)
			commander.call("_assign", squad, {"task": RtsCommander.Task.RAID, "at": raid.goal, "ref": null, "score": 1.0})
			var orders := preload("res://scripts/ai/field_order.gd")
			orders.give_attack(game, squad.team, squad.alive(), [squad], raid.goal)
			if focus != null:
				for brain: SoldierBrain in squad.alive():
					brain.attack(focus)
					if focus is StructureDamage.Target and brain.body.has_rocket() and brain.body.carrier == null:
						var aim: Vector3 = focus.aim_point(brain.body.global_position)
						var rocket_distance: float = brain.body.global_position.distance_to(aim)
						var cmd: Node = game.get("command")
						if rocket_distance >= 15.0 and rocket_distance <= 65.0 and is_instance_valid(cmd) and cmd.has_method("_rocket_now"):
							cmd.call("_rocket_now", brain.body, aim)
			squad.set_meta("community_raid_until", now + 18.0)
		else:
			squad.remove_meta("community_raid_until")
	elif is_instance_valid(squad):
		squad.remove_meta("community_raid_until")
	if is_instance_valid(carrier):
		carrier.remove_meta("community_planned_drive")
		if timeout and not carrier.dead and carrier.bay.aboard() > 0:
			carrier.bay.unload(carrier.global_position)
	plan.erase("raid")


static func _attack_target(prey: Node3D, team: int) -> Variant:
	if not is_instance_valid(prey) or prey.get("team") == team:
		return null
	if prey is Fob or prey is Facility:
		var target := StructureDamage.Target.new(prey)
		target.asker = team
		return target if target.standing() else null
	return prey


static func _raid_target(contacts: Array[Dictionary], origin: Vector3, air: bool) -> Node3D:
	var best: Node3D
	var highest := -INF
	for report in contacts:
		if not is_instance_valid(report.get("unit")):
			continue
		var unit := report.get("unit") as Node3D
		if not is_instance_valid(unit):
			continue
		var value := 0.0
		if unit is Vehicle:
			var hull := unit as Vehicle
			value = (10.0 if air else 7.0) if hull.launcher != null else (5.0 if hull.is_logistics() else 0.0)
		elif unit is Fob:
			value = 7.0
		elif unit is Facility:
			value = 5.0
		if value <= 0.0:
			continue
		for guard in contacts:
			if guard.armour and (guard.pos as Vector3).distance_squared_to(unit.global_position) < 55.0 * 55.0:
				value -= 0.65
		value -= origin.distance_to(unit.global_position) * 0.001
		if value > highest:
			best = unit
			highest = value
	return best


func _air_sortie(battle: Node, game: Node, commander: Node, team: int, force: int, plan: Dictionary, contacts: Array[Dictionary], now: float) -> void:
	if now < 360.0:
		return
	var flight: Dictionary = plan.get("flight", {})
	if flight.is_empty():
		if now < float(_next_air.get(team, 0.0)):
			return
		for hull: Vehicle in game.get("vehicles"):
			if not is_instance_valid(hull) or hull.dead or hull.team != team or hull.force != force or hull.heli == null or hull.heli.door_gun != null or hull.kind == Vehicle.Kind.BLACKHAWK:
				continue
			if hull.hp < hull.max_hp() * 0.65 or not commander.get("air").call("idle", hull):
				continue
			var prey := _raid_target(contacts, hull.global_position, true)
			if prey == null or not hull.heli.pad.is_finite():
				continue
			var pad: Vector3 = hull.heli.pad
			var across := pad.direction_to(prey.global_position).cross(Vector3.UP)
			var mid := pad.lerp(prey.global_position, 0.55)
			var via := Vector3.INF
			var safest := -INF
			for sign_value in [-1.0, 1.0]:
				var choice: Vector3 = battle.call("_clamp_arena", game, mid + across * float(game.get("arena").get("half")) * 0.65 * float(sign_value))
				var clearance := 1000.0
				for hit in contacts:
					if not is_instance_valid(hit.get("unit")):
						continue
					var guard := hit.get("unit") as Vehicle
					if guard != null and guard.aad != null:
						var nearest := Geometry3D.get_closest_point_to_segment(guard.global_position, pad, choice)
						var ingress := Geometry3D.get_closest_point_to_segment(guard.global_position, choice, prey.global_position)
						clearance = minf(clearance, minf(nearest.distance_to(guard.global_position), ingress.distance_to(guard.global_position)))
				if clearance > safest:
					via = choice
					safest = clearance
			if safest < 220.0:
				continue
			flight = {"hull": weakref(hull), "prey": weakref(prey), "via": via, "pad": pad, "leg": 0, "hp": hull.hp, "until": now + 100}
			plan.flight = flight
			_next_air[team] = now + 75 + posmod(int(plan.rng) + int(now), 36)
			hull.set_meta("community_air_sortie", true)
			hull.heli.order_to(via)
			break
		return
	var hull := flight.hull.get_ref() as Vehicle
	if not is_instance_valid(hull) or hull.dead:
		plan.erase("flight")
		return
	var prey := flight.prey.get_ref() as Node3D
	var threatened := false
	for hit in contacts:
		if not is_instance_valid(hit.get("unit")):
			continue
		var guard := hit.get("unit") as Vehicle
		if guard != null and guard.aad != null and guard.global_position.distance_to(hull.global_position) < 220.0 and hull.hp < float(flight.hp):
			threatened = true
	flight.hp = hull.hp
	if int(flight.leg) < 2 and (threatened or hull.hp < hull.max_hp() * 0.45 or hull.heli.dry() or not is_instance_valid(prey) or now >= float(flight.until)):
		flight.leg = 2
		hull.heli.order_to(flight.via)
	elif int(flight.leg) == 0 and hull.global_position.slide(Vector3.UP).distance_to((flight.via as Vector3).slide(Vector3.UP)) < 38.0:
		var focus: Variant = _attack_target(prey, team)
		if focus != null and hull.attack(focus):
			flight.leg = 1
		else:
			flight.leg = 2
			hull.heli.order_to(flight.via)
	elif int(flight.leg) == 2 and (hull.global_position.slide(Vector3.UP).distance_to((flight.via as Vector3).slide(Vector3.UP)) < 40.0 or now > float(flight.until) + 35.0):
		flight.leg = 3
		hull.heli.land(flight.pad)
	elif int(flight.leg) == 3 and not hull.heli.airborne():
		hull.remove_meta("community_air_sortie")
		plan.erase("flight")


static func _order(battle: Node, game: Node, commander: Node, hull: Vehicle, at: Vector3) -> void:
	if float(hull.get_meta("community_reverse_until", 0.0)) > float(game.get("sim_time")):
		return
	var safe: Vector3 = battle.call("_clamp_arena", game, at)
	if hull.global_position.distance_squared_to(safe) > 13.0 * 13.0 and (not hull.has_orders() or hull.order_point().distance_squared_to(safe) > 18.0 * 18.0):
		hull.order_to(safe)
	commander.get("armour").call("note_order", hull)

# Cross one radial road at a time. A captured hub opens the second leg.
func island_route(p: Vector3, home: Vector3, enemy: Vector3, advance: bool, stop: float) -> Vector3:
	var outer := home.normalized()
	if not advance or not enemy.is_finite():
		return outer*stop
	var exit := enemy.normalized()
	if p.length()>80.0 and p.dot(exit)<p.length()*0.94:
		return outer*50.0
	if p.dot(exit)<42.0:
		return exit*55.0
	return enemy-exit*35.0

func island_move(v: Vehicle, dest: Vector3, now: float) -> void:
	if v.factory_departing() or v.tracks_dead or v.global_position.distance_to(dest)<8.0:
		return
	if now<float(v.get_meta("plots_drive",0.0)) or (v.has_orders() and v.order_point().distance_to(dest)<12.0):
		return
	v.set_meta("plots_drive",now+6.0)
	v.order_to(dest)

func island_air(v: Vehicle, troops: Array[Node], home: Vector3, beach: Vector3, enemy: Vector3, now: float, serial: int) -> void:
	if not v.heli.pad.is_finite() or now<float(v.get_meta("plots_flight",0.0)):
		return
	var pad: Vector3 = v.heli.pad
	var stage := int(v.get_meta("plots_leg",0))
	var lift := v.bay!=null and (serial==1 or v.kind==Vehicle.Kind.BLACKHAWK)
	if stage==3:
		if v.heli.airborne() or v.global_position.distance_to(pad)>15.0:
			v.heli.land(pad)
			v.set_meta("plots_flight",now+15.0)
			return
		v.set_meta("plots_leg",0)
		v.set_meta("plots_flight",now+15.0)
		return
	if stage==2:
		var landing: Vector3 = v.get_meta("plots_lz")
		if v.global_position.distance_to(landing)<16.0 and not v.heli.airborne():
			v.bay.unload(landing)
			v.set_meta("plots_leg",3)
			v.set_meta("plots_flight",now+5.0)
		elif now>float(v.get_meta("plots_abort",0.0)):
			v.set_meta("plots_leg",3)
		else:
			v.heli.land(landing)
			v.set_meta("plots_flight",now+15.0)
		return
	if lift:
		if v.bay.aboard()>0 and (not v.bay.has_claims() or stage==1):
			v.bay.release_claims()
			v.heli.land(beach)
			v.set_meta("plots_lz",beach)
			v.set_meta("plots_leg",2)
			v.set_meta("plots_flight",now+15.0)
			v.set_meta("plots_abort",now+105.0)
			return
		if v.bay.has_claims():
			return
		for sq: Squad in troops:
			if sq.centre().distance_to(home)>80.0 or sq.alive().any(func(m):return m.body.stowed() or m.build_ordered or m.body.downed):
				continue
			var claimed := 0
			for m: SoldierBrain in sq.alive():
				if v.bay.free_seats()>0 and v.bay.order_aboard(m.body):
					claimed+=1
			if claimed>0:
				troops.erase(sq)
				sq.set_meta("community_build_until",now+35.0)
				v.set_meta("plots_leg",1)
				v.set_meta("plots_flight",now+22.0)
				return
		if v.kind==Vehicle.Kind.BLACKHAWK:
			return
	if enemy.is_finite():
		v.heli.order_to(enemy+enemy.direction_to(home)*85.0+home.normalized().cross(Vector3.UP)*40.0)
		v.set_meta("plots_leg",3)
		v.set_meta("plots_flight",now+55.0)

