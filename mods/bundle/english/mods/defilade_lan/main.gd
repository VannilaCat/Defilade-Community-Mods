extends Node
## Defilade 联机大厅 MOD。作者：香草的萌物主（VannilaCat）。

enum Room { NONE, HOST, GUEST }

const VERSION := "0.30"
# The bundle builder fills this in for the four-in-one release.
const BUNDLE_VERSION := "2.98"
const ROOM_BUILD := BUNDLE_VERSION + "-state12"
const COMMUNITY_MAP_NAMES := ["Twin Rivers - Community", "Desert Plain - Community", "Snow Village - Community"]
const COMMUNITY_SIZE_NAMES := ["Large", "Extra Large", "Super Large"]
const BUILD := "0.1.212"
const STAMP := "04 Dec 06:23"
const MAP_NAME := "EASTERN FRONT VILLAGE"
const STOCK_NAMES := {
	"TOWNS AND TRENCHES": "Towns And Trenches",
	"SNOW FARMS": "Snow Farms",
	"CITY ASSAULT": "City Assault",
	"FRONTLINE ASSAULT": "Frontline Assault",
	"AUTUMN": "Autumn",
	"MAP GENERATOR": "Map Generator",
	"SOVIET CITY": "Soviet City",
	"INDUSTRIAL TOWN": "Industrial Town",
	"CITY AND WORKS": "City And Works",
	"INFANTRY CITY": "Infantry City",
	"DESERT": "Desert",
	"DESERT RIVER": "Desert River",
	"THE CAPITAL": "The Capital",
	"REALISTIC AUTUMN": "Realistic Autumn"
}
const ORIGINAL_MAPS := {"DESERT": "Desert Towns", "VILLAGES": "Villages", "GRASS": "Countryside", "RIVERS": "Rivers"}
const DEFAULT_PORT := 24650
const SOLO_BATTLE := &"vannilacat_solo_skirmish"
const TEAM_HEADER_ROWS := [0, 2, 3, 4, 5]
const FACTION_LABELS := ["Ukraine", "Russia", "China"]
const TEAM_ACCENTS := [Color("ffc39c"), Color("9cc9fb")]
const COLOUR_LABELS := ["Red", "Orange", "Gold", "Pink", "Tan", "Blue", "Cyan", "Teal", "Violet", "Slate"]
const LobbyState := preload("lobby_state.gd")
const NativeOverlay := preload("native_overlay.gd")
const CentralCity := preload("central_city.gd")
const CorridorField := preload("corridor_field.gd")
const NetTune := preload("net_tune.gd")
const NETWORK_FILES := {
	"res://scripts/core/game.gdc": "f0e2e31bcb582623a7bbddf780fa6dcf",
	"res://scripts/core/match_config.gdc": "5a80ac856874b2a0cf7d56f064e18234",
	"res://scripts/core/net.gdc": "b78bd6e86d30a7fdc5ed6e96e71af165",
	"res://scripts/core/net_game.gdc": "5436850940bb9e159155ad9686b73928",
	"res://scripts/core/player_colour.gdc": "2cebc98be119ba2328b4b68b7e009d58",
	"res://scripts/ui/team_roster.gdc": "849c3ab43b76e9ebe93d14529e631c6f",
}

var _net: Script
var _config: Script
var _map_pick: Script
var _seats: Script
var _colours: Script
var _team_roster: Script
var _china_armor: Node
var _old_picks: Dictionary
var _old_rows: Array
var _match_roster := false
var _map_id := -1
var _original_map_ids := PackedInt32Array()
var _included_fronts := PackedInt32Array()
var _cliff_textures: Array[Texture2D] = []
var _generated_map_id := -1
var _east_towns: Script
var _extra_large_step := -1
var _city_layout := -1
var _grass_style := -1
var _waiting := -1
var _offline := -1
var _rts := -1
var _conquest := -1
var _blue := -1
var _red := -1
var _room := Room.NONE
var _session: Node
var _battle: Node
var _pings: CanvasLayer
var _starting := false
var _join_deadline := 0
var _lobby := LobbyState.new()
var _scan_session: Node
var _scan_retry_at := 0
var _saved_setup := PackedInt32Array()
var _saved_slots := PackedByteArray()
var _saved_factions := PackedByteArray()
var _saved_ai_colours := PackedByteArray()
var _panel: CenterContainer
var _open_btn: Button
var _backdrop: ColorRect
var _theme: Theme
var _connection: PanelContainer
var _local_ip_label: Label
var _seat_cards: Array[PanelContainer] = []
var _map_picker: OptionButton
var _plot_links: OptionButton
var _map_size: OptionButton
var _match_mode: OptionButton
var _tickets: SpinBox
var _supply: SpinBox
var _unit_cap: SpinBox
var _base_spacing: SpinBox
var _base_hp := OptionButton.new()
var _cadence := CheckBox.new()
var _mp_trainer := CheckBox.new()
var _allow_observers := CheckBox.new()
var _trainer_notice := Label.new()
var _supply_limit: OptionButton
var _side_income: Array[SpinBox] = []
var _player_income: OptionButton
var _peace: OptionButton
var _rtt: CheckBox
var _ammo_income: OptionButton
var _victory_rule: OptionButton
var _fire_cap: CheckBox
var _gun_cap: SpinBox
var _rocket_cap: SpinBox
var _missile_cap: SpinBox
var _scout: CheckBox
var _seat_commanders: Array[OptionButton] = []
var _wave_enabled := CheckBox.new()
var _wave_fields: Array[SpinBox] = []
var _wave_bias := OptionButton.new()
var _grace: SpinBox
var _fog: CheckBox
var _settings: VBoxContainer
var _settings_initialized := false
var _rooms: OptionButton
var _address: LineEdit
var _port: SpinBox
var _host_button: Button
var _join_button: Button
var _ready_button: Button
var _start_button: Button
var _leave_button: Button
var _status: Label
var _seating_hint: Label
var _team_headers: Array[HBoxContainer] = []
var _seat_rows: Array[HBoxContainer] = []
var _seat_names: Array[Label] = []
var _seat_labels: Array[Label] = []
var _seat_statuses: Array[Label] = []
var _seat_colours: Array[Label] = []
var _ai_colour_pickers: Array[OptionButton] = []
var _colour_icons: Array[ImageTexture] = []
var _seat_modes: Array[OptionButton] = []
var _seat_factions: Array[OptionButton] = []
var _seat_buttons: Array[Button] = []
var _seat_ai_boxes: Array[HBoxContainer] = []
var _seat_ai_supply: Array[SpinBox] = []
var _seat_ai_units: Array[OptionButton] = []
var _watch_button: Button
var _observer_names: Label
var _waiting_players: Label
var _personal_colour: OptionButton
var _colour_row: HBoxContainer
var _native_overlay := ""
var _east_overlay := ""
var _city_overlay := ""


func _init() -> void:
	var build_script := load("res://scripts/core/build_stamp.gd") as Script
	if build_script == null:
		return
	var build := build_script.get_script_constant_map()
	if build.get("VERSION") != BUILD or build.get("STAMP") != STAMP:
		print("[LAN] This game build is unsupported. Lobby disabled.")
		return
	for filename: String in NETWORK_FILES:
		if FileAccess.get_md5(filename) != NETWORK_FILES[filename]:
			print("[LAN] The game files differ from the supported build. Lobby disabled.")
			return
	var folder := (get_script() as Script).resource_path.get_base_dir()
	_native_overlay = NativeOverlay.mount(folder)
	if not _native_overlay.is_empty():
		_east_overlay = NativeOverlay.mount(folder, true)
		_city_overlay = NativeOverlay.mount(folder, false, true)


func _ready() -> void:
	Engine.set_meta("community_no_empty_yards",true)
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_input(false)
	add_child(NetTune.new())
	add_child(CorridorField.new())
	add_child(preload("objective_markers.gd").new())
	if _native_overlay.is_empty():
		print("[LAN Lobby] Extended seats failed to load.")
		return
	var recovery := load((get_script() as Script).resource_path.get_base_dir().path_join("construction_recovery.gd")) as Script
	add_child(recovery.new())
	var rotation_script := load((get_script() as Script).resource_path.get_base_dir().path_join("construction_rotation.gd")) as Script
	add_child(rotation_script.new())
	var lookout := (load((get_script() as Script).resource_path.get_base_dir().path_join("community_lookout.gd")) as Script).new() as Node
	add_child(lookout)
	Engine.set_meta(&"community_lookout", lookout)
	_net = load("res://scripts/core/net.gd") as Script
	_config = load("res://scripts/core/match_config.gd") as Script
	_map_pick = load("res://scripts/ui/map_pick.gd") as Script
	_seats = load("res://scripts/core/match_seats.gd") as Script
	_colours = load("res://scripts/core/player_colour.gd") as Script
	_team_roster = load("res://scripts/ui/team_roster.gd") as Script
	var faction := load("res://scripts/core/faction.gd") as Script
	if _net == null or _config == null or _map_pick == null or _seats == null or _colours == null or _team_roster == null or faction == null:
		return
	var net_constants := _net.get_script_constant_map()
	var config_constants := _config.get_script_constant_map()
	if not _city_overlay.is_empty():
		_city_layout = int(config_constants.get("Layout", {}).get("CITY", -1))
		_grass_style = int(config_constants.get("Style", {}).get("GRASS", -1))
	var factions: Dictionary = faction.get_script_constant_map().get("Kind", {})
	_waiting = int(net_constants.get("Stage", {}).get("WAITING", -1))
	_offline = int(net_constants.get("Role", {}).get("OFF", -1))
	_rts = int(config_constants.get("Mode", {}).get("RTS", -1))
	_conquest = int(config_constants.get("RtsRules", {}).get("CONQUEST", -1))
	_blue = int(factions.get("BLUE", -1))
	_red = int(factions.get("RED", -1))
	for id: int in range(int(_map_pick.call("count"))):
		if _map_pick.call("name_of", id) == MAP_NAME:
			_map_id = id
			break
	if -1 in [_map_id, _waiting, _offline, _rts, _conquest, _blue, _red]:
		return
	var tester := load("res://scripts/ui/tester_menu.gd") as Script
	var stock_maps: Dictionary = tester.get_script_constant_map().get("Map", {})
	_prepare_cliff_material()
	for key: String in ORIGINAL_MAPS:
		_original_map_ids.append(int(stock_maps.get(key, -1)))
	if not _east_overlay.is_empty():
		_east_towns = load("res://scripts/world/east_towns.gd") as Script
		_generated_map_id = int(stock_maps.get("NEWMAP", -1))
		_extra_large_step = int(_east_towns.get_script_constant_map().get("STEP_XL", -1))
	if not _city_overlay.is_empty():
		get_tree().node_added.connect(_on_node_added)
	_build_panel()
	_lobby.updated.connect(_lobby_changed)
	_panel.visibility_changed.connect(_update_discovery)
	set_process_input(true)
	set_process(true)
	print("[LAN Lobby] Press F10 or click the on-screen button in the main menu.")


func _on_node_added(node: Node) -> void:
	if node is CanvasLayer and node.get_script() != null and node.get_script().resource_path == "res://scripts/ui/tester_menu.gd":
		_add_custom_maps.call_deferred(node)


func _prepare_cliff_material() -> void:
	# The demo omits these textures. Publish complete images before the terrain loader can request them.
	var stone := FastNoiseLite.new()
	stone.frequency = 0.04
	var height: Image
	for normal: bool in [false, true]:
		var path := "res://Assets/Terrain/Desert/cliffs/rock_face_03_%s_2k.jpg" % ("nor_gl" if normal else "diff")
		if ResourceLoader.exists(path):
			continue
		if height == null:
			height = stone.get_seamless_image(256, 256)
		var pixels := height.duplicate() as Image
		if normal:
			pixels.bump_map_to_normal_map(8.0)
		else:
			pixels.convert(Image.FORMAT_RGB8)
			var dark := Color("81705c")
			var light := Color("c8b497")
			for y in pixels.get_height():
				for x in pixels.get_width():
					pixels.set_pixel(x, y, dark.lerp(light, pixels.get_pixel(x, y).r))
		pixels.generate_mipmaps()
		var texture := ImageTexture.create_from_image(pixels)
		texture.take_over_path(path)
		_cliff_textures.append(texture)


const SOLO_MAP := &"community_skirmish_selection"
const SOLO_NAMES := ["Twin Rivers - Community", "Desert Plain - Community", "Snow Village - Community", "Steel Corridor 21:9 - Community", "Central City - Community"]
const SOLO_NOTES := ["River crossings and factory towns", "Open dunes and scattered towns", "Snow-covered woods and villages", "A long east-west industrial strip", "Downtown blocks around a plaza"]
const SOLO_SIZES := [3,2,2,1,2]
const SOLO_DISTANCE := [["1.18 km","1.58 km","2.24 km"],["0.90 km","1.40 km"],["0.90 km","1.40 km"],["1188 × 508 m"],["3 capture points","5 capture points"]]

func _add_custom_maps(menu: CanvasLayer) -> void:
	if not is_instance_valid(menu) or not _city_available() or menu.has_meta("solo_rows"):
		return
	var page := menu.get("_maps_page") as VBoxContainer
	var stock_size := menu.get("_size_btn") as Button
	if page == null or stock_size == null:
		return
	var pair: HBoxContainer
	for item in page.get_children():
		if item is HBoxContainer and item.get_child_count()==2 and item.get_child(0) is VBoxContainer:
			pair = item
			break
	if pair == null:
		return
	var home := menu.get("_main_page") as VBoxContainer
	menu.call("_make_button",home,"LAN Lobby (F10)",_toggle_lobby)
	home.move_child(home.get_child(-1),mini(2,home.get_child_count()-1))
	var style := load("res://scripts/ui/menu_style.gd") as Script
	var defs := (menu.get_script() as Script).get_script_constant_map()
	var rows: Array[Button]=[]
	var community := VBoxContainer.new()
	community.add_theme_constant_override("separation",2)
	pair.add_child(community)
	for i in SOLO_NAMES.size():
		var group := VBoxContainer.new()
		group.add_theme_constant_override("separation",0)
		community.add_child(group)
		menu.call("_make_button",group,SOLO_NAMES[i],_select_solo.bind(menu,i),true)
		var btn := group.get_child(0) as Button
		rows.append(btn)
		_solo_preview(menu,btn,i)
		var note: Label = style.call("note",SOLO_NOTES[i],menu.get("DIM"),float(defs.ROW_W))
		group.add_child(menu.call("_indent",note))
	menu.set_meta("solo_rows",rows)
	var holder := stock_size.get_parent()
	var choice: Button=menu.call("_option",holder,"Map size","",_cycle_solo.bind(menu))
	holder.move_child(choice,stock_size.get_index()+1)
	choice.hide()
	menu.set_meta("solo_size_row",choice)
	menu.get("_root").resized.connect(_fit_solo.bind(menu))
	page.visibility_changed.connect(_reset_solo.bind(menu))
	menu.connect(&"play_pressed",_solo_play.bind(menu))
	# _make_button registers controls on the current page as well.
	var active: Array = menu.get("_buttons")
	active.assign(menu.call("_collect_buttons",menu.call("_current_page")))

func _solo_preview(menu: CanvasLayer, button: Button, id: int) -> void:
	var shader := menu.get("_map_shader") as Shader
	if shader == null:
		return
	# Original terrain strips, framed by the same vignette as stock rows.
	var img := Image.create(200,24,false,Image.FORMAT_RGB8)
	var ground: Color = [Color("7d966c"),Color("d3b375"),Color("d7dfe2"),Color("6d735c"),Color("929594")][id]
	for x in 200:
		for y in 24:
			var ink := ground.darkened(0.10+0.09*sin(x*0.22+y*0.7))
			var track := y+sin(x*0.11)*3.0
			if id==0 and (absf(track-6.0)<1.7 or absf(track-18.0)<1.7):
				ink=Color("376882")
			elif id==3 and (y<5 or y>18):
				ink=Color("252d32")
			elif (x+id*3)%13<7 and y%8<5 and (id==4 or (x/13+y/8)%3==0):
				ink=ground.darkened(0.52)
			img.set_pixel(x,y,ink)
	var pic := TextureRect.new()
	pic.texture=ImageTexture.create_from_image(img)
	pic.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pic.show_behind_parent=true
	pic.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	pic.material=mat
	pic.resized.connect(func():mat.set_shader_parameter("rect",pic.size))
	button.add_child(pic)

func _fit_solo(menu: CanvasLayer) -> void:
	var page := menu.get("_maps_page") as Control
	if not page.is_visible_in_tree():
		return
	var root := menu.get("_root") as Control
	var extent := page.get_combined_minimum_size()
	var room := root.size-page.position-Vector2(36.0,64.0)
	var ratio := clampf(minf(room.x/maxf(1.0,extent.x),room.y/maxf(1.0,extent.y)),0.1,1.0)
	page.scale=Vector2.ONE*ratio
	menu.call("_slab_to",minf(root.size.x,page.position.x+extent.x*ratio+190.0))

func _reset_solo(menu: CanvasLayer) -> void:
	if not (menu.get("_maps_page") as Control).is_visible_in_tree():
		return
	_fit_solo.call_deferred(menu)
	menu.remove_meta(SOLO_MAP)
	(menu.get("_size_btn") as Button).show()
	(menu.get_meta("solo_size_row") as Button).hide()

func _select_solo(menu: CanvasLayer, id: int) -> void:
	if int(_net.get("role"))!=_offline:
		return
	menu.set_meta(SOLO_MAP,Vector2i(id,0))
	(menu.get("_size_btn") as Button).hide()
	(menu.get_meta("solo_size_row") as Button).show()
	menu.call("_gen_next","")
	_show_solo_size(menu)

func _cycle_solo(menu: CanvasLayer) -> void:
	var pick: Vector2i=menu.get_meta(SOLO_MAP)
	pick.y=(pick.y+1)%int(SOLO_SIZES[pick.x])
	menu.set_meta(SOLO_MAP,pick)
	_show_solo_size(menu)

func _show_solo_size(menu: CanvasLayer) -> void:
	var pick: Vector2i=menu.get_meta(SOLO_MAP)
	var option := menu.get_meta("solo_size_row") as Button
	var label: String=COMMUNITY_SIZE_NAMES[pick.y] if pick.x!=3 else COMMUNITY_SIZE_NAMES[1]
	var style := load("res://scripts/ui/menu_style.gd") as Script
	style.call("set_value",option,label)
	option.disabled=SOLO_SIZES[pick.x]==1
	(menu.get("_size_note") as Label).text=SOLO_NAMES[pick.x]+" · "+SOLO_DISTANCE[pick.x][pick.y]

func _solo_play(_map: int, menu: CanvasLayer) -> void:
	var game := get_tree().current_scene
	if game==null:
		return
	game.remove_meta(SOLO_MAP)
	if int(_net.get("role"))==_offline and menu.has_meta(SOLO_MAP):
		var pick: Vector2i=menu.get_meta(SOLO_MAP)
		game.set_meta(SOLO_MAP,_configure_solo.bind(pick))

# The demo creates a new config after closing the side page. Supply only
# the chosen community terrain at that point, keeping all original rules.
func _configure_solo(cfg: Object, pick: Vector2i) -> String:
	get_tree().current_scene.call_deferred("remove_meta",SOLO_MAP)
	CentralCity.reset_corridor()
	if pick.x==3:
		CentralCity.configure_corridor(cfg,true,_city_layout,_grass_style,2)
	elif pick.x==4:
		CentralCity.configure(cfg,pick.y==1,_city_layout,_grass_style)
	else:
		CentralCity.configure_community(cfg,pick.x,pick.y)
	return String(cfg.get("mapgen"))


func _available_map(id: int) -> bool:
	return CentralCity.stock_open(id) and _map_pick.call("offered",id) and _map_pick.call("plays",_rts,id)


func _make_box(bg: Color, border: Color, radius: int = 6, border_w: int = 1, pad_h: int = 10, pad_v: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _style_button(btn: Button, bg: Color, hover: Color, border: Color, font_col: Color = Color(0.95, 0.96, 0.98)) -> void:
	btn.add_theme_stylebox_override("normal", _make_box(bg, border, 6, 1, 14, 7))
	btn.add_theme_stylebox_override("hover", _make_box(hover, border.lightened(0.25), 6, 1, 14, 7))
	btn.add_theme_stylebox_override("pressed", _make_box(bg.darkened(0.22), border, 6, 1, 14, 7))
	btn.add_theme_stylebox_override("disabled", _make_box(Color(0.14, 0.16, 0.19, 0.55), Color(0.24, 0.27, 0.31, 0.45), 6, 1, 14, 7))
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", font_col)
	btn.add_theme_color_override("font_disabled_color", Color(0.50, 0.54, 0.58))


func _build_lobby_theme() -> Theme:
	var t := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Segoe UI", "SimHei", "Noto Sans CJK SC"])
	t.default_font = font
	t.default_font_size = 14
	t.set_color("font_color", "Label", Color(0.90, 0.92, 0.95))
	# Buttons & OptionButtons
	var btn_norm := _make_box(Color(0.16, 0.19, 0.24), Color(0.32, 0.38, 0.46), 6, 1, 12, 6)
	var btn_hov := _make_box(Color(0.22, 0.27, 0.34), Color(0.76, 0.63, 0.35), 6, 1, 12, 6)
	var btn_prs := _make_box(Color(0.12, 0.15, 0.19), Color(0.76, 0.63, 0.35), 6, 1, 12, 6)
	var btn_dis := _make_box(Color(0.12, 0.14, 0.17, 0.65), Color(0.22, 0.25, 0.30, 0.5), 6, 1, 12, 6)
	for cls_name: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", cls_name, btn_norm)
		t.set_stylebox("hover", cls_name, btn_hov)
		t.set_stylebox("pressed", cls_name, btn_prs)
		t.set_stylebox("disabled", cls_name, btn_dis)
		t.set_stylebox("focus", cls_name, btn_hov)
		t.set_color("font_color", cls_name, Color(0.92, 0.94, 0.97))
		t.set_color("font_hover_color", cls_name, Color.WHITE)
		t.set_color("font_disabled_color", cls_name, Color(0.48, 0.52, 0.58))
	# LineEdit
	var inp_norm := _make_box(Color(0.06, 0.075, 0.095), Color(0.28, 0.34, 0.42), 6, 1, 10, 6)
	var inp_foc := _make_box(Color(0.07, 0.09, 0.115), Color(0.78, 0.66, 0.38), 6, 1, 10, 6)
	t.set_stylebox("normal", "LineEdit", inp_norm)
	t.set_stylebox("focus", "LineEdit", inp_foc)
	t.set_stylebox("read_only", "LineEdit", _make_box(Color(0.09, 0.105, 0.13, 0.7), Color(0.22, 0.26, 0.31), 6, 1, 10, 6))
	t.set_color("font_color", "LineEdit", Color(0.94, 0.96, 0.98))
	t.set_color("font_placeholder_color", "LineEdit", Color(0.50, 0.56, 0.63))
	# TabContainer
	var tab_panel := _make_box(Color(0.10, 0.12, 0.145, 0.95), Color(0.24, 0.29, 0.36, 0.9), 8, 1, 12, 10)
	var tab_sel := _make_box(Color(0.14, 0.17, 0.21), Color(0.78, 0.65, 0.36), 6, 0, 18, 7)
	tab_sel.border_width_top = 2
	tab_sel.corner_radius_bottom_left = 0
	tab_sel.corner_radius_bottom_right = 0
	var tab_unsel := _make_box(Color(0.08, 0.095, 0.12, 0.85), Color(0.18, 0.22, 0.27), 6, 0, 16, 7)
	tab_unsel.corner_radius_bottom_left = 0
	tab_unsel.corner_radius_bottom_right = 0
	var tab_hov := _make_box(Color(0.12, 0.145, 0.185), Color(0.35, 0.40, 0.48), 6, 0, 16, 7)
	tab_hov.corner_radius_bottom_left = 0
	tab_hov.corner_radius_bottom_right = 0
	t.set_stylebox("panel", "TabContainer", tab_panel)
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)
	t.set_stylebox("tab_unselected", "TabContainer", tab_unsel)
	t.set_stylebox("tab_hovered", "TabContainer", tab_hov)
	t.set_color("font_selected_color", "TabContainer", Color(0.96, 0.86, 0.56))
	t.set_color("font_unselected_color", "TabContainer", Color(0.64, 0.69, 0.76))
	t.set_color("font_hovered_color", "TabContainer", Color(0.88, 0.91, 0.95))
	# PopupMenu
	var pop_bg := _make_box(Color(0.09, 0.11, 0.135, 0.98), Color(0.55, 0.47, 0.28), 6, 1, 6, 6)
	var pop_hov := _make_box(Color(0.20, 0.25, 0.32), Color(0.76, 0.63, 0.35), 4, 0, 6, 4)
	t.set_stylebox("panel", "PopupMenu", pop_bg)
	t.set_stylebox("hover", "PopupMenu", pop_hov)
	t.set_color("font_color", "PopupMenu", Color(0.92, 0.94, 0.97))
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	return t


func _card(parent: Control, heading: String = "") -> VBoxContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _make_box(Color(0.115, 0.135, 0.165, 0.92), Color(0.23, 0.28, 0.34, 0.85), 8, 1, 12, 10))
	parent.add_child(box)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 7)
	box.add_child(inner)
	if not heading.is_empty():
		var h := Label.new()
		h.text = heading
		h.add_theme_font_size_override("font_size", 13)
		h.add_theme_color_override("font_color", Color(0.82, 0.71, 0.44))
		inner.add_child(h)
	return inner


func _detect_local_ipv4() -> String:
	var addrs: PackedStringArray = IP.get_local_addresses()
	var vpn_best := ""
	var lan_best := ""
	var fallback_172 := ""
	for a: String in addrs:
		if a.contains(":") or a.begins_with("127.") or a.begins_with("169.254.") or not a.is_valid_ip_address():
			continue
		if a.begins_with("26.") or a.begins_with("100.") or a.begins_with("10."):
			if vpn_best.is_empty():
				vpn_best = a
		elif a.begins_with("192.168."):
			if lan_best.is_empty():
				lan_best = a
		elif a.begins_with("172."):
			if fallback_172.is_empty():
				fallback_172 = a
		elif lan_best.is_empty():
			lan_best = a
	if not vpn_best.is_empty():
		return vpn_best
	if not lan_best.is_empty():
		return lan_best
	return fallback_172 if not fallback_172.is_empty() else "127.0.0.1"


func _copy_local_address() -> void:
	var ip := _detect_local_ipv4()
	var full := "%s:%d" % [ip, int(_port.value)]
	DisplayServer.clipboard_set(full)
	_status.text = "Copied local LAN address: %s" % full


func _build_panel() -> void:
	_theme = _build_lobby_theme()
	var layer := CanvasLayer.new()
	layer.layer = 108
	add_child(layer)
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.02, 0.03, 0.045, 0.62)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.hide()
	layer.add_child(_backdrop)
	_panel = CenterContainer.new()
	_panel.theme = _theme
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.visibility_changed.connect(func(): _backdrop.visible = _panel.visible)
	_open_btn = Button.new()
	_open_btn.theme = _theme
	_open_btn.text = "LAN Lobby (F10)"
	_open_btn.tooltip_text = "Toggle LAN Lobby (F10 or Ctrl+L)"
	_open_btn.focus_mode = Control.FOCUS_NONE
	_open_btn.add_theme_font_size_override("font_size", 14)
	_style_button(_open_btn, Color(0.11, 0.14, 0.18, 0.90), Color(0.19, 0.24, 0.31, 0.96), Color(0.84, 0.70, 0.36), Color(0.98, 0.91, 0.68))
	_open_btn.anchor_left = 1.0
	_open_btn.anchor_right = 1.0
	_open_btn.anchor_top = 0.0
	_open_btn.anchor_bottom = 0.0
	_open_btn.offset_left = -156.0
	_open_btn.offset_top = 14.0
	_open_btn.offset_right = -16.0
	_open_btn.offset_bottom = 46.0
	_open_btn.pressed.connect(_toggle_lobby)
	_open_btn.hide()
	layer.add_child(_open_btn)
	var frame := PanelContainer.new()
	var frame_sb := _make_box(Color(0.078, 0.092, 0.112, 0.97), Color(0.76, 0.63, 0.35, 0.90), 10, 2, 20, 16)
	frame_sb.shadow_size = 24
	frame_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.68)
	frame.add_theme_stylebox_override("panel", frame_sb)
	_panel.add_child(frame)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 660
	column.add_theme_constant_override("separation", 10)
	frame.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	column.add_child(header)
	var title := Label.new()
	title.text = "LAN Lobby v%s" % VERSION if BUNDLE_VERSION.is_empty() else "LAN Lobby · Mod Pack v%s" % BUNDLE_VERSION
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.56))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_trainer_notice.text = "Multiplayer cheats enabled"
	_trainer_notice.add_theme_color_override("font_color", Color(1.0, 0.79, 0.32))
	header.add_child(_trainer_notice)
	_trainer_notice.hide()
	var proto_badge := PanelContainer.new()
	proto_badge.add_theme_stylebox_override("panel", _make_box(Color(0.14, 0.17, 0.22), Color(0.42, 0.49, 0.58), 12, 1, 10, 3))
	var proto_lbl := Label.new()
	proto_lbl.text = "Lobby v%s" % VERSION
	proto_lbl.add_theme_font_size_override("font_size", 12)
	proto_lbl.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90))
	proto_badge.add_child(proto_lbl)
	header.add_child(proto_badge)
	var hide_btn := _button(header, "Hide (F10)", _panel.hide)
	_style_button(hide_btn, Color(0.15, 0.18, 0.22), Color(0.23, 0.27, 0.33), Color(0.34, 0.40, 0.48))
	var codex := _button(header, "Vehicle Codex", _open_vehicle_codex)
	_style_button(codex, Color(0.42, 0.31, 0.12), Color(0.56, 0.42, 0.16), Color(0.85, 0.69, 0.34))

	_connection = PanelContainer.new()
	_connection.add_theme_stylebox_override("panel", _make_box(Color(0.11, 0.132, 0.162, 0.94), Color(0.25, 0.30, 0.38, 0.9), 8, 1, 14, 11))
	column.add_child(_connection)
	var conn_box := VBoxContainer.new()
	conn_box.add_theme_constant_override("separation", 8)
	_connection.add_child(conn_box)
	var conn_top := HBoxContainer.new()
	conn_top.add_theme_constant_override("separation", 8)
	conn_box.add_child(conn_top)
	var hint := Label.new()
	hint.text = "Supports LAN & virtual LAN tools (UU, Radmin VPN, ZeroTier, Tailscale, Hamachi, etc.)"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.66, 0.73, 0.82))
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	conn_top.add_child(hint)
	_local_ip_label = Label.new()
	_local_ip_label.text = "Local " + _detect_local_ipv4()
	_local_ip_label.add_theme_font_size_override("font_size", 12)
	_local_ip_label.add_theme_color_override("font_color", Color(0.56, 0.86, 0.72))
	conn_top.add_child(_local_ip_label)
	var copy_btn := _button(conn_top, "Copy IP", _copy_local_address)
	copy_btn.add_theme_font_size_override("font_size", 12)
	_style_button(copy_btn, Color(0.14, 0.22, 0.20), Color(0.19, 0.31, 0.27), Color(0.32, 0.58, 0.48), Color(0.78, 0.96, 0.88))

	_rooms = OptionButton.new()
	_rooms.fit_to_longest_item = false
	_rooms.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	conn_box.add_child(_rooms)
	_refresh_discovery()
	var endpoint := HBoxContainer.new()
	endpoint.add_theme_constant_override("separation", 8)
	conn_box.add_child(endpoint)
	_address = LineEdit.new()
	_address.placeholder_text = "Host's LAN IPv4 if discovery fails"
	_address.max_length = 21
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	endpoint.add_child(_address)
	_port = SpinBox.new()
	_port.min_value = 1024
	_port.max_value = 65535
	_port.value = DEFAULT_PORT
	_port.custom_minimum_size.x = 104
	_port.tooltip_text = "UDP port for direct connections"
	endpoint.add_child(_port)
	var connect_actions := HBoxContainer.new()
	connect_actions.add_theme_constant_override("separation", 10)
	conn_box.add_child(connect_actions)
	_host_button = _button(connect_actions, "Host Room", _host)
	_host_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_host_button, Color(0.48, 0.37, 0.14), Color(0.60, 0.47, 0.19), Color(0.84, 0.70, 0.36), Color(1.0, 0.97, 0.86))
	_join_button = _button(connect_actions, "Join Room", _join)
	_join_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_join_button, Color(0.16, 0.30, 0.44), Color(0.22, 0.40, 0.58), Color(0.40, 0.64, 0.86), Color(0.92, 0.97, 1.0))

	var status_bar := PanelContainer.new()
	var st_sb := _make_box(Color(0.095, 0.115, 0.145, 0.95), Color(0.76, 0.63, 0.35, 0.85), 6, 0, 12, 7)
	st_sb.border_width_left = 3
	status_bar.add_theme_stylebox_override("panel", st_sb)
	column.add_child(status_bar)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color(0.86, 0.90, 0.95))
	_status.text = "Default: two players versus two AI."
	status_bar.add_child(_status)

	var tabs := TabContainer.new()
	var resize_tabs := func():
		var viewport_size := get_viewport().get_visible_rect().size
		column.custom_minimum_size.x = clampf(viewport_size.x - 40.0, 740.0, 990.0)
		tabs.custom_minimum_size.y = clampf(viewport_size.y - (356.0 if _connection.visible else 246.0), 185.0, 480.0)
	get_viewport().size_changed.connect(resize_tabs)
	_connection.visibility_changed.connect(resize_tabs)
	resize_tabs.call()
	column.add_child(tabs)
	var seat_scroll := ScrollContainer.new()
	seat_scroll.name = "Seats"
	seat_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(seat_scroll)
	var seats_panel := VBoxContainer.new()
	seats_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seats_panel.add_theme_constant_override("separation", 6)
	seat_scroll.add_child(seats_panel)
	_build_seats(seats_panel)
	var settings_scroll := ScrollContainer.new()
	settings_scroll.name = "Match Settings"
	settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(settings_scroll)
	_settings = VBoxContainer.new()
	_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings.add_theme_constant_override("separation", 10)
	settings_scroll.add_child(_settings)
	var basic_card := _card(_settings, "Battlefield & Mode")
	_allow_observers.button_pressed = true
	_row(basic_card, "Allow Spectators", _allow_observers)
	_allow_observers.toggled.connect(func(_on: bool): _setup_changed())
	var econ_card := _card(_settings, "Economy & Unit Limits")
	var fire_card := _card(_settings, "Indirect Fire & Special Rules")
	_match_mode = OptionButton.new()
	_match_mode.add_item("2v2 · Teams")
	_match_mode.add_item("4-player free-for-all")
	_match_mode.add_item("3v3 · Teams")
	_match_mode.add_item("4v4 · Teams")
	_match_mode.add_item("5v5 · Teams")
	_match_mode.add_item("6-player free-for-all")
	_match_mode.add_item("8-player free-for-all")
	_match_mode.select(0)
	_row(basic_card, "Match Mode", _match_mode)
	_match_mode.item_selected.connect(_mode_selected)
	_map_picker = OptionButton.new()
	if _available_map(_map_id):
		_map_picker.add_item("Eastern Front Village",LobbyState.Map.VILLAGE)
	_map_picker.add_item("Central City - Community",LobbyState.Map.CENTRAL_CITY)
	_map_picker.set_item_disabled(_map_picker.item_count-1,not _city_available())
	for index in _original_map_ids.size():
		if _available_map(_original_map_ids[index]):
			_map_picker.add_item(str(ORIGINAL_MAPS.values()[index]),LobbyState.Map.DESERT_TOWNS+index)
	_map_picker.add_item("Steel Corridor 21:9 - Community",LobbyState.Map.CORRIDOR)
	_map_picker.set_item_disabled(_map_picker.item_count-1,not _city_available())
	for preset in COMMUNITY_MAP_NAMES.size():
		_map_picker.add_item(COMMUNITY_MAP_NAMES[preset], LobbyState.Map.TWIN + preset)
	_map_picker.add_item("Small Plots - Community",LobbyState.Map.SMALL_PLOTS)
	_map_picker.select(0)
	_row(basic_card, "Map", _map_picker)
	_map_picker.item_selected.connect(_map_selected)
	_plot_links = OptionButton.new()
	_plot_links.add_item("Wide causeways (32 m)")
	_plot_links.add_item("Islands only")
	_plot_links.item_selected.connect(func(_id: int): _setup_changed())
	_plot_links.tooltip_text = "4/6/8 seats, FFA or teams. Automatic island supply. Hold the center for double income."
	_row(basic_card,"Access",_plot_links)
	_map_size = OptionButton.new()
	_set_map_sizes(LobbyState.LARGE)
	_row(basic_card, "Map Size", _map_size)
	_fog = CheckBox.new()
	_fog.text = "On"
	_fog.button_pressed = true
	_row(basic_card, "Fog of War", _fog)
	_tickets = _spin(econ_card, "Starting Tickets per Team", LobbyState.MIN_TICKETS, LobbyState.MAX_TICKETS, 300)
	_tickets.tooltip_text = "In PvP, the trailing side gets extra supply income equal to the ticket deficit divided by the leader’s tickets, capped at +50%."
	_victory_rule = OptionButton.new()
	_victory_rule.add_item("Victory tickets", 0)
	_victory_rule.add_item("Base elimination", 1)
	_victory_rule.tooltip_text = "Win by destroying or capturing all enemy command bases and forward bases. Outposts do not count."
	_row(basic_card, "Victory condition", _victory_rule)
	_victory_rule.item_selected.connect(func(_index: int): _setup_changed())
	_supply = _spin(econ_card, "Starting Supply", 0, 20000, 840)
	_player_income = OptionButton.new()
	for pct: int in LobbyState.PLAYER_INCOMES:
		_player_income.add_item(str(pct / 100.0) + "×", pct)
	_player_income.select(_player_income.get_item_index(100))
	_row(econ_card, "Player supply delivery multiplier", _player_income)
	_player_income.item_selected.connect(func(_index: int): _setup_changed())
	_ammo_income = OptionButton.new()
	for pct: int in LobbyState.AMMO_INCOMES:
		_ammo_income.add_item("%.1f×" % (pct / 100.0), pct)
	_ammo_income.select(0)
	_row(econ_card, "Ammo crate delivery multiplier", _ammo_income)
	_ammo_income.item_selected.connect(func(_index: int): _setup_changed())
	for label: String in ["Warm side supply income", "Cool side supply income"]:
		var income := _spin(econ_card, label, 0, LobbyState.TEAM_INCOME_MAX, LobbyState.TEAM_INCOME_DEFAULT)
		income.step = 25
		income.suffix = "%"
		income.tooltip_text = "Supply delivery multiplier for two-sided modes. The per-seat cap still applies."
		income.value_changed.connect(func(_value: float): _setup_changed())
		_side_income.append(income)
	_unit_cap = _spin(econ_card, "Manpower Cap per Seat", LobbyState.MIN_UNIT_CAP, LobbyState.MAX_UNIT_CAP, LobbyState.DEFAULT_UNIT_CAP)
	_unit_cap.tooltip_text = "Each player or AI seat has a separate cap, including deployed and queued troops."
	_base_spacing = _spin(econ_card, "FOB Spacing", LobbyState.BASE_SPACING_MIN, LobbyState.BASE_SPACING_MAX, LobbyState.BASE_SPACING_DEFAULT)
	_base_spacing.step = 5
	for multiplier: int in LobbyState.BASE_HP_CHOICES:
		_base_hp.add_item("×%d" % multiplier, multiplier)
	_base_hp.select(_base_hp.get_item_index(10))
	_row(econ_card, "Starting base HP multiplier", _base_hp)
	_base_hp.item_selected.connect(func(_i: int): _setup_changed())
	_cadence.text = "On"
	_cadence.tooltip_text = "Use 20 Hz physics and at most one step per frame for this room. Intended for severe combat frame drops. Each physics step represents 50 ms and may affect fast-moving units."
	_row(econ_card, "Large-battle simulation (experimental)", _cadence)
	_cadence.toggled.connect(func(_on: bool): _setup_changed())
	_mp_trainer.text = "On"
	_row(econ_card, "Multiplayer trainer (F8)", _mp_trainer)
	_mp_trainer.toggled.connect(func(_on: bool):
		_trainer_notice.visible = _mp_trainer.button_pressed
		_setup_changed())
	_base_spacing.suffix = "%"
	_base_spacing.tooltip_text = "Relative to the stock minimum distance between forward bases."
	_supply_limit = OptionButton.new()
	for cap: int in LobbyState.SUPPLY_LIMITS:
		_supply_limit.add_item("Stock" if cap == 0 else str(cap), cap)
	_supply_limit.select(_supply_limit.get_item_index(LobbyState.SUPPLY_LIMIT_DEFAULT))
	_supply_limit.tooltip_text = "Maximum supply earned from truck deliveries per seat over 60 seconds."
	_row(econ_card, "Supply Cap per Seat / Min", _supply_limit)
	_supply_limit.item_selected.connect(func(_index: int): _setup_changed())
	_fire_cap = CheckBox.new()
	_row(fire_card, "Limit indirect fire per seat", _fire_cap)
	_gun_cap = _spin(fire_card, "Howitzer limit", 0, LobbyState.MAX_FIRE_CAP, 3)
	_rocket_cap = _spin(fire_card, "Rocket artillery limit", 0, LobbyState.MAX_FIRE_CAP, 2)
	_missile_cap = _spin(fire_card, "Tactical missile vehicle limit", 0, LobbyState.MAX_FIRE_CAP, 1)
	_scout = CheckBox.new()
	_row(fire_card, "Starting scout jeep for human players", _scout)
	_grace = _spin(fire_card, "Preparation Time (min)", 0, 30, 0)
	_grace.step = 0.5
	_peace = OptionButton.new()
	for minutes in [0,1,2,3,5]:
		_peace.add_item(str(minutes),minutes)
	_row(fire_card, "FFA peace (min)", _peace)
	_peace.item_selected.connect(func(_i: int): _setup_changed())
	_rtt = CheckBox.new()
	_rtt.button_pressed = true
	_row(fire_card, "Dynamic RTT fog", _rtt)
	_rtt.toggled.connect(func(_on: bool): _setup_changed())
	_map_size.item_selected.connect(func(_id: int): _setup_changed())
	for field: SpinBox in [_tickets, _supply, _grace, _unit_cap, _base_spacing, _gun_cap, _rocket_cap, _missile_cap]:
		field.value_changed.connect(func(_value: float): _setup_changed())
	_fog.toggled.connect(func(_on: bool): _setup_changed())
	_fire_cap.toggled.connect(func(_on: bool): _setup_changed())
	_scout.toggled.connect(func(_on: bool): _setup_changed())

	var wave_card := _card(_settings, "Co-op PvE enemy waves")
	_row(wave_card, "Enable enemy waves", _wave_enabled)
	for field: Array in LobbyState.PVE_FIELDS:
		var spin := _spin(wave_card, str(field[0]), field[1], field[2], field[3])
		spin.step = field[4]
		_wave_fields.append(spin)
		spin.value_changed.connect(func(_value: float): _setup_changed())
	for label: String in ["Standard", "Armour focus", "Elite combined arms"]:
		_wave_bias.add_item(label)
	_row(wave_card, "Enemy procurement preference", _wave_bias)
	_wave_enabled.toggled.connect(func(_on: bool): _setup_changed())
	_wave_bias.item_selected.connect(func(_i: int): _setup_changed())
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 10)
	column.add_child(actions)
	var ping_hint := Label.new()
	ping_hint.text = "Tactical ping in battle: Ctrl + middle-click"
	ping_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(ping_hint)
	_ready_button = _button(actions, "Ready", _toggle_ready)
	_style_button(_ready_button, Color(0.16, 0.30, 0.44), Color(0.22, 0.40, 0.58), Color(0.40, 0.64, 0.86))
	_start_button = _button(actions, "Start Match", _start)
	_style_button(_start_button, Color(0.16, 0.42, 0.26), Color(0.21, 0.54, 0.34), Color(0.40, 0.78, 0.52), Color(0.94, 1.0, 0.95))
	_leave_button = _button(actions, "Leave Room", _leave)
	_style_button(_leave_button, Color(0.32, 0.14, 0.14), Color(0.46, 0.19, 0.19), Color(0.68, 0.32, 0.32), Color(1.0, 0.88, 0.88))
	var credits := VBoxContainer.new()
	credits.add_theme_constant_override("separation", 3)
	column.add_child(credits)
	var author_row := HBoxContainer.new()
	author_row.add_theme_constant_override("separation", 10)
	credits.add_child(author_row)
	var author := Label.new()
	author.text = "Mod author: VannilaCat"
	author_row.add_child(author)
	const PROFILE_URL := "https://space.bilibili.com/184383277"
	var profile := LinkButton.new()
	profile.text = "Bilibili profile"
	profile.tooltip_text = PROFILE_URL
	profile.pressed.connect(func() -> void: OS.shell_open(PROFILE_URL))
	author_row.add_child(profile)
	var rights := Label.new()
	rights.text = "The original game belongs to its creators. Community mod source is included and free for non-commercial use. Third-party assets belong to their respective owners."
	rights.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rights.add_theme_font_size_override("font_size", 12)
	rights.add_theme_color_override("font_color", Color(0.66, 0.71, 0.77))
	credits.add_child(rights)
	const REPOSITORY_URL := "https://github.com/VannilaCat/Defilade-Community-Mods"
	var repo := LinkButton.new()
	repo.text = "Community mod pack source · GitHub repository"
	repo.tooltip_text = REPOSITORY_URL
	repo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	repo.pressed.connect(func() -> void: OS.shell_open(REPOSITORY_URL))
	credits.add_child(repo)
	var mod_path := (get_script() as Script).resource_path.get_base_dir()
	var battle_script := load(mod_path.path_join("battle.gd")) as Script
	if battle_script != null:
		_battle = battle_script.new() as Node
		add_child(_battle)
	_pings = preload("battle_pings.gd").new()
	add_child(_pings)
	_refresh()
	_panel.hide()


func _open_vehicle_codex() -> void:
	var opener: Callable = Engine.get_meta(&"community_vehicle_codex_open", Callable())
	if opener.is_valid():
		opener.call()
	else:
		_status.text = "The vehicle codex is not installed yet."


func _build_seats(panel: VBoxContainer) -> void:
	for i in COLOUR_LABELS.size():
		var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		image.fill(LobbyState.PALETTE[i])
		_colour_icons.append(ImageTexture.create_from_image(image))
	_seating_hint = Label.new()
	_seating_hint.add_theme_font_size_override("font_size", 12)
	_seating_hint.add_theme_color_override("font_color", Color(0.65, 0.71, 0.78))
	panel.add_child(_seating_hint)
	for i in LobbyState.MAX_PLAYERS:
		if i in TEAM_HEADER_ROWS:
			var header := HBoxContainer.new()
			header.add_theme_constant_override("separation", 8)
			var team_title := Label.new()
			team_title.text = "Team A · Warm Colours" if i == 0 else "Team B · Cool Colours"
			team_title.add_theme_font_size_override("font_size", 13)
			team_title.add_theme_color_override("font_color", TEAM_ACCENTS[int(i != 0)])
			header.add_child(team_title)
			var line := HSeparator.new()
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			header.add_child(line)
			panel.add_child(header)
			_team_headers.append(header)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_box(Color(0.125, 0.148, 0.18, 0.86), Color(0.22, 0.26, 0.33, 0.7), 6, 1, 10, 5))
		panel.add_child(card)
		_seat_cards.append(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		_seat_rows.append(row)
		var slot := Label.new()
		slot.custom_minimum_size.x = 58
		row.add_child(slot)
		_seat_labels.append(slot)
		var dot := Label.new()
		dot.text = "●"
		row.add_child(dot)
		_seat_colours.append(dot)
		var name := Label.new()
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(name)
		_seat_names.append(name)
		# Inline per-AI controls right between "电脑" and faction picker!
		var ai_box := HBoxContainer.new()
		ai_box.add_theme_constant_override("separation", 5)
		row.add_child(ai_box)
		_seat_ai_boxes.append(ai_box)
		var mode_ai := OptionButton.new()
		mode_ai.add_item("Stock")
		mode_ai.add_item("Enhanced original")
		mode_ai.select(1)
		mode_ai.tooltip_text = "Commander for this AI seat"
		mode_ai.item_selected.connect(func(_i: int): _setup_changed())
		ai_box.add_child(mode_ai)
		_seat_commanders.append(mode_ai)
		var units := OptionButton.new()
		units.add_item("All units (standard)")
		units.add_item("No combat vehicles")
		units.tooltip_text = "Disables combat vehicles, troop transports and aircraft. Supply and engineering vehicles remain available."
		units.item_selected.connect(func(_i: int): _setup_changed())
		ai_box.add_child(units)
		_seat_ai_units.append(units)
		var sup := SpinBox.new()
		sup.min_value = 50
		sup.max_value = 400
		sup.step = 25
		sup.value = 100
		sup.suffix = "%"
		sup.custom_minimum_size.x = 76
		sup.tooltip_text = "Supply multiplier (%) for this AI seat"
		sup.value_changed.connect(func(_v: float): _setup_changed())
		ai_box.add_child(sup)
		_seat_ai_supply.append(sup)
		var faction := OptionButton.new()
		for caption in FACTION_LABELS:
			faction.add_item(caption)
		faction.set_item_tooltip(LobbyState.Army.CHINA, "Chinese vehicle catalog with independent models and purchase prices.")
		faction.item_selected.connect(_choose_faction.bind(i))
		row.add_child(faction)
		_seat_factions.append(faction)
		var state := Label.new()
		state.custom_minimum_size.x = 64
		state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(state)
		_seat_statuses.append(state)
		var ai_colour := _colour_picker()
		ai_colour.tooltip_text = "AI seat colour, set by the host"
		ai_colour.item_selected.connect(_choose_ai_colour.bind(i))
		row.add_child(ai_colour)
		_ai_colour_pickers.append(ai_colour)
		var mode := OptionButton.new()
		for label in ["Open", "AI", "Close"]:
			mode.add_item(label)
		mode.item_selected.connect(_change_slot.bind(i))
		row.add_child(mode)
		_seat_modes.append(mode)
		_seat_buttons.append(_button(row, "Take Seat", _choose_seat.bind(i)))
	_watch_button = _button(panel, "Take an observer seat", _choose_seat.bind(LobbyState.WATCH))
	_observer_names = Label.new()
	_observer_names.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_observer_names)
	_waiting_players = Label.new()
	_waiting_players.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_waiting_players.add_theme_color_override("font_color", Color(0.86, 0.74, 0.44))
	panel.add_child(_waiting_players)
	_colour_row = HBoxContainer.new()
	_colour_row.add_theme_constant_override("separation", 10)
	panel.add_child(_colour_row)
	var caption := Label.new()
	caption.text = "My Colour"
	_colour_row.add_child(caption)
	_personal_colour = _colour_picker()
	_personal_colour.item_selected.connect(_choose_colour)
	_colour_row.add_child(_personal_colour)


func _colour_picker() -> OptionButton:
	var picker := OptionButton.new()
	for i in COLOUR_LABELS.size():
		picker.add_icon_item(_colour_icons[i], COLOUR_LABELS[i])
	return picker


func _button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _row(parent: VBoxContainer, caption: String, field: Control) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	field.custom_minimum_size.x = 120
	row.add_child(field)
	parent.add_child(row)


func _spin(parent: VBoxContainer, caption: String, minimum: int, maximum: int, value: int) -> SpinBox:
	var field := SpinBox.new()
	field.min_value = minimum
	field.max_value = maximum
	field.value = value
	_row(parent, caption, field)
	return field


func _menu() -> Node:
	var game := get_tree().current_scene
	if game == null or not game.has_method("net_build_match"):
		return null
	var menu := game.get("tester_menu") as CanvasLayer
	return game if is_instance_valid(menu) and menu.visible else null


func _toggle_lobby() -> void:
	if _menu() == null:
		return
	if _panel.visible:
		_panel.hide()
	else:
		if not _settings_initialized:
			_settings_initialized = true
			var grace := get_tree().root.find_child("Mod*_ai_grace", false, false)
			if is_instance_valid(grace) and grace.get("conf") is Dictionary:
				_grace.value = float(grace.get("conf").get("grace_minutes", 0))
		_sync_room()
		_refresh()
		_panel.show()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var ke := event as InputEventKey
	if ke.keycode != KEY_F10 and not (ke.ctrl_pressed and ke.keycode == KEY_L):
		return
	if _menu() == null:
		return
	_toggle_lobby()
	get_viewport().set_input_as_handled()


func _host() -> void:
	_connect_room(Room.HOST, "")


func _update_discovery() -> void:
	set_process(true)
	var wanted: bool = _panel.visible and _room == Room.NONE and _net.get("role") == _offline and _menu() != null
	if not wanted:
		_stop_discovery()
		return
	if is_instance_valid(_scan_session):
		return
	_scan_session = _net.get("session") as Node
	if _scan_session != null:
		_scan_session.connect("peers_changed", _refresh_discovery)
		_listen_lan()
	_refresh_discovery()


func _listen_lan() -> void:
	_scan_session.call("listen_lan", true)
	_scan_retry_at = Time.get_ticks_msec() + 2000


func _stop_discovery() -> void:
	if is_instance_valid(_scan_session):
		_scan_session.disconnect("peers_changed", _refresh_discovery)
		_scan_session.call("listen_lan", false)
	_scan_session = null


func _refresh_discovery() -> void:
	var previous := _selected_address()
	_rooms.clear()
	if is_instance_valid(_scan_session):
		var available: Dictionary = _scan_session.get("lan_hosts")
		var protocol: int = _net.get_script_constant_map().get("PROTOCOL", -1)
		for ip: String in available:
			var info: Dictionary = available[ip]
			var port := int(info.get("port", 0))
			if int(info.get("proto", -1)) != protocol or bool(info.get("match", false)) or info.get("community", "") != ROOM_BUILD:
				continue
			if not ip.is_valid_ip_address() or ip.contains(":") or not _valid_port(port):
				continue
			var address := "%s:%d" % [ip, port]
			var name := str(info.get("name", "Room")).replace("\n", " ").replace("\r", " ").left(32)
			_rooms.add_item("%s  ·  %s" % [name, address])
			var index := _rooms.item_count - 1
			_rooms.set_item_metadata(index, address)
			if address == previous:
				_rooms.select(index)
	if _rooms.item_count == 0:
		var bind_failed := is_instance_valid(_scan_session) and _scan_session.get("_listen") == null
		_rooms.add_item("Waiting for LAN discovery. You can enter an IPv4 address manually." if bind_failed else "Searching for LAN / virtual LAN rooms…")
		_rooms.set_item_metadata(0, "")


func _selected_address() -> String:
	if _rooms.selected < 0:
		return ""
	return str(_rooms.get_item_metadata(_rooms.selected))


func _valid_port(port: int) -> bool:
	return port >= int(_port.min_value) and port <= int(_port.max_value)


func _join() -> void:
	if _room != Room.NONE or _menu() == null:
		return
	var address := _address.text.strip_edges()
	if address.is_empty():
		address = _selected_address()
	if address.is_empty():
		_status.text = "No rooms found yet. Ask the host to create a room, or enter the host's LAN IPv4."
		return
	var port := int(_port.value)
	if address.contains(":"):
		var endpoint := address.split(":", true, 2)
		if endpoint.size() != 2 or not endpoint[1].is_valid_int():
			_status.text = "Enter the host's LAN IPv4 address or IPv4:port."
			return
		port = int(endpoint[1])
		if not _valid_port(port):
			_status.text = "The port must be between %d and %d." % [int(_port.min_value), int(_port.max_value)]
			return
		address = endpoint[0]
	if address.is_valid_ip_address() and not address.contains(":"):
		_port.value = port
		_connect_room(Room.GUEST, address)
		return
	_status.text = "Enter the host's LAN IPv4 address (e.g. 26.x.x.x or 192.168.x.x)."


func _connect_room(room: Room, address: String) -> void:
	var game := _menu()
	if game == null or _room != Room.NONE or _net.get("role") != _offline:
		return
	var session: Node = _net.get("session")
	var net_game := game.get_node_or_null("NetGame")
	if session == null or net_game == null or not net_game.has_method("_check_schema"):
		_status.text = "The game's network component is still starting."
		return
	net_game.call("_check_schema")
	_stop_discovery()
	var port := int(_port.value)
	var nickname := LobbyState.steam_nickname(game)
	session.set("my_name", nickname.left(24) if not nickname.is_empty() else ("Host" if room == Room.HOST else "Player"))
	var result: int
	if room == Room.HOST:
		result = session.call("host", port, false, false)
		if result == OK:
			# The native session survives a match and keeps its previous 1v1 flag.
			session.set("host_versus", false)
			result = _expand_enet_host(session, port)
			if result != OK:
				session.call("stop", "Could not host a room with extended seats.")
	else:
		result = session.call("join", address, port)
	if result != OK:
		_status.text = "Connection failed (UDP %d). %s" % [port, error_string(result)]
		_refresh()
		_update_discovery()
		return
	_session = session
	_session.set_meta("community_observer_room", true)
	if room == Room.HOST:
		_rtt.set_pressed_no_signal(true)
		_session.set_meta("community_lobby_version", ROOM_BUILD)
	_room = room
	if room == Room.GUEST:
		_saved_setup = _setup()
		_saved_slots = _lobby.slots.duplicate()
		_saved_factions = _lobby.team_factions.duplicate()
		_saved_ai_colours = _lobby.ai_colours.duplicate()
	_lobby.attach(_net, _session, room == Room.HOST, _waiting, nickname)
	_session.connect("closed", _closed)
	_session.connect("peers_changed", _peers_changed)
	_session.connect("match_offered", _guest_match_offered)
	_session.connect("match_ended", _match_ended)
	_old_picks = _colours.get("picked")
	_old_rows = _team_roster.get("test_rows")
	if _battle != null:
		_battle.call("attach", _session, room == Room.HOST)
	_pings.call("attach", _net, _session, room == Room.HOST)
	if room == Room.HOST:
		_status.text = "Room open on UDP %d." % port
	else:
		_join_deadline = Time.get_ticks_msec() + 20000
		_status.text = "Connecting…"
	set_process(true)
	_peers_changed()


func _expand_enet_host(session: Node, port: int) -> int:
	var peer := session.get("_peer") as ENetMultiplayerPeer
	if peer == null:
		return ERR_UNAVAILABLE
	# Keep the same peer object and signal connections, while no guests are connected yet.
	peer.close()
	return peer.create_server(port, LobbyState.MAX_PLAYERS + LobbyState.OBSERVERS - 1)


func _waiting_peers() -> Array[int]:
	var peers: Array[int] = []
	if _room != Room.HOST or not is_instance_valid(_session):
		return peers
	var clients: Dictionary = _session.get("clients")
	for id in clients:
		if int(clients[id].get("stage", -1)) == _waiting:
			peers.append(int(id))
			if peers.size() == _seat_limit() + LobbyState.OBSERVERS - 1:
				break
	return peers


func _setup() -> PackedInt32Array:
	var first_ai := _first_ai_seat()
	var rep_sup := int(_seat_ai_supply[first_ai].value) if first_ai >= 0 else 100
	var rules := PackedInt32Array([
		_map_size.get_selected_id(), int(_tickets.value), int(_supply.value),
		rep_sup, int(_grace.value * 60.0), int(_fog.button_pressed),
		_match_mode.selected, int(_unit_cap.value), _map_picker.get_selected_id(),
		int(_base_spacing.value), _supply_limit.get_selected_id(),
		int(_fire_cap.button_pressed), int(_gun_cap.value), int(_rocket_cap.value),
		int(_missile_cap.value), int(_scout.button_pressed), 1, 0, 1,
	])
	for i in LobbyState.MAX_PLAYERS:
		rules.append_array(PackedInt32Array([_seat_commanders[i].selected, int(_seat_ai_supply[i].value), _seat_ai_units[i].selected]))
	rules.append(_base_hp.get_selected_id())
	rules.append(int(_mp_trainer.button_pressed))
	rules.append(int(_cadence.button_pressed))
	rules.append(int(_wave_enabled.button_pressed))
	for spin: SpinBox in _wave_fields:
		rules.append(int(spin.value))
	rules.append(_wave_bias.selected)
	rules.append(int(_allow_observers.button_pressed))
	for income: SpinBox in _side_income:
		rules.append(LobbyState.TEAM_INCOME_DEFAULT if _free_for_all() else int(income.value))
	rules.append(_victory_rule.get_selected_id())
	rules.append(_player_income.get_selected_id())
	rules.append(_ammo_income.get_selected_id())
	rules.append(_peace.get_selected_id() if _free_for_all() else 0)
	rules.append(int(_rtt.button_pressed))
	rules.append(_plot_links.selected)
	return rules


func _first_ai_seat() -> int:
	var computers := _lobby.resolved_ai_colours()
	for i in _seat_limit():
		if computers.has(i):
			return i
	return -1


func _show_setup(values: PackedInt32Array) -> void:
	_wave_enabled.set_pressed_no_signal(values[LobbyState.PVE_RULE] == 1)
	for i in _wave_fields.size():
		_wave_fields[i].set_value_no_signal(values[LobbyState.PVE_RULE+1+i])
	_wave_bias.select(values[LobbyState.WAVE_BIAS_RULE])
	_allow_observers.set_pressed_no_signal(values[LobbyState.OBSERVERS_RULE] == 1)
	for side in _side_income.size():
		_side_income[side].set_value_no_signal(values[LobbyState.TEAM_INCOME_RULE + side])
	_victory_rule.select(_victory_rule.get_item_index(values[LobbyState.VICTORY_RULE]))
	_player_income.select(_player_income.get_item_index(values[LobbyState.PLAYER_INCOME_RULE]))
	_peace.select(_peace.get_item_index(values[LobbyState.PEACE_RULE]))
	_rtt.set_pressed_no_signal(values[LobbyState.RTT_RULE] == 1)
	_plot_links.select(values[LobbyState.BRIDGE_RULE])
	_ammo_income.select(_ammo_income.get_item_index(values[LobbyState.AMMO_INCOME_RULE]))
	var size := values[LobbyState.MAP_SIZE_RULE]
	if _map_picker.get_selected_id() != values[LobbyState.MAP_RULE]:
		_map_picker.select(_map_picker.get_item_index(values[LobbyState.MAP_RULE]))
		_set_map_sizes(size)
	else:
		_map_size.select(_map_size.get_item_index(size))
	_tickets.set_value_no_signal(values[1])
	_supply.set_value_no_signal(values[2])
	_grace.set_value_no_signal(values[4] / 60.0)
	_fog.set_pressed_no_signal(values[5] != 0)
	_match_mode.select(clampi(values[LobbyState.MODE_RULE], LobbyState.Mode.TWO_V_TWO, LobbyState.Mode.EIGHT_WAY))
	_unit_cap.set_value_no_signal(values[LobbyState.UNIT_CAP_RULE])
	_base_spacing.set_value_no_signal(values[LobbyState.BASE_SPACING_RULE])
	_base_hp.select(_base_hp.get_item_index(values[LobbyState.BASE_HP_RULE]))
	_cadence.set_pressed_no_signal(values[LobbyState.CADENCE_RULE] != 0)
	_mp_trainer.set_pressed_no_signal(values[LobbyState.TRAINER_RULE] != 0)
	_trainer_notice.visible = _mp_trainer.button_pressed
	_supply_limit.select(_supply_limit.get_item_index(values[LobbyState.SUPPLY_LIMIT_RULE]))
	_fire_cap.set_pressed_no_signal(values[LobbyState.FIRE_CAP_RULE] != 0)
	_gun_cap.set_value_no_signal(values[LobbyState.GUN_CAP_RULE])
	_rocket_cap.set_value_no_signal(values[LobbyState.ROCKET_CAP_RULE])
	_missile_cap.set_value_no_signal(values[LobbyState.MISSILE_CAP_RULE])
	_scout.set_pressed_no_signal(values[LobbyState.SCOUT_RULE] != 0)
	for i in LobbyState.MAX_PLAYERS:
		var start := LobbyState.SEAT_PREF_RULE + 3 * i
		_seat_commanders[i].select(values[start])
		_seat_ai_supply[i].set_value_no_signal(values[start + 1])
		_seat_ai_units[i].select(values[start + 2])


func _city_available() -> bool:
	return _city_layout >= 0 and _grass_style >= 0


func _set_map_sizes(size: int) -> void:
	_map_size.clear()
	var plots := _map_picker.get_selected_id() == LobbyState.Map.SMALL_PLOTS
	_plot_links.get_parent().visible = plots
	if plots:
		for label in ["Standard · 130 m","Large · 150 m","XL · 150 m"]:
			_map_size.add_item(label,LobbyState.LARGE+_map_size.item_count)
	elif _map_picker.get_selected_id() == LobbyState.Map.CENTRAL_CITY:
		_map_size.add_item("Large", LobbyState.LARGE)
		_map_size.set_item_tooltip(0, "3 capture points")
		_map_size.add_item("Extra Large", LobbyState.EXTRA_LARGE)
		_map_size.set_item_tooltip(1, "5 capture points")
	elif _map_picker.get_selected_id() == LobbyState.Map.CORRIDOR:
		_map_size.add_item("XL 1188×508", LobbyState.EXTRA_LARGE)
	elif _map_picker.get_selected_id() >= LobbyState.Map.TWIN:
		var twin := _map_picker.get_selected_id() == LobbyState.Map.TWIN
		var widths := [1.18, 1.58, 2.24] if twin else [0.90, 1.40]
		for i in widths.size():
			_map_size.add_item(COMMUNITY_SIZE_NAMES[i], LobbyState.LARGE + i)
			_map_size.set_item_tooltip(i, "About %.2f km across" % widths[i])
	else:
		for label: String in ["Small", "Medium", "Large"]:
			_map_size.add_item(label)
		if _map_picker.get_selected_id() == LobbyState.Map.VILLAGE:
			_map_size.add_item("Extra Large")
			_map_size.set_item_disabled(LobbyState.EXTRA_LARGE, _extra_large_step < 0 or _generated_map_id < 0)
			if _extra_large_step >= 0:
				_map_size.set_item_tooltip(LobbyState.EXTRA_LARGE, "About %.2f km across · 6 capture points" % float(_east_towns.call("across_km", 1)))
	var index := _map_size.get_item_index(size)
	if index < 0 or _map_size.is_item_disabled(index):
		index = maxi(0, _map_size.get_item_index(LobbyState.LARGE))
	_map_size.select(index)


func _map_selected(_index: int) -> void:
	_set_map_sizes(_map_size.get_selected_id())
	_setup_changed()


func _sync_room() -> void:
	if _room == Room.HOST and not _starting and _menu() != null:
		_lobby.sync_room(_waiting_peers(), _setup())


func _setup_changed() -> void:
	_sync_room()
	_refresh()


func _mode_selected(mode: int) -> void:
	if _room == Room.NONE:
		_lobby.configure_slots(mode)
	elif _room == Room.HOST and _session.get("clients").size() >= LobbyState.player_limit(mode) + LobbyState.OBSERVERS:
		_match_mode.select(_lobby.mode)
	_setup_changed()


func _free_for_all() -> bool:
	return LobbyState.free_for_all(_match_mode.selected)


func _seat_limit() -> int:
	return LobbyState.player_limit(_match_mode.selected)


func _seat_caption(seat: int) -> String:
	if _free_for_all():
		return "Team %d" % (seat + 1)
	var team := LobbyState.team_for_seat(seat, _match_mode.selected)
	return "Seat %s%d" % ["A" if team == 0 else "B", seat % LobbyState.side_size(_match_mode.selected) + 1]


func _peers_changed() -> void:
	if _room == Room.HOST and not _starting:
		var clients: Dictionary = _session.get("clients")
		var peer := _session.get("_peer") as MultiplayerPeer
		if peer != null and clients.size() >= _seat_limit() + LobbyState.OBSERVERS:
			for id in clients.keys().slice(_seat_limit() + LobbyState.OBSERVERS - 1):
				peer.disconnect_peer(int(id))
	_sync_room()
	_refresh()


func _toggle_ready() -> void:
	if _room != Room.NONE and not _starting and _menu() != null:
		_lobby.toggle_ready()


func _change_slot(kind: int, seat: int) -> void:
	if _room != Room.GUEST and not _starting and _menu() != null and not _free_for_all():
		_lobby.set_slot(seat, kind)


func _choose_seat(seat: int) -> void:
	if _room != Room.NONE and not _starting and _menu() != null:
		_lobby.choose_seat(seat)


func _choose_colour(colour: int) -> void:
	if _room != Room.NONE and not _starting and _menu() != null:
		_lobby.choose_colour(colour)


func _choose_faction(faction: int, seat: int) -> void:
	if _starting or _menu() == null:
		return
	var occupant := _lobby.occupant(seat)
	if _room != Room.NONE and occupant != 0 and occupant == _lobby.local_peer():
		_lobby.choose_faction(faction)
	elif _room != Room.GUEST and occupant == 0:
		_lobby.set_ai_faction(seat, faction)


func _choose_ai_colour(colour: int, seat: int) -> void:
	if _room != Room.GUEST and not _starting and _menu() != null:
		_lobby.set_ai_colour(seat, colour)


func _lobby_changed() -> void:
	if _room == Room.GUEST and _lobby.rules.size() == LobbyState.RULE_COUNT:
		_show_setup(_lobby.rules)
	_refresh()


func _refresh_seats(editable: bool) -> void:
	var me := _lobby.local_peer() if _room != Room.NONE else 0
	var can_choose := _room != Room.NONE and not _starting and _lobby.can_choose()
	var free_for_all := _free_for_all()
	var layout := _match_mode.selected
	var side_size := LobbyState.side_size(layout)
	var computers := _lobby.resolved_ai_colours()
	_seating_hint.text = "Each seat is a separate team with its own faction choice." if free_for_all else "Each team shares a faction. Seat colours follow team palettes."
	for index in _team_headers.size():
		_team_headers[index].visible = not free_for_all and TEAM_HEADER_ROWS[index] in [0, side_size]
	for i in LobbyState.MAX_PLAYERS:
		var visible_seat := i < _seat_limit()
		_seat_cards[i].visible = visible_seat
		_seat_rows[i].visible = visible_seat
		if not visible_seat:
			continue
		var id := _lobby.occupant(i)
		var kind: int = _lobby.slots[i]
		_seat_modes[i].select(kind)
		var team := LobbyState.team_for_seat(i, layout)
		var card_bg := Color(0.125, 0.145, 0.175, 0.88) if free_for_all else (
			Color(0.165, 0.135, 0.125, 0.88) if team == 0 else Color(0.115, 0.148, 0.188, 0.88))
		var card_bd := Color(0.24, 0.28, 0.34, 0.72) if free_for_all else (
			Color(0.46, 0.34, 0.24, 0.65) if team == 0 else Color(0.25, 0.38, 0.52, 0.65))
		_seat_cards[i].add_theme_stylebox_override("panel", _make_box(card_bg, card_bd, 6, 1, 10, 5))
		var seat_colour: int = int(computers.get(i, LobbyState.AUTO_COLOUR)) if id == 0 else int(_lobby.players[id].colour)
		var named := free_for_all and seat_colour < COLOUR_LABELS.size()
		_seat_labels[i].text = _colour_team_name(seat_colour) if named else _seat_caption(i)
		_seat_labels[i].add_theme_color_override("font_color", LobbyState.PALETTE[seat_colour] if named else (Color.WHITE if free_for_all else TEAM_ACCENTS[team]))
		_seat_modes[i].visible = editable and id == 0 and not free_for_all
		_seat_factions[i].select(_lobby.team_factions[team])
		_seat_factions[i].tooltip_text = "Team Faction" if free_for_all else "Faction shared by the whole team"
		var is_ai := computers.has(i)
		var edit_ai := editable and is_ai
		_seat_ai_boxes[i].visible = is_ai
		_seat_commanders[i].disabled = not edit_ai
		_seat_ai_supply[i].editable = edit_ai
		_seat_ai_units[i].disabled = not edit_ai
		_seat_factions[i].disabled = not (edit_ai or (can_choose and id != 0 and id == me))
		_seat_factions[i].visible = free_for_all or kind != LobbyState.Slot.CLOSED
		_seat_buttons[i].visible = _room != Room.NONE
		_seat_buttons[i].disabled = not can_choose or id != 0 or kind == LobbyState.Slot.CLOSED
		_seat_buttons[i].text = "Seated" if id != 0 and id == me else "Take Seat"
		_seat_colours[i].visible = id != 0
		_seat_statuses[i].visible = not is_ai
		var picker := _ai_colour_pickers[i]
		picker.visible = is_ai
		picker.disabled = not edit_ai
		if is_ai:
			picker.select(computers[i])
			var taken := _lobby.colours_in_use(0, i)
			for colour in picker.item_count:
				picker.set_item_disabled(colour, taken.has(colour) or not LobbyState.valid_colour(i, colour, layout))
		if id == 0:
			_seat_names[i].text = "AI fills this seat at start" if free_for_all else ["Waiting for player", "AI", "Closed"][kind]
			_seat_statuses[i].text = ""
		else:
			var player: Dictionary = _lobby.players[id]
			var label := _lobby.display_name(id)
			if id == me:
				label += " (you)"
			_seat_names[i].text = label
			_seat_colours[i].modulate = LobbyState.PALETTE[int(player.colour)]
			_seat_statuses[i].text = "Waiting to Start" if _lobby.starting else ["Syncing", "Not Ready", "Ready"][player.state]
			var st_palette: Array[Color] = [Color(0.68, 0.74, 0.82), Color(0.96, 0.78, 0.42), Color(0.46, 0.90, 0.62)]
			var st_col: Color = Color(0.54, 0.82, 1.0) if _lobby.starting else st_palette[clampi(int(player.state), 0, 2)]
			_seat_statuses[i].add_theme_color_override("font_color", st_col)
		_seat_names[i].tooltip_text = _seat_names[i].text
	var waiting := PackedStringArray()
	var watchers := PackedStringArray()
	for id: int in _lobby.players:
		var player: Dictionary = _lobby.players[id]
		if player.seat == LobbyState.WATCH:
			watchers.append(_lobby.display_name(id))
		elif player.seat < 0:
			waiting.append(_lobby.display_name(id))
	_watch_button.visible = _room != Room.NONE and _lobby.observers_allowed()
	_watch_button.disabled = not can_choose or _lobby.players.get(me,{}).get("seat",-1) == LobbyState.WATCH or watchers.size() >= LobbyState.OBSERVERS
	_observer_names.visible = _room != Room.NONE
	_observer_names.text = "Observers %d/%d  %s" % [watchers.size(),LobbyState.OBSERVERS,"、".join(watchers)] if _lobby.observers_allowed() else "The host disabled spectating"
	_waiting_players.visible = not waiting.is_empty()
	_waiting_players.text = "Unseated  " + "、".join(waiting)
	var my_seat := int(_lobby.players.get(me, {}).get("seat", -1))
	_colour_row.visible = _room != Room.NONE and my_seat >= 0
	_personal_colour.disabled = not can_choose or my_seat < 0
	var taken := _lobby.colours_in_use(me)
	for i in _personal_colour.item_count:
		_personal_colour.set_item_disabled(i, taken.has(i) or not LobbyState.valid_colour(my_seat, i, layout))
	if my_seat >= 0:
		_personal_colour.select(_lobby.players[me].colour)


func _active_seat(seat: int) -> bool:
	return _free_for_all() or _lobby.occupant(seat) != 0 or _lobby.slots[seat] == LobbyState.Slot.COMPUTER


func _start_problem(peers: Array[int]) -> String:
	if _map_picker.get_selected_id() == LobbyState.Map.SMALL_PLOTS and _seat_limit() not in [4,6,8]:
		return "Choose 4/6/8 FFA or 2v2, 3v3, 4v4."
	if _session.get("clients").size() != peers.size():
		return "Waiting for players to connect."
	if LobbyState.Army.CHINA in _lobby.team_factions:
		var armor := get_tree().root.find_child("Mod*_china_armor_preview", false, false)
		if armor == null or not armor.has_method("set_china_teams"):
			return "The China faction requires the Chinese vehicle module."
	if _free_for_all():
		return "" if _lobby.all_ready() else "Waiting for everyone to take a seat and ready up."
	var side_size := LobbyState.side_size(_match_mode.selected)
	for first in [0, side_size]:
		if not _active_seat(first):
			return "Teams A and B each need at least one seat."
		for seat in range(first + 1, first + side_size):
			if _active_seat(seat) and not _active_seat(seat - 1):
				return "To use %s, fill %s first." % [_seat_caption(seat), _seat_caption(seat - 1)]
	if _lobby.slots.has(LobbyState.Slot.COMPUTER) and _battle == null:
		return "The co-op match component failed to load."
	for player: Dictionary in _lobby.players.values():
		if player.seat == -1:
			return "Waiting for everyone to take a seat."
	if not _lobby.all_ready():
		return "Waiting for everyone to ready up."
	return ""


func _refresh() -> void:
	var idle: bool = _room == Room.NONE and _net.get("role") == _offline
	var editable := idle or (_room == Room.HOST and not _starting and _menu() != null)
	_connection.visible = _room == Room.NONE
	_port.editable = idle
	_address.editable = idle
	_rooms.disabled = not idle
	_plot_links.disabled = not editable
	_map_size.disabled = not editable
	_map_picker.disabled = not editable
	_ammo_income.disabled = not editable
	_peace.disabled = not editable or not _free_for_all()
	_rtt.disabled = not editable
	_supply_limit.disabled = not editable
	for income: SpinBox in _side_income:
		income.editable = editable and not _free_for_all()
	_base_spacing.editable = editable
	_allow_observers.disabled = not editable
	_base_hp.disabled = not editable
	_cadence.disabled = not editable
	_mp_trainer.disabled = not editable
	_match_mode.disabled = not editable
	var room_size: int = _session.get("clients").size() + 1 if _room == Room.HOST else 0
	for mode in _match_mode.item_count:
		_match_mode.set_item_disabled(mode, room_size > LobbyState.player_limit(mode) + LobbyState.OBSERVERS or (mode==4 and _map_picker.get_selected_id()==LobbyState.Map.SMALL_PLOTS))
	for field in [_tickets, _supply, _unit_cap]:
		field.editable = editable
	_tickets.editable = editable and _victory_rule.get_selected_id() == 0
	_victory_rule.disabled = not editable
	_player_income.disabled = not editable
	_wave_enabled.disabled = not editable or _free_for_all()
	for spin: SpinBox in _wave_fields:
		spin.editable = editable and not _free_for_all() and _wave_enabled.button_pressed
	_wave_bias.disabled = not editable or _free_for_all() or not _wave_enabled.button_pressed
	_grace.editable = editable and (not _free_for_all() or room_size <= 1)
	_fog.disabled = not editable
	_fire_cap.disabled = not editable
	_scout.disabled = not editable
	for field: SpinBox in [_gun_cap, _rocket_cap, _missile_cap]:
		field.editable = editable and _fire_cap.button_pressed
	_host_button.disabled = not idle
	_join_button.disabled = not idle
	_ready_button.disabled = _room == Room.NONE or _starting or not _lobby.can_prepare()
	_ready_button.visible = _room != Room.NONE
	if _lobby.starting:
		_ready_button.text = "Waiting to Start"
	elif _room != Room.NONE and int(_lobby.players.get(_lobby.local_peer(),{}).get("seat",-1)) == LobbyState.WATCH:
		_ready_button.text = "Spectating · Auto-ready"
	else:
		_ready_button.text = "Unready" if _room != Room.NONE and _lobby.is_ready(_lobby.local_peer()) else "Ready"
	_start_button.disabled = true
	_start_button.visible = _room == Room.HOST
	_leave_button.disabled = _starting or _room == Room.NONE
	_leave_button.visible = _room != Room.NONE
	_refresh_seats(editable)
	if _room == Room.HOST and not _starting:
		var peer := _session.get("_peer") as MultiplayerPeer
		var count: int = _session.get("clients").size()
		if peer != null:
			peer.refuse_new_connections = count >= _seat_limit() + LobbyState.OBSERVERS - 1
		var problem := _start_problem(_waiting_peers())
		_start_button.disabled = not problem.is_empty() or _menu() == null
		var ready_text := "Everyone is ready."
		var bots := _seat_limit() - _lobby.players.size() + _lobby.observer_count()
		if _free_for_all() and bots > 0:
			ready_text = "Everyone is ready. %d AI teams will fill empty seats." % bots
		_status.text = "UDP %d · %s" % [int(_port.value), ready_text if problem.is_empty() else problem]
	elif _room == Room.GUEST and _lobby.revision > 0:
		_status.text = "The host is loading the match…" if _lobby.starting else ("Spectating. Waiting for the host to start." if int(_lobby.players.get(_lobby.local_peer(),{}).get("seat",-1)) == LobbyState.WATCH else "Room joined. Ready up and wait for the host to start.")


func _process(_delta: float) -> void:
	var in_menu := _menu() != null
	if _room == Room.NONE and _net.get("role") == _offline and is_instance_valid(_battle):
		var world := get_tree().current_scene
		var cfg: Object = world.get("cfg") if is_instance_valid(world) and world.has_method("net_build_match") else null
		_battle.update_solo_smoke(world if not in_menu and cfg != null and (cfg.get("mode") == _rts or cfg.has_meta("defilade_sandbox")) and not cfg.get("tutorial") and not cfg.get("backdrop") and not world.get("match_over") else null)
	if not in_menu:
		_panel.hide()
	if is_instance_valid(_open_btn):
		_open_btn.visible = in_menu and not _panel.visible
	if is_instance_valid(_scan_session) and _scan_session.get("_listen") == null and Time.get_ticks_msec() >= _scan_retry_at:
		_listen_lan()
		_refresh_discovery()
	_lobby.tick()
	if _room != Room.GUEST or _join_deadline == 0 or not is_instance_valid(_session):
		return
	if _lobby.revision > 0:
		_join_deadline = 0
	elif Time.get_ticks_msec() >= _join_deadline:
		var connected := int(_session.get("stage")) == _waiting
		_session.call("stop", "Lobby sync timed out. Check that the host is using v%s." % VERSION if connected else "Connection timed out. Check that you are on the same LAN or virtual LAN.")
	elif int(_session.get("stage")) == _waiting:
		_status.text = "Syncing seats and Steam names…"


func _start() -> void:
	var game := _menu()
	if game == null or _room != Room.HOST or _starting:
		return
	_sync_room()
	var peers := _waiting_peers()
	if not _start_problem(peers).is_empty():
		return
	var match_settings: Object = _config.new()
	match_settings.set("mode", _rts)
	var rts_rules: Dictionary = _config.get_script_constant_map().RtsRules
	match_settings.set_meta("community_eliminate",_victory_rule.get_selected_id()==1)
	match_settings.set("rts_rules", _conquest if _victory_rule.get_selected_id() == 0 else int(rts_rules.LEGACY))
	match_settings.set("rts_tickets", int(_tickets.value))
	match_settings.set("rts_supply", int(_supply.value))
	match_settings.set("ai_supply", 100)
	match_settings.set("graphics", game.get("cfg").get("graphics"))
	match_settings.set("fps_cap", game.get("cfg").get("fps_cap"))
	match_settings.set("rts_fog", _fog.button_pressed or _rtt.button_pressed)
	if _rtt.button_pressed:
		match_settings.set("black_fog", true)
	var size := _map_size.get_selected_id()
	var map := _map_picker.get_selected_id()
	if map < 0 or (map == LobbyState.Map.VILLAGE and not _available_map(_map_id)):
		return
	var free_for_all := _free_for_all()
	var layout := _match_mode.selected
	var teams := _seat_limit() if free_for_all else 2
	if map == LobbyState.Map.CORRIDOR:
		if not _city_available():
			_status.text = "Iron Corridor 21:9 failed to load. Reinstall the mod pack."
			return
		CentralCity.configure_corridor(match_settings, size == LobbyState.EXTRA_LARGE, _city_layout, _grass_style, teams)
	else:
		CentralCity.reset_corridor()
		if map == LobbyState.Map.SMALL_PLOTS:
			CentralCity.plots_setup(match_settings,_city_layout,_grass_style,_seat_limit(),free_for_all,size,_plot_links.selected==0)
		elif map >= LobbyState.Map.TWIN:
			CentralCity.configure_community(match_settings, map - LobbyState.Map.TWIN, size - LobbyState.LARGE)
		elif map >= LobbyState.Map.DESERT_TOWNS:
			var original_id := _original_map_ids[map - LobbyState.Map.DESERT_TOWNS]
			if _city_overlay.is_empty() or not _available_map(original_id):
				_status.text = "Stock map extension failed to load. Reinstall the mod pack."
				return
			_map_pick.call("configure", match_settings, original_id, size)
			match_settings.set("map_seed", randi_range(1, 999999))
		elif map == LobbyState.Map.CENTRAL_CITY:
			if not _city_available():
				_status.text = "Central City failed to load. Reinstall the mod pack."
				return
			CentralCity.configure(match_settings, size == LobbyState.EXTRA_LARGE, _city_layout, _grass_style)
		elif size == LobbyState.EXTRA_LARGE:
			if _extra_large_step < 0 or _generated_map_id < 0:
				_status.text = "The Extra Large map extension failed to load. Reinstall the mod pack."
				return
			var code := String(_east_towns.call("code_for", _extra_large_step, randi_range(1, 999999)))
			if String(_map_pick.call("configure", match_settings, _generated_map_id, 0, code, false)).is_empty():
				_status.text = "Could not generate Extra Large Eastern Front Village."
				return
		else:
			_map_pick.call("configure", match_settings, _map_id, size)
	var counts: Array[int] = []
	var ai: Array[int] = []
	var humans: Array[bool] = []
	for team in teams:
		counts.append(0)
		ai.append(0)
		humans.append(false)
	var seat_places := {}
	var seat_ai_prefs := {}
	var improved_masks := {}
	var infantry_only := {}
	var enemy_ai_supplies: Array[int] = []
	var clients: Dictionary = _session.get("clients")
	var solo := clients.is_empty()
	for index in _seat_limit():
		if not _active_seat(index):
			continue
		var team := LobbyState.team_for_seat(index, layout)
		var force := counts[team]
		counts[team] += 1
		var name: String = _seats.call("seat_name", team, force)
		seat_places[name] = force
		var id := _lobby.occupant(index)
		if id == 0:
			ai[team] |= 1 << force
			if _seat_ai_units[index].selected == 1:
				infantry_only[team] = int(infantry_only.get(team, 0)) | (1 << force)
			if _seat_commanders[index].selected == 1:
				improved_masks[team] = int(improved_masks.get(team, 0)) | (1 << force)
			var pref := {
				"supply": int(_seat_ai_supply[index].value),
			}
			seat_ai_prefs[Vector2i(team, force)] = pref
			enemy_ai_supplies.append(int(pref["supply"]))
		else:
			humans[team] = true
			if id == LobbyState.HOST:
				_session.set("my_team", team)
				_session.set("my_force", force)
			else:
				clients[id]["seat"] = name
				clients[id]["team"] = team
				clients[id]["force"] = force
				clients[id]["name"] = _lobby.display_name(id)
	var host_watches: bool = _lobby.players[LobbyState.HOST].seat == LobbyState.WATCH
	match_settings.set("spectator", host_watches)
	_session.set("watching", host_watches)
	if host_watches:
		_session.set("my_team",-1)
		_session.set("my_force",0)
	for id: int in clients:
		if _lobby.players[id].seat == LobbyState.WATCH:
			clients[id]["team"] = -1
			clients[id]["force"] = -1
			clients[id]["seat"] = ""
	var improved := {}
	var speed := {}
	var mixed_ai := {}
	var opening_ai := {}
	for side in teams:
		if humans[side] and ai[side] != 0:
			var bot_forces := PackedInt32Array()
			for force in counts[side]:
				if ai[side] & (1 << force):
					bot_forces.append(force)
			mixed_ai[side] = bot_forces
		if ai[side] != 0:
			opening_ai[side] = ai[side]
		if not humans[side] and ai[side] != 0:
			if improved_masks.has(side):
				improved[side] = counts[side]
			var waves := _wave_enabled.button_pressed and not free_for_all and (humans.count(true) == 1 or (not true in humans and side == 1))
			if waves:
				speed[side] = float(_wave_fields[5].value) / 100.0
	match_settings.set_meta("community_wave_speed", speed)
	match_settings.set_meta("community_cpu_seats", improved)
	match_settings.set_meta("community_mixed_ai", mixed_ai)
	match_settings.set_meta("community_opening_ai", opening_ai)
	match_settings.set_meta("community_improved_masks", improved_masks)
	match_settings.set_meta("community_infantry_only", infantry_only)
	if not opening_ai.is_empty() and is_instance_valid(_battle):
		match_settings.set_meta("community_sector_orders", _battle.sector_orders)
		match_settings.set_meta("community_free_squad", _battle.free_squad)
	if not speed.is_empty() and is_instance_valid(_battle):
		match_settings.set_meta("community_wave_filter", _battle.wave_squad_ready)
	var versus := ai.all(func(mask: int): return mask == 0)
	match_settings.call("set_seats", teams, int(counts.max()))
	if not enemy_ai_supplies.is_empty():
		var total_sup := 0
		for v: int in enemy_ai_supplies:
			total_sup += v
		match_settings.set("ai_supply", roundi(float(total_sup) / float(enemy_ai_supplies.size())))
	var armies: Array[int] = []
	for team in teams:
		armies.append(_blue if _lobby.team_factions[team] == LobbyState.Army.BLUE else _red)
	match_settings.set("factions", armies)
	match_settings.set("versus", versus)
	_session.set("host_versus", versus)
	_session.set("human_sides", humans)
	_session.set_meta("community_ammo_multiplier", _ammo_income.get_selected_id() / 100.0)
	_session.set_meta("community_allow_pause", humans.count(true) == 1 and ai.any(func(mask: int): return mask != 0))
	_session.set("side_forces", counts)
	_session.set("ai_forces", ai)
	_session.set("seat_place", seat_places)
	var peer := _session.get("_peer") as MultiplayerPeer
	if peer != null:
		peer.refuse_new_connections = true
	if _battle != null:
		if solo:
			_session.set_meta(SOLO_BATTLE, _battle)
		_battle.set("_peace_mode", free_for_all and _peace.get_selected_id() > 0)
		_battle.call("set_grace", _peace.get_selected_id()*60 if free_for_all else (int(_grace.value * 60.0) if not versus else 0))
		_battle.call("set_unit_cap", int(_unit_cap.value))
		_battle.call("set_economy", int(_base_spacing.value), _supply_limit.get_selected_id())
		_battle.call("set_fire_rules", _setup())
		if _battle.has_method("set_seat_ai_prefs"):
			_battle.call("set_seat_ai_prefs", seat_ai_prefs)
	_show_match_roster()
	_starting = true
	_lobby.begin_start()
	_panel.hide()
	_refresh()
	await game.call("net_build_match", match_settings)
	if _room == Room.HOST and is_instance_valid(_battle):
		_battle.call("strengthen_starting_bases", game)
		_battle.call("spawn_scouts", game)
	_starting = false


func _show_match_roster(offer: Dictionary = {}) -> void:
	_china_armor = get_tree().root.find_child("Mod*_china_armor_preview", false, false)
	var china_teams := PackedByteArray()
	var computers := _lobby.resolved_ai_colours()
	var picks := {}
	var rows: Array = []
	var layout := _match_mode.selected
	var used := {}
	var names := {} if LobbyState.free_for_all(layout) else {0: "Warm Team", 1: "Cool Team"}
	for index in _seat_limit():
		if not _active_seat(index):
			continue
		var team := LobbyState.team_for_seat(index, layout)
		var force := int(used.get(team, 0))
		used[team] = force + 1
		var seat: String = _seats.call("seat_name", team, force)
		var id := _lobby.occupant(index)
		var colour: int = computers[index] if id == 0 else _lobby.players[id].colour
		picks[seat] = colour
		if LobbyState.free_for_all(layout):
			names[team] = _colour_team_name(colour)
		if _lobby.team_factions[team] == LobbyState.Army.CHINA and not china_teams.has(team):
			china_teams.append(team)
		rows.append({
			"seat": seat, "side": team, "force": force, "open": id == 0,
			"name": _lobby.display_name(id) if id != 0 else "", "me": id == _lobby.local_peer(),
			"host": id == LobbyState.HOST, "col": LobbyState.PALETTE[colour],
		})
	_colours.set("picked", picks)
	_colours.set("lobby_palette", LobbyState.PALETTE.duplicate())
	if offer.get("community_china_teams") is PackedByteArray:
		china_teams = offer["community_china_teams"].duplicate()
	for team: int in china_teams:
		if not names.has(team):
			continue
		names[team] += " · China"
	if is_instance_valid(_china_armor) and _china_armor.has_method("set_china_teams"):
		_china_armor.call("set_china_teams", china_teams, _red)
	if not _city_overlay.is_empty():
		_colours.set_meta("defilade_team_names", names)
	_team_roster.set("test_rows", rows)
	_match_roster = true


func _colour_team_name(colour: int) -> String:
	return COLOUR_LABELS[colour] + " Team"


func _guest_match_offered(desc: Dictionary) -> void:
	if _room == Room.GUEST:
		var human_teams := {}
		for player: Dictionary in _lobby.players.values():
			var seat := int(player.get("seat", -1))
			if seat >= 0:
				human_teams[LobbyState.team_for_seat(seat, _match_mode.selected)] = true
		var layout := _match_mode.selected
		var has_ai := false
		for seat in LobbyState.player_limit(layout):
			if _lobby.occupant(seat) == 0 and (LobbyState.free_for_all(layout) or _lobby.slots[seat] == LobbyState.Slot.COMPUTER):
				has_ai = true
				break
		_session.set_meta("community_allow_pause", human_teams.size() == 1 and has_ai)
		_session.set_meta("community_ammo_multiplier", _lobby.rules[LobbyState.AMMO_INCOME_RULE] / 100.0)
		if int(_lobby.rules[LobbyState.MAP_RULE]) == LobbyState.Map.SMALL_PLOTS:
			CentralCity.plots_setup(null,_city_layout,_grass_style,LobbyState.player_limit(layout),LobbyState.free_for_all(layout),_lobby.rules[LobbyState.MAP_SIZE_RULE],_lobby.rules[LobbyState.BRIDGE_RULE]==0)
		elif _lobby.rules.size() == LobbyState.RULE_COUNT and int(_lobby.rules[LobbyState.MAP_RULE]) == LobbyState.Map.CORRIDOR:
			var expanded := int(_lobby.rules[LobbyState.MAP_SIZE_RULE]) == LobbyState.EXTRA_LARGE
			var mode_id := int(_lobby.rules[LobbyState.MODE_RULE])
			var teams := LobbyState.player_limit(mode_id) if LobbyState.free_for_all(mode_id) else 2
			CentralCity.set_corridor_limits(CentralCity.CORRIDOR_HALF_Z_XL if expanded else CentralCity.CORRIDOR_HALF_Z_STD)
			var arena_script := load("res://scripts/world/arena.gd") as Script
			if arena_script != null:
				arena_script.set("next_spawns", CentralCity.corridor_spawns(expanded, teams))
		else:
			CentralCity.reset_corridor()
		if is_instance_valid(_battle):
			_battle.call("set_fire_rules", _lobby.rules)
		_lobby.starting = true
		_show_match_roster(desc)
		_refresh()


func _match_ended(_reason: String) -> void:
	CentralCity.plots_reset()
	if is_instance_valid(_battle): _battle.call("end_cadence")
	if is_instance_valid(_china_armor) and _china_armor.has_method("set_china_teams"):
		_china_armor.call("set_china_teams", PackedByteArray(), _red)
	_china_armor = null
	if _room == Room.GUEST:
		_lobby.starting = false
	if is_instance_valid(_battle):
		_battle.call("release_unit_cap")
		_battle.call("release_economy")
	if is_instance_valid(_session) and _session.has_meta(SOLO_BATTLE):
		_session.remove_meta(SOLO_BATTLE)
	if _match_roster:
		_colours.set("picked", _old_picks)
		_colours.set("lobby_palette", [])
		_colours.remove_meta("defilade_team_names")
		_team_roster.set("test_rows", _old_rows)
		_match_roster = false


func _leave() -> void:
	if is_instance_valid(_session) and not _starting:
		_session.call("stop", "You left the room.")


func _closed(reason: String) -> void:
	var was_host := _room == Room.HOST
	_match_ended(reason)
	_lobby.detach()
	if _battle != null:
		_battle.call("detach")
	_pings.call("detach")
	if is_instance_valid(_session):
		_session.remove_meta("community_ammo_multiplier")
		_session.remove_meta("community_observer_room")
		if _session.has_meta("community_lobby_version"):
			_session.remove_meta("community_lobby_version")
		_session.set("watching",false)
		if _session.is_connected("closed", _closed):
			_session.disconnect("closed", _closed)
		if _session.is_connected("peers_changed", _peers_changed):
			_session.disconnect("peers_changed", _peers_changed)
		_session.disconnect("match_offered", _guest_match_offered)
		_session.disconnect("match_ended", _match_ended)
	_session = null
	_room = Room.NONE
	if not _saved_setup.is_empty():
		_show_setup(_saved_setup)
		_lobby.mode = _match_mode.selected
		_saved_setup.clear()
		_lobby.slots = _saved_slots
		_saved_slots = PackedByteArray()
		_lobby.team_factions = _saved_factions
		_saved_factions = PackedByteArray()
		_lobby.ai_colours = _saved_ai_colours
		_saved_ai_colours = PackedByteArray()
	elif was_host:
		_match_mode.select(LobbyState.Mode.TWO_V_TWO)
		_lobby.configure_slots(LobbyState.Mode.TWO_V_TWO)
	_starting = false
	_join_deadline = 0
	_status.text = reason if not reason.is_empty() else "Room closed."
	set_process(true)
	_refresh()
	_update_discovery()


func _exit_tree() -> void:
	Engine.remove_meta("community_no_empty_yards")
	if not _native_overlay.is_empty():
		DirAccess.remove_absolute(_native_overlay)
	if not _east_overlay.is_empty():
		DirAccess.remove_absolute(_east_overlay)
	if not _city_overlay.is_empty():
		DirAccess.remove_absolute(_city_overlay)
