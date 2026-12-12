extends CanvasLayer

const PACKET := 126
const INTERVAL_MS := 1000
const LIFETIME := 7.0
const PING_COLOUR := Color("ffd67a")


class MapOverlay extends Node2D:
	var marks: Array[Dictionary] = []

	func _draw() -> void:
		var radar := get_parent() as Control
		var bounds: Rect2 = radar.call("_map_rect")
		var inset := bounds.grow(-12.0)
		if not inset.has_area():
			return
		for mark: Dictionary in marks:
			var at: Vector2 = radar.call("_world_to_map", mark.world)
			at.y = clampf(at.y, inset.position.y, inset.end.y)
			var span: Vector2 = radar.call("_glass_span", bounds, at.y)
			at.x = clampf(at.x, span.x + 10.0, span.y - 10.0)
			draw_circle(at, 8.0, Color("342b19"), true, -1.0, true)
			draw_arc(at, 8.0, 0.0, TAU, 24, PING_COLOUR, 1.5, true)
			var label := str(mark.seat)
			var font := ThemeDB.fallback_font
			var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_string(font, at + Vector2(-width * 0.5, 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, PING_COLOUR)

var _net: Script
var _session: Node
var _host := false
var _live := -1
var _button := Button.new()
var _armed := false
var _last_sent := -INTERVAL_MS
var _last_received := {}
var _map_overlay: MapOverlay
var _marks: Array[Dictionary] = []


func _ready() -> void:
	layer = 106
	_button.text = "Tactical Ping"
	_button.toggle_mode = true
	_button.focus_mode = Control.FOCUS_NONE
	add_child(_button)
	_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_button.offset_left = -137
	_button.offset_right = -17
	_button.offset_top = -63
	_button.offset_bottom = -33
	_button.toggled.connect(func(on: bool): _armed = on)
	_button.hide()
	set_process(false)
	set_process_input(false)


func attach(net: Script, session: Node, host: bool) -> void:
	detach()
	var handlers: Dictionary = session.get("handlers")
	if handlers.has(PACKET) or net.get_script_constant_map().Msg.values().has(PACKET):
		return
	_net = net
	_session = session
	_host = host
	_live = int(net.get_script_constant_map().Stage.LIVE)
	handlers[PACKET] = _receive
	set_process(true)
	set_process_input(true)


func detach() -> void:
	if is_instance_valid(_session):
		var handlers: Dictionary = _session.get("handlers")
		if handlers.get(PACKET) == _receive:
			handlers.erase(PACKET)
	_session = null
	for mark: Dictionary in _marks:
		if is_instance_valid(mark.marker):
			mark.marker.queue_free()
	_marks.clear()
	if is_instance_valid(_map_overlay):
		_map_overlay.queue_free()
	_map_overlay = null
	_last_received.clear()
	_last_sent = -INTERVAL_MS
	_armed = false
	_button.set_pressed_no_signal(false)
	_button.hide()
	set_process(false)
	set_process_input(false)


func _game() -> Node:
	if not is_instance_valid(_session) or int(_session.get("stage")) != _live:
		return null
	var game := get_tree().current_scene
	if not is_instance_valid(game) or not game.has_method("net_build_match") or game.get("_menu_backdrop") or game.get("match_over"):
		return null
	return game if is_instance_valid(game.get("command")) and is_instance_valid(game.get("arena")) else null


func _process(_delta: float) -> void:
	var game := _game()
	_button.visible = game != null and not bool(_session.get("watching")) and not get_tree().paused and game.get("hud") != null and not game.get("hud").get("panels_tucked")
	if not _button.visible and _armed:
		_armed = false
		_button.set_pressed_no_signal(false)
	if game != null and not _marks.is_empty():
		_sync_minimap(game)


func _sync_minimap(game: Node) -> void:
	var hud: Node = game.get("hud")
	if not is_instance_valid(hud):
		return
	# Resolve the radar after boot so this script doesn't preload native classes
	# before the lobby and weapon overlays have mounted.
	var radar: Control
	var sidebar: Node = game.get("command").get("_rts_sidebar")
	if is_instance_valid(sidebar):
		radar = sidebar.get("_expanded_radar") as Control
		if not is_instance_valid(radar) or not radar.is_visible_in_tree():
			radar = sidebar.get("_compact_radar") as Control
	if not is_instance_valid(radar) or not radar.is_visible_in_tree():
		var field: Node = hud.get("_radar")
		radar = field.get("radar") as Control if is_instance_valid(field) else null
	if not is_instance_valid(radar) or not radar.is_visible_in_tree():
		return
	if not is_instance_valid(_map_overlay) or _map_overlay.get_parent() != radar:
		if is_instance_valid(_map_overlay):
			_map_overlay.queue_free()
		_map_overlay = MapOverlay.new()
		_map_overlay.name = "CommunityMinimapPings"
		_map_overlay.z_index = 20
		radar.add_child(_map_overlay, false, Node.INTERNAL_MODE_BACK)
	_map_overlay.marks = _marks
	_map_overlay.queue_redraw()


func _input(event: InputEvent) -> void:
	if not _button.visible or not event is InputEventMouseButton or not event.pressed:
		return
	if not ((_armed and event.button_index == MOUSE_BUTTON_LEFT) or (event.ctrl_pressed and event.button_index == MOUSE_BUTTON_MIDDLE)):
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered != null and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return
	_armed = false
	_button.set_pressed_no_signal(false)
	get_viewport().set_input_as_handled()
	var game := _game()
	if game != null:
		_submit(game.get("command").call("_ground_under_mouse"))


func _valid_point(game: Node, point: Vector3) -> bool:
	var half := float(game.get("arena").get("half"))
	return point.is_finite() and absf(point.x) <= half and absf(point.z) <= half and absf(point.y) <= 500.0


func _submit(point: Vector3) -> void:
	var game := _game()
	var now := Time.get_ticks_msec()
	if game == null or bool(_session.get("watching")) or not _valid_point(game, point) or now - _last_sent < INTERVAL_MS:
		return
	_last_sent = now
	if _host:
		_relay(game, int(_session.get("my_team")), int(_session.get("my_force")) + 1, point)
	else:
		var packet := _packet(point)
		_session.call("send", packet, 1)
		_show(game, point, int(_session.get("my_force")) + 1)


func _packet(point: Vector3) -> StreamPeerBuffer:
	var packet: StreamPeerBuffer = _net.call("packet", PACKET)
	packet.put_float(point.x)
	packet.put_float(point.y)
	packet.put_float(point.z)
	return packet


func _receive(peer: int, packet: StreamPeerBuffer) -> void:
	var game := _game()
	if game == null or packet.get_available_bytes() != (12 if _host else 13) or (not _host and peer != 1):
		return
	var point := Vector3(packet.get_float(), packet.get_float(), packet.get_float())
	if not _valid_point(game, point):
		return
	if not _host:
		_show(game, point, packet.get_u8())
		return
	var clients: Dictionary = _session.get("clients")
	var client: Dictionary = clients.get(peer, {})
	if int(client.get("stage", -1)) != _live or int(client.get("team", -1)) < 0:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_received.get(peer, -INTERVAL_MS)) < INTERVAL_MS:
		return
	_last_received[peer] = now
	_relay(game, int(client.team), int(client.get("force", 0)) + 1, point, peer)


func _relay(game: Node, team: int, seat: int, point: Vector3, sender := 0) -> void:
	if team < 0:
		return
	if int(_session.get("my_team")) == team:
		_show(game, point, seat)
	var packet := _packet(point)
	packet.put_u8(clampi(seat, 1, 10))
	var clients: Dictionary = _session.get("clients")
	for id: int in clients:
		if id != sender and int(clients[id].get("stage", -1)) == _live and int(clients[id].get("team", -1)) == team:
			_session.call("send", packet, id)


func _show(game: Node, point: Vector3, seat: int) -> void:
	var marker := Label3D.new()
	marker.name = "CommunityBattlePing"
	marker.text = "▼ %d" % clampi(seat, 1, 10)
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.fixed_size = true
	marker.no_depth_test = true
	marker.font_size = 30
	marker.outline_size = 8
	marker.modulate = PING_COLOUR
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.get("arena").add_child(marker)
	marker.global_position = point + Vector3.UP * 7.0
	var mark := {"marker": marker, "world": Vector2(point.x, point.z), "seat": clampi(seat, 1, 10)}
	_marks.append(mark)
	get_tree().create_timer(LIFETIME).timeout.connect(_expire.bind(mark))


func _expire(mark: Dictionary) -> void:
	_marks.erase(mark)
	if is_instance_valid(mark.marker):
		mark.marker.queue_free()
	if is_instance_valid(_map_overlay):
		_map_overlay.queue_redraw()
