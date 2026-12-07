extends Node

const GRACE_KEY := "vannilacat_lan_grace_seconds"
const UNIT_CAP_KEY := "vannilacat_lan_unit_cap"
const BASE_SPACING := &"defilade_base_spacing_ratio"
const SUPPLY_LIMIT_KEY := "defilade_supply_per_minute"
const DELIVERY_LIMIT := &"defilade_delivery_limit"
const SEAT_COUNT := &"defilade_lobby_seat_count"
const LobbyState := preload("lobby_state.gd")
const CentralCity := preload("central_city.gd")
const COUNTDOWN_PACKET := 125
const SMOKE_PACKET := 124
const PACKET_VERSION := 1
const FIRE_CAP := &"defilade_fire_cap"
const SCOUT_VARIANT := 9973
const SMOKE_MISSION := &"defilade_smoke_mission"
const SMOKE_IMPACT := &"defilade_smoke_impact"
const HOME_HEALTH_MULTIPLIER := 10.0
const INFANTRY_CARDS := [0, 1, 0, 2, 4, 0, 6, 8]
const SQUAD_TARGET := 8
const ARMOUR_TARGET := 5
const AI_COMMIT_MS := 9500
const ARTY_COOLDOWN_MS := 18000

var _session: Node
var _owner := false
var _offer: Callable
var _seconds := 0
var _live_stage := -1
var _network: Script
var _packet_ok := false
var _round_clock := -1.0
var _last_sent := -1
var _remaining := 0
var _count: Label
var _host_notice: Label
var _host_pause_menu: Node
var _smoke_button: Button
var _smoke_aim := false
var _smoke_world: Node
var _smoke_script: Script
var _grad_round: Script
var _heavy_round: Script
var _vehicle: Script
var _kinds: Dictionary
var _fire_caps := PackedInt32Array()
var _scout_enabled := false
var _scout_world := 0
var _allied_ai := 1
var _seat_ai_prefs := {}
var _commander: Node
var _restore_processing := false
var _squads := {}
var _next_ai_update := 0
var _barracks := -1
var _factory := -1
var _research := -1
var _tank := -1
var _carrier := -1
var _sam := -1
var _artillery := -1
var _grad := -1
var _faction_script: Script
var _cards: Script
var _ai_supply: Script
var _infantry_orders := {}
var _unit_commit := {}
var _arty_next := {}
var _vehicle_cycle := {}
var _expand_next := {}
var _start_base: Script
var _three_sides: Script
var _show_countdown := true
var _men_cap: Script
var _previous_cap := -1
var _unit_cap := LobbyState.DEFAULT_UNIT_CAP
var _active_cap := -1
var _seat_count_supply: Node
var _supply_script: Script
var _base_spacing_percent := LobbyState.BASE_SPACING_DEFAULT
var _supply_limit := LobbyState.SUPPLY_LIMIT_DEFAULT
var _delivery_history := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_physics_process(false)
	var layer := CanvasLayer.new()
	layer.layer = 106
	add_child(layer)
	_count = Label.new()
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count.add_theme_font_size_override("font_size", 22)
	_count.add_theme_constant_override("outline_size", 6)
	layer.add_child(_count)
	_count.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_count.offset_left = -150
	_count.offset_right = 150
	_count.offset_top = 88
	_count.hide()
	_host_notice = Label.new()
	_host_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host_notice.add_theme_constant_override("outline_size", 5)
	layer.add_child(_host_notice)
	_host_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_host_notice.offset_left = -360
	_host_notice.offset_right = 360
	_host_notice.offset_top = -110
	_host_notice.text = "你的队伍已淘汰。观战期间房间会继续运行，结算后可返回。"
	_host_notice.hide()
	_smoke_button = Button.new()
	_smoke_button.text = "烟幕射击"
	layer.add_child(_smoke_button)
	_smoke_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_smoke_button.offset_left = -236
	_smoke_button.offset_right = -24
	_smoke_button.offset_top = -144
	_smoke_button.offset_bottom = -108
	_smoke_button.pressed.connect(_aim_smoke)
	_smoke_button.hide()
	set_process_input(false)
	_network = load("res://scripts/core/net.gd") as Script
	_live_stage = int(_network.get_script_constant_map().get("Stage", {}).get("LIVE", -1))
	var facilities := load("res://scripts/logistics/facility.gd") as Script
	var kinds: Dictionary = facilities.get_script_constant_map().get("Kind", {})
	_barracks = int(kinds.get("BARRACKS", -1))
	_factory = int(kinds.get("FACTORY", -1))
	_research = int(kinds.get("RESEARCH", -1))
	_vehicle = load("res://scripts/vehicles/vehicle.gd") as Script
	kinds = _vehicle.get_script_constant_map().get("Kind", {})
	_kinds = kinds
	_tank = int(kinds.get("TANK", -1))
	_carrier = int(kinds.get("APC", -1))
	_sam = int(kinds.get("SAM", -1))
	_artillery = int(kinds.get("ARTILLERY", -1))
	_grad = int(kinds.get("GRAD", -1))
	_faction_script = load("res://scripts/core/faction.gd") as Script
	_cards = load("res://scripts/logistics/squad_cards.gd") as Script
	_ai_supply = load("res://scripts/logistics/ai_supply.gd") as Script
	_start_base = load("res://scripts/logistics/start_base.gd") as Script
	_three_sides = load("res://scripts/modes/three_sides.gd") as Script
	_men_cap = load("res://scripts/logistics/men_cap.gd") as Script
	_supply_script = load("res://scripts/logistics/supply_net.gd") as Script
	_smoke_script = load("res://scripts/weapons/mortar_smoke.gd") as Script
	_grad_round = load("res://scripts/weapons/grad_rocket.gd") as Script
	_heavy_round = load("res://scripts/weapons/heavy_artillery_shell.gd") as Script


func attach(session: Node, owner: bool) -> void:
	detach()
	_session = session
	_owner = owner
	var handlers: Dictionary = session.get("handlers")
	var native_messages: Dictionary = _network.get_script_constant_map().get("Msg", {})
	_packet_ok = not native_messages.values().has(COUNTDOWN_PACKET) and not handlers.has(COUNTDOWN_PACKET)
	if _packet_ok:
		if owner:
			session.connect("client_live", _send_countdown)
		else:
			handlers[COUNTDOWN_PACKET] = _receive_countdown
	if owner:
		if not native_messages.values().has(SMOKE_PACKET) and not handlers.has(SMOKE_PACKET):
			handlers[SMOKE_PACKET] = _receive_smoke
		_offer = session.get("describe_match")
		if _offer.is_valid():
			session.set("describe_match", _describe)
	else:
		session.connect("match_offered", _read_offer)
	set_physics_process(true)


func set_grace(seconds: int) -> void:
	_seconds = clampi(seconds, 0, 1800)
	if _round_clock < 0.0:
		_remaining = _seconds


func set_unit_cap(amount: int) -> void:
	if _previous_cap < 0:
		_previous_cap = int(_men_cap.call(&"limit"))
	_unit_cap = clampi(amount, LobbyState.MIN_UNIT_CAP, LobbyState.MAX_UNIT_CAP)
	set_unit_cap_override(0)


func set_unit_cap_override(amount: int) -> void:
	var cap := amount if amount > 0 else _unit_cap
	if _previous_cap >= 0 and _active_cap != cap:
		_active_cap = cap
		_men_cap.call(&"set_limit", cap)


func release_unit_cap() -> void:
	if is_instance_valid(_seat_count_supply):
		_seat_count_supply.remove_meta(SEAT_COUNT)
		_seat_count_supply.remove_meta(DELIVERY_LIMIT)
		_seat_count_supply.remove_meta(FIRE_CAP)
	_seat_count_supply = null
	if _previous_cap >= 0:
		_men_cap.call(&"set_limit", _previous_cap)
	_previous_cap = -1
	_active_cap = -1


func _bind_seat_count(game: Node) -> void:
	if _previous_cap < 0 or not game.has_method(&"net_build_match") or game.get("cfg") == null or game.get("cfg").get("backdrop"):
		return
	var supply := game.get("supply") as Node
	if is_instance_valid(supply) and supply != _seat_count_supply:
		if is_instance_valid(_seat_count_supply):
			_seat_count_supply.remove_meta(SEAT_COUNT)
			_seat_count_supply.remove_meta(DELIVERY_LIMIT)
			_seat_count_supply.remove_meta(FIRE_CAP)
		_seat_count_supply = supply
		supply.set_meta(SEAT_COUNT, _seat_population)
		_delivery_history.clear()
		if _owner:
			supply.set_meta(DELIVERY_LIMIT, _limit_delivery)
			if not _fire_caps.is_empty():
				supply.set_meta(FIRE_CAP, _fire_at_cap)


func set_fire_rules(rules: PackedInt32Array) -> void:
	_fire_caps.clear()
	_scout_enabled = false
	if rules.size() != LobbyState.RULE_COUNT:
		return
	if rules[LobbyState.FIRE_CAP_RULE] != 0:
		_fire_caps = rules.slice(LobbyState.GUN_CAP_RULE, LobbyState.MISSILE_CAP_RULE + 1)
	_scout_enabled = rules[LobbyState.SCOUT_RULE] != 0
	_allied_ai = rules[LobbyState.ALLIED_AI_RULE]


func set_seat_ai_prefs(prefs: Dictionary) -> void:
	_seat_ai_prefs = prefs.duplicate(true)


func _seat_aggr(team: int, force: int) -> int:
	var rec: Dictionary = _seat_ai_prefs.get(Vector2i(team, force), {})
	return clampi(int(rec.get("aggr", _allied_ai)), 0, 2)


func _seat_veh_blocked(game: Node, team: int, force: int) -> bool:
	var rec: Dictionary = _seat_ai_prefs.get(Vector2i(team, force), {})
	if rec.has("no_veh"):
		return bool(rec["no_veh"])
	var cb: Variant = game.get("cfg").get_meta(&"defilade_ai_vehicle_block", null)
	if cb is Callable and (cb as Callable).is_valid():
		return bool((cb as Callable).call(team, force))
	return false


func _fire_category(kind: int) -> int:
	if kind == _kinds.ARTILLERY:
		return 0
	if kind in [_kinds.GRAD, _kinds.BM13, _kinds.TOS]:
		return 1
	if kind == _kinds.SCUD:
		return 2
	return -1


func _fire_at_cap(team: int, trainer: int, kind: int) -> bool:
	if trainer != _factory or _fire_caps.is_empty() or not is_instance_valid(_seat_count_supply):
		return false
	var category := _fire_category(kind)
	if category < 0:
		return false
	var supply := _seat_count_supply
	var force := maxi(0, int(supply.call("force_of", team)))
	var held := 0
	for hull: Node in supply.get("game").get("vehicles"):
		if is_instance_valid(hull) and not hull.get("dead") and hull.get("team") == team \
				and maxi(0, int(hull.get("force"))) == force and _fire_category(int(hull.get("kind"))) == category:
			held += 1
	for site: Node in supply.get("facilities"):
		if not is_instance_valid(site) or site.get("team") != team or site.get("kind") != _factory or site.get("hp") <= 0:
			continue
		var queue: Array = site.get("queue")
		var buyers: PackedInt32Array = site.get("queue_force")
		for index in queue.size():
			var buyer := buyers[index] if index < buyers.size() and buyers[index] >= 0 else int(site.get("force"))
			if maxi(0, buyer) == force and _fire_category(int(queue[index])) == category:
				held += 1
	for pending: Dictionary in supply.get("_calls").get(team, []):
		if maxi(0, int(pending.get("force", 0))) == force and _fire_category(int(pending.get("kind", -1))) == category:
			held += 1
	return held >= _fire_caps[category]


func spawn_scouts(game: Node) -> void:
	if not _owner or not _scout_enabled:
		return
	var supply := game.get("supply") as Node
	if not is_instance_valid(supply) or supply.get_instance_id() == _scout_world:
		return
	_scout_world = supply.get_instance_id()
	var seats: Array = _session.get("side_forces")
	var ai: Array = _session.get("ai_forces")
	var sites: Dictionary = _start_base.get("sites")
	var taken: Array[Vector3] = []
	for hull: Node3D in game.get("vehicles"):
		if is_instance_valid(hull) and not hull.get("dead"):
			taken.append(hull.global_position)
	for team in seats.size():
		var forward: Vector3 = game.call("inward_of", team)
		for force in int(seats[team]):
			if int(ai[team]) & (1 << force):
				continue
			var home: Vector3 = sites.get(Vector2i(team, force), game.call("_home", team))
			var free: Vector3 = game.call("_free_vehicle_spot", home + forward * (12.0 + force * 3.0), taken)
			if not free.is_finite():
				continue
			var jeep := _vehicle.new() as Node3D
			jeep.name = "ScoutJeep_%d_%d" % [team, force]
			jeep.set("variant", SCOUT_VARIANT)
			game.add_child(jeep)
			jeep.call("setup", game, int(_kinds.JEEP), team, free, forward)
			jeep.set("force", force)
			jeep.set("player", true)
			(game.get("vehicles") as Array).append(jeep)
			taken.append(free)


func set_economy(base_spacing: int, supply_limit: int) -> void:
	_base_spacing_percent = clampi(base_spacing, LobbyState.BASE_SPACING_MIN, LobbyState.BASE_SPACING_MAX)
	_supply_limit = supply_limit if supply_limit in LobbyState.SUPPLY_LIMITS else LobbyState.SUPPLY_LIMIT_DEFAULT
	_supply_script.set_meta(BASE_SPACING, _base_spacing_percent / 100.0)


func release_economy() -> void:
	if _supply_script != null:
		_supply_script.remove_meta(BASE_SPACING)
	_delivery_history.clear()


func _limit_delivery(base: Node, amount: float, now: float) -> float:
	var team := int(base.get("team"))
	var owner := int(base.get("force"))
	var human: Array = _session.get("human_sides")
	var ai: Array = _session.get("ai_forces")
	if (_ai_supply != null and owner >= 0 and team >= 0 and team < mini(human.size(), ai.size())
			and (int(ai[team]) & (1 << owner)) != 0):
		var rec: Dictionary = _seat_ai_prefs.get(Vector2i(team, owner), {})
		if human[team]:
			var pct: float = float(rec.get("supply", _ai_supply.call(&"of", _seat_count_supply.get("cfg"))))
			amount *= pct / 100.0
		elif rec.has("supply"):
			var team_pct: float = maxf(float(_ai_supply.call(&"of", _seat_count_supply.get("cfg"))), 1.0)
			amount *= float(rec["supply"]) / team_pct
	if _supply_limit <= 0 or amount <= 0.0:
		return amount
	var force_count := maxi(1, int(_seat_count_supply.call(&"forces_of", team)))
	var first := clampi(owner, 0, force_count - 1)
	var last := first + 1 if owner >= 0 else force_count
	var share := amount / float(last - first)
	var ledgers: Array[Array] = []
	for seat in range(first, last):
		var key := Vector2i(team, seat)
		var history: Array = _delivery_history.get(key, [])
		while not history.is_empty() and float(history[0].x) <= now - 60.0:
			history.pop_front()
		var used := 0.0
		for delivery: Vector2 in history:
			used += delivery.y
		share = minf(share, maxf(0.0, _supply_limit - used))
		_delivery_history[key] = history
		ledgers.append(history)
	if share > 0.0:
		for history: Array in ledgers:
			history.append(Vector2(now, share))
	return share * float(last - first)


func _seat_population(team: int) -> int:
	var supply := _seat_count_supply
	if not is_instance_valid(supply):
		return 0
	if int(supply.call(&"forces_of", team)) <= 1:
		return int(_men_cap.call(&"_count", supply, team))
	var game := supply.get("game") as Node
	if not is_instance_valid(game):
		return 0
	var force := int(supply.call(&"force_of", team))
	var total := 0
	for soldier: Node in game.get("soldiers"):
		if (is_instance_valid(soldier) and soldier.get("team") == team and soldier.get("force") == force
				and not soldier.get("dead") and not soldier.get("cuffed")):
			total += 1
	for squad: Node in game.get("squads"):
		if (is_instance_valid(squad) and squad.get("team") == team and squad.has_meta(&"mech_owed")
				and int((supply.get_script() as Script).call(&"squad_force", squad)) == force):
			total += (squad.get_meta(&"mech_owed") as Array).size()
	var facilities: Array = supply.get("facilities").duplicate()
	var quarters: Variant = supply.get("quarters")
	var base: Node = quarters.get(team) if quarters is Dictionary else null
	if quarters is Array and team >= 0 and team < quarters.size():
		base = quarters[team]
	if is_instance_valid(base) and not facilities.has(base):
		facilities.append(base)
	for facility: Node in facilities:
		if not is_instance_valid(facility) or facility.get("team") != team or float(facility.get("hp")) <= 0.0:
			continue
		var queue: Array = facility.get("queue")
		var owners: Variant = facility.get("queue_force")
		for index in queue.size():
			var buyer := int(owners[index]) if owners != null and index < owners.size() else -1
			if buyer < 0:
				buyer = int(facility.get("force"))
			if buyer == force:
				total += int(_men_cap.call(&"soldiers_of", int(facility.get("kind")), int(queue[index])))
	return total


func solo_tools_available() -> bool:
	return _owner and is_instance_valid(_session) and int(_session.get("stage")) == _live_stage \
		and (_session.get("clients") as Dictionary).is_empty()


func grace_state() -> Vector2i:
	return Vector2i(_seconds, _remaining)


func set_countdown_visible(show_countdown: bool) -> void:
	_show_countdown = show_countdown


func strengthen_starting_bases(game: Node) -> void:
	if not _owner or _start_base == null or not is_instance_valid(game):
		return
	var supply := game.get("supply") as Node
	var sites: Dictionary = _start_base.get("sites")
	if not is_instance_valid(supply) or sites.is_empty():
		return
	for base: Node3D in supply.get("fobs"):
		if not is_instance_valid(base) or not base.get("built") or base.get("post") or base.get("hp") <= 0.0:
			continue
		var team := int(base.get("team"))
		for key: Vector2i in sites:
			var site: Vector3 = sites[key]
			if key.x == team and Vector2(site.x, site.z).distance_to(Vector2(base.position.x, base.position.z)) < 0.5:
				# Native FOB_STATE replicates the full HP to peers.
				base.set("hp", float(base.get("hp")) * HOME_HEALTH_MULTIPLIER)
				break


func _describe() -> Dictionary:
	var offer: Dictionary = _offer.call()
	if not offer.is_empty():
		offer[GRACE_KEY] = _seconds
		offer[UNIT_CAP_KEY] = _unit_cap
		offer[BASE_SPACING] = _base_spacing_percent
		offer[SUPPLY_LIMIT_KEY] = _supply_limit
	return offer


func _read_offer(offer: Dictionary) -> void:
	var cap: Variant = offer.get(UNIT_CAP_KEY, LobbyState.DEFAULT_UNIT_CAP)
	if cap is int or (cap is float and is_finite(cap)):
		set_unit_cap(int(cap))
	set_economy(int(offer.get(BASE_SPACING, LobbyState.BASE_SPACING_DEFAULT)),
		int(offer.get(SUPPLY_LIMIT_KEY, LobbyState.SUPPLY_LIMIT_DEFAULT)))
	var value: Variant = offer.get(GRACE_KEY)
	if value is int or (value is float and is_finite(value)):
		set_grace(int(value))
		_remaining = _seconds


func _send_countdown(peer: int) -> void:
	if not _packet_ok:
		return
	var packet: StreamPeerBuffer = _network.call("packet", COUNTDOWN_PACKET)
	packet.put_u8(PACKET_VERSION)
	packet.put_u16(_remaining)
	_session.call("send", packet, peer)


func _receive_countdown(peer: int, packet: StreamPeerBuffer) -> void:
	if peer == 1 and packet.get_available_bytes() == 3 and packet.get_u8() == PACKET_VERSION:
		_remaining = clampi(packet.get_u16(), 0, 1800)


func detach() -> void:
	_release_host_exit()
	_bind_smoke(null)
	release_unit_cap()
	release_economy()
	if is_instance_valid(_session):
		var handlers: Dictionary = _session.get("handlers")
		if handlers.get(COUNTDOWN_PACKET) == _receive_countdown:
			handlers.erase(COUNTDOWN_PACKET)
		if handlers.get(SMOKE_PACKET) == _receive_smoke:
			handlers.erase(SMOKE_PACKET)
		if _session.is_connected("client_live", _send_countdown):
			_session.disconnect("client_live", _send_countdown)
		if _owner and _offer.is_valid() and _session.get("describe_match") == _describe:
			_session.set("describe_match", _offer)
		elif _session.is_connected("match_offered", _read_offer):
			_session.disconnect("match_offered", _read_offer)
	_release()
	_session = null
	_offer = Callable()
	_seconds = 0
	_packet_ok = false
	_round_clock = -1.0
	_last_sent = -1
	_remaining = 0
	_show_countdown = true
	_next_ai_update = 0
	_fire_caps.clear()
	_scout_enabled = false
	_scout_world = 0
	_infantry_orders.clear()
	_unit_commit.clear()
	_arty_next.clear()
	_vehicle_cycle.clear()
	_expand_next.clear()
	_seat_ai_prefs.clear()
	_count.hide()
	set_physics_process(false)


func _physics_process(_delta: float) -> void:
	var game := get_tree().current_scene
	if is_instance_valid(game):
		_bind_seat_count(game)
	if not is_instance_valid(_session) or int(_session.get("stage")) != _live_stage:
		_bind_smoke(null)
		_count.hide()
		return
	if game == null or not game.has_method("net_build_match"):
		return
	var supply: Node = game.get("supply")
	var config: Object = game.get("cfg")
	if not is_instance_valid(supply) or config == null or config.get("backdrop") or game.get("match_over"):
		_bind_smoke(null)
		_release_host_exit()
		_release()
		_count.hide()
		return
	_keep_host_spectating(game)
	_bind_smoke(game)
	if not _smoke_aim:
		_smoke_button.visible = not _selected_smoke(game).is_empty()
	var conquest: Object = supply.get("rts_conquest")
	var elapsed := float(conquest.get("_clock")) if is_instance_valid(conquest) else float(game.get("sim_time"))
	if _owner:
		if _round_clock < 0.0 and _clients_live():
			_round_clock = elapsed
		var round_elapsed := maxf(0.0, elapsed - _round_clock) if _round_clock >= 0.0 else 0.0
		_remaining = maxi(0, ceili(float(_seconds) - round_elapsed))
		if _remaining != _last_sent:
			_last_sent = _remaining
			_send_countdown(0)
	elif not _packet_ok:
		_remaining = maxi(0, ceili(float(_seconds) - float(game.get("sim_time"))))
	var remaining := _remaining
	_count.visible = remaining > 0 and _show_countdown
	_count.text = "备战倒计时 %d:%02d" % [remaining / 60, remaining % 60]
	if not _owner or get_tree().paused:
		return
	var commander: Node = game.get("rts_commander")
	if not is_instance_valid(commander):
		return
	if remaining > 0 and _commander != commander:
		_commander = commander
		_restore_processing = commander.is_physics_processing()
		commander.set_physics_process(false)
	elif remaining == 0 and _commander != null:
		_release()
	var now := Time.get_ticks_msec()
	if now >= _next_ai_update:
		_next_ai_update = now + [2200, 1500, 1050][_allied_ai]
		_update_ai(game, supply, commander, remaining > 0)


func _bind_smoke(game: Node) -> void:
	if game == _smoke_world:
		return
	if is_instance_valid(_smoke_world) and _smoke_world.child_entered_tree.is_connected(_smoke_child):
		_smoke_world.child_entered_tree.disconnect(_smoke_child)
	_smoke_world = game
	_cancel_smoke()
	_smoke_button.hide()
	if _owner and game != null and _smoke_script != null:
		game.child_entered_tree.connect(_smoke_child)


func _selected_smoke(game: Node) -> Array[Node3D]:
	var eligible: Array[Node3D] = []
	var command := game.get("command") as Node
	if not is_instance_valid(command) or _smoke_script == null or command.get("out_watching"):
		return eligible
	for hull: Node3D in command.get("selected_vehicles"):
		if is_instance_valid(hull) and _can_smoke(hull) \
				and hull.get("team") == game.get("player_team") and hull.get("force") == game.get("player_force"):
			eligible.append(hull)
	return eligible


func _can_smoke(hull: Node3D) -> bool:
	return not hull.get("dead") and int(hull.get("kind")) in [_kinds.ARTILLERY, _kinds.GRAD] \
		and is_instance_valid(hull.get("launcher"))


func _aim_smoke() -> void:
	if _smoke_aim:
		_cancel_smoke()
	elif is_instance_valid(_smoke_world) and not _selected_smoke(_smoke_world).is_empty():
		_smoke_aim = true
		_smoke_button.text = "左键指定烟幕 · Esc 取消"
		set_process_input(true)


func _cancel_smoke() -> void:
	_smoke_aim = false
	set_process_input(false)
	_smoke_button.text = "烟幕射击"


func _input(event: InputEvent) -> void:
	if not _smoke_aim or not is_instance_valid(_smoke_world):
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_cancel_smoke()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var hovered := get_viewport().gui_get_hovered_control()
		if hovered != null and hovered.mouse_filter == Control.MOUSE_FILTER_STOP:
			return
		get_viewport().set_input_as_handled()
		var command: Node = _smoke_world.get("command")
		if not is_instance_valid(command):
			_cancel_smoke()
			return
		var at: Vector3 = command.call("_ground_under_mouse")
		if not at.is_finite():
			return
		var sent := false
		for hull: Node3D in _selected_smoke(_smoke_world).slice(0, 8):
			sent = _send_smoke(hull, at) or sent
		_cancel_smoke()
		if not sent:
			_smoke_button.text = "烟幕目标不可用"


func _send_smoke(hull: Node3D, at: Vector3) -> bool:
	if _owner:
		return _order_smoke(hull, at)
	var net_game: Node = _smoke_world.get("net_game")
	var id := int(net_game.call("id_of", hull))
	if id <= 0:
		return false
	var packet: StreamPeerBuffer = _network.call("packet", SMOKE_PACKET)
	packet.put_u32(id)
	packet.put_float(at.x)
	packet.put_float(at.y)
	packet.put_float(at.z)
	_session.call("send", packet, 1)
	return true


func _receive_smoke(peer: int, packet: StreamPeerBuffer) -> void:
	if not _owner or not is_instance_valid(_smoke_world) or packet.get_available_bytes() != 16:
		return
	var client: Dictionary = _session.get("clients").get(peer, {})
	if int(client.get("stage", -1)) != _live_stage:
		return
	var net_game: Node = _smoke_world.get("net_game")
	var hull := net_game.call("obj", packet.get_u32()) as Node3D
	if not is_instance_valid(hull) or hull.get_script() != _vehicle \
			or hull.get("team") != client.get("team") or hull.get("force") != client.get("force"):
		return
	var at := Vector3(packet.get_float(), packet.get_float(), packet.get_float())
	_order_smoke(hull, at)


func _order_smoke(hull: Node3D, at: Vector3) -> bool:
	if not _can_smoke(hull) or not at.is_finite() or _three_sides.call("is_out", int(hull.get("team"))):
		return false
	var half := float(_smoke_world.get("arena").get("half"))
	if absf(at.x) > half or absf(at.z) > half or absf(at.y) > 100.0:
		return false
	var launcher: Node = hull.get("launcher")
	if launcher.call("busy") or not launcher.call("fire_mission", at, float(launcher.call("min_sheaf")), 3, false):
		return false
	if launcher.get_script().resource_path.get_file() == "howitzer_launcher.gd":
		launcher.set("fuze_air", false)
	launcher.set_meta(SMOKE_MISSION, int(launcher.get("missions")))
	return true


func _smoke_child(child: Node) -> void:
	if child is Node3D and child.get_script() in [_grad_round, _heavy_round]:
		_mark_smoke_round.call_deferred(child.get_instance_id())


func _mark_smoke_round(round_id: int) -> void:
	var round := instance_from_id(round_id) as Node
	if not is_instance_valid(round) or round.get_parent() != _smoke_world or round.get("net_cosmetic"):
		return
	var hull := round.get("shooter") as Node
	if not is_instance_valid(hull) or hull.get_script() != _vehicle:
		return
	var launcher := hull.get("launcher") as Node
	if is_instance_valid(launcher) and launcher.get_meta(SMOKE_MISSION, -1) == int(launcher.get("missions")):
		round.set_meta(SMOKE_IMPACT, _smoke_impact)


func _smoke_impact(round: Node, at: Vector3) -> bool:
	if is_instance_valid(_smoke_world) and round.get_parent() == _smoke_world:
		_smoke_script.call("burst", _smoke_world, at, int(round.get("team")), 0)
	return true


func _keep_host_spectating(game: Node) -> void:
	if not _owner or (_session.get("clients") as Dictionary).is_empty() \
			or not _three_sides.call("is_out", int(game.get("player_team"))):
		_release_host_exit()
		return
	var menu := game.get("pause_menu") as Node
	if not is_instance_valid(menu) or menu == _host_pause_menu:
		return
	var quit := Callable(game, &"_quit_to_tester_menu")
	if menu.is_connected("quit_pressed", quit):
		menu.disconnect("quit_pressed", quit)
		menu.connect("quit_pressed", _keep_battle_open)
		_host_pause_menu = menu
		_host_notice.show()


func _keep_battle_open() -> void:
	if is_instance_valid(_host_pause_menu):
		_host_pause_menu.call("close")


func _release_host_exit() -> void:
	if is_instance_valid(_host_pause_menu):
		var game := _host_pause_menu.get_parent()
		var quit := Callable(game, &"_quit_to_tester_menu")
		if _host_pause_menu.is_connected("quit_pressed", _keep_battle_open):
			_host_pause_menu.disconnect("quit_pressed", _keep_battle_open)
		if is_instance_valid(game) and not _host_pause_menu.is_connected("quit_pressed", quit):
			_host_pause_menu.connect("quit_pressed", quit)
	_host_pause_menu = null
	_host_notice.hide()


func _clients_live() -> bool:
	var clients: Dictionary = _session.get("clients")
	for client: Dictionary in clients.values():
		if int(client.get("stage", -1)) != _live_stage:
			return false
	return true


func _release() -> void:
	if is_instance_valid(_commander) and _restore_processing:
		_commander.set_physics_process(true)
	_commander = null
	_restore_processing = false
	for record: Array in _squads.values():
		var squad: Object = record[0].get_ref()
		if is_instance_valid(squad) and record[1] is Vector3 and record[1].is_finite():
			squad.call("order_move", record[1])
	_squads.clear()


func _update_ai(game: Node, supply: Node, commander: Node, preparing: bool) -> void:
	var computers: Array = _session.get("ai_forces")
	var human: Array = _session.get("human_sides")
	var counts: Array = _session.get("side_forces")
	for team in range(mini(computers.size(), human.size())):
		if _three_sides.call("is_out", team):
			continue
		if not preparing and not human[team]:
			continue # 全 AI 阵营由原版指挥官运行。
		var covered := {}
		for force in range(int(counts[team])):
			if (int(computers[team]) & (1 << force)) == 0:
				continue
			var squads := _seat_squads(game, team, force)
			if preparing:
				for squad: Node in squads:
					var id := squad.get_instance_id()
					if not _squads.has(id):
						_squads[id] = [weakref(squad), squad.get("objective"), squad.call("centre")]
					squad.call("order_move", _squads[id][2])
			else:
				_manage_ai_seat(game, supply, commander, team, force, squads, covered)


func _seat_squads(game: Node, team: int, force: int) -> Array[Node]:
	var squads: Array[Node] = []
	for squad in game.get("squads"):
		if not is_instance_valid(squad) or squad.get("team") != team:
			continue
		var alive: Array = squad.call("alive")
		if not alive.is_empty() and alive.all(func(brain):
			return is_instance_valid(brain) and is_instance_valid(brain.get("body")) and brain.get("body").get("force") == force):
			squads.append(squad)
	return squads


func _manage_ai_seat(game: Node, supply: Node, commander: Node, team: int, force: int,
		squads: Array[Node], covered: Dictionary) -> void:
	var armour: Array[Node3D] = []
	var aa_count := 0
	var arty_count := 0
	var tank_count := 0
	var aa_kinds: Array[int] = [_sam, int(_kinds.get("GEPARD", -1)), int(_kinds.get("SHILKA", -1))]
	var arty_kinds: Array[int] = [_artillery, _grad, int(_kinds.get("BM13", -1)), int(_kinds.get("TOS", -1)), int(_kinds.get("SCUD", -1))]
	var tank_kinds: Array[int] = [_tank, int(_kinds.get("T90", -1)), int(_kinds.get("T72", -1)),
		int(_kinds.get("ABRAMS", -1)), int(_kinds.get("LEOPARD", -1))]
	for hull: Node3D in game.get("vehicles"):
		if (is_instance_valid(hull) and hull.get("team") == team and hull.get("force") == force
				and not hull.get("dead") and not hull.call("is_logistics") and hull.get("heli") == null):
			armour.append(hull)
			var hk := int(hull.get("kind"))
			if hull.get("aad") != null or (hk >= 0 and hk in aa_kinds):
				aa_count += 1
			elif hull.get("launcher") != null or (hk >= 0 and hk in arty_kinds):
				arty_count += 1
			elif hk >= 0 and hk in tank_kinds:
				tank_count += 1
	var bases: Array[Node3D] = []
	var unbuilt_bases: Array[Node3D] = []
	var base: Node3D
	var barracks: Node3D
	var factory: Node3D
	var research: Node3D
	for node: Node3D in supply.get("fobs"):
		if not _owns(node, team, force):
			continue
		if node.get("built"):
			if supply.call("is_live", node):
				bases.append(node)
				if base == null:
					base = node
		else:
			unbuilt_bases.append(node)
	for node: Node3D in supply.get("facilities"):
		if not _owns(node, team, force):
			continue
		var fkind := int(node.get("kind"))
		if fkind == _barracks:
			barracks = node
		elif fkind == _factory:
			factory = node
		elif fkind == _research:
			research = node

	var enemies := _scan_enemies(game, supply, team)
	var enemy_air := _enemy_has_air(game, team)
	var supply_script := supply.get_script() as Script
	var previous := int(supply_script.get("ordering_force"))
	supply_script.set("ordering_force", force)
	var veh_blocked: bool = _seat_veh_blocked(game, team, force)
	var aggr: int = _seat_aggr(team, force)
	if base != null:
		# 1) Buy ALL available supply trucks on every live base so economy booms immediately!
		for b: Node3D in bases:
			if commander.call("road_hot", team, b):
				continue
			if str(supply.call("truck_error", team, b)) == "":
				supply.call("buy_truck", team, b)
		# 2) Build Barracks first
		if barracks == null:
			barracks = _place_shed(game, supply, commander, bases, team, _barracks)
		# 3) Expand to 2nd FOB early (cheaper than Factory and doubles supply + manpower income!)
		var base_targets: Array[int] = [2, 3, 3]
		var base_target: int = base_targets[aggr]
		var total_bases := bases.size() + unbuilt_bases.size()
		if total_bases < 2 and unbuilt_bases.is_empty() and barracks != null and squads.size() >= 1:
			var f2 := _expand_allied_fob(game, supply, bases, team, force)
			if f2 != null:
				unbuilt_bases.append(f2)
				total_bases += 1
		# 4) Build Factory & Research Lab (unlocks all high-tier tanks, IFVs, SAMs, artillery!)
		if not veh_blocked and barracks != null and factory == null and squads.size() >= 1:
			factory = _place_shed(game, supply, commander, bases, team, _factory)
		if not veh_blocked and _research >= 0 and research == null and barracks != null \
				and not bool(supply.call("tech_open", team)):
			research = _place_shed(game, supply, commander, bases, team, _research)
		# 5) Expand to 3rd FOB once Factory is placed
		if total_bases < base_target and unbuilt_bases.is_empty() and factory != null and squads.size() >= 2:
			var f3 := _expand_allied_fob(game, supply, bases, team, force)
			if f3 != null:
				unbuilt_bases.append(f3)
	# Also count vehicles already queued in this seat's factory so we never over-produce AA or artillery!
	var queued_armour := 0
	if is_instance_valid(factory):
		var fq: Variant = factory.get("queue")
		if fq is Array:
			for qk in (fq as Array):
				var kind_i := int(qk)
				queued_armour += 1
				if kind_i >= 0 and kind_i in aa_kinds:
					aa_count += 1
				elif kind_i >= 0 and kind_i in arty_kinds:
					arty_count += 1
				elif kind_i >= 0 and kind_i in tank_kinds:
					tank_count += 1
	var soldiers := 0
	for squad: Node in squads:
		soldiers += (squad.call("alive") as Array).size()
	_train_allied(game, supply, commander, team, force, base, barracks, factory,
		squads.size(), soldiers, armour.size() + queued_armour, tank_count, aa_count, arty_count, enemy_air)
	supply_script.set("ordering_force", previous)

	var construction: Node3D
	var build_queue: Array[Node3D] = []
	build_queue.append_array(unbuilt_bases)
	build_queue.append_array([barracks, factory, research])
	for site: Node3D in build_queue:
		if is_instance_valid(site) and not site.get("built"):
			construction = site
			break
	if construction != null and not squads.is_empty():
		_assign_builders(game, construction, squads)

	_command_allied_forces(game, supply, team, aggr, base, squads, armour, enemies, covered)


static func _owns(node: Node, team: int, force: int) -> bool:
	return is_instance_valid(node) and node.get("team") == team and node.get("force") == force and float(node.get("hp")) > 0.0


func _assign_builders(game: Node, construction: Node3D, squads: Array[Node]) -> void:
	var trench: Node = game.get("trench")
	var work := construction.global_position
	if trench != null:
		var cell: Variant = construction.get("site_cell")
		if cell != null and cell is Vector2i:
			var cp: Vector3 = trench.call("centre_of", cell)
			if cp.is_finite():
				work = cp
	var index := 0
	var nearest := INF
	for i in squads.size():
		var distance: float = work.distance_squared_to(squads[i].call("centre"))
		if distance < nearest:
			nearest = distance
			index = i
	var workers: Node = squads.pop_at(index)
	workers.set("player", false)
	for brain: Node in workers.call("alive"):
		if not brain.get("build_ordered") or brain.get("build_job_at") != work:
			brain.call("order_build_at", work)


func _scan_enemies(game: Node, supply: Node, team: int) -> Array[Dictionary]:
	var anchors: Array[Vector3] = []
	for s: Node3D in game.get("soldiers"):
		if is_instance_valid(s) and not s.get("dead") and s.get("team") == team:
			anchors.append(s.global_position)
	for v: Node3D in game.get("vehicles"):
		if is_instance_valid(v) and not v.get("dead") and v.get("team") == team:
			anchors.append(v.global_position)
	for f: Node3D in supply.get("fobs"):
		if is_instance_valid(f) and float(f.get("hp")) > 0.0 and f.get("team") == team:
			anchors.append(f.global_position)
	var out: Array[Dictionary] = []
	if anchors.is_empty():
		return out
	# Sample anchors stride to keep scan fast in huge battles
	var stride := maxi(1, anchors.size() / 40)
	for v: Node3D in game.get("vehicles"):
		if not is_instance_valid(v) or v.get("dead") or v.get("team") == team or v.get("heli") != null:
			continue
		var pos := v.global_position
		if _near_any(pos, anchors, stride, 250.0):
			out.append({"pos": pos, "armour": not v.call("is_logistics"), "weight": 3.0 if not v.call("is_logistics") else 1.5})
	var sol_stride := maxi(1, (game.get("soldiers") as Array).size() / 80)
	var sols: Array = game.get("soldiers")
	var si := 0
	while si < sols.size():
		var s := sols[si] as Node3D
		si += sol_stride
		if not is_instance_valid(s) or s.get("dead") or s.get("downed") or s.get("team") == team:
			continue
		var pos := s.global_position
		if _near_any(pos, anchors, stride, 210.0):
			out.append({"pos": pos, "armour": false, "weight": 1.0})
	return out


static func _near_any(pos: Vector3, anchors: Array[Vector3], stride: int, radius: float) -> bool:
	var r2 := radius * radius
	var i := 0
	while i < anchors.size():
		if pos.distance_squared_to(anchors[i]) <= r2:
			return true
		i += stride
	return false


static func _enemy_has_air(game: Node, team: int) -> bool:
	for v: Node3D in game.get("vehicles"):
		if is_instance_valid(v) and not v.get("dead") and v.get("team") != team and v.get("heli") != null:
			return true
	return false


func _nearest_enemy(origin: Vector3, enemies: Array[Dictionary], max_range: float, prefer_armour: bool = false) -> Dictionary:
	var best: Dictionary = {}
	var best_score := INF
	for e: Dictionary in enemies:
		var d: float = origin.distance_to(e["pos"])
		if d > max_range:
			continue
		var score := d - (28.0 if (prefer_armour and bool(e["armour"])) else 0.0)
		if score < best_score:
			best_score = score
			best = e
	return best


func _threatened_base(supply: Node, team: int, enemies: Array[Dictionary]) -> Vector3:
	for f: Node3D in supply.get("fobs"):
		if not is_instance_valid(f) or f.get("team") != team or not f.get("built") or float(f.get("hp")) <= 0.0:
			continue
		for e: Dictionary in enemies:
			if (e["pos"] as Vector3).distance_to(f.global_position) < 95.0:
				return e["pos"]
	return Vector3.INF


func _clamp_arena(game: Node, p: Vector3) -> Vector3:
	var arena: Object = game.get("arena")
	if arena == null:
		return p
	var lim_x := maxf(float(arena.get("half")) - 14.0, 20.0)
	var cor_z := CentralCity.corridor_half_z_of(game.get("cfg"))
	var lim_z := maxf(cor_z - 12.0, 20.0) if cor_z > 0.0 else lim_x
	return Vector3(clampf(p.x, -lim_x, lim_x), p.y, clampf(p.z, -lim_z, lim_z))


func _command_allied_forces(game: Node, supply: Node, team: int, aggr: int, base: Node3D,
		squads: Array[Node], armour: Array[Node3D], enemies: Array[Dictionary], covered: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	# Prune stale/freed instance IDs from commit & artillery timers to keep dictionaries bounded
	if _unit_commit.size() > 160:
		for key_id in _unit_commit.keys():
			if not is_instance_valid(instance_from_id(int(key_id))):
				_unit_commit.erase(key_id)
	if _arty_next.size() > 64:
		for key_id in _arty_next.keys():
			if not is_instance_valid(instance_from_id(int(key_id))):
				_arty_next.erase(key_id)
	var base_threat := _threatened_base(supply, team, enemies)
	var home_pos: Vector3 = base.global_position if is_instance_valid(base) else (game.call("_home", team) as Vector3)
	var front_armour_goals: Array[Vector3] = []

	# 1) Split vehicles by role and command frontline tanks/IFVs FIRST so AA & infantry coordinate with them
	var combat_hulls: Array[Node3D] = []
	var aa_hulls: Array[Node3D] = []
	var arty_hulls: Array[Node3D] = []
	for hull: Node3D in armour:
		hull.set("player", false)
		if hull.call("factory_departing"):
			continue
		if hull.get("launcher") != null:
			arty_hulls.append(hull)
		elif hull.get("aad") != null:
			aa_hulls.append(hull)
		else:
			combat_hulls.append(hull)

	for hull: Node3D in combat_hulls:
		var hid := hull.get_instance_id()
		var pos := hull.global_position
		var max_hp := float(hull.call("max_hp")) if hull.has_method("max_hp") else 100.0
		var damaged: bool = (max_hp > 0.0 and float(hull.get("hp")) < max_hp * 0.38) \
			or (hull.has_method("gear_damaged") and bool(hull.call("gear_damaged")))

		# Damaged vehicles retreat toward home base to survive and get repaired
		if damaged and home_pos.is_finite():
			var retreat := _clamp_arena(game, home_pos + (pos - home_pos).normalized() * 18.0)
			if pos.distance_to(retreat) > 22.0 and (not hull.call("has_orders") or (hull.call("order_point") as Vector3).distance_to(retreat) > 24.0):
				hull.call("order_to", retreat)
			_unit_commit[hid] = {"goal": retreat, "until": now + 6000, "mode": "retreat"}
			continue

		# Combat tanks & IFVs: standoff engagement, kiting close AT threats, and fire-support overwatch
		var foe := _nearest_enemy(pos, enemies, 170.0, true)
		if not foe.is_empty():
			var epos: Vector3 = foe["pos"]
			var edist := pos.distance_to(epos)
			var away := pos - epos
			away.y = 0.0
			away = away.normalized() if away.length_squared() > 0.5 else (home_pos - pos).normalized()
			if edist < 44.0:
				var kite := _clamp_arena(game, epos + away * 88.0)
				hull.call("order_to", kite)
				_unit_commit[hid] = {"goal": kite, "until": now + 4500, "mode": "kite"}
				front_armour_goals.append(epos)
				continue
			elif edist <= 135.0:
				var hold_pt := _clamp_arena(game, epos + away * clampf(edist, 78.0, 105.0))
				if hull.call("has_orders") and (hull.call("order_point") as Vector3).distance_to(epos) < 50.0:
					hull.call("order_to", hold_pt)
				front_armour_goals.append(epos)
				covered[epos] = int(covered.get(epos, 0)) + 1
				continue

		# Objective push with sticky commitment (prevents ping-ponging)
		var goal := Vector3.INF
		var rec: Dictionary = _unit_commit.get(hid, {})
		if base_threat.is_finite():
			goal = base_threat
		elif not rec.is_empty() and now < int(rec.get("until", 0)) and _goal_still_relevant(supply, team, rec["goal"]):
			goal = rec["goal"]
		else:
			goal = _objective(supply, team, pos, covered, aggr)
			if goal.is_finite():
				_unit_commit[hid] = {"goal": goal, "until": now + AI_COMMIT_MS, "mode": "push"}
		if goal.is_finite():
			var side_back := home_pos - goal
			side_back.y = 0.0
			side_back = side_back.normalized() if side_back.length_squared() > 1.0 else Vector3.ZERO
			var stand := _clamp_arena(game, goal + side_back * 24.0)
			if pos.distance_to(stand) > 22.0 and (not hull.call("has_orders") or (hull.call("order_point") as Vector3).distance_to(stand) > 28.0):
				hull.call("order_to", stand)
			front_armour_goals.append(goal)
			covered[goal] = int(covered.get(goal, 0)) + 1

	# 1b) Anti-air vehicles advance behind the frontline push (retreat if damaged; never stack at home base!)
	for hull: Node3D in aa_hulls:
		var pos := hull.global_position
		var max_hp := float(hull.call("max_hp")) if hull.has_method("max_hp") else 100.0
		var damaged: bool = (max_hp > 0.0 and float(hull.get("hp")) < max_hp * 0.38) \
			or (hull.has_method("gear_damaged") and bool(hull.call("gear_damaged")))
		if damaged and home_pos.is_finite():
			var retreat := _clamp_arena(game, home_pos + (pos - home_pos).normalized() * 18.0)
			if pos.distance_to(retreat) > 22.0 and (not hull.call("has_orders") or (hull.call("order_point") as Vector3).distance_to(retreat) > 24.0):
				hull.call("order_to", retreat)
			continue
		var front_ref := front_armour_goals[0] if not front_armour_goals.is_empty() else _objective(supply, team, pos, covered, aggr)
		if front_ref.is_finite():
			var back_dir := home_pos - front_ref
			back_dir.y = 0.0
			back_dir = back_dir.normalized() if back_dir.length_squared() > 1.0 else Vector3.BACK
			var aa_anchor := _clamp_arena(game, front_ref + back_dir * 48.0)
			if pos.distance_to(aa_anchor) > 28.0 and (not hull.call("has_orders") or (hull.call("order_point") as Vector3).distance_to(aa_anchor) > 36.0):
				hull.call("order_to", aa_anchor)

	# 1c) Artillery / rocket vehicles stay at safe rear position and fire support missions
	for hull: Node3D in arty_hulls:
		_run_allied_artillery(game, supply, team, hull, home_pos, enemies, now)

	# 2) Command infantry squads with sticky objectives, base defense, armour escort, and local engagement
	var defenders_sent := 0
	for squad: Node in squads:
		squad.set("player", false)
		var sid := squad.get_instance_id()
		var centre: Vector3 = squad.call("centre")
		var target := Vector3.INF
		var leaving_construction := (squad.call("alive") as Array).any(func(brain): return brain.get("build_ordered"))

		# Rearm at base when low on ammo
		if is_instance_valid(base) and float(squad.call("ammo_state")) < 0.22:
			target = base.global_position
			_unit_commit[sid] = {"goal": target, "until": now + 6000, "mode": "rearm"}
		elif base_threat.is_finite() and defenders_sent < 2 and centre.distance_to(base_threat) < 220.0:
			target = base_threat
			defenders_sent += 1
			_unit_commit[sid] = {"goal": target, "until": now + 7000, "mode": "defend"}
		else:
			var local_foe := _nearest_enemy(centre, enemies, 92.0, false)
			var rec: Dictionary = _unit_commit.get(sid, {})
			if not local_foe.is_empty():
				var epos: Vector3 = local_foe["pos"]
				var to_foe := epos - centre
				to_foe.y = 0.0
				var flank := Vector3(-to_foe.z, 0.0, to_foe.x).normalized() * (18.0 if (sid % 2 == 0) else -18.0)
				target = _clamp_arena(game, epos - to_foe.normalized() * 26.0 + flank)
			elif not rec.is_empty() and now < int(rec.get("until", 0)) and _goal_still_relevant(supply, team, rec["goal"]):
				target = rec["goal"]
			else:
				target = _objective(supply, team, centre, covered, aggr)
				# Coordinate with friendly armour pushing nearby objective
				if target.is_finite() and not front_armour_goals.is_empty():
					for ag: Vector3 in front_armour_goals:
						if ag.distance_to(target) < 55.0:
							var offset_ang := float(sid % 6) * (TAU / 6.0)
							target = _clamp_arena(game, target + Vector3(cos(offset_ang), 0.0, sin(offset_ang)) * 16.0)
							break
				if target.is_finite():
					_unit_commit[sid] = {"goal": target, "until": now + AI_COMMIT_MS, "mode": "capture"}

		if target.is_finite():
			var previous_goal: Vector3 = squad.get("objective")
			if leaving_construction or not previous_goal.is_finite() or previous_goal.distance_squared_to(target) > 49.0:
				squad.call("order_move", target)
			covered[target] = int(covered.get(target, 0)) + 1


func _run_allied_artillery(game: Node, supply: Node, team: int, hull: Node3D,
		home_pos: Vector3, enemies: Array[Dictionary], now: int) -> void:
	var launcher := hull.get("launcher") as Node
	if not is_instance_valid(launcher):
		return
	var hid := hull.get_instance_id()
	# Keep artillery safely positioned near rear base
	var pos := hull.global_position
	var near_foe := _nearest_enemy(pos, enemies, 130.0, false)
	if not near_foe.is_empty() and home_pos.is_finite():
		var safe := _clamp_arena(game, home_pos + (pos - (near_foe["pos"] as Vector3)).normalized() * 22.0)
		if pos.distance_to(safe) > 18.0:
			hull.call("order_to", safe)
		return
	if now < int(_arty_next.get(hid, 0)) or bool(launcher.call("busy")):
		return
	var target := Vector3.INF
	if not enemies.is_empty():
		# Pick densest enemy cluster
		var best_score := -1.0
		for e: Dictionary in enemies:
			var p: Vector3 = e["pos"]
			if pos.distance_to(p) < 120.0:
				continue
			var score := float(e["weight"])
			for e2: Dictionary in enemies:
				if (e2["pos"] as Vector3).distance_to(p) < 35.0:
					score += float(e2["weight"])
			if score > best_score:
				best_score = score
				target = p
	if not target.is_finite():
		var flags: Object = supply.get("points")
		if is_instance_valid(flags):
			for flag in flags.get("points"):
				var holder := int(flag.get("holder"))
				if holder >= 0 and holder != team:
					var at: Vector3 = flag.get("at")
					if pos.distance_to(at) >= 120.0:
						target = at
						break
	if target.is_finite():
		var sheaf := float(launcher.call("min_sheaf")) if launcher.has_method("min_sheaf") else 14.0
		var salvo := 4 if int(hull.get("kind")) == _grad else 3
		if bool(launcher.call("fire_mission", target, sheaf, salvo, false)):
			_arty_next[hid] = now + ARTY_COOLDOWN_MS


func _goal_still_relevant(supply: Node, team: int, goal: Vector3) -> bool:
	if not goal.is_finite():
		return false
	var flags: Object = supply.get("points")
	if not is_instance_valid(flags):
		return true
	for flag in flags.get("points"):
		var at: Vector3 = flag.get("at")
		if at.distance_to(goal) < 30.0:
			var ours: bool = flag.get("holder") == team
			var contested: bool = ours and int(flag.get("capture_team")) >= 0 and int(flag.get("capture_team")) != team
			return (not ours) or contested
	return true


func _objective(supply: Node, team: int, origin: Vector3, covered: Dictionary, aggr: int = -1) -> Vector3:
	var target := Vector3.INF
	var distance := INF
	var flags: Object = supply.get("points")
	var aggr_idx := clampi(aggr if aggr >= 0 else _allied_ai, 0, 2)
	var defence_weights: Array[float] = [120.0, 80.0, 45.0]
	if is_instance_valid(flags):
		for flag in flags.get("points"):
			var ours: bool = flag.get("holder") == team
			var contested: bool = ours and int(flag.get("capture_team")) >= 0 and int(flag.get("capture_team")) != team
			if ours and not contested:
				continue
			var at: Vector3 = flag.get("at")
			var defence: float = defence_weights[aggr_idx] if contested else 0.0
			var next := origin.distance_to(at) + 75.0 * int(covered.get(at, 0)) - defence
			if next < distance:
				distance = next
				target = at
	if not target.is_finite() and is_instance_valid(flags):
		for flag in flags.get("points"):
			var at: Vector3 = flag.get("at")
			var next := origin.distance_to(at) + 75.0 * int(covered.get(at, 0))
			if next < distance:
				distance = next
				target = at
	if not target.is_finite():
		for base in supply.get("fobs"):
			if is_instance_valid(base) and base.get("team") != team and base.get("built"):
				target = base.global_position
				break
	return target


func _place_shed(game: Node, supply: Node, commander: Node, bases: Array[Node3D], team: int, kind: int) -> Node3D:
	if kind < 0 or bases.is_empty():
		return null
	var at: Vector3 = commander.call("_ring_site", team, kind, bases)
	if at.is_finite():
		var built: Node3D = supply.call("build_facility", at, team, kind)
		if built != null:
			return built
	# Fallback multi-ring site search around own bases (respecting spawn clearance >= 24m)
	var home := bases[0].global_position
	var arena: Object = game.get("arena")
	var lim := maxf(float(arena.get("half")) - 18.0, 20.0) if arena != null else 300.0
	for r: float in [26.0, 34.0, 44.0, 56.0]:
		for i: int in 12:
			var ang := TAU * float(i) / 12.0
			var p := Vector3(clampf(home.x + cos(ang) * r, -lim, lim), 0.0, clampf(home.z + sin(ang) * r, -lim, lim))
			var built: Node3D = supply.call("build_facility", p, team, kind)
			if built != null:
				return built
	return null


func _expand_allied_fob(game: Node, supply: Node, bases: Array[Node3D], team: int, force: int) -> Node3D:
	if bases.is_empty():
		return null
	var seat := Vector2i(team, force)
	var now := Time.get_ticks_msec()
	if now < int(_expand_next.get(seat, 0)):
		return null
	_expand_next[seat] = now + 4500
	var price := float(supply.call("fob_price", team)) if supply.has_method("fob_price") else 245.0
	if float(supply.call("balance", team, force)) < price:
		return null
	var anchor := bases[bases.size() - 1].global_position
	var spacing := float(supply.call("min_spacing")) if supply.has_method("min_spacing") else 120.0
	var inward: Vector3 = game.call("inward_of", team) as Vector3
	var base_ang := atan2(inward.z, inward.x) if inward.length_squared() > 0.01 else 0.0
	for dist: float in [spacing + 14.0, spacing + 42.0, spacing + 76.0, spacing + 115.0]:
		for step in 16:
			var offset := float((step + 1) / 2) * (TAU / 16.0) * (1.0 if step % 2 == 0 else -1.0)
			var ang := base_ang + offset
			var cand := _clamp_arena(game, Vector3(anchor.x + cos(ang) * dist, 0.0, anchor.z + sin(ang) * dist))
			if str(supply.call("placement_error", cand, team)) == "":
				var made: Node3D = supply.call("build_fob", cand, team)
				if made != null:
					return made
	return null


func _ensure_allied_radar(game: Node, supply: Node, base: Node3D, team: int, balance: float) -> bool:
	if _faction_script == null or base == null:
		return false
	var fac_id := int(game.call("faction_of", team))
	if not bool(_faction_script.call("has_radar", fac_id)):
		return false
	if supply.call("radar_of", team) != null:
		return true
	if balance < 110.0:
		return false
	var home := base.global_position
	var arena: Object = game.get("arena")
	var lim := maxf(float(arena.get("half")) - 18.0, 20.0) if arena != null else 300.0
	for r: float in [24.0, 32.0, 42.0]:
		for i: int in 12:
			var ang := TAU * float(i) / 12.0
			var p := Vector3(clampf(home.x + cos(ang) * r, -lim, lim), 0.0, clampf(home.z + sin(ang) * r, -lim, lim))
			if str(supply.call("radar_error", team, p)) == "":
				if supply.call("call_radar", p, team) != null:
					return true
	return false


func _train_allied(game: Node, supply: Node, commander: Node, team: int, force: int,
		base: Node3D, barracks: Node, factory: Node, squads: int, soldiers: int,
		armour: int, tank_count: int, aa_count: int, arty_count: int, enemy_air: bool) -> void:
	var short_on_infantry := squads < 2 or soldiers < 10
	if short_on_infantry:
		_train_infantry(supply, commander, team, force, barracks)

	var veh_blocked: bool = _seat_veh_blocked(game, team, force)
	var aggr: int = _seat_aggr(team, force)
	var armour_goal := ARMOUR_TARGET + (aggr - 1) * 2
	var balance := float(supply.call("balance", team, force))
	var saving_for_vehicle := false

	if not veh_blocked and armour < armour_goal and _tank >= 0 and _carrier >= 0:
		var fac_id := int(game.call("faction_of", team))
		var has_radar_opt := _faction_script != null and bool(_faction_script.call("has_radar", fac_id))
		var fac_ready := _can_queue(factory, 2)
		var radar_ready := has_radar_opt and supply.call("radar_of", team) != null
		if has_radar_opt and not radar_ready and squads >= 2:
			_ensure_allied_radar(game, supply, base, team, balance)
			radar_ready = supply.call("radar_of", team) != null

		if fac_ready or radar_ready:
			var seat := Vector2i(team, force)
			var cycle := int(_vehicle_cycle.get(seat, 0))
			var roles: Array[int] = []
			if armour == 0:
				roles = [_carrier, _tank]
			elif (enemy_air or armour >= 4) and aa_count == 0 and _sam >= 0:
				roles = [_sam, _tank, _carrier]
			elif armour >= 4 and arty_count == 0 and (_artillery >= 0 or _grad >= 0):
				if _artillery >= 0:
					roles.append(_artillery)
				if _grad >= 0:
					roles.append(_grad)
				roles.append_array([_tank, _carrier])
			elif tank_count <= armour / 2:
				roles = [_tank, _carrier]
			else:
				roles = [_carrier, _tank] if (cycle % 2 == 0) else [_tank, _carrier]

			var ordered := false
			var cheapest_wanted := INF
			var supply_script := supply.get_script() as Script
			for role: int in roles:
				var variants := 4 if role == _carrier else 2
				var picked_kind := -1
				var picked_cost := INF
				var picked_call := false
				for v_idx in variants:
					var kind := int(game.call("rts_hull_kind", role, team, (cycle + v_idx) % variants, true))
					if kind < 0:
						continue
					var calls_in := _faction_script != null and bool(_faction_script.call("calls_in", fac_id, kind))
					if calls_in and not radar_ready:
						continue
					if not calls_in and not fac_ready:
						continue
					if not bool(commander.call("_unit_allowed", team, _factory, kind)):
						continue
					var cost := float(commander.call("_unit_cost", _factory, kind, team))
					if cost <= 0.0:
						continue
					cheapest_wanted = minf(cheapest_wanted, cost)
					if cost <= balance and cost < picked_cost:
						if supply_script.has_method("men_for") and not bool(supply.call("has_men", team, supply_script.call("men_for", _factory, kind))):
							continue
						if calls_in and str(supply.call("tank_call_error", team, kind)) != "":
							continue
						picked_kind = kind
						picked_cost = cost
						picked_call = calls_in
				if picked_kind >= 0:
					if picked_call:
						ordered = bool(supply.call("call_tank", team, picked_kind, picked_cost))
					else:
						ordered = bool(supply.call("train_at", team, factory, picked_kind, picked_cost))
					if ordered:
						_vehicle_cycle[seat] = cycle + 1
						balance -= picked_cost
						break
			# Reserve budget so barracks doesn't starve the factory before a vehicle is affordable!
			if not ordered and cheapest_wanted < INF and balance < cheapest_wanted:
				saving_for_vehicle = (armour < 2) or (squads >= 4)

	if not short_on_infantry and not saving_for_vehicle and (squads < SQUAD_TARGET + 2 * (aggr - 1) or soldiers < 24 + 6 * aggr):
		_train_infantry(supply, commander, team, force, barracks)


func _train_infantry(supply: Node, commander: Node, team: int, force: int, barracks: Node) -> void:
	if _cards == null or not _can_queue(barracks, 2):
		return
	var seat := Vector2i(team, force)
	var next := int(_infantry_orders.get(seat, 0))
	for offset in INFANTRY_CARDS.size():
		var index := next + offset
		var unit := int(_cards.call("unit_of", INFANTRY_CARDS[index % INFANTRY_CARDS.size()]))
		if not commander.call("_unit_allowed", team, _barracks, unit):
			continue
		var cost := float(commander.call("_unit_cost", _barracks, unit, team))
		if cost > 0.0 and supply.call("train_at", team, barracks, unit, cost):
			_infantry_orders[seat] = index + 1
			return


static func _can_queue(shed: Node, max_q: int = 1) -> bool:
	return is_instance_valid(shed) and shed.get("built") and shed.call("supplied") and int(shed.call("queued")) < max_q
