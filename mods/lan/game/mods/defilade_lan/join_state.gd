extends RefCounted

# The ordered marker takes the place of STATE in the reliable world stream.
# Only the byte transport changes. Net still decompresses and replays the original packet.
const BLOCK := 880
const MAX_BLOCKS := 256
const ORDER_COPY := 120
const PIECE := 121
const REQUEST := 122
const START := 119
const ASK_HULL := 117
const HULL_DESC := 118
const SITE_HEALTH := 116
const SEAT_QUERY := 112
const SEAT_SQUAD := 113
const SEAT_BODY := 127
const START_QUERY := 115
const TRAINER_REQUEST := 114
const SITES_PER_PACKET := 32
const MAX_HULLS := 4
const STAGE_LIVE := 4
const KIND_VEHICLE := 2
const SPAWN_S := 1
const SPAWN_V := 32
const RECOVERY_CHANNEL := 4
const WORLD_CHANNEL := 3
const REQUEST_INTERVAL_MS := 300
const CONTROL_REQUEST_INTERVAL_MS := 650
const CONTROL_FALLBACK_MS := 1600
const WINDOW := 32

var session: Node
var owner := false
var outgoing := {}
var token := 0
var total := 0
var remaining := 0
var blocks: Array[PackedByteArray] = []
var next_ask := 0
var last_piece_at := 0
var control_recovery := false
var start_nonce := 0
var start_query_at := 0
var last_token := 0
var order_streams := {}
var ack_stream := {}
var local_seq := 0
var repeats: Array[Dictionary] = []
var missing_hulls := {}
var hull_scan_at := 0
var hull_requests := {}
var site_refresh_at := 0
var next_site := 0
var seat_checked := false
var seat_camera_ready := false
var next_seat_query := 0
var seat_requests := {}

func attach(node: Node, hosting: bool) -> void:
	if node.call("_enet") == null:
		return
	var handlers: Dictionary = node.get("handlers")
	for kind: int in [ORDER_COPY, START, PIECE, REQUEST, ASK_HULL, HULL_DESC, SITE_HEALTH, START_QUERY, SEAT_QUERY, SEAT_SQUAD, SEAT_BODY]:
		if handlers.has(kind):
			return
	session = node
	owner = hosting
	last_token = 0
	handlers[START_QUERY] = _start_query
	if owner:
		handlers[SEAT_QUERY] = _answer_seat
		handlers[REQUEST] = _request
		handlers[ORDER_COPY] = _order
		handlers[ASK_HULL] = _answer_hulls
		session.connect("client_left", _left)
		session.set_meta("community_state_sender", send_world)
		session.set_meta("community_order_sender", send_ack)
	else:
		session.set_meta("community_order_sender", send_order)
		handlers[SEAT_SQUAD] = _receive_seat_squad
		handlers[SEAT_BODY] = _receive_seat_body
		handlers[START] = _start
		handlers[PIECE] = _piece
		handlers[HULL_DESC] = _restore_hull
		handlers[SITE_HEALTH] = _site_health
		handlers[ORDER_COPY] = _order
	session.connect("match_ended", _reset)
	session.connect("match_offered", _reset)

func detach() -> void:
	if is_instance_valid(session):
		var handlers: Dictionary = session.get("handlers")
		for kind: int in [ORDER_COPY, START, PIECE, REQUEST, ASK_HULL, HULL_DESC, SITE_HEALTH, START_QUERY, SEAT_QUERY, SEAT_SQUAD, SEAT_BODY]:
			var callback: Callable = handlers.get(kind, Callable())
			if callback.is_valid() and callback.get_object() == self:
				handlers.erase(kind)
		if owner and session.has_meta("community_state_sender"):
			session.remove_meta("community_state_sender")
			session.disconnect("client_left", _left)
		if session.has_meta("community_order_sender"):
			session.remove_meta("community_order_sender")
		session.disconnect("match_ended", _reset)
		session.disconnect("match_offered", _reset)
	session = null
	_reset(null)

func _left(peer: int, _who: String, _live: bool) -> void:
	outgoing.erase(peer)
	order_streams.erase(peer)
	hull_requests.erase(peer)
	seat_requests.erase(peer)

func _reset(_detail: Variant) -> void:
	outgoing.clear()
	order_streams.clear()
	ack_stream.clear()
	hull_requests.clear()
	missing_hulls.clear()
	hull_scan_at = 0
	site_refresh_at = 0
	next_site = 0
	seat_checked = false
	seat_camera_ready = false
	next_seat_query = 0
	seat_requests.clear()
	local_seq = 0
	repeats.clear()
	blocks.clear()
	remaining = 0
	token = 0
	total = 0
	start_nonce = 0
	start_query_at = 0
	last_piece_at = 0

func send_world(data: PackedByteArray, peer: int, mode: int, channel: int) -> void:
	var mp := session.get("_mp") as SceneMultiplayer
	if mp == null:
		return
	if data.size() <= BLOCK or data.size() > BLOCK * MAX_BLOCKS:
		mp.send_bytes(data, peer, mode, channel)
		return
	var id := Time.get_ticks_usec()
	order_streams[peer] = {"token": id, "next": 0, "ahead": {}, "ack_seq": 0}
	outgoing[peer] = {"id": id, "data": data, "last": -1000}
	var packet := StreamPeerBuffer.new()
	packet.put_u8(START)
	packet.put_u64(id)
	packet.put_u32(data.size())
	if mp.send_bytes(packet.data_array, peer, MultiplayerPeer.TRANSFER_MODE_RELIABLE, WORLD_CHANNEL) != OK:
		_send(packet, peer, true)

func _start(peer: int, packet: StreamPeerBuffer) -> void:
	if owner or peer != 1 or packet.get_available_bytes() != 12:
		return
	var id := packet.get_u64()
	var size := packet.get_u32()
	if id <= last_token or size <= BLOCK or size > BLOCK * MAX_BLOCKS:
		return
	last_token = id
	ack_stream = {"token": id, "next": 0, "ahead": {}}
	local_seq = 0
	repeats.clear()
	token = id
	total = size
	remaining = ceili(float(total) / BLOCK)
	blocks.clear()
	blocks.resize(remaining)
	session.set("hold_game", true)
	last_piece_at = Time.get_ticks_msec()
	control_recovery = false
	next_ask = 0
	tick()

# LIVE can arrive while the reliable world stream is waiting to retransmit
# its next message, the small START marker. Ask for that outstanding marker.
func _start_query(peer: int, packet: StreamPeerBuffer) -> void:
	if owner:
		if packet.get_available_bytes() != 8 or not outgoing.has(peer):
			return
		var transfer: Dictionary = outgoing[peer]
		var now := Time.get_ticks_msec()
		if now < int(transfer.get("query_at", 0)):
			return
		transfer.query_at = now + 300
		var reply := StreamPeerBuffer.new()
		reply.put_u8(START_QUERY)
		reply.put_u64(packet.get_u64())
		reply.put_u64(transfer.id)
		reply.put_u32(transfer.data.size())
		_send(reply, peer, true)
	elif peer == 1 and token == 0 and start_nonce != 0 and int(session.get("stage")) == STAGE_LIVE and packet.get_available_bytes() == 20:
		if packet.get_u64() == start_nonce:
			_start(peer, packet)

func tick() -> void:
	if not is_instance_valid(session):
		return
	if not repeats.is_empty():
		var now := Time.get_ticks_msec()
		for i in range(repeats.size() - 1, -1, -1):
			if now >= int(repeats[i].at):
				var dest := int(repeats[i].peer)
				if not owner or (session.get("clients") as Dictionary).has(dest):
					_send(repeats[i].packet, dest)
				repeats.remove_at(i)
	if owner:
		if not outgoing.is_empty():
			var clients: Dictionary = session.get("clients")
			for peer: int in outgoing.keys():
				if not clients.has(peer) or not clients[peer].has("catchup_t"):
					outgoing.erase(peer)
		if Time.get_ticks_msec() >= site_refresh_at:
			site_refresh_at = Time.get_ticks_msec() + 750
			_publish_site_health()
		return
	if remaining == 0:
		if not seat_checked and Time.get_ticks_msec() >= next_seat_query:
			_check_starting_seat()
		if token == 0 and int(session.get("stage")) == STAGE_LIVE and Time.get_ticks_msec() >= start_query_at:
			start_query_at = Time.get_ticks_msec() + 500
			var ng := _live_game()
			if ng != null and float(ng.get("catch_secs")) <= 0.0:
				if start_nonce == 0:
					start_nonce = Time.get_ticks_usec()
				var query := StreamPeerBuffer.new()
				query.put_u8(START_QUERY)
				query.put_u64(start_nonce)
				_send(query, 1, true)
		if Time.get_ticks_msec() >= hull_scan_at:
			hull_scan_at = Time.get_ticks_msec() + 750
			_check_hulls()
		return
	var now := Time.get_ticks_msec()
	if now < next_ask:
		return
	if now - last_piece_at >= CONTROL_FALLBACK_MS:
		control_recovery = true
	next_ask = now + (CONTROL_REQUEST_INTERVAL_MS if control_recovery else REQUEST_INTERVAL_MS)
	var packet := StreamPeerBuffer.new()
	packet.put_u8(REQUEST)
	packet.put_u64(token)
	packet.put_u8(int(control_recovery))
	var count := 0
	for i in blocks.size():
		if blocks[i].is_empty():
			packet.put_u16(i)
			count += 1
			if count == WINDOW:
				break
	_send(packet, 1, control_recovery)

# A catch-up can finish before the first NetCommand squad delta is usable.
# Request only the host's membership for this peer. Spawn IDs and ownership
# still come from the native game; no local troops are created or reassigned.
func _check_starting_seat() -> void:
	next_seat_query = Time.get_ticks_msec() + 250
	var ng := _live_game()
	if ng == null or float(ng.get("catch_secs")) <= 0.0 or bool(session.get("hold_game")):
		return
	var game := session.get_tree().current_scene
	var cl: Node = game.get("command")
	if cl == null:
		return
	if bool(cl.get("spectating")) or bool(cl.get("out_watching")):
		seat_checked = true
		return
	var own: Array = cl.call("my_men")
	if not seat_camera_ready:
		var anchor := Vector3.INF
		var supply: Node = game.get("supply")
		if supply != null:
			for base: Node3D in supply.get("fobs"):
				if is_instance_valid(base) and base.get("built") and base.get("team") == cl.get("team") and (base.get("force") == cl.get("force") or (int(base.get("force")) < 0 and int(supply.call("forces_of", cl.get("team"))) == 1)):
					anchor = base.global_position
					break
		if not anchor.is_finite() and not own.is_empty():
			anchor = own[0].get("body").global_position
		if anchor.is_finite() and is_instance_valid(game.get("_cam_pivot")):
			seat_camera_ready = true
			if not ng.get("_follow_cam"):
				ng.set("_intro_due", false)
				game.call("_end_intro")
				game.call("look_at_ground", anchor)
				game.set("_cam_zoom", game.get_script().get_script_constant_map().START_BASE.get_script_constant_map().INTRO_ZOOM)
				game.set("_zoom_to", game.get("_cam_zoom"))
				game.call("_apply_camera")
	if not own.is_empty():
		seat_checked = seat_camera_ready
		return
	next_seat_query = Time.get_ticks_msec() + 1000
	var packet := StreamPeerBuffer.new()
	packet.put_u8(SEAT_QUERY)
	_send(packet, 1, true)


func _answer_seat(peer: int, packet: StreamPeerBuffer) -> void:
	if not owner or packet.get_available_bytes() != 0:
		return
	var row: Dictionary = session.get("clients").get(peer, {})
	var now := Time.get_ticks_msec()
	if int(row.get("stage", -1)) != STAGE_LIVE or row.has("catchup_t") or now < int(seat_requests.get(peer, 0)):
		return
	seat_requests[peer] = now + 900
	var ng := _live_game()
	if ng == null:
		return
	var part: Node = ng.get("command")
	var sent := 0
	for sq: Node in session.get_tree().current_scene.get("squads"):
		if not is_instance_valid(sq) or sq.get("team") != row.get("team"):
			continue
		var members: Array = sq.call("alive")
		if members.is_empty() or members[0].get("body").get("force") != row.get("force"):
			continue
		var id := int(ng.call("id_of", sq))
		if id <= 0:
			continue
		if sent + members.size() > 48:
			break
		for member: Node in members:
			var body := member.get("body") as Soldier
			if not is_instance_valid(body) or body.dead or body.team != int(row.team) or body.force != int(row.force):
				continue
			var body_id := int(ng.call("id_of", body))
			if body_id <= 0:
				continue
			var description := StreamPeerBuffer.new()
			description.put_u8(SEAT_BODY)
			ng.call("_put_event", description, [SPAWN_S, body_id, NetSoldier.spawn_data(body)])
			_send(description, peer, true)
			sent += 1
		var reply := StreamPeerBuffer.new()
		reply.put_u8(SEAT_SQUAD)
		reply.put_u32(id)
		part.call("_pack_squad", sq, reply)
		_send(reply, peer, true)


func _receive_seat_body(peer: int, packet: StreamPeerBuffer) -> void:
	if owner or peer != 1 or seat_checked or packet.get_available_bytes() < 6 or packet.get_available_bytes() > 2048:
		return
	var ng := _live_game()
	if ng == null or session.get("hold_game"):
		return
	var event: Array = ng.call("_get_event", packet)
	if event.size() != 3 or int(event[0]) != SPAWN_S or int(event[1]) <= 0 or not event[2] is Dictionary:
		return
	var data: Dictionary = event[2]
	if int(data.get("team", -1)) != int(session.get("my_team")) or int(data.get("f", -1)) != int(session.get("my_force")):
		return
	if not is_instance_valid(ng.call("obj", int(event[1]))):
		ng.call("_spawn_soldier", int(event[1]), data)


func _receive_seat_squad(peer: int, packet: StreamPeerBuffer) -> void:
	if owner or peer != 1 or seat_checked or packet.get_available_bytes() < 32:
		return
	var ng := _live_game()
	if ng == null or session.get("hold_game"):
		return
	var part: Node = ng.get("command")
	var id := packet.get_u32()
	var data: Dictionary = part.call("_read_squad", packet)
	if int(data.team) != int(session.get("my_team")) or data.members.is_empty():
		return
	var body: Node = ng.call("obj", data.members[0])
	if not is_instance_valid(body) or body.get("team") != data.team or body.get("force") != session.get("my_force"):
		return
	part.call("_ensure_stubs")
	part.call("_spawn_squad", id, int(data.team), int(data.idx), "Squad%d" % id)
	part.call("_apply_squad", id, data)


# Vehicle snapshots contain pose and health but cannot construct the puppet.
# Repair only IDs observed in this match, independently of the world-event queue.
func _live_game() -> Node:
	var scene := session.get_tree().current_scene
	if scene == null or (not owner and int(session.get("stage")) != STAGE_LIVE):
		return null
	return scene.get("net_game") as Node

func _check_hulls() -> void:
	var ng := _live_game()
	if ng == null or bool(session.get("hold_game")) or float(ng.get("catch_secs")) <= 0.0:
		return
	var part: Object = ng.get("vehicles_part")
	if part == null:
		return
	var rings: Dictionary = part.get("_rings")
	var packet := StreamPeerBuffer.new()
	packet.put_u8(ASK_HULL)
	var waiting := {}
	var now := Time.get_ticks_msec()
	for id: int in rings:
		var ring: Array = rings[id]
		if ring.is_empty() or not (ring.back()[1] as Dictionary).has("hp") or is_instance_valid(ng.call("obj", id)):
			continue
		var due := int(missing_hulls.get(id, now + 1200))
		if now >= due and packet.get_size() < 1 + 4 * MAX_HULLS:
			packet.put_u32(id)
			due = now + 2200
		waiting[id] = due
	missing_hulls = waiting
	if packet.get_size() > 1:
		_send(packet, 1)

func _answer_hulls(peer: int, packet: StreamPeerBuffer) -> void:
	var bytes := packet.get_available_bytes()
	if bytes == 0 or bytes > MAX_HULLS * 4 or bytes % 4 != 0:
		return
	var client: Dictionary = (session.get("clients") as Dictionary).get(peer, {})
	var now := Time.get_ticks_msec()
	if int(client.get("stage", -1)) != STAGE_LIVE or client.has("catchup_t") or now < int(hull_requests.get(peer, 0)):
		return
	hull_requests[peer] = now + 500
	var ng := _live_game()
	if ng == null:
		return
	var part: Object = ng.get("vehicles_part")
	if part == null:
		return
	var tracked: Dictionary = part.get("_track")
	while packet.get_available_bytes() >= 4:
		var id := packet.get_u32()
		var hull := ng.call("obj", id) as Node
		if not is_instance_valid(hull):
			continue
		var entry: Array = tracked.get(hull.get_instance_id(), [])
		if entry.size() < 2 or int(entry[0]) != id or int(entry[1]) != KIND_VEHICLE or bool(hull.get("dead")):
			continue
		var reply := StreamPeerBuffer.new()
		reply.put_u8(HULL_DESC)
		ng.call("_put_event", reply, part.call("_spawn_event", hull, KIND_VEHICLE, id))
		_send(reply, peer)

func _restore_hull(peer: int, packet: StreamPeerBuffer) -> void:
	if peer != 1 or missing_hulls.is_empty() or packet.get_available_bytes() < 2:
		return
	var ng := _live_game()
	if ng == null or bool(session.get("hold_game")):
		return
	var ev: Array = ng.call("_get_event", packet)
	if ev.size() != 3 or int(ev[0]) != SPAWN_V or not missing_hulls.has(ev[1]):
		return
	var id := int(ev[1])
	var part: Object = ng.get("vehicles_part")
	if part != null and (part.get("_rings") as Dictionary).has(id) and not is_instance_valid(ng.call("obj", id)):
		part.call("_spawn_vehicle", id, ev[2])
	missing_hulls.erase(id)

# HP on buildings normally arrives with reliable world events. A lost event
# can stall that queue while vehicle snapshots continue. Send small absolute
# readings so repair and damage converge without replaying either action.
func _publish_site_health() -> void:
	var clients: Dictionary = session.get("clients")
	var live: Array[int] = []
	for peer: int in clients:
		if int(clients[peer].stage) == STAGE_LIVE and not clients[peer].has("catchup_t"):
			live.append(peer)
	if live.is_empty():
		return
	var ng := _live_game()
	if ng == null:
		return
	var supply: Node = session.get_tree().current_scene.get("supply")
	if supply == null:
		return
	var sites: Array = (supply.get("fobs") as Array) + (supply.get("posts") as Array) + (supply.get("facilities") as Array)
	if sites.is_empty():
		return
	var packet := StreamPeerBuffer.new()
	packet.put_u8(SITE_HEALTH)
	packet.put_u64(int(ng.get("_tick_usec")))
	next_site %= sites.size()
	for i in mini(SITES_PER_PACKET, sites.size()):
		var site := sites[next_site] as Node
		next_site = (next_site + 1) % sites.size()
		if not is_instance_valid(site) or float(site.get("hp")) <= 0.0:
			continue
		var id := int(ng.call("id_of", site))
		if id > 0:
			packet.put_u32(id)
			packet.put_float(float(site.get("hp")))
			packet.put_float(float(site.get_meta("community_base_hp_scale", 1.0)))
	if packet.get_size() > 9:
		for peer: int in live:
			_send(packet, peer)

func _site_health(peer: int, packet: StreamPeerBuffer) -> void:
	var size := packet.get_available_bytes()
	if peer != 1 or size < 20 or size > 8 + SITES_PER_PACKET * 12 or (size - 8) % 12 != 0:
		return
	var ng := _live_game()
	if ng == null or bool(session.get("hold_game")):
		return
	var stamp := packet.get_u64()
	while packet.get_available_bytes() >= 12:
		var site := ng.call("obj", packet.get_u32()) as Node
		var hp := packet.get_float()
		var scale := packet.get_float()
		if not is_instance_valid(site) or not site.has_method("max_hp") or not is_finite(hp) or hp <= 0.0:
			continue
		if not is_finite(scale) or scale < 1.0 or stamp <= int(site.get_meta("community_site_tick", -1)):
			continue
		if float(site.get("hp")) > 0.0:
			site.set_meta("community_site_tick", stamp)
			site.set_meta("community_base_hp_scale", scale)
			site.set("hp", hp)

func _send(packet: StreamPeerBuffer, peer: int, control := false) -> void:
	var mp := session.get("_mp") as SceneMultiplayer
	if mp != null:
		var mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE if control else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
		mp.send_bytes(packet.data_array, peer, mode, 0 if control else RECOVERY_CHANNEL)

func _request(peer: int, packet: StreamPeerBuffer) -> void:
	if not owner or not outgoing.has(peer):
		return
	var length := packet.get_available_bytes()
	if length < 11 or length > 9 + WINDOW * 2 or length % 2 != 1:
		return
	var transfer: Dictionary = outgoing[peer]
	if packet.get_u64() != int(transfer.id) or Time.get_ticks_msec() - int(transfer.last) < 80:
		return
	var fallback := packet.get_u8() == 1
	transfer.last = Time.get_ticks_msec()
	var data: PackedByteArray = transfer.data
	var previous := -1
	while packet.get_available_bytes() >= 2:
		var i := packet.get_u16()
		if i <= previous or i * BLOCK >= data.size():
			return
		previous = i
		var part := StreamPeerBuffer.new()
		part.put_u8(PIECE)
		part.put_u64(transfer.id)
		part.put_u16(i)
		part.put_data(data.slice(i * BLOCK, mini((i + 1) * BLOCK, data.size())))
		_send(part, peer, fallback)

func _piece(peer: int, packet: StreamPeerBuffer) -> void:
	if owner or peer != 1 or remaining <= 0 or packet.get_available_bytes() < 10:
		return
	if packet.get_u64() != token:
		return
	var i := packet.get_u16()
	if i >= blocks.size() or not blocks[i].is_empty() or packet.get_available_bytes() != mini(BLOCK, total - i * BLOCK):
		return
	blocks[i] = packet.get_data(packet.get_available_bytes())[1]
	last_piece_at = Time.get_ticks_msec()
	remaining -= 1
	if remaining > 0:
		return
	var data := PackedByteArray()
	for bytes: PackedByteArray in blocks:
		data.append_array(bytes)
	blocks.clear()
	if data.size() == total and (data[0] & 127) == 18:
		session.call("_on_packet_now", 1, data)

func send_order(data: PackedByteArray, peer: int, mode: int, channel: int) -> void:
	var mp := session.get("_mp") as SceneMultiplayer
	if mp == null:
		return
	if token == 0 or peer != 1:
		mp.send_bytes(data, peer, mode, channel)
		return
	_send_copy(mp, data, peer, mode, channel, token, local_seq)
	local_seq += 1

func send_training(packet: StreamPeerBuffer) -> bool:
	if owner or not is_instance_valid(session) or token == 0:
		return false
	send_order(packet.data_array, 1, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 2)
	return true

func send_ack(data: PackedByteArray, peer: int, mode: int, channel: int) -> void:
	var mp := session.get("_mp") as SceneMultiplayer
	if mp == null:
		return
	if not order_streams.has(peer):
		mp.send_bytes(data, peer, mode, channel)
		return
	var stream: Dictionary = order_streams[peer]
	_send_copy(mp, data, peer, mode, channel, stream.token, stream.ack_seq)
	stream.ack_seq += 1

func _send_copy(mp: SceneMultiplayer, data: PackedByteArray, peer: int, mode: int, channel: int, id: int, seq: int) -> void:
	var frame := StreamPeerBuffer.new()
	frame.put_u8(ORDER_COPY)
	frame.put_u64(id)
	frame.put_u32(seq)
	frame.put_data(data)
	mp.send_bytes(frame.data_array, peer, mode, channel)
	if frame.get_size() <= 1150 and repeats.size() < (256 if owner else 32):
		_send(frame, peer)
		repeats.append({"packet": frame, "peer": peer, "at": Time.get_ticks_msec() + 180})

func _order(peer: int, packet: StreamPeerBuffer) -> void:
	if packet.get_available_bytes() < 13 or (not owner and peer != 1):
		return
	var stream: Dictionary = order_streams.get(peer,{}) if owner else ack_stream
	if stream.is_empty():
		return
	if packet.get_u64() != int(stream.token):
		return
	var seq := packet.get_u32()
	var expected := int(stream.next)
	if seq < expected or seq > expected + 32:
		return
	var ahead: Dictionary = stream.ahead
	if ahead.has(seq):
		return
	var length := packet.get_available_bytes()
	if length > 16 * 1024 * 1024 or (seq != expected and length > 1150):
		return
	var bytes: PackedByteArray = packet.get_data(length)[1]
	if (bytes[0] & 127) != 19 and not (owner and bytes.size() == 2 and bytes[0] == TRAINER_REQUEST):
		return
	ahead[seq] = bytes
	while ahead.has(int(stream.next)):
		var n := int(stream.next)
		var data: PackedByteArray = ahead[n]
		ahead.erase(n)
		stream.next = n + 1
		session.call("_on_packet_now", peer, data)
