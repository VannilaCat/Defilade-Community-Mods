extends Node

const DECK := 4.04
var _materials: Dictionary = {}


class AccessLadder extends Node3D:
	var lookout: Fob
	var climber: Soldier
	var built: bool:
		get: return is_instance_valid(lookout) and lookout.built
	var fallen: bool:
		get: return not is_instance_valid(lookout) or lookout.hp <= 0.0

	func ladder_foot() -> Vector3:
		return lookout.to_global(Vector3(0.0, 0.04, 2.34))

	func ladder_top() -> Vector3:
		return lookout.to_global(Vector3(0.0, 4.04, 2.34))

	func ladder_head() -> Vector3:
		return lookout.to_global(Vector3(0.0, 4.04, 1.14))

	func ladder_line() -> Dictionary:
		var toward := lookout.global_basis * Vector3.FORWARD
		return {"at": ladder_foot(), "toward": toward, "across": toward.cross(Vector3.UP)}

	func claim_ladder(soldier: Soldier) -> bool:
		if not is_instance_valid(climber) or not climber.traversing_ladder() or climber.dead or climber.downed:
			climber = soldier
		return climber == soldier

	func release_ladder(soldier: Soldier) -> void:
		if climber == soldier:
			climber = null

	func leg(from: Vector3, to: Vector3) -> Dictionary:
		if not built or fallen:
			return {}
		var foot := ladder_foot()
		var head := ladder_head()
		if _near_end(from, foot, 1.9) and _near_end(to, head, 1.7):
			return {"up": true, "tower": self}
		if _near_end(from, head, 1.7) and _near_end(to, foot, 1.9):
			return {"up": false, "tower": self}
		return {}


	static func _near_end(point: Vector3, end: Vector3, radius: float) -> bool:
		return absf(point.y - end.y) <= 0.7 and Vector2(point.x - end.x, point.z - end.z).length_squared() <= radius * radius


func ladder_for(game: Node, from: Vector3, to: Vector3) -> Dictionary:
	for candidate in get_tree().get_nodes_in_group(&"community_lookouts"):
		var lookout := candidate as Fob
		if not is_instance_valid(lookout) or lookout.game != game or from.distance_squared_to(lookout.global_position) > 64.0:
			continue
		var ladder := lookout.get_node_or_null("LookoutLadder") as AccessLadder
		if ladder != null:
			var leg := ladder.leg(from, to)
			if not leg.is_empty():
				return leg
	return {}


func target(command: Node):
	var game: Node = command.get("game")
	var camera: Camera3D = game.call("view_camera")
	if camera == null or command.get("net_mouse") != null:
		return null
	var screen := command.get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	var distance := INF
	var result: BuildingGen.Building
	for candidate in get_tree().get_nodes_in_group(&"community_lookouts"):
		var lookout := candidate as Fob
		if lookout.game != game or lookout.team != command.get("team") or not lookout.built or lookout.hp <= 0.0 or lookout.bunker == null:
			continue
		var local_dir := lookout.global_basis.inverse() * direction
		var shape := AABB(Vector3(-2.2, 0.0, -2.2), Vector3(4.4, 6.1, 4.9))
		var hit: Variant = shape.intersects_ray(lookout.to_local(origin), local_dir)
		if hit is Vector3:
			var d := origin.distance_squared_to(lookout.to_global(hit))
			if d < distance:
				distance = d
				result = lookout.bunker
	return result


func register_platform(f: Fob) -> void:
	var ladder := f.get_node_or_null("LookoutLadder") as AccessLadder
	if ladder == null:
		ladder = AccessLadder.new()
		ladder.name = "LookoutLadder"
		ladder.lookout = f
		f.add_child(ladder)
	var platform := f.bunker
	platform.has_upper = true
	platform.upper_y = f.global_position.y + DECK
	platform.upper_rect = platform.roof_zone
	platform.stair_foot = ladder.ladder_foot()
	platform.stair_head = ladder.ladder_head()
	platform.upper_slots.clear()
	for local: Vector3 in [Vector3(-1.25, 0, -1.4), Vector3(0, 0, -1.4), Vector3(1.25, 0, -1.4),
			Vector3(-1.4, 0, -0.15), Vector3(1.4, 0, -0.15), Vector3(-1.25, 0, 1.15), Vector3(1.25, 0, 1.15)]:
		var slot := CoverPoint.new()
		slot.position = f.to_global(local + Vector3.UP * DECK)
		slot.normal = f.global_basis * -local.normalized()
		slot.kind = CoverPoint.Kind.LOW
		slot.half_width = 0.54
		slot.upper = true
		slot.access = platform.stair_foot
		slot.owner_team = f.team
		slot.brace_at = slot.position - slot.normal * 0.32 + Vector3.UP * 0.75
		slot.mount_at = slot.brace_at
		platform.upper_slots.append(slot)


# A community-built field observation post. Fob supplies work orders, health,
# destruction and the ordinary building/room registry used by infantry.
func ground_error(g: Node, at: Vector3, side: int) -> String:
	if not at.is_finite() or g.get("supply") == null:
		return "NO SUPPLY"
	return String(g.get("supply").call("post_error", at, side))

func preview(grid: Node,v: PackedVector3Array,n: PackedVector3Array,c: PackedColorArray,at: Vector3,colour: Color) -> void:
	grid.call("_push_box",v,n,c,at+Vector3.UP*0.12,Vector3(5.0,0.2,5.0),colour,Basis.IDENTITY)

func place(g: Node, at: Vector3, side: int, axis := Vector3.ZERO) -> Fob:
	if not ground_error(g,at,side).is_empty():
		return null
	if NetWorks.outer(g):
		return NetWorks.root(g, Callable(self,"place").bind(g, at, side, axis), [NetWorks.Ev.FOB, at, side]) as Fob
	var f := make()
	Engine.get_meta("community_build_rotation").orient(f, axis)
	g.get("supply").add_child(f)
	g.get("supply").posts.append(f)
	f.setup(g, g.get("supply"), side, at)
	return f

func make() -> Fob:
	var f := Fob.new()
	f.post = true
	f.set_meta(&"community_lookout", true)
	f.add_to_group(&"community_lookouts")
	f._lay = layout()
	return f


func layout() -> Dictionary:
	var _lay := {}
	_lay = {"boxes":[], "dropoff":[0,0,3], "bunker_rect":[-1.7,-1.7,3.4,3.4],
		"centre":[0,0,0],"wall_h":4.2,"roof_zone":[-1.6,-1.6,3.2,3.2],"west_fill":false,
		"roof_box":{"pos":[0,3.95,0],"size":[3.8,0.18,3.8]},"openings":[
			{"pos":[0,0,1.7],"normal":[0,0,1],"door":true}]}
	for dir: Vector3 in [Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
		_lay.openings.append({"pos":[dir.x*1.7,4.65,dir.z*1.7],"normal":[dir.x,0,dir.z],"door":false})
	return _lay

func site(f: Fob) -> void:
	var _site: Node3D = f._site
	var peg := f._mat(Color("cc9744"))
	for x: float in [-2.0,2.0]:
		for z: float in [-2.0,2.0]:
			f._box(_site,Vector3(x,0.45,z),Vector3(0.13,0.9,0.13),peg)
	f._flush(_site)

func structure(f: Fob) -> void:
	f._structure.name = "CommunityLookout"
	var steel := _material(&"steel", Color("586461"), 0.37)
	var plank := _material(&"plank", Color("886944"), 0.0)
	var canopy := _material(&"canvas", Color("657051"), 0.0)
	var frame := f.section_node("frame")
	for x: float in [-1.55,1.55]:
		for z: float in [-1.55,1.55]:
			f._box(frame,Vector3(x,2.95,z),Vector3(0.18,5.9,0.18),steel)
		f._box(frame,Vector3(x,2,0),Vector3(0.12,4.9,0.13),steel,Basis(Vector3.RIGHT,0.69*x/1.55))
		f._box(frame,Vector3(0,2,x),Vector3(0.13,4.9,0.12),steel,Basis(Vector3.BACK,0.69*x/1.55))
		f._box(frame,Vector3(x,4.42,0),Vector3(0.12,0.74,3.4),plank)
		if x < 0.0:
			f._box(frame,Vector3(0,4.42,x),Vector3(3.4,0.74,0.12),plank)
		else:
			for half: float in [-1.14, 1.14]:
				f._box(frame,Vector3(half,4.42,x),Vector3(1.12,0.74,0.12),plank)
	f._box(frame,Vector3(0,3.95,0),Vector3(3.8,0.18,3.8),plank)
	for x: float in [-0.34,0.34]:
		f._box(frame,Vector3(x,2.1,2.34),Vector3(0.08,4.2,0.08),steel)
	for step in 12:
		f._box(frame,Vector3(0,0.25+0.32*step,2.34),Vector3(0.69,0.06,0.08),steel)
	f._flush(frame)
	var roof := f.section_node("roof")
	f._box(roof,Vector3(0,5.95,0),Vector3(4.35,0.18,4.35),canopy,Basis(Vector3.RIGHT,0.055))
	f._flush(roof)


func _material(kind: StringName, base: Color, metallic: float) -> StandardMaterial3D:
	if _materials.has(kind):
		return _materials[kind]
	var noise := FastNoiseLite.new()
	noise.seed = 246929
	noise.frequency = 0.11
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	for y in image.get_height():
		for x in image.get_width():
			var variation := noise.get_noise_2d(x, y) * 0.19
			if kind == &"plank":
				variation = noise.get_noise_2d(x * 0.29, y * 4.0) * 0.38 - (0.17 if y % 16 == 0 else 0.0)
			elif kind == &"canvas":
				variation += 0.07 if (x + y) % 4 == 0 else -0.04
			image.set_pixel(x, y, base.lightened(variation) if variation >= 0.0 else base.darkened(-variation))
	image.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.72
	material.metallic = metallic
	material.roughness = 0.84
	_materials[kind] = material
	return material
