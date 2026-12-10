extends RefCounted

const META := &"community_fire_priority"
const GROUP := &"community_priority_hulls"

static func eligible(hull: Node) -> bool:
	if not is_instance_valid(hull) or not hull is Vehicle or hull.get("dead"):
		return false
	var kind := int(hull.get("kind"))
	return hull.call("is_tank") or hull.call("is_ifv") or kind in [Vehicle.Kind.BTR, Vehicle.Kind.ARTILLERY, Vehicle.Kind.HIND, Vehicle.Kind.APACHE] or hull.get("zu") != null or (is_instance_valid(hull.get("aad")) and hull.get("aad").has_method("_ground_pick"))

static func assign(hull: Node, mode: int) -> bool:
	if not eligible(hull) or mode < 0 or mode > 2:
		return false
	hull.set_meta(META,mode)
	if hull.has_meta("community_preferred_target"):
		hull.remove_meta("community_preferred_target")
	if mode != 0 and (hull.call("is_tank") or hull.call("is_ifv")):
		hull.set_meta("community_fire_choice",apply_direct)
	elif hull.has_meta("community_fire_choice"):
		hull.remove_meta("community_fire_choice")
	if mode == 1 and hull.get("heli") != null:
		hull.set_meta("community_soft_first",true)
	elif hull.has_meta("community_soft_first"):
		hull.remove_meta("community_soft_first")
	var aa: Node = hull.get("aad")
	if mode == 1 and aa != null and aa.has_method("_ground_pick"):
		hull.set_meta("community_ground_first",prefer_ground)
	elif hull.has_meta("community_ground_first"):
		hull.remove_meta("community_ground_first")
	if mode != 0 and not hull.is_in_group(GROUP):
		hull.add_to_group(GROUP)
	elif mode == 0 and hull.is_in_group(GROUP):
		hull.remove_from_group(GROUP)
	return true

static func prefer_ground(aa: Node) -> bool:
	var hull: Node3D = aa.get("veh")
	if not is_instance_valid(hull) or hull.get("net_puppet") or not aa.get("enabled") or aa.get("stage_hold") or not aa.get("ground_on") or int(aa.get("rounds")) <= 0:
		return false
	var man: Node3D = hull.get("attack_man")
	if is_instance_valid(man):
		var tracker: Node3D = aa.get("_tracker")
		if tracker == null or not aa.call("_ground_ok",man) or man.call("stowed") or man.call("hidden_from",hull.global_position) or not hull.call("_can_see",tracker.global_position,man):
			return false
	elif hull.call("attacking") or not hull.has_meta("community_ground_first"):
		return false
	else:
		man = aa.call("_ground_pick")
	if not is_instance_valid(man):
		return false
	aa.set("ground_t",man)
	aa.set("target",null)
	return true

static func choose(hull: Node3D, game: Node, mode: int) -> Node3D:
	var launcher: Node = hull.get("launcher")
	var range_m := float(hull.call("hull_reach" if mode==2 else "weapon_range"))
	if launcher != null:
		if not launcher.call("ready") or launcher.call("busy"):
			return null
		range_m = float(launcher.call("reach_max"))
	var eye: Vector3 = hull.call("view_eye")
	if hull.call("is_tank"):
		var turret: Node3D = hull.get("_turret")
		if turret != null: eye = turret.global_position+Vector3.UP*0.3
		return hull.call("_pick_hull",eye) if mode==2 else hull.call("_pick_target",range_m)
	if hull.call("is_ifv"):
		var mount: Node3D = hull.get("_mg")
		if mount != null: eye = mount.global_position+Vector3.UP*0.5
		if mode==1: return hull.call("_mg_pick",eye)
		if hull.call("_tow_ready"): range_m = maxf(range_m,Vehicle.tow_reach())
		return hull.call("_ifv_pick_hull",eye,range_m,Vehicle.IFV_MIN_RANGE)
	var team := int(hull.get("team"))
	var best := range_m * range_m
	var found: Node3D
	var pool: Array = game.get("vehicles") if mode==2 else game.call("enemies_near",team,hull.global_position,range_m)
	for target: Node3D in pool:
		if not is_instance_valid(target) or target.get("team")==team or target.get("dead"):
			continue
		var dist := hull.global_position.distance_squared_to(target.global_position)
		if dist > best or not hull.call("can_attack",target):
			continue
		if target is Soldier and (target.get("downed") or target.get("surrendered") or target.call("stowed") or target.call("hidden_from",hull.global_position)):
			continue
		if Surrender.holds_fire(game,team,target.global_position,Vehicle.SHELL_BLAST+2.0):
			continue
		if target is Vehicle:
			if not hull.call("sees_hull",eye,target):
				continue
		elif not hull.call("_can_see",eye,target):
			continue
		found=target
		best=dist
	return found

# These two weapon drivers call this after their normal acquisition step.
# Preserve explicit targets, area fire, movement, weapon minima and line of sight.
static func apply_direct(hull: Node3D, sight: Vector3) -> void:
	if hull.get("net_puppet") or hull.call("attacking") or not hull.has_meta("community_preferred_target"):
		return
	var target: Node3D = hull.get_meta("community_preferred_target").get_ref()
	if not is_instance_valid(target) or target.get("dead"): return
	if hull.call("is_tank"):
		var direct: Object = hull.get("hull_direct")
		if direct != null and direct.get("shell_at") != Vector3.INF: return
		if target is Vehicle:
			var aim: Vector3 = hull.call("_hull_aim_at",sight,target)
			if aim.is_finite():
				hull.set("_auto_hull",target)
				hull.set("_forced_aim",aim)
				hull.set("_target",null)
		elif hull.call("_gun_man_in_envelope",target) and Vehicle.HULL_GUNNERY.sees(hull,sight,target) and not Vehicle.HULL_GUNNERY.near_friend_of(hull,sight,target):
			hull.set("_auto_hull",null)
			hull.set("_forced_aim",Vector3.INF)
			hull.set("_target",target)
	elif target is Vehicle:
		var reach := Vehicle.tow_reach() if hull.call("_tow_ready") else float(hull.call("weapon_range"))
		if hull.call("_ifv_hull_ok",target,sight,reach,Vehicle.IFV_MIN_RANGE):
			hull.set("_ifv_hull",target)
			hull.set("_mg_target",null)
	elif hull.call("_mg_man_in_envelope",target) and hull.call("_can_see",sight,target):
		hull.set("_mg_target",target)
		hull.set("_ifv_hull",null)

static func engage(hull: Node3D, game: Node) -> void:
	if not eligible(hull) or hull.call("attacking") or hull.get("net_puppet"):
		return
	var mode := int(hull.get_meta(META,0))
	if mode == 0:
		return
	var direct := bool(hull.call("is_tank") or hull.call("is_ifv"))
	# Gunships and flak guns apply the preference in their own acquisition pass.
	if hull.get("heli") != null or (hull.get("aad") != null and hull.get("aad").has_method("_ground_pick")):
		return
	if not direct and hull.call("has_orders"): return
	var target := choose(hull,game,mode)
	if direct:
		if target != null: hull.set_meta("community_preferred_target",weakref(target))
		elif hull.has_meta("community_preferred_target"): hull.remove_meta("community_preferred_target")
		return
	if target == null:
		return
	hull.call("attack",target)
