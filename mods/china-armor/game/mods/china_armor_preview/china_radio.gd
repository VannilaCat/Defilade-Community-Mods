extends "res://scripts/fx/radio_chatter.gd"

var bank_script: Script
var china_player: AudioStreamPlayer
var last_slot := ""
var last_clip := ""
var last_order_time := -10.0

func _init(world: Node) -> void:
	super(world)

func _ready() -> void:
	super()
	bank_script = load(OS.get_executable_path().get_base_dir().path_join("mods/china_armor_preview/voice_bank.gd"))
	bank_script.warm()
	china_player = AudioStreamPlayer.new()
	china_player.bus = RadioRig.BUS_SPK
	china_player.volume_db = RadioRig.VOICE_CALM_DB
	add_child(china_player)

func talk(who, event: StringName, words: String, in_air := false) -> void:
	# The native command and multi-squad nets can echo a shout even when the speaker was heard in the world.
	if in_air and who is Soldier and bank_script.chinese(who) and not bank_script.shout_event(event, words).is_empty():
		return
	super(who, event, words, in_air)

func order(unit: int, act: int) -> void:
	var cmd: Node = game.get("command")
	if cmd == null or not bank_script.ready_bank or act < 0 or act > 2:
		super(unit, act)
		return
	var role := ""
	if unit == Unit.INFANTRY:
		for soldier in cmd.get("selected_men"):
			if is_instance_valid(soldier) and bank_script.chinese(soldier.get("body")):
				role = "infantry"
				break
	else:
		for hull in cmd.get("selected_vehicles"):
			if not is_instance_valid(hull) or not _side_ok(int(hull.team)):
				continue
			if bank_script.chinese(hull):
				role = _vehicle_role(hull)
			break
	if role.is_empty():
		super(unit, act)
		return
	_play_china(role + "/" + str(["select","move","attack"][act]))

func _vehicle_role(hull: Node) -> String:
	if hull.get("heli") != null:
		return "heli" if hull.heli.rotor_audible() else "heli_cold"
	match int(hull.get("kind")):
		Vehicle.Kind.ARTILLERY, Vehicle.Kind.SCUD: return "artillery"
		Vehicle.Kind.SAM: return "aa"
	return "armour"

func china_mission(cmd: Node, launcher: Node, smoke: bool) -> bool:
	if cmd != game.get("command") or cmd.get("net_says") != null or not is_instance_valid(launcher):
		return false
	for hull in cmd.get("selected_vehicles"):
		if is_instance_valid(hull) and hull.get("launcher") == launcher and bank_script.chinese(hull):
			if _vehicle_role(hull) == "artillery":
				_play_china("artillery/smoke" if smoke else "artillery/attack")
				return true
	return false

func _play_china(slot: String) -> void:
	if not enabled or _hushed() or not bank_script.slots.has(slot):
		return
	var now := rig.clock()
	if slot == last_slot and now - last_order_time < 0.42:
		return
	last_slot = slot
	last_order_time = now
	_queue = _queue.filter(func(row): return int(row.prio) >= 5)
	rig.silence()
	var clips: Array = bank_script.slots[slot]
	var clip: AudioStreamWAV = clips[bank_script.pick(slot, clips.size())]
	china_player.stream = clip
	last_clip = clip.resource_name
	china_player.play()
	rig.busy_until = now + clip.get_length()

func silence() -> void:
	super()
	if is_instance_valid(china_player):
		china_player.stop()

func clear() -> void:
	super()
	last_slot = ""
	if is_instance_valid(china_player):
		china_player.stop()
