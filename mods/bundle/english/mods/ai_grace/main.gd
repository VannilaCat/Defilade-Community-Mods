extends Node
## Defilade 单人遭遇战修改器与 防御准备期
## 作者：香草的萌物主  https://space.bilibili.com/184383277
## 由 avrt.dll 从 游戏目录/mods/ai_grace/main.gd 加载（autoload）。设置保存在同目录的 mod.cfg。
## 用于单人遭遇战和开局只有房主一名真人的 F10 对局。
##
## · 防御准备期：开局后指定时间内暂停 AI 指挥官（不出兵、不进攻、不扩张），到时自动恢复。
## · 票数：征服模式下玩家和 AI 的起始胜利点分别可设（最多 1000）。
## · AI 补给倍率：每车补给按百分比给 AI（10%～400%），0 = 用游戏菜单里的设置。
## · AI 进攻兵力倍率：AI 攒够多少兵才发起一波进攻（游戏原值 × 倍率）。
## · 反攻奖励：防御准备期结束时一次性给 AI 的补给点数和人力。

const VERSION := "2.8"
const SOLO_BATTLE := &"vannilacat_solo_skirmish"
const SECTION := "mod"
const HOTKEY := KEY_F8
const SkirmishTools := preload("skirmish_tools.gd")
const UnitProtection := preload("unit_protection.gd")
const Reinforcements := preload("reinforcements.gd")
const SPEEDS := [0.5, 1.0, 1.5, 2.0]
const COUNTRIES := ["ukraine", "russia", "china"]
const EXTRA_LARGE_NAME := "Extra Large"

# 名称, 默认值, 最小, 最大, 步长, 说明
const PREPARATION_FIELDS := [
	["grace_minutes", 5.0, 0.0, 30.0, 0.5, "Defense Prep (min)", "During preparation, AI does not train units or attack. 0 disables this setting."],
	["player_tickets", 200, 0, 3000, 10, "Player Starting Tickets", "Conquest. 0 uses the game menu's setting."],
	["ai_tickets", 200, 0, 3000, 10, "AI Starting Tickets", "Conquest. 0 uses the game menu's setting."],
	["ai_supply_pct", 0, 0, 400, 10, "AI Supply Multiplier (%)", "Supply per AI truck delivery, 10–400%. 0 uses the game menu's setting."],
	["ai_wave_scale", 1.0, 0.5, 4.0, 0.1, "AI Attack Wave Size", "Higher multipliers make the AI wait for more troops before launching each attack."],
	["bonus_supply", 0, 0, 5000, 100, "Counterattack Bonus Supply", "One-time supply bonus for the AI when preparation ends."],
	["bonus_men", 0, 0, 100, 5, "Counterattack Bonus Manpower", "One-time AI manpower bonus when preparation ends, up to the manpower cap."],
]
const RESOURCE_FIELDS := [
	["player_start_supply", 0, 0, 99999, 100, "Player Starting Supply", "Player supply at the start. 0 uses the stock value of 840."],
	["player_add_supply", 1000, 100, 99999, 100, "Supply per Button Press", "Supply awarded each time you click Add Player Supply."],
	["player_start_men", 0, 0, 1000, 1, "Player Starting Manpower", "Applies next match, up to the manpower cap. 0 uses the stock value."],
	["player_add_men", 10, 1, 1000, 1, "Manpower per Button Press", "Manpower awarded per click, up to the cap."],
	["unit_cap", 0, 0, 999, 1, "Unit Cap per Team", "Counts deployed and queued soldiers. Applies on save. 0 keeps the stock cap."],
	["supply_floor", 0, 0, 99999, 100, "Minimum Player Supply", "Refill supply to this amount after spending. 0 disables it. Applies on save."],
]
const BATTLE_FIELDS := [
	["infantry_mag_floor", 0, 0, 30, 1, "Minimum Spare Infantry Magazines", "Automatically replenishes friendly infantry magazines. 0 disables it. Applies on save."],
]
const PREPARATION_FLAGS := [
	["rtt_fog", false, "Dynamic RTT fog", "Applies to next skirmish"],
	["hold_tickets", true, "Freeze Tickets During Preparation", "Prevents ticket bleed while the AI is held."],
	["show_countdown", true, "Show Preparation Countdown", ""],
]
const RESOURCE_FLAGS := [
	["refill_manpower", false, "Auto-refill Player Manpower", "Refills manpower to the stock cap. Applies on save."],
]
const FIELDS := PREPARATION_FIELDS + RESOURCE_FIELDS + BATTLE_FIELDS
const FLAGS := PREPARATION_FLAGS + RESOURCE_FLAGS

var conf := {}
var _cfg_path := ""

# 本局状态
var _game_id := 0
var _ammo_timer := 0.0
var _cmd_id := 0
var _cq_id := 0
var _tickets_done := false
var _supply_done := false
var _men_done := false
var _grace_over := false
var _held := false
var _own_clock := 0.0
var _wave_orig := {}   # personality 实例 id -> 原始 wave_men
var _squad_goal := {}  # AI 小队实例 id -> 防御准备期前的目标（结束后还给它）
var _squad_t := 0.0
var _resource_t := 0.0
var _roster_t := 0.0
var _protected_tickets: Array = []

var _rts_mode := 4
var _net_script: Script
var _ai_supply_script: Script
var _men_cap_script: Script
var _original_unit_cap := -1
var _applied_unit_cap := 0
var _applied_supply_pct := -1
var _army_codes: Array[int] = []
var _skirmish_menu_id := 0
var _conquest_rule := -1
var _east_towns: Script
var _map_menu_style: Script
var _village_map := -1
var _generator_map := -1
var _extra_large_step := -1
var _extra_large_selected := false
var _east_overlay := ""

# 界面
var _layer: CanvasLayer
var _room_panel := PanelContainer.new()
var _count: Label
var _toast: Label
var _toast_t := 0.0
var _panel: PanelContainer
var _toggle_btn: Button
var _inputs := {}
var _theme: Theme
var _tools := SkirmishTools.new()
var _protection := UnitProtection.new()
var _lock_health: CheckButton
var _infinite_ammo: CheckButton
var _speed: OptionButton
var _country_pick: OptionButton
var _china_armor: Node
var _china_armor_team := -1
var _reinforcements := Reinforcements.new()
var _instant_production: CheckButton
var _summon_infantry: OptionButton
var _summon_vehicle: OptionButton
var _summon_side: OptionButton
var _summon_at_cursor: CheckBox
var _summon_pick := {}


func _init() -> void:
	var folder := (get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("defilade_lan")
	var patch := folder.path_join("native_overlay.gd")
	if FileAccess.file_exists(patch):
		var overlay := load(patch) as Script
		if overlay != null:
			_east_overlay = String(overlay.call(&"mount", folder, true))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cfg_path = (get_script() as Script).resource_path.get_base_dir().path_join("mod.cfg")
	_load_conf()
	var match_config := load("res://scripts/core/match_config.gd") as Script
	if match_config != null:
		var constants := match_config.get_script_constant_map()
		var modes: Dictionary = constants.get("Mode", {})
		if modes is Dictionary and modes.has("RTS"):
			_rts_mode = int(modes["RTS"])
		_conquest_rule = int(constants.get("RtsRules", {}).get("CONQUEST", -1))
	_net_script = load("res://scripts/core/net.gd") as Script
	_ai_supply_script = load("res://scripts/logistics/ai_supply.gd") as Script
	_men_cap_script = load("res://scripts/logistics/men_cap.gd") as Script
	if _men_cap_script != null and (not _men_cap_script.has_method(&"limit") or not _men_cap_script.has_method(&"set_limit")):
		_men_cap_script = null
	_load_skirmish_factions()
	var reinforcement_ready := not _army_codes.is_empty() and _reinforcements.load_for_build()
	_build_ui(reinforcement_ready)
	print("[Solo Trainer] v%s loaded: %.1f min preparation, %d player / %d AI tickets. Press F8 for settings." % [
		VERSION, float(conf.grace_minutes), int(conf.player_tickets), int(conf.ai_tickets)])
	_show_toast("F8 opens the Solo Trainer", 5.0)


func _load_skirmish_factions() -> void:
	var stamp := load("res://scripts/core/build_stamp.gd") as Script
	if stamp == null:
		return
	var build := stamp.get_script_constant_map()
	if build.get("VERSION") != "0.1.212" or build.get("STAMP") != "04 Dec 06:23":
		return
	var factions := load("res://scripts/core/faction.gd") as Script
	if factions == null:
		return
	var kinds: Dictionary = factions.get_script_constant_map().get("Kind", {})
	if not kinds.has("BLUE") or not kinds.has("RED"):
		return
	_army_codes = [int(kinds["BLUE"]), int(kinds["RED"])]


func _bind_skirmish_menu(game: Node) -> void:
	if _army_codes.size() != 2 or game == null or not game.has_method(&"_on_tester_play"):
		return
	var menu := game.get("tester_menu") as CanvasLayer
	if not is_instance_valid(menu) or menu.get_instance_id() == _skirmish_menu_id or not menu.has_signal(&"play_pressed"):
		return
	var stock := Callable(game, &"_on_tester_play")
	if not menu.is_connected(&"play_pressed", stock):
		return
	if menu.connect(&"play_pressed", _on_skirmish_play.bind(game, menu)) == OK:
		_skirmish_menu_id = menu.get_instance_id()
		_bind_extra_large_size(menu)


func _bind_extra_large_size(menu: CanvasLayer) -> void:
	var size := menu.get("_size_btn") as Button
	var stock := Callable(menu, &"_cycle_size")
	if not is_instance_valid(size) or not size.pressed.is_connected(stock):
		return
	var maps: Dictionary = (menu.get_script() as Script).get_script_constant_map().get("Map", {})
	_village_map = int(maps.get("REALEAST", -1))
	_generator_map = int(maps.get("NEWMAP", -1))
	_east_towns = load("res://scripts/world/east_towns.gd") as Script
	_map_menu_style = load("res://scripts/ui/menu_style.gd") as Script
	if _village_map < 0 or _generator_map < 0 or _east_towns == null or _map_menu_style == null:
		return
	_extra_large_step = int(_east_towns.get_script_constant_map().get("STEP_XL", -1))
	if _extra_large_step < 0 or not _east_towns.has_method(&"code_for") or not _map_menu_style.has_method(&"set_value"):
		return
	if size.pressed.connect(_cycle_skirmish_size.bind(menu, size)) == OK:
		size.pressed.disconnect(stock)
		# The stock menu refreshes its value and note just after making the page visible.
		size.visibility_changed.connect(_refresh_extra_large_size.bind(menu.get_instance_id(), size.get_instance_id()), CONNECT_DEFERRED)


func _refresh_extra_large_size(menu_id: int, size_id: int) -> void:
	var menu := instance_from_id(menu_id) as CanvasLayer
	var size := instance_from_id(size_id) as Button
	if menu != null and size != null:
		_show_extra_large_size(menu, size)


func _cycle_skirmish_size(menu: CanvasLayer, size: Button) -> void:
	var map := int(menu.get("map_idx"))
	var stock_last := int(menu.call(&"size_steps", map)) - 1
	if map == _village_map and not _extra_large_selected and int(menu.get("map_size")) == stock_last:
		_extra_large_selected = true
		_show_extra_large_size(menu, size)
	else:
		_extra_large_selected = false
		menu.call(&"_cycle_size")


func _show_extra_large_size(menu: CanvasLayer, size: Button) -> void:
	if not _extra_large_selected or not size.is_visible_in_tree() or int(menu.get("map_idx")) != _village_map:
		return
	_map_menu_style.call(&"set_value", size, EXTRA_LARGE_NAME)
	var note := menu.get("_size_note") as Label
	if is_instance_valid(note):
		var counts: Array = _east_towns.get_script_constant_map().TOWNS
		note.text = "About %.2f km across · %d capture points" % [float(_east_towns.call(&"across_km", 1)), int(counts.back())]


func _on_skirmish_play(map: int, game: Node, menu: CanvasLayer) -> void:
	if _net_script == null or _net_script.get("role") != 0 or menu.get("spectate"):
		return
	# The stock handler prepares cfg, then yields for two loading-screen frames
	# before configuring the new match. Apply the selected options in between.
	_panel.hide()
	_apply_skirmish_preferences.call_deferred(game, _extra_large_selected and map == _village_map)


func _apply_skirmish_preferences(game: Node, extra_large: bool) -> void:
	if not is_instance_valid(game) or game != get_tree().current_scene \
			or game.get("tester_menu") != null or _net_script.get("role") != 0:
		return
	var options: Object = game.get("cfg")
	if _army_codes.size() == 2 and options != null and options.has_method(&"set_factions"):
		var mine := _side_code(conf.country)
		var other := _army_codes[1] if mine == _army_codes[0] else _army_codes[0]
		options.call(&"set_factions", mine, other)
		# Bind the roster before the stock game constructs the starting vehicles.
		_set_solo_china_team(int(game.get("player_team")) if conf.country == "china" else -1)
	if extra_large:
		var code := String(_east_towns.call(&"code_for", _extra_large_step, randi_range(1, 999999)))
		if not code.is_empty():
			game.set("tester_map", _generator_map)
			game.set("tester_gen", code)


# ------------------------------------------------------------------ 设置
func _side_code(country: String) -> int:
	# 中国沿用俄军的阵营条目（俄军装备列表），模型和名字由中国装甲 MOD 负责。
	if country == "ukraine" or _army_codes.size() != 2:
		return _army_codes[0] if _army_codes.size() == 2 else 0
	return _army_codes[1]


## 单人遭遇战选了「中国」时，把玩家这一队交给中国装甲 MOD；换国家或离开对局时还原。
func _sync_china_armor(game: Node) -> void:
	if _net_script != null and int(_net_script.get("role")) != 0:
		# The match offer is authoritative in multiplayer, including the first tick.
		_china_armor_team = -1
		return
	var wanted := -1
	if game != null and _net_script != null and int(_net_script.get("role")) == 0 \
			and conf.country == "china" and game.get("supply") != null \
			and game.get("cfg") != null and not bool(game.get("match_over")):
		wanted = int(game.get("player_team"))
	if game != null and game.get("tester_menu") == null and game.get("supply") == null and _net_script != null and int(_net_script.get("role")) == 0:
		return
	_set_solo_china_team(wanted)


func _set_solo_china_team(wanted: int) -> void:
	if _china_armor == null:
		_china_armor = get_tree().root.find_child("Mod*_china_armor_preview", false, false)
		if _china_armor == null or not _china_armor.has_method(&"set_china_teams"):
			return
	if wanted == _china_armor_team:
		return
	_china_armor_team = wanted
	var teams := PackedByteArray([wanted]) if wanted >= 0 else PackedByteArray()
	var slot := _army_codes[1] if wanted >= 0 and _army_codes.size() == 2 else -1
	_china_armor.call(&"set_china_teams", teams, slot)


func _load_conf() -> void:
	conf.country = COUNTRIES[0]
	for f in FIELDS:
		conf[f[0]] = f[1]
	for f in FLAGS:
		conf[f[0]] = f[1]
	var c := ConfigFile.new()
	if c.load(_cfg_path) != OK:
		return
	var country: String = str(c.get_value(SECTION, "country", COUNTRIES[0]))
	if country in COUNTRIES:
		conf.country = country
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
	c.set_value(SECTION, "country", conf.country)
	for f in FIELDS:
		c.set_value(SECTION, f[0], conf[f[0]])
	for f in FLAGS:
		c.set_value(SECTION, f[0], conf[f[0]])
	var err := c.save(_cfg_path)
	_show_toast("Settings saved" if err == OK else "Save failed (error %d)" % err, 3.0)


func _apply_supply_pct(active: bool) -> void:
	var pct := int(conf.ai_supply_pct)
	var wanted := clampi(pct, 10, 400) if active and pct > 0 else -1
	if _ai_supply_script == null or wanted == _applied_supply_pct:
		return
	_ai_supply_script.set("_shell_pct", wanted)
	_applied_supply_pct = wanted


func _apply_unit_cap(active: bool) -> void:
	if _men_cap_script == null:
		return
	var wanted := int(conf.unit_cap) if active else 0
	var battle := _solo_lan()
	if battle != null and battle.has_method(&"set_unit_cap_override"):
		battle.call(&"set_unit_cap_override", wanted)
		wanted = 0
	if wanted == _applied_unit_cap:
		return
	if wanted > 0:
		if _original_unit_cap < 0:
			_original_unit_cap = int(_men_cap_script.call(&"limit"))
		_men_cap_script.call(&"set_limit", wanted)
	else:
		_men_cap_script.call(&"set_limit", _original_unit_cap)
		_original_unit_cap = -1
	_applied_unit_cap = wanted


# ------------------------------------------------------------------ 对局
func _physics_process(delta: float) -> void:
	var g := get_tree().current_scene
	_bind_skirmish_menu(g)
	_sync_china_armor(g)
	if g == null or g.get("supply") == null or g.get("cfg") == null or not _applies(g):
		_apply_supply_pct(false)
		_apply_unit_cap(false)
		_reset_battle_tools()
		_update_count(-1.0)
		return
	_apply_supply_pct(true)
	if bool(g.get("match_over")):
		_apply_unit_cap(false)
		_release(g.get("rts_commander"))
		_reset_battle_tools()
		_update_count(-1.0)
		return
	var cmd = g.get("rts_commander")
	var cq = _conquest(g)
	_apply_unit_cap(cmd != null or cq != null)
	# F8 仍可用。暂停期间保留当前防御准备期状态，恢复后再推进对局逻辑。
	if get_tree().paused:
		return
	if _instant_production.button_pressed:
		_reinforcements.advance_production(g)
	var solo_lan := _solo_lan()
	var cmd_id: int = cmd.get_instance_id() if cmd != null and is_instance_valid(cmd) else 0
	var cq_id: int = cq.get_instance_id() if cq != null else 0
	if g.get_instance_id() != _game_id or cmd_id != _cmd_id or (cq_id != 0 and cq_id != _cq_id):
		_new_match(g, cmd_id, cq_id)
	if _lock_health.button_pressed and (cmd != null or cq != null):
		_protection.apply(g)
	if _infinite_ammo.button_pressed and (cmd != null or cq != null):
		_ammo_timer -= delta
		if _ammo_timer <= 0.0:
			_ammo_timer = 0.1
			SkirmishTools.keep_infinite_ammo(g)

	if cq != null and not _tickets_done:
		_set_tickets(g, cq, solo_lan == null)
	if not _supply_done and SkirmishTools.player_seat(g).x >= 0:
		_supply_done = true
		_set_player_supply(g)
	if not _men_done and (cmd != null or cq != null) and SkirmishTools.player_seat(g).x >= 0:
		_men_done = true
		_set_player_men(g)
	if cmd != null or cq != null:
		_roster_t -= delta
		if _roster_t <= 0.0:
			_roster_t = 0.25
			_tools.observe_squads(g)
	var magazines := int(conf.infantry_mag_floor)
	var auto_resources := int(conf.supply_floor) > 0 or bool(conf.refill_manpower)
	if (cmd != null or cq != null) and (auto_resources or magazines > 0):
		_resource_t -= delta
		if _resource_t <= 0.0:
			_resource_t = 0.5
			if auto_resources:
				_refill_resources(g)
			if magazines > 0:
				SkirmishTools.refill_magazines(g, magazines)

	if solo_lan != null:
		# F10 pauses the shared AI commander and allied AI seats for this match.
		var countdown: Vector2i = solo_lan.call(&"grace_state")
		solo_lan.call(&"set_countdown_visible", bool(conf.show_countdown))
		if countdown.y > 0:
			if bool(conf.hold_tickets) and cq != null:
				_keep_tickets(cq)
		elif not _grace_over:
			_grace_over = true
			if countdown.x > 0:
				_bonus(g)
		_update_count(-1.0)
		_scale_waves(g, cmd)
		return

	var clock := _clock(cq, cmd, delta)
	var grace := float(conf.grace_minutes) * 60.0
	if grace > 0.0 and clock < grace and not _grace_over:
		_hold(cmd)
		_squad_t -= delta
		if _squad_t <= 0.0:
			_squad_t = 1.0
			_hold_squads(g)
		if bool(conf.hold_tickets) and cq != null:
			_keep_tickets(cq)
		_update_count(grace - clock)
	else:
		if _held or (not _grace_over and grace > 0.0):
			_release(cmd)
			_release_squads(g)
			_grace_over = true
			_bonus(g)
			_show_toast("Preparation over. AI is active!", 5.0)
			print("[Preparation] Ended after %.0f seconds. AI resumed." % clock)
		_grace_over = true
		_update_count(-1.0)
	_scale_waves(g, cmd)


func _applies(g: Node) -> bool:
	var cfg = g.get("cfg")
	if int(cfg.get("mode")) != _rts_mode or bool(cfg.get("tutorial")) or bool(cfg.get("backdrop")):
		return false
	return _net_script != null and (_net_script.get("role") == 0 or _solo_lan() != null)


func _solo_lan() -> Node:
	if _net_script == null:
		return null
	var session := _net_script.get("session") as Node
	if not is_instance_valid(session) or not session.has_meta(SOLO_BATTLE):
		return null
	var battle := session.get_meta(SOLO_BATTLE) as Node
	return battle if is_instance_valid(battle) and battle.call(&"solo_tools_available") else null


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
	_protected_tickets.clear()
	if fresh_game:
		_supply_done = false
		_men_done = false
		_grace_over = false
		_held = false
		_own_clock = 0.0
		_resource_t = 0.0
		_roster_t = 0.0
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


func _set_tickets(g: Node, cq: Object, apply_config: bool = true) -> void:
	var t: Array = cq.get("tickets")
	if t == null or t.is_empty():
		return
	_tickets_done = true
	if not apply_config:
		_protected_tickets = t.duplicate()
		return
	var top := 0.0
	var changed := false
	for i in t.size():
		var want := _want(g, i)
		if want > 0:
			t[i] = float(want)
			changed = true
		top = maxf(top, float(t[i]))
	_protected_tickets = t.duplicate()
	if not changed:
		return
	cq.set("start", top)
	var parts := PackedStringArray()
	for i in t.size():
		parts.append("%s %d" % ["AI" if _is_ai(g, i) else "Player", int(t[i])])
	print("[Preparation] Starting tickets: %s" % "，".join(parts))


func _set_player_supply(g: Node) -> void:
	var want := int(conf.player_start_supply)
	var net := g.get("supply") as Node
	var seat := SkirmishTools.player_seat(g)
	if want <= 0 or seat.x < 0:
		return
	var diff := float(want) - float(net.call(&"balance", seat.x, seat.y))
	if diff > 0.0:
		net.call(&"credit", seat.x, diff, seat.y)
	elif diff < 0.0:
		net.call(&"spend", seat.x, -diff, seat.y)
	print("[Preparation] Player starting supply: %d" % want)


func _active_skirmish() -> Node:
	var g := get_tree().current_scene
	if g == null or g.get("supply") == null or g.get("cfg") == null or not _applies(g) or g.get("match_over"):
		return null
	if SkirmishTools.player_seat(g).x < 0 or (_conquest(g) == null and g.get("rts_commander") == null):
		return null
	return g


func _on_add_supply() -> void:
	var g := _active_skirmish()
	if g == null:
		_show_toast("Available during a skirmish", 3.0)
		return
	var n := int((_inputs["player_add_supply"] as SpinBox).value)
	var seat := SkirmishTools.player_seat(g)
	g.get("supply").call(&"credit", seat.x, float(n), seat.y)
	_show_toast("Player supply +%d" % n, 3.0)


func _has_manpower(net: Object) -> bool:
	return net.has_method(&"manpower_enabled") and bool(net.call(&"manpower_enabled")) \
		and net.has_method(&"men") and net.has_method(&"men_max") \
		and net.has_method(&"credit_men") and net.has_method(&"spend_men")


func _set_player_men(g: Node) -> void:
	var want := int(conf.player_start_men)
	var net: Node = g.get("supply")
	var seat := SkirmishTools.player_seat(g)
	if want <= 0 or seat.x < 0 or not _has_manpower(net):
		return
	var amount := minf(float(want), float(net.call(&"men_max", seat.x, seat.y)))
	var delta := amount - float(net.call(&"men", seat.x, seat.y))
	if delta > 0.0:
		net.call(&"credit_men", seat.x, delta, seat.y)
	elif delta < 0.0:
		net.call(&"spend_men", seat.x, -delta, seat.y)


func _on_add_men() -> void:
	var g := _active_skirmish()
	if g == null:
		_show_toast("Available during a solo skirmish", 3.0)
		return
	var net: Node = g.get("supply")
	if not _has_manpower(net):
		_show_toast("Manpower is disabled in this match", 3.0)
		return
	var amount := float((_inputs["player_add_men"] as SpinBox).value)
	var seat := SkirmishTools.player_seat(g)
	var before := float(net.call(&"men", seat.x, seat.y))
	net.call(&"credit_men", seat.x, amount, seat.y)
	var added := float(net.call(&"men", seat.x, seat.y)) - before
	_show_toast("Player manpower +%d" % roundi(added) if added > 0.0 else "Player manpower is at its cap", 3.0)


func _refill_resources(g: Node) -> void:
	var net: Node = g.get("supply")
	var seat := SkirmishTools.player_seat(g)
	if seat.x < 0:
		return
	var floor_value := float(conf.supply_floor)
	if floor_value > 0.0:
		var needed := floor_value - float(net.call(&"balance", seat.x, seat.y))
		if needed > 0.01:
			net.call(&"credit", seat.x, needed, seat.y)
	if bool(conf.refill_manpower) and _has_manpower(net):
		var needed := float(net.call(&"men_max", seat.x, seat.y)) - float(net.call(&"men", seat.x, seat.y))
		if needed > 0.01:
			net.call(&"credit_men", seat.x, needed, seat.y)


func _on_apply_tickets() -> void:
	var g := _active_skirmish()
	var cq := _conquest(g) if g != null else null
	if cq == null:
		_show_toast("Available during a solo Conquest match", 3.0)
		return
	conf.player_tickets = int((_inputs["player_tickets"] as SpinBox).value)
	conf.ai_tickets = int((_inputs["ai_tickets"] as SpinBox).value)
	_set_tickets(g, cq)
	_show_toast("Tickets applied to this match", 3.0)


func _keep_tickets(cq: Object) -> void:
	var t: Array = cq.get("tickets")
	if t.size() == _protected_tickets.size():
		t.assign(_protected_tickets)


func _on_speed(index: int) -> void:
	if _active_skirmish() == null:
		_reset_battle_tools()
		_show_toast("Available during a solo skirmish", 3.0)
		return
	_tools.set_speed(SPEEDS[index])


func _reset_battle_tools() -> void:
	_tools.restore_speed()
	_tools.restore_fog()
	if _lock_health.button_pressed:
		_lock_health.set_pressed_no_signal(false)
		_protection.clear()
	if _infinite_ammo.button_pressed:
		_infinite_ammo.set_pressed_no_signal(false)
	if _speed.selected != 1:
		_speed.select(1)
	_instant_production.set_pressed_no_signal(false)


func _exit_tree() -> void:
	_apply_unit_cap(false)
	if not _east_overlay.is_empty():
		DirAccess.remove_absolute(_east_overlay)
	_tools.restore_speed()
	_tools.restore_fog()
	_protection.clear()


func _on_lock_health(enabled: bool) -> void:
	if not enabled:
		_protection.clear()
		return
	var g := _active_skirmish()
	if g == null:
		_lock_health.set_pressed_no_signal(false)
		_show_toast("Available during a solo skirmish", 3.0)
		return
	_protection.apply(g)


func _on_infinite_ammo(enabled: bool) -> void:
	if not enabled:
		return
	var g := _active_skirmish()
	if g == null:
		_infinite_ammo.set_pressed_no_signal(false)
		_show_toast("Available during a solo skirmish", 3.0)
		return
	SkirmishTools.keep_infinite_ammo(g)
	_show_toast("Infinite Firepower enabled (unlimited ammo)", 2.5)


func _on_battle_action(action: Callable, caption: String) -> void:
	var g := _active_skirmish()
	if g == null:
		_show_toast("Available during a solo skirmish", 3.0)
		return
	var count: int = action.call(g)
	_show_toast("%s · %d units" % [caption, count] if count > 0 else "No friendly units need this action", 3.0)


func _on_reveal_fog() -> void:
	var g := _active_skirmish()
	if g == null:
		_show_toast("Available during a solo skirmish", 3.0)
		return
	var fog := g.get("fog") as Node3D
	if not is_instance_valid(fog) or not fog.has_method(&"reveal_all"):
		_show_toast("There is no fog to reveal in this match", 3.0)
		return
	_tools.reveal_fog(fog)
	_show_toast("Fog of war revealed", 3.0)


func _on_reinforce_squads() -> void:
	var g := _active_skirmish()
	if g == null:
		_show_toast("Available during a solo skirmish", 3.0)
		return
	var count := _tools.reinforce_squads(g)
	_show_toast("Returned %d infantry to their squads" % count if count > 0 else "All surviving infantry squads are full", 3.0)


func _hold(cmd: Object) -> void:
	if cmd == null or not is_instance_valid(cmd):
		return
	if not _held:
		print("[Preparation] AI held for %.1f minutes" % float(conf.grace_minutes))
	_held = true
	if (cmd as Node).is_physics_processing():
		(cmd as Node).set_physics_process(false)


func _release(cmd: Object) -> void:
	if _held and cmd != null and is_instance_valid(cmd):
		(cmd as Node).set_physics_process(true)
	_held = false


# AI 开局自带的部队不归指挥官管，默认会自己去占旗：防御准备期内让它们守在自家基地旁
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
			print("[Preparation] AI side %d bonus: +%d supply, +%d manpower" % [team, int(conf.bonus_supply), int(conf.bonus_men)])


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
func _build_ui(reinforcement_ready: bool) -> void:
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

	_toggle_btn = Button.new()
	_toggle_btn.theme = _theme
	_toggle_btn.text = "Trainer (F8)"
	_toggle_btn.tooltip_text = "Toggle Solo Trainer (F8 or Ctrl+M)"
	_toggle_btn.focus_mode = Control.FOCUS_NONE
	_toggle_btn.add_theme_font_size_override("font_size", 13)
	var btn_norm := StyleBoxFlat.new()
	btn_norm.bg_color = Color(0.09, 0.11, 0.13, 0.82)
	btn_norm.border_color = Color(0.79, 0.66, 0.36, 0.85)
	btn_norm.set_border_width_all(1)
	btn_norm.set_corner_radius_all(6)
	btn_norm.content_margin_left = 10
	btn_norm.content_margin_right = 10
	btn_norm.content_margin_top = 4
	btn_norm.content_margin_bottom = 4
	var btn_hov := btn_norm.duplicate() as StyleBoxFlat
	btn_hov.bg_color = Color(0.16, 0.20, 0.24, 0.95)
	btn_hov.border_color = Color(0.95, 0.82, 0.48, 1.0)
	_toggle_btn.add_theme_stylebox_override("normal", btn_norm)
	_toggle_btn.add_theme_stylebox_override("hover", btn_hov)
	_toggle_btn.add_theme_stylebox_override("pressed", btn_hov)
	_toggle_btn.add_theme_color_override("font_color", Color(0.95, 0.88, 0.66))
	_toggle_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_toggle_btn.anchor_left = 0.28
	_toggle_btn.anchor_right = 0.28
	_toggle_btn.anchor_top = 0.0
	_toggle_btn.anchor_bottom = 0.0
	_toggle_btn.offset_left = 0.0
	_toggle_btn.offset_top = 10.0
	_toggle_btn.offset_right = 106.0
	_toggle_btn.offset_bottom = 38.0
	_toggle_btn.pressed.connect(_toggle_panel)
	_layer.add_child(_toggle_btn)
	_layer.add_child(_room_panel)
	_room_panel.theme = _theme
	_room_panel.hide()
	var room_actions := VBoxContainer.new()
	_room_panel.add_child(room_actions)
	var room_heading := Label.new()
	room_heading.text = "Multiplayer trainer · Your seat"
	room_actions.add_child(room_heading)
	var choices := ["Supply +500", "Manpower +10", "Repair your vehicles", "Heal your infantry"]
	for i in choices.size():
		_add_button(room_actions, choices[i], _room_action.bind(i))
	_add_button(room_actions, "Close", _room_panel.hide)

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
	title.text = "Defilade Solo Trainer  v%s" % VERSION
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.79, 0.66, 0.36))
	box.add_child(title)

	var tabs := TabContainer.new()
	tabs.custom_minimum_size.x = 450
	box.add_child(tabs)
	var prep := _add_tab(tabs, "Preparation")
	var country_row := HBoxContainer.new()
	prep.add_child(country_row)
	var country_label := Label.new()
	country_label.text = "Faction"
	country_row.add_child(country_label)
	_country_pick = OptionButton.new()
	_country_pick.add_item("Ukraine")
	_country_pick.add_item("Russia")
	_country_pick.add_item("China")
	_country_pick.set_item_tooltip(2, "Keeps the Russian equipment list; vehicles become Chinese models (needs the China faction MOD).")
	_country_pick.select(COUNTRIES.find(conf.country))
	_country_pick.tooltip_text = "After saving, start a new skirmish from the game's main menu."
	_country_pick.disabled = _army_codes.is_empty()
	country_row.add_child(_country_pick)
	_add_fields(prep, PREPARATION_FIELDS, PREPARATION_FLAGS)
	_add_button(prep, "Apply Tickets to This Match", _on_apply_tickets)
	var resources := _add_tab(tabs, "Resources")
	_add_fields(resources, RESOURCE_FIELDS, RESOURCE_FLAGS)
	var resource_actions := HBoxContainer.new()
	resources.add_child(resource_actions)
	_add_button(resource_actions, "Add Player Supply", _on_add_supply)
	_add_button(resource_actions, "Add Player Manpower", _on_add_men)
	var battle := _add_tab(tabs, "Battlefield")
	_add_fields(battle, BATTLE_FIELDS, [])
	var speed_row := HBoxContainer.new()
	battle.add_child(speed_row)
	var speed_label := Label.new()
	speed_label.text = "Game Speed"
	speed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed_row.add_child(speed_label)
	_speed = OptionButton.new()
	for speed in SPEEDS:
		_speed.add_item("%s×" % speed)
	_speed.select(1)
	_speed.item_selected.connect(_on_speed)
	speed_row.add_child(_speed)
	_add_button(battle, "Heal Friendly Infantry (Including Downed)", _on_battle_action.bind(SkirmishTools.heal_infantry, "Health restored"))
	_add_button(battle, "Refill Surviving Infantry Squads", _on_reinforce_squads)
	_lock_health = CheckButton.new()
	_lock_health.text = "Friendly Invulnerability"
	_lock_health.tooltip_text = "Protects friendly infantry, vehicles, bases and production facilities in this solo match."
	_lock_health.toggled.connect(_on_lock_health)
	battle.add_child(_lock_health)
	_infinite_ammo = CheckButton.new()
	_infinite_ammo.text = "All Owned Units Infinite Ammo (Infantry + Vehicles + Arty + Helis)"
	_infinite_ammo.tooltip_text = "All friendly infantry, tanks, IFVs, artillery, rockets, AA, helicopters and APS stay full with zero ammo consumption"
	_infinite_ammo.toggled.connect(_on_infinite_ammo)
	battle.add_child(_infinite_ammo)
	_add_button(battle, "Repair Surviving Friendly Vehicles", _on_battle_action.bind(SkirmishTools.repair_vehicles, "Vehicles repaired"))
	_add_button(battle, "Clear Friendly Suppression and Jams", _on_battle_action.bind(SkirmishTools.steady_infantry, "Infantry status restored"))
	_add_button(battle, "Reveal Fog of War", _on_reveal_fog)

	var reinforcements := _add_tab(tabs, "Reinforcements")
	_instant_production = CheckButton.new()
	_instant_production.text = "Instant Reinforcements"
	_instant_production.tooltip_text = "Queued units skip training time, keep their stock costs, and deploy from production facilities."
	_instant_production.disabled = not reinforcement_ready
	_instant_production.toggled.connect(_toggle_instant_production)
	reinforcements.add_child(_instant_production)
	_summon_side = OptionButton.new()
	_summon_side.add_item("Summon for my side")
	_summon_side.add_item("Summon for enemy AI")
	reinforcements.add_child(_summon_side)
	_summon_at_cursor = CheckBox.new()
	_summon_at_cursor.text = "Pick spawn location on the map"
	reinforcements.add_child(_summon_at_cursor)
	_summon_infantry = _add_summon_row(reinforcements, "Summon Squad", false)
	_summon_vehicle = _add_summon_row(reinforcements, "Spawn Vehicle", true)
	_summon_side.item_selected.connect(func(index: int):
		_reinforcements.set_picker_side(_summon_vehicle, index == 1))
	var summon_note := _make_label(13, Color(0.7, 0.7, 0.66))
	summon_note.text = "Spawn reinforcements near the selected side's base, under its command."
	reinforcements.add_child(summon_note)

	var note := Label.new()
	note.text = "Starting values apply next match. Press F8 to close."
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color(0.7, 0.7, 0.66))
	box.add_child(note)

	var free := Label.new()
	free.text = "This mod is free to share. Resale is prohibited."
	free.add_theme_font_size_override("font_size", 14)
	free.add_theme_color_override("font_color", Color(0.55, 0.9, 0.55))
	box.add_child(free)

	var credit := HBoxContainer.new()
	credit.add_theme_constant_override("separation", 6)
	box.add_child(credit)
	var who := Label.new()
	who.text = "By VannilaCat"
	who.add_theme_font_size_override("font_size", 14)
	who.add_theme_color_override("font_color", Color(0.85, 0.82, 0.72))
	credit.add_child(who)
	var link := LinkButton.new()
	link.text = "space.bilibili.com/184383277"
	link.tooltip_text = "Open the author's Bilibili profile"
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
	reset.text = "Restore Defaults"
	reset.pressed.connect(_on_reset)
	row.add_child(reset)
	var save := Button.new()
	save.text = "Save"
	save.pressed.connect(_on_save)
	row.add_child(save)
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(func() -> void: _panel.visible = false)
	row.add_child(close)
	_fill_inputs()


func _add_tab(tabs: TabContainer, caption: String) -> VBoxContainer:
	var tab := VBoxContainer.new()
	tab.name = caption
	tab.add_theme_constant_override("separation", 8)
	tabs.add_child(tab)
	return tab


func _add_button(parent: Container, caption: String, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(action)
	parent.add_child(button)


func _add_summon_row(tab: VBoxContainer, caption: String, vehicles: bool) -> OptionButton:
	var row := HBoxContainer.new()
	tab.add_child(row)
	var picker := OptionButton.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reinforcements.fill_picker(picker, vehicles)
	picker.disabled = picker.item_count == 0
	picker.get_popup().max_size.y = 340
	row.add_child(picker)
	var button := Button.new()
	button.text = caption
	button.disabled = picker.disabled
	button.pressed.connect(_summon.bind(picker, vehicles))
	row.add_child(button)
	return picker


func _toggle_instant_production(enabled: bool) -> void:
	if enabled and _active_skirmish() == null:
		_instant_production.set_pressed_no_signal(false)
		_show_toast("Available during a solo skirmish", 3.0)


func _summon(picker: OptionButton, vehicles: bool) -> void:
	var game := _active_skirmish()
	if game == null:
		_show_toast("Available during a solo skirmish", 3.0)
		return
	var kind := picker.get_selected_id()
	if kind < 0:
		return
	var enemy := _summon_side.selected == 1
	var label := picker.get_item_text(picker.selected)
	if _summon_at_cursor.button_pressed:
		_summon_pick = {"game": game.get_instance_id(), "vehicle": vehicles, "kind": kind, "enemy": enemy, "label": label}
		_panel.hide()
		_show_toast("Left-click open ground to spawn. Esc or right-click cancels.", 5.0)
		return
	_finish_summon(game, vehicles, kind, enemy, label, Vector3.INF)


func _finish_summon(game: Node, vehicle: bool, kind: int, enemy: bool, label: String, at: Vector3) -> void:
	var problem := _reinforcements.summon(game, vehicle, kind, enemy, at)
	_show_toast("Spawned " + label if problem.is_empty() else problem, 3.0)


func _add_fields(parent: VBoxContainer, fields: Array, flags: Array) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	for f in fields:
		var label := Label.new()
		label.text = f[5]
		label.tooltip_text = f[6]
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(label)
		var spinner := SpinBox.new()
		spinner.min_value = float(f[2])
		spinner.max_value = float(f[3])
		spinner.step = float(f[4])
		spinner.custom_minimum_size.x = 130
		spinner.tooltip_text = f[6]
		grid.add_child(spinner)
		_inputs[f[0]] = spinner
	for f in flags:
		var check := CheckBox.new()
		check.text = f[2]
		check.tooltip_text = f[3]
		parent.add_child(check)
		_inputs[f[0]] = check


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
	_country_pick.select(COUNTRIES.find(conf.country))
	for f in FIELDS:
		(_inputs[f[0]] as SpinBox).value = float(conf[f[0]])
	for f in FLAGS:
		(_inputs[f[0]] as CheckBox).button_pressed = bool(conf[f[0]])
	var battle := _solo_lan()
	if battle != null:
		var countdown: Vector2i = battle.call(&"grace_state")
		(_inputs["grace_minutes"] as SpinBox).value = countdown.x / 60.0


func _on_save() -> void:
	conf.country = COUNTRIES[_country_pick.selected]
	for f in FIELDS:
		var v := (_inputs[f[0]] as SpinBox).value
		conf[f[0]] = float(v) if f[1] is float else int(round(v))
	for f in FLAGS:
		conf[f[0]] = (_inputs[f[0]] as CheckBox).button_pressed
	var battle := _solo_lan()
	if battle != null and not _grace_over:
		battle.call(&"set_grace", roundi(float(conf.grace_minutes) * 60.0))
	_apply_unit_cap(_active_skirmish() != null)
	_save_conf()


func _on_reset() -> void:
	_country_pick.select(0)
	for f in FIELDS:
		(_inputs[f[0]] as SpinBox).value = float(f[1])
	for f in FLAGS:
		(_inputs[f[0]] as CheckBox).button_pressed = bool(f[1])


func _training_room() -> Node:
	if _net_script == null or int(_net_script.get("role")) == 0:
		return null
	var session := _net_script.get("session") as Node
	if not is_instance_valid(session) or not session.has_meta("community_training_room"):
		return null
	var battle := session.get_meta("community_training_room") as Node
	return battle if is_instance_valid(battle) and battle.call("training_available") else null

func _room_action(action: int) -> void:
	var room := _training_room()
	if room != null:
		room.call("training_action", action)

func _toggle_panel() -> void:
	_summon_pick.clear()
	if _training_room() != null:
		_panel.hide()
		_room_panel.visible = not _room_panel.visible
		_room_panel.reset_size()
		_room_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		return
	if _net_script != null and int(_net_script.get("role")) != 0 and _solo_lan() == null:
		_show_toast("Multiplayer cheats are disabled in this room", 2.0)
		return
	_panel.visible = not _panel.visible
	if _panel.visible:
		_fill_inputs()
		_panel.reset_size()
		_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)


func _input(e: InputEvent) -> void:
	if not _summon_pick.is_empty():
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE or e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
			_summon_pick.clear()
			get_viewport().set_input_as_handled()
			return
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			var game := _active_skirmish()
			if game == null or game.get_instance_id() != int(_summon_pick.game):
				_summon_pick.clear()
				return
			var hovered := get_viewport().gui_get_hovered_control()
			if hovered != null and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE:
				return
			var command: Node = game.get("command")
			var at: Vector3 = command.call("_ground_under_mouse") if is_instance_valid(command) else Vector3.INF
			if not at.is_finite():
				_show_toast("Choose open ground inside the map", 3.0)
				return
			var pick := _summon_pick
			_summon_pick = {}
			_finish_summon(game, bool(pick.vehicle), int(pick.kind), bool(pick.enemy), str(pick.label), at)
			get_viewport().set_input_as_handled()
			return
	if e is InputEventKey and e.pressed and not e.echo:
		var ke := e as InputEventKey
		if ke.keycode == HOTKEY or (ke.ctrl_pressed and ke.keycode == KEY_M):
			_toggle_panel()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if bool(conf.get("rtt_fog",false)) != Engine.has_meta("community_rtt_solo"):
		if conf.get("rtt_fog",false):
			Engine.set_meta("community_rtt_solo",true)
		else:
			Engine.remove_meta("community_rtt_solo")
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			_toast.visible = false
	if is_instance_valid(_toggle_btn):
		var game := get_tree().current_scene
		var in_menu := is_instance_valid(game) and is_instance_valid(game.get("tester_menu")) and bool((game.get("tester_menu") as CanvasLayer).visible)
		var training := _training_room() != null
		if not training:
			_room_panel.hide()
		elif _panel.visible:
			_panel.hide()
		var can_show := in_menu or training or _active_skirmish() != null
		_toggle_btn.visible = can_show and not Engine.get_meta("community_hide_trainer_button", false)


func _update_count(left: float) -> void:
	if left < 0.0 or not bool(conf.show_countdown):
		_count.visible = false
		return
	var s := int(ceil(left))
	_count.text = "Defense Prep: %d:%02d left" % [s / 60, s % 60]
	_count.visible = true


func _show_toast(text: String, secs: float) -> void:
	if _toast == null:
		return
	_toast.text = text
	_toast.visible = true
	_toast_t = secs
