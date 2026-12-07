extends Node

const CHECK_INTERVAL := 0.30
const BOARD_DELAY := 2.1
const BOARD_GAP := 3.5
const SERVICE_GAP := 4.0

var _net: Script
var _repair_jobs: Script
var _repair_rate := 6.0
var _driver := 0
var _hull_sizes: Array
var _world_mask := 1
var _match: Node
var _clock := 0.0
var _next := 0.0
var _board_wait := {}


func _ready() -> void:
	set_physics_process(false)
	set_process_input(false)
	var build := load("res://scripts/core/build_stamp.gd") as Script
	if build == null or build.get_script_constant_map().get("STAMP") != "04 Dec 06:23":
		return
	_net = load("res://scripts/core/net.gd") as Script
	_repair_jobs = load("res://scripts/logistics/repair_jobs.gd") as Script
	var vehicle := load("res://scripts/vehicles/vehicle.gd") as Script
	var crew := load("res://scripts/vehicles/vehicle_crew.gd") as Script
	var soldier := load("res://scripts/units/soldier.gd") as Script
	if null in [_net, _repair_jobs, vehicle, crew, soldier]:
		return
	_driver = int(crew.get_script_constant_map().get("DRIVER", 0))
	_repair_rate = float(_repair_jobs.get_script_constant_map().get("HP_PER_S", _repair_rate))
	_hull_sizes = vehicle.get_script_constant_map().HULL
	_world_mask = int(soldier.get_script_constant_map().get("LAYER_WORLD", 1))
	set_physics_process(true)
	set_process_input(true)


func _physics_process(delta: float) -> void:
	if _net.call(&"puppet"):
		return
	var game := _battle()
	if _match != game:
		_match = game
		_board_wait.clear()
		_clock = 0.0
		_next = 0.0
	if game == null:
		return
	_clock += delta
	if _clock < _next:
		return
	_next = _clock + CHECK_INTERVAL
	var work: Array[Node3D] = []
	var seen := {}
	for hull: Node3D in game.get("vehicles"):
		if not _stopped_ground_vehicle(hull):
			continue
		_check_boarders(hull, seen)
		if game.get("supply") != null and (_wants_driver(hull) or _damaged(hull)):
			work.append(hull)
	for id in _board_wait.keys():
		if not seen.has(id):
			_board_wait.erase(id)
	if not work.is_empty():
		_service_nearby(game, work)


func _battle() -> Node:
	var game := get_tree().current_scene
	if game == null or not game.has_method(&"net_build_match") or game.get("command") == null:
		return null
	var cfg: Object = game.get("cfg")
	return game if cfg != null and not cfg.get("backdrop") and not game.get("match_over") else null


func _stopped_ground_vehicle(hull: Node3D) -> bool:
	return (is_instance_valid(hull) and not hull.get("dead") and not hull.get("net_puppet")
		and hull.get("heli") == null and absf(float(hull.get("_speed"))) <= 0.4)


func _check_boarders(hull: Node3D, seen: Dictionary) -> void:
	var bay: Node = hull.get("bay")
	if not is_instance_valid(bay):
		return
	var claims: Dictionary = bay.get("claimed")
	var yields: Dictionary = bay.get("_yields")
	for body: Node3D in claims.keys():
		if not _on_foot(body, int(hull.get("team"))) or not bool(claims[body][2]):
			continue
		if body.get_meta(&"boarding", bay) != bay or (yields.has(body) and bay.call(&"_his_since", body)):
			continue
		if not _within_hull_gap(hull, body.global_position, BOARD_GAP) or body.get("velocity").length_squared() > 0.16:
			continue
		var id := body.get_instance_id()
		seen[id] = true
		if not _board_wait.has(id) or _board_wait[id][0] != bay.get_instance_id():
			_board_wait[id] = [bay.get_instance_id(), _clock]
		elif _clock - float(_board_wait[id][1]) >= BOARD_DELAY and _clear_to_hull(hull, body.global_position):
			# The reservation is still live. Use native embark and capacity checks,
			# with the shorter entry animation when the walking route has stalled.
			if bay.call(&"embark", body, bool(claims[body][0]), false):
				bay.call(&"let_go", body)
				body.remove_meta(&"boarding")
				_board_wait.erase(id)


func _service_nearby(game: Node, targets: Array[Node3D]) -> void:
	var served := {}
	for body: Node3D in game.get("soldiers"):
		if not is_instance_valid(body) or not _on_foot(body, int(body.get("team"))) or not _engineer(body):
			continue
		var brain: Node = body.get("brain")
		if (brain.get("net_stub") or brain.get("suspended") or is_instance_valid(brain.call(&"hull_errand")) or brain.call(&"has_target")
				or brain.call(&"in_danger") or body.call(&"is_moving")):
			continue
		var best: Node3D
		var distance := INF
		for hull: Node3D in targets:
			if hull.get("team") != body.get("team") or not _same_seat(hull, body) or served.has(hull):
				continue
			var d := hull.global_position.distance_squared_to(body.global_position)
			if d < distance and _within_hull_gap(hull, body.global_position, SERVICE_GAP):
				best = hull
				distance = d
		if not is_instance_valid(best) or not _clear_to_hull(best, body.global_position):
			continue
		var fitter: Node = best.get_meta(&"fitter") if best.has_meta(&"fitter") else null
		if is_instance_valid(fitter) and fitter.call(&"hull_errand") == best:
			continue
		if best.call(&"gear_damaged") and brain.call(&"repair", best):
			best.set_meta(&"fitter", brain)
			served[best] = true
		elif _damaged(best):
			# A nearby fitter contributes even if right-click also marked a repair site.
			var maximum := float(best.call(&"max_hp"))
			best.set("hp", minf(maximum, float(best.get("hp")) + _repair_rate * CHECK_INTERVAL))
			served[best] = true
		elif _wants_driver(best):
			var crew: Node = best.get("crew")
			var fillers: Array = crew.get("filler")
			var assigned: Node = fillers[_driver]
			var busy: bool = (is_instance_valid(assigned) and is_instance_valid(assigned.get("brain"))
				and assigned.get("brain").call(&"hull_errand") == best)
			if not busy and brain.call(&"crew_order", best, _driver):
				fillers[_driver] = body
				served[best] = true


func _input(event: InputEvent) -> void:
	if (not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_RIGHT
			or event.shift_pressed or event.ctrl_pressed or event.alt_pressed or Input.is_key_pressed(KEY_R)):
		return
	var game := _battle()
	if game == null or game.get("_noinput") or get_tree().paused:
		return
	var pause_menu: Node = game.get("pause_menu")
	if is_instance_valid(pause_menu) and pause_menu.get("is_open"):
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered != null and hovered.mouse_filter == Control.MOUSE_FILTER_STOP:
		return
	var command: Node = game.get("command")
	if command.get("build_mode") or command.get("spectating") or command.call(&"placing_order"):
		return
	var hull: Node3D = command.call(&"_vehicle_under_mouse")
	if not is_instance_valid(hull) or hull.get("dead") or hull.get("heli") != null or hull.get("team") != command.get("team"):
		return
	var workers: Array = command.get("selected_men")
	if workers.is_empty() or not workers.all(func(brain):
		return (is_instance_valid(brain) and _on_foot(brain.get("body"), int(hull.get("team")))
			and _engineer(brain.get("body")) and _same_seat(hull, brain.get("body")))):
		return
	if _damaged(hull) or _wants_driver(hull):
		var body: Node3D = workers[0].get("body")
		var at: Vector3 = hull.call(&"repair_point", body.global_position)
		if not _damaged(hull):
			at = hull.get("crew").call(&"hatch_ground", _driver)
		command.call(&"_order_men_to", at)
		get_viewport().set_input_as_handled()


func _damaged(hull: Node3D) -> bool:
	return hull.call(&"gear_damaged") or _repair_jobs.call(&"needs", hull)


func _wants_driver(hull: Node3D) -> bool:
	var crew: Node = hull.get("crew")
	return is_instance_valid(crew) and crew.call(&"wants", _driver)


static func _on_foot(body: Node3D, team: int) -> bool:
	return (is_instance_valid(body) and body.get("team") == team and not body.get("dead") and not body.get("downed")
		and not body.get("surrendered") and body.get("carrier") == null)


static func _same_seat(hull: Node, body: Node) -> bool:
	return int(hull.get("force")) < 0 or int(body.get("force")) < 0 or hull.get("force") == body.get("force")


static func _engineer(body: Node) -> bool:
	if not is_instance_valid(body):
		return false
	var cls: Object = body.get("cls")
	return cls != null and cls.get("repairs") and is_instance_valid(body.get("brain"))


func _within_hull_gap(hull: Node3D, position: Vector3, gap: float) -> bool:
	var local := hull.to_local(position)
	var hull_size: Vector3 = _hull_sizes[int(hull.get("kind"))]
	var offset_x := maxf(0.0, absf(local.x) - hull_size.x * 0.5)
	var offset_z := maxf(0.0, absf(local.z) - hull_size.z * 0.5)
	return absf(local.y) <= 1.35 and Vector2(offset_x, offset_z).length_squared() <= gap * gap


func _clear_to_hull(hull: Node3D, position: Vector3) -> bool:
	var from := position + Vector3.UP
	var to := hull.global_position + Vector3.UP
	var query := PhysicsRayQueryParameters3D.create(from, to, _world_mask, [(hull as CollisionObject3D).get_rid()])
	return hull.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
