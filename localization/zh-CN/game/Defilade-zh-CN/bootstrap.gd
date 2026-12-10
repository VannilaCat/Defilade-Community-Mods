extends Node
## Defilade 简体中文补丁启动器（autoload，最先运行）。
## Steam 直启：游戏目录的 avrt.dll 在引擎加载插件时把本脚本注册为 autoload（游戏自己的 Defilade.pck 已由引擎挂载）。
## 独立启动（macOS 等）：由启动配置注册，本脚本再挂载原版资源包。
## 1. 叠加汉化资源包 zh_resources.zip（替换少量脚本与字幕；游戏版本不同时只用原版没改动的那部分）
## 2. 注册运行时翻译，让所有控件文字自动走 Zh.t()（Zh = Defilade-zh-CN/zh.gd，运行时加载，不依赖全局类）

const ORIGINAL := "Defilade.original.pck"
const OVERLAY := "Defilade-zh-CN/zh_resources.zip"
const SETTINGS := "Defilade-zh-CN/settings.cfg"
const BUILT_FOR := "Defilade-zh-CN/built_for.cfg"
const INDEX := "Defilade-zh-CN/overlay_index.json"

var scripts_ok := false
## 汉化运行库 zh.gd（脚本对象，静态函数 t / attach / release …）
static var Z: Script = null
## Steam 直启（引擎已挂载游戏资源包）：不需要启动前适配，跳过“游戏已更新”提示
var steam_direct := false



## 读取当前挂载的游戏版本（BuildStamp 的常量），失败时返回 "?"。
static func _game_version() -> String:
	var path := "res://scripts/core/build_stamp.gd"
	if not ResourceLoader.exists(path):
		return "?"
	var scr := load(path) as Script
	if scr == null:
		return "?"
	var c := scr.get_script_constant_map()
	return "%s %s" % [c.get("VERSION", "?"), c.get("STAMP", "?")]


## 游戏版本与汉化不同时：从汉化资源包里挑出“对应原版文件没有改动”的文件，另存为一个小包。
## 原版脚本没变，汉化版就是安全的；变了的文件保持原版（只靠词库翻译）。
## 结果按 游戏版本 + 汉化包 缓存在 user:// 里，只在第一次启动新版本时计算。
const TUTORIAL_FILES := [
	"Assets/Audio/tutorial/tutorial.json",
	"scripts/fx/coach_voice.gdc",
	"scripts/modes/first_battle_lines.gdc",
	"scripts/ui/coach.gdc",
	"scripts/ui/tutorial.gdc",
]


static func _partial_overlay(dir: String, overlay: String, game_ver: String, tutorial_on: bool) -> String:
	var index = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(INDEX)))
	if not index is Dictionary:
		return ""
	var pack_id := OS.get_environment("DEFILADE_ZH_PACK_ID")
	var pack := dir.path_join("Defilade.pck")
	var pack_date := FileAccess.get_modified_time(pack) if FileAccess.file_exists(pack) else 0
	var key := (game_ver + pack_id + str(pack_date) + str(tutorial_on) +
		FileAccess.get_md5(overlay) + FileAccess.get_md5(dir.path_join(INDEX))).md5_text().left(12)
	var cache := "user://zh_overlay_%s.zip" % key
	var info := "user://zh_overlay_%s.txt" % key
	if FileAccess.file_exists(cache):
		# 缓存可能因上次写到一半退出、或两个游戏进程同时生成而损坏：打不开就删掉重建
		var check := ZIPReader.new()
		var good := check.open(cache) == OK
		if good:
			good = not check.get_files().is_empty()
			check.close()
		if good:
			print("[zh-CN] 逐文件复用汉化补丁：" + FileAccess.get_file_as_string(info))
			return cache
		push_warning("[zh-CN] 汉化补丁缓存已损坏，重新生成：" + cache)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cache))
	var zr := ZIPReader.new()
	if zr.open(overlay) != OK:
		return ""
	var zp := ZIPPacker.new()
	var tmp := cache + ".%d.tmp" % OS.get_process_id()
	if zp.open(tmp) != OK:
		zr.close()
		return ""
	var kept := 0
	var dropped := PackedStringArray()
	var tutorial_ready := tutorial_on
	for path in TUTORIAL_FILES:
		if not zr.file_exists(path) or not index.has(path) or FileAccess.get_md5("res://" + path) != String(index[path]):
			tutorial_ready = false
			break
	# 汉化自带的文件（不对应原版文件，如 Defilade-zh-CN/zh.gd）总是保留
	for path in zr.get_files():
		if path == "Defilade-zh-CN/zh.gd":
			zp.start_file(path)
			zp.write_file(zr.read_file(path))
			zp.close_file()
	for path in index:
		if path in TUTORIAL_FILES and not tutorial_ready:
			dropped.append(String(path).get_file())
		elif zr.file_exists(path) and FileAccess.get_md5("res://" + String(path)) == String(index[path]):
			zp.start_file(path)
			zp.write_file(zr.read_file(path))
			zp.close_file()
			kept += 1
		else:
			dropped.append(String(path).get_file())
	zp.close()
	zr.close()
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(cache)) != OK:
		# 另一个进程已经先生成好了同一个缓存：用它的，删掉自己的临时文件
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	var summary := "%d / %d 个文件可用%s" % [kept, index.size(),
		("；已改动、改用原版：" + ", ".join(dropped)) if not dropped.is_empty() else ""]
	var f := FileAccess.open(info, FileAccess.WRITE)
	if f:
		f.store_string(summary)
		f.close()
	print("[zh-CN] 逐文件复用汉化补丁：" + summary)
	return cache if kept > 0 else ""


class ZhTranslation extends Translation:
	var z: Script
	func _get_message(src_message: StringName, _context: StringName) -> StringName:
		var s := String(src_message)
		var r: String = z.t(s)
		return StringName(r) if r != s else StringName()


var _missing_timer := 0.0
## 注册到 TranslationServer 的翻译对象（脚本对象），退出前必须注销
var _translations: Array[Translation] = []


func _init() -> void:
	var dir := OS.get_executable_path().get_base_dir()
	var mac_root := OS.get_environment("DEFILADE_ZH_ROOT")
	if not mac_root.is_empty():
		dir = mac_root
	var cfg := ConfigFile.new()
	cfg.load(dir.path_join(SETTINGS))
	# 游戏资源包可能已由引擎挂载（未改名安装 / Steam 更新后），这时不再重复加载
	var mounted := ResourceLoader.exists("res://scenes/main.tscn")
	if not mounted:
		# 优先用 Steam 原样保留的 Defilade.pck（由 Defilade_zh.exe 启动时）；
		# 旧版安装方式会把它改名为 Defilade.original.pck
		var original := OS.get_environment("DEFILADE_ZH_SOURCE")
		if original.is_empty():
			original = String(cfg.get_value("zh", "original_pck", ""))
		for cand in [original, dir.path_join("Defilade.pck"), dir.path_join(ORIGINAL)]:
			if cand != "" and FileAccess.file_exists(cand):
				original = cand
				break
		if not ProjectSettings.load_resource_pack(original, false):
			push_error("[zh-CN] 无法加载原版资源包 " + original)
			return
		print("[zh-CN] 资源包：" + original.get_file())
	else:
		steam_direct = true
		print("[zh-CN] Steam 直启：游戏资源包已由引擎挂载")
	# 诊断：probe=true 时打印若干关键文件在 res:// 下的 md5，用于核对读到的是哪一份
	if bool(cfg.get_value("zh", "probe", false)):
		for p in ["res://project.binary", "res://.godot/global_script_class_cache.cfg", "res://.godot/uid_cache.bin",
				"res://.godot/extension_list.cfg", "res://scripts/core/game.gdc", "res://scripts/core/build_stamp.gdc"]:
			print("[zh-CN] probe %s exists=%s size=%d md5=%s" % [p, FileAccess.file_exists(p),
				FileAccess.get_file_as_bytes(p).size(), FileAccess.get_md5(p)])
	var on := bool(cfg.get_value("zh", "enabled", true))
	if not on or OS.get_cmdline_user_args().has("--defilade-no-zh"):
		print("[zh-CN] Localization disabled for this launch.")
		return
	var runtime_only := bool(cfg.get_value("zh", "runtime_only", false)) or OS.get_cmdline_user_args().has("--defilade-zh-runtime-only")
	# Steam 热更新和不同平台都可能有资源差异，始终验证原版文件。
	var game_ver := _game_version()
	var built := ConfigFile.new()
	built.load(dir.path_join(BUILT_FOR))
	var built_ver := "%s %s" % [built.get_value("game", "version", "?"), built.get_value("game", "stamp", "?")]
	scripts_ok = game_ver == built_ver and mac_root.is_empty()
	print("[zh-CN] 游戏 %s%s · 汉化对应 %s · 脚本补丁按原始文件校验" % [game_ver,
		"（引擎已挂载）" if mounted else "", built_ver])
	# 中文断行依赖 ICU 数据（游戏目录下的 icudt_godot.dat，引擎启动时自动加载）
	var wb := TextServerManager.get_primary_interface().string_get_word_breaks("地图边缘", "zh")
	print("[zh-CN] 中文断行数据：%s" % ("已加载" if wb.size() == 4 else "未加载（%d）" % wb.size()))
	shot_every = float(cfg.get_value("zh", "screenshot_every", 0.0))
	# 仅供测试：test_keys="25:Enter,30:Down,31:Enter" —— 在指定秒数注入按键
	for part in String(cfg.get_value("zh", "test_keys", "")).split(",", false):
		var kv := part.split(":")
		if kv.size() == 2:
			_keys.append([float(kv[0]), OS.find_keycode_from_string(kv[1].strip_edges())])
	var overlay := dir.path_join(OVERLAY)
	if runtime_only:
		print("[zh-CN] Runtime-only Chinese translation. Native game scripts retained.")
	elif FileAccess.file_exists(overlay):
		var pack := _partial_overlay(dir, overlay, game_ver, bool(cfg.get_value("zh", "tutorial_overlays", true)))
		if pack != "" and not ProjectSettings.load_resource_pack(pack, true):
			push_error("[zh-CN] 无法加载汉化资源包 " + pack)
	# 补丁脚本里 const Zh = preload("res://Defilade-zh-CN/zh.gd")：资源包挂上后两边是同一个脚本对象
	Z = load("res://Defilade-zh-CN/zh.gd") if ResourceLoader.exists("res://Defilade-zh-CN/zh.gd") 		else load(dir.path_join("Defilade-zh-CN/zh.gd"))
	if Z == null:
		push_error("[zh-CN] 无法加载汉化运行库 zh.gd")
		return
	Z.log_missing = bool(cfg.get_value("zh", "log_missing", false))
	if Z.load_catalog():
		# 同时注册到 zh_CN 和 en：v0.1.207 起游戏启动时会强制 set_locale("en")，
		# 而 en 也是回退语言，这样无论游戏切到哪种语言都能翻译。
		for loc in ["zh_CN", "en"]:
			var tr := ZhTranslation.new()
			tr.z = Z
			tr.locale = loc
			TranslationServer.add_translation(tr)
			_translations.append(tr)
		TranslationServer.set_locale("zh_CN")
		var fb := ThemeDB.fallback_font
		if fb != null and fb.fallbacks.is_empty():
			Z.attach(fb, 400)


## 资源包在上次适配（state.cfg，由 zh-tools.ps1 写入）之后被 Steam 更新过？
static func _stale(dir: String) -> bool:
	var st := ConfigFile.new()
	if st.load(dir.path_join("Defilade-zh-CN/state.cfg")) != OK:
		return false
	var pck := dir.path_join("Defilade.pck")
	if not FileAccess.file_exists(pck):
		return false
	var f := FileAccess.open(pck, FileAccess.READ)
	if f == null:
		return false
	var now := "%d:%d" % [f.get_length(), FileAccess.get_modified_time(pck)]
	f.close()
	return String(st.get_value("state", "pck", now)) != now


## 屏幕顶部显示一条提示，20 秒后消失。
func _notice(text: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 128
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.08, 0.92)
	sb.border_color = Color(0.93, 0.81, 0.56)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", sb)
	var label := Label.new()
	label.text = text
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(0.93, 0.81, 0.56))
	panel.add_child(label)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 40)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	layer.add_child(panel)
	get_tree().root.add_child(layer)
	get_tree().create_timer(20.0).timeout.connect(layer.queue_free)


func _enter_tree() -> void:
	if Z == null:
		set_process(false)
		return
	if Z.enabled and not steam_direct and _stale(OS.get_executable_path().get_base_dir()):
		print("[zh-CN] 资源包在上次适配后已更新")
		_notice.call_deferred("检测到游戏已更新。请从桌面的“Defilade 中文版”启动一次，汉化会自动适配新版本。")
	if Z.enabled:
		get_tree().root.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS
	set_process(Z.log_missing or shot_every > 0.0 or not _keys.is_empty())


var _keys: Array = []
var _clock := 0.0
var shot_every := 0.0
var _shot_t := 0.0
var _shot_n := 0


func _process(delta: float) -> void:
	_clock += delta
	while not _keys.is_empty() and _clock >= float(_keys[0][0]):
		var code: int = _keys.pop_front()[1]
		for down in [true, false]:
			var ev := InputEventKey.new()
			ev.keycode = code
			ev.physical_keycode = code
			ev.pressed = down
			Input.parse_input_event(ev)
	_missing_timer += delta
	if _missing_timer > 20.0 and Z != null:
		_missing_timer = 0.0
		Z.save_missing()
	if shot_every > 0.0:
		_shot_t += delta
		if _shot_t >= shot_every:
			_shot_t = 0.0
			_shot_n += 1
			var img := get_viewport().get_texture().get_image()
			if img:
				img.save_png("user://zh_shot_%02d.png" % _shot_n)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if Z != null and Z.log_missing:
			Z.save_missing()
	if what == NOTIFICATION_PREDELETE:
		_release()


func _exit_tree() -> void:
	_release()


## 退出时注销翻译：引擎关闭时先销毁脚本系统、后销毁 TranslationServer，
## 若脚本翻译对象还挂在 TranslationServer 上，释放它们会访问已销毁的脚本系统而崩溃。
func _release() -> void:
	for tr in _translations:
		TranslationServer.remove_translation(tr)
	_translations.clear()
	if Z != null:
		Z.release()
