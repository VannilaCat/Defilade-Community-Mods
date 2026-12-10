extends Node

var game: Node
var lobby: Node
var net: Script
var dir := OS.get_environment("DEFI_COOP_DIR")
var guest := int(OS.get_environment("DEFI_COOP_GUEST"))
var guests := int(OS.get_environment("DEFI_COOP_COUNT"))
var port := int(OS.get_environment("DEFI_COOP_PORT"))
var calls := {}
var heavy := OS.has_environment("DEFI_COOP_HEAVY")
var health_trial := OS.has_environment("DEFI_COOP_HEALTH")
var full_orders := OS.has_environment("DEFI_COOP_FULL_ORDERS")
var artillery: Array[Node] = []
var packed_parts := {}
const SAMPLE_SECONDS := 12.0
const SOUND_BURSTS := 5.0
const SOUNDS_PER_BURST := 40

func _ready() -> void:
	run.call_deferred()

func until(check: Callable, seconds: float = 30.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if check.call():
			return true
		await get_tree().create_timer(0.12).timeout
	return false

func fail(note: String) -> void:
	push_error("COOP FAIL " + note)
	get_tree().quit(1)

func run() -> void:
	net = load("res://scripts/core/net.gd") as Script
	lobby = get_tree().root.find_child("Mod*_defilade_lan", false, false)
	if not await until(func():
		game = get_tree().current_scene
		return is_instance_valid(game) and game.get("tester_menu") != null and game.get("tester_menu").visible, 115):
		fail("main menu")
		return
	game.call("set_graphics", 2 if OS.has_environment("DEFI_CITY_RENDER") else 0)
	if OS.has_environment("DEFI_ALLIED_ECON"):
		await allied_economy()
		return
	if OS.has_environment("DEFI_ALLIED282"):
		await allied282(OS.get_environment("DEFI_ALLIED282") == "improved")
		return
	if OS.has_environment("DEFI_FIELD281"):
		await field281()
		return
	if OS.has_environment("DEFI_MAP_CYCLE"):
		await map_cycle()
		return
	if OS.has_environment("DEFI_MAP277"):
		await map277()
		return
	if OS.has_environment("DEFI_FIELD276"):
		await field276()
		return
	if OS.has_environment("DEFI_FIELD275"):
		var probe := load(OS.get_executable_path().get_base_dir().path_join("mods/zz_coop_probe/field275.gd")).new() as Node
		add_child(probe)
		await probe.call("run",self)
		return
	if OS.has_environment("DEFI_FIELD274") or OS.has_environment("DEFI_PERF274"):
		var probe := load(OS.get_executable_path().get_base_dir().path_join("mods/zz_coop_probe/field274.gd")).new() as Node
		add_child(probe)
		await probe.call("run",self)
		return
	if OS.has_environment("DEFI_COOP_AUDIT"):
		var paths: Array[String] = []
		var root := OS.get_executable_path().get_base_dir()
		collect_scripts(root.path_join("mods"), paths)
		collect_scripts(root.path_join("Defilade-zh-CN"), paths)
		if OS.has_environment("DEFI_COOP_SRC_AUDIT"):
			collect_scripts(OS.get_environment("DEFI_COOP_SRC_AUDIT"),paths)
		for path in paths:
			var script := load(path) as Script
			if script == null or not script.can_instantiate():
				fail("script failed to load " + path)
				return
		var trainer := get_tree().root.find_child("Mod*_ai_grace",false,false)
		var inputs: Dictionary = trainer.get("_inputs")
		for key: String in ["player_tickets","ai_tickets"]:
			if int(inputs[key].value) != 200:
				fail("new install tickets " + key)
				return
			inputs[key].value = 73
		trainer.call("_on_reset")
		if int(inputs.player_tickets.value) != 200 or int(inputs.ai_tickets.value) != 200:
			fail("reset tickets")
			return
		if OS.get_environment("DEFI_COOP_VERSION")=="2.71":
			var help_btn := game.find_child("CommunityHideHelp",true,false) as CheckBox
			var train_btn := game.find_child("CommunityHideTrainer",true,false) as CheckBox
			if help_btn==null or train_btn==null:
				fail("shortcut visibility controls missing")
				return
			help_btn.button_pressed = true
			train_btn.button_pressed = true
			var store := ConfigFile.new()
			var persisted := store.load("user://defilade_window_mode.cfg")==OK and bool(store.get_value("interface","hide_help_button",false)) and bool(store.get_value("interface","hide_trainer_button",false))
			help_btn.button_pressed = false
			var independent: bool = Engine.get_meta("community_hide_trainer_button",false)
			train_btn.button_pressed = false
			if not persisted or not independent:
				fail("shortcut visibility persistence")
				return
			print("SETTINGS PASS independent F1/F8 controls and saved flags")
		if OS.has_environment("DEFI_DENSITY277") and not _bench_density_277():
			fail("contact density regression");return
		print("F8 PASS fresh and reset 200/200")
		if OS.get_environment("DEFI_COOP_VERSION") == "2.85":
			var hook: Callable = Engine.get_meta("community_vehicle_codex_open", Callable())
			if not hook.is_valid():
				fail("codex hook")
				return
			hook.call()
			var codex: Object = hook.get_object()
			var entries: Array = codex.get("_entries")
			var key := CommandLayer.Tool.AMMO_TRUCK
			var base: float = RtsSettings.i().tool_cost[key]
			var stock: float = preload("res://scripts/modes/infantry_mode.gd").price(key,base)
			var effective := RtsSettings.cost(key)
			print("AUDIT285 codex=",entries.size()," visible=",codex.get("_root").visible," stock_ammo=",stock," actual=",effective)
			var helis := load("res://scripts/vehicles/helicopter.gd") as Script
			var reach := float(helis.get_script_constant_map().get("HF_MAX",0.0))
			print("AUDIT285 missile=",reach," moving=",CommandRows.hull_reach(false)," stationary=",CommandRows.hull_reach(true))
			if entries.is_empty() or not codex.get("_root").visible or not is_equal_approx(effective,2.0*stock) or not is_equal_approx(reach,199.75):
				fail("codex or ammo price")
				return
			codex.call("close_codex")
		if OS.get_environment("DEFI_COOP_VERSION") == "2.88":
			var reach_before := IndirectReach.k
			var codex_hook: Callable = Engine.get_meta("community_vehicle_codex_open", Callable())
			codex_hook.call()
			var codex: Object = codex_hook.get_object()
			var expected := {"blue_himars":560.0, "blue_m119":520.0, "red_d30":520.0,
				"red_grad":352.0, "red_tos":187.85, "rebel_bm13":272.0,
				"rebel_scud":364.0, "cn_plz05":520.0, "cn_df11":560.0}
			var matched := {}
			for entry: Dictionary in codex.get("_entries"):
				if expected.has(entry.id):
					matched[entry.id] = entry.max_range
			print("RANGE288 codex ", matched, " restored=", IndirectReach.k)
			if matched.size() != expected.size() or not is_equal_approx(IndirectReach.k, reach_before):
				fail("codex reach preview"); return
			for id: String in expected:
				if not is_equal_approx(float(matched[id]), float(expected[id])):
					fail("codex reach " + id); return
			codex.call("close_codex")
			var shown := false
			for link: Node in lobby.get("_panel").find_children("*","LinkButton",true,false):
				if link.tooltip_text == "https://github.com/VannilaCat/Defilade-Community-Mods" and "GitHub" in link.text:
					shown = link.pressed.has_connections()
			if not shown: fail("GitHub lobby footer");return
			print("FOOTER288 PASS")
		if OS.get_environment("DEFI_COOP_VERSION") == "2.86":
			var links: Array[Node] = lobby.get("_panel").find_children("*","LinkButton",true,false)
			if not links.any(func(n: Node) -> bool: return n.tooltip_text == "https://space.bilibili.com/184383277"):
				fail("missing author profile")
				return
			lobby.call("_open_vehicle_codex")
			var codex: Object = Engine.get_meta(&"community_vehicle_codex_open").get_object()
			var recruits: Array = codex.get("_filtered")
			print("BAL286 front menu recruits=",recruits.size())
			if recruits.size()<18 or not recruits.any(func(e: Dictionary):return e.id=="cn_99a" and e.price_skirmish==1368) or not recruits.any(func(e: Dictionary):return e.id=="blue_m119" and e.price_skirmish==699):
				fail("front menu recruit price")
				return
			codex.call("close_codex")
		print("COOP PASS loaded ", paths.size(), " installed GDScript files")
		get_tree().quit()
		return
	if not is_instance_valid(lobby):
		fail("LAN lobby not loaded")
		return
	if OS.has_environment("DEFI_FIELD273"):
		var probe := load(OS.get_executable_path().get_base_dir().path_join("mods/zz_coop_probe/field273.gd")).new() as Node
		add_child(probe)
		await probe.call("run",self)
		return
	if OS.has_environment("DEFI_FIELD272"):
		await field272()
		return
	if OS.has_environment("DEFI_CAPTURE_TRIAL"):
		await capture_trial()
		return
	if OS.has_environment("DEFI_SOLO_SMOKE"):
		await solo_smoke()
		return
	if OS.has_environment("DEFI_TRAINER_SEAT279"):
		await trainer_seat279()
		return
	if OS.has_environment("DEFI_AI_REPACK"):
		await observe_ai_repack()
		return
	if OS.has_environment("DEFI_AI_COMPARE"):
		await compare_commander()
		return
	if OS.has_environment("DEFI_EQUIP270"):
		await equipment270()
		return
	if OS.has_environment("DEFI_CARD_TRIAL"):
		lobby.get("_port").value = port
		lobby.get("_scout").button_pressed = true
		lobby.call("_host")
		lobby.get("_lobby").call("set_slot",1,1)
		lobby.call("_choose_faction",2,0)
		lobby.call("_toggle_ready")
		await lobby.call("_start")
		get_tree().paused = false
		await get_tree().create_timer(1.0).timeout
		await audit_vehicle_cards()
		await audit_radar_scout()
		get_tree().quit()
		return
	if OS.has_environment("DEFI_SOLO_VOICES"):
		var trainer: Node = get_tree().root.find_child("Mod*_ai_grace",false,false)
		trainer.get("conf").country = "china"
		var menu: Node = game.get("tester_menu")
		menu.emit_signal("play_pressed",int(menu.get("map_idx")))
		get_tree().paused = false
		if not await until(func():return game.get("tester_menu")==null and game.get("command")!=null and game.get("supply")!=null and not Engine.get_meta("community_china_teams",PackedByteArray()).is_empty(),100):
			fail("solo China faction")
			return
		var cl: Node = game.get("command")
		var team := int(game.get("player_team"))
		var kin: Dictionary = load("res://scripts/vehicles/vehicle.gd").get_script_constant_map().Kind
		var hull: Node = trainer.get("_reinforcements").call("_spawn_vehicle",game,team,kin.T90,game.call("_home",team)+Vector3(30,0,10))
		cl.get("selected_men").clear()
		cl.get("selected_vehicles").clear()
		cl.get("selected_vehicles").append(hull)
		var radio: Node = game.get("radio")
		for action: int in 3:
			cl.call("_say",action)
			if not radio.get("china_player").playing or radio.get("last_slot")!="armour/"+str(["select","move","attack"][action]):
				fail("solo China radio "+str(action))
				return
		print("VOICE SOLO PASS native radio on team ",team)
		if OS.has_environment("DEFI_SOLO_REVERSE"):
			await get_tree().create_timer(2.0).timeout
			if not await press_reverse(cl,hull) or hull.get("way_back") == null:
				fail("solo reverse path")
				return
			print("REVERSE SOLO PASS")
		get_tree().quit()
		return
	if OS.has_environment("DEFI_ACTION_TRIAL") or OS.has_environment("DEFI_FIELD269"):
		lobby.get("_port").value = port
		lobby.call("_host")
		lobby.get("_lobby").call("set_slot",1,1)
		lobby.get("_lobby").call("set_slot",2,1)
		lobby.call("_choose_faction",2,0)
		lobby.call("_toggle_ready")
		await lobby.call("_start")
		get_tree().paused = false
		if OS.has_environment("DEFI_FIELD269"):
			await field269()
		elif OS.has_environment("DEFI_VOICE_TRIAL"):
			var trial: Script = load(OS.get_executable_path().get_base_dir().path_join("mods/zz_coop_probe/voice_trial.gd"))
			await trial.new().run(game, self)
		elif OS.has_environment("DEFI_TRENCH_TRIAL"):
			await trench_field_trial()
		else:
			await action_trial()
		return
	if OS.has_environment("DEFI_GUN_TRIAL"):
		await gun_trial()
		return
	if OS.has_environment("DEFI_AI_TRIAL"):
		await ai_trial()
		return
	if guest == 0:
		await host()
	else:
		await client()

func collect_scripts(path: String, scripts: Array[String]) -> void:
	for name in DirAccess.get_files_at(path):
		if name.ends_with(".gd"):
			scripts.append(path.path_join(name))
	for name in DirAccess.get_directories_at(path):
		collect_scripts(path.path_join(name), scripts)

func host() -> void:
	lobby.get("_match_mode").select(4)
	lobby.call("_mode_selected", 4)
	lobby.get("_port").value = port
	lobby.get("_scout").button_pressed = true
	lobby.get("_grace").value = 0
	if OS.has_environment("DEFI_CLOCK_ROOM"):
		lobby.get("_cadence").button_pressed = true
	if OS.has_environment("DEFI_NATURAL_START"):
		lobby.get("_fog").button_pressed = true
		lobby.get("_scout").button_pressed = false
		lobby.get("_grace").value = 5
		lobby.get("_tickets").value = 800
		lobby.get("_supply").value = 1500
	if health_trial:
		var hp_menu := lobby.get("_base_hp") as OptionButton
		hp_menu.select(hp_menu.get_item_index(5))
		lobby.get("_mp_trainer").button_pressed = true
	lobby.call("_host")
	if OS.has_environment("DEFI_TERRAIN_RULES_NET"):
		var pick: OptionButton = lobby.get("_map_picker")
		pick.select(pick.get_item_index(9))
		lobby.call("_map_selected", pick.selected)
		lobby.get("_map_size").select(1)
		lobby.get("_seat_ai_units")[5].select(1)
		lobby.get("_side_income")[0].value = 150
		lobby.get("_side_income")[1].value = 50
		lobby.call("_setup_changed")
	if OS.has_environment("DEFI_CITY_NETWORK"):
		var picker: OptionButton = lobby.get("_map_picker")
		picker.select(picker.get_item_index(1))
		lobby.call("_map_selected", picker.selected)
		var sizes: OptionButton = lobby.get("_map_size")
		sizes.select(1)
		lobby.call("_setup_changed")
	if OS.has_environment("DEFI_BOARD275"):
		lobby.call("_choose_faction",1,0)
	if health_trial or OS.has_environment("DEFI_COOP_CHINA_VOICES") or OS.has_environment("DEFI_CATALOG_NET"):
		lobby.call("_choose_faction", 2, 0)
	var state: RefCounted = lobby.get("_lobby")
	for i in range(1, 5):
		state.call("set_slot", i, 0 if i <= (1 if health_trial else guests) else 2)
	for i in range(5, 10):
		state.call("set_slot", i, (0 if i == 5 else 2) if health_trial else (1 if i < 7 else 2))
	if OS.has_environment("DEFI_FEATURE272"):
		state.call("set_slot",2,1)
		state.call("set_slot",3,1)
		lobby.get("_seat_commanders")[3].select(0)
		lobby.get("_seat_commanders")[6].select(0)
		lobby.get("_supply").value = 5000
		lobby.call("_choose_faction",2,0)
		lobby.call("_setup_changed")
	if OS.has_environment("DEFI_PVE270"):
		state.call("set_slot",2,1)
		state.call("set_slot",3,1)
		lobby.call("_choose_faction",2,0)
		if OS.has_environment("DEFI_PVE_CHINA_ENEMY"):
			lobby.call("_choose_faction",2,5)
		lobby.get("_wave_enabled").button_pressed = true
		var fields: Array = lobby.get("_wave_fields")
		for pair: Array in [[0,25],[1,1300],[2,20],[3,50],[4,200],[5,200]]:
			fields[pair[0]].value = pair[1]
		lobby.get("_wave_bias").select(2)
		lobby.get("_supply").value = 7000
		lobby.call("_setup_changed")
	if OS.has_environment("DEFI_NATURAL_PVP"):
		for slot in range(1,10):
			state.call("set_slot",slot,0 if slot == 5 else 2)
	FileAccess.open(dir.path_join("room"), FileAccess.WRITE).store_string("ready")
	if not await until(func():
		if state.get("players").size() != guests + 1:
			return false
		for i in range(1, guests + 1):
			var seat := 5 if (health_trial and i == 2) or OS.has_environment("DEFI_NATURAL_PVP") else i
			var id := int(state.call("occupant", seat))
			if id == 0 or not state.call("is_ready", id):
				return false
		return true, 100):
		fail("guest readiness " + str(state.get("players")))
		return
	lobby.call("_toggle_ready")
	await lobby.call("_start")
	if OS.has_environment("DEFI_TERRAIN_RULES_NET"):
		await verify_terrain_rules_net(true)
		return
	if OS.has_environment("DEFI_CITY_NETWORK"):
		await verify_city_network(true)
		return
	if OS.has_environment("DEFI_BOARD275"):
		await board275(true)
		return
	if OS.has_environment("DEFI_BOARD274"):
		await board274(true)
		return
	if OS.has_environment("DEFI_FEATURE272"):
		await feature272(true)
		return
	if OS.has_environment("DEFI_CATALOG_NET"):
		get_tree().paused=false
		var china := get_tree().root.find_child("Mod*_china_armor_preview",false,false)
		var ng: Node = game.get("net_game")
		var part: Node = ng.get("vehicles_part")
		var home: Vector3 = game.call("_home",0)
		var rein: RefCounted = get_tree().root.find_child("Mod*_ai_grace",false,false).get("_reinforcements")
		var specs: Dictionary = china.get("_catalog")
		for key: String in specs:
			var item: Dictionary = specs[key]
			var hull: Node = rein.call("_spawn_vehicle",game,0,item.chassis,home+Vector3(int(item.id)%3*20,0,int(item.id)%4*14))
			var desc: Array = part.call("_spawn_event",hull,2,100)
			if desc[2].get("cn_id")!=item.id:
				fail("host model ID "+key)
				return
		var ok := await until(func():return FileAccess.file_exists(dir.path_join("catalog-client")),70)
		get_tree().quit(0 if ok else 1)
		return
	if OS.has_environment("DEFI_PVE270"):
		await pve_host()
		return
	if OS.has_environment("DEFI_NATURAL_START"):
		print_starting_seat()
		if OS.has_environment("DEFI_REMOTE_REVERSE"):
			var kinds: Dictionary = load("res://scripts/vehicles/vehicle.gd").get_script_constant_map().Kind
			var tank: Node = game.call("spawn_rts_vehicle",0,game.call("_home",0)+Vector3(15,0,35),kinds.T90)
			tank.set("force",1)
			set_meta("test_reverse_hull",tank)
		await until(func(): return FileAccess.file_exists(dir.path_join("natural-client")), 85)
		var authority: Node = game.get("net_game").get("command")
		var ran := int(authority.get("orders_run"))
		print("NATURAL HOST orders=",ran," refused=",authority.get("orders_refused"))
		var ok := ran > 0 and int(authority.get("orders_refused")) == 0
		if has_meta("test_reverse_hull"):
			var v: Node = get_meta("test_reverse_hull")
			print("REMOTE REVERSE host path=",v.get("way_back") != null," entity=",v.get("china_type"))
			ok = ok and ran == 2 and v.get("way_back") != null
		get_tree().quit(0 if ok else 1)
		return
	if full_orders or heavy:
		prepare_client_units()
	if heavy:
		prepare_heavy_field()
	var ng: Node = game.get("net_game")
	var session: Node = net.get("session")
	if OS.has_environment("DEFI_COOP_NET_PROFILE"):
		game.set_meta("coop_pack", measure_part)
		ng.set("_log_on", false)
	if health_trial:
		await hp_host(ng)
		return
	var clients: Dictionary = session.get("clients")
	if OS.has_environment("DEFI_COOP_BENCH"):
		await benchmark_host(ng, session)
		return
	var handlers: Dictionary = session.get("handlers")
	var messages: Dictionary = net.get_script_constant_map().Msg
	var receive: Callable = handlers[messages.ORDER]
	handlers[messages.ORDER] = func(peer: int, packet: StreamPeerBuffer):
		var before := packet.get_position()
		packet.get_u8()
		var value: Variant = packet.get_var(false)
		packet.seek(before)
		if value is Dictionary:
			var operation := str(value.get("fn", ""))
			calls[operation] = int(calls.get(operation, 0)) + 1
		var command: Node = ng.get("command")
		var active: Node = game.get("command")
		print("COOP order in ",value.get("fn","")," role=",clients[peer].stage," spectating=",active.get("spectating")," handler=",receive)
		var ran := int(command.get("orders_run"))
		receive.call(peer, packet)
		print("EXEC ",JSON.stringify([clients[peer].force,value.n,value.fn,shared_ms(),int(command.get("orders_run"))-ran]))
		print("COOP order out ",command.get("orders_run"),"/",command.get("orders_refused")," bytes=",session.get("_sent").get(19,0), " dst=",peer)
	print("COOP SEATS ", clients.values().map(func(row): return [row.get("team"), row.get("force"), row.get("stage")]))
	var ok := await until(func():
		for id in range(1, guests + 1):
			if not FileAccess.file_exists(dir.path_join("orders" + str(id))):
				return false
		return true, 110)
	if not ok:
		fail("guest orders missing after load")
		return
	var origins := {}
	if OS.has_environment("DEFI_COOP_BASELINE"):
		var net_command: Node = ng.get("command")
		print("COOP BASELINE snapshots=", ng.get("_seq"), " orders_run=", net_command.get("orders_run"),
			" orders_refused=", net_command.get("orders_refused"), " calls=", calls)
		FileAccess.open(dir.path_join("finished"), FileAccess.WRITE).store_string("baseline")
		await get_tree().create_timer(0.4).timeout
		get_tree().quit()
		return
	for i in range(1, guests + 1):
		var info: Variant = str_to_var(FileAccess.get_file_as_string(dir.path_join("orders" + str(i))))
		for row: Array in info:
			var subject: Node3D = ng.call("obj", row[0])
			if subject != null:
				origins[row[0]] = row[1]
	var command: Node = ng.get("command")
	ok = await until(func():
		if origins.size() != guests * 2:
			return false
		for id in origins:
			var subject: Node3D = ng.call("obj", id)
			if not is_instance_valid(subject) or subject.global_position.distance_to(origins[id]) < 1.0:
				return false
		return true, 13)
	var distances := {}
	for id in origins:
		var subject: Node3D = ng.call("obj", id)
		if is_instance_valid(subject):
			distances[id] = subject.global_position.distance_to(origins[id])
	print("COOP HOST orders_run=", command.get("orders_run"), " orders_refused=", command.get("orders_refused"),
		" snapshots=", ng.get("_seq"), " calls=", calls, " distances=", distances)
	if not ok or int(command.get("orders_run")) < guests * 2 or int(command.get("orders_refused")) != 0 \
			or int(calls.get("_order_men_to", 0)) < guests or int(calls.get("_order_vehicles_to", 0)) < guests:
		fail("remote movement not executed")
		return
	print("COOP PASS host applied infantry and vehicle movement")
	if full_orders:
		FileAccess.open(dir.path_join("moves-ok"), FileAccess.WRITE).store_string("passed")
		if not await until(func():
			for i in range(1, guests + 1):
				if not FileAccess.file_exists(dir.path_join("actions-%d" % i)):
					return false
			return true, 32):
			fail("guest extended orders missing " + str(calls))
			return
		print("COOP HOST extended orders_run=", command.get("orders_run"), " refused=", command.get("orders_refused"), " calls=", calls)
		if int(command.get("orders_run")) != guests * 6 or calls.get("_order_attack",0) != guests or calls.get("_build_click",0) != guests or calls.get("_load",0) != guests or calls.get("_buy_unit",0) != guests or int(command.get("orders_refused")) != 0:
			fail("extended host rejected orders")
			return
	if OS.has_environment("DEFI_CLOCK_ROOM") and not _check_clock(): return
	FileAccess.open(dir.path_join("finished"), FileAccess.WRITE).store_string("passed")
	if OS.has_environment("DEFI_CLOCK_ROOM"):
		if not await until(func():
			for i in range(1,guests+1):
				if not FileAccess.file_exists(dir.path_join("clock-guest-%d" % i)): return false
			return true,20):
			fail("guest clock check timeout"); return
		if not _check_clock_exit(): return
	await get_tree().create_timer(0.7).timeout
	get_tree().quit()

func client() -> void:
	if not await until(func(): return FileAccess.file_exists(dir.path_join("room")), 85):
		fail("host room")
		return
	lobby.get("_address").text = "127.0.0.1:%d" % int(OS.get_environment("DEFI_COOP_RELAY"))
	lobby.call("_toggle_lobby")
	lobby.call("_join")
	var state: RefCounted = lobby.get("_lobby")
	if not await until(func(): return int(state.get("revision")) > 0 and state.call("can_choose"), 45):
		fail("room sync " + str(lobby.get("_status").text))
		return
	if guest == 1 and OS.has_environment("DEFI_COOP_DROP_START"):
		var session: Node = net.get("session")
		var handlers: Dictionary = session.get("handlers")
		if not handlers.has(119):
			fail("missing start handler")
			return
		handlers[119] = func(_from: int, _packet: StreamPeerBuffer): print("FAULT discarded reliable START")
	if not await until(func():
		var players: Dictionary = state.get("players")
		return players.size() == guests + 1 and players.values().all(func(player): return player.state != 0)):
		fail("player identities")
		return
	var assigned := int(state.get("players")[state.call("local_peer")].seat)
	if OS.has_environment("DEFI_TERRAIN_RULES_NET"):
		if lobby.get("_map_picker").get_selected_id() != 9 or lobby.get("_map_size").get_selected_id() != 3 \
				or lobby.get("_seat_ai_units")[5].selected != 1 or lobby.get("_side_income")[0].value != 150 or lobby.get("_side_income")[1].value != 50:
			fail("guest map and economy settings")
			return
	await get_tree().create_timer(0.7 * assigned).timeout
	if not await until(func():
		var id := int(state.call("local_peer"))
		if state.call("is_ready", id):
			return true
		if state.call("can_prepare"):
			lobby.call("_toggle_ready")
		return false):
		fail("guest could not prepare")
		return
	var role: Dictionary = net.get_script_constant_map().Stage
	if not await until(func():
		var s: Node = net.get("session")
		return is_instance_valid(s) and s.get("stage") == role.LIVE and game.get("command") != null, 150):
		fail("guest live")
		return
	var ng: Node = game.get("net_game")
	if OS.has_environment("DEFI_TERRAIN_RULES_NET"):
		await verify_terrain_rules_net(false)
		return
	if OS.has_environment("DEFI_CITY_NETWORK"):
		await verify_city_network(false)
		return
	if OS.has_environment("DEFI_BOARD275"):
		await board275(false)
		return
	if OS.has_environment("DEFI_BOARD274"):
		await board274(false)
		return
	if OS.has_environment("DEFI_FEATURE272"):
		await feature272(false)
		return
	if OS.has_environment("DEFI_CATALOG_NET"):
		var seen := {}
		var stock := []
		var ok := await until(func():
			for hull: Node in game.get("vehicles"):
				if is_instance_valid(hull) and hull.get("china_unit_id")!=null:
					seen[int(hull.get("china_unit_id"))]=true
				elif is_instance_valid(hull) and int(hull.get("team"))!=0 and stock.is_empty():
					stock.append(true)
			return seen.size()==9 and not stock.is_empty(),65)
		print("CATALOG CLIENT models=",seen.keys()," stock=",stock.size())
		if ok: FileAccess.open(dir.path_join("catalog-client"),FileAccess.WRITE).store_string("ok")
		get_tree().quit(0 if ok else 1)
		return
	if OS.has_environment("DEFI_PVE270"):
		await pve_client()
		return
	if OS.has_environment("DEFI_NATURAL_START"):
		await until(func(): return float(ng.get("catch_secs")) > 0.0, 35)
		print_starting_seat()
		var control: Node = game.get("command")
		var start := Time.get_ticks_msec()
		await until(func(): return not control.call("my_men").is_empty(), 15)
		print("NATURAL READY elapsed=", Time.get_ticks_msec()-start)
		print_starting_seat()
		var men: Array = control.call("my_men")
		if not men.is_empty():
			var body: Node3D = men[0].get("body")
			if OS.has_environment("DEFI_SEAT_RECOVERY"):
				if not await test_seat_recovery(control):
					fail("missing squad members after a recovery reply")
					return
			var cam: Camera3D = game.call("view_camera")
			var screen := cam.unproject_position(body.global_position + Vector3.UP * 0.9)
			control.call("_box_select",screen - Vector2.ONE * 15, screen + Vector2.ONE * 15,false)
			if not control.get("selected_men").has(men[0]):
				fail("natural seat selection")
				return
			var shroud: Node = game.get("shroud")
			if not is_instance_valid(shroud):
				fail("natural seat missing fog layer")
				return
			var visible := await until(func(): return float(shroud.call("found_at",body.global_position)) > 0.1,12)
			print("NATURAL FOG team=",shroud.get("team")," found=",shroud.call("found_at",body.global_position)," grid=",shroud.get("sight") != null)
			if not visible or shroud.get("team") != control.get("team"):
				fail("owned unit outside friendly sight")
				return
			print("NATURAL BOX selected=",control.get("selected_men").size())
			ng.get("command").call("send_order", control, "_order_men_to", [body.global_position + Vector3(12,0,0), Vector3.ZERO])
		if OS.has_environment("DEFI_REMOTE_REVERSE"):
			var local_hull: Node
			for attempt in 60:
				for hull: Node in control.call("my_vehicles"):
					if hull.get("china_type") == "99ag":
						local_hull = hull
						break
				if local_hull != null:
					break
				await get_tree().create_timer(0.1).timeout
			if local_hull == null or not await press_reverse(control,local_hull):
				fail("remote reverse or independent hull was unavailable")
				return
		await get_tree().create_timer(2.0).timeout
		FileAccess.open(dir.path_join("natural-client"),FileAccess.WRITE).store_string("ready")
		get_tree().quit(0 if not men.is_empty() else 1)
		return
	if health_trial:
		await hp_client(ng)
		return
	var cl: Node = game.get("command")
	var cmd: Node = ng.get("command")
	var local_session: Node = net.get("session")
	var native_handlers: Dictionary = local_session.get("handlers")
	var native_ack: Callable = native_handlers[19]
	native_handlers[19] = func(peer: int, buf: StreamPeerBuffer):
		var offset := buf.get_position()
		buf.get_u8()
		var reply: Variant = buf.get_var(false)
		buf.seek(offset)
		native_ack.call(peer,buf)
		if reply is Array and reply.size() >= 2:
			print("NATIVE_ACK ", JSON.stringify([cl.get("force"), reply[0], reply[1]]))
	if OS.has_environment("DEFI_COOP_BENCH"):
		benchmark_client.call_deferred()
		return
	if not await until(func(): return float(ng.get("catch_secs")) > 0.0 and not cl.call("my_men").is_empty() and not cl.call("my_vehicles").is_empty(), 75):
		fail("state replay did not finish with owned infantry and vehicles")
		return
	var dry_start := int(ng.get("smooth").get("dry_ticks"))
	set_meta("dry_start", dry_start)
	FileAccess.open(dir.path_join("ready-%d" % guest), FileAccess.WRITE).store_string("ready")
	if not await until(func():
		for i in range(1, guests + 1):
			if not FileAccess.file_exists(dir.path_join("ready-%d" % i)):
				return false
		return true, 80):
		fail("client readiness barrier")
		return
	var men: Array = cl.call("my_men")
	var vehicles: Array = cl.call("my_vehicles")
	if OS.has_environment("DEFI_COOP_CHINA_VOICES"):
		var radio: Node = game.get("radio")
		var before := int(cmd.get("orders_sent"))
		cl.get("selected_men").clear()
		cl.get("selected_vehicles").clear()
		cl.get("selected_vehicles").append(vehicles[0])
		cl.call("_say",1)
		var voice: AudioStreamPlayer = radio.get("china_player")
		if not is_instance_valid(voice) or not voice.playing or not str(radio.get("last_slot")).ends_with("/move") or int(cmd.get("orders_sent"))!=before:
			fail("client local vehicle radio")
			return
		print("VOICE CLIENT native move ", radio.get("last_clip"), " extra orders=0")
		cl.get("selected_vehicles").clear()
	var viewport := get_viewport()
	var vp := viewport.get_visible_rect().size
	var pointer := vp * Vector2(0.50, 0.64)
	print("COOP CLIENT ", guest, " team/force=", [game.get("player_team"), game.get("player_force"), cl.get("team"), cl.get("force")],
		" spectating/out=", [cl.get("spectating"), cl.get("out_watching")], " men/squads/vehicles=",
		[men.size(), cl.call("my_squads").size(), vehicles.size()], " snap_seq=", ng.get("_snap_seq_seen"))
	if men.is_empty() or vehicles.is_empty():
		print("COOP CLIENT stalled snapshots=", ng.get("_snap_seq_seen"), " orders_sent=", cmd.get("orders_sent"), " acks=", cmd.get("acks"))
		FileAccess.open(dir.path_join("orders" + str(guest)), FileAccess.WRITE).store_string("[]")
		if OS.has_environment("DEFI_COOP_BASELINE"):
			await until(func(): return FileAccess.file_exists(dir.path_join("finished")), 30)
			get_tree().quit()
			return
		fail("guest has no controlled units")
		return
	var body: Node3D = men[0].get("body")
	var hull: Node3D = vehicles[0]
	var ids := [[ng.call("id_of", body), body.global_position], [ng.call("id_of", hull), hull.global_position]]
	cl.set("stage_pointer", pointer)
	var clicked := InputEventMouseMotion.new()
	clicked.position = pointer
	viewport.push_input(clicked, true)
	await get_tree().process_frame
	var hovered := viewport.gui_get_hovered_control()
	print("COOP BLOCKING_CONTROL ", hovered.get_path() if hovered != null else "none",
		" cursor=", viewport.get_mouse_position(), " ground=", cl.call("_ground_under_mouse"))
	if full_orders and OS.get_environment("DEFI_COOP_VERSION") in ["2.67", "2.68", "2.69", "2.70", "2.71"]:
		var join: RefCounted = lobby.get("_battle").get("_join_state")
		if int(join.get("token")) == 0 or int(join.get("remaining")) != 0:
			fail("join protocol inactive or incomplete")
			return
	var before := int(cmd.get("orders_sent"))
	if full_orders:
		var camera: Camera3D = game.call("view_camera")
		for control: Control in get_tree().root.find_children("*","Control",true,false):
			control.gui_input.connect(func(event: InputEvent):
				if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
					print("INPUT GUI ",control.get_path()))
		var unit_screen := camera.unproject_position(body.global_position + Vector3.UP * 0.9)
		cl.call("_box_select", unit_screen - Vector2.ONE * 12.0, unit_screen + Vector2.ONE * 12.0, false)
		if not cl.get("selected_men").has(men[0]):
			fail("box selection missed the owned soldier")
			return
		print("COOP BOX selected=", cl.get("selected_men").size())
	else:
		cl.get("selected_men").assign([men[0]])
	cl.get("selected_vehicles").assign([])
	if full_orders:
		await get_tree().process_frame
		pointer = await empty_ground(cl, body, vp)
		if not pointer.is_finite():
			fail("could not locate navigable unoccupied ground")
			return
	print("SENT ", JSON.stringify([cl.get("force"),cmd.get("_seq"),shared_ms()]))
	await mouse_order(pointer)
	await get_tree().create_timer(0.40).timeout
	var infantry_click := int(cmd.get("orders_sent")) - before
	if infantry_click == 0:
		var boarding := get_tree().root.find_child("Mod*_reliable_boarding",false,false)
		print("MOVE INPUT TRACE aim=",pointer," popup=",boarding.get("_actions").visible," paused=",get_tree().paused," noinput=",game.get("_noinput")," selected=",cl.get("selected_men").size()," ground=",cl.call("_ground_under_mouse")," stage=",local_session.get("stage"))
	cl.get("selected_men").assign([])
	cl.get("selected_vehicles").assign([hull])
	cl.set("stage_pointer", pointer)
	print("SENT ", JSON.stringify([cl.get("force"),cmd.get("_seq"),shared_ms()]))
	await mouse_order(pointer)
	await get_tree().create_timer(0.40).timeout
	print("COOP INPUT orders_sent=", cmd.get("orders_sent"), " infantry_click=", infantry_click, " acks=", cmd.get("acks"))
	if OS.has_environment("DEFI_COOP_DIRECT"):
		var inward: Vector3 = game.call("inward_of", 0)
		cl.get("selected_men").assign([men[0]])
		cl.get("selected_vehicles").assign([])
		cl.call("_order_men_to", body.global_position + inward * 22.0, Vector3.ZERO)
		cl.get("selected_men").assign([])
		cl.get("selected_vehicles").assign([hull])
		cl.call("_order_vehicles_to", hull.global_position + inward * 25.0, Vector3.ZERO)
	await get_tree().create_timer(1.0).timeout
	print("COOP CLIENT FINAL orders_sent=", cmd.get("orders_sent"), " acks=", cmd.get("acks"))
	FileAccess.open(dir.path_join("orders" + str(guest)), FileAccess.WRITE).store_string(var_to_str(ids))
	if not OS.has_environment("DEFI_COOP_DIRECT") and (infantry_click < 1 or int(cmd.get("orders_sent")) < before + 2):
		fail("battlefield input did not emit both orders")
		return
	if full_orders:
		if not await until(func(): return FileAccess.file_exists(dir.path_join("moves-ok")), 45):
			fail("movement barrier")
			return
		verify_extra.call_deferred()
		return
	await until(func(): return FileAccess.file_exists(dir.path_join("finished")), 20)
	get_tree().quit()

func verify_extra() -> void:
	print("COOP checking follow-up orders ", guest)
	var cl: Node = game.get("command")
	var ng: Node = game.get("net_game")
	var cmd: Node = ng.get("command")
	var men: Array = cl.call("my_men")
	var vehicles: Array = cl.call("my_vehicles")
	if men.is_empty() or vehicles.is_empty():
		fail("missing owned units")
		return
	var brain: Node = men[0]
	var body: Node3D = brain.get("body")
	var truck: int = (load("res://scripts/ui/command.gd") as Script).get_script_constant_map().Tool.TRUCK
	var carrier: Node
	for v in vehicles:
		if is_instance_valid(v.get("bay")) and int(v.get("bay").call("free_seats")) > 0:
			carrier = v
			break
	if carrier == null:
		fail("missing carrier")
		return
	var at := body.global_position + Vector3(9, 0, 11)
	var tile: Vector2i = game.get("trench").call("cell_of", at)
	var checks: Array = [["_order_attack",[at]], ["_build_click",[tile]], ["_load",[carrier]], ["_buy_unit",[truck, false, false]]]
	var snapshots := int(ng.get("snaps_read"))
	var session: Node = net.get("session")
	for entry: Array in checks:
		print("COOP sending ", entry[0])
		cl.get("selected_men").assign([brain] if entry[0] != "_buy_unit" else [])
		cl.get("selected_vehicles").clear()
		var prev := int(cmd.get("acks"))
		print("SENT ", JSON.stringify([cl.get("force"),cmd.get("_seq"),shared_ms()]))
		if not cmd.call("send_order", cl, entry[0], entry[1]):
			fail("client did not send " + str(entry[0]))
			return
		var deadline := Time.get_ticks_msec() + 3000
		while int(cmd.get("acks")) == prev and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		print("COOP ACK progress ", entry[0], " ", prev, " -> ", cmd.get("acks")," bytes=",session.get("_recv").get(19,0)," hold=",session.get("hold_game"))
		if int(cmd.get("acks")) == prev:
			fail("native order acknowledgement missing for " + str(entry[0]))
			return
	if int(ng.get("snaps_read")) <= snapshots:
		fail("snapshots stalled")
		return
	print("DRY ", int(ng.get("smooth").get("dry_ticks")) - int(get_meta("dry_start")))
	FileAccess.open(dir.path_join("actions-%d" % guest), FileAccess.WRITE).store_string("passed")
	await until(func(): return FileAccess.file_exists(dir.path_join("finished")), 45)
	if OS.has_environment("DEFI_CLOCK_ROOM"):
		if not _check_clock() or not _check_clock_exit(): return
		FileAccess.open(dir.path_join("clock-guest-%d" % guest),FileAccess.WRITE).store_string("ok")
	get_tree().quit()

func _check_clock() -> bool:
	var b: Node = lobby.get("_battle")
	if b.get("_clock_script")==null or Engine.physics_ticks_per_second!=20 or Engine.max_physics_steps_per_frame!=1 or not lobby.get("_cadence").button_pressed:
		fail("room clock mismatch");return false
	print("ROOM278 live ",guest," Hz=",Engine.physics_ticks_per_second," max=",Engine.max_physics_steps_per_frame)
	set_meta("expected_clock",b.get("_old_clock"))
	return true

func _check_clock_exit() -> bool:
	var old: Vector4i = get_meta("expected_clock")
	var script: Script = game.get_script()
	var quality: Object = game.get("quality")
	lobby.call("_leave")
	var actual := Vector4i(int(script.get("live_hz_hold")),Engine.physics_ticks_per_second,int(quality.get("physics_hz")),Engine.max_physics_steps_per_frame)
	if actual!=old: fail("room clock restore %s != %s"%[actual,old]);return false
	print("ROOM278 restored ",guest," ",actual)
	return true

func empty_ground(cl: Node, subject: Node3D, viewport_size: Vector2) -> Vector2:
	var boarding := get_tree().root.find_child("Mod*_reliable_boarding",false,false)
	var obstacles := ["_man_under_mouse","_mountable_under_mouse","_vehicle_under_mouse","_casualty_under_mouse","_attack_target_under_mouse","_capture_target","_mortar_under_mouse","_nest_under_mouse","_hatch_under_mouse","_wreck_under_mouse","_hover_garrison_target","_fob_under_mouse","_facility_under_mouse","_post_under_mouse"]
	for row: float in [0.58, 0.46, 0.67, 0.38, 0.74, 0.31, 0.24, 0.53]:
		for col: float in [0.5, 0.42, 0.58, 0.36, 0.64, 0.30, 0.70, 0.24, 0.76]:
			var pointer := viewport_size * Vector2(col, row)
			cl.set("stage_pointer", pointer)
			var motion := InputEventMouseMotion.new()
			motion.position = pointer
			motion.global_position = pointer
			get_viewport().push_input(motion,true)
			await get_tree().process_frame
			var hover := get_viewport().gui_get_hovered_control()
			if hover != null and hover.mouse_filter == Control.MOUSE_FILTER_STOP:
				continue
			var ground: Vector3 = cl.call("_ground_under_mouse")
			if not ground.is_finite() or subject.global_position.distance_to(ground) < 16.0:
				continue
			if obstacles.any(func(method): return cl.call(method) != null):
				continue
			var work: Vector2i = cl.call("_work_under_mouse")
			if work.x > -9000:
				continue
			if boarding.call("_pick_friendly_transport",game,cl,pointer) != null:
				continue
			if (game.get("soldiers") as Array).any(func(s): return is_instance_valid(s) and s.global_position.distance_squared_to(ground) < 100.0):
				continue
			var free: Vector3 = game.call("_free_spot", ground)
			if free.is_finite() and free.distance_to(ground) <= 4.0:
				return pointer
	return Vector2.INF

func mouse_order(pointer: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = pointer
		e.global_position = pointer
		e.button_mask = MOUSE_BUTTON_MASK_RIGHT if pressed else 0
		e.button_index = MOUSE_BUTTON_RIGHT
		e.pressed = pressed
		get_viewport().push_input(e, true)
		await get_tree().process_frame

func quantile(values: Array[float], fraction: float) -> float:
	values.sort()
	return values[clampi(ceili(values.size() * fraction) - 1, 0, values.size() - 1)] if not values.is_empty() else 0.0

func shared_ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)

func prepare_client_units() -> void:
	var classes := load("res://scripts/units/soldier_class.gd") as Script
	var vehicles := load("res://scripts/vehicles/vehicle.gd") as Script
	var rifle: int = classes.get_script_constant_map().Kind.RIFLEMAN
	var carrier: int = vehicles.get_script_constant_map().Kind.BMP
	var home: Vector3 = game.call("_home", 0)
	var forward: Vector3 = game.call("inward_of", 0)
	var side := Vector3(-forward.z, 0.0, forward.x)
	for seat in range(1, guests + 1):
		var at := home + forward * 44.0 + side * float(14 * seat - 30)
		var squad: Node = game.call("_spawn_squad", 0, game.get("squads").size(), at, [rifle, rifle])
		squad.set("force", seat)
		squad.set("player", true)
		for member in squad.get("members"):
			member.get("body").set("force", seat)
		if full_orders:
			var hull: Node3D = game.call("spawn_rts_vehicle", 0, at + side * 5.0, carrier)
			if is_instance_valid(hull):
				hull.set("force", seat)

func prepare_heavy_field() -> void:
	seed(212064)
	var classes := load("res://scripts/units/soldier_class.gd") as Script
	var kits: Dictionary = classes.get_script_constant_map().Kind
	var vehicle := load("res://scripts/vehicles/vehicle.gd") as Script
	var kinds: Dictionary = vehicle.get_script_constant_map().Kind
	var roster := [kits.RIFLEMAN, kits.RIFLEMAN, kits.RIFLEMAN, kits.RIFLEMAN,
		kits.LMG, kits.ROCKET, kits.MEDIC, kits.ENGINEER]
	for team in 2:
		var side := -1.0 if team == 0 else 1.0
		for i in 10:
			var at := Vector3(-190.0 + 42.0 * i, 0.0, side * (63.0 + 12.0 * (i % 3)))
			game.call("_spawn_squad", team, game.get("squads").size(), at, roster)
		for i in 20:
			var at := Vector3(-193.0 + 20.0 * i, 0.0, side * (102.0 + 13.0 * (i % 4)))
			var hull: Node
			if i in [6, 15]:
				hull = game.call("spawn_helicopter", team, at, Vector3.FORWARD if team == 1 else Vector3.BACK, kinds.HIND)
			else:
				var kind: int = kinds.ARTILLERY if i in [2, 5, 9, 13, 17] else (kinds.TANK if i % 2 == 0 else kinds.BMP)
				hull = game.call("spawn_rts_vehicle", team, at, kind)
				if is_instance_valid(hull) and kind == kinds.ARTILLERY and hull.get("launcher") != null:
					artillery.append(hull)
	print("COOP HEAVY starting units ", game.get("soldiers").size(), " men, ", game.get("vehicles").size(), " vehicles")

func heavy_salvo(cycle: int) -> void:
	for hull: Node3D in artillery:
		if is_instance_valid(hull) and not hull.get("dead"):
			var launcher: Node = hull.get("launcher")
			var at := hull.global_position
			at.x += float((cycle * 17) % 45) - 22.0
			at.y = 0
			at.z = -at.z * 0.7
			if not launcher.call("busy"):
				launcher.call("fire_mission", at, 28.0, 3, false)

func benchmark_host(ng: Node, session: Node) -> void:
	var live: int = net.get_script_constant_map().Stage.LIVE
	if not await until(func():
		var clients: Dictionary = session.get("clients")
		return clients.size() == guests and clients.values().all(func(client):
			return client.stage == live and not client.has("catchup_t")), 90):
		fail("benchmark peers not ready")
		return
	if heavy and not await until(func():
		for seat in range(1, guests + 1):
			if not FileAccess.file_exists(dir.path_join("heavy-seen-%d" % seat)):
				return false
		return true, 75):
		fail("heavy field not visible to all guests")
		return
	var recorder := load("res://scripts/core/replay_rec.gd") as Script
	var replay_on := recorder != null and bool(recorder.get("on"))
	print("COOP HOST replay_on=", replay_on, " entry stats=", session.call("take_stats"))
	var peer := session.get("_peer") as ENetMultiplayerPeer
	var connection: ENetConnection = peer.host
	var version := OS.get_environment("DEFI_COOP_VERSION")
	var start := shared_ms() + 6500
	var clock_file := FileAccess.open(dir.path_join("bench-clock"), FileAccess.WRITE)
	clock_file.store_string(str(start))
	clock_file.close()
	print("COOP BENCH host scheduling ", version, " at ", start)
	if heavy:
		game.set("_prof_on", true)
		heavy_salvo(0)
	await until(func(): return shared_ms() >= start)
	var measures: Array = []
	for workload: String in ["movement", "cosmetic_burst"]:
		var start_t := Time.get_ticks_usec()
		var stop_t := start_t + int(SAMPLE_SECONDS * 1000000.0)
		var before_seq := int(ng.get("_seq"))
		var command: Node = ng.get("command")
		var before_orders := int(command.get("orders_run"))
		var before_refused := int(command.get("orders_refused"))
		var initial_men := int(game.get("soldiers").size())
		var initial_vehicles := int(game.get("vehicles").size())
		connection.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
		connection.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)
		session.call("take_stats")
		var process_ms: Array[float] = []
		var frame_ms: Array[float] = []
		var physics_ms: Array[float] = []
		var scopes := {}
		packed_parts.clear()
		var last := start_t
		var bursts := 0
		var next_salvo := start_t + 2000000
		var shots := int(ng.get("sent_shots"))
		var blasts := int(ng.get("sent_blasts"))
		var point: Vector3 = game.call("_home", 0)
		while Time.get_ticks_usec() < stop_t:
			var now := Time.get_ticks_usec()
			var target_bursts := mini(int(SAMPLE_SECONDS * SOUND_BURSTS), 1 + int(float(now - start_t) * SOUND_BURSTS / 1000000.0))
			if heavy and now >= next_salvo:
				heavy_salvo(bursts)
				next_salvo += 4000000
			if workload == "cosmetic_burst" and target_bursts > bursts:
				for i in SOUNDS_PER_BURST:
					var offset := Vector3(float(i * 23 % 131) - 65.0, 0.0, float(i * 59 % 109) - 54.0)
					ng.call("_rec", [8, 0, point + offset, 0, -10.0])
				bursts += 1
			await get_tree().process_frame
			now = Time.get_ticks_usec()
			frame_ms.append(float(now - last) / 1000.0)
			last = now
			process_ms.append(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
			physics_ms.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
			if heavy:
				var window: Dictionary = game.get("_win_scopes")
				var keys: Array = window.keys()
				for key: String in keys:
					if not scopes.has(key):
						scopes[key] = [] as Array[float]
				for key: String in scopes:
					scopes[key].append(float(window.get(key, 0)) / 1000.0)
		var secs := float(Time.get_ticks_usec() - start_t) / 1000000.0
		var sent := connection.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
		var received := connection.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)
		var network: Dictionary = session.call("take_stats")
		var by_kind: Dictionary = network.out
		var stats := {"version": version, "phase": workload, "seconds": secs, "sent_kib_s": float(sent) / secs / 1024.0,
			"received_kib_s": float(received) / secs / 1024.0, "snap_hz": (int(ng.get("_seq")) - before_seq) / secs,
			"orders_run": int(command.get("orders_run")) - before_orders, "orders_refused": int(command.get("orders_refused")) - before_refused,
			"men": [initial_men, game.get("soldiers").size()], "vehicles": [initial_vehicles, game.get("vehicles").size()],
			"fps": frame_ms.size() / secs, "frame_p95_ms": quantile(frame_ms, 0.95),
			"process_median_ms": quantile(process_ms, 0.5), "process_p95_ms": quantile(process_ms, 0.95),
			"physics_p95_ms": quantile(physics_ms, 0.95), "scope_p95_ms": {},
			"shots": int(ng.get("sent_shots")) - shots, "blasts": int(ng.get("sent_blasts")) - blasts,
			"sound_events": bursts * SOUNDS_PER_BURST, "payload_kib_s": by_kind.duplicate(), "parts": {}}
		for key in scopes:
			stats.scope_p95_ms[key] = quantile(scopes[key], 0.95)
		for key in stats.payload_kib_s:
			stats.payload_kib_s[key] *= float(network.secs) / secs / 1024.0
		stats.payload_kib_s["snap"] = float(stats.payload_kib_s.get("snap", 0.0)) * guests
		if OS.has_environment("DEFI_COOP_NET_CANDIDATE") and not replay_on:
			stats.payload_kib_s["events"] = float(stats.payload_kib_s.get("events", 0.0)) * guests
		for key: String in packed_parts:
			var part: Dictionary = packed_parts[key]
			stats.parts[key] = [quantile(part.times, 0.95), float(part.bytes) / secs / 1024.0]
		print("COOP BENCH ", JSON.stringify(stats))
		measures.append(stats)
	FileAccess.open(dir.path_join("bench-host.json"), FileAccess.WRITE).store_string(JSON.stringify(measures, "  "))
	await until(func():
		for i in range(1, guests + 1):
			if not FileAccess.file_exists(dir.path_join("bench-client-%d.json" % i)):
				return false
		return true, 15)
	FileAccess.open(dir.path_join("finished"), FileAccess.WRITE).store_string("bench")
	await get_tree().create_timer(0.8).timeout
	get_tree().quit()

func measure_part(buffer: StreamPeerBuffer, part: RefCounted) -> int:
	var part_name: String = part.get_script().resource_path.get_file().get_basename()
	if not packed_parts.has(part_name):
		packed_parts[part_name] = {"times": [] as Array[float], "bytes": 0}
	var measurements: Dictionary = packed_parts[part_name]
	var position := buffer.get_position()
	var began := Time.get_ticks_usec()
	var count: int = part.call("host_pack", buffer)
	measurements.times.append(float(Time.get_ticks_usec() - began) / 1000.0)
	measurements.bytes += buffer.get_position() - position
	return count

func benchmark_client() -> void:
	var cl: Node = game.get("command")
	if heavy:
		if not await until(func():
			return game.get("soldiers").size() >= 180 and game.get("vehicles").size() >= 60 and not cl.call("my_men").is_empty(), 85):
			fail("benchmark seat did not receive heavy field and own infantry")
			return
		print("COOP BENCH client heavy field ", guest, " units=", [game.get("soldiers").size(), game.get("vehicles").size()])
		FileAccess.open(dir.path_join("heavy-seen-%d" % guest), FileAccess.WRITE).store_string("ready")
	print("COOP BENCH waiting for clock ", guest)
	if not await until(func(): return FileAccess.file_exists(dir.path_join("bench-clock")), 95):
		fail("benchmark clock")
		return
	var start := int(FileAccess.get_file_as_string(dir.path_join("bench-clock")))
	var cmd: Node = game.get("net_game").get("command")
	if not await until(func(): return not cl.call("my_men").is_empty(), 14):
		fail("benchmark seat had no own infantry after reinforcement")
		return
	var brain: Node = cl.call("my_men")[0]
	var body: Node3D = brain.get("body")
	var origin := body.global_position
	var inward: Vector3 = game.call("inward_of", 0)
	var rows: Array = []
	var smooth: RefCounted = game.get("net_game").get("smooth")
	var before_smoothing: Array = []
	cl.get("selected_men").assign([brain])
	cl.get("selected_vehicles").assign([])
	for i in 24:
		var send_at := start + 340 + (guest - 1) * 135 + i * 980
		await until(func(): return shared_ms() >= send_at)
		if i == 0:
			before_smoothing = [smooth.get("jumps"), smooth.get("dry_ticks"), game.get("net_game").get("_snap_seq_seen")]
		var before := int(cmd.get("acks"))
		var sent_at := Time.get_ticks_usec()
		var target := origin + inward * (16.0 if i % 2 == 0 else 25.0)
		if cmd.call("send_order", cl, "_order_men_to", [target, Vector3.ZERO]):
			while int(cmd.get("acks")) == before and Time.get_ticks_usec() - sent_at < 700000:
				await get_tree().process_frame
			var ack := int(cmd.get("acks")) > before
			rows.append([0 if i < 12 else 1, float(Time.get_ticks_usec() - sent_at) / 1000.0 if ack else -1.0])
	FileAccess.open(dir.path_join("bench-client-%d.json" % guest), FileAccess.WRITE).store_string(JSON.stringify(rows))
	print("COOP SMOOTH ", JSON.stringify({"jumps": int(smooth.get("jumps")) - int(before_smoothing[0]),
		"dry_ticks": int(smooth.get("dry_ticks")) - int(before_smoothing[1]), "delay_us": smooth.get("delay_us"),
		"snap_seq": int(game.get("net_game").get("_snap_seq_seen")) - int(before_smoothing[2])}))
	await until(func(): return FileAccess.file_exists(dir.path_join("finished")), 25)
	get_tree().quit()

func ai_trial() -> void:
	seed(267)
	lobby.get("_port").value = port
	lobby.get("_grace").value = 0
	lobby.get("_supply").value = 1800
	lobby.call("_host")
	var state: RefCounted = lobby.get("_lobby")
	state.call("set_slot", 1, 1)
	lobby.call("_choose_faction", 2, 0)
	lobby.call("_toggle_ready")
	await lobby.call("_start")
	var supply := game.get("supply") as Node
	var battle := lobby.get("_battle") as Node
	var trainer := get_tree().root.find_child("Mod*_ai_grace", false, false)
	if not is_instance_valid(supply) or trainer == null:
		fail("AI match")
		return
	get_tree().paused = false
	var base: Node3D
	for b: Node3D in supply.get("fobs"):
		if int(b.get("team")) == 0 and int(b.get("force")) == 1:
			base = b
			break
	if base == null:
		fail("no AI home")
		return
	var rein: RefCounted = trainer.get("_reinforcements")
	var home := base.global_position
	var forward: Vector3 = game.call("inward_of", 0)
	var side := Vector3(-forward.z, 0, forward.x)
	var hull := rein.call("_spawn_vehicle", game, 0, int(battle.get("_kinds").T90), home + side * 24.0) as Node3D
	var gun := rein.call("_spawn_vehicle", game, 0, int(battle.get("_kinds").ARTILLERY), home - side * 30.0) as Node3D
	hull.set("force",1)
	gun.set("force",1)
	hull.set("hp", float(hull.call("max_hp")) * 0.3)
	var eng := rein.call("_spawn_infantry_squad", game, 0, 4, home + side * 43.0) as Node
	for b: Node in eng.call("alive"):
		b.get("body").set("force",1)
	supply.call("credit",0,2200.0,1)
	if OS.get_environment("DEFI_COOP_VERSION") in ["2.67", "2.68", "2.69", "2.70", "2.71"]:
		await audit_vehicle_cards()
	var hp0 := float(hull.get("hp"))
	var target := home + forward * 185.0
	var foe := rein.call("_spawn_vehicle", game, 1, int(battle.get("_kinds").BMP), target) as Node3D
	foe.set("player",false)
	var start: Dictionary = {}
	for sq: Node in battle.call("_seat_squads",game,0,1):
		start[sq.get_instance_id()] = sq.call("centre")
	var max_advance := 0.0
	var best_hp := hp0
	var queued := 0
	var peak_owned_flags := 0
	var launcher: Node = gun.get("launcher")
	var ticks := 0
	var end := Time.get_ticks_msec() + 130000
	while Time.get_ticks_msec() < end and is_instance_valid(hull) and is_instance_valid(gun):
		await get_tree().create_timer(1.0).timeout
		ticks += 1
		launcher = gun.get("launcher")
		best_hp = maxf(best_hp,float(hull.get("hp")))
		for sq: Node in battle.call("_seat_squads",game,0,1):
			var id := sq.get_instance_id()
			if start.has(id):
				var displacement: Vector3 = (sq.call("centre") as Vector3) - (start[id] as Vector3)
				max_advance = maxf(max_advance, displacement.dot(forward))
		var q := 0
		for f: Node in supply.get("facilities"):
			if f.get("team")==0 and f.get("force")==1:
				q += int(f.call("queued"))
		queued = maxi(q,queued)
		var flags := 0
		for point in supply.get("points").get("points"):
			flags += int(int(point.get("holder"))==0)
		peak_owned_flags = maxi(peak_owned_flags,flags)
		if ticks % 10 == 0:
			print("AI SAMPLE ", [ticks, best_hp, queued, int(launcher.get("fired")), max_advance])
	print("AI RESULT ", JSON.stringify({"hp_start":hp0,"hp_peak":best_hp,"peak_queue":queued,"missions":launcher.get("missions"),"shells_fired":launcher.get("fired"),"forward_m":max_advance,"peak_team_flags":peak_owned_flags,"squads_start":start.size(),"squads_end":(battle.call("_seat_squads",game,0,1) as Array).size(),"samples":ticks}))
	get_tree().quit()

var gun_targets: Array[Node3D] = []
var gun_hits: Array[float] = []
var gun_times: Array[float] = []

func target_health() -> float:
	var hp := 0.0
	for unit: Node3D in gun_targets:
		if is_instance_valid(unit) and not bool(unit.get("dead")):
			hp += maxf(0, float(unit.get("hp")))
	return hp

func blast_sample(_pos: Vector3, _normal: Vector3) -> void:
	var before := target_health()
	gun_times.append(float(game.get("sim_time")))
	await get_tree().physics_frame
	gun_hits.append(maxf(0.0, before - target_health()))

func gun_trial() -> void:
	seed(267)
	lobby.get("_port").value = port
	lobby.call("_host")
	lobby.get("_lobby").call("set_slot", 1, 1)
	lobby.call("_choose_faction", 2, 0)
	lobby.call("_toggle_ready")
	await lobby.call("_start")
	get_tree().paused = false
	var trainer := get_tree().root.find_child("Mod*_ai_grace", false, false)
	var rein: RefCounted = trainer.get("_reinforcements")
	var battle: Node = lobby.get("_battle")
	var home: Vector3 = game.call("_home",0)
	var forward: Vector3 = game.call("inward_of",0)
	var side := Vector3(-forward.z,0,forward.x)
	var gun := rein.call("_spawn_vehicle", game, 0, int(battle.get("_kinds").ARTILLERY), home + side * 34.0) as Node3D
	var aim := gun.global_position + forward * 170.0
	var tracked := load("res://scripts/weapons/heavy_artillery_shell.gd") as Script
	for x in range(-2,3):
		for y in range(-2,3):
			var v := rein.call("_spawn_vehicle", game, 1, int(battle.get("_kinds").TRUCK), aim + side*x*12.0 + forward*y*12.0) as Node3D
			v.set_physics_process(false)
			gun_targets.append(v)
	await get_tree().create_timer(0.8).timeout
	var launcher: Node = gun.get("launcher")
	price_check()
	game.child_entered_tree.connect(func(n: Node):
		if n.get_script()==tracked:
			n.connect("detonated", func(at: Vector3,normal: Vector3):
				if n.get("shooter")==gun:
					blast_sample(at,normal)))
	seed(267)
	var start_hp := target_health()
	var accepted := bool(launcher.call("fire_mission",aim,float(launcher.call("min_sheaf")),3,false))
	var start := float(game.get("sim_time"))
	Engine.time_scale = 2
	get_tree().paused = false
	var deadline := Time.get_ticks_msec()+92000
	while gun_hits.size()<3 and Time.get_ticks_msec()<deadline:
		await get_tree().create_timer(0.2).timeout
	print("GUN RESULT ",JSON.stringify({"accepted":accepted,"initial_hp":start_hp,"hits":gun_hits,"time":gun_times,"start":start,"shots":launcher.get("fired"),"range":launcher.call("reach_max"),"gap":launcher.call("round_gap"),"capacity":launcher.call("full_rounds"),"sheaf":launcher.call("min_sheaf")}))
	if launcher.has_method("mission_rounds"):
		var cmd: Node = game.get("command")
		var was: int = launcher.get("fired")
		await until(func():return launcher.call("ready"),25)
		var marked := []
		var before_hp := target_health()
		game.child_entered_tree.connect(func(n: Node):
			if n.get_script() == tracked:
				check_smoke270.call_deferred(n,gun,marked))
		var ok := bool(battle.call("_order_smoke",gun,aim))
		await until(func():return marked.size()>=3,45)
		await get_tree().create_timer(12).timeout
		var spent := int(launcher.get("fired"))-was
		print("GUN270 smoke accepted=",ok," fired=",spent," stamps=",marked," targets=",before_hp,"/",target_health())
		gun.set("force",game.get("player_force"))
		var helpers: Script = load(OS.get_executable_path().get_base_dir().path_join("mods/ai_grace/skirmish_tools.gd"))
		helpers.call("keep_infinite_ammo",game)
		print("GUN270 F8 rounds=",launcher.get("rounds"))
		if not ok or spent!=3 or marked!=[true,true,true] or launcher.get("rounds")!=24:
			fail("smoke or infinite ammo")
			return
	get_tree().quit()

func check_smoke270(shell: Node,gun: Node,marked: Array) -> void:
	await get_tree().process_frame
	if is_instance_valid(shell) and shell.get("shooter")==gun:
		marked.append(shell.has_meta("defilade_smoke_impact") and not shell.get("air"))

func audit_vehicle_cards() -> void:
	var panel: Node
	for node: Node in game.find_children("*","",true,false):
		if node.has_method("_refresh_cards") and node.has_method("show_category"):
			panel = node
			break
	if panel == null:
		print("CARD AUDIT sidebar unavailable")
		return
	var script := panel.get_script() as Script
	var category: int = script.get_script_constant_map().CAT_VEHICLES
	panel.call("show_category",category)
	await get_tree().process_frame
	panel.call("_refresh",true)
	panel.call("_refresh_cards")
	var cache: Dictionary = Engine.get_meta("community_card_textures",{}).get(0,{})
	var found: Array = []
	for tool: int in panel.get("_cards"):
		if cache.has(tool):
			var card: Node = panel.get("_cards")[tool]
			var image := card.get("_image") as TextureRect
			if image.texture == cache[tool]:
				found.append([tool,image.texture.get_size().x,image.texture.get_size().y,game.get("supply").call("unit_price",0,tool)])
	print("CARD AUDIT ", JSON.stringify(found), " bound tools ",cache.size())

func capture_trial() -> void:
	seed(267)
	lobby.get("_port").value = port
	lobby.get("_grace").value = 0
	lobby.call("_host")
	lobby.get("_lobby").call("set_slot",1,1)
	lobby.call("_toggle_ready")
	await lobby.call("_start")
	get_tree().paused = false
	var home: Vector3 = game.call("_home",0)
	var closest := INF
	var flag: Object
	for p: Object in game.get("supply").get("points").get("points"):
		var d := home.distance_to(p.get("at"))
		if int(p.get("holder")) < 0 and d < closest:
			flag = p
			closest = d
	if flag == null:
		fail("capture fixture found no neutral flag")
		return
	var goal: Vector3 = flag.get("at")
	var rear := goal.direction_to(home)
	var side := Vector3(-rear.z,0,rear.x)
	var trainer := get_tree().root.find_child("Mod*_ai_grace",false,false)
	var rein: RefCounted = trainer.get("_reinforcements")
	var groups: Array[Node] = []
	for i in range(2):
		var at: Vector3 = game.call("_free_spot",goal + rear * 41.0 + side*(i*16.0-8.0))
		var squad := rein.call("_spawn_infantry_squad",game,0,0,at) as Node
		for brain: Node in squad.call("alive"):
			brain.get("body").set("force",1)
		groups.append(squad)
	var begin := float(game.get("sim_time"))
	var near := INF
	var capture_at := -1.0
	while float(game.get("sim_time"))-begin < 88.0:
		await get_tree().create_timer(0.5).timeout
		for sq: Node in groups:
			if is_instance_valid(sq) and not (sq.call("alive") as Array).is_empty():
				near = minf(near,goal.distance_to(sq.call("centre")))
		if int(flag.get("holder"))==0 and near <= float(flag.get("reach"))+5.0:
			capture_at = float(game.get("sim_time"))-begin
			break
	print("CAPTURE RESULT ",JSON.stringify({"flag":flag.get("letter"),"holder":flag.get("holder"),"closest_m":near,"seconds":capture_at}))
	get_tree().quit()

func audit_radar_scout() -> void:
	var colour := load("res://scripts/core/player_colour.gd") as Script
	for radar: Node in game.find_children("*","",true,false):
		if not radar.has_method("_build_network_cache") or radar.get("game") != game:
			continue
		radar.call("_build_network_cache")
		var rows: Array = []
		for row: Dictionary in radar.get("_own_fobs"):
			if not row.has("force") or not is_instance_id_valid(row.id):
				fail("missing radar owner")
				return
			var fob: Node = instance_from_id(row.id)
			if int(fob.get("force")) != int(row.force):
				fail("wrong radar owner")
				return
			rows.append([row.force,colour.call("of",row.team,row.force).to_html()])
		print("RADAR CACHE ",JSON.stringify(rows))
		if rows.size()>0:
			break
	for hull: Node3D in game.get("vehicles"):
		if int(hull.get("variant"))!=9973:
			continue
		var start := hull.global_position
		var fwd: Vector3 = game.call("inward_of",0)
		var home_distance := INF
		for base: Node3D in game.get("supply").get("fobs"):
			home_distance = minf(home_distance,start.distance_to(base.global_position))
		hull.call("order_to",start+fwd*22.0)
		var moved := await until(func(): return hull.global_position.distance_to(start)>5.0,15)
		print("SCOUT EXIT ",JSON.stringify([home_distance,hull.global_position.distance_to(start),moved]))
		return

class TestTrench extends RefCounted:
	func ridge_point(p: Vector2, _radius: float) -> Vector2: return p
	func sdf(_x: float, _z: float) -> float: return -0.8

func action_trial() -> void:
	var arena := Node3D.new()
	var vp := SubViewport.new()
	vp.own_world_3d = true
	add_child(vp)
	vp.add_child(arena)
	var floor_body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(8,0.2,8)
	collision.shape = shape
	floor_body.add_child(collision)
	arena.add_child(floor_body)
	var site := load("res://scripts/units/atgm_site.gd") as Script
	for depth: float in [1.45,2.5]:
		floor_body.position.y = -depth - 0.1
		await get_tree().physics_frame
		await get_tree().physics_frame
		var result: Dictionary = site.call("_in_trench",arena,arena.get_world_3d().direct_space_state,TestTrench.new(),{"ok":false},Vector3.ZERO,Basis.IDENTITY)
		print("TRENCH SITE ", depth, " ", result)
		if bool(result.ok) != (depth == 1.45) or (result.ok and absf(result.rise-0.842)>0.01):
			fail("trench site")
			return
	var command: Node = game.get("command")
	var kinds: Dictionary = load("res://scripts/vehicles/vehicle.gd").get_script_constant_map().Kind
	var rifle: int = load("res://scripts/units/soldier_class.gd").get_script_constant_map().Kind.RIFLEMAN
	var pos: Vector3 = game.call("_home",0) + game.call("inward_of",0)*45
	var hull: Node3D = game.call("spawn_rts_vehicle",0,pos,kinds.BMP)
	var squad: Node = game.call("_spawn_squad",0,game.get("squads").size(),pos+Vector3(5,0,5),[rifle,rifle])
	var brain: Node = squad.get("members")[0]
	command.get("selected_men").assign([brain])
	var mod := get_tree().root.find_child("Mod*_reliable_boarding",false,false)
	var popup: PopupMenu = mod.get("_actions")
	var camera: Camera3D = game.call("view_camera")
	var pointer := camera.unproject_position(hull.global_position + Vector3.UP * 1.2)
	command.set("stage_pointer",pointer)
	await mouse_order(pointer)
	if not popup.visible or mod.get("_action_hull") != hull:
		fail("right-click did not open the vehicle action menu")
		return
	print("VEHICLE MENU ",popup.item_count," ",popup.get_item_text(0)," / ",popup.get_item_text(1)," / ",popup.get_item_text(2)," / ",popup.get_item_text(3))
	if popup.item_count < 4 or popup.is_item_disabled(3) or popup.is_item_disabled(2) or brain.get("hull_walk") != null or command.get("selected_men").is_empty():
		fail("menu eligibility")
		return
	popup.hide()
	popup.id_pressed.emit(3)
	if brain.get("hull_walk") == null:
		fail("vehicle cover attachment")
		return
	mod.call("_offer_actions",command,hull)
	popup.hide()
	popup.id_pressed.emit(2)
	if not command.get("selected_men").is_empty():
		fail("explicit boarding")
		return
	var tools: Dictionary = command.get_script().get_script_constant_map().Tool
	var transport: Node = game.call("spawn_helicopter",0,pos+Vector3(50,0,0),Vector3.INF,kinds.BLACKHAWK)
	var gunship: Node = game.call("spawn_helicopter",0,pos+Vector3(90,0,0))
	print("AIRCRAFT STATS ",gunship.get("kind")," / ",transport.get("kind")," HP ",gunship.call("max_hp"),"/",transport.call("max_hp"), " seats ",transport.get("bay").call("inside_capacity")," prices ",game.get("supply").call("unit_price",0,tools.HIND),"/",game.get("supply").call("unit_price",0,tools.BLACKHAWK))
	print("ACTION PASS")
	get_tree().quit()

func trench_field_trial() -> void:
	var trainer: Node = get_tree().root.find_child("Mod*_ai_grace",false,false)
	var battle: Node = game.get("command")
	var session: Node = load("res://scripts/core/net.gd").get("session")
	var ops: Node = session.get_meta("community_training_room")
	var stock: Node = game.get("supply")
	var cash: float = stock.call("balance",0,0)
	ops.call("training_action",0)
	if trainer.call("_training_room") != null or not is_equal_approx(cash,stock.call("balance",0,0)):
		fail("disabled trainer")
		return
	print("DEFAULT TRAINER CLOSED")
	var trench: Node = game.get("trench")
	var runs: Object = trench.get("runs")
	var site := load("res://scripts/units/atgm_site.gd") as Script
	var spot: Vector3 = Vector3.INF
	var target_pos: Vector3
	var face := Vector3.FORWARD
	var chosen: Dictionary
	var space: PhysicsDirectSpaceState3D = game.get_viewport().find_world_3d().direct_space_state
	for x in range(-220,220,8):
		if spot.is_finite(): break
		for z in range(-220,220,8):
			var near: Vector2 = runs.call("ridge_point",Vector2(x,z),6)
			if not near.is_finite(): continue
			for i in 8:
				face = Vector3.FORWARD.rotated(Vector3.UP, TAU*i/8.0)
				var at := Vector3(near.x,0,near.y)
				var s: Dictionary = site.call("find",game,0,at,face)
				if not s.ok or s.kind != 1: continue
				var aim := at+face*75.0
				var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*0.18,aim+Vector3.UP*1.3,1)
				if space.intersect_ray(ray).is_empty():
					spot=at
					target_pos=aim
					chosen=s
					break
			if spot.is_finite(): break
	if not spot.is_finite():
		fail("no usable trench in map")
		return
	var roster: Dictionary = load("res://scripts/units/soldier_class.gd").get_script_constant_map().Kind
	var vehicle: Dictionary = load("res://scripts/vehicles/vehicle.gd").get_script_constant_map().Kind
	var target: Node3D = game.call("spawn_rts_vehicle",1,target_pos,vehicle.TRUCK)
	target.set_physics_process(false)
	var squad: Node = game.call("_spawn_squad",0,game.get("squads").size(),spot,[roster.ATGM,roster.ATGM_AMMO])
	var first: Node = squad.get("members")[0].body
	var second: Node = squad.get("members")[1].body
	first.global_position=chosen.seat
	second.global_position=chosen.no2
	load("res://scripts/units/atgm_team.gd").call("pair",game,0)
	var team: Node = first.get("atgm_team")
	if team == null:
		fail("ATGM crew pairing")
		return
	print("FIELD SITE ",chosen.base.origin," target ",target.global_position," roster ",roster.keys())
	var began: bool = team.call("place",spot,face)
	var deployed: bool = await until(func():return bool(team.get("deployed")),24)
	var stock_ammo: int = team.get("missiles")
	var ordered: bool = team.call("fire_on",target)
	var fired: bool = await until(func():return int(team.get("missiles"))<stock_ammo,36)
	print("FIELD ATGM placed=",began," deployed=",deployed," order=",ordered," fired=",fired," missiles ",stock_ammo," -> ",team.get("missiles")," refusal=",team.call("refusal_on",target)," state=",team.get("state"))
	var rocket_squad: Node = game.call("_spawn_squad",0,game.get("squads").size(),spot,[roster.ROCKET])
	var rocket_brain: Node = rocket_squad.get("members")[0]
	var trooper: Node3D = rocket_brain.get("body")
	trooper.global_position = chosen.seat
	var next_target: Node3D = game.call("spawn_rts_vehicle",1,spot+face*44,vehicle.BMP)
	next_target.set_physics_process(false)
	battle.get("selected_men").assign([rocket_brain])
	var rocket_count := int(trooper.get("rockets"))
	var issued: bool = battle.call("_attack_click",next_target)
	var used: bool = await until(func():return int(trooper.get("rockets"))<rocket_count,32)
	print("FIELD RPG order=",issued," rounds ",rocket_count," -> ",trooper.get("rockets")," initial trench=",spot," fired at ",trooper.global_position)
	get_tree().quit(0 if fired and deployed and used else 1)

func hp_host(ng: Node) -> void:
	var session: Node = net.get("session")
	var handlers: Dictionary = session.get("handlers")
	var handle_trainer: Callable = handlers[114]
	handlers[114] = func(peer: int, buf: StreamPeerBuffer):
		var row: Dictionary = session.get("clients")[peer]
		var supply: Node = game.get("supply")
		var old: float = supply.call("balance",row.team,row.force)
		handle_trainer.call(peer,buf)
		var current: float = supply.call("balance",row.team,row.force)
		print("TRAINER HOST CREDIT ",row.team,"/",row.force," ",old," -> ",current)
		FileAccess.open(dir.path_join("credit-%d-%d" % [row.team,row.force]),FileAccess.WRITE).store_string(var_to_str([old,current]))
	if not await until(func():
		for i in range(1,guests+1):
			if not FileAccess.file_exists(dir.path_join("hp-ready"+str(i))): return false
		return true,120):
		fail("guest HP readiness")
		return
	if not await until(func():
		for peer: Dictionary in net.get("session").get("clients").values():
			if peer.has("catchup_t"): return false
		return true,20):
		fail("host did not receive native caught-up acknowledgements")
		return
	var kinds: Dictionary = load("res://scripts/vehicles/vehicle.gd").get_script_constant_map().Kind
	var home: Vector3 = game.call("_home",1)
	var cl: Node = game.get("command")
	var tools: Dictionary = cl.get_script().get_script_constant_map().Tool
	var aircraft: Node = game.call("spawn_helicopter", 0, game.call("_home",0) + Vector3(65,0,60))
	var transport: Node = game.call("spawn_helicopter", 0, game.call("_home",0) + Vector3(40,0,60), Vector3.INF, kinds.BLACKHAWK)
	var named := await until(func():return transport.has_node("CommunityZ20"), 6)
	var china := get_tree().root.find_child("Mod*_china_armor_preview",false,false)
	var rigs: Dictionary = china.get("_restored")
	if not await until(func():return rigs.has(aircraft.get_instance_id()), 8):
		fail("existing Chinese gunship model did not attach")
		return
	var rig: RefCounted = rigs[aircraft.get_instance_id()]
	var flight: Node = aircraft.get("heli")
	print("Z10 MODEL ",rig.get("key")," visible ",rig.get("visual").is_visible_in_tree()," rotors ",is_instance_valid(rig.get("main_rotor")),"/",is_instance_valid(rig.get("tail_rotor"))," speed ",flight.get("top_speed")," rockets ",flight.get("rockets_max")," guided ",flight.get("hellfires_max"))
	if rig.get("key") != "z10ag" or not rig.get("visual").visible or not is_instance_valid(rig.get("main_rotor")) or not is_instance_valid(rig.get("tail_rotor")) or flight.get("top_speed") != 23.0 or flight.get("rockets_max") != 38 or flight.get("hellfires_max") != 8:
		fail("Chinese model or Apache flight and weapons")
		return
	print("AIRCRAFT ", aircraft.get("kind"), "/", kinds.APACHE, " ", transport.get("kind"), "/", kinds.BLACKHAWK, " hp ", aircraft.call("max_hp"), "/", transport.call("max_hp"), " seats ", transport.get("bay").call("inside_capacity"), " card ", cl.call("tool_label",tools.BLACKHAWK)," gun ",cl.call("tool_label",tools.HIND)," transport offered ",cl.call("tool_available",tools.BLACKHAWK)," mark ",named)
	if aircraft.get("kind") != kinds.APACHE or transport.get("kind") != kinds.BLACKHAWK or not named or not cl.call("tool_available", tools.BLACKHAWK):
		fail("Chinese helicopter purchase variants")
		return
	var source: Node3D = game.call("spawn_rts_vehicle",0,home+Vector3(60,0,55),int(kinds.TANK))
	var target: Node3D = game.call("spawn_rts_vehicle",1,home+Vector3(60,0,80),int(kinds.TANK))
	target.set("force",0)
	target.set_physics_process(false)
	source.set_physics_process(false)
	if not await until(func(): return int(ng.call("id_of",target))>0,15):
		fail("unregistered tank")
		return
	FileAccess.open(dir.path_join("hp-id"),FileAccess.WRITE).store_string(str(ng.call("id_of",target)))
	for factor: float in [1.0,0.715,0.83]:
		if factor < 0.8:
			target.call("take_round",float(target.call("max_hp"))*0.285,source.global_position,source)
		elif factor < 1:
			target.set("hp",float(target.call("max_hp"))*factor)
		var label := str(roundi(factor*1000))
		var hp := float(target.get("hp"))
		FileAccess.open(dir.path_join("hp-"+label),FileAccess.WRITE).store_string(str(hp))
		print("HEALTH HOST ",label," ", hp," / ",target.call("max_hp"))
		if not await until(func():
			for i in range(1,guests+1):
				if not FileAccess.file_exists(dir.path_join("hp-seen-"+label+"-"+str(i))): return false
			return true,48):
			fail("HP observers "+label)
			return
	if not await check_other_health_host(ng):
		fail("soldier or base health observers")
		return
	FileAccess.open(dir.path_join("finished"),FileAccess.WRITE).store_string("done")
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()

func hp_client(ng: Node) -> void:
	if not await until(func():return float(ng.get("catch_secs"))>0.0,80):
		fail("catchup")
		return
	var trainer := get_tree().root.find_child("Mod*_ai_grace",false,false)
	var battle: Node = trainer.call("_training_room")
	if battle == null or not lobby.get("_trainer_notice").visible or lobby.get("_base_hp").get_selected_id() != 5:
		fail("guest room rules")
		return
	var command: Node = game.get("command")
	var supply: Node = game.get("supply")
	var funds := float(supply.call("balance", command.get("team"), command.get("force")))
	trainer.call("_toggle_panel")
	trainer.call("_room_action", 0)
	trainer.call("_toggle_panel")
	var receipt := dir.path_join("credit-%d-%d" % [command.get("team"),command.get("force")])
	if not await until(func():return FileAccess.file_exists(receipt),12):
		fail("trainer request did not reach host")
		return
	var balances: Array = str_to_var(FileAccess.get_file_as_string(receipt))
	print("TRAINER CLIENT BALANCES initial=",funds," local=",supply.call("balance",command.get("team"),command.get("force"))," host=",balances)
	if not is_equal_approx(float(balances[1])-float(balances[0]),500.0) or not await until(func():return absf(float(supply.call("balance", command.get("team"), command.get("force")))-float(balances[1])) <= 1.0, 12):
		fail("seat trainer credit")
		return
	print("TRAINER PASS seat credit and base scale x5")
	var removed := {}
	var recovered := {}
	if guest == 1 and OS.has_environment("DEFI_COOP_DROP_SPAWN"):
		var session: Node = net.get("session")
		var handlers: Dictionary = session.get("handlers")
		var original: Callable = handlers[17]
		var original_repair: Callable = handlers[118]
		handlers[118] = func(peer: int, packet: StreamPeerBuffer):
			var offset := packet.get_position()
			var desc: Array = ng.call("_get_event",packet)
			packet.seek(offset)
			var absent: bool = desc.size() == 3 and not is_instance_valid(ng.call("obj",desc[1]))
			original_repair.call(peer,packet)
			if absent and is_instance_valid(ng.call("obj",desc[1])):
				recovered[desc[1]] = true
		handlers[17] = func(peer: int, packet: StreamPeerBuffer):
			var queue: Array = ng.get("_queue")
			var before := queue.size()
			original.call(peer, packet)
			for index in range(queue.size() - 1, before - 1, -1):
				var event: Array = queue[index][1]
				if event.size() == 3 and int(event[0]) == 32:
					removed[event[1]] = true
					queue.remove_at(index)
				elif event.size() == 3 and int(event[0]) in [82, 98]:
					queue.remove_at(index)
	FileAccess.open(dir.path_join("hp-ready"+str(guest)),FileAccess.WRITE).store_string("ready")
	if not await until(func():return FileAccess.file_exists(dir.path_join("hp-id")),90):
		fail("HP test target")
		return
	if not await until(func():
		var key := int(FileAccess.get_file_as_string(dir.path_join("hp-id")))
		return key > 0 and is_instance_valid(ng.call("obj",key)),40):
		fail("puppet registration")
		return
	var id := int(FileAccess.get_file_as_string(dir.path_join("hp-id")))
	if guest == 1 and OS.has_environment("DEFI_COOP_DROP_SPAWN"):
		if not recovered.has(id):
			fail("missing hull was not restored by the repair channel")
			return
		print("RECOVERED MISSING SPAWN ", id, " original already discarded=", removed.has(id))
	var target := ng.call("obj",id) as Node
	var cl := game.get("command") as Node
	var plate := cl.get("_hover_plate") as Node
	for label: String in ["1000","715","830"]:
		if not await until(func():return FileAccess.file_exists(dir.path_join("hp-"+label)),30):
			fail("no host HP step")
			return
		var expect := float(FileAccess.get_file_as_string(dir.path_join("hp-"+label)))
		var matched := await until(func():return absf(float(target.get("hp"))-expect)<=float(target.call("max_hp"))/510.0+0.002,10)
		plate.call("_fill",target)
		var marks: Node = cl.get("_unit_marks")
		game.set("unit_markers",load("res://scripts/ui/unit_badge.gd").get_script_constant_map().Markers.ALL)
		target.set("visible",true)
		marks.call("_refresh",true)
		var fraction := -1.0
		for entry: Dictionary in (marks.get("ours") as Array) + (marks.get("theirs") as Array):
			if entry.get("hull") == target: fraction = float(entry.str)
		print("BADGE ",guest," ",game.get("player_team")," ",label," ",fraction," hp=",target.get("hp"),"/",target.call("max_hp"))
		if not matched or absf(fraction - expect / float(target.call("max_hp"))) > 0.002:
			fail("health snapshot or vehicle badge mismatch")
			return
		if label != "1000" and absf(float(plate.get("meter")) - fraction) > 0.002:
			fail("hover health mismatch")
			return
		print("HEALTH CLIENT ",guest," team ",game.get("player_team")," ",label," hp ",target.get("hp")," expected ",expect," matched ",matched," meter ",plate.get("meter")," text ",plate.call("text"))
		FileAccess.open(dir.path_join("hp-seen-"+label+"-"+str(guest)),FileAccess.WRITE).store_string("done")
	if not await check_other_health_client(ng, plate):
		fail("soldier or base health display")
		return
	await until(func():return FileAccess.file_exists(dir.path_join("finished")),10)
	get_tree().quit()

func check_other_health_host(ng: Node) -> bool:
	var soldier: Node
	for body: Node in game.get("soldiers"):
		if is_instance_valid(body) and int(body.get("team")) == 1 and not body.get("dead") and int(ng.call("id_of", body)) > 0:
			soldier = body
			break
	var base: Node3D
	for fob: Node3D in game.get("supply").get("fobs"):
		if is_instance_valid(fob) and fob.get("team") == 1 and fob.get("built") and fob.get("house") == null:
			base = fob
			break
	if base == null or soldier == null:
		return false
	soldier.set("hp", 60.0)
	var protected := bool(base.get("invulnerable"))
	base.set("invulnerable", false)
	var full_health := float(base.get("hp"))
	if not is_equal_approx(full_health, 5.0 * float(base.call("max_hp"))):
		return false
	base.call("take_blast", full_health * 0.25)
	base.set("invulnerable", protected)
	var state := [ng.call("id_of", soldier), base.global_position, base.get("hp"), full_health]
	FileAccess.open(dir.path_join("other-hp"), FileAccess.WRITE).store_string(var_to_str(state))
	return await until(func():
		for i in range(1, guests + 1):
			if not FileAccess.file_exists(dir.path_join("other-seen"+str(i))):
				return false
		return true, 24)

func check_other_health_client(ng: Node, plate: Node) -> bool:
	if not await until(func(): return FileAccess.file_exists(dir.path_join("other-hp")), 8):
		return false
	var state: Array = str_to_var(FileAccess.get_file_as_string(dir.path_join("other-hp")))
	var soldier := ng.call("obj", state[0]) as Node
	var base: Node3D
	for fob: Node3D in game.get("supply").get("fobs"):
		if is_instance_valid(fob) and fob.global_position.distance_to(state[1]) < 1.0:
			base = fob
			break
	if base == null or soldier == null:
		return false
	if not await until(func(): return absf(float(base.get("hp"))-float(state[2])) < 0.6 and is_equal_approx(float(soldier.get("hp")), 60.0), 14):
		print("OTHER HEALTH TIMEOUT soldier=", soldier.get("hp"), " base=", base.get("hp"), " expected=", state[2], " scale=", base.get_meta("community_base_hp_scale", 1.0), " snaps=", ng.get("snaps_read"))
		return false
	for item: Array in [[soldier, 60.0 / float(soldier.get_script().get_script_constant_map().MAX_HP)], [base, float(state[2]) / float(state[3])]]:
		if not plate.call("_fill", item[0]) or absf(float(plate.get("meter")) - float(item[1])) > 0.003:
			return false
		print("OTHER HEALTH ", guest, " team=", game.get("player_team"), " ", plate.call("text"))
	FileAccess.open(dir.path_join("other-seen"+str(guest)), FileAccess.WRITE).store_string("done")
	return true

func print_starting_seat() -> void:
	var control: Node = game.get("command")
	var supply: Node = game.get("supply")
	var by_seat := {}
	for field: String in ["soldiers", "vehicles", "fobs"]:
		var units: Array = supply.get(field) if field == "fobs" else game.get(field)
		for unit: Node in units:
			if is_instance_valid(unit):
				var key := "%s/%d/%d" % [field, unit.get("team"), unit.get("force")]
				by_seat[key] = int(by_seat.get(key,0)) + 1
	for base: Node3D in supply.get("fobs"):
		if base.get("team") == control.get("team") and base.get("force") == control.get("force"):
			print("NATURAL BASE ",base.position," built=",base.get("built")," live=",supply.call("is_live",base)," pivot=",game.get("_cam_pivot").position," intro=",game.get("_intro_to")," camfollow=",game.get("net_game").get("_follow_cam"))
	print("NATURAL ",guest," game=", [game.get("player_team"),game.get("player_force")],
		" cmd=", [control.get("team"),control.get("force")]," men=",control.call("my_men").size(),
		" forces=", net.get("session").get("side_forces")," objects=",by_seat)

func test_seat_recovery(control: Node) -> bool:
	var join: RefCounted = lobby.get("_battle").get("_join_state")
	var handlers: Dictionary = net.get("session").get("handlers")
	var reply_kind := int(join.get_script().get_script_constant_map().SEAT_SQUAD)
	var receive: Callable = handlers[reply_kind]
	var squad: Node = control.call("my_squads")[0]
	var expected: int = squad.get("members").size()
	var results := []
	handlers[reply_kind] = func(peer: int, packet: StreamPeerBuffer):
		receive.call(peer,packet)
		results.append(control.call("my_men").size())
	squad.get("members").clear()
	join.set("seat_checked",false)
	if not control.call("my_men").is_empty():
		return false
	join.call("_check_starting_seat")
	var received := await until(func(): return not results.is_empty(),10)
	handlers[reply_kind] = receive
	print("SEAT RECOVERY had=0 after=",results," expected=",expected)
	return received and expected > 0 and expected in results

func press_reverse(control: Node, hull: Node3D) -> bool:
	control.get("selected_men").clear()
	control.get("selected_vehicles").assign([hull])
	var reverse := get_tree().root.find_child("Mod*_vehicle_reverse",false,false)
	var at := hull.global_position + hull.global_transform.basis.z * 18.0
	var vp := get_viewport()
	var pointer := vp.get_visible_rect().size * Vector2(0.5, 0.55)
	var motion := InputEventMouseMotion.new()
	motion.position = pointer
	vp.push_input(motion,true)
	control.set("net_mouse",[at])
	var key := InputEventKey.new()
	key.keycode = KEY_R
	key.pressed = true
	vp.push_input(key,true)
	var armed: bool = reverse.get("_aiming") == control
	key.pressed = false
	vp.push_input(key,true)
	var hovered := vp.gui_get_hovered_control()
	print("REVERSE TARGET ",at," limit=",game.get("arena").get("half")," hover=",hovered.name if hovered else "none"," state=",reverse.call("_command")==control)
	var click := InputEventMouseButton.new()
	click.position = pointer
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	vp.push_input(click,true)
	click.pressed = false
	vp.push_input(click,true)
	control.set("net_mouse",null)
	print("REVERSE INPUT armed=",armed," consumed=",reverse.get("_aiming")==null)
	return armed and reverse.get("_aiming") == null

func field269() -> void:
	var control: Node = game.get("command")
	var native: Script = load("res://scripts/vehicles/vehicle.gd")
	var types: Dictionary = native.get_script_constant_map().Kind
	var faction: Script = load("res://scripts/core/faction.gd")
	var stock: Array = faction.call("_roster_table")
	if faction.get("ROSTER") != stock:
		fail("stock roster mutated")
		return
	var china := get_tree().root.find_child("Mod*_china_armor_preview",false,false)
	var point: Vector3 = game.call("_home",0)
	var tank: Node
	for k: String in ["T90","T72","BMP","SAM","ARTILLERY","SCUD","KOZAK","APACHE","BLACKHAWK"]:
		var expected: String = china.get("_china_types")[types[k]]
		var hull: Node
		point += Vector3(9,0,4)
		if k in ["APACHE","BLACKHAWK"]:
			hull = game.call("spawn_helicopter",0,point,Vector3.BACK,types[k])
		else:
			hull = game.call("spawn_rts_vehicle",0,point,types[k])
		if hull.get("china_type") != expected or int(hull.get("kind")) != int(types[k]):
			fail("entity "+k+" got "+str(hull.get("china_type"))+" chassis "+str(hull.get("kind")))
			return
		if k == "T90":
			tank = hull
		var western: Node = china.call("new_hull",1,types[k])
		if western.get_script() != native:
			fail("non-China constructor "+k)
			return
		western.free()
	print("ENTITY PASS nine models, stock roster intact")
	var sq: Node = control.call("my_squads")[0]
	var members: Array = sq.call("alive")
	var marks: Node = control.get("_unit_marks")
	var bar: Node = load("res://scripts/ui/squad_bar.gd").new()
	var counts: Array = []
	for down_count: int in [0,1,0,members.size(),0]:
		for i in members.size():
			members[i].get("body").set("downed",i < down_count)
		marks.call("_refresh",false)
		var count := -1
		for row: Dictionary in marks.get("ours"):
			if row.sq == sq:
				count = row.count
		counts.append(count)
		var vm: Dictionary = bar.call("_vm",sq,false)
		var pips: Array = vm.get("men", [])
		print("STRENGTH count=",count," pips=",pips.size())
		if count != pips.size() or count != members.size()-down_count:
			fail("downed count "+str([counts,pips.size(),members.size()]))
			return
	bar.free()
	print("STRENGTH PASS ",counts)
	await get_tree().create_timer(2.0).timeout
	if not await press_reverse(control,tank) or tank.get("way_back")==null:
		fail("local reverse not executing")
		return
	print("REVERSE LOCAL PASS")
	get_tree().quit()

func price_check() -> void:
	var tools: Dictionary = game.get("command").get_script().get_script_constant_map().Tool
	var prices := {}
	for key: String in ["TANK","T90","T72","BMP","SAM","SCUD","KOZAK","ARTILLERY","HIND","APACHE","BLACKHAWK"]:
		prices[key] = [game.get("supply").call("unit_price",0,tools[key]),game.get("supply").call("unit_price",1,tools[key])]
	print("PRICE270 ",JSON.stringify(prices))

func pve_host() -> void:
	var battle: Node = lobby.get("_battle")
	var supply: Node = game.get("supply")
	var kin: Dictionary = battle.get("_kinds")
	var pos: Vector3 = game.call("_home",0)
	var gun: Node3D = game.call("spawn_rts_vehicle",0,pos+Vector3(10,0,25),kin.ARTILLERY)
	gun.set("force",1)
	var launches := []
	var bursts := []
	game.child_entered_tree.connect(func(n: Node):
		if n.get_script() == load("res://scripts/weapons/heavy_artillery_shell.gd"):
			call_deferred("track_shell270",n,gun,launches,bursts))
	price_check()
	var rewards: Array = []
	var ledger := [float(supply.get("supply")[1])]
	supply.connect("supply_changed",func(team: int,amount: float):
		if team == 1:
			if absf(amount-float(ledger[0])-1300.0) < 0.01: rewards.append(amount)
			ledger[0] = amount)
	var planned := {}
	var finished := {}
	var seen_lanes := {}
	var max_occupied := [0,0]
	var counts := {}
	var wave_max := 0
	var observation := 175.0 if OS.has_environment("DEFI_PVE_LONG") else 110.0
	var end := Time.get_ticks_msec()+int(1000.0*(observation+40.0))
	while Time.get_ticks_msec()<end:
		await get_tree().create_timer(1.0).timeout
		wave_max = maxi(wave_max,int(battle.get("_wave_number")))
		for key: Vector2i in battle.get("_fieldworks"):
			var job: Dictionary = battle.get("_fieldworks")[key]
			if job.has("worker"): planned[str([key,job.serial])] = [key.x,job.cell,job.serial]
		for tag: String in planned:
			var job: Array = planned[tag]
			if not game.get("trench").call("staked",job[1]) and game.get("trench").call("has",job[1]): finished[tag] = job[0]
		var occupied := [{},{}]
		for id: int in battle.get("_unit_commit"):
			if not is_instance_id_valid(id): continue
			var unit: Object = instance_from_id(id)
			var record: Dictionary = battle.get("_unit_commit")[id]
			if record.get("mode") not in ["push","capture"]: continue
			var nearest := INF
			var tag := -1
			var flags: Array = supply.get("points").get("points")
			for i in flags.size():
				var dist: float = (record.goal as Vector3).distance_to(flags[i].get("at"))
				if dist < nearest:
					nearest = dist
					tag = i
			if nearest < 55:
				var team: int = unit.get("team")
				seen_lanes[str([team,tag])] = true
				var pos_now: Vector3 = unit.call("centre") if unit.has_method("centre") else unit.global_position
				if pos_now.distance_to(flags[tag].get("at")) <= 90:
					occupied[team][tag] = true
		for side in 2: max_occupied[side] = maxi(max_occupied[side],occupied[side].size())
		if launches.size()==3 and wave_max>=2 and bursts.size()==3 and FileAccess.file_exists(dir.path_join("air-seen")) and float(game.get("sim_time"))>observation: break
	for team in 2:
		var roster := {"tank":0,"ifv":0,"artillery":0,"shots":0,"hulls":0,"built":0,"building":0}
		for v: Node in game.get("vehicles"):
			if not is_instance_valid(v) or v.get("team")!=team or v==gun or v.call("is_logistics"):continue
			roster.hulls+=1
			if v.call("is_tank"):roster.tank+=1
			if int(v.get("kind")) in [kin.BMP,kin.BRADLEY,kin.BTR,kin.STRYKER]:roster.ifv+=1
			var l: Node=v.get("launcher")
			if l!=null:
				roster.artillery+=1
				roster.shots+=int(l.get("fired"))
		for site: Node in supply.get("fobs")+supply.get("facilities")+supply.get("posts"):
			if site.get("team")==team:
				if site.get("built"): roster.built+=1
				else: roster.building+=1
		counts[team]=roster
	var l: Node = gun.get("launcher")
	print("PVE270 work plans ",planned.values()," completed ",finished.values()," supply credits ",rewards.size())
	print("PVE270 game time=",game.get("sim_time")," simultaneous flag approaches=",max_occupied)
	print("PVE270 host waves=",wave_max," shots=",launches," burst=",bursts," rounds=",l.get("rounds")," roster=",JSON.stringify(counts)," flags=",seen_lanes.keys()," trenches=",game.get("trench").get("cells").size()," works=",game.get("trench").get("works").size())
	FileAccess.open(dir.path_join("pve-end"),FileAccess.WRITE).store_string("done")
	await get_tree().create_timer(1.5).timeout
	get_tree().quit(0 if launches.size()==3 and bursts.size()==3 and l.get("rounds")==21 and wave_max>=2 else 1)

func track_shell270(n: Node,gun: Node,launches: Array,bursts: Array) -> void:
	if not is_instance_valid(n) or n.get("shooter")!=gun: return
	launches.append([game.get("sim_time"),n.get("air")])
	n.connect("detonated",func(at: Vector3,_normal: Vector3):bursts.append([game.get("sim_time"),at.y]))

func pve_client() -> void:
	var fields: Array = lobby.get("_wave_fields")
	var values := []
	for spin: SpinBox in fields: values.append(int(spin.value))
	print("PVE270 client rules ",values," enabled=",lobby.get("_wave_enabled").button_pressed)
	if values!=[25,1300,20,50,200,200,500,10] or not lobby.get("_wave_enabled").button_pressed:
		fail("wave controls")
		return
	var cl: Node = game.get("command")
	var guns := []
	if not await until(func():
		for v: Node in cl.call("my_vehicles"):
			if v.get("china_type")=="plz05ag" and v.get("launcher")!=null and v.get("launcher").has_method("fire_air_mission"):
				guns.append(v)
				return true
		return false,30):
		fail("client gun missing")
		return
	var hull: Node3D = guns[0]
	cl.get("selected_men").clear()
	cl.get("selected_vehicles").assign([hull])
	var card: Dictionary = cl.call("air_card")
	print("PVE270 air card ",card)
	if not cl.call("air_card_press"):
		fail("air card could not aim")
		return
	cl.call("_commit_fire_mission",hull.global_position+(game.call("inward_of",0) as Vector3)*180.0)
	var effects := []
	game.child_entered_tree.connect(func(n: Node):
		if n.get("air") == true:effects.append(n.get_instance_id()))
	var notice := await until(func():return int(lobby.get("_battle").get("_wave_number"))>0,55)
	print("PVE270 wave HUD ",notice," wave=",lobby.get("_battle").get("_wave_number"))
	if notice: FileAccess.open(dir.path_join("air-seen"),FileAccess.WRITE).store_string("done")
	await until(func():return FileAccess.file_exists(dir.path_join("pve-end")),270 if OS.has_environment("DEFI_PVE_LONG") else 150)
	print("PVE270 client shell events ",effects.size()," last wave=",lobby.get("_battle").get("_wave_number"))
	get_tree().quit(0 if notice and effects.size() >= 3 else 1)

func equipment270() -> void:
	lobby.get("_port").value = port
	lobby.call("_host")
	lobby.get("_lobby").call("set_slot",1,1)
	lobby.call("_choose_faction",2,0)
	lobby.call("_toggle_ready")
	await lobby.call("_start")
	get_tree().paused = false
	await get_tree().create_timer(1).timeout
	var supply: Node = game.get("supply")
	var cmd: Node = game.get("command")
	var tools: Dictionary = cmd.get_script().get_script_constant_map().Tool
	var kin: Dictionary = lobby.get("_battle").get("_kinds")
	var base: Node3D = supply.get("fobs")[0]
	var pos := base.global_position
	var gun: Node = game.call("spawn_rts_vehicle",0,pos+Vector3.RIGHT*7,kin.ARTILLERY)
	await get_tree().create_timer(1.2).timeout
	var l: Node = gun.get("launcher")
	base.call("deliver",20.0)
	l.set("rounds",0)
	var stock: float = base.get("ammo")
	l.call("_tick_heavy_rearm",60.0)
	var base_ok: bool = l.get("rounds")==l.call("full_rounds") and is_equal_approx(stock-float(base.get("ammo")),10.0)
	var truck: Node = game.call("spawn_rts_vehicle",0,pos+Vector3.RIGHT*14,kin.AMMO)
	var ammo: Node = truck.get("ammo")
	ammo.set("state",ammo.get_script().get_script_constant_map().State.DEPLOYED)
	ammo.set("stock",20.0)
	l.set("rounds",0)
	var started: bool = l.call("_truck_topup",10.0,l.call("full_rounds"),58.0)
	l.call("_tick_heavy_rearm",60.0)
	var truck_ok: bool = started and l.get("rounds")==l.call("full_rounds") and ammo.get("stock")==10.0
	print("EQUIP270 resupply base=",base_ok," truck=",truck_ok," capacity=",l.get("rounds"))
	supply.call("credit",0,8000.0)
	var radar: Node = supply.call("radar_of",0)
	if radar==null: radar=game.call("spawn_rts_vehicle",0,pos+Vector3.FORWARD*30,kin.RADAR)
	radar.get("radar").set("state",radar.get("radar").get_script().get_script_constant_map().State.DEPLOYED)
	var bases: Array[Node3D] = [base]
	var types: Dictionary = load("res://scripts/logistics/facility.gd").get_script_constant_map().Kind
	for kind: int in [types.BARRACKS, types.FACTORY, types.RESEARCH,types.HELIPAD]:
		var facility: Node = lobby.get("_battle").call("_place_shed",game,supply,game.get("rts_commander"),bases,0,kind)
		if facility:
			facility.set("built",true)
			facility.set("force",cmd.get("force"))
	var catalog_ok := true
	if OS.get_environment("DEFI_COOP_VERSION") == "2.71":
		for key: String in ["T90","T72","SCUD","ARTILLERY"]:
			var slot: int = tools[key]
			var quote: float = cmd.call("price_of", slot)
			catalog_ok = catalog_ok and quote == {"T90":1210,"T72":1348,"SCUD":2010,"ARTILLERY":962}[key]
			print("CATALOG ", key, " quote=",quote," wire=",Engine.get_meta("community_catalog_orders")[0][slot])
		var args := [10005,false,false]
		var referee: Node = game.get("net_game").get("command")
		var valid: bool = referee.call("_args_ok","_buy_unit",args,0)
		var foreign := [10005,false,false]
		var other: bool = referee.call("_args_ok","_buy_unit",foreign,1)
		print("CATALOG decode=",valid," slot=",args[0]," foreign=",other)
		catalog_ok = catalog_ok and valid and args[0]==tools.SCUD and not other
		var battle: Node = lobby.get("_battle")
		var smoke: Script = battle.get("_smoke_script")
		var round_node: Node = battle.get("_heavy_round").new()
		game.add_child(round_node)
		round_node.set("shooter",gun)
		var before_clouds: int = smoke.get("clouds")
		battle.call("_smoke_impact",round_node,pos+Vector3.FORWARD*30)
		var added: int = smoke.get("clouds")-before_clouds
		round_node.queue_free()
		print("HOWITZER smoke clouds=", added)
		catalog_ok = catalog_ok and added==5
		var factory: Callable = Engine.get_meta("community_vehicle_factory")
		var cn_bmp: Node = factory.call(0,kin.BMP)
		var ref_bmp: Node = factory.call(1,kin.BMP)
		cn_bmp.set("kind",kin.BMP)
		ref_bmp.set("kind",kin.BMP)
		var forward: float = cn_bmp.call("top_speed")/float(ref_bmp.call("top_speed"))
		var cn_tank: Node = factory.call(0,kin.T72)
		var ref_tank: Node = factory.call(1,kin.T72)
		var reverse: Script = battle.get("_reverse_script")
		var speeds: Array[float] = []
		for hull: Node in [ref_tank,cn_tank]:
			hull.set("kind",kin.T72)
			var controller: RefCounted = reverse.new()
			controller.set("v",hull)
			controller.set("_nudge_t",1.0)
			speeds.append(controller.call("drive",0.01).y)
		var reverse_ratio: float = speeds[1] / speeds[0]
		print("MOTION forward=",forward," reverse=",reverse_ratio)
		catalog_ok = catalog_ok and is_equal_approx(forward,1.10) and is_equal_approx(reverse_ratio,1.15)
		for hull: Node in [cn_bmp,ref_bmp,cn_tank,ref_tank]:
			hull.free()
		var reader: Callable = Engine.get_meta("community_vehicle_reader")
		var copy: Node = reader.call({"cn_id":10007,"cn_type":"scud"})
		var stock_copy: Node = reader.call({})
		catalog_ok = catalog_ok and copy.get("china_unit_id")==10007 and gun.get("china_unit_id")==10007 and stock_copy.get("china_unit_id")==null
		copy.free()
		stock_copy.free()
	var price: float = cmd.call("price_of",tools.SCUD)
	var start: float = supply.call("balance",0)
	var accepted: bool = cmd.call("_buy_unit_now",tools.SCUD,false,false)
	var debit := start-float(supply.call("balance",0))
	print("EQUIP270 purchase quote=",price," paid=",debit," accepted=",accepted," lock=",cmd.call("tool_locked",tools.SCUD))
	var china := get_tree().root.find_child("Mod*_china_armor_preview",false,false)
	var panel: Node
	for node: Node in game.find_children("*","",true,false):
		if node.has_method("show_category") and node.has_method("_refresh_cards") and node.get("_command")==cmd:panel=node;break
	var restored := false
	if panel!=null:
		panel.call("show_category",panel.get_script().get_script_constant_map().CAT_VEHICLES)
		panel.call("_refresh",true)
		panel.call("_refresh_cards")
		var card: Node = panel.get("_cards").get(tools.BLACKHAWK)
		var picture: Texture2D = Engine.get_meta("community_card_textures",{}).get(0,{}).get(tools.BLACKHAWK)
		china.call("_refresh_card_icons")
		var on_card: bool = card!=null and card.get("_image").texture==picture
		china.call("set_china_teams",PackedByteArray(),-1)
		panel.call("_refresh_cards")
		var original: Texture2D = panel.call("_texture_for",tools.BLACKHAWK)
		restored=picture!=null and original!=picture and on_card and card.get("_image").texture==original
		china.call("set_china_teams",PackedByteArray([0]),-1)
		panel.call("_refresh_cards")
		china.call("_refresh_card_icons")
		print("EQUIP270 card size=",picture.get_size() if picture else Vector2.ZERO," present=",on_card," restored=",restored," rebound=",card!=null and card.get("_image").texture==picture)
	get_tree().quit(0 if catalog_ok and accepted and price==debit and base_ok and truck_ok and (price==1350 or restored) else 1)

func compare_commander() -> void:
	seed(27101)
	var advanced := OS.has_environment("DEFI_IMPROVED")
	var five_stock := OS.has_environment("DEFI_STOCK_FIVE")
	if advanced or five_stock:
		lobby.get("_match_mode").select(4)
		lobby.call("_mode_selected",4)
	if OS.get_environment("DEFI_COOP_VERSION")=="2.71":
		lobby.get("_commander_mode").select(1 if advanced else 0)
	lobby.get("_port").value = port
	lobby.call("_host")
	var state: Object = lobby.get("_lobby")
	if advanced or five_stock:
		for slot in range(1,5): state.call("set_slot",slot,2)
		for slot in range(5,10): state.call("set_slot",slot,1)
	else:
		state.call("set_slot",1,1)
	lobby.get("_grace").value=0
	lobby.get("_supply").value=4000
	if OS.get_environment("DEFI_COOP_VERSION")=="2.70":
		lobby.get("_enemy_ai").select(4)
	if OS.has_environment("DEFI_COMPARE_WAVES"):
		lobby.get("_wave_enabled").button_pressed=true
	lobby.call("_setup_changed")
	lobby.call("_toggle_ready")
	await lobby.call("_start")
	get_tree().paused=false
	await get_tree().create_timer(1.0).timeout
	var commander: Node=game.get("rts_commander")
	var team:=1
	var active: bool=commander.call("runs",team)
	print("COMPARE native=",active," allyNative=",commander.call("runs",0)," managed=",game.get("cfg").get_meta("community_managed_ai",{})," mounted=",commander.get("mounted")!=null," air=",commander.get("air")!=null)
	Engine.time_scale=2.0
	if five_stock:
		print("STOCK FIVE seats=",game.get("supply").call("forces_of",1)," one_army=",commander.call("one_army",1))
	if advanced:
		Engine.time_scale=3.0
		var supply: Node = game.get("supply")
		var ops: RefCounted = lobby.get("_battle").get("_operations")
		if OS.has_environment("DEFI_ESTABLISHED"):
			await established_economy(commander,supply,ops)
			return
		print("FIVE seats=",supply.call("forces_of",team)," one_army=",commander.call("one_army",team))
		var queued := {}
		supply.connect("bought",func(side: int, what: String,kind: int,unit: int,_cost: float):
			if side==team and what=="unit":
				var payer: int = supply.get_script().get("ordering_force")
				var index := Vector3i(payer,kind,unit)
				queued[index]=int(queued.get(index,0))+1)
		for cycle in 6:
			if OS.has_environment("DEFI_FUNDED"):
				for f in 5:
					supply.call("credit",team,3200.0,f)
					supply.call("credit_men",team,36.0,f)
			await get_tree().create_timer(30.0).timeout
			var buildings := {}
			var bases := {}
			for f: Node in supply.get("facilities"):
				if f.get("team")==team:
					var k := Vector2i(f.get("force"),f.get("kind"))
					buildings[k]=int(buildings.get(k,0))+1
			for f: Node in supply.get("fobs"):
				if f.get("team")==team: bases[f.get("force")]=int(bases.get(f.get("force"),0))+1
			print("FIVE sample=",cycle," sectors=",ops.get("sectors")," leads=",ops.get("_lead").keys()," builds=",buildings," bases=",bases," works=",lobby.get("_battle").get("_fieldworks").size()," posts=",supply.get("posts").size()," queues=",queued)
		var keys := {}
		for focus: Vector3 in ops.get("sectors").values(): keys[focus]=true
		if keys.size()!=5 or supply.call("forces_of",team)!=5 or commander.call("one_army",team):
			fail("five independent enemy seats")
			return
	else:
		await get_tree().create_timer(60.0).timeout
	var generals: Dictionary = commander.get("generals")
	print("COMPARE sim=",game.get("sim_time")," plan=",commander.get("_plan").size()," generals=",generals.keys()," waves=",lobby.get("_battle").get("_wave_number"))
	get_tree().quit()

func solo_smoke() -> void:
	var menu: Node = game.get("tester_menu")
	menu.call("_start_match")
	var battle: Node = lobby.get("_battle")
	if not await until(func(): return is_instance_valid(battle.get("_smoke_world")) and is_instance_valid(battle.get("_smoke_world").get("command")),100):
		fail("offline skirmish smoke binding")
		return
	game = battle.get("_smoke_world")
	get_tree().paused = false
	var trainer := get_tree().root.find_child("Mod*_ai_grace",false,false)
	var rein: RefCounted = trainer.get("_reinforcements")
	var team: int = game.get("player_team")
	var at: Vector3 = game.call("_home",team)
	var front: Vector3 = game.call("inward_of",team)
	var gun: Node3D = rein.call("_spawn_vehicle",game,team,battle.get("_kinds").ARTILLERY,at+front*25)
	gun.set("force",game.get("player_force"))
	var cmd: Node = game.get("command")
	cmd.get("selected_vehicles").assign([gun])
	await get_tree().create_timer(1.0).timeout
	var button: Button = battle.get("_smoke_button")
	var smoke: Script = battle.get("_smoke_script")
	var before: int = smoke.get("clouds")
	var list: Array = battle.call("_selected_smoke",game)
	var sent: bool = battle.call("_send_smoke",gun,gun.global_position+front*160.0)
	print("SOLO smoke eligible=",list.has(gun)," button=",button.visible," order=",sent)
	Engine.time_scale=3.0
	var launcher: Node = gun.get("launcher")
	for i in 8:
		await get_tree().create_timer(10).timeout
		print("SOLO sim=",game.get("sim_time")," paused=",get_tree().paused," state=",launcher.get("state")," fired=",launcher.get("fired")," marks=",launcher.get_meta("defilade_smoke_left",-1)," clouds=",smoke.get("clouds")," bound=",battle.get("_smoke_world")==game)
		if get_tree().paused: get_tree().paused=false
		if int(smoke.get("clouds"))>=before+15: break
	if not sent or int(smoke.get("clouds"))<before+15:
		fail("offline smoke impacts")
		return
	print("SOLO smoke salvo clouds=",int(smoke.get("clouds"))-before)
	get_tree().quit()


func established_economy(commander: Node,supply: Node,ops: RefCounted) -> void:
	# Mature-economy fixture. Finish placed buildings between passes to exercise
	# the real siting, budget, factory and helipad paths independently of walking.
	var b: Node=lobby.get("_battle")
	var key:=Vector2i(1,2)
	ops.get("sectors")[key]=ops.call("_sector",game,supply,key.x,key.y,5)
	var forts := {}
	var queued_air := []
	var purchases := []
	supply.connect("bought",func(team:int,kind:String,facility:int,unit:int,_cost:float):
		if team==key.x and kind=="unit" and int(supply.get_script().get("ordering_force"))==key.y:
			purchases.append([facility,unit])
			if facility==Facility.Kind.HELIPAD: queued_air.append(unit))
	var buildings := {}
	var armories: Array[Node] = []
	for step in 34:
		supply.call("credit",key.x,2400.0,key.y)
		supply.call("credit_men",key.x,20.0,key.y)
		for list: Array in [supply.get("fobs"),supply.get("posts"),supply.get("facilities")]:
			for site: Node in list:
				if site.get("team")==key.x and int(site.get("force"))==key.y and not site.get("built"):
					if site.has_method("on_cell_built"):
						site.call("on_cell_built",site.get("site_cell"))
					else:
						site.set("built",true)
		supply.get_script().set("ordering_force",key.y)
		ops.call("_develop",b,game,supply,commander,key)
		supply.get_script().set("ordering_force",-1)
		buildings.clear()
		armories.clear()
		for shed: Node in supply.get("facilities"):
			if shed.get("team")==key.x and int(shed.get("force"))==key.y:
				var k: int=shed.get("kind")
				buildings[k]=int(buildings.get(k,0))+1
				if k==Facility.Kind.FACTORY and int(shed.call("queued"))>0: armories.append(shed)
		for f: Node in supply.get("posts"):
			if f.get("team")==key.x and int(f.get("force"))==key.y:
				forts["outpost" if f.get("outpost")!=null else "bunker"]=true
		if forts.size()==2 and int(buildings.get(Facility.Kind.BARRACKS,0))>=2 and int(buildings.get(Facility.Kind.FACTORY,0))>=2 and not queued_air.is_empty() and armories.size()>=2:
			break
		await get_tree().create_timer(2.0).timeout
	print("MATURE buildings=",buildings," barracks=",buildings.get(Facility.Kind.BARRACKS,0)," factories=",buildings.get(Facility.Kind.FACTORY,0)," pads=",buildings.get(Facility.Kind.HELIPAD,0)," parallel=",armories.size()," aircraft=",queued_air," posts=",forts.keys()," purchases=",purchases)
	for base: Node3D in supply.get("fobs"):
		if base.get("team")==key.x and base.get("force")==key.y:
			print("MATURE base built=",base.get("built")," live=",supply.call("is_live",base)," feeds=",OutpostLink.feeds(base)," linked=",OutpostLink.posts_of(game,base))
	print("MATURE squads=",b.call("_seat_squads",game,key.x,key.y).size()," post_clock=",b.get("_post_next").get(key,-1))
	get_tree().quit(0 if int(buildings.get(Facility.Kind.BARRACKS,0))>=2 and int(buildings.get(Facility.Kind.FACTORY,0))>=2 and not queued_air.is_empty() and armories.size()>=2 else 1)

func board274(hosting: bool) -> void:
	get_tree().paused = false
	var cl: Node = game.get("command")
	if hosting:
		var rein: RefCounted = get_tree().root.find_child("Mod*_ai_grace",false,false).get("_reinforcements")
		var pos: Vector3 = game.call("_home",0)+Vector3(45,0,32)
		var heli: Node3D = game.call("spawn_helicopter",0,pos,Vector3.INF,Vehicle.Kind.BLACKHAWK)
		heli.set("force",1)
		var squad: Node = rein.call("_spawn_infantry_squad",game,0,8,heli.global_position+Vector3.RIGHT*3)
		squad.set("force",1)
		var men: Array = squad.call("alive")
		for brain in men: brain.get("body").set("force",1)
		var ok := await until(func():return men.all(func(b):return b.get("body").get("carrier")==heli),80)
		if OS.has_environment("DEFI_BOARD_REPEAT"):
			if not ok:
				fail("network first boarding");return
			FileAccess.open(dir.path_join("board-first"),FileAccess.WRITE).store_string("ok")
			ok=await until(func():return men.all(func(b):return b.get("body").get("carrier")==null),30)
			if not ok:
				fail("network first dismount");return
			FileAccess.open(dir.path_join("board-off"),FileAccess.WRITE).store_string("ok")
			ok=await until(func():return men.all(func(b):return b.get("body").get("carrier")==heli),30)
			if not ok:
				fail("network second boarding");return
			FileAccess.open(dir.path_join("board-second"),FileAccess.WRITE).store_string("ok")
			ok=await until(func():return men.all(func(b):return b.get("body").get("carrier")==null),30)
			print("BOARD288 NETWORK host repeat=",ok," riders=",men.size())

		var referee: Node = game.get("net_game").get("command")
		print("BOARD274 REMOTE host=",heli.get("bay").call("aboard"),"/",men.size()," refused=",referee.get("orders_refused"))
		FileAccess.open(dir.path_join("boarding-result"),FileAccess.WRITE).store_string(str(ok))
		await until(func():return FileAccess.file_exists(dir.path_join("boarding-seen")),6)
		get_tree().quit(0 if ok and referee.get("orders_refused")==0 else 1)
		return
	var selected: Array = []
	var planes: Array = []
	var ready := await until(func():
		planes.assign(cl.call("my_vehicles").filter(func(v):return v.get("kind")==Vehicle.Kind.BLACKHAWK))
		if planes.is_empty(): return false
		selected.assign(cl.call("my_men").filter(func(b):return b.get("body").global_position.distance_to(planes[0].global_position)<14))
		return selected.size()==3,65)
	if not ready:
		fail("client weapon team ready, helicopters=%d, men=%d" % [planes.size(),selected.size()])
		return
	cl.get("selected_men").assign(selected)
	var sent: bool = cl.call("_load",planes[0])
	if OS.has_environment("DEFI_BOARD_REPEAT"):
		if not sent or not await until(func():return FileAccess.file_exists(dir.path_join("board-first")),30):
			fail("client first load");return
		cl.call("_unload",planes[0])
		if not await until(func():return FileAccess.file_exists(dir.path_join("board-off")),30):
			fail("client first dismount");return
		if not await until(func(): return selected.all(func(b):return b.get("body").get("carrier")==null),12):
			fail("client dismount snapshot");return
		cl.get("selected_men").assign(selected)
		if not cl.call("_load",planes[0]) or not await until(func():return FileAccess.file_exists(dir.path_join("board-second")),30):
			fail("client second load");return
		cl.call("_unload",planes[0])

	var done := await until(func():return FileAccess.file_exists(dir.path_join("boarding-result")),75)
	FileAccess.open(dir.path_join("boarding-seen"),FileAccess.WRITE).store_string("ok")
	print("BOARD274 REMOTE client men=",selected.size()," sent=",sent)
	get_tree().quit(0 if sent and done else 1)

func feature272(hosting: bool) -> void:
	get_tree().paused=false
	var cl: Node=game.get("command")
	var battle: Node=lobby.get("_battle")
	var range_mod := get_tree().root.find_child("Mod*_direct_range",false,false)
	var china := get_tree().root.find_child("Mod*_china_armor_preview",false,false)
	var trainer: Node=get_tree().root.find_child("Mod*_ai_grace",false,false)
	var rein: RefCounted=trainer.get("_reinforcements")
	var ops: RefCounted=battle.get("_operations")
	var key := Vector2i(0,2)
	var ng: Node=game.get("net_game")
	if not hosting:
		var rules: PackedInt32Array=lobby.get("_lobby").get("rules")
		if rules[19+3*3]!=0 or rules[19+3*2]!=1 or rules[19+3*6]!=0:
			fail("seat modes on client")
			return
		var ready:=await until(func():return (cl.call("my_vehicles") as Array).any(func(v: Node):return v.get("china_type")=="99ag"),75)
		if not ready:
			fail("client tank")
			return
		var selected: Array=cl.get("selected_vehicles")
		selected.clear()
		for v: Node in cl.call("my_vehicles"):
			if v.get("china_type")=="99ag":
				selected.append(v)
				break
		var h: Node=selected[0]
		range_mod.call("_update_details",game,cl)
		print("272 GUEST ranges=",range_mod.get("_ranges").text," modes=",range_mod.get("_priority").item_count)
		range_mod.call("_priority_changed",2)
		if not await until(func():return h.get_meta("community_fire_priority",0)==2,25):
			fail("priority acknowledgement")
			return
		FileAccess.open(dir.path_join("pref-ok"),FileAccess.WRITE).store_string("ok")
		await until(func():return FileAccess.file_exists(dir.path_join("272-done")),100)
		get_tree().quit()
		return
	var tools: Dictionary=cl.get_script().get_script_constant_map().Tool
	if cl.call("tool_available",tools.TANK) or not cl.call("tool_available",tools.T90):
		fail("99A unique visible tool")
		return
	var picker:=OptionButton.new()
	rein.call("fill_picker",picker,true)
	if picker.get_item_index(Vehicle.Kind.T90)>=0 or picker.get_item_index(Vehicle.Kind.TANK)>=0:
		fail("China trainer lists a chassis alias")
		return
	var owned: Array=[]
	for id in range(10001,10010):
		if picker.get_item_index(id)<0 or rein.call("summon",game,true,id)!="":
			fail("F8 summon "+str(id))
			return
		var h: Node=game.get("vehicles").back()
		if h.get("china_unit_id")!=id:
			fail("F8 identity "+str(id))
			return
		owned.append(h)
	picker.free()
	var my_tank: Node=owned[0]
	var supply: Node=game.get("supply")
	supply.get_script().set("ordering_force",1)
	var ally: Node=rein.call("_spawn_vehicle",game,0,Vehicle.Kind.T90,game.call("_home",0)+Vector3(22,0,30))
	supply.get_script().set("ordering_force",-1)
	ally.set("force",1)
	if not await until(func():return FileAccess.file_exists(dir.path_join("pref-ok")),80):
		fail("guest did not receive preference")
		return
	if ally.get_meta("community_fire_priority",0)!=2 or my_tank.get_meta("community_fire_priority",0)!=0:
		fail("host ownership")
		return
	if not await until(func():return ops.get("sectors").has(key) and ops.get("sectors").has(Vector2i(1,0)),30):
		fail("sector ownership "+str(ops.get("sectors").keys()))
		return
	if ops.get("sectors").has(Vector2i(0,0)) or ops.get("sectors").has(Vector2i(0,1)) or ops.get("sectors").has(Vector2i(0,3)) or ops.get("sectors").has(Vector2i(1,1)):
		fail("human or stock sector")
		return
	print("272 PASS F8 IDs=9 unique99=true figures=",china.get("_figures").size()," mixed sectors=",ops.get("sectors").keys()," client priority=",ally.get_meta("community_fire_priority"))
	FileAccess.open(dir.path_join("272-done"),FileAccess.WRITE).store_string("ok")
	await get_tree().create_timer(0.5).timeout
	get_tree().quit()

func field272() -> void:
	lobby.get("_port").value=port
	lobby.call("_host")
	lobby.get("_lobby").call("set_slot",1,1)
	lobby.get("_grace").value=0
	lobby.get("_supply").value=6000
	lobby.call("_setup_changed")
	lobby.call("_toggle_ready")
	await lobby.call("_start")
	get_tree().paused=false
	var c: Node=game.get("command")
	var rein: Object=get_tree().root.find_child("Mod*_ai_grace",false,false).get("_reinforcements")
	var range_mod := get_tree().root.find_child("Mod*_direct_range",false,false)
	var pref: Script=range_mod.get("_priority_script")
	var team:=int(game.get("player_team"))
	var models := {}
	for id in range(10001,10010):
		if rein.call("summon",game,true,id)!="" or game.get("vehicles").back().get("china_unit_id")!=id:
			fail("other faction explicit F8 "+str(id))
			return
		models[id] = game.get("vehicles").back()
	var other: Node=rein.call("_spawn_vehicle",game,team,Vehicle.Kind.T90,game.call("_home",team))
	if other.get("china_unit_id")!=null or team in Engine.get_meta("community_china_teams"):
		fail("foreign summons changed team or following vehicle")
		return
	var battle: Node=lobby.get("_battle")
	var ops: Object=battle.get("_operations")
	var key:=Vector2i(team,1)
	var supply: Node=game.get("supply")
	for step in 20:
		supply.call("credit",team,2000.0,1)
		supply.call("credit_men",team,15.0,1)
		for list: Array in [supply.get("fobs"),supply.get("posts"),supply.get("facilities")]:
			for site: Node in list:
				if site.get("team")==team and site.get("force")==1 and not site.get("built"):
					if site.has_method("on_cell_built"): site.call("on_cell_built",site.get("site_cell"))
					else: site.set("built",true)
		ops.get("sectors")[key]=ops.call("_sector",game,supply,team,1,2)
		supply.get_script().set("ordering_force",1)
		ops.call("_develop",battle,game,supply,game.get("rts_commander"),key)
		supply.get_script().set("ordering_force",-1)
		await get_tree().create_timer(0.25).timeout
	var buildings: Dictionary={}
	for f: Node in supply.get("facilities"):
		if f.get("team")==team and f.get("force")==1:
			var k: int=f.get("kind")
			buildings[k]=int(buildings.get(k,0))+1
	print("272 ALLIED funded facilities=",buildings)
	var inside: Vector3=game.call("inward_of",team)
	var start: Vector3=game.call("_home",team)+inside*105.0
	var tank: Node3D=rein.call("_spawn_vehicle",game,team,Vehicle.Kind.T90,start)
	var enemy: Node3D=rein.call("_spawn_vehicle",game,1-team,Vehicle.Kind.TRUCK,start+inside*55.0)
	var sq: Node=rein.call("_spawn_infantry_squad",game,1-team,0,start+inside*48.0+Vector3(4,0,3))
	enemy.set_physics_process(false)
	enemy.set("hp",50000.0)
	for brain: Node in sq.call("alive"):
		brain.set_physics_process(false)
		brain.get("body").set("hp",5000.0)
	await get_tree().physics_frame
	var turret: Node3D=tank.get("_turret")
	var eye:=turret.global_position+Vector3.UP*0.3
	for direction in 24:
		if tank.call("_hull_aim_at",eye,enemy)!=Vector3.INF: break
		var along:=inside.rotated(Vector3.UP,TAU*float(direction)/24.0)
		enemy.global_position=start+along*52.0
		await get_tree().physics_frame
	print("272 FIRE setup solution=",tank.call("_hull_aim_at",eye,enemy)," native hull=",tank.call("_pick_hull",eye)!=null)
	var scope := []
	for mode in [1,2]:
		pref.call("assign",tank,mode)
		var ok := await until(func():
			var target: Node=tank.get("_target" if mode==1 else "_auto_hull")
			return is_instance_valid(target) and target.get("team")!=team and (target is Soldier if mode==1 else target is Vehicle) and tank.has_meta("community_preferred_target") and not tank.call("attacking"),8)
		scope.append(ok)
		print("272 FIRE mode=",mode," observed=",ok," target alive=",is_instance_valid(enemy) and not enemy.get("dead")," cached=",tank.has_meta("community_preferred_target"))
	pref.call("assign",tank,0)
	var armed := []
	for id: int in models:
		if pref.call("eligible",models[id]): armed.append(id)
	var gunship: Node3D = models[10008]
	var flak: Node3D = models[10004]
	var heli: Node = gunship.get("heli")
	var enemy_armour: Node3D = rein.call("_spawn_vehicle",game,1-team,Vehicle.Kind.T72,enemy.global_position+Vector3(0,0,5))
	enemy_armour.set_physics_process(false)
	gunship.global_position=start+Vector3.UP*18
	flak.global_position=tank.global_position+Vector3.RIGHT*3
	var heli_ok := true
	for mode in [1,2,0]:
		pref.call("assign",gunship,mode)
		heli.call("_pick_target")
		var picked: Node=heli.get("target_man" if mode==1 else "target_hull")
		heli_ok = heli_ok and is_instance_valid(picked)
	var aa: Node=flak.get("aad")
	var aa_ok: bool = aa!=null and aa.has_method("_ground_pick") and pref.call("assign",flak,1)
	if aa_ok:
		aa.call("_pick")
		aa_ok = aa.get("ground_t") is Soldier
	pref.call("assign",flak,0)
	print("272 AIR gunship man/hull/default=",heli_ok," flak infantry=",aa_ok," eligible=",armed)
	var weapons_ok := armed==[10001,10002,10003,10004,10007,10008] and heli_ok and aa_ok
	print("272 FIELD foreign summons=9 stock=",other.get("kind")," gun targets=",scope," default cleared=",not tank.has_meta("community_fire_choice")," fortified=",buildings)
	get_tree().quit(0 if weapons_ok and not scope.has(false) and not tank.has_meta("community_fire_choice") and int(buildings.get(Facility.Kind.FACTORY,0))>=2 else 1)

func board275(hosting: bool) -> void:
	get_tree().paused = false
	var cmd: Node = game.get("command")
	if hosting:
		var rein: Object=get_tree().root.find_child("Mod*_ai_grace",false,false).get("_reinforcements")
		var pos: Vector3=game.call("_home",0)+Vector3(45,0,32)
		var support: Node=rein.call("_spawn_vehicle",game,0,Vehicle.Kind.BRADLEY,pos+Vector3.RIGHT*32)
		support.set("force",1)
		var heli: Node3D=game.call("spawn_helicopter",0,pos,Vector3.INF,Vehicle.Kind.BLACKHAWK)
		heli.set("force",1)
		var sq: Node=rein.call("_spawn_infantry_squad",game,0,8,heli.global_position+Vector3.RIGHT*18)
		sq.set("force",1)
		var men: Array=sq.call("alive")
		for b in men: b.get("body").set("force",1)
		var there: bool=await until(func():return FileAccess.file_exists(dir.path_join("selected275")),85)
		if not there: fail("remote not ready");return
		for b in men:
			b.get("body").set("suppression",0.96)
			b.get("body").set("seen_t",game.get("sim_time"))
		FileAccess.open(dir.path_join("under275"),FileAccess.WRITE).store_string("ok")
		var boarded: bool=await until(func():return men.all(func(b):return b.get("body").get("carrier")==heli),45)
		FileAccess.open(dir.path_join("seated275"),FileAccess.WRITE).store_string(str(boarded))
		var off: bool=await until(func():return men.all(func(b):return b.get("body").get("carrier")==null),30)
		var refused: int=game.get("net_game").get("command").get("orders_refused")
		print("NET275 host boarded=",boarded," exited=",off," men=",men.size()," refused=",refused)
		await until(func():return FileAccess.file_exists(dir.path_join("seen275")),15)
		get_tree().quit(0 if boarded and off and refused==0 else 1)
		return
	var planes: Array=[]
	var men: Array=[]
	var ready:=await until(func():
		planes.assign(cmd.call("my_vehicles").filter(func(v):return v.get("kind")==Vehicle.Kind.BLACKHAWK))
		var bmpt: Array=cmd.call("my_vehicles").filter(func(v):return v.get("variant")==12075 and v.get("mount_visual")!=null)
		if planes.is_empty() or bmpt.is_empty():return false
		men.assign(cmd.call("my_men").filter(func(b):return b.get("body").global_position.distance_to(planes[0].global_position)<34 and b.get("body").get("atgm_team")!=null))
		if men.size()!=3:
			men.assign(cmd.call("my_men").filter(func(b):return b.get("body").global_position.distance_to(planes[0].global_position)<32))
		return men.size()==3,82)
	if not ready: fail("remote model/team");return
	FileAccess.open(dir.path_join("selected275"),FileAccess.WRITE).store_string("ok")
	await until(func():return FileAccess.file_exists(dir.path_join("under275")),12)
	cmd.get("selected_men").assign(men)
	var sent:bool=cmd.call("_load",planes[0])
	var seated:=await until(func():return FileAccess.file_exists(dir.path_join("seated275")),55)
	cmd.get("selected_vehicles").assign([planes[0]])
	cmd.call("_unload",planes[0])
	await get_tree().create_timer(2.0).timeout
	FileAccess.open(dir.path_join("seen275"),FileAccess.WRITE).store_string("ok")
	print("NET275 client selected=",men.size()," BMPT model present, sent=",sent," seated response=",seated)
	get_tree().quit(0 if sent and seated else 1)

func field276() -> void:
	var mode := OS.get_environment("DEFI_FIELD276")
	if mode == "sandbox":
		var sb := get_tree().root.find_child("Mod*_defilade_sandbox",false,false)
		sb.get("_armies")[1].select(2)
		sb.get("_watch").button_pressed = true
		sb.get("_preset").select(2)
		await sb.call("_launch")
		await until(func():return sb.get("_active"))
		sb.call("_toggle_tray")
		var china := 0
		for hull: Node in game.get("vehicles"):
			if hull.get("team")==1 and hull.get("china_unit_id")!=null: china+=1
		var sandbox: Node = game.get("sandbox")
		sandbox.call("set_side",1)
		sandbox.call("show_tray",true)
		var tray: Node=sandbox.get("_tray")
		tray.call("refresh")
		var cards: Array=[]
		for c: Node in tray.get("_cards"): cards.append(c.get("card"))
		var origin: Vector3=game.call("_home",1)
		var taken: Array[Vector3]=[]
		for c: Dictionary in cards:
			if not c.has("china_type"):continue
			var hull: Node=sandbox.get("hand").call("_hull",1,c.hull,origin+Vector3(20,0,10),Vector3.FORWARD,taken)
			if not is_instance_valid(hull) or hull.get("china_type")!=c.china_type:fail("sandbox placed wrong hull "+str(c));return
			print("SANDBOX placed ",c.china_type)
			taken.append(hull.global_position)
		if OS.has_environment("DEFI_HIMARS_HOTFIX"):
			var rig: Node = Engine.get_meta("community_china_trainer")
			rig.set_china_teams(PackedByteArray(),-1)
			var ids := {"himars":12871,"bmpt":12075,"pantsir":12872,"d30":12873}
			var found:=0
			for t in 2:
				sandbox.set_side(t)
				tray.call("refresh")
				for button: Node in tray.get("_cards"):
					var c: Dictionary = button.get("card")
					if not c.has("support_key"): continue
					var hull: Node=sandbox.get("hand").call("_hull",t,c.hull,game.call("_home",t),Vector3.FORWARD,taken)
					print("SANDBOX placed ",c.support_key," variant ",hull.variant)
					if hull.variant!=ids[c.support_key] or rig.sandbox_picture(c)==null:fail("sandbox support placement");return
					taken.append(hull.global_position)
					found+=1
			if found!=4:fail("missing support card "+str(found));return
			print("SANDBOX HOTFIX PASS")
			get_tree().quit()
			return
		var z: Script=load("res://Defilade-zh-CN/zh.gd")
		if z.call("t","THINKING SPEED")!="思考速度" or z.call("t","5 HURT")!="5 人受伤":fail("sandbox translation");return
		var chinese_cards := cards.filter(func(c):return c.has("china_type") and Engine.get_meta("community_china_trainer").sandbox_picture(c)!=null)
		print("SANDBOX276 cards=",chinese_cards.size())
		if chinese_cards.size()!=9: fail("Chinese sandbox roster");return
		print("SANDBOX276 spectator=",game.get("cfg").get("spectator")," hold=",game.get("cfg").get("sandbox_hold_mine")," china=",china," general=",game.get("sandbox").get("general"))
		if not game.get("cfg").get("spectator") or game.get("cfg").get("sandbox_hold_mine") or china==0 or game.get("sandbox").get("general")==null:
			fail("sandbox setup");return
		get_tree().quit()
		return
	var state: RefCounted = lobby.get("_lobby")
	var tower_client := OS.has_environment("DEFI_TOWER_CLIENT")
	var watch := not tower_client and ((guest == 0 and not mode in ["guest","ally"]) or (guest > 0 and mode != "host"))
	if guest == 0:
		if OS.has_environment("DEFI_LAYOUT"):
			var layout := int(OS.get_environment("DEFI_LAYOUT"))
			lobby.get("_match_mode").select(layout)
			lobby.call("_mode_selected",layout)
		if OS.has_environment("DEFI_OBS_WAVES"): lobby.get("_wave_enabled").button_pressed=true
		lobby.get("_port").value = port
		lobby.get("_grace").value = 0
		lobby.call("_host")
		if OS.has_environment("DEFI_OBS_RIVER"):
			var picker: OptionButton = lobby.get("_map_picker")
			var index := picker.get_item_index(17) # STOCK_MAP_OFFSET + DESERTRIVER
			if index < 0: fail("desert river missing in lobby");return
			picker.select(index)
			lobby.call("_map_selected",index)
		if mode == "ally":
			lobby.get("_seat_commanders")[1].select(1)
			lobby.get("_supply").value = 5000
		if mode == "host": lobby.call("_choose_faction",1,0)
		if watch:
			lobby.call("_choose_seat",-2)
			if not state.call("is_ready",1) or state.call("can_prepare"):
				fail("host observer not auto-ready");return
			if OS.has_environment("DEFI_AUTO_WATCH"):
				state.call("reset_ready")
				lobby.call("_choose_seat",0)
				if state.call("is_ready",1):fail("returning player stayed ready");return
				lobby.call("_choose_seat",-2)
				state.call("set_slot",2,1)
				if not state.call("is_ready",1):fail("observer reset by room change");return
		if tower_client:
			state.call("set_slot",1,0)
			state.call("set_slot",2,1)
		elif mode != "host":
			state.call("set_slot",1,1)
		FileAccess.open(dir.path_join("room"),FileAccess.WRITE).store_string("ok")
		if not await until(func():
			return state.get("players").size()==guests+1 and state.get("players").keys().all(func(id):return id==1 or state.call("is_ready",id)),95):
			fail("observer readiness "+str(state.get("players")));return
		if not watch: lobby.call("_toggle_ready")
		if OS.has_environment("DEFI_AUTO_WATCH") and not await until(func():return FileAccess.file_exists(dir.path_join("watch-ui-ok")),45):
			fail("guest observer UI acknowledgement missing");return
		print("ROOM276 ",state.get("slots")," observers=",state.call("observer_count")," problem=",lobby.call("_start_problem",lobby.call("_waiting_peers")))
		await lobby.call("_start")
	else:
		if not await until(func():return FileAccess.file_exists(dir.path_join("room")),95):fail("room");return
		lobby.get("_address").text="127.0.0.1:%d"%int(OS.get_environment("DEFI_COOP_RELAY"))
		lobby.call("_toggle_lobby")
		lobby.call("_join")
		if not await until(func():return state.get("revision")>0 and state.call("can_choose"),40):fail("room sync");return
		if watch:
			lobby.call("_choose_seat",-2)
			if not await until(func():return state.get("players")[state.call("local_peer")].seat==-2 and state.call("can_choose")):fail("observer selection");return
		elif tower_client:
			lobby.call("_choose_seat", 1)
			if not await until(func(): return state.get("players")[state.call("local_peer")].seat == 1 and state.call("can_choose")):
				fail("tower client could not take a player seat")
				return
		if not watch: lobby.call("_toggle_ready")
		elif not state.call("is_ready",state.call("local_peer")) or state.call("can_prepare"):
			fail("guest observer not auto-ready");return
		elif OS.has_environment("DEFI_AUTO_WATCH"):
			FileAccess.open(dir.path_join("watch-ui-ok"),FileAccess.WRITE).store_string("ok")
	if not await until(func():return net.get("session").get("stage")==4 and game.get("command")!=null,130):fail("live");return
	await get_tree().create_timer(2.5).timeout
	var cl: Node=game.get("command")
	if OS.has_environment("DEFI_OBS_RIVER") and not game.get("cfg").get("desert_river"):
		fail("observer did not receive desert river");return
	var markers: Node
	for part in lobby.get_children():
		if part.get_script()!=null and part.get_script().resource_path.ends_with("/objective_markers.gd"):markers=part
	var signs: int=markers.get("_labels").size()
	print("OBS276 guest=",guest," watching=",net.get("session").get("watching")," spectating=",cl.get("spectating")," flags=",signs," humans=",net.get("session").get("human_sides")," ai=",net.get("session").get("ai_forces"))
	if bool(cl.get("spectating"))!=watch or signs<1:fail("observer or objective markers");return
	if watch and OS.has_environment("DEFI_RADAR279"):
		var hud: Node = game.get("hud")
		var field: Control = hud.get("_radar") if hud != null else null
		if not is_instance_valid(field) or not field.is_visible_in_tree():
			fail("observer minimap not visible"); return
		var radar: Node = field.get("radar")
		if not radar.call("_watching"):
			fail("observer minimap did not enter all-team view"); return
		hud.set("panels_tucked", true)
		field.call("sync", hud)
		var hides: bool = not field.visible
		hud.set("panels_tucked", false)
		field.call("sync", hud)
		if not hides or not field.visible:
			fail("minimap should respect hide UI"); return
		print("RADAR279 visible all teams for observer ", guest)
	if watch and OS.has_environment("DEFI_MARKS277"):
		var marks: Node = cl.get("_unit_marks")
		if marks == null: fail("observer marks layer missing");return
		var vehicle: Node3D = game.get("vehicles")[0]
		game.call("look_at_ground",vehicle.global_position)
		var drawn: bool = await until(func(): return int(marks.get("shown")) > 0, 15)
		print("MARKS277 peer=",guest," ours=",marks.get("ours").size()," theirs=",marks.get("theirs").size()," drawn=",marks.get("shown"))
		if not drawn or marks.get("theirs").is_empty(): fail("observer marks not visible");return
	if mode=="ally":
		var ops: RefCounted=lobby.get("_battle").get("_operations")
		var supply: Node=game.get("supply")
		Engine.time_scale=2.0
		await until(func():
			return ops.get("sectors").has(Vector2i(0,1)) and supply.get("facilities").any(func(f):return is_instance_valid(f) and f.get("team")==0 and f.get("force")==1),80)
		var sheds: Array=[]
		for f: Node in supply.get("facilities"):
			if f.get("team")==0 and f.get("force")==1: sheds.append(f.get("kind"))
		print("ALLY276 sector=",ops.get("sectors").get(Vector2i(0,1))," buildings=",sheds," masks=",game.get("cfg").get_meta("community_improved_masks",{}))
		if not ops.get("sectors").has(Vector2i(0,1)) or sheds.is_empty():fail("mixed AI planning or construction");return
	if mode=="host":
		await board275(guest==0)
		return
	if tower_client:
		if guest > 0:
			if not await tower_test(true):
				return
		else:
			if not await until(func(): return get_tree().get_nodes_in_group(&"community_lookouts").size() == 1, 75):
				fail("host did not execute client's tower placement")
				return
			finish_lookout(get_tree().get_nodes_in_group(&"community_lookouts")[0])
			print("TOWER PASS host executed client placement")
	elif OS.has_environment("DEFI_TOWER_TEST"):
		if guest == 0:
			if not await tower_test():
				return
		elif not await until(func(): return get_tree().get_nodes_in_group(&"community_lookouts").size() == 1 and get_tree().get_nodes_in_group(&"community_lookouts")[0].get("built"), 25):
			fail("guest did not receive completed tower")
			return
		else:
			print("TOWER PASS guest received completed tower")
	if guest>0:
		FileAccess.open(dir.path_join("observer-ok"),FileAccess.WRITE).store_string("ok")
	else:
		if guests>0 and not await until(func():return FileAccess.file_exists(dir.path_join("observer-ok")),60):fail("observer did not finish");return
	print("FIELD276 PASS")
	get_tree().quit()

func field281() -> void:
	var state: RefCounted = lobby.get("_lobby")
	var session: Node = net.get("session")
	var v282 := OS.get_environment("DEFI_COOP_VERSION") in ["2.82", "2.83"]
	if guests == 0:
		lobby.get("_port").value = port
		lobby.get("_grace").value = 0
		lobby.get("_supply").value = 9000
		lobby.call("_host")
		state.call("set_slot", 1, 1)
		state.call("set_slot", 2, 1)
		lobby.call("_toggle_ready")
		await lobby.call("_start")
		if await construction281():
			print("FIELD281 PASS")
			get_tree().quit()
		return
	if guest == 0:
		lobby.get("_port").value = port
		lobby.get("_grace").value = 0
		lobby.get("_supply").value = 9000
		session.set("host_versus", true)
		lobby.call("_host")
		if bool(session.get("host_versus")):
			fail("rehost retained stale one-against-one flag")
			return
		if v282 and (int(state.get("mode")) != 0 or (state.get("slots") as PackedByteArray).slice(0, 4) != PackedByteArray([0, 0, 0, 0])):
			fail("new room did not start with three empty 2v2 seats")
			return
		# Challenge the protocol guard even if the stock menu changes the flag.
		session.set("host_versus", true)
		# Enter as observers so connection order cannot pre-assign either test seat.
		state.call("set_slot", 1, 1)
		state.call("set_slot", 2, 1)
		state.call("set_slot", 3, 1)
		FileAccess.open(dir.path_join("room"), FileAccess.WRITE).store_string("ok")
		if not await until(func(): return state.call("observer_count") == 2, 45):
			fail("guest observer seats")
			return
		lobby.get("_allow_observers").button_pressed = false
		if v282:
			state.call("set_slot", 3, 0)
		if not await until(func(): return state.get("players").size() == 3 and state.get("players").keys().all(func(id): return id == 1 or state.call("is_ready", id)), 95):
			fail("multiple guests could not enter recreated lobby")
			return
		lobby.call("_toggle_ready")
		var problem: String = lobby.call("_start_problem", lobby.call("_waiting_peers"))
		if not problem.is_empty():
			fail(problem)
			return
		await lobby.call("_start")
	else:
		if not await until(func(): return FileAccess.file_exists(dir.path_join("room")), 100):
			fail("waiting for room")
			return
		lobby.get("_address").text = "127.0.0.1:%d" % int(OS.get_environment("DEFI_COOP_RELAY"))
		lobby.call("_toggle_lobby")
		lobby.call("_join")
		if not await until(func(): return state.get("revision") > 0 and state.call("can_choose"), 35):
			fail("join failed")
			return
		var watch: int = state.get_script().get_script_constant_map().WATCH
		if not await until(func(): return not state.call("observers_allowed") and state.get("players")[state.call("local_peer")].seat == -1):
			fail("host did not clear guest spectator seat")
			return
		if lobby.get("_watch_button").visible:
			fail("disabled spectator seat is visible")
			return
		lobby.call("_choose_seat", watch)
		if not await until(func(): return state.call("can_choose")) or state.get("players")[state.call("local_peer")].seat != -1:
			fail("host accepted forbidden spectator seat")
			return
		lobby.call("_choose_seat", guest)
		if not await until(func(): return state.get("players")[state.call("local_peer")].seat == guest and state.call("can_choose")):
			fail("seat selection")
			return
		if not await until(func(): return state.call("occupant", 1) != 0 and state.call("occupant", 2) != 0):
			fail("both players could not take seats")
			return
		lobby.call("_toggle_ready")
	if not await until(func(): return int(session.get("stage")) == 4 and game.get("command") != null and game.get("tester_menu") == null, 160):
		fail("live")
		return
	if guest != 0:
		var command: Node = game.get("command")
		var join: RefCounted = lobby.get("_battle").get("_join_state")
		if not await until(func(): return join.get("seat_checked") and not (command.call("my_men") as Array).is_empty(), 35):
			fail("starting squad or camera ownership missing")
			return
		print("START281 PASS assigned infantry=", (command.call("my_men") as Array).size())
	var pings: CanvasLayer = lobby.get("_pings")
	var arena: Node = game.get("arena")
	var existing := func() -> bool: return is_instance_valid(arena) and arena.find_child("CommunityBattlePing*", false, false) != null
	if guest == 1:
		var local: Vector3 = game.call("_home", 0)
		pings.call("_submit", local)
	if guest < 2:
		if not await until(existing, 45):
			fail("ally did not receive tactical ping")
			return
		if v282 and not await until(func(): return is_instance_valid(pings.get("_map_overlay")) and not pings.get("_map_overlay").marks.is_empty(), 4.0):
			fail("tactical ping missing from the minimap")
			return
		if guest == 0:
			FileAccess.open(dir.path_join("ping-received"), FileAccess.WRITE).store_string("ok")
	else:
		if not await until(func(): return FileAccess.file_exists(dir.path_join("ping-received")), 45) or existing.call() or (v282 and is_instance_valid(pings.get("_map_overlay"))):
			fail("tactical ping leaked to the opposing team")
			return
	print("ROOM281 PASS seat=", guest, " side=", session.get("my_team"))
	FileAccess.open(dir.path_join("room-ok-%d" % guest), FileAccess.WRITE).store_string("ok")
	if guest != 0:
		if not await until(func(): return FileAccess.file_exists(dir.path_join("field-ok")), 80):
			fail("host field check")
			return
	else:
		if not await until(func(): return FileAccess.file_exists(dir.path_join("room-ok-1")) and FileAccess.file_exists(dir.path_join("room-ok-2")), 20):
			fail("guest checks")
			return
		if not await construction281():
			return
		FileAccess.open(dir.path_join("field-ok"), FileAccess.WRITE).store_string("ok")
	print("FIELD281 PASS")
	get_tree().quit()


func verify_terrain_rules_net(hosting: bool) -> void:
	var version := OS.get_environment("DEFI_COOP_VERSION")
	if version == "2.89":
		var lobby_constants: Dictionary = lobby.get_script().get_script_constant_map()
		var state_constants: Dictionary = lobby.get("_lobby").get_script().get_script_constant_map()
		if lobby_constants.ROOM_BUILD != "2.89-map3" or state_constants.PREFIX != "DEFI_LOBBY_289_MAP3:":
			fail("v2.89 room version")
			return
	var arena: Node = game.get("arena")
	if absf(float(arena.get("half")) * 2.0 - 1400.0) > 3.0:
		fail("network snow map width")
		return
	if hosting:
		if not await until(func(): return FileAccess.file_exists(dir.path_join("terrain-client")), 50):
			fail("guest did not reach snow map")
			return
	else:
		FileAccess.open(dir.path_join("terrain-client"), FileAccess.WRITE).store_string("ok")
	print("TERRAIN288 NETWORK PASS host=", hosting)
	get_tree().quit()


func verify_city_network(hosting: bool) -> void:
	var supply: SupplyNet = game.get("supply")
	var command: Node = game.get("command")
	var meet := func(): return is_instance_valid(command) and not (command.call("my_men") as Array).is_empty()
	if String(game.get("cfg").get("mapgen")) != "DEFI_CENTRAL_CITY_XL" or not is_instance_valid(supply) \
			or supply.points.points.size() != 5 or not await until(meet, 25):
		fail("Central City did not start with five points and human seats")
		return
	if hosting:
		Engine.time_scale = 2.0
		if not await until(func(): return float(game.get("sim_time")) > 110.0, 100):
			fail("Central City host stalled")
			return
		FileAccess.open(dir.path_join("city-host"), FileAccess.WRITE).store_string("ok")
		if not await until(func(): return FileAccess.file_exists(dir.path_join("city-client")), 25):
			fail("Central City client did not stay live")
			return
	else:
		if not await until(func(): return FileAccess.file_exists(dir.path_join("city-host")), 115) or not meet.call():
			fail("Central City client timed out or lost its units")
			return
		FileAccess.open(dir.path_join("city-client"), FileAccess.WRITE).store_string("ok")
	print("MAP288 CITY NETWORK PASS host=", hosting, " time=", game.get("sim_time"))
	get_tree().quit()


func allied_economy() -> void:
	var scenario := OS.get_environment("DEFI_ALLIED_ECON")
	var ordered_opening := scenario == "open284" or OS.has_environment("DEFI_OPENING283")
	seed(283)
	lobby.get("_port").value = port
	if scenario in ["doctrine","open284","field284","factory284","china284"]:
		lobby.get("_supply").value = 5200
		lobby.get("_tickets").value = 1200
	lobby.call("_host")
	var state: RefCounted = lobby.get("_lobby")
	if scenario in ["twin285","corridor285","lookout285","twin288","twinxl288","city288","cityxl288"]:
		var picker: OptionButton = lobby.get("_map_picker")
		print("MAP285 choices=",range(picker.item_count).map(func(i:int):return picker.get_item_text(i)))
		var mapid := 7 if scenario.begins_with("twin") else (1 if scenario.begins_with("city") else 6)
		if scenario!="lookout285":
			var row := picker.get_item_index(mapid)
			if row<0:
				fail("custom map unavailable")
				return
			picker.select(row)
			lobby.call("_map_selected",row)
			var sizes: OptionButton = lobby.get("_map_size")
			if sizes.item_count != (1 if mapid == 6 else 2):
				if mapid != 7 or sizes.item_count != 3:
					fail("custom map size")
					return
			if scenario in ["twin285", "twinxl288", "cityxl288"]:
				sizes.select(2 if mapid == 7 else 1)
			elif scenario == "twin288":
				sizes.select(1)
			if scenario.begins_with("city"):
				var mounted := load("res://scripts/world/defilade_central_city.gd") as Script
				mounted.set("_corridor_half_z", 254.0)
	if scenario.begins_with("terrain-"):
		var cases := {"terrain-twin1":[7,0,1180.0], "terrain-twin2":[7,1,1582.4], "terrain-twin3":[7,2,2237.6],
			"terrain-desert1":[8,0,900.0], "terrain-desert2":[8,1,1400.0], "terrain-snow1":[9,0,900.0], "terrain-snow2":[9,1,1400.0]}
		var test_case: Array = cases[scenario]
		var pick: OptionButton = lobby.get("_map_picker")
		pick.select(pick.get_item_index(test_case[0]))
		lobby.call("_map_selected", pick.selected)
		lobby.get("_map_size").select(test_case[1])
		set_meta("terrain_case", test_case)
	if scenario == "seatunits288":
		lobby.get("_seat_ai_units")[2].select(1)
		lobby.get("_side_income")[0].value = 150
		lobby.get("_side_income")[1].value = 50
	for seat in [1, 2, 3]:
		state.call("set_slot", seat, 1)
	var ai_mode := int(scenario != "original")
	if scenario in ["china","china284","plz288"]:
		lobby.call("_choose_faction", 2, 0)
	if scenario == "balance286":
		lobby.call("_choose_faction", 2, 2)
	lobby.get("_seat_commanders")[1].select(ai_mode)
	if scenario in ["pure","open284"]:
		lobby.call("_choose_seat", -2)
		lobby.get("_seat_commanders")[0].select(ai_mode)
	lobby.call("_setup_changed")
	lobby.call("_toggle_ready")
	var peers: Array[int] = lobby.call("_waiting_peers")
	var problem: String = lobby.call("_start_problem", peers)
	if not problem.is_empty():
		fail(problem)
		return
	var nominal: int = int(lobby.get("_supply").value)
	var grace: int = int(lobby.get("_grace").value * 60.0)
	await lobby.call("_start")
	var supply: SupplyNet = game.get("supply")
	var session: Node = net.get("session")
	if not is_instance_valid(supply) or int(session.get("stage")) != 4:
		fail("economy game start")
		return
	var c: Node = game.get("rts_commander")
	var battle: Node = lobby.get("_battle")
	if scenario.begins_with("terrain-"):
		var test_case: Array = get_meta("terrain_case")
		var arena: Node = game.get("arena")
		var width := float(arena.get("half")) * 2.0
		var gen := load("res://scripts/world/map_gen.gd") as Script
		var rivers: int = gen.get("_courses").size()
		var flags := supply.points.points.size()
		print("TERRAIN288 ", scenario, " width=", width, " rivers=", rivers, " flags=", flags, " code=", game.get("cfg").get("mapgen"))
		if absf(width - float(test_case[2])) > 3.0 or rivers != (2 if int(test_case[0]) == 7 else 0) or flags < 3:
			fail("incorrect generated terrain " + scenario)
			return
		print("TERRAIN288 PASS ", scenario)
		get_tree().quit()
		return
	if scenario == "seatunits288":
		var mask: Dictionary = game.get("cfg").get_meta("community_infantry_only", {})
		SupplyNet.ordering_force = 0
		var blocked := not bool(c.call("_unit_allowed", 1, Facility.Kind.FACTORY, Vehicle.Kind.BMP))
		var air_blocked := not bool(battle.call("_ai_production_allowed", game, 1, Facility.Kind.HELIPAD, Vehicle.Kind.HIND))
		var logistics := bool(battle.call("_ai_production_allowed", game, 1, Facility.Kind.FACTORY, Vehicle.Kind.EXCAVATOR))
		SupplyNet.ordering_force = 1
		var other := bool(battle.call("_ai_production_allowed", game, 1, Facility.Kind.FACTORY, Vehicle.Kind.BMP))
		SupplyNet.ordering_force = -1
		var income := []
		battle.call("set_economy", 100, 0)
		for team in 2:
			for base: Fob in supply.fobs:
				if base.team == team:
					income.append(float(battle.call("_limit_delivery", base, 60.0, 0.0)))
					break
		print("TERRAIN288 SEATS ", [mask, blocked, air_blocked, logistics, other, income])
		if mask.get(1, 0) != 1 or not (blocked and air_blocked and logistics and other) or income != [90.0, 30.0]:
			fail("per-seat production rule")
			return
		get_tree().quit()
		return
	if scenario == "towerclimb288":
		if not await tower_climb():
			return
		get_tree().quit()
		return
	if scenario == "summon288":
		var trainer := get_tree().root.find_child("Mod*_ai_grace", false, false)
		var rein: RefCounted = trainer.get("_reinforcements")
		var target: OptionButton = trainer.get("_summon_side")
		if target.selected != 0 or target.item_count != 2:
			fail("summon side choices")
			return
		for enemy: bool in [false, true]:
			var soldier_error := String(rein.call("summon", game, false, 2, enemy))
			var armor_error := String(rein.call("summon", game, true, Vehicle.Kind.T90, enemy))
			if not soldier_error.is_empty() or not armor_error.is_empty():
				fail("summon delivery " + soldier_error + " / " + armor_error)
				return
			var group: Squad = game.get("squads").back()
			var hull: Vehicle = game.get("vehicles").back()
			var side := int(enemy)
			if group.team != side or hull.team != side or group.player == enemy or hull.player == enemy:
				fail("summon owner mismatch")
				return
		print("TERRAIN288 SUMMON PASS")
		get_tree().quit()
		return
	if scenario in ["twin288", "twinxl288", "city288", "cityxl288"]:
		var arena: Node = game.get("arena")
		var gen := load("res://scripts/world/map_gen.gd") as Script
		var flags := supply.points.points.size()
		var map_code := String(game.get("cfg").get("mapgen"))
		print("MAP288 ",scenario," width=",float(arena.get("half"))*2.0," code=",map_code," rivers=",gen.get("_courses").size()," bridges=",arena.get("bridges").size()," flags=",flags)
		if scenario.begins_with("twin"):
			var expected_width := 2237.6 if scenario == "twinxl288" else 2237.6 / sqrt(2.0)
			if not map_code.begins_with("W3" if scenario == "twinxl288" else "W2") or gen.get("_courses").size() != 2 or arena.get("bridges").size() < 2 or flags < 3 \
					or absf(float(arena.get("half")) * 2.0 - expected_width) > 1.0:
				fail("Twin Rivers generation")
				return
		else:
			var mounted := load("res://scripts/world/defilade_central_city.gd") as Script
			if float(mounted.get("_corridor_half_z")) != 0.0 or flags != (5 if scenario == "cityxl288" else 3):
				fail("Central City left corridor settings active or misplaced capture points")
				return
			if OS.has_environment("DEFI_CITY_RENDER"):
				if DisplayServer.get_name() == "headless":
					fail("Central City renderer unavailable")
					return
				for zoom: float in [45.0, 170.0, 290.0, 72.0]:
					game.set("_cam_zoom", zoom)
					game.call("_apply_camera")
					await get_tree().create_timer(0.75).timeout
			Engine.time_scale = 3.0
			if not await until(func(): return float(game.get("sim_time")) > 105.0, 100):
				fail("Central City halted before 105 simulation seconds")
				return
		print("MAP288 PASS ",scenario)
		get_tree().quit()
		return
	if scenario in ["twin285","corridor285","lookout285"]:
		var gen := load("res://scripts/world/map_gen.gd") as Script
		print("MAP285 active=",game.get("cfg").mapgen," courses=",gen.get("_courses").size()," flags=",supply.points.points.size())
		if scenario=="twin285" and gen.get("_courses").size()<2:
			fail("twin rivers absent")
			return
		if not await tower_test():
			return
		get_tree().quit()
		return
	if scenario in ["factory284","china284"]:
		await factories284(battle, c, supply, scenario == "china284")
		return
	if scenario == "plz288":
		await check_plz_salvo(battle)
		return
	if OS.has_environment("DEFI_BOARD_UPDATE"):
		await check_boarding_update()
		return
	if scenario == "support287":
		await support287(supply)
		return
	if scenario == "balance286":
		await balance286(supply)
		return
	if scenario == "edge285":
		SupplyNet.ordering_force = 1
		supply.credit(0,6000,1)
		var ai: RefCounted = battle.get("_opening")
		var groups: Array[Node] = []
		var half_size := float(game.get("arena").half)
		for lane in [1,3]:
			var formed := false
			for flag in supply.points.points:
				var plan := {"flag":flag.at,"line_mode":true,"line_serial":lane}
				for retry in 5:
					plan.brush_retry = 0
					ai.call("_dig_arc",battle,game,supply,0,null,groups,plan)
					if int(plan.get("front_line",0))>0:
						var pos: Vector3 = plan.dug_at
						print("EDGE285 lane=",lane," edge_distance=",half_size-maxf(absf(pos.x),absf(pos.z))," stroke=",plan.front_line)
						formed = true
						break
				if formed:
					break
			if not formed:
				fail("edge placement")
				return
		SupplyNet.ordering_force = -1
		get_tree().quit()
		return
	if scenario == "hud285":
		var origin: Vector3 = game.call("_home",0)
		var h: Vehicle = game.call("spawn_helicopter",0,origin+Vector3(38,0,42),Vector3.INF,Vehicle.Kind.APACHE)
		var readout := load("res://scripts/ui/hull_readout.gd") as Script
		var rows: Array = readout.call("arms",h,readout.call("rearm",h))
		var vanilla: String = h.heli.label()
		var stock_words := str(rows)
		h.set_meta("china_type","z10ag")
		rows = readout.call("arms",h,readout.call("rearm",h))
		var labelled: String = h.heli.label()
		var ringmod := get_tree().root.find_child("Mod*_direct_range",false,false)
		var squad: Squad = game.call("_spawn_squad",0,game.get("squads").size(),origin+Vector3(20,0,18),[SoldierClass.Kind.ROCKET,SoldierClass.Kind.RIFLEMAN])
		var cl: Node = game.get("command")
		cl.get("selected_men").assign(squad.alive())
		ringmod.call("_update_rings",game,cl)
		var radii: Array = ringmod.get("_rings").values().map(func(n:Node):return n.get_meta("radius"))
		print("HUD285 stock=",vanilla," chinese=",labelled," AKD_panel=",str(rows).contains("AKD-10")," radii=",radii)
		if vanilla.contains("AKD-10") or stock_words.contains("AKD-10") or not labelled.contains("AKD-10") or not str(rows).contains("AKD-10") or not radii.has(CommandRows.hull_reach(false)) or not radii.has(CommandRows.hull_reach(true)):
			fail("labels or rings")
			return
		get_tree().quit()
		return
	if scenario == "lift285":
		await lift285(battle,c,supply)
		return
	if scenario == "field284":
		await field_raids284(battle, c, supply)
		return
	if scenario == "tactics":
		await opening_tactics(battle, c, supply)
		return
	var buys := {}
	supply.bought.connect(func(team: int, kind: String, facility: int, item: int, _cost: float):
		if team == 0 and kind == "unit":
			var key := "%d/%d" % [SupplyNet.ordering_force, facility]
			buys[key] = int(buys.get(key, 0)) + 1
			print("ECON BUY ", roundi(game.get("sim_time")), " ", key, " type=", item))
	var starts := {}
	for base: Fob in supply.fobs:
		if base.team == 0 and base.force >= 0:
			starts[base.force] = base.global_position
	print("ECON START ", scenario, " nominal=", nominal, " prep=", grace, " humans=", session.get("human_sides"), " AI=", session.get("ai_forces"), " funds=", supply.purses_of(0), " enemy_funds=", supply.purses_of(1))
	Engine.time_scale = 4.0 if ordered_opening else 3.0
	var deadline := Time.get_ticks_msec() + 175000
	var next := 10.0
	var peak_advance := 0.0
	var first_vehicle := -1.0
	var completed_openings := {}
	var splits := {}
	var reached := {}
	while Time.get_ticks_msec() < deadline and not game.get("match_over"):
		await get_tree().create_timer(2.0).timeout
		var now := float(game.get("sim_time"))
		if now < next:
			continue
		next += 20.0
		for team in 2:
			var buildings := []
			for shed: Facility in supply.facilities:
				if shed.team == team:
					buildings.append([shed.force, shed.kind, shed.built, shed.queued(), shed.supplied()])
			var opening := []
			if ordered_opening:
				var operations: RefCounted = battle.get("_opening")
				for seat in 2:
					var fobs: Array = supply.fobs.filter(func(f: Fob): return f.team == team and f.force == seat)
					var posts: Array = supply.posts.filter(func(f: Fob): return f.team == team and f.force == seat)
					var trucks := fobs.map(func(f: Fob): return [f.built, supply.lorries_of(f), f.has_meta("community_digger_fob")])
					var fed := posts.filter(func(f: Fob): return f.built and f.outpost != null and f.outpost.link != null and f.outpost.link.fed()).size()
					var phase := int(operations.call("phase_of", team, seat))
					var key := Vector2i(team, seat)
					if phase == 4 and trucks.size() >= 3 and trucks.all(func(info: Array): return info[0] and info[1] >= 1 + SupplyNet.extra_lorries()):
						if not completed_openings.has(key):
							completed_openings[key] = roundi(now)
					var has_factory := buildings.any(func(info: Array): return info[0] == seat and info[1] == Facility.Kind.FACTORY)
					if scenario == "open284":
						var state_plan: Dictionary = operations.get("_seats").get(key, {})
						if not state_plan.is_empty():
							var rush_id := int(state_plan.get("rush", 0))
							var rush := instance_from_id(rush_id) as Squad if is_instance_id_valid(rush_id) else null
							var detail := 0
							for section: Squad in battle.call("_seat_squads", game, team, seat):
								if section.has_meta("community_construction_detail"):
									detail = section.alive().size()
							if rush != null and rush.alive().size() == 6 and detail == 2:
								splits[key] = true
							var style := int(state_plan.style)
							if has_factory and phase >= 3 and trucks.size() >= 2 and trucks[1][0]:
								reached[style] = true
							if now < 12 or int(now) % 100 < 16:
								print("OPEN284 team=",team," seat=",seat," style=",style," flag=",state_plan.flag," split=",splits.has(key)," phase=",phase," motor=",state_plan.unlocked," bases=",trucks.size()," arc=",state_plan.get("arc_done",0)," cards=",state_plan.cards," posts=",fed," ring=",state_plan.get("ring",0)," front_lines=",state_plan.get("front_line",0)," lane=",state_plan.get("line_serial",0)," lifts=",state_plan.get("lifts_started",0)," silent=",state_plan.get("rush_silent",false)," post_buy=",posts.map(func(f:Fob): return f.get_meta("community_post_recruits",0)))
					elif has_factory and phase < 4:
						fail("factory started before the motorized phase for %s" % key)
						return
					opening.append([phase, trucks, fed])
			var hulls := {}
			for hull: Vehicle in game.get("vehicles"):
				if is_instance_valid(hull) and not hull.dead and hull.team == team and not hull.is_logistics():
					var key := "%d/%d" % [hull.force, hull.kind]
					hulls[key] = int(hulls.get(key, 0)) + 1
					if team == 0 and hull.force == 1 and first_vehicle < 0.0:
						first_vehicle = now
			var march := 0.0
			if team == 0 and starts.has(1):
				for sq: Node in battle.call("_seat_squads", game, 0, 1):
					march = maxf(march, (sq.call("centre") as Vector3).distance_to(starts[1]))
				peak_advance = maxf(peak_advance, march)
			print("ECON T", int(now), " side=", team, " funds=", supply.purses_of(team), " facilities=", buildings, " hulls=", hulls, " advance=", roundi(march), " plans=", c.get("_plan").size(), " opening=", opening)
		if now >= (610.0 if ordered_opening else 290.0) + grace:
			break
	print("ECON DONE ", scenario, " buys=", buys, " peak_m=", roundi(peak_advance), " first_vehicle_sample_s=", roundi(first_vehicle))
	if scenario == "open284":
		print("OPEN284 DONE split=", splits, " styles_mature=", reached)
		if splits.size() != 4 or reached.size() != 3:
			fail("opening split failed")
			return
	elif ordered_opening:
		print("ECON OPENINGS ", completed_openings)
		if not (completed_openings.has(Vector2i(0, 1)) and completed_openings.has(Vector2i(1, 0)) and completed_openings.has(Vector2i(1, 1))):
			fail("not all three AI seats reached three supplied bases in the default-map fixture")
			return
	if OS.get_environment("DEFI_COOP_VERSION") == "2.83" and not ordered_opening and (peak_advance < 120.0 or first_vehicle < 0.0 or first_vehicle > 250.0 + grace):
		fail("allied AI did not deploy in the normal economy fixture")
		return
	get_tree().quit()


func factories284(battle: Node, commander: Node, supply: SupplyNet, china: bool) -> void:
	var orders := {}
	var saw := {}
	var parallel := false
	for team in (1 if china else 2):
		var force := 1 if team == 0 else 0
		var homes: Array[Node3D] = []
		for f: Fob in supply.fobs:
			if f.team == team and f.force == force:
				homes.append(f)
		SupplyNet.ordering_force = force
		supply.credit(team, 20000.0, force)
		supply.credit_men(team, 300, force)
		var facilities: Array[Node3D] = []
		for kind: int in [Facility.Kind.RESEARCH, Facility.Kind.FACTORY, Facility.Kind.FACTORY]:
			var shed: Node3D = battle.call("_place_shed", game, supply, commander, homes, team, kind)
			if shed == null:
				fail("fixture could not place facility")
				return
			shed.set("force", force)
			shed.set("built", true)
			if kind == Facility.Kind.FACTORY:
				facilities.append(shed)
		var kinds: Array[int] = [Vehicle.Kind.SAM]
		for i in 2:
			var cycle := 2 if i == 0 else 6
			battle.get("_vehicle_cycle")[Vector2i(team,force)] = cycle
			battle.call("_train_allied", game,supply,commander,team,force,homes[0],null,facilities[i],4,36,3,1,3,2,false,kinds,3,false)
		parallel = facilities.all(func(f: Facility): return f.queued() > 0)
		for shed: Facility in facilities:
			orders[Vector2i(team, shed.get_instance_id())] = shed.queue.duplicate()
		if china:
			battle.call("_train_allied", game,supply,commander,team,force,homes[0],null,facilities[0],4,36,3,1,3,2,false,kinds,3,false)
		SupplyNet.ordering_force = -1
	Engine.time_scale = 5.0
	var deadline := Time.get_ticks_msec() + 115000
	while Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(2.0).timeout
		for v: Vehicle in game.get("vehicles"):
			if not is_instance_valid(v) or v.dead:
				continue
			if v.variant == 12075:
				saw["BMPT"] = true
			elif v.team == 0 and v.kind == Vehicle.Kind.BRADLEY:
				saw["Bradley"] = true
			if v.has_meta("china_type"):
				saw[str(v.get_meta("china_type"))] = true
		if (china and saw.has("zbl08ag") and saw.has("ztz20")) or (not china and saw.has("Bradley") and saw.has("BMPT")):
			break
	print("FACTORY284 parallel=",parallel," queued=",orders," actual=",saw)
	if not parallel or (china and not (saw.has("zbl08ag") and saw.has("ztz20"))) or (not china and not (saw.has("Bradley") and saw.has("BMPT"))):
		fail("factory output")
		return
	get_tree().quit()


func lift285(battle: Node, commander: Node, supply: SupplyNet) -> void:
	var ai: RefCounted = battle.get("_opening")
	battle.set_physics_process(false)
	commander.set_physics_process(false)
	Engine.time_scale = 4.0
	for team in 2:
		var seat := 1 if team == 0 else 0
		var home: Vector3 = game.call("_home",team)
		var inward: Vector3 = game.call("inward_of",team)
		var at := home + inward * 45.0
		var car: Vehicle = game.call("spawn_rts_vehicle",team,at,Vehicle.Kind.MAXXPRO if team==0 else Vehicle.Kind.KOZAK)
		car.force = seat
		car.player = false
		var squad: Squad = game.call("_spawn_squad",team,game.get("squads").size(),at+inward*4.0,[SoldierClass.Kind.ROCKET,SoldierClass.Kind.RIFLEMAN])
		for brain: SoldierBrain in squad.alive():
			brain.body.force = seat
		var squads: Array[Node] = [squad]
		var contacts: Array[Dictionary] = []
		var plan := {"flag":at+inward*85.0}
		var now := float(game.get("sim_time"))
		ai.call("_dispatch_lifts",battle,game,commander,team,seat,squads,contacts,plan,now)
		if plan.lifts.is_empty():
			fail("lift did not start for side %d" % team)
			return
		var state: Dictionary = plan.lifts.values()[0]
		var v: Vehicle = state.raid.carrier
		if not await until(func(): return v.bay.aboard() >= 2, 20):
			fail("lift boarding")
			return
		var from := v.global_position
		var id := v.get_instance_id()
		var deadline := Time.get_ticks_msec()+110000
		while plan.lifts.has(id) and Time.get_ticks_msec()<deadline:
			await get_tree().create_timer(1.0).timeout
			ai.call("_dispatch_lifts",battle,game,commander,team,seat,squads,contacts,plan,float(game.get("sim_time")))
		print("LIFT285 team=",team," moved=",from.distance_to(v.global_position)," aboard=",v.bay.aboard()," delivered=",v.has_meta("community_first_lift"))
		if not v.has_meta("community_first_lift") or v.bay.aboard()>0:
			fail("lift failed to deliver")
			return
	get_tree().quit()


func field_raids284(battle: Node, commander: Node, supply: SupplyNet) -> void:
	var ai: RefCounted = battle.get("_opening")
	var bases: Array[Node3D] = []
	var enemy_home: Fob
	for f: Fob in supply.fobs:
		if f.team == 0 and f.force == 1: bases.append(f)
		if f.team == 1: enemy_home = f
	var team := 0
	var all_hit := true
	var empty: Array[Node] = []
	var anchors: Array[Node3D] = [enemy_home]
	SupplyNet.ordering_force = enemy_home.force
	supply.credit(1, 2500, enemy_home.force)
	var target: Facility = battle.call("_place_shed", game, supply, commander, anchors, 1, Facility.Kind.FACTORY)
	SupplyNet.ordering_force = -1
	if target == null:
		fail("target factory missing")
		return
	target.global_position = bases[0].global_position + (game.call("inward_of", 0) as Vector3) * 120.0
	target.on_cell_built(target.site_cell)
	target.hp = 10000.0 # Shared fixture for three raids and one flight.
	var reports: Array[Dictionary] = [{"unit":target,"pos":target.global_position,"armour":false,"weight":3.5}]
	ai.call("update",battle,game,supply,commander,team,1,bases,null,null,empty,reports)
	var plan: Dictionary = ai.get("_seats")[Vector2i(0,1)]
	var home: Vector3 = bases[0].global_position
	var inward: Vector3 = game.call("inward_of", team)
	var side := inward.cross(Vector3.UP)
	battle.set_physics_process(false)
	commander.set_physics_process(false)
	Engine.time_scale = 4.0
	for style in 3:
		var at := home + inward * 54.0 + side * (25.0 * style)
		var car: Vehicle = game.call("spawn_rts_vehicle",team,at,Vehicle.Kind.MAXXPRO)
		car.force = 1
		car.player = false
		var squad: Squad = game.call("_spawn_squad",team,game.get("squads").size(),at + side * 4.0,[SoldierClass.Kind.ROCKET, SoldierClass.Kind.RIFLEMAN])
		var guard: Squad = game.call("_spawn_squad",team,game.get("squads").size(),at + inward * 15.0,[SoldierClass.Kind.RIFLEMAN])
		var pool: Array = [squad,guard]
		plan.rng = style - int(plan.get("raid_count",0))
		battle.get("_team_contacts")[0] = reports
		ai.call("_start_raid",battle,game,commander,team,1,pool,plan,float(game.get("sim_time")))
		if not plan.has("raid"):
			fail("raid order missing for route %d" % style)
			return
		var trip: Dictionary = plan.raid
		var before_hp := target.hp
		var transport: Vehicle = trip.carrier
		if not await until(func(): return transport.bay.inside.size() + transport.bay.on_top.size() >= int(trip.boarded), 15):
			fail("raid failed to board")
			return
		for leg: Vector3 in trip.route:
			transport.global_position = leg + side * 39.0
			await get_tree().physics_frame
			await get_tree().physics_frame
			ai.call("_continue_raid",battle,game,commander,plan,reports,float(game.get("sim_time")) + 18.0)
		var dismount_deadline := Time.get_ticks_msec() + 8000
		while plan.has("raid") and Time.get_ticks_msec() < dismount_deadline:
			await get_tree().physics_frame
			ai.call("_continue_raid",battle,game,commander,plan,reports,float(game.get("sim_time")) + 18.0)
		print("RAID284 route=",trip.style," waypoints=",trip.route.size()," riders_after=",transport.bay.aboard()," attack=",commander.get("_plan").has(squad.get_instance_id())," clear=",not transport.has_meta("community_planned_drive"))
		if transport.bay.aboard() != 0 or transport.has_meta("community_planned_drive") or not commander.get("_plan").has(squad.get_instance_id()):
			fail("raid failed to dismount")
			return
		var focus: Variant = ai.call("_attack_target",target,squad.team)
		print("RAID284 fixture target=",target.global_position," hp=",before_hp," prey=",trip.prey.get_ref()==target if trip.prey != null else false," focus=",focus != null," men=",squad.alive().map(func(m: SoldierBrain): return [m.body.global_position.distance_to(target.global_position),m.body.has_rocket()]))
		var hit := await until(func(): return not is_instance_valid(target) or target.hp < before_hp, 12.0)
		all_hit = all_hit and hit
		print("RAID284 target_damage_observed=",hit," hp_after=",target.hp," rockets=",squad.alive().map(func(m: SoldierBrain): return m.body.rockets))
	var heli: Vehicle = game.call("spawn_helicopter", team, home + side * 60.0, Vector3.INF, Vehicle.Kind.APACHE)
	heli.force = 1
	heli.player = false
	heli.heli.pad = heli.global_position
	ai.call("_air_sortie",battle,game,commander,0,1,plan,reports,400.0)
	if not plan.has("flight") or not await until(func(): return heli.heli.airborne(), 20):
		fail("gunship failed to take off")
		return
	var trip: Dictionary = plan.flight
	heli.global_position = trip.via
	ai.call("_air_sortie",battle,game,commander,0,1,plan,reports,410.0)
	if int(trip.leg) != 1:
		fail("gunship attack refused")
		return
	heli.hp = heli.max_hp() * 0.4
	ai.call("_air_sortie",battle,game,commander,0,1,plan,reports,415.0)
	ai.call("_air_sortie",battle,game,commander,0,1,plan,reports,416.0)
	print("AIR284 attack_and_return leg=",trip.leg," orders=",heli.heli.has_orders())
	var landed := await until(func(): return not heli.heli.airborne(), 40.0)
	print("AIR284 landed=", landed, " pad_distance=",heli.global_position.distance_to(trip.pad))
	if int(trip.leg) != 3 or not landed or not all_hit:
		fail("gunship recovery failed")
		return
	get_tree().quit()


func opening_tactics(battle: Node, commander: Node, supply: SupplyNet) -> void:
	var operations: RefCounted = battle.get("_opening")
	var inward: Vector3 = game.call("inward_of", 0)
	var lateral := inward.cross(Vector3.UP)
	var home: Vector3 = game.call("_home", 0)
	for team in 2:
		var seat := 1 if team == 0 else 0
		if team == 1:
			inward = game.call("inward_of", 1)
			lateral = inward.cross(Vector3.UP)
			home = game.call("_home", 1)
		var bases: Array[Node3D] = []
		for base: Fob in supply.fobs:
			if base.team == team and base.force == seat:
				bases.append(base)
		var squads: Array[Node] = []
		var contacts: Array[Dictionary] = []
		SupplyNet.ordering_force = seat
		operations.call("update", battle, game, supply, commander, team, seat, bases, null, null, squads, contacts)
		SupplyNet.ordering_force = -1
		var at := home + inward * 32.0 + lateral * 24.0
		var carrier: Vehicle = game.call("spawn_rts_vehicle", team, at, Vehicle.Kind.BMP)
		if not is_instance_valid(carrier) or carrier.bay == null:
			fail("missing test transport")
			return
		carrier.force = seat
		carrier.player = false
		var raid: Squad = game.call("_spawn_squad", team, game.get("squads").size(), at + lateral * 5.0, [SoldierClass.Kind.ROCKET])
		var escort: Squad = game.call("_spawn_squad", team, game.get("squads").size(), at + inward * 20.0, [SoldierClass.Kind.RIFLEMAN])
		var free: Array = [raid, escort]
		var first: Vehicle = game.call("spawn_rts_vehicle", team, at - lateral * 16.0, Vehicle.Kind.T90)
		var second: Vehicle = game.call("spawn_rts_vehicle", team, at - lateral * 26.0, Vehicle.Kind.T90)
		for tank: Vehicle in [first, second]:
			if not is_instance_valid(tank):
				fail("missing test tank")
				return
			tank.force = seat
			tank.player = false
		game.set("sim_time", 500.0)
		SupplyNet.ordering_force = seat
		operations.call("plan_attacks", battle, commander, team, seat, free)
		SupplyNet.ordering_force = -1
		var boarded: bool = carrier.get_meta("community_planned_drive", "") == "raid" and raid.has_meta("community_raid_until")
		var pushing: bool = first.get_meta("community_planned_drive", "") == "push" and second.get_meta("community_planned_drive", "") == "push"
		var following: bool = not free.has(escort) and commander.get("_plan").has(escort.get_instance_id())
		print("DOCTRINE team=", team, " boarding_order=", boarded, " tank_pair=", pushing, " escort_plan=", following)
		if not (boarded and pushing and following):
			fail("AI tactical orders for team %d" % team)
			return
	print("DOCTRINE PASS")
	get_tree().quit()


func allied282(improved: bool) -> void:
	seed(282)
	lobby.get("_port").value = port
	lobby.get("_grace").value = 0
	lobby.get("_supply").value = 9000
	lobby.call("_host")
	var state: RefCounted = lobby.get("_lobby")
	for seat in [1, 2, 3]:
		state.call("set_slot", seat, 1)
	lobby.get("_seat_commanders")[1].select(int(improved))
	lobby.call("_setup_changed")
	lobby.call("_toggle_ready")
	await lobby.call("_start")
	var session: Node = net.get("session")
	if not await until(func(): return int(session.get("stage")) == 4 and game.get("tester_menu") == null, 40):
		fail("allied AI match did not start")
		return
	var c: Node = game.get("rts_commander")
	var supply: SupplyNet = game.get("supply")
	var battle: Node = lobby.get("_battle")
	if not c.call("runs", 0) or game.get("cfg").get_meta("community_mixed_ai", {}).get(0, []) != PackedInt32Array([1]):
		fail("original commander wasn't scheduled for the AI seat of a mixed side")
		return
	var human_strikes := supply.strikes_ready(0)
	SupplyNet.ordering_force = 1
	supply.stock_strike(0)
	var scoped_strike := supply.strikes_ready(0) == 1 and supply.take_strike(0) and supply.strikes_ready(0) == 0
	SupplyNet.ordering_force = -1
	if not scoped_strike or supply.strikes_ready(0) != human_strikes:
		fail("AI bomber stock changed the human team's stock")
		return
	var started: Array[Node] = battle.call("_seat_squads", game, 0, 1)
	var human: Array[Node] = battle.call("_seat_squads", game, 0, 0)
	var human_ids := []
	for sq: Node in human:
		human_ids.append(sq.get_instance_id())
	var bought := {}
	supply.bought.connect(func(team: int, kind: String, facility: int, unit: int, _cost: float):
		if team == 0 and kind == "unit" and SupplyNet.ordering_force == 1:
			bought[facility] = int(bought.get(facility, 0)) + 1)
	var base: Node3D
	for f: Node3D in supply.fobs:
		if f.get("team") == 0 and f.get("force") == 1:
			base = f
			break
	if base == null or started.is_empty():
		fail("AI seat did not receive the starting force")
		return
	var home := base.global_position
	var inward: Vector3 = game.call("inward_of", 0)
	var cross := Vector3(-inward.z, 0.0, inward.x)
	var gun: Vehicle = game.call("spawn_rts_vehicle", 0, home + cross * 44.0, Vehicle.Kind.ARTILLERY)
	var target: Vehicle = game.call("spawn_rts_vehicle", 1, home + cross * 44.0 + inward * 155.0, Vehicle.Kind.T72)
	gun.force = 1
	gun.player = false
	target.player = true
	base.call("deliver", 10.0)
	var peak := 0.0
	var native_planned := false
	var plants := {}
	var units := {}
	var shots := 0
	var end := Time.get_ticks_msec() + 128000
	Engine.time_scale = 2.0
	while Time.get_ticks_msec() < end:
		await get_tree().create_timer(2.0).timeout
		if is_instance_valid(target) and not target.dead:
			var picture: Object = c.call("_pic", 0)
			picture.call("note_hull_report", target)
		if is_instance_valid(gun) and is_instance_valid(gun.launcher):
			shots = maxi(shots, int(gun.launcher.get("fired")))
		var plan: Dictionary = c.get("_plan")
		for id: int in human_ids:
			if plan.has(id):
				fail("the allied commander assigned a human player's squad")
				return
		for sq: Node in battle.call("_seat_squads", game, 0, 1):
			native_planned = native_planned or plan.has(sq.get_instance_id())
			peak = maxf(peak, ((sq.call("centre") as Vector3) - home).dot(inward))
		for shed: Node in supply.facilities:
			if shed.get("team") == 0 and shed.get("force") == 1 and shed.get("built"):
				plants[int(shed.get("kind"))] = true
		for v: Vehicle in game.get("vehicles"):
			if is_instance_valid(v) and v != gun and v.team == 0 and v.force == 1 and not v.dead and not v.is_logistics():
				units[int(v.kind)] = true
		if native_planned and peak >= 50.0 and bought.has(Facility.Kind.BARRACKS) and bought.has(Facility.Kind.FACTORY) and units.size() >= 2 and shots > 0:
			break
	var sector: bool = battle.get("_operations").get("sectors").has(Vector2i(0, 1))
	print("ALLIED282 ", "improved" if improved else "original", " native_plan=", native_planned, " peak_m=", roundi(peak), " buys=", bought, " buildings=", plants.keys(), " hull_kinds=", units.keys(), " sectors=", sector, " controlled_battery_shots=", shots)
	if not native_planned or peak < 35.0 or not bought.has(Facility.Kind.BARRACKS) or not bought.has(Facility.Kind.FACTORY) or units.size() < 2 or sector != improved:
		fail("mixed-seat combat and production did not meet regression targets")
		return
	print("ALLIED282 PASS")
	get_tree().quit()


func construction281() -> bool:
	var supply: SupplyNet = game.get("supply")
	var command: Node = game.get("command")
	var base: Fob
	for f: Fob in supply.fobs:
		if f.team == 0 and f.force <= 0:
			base = f
			break
	if base == null or DiggerBook.buy(supply, 0, base) != base:
		fail("FOB excavator order")
		return false
	var total: int = game.get("vehicles").size()
	base.digger_train_t = base.ammo_train_cycle()
	DiggerBook.tick(supply)
	var vehicles: Array = game.get("vehicles")
	if vehicles.size() != total + 1 or not vehicles.back().is_digger() or base.digger_train_t >= 0.0 or supply._digger_paid.has(base.get_instance_id()):
		fail("FOB excavator delivery")
		return false
	var digger: Vehicle = vehicles.back()
	var purse := float(supply.balance(0))
	if DiggerBook.buy(supply, 0, base) != base:
		fail("second FOB excavator order")
		return false
	var bounds: Node = game.get("arena")
	var half := float(bounds.get("half"))
	bounds.set("half", 0.0)
	base.digger_train_t = base.ammo_train_cycle()
	DiggerBook.tick(supply)
	bounds.set("half", half)
	if vehicles.size() != total + 1 or not is_equal_approx(float(supply.balance(0)), purse) or supply._digger_paid.has(base.get_instance_id()):
		fail("blocked excavator delivery did not refund")
		return false
	var here := Vector3.INF
	for x in range(-320, 321, 40):
		for z in range(-320, 321, 40):
			var at := Vector3(x, 0.0, z)
			if supply.placement_error(at, 0, true).is_empty():
				here = at
				break
		if here.is_finite():
			break
	if not here.is_finite():
		fail("no FOB rebuild test area")
		return false
	digger.global_position = here + Vector3(16.0, 0.0, 0.0)
	var forward := supply.build_fob(here, 0, true)
	if not is_instance_valid(forward):
		fail("initial forward base")
		return false
	var trench: TrenchNet = game.get("trench")
	var speed := float(trench.works[forward.site_cell].meta.speed)
	forward.call("_raise")
	var connected: Outpost
	for radius: float in [35.0, 45.0, 60.0, 80.0]:
		for step in 12:
			var along := Vector3.FORWARD.rotated(Vector3.UP, step * TAU / 12.0)
			var at := here + along * radius
			if not supply.outpost_error(at, 0).is_empty():
				continue
			var post := supply.build_outpost(at, 0, Vector2(along.x, along.z), forward)
			if post != null and post.outpost != null and post.outpost.link != null and post.outpost.link.to == forward:
				connected = post.outpost
				break
		if connected != null:
			break
	if connected == null:
		fail("could not attach a test outpost")
		return false
	await get_tree().process_frame
	await get_tree().process_frame
	supply.on_fob_lost(forward)
	await get_tree().process_frame
	command.call("_sidebar_chose", CommandLayer.Tool.FOB)
	var no_worker := String(command.call("_area_error", here, 0.0, -1))
	command.set("selected_vehicles", [digger])
	var can_rebuild := String(command.call("_area_error", here, 0.0, -1))
	if no_worker.is_empty() or not can_rebuild.is_empty():
		fail("FOB rebuild validation " + no_worker + " / " + can_rebuild)
		return false
	var before := float(supply.balance(0))
	var cost := float(supply.fob_price(0))
	command.set("net_mouse", [here + Vector3(2.0, 0, 0), Vector2i(-9999, -9999)])
	command.call("_commit")
	command.set("net_mouse", null)
	var rebuilt: Fob = supply.fobs.back()
	if not rebuilt.global_position.is_equal_approx(here) or absf(float(supply.balance(0)) + cost - before) > 1.0:
		fail("FOB rebuild placement or charge")
		return false
	if not is_equal_approx(float(trench.works[rebuilt.site_cell].meta.speed), speed * 0.5):
		fail("FOB rebuild work was not doubled")
		return false
	rebuilt.call("_raise")
	if connected.link == null or connected.link.to != rebuilt or not connected.link.fed():
		fail("old outpost did not reconnect")
		return false
	var hind: Vehicle = game.call("spawn_helicopter", 1, game.call("_home", 1), Vector3.FORWARD, Vehicle.Kind.HIND)
	if hind.heli == null or int(hind.heli.hellfires) != 4:
		fail("Russian helicopter did not receive four guided missiles")
		return false
	var armour := get_tree().root.find_child("Mod*_china_armor_preview", false, false)
	var china_script := load(armour.get_script().resource_path.get_base_dir().path_join("china_vehicle.gd")) as Script
	var prices: Dictionary = china_script.get_script_constant_map().CATALOG
	var launcher := load("res://scripts/vehicles/scud_launcher.gd").new() as Node
	var mock_hull := Vehicle.new()
	mock_hull.set_meta("china_type", "scud")
	launcher.set("veh", mock_hull)
	var crates := float(launcher.call("_rack_rearm_crates")) * int(launcher.call("_rearm_loads"))
	launcher.free()
	mock_hull.free()
	var aa := get_tree().root.find_child("Mod*_aa_scud_intercept", false, false)
	var odds: Dictionary = aa.get_script().get_script_constant_map()
	var v282 := OS.get_environment("DEFI_COOP_VERSION") in ["2.82", "2.83"]
	var df_price := 1920 if v282 else 1820
	var flak_price := 446.0 if v282 else 353.0 * 1.25
	if not is_equal_approx(crates, 4.0) or int(prices.scud.price) != df_price or not is_equal_approx(float(prices.pgz09ag.price), flak_price) or not is_equal_approx(float(odds.SAM_HIT_CHANCE), 0.50) or not is_equal_approx(float(odds.FLAK_HIT_CHANCE), 0.35):
		fail("DF-11 resupply, purchase price or air interception values")
		return false
	if v282 and not await equipment282(armour, supply, command):
		return false
	if not await equipment281(armour, prices, base.global_position):
		return false
	print("CONSTRUCTION281 PASS safe excavator delivery and refund, half-rate rebuild, same price, old outpost link")
	print("BALANCE281 PASS Hind missiles=", hind.heli.hellfires, " DF-11 crates=", crates)
	return true


func equipment282(armour: Node, supply: SupplyNet, command: Node) -> bool:
	var at: Vector3 = game.call("_home", 1)
	var bmpt: Vehicle = game.call("spawn_rts_vehicle", 1, at + Vector3(18, 0, 14), Vehicle.Kind.BRADLEY)
	if bmpt == null or int(bmpt.variant) != 12075:
		fail("BMPT entity")
		return false
	bmpt.set("_mg_belt", 1)
	bmpt.set("_mg_left", 2)
	bmpt.call("_ifv_fire", bmpt.global_position + Vector3.FORWARD * 40.0)
	var reload := float(bmpt.get("_mg_reload"))
	if bmpt.get_meta("community_ifv_burst_min") != 12 or bmpt.get_meta("community_ifv_burst_max") != 18 or not is_equal_approx(reload, 7.2):
		fail("BMPT burst or reload, got %s s" % reload)
		return false
	var tools: Dictionary = command.get_script().get_script_constant_map().Tool
	if not is_equal_approx(supply.unit_price(0, tools.SAM), 446.0):
		fail("Gepard final purchase price %s" % supply.unit_price(0, tools.SAM))
		return false
	var rts := load("res://scripts/core/rts_settings.gd") as Script
	for tool: int in [tools.KOZAK, tools.MAXXPRO, tools.JEEP]:
		var cost := float(rts.call("cost", tool))
		var expected := roundf(cost * 0.75 * supply.price_factor(0))
		if cost > 0.0 and not is_equal_approx(supply.unit_price(0, tool), expected):
			fail("light transport quote %d got %s expected %s" % [tool, supply.unit_price(0, tool), expected])
			return false
	var gepard: Vehicle = game.call("spawn_rts_vehicle", 0, (game.call("_home", 0) as Vector3) + Vector3(12, 0, -18), Vehicle.Kind.SAM)
	armour.call("set_china_teams", PackedByteArray([1]), 0)
	var pgz: Vehicle = game.call("spawn_rts_vehicle", 1, at + Vector3(26, 0, -17), Vehicle.Kind.SAM)
	var old_team: int = command.get("team")
	command.set("team", 1)
	var can_buy_btr: bool = command.call("tool_available", tools.BTR)
	command.set("team", old_team)
	var mengshi_expected := roundf(float(InfantryMode.price(tools.KOZAK, 157.5)) * supply.price_factor(1))
	var quotes := [supply.unit_price(1, tools.SAM), supply.unit_price(1, tools.SCUD), supply.unit_price(1, tools.KOZAK)]
	var prices_ok := quotes == [446.0, 1920.0, mengshi_expected]
	var native_flak := load("res://scripts/vehicles/flak_guns.gd") as Script
	var matched := await until(func(): return is_instance_valid(pgz.aad) and pgz.aad.get_script() == native_flak, 8.0)
	var stats_match: bool = matched and is_instance_valid(gepard.aad) and gepard.aad.get("spec") == pgz.aad.get("spec")
	armour.call("set_china_teams", PackedByteArray(), 0)
	if can_buy_btr or not prices_ok or not stats_match:
		fail("China roster or parity quotes=%s expected Mengshi=%s flak=%s btr=%s" % [quotes, mengshi_expected, stats_match, can_buy_btr])
		return false
	print("EQUIPMENT282 PASS BMPT 12–18 rounds and ", reload, " s, Gepard=PGZ-09 446 and identical flak stats, DF-11 1920, wheeled transport discount, no Chinese BTR")
	return true


func equipment281(armour: Node, prices: Dictionary, at: Vector3) -> bool:
	var spawn := func(kind: int) -> Vehicle:
		var offset := 26.0 if kind == Vehicle.Kind.ARTILLERY else 12.0
		return game.call("spawn_rts_vehicle", 0, at + Vector3(offset, 0.0, 12.0), kind)
	var ifv: Vehicle = armour.call("spawn_trainer_model", 0, int(prices.zbl08ag.id), spawn)
	if ifv == null or int(prices.zbl08ag.price) != 460:
		fail("ZBL-08 variant or price")
		return false
	var readout := load("res://scripts/ui/hull_readout.gd") as Script
	var phase: Dictionary = readout.get_script_constant_map().Phase
	var rows: Array = readout.call("arms", ifv, {"phase": phase.LOAD, "frac": 0.0})
	if rows.size() < 2 or rows.any(func(row): return "100" in str(row.get("word", ""))):
		fail("ZBL-08 inherited 100 mm readout")
		return false
	ifv.set("_mg_belt", 1)
	ifv.call("_ifv_fire", ifv.global_position + Vector3.FORWARD * 40.0)
	var stock: float = (load("res://scripts/vehicles/vehicle.gd") as Script).get_script_constant_map().IFV_RELOAD
	var reload := float(ifv.get("_mg_reload"))
	if not is_equal_approx(reload, stock * 0.5):
		fail("ZBL-08 autocannon reload %s vs standard %s" % [reload, stock])
		return false
	var gun: Vehicle = armour.call("spawn_trainer_model", 0, int(prices.plz05ag.id), spawn)
	if gun == null or not await until(func(): return is_instance_valid(gun.launcher) and gun.launcher.has_method("fire_air_mission"), 15):
		fail("PLZ-05 variant")
		return false
	var launcher: Node = gun.launcher
	var dir_to_front: Vector3 = game.call("inward_of", 0)
	var target := gun.global_position + dir_to_front * 165.0
	var sheaf: float = launcher.call("min_sheaf")
	if not launcher.call("fire_mission", target, sheaf) or not launcher.call("holds_vehicle"):
		fail("PLZ-05 did not deploy automatically")
		return false
	if not launcher.call("cease") or launcher.call("holds_vehicle"):
		fail("PLZ-05 stayed locked after cease while deploying")
		return false
	if not launcher.call("fire_mission", target, sheaf) or not await until(func(): return int(launcher.get("fired")) > 0, 35):
		fail("PLZ-05 did not fire after reissuing mission")
		return false
	var start := gun.global_position
	gun.order_to(start + dir_to_front * 16.0)
	if not await until(func(): return not launcher.call("holds_vehicle") and gun.global_position.distance_squared_to(start) > 2.0, 15):
		fail("PLZ-05 did not drive after firing order")
		return false
	print("CHINA281 PASS ZBL-08 card, price and reload=", reload, " standard=", stock, ", PLZ-05 automatic deploy, cease, fire and drive")
	return true


func map_cycle() -> void:
	if OS.has_environment("DEFI_READY_CLIFFS") and DisplayServer.get_name() != "headless":
		for texture: Texture2D in lobby.get("_cliff_textures"):
			var pixels := texture.get_image()
			if pixels == null or pixels.is_empty() or not pixels.has_mipmaps():
				fail("cliff fallback was published before its pixels were ready")
				return
	for raw: String in OS.get_environment("DEFI_MAP_CYCLE").split(",", false):
		var index := int(raw)
		var menu: Node = game.get("tester_menu")
		await get_tree().process_frame
		await get_tree().process_frame
		var buttons: Array = menu.get("_map_buttons")
		var button: Button = buttons[index]
		if not button.visible or button.has_meta("coming_soon"):
			fail("locked map %d" % index)
			return
		button.pressed.emit()
		if int(menu.get("map_idx")) != index:
			fail("could not select map %d" % index)
			return
		print("MAP CYCLE loading ", index)
		menu.emit_signal("play_pressed", index)
		var deadline := 120.0 if DisplayServer.get_name() == "headless" else 230.0
		if not await until(func(): return game.get("tester_menu") == null and game.get("supply") != null and game.get("pause_menu") != null and not game.get("_menu_backdrop"), deadline):
			fail("could not open map %d" % index)
			return
		var cfg: Object = game.get("cfg")
		var required := {9: "desert_map", 10: "desert_river", 16: "capital", 17: "real_autumn"}
		if int(game.get("tester_map")) != index or (required.has(index) and not cfg.get(required[index])):
			fail("incorrect match config for map %d" % index)
			return
		var points: Object = game.get("supply").get("points")
		var flags: int = points.get("points").size()
		if flags < 1:
			fail("no capture points on map %d" % index)
			return
		if OS.has_environment("DEFI_TOWER_TEST") and not await tower_test():
			return
		if OS.has_environment("DEFI_MAP_COMBAT"):
			prepare_heavy_field()
			for salvo in 4:
				game.set("_cam_zoom", 35.0 if salvo % 2 == 0 else 200.0)
				game.call("_apply_camera")
				heavy_salvo(salvo)
				await get_tree().create_timer(4.0).timeout
			artillery.clear()
			print("MAP CYCLE combat ", index)
		await get_tree().create_timer(2.0).timeout
		print("MAP CYCLE ready ", index, " flags=", flags)
		game.call("_quit_to_tester_menu")
		if not await until(func(): return is_instance_valid(game.get("tester_menu")) and game.get("tester_menu").visible, 30):
			fail("could not leave map %d" % index)
			return
	print("MAP CYCLE PASS")
	get_tree().quit()


func finish_lookout(tower: Node) -> void:
	var done := [tower.get(&"site_cell")]
	NetWorks.root(game,Callable(game.get(&"trench"),&"finish_works").bind(done),[NetWorks.Ev.DONE,done])


func tower_climb() -> bool:
	var service: Node = Engine.get_meta("community_lookout")
	var supply: SupplyNet = game.get("supply")
	var home: Vector3 = game.call("_home", 0)
	var at := Vector3.INF
	for i in 24:
		var p := home + Vector3.BACK.rotated(Vector3.UP, i * TAU / 24.0) * 55.0
		if supply.post_error(p, 0).is_empty():
			at = p
			break
	if not at.is_finite():
		fail("tower test placement")
		return false
	var f: Fob = service.call("place", game, at, 0, Vector3.RIGHT)
	finish_lookout(f)
	var ladder := f.get_node_or_null("LookoutLadder")
	if ladder == null or f.bunker == null or f.bunker.upper_slots.size() != 7:
		fail("tower ladder and upper slots")
		return false
	for material: StandardMaterial3D in (service.get("_materials") as Dictionary).values():
		if material.albedo_texture == null or not material.uv1_triplanar:
			fail("tower texture")
			return false
	var trainer := get_tree().root.find_child("Mod*_ai_grace", false, false)
	var rein: RefCounted = trainer.get("_reinforcements")
	var at_foot: Vector3 = ladder.call("ladder_foot")
	var unit: Squad = rein.call("_spawn_infantry_squad", game, 0, 8, at_foot + f.global_basis.z * 4.0)
	var soldiers: Array = unit.alive()
	var command: Node = game.get("command")
	command.get("selected_men").assign(soldiers)
	if not command.call("_garrison_click", f.bunker):
		fail("tower occupation order")
		return false
	Engine.time_scale = 2.0
	if not await until(func(): return soldiers.all(func(brain: Node): return brain.get("body").global_position.y >= f.bunker.upper_y - 0.15), 35):
		print("TERRAIN288 TOWER stalled ", soldiers.map(func(brain: Node): return [brain.get("body").global_position, brain.get("order_at"), brain.get("body").get("ladder")]))
		fail("weapon squad did not climb")
		return false
	print("TERRAIN288 TOWER PASS ", soldiers.size())
	return true

func tower_test(remote: bool = false) -> bool:
	var command: Node = game.get("command")
	var item: Dictionary = {}
	for card: Dictionary in command.call("ring_items"):
		if card.tool == CommandLayer.Tool.TOWER:
			item = card
			break
	if item.is_empty() or int(item.cat) != BuildRing.Cat.DEFENCES:
		fail("tower card absent from Defences")
		return false
	var team := int(command.get("team"))
	var home: Vector3 = game.call("_home", team)
	command.call("_sidebar_chose", CommandLayer.Tool.TOWER)
	if command.get("tool") != CommandLayer.Tool.TOWER or not command.get("build_mode"):
		fail("tower card did not enter placement mode")
		return false
	var at := Vector3.INF
	for radius: float in [32.0, 45.0, 58.0, 75.0, 95.0]:
		for slice in 16:
			var candidate := home + Vector3.FORWARD.rotated(Vector3.UP, TAU * float(slice) / 16.0) * radius
			candidate.y = 0.0
			if String(command.call("_area_error", candidate, 0.0, -1)).is_empty():
				at = candidate
				break
		if at.is_finite():
			break
	if not at.is_finite():
		fail("no valid tower construction site")
		return false
	var before := int(command.call("budget"))
	command.set("net_mouse", [at, Vector2i(-9999, -9999)])
	command.call("_commit")
	command.set("net_mouse", null)
	if remote:
		if not await until(func(): return get_tree().get_nodes_in_group(&"community_lookouts").size() == 1 and get_tree().get_nodes_in_group(&"community_lookouts")[0].get("built"), 25):
			fail("client did not receive its completed tower")
			return false
		print("TOWER PASS client placed tower and received completion")
		return true
	var towers: Array = get_tree().get_nodes_in_group(&"community_lookouts")
	if not game.get("towers").is_empty() or towers.size() != 1 or int(command.call("budget")) != before - int(item.cost):
		fail("tower placement or supply charge failed")
		return false
	var tower: Node3D = towers[0]
	finish_lookout(tower)
	if not tower.get("built") or float(tower.get("hp")) <= 0.0 or int(tower.get("team")) != team:
		fail("tower did not finish")
		return false
	if tower.get("bunker") == null or tower.get("bunker").windows.size()!=4 or tower.get_node_or_null("CommunityLookout/roof")==null or not tower.get("bunker").roof_zone.has_area():
		fail("community lookout observation platform or openings missing")
		return false
	var hp := float(tower.get("hp"))
	tower.call("take_blast",5.0)
	if not is_equal_approx(hp-5.0,float(tower.get("hp"))):
		fail("community lookout damage")
		return false
	print("TOWER PASS card=", item.name, " cost=", item.cost, " team=", team)
	return true


func map277() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var menu: Node = game.get("tester_menu")
	var buttons: Array = menu.get("_map_buttons")
	var pick: Script = lobby.get("_map_pick")
	var active := 0
	for i in buttons.size():
		if not lobby.call("_available_map",i):continue
		var button: Button = buttons[i]
		if button.mouse_filter==Control.MOUSE_FILTER_IGNORE or button.has_meta("coming_soon") or not button.visible:
			fail("inaccessible stock map "+button.text);return
		active += 1
	var generator: int = lobby.get("_generated_map_id")
	buttons[generator].pressed.emit()
	if menu.get("map_idx") != generator or str(menu.get("gen_code")).is_empty():fail("generator produced no seed");return
	var index := int(OS.get_environment("DEFI_MAP277"))
	buttons[index].pressed.emit()
	if menu.get("map_idx")!=index:fail("menu map selection");return
	menu.emit_signal("play_pressed",index)
	if not await until(func():return game.get("command")!=null and game.get("supply")!=null and game.get("tester_menu")==null and game.get("arena")!=null and not game.get("_menu_backdrop"),130):
		fail("skirmish map did not build");return
	var cfg: Object = game.get("cfg")
	var required := {9:"desert_map",10:"desert_river",16:"capital",17:"real_autumn"}
	if game.get("tester_map")!=index or (required.has(index) and not cfg.get(required[index])) or (index==3 and cfg.get("layout")!=MatchConfig.Layout.FARMLAND):
		fail("skirmish opened wrong map "+str(game.get("tester_map")));return
	var density = lobby.get("_battle").get_script().get_script_constant_map().ContactDensity.new()
	var contacts: Array[Dictionary] = []
	for j in 96:
		contacts.append({"pos":Vector3((j % 16 - 8) * 17.5,(j % 5)*3,(j / 16 - 3) * 17.5),"weight":1.0 + (j % 4)*0.5})
	density.fill(contacts)
	for contact in contacts:
		var reference := float(contact.weight)
		for other in contacts:
			if contact.pos.distance_to(other.pos) < 35.0: reference += float(other.weight)
		if reference != contact.density: fail("parallel contact scores diverged");return
	var smooth: Node
	for part in get_tree().root.find_child("Mod*_direct_range",false,false).get_children():
		if part.has_method("_apply_budget"): smooth=part
	var zoom: float = game.get("_cam_zoom")
	var old_force := float(game.get("_rscale_force"))
	game.set("_cam_zoom",50.0)
	smooth.set("_active",true)
	smooth.call("_apply_budget")
	var sun: DirectionalLight3D = game.get("_sun")
	if not sun.shadow_enabled: fail("close sun shadow");return
	game.call("_tick_adaptive_scale",1.0)
	if game.get("_rscale_force") != 1.0 or game.get_viewport().scaling_3d_scale != 1.0: fail("native render scale");return
	game.set("_cam_zoom",200.0)
	smooth.call("_apply_budget")
	var keep_far_sun := OS.get_environment("DEFI_COOP_VERSION") in ["2.79", "2.80", "2.81"]
	if sun.shadow_enabled != keep_far_sun: fail("far sun shadow");return
	game.set("_cam_zoom",zoom)
	smooth.set("_active",false)
	smooth.call("_restore_effects")
	if game.get("_rscale_force") != old_force: fail("render scale restore");return
	print("GFX277 near/far shadow verified, 96 contact scores match serial computation")
	print("MAP277 active=",active," terrain=",cfg.get("layout")," name=",pick.call("name_of",index)," flags=",game.get("supply").get("points").get("points").size())
	get_tree().quit()

func _bench_density_277() -> bool:
	var impl: Script = lobby.get("_battle").get_script().get_script_constant_map().ContactDensity
	for count: int in [1,31,32,63,64,96,512]:
		var contacts: Array[Dictionary] = []
		var points := PackedVector3Array()
		var weights := PackedFloat64Array()
		var expected := PackedFloat64Array()
		var fast: Array[int] = []
		var slow: Array[int] = []
		for j in count:
			var pos := Vector3((j%32-16)*17.5,j%5,(j/32-8)*17.5)
			var weight := 1.0+(j%6)*0.5
			points.append(pos)
			weights.append(weight)
			contacts.append({"pos":pos,"weight":weight})
		expected.resize(count)
		for repeat in 5:
			var start := Time.get_ticks_usec()
			for i in count:
				var score := weights[i]
				for j in count:
					if points[i].distance_squared_to(points[j]) < 1225.0: score += weights[j]
				expected[i]=score
			slow.append(Time.get_ticks_usec()-start)
			start=Time.get_ticks_usec()
			impl.new().fill(contacts)
			fast.append(Time.get_ticks_usec()-start)
			for i in count:
				if expected[i]!=contacts[i].density: return false
		slow.sort()
		fast.sort()
		print("DENSITY277 n=",count," reference_us=",slow[2]," shipped_us=",fast[2])
	return true

func observe_ai_repack() -> void:
	seed(590978627)
	var observe := OS.get_environment("DEFI_AI_REPACK")=="observer"
	lobby.get("_match_mode").select(2)
	lobby.call("_mode_selected",2)
	lobby.get("_port").value=port
	lobby.get("_grace").value=0
	lobby.get("_supply").value=4000
	lobby.call("_host")
	var room: RefCounted = lobby.get("_lobby")
	var limit: int = lobby.call("_seat_limit")
	var commanders: Array = lobby.get("_seat_commanders")
	for seat in range(1,limit):
		room.call("set_slot",seat,1)
		commanders[seat].select(1)
	if observe:
		lobby.call("_choose_seat",-2)
		room.call("set_slot",0,1)
		commanders[0].select(1)
	lobby.call("_setup_changed")
	lobby.call("_toggle_ready")
	var reason: String = lobby.call("_start_problem",lobby.call("_waiting_peers"))
	if not reason.is_empty():
		fail(reason); return
	await lobby.call("_start")
	get_tree().paused=false
	Engine.time_scale=2.0
	var supply: Node = game.get("supply")
	var cfg: Object = game.get("cfg")
	var original: Node = game.get("rts_commander")
	var battle: Node = lobby.get("_battle")
	var ops: RefCounted = battle.get("_operations")
	var purchases := {}
	supply.connect("bought",func(side: int, what: String, kind: int, unit: int,_cost: float):
		var key := "%d/%s/%d/%d"%[side,what,kind,unit]
		purchases[key]=int(purchases.get(key,0))+1)
	print("REPACK AI SETUP observer=",observe," seats=",[supply.call("forces_of",0),supply.call("forces_of",1)]," originals=",[original.call("runs",0),original.call("runs",1)]," mask=",cfg.get_meta("community_improved_masks",{})," native split=",cfg.get_meta("community_cpu_seats",{}))
	for moment: float in [35.0,65.0,100.0]:
		var started := float(game.get("sim_time"))
		await until(func():return float(game.get("sim_time"))>=moment or game.get("match_over"),95)
		var buildings := {}
		for f: Node in supply.get("facilities"):
			if not is_instance_valid(f):continue
			var key := "%d/%d/%d/%s"%[f.get("team"),f.get("force"),f.get("kind"),str(f.get("built"))]
			buildings[key]=int(buildings.get(key,0))+1
		var bases := {}
		for f: Node in supply.get("fobs"):
			if not is_instance_valid(f):continue
			var key := "%d/%d/%s"%[f.get("team"),f.get("force"),str(f.get("built"))]
			bases[key]=int(bases.get(key,0))+1
		var units := {}
		for v: Node in game.get("vehicles"):
			if not is_instance_valid(v) or v.get("dead"):continue
			var key := "%d/%s"%[v.get("team"),str(Vehicle.Kind.find_key(v.get("kind")))]
			units[key]=int(units.get(key,0))+1
		print("REPACK AI DATA sim=",game.get("sim_time")," previous=",started," sectors=",ops.get("sectors")," buildings=",buildings," bases=",bases," hulls=",units," purchases=",purchases," works=",battle.get("_fieldworks").size()," posts=",supply.get("posts").size())
	var sectors: Dictionary = ops.get("sectors")
	var total := int(supply.call("forces_of",0))+int(supply.call("forces_of",1)) - (0 if observe else 1)
	if sectors.size()!=total or original.call("runs",0)!=observe or not original.call("runs",1):
		fail("Unexpected commander or sector ownership"); return
	print("REPACK AI PASS observer=",observe)
	get_tree().quit()

func trainer_seat279() -> void:
	lobby.get("_match_mode").select(2)
	lobby.call("_mode_selected",2)
	lobby.get("_port").value=port
	lobby.get("_grace").value=0
	lobby.get("_supply").value=15000
	lobby.call("_host")
	lobby.call("_choose_faction",1,0)
	var room: RefCounted = lobby.get("_lobby")
	lobby.call("_choose_seat",1)
	room.call("set_slot",0,1)
	room.call("set_slot",2,1)
	for i in range(3,6):
		room.call("set_slot",i,1)
	lobby.call("_setup_changed")
	lobby.call("_toggle_ready")
	var why: String = lobby.call("_start_problem",lobby.call("_waiting_peers"))
	if not why.is_empty(): fail(why);return
	await lobby.call("_start")
	get_tree().paused=true
	var command: Node = game.get("command")
	var supply: Node = game.get("supply")
	var cfg: Object = game.get("cfg")
	var trainer: Node = get_tree().root.find_child("Mod*_ai_grace",false,false)
	var rein: RefCounted = trainer.get("_reinforcements")
	var tool: Dictionary = command.get_script().get_script_constant_map().Tool
	var seat := Vector2i(int(command.get("team")),int(command.get("force")))
	if seat!=Vector2i(0,1) or not supply.call("split",0) or trainer.call("_active_skirmish")!=game:
		fail("expected the second friendly seat with solo F8 active: "+str(seat));return
	var battle: Node = lobby.get("_battle")
	var commander: Node = game.get("rts_commander")
	var own_bases: Array[Node3D]=[]
	var other_bases: Array[Node3D]=[]
	for base: Node3D in supply.get("fobs"):
		if base.get("team")==0 and base.get("force")==1: own_bases.append(base)
		if base.get("team")==0 and base.get("force")==0: other_bases.append(base)
	if own_bases.is_empty() or other_bases.is_empty(): fail("missing seat homes");return
	var book: Script = supply.get_script()
	book.set("ordering_force",1)
	var factory: Node = battle.call("_place_shed",game,supply,commander,own_bases,0,Facility.Kind.FACTORY)
	if not is_instance_valid(factory): fail("missing local factory");return
	factory.set("force",1)
	factory.set("built",true)
	var lab: Node = battle.call("_place_shed",game,supply,commander,own_bases,0,Facility.Kind.RESEARCH)
	if not is_instance_valid(lab): fail("missing local lab");return
	lab.set("force",1)
	book.set("ordering_force",0)
	var ally_lab: Node = battle.call("_place_shed",game,supply,commander,other_bases,0,Facility.Kind.RESEARCH)
	if not is_instance_valid(ally_lab): fail("missing ally lab");return
	ally_lab.set("force",0)
	ally_lab.set("built",true)
	book.set("ordering_force",-1)
	var before := float(supply.call("balance",0,1))
	var price: float = command.call("price_of",tool.BRADLEY)
	var locked: String = command.call("tool_locked",tool.BRADLEY)
	var lock_command: bool = not command.call("_buy_unit",tool.BRADLEY,false,false)
	book.set("ordering_force",1)
	var lock_train: bool = not is_instance_valid(supply.call("train",0,Facility.Kind.FACTORY,Vehicle.Kind.BRADLEY,price))
	var lock_direct: bool = not supply.call("train_at",0,factory,Vehicle.Kind.BRADLEY,price)
	book.set("ordering_force",0)
	var lock_summon: String = rein.call("summon",game,true,Vehicle.Kind.BRADLEY)
	if locked.is_empty() or not lock_command or not lock_train or not lock_direct or lock_summon.is_empty() or before!=float(supply.call("balance",0,1)):
		fail("BMPT accepted without this seat's completed research");return
	lab.set("built",true)
	book.set("ordering_force",-1)
	if not supply.call("researched",0,1) or not command.call("_buy_unit",tool.BRADLEY,false,false):
		fail("BMPT still blocked with completed research: "+str(command.call("tool_locked",tool.BRADLEY)));return
	print("SEAT279 research UI=",locked," rejects UI/train/direct/F8 without own lab, accepts with own lab")

	# Leave a teammate's ambient payer deliberately set while using the actual F8 actions.
	book.set("ordering_force",0)
	var old_squads: int = game.get("squads").size()
	var old_hulls: int = game.get("vehicles").size()
	var infantry: OptionButton = trainer.get("_summon_infantry")
	var vehicle: OptionButton = trainer.get("_summon_vehicle")
	infantry.select(infantry.get_item_index(0))
	trainer.call("_summon",infantry,false)
	for kind: int in [Vehicle.Kind.BRADLEY,Vehicle.Kind.BLACKHAWK]:
		vehicle.select(vehicle.get_item_index(kind))
		trainer.call("_summon",vehicle,true)
	if game.get("squads").size()!=old_squads+1 or game.get("vehicles").size()!=old_hulls+2:
		fail("one or more F8 summons missing");return
	var sq: Node = game.get("squads")[old_squads]
	var men: Array = sq.call("alive")
	if men.is_empty() or not men.all(func(brain):return brain.get("body").get("force")==1 and command.call("_mine",brain)):
		fail("infantry ownership");return
	for j in range(old_hulls,old_hulls+2):
		var hull: Node3D = game.get("vehicles")[j]
		if hull.get("force")!=1 or not command.call("_mine",hull):
			fail("vehicle ownership");return
		if hull.global_position.distance_to(own_bases[0].global_position)>120.0:
			fail("spawn point not near own headquarters");return
	var other := float(supply.call("balance",0,0))
	var mine := float(supply.call("balance",0,1))
	trainer.get("_inputs")["player_add_supply"].value=200
	trainer.call("_on_add_supply")
	if float(supply.call("balance",0,0))!=other or float(supply.call("balance",0,1))!=mine+200.0 or int(book.get("ordering_force"))!=0:
		fail("trainer supply changed another seat");return
	var options: Dictionary = trainer.get("conf")
	options["supply_floor"] = mine + 600.0
	trainer.call("_refill_resources",game)
	if not is_equal_approx(float(supply.call("balance",0,0)),other) or not is_equal_approx(float(supply.call("balance",0,1)),mine+600.0):
		fail("trainer auto refill changed another seat");return
	if supply.call("manpower_enabled"):
		var ally_men: float = supply.call("men",0,0)
		var mine_men: float = supply.call("men",0,1)
		if mine_men>=5.0: supply.call("spend_men",0,5,1)
		var drained: float = supply.call("men",0,1)
		trainer.get("_inputs")["player_add_men"].value=3
		trainer.call("_on_add_men")
		if not is_equal_approx(float(supply.call("men",0,0)),ally_men) or not is_equal_approx(float(supply.call("men",0,1)),drained+3.0):
			fail("trainer manpower changed another seat");return
	var own: Node = game.get("vehicles")[old_hulls]
	var teammate: Node
	for v: Node in game.get("vehicles"):
		if v.get("team")==0 and v.get("force")==0 and not v.get("dead"):
			teammate=v
			break
	if teammate==null: fail("missing ally vehicle");return
	teammate.set("hp",40.0)
	own.set("hp",40.0)
	var tools_script: Script = trainer.get_script().get_script_constant_map().SkirmishTools
	tools_script.call("repair_vehicles",game)
	if teammate.get("hp")!=40.0 or own.get("hp")!=own.call("max_hp"):
		fail("trainer repairs reached ally");return
	book.set("ordering_force",-1)
	print("SEAT279 PASS local seat=",seat," infantry=",men.size()," ground and rotor owned, funds and repairs own only")
	get_tree().quit()

func balance286(supply: SupplyNet) -> void:
	var codex := get_tree().root.find_child("Mod*_vehicle_codex", false, false)
	codex.call("open_codex")
	var entries: Array = codex.get("_entries")
	var selected: Array = codex.get("_filtered")
	var cards := {}
	for entry: Dictionary in entries:
		cards[entry.id] = entry
	print("BAL286 codex all=",entries.size()," default=",selected.map(func(e: Dictionary): return [e.id,e.price_skirmish])," art=",cards.blue_m119.price_skirmish,"/",cards.cn_plz05.price_skirmish," BMPT=",cards.red_bmpt.price_skirmish)
	if selected.size() < 2 or selected.size() >= entries.size() or not selected.any(func(e: Dictionary): return e.id=="red_bmpt") \
			or not selected.any(func(e: Dictionary): return e.id=="cn_plz05") or not selected.any(func(e: Dictionary): return e.id=="blue_m119"):
		fail("default recruitment filter")
		return
	codex.call("_on_recruits_toggled", false)
	if codex.get("_filtered").size() != entries.size():
		fail("full codex filter")
		return
	codex.call("close_codex")
	if not game.get("cfg").has_method("get_meta"):
		fail("match config absent")
		return
	var guns: Array[Vehicle] = []
	var rein: RefCounted = get_tree().root.find_child("Mod*_ai_grace",false,false).get("_reinforcements")
	for team in [0, 1]:
		var home: Vector3 = game.call("_home",team)
		var front: Vector3 = game.call("inward_of",team)
		var hull: Vehicle = rein.call("_spawn_vehicle",game,team,Vehicle.Kind.ARTILLERY,home+Vector3(-front.z,0,front.x)*35.0)
		guns.append(hull)
	if not await until(func(): return guns[1].launcher.has_method("mission_rounds"), 8):
		fail("Chinese gun model and launcher hook")
		return
	var m119: Node = guns[0].launcher
	var plz: Node = guns[1].launcher
	var price := supply.unit_price(0,CommandLayer.Tool.ARTILLERY)
	var expected := roundf(RtsSettings.cost(CommandLayer.Tool.ARTILLERY)*1.5*1.15*supply.price_factor(0))
	print("BAL286 howitzers ", m119.get_script().resource_path," ",plz.get_script().resource_path," intervals=",m119.round_gap(),"/",plz.round_gap()," reach=",m119.reach_max(),"/",plz.reach_max()," prices=",price," expected=",expected)
	if not plz.has_method("mission_rounds") or m119.round_gap()!=12.0 or plz.round_gap()!=9.0 or not is_equal_approx(m119.reach_max(),plz.reach_max()) or price!=expected:
		fail("artillery shell timers, reach or price")
		return
	var start := float(game.get("sim_time"))
	var fired_times := [[],[]]
	for team in [0,1]:
		var gun := guns[team]
		var front: Vector3 = game.call("inward_of",team)
		var aim := gun.global_position + front*155.0
		if not gun.launcher.fire_mission(aim,45.0,2,false):
			fail("howitzer mission rejected")
			return
	Engine.time_scale=2.0
	var timed := await until(func():
		for team in [0,1]:
			if int(guns[team].launcher.fired)>fired_times[team].size():
				fired_times[team].append(float(game.get("sim_time"))-start)
		return fired_times[0].size()>=2 and fired_times[1].size()>=2,55)
	print("BAL286 fired times=",fired_times)
	if not timed or fired_times[0][0]<9.9 or fired_times[1][0]<11.9 or fired_times[0][1]-fired_times[0][0]<11.7 or fired_times[1][1]-fired_times[1][0]<8.7:
		fail("live artillery firing")
		return
	var cn: Node = get_tree().root.find_child("Mod*_china_armor_preview",false,false)
	cn.call("set_china_teams",PackedByteArray(),-1)
	var tank_quote := supply.unit_price(1,CommandLayer.Tool.T90)
	var bmpt_quote := supply.unit_price(1,CommandLayer.Tool.BRADLEY)
	var home: Vector3 = game.call("_home",1)
	var bmpt: Vehicle = game.call("spawn_rts_vehicle",1,home+Vector3(28,0,26),Vehicle.Kind.BRADLEY)
	var missile_target := bmpt.global_position + Vector3(45,0,9)
	var missile_before: int = bmpt.tows_fired
	bmpt.call("_fire_tow",missile_target)
	bmpt.set("_mg_belt",2)
	bmpt.call("_ifv_fire",missile_target)
	print("BAL286 BMPT price=",bmpt_quote," T90=",tank_quote," missiles=",bmpt.tows_fired-missile_before," remaining=",bmpt.hull_ammo.tows," reload=",bmpt.get("_mg_reload")," cadence=",bmpt.get("_mg_cd"))
	if bmpt_quote!=roundf(tank_quote*1.10) or bmpt.tows_fired-missile_before!=2 or bmpt.hull_ammo.tows!=2 or not is_equal_approx(float(bmpt.get("_mg_reload")),6.0):
		fail("BMPT volley, reload or quote")
		return
	print("BAL286 PASS")
	get_tree().quit()

func support287(supply: SupplyNet) -> void:
	var home: Vector3 = game.call("_home",0)
	var front: Vector3 = game.call("inward_of",0)
	var command: Node = game.get("command")
	var ids: Dictionary = CommandLayer.Tool
	Game.factions[0] = Faction.Kind.BLUE
	Game.factions[1] = Faction.Kind.RED
	var ps: Node = game.call("_spawn_rts_vehicle",1,game.call("_home",1),Vehicle.Kind.LEOPARD,null)
	var hm: Node = game.call("_spawn_rts_vehicle",0,home+Vector3(-front.z,0,front.x)*35.0,Vehicle.Kind.GRAD,null)
	command.set("team",0)
	var ok_h: bool = command.call("tool_available",ids.GRAD)
	var quote: float = supply.call("unit_price",0,ids.ARTILLERY)
	var price_h: float = supply.call("unit_price",0,ids.GRAD)
	command.set("team",1)
	var ok_p: bool = command.call("tool_available",ids.LEOPARD)
	print("SUPPORT287 prices=", [quote,price_h,supply.call("unit_price",1,ids.LEOPARD)], " available=", [ok_h,ok_p], " kinds=", [hm.kind,ps.kind], " variants=", [hm.variant,ps.variant])
	if not (ok_h and ok_p and hm.variant==12871 and ps.variant==12872 and ps.extra_guns!=null and ps.aad!=null and hm.launcher!=null and quote==635 and ps.visual_turret!=null and hm.visual_turret!=null):
		fail("support units");return
	if OS.get_environment("DEFI_HIMARS_HOTFIX") == "1":
		var d: Vehicle = game.call("_spawn_rts_vehicle",1,home+front*55.0,Vehicle.Kind.ARTILLERY,null)
		var u: Vehicle = game.call("_spawn_rts_vehicle",0,home+front*65.0,Vehicle.Kind.ARTILLERY,null)
		var prices: Array = [supply.unit_price(0,ids.ARTILLERY),supply.unit_price(1,ids.ARTILLERY)]
		var rig: Node = Engine.get_meta("community_china_trainer")
		print("D30 TEST ",[d.variant,d.kind,prices,command.tool_available(ids.ARTILLERY),d.launcher,u.launcher])
		if d.variant!=12873 or d.kind!=u.kind or prices[0]!=prices[1] or not command.tool_available(ids.ARTILLERY) or d.launcher.get_script()!=u.launcher.get_script() or d.launcher.rig.root.get_node_or_null("D30Visual")==null or d.launcher.full_rounds()!=u.launcher.full_rounds() or d.launcher.reach_max()!=u.launcher.reach_max() or rig.support_card(1,ids.ARTILLERY,1)==null: fail("D30 parity");return
		var keys: Array = []
		for fac in 2:
			for c: Dictionary in rig.sandbox_support_cards(fac):
				if c.has("support_key"):
					if rig.sandbox_picture(c)==null: fail("sandbox icon");return
					keys.append(c.support_key)
		print("SANDBOX SUPPORT ",keys)
		if keys.size()!=4: fail("sandbox support rows");return
		print("AIR stats ",[Helicopter.HF_MAX,ps.extra_guns.spec.reach,ps.extra_guns.spec.air_spread,supply.unit_price(1,ids.LEOPARD)])
		if OS.has_environment("DEFI_PVP_UPDATE") and not check_pvp_update(supply,ps,ids):
			return
		if OS.has_environment("DEFI_ROTATE_UPDATE") and not check_rotation_update(supply,hm,ps,command,front):
			return
		if OS.has_environment("DEFI_MAPS288") and not check_ai_transport_purchase(supply):
			return
		if OS.has_environment("DEFI_ROTATE_ONLY"):
			get_tree().quit()
			return
		await check_himars_hotfix(hm,front)
		return
	if OS.get_environment("DEFI_COOP_VERSION") == "2.88":
		command.set("team",0)
		var rig := Engine.get_meta("community_china_trainer") as Node
		var drawer := load("res://scripts/ui/hull_readout.gd") as Script
		var panel := (load("res://scripts/ui/rts_sidebar.gd") as Script).new() as CanvasLayer
		var rein: RefCounted = get_tree().root.find_child("Mod*_ai_grace",false,false).get("_reinforcements")
		var picker := OptionButton.new()
		rein.call("fill_picker",picker,true)
		var codex := get_tree().root.find_child("Mod*_vehicle_codex",false,false)
		codex.call("open_codex")
		for row: Array in [[hm,0,ids.GRAD,"himars",12871,"blue_himars"],[ps,1,ids.LEOPARD,"pantsir",12872,"red_pantsir"]]:
			command.set("team",int(row[1]))
			panel.set("_command",command)
			var card: Texture2D = panel.call("_texture_for",row[2])
			var fig: Texture2D = rig.get("_figures").get(row[3])
			var found := false
			for entry: Dictionary in codex.get("_entries"):
				if entry.id==row[5]: found=entry.icon!=null and entry.icon.resource_name==str(row[3])+"-card.png"
			if card==null or card!=drawer.call("photo_for",row[0]) or fig==null or picker.get_item_index(row[4])<0 or not found:
				fail("art / F8 list "+str(row[3])+" "+str([card,fig,found]));return
			command.set("team",0)
			var message: String = rein.call("summon",game,true,int(row[4]))
			var v: Vehicle = game.vehicles.back()
			print("SUPPORT288 ",row[3]," card/figure=",card.get_size(),"/",fig.get_size()," summon=",message," variant=",v.variant," team=",v.team)
			if not message.is_empty() or v.variant!=row[4] or v.team!=game.player_team or (row[4]==12872 and (v.aad is FlakGuns or v.get("extra_guns")==null)): fail("F8 spawn "+str(row[3]));return
		codex.call("close_codex")
		picker.free()
		panel.free()
	var rack: Node = hm.launcher
	hm.player=true
	hm.hp=100000
	var accepted: bool = rack.fire_mission(hm.global_position+front*120,10.0)
	print("SUPPORT287 aim=",float(rack.get_meta("community_himars_ready",0.0))-float(game.sim_time)," owed=",rack.owed," gun rpm=",ps.extra_guns.get("_rpm"))
	if not accepted or rack.owed!=3 or absf(float(rack.get_meta("community_himars_ready",0.0))-float(game.sim_time)-20.0)>0.01:
		fail("rocket salvo");return
	var guns: Node = ps.extra_guns
	if guns.get("_muzzles").size()!=2: fail("paired muzzle anchors");return
	guns.call("_start_burst",2,2,123,0.01)
	guns.call("_round",0,0.0,false)
	guns.call("_round",1,0.0,false)
	ps.aad.target = game.call("spawn_helicopter",1,hm.global_position+Vector3.UP*20.0)
	ps.aad.call("_launch")
	print("SUPPORT287 cannon rounds=",guns.rounds_fired," missiles=",ps.aad.fired)
	if guns.rounds_fired<2 or ps.aad.fired<1: fail("dual weapon discharge");return
	var air := GradRocket.new()
	game.add_child(air)
	var pos: Vector3 = home + front*96.0
	pos.y = float(game.call("_deck_under",pos))+2.4
	air.launch(game,hm,0,pos,Vector3(0.1,-1.0,0))
	air.call("_tick_projectile",0.001)
	if air.live: fail("descending airburst");return
	var impact := []
	for key: String in ["bmp","zbl08ag"]:
		var body := Vehicle.new()
		body.kind = Vehicle.Kind.BMP
		body.team = 1
		if key=="zbl08ag": body.set_meta("china_type",key)
		game.add_child(body)
		body.hp=100
		body.take_round(10,Vector3.INF,null)
		impact.append((100.0-body.hp)/(10.0*body.armour_multiplier(Vector3.INF)))
		body.free()
	print("SUPPORT287 incoming=",impact)
	if absf(impact[0]-1.06)>0.001 or absf(impact[1]-1.22)>0.001: fail("armour scale");return
	Engine.time_scale=3.0
	var started := float(game.sim_time)
	var first := -1.0
	var fired0 := int(rack.fired)
	while float(game.sim_time)-started < 45.0:
		await get_tree().physics_frame
		if int(rack.fired)>fired0 and first<0.0: first=float(game.sim_time)-started
		if int(rack.fired)-fired0==3: break
	print("SUPPORT287 live salvo=",int(rack.fired)-fired0," first=",first," state=",rack.state," dead=",hm.dead," reason=",rack.stuck_why()," has_orders=",hm.has_orders())
	if first<19.95 or int(rack.fired)-fired0!=3: fail("live salvo");return
	print("FIELD287 PASS")
	get_tree().quit()
	return






func check_ai_transport_purchase(supply: SupplyNet) -> bool:
	var commander: Node = game.get("rts_commander")
	var factory: Facility = supply.facilities.back()
	var stock_time := float(game.get("sim_time"))
	var early: bool = commander.call("_unit_allowed", 0, Facility.Kind.FACTORY, Vehicle.Kind.MAXXPRO)
	factory.queue.append_array([Vehicle.Kind.MAXXPRO, Vehicle.Kind.MAXXPRO])
	var capped: bool = not commander.call("_unit_allowed", 0, Facility.Kind.FACTORY, Vehicle.Kind.MAXXPRO)
	factory.queue.resize(factory.queue.size() - 2)
	game.set("sim_time", 600.0)
	var late: bool = not commander.call("_unit_allowed", 0, Facility.Kind.FACTORY, Vehicle.Kind.MAXXPRO)
	var armour: bool = commander.call("_unit_allowed", 0, Facility.Kind.FACTORY, Vehicle.Kind.STRYKER)
	game.set("sim_time", stock_time)
	print("MAP288 AI transport ", [early, capped, late, armour])
	if not (early and capped and late and armour):
		fail("AI transport admission")
		return false
	return true


func check_himars_hotfix(hm: Vehicle, front: Vector3) -> void:
	var rack: Node = hm.launcher
	hm.player = true
	hm.hp = 100000
	var reach: float = rack._rack_max_range()
	print("HOTFIX spec ",[rack.rounds,reach,HeavyArtilleryLauncher.heavy_max_range()])
	var revised := OS.has_environment("DEFI_ROTATE_UPDATE")
	var reference := 560.0 if OS.has_environment("DEFI_MAPS288") else (280.0 if revised else HeavyArtilleryLauncher.heavy_max_range()*1.05)
	if rack.rounds!=6 or not is_equal_approx(reach,reference): fail("spec");return
	var hits: Array[Vector3] = []
	game.child_entered_tree.connect(func(n: Node):
		if n.has_meta("community_projectile_tag"):
			n.connect("detonated",func(at: Vector3,_normal: Vector3): hits.append(at),CONNECT_ONE_SHOT)
	)
	Engine.time_scale=2.0
	var far := 500.0 if OS.has_environment("DEFI_MAPS288") else (235.0 if revised else 430.0)
	for dist: float in [120.0,far]:
		var target: Vector3=hm.global_position+front*dist
		var aims: Array[Vector3]=[]
		var shots0:=int(rack.fired)
		var count:=hits.size()
		var started:=float(game.sim_time)
		if not rack.fire_mission(target,2.0): fail("mission rejected");return
		var aim_seconds := 12.0 if OS.has_environment("DEFI_MAPS288") else (25.0 if revised else 20.0)
		if rack.owed!=3 or absf(float(rack.get_meta("community_himars_ready"))-started-aim_seconds)>0.1: fail("mission timing");return
		var first_shot := -1.0
		while hits.size()<count+3 and float(game.sim_time)-started<85.0:
			await get_tree().physics_frame
			if int(rack.fired)>shots0+aims.size():
				if aims.is_empty(): first_shot = float(game.sim_time) - started
				aims.append(rack.last_shot.to)
		if first_shot < aim_seconds - 0.1: fail("early HIMARS shot");return
		print("MAP288 HIMARS first shot=",first_shot)
		if hits.size()!=count+3: fail("burst count "+str([count,hits.size(),rack.fired,rack.state]));return
		for j in range(count,count+3):
			var at:=hits[j]
			var aim:=aims[j-count]
			var err:=Vector2(at.x-aim.x,at.z-aim.z).length()
			var ground:=float(game.call("_deck_under",at+Vector3.UP))
			print("HOTFIX burst ",[dist,err,at.y-ground,rack.rounds])
			if err>18.0 or at.y-ground< -0.5 or at.y-ground>8.0: fail("impact");return
	if rack.rounds!=0: fail("reserve");return
	rack.sandbox_fill()
	if rack.rounds!=6: fail("refill");return
	var target_unit: Vehicle = game.call("_spawn_rts_vehicle",1,hm.global_position+front*45,Vehicle.Kind.T90,null)
	target_unit.hp = 1000
	var at: Vector3=target_unit.global_position+Vector3.UP*3.0
	var hp_before:=float(target_unit.hp)
	for cosmetic: bool in [true,false]:
		var shell: GradRocket=Engine.get_meta("community_himars_round").new()
		game.add_child(shell)
		shell.net_cosmetic=cosmetic
		shell._game=game
		shell.shooter=hm
		shell._vel=Vector3.DOWN
		shell._burst(at,Vector3.UP)
		var after:=float(target_unit.hp)
		shell._burst(at,Vector3.UP)
		print("HOTFIX blast ",[cosmetic,hp_before,after,target_unit.hp])
		if (cosmetic and hp_before!=after) or (not cosmetic and after>=hp_before) or target_unit.hp!=after: fail("blast authority");return
	var guide: Node3D=Helicopter.hellfire_script().new()
	game.add_child(guide)
	var simulated := Vehicle.new()
	simulated.team=1
	simulated.kind=Vehicle.Kind.HIND
	guide.set("shooter",simulated)
	guide.set("guide_to",target_unit)
	guide.global_position=target_unit.global_position+Vector3(100,25,0)
	var direct:Vector3=guide.call("_aim_point")
	simulated.kind=Vehicle.Kind.APACHE
	var loft:Vector3=guide.call("_aim_point")
	print("HOTFIX guidance ",[direct.y,loft.y,guide.get_script().get_script_constant_map().TOP])
	guide.free()
	simulated.free()
	if loft.y-direct.y<10.0: fail("missile profiles");return
	print("HOTFIX PASS")
	get_tree().quit()

func check_pvp_update(supply: SupplyNet, pantsir: Vehicle, tools: Dictionary) -> bool:
	var cost := supply.unit_price(1,tools.LEOPARD)
	var missile_range := float(pantsir.aad.spec["reach"])
	print("PVP288 Pantsir ",[cost,missile_range])
	if cost!=1070.0 or not is_equal_approx(missile_range,520.0) or not is_equal_approx(Helicopter.HF_MAX,175.0):
		fail("Pantsir price or range");return false
	var rings := get_tree().root.find_child("Mod*_direct_range",false,false)
	var bands: Dictionary = rings.call("_vehicle_ranges",pantsir)
	print("PVP288 defence rings ",bands.keys()," helicopter ATGM ",Helicopter.HF_MAX)
	if not (bands.has(520.0) and bands.has(242.0) and bands.has(316.25)):
		fail("Pantsir range rings");return false
	var guns: Node = pantsir.get("extra_guns")
	guns.set("rounds",640)
	guns._rng.seed=42
	guns._open_burst(100.0,0.0)
	var air_burst := int(guns.get("_salvo_left"))
	guns._rng.seed=42
	guns._open_ground_burst()
	var ground_burst := int(guns.get("_salvo_left"))
	pantsir.remove_meta("community_pantsir")
	guns._rng.seed=42
	guns._open_burst(100.0,0.0)
	var base_air := int(guns.get("_salvo_left"))
	guns._rng.seed=42
	guns._open_ground_burst()
	var base_ground := int(guns.get("_salvo_left"))
	pantsir.set_meta("community_pantsir",true)
	print("PVP288 burst ",[base_air,air_burst,base_ground,ground_burst])
	if air_burst!=2*base_air or ground_burst!=2*base_ground or base_air<1 or base_ground<1:
		fail("Pantsir burst count");return false

	var factory: Node = Engine.get_meta("community_china_trainer")
	var tank: Vehicle = factory.call("spawn_trainer_model",0,10002,func(kind: int) -> Vehicle:
		return game.call("_spawn_rts_vehicle",0,game.call("_home",0)+Vector3(35,0,5),kind,null))
	if not is_instance_valid(tank) or float(tank.get_meta("community_main_gun_impact",0.0))!=200.0:
		fail("Type 100 model damage");return false
	var shell := Shell.new()
	game.add_child(shell)
	var pos := pantsir.global_position + Vector3.UP
	var start_hp := 1000.0
	pantsir.hp = start_hp
	shell.launch(game,tank,0,pos+Vector3.UP*4.0,Vector3.DOWN)
	var centre := pos+Vector3.UP*Shell.STANDOFF
	var expected := 200.0*pantsir.armour_multiplier(centre)
	shell._burst(pos,Vector3.UP,pantsir)
	print("PVP288 Type 100 direct ",[start_hp-pantsir.hp,expected])
	if absf(start_hp-pantsir.hp-expected)>0.01:
		fail("Type 100 direct damage");return false

	var session: Node = net.get("session")
	var battle: Node = lobby.get("_battle")
	var conquest := supply.rts_conquest
	var home: Fob = supply.fobs.filter(func(f: Fob): return f.team==0)[0]
	var received: Array[float] = []
	var collect := func(_base: Fob, amount: float): received.append(amount)
	supply.delivered.connect(collect)
	var measure_delivery := func() -> float:
		supply.call("_deliver",home)
		return received.back()
	var saved_tickets: Array = conquest.tickets.duplicate()
	var saved_humans: Array = session.get("human_sides")
	var saved_ai: Array = session.get("ai_forces")
	var old_cap := int(battle.get("_supply_limit"))
	battle.set("_supply_limit",0)
	session.set("human_sides",[true,true])
	session.set("ai_forces",[0,0])
	conquest.tickets.assign([200.0,200.0])
	var tied := measure_delivery.call() as float
	conquest.tickets[0]=150.0
	var trailing := measure_delivery.call() as float
	conquest.tickets[0]=50.0
	var capped := measure_delivery.call() as float
	conquest.tickets.assign([200.0,150.0])
	var leading := measure_delivery.call() as float
	session.set("human_sides",[true,false])
	conquest.tickets.assign([150.0,200.0])
	var pve := measure_delivery.call() as float
	supply.delivered.disconnect(collect)
	conquest.tickets.assign(saved_tickets)
	session.set("human_sides",saved_humans)
	session.set("ai_forces",saved_ai)
	battle.set("_supply_limit",old_cap)
	print("PVP288 supplies ",[tied,trailing,capped,leading,pve])
	if tied<=0 or absf(trailing-tied*1.25)>1.0 or absf(capped-tied*1.5)>1.0 or tied!=leading or tied!=pve:
		fail("ticket income delivery");return false

	var codex := get_tree().root.find_child("Mod*_vehicle_codex",false,false)
	codex.call("open_codex")
	for entry: Dictionary in codex.get("_entries"):
		if entry.get("role") in ["artillery","scud"] or entry.id in ["red_bmpt","cn_scud"]:
			print("PVP288 range ",entry.id," ",entry.get("weapons"))
	codex.call("close_codex")
	print("PVP288 mortar ",[MortarBomb.MIN_RANGE,MortarBomb.max_range()])
	print("PVP288 PASS")
	return true

func check_rotation_update(supply: SupplyNet, hm: Vehicle, pantsir: Vehicle,
		command: Node, front: Vector3) -> bool:
	var service: Node = Engine.get_meta("community_build_rotation")
	var rig: Node = Engine.get_meta("community_china_trainer")
	var pos: Vector3 = hm.global_position
	var df: Vehicle = rig.call("spawn_trainer_model",0,10005,func(kind: int) -> Vehicle:
		return game.call("_spawn_rts_vehicle",0,pos+Vector3(0,0,28),kind,null))
	if not is_instance_valid(df):
		fail("DF-11 spawn"); return false
	var artillery := HeavyArtilleryLauncher.heavy_max_range()
	var rebel := ScudLauncher.scud_max_range()
	var loads: int = df.launcher._rearm_loads()
	var crates: float = float(df.launcher._rack_rearm_crates()) * loads
	var reload: float = float(df.launcher._rack_rearm_time()) * loads
	print("ROTATE288 DF11 resupply ",[loads,crates,reload])
	if crates!=8.0 or reload!=60.0:
		fail("DF-11 rearm");return false
	var df_range: float = df.launcher.reach_max()
	var gun_range: float = pantsir.extra_guns.spec.reach
	var rings := get_tree().root.find_child("Mod*_direct_range",false,false)
	var bands: Dictionary = rings.call("_vehicle_ranges",pantsir)
	rig.call("set_china_teams",PackedByteArray([0]),-1)
	var price: float = supply.unit_price(0,CommandLayer.Tool.ARTILLERY)
	rig.call("set_china_teams",PackedByteArray(),-1)
	print("ROTATE288 balance ",[artillery,df_range,rebel,gun_range,bands.keys(),price])
	var maps288 := OS.has_environment("DEFI_MAPS288")
	if artillery!=(520.0 if maps288 else 270.0) or df_range!=(560.0 if maps288 else 280.0) or rebel!=364.0 or gun_range!=260.0 or not bands.has(255.0) or not bands.has(220.0) or price!=1029.0:
		fail("balance values");return false
	if maps288:
		var moving := CommandRows.hull_reach(false)
		var stationary := CommandRows.hull_reach(true)
		var mortar := MortarBomb.max_range()
		var himars_bands: Dictionary = rings.call("_vehicle_ranges", hm)
		var df_bands: Dictionary = rings.call("_vehicle_ranges", df)
		print("RANGE288 live ", [IndirectReach.k, moving, stationary, mortar, himars_bands.keys(), df_bands.keys()])
		if not (is_equal_approx(moving, 63.8) and is_equal_approx(stationary, 99.0)
			and is_equal_approx(mortar, 250.0) and MortarBomb.in_range(249.0) and not MortarBomb.in_range(251.0)
			and himars_bands.has(560.0) and df_bands.has(560.0)):
			fail("RPG, mortar or vehicle rings"); return false

	var origins: Array[Vector3] = []
	for base: Fob in supply.fobs:
		if base.team==0: origins.append(base.global_position)
	command.set("team",0)
	command.set("tool",CommandLayer.Tool.FACTORY)
	command.set("build_mode",true)
	command.set("_dragging",false)
	supply.credit(0,10000.0)
	supply.credit(0,10000.0,0)
	var valid_site := Vector3.INF
	for origin: Vector3 in origins:
		for d: float in [28.0,38.0,48.0,58.0]:
			for step in 12:
				var at := origin+front.rotated(Vector3.UP,TAU*step/12.0)*d
				if Facility.placement_error(game,at,0,Facility.Kind.FACTORY).is_empty():
					valid_site=at
					break
			if valid_site.is_finite(): break
		if valid_site.is_finite(): break
	if not valid_site.is_finite():
		fail("no eligible construction site");return false
	var count_before := supply.facilities.size()
	var left := InputEventMouseButton.new()
	left.button_index = MOUSE_BUTTON_LEFT
	left.pressed = true
	command.set("net_mouse",[valid_site,Vector2i(-9999,-9999)])
	command.call("_unhandled_input",left)
	if command.get("_pit_press") != valid_site or supply.facilities.size() != count_before:
		fail("drag did not anchor placement on press");return false
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	command.call("_unhandled_input", right)
	left.pressed = false
	command.call("_unhandled_input", left)
	if command.get("_pit_press") != Vector3.INF or supply.facilities.size() != count_before:
		fail("cancelled drag placed a building or retained the anchor");return false
	command.set("build_mode", true)
	left.pressed = true
	command.call("_unhandled_input", left)
	var motion := InputEventMouseMotion.new()
	for expected: Vector3 in [Vector3.RIGHT, Vector3.FORWARD]:
		var cursor := valid_site + expected * 9.0 + Vector3(-expected.z, 0.0, expected.x) * 2.0
		command.set("net_mouse", [cursor, Vector2i(-9999,-9999)])
		command.call("_unhandled_input", motion)
		command.call("_refresh_ghost")
		var ghost: MeshInstance3D = command.get("_ghost")
		if ghost.mesh == null:
			fail("drag preview mesh missing");return false
		var geometry := ghost.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = geometry[Mesh.ARRAY_VERTEX]
		var colours: PackedColorArray = geometry[Mesh.ARRAY_COLOR]
		var arrow_mid := Vector3.ZERO
		var point_count := 0
		for i in colours.size():
			if colours[i].a > 0.65:
				arrow_mid += verts[i]
				point_count += 1
		if command.get("_pit_face") != expected or command.call("_area_at") != valid_site \
				or point_count == 0 or (arrow_mid / point_count - valid_site).dot(expected) <= 0.0:
			print("ROTATE288 preview ", [expected, command.get("_pit_face"), valid_site, command.call("_area_at"), point_count, colours.size(), arrow_mid])
			fail("drag preview did not rotate at the anchored site");return false
	if supply.facilities.size() != count_before:
		fail("drag placed the factory before release");return false
	var axis: Vector3 = command.get("_pit_face")
	left.pressed = false
	command.call("_unhandled_input",left)
	command.set("net_mouse",null)
	if supply.facilities.size()!=count_before+1:
		fail("rotation commit failed");return false
	var factory: Facility = supply.facilities.back()
	if Vector2(factory.global_position.x, factory.global_position.z).distance_to(Vector2(valid_site.x, valid_site.z)) > 2.0:
		fail("factory was placed at the release point");return false
	var exit_vec := (factory.vehicle_exit_point()-factory.global_position)
	exit_vec.y=0
	var encoded: Array=[NetWorks.Ev.FAC,valid_site+Vector3(32,0,0),0,Facility.Kind.FACTORY,0]
	service.call("encode_facility",encoded,factory)
	var packed := StreamPeerBuffer.new()
	var works: Object = game.get("net_game").get("works")
	works.call("put_event",packed,encoded)
	packed.seek(0)
	var decoded: Array = works.call("get_event",NetWorks.Ev.FAC,packed)
	works.call("_put_facility",decoded)
	var remote: Facility = supply.facilities.back()
	print("ROTATE288 factory ",[axis,factory.rotation.y,exit_vec,remote.rotation.y,decoded.size()])
	if factory==remote or absf(angle_difference(remote.rotation.y,factory.rotation.y))>0.001 or exit_vec.normalized().dot(axis)<0.99:
		fail("rotated spawn or replicated direction");return false
	if OS.has_environment("DEFI_ROTATE_ONLY"):
		var base_at := Vector3.INF
		for origin: Vector3 in origins:
			for distance: float in [80.0,110.0,145.0,175.0]:
				for step in 12:
					var at := origin + front.rotated(Vector3.UP,TAU*step/12.0)*distance
					if supply.placement_error(at,0,true).is_empty() and FobHouse.site_of(game, at) == null:
						base_at = at
						break
				if base_at.is_finite(): break
			if base_at.is_finite(): break
		if not base_at.is_finite():
			fail("no eligible FOB construction site");return false
		command.set("tool",CommandLayer.Tool.FOB)
		command.set("build_mode",true)
		var trainer := get_tree().root.find_child("Mod*_ai_grace", false, false)
		var rein: RefCounted = trainer.get("_reinforcements")
		rein.call("_spawn_infantry_squad", game, 0, 0, base_at + Vector3.BACK * 3.0)
		command.set("net_mouse", [base_at, Vector2i(-9999,-9999)])
		left.pressed = true
		command.call("_unhandled_input",left)
		var fob_count := supply.fobs.size()
		command.set("net_mouse", [base_at + Vector3.RIGHT * 9.0, Vector2i(-9999,-9999)])
		left.pressed = false
		command.call("_unhandled_input",left)
		command.set("net_mouse", null)
		if supply.fobs.size() != fob_count + 1:
			fail("rotated FOB placement");return false
		var fob: Fob = supply.fobs.back()
		var base_axis := Vector3.RIGHT
		var options: Array[Vector3]=[Vector3.BACK,Vector3.FORWARD,Vector3.RIGHT,Vector3.LEFT]
		var preferred: Array = service.call("preferred_entrance",fob,options)
		print("ROTATE288 FOB ",[base_axis,fob.get_meta("community_build_direction"),preferred[0]])
		if not (fob.get_meta("community_build_direction") as Vector3).is_equal_approx(base_axis) \
				or not (preferred[0] as Vector3).is_equal_approx(base_axis):
			fail("FOB gate direction");return false
	print("ROTATE288 PASS")
	return true

func check_plz_salvo(battle: Node) -> void:
	var trainer := get_tree().root.find_child("Mod*_ai_grace", false, false)
	var rein: RefCounted = trainer.get("_reinforcements")
	var home: Vector3 = game.call("_home", 0)
	var front: Vector3 = game.call("inward_of", 0)
	var side := Vector3(-front.z, 0.0, front.x)
	var hull: Vehicle = rein.call("_spawn_vehicle", game, 0, Vehicle.Kind.ARTILLERY, home + side * 35.0)
	if not await until(func(): return hull.launcher.has_method("mission_rounds"), 8):
		fail("PLZ288 launcher unavailable")
		return
	var gun: HeavyArtilleryLauncher = hull.launcher
	var aim := hull.global_position + front * 155.0
	var enemy: Squad = rein.call("_spawn_infantry_squad", game, 1, 0, aim)
	for brain: Node in enemy.call("alive"):
		var soldier: Soldier = brain.get("body")
		soldier.hp = 100000.0
	Engine.time_scale = 2.5
	var fired := gun.fired
	var rounds := gun.rounds
	if not gun.fire_mission(aim, 45.0, 6, true) or gun.owed != 3:
		fail("PLZ288 fire order did not cap the salvo at three")
		return
	gun.restand(aim, 45.0)
	if not await until(func(): return gun.fired - fired == 3, 24):
		fail("PLZ288 first salvo did not fire three rounds")
		return
	var finished := float(game.get("sim_time"))
	gun.set("_auto_t", 0.0)
	if not await until(func(): return float(game.get("sim_time")) - finished >= 24.0, 20):
		fail("PLZ288 cooldown observation timed out")
		return
	print("PLZ288 first salvo shots=", gun.fired - fired, " remaining=", gun.rounds, " owed=", gun.owed, " standing=", gun.standing())
	if gun.fired - fired != 3 or gun.rounds != rounds - 3 or gun.owed != 0 or gun.standing():
		fail("PLZ288 automatic repeat after first salvo")
		return
	if not battle.call("_order_smoke", hull, aim):
		fail("PLZ288 subsequent smoke order rejected")
		return
	if not await until(func(): return gun.fired - fired == 6 and int(gun.get_meta("defilade_smoke_left", -1)) == 0, 24):
		fail("PLZ288 smoke salvo did not finish")
		return
	print("PLZ288 PASS smoke shots=", gun.fired - fired - 3)
	get_tree().quit()


func check_boarding_update() -> void:
	var origin: Vector3 = game.call("_home",0)
	var front: Vector3 = game.call("inward_of",0)
	var command: Node = game.get("command")
	var trainer := get_tree().root.find_child("Mod*_ai_grace",false,false)
	var rein: RefCounted=trainer.get("_reinforcements")
	var boarding := get_tree().root.find_child("Mod*_reliable_boarding",false,false)
	Engine.time_scale=2.0
	for airborne_type: bool in [false,true]:
		var at:=origin+front*(70.0 if airborne_type else 28.0)
		var hull: Vehicle
		if airborne_type:
			hull=game.call("spawn_helicopter",0,at,front,Vehicle.Kind.BLACKHAWK)
		else:
			hull=rein.call("_spawn_vehicle",game,0,Vehicle.Kind.BMP,at)
		if not is_instance_valid(hull) or not is_instance_valid(hull.bay):
			fail("boarding test carrier");return
		hull.player=true
		hull.hp=1000000.0
		var squad: Squad = rein.call("_spawn_infantry_squad",game,0,8,hull.global_position-front*10.0)
		var enemy: Squad = rein.call("_spawn_infantry_squad",game,1,0,hull.global_position+front*23.0)
		var men: Array = squad.call("alive")
		for brain: Node in men:
			brain.get("body").hp=100000.0
			brain.get("body").suppression=0.94
			brain.get("body").seen_t=game.get("sim_time")
		if not airborne_type:
			hull.order_to(hull.global_position+front*18.0)
		command.get("selected_men").assign(men)
		if not command.call("_load",hull):
			fail("initial load rejected");return
		var settled := func():
			return men.all(func(brain: Node):
				var body: Soldier=brain.get("body")
				return body.carrier==hull and not hull.bay.get("_moving").has(body))
		var off := func():
			return men.all(func(brain: Node):return brain.get("body").carrier==null)
		if not await until(settled,20):
			print("BOARD288 first ",[airborne_type,hull.bay.claimed.size(),hull.bay.aboard()])
			fail("initial load incomplete");return
		command.call("_unload",hull)
		# A second order while the original dismount is still running used to return false.
		var queued_during_exit := false
		if not airborne_type:
			command.get("selected_men").assign(men)
			queued_during_exit=bool(command.call("_load",hull))
			if not queued_during_exit or boarding.get("_pending_reboard").size()!=men.size():
				fail("reboard while exiting");return
			await get_tree().physics_frame
			if not await until(func():return boarding.get("_pending_reboard").is_empty(),20):
				fail("deferred reboard never drained");return
		else:
			if not await until(off,16):
				fail("helicopter unloading");return
			command.get("selected_men").assign(men)
			if not command.call("_load",hull):
				fail("helicopter reboard rejected");return
		if not await until(settled,20):
			fail("second load incomplete");return
		command.call("_unload",hull)
		if not await until(off,18):
			fail("final dismount");return
		for brain: Node in men:
			var body: Soldier=brain.get("body")
			if (body.has_meta("boarding") or hull.bay.claimed.has(body)
					or body.get_collision_exceptions().has(hull)):
				fail("stale bay or collision state");return
		print("BOARD288 ",["helicopter" if airborne_type else "IFV",men.size(),enemy.call("alive").size(),queued_during_exit,hull.bay.free_seats()])
	print("BOARD288 PASS")
	get_tree().quit()
