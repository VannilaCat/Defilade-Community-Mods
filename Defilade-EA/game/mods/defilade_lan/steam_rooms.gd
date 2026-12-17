extends RefCounted
## Keep Steam transport separate from native public matchmaking. Steam room
## codes identify a host and a compatible build. They are not passwords.
const BASE_ID := 76561197960265728
const DIGITS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const PREFIX := "EA38"

static func supported(game: Node, session: Node) -> bool:
	if not is_instance_valid(game) or not is_instance_valid(session):
		return false
	var link := game.get_node_or_null("SteamLink")
	return link!=null and link.get("on")==true and int(link.get("my_id"))>BASE_ID \
		and session.has_method(&"host_steam") and session.has_method(&"join_steam") \
		and session.has_method(&"_steam_can") and bool(session.call(&"_steam_can"))

static func _checksum(body: String, room_build: String) -> String:
	return (room_build + "/" + body).sha256_text().left(4).to_upper()

static func encode(host_id: int, room_build: String) -> String:
	var account := host_id - BASE_ID
	if account<=0 or account>0xffffffff:
		return ""
	var body := ""
	for _i in 7:
		body=DIGITS[account & 31]+body
		account >>= 5
	return "%s-%s-%s-%s" % [PREFIX,body.left(4),body.right(3),_checksum(body,room_build)]

static func decode(code: String, room_build: String) -> int:
	var clean := code.strip_edges().to_upper().replace("-","").replace(" ","")
	if clean.length()!=PREFIX.length()+11 or not clean.begins_with(PREFIX):
		return 0
	var body := clean.substr(PREFIX.length(),7)
	if clean.right(4)!=_checksum(body,room_build):
		return 0
	var account := 0
	for c in body:
		var i := DIGITS.find(c)
		if i<0:return 0
		account=(account<<5) | i
	return BASE_ID+account if account>0 and account<=0xffffffff else 0

static func connect_peer(session: Node, hosting: bool, host_id: int) -> int:
	var result: int
	if hosting:
		result = int(session.call(&"host_steam"))
	else:
		if host_id<=BASE_ID or host_id>BASE_ID+0xffffffff:
			return ERR_INVALID_PARAMETER
		result = int(session.call(&"join_steam",host_id))
	return result

# A native private lobby can rendezvous without exchanging an account code.
# Keep its seat, map, ready and chat data entirely under the game's control.
const PARTY_KEY := "defilade_community_v1"
var lobby: Object
var room_id := 0
var owner_id := 0
var owner := false
var _tag := ""
var _published := false
var _next_check := 0

static func is_private(room: Object) -> bool:
	return is_instance_valid(room) and room.in_lobby() and not room.public \
		and str(room.state) == "open" and is_instance_valid(room.link) and room.link.on

func active() -> bool:
	return room_id > 0

func select_party(room: Object, build: String) -> bool:
	if not is_private(room):
		return false
	var id := int(room.lobby)
	var host := int(room.link.owner_of(id))
	if id <= 0 or host <= BASE_ID or host != int(room.owner_id):
		return false
	if (host == int(room.link.my_id)) != bool(room.i_am_owner()):
		return false
	lobby = room
	room_id = id
	owner_id = host
	owner = room.i_am_owner()
	_tag = build + "-" + ("%d/%d" % [id, host]).sha256_text().left(12)
	_next_check = 0
	return true

func current() -> bool:
	return active() and is_private(lobby) and int(lobby.lobby) == room_id \
		and int(lobby.owner_id) == owner_id and int(lobby.link.owner_of(room_id)) == owner_id \
		and bool(lobby.i_am_owner()) == owner

func members() -> Array:
	return lobby.link.members_of(room_id) if current() else []

func allows_peer(peer: Object, id: int) -> bool:
	if not is_instance_valid(peer) or not peer.has_method("get_steam_id_for_peer_id"):
		return false
	var account := int(peer.call("get_steam_id_for_peer_id", id))
	return account > BASE_ID and account != owner_id and account in members()

func problem() -> String:
	if not current():
		return "原版私密房已经关闭或更换了房主，请返回多人游戏。"
	if owner and not _published:
		return ""
	var value := str(lobby.link.lobby_data(room_id, PARTY_KEY))
	if value.is_empty():
		return "请等待房主在原版私密房中开启 MOD 扩展大厅。"
	if value != _tag:
		return "房间版本或房主已变化，请使用相同整合包重新进房。"
	return ""

func announce() -> void:
	if owner and current():
		_published = true
		lobby.link.set_lobby_data(room_id, PARTY_KEY, _tag)
		_next_check = Time.get_ticks_msec() + 3000

func poll_due() -> bool:
	var now := Time.get_ticks_msec()
	if not active() or now < _next_check:
		return false
	_next_check = now + 1000
	return true

func withdraw() -> void:
	if _published and is_instance_valid(lobby) and lobby.in_lobby() and int(lobby.lobby) == room_id \
			and lobby.i_am_owner() and is_instance_valid(lobby.link) and lobby.link.on \
			and int(lobby.link.owner_of(room_id)) == owner_id and lobby.link.lobby_data(room_id, PARTY_KEY) == _tag:
		lobby.link.set_lobby_data(room_id, PARTY_KEY, "")
	_published = false

func clear() -> void:
	withdraw()
	lobby = null
	room_id = 0
	owner_id = 0
	owner = false
	_tag = ""
