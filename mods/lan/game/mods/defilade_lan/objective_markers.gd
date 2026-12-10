extends Node

var _next := 0
var _palette: Array = []
var _points: Node
var _labels: Array[Label3D] = []

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now < _next: return
	_next = now + 400
	var game := get_tree().current_scene
	var supply: Node = game.get("supply") if is_instance_valid(game) and game.has_method("net_build_match") and not game.get("_menu_backdrop") else null
	if is_instance_valid(supply):
		_observer_marks(game.get("command"))
	var points: Node = supply.get("points") if is_instance_valid(supply) else null
	if not is_instance_valid(points):
		for label in _labels:
			if is_instance_valid(label): label.queue_free()
		_labels.clear()
		_points = null
		return
	if not is_instance_valid(_points) or _points != points:
		for label in _labels:
			if is_instance_valid(label): label.queue_free()
		_labels.clear()
		_points = points
		_palette = game.get_script().get_script_constant_map().get("TEAM_ACCENT",[])
	var flags: Array = points.get("points")
	while _labels.size() > flags.size():
		var obsolete: Label3D = _labels.pop_back()
		obsolete.queue_free()
	for i in flags.size():
		var point: Object = flags[i]
		if i == _labels.size():
			var label := Label3D.new()
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = true
			label.fixed_size = true
			label.pixel_size = 0.0011
			label.font_size = 24
			label.outline_size = 6
			label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			points.add_child(label)
			_labels.append(label)
		var marker := _labels[i]
		marker.text = "◆ " + str(point.get("letter"))
		marker.global_position = Vector3(point.get("at")) + Vector3.UP * 9.0
		var owner_team := int(point.get("holder"))
		marker.modulate = _palette[owner_team % _palette.size()] if owner_team >= 0 and not _palette.is_empty() else Color.WHITE

func _observer_marks(command: Node) -> void:
	if not is_instance_valid(command) or not command.get("spectating") or command.get("_unit_marks") != null:
		return
	var script: Script = command.get_script().get_script_constant_map().UNIT_MARKS
	if not script.get("on"):
		return
	# Only the visual layer. The command and roster keep spectator input rules.
	var marks: CanvasLayer = script.new()
	marks.name = "ObserverUnitMarks"
	marks.set("command",command)
	command.set("_unit_marks",marks)
	command.add_child(marks)
