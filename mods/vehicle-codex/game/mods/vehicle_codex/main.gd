extends CanvasLayer
## Defilade 联机大厅实时载具图鉴 MOD。
## 通过引擎元数据 &"community_vehicle_codex_open" 接入 F10 联机大厅右上角「载具图鉴」按钮。

const CodexData := preload("codex_data.gd")

const FACTION_META: Dictionary = {
	"all": {"zh": "全部", "en": "All", "col": Color(0.84, 0.72, 0.42)},
	"blue": {"zh": "乌军", "en": "Blue", "col": Color(0.38, 0.68, 0.96)},
	"red": {"zh": "俄军", "en": "Red", "col": Color(0.92, 0.42, 0.38)},
	"rebel": {"zh": "反抗军", "en": "Rebel", "col": Color(0.78, 0.68, 0.36)},
	"china": {"zh": "中国", "en": "China", "col": Color(0.96, 0.56, 0.32)},
}

const ROLE_META: Dictionary = {
	"all": {"zh": "全部类型", "en": "All Types", "tag": "ALL"},
	"mbt": {"zh": "主战坦克", "en": "MBT", "tag": "MBT"},
	"ifv": {"zh": "步战与装甲", "en": "IFV / APC", "tag": "IFV"},
	"light": {"zh": "轻型与特种", "en": "Light / Recon", "tag": "LTV"},
	"aa": {"zh": "防空", "en": "Air Defense", "tag": "AA"},
	"artillery": {"zh": "曲射与导弹", "en": "Artillery / TEL", "tag": "ARTY"},
	"heli": {"zh": "直升机", "en": "Helicopter", "tag": "HELI"},
}

var _data: Dictionary = {}
var _entries: Array[Dictionary] = []
var _filtered: Array[Dictionary] = []
var _selected_id: String = ""
var _compare_id: String = ""
var _compare_mode: bool = false
var _compare_pick_b: bool = true
var _skirmish_price: bool = true
var _recruited_only := true
var _faction_filter: String = "all"
var _role_filter: String = "all"
var _sort_mode: int = 0
var _search_query: String = ""
var _zh: bool = true

var _max_hp: float = 400.0
var _max_speed: float = 18.0
var _max_range: float = 380.0
var _max_price: float = 2000.0

var _theme: Theme
var _root: Control
var _backdrop: ColorRect
var _frame: PanelContainer
var _version_badge: Label
var _price_btn: Button
var _compare_btn: Button
var _search_edit: LineEdit
var _sort_opt: OptionButton
var _faction_btns: Dictionary = {}
var _role_btns: Dictionary = {}
var _list_box: VBoxContainer
var _list_count_lbl: Label
var _detail_box: VBoxContainer
var _footer_lbl: Label


func _ready() -> void:
	layer = 118
	process_mode = Node.PROCESS_MODE_ALWAYS
	Engine.set_meta(&"community_vehicle_codex_open", open_codex)
	print("[载具图鉴] 已注册 F10 联机大厅接口 (community_vehicle_codex_open)")


func _exit_tree() -> void:
	if Engine.has_meta(&"community_vehicle_codex_open"):
		var current: Variant = Engine.get_meta(&"community_vehicle_codex_open")
		if current is Callable and (current as Callable) == open_codex:
			Engine.remove_meta(&"community_vehicle_codex_open")


func _input(event: InputEvent) -> void:
	if _root == null or not _root.visible:
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			close_codex()
			get_viewport().set_input_as_handled()


func open_codex() -> void:
	_refresh_live_data()
	if _root == null:
		_build_ui()
	_sync_layout_size()
	_update_header_controls()
	_rebuild_list()
	_rebuild_detail()
	_root.show()


func close_codex() -> void:
	if _root != null:
		_root.hide()


func get_live_data() -> Dictionary:
	if _data.is_empty():
		_refresh_live_data()
	return _data


func _refresh_live_data() -> void:
	var game := get_tree().current_scene
	var menu := game.get("tester_menu") as CanvasLayer if game != null else null
	_data = CodexData.collect(is_instance_valid(menu) and menu.visible)
	_zh = bool(_data.get("zh", true))
	_entries.clear()
	var raw_entries: Variant = _data.get("entries", [])
	if raw_entries is Array:
		for item: Variant in (raw_entries as Array):
			if item is Dictionary:
				_entries.append(item as Dictionary)
	_max_hp = 1.0
	_max_speed = 1.0
	_max_range = 1.0
	_max_price = 1.0
	for e: Dictionary in _entries:
		_max_hp = maxf(_max_hp, float(e.get("hp", 0.0)))
		_max_speed = maxf(_max_speed, float(e.get("fwd_speed", 0.0)))
		_max_range = maxf(_max_range, float(e.get("max_range", 0.0)))
		_max_price = maxf(_max_price, float(e.get("price_skirmish", 0)))
	if _selected_id.is_empty() and not _entries.is_empty():
		_selected_id = str(_entries[0].get("id", ""))
	if _compare_id.is_empty() and _entries.size() >= 2:
		_compare_id = str(_entries[1].get("id", ""))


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


func _style_btn(btn: Button, bg: Color, hover: Color, border: Color, font_col: Color = Color(0.95, 0.96, 0.98), pad_h: int = 12, pad_v: int = 6) -> void:
	btn.add_theme_stylebox_override("normal", _make_box(bg, border, 6, 1, pad_h, pad_v))
	btn.add_theme_stylebox_override("hover", _make_box(hover, border.lightened(0.22), 6, 1, pad_h, pad_v))
	btn.add_theme_stylebox_override("pressed", _make_box(bg.darkened(0.20), border, 6, 1, pad_h, pad_v))
	btn.add_theme_stylebox_override("focus", _make_box(hover, border.lightened(0.22), 6, 1, pad_h, pad_v))
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", font_col)


func _build_theme() -> Theme:
	var t := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Segoe UI", "SimHei", "Noto Sans CJK SC"])
	t.default_font = font
	t.default_font_size = 14
	t.set_color("font_color", "Label", Color(0.90, 0.92, 0.95))
	var btn_norm := _make_box(Color(0.15, 0.18, 0.23), Color(0.30, 0.36, 0.44), 6, 1, 10, 5)
	var btn_hov := _make_box(Color(0.21, 0.26, 0.33), Color(0.78, 0.65, 0.36), 6, 1, 10, 5)
	var btn_prs := _make_box(Color(0.12, 0.15, 0.19), Color(0.78, 0.65, 0.36), 6, 1, 10, 5)
	for cls_name: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", cls_name, btn_norm)
		t.set_stylebox("hover", cls_name, btn_hov)
		t.set_stylebox("pressed", cls_name, btn_prs)
		t.set_stylebox("focus", cls_name, btn_hov)
		t.set_color("font_color", cls_name, Color(0.92, 0.94, 0.97))
		t.set_color("font_hover_color", cls_name, Color.WHITE)
	t.set_stylebox("normal", "LineEdit", _make_box(Color(0.06, 0.075, 0.095), Color(0.28, 0.34, 0.42), 6, 1, 10, 5))
	t.set_stylebox("focus", "LineEdit", _make_box(Color(0.07, 0.09, 0.115), Color(0.82, 0.68, 0.38), 6, 1, 10, 5))
	t.set_color("font_color", "LineEdit", Color(0.94, 0.96, 0.98))
	t.set_color("font_placeholder_color", "LineEdit", Color(0.50, 0.56, 0.63))
	t.set_stylebox("panel", "PopupMenu", _make_box(Color(0.09, 0.11, 0.135, 0.98), Color(0.55, 0.47, 0.28), 6, 1, 6, 6))
	t.set_stylebox("hover", "PopupMenu", _make_box(Color(0.20, 0.25, 0.32), Color(0.76, 0.63, 0.35), 4, 0, 6, 4))
	t.set_color("font_color", "PopupMenu", Color(0.92, 0.94, 0.97))
	return t


func _build_ui() -> void:
	_theme = _build_theme()
	_root = Control.new()
	_root.name = "VehicleCodexRoot"
	_root.theme = _theme
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.015, 0.022, 0.035, 0.76)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(_on_backdrop_input)
	_root.add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	_frame = PanelContainer.new()
	var frame_sb := _make_box(Color(0.072, 0.086, 0.106, 0.98), Color(0.82, 0.68, 0.36, 0.92), 10, 2, 18, 14)
	frame_sb.shadow_size = 28
	frame_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.75)
	_frame.add_theme_stylebox_override("panel", frame_sb)
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_frame)

	var main_col := VBoxContainer.new()
	main_col.add_theme_constant_override("separation", 10)
	main_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_frame.add_child(main_col)

	# --- Header Row ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	main_col.add_child(header)

	var title_lbl := Label.new()
	title_lbl.text = "载具图鉴 · 实时战斗数据" if _zh else "Vehicle Codex · Live Stats"
	title_lbl.add_theme_font_size_override("font_size", 21)
	title_lbl.add_theme_color_override("font_color", Color(0.96, 0.86, 0.56))
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_lbl)

	var badge_box := PanelContainer.new()
	badge_box.add_theme_stylebox_override("panel", _make_box(Color(0.13, 0.16, 0.21), Color(0.38, 0.45, 0.55), 12, 1, 10, 3))
	_version_badge = Label.new()
	_version_badge.add_theme_font_size_override("font_size", 12)
	_version_badge.add_theme_color_override("font_color", Color(0.72, 0.82, 0.92))
	badge_box.add_child(_version_badge)
	header.add_child(badge_box)

	_price_btn = Button.new()
	_price_btn.focus_mode = Control.FOCUS_NONE
	_price_btn.pressed.connect(_on_toggle_price_mode)
	header.add_child(_price_btn)

	_compare_btn = Button.new()
	_compare_btn.focus_mode = Control.FOCUS_NONE
	_compare_btn.pressed.connect(_on_toggle_compare)
	header.add_child(_compare_btn)

	var refresh_btn := Button.new()
	refresh_btn.text = "刷新数据" if _zh else "Refresh"
	refresh_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(refresh_btn, Color(0.14, 0.22, 0.20), Color(0.19, 0.30, 0.27), Color(0.34, 0.58, 0.48), Color(0.80, 0.96, 0.88))
	refresh_btn.pressed.connect(_on_refresh_pressed)
	header.add_child(refresh_btn)

	var close_btn := Button.new()
	close_btn.text = "关闭 (Esc)" if _zh else "Close (Esc)"
	close_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(close_btn, Color(0.28, 0.14, 0.14), Color(0.38, 0.18, 0.18), Color(0.68, 0.34, 0.34), Color(0.98, 0.86, 0.86))
	close_btn.pressed.connect(close_codex)
	header.add_child(close_btn)

	# --- Filter Bar ---
	var filter_panel := PanelContainer.new()
	filter_panel.add_theme_stylebox_override("panel", _make_box(Color(0.10, 0.12, 0.15, 0.95), Color(0.22, 0.27, 0.34), 8, 1, 10, 8))
	main_col.add_child(filter_panel)

	var filter_col := VBoxContainer.new()
	filter_col.add_theme_constant_override("separation", 7)
	filter_panel.add_child(filter_col)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	filter_col.add_child(row1)

	for fk: String in ["all", "blue", "red", "rebel", "china"]:
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(_on_faction_selected.bind(fk))
		row1.add_child(btn)
		_faction_btns[fk] = btn

	var spacer1 := Control.new()
	spacer1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(spacer1)

	_search_edit = LineEdit.new()
	_search_edit.custom_minimum_size.x = 220
	_search_edit.placeholder_text = "搜索型号、武器或特性..." if _zh else "Search vehicle, weapon..."
	_search_edit.clear_button_enabled = true
	_search_edit.text_changed.connect(_on_search_changed)
	row1.add_child(_search_edit)

	_sort_opt = OptionButton.new()
	_sort_opt.focus_mode = Control.FOCUS_NONE
	_sort_opt.custom_minimum_size.x = 150
	for s_lbl: String in ([
		"默认阵营排序", "造价：低 -> 高", "造价：高 -> 低", "生命值：高 -> 低", "航速：快 -> 慢", "射程：远 -> 近"
	] if _zh else [
		"Default Order", "Cost: Low -> High", "Cost: High -> Low", "HP: High -> Low", "Speed: Fast -> Slow", "Range: Long -> Short"
	]):
		_sort_opt.add_item(s_lbl)
	_sort_opt.item_selected.connect(_on_sort_changed)
	row1.add_child(_sort_opt)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	filter_col.add_child(row2)

	for rk: String in ["all", "mbt", "ifv", "light", "aa", "artillery", "heli"]:
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 12)
		var rmeta: Dictionary = ROLE_META[rk] as Dictionary
		btn.text = str(rmeta["zh" if _zh else "en"])
		btn.pressed.connect(_on_role_selected.bind(rk))
		row2.add_child(btn)
		_role_btns[rk] = btn

	var recruited := CheckButton.new()
	recruited.text = "仅实装调价单位" if _zh else "Adjusted recruits"
	recruited.tooltip_text = "只显示可招募且实装价格有调整的单位。关闭可查看图鉴全部条目。" if _zh else "Show recruitable units with adjusted prices. Turn off to see all entries."
	recruited.button_pressed = _recruited_only
	recruited.toggled.connect(_on_recruits_toggled)
	row2.add_child(recruited)

	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(spacer2)

	_list_count_lbl = Label.new()
	_list_count_lbl.add_theme_font_size_override("font_size", 12)
	_list_count_lbl.add_theme_color_override("font_color", Color(0.68, 0.75, 0.84))
	row2.add_child(_list_count_lbl)

	# --- Split Body ---
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_col.add_child(body)

	# Left vehicle list
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size.x = 345
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.add_theme_stylebox_override("panel", _make_box(Color(0.09, 0.108, 0.132, 0.96), Color(0.22, 0.27, 0.34), 8, 1, 6, 6))
	body.add_child(left_panel)

	var left_scroll := ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.add_child(left_scroll)

	_list_box = VBoxContainer.new()
	_list_box.add_theme_constant_override("separation", 5)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.add_child(_list_box)

	# Right details / compare panel
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", _make_box(Color(0.092, 0.11, 0.136, 0.96), Color(0.24, 0.29, 0.36), 8, 1, 12, 10))
	body.add_child(right_panel)

	var right_scroll := ScrollContainer.new()
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_child(right_scroll)

	_detail_box = VBoxContainer.new()
	_detail_box.add_theme_constant_override("separation", 10)
	_detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(_detail_box)

	# --- Footer ---
	_footer_lbl = Label.new()
	_footer_lbl.add_theme_font_size_override("font_size", 11)
	_footer_lbl.add_theme_color_override("font_color", Color(0.58, 0.65, 0.74))
	_footer_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main_col.add_child(_footer_lbl)

	if get_viewport() != null:
		get_viewport().size_changed.connect(_sync_layout_size)


func _sync_layout_size() -> void:
	if _frame == null or get_viewport() == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = Vector2(1280.0, 720.0)
	var w: float = clampf(vp.x - 44.0, 760.0, 1240.0)
	var h: float = clampf(vp.y - 44.0, 520.0, 780.0)
	_frame.custom_minimum_size = Vector2(w, h)


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			close_codex()


func _on_recruits_toggled(enabled: bool) -> void:
	_recruited_only = enabled
	_rebuild_list()
	_rebuild_detail()


func _on_toggle_price_mode() -> void:
	_skirmish_price = not _skirmish_price
	_update_header_controls()
	_rebuild_list()
	_rebuild_detail()


func _on_toggle_compare() -> void:
	_compare_mode = not _compare_mode
	_update_header_controls()
	_rebuild_list()
	_rebuild_detail()


func _on_refresh_pressed() -> void:
	_refresh_live_data()
	_update_header_controls()
	_rebuild_list()
	_rebuild_detail()


func _on_faction_selected(fk: String) -> void:
	_faction_filter = fk
	_update_header_controls()
	_rebuild_list()


func _on_role_selected(rk: String) -> void:
	_role_filter = rk
	_update_header_controls()
	_rebuild_list()


func _on_search_changed(text: String) -> void:
	_search_query = text.strip_edges().to_lower()
	_rebuild_list()


func _on_sort_changed(idx: int) -> void:
	_sort_mode = idx
	_rebuild_list()


func _update_header_controls() -> void:
	if _version_badge != null:
		var bv: String = str(_data.get("bundle_version", "?"))
		var gv: String = str(_data.get("game_version", "?"))
		_version_badge.text = "整合包 v%s · 游戏 %s" % [bv, gv] if _zh else "Pack v%s · Game %s" % [bv, gv]

	if _price_btn != null:
		if _skirmish_price:
			_price_btn.text = "价格：实际招募价" if _zh else "Cost: Recruit"
			_style_btn(_price_btn, Color(0.36, 0.27, 0.10), Color(0.48, 0.36, 0.14), Color(0.86, 0.70, 0.36), Color(0.99, 0.92, 0.68))
		else:
			_price_btn.text = "价格：原版底层基价" if _zh else "Cost: Raw Base"
			_style_btn(_price_btn, Color(0.16, 0.20, 0.26), Color(0.22, 0.28, 0.36), Color(0.46, 0.56, 0.68), Color(0.86, 0.92, 0.98))

	if _compare_btn != null:
		if _compare_mode:
			_compare_btn.text = "退出双车对比" if _zh else "Exit Compare"
			_style_btn(_compare_btn, Color(0.16, 0.30, 0.42), Color(0.22, 0.38, 0.52), Color(0.44, 0.76, 0.96), Color(0.90, 0.98, 1.0))
		else:
			_compare_btn.text = "双车对比" if _zh else "Compare 2"
			_style_btn(_compare_btn, Color(0.15, 0.19, 0.25), Color(0.22, 0.28, 0.36), Color(0.38, 0.46, 0.58))

	# Update faction button labels & active states
	var fcounts: Dictionary = {"all": _entries.size(), "blue": 0, "red": 0, "rebel": 0, "china": 0}
	for e: Dictionary in _entries:
		var fk: String = str(e.get("faction", ""))
		fcounts[fk] = int(fcounts.get(fk, 0)) + 1

	for fk_var: Variant in _faction_btns.keys():
		var fk: String = str(fk_var)
		var btn: Button = _faction_btns[fk] as Button
		var fm: Dictionary = FACTION_META[fk] as Dictionary
		var col: Color = fm["col"] as Color
		btn.text = "%s (%d)" % [str(fm["zh" if _zh else "en"]), int(fcounts.get(fk, 0))]
		if _faction_filter == fk:
			_style_btn(btn, col.darkened(0.62), col.darkened(0.50), col, Color.WHITE, 10, 4)
		else:
			_style_btn(btn, Color(0.13, 0.16, 0.20), Color(0.19, 0.23, 0.29), Color(0.26, 0.31, 0.38), Color(0.80, 0.84, 0.90), 10, 4)

	for rk_var: Variant in _role_btns.keys():
		var rk: String = str(rk_var)
		var btn: Button = _role_btns[rk] as Button
		if _role_filter == rk:
			_style_btn(btn, Color(0.32, 0.25, 0.11), Color(0.42, 0.33, 0.15), Color(0.85, 0.70, 0.36), Color(0.99, 0.92, 0.68), 9, 3)
		else:
			_style_btn(btn, Color(0.12, 0.145, 0.18), Color(0.18, 0.22, 0.28), Color(0.24, 0.29, 0.36), Color(0.76, 0.81, 0.88), 9, 3)

	if _footer_lbl != null:
		var notes_var: Variant = _data.get("notes", [])
		var lines: PackedStringArray = PackedStringArray()
		if notes_var is Array:
			for n: Variant in (notes_var as Array):
				lines.append("• " + str(n))
		_footer_lbl.text = "   ".join(lines)


func _entry_price(e: Dictionary) -> int:
	return int(e.get("price_skirmish", 0)) if _skirmish_price else int(e.get("price_base", 0))


func _matches_search(e: Dictionary) -> bool:
	if _search_query.is_empty():
		return true
	var hay: String = (str(e.get("name_zh", "")) + " " + str(e.get("name_en", "")) + " " + str(e.get("kind_name", ""))).to_lower()
	if hay.contains(_search_query):
		return true
	var weapons: Variant = e.get("weapons", [])
	if weapons is Array:
		for w: Variant in (weapons as Array):
			if w is Dictionary:
				var wd: Dictionary = w as Dictionary
				var ws: String = (str(wd.get("name", "")) + " " + str(wd.get("detail", ""))).to_lower()
				if ws.contains(_search_query):
					return true
	var specials: Variant = e.get("specials", [])
	if specials is Array:
		for sp: Variant in (specials as Array):
			if str(sp).to_lower().contains(_search_query):
				return true
	return false


func _rebuild_list() -> void:
	if _list_box == null:
		return
	for ch: Node in _list_box.get_children():
		ch.queue_free()

	_filtered.clear()
	for e: Dictionary in _entries:
		if _recruited_only and (not bool(e.get("recruitable", false)) or not bool(e.get("has_adjusted_price", false))):
			continue
		if _faction_filter != "all" and str(e.get("faction", "")) != _faction_filter:
			continue
		if _role_filter != "all" and str(e.get("role", "")) != _role_filter:
			continue
		if not _matches_search(e):
			continue
		_filtered.append(e)

	if _sort_mode == 1:
		_filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _entry_price(a) < _entry_price(b))
	elif _sort_mode == 2:
		_filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _entry_price(a) > _entry_price(b))
	elif _sort_mode == 3:
		_filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("hp", 0.0)) > float(b.get("hp", 0.0)))
	elif _sort_mode == 4:
		_filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("fwd_speed", 0.0)) > float(b.get("fwd_speed", 0.0)))
	elif _sort_mode == 5:
		_filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("max_range", 0.0)) > float(b.get("max_range", 0.0)))

	if not _filtered.is_empty() and not _filtered.any(func(e: Dictionary) -> bool: return e.get("id") == _selected_id):
		_selected_id = str(_filtered[0].id)
	if _list_count_lbl != null:
		_list_count_lbl.text = "共 %d / %d 辆武装载具" % [_filtered.size(), _entries.size()] if _zh else "%d / %d Vehicles" % [_filtered.size(), _entries.size()]

	if _filtered.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "未找到匹配的载具。" if _zh else "No matching vehicles."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_color_override("font_color", Color(0.60, 0.66, 0.74))
		_list_box.add_child(empty_lbl)
		return

	for e: Dictionary in _filtered:
		_list_box.add_child(_make_list_card(e))


func _make_list_card(e: Dictionary) -> Button:
	var eid: String = str(e.get("id", ""))
	var fk: String = str(e.get("faction", "blue"))
	var rk: String = str(e.get("role", "mbt"))
	var fm: Dictionary = FACTION_META.get(fk, FACTION_META["blue"]) as Dictionary
	var rm: Dictionary = ROLE_META.get(rk, ROLE_META["mbt"]) as Dictionary
	var accent: Color = fm["col"] as Color

	var is_a: bool = (eid == _selected_id)
	var is_b: bool = (_compare_mode and eid == _compare_id)

	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0, 56)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var bg: Color = Color(0.13, 0.155, 0.19)
	var bdr: Color = Color(0.22, 0.26, 0.33)
	if is_a:
		bg = Color(0.20, 0.22, 0.16)
		bdr = Color(0.90, 0.74, 0.38)
	elif is_b:
		bg = Color(0.13, 0.21, 0.28)
		bdr = Color(0.42, 0.78, 0.96)
	_style_btn(btn, bg, bg.lightened(0.08), bdr, Color.WHITE, 6, 4)
	btn.pressed.connect(_on_vehicle_clicked.bind(eid))

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 6.0
	row.offset_right = -8.0
	row.offset_top = 4.0
	row.offset_bottom = -4.0
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(row)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(4, 0)
	bar.color = accent
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)

	row.add_child(_make_thumb(e, Vector2(64, 42), 11))

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 5)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(title_row)

	var name_lbl := Label.new()
	name_lbl.text = str(e.get("display_name", ""))
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color", Color(0.96, 0.97, 0.99))
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(name_lbl)

	if _compare_mode and (is_a or is_b):
		var slot_lbl := Label.new()
		slot_lbl.text = "[A]" if is_a else "[B]"
		slot_lbl.add_theme_font_size_override("font_size", 12)
		slot_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.42) if is_a else Color(0.48, 0.86, 1.0))
		slot_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_row.add_child(slot_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "%s · %s" % [str(fm["zh" if _zh else "en"]), str(rm["zh" if _zh else "en"])]
	sub_lbl.add_theme_font_size_override("font_size", 11)
	sub_lbl.add_theme_color_override("font_color", accent.lightened(0.25))
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(sub_lbl)

	var right_col := VBoxContainer.new()
	right_col.alignment = BoxContainer.ALIGNMENT_CENTER
	right_col.add_theme_constant_override("separation", 2)
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(right_col)

	var price_lbl := Label.new()
	price_lbl.text = "$%d" % _entry_price(e)
	price_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price_lbl.add_theme_font_size_override("font_size", 14)
	price_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.44))
	price_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.add_child(price_lbl)

	var hp_lbl := Label.new()
	hp_lbl.text = "HP %d" % roundi(float(e.get("hp", 0.0)))
	hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hp_lbl.add_theme_font_size_override("font_size", 11)
	hp_lbl.add_theme_color_override("font_color", Color(0.56, 0.86, 0.68))
	hp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.add_child(hp_lbl)

	return btn


func _make_thumb(e: Dictionary, sz: Vector2, tag_size: int) -> Control:
	var fk: String = str(e.get("faction", "blue"))
	var rk: String = str(e.get("role", "mbt"))
	var fm: Dictionary = FACTION_META.get(fk, FACTION_META["blue"]) as Dictionary
	var rm: Dictionary = ROLE_META.get(rk, ROLE_META["mbt"]) as Dictionary
	var accent: Color = fm["col"] as Color

	var box := PanelContainer.new()
	box.custom_minimum_size = sz
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", _make_box(Color(0.06, 0.075, 0.095), accent.darkened(0.35), 6, 1, 3, 3))

	var tex_var: Variant = e.get("icon", null)
	if tex_var is Texture2D:
		var tr := TextureRect.new()
		tr.texture = tex_var as Texture2D
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(tr)
	else:
		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(vb)
		var tag := Label.new()
		tag.text = str(rm["tag"])
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.add_theme_font_size_override("font_size", tag_size + 2)
		tag.add_theme_color_override("font_color", accent.lightened(0.2))
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(tag)
		var code := Label.new()
		code.text = str(e.get("kind_name", ""))
		code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		code.add_theme_font_size_override("font_size", maxi(9, tag_size - 2))
		code.add_theme_color_override("font_color", Color(0.62, 0.68, 0.76))
		code.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(code)

	return box


func _find_entry(eid: String) -> Dictionary:
	for e: Dictionary in _entries:
		if str(e.get("id", "")) == eid:
			return e
	return _entries[0] if not _entries.is_empty() else {}


func _on_vehicle_clicked(eid: String) -> void:
	if _compare_mode:
		if _compare_pick_b:
			_compare_id = eid
		else:
			_selected_id = eid
	else:
		_selected_id = eid
	_rebuild_list()
	_rebuild_detail()


func _on_set_as_compare_b(eid: String) -> void:
	_compare_id = eid
	_compare_mode = true
	_compare_pick_b = true
	_update_header_controls()
	_rebuild_list()
	_rebuild_detail()


func _on_swap_compare() -> void:
	var tmp: String = _selected_id
	_selected_id = _compare_id
	_compare_id = tmp
	_rebuild_list()
	_rebuild_detail()


func _on_pick_slot(pick_b: bool) -> void:
	_compare_pick_b = pick_b
	_rebuild_detail()


func _rebuild_detail() -> void:
	if _detail_box == null:
		return
	for ch: Node in _detail_box.get_children():
		ch.queue_free()
	if _entries.is_empty():
		return
	if _compare_mode:
		_build_compare_view()
	else:
		_build_single_view(_find_entry(_selected_id))


func _card_box(title: String, accent: Color = Color(0.84, 0.72, 0.42)) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_box(Color(0.115, 0.136, 0.168, 0.95), Color(0.23, 0.28, 0.36), 8, 1, 12, 10))
	_detail_box.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)
	if not title.is_empty():
		var h := Label.new()
		h.text = title
		h.add_theme_font_size_override("font_size", 14)
		h.add_theme_color_override("font_color", accent)
		col.add_child(h)
		var sep := HSeparator.new()
		col.add_child(sep)
	return col


func _kv_row(parent: Control, key_text: String, val_text: String, val_col: Color = Color(0.94, 0.96, 0.98)) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var k := Label.new()
	k.text = key_text
	k.add_theme_font_size_override("font_size", 13)
	k.add_theme_color_override("font_color", Color(0.66, 0.72, 0.80))
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(k)
	var v := Label.new()
	v.text = val_text
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_font_size_override("font_size", 13)
	v.add_theme_color_override("font_color", val_col)
	row.add_child(v)


func _stat_bar(parent: Control, label_text: String, value_text: String, ratio: float, fill_col: Color) -> void:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	parent.add_child(col)

	var top := HBoxContainer.new()
	col.add_child(top)
	var l := Label.new()
	l.text = label_text
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.68, 0.74, 0.82))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(l)
	var v := Label.new()
	v.text = value_text
	v.add_theme_font_size_override("font_size", 13)
	v.add_theme_color_override("font_color", fill_col.lightened(0.25))
	top.add_child(v)

	var track := PanelContainer.new()
	track.custom_minimum_size = Vector2(0, 8)
	track.add_theme_stylebox_override("panel", _make_box(Color(0.06, 0.075, 0.10), Color(0.18, 0.22, 0.28), 4, 1, 0, 0))
	col.add_child(track)

	var bar_wrap := HBoxContainer.new()
	bar_wrap.add_theme_constant_override("separation", 0)
	track.add_child(bar_wrap)
	var clamped: float = clampf(ratio, 0.04, 1.0)
	var fill := ColorRect.new()
	fill.color = fill_col
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill.size_flags_stretch_ratio = clamped
	bar_wrap.add_child(fill)
	if clamped < 0.999:
		var rest := Control.new()
		rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rest.size_flags_stretch_ratio = 1.0 - clamped
		bar_wrap.add_child(rest)


func _build_single_view(e: Dictionary) -> void:
	var fk: String = str(e.get("faction", "blue"))
	var rk: String = str(e.get("role", "mbt"))
	var fm: Dictionary = FACTION_META.get(fk, FACTION_META["blue"]) as Dictionary
	var rm: Dictionary = ROLE_META.get(rk, ROLE_META["mbt"]) as Dictionary
	var accent: Color = fm["col"] as Color

	# Hero Banner
	var hero := PanelContainer.new()
	hero.add_theme_stylebox_override("panel", _make_box(Color(0.115, 0.138, 0.172, 0.98), accent.darkened(0.18), 8, 1, 14, 12))
	_detail_box.add_child(hero)

	var hero_row := HBoxContainer.new()
	hero_row.add_theme_constant_override("separation", 14)
	hero.add_child(hero_row)

	hero_row.add_child(_make_thumb(e, Vector2(168, 108), 16))

	var hero_info := VBoxContainer.new()
	hero_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_info.add_theme_constant_override("separation", 5)
	hero_row.add_child(hero_info)

	var h_title := Label.new()
	h_title.text = str(e.get("display_name", ""))
	h_title.add_theme_font_size_override("font_size", 22)
	h_title.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90))
	hero_info.add_child(h_title)

	var h_sub := Label.new()
	h_sub.text = "%s  ·  %s  ·  %s" % [str(e.get("sub_name", "")), str(fm["zh" if _zh else "en"]), str(rm["zh" if _zh else "en"])]
	h_sub.add_theme_font_size_override("font_size", 13)
	h_sub.add_theme_color_override("font_color", accent.lightened(0.25))
	hero_info.add_child(h_sub)

	var price_row := HBoxContainer.new()
	price_row.add_theme_constant_override("separation", 12)
	hero_info.add_child(price_row)

	var p_main := Label.new()
	var price_label: String
	if _skirmish_price:
		price_label = "实际招募价：%d" if _zh else "Recruit cost: %d"
	else:
		price_label = "底层基价：%d" if _zh else "Base cost: %d"
	p_main.text = price_label % _entry_price(e)
	p_main.add_theme_font_size_override("font_size", 16)
	p_main.add_theme_color_override("font_color", Color(0.98, 0.84, 0.44))
	price_row.add_child(p_main)

	var p_alt := Label.new()
	p_alt.text = "(%s%s)" % [str(e.get("price_formula", "")), "" if bool(e.get("factory_discount", true)) else " · 不享产房折扣"]
	p_alt.add_theme_font_size_override("font_size", 12)
	p_alt.add_theme_color_override("font_color", Color(0.68, 0.74, 0.82))
	price_row.add_child(p_alt)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	hero_info.add_child(btn_row)

	var cmp_btn := Button.new()
	cmp_btn.text = "加入双车对比" if _zh else "Compare This"
	cmp_btn.focus_mode = Control.FOCUS_NONE
	cmp_btn.add_theme_font_size_override("font_size", 12)
	_style_btn(cmp_btn, Color(0.16, 0.24, 0.34), Color(0.22, 0.33, 0.46), Color(0.42, 0.70, 0.92), Color(0.88, 0.96, 1.0), 10, 4)
	cmp_btn.pressed.connect(_on_set_as_compare_b.bind(str(e.get("id", ""))))
	btn_row.add_child(cmp_btn)

	# 4 Quick Stat Bars
	var bars_panel := PanelContainer.new()
	bars_panel.add_theme_stylebox_override("panel", _make_box(Color(0.105, 0.125, 0.155, 0.95), Color(0.22, 0.27, 0.34), 8, 1, 12, 9))
	_detail_box.add_child(bars_panel)
	var bars_grid := GridContainer.new()
	bars_grid.columns = 2
	bars_grid.add_theme_constant_override("h_separation", 18)
	bars_grid.add_theme_constant_override("v_separation", 8)
	bars_panel.add_child(bars_grid)

	var hp_v: float = float(e.get("hp", 0.0))
	var spd_v: float = float(e.get("fwd_speed", 0.0))
	var rng_v: float = float(e.get("max_range", 0.0))
	var prc_v: float = float(_entry_price(e))
	_stat_bar(bars_grid, "生命值 (HP)", "%d" % roundi(hp_v), hp_v / _max_hp, Color(0.36, 0.78, 0.52))
	_stat_bar(bars_grid, "最大射程", "%s m" % CodexData._fmt_num(rng_v), rng_v / _max_range, Color(0.36, 0.74, 0.96))
	_stat_bar(bars_grid, "前进航速", "%s m/s" % CodexData._fmt_num(spd_v), spd_v / _max_speed, Color(0.76, 0.62, 0.96))
	_stat_bar(bars_grid, "实装造价" if _skirmish_price else "底层基价", "%d" % roundi(prc_v), prc_v / _max_price, Color(0.94, 0.74, 0.32))

	# 2-Column Armor + Mobility Cards
	var two_col := HBoxContainer.new()
	two_col.add_theme_constant_override("separation", 10)
	_detail_box.add_child(two_col)

	# Armor Card
	var armor_panel := PanelContainer.new()
	armor_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	armor_panel.add_theme_stylebox_override("panel", _make_box(Color(0.115, 0.136, 0.168, 0.95), Color(0.23, 0.28, 0.36), 8, 1, 12, 10))
	two_col.add_child(armor_panel)
	var armor_col := VBoxContainer.new()
	armor_col.add_theme_constant_override("separation", 5)
	armor_panel.add_child(armor_col)
	var ah := Label.new()
	ah.text = "防护与生存" if _zh else "Armor & Survivability"
	ah.add_theme_font_size_override("font_size", 14)
	ah.add_theme_color_override("font_color", Color(0.56, 0.88, 0.68))
	armor_col.add_child(ah)
	armor_col.add_child(HSeparator.new())

	_kv_row(armor_col, "生命值", "%d HP" % roundi(hp_v), Color(0.62, 0.94, 0.72))
	_kv_row(armor_col, "正 / 侧 / 背 承伤", "×%s / ×%s / ×%s" % [
		CodexData._fmt_num(float(e.get("armor_front", 1.0)), 2),
		CodexData._fmt_num(float(e.get("armor_side", 1.0)), 2),
		CodexData._fmt_num(float(e.get("armor_rear", 1.0)), 2),
	])
	var ric: float = float(e.get("ricochet", 0.0))
	var ric_text: String = "%d%%（疲劳衰减 ×%s）" % [roundi(ric * 100.0), CodexData._fmt_num(float(e.get("ricochet_fatigue", 0.8)), 2)] if ric > 0.0 else "无"
	_kv_row(armor_col, "正面跳弹率", ric_text, Color(0.95, 0.84, 0.48) if ric > 0.0 else Color(0.65, 0.70, 0.76))
	var era_text: String = "配备" + ("（%d 块模块）" % int(e.get("era_count", 0)) if int(e.get("era_count", 0)) > 0 else "（通用爆反）") if bool(e.get("has_era", false)) else "无"
	_kv_row(armor_col, "爆炸反应装甲 (ERA)", era_text)
	var aps_n: int = int(e.get("aps_charges", 0))
	_kv_row(armor_col, "主动防御 (APS)", "%d 次拦截充能" % aps_n if aps_n > 0 else "无", Color(0.48, 0.88, 1.0) if aps_n > 0 else Color(0.65, 0.70, 0.76))
	var smk_n: int = int(e.get("smoke_charges", 0))
	_kv_row(armor_col, "烟雾弹发射器", "%d 次齐射" % smk_n if smk_n > 0 else "无")

	# Mobility Card
	var mob_panel := PanelContainer.new()
	mob_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mob_panel.add_theme_stylebox_override("panel", _make_box(Color(0.115, 0.136, 0.168, 0.95), Color(0.23, 0.28, 0.36), 8, 1, 12, 10))
	two_col.add_child(mob_panel)
	var mob_col := VBoxContainer.new()
	mob_col.add_theme_constant_override("separation", 5)
	mob_panel.add_child(mob_col)
	var mh := Label.new()
	mh.text = "机动与运载" if _zh else "Mobility & Transport"
	mh.add_theme_font_size_override("font_size", 14)
	mh.add_theme_color_override("font_color", Color(0.76, 0.66, 0.98))
	mob_col.add_child(mh)
	mob_col.add_child(HSeparator.new())

	_kv_row(mob_col, "前进极速", "%s m/s" % CodexData._fmt_num(spd_v), Color(0.84, 0.76, 1.0))
	var rev_v: float = float(e.get("rev_speed", 0.0))
	_kv_row(mob_col, "倒车极速", "%s m/s" % CodexData._fmt_num(rev_v) if rev_v > 0.0 else "空中悬停 / 转向")
	var in_s: int = int(e.get("seats_inside", 0))
	var dk_s: int = int(e.get("seats_deck", 0))
	_kv_row(mob_col, "舱内载员", "%d 人" % in_s if in_s > 0 else "不可载员")
	_kv_row(mob_col, "车顶搭载位", "%d 人" % dk_s if dk_s > 0 else "无")
	_kv_row(mob_col, "产能折扣", "享兵营/工厂 -2%/座（上限 -20%）" if bool(e.get("factory_discount", true)) else "战略武器不享折扣")

	# Weapons Card
	var wep_col := _card_box("武器系统与实时射程" if _zh else "Weapons & Live Ranges", Color(0.46, 0.82, 0.98))
	var weapons: Variant = e.get("weapons", [])
	if weapons is Array:
		for w_var: Variant in (weapons as Array):
			if not (w_var is Dictionary):
				continue
			var w: Dictionary = w_var as Dictionary
			var wbox := PanelContainer.new()
			wbox.add_theme_stylebox_override("panel", _make_box(Color(0.085, 0.102, 0.128), Color(0.20, 0.26, 0.34), 6, 1, 10, 7))
			wep_col.add_child(wbox)
			var wv := VBoxContainer.new()
			wv.add_theme_constant_override("separation", 3)
			wbox.add_child(wv)
			var wtop := HBoxContainer.new()
			wv.add_child(wtop)
			var wn := Label.new()
			wn.text = str(w.get("name", ""))
			wn.add_theme_font_size_override("font_size", 14)
			wn.add_theme_color_override("font_color", Color(0.96, 0.90, 0.64))
			wn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			wtop.add_child(wn)
			var wr := Label.new()
			wr.text = "射程：" + str(w.get("range", ""))
			wr.add_theme_font_size_override("font_size", 13)
			wr.add_theme_color_override("font_color", Color(0.48, 0.86, 1.0))
			wtop.add_child(wr)
			var wmeta := Label.new()
			wmeta.text = "%s  |  %s" % [str(w.get("rate", "")), str(w.get("detail", ""))]
			wmeta.add_theme_font_size_override("font_size", 12)
			wmeta.add_theme_color_override("font_color", Color(0.76, 0.82, 0.88))
			wmeta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			wv.add_child(wmeta)

	# Ammo & Specials Card
	var sp_col := _card_box("备弹补给与专属机制" if _zh else "Ammo, Resupply & Specials", Color(0.96, 0.76, 0.40))
	var ammo_lines: Variant = e.get("ammo_lines", [])
	if ammo_lines is Array:
		for al: Variant in (ammo_lines as Array):
			var l := Label.new()
			l.text = "▸ " + str(al)
			l.add_theme_font_size_override("font_size", 13)
			l.add_theme_color_override("font_color", Color(0.86, 0.90, 0.95))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sp_col.add_child(l)
	var specials: Variant = e.get("specials", [])
	if specials is Array and not (specials as Array).is_empty():
		sp_col.add_child(HSeparator.new())
		for sp: Variant in (specials as Array):
			var l := Label.new()
			l.text = "★ " + str(sp)
			l.add_theme_font_size_override("font_size", 13)
			l.add_theme_color_override("font_color", Color(0.98, 0.86, 0.56))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sp_col.add_child(l)


func _build_compare_view() -> void:
	var a: Dictionary = _find_entry(_selected_id)
	var b: Dictionary = _find_entry(_compare_id)

	# Slot switcher toolbar
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	_detail_box.add_child(bar)

	var btn_a := Button.new()
	btn_a.text = "点击左侧替换 [A]：%s" % str(a.get("display_name", ""))
	btn_a.focus_mode = Control.FOCUS_NONE
	btn_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not _compare_pick_b:
		_style_btn(btn_a, Color(0.36, 0.28, 0.12), Color(0.46, 0.36, 0.16), Color(0.95, 0.78, 0.38), Color(1.0, 0.95, 0.76))
	else:
		_style_btn(btn_a, Color(0.14, 0.17, 0.22), Color(0.20, 0.25, 0.32), Color(0.36, 0.42, 0.50))
	btn_a.pressed.connect(_on_pick_slot.bind(false))
	bar.add_child(btn_a)

	var swap_btn := Button.new()
	swap_btn.text = "⇄ 互换"
	swap_btn.focus_mode = Control.FOCUS_NONE
	_style_btn(swap_btn, Color(0.18, 0.22, 0.28), Color(0.26, 0.32, 0.40), Color(0.55, 0.62, 0.72))
	swap_btn.pressed.connect(_on_swap_compare)
	bar.add_child(swap_btn)

	var btn_b := Button.new()
	btn_b.text = "点击左侧替换 [B]：%s" % str(b.get("display_name", ""))
	btn_b.focus_mode = Control.FOCUS_NONE
	btn_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _compare_pick_b:
		_style_btn(btn_b, Color(0.14, 0.28, 0.40), Color(0.20, 0.36, 0.50), Color(0.44, 0.80, 0.98), Color(0.88, 0.98, 1.0))
	else:
		_style_btn(btn_b, Color(0.14, 0.17, 0.22), Color(0.20, 0.25, 0.32), Color(0.36, 0.42, 0.50))
	btn_b.pressed.connect(_on_pick_slot.bind(true))
	bar.add_child(btn_b)

	# Visual header cards
	var headers := HBoxContainer.new()
	headers.add_theme_constant_override("separation", 10)
	_detail_box.add_child(headers)
	for pair: Array in [[a, "[A]", Color(0.95, 0.78, 0.38)], [b, "[B]", Color(0.44, 0.80, 0.98)]]:
		var e: Dictionary = pair[0] as Dictionary
		var tag: String = str(pair[1])
		var col: Color = pair[2] as Color
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_box(Color(0.11, 0.135, 0.17), col.darkened(0.2), 8, 1, 10, 8))
		headers.add_child(card)
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 10)
		card.add_child(r)
		r.add_child(_make_thumb(e, Vector2(96, 62), 13))
		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(vb)
		var tl := Label.new()
		tl.text = "%s %s" % [tag, str(e.get("display_name", ""))]
		tl.add_theme_font_size_override("font_size", 16)
		tl.add_theme_color_override("font_color", col.lightened(0.2))
		vb.add_child(tl)
		var sl := Label.new()
		var fm: Dictionary = FACTION_META.get(str(e.get("faction", "blue")), FACTION_META["blue"]) as Dictionary
		sl.text = "%s · $%d" % [str(fm["zh" if _zh else "en"]), _entry_price(e)]
		sl.add_theme_font_size_override("font_size", 13)
		sl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.92))
		vb.add_child(sl)

	# Numeric comparison table
	var cmp_col := _card_box("核心参数对比" if _zh else "Core Stat Comparison", Color(0.96, 0.84, 0.48))
	var rows: Array[Array] = [
		["整合包实装价" if _skirmish_price else "原版底层基价", float(_entry_price(a)), float(_entry_price(b)), "", true],
		["生命值 (HP)", float(a.get("hp", 0.0)), float(b.get("hp", 0.0)), " HP", false],
		["正面跳弹率", float(a.get("ricochet", 0.0)) * 100.0, float(b.get("ricochet", 0.0)) * 100.0, "%", false],
		["前进极速", float(a.get("fwd_speed", 0.0)), float(b.get("fwd_speed", 0.0)), " m/s", false],
		["倒车极速", float(a.get("rev_speed", 0.0)), float(b.get("rev_speed", 0.0)), " m/s", false],
		["最大射程", float(a.get("max_range", 0.0)), float(b.get("max_range", 0.0)), " m", false],
		["舱内载员", float(a.get("seats_inside", 0)), float(b.get("seats_inside", 0)), " 人", false],
		["主动防御 (APS)", float(a.get("aps_charges", 0)), float(b.get("aps_charges", 0)), " 次", false],
	]
	for r: Array in rows:
		var lbl: String = str(r[0])
		var va: float = float(r[1])
		var vb: float = float(r[2])
		var unit: String = str(r[3])
		var lower_better: bool = bool(r[4])
		var better_a: bool = (va < vb) if lower_better else (va > vb)
		var better_b: bool = (vb < va) if lower_better else (vb > va)
		var ca: Color = Color(0.52, 0.92, 0.64) if better_a else (Color(0.92, 0.56, 0.54) if better_b else Color(0.86, 0.90, 0.94))
		var cb: Color = Color(0.52, 0.92, 0.64) if better_b else (Color(0.92, 0.56, 0.54) if better_a else Color(0.86, 0.90, 0.94))

		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		cmp_col.add_child(h)

		var la := Label.new()
		la.text = CodexData._fmt_num(va) + unit
		la.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		la.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		la.add_theme_color_override("font_color", ca)
		h.add_child(la)

		var mid := Label.new()
		mid.text = lbl
		mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mid.custom_minimum_size.x = 150
		mid.add_theme_color_override("font_color", Color(0.66, 0.72, 0.80))
		h.add_child(mid)

		var lb := Label.new()
		lb.text = CodexData._fmt_num(vb) + unit
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.add_theme_color_override("font_color", cb)
		h.add_child(lb)

	# Side-by-side weapons & specials
	var wep_row := HBoxContainer.new()
	wep_row.add_theme_constant_override("separation", 10)
	_detail_box.add_child(wep_row)
	for pair: Array in [[a, "[A] 武器与特性", Color(0.95, 0.78, 0.38)], [b, "[B] 武器与特性", Color(0.44, 0.80, 0.98)]]:
		var e: Dictionary = pair[0] as Dictionary
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel", _make_box(Color(0.11, 0.132, 0.162), Color(0.22, 0.27, 0.34), 8, 1, 10, 8))
		wep_row.add_child(p)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 5)
		p.add_child(col)
		var h := Label.new()
		h.text = str(pair[1])
		h.add_theme_font_size_override("font_size", 14)
		h.add_theme_color_override("font_color", pair[2] as Color)
		col.add_child(h)
		col.add_child(HSeparator.new())
		var ws: Variant = e.get("weapons", [])
		if ws is Array:
			for w_var: Variant in (ws as Array):
				if w_var is Dictionary:
					var wd: Dictionary = w_var as Dictionary
					var wl := Label.new()
					wl.text = "• %s（%s）— %s" % [str(wd.get("name", "")), str(wd.get("range", "")), str(wd.get("rate", ""))]
					wl.add_theme_font_size_override("font_size", 12)
					wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					col.add_child(wl)
		var sps: Variant = e.get("specials", [])
		if sps is Array and not (sps as Array).is_empty():
			col.add_child(HSeparator.new())
			for sp: Variant in (sps as Array):
				var sl := Label.new()
				sl.text = "★ " + str(sp)
				sl.add_theme_font_size_override("font_size", 12)
				sl.add_theme_color_override("font_color", Color(0.96, 0.84, 0.54))
				sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				col.add_child(sl)
