extends Node
## 21:9 超长条走廊战场（钢铁长廊 21:9）实体边界、禁区遮罩与防越界护栏。
## 当检测到当前对局为 21:9 走廊配置时自动沿南北界线生成混凝土防壁、红黑战术界带、外侧禁区暗幕并约束单位/建造在走廊内。

const CentralCity := preload("central_city.gd")

var _world_id := 0
var _half_z := 0.0
var _half_x := 0.0
var _walls: Node3D
var _tick_t := 0.0
var _warn_layer: CanvasLayer
var _warn_label: Label
var _warn_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_warn_layer = CanvasLayer.new()
	_warn_layer.layer = 97
	add_child(_warn_layer)
	_warn_label = Label.new()
	_warn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warn_label.add_theme_font_size_override("font_size", 15)
	_warn_label.add_theme_color_override("font_color", Color("ff7b5c"))
	_warn_label.add_theme_constant_override("outline_size", 5)
	_warn_label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.06))
	_warn_label.text = "超出 21:9 走廊战区边界"
	_warn_layer.add_child(_warn_label)
	_warn_label.hide()


func _physics_process(delta: float) -> void:
	if _warn_t > 0.0:
		_warn_t = maxf(0.0, _warn_t - delta)
		if _warn_t <= 0.0:
			_warn_label.hide()
	var game := get_tree().current_scene
	if not is_instance_valid(game) or not game.has_method(&"net_build_match"):
		_clear()
		return
	var cfg: Object = game.get("cfg")
	if cfg == null or bool(cfg.get("backdrop")) or not CentralCity.is_corridor_cfg(cfg):
		if _half_z > 0.0:
			CentralCity._corridor_half_z = 0.0
		_clear()
		return
	var arena: Node = game.get("arena")
	if not is_instance_valid(arena):
		return
	var hx := float(arena.get("half"))
	var hz := minf(CentralCity.corridor_half_z_of(cfg), hx * (9.0 / 21.0))
	if arena.get_instance_id() != _world_id or not is_instance_valid(_walls):
		_build_corridor_bounds(arena, hx, hz)
	_tick_t -= delta
	if _tick_t > 0.0:
		return
	_tick_t = 0.25
	_clamp_units(game, hz)


func _clear() -> void:
	if is_instance_valid(_walls):
		_walls.queue_free()
	_walls = null
	_world_id = 0
	_half_z = 0.0
	_half_x = 0.0
	_warn_label.hide()


func _build_corridor_bounds(arena: Node, hx: float, hz: float) -> void:
	_clear()
	_world_id = arena.get_instance_id()
	_half_x = hx
	_half_z = hz
	_walls = Node3D.new()
	_walls.name = "Corridor21x9Bounds"
	arena.add_child(_walls)

	var length_x := hx * 2.0 + 16.0
	var out_depth := maxf(hx - hz, 20.0)

	# Materials: concrete fortification wall, crimson tactical border stripe, dark out-of-bounds shroud
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.32, 0.34, 0.32)
	wall_mat.roughness = 0.90
	wall_mat.metallic = 0.08

	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.76, 0.24, 0.18)
	pillar_mat.roughness = 0.65

	var line_mat := StandardMaterial3D.new()
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mat.albedo_color = Color(0.95, 0.26, 0.18, 0.85)

	var shroud_mat := StandardMaterial3D.new()
	shroud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shroud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shroud_mat.albedo_color = Color(0.06, 0.05, 0.05, 0.68)

	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3(length_x, 3.8, 3.2)
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(length_x, 0.18, 1.4)
	var shroud_mesh := BoxMesh.new()
	shroud_mesh.size = Vector3(length_x, 0.14, out_depth)
	var pillar_mesh := BoxMesh.new()
	pillar_mesh.size = Vector3(2.4, 5.2, 3.8)

	for side: float in [-1.0, 1.0]:
		var z_wall := side * (hz + 1.6)
		# Physical static barrier so vehicles & infantry cannot cross out of the 21:9 lane
		var body := StaticBody3D.new()
		body.position = Vector3(0.0, 4.0, z_wall)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(length_x, 12.0, 4.0)
		shape.shape = box
		body.add_child(shape)
		_walls.add_child(body)

		# Concrete retaining wall
		var wm := MeshInstance3D.new()
		wm.mesh = wall_mesh
		wm.material_override = wall_mat
		wm.position = Vector3(0.0, 1.9, z_wall)
		_walls.add_child(wm)

		# Tactical red boundary stripe just inside the wall
		var lm := MeshInstance3D.new()
		lm.mesh = line_mesh
		lm.material_override = line_mat
		lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lm.position = Vector3(0.0, 0.16, side * (hz - 0.8))
		_walls.add_child(lm)

		# Darkened out-of-bounds apron beyond the 21:9 boundary
		var sm := MeshInstance3D.new()
		sm.mesh = shroud_mesh
		sm.material_override = shroud_mat
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sm.position = Vector3(0.0, 0.22, side * (hz + out_depth * 0.5 + 2.5))
		_walls.add_child(sm)

		# Periodic red/concrete bunker bollards every 48m along the corridor wall
		var x_pos := -hx + 24.0
		while x_pos <= hx - 24.0:
			var pm := MeshInstance3D.new()
			pm.mesh = pillar_mesh
			pm.material_override = pillar_mat
			pm.position = Vector3(x_pos, 2.6, z_wall)
			_walls.add_child(pm)
			x_pos += 48.0


func _clamp_units(game: Node, hz: float) -> void:
	var limit_z := hz - 3.5
	var soldiers: Variant = game.get("soldiers")
	if soldiers is Array:
		for s in (soldiers as Array):
			var node := s as Node3D
			if not is_instance_valid(node) or node.get("dead"):
				continue
			if absf(node.global_position.z) > limit_z:
				node.global_position.z = clampf(node.global_position.z, -limit_z, limit_z)
	var vehicles: Variant = game.get("vehicles")
	if vehicles is Array:
		for v in (vehicles as Array):
			var hull := v as Node3D
			if not is_instance_valid(hull) or hull.get("dead") or hull.get("heli") != null:
				continue
			if absf(hull.global_position.z) > limit_z - 1.5:
				hull.global_position.z = clampf(hull.global_position.z, -(limit_z - 1.5), limit_z - 1.5)


func _input(event: InputEvent) -> void:
	if _half_z <= 0.0 or not (event is InputEventMouseButton) or not event.pressed:
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
		return
	var game := get_tree().current_scene
	if not is_instance_valid(game) or not game.has_method(&"net_build_match") or game.get("_noinput") or get_tree().paused:
		return
	var pause_menu: Node = game.get("pause_menu")
	if is_instance_valid(pause_menu) and bool(pause_menu.get("is_open")):
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered != null and hovered.mouse_filter == Control.MOUSE_FILTER_STOP:
		return
	var command: Node = game.get("command")
	if not is_instance_valid(command):
		return
	if mb.button_index == MOUSE_BUTTON_LEFT and bool(command.get("build_mode")):
		var at: Vector3 = command.call(&"_area_at")
		if at.is_finite() and absf(at.z) > _half_z - 4.0:
			_warn_label.position = get_viewport().get_mouse_position() + Vector2(16.0, -30.0)
			_warn_label.show()
			_warn_t = 0.85
			get_viewport().set_input_as_handled()
