extends Node

const SETTINGS := "user://defilade_smooth_graphics.cfg"
const HIGH := 4
const PERFORMANCE_BASE := 3
const TRAIL_PUFFS := 24
const SPARKS := 12
const CORPSE_TOTAL_LIFE_S := 60.0
const CORPSE_LINGER_S := 18.0
const CORPSE_CHECK_INTERVAL := 0.5
const CRATER_MIN_SIZE := 1.35
const CRATER_MIN_RADIUS_FALLBACK := 3.6
const EXPLOSION_SETTINGS := {
	"smoke_enabled": false,
	"dust_enabled": false,
	"chunk_enabled": false,
	"rocket_shock_enabled": false,
	"pop_enabled": false,
}


class FilteredCraterField extends CraterField:
	var inner: CraterField
	var min_radius := 3.6

	func bind_inner(base: CraterField, threshold: float) -> void:
		inner = base
		min_radius = threshold
		texture = base.texture
		half = base.half
		exact = base.exact
		count = base.count

	func setup(half_extent: float) -> void:
		if inner != null:
			inner.setup(half_extent)
			texture = inner.texture
			half = inner.half
			exact = inner.exact

	func apply_to(mat: ShaderMaterial) -> void:
		if inner != null:
			inner.apply_to(mat)

	func set_view_span(span: float) -> void:
		if inner != null:
			inner.set_view_span(span)

	func stamp(at: Vector3, radius: float, develop: float = 1.0) -> void:
		if inner == null or radius < min_radius:
			return
		inner.stamp(at, radius, develop)
		count = inner.count

	func queue_stamp(at: Vector3, radius: float, develop: float = 1.0) -> void:
		if inner == null or radius < min_radius:
			return
		inner.queue_stamp(at, radius, develop)

	func flush(delta: float) -> void:
		if inner != null:
			inner.flush(delta)
			count = inner.count

	func live() -> bool:
		return inner != null and inner.live()

	func sample(at: Vector3) -> Color:
		return inner.sample(at) if inner != null else Color(1.0, 0.0, 0.0, 0.0)


var _active := false
var _chinese := false
var _game: Node
var _quality_script: Script
var _card_memory: Script
var _net_script: Script
var _track_field_script: Script
var _explosion_preset: Resource
var _explosion_original := {}
var _flash_shadow_original := false
var _flash_shadow_overridden := false
var _track_globals_saved := false
var _track_fine_orig := true
var _track_pits_orig := true
var _tracks_ref: RefCounted
var _tracks_img_backup: Image
var _tracks_fine_backup := false
var _crater_arena: Node
var _crater_wrapper: FilteredCraterField
var _corpse_t := 0.0
var _client_dead_at := {}
var _budget_timer := 0.0
var _scene_id := 0
var _sun_shadows := {}
var _battle_arena_id := 0
var _slow_since := 0
var _large_battle_lod := false
var _owns_render_scale := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 10
	var config := ConfigFile.new()
	if config.load(SETTINGS) == OK:
		_active = bool(config.get_value("graphics", "smooth", false))
	var game_dir := OS.get_executable_path().get_base_dir()
	if config.load(game_dir.path_join("Defilade-zh-CN/settings.cfg")) == OK:
		_chinese = bool(config.get_value("zh", "enabled", true))
	else:
		_chinese = TranslationServer.get_locale().begins_with("zh")
	_quality_script = load("res://scripts/core/quality.gd") as Script
	_net_script = load("res://scripts/core/net.gd") as Script
	_track_field_script = load("res://scripts/world/track_field.gd") as Script
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if entry.class == &"CardMemory":
			_card_memory = load(entry.path) as Script
			break
	if _active:
		_apply_track_globals()


func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	var id := scene.get_instance_id() if is_instance_valid(scene) else 0
	if id != _scene_id:
		_scene_id = id
		_budget_timer = 0.0
		_restore_effects()
		_client_dead_at.clear()
		_corpse_t = 0.0
		_game = scene if is_instance_valid(scene) and scene.has_method(&"_apply_fx_quality") else null
	if not is_instance_valid(_game):
		return

	if _active:
		_tick_corpse_cleanup(delta)
	_budget_timer -= delta
	if _budget_timer > 0.0:
		return
	_budget_timer = 0.25
	for property in [&"tester_menu", &"pause_menu"]:
		var menu := _game.get(property) as CanvasLayer
		if is_instance_valid(menu):
			_bind_menu(menu)
			_refresh_label(menu)
	if _active:
		_apply_budget()
		_apply_arena_optimizations()


func _bind_menu(menu: CanvasLayer) -> void:
	var row := menu.get("_gfx_row") as Button
	if not is_instance_valid(row) or row.has_meta(&"smooth_graphics"):
		return
	var arrows: Array[Button] = []
	for child in row.get_children():
		if child is Button:
			arrows.append(child)
	if arrows.size() != 2:
		return
	var buttons: Array[Button] = [row, arrows[0], arrows[1]]
	for button in buttons:
		if button.pressed.get_connections().size() != 1:
			return
	for index in buttons.size():
		var button := buttons[index]
		button.pressed.disconnect(button.pressed.get_connections()[0].callable)
		button.pressed.connect(_nudge.bind(menu, -1 if index == 1 else 1))
	row.set_meta(&"smooth_graphics", true)


func _input(event: InputEvent) -> void:
	if not is_instance_valid(_game) or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode not in [KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D]:
		return
	var row := get_viewport().gui_get_focus_owner() as Button
	if not is_instance_valid(row) or not row.is_visible_in_tree() or not row.has_meta(&"smooth_graphics"):
		return
	for property in [&"tester_menu", &"pause_menu"]:
		var menu := _game.get(property) as CanvasLayer
		if is_instance_valid(menu) and menu.get("_gfx_row") == row:
			get_viewport().set_input_as_handled()
			_nudge(menu, -1 if event.keycode in [KEY_LEFT, KEY_A] else 1)
			return


func _nudge(menu: CanvasLayer, direction: int) -> void:
	var base := _base_preset()
	var selected := int(menu.get("graphics_preset"))
	if _active:
		_active = false
		_restore_effects()
		var next := maxi(0, base - 1) if direction < 0 else base
		_game.call(&"set_graphics", next)
		menu.call(&"set_graphics_preset", next)
		menu.call(&"_refresh_reflections")
	elif (selected == base and direction < 0) or (selected == base - 1 and direction > 0):
		_active = true
		_apply_track_globals()
		_apply_budget()
		_apply_arena_optimizations()
		_refresh_label(menu)
	else:
		menu.call(&"_nudge_graphics", direction)
		return
	var config := ConfigFile.new()
	config.set_value("graphics", "smooth", _active)
	if config.save(SETTINGS) != OK:
		push_warning("[Optimized High] Could not save graphics settings.")


func _refresh_label(menu: CanvasLayer) -> void:
	if not _active:
		return
	var row := menu.get("_gfx_row") as Button
	var note := menu.get("_gfx_note") as Label
	if not is_instance_valid(row) or not row.is_visible_in_tree() or not is_instance_valid(note):
		return
	var description := "Native resolution, crisp distant silhouettes, reduced shadows and cosmetic effects." if _chinese else \
		"Native 3D resolution and crisp distant silhouettes, with reduced shadows and cosmetic effects."
	var label := "Optimized High" if _chinese else "Performance - High"
	var value := row.get_meta(&"value", null) as Label
	if is_instance_valid(value) and value.text != label:
		value.text = label
	if note.text != description:
		note.text = description


func _base_preset() -> int:
	return mini(HIGH, int(_card_memory.call(&"ceiling"))) if _card_memory != null else HIGH


func _apply_track_globals() -> void:
	if _track_field_script == null:
		return
	if not _track_globals_saved:
		_track_fine_orig = bool(_track_field_script.get("fine_enabled"))
		_track_pits_orig = bool(_track_field_script.get("pits_enabled"))
		_track_globals_saved = true
	_track_field_script.set("fine_enabled", false)
	_track_field_script.set("pits_enabled", false)


func _restore_track_globals() -> void:
	if _track_globals_saved and _track_field_script != null:
		_track_field_script.set("fine_enabled", _track_fine_orig)
		_track_field_script.set("pits_enabled", _track_pits_orig)
		_track_globals_saved = false


func _apply_arena_optimizations() -> void:
	var arena := _game.get("arena") as Node
	if not is_instance_valid(arena):
		return
	# 1. 关闭车辙印（同时清空地形着色器采样与脏区块上传）
	var tracks: RefCounted = arena.get("tracks")
	if tracks != null and tracks != _tracks_ref:
		_tracks_ref = tracks
		_tracks_img_backup = tracks.get("_img") as Image
		_tracks_fine_backup = bool(tracks.get("_fine"))
	if tracks != null:
		if tracks.get("_img") != null or bool(tracks.get("_fine")) or bool(tracks.get("_live")):
			tracks.set("_img", null)
			tracks.set("_fine", false)
			tracks.set("_live", false)
			tracks.set("_dirty", false)
			tracks.set("_human_dirty", false)
			var ft_dirty: Variant = tracks.get("_ft_dirty")
			if ft_dirty is Dictionary:
				ft_dirty.clear()
			var fp_dirty: Variant = tracks.get("_fp_dirty")
			if fp_dirty is Dictionary:
				fp_dirty.clear()
			var mats: Variant = tracks.get("_mats")
			if mats is Array:
				for mat in mats:
					if mat is ShaderMaterial:
						mat.set_shader_parameter("track_active", 0.0)
						mat.set_shader_parameter("track_fine_on", 0.0)

	# 2. 过滤中小口径弹坑（仅保留大口径火炮、火箭炮、重磅炸弹与战术导弹弹坑）
	var craters: Variant = arena.get("craters")
	if craters is CraterField and not (craters is FilteredCraterField):
		var min_r := CRATER_MIN_RADIUS_FALLBACK
		if _explosion_preset != null and _explosion_preset.has_method(&"scar_radius"):
			min_r = maxf(CRATER_MIN_RADIUS_FALLBACK, float(_explosion_preset.call(&"scar_radius", CRATER_MIN_SIZE)))
		var wrapper := FilteredCraterField.new()
		wrapper.bind_inner(craters as CraterField, min_r)
		arena.set("craters", wrapper)
		_crater_arena = arena
		_crater_wrapper = wrapper


func _restore_arena_optimizations() -> void:
	if _tracks_ref != null:
		if _tracks_img_backup != null:
			_tracks_ref.set("_img", _tracks_img_backup)
		_tracks_ref.set("_fine", _tracks_fine_backup)
		_tracks_ref = null
		_tracks_img_backup = null
	if is_instance_valid(_crater_arena) and _crater_wrapper != null:
		if _crater_arena.get("craters") == _crater_wrapper and _crater_wrapper.inner != null:
			_crater_arena.set("craters", _crater_wrapper.inner)
	_crater_arena = null
	_crater_wrapper = null


func _tick_corpse_cleanup(delta: float) -> void:
	if _game.get("arena") == null or bool(_game.get("_menu_backdrop")):
		return
	_corpse_t += delta
	if _corpse_t < CORPSE_CHECK_INTERVAL:
		return
	_corpse_t = 0.0

	var is_puppet: bool = _net_script != null and bool(_net_script.call(&"puppet"))
	if not is_puppet:
		var round_t: float = float(_game.get("_round_t"))
		var retired: Variant = _game.get("retired")
		var retired_at: Variant = _game.get("_retired_at")
		var sinking: Variant = _game.get("_sinking")
		if not (retired is Array) or not (retired_at is Dictionary):
			return
		var linger_after_retire := maxf(1.0, CORPSE_TOTAL_LIFE_S - CORPSE_LINGER_S)
		var started := 0
		for s in retired:
			if started >= 8:
				break
			if not is_instance_valid(s) or not retired_at.has(s):
				continue
			if sinking is Array and sinking.has(s):
				continue
			var age := round_t - float(retired_at[s])
			if age >= linger_after_retire:
				retired_at.erase(s)
				_game.call(&"_sink_and_free", s, 1.2, 3.5)
				started += 1
		return

	# 联机客户端：若房主未开启短时清理，本地在 60 秒后隐藏已阵亡尸体以减轻渲染负载
	var now_s := float(Time.get_ticks_msec()) * 0.001
	var seen := {}
	for list_name in [&"retired", &"soldiers"]:
		var arr: Variant = _game.get(list_name)
		if not (arr is Array):
			continue
		for s in arr:
			if not is_instance_valid(s):
				continue
			if not bool(s.get("dead")) and not bool(s.get("retired")):
				continue
			var iid: int = s.get_instance_id()
			seen[iid] = true
			if not _client_dead_at.has(iid):
				_client_dead_at[iid] = now_s
			elif now_s - float(_client_dead_at[iid]) >= CORPSE_TOTAL_LIFE_S:
				if s is Node3D and (s as Node3D).visible:
					(s as Node3D).visible = false
					s.set_process(false)
					s.set_physics_process(false)
	for iid in _client_dead_at.keys():
		if not seen.has(iid):
			_client_dead_at.erase(iid)


func _performance_base() -> int:
	var arena: Node = _game.get("arena")
	var id := arena.get_instance_id() if is_instance_valid(arena) else 0
	if id != _battle_arena_id:
		_battle_arena_id = id
		_slow_since = 0
		_large_battle_lod = false
	if not _large_battle_lod:
		if id == 0 or get_tree().paused or bool(_game.get("_menu_backdrop")) or float(_game.get("_round_t")) < 4.0:
			_slow_since = 0
		elif Engine.get_frames_per_second() >= 32.0 or (_game.get("soldiers").size() < 140 and _game.get("vehicles").size() < 40):
			_slow_since = 0
		elif _slow_since == 0:
			_slow_since = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - _slow_since >= 2500:
			_large_battle_lod = true
	var base := PERFORMANCE_BASE
	if _large_battle_lod:
		base = 1 if _game.get("soldiers").size() >= 300 else 2
	return mini(base, _base_preset())


func _apply_budget() -> void:
	var quality: RefCounted = _game.get("quality")
	if quality == null:
		return
	# The native adaptive scaler can otherwise resize the target between budget updates.
	# Use the engine's own runtime override without changing the saved full-resolution setting.
	if float(_game.get("_rscale_force")) <= 0.0:
		_game.set("_rscale_force",1.0)
		_owns_render_scale = true
	var sun := _game.get("_sun") as DirectionalLight3D
	if is_instance_valid(sun) and not _sun_shadows.has(sun):
		_sun_shadows[sun] = sun.shadow_enabled
	var base := _performance_base()
	if int(quality.get("preset")) != base:
		_game.call(&"set_graphics", base)
		for property in [&"tester_menu", &"pause_menu"]:
			var menu := _game.get(property) as CanvasLayer
			if is_instance_valid(menu):
				menu.call(&"set_graphics_preset", base)

	# PuffBatch and spark pools are visual only. BlastSmoke also affects sight,
	# so keep its pool, lifetime and concealment settings at their native values.
	if int(_game.get("_puff_cap")) > TRAIL_PUFFS:
		_game.set("_puff_cap", TRAIL_PUFFS)
	if int(_game.get("_spark_cap")) > SPARKS:
		_game.set("_spark_cap", SPARKS)
	if not _flash_shadow_overridden:
		_flash_shadow_original = bool(_game.get("_no_flash_shadow"))
		_flash_shadow_overridden = true
	_game.set("_no_flash_shadow", true)
	# The game already adjusts the sun's shadow distance for the camera zoom.
	# Keep its primary shadow active across the entire battlefield zoom range.
	if is_instance_valid(sun):
		var want := not bool(_game.get("_menu_backdrop")) and not bool(_game.get("_no_sun_shadow"))
		if sun.shadow_enabled != want:
			sun.shadow_enabled = want
	for light in _game.get("_sun_shares"):
		_disable_sun_shadow(light as DirectionalLight3D)
	var preset := _game.get("_explosion_preset") as Resource
	if preset != _explosion_preset:
		_restore_explosion_settings()
		_explosion_preset = preset
		if preset != null:
			for field: String in EXPLOSION_SETTINGS:
				_explosion_original[field] = preset.get(field)
				preset.set(field, EXPLOSION_SETTINGS[field])
			_explosion_original["flash_range"] = preset.get("flash_range")
			preset.set("flash_range", float(_explosion_original["flash_range"]) * 0.65)

	var viewport := _game.get_viewport()
	if viewport.msaa_3d != Viewport.MSAA_DISABLED:
		viewport.msaa_3d = Viewport.MSAA_DISABLED
		quality.call(&"_tell_engine_samples", Viewport.MSAA_DISABLED)
	if _owns_render_scale and (not is_equal_approx(viewport.scaling_3d_scale, 1.0) or viewport.scaling_3d_mode != Viewport.SCALING_3D_MODE_BILINEAR):
		quality.call("apply_render_scale",viewport,1.0,1.0)
	if viewport.screen_space_aa != Viewport.SCREEN_SPACE_AA_DISABLED:
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	if viewport.use_taa:
		viewport.use_taa = false


func _disable_sun_shadow(light: DirectionalLight3D) -> void:
	if is_instance_valid(light) and light.shadow_enabled:
		_sun_shadows[light] = true
		light.shadow_enabled = false


func _restore_effects() -> void:
	if _owns_render_scale and is_instance_valid(_game) and is_equal_approx(float(_game.get("_rscale_force")),1.0):
		_game.set("_rscale_force",0.0)
		var quality: RefCounted = _game.get("quality")
		if _game.is_inside_tree() and quality != null:
			quality.call("apply_render_scale",_game.get_viewport(),float(_game.get("_adapt_scale")))
	_owns_render_scale = false
	_battle_arena_id = 0
	_slow_since = 0
	_large_battle_lod = false
	for light in _sun_shadows:
		if is_instance_valid(light):
			light.shadow_enabled = _sun_shadows[light]
	_sun_shadows.clear()
	_restore_explosion_settings()
	_restore_arena_optimizations()
	if not _active:
		_restore_track_globals()
	if _flash_shadow_overridden:
		if is_instance_valid(_game):
			_game.set("_no_flash_shadow", _flash_shadow_original)
		_flash_shadow_overridden = false


func _restore_explosion_settings() -> void:
	if _explosion_preset != null:
		for field: String in _explosion_original:
			_explosion_preset.set(field, _explosion_original[field])
	_explosion_preset = null
	_explosion_original.clear()
