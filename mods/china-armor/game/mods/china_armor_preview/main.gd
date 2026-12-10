extends CanvasLayer

## Model IDs and compatible simulation chassis.
const MODELS := {
	"99ag": ["99A式主战坦克", "T90"],
	"ztz20": ["百式坦克", "T72"],
	"zbl08ag": ["08式步战车", "BMP"],
	"pgz09ag": ["09式自行高炮", "SAM"],
	"scud": ["东风-11战术导弹", "SCUD"],
	"ms2017": ["猛士 2017", "KOZAK"],
	"plz05ag": ["05式自行榴弹炮", "ARTILLERY"],
	"z10ag": ["直-10武装直升机", "APACHE"],
}
## 面板与浮层用的名字：中文端是游戏里显示的型号，英文端用制式代号。
const TITLES := {
	"99ag": ["99A式主战坦克", "ZTZ-99A"],
	"ztz20": ["百式坦克", "Type 100"],
	"zbl08ag": ["08式步战车", "ZBL-08"],
	"pgz09ag": ["09式自行高炮", "PGZ-09"],
	"scud": ["东风-11战术导弹", "DF-11"],
	"ms2017": ["猛士 2017", "Mengshi 2017"],
	"plz05ag": ["05式自行榴弹炮", "PLZ-05"],
	"z10ag": ["直-10武装直升机", "Z-10"],
	"z20": ["直-20运输直升机", "Z-20"],
}
const CARD_TOOLS := {"TANK": "99ag", "T90": "99ag", "T72": "ztz20", "BMP": "zbl08ag", "SAM": "pgz09ag",
	"KOZAK": "ms2017", "ARTILLERY": "plz05ag", "SCUD": "scud", "HIND": "z10ag", "APACHE": "z10ag", "BLACKHAWK": "z20"}
const PREVIEW := &"ChinaArmorVisual"
const STOCK_CAMO_PATH := "res://shaders/technical_camo.gdshader"
const SOURCE_PAINT_PREFIX := "Source green paint - "
const FLAK_PIVOTS := ["GunL", "GunR", "EjectL", "EjectR"]
const APS_CHARGES := &"defilade_aps_charges"
const APS_CAPACITY := 4
const APS_RANGE := 18.0
const EXTERNAL_ATGM := &"defilade_external_atgm"

class VehicleRig:
	var hull: Node3D
	var visual: Node3D
	var turret: Node3D
	var gun: Node3D
	var rack: Node3D
	var missile: Node3D
	var main_rotor: Node3D
	var tail_rotor: Node3D
	var wheels: Array[Node3D] = []
	var native_turret: Node3D
	var native_gun: Node3D
	var native_rack: Node3D
	var native_launcher: Node
	var native_main_rotor: Node3D
	var native_tail_rotor: Node3D
	var original_air_defence: Node
	var flak: Node
	var flak_pivots: Array[Node3D] = []
	var atgm_exit: Marker3D
	var original_atgm_exit: Marker3D
	var original_shells: Vector2i
	var original_artillery: Node
	var tracked_artillery: Node
	var visual_elapsed := 0.0
	var wheel_radius := 1.0
	var saved_visibility := {}
	var key: String

	func _init(root: Node3D, model_key: String) -> void:
		visual = root
		key = model_key
		turret = visual.find_child("Turret", true, false) as Node3D
		gun = visual.find_child("Gun", true, false) as Node3D
		rack = visual.find_child("Launcher", true, false) as Node3D
		missile = visual.find_child("Missile", true, false) as Node3D
		main_rotor = visual.find_child("MainRotor", true, false) as Node3D
		tail_rotor = visual.find_child("TailRotor", true, false) as Node3D
		for part: MeshInstance3D in visual.find_children("Wheel*", "MeshInstance3D", true, false):
			wheels.append(part)
			wheel_radius = part.get_aabb().size.y * 0.5

	func bind(vehicle: Node3D, model: Node3D, asset_scale: float) -> void:
		hull = vehicle
		wheel_radius = maxf(wheel_radius * asset_scale, 0.05)
		if key == "scud":
			native_launcher = hull.get_node_or_null("ScudLauncher")
			native_rack = model.find_child("Canister", true, false) as Node3D
		elif key == "z10ag":
			native_main_rotor = model.find_child("MainRotor", true, false) as Node3D
			native_tail_rotor = model.find_child("TailRotor", true, false) as Node3D
		else:
			if key == "plz05ag":
				native_launcher = hull.get("launcher") as Node
			native_turret = model.find_child("Turret", true, false) as Node3D
			if native_turret != null:
				native_gun = native_turret.get_node_or_null("Gun") as Node3D
				if key == "pgz09ag" and native_gun == null:
					native_gun = native_turret.get_node_or_null("GunL") as Node3D
					var defence := hull.get_node_or_null("AirDefence")
					if native_gun == null and defence != null:
						native_gun = defence.get("_elev") as Node3D
			if key == "zbl08ag":
				native_turret = hull.get("_mg") as Node3D
				var guns: Object = hull.get("bmp_guns")
				if guns != null:
					native_gun = guns.get("gun") as Node3D
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			saved_visibility[part.get_instance_id()] = part.visible
			part.hide()

	func update(delta: float) -> void:
		if is_instance_valid(turret) and is_instance_valid(native_turret):
			turret.rotation.y = native_turret.rotation.y
		elif is_instance_valid(turret) and key == "plz05ag" and is_instance_valid(native_launcher):
			turret.rotation.y = float(native_launcher.get("_yaw"))
		if is_instance_valid(gun) and is_instance_valid(native_gun):
			gun.rotation.x = -native_gun.rotation.x
		elif is_instance_valid(gun) and key == "plz05ag" and is_instance_valid(native_launcher):
			gun.rotation.x = -float(native_launcher.get("_elev"))
		if is_instance_valid(main_rotor) and is_instance_valid(native_main_rotor):
			main_rotor.rotation.y = native_main_rotor.rotation.y
		if is_instance_valid(tail_rotor) and is_instance_valid(native_tail_rotor):
			tail_rotor.rotation.x = -native_tail_rotor.rotation.x
		if is_instance_valid(rack) and is_instance_valid(native_rack):
			rack.rotation.x = -native_rack.rotation.x
		if is_instance_valid(missile) and is_instance_valid(native_launcher):
			missile.visible = int(native_launcher.get("rounds")) > 0
		if not wheels.is_empty() and not is_zero_approx(float(hull.get("_speed"))):
			var spin := float(hull.get("_speed")) * delta / wheel_radius
			for wheel: Node3D in wheels:
				wheel.rotation.x = wrapf(wheel.rotation.x + spin, -PI, PI)

	func demonstrate(phase: float) -> void:
		if turret != null:
			turret.rotation.y = sin(phase) * 0.78
		if gun != null:
			gun.rotation.x = -sin(phase * 1.5) * 0.19
		if rack != null:
			rack.rotation.x = -(0.5 - 0.5 * cos(phase)) * 1.2
		if main_rotor != null:
			main_rotor.rotation.y = wrapf(phase * 5.0, -PI, PI)
		if tail_rotor != null:
			tail_rotor.rotation.x = wrapf(-phase * 9.0, -PI, PI)
		for wheel: Node3D in wheels:
			wheel.rotation.x = wrapf(phase * 3.5, -PI, PI)


var _panel: PanelContainer
var _selection_name: Label
const CARD_TEXT_GROUP := &"defilade_china_card_text"
var _scenes := {}
var _bounds := {}
var _kinds := {}
var _hulls: Array
var _restored := {}
var _gallery_rigs: Array[VehicleRig] = []
var _gallery_time := 0.0
var _gallery_animated := false
var _battle_enabled := false
var _next_check := 0.0
var _net: Script
var _game_script: Script
var _china_teams := PackedByteArray()
var _china_types := {}
var _models_by_id := {}
var _catalog := {}
var _figures := {}
var _summon_team := -1
var _summon_key := ""
var _foreign_hulls := 0
var _entity_script: Script
var _support_script: Script
var _bmpt_script: Script
var _red_faction := -1
var _vehicle_script: Script
var _stock_camo: Shader
var _stock_camo_enabled := false
var _pla_textures_ready := false
var _tex_camo_albedo: ImageTexture
var _tex_camo_normal: ImageTexture
var _tex_camo_rough: ImageTexture
var _tex_stealth_albedo: ImageTexture
var _tex_stealth_normal: ImageTexture
var _tex_stealth_rough: ImageTexture
var _tex_metal_albedo: ImageTexture
var _tex_metal_normal: ImageTexture
var _tex_rubber_albedo: ImageTexture
var _tex_rubber_normal: ImageTexture
var _rocket: Script
var _intercept: Script
var _rocket_event := -1
var _zh := false
var _icons := {}
var _icon_nodes := {}
var _icon_original := {}
var _tool_cards := {}
var _icon_timer := 0.0


func _ready() -> void:
	layer = 190
	get_tree().node_added.connect(_track_card_text)
	for type_name in ["Label", "Button"]:
		for control in get_tree().root.find_children("*", type_name, true, false):
			_track_card_text(control)
	set_process(false)
	set_physics_process(false)
	process_physics_priority = -10
	_zh = TranslationServer.get_locale().begins_with("zh")
	_selection_name = Label.new()
	_selection_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_selection_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_selection_name.add_theme_constant_override("outline_size", 6)
	_selection_name.add_theme_color_override("font_outline_color", Color(0.05, 0.07, 0.08))
	add_child(_selection_name)
	_selection_name.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_selection_name.offset_top = 72.0
	_selection_name.hide()
	var vehicle := load("res://scripts/vehicles/vehicle.gd") as Script
	_net = load("res://scripts/core/net.gd") as Script
	_rocket = load("res://scripts/weapons/rocket.gd") as Script
	_intercept = load("res://scripts/weapons/flak_intercept.gd") as Script
	if _intercept != null:
		_rocket_event = int(_intercept.get_script_constant_map().get("What", {}).get("TOW", -1))
	_game_script = load("res://scripts/core/game.gd") as Script
	if ResourceLoader.exists(STOCK_CAMO_PATH):
		_stock_camo = load(STOCK_CAMO_PATH) as Shader
	if vehicle != null:
		var constants := vehicle.get_script_constant_map()
		_kinds = constants.get("Kind", {})
		_hulls = vehicle.get("HULL")
	_vehicle_script = vehicle
	var factions := load("res://scripts/core/faction.gd") as Script
	_red_faction = int(factions.get_script_constant_map().Kind.RED)
	Engine.set_meta("community_himars_round",load(OS.get_executable_path().get_base_dir().path_join("mods/russian_armor/himars_round.gd")))
	_support_script = load(OS.get_executable_path().get_base_dir().path_join("mods/russian_armor/support_vehicle.gd"))
	_bmpt_script = load(OS.get_executable_path().get_base_dir().path_join("mods/russian_armor/bmpt.gd"))
	_entity_script = load(OS.get_executable_path().get_base_dir().path_join("mods/china_armor_preview/china_vehicle.gd")) as Script
	_catalog = _entity_script.get_script_constant_map().CATALOG
	for key: String in _catalog:
		var item: Dictionary = _catalog[key]
		_models_by_id[int(item.id)] = key
		_china_types[int(item.chassis)] = key
	_china_types[int(_kinds.TANK)] = "99ag"
	_china_types[int(_kinds.HIND)] = "z10ag"
	Engine.set_meta("community_vehicle_factory", new_hull)
	Engine.set_meta("community_china_trainer", self)
	Engine.set_meta("community_china_figure", draw_figure)
	for key: String in _catalog.keys() + ["bmpt","himars","pantsir","d30"]:
		var path := OS.get_executable_path().get_base_dir().path_join("mods/russian_armor/%s-silhouette.png" % key if key in ["bmpt","pantsir","himars","d30"] else "mods/china_armor_preview/assets/silhouettes/%s.png" % key)
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			_figures[key] = ImageTexture.create_from_image(img)
	Engine.set_meta("community_vehicle_reader", read_hull)
	set_china_teams(_china_teams, -1)
	print("[中国装甲预览] F9 打开 %d 辆载具预览" % MODELS.size())
	if "--china-armor-check" in OS.get_cmdline_user_args():
		call_deferred(&"_check_imports")
	elif "--china-armor-battle-check" in OS.get_cmdline_user_args():
		call_deferred(&"_check_battle")


func _exit_tree() -> void:
	# Drop the engine-owned texture references while the renderer is still alive.
	for key: String in ["community_himars_round", "community_china_figure", "community_china_trainer", "community_card_textures", "community_vehicle_factory", "community_vehicle_reader",
			"community_catalog_prices", "community_catalog_orders", "community_catalog_slots",
			"community_china_teams", "community_china_labels", "community_china_kinds",
			"community_unit_prices", "community_z10_name", "community_z20_name"]:
		if Engine.has_meta(key):
			Engine.remove_meta(key)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		if _panel == null:
			_build_gallery()
		else:
			_panel.visible = not _panel.visible
		get_viewport().set_input_as_handled()


func _title(key: String) -> String:
	var pair: Array = TITLES.get(key, ["", ""])
	return String(pair[0] if _zh else pair[1])


## 把一张单位卡上的条目名换成中国型号的名字后，卡面图标也该是模型本身。
func _track_card_text(node: Node) -> void:
	if node is BaseButton and node.get_script() != null and "_image" in node and "tool" in node and "texture" in node:
		node.add_to_group(CARD_TEXT_GROUP)


func _refresh_card_icons() -> void:
	for node in get_tree().get_nodes_in_group(CARD_TEXT_GROUP):
		var key := str(_tool_cards.get(int(node.get("tool")), ""))
		var face := node.get("_image") as TextureRect
		if key.is_empty() or face == null:
			continue
		if not _icons.has(key):
			_ensure_icon(key)
		if face.texture == _icons.get(key) and face.texture != null:
			face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			continue
		if not _icons.has(key):
			continue
		var instance := node.get_instance_id()
		if not _icon_nodes.has(instance):
			_icon_original[instance] = [node.get("texture"), face.stretch_mode]
		_icon_nodes[instance] = key
		node.set("texture", _icons[key])
		face.texture = _icons[key]
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if node.get("_face") != null:
			node.get("_face").queue_redraw()


func _ensure_icon(key: String) -> void:
	var path := OS.get_executable_path().get_base_dir().path_join("mods/russian_armor/%s-card.png" % key if key in ["bmpt","pantsir","himars","d30"] else "mods/china_armor_preview/assets/cards/%s.png" % key)
	var img := Image.load_from_file(path)
	if img != null and not img.is_empty():
		_icons[key] = ImageTexture.create_from_image(img)


func _restore_card_icons() -> void:
	for instance: int in _icon_nodes:
		if not is_instance_id_valid(instance):
			continue
		var card := instance_from_id(instance) as Control
		var face := card.get("_image") as TextureRect
		if face != null:
			card.set("texture", _icon_original[instance][0])
			face.texture = _icon_original[instance][0]
			face.stretch_mode = _icon_original[instance][1]
	_icon_nodes.clear()
	_icon_original.clear()


func _load_model(key: String) -> PackedScene:
	if _scenes.has(key):
		return _scenes[key]
	var path := OS.get_executable_path().get_base_dir().path_join("mods/china_armor_preview/assets/%s.glb" % key)
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		push_warning("[中国装甲预览] 无法导入 " + path)
		return null
	var root := document.generate_scene(state) as Node3D
	if root == null:
		return null
	var box := AABB()
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var transform := Transform3D.IDENTITY
		var node: Node3D = part
		while node != root:
			transform = node.transform * transform
			node = node.get_parent() as Node3D
		var part_box := transform * part.get_aabb()
		box = box.merge(part_box) if box.has_volume() else part_box
	if not box.has_volume():
		root.free()
		return null
	_enhance_pla_materials(root, key, box)
	var packed := PackedScene.new()
	var error := packed.pack(root)
	root.free()
	if error != OK:
		return null
	_bounds[key] = box
	_scenes[key] = packed
	return packed


func _instantiate_model(key: String) -> Node3D:
	var packed := _load_model(key)
	if packed == null:
		return null
	return packed.instantiate() as Node3D


func _make_normal_texture(sz: int, height_b: PackedByteArray, strength: float) -> ImageTexture:
	var out := PackedByteArray()
	out.resize(sz * sz * 4)
	var mask: int = sz - 1
	for y: int in sz:
		var ym: int = (y - 1) & mask
		var yp: int = (y + 1) & mask
		var row: int = y * sz
		var row_m: int = ym * sz
		var row_p: int = yp * sz
		for x: int in sz:
			var xm: int = (x - 1) & mask
			var xp: int = (x + 1) & mask
			var hl: float = float(height_b[row + xm]) / 255.0
			var hr: float = float(height_b[row + xp]) / 255.0
			var hu: float = float(height_b[row_m + x]) / 255.0
			var hd: float = float(height_b[row_p + x]) / 255.0
			var nx: float = (hl - hr) * strength
			var ny: float = (hu - hd) * strength
			var nz: float = 1.0
			var inv_len: float = 1.0 / sqrt(nx * nx + ny * ny + nz * nz)
			var o4: int = (row + x) * 4
			out[o4] = int(clampf((nx * inv_len * 0.5 + 0.5) * 255.0, 0.0, 255.0))
			out[o4 + 1] = int(clampf((ny * inv_len * 0.5 + 0.5) * 255.0, 0.0, 255.0))
			out[o4 + 2] = int(clampf((nz * inv_len * 0.5 + 0.5) * 255.0, 0.0, 255.0))
			out[o4 + 3] = 255
	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, out)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _ensure_pla_textures() -> void:
	if _pla_textures_ready:
		return
	_pla_textures_ready = true

	# 1) PLA Woodland Digital Armor Camo (256x256 seamless RGBA8)
	var n_macro := FastNoiseLite.new()
	n_macro.seed = 99104
	n_macro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_macro.frequency = 0.045
	n_macro.fractal_octaves = 2
	var img_macro: Image = n_macro.get_seamless_image(32, 32, false, false, 0.25)
	if img_macro.get_format() != Image.FORMAT_L8:
		img_macro.convert(Image.FORMAT_L8)
	img_macro.resize(256, 256, Image.INTERPOLATE_NEAREST)

	var n_micro := FastNoiseLite.new()
	n_micro.seed = 20771
	n_micro.noise_type = FastNoiseLite.TYPE_CELLULAR
	n_micro.frequency = 0.09
	n_micro.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	var img_micro: Image = n_micro.get_seamless_image(64, 64, false, false, 0.25)
	if img_micro.get_format() != Image.FORMAT_L8:
		img_micro.convert(Image.FORMAT_L8)
	img_micro.resize(256, 256, Image.INTERPOLATE_NEAREST)

	var n_grime := FastNoiseLite.new()
	n_grime.seed = 55319
	n_grime.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_grime.frequency = 0.035
	n_grime.fractal_octaves = 4
	var img_grime: Image = n_grime.get_seamless_image(256, 256, false, false, 0.25)
	if img_grime.get_format() != Image.FORMAT_L8:
		img_grime.convert(Image.FORMAT_L8)

	var macro_b: PackedByteArray = img_macro.get_data()
	var micro_b: PackedByteArray = img_micro.get_data()
	var grime_b: PackedByteArray = img_grime.get_data()

	var camo_data := PackedByteArray()
	camo_data.resize(256 * 256 * 4)
	var bump_data := PackedByteArray()
	bump_data.resize(256 * 256)
	var rough_data := PackedByteArray()
	rough_data.resize(256 * 256 * 4)

	var stealth_data := PackedByteArray()
	stealth_data.resize(256 * 256 * 4)
	var stealth_bump := PackedByteArray()
	stealth_bump.resize(256 * 256)
	var stealth_rough := PackedByteArray()
	stealth_rough.resize(256 * 256 * 4)

	for y: int in 256:
		var seam_y: bool = (y == 0 or y == 128 or y == 129)
		var edge_y: bool = (y == 1 or y == 127 or y == 130)
		var sub_y: bool = (y == 64 or y == 192)
		var bolt_y: bool = ((y % 64) == 6 or (y % 64) == 58)
		for x: int in 256:
			var idx: int = y * 256 + x
			var m1: float = float(macro_b[idx]) / 255.0
			var m2: float = float(micro_b[idx]) / 255.0
			var gr: float = float(grime_b[idx]) / 255.0
			var v: float = m1 * 0.68 + m2 * 0.32

			# Authentic muted PLA woodland digital camo palette (sRGB)
			var cr: float
			var cg: float
			var cb: float
			if v < 0.27:
				cr = 0.16; cg = 0.20; cb = 0.15 # Deep pine shadow
			elif v < 0.56:
				cr = 0.24; cg = 0.29; cb = 0.20 # Dark olive drab
			elif v < 0.77:
				cr = 0.31; cg = 0.37; cb = 0.24 # Army olive green
			elif v < 0.90:
				cr = 0.43; cg = 0.41; cb = 0.30 # Muted khaki tan
			else:
				cr = 0.13; cg = 0.14; cb = 0.13 # Tactical charcoal fleck

			# Subtle surface dirt & weathering modulation
			var dust: float = clampf((gr - 0.5) * 0.26, -0.07, 0.08)
			cr = clampf(cr + dust * 1.05, 0.04, 0.85)
			cg = clampf(cg + dust * 0.95, 0.04, 0.85)
			cb = clampf(cb + dust * 0.75, 0.04, 0.85)

			var seam_x: bool = (x == 0 or x == 128 or x == 129)
			var edge_x: bool = (x == 1 or x == 127 or x == 130)
			var sub_x: bool = (x == 64 or x == 192)
			var bolt_x: bool = ((x % 64) == 6 or (x % 64) == 58)
			var h: float = 0.54 + (gr - 0.5) * 0.22
			var rg: float = 0.79 + (gr - 0.5) * 0.18

			if seam_x or seam_y:
				cr *= 0.64; cg *= 0.64; cb *= 0.64
				h = 0.16
				rg = 0.92
			elif edge_x or edge_y:
				cr = minf(cr * 1.08 + 0.02, 0.85)
				cg = minf(cg * 1.08 + 0.02, 0.85)
				cb = minf(cb * 1.06 + 0.015, 0.85)
				h = 0.62
				rg = 0.68
			elif sub_x or sub_y:
				cr *= 0.82; cg *= 0.82; cb *= 0.82
				h = 0.34
				rg = 0.86
			elif bolt_x and bolt_y:
				cr *= 0.86; cg *= 0.86; cb *= 0.86
				h = 0.82
				rg = 0.60

			var o4: int = idx * 4
			camo_data[o4] = int(clampf(cr * 255.0, 0.0, 255.0))
			camo_data[o4 + 1] = int(clampf(cg * 255.0, 0.0, 255.0))
			camo_data[o4 + 2] = int(clampf(cb * 255.0, 0.0, 255.0))
			camo_data[o4 + 3] = 255
			bump_data[idx] = int(clampf(h * 255.0, 0.0, 255.0))
			var rg_u8: int = int(clampf(rg * 255.0, 0.0, 255.0))
			rough_data[o4] = rg_u8
			rough_data[o4 + 1] = rg_u8
			rough_data[o4 + 2] = rg_u8
			rough_data[o4 + 3] = 255

			# 2) Z-10 Low-Vis Tactical Charcoal-Olive Stealth Paint
			var sv: float = m1 * 0.55 + gr * 0.45
			var sr: float = lerpf(0.155, 0.225, sv)
			var sg: float = lerpf(0.180, 0.255, sv)
			var sb: float = lerpf(0.165, 0.230, sv)
			var sh: float = 0.52 + (gr - 0.5) * 0.16
			var srg: float = 0.56 + (gr - 0.5) * 0.18
			if seam_x or seam_y or (y == 64) or (x == 64):
				sr *= 0.74; sg *= 0.74; sb *= 0.74
				sh = 0.22
				srg = 0.74
			elif (x % 32 == 4) and (y % 32 == 4):
				sh = 0.76
				srg = 0.48
			stealth_data[o4] = int(clampf(sr * 255.0, 0.0, 255.0))
			stealth_data[o4 + 1] = int(clampf(sg * 255.0, 0.0, 255.0))
			stealth_data[o4 + 2] = int(clampf(sb * 255.0, 0.0, 255.0))
			stealth_data[o4 + 3] = 255
			stealth_bump[idx] = int(clampf(sh * 255.0, 0.0, 255.0))
			var srg_u8: int = int(clampf(srg * 255.0, 0.0, 255.0))
			stealth_rough[o4] = srg_u8
			stealth_rough[o4 + 1] = srg_u8
			stealth_rough[o4 + 2] = srg_u8
			stealth_rough[o4 + 3] = 255

	var camo_img := Image.create_from_data(256, 256, false, Image.FORMAT_RGBA8, camo_data)
	camo_img.generate_mipmaps()
	_tex_camo_albedo = ImageTexture.create_from_image(camo_img)
	_tex_camo_normal = _make_normal_texture(256, bump_data, 2.4)
	var camo_rough_img := Image.create_from_data(256, 256, false, Image.FORMAT_RGBA8, rough_data)
	camo_rough_img.generate_mipmaps()
	_tex_camo_rough = ImageTexture.create_from_image(camo_rough_img)

	var stealth_img := Image.create_from_data(256, 256, false, Image.FORMAT_RGBA8, stealth_data)
	stealth_img.generate_mipmaps()
	_tex_stealth_albedo = ImageTexture.create_from_image(stealth_img)
	_tex_stealth_normal = _make_normal_texture(256, stealth_bump, 2.0)
	var stealth_rough_img := Image.create_from_data(256, 256, false, Image.FORMAT_RGBA8, stealth_rough)
	stealth_rough_img.generate_mipmaps()
	_tex_stealth_rough = ImageTexture.create_from_image(stealth_rough_img)

	# 3) Weathered Gunmetal & Dusty Dark Rubber/Tracks (128x128 seamless RGBA8)
	var n_detail := FastNoiseLite.new()
	n_detail.seed = 77821
	n_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_detail.frequency = 0.08
	n_detail.fractal_octaves = 3
	var img_det: Image = n_detail.get_seamless_image(128, 128, false, false, 0.25)
	if img_det.get_format() != Image.FORMAT_L8:
		img_det.convert(Image.FORMAT_L8)
	var det_b: PackedByteArray = img_det.get_data()

	var metal_data := PackedByteArray()
	metal_data.resize(128 * 128 * 4)
	var metal_bump := PackedByteArray()
	metal_bump.resize(128 * 128)
	var rubber_data := PackedByteArray()
	rubber_data.resize(128 * 128 * 4)
	var rubber_bump := PackedByteArray()
	rubber_bump.resize(128 * 128)

	for y: int in 128:
		var tread: float = 1.0 if ((y / 8) % 2 == 0) else 0.0
		for x: int in 128:
			var idx: int = y * 128 + x
			var d: float = float(det_b[idx]) / 255.0
			var o4: int = idx * 4
			# Gunmetal steel (#2d312f - #444946)
			var mv: float = lerpf(0.18, 0.30, d)
			metal_data[o4] = int(mv * 245.0)
			metal_data[o4 + 1] = int(mv * 255.0)
			metal_data[o4 + 2] = int(mv * 250.0)
			metal_data[o4 + 3] = 255
			metal_bump[idx] = int(clampf((0.45 + d * 0.35) * 255.0, 0.0, 255.0))
			# Dusty dark rubber/track (#1c1b19 - #322e27)
			var dust_k: float = clampf((d - 0.55) * 1.6, 0.0, 1.0)
			var rr: float = lerpf(0.11, 0.22, d * 0.6 + dust_k * 0.4)
			var rg_c: float = lerpf(0.11, 0.20, d * 0.6 + dust_k * 0.4)
			var rb: float = lerpf(0.10, 0.17, d * 0.6 + dust_k * 0.4)
			rubber_data[o4] = int(rr * 255.0)
			rubber_data[o4 + 1] = int(rg_c * 255.0)
			rubber_data[o4 + 2] = int(rb * 255.0)
			rubber_data[o4 + 3] = 255
			rubber_bump[idx] = int(clampf((0.35 + tread * 0.35 + d * 0.25) * 255.0, 0.0, 255.0))

	var metal_img := Image.create_from_data(128, 128, false, Image.FORMAT_RGBA8, metal_data)
	metal_img.generate_mipmaps()
	_tex_metal_albedo = ImageTexture.create_from_image(metal_img)
	_tex_metal_normal = _make_normal_texture(128, metal_bump, 1.8)

	var rubber_img := Image.create_from_data(128, 128, false, Image.FORMAT_RGBA8, rubber_data)
	rubber_img.generate_mipmaps()
	_tex_rubber_albedo = ImageTexture.create_from_image(rubber_img)
	_tex_rubber_normal = _make_normal_texture(128, rubber_bump, 2.2)


func _enhance_pla_materials(root: Node3D, key: String, box: AABB) -> void:
	_ensure_pla_textures()
	var span: float = maxf(box.size.length(), 0.01)
	var camo_freq: float = 3.2 / span
	var detail_freq: float = 6.4 / span
	var replaced := {}

	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var cursor: Node3D = part
		while cursor != null and cursor != root:
			xf = cursor.transform * xf
			cursor = cursor.get_parent() as Node3D
		var part_scale: float = maxf(xf.basis.get_scale().length() / 1.7320508, 0.001)
		var local_camo_scale := Vector3.ONE * (camo_freq * part_scale)
		var local_detail_scale := Vector3.ONE * (detail_freq * part_scale)

		var part_span := (xf * part.get_aabb()).size.length()
		if part_span < span * 0.22:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part_span < span * 0.11:
			part.visibility_range_end = 140.0
			part.visibility_range_end_margin = 16.0
		for idx: int in part.mesh.get_surface_count():
			var src := part.mesh.surface_get_material(idx) as StandardMaterial3D
			if src == null:
				continue
			var cache_key := "%d_%d" % [src.get_instance_id(), int(round(part_scale * 1000.0))]
			var dst: StandardMaterial3D = replaced.get(cache_key)
			if dst == null:
				dst = _build_pla_material(src, key, local_camo_scale, local_detail_scale)
				replaced[cache_key] = dst
			if dst != null and dst != src:
				part.set_surface_override_material(idx, dst)


func _build_pla_material(src: StandardMaterial3D, key: String, camo_scale: Vector3, detail_scale: Vector3) -> StandardMaterial3D:
	var mat := src.duplicate() as StandardMaterial3D
	var mat_name: String = src.resource_name
	mat.resource_name = mat_name

	# DF-11 (scud) already ships with 57 detailed distressed textures; only balance roughness.
	if key == "scud":
		var lower := mat_name.to_lower()
		if "glass" in lower:
			mat.roughness = 0.16
			mat.metallic = 0.25
		elif "chrome" in lower:
			mat.roughness = 0.35
			mat.metallic = 0.72
		else:
			mat.roughness = maxf(mat.roughness, 0.74)
			mat.metallic = minf(mat.metallic, 0.22)
		return mat

	var col: Color = src.albedo_color
	var luma: float = col.r * 0.299 + col.g * 0.587 + col.b * 0.114
	var has_em: bool = src.emission_enabled and (src.emission.r + src.emission.g + src.emission.b) > 0.05

	# 1) Main armor paint slots ("Source green paint - ...")
	if mat_name.begins_with(SOURCE_PAINT_PREFIX):
		if key == "z10ag":
			mat.albedo_texture = _tex_stealth_albedo
			mat.albedo_color = Color(0.95, 0.98, 0.94, 1.0)
			mat.normal_enabled = true
			mat.normal_texture = _tex_stealth_normal
			mat.normal_scale = 0.65
			mat.roughness = 0.78
			mat.roughness_texture = _tex_stealth_rough
			mat.metallic = 0.18
		else:
			mat.albedo_texture = _tex_camo_albedo
			mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
			mat.normal_enabled = true
			mat.normal_texture = _tex_camo_normal
			mat.normal_scale = 0.75
			mat.roughness = 0.96
			mat.roughness_texture = _tex_camo_rough
			mat.metallic = 0.10
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = false
		mat.uv1_triplanar_sharpness = 2.5
		mat.uv1_scale = camo_scale
		return mat

	# 2) Z-10 main stealth airframe (originally untextured near-pure black material)
	if key == "z10ag" and mat_name == "material" and col.a > 0.95:
		mat.albedo_texture = _tex_stealth_albedo
		mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
		mat.normal_enabled = true
		mat.normal_texture = _tex_stealth_normal
		mat.normal_scale = 0.70
		mat.roughness = 0.76
		mat.roughness_texture = _tex_stealth_rough
		mat.metallic = 0.22
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = false
		mat.uv1_triplanar_sharpness = 2.5
		mat.uv1_scale = camo_scale
		return mat

	# 3) Translucent glass / canopies / windshields
	if src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or col.a < 0.97:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var target_alpha: float = 0.56 if key == "z10ag" else clampf(col.a, 0.45, 0.78)
		mat.albedo_color = Color(0.08, 0.13, 0.16, target_alpha)
		mat.metallic = 0.30
		mat.roughness = 0.10
		mat.albedo_texture = null
		return mat

	# 4) Emissive lights (headlights, tail lights, Z-10 nav lights)
	if has_em:
		if col.r > 0.7 and col.g > 0.7 and col.b > 0.7:
			mat.albedo_color = Color(0.86, 0.84, 0.76, 1.0)
			mat.emission = Color(0.65, 0.62, 0.50)
			mat.emission_energy_multiplier = 0.55
		else:
			mat.emission_energy_multiplier = 0.65
		mat.roughness = 0.22
		mat.metallic = 0.12
		return mat

	# 5) Opaque bright blue or violet optics/periscopes -> dark anti-reflective tactical optics
	if col.b > 0.35 and col.b > col.r * 1.35:
		mat.albedo_color = Color(0.06, 0.12, 0.16, 1.0)
		mat.metallic = 0.42
		mat.roughness = 0.12
		return mat

	# 6) Red / amber indicator lenses (e.g. Mengshi / ZTZ-20 / ZBL-08 lights)
	if (col.r > 0.30 and col.b < 0.12 and col.g < 0.42) or (col.r > 0.04 and col.r > col.g * 4.0 and col.r > col.b * 4.0):
		mat.albedo_color = Color(clampf(col.r * 0.65, 0.25, 0.65), clampf(col.g * 0.50, 0.02, 0.24), 0.02, 1.0)
		mat.roughness = 0.22
		mat.metallic = 0.14
		return mat

	# 7) Untextured bright white/light-grey slots -> painted tactical olive-grey armor steel
	if luma > 0.68 and src.albedo_texture == null:
		if key == "z10ag":
			mat.albedo_texture = _tex_metal_albedo
			mat.albedo_color = Color(0.88, 0.90, 0.88, 1.0)
			mat.normal_enabled = true
			mat.normal_texture = _tex_metal_normal
			mat.normal_scale = 0.5
			mat.metallic = 0.38
			mat.roughness = 0.48
		else:
			mat.albedo_texture = _tex_camo_albedo
			mat.albedo_color = Color(0.95, 0.95, 0.92, 1.0)
			mat.normal_enabled = true
			mat.normal_texture = _tex_camo_normal
			mat.normal_scale = 0.65
			mat.roughness = 0.92
			mat.roughness_texture = _tex_camo_rough
			mat.metallic = 0.14
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = false
		mat.uv1_triplanar_sharpness = 2.5
		mat.uv1_scale = camo_scale
		return mat

	# 8) Dark steel / gunmetal mechanical parts (~0.08 .. 0.25 luma)
	if luma >= 0.06 and luma <= 0.30 and src.albedo_texture == null:
		mat.albedo_texture = _tex_metal_albedo
		mat.albedo_color = Color(0.92, 0.95, 0.93, 1.0)
		mat.normal_enabled = true
		mat.normal_texture = _tex_metal_normal
		mat.normal_scale = 0.6
		mat.metallic = 0.42
		mat.roughness = 0.50
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = false
		mat.uv1_triplanar_sharpness = 2.0
		mat.uv1_scale = detail_scale
		return mat

	# 9) Pitch-black / very dark rubber, tracks, tires, rotor hubs
	if luma < 0.06 and src.albedo_texture == null:
		if key == "z10ag":
			mat.albedo_texture = _tex_metal_albedo
			mat.albedo_color = Color(0.70, 0.74, 0.72, 1.0)
			mat.normal_enabled = true
			mat.normal_texture = _tex_metal_normal
			mat.normal_scale = 0.55
			mat.metallic = 0.32
			mat.roughness = 0.52
		else:
			mat.albedo_texture = _tex_rubber_albedo
			mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
			mat.normal_enabled = true
			mat.normal_texture = _tex_rubber_normal
			mat.normal_scale = 0.85
			mat.metallic = 0.12
			mat.roughness = 0.86
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = false
		mat.uv1_triplanar_sharpness = 2.0
		mat.uv1_scale = detail_scale
		return mat

	return mat


func _build_gallery() -> void:
	_panel = PanelContainer.new()
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	_panel.add_child(margin)
	var content := VBoxContainer.new()
	margin.add_child(content)
	var toolbar := HBoxContainer.new()
	content.add_child(toolbar)
	var title := Label.new()
	title.text = "中国装甲载具预览"
	title.add_theme_font_size_override("font_size", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(title)
	var play := CheckButton.new()
	play.text = "演示部件动作"
	play.toggled.connect(_animate_gallery)
	toolbar.add_child(play)
	if _stock_camo != null and _game_script != null:
		var camo := CheckButton.new()
		camo.text = "原版程序迷彩"
		camo.tooltip_text = "使用 Defilade 的迷彩着色器和阵营配色。飞毛腿保留模型原涂装。"
		camo.set_pressed_no_signal(_stock_camo_enabled)
		camo.toggled.connect(_set_stock_camo_enabled)
		toolbar.add_child(camo)
	var toggle := CheckButton.new()
	toggle.text = "单人对局换模测试"
	toggle.set_pressed_no_signal(_battle_enabled)
	toggle.toggled.connect(_set_battle_enabled)
	toolbar.add_child(toggle)
	var close := Button.new()
	close.text = "关闭 · F9"
	close.pressed.connect(_panel.hide)
	toolbar.add_child(close)
	_panel.visibility_changed.connect(_update_processing)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(grid)
	for key: String in MODELS:
		_add_card(grid, key)


func _add_card(grid: GridContainer, key: String) -> void:
	var card := VBoxContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_child(card)
	var name_label := Label.new()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text = _title(key)
	card.add_child(name_label)
	var visual := _instantiate_model(key)
	if visual == null:
		name_label.text += " · 模型缺失"
		return
	var display := SubViewportContainer.new()
	display.stretch = true
	display.size_flags_vertical = Control.SIZE_EXPAND_FILL
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(display)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	viewport.msaa_3d = Viewport.MSAA_2X
	display.add_child(viewport)
	viewport.add_child(visual)
	var rig := VehicleRig.new(visual, key)
	if key == "zbl08ag":
		_add_atgm_pod(rig)
	_gallery_rigs.append(rig)
	if _stock_camo_enabled:
		_apply_stock_camo(rig)
	var world := Environment.new()
	world.background_mode = Environment.BG_COLOR
	world.background_color = Color("2a3338")
	world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.ambient_light_color = Color("d1dbed")
	world.ambient_light_energy = 0.8
	var sun := DirectionalLight3D.new()
	viewport.add_child(sun)
	sun.rotation_degrees = Vector3(-58.0, -30.0, 0.0)
	var fill := DirectionalLight3D.new()
	viewport.add_child(fill)
	fill.rotation_degrees = Vector3(-36.0, 148.0, 0.0)
	fill.light_energy = 0.45
	var box: AABB = _bounds[key]
	var span := box.size.length()
	var camera := Camera3D.new()
	camera.environment = world
	camera.position = box.get_center() + Vector3(0.8, 0.72, 0.95) * span
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = span * 1.10
	camera.near = span * 0.2
	camera.far = span * 3.0
	viewport.add_child(camera)
	camera.look_at(box.get_center())
	camera.make_current()


func _set_stock_camo_enabled(enabled: bool) -> void:
	_stock_camo_enabled = enabled
	for rig: VehicleRig in _gallery_rigs:
		_apply_stock_camo(rig)
	for rig: VehicleRig in _restored.values():
		if is_instance_valid(rig.visual) and is_instance_valid(rig.hull):
			_apply_stock_camo(rig)


func _apply_stock_camo(rig: VehicleRig) -> void:
	if rig.key == "scud" or _stock_camo == null or _game_script == null:
		return
	var finishes := {}
	var overlay: ShaderMaterial
	var base: Color
	if _stock_camo_enabled:
		var palette: Array = _game_script.get("TEAM_CAMO")
		if palette.is_empty():
			return
		var team := int(rig.hull.get("team")) if is_instance_valid(rig.hull) else 0
		var colors: Dictionary = palette[posmod(team, palette.size())]
		base = colors["base"]
		overlay = ShaderMaterial.new()
		overlay.shader = _stock_camo
		overlay.set_shader_parameter(&"camo_base", base)
		overlay.set_shader_parameter(&"camo_blotch", colors["blotch"])
		overlay.set_shader_parameter(&"camo_dark", colors["dark"])
		overlay.set_shader_parameter(&"camo_seed", float(hash(rig.key) % 1000) / 1000.0)
	for part: MeshInstance3D in rig.visual.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null:
			continue
		for index: int in part.mesh.get_surface_count():
			var source := part.get_active_material(index) as StandardMaterial3D
			var saved_key := StringName("defilade_camo_base_%d" % index)
			if part.has_meta(saved_key):
				source = part.get_meta(saved_key) as StandardMaterial3D
			if source == null or not source.resource_name.begins_with(SOURCE_PAINT_PREFIX):
				continue
			if overlay != null and not finishes.has(source):
				var finish := source.duplicate() as StandardMaterial3D
				finish.albedo_texture = null
				finish.albedo_color = base
				finish.next_pass = overlay
				finishes[source] = finish
			if overlay != null:
				part.set_meta(saved_key, source)
				part.set_surface_override_material(index, finishes[source])
			elif part.has_meta(saved_key):
				part.set_surface_override_material(index, source)
				part.remove_meta(saved_key)


func _set_battle_enabled(enabled: bool) -> void:
	_battle_enabled = enabled
	_update_processing()
	if not enabled:
		_restore_models()


func _animate_gallery(enabled: bool) -> void:
	_gallery_animated = enabled
	_gallery_time = 0.0
	if not enabled:
		for rig: VehicleRig in _gallery_rigs:
			rig.demonstrate(0.0)
	_update_processing()


func _update_processing() -> void:
	set_process(_foreign_hulls > 0 or _battle_enabled or not _china_teams.is_empty() or (_gallery_animated and _panel != null and _panel.visible))
	set_physics_process((_foreign_hulls > 0 or not _china_teams.is_empty()) and _rocket != null and _net != null and not _net.call("is_client"))
	if not is_processing():
		_selection_name.hide()


func draw_figure(canvas: CanvasItem, entry: Dictionary, origin: Vector2, box: Vector2, centre: Vector2, ink: Color) -> bool:
	var hull: Object = entry.get("hull")
	if not is_instance_valid(hull) or not hull.has_meta("community_card_model"):
		return false
	var texture: Texture2D = _figures.get(hull.get_meta("community_card_model"))
	if texture == null:
		return false
	var dim := texture.get_size()
	dim *= minf(box.x/dim.x, box.y/dim.y)
	canvas.draw_texture_rect(texture,Rect2(origin+centre-dim*0.5,dim),false,ink)
	return true

func _identify_card(hull: Node3D, key: String) -> void:
	if not _icons.has(key):
		_ensure_icon(key)
	hull.set_meta("community_card_model",key)
	hull.set_meta("community_card_title",str(hull.call("label")) if key in ["bmpt","himars","pantsir","d30"] else _title(key))
	if _icons.has(key):
		hull.set_meta("community_card_photo",_icons[key])

func add_trainer_models(picker: OptionButton) -> void:
	for key: String in _catalog:
		var id := int(_catalog[key].id)
		if picker.get_item_index(id) < 0:
			picker.add_item(_title(key),id)

func spawn_trainer_model(team: int, id: int, spawn: Callable) -> Node:
	if not _models_by_id.has(id):
		return null
	_summon_team = team
	_summon_key = _models_by_id[id]
	var hull: Node = spawn.call(int(_catalog[_summon_key].chassis))
	_summon_team = -1
	_summon_key = ""
	if is_instance_valid(hull) and hull.get("china_unit_id") == id:
		if not team in _china_teams:
			_track_extra_model(hull)
		return hull
	return null

func _track_extra_model(hull: Node3D) -> void:
	_foreign_hulls += 1
	hull.tree_exited.connect(_foreign_hull_gone,CONNECT_ONE_SHOT)
	_update_processing()

func _foreign_hull_gone() -> void:
	_foreign_hulls -= 1
	_update_processing()

# The sandbox uses army hull rows, while the build menu uses command tool IDs.
func sandbox_cards(faction: int) -> Array:
	var auto_battle := load("res://scripts/core/auto_battle.gd") as Script
	var army := load("res://scripts/core/army.gd") as Script
	var tools: Dictionary = auto_battle.get_script_constant_map().HULL_TOOL
	var cards: Array = auto_battle.call("cards", faction, true)
	var result: Array = []
	for card: Dictionary in cards:
		if not card.vehicle:
			result.append(card)
	for key: String in _catalog:
		var kind := int(_catalog[key].chassis)
		# The sandbox starts a rotary-wing aircraft through the HIND and BLACKHAWK rows.
		if key == "z10ag": kind = int(_kinds.HIND)
		var row := int(army.call("hull_index",sandbox_row_kind(kind)))
		if row >= 0 and tools.has(kind):
			result.append({"kind":-1,"hull":row,"tool":tools[kind],"vehicle":true,
				"name":_title(key),"men":0,"china_type":key})
	return result

# Only the Chinese sandbox tray uses the rocket-artillery row for DF-11.
func sandbox_row_kind(kind: int) -> int:
	return int(_kinds.GRAD) if kind == int(_kinds.SCUD) else kind

func sandbox_hull(team: int, kind: int) -> Node3D:
	if kind == int(_kinds.GRAD): kind = int(_kinds.SCUD)
	elif kind == int(_kinds.TANK): kind = int(_kinds.T72)
	return new_hull(team,kind)

func sandbox_support_cards(faction: int) -> Array:
	var auto_battle := load("res://scripts/core/auto_battle.gd") as Script
	var army := load("res://scripts/core/army.gd") as Script
	var tools: Dictionary = auto_battle.get_script_constant_map().HULL_TOOL
	var cards: Array = auto_battle.call("cards",faction,true).duplicate(true)
	var rows: Array = [["himars","GRAD","M142 HIMARS"]] if faction==0 else ([["bmpt","BRADLEY","BMPT"],["pantsir","LEOPARD","Pantsir-S1"],["d30","ARTILLERY","D-30"]] if faction==1 else [])
	for entry: Array in rows:
		var kind := int(_kinds[entry[1]])
		var row := int(army.call("hull_index",kind))
		if row < 0 or not tools.has(kind): continue
		for i in range(cards.size()-1,-1,-1):
			if cards[i].get("vehicle",false) and int(cards[i].get("hull",-1))==row: cards.remove_at(i)
		cards.append({"kind":-1,"hull":row,"tool":tools[kind],"vehicle":true,"name":entry[2],"men":0,"support_key":entry[0]})
	return cards

func sandbox_picture(card: Dictionary) -> Texture2D:
	if card.has("support_key"):
		var key := str(card.support_key)
		if not _icons.has(key): _ensure_icon(key)
		return _icons.get(key) as Texture2D
	return _icons.get(card.get("china_type","")) as Texture2D

func _support_hull(id: int) -> Node3D:
	var hull := _support_script.new() as Node3D
	hull.call("configure",id)
	_identify_card(hull, "himars" if id == 12871 else ("d30" if id == 12873 else "pantsir"))
	return hull

func new_hull(team: int, kind: int) -> Node3D:
	if not team in _china_teams and _summon_key.is_empty():
		var faction := int(_game_script.call("faction_of",team))
		if faction == 0 and kind == int(_kinds.GRAD): return _support_hull(12871)
		if faction == 1 and kind == int(_kinds.ARTILLERY): return _support_hull(12873)
		if faction == 1 and kind == int(_kinds.LEOPARD): return _support_hull(12872)
	if kind == int(_kinds.BRADLEY) and int(_game_script.call("faction_of",team)) == 1 and not team in _china_teams and _summon_key.is_empty():
		return _new_bmpt()
	var key := str(_china_types.get(kind, "")) if team in _china_teams else ""
	if team == _summon_team and not _summon_key.is_empty():
		key = _summon_key
	if key.is_empty():
		return _vehicle_script.new() as Node3D
	var hull := _entity_script.new() as Node3D
	hull.call("configure_model", key)
	_identify_card(hull,key)
	return hull


func _new_bmpt() -> Node3D:
	var hull := _bmpt_script.new() as Node3D
	_identify_card(hull, "bmpt")
	return hull


func support_card(faction: int, tool: int, team: int) -> Texture2D:
	if team in _china_teams: return null
	var ids: Dictionary = (load("res://scripts/ui/command.gd") as Script).get_script_constant_map().Tool
	var key := "himars" if faction == 0 and tool == int(ids.GRAD) else ("pantsir" if faction == 1 and tool == int(ids.LEOPARD) else "")
	if faction == 1 and tool == int(ids.ARTILLERY): key = "d30"
	if key.is_empty(): return null
	if not _icons.has(key): _ensure_icon(key)
	return _icons.get(key) as Texture2D

func bmpt_card(faction: int, team: int = -1) -> Texture2D:
	if faction != _red_faction or team in _china_teams:
		return null
	if not _icons.has("bmpt"):
		_ensure_icon("bmpt")
	return _icons.get("bmpt") as Texture2D


func read_hull(desc: Dictionary) -> Node3D:
	var id := int(desc.get("var",-1))
	if id in [12871,12872,12873]: return _support_hull(id)
	if int(desc.get("kind",-1)) == int(_kinds.BRADLEY) and int(desc.get("var",-1)) == 12075:
		return _new_bmpt()
	var key := str(_models_by_id.get(int(desc.get("cn_id", -1)), "")) if desc.has("cn_id") else str(desc.get("cn_type", ""))
	if not _catalog.has(key):
		return _vehicle_script.new() as Node3D
	var hull := _entity_script.new() as Node3D
	hull.call("configure_model", key)
	_identify_card(hull,key)
	if not int(desc.get("team",-1)) in _china_teams:
		hull.tree_entered.connect(_track_extra_model.bind(hull),CONNECT_ONE_SHOT)
	return hull


func set_china_teams(teams: PackedByteArray, _roster_slot: int) -> void:
	_china_teams = teams.duplicate()
	Engine.set_meta("community_china_teams", _china_teams)
	Engine.set_meta("community_z10_name", _title("z10ag"))
	Engine.set_meta("community_z20_name", _title("z20"))
	var prices := {}
	var tool_ids: Dictionary = (load("res://scripts/ui/command.gd") as Script).get_script_constant_map().Tool
	var exact := {}
	var ids := {}
	var slots := {}
	for tool: String in CARD_TOOLS:
		if tool_ids.has(tool):
			var slot := int(tool_ids[tool])
			var key: String = CARD_TOOLS[tool]
			var item: Dictionary = _catalog[key]
			_tool_cards[slot] = key
			if item.has("price"):
				exact[slot] = item.price
			ids[slot] = item.id
			if not slots.has(item.id) or tool == "T90":
				slots[item.id] = slot
	var pictures := {}
	if not teams.is_empty():
		for id: int in _tool_cards:
			var key := str(_tool_cards[id])
			if not _icons.has(key):
				_ensure_icon(key)
			if _icons.has(key):
				pictures[id] = _icons[key]
	var team_pictures := {}
	for team: int in teams:
		team_pictures[team] = pictures
	Engine.set_meta("community_card_textures", team_pictures)
	for team in 8:
		prices[team] = {int(tool_ids["ARTILLERY"]): 1.5, int(tool_ids["GRAD"]): 1.10}
	var quotes := {}
	var buy_ids := {}
	var buy_slots := {}
	for team: int in teams:
		quotes[team] = exact
		buy_ids[team] = ids
		buy_slots[team] = slots
	Engine.set_meta("community_catalog_prices", quotes)
	Engine.set_meta("community_catalog_orders", buy_ids)
	Engine.set_meta("community_catalog_slots", buy_slots)
	if _game_script != null:
		Engine.set_meta("community_unit_prices", prices)
	var labels := {}
	for tool: String in CARD_TOOLS:
		if tool_ids.has(tool):
			labels[int(tool_ids[tool])] = _title(CARD_TOOLS[tool])
	labels[int(tool_ids.BLACKHAWK)] = _title("z20")
	Engine.set_meta("community_china_labels", labels)
	Engine.set_meta("community_china_kinds", _china_types)
	if _china_teams.is_empty():
		_restore_models()

		_restore_card_icons()
	_next_check = 0.0
	_update_processing()


func _process(delta: float) -> void:
	if _gallery_animated and _panel.visible:
		_gallery_time += delta
		for rig: VehicleRig in _gallery_rigs:
			rig.demonstrate(_gallery_time)
	if not _battle_enabled and _china_teams.is_empty() and _foreign_hulls == 0:
		return
	var camera := get_viewport().get_camera_3d()
	for instance_id: int in _restored.keys():
		var rig: VehicleRig = _restored[instance_id]
		if not is_instance_valid(rig.hull) or not is_instance_valid(rig.visual) or rig.hull.get("dead"):
			_restore_model(instance_id)
		else:
			rig.visual_elapsed += delta
			var far := camera != null and camera.global_position.distance_squared_to(rig.hull.global_position) > 180.0 * 180.0
			if not far or rig.visual_elapsed >= 0.10:
				rig.update(rig.visual_elapsed)
				rig.visual_elapsed = 0.0
	_next_check -= delta
	if _next_check > 0.0:
		return
	_next_check = 0.3
	var game := get_tree().current_scene
	if game == null or not game.has_method(&"net_build_match") or _net == null:
		_selection_name.hide()
		_restore_models()

		return
	var config: Object = game.get("cfg")
	if config == null or bool(config.get("backdrop")) or bool(game.get("match_over")):
		_selection_name.hide()
		_restore_models()
		return
	# 只有自己在中国队时才把采购菜单换成中国型号；俄军席位保持原版名称。

	_icon_timer -= 0.3
	if _icon_timer <= 0.0:
		_icon_timer = 1.0
		if int(game.get("player_team")) in _china_teams:
			_refresh_card_icons()
		elif not _icon_nodes.is_empty():
			_restore_card_icons()
	var networked: bool = _net.call(&"is_host") or _net.call(&"is_client")
	if networked and _china_teams.is_empty() and _foreign_hulls == 0:
		_selection_name.hide()
		_restore_models()
		return
	for hull: Node3D in game.get("vehicles"):
		if not is_instance_valid(hull):
			continue
		var team := int(hull.get("team"))
		if hull.get("china_type") == "z20":
			_mark_transport(hull)
			continue
		if hull.get("china_type") != null or (not networked and _battle_enabled and team == game.get("player_team")):
			_swap_model(hull)
	_update_selection_name(game.get("command") as Node)


func _update_selection_name(command: Node) -> void:
	_selection_name.hide()
	if command == null or (_panel != null and _panel.visible):
		return
	var counts := {}
	for hull: Node3D in command.get("selected_vehicles"):
		if not is_instance_valid(hull):
			continue
		var rig: VehicleRig = _restored.get(hull.get_instance_id())
		if rig != null:
			counts[rig.key] = int(counts.get(rig.key, 0)) + 1
		elif hull.has_node("CommunityZ20"):
			counts["z20"] = int(counts.get("z20", 0)) + 1
	var names := PackedStringArray()
	for key: String in counts:
		var title: String = _title(key)
		names.append("%s ×%d" % [title, counts[key]] if counts[key] > 1 else title)
	_selection_name.text = "  /  ".join(names)
	_selection_name.visible = not names.is_empty()


func _physics_process(_delta: float) -> void:
	var game := get_tree().current_scene
	if game == null or not game.has_method("net_build_match") or game.get("match_over"):
		return
	var rockets: Array = _rocket.get("live_rockets")
	if rockets.is_empty():
		return
	for rig: VehicleRig in _restored.values():
		var hull := rig.hull
		if rig.key != "ztz20" or not is_instance_valid(hull) or hull.get("dead"):
			continue
		var charges := int(hull.get_meta(APS_CHARGES, 0))
		if charges <= 0:
			continue
		for projectile: Node3D in rockets.duplicate():
			if not is_instance_valid(projectile) or not projectile.get("live") or projectile.get("net_cosmetic") \
					or projectile.get("team") == hull.get("team"):
				continue
			var at := projectile.global_position
			var heading: Vector3 = projectile.get("_vel")
			if not _aps_incoming(hull, at, heading):
				continue
			projectile.call("intercepted", at)
			# Reuse the native hull-projectile interception event for guest visuals.
			if _rocket_event >= 0:
				_intercept.call("_net_send", game, hull, _rocket_event, at, heading)
			charges -= 1
			hull.set_meta(APS_CHARGES, charges)
			if charges == 0:
				break


func _aps_incoming(hull: Node3D, at: Vector3, heading: Vector3) -> bool:
	var size: Vector3 = _hulls[int(hull.get("kind"))]
	if at.distance_squared_to(hull.global_position + Vector3.UP * size.y * 0.5) > APS_RANGE * APS_RANGE:
		return false
	if heading.length_squared() < 1.0 or heading.dot(hull.global_position + Vector3.UP * size.y * 0.5 - at) <= 0.0:
		return false
	var bounds := AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size).grow(0.45)
	return bounds.intersects_segment(hull.to_local(at), hull.to_local(at + heading.normalized() * (APS_RANGE + size.z))) != null


func _mark_transport(hull: Node3D) -> void:
	if hull.has_node("CommunityZ20") or hull.get("dead"):
		return
	# Keep the native Black Hawk's moving rotors, cabin, ropes and cargo bay.
	var marks := Node3D.new()
	marks.name = "CommunityZ20"
	hull.add_child(marks)
	marks.add_to_group("community_z20_marks")
	for side: float in [-1.0, 1.0]:
		var marking := Label3D.new()
		marking.text = "LH · Z-20"
		marking.font_size = 50
		marking.pixel_size = 0.005
		marking.modulate = Color("d9bd66")
		marking.outline_size = 2
		marking.position = Vector3(side * 1.36, 1.55, 0.8)
		marking.rotation.y = side * PI * 0.5
		marks.add_child(marking)

func _swap_model(hull: Node3D) -> bool:
	if int(hull.get("variant")) in [12075,12871,12872,12873] or hull.get("dead") or _restored.has(hull.get_instance_id()):
		return false
	var kind := int(hull.get("kind"))
	var model := hull.get_node_or_null("Model") as Node3D
	if model == null or kind < 0 or kind >= _hulls.size():
		return false
	var entity: Variant = hull.get("china_type")
	var china := entity != null
	for key: String in MODELS:
		if (china and entity != key) or (not china and _kinds.get(MODELS[key][1], -1) != kind):
			continue
		var visual := _instantiate_model(key)
		if visual == null:
			return false
		var bounds: AABB = _bounds[key]
		var size: Vector3 = _hulls[kind]
		var factor := size.z / 15.7 if key == "z10ag" else size.x / maxf(bounds.size.x, 0.001)
		visual.rotation.y = PI # Source vehicles face +Z; native vehicles drive along -Z.
		visual.scale = Vector3.ONE * factor / model.scale
		visual.position.y = -bounds.position.y * visual.scale.y
		visual.name = PREVIEW
		var rig := VehicleRig.new(visual, key)
		_identify_card(hull,key)
		if key == "pgz09ag":
			_equip_flak(rig, hull, model)
		rig.bind(hull, model, factor)
		if _stock_camo_enabled:
			_apply_stock_camo(rig)
		model.add_child(visual)
		if key == "zbl08ag":
			var exit := _add_atgm_pod(rig)
			if china:
				_equip_external_atgm(rig, exit)
		if key == "plz05ag" and china:
			_equip_tracked_artillery(rig)
		if key == "ztz20" and china and not hull.has_meta(APS_CHARGES):
			hull.set_meta(APS_CHARGES, APS_CAPACITY)
		_restored[hull.get_instance_id()] = rig
		return true
	return false


func _equip_tracked_artillery(rig: VehicleRig) -> void:
	var original := rig.native_launcher
	var barrel := rig.gun as MeshInstance3D
	if not is_instance_valid(original) or rig.turret == null or barrel == null or barrel.mesh == null:
		return
	var muzzle := Marker3D.new()
	muzzle.position.z = barrel.get_aabb().end.z
	barrel.add_child(muzzle)
	var script := load(get_script().resource_path.get_base_dir().path_join("tracked_howitzer.gd")) as Script
	if script == null:
		return
	var launcher: Node = script.new()
	launcher.turret = rig.turret
	launcher.barrel = barrel
	launcher.name = "TrackedHowitzer"
	rig.hull.add_child(launcher)
	launcher.setup(rig.hull, get_tree().current_scene, rig.visual)
	launcher._pitch_node = barrel
	launcher._heavy_muzzle = muzzle
	original.process_mode = Node.PROCESS_MODE_DISABLED
	rig.hull.set("launcher", launcher)
	rig.native_launcher = launcher
	rig.native_turret = null
	rig.native_gun = null
	rig.original_artillery = original
	rig.tracked_artillery = launcher


func _add_atgm_pod(rig: VehicleRig) -> Marker3D:
	if rig.turret == null:
		return null
	var pod := MeshInstance3D.new()
	pod.name = "ExternalATGMPod"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.38, 0.37, 1.45)
	pod.mesh = mesh
	_ensure_pla_textures()
	var finish := StandardMaterial3D.new()
	finish.albedo_texture = _tex_camo_albedo
	finish.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	finish.normal_enabled = true
	finish.normal_texture = _tex_camo_normal
	finish.normal_scale = 0.7
	finish.roughness = 0.94
	finish.roughness_texture = _tex_camo_rough
	finish.metallic = 0.12
	finish.uv1_triplanar = true
	finish.uv1_world_triplanar = false
	finish.uv1_scale = Vector3(0.6, 0.6, 0.6)
	pod.material_override = finish
	rig.turret.add_child(pod)
	pod.position = Vector3(1.22, 1.25, -0.12)
	var exit := Marker3D.new()
	exit.position = Vector3(0.0, 0.0, 0.83)
	pod.add_child(exit)
	return exit


func _equip_external_atgm(rig: VehicleRig, exit: Marker3D) -> void:
	var guns: Object = rig.hull.get("bmp_guns")
	var ammo: Object = rig.hull.get("hull_ammo")
	if guns == null or ammo == null or exit == null:
		return
	rig.atgm_exit = exit
	rig.original_atgm_exit = guns.get("muzzle_main") as Marker3D
	rig.original_shells = Vector2i(int(ammo.get("shells")), int(ammo.get("shells_max")))
	# The native BMP's 100 mm fire gate uses this inventory. Its missile and
	# machine gun each track their own ammunition.
	ammo.set("shells", 0)
	ammo.set("shells_max", 0)
	guns.set("muzzle_main", exit)
	rig.hull.set_meta(EXTERNAL_ATGM, true)
	rig.update(0.0)


func _equip_flak(rig: VehicleRig, hull: Node3D, model: Node3D) -> void:
	var original := hull.get("aad") as Node
	var turret := hull.get("_turret") as Node3D
	if original == null or turret == null:
		return
	var game := get_tree().current_scene
	var sam_hull := load("res://scripts/vehicles/sam_hull.gd") as Script
	var flak_script := load("res://scripts/vehicles/flak_guns.gd") as Script
	var spec: Dictionary = sam_hull.call("spec_of", 0)
	var scene := load(spec["scene"]) as PackedScene
	var stock := scene.instantiate() as Node3D
	var gun_turret := stock.find_child("Turret", true, false) as Node3D
	if gun_turret == null or not gun_turret.has_node("GunL/BarrelL/MuzzleL") or not gun_turret.has_node("GunR/BarrelR/MuzzleR"):
		stock.free()
		return
	for part_name: String in FLAK_PIVOTS:
		var pivot := gun_turret.get_node_or_null(part_name) as Node3D
		if pivot == null:
			continue
		gun_turret.remove_child(pivot)
		turret.add_child(pivot)
		rig.flak_pivots.append(pivot)
	stock.free()
	var flak := flak_script.new() as Node
	original.name = &"ChinaOriginalAirDefence"
	flak.name = &"AirDefence"
	hull.add_child(flak)
	flak.call("setup", hull, game, model)
	flak.set("spec", spec)
	flak.set("max_rounds", int(spec["rounds"]))
	flak.set("rounds", int(spec["rounds"]))
	hull.set("aad", flak)
	rig.original_air_defence = original
	rig.flak = flak


func _restore_models() -> void:
	for mark: Node in get_tree().get_nodes_in_group("community_z20_marks"):
		mark.queue_free()
	for instance_id: int in _restored.keys():
		_restore_model(instance_id)


func _restore_model(instance_id: int) -> void:
	var rig: VehicleRig = _restored[instance_id]
	if is_instance_valid(rig.hull) and not rig.hull.has_meta("china_type"):
		for field in ["community_card_model","community_card_title","community_card_photo"]:
			if rig.hull.has_meta(field):
				rig.hull.remove_meta(field)
	if is_instance_valid(rig.tracked_artillery) and is_instance_valid(rig.original_artillery):
		rig.hull.set("launcher", rig.original_artillery)
		rig.original_artillery.process_mode = Node.PROCESS_MODE_INHERIT
		rig.tracked_artillery.queue_free()
	if is_instance_valid(rig.hull) and rig.hull.has_meta(EXTERNAL_ATGM):
		var guns: Object = rig.hull.get("bmp_guns")
		var ammo: Object = rig.hull.get("hull_ammo")
		guns.set("muzzle_main", rig.original_atgm_exit)
		ammo.set("shells", rig.original_shells.x)
		ammo.set("shells_max", rig.original_shells.y)
		rig.hull.remove_meta(EXTERNAL_ATGM)
	var visual := rig.visual
	if is_instance_valid(visual):
		visual.get_parent().remove_child(visual)
		visual.queue_free()
	var saved := rig.saved_visibility
	for mesh_id: int in saved:
		var part := instance_from_id(mesh_id) as MeshInstance3D
		if is_instance_valid(part):
			part.visible = saved[mesh_id]
	if is_instance_valid(rig.flak):
		rig.flak.get_parent().remove_child(rig.flak)
		rig.flak.queue_free()
		rig.original_air_defence.name = &"AirDefence"
		rig.hull.set("aad", rig.original_air_defence)
		for pivot: Node3D in rig.flak_pivots:
			pivot.queue_free()
	_restored.erase(instance_id)


func _check_imports() -> void:
	var key_event := InputEventKey.new()
	key_event.keycode = KEY_F9
	key_event.pressed = true
	get_viewport().push_input(key_event)
	var ok := _scenes.size() == MODELS.size()
	for rig: VehicleRig in _gallery_rigs:
		var assembly := rig.turret != null and rig.gun != null
		match rig.key:
			"scud": assembly = rig.rack != null and rig.missile != null
			"ms2017": assembly = rig.visual.find_child("Hull", true, false) != null
			"z10ag": assembly = rig.main_rotor != null and rig.tail_rotor != null
		var wheel_count := int({"zbl08ag": 8, "scud": 8, "ms2017": 4}.get(rig.key, 0))
		var textured := _has_albedo_texture(rig.visual)
		ok = ok and assembly and textured and rig.wheels.size() == wheel_count
		print("[中国装甲预览] 部件已载入 ", rig.key, " rig=", assembly,
			" wheels=", rig.wheels.size(), " textured=", textured)
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		var directory := OS.get_executable_path().get_base_dir().path_join("mods/china_armor_preview")
		ok = get_viewport().get_texture().get_image().save_png(directory.path_join("preview.png")) == OK and ok
		for rig: VehicleRig in _gallery_rigs:
			rig.demonstrate(1.65)
		await RenderingServer.frame_post_draw
		ok = get_viewport().get_texture().get_image().save_png(directory.path_join("preview_motion.png")) == OK and ok
		if "--china-armor-stock-reference" in OS.get_cmdline_user_args():
			ok = await _capture_stock_reference(directory) and ok
		if "--china-armor-ztz20-angles" in OS.get_cmdline_user_args():
			ok = await _capture_ztz20_angles(directory) and ok
	ok = _check_replacements() and ok
	if ok and "--china-armor-battle-check" in OS.get_cmdline_user_args():
		_panel.hide()
		await _check_battle()
		return
	get_tree().quit(0 if ok else 1)


func _has_albedo_texture(root: Node3D) -> bool:
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for index: int in part.mesh.get_surface_count():
			var material := part.get_active_material(index) as StandardMaterial3D
			if material != null and material.albedo_texture != null:
				return true
	return false


func _capture_stock_reference(directory: String) -> bool:
	var rig: VehicleRig = _gallery_rigs[0]
	var vehicle := load("res://scripts/vehicles/vehicle.gd") as Script
	var resource: Array = vehicle.call(&"visual_of", _kinds["T90"], 0)
	var model := (load(resource[0]) as PackedScene).instantiate() as Node3D
	var viewport := rig.visual.get_viewport() as SubViewport
	model.rotation.y = PI
	rig.visual.hide()
	viewport.add_child(model)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var ok := viewport.get_texture().get_image().save_png(directory.path_join("stock_t90_reference.png")) == OK
	model.queue_free()
	rig.visual.show()
	return ok


func _capture_ztz20_angles(directory: String) -> bool:
	for rig: VehicleRig in _gallery_rigs:
		if rig.key != "ztz20":
			continue
		var viewport := rig.visual.get_viewport() as SubViewport
		var camera := viewport.get_camera_3d()
		var box: AABB = _bounds[rig.key]
		camera.position = box.get_center() + Vector3(0.8, 0.76, -0.95) * box.size.length()
		camera.look_at(box.get_center())
		camera.size = box.size.length() * 0.95
		for angle: int in [0, 90, 180]:
			rig.turret.rotation.y = deg_to_rad(angle)
			rig.gun.rotation.x = -0.12
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var screenshot := directory.path_join("ztz20_%d.png" % angle)
			if viewport.get_texture().get_image().save_png(screenshot) != OK:
				return false
		print("[中国装甲预览] ZTZ-20 已拍摄 0°、90°、180° 检查图")
		return true
	return false


func _check_replacements() -> bool:
	var vehicle := load("res://scripts/vehicles/vehicle.gd") as Script
	var all_ok := true
	for key: String in MODELS:
		var kind: int = _kinds.get(MODELS[key][1], -1)
		if kind < 0:
			return false
		var native: Array = vehicle.call(&"visual_of", kind, 0)
		if not ResourceLoader.exists(native[0]):
			push_warning("[中国装甲预览] 原版资源缺失，当前构建无法检查 " + key)
			all_ok = false
			continue
		var hull := vehicle.new() as Node3D
		hull.set("kind", kind)
		var model := (load(native[0]) as PackedScene).instantiate() as Node3D
		model.name = "Model"
		hull.add_child(model)
		var parts := model.find_children("*", "MeshInstance3D", true, false)
		var before := parts.map(func(part: MeshInstance3D) -> bool: return part.visible)
		var swapped := _swap_model(hull) and model.has_node(NodePath(PREVIEW))
		if swapped:
			swapped = parts.all(func(part: MeshInstance3D) -> bool: return not part.visible)
			_restore_model(hull.get_instance_id())
		var restored := not model.has_node(NodePath(PREVIEW)) and before == parts.map(
			func(part: MeshInstance3D) -> bool: return part.visible)
		print("[中国装甲预览] 换模测试 ", key, " swapped=", swapped, " restored=", restored)
		all_ok = all_ok and swapped and restored
		hull.free()
	return all_ok


func _check_battle() -> void:
	var game := get_tree().current_scene
	while not is_instance_valid(game) or game.get("tester_menu") == null:
		await get_tree().process_frame
		game = get_tree().current_scene
	var trainer := get_tree().root.find_child("Mod*_ai_grace", false, false)
	var menu := game.get("tester_menu") as CanvasLayer
	if trainer == null or menu == null:
		get_tree().quit(2)
		return
	game.call(&"set_graphics", 0)
	menu.emit_signal(&"play_pressed", menu.get("map_idx"))
	while game.get("tester_menu") != null or game.get("pause_menu") == null:
		await get_tree().process_frame
	var reinforcement: RefCounted = trainer.get("_reinforcements")
	_set_battle_enabled(true)
	for key: String in MODELS:
		var kind: int = _kinds.get(MODELS[key][1], -1)
		var message: String = reinforcement.call(&"summon", game, true, kind)
		print("[中国装甲预览] 单人对局生成 ", key, " ", message)
	await get_tree().create_timer(0.8).timeout
	var verified := {}
	for rig: VehicleRig in _restored.values():
		if not verified.has(rig.key):
			verified[rig.key] = _check_motion(rig)
	var passed := verified.size() == MODELS.size() and not verified.values().has(false)
	print("[中国装甲预览] 单人对局动作 ", verified)
	_set_battle_enabled(false)
	get_tree().quit(0 if passed else 2)


func _check_motion(rig: VehicleRig) -> bool:
	var valid := true
	match rig.key:
		"scud": valid = _check_axis(rig, rig.native_rack, rig.rack, 0, -1.0)
		"z10ag":
			valid = _check_axis(rig, rig.native_main_rotor, rig.main_rotor, 1, 1.0)
			valid = _check_axis(rig, rig.native_tail_rotor, rig.tail_rotor, 0, -1.0) and valid
		"ms2017": valid = rig.wheels.size() == 4
		"plz05ag" when rig.native_turret == null or rig.native_gun == null:
			valid = _check_artillery(rig)
		_:
			valid = _check_axis(rig, rig.native_turret, rig.turret, 1, 1.0)
			valid = _check_axis(rig, rig.native_gun, rig.gun, 0, -1.0) and valid
	if not rig.wheels.is_empty():
		var before := rig.wheels[0].rotation.x
		var speed: float = rig.hull.get("_speed")
		rig.hull.set("_speed", 2.0)
		rig.update(0.1)
		rig.hull.set("_speed", speed)
		valid = not is_equal_approx(before, rig.wheels[0].rotation.x) and valid
	return valid


func _check_artillery(rig: VehicleRig) -> bool:
	if rig.native_launcher == null:
		return false
	var yaw: float = rig.native_launcher.get("_yaw")
	var pitch: float = rig.native_launcher.get("_elev")
	rig.native_launcher.set("_yaw", 0.35)
	rig.native_launcher.set("_elev", 0.20)
	rig.update(0.0)
	var valid_yaw := is_equal_approx(rig.turret.rotation.y, 0.35) if rig.native_turret == null else \
		_check_axis(rig, rig.native_turret, rig.turret, 1, 1.0)
	var valid_pitch := is_equal_approx(rig.gun.rotation.x, -0.20) if rig.native_gun == null else \
		_check_axis(rig, rig.native_gun, rig.gun, 0, -1.0)
	rig.native_launcher.set("_yaw", yaw)
	rig.native_launcher.set("_elev", pitch)
	rig.update(0.0)
	return valid_yaw and valid_pitch


func _check_axis(rig: VehicleRig, native: Node3D, custom: Node3D, axis: int, direction: float) -> bool:
	if native == null or custom == null:
		return false
	var rest := native.rotation[axis]
	native.rotation[axis] = 0.35
	rig.update(0.0)
	var passed := is_equal_approx(custom.rotation[axis], 0.35 * direction)
	native.rotation[axis] = rest
	rig.update(0.0)
	return passed
