extends CanvasLayer

const LAB := &"defilade_sandbox"
const SPEEDS := [0.25, 0.5, 1.0, 2.0]
const SEED_MAX := 999999999

var _net: Script
var _auto: Script
var _ground: Script
var _cfg_type: Script
var _faction: Script
var _test: Script
var _menu_id := 0
var _setup_panel: CenterContainer
var _toolbar: PanelContainer
var _tools: VBoxContainer
var _terrain: OptionButton
var _size: OptionButton
var _preset: OptionButton
var _armies: Array[OptionButton] = []
var _seed: SpinBox
var _china_applied := false
var _watch: CheckBox
var _pause_button: Button
var _tray_button: Button
var _numbers: Label
var _distance: Label
var _active := false
var _fighting := false
var _building := false
var _paused := false
var _prior_speed := 1.0
var _next_count := 0
var _launch_cfg: RefCounted
var _trial_cfg: RefCounted
var _measuring := false
var _measure_origin := Vector3.INF
var _measure_marks: MeshInstance3D


func _ready() -> void:
	layer = 105
	process_mode = Node.PROCESS_MODE_ALWAYS
	_net = load("res://scripts/core/net.gd") as Script
	_auto = load("res://scripts/core/auto_battle.gd") as Script
	_ground = load("res://scripts/modes/sandbox_ground.gd") as Script
	_cfg_type = load("res://scripts/core/match_config.gd") as Script
	_faction = load("res://scripts/core/faction.gd") as Script
	_test = load("res://scripts/modes/sandbox_test.gd") as Script
	if null in [_net, _auto, _ground, _cfg_type, _faction, _test]:
		set_process(false)
		return
	_build_setup()
	_build_toolbar()


func _process(_delta: float) -> void:
	var game := get_tree().current_scene
	if not is_instance_valid(game) or not game.has_method("net_build_match"):
		_sync_active(false)
		return
	var menu := game.get("tester_menu") as CanvasLayer
	if _china_applied and not _building and is_instance_valid(menu) and _offline():
		var china := get_tree().root.find_child("Mod*_china_armor_preview",false,false)
		if is_instance_valid(china): china.call("set_china_teams",PackedByteArray(),-1)
		_china_applied = false
	if is_instance_valid(menu) and menu.get_instance_id() != _menu_id:
		var home := menu.get("_main_page") as VBoxContainer
		if is_instance_valid(home):
			_menu_id = menu.get_instance_id()
			menu.call("_make_button", home, "Battlefield Sandbox", _open_setup)
			var button := home.get_child(-1)
			home.move_child(button, 1)
			# Also add Battlefield Sandbox entry inside Single Player & Skirmish map pages!
			var single := menu.get("_single_page") as VBoxContainer
			if is_instance_valid(single):
				menu.call("_make_button", single, "Battlefield Sandbox", _open_setup)
				var sb_single := single.get_child(-1)
				single.move_child(sb_single, maxi(0, single.get_child_count() - 2))
			var maps := menu.get("_maps_page") as VBoxContainer
			if is_instance_valid(maps):
				menu.call("_make_button", maps, "Enter Battlefield Sandbox", _open_setup)
				var sb_maps := maps.get_child(-1)
				maps.move_child(sb_maps, maxi(0, maps.get_child_count() - 2))
	var sandbox := game.get("sandbox") as Node
	var cfg: Object = game.get("cfg")
	_sync_active(_offline() and not _building and is_instance_valid(sandbox)
		and cfg != null and cfg.has_meta(LAB) and not game.get("_menu_backdrop"))
	if not _active:
		return
	var fighting := bool(sandbox.call("fighting"))
	if fighting and not _fighting:
		_trial_cfg = cfg.call("duplicate_config")
	_fighting = fighting
	_paused = _paused and get_tree().paused
	_pause_button.text = "Resume" if _paused else "Pause Simulation"
	_tray_button.text = "Unit Palette" if fighting else "Start Battle"
	if Time.get_ticks_msec() >= _next_count:
		_next_count = Time.get_ticks_msec() + 400
		var count := PackedInt32Array([0, 0, 0, 0])
		for entry: Array in [[game.get("soldiers"), 0], [game.get("vehicles"), 1]]:
			for unit: Node in entry[0]:
				if is_instance_valid(unit) and not unit.get("dead") and int(unit.get("team")) in [0, 1]:
					count[2 * int(unit.get("team")) + int(entry[1])] += 1
		_numbers.text = "Blue %d troops / %d vehicles · Red %d troops / %d vehicles" % [count[0], count[1], count[2], count[3]]


func _offline() -> bool:
	return _net != null and int(_net.get("role")) == 0


func _sync_active(wanted: bool) -> void:
	if wanted == _active:
		return
	_active = wanted
	_toolbar.visible = wanted
	Engine.set_meta("community_sandbox_toolbar", wanted)
	if wanted:
		_prior_speed = Engine.time_scale
	else:
		_fighting = false
		_clear_measurement()
		_restore_clock()


func _restore_clock() -> void:
	Engine.time_scale = _prior_speed
	if _paused:
		get_tree().paused = false
	_paused = false


func _build_setup() -> void:
	_setup_panel = CenterContainer.new()
	add_child(_setup_panel)
	_setup_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	_setup_panel.add_child(frame)
	var margin := MarginContainer.new()
	for edge: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 16)
	frame.add_child(margin)
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation", 8)
	form.custom_minimum_size.x = 340
	margin.add_child(form)
	var title := Label.new()
	title.text = "Battlefield Sandbox"
	title.add_theme_font_size_override("font_size", 23)
	form.add_child(title)
	_terrain = _choose(form, "Terrain", ["Grassland Proving Ground", "Winter Farmland", "Eastern Front Village", "Urban Streets", "Steel Corridor 21:9 - Community", "Twin Rivers - Community", "Desert Plain - Community", "Snow Village - Community"])
	var cc := load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("defilade_lan/central_city.gd")) as Script
	var tester := load("res://scripts/ui/tester_menu.gd") as Script
	var map_ids: Dictionary = tester.get_script_constant_map().Map
	var native_names := ["GRASS","FARMS","REALEAST","CITY"]
	for i in range(native_names.size()-1,-1,-1):
		if cc == null or not cc.call("stock_open",int(map_ids.get(native_names[i],-1))):
			_terrain.remove_item(i)
	_terrain.select(0)

	_size = _choose(form, "Map Size", ["Small", "Medium", "Large"])
	_size.select(1)
	_preset = _choose(form, "Starting Forces", ["Empty Field", "Infantry Skirmish", "Combined Arms"])
	_armies.append(_choose(form, "Blue Faction", ["Ukraine", "Russia", "China"]))
	_armies.append(_choose(form, "Red Faction", ["Ukraine", "Russia", "China"]))
	_armies[1].select(1)
	_seed = SpinBox.new()
	_seed.min_value = 1
	_seed.max_value = SEED_MAX
	_seed.value = randi_range(1, SEED_MAX)
	var seed_row := _row(form, "Map Seed")
	seed_row.add_child(_seed)
	_button(seed_row, "Random", func(): _seed.value = randi_range(1, SEED_MAX))
	_watch = CheckBox.new()
	_watch.text = "Spectate · AI commands both sides"
	form.add_child(_watch)
	_terrain.item_selected.connect(func(index: int):
		var terrain := _terrain.get_item_id(index)
		_size.clear()
		var sizes: Array[String] = ["Small", "Medium", "Large"]
		if terrain >= 5:
			sizes = ["Large", "Extra Large", "Super Large"] if terrain == 5 else ["Large", "Extra Large"]
		for caption: String in sizes:
			_size.add_item(caption)
		_size.disabled = terrain in [3, 4]
		_size.select(sizes.size() - 1 if terrain == 4 else (0 if terrain >= 5 else 1)))
	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "Place units, defences, and routes for both sides. By default you command Blue and the AI commands Red."
	form.add_child(hint)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	form.add_child(actions)
	_button(actions, "Back", _setup_panel.hide)
	_button(actions, "Enter Sandbox", _launch)
	_setup_panel.hide()


func _build_toolbar() -> void:
	_toolbar = PanelContainer.new()
	add_child(_toolbar)
	_toolbar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 8)
	_toolbar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var column := VBoxContainer.new()
	_toolbar.add_child(column)
	_button(column, "Sandbox Tools", func(): _tools.visible = not _tools.visible)
	_tools = VBoxContainer.new()
	column.add_child(_tools)
	_numbers = Label.new()
	_tools.add_child(_numbers)
	var row := HBoxContainer.new()
	_tools.add_child(row)
	_tray_button = _button(row, "Start Battle", _toggle_tray)
	_button(row, "Defences", _toggle_build)
	_button(row, "Measure Distance", _measure)
	_pause_button = _button(row, "Pause Simulation", _toggle_pause)
	var speed := OptionButton.new()
	for value: float in SPEEDS:
		speed.add_item(str(value) + "×")
	speed.select(2)
	speed.item_selected.connect(func(i: int):
		if _active:
			Engine.time_scale = SPEEDS[i])
	row.add_child(speed)
	_toolbar.visibility_changed.connect(func():
		if _toolbar.visible:
			speed.select(2))
	row = HBoxContainer.new()
	_tools.add_child(row)
	_button(row, "Heal and Repair Both Sides", _restore_units)
	_button(row, "Restart Trial", _restart.bind(false))
	_button(row, "Clear Battlefield", _restart.bind(true))
	_button(row, "Main Menu", _leave)
	_distance = Label.new()
	_distance.hide()
	_tools.add_child(_distance)
	_tools.hide()
	_toolbar.hide()


func _row(parent: VBoxContainer, caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


func _choose(parent: VBoxContainer, caption: String, choices: Array) -> OptionButton:
	var select := OptionButton.new()
	select.custom_minimum_size.x = 138
	for name: String in choices:
		select.add_item(name,select.item_count)
	_row(parent, caption).add_child(select)
	return select


func _button(parent: Control, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _open_setup() -> void:
	if not _offline():
		var notice := AcceptDialog.new()
		notice.dialog_text = "Leave the multiplayer room before entering Sandbox."
		add_child(notice)
		notice.confirmed.connect(notice.queue_free)
		notice.canceled.connect(notice.queue_free)
		notice.popup_centered()
		return
	if _offline() and not _building:
		_setup_panel.show()


func _setup_config() -> RefCounted:
	var battle: RefCounted = _auto.new()
	var factions: Dictionary = _faction.get_script_constant_map().Kind
	var palette := [int(factions.BLUE), int(factions.RED), int(factions.RED)]
	for team in 2:
		battle.call("set_faction", team, palette[_armies[team].selected])
		if _preset.selected == 0:
			battle.call("clear", team)
		elif _preset.selected == 1:
			var army: RefCounted = battle.get("armies")[team]
			var hulls: Variant = army.get("hulls")
			for i in hulls.size():
				army.call("set_hulls", i, 0)
	var grounds: Dictionary = _ground.get_script_constant_map().Ground
	var maps := [int(grounds.TOWNS), int(grounds.FARMS), int(grounds.REAL_EAST), int(grounds.CITY), int(grounds.CITY), int(grounds.GENERATED), int(grounds.GENERATED), int(grounds.GENERATED)]
	# Native East Village sizes are smallest, small, medium, large, extra large.
	var size := _size.selected + 1 if _terrain.get_selected_id() == 2 else _size.selected
	battle.call("set_ground", maps[_terrain.get_selected_id()], size)
	var cfg: RefCounted = battle.call("config", _watch.button_pressed)
	cfg.set("map_seed", int(_seed.value))
	cfg.set("fog", false)
	var cc := load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("defilade_lan/central_city.gd")) as Script
	if _terrain.get_selected_id() >= 5 and cc != null:
		cc.call("configure_community", cfg, _terrain.get_selected_id() - 5, _size.selected)
	elif _terrain.get_selected_id() == 4:
		var constants := _cfg_type.get_script_constant_map()
		if cc != null:
			cfg.set("sandbox_ground", -1)
			cfg.set("scale_index", 5)
			cc.call("configure_corridor", cfg, true, int(constants.Layout.CITY), int(constants.Style.GRASS), 2)
	else:
		if cc != null and cc.has_method(&"reset_corridor"):
			cc.call("reset_corridor")
		if _terrain.get_selected_id() == 0:
			var constants := _cfg_type.get_script_constant_map()
			cfg.set("sandbox_ground", -1)
			cfg.set("layout", constants.Layout.COUNTRY)
			cfg.set("style", constants.Style.GRASS)
			cfg.set("scale_index", _size.selected + 3)
			cfg.set("country_size", _size.selected)
	# Map seeds must be supplied before configuring Eastern Village's generator.
	if _terrain.get_selected_id() == 2:
		_ground.call("configure", cfg, maps[2], size)
	cfg.set("sandbox_hold_mine", not _watch.button_pressed)
	return cfg


func _launch() -> void:
	if _building or not _offline():
		return
	var game := get_tree().current_scene
	if not is_instance_valid(game) or game.get("tester_menu") == null:
		return
	_trial_cfg = null
	_launch_cfg = _setup_config()
	_setup_panel.hide()
	await _build(game, _launch_cfg)


func _build(game: Node, initial: RefCounted) -> void:
	_building = true
	_sync_active(false)
	var china := get_tree().root.find_child("Mod*_china_armor_preview",false,false)
	if is_instance_valid(china):
		var teams := PackedByteArray()
		for team in 2:
			if _armies[team].selected == 2: teams.append(team)
		china.call("set_china_teams",teams,int(_faction.get_script_constant_map().Kind.RED))
		_china_applied = not teams.is_empty()
	var cfg: RefCounted = initial.call("duplicate_config")
	cfg.set_meta(LAB, true)
	await game.call("net_build_match", cfg)
	_building = false


func _toggle_tray() -> void:
	if not _active or _paused:
		return
	_clear_measurement()
	var game := get_tree().current_scene
	var sandbox: Node = game.get("sandbox")
	if sandbox.call("fighting"):
		sandbox.call("show_tray", not sandbox.call("tray_shown"))
		return
	var cfg: Object = game.get("cfg")
	var arena: Node = game.get("arena")
	if not cfg.call("sandbox_placed"):
		if not cfg.call("sandbox_spawn", 0).is_finite() and not cfg.call("sandbox_spawn", 1).is_finite():
			if not sandbox.call("auto_place"):
				return
		else:
			for team in 2:
				if not cfg.call("sandbox_spawn", team).is_finite():
					var near: Vector3 = sandbox.call("_open_near", arena.get("spawns")[team], team)
					if not near.is_finite():
						return
					cfg.call("set_sandbox_spawn", team, near)
		sandbox.call("apply")
		sandbox.call("on_round_spawned")
	sandbox.call("_keep_poses")
	_trial_cfg = game.get("cfg").call("duplicate_config")
	sandbox.call("start")


func _toggle_build() -> void:
	if not _active or _paused:
		return
	_clear_measurement()
	var sandbox: Node = get_tree().current_scene.get("sandbox")
	var build: Node = sandbox.get("build")
	if is_instance_valid(build):
		build.call("show_panel", not build.call("panel_shown"))


func _toggle_pause() -> void:
	if not _active or (get_tree().paused and not _paused):
		return
	_paused = not _paused
	get_tree().paused = _paused


func _measure() -> void:
	if not _active:
		return
	var cancel := _measuring or is_instance_valid(_measure_marks)
	_clear_measurement()
	if cancel:
		return
	var sandbox: Node = get_tree().current_scene.get("sandbox")
	if sandbox.call("fighting"):
		sandbox.call("show_tray", false)
	else:
		sandbox.call("arm", {})
	var build: Node = sandbox.get("build")
	if is_instance_valid(build):
		build.call("show_panel", false)
	_measuring = true
	_distance.text = "Left-click a starting point. Right-click to cancel."
	_distance.show()


func _input(event: InputEvent) -> void:
	if not _active or not _measuring or not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		_clear_measurement()
		get_viewport().set_input_as_handled()
		return
	if event.button_index != MOUSE_BUTTON_LEFT or get_viewport().gui_get_hovered_control() != null:
		return
	var game := get_tree().current_scene
	var sandbox: Node = game.get("sandbox")
	var point: Vector3 = sandbox.call("_ground_at", event.position)
	var half: float = game.get("arena").get("half")
	get_viewport().set_input_as_handled()
	if not point.is_finite() or maxf(absf(point.x), absf(point.z)) > half:
		return
	if not _measure_origin.is_finite():
		_measure_origin = point
		_distance.text = "Left-click an endpoint. Right-click to cancel."
		return
	_measuring = false
	_distance.text = "Horizontal distance %.1f m" % _measure_origin.distance_to(point)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	material.albedo_color = Color("ffdd86")
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for p: Vector3 in [_measure_origin, point]:
		mesh.surface_add_vertex(p + Vector3.UP)
		mesh.surface_add_vertex(p + Vector3.UP * 5.0)
	mesh.surface_add_vertex(_measure_origin + Vector3.UP)
	mesh.surface_add_vertex(point + Vector3.UP)
	mesh.surface_end()
	_measure_marks = MeshInstance3D.new()
	_measure_marks.mesh = mesh
	_measure_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(_measure_marks)


func _clear_measurement() -> void:
	_measuring = false
	_measure_origin = Vector3.INF
	if is_instance_valid(_measure_marks):
		_measure_marks.queue_free()
	_measure_marks = null
	_distance.hide()


func _restore_units() -> void:
	if not _active:
		return
	var game := get_tree().current_scene
	for soldier: Node in game.get("soldiers"):
		_test.call("heal", soldier)
	for hull: Node in game.get("vehicles"):
		_test.call("repair", game, hull)


func _restart(empty: bool) -> void:
	if not _active or _launch_cfg == null:
		return
	var cfg: RefCounted = _trial_cfg if not empty and _trial_cfg != null else _launch_cfg
	if empty:
		cfg = _launch_cfg.call("duplicate_config")
		var battle: RefCounted = _auto.new()
		for team in 2:
			battle.call("set_faction",team,_launch_cfg.get("factions")[team])
			battle.call("clear", team)
		cfg.set("sandbox_armies", battle.get("armies"))
		_launch_cfg = cfg
		_trial_cfg = null
	await _build(get_tree().current_scene, cfg)


func _leave() -> void:
	if not _active:
		return
	_sync_active(false)
	_launch_cfg = null
	_trial_cfg = null
	get_tree().current_scene.call("_quit_to_tester_menu")
