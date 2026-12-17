extends Node
## The installer loads this script alone in a temporary game copy. During
## normal play the same checks run before the first resource overlay.
const BASE_VERSION := "0.1.247"
const BASE_STAMP := "17 Dec 09:19"
const LANGUAGE_SHA := "5d439465b1b88d4121c9e9a9fcf65837ef314443c51ddf8b6222f2304bb7e49c"
static var _checked := false
static var _compatible := false
static var _failure := ""
static var _notified := false

static func version_info() -> Dictionary:
	var stamp := load("res://scripts/core/build_stamp.gd") as Script
	return stamp.get_script_constant_map() if stamp != null else {}

static func supported_series(info: Dictionary) -> bool:
	var v := str(info.get("VERSION", "")).split(".")
	return v.size() == 3 and v[0] == "0" and v[1] == "1" and v[2].is_valid_int() and int(v[2]) >= 243 and not str(info.get("STAMP", "")).is_empty()

static func fingerprint(info: Dictionary) -> String:
	if info.get("VERSION") == BASE_VERSION and info.get("STAMP") == BASE_STAMP:
		return ""
	return ("%s/%s" % [info.VERSION, info.STAMP]).sha256_text().left(12)

static func _mods() -> String:
	return OS.get_executable_path().get_base_dir().path_join("mods")

static func _read(name: String) -> Variant:
	var path := _mods().path_join(name)
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null

static func check_scripts() -> String:
	var network: Variant = _read("defilade_lan/network_files.json")
	if not network is Dictionary or network.size() != 6:
		return "联机校验清单不完整"
	var expected: Dictionary = network.duplicate()
	var manifests := {"defilade_lan/native_overlay.json": 66, "direct_range/weapon_balance.json": 35}
	for name: String in manifests:
		var entries: Variant = _read(name)
		if not entries is Array or entries.size() != manifests[name]:
			return "模组校验清单不完整 " + name
		for entry: Dictionary in entries:
			var path := "res://" + str(entry.get("file", ""))
			var digest := str(entry.get("sha256", ""))
			if expected.get(path, digest) != digest:
				return "校验清单冲突 " + path
			expected[path] = digest
	for path: String in expected:
		if not path.begins_with("res://scripts/") or str(expected[path]).length() != 64 or FileAccess.get_sha256(path) != expected[path]:
			return "需要重新适配 " + path
	return ""

static func gameplay() -> bool:
	# Later checks see patched bytes. Cache the result for this process only.
	if not _checked:
		_checked = true
		var info := version_info()
		var reason := check_scripts() if supported_series(info) else "游戏版本不在支持范围"
		_compatible = reason.is_empty()
		if not _compatible:
			_failure = reason
			push_warning("[兼容检查] 暂停玩法模组，" + reason)
		elif not fingerprint(info).is_empty():
			print("[兼容检查] 自动适配 v", info.VERSION, " ", info.STAMP)
	return _compatible

static func allow(node: Node) -> bool:
	if gameplay():
		return true
	node.process_mode = Node.PROCESS_MODE_DISABLED
	if not _notified and node.is_inside_tree() and DisplayServer.get_name() != "headless":
		_notified = true
		var notice := AcceptDialog.new()
		notice.process_mode = Node.PROCESS_MODE_ALWAYS
		notice.title = "Defilade 社区整合包兼容检查"
		notice.dialog_text = "当前游戏与整合包不兼容，已暂停玩法模组（含 F8、F10）。\n%s\n请退出游戏并安装适配当前版本的整合包。" % _failure
		notice.ok_button_text = "知道了"
		notice.confirmed.connect(notice.queue_free)
		notice.canceled.connect(notice.queue_free)
		node.add_child(notice)
		notice.popup_centered.call_deferred()
	return false

# Only the isolated installer copy registers this script as main.gd.
func _init() -> void:
	var edition := OS.get_environment("DEFILADE_COMPAT_CHECK")
	if edition not in ["Full", "ZH"]:
		return
	var info := version_info()
	var reason := ""
	if not supported_series(info):
		reason = "游戏版本不在支持范围"
	elif FileAccess.get_sha256("res://Assets/lang/zh_CN.json") != LANGUAGE_SHA:
		reason = "官方中文词库变化，需要重新适配"
	elif edition == "Full":
		reason = check_scripts()
	var report := FileAccess.open(_mods().path_join("compat-result.txt"), FileAccess.WRITE)
	if report != null:
		report.store_string("OK %s %s" % [info.VERSION, info.STAMP] if reason.is_empty() else "FAIL " + reason)
		report.close()

func _ready() -> void:
	get_tree().quit()
