extends Node3D

var _priority_script: Script
var _details: PanelContainer
var _ranges: Label
var _priority: OptionButton
var _engage_timer := 0.0

const SEGMENTS := 96
const MAX_RINGS := 8
const UPDATE_INTERVAL := 0.1
const WeaponBalance := preload("weapon_balance.gd")
const SmoothGraphics := preload("smooth_graphics.gd")
const UxTools := preload("ux_tools.gd")
const GUN_COLOUR := Color(0.32, 0.84, 1.0, 0.9)
const MISSILE_COLOUR := Color(1.0, 0.67, 0.36, 0.9)
const GRENADE_COLOUR := Color(0.83, 0.64, 1.0, 0.9)
const MG_COLOUR := Color(0.91, 0.81, 0.51, 0.9)

var _rings := {}
var _vehicle_types := {}
var _vehicle_script: Script
var _coax_range := 0.0
var _technical_aa := 0.0
var _bmp_ranges := {}
var _apc_pkt_range := 0.0
var _infantry_keys := {}
var _spacing := {}
var _changed := {}
var _net: Script
var _trench_rest: Script
var _rifle_reach := 0.0
var _round_past := 0.0
var _cmd_rows: Script
var _rocket_reach := 0.0
var _rts_mode := -1
var _material: StandardMaterial3D
var _world_id := 0
var _left := 0.0
var _show_rings := true
var _compatible := false
var _balance_overlay := ""


func _init() -> void:
	var stamp := load("res://scripts/core/build_stamp.gd") as Script
	if stamp == null:
		return
	var version := stamp.get_script_constant_map()
	if version.get("VERSION") != "0.1.212" or version.get("STAMP") != "04 Dec 06:23":
		return
	_compatible = true
	var folder := (get_script() as Script).resource_path.get_base_dir()
	_balance_overlay = WeaponBalance.mount(folder)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_unhandled_input(false)
	if not _compatible:
		return
	add_child(SmoothGraphics.new())
	add_child(UxTools.new())
	_net = load("res://scripts/core/net.gd") as Script
	var match_config := load("res://scripts/core/match_config.gd") as Script
	var vehicle := load("res://scripts/vehicles/vehicle.gd") as Script
	var infantry := load("res://scripts/units/soldier_class.gd") as Script
	if _net == null or match_config == null or vehicle == null or infantry == null:
		return
	_rts_mode = int(match_config.get_script_constant_map().get("Mode", {}).get("RTS", -1))
	_vehicle_script = vehicle
	var vehicle_data := vehicle.get_script_constant_map()
	_vehicle_types = vehicle_data.get("Kind", {})
	Engine.set_meta("community_tank_setup", _setup_tank)
	_coax_range = float(vehicle_data.get("COAX_RANGE", 0.0))
	_technical_aa = float(vehicle_data.get("TECH_AA_RANGE", 0.0))
	var bmp := load("res://scripts/vehicles/bmp3_guns.gd") as Script
	var apc := load("res://scripts/vehicles/apc_guns.gd") as Script
	if bmp != null:
		_bmp_ranges = bmp.get_script_constant_map()
	if apc != null:
		_apc_pkt_range = float(apc.get_script_constant_map().get("PKT_REACH", 0.0))
	_infantry_keys = infantry.get_script_constant_map().get("Kind", {})
	_cmd_rows = load("res://scripts/ui/command_rows.gd") as Script
	var soldier := load("res://scripts/units/soldier.gd") as Script
	var brain := load("res://scripts/ai/soldier_brain.gd") as Script
	_trench_rest = load("res://scripts/ai/trench_rest.gd") as Script
	if soldier != null:
		_rifle_reach = float(soldier.get_script_constant_map().get("MUZZLE_RANGE", 0.0))
	if brain != null:
		_rocket_reach = float(brain.get_script_constant_map().get("ROCKET_MAX_RANGE", 0.0))
	if _trench_rest != null:
		_round_past = float(_trench_rest.get_script_constant_map().get("ROUND_PAST", 0.0))
	var folder := (get_script() as Script).resource_path.get_base_dir()
	var config := ConfigFile.new()
	if config.load(folder.path_join("mod.cfg")) == OK:
		_show_rings = bool(config.get_value("mod", "show_rings", true))
	_load_spacing(folder.path_join("balance.cfg"))
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.no_depth_test = true
	_material.vertex_color_use_as_albedo = true
	_priority_script = load(folder.path_join("fire_priority.gd")) as Script
	Engine.set_meta("community_gun_priority",Callable(_priority_script,"assign"))
	Engine.set_meta("community_flak_ground",Callable(_priority_script,"prefer_ground"))
	Engine.set_meta("community_sheaf_min",_group_sheaf_min)
	set_process(true)
	set_process_unhandled_input(true)
	print("[直射射程] 选中己方单位可查看范围，F6 切换。")


func _setup_tank(hull: Node) -> void:
	var kind := int(hull.get("kind"))
	var model := str(hull.get_meta("china_type", ""))
	if model in ["99ag", "ztz20"]:
		hull.set_meta("community_reload", 7.3 if model == "99ag" else 5.9)
		hull.set_meta("community_cross_country", true)
	elif kind == _vehicle_types.LEOPARD:
		hull.set_meta("community_reload", 6.7)
		hull.set_meta("community_cross_country", true)
	elif model.is_empty() and kind in [_vehicle_types.T90, _vehicle_types.T72]:
		hull.set_meta("community_reload", 7.6)
		hull.set_meta("community_russian_tank", true)
		var reverse: Array = _vehicle_script.get("REVERSE_SPEED")
		hull.set_meta("community_reverse_scale", 1.0 / float(reverse[kind]))


func _group_sheaf_min(command: Node) -> float:
	var minimum := 0.0
	for battery: Node in command.call("_card_batteries"):
		if command.get("_aim_air") and battery.get("fuze_air")==null and not battery.has_method("fire_air_mission"):
			continue
		minimum=maxf(minimum,float(battery.call("min_sheaf")))
	return minimum

func _load_spacing(path: String) -> void:
	var config := ConfigFile.new()
	if config.load(path) != OK or not config.has_section("infantry_distance"):
		return
	for key in config.get_section_keys("infantry_distance"):
		var amount: Variant = config.get_value("infantry_distance", key)
		if _infantry_keys.has(key) and (amount is float or amount is int) and is_finite(float(amount)) and float(amount) > 0.0:
			_spacing[int(_infantry_keys[key])] = float(amount)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6 and _game() != null:
		_show_rings = not _show_rings
		if not _show_rings:
			_clear_rings()
		get_viewport().set_input_as_handled()


func _game() -> Node:
	var game := get_tree().current_scene
	if game == null or not game.has_method(&"human_team") or game.get("supply") == null:
		return null
	var config: Object = game.get("cfg")
	if config == null or config.get("mode") != _rts_mode or config.get("backdrop") or config.get("tutorial") or game.get("match_over"):
		return null
	return game


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = UPDATE_INTERVAL
	var game := _game()
	var world := 0
	if game != null:
		world = (game.get("supply") as Node).get_instance_id()
	if world != _world_id:
		_clear_rings()
		_restore_spacing()
		_world_id = world
	if game == null:
		return
	if _net.get("role") == 0:
		if not _spacing.is_empty():
			_apply_spacing(game)
	else:
		_restore_spacing()
	var command := game.get("command") as Node
	if is_instance_valid(command):
		_update_details(game,command)
	if not _show_rings or not is_instance_valid(command):
		_clear_rings()
		return
	_update_rings(game, command)


func _physics_process(dt: float) -> void:
	if not _compatible or _net == null or _net.call("is_client") or get_tree().paused:
		return
	_engage_timer -= dt
	if _engage_timer > 0.0:
		return
	_engage_timer = 0.8
	var game := _game()
	if game == null:
		return
	for hull: Node3D in get_tree().get_nodes_in_group(&"community_priority_hulls"):
		if hull.get("game") == game:
			_priority_script.call("engage",hull,game)

func _update_details(game: Node, command: Node) -> void:
	var roster: Node = command.get("_unit_roster")
	if not is_instance_valid(roster):
		if is_instance_valid(_details): _details.hide()
		return
	var root: Control = roster.get("_root")
	if not is_instance_valid(root):
		return
	if not is_instance_valid(_details):
		_details = PanelContainer.new()
		_details.name = "WeaponDetails"
		root.add_child(_details)
		var column := VBoxContainer.new()
		_details.add_child(column)
		_ranges = Label.new()
		_ranges.add_theme_font_size_override("font_size",13)
		column.add_child(_ranges)
		_priority = OptionButton.new()
		_priority.add_item("默认")
		_priority.add_item("优先反步")
		_priority.add_item("优先反载具")
		_priority.item_selected.connect(_priority_changed)
		column.add_child(_priority)
	var lines := PackedStringArray()
	var first_mode := -2
	for hull: Node3D in command.get("selected_vehicles"):
		if not _owned_unit(hull,int(game.get("player_team"))): continue
		if _show_rings or hull.has_method(&"grenade_range"):
			var bands := _vehicle_ranges(hull)
			for radius: float in bands:
				var label := "%s · %s m" % [bands[radius][0],String.num(radius,2)]
				if not lines.has(label): lines.append(label)
		if _can_control(game,command,hull) and _priority_script.call("eligible",hull):
			var mode := int(hull.get_meta(&"community_fire_priority",0))
			if first_mode == -2: first_mode = mode
			elif first_mode != mode: first_mode = -1
	if _show_rings and lines.is_empty():
		var longest := 0.0
		for brain: Node in command.get("selected_men"):
			if is_instance_valid(brain):
				longest = maxf(longest,_infantry_radius(brain.get("body"),int(game.get("player_team"))))
		for squad: Node in command.call("held_squads"):
			for brain: Node in squad.call("alive"):
				longest = maxf(longest,_infantry_radius(brain.get("body"),int(game.get("player_team"))))
		if longest>0.0: lines.append("%s m" % String.num(longest,2))
	_ranges.text = "\n".join(lines)
	_ranges.visible = not lines.is_empty()
	_priority.visible = first_mode != -2
	if first_mode >= -1 and _priority.selected != first_mode:
		_priority.select(first_mode)
		if first_mode == -1: _priority.text = "混合优先级"
	_details.visible = _ranges.visible or _priority.visible
	if not _details.visible: return
	_details.reset_size()
	var used: Rect2 = roster.call("used_rect")
	var pos := Vector2(used.end.x+6.0,used.position.y) if used.has_area() else Vector2(18,66)
	var view := root.size
	if pos.x+_details.size.x > view.x-6: pos = Vector2(used.position.x,used.end.y+4.0)
	_details.position = pos.clamp(Vector2.ZERO,(view-_details.size).max(Vector2.ZERO))

func _priority_changed(mode: int) -> void:
	var game := _game()
	if game == null: return
	var command: Node = game.get("command")
	var session: Node = _net.get("session")
	for hull: Node3D in command.get("selected_vehicles"):
		if not _owned_unit(hull,int(game.get("player_team"))) or not _can_control(game,command,hull) or not _priority_script.call("eligible",hull):
			continue
		if _net.call("is_client"):
			if is_instance_valid(session) and session.has_meta("community_training_room"):
				session.get_meta("community_training_room").call("request_priority",hull,mode)
		else:
			_priority_script.call("assign",hull,mode)

func _can_control(game: Node, command: Node, hull: Node3D) -> bool:
	if command.get("spectating") or command.get("out_watching"): return false
	if _net.get("role") == 0: return command.call("_mine",hull)
	return hull.get("force") == game.get("player_force")

func _apply_spacing(game: Node) -> void:
	for soldier: Node in game.get("soldiers"):
		if not is_instance_valid(soldier) or soldier.get("dead"):
			continue
		var spec := soldier.get("cls") as RefCounted
		if spec == null or not _spacing.has(int(spec.get("kind"))):
			continue
		var id := spec.get_instance_id()
		if not _changed.has(id):
			_changed[id] = [weakref(spec), spec.get("ideal_range")]
			spec.set("ideal_range", _spacing[int(spec.get("kind"))])


func _restore_spacing() -> void:
	for record: Array in _changed.values():
		var spec: Object = record[0].get_ref()
		if is_instance_valid(spec):
			spec.set("ideal_range", record[1])
	_changed.clear()


func _update_rings(game: Node, command: Node) -> void:
	var shown := {}
	var team := int(game.get("player_team"))
	for unit: Node3D in command.get("selected_vehicles"):
		if shown.size() >= MAX_RINGS:
			break
		if not _owned_unit(unit, team) or unit.get("heli") != null or not unit.has_method(&"weapon_range"):
			continue
		var bands := _vehicle_ranges(unit)
		var label_row := 0
		for radius: float in bands:
			var band: Array = bands[radius]
			var label := "%s · %s m" % [band[0], String.num(radius, 2)]
			_show_ring(unit, unit.global_position, radius, band[1], label, shown, label_row)
			label_row += 1
	var squads: Array = command.call(&"held_squads")
	# The number-key selector remembers its last squad even after clicking the ground.
	if command.get("squad_held"):
		var keyed_squad: Node = command.call(&"selected_squad")
		if is_instance_valid(keyed_squad) and not squads.has(keyed_squad):
			squads.append(keyed_squad)
	for squad: Node in squads:
		if shown.size() >= MAX_RINGS:
			break
		if not _owned_unit(squad, team):
			continue
		var radius := 0.0
		var at_k := 0.0
		for brain: Node in squad.call(&"alive"):
			if not is_instance_valid(brain):
				continue
			var body := brain.get("body") as Node3D
			radius = maxf(radius, _infantry_radius(body, team))
			if _at_ready(body,team):
				at_k = maxf(at_k,float(_cmd_rows.call("roof_k", body)))
		if radius > 0.0:
			var centre: Vector3 = squad.call(&"centre")
			_show_ring(squad, centre, radius, Color(0.8, 0.96, 0.55, 0.9), "%d m" % roundi(radius), shown)
		if at_k > 0.0:
			_rocket_ring(squad,squad.call("centre"),shown,at_k)
	for candidate: Node in command.get("selected_men"):
		if shown.size() >= MAX_RINGS:
			break
		if not is_instance_valid(candidate):
			continue
		var group := candidate.get("squad") as Node
		if is_instance_valid(group) and shown.has(group.get_instance_id()):
			continue
		var body := candidate.get("body") as Node3D
		if body == null:
			body = candidate as Node3D
		var radius := _infantry_radius(body, team)
		if radius > 0.0:
			_show_ring(body, body.global_position, radius, Color(0.8, 0.96, 0.55, 0.9), "%d m" % roundi(radius), shown)
		if _at_ready(body,team):
			_rocket_ring(body,body.global_position,shown,float(_cmd_rows.call("roof_k", body)))
	for id in _rings.keys():
		if not shown.has(id):
			_rings[id].queue_free()
			_rings.erase(id)


static func _owned_unit(unit: Node, team: int) -> bool:
	return is_instance_valid(unit) and not unit.is_queued_for_deletion() and unit.get("team") == team and not unit.get("dead")


func _vehicle_ranges(unit: Node3D) -> Dictionary:
	var bands := {}
	var kind := int(unit.get("kind"))
	var heli: Node = unit.get("heli")
	if heli != null:
		if kind in [_vehicle_types.HIND,_vehicle_types.APACHE]:
			_add_band(bands,"机炮",float(heli.get("cannon_range")),GUN_COLOUR)
			_add_band(bands,"火箭弹",float(heli.get("rocket_max")),MISSILE_COLOUR)
			if int(heli.get("hellfires_max")) > 0:
				var aircraft := heli.get_script() as Script
				var atgm_range := float(aircraft.get_script_constant_map().get("HF_MAX", 0.0))
				_add_band(bands,"反坦克导弹",atgm_range,MISSILE_COLOUR)
		return bands
	var reach := float(unit.call(&"weapon_range"))
	if unit.call(&"is_tank"):
		_add_band(bands, "主炮对人员", reach, GUN_COLOUR)
		_add_band(bands, "主炮对载具", float(unit.call(&"hull_reach")), GUN_COLOUR)
		if unit.get("_coax_muzzle") != null:
			_add_band(bands, "同轴机枪", _coax_range, MG_COLOUR)
	elif unit.call(&"is_ifv"):
		var bradley: bool = kind == _vehicle_types.get("BRADLEY", -1)
		var external := unit.has_meta(&"defilade_external_atgm")
		var bmpt := unit.has_method(&"grenade_range")
		var cannon_label := "双 30 毫米机炮" if bmpt else ("25 毫米机炮" if bradley else "30 毫米机炮")
		_add_band(bands, cannon_label, reach, GUN_COLOUR)
		if bmpt:
			_add_band(bands, "曲射榴弹发射器", float(unit.call(&"grenade_range")), GRENADE_COLOUR)
		if bradley or unit.get("bmp_guns") != null:
			_add_band(bands, "外置反坦克导弹" if external else ("TOW 导弹" if bradley else "炮射反坦克导弹"),
				float(_vehicle_script.call(&"tow_reach")), MISSILE_COLOUR)
		if unit.get("bmp_guns") != null:
			if not external:
				_add_band(bands, "100 毫米炮", float(_bmp_ranges.get("MAIN_REACH", 0.0)), GUN_COLOUR)
			_add_band(bands, "并列机枪", float(_bmp_ranges.get("PKT_REACH", 0.0)), MG_COLOUR)
	else:
		var defence: Object = unit.get("aad")
		if is_instance_valid(defence):
			var weapon := defence.get_script() as Script
			var ground := float(weapon.get_script_constant_map().get("GROUND_REACH", 0.0))
			var weapon_range := float(defence.get("spec").get("reach", reach))
			if ground > 0.0:
				_add_band(bands, "高炮自动索敌", minf(weapon_range, 220.0), GUN_COLOUR)
				_add_band(bands, "高炮对空上限", weapon_range, GUN_COLOUR)
				_add_band(bands, "对地机炮", ground, GUN_COLOUR)
			else:
				var pantsir := unit.has_meta("community_pantsir")
				var acquire_range := minf(weapon_range, 255.0 if pantsir else 220.0)
				_add_band(bands, "导弹自动索敌", acquire_range, MISSILE_COLOUR)
				if weapon_range > acquire_range:
					_add_band(bands, "防空导弹上限", weapon_range, MISSILE_COLOUR)
				var guns: Object = unit.get("extra_guns") if pantsir else null
				if is_instance_valid(guns):
					var gun_range := float(guns.get("spec").get("reach", 0.0))
					_add_band(bands, "高炮自动索敌", minf(gun_range, 220.0), GUN_COLOUR)
					_add_band(bands, "高炮对空上限", gun_range, GUN_COLOUR)
		elif reach > 0.0:
			var cannon: bool = kind == _vehicle_types.get("BTR", -1) or unit.get("zu") != null
			_add_band(bands, "机炮" if cannon else "机枪", reach, GUN_COLOUR if cannon else MG_COLOUR)
			var gun: Object = unit.get("apc_gun")
			if is_instance_valid(gun) and gun.get("pkt_muzzle") != null:
				_add_band(bands, "并列机枪", _apc_pkt_range, MG_COLOUR)
			if kind == _vehicle_types.get("TECHNICAL", -1):
				_add_band(bands, "对空射程", _technical_aa * (1.1 if unit.get("zu") != null else 1.0), MISSILE_COLOUR)
		var launcher: Node = unit.get("launcher")
		if is_instance_valid(launcher) and launcher.has_method(&"reach_max"):
			var title := "榴弹炮" if kind == _vehicle_types.get("ARTILLERY", -1) else "火箭炮"
			if kind == _vehicle_types.get("SCUD", -1):
				title = "地对地导弹"
			_add_band(bands, title, float(launcher.call(&"reach_max")), MISSILE_COLOUR)
	return bands


static func _add_band(bands: Dictionary, name: String, radius: float, colour: Color) -> void:
	if radius <= 0.0 or not is_finite(radius):
		return
	if bands.has(radius):
		bands[radius][0] += "／" + name
	else:
		bands[radius] = [name, colour]


static func _at_ready(body: Node3D, team: int) -> bool:
	return _owned_unit(body,team) and not body.get("downed") and body.call("has_rocket") and body.get("carrier") == null


func _rocket_ring(unit: Node, centre: Vector3, shown: Dictionary, roof: float) -> void:
	var moving := minf(_rocket_reach,float(_cmd_rows.call("hull_reach",false))*roof)
	var stopped := minf(_rocket_reach,float(_cmd_rows.call("hull_reach",true))*roof)
	if moving > 0.0:
		_show_ring(unit,centre,moving,MISSILE_COLOUR,"%s · %d m" % ["对移动车辆",roundi(moving)],shown,1)
	if stopped > moving + 0.1:
		_show_ring(unit,centre,stopped,GRENADE_COLOUR,"%s · %d m" % ["对静止车辆",roundi(stopped)],shown,2)


func _infantry_radius(body: Node3D, team: int) -> float:
	if not _owned_unit(body, team) or body.get("downed"):
		return 0.0
	var spec := body.get("cls") as RefCounted
	if spec == null:
		return 0.0
	var sight := float(spec.get("sight_range"))
	var radius := _rifle_reach
	# Match the stock small-arms ray limit for the unit's current firing position.
	if _trench_rest != null and _trench_rest.get("round_reach_on"):
		var trench_bonus := float(_trench_rest.call(&"reach_k", body))
		radius = maxf(radius, sight * trench_bonus + _round_past)
	var brain := body.get("brain") as Node
	if is_instance_valid(brain) and float(brain.get("roof_k")) > 1.0:
		radius = maxf(radius, sight * float(brain.get("roof_k")) + _round_past)
	var atgm := body.get("atgm_team") as Node
	if is_instance_valid(atgm) and atgm.get("no1") == body:
		radius = maxf(radius, float(atgm.call(&"reach")))
	var manpads: Object = body.get("manpads")
	if is_instance_valid(manpads):
		radius = maxf(radius, float(manpads.call(&"reach")))
	return radius


func _show_ring(unit: Node, centre: Vector3, radius: float, colour: Color, text: String, shown: Dictionary, row: int = -1) -> void:
	if not centre.is_finite() or not is_finite(radius):
		return
	var id: Variant = unit.get_instance_id() if row < 0 else "%d:%d" % [unit.get_instance_id(), row]
	shown[id] = true
	var ring := _rings.get(id) as MeshInstance3D
	if ring == null or not is_equal_approx(float(ring.get_meta(&"radius")), radius) or ring.get_meta(&"caption") != text:
		if ring != null:
			ring.queue_free()
		ring = _new_ring(radius, colour, text)
		_rings[id] = ring
	ring.global_position = centre + Vector3.UP * 0.2


func _new_ring(radius: float, colour: Color, text: String) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.set_meta(&"radius", radius)
	ring.set_meta(&"caption", text)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _material)
	var half_width := clampf(radius * 0.0075, 0.25, 1.5)
	for step in SEGMENTS + 1:
		var angle := TAU * float(step) / SEGMENTS
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		mesh.surface_set_color(colour)
		mesh.surface_add_vertex(direction * (radius - half_width))
		mesh.surface_set_color(colour)
		mesh.surface_add_vertex(direction * (radius + half_width))
	mesh.surface_end()
	ring.mesh = mesh
	add_child(ring)
	return ring


func _clear_rings() -> void:
	for ring: MeshInstance3D in _rings.values():
		ring.queue_free()
	_rings.clear()


func _exit_tree() -> void:
	if Engine.get_meta("community_tank_setup", Callable()) == _setup_tank:
		Engine.remove_meta("community_tank_setup")
	if Engine.has_meta("community_sheaf_min"): Engine.remove_meta("community_sheaf_min")
	if Engine.has_meta("community_flak_ground"): Engine.remove_meta("community_flak_ground")
	if Engine.has_meta("community_gun_priority"): Engine.remove_meta("community_gun_priority")
	if is_instance_valid(_details): _details.queue_free()
	_restore_spacing()
	if not _balance_overlay.is_empty():
		DirAccess.remove_absolute(_balance_overlay)
