extends Node

var impacts: Array = []
var centres := {}
var fig_calls := {}
var game: Node
var folder: String

func _seen_projectile(n: Node) -> void:
	if n.has_signal("detonated"):
		n.connect("detonated",func(at: Vector3,_normal: Vector3):
			var id := n.get_instance_id()
			if centres.has(id):
				var data: Array = centres[id]
				impacts.append([data[0],Vector2(at.x,at.z).distance_to(data[1]),data[2]]))

func run(test: Node) -> void:
	var lobby: Node=test.get("lobby")
	game=test.get("game")
	folder=test.get("dir")
	lobby.get("_port").value=test.get("port")
	lobby.call("_host")
	lobby.get("_lobby").call("set_slot",1,1)
	lobby.call("_choose_faction",2,0)
	lobby.get("_grace").value=0
	lobby.call("_setup_changed")
	lobby.call("_toggle_ready")
	var why: String=lobby.call("_start_problem",lobby.call("_waiting_peers"))
	if not why.is_empty():
		test.call("fail",why)
		return
	await lobby.call("_start")
	get_tree().paused=false
	var rein: Object=get_tree().root.find_child("Mod*_ai_grace",false,false).get("_reinforcements")
	var china:=get_tree().root.find_child("Mod*_china_armor_preview",false,false)
	var team:=int(game.get("player_team"))
	var home: Vector3=game.call("_home",team)
	var front: Vector3=game.call("inward_of",team)
	var models:= {}
	for id in range(10001,10010):
		if rein.call("summon",game,true,id)!="":
			test.call("fail","summon "+str(id))
			return
		models[id]=game.get("vehicles").back()
	await get_tree().create_timer(1.1).timeout
	var readout:=load("res://scripts/ui/hull_readout.gd") as Script
	var card_ok:=true
	for v: Node in models.values():
		var vm: Dictionary=readout.call("vm",v,game)
		var key: String=v.get("china_type")
		var good: bool=vm.name==china.call("_title",key) and vm.photo==china.get("_icons").get(key) and vm.photo!=null
		card_ok=card_ok and good
		print("CARD273 ",key," ",vm.name," correct=",good)
	var foreign: Node=rein.call("_spawn_vehicle",game,1-team,Vehicle.Kind.T72,game.call("_home",1-team))
	var stock_name: String=readout.call("name_of",foreign.get("kind"),game.call("faction_of",1-team))
	card_ok=card_ok and readout.call("hull_name",foreign)==stock_name and not foreign.has_meta("community_card_model")
	var aa_hull: Node3D=models[10004]
	var aa: Node=aa_hull.get("aad")
	var start:=home+front*120
	aa_hull.global_position=start
	var sq: Node=rein.call("_spawn_infantry_squad",game,1-team,0,start+front*43)
	for brain: Node in sq.call("alive"):
		brain.set_physics_process(false)
		brain.get("body").set("hp",10000.0)
	var seen: bool=await test.call("until",func():return aa.call("_ground_pick")!=null,8)
	var before:=int(aa.get("rounds_fired"))
	var ground: bool=await test.call("until",func():return int(aa.get("ground_bursts"))>0 and int(aa.get("rounds_fired"))>before,9)
	print("FLAK273 visible=",seen," burst=",ground," fired=",aa.get("rounds_fired")," enabled=",aa.get("enabled")," stage=",aa.get("stage_hold")," gun_count=",aa.get("_guns").size())
	var ordered: Node=aa.call("_ground_pick")
	var manual:=false
	if is_instance_valid(ordered):
		aa.set("rounds",int(aa.get("max_rounds")/5))
		before=int(aa.get("rounds_fired"))
		aa_hull.call("attack",ordered)
		manual=await test.call("until",func():return aa.get("ground_t")==ordered and int(aa.get("rounds_fired"))>before,6)
	print("FLAK273 manual_low_ammo=",manual," ammo=",aa.get("rounds"))
	var grad: Node3D=rein.call("_spawn_vehicle",game,team,Vehicle.Kind.GRAD,home+front*49)
	var rockets: Node=grad.get("launcher")
	var guns: Node=models[10007].get("launcher")
	get_tree().node_added.connect(_seen_projectile)
	var max_ratio:=0.0
	for pair: Array in [["howitzer_launcher","_aim_point_heavy"],["bm13_launcher","_aim_point"],["tos_launcher","_aim_tos"],["scud_launcher","_aim_point_scud"],["mortar_team","_aim_point"]]:
		var mortar: bool=pair[0]=="mortar_team"
		var src: Script=load("res://scripts/%s/%s.gd" % ["units" if mortar else "vehicles",pair[0]])
		var sampler:=src.new() as Node
		add_child(sampler)
		sampler.set_physics_process(false)
		sampler.set("game",game)
		if mortar: sampler.set("no1",sq.call("alive")[0].get("body"))
		else: sampler.set("veh",grad)
		var centre:=grad.global_position+front*140
		var radius:=float(sampler.call("min_sheaf"))
		sampler.set("target",centre)
		sampler.set("sheaf",radius)
		var max_offset:=0.0
		for j in 128:
			var p: Vector3=sampler.call(pair[1])
			max_offset=maxf(max_offset,Vector2(p.x-centre.x,p.z-centre.z).length())
		max_ratio=maxf(max_ratio,max_offset/radius)
		print("AREA273 ",pair[0]," radius=",radius," far=",max_offset)
		sampler.queue_free()
	for launcher: Node in [guns,rockets]:
		var hull: Node3D=launcher.get("veh")
		var centre:=hull.global_position+front*140
		var radius:=float(launcher.call("min_sheaf"))
		launcher.set("target",centre)
		launcher.set("sheaf",radius)
		var method: String="_aim_point_heavy" if launcher==guns else "_aim_point"
		var bias: String="_mission_bias" if launcher==guns else "_bias"
		launcher.set(bias,front*radius*0.6)
		var far:=0.0
		for j in 128:
			var p: Vector3=launcher.call(method)
			far=maxf(far,Vector2(p.x-centre.x,p.z-centre.z).length())
		max_ratio=maxf(max_ratio,far/radius)
		print("SHEAF273 ",method," radius=",radius," max=",far)
		for j in 3:
			var record:=func(child: Node):
				if child.has_signal("detonated"):
					centres[child.get_instance_id()]=[method,Vector2(centre.x,centre.z),radius]
			get_tree().node_added.connect(record)
			launcher.call("_fire_heavy" if launcher==guns else "_fire_one")
			get_tree().node_added.disconnect(record)
	var callback: Callable=Engine.get_meta("community_china_figure")
	Engine.set_meta("community_china_figure",func(ci,e,o,box,mid,ink):
		var ok: bool=callback.call(ci,e,o,box,mid,ink)
		if ok: fig_calls[e.hull.get("china_type")]=true
		return ok)
	var figures_ok:=true
	if DisplayServer.get_name()!="headless":
		figures_ok=await capture(models)
	await test.call("until",func():return impacts.size()>=6,25)
	Engine.set_meta("community_china_figure",callback)
	print("IMPACT273 ",impacts," rendered figures=",fig_calls.keys())
	var impact_ok:=impacts.size()>=6
	for hit: Array in impacts:
		impact_ok=impact_ok and float(hit[1])<=float(hit[2])+1.0
	get_tree().quit(0 if card_ok and ground and manual and max_ratio<1.001 and figures_ok and impact_ok else 1)

class Tile extends Control:
	var entry: Dictionary
	var marks: Node
	func _draw() -> void:
		draw_set_transform(Vector2(62,70),0,Vector2.ONE*2)
		marks.call("paint_on",self,entry,false)

func capture(models: Dictionary) -> bool:
	var marks: Node=game.get("command").get("_unit_marks")
	for i in 240:
		if marks.get("sheet")!=null: break
		await get_tree().process_frame
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(1320,1140)
	viewport.disable_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var backdrop:=ColorRect.new()
	backdrop.color=Color("404849")
	backdrop.size=Vector2(viewport.size)
	viewport.add_child(backdrop)
	var readout:=load("res://scripts/ui/hull_readout.gd") as Script
	var card_script:=load("res://scripts/ui/hull_card.gd") as Script
	var index:=0
	for v: Node in models.values():
		var tile:=Tile.new()
		viewport.add_child(tile)
		tile.marks=marks
		tile.size=Vector2(110,90)
		tile.position=Vector2((index%3)*440,(index/3)*380)
		tile.entry={"hull":v,"faction":0,"fig":&"tank","kind":v.get("kind")}
		var card:=card_script.new() as Control
		viewport.add_child(card)
		card.call("show_hull",readout.call("vm",v,game))
		card.scale=Vector2.ONE*0.75
		card.position=tile.position+Vector2(104,0)
		index+=1
	for i in 4: await RenderingServer.frame_post_draw
	var picture:=viewport.get_texture().get_image()
	var ok:=picture!=null and not picture.is_empty() and picture.save_png(folder.path_join("cards-v273.png"))==OK
	if ok:
		var white:=0
		for y in range(0,80):
			for x in range(12,105):
				if picture.get_pixel(x,y).get_luminance()>0.65: white+=1
		ok=white>50
		print("BADGE273 bright pixels on first badge=",white)
	return ok and fig_calls.size()==9
