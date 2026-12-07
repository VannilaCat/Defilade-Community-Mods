extends Node3D

const SEGMENTS := 96
const MAX_RINGS := 8
const UPDATE_INTERVAL := 0.1
const WeaponBalance := preload("weapon_balance.gd")
const SmoothGraphics := preload("smooth_graphics.gd")
const GUN_COLOUR := Color(0.32, 0.84, 1.0, 0.9)
const MISSILE_COLOUR := Color(1.0, 0.67, 0.36, 0.9)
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
	_coax_range = float(vehicle_data.get("COAX_RANGE", 0.0))
	_technical_aa = float(vehicle_data.get("TECH_AA_RANGE", 0.0))
	var bmp := load("res://scripts/vehicles/bmp3_guns.gd") as Script
	var apc := load("res://scripts/vehicles/apc_guns.gd") as Script
	if bmp != null:
		_bmp_ranges = bmp.get_script_constant_map()
	if apc != null:
		_apc_pkt_range = float(apc.get_script_constant_map().get("PKT_REACH", 0.0))
	_infantry_keys = infantry.get_script_constant_map().get("Kind", {})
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
	set_process(true)
	set_process_unhandled_input(true)
	print("[直射射程] 选中己方单位可查看范围，F6 切换。")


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
	if not _show_rings or not is_instance_valid(command):
		_clear_rings()
		return
	_update_rings(game, command)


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
		for brain: Node in squad.call(&"alive"):
			if not is_instance_valid(brain):
				continue
			var body := brain.get("body") as Node3D
			radius = maxf(radius, _infantry_radius(body, team))
		if radius > 0.0:
			var centre: Vector3 = squad.call(&"centre")
			_show_ring(squad, centre, radius, Color(0.8, 0.96, 0.55, 0.9), "%d m" % roundi(radius), shown)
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
	for id in _rings.keys():
		if not shown.has(id):
			_rings[id].queue_free()
			_rings.erase(id)


static func _owned_unit(unit: Node, team: int) -> bool:
	return is_instance_valid(unit) and not unit.is_queued_for_deletion() and unit.get("team") == team and not unit.get("dead")


func _vehicle_ranges(unit: Node3D) -> Dictionary:
	var bands := {}
	var kind := int(unit.get("kind"))
	var reach := float(unit.call(&"weapon_range"))
	if unit.call(&"is_tank"):
		_add_band(bands, "主炮对人员", reach, GUN_COLOUR)
		_add_band(bands, "主炮对载具", float(unit.call(&"hull_reach")), GUN_COLOUR)
		if unit.get("_coax_muzzle") != null:
			_add_band(bands, "同轴机枪", _coax_range, MG_COLOUR)
	elif unit.call(&"is_ifv"):
		var bradley: bool = kind == _vehicle_types.get("BRADLEY", -1)
		var external := unit.has_meta(&"defilade_external_atgm")
		_add_band(bands, "25 毫米机炮" if bradley else "30 毫米机炮", reach, GUN_COLOUR)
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
			if ground > 0.0:
				_add_band(bands, "对空机炮", reach, GUN_COLOUR)
				_add_band(bands, "对地机炮", ground, GUN_COLOUR)
			else:
				_add_band(bands, "防空导弹", reach, MISSILE_COLOUR)
		elif reach > 0.0:
			var cannon: bool = kind == _vehicle_types.get("BTR", -1) or unit.get("zu") != null
			_add_band(bands, "机炮" if cannon else "机枪", reach, GUN_COLOUR if cannon else MG_COLOUR)
			var gun: Object = unit.get("apc_gun")
			if is_instance_valid(gun) and gun.get("pkt_muzzle") != null:
				_add_band(bands, "并列机枪", _apc_pkt_range, MG_COLOUR)
			if kind == _vehicle_types.get("TECHNICAL", -1):
				_add_band(bands, "对空射程", _technical_aa, MISSILE_COLOUR)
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
	if int(spec.get("kind")) == int(_infantry_keys.get("ROCKET", -1)) or body.call(&"has_rocket"):
		radius = maxf(radius, _rocket_reach)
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
		if row >= 0:
			(ring.get_child(0) as Label3D).offset.y = row * 35.0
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
	var label := Label3D.new()
	label.text = text
	label.modulate = colour
	label.outline_size = 8
	label.font_size = 30
	label.pixel_size = 0.06
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	# The outer edge is often off-screen at normal tactical zoom.
	label.position = Vector3.UP * 2.8
	ring.add_child(label)
	add_child(ring)
	return ring


func _clear_rings() -> void:
	for ring: MeshInstance3D in _rings.values():
		ring.queue_free()
	_rings.clear()


func _exit_tree() -> void:
	_restore_spacing()
	if not _balance_overlay.is_empty():
		DirAccess.remove_absolute(_balance_overlay)
