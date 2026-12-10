extends Node
func run(test: Node) -> void:
	var lobby: Node = test.get("lobby")
	var game: Node = test.get("game")
	lobby.get("_port").value = test.get("port")
	lobby.call("_host")
	lobby.call("_choose_faction",1,0)
	lobby.get("_lobby").call("set_slot",1,1)
	lobby.get("_grace").value = 0
	lobby.call("_setup_changed")
	var picker: OptionButton = lobby.get("_map_picker")
	var pick: Script = lobby.get("_map_pick")
	var cfg: Script = lobby.get("_config")
	var maps: Array = []
	for index in picker.item_count:
		if picker.is_item_disabled(index): continue
		maps.append(picker.get_item_text(index))
		var key := picker.get_item_id(index)
		if key >= 7:
			var trial: Object = cfg.new()
			trial.set("mode",lobby.get("_rts"))
			pick.call("configure",trial,key-7,2)
			if key-7 == 3: picker.select(index)
	print("MAP275 ",maps)
	lobby.call("_map_selected",picker.selected)
	lobby.call("_toggle_ready")
	await lobby.call("_start")
	get_tree().paused=false
	var command: Node = game.get("command")
	var rein: Object = get_tree().root.find_child("Mod*_ai_grace",false,false).get("_reinforcements")
	var home: Vector3 = game.call("_home",0)
	var front: Vector3 = game.call("inward_of",0)
	var ids: Dictionary = command.get_script().get_script_constant_map().Tool
	var supply: Node = game.get("supply")
	var bases: Array[Node3D] = []
	for base in supply.get("fobs"):
		if base.get("team")==0 and base.get("force")==command.get("force"): bases.append(base)
	for kind: int in [Facility.Kind.BARRACKS,Facility.Kind.FACTORY,Facility.Kind.RESEARCH]:
		var shed: Node = lobby.get("_battle").call("_place_shed",game,supply,game.get("rts_commander"),bases,0,kind)
		if shed:
			shed.set("force",command.get("force"))
			shed.set("built",true)
	supply.call("credit",0,20000.0)
	var before_purchase: float = supply.call("balance",0,command.get("force"))
	var bought: bool = command.call("_buy_unit",ids.BRADLEY,false,false)
	print("BUY275 ",Game.faction_of(0)," ",command.call("tool_label",ids.BRADLEY)," ",command.call("tool_available",ids.BRADLEY)," ",bought)
	var v: Node3D = game.call("_spawn_rts_vehicle",0,home+front*52,Vehicle.Kind.BRADLEY,null)
	print("SPAWN275 ",v.get("kind") if v else -1," variant=",v.get("variant") if v else -1," model=",v.get("mount_visual") if v else null)
	if v == null or v.get("variant")!=12075 or v.get("grenade_exits").size()!=2 or v.get("mount_visual")==null:
		test.call("fail","BMPT factory or model");return
	if OS.has_environment("DEFI_BMPT_REPACK"):
		var debit := before_purchase - float(supply.call("balance",0,command.get("force")))
		await check_repack(test,game,command,v,supply,ids,bought,debit)
		return
	if OS.has_environment("DEFI_PREVIEW275"):
		await preview(v)
	var read: Callable = Engine.get_meta("community_vehicle_reader")
	var copy: Node = read.call({"var":12075,"kind":Vehicle.Kind.BRADLEY,"team":0})
	var stock: Node = read.call({"var":2,"kind":Vehicle.Kind.BRADLEY,"team":1})
	var same: bool = v.get_script()==copy.get_script() and stock.get_script()!=copy.get_script()
	copy.free()
	stock.free()
	var initial: int=v.get("_mg_belt")
	var mark:=v.global_position+front*48
	v.call("_ifv_fire",mark)
	v.call("_launch_grenades",mark)
	v.call("_fire_tow",mark)
	var recent := OS.get_environment("DEFI_COOP_VERSION") in ["2.79", "2.80", "2.81"]
	var card_ok := true
	if recent:
		var tank: Node3D = game.call("_spawn_rts_vehicle",0,home+front*70,Vehicle.Kind.T72,null)
		var readout := load("res://scripts/ui/hull_readout.gd") as Script
		var sidebar: Control = (load("res://scripts/ui/rts_sidebar.gd") as Script).new()
		sidebar.set("preview_faction",Faction.Kind.RED)
		var purchase: Texture2D = sidebar.call("_texture_for",ids.BRADLEY)
		sidebar.set("preview_faction",Faction.Kind.BLUE)
		var foreign: Texture2D = sidebar.call("_texture_for",ids.BRADLEY)
		sidebar.free()
		var photo: Texture2D = readout.call("photo_for",v)
		var figure: Texture2D = Engine.get_meta("community_china_trainer").get("_figures").get("bmpt")
		card_ok = purchase!=null and purchase==photo and purchase!=foreign and figure!=null and v.get_meta("community_card_model")=="bmpt"
		var front_bmpt := v.global_position - v.global_basis.z*10.0
		var front_tank := tank.global_position - tank.global_basis.z*10.0
		var defence_ok: bool = v.get("hp")==tank.get("hp") and is_equal_approx(v.call("ricochet_chance",front_bmpt),tank.call("ricochet_chance",front_tank))
		for dir: Vector3 in [Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK]:
			var p1 := v.to_global(dir*10.0)
			var p2 := tank.to_global(dir*10.0)
			defence_ok = defence_ok and v.call("armour_multiplier",p1)==tank.call("armour_multiplier",p2)
		var ammo: Object = v.get("hull_ammo")
		var feed: int = ammo.call("feed")
		v.set("_mg_belt",0)
		v.set("_mg_reload",0.0)
		v.call("_ifv_tick",0.0)
		var reloaded: int = v.get("_mg_belt")
		v.set("_mg_belt",initial-2)
		print("BMPT279 art=",card_ok," armour=",defence_ok," magazine/reload/feed=", [initial,reloaded,feed])
		card_ok = card_ok and defence_ok and initial==60 and reloaded==60 and feed==60
		var b := InputEventKey.new()
		b.physical_keycode = KEY_R
		b.pressed = true
		command.get("selected_vehicles").assign([v])
		command.get("selected_men").clear()
		game.call("_end_intro")
		var ng: Node = game.get("net_game")
		if ng!=null: ng.set("_intro_due",false)
		game.call("look_at_ground",v.global_position)
		game.set("_cam_zoom",36.0)
		game.call("set_showcase_view",36.0,0.0)
		await get_tree().process_frame
		var cam: Camera3D = game.call("view_camera")
		var rear := v.global_position+v.global_basis.z*18.0
		var click_pos := cam.unproject_position(rear)
		command.set("stage_pointer",Vector2(2,2))
		get_viewport().push_input(b,true)
		var reverse: Node = get_tree().root.find_child("Mod*_vehicle_reverse",false,false)
		var armed: bool = reverse.get("_aiming")==command
		var click := InputEventMouseButton.new()
		click.position=click_pos
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=true
		get_viewport().push_input(click,true)
		var routed: bool = v.get("way_back")!=null
		command.set("stage_pointer",Vector2.INF)
		print("REVERSE279 physical key=",armed," clicked route=",routed," processing=",reverse.is_processing_input()," command=",reverse.call("_command")==command," pos=",click_pos)
		card_ok = card_ok and armed and routed
		var before_grenades: int = v.get("grenade_rounds")
		var target_squad: Node = rein.call("_spawn_infantry_squad",game,1,0,v.global_position+front*37)
		var target: Node3D = target_squad.get("members")[0].get("body")
		v.set("_mg_target",target)
		v.set("grenade_target",target)
		v.set("grenade_pairs_left",3)
		v.set("grenade_wait",0.0)
		for i in 3: v.call("_ifv_tick",0.25)
		var burst: int = before_grenades-int(v.get("grenade_rounds"))
		print("GRENADE279 rounds in burst=",burst," cooldown=",v.get("grenade_wait"))
		card_ok = card_ok and burst==6 and is_equal_approx(v.get("grenade_wait"),1.35)
		v.get("hull_ammo").set("shells",before_grenades)
		v.set("_mg_belt",initial-2)
	var health_ok: bool = v.get("hp")==340
	print("BMPT275 model=",v.get("mount_visual").name," cannon=",initial-int(v.get("_mg_belt"))," grenades=",60-int(v.get("grenade_rounds"))," missiles=",v.get("hull_ammo").get("tows")," wire=",same)
	var good: bool = bought and same and health_ok and card_ok and initial-v.get("_mg_belt")==2 and v.get("grenade_rounds")==58 and v.get("hull_ammo").get("tows")==3
	var hull: Node3D=rein.call("_spawn_vehicle",game,0,Vehicle.Kind.BMP,home+front*80)
	var squad: Node=rein.call("_spawn_infantry_squad",game,0,8,hull.global_position-front*(42 if recent else 18))
	var enemy: Node=rein.call("_spawn_infantry_squad",game,1,0,hull.global_position+front*35)
	var men: Array=squad.call("alive")
	for brain in men:
		brain.get("body").set("suppression",0.95)
		brain.get("body").set("seen_t",game.get("sim_time"))
	command.get("selected_men").assign(men)
	var queued:bool=command.call("_load",hull)
	var bay: Node = hull.get("bay")
	var seated: bool = await test.call("until", func():
		var moving: Dictionary = bay.get("_moving")
		return men.all(func(m):
			var body: Node = m.get("body")
			return body.get("carrier") == hull and not moving.has(body)), 40)
	if not seated:
		for b in men:
			var soldier: Node3D=b.get("body")
			print("MISSED275 dead=",soldier.get("dead")," down=",soldier.get("downed")," surrendered=",soldier.get("surrendered")," gap=",soldier.global_position.distance_to(hull.global_position)," claimed=",hull.get("bay").get("claimed").has(soldier)," carrier=",soldier.get("carrier")," state=",b.call("state_name")," moving=",soldier.call("is_moving")," pos=",soldier.global_position," goal=",b.get("_path_goal")," hull=",hull.global_position)
	command.call("_unload",hull)
	var off: bool=await test.call("until",func():return men.all(func(m):return m.get("body").get("carrier")==null),24)
	if not off:
		print("DEBUS279 queue=",bay.get("_exit_queue").size()," inside=",bay.get("inside").size()," moving=",bay.get("_moving").size()," walk=",bay.get("_walk_out").size()," door=",bay.get("door")," door_want=",bay.get("door_want"))
	print("BOARD275 ",men.size()," queued=",queued," aboard=",seated," exited=",off," enemies=",enemy.call("alive").size())
	var quality: Node
	for part in get_tree().root.find_child("Mod*_direct_range",false,false).get_children():
		if part.has_method("_apply_budget"):quality=part
	quality.set("_active",true)
	quality.call("_apply_budget")
	print("GFX275 scale=",game.get_viewport().scaling_3d_scale)
	if not good or not queued or not seated or not off:
		test.call("fail","field checks");return
	print("FIELD275 PASS")
	get_tree().quit()

func preview(v: Node3D) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(960,600)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var model := v.get_node("BMPT").duplicate() as Node3D
	vp.add_child(model)
	var bg := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("343b3e")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.2
	bg.environment = env
	vp.add_child(bg)
	var light := DirectionalLight3D.new()
	vp.add_child(light)
	light.rotation_degrees = Vector3(-48,-32,0)
	light.light_energy = 2.1
	var camera := Camera3D.new()
	vp.add_child(camera)
	camera.position = Vector3(8,5,-9)
	camera.look_at(Vector3(0,1.25,0))
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 6.4
	camera.current = true
	for i in 6: await RenderingServer.frame_post_draw
	var file := OS.get_environment("DEFI_PREVIEW275")
	var img := vp.get_texture().get_image()
	print("CAPTURE275 format=",img.get_format()," size=",img.get_size()," bytes=",img.get_data_size())
	if img.is_compressed(): img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var err := img.save_png(file)
	print("PREVIEW275 ",error_string(err))
	vp.queue_free()


func check_repack(test: Node, game: Node, command: Node, hull: Node3D, supply: Node, ids: Dictionary, bought: bool, debit: float) -> void:
	var tank_price: float = supply.call("unit_price",0,ids.T90)
	var quote: float = command.call("price_of",ids.BRADLEY)
	var stock_before: float = supply.call("unit_price",1,ids.BRADLEY)
	var china: PackedByteArray = Engine.get_meta("community_china_teams")
	Engine.set_meta("community_china_teams",PackedByteArray([0]))
	var base: float = supply.call("unit_price",0,ids.BRADLEY)
	Engine.set_meta("community_china_teams",china)
	print("REPACK PRICE tank=",tank_price," quote=",quote," charged=",debit," bought=",bought," base=",base," other=",stock_before)
	if not bought or quote != roundf(tank_price*1.05) or debit != quote or base == quote:
		test.call("fail","BMPT purchase did not use the quote"); return

	var ranged := get_tree().root.find_child("Mod*_direct_range",false,false)
	command.get("selected_vehicles").assign([hull])
	command.get("selected_men").clear()
	var bands: Dictionary = ranged.call("_vehicle_ranges",hull)
	var reach: float = hull.call("grenade_range")
	var caption := "%s m" % String.num(reach,2)
	ranged.set("_show_rings",true)
	ranged.call("_update_rings",game,command)
	var found := false
	for ring: Node in ranged.get("_rings").values():
		if float(ring.get_meta("radius"))==reach and str(ring.get_meta("caption")).contains(caption):
			found = true
	ranged.set("_show_rings",false)
	ranged.call("_clear_rings")
	ranged.call("_update_details",game,command)
	var label: Label = ranged.get("_ranges")
	print("REPACK RANGE maximum=",reach," ring=",found," panel=",label.text if label else "<missing>")
	if reach != 65.0 or not bands.has(reach) or not found or label == null or not label.visible or not label.text.contains(caption):
		test.call("fail","BMPT grenade range ring or panel missing"); return

	var smooth: Node
	for part in ranged.get_children():
		if part.has_method("_apply_budget"):
			smooth = part
	var sun: DirectionalLight3D = game.get("_sun")
	var previous := sun.shadow_enabled
	var zoom: float = game.get("_cam_zoom")
	var maximum: float = game.call("zoom_max")
	smooth.set("_active",true)
	for distance: float in [maximum,maximum*0.8,maximum]:
		game.set("_cam_zoom",distance)
		game.call("_apply_camera")
		smooth.call("_apply_budget")
		if not sun.shadow_enabled or sun.directional_shadow_max_distance<=0.0:
			test.call("fail","No primary dynamic shadow at zoom "+str(distance)); return
	if DisplayServer.get_name()!="headless":
		for i in 16:
			var distance := maximum if i%2==0 else maximum*0.8
			game.set("_cam_zoom",distance)
			game.set("_zoom_to",distance)
			game.call("_apply_camera")
			smooth.call("_apply_budget")
			await RenderingServer.frame_post_draw
			if not sun.shadow_enabled:
				test.call("fail","Dynamic sun disabled during rendered zoom changes"); return
		print("REPACK RENDER 16 zoom changes with ",RenderingServer.get_video_adapter_name())
	print("REPACK SUN zoom_max=",maximum," enabled=",sun.shadow_enabled," distance=",sun.directional_shadow_max_distance)
	game.set("_cam_zoom",zoom)
	smooth.set("_active",false)
	smooth.call("_restore_effects")
	if sun.shadow_enabled!=previous:
		test.call("fail","Original shadow state did not restore"); return
	print("REPACK PASS")
	get_tree().quit()
