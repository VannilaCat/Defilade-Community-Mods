extends RefCounted

signal updated

enum Message { IDENTITY, READY, SEAT, COLOUR, STATE, NAME, FACTION }
enum Player { CONNECTING, UNREADY, READY }
enum Slot { OPEN, COMPUTER, CLOSED }
enum Mode { TWO_V_TWO, FOUR_WAY, THREE_V_THREE, FOUR_V_FOUR, FIVE_V_FIVE, SIX_WAY, EIGHT_WAY }
enum Map { VILLAGE, CENTRAL_CITY, DESERT_TOWNS, VILLAGES, COUNTRYSIDE, RIVERS, CORRIDOR, TWIN, DESERT_PLAIN, SNOW_VILLAGE, SMALL_PLOTS, DUNE_CITY, CAPITAL, ALLEYS }
enum Army { BLUE, RED, CHINA, REBELS }

enum ArchonRole { NONE = 0, PRODUCER = 1, FIGHTER = 2 }
var PREFIX := "DEFI_LOBBY_EA247_V8:"
const HOST := 1
const MAX_PLAYERS := 10
const OBSERVERS := 4
const WATCH := -2
const WATCH_REQUEST := 254
const MAX_TEAMS := 8
const SEAT_LIMITS := [4, 4, 6, 8, 10, 6, 8]
const ENEMY_AI_RULE := 18
const SEAT_PREF_RULE := 19
const BASE_HP_RULE := SEAT_PREF_RULE + 3 * MAX_PLAYERS
const TRAINER_RULE := BASE_HP_RULE + 1
const CADENCE_RULE := TRAINER_RULE + 1
const PVE_RULE := CADENCE_RULE + 1
# Values on the wire use whole percentages and resource points.
const PVE_FIELDS := [
	["每波兵力增幅（%）", 0, 50, 15, 5],
	["每波每席补给", 0, 3000, 500, 100],
	["每波每席人力", 0, 100, 10, 5],
	["集结规模（%）", 50, 400, 100, 10],
	["敌军补给收入（%）", 100, 400, 100, 10],
	["敌军生产与部署速度（%）", 100, 250, 100, 10],
	["准备期结束补给", 0, 3000, 500, 100],
	["准备期结束人力", 0, 100, 10, 5],
]
const WAVE_BIAS_RULE := PVE_RULE + 9
const OBSERVERS_RULE := WAVE_BIAS_RULE + 1
const TEAM_INCOME_RULE := OBSERVERS_RULE + 1
const VICTORY_RULE := TEAM_INCOME_RULE + 2
const PLAYER_INCOME_RULE := VICTORY_RULE + 1
const AMMO_INCOME_RULE := PLAYER_INCOME_RULE + 1
const PEACE_RULE := AMMO_INCOME_RULE + 1
const RTT_RULE := PEACE_RULE + 1
const BRIDGE_RULE := RTT_RULE + 1
const TEAM_CAP_RULE := BRIDGE_RULE + 1
const FP_RULE := TEAM_CAP_RULE + 1
const ARCHON_RULE := FP_RULE + 1
const RESEARCH_RULE := ARCHON_RULE + MAX_PLAYERS
const SEED_RULE := RESEARCH_RULE + 1
const BIOME_RULE := SEED_RULE + 1
const CODE_RULE := BIOME_RULE + 1
const CODE_BYTES := 40
const RULE_COUNT := CODE_RULE + (CODE_BYTES >> 1)
const DEFAULT_TEAM_CAP := 180
const AMMO_INCOMES := [100, 150, 200, 300]
const PLAYER_INCOMES := [50, 100, 150, 200, 300]
const TEAM_INCOME_DEFAULT := 100
const TEAM_INCOME_MAX := 400
const BASE_HP_CHOICES := [1, 2, 3, 5, 10, 20]
const MAP_SIZE_RULE := 0
const TICKETS_RULE := 1
const MIN_TICKETS := 50
const MAX_TICKETS := 3000
const LARGE := 2
const EXTRA_LARGE := 3
const SUPER_LARGE := 4
const MODE_RULE := 6
const UNIT_CAP_RULE := 7
const STOCK_MAP_OFFSET := 32
const MAP_RULE := 8
const BASE_SPACING_RULE := 9
const SUPPLY_LIMIT_RULE := 10
const FIRE_CAP_RULE := 11
const GUN_CAP_RULE := 12
const ROCKET_CAP_RULE := 13
const MISSILE_CAP_RULE := 14
const SCOUT_RULE := 15
const ALLIED_AI_RULE := 16
const AI_LIMIT_RULE := 17
const MAX_FIRE_CAP := 30
const BASE_SPACING_DEFAULT := 75
const BASE_SPACING_MIN := 25
const BASE_SPACING_MAX := 150
const SUPPLY_LIMIT_DEFAULT := 1200
const SUPPLY_LIMITS := [0, 300, 500, 800, 1000, 1200, 1500, 2000]
const DEFAULT_UNIT_CAP := 80
const MIN_UNIT_CAP := 1
const MAX_UNIT_CAP := 999
const COLOUR_COUNT := 10
const AUTO_COLOUR := 255
const DEFAULT_SLOTS := [Slot.OPEN, Slot.OPEN, Slot.OPEN, Slot.OPEN,
	Slot.CLOSED, Slot.CLOSED, Slot.CLOSED, Slot.CLOSED, Slot.CLOSED, Slot.CLOSED]
const DEFAULT_FACTIONS := [0, 1, 0, 1, 0, 1, 0, 1]
const FACTION_COUNT := Army.REBELS + 1
const PALETTE := [
	Color("d94652"), Color("ed8444"), Color("f5cb59"), Color("ef8a9e"), Color("d6a16c"),
	Color("5187ed"), Color("42cad8"), Color("57c7a0"), Color("a98aec"), Color("91b1cb"),
]
const FFA_COLOURS := [0, 5, 2, 7, 1, 6, 3, 8]
const MAX_MESSAGE_LENGTH := 120
# 20 prefix characters + 96 base64 characters (7-byte header + 64 bytes) <= 120.
const STATE_PART_BYTES := 64
const MAX_NAME_BYTES := 56
const HELLO_INTERVAL := 3000
const REQUEST_TIMEOUT := 4000

var players: Dictionary = {}
var slots := PackedByteArray(DEFAULT_SLOTS)
var team_factions := PackedByteArray(DEFAULT_FACTIONS)
var generators := {} # Native generator ID -> infantry rules.
var stock_sizes := {} # Stable lobby ID -> selectable native size IDs on this build.
var ai_colours := PackedByteArray()
var mode: int = Mode.TWO_V_TWO
var rules := PackedInt32Array()
var revision := 0
var starting := false
var _net: Script
var _session: Node
var _owner := false
var _waiting := -1
var _chat := -1
var _nickname := ""
var _hello_at := 0
var _pending_until := 0
var _state_part := PackedByteArray()
var _state_part_revision := 0


func _init() -> void:
	ai_colours.resize(MAX_PLAYERS)
	ai_colours.fill(AUTO_COLOUR)


static func steam_nickname(game: Node) -> String:
	var link := game.get_node_or_null("SteamLink")
	return str(link.get("my_name")).strip_edges() if link != null and link.get("on") else ""


func clean_name(value: String) -> String:
	var name := str(_net.call("clean_chat", value)).left(24)
	while name.to_utf8_buffer().size() > MAX_NAME_BYTES:
		name = name.substr(0, name.length() - 1)
	return name


func attach(net: Script, session: Node, owner: bool, waiting: int, nickname: String) -> void:
	_net = net
	_session = session
	_owner = owner
	_waiting = waiting
	_chat = int(_net.get_script_constant_map().get("Msg", {}).get("CHAT", -1))
	_nickname = clean_name(nickname)
	_session.set("my_name", _nickname if not _nickname.is_empty() else ("房主" if owner else "玩家"))
	if _owner:
		_add_player(HOST)
		players[HOST].name = _nickname
		players[HOST].state = Player.UNREADY
	_session.connect("chat", _receive)


func detach() -> void:
	if is_instance_valid(_session) and _session.is_connected("chat", _receive):
		_session.disconnect("chat", _receive)
	_session = null
	players.clear()
	rules.clear()
	revision = 0
	starting = false
	_hello_at = 0
	_pending_until = 0
	_state_part.clear()
	_state_part_revision = 0


func _add_player(id: int) -> void:
	var seat := -1
	for i in slots.size():
		if slots[i] == Slot.OPEN and occupant(i) == 0:
			seat = i
			break
	if seat == -1 and observers_allowed() and observer_count() < OBSERVERS:
		seat = WATCH
	players[id] = {
		"name": "", "state": Player.CONNECTING, "seat": seat,
		"colour": free_colour(seat, mode, colours_in_use(0, seat)),
	}


static func valid_colour(seat: int, colour: int, layout: int) -> bool:
	if seat < 0:
		return colour == AUTO_COLOUR
	if colour < 0 or colour >= COLOUR_COUNT:
		return false
	return free_for_all(layout) or (colour < 5) == (team_for_seat(seat, layout) == 0)


static func free_colour(seat: int, layout: int, used: PackedInt32Array) -> int:
	if seat < 0:
		return AUTO_COLOUR
	var slots_per_team := side_size(layout)
	var preferred := int(FFA_COLOURS[seat]) if free_for_all(layout) \
		else 5 * team_for_seat(seat, layout) + seat % slots_per_team
	if not used.has(preferred):
		return preferred
	for i in COLOUR_COUNT:
		if valid_colour(seat, i, layout) and not used.has(i):
			return i
	return preferred


func ai_seat(seat: int) -> bool:
	return seat >= 0 and seat < player_limit(mode) and occupant(seat) == 0 \
		and (free_for_all(mode) or slots[seat] == Slot.COMPUTER)


func resolved_ai_colours() -> Dictionary:
	var used := PackedInt32Array()
	for player: Dictionary in players.values():
		if player.seat >= 0:
			used.append(player.colour)
	var result := {}
	for seat in player_limit(mode):
		if ai_seat(seat) and valid_colour(seat, ai_colours[seat], mode) and not used.has(ai_colours[seat]):
			result[seat] = ai_colours[seat]
			used.append(ai_colours[seat])
	for seat in player_limit(mode):
		if ai_seat(seat) and not result.has(seat):
			var colour := free_colour(seat, mode, used)
			result[seat] = colour
			used.append(colour)
	return result


func colours_in_use(except_player: int, except_ai: int = -1) -> PackedInt32Array:
	var used := PackedInt32Array()
	for id: int in players:
		if id != except_player and players[id].seat >= 0:
			used.append(players[id].colour)
	var computers := resolved_ai_colours()
	for seat: int in computers:
		if seat != except_ai:
			used.append(computers[seat])
	return used


func set_ai_colour(seat: int, colour: int) -> void:
	if (is_instance_valid(_session) and not _owner) or not ai_seat(seat) or not valid_colour(seat, colour, mode):
		return
	if ai_colours[seat] == colour or colours_in_use(0, seat).has(colour):
		return
	ai_colours[seat] = colour
	if is_instance_valid(_session):
		reset_ready()
	else:
		updated.emit()


func sync_room(ids: Array[int], new_rules: PackedInt32Array) -> void:
	var changed := starting or new_rules != rules
	if new_rules[MODE_RULE] != mode:
		configure_slots(new_rules[MODE_RULE])
	for id: int in players.keys():
		if id != HOST and not ids.has(id):
			players.erase(id)
			changed = true
	for id in ids:
		if not players.has(id):
			_add_player(id)
			changed = true
	if changed:
		rules = new_rules
		if not observers_allowed():
			for player: Dictionary in players.values():
				if int(player.seat) == WATCH:
					player.seat = -1
					player.colour = AUTO_COLOUR
		reset_ready()


static func free_for_all(layout: int) -> bool:
	return layout in [Mode.FOUR_WAY, Mode.SIX_WAY, Mode.EIGHT_WAY]


static func side_size(layout: int) -> int:
	@warning_ignore("integer_division")
	return 1 if free_for_all(layout) else player_limit(layout) / 2


static func player_limit(layout: int) -> int:
	return SEAT_LIMITS[layout]


func configure_slots(layout: int) -> void:
	var previous := mode
	mode = layout
	for seat in MAX_PLAYERS:
		slots[seat] = Slot.CLOSED if seat >= player_limit(mode) else \
			(Slot.OPEN if mode == Mode.TWO_V_TWO or free_for_all(mode) or seat < side_size(mode) else Slot.COMPUTER)
	ai_colours.fill(AUTO_COLOUR)
	team_factions = PackedByteArray(DEFAULT_FACTIONS)
	var occupied := PackedInt32Array()
	for player: Dictionary in players.values():
		var seat: int = player.seat
		if seat >= 0 and not free_for_all(previous) and not free_for_all(mode):
			var place := seat % side_size(previous)
			seat = team_for_seat(seat, previous) * side_size(mode) + place if place < side_size(mode) else -1
		if seat >= player_limit(mode) or occupied.has(seat):
			seat = -1
		player.seat = seat
		if seat >= 0:
			occupied.append(seat)
			slots[seat] = Slot.OPEN
	if free_for_all(mode):
		for player: Dictionary in players.values():
			if player.seat != -1:
				continue
			for seat in player_limit(mode):
				if not occupied.has(seat):
					player.seat = seat
					occupied.append(seat)
					break
	var used := PackedInt32Array()
	for player: Dictionary in players.values():
		if not valid_colour(player.seat, player.colour, mode) or used.has(player.colour):
			player.colour = free_colour(player.seat, mode, used)
		if player.seat >= 0:
			used.append(player.colour)


func reset_ready() -> void:
	starting = false
	revision += 1
	for player: Dictionary in players.values():
		if player.state != Player.CONNECTING:
			player.state = Player.READY if player.seat == WATCH else Player.UNREADY
	_publish()


func begin_start() -> void:
	starting = true
	revision += 1
	_publish()


func local_peer() -> int:
	return HOST if _owner else int(_session.get("my_id"))


func observer_count() -> int:
	var count := 0
	for player: Dictionary in players.values():
		if player.seat == WATCH: count += 1
	return count


func observers_allowed() -> bool:
	return rules.size() != RULE_COUNT or rules[OBSERVERS_RULE] == 1

func occupant(seat: int) -> int:
	for id: int in players:
		if players[id].seat == seat:
			return id
	return 0


func display_name(id: int) -> String:
	var name: String = players[id].name
	return name if not name.is_empty() else ("房主" if id == HOST else "玩家")


func can_choose() -> bool:
	return not starting and revision > 0 and _pending_until == 0 and players.has(local_peer())


func can_prepare() -> bool:
	return can_choose() and players[local_peer()].seat >= 0 and players[local_peer()].state != Player.CONNECTING


func is_ready(id: int) -> bool:
	return int(players.get(id, {}).get("state", Player.CONNECTING)) == Player.READY


func all_ready() -> bool:
	for id: int in players:
		if not is_ready(id) or int(players[id].seat) == -1:
			return false
	return revision > 0


func set_slot(seat: int, kind: int) -> void:
	if seat < 0 or seat >= player_limit(mode) or kind < Slot.OPEN or kind > Slot.CLOSED \
			or occupant(seat) != 0 or slots[seat] == kind:
		return
	slots[seat] = kind
	if is_instance_valid(_session):
		reset_ready()
	else:
		updated.emit()


func toggle_ready() -> void:
	if can_prepare():
		_request(Message.READY, int(not is_ready(local_peer())))


func choose_seat(seat: int) -> void:
	if can_choose():
		_request(Message.SEAT, WATCH_REQUEST if seat == WATCH else seat)


func choose_colour(colour: int) -> void:
	if can_choose():
		_request(Message.COLOUR, colour)


static func team_for_seat(seat: int, layout: int) -> int:
	@warning_ignore("integer_division")
	return seat / side_size(layout)


func choose_faction(faction: int) -> void:
	if can_prepare():
		_request(Message.FACTION, faction)


func set_ai_faction(seat: int, faction: int) -> void:
	if is_instance_valid(_session) and not _owner:
		return
	if ai_seat(seat):
		_set_faction(team_for_seat(seat, mode), faction)


func _set_faction(team: int, faction: int) -> bool:
	if faction < 0 or faction >= FACTION_COUNT or team_factions[team] == faction:
		return false
	team_factions[team] = faction
	if is_instance_valid(_session):
		reset_ready()
	else:
		updated.emit()
	return true


func _request(kind: Message, value: int) -> void:
	if _owner:
		_apply_choice(HOST, kind, value)
	elif _is_waiting():
		var payload := _message(kind)
		payload.put_u32(revision)
		payload.put_u8(value)
		if kind == Message.SEAT:
			payload.put_u8(mode)
		_pending_until = Time.get_ticks_msec() + REQUEST_TIMEOUT
		_send_to_host(payload)
		updated.emit()


func _apply_choice(id: int, kind: int, value: int) -> void:
	var player: Dictionary = players[id]
	match kind:
		Message.READY:
			if value <= 1 and player.seat >= 0:
				player.state = Player.READY if value == 1 else Player.UNREADY
		Message.SEAT:
			if value == WATCH_REQUEST and observers_allowed() and player.seat != WATCH and observer_count() < OBSERVERS:
				if player.seat >= 0:
					slots[player.seat] = Slot.COMPUTER
				player.seat = WATCH
				player.colour = AUTO_COLOUR
				reset_ready()
				return
			if value >= 0 and value < player_limit(mode) and slots[value] != Slot.CLOSED and occupant(value) == 0:
				var old: int = player.seat
				if old >= 0:
					slots[old] = slots[value]
					if free_for_all(mode) or slots[value] == Slot.COMPUTER:
						ai_colours[old] = ai_colours[value]
						ai_colours[value] = AUTO_COLOUR
				slots[value] = Slot.OPEN
				player.seat = value
				if not valid_colour(value, player.colour, mode):
					player.colour = free_colour(value, mode, colours_in_use(id))
				reset_ready()
				return
		Message.COLOUR:
			if player.seat >= 0 and valid_colour(player.seat, value, mode) and player.colour != value:
				if colours_in_use(id).has(value):
					_publish()
					return
				player.colour = value
				reset_ready()
				return
		Message.FACTION:
			if player.seat >= 0 and rules.size() == RULE_COUNT:
				if _set_faction(team_for_seat(player.seat, mode), value):
					return
	_publish()


func tick() -> void:
	if _owner or not _is_waiting():
		return
	var now := Time.get_ticks_msec()
	if revision == 0 and now >= _hello_at:
		_hello_at = now + HELLO_INTERVAL
		var payload := _message(Message.IDENTITY)
		payload.put_data(_nickname.to_utf8_buffer())
		_send_to_host(payload)
	if _pending_until != 0 and now >= _pending_until:
		_pending_until = 0
		updated.emit()


func _is_waiting() -> bool:
	return is_instance_valid(_session) and int(_session.get("stage")) == _waiting


func _message(kind: Message) -> StreamPeerBuffer:
	var payload := StreamPeerBuffer.new()
	payload.put_u8(kind)
	return payload


func _chat_packet(payload: StreamPeerBuffer, from_host: bool) -> StreamPeerBuffer:
	# The native session accepts only control messages before loading a match.
	var packet: StreamPeerBuffer = _net.call("packet", _chat)
	if from_host:
		packet.put_u32(HOST)
		packet.put_u8(0)
		packet.put_utf8_string("Defilade")
	packet.put_utf8_string(PREFIX + Marshalls.raw_to_base64(payload.data_array))
	return packet


func _send_to_host(payload: StreamPeerBuffer) -> void:
	_session.call("send", _chat_packet(payload, false), HOST)


func _broadcast(payload: StreamPeerBuffer) -> void:
	var packet := _chat_packet(payload, true)
	for id: int in players:
		if id != HOST and players[id].state != Player.CONNECTING:
			_session.call("send", packet, id)


func _publish() -> void:
	var payload := StreamPeerBuffer.new()
	payload.put_u8(int(starting))
	for value in rules:
		payload.put_u16(value)
	payload.put_data(slots)
	payload.put_data(team_factions)
	payload.put_data(ai_colours)
	payload.put_u8(players.size())
	for id: int in players:
		var player: Dictionary = players[id]
		payload.put_u32(id)
		payload.put_u8(player.state)
		payload.put_u8(255 if player.seat == WATCH else player.seat + 1)
		payload.put_u8(player.colour)
	# Native pre-match chat has a 120-character limit. Keep each part
	# below it even with ten peers and publish only complete snapshots.
	var data := payload.data_array
	for offset in range(0, data.size(), STATE_PART_BYTES):
		var part := _message(Message.STATE)
		part.put_u32(revision)
		part.put_u8(offset / STATE_PART_BYTES)
		part.put_u8(int(offset + STATE_PART_BYTES >= data.size()))
		part.put_data(data.slice(offset, offset + STATE_PART_BYTES))
		_broadcast(part)
	updated.emit()


func _publish_names() -> void:
	for id: int in players:
		if players[id].state == Player.CONNECTING:
			continue
		var payload := _message(Message.NAME)
		payload.put_u32(id)
		payload.put_data(str(players[id].name).to_utf8_buffer())
		_broadcast(payload)


func _receive(from: int, _name: String, _team: int, text: String) -> void:
	if not text.begins_with(PREFIX) or text.length() > MAX_MESSAGE_LENGTH:
		return
	if _owner:
		var clients: Dictionary = _session.get("clients")
		if starting or from == HOST or not players.has(from) or int(clients.get(from, {}).get("stage", -1)) != _waiting:
			return
	elif from != HOST or not _is_waiting():
		return
	var encoded := text.trim_prefix(PREFIX)
	if encoded.is_empty() or encoded.length() % 4 != 0:
		return
	var payload := StreamPeerBuffer.new()
	payload.data_array = Marshalls.base64_to_raw(encoded)
	if payload.get_available_bytes() < 1:
		return
	var kind := payload.get_u8()
	if _owner:
		_receive_player(from, kind, payload)
	elif kind == Message.STATE:
		_receive_state_part(payload)
	elif kind == Message.NAME:
		_receive_name(payload)


func _receive_player(from: int, kind: int, payload: StreamPeerBuffer) -> void:
	var player: Dictionary = players[from]
	if kind == Message.IDENTITY and payload.get_available_bytes() <= MAX_NAME_BYTES:
		if player.state == Player.CONNECTING:
			player.name = _read_name(payload)
			player.state = Player.READY if player.seat == WATCH else Player.UNREADY
			var clients: Dictionary = _session.get("clients")
			clients[from].name = display_name(from)
		_publish()
		_publish_names()
	elif kind == Message.SEAT and payload.get_available_bytes() == 6 and player.state != Player.CONNECTING:
		var requested_revision := payload.get_u32()
		var seat := payload.get_u8()
		var requested_mode := payload.get_u8()
		# A second player can pick a different seat before the first choice arrives.
		# Validate it against the current roster while retaining the layout guard.
		if requested_revision > 0 and requested_revision <= revision and requested_mode == mode:
			_apply_choice(from, kind, seat)
		else:
			_publish()
	elif kind in [Message.READY, Message.COLOUR, Message.FACTION] and payload.get_available_bytes() == 5 and player.state != Player.CONNECTING:
		var requested_revision := payload.get_u32()
		if requested_revision == revision:
			_apply_choice(from, kind, payload.get_u8())
		else:
			_publish()


func _receive_state_part(payload: StreamPeerBuffer) -> void:
	if payload.get_available_bytes() < 7 or payload.get_available_bytes() > 6 + STATE_PART_BYTES:
		return
	var next_revision := payload.get_u32()
	if next_revision == 0 or next_revision < revision:
		return
	var part := payload.get_u8()
	var last := payload.get_u8()
	if part > 6 or last > 1 or (last == 0 and payload.get_available_bytes() != STATE_PART_BYTES):
		return
	var bytes := payload.get_data(payload.get_available_bytes())[1] as PackedByteArray
	if part == 0:
		_state_part = bytes
		_state_part_revision = next_revision
	elif _state_part_revision == next_revision and _state_part.size() == part * STATE_PART_BYTES:
		_state_part.append_array(bytes)
	else:
		return
	if last == 1:
		var complete := StreamPeerBuffer.new()
		complete.data_array = _state_part
		_state_part = PackedByteArray()
		_receive_state(complete, next_revision)


# Keep codes inside the normal ready/revision snapshot, including when
# restoring the local settings after leaving a room. Two ASCII bytes per word.
static func append_code(values: PackedInt32Array, code: String) -> void:
	var bytes := PackedByteArray()
	bytes.resize(CODE_BYTES)
	bytes.fill(0)
	for i in mini(code.length(),CODE_BYTES):
		bytes[i] = code.unicode_at(i)
	for i in range(0,CODE_BYTES,2):
		values.append(bytes.decode_u16(i))


static func code_of(values: PackedInt32Array) -> String:
	var bytes := PackedByteArray()
	bytes.resize(CODE_BYTES)
	for i in range(0,CODE_BYTES,2):
		bytes.encode_u16(i,values[CODE_RULE+(i>>1)])
	return bytes.get_string_from_ascii()


func read_preset(id: int, code: String) -> RefCounted:
	if not generators.has(id) or code.length() < 6 or code.length() > CODE_BYTES:
		return null
	for i in code.length():
		if code[i] not in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-":
			return null
	if (code.substr(2,2) == "U-") != bool(generators[id]):
		return null
	var gen := load("res://scripts/world/map_gen.gd") as Script
	var spec: RefCounted = gen.call("from_code",code)
	if spec == null or spec.call("code") != code or spec.get("size") not in stock_sizes[id]:
		return null
	return spec


func valid_map(id: int, size: int, layout: int = -1) -> bool:
	if stock_sizes.has(id):
		return size in stock_sizes[id]
	match id:
		Map.CORRIDOR: return size == EXTRA_LARGE
		Map.SMALL_PLOTS: return layout != Mode.FIVE_V_FIVE and size >= LARGE and size <= SUPER_LARGE
		Map.TWIN: return size >= LARGE and size <= SUPER_LARGE
		Map.CENTRAL_CITY, Map.DESERT_PLAIN, Map.SNOW_VILLAGE, Map.DUNE_CITY, Map.CAPITAL, Map.ALLEYS:
			return size == LARGE or size == EXTRA_LARGE
	return false


func _receive_state(payload: StreamPeerBuffer, next_revision: int) -> void:
	if payload.get_available_bytes() < 2 + RULE_COUNT * 2 + 2 * MAX_PLAYERS + MAX_TEAMS:
		return
	var next_starting := payload.get_u8()
	if next_starting > 1:
		return
	var next_rules := PackedInt32Array()
	for i in RULE_COUNT:
		next_rules.append(payload.get_u16())
	if next_rules[PVE_RULE] > 1 or next_rules[WAVE_BIAS_RULE] > 2 or next_rules[OBSERVERS_RULE] > 1:
		return
	if next_rules[VICTORY_RULE] > 1 or next_rules[PLAYER_INCOME_RULE] not in PLAYER_INCOMES:
		return
	for side in 2:
		var income := next_rules[TEAM_INCOME_RULE + side]
		if income > TEAM_INCOME_MAX or income % 25 != 0:
			return
	for i in PVE_FIELDS.size():
		var field: Array = PVE_FIELDS[i]
		var value := next_rules[PVE_RULE+1+i]
		if value < int(field[1]) or value > int(field[2]) or (value-int(field[1])) % int(field[4]) != 0:
			return
	if next_rules[TICKETS_RULE] < MIN_TICKETS or next_rules[TICKETS_RULE] > MAX_TICKETS:
		return
	if next_rules[RESEARCH_RULE] not in [0,1]:return
	if next_rules[FP_RULE] > 1 or next_rules[BRIDGE_RULE] not in [0,1] or next_rules[PEACE_RULE] not in [0,1,2,3,5] or next_rules[RTT_RULE] not in [0,1]:
		return
	for i in MAX_PLAYERS:
		var av := int(next_rules[ARCHON_RULE + i])
		if av / 4 >= 5 or av % 4 > ArchonRole.FIGHTER:
			return
	if next_rules[AMMO_INCOME_RULE] not in AMMO_INCOMES:
		return
	var next_mode: int = next_rules[MODE_RULE]
	var map_id := next_rules[MAP_RULE]
	var map_size := next_rules[MAP_SIZE_RULE]
	# Display a temporarily incompatible room setup on all peers. The host
	# blocks launch until the layout is compatible.
	if next_mode < Mode.TWO_V_TWO or next_mode > Mode.EIGHT_WAY or not valid_map(map_id,map_size):
		return
	if next_rules[SEED_RULE] < 1 or next_rules[BIOME_RULE] > 2:
		return
	var code := code_of(next_rules)
	if not code.is_empty():
		var preset := read_preset(map_id,code)
		if preset == null or preset.get("size") != map_size or preset.get("biome") != next_rules[BIOME_RULE]:
			return
	if next_rules[TEAM_CAP_RULE] < 1 or next_rules[TEAM_CAP_RULE] > 999:
		return
	if next_rules[UNIT_CAP_RULE] < MIN_UNIT_CAP or next_rules[UNIT_CAP_RULE] > MAX_UNIT_CAP:
		return
	if next_rules[BASE_HP_RULE] not in BASE_HP_CHOICES or next_rules[TRAINER_RULE] > 1 or next_rules[CADENCE_RULE] > 1:
		return
	if (next_rules[BASE_SPACING_RULE] < BASE_SPACING_MIN or next_rules[BASE_SPACING_RULE] > BASE_SPACING_MAX
			or next_rules[SUPPLY_LIMIT_RULE] not in SUPPLY_LIMITS):
		return
	if next_rules[FIRE_CAP_RULE] > 1 or next_rules[SCOUT_RULE] > 1 or next_rules[ALLIED_AI_RULE] > 3 or next_rules[ENEMY_AI_RULE] > 1 or next_rules[AI_LIMIT_RULE] > 1:
		return
	for rule in range(GUN_CAP_RULE, MISSILE_CAP_RULE + 1):
		if next_rules[rule] > MAX_FIRE_CAP:
			return
	for i in MAX_PLAYERS:
		var offset := SEAT_PREF_RULE + 3 * i
		if next_rules[offset] > 1 or next_rules[offset + 1] < 50 or next_rules[offset + 1] > 400 or next_rules[offset + 2] > 1:
			return
	var limit := player_limit(next_mode)
	var next_slots := PackedByteArray()
	for i in MAX_PLAYERS:
		var slot := payload.get_u8()
		if slot > Slot.CLOSED or (i >= limit and slot != Slot.CLOSED):
			return
		next_slots.append(slot)
	var next_factions := PackedByteArray()
	for i in MAX_TEAMS:
		var faction := payload.get_u8()
		if faction >= FACTION_COUNT:
			return
		next_factions.append(faction)
	var next_ai_colours := payload.get_data(MAX_PLAYERS)[1] as PackedByteArray
	for colour in next_ai_colours:
		if colour >= COLOUR_COUNT and colour != AUTO_COLOUR:
			return
	var count := payload.get_u8()
	if count < 2 or count > limit + OBSERVERS or payload.get_available_bytes() != count * 7:
		return
	var next_players := {}
	var occupied := PackedInt32Array()
	var colours := PackedInt32Array()
	for i in count:
		var id := payload.get_u32()
		var state := payload.get_u8()
		var seat := payload.get_u8() - 1
		if seat == 254: seat = WATCH
		if seat == WATCH and next_rules[OBSERVERS_RULE] == 0:
			return
		var colour := payload.get_u8()
		if id == 0 or next_players.has(id) or state > Player.READY or seat >= limit:
			return
		if not valid_colour(seat, colour, next_mode) or (seat >= 0 and colours.has(colour)):
			return
		if seat >= 0:
			if occupied.has(seat) or next_slots[seat] != Slot.OPEN:
				return
			occupied.append(seat)
			colours.append(colour)
		next_players[id] = {
			"name": players.get(id, {}).get("name", ""),
			"state": state, "seat": seat, "colour": colour,
		}
	if not next_players.has(HOST) or not next_players.has(local_peer()):
		return
	revision = next_revision
	starting = next_starting == 1
	rules = next_rules
	mode = next_mode
	slots = next_slots
	team_factions = next_factions
	ai_colours = next_ai_colours
	players = next_players
	_pending_until = 0
	updated.emit()


func _receive_name(payload: StreamPeerBuffer) -> void:
	var size := payload.get_available_bytes()
	if size < 4 or size > 4 + MAX_NAME_BYTES:
		return
	var id := payload.get_u32()
	if not players.has(id):
		return
	players[id].name = _read_name(payload)
	if id == HOST:
		_session.set("host_name", display_name(HOST))
	updated.emit()


func _read_name(payload: StreamPeerBuffer) -> String:
	return clean_name(payload.data_array.slice(payload.get_position()).get_string_from_utf8())


static func encode_archon(subgroup: int, role: int) -> int:
	return clampi(subgroup, 0, 4) * 4 + clampi(role, 0, ArchonRole.FIGHTER)


static func archon_subgroup(value: int) -> int:
	return clampi(value / 4, 0, 4)


static func archon_role(value: int) -> int:
	return clampi(value % 4, 0, ArchonRole.FIGHTER)


static func resolve_forces(layout: int, slots_arr: PackedByteArray, rules_arr: PackedInt32Array, players_dict: Dictionary) -> Dictionary:
	var limit := player_limit(layout)
	var seat_force: Array[int] = []
	seat_force.resize(MAX_PLAYERS)
	seat_force.fill(-1)
	if free_for_all(layout):
		var counts: Array[int] = []
		counts.resize(limit)
		counts.fill(1)
		for i in limit:
			seat_force[i] = 0
		return { "seat_force": seat_force, "team_counts": counts }
	var occ := {}
	for id: int in players_dict:
		var s := int(players_dict[id].get("seat", -1))
		if s >= 0 and s < MAX_PLAYERS:
			occ[s] = id
	var side_sz := side_size(layout)
	var used_subgroups := { 0: [], 1: [] }
	for i in limit:
		var active := occ.has(i) or slots_arr[i] == Slot.COMPUTER
		if not active:
			continue
		var team := team_for_seat(i, layout)
		var sub := i % side_sz
		if rules_arr.size() > ARCHON_RULE + i:
			sub = clampi(archon_subgroup(int(rules_arr[ARCHON_RULE + i])), 0, maxi(side_sz - 1, 0))
		if not (used_subgroups[team] as Array).has(sub):
			(used_subgroups[team] as Array).append(sub)
	var maps := { 0: {}, 1: {} }
	var team_counts: Array[int] = [0, 0]
	for team in 2:
		var arr: Array = used_subgroups[team]
		arr.sort()
		for f_idx in arr.size():
			maps[team][arr[f_idx]] = f_idx
		team_counts[team] = arr.size()
	for i in limit:
		var active := occ.has(i) or slots_arr[i] == Slot.COMPUTER
		if not active:
			continue
		var team := team_for_seat(i, layout)
		var sub := i % side_sz
		if rules_arr.size() > ARCHON_RULE + i:
			sub = clampi(archon_subgroup(int(rules_arr[ARCHON_RULE + i])), 0, maxi(side_sz - 1, 0))
		seat_force[i] = int(maps[team].get(sub, 0))
	return { "seat_force": seat_force, "team_counts": team_counts }
