extends RefCounted

func run(game: Node, probe: Node) -> void:
	var cmd: Node = game.get("command")
	var radio: Node = game.get("radio")
	var shouts: Node = game.get("shouts")
	print("VOICE FACTORIES ",radio.get_script().resource_path," ",shouts.get_script().resource_path)
	if not radio.has_method("china_mission") or not shouts.has_method("_localized"):
		probe.fail("voice factories")
		return
	var bank: Script = radio.get("bank_script")
	var count := 0
	for key: String in bank.slots:
		count += bank.slots[key].size()
	if count != 83 or bank.shout_streams.size() != 9:
		probe.fail("voice cache")
		return
	var home: Vector3 = game.call("_home",0)
	var forward: Vector3 = game.call("inward_of",0)
	var side := forward.cross(Vector3.UP)
	var trainer: Node = probe.get_tree().root.find_child("Mod*_ai_grace",false,false)
	var rein: RefCounted = trainer.get("_reinforcements")
	var ops: Node = probe.get("lobby").get("_battle")
	var kinds: Dictionary = ops.get("_kinds")
	var shells := {}
	var i := 0
	for kind: String in ["T90","ARTILLERY","SAM","SCUD"]:
		i += 1
		shells[kind] = rein.call("_spawn_vehicle",game,0,kinds[kind],home+side*(12*i)+forward*26)
	var heli: Node = game.call("spawn_helicopter",0,home+side*50+forward*65)
	var unit_id: int = load("res://scripts/units/soldier_class.gd").get_script_constant_map().Kind.RIFLEMAN
	var squad: Node = game.call("_spawn_squad",0,game.get("squads").size(),home+side*10+forward*20,[unit_id])
	var brain: Node = squad.get("members")[0]
	var body: Node3D = brain.get("body")
	await probe.get_tree().create_timer(1.2).timeout
	var men: Array = cmd.get("selected_men")
	var hulls: Array = cmd.get("selected_vehicles")
	var roles := {"infantry":brain,"armour":shells.T90,"artillery":shells.ARTILLERY,"aa":shells.SAM,"heli_cold":heli,"heli":heli,"missile":shells.SCUD}
	for role: String in roles:
		men.clear()
		hulls.clear()
		if role == "infantry": men.append(brain)
		else: hulls.append(roles[role])
		if role.begins_with("heli"): heli.get("heli").set("_rpm",1.0 if role=="heli" else 0.0)
		for act: int in 3:
			cmd.call("_say",act)
			var want := ("artillery" if role=="missile" else role)+"/"+str(["select","move","attack"][act])
			if radio.get("last_slot") != want or not radio.get("china_player").playing or not radio.get("rig").get("_timeline").is_empty():
				probe.fail("voice dispatch "+want+" got "+str(radio.get("last_slot")))
				return
		var first: String = radio.get("last_clip")
		radio.set("last_order_time",-10.0)
		cmd.call("_say",2)
		if radio.get("last_clip") == first:
			probe.fail("consecutive repeat")
			return
		print("VOICE ROLE ",role," select/move/attack distinct, one radio")
	men.clear()
	hulls.clear()
	var gun: Node3D = shells.ARTILLERY
	hulls.append(gun)
	var aim := gun.global_position + forward*170.0
	var launcher: Node = gun.get("launcher")
	cmd.set("_aiming",launcher)
	cmd.set("_aim_radius",launcher.call("min_sheaf"))
	radio.set("last_slot","")
	cmd.call("_commit_fire_mission",aim)
	if radio.get("last_slot")!="artillery/attack":
		probe.fail("fire mission voice: "+str(launcher.call("refusal",aim)))
		return
	launcher.call("cease")
	hulls.clear()
	hulls.append(gun)
	var smoke_ok: bool = ops.call("_send_smoke",gun,aim)
	print("VOICE SMOKE order=",smoke_ok," refusal=",launcher.call("refusal",aim)," selected=",hulls.size())
	if smoke_ok: radio.call("china_mission",cmd,launcher,true)
	if not smoke_ok or radio.get("last_slot")!="artillery/smoke":
		probe.fail("smoke order")
		return
	print("VOICE PLZ live fire and smoke accepted, radio=",radio.get("last_clip"))
	var vol := AudioServer.get_bus_index("RadioSpk")
	var shout_bus := AudioServer.get_bus_index("Shouts")
	var rig_settings: Script = load("res://scripts/fx/radio_rig.gd")
	var volumes: Script = load("res://scripts/fx/sound_levels.gd")
	var orig: float = rig_settings.get("level")
	var orig_sh: float = volumes.get("shouts")
	rig_settings.call("set_level",1.0)
	volumes.call("set_shouts",1.0)
	var base := Vector2(AudioServer.get_bus_volume_db(vol),AudioServer.get_bus_volume_db(shout_bus))
	rig_settings.call("set_level",0.1)
	volumes.call("set_shouts",0.1)
	var delta := base-Vector2(AudioServer.get_bus_volume_db(vol),AudioServer.get_bus_volume_db(shout_bus))
	rig_settings.call("set_level",orig)
	volumes.call("set_shouts",orig_sh)
	if delta.x < 19 or delta.y < 19:
		probe.fail("voice volume")
		return
	print("VOICE LEVEL reduction dB ",delta)
	for pair: Array in [["dive_drone","under_fire"],["cmd_armour","spot_armour"],["kill","kill"],["recover","casualty"]]:
		shouts.call("clear")
		shouts.set("_pivot",body.global_position)
		shouts.set("_listener",body.global_position)
		if not shouts.call("talk",body,pair[0],"") or shouts.get("_queue").is_empty():
			probe.fail("shout enqueue "+str(pair))
			return
		var pending: int = radio.get("_queue").size()
		radio.call("talk",body,pair[0],"",true)
		if radio.get("_queue").size() != pending:
			probe.fail("native radio echoed China shout")
			return
		shouts.call("_start",body,"cn_"+str(pair[1]),3,"")
		await probe.get_tree().create_timer(0.18).timeout
		var found := false
		for player in shouts.get("_dry"):
			if player.playing and player.stream != null and player.stream.resource_name.begins_with("shouts/shouts_"+str(pair[1])):
				found = true
		if not found:
			probe.fail("shout play "+str(pair))
			return
		print("VOICE SHOUT ",pair[1]," native slot ",shouts.get("current_take"))
	var factions: Node = probe.get_tree().root.find_child("Mod*_china_armor_preview",false,false)
	factions.call("set_china_teams",PackedByteArray(),1)
	var stock_ids: Dictionary = load("res://scripts/core/faction.gd").get_script_constant_map().Kind
	for faction: int in [stock_ids.RED,stock_ids.BLUE]:
		game.get_script().call("apply_factions",[faction,stock_ids.BLUE if faction==stock_ids.RED else stock_ids.RED])
		var tank: Node = rein.call("_spawn_vehicle",game,0,kinds.T90,home+forward*70)
		cmd.get("selected_vehicles").clear()
		cmd.get("selected_vehicles").append(tank)
		cmd.get("selected_men").clear()
		radio.call("clear")
		var stock_voice: String = radio.get("cast").call("hull_voice", tank)
		radio.get("book").call("warm", stock_voice)
		if not await probe.until(func():return radio.get("book").call("stream",stock_voice)!=null,30):
			probe.fail("stock voice resource unavailable "+stock_voice)
			return
		cmd.call("_say",1)
		print("VOICE STOCK faction=",game.call("faction_of",0)," team=",tank.get("team")," queue=",radio.get("_queue")," slot=",radio.get("last_slot"))
		if radio.get("last_slot")!="" or radio.get("_queue").is_empty():
			probe.fail("stock radio "+str(faction))
			return
		if not await probe.until(func():return radio.get("rig").get("_voice").any(func(player):return player.playing),8):
			probe.fail("stock audio never started "+str(faction))
			return
		print("VOICE STOCK PLAYING ",faction)
	print("VOICE PASS 83 PCM")
	probe.get_tree().quit()
