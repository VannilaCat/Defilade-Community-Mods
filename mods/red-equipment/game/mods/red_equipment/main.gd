extends Node
## Defilade 红方装备 MOD。作者：香草的萌物主（VannilaCat）。

const HOTKEY := KEY_F9
const BUILD := "0.1.212"
const STAMP := "03 Dec 23:57"
const CARDS := [
	["T90", "T90", "T-90 坦克", "FACTORY"],
	["BMP", "BMP", "BMP-3 步兵战车", "FACTORY"],
	["BTR", "BTR", "BTR-80 装甲输送车", "FACTORY"],
	["MTLB", "APC", "MT-LB 多用途装甲车", "FACTORY"],
	["KOZAK", "KOZAK", "Kozak-5 装甲车", "FACTORY"],
	["GRAD", "GRAD", "BM-21 冰雹火箭炮", "FACTORY"],
	["TOS", "TOS", "TOS-1A 重型火箭炮", "FACTORY"],
	["HIND", "HIND", "Mi-24 雌鹿直升机", "HELIPAD"],
]

var _net_script: Script
var _rts := -1
var _blue := -1
var _red := -1
var _cards: Array[Dictionary] = []
var _panel: CenterContainer
var _scroll: ScrollContainer
var _status: Label
var _refresh := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_input(false)
	var stamp := load("res://scripts/core/build_stamp.gd") as Script
	if stamp == null:
		return
	var build := stamp.get_script_constant_map()
	if build.get("VERSION") != BUILD or build.get("STAMP") != STAMP:
		print("[红方装备] 当前游戏构建尚未验证，已停用。")
		return
	var config := _constants("core/match_config", "Mode")
	var factions := _constants("core/faction", "Kind")
	var hulls := _constants("vehicles/vehicle", "Kind")
	var facilities := _constants("logistics/facility", "Kind")
	var tools := _constants("ui/command", "Tool")
	_net_script = load("res://scripts/core/net.gd") as Script
	if _net_script == null or not config.has("RTS") or not factions.has("BLUE") or not factions.has("RED"):
		return
	_rts = int(config["RTS"])
	_blue = int(factions["BLUE"])
	_red = int(factions["RED"])
	for spec: Array in CARDS:
		if hulls.has(spec[0]) and tools.has(spec[1]) and facilities.has(spec[3]):
			_cards.append({"unit": hulls[spec[0]], "tool": tools[spec[1]], "name": spec[2], "kind": facilities[spec[3]], "air": spec[3] == "HELIPAD"})
	if _cards.is_empty():
		return
	_build_panel()
	set_process_input(true)
	print("[红方装备] 已载入 %d 种装备，单人遭遇战按 F9 打开。" % _cards.size())


func _constants(path: String, key: String) -> Dictionary:
	var script := load("res://scripts/" + path + ".gd") as Script
	return {} if script == null else script.get_script_constant_map().get(key, {})


func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 105
	add_child(layer)
	_panel = CenterContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	_panel.add_child(frame)
	var margins := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 16)
	frame.add_child(margins)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	margins.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	var title := Label.new()
	title.text = "红方装备"
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := Button.new()
	close.text = "关闭 (F9)"
	close.pressed.connect(_close)
	header.add_child(close)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(list)
	for card: Dictionary in _cards:
		var button := Button.new()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 36
		button.pressed.connect(_order.bind(card))
		list.add_child(button)
		card["button"] = button
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)
	_panel.hide()


func _context() -> Node:
	var game := get_tree().current_scene
	if game == null or not game.has_method("_on_tester_play") or _net_script.get("role") != 0:
		return null
	var cfg: Object = game.get("cfg")
	if cfg == null or cfg.get("mode") != _rts or cfg.get("tutorial") or cfg.get("backdrop"):
		return null
	if game.get("supply") == null or game.get("rts_commander") == null or game.get("match_over"):
		return null
	var team := int(game.get("player_team"))
	if team < 0 or team > 1 or cfg.call("faction_of", team) != _blue or cfg.call("faction_of", 1 - team) != _red:
		return null
	return game


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.keycode == HOTKEY):
		return
	if _panel.visible:
		_close()
	else:
		var game := _context()
		if game == null or get_tree().paused:
			return
		var area := get_viewport().get_visible_rect().size
		_scroll.custom_minimum_size = Vector2(minf(420.0, area.x - 56.0), minf(320.0, area.y * 0.56))
		_status.text = "地面装备使用工厂，直升机使用直升机坪。"
		_refresh_panel(game)
		_panel.show()
		set_process(true)
	get_viewport().set_input_as_handled()


func _close() -> void:
	_panel.hide()
	set_process(false)


func _process(delta: float) -> void:
	if get_tree().paused:
		_close()
		return
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 0.25
	var game := _context()
	if game == null:
		_close()
		return
	_refresh_panel(game)


func _factory(game: Node, card: Dictionary) -> Node:
	var supply: Node = game.get("supply")
	var team := int(game.get("player_team"))
	var force := int(game.get("player_force"))
	var facility: Node = supply.call("producer", team, card.kind, true, false, force, true)
	if facility != null and card.air and (supply.call("_pad_taken", facility) or facility.call("queued") > 0):
		return null
	return facility


func _refresh_panel(game: Node) -> void:
	var supply: Node = game.get("supply")
	var team := int(game.get("player_team"))
	for card: Dictionary in _cards:
		var price := float(supply.call("unit_price", team, card.tool))
		var facility := _factory(game, card)
		var button: Button = card.button
		button.text = "%s  ·  %d 补给" % [card.name, int(price)]
		button.disabled = facility == null or price <= 0.0
		button.tooltip_text = "加入原版生产队列" if not button.disabled else "需要有空位且可用的" + ("直升机坪" if card.air else "工厂")


func _order(card: Dictionary) -> void:
	var game := _context()
	if game == null or get_tree().paused:
		return
	var supply: Node = game.get("supply")
	var team := int(game.get("player_team"))
	var facility := _factory(game, card)
	var price := float(supply.call("unit_price", team, card.tool))
	if facility == null or price <= 0.0:
		_status.text = "找不到可用的生产设施。"
	elif not _attach_production(facility, supply):
		_status.text = "当前设施的生产接口不兼容。"
	elif supply.call("train_at", team, facility, card.unit, price):
		_status.text = "%s已排队。" % card.name
	else:
		_status.text = "无法排队。请检查补给、人力和设施。"
	_refresh_panel(game)


func _attach_production(facility: Node, supply: Node) -> bool:
	if not facility.has_signal("produced") or not supply.has_method("_on_produced"):
		return false
	var produced := Signal(facility, &"produced")
	var original := Callable(supply, "_on_produced")
	var replacement := _on_produced.bind(original)
	if produced.is_connected(replacement):
		return true
	if not produced.is_connected(original) or produced.connect(replacement) != OK:
		return false
	produced.disconnect(original)
	return true


func _on_produced(facility: Node, kind: int, unit: int, original: Callable) -> void:
	var game := _context()
	if game != null and facility.get("team") == game.get("player_team") and facility.get("net") == original.get_object():
		for card: Dictionary in _cards:
			if card.unit == unit and card.kind == kind:
				# 原版出厂时按阵营替换型号。只在当前订单的同步回调里指定红方目录。
				var factions: Array[int] = [int(game.call("faction_of", 0)), int(game.call("faction_of", 1))]
				var production_factions := factions.duplicate()
				production_factions[int(facility.get("team"))] = _red
				game.call("apply_factions", production_factions)
				original.call(facility, kind, unit)
				game.call("apply_factions", factions)
				return
	original.call(facility, kind, unit)
