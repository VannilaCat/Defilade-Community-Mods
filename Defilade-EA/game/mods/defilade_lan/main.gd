extends Node
const Compatibility := preload("../community_zh/compatibility.gd")
## Defilade 联机大厅 MOD。作者：香草的萌物主（VannilaCat）。

enum Room { NONE, HOST, GUEST }

const VERSION := "0.38"
# The retail edition has its own room identity and protocol.
const BUNDLE_VERSION := "1.0.0-EA.3.8"
var ROOM_BUILD := BUNDLE_VERSION + "-247-state28"
const COMMUNITY_MAP_NAMES := ["双河-自制", "沙漠平原-自制", "雪地村落-自制"]
const COMMUNITY_SIZE_NAMES := ["大", "超大", "超级大"]
const BUILD := Compatibility.BASE_VERSION
const STAMP := Compatibility.BASE_STAMP
const MAP_NAME := "EASTERN FRONT VILLAGE"
const STOCK_NAMES := {
	"EASTERN FRONT VILLAGE": "东线村庄",
	"DESERT TOWNS": "沙漠城镇",
	"VILLAGES": "村庄",
	"COUNTRYSIDE": "乡野",
	"RIVERS": "河流",
	"TOWNS AND TRENCHES": "城镇与战壕",
	"SNOW FARMS": "雪地农场",
	"CITY ASSAULT": "城市突击",
	"FRONTLINE ASSAULT": "前线突击",
	"AUTUMN": "秋季战场",
	"MAP GENERATOR": "随机地图生成器",
	"SOVIET CITY": "苏式城市",
	"INDUSTRIAL TOWN": "工业城镇",
	"CITY AND WORKS": "城市与工区",
	"INFANTRY CITY": "步兵城区",
	"DESERT": "沙漠",
	"DESERT RIVER": "沙漠河谷",
	"THE CAPITAL": "首都",
	"REALISTIC AUTUMN": "写实秋季"
}
const DEFAULT_PORT := 24650
const SOLO_BATTLE := &"vannilacat_solo_skirmish"
const TEAM_HEADER_ROWS := [0, 2, 3, 4, 5]
const FACTION_LABELS := ["乌军", "俄军", "中国", "叛军"]
const TEAM_ACCENTS := [Color("ffc39c"), Color("9cc9fb")]
const COLOUR_LABELS := ["红", "橙", "金黄", "玫粉", "暖棕", "蓝", "青", "湖绿", "蓝紫", "灰蓝"]
const LobbyState := preload("lobby_state.gd")
const NativeOverlay := preload("native_overlay.gd")
const CentralCity := preload("central_city.gd")
const CorridorField := preload("corridor_field.gd")
const NetTune := preload("net_tune.gd")
const NETWORK_PATHS := ["core/game", "core/match_config", "core/net", "core/net_game", "core/player_colour", "ui/team_roster"]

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
var _stock_maps := {}
var _map_seed: SpinBox
var _biome: OptionButton
var _map_note: Label
var _map_roll: Button
var _code_box: LineEdit
var _code_button: Button
var _imported_code := ""
var _cliff_textures: Array[Texture2D] = []
var _east_towns: Script
var _city_layout := -1
var _grass_style := -1
var _waiting := -1
var _offline := -1
var _rts := -1
var _conquest := -1
var _blue := -1
var _red := -1
var _rebels := -1
var _room := Room.NONE
var _session: Node
var _battle: Node
var _manager: ScrollContainer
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
const SteamRooms := preload("steam_rooms.gd")
var _native_menu := preload("native_multiplayer.gd").new()
var _party := SteamRooms.new()
var _transport := OptionButton.new()
var _steam_code := LineEdit.new()
var _lan_controls := VBoxContainer.new()
var _steam_controls := VBoxContainer.new()
var _copy_code: Button
var _back_button: Button
var _steam_available := false
var _steam_hint := Label.new()
var _picked_transport := false
var _using_steam := false
var _backdrop: ColorRect
var _theme: Theme
var _connection: PanelContainer
var _seat_cards: Array[PanelContainer] = []
var _map_picker: OptionButton
var _plot_links: OptionButton
var _map_size: OptionButton
var _match_mode: OptionButton
var _ffa_peer_teams := {}
var _native_leave := Callable()
var _tickets: SpinBox
var _supply: SpinBox
var _unit_cap: SpinBox
var _team_cap: SpinBox
var _map_tiles: Array[Button] = []
var _base_spacing: SpinBox
var _base_hp := OptionButton.new()
var _cadence := CheckBox.new()
var _net_tune := NetTune.new()
var _mp_fp := CheckBox.new()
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
var _start_hint: Label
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
var _seat_archon_boxes: Array[HBoxContainer] = []
var _seat_subgroups: Array[OptionButton] = []
var _seat_roles: Array[OptionButton] = []
var _watch_button: Button
var _observer_names: Label
var _waiting_players: Label
var _personal_colour: OptionButton
var _colour_row: HBoxContainer
var _native_overlay := ""
var _east_overlay := ""
var _city_overlay := ""


func _init() -> void:
	if not Compatibility.gameplay():
		return
	var suffix := Compatibility.fingerprint(Compatibility.version_info())
	if not suffix.is_empty():
		ROOM_BUILD += "-" + suffix
		_lobby.PREFIX = "DEFI_V8_" + suffix + ":"
	var folder := (get_script() as Script).resource_path.get_base_dir()
	var fingerprints: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("network_files.json")))
	if not fingerprints is Dictionary or fingerprints.size() != NETWORK_PATHS.size():
		push_warning("[联机大厅] 正式版联机文件清单有误，已停用。")
		return
	for key: String in NETWORK_PATHS:
		var filename := "res://scripts/" + key + ".gdc"
		if not fingerprints.has(filename) or FileAccess.get_sha256(filename) != fingerprints[filename]:
			push_warning("[联机大厅] 正式版文件不匹配，已停用 " + filename)
			return
	_native_overlay = NativeOverlay.mount(folder)
	if not _native_overlay.is_empty():
		_east_overlay = NativeOverlay.mount(folder, true)
		_city_overlay = NativeOverlay.mount(folder, false, true)


func _ready() -> void:
	if not Compatibility.allow(self):
		return
	Engine.set_meta("community_no_empty_yards",true)
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_input(false)
	add_child(_net_tune)
	add_child(CorridorField.new())
	add_child(preload("objective_markers.gd").new())
	if _native_overlay.is_empty():
		print("[联机大厅] 扩展席位未能加载。")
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
	_rebels = int(factions.get("REBELS", -1))
	for id: int in range(int(_map_pick.call("count"))):
		if _map_pick.call("name_of", id) == MAP_NAME:
			_map_id = id
			break
	if -1 in [_map_id, _waiting, _offline, _rts, _conquest, _blue, _red, _rebels]:
		return
	_prepare_cliff_material()
	_east_towns = load("res://scripts/world/east_towns.gd") as Script
	get_tree().node_added.connect(_on_node_added)
	_build_panel()
	_lobby.updated.connect(_lobby_changed)
	_panel.visibility_changed.connect(_update_discovery)
	set_process_input(true)
	set_process(true)
	print("[联机大厅] 多人游戏 → MOD 扩展大厅，或按 F10。")


func _on_node_added(node: Node) -> void:
	if node is VBoxContainer and node.get_script() != null and node.get_script().resource_path == "res://scripts/ui/front_defend_page.gd":
		_bind_defence.call_deferred(node)
		return
	if not node is CanvasLayer or node.get_script() == null:
		return
	var path: String = node.get_script().resource_path
	if path == "res://scripts/ui/campaign_page.gd" and _net.get("role") == _offline:
		_bind_front.call_deferred(node)
	elif path == "res://scripts/ui/tester_menu.gd":
		_clear_front()
		_native_menu.bind.call_deferred(node, _toggle_lobby)
		if not _city_overlay.is_empty():
			_add_custom_maps.call_deferred(node)


var _front_armor: Node

func _bind_defence(page: Control) -> void:
	if not is_instance_valid(page) or _net.get("role") != _offline:
		return
	var menu := page.find_parent("TesterMenu")
	if menu == null or not menu.has_signal("front_defend_pressed"):
		return
	var picker := preload("front_defend.gd").new()
	page.add_child(picker)
	if not menu.is_connected("front_defend_pressed", _start_defence):
		menu.connect("front_defend_pressed", _start_defence)

func _start_defence(options: Object) -> void:
	if _net.get("role") != _offline or not options.has_meta("community_defence"):
		return
	var choice := int(options.get_meta("community_defence"))
	if choice < 2:
		return
	var game := get_tree().current_scene
	_keep_front_local()
	# Retail constructs the defence cfg after dismissing the setup screen.
	for frame in 6:
		await get_tree().process_frame
		if not is_instance_valid(game) or game != get_tree().current_scene or _net.get("role") != _offline:
			return
		var cfg = game.get("cfg")
		if cfg != null and cfg.front_defend:
			_start_front(cfg, choice)
			# The defence loader has already cached the two sides before it
			# yields to build the map. Unit production reads this live roster.
			var roster = game.get_script().get("factions")
			if roster != null and roster.size() >= 2:
				roster[0] = cfg.factions[0]
				roster[1] = cfg.factions[1]
				game.get_script().set("factions", roster)
			return

func _bind_front(page: CanvasLayer) -> void:
	if not is_instance_valid(page) or page.get("_root") == null or _net.get("role") != _offline:
		return
	var picker := preload("frontlines.gd").new()
	picker.setup(page, _start_front)

func _start_front(cfg: Object, choice: int) -> void:
	if _net.get("role") != _offline:
		return
	# Keep the war's player/enemy sides at 0/1. Only the faction roster changes.
	if choice == 3:
		cfg.set_factions(_rebels, _red)
	elif choice == 2:
		cfg.set_factions(_red, _blue)
		_front_armor = get_tree().root.find_child("Mod*_china_armor_preview", false, false)
		if is_instance_valid(_front_armor):
			_front_armor.call("set_china_teams", PackedByteArray([0]), _red)
	elif not cfg.campaign_continue:
		cfg.set_factions(_blue if choice == 0 else _red, _red if choice == 0 else _blue)
	if not cfg.front_defend:
		var supply := preload("front_supply.gd").new()
		supply.setup(get_tree().current_scene, cfg, _net, choice == 2)
	_keep_front_local()

func _keep_front_local() -> void:
	var split := load("res://scripts/core/solo_split.gd") as Script
	if split != null and split.get("on") == true and split.get("is_child") == false:
		_research_split = split
		split.set("on",false)

func _clear_front() -> void:
	if is_instance_valid(_front_armor) and _net.get("role") == _offline:
		_front_armor.call("set_china_teams", PackedByteArray(), _red)
	_front_armor = null


func _prepare_cliff_material() -> void:
	# Provide a fallback only for missing terrain textures.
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
var _research_split: Script

func _restore_research_split() -> void:
	if _research_split != null:
		_research_split.set("on",true)
		_research_split = null
const SOLO_NAMES := ["双河-自制", "沙漠平原-自制", "雪地村落-自制", "钢铁长廊 21:9-自制", "中心城区-自制", "沙漠新城-自制", "河畔首都-自制", "旧城巷战-自制"]
const SOLO_NOTES := ["两道河谷分隔村镇与工业区", "开阔沙地与分散的城镇", "积雪覆盖的林地与村落", "东西走向的狭长工业走廊", "中央广场与密集街区", "沙丘之间的城区与工业园", "河道、秋林与城市街区", "连续街坊、内院小巷与十字广场"]
const SOLO_MAP_IDS := [7,8,9,6,1,11,12,13]
const SOLO_SIZES := [3,2,2,1,2,2,2,2]
const SOLO_DISTANCE := [["1.18 km","1.58 km","2.24 km"],["0.90 km","1.40 km"],["0.90 km","1.40 km"],["1188 × 508 m"],["3 个占领点","5 个占领点"],["城区与工业园","城区、工业园与外围村镇"],["单城河谷","双城河谷"],["504 m · 3 个街口","672 m · 5 个街口"]]

func _add_custom_maps(menu: CanvasLayer) -> void:
	_restore_research_split()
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
	var choice: Button=menu.call("_option",holder,"地图大小","",_cycle_solo.bind(menu))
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
	var map_id: int = SOLO_MAP_IDS[id]
	var pic := TextureRect.new()
	pic.texture=_terrain_preview(map_id,2)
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
	button.set_meta("preview300",pic)

func _fit_solo(menu: CanvasLayer) -> void:
	# A deferred layout pass can outlive the menu when Play closes it.
	if not is_instance_valid(menu) or not menu.is_inside_tree() or menu.is_queued_for_deletion():
		return
	var page := menu.get("_maps_page") as Control
	if not is_instance_valid(page) or not page.is_visible_in_tree():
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
	# Godot validates typed parameters before entering _fit_solo. A fast
	# Start can free this CanvasLayer in the same frame as the page switch.
	_fit_solo_later.call_deferred(menu.get_instance_id())
	menu.remove_meta(SOLO_MAP)
	(menu.get("_size_btn") as Button).show()
	(menu.get_meta("solo_size_row") as Button).hide()

func _fit_solo_later(menu_id: int) -> void:
	var menu := instance_from_id(menu_id) as CanvasLayer
	if menu != null:
		_fit_solo(menu)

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
	var row: Button = menu.get_meta("solo_rows")[pick.x]
	if row.has_meta("preview300"):
		row.get_meta("preview300").texture = _terrain_preview(SOLO_MAP_IDS[pick.x],LobbyState.LARGE+pick.y)
	var label: String=COMMUNITY_SIZE_NAMES[pick.y] if pick.x!=3 else COMMUNITY_SIZE_NAMES[1]
	var style := load("res://scripts/ui/menu_style.gd") as Script
	style.call("set_value",option,label)
	option.disabled=SOLO_SIZES[pick.x]==1
	(menu.get("_size_note") as Label).text=SOLO_NAMES[pick.x]+" · "+SOLO_DISTANCE[pick.x][pick.y]

func _solo_play(map: int, menu: CanvasLayer) -> void:
	var game := get_tree().current_scene
	if game==null:
		return
	game.remove_meta(SOLO_MAP)
	if int(_net.get("role")) != _offline or not is_instance_valid(menu):
		return
	# A separate solo server has no F10 project channel. Also cover installs
	# where the trainer is disabled and therefore cannot keep simulation local.
	if is_instance_valid(_battle) and _battle.tech.local_enabled and not menu.get("spectate"):
		var split := load("res://scripts/core/solo_split.gd") as Script
		if split != null and split.get("on") == true and split.get("is_child") == false:
			_research_split = split
			split.set("on",false)
	# Community maps reuse the generator slot with an empty code. A code
	# submitted by the stock editor always belongs to the native loader.
	var code := str(menu.get("gen_code"))
	if not code.is_empty():
		menu.remove_meta(SOLO_MAP)
		print("[EA MapFix] editor play map=%d code=%s" % [map,code.left(80).strip_escapes()])
		return
	if menu.has_meta(SOLO_MAP) and map == menu.get("map_idx"):
		var pick: Vector2i=menu.get_meta(SOLO_MAP)
		game.set_meta(SOLO_MAP,_configure_solo.bind(pick))

# The demo creates a new config after closing the side page. Supply only
# the chosen community terrain at that point, keeping all original rules.
func _configure_solo(cfg: Object, pick: Vector2i) -> String:
	get_tree().current_scene.call_deferred("remove_meta",SOLO_MAP)
	CentralCity.reset_corridor()
	if pick.x==3:
		CentralCity.configure_corridor(cfg,true,_city_layout,_grass_style,2)
	elif pick.x==7:
		CentralCity.configure_streets(cfg,pick.y==1,_city_layout,_grass_style)
	elif pick.x==4:
		CentralCity.configure(cfg,pick.y==1,_city_layout,_grass_style)
	else:
		CentralCity.configure_community(cfg,pick.x-2 if pick.x>=5 else pick.x,pick.y)
	return String(cfg.get("mapgen"))


func _available_map(id: int) -> bool:
	# MapPick is also the stock network lobby's selector. The solo tester
	# menu has a different index range and a separate playtest whitelist.
	return id >= 0 and id < int(_map_pick.call("count")) and _map_pick.call("offered",id) and _map_pick.call("plays",_rts,id)


func _register_retail_maps() -> void:
	var menu := load("res://scripts/ui/tester_menu.gd") as Script
	var pictures: Variant = menu.get_script_constant_map().MAP_PICTURE
	var order := [_map_id]
	for i in int(_map_pick.call("count")):
		if i != _map_id:
			order.append(i)
	for raw: int in order:
		if not _available_map(raw):
			continue
		var id := LobbyState.Map.VILLAGE if raw == _map_id else LobbyState.STOCK_MAP_OFFSET + raw
		var title := str(_map_pick.call("name_of",raw))
		var generated := bool(_map_pick.call("is_generated",raw))
		var infantry := bool(_map_pick.call("is_infantry",raw))
		var labels := ["小", "中", "大"]
		if raw == _map_id:
			labels.append_array(["七村", "十村"])
		elif generated:
			labels = ["小 · 1.1 km", "中 · 1.5 km", "大 · 2.2 km"]
			if infantry:
				labels.resize(2) # This build's generator normalizes the third size to medium.
		elif _map_pick.call("is_front",raw):
			labels = ["原版固定尺寸"]
		var sizes := PackedInt32Array()
		for idx in labels.size():
			if not generated and labels.size() > 1 and menu.call("size_locked",raw,idx):
				continue
			sizes.append(idx)
		if sizes.is_empty():
			continue
		var path := str(pictures[raw]) if raw < pictures.size() else ""
		if generated:
			_lobby.generators[id] = infantry
		_stock_maps[id] = {"raw":raw, "generated":generated, "infantry":infantry,
			"labels":labels, "picture":path, "note":str(_map_pick.call("note_of",raw))}
		_lobby.stock_sizes[id] = sizes
		_map_picker.add_item(str(STOCK_NAMES.get(title,title))+" · 原版",id)


func _apply_map_code() -> void:
	if _map_picker.disabled:
		return
	var id := _map_picker.get_selected_id()
	if not _imported_code.is_empty():
		_imported_code = ""
		_code_box.clear()
	else:
		var code := _code_box.text.strip_edges().to_upper()
		var spec := _lobby.read_preset(id,code)
		if spec == null:
			_map_note.visible = true
			_map_note.text = "地图码与当前地图类型或尺寸不匹配，仍沿用上次设置。"
			return
		_imported_code = code
		_code_box.text = code
		_map_size.select(_map_size.get_item_index(int(spec.get("size"))))
		_biome.select(int(spec.get("biome")))
	_setup_changed()


func _retail_code(id: int, size: int) -> String:
	var data: Dictionary = _stock_maps[id]
	var towns := id == LobbyState.Map.VILLAGE and size >= 3
	if not data.generated and not towns:
		return ""
	var signature := "%d:%d:%d:%s" % [size,int(_map_seed.value),_biome.selected,_imported_code]
	if data.get("signature","") == signature:
		return data.code
	var gen := load("res://scripts/world/map_gen.gd") as Script
	var spec: RefCounted
	if towns:
		spec = gen.call("from_code",_east_towns.call("code_for",size,300100+size))
	elif not _imported_code.is_empty():
		spec = _lobby.read_preset(id,_imported_code)
	else:
		# MapPick.configure runs the generator. Keep it out of menu startup.
		if data.infantry and not data.has("preset"):
			var temp: Object = _config.new()
			temp.set("mode",_rts)
			data.preset = str(_map_pick.call("configure",temp,data.raw,0))
		spec = gen.call("from_code",data.preset) if data.infantry else gen.call("default_settings")
		if spec != null:
			spec.set("size",size)
			spec.set("seed",int(_map_seed.value))
			spec.set("biome",_biome.selected)
			spec.call("fit")
	if spec == null:
		return ""
	# Retail retries unsuitable layouts on load. Preview the actual accepted
	# layout and send its final code, not the rejected input seed.
	var played: RefCounted = gen.call("played",spec)
	if played == null:
		return ""
	data.signature = signature
	data.code = str(played.call("code"))
	data.seed = int(played.get("seed"))
	return data.code


func _configure_retail(config: Object, id: int, size: int) -> bool:
	if not _stock_maps.has(id) or not _lobby.valid_map(id,size,_match_mode.selected):
		return false
	var data: Dictionary = _stock_maps[id]
	if not _available_map(data.raw):
		return false
	var code := _retail_code(id,size)
	if (data.generated or (id == LobbyState.Map.VILLAGE and size >= 3)) and code.is_empty():
		return false
	# MapPick derives the east towns code from its original input seed.
	config.set("map_seed",int(data.seed) if data.generated else 300100+size)
	_map_pick.call("configure",config,data.raw,size,code,false)
	return (code.is_empty() or str(config.get("mapgen")) == code) and bool(config.get("infantry")) == bool(data.infantry)


func _retail_note(id: int, size: int) -> String:
	if not _stock_maps.has(id):
		return ""
	var data: Dictionary = _stock_maps[id]
	if data.generated:
		var kind := "原版步兵规则" if data.infantry else "原版随机地图"
		var code := _retail_code(id,size)
		if code.is_empty():return "无法生成地图，请更换种子。"
		var adjusted: bool = code != _imported_code if not _imported_code.is_empty() else int(data.seed) != int(_map_seed.value)
		return "%s · %s · %s %s" % [kind,_biome.get_item_text(_biome.selected),"原版校正后的地图码" if adjusted else "地图码",code]
	if id == LobbyState.Map.VILLAGE and size >= 3:
		return "原版东线村庄 · %s · 地图码 %s" % [data.labels[size],_retail_code(id,size)]
	var translated := tr(data.note)
	return translated if translated != data.note else ""


func _retail_preview(id: int, size: int) -> Texture2D:
	var data: Dictionary = _stock_maps[id]
	var sizes: PackedInt32Array = _lobby.stock_sizes[id]
	if size not in sizes:
		size = sizes[0]
	var key := "native_%d_%d" % [id,size]
	var generated: bool = data.generated or (id == LobbyState.Map.VILLAGE and size >= 3)
	var signature := _retail_code(id,size) if generated else ""
	if _preview_cache.has(key) and _preview_cache[key].signature == signature:
		return _preview_cache[key].image
	var image: Texture2D
	if generated or data.picture == "":
		var code := signature
		if not generated:
			var settings: Object = _config.new()
			settings.set("mode",_rts)
			_map_pick.call("configure",settings,data.raw,size,"",false)
			code = str(settings.get("mapgen"))
		if not code.is_empty():
			var gen := load("res://scripts/world/map_gen.gd") as Script
			var spec: RefCounted = gen.call("from_code",code)
			if spec != null:
				var front: Object = gen.call("front_for",spec)
				if front != null:
					var pic := load("res://scripts/ui/map_picture.gd") as Script
					image = pic.call("texture",pic.call("paint",front,spec,340))
	elif id == LobbyState.Map.VILLAGE and size <= 2:
		image = _community_preview(id,size)
	if image == null and not str(data.picture).is_empty() and ResourceLoader.exists(data.picture):
		image = load(data.picture) as Texture2D
	_preview_cache[key] = {"signature":signature, "image":image}
	return image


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
	t.default_font = preload("../community_zh/typeface.gd").face()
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
	_status.text = "已复制本机联机地址，包含端口。"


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
	_panel.visibility_changed.connect(_panel_changed)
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
	title.text = "多人游戏  /  扩展大厅"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.56))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_trainer_notice.text = "已开启多人作弊器功能"
	_trainer_notice.add_theme_color_override("font_color", Color(1.0, 0.79, 0.32))
	header.add_child(_trainer_notice)
	_trainer_notice.hide()
	var proto_badge := PanelContainer.new()
	proto_badge.add_theme_stylebox_override("panel", _make_box(Color(0.14, 0.17, 0.22), Color(0.42, 0.49, 0.58), 12, 1, 10, 3))
	var proto_lbl := Label.new()
	proto_lbl.text = "MOD  " + BUNDLE_VERSION
	proto_lbl.add_theme_font_size_override("font_size", 12)
	proto_lbl.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90))
	proto_badge.add_child(proto_lbl)
	header.add_child(proto_badge)
	_back_button = _button(header, "返回  Esc", _toggle_lobby)
	_style_button(_back_button, Color(0.15, 0.18, 0.22), Color(0.23, 0.27, 0.33), Color(0.34, 0.40, 0.48))
	var codex := _button(header, "单位图鉴", _open_vehicle_codex)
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
	_transport.add_item("Steam 联机")
	_transport.add_item("局域网 / IP 直连")
	_transport.select(1)
	_transport.custom_minimum_size.x = 185
	_transport.item_selected.connect(_transport_selected)
	conn_top.add_child(_transport)
	var hint := Label.new()
	hint.text = "所有玩家需使用相同的游戏版本和整合包"
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90))
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	conn_top.add_child(hint)
	_steam_controls.add_theme_constant_override("separation", 5)
	_steam_code.placeholder_text = "加入时粘贴房主的 Steam 联机码"
	_steam_code.max_length = 32
	_steam_code.clear_button_enabled = true
	_steam_code.text_submitted.connect(func(_text: String): _join())
	_steam_controls.add_child(_steam_code)
	var explanation := _steam_hint
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	explanation.add_theme_font_size_override("font_size",13)
	explanation.add_theme_color_override("font_color", Color("b3c6dc"))
	_steam_controls.add_child(explanation)
	_steam_controls.hide()
	conn_box.add_child(_steam_controls)
	_lan_controls.add_theme_constant_override("separation", 5)
	conn_box.add_child(_lan_controls)
	var local_row := HBoxContainer.new()
	local_row.add_theme_constant_override("separation", 8)
	_lan_controls.add_child(local_row)
	var copy_btn := _button(local_row, "复制本机 IP", _copy_local_address)
	copy_btn.add_theme_font_size_override("font_size", 12)
	_style_button(copy_btn, Color(0.14, 0.22, 0.20), Color(0.19, 0.31, 0.27), Color(0.32, 0.58, 0.48), Color(0.78, 0.96, 0.88))

	_rooms = OptionButton.new()
	_rooms.fit_to_longest_item = false
	_rooms.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_rooms.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	local_row.add_child(_rooms)
	local_row.move_child(_rooms,0)
	_refresh_discovery()
	var endpoint := HBoxContainer.new()
	endpoint.add_theme_constant_override("separation", 8)
	_lan_controls.add_child(endpoint)
	_address = LineEdit.new()
	_address.placeholder_text = "搜不到时填写房主的局域网 IPv4"
	_address.max_length = 21
	_address.text_submitted.connect(func(_text: String): _join())
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	endpoint.add_child(_address)
	_port = SpinBox.new()
	_port.min_value = 1024
	_port.max_value = 65535
	_port.value = DEFAULT_PORT
	_port.custom_minimum_size.x = 104
	_port.tooltip_text = "手动连接使用的 UDP 端口"
	endpoint.add_child(_port)
	var connect_actions := HBoxContainer.new()
	connect_actions.add_theme_constant_override("separation", 10)
	conn_box.add_child(connect_actions)
	_host_button = _button(connect_actions, "创建房间", _host)
	_host_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_host_button, Color(0.48, 0.37, 0.14), Color(0.60, 0.47, 0.19), Color(0.84, 0.70, 0.36), Color(1.0, 0.97, 0.86))
	_join_button = _button(connect_actions, "加入房间", _join)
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
	_status.text = "默认双人合作对抗双 AI。"
	status_bar.add_child(_status)

	_start_hint = Label.new()
	_start_hint.hide()
	_start_hint.size_flags_horizontal = Control.SIZE_SHRINK_END
	_start_hint.add_theme_font_size_override("font_size", 14)
	_start_hint.add_theme_color_override("font_color", Color(1.0, 0.83, 0.51))
	_start_hint.add_theme_stylebox_override("normal", _make_box(Color(0.20, 0.15, 0.09), Color(0.65, 0.48, 0.24), 5, 1, 10, 4))
	var tabs := TabContainer.new()
	var resize_tabs := func():
		var viewport_size := get_viewport().get_visible_rect().size
		column.custom_minimum_size.x = clampf(viewport_size.x - 40.0, 740.0, 990.0)
		var height := clampf(viewport_size.y - (423.0 if _connection.visible else 246.0), 145.0, 480.0)
		if _start_hint.visible:
			height -= _start_hint.get_combined_minimum_size().y + column.get_theme_constant("separation")
		tabs.custom_minimum_size.y = height
	get_viewport().size_changed.connect(resize_tabs)
	_connection.visibility_changed.connect(resize_tabs)
	_start_hint.visibility_changed.connect(resize_tabs)
	resize_tabs.call()
	column.add_child(tabs)
	var seat_scroll := ScrollContainer.new()
	seat_scroll.name = "席位"
	seat_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(seat_scroll)
	var seats_panel := VBoxContainer.new()
	seats_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seats_panel.add_theme_constant_override("separation", 6)
	seat_scroll.add_child(seats_panel)
	_build_seats(seats_panel)
	var settings_scroll := ScrollContainer.new()
	settings_scroll.name = "对局设置"
	settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(settings_scroll)
	_settings = VBoxContainer.new()
	_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings.add_theme_constant_override("separation", 10)
	settings_scroll.add_child(_settings)
	var basic_card := _card(_settings, "战场与模式")
	_allow_observers.button_pressed = true
	_row(basic_card, "允许观战", _allow_observers)
	var adaptive := CheckBox.new()
	adaptive.text = "自动"
	adaptive.tooltip_text = "持续低帧时简化远景与阴影，负载降低后恢复。仅影响本机联机画面，不会取消准备。"
	adaptive.button_pressed = _net_tune.adaptive
	adaptive.toggled.connect(_net_tune.set_adaptive)
	_row(basic_card, "联机性能优化（本机）", adaptive)
	_allow_observers.toggled.connect(func(_on: bool): _setup_changed())
	var econ_card := _card(_settings, "资源与兵员规则")
	var fire_card := _card(_settings, "曲射火力与特殊规则")
	_match_mode = OptionButton.new()
	_match_mode.add_item("2 对 2 · 双队对抗")
	_match_mode.add_item("四人混战 · 各自为战")
	_match_mode.add_item("3 对 3 · 双队对抗")
	_match_mode.add_item("4 对 4 · 双队对抗")
	_match_mode.add_item("5 对 5 · 双队对抗")
	_match_mode.add_item("6 人混战 · 各自为战")
	_match_mode.add_item("8 人混战 · 各自为战")
	_match_mode.select(0)
	_row(basic_card, "对局模式", _match_mode)
	_match_mode.item_selected.connect(_mode_selected)
	var map_scroll := ScrollContainer.new()
	map_scroll.name = "地图选择"
	map_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(map_scroll)
	_manager = preload("mod_manager.gd").new()
	_manager.name = "模组管理器"
	tabs.add_child(_manager)
	_manager.research_saved.connect(_on_research_saved)
	var maps := VBoxContainer.new()
	maps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	maps.add_theme_constant_override("separation", 10)
	map_scroll.add_child(maps)
	var selection := HBoxContainer.new()
	selection.add_theme_constant_override("separation",12)
	maps.add_child(selection)
	var map_card := _card(selection,"战场选择 · 原版与社区地图")
	var controls := map_card.get_parent() as PanelContainer
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.size_flags_stretch_ratio = 1.7
	_map_focus = TextureRect.new()
	_map_focus.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_focus.custom_minimum_size = Vector2(182,196)
	_map_focus.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_focus.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	selection.add_child(_map_focus)
	_map_picker = OptionButton.new()
	_register_retail_maps()
	_map_picker.add_item("中心城区-自制",LobbyState.Map.CENTRAL_CITY)
	_map_picker.set_item_disabled(_map_picker.item_count-1,not _city_available())
	_map_picker.add_item("钢铁长廊 21:9-自制",LobbyState.Map.CORRIDOR)
	_map_picker.set_item_disabled(_map_picker.item_count-1,not _city_available())
	for preset in COMMUNITY_MAP_NAMES.size():
		_map_picker.add_item(COMMUNITY_MAP_NAMES[preset], LobbyState.Map.TWIN + preset)
	_map_picker.add_item("每人一小块地-自制",LobbyState.Map.SMALL_PLOTS)
	_map_picker.add_item(SOLO_NAMES[5],LobbyState.Map.DUNE_CITY)
	_map_picker.add_item(SOLO_NAMES[6],LobbyState.Map.CAPITAL)
	_map_picker.add_item(SOLO_NAMES[7],LobbyState.Map.ALLEYS)
	_map_picker.select(0)
	_row(map_card, "地图", _map_picker)
	_map_picker.item_selected.connect(_map_selected)
	_plot_links = OptionButton.new()
	_plot_links.add_item("宽桥连通中岛（32 米）")
	_plot_links.add_item("纯孤岛无桥")
	_plot_links.item_selected.connect(func(_id: int): _setup_changed())
	_plot_links.tooltip_text = "4/6/8 人或对应组队。岛内自动补给，控制中岛收入翻倍。"
	_row(map_card,"连通",_plot_links)
	_map_size = OptionButton.new()
	_row(map_card, "地图大小", _map_size)
	_biome = OptionButton.new()
	for label in ["冬季","秋季","沙漠"]:
		_biome.add_item(label)
	_row(map_card,"地貌",_biome)
	_biome.item_selected.connect(func(_idx: int): _setup_changed())
	_map_seed = _spin(map_card,"地图种子",1,65535,47112)
	_map_seed.value_changed.connect(func(_value: float): _setup_changed())
	_map_roll = _button(_map_seed.get_parent() as Control,"换一张",func(): _map_seed.value = randi_range(1,65535))
	_code_box = LineEdit.new()
	_code_box.placeholder_text = "粘贴当前类型的原版地图码"
	_code_box.max_length = LobbyState.CODE_BYTES
	_row(map_card,"地图码",_code_box)
	_code_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_box.custom_minimum_size.x = 200
	_code_box.text_submitted.connect(func(_txt: String): _apply_map_code())
	_code_button = _button(_code_box.get_parent() as Control,"导入",_apply_map_code)
	_map_note = Label.new()
	_map_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_map_note.add_theme_color_override("font_color", Color("c2d9e5"))
	map_card.add_child(_map_note)
	_set_map_sizes(LobbyState.LARGE)
	_build_map_tiles(maps)
	_fog = CheckBox.new()
	_fog.text = "开启"
	_fog.button_pressed = true
	_row(basic_card, "战争迷雾", _fog)
	_tickets = _spin(econ_card, "每队起始票数", LobbyState.MIN_TICKETS, LobbyState.MAX_TICKETS, 300)
	_tickets.tooltip_text = "PvP 中，落后方的补给运输收入按「票差 ÷ 领先方票数」增加，最高 +50%。"
	_victory_rule = OptionButton.new()
	_victory_rule.add_item("胜利点数", 0)
	_victory_rule.add_item("推家 · 全部基地失守", 1)
	_victory_rule.tooltip_text = "推家模式下，摧毁或占领敌方全部主基地和前线基地即可获胜。前哨不计入。"
	_row(basic_card, "胜利条件", _victory_rule)
	_victory_rule.item_selected.connect(func(_index: int): _setup_changed())
	_supply = _spin(econ_card, "开局补给", 0, 20000, 1440)
	_player_income = OptionButton.new()
	for pct: int in LobbyState.PLAYER_INCOMES:
		_player_income.add_item(str(pct / 100.0) + "×", pct)
	_player_income.select(_player_income.get_item_index(200))
	_row(econ_card, "玩家运输补给倍率", _player_income)
	_player_income.item_selected.connect(func(_index: int): _setup_changed())
	_ammo_income = OptionButton.new()
	for pct: int in LobbyState.AMMO_INCOMES:
		_ammo_income.add_item("%.1f×" % (pct / 100.0), pct)
	_ammo_income.select(_ammo_income.get_item_index(200))
	_row(econ_card, "弹药箱运输倍率", _ammo_income)
	_ammo_income.item_selected.connect(func(_index: int): _setup_changed())
	for label: String in ["暖色方固定补给收入", "冷色方固定补给收入"]:
		var income := _spin(econ_card, label, 0, LobbyState.TEAM_INCOME_MAX, LobbyState.TEAM_INCOME_DEFAULT)
		income.step = 25
		income.suffix = "%"
		income.tooltip_text = "两队模式下的运输补给收入倍率。仍受每席补给上限限制。"
		income.value_changed.connect(func(_value: float): _setup_changed())
		_side_income.append(income)
	_unit_cap = _spin(econ_card, "每席兵员上限", LobbyState.MIN_UNIT_CAP, LobbyState.MAX_UNIT_CAP, LobbyState.DEFAULT_UNIT_CAP)
	_team_cap = _spin(econ_card, "每阵营兵员上限", 1, 999, LobbyState.DEFAULT_TEAM_CAP)
	_unit_cap.tooltip_text = "每名参战玩家和每个 AI 席位独立计数，包括已出场及正在训练的兵员"
	_base_spacing = _spin(econ_card, "前线基地禁建距离", LobbyState.BASE_SPACING_MIN, LobbyState.BASE_SPACING_MAX, LobbyState.BASE_SPACING_DEFAULT)
	_base_spacing.step = 5
	for multiplier: int in LobbyState.BASE_HP_CHOICES:
		_base_hp.add_item("×%d" % multiplier, multiplier)
	_base_hp.select(_base_hp.get_item_index(3))
	_row(econ_card, "出生基地血量倍率", _base_hp)
	_base_hp.item_selected.connect(func(_i: int): _setup_changed())
	_cadence.text = "开启"
	_cadence.tooltip_text = "全房间使用 20 Hz 物理模拟，每帧最多一步。适合交火时严重掉帧的房间，每个物理步代表 50 毫秒，快速移动的单位可能受影响。"
	_row(econ_card, "大规模交火调度（实验）", _cadence)
	_cadence.toggled.connect(func(_on: bool): _setup_changed())
	_mp_fp.text = "允许载具（F）和单兵（V）操控"
	_mp_fp.tooltip_text = "玩家只能接管己方所辖载具和步兵。共享席位的执政官不可接管战斗单位。"
	_row(econ_card, "第三人称与第一人称", _mp_fp)
	_mp_fp.toggled.connect(func(_on: bool): _setup_changed())
	_mp_trainer.text = "开启"
	_row(econ_card, "多人修改器（F8）", _mp_trainer)
	_mp_trainer.toggled.connect(func(_on: bool):
		_trainer_notice.visible = _mp_trainer.button_pressed
		_setup_changed())
	_base_spacing.suffix = "%"
	_base_spacing.tooltip_text = "按原版禁止建设第二座基地的距离计算，100% 为原版"
	_supply_limit = OptionButton.new()
	for cap: int in LobbyState.SUPPLY_LIMITS:
		_supply_limit.add_item("原版" if cap == 0 else str(cap), cap)
	_supply_limit.select(_supply_limit.get_item_index(LobbyState.SUPPLY_LIMIT_DEFAULT))
	_supply_limit.tooltip_text = "每席每 60 秒通过补给车交货获得的补给上限"
	_row(econ_card, "每席每分钟补给上限", _supply_limit)
	_supply_limit.item_selected.connect(func(_index: int): _setup_changed())
	_fire_cap = CheckBox.new()
	_row(fire_card, "限制每席曲射火力", _fire_cap)
	_gun_cap = _spin(fire_card, "火炮上限", 0, LobbyState.MAX_FIRE_CAP, 3)
	_rocket_cap = _spin(fire_card, "火箭炮上限", 0, LobbyState.MAX_FIRE_CAP, 2)
	_missile_cap = _spin(fire_card, "战术导弹车上限", 0, LobbyState.MAX_FIRE_CAP, 1)
	_scout = CheckBox.new()
	_scout.button_pressed = true
	_row(fire_card, "真人开局获得侦察车", _scout)
	_grace = _spin(fire_card, "备战倒计时（分钟）", 0, 30, 0)
	_grace.step = 0.5
	_peace = OptionButton.new()
	for minutes in [0,1,2,3,5]:
		_peace.add_item(str(minutes),minutes)
	_row(fire_card, "混战和平期（分钟）", _peace)
	_peace.item_selected.connect(func(_i: int): _setup_changed())
	_rtt = CheckBox.new()
	_rtt.button_pressed = true
	_row(fire_card, "实时 RTT 视野", _rtt)
	_rtt.toggled.connect(func(_on: bool): _setup_changed())
	_map_size.item_selected.connect(func(_id: int): _setup_changed())
	for field: SpinBox in [_tickets, _supply, _grace, _unit_cap, _team_cap, _base_spacing, _gun_cap, _rocket_cap, _missile_cap]:
		field.value_changed.connect(func(_value: float): _setup_changed())
	_fog.toggled.connect(func(_on: bool): _setup_changed())
	_fire_cap.toggled.connect(func(_on: bool): _setup_changed())
	_scout.toggled.connect(func(_on: bool): _setup_changed())

	var wave_card := _card(_settings, "合作 PvE 敌军攻势")
	_row(wave_card, "启用敌军波次", _wave_enabled)
	for field: Array in LobbyState.PVE_FIELDS:
		var spin := _spin(wave_card, str(field[0]), field[1], field[2], field[3])
		spin.step = field[4]
		_wave_fields.append(spin)
		spin.value_changed.connect(func(_value: float): _setup_changed())
	for label: String in ["普通", "装甲加强", "合成化精锐"]:
		_wave_bias.add_item(label)
	_row(wave_card, "敌军采购倾向", _wave_bias)
	_wave_enabled.toggled.connect(func(_on: bool): _setup_changed())
	_wave_bias.item_selected.connect(func(_i: int): _setup_changed())
	column.add_child(_start_hint)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 10)
	column.add_child(actions)
	_copy_code = _button(actions, "复制 Steam 联机码", _copy_steam_code)
	_copy_code.tooltip_text = "仅复制到剪贴板。联机码包含房主的 Steam 账号标识，不含地址或密码。"
	_copy_code.hide()
	var ping_hint := Label.new()
	ping_hint.text = "Ctrl + 鼠标中键  ·  战术标点"
	ping_hint.clip_text = true
	ping_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(ping_hint)
	_ready_button = _button(actions, "准备", _toggle_ready)
	_style_button(_ready_button, Color(0.16, 0.30, 0.44), Color(0.22, 0.40, 0.58), Color(0.40, 0.64, 0.86))
	_start_button = _button(actions, "开始对局", _start)
	_style_button(_start_button, Color(0.16, 0.42, 0.26), Color(0.21, 0.54, 0.34), Color(0.40, 0.78, 0.52), Color(0.94, 1.0, 0.95))
	_leave_button = _button(actions, "退出房间", _leave)
	_style_button(_leave_button, Color(0.32, 0.14, 0.14), Color(0.46, 0.19, 0.19), Color(0.68, 0.32, 0.32), Color(1.0, 0.88, 0.88))
	var credits := VBoxContainer.new()
	credits.add_theme_constant_override("separation", 3)
	column.add_child(credits)
	var author := Label.new()
	author.text = "MOD 作者：香草的萌物主"
	credits.add_child(author)
	var rights := Label.new()
	rights.text = "原游戏版权归原作者所有。MOD 社区原创部分随包提供源码，免费非商业使用。第三方素材版权归各自权利人。"
	rights.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rights.add_theme_font_size_override("font_size", 12)
	rights.add_theme_color_override("font_color", Color(0.66, 0.71, 0.77))
	credits.add_child(rights)
	var mod_path := (get_script() as Script).resource_path.get_base_dir()
	var battle_script := load(mod_path.path_join("battle.gd")) as Script
	if battle_script != null:
		_battle = battle_script.new() as Node
		add_child(_battle)
		_battle.tech.local_enabled = _manager.research_enabled()
	_pings = preload("battle_pings.gd").new()
	add_child(_pings)
	_refresh()
	_panel.hide()


func _open_vehicle_codex() -> void:
	var opener: Callable = Engine.get_meta(&"community_vehicle_codex_open", Callable())
	if opener.is_valid():
		opener.call()
	else:
		_status.text = "单位图鉴尚未安装。"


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
			team_title.text = "A 队 · 暖色" if i == 0 else "B 队 · 冷色"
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
		slot.custom_minimum_size.x = 46
		row.add_child(slot)
		_seat_labels.append(slot)
		var archon_box := HBoxContainer.new()
		archon_box.add_theme_constant_override("separation", 4)
		row.add_child(archon_box)
		_seat_archon_boxes.append(archon_box)
		var sub := OptionButton.new()
		for s_idx in 5:
			sub.add_item("%d队" % (s_idx + 1))
		sub.select(i % 2)
		sub.tooltip_text = "同阵营同小组共享基地、单位与资源"
		sub.item_selected.connect(func(_v: int): _setup_changed())
		archon_box.add_child(sub)
		_seat_subgroups.append(sub)
		var role_btn := OptionButton.new()
		role_btn.add_item("原版")
		role_btn.add_item("执政官")
		role_btn.add_item("指挥官")
		role_btn.select(0)
		role_btn.tooltip_text = "原版=全权；执政官=建造与后勤；指挥官=出兵与作战"
		role_btn.item_selected.connect(func(_v: int): _setup_changed())
		archon_box.add_child(role_btn)
		_seat_roles.append(role_btn)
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
		mode_ai.add_item("原版")
		mode_ai.add_item("改进原版")
		mode_ai.select(1)
		mode_ai.tooltip_text = "该电脑席位的指挥模式"
		mode_ai.item_selected.connect(func(_i: int): _setup_changed())
		ai_box.add_child(mode_ai)
		_seat_commanders.append(mode_ai)
		var units := OptionButton.new()
		units.add_item("全单位（正常）")
		units.add_item("不出载具")
		units.tooltip_text = "不采购作战载具、运兵车或飞机。保留补给与工程车辆。"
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
		sup.tooltip_text = "该 AI 席位的补给倍率（%）"
		sup.value_changed.connect(func(_v: float): _setup_changed())
		ai_box.add_child(sup)
		_seat_ai_supply.append(sup)
		var faction := OptionButton.new()
		for caption in FACTION_LABELS:
			faction.add_item(caption)
		faction.set_item_tooltip(LobbyState.Army.CHINA, "中国装备目录，独立型号与采购价。")
		faction.set_item_tooltip(LobbyState.Army.REBELS, "原版叛军，保留原版建筑、征召和装备规则。")
		faction.item_selected.connect(_choose_faction.bind(i))
		row.add_child(faction)
		_seat_factions.append(faction)
		var state := Label.new()
		state.custom_minimum_size.x = 64
		state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(state)
		_seat_statuses.append(state)
		var ai_colour := _colour_picker()
		ai_colour.tooltip_text = "电脑席位颜色，由房主设置"
		ai_colour.item_selected.connect(_choose_ai_colour.bind(i))
		row.add_child(ai_colour)
		_ai_colour_pickers.append(ai_colour)
		var mode := OptionButton.new()
		for label in ["开放", "AI", "关闭"]:
			mode.add_item(label)
		mode.item_selected.connect(_change_slot.bind(i))
		row.add_child(mode)
		_seat_modes.append(mode)
		_seat_buttons.append(_button(row, "入座", _choose_seat.bind(i)))
	_watch_button = _button(panel, "进入观战席", _choose_seat.bind(LobbyState.WATCH))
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
	caption.text = "我的颜色"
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


func _panel_changed() -> void:
	_backdrop.visible = _panel.visible
	Engine.set_meta("lobby299_visible",_panel.visible)
	if _panel.visible:
		_native_menu.capture()
	else:
		_native_menu.release()


func _toggle_lobby() -> void:
	var game := _menu()
	if game == null:
		return
	if _panel.visible:
		if _room != Room.NONE:
			_status.text = "退出房间后可返回原版多人游戏。"
			return
		_panel.hide()
		return
	if _room == Room.NONE:
		if _net.get("role") != _offline:
			return
		_party.clear()
		if _native_menu.busy() and not _party.select_party(_native_menu.private_lobby(), ROOM_BUILD):
			return
	if not _settings_initialized:
		_settings_initialized = true
		var grace := get_tree().root.find_child("Mod*_ai_grace", false, false)
		if is_instance_valid(grace) and grace.get("conf") is Dictionary:
			_grace.value = float(grace.get("conf").get("grace_minutes", 0))
	if _room == Room.NONE:
		_steam_available = SteamRooms.supported(game, _net.get("session"))
		_transport.set_item_disabled(0, not _steam_available)
		if _party.active():
			if not _steam_available:
				_party.clear()
				return
			_transport.select(0)
		elif not _picked_transport or not _steam_available:
			_transport.select(0 if _steam_available else 1)
		_show_transport()
	_sync_room()
	_refresh()
	_panel.show()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or _menu()==null:
		return
	var ke := event as InputEventKey
	if _panel.visible and ke.keycode == KEY_ESCAPE:
		var codex := get_tree().root.find_child("Mod*_vehicle_codex",false,false)
		if is_instance_valid(codex) and is_instance_valid(codex.get("_root")) and codex.get("_root").visible:
			return
	elif ke.keycode != KEY_F10 and not (ke.ctrl_pressed and ke.keycode == KEY_L):
		return
	_toggle_lobby()
	get_viewport().set_input_as_handled()


func _transport_selected(index: int) -> void:
	if _room!=Room.NONE or _party.active():return
	_picked_transport=true
	_transport.select(0 if index==0 and _steam_available else 1)
	_show_transport()


func _steam_mode() -> bool:
	return _transport.selected==0 and _steam_available


func _show_transport() -> void:
	var steam := _steam_mode()
	_lan_controls.visible = not steam
	_steam_controls.visible = steam
	_steam_code.visible = not _party.active()
	_host_button.visible = not _party.active() or _party.owner
	_join_button.visible = not _party.active() or not _party.owner
	if _party.active():
		_host_button.text = "为当前私密房开启 MOD"
		_join_button.text = "加入当前私密房的 MOD 对局"
		_steam_hint.text = "已关联原版 Steam 私密房，无需联机码。请先用原版邀请好友，再由房主开启 MOD，所有人到这里选席、准备。"
		_status.text = "请使用相同版本的整合包。退出 MOD 后可返回原版私密房。"
		_update_discovery()
		return
	_host_button.text = "创建 Steam 房间" if steam else "创建局域网房间"
	_join_button.text = "用联机码加入" if steam else "加入局域网房间"
	if steam:
		_steam_hint.text = "最多 %d 名真人（含观战），其他席位可用 AI。联机码包含房主的 Steam 账号标识，请仅私发给同局玩家。" % (int(_net.get("session").get("max_peers"))+1)
	_status.text = "使用游戏原生 Steam 传输。先创建房间，再分享联机码。" if steam else ("支持同一局域网或虚拟局域网。" if _steam_available else "Steam 未连接，当前使用局域网或 IP 直连。")
	_update_discovery()


func _my_steam_id() -> int:
	var game := _menu()
	var link := game.get_node_or_null("SteamLink") if game!=null else null
	return int(link.get("my_id")) if is_instance_valid(link) and link.get("on")==true else 0


func _copy_steam_code() -> void:
	if not _using_steam or _room!=Room.HOST:return
	var code := SteamRooms.encode(_my_steam_id(),ROOM_BUILD)
	if code.is_empty():
		_status.text="Steam 已离线，请重新登录后建房。"
		return
	DisplayServer.clipboard_set(code)
	_status.text="Steam 联机码已复制。请私发给同版本的好友。"


func _host() -> void:
	_connect_room(Room.HOST, "")


func _update_discovery() -> void:
	set_process(true)
	var wanted: bool = _panel.visible and not _steam_mode() and _room == Room.NONE and _net.get("role") == _offline and _menu() != null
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
			var name := str(info.get("name", "房间")).replace("\n", " ").replace("\r", " ").left(32)
			_rooms.add_item("%02d  ·  %s" % [_rooms.item_count + 1, name])
			var index := _rooms.item_count - 1
			_rooms.set_item_metadata(index, address)
			if address == previous:
				_rooms.select(index)
	if _rooms.item_count == 0:
		var bind_failed := is_instance_valid(_scan_session) and _scan_session.get("_listen") == null
		_rooms.add_item("等待局域网搜索，可手动输入 IPv4" if bind_failed else "正在搜索局域网 / 虚拟局域网房间…")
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
	if _party.active():
		if not _party.owner:
			_connect_room(Room.GUEST, "", _party.owner_id)
		return
	if _steam_mode():
		var host_id := SteamRooms.decode(_steam_code.text,ROOM_BUILD)
		if host_id==0:
			_status.text="联机码无效或版本不一致，请复制同版本房主的完整联机码。"
			return
		if host_id==_my_steam_id():
			_status.text="不能加入自己的房间。"
			return
		_connect_room(Room.GUEST,"",host_id)
		return
	var address := _address.text.strip_edges()
	if address.is_empty():
		address = _selected_address()
	if address.is_empty():
		_status.text = "还未找到房间。请让房主先开房，或直接输入房主的局域网 IPv4。"
		return
	var port := int(_port.value)
	if address.contains(":"):
		var endpoint := address.split(":", true, 2)
		if endpoint.size() != 2 or not endpoint[1].is_valid_int():
			_status.text = "请输入房主的局域网 IPv4 或 IPv4:端口。"
			return
		port = int(endpoint[1])
		if not _valid_port(port):
			_status.text = "联机端口应在 %d–%d 之间。" % [int(_port.min_value), int(_port.max_value)]
			return
		address = endpoint[0]
	if address.is_valid_ip_address() and not address.contains(":"):
		_port.value = port
		_connect_room(Room.GUEST, address)
		return
	_status.text = "请填写房主的局域网 IPv4 地址（如 26.x.x.x 或 192.168.x.x）。"


func _connect_room(room: Room, address: String, steam_host: int = 0) -> void:
	var game := _menu()
	if game == null or _room != Room.NONE or _net.get("role") != _offline:
		return
	var session: Node = _net.get("session")
	var net_game := game.get_node_or_null("NetGame")
	if session == null or net_game == null or not net_game.has_method("_check_schema"):
		_status.text = "原版联机组件尚未就绪。"
		return
	if _party.active():
		var problem := _party.problem()
		if not problem.is_empty():
			_status.text = problem
			return
		if not _steam_mode() or (room == Room.HOST) != _party.owner or (room == Room.GUEST and steam_host != _party.owner_id):
			return
	elif _native_menu.busy():
		_status.text = "请先退出当前原版房间。"
		return
	net_game.call("_check_schema")
	_stop_discovery()
	var port := int(_port.value)
	var nickname := LobbyState.steam_nickname(game)
	session.set("my_name", nickname.left(24) if not nickname.is_empty() else ("房主" if room == Room.HOST else "玩家"))
	var result: int
	var steam := _steam_mode()
	if steam:
		if not SteamRooms.supported(game,session):
			_status.text="Steam 已断开，可以切换到局域网连接。"
			return
		result = SteamRooms.connect_peer(session, room==Room.HOST, steam_host)
		if result == OK and room==Room.HOST:
			session.set("host_versus",false)
	elif room == Room.HOST:
		result = session.call("host", port, false, false)
		if result == OK:
			# The native session survives a match and keeps its previous 1v1 flag.
			session.set("host_versus", false)
			result = _expand_enet_host(session, port)
			if result != OK:
				session.call("stop", "无法开启扩展席位房间。")
	else:
		result = session.call("join", address, port)
	if result != OK:
		_status.text = "Steam 连接失败 · " + error_string(result) if steam else "连接失败（UDP %d）。%s" % [port, error_string(result)]
		_refresh()
		_update_discovery()
		return
	_using_steam = steam
	_session = session
	var channel := "Steam 私密房" if _party.active() else ("Steam 联机码" if steam else "局域网")
	var transport := session.get("_peer") as MultiplayerPeer
	var driver := transport.get_class() if is_instance_valid(transport) else "连接中"
	print("[联机大厅] %s · %s · %s · %s" % [BUNDLE_VERSION,channel,"房主" if room == Room.HOST else "客机",driver])
	_session.set_meta("community_observer_room", true)
	if room == Room.HOST:
		_rtt.set_pressed_no_signal(true)
		_session.set_meta("community_lobby_version", ROOM_BUILD)
		if _party.active():
			_party.announce()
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
		_status.text = "Steam 房间已创建，可复制联机码。" if steam else "已开房，UDP %d。" % port
	else:
		var timeout := int(_net.get_script_constant_map().get("STEAM_JOIN_GIVE_UP_S",90.0)*1000.0)+5000 if steam else 20000
		_join_deadline = Time.get_ticks_msec() + timeout
		_status.text = "正在建立连接…"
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
			if _party.active() and not _party.allows_peer(_session.get("_peer"), int(id)):
				continue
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
		int(_missile_cap.value), int(_scout.button_pressed and not _lobby.generators.get(_map_picker.get_selected_id(),false)), 1, 0, 1,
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
	rules.append(int(_team_cap.value))
	rules.append(int(_mp_fp.button_pressed))
	for i in LobbyState.MAX_PLAYERS:
		var independent := _free_for_all() or (_lobby.slots[i] == LobbyState.Slot.COMPUTER and _lobby.occupant(i)==0)
		var sub := i % maxi(1,LobbyState.side_size(_match_mode.selected)) if independent else _seat_subgroups[i].selected
		rules.append(LobbyState.encode_archon(sub,0 if independent else _seat_roles[i].selected))
	rules.append(int(_manager.research_enabled()))
	rules.append(int(_map_seed.value))
	rules.append(_biome.selected)
	LobbyState.append_code(rules,_imported_code)
	return rules


func _first_ai_seat() -> int:
	var computers := _lobby.resolved_ai_colours()
	for i in _seat_limit():
		if computers.has(i):
			return i
	return -1


func _show_setup(values: PackedInt32Array) -> void:
	_manager.follow_host(values[LobbyState.RESEARCH_RULE] if _room == Room.GUEST else -1)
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
	_map_seed.set_value_no_signal(values[LobbyState.SEED_RULE])
	_biome.select(values[LobbyState.BIOME_RULE])
	_imported_code = LobbyState.code_of(values)
	_code_box.text = _imported_code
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
	_team_cap.set_value_no_signal(values[LobbyState.TEAM_CAP_RULE])
	_base_spacing.set_value_no_signal(values[LobbyState.BASE_SPACING_RULE])
	_base_hp.select(_base_hp.get_item_index(values[LobbyState.BASE_HP_RULE]))
	_cadence.set_pressed_no_signal(values[LobbyState.CADENCE_RULE] != 0)
	_mp_fp.set_pressed_no_signal(values[LobbyState.FP_RULE] == 1)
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
	if values.size() >= LobbyState.ARCHON_RULE + LobbyState.MAX_PLAYERS:
		for i in LobbyState.MAX_PLAYERS:
			var av := int(values[LobbyState.ARCHON_RULE + i])
			_seat_subgroups[i].select(LobbyState.archon_subgroup(av))
			_seat_roles[i].select(LobbyState.archon_role(av))


func _city_available() -> bool:
	return _city_layout >= 0 and _grass_style >= 0


func _set_map_sizes(size: int) -> void:
	_map_size.clear()
	var plots := _map_picker.get_selected_id() == LobbyState.Map.SMALL_PLOTS
	_plot_links.get_parent().visible = plots
	var id := _map_picker.get_selected_id()
	var generated := _stock_maps.has(id) and bool(_stock_maps[id].generated)
	_code_box.get_parent().visible = generated
	if _stock_maps.has(id):
		var labels: Array = _stock_maps[id].labels
		for idx: int in _lobby.stock_sizes[id]:
			_map_size.add_item(labels[idx],idx)
	elif plots:
		for label in ["标准 · 130 m","大 · 150 m","超大 · 150 m"]:
			_map_size.add_item(label,LobbyState.LARGE+_map_size.item_count)
	elif _map_picker.get_selected_id() == LobbyState.Map.CENTRAL_CITY:
		_map_size.add_item("大", LobbyState.LARGE)
		_map_size.set_item_tooltip(0, "3 个占领点")
		_map_size.add_item("特大", LobbyState.EXTRA_LARGE)
		_map_size.set_item_tooltip(1, "5 个占领点")
	elif _map_picker.get_selected_id() == LobbyState.Map.CORRIDOR:
		_map_size.add_item("超大 1188×508", LobbyState.EXTRA_LARGE)
	elif _map_picker.get_selected_id() >= LobbyState.Map.TWIN:
		var twin := _map_picker.get_selected_id() == LobbyState.Map.TWIN
		var widths := [1.18, 1.58, 2.24] if twin else [0.90, 1.40]
		for i in widths.size():
			_map_size.add_item(COMMUNITY_SIZE_NAMES[i], LobbyState.LARGE + i)
			if _map_picker.get_selected_id() >= LobbyState.Map.DUNE_CITY:
				_map_size.set_item_tooltip(i,SOLO_DISTANCE[5+_map_picker.get_selected_id()-LobbyState.Map.DUNE_CITY][i])
			else:
				_map_size.set_item_tooltip(i, "约 %.2f 公里见方" % widths[i])
	var index := _map_size.get_item_index(size)
	if index < 0 or _map_size.is_item_disabled(index):
		index = maxi(0, _map_size.get_item_index(LobbyState.LARGE))
	_map_size.select(index)


func _map_selected(_index: int) -> void:
	_imported_code = ""
	_code_box.clear()
	_set_map_sizes(_map_size.get_selected_id())
	_sync_map_tiles()
	_setup_changed()


func _sync_room() -> void:
	if _room == Room.HOST and not _starting and _menu() != null:
		_lobby.sync_room(_waiting_peers(), _setup())


func _on_research_saved(enabled: bool) -> void:
	if is_instance_valid(_battle):
		_battle.tech.local_enabled = enabled
	_setup_changed()


func _setup_changed() -> void:
	_sync_room()
	_refresh()


func _mode_selected(mode: int) -> void:
	if _room == Room.NONE:
		_lobby.configure_slots(mode)
	elif _room == Room.HOST and _session.get("clients").size() >= LobbyState.player_limit(mode) + LobbyState.OBSERVERS:
		_match_mode.select(_lobby.mode)
		_setup_changed()
		return
	if not LobbyState.free_for_all(mode):
		var side_sz := maxi(LobbyState.side_size(mode), 1)
		for i in LobbyState.MAX_PLAYERS:
			_seat_subgroups[i].select(i % side_sz)
			_seat_roles[i].select(0)
	_setup_changed()


func _free_for_all() -> bool:
	return LobbyState.free_for_all(_match_mode.selected)


func _seat_limit() -> int:
	return LobbyState.player_limit(_match_mode.selected)


func _seat_caption(seat: int) -> String:
	if _free_for_all():
		return "%d 队" % (seat + 1)
	var team := LobbyState.team_for_seat(seat, _match_mode.selected)
	return "%s%d 席" % ["A" if team == 0 else "B", seat % LobbyState.side_size(_match_mode.selected) + 1]


func _peers_changed() -> void:
	if _room == Room.HOST and not _starting:
		var clients: Dictionary = _session.get("clients")
		var peer := _session.get("_peer") as MultiplayerPeer
		if _party.active() and _menu() != null and not _lobby.starting and peer != null:
			for id in clients.keys():
				if int(clients[id].get("stage",-1)) == _waiting and not _party.allows_peer(peer, int(id)):
					peer.disconnect_peer(int(id))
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
	var has_archon_coop := false
	if not free_for_all:
		var seen_groups := {}
		for idx in _seat_limit():
			if _seat_roles[idx].selected != 0:
				has_archon_coop = true
				break
			var g_key := Vector2i(LobbyState.team_for_seat(idx, layout), _seat_subgroups[idx].selected)
			if seen_groups.has(g_key) and (_lobby.occupant(idx) != 0 or _lobby.slots[idx] == LobbyState.Slot.COMPUTER):
				has_archon_coop = true
				break
			seen_groups[g_key] = true
	_seating_hint.text = "每席各自一队，可独立选择乌军或俄军。" if free_for_all else ("执政官合作：同阵营同小组共享基地、单位与资源（执政官=建造/后勤，指挥官=出兵/作战）。" if has_archon_coop else "同队共用装备；可将多席设为同小组（如 A·1队）并选执政官/指挥官开启合作。")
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
		var archon_vis := not free_for_all and (id != 0 or kind == LobbyState.Slot.OPEN)
		_seat_archon_boxes[i].visible = archon_vis
		_seat_subgroups[i].disabled = not editable
		_seat_roles[i].disabled = not editable
		if archon_vis:
			var side_prefix := "A·" if team == 0 else "B·"
			for s_idx in 5:
				_seat_subgroups[i].set_item_text(s_idx, "%s%d队" % [side_prefix, s_idx + 1])
				_seat_subgroups[i].set_item_disabled(s_idx, s_idx >= side_size)
			if _seat_subgroups[i].selected >= side_size:
				_seat_subgroups[i].select(i % maxi(side_size, 1))
		_seat_modes[i].visible = editable and id == 0 and not free_for_all
		_seat_factions[i].select(_lobby.team_factions[team])
		_seat_factions[i].tooltip_text = "此队装备" if free_for_all else "全队装备，同队一起切换"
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
		_seat_buttons[i].text = "已入座" if id != 0 and id == me else "入座"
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
			_seat_names[i].text = "开局由 AI 补位" if free_for_all else ["等待玩家", "电脑", "已关闭"][kind]
			_seat_statuses[i].text = ""
		else:
			var player: Dictionary = _lobby.players[id]
			var label := _lobby.display_name(id)
			if id == me:
				label += "（你）"
			_seat_names[i].text = label
			_seat_colours[i].modulate = LobbyState.PALETTE[int(player.colour)]
			_seat_statuses[i].text = "等待开始" if _lobby.starting else ["同步中", "未准备", "已准备"][player.state]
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
	_observer_names.text = "观战席 %d/%d  %s" % [watchers.size(),LobbyState.OBSERVERS,"、".join(watchers)] if _lobby.observers_allowed() else "房主已关闭观战"
	_waiting_players.visible = not waiting.is_empty()
	_waiting_players.text = "未入座  " + "、".join(waiting)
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
		return "本图支持 4/6/8 人混战或 2v2、3v3、4v4。"
	if not _lobby.valid_map(_map_picker.get_selected_id(),_map_size.get_selected_id(),_match_mode.selected):
		return "地图尺寸或人数不适用，请更换地图或对局规模。"
	var picked := _map_picker.get_selected_id()
	if _lobby.generators.has(picked) and _retail_code(picked,_map_size.get_selected_id()).is_empty():
		return "原版地图生成失败，请更换种子或重置地图码。"
	if _party.active():
		var issue := _party.problem()
		if not issue.is_empty():
			return issue
		var size := _party.members().size()
		if size > int(_session.get("max_peers")) + 1:
			return "私密房人数超出原版 Steam 连接上限，更多真人可使用局域网。"
		if size != peers.size() + 1:
			return "等待原版私密房的所有成员进入 MOD 扩展大厅。"
	if _mp_fp.button_pressed and not is_instance_valid(get_tree().root.find_child("Mod*_vehicle_first_person",false,false)):
		return "请先在模组管理器开启载具第一人称并重启游戏。"
	if not _free_for_all():
		var groups := {}
		var settings := _setup()
		for i in _seat_limit():
			if not _active_seat(i):
				continue
			var encoded := int(settings[LobbyState.ARCHON_RULE+i])
			var group := Vector2i(LobbyState.team_for_seat(i,_match_mode.selected),LobbyState.archon_subgroup(encoded))
			var role := LobbyState.archon_role(encoded) if _lobby.occupant(i)!=0 else -1
			if not groups.has(group):
				groups[group] = []
			groups[group].append(role)
		for group: Vector2i in groups:
			var roles: Array = groups[group]
			var group_name := "%s·%d队" % ["A" if group.x == 0 else "B", group.y + 1]
			if -1 in roles and roles.size()>1:
				return "%s 有电脑占用，请将真人玩家调到其他小组。" % group_name
			if 0 not in roles and -1 not in roles and not (1 in roles and 2 in roles):
				var missing := "指挥官" if LobbyState.ArchonRole.PRODUCER in roles else "执政官"
				return "%s 缺少%s。合作请将两人设为同一小组，独立游玩请都选「原版」。" % [group_name, missing]

	if _session.get("clients").size() != peers.size():
		return "等待正在连接的玩家。"
	if LobbyState.Army.CHINA in _lobby.team_factions:
		var armor := get_tree().root.find_child("Mod*_china_armor_preview", false, false)
		if armor == null or not armor.has_method("set_china_teams"):
			return "中国阵营需要安装中国装甲载具 MOD。"
	if _free_for_all():
		return "" if _lobby.all_ready() else "等待所有玩家入座并准备。"
	var side_size := LobbyState.side_size(_match_mode.selected)
	for first in [0, side_size]:
		if not _active_seat(first):
			return "A 队和 B 队都需要至少一个席位。"
		for seat in range(first + 1, first + side_size):
			if _active_seat(seat) and not _active_seat(seat - 1):
				return "%s 有人上场时，请先填满 %s。" % [_seat_caption(seat), _seat_caption(seat - 1)]
	if _lobby.slots.has(LobbyState.Slot.COMPUTER) and _battle == null:
		return "合作对局组件未能加载。"
	for player: Dictionary in _lobby.players.values():
		if player.seat == -1:
			return "等待所有玩家入座。"
	if not _lobby.all_ready():
		return "等待所有玩家准备。"
	return ""


func _refresh() -> void:
	var idle: bool = _room == Room.NONE and _net.get("role") == _offline
	var editable := idle or (_room == Room.HOST and not _starting and _menu() != null)
	_connection.visible = _room == Room.NONE
	_back_button.visible = _room==Room.NONE
	_copy_code.visible = _room==Room.HOST and _using_steam and not _party.active()
	_transport.disabled = not idle or _party.active()
	_steam_code.editable = idle
	_port.editable = idle
	_address.editable = idle
	_rooms.disabled = not idle
	_plot_links.disabled = not editable
	var use_code := not _imported_code.is_empty()
	var manual := _lobby.generators.has(_map_picker.get_selected_id()) and not use_code
	_map_seed.get_parent().visible = manual
	_biome.get_parent().visible = manual
	_code_box.editable = editable and not use_code
	_code_button.text = "重置" if use_code else "导入"
	_code_button.disabled = not editable
	_map_size.disabled = not editable or use_code or _map_size.item_count <= 1
	_map_picker.disabled = not editable
	_map_seed.editable = editable
	_map_roll.disabled = not editable
	_biome.disabled = not editable
	_sync_map_tiles()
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
	_mp_fp.disabled = not editable
	_mp_trainer.disabled = not editable
	_match_mode.disabled = not editable
	var room_size: int = _session.get("clients").size() + 1 if _room == Room.HOST else 0
	for mode in _match_mode.item_count:
		_match_mode.set_item_disabled(mode, room_size > LobbyState.player_limit(mode) + LobbyState.OBSERVERS or (mode==4 and _map_picker.get_selected_id()==LobbyState.Map.SMALL_PLOTS))
	for field in [_tickets, _supply, _unit_cap, _team_cap]:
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
	_scout.disabled = not editable or bool(_lobby.generators.get(_map_picker.get_selected_id(),false))
	for field: SpinBox in [_gun_cap, _rocket_cap, _missile_cap]:
		field.editable = editable and _fire_cap.button_pressed
	_host_button.disabled = not idle
	_join_button.disabled = not idle
	_ready_button.disabled = _room == Room.NONE or _starting or not _lobby.can_prepare()
	_ready_button.visible = _room != Room.NONE
	if _lobby.starting:
		_ready_button.text = "等待开始"
	elif _room != Room.NONE and int(_lobby.players.get(_lobby.local_peer(),{}).get("seat",-1)) == LobbyState.WATCH:
		_ready_button.text = "观战 · 自动准备"
	else:
		_ready_button.text = "取消准备" if _room != Room.NONE and _lobby.is_ready(_lobby.local_peer()) else "准备"
	_start_button.disabled = true
	_start_button.visible = _room == Room.HOST
	_leave_button.disabled = _starting or _room == Room.NONE
	_leave_button.visible = _room != Room.NONE
	_refresh_seats(editable)
	var problem := ""
	if _room == Room.HOST and not _starting and not _lobby.starting and _menu() != null:
		var peer := _session.get("_peer") as MultiplayerPeer
		var count: int = _session.get("clients").size()
		var capacity := _seat_limit() + LobbyState.OBSERVERS
		if _using_steam:
			capacity = mini(capacity, int(_session.get("max_peers")) + 1)
		if peer != null:
			peer.refuse_new_connections = count + 1 >= capacity
		problem = _start_problem(_waiting_peers())
		_start_button.disabled = not problem.is_empty() or _menu() == null
		var ready_text := "所有玩家已准备。"
		var bots := _seat_limit() - _lobby.players.size() + _lobby.observer_count()
		if _free_for_all() and bots > 0:
			ready_text = "所有玩家已准备，开局补入 %d 支 AI 队伍。" % bots
		var label := "Steam · 真人 %d / %d" % [count + 1, capacity] if _using_steam else "UDP %d" % int(_port.value)
		_status.text = label + "  ·  " + (ready_text if problem.is_empty() else problem)
	elif _room == Room.GUEST and _lobby.revision > 0:
		_status.text = "等待开始，房主正在加载对局…" if _lobby.starting else ("已进入观战席，等待房主开始。" if int(_lobby.players.get(_lobby.local_peer(),{}).get("seat",-1)) == LobbyState.WATCH else "已加入房间。准备后等待房主开始。")
	_start_hint.text = problem
	_start_hint.visible = not problem.is_empty()


func _process(_delta: float) -> void:
	var in_menu := _menu() != null
	if _room == Room.NONE and _net.get("role") == _offline and is_instance_valid(_battle):
		var world := get_tree().current_scene
		var cfg: Object = world.get("cfg") if is_instance_valid(world) and world.has_method("net_build_match") else null
		var live: bool = not in_menu and cfg != null and is_instance_valid(world.get("supply")) and not world.get("match_over")
		if live and get_tree().paused and world.get("sim_time") <= 0.0:
			live = false
		_battle.update_solo_smoke(world if live and (cfg.get("mode") == _rts or cfg.has_meta("defilade_sandbox")) and not cfg.get("tutorial") and not cfg.get("backdrop") else null)
	if not in_menu:
		_panel.hide()
	if in_menu and _room!=Room.NONE and not _starting and not _panel.visible and not _lobby.starting:
		_panel.show()
	if is_instance_valid(_scan_session) and _scan_session.get("_listen") == null and Time.get_ticks_msec() >= _scan_retry_at:
		_listen_lan()
		_refresh_discovery()
	if in_menu and _room != Room.NONE and not _starting and not _lobby.starting and _party.poll_due():
		var issue := _party.problem()
		if not issue.is_empty():
			_session.call("stop", issue)
			return
		if _room == Room.HOST:
			_peers_changed()
	_lobby.tick()
	if _room != Room.GUEST or _join_deadline == 0 or not is_instance_valid(_session):
		return
	if _lobby.revision > 0:
		print("[联机大厅] 已同步席位与规则，共 %d 名玩家。" % _lobby.players.size())
		_join_deadline = 0
	elif Time.get_ticks_msec() >= _join_deadline:
		var connected := int(_session.get("stage")) == _waiting
		var reason := "Steam 连接超时，请确认房主仍在线且已开启扩展房间。" if _using_steam else "连接超时，请确认双方在同一局域网或虚拟局域网。"
		_session.call("stop", "大厅同步超时，请确认房主也在使用 %s。" % BUNDLE_VERSION if connected else reason)
	elif int(_session.get("stage")) == _waiting:
		_status.text = "正在同步席位和玩家信息…"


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
	if not _lobby.valid_map(map,size,_match_mode.selected):
		return
	var free_for_all := _free_for_all()
	var layout := _match_mode.selected
	var teams := _seat_limit() if free_for_all else 2
	if _stock_maps.has(map):
		CentralCity.reset_corridor()
		if not _configure_retail(match_settings,map,size):
			_status.text = "原版地图设置无效，请重新选择地图或更换种子。"
			return
	elif map == LobbyState.Map.CORRIDOR:
		if not _city_available():
			_status.text = "21:9 长廊地图未能加载，请重新安装整合包。"
			return
		CentralCity.configure_corridor(match_settings, size == LobbyState.EXTRA_LARGE, _city_layout, _grass_style, teams)
	else:
		CentralCity.reset_corridor()
		if map == LobbyState.Map.SMALL_PLOTS:
			CentralCity.plots_setup(match_settings,_city_layout,_grass_style,_seat_limit(),free_for_all,size,_plot_links.selected==0)
		elif map == LobbyState.Map.ALLEYS:
			CentralCity.configure_streets(match_settings,size==LobbyState.EXTRA_LARGE,_city_layout,_grass_style)
		elif map >= LobbyState.Map.TWIN:
			CentralCity.configure_community(match_settings, map - LobbyState.Map.TWIN - int(map >= LobbyState.Map.DUNE_CITY), size - LobbyState.LARGE)
		elif map == LobbyState.Map.CENTRAL_CITY:
			if not _city_available():
				_status.text = "中心城区未能加载，请重新安装整合包。"
				return
			CentralCity.configure(match_settings, size == LobbyState.EXTRA_LARGE, _city_layout, _grass_style)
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
	var launch_rules := _setup()
	var resolved := LobbyState.resolve_forces(layout, _lobby.slots, launch_rules, _lobby.players)
	var seat_forces: Array = resolved["seat_force"]
	counts = resolved["team_counts"]
	var group_humans := {}
	for index in _seat_limit():
		if not _active_seat(index):
			continue
		if _lobby.occupant(index) != 0:
			var g_team := LobbyState.team_for_seat(index, layout)
			var g_force := int(seat_forces[index])
			group_humans[Vector2i(g_team, g_force)] = true
	for index in _seat_limit():
		if not _active_seat(index):
			continue
		var team := LobbyState.team_for_seat(index, layout)
		var force := int(seat_forces[index])
		var name: String = _seats.call("seat_name", team, force)
		seat_places[name] = force
		var id := _lobby.occupant(index)
		if id == 0:
			if not group_humans.has(Vector2i(team, force)):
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
				clients[id]["archon301"] = 0 if free_for_all else LobbyState.archon_role(launch_rules[LobbyState.ARCHON_RULE+index])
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
	var native_factions := [_blue, _red, _red, _rebels]
	for team in teams:
		armies.append(native_factions[_lobby.team_factions[team]])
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
		if _battle.has_method("set_archon_role"):
			var my_seat := int(_lobby.players[LobbyState.HOST].seat)
			var my_role := LobbyState.ArchonRole.NONE
			if not free_for_all and my_seat >= 0 and my_seat < _seat_limit():
				my_role = LobbyState.archon_role(int(launch_rules[LobbyState.ARCHON_RULE + my_seat]))
			_battle.call("set_archon_role", my_role)
	_bind_ffa_leave(game,clients if free_for_all else {})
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
	var roster_rules := _lobby.rules if _lobby.rules.size() >= LobbyState.ARCHON_RULE + LobbyState.MAX_PLAYERS else _setup()
	var resolved := LobbyState.resolve_forces(layout, _lobby.slots, roster_rules, _lobby.players)
	var seat_forces: Array = resolved["seat_force"]
	var names := {} if LobbyState.free_for_all(layout) else {0: "暖色队", 1: "冷色队"}
	for index in _seat_limit():
		if not _active_seat(index):
			continue
		var team := LobbyState.team_for_seat(index, layout)
		var force := int(seat_forces[index])
		var seat: String = _seats.call("seat_name", team, force)
		var id := _lobby.occupant(index)
		var colour: int = computers[index] if id == 0 else _lobby.players[id].colour
		if not picks.has(seat):
			picks[seat] = colour
		if LobbyState.free_for_all(layout):
			names[team] = _colour_team_name(colour)
		if _lobby.team_factions[team] == LobbyState.Army.CHINA and not china_teams.has(team):
			china_teams.append(team)
		var role_tag := ""
		if not LobbyState.free_for_all(layout) and id != 0 and roster_rules.size() > LobbyState.ARCHON_RULE + index:
			var r := LobbyState.archon_role(int(roster_rules[LobbyState.ARCHON_RULE + index]))
			if r == LobbyState.ArchonRole.PRODUCER:
				role_tag = " [执政官]"
			elif r == LobbyState.ArchonRole.FIGHTER:
				role_tag = " [指挥官]"
		rows.append({
			"seat": seat, "side": team, "force": force, "open": id == 0,
			"name": (_lobby.display_name(id) + role_tag) if id != 0 else "", "me": id == _lobby.local_peer(),
			"host": id == LobbyState.HOST, "col": LobbyState.PALETTE[colour],
		})
	_colours.set("picked", picks)
	_colours.set("lobby_palette", LobbyState.PALETTE.duplicate())
	if offer.get("community_china_teams") is PackedByteArray:
		china_teams = offer["community_china_teams"].duplicate()
	for team: int in china_teams:
		if not names.has(team):
			continue
		names[team] += " · 中国"
	if is_instance_valid(_china_armor) and _china_armor.has_method("set_china_teams"):
		_china_armor.call("set_china_teams", china_teams, _red)
	if not _city_overlay.is_empty():
		_colours.set_meta("defilade_team_names", names)
	_team_roster.set("test_rows", rows)
	_match_roster = true


func _colour_team_name(colour: int) -> String:
	return COLOUR_LABELS[colour] + "色队"


func _guest_match_offered(desc: Dictionary) -> void:
	if _room == Room.GUEST:
		if _lobby.revision == 0 or _lobby.rules.size() != LobbyState.RULE_COUNT:
			_session.call_deferred("stop", "对局设置尚未完整同步，请确认双方使用同版扩展大厅。")
			return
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
			if _battle.has_method("set_archon_role"):
				var my_seat := int(_lobby.players.get(_lobby.local_peer(), {}).get("seat", -1))
				var my_role := LobbyState.ArchonRole.NONE
				if not LobbyState.free_for_all(layout) and my_seat >= 0 and my_seat < LobbyState.player_limit(layout) and _lobby.rules.size() > LobbyState.ARCHON_RULE + my_seat:
					my_role = LobbyState.archon_role(int(_lobby.rules[LobbyState.ARCHON_RULE + my_seat]))
				_battle.call("set_archon_role", my_role)
		_lobby.starting = true
		_show_match_roster(desc)
		_refresh()


# The stock all-human versus handler awards a team win on any live peer
# leaving. In a free-for-all each peer represents only one independent side.
func _bind_ffa_leave(game: Node, clients: Dictionary) -> void:
	_restore_ffa_leave()
	if clients.is_empty() or not is_instance_valid(game.get("net_game")):return
	var handler := Callable(game.net_game, "_on_client_left")
	if not _session.is_connected("client_left",handler):return
	for peer in clients:
		_ffa_peer_teams[peer] = int(clients[peer].get("team",-1))
	_session.disconnect("client_left",handler)
	_native_leave = handler
	_session.connect("client_left",_ffa_left)


func _ffa_left(peer: int, who: String, was_live: bool) -> void:
	var game := get_tree().current_scene
	var team := int(_ffa_peer_teams.get(peer,-1))
	_ffa_peer_teams.erase(peer)
	if not was_live or _room!=Room.HOST or not is_instance_valid(game) or game.get("cfg")==null or game.cfg.backdrop or game.cfg.teams<=2:
		if _native_leave.is_valid():_native_leave.call(peer,who,was_live)
		return
	# Other client_left handlers still clean up their own replication queues.
	# Watching or previously eliminated players have no remaining side to lose.
	if game.match_over or team<0 or team>=game.cfg.teams:return
	var sides: Script = _battle._three_sides
	if sides.call("active",game) and not sides.call("is_out",team):
		sides.call("knock_out",game,team,"已离开对局")


func _restore_ffa_leave() -> void:
	if is_instance_valid(_session) and _session.is_connected("client_left",_ffa_left):
		_session.disconnect("client_left",_ffa_left)
		if _native_leave.is_valid() and not _session.is_connected("client_left",_native_leave):
			_session.connect("client_left",_native_leave)
	_native_leave = Callable()
	_ffa_peer_teams.clear()


func _match_ended(_reason: String) -> void:
	_restore_ffa_leave()
	CentralCity.plots_reset()
	if is_instance_valid(_battle): _battle.call("end_cadence")
	if is_instance_valid(_china_armor) and _china_armor.has_method("set_china_teams"):
		_china_armor.call("set_china_teams", PackedByteArray(), _red)
	_china_armor = null
	if _room == Room.GUEST:
		_lobby.starting = false
	if is_instance_valid(_battle):
		if _battle.has_method("release_archon"):
			_battle.call("release_archon")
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
		_session.call("stop", "已退出房间。")


func _closed(reason: String) -> void:
	_party.withdraw()
	var was_host := _room == Room.HOST
	print("[联机大厅] 已关闭扩展会话。")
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
	_using_steam = false
	_steam_code.clear()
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
	_status.text = reason if not reason.is_empty() else "房间已关闭。"
	set_process(true)
	_refresh()
	_update_discovery()


func _exit_tree() -> void:
	_restore_research_split()
	_party.clear()
	_native_menu.release()
	if Engine.has_meta("lobby299_visible"):Engine.remove_meta("lobby299_visible")
	Engine.remove_meta("community_no_empty_yards")
	if not _native_overlay.is_empty():
		DirAccess.remove_absolute(_native_overlay)
	if not _east_overlay.is_empty():
		DirAccess.remove_absolute(_east_overlay)
	if not _city_overlay.is_empty():
		DirAccess.remove_absolute(_city_overlay)

func _build_map_tiles(parent: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	parent.add_child(grid)
	for i in _map_picker.item_count:
		var tile := Button.new()
		var id := _map_picker.get_item_id(i)
		tile.name = "Terrain%d" % id
		tile.custom_minimum_size = Vector2(0,90)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.clip_text = true
		tile.toggle_mode = true
		tile.add_theme_font_size_override("font_size",13)
		tile.tooltip_text = _map_picker.get_item_text(i)
		tile.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.expand_icon = true
		for state: String in ["normal","hover","pressed","hover_pressed","disabled"]:
			var skin := StyleBoxFlat.new()
			var on := state.contains("pressed")
			skin.bg_color = Color("28443e") if on else Color("1b2934")
			skin.border_color = Color("79dfb1") if on else (Color("83adce") if state == "hover" else Color("354b59"))
			skin.set_border_width_all(2 if on else 1)
			skin.set_corner_radius_all(6)
			skin.set_content_margin_all(8)
			tile.add_theme_stylebox_override(state,skin)
		tile.pressed.connect(_choose_tile.bind(i))
		_map_tiles.append(tile)
		grid.add_child(tile)
	_map_focus.visibility_changed.connect(_sync_map_tiles)

func _choose_tile(i: int) -> void:
	if not _map_picker.disabled and not _map_picker.is_item_disabled(i):
		_map_picker.select(i)
		_map_selected(i)
		var scroll := _map_picker.find_parent("地图选择") as ScrollContainer
		if scroll != null:
			scroll.scroll_vertical = 0
	_sync_map_tiles()

func _sync_map_tiles() -> void:
	# Refreshes also occur while the original game builds a map. Never run
	# MapGen or create lobby textures in that path.
	if not _map_focus.is_visible_in_tree() or _starting or _lobby.starting or _menu() == null:
		return
	for i in _map_tiles.size():
		var tile := _map_tiles[i]
		var active := _map_picker.selected == i
		if active or tile.icon == null:
			var preview := _terrain_preview(_map_picker.get_item_id(i),_map_size.get_selected_id() if active else LobbyState.LARGE)
			if tile.icon != preview:
				tile.icon = preview
		if active:
			_map_focus.texture = tile.icon
			_map_note.text = _retail_note(_map_picker.get_selected_id(),_map_size.get_selected_id())
			_map_note.visible = not _map_note.text.is_empty()
		tile.disabled = _map_picker.disabled or _map_picker.is_item_disabled(i)
		tile.set_pressed_no_signal(active)
		tile.text = ("✓  " if active else "") + _map_picker.get_item_text(i)


# Baked by MapPicture.paint, TownPlan and plots_setup with the same seeds as play.
var _preview_cache := {}
var _map_focus: TextureRect
func _terrain_preview(id: int, size: int) -> Texture2D:
	if _stock_maps.has(id):
		return _retail_preview(id,size)
	return _community_preview(id,size)


func _community_preview(id: int, size: int) -> Texture2D:
	if id == LobbyState.Map.CORRIDOR:
		size = LobbyState.EXTRA_LARGE
	elif id == LobbyState.Map.VILLAGE:
		size = clampi(size,0,LobbyState.EXTRA_LARGE)
	else:
		size = clampi(size,LobbyState.LARGE,LobbyState.SUPER_LARGE if id in [LobbyState.Map.SMALL_PLOTS,LobbyState.Map.TWIN] else LobbyState.EXTRA_LARGE)
	var key := "map_%d_%d" % [id,size]
	if id == LobbyState.Map.SMALL_PLOTS:
		var count := _seat_limit()
		if count not in [4,6,8]:
			return null
		key += "_%d_%d" % [count,int(_plot_links.selected==0)]
	if not _preview_cache.has(key):
		var path: String = get_script().resource_path.get_base_dir().path_join("previews/"+key+".png")
		if not FileAccess.file_exists(path):
			return null
		var img := Image.load_from_file(path)
		if img == null:
			return null
		img.generate_mipmaps()
		_preview_cache[key] = ImageTexture.create_from_image(img)
	return _preview_cache[key]
