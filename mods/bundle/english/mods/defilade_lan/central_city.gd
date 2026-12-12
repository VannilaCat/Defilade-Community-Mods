extends RefCounted

enum Preset { TWIN, DESERT_PLAIN, SNOW_VILLAGE }

const LARGE := "DEFI_CENTRAL_CITY_L"
const HUGE := "DEFI_CENTRAL_CITY_XL"
const CORRIDOR_SEED_STD := 210901
const CORRIDOR_SEED_XL := 210902
const CORRIDOR_HALF_Z_STD := 180.0
const CORRIDOR_HALF_Z_XL := 254.0
const NAMES := ["Central Square", "West District", "East District", "North District", "South District"]
const CORRIDOR_NAMES := ["West Bridgehead", "West Freight Yard", "Central Hub", "East Industrial", "East Bridgehead"]
const TILE_SIZE := 256
const DESERT_GROUND_ALBEDO := "res://Assets/Terrain/Desert/ground_albedo.png"
static var _ground_tiles: Dictionary = {}
static var _corridor_half_z := 0.0


static func set_corridor_limits(half_z: float) -> void:
	_corridor_half_z = half_z
	# Arena generation invokes a mounted copy of this script before capture
	# points are placed, so the two script resources need the same limits.
	const MOUNTED_PATH := "res://scripts/world/defilade_central_city.gd"
	if ResourceLoader.exists(MOUNTED_PATH):
		var mounted := load(MOUNTED_PATH) as Script
		if mounted != null:
			mounted.set("_corridor_half_z", half_z)


static func reset_corridor() -> void:
	plots_reset()
	set_corridor_limits(0.0)
	var arena_script := load("res://scripts/world/arena.gd") as Script
	if arena_script != null:
		arena_script.set("next_spawns", [])


static func configure(cfg: Object, expanded: bool, layout: int, grass: int) -> void:
	reset_corridor()
	cfg.set("layout", layout)
	cfg.set("style", grass)
	cfg.set("mapgen", HUGE if expanded else LARGE)
	# Fixed seeds let every player rebuild the same streets and buildings.
	cfg.set("map_seed", 246805 if expanded else 246803)


# Fixed terrain code is sent by the stock multiplayer match descriptor.
static func stock_open(id: int) -> bool:
	var tester := load("res://scripts/ui/tester_menu.gd") as Script
	if tester == null or id < 0:
		return false
	var defs := tester.get_script_constant_map()
	if id >= defs.MAP_NAME.size() or tester.call("map_hidden",id):
		return false
	return not defs.DEMO_FRONT.call("map_locked",id,int(defs.Map.REALEAST)) and not defs.PLAYTEST_FRONT.call("map_locked",id,defs.PLAYTEST_OPEN_MAPS)


static func community_code(preset: int, size: int) -> String:
	var gen := load("res://scripts/world/map_gen.gd") as Script
	var spec: RefCounted = gen.get_script_constant_map().Settings.new()
	spec.cities = 0
	if preset == Preset.TWIN:
		spec.size = 2 if size == 2 else 1
		spec.rivers = 2
		spec.seed = 58252 if size == 0 else 58251
		spec.towns = 4
		spec.industrial = 1
	else:
		var desert := preset == Preset.DESERT_PLAIN
		var expanded := size == 1
		var biomes: Dictionary = gen.get_script_constant_map().Biome
		spec.biome = biomes.DESERT if desert else biomes.WINTER
		spec.size = 1 if expanded else 0
		spec.seed = (71401 if desert else 71411) + int(expanded)
		spec.rivers = 0
		spec.high = 0 if desert else 1
		spec.woods = 0 if desert else 2
		spec.towns = 4 if expanded else 3
	return spec.code()


static func configure_community(cfg: Object, preset: int, size: int) -> void:
	reset_corridor()
	cfg.set("mapgen", community_code(preset, size))
	var ground := load("res://scripts/modes/sandbox_ground.gd") as Script
	ground.call("configure",cfg,int(ground.get_script_constant_map().Ground.GENERATED),0)
	var gen := load("res://scripts/world/map_gen.gd") as Script
	var spec: RefCounted = gen.get_script_constant_map().Settings.from_code(cfg.get("mapgen"))
	cfg.set("map_seed", int(spec.get("seed")))


static func is_corridor_cfg(cfg: Object) -> bool:
	if cfg == null:
		return false
	var s := int(cfg.get("map_seed"))
	var mg := String(cfg.get("mapgen"))
	return (s == CORRIDOR_SEED_STD or s == CORRIDOR_SEED_XL) and mg.begins_with("DEFI_CENTRAL_CITY_")


static func corridor_half_z_of(cfg: Object) -> float:
	if not is_corridor_cfg(cfg):
		return 0.0
	return CORRIDOR_HALF_Z_XL if int(cfg.get("map_seed")) == CORRIDOR_SEED_XL else CORRIDOR_HALF_Z_STD


static func corridor_spawns(expanded: bool, teams: int) -> Array[Vector3]:
	var half_x := 594.0 if expanded else 420.0
	var half_z := CORRIDOR_HALF_Z_XL if expanded else CORRIDOR_HALF_Z_STD
	var end_x := half_x - 52.0
	var out: Array[Vector3] = []
	if teams <= 2:
		out.append(Vector3(-end_x, 0.0, 0.0))
		out.append(Vector3(end_x, 0.0, 0.0))
		return out
	# Multi-team FFA: symmetric pockets along the 21:9 corridor
	var per_side := ceili(float(teams) / 2.0)
	var span_x := end_x * 1.85
	for i in teams:
		var side := -1.0 if (i % 2 == 0) else 1.0
		var rank := i / 2
		var t := (float(rank) + 0.5) / float(maxi(per_side, 1))
		var px := -span_x * 0.5 + span_x * t
		var pz := side * (half_z * 0.58)
		out.append(Vector3(px, 0.0, pz))
	return out


static func configure_corridor(cfg: Object, _expanded: bool, layout: int, grass: int, teams: int = 2) -> void:
	var expanded := true
	set_corridor_limits(CORRIDOR_HALF_Z_XL if expanded else CORRIDOR_HALF_Z_STD)
	cfg.set("layout", layout)
	cfg.set("style", grass)
	cfg.set("mapgen", HUGE if expanded else LARGE)
	cfg.set("map_seed", CORRIDOR_SEED_XL if expanded else CORRIDOR_SEED_STD)
	var arena_script := load("res://scripts/world/arena.gd") as Script
	if arena_script != null:
		arena_script.set("next_spawns", corridor_spawns(expanded, teams))


static func panel_storeys(reach: float, seed_value: int) -> int:
	if reach < 0.50:
		return 7 + posmod(seed_value, 3)
	return 4 + posmod(seed_value, 2)


static func finish_plot(at: Vector3, size: Vector2, seed_value: int, front: int, _storeys: int,
		church: bool, arena: Node, plot: RefCounted) -> void:
	if plot.get("reach") < 0.77 and not church:
		return
	var house := load("res://scripts/world/village_house.gd") as Script
	var frontage: Vector2 = plot.get("front")
	var along := Vector2(frontage.y, -frontage.x)
	var max_width := size.x if along.x != 0.0 else size.y
	var max_depth := size.y if along.x != 0.0 else size.x
	var look: Dictionary = house.call("deal_hall", seed_value, max_width, max_depth) if church else house.call("deal", seed_value, max_width, max_depth, 1)
	if look.is_empty():
		return
	house.call("orient", look, along, -frontage)
	var ab: Vector2 = house.call("size_ab", look)
	var bounds := ab if along.x != 0.0 else Vector2(ab.y, ab.x)
	arena.set("next_house_look", {"vhouse": look, "defilade_village_edge": true})
	await arena.call("spawn_building", at, bounds, seed_value, front, 1)
	arena.set("next_house_look", {})


static func ground_uniforms(original: Dictionary) -> Dictionary:
	var result := original.duplicate()
	result.merge({
		"sand_cover": 0.85,
		"sand_softness": 0.49,
		"drift_scale": 0.025,
		"macro_strength": 0.25,
		"macro_tint": Color(0.94, 0.98, 0.83),
		"mid_strength": 0.16,
		"mid_scale": 0.11,
		"mid_hue": 0.0,
		"road_tint": Color(0.74, 0.72, 0.68),
		"road_soft": 0.83,
		"road_shoulder_keep": 0.34,
		"pave_w": 1.1,
		"pave_soft": 0.72,
		"pave_kerb": 0.08,
		"pave_tint": Color(1.02, 1.00, 0.95),
	}, true)
	return result


# The demo omits the baked grass and desert textures. Fill missing channels
# while keeping the native road, rut and crater shader.
static func terrain_textures(original: Dictionary, desert: bool) -> Dictionary:
	if original.size() >= 8:
		return original
	if not _ground_tiles.has(desert):
		var soil := _surface_tiles(2041, "7c6952 b09b7a a98d68" if desert else "4f493c 817660 666b48", 2.3)
		var cover := _surface_tiles(2071, "9b8058 c4a777 cdb58a" if desert else "3e4d30 6b7848 8c8057", 1.3)
		var stone := _surface_tiles(2081, "706758 a89b83 9d8b73" if desert else "565752 868579 777469", 1.8)
		_ground_tiles[desert] = {
			"ground_albedo": soil[0], "ground_normal": soil[1],
			"ground_orm": _flat_texture(Color(1.0, 0.94, 0.0)),
			"sand_albedo": cover[0], "sand_normal": cover[1],
			"stone_albedo": stone[0], "stone_normal": stone[1],
			"stone_orm": _flat_texture(Color(1.0, 0.87, 0.0)),
		}
		# The stock desert village walls also load this texture directly.
		if desert and not ResourceLoader.exists(DESERT_GROUND_ALBEDO):
			soil[0].take_over_path(DESERT_GROUND_ALBEDO)
	var result: Dictionary = _ground_tiles[desert].duplicate()
	result.merge(original, true)
	return result


static func _noise_tile(seed_value: int, frequency: float) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	return noise.get_seamless_image(TILE_SIZE, TILE_SIZE)


static func _surface_tiles(seed_value: int, palette: String, relief: float) -> Array[ImageTexture]:
	var colours := palette.split(" ")
	var dark := Color(colours[0])
	var light := Color(colours[1])
	var exposed := Color(colours[2])
	var patches := _noise_tile(seed_value, 0.025)
	var clumps := _noise_tile(seed_value + 1, 0.09)
	var grain := _noise_tile(seed_value + 2, 0.31)
	var albedo := Image.create_empty(TILE_SIZE, TILE_SIZE, false, Image.FORMAT_RGB8)
	var normal := Image.create_empty(TILE_SIZE, TILE_SIZE, false, Image.FORMAT_RGB8)
	for y in TILE_SIZE:
		for x in TILE_SIZE:
			var patch := patches.get_pixel(x, y).r
			var clump := clumps.get_pixel(x, y).r
			var fleck := grain.get_pixel(x, y).r
			var colour := dark.lerp(light, patch * 0.48 + clump * 0.34 + fleck * 0.18)
			var wear := smoothstep(0.55, 0.78, patch * 0.66 + clump * 0.34)
			albedo.set_pixel(x, y, colour.lerp(exposed, wear * lerpf(0.35, 0.85, fleck)))
			var dx := clumps.get_pixel(posmod(x - 1, TILE_SIZE), y).r - clumps.get_pixel((x + 1) % TILE_SIZE, y).r
			var dy := clumps.get_pixel(x, posmod(y - 1, TILE_SIZE)).r - clumps.get_pixel(x, (y + 1) % TILE_SIZE).r
			var direction := Vector3(dx * relief, -dy * relief, 1.0).normalized() * 0.5 + Vector3.ONE * 0.5
			normal.set_pixel(x, y, Color(direction.x, direction.y, direction.z))
	albedo.generate_mipmaps()
	normal.generate_mipmaps(true)
	return [ImageTexture.create_from_image(albedo), ImageTexture.create_from_image(normal)]


static func _flat_texture(colour: Color) -> ImageTexture:
	var image := Image.create_empty(4, 4, false, Image.FORMAT_RGB8)
	image.fill(colour)
	return ImageTexture.create_from_image(image)


static func site_ideals(expanded: bool) -> Array[Vector3]:
	if _corridor_half_z > 0.0:
		if expanded:
			return [
				Vector3(-340.0, 0.0, -28.0),
				Vector3(-170.0, 0.0, 32.0),
				Vector3(0.0, 0.0, 0.0),
				Vector3(170.0, 0.0, -32.0),
				Vector3(340.0, 0.0, 28.0),
			]
		return [
			Vector3(-190.0, 0.0, -22.0),
			Vector3(0.0, 0.0, 0.0),
			Vector3(190.0, 0.0, 22.0),
		]
	var reach := 145.0 if expanded else 105.0
	var ideals: Array[Vector3] = [Vector3.ZERO, Vector3.LEFT * reach, Vector3.RIGHT * reach]
	if expanded:
		ideals.append(Vector3.FORWARD * reach)
		ideals.append(Vector3.BACK * reach)
	return ideals


static func clear_plot(rect: Rect2, expanded: bool) -> bool:
	if _corridor_half_z > 0.0:
		var centre := rect.get_center()
		# Strip all buildings outside the 21:9 corridor strip and keep east/west spawn approaches open.
		if absf(centre.y) > _corridor_half_z - 18.0:
			return false
		var end_x := 530.0 if expanded else 365.0
		if absf(centre.x) > end_x - 36.0 and absf(centre.y) < 52.0:
			return false
	for ideal in site_ideals(expanded):
		if rect.grow(18.0).has_point(Vector2(ideal.x, ideal.z)):
			return false
	return true


static func sites(game: Node, clear: Callable) -> Array:
	if String(game.cfg.mapgen).begins_with("DEFI_CENTRAL_CITY_P"):
		return [[Vector3.ZERO,"A",-1,-1,0.0,24.0,"Central Island"]]
	var corridor := is_corridor_cfg(game.cfg)
	var expanded: bool = game.cfg.mapgen == HUGE
	_corridor_half_z = corridor_half_z_of(game.cfg) if corridor else 0.0
	var ideals := site_ideals(expanded)
	var arena: Node = game.arena
	var limit := float(arena.half) - 36.0 if corridor else float(arena.town_half) * 0.9
	var names_table := CORRIDOR_NAMES if corridor else NAMES
	var taken: Array[Vector3] = []
	var result: Array = []
	for i in ideals.size():
		var best := Vector3.INF
		var distance := INF
		# Prefer open squares near the intended point. Search around street junctions
		# and plazas before falling back to any clear ground in the neighbourhood.
		for position: Vector3 in arena.plan.squares:
			if corridor and absf(position.z) > _corridor_half_z - 22.0:
				continue
			var squared := position.distance_squared_to(ideals[i])
			if squared < minf(distance, 29.0 * 29.0) and clear.call(game, position, taken, false):
				distance = squared
				best = position
		if not best.is_finite():
			best = _open_site(game, clear, taken, ideals[i], limit)
		if not best.is_finite():
			best = _open_site(game, clear, taken, ideals[i], float(arena.half) - 25.0)
		if not best.is_finite():
			continue
		taken.append(best)
		var std_labels: Array[int] = [0, 2, 4]
		var label_idx: int = i if (not corridor or expanded) else std_labels[i]
		result.append([best, char(65 + i), -1, -1, 0.0, 14.0, names_table[label_idx]])
	return result


static func compact_sites(game: Node, clear: Callable, generated: Array) -> Array:
	if generated.size() >= 3 or game.cfg == null or game.cfg.teams != 2:
		return generated
	var code: String = game.cfg.mapgen
	if code != community_code(Preset.DESERT_PLAIN, 0) and code != community_code(Preset.SNOW_VILLAGE, 0):
		return generated
	var arena: Node = game.arena
	if arena.spawns.size() < 2:
		return generated
	var a: Vector3 = arena.spawns[0]
	var b: Vector3 = arena.spawns[1]
	a.y = 0.0
	b.y = 0.0
	var along := (b - a).normalized()
	var across := Vector3(-along.z, 0.0, along.x)
	var centre := along * (a + b).dot(along) * 0.5
	var taken: Array[Vector3] = []
	var result: Array = []
	var suitable := func(g: Node, point: Vector3, placed: Array, strict: bool) -> bool:
		if point.distance_to(a) < 105.0 or point.distance_to(b) < 105.0:
			return false
		for other: Vector3 in placed:
			if point.distance_to(other) < 130.0:
				return false
		return bool(clear.call(g, point, placed, strict))
	for i in 3:
		var ideal := centre + across * (i - 1) * 190.0
		var point := _open_site(game, suitable, taken, ideal, float(arena.half) - 34.0)
		if not point.is_finite():
			return generated
		taken.append(point)
		result.append([point, char(65 + i)])
	return result


static func _open_site(game: Node, clear: Callable, taken: Array[Vector3], centre: Vector3, limit: float) -> Vector3:
	for ring in range(0, 54):
		var radius := float(ring) * 4.0
		for bearing in (1 if ring == 0 else 16):
			var angle := TAU * float(bearing) / 16.0
			var point := centre + Vector3(cos(angle), 0.0, sin(angle)) * radius
			if _corridor_half_z > 0.0 and absf(point.z) > _corridor_half_z - 22.0:
				continue
			if maxf(absf(point.x), absf(point.z)) <= limit and clear.call(game, point, taken, false):
				return point
	return Vector3.INF

# The room serializes size, layout and crossings. Both peers build the same
# coastline locally. No terrain data or motion packets are sent by this script.
const PLOT_HALF_WIDTH := 16.0
const HUB_RADIUS := 128.0

# Intersect a radial approach with the four pairs of parallel octagon edges.
static func _hub_shore(x: float, z: float) -> float:
	return HUB_RADIUS/maxf(maxf(absf(x),absf(z)),(absf(x)+absf(z))/sqrt(2.0))

static func _hub_outline() -> PackedVector2Array:
	var r := HUB_RADIUS
	var t := r*(sqrt(2.0)-1.0)
	return PackedVector2Array([Vector2(-t,-r),Vector2(t,-r),Vector2(r,-t),Vector2(r,t),
		Vector2(t,r),Vector2(-t,r),Vector2(-r,t),Vector2(-r,-t)])

static func plots_reset() -> void:
	if not Engine.has_meta("plots293"):
		return
	Engine.remove_meta("plots293")
	(load("res://scripts/world/water.gd") as Script).set("next_coast", PackedVector2Array())

static func _plot_square(p: Vector2, h: float) -> PackedVector2Array:
	return PackedVector2Array([p+Vector2(-h,-h),p+Vector2(h,-h),p+Vector2(h,h),p+Vector2(-h,h)])

static func plots_setup(cfg: Object, layout: int, grass: int, count: int, ffa: bool, size: int, bridges: bool) -> void:
	reset_corridor()
	var side := 65.0 if size == 2 else 75.0
	var radius := float({4:280,6:392,8:502}[count]) + (size-2)*8.0
	var half := ceilf(radius+side+24.0)
	var seed_id := 293000 + count*100 + size*10 + int(bridges) + 2*int(ffa)
	var homes: Array[Vector3] = []
	var starts: Array[Vector3] = []
	var hub := _hub_outline()
	var coast := hub.duplicate()
	var seats := {}
	var dummy := {}
	if not bridges:
		coast.append(coast[0])
	for i in count:
		var unit := Vector2.from_angle(TAU*i/count + (PI*0.25 if count == 4 else 0.0))
		var p := (unit*radius).snapped(Vector2(0.01,0.01))
		var home := Vector3(p.x,0,p.y)
		homes.append(home)
		var key := Vector2i(i,0) if ffa else Vector2i(int(i/(count/2)),i%(count/2))
		seats[key] = home
		if key.y == 0:
			starts.append(home)
		var square := _plot_square(p,side)
		if bridges:
			var offset := unit.orthogonal()*PLOT_HALF_WIDTH
			var base := unit*48.0
			var axis := maxf(absf(unit.x),absf(unit.y))
			var a := unit*(_hub_shore(unit.x,unit.y)-2.0)
			var b := unit*(radius-side/axis+2.0)
			var tip := offset*1.375
			var road := PackedVector2Array([base-tip,a-tip,a+unit*23.0-offset,b-unit*23.0-offset,b-tip,p-tip,p+tip,b+tip,b-unit*23.0+offset,a+unit*23.0+offset,a+tip,base+tip])
			coast = Geometry2D.merge_polygons(coast,road)[0]
			coast = Geometry2D.merge_polygons(coast,square)[0]
		else:
			# Closed rings joined by virtual edges, skipped in both passes of WaterNet.
			dummy[coast.size()-1] = true
			coast.append_array(square)
			coast.append(square[0])
	if not bridges:
		dummy[coast.size()-1] = true
	Engine.set_meta("plots293",{"hub":hub,"cover":plots_cover,"blocked":plots_blocked,"homes":homes,"seats":seats,"bridges":bridges,"half":half,"side":side,"dummy":dummy,"seed":seed_id,"coast":coast,"starts":starts})
	if cfg != null:
		cfg.set("layout",layout)
		cfg.set("style",grass)
		cfg.set("mapgen","DEFI_CENTRAL_CITY_P"+str(seed_id))
		cfg.set("map_seed",seed_id)
	(load("res://scripts/world/arena.gd") as Script).set("next_spawns",starts)
	(load("res://scripts/world/water.gd") as Script).set("next_coast",coast)


static func plots_blocked(at: Vector3, margin: float) -> bool:
	var info: Dictionary = Engine.get_meta("plots293")
	if not info.bridges:
		return false
	for home: Vector3 in info.homes:
		var dir := home.normalized()
		var along := at.dot(dir)
		var shore := home.length()-float(info.side)/maxf(absf(dir.x),absf(dir.z))
		if along > _hub_shore(dir.x,dir.z)-margin-11.0 and along < shore+margin+10.0 and absf(at.dot(dir.cross(Vector3.UP))) < PLOT_HALF_WIDTH+margin:
			return true
	return false

static func plots_cover(arena: Node) -> void:
	arena.flags.append(Vector3.ZERO)
	# A ring of single-storey depots in the gaps between approach lanes.
	# Keep the entire playable plot free for construction.
	var info: Dictionary = Engine.get_meta("plots293")
	for i in info.homes.size():
		var home: Vector3 = info.homes[i]
		var outward := home.normalized().rotated(Vector3.UP, PI/info.homes.size())
		var flank := outward.cross(Vector3.UP)
		var anchor := (outward*99.0).snapped(Vector3.ONE*0.01)
		var bounds := Vector2(10,12) if absf(outward.z)>absf(outward.x) else Vector2(12,10)
		await arena.call("spawn_building",anchor,bounds,int(info.seed)+i,-1,1)
		for sign_side: float in [-1.0,1.0]:
			var p := outward*54.0+flank*sign_side*4.0
			var size := Vector3(4.8,1.05,1.6) if absf(outward.z)>absf(outward.x) else Vector3(1.6,1.05,4.8)
			arena.call("_add_box",p,size,arena.get("_mat_low"))
			var yard := outward*80.0+flank*sign_side*11.0
			var parapet := Vector3(1.2,1.2,6.0) if absf(outward.z)>absf(outward.x) else Vector3(6.0,1.2,1.2)
			arena.call("_add_box",yard,parapet,arena.get("_mat_wall2"))
	if info.bridges:
		_plot_roads(arena,info)

# Batch the paving and markings in a single non-colliding mesh. Only pave
# the level crown, leaving the sloped banks and the natural shoulders bare.
static func _plot_roads(arena: Node, info: Dictionary) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var asphalt := Color("666861").srgb_to_linear()
	var shoulder := Color("83847b").srgb_to_linear()
	var stripe := Color("e5dcb9").srgb_to_linear()
	var amber := Color("ddb15b").srgb_to_linear()
	for home: Vector3 in info.homes:
		var axis := home.normalized()
		var side := axis.cross(Vector3.UP)
		var k := maxf(absf(axis.x),absf(axis.z))
		var start := _hub_shore(axis.x,axis.z)-11.0
		var end := home.length()-float(info.side)/k+11.0
		var mid := axis*((start+end)*0.5)
		var run := axis*(end-start)
		_plot_strip(surface,mid,run,side*13.0,asphalt)
		for sign_side: float in [-1.0,1.0]:
			var edge := side*sign_side
			_plot_strip(surface,mid+edge*7.0,run,side,shoulder)
			_plot_strip(surface,mid+edge*6.1+Vector3.UP*0.015,run,side*0.2,stripe)
			for endpoint: float in [start+1.0,end-1.0]:
				for n in 3:
					_plot_strip(surface,axis*endpoint+edge*(1.6+1.6*n)+Vector3.UP*0.015,axis*1.3,side*0.7,amber)
		var marks := maxi(1,roundi((end-start)/9.0))
		for j in marks:
			var p := axis*lerpf(start,end,(j+0.5)/marks)
			_plot_strip(surface,p+Vector3.UP*0.015,axis*4.0,side*0.25,amber)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := MeshInstance3D.new()
	mesh.name = "PlotCauseways"
	mesh.mesh = surface.commit()
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(mesh)

static func _plot_strip(surface: SurfaceTool, at: Vector3, length: Vector3, width: Vector3, paint: Color) -> void:
	var a := at+Vector3.UP*0.065-(length+width)*0.5
	surface.set_color(paint)
	surface.set_normal(Vector3.UP)
	for p: Vector3 in [a,a+length,a+width,a+width,a+length,a+length+width]:
		surface.add_vertex(p)
