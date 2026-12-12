extends Node
## Defilade 步兵可靠登车/登机 MOD
## 彻底修复步兵无法上车或上直升机（含地面载具、停机坪着陆直升机、悬停索降接人直升机）。
## 支持单人与多人联机（客户端走原版 _load RPC，主机/单人负责登车兜底与卡位解除）。

const CHECK_INTERVAL := 0.20
const GROUND_EMBARK_GAP := 5.8
const GROUND_EMBARK_STUCK_S := 0.9
const GROUND_MAX_SPEED := 1.2
const BOARD_HOLD_GAP := 12.0
const REBOARD_TIMEOUT := 28.0
const HELI_GROUND_RADIUS := 8.5
const HELI_GROUND_STUCK_S := 0.7
const HELI_ROPE_RADIUS := 7.5
const HELI_ROPE_STUCK_S := 0.9
const HELI_ROPE_FALLBACK_S := 5.5
const RESEND_STUCK_S := 1.0
const WALK_IN_STUCK_S := 4.5
const CLIMB_FOLLOW := 4.0
const CLIMB_PER_ROPE := 2

var _net: Script
var _repair_jobs: Script
var _hull_sizes: Array
var _match: Node
var _clock := 0.0
var _next := 0.0
var _stall := {}      # soldier_id -> [bay_id, since_t, last_pos]
var _rope_wait := {}  # soldier_id -> [bay_id, since_t]
var _walk_wait := {}  # soldier_id -> [bay_id, since_t]
var _pending_reboard := {} # Soldier -> [weak bay, last explicit order serial, roof request, expiry]
var _compat := false
var _actions := PopupMenu.new()
var _action_hull: Node3D
var _action_command: Node
var _action_men: Array
var _walk: Script
var _brain: Script
var _tick_crew: Script


func _ready() -> void:
	set_physics_process(false)
	set_process_input(false)
	var build := load("res://scripts/core/build_stamp.gd") as Script
	if build == null:
		return
	_net = load("res://scripts/core/net.gd") as Script
	_tick_crew = load("res://scripts/core/tick_crew.gd") as Script
	_repair_jobs = load("res://scripts/logistics/repair_jobs.gd") as Script
	var vehicle := load("res://scripts/vehicles/vehicle.gd") as Script
	if null in [_net, _repair_jobs, vehicle]:
		return
	var hulls = vehicle.get("HULL")
	if hulls == null:
		var v_consts := vehicle.get_script_constant_map()
		hulls = v_consts.get(&"HULL", v_consts.get("HULL"))
	if hulls is Array and not hulls.is_empty():
		_hull_sizes = hulls
	else:
		_hull_sizes = []
	_compat = true
	Engine.set_meta("community_restore_props", _restore_props)
	Engine.set_meta("community_pack_weapon_team", _pack_weapon_team)
	Engine.set_meta("community_board_walk", _walk_to_reserved_seat)
	Engine.set_meta("community_queue_reboard", _queue_reboard)
	Engine.set_meta("community_prepare_board", _prepare_board)
	Engine.set_meta("community_clear_board", _clear_board_state)
	Engine.set_meta("community_board_casualty", _board_casualty)
	Engine.set_meta("community_pickup_selected_casualties", _pickup_selected_casualties)
	Engine.set_meta("community_save_boarding_order", _save_boarding_order)
	Engine.set_meta("community_leave_transport", _leave_transport)
	_walk = load("res://scripts/ai/hull_walk.gd")
	_brain = load("res://scripts/ai/soldier_brain.gd")
	add_child(_actions)
	_actions.id_pressed.connect(_choose_action)
	set_physics_process(true)
	set_process_input(true)
	print("[Reliable Boarding] Loaded: fixed infantry vehicle and helicopter boarding.")


func _battle() -> Node:
	var game := get_tree().current_scene
	if game == null or not game.has_method(&"net_build_match") or game.get("command") == null:
		return null
	var cfg: Object = game.get("cfg")
	return game if cfg != null and not cfg.get("backdrop") and not game.get("match_over") else null


func _input(event: InputEvent) -> void:
	if (not _compat or not event is InputEventMouseButton or not event.pressed
			or event.button_index != MOUSE_BUTTON_RIGHT
			or event.shift_pressed or event.ctrl_pressed or event.alt_pressed
			or Input.is_key_pressed(KEY_R)):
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
	command.call(&"_prune_selection")
	var men: Array = command.get("selected_men")
	var hull := _pick_friendly_transport(game, command, event.position)
	if not is_instance_valid(hull):
		return
	if men.is_empty():
		if not hull in command.get("selected_vehicles") or hull.get("bay") == null or int(hull.get("bay").call("aboard")) == 0:
			return
	_offer_actions(command, hull)
	get_viewport().set_input_as_handled()

func _offer_actions(command: Node, hull: Node3D) -> void:
	_action_hull = hull
	_action_command = command
	_action_men = (command.get("selected_men") as Array).duplicate()
	var bay: Node = hull.get("bay")
	_actions.clear()
	for caption: String in ["Hide", "Repair", "Board", "Take cover"]:
		_actions.add_item(caption)
	var ambush := int(_brain.get_script_constant_map().Stance.AMBUSH)
	_actions.set_item_disabled(0, (command.call("held_recons") as Array).is_empty() and not _brain.call("stance_allowed", ambush, command.get("team")))
	_actions.set_item_disabled(1, not _repair_jobs.call("needs", hull))
	_actions.set_item_disabled(2, not _can_request_board(bay, _action_men))
	_actions.set_item_disabled(3, not _walk.call("can_cover", hull))
	if _action_men.is_empty():
		for i in 4: _actions.set_item_disabled(i, true)
	if bay != null and int(bay.call("aboard")) > 0:
		_actions.add_item("Disembark")
	_actions.reset_size()
	_actions.popup_on_parent(Rect2i(Vector2i(get_viewport().get_mouse_position()), Vector2i.ZERO))

func _choose_action(id: int) -> void:
	var command := _action_command
	var hull := _action_hull
	var game := _battle()
	if game == null or game.get("command") != command or not is_instance_valid(hull) or hull.get("dead") or hull.get("team") != command.get("team"):
		return
	command.call("_prune_selection")
	if _action_men != command.get("selected_men"):
		return
	match id:
		0:
			if not (command.call("held_recons") as Array).is_empty():
				command.call("recon_order", true)
			else:
				var rear := hull.global_position + hull.global_basis.z.normalized() * 6.0
				if _net.call("puppet"):
					command.call("_net_send", "_order_secure", [rear, 6.0, null, true])
				else:
					command.call("_order_secure", rear, 6.0, null, true)
		1: command.call("_repair_order", hull)
		2:
			var bay: Node = hull.get("bay")
			if _can_request_board(bay, _action_men):
				if command.call("_load", hull):
					command.call("_say", 0)
		3: command.call("_cover_hull", hull)
		4: command.call("_unload", hull)


func _can_request_board(bay: Node, men: Array) -> bool:
	if not is_instance_valid(bay):
		return false
	if int(bay.call("free_seats")) > 0:
		return true
	for brain in men:
		var body: Node = brain.get("body")
		if is_instance_valid(body) and (_leaving_same_bay(bay, body) or bay.get("claimed").has(body)):
			return true
	return false


static func _leaving_same_bay(bay: Node, body: Node) -> bool:
	var hull: Node = bay.get("vehicle")
	if (not is_instance_valid(hull) or body.get("carrier") != hull or hull.get("dead")
			or body.get("dead") or body.get("downed") or body.get("surrendered")
			or body.get("team") != hull.get("team")):
		return false
	if hull.get("net_puppet"):
		return not body.call("stowed")
	return (not bay.call("seated", body) and not bay.get("_climbers").has(body)
		and not bay.get("_walk_in").has(body) and not bay.get("_after").has(body))


func _queue_reboard(bay: Node, body: Node, _yields: bool, on_top: bool) -> bool:
	if not is_instance_valid(body) or not _leaving_same_bay(bay, body):
		return false
	var brain: Node = body.get("brain")
	if not is_instance_valid(brain):
		return false
	_pending_reboard[body] = [weakref(bay), int(brain.get("direct_serial")), on_top, _clock + REBOARD_TIMEOUT]
	return true


func _tick_reboards() -> void:
	for body in _pending_reboard.keys():
		var entry: Array = _pending_reboard[body]
		var bay: Node = entry[0].get_ref()
		if not is_instance_valid(body) or not is_instance_valid(bay) or _clock >= float(entry[3]):
			_pending_reboard.erase(body)
			continue
		var brain: Node = body.get("brain")
		var hull: Node = bay.get("vehicle")
		if (not is_instance_valid(hull) or hull.get("dead") or body.get("dead") or body.get("downed")
				or body.get("surrendered") or not is_instance_valid(brain)
				or int(brain.get("direct_serial")) != int(entry[1])):
			_pending_reboard.erase(body)
			continue
		if _leaving_same_bay(bay, body):
			continue
		if not _on_foot(body, int(hull.get("team"))):
			_pending_reboard.erase(body)
		elif bay.call("order_aboard", body, true, true, bool(entry[2])):
			_pending_reboard.erase(body)


func _prepare_board(bay: Node, body: Node3D, direct: bool, yields: bool) -> void:
	var previous: Variant = body.get_meta("boarding", false)
	if previous is Object and is_instance_valid(previous) and previous != bay:
		previous.call("let_go", body)
	var claims: Dictionary = bay.get("claimed")
	if not direct or not claims.has(body):
		return
	var drone: Object = body.get("drone_op")
	if is_instance_valid(drone):
		drone.call("stand_down")
	var claim: Array = claims[body]
	var was_direct := bool(claim[2])
	var yielded: bool = bay.get("_yields").has(body) and bay.call("_his_since", body)
	claim[2] = true
	body.set_meta("boarding", bay)
	body.remove_meta("community_board_route_at")
	if not was_direct or yielded:
		bay.call("_send_board", body, bay.call("_board_reach", body, bool(claim[0])), true)
	if yields:
		var brain: Node = body.get("brain")
		if is_instance_valid(brain):
			bay.get("_yields")[body] = [int(brain.get("direct_serial")), SimClock.ms()]


func _clear_board_state(bay: Node, body: Variant) -> void:
	if not is_instance_valid(body):
		return
	var exception: Variant = body.get_meta("community_board_collision", false)
	if exception is WeakRef:
		var hull: Node = exception.get_ref()
		if not is_instance_valid(hull) or hull == bay.get("vehicle"):
			if is_instance_valid(hull):
				body.remove_collision_exception_with(hull)
			body.remove_meta("community_board_collision")
	if body.get_meta("boarding", false) == bay:
		body.remove_meta("boarding")
		body.remove_meta("community_board_route_at")
	bay.get("_spot_sent").erase(body)


# Called by the authoritative bay once it accepts a fresh seat reservation.
func _pack_weapon_team(body: Node3D) -> void:
	for field: StringName in [&"atgm_team", &"mortar_team"]:
		var unit: Object = body.get(field)
		if not is_instance_valid(unit):
			continue
		for member: StringName in [&"no1", &"no2"]:
			var other: Node = unit.get(member)
			if is_instance_valid(other) and other != body:
				var bay: Node = other.get_meta("boarding", null) if other.has_meta("boarding") else null
				if other.get("carrier") != null or (is_instance_valid(bay) and bay.get("claimed").has(other)):
					return
		if field == &"mortar_team":
			unit.call("dismantle")
			continue
		unit.set("ordered", null)
		unit.set("target", null)
		unit.set("_after_pack", -1)
		if unit.get("deployed"):
			unit.call("_finish_packing")
		else:
			unit.call("_release_brains")
			unit.call("_go", unit.get_script().get_script_constant_map().State.IDLE)
		var prop: Node3D = unit.get("launcher")
		if is_instance_valid(prop):
			prop.hide()


func _restore_props(unit: Node) -> void:
	if not Thread.is_main_thread() or not unit.is_inside_tree() or unit.is_queued_for_deletion() or unit.get("deployed"):
		return
	if is_instance_valid(unit.get("launcher")) or not unit.call("_serviceable"):
		return
	for key: String in ["no1","no2"]:
		var member: Node = unit.get(key)
		if not is_instance_valid(member) or member.call("stowed") or member.get("dead"):
			return
	for key: String in ["drill1","drill2"]:
		var rig: Object = unit.get(key)
		if is_instance_valid(rig):
			rig.call("detach")
	unit.set("launcher", null)
	unit.call("_build_props")


# Player-directed seat reservations take precedence over automatic combat cover.
# Native pathfinding and movement remain responsible for obstacles and terrain.
func _walk_to_reserved_seat(brain: Node) -> bool:
	var body: Node3D = brain.get("body")
	if not is_instance_valid(body) or not body.has_meta("boarding"):
		return false
	var bay: Node = body.get_meta("boarding")
	if not _has_direct_claim(body, bay):
		return false
	var last: float = body.get_meta("community_board_route_at", -2.0)
	if _clock - last >= 0.65:
		# TacticalMap's coarse search uses shared scratch data. Follow the
		# stock brain's path scheduler and do the search after workers join.
		if int(_tick_crew.get("phase")) != 0:
			_tick_crew.call("note", _route_to_boarding.bind(brain, bay))
		else:
			_route_to_boarding(brain, bay)
	return true


func _has_direct_claim(body: Node3D, bay: Node) -> bool:
	if not is_instance_valid(body) or not is_instance_valid(bay) or not _on_foot(body, int(body.get("team"))) or body.call("blast_helpless"):
		return false
	var claim: Array = bay.get("claimed").get(body, [])
	if claim.size() < 3 or not bool(claim[2]):
		return false
	return not (bay.get("_yields").has(body) and bay.call("_his_since", body))


func _route_to_boarding(brain: Node, bay: Node) -> void:
	if not is_instance_valid(brain) or not is_instance_valid(bay):
		return
	var body: Node3D = brain.get("body")
	if not is_instance_valid(body) or not body.has_meta("boarding") or body.get_meta("boarding") != bay:
		return
	if not _has_direct_claim(body, bay):
		return
	var last: float = body.get_meta("community_board_route_at", -2.0)
	if _clock - last < 0.65:
		return
	var claim: Array = bay.get("claimed")[body]
	var goal: Vector3 = bay.call("_board_reach", body, bool(claim[0]))
	if not goal.is_finite():
		return
	if not body.call("is_moving") or goal.distance_squared_to(brain.get("_path_goal")) > 4.0:
		body.set_meta("community_board_route_at", _clock)
		brain.call("errand_path", goal, 3.4)


func _exit_tree() -> void:
	for key: String in ["community_restore_props", "community_queue_reboard", "community_prepare_board", "community_clear_board", "community_board_casualty", "community_pickup_selected_casualties", "community_save_boarding_order", "community_leave_transport"]:
		Engine.remove_meta(key)
	if Engine.get_meta("community_board_walk", Callable()) == _walk_to_reserved_seat:
		Engine.remove_meta("community_board_walk")
	if Engine.get_meta("community_pack_weapon_team", Callable()) == _pack_weapon_team:
		Engine.remove_meta("community_pack_weapon_team")


func _pick_friendly_transport(game: Node, command: Node, pixel: Vector2) -> Node3D:
	var cam: Camera3D = game.call(&"view_camera")
	if cam == null:
		return null
	var origin := cam.project_ray_origin(pixel)
	var ray := cam.project_ray_normal(pixel)
	var team := int(command.get("team"))
	var best: Node3D
	var nearest := INF
	for hull: Node3D in game.get("vehicles"):
		if not is_instance_valid(hull) or hull.get("dead") or int(hull.get("team")) != team or not hull.is_visible_in_tree():
			continue
		var kind := int(hull.get("kind"))
		var size: Vector3 = _hull_sizes[kind] if kind >= 0 and kind < _hull_sizes.size() else Vector3(3.0, 2.5, 6.0)
		var bounds := AABB(Vector3(-0.5 * size.x, 0, -0.5 * size.z), size)
		var local_ray := hull.global_transform.basis.inverse() * ray
		var hit: Variant = bounds.intersects_ray(hull.to_local(origin), local_ray)
		if hit is Vector3:
			var distance := origin.distance_squared_to(hull.to_global(hit))
			if distance < nearest:
				best = hull
				nearest = distance
	return best


func _physics_process(delta: float) -> void:
	if not _compat or bool(_net.call(&"puppet")):
		return
	var game := _battle()
	if _match != game:
		_match = game
		_stall.clear()
		_rope_wait.clear()
		_walk_wait.clear()
		_pending_reboard.clear()
		_clock = 0.0
		_next = 0.0
	if game == null:
		return
	_clock += delta
	if _clock < _next:
		return
	_next = _clock + CHECK_INTERVAL
	_tick_reboards()
	var seen_stall := {}
	var seen_rope := {}
	var seen_walk := {}
	for hull in game.get("vehicles"):
		if not is_instance_valid(hull) or hull.get("dead") or hull.get("net_puppet"):
			continue
		var bay: Node = hull.get("bay")
		if not is_instance_valid(bay):
			continue
		_tick_walk_in_rescue(hull, bay, seen_walk)
		var claims: Dictionary = bay.get("claimed")
		_update_ground_hold(hull, bay, claims)
		if claims.is_empty():
			continue
		_tick_claims(hull, bay, claims, seen_stall, seen_rope)
	for id in _stall.keys():
		if not seen_stall.has(id):
			_stall.erase(id)
	for id in _rope_wait.keys():
		if not seen_rope.has(id):
			_rope_wait.erase(id)
	for id in _walk_wait.keys():
		if not seen_walk.has(id):
			_walk_wait.erase(id)


func _update_ground_hold(hull: Node3D, bay: Node, claims: Dictionary) -> void:
	if hull.get("heli") != null:
		return
	var hold: bool = not bay.get("_exit_queue").is_empty() or not bay.get("_walk_out").is_empty()
	if not hold:
		for body in claims:
			if (_has_direct_claim(body, bay)
					and _within_hull_gap(hull, body.global_position, BOARD_HOLD_GAP)):
				hold = true
				break
	if hold:
		hull.set_meta("community_transport_holding", true)
	elif hull.has_meta("community_transport_holding"):
		hull.remove_meta("community_transport_holding")


func _tick_walk_in_rescue(hull: Node3D, bay: Node, seen_walk: Dictionary) -> void:
	var walk_in: Dictionary = bay.get("_walk_in")
	if walk_in == null or walk_in.is_empty():
		return
	var moving: Dictionary = bay.get("_moving")
	for s in walk_in.keys():
		if not is_instance_valid(s) or s.get("dead") or s.get("downed"):
			continue
		var id: int = s.get_instance_id()
		seen_walk[id] = true
		if not _walk_wait.has(id) or _walk_wait[id][0] != bay.get_instance_id():
			_walk_wait[id] = [bay.get_instance_id(), _clock]
		elif _clock - float(_walk_wait[id][1]) >= WALK_IN_STUCK_S:
			# 步兵已在走入舱门动画里卡死超时，直接完成入舱
			walk_in.erase(s)
			if moving != null:
				moving.erase(s)
			s.call(&"set_bay_hidden", true)
			s.set("carried_crouch", -1.0)
			s.set("crouch_target", 0.0)
			s.global_position = hull.global_position
			_walk_wait.erase(id)


func _tick_claims(hull: Node3D, bay: Node, claims: Dictionary, seen_stall: Dictionary, seen_rope: Dictionary) -> void:
	var yields: Dictionary = bay.get("_yields")
	var heli: Node = hull.get("heli")
	var now_bay: float = float(bay.call(&"_now"))
	var team: int = int(hull.get("team"))

	# 直升机索降接人时，只要还有人排队，就刷新 _ropes_out_at 避免 24s 超时把后面的人踢掉
	if heli != null and bool(bay.get("_rope_up")) and bool(bay.get("_climb_open")):
		bay.set("_ropes_out_at", now_bay)

	for s in claims.keys():
		if not _on_foot(s, team):
			bay.call("let_go", s)
			continue
		var c: Array = claims[s]
		if c.size() < 3 or s.call("blast_helpless"):
			continue
		if yields != null and yields.has(s) and bool(bay.call(&"_his_since", s)):
			continue
		if s.has_meta(&"boarding") and s.get_meta(&"boarding") != bay:
			bay.call("let_go", s)
			continue

		# 保持有效登车预约不会因为路程远或排队而超过 22s 被原版静默取消
		c[1] = now_bay

		var top: bool = bool(c[0])
		var id: int = s.get_instance_id()
		var pos: Vector3 = s.global_position
		seen_stall[id] = true
		if not _stall.has(id) or _stall[id][0] != bay.get_instance_id():
			_stall[id] = [bay.get_instance_id(), _clock, pos]
		else:
			var prev_pos: Vector3 = _stall[id][2]
			if pos.distance_squared_to(prev_pos) > 0.36:
				_stall[id] = [bay.get_instance_id(), _clock, pos]
		var stuck_s := _clock - float(_stall[id][1])

		# 靠近车体时解除与车体本身的碰撞，防止被车轮/装甲板/起落架卡住
		if (heli == null and pos.distance_squared_to(hull.global_position) <= 64.0
				and not s.get_collision_exceptions().has(hull)):
			s.add_collision_exception_with(hull)
			s.set_meta("community_board_collision", weakref(hull))

		if heli != null:
			_tick_heli_claim(hull, heli, bay, s, id, stuck_s, seen_rope)
		else:
			_tick_ground_claim(hull, bay, s, top, id, stuck_s)


func _tick_ground_claim(hull: Node3D, bay: Node, s: Node3D, top: bool, id: int, stuck_s: float) -> void:
	var reach: Vector3 = hull.global_position if top else bay.call(&"door_point_for", s)
	var speed := absf(float(hull.get("_speed")))
	var near_hull := _within_hull_gap(hull, s.global_position, GROUND_EMBARK_GAP)

	if speed <= GROUND_MAX_SPEED and near_hull and (stuck_s >= GROUND_EMBARK_STUCK_S or _within_hull_gap(hull, s.global_position, 3.2)):
		if _try_embark(bay, s, top):
			_stall.erase(id)
			return

	# 如果卡在半路或命令丢失，重新下发精准登车移动指令
	var brain: Node = s.get("brain")
	if is_instance_valid(brain):
		var has_ord: bool = bool(brain.call(&"has_order"))
		var ord_at: Vector3 = brain.get("order_at")
		if stuck_s >= RESEND_STUCK_S or not has_ord or ord_at.distance_to(reach) > 3.5:
			bay.call(&"_send_board", s, reach, true)


func _tick_heli_claim(hull: Node3D, heli: Node, bay: Node, s: Node3D, id: int, stuck_s: float, seen_rope: Dictionary) -> void:
	var can_board: bool = bool(heli.call(&"can_board"))
	var pos := s.global_position
	var hpos := hull.global_position
	var flat_d := Vector2(pos.x - hpos.x, pos.z - hpos.z).length()

	if can_board:
		# 直升机已着陆：无论士兵从哪一侧靠近（不必非要绕到单侧 door_side），只要靠近机身即可直接登机
		if flat_d <= HELI_GROUND_RADIUS and absf(pos.y - hpos.y) <= 3.8 and (stuck_s >= HELI_GROUND_STUCK_S or flat_d <= 5.2):
			if _try_embark(bay, s, false):
				_stall.erase(id)
				return
		var bp: Vector3 = bay.call(&"door_point_for", s)
		var brain: Node = s.get("brain")
		if is_instance_valid(brain):
			var has_ord: bool = bool(brain.call(&"has_order"))
			var ord_at: Vector3 = brain.get("order_at")
			if stuck_s >= RESEND_STUCK_S or not has_ord or ord_at.distance_to(bp) > 3.5:
				bay.call(&"_send_board", s, bp, true)
		return

	# 直升机在空中（悬停索降或正在飞来）
	# An inbound request during an outbound rope operation is ignored by collect().
	# Start pickup when the existing rope operation is done and explicit claims remain.
	if (_has_direct_claim(s, bay) and not heli.get("_pickup")
			and not heli.get("_rope_pending") and not bay.call("rope_active")):
		bay.set("_pickup_dirty", true)
	var rope_idx: int = int(bay.call(&"_rope_index", s))
	var foot: Vector3 = bay.call(&"_rope_foot", rope_idx)
	var foot_d := Vector2(pos.x - foot.x, pos.z - foot.z).length()
	var rope_ready: bool = (bool(bay.get("_rope_up")) and bool(bay.get("_climb_open"))
		and bay.get("_rope") != null and bool(bay.get("_rope").call(&"attached"))
		and float(bay.get("_rope_t")) <= 0.0)

	if rope_ready and (foot_d <= HELI_ROPE_RADIUS or flat_d <= HELI_ROPE_RADIUS + 2.0):
		seen_rope[id] = true
		if not _rope_wait.has(id) or _rope_wait[id][0] != bay.get_instance_id():
			_rope_wait[id] = [bay.get_instance_id(), _clock]
		var wait_s := _clock - float(_rope_wait[id][1])
		# 优先尝试挂上当前或任意一根有空位的绳索
		if stuck_s >= HELI_ROPE_STUCK_S or foot_d <= 4.0:
			var free_rope := _find_free_rope(bay, rope_idx)
			if free_rope >= 0:
				bay.call(&"_start_climber", s, free_rope)
				_stall.erase(id)
				_rope_wait.erase(id)
				return
		# 如果绳索因地形/障碍长时间无法挂上，直接兜底登机防止永久遗弃
		if wait_s >= HELI_ROPE_FALLBACK_S and flat_d <= 10.5:
			if _try_embark(bay, s, false):
				_stall.erase(id)
				_rope_wait.erase(id)
				return

	# 持续引导士兵跑向绳脚/接应点
	var brain: Node = s.get("brain")
	if is_instance_valid(brain) and foot_d > 2.0:
		var has_ord: bool = bool(brain.call(&"has_order"))
		var ord_at: Vector3 = brain.get("order_at")
		if stuck_s >= RESEND_STUCK_S or not has_ord or ord_at.distance_to(foot) > 3.0:
			bay.call(&"_send_board", s, foot, true)


func _find_free_rope(bay: Node, preferred: int) -> int:
	var climbers: Dictionary = bay.get("_climbers")
	var rope: Node = bay.get("_rope")
	if rope == null:
		return -1
	var count: int = int(rope.call(&"count"))
	if count <= 0:
		return -1
	var order: Array[int] = [clampi(preferred, 0, count - 1)]
	for i in count:
		if i != order[0]:
			order.append(i)
	for i in order:
		var start_pos: float = float(bay.call(&"_climb_start", i))
		var on_it := 0
		var blocked := false
		for c in climbers:
			var r: Array = climbers[c]
			if int(r[0]) != i:
				continue
			on_it += 1
			if float(r[1]) > start_pos - CLIMB_FOLLOW:
				blocked = true
				break
		if not blocked and on_it < CLIMB_PER_ROPE:
			return i
	return -1


func _try_embark(bay: Node, body: Node3D, top: bool) -> bool:
	return bool(bay.call("embark", body, top, false))


static func _on_foot(body: Node3D, team: int) -> bool:
	return (is_instance_valid(body) and int(body.get("team")) == team
		and not body.get("dead") and not body.get("downed")
		and not body.get("surrendered") and body.get("carrier") == null)


static func _same_seat(hull: Node, body: Node) -> bool:
	return int(hull.get("force")) < 0 or int(body.get("force")) < 0 or hull.get("force") == body.get("force")


func _within_hull_gap(hull: Node3D, position: Vector3, gap: float) -> bool:
	var local := hull.to_local(position)
	var kind := int(hull.get("kind"))
	var hull_size: Vector3 = _hull_sizes[kind] if kind >= 0 and kind < _hull_sizes.size() else Vector3(3.0, 2.5, 6.0)
	var offset_x := maxf(0.0, absf(local.x) - hull_size.x * 0.5)
	var offset_z := maxf(0.0, absf(local.z) - hull_size.z * 0.5)
	return absf(local.y) <= 2.4 and Vector2(offset_x, offset_z).length_squared() <= gap * gap


func _pickup_selected_casualties(command: Node, hull: Node3D) -> int:
	var squad: Node = command.call("selected_squad")
	if not is_instance_valid(squad) or squad.get("team") != command.get("team"):
		return 0
	var supply: Node = command.get("game").get("supply")
	if is_instance_valid(supply) and supply.call("split", squad.get("team")) and SupplyNet.squad_force(squad) != command.get("force"):
		return 0
	var bay: Node = hull.get("bay")
	var count := 0
	for brain: Node in squad.get("members"):
		if not is_instance_valid(brain):
			continue
		var body: Node3D = brain.get("body")
		if is_instance_valid(body) and body.get("downed") and _board_casualty(bay, body):
			count += 1
	return count


func _board_casualty(bay: Node, body: Node3D) -> bool:
	if not is_instance_valid(bay) or body.get("carrier") != null or body.get("dead") or body.get("surrendered"):
		return false
	var hull: Node3D = bay.get("vehicle")
	if not is_instance_valid(hull) or hull.get("dead") or hull.get("team") != body.get("team") or not _same_seat(hull, body):
		return false
	if absf(float(hull.get("_speed"))) > GROUND_MAX_SPEED or not _within_hull_gap(hull, body.global_position, 3.2):
		return false
	var heli: Node = hull.get("heli")
	if is_instance_valid(heli) and not heli.call("can_board"):
		return false
	body.set_meta("community_casualty_pickup", true)
	var ok: bool = bay.call("embark", body, false, false)
	body.remove_meta("community_casualty_pickup")
	return ok


func _save_boarding_order(body: Node3D) -> void:
	var brain: Node = body.get("brain")
	if not is_instance_valid(brain):
		return
	var squad: Node = brain.get("squad")
	if is_instance_valid(squad) and squad.get("player") and squad.get("cmd") == Squad.Cmd.MOVE:
		body.set_meta("community_board_order_at", squad.get("cmd_at"))


func _leave_transport(body: Node3D) -> void:
	if not body.has_meta("community_board_order_at"):
		return
	var old_at: Vector3 = body.get_meta("community_board_order_at")
	body.remove_meta("community_board_order_at")
	var brain: Node = body.get("brain")
	if not is_instance_valid(brain):
		return
	var squad: Node = brain.get("squad")
	if (not is_instance_valid(squad) or squad.get("cmd") != Squad.Cmd.MOVE
			or not old_at.is_equal_approx(squad.get("cmd_at")) or squad.call("attack_moving")):
		return
	squad.set("cmd", Squad.Cmd.HOLD)
	squad.set("cmd_at", body.global_position)
	squad.get("waypoints").clear()
