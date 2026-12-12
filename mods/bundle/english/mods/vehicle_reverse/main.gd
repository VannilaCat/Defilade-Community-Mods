extends Node
## Defilade 载具倒车 MOD。作者：香草的萌物主（VannilaCat）。

const ACTION := &"vannilacat_vehicle_reverse"
const GAME_VERSION := "0.1.212"
const GAME_BUILD := "04 Dec 06:23"

var _way_back: Script
var _tracks := -1
var _straight := -1
var _aiming: Node
var _hint: Label


func _ready() -> void:
	set_process_unhandled_input(false)
	set_process_input(false)
	set_process(false)
	# The lobby has already mounted the compatible reverse implementation.
	# Check the game build and script API because the overlay changes its bytes.
	var stamp := load("res://scripts/core/build_stamp.gd") as Script
	if stamp == null:
		return
	var build := stamp.get_script_constant_map()
	if build.get("VERSION") != GAME_VERSION or build.get("STAMP") != GAME_BUILD:
		return
	_way_back = load("res://scripts/vehicles/way_back.gd") as Script
	if _way_back == null or not _way_back.has_method("order"):
		return
	var modes: Dictionary = _way_back.get_script_constant_map().get("Mode", {})
	_tracks = int(modes.get("TRACKS", -1))
	_straight = int(modes.get("STRAIGHT", -1))
	if _tracks < 0 or _straight < 0:
		return
	if not InputMap.has_action(ACTION):
		InputMap.add_action(ACTION)
		var key := InputEventKey.new()
		key.keycode = KEY_F7
		InputMap.action_add_event(ACTION, key)
	set_process_unhandled_input(true)
	set_process_input(true)
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_hint = Label.new()
	_hint.text = "Reverse · Click the ground. Esc cancels."
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_color_override("font_color", Color("ffe0a6"))
	_hint.add_theme_constant_override("outline_size", 6)
	layer.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -145.0
	_hint.hide()
	print("[Vehicle Reverse] Press R and click a destination, or F7 to retrace your path.")


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(ACTION, false, true):
		return
	var command := _command()
	if command != null:
		_cancel_aim()
		# Same command as the game's double-tap R shortcut.
		command.call("order_way_back", PackedVector3Array(), _tracks)
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event.keycode == KEY_R or event.physical_keycode == KEY_R) and not (event.alt_pressed or event.ctrl_pressed or event.shift_pressed or event.meta_pressed):
			if is_instance_valid(_aiming):
				_cancel_aim()
				get_viewport().set_input_as_handled()
			else:
				_aiming = _command()
				if _aiming != null:
					_hint.show()
					set_process(true)
			if is_instance_valid(_aiming):
				get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE and is_instance_valid(_aiming):
			_cancel_aim()
			get_viewport().set_input_as_handled()
	if not is_instance_valid(_aiming) or not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		_cancel_aim()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		var command := _command()
		var hovered := get_viewport().gui_get_hovered_control()
		if command != _aiming or (hovered != null and hovered.mouse_filter == Control.MOUSE_FILTER_STOP):
			_cancel_aim()
			return
		var saved_pointer: Vector2 = command.get("stage_pointer")
		command.set("stage_pointer", event.position)
		var at: Vector3 = command.call(&"_ground_under_mouse")
		command.set("stage_pointer", saved_pointer)
		var arena: Node = get_tree().current_scene.get("arena")
		if arena != null and at.is_finite() and maxf(absf(at.x), absf(at.z)) < float(arena.get("half")):
			# The native drag shortcut can also see R on some layouts. Clear
			# any pending native gesture before issuing the selected route.
			var drag: Object = command.get("way_back_drag")
			if is_instance_valid(drag):
				drag.call("cancel")
			command.call("order_way_back", PackedVector3Array([at]), _straight)
			_cancel_aim()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not is_instance_valid(_aiming) or _command() != _aiming:
		_cancel_aim()


func _cancel_aim() -> void:
	_aiming = null
	_hint.hide()
	set_process(false)


func _command() -> Node:
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return null
	var game := get_tree().current_scene
	if game == null or not game.has_method("net_build_match") or bool(game.get("_noinput")):
		return null
	if _menu_open(game) or not bool(_way_back.get("on")):
		return null
	var command := game.get("command") as Node
	if command == null or not command.has_method("order_way_back"):
		return null
	if bool(command.get("spectating")) or bool(command.get("out_watching")) or bool(command.get("build_mode")):
		return null
	if bool(command.call("placing_order")):
		return null
	var drag := command.get("way_back_drag") as Object
	if is_instance_valid(drag) and bool(drag.get("pressing")):
		return null
	var vehicles: Array = command.get("selected_vehicles")
	for vehicle: Node3D in vehicles:
		if is_instance_valid(vehicle) and not bool(vehicle.get("dead")) and vehicle.get("heli") == null:
			return command
	return null


func _menu_open(game: Node) -> bool:
	var pause: Node = game.get("pause_menu")
	if is_instance_valid(pause) and bool(pause.get("is_open")):
		return true
	for field: String in ["menu", "tester_menu", "force_menu", "loadout_menu", "army_menu"]:
		var panel: Object = game.get(field)
		if is_instance_valid(panel) and bool(panel.get("visible")):
			return true
	return false
