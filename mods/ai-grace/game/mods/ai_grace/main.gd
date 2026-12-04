extends Node
## Defilade mod「备战时间」：AI 保护期与对局设置
## 作者：香草的萌物主  https://space.bilibili.com/184383277
## 由 avrt.dll 从 游戏目录/mods/ai_grace/main.gd 加载（autoload）。设置保存在同目录的 mod.cfg。
## 只在单人遭遇战（RTS，非教程）里生效。全部在运行时调整，不修改游戏文件，游戏小更新后一般无需改动。
##
## · 保护期：开局后指定时间内暂停 AI 指挥官（不出兵、不进攻、不扩张），到时自动恢复。
## · 票数：征服模式下玩家和 AI 的起始胜利点分别可设（最多 1000）。
## · AI 补给倍率：每车补给按百分比给 AI（10%～400%），0 = 用游戏菜单里的设置。
## · AI 进攻兵力倍率：AI 攒够多少兵才发起一波进攻（游戏原值 × 倍率）。
## · 反攻奖励：保护期结束时一次性给 AI 的补给点数和人力。

const VERSION := "1.2"
const SECTION := "mod"
const HOTKEY := KEY_F8

# 名称, 默认值, 最小, 最大, 步长, 说明
const FIELDS := [
	["grace_minutes", 5.0, 0.0, 30.0, 0.5, "AI 保护期（分钟）", "开局后这段时间内 AI 不出兵、不进攻。0 = 关闭"],
	["player_tickets", 350, 0, 1000, 10, "玩家起始票数", "征服模式。0 = 不修改（用游戏菜单的设置）"],
	["ai_tickets", 350, 0, 1000, 10, "AI 起始票数", "征服模式。0 = 不修改（用游戏菜单的设置）"],
	["ai_supply_pct", 0, 0, 400, 10, "AI 补给倍率（%）", "AI 每车补给的百分比，10～400。0 = 用游戏菜单的设置"],
	["ai_wave_scale", 1.0, 0.5, 4.0, 0.1, "AI 每波进攻兵力倍率", "AI 攒够「原值 × 倍率」的兵力才发起一波进攻。越大每波越大、间隔越长"],
	["bonus_supply", 0, 0, 5000, 100, "反攻奖励：补给", "保护期结束时一次性给 AI 的补给点数"],
	["bonus_men", 0, 0, 100, 5, "反攻奖励：人力", "保护期结束时一次性给 AI 的人力（不超过人力上限）"],
	["player_start_supply", 0, 0, 99999, 100, "玩家开局补给", "开局时玩家的补给点数。0 = 不修改（游戏默认 840）"],
	["player_add_supply", 1000, 100, 99999, 100, "一键加补给数量", "点「给玩家加补给」按钮时每次加多少"],
]
const FLAGS := [
	["hold_tickets", true, "保护期内双方票数不减少", "避免玩家趁 AI 不动时占旗扣掉 AI 的票"],
	["show_countdown", true, "屏幕上显示保护期倒计时", ""],
]

var conf := {}
var _cfg_path := ""

# 本局状态
var _game_id := 0
var _cmd_id := 0
var _cq_id := 0
var _tickets_done := false
var _supply_done := false
var _grace_over := false
var _held := false
var _own_clock := 0.0
var _wave_orig := {}   # personality 实例 id -> 原始 wave_men
var _squad_goal := {}  # AI 小队实例 id -> 保护期前的目标（结束后还给它）
var _squad_t := 0.0

var _rts_mode := 4
var _net_script: Script
var _ai_supply_script: Script
var _menu_supply_pct := -1

# 界面
var _layer: CanvasLayer
var _count: Label
var _toast: Label
var _toast_t := 0.0
var _panel: PanelContainer
var _inputs := {}
var _theme: Theme


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cfg_path = (get_script() as Script).resource_path.get_base_dir().path_join("mod.cfg")
	_load_conf()
	var mc = load("res://scripts/core/match_config.gd")
	if mc is Script:
		var modes = (mc as Script).get_script_constant_map().get("Mode", {})
		if modes is Dictionary and modes.has("RTS"):
			_rts_mode = int(modes["RTS"])
	_net_script = load("res://scripts/core/net.gd") as Script
	_ai_supply_script = load("res://scripts/logistics/ai_supply.gd") as Script
	_build_ui()
	_apply_supply_pct()
	print("[备战时间] v%s 已加载：保护期 %.1f 分钟，票数 玩家 %d / AI %d，按 F8 打开设置" % [
		VERSION, float(conf.grace_minutes), int(conf.player_tickets), int(conf.ai_tickets)])
	_show_toast("备战时间 mod 已加载（免费分享）· 按 F8 打开设置", 8.0)


# ------------------------------------------------------------------ 设置
func _load_conf() -> void:
	for f in FIELDS:
		conf[f[0]] = f[1]
	for f in FLAGS:
		conf[f[0]] = f[1]
	var c := ConfigFile.new()
	if c.load(_cfg_path) != OK:
		return
	for f in FIELDS:
		var v = c.get_value(SECTION, f[0], f[1])
		conf[f[0]] = clampf(float(v), float(f[2]), float(f[3])) if f[1] is float \
			else clampi(int(v), int(f[2]), int(f[3]))
	for f in FLAGS:
		conf[f[0]] = bool(c.get_value(SECTION, f[0], f[1]))


func _save_conf() -> void:
	var c := ConfigFile.new()
	c.load(_cfg_path)  # 保留 enabled 等其他键
	c.set_value(SECTION, "enabled", true)
	for f in FIELDS:
		c.set_value(SECTION, f[0], conf[f[0]])
	for f in FLAGS:
		c.set_value(SECTION, f[0], conf[f[0]])
	var err := c.save(_cfg_path)
	_show_toast("设置已保存" if err == OK else "保存失败（错误 %d）" % err, 3.0)


func _apply_supply_pct() -> void:
	if _ai_supply_script == null:
		return
	var pct := int(conf.ai_supply_pct)
	if pct > 0:
		_ai_supply_script.set("_shell_pct", clampi(pct, 10, 400))
	else:
		_ai_supply_script.set("_shell_pct", -1)


# ------------------------------------------------------------------ 对局
func _physics_process(delta: float) -> void:
	var g := get_tree().current_scene
	if g == null or g.get("supply") == null or g.get("cfg") == null:
		_update_count(-1.0)
		return
	if not _applies(g):
		_update_count(-1.0)
		return
	# F8 仍可用。暂停期间保留当前保护期状态，恢复后再推进对局逻辑。
	if get_tree().paused:
		return
	var cmd = g.get("rts_commander")
	var cq = _conquest(g)
	var cmd_id: int = cmd.get_instance_id() if cmd != null and is_instance_valid(cmd) else 0
	var cq_id: int = cq.get_instance_id() if cq != null else 0
	if g.get_instance_id() != _game_id or cmd_id != _cmd_id or (cq_id != 0 and cq_id != _cq_id):
		_new_match(g, cmd_id, cq_id)
	if bool(g.get("match_over")):
		_release(cmd)
		_update_count(-1.0)
		return

	if cq != null and not _tickets_done:
		_set_tickets(g, cq)
	if not _supply_done:
		_supply_done = true
		_set_player_supply(g)

	var clock := _clock(cq, cmd, delta)
	var grace := float(conf.grace_minutes) * 60.0
	if grace > 0.0 and clock < grace and not _grace_over:
		_hold(cmd)
		_squad_t -= delta
		if _squad_t <= 0.0:
			_squad_t = 1.0
			_hold_squads(g)
		if bool(conf.hold_tickets) and cq != null:
			_keep_tickets(g, cq)
		_update_count(grace - clock)
	else:
		if _held or (not _grace_over and grace > 0.0):
			_release(cmd)
			_release_squads(g)
			_grace_over = true
			_bonus(g)
			_show_toast("保护期结束，AI 开始行动！", 5.0)
			print("[备战时间] 保护期结束（%.0f 秒），AI 恢复行动" % clock)
		_grace_over = true
		_update_count(-1.0)
	_scale_waves(g, cmd)


func _applies(g: Node) -> bool:
	var cfg = g.get("cfg")
	if int(cfg.get("mode")) != _rts_mode or bool(cfg.get("tutorial")) or bool(cfg.get("backdrop")):
		return false
	if _net_script != null:
		var role = _net_script.get("role")
		if role != null and int(role) != 0:
			return false  # 联机对局不改
	return true


func _conquest(g: Node) -> Object:
	var net = g.get("supply")
	if net == null or not is_instance_valid(net):
		return null
	var c = net.get("rts_conquest")
	return c if c != null and is_instance_valid(c) else null


func _new_match(g: Node, cmd_id: int, cq_id: int) -> void:
	var fresh_game := g.get_instance_id() != _game_id or cmd_id != _cmd_id
	_game_id = g.get_instance_id()
	_cmd_id = cmd_id
	_cq_id = cq_id
	_tickets_done = false
	if fresh_game:
		_supply_done = false
		_grace_over = false
		_held = false
		_own_clock = 0.0
		_wave_orig.clear()
		_squad_goal.clear()


func _clock(cq: Object, cmd: Object, delta: float) -> float:
	if cq != null:
		var c = cq.get("_clock")
		if c != null:
			return float(c)
	if cmd != null and not get_tree().paused:
		_own_clock += delta
	return _own_clock


func _is_ai(g: Node, team: int) -> bool:
	return g.has_method(&"human_team") and not bool(g.call(&"human_team", team))


func _want(g: Node, team: int) -> int:
	return int(conf.ai_tickets) if _is_ai(g, team) else int(conf.player_tickets)


func _set_tickets(g: Node, cq: Object) -> void:
	_tickets_done = true
	var t: Array = cq.get("tickets")
	if t == null or t.is_empty():
		return
	var top := 0.0
	var changed := false
	for i in t.size():
		var want := _want(g, i)
		if want > 0:
			t[i] = float(want)
			changed = true
		top = maxf(top, float(t[i]))
	if not changed:
		return
	cq.set("start", top)
	var parts := PackedStringArray()
	for i in t.size():
		parts.append("%s %d" % ["AI" if _is_ai(g, i) else "玩家", int(t[i])])
	print("[备战时间] 起始票数：%s" % "，".join(parts))


func _human_teams(g: Node) -> Array:
	var out := []
	for team in int(g.get("cfg").get("teams")):
		if not _is_ai(g, team):
			out.append(team)
	return out


func _set_player_supply(g: Node) -> void:
	var want := int(conf.player_start_supply)
	var net = g.get("supply")
	if want <= 0 or net == null or not net.has_method(&"balance"):
		return
	for team in _human_teams(g):
		var diff := float(want) - float(net.call(&"balance", team))
		if diff > 0.0:
			net.call(&"credit", team, diff)
		elif diff < 0.0 and net.has_method(&"spend"):
			net.call(&"spend", team, -diff)
	print("[备战时间] 玩家开局补给：%d" % want)


func _on_add_supply() -> void:
	var g := get_tree().current_scene
	if g == null or g.get("supply") == null or g.get("cfg") == null or not _applies(g) or _conquest(g) == null and g.get("rts_commander") == null:
		_show_toast("请在遭遇战对局中使用", 3.0)
		return
	var n := int((_inputs["player_add_supply"] as SpinBox).value)
	for team in _human_teams(g):
		g.get("supply").call(&"credit", team, float(n))
	_show_toast("玩家补给 +%d" % n, 3.0)


func _keep_tickets(g: Node, cq: Object) -> void:
	var t: Array = cq.get("tickets")
	var start := float(cq.get("start"))
	for i in t.size():
		var want := _want(g, i)
		t[i] = float(want) if want > 0 else start


func _hold(cmd: Object) -> void:
	if cmd == null or not is_instance_valid(cmd):
		return
	if not _held:
		print("[备战时间] 保护期开始：AI 暂停 %.1f 分钟" % float(conf.grace_minutes))
	_held = true
	if (cmd as Node).is_physics_processing():
		(cmd as Node).set_physics_process(false)


func _release(cmd: Object) -> void:
	if _held and cmd != null and is_instance_valid(cmd):
		(cmd as Node).set_physics_process(true)
	_held = false


# AI 开局自带的部队不归指挥官管，默认会自己去占旗：保护期内让它们守在自家基地旁
func _hold_squads(g: Node) -> void:
	var squads = g.get("squads")
	if squads == null:
		return
	for sq in squads:
		if sq == null or not is_instance_valid(sq) or not _is_ai(g, int(sq.get("team"))):
			continue
		if not sq.has_method(&"order_move"):
			continue
		var stand := _stand(g, int(sq.get("team")))
		if stand == Vector3.INF:
			continue
		var id: int = sq.get_instance_id()
		if not _squad_goal.has(id):
			_squad_goal[id] = sq.get("objective")
		var goal = sq.get("objective")
		if goal is Vector3 and (goal as Vector3).distance_to(stand) < 6.0:
			continue
		sq.call(&"order_move", stand)


func _stand(g: Node, team: int) -> Vector3:
	if g.has_method(&"_opening_stand"):
		var v = g.call(&"_opening_stand", team, 0)
		if v is Vector3 and v != Vector3.INF:
			return v
	if g.has_method(&"_home"):
		var h = g.call(&"_home", team)
		if h is Vector3:
			return h
	return Vector3.INF


func _release_squads(g: Node) -> void:
	var squads = g.get("squads")
	if squads != null:
		for sq in squads:
			if sq == null or not is_instance_valid(sq):
				continue
			var id: int = sq.get_instance_id()
			if _squad_goal.has(id) and _squad_goal[id] is Vector3 and sq.has_method(&"order_move"):
				sq.call(&"order_move", _squad_goal[id])
	_squad_goal.clear()


func _bonus(g: Node) -> void:
	var net = g.get("supply")
	var cfg = g.get("cfg")
	if net == null:
		return
	for team in int(cfg.get("teams")):
		if not _is_ai(g, team):
			continue
		if int(conf.bonus_supply) > 0 and net.has_method(&"credit"):
			net.call(&"credit", team, float(conf.bonus_supply))
		if int(conf.bonus_men) > 0 and net.has_method(&"credit_men"):
			net.call(&"credit_men", team, float(conf.bonus_men))
		if int(conf.bonus_supply) > 0 or int(conf.bonus_men) > 0:
			print("[备战时间] 反攻奖励：第 %d 方 AI +%d 补给，+%d 人力" % [team, int(conf.bonus_supply), int(conf.bonus_men)])


func _scale_waves(g: Node, cmd: Object) -> void:
	if cmd == null or not is_instance_valid(cmd) or not cmd.has_method(&"general"):
		return
	var k := float(conf.ai_wave_scale)
	for team in int(g.get("cfg").get("teams")):
		if not _is_ai(g, team):
			continue
		# 只改基础人格：AI 实际使用的人格是从它复制出来的，会跟着变
		_scale_one(cmd.call(&"general", team), k)


func _scale_one(p: Object, k: float) -> void:
	if p == null or p.get("wave_men") == null:
		return
	var id := p.get_instance_id()
	if not _wave_orig.has(id):
		_wave_orig[id] = int(p.get("wave_men"))
	var want := maxi(roundi(float(_wave_orig[id]) * k), 1)
	if int(p.get("wave_men")) != want:
		p.set("wave_men", want)


# ------------------------------------------------------------------ 界面
func _build_ui() -> void:
	_theme = Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "Noto Sans CJK SC"])
	_theme.default_font = font
	_theme.default_font_size = 16

	_layer = CanvasLayer.new()
	_layer.layer = 120
	add_child(_layer)

	_count = _make_label(20, Color(1.0, 0.86, 0.45))
	_count.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_count.position.y = 150
	_layer.add_child(_count)

	_toast = _make_label(17, Color(0.85, 1.0, 0.8))
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.position.y = 186
	_layer.add_child(_toast)

	_panel = PanelContainer.new()
	_panel.theme = _theme
	_panel.visible = false
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.11, 0.1, 0.96)
	sb.border_color = Color(0.79, 0.66, 0.36)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18)
	_panel.add_theme_stylebox_override("panel", sb)
	_layer.add_child(_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	var title := Label.new()
	title.text = "备战时间 mod  v%s" % VERSION
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.79, 0.66, 0.36))
	box.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	for f in FIELDS:
		var l := Label.new()
		l.text = f[5]
		l.tooltip_text = f[6]
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_child(l)
		var s := SpinBox.new()
		s.min_value = float(f[2])
		s.max_value = float(f[3])
		s.step = float(f[4])
		s.custom_minimum_size.x = 130
		s.tooltip_text = f[6]
		grid.add_child(s)
		_inputs[f[0]] = s
	for f in FLAGS:
		var cb := CheckBox.new()
		cb.text = f[2]
		cb.tooltip_text = f[3]
		box.add_child(cb)
		_inputs[f[0]] = cb

	var note := Label.new()
	note.text = "票数在下一局开始时生效；其他设置立即生效。\n鼠标停在项目上可看说明。按 F8 关闭。"
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color(0.7, 0.7, 0.66))
	box.add_child(note)

	var add := Button.new()
	add.text = "给玩家加补给（对局中）"
	add.tooltip_text = "立即给玩家加上「一键加补给数量」的补给点数，方便测试"
	add.pressed.connect(_on_add_supply)
	box.add_child(add)

	var free := Label.new()
	free.text = "本 mod 免费分享，禁止倒卖。如果你是付费获得的，请举报卖家。"
	free.add_theme_font_size_override("font_size", 14)
	free.add_theme_color_override("font_color", Color(0.55, 0.9, 0.55))
	box.add_child(free)

	var credit := HBoxContainer.new()
	credit.add_theme_constant_override("separation", 6)
	box.add_child(credit)
	var who := Label.new()
	who.text = "作者：香草的萌物主  欢迎关注"
	who.add_theme_font_size_override("font_size", 14)
	who.add_theme_color_override("font_color", Color(0.85, 0.82, 0.72))
	credit.add_child(who)
	var link := LinkButton.new()
	link.text = "space.bilibili.com/184383277"
	link.tooltip_text = "在浏览器中打开 B 站主页"
	link.add_theme_font_size_override("font_size", 14)
	link.add_theme_color_override("font_color", Color(0.4, 0.75, 1.0))
	link.add_theme_color_override("font_hover_color", Color(0.6, 0.85, 1.0))
	link.pressed.connect(func() -> void: OS.shell_open("https://space.bilibili.com/184383277"))
	credit.add_child(link)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var reset := Button.new()
	reset.text = "恢复默认"
	reset.pressed.connect(_on_reset)
	row.add_child(reset)
	var save := Button.new()
	save.text = "保存"
	save.pressed.connect(_on_save)
	row.add_child(save)
	var close := Button.new()
	close.text = "关闭"
	close.pressed.connect(func() -> void: _panel.visible = false)
	row.add_child(close)
	_fill_inputs()


func _make_label(size: int, col: Color) -> Label:
	var l := Label.new()
	l.theme = _theme
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	return l


func _fill_inputs() -> void:
	for f in FIELDS:
		(_inputs[f[0]] as SpinBox).value = float(conf[f[0]])
	for f in FLAGS:
		(_inputs[f[0]] as CheckBox).button_pressed = bool(conf[f[0]])


func _on_save() -> void:
	for f in FIELDS:
		var v := (_inputs[f[0]] as SpinBox).value
		conf[f[0]] = float(v) if f[1] is float else int(round(v))
	for f in FLAGS:
		conf[f[0]] = (_inputs[f[0]] as CheckBox).button_pressed
	_save_conf()
	_apply_supply_pct()


func _on_reset() -> void:
	for f in FIELDS:
		(_inputs[f[0]] as SpinBox).value = float(f[1])
	for f in FLAGS:
		(_inputs[f[0]] as CheckBox).button_pressed = bool(f[1])


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).keycode == HOTKEY:
		_panel.visible = not _panel.visible
		if _panel.visible:
			_fill_inputs()
			_panel.reset_size()
			_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			_toast.visible = false


func _update_count(left: float) -> void:
	if left < 0.0 or not bool(conf.show_countdown):
		_count.visible = false
		return
	var s := int(ceil(left))
	_count.text = "AI 保护期：还有 %d:%02d" % [s / 60, s % 60]
	_count.visible = true


func _show_toast(text: String, secs: float) -> void:
	if _toast == null:
		return
	_toast.text = text
	_toast.visible = true
	_toast_t = secs
