extends CanvasLayer
## Defilade 可靠右键攻击 MOD
## 彻底修复士兵和载具右键敌军攻击时因判定偏小、透视投影半径失准、建筑视角或拖拽误触而变成“向该地移动”的问题。
## 支持单人与多人联机（统一走原版 _attack_click 与网络命令通道）。

const SOLDIER_PICK_PX := 46.0
const SOLDIER_DIRECT_PX := 28.0
const VEHICLE_MIN_PX := 52.0
const HELI_MIN_PX := 68.0
const VEHICLE_RECT_PAD := 16.0
const RAY_LEN := 900.0

var _hull_sizes: Array
var _soldier_script: Script
var _vehicle_script: Script
var _compat := false
var _overlay: Control
var _hover_pos := Vector2.ZERO
var _hover_show := false
var _hover_can := false
var _hover_tick := 0.0


func _ready() -> void:
	layer = 92
	set_process(false)
	set_process_input(false)
	var build := load("res://scripts/core/build_stamp.gd") as Script
	if build == null:
		return
	_vehicle_script = load("res://scripts/vehicles/vehicle.gd") as Script
	_soldier_script = load("res://scripts/units/soldier.gd") as Script
	if _vehicle_script == null or _soldier_script == null:
		return
	var hulls = _vehicle_script.get("HULL")
	if hulls == null:
		var v_consts := _vehicle_script.get_script_constant_map()
		hulls = v_consts.get(&"HULL", v_consts.get("HULL"))
	if hulls is Array and not hulls.is_empty():
		_hull_sizes = hulls
	else:
		_hull_sizes = []
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_reticle)
	add_child(_overlay)
	_compat = true
	Engine.set_meta(&"community_base_entry", _prefers_base_entry)
	set_process(true)
	set_process_input(true)
	print("[Reliable Attack] Loaded: fixed infantry and vehicle right-click attack misfiring as move.")


func _battle() -> Node:
	var game := get_tree().current_scene
	if game == null or not game.has_method(&"net_build_match") or game.get("command") == null:
		return null
	var cfg: Object = game.get("cfg")
	return game if cfg != null and not cfg.get("backdrop") and not game.get("match_over") else null


func _can_handle_mouse(game: Node, command: Node) -> bool:
	if game == null or game.get("_noinput") or get_tree().paused:
		return false
	var pause_menu: Node = game.get("pause_menu")
	if is_instance_valid(pause_menu) and pause_menu.get("is_open"):
		return false
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered != null and hovered.mouse_filter == Control.MOUSE_FILTER_STOP:
		return false
	if command.get("build_mode") or command.get("spectating") or command.call(&"placing_order"):
		return false
	var men: Array = command.get("selected_men")
	var vehs: Array = command.get("selected_vehicles")
	return not men.is_empty() or not vehs.is_empty()


func _process(delta: float) -> void:
	if not _compat:
		return
	var game := _battle()
	if game == null:
		_set_hover(false, Vector2.ZERO, false)
		return
	var command: Node = game.get("command")
	if not _can_handle_mouse(game, command):
		_set_hover(false, Vector2.ZERO, false)
		return
	_hover_tick -= delta
	if _hover_tick > 0.0:
		return
	_hover_tick = 0.06
	# 若原版自己已经显示了攻击准星，不重复绘制
	if command.call(&"_hover_attack_target") != null:
		_set_hover(false, Vector2.ZERO, false)
		return
	var pick := _find_enemy_target(game, command)
	var target: Object = pick.get("target")
	if target == null:
		_set_hover(false, Vector2.ZERO, false)
		return
	var cam: Camera3D = game.call(&"view_camera")
	if cam == null:
		_set_hover(false, Vector2.ZERO, false)
		return
	var world_p := _target_world_point(target)
	if world_p == Vector3.INF or cam.is_position_behind(world_p):
		_set_hover(false, Vector2.ZERO, false)
		return
	var can_atk: bool = bool(command.call(&"_selection_can_attack", target))
	if not can_atk and not bool(pick.get("direct", false)):
		_set_hover(false, Vector2.ZERO, false)
		return
	_set_hover(true, cam.unproject_position(world_p), can_atk)


func _set_hover(show: bool, pos: Vector2, can_atk: bool) -> void:
	if _hover_show == show and (not show or (_hover_pos.distance_squared_to(pos) < 1.0 and _hover_can == can_atk)):
		return
	_hover_show = show
	_hover_pos = pos
	_hover_can = can_atk
	_overlay.queue_redraw()


func _draw_reticle() -> void:
	if not _hover_show:
		return
	var col := Color(1.0, 0.28, 0.22, 0.92) if _hover_can else Color(0.95, 0.65, 0.25, 0.78)
	var r := 14.0
	_overlay.draw_arc(_hover_pos, r, 0.0, TAU, 24, col, 2.0, true)
	for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_overlay.draw_line(_hover_pos + dir * (r - 4.0), _hover_pos + dir * (r + 5.0), col, 2.0, true)


func _input(event: InputEvent) -> void:
	if (not _compat or not event is InputEventMouseButton or not event.pressed
			or event.button_index != MOUSE_BUTTON_RIGHT
			or event.shift_pressed or event.alt_pressed
			or Input.is_key_pressed(KEY_R)):
		return
	var game := _battle()
	if game == null:
		return
	var command: Node = game.get("command")
	if not _can_handle_mouse(game, command):
		return
	command.call(&"_prune_selection")
	var men: Array = command.get("selected_men")
	var vehs: Array = command.get("selected_vehicles")
	if men.is_empty() and vehs.is_empty():
		return

	var pick := _find_enemy_target(game, command)
	var target: Object = pick.get("target")
	if target == null:
		return

	# 如果鼠标更贴近己方可交互单位（如己方载具登车或己方士兵），不抢占点击
	if not event.ctrl_pressed and _closer_friendly_under_mouse(game, command, float(pick.get("dist", INF))):
		return

	var can_atk: bool = bool(command.call(&"_selection_can_attack", target))
	if can_atk:
		if bool(command.call(&"_attack_click", target)):
			var reticle: Object = command.get("_reticle")
			if reticle != null and reticle.has_method(&"fire"):
				reticle.call(&"fire", target)
			get_viewport().set_input_as_handled()
			return
	# 直接点在敌军实体上但当前选区无法攻击时，吞掉右键，防止单位误执行“向敌军脚下移动”送死
	if bool(pick.get("direct", false)):
		get_viewport().set_input_as_handled()


func _closer_friendly_under_mouse(game: Node, command: Node, enemy_dist: float) -> bool:
	var cam: Camera3D = game.call(&"view_camera")
	if cam == null:
		return false
	var mp: Vector2 = command.call(&"pointer")
	var my_veh: Node3D = command.call(&"_vehicle_under_mouse")
	if is_instance_valid(my_veh) and not my_veh.get("dead"):
		var vp := my_veh.global_position + Vector3.UP * 1.2
		if not cam.is_position_behind(vp) and cam.unproject_position(vp).distance_to(mp) + 8.0 < enemy_dist:
			return true
	return false


func _find_enemy_target(game: Node, command: Node) -> Dictionary:
	# The native right-click path handles garrisoning and capturing a base.
	# Defer before doing broad screen-space picks near the capture target.
	if _prefers_base_entry(command):
		return {}
	var cam: Camera3D = game.call(&"view_camera")
	if cam == null:
		return {}
	var mp: Vector2 = command.call(&"pointer")
	var my_team: int = int(command.get("team"))

	# 1. 3D 物理射线直接命中敌方载具或步兵碰撞体
	var ray_hit := _raycast_enemy(cam, mp, my_team)
	if ray_hit != null:
		return {"target": ray_hit, "dist": 0.0, "direct": true}

	# 2. 2D 屏幕投影包围盒匹配敌方载具（地面 + 直升机），修复原版透视相机 cam.size 失准
	var best_veh: Node3D = null
	var best_veh_d := INF
	var veh_direct := false
	for v in game.get("vehicles"):
		if not is_instance_valid(v) or int(v.get("team")) == my_team or v.get("dead") or not v.visible:
			continue
		var is_heli: bool = v.get("heli") != null
		var rect := _projected_hull_rect(cam, v, is_heli)
		var center_p: Vector3 = v.global_position + Vector3.UP * (1.6 if is_heli else 1.2)
		if cam.is_position_behind(center_p):
			continue
		var d := cam.unproject_position(center_p).distance_to(mp)
		var in_tight := rect.size != Vector2.ZERO and rect.grow(6.0).has_point(mp)
		var in_pad := rect.size != Vector2.ZERO and rect.grow(VEHICLE_RECT_PAD).has_point(mp)
		var min_px := HELI_MIN_PX if is_heli else VEHICLE_MIN_PX
		if in_pad or d <= min_px:
			var score := d * (0.5 if in_tight else (0.75 if in_pad else 1.0))
			if score < best_veh_d:
				best_veh_d = score
				best_veh = v
				veh_direct = in_tight or d <= 36.0

	# 3. 2D 屏幕线段匹配敌方步兵（覆盖脚底到头顶+血条/兵种标位置）
	var best_man: Node3D = null
	var best_man_d := SOLDIER_PICK_PX
	var soldiers = game.get("soldiers")
	if soldiers != null:
		var ortho := cam.projection == Camera3D.PROJECTION_ORTHOGONAL
		var ref: Vector3 = cam.global_position - cam.global_transform.basis.z * 10.0
		var metre := cam.unproject_position(ref + Vector3.UP) - cam.unproject_position(ref)
		for s in soldiers:
			if (not is_instance_valid(s) or int(s.get("team")) == my_team
					or s.get("dead") or s.get("downed") or s.get("surrendered") or not s.visible):
				continue
			var p: Vector3 = s.global_position + Vector3.UP * 0.9
			if cam.is_position_behind(p):
				continue
			var c := cam.unproject_position(p)
			var d := c.distance_to(mp)
			if d < best_man_d + metre.length() * 1.4:
				var up := metre if ortho else cam.unproject_position(p + Vector3.UP) - c
				var prone: bool = bool(s.call(&"is_prone"))
				var head := c + up * (0.35 if prone else 1.35)
				var feet := c - up * (0.9 if prone else 0.85)
				d = mp.distance_to(Geometry2D.get_closest_point_to_segment(mp, feet, head))
			if d < best_man_d:
				best_man_d = d
				best_man = s

	if best_man != null and (best_veh == null or best_man_d <= best_veh_d):
		return {"target": best_man, "dist": best_man_d, "direct": best_man_d <= SOLDIER_DIRECT_PX}
	if best_veh != null:
		return {"target": best_veh, "dist": best_veh_d, "direct": veh_direct}

	# 4. 原版目标（墙体、地堡、设施、敌方占领建筑）+ 视角切入室内时的敌兵兜底
	var vanilla_t: Object = command.call(&"_attack_target_under_mouse")
	if vanilla_t != null:
		return {"target": vanilla_t, "dist": 24.0, "direct": false}

	var inside_enemy := _enemy_in_clicked_building(game, command, my_team)
	if inside_enemy != null:
		return {"target": inside_enemy, "dist": 26.0, "direct": false}

	return {}


func _exit_tree() -> void:
	if Engine.get_meta(&"community_base_entry", Callable()) == _prefers_base_entry:
		Engine.remove_meta(&"community_base_entry")


func _prefers_base_entry(command: Node) -> bool:
	if (command.get("selected_men") as Array).is_empty() or bool(command.call("_force_fire")):
		return false
	if command.call("_capture_target") != null:
		return true
	if not (command.get("selected_vehicles") as Array).is_empty():
		return false
	var game: Node = command.get("game")
	var supply: Node = game.get("supply")
	if not is_instance_valid(supply):
		return false
	var at: Vector3 = command.call("_ground_under_mouse")
	if not at.is_finite():
		return false
	for base: Node3D in supply.get("fobs"):
		if not is_instance_valid(base) or not base.get("built") or base.get("team") == command.get("team") or float(base.get("hp")) <= 0.0:
			continue
		var half: float = base.get_script().call("foot_half", bool(base.get("og")))
		var delta := at - base.global_position
		if maxf(absf(delta.x), absf(delta.z)) <= half + 1.5:
			return true
	return false


func _raycast_enemy(cam: Camera3D, mp: Vector2, my_team: int) -> Node3D:
	var from := cam.project_ray_origin(mp)
	var to := from + cam.project_ray_normal(mp) * RAY_LEN
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	var cur: Node = hit.get("collider") as Node
	var depth := 0
	while cur != null and depth < 6:
		var scr: Script = cur.get_script()
		if scr == _vehicle_script:
			if not cur.get("dead") and cur.visible and int(cur.get("team")) != my_team:
				return cur as Node3D
			return null
		if scr == _soldier_script:
			if (not cur.get("dead") and not cur.get("downed") and not cur.get("surrendered")
					and cur.visible and int(cur.get("team")) != my_team):
				return cur as Node3D
			return null
		cur = cur.get_parent()
		depth += 1
	return null


func _enemy_in_clicked_building(game: Node, command: Node, my_team: int) -> Node3D:
	var arena: Object = game.get("arena")
	var soldiers = game.get("soldiers")
	if arena == null or soldiers == null:
		return null
	var at: Vector3 = command.call(&"_ground_under_mouse")
	if at == Vector3.INF:
		return null
	var b: Object = arena.call(&"building_at", at)
	if b == null or bool(b.get("fallen")):
		return null
	var best: Node3D = null
	var best_d := 64.0
	for s in soldiers:
		if (not is_instance_valid(s) or int(s.get("team")) == my_team
				or s.get("dead") or s.get("downed") or s.get("surrendered") or not s.visible):
			continue
		if bool(b.call(&"contains", s.global_position)):
			var d: float = s.global_position.distance_squared_to(at)
			if d < best_d:
				best_d = d
				best = s
	return best


func _projected_hull_rect(cam: Camera3D, v: Node3D, is_heli: bool) -> Rect2:
	var kind := int(v.get("kind"))
	var box: Vector3 = _hull_sizes[kind] if kind >= 0 and kind < _hull_sizes.size() else Vector3(3.0, 2.5, 6.0)
	var hx := box.x * (0.75 if is_heli else 0.6)
	var hy := box.y * (0.95 if is_heli else 0.9)
	var hz := box.z * (0.75 if is_heli else 0.6)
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


static func _target_world_point(t: Object) -> Vector3:
	if t is Node3D:
		return (t as Node3D).global_position + Vector3.UP * 1.1
	if t.has_method(&"centre"):
		return t.call(&"centre")
	var c = t.get("centre")
	if c is Vector3:
		return c
	return Vector3.INF
