extends GradRocket

const BURST_HEIGHT := 3.0
const INNER_RADIUS := 16.0
const OUTER_RADIUS := 42.0
const FRAGMENT_DAMAGE := 155.0
const VEHICLE_DAMAGE := 96.0

var proximity := PhysicsRayQueryParameters3D.new()
static var casing: CylinderMesh
static var nose: CylinderMesh
static var body_mat: StandardMaterial3D
static var fin: BoxMesh

func _init() -> void:
	set_meta("community_projectile_tag",-1.0)

func launch(g: Node, by: Node, in_team: int, from: Vector3, vel: Vector3) -> void:
	super.launch(g,by,in_team,from,vel)
	ShellAirburst.warm(g)
	proximity.collision_mask = Soldier.LAYER_WORLD
	proximity.collide_with_areas = false
	proximity.exclude = _ray_exclude

func _build_mesh() -> void:
	super._build_mesh()
	if casing == null:
		casing = CylinderMesh.new()
		casing.height = 1.65
		casing.top_radius = 0.115
		casing.bottom_radius = 0.115
		casing.radial_segments = 8
		nose = CylinderMesh.new()
		nose.top_radius = 0.012
		nose.bottom_radius = 0.115
		nose.height = 0.35
		nose.radial_segments = 8
		body_mat = StandardMaterial3D.new()
		body_mat.albedo_color = Color(0.48,0.52,0.38)
		fin = BoxMesh.new()
		fin.size = Vector3(0.42,0.24,0.035)
	_mesh.mesh = casing
	_mesh.material_override = body_mat
	for i in 3:
		var part := MeshInstance3D.new()
		_mesh.add_child(part)
		part.mesh = nose if i == 0 else fin
		part.position.y = 1.0 if i == 0 else -0.68
		part.rotation.y = PI*0.5 if i == 2 else 0.0
		part.material_override = body_mat
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _flame != null:
		_flame.scale = Vector3(0.55,0.68,0.55)
		_core.scale = _flame.scale

func _tick_projectile(delta: float) -> void:
	if not live: return
	var velocity := _vel - Vector3.UP * _g * delta
	if velocity.y < 0.0:
		var start := global_position
		var finish := start + velocity * delta
		# A translated sweep detects the first actual surface beneath this step.
		# Empty space (including a high apex) cannot operate the proximity fuse.
		proximity.from = start - Vector3.UP * BURST_HEIGHT
		proximity.to = finish - Vector3.UP * BURST_HEIGHT
		var hit := get_world_3d().direct_space_state.intersect_ray(proximity)
		if not hit.is_empty():
			var point: Vector3 = hit.position
			_burst(point + Vector3.UP * BURST_HEIGHT,Vector3.UP)
			return
	super._tick_projectile(delta)

func _burst(at: Vector3, normal: Vector3, on: Object = null) -> void:
	if not live: return
	live = false
	detonated.emit(at,normal)
	if is_instance_valid(_game):
		var ground := at if is_instance_valid(on) else at - Vector3.UP * BURST_HEIGHT
		var seed := int(hash(at) & 0x7fffffff)
		ShellAirburst.burst(_game,at,ground,seed,_vel,not net_cosmetic,0,2.0)
		if not net_cosmetic:
			var owner_unit: Node = shooter if is_instance_valid(shooter) else null
			_game.apply_blast(at,team,owner_unit,INNER_RADIUS,OUTER_RADIUS,FRAGMENT_DAMAGE,VEHICLE_DAMAGE,null,Soldier.FLING_ARTILLERY)
	queue_free()
