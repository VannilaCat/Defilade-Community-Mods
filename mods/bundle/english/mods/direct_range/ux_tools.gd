extends CanvasLayer
## 游戏内快捷键总览表（F1 / 顶部按钮）与无边框全屏模式（Alt+F11 / 设置按钮）

const CFG_PATH := "user://defilade_window_mode.cfg"

var _theme: Theme
var _hide_help := false
var _hide_trainer := false
var _top_btn: Button
var _backdrop: ColorRect
var _modal: CenterContainer
var _borderless_btn: Button
var _borderless := false
var _saved_mode := DisplayServer.WINDOW_MODE_FULLSCREEN
var _saved_borderless := false
var _keeper_t := 0.0
var _toast: Label
var _toast_t := 0.0


func _ready() -> void:
	layer = 122
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_load_window_cfg()
	get_tree().node_added.connect(_watch_options)
	_attach_menu_settings.call_deferred()
	if _borderless:
		call_deferred(&"_apply_borderless", true, false)
	print("[UI Tools] Loaded: press F1 for all hotkeys, Alt+F11 for Borderless Fullscreen.")


func _make_box(bg: Color, border: Color, radius: int = 6, bw: int = 1, ph: int = 10, pv: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = ph
	sb.content_margin_right = ph
	sb.content_margin_top = pv
	sb.content_margin_bottom = pv
	return sb


func _build_ui() -> void:
	_theme = Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Segoe UI", "SimHei", "Noto Sans CJK SC"])
	_theme.default_font = font
	_theme.default_font_size = 14

	# 顶部常驻小按钮（位于修改器按钮右侧，不遮挡计分板与小地图）
	_top_btn = Button.new()
	_top_btn.theme = _theme
	_top_btn.text = "Hotkeys (F1)"
	_top_btn.tooltip_text = "View all game & modpack hotkeys and toggle Borderless Fullscreen (F1 / Alt+F11)"
	_top_btn.focus_mode = Control.FOCUS_NONE
	_top_btn.add_theme_font_size_override("font_size", 13)
	var btn_n := _make_box(Color(0.09, 0.11, 0.14, 0.82), Color(0.42, 0.62, 0.84, 0.85), 6, 1, 10, 4)
	var btn_h := _make_box(Color(0.15, 0.20, 0.27, 0.95), Color(0.62, 0.82, 1.0, 1.0), 6, 1, 10, 4)
	_top_btn.add_theme_stylebox_override("normal", btn_n)
	_top_btn.add_theme_stylebox_override("hover", btn_h)
	_top_btn.add_theme_stylebox_override("pressed", btn_h)
	_top_btn.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0))
	_top_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_top_btn.anchor_left = 0.28
	_top_btn.anchor_right = 0.28
	_top_btn.anchor_top = 0.0
	_top_btn.anchor_bottom = 0.0
	_top_btn.offset_left = -110.0
	_top_btn.offset_top = 10.0
	_top_btn.offset_right = -8.0
	_top_btn.offset_bottom = 38.0
	_top_btn.pressed.connect(_toggle_modal)
	add_child(_top_btn)

	_toast = Label.new()
	_toast.theme = _theme
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_font_size_override("font_size", 16)
	_toast.add_theme_color_override("font_color", Color(0.76, 0.94, 1.0))
	_toast.add_theme_constant_override("outline_size", 5)
	_toast.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.07))
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_top = 54.0
	_toast.hide()
	add_child(_toast)

	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.02, 0.03, 0.05, 0.65)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.hide()
	add_child(_backdrop)

	_modal = CenterContainer.new()
	_modal.theme = _theme
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.hide()
	add_child(_modal)

	var frame := PanelContainer.new()
	var frame_sb := _make_box(Color(0.08, 0.095, 0.12, 0.97), Color(0.76, 0.63, 0.35, 0.92), 10, 2, 18, 14)
	frame_sb.shadow_size = 20
	frame_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	frame.add_theme_stylebox_override("panel", frame_sb)
	_modal.add_child(frame)

	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(760, 500)
	root.add_theme_constant_override("separation", 10)
	frame.add_child(root)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	root.add_child(header)
	var title := Label.new()
	title.text = "In-Game Hotkeys & Display Settings"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.96, 0.86, 0.56))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	_borderless_btn = Button.new()
	_borderless_btn.focus_mode = Control.FOCUS_NONE
	_borderless_btn.add_theme_stylebox_override("normal", _make_box(Color(0.14, 0.24, 0.20), Color(0.36, 0.72, 0.56), 6, 1, 12, 6))
	_borderless_btn.add_theme_stylebox_override("hover", _make_box(Color(0.19, 0.33, 0.27), Color(0.52, 0.92, 0.72), 6, 1, 12, 6))
	_borderless_btn.add_theme_color_override("font_color", Color(0.88, 1.0, 0.93))
	_borderless_btn.pressed.connect(func(): _toggle_borderless(true))
	header.add_child(_borderless_btn)

	var close_btn := Button.new()
	close_btn.text = "Close (F1 / Esc)"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_stylebox_override("normal", _make_box(Color(0.24, 0.14, 0.14), Color(0.62, 0.32, 0.32), 6, 1, 12, 6))
	close_btn.add_theme_stylebox_override("hover", _make_box(Color(0.35, 0.19, 0.19), Color(0.84, 0.44, 0.44), 6, 1, 12, 6))
	close_btn.add_theme_color_override("font_color", Color(1.0, 0.90, 0.90))
	close_btn.pressed.connect(_close_modal)
	header.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)

	_add_section(grid, "Mod Pack Core Hotkeys", [
		["F1", "Toggle this hotkeys overview & borderless settings panel"],
		["F8 / Ctrl+M", "Toggle Solo Trainer (or click top Trainer button)"],
		["F10 / Ctrl+L", "Toggle LAN Lobby in main menu (or click LAN Lobby button)"],
		["F9", "Toggle China Armor 3D Preview Gallery"],
		["Alt + F11", "Toggle Borderless Fullscreen vs standard window/fullscreen"],
		["Battlefield Sandbox", "Accessible from both Main Menu and Skirmish Map Picker"],
	])

	_add_section(grid, "Combat & Vehicle Enhancements", [
		["RMB Enemy", "Reliable right-click attack (prevents accidental move orders)"],
		["RMB Transport / Heli", "Reliable boarding (auto-packs ATGM/mortar weapon teams)"],
		["Alt + RMB Vehicle", "Send engineers to repair vehicle/heli or replace driver"],
		["R → LMB / F7", "Reverse to cursor / retrace route"],
		["Go codes A/B/C", "Arm a letter, queue orders, press to disarm, then press to execute. Clear its queue in the code menu."],
		["Artillery → Smoke Barrage", "Fire 3-puff tactical smoke barrage from howitzer/Grad (Esc cancel)"],
		["Base Clearance Ring", "Shows no-build clearance ring around bases/FOBs while building"],
	])

	_add_section(grid, "Camera & Viewport", [
		["W/A/S/D or Arrows", "Pan battlefield camera"],
		["Mouse Wheel", "Zoom camera in / out"],
		["MMB Drag / Q / E", "Rotate battlefield camera"],
		["Space", "Tactical pause / resume in singleplayer"],
		["Tab", "Toggle building floor cutaway view"],
		["Esc", "Cancel current order/build mode or open pause menu"],
	])

	_add_section(grid, "Selection & Unit Orders", [
		["LMB / Box Drag", "Select single or multiple friendly units"],
		["Shift + LMB", "Add / remove units from current selection"],
		["Ctrl + 1 ~ 9", "Assign selection to control group 1–9"],
		["1–9 (Double-tap Focus)", "Select control group; double-tap to focus camera"],
		["Shift + RMB", "Queue movement waypoints"],
		["B / X / U", "Build mode / Stop action / Unload carried infantry"],
	])

	_refresh_borderless_label()


func _add_section(parent: Control, heading: String, rows: Array) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_box(Color(0.11, 0.13, 0.165, 0.94), Color(0.24, 0.30, 0.38, 0.85), 8, 1, 12, 10))
	parent.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	card.add_child(col)
	var h := Label.new()
	h.text = heading
	h.add_theme_font_size_override("font_size", 15)
	h.add_theme_color_override("font_color", Color(0.88, 0.76, 0.44))
	col.add_child(h)
	var sep := HSeparator.new()
	col.add_child(sep)
	for pair in rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		col.add_child(line)
		var badge := PanelContainer.new()
		badge.add_theme_stylebox_override("panel", _make_box(Color(0.16, 0.20, 0.26), Color(0.45, 0.52, 0.62), 4, 1, 7, 2))
		badge.custom_minimum_size.x = 136
		var kl := Label.new()
		kl.text = str(pair[0])
		kl.add_theme_font_size_override("font_size", 12)
		kl.add_theme_color_override("font_color", Color(0.98, 0.90, 0.64))
		kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.add_child(kl)
		line.add_child(badge)
		var desc := Label.new()
		desc.text = str(pair[1])
		desc.add_theme_font_size_override("font_size", 12)
		desc.add_theme_color_override("font_color", Color(0.88, 0.91, 0.95))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(desc)


func _toggle_modal() -> void:
	var show_it := not _modal.visible
	_modal.visible = show_it
	_backdrop.visible = show_it
	if show_it:
		_refresh_borderless_label()


func _close_modal() -> void:
	_modal.hide()
	_backdrop.hide()


func _show_toast(msg: String) -> void:
	if not is_instance_valid(_toast):
		return
	_toast.text = msg
	_toast.show()
	_toast_t = 2.6


func _load_window_cfg() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CFG_PATH) == OK:
		_borderless = bool(cfg.get_value("window", "borderless", false))
		_hide_help = bool(cfg.get_value("interface", "hide_help_button", false))
		_hide_trainer = bool(cfg.get_value("interface", "hide_trainer_button", false))
	_apply_button_visibility()
	_refresh_borderless_label()


func _save_window_cfg() -> void:
	var cfg := ConfigFile.new()
	cfg.load(CFG_PATH)
	cfg.set_value("interface", "hide_help_button", _hide_help)
	cfg.set_value("interface", "hide_trainer_button", _hide_trainer)
	cfg.set_value("window", "borderless", _borderless)
	cfg.save(CFG_PATH)


func _refresh_borderless_label() -> void:
	if is_instance_valid(_borderless_btn):
		_borderless_btn.text = "Borderless Fullscreen: ON (Alt+F11)" if _borderless else "Borderless Fullscreen: OFF (Alt+F11)"


func _toggle_borderless(notify: bool) -> void:
	_apply_borderless(not _borderless, notify)
	_save_window_cfg()


func _apply_borderless(enable: bool, notify: bool) -> void:
	if DisplayServer.get_name() == "headless":
		_borderless = enable
		_refresh_borderless_label()
		return
	var win_id := DisplayServer.MAIN_WINDOW_ID
	if enable:
		if not _borderless:
			_saved_mode = DisplayServer.window_get_mode(win_id)
			_saved_borderless = DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, win_id)
		_borderless = true
		_suppress_window_keeper(true)
		var screen := DisplayServer.window_get_current_screen(win_id)
		var s_pos := DisplayServer.screen_get_position(screen)
		var s_size := DisplayServer.screen_get_size(screen)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED, win_id)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true, win_id)
		DisplayServer.window_set_position(s_pos, win_id)
		DisplayServer.window_set_size(s_size, win_id)
		if notify:
			_show_toast("Switched to Borderless Fullscreen (Alt+F11 to revert)")
	else:
		_borderless = false
		_suppress_window_keeper(false)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, _saved_borderless, win_id)
		if _saved_mode == DisplayServer.WINDOW_MODE_FULLSCREEN or _saved_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN, win_id)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED, win_id)
			var screen := DisplayServer.window_get_current_screen(win_id)
			var u := DisplayServer.screen_get_usable_rect(screen)
			var sz := Vector2i(int(u.size.x * 0.85), int(u.size.y * 0.85))
			DisplayServer.window_set_size(sz, win_id)
			DisplayServer.window_set_position(u.position + (u.size - sz) / 2, win_id)
		if notify:
			_show_toast("Restored standard window / fullscreen mode")
	_refresh_borderless_label()


func _suppress_window_keeper(hold: bool) -> void:
	for child in get_tree().root.get_children():
		var scr := child.get_script() as Script
		if scr != null and scr.resource_path.ends_with("window_keeper.gd"):
			if hold:
				child.set("wanted", false)
				child.set("gave_up", true)
			else:
				child.set("gave_up", false)


func _process(delta: float) -> void:
	var show_help := not _hide_help and not bool(Engine.get_meta("community_sandbox_toolbar", false))
	if _top_btn.visible != show_help:
		_top_btn.visible = show_help
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0 and is_instance_valid(_toast):
			_toast.hide()
	if _borderless:
		_keeper_t += delta
		if _keeper_t >= 1.5:
			_keeper_t = 0.0
			_suppress_window_keeper(true)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var ke := event as InputEventKey
	if ke.keycode == KEY_F1:
		_toggle_modal()
		get_viewport().set_input_as_handled()
	elif ke.keycode == KEY_ESCAPE and _modal.visible:
		_close_modal()
		get_viewport().set_input_as_handled()
	elif ke.alt_pressed and ke.keycode == KEY_F11:
		_toggle_borderless(true)
		get_viewport().set_input_as_handled()

func _watch_options(node: Node) -> void:
	if node is CanvasLayer and node.has_method("_open_options"):
		_add_settings.call_deferred(node)

func _attach_menu_settings() -> void:
	var game := get_tree().current_scene
	if game != null and "tester_menu" in game:
		_add_settings(game.get("tester_menu"))

func _add_settings(menu: Node) -> void:
	if not is_instance_valid(menu) or not menu.has_method("_open_options"):
		return
	var anchor := menu.get("_bubbles_btn") as Control
	if not is_instance_valid(anchor) or anchor.get_parent().has_node("CommunityHideHelp"):
		return
	var column := anchor.get_parent()
	for trainer: bool in [false, true]:
		var check := CheckBox.new()
		check.name = "CommunityHideTrainer" if trainer else "CommunityHideHelp"
		check.text = "Hide trainer button (F8)" if trainer else "Hide shortcuts button (F1)"
		check.button_pressed = _hide_trainer if trainer else _hide_help
		menu.call("_join", column, check)
		check.toggled.connect(_set_shortcut_hidden.bind(trainer))

func _set_shortcut_hidden(hidden: bool, trainer: bool) -> void:
	if trainer:
		_hide_trainer = hidden
	else:
		_hide_help = hidden
	_apply_button_visibility()
	_save_window_cfg()

func _apply_button_visibility() -> void:
	_top_btn.visible = not _hide_help and not bool(Engine.get_meta("community_sandbox_toolbar", false))
	Engine.set_meta("community_hide_trainer_button", _hide_trainer)
