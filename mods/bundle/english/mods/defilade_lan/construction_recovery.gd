extends Node

const RUIN_SNAP := 6.0
const MARK_CLOSE := 1.0

var _ruins: Array[Dictionary] = []


func _ready() -> void:
	Engine.set_meta(&"community_fob_digger_delivery", _deliver_digger)
	Engine.set_meta(&"community_fob_ruin", _remember_loss)
	Engine.set_meta(&"community_fob_snap", _snap)
	Engine.set_meta(&"community_fob_rebuild_error", _placement_error)
	Engine.set_meta(&"community_fob_rebuild_rate", _rate)
	Engine.set_meta(&"community_fob_rebuild_finish", _complete)


func _exit_tree() -> void:
	for key in [&"community_fob_digger_delivery", &"community_fob_ruin", &"community_fob_snap",
			&"community_fob_rebuild_error", &"community_fob_rebuild_rate", &"community_fob_rebuild_finish"]:
		Engine.remove_meta(key)


func _deliver_digger(net: SupplyNet, base: Fob, preferred: Vector3) -> Vehicle:
	var game: Node = net.game
	var occupied: Array[Vector3] = []
	for hull: Vehicle in game.get("vehicles"):
		if is_instance_valid(hull) and hull.global_position.distance_squared_to(base.global_position) < 6400.0:
			occupied.append(hull.global_position)
	var verge := Vector3(preferred.x - base.global_position.x, 0, preferred.z - base.global_position.z).normalized()
	if verge == Vector3.ZERO:
		verge = Vector3.FORWARD
	var hull: Vehicle
	var half := float(game.get("arena").get("half"))
	for step in 8:
		var dir := verge.rotated(Vector3.UP, TAU * float(step) / 8.0)
		var raw := base.global_position + dir * (Fob.PAD * 0.5 + 9.0 + float(step / 4) * 5.0)
		var point: Vector3 = game.call("_free_vehicle_spot", raw, occupied)
		var flat := Vector2(point.x, point.z)
		if not point.is_finite() or absf(point.x) > half - 6.0 or absf(point.z) > half - 6.0:
			continue
		if base.traffic_rect().grow(2.0).has_point(flat) or point.distance_squared_to(base.global_position) > 4900.0:
			continue
		if occupied.any(func(other: Vector3): return other.distance_squared_to(point) < 36.0):
			continue
		if not DiggerWayOut.free_now(game.get("map"), point):
			continue
		hull = game.call("spawn_rts_vehicle", base.team, point, Vehicle.Kind.EXCAVATOR)
		if is_instance_valid(hull):
			hull.force = maxi(SupplyNet.ordering_force, 0)
			break
	_clear_order(net, base, not is_instance_valid(hull))
	return hull


func _clear_order(net: SupplyNet, base: Fob, refund: bool) -> void:
	var id := base.get_instance_id()
	if not net._digger_paid.has(id):
		return
	var cost := float(net._digger_paid[id])
	var force := int(net._digger_force.get(id, -1))
	net._digger_paid.erase(id)
	net._digger_force.erase(id)
	base.digger_train_t = -1.0
	if refund:
		net.credit(base.team, cost, force)
		net.credit_men(base.team, float(SupplyNet.men_for_tool(CommandLayer.Tool.EXCAVATOR)), force)


func _remember_loss(net: SupplyNet, base: Fob, quiet: bool) -> void:
	if not Net.puppet():
		_clear_order(net, base, not quiet)
	if quiet or base.post or not base.built or net.is_main_fob(base):
		return
	var at := Vector3(base.global_position.x, 0, base.global_position.z)
	var game: Node = net.game
	var arena: Node = game.get("arena")
	if not is_instance_valid(arena):
		return
	var old := _ruin_at(game, base.team, at, MARK_CLOSE)
	if not old.is_empty():
		return
	var marker := Label3D.new()
	marker.text = "Forward Base Ruins"
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.fixed_size = true
	marker.font_size = 22
	marker.outline_size = 7
	marker.modulate = Color("e2ad68")
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(marker)
	marker.global_position = at + Vector3.UP * 5.0
	var command: Node = game.get("command")
	marker.visible = is_instance_valid(command) and int(command.get("team")) == base.team
	_ruins.append({"arena_id": arena.get_instance_id(), "at": at, "team": base.team, "marker": marker})


func _ruin_at(game: Node, team: int, point: Vector3, radius: float) -> Dictionary:
	var arena: Node = game.get("arena")
	if not is_instance_valid(arena) or not point.is_finite():
		return {}
	var id := arena.get_instance_id()
	_ruins = _ruins.filter(func(ruin: Dictionary): return ruin.arena_id == id)
	var flat := Vector3(point.x, 0, point.z)
	var best := {}
	var nearest := radius * radius
	for ruin in _ruins:
		if int(ruin.team) != team:
			continue
		var distance := flat.distance_squared_to(ruin.at)
		if distance < nearest:
			best = ruin
			nearest = distance
	return best


func _snap(command: Node, point: Vector3) -> Vector3:
	if int(command.get("tool")) != CommandLayer.Tool.FOB or not is_instance_valid(command.get("game")):
		return point
	var ruin := _ruin_at(command.get("game"), int(command.get("team")), point, RUIN_SNAP)
	return ruin.get("at", point)


func _placement_error(command: Node, point: Vector3) -> String:
	if int(command.get("tool")) != CommandLayer.Tool.FOB or not is_instance_valid(command.get("game")):
		return ""
	if _ruin_at(command.get("game"), int(command.get("team")), point, RUIN_SNAP).is_empty():
		return ""
	var diggers: Array = command.call("_held_diggers")
	return "Select an excavator to rebuild" if diggers.is_empty() else ""


func _rate(base: Fob) -> float:
	return 0.5 if not base.post and not _ruin_at(base.game, base.team, base.global_position, MARK_CLOSE).is_empty() else 1.0


func _complete(base: Fob) -> void:
	if base.post or not is_instance_valid(base.game):
		return
	var ruin := _ruin_at(base.game, base.team, base.global_position, MARK_CLOSE)
	if ruin.is_empty():
		return
	var marker: Label3D = ruin.marker
	if is_instance_valid(marker):
		marker.queue_free()
	_ruins.erase(ruin)
	var at := Vector3(base.global_position.x, 0, base.global_position.z)
	for post: Outpost in Outpost.live:
		if not is_instance_valid(post) or post.game != base.game or post.ruin or post.team != base.team:
			continue
		var link: OutpostLink = post.link
		if link == null or at.distance_squared_to(link.to_at) >= MARK_CLOSE * MARK_CLOSE:
			continue
		if is_instance_valid(link.to) and not link.to.is_queued_for_deletion() and link.to.hp > 0.0:
			continue
		if link.stroke() != null:
			link.to = base
		elif not Net.puppet():
			OutpostLink.lay(post, base)
