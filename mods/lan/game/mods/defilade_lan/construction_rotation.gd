extends Node

const BUILD_DIRECTION := &"community_build_direction"
const PLACEMENT_DIRECTION := &"community_placement_direction"

func _ready() -> void:
	Engine.set_meta(&"community_build_rotation", self)

func _exit_tree() -> void:
	if Engine.get_meta(&"community_build_rotation", null) == self:
		Engine.remove_meta(&"community_build_rotation")

func uses_grid_facing(tool: int) -> bool:
	if tool in [CommandLayer.Tool.TOWER, CommandLayer.Tool.BUNKER_FORT, CommandLayer.Tool.FOB]:
		return true
	return tool >= 0 and tool < CommandLayer.TOOL_FACILITY.size() \
		and CommandLayer.TOOL_FACILITY[tool] >= 0 and tool != CommandLayer.Tool.DOCKS

func grid_axis(drag: Vector3) -> Vector3:
	if absf(drag.x) > absf(drag.z):
		return Vector3(signf(drag.x), 0.0, 0.0)
	return Vector3(0.0, 0.0, signf(drag.z))

func place(supply: SupplyNet, method: String, at: Vector3, side: int,
		param: Variant, axis: Vector3) -> Node:
	var saved: Vector3 = supply.get_meta(PLACEMENT_DIRECTION, Vector3.ZERO)
	supply.set_meta(PLACEMENT_DIRECTION, axis)
	var result: Node
	match method:
		"facility": result = supply.build_facility(at, side, int(param))
		"fob": result = supply.build_fob(at, side, bool(param))
		"post": result = supply.build_post(at, side)
	if saved == Vector3.ZERO:
		supply.remove_meta(PLACEMENT_DIRECTION)
	else:
		supply.set_meta(PLACEMENT_DIRECTION, saved)
	return result

func stamp_from_supply(building: Node3D, supply: SupplyNet) -> void:
	orient(building, supply.get_meta(PLACEMENT_DIRECTION, Vector3.ZERO))

func orient(building: Node3D, axis: Vector3) -> void:
	if not axis.is_finite() or axis.length_squared() < 0.5:
		return
	# Both the building grid and its navigation reservations use right angles.
	var yaw := snappedf(atan2(axis.x, axis.z), PI * 0.5)
	building.set_meta(BUILD_DIRECTION, Vector3.BACK.rotated(Vector3.UP, yaw))
	if building is Fob and building.post:
		building.rotation.y = yaw

func align_facility(building: Facility) -> void:
	var axis: Vector3 = building.get_meta(BUILD_DIRECTION, Vector3.ZERO)
	if axis == Vector3.ZERO or building.kind == Facility.Kind.DOCKS:
		return
	building.rotation.y = atan2(axis.x, axis.z)

func encode(event: Array, building: Node3D) -> Array:
	if building.has_meta(BUILD_DIRECTION):
		event.append(building.get_meta(BUILD_DIRECTION))
	return event

func encode_fob(event: Array, building: Fob) -> void:
	if building.outpost != null:
		event.append(building.facing)
	else:
		encode(event, building)

func encode_facility(event: Array, building: Facility) -> void:
	event.append(building.pad_cells.duplicate())
	encode(event, building)

func decode(event: Array, building: Node3D) -> void:
	if event.size() > 6 and event[6] is Vector3:
		orient(building, event[6])

func draw_arrow(command: Node, grid: Node, verts: PackedVector3Array, normals: PackedVector3Array,
		colours: PackedColorArray, at: Vector3, width: float) -> void:
	if not uses_grid_facing(int(command.get("tool"))) or not command.get("_dragging"):
		return
	var axis: Vector3 = command.get("_pit_face")
	if axis == Vector3.ZERO:
		return
	var direction := Basis(Vector3.UP, atan2(axis.x, axis.z))
	var origin := Vector3(at.x, at.y + 0.23, at.z)
	var size := clampf(width * 0.35, 2.0, 5.0)
	var ink := Color(0.35, 0.85, 1.0, 0.86)
	grid.call("_push_box", verts, normals, colours, origin + axis * size * 0.3,
		Vector3(0.30, 0.06, size), ink, direction)
	for side: float in [-1.0, 1.0]:
		var tip := origin + axis * size * 0.8 + direction.x * (side * size * 0.18)
		grid.call("_push_box", verts, normals, colours, tip,
			Vector3(0.30, 0.06, size * 0.56), ink, direction.rotated(Vector3.UP, side * -PI * 0.25))

func preferred_entrance(fob: Fob, options: Array[Vector3]) -> Array[Vector3]:
	var axis: Vector3 = fob.get_meta(BUILD_DIRECTION, Vector3.ZERO)
	if axis == Vector3.ZERO or fob.house_b != null:
		return options
	options.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.normalized().dot(axis) > b.normalized().dot(axis) + 0.001)
	return options

func room_rect(building: Node3D, local: Array) -> Rect2:
	var first := building.to_global(Vector3(float(local[0]), 0.0, float(local[1])))
	var opposite := building.to_global(Vector3(float(local[0]) + float(local[2]), 0.0, float(local[1]) + float(local[3])))
	return Rect2(Vector2(first.x, first.z), Vector2(opposite.x - first.x, opposite.z - first.z)).abs()
