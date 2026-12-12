extends CanvasLayer
## Defilade 防空拦截战术导弹 MOD（飞毛腿 / 东风-11）
## 支持防空导弹车（KUB 立方体等）与自行高炮（猎豹 / 09式自行高炮）自动探测并拦截敌方升空或俯冲阶段的战术导弹。
## 支持单人与多人联机（房主权威结算，并通过自定义包 123 同步拦截弹轨迹、空中爆裂特效与客户端导弹销毁）。

const INTERCEPT_PACKET := 123
const PACKET_VERSION := 1
const SUB_LAUNCH := 1
const SUB_KILL := 2

const SAM_RANGE := 360.0
const SAM_CLIMB_RANGE := 300.0
const SAM_HIT_CHANCE := 0.50
const SAM_LEAD_S := 2.9
const SAM_MAX_SHOTS_PER_SCUD := 1

const FLAK_RANGE := 240.0
const FLAK_CLIMB_RANGE := 210.0
const FLAK_HIT_CHANCE := 0.35
const FLAK_ROUNDS_COST := 24
const FLAK_MAX_SHOTS_PER_SCUD := 1

const DIVE_S := 2.3
const TOAST_DURATION := 4.5

var _net: Script
var _scud_script: Script
var _air_defence_script: Script
var _flak_guns_script: Script
var _explosion_shell_kind := 1
var _sfx_sam := -1
var _sfx_gun := -1
var _compat := false
var _bound_session: Node
var _engaged := {}   # scud_iid -> {sam_shots, flak_shots, shooters: Dictionary}
var _active_shots: Array[Dictionary] = []  # host pending intercepts
var _fx_streaks: Array[Dictionary] = []    # visual interceptor missiles / flak bursts
var _toast: Label
var _toast_t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 108
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_physics_process(false)
	_rng.randomize()
	_net = load("res://scripts/core/net.gd") as Script
	_scud_script = load("res://scripts/weapons/scud_missile.gd") as Script
	_air_defence_script = load("res://scripts/vehicles/air_defence.gd") as Script
	_flak_guns_script = load("res://scripts/vehicles/flak_guns.gd") as Script
	if null in [_net, _scud_script, _air_defence_script, _flak_guns_script]:
		return
	var fx_script := load("res://scripts/fx/explosion_fx.gd") as Script
	if fx_script != null:
		var kinds: Variant = fx_script.get_script_constant_map().get("Kind", {})
		if kinds is Dictionary and kinds.has("SHELL"):
			_explosion_shell_kind = int(kinds["SHELL"])
	var game_script := load("res://scripts/core/game.gd") as Script
	if game_script != null:
		var sfx: Variant = game_script.get_script_constant_map().get("Sfx", {})
		if sfx is Dictionary:
			_sfx_sam = int(sfx.get("SAM", -1))
			_sfx_gun = int(sfx.get("CANNON", sfx.get("FLAK", -1)))
	_build_toast()
	_compat = true
	set_process(true)
	set_physics_process(true)
	print("[AA Missile Defence] Loaded: SAMs and SPAAGs can intercept enemy Scud/DF-11 tactical missiles.")


func _build_toast() -> void:
	_toast = Label.new()
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_font_size_override("font_size", 20)
	_toast.add_theme_color_override("font_color", Color("ffd27d"))
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08))
	add_child(_toast)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_left = -300.0
	_toast.offset_right = 300.0
	_toast.offset_top = 122.0
	_toast.hide()


func _show_toast(text: String) -> void:
	if _toast == null:
		return
	_toast.text = text
	_toast.show()
	_toast_t = TOAST_DURATION


func _battle() -> Node:
	var game := get_tree().current_scene
	if game == null or not game.has_method(&"net_build_match") or game.get("arena") == null:
		return null
	var cfg: Object = game.get("cfg")
	return game if cfg != null and not cfg.get("backdrop") and not game.get("match_over") else null


func _ensure_net_handler() -> void:
	var session: Node = _net.get("session")
	if session == _bound_session:
		return
	_bound_session = session
	if is_instance_valid(session):
		var handlers: Variant = session.get("handlers")
		if handlers is Dictionary:
			handlers[INTERCEPT_PACKET] = _on_packet


func _process(delta: float) -> void:
	if not _compat:
		return
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0 and _toast != null:
			_toast.hide()
	_tick_fx_streaks(delta)


func _physics_process(delta: float) -> void:
	if not _compat:
		return
	_ensure_net_handler()
	var game := _battle()
	if game == null:
		_engaged.clear()
		_active_shots.clear()
		return
	if bool(_net.call(&"puppet")):
		return
	_tick_host_intercepts(game, delta)
	_scan_scuds(game)


func _scan_scuds(game: Node) -> void:
	var live_list: Variant = _scud_script.get("live")
	if not (live_list is Array) or (live_list as Array).is_empty():
		_engaged.clear()
		return
	var alive_ids := {}
	for m in (live_list as Array):
		if not is_instance_valid(m) or bool(m.get("landed")) or bool(m.get("net_cosmetic")):
			continue
		var mid: int = m.get_instance_id()
		alive_ids[mid] = true
		var s_t: float = float(m.get("s"))
		var t_fly: float = float(m.get("t_fly"))
		var rem: float = t_fly - s_t
		if rem <= 0.12:
			continue
		var climbing: bool = not bool(m.get("_gone"))
		var diving_soon: bool = rem <= SAM_LEAD_S
		if not climbing and not diving_soon:
			continue

		var state: Dictionary = _engaged.get(mid, {"sam": 0, "flak": 0, "by": {}})
		_engaged[mid] = state
		var scud_team: int = int(m.get("team"))
		var target_pos: Vector3 = m.get("target")
		var climb_pos: Vector3 = _scud_pos_at(m, s_t) if climbing else target_pos

		for v in game.get("vehicles"):
			if not is_instance_valid(v) or bool(v.get("dead")) or int(v.get("team")) == scud_team:
				continue
			var vid: int = v.get_instance_id()
			if state["by"].has(vid):
				continue
			var aad: Node = v.get("aad")
			if not is_instance_valid(aad):
				continue
			var aad_script: Script = aad.get_script()
			var vpos: Vector3 = v.global_position

			# 1. 防空导弹车（SAM / KUB）
			if aad_script == _air_defence_script and int(state["sam"]) < SAM_MAX_SHOTS_PER_SCUD:
				if int(aad.get("rounds")) <= 0 or int(aad.get("state")) != 0:
					continue
				var can_climb: bool = climbing and s_t >= 1.6 and _flat_dist(vpos, climb_pos) <= SAM_CLIMB_RANGE
				var can_dive: bool = diving_soon and _flat_dist(vpos, target_pos) <= SAM_RANGE
				if not can_climb and not can_dive:
					continue
				var hit_t: float
				if can_climb:
					hit_t = minf(s_t + clampf(_flat_dist(vpos, climb_pos) / 150.0, 0.55, 1.35), t_fly - 0.5)
				else:
					hit_t = clampf(t_fly - _rng.randf_range(0.65, 1.35), s_t + 0.45, t_fly - 0.25)
				var intercept_pos := _scud_pos_at(m, hit_t)
				intercept_pos.y = maxf(intercept_pos.y, target_pos.y + 42.0)
				var fly_s := maxf(0.35, hit_t - s_t)
				_fire_sam_interceptor(game, v, aad, m, intercept_pos, fly_s)
				state["sam"] = int(state["sam"]) + 1
				state["by"][vid] = true

			# 2. 自行高炮（Gepard / 09式自行高炮）
			elif aad_script == _flak_guns_script and int(state["flak"]) < FLAK_MAX_SHOTS_PER_SCUD:
				if int(aad.get("rounds")) < FLAK_ROUNDS_COST:
					continue
				var can_climb_f: bool = climbing and s_t >= 1.5 and _flat_dist(vpos, climb_pos) <= FLAK_CLIMB_RANGE
				var can_dive_f: bool = rem <= DIVE_S + 0.35 and _flat_dist(vpos, target_pos) <= FLAK_RANGE
				if not can_climb_f and not can_dive_f:
					continue
				var hit_t_f: float
				if can_climb_f:
					hit_t_f = minf(s_t + clampf(_flat_dist(vpos, climb_pos) / 180.0, 0.45, 1.1), t_fly - 0.4)
				else:
					hit_t_f = clampf(t_fly - _rng.randf_range(0.42, 1.05), s_t + 0.35, t_fly - 0.20)
				var intercept_pos_f := _scud_pos_at(m, hit_t_f)
				intercept_pos_f.y = maxf(intercept_pos_f.y, target_pos.y + 30.0)
				var fly_s_f := maxf(0.30, hit_t_f - s_t)
				_fire_flak_interceptor(game, v, aad, m, intercept_pos_f, fly_s_f)
				state["flak"] = int(state["flak"]) + 1
				state["by"][vid] = true

	for mid in _engaged.keys():
		if not alive_ids.has(mid):
			_engaged.erase(mid)


func _fire_sam_interceptor(game: Node, v: Node3D, aad: Node, scud: Node, intercept_pos: Vector3, fly_s: float) -> void:
	var from: Vector3 = v.global_position + Vector3.UP * 2.8
	if aad.has_method(&"_pivot_world"):
		from = aad.call(&"_pivot_world") + Vector3.UP * 0.6
	var dir := (intercept_pos - from).normalized()
	_slew_aa_turret(v, aad, dir)
	# 消耗 1 枚防空导弹并隐藏 1 根发射架导弹模型
	var rounds: int = int(aad.get("rounds"))
	aad.set("rounds", maxi(0, rounds - 1))
	aad.set("fired", int(aad.get("fired")) + 1)
	var rail_shown: Variant = aad.get("_rail_shown")
	var rails: Variant = aad.get("_rails")
	if rail_shown is Array and rails is Array:
		var idx: int = (rail_shown as Array).find(true)
		if idx >= 0 and idx < (rails as Array).size():
			rail_shown[idx] = false
			var rail_node: Node3D = rails[idx] as Node3D
			if is_instance_valid(rail_node):
				rail_node.visible = false
				from = rail_node.global_position + dir * 0.8
	if aad.has_method(&"launch_fx"):
		aad.call(&"launch_fx", from, from - dir * 1.4, dir)
	if _sfx_sam >= 0 and game.has_method(&"on_sound"):
		game.call(&"on_sound", null, from, _sfx_sam)

	_spawn_streak(game, from, intercept_pos, fly_s, true)
	_broadcast_launch(from, intercept_pos, true, fly_s)
	_active_shots.append({
		"scud": scud,
		"team": int(v.get("team")),
		"pos": intercept_pos,
		"left": fly_s,
		"will_hit": _rng.randf() <= SAM_HIT_CHANCE,
	})


func _fire_flak_interceptor(game: Node, v: Node3D, aad: Node, scud: Node, intercept_pos: Vector3, fly_s: float) -> void:
	var from: Vector3 = v.global_position + Vector3.UP * 2.4
	if aad.has_method(&"_pivot_world"):
		from = aad.call(&"_pivot_world") + Vector3.UP * 0.4
	var dir := (intercept_pos - from).normalized()
	_slew_aa_turret(v, aad, dir)
	var rounds: int = int(aad.get("rounds"))
	aad.set("rounds", maxi(0, rounds - FLAK_ROUNDS_COST))
	if _sfx_gun >= 0 and game.has_method(&"on_sound"):
		game.call(&"on_sound", null, from, _sfx_gun)

	_spawn_streak(game, from, intercept_pos, fly_s, false)
	_broadcast_launch(from, intercept_pos, false, fly_s)
	_active_shots.append({
		"scud": scud,
		"team": int(v.get("team")),
		"pos": intercept_pos,
		"left": fly_s,
		"will_hit": _rng.randf() <= FLAK_HIT_CHANCE,
	})


func _slew_aa_turret(v: Node3D, aad: Node, dir: Vector3) -> void:
	var hz := v.global_basis.z
	var hull_yaw := atan2(hz.x, hz.z)
	var want_yaw := wrapf(atan2(-dir.x, -dir.z) - hull_yaw, -PI, PI)
	var flat := Vector2(dir.x, dir.z).length()
	var want_pitch := clampf(atan2(dir.y, maxf(flat, 0.01)), 0.15, deg_to_rad(78.0))
	aad.set("_yaw", want_yaw)
	aad.set("_pitch", want_pitch)
	if aad.has_method(&"_apply"):
		aad.call(&"_apply")


func _tick_host_intercepts(game: Node, delta: float) -> void:
	var i := _active_shots.size() - 1
	while i >= 0:
		var shot: Dictionary = _active_shots[i]
		shot["left"] = float(shot["left"]) - delta
		var scud: Node = shot["scud"] as Node
		if not is_instance_valid(scud) or bool(scud.get("landed")):
			_active_shots.remove_at(i)
			i -= 1
			continue
		if float(shot["left"]) <= 0.0:
			_active_shots.remove_at(i)
			var at: Vector3 = shot["pos"]
			var aa_team: int = int(shot["team"])
			if bool(shot["will_hit"]):
				var target_pos: Vector3 = scud.get("target")
				_destroy_scud(game, scud, at, aa_team)
				_broadcast_kill(target_pos, at, aa_team)
			else:
				# 未命中时的空中近炸爆闪
				if game.has_method(&"flash_light"):
					game.call(&"flash_light", at, Color(1.0, 0.78, 0.45), 14.0)
		i -= 1


func _destroy_scud(game: Node, scud: Node, at: Vector3, aa_team: int) -> void:
	if is_instance_valid(scud) and not bool(scud.get("landed")):
		scud.set("landed", true)
		scud.set("_blew", false)
		var body: Node3D = scud.get("_body") as Node3D
		if is_instance_valid(body):
			body.visible = false
		var rv: Node3D = scud.get("_rv") as Node3D
		if is_instance_valid(rv):
			rv.visible = false
		var trail: Node = scud.get("_trail") as Node
		if is_instance_valid(trail) and bool(trail.get("open")):
			trail.call(&"close")
		scud.queue_free()
	_play_intercept_explosion(game, at, aa_team)
	_show_toast("Air defence intercepted an enemy tactical missile!")


func _play_intercept_explosion(game: Node, at: Vector3, aa_team: int) -> void:
	if not is_instance_valid(game):
		return
	if game.has_method(&"on_explosion"):
		game.call(&"on_explosion", at, aa_team, Vector3.DOWN, 1.35, _explosion_shell_kind)
	if game.has_method(&"flash_light"):
		game.call(&"flash_light", at, Color(1.0, 0.90, 0.62), 34.0)


func _spawn_streak(game: Node, from: Vector3, to: Vector3, duration: float, is_sam: bool) -> void:
	if not is_instance_valid(game):
		return
	var mesh_inst := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.86, 0.48) if is_sam else Color(1.0, 0.62, 0.25)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 4.0 if is_sam else 3.0
	var box := BoxMesh.new()
	box.size = Vector3(0.32, 0.32, 5.2) if is_sam else Vector3(0.16, 0.16, 7.5)
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light: OmniLight3D = null
	if is_sam:
		light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.72, 0.36)
		light.omni_range = 18.0
		light.light_energy = 5.0
		light.shadow_enabled = false
		mesh_inst.add_child(light)
	game.add_child(mesh_inst)
	mesh_inst.global_position = from
	var dir := (to - from).normalized()
	if dir.length_squared() > 0.001:
		var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
		mesh_inst.look_at(from + dir, up)
	_fx_streaks.append({
		"node": mesh_inst,
		"from": from,
		"to": to,
		"t": 0.0,
		"dur": maxf(0.15, duration),
	})


func _tick_fx_streaks(delta: float) -> void:
	var i := _fx_streaks.size() - 1
	while i >= 0:
		var item: Dictionary = _fx_streaks[i]
		var node: Node3D = item["node"] as Node3D
		if not is_instance_valid(node):
			_fx_streaks.remove_at(i)
			i -= 1
			continue
		item["t"] = float(item["t"]) + delta
		var u := clampf(float(item["t"]) / float(item["dur"]), 0.0, 1.0)
		var from: Vector3 = item["from"]
		var to: Vector3 = item["to"]
		node.global_position = from.lerp(to, u)
		if u >= 1.0:
			node.queue_free()
			_fx_streaks.remove_at(i)
		i -= 1


func _broadcast_launch(from: Vector3, to: Vector3, is_sam: bool, fly_s: float) -> void:
	if not bool(_net.call(&"is_host")):
		return
	var session: Node = _net.get("session")
	if not is_instance_valid(session) or not bool(session.call(&"has_live_clients")):
		return
	var buf: StreamPeerBuffer = _net.call(&"packet", INTERCEPT_PACKET)
	buf.put_u8(PACKET_VERSION)
	buf.put_u8(SUB_LAUNCH)
	buf.put_u8(1 if is_sam else 0)
	buf.put_float(from.x); buf.put_float(from.y); buf.put_float(from.z)
	buf.put_float(to.x); buf.put_float(to.y); buf.put_float(to.z)
	buf.put_float(fly_s)
	session.call(&"send", buf, 0)


func _broadcast_kill(target_pos: Vector3, at: Vector3, aa_team: int) -> void:
	if not bool(_net.call(&"is_host")):
		return
	var session: Node = _net.get("session")
	if not is_instance_valid(session) or not bool(session.call(&"has_live_clients")):
		return
	var buf: StreamPeerBuffer = _net.call(&"packet", INTERCEPT_PACKET)
	buf.put_u8(PACKET_VERSION)
	buf.put_u8(SUB_KILL)
	buf.put_u8(clampi(aa_team, 0, 255))
	buf.put_float(target_pos.x); buf.put_float(target_pos.y); buf.put_float(target_pos.z)
	buf.put_float(at.x); buf.put_float(at.y); buf.put_float(at.z)
	session.call(&"send", buf, 0)


func _on_packet(_from_id: int, buf: StreamPeerBuffer) -> void:
	if not bool(_net.call(&"puppet")):
		return
	if buf.get_available_bytes() < 3:
		return
	var ver := buf.get_u8()
	if ver != PACKET_VERSION:
		return
	var sub := buf.get_u8()
	var game := _battle()
	if game == null:
		return
	if sub == SUB_LAUNCH and buf.get_available_bytes() >= 29:
		var is_sam := buf.get_u8() != 0
		var from := Vector3(buf.get_float(), buf.get_float(), buf.get_float())
		var to := Vector3(buf.get_float(), buf.get_float(), buf.get_float())
		var fly_s := buf.get_float()
		_spawn_streak(game, from, to, fly_s, is_sam)
		if is_sam and _sfx_sam >= 0 and game.has_method(&"on_sound"):
			game.call(&"on_sound", null, from, _sfx_sam)
	elif sub == SUB_KILL and buf.get_available_bytes() >= 25:
		var aa_team := buf.get_u8()
		var target_pos := Vector3(buf.get_float(), buf.get_float(), buf.get_float())
		var at := Vector3(buf.get_float(), buf.get_float(), buf.get_float())
		var live_list: Variant = _scud_script.get("live")
		var matched: Node = null
		if live_list is Array:
			var best_d := 12.0
			for m in (live_list as Array):
				if not is_instance_valid(m) or bool(m.get("landed")):
					continue
				var tpos: Vector3 = m.get("target")
				var d := tpos.distance_to(target_pos)
				if d < best_d:
					best_d = d
					matched = m
		_destroy_scud(game, matched, at, aa_team)


func _scud_pos_at(m: Node, t: float) -> Vector3:
	var t_fly: float = float(m.get("t_fly"))
	var target: Vector3 = m.get("target")
	if not bool(m.get("_gone")) and t < t_fly - DIVE_S:
		var xf: Transform3D = m.call(&"climb_at", t)
		return xf.origin
	var t0 := t_fly - DIVE_S
	var k := clampf((t - t0) / DIVE_S, 0.0, 1.0)
	var d0: Vector3 = m.call(&"dive_start")
	return d0.lerp(target, k * (0.55 + 0.45 * k))


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
