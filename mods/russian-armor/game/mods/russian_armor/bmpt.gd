extends "res://scripts/vehicles/vehicle.gd"

# Outside the range used by the native cosmetic variant generator.
const BMPT_VARIANT := 12075
const CANNON_MAGAZINE := 60
const CANNON_BURST_MIN := 12
const CANNON_BURST_MAX := 18
const CANNON_RELOAD_FACTOR := 0.75
const CANNON_TRAVERSE_FACTOR := 1.65
const CANNON_BURST_PAUSE_FACTOR := 0.4
const CANNON_INTERVAL_FACTOR := 0.85
const ATGM_VOLLEY := 2
const ATGM_STOCK := 4
const GRENADE_STOCK := 60
const GRENADE_MIN_RANGE := 12.0
const GRENADE_MAX_RANGE := 65.0
const GRENADE_PAIRS := 3
const GRENADE_PAIR_GAP := 0.23
const GRENADE_BURST_GAP := 1.35

static var shared_model: PackedScene
var mount_visual: Node3D
var barrel_visual: Node3D
var cannon_exits: Array[Marker3D] = []
var grenade_exits: Array[Node3D] = []
var grenade_wait := 0.0
var grenade_pairs_left := 0
var grenade_target: Node3D
var spare_grenades := GRENADE_STOCK
var missile_mount := 0
var grenade_rounds: int:
	get: return int(hull_ammo.shells) if hull_ammo != null else spare_grenades

func setup(g: Node, in_kind: int, in_team: int, at: Vector3, facing: Vector3) -> void:
	variant = BMPT_VARIANT
	set_meta("community_ifv_magazine", CANNON_MAGAZINE)
	set_meta("community_ifv_burst_min", CANNON_BURST_MIN)
	set_meta("community_ifv_burst_max", CANNON_BURST_MAX)
	set_meta("community_ifv_traverse", CANNON_TRAVERSE_FACTOR)
	set_meta("community_ifv_burst_pause", CANNON_BURST_PAUSE_FACTOR)
	super.setup(g,in_kind,in_team,at,facing)
	if hull_ammo != null:
		hull_ammo.tows_max = ATGM_STOCK
		hull_ammo.tows = ATGM_STOCK
		hull_ammo.shells_max = GRENADE_STOCK
		hull_ammo.shells = GRENADE_STOCK
	_setup_model()

func label() -> String:
	return "BMPT Terminator"

func max_hp() -> float:
	return 340.0

func ricochet_chance(from: Vector3) -> float:
	if has_meta("plate296") or dead or armour_multiplier(from) != FACE_FRONT:
		return 0.0
	return float(RICOCHET_CHANCE[Kind.T72]) * pow(RICOCHET_FATIGUE, float(deflections()))


func _setup_model() -> void:
	if shared_model == null:
		var path: String = get_script().resource_path.get_base_dir().path_join("bmpt.glb")
		var doc := GLTFDocument.new()
		var gltf := GLTFState.new()
		if doc.append_from_file(path,gltf) != OK: return
		var source := doc.generate_scene(gltf)
		if source == null: return
		var packed := PackedScene.new()
		var ok := packed.pack(source)
		source.free()
		if ok != OK: return
		shared_model = packed
	var model := shared_model.instantiate() as Node3D
	var holder := Node3D.new()
	holder.name = "BMPT"
	add_child(holder)
	holder.add_child(model)
	holder.rotation.y = PI * 0.5
	var bounds := AABB()
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var local := (holder.global_transform.affine_inverse() * part.global_transform) * part.get_aabb()
		bounds = bounds.merge(local) if bounds.has_volume() else local
	var scale_k := 3.5 / maxf(bounds.size.z,0.01)
	holder.scale = Vector3.ONE * scale_k
	holder.position = -(holder.basis * Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z))
	mount_visual = model.find_child("Tourelle_01*",true,false) as Node3D
	barrel_visual = model.find_child("Axe_Canon_01*",true,false) as Node3D
	for side in [0.16,-0.16]:
		var exit := Marker3D.new()
		_mg.add_child(exit)
		exit.position = Vector3(float(side),0.3,-2.8)
		cannon_exits.append(exit)
	for pattern in ["Canon_03*","Canon_04*"]:
		var exit := model.find_child(pattern,true,false) as Node3D
		if exit != null: grenade_exits.append(exit)
	var stock := get_node_or_null("Model") as Node3D
	if stock != null:
		stock.hide()
		# Native death can detach a mesh from its hidden parent.
		for donor: MeshInstance3D in stock.find_children("*","MeshInstance3D",true,false):
			donor.layers = 0

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if is_instance_valid(mount_visual):
		mount_visual.rotation.y = _mg_yaw
	if is_instance_valid(barrel_visual):
		barrel_visual.rotation.z = _mg_pitch

func _ifv_fire(at: Vector3) -> void:
	if cannon_exits.size() != 2:
		super._ifv_fire(at)
	else:
		var original := _mg_muzzle
		var shots := mini(_mg_left, cannon_exits.size()) if _mg_left > 0 else cannon_exits.size()
		for index in shots:
			if _mg_belt <= 0: break
			_mg_muzzle = cannon_exits[index]
			var old_pos := _mg_muzzle.position
			_mg_muzzle.position.z = -minf(2.8, global_position.distance_to(at)*0.45)
			super._ifv_fire(at)
			_mg_muzzle.position = old_pos
		_mg_muzzle = original
	_mg_cd *= CANNON_INTERVAL_FACTOR
	if _mg_belt == 0:
		_mg_reload *= CANNON_RELOAD_FACTOR


func _tow_point() -> Vector3:
	var origin := super._tow_point()
	if missile_mount != 0 and is_instance_valid(_mg):
		origin += _mg.global_basis.x.normalized() * 0.55 * missile_mount
	return origin


func _fire_tow(at: Vector3) -> void:
	if dead or net_puppet or hull_ammo == null:
		return
	for shot in mini(ATGM_VOLLEY, int(hull_ammo.tows)):
		missile_mount = -1 if shot == 0 else 1
		super._fire_tow(at)
	missile_mount = 0


func grenade_range() -> float:
	return GRENADE_MAX_RANGE * IndirectReach.k


func _ifv_tick(delta: float) -> void:
	super._ifv_tick(delta)
	if dead or net_puppet:
		return
	grenade_wait = maxf(0.0, grenade_wait - delta)
	if grenade_wait > 0.0 or grenade_rounds <= 0:
		return
	if grenade_pairs_left == 0:
		grenade_target = _mg_target
		grenade_pairs_left = GRENADE_PAIRS
	if not is_instance_valid(grenade_target) or grenade_target.get("dead") or grenade_target.get("downed"):
		grenade_pairs_left = 0
		return
	var mark := grenade_target.global_position
	var distance := global_position.distance_to(mark)
	if distance < GRENADE_MIN_RANGE or distance > grenade_range():
		grenade_pairs_left = 0
		return
	_launch_grenades(mark)
	grenade_pairs_left -= 1
	grenade_wait = GRENADE_PAIR_GAP if grenade_pairs_left > 0 else GRENADE_BURST_GAP


func _launch_grenades(mark: Vector3) -> void:
	if net_puppet or dead: return
	for exit in grenade_exits:
		if grenade_rounds <= 0: break
		var origin := exit.global_position
		var arc := Grenade.make_arc_at(origin,mark,32.0,42.0 * sqrt(IndirectReach.k))
		if arc.is_zero_approx(): continue
		var horizontal := Vector2(arc.x,arc.z).length()
		var span := Vector2(mark.x-origin.x,mark.z-origin.z).length()
		var round_node := Grenade.new()
		game.add_child(round_node)
		round_node.launch(game,self,team,origin,arc,span/maxf(horizontal,0.1)+0.12)
		if hull_ammo != null:
			hull_ammo.spent_main()
		else:
			spare_grenades -= 1
