extends "res://scripts/vehicles/vehicle.gd"

# Visual adapted from Muhamad Mirza Arrafi's T-64 MBT, CC BY 4.0.
const ID := 12874
const HEALTH := 260.0
static var cached: PackedScene
var mount: Node3D
var tube: Node3D

func _init() -> void:
	variant = ID
	set_meta("community_t64",true)

func label() -> String:
	return "T-64"

func max_hp() -> float:
	return HEALTH

func setup(g: Node, _kind: int, side: int, at: Vector3, heading: Vector3) -> void:
	super.setup(g, Kind.T72, side, at, heading)
	if cached==null:
		var doc:=GLTFDocument.new()
		var state:=GLTFState.new()
		if doc.append_from_file(get_script().resource_path.get_base_dir().path_join("t64.glb"),state)!=OK:
			return
		var root:=doc.generate_scene(state)
		if root==null:return
		var scene:=PackedScene.new()
		var result:=scene.pack(root)
		root.free()
		if result!=OK:return
		cached=scene
	var model:=cached.instantiate() as Node3D
	mount=model.find_child("Turret64",true,false) as Node3D
	tube=model.find_child("Barrel64",true,false) as Node3D
	if mount==null or tube==null:
		model.free()
		return
	model.name="T64Visual"
	add_child(model)
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		for i in mesh.mesh.get_surface_count():
			var mat:=mesh.get_active_material(i) as StandardMaterial3D
			if mat!=null:
				mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				mat.metallic_specular=0.24
	var original:=get_node_or_null("Model") as Node3D
	if original != null:
		original.hide()
		# Native death can detach a mesh from its hidden parent.
		for donor: MeshInstance3D in original.find_children("*","MeshInstance3D",true,false):
			donor.layers = 0
	_sync_pose()

func _sync_pose() -> void:
	if not is_instance_valid(mount):return
	mount.rotation.y=_turret_yaw
	if gun_lay!=null and is_instance_valid(gun_lay.gun):
		tube.rotation.x=gun_lay.gun.rotation.x
	tube.position.z=-1.07+_recoil*0.2

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not dead:_sync_pose()
