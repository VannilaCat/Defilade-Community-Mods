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
	Engine.set_meta("community_ammo_ink", _ammo_ink)
	Engine.set_meta("small_arms298", _small_arms298)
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
	Engine.set_meta("reg296",_register296)
	Engine.set_meta("hit296",_impact296)
	Engine.set_meta("grade296",_plate296)
	Engine.set_meta("factor296",_factor296)
	Engine.set_meta("community_tank_profile", _tank_profile)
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
	print("[Range Rings] Select a friendly unit to see its range. Toggle with F6.")


func _setup_tank(hull: Node) -> void:
	var kind := int(hull.get("kind"))
	var model := "t64" if hull.has_meta("community_t64") else str(hull.get_meta("china_type", ""))
	var profile := _tank_profile(kind, model)
	if profile != Vector3.ZERO:
		hull.set_meta("community_reload", profile.x)
		hull.set_meta("community_main_gun_impact", profile.y)
		hull.set_meta("community_tank_ricochet", profile.z)
	if model in ["99ag", "ztz20"]:
		hull.set_meta("community_cross_country", true)
	elif kind == _vehicle_types.LEOPARD:
		hull.set_meta("community_cross_country", true)
	elif model.is_empty() and kind in [_vehicle_types.T90, _vehicle_types.T72]:
		hull.set_meta("community_russian_tank", true)
		var reverse: Array = _vehicle_script.get("REVERSE_SPEED")
		hull.set_meta("community_reverse_scale", 1.0 / float(reverse[kind]))


func _tank_profile(kind: int, model: String) -> Vector3:
	# Base reload seconds, direct hit damage against hulls, frontal ricochet.
	if model == "t64":
		return Vector3(8.6, 142.0, 0.20)
	if model == "99ag":
		return Vector3(7.1, 193.0, 0.46)
	if model == "ztz20":
		return Vector3(5.9, 200.0, 0.49)
	if kind == _vehicle_types.LEOPARD:
		return Vector3(6.7, 174.0, 0.38)
	if kind == _vehicle_types.T90:
		return Vector3(7.6, 163.0, 0.33)
	if kind == _vehicle_types.T72:
		return Vector3(8.1, 150.0, 0.24)
	return Vector3.ZERO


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
	if _lab297(game):return game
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
		world = (game.get("sandbox") as Node).get_instance_id() if _lab297(game) else (game.get("supply") as Node).get_instance_id()
		_mist297(game)
	if world != _world_id:
		_clear_rings()
		_restore_spacing()
		_world_id = world
	if game == null:
		return
	_modules296(game)
	if _net.get("role") == 0 and not _lab297(game):
		if not _spacing.is_empty():
			_apply_spacing(game)
	else:
		_restore_spacing()
	var command := game.get("command") as Node
	if is_instance_valid(command):
		_update_details(game,command)
	if not _show_rings or (not is_instance_valid(command) and not _lab297(game)):
		_clear_rings()
		return
	_update_rings(game, command)


func _physics_process(dt: float) -> void:
	if not get_tree().paused:_clock296+=dt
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
		_priority.add_item("Default")
		_priority.add_item("Prefer infantry")
		_priority.add_item("Prefer vehicles")
		_priority.item_selected.connect(_priority_changed)
		column.add_child(_priority)
	var lines := PackedStringArray()
	var first_mode := -2
	var rounds298 := 0
	var capacity298 := 0
	_ranges.mouse_filter=Control.MOUSE_FILTER_STOP
	_ranges.tooltip_text=("耐久约 70% 观测下降，50% 机动下降，35% 装填变慢，15% 暂时停驶。工兵维修可逐级恢复。" if _ZH296 else "At about 70% HP vision falls, at 50% speed drops, at 35% reload slows and at 15% movement stops briefly. Engineers restore modules with HP.")
	for hull: Node3D in command.get("selected_vehicles"):
		if not _owned_unit(hull,_team297(game,command)): continue
		if hull.has_meta("plate296") and command.get("selected_vehicles").size()==1:lines.append(_panel296(hull))
		if hull.has_method(&"grenade_range"):
			rounds298 += int(hull.get("grenade_rounds"))
			var ammo298: Object = hull.get("hull_ammo")
			capacity298 += int(ammo298.get("shells_max")) if is_instance_valid(ammo298) else int(hull.get_script().get_script_constant_map().GRENADE_STOCK)
		if _show_rings or hull.has_method(&"grenade_range"):
			var bands := _vehicle_ranges(hull)
			for radius: float in bands:
				var label := "%s · %s m" % [bands[radius][0],String.num(radius,2)]
				if not lines.has(label): lines.append(label)
		if _can_control(game,command,hull) and _priority_script.call("eligible",hull):
			var mode := int(hull.get_meta(&"community_fire_priority",0))
			if first_mode == -2: first_mode = mode
			elif first_mode != mode: first_mode = -1
	if capacity298 > 0:
		lines.insert(0, ("BMPT 榴弹余量  %d / %d" if _ZH296 else "BMPT grenades  %d / %d") % [rounds298,capacity298])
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
		if first_mode == -1: _priority.text = "Mixed priorities"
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
		if not _owned_unit(hull,_team297(game,command)) or not _can_control(game,command,hull) or not _priority_script.call("eligible",hull):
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
	var lab:=_lab297(game)
	var sb:Node=game.get("sandbox") if lab else null
	var from_tray:bool=lab and (not sb.call("fighting") or not is_instance_valid(command) or (sb.call("tray_shown") and not sb.get("selected").is_empty()))
	var team:=int(sb.get("side")) if from_tray else _team297(game,command)
	var vehicles:Array=[]
	var men:Array=[]
	if from_tray:
		for u:Node in sb.get("selected"):
			if not is_instance_valid(u):continue
			if u.has_method("weapon_range"):vehicles.append(u)
			elif u.get("brain")!=null:men.append(u.get("brain"))
	else:
		vehicles=command.get("selected_vehicles")
		men=command.get("selected_men")
	var tent := command.get("selected_facility") as Node3D if not from_tray else null
	if is_instance_valid(tent) and tent.get("team") == team and tent.get("kind") == tent.get_script().get_script_constant_map().Kind.MEDIC_TENT:
		_show_ring(tent, tent.global_position, 170.0, Color(0.1,1.0,0.7,0.9), "Evac 170 m", shown, 0)
		_show_ring(tent, tent.global_position, 12.0, Color(0.4,1.0,0.5,0.9), "Heal 12 m", shown, 1)
	for unit: Node3D in vehicles:
		if shown.size() >= MAX_RINGS:
			break
		if not _owned_unit(unit, team) or (unit.get("heli") == null and not unit.has_method(&"weapon_range")):
			continue
		var bands := _vehicle_ranges(unit)
		var label_row := 0
		for radius: float in bands:
			var band: Array = bands[radius]
			var label := "%s · %s m" % [band[0], String.num(radius, 2)]
			var projected := unit.global_position
			if unit.get("heli") != null:
				projected.y = _ground297(projected) if lab else float(game.get("supply").call("ground_y",projected)) + 0.05
			_show_ring(unit, projected, radius, band[1], label, shown, label_row)
			label_row += 1
	var squads: Array = [] if from_tray else command.call(&"held_squads")
	# The number-key selector remembers its last squad even after clicking the ground.
	if not from_tray and command.get("squad_held"):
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
	for candidate: Node in men:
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
		if kind == _vehicle_types.BLACKHAWK:
			_add_band(bands,"Door gun",88.0,MG_COLOUR)
		elif kind in [_vehicle_types.HIND,_vehicle_types.APACHE]:
			_add_band(bands,"Autocannon",float(heli.get("cannon_range")),GUN_COLOUR)
			_add_band(bands,"Rockets",float(heli.get("rocket_max")),GRENADE_COLOUR)
			if int(heli.get("hellfires_max")) > 0:
				var aircraft := heli.get_script() as Script
				var atgm_range := float(aircraft.get_script_constant_map().get("HF_MAX", 0.0))
				_add_band(bands,"ATGM",atgm_range,MISSILE_COLOUR)
		return bands
	var reach := float(unit.call(&"weapon_range"))
	if unit.call(&"is_tank"):
		_add_band(bands, "Main Gun vs Infantry", reach, GUN_COLOUR)
		_add_band(bands, "Main Gun vs Vehicles", float(unit.call(&"hull_reach")), GUN_COLOUR)
		if unit.get("_coax_muzzle") != null:
			_add_band(bands, "Coaxial MG", _coax_range, MG_COLOUR)
	elif unit.call(&"is_ifv"):
		var bradley: bool = kind == _vehicle_types.get("BRADLEY", -1)
		var external := unit.has_meta(&"defilade_external_atgm")
		var bmpt := unit.has_method(&"grenade_range")
		var cannon_label := "Twin 30 mm Autocannons" if bmpt else ("25 mm Autocannon" if bradley else "30 mm Autocannon")
		_add_band(bands, cannon_label, reach, GUN_COLOUR)
		if bmpt:
			_add_band(bands, "Indirect Grenade Launchers", float(unit.call(&"grenade_range")), GRENADE_COLOUR)
		if bradley or unit.get("bmp_guns") != null:
			_add_band(bands, "External ATGM" if external else ("TOW Missile" if bradley else "Gun-launched ATGM"),
				float(_vehicle_script.call(&"tow_reach")), MISSILE_COLOUR)
		if unit.get("bmp_guns") != null:
			if not external:
				_add_band(bands, "100 mm Gun", float(_bmp_ranges.get("MAIN_REACH", 0.0)), GUN_COLOUR)
			_add_band(bands, "Coaxial MG", float(_bmp_ranges.get("PKT_REACH", 0.0)), MG_COLOUR)
	else:
		var defence: Object = unit.get("aad")
		if is_instance_valid(defence):
			var weapon := defence.get_script() as Script
			var ground := float(weapon.get_script_constant_map().get("GROUND_REACH", 0.0))
			var weapon_range := float(defence.get("spec").get("reach", reach))
			if ground > 0.0:
				_add_band(bands, "AA gun auto acquisition", minf(weapon_range, 220.0), GUN_COLOUR)
				_add_band(bands, "AA gun engagement limit", weapon_range, GUN_COLOUR)
				_add_band(bands, "Ground Attack Cannon", ground, GUN_COLOUR)
			else:
				var pantsir := unit.has_meta("community_pantsir")
				var acquire_range := minf(weapon_range, 255.0 if pantsir else 220.0)
				_add_band(bands, "SAM auto acquisition", acquire_range, MISSILE_COLOUR)
				if weapon_range > acquire_range:
					_add_band(bands, "SAM engagement limit", weapon_range, MISSILE_COLOUR)
				var guns: Object = unit.get("extra_guns") if pantsir else null
				if is_instance_valid(guns):
					var gun_range := float(guns.get("spec").get("reach", 0.0))
					_add_band(bands, "AA gun auto acquisition", minf(gun_range, 220.0), GUN_COLOUR)
					_add_band(bands, "AA gun engagement limit", gun_range, GUN_COLOUR)
		elif reach > 0.0:
			var cannon: bool = kind == _vehicle_types.get("BTR", -1) or unit.get("zu") != null
			_add_band(bands, "Autocannon" if cannon else "Machine Gun", reach, GUN_COLOUR if cannon else MG_COLOUR)
			var gun: Object = unit.get("apc_gun")
			if is_instance_valid(gun) and gun.get("pkt_muzzle") != null:
				_add_band(bands, "Coaxial MG", _apc_pkt_range, MG_COLOUR)
			if kind == _vehicle_types.get("TECHNICAL", -1):
				_add_band(bands, "Anti-Air Range", _technical_aa * (1.1 if unit.get("zu") != null else 1.0), MISSILE_COLOUR)
		var launcher: Node = unit.get("launcher")
		if is_instance_valid(launcher) and launcher.has_method(&"reach_max"):
			var title := "Howitzer" if kind == _vehicle_types.get("ARTILLERY", -1) else "Rocket Artillery"
			if kind == _vehicle_types.get("SCUD", -1):
				title = "Surface-to-Surface Missile"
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
		_show_ring(unit,centre,moving,MISSILE_COLOUR,"%s · %d m" % ["Moving armour",roundi(moving)],shown,1)
	if stopped > moving + 0.1:
		_show_ring(unit,centre,stopped,GRENADE_COLOUR,"%s · %d m" % ["Stationary armour",roundi(stopped)],shown,2)


func _small_arms298(body: Node3D) -> float:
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
	return radius


func _infantry_radius(body: Node3D, team: int) -> float:
	if not _owned_unit(body, team) or body.get("downed"):
		return 0.0
	var radius := _small_arms298(body)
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
	if Engine.has_meta("small_arms298"):Engine.remove_meta("small_arms298")
	for key in ["reg296","hit296","grade296","factor296"]:
		if Engine.has_meta(key):Engine.remove_meta(key)
	if Engine.get_meta("community_ammo_ink", Callable()) == _ammo_ink:
		Engine.remove_meta("community_ammo_ink")
	if Engine.get_meta("community_tank_setup", Callable()) == _setup_tank:
		Engine.remove_meta("community_tank_setup")
	if Engine.get_meta("community_tank_profile", Callable()) == _tank_profile:
		Engine.remove_meta("community_tank_profile")
	if Engine.has_meta("community_sheaf_min"): Engine.remove_meta("community_sheaf_min")
	if Engine.has_meta("community_flak_ground"): Engine.remove_meta("community_flak_ground")
	if Engine.has_meta("community_gun_priority"): Engine.remove_meta("community_gun_priority")
	if is_instance_valid(_details): _details.queue_free()
	_restore_spacing()
	if not _balance_overlay.is_empty():
		DirAccess.remove_absolute(_balance_overlay)


func _ammo_ink(row: Dictionary, card: Dictionary, fallback: Color) -> Color:
	var weapon := String(row.get("word", "")).to_upper()
	match weapon:
		"MAIN GUN":
			return MISSILE_COLOUR if card.get("kind") == _vehicle_types.get("ARTILLERY") else GUN_COLOUR
		"ROUNDS", "CANNON", "100 MM GUN", "MAGAZINES", "35 MM":
			return GUN_COLOUR
		"HEAVY MG", "BELTS":
			return GUN_COLOUR if card.get("kind") == _vehicle_types.get("BTR") else MG_COLOUR
		"COAXIAL MG":
			return MG_COLOUR
		"HELLFIRE", "AKD-10", "VIKHR", "9M127", "ATAKA", "9M120", "SHELLS", "TOW MISSILE", "GUN MISSILE", "MISSILES":
			return MISSILE_COLOUR
		"ROCKETS":
			return GRENADE_COLOUR if card.get("air", false) else MISSILE_COLOUR
	return fallback

# v2.96. All grades are game points. Entries are shared by live units and codex.
const _PLATES := {"t64":32,"T72":39,"T90":57,"LEOPARD":51,"99ag":63,"ztz20":66,
	"bmpt":55,"BMP":26,"BRADLEY":27,"zbl08ag":23,"APC":17,"STRYKER":21,"BTR":18,"MTLB":16}
const _ZH296 := false
var _clock296:=0.0
var _feed296: Array[Label3D] = []

func _plate296(kind: String, model: String) -> int:
	return int(_PLATES.get(model if not model.is_empty() else kind,0))

func _register296(v: Node3D) -> void:
	var model := "t64" if v.has_meta("community_t64") else str(v.get_meta("china_type",""))
	if int(v.get("variant"))==12075:model="bmpt"
	if int(v.get("variant")) in [12871,12872,12873]:return
	var plate := _plate296(str(_vehicle_types.find_key(v.get("kind"))),model)
	if plate==0:return
	v.set_meta("plate296",plate)
	v.set_meta("community_tank_ricochet",0.0)
	v.set_meta("health296",255)

# The incoming game's damage value determines attack grade. Interpolate across the full arc.
func _factor296(grade:int, amount:float, facing:float) -> float:
	var power:=clampi(roundi(amount/10.0),0,24)
	var front:=clampf(1.0-(grade+16-power)*0.008,0.38,1.0)
	var side:=1.26-grade*0.004
	var rear:=1.72-grade*0.003
	return lerpf(side,front,facing) if facing>=0.0 else lerpf(side,rear,-facing)

func _impact296(v:Node3D, origin:Vector3, amount:float) -> float:
	if v.get("net_puppet"):return 0.0
	var offset:=origin-v.global_position
	var axis:Vector3=-v.global_basis.z
	offset.y=0
	axis.y=0
	var facing:=0.0
	if offset.is_finite() and offset.length_squared()>0.01:
		facing=clampf(axis.normalized().dot(offset.normalized()),-1.0,1.0)
	var multiplier:=_factor296(int(v.get_meta("plate296")),amount,facing)
	v.set_meta("last296",multiplier)
	return multiplier

func _stage296(q:int) -> int:
	return 4 if q<=38 else (3 if q<=89 else (2 if q<=128 else (1 if q<=178 else 0)))

func _status296(stage:int) -> String:
	return (["正常","观测受损","观测 · 机动受损","观测 · 机动 · 火力受损","严重损坏"] if _ZH296 else ["Ready","Optics","Optics + drive","Optics + drive + fire","Critical"])[stage]

func _float296(v:Node3D, msg:String, tint:Color) -> void:
	if DisplayServer.get_name()=="headless" or not v.is_visible_in_tree():return
	var camera:=get_viewport().get_camera_3d()
	if camera==null or not camera.is_position_in_frustum(v.global_position):return
	var now:=Time.get_ticks_msec()
	if now<int(v.get_meta("float296",0)):return
	v.set_meta("float296",now+650)
	while not _feed296.is_empty() and not is_instance_valid(_feed296.front()):_feed296.pop_front()
	if _feed296.size()>=16:return
	var tag:=Label3D.new()
	tag.text=msg
	tag.font_size=25
	tag.outline_size=6
	tag.fixed_size=true
	tag.pixel_size=0.0011
	tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate=tint
	v.add_child(tag)
	tag.position=Vector3.UP*4.2
	_feed296.append(tag)
	var tween:=tag.create_tween()
	tween.tween_property(tag,"position:y",6.2,0.95)
	tween.parallel().tween_property(tag,"modulate:a",0.0,0.5).set_delay(0.45)
	tween.tween_callback(tag.queue_free)

func _modules296(game:Node) -> void:
	# Round exactly as NetVehicles._u8 does. No extra network fields or polling RPCs.
	for v:Node3D in game.get("vehicles"):
		if not is_instance_valid(v) or not v.has_meta("plate296") or v.get("dead"):continue
		var now:=_clock296
		var q:=clampi(roundi(float(v.get("hp"))*255.0/maxf(float(v.call("max_hp")),1.0)),0,255)
		var prev:=int(v.get_meta("health296",255))
		var stage:=_stage296(q)
		if stage==4 and now>=float(v.get_meta("stall296",INF)) and v.has_meta("stall296"):
			v.remove_meta("stall296")
			v.set_meta("drive296",0.38)
		if q==prev:continue
		v.set_meta("health296",q)
		var old:=_stage296(prev)
		if stage!=old:
			v.set_meta("module296",stage)
			v.set_meta("eyes296",0.82 if stage>=1 else 1.0)
			v.set_meta("drive296",0.0 if stage==4 else (0.72 if stage>=2 else 1.0))
			v.set_meta("cycle296",1.3 if stage>=3 else 1.0)
			if stage==4:v.set_meta("stall296",now+4.0)
			elif v.has_meta("stall296"):v.remove_meta("stall296")
		var k:=float(v.get_meta("last296",1.0))
		if v.has_meta("last296"):v.remove_meta("last296")
		if int(v.get("team"))!=int(game.get("player_team")):continue
		var msg: String
		if q>prev:
			msg=("修复" if _ZH296 else "Repaired") if stage<old else ("维修中" if _ZH296 else "Repairing")
		elif stage>old:msg=_status296(stage)
		elif v.get("net_puppet"):msg="−%d HP" % maxi(1,roundi(float(prev-q)*float(v.call("max_hp"))/255.0))
		elif k<0.61:msg="装甲格挡" if _ZH296 else "Blocked"
		elif k<1.0:msg="部分减伤" if _ZH296 else "Reduced"
		else:msg="命中" if _ZH296 else "Hit"
		_float296(v,msg,Color("8bebb5") if q>prev else Color("ffce83"))

func _panel296(v:Node3D) -> String:
	var stage:=int(v.get_meta("module296",0))
	var state:=_status296(stage)
	if v.get("tracks_dead"):state+=(" · 断履" if _ZH296 else " · Disabled")
	return ("装甲 %d  |  %s" if _ZH296 else "Armor %d  |  %s") % [int(v.get_meta("plate296")),state]

# Use the stock shroud's regular material path with the current RTT mask.
# Keep BlackFog bound for unit visibility, map data, and network sight.
func _mist297(game:Node) -> void:
	var sh := game.get("shroud") as Node
	if not is_instance_valid(sh) or not sh.get("black"):
		return
	var mat := sh.get("_mat") as ShaderMaterial
	var late := sh.get("_quad_b") as MeshInstance3D
	if mat == null or not is_instance_valid(late):
		return
	var mask := sh.call("sight_texture") as Texture2D
	if mask == null:
		return
	if not mat.has_meta("native_fog298") or mat.get_shader_parameter("explored") != mask:
		var bounds: Rect2 = sh.call("sight_rect")
		mat.set_shader_parameter("black_mode",0.0)
		mat.set_shader_parameter("explored",mask)
		mat.set_shader_parameter("map_origin",bounds.position)
		mat.set_shader_parameter("map_size",bounds.size.x)
		mat.set_meta("native_fog298",true)
	if late.visible:
		late.hide()


func _lab297(game:Node) -> bool:
	return is_instance_valid(game) and is_instance_valid(game.get("sandbox")) and game.get("cfg")!=null and game.get("cfg").has_meta("defilade_sandbox")

func _team297(game:Node,cmd:Node) -> int:
	return int(cmd.get("team")) if _lab297(game) and is_instance_valid(cmd) else int(game.get("player_team"))

func _ground297(p:Vector3) -> float:
	var supply:=load("res://scripts/logistics/supply_net.gd") as Script
	return float(supply.call("ground_y",p))+0.05
