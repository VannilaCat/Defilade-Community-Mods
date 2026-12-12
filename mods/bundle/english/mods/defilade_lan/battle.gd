extends Node

const GRACE_KEY := "vannilacat_lan_grace_seconds"
const UNIT_CAP_KEY := "vannilacat_lan_unit_cap"
const BASE_SPACING := &"defilade_base_spacing_ratio"
const SUPPLY_LIMIT_KEY := "defilade_supply_per_minute"
const DELIVERY_LIMIT := &"defilade_delivery_limit"
const SEAT_COUNT := &"defilade_lobby_seat_count"
const LobbyState := preload("lobby_state.gd")
const CentralCity := preload("central_city.gd")
const LIGHT_TRANSPORTS := [Vehicle.Kind.JEEP, Vehicle.Kind.MAXXPRO, Vehicle.Kind.KOZAK]
const LIGHT_TRANSPORT_CUTOFF := 480.0
const COUNTDOWN_PACKET := 125
const PRIORITY_PACKET := 111
const SMOKE_PACKET := 124
const PACKET_VERSION := 2
const FIRE_CAP := &"defilade_fire_cap"
const SCOUT_VARIANT := 9973
const SMOKE_MISSION := &"defilade_smoke_mission"
const SMOKE_LEFT := &"defilade_smoke_left"
const SMOKE_IMPACT := &"defilade_smoke_impact"
var _home_health_multiplier := 10.0
var _trainer_enabled := false
var _cadence_enabled := false
var _clock_script: Script
var _clock_quality: Object
var _old_clock := Vector4i.ZERO
const TRAINER_REQUEST := preload("join_state.gd").TRAINER_REQUEST
var _trainer_cooldown := {}
const INFANTRY_CARDS := [0, 1, 0, 2, 4, 0, 6, 8]
const SQUAD_TARGET := 8
const ARMOUR_TARGET := 7
const AI_COMMIT_MS := 9500
const ARTY_COOLDOWN_MS := 12000

var _operations := preload("commander_seats.gd").new()
var _opening := preload("allied_opening.gd").new()
var _join_state := preload("join_state.gd").new()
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
var _gate_start := -1
var _gate_scale := -1.0
var _peace_mode := false
var _peace_guard: RefCounted
var _count: Label
var _host_notice: Label
var _host_pause_menu: Node
var _ammo292: HBoxContainer
var _air298: Button
var _he298: Button
var _smoke_button: Button
var _smoke_aim := false
var _smoke_world: Node
var _smoke_script: Script
var _grad_round: Script
var _heavy_round: Script
var _vehicle: Script
var _player_colour: Script
var _radar_tinted_id := 0
var _radar_timer := 0.0
var _radar: Node
var _radar_interval := 0.125
var _radar_colours: Array[Color] = []
var _kinds: Dictionary
var _fire_caps := PackedInt32Array()
var _scout_enabled := false
var _scout_world := 0
var _wave_settings := PackedInt32Array()
var _waves := {}
var _wave_number := 0
var _notice_until := 0
var _fieldworks := {}

var _allied_ai := 1
var _seat_ai_prefs := {}
var _commander: Node
var _restore_processing := false
var _squads := {}
var _next_ai_update := 0
var _pending_ai_seats: Array[Vector2i] = []
var _team_coverage := {}
var _team_contacts := {}
var _barracks := -1
var _factory := -1
var _medical := -1
var _research := -1
var _reverse_script: Script
var _reverse_mode := 0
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
var _post_next := {}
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
var _side_income := Vector2.ONE
var _player_income := 1.0
var _delivery_history := {}


func _ready() -> void:
	Engine.set_meta(&"community_ai_transport_allowed", _ai_transport_allowed)
	Engine.set_meta(&"community_ai_production_allowed", _ai_production_allowed)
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
	_host_notice.text = "Your team is out. The room stays open while you spectate. You can return after the match ends."
	_host_notice.hide()
	_smoke_button = Button.new()
	_smoke_button.text = "Fire smoke"
	layer.add_child(_smoke_button)
	_smoke_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_smoke_button.offset_left = -236
	_smoke_button.offset_right = -24
	_smoke_button.offset_top = -144
	_smoke_button.offset_bottom = -108
	_smoke_button.pressed.connect(_aim_smoke)
	_ammo292 = HBoxContainer.new()
	layer.add_child(_ammo292)
	_ammo292.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_ammo292.offset_left = -272
	_ammo292.offset_right = -24
	_ammo292.offset_top = -197
	_ammo292.offset_bottom = -153
	_ammo292.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var label298 := Label.new()
	label298.text = "M142 "
	label298.add_theme_constant_override("outline_size",5)
	_ammo292.add_child(label298)
	_air298 = Button.new()
	_he298 = Button.new()
	for choice: Button in [_air298,_he298]:
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.focus_mode = Control.FOCUS_NONE
		choice.toggle_mode = true
		choice.pressed.connect(_switch292.bind(3 if choice == _air298 else 4))
		_ammo292.add_child(choice)
	_ammo292.hide()

	Engine.set_meta("community_dry_drive",_dry_drive)
	_smoke_button.hide()
	set_process_input(false)
	_network = load("res://scripts/core/net.gd") as Script
	_live_stage = int(_network.get_script_constant_map().get("Stage", {}).get("LIVE", -1))
	var facilities := load("res://scripts/logistics/facility.gd") as Script
	var kinds: Dictionary = facilities.get_script_constant_map().get("Kind", {})
	_barracks = int(kinds.get("BARRACKS", -1))
	_factory = int(kinds.get("FACTORY", -1))
	_medical = int(kinds.get("MEDIC_TENT", -1))
	_reverse_script = load("res://scripts/vehicles/way_back.gd") as Script
	_reverse_mode = int(_reverse_script.get_script_constant_map().Mode.STRAIGHT)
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
	_player_colour = load("res://scripts/core/player_colour.gd") as Script


func attach(session: Node, owner: bool) -> void:
	detach()
	_session = session
	_owner = owner
	_join_state.attach(session, owner)
	var handlers: Dictionary = session.get("handlers")
	if owner and not handlers.has(TRAINER_REQUEST):
		handlers[TRAINER_REQUEST] = _receive_trainer
	session.set_meta("community_training_room", self)
	var native_messages: Dictionary = _network.get_script_constant_map().get("Msg", {})
	if not native_messages.values().has(PRIORITY_PACKET) and not handlers.has(PRIORITY_PACKET):
		handlers[PRIORITY_PACKET] = _receive_priority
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
	_round_clock = -1.0
	_last_sent = -1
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
			supply.set_meta(DELIVERY_LIMIT, _credit_delivery)
			if not _fire_caps.is_empty():
				supply.set_meta(FIRE_CAP, _fire_at_cap)


func set_fire_rules(rules: PackedInt32Array) -> void:
	_fire_caps.clear()
	_scout_enabled = false
	_cadence_enabled = false
	_side_income = Vector2.ONE
	_player_income = 1.0
	if rules.size() != LobbyState.RULE_COUNT:
		return
	_player_income = float(rules[LobbyState.PLAYER_INCOME_RULE]) / 100.0
	if rules[LobbyState.FIRE_CAP_RULE] != 0:
		_fire_caps = rules.slice(LobbyState.GUN_CAP_RULE, LobbyState.MISSILE_CAP_RULE + 1)
	_scout_enabled = rules[LobbyState.SCOUT_RULE] != 0
	_allied_ai = rules[LobbyState.ALLIED_AI_RULE]
	_home_health_multiplier = float(rules[LobbyState.BASE_HP_RULE])
	_trainer_enabled = rules[LobbyState.TRAINER_RULE] != 0
	_cadence_enabled = rules[LobbyState.CADENCE_RULE] == 1
	_wave_settings = rules.slice(LobbyState.PVE_RULE, LobbyState.OBSERVERS_RULE)
	if not LobbyState.free_for_all(rules[LobbyState.MODE_RULE]):
		_side_income = Vector2(rules[LobbyState.TEAM_INCOME_RULE], rules[LobbyState.TEAM_INCOME_RULE + 1]) / 100.0
	_operations.reset()
	_opening.reset()
	_waves.clear()
	_fieldworks.clear()
	_wave_number = 0
	_notice_until = 0


func set_seat_ai_prefs(prefs: Dictionary) -> void:
	_seat_ai_prefs = prefs.duplicate(true)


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
			var free := Vector3.INF
			var side := Vector3(-forward.z, 0.0, forward.x).normalized()
			for offset: float in [30.0, -30.0, 44.0, -44.0, 58.0, -58.0]:
				var desired := _clamp_arena(game, home + forward * 22.0 + side * offset)
				var spot: Vector3 = game.call("_free_vehicle_spot", desired, taken)
				if spot.is_finite() and _clear_base_lane(supply, spot, 8.0):
					free = spot
					break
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


static func _ticket_income_bonus(tickets: Array, team: int) -> float:
	if team < 0 or team >= tickets.size() or float(tickets[team]) <= 0.0:
		return 0.0
	var leader := float(tickets.max())
	return clampf((leader - float(tickets[team])) / leader, 0.0, 0.5)


func _delivery_amount(base: Node, amount: float) -> float:
	var team := int(base.get("team"))
	var owner := int(base.get("force"))
	if team >= 0 and team < 2:
		amount *= _side_income[team]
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
	if _owner and _seat_count_supply != null and _seat_count_supply.get("cfg").get_meta("community_wave_speed", {}).has(team):
		amount *= float(_wave_settings[5]) / 100.0
	# Apply the team multiplier before distributing shared deliveries or capping a seat.
	if _owner and is_instance_valid(_session) and human.count(true) >= 2:
		var conquest: Object = _seat_count_supply.get("rts_conquest")
		if is_instance_valid(conquest):
			amount *= 1.0 + _ticket_income_bonus(conquest.get("tickets"), team)
	return amount


func _human_share(team: int, owner: int) -> float:
	var human: Array = _session.get("human_sides")
	var ai: Array = _session.get("ai_forces")
	if team < 0 or team >= human.size() or not human[team]:
		return 1.0
	return _player_income if owner < 0 or team >= ai.size() or (int(ai[team]) & (1 << owner)) == 0 else 1.0


func _credit_delivery(base: Node, amount: float, now: float) -> float:
	var team := int(base.get("team"))
	var owner := int(base.get("force"))
	var force_count := maxi(1, int(_seat_count_supply.call(&"forces_of", team)))
	if owner < 0 and _player_income != 1.0 and bool(_seat_count_supply.call("split", team)):
		var base_amount := _delivery_amount(base, amount)
		var total := 0.0
		for seat in force_count:
			var share := base_amount * _human_share(team, seat) / float(force_count)
			share = _cap_delivery(team, seat, seat + 1, share, now)
			_seat_count_supply.call("credit", team, share, seat)
			total += share
		return total
	var gained := _limit_delivery(base, amount, now)
	var side := int(_supply_script.get_script_constant_map().SIDE)
	_seat_count_supply.call("credit", team, gained, owner if owner >= 0 else side)
	return gained


func _limit_delivery(base: Node, amount: float, now: float) -> float:
	var team := int(base.get("team"))
	var owner := int(base.get("force"))
	amount = _delivery_amount(base, amount) * _human_share(team, owner)
	var force_count := maxi(1, int(_seat_count_supply.call(&"forces_of", team)))
	var first := clampi(owner, 0, force_count - 1)
	var last := first + 1 if owner >= 0 else force_count
	return _cap_delivery(team, first, last, amount, now)


func _cap_delivery(team: int, first: int, last: int, amount: float, now: float) -> float:
	if _supply_limit <= 0 or amount <= 0.0:
		return amount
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
	return _owner and is_instance_valid(_session) and not _session.get("watching") and int(_session.get("stage")) == _live_stage \
		and (_session.get("clients") as Dictionary).is_empty()

func training_available() -> bool:
	return _trainer_enabled and is_instance_valid(_session) and int(_session.get("stage")) == _live_stage

func training_action(action: int) -> void:
	if not training_available() or _session.get("watching") or action < 0 or action > 3:
		return
	if _owner:
		_apply_training(1, action)
	else:
		var packet := StreamPeerBuffer.new()
		packet.put_u8(TRAINER_REQUEST)
		packet.put_u8(action)
		if not _join_state.send_training(packet):
			_session.call("send", packet, 1)

func _receive_trainer(peer: int, packet: StreamPeerBuffer) -> void:
	if _owner and training_available() and packet.get_available_bytes() == 1:
		_apply_training(peer, packet.get_u8())

func _apply_training(peer: int, action: int) -> void:
	var game := get_tree().current_scene
	if not training_available() or not _owner or game == null or game.get("match_over") or action < 0 or action > 3:
		return
	var now := Time.get_ticks_msec()
	if now < int(_trainer_cooldown.get(peer, 0)):
		return
	var command: Node = game.get("command")
	var supply: Node = game.get("supply")
	if command == null or supply == null:
		return
	var team := int(command.get("team"))
	var force := int(command.get("force"))
	if peer != 1:
		var seat: Dictionary = (_session.get("clients") as Dictionary).get(peer, {})
		if int(seat.get("stage", -1)) != _live_stage:
			return
		team = int(seat.get("team", -1))
		force = int(seat.get("force", -1))
	if team < 0 or force < 0:
		return
	_trainer_cooldown[peer] = now + 350
	match action:
		0: supply.call("credit", team, 500.0, force)
		1:
			if supply.call("manpower_enabled"):
				supply.call("credit_men", team, 10.0, force)
		2, 3:
			var units: Array = game.get("vehicles" if action == 2 else "soldiers")
			for unit: Node in units:
				if not is_instance_valid(unit) or unit.get("dead") or unit.get("team") != team or unit.get("force") != force:
					continue
				if action == 2:
					unit.set("hp", unit.call("max_hp"))
					if unit.call("gear_damaged"):
						unit.call("repair_gear")
				elif not unit.get("downed") and unit.get("captor") == null:
					unit.set("hp", unit.get_script().get_script_constant_map().MAX_HP)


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
				if not base.has_meta("community_base_hp_scale"):
					base.set_meta("community_base_hp_scale", _home_health_multiplier)
					base.set("hp", float(base.get("hp")) * _home_health_multiplier)
				break


func _describe() -> Dictionary:
	var offer: Dictionary = _offer.call()
	if not offer.is_empty():
		offer["community_china_teams"] = Engine.get_meta("community_china_teams", PackedByteArray())
		offer[GRACE_KEY] = _seconds
		offer["peace292"] = _peace_mode
		offer[UNIT_CAP_KEY] = _unit_cap
		offer[BASE_SPACING] = _base_spacing_percent
		offer[SUPPLY_LIMIT_KEY] = _supply_limit
		offer["community_large_battle_clock"] = _cadence_enabled
		offer["community_trainer"] = _trainer_enabled
		offer["community_hq_scale"] = int(_home_health_multiplier)
	return offer


func _read_offer(offer: Dictionary) -> void:
	_cadence_enabled = offer.get("community_large_battle_clock", false) == true
	_trainer_enabled = offer.get("community_trainer", false) == true
	var scale := int(offer.get("community_hq_scale", 10))
	_home_health_multiplier = float(scale if scale in LobbyState.BASE_HP_CHOICES else 10)
	var cap: Variant = offer.get(UNIT_CAP_KEY, LobbyState.DEFAULT_UNIT_CAP)
	if cap is int or (cap is float and is_finite(cap)):
		set_unit_cap(int(cap))
	set_economy(int(offer.get(BASE_SPACING, LobbyState.BASE_SPACING_DEFAULT)),
		int(offer.get(SUPPLY_LIMIT_KEY, LobbyState.SUPPLY_LIMIT_DEFAULT)))
	_peace_mode = offer.get("peace292",false) == true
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
	packet.put_u16(_wave_number)
	_session.call("send", packet, peer)


func _receive_countdown(peer: int, packet: StreamPeerBuffer) -> void:
	if peer == 1 and packet.get_available_bytes() == 5 and packet.get_u8() == PACKET_VERSION:
		_remaining = clampi(packet.get_u16(), 0, 1800)
		var received := packet.get_u16()
		if received > _wave_number:
			_wave_number = received
			_notice_until = Time.get_ticks_msec() + 6500


func _apply_cadence(game: Node) -> void:
	if not _cadence_enabled or _clock_script != null: return
	var config: Object = game.get("quality")
	if not is_instance_valid(config): return
	_clock_script = game.get_script()
	_clock_quality = config
	_old_clock = Vector4i(int(_clock_script.get("live_hz_hold")), Engine.physics_ticks_per_second,
			int(config.get("physics_hz")), Engine.max_physics_steps_per_frame)
	_clock_script.set("live_hz_hold", 20)
	config.set("physics_hz", 20)
	Engine.physics_ticks_per_second = 20
	Engine.max_physics_steps_per_frame = 1

func _restore_clock() -> void:
	if _clock_script == null: return
	_clock_script.set("live_hz_hold", _old_clock.x)
	if is_instance_valid(_clock_quality): _clock_quality.set("physics_hz", _old_clock.z)
	Engine.physics_ticks_per_second = _old_clock.y
	Engine.max_physics_steps_per_frame = _old_clock.w
	_clock_script = null
	_clock_quality = null

func end_cadence() -> void:
	_cadence_enabled = false
	_restore_clock()

func _exit_tree() -> void:
	_stop_guard()
	if Engine.get_meta("community_dry_drive",Callable()) == _dry_drive:
		Engine.remove_meta("community_dry_drive")
	if Engine.get_meta(&"community_ai_transport_allowed", null) == Callable(self, "_ai_transport_allowed"):
		Engine.remove_meta(&"community_ai_transport_allowed")
	if Engine.get_meta(&"community_ai_production_allowed", null) == Callable(self, "_ai_production_allowed"):
		Engine.remove_meta(&"community_ai_production_allowed")
	end_cadence()


func _infantry_only(game: Node, team: int, force: int) -> bool:
	var cfg: Object = game.get("cfg")
	if cfg == null:
		return false
	var masks: Dictionary = cfg.get_meta(&"community_infantry_only", {})
	var mask := int(masks.get(team, 0))
	if mask == 0:
		return false
	if force >= 0:
		return (mask & (1 << force)) != 0
	var ai: Dictionary = cfg.get_meta(&"community_opening_ai", {})
	var mixed: Dictionary = cfg.get_meta(&"community_mixed_ai", {})
	return not mixed.has(team) and mask == int(ai.get(team, 0))


func _ai_production_allowed(game: Node, team: int, trainer: int, unit: int) -> bool:
	if trainer == Facility.Kind.FACTORY and unit in [Vehicle.Kind.EXCAVATOR, Vehicle.Kind.TRUCK]:
		return true
	if trainer != Facility.Kind.FACTORY and trainer != Facility.Kind.HELIPAD and trainer != Facility.Kind.SILO:
		return true
	return not _infantry_only(game, team, SupplyNet.ordering_force)


func _ai_transport_allowed(game: Node, team: int, kind: int) -> bool:
	if kind not in LIGHT_TRANSPORTS:
		return true
	var elapsed := float(game.get("sim_time"))
	if elapsed >= LIGHT_TRANSPORT_CUTOFF:
		return false
	var limit := 2 if elapsed < 240.0 else 1
	var total := 0
	for hull: Vehicle in game.get("vehicles"):
		if is_instance_valid(hull) and not hull.dead and not hull.player and hull.team == team and hull.kind in LIGHT_TRANSPORTS:
			total += 1
			if total >= limit:
				return false
	var supply: SupplyNet = game.get("supply")
	if supply == null:
		return true
	for factory: Facility in supply.facilities:
		if not is_instance_valid(factory) or factory.team != team or factory.kind != Facility.Kind.FACTORY:
			continue
		for order: int in factory.queue:
			if order in LIGHT_TRANSPORTS:
				total += 1
				if total >= limit:
					return false
	return true

func _release_gate() -> void:
	if _gate_scale >= 0.0:
		Engine.time_scale = _gate_scale
		_gate_scale = -1.0
	_gate_start = -1

func _stop_guard() -> void:
	_release_gate()
	if _peace_guard != null:
		_peace_guard.call("clear")
		_peace_guard = null

func detach() -> void:
	_stop_guard()
	_peace_mode = false
	end_cadence()
	if is_instance_valid(_session):
		_session.remove_meta("community_training_room")
		var handlers: Dictionary = _session.get("handlers")
		if handlers.get(TRAINER_REQUEST) == Callable(self, "_receive_trainer"):
			handlers.erase(TRAINER_REQUEST)
	_trainer_enabled = false
	_trainer_cooldown.clear()
	_join_state.detach()
	_release_host_exit()
	_bind_smoke(null)
	release_unit_cap()
	release_economy()
	if is_instance_valid(_session):
		var handlers: Dictionary = _session.get("handlers")
		if handlers.get(COUNTDOWN_PACKET) == _receive_countdown:
			handlers.erase(COUNTDOWN_PACKET)
		if handlers.get(PRIORITY_PACKET) == _receive_priority:
			handlers.erase(PRIORITY_PACKET)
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
	_pending_ai_seats.clear()
	_team_coverage.clear()
	_team_contacts.clear()
	_fire_caps.clear()
	_scout_enabled = false
	_scout_world = 0
	_infantry_orders.clear()
	_unit_commit.clear()
	_arty_next.clear()
	_vehicle_cycle.clear()
	_expand_next.clear()
	_post_next.clear()
	_seat_ai_prefs.clear()
	_restore_radar()
	_count.hide()
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	_join_state.tick()
	var game := get_tree().current_scene
	if is_instance_valid(game):
		_bind_seat_count(game)
	if not is_instance_valid(_session) or int(_session.get("stage")) != _live_stage:
		_stop_guard()
		_restore_clock()
		_bind_smoke(null)
		_count.hide()
		return
	if game == null or not game.has_method("net_build_match"):
		return
	var supply: Node = game.get("supply")
	var config: Object = game.get("cfg")
	if not is_instance_valid(supply) or config == null or config.get("backdrop") or game.get("match_over"):
		_stop_guard()
		_restore_clock()
		_bind_smoke(null)
		_release_host_exit()
		_release()
		_count.hide()
		return
	_apply_cadence(game)
	if not _owner and Engine.has_meta("plots293") and not supply.has_meta("plots_checked"):
		var plots: Dictionary = Engine.get_meta("plots293")
		var expected: Array = _session.get("side_forces")
		var total := 0
		for n in expected:
			total+=int(n)
		var found := 0
		for base: Node3D in supply.fobs:
			if not is_instance_valid(base):
				continue
			for key: Vector2i in plots.seats:
				if base.team==key.x and key.x<expected.size() and int(expected[key.x])>key.y and base.global_position.distance_to(plots.seats[key])<2.0:
					base.force = key.y if int(expected[key.x])>1 else -1
					found+=1
					break
		if found>=total and total>0:
			supply.set_meta("plots_checked",true)
	if not _owner and not config.has_meta("community_wave_speed"):
		var rates := {}
		var humans: Array = _session.get("human_sides")
		if _wave_settings.size() == 10 and _wave_settings[0] and humans.size()==2 and humans.count(true)<=1:
			rates[humans.find(false) if true in humans else 1] = float(_wave_settings[6])/100.0
		config.set_meta("community_wave_speed", rates)
	_keep_host_spectating(game)
	_bind_smoke(game)
	_radar_timer -= delta
	if _radar_timer <= 0.0:
		_radar_timer = 0.5
		_sync_minimap_own_colour(game)
	if not _smoke_aim:
		_refresh292(game)
	var conquest: Object = supply.get("rts_conquest")
	var elapsed := float(conquest.get("_clock")) if is_instance_valid(conquest) else float(game.get("sim_time"))
	if _owner:
		if _round_clock < 0.0:
			var wall := Time.get_ticks_msec()
			if _gate_start < 0:
				_gate_start = wall
			if not _clients_live() and wall - _gate_start < 50000:
				if _gate_scale < 0.0:
					_gate_scale = Engine.time_scale
					Engine.time_scale = 0.00001
				_count.visible = true
				_count.text = "Waiting for players"
				return
			print("LOAD292 wait_ms=",wall-_gate_start," live=",_clients_live())
			_release_gate()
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
	_count.text = "Preparation %d:%02d" % [remaining / 60, remaining % 60]
	if _peace_mode and remaining > 0:
		_count.visible = true
		_count.text = "Peace %d:%02d" % [remaining / 60, remaining % 60]
		if _owner:
			if _peace_guard == null:
				var script := load(OS.get_executable_path().get_base_dir().path_join("mods/ai_grace/unit_protection.gd")) as Script
				_peace_guard = script.new()
			_peace_guard.call("apply", game, true)
	elif _peace_guard != null:
		_stop_guard()
	if _supply_limit > 0:
		_count.text = (_count.text + "  ·  " if _count.visible else "") + "Supply cap %d/min" % _supply_limit
		_count.visible = true
	if remaining == 0 and Time.get_ticks_msec() < _notice_until and _wave_settings.size() > 1:
		_count.visible = true
		_count.text = "Enemy wave %d · assembly strength +%d%%" % [_wave_number, roundi(100.0 * (_wave_factor(_wave_number) - 1.0))]
	if Engine.has_meta("plots293") and String(config.mapgen).begins_with("DEFI_CENTRAL_CITY_P"):
		_count.text = (_count.text+" · " if _count.visible else "")+"Island supply / 10s · Center ×2"
		_count.visible = true
		if _owner and not get_tree().paused:
			var period := floori(maxf(0.0,elapsed-_round_clock)/10.0)
			var paid := int(supply.get_meta("plots_paid",0))
			if period > paid:
				var info: Dictionary = Engine.get_meta("plots293")
				for tick in range(paid+1,period+1):
					_island_income(supply,info,tick)
				supply.set_meta("plots_paid",period)
	if not _owner or get_tree().paused:
		return
	var commander: Node = game.get("rts_commander")
	if not is_instance_valid(commander):
		return
	var island := Engine.has_meta("plots293")
	if (remaining > 0 or island) and _commander != commander:
		_commander = commander
		_restore_processing = commander.is_physics_processing()
		commander.set_physics_process(false)
	elif remaining == 0 and _commander != null and not island:
		_release()
	var now := Time.get_ticks_msec()
	if now >= _next_ai_update and _pending_ai_seats.is_empty():
		var ai_intervals: Array[int] = [1800, 1150, 950, 800]
		var extra_ms := 450 if ((game.get("vehicles") as Array).size() >= 50 or (game.get("soldiers") as Array).size() >= 140) else 0
		_next_ai_update = now + ai_intervals[clampi(_allied_ai, 0, 3)] + extra_ms
		_update_ai(game, supply, commander, remaining > 0)
	if not _pending_ai_seats.is_empty():
		var seat: Vector2i = _pending_ai_seats.pop_front()
		if not _three_sides.call("is_out", seat.x):
			_update_ai_seat(game, supply, commander, seat, remaining > 0)


func update_solo_smoke(game: Node) -> void:
	if is_instance_valid(_session):
		return
	_bind_smoke(game)
	if game != null and not _smoke_aim:
		_refresh292(game)

func _dry_drive(supply: Node, hull: Node3D, at: Vector3) -> bool:
	var river: Object = supply.get("river")
	var start := Vector2(hull.global_position.x,hull.global_position.z)
	var end := Vector2(at.x,at.z)
	if not river.call("covers",start) or not river.call("covers",end) or river.call("dry_line",start,end):
		return true
	# Preserve player waypoints. Automatic work must have a valid land route.
	var distance := float(supply.call("_way", hull.global_position,at))
	return is_finite(distance) and distance > 0 and distance < 6000.0

func _m142_selection(game: Node) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if not is_instance_valid(game) or game.get("match_over"):
		return result
	var cmd: Node = game.get("command")
	var sb: Node = game.get("sandbox") if not is_instance_valid(_session) else null
	var tray: bool = is_instance_valid(sb) and (not sb.call("fighting") or not is_instance_valid(cmd) or (sb.call("tray_shown") and not sb.get("selected").is_empty()))
	if not tray and (not is_instance_valid(cmd) or cmd.get("spectating") or cmd.get("out_watching")):
		return result
	var units: Array = sb.get("selected") if tray else cmd.get("selected_vehicles")
	for unit: Node in units:
		if not is_instance_valid(unit) or not unit.has_meta("community_himars") or unit.get("dead"):
			continue
		if is_instance_valid(_session):
			if unit.get("team") != game.get("player_team") or unit.get("force") != game.get("player_force"):
				continue
		elif tray:
			if unit.get("team") != sb.get("side"):
				continue
		elif unit.get("team") != cmd.get("team") or not cmd.call("_mine",unit):
			continue
		result.append(unit)
	return result

func _switch292(mode: int) -> void:
	for hull in _m142_selection(_smoke_world):
		if _owner or not is_instance_valid(_session):
			hull.set_meta("community_he", mode == 4)
		else:
			request_priority(hull,mode)
	if is_instance_valid(_smoke_world):
		_refresh292(_smoke_world)

func _refresh292(game: Node) -> void:
	_smoke_button.visible = not is_instance_valid(game.get("sandbox")) and not _selected_smoke(game).is_empty()
	var selected := _m142_selection(game)
	_ammo292.visible = not selected.is_empty()
	if selected.is_empty():
		return
	var normal := 0
	for hull in selected:
		normal += int(bool(hull.get_meta("community_he",false)))
	_air298.set_pressed_no_signal(normal == 0)
	_he298.set_pressed_no_signal(normal == selected.size())
	_air298.text = ("✓ " if normal == 0 else "") + "Airburst"
	_he298.text = ("✓ " if normal == selected.size() else "") + "Impact HE"



func _bind_smoke(game: Node) -> void:
	if game == null:
		_ammo292.hide()
	if game == _smoke_world:
		return
	if is_instance_valid(_smoke_world) and _smoke_world.child_entered_tree.is_connected(_smoke_child):
		_smoke_world.child_entered_tree.disconnect(_smoke_child)
	_smoke_world = game
	_cancel_smoke()
	_smoke_button.hide()
	if (_owner or not is_instance_valid(_session)) and game != null and _smoke_script != null:
		game.child_entered_tree.connect(_smoke_child)


func _selected_smoke(game: Node) -> Array[Node3D]:
	var eligible: Array[Node3D] = []
	var command := game.get("command") as Node
	if not is_instance_valid(command) or _smoke_script == null or command.get("spectating") or command.get("out_watching"):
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
		_smoke_button.text = "Click for smoke · Esc cancels"
		set_process_input(true)


func _cancel_smoke() -> void:
	_smoke_aim = false
	set_process_input(false)
	_smoke_button.text = "Fire smoke"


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
			if _send_smoke(hull, at):
				if not sent:
					var radio: Node = _smoke_world.get("radio")
					if is_instance_valid(radio) and radio.has_method("china_mission"):
						radio.call("china_mission", command, hull.get("launcher"), true)
				sent = true
		_cancel_smoke()
		if not sent:
			_smoke_button.text = "Smoke mission unavailable"


func request_priority(hull: Node3D, mode: int) -> void:
	if not is_instance_valid(_session) or _owner or mode < 0 or mode > 4: return
	var game := get_tree().current_scene
	var net_game: Node = game.get("net_game")
	if not is_instance_valid(net_game): return
	var id := int(net_game.call("id_of", hull))
	if id > 0: _send_priority(1,id,mode)

func _send_priority(peer: int,id: int,mode: int) -> void:
	var packet: StreamPeerBuffer = _network.call("packet", PRIORITY_PACKET)
	packet.put_u32(id)
	packet.put_u8(mode)
	_session.call("send",packet,peer)

func _receive_priority(peer: int, packet: StreamPeerBuffer) -> void:
	if packet.get_available_bytes()!=5: return
	var game := get_tree().current_scene
	if game == null or game.get("match_over") or not is_instance_valid(game.get("net_game")): return
	var id := packet.get_u32()
	var mode := packet.get_u8()
	var hull: Node = game.get("net_game").call("obj",id)
	if not is_instance_valid(hull) or not hull is Vehicle or mode>4: return
	if _owner:
		var seat: Dictionary = _session.get("clients").get(peer,{})
		if seat.get("stage",-1)!=_live_stage or seat.get("team")!=hull.get("team") or seat.get("force")!=hull.get("force"): return
	elif peer!=1 or hull.get("team")!=game.get("player_team") or hull.get("force")!=game.get("player_force"):
		return
	if mode >= 3:
		if hull.has_meta("community_himars"):
			hull.set_meta("community_he",mode == 4)
			if _owner:
				_send_priority(peer,id,mode)
		return
	if not Engine.has_meta("community_gun_priority"): return
	var applied: bool = Engine.get_meta("community_gun_priority").call(hull,mode)
	if _owner and applied: _send_priority(peer,id,mode)

func _send_smoke(hull: Node3D, at: Vector3) -> bool:
	if _owner or not is_instance_valid(_session):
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
	if int(client.get("stage", -1)) != _live_stage or client.has("catchup_t"):
		return
	var net_game: Node = _smoke_world.get("net_game")
	var hull := net_game.call("obj", packet.get_u32()) as Node3D
	if not is_instance_valid(hull) or not hull is Vehicle \
			or hull.get("team") != client.get("team") or hull.get("force") != client.get("force"):
		return
	var at := Vector3(packet.get_float(), packet.get_float(), packet.get_float())
	_order_smoke(hull, at)


func _sync_minimap_own_colour(game: Node) -> void:
	if _player_colour == null:
		return
	var hud: Node = game.get("hud")
	if not is_instance_valid(hud):
		return
	var field_radar: Object = hud.get("_radar")
	if field_radar == null or not is_instance_valid(field_radar):
		return
	var radar: Object = field_radar.get("radar")
	if radar == null or not is_instance_valid(radar):
		return
	if _radar != radar:
		_restore_radar()
		_radar = radar as Node
		if _radar == null:
			return
		_radar_interval = float(radar.get("scan_interval"))
		_radar_colours = [radar.get("COL_FRIEND"), radar.get("COL_LIVE")]
	var crowded := (game.get("vehicles") as Array).size() >= 45 or (game.get("soldiers") as Array).size() >= 140
	radar.set("scan_interval", maxf(_radar_interval, 0.35) if crowded else _radar_interval)
	var my_team := int(game.get("player_team"))
	var my_force := int(game.get("player_force"))
	var sig := radar.get_instance_id() ^ (my_team * 131) ^ (my_force * 17)
	if sig == _radar_tinted_id:
		return
	var col_v: Variant = _player_colour.call(&"of", my_team, maxi(my_force, 0))
	if not (col_v is Color):
		return
	var my_col: Color = col_v as Color
	# 混战（多于 2 队）或大厅自选颜色时，将右上角小地图己方单位/领地/补给线统一染成玩家所属颜色
	var cfg: Object = game.get("cfg")
	var sides := int(cfg.get("teams")) if cfg != null and cfg.get("teams") != null else 2
	var picks: Variant = _player_colour.get("picked")
	if sides > 2 or (picks is Dictionary and not (picks as Dictionary).is_empty()):
		radar.set("COL_FRIEND", my_col)
		radar.set("COL_LIVE", my_col.lightened(0.18))
		radar.set("_units_version", -1)
		radar.set("_territory_version", -1)
	_radar_tinted_id = sig


func _restore_radar() -> void:
	if is_instance_valid(_radar):
		_radar.set("scan_interval", _radar_interval)
		_radar.set("COL_FRIEND", _radar_colours[0])
		_radar.set("COL_LIVE", _radar_colours[1])
		_radar.set("_units_version", -1)
		_radar.set("_territory_version", -1)
	_radar = null
	_radar_tinted_id = 0


func _order_smoke(hull: Node3D, at: Vector3) -> bool:
	if not _can_smoke(hull) or not at.is_finite() or _three_sides.call("is_out", int(hull.get("team"))):
		return false
	var half := float(_smoke_world.get("arena").get("half"))
	if absf(at.x) > half or absf(at.z) > half or absf(at.y) > 100.0:
		return false
	var launcher: Node = hull.get("launcher")
	if launcher.has_method(&"refusal") and not str(launcher.call(&"refusal", at)).is_empty():
		return false
	if launcher.call("busy"):
		if launcher.has_method(&"cease"):
			launcher.call(&"cease")
		else:
			return false
	var salvo := 6 if int(hull.get("kind")) == _grad else 3
	var sheaf := maxf(float(launcher.call("min_sheaf")) if launcher.has_method(&"min_sheaf") else 18.0, 18.0)
	var fired := false
	if launcher.has_method(&"fire_mission") and bool(launcher.call("fire_mission", at, sheaf, salvo, false)):
		fired = true
	elif launcher.has_method(&"order_mission") and bool(launcher.call("order_mission", at, sheaf, false)):
		fired = true
	if not fired:
		return false
	# 关闭空爆引信（兼容原版榴弹炮与中国 PLZ-05 自行榴弹炮），避免在空中直接高爆误伤友军
	if launcher.get("fuze_air") != null:
		launcher.set("fuze_air", false)
	if launcher.get("fuze_ask") != null:
		launcher.set("fuze_ask", false)
	launcher.set_meta(SMOKE_LEFT, salvo)
	launcher.set_meta(SMOKE_MISSION, int(launcher.get("missions")))
	return true


func _smoke_child(child: Node) -> void:
	if child is Node3D and (child.get_script() in [_grad_round, _heavy_round] or child is GradRocket):
		_mark_smoke_round.call_deferred(child.get_instance_id())


func _mark_smoke_round(round_id: int) -> void:
	var round := instance_from_id(round_id) as Node
	if not is_instance_valid(round) or round.get_parent() != _smoke_world or round.get("net_cosmetic"):
		return
	var hull := round.get("shooter") as Node
	if not is_instance_valid(hull) or not hull is Vehicle:
		return
	var launcher := hull.get("launcher") as Node
	if not is_instance_valid(launcher):
		return
	var left := int(launcher.get_meta(SMOKE_LEFT, 0))
	var by_counter: bool = int(launcher.get_meta(SMOKE_MISSION, -1)) == int(launcher.get("missions"))
	if left > 0 and by_counter:
		launcher.set_meta(SMOKE_LEFT, maxi(0, left - 1))
		# 强制关闭该发炮弹的空爆引信并挂接烟幕落点回调，确保绝不会按高爆弹炸伤友军
		if round.get("air") != null:
			round.set("air", false)
		round.set_meta(SMOKE_IMPACT, _smoke_impact)


func _smoke_impact(round: Node, at: Vector3) -> bool:
	if is_instance_valid(_smoke_world) and round.get_parent() == _smoke_world:
		var t := int(round.get("team"))
		var shooter := round.get("shooter") as Node3D
		var axis := Vector3.RIGHT
		if round.get_script() == _heavy_round and is_instance_valid(shooter):
			axis = _smoke_script.call("axis_for", shooter.global_position, at)
		var normal := Vector3(-axis.z, 0.0, axis.x)
		var howitzer: bool = round.get_script() == _heavy_round
		var offsets := [Vector2(-18, 0), Vector2(-9, 4), Vector2.ZERO, Vector2(9, -4), Vector2(18, 0)] if howitzer else [Vector2.ZERO, Vector2(5.5, -3.5), Vector2(-5.5, 3.5)]
		for offset: Vector2 in offsets:
			_smoke_script.call("burst", _smoke_world, at + axis * offset.x + normal * offset.y, t, 0)
	return true


func _keep_host_spectating(game: Node) -> void:
	if not _owner or _session.get("watching") or (_session.get("clients") as Dictionary).is_empty() \
			or not _three_sides.call("is_out", int(game.get("player_team"))):
		_release_host_exit()
		return
	var watch: Node = game.get("command")
	if is_instance_valid(watch):
		watch.set("out_watching", true)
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
	_team_contacts.clear()
	_team_coverage.clear()
	var computers: Array = _session.get("ai_forces")
	var human: Array = _session.get("human_sides")
	var counts: Array = _session.get("side_forces")
	var planned: Dictionary = game.get("cfg").get_meta("community_opening_ai", {})
	for team in range(mini(computers.size(), human.size())):
		if _three_sides.call("is_out", team):
			continue
		var enhanced := int(game.get("cfg").get_meta("community_improved_masks", {}).get(team, 0))
		if not preparing and enhanced != 0 and not Engine.has_meta("plots293"):
			_operations.tick(self, game, supply, commander, team, int(counts[team]))
		if not human[team] and not preparing:
			if game.get("cfg").get_meta("community_wave_speed", {}).has(team) and _round_clock >= 0:
				_tick_wave(game, supply, team, int(counts[team]), int(computers[team]))
			if not planned.has(team):
				continue
		_team_coverage[team] = {}
		for force in range(int(counts[team])):
			if (int(computers[team]) & (1 << force)) == 0:
				continue
			_pending_ai_seats.append(Vector2i(team, force))


func _update_ai_seat(game: Node, supply: Node, commander: Node, seat: Vector2i, preparing: bool) -> void:
	var squads := _seat_squads(game, seat.x, seat.y)
	if Engine.has_meta("plots293"):
		if not preparing:
			var old_force := SupplyNet.ordering_force
			SupplyNet.ordering_force = seat.y
			_plots_ai(game,supply,commander,seat,squads)
			SupplyNet.ordering_force = old_force
		return
	if preparing:
		for squad: Node in squads:
			var id := squad.get_instance_id()
			if not _squads.has(id):
				_squads[id] = [weakref(squad), squad.get("objective"), squad.call("centre")]
			squad.call("order_move", _squads[id][2])
	else:
		for squad: Node in squads:
			squad.set("player", false)
		var covered: Dictionary = _team_coverage[seat.x]
		covered["force"] = seat.y
		covered.erase("sector")
		_manage_ai_seat(game, supply, commander, seat.x, seat.y, squads, covered)


func _seat_squads(game: Node, team: int, force: int) -> Array[Node]:
	var squads: Array[Node] = []
	for squad in game.get("squads"):
		if not is_instance_valid(squad) or squad.get("team") != team:
			continue
		var alive: Array = squad.call("alive")
		if not alive.is_empty() and alive.all(func(brain):
			return is_instance_valid(brain) and is_instance_valid(brain.get("body")) and _force_matches(brain.get("body"),team,force)):
			squads.append(squad)
	return squads


func _manage_ai_seat(game: Node, supply: Node, commander: Node, team: int, force: int,
		squads: Array[Node], covered: Dictionary) -> void:
	var armour: Array[Node3D] = []
	var team_aa := 0
	var arty_count := 0
	var tank_count := 0
	var aa_kinds: Array[int] = [_sam, int(_kinds.get("GEPARD", -1)), int(_kinds.get("SHILKA", -1))]
	var arty_kinds: Array[int] = [_artillery, _grad, int(_kinds.get("BM13", -1)), int(_kinds.get("TOS", -1)), int(_kinds.get("SCUD", -1))]
	var tank_kinds: Array[int] = [_tank, int(_kinds.get("T90", -1)), int(_kinds.get("T72", -1)),
		int(_kinds.get("ABRAMS", -1)), int(_kinds.get("LEOPARD", -1))]
	for hull: Node3D in game.get("vehicles"):
		if is_instance_valid(hull) and hull.get("team") == team and not hull.get("dead"):
			if hull.get("aad") != null or int(hull.get("kind")) in aa_kinds:
				team_aa += 1
		if not is_instance_valid(hull) or hull.get("team") != team or not _force_matches(hull, team, force) or hull.get("dead"):
			continue
		hull.set("player", false)
		if (not hull.call("is_logistics") or hull.get("aad") != null) and hull.get("heli") == null:
			armour.append(hull)
			var hk := int(hull.get("kind"))
			if hk in arty_kinds:
				arty_count += 1
			elif hk in tank_kinds or int(hull.get("variant")) == 12075:
				tank_count += 1
	var bases: Array[Node3D] = []
	var base: Node3D
	var barracks: Node3D
	var factory: Node3D
	var research: Node3D
	var medical: Node3D
	var pad: Node3D
	var all_barracks: Array[Node3D] = []
	var all_factories: Array[Node3D] = []
	var friendly: Array[Node3D] = []
	var barracks_count := 0
	var factory_count := 0
	var construction: Node3D
	for node: Node3D in supply.get("fobs"):
		if is_instance_valid(node) and node.get("team") == team and node.get("built") and supply.call("is_live", node):
			friendly.append(node)
		if not _owns(node, team, force):
			continue
		if node.get("built"):
			if supply.call("is_live", node):
				bases.append(node)
				if base == null:
					base = node
		else:
			construction = node
	if bases.is_empty() and not friendly.is_empty():
		base = friendly[force % friendly.size()]
		bases.append(base)
	for node: Node3D in supply.get("facilities"):
		if not _owns(node, team, force):
			continue
		var fkind := int(node.get("kind"))
		if not node.get("built") and construction == null:
			construction = node
		if fkind == _barracks:
			barracks_count += 1
			if node.get("built"):
				all_barracks.append(node)
			if _better_training_site(node, barracks):
				barracks = node
		elif fkind == _factory:
			factory_count += 1
			if node.get("built"):
				all_factories.append(node)
			if _better_training_site(node, factory):
				factory = node
		elif fkind == Facility.Kind.HELIPAD:
			pad = node
		elif fkind == _medical:
			medical = node
		elif fkind == _research:
			research = node

	for post: Node3D in supply.get("posts"):
		if _owns(post, team, force):
			if not post.get("built"):
				if construction == null:
					construction = post
	var enemies := _scan_enemies(game, supply, team)
	var sector: Vector3 = _operations.sectors.get(Vector2i(team, force), Vector3.INF)
	if sector.is_finite():
		covered["sector"] = sector
	var enemy_air := _enemy_has_air(game, team)
	var supply_script := supply.get_script() as Script
	var previous := int(supply_script.get("ordering_force"))
	supply_script.set("ordering_force", force)
	var improved := (int(game.get("cfg").get_meta("community_improved_masks", {}).get(team, 0)) & (1 << force)) != 0
	var aggr := 3 if improved else 1
	var plan := _opening.update(self, game, supply as SupplyNet, commander, team, force, bases, construction, barracks, squads, enemies)
	construction = plan.site as Node3D
	plan.opening.factory_started = factory != null
	var funds := float(supply.call("balance", team, force))
	var needs_lab: bool = is_instance_valid(factory) and factory.get("built") and _research >= 0 and not supply.call("tech_open", team) and (not armour.is_empty() or (funds >= 1600.0 and float(game.get("sim_time")) > 80.0))
	if needs_lab and is_instance_valid(research) and not research.get("built"):
		construction = research
	elif needs_lab and research == null and funds >= Facility.cost(_research):
		var lab := _place_shed(game, supply, commander, bases, team, _research)
		if lab != null:
			construction = lab
	elif plan.motorize and base != null and (construction == null or (factory == null and plan.opening.unlocked)):
		var money := float(supply.call("balance", team, force))
		if barracks == null and (int(plan.opening.phase) >= 3 or float(game.get("sim_time")) > 95.0):
			construction = _place_shed(game, supply, commander, bases, team, _barracks)
		elif factory == null and not squads.is_empty() and money >= Facility.cost(_factory) and (commander.call("_may_build", team, _factory) or float(game.get("sim_time")) - float(plan.opening.start) > 100.0):
			construction = _place_shed(game, supply, commander, bases, team, _factory)
		elif int(plan.opening.phase) < 3:
			pass
		elif pad == null and not armour.is_empty() and money >= 1450.0 and is_instance_valid(factory) and factory.get("built"):
			construction = _place_shed(game, supply, commander, bases, team, Facility.Kind.HELIPAD)
		elif improved and money >= 1400.0 and barracks_count < 2:
			construction = _place_shed(game, supply, commander, bases, team, _barracks)
		elif improved and money >= 1700.0 and factory_count < 2:
			construction = _place_shed(game, supply, commander, bases, team, _factory)
		elif medical == null and squads.size() >= 4 and money >= 850.0:
			construction = _place_shed(game, supply, commander, bases, team, _medical)
	# A radar delivery or another seat's queued order already covers this team.
	for kind: int in aa_kinds:
		if kind >= 0:
			team_aa += int(supply.call("pending_calls_of", team, kind))
	for shed: Node in supply.get("facilities"):
		if is_instance_valid(shed) and shed.get("team") == team and int(shed.get("kind")) == _factory:
			for queued: int in shed.get("queue"):
				if queued in aa_kinds:
					team_aa += 1
	var queued_armour := 0
	for line: Node3D in all_factories:
		var fq: Variant = line.get("queue")
		if fq is Array:
			for qk in (fq as Array):
				var kind_i := int(qk)
				queued_armour += 1
				if kind_i >= 0 and kind_i in arty_kinds:
					arty_count += 1
				elif kind_i in tank_kinds or (kind_i == Vehicle.Kind.BRADLEY and int(game.call("faction_of", team)) == 1):
					tank_count += 1
	var reserve_tech: bool = plan.motorize and _research >= 0 and armour.size() + queued_armour >= 2 \
		and is_instance_valid(factory) and factory.get("built") and not supply.call("tech_open", team)
	if reserve_tech:
		var now_lab := float(game.get("sim_time"))
		if not plan.opening.has("lab_wait"):
			plan.opening.lab_wait = now_lab
		reserve_tech = research == null and now_lab - float(plan.opening.lab_wait) < 50.0 and funds < Facility.cost(_research) + 400.0
	else:
		plan.opening.erase("lab_wait")
	var soldiers := 0
	for squad: Node in squads:
		soldiers += (squad.call("alive") as Array).size()
	if is_instance_valid(barracks):
		for unit: int in barracks.get("queue"):
			soldiers += SupplyNet.men_for(_barracks, unit)
	var has_engineer := false
	var has_at := false
	for squad: Node in squads:
		for brain: Node in squad.call("alive"):
			var cls: Object = brain.get("body").get("cls")
			if cls != null and cls.get("repairs"):
				has_engineer = true
			if cls != null and cls.get("rockets"):
				has_at = true
	var repairs_needed := armour.any(func(hull: Node3D) -> bool:
		return float(hull.get("hp")) < float(hull.call("max_hp")) * 0.7 or hull.call("gear_damaged"))
	if repairs_needed and not has_engineer:
		_request_specialist(commander, supply, team, barracks, 4)
	elif not has_at and int(commander.call("_armour_threat", team)) > 0:
		_request_specialist(commander, supply, team, barracks, 2)
	elif not armour.is_empty() and squads.size() >= 3 and _can_queue(barracks) and int(commander.call("_class_count",team,SoldierClass.Kind.MORTAR)) == 0:
		var mortar := int(SoldierClass.Kind.MORTAR)
		var price := float(commander.call("_unit_cost",_barracks,mortar,team))
		if price > 0 and float(supply.call("balance", team, force)) >= price + 260.0 and commander.call("_unit_allowed",team,_barracks,mortar):
			supply.call("train_at",team,barracks,mortar,price)
	if bool(plan.opening.get("want_at", false)) and _can_queue(barracks) and not has_at:
		_request_specialist(commander, supply, team, barracks, 2)
		plan.opening.want_at = false
	if bool(plan.opening.get("want_carrier", false)) and _can_queue(factory) and float(supply.call("balance", team, force)) >= 1250.0:
		var model := Vehicle.Kind.MAXXPRO if int(game.call("faction_of", team)) == 0 else Vehicle.Kind.KOZAK
		var quote := float(commander.call("_unit_cost", _factory, model, team))
		if commander.call("_unit_allowed", team, _factory, model) and quote > 0.0 and supply.call("train_at", team, factory, model, quote):
			plan.opening.want_carrier = false
			plan.opening.carrier_after = float(game.get("sim_time")) + 120.0
	if plan.motorize:
		var lines := maxi(1, maxi(all_barracks.size(), all_factories.size()))
		for i in lines:
			var shed: Node = all_barracks[i] if i < all_barracks.size() else null
			var plant: Node = all_factories[i] if i < all_factories.size() else null
			var before_q := int(plant.call("queued")) if plant != null else 0
			_train_allied(game, supply, commander, team, force, base, shed, plant,
				squads.size(), soldiers, armour.size() + queued_armour, tank_count, team_aa, arty_count, enemy_air, aa_kinds, aggr, reserve_tech)
			if plant != null and int(plant.call("queued")) > before_q:
				var queued: int = plant.get("queue").back()
				queued_armour += 1
				team_aa += int(queued in aa_kinds)
				arty_count += int(queued in arty_kinds)
				tank_count += int(queued in tank_kinds)
	elif plan.defences and soldiers < 15 and _can_queue(barracks):
		_train_infantry(supply, commander, team, force, barracks)
	if _can_queue(pad):
		var aircraft := -1
		if not supply.call("hinds_over_pads", team, force):
			aircraft = int(commander.call("pad_aircraft", team))
		elif Bomber.enabled and supply.call("tech_open", team) and int(supply.call("strikes_ready", team)) == 0:
			aircraft = SupplyNet.AIRSTRIKE_UNIT
		if aircraft >= 0 and commander.call("_unit_allowed", team, Facility.Kind.HELIPAD, aircraft):
			var price := float(commander.call("_unit_cost", Facility.Kind.HELIPAD, aircraft, team))
			if price > 0.0 and float(supply.call("balance", team, force)) >= price + 175.0:
				supply.call("train_at", team, pad, aircraft, price)
	supply_script.set("ordering_force", previous)
	for tank298: Vehicle in armour:
		if tank298.is_tank():
			_tank_stance298(tank298,enemies,float(game.get("sim_time")))
	if plan.motorize:
		_opening.advance_drives(self, game, commander, team, force, base, plan.front as Node3D, enemies)

	for station: Node3D in friendly:
		_service_armour(armour, squads, station.global_position)
	for hull: Node3D in armour:
		if hull.call("factory_departing") or hull.has_meta("community_service") or hull.get_meta("community_planned_drive","") == "face298":
			continue
		var refuge: Node3D
		var distance := INF
		for station in friendly:
			var d := hull.global_position.distance_squared_to(station.global_position)
			if d < distance and _nearest_enemy(station.global_position, enemies, 65.0).is_empty():
				refuge = station
				distance = d
		if refuge == null:
			continue
		var heavy: bool = hull.call("is_tank") or int(hull.get("variant")) == 12075 or int(hull.get("kind")) in [Vehicle.Kind.BMP, Vehicle.Kind.BRADLEY]
		var critical: bool = int(hull.get_meta("module296",0))>=2 or float(hull.get("hp")) < float(hull.call("max_hp")) * 0.38 or hull.get("tracks_dead")
		var safe := Vector3.INF
		if critical and (heavy or hull.get("aad") != null) and distance > 45.0 * 45.0:
			safe = refuge.global_position + refuge.global_position.direction_to(hull.global_position) * 20.0
		elif heavy:
			var foe := _nearest_enemy(hull.global_position, enemies, 44.0)
			if not foe.is_empty():
				safe = hull.global_position + (foe.pos as Vector3).direction_to(hull.global_position) * 36.0
		if safe.is_finite():
			var expires := float(hull.get_meta("community_reverse_until", 0.0))
			if float(game.get("sim_time")) >= expires:
				_reverse_script.call("order", [hull], PackedVector3Array([_clamp_arena(game, safe)]), _reverse_mode)
				hull.set_meta("community_reverse_until", float(game.get("sim_time")) + 5.0)
		elif hull.get("launcher") != null:
			hull.set_meta("community_battery_control", true)
			_run_allied_artillery(game, supply, team, hull, refuge.global_position, enemies, Time.get_ticks_msec())
	var builders: Array[Node] = []
	for squad: Node in squads:
		if not squad.has_meta("community_assault_squad") and free_for_work(squad):
			builders.append(squad)
	var mounted: Object = commander.get("mounted")
	if mounted != null:
		for held: Node in mounted.call("held", team):
			builders.erase(held)
	_guard_logistics(game, supply, team, force, friendly, builders, armour, enemies, improved)
	if plan.defences:
		_fortify(game, supply, team, force, plan.front as Node3D, builders, construction != null)
	if construction != null and (not plan.digger or not construction is Fob or construction.get("post")) and not builders.is_empty():
		_separate_builders(commander, construction, builders)
		_assign_builders(game, construction, builders)

	if not game.get("cfg").get_meta("community_opening_ai", {}).has(team):
		_command_allied_forces(game, supply, team, aggr, base, builders, armour, enemies, covered)


func _guard_logistics(game: Node, supply: Node, team: int, force: int, bases: Array[Node3D],
		squads: Array[Node], armour: Array[Node3D], enemies: Array[Dictionary], improved: bool) -> void:
	if squads.is_empty() or bases.is_empty():
		return
	var threat := _threatened_base(supply, team, enemies)
	var anchor := threat
	if not anchor.is_finite() and improved and squads.size() >= 3 and float(game.get("sim_time")) >= 360.0:
		var path: PackedVector3Array = supply.call("haul_path", bases[0])
		for i in range(1, path.size()):
			var distance := path[i].distance_to(bases[0].global_position)
			if distance < 30.0 or distance > 110.0:
				continue
			var edge := path[i] - path[i - 1]
			var flank := Vector3(edge.z, 0.0, -edge.x).normalized() * 16.0
			for side: float in [1.0, -1.0]:
				var candidate := _clamp_arena(game, path[i] + flank * side)
				if _clear_base_lane(supply, candidate, 9.0):
					anchor = candidate
					break
			if anchor.is_finite():
				break
	if not anchor.is_finite():
		return
	var guard: Node
	var nearest := 140.0 * 140.0
	for squad: Node in squads:
		var centre: Vector3 = squad.call("centre")
		var d := centre.distance_squared_to(anchor)
		if d < nearest and not squad.call("in_contact"):
			nearest = d
			guard = squad
	if guard == null:
		return
	squads.erase(guard)
	var detail: Array[Node] = [guard]
	if not threat.is_finite():
		_fortify(game, supply, team, force, bases[0], detail, false, anchor)
	if not detail.is_empty() and nearest > 18.0 * 18.0:
		var previous: Vector3 = guard.get_meta("community_guard_destination", Vector3.INF)
		var next_order := float(guard.get_meta("community_guard_recheck", 0.0))
		var time := float(game.get("sim_time"))
		if previous.distance_squared_to(anchor) > 12.0 * 12.0 or time >= next_order:
			guard.call("order_move", anchor)
			guard.set_meta("community_guard_destination", anchor)
			guard.set_meta("community_guard_recheck", time + 8.0)
	for hull: Node3D in armour:
		if improved and hull.get("aad") != null and not hull.call("has_orders") and not hull.has_meta("community_service") \
				and hull.global_position.distance_to(anchor) > 30.0 and hull.global_position.distance_to(anchor) < 105.0:
			hull.call("order_to", anchor)
			break


static func _better_training_site(candidate: Node3D, current: Node3D) -> bool:
	if current == null:
		return true
	if not _can_queue(candidate, 2):
		return false
	return not _can_queue(current, 2) or int(candidate.call("queued")) < int(current.call("queued"))


func _separate_builders(commander: Node, construction: Node3D, squads: Array[Node]) -> void:
	for squad: Node in squads:
		if squad.has_meta("community_construction_detail"):
			return
	var best: Node
	var distance := INF
	for squad: Node in squads:
		var men: Array = squad.call("alive")
		if men.size() < 6 or squad.call("in_contact"):
			continue
		var dist: float = construction.global_position.distance_squared_to(squad.call("centre"))
		if dist < distance:
			distance = dist
			best = squad
	if best == null:
		return
	var workers: Array = []
	for brain: Node in best.call("alive"):
		var body: Soldier = brain.get("body")
		if brain != best.get("leader") and not body.downed and not body.stowed() and not body.cls.repairs:
			workers.append(brain)
			if workers.size() >= 2:
				break
	if workers.size() < 2:
		return
	var war: Object = commander.get("war")
	var party: Node = war.call("party_of", int(best.get("team")), workers, construction.global_position, "construction detail")
	if is_instance_valid(party):
		party.set_meta("community_construction_detail", true)
		squads.append(party)


func _request_specialist(commander: Node, supply: Node, team: int, shed: Node, card: int) -> void:
	if not _can_queue(shed) or _cards == null:
		return
	var unit := int(_cards.call("unit_of", card))
	if commander.call("_unit_allowed", team, _barracks, unit):
		var cost := float(commander.call("_unit_cost", _barracks, unit, team))
		if cost > 0.0:
			supply.call("train_at", team, shed, unit, cost)


func _service_armour(hulls: Array[Node3D], squads: Array[Node], home: Vector3) -> void:
	for hull: Node3D in hulls:
		if hull.global_position.distance_squared_to(home) > 75.0 * 75.0:
			continue
		var crew := hull.get("crew") as Node
		var driver := crew != null and bool(crew.call("wants", 0))
		var repair := float(hull.get("hp")) < float(hull.call("max_hp")) * 0.98 or bool(hull.call("gear_damaged"))
		if not driver and not repair:
			if hull.has_meta("community_service"):
				hull.remove_meta("community_service")
			continue
		var best: Node
		var best_squad: Node
		var nearest := INF
		for squad: Node in squads:
			for brain: Node in squad.call("alive"):
				var body := brain.get("body") as Node3D
				var cls: Object = body.get("cls")
				if cls == null or not cls.get("repairs") or brain.call("in_danger") or brain.get("suspended"):
					continue
				var job: Object = brain.call("hull_errand")
				if job != null and job != hull:
					continue
				var distance := body.global_position.distance_squared_to(hull.global_position)
				if distance < nearest:
					best = brain
					best_squad = squad
					nearest = distance
		if best == null:
			continue
		squads.erase(best_squad)
		hull.set_meta("community_service", true)
		if best.call("hull_errand") == hull:
			continue
		var body := best.get("body") as Node3D
		if repair:
			var point: Vector3 = hull.call("repair_point", body.global_position)
			if body.global_position.distance_to(point) > 2.0:
				best_squad.call("order_move", point)
			else:
				best.call("repair", hull)
		elif best.call("crew_order", hull, 0):
			(crew.get("filler") as Array)[0] = body


func _force_matches(node: Node, team: int, force: int) -> bool:
	var owner := int(node.get("force"))
	if owner == force:
		return true
	var sides: Array = _session.get("human_sides")
	return owner < 0 and force == 0 and team >= 0 and team < sides.size() and not sides[team]

func _owns(node: Node, team: int, force: int) -> bool:
	return is_instance_valid(node) and node.get("team") == team and _force_matches(node, team, force) and float(node.get("hp")) > 0.0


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
		var distance: float = work.distance_squared_to(squads[i].call("centre")) / mini(4, (squads[i].call("alive") as Array).size())
		if squads[i].has_meta("community_construction_detail"):
			distance *= 0.15
		if (squads[i].call("alive") as Array).any(func(m: Node): return m.get("build_ordered") and m.get("build_job_at") == work):
			index = i
			nearest = 0.0
			break
		if distance < nearest:
			nearest = distance
			index = i
	var workers: Node = squads.pop_at(index)
	if nearest > 55.0 * 55.0 and squads.size() >= 2:
		var escort: Node = squads[0]
		for candidate: Node in squads:
			if work.distance_squared_to(candidate.call("centre")) < work.distance_squared_to(escort.call("centre")):
				escort = candidate
		squads.erase(escort)
		escort.call("order_move", work + Vector3(7, 0, 5))
	workers.set("player", false)
	workers.set_meta("community_build_until", float(game.get("sim_time")) + 5.0)
	for brain: Node in workers.call("alive"):
		if not brain.get("build_ordered") or brain.get("build_job_at") != work:
			brain.call("order_build_at", work)


func _scan_enemies(game: Node, supply: Node, team: int) -> Array[Dictionary]:
	if _team_contacts.has(team):
		return _team_contacts[team]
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
	_team_contacts[team] = out
	if anchors.is_empty():
		return out
	# Sample anchors stride to keep scan fast in huge battles
	var stride := maxi(1, anchors.size() / 40)
	for v: Node3D in game.get("vehicles"):
		if not is_instance_valid(v) or v.get("dead") or v.get("team") == team or v.get("heli") != null:
			continue
		var pos := v.global_position
		if _near_any(pos, anchors, stride, 250.0):
			out.append({"pos": pos, "unit": v, "armour": not v.call("is_logistics"), "weight": 3.0 if not v.call("is_logistics") else 1.5})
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
			var cls: Object = s.get("cls")
			out.append({"pos": pos, "unit": s, "infantry": true, "armour": false, "weight": 2.5 if cls != null and cls.get("rockets") else 1.0})
	for field: String in ["facilities","posts","fobs"]:
		for site: Node3D in supply.get(field):
			if is_instance_valid(site) and site.get("team") != team and site.get("hp") > 0 and _near_any(site.global_position,anchors,stride,220.0):
				out.append({"pos":site.global_position,"unit":site,"armour":false,"weight":3.5})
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
		if hull.has_meta("community_lift"):
			var trip: Dictionary = hull.get_meta("community_lift")
			var bay: Node = hull.get("bay")
			var destination: Vector3 = trip.goal
			var rider: Node = instance_from_id(trip.squad) if is_instance_id_valid(trip.squad) else null
			if not is_instance_valid(rider) or bay == null:
				hull.remove_meta("community_lift")
			elif hull.global_position.distance_to(destination) < 30.0 or now > int(trip.until) or not _nearest_enemy(hull.global_position,enemies,72.0).is_empty():
				bay.call("unload", hull.global_position)
				hull.remove_meta("community_lift")
			else:
				squads.erase(rider)
				if int(bay.call("aboard")) >= int(trip.count) or now >= int(trip.depart):
					if int(bay.call("aboard")) == 0:
						hull.remove_meta("community_lift")
					elif not hull.call("has_orders") or (hull.call("order_point") as Vector3).distance_to(destination) > 20.0:
						hull.call("order_to", destination)
				continue
		if hull.call("factory_departing") or hull.has_meta("community_service") or hull.get_meta("community_planned_drive","") == "face298":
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
		var damaged: bool = int(hull.get_meta("module296",0))>=2 or (max_hp > 0.0 and float(hull.get("hp")) < max_hp * 0.38) \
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
				var previous: Dictionary = _unit_commit.get(hid, {})
				if previous.get("mode") == "kite" and now < int(previous.get("until", 0)):
					front_armour_goals.append(epos)
					continue
				_reverse_script.call("order", [hull], PackedVector3Array([kite]), _reverse_mode)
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
		if base_threat.is_finite() and pos.distance_to(base_threat) < 155.0:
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
		var damaged: bool = int(hull.get_meta("module296",0))>=2 or (max_hp > 0.0 and float(hull.get("hp")) < max_hp * 0.38) \
			or (hull.has_method("gear_damaged") and bool(hull.call("gear_damaged")))
		if damaged and home_pos.is_finite():
			var retreat := _clamp_arena(game, home_pos + (pos - home_pos).normalized() * 18.0)
			if pos.distance_to(retreat) > 22.0 and (not hull.call("has_orders") or (hull.call("order_point") as Vector3).distance_to(retreat) > 24.0):
				hull.call("order_to", retreat)
			continue
		var front_ref := front_armour_goals[aa_hulls.find(hull) % front_armour_goals.size()] if not front_armour_goals.is_empty() else _objective(supply, team, pos, covered, aggr)
		if front_ref.is_finite():
			var back_dir := home_pos - front_ref
			back_dir.y = 0.0
			back_dir = back_dir.normalized() if back_dir.length_squared() > 1.0 else Vector3.BACK
			var slot := aa_hulls.find(hull)
			var offset := Vector3(-back_dir.z, 0.0, back_dir.x) * (float(slot % 3 - 1) * 14.0)
			var aa_anchor := _clamp_arena(game, front_ref + back_dir * (48.0 + 12.0 * float(slot / 3)) + offset)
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
		elif base_threat.is_finite() and defenders_sent < maxi(1,squads.size()/3) and centre.distance_to(base_threat) < 150.0:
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
				# Let the native infantry brain fight from its chosen cover within effective range.
				if to_foe.length() <= 65.0:
					if rec.get("mode", "") != "hold":
						for brain: Node in squad.call("alive"):
							brain.call("hold_here")
						_unit_commit[sid] = {"goal": centre, "until": now + 4000, "mode": "hold"}
					if now < int(_unit_commit[sid].until):
						continue
				target = _objective(supply, team, centre, covered, aggr) if to_foe.length() <= 65.0 else _clamp_arena(game, epos - to_foe.normalized() * 52.0)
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
			if centre.distance_to(target) > 130.0 and _nearest_enemy(centre, enemies, 85.0).is_empty():
				var reserved := false
				for hull: Node3D in combat_hulls:
					var bay: Node = hull.get("bay")
					var members: Array = squad.call("alive")
					if bay == null or hull.has_meta("community_lift") or hull.global_position.distance_to(centre) > 22.0 or int(bay.call("inside_capacity")) < 2 or int(bay.call("free_seats")) < members.size():
						continue
					var boarding := 0
					for brain: Node in members:
						if bay.call("order_aboard", brain.get("body")):
							boarding += 1
					if boarding > 0:
						hull.call("stop")
						hull.set_meta("community_lift", {"squad": sid, "goal": target, "depart": now + 14000, "until": now + 95000, "count": boarding})
						reserved = true
						break
				if reserved:
					continue
			var previous_goal: Vector3 = squad.get("objective")
			if leaving_construction or not previous_goal.is_finite() or previous_goal.distance_squared_to(target) > 49.0:
				squad.call("order_move", target)
			covered[target] = int(covered.get(target, 0)) + 1


class ContactDensity extends RefCounted:
	var points := PackedVector3Array()
	var weights := PackedFloat64Array()
	var scores: Array[float] = []

	# A 35 m cell contains every possible neighbour in its surrounding 3 x 3 cells.
	# Construct all buckets on the main thread and never resize shared arrays in workers.
	var bins := {}
	var keys: Array[Vector2i] = []
	var nearby := {}

	func score_range(chunk: int, width: int) -> void:
		for i in range(chunk * width, mini((chunk + 1) * width, points.size())):
			var at := points[i]
			var score := weights[i]
			if bins.is_empty():
				for j in points.size():
					if at.distance_squared_to(points[j]) < 1225.0: score += weights[j]
			else:
				for bucket: Array in nearby[keys[i]]:
					for j: int in bucket:
						if at.distance_squared_to(points[j]) < 1225.0: score += weights[j]
			scores[i] = score

	func fill(contacts: Array[Dictionary]) -> void:
		var spatial := contacts.size() >= 96
		for contact in contacts:
			var pos: Vector3 = contact.pos
			if spatial:
				var cell := Vector2i(floori(pos.x / 35.0), floori(pos.z / 35.0))
				if not bins.has(cell): bins[cell] = []
				bins[cell].append(points.size())
				keys.append(cell)
			points.append(pos)
			weights.append(contact.weight)
		for cell: Vector2i in bins:
			var neighbours: Array = []
			for dz in range(-1,2):
				for dx in range(-1,2):
					var key := cell + Vector2i(dx,dz)
					if bins.has(key): neighbours.append(bins[key])
			nearby[cell] = neighbours
		scores.resize(points.size())
		var chunks := 4 if spatial else 0
		if chunks >= 2 and OS.get_processor_count() >= 4:
			var width := ceili(float(points.size()) / chunks)
			var task := WorkerThreadPool.add_group_task(score_range.bind(width), chunks, chunks, false, "AI contact density")
			WorkerThreadPool.wait_for_group_task_completion(task)
		else:
			score_range(0,points.size())
		for i in contacts.size():
			contacts[i]["density"] = scores[i]

func _run_allied_artillery(game: Node, supply: Node, team: int, hull: Node3D,
		home_pos: Vector3, enemies: Array[Dictionary], now: int) -> void:
	var launcher := hull.get("launcher") as Node
	if not is_instance_valid(launcher):
		return
	var hid := hull.get_instance_id()
	# Keep artillery safely positioned near rear base
	var pos := hull.global_position
	var previous_hp := float(hull.get_meta("community_battery_hp",hull.get("hp")))
	var hp := float(hull.get("hp"))
	hull.set_meta("community_battery_hp",hp)
	if previous_hp-hp > 4.0 and home_pos.is_finite():
		if launcher.has_method("cease"):
			launcher.call("cease")
		hull.call("order_to",_clamp_arena(game,pos.lerp(home_pos,0.4)+Vector3(18,0,12)))
		_arty_next[hid] = now+6000
		return
	var near_foe := _nearest_enemy(pos, enemies, 130.0, false)
	if not near_foe.is_empty() and home_pos.is_finite():
		var safe := _clamp_arena(game, home_pos + (pos - (near_foe["pos"] as Vector3)).normalized() * 22.0)
		if pos.distance_to(safe) > 18.0:
			hull.call("order_to", safe)
		return
	if now < int(_arty_next.get(hid, 0)) or bool(launcher.call("busy")):
		return
	var target := Vector3.INF
	var clustered_infantry := false
	var allies: Array[Vector3] = []
	for squad: Squad in game.get("squads"):
		if is_instance_valid(squad) and squad.team == team:
			allies.append(squad.centre())
	for v: Vehicle in game.get("vehicles"):
		if is_instance_valid(v) and not v.dead and v.team == team:
			allies.append(v.global_position)
	if not enemies.is_empty():
		# All batteries share this team's contact snapshot until the next scan.
		if not enemies[0].has("density"):
			ContactDensity.new().fill(enemies)
		var best_score := -1.0
		for e: Dictionary in enemies:
			var p: Vector3 = e["pos"]
			if pos.distance_to(p) < 120.0 or _near_any(p, allies, 1, 25.0):
				continue
			var score := float(e["density"])
			if score > best_score:
				best_score = score
				target = p
				clustered_infantry = bool(e.get("infantry", false)) and score >= 3.0
	if not target.is_finite():
		var flags: Object = supply.get("points")
		if is_instance_valid(flags):
			for flag in flags.get("points"):
				var holder := int(flag.get("holder"))
				if holder >= 0 and holder != team:
					var at: Vector3 = flag.get("at")
					if pos.distance_to(at) >= 120.0 and not _near_any(at, allies, 1, 25.0):
						target = at
						break
	if target.is_finite():
		var reach := float(launcher.call("reach_max")) if launcher.has_method("reach_max") else INF
		if pos.distance_to(target) > reach:
			if Engine.has_meta("plots293"):
				return
			var stand := _clamp_arena(game, target + target.direction_to(pos) * reach * 0.82)
			if not hull.call("has_orders") or (hull.call("order_point") as Vector3).distance_to(stand) > 25.0:
				hull.call("order_to", stand)
			return
		if launcher.has_method("deployed_or_deploying") and not launcher.call("deployed_or_deploying"):
			launcher.call("deploy")
			return
		if launcher.has_method("refusal") and not str(launcher.call("refusal", target)).is_empty():
			return
		var sheaf := float(launcher.call("min_sheaf")) if launcher.has_method("min_sheaf") else 14.0
		var salvo := 4 if int(hull.get("kind")) == _grad else 3
		var fired := false
		if clustered_infantry and launcher.has_method("fire_air_mission"):
			fired = bool(launcher.call("fire_air_mission", target, sheaf))
		elif clustered_infantry and launcher.get("fuze_air") != null:
			var old_fuze := bool(launcher.get("fuze_air"))
			launcher.set("fuze_air", true)
			fired = bool(launcher.call("fire_mission", target, sheaf, salvo, false))
			if not fired:
				launcher.set("fuze_air", old_fuze)
		else:
			fired = bool(launcher.call("fire_mission", target, sheaf, salvo, false))
		if fired:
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
	if covered.has("sector"):
		return covered["sector"]
	var target := Vector3.INF
	var distance := INF
	var flags: Object = supply.get("points")
	var aggr_idx := clampi(aggr if aggr >= 0 else _allied_ai, 0, 3)
	var defence_weights: Array[float] = [120.0, 80.0, 45.0, 32.0]
	if is_instance_valid(flags):
		var targets: Array = flags.get("points").duplicate()
		var game: Node = supply.get("game")
		var forward: Vector3 = game.call("inward_of",team)
		var side := Vector3(-forward.z,0,forward.x)
		targets.sort_custom(func(a: Object,b: Object): return (a.get("at") as Vector3).dot(side) < (b.get("at") as Vector3).dot(side))
		var group := int(covered.get("groups",0))
		covered["groups"] = group+1
		var lane := posmod(int(covered.get("force",0)) + group/2, maxi(1,targets.size()))
		for index in targets.size():
			var flag: Object = targets[index]
			var ours: bool = flag.get("holder") == team
			var contested: bool = ours and int(flag.get("capture_team")) >= 0 and int(flag.get("capture_team")) != team
			if ours and not contested:
				continue
			var at: Vector3 = flag.get("at")
			var defence: float = defence_weights[aggr_idx] if contested else 0.0
			var load_count := 0
			for goal: Variant in covered:
				if goal is Vector3 and goal.distance_squared_to(at) < 48.0*48.0:
					load_count += int(covered[goal])
			var next := origin.distance_to(at) * 0.35 + 180.0 * load_count + (0.0 if lane == index else 145.0) - defence
			if next < distance:
				distance = next
				target = at
	if not target.is_finite():
		for base: Node3D in supply.get("fobs"):
			if not is_instance_valid(base) or base.get("team")==team or not base.get("built"):
				continue
			var value := origin.distance_to(base.global_position) + 180.0*int(covered.get(base.global_position,0))
			if value < distance:
				distance = value
				target = base.global_position
	return target


func _clear_base_lane(supply: Node, at: Vector3, clearance: float) -> bool:
	var p := Vector2(at.x, at.z)
	for base: Node3D in supply.get("fobs"):
		if not is_instance_valid(base) or float(base.get("hp")) <= 0.0:
			continue
		var origin := Vector2(base.global_position.x, base.global_position.z)
		if origin.distance_to(p) < 15.0 + clearance:
			return false
		var link: Dictionary = supply.get("links").get(base.get_instance_id(), {})
		var roads: Array = link.get("roads", [])
		for road in roads:
			var a: Vector2 = road.a
			var b: Vector2 = road.b
			if a != b and Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < clearance:
				return false
		if roads.is_empty():
			var gates: Array = supply.get("gates")
			var team := int(base.get("team"))
			if team >= 0 and team < gates.size():
				var gate: Vector3 = gates[team]
				var end := Vector2(gate.x, gate.z)
				if end.is_finite() and end != origin and Geometry2D.get_closest_point_to_segment(p, origin, end).distance_to(p) < clearance:
					return false
	for shed: Node3D in supply.get("facilities"):
		if is_instance_valid(shed) and shed.global_position.distance_to(at) < clearance + 8.0:
			return false
	return true


func _place_shed(game: Node, supply: Node, commander: Node, bases: Array[Node3D], team: int, kind: int) -> Node3D:
	if kind < 0 or bases.is_empty():
		return null
	var at: Vector3 = commander.call("_ring_site", team, kind, bases)
	if at.is_finite() and _clear_base_lane(supply, at, 12.0):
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
			if not _clear_base_lane(supply, p, 12.0):
				continue
			var built: Node3D = supply.call("build_facility", p, team, kind)
			if built != null:
				return built
	return null


func _place_allied_outpost(game: Node, supply: Node, bases: Array[Node3D], team: int, force: int) -> Node3D:
	var seat := Vector2i(team, force)
	var now := float(game.get("sim_time"))
	if now < float(_post_next.get(seat, 0.0)):
		return null
	_post_next[seat] = now + 12.0
	var link := load("res://scripts/logistics/outpost_link.gd") as Script
	var forward: Vector3 = _operations.direction(game, team, force, bases[0].global_position)
	if Engine.has_meta("plots293"):
		for sign_side in [1.0,-1.0]:
			for distance in [40.0,34.0,46.0]:
				forward = -bases[0].global_position.normalized()
				var site := bases[0].global_position+forward*float(distance)+forward.cross(Vector3.UP)*float(sign_side)*22.0
				var result: Node3D = supply.call("build_outpost",site,team,Vector2(forward.x,forward.z),bases[0])
				if result!=null:
					return result
		return null
	for base: Node3D in bases:
		if not link.call("feeds", base):
			continue
		var inner := float(link.call("nearest_m",base)) + 1.0
		var outer := float(link.call("reach",base)) - 1.0
		for distance: float in [lerpf(inner,outer,0.55),outer,inner,lerpf(inner,outer,0.27),lerpf(inner,outer,0.8)]:
			for offset: float in [0.78, -0.78, 1.05, -1.05, 0.0, 0.52, -0.52, 1.57, -1.57, 2.1, -2.1]:
				var dir := forward.normalized().rotated(Vector3.UP, offset)
				var site := _clamp_arena(game, base.global_position + dir * distance)
				site.y = SupplyNet.ground_y(site)
				if str(supply.call("outpost_error", site, team)) == "" and str(link.call("why_not", game, site, team, base)) == "":
					var outpost := supply.call("build_outpost", site, team, Vector2(dir.x, dir.z), base) as Node3D
					if outpost != null:
						return outpost
	return null


func _expand_allied_fob(game: Node, supply: Node, bases: Array[Node3D], team: int, force: int, enemies: Array[Dictionary]) -> Node3D:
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
	var inward: Vector3 = _operations.direction(game, team, force, anchor)
	var base_ang := atan2(inward.z, inward.x) if inward.length_squared() > 0.01 else 0.0
	for dist: float in [spacing + 14.0, spacing + 42.0, spacing + 76.0, spacing + 115.0]:
		for step in 16:
			var offset := float((step + 1) / 2) * (TAU / 16.0) * (1.0 if step % 2 == 0 else -1.0)
			var ang := base_ang + offset
			var cand := _clamp_arena(game, Vector3(anchor.x + cos(ang) * dist, 0.0, anchor.z + sin(ang) * dist))
			if not _nearest_enemy(cand, enemies, 95.0).is_empty():
				continue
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
		armour: int, tank_count: int, aa_count: int, arty_count: int, enemy_air: bool, aa_kinds: Array[int], aggr: int,
		reserve_tech: bool) -> void:
	if _infantry_only(game, team, force):
		if soldiers < 24 + 6 * aggr:
			_train_infantry(supply, commander, team, force, barracks)
		return
	var short_on_infantry := soldiers < 7
	if short_on_infantry:
		_train_infantry(supply, commander, team, force, barracks)
	if reserve_tech:
		return

	var armour_goal := ARMOUR_TARGET + (aggr - 1) * 2
	var balance := float(supply.call("balance", team, force))
	armour_goal += 2 if balance >= 1200.0 else 0
	# While the first production line comes online, buy only emergency
	# replacements. A fixed infantry floor protects the existing push.
	var saving_for_vehicle := armour == 0 and base != null and (
		is_instance_valid(factory) or bool(commander.call("_may_build", team, _factory)))

	if armour < armour_goal and _tank >= 0 and _carrier >= 0:
		var fac_id := int(game.call("faction_of", team))
		var has_radar_opt := _faction_script != null and bool(_faction_script.call("has_radar", fac_id))
		var fac_ready := _can_queue(factory, 2)
		var radar_ready := has_radar_opt and supply.call("radar_of", team) != null
		var radar_cost := 0.0 if radar_ready else RtsSettings.cost(CommandLayer.Tool.RADAR)

		if fac_ready or radar_ready or (has_radar_opt and squads >= 2):
			var seat := Vector2i(team, force)
			var cycle := int(_vehicle_cycle.get(seat, 0))
			var roles: Array[int] = []
			var aa_goal := 2 + int(enemy_air) if armour >= 2 else int(enemy_air)
			var late := float(game.get("sim_time")) >= 540.0
			if tank_count == 0 and supply.call("tech_open",team) and (armour > 0 or balance >= 1400.0):
				roles = [_tank, _carrier]
			elif armour == 0:
				roles = [_carrier, _tank]
			elif aa_count < aa_goal and _sam >= 0 and (enemy_air or tank_count > 0):
				roles = [_sam, _tank, _carrier]
			elif armour >= 2 and arty_count < (2 if balance >= 1800.0 else 1) and (_artillery >= 0 or _grad >= 0):
				if _artillery >= 0:
					roles.append(_artillery)
				if _grad >= 0:
					roles.append(_grad)
				roles.append_array([_tank, _carrier])
			elif armour >= 2 and cycle % 4 == 2 and balance >= 850.0:
				roles = [_carrier, _tank]
			elif late or tank_count <= armour / 2:
				roles = [_tank, _carrier]
			else:
				roles = [_carrier, _tank] if (cycle % 2 == 0) else [_tank, _carrier]

			var ordered := false
			var cheapest_wanted := INF
			var supply_script := supply.get_script() as Script
			for role: int in roles:
				var variants := 4 if role == _carrier else 2
				var candidates: Array[int] = []
				var china: bool = Engine.get_meta("community_china_teams", PackedByteArray()).has(team)
				for v_idx in variants:
					var model := int(game.call("rts_hull_kind", role, team, (cycle + v_idx) % variants, true))
					if china and model == Vehicle.Kind.BTR:
						model = Vehicle.Kind.BMP
					if not candidates.has(model):
						candidates.append(model)
				if role == _carrier and _faction_script != null:
					for light: int in [Vehicle.Kind.MAXXPRO, Vehicle.Kind.KOZAK]:
						if not candidates.has(light) and (bool(_faction_script.call("fields", fac_id, light)) or (china and light == Vehicle.Kind.KOZAK)):
							candidates.append(light)
				var picked_kind := -1
				var picked_cost := INF
				var picked_call := false
				var rich := balance >= 850.0 or late
				if role == _carrier and rich:
					var mech := Vehicle.Kind.BMP if china or fac_id == 1 else Vehicle.Kind.BRADLEY
					var heavy_kind := Vehicle.Kind.BRADLEY if fac_id == 1 and not china and (cycle >> 2) % 2 == 0 and supply.call("tech_open", team) else mech
					candidates.erase(heavy_kind)
					candidates.push_front(heavy_kind)
				if role == _tank and china:
					var chinese_kind := Vehicle.Kind.T72 if tank_count % 2 == 1 else Vehicle.Kind.T90
					candidates.erase(chinese_kind)
					candidates.push_front(chinese_kind)
				if late and balance >= 1800 and role in [_artillery, _grad] and cycle % 3 == 0:
					candidates.push_front(Vehicle.Kind.SCUD if china or cycle % 2 == 0 else Vehicle.Kind.TOS)
				if not rich and role == _carrier:
					candidates.sort_custom(func(a: int, b: int) -> bool:
						return float(commander.call("_unit_cost", _factory, a, team)) < float(commander.call("_unit_cost", _factory, b, team)))
				var role_floor := INF
				for kind: int in candidates:
					if kind < 0 or _fire_at_cap(team, _factory, kind) or (kind in aa_kinds and aa_count >= mini(aa_goal, 3)):
						continue
					var calls_in := _faction_script != null and bool(_faction_script.call("calls_in", fac_id, kind))
					if calls_in and not radar_ready and (not has_radar_opt or squads < 2):
						continue
					if not calls_in and not fac_ready:
						continue
					if not bool(commander.call("_unit_allowed", team, _factory, kind)):
						continue
					var cost := float(commander.call("_unit_cost", _factory, kind, team))
					if cost <= 0.0:
						continue
					var total := cost + radar_cost if calls_in else cost
					role_floor = minf(role_floor, total)
					cheapest_wanted = minf(cheapest_wanted, total)
					if total <= balance:
						if supply_script.has_method("men_for") and not bool(supply.call("has_men", team, supply_script.call("men_for", _factory, kind))):
							continue
						if calls_in and radar_ready and str(supply.call("tank_call_error", team, kind)) != "":
							continue
						picked_kind = kind
						picked_cost = cost
						picked_call = calls_in
						break
				if picked_kind >= 0:
					if picked_call:
						if radar_ready or _ensure_allied_radar(game, supply, base, team, balance):
							ordered = bool(supply.call("call_tank", team, picked_kind, picked_cost))
						balance = float(supply.call("balance", team, force))
					else:
						ordered = bool(supply.call("train_at", team, factory, picked_kind, picked_cost))
					if ordered:
						_vehicle_cycle[seat] = cycle + 1
						break
				# One cheap carrier is enough to cover the opening. Keep
				# saving for the next armour or fire-support role instead of
				# turning every deposit into another light transport.
				if role == roles[0] and role != _carrier and armour > 0 and not short_on_infantry and role_floor < INF and balance < role_floor:
					break
			# Reserve budget so barracks doesn't starve the factory before a vehicle is affordable!
			if not ordered and cheapest_wanted < INF and balance < cheapest_wanted:
				saving_for_vehicle = not short_on_infantry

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

func free_squad(squad: Node) -> bool:
	var now := float(get_tree().current_scene.get("sim_time"))
	return not squad.has_meta("community_construction_detail") and free_for_work(squad) and float(squad.get_meta("community_build_until", 0.0)) <= now

func free_for_work(squad: Node) -> bool:
	var now := float(get_tree().current_scene.get("sim_time"))
	return maxf(float(squad.get_meta("community_opening_rush_until", 0.0)), float(squad.get_meta("community_raid_until", 0.0))) <= now

func sector_orders(commander: Node, team: int, free: Array) -> void:
	var force := maxi(0, SupplyNet.ordering_force)
	if _opening.is_motorized(team, force):
		_opening.plan_attacks(self, commander, team, force, free)
	_operations.assign_sector(self, commander, team, free)

func wave_squad_ready(squad: Node) -> bool:
	return squad.has_meta("community_wave_released")

func _wave_factor(number: int) -> float:
	return minf(3.2, pow(1.0 + float(_wave_settings[1]) / 100.0, float(maxi(0, number - 1)) * 0.72))

func _tick_wave(game: Node, supply: Node, team: int, seats: int, mask: int) -> void:
	var time := float(game.get("sim_time"))
	if not _waves.has(team):
		var general: Object = game.get("rts_commander").call("general", team)
		var bias: int = _wave_settings[-1]
		if bias > 0:
			general.set("plan_armour", float(general.get("plan_armour")) * (1.0 + 0.25 * bias))
			general.set("wants_grads", maxi(int(general.get("wants_grads")), bias))
			if bias == 2:
				general.set("plan_air", float(general.get("plan_air")) * 1.25)
		_waves[team] = {"number":0,"after":time + 15.0,"last_wave":time,"deployed":{},"support_after":time + 210.0}
		if _seconds > 0:
			_reward_seats(supply,team,seats,mask,_wave_settings[7],_wave_settings[8])
	var state: Dictionary = _waves[team]
	if int(state.number) >= 3 and time >= float(state.support_after):
		state.support_after = time + 100.0
		var support := float(_wave_settings[2]) * 0.35
		for force in seats:
			if (mask & (1 << force)) != 0 and float(supply.call("balance", team, force)) < support * 2.0:
				supply.call("credit", team, support, force)
	if time < float(state.after):
		return
	if state.number > 0 and time >= float(state.after) + 55.0 and not state.get("regrouped",false):
		# A later attack can combine reinforcements with surviving groups.
		state.deployed.clear()
		state.regrouped = true
	var fresh := {}
	var power := 0
	for squad: Node in game.get("squads"):
		if not is_instance_valid(squad) or squad.get("team") != team or state.deployed.has(squad.get_instance_id()):
			continue
		var alive: Array = squad.call("alive")
		if not alive.is_empty():
			fresh[squad.get_instance_id()] = true
			power += alive.size()
	for hull: Node3D in game.get("vehicles"):
		if is_instance_valid(hull) and hull.get("team") == team and not hull.get("dead") and not hull.call("is_logistics") and not state.deployed.has(hull.get_instance_id()):
			fresh[hull.get_instance_id()] = true
			power += 6
	var desired := ceili(7.0 * seats * _wave_factor(state.number+1) * _wave_settings[4] / 100.0)
	var goal := mini(desired,maxi(8, _unit_cap*seats))
	if power < goal and not (time - float(state.last_wave) >= 125.0 and power >= mini(4 * seats, ceili(goal * 0.4))):
		return
	state.deployed.merge(fresh)
	for id: int in fresh:
		var unit := instance_from_id(id)
		if is_instance_valid(unit):
			unit.set_meta("community_wave_released", true)
	state.number += 1
	state.last_wave = time
	state.after = time + clampf(42.0 - float(state.number), 32.0, 42.0)
	state.regrouped = false
	_reward_seats(supply,team,seats,mask,_wave_settings[2],_wave_settings[3])
	_wave_number = state.number
	_notice_until = Time.get_ticks_msec()+6500
	_send_countdown(0)

func _reward_seats(supply: Node,team: int,seats: int,mask: int,points: int,men: int) -> void:
	for force in seats:
		if mask & (1 << force):
			supply.call("credit",team,float(points),force)
			supply.call("credit_men",team,float(men),force)

func _fortify(game: Node,supply: Node,team: int,force: int,base: Node3D,squads: Array[Node],building: bool,guard_at: Vector3 = Vector3.INF) -> void:
	var trench: Node = game.get("trench")
	if trench == null or base == null:
		return
	var guard := guard_at.is_finite()
	var key := Vector2i(team,force + LobbyState.MAX_PLAYERS if guard else force)
	var record: Dictionary = _fieldworks.get(key,{})
	var time := float(game.get("sim_time"))
	var worker: Node = instance_from_id(record.worker) if is_instance_id_valid(int(record.get("worker",0))) else null
	if worker != null and squads.has(worker) and time < float(record.get("until",0)) and trench.call("staked",record.cell):
		squads.erase(worker)
		worker.set_meta("community_build_until", time + 5.0)
		for brain: Node in worker.call("alive"):
			if not brain.get("build_ordered"):
				brain.call("order_build_at",record.at)
		return
	if squads.size() < (1 if guard else (3 if building else 2)) or time < float(record.get("next",0)):
		return
	var front: Vector3 = _operations.direction(game, team, force, base.global_position)
	var at := base.global_position + front * 42.0
	var flags: Object = supply.get("points")
	if not guard and flags != null and not _operations.sectors.has(Vector2i(team,force)):
		for flag: Object in flags.get("points"):
			if flag.get("holder") == team and (flag.get("at") as Vector3).distance_to(base.global_position) > at.distance_to(base.global_position):
				at = flag.get("at")
	var serial := int(record.get("serial",0))
	at += Vector3(-front.z,0,front.x) * (8 + 5 * (serial % 5)) * (-1 if serial % 2 else 1)
	if guard:
		at = guard_at + front * (3.0 + 4.0 * float(serial % 4))
	var cell: Vector2i = trench.call("cell_of",at)
	at = trench.call("centre_of",cell)
	_fieldworks[key] = {"serial":serial+1,"next":time+8.0}
	if trench.call("staked",cell) or trench.call("blocked_at",at,2.0) or not _clear_base_lane(supply,at,9.0):
		return
	var tool: int = CommandLayer.Tool.TRENCH if serial % 3 == 0 else (CommandLayer.Tool.SANDBAGS if serial % 3 == 1 else CommandLayer.Tool.HMG)
	var cost := float(RtsSettings.cost(tool))
	if float(supply.call("balance",team,force)) < cost+120.0:
		return
	var made := false
	if tool == CommandLayer.Tool.TRENCH:
		made = bool(trench.call("plan",cell,team))
	elif tool == CommandLayer.Tool.SANDBAGS:
		made = bool(trench.call("plan_sandbags",at,team))
	else:
		made = bool(trench.call("plan_job",cell,TrenchNet.JOB_HMG,team))
	if not made:
		return
	if cost > 0:
		supply.call("spend",team,cost,force)
	worker = squads[0]
	for candidate: Node in squads:
		if at.distance_squared_to(candidate.call("centre")) < at.distance_squared_to(worker.call("centre")):
			worker = candidate
	squads.erase(worker)
	worker.set_meta("community_build_until", time + 5.0)
	for brain: Node in worker.call("alive"):
		brain.call("order_build_at",at)
	_fieldworks[key] = {"worker":worker.get_instance_id(),"cell":cell,"at":at,"until":time+65.0,"serial":serial+1,"next":time+(150.0 if guard else 36.0)}

# Authoritative ten-second ledger. One income per seat, never per extra FOB.
func _island_income(supply: Node, info: Dictionary, period: int) -> void:
	var points: Object = supply.get("points")
	var owner := -1
	if is_instance_valid(points) and not points.points.is_empty():
		owner = int(points.points[0].holder)
	var ammo := float(_session.get_meta("community_ammo_multiplier",1.0))
	var counts: Array = _session.get("side_forces")
	var computers: Array = _session.get("ai_forces")
	for key: Vector2i in info.seats:
		var team := key.x
		var force := key.y
		if team >= counts.size() or force >= int(counts[team]) or _three_sides.call("is_out",team):
			continue
		var home: Vector3 = info.seats[key]
		var depots: Array[Node3D] = []
		for f: Node3D in supply.get("fobs"):
			if not is_instance_valid(f) or not f.built or f.hp <= 0 or int(f.team) != team or maxi(int(f.force),0) != force:
				continue
			var diff := (f.global_position-home).abs()
			if maxf(diff.x,diff.z) <= float(info.side):
				depots.append(f)
		if depots.is_empty():
			continue
		var factor := 2.0 if team == owner else 1.0
		var rate := _side_income[team] if team < 2 else 1.0
		if (int(computers[team]) & (1 << force)) != 0:
			var pref: Dictionary = _seat_ai_prefs.get(key,{})
			rate *= float(pref.get("supply",100))/100.0
		else:
			rate *= _player_income
		var income := _cap_delivery(team,force,force+1,75.0*factor*rate,float(period*10))
		supply.call("credit",team,income,force)
		for depot in depots:
			depot.call("deliver",4.0*factor*ammo)


# One independent production queue and one route per seat. Native road-based
# headquarters logic is suspended only for the lifetime of this match.
func _plots_ai(game: Node, supply: Node, commander: Node, seat: Vector2i, squads: Array[Node]) -> void:
	var info: Dictionary = Engine.get_meta("plots293")
	if not info.seats.has(seat):
		return
	var home: Vector3 = info.seats[seat]
	var team := seat.x
	var force := seat.y
	var bases: Array[Node3D] = []
	var jobs: Array[Node3D] = []
	var buildings := {}
	var pads := 0
	for f: Node3D in supply.fobs:
		if _owns(f,team,force) and f.built and f.global_position.distance_to(home)<95.0:
			bases.append(f)
	if bases.is_empty():
		return
	for f: Node3D in supply.facilities:
		if not _owns(f,team,force):
			continue
		f.auto=false
		buildings[int(f.kind)] = f
		if int(f.kind)==Facility.Kind.HELIPAD:
			pads+=1
		if not f.built:
			jobs.append(f)
	var post: Node3D
	for f: Node3D in supply.posts:
		if _owns(f,team,force):
			post=f
			if not f.built:
				jobs.append(f)
	var foot_only := _infantry_only(game,team,force)
	var balance := float(supply.call("balance",team,force))
	var bridged := bool(info.bridges)
	var dir := -home.normalized()
	var across := dir.cross(Vector3.UP)
	var guard := home+dir*42.0+across*18.0
	var now := float(game.sim_time)
	var base := bases[0]
	var deployed := 0
	var air := 0
	var guns := 0
	var screens := 0
	var armour := 0
	var contacts := _scan_enemies(game,supply,team)
	var target := Vector3.INF
	var nearest := INF
	for key: Vector2i in info.seats:
		if key.x == team or _three_sides.call("is_out",key.x):
			continue
		var candidate: Vector3 = info.seats[key]
		if home.distance_to(candidate)<nearest:
			target=candidate
			nearest=home.distance_to(candidate)
	var owns_center: bool = is_instance_valid(supply.points) and not supply.points.points.is_empty() and int(supply.points.points[0].holder)==team
	var beach := -dir*38.0+across*22.0
	if owns_center and target.is_finite():
		beach=target-target.normalized()*44.0+target.normalized().cross(Vector3.UP)*21.0
	for sq: Node in squads:
		sq.player=false
	for v: Vehicle in game.vehicles:
		if not is_instance_valid(v) or v.dead or v.team!=team or not _force_matches(v,team,force):
			continue
		v.player=false
		if v.heli!=null:
			air+=1
			_opening.island_air(v,squads,home,beach,target,now,air)
		elif v.is_logistics() and v.kind!=_sam and v.aad==null:
			continue
		elif is_instance_valid(v.launcher):
			guns+=1
			if not v.factory_departing():
				var targets: Array[Dictionary] = contacts.duplicate()
				if contacts.is_empty() and target.is_finite():
					targets.append({"pos":target-target.normalized()*34.0,"density":1.0,"infantry":false})
				_run_allied_artillery(game,supply,team,v,home,targets,Time.get_ticks_msec())
		elif v.aad!=null or v.kind==_sam:
			screens+=1
			_opening.island_move(v,home+dir*24.0-across*22.0,now)
		else:
			armour+=1
			if v.is_tank() and _tank_stance298(v,contacts,now):continue
			var destination := guard
			if bridged:
				destination = _opening.island_route(v.global_position,home,target,owns_center,45.0)
			_opening.island_move(v,destination,now)
	var barracks: Node = buildings.get(_barracks)
	var factory: Node = buildings.get(_factory)
	var pad: Node = buildings.get(Facility.Kind.HELIPAD)
	var need := -1
	if barracks==null:
		need=_barracks
	elif not foot_only:
		if factory==null:
			need=_factory
		elif not buildings.has(_research):
			need=_research
		elif pad==null or (air>=1 and pads<2 and guns>0 and balance>800):
			need=Facility.Kind.HELIPAD
	if jobs.is_empty() and not squads.is_empty() and (need>=0 or post==null):
		var made: Node3D
		if post==null and barracks!=null and (bridged or need<0):
			made=_place_allied_outpost(game,supply,bases,team,force)
		if made==null and need>=0:
			made=_place_shed(game,supply,commander,bases,team,need)
		if made!=null:
			jobs.append(made)
	var local: Array[Node] = []
	for sq: Node in squads:
		if home.distance_to(sq.call("centre"))<92.0 and not sq.call("alive").any(func(m):return m.body.stowed() or m.body.downed):
			local.append(sq)
	if not jobs.is_empty() and not local.is_empty():
		var workers: Array[Node] = local.duplicate()
		_assign_builders(game,jobs[0],workers)
		for sq in local:
			if not workers.has(sq):
				squads.erase(sq)
				break
	elif not local.is_empty() and (post==null or not base.has_meta("plots_guard")):
		var detail: Array[Node]=[local[0]]
		_fortify(game,supply,team,force,base,detail,false,guard)
		if detail.is_empty():
			base.set_meta("plots_guard",true)
			squads.erase(local[0])
	if _can_queue(barracks) and (squads.size()<2 or (squads.size()<6 and (need<0 or balance>850.0))):
		_train_infantry(supply,commander,team,force,barracks)
	if not foot_only and factory!=null and factory.built and (need<0 or balance>850.0):
		var wanted: Array[int]=[]
		var general: Object = commander.call("general",team)
		general.wants_grads = maxi(int(general.wants_grads),int(supply.forces_of(team))*(1 if bridged else 3))
		if screens==0:
			wanted.append_array([_sam,_artillery,_grad])
		elif bridged and armour==0:
			wanted.append_array([Vehicle.Kind.BMP,Vehicle.Kind.BRADLEY,_tank])
		elif guns<(1 if bridged else 3):
			wanted.append_array([_artillery,_grad,Vehicle.Kind.SCUD])
		elif bridged and armour<4:
			wanted.append_array([_tank,Vehicle.Kind.T90,Vehicle.Kind.BMP,Vehicle.Kind.BRADLEY])
		if pad!=null and air<pads and (guns>0 or not bridged):
			_plots_train(supply,commander,team,pad,[Vehicle.Kind.BLACKHAWK,Vehicle.Kind.HIND] if air==0 else [Vehicle.Kind.HIND,Vehicle.Kind.BLACKHAWK])
		if _can_queue(factory):
			_plots_train(supply,commander,team,factory,wanted)
	for sq: Node in squads:
		if not free_squad(sq) or sq.call("alive").any(func(m):return m.body.stowed() or m.build_ordered):
			continue
		var p: Vector3 = sq.call("centre")
		var goal := guard + across*float(deployed%3)*5.0
		if p.distance_to(home)>95.0 and not bridged:
			goal=Vector3.ZERO if Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),info.hub) else p
		elif bridged and (deployed>0 or squads.size()==1 or p.distance_to(home)>95.0):
			goal=_opening.island_route(p,home,target,owns_center and deployed%3!=1,5.0)
		deployed+=1
		if p.distance_to(goal)>7.0 and (now>=float(sq.get_meta("plots_next",0.0)) or (sq.get_meta("plots_to",Vector3.INF) as Vector3).distance_to(goal)>12.0):
			sq.set_meta("plots_next",now+16.0)
			sq.set_meta("plots_to",goal)
			sq.call("order_move",goal)

func _plots_train(supply: Node, commander: Node, team: int, shed: Node, choices: Array) -> void:
	if not _can_queue(shed):
		return
	for kind: int in choices:
		if kind<0 or _fire_at_cap(team,shed.kind,kind) or not commander.call("_unit_allowed",team,shed.kind,kind):
			continue
		var cost:=float(commander.call("_unit_cost",shed.kind,kind,team))
		if cost>0 and supply.call("train_at",team,shed,kind,cost):
			return


# Use the engine's stationary steering. Do not rotate physics bodies directly.
func _tank_stance298(hull: Vehicle, enemies: Array[Dictionary], now: float) -> bool:
	if not hull.is_tank() or hull.dead or hull.net_puppet or hull.factory_departing() or hull.has_meta("community_service"):
		return false
	var held: bool = hull.get_meta("community_planned_drive","") == "face298"
	if hull.tracks_dead or hull.hp < hull.max_hp()*0.38 or int(hull.get_meta("module296",0)) >= 2 or hull.way_back != null or hull.pit != null:
		if held:
			_release_stance298(hull)
		return false
	var best := INF
	var choice: Node3D
	var last := int(hull.get_meta("stance_target298",0))
	var forward := -hull.global_basis.z.slide(Vector3.UP).normalized()
	for contact in enemies:
		var unit := contact.get("unit") as Node3D
		if not is_instance_valid(unit) or unit.get("dead") or not contact.get("armour",false):
			continue
		var offset := (unit.global_position - hull.global_position).slide(Vector3.UP)
		var distance := offset.length()
		if distance < 0.5 or distance > (169.0 if held else 150.0):
			continue
		var score := distance - 20.0 * forward.dot(offset / distance)
		if unit.get_instance_id() == last:
			score -= 32.0
		if score < best and unit is Vehicle and hull.sees_hull(hull.sight_point(),unit):
			best = score
			choice = unit
	if not is_instance_valid(choice):
		if held and now < float(hull.get_meta("stance_end298",0.0)):
			return true
		if held:
			_release_stance298(hull)
		return false
	var direction := (choice.global_position - hull.global_position).slide(Vector3.UP).normalized()
	hull.set_meta("stance_target298",choice.get_instance_id())
	hull.set_meta("stance_end298",now+2.5)
	hull.set_meta("community_planned_drive","face298")
	if hull.has_orders():
		hull.stop()
	if hull.can_face() and (not held or hull.face_dir == Vector3.INF or hull.face_dir.dot(direction) < 0.978):
		hull.face_dir = direction
	return true

func _release_stance298(hull: Vehicle) -> void:
	hull.face_dir = Vector3.INF
	hull.remove_meta("community_planned_drive")
	hull.remove_meta("stance_target298")
	hull.remove_meta("stance_end298")



