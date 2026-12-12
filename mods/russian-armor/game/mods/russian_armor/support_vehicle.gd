extends "res://scripts/vehicles/vehicle.gd"

const HIMARS := 12871
const D30 := 12873
const PANTSIR := 12872
const PANTSIR_MISSILE_RANGE_FACTOR := 1.6
static var models: Dictionary = {}
var extra_guns: AirDefence
var visual_turret: Node3D
var visual_barrel: Node3D
var gun_pivot: Node3D
var turret_rest := Basis.IDENTITY
var barrel_rest := Basis.IDENTITY
var turret_axis := Vector3.UP
var barrel_axis := Vector3.RIGHT
var visual_radar: Node3D
var radar_rest := Basis.IDENTITY
var radar_axis := Vector3.UP

func configure(id: int) -> void:
	variant = id
	set_meta("community_himars" if id == HIMARS else ("community_d30" if id == D30 else "community_pantsir"), true)
	set_meta("community_card_title", label())

func himars_reach() -> float:
	return 280.0 * IndirectReach.k

func label() -> String:
	return "M142 HIMARS" if variant == HIMARS else ("D-30" if variant == D30 else "Pantsir-S1")

func setup(g: Node, _kind: int, side: int, at: Vector3, heading: Vector3) -> void:
	super.setup(g, Kind.GRAD if variant == HIMARS else (Kind.ARTILLERY if variant == D30 else Kind.SAM), side, at, heading)
	if variant == HIMARS and launcher != null:
		launcher.rounds = launcher.full_rounds()
	_mount_visual()
	if variant == PANTSIR:
		if is_instance_valid(aad):
			aad.spec = aad.spec.duplicate()
			aad.spec["reach"] = float(aad.spec["reach"]) * PANTSIR_MISSILE_RANGE_FACTOR
		gun_pivot = Node3D.new()
		add_child(gun_pivot)
		gun_pivot.position.y = 2.0
		for suffix: String in ["L","R"]:
			var gun := Node3D.new()
			gun.name = "Gun" + suffix
			gun_pivot.add_child(gun)
			gun.position.x = -0.7 if suffix == "L" else 0.7
			var barrel := Node3D.new()
			barrel.name = "Barrel" + suffix
			gun.add_child(barrel)
			var muzzle := Marker3D.new()
			muzzle.name = "Muzzle" + suffix
			barrel.add_child(muzzle)
			muzzle.position.z = -2.0
		var saved := _turret
		_turret = gun_pivot
		extra_guns = FLAK_GUNS.new()
		add_child(extra_guns)
		extra_guns.setup(self, g, gun_pivot)
		_turret = saved

func _mount_visual() -> void:
	if not models.has(variant):
		var d := GLTFDocument.new()
		var s := GLTFState.new()
		var file := "himars.glb" if variant == HIMARS else ("d30.glb" if variant == D30 else "pantsir.glb")
		if d.append_from_file(get_script().resource_path.get_base_dir().path_join(file), s) != OK: return
		var node := d.generate_scene(s)
		if node == null: return
		var scene := PackedScene.new()
		var result := scene.pack(node)
		node.free()
		if result != OK: return
		models[variant] = scene
	var holder := Node3D.new()
	if variant == D30:
		if launcher == null or launcher.get("rig") == null: return
		var gun: Node3D = launcher.rig.root
		for original: MeshInstance3D in gun.find_children("*","MeshInstance3D",true,false):
			original.layers = 0
		gun.add_child(holder)
		holder.name = "D30Visual"
	else:
		add_child(holder)
	var model := (models[variant] as PackedScene).instantiate() as Node3D
	holder.add_child(model)
	var bounds := AABB()
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var box := (holder.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
		bounds = bounds.merge(box) if bounds.has_volume() else box
	if not bounds.has_volume(): return
	if variant == D30:
		holder.scale = Vector3.ONE * (5.8 / maxf(bounds.size.x,bounds.size.z))
		holder.position = -(holder.basis * Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z))
		return
	if bounds.size.x > bounds.size.z: holder.rotation.y = PI * 0.5
	holder.scale = Vector3.ONE * ((7.4 if variant == HIMARS else 8.0) / maxf(bounds.size.x,bounds.size.z))
	holder.position = -(holder.basis * Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z))
	visual_turret = model.find_child("Tourelle_01*",true,false) as Node3D
	visual_barrel = model.find_child("Axe_Canon_01*",true,false) as Node3D
	# The imported skeleton has its own local axes. Preserve its original basis.
	if visual_turret != null:
		turret_rest = visual_turret.basis
		turret_axis = (visual_turret.get_parent_node_3d().global_basis.inverse() * global_basis.y).normalized()
	if visual_barrel != null:
		barrel_rest = visual_barrel.basis
		barrel_axis = (visual_barrel.get_parent_node_3d().global_basis.inverse() * global_basis.x).normalized()
		if variant == HIMARS and launcher != null:
			var rack_bounds := AABB()
			for mesh: MeshInstance3D in visual_barrel.find_children("*","MeshInstance3D",true,false):
				var box := (global_transform.affine_inverse()*mesh.global_transform)*mesh.get_aabb()
				rack_bounds = rack_bounds.merge(box) if rack_bounds.has_volume() else box
			if rack_bounds.has_volume():
				var tip := Marker3D.new()
				visual_barrel.add_child(tip)
				tip.global_position = to_global(Vector3(rack_bounds.get_center().x,rack_bounds.get_center().y,rack_bounds.position.z))
				launcher.set("_muzzle",tip)
	visual_radar = model.find_child("Radar_*",true,false) as Node3D
	if visual_radar != null:
		radar_rest = visual_radar.basis
		radar_axis = (visual_radar.get_parent_node_3d().global_basis.inverse()*global_basis.y).normalized()
	var stock := get_node_or_null("Model") as Node3D
	if stock != null:
		stock.hide()
		# Native death can detach a mesh from its hidden parent.
		for donor: MeshInstance3D in stock.find_children("*","MeshInstance3D",true,false):
			donor.layers = 0

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if dead or variant == D30: return
	var yaw := 0.0
	var pitch := 0.0
	if extra_guns != null:
		if not net_puppet:
			extra_guns.tick(delta)
			var cannon_active := is_instance_valid(extra_guns.target) or is_instance_valid(extra_guns.get("ground_t")) or int(extra_guns.get("_salvo_left")) > 0
			yaw = float(extra_guns.get("_yaw")) if cannon_active else float(aad.get("_yaw"))
			pitch = float(extra_guns.get("_pitch")) if cannon_active else float(aad.get("_pitch"))
			# These stock pose channels are already replicated for SAM vehicles.
			_turret_yaw = yaw
			_mg_pitch = pitch
		else:
			yaw = _turret_yaw
			pitch = _mg_pitch
			gun_pivot.rotation.y = yaw
			extra_guns.set("_pitch",pitch)
			extra_guns.net_tick(delta)
		if visual_radar != null:
			visual_radar.basis = Basis(radar_axis,float(aad.get("_radar_yaw"))) * radar_rest
	elif launcher != null:
		yaw = wrapf(float(launcher.get("_yaw")) - PI,-PI,PI)
		pitch = float(launcher.get("_elev"))
	if visual_turret != null:
		visual_turret.basis = Basis(turret_axis,yaw) * turret_rest
	if visual_barrel != null:
		visual_barrel.basis = Basis(barrel_axis,pitch) * barrel_rest
