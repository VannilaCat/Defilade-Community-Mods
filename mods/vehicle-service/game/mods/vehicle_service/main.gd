extends CanvasLayer
## Defilade 载具维护与补员 MOD（按键独立分离版）
## 普通右键统一留给上车/登机，绝不互相顶掉；
## 按住 Alt + 右键点击己方受损或缺驾驶员的载具/着陆直升机，或点击界面「维修载具 (Alt+右键)」按钮后点选目标载具，
## 即可派出选中队伍里的所有工兵前往维修或补充驾驶员。

const CHECK_INTERVAL := 0.30
const BOARD_DELAY := 2.1
const BOARD_GAP := 3.5
const SERVICE_GAP := 4.2
const PICK_GROUND_PX := 76.0
const PICK_HELI_PX := 96.0
const PICK_RECT_PAD := 18.0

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
var _repair_btn: Button
var _repair_aim := false
var _hint_label: Label
var _hint_t := 0.0


func _ready() -> void:
	layer = 94
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_physics_process(false)
	set_process(false)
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
	_build_ui()
	set_physics_process(true)
	set_process(true)
	set_process_input(true)
	print("[载具维护] 已加载：按 Alt+右键 或点击界面按钮派工兵修车/补驾驶员（与普通右键上车彻底分离）。")


func _build_ui() -> void:
	_repair_btn = Button.new()
	_repair_btn.text = "维修/补员 (Alt+右键)"
	_repair_btn.tooltip_text = "点击后左键/右键受损或缺驾驶员的己方载具，或直接按住 Alt + 右键载具"
	_repair_btn.focus_mode = Control.FOCUS_NONE
	_repair_btn.add_theme_font_size_override("font_size", 14)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.16, 0.14, 0.90)
	sb.border_color = Color(0.38, 0.78, 0.56, 0.92)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	var sb_hov := sb.duplicate() as StyleBoxFlat
	sb_hov.bg_color = Color(0.16, 0.25, 0.21, 0.96)
	sb_hov.border_color = Color(0.56, 0.96, 0.72, 1.0)
	_repair_btn.add_theme_stylebox_override("normal", sb)
	_repair_btn.add_theme_stylebox_override("hover", sb_hov)
	_repair_btn.add_theme_stylebox_override("pressed", sb_hov)
	_repair_btn.add_theme_color_override("font_color", Color(0.84, 0.98, 0.90))
	_repair_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_repair_btn.offset_left = -236.0
	_repair_btn.offset_right = -24.0
	_repair_btn.offset_top = -188.0
	_repair_btn.offset_bottom = -152.0
	_repair_btn.pressed.connect(_toggle_repair_aim)
	_repair_btn.hide()
	add_child(_repair_btn)

	_hint_label = Label.new()
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.add_theme_font_size_override("font_size", 15)
	_hint_label.add_theme_color_override("font_color", Color("7ef0ae"))
	_hint_label.add_theme_constant_override("outline_size", 5)
	_hint_label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.05))
	_hint_label.hide()
	add_child(_hint_label)


func _toggle_repair_aim() -> void:
	_repair_aim = not _repair_aim
	_repair_btn.text = "点击目标载具 · Esc 取消" if _repair_aim else "维修/补员 (Alt+右键)"


func _cancel_repair_aim() -> void:
	_repair_aim = false
	if is_instance_valid(_repair_btn):
		_repair_btn.text = "维修/补员 (Alt+右键)"


func _show_hint(msg: String) -> void:
	if not is_instance_valid(_hint_label):
		return
	_hint_label.text = msg
	_hint_label.position = get_viewport().get_mouse_position() + Vector2(18.0, -32.0)
	_hint_label.show()
	_hint_t = 1.2


func _process(delta: float) -> void:
	if _hint_t > 0.0:
		_hint_t = maxf(0.0, _hint_t - delta)
		if _hint_t <= 0.0 and is_instance_valid(_hint_label):
			_hint_label.hide()
	var game := _battle()
	if game == null:
		_cancel_repair_aim()
		if is_instance_valid(_repair_btn):
			_repair_btn.hide()
		return
	var command: Node = game.get("command")
	var has_eng := false
	if is_instance_valid(command) and not bool(command.get("build_mode")) and not bool(command.get("spectating")):
		var team := int(command.get("team"))
		for brain in (command.get("selected_men") as Array):
			if is_instance_valid(brain) and _on_foot(brain.get("body"), team) and _engineer(brain.get("body")):
				has_eng = true
				break
	if not has_eng:
		_cancel_repair_aim()
	if is_instance_valid(_repair_btn):
		_repair_btn.visible = has_eng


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
		if not _serviceable_vehicle(hull):
			continue
		if hull.get("heli") == null:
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


func _serviceable_vehicle(hull: Node3D) -> bool:
	if not is_instance_valid(hull) or hull.get("dead") or hull.get("net_puppet"):
		return false
	var heli: Variant = hull.get("heli")
	if heli != null:
		return is_instance_valid(heli) and bool(heli.call(&"can_board"))
	return absf(float(hull.get("_speed"))) <= 0.6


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
			if bay.call(&"embark", body, bool(claims[body][0]), false):
				bay.call(&"let_go", body)
				body.remove_meta(&"boarding")
				_board_wait.erase(id)


func _service_nearby(game: Node, targets: Array[Node3D]) -> void:
	var served := {}
	for body: Node3D in game.get("soldiers"):
		if not _engineer(body) or not _on_foot(body, int(body.get("team"))):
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
	if _repair_aim and event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		_cancel_repair_aim()
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	var mb := event as InputEventMouseButton
	var is_alt_right := (mb.button_index == MOUSE_BUTTON_RIGHT and mb.alt_pressed
		and not mb.shift_pressed and not mb.ctrl_pressed and not Input.is_key_pressed(KEY_R))
	var is_aim_click := _repair_aim and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT)
	if not is_alt_right and not is_aim_click:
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
	var my_team: int = int(command.get("team"))
	var hull := _pick_friendly_vehicle(game, command, my_team)
	if not is_instance_valid(hull):
		if _repair_aim:
			_show_hint("未选中己方载具")
			_cancel_repair_aim()
			get_viewport().set_input_as_handled()
		return
	var engineers: Array = []
	for brain in (command.get("selected_men") as Array):
		if (is_instance_valid(brain) and _on_foot(brain.get("body"), my_team)
				and _engineer(brain.get("body")) and _same_seat(hull, brain.get("body"))):
			engineers.append(brain)
	if engineers.is_empty():
		if _repair_aim:
			_cancel_repair_aim()
		return
	if not (_damaged(hull) or _wants_driver(hull)):
		_show_hint("该载具状态完好，无需维修")
		_cancel_repair_aim()
		get_viewport().set_input_as_handled()
		return
	var body: Node3D = engineers[0].get("body")
	var at: Vector3 = hull.call(&"repair_point", body.global_position) if hull.has_method(&"repair_point") else hull.global_position
	if not _damaged(hull) and is_instance_valid(hull.get("crew")):
		at = hull.get("crew").call(&"hatch_ground", _driver)
	# 仅派选中队伍里的工兵前往维修点（避免非工兵跟着白跑）
	var saved_sel: Array = (command.get("selected_men") as Array).duplicate()
	command.set("selected_men", engineers)
	command.call(&"_order_men_to", at)
	command.set("selected_men", saved_sel)
	command.call(&"_say", 0)
	_show_hint("已派 %d 名工兵前往维修/补员" % engineers.size())
	_cancel_repair_aim()
	get_viewport().set_input_as_handled()


func _pick_friendly_vehicle(game: Node, command: Node, my_team: int) -> Node3D:
	var direct: Variant = command.call(&"_vehicle_under_mouse")
	if is_instance_valid(direct) and not direct.get("dead") and int(direct.get("team")) == my_team:
		return direct as Node3D
	var cam: Camera3D = game.call(&"view_camera")
	if cam == null:
		return null
	var mp: Vector2 = command.call(&"pointer")
	var best: Node3D = null
	var best_score := INF
	for v in (command.call(&"my_vehicles") as Array):
		if not is_instance_valid(v) or v.get("dead") or int(v.get("team")) != my_team:
			continue
		var is_heli := v.get("heli") != null
		var center_p: Vector3 = (v as Node3D).global_position + Vector3.UP * (1.8 if is_heli else 1.2)
		if cam.is_position_behind(center_p):
			continue
		var screen_c := cam.unproject_position(center_p)
		var d := screen_c.distance_to(mp)
		var max_d := PICK_HELI_PX if is_heli else PICK_GROUND_PX
		if d <= max_d and d < best_score:
			best_score = d
			best = v as Node3D
	return best


func _damaged(hull: Node3D) -> bool:
	if bool(hull.call(&"gear_damaged")) or bool(_repair_jobs.call(&"needs", hull)):
		return true
	if hull.has_method(&"max_hp"):
		var mhp := float(hull.call(&"max_hp"))
		if mhp > 0.0 and float(hull.get("hp")) < mhp - 0.5:
			return true
	return false


func _wants_driver(hull: Node3D) -> bool:
	var crew: Node = hull.get("crew")
	return is_instance_valid(crew) and bool(crew.call(&"wants", _driver))


static func _on_foot(body: Node3D, team: int) -> bool:
	return (is_instance_valid(body) and body.get("team") == team and not body.get("dead") and not body.get("downed")
		and not body.get("surrendered") and body.get("carrier") == null)


static func _same_seat(hull: Node, body: Node) -> bool:
	return int(hull.get("force")) < 0 or int(body.get("force")) < 0 or hull.get("force") == body.get("force")


static func _engineer(body: Node) -> bool:
	if not is_instance_valid(body):
		return false
	var cls: Object = body.get("cls")
	return cls != null and bool(cls.get("repairs")) and is_instance_valid(body.get("brain"))


func _within_hull_gap(hull: Node3D, position: Vector3, gap: float) -> bool:
	var local := hull.to_local(position)
	var kind := int(hull.get("kind"))
	var hull_size: Vector3 = _hull_sizes[kind] if kind >= 0 and kind < _hull_sizes.size() else Vector3(3.0, 2.5, 6.0)
	var offset_x := maxf(0.0, absf(local.x) - hull_size.x * 0.5)
	var offset_z := maxf(0.0, absf(local.z) - hull_size.z * 0.5)
	return absf(local.y) <= 1.8 and Vector2(offset_x, offset_z).length_squared() <= gap * gap


func _clear_to_hull(hull: Node3D, position: Vector3) -> bool:
	var from := position + Vector3.UP
	var to := hull.global_position + Vector3.UP
	var query := PhysicsRayQueryParameters3D.create(from, to, _world_mask, [(hull as CollisionObject3D).get_rid()])
	return hull.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
