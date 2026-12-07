extends Node
## Defilade 步兵可靠登车/登机 MOD
## 彻底修复步兵无法上车或上直升机（含地面载具、停机坪着陆直升机、悬停索降接人直升机）。
## 支持单人与多人联机（客户端走原版 _load RPC，主机/单人负责登车兜底与卡位解除）。

const CHECK_INTERVAL := 0.20
const GROUND_EMBARK_GAP := 5.8
const GROUND_EMBARK_STUCK_S := 0.9
const GROUND_MAX_SPEED := 1.4
const HELI_GROUND_RADIUS := 8.5
const HELI_GROUND_STUCK_S := 0.7
const HELI_ROPE_RADIUS := 7.5
const HELI_ROPE_STUCK_S := 0.9
const HELI_ROPE_FALLBACK_S := 5.5
const RESEND_STUCK_S := 1.0
const WALK_IN_STUCK_S := 4.5
const PICK_GROUND_PX := 72.0
const PICK_HELI_PX := 96.0
const PICK_RECT_PAD := 18.0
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
var _compat := false


func _ready() -> void:
	set_physics_process(false)
	set_process_input(false)
	var build := load("res://scripts/core/build_stamp.gd") as Script
	if build == null:
		return
	_net = load("res://scripts/core/net.gd") as Script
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
	set_physics_process(true)
	set_process_input(true)
	print("[可靠登车] 已加载：修复步兵登车与登直升机。")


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
	if men.is_empty():
		return
	var hull := _pick_friendly_transport(game, command)
	if not is_instance_valid(hull):
		return
	# 若全部选中的是工兵且点击的是受损/缺驾驶员的地面载具，让给载具维护 MOD 处理维修
	if hull.get("heli") == null and _all_engineers_for_service(men, hull):
		return
	var bay: Node = hull.get("bay")
	if not is_instance_valid(bay) or int(bay.call(&"free_seats")) <= 0:
		return
	# 直接调用原版 _load（单人直接生效，联机客户端自动走 _net_send("_load", [hull])）
	if bool(command.call(&"_load", hull)):
		command.call(&"_say", 0)
		get_viewport().set_input_as_handled()


func _all_engineers_for_service(men: Array, hull: Node3D) -> bool:
	var damaged: bool = bool(hull.call(&"gear_damaged")) or bool(_repair_jobs.call(&"needs", hull))
	var crew: Node = hull.get("crew")
	var wants_driver: bool = is_instance_valid(crew) and bool(crew.call(&"wants", 0))
	if not damaged and not wants_driver:
		return false
	for brain in men:
		if not is_instance_valid(brain):
			return false
		var body: Node3D = brain.get("body")
		if not _on_foot(body, int(hull.get("team"))) or not _same_seat(hull, body):
			return false
		var cls: Object = body.get("cls")
		if cls == null or not bool(cls.get("repairs")):
			return false
	return true


func _pick_friendly_transport(game: Node, command: Node) -> Node3D:
	var cam: Camera3D = game.call(&"view_camera")
	if cam == null:
		return null
	var mp: Vector2 = command.call(&"pointer")
	var my_team: int = int(command.get("team"))
	var my_vehicles: Array = command.call(&"my_vehicles")
	var best: Node3D = null
	var best_score := INF
	for v in my_vehicles:
		if not is_instance_valid(v) or v.get("dead") or int(v.get("team")) != my_team:
			continue
		var bay: Node = v.get("bay")
		if not is_instance_valid(bay) or int(bay.call(&"free_seats")) <= 0:
			continue
		var is_heli: bool = v.get("heli") != null
		var rect := _projected_hull_rect(cam, v, is_heli)
		if rect.size == Vector2.ZERO:
			continue
		var expanded := rect.grow(PICK_RECT_PAD)
		var center_p: Vector3 = v.global_position + Vector3.UP * (1.8 if is_heli else 1.2)
		if cam.is_position_behind(center_p):
			continue
		var screen_c := cam.unproject_position(center_p)
		var d := screen_c.distance_to(mp)
		var max_d := PICK_HELI_PX if is_heli else PICK_GROUND_PX
		if expanded.has_point(mp) or d <= max_d:
			var score := d * (0.6 if expanded.has_point(mp) else 1.0)
			if score < best_score:
				best_score = score
				best = v
	return best


func _projected_hull_rect(cam: Camera3D, v: Node3D, is_heli: bool) -> Rect2:
	var kind := int(v.get("kind"))
	var box: Vector3 = _hull_sizes[kind] if kind >= 0 and kind < _hull_sizes.size() else Vector3(3.0, 2.5, 6.0)
	var hx := box.x * (0.75 if is_heli else 0.55)
	var hy := box.y * (0.95 if is_heli else 0.85)
	var hz := box.z * (0.75 if is_heli else 0.55)
	var xf := v.global_transform
	var has_any := false
	var r := Rect2()
	for sx in [-1.0, 1.0]:
		for sy in [0.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var world_p := xf * Vector3(sx * hx, sy * hy, sz * hz)
				if cam.is_position_behind(world_p):
					continue
				var sp := cam.unproject_position(world_p)
				if not has_any:
					r = Rect2(sp, Vector2.ZERO)
					has_any = true
				else:
					r = r.expand(sp)
	return r if has_any else Rect2()


func _physics_process(delta: float) -> void:
	if not _compat or bool(_net.call(&"puppet")):
		return
	var game := _battle()
	if _match != game:
		_match = game
		_stall.clear()
		_rope_wait.clear()
		_walk_wait.clear()
		_clock = 0.0
		_next = 0.0
	if game == null:
		return
	_clock += delta
	if _clock < _next:
		return
	_next = _clock + CHECK_INTERVAL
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
			continue
		var c: Array = claims[s]
		if yields != null and yields.has(s) and bool(bay.call(&"_his_since", s)):
			continue
		if s.has_meta(&"boarding") and s.get_meta(&"boarding") != bay:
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
		if pos.distance_squared_to(hull.global_position) <= 64.0:
			s.add_collision_exception_with(hull)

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


func _try_embark(bay: Node, s: Node3D, top: bool) -> bool:
	var hull: Node = bay.get("vehicle")
	# 优先按预约位置（舱内或车顶），若该区域刚好满员则尝试另一区域
	if bool(bay.call(&"embark", s, top, false)):
		bay.call(&"let_go", s)
		s.remove_meta(&"boarding")
		if is_instance_valid(hull) and hull is PhysicsBody3D:
			s.remove_collision_exception_with(hull)
		return true
	if bool(bay.call(&"embark", s, not top, false)):
		bay.call(&"let_go", s)
		s.remove_meta(&"boarding")
		if is_instance_valid(hull) and hull is PhysicsBody3D:
			s.remove_collision_exception_with(hull)
		return true
	return false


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
