extends Node

func run(test: Node) -> void:
	var lobby: Node = test.get("lobby")
	var game: Node = test.get("game")
	var perf := OS.has_environment("DEFI_PERF274")
	lobby.get("_port").value = test.get("port")
	lobby.call("_host")
	if perf:
		lobby.get("_match_mode").select(4)
		lobby.call("_mode_selected",4)
	for seat in range(1,10 if perf else 2):
		lobby.get("_lobby").call("set_slot",seat,1)
	if not perf:
		lobby.call("_choose_faction",2,0)
	lobby.get("_grace").value = 0
	if OS.has_environment("DEFI_CLOCK_ROOM") and not OS.has_environment("DEFI_PAIR278"): lobby.get("_cadence").button_pressed=true
	lobby.call("_setup_changed")
	lobby.call("_toggle_ready")
	var why: String = lobby.call("_start_problem",lobby.call("_waiting_peers"))
	if not why.is_empty():
		test.call("fail",why)
		return
	seed(27401)
	await lobby.call("_start")
	get_tree().paused = false
	var rein: Object = get_tree().root.find_child("Mod*_ai_grace",false,false).get("_reinforcements")
	if perf:
		await benchmark(game,rein,lobby)
	else:
		await field(game,rein,test)

func benchmark(game: Node, rein: Object, lobby: Node) -> void:
	var smooth: Node
	for n in get_tree().root.find_child("Mod*_direct_range",false,false).get_children():
		if n.has_method("_apply_budget"): smooth = n
	smooth.set("_active",true)
	smooth.call("_apply_track_globals")
	seed(27402)
	var combat := OS.has_environment("DEFI_PERF_BATTLE")
	var spacing := 105.0 if OS.has_environment("DEFI_PERF_LANES") else 14.0
	var centre: Vector3 = (game.call("_home",0)+game.call("_home",1))*0.5
	var axis: Vector3 = game.call("_home",1)-game.call("_home",0)
	axis = Vector3(axis.x,0,axis.z).normalized()
	var observed: Node3D
	for team in 2:
		var front: Vector3 = game.call("inward_of",team)
		if combat: front = axis if team==0 else -axis
		var side := front.cross(Vector3.UP)
		var home: Vector3 = game.call("_home",team)
		for row in 4:
			for lane in 5:
				var pos := home + front*(80+row*13) + side*((lane-2)*17)
				if combat: pos = centre-front*(30+row*12)+side*((lane-2)*spacing)
				var squad: Node = rein.call("_spawn_infantry_squad",game,team,0,pos)
				if combat: squad.call("order_move",centre+side*((lane-2)*spacing))
				if row%2 == 0:
					var v: Node3D = rein.call("_spawn_vehicle",game,team,Vehicle.Kind.BMP,pos+side*5)
					if team==0 and row==0 and lane==2: observed=v
	if combat and OS.has_environment("DEFI_MEASURE_CPU"):
		game.call("look_at_ground",centre)
		game.set("_cam_zoom",72.0)
		game.call("set_showcase_view",72.0,0.0)
	elif combat:
		game.call("follow_camera",observed)
	await get_tree().create_timer(4).timeout
	if OS.has_environment("DEFI_PERF_UNCAPPED"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	if combat and OS.has_environment("DEFI_MEASURE_CPU"):
		var ng: Node = game.get("net_game")
		if is_instance_valid(ng): ng.set("_intro_due", false)
		game.call("_end_intro")
		game.call("look_at_ground",centre)
		game.set("_cam_zoom",72.0)
		game.call("set_showcase_view",72.0,0.0)
	if OS.has_environment("DEFI_PAIR278"):
		await _paired_clock(game,lobby)
		return
	if OS.has_environment("DEFI_CADENCE_TRIAL"):
		await _cadence_trial(game)
		get_tree().quit()
		return
	if OS.has_environment("DEFI_WORKER_TRIAL"):
		await _worker_trial(game)
		get_tree().quit()
		return
	var sim_begin := float(game.get("sim_time"))
	var times := PackedFloat32Array()
	var draws := PackedFloat32Array()
	var physics := PackedFloat32Array()
	var gpu := PackedFloat32Array()
	var min_scale := 1.0
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view,true)
	if OS.has_environment("DEFI_MEASURE_CPU"):
		FileAccess.open(OS.get_environment("DEFI_COOP_DIR").path_join("perf-start"),FileAccess.WRITE).store_string(str(OS.get_process_id()))
	var begin := Time.get_ticks_usec()
	var prev := begin
	while prev-begin < 25000000 or times.size()<100:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		min_scale = minf(min_scale,get_viewport().scaling_3d_scale)
		times.append((now-prev)*0.001)
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
		prev = now
	times.sort()
	draws.sort()
	physics.sort()
	gpu.sort()
	if OS.has_environment("DEFI_MEASURE_CPU"):
		FileAccess.open(OS.get_environment("DEFI_COOP_DIR").path_join("perf-end"),FileAccess.WRITE).store_string("done")
	var n := times.size()
	var metrics := {"version":OS.get_environment("DEFI_COOP_VERSION"),"renderer":RenderingServer.get_video_adapter_name(),"viewport":str(get_viewport().get_visible_rect().size),"slots":str(lobby.get("_lobby").get("slots")),"map":game.get("cfg").get("map_seed"),"soldiers":game.get("soldiers").size(),"vehicles":game.get("vehicles").size(),"frames":n,"fps":n*1000000.0/(prev-begin),"median_ms":times[n/2],"p95_ms":times[int(n*0.95)],"draw_calls":draws[n/2],"physics_ms":physics[n/2]}
	metrics["room_physics_hz"]=Engine.physics_ticks_per_second
	metrics["room_max_steps"]=Engine.max_physics_steps_per_frame
	metrics["sim_ratio"]=(float(game.get("sim_time"))-sim_begin)*1000000.0/(prev-begin)
	metrics["within_33ms_pct"] = 100.0*times.bsearch(1000.0/30.0)/n
	metrics["pose_budget"] = game.has_meta("community_reduce_pose")
	metrics["tick_workers"] = TickCrew.tasks
	metrics["ticks_processed_in_crew"] = TickCrew.ticked
	metrics["pose_workers"] = PoseCrew.tasks
	metrics["poses_processed_in_crew"] = PoseCrew.crewed
	metrics["min_scale"] = min_scale
	metrics["sun"] = game.get("_sun").shadow_enabled
	metrics["zoom"] = game.get("_cam_zoom")
	metrics["gpu_ms"] = gpu[n/2]
	print("PERF274 ",JSON.stringify(metrics))
	if OS.has_environment("DEFI_PERF_PROFILE") or OS.has_environment("DEFI_MEASURE_CPU"):
		game.set("_prof_on",true)
		game.set("_prof_since",Time.get_ticks_usec())
		game.get("_prof").clear()
		var until_ms := Time.get_ticks_msec()+2200
		var frames0 := Engine.get_process_frames()
		var phys0 := Engine.get_physics_frames()
		var start_us := Time.get_ticks_usec()
		while Time.get_ticks_msec()<until_ms: await get_tree().process_frame
		print("COST277 frames=",Engine.get_process_frames()-frames0," steps=",Engine.get_physics_frames()-phys0," us=",Time.get_ticks_usec()-start_us," hz=",Engine.physics_ticks_per_second)
		print("PROFILE274 ",JSON.stringify(game.get("_prof"))," native preset=",game.get("quality").get("preset"))
		game.set("_prof_on",false)
		if OS.has_environment("DEFI_MEASURE_CPU"):
			process_mode = Node.PROCESS_MODE_ALWAYS
			var tree := get_tree()
			for phase: String in ["live","paused","live_no_draw","live_restored"]:
				tree.paused = phase=="paused"
				RenderingServer.render_loop_enabled = phase!="live_no_draw"
				for warm in 4: await tree.process_frame
				var stamp := Time.get_ticks_usec()
				var frames := Engine.get_process_frames()
				var sim0 := float(game.get("sim_time"))
				var units0: int = TickCrew.ticked
				while Time.get_ticks_usec()-stamp < 3000000: await tree.process_frame
				var elapsed := float(Time.get_ticks_usec()-stamp)*0.000001
				print("PHASE277 ",phase," fps=",(Engine.get_process_frames()-frames)/elapsed," sim_seconds=",float(game.get("sim_time"))-sim0," unit_ticks=",TickCrew.ticked-units0)
	get_tree().quit()

# Four real-time windows in one battle. Start on the actual default so native
# pacing has already adapted to load before exercising the room override.
func _paired_clock(game: Node,lobby: Node) -> void:
	var battle: Node = lobby.get("_battle")
	var pivot: Node3D = game.get("_cam_pivot")
	var origin := pivot.position
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view,true)
	var default_cap := 0
	if battle.get("_cadence_enabled"): push_error("Room unexpectedly enabled cadence"); get_tree().quit(1); return
	for enabled: bool in [false,true,true,false]:
		if enabled: battle.set("_cadence_enabled",true)
		else: battle.call("end_cadence")
		for i in 32: await get_tree().process_frame
		var frames := PackedFloat32Array()
		var gpu := PackedFloat32Array()
		var draw := PackedFloat32Array()
		var max_drift := 0.0
		var min_scale := 1.0
		var sim := float(game.get("sim_time"))
		var t0 := Time.get_ticks_usec()
		var last := t0
		var start_units := [game.get("soldiers").size(),game.get("vehicles").size()]
		var hz := Engine.physics_ticks_per_second
		var cap := Engine.max_physics_steps_per_frame
		if not enabled and default_cap==0: default_cap=cap
		if (enabled and (hz!=20 or cap!=1)) or (not enabled and (hz!=30 or cap!=default_cap)): push_error("Unexpected benchmark clock "+str([enabled,hz,cap])); get_tree().quit(1); return
		while last-t0 < 15000000:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			frames.append((now-last)*0.001)
			draw.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			min_scale=minf(min_scale,get_viewport().scaling_3d_scale)
			max_drift=maxf(max_drift,pivot.position.distance_to(origin))
			if absf(float(game.get("_cam_zoom"))-72.0)>0.01 or max_drift>0.25 or Engine.physics_ticks_per_second!=hz or Engine.max_physics_steps_per_frame!=cap:
				push_error("Camera/clock drift "+str([game.get("_cam_zoom"),max_drift,hz,cap]));get_tree().quit(1);return
			last=now
		frames.sort()
		draw.sort()
		gpu.sort()
		var results := {"enabled":enabled,"hz":hz,"cap":cap,"frames":frames.size(),"seconds":(last-t0)*0.000001,"fps":frames.size()*1000000.0/(last-t0),"p95_ms":frames[int(0.95*frames.size())],"ratio":(float(game.get("sim_time"))-sim)*1000000.0/(last-t0),"start_units":start_units,"end_units":[game.get("soldiers").size(),game.get("vehicles").size()],"draws":draw[draw.size()/2],"gpu_ms":gpu[gpu.size()/2],"zoom":game.get("_cam_zoom"),"drift":max_drift,"min_scale":min_scale}
		print("PAIR278 ",JSON.stringify(results))
	get_tree().quit()

func _cadence_trial(game: Node) -> void:
	var old_hz := Engine.physics_ticks_per_second
	var limit := Engine.max_physics_steps_per_frame
	var hold: int=game.get_script().get("live_hz_hold")
	game.call("look_at_ground",(game.call("_home",0)+game.call("_home",1))*0.5)
	game.set("_cam_zoom",72.0)
	game.call("set_showcase_view",72.0,0.0)
	for spec: Vector2i in [Vector2i(30,limit),Vector2i(30,1),Vector2i(24,1),Vector2i(20,1),Vector2i(30,limit),Vector2i(20,1),Vector2i(24,1),Vector2i(30,1),Vector2i(30,limit)]:
		game.get_script().set("live_hz_hold",spec.x)
		Engine.physics_ticks_per_second=spec.x
		Engine.max_physics_steps_per_frame=spec.y
		for warm in 4: await get_tree().process_frame
		var start := Time.get_ticks_usec()
		var sim := float(game.get("sim_time"))
		var last := start
		var times := PackedFloat32Array()
		while last-start<3000000:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			times.append((now-last)/1000.0)
			last=now
		times.sort()
		print("CLOCK278 ",spec," fps=",times.size()*1000000.0/(last-start)," p95=",times[int(times.size()*0.95)]," ratio=",(float(game.get("sim_time"))-sim)*1000000.0/(last-start))
	game.get_script().set("live_hz_hold",hold)
	Engine.physics_ticks_per_second=old_hz
	Engine.max_physics_steps_per_frame=limit

# Test only, never installed in the user's game.
func _worker_trial(game: Node) -> void:
	var tick_orig := TickCrew.tasks
	var pose_orig := PoseCrew.tasks
	game.call("look_at_ground",(game.call("_home",0)+game.call("_home",1))*0.5)
	game.set("_cam_zoom",72.0)
	game.call("set_showcase_view",72.0,0.0)
	for workers: int in [-1,2,4,1,-1,1,4,2,-1]:
		TickCrew.tasks = workers
		PoseCrew.tasks = workers
		for warm in 4: await get_tree().process_frame
		var begin := Time.get_ticks_usec()
		var sim := float(game.get("sim_time"))
		var last := begin
		var frames := PackedFloat32Array()
		while last-begin < 3000000:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			frames.append((now-last)/1000.0)
			last=now
		frames.sort()
		print("WORK278 ",workers," fps=",frames.size()*1000000.0/(last-begin)," p95=",frames[int(0.95*frames.size())]," sim_ratio=",(float(game.get("sim_time"))-sim)*1000000.0/(last-begin)," men=",game.get("soldiers").size())
	TickCrew.tasks=tick_orig
	PoseCrew.tasks=pose_orig

func field(game: Node,rein: Object,test: Node) -> void:
	var home: Vector3 = game.call("_home",0)
	var front: Vector3 = game.call("inward_of",0)
	var supply: Node = game.get("supply")
	var cmd: Node = game.get("command")
	var ids: Dictionary = cmd.get_script().get_script_constant_map().Tool
	var mode := load("res://scripts/modes/infantry_mode.gd") as Script
	var ui := load("res://scripts/ui/hull_readout.gd") as Script
	var ok := true
	for kind: int in [10001,10002,Vehicle.Kind.LEOPARD,Vehicle.Kind.T90,Vehicle.Kind.T72]:
		var team := 0 if kind>=10000 else 1
		var v: Node = rein.call("_spawn_vehicle",game,team,kind,home+front*65)
		var reload_s := float({10001:7.3,10002:5.9,Vehicle.Kind.LEOPARD:6.7,Vehicle.Kind.T90:7.6,Vehicle.Kind.T72:7.6}[kind])
		var russian := kind in [Vehicle.Kind.T90, Vehicle.Kind.T72]
		var reverse := float(v.get("REVERSE_SPEED")[v.get("kind")])*float(v.get_meta("community_reverse_scale",1.0))
		v.call("_fire")
		print("TANK274 ",kind," hp=",v.get("hp")," range=",v.call("hull_reach")," reload=",ui.call("gun_reload",v)," reverse=",reverse," field=",v.has_meta("community_cross_country"))
		ok = ok and is_equal_approx(float(v.get("_reload_t")),reload_s) and is_equal_approx(float(ui.call("gun_reload",v)),reload_s) and v.call("hull_reach")==200.0 and (not russian or (v.get("hp")==340.0 and is_equal_approx(reverse,1.0)))
	var factor := float(supply.call("price_factor",0))
	var skirmish := load("res://scripts/modes/skirmish_balance.gd") as Script
	var old_economy: bool = skirmish.get("economy")
	var old_mode: bool = mode.get("on")
	skirmish.set("economy",false)
	for active: bool in [false,true]:
		mode.set("on",active)
		for spec: Array in [["T90",684],["T72",790],["BMP",480],["KOZAK",210],["ARTILLERY",641],["BLACKHAWK",0]]:
			var tool: int = ids[spec[0]]
			var expected := float(mode.call("price",tool,spec[1])) if spec[1]!=0 else float(RtsSettings.cost(tool))
			expected = roundf(expected*factor*(1.5 if spec[0]=="ARTILLERY" else 1.0))
			var quote := float(cmd.call("price_of",tool))
			print("PRICE274 ",spec[0]," mode=",active," quote=",quote," expected=",expected)
			ok = ok and quote==expected and supply.call("unit_price",0,tool)==expected
	skirmish.set("economy",old_economy)
	mode.set("on",old_mode)
	var grad_quote: float = supply.call("unit_price",1,ids.GRAD)
	var grad_base: float = RtsSettings.cost(ids.GRAD)
	print("GRAD274 stock price=",grad_base," final=",grad_quote)
	ok = ok and grad_quote==roundf(grad_base*1.10*float(supply.call("price_factor",1)))
	supply.call("credit",0,15000.0)
	var bases: Array[Node3D] = []
	for base in supply.get("fobs"):
		if base.get("team")==0 and base.get("force")==cmd.get("force"):
			bases.append(base)
	var battle: Node = test.get("lobby").get("_battle")
	for kind: int in [Facility.Kind.BARRACKS,Facility.Kind.FACTORY,Facility.Kind.RESEARCH]:
		var facility: Node = battle.call("_place_shed",game,supply,game.get("rts_commander"),bases,0,kind)
		if facility:
			facility.set("force",cmd.get("force"))
			facility.set("built",true)
	var quoted: float = cmd.call("price_of",ids.BMP)
	var before: float = supply.call("balance",0)
	var purchased: bool = cmd.call("_buy_unit_now",ids.BMP,false,false)
	var paid := before-float(supply.call("balance",0))
	print("BUY274 BMP accepted=",purchased," charged=",paid," quote=",quoted," locked=",cmd.call("tool_locked",ids.BMP))
	ok = ok and purchased and paid==quoted
	var grad: Node = rein.call("_spawn_vehicle",game,1,Vehicle.Kind.GRAD,home+front*80)
	var rack: Node = grad.get("launcher")
	print("GRAD274 ",rack.call("reach_max")," / ",rack.call("round_gap")," / ",rack.call("min_sheaf"))
	ok = ok and rack.call("reach_max")==220.0 and rack.call("round_gap")==0.75 and rack.call("min_sheaf")==28.0
	var tos: Node = rein.call("_spawn_vehicle",game,1,Vehicle.Kind.TOS,home+front*84)
	var launcher: Node = tos.get("launcher")
	launcher.set("plan",[{"at":home+front*160,"r":12.0,"n":1,"k":0},{"at":home+front*162,"r":12.0,"n":1,"k":1}])
	launcher.call("_begin_plan")
	var deadline := float(launcher.get_meta("community_aim_ready",-1))
	var wait_time := deadline-float(game.get("sim_time"))
	await get_tree().physics_frame
	launcher.set("_point",1)
	launcher.call("_begin_point")
	print("TOS274 aim=",wait_time," second deadline unchanged=",deadline==launcher.get_meta("community_aim_ready"))
	ok = ok and is_equal_approx(wait_time,1.5) and deadline==launcher.get_meta("community_aim_ready")
	for preset in [8,6,2]:
		var heli: Node3D = game.call("spawn_helicopter",0,home+front*(30+preset*3),Vector3.INF,Vehicle.Kind.BLACKHAWK)
		var sq: Node = rein.call("_spawn_infantry_squad",game,0,preset,heli.global_position+Vector3.RIGHT*3)
		var men: Array = sq.call("alive")
		cmd.get("selected_men").assign(men)
		var queued: bool = cmd.call("_load",heli)
		var aboard: bool = await test.call("until",func():return men.all(func(b):return b.get("body").get("carrier")==heli),12)
		print("BOARD274 ",preset," queued=",queued," aboard=",heli.get("bay").call("aboard"),"/",men.size()," atgm=",is_instance_valid(men[0].get("body").get("atgm_team"))," mortar=",is_instance_valid(men[0].get("body").get("mortar_team")))
		cmd.call("_unload",heli)
		var out: bool = await test.call("until",func():return men.all(func(b):return b.get("body").get("carrier")==null),12)
		ok = ok and men.size()>0 and queued and aboard and out
	print("FIELD274 PASS=",ok)
	get_tree().quit(0 if ok else 1)
