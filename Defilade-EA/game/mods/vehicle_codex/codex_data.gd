extends RefCounted
## Live runtime vehicle data collector for the F10 Multiplayer Lobby Vehicle Codex.
## Reads live constants, prices (via SupplyNet.unit_price), ranges, HP, airframe specs,
## vanilla/mod card textures, and mod overrides directly from loaded engine scripts.

const FACTION_ORDER: PackedStringArray = ["blue", "red", "rebel", "china"]
const ROLE_ORDER: PackedStringArray = ["mbt", "ifv", "light", "aa", "artillery", "heli", "infantry", "squad", "support"]


static func is_zh() -> bool:
	# The mod UI setting is independent of the game's Simplified Chinese catalog.
	var cfg := ConfigFile.new()
	cfg.load(OS.get_executable_path().get_base_dir().path_join("Defilade-zh-CN/settings.cfg"))
	return bool(cfg.get_value("mod", "chinese", true))


static func _load_script(path: String) -> Script:
	if path.is_empty():
		return null
	if path.begins_with("res://"):
		if not ResourceLoader.exists(path):
			return null
		return load(path) as Script
	if not FileAccess.file_exists(path):
		return null
	return load(path) as Script


static func _load_global_class(cls_name: String) -> Script:
	var gcl: Array[Dictionary] = ProjectSettings.get_global_class_list()
	for entry: Dictionary in gcl:
		if str(entry.get("class", "")) == cls_name:
			return _load_script(str(entry.get("path", "")))
	return null


static func _cmap(scr: Script) -> Dictionary:
	if scr == null:
		return {}
	var m: Variant = scr.get_script_constant_map()
	return m as Dictionary if m is Dictionary else {}


static func _cfloat(m: Dictionary, key: String, fallback: float = 0.0) -> float:
	if not m.has(key):
		return fallback
	var v: Variant = m[key]
	if v is float or v is int:
		return float(v)
	return fallback


static func _cint(m: Dictionary, key: String, fallback: int = 0) -> int:
	if not m.has(key):
		return fallback
	var v: Variant = m[key]
	if v is int or v is float:
		return int(v)
	return fallback


static func _cdict(m: Dictionary, key: String) -> Dictionary:
	if not m.has(key):
		return {}
	var v: Variant = m[key]
	return v as Dictionary if v is Dictionary else {}


static func _carr(m: Dictionary, key: String) -> Array:
	if not m.has(key):
		return []
	var v: Variant = m[key]
	return v as Array if v is Array else []


static func _sfloat(scr: Script, prop: String, fallback: float = 0.0) -> float:
	if scr == null:
		return fallback
	var m: Dictionary = _cmap(scr)
	if m.has(prop):
		var cv: Variant = m[prop]
		if cv is float or cv is int:
			return float(cv)
	var v: Variant = scr.get(prop)
	if v is float or v is int:
		return float(v)
	return fallback


static func _sarr_float(scr: Script, prop: String, idx: int, fallback: float = 0.0) -> float:
	if scr == null or idx < 0:
		return fallback
	var m: Dictionary = _cmap(scr)
	var arr: Variant = m.get(prop, null)
	if arr == null:
		arr = scr.get(prop)
	if arr is Array or arr is PackedFloat32Array or arr is PackedFloat64Array or arr is PackedInt32Array:
		if idx < arr.size():
			return float(arr[idx])
	elif arr is Dictionary:
		if (arr as Dictionary).has(idx):
			return float((arr as Dictionary)[idx])
	return fallback


static func _has_script_method(scr: Script, method_name: String) -> bool:
	if scr == null:
		return false
	for minfo: Dictionary in scr.get_script_method_list():
		if str(minfo.get("name", "")) == method_name:
			return true
	return false


static func _call_f(scr: Script, method: StringName, args: Array = [], fallback: float = 0.0) -> float:
	if scr == null or not _has_script_method(scr, String(method)):
		return fallback
	var res: Variant = scr.callv(method, args)
	if res is float or res is int:
		return float(res)
	return fallback


static func _fmt_num(val: float, max_dec: int = 1) -> String:
	if absf(val - roundf(val)) < 0.005:
		return str(roundi(val))
	var s: String = String.num(val, max_dec)
	while s.contains(".") and (s.ends_with("0") or s.ends_with(".")):
		s = s.left(s.length() - 1)
	return s


static func _load_file_texture(abs_path: String) -> Texture2D:
	if abs_path.is_empty() or not FileAccess.file_exists(abs_path):
		return null
	var img: Image = Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		return null
	var texture := ImageTexture.create_from_image(img)
	texture.resource_name = abs_path.get_file()
	return texture


static func _load_vanilla_card(sidebar_scr: Script, tool_id: int, faction_idx: int, kind_id: int) -> Texture2D:
	if sidebar_scr == null:
		return null
	if tool_id >= 0 and _has_script_method(sidebar_scr, "card_path"):
		for f_try: int in [faction_idx, -1, 1, 0]:
			var p_var: Variant = sidebar_scr.call(&"card_path", tool_id, f_try)
			var p: String = str(p_var) if p_var != null else ""
			if not p.is_empty() and ResourceLoader.exists(p):
				var tex: Variant = load(p)
				if tex is Texture2D:
					return tex as Texture2D
	var sm: Dictionary = _cmap(sidebar_scr)
	var hull_tex: Dictionary = _cdict(sm, "HULL_TEXTURES")
	if kind_id >= 0 and hull_tex.has(kind_id):
		var hp: String = str(hull_tex[kind_id])
		if ResourceLoader.exists(hp):
			var tex2: Variant = load(hp)
			if tex2 is Texture2D:
				return tex2 as Texture2D
	var unit_tex: Dictionary = _cdict(sm, "UNIT_TEXTURES")
	if tool_id >= 0 and unit_tex.has(tool_id):
		var up: String = str(unit_tex[tool_id])
		if ResourceLoader.exists(up):
			var tex3: Variant = load(up)
			if tex3 is Texture2D:
				return tex3 as Texture2D
	return null


static func _read_live_hp(veh_scr: Script, bmpt_scr: Script, kind_id: int, is_bmpt: bool) -> float:
	if is_bmpt and bmpt_scr != null:
		var tmp_b: Node = bmpt_scr.new() as Node
		if tmp_b != null:
			var hp_b: float = float(tmp_b.call(&"max_hp")) if tmp_b.has_method(&"max_hp") else 340.0
			tmp_b.free()
			return hp_b
	if veh_scr != null and kind_id >= 0:
		var tmp_v: Node = veh_scr.new() as Node
		if tmp_v != null:
			tmp_v.set("kind", kind_id)
			var hp_v: float = float(tmp_v.call(&"max_hp")) if tmp_v.has_method(&"max_hp") else 0.0
			tmp_v.free()
			if hp_v > 0.0:
				return hp_v
		var vm: Dictionary = _cmap(veh_scr)
		var base_hp: float = _cfloat(vm, "MAX_HP", 300.0)
		var scale_hp: float = _sarr_float(veh_scr, "HP_SCALE", kind_id, 1.0)
		return base_hp * scale_hp
	return 100.0


static func _read_launcher_reach(scr: Script, veh_scr: Script, kind_id: int, fallback_min: float, fallback_max: float, china_type: String = "") -> Vector2:
	if scr == null:
		return Vector2(fallback_min, fallback_max)
	var inst: Node = scr.new() as Node
	if inst == null:
		return Vector2(fallback_min, fallback_max)
	var tmp_v: Node = null
	if veh_scr != null and kind_id >= 0:
		tmp_v = veh_scr.new() as Node
		if tmp_v != null:
			tmp_v.set("kind", kind_id)
			if not china_type.is_empty():
				tmp_v.set_meta("china_type", china_type)
			inst.set("veh", tmp_v)
	var rmin: float = float(inst.call(&"reach_min")) if inst.has_method(&"reach_min") else fallback_min
	var rmax: float = float(inst.call(&"reach_max")) if inst.has_method(&"reach_max") else fallback_max
	inst.free()
	if tmp_v != null:
		tmp_v.free()
	return Vector2(rmin, rmax)


# Detached context gives CommandLayer the supply system it expects in an RTS match.
class RecruitmentContext extends Node:
	var supply: Node
	var campaign: Node
	var survival: Node


static func _query_supply_prices(
		supply_scr: Script,
		game_scr: Script,
		cmd_scr: Script,
		cn_catalog: Dictionary,
		cn_card_tools: Dictionary,
		tool_ids: Dictionary,
		query_tools: Array[int]) -> Dictionary:
	# Queries live SupplyNet.unit_price(team, tool) for BLUE, RED, REBEL, and CHINA
	# with 0 production facilities (no factory discount) and restores all engine state immediately.
	var result: Dictionary = {"blue": {}, "red": {}, "rebel": {}, "china": {}, "recruitable": {}, "ok": false}
	if supply_scr == null or game_scr == null:
		return result
	var snet: Node = supply_scr.new() as Node
	if snet == null or not snet.has_method(&"unit_price"):
		if snet != null:
			snet.free()
		return result

	var command := cmd_scr.new() as Node
	var context := RecruitmentContext.new()
	context.supply = snet
	command.set("game", context)

	# Save current Game.factions & China metas so querying has zero side effects.
	var has_tf: bool = false
	var saved_tf: Variant = null
	var tf_var: Variant = game_scr.get("factions")
	if tf_var is Array or tf_var is PackedInt32Array:
		has_tf = true
		saved_tf = tf_var.duplicate()
	var had_cn_teams: bool = Engine.has_meta("community_china_teams")
	var had_cn_quotes: bool = Engine.has_meta("community_catalog_prices")
	var saved_cn_teams: Variant = Engine.get_meta("community_china_teams") if had_cn_teams else null
	var saved_cn_quotes: Variant = Engine.get_meta("community_catalog_prices") if had_cn_quotes else null

	# Prepare China exact quotes map for virtual query team 7.
	var cn_exact: Dictionary = {}
	for tname_v: Variant in cn_card_tools.keys():
		var tname: String = str(tname_v)
		if tool_ids.has(tname):
			var slot: int = int(tool_ids[tname])
			var ckey: String = str(cn_card_tools[tname])
			if cn_catalog.has(ckey):
				var item: Dictionary = cn_catalog[ckey] as Dictionary
				if item.has("price"):
					cn_exact[slot] = float(item["price"])

	# Map faction query -> [faction_code, is_china]
	var faction_plan: Array[Array] = [
		["blue", 0, false],
		["red", 1, false],
		["rebel", 2, false],
		["china", 1, true],
	]
	for plan: Array in faction_plan:
		var fkey: String = str(plan[0])
		var fcode: int = int(plan[1])
		var as_cn: bool = bool(plan[2])
		var team_idx: int = 0
		if has_tf:
			var arr: Array = []
			for i: int in range(8):
				arr.append(fcode)
			if saved_tf is PackedInt32Array:
				game_scr.set("factions", PackedInt32Array(arr))
			else:
				game_scr.set("factions", arr)
		else:
			team_idx = fcode
		if as_cn:
			Engine.set_meta("community_china_teams", PackedByteArray([team_idx]))
			Engine.set_meta("community_catalog_prices", {team_idx: cn_exact})
		else:
			Engine.set_meta("community_china_teams", PackedByteArray())
			Engine.set_meta("community_catalog_prices", {})
		var fmap: Dictionary = {}
		var available := {}
		command.set("team", team_idx)
		for tid: int in query_tools:
			if command.call("tool_available", tid):
				available[tid] = true
			var p: float = float(snet.call(&"unit_price", team_idx, tid))
			fmap[tid] = p
		result[fkey] = fmap
		result.recruitable[fkey] = available

	# Restore exact prior state
	if has_tf:
		game_scr.set("factions", saved_tf)
	if had_cn_teams:
		Engine.set_meta("community_china_teams", saved_cn_teams)
	elif Engine.has_meta("community_china_teams"):
		Engine.remove_meta("community_china_teams")
	if had_cn_quotes:
		Engine.set_meta("community_catalog_prices", saved_cn_quotes)
	elif Engine.has_meta("community_catalog_prices"):
		Engine.remove_meta("community_catalog_prices")

	command.free()
	context.free()
	snet.free()
	result["ok"] = true
	return result


static func collect(lobby_preview: bool = false) -> Dictionary:
	var zh: bool = is_zh()
	var game_dir: String = OS.get_executable_path().get_base_dir()
	var mods_dir: String = game_dir.path_join("mods")

	# Load live engine scripts (already overlaid by direct_range weapon_balance and defilade_lan native_overlay).
	var stamp_scr: Script = _load_script("res://scripts/core/build_stamp.gd")
	var game_scr: Script = _load_script("res://scripts/core/game.gd")
	var veh_scr: Script = _load_script("res://scripts/vehicles/vehicle.gd")
	var cmd_scr: Script = _load_script("res://scripts/ui/command.gd")
	var sidebar_scr: Script = _load_script("res://scripts/ui/rts_sidebar.gd")
	var supply_scr: Script = _load_script("res://scripts/logistics/supply_net.gd")
	var rtss_scr: Script = _load_script("res://scripts/core/rts_settings.gd")
	var inf_scr: Script = _load_global_class("InfantryMode")
	var sb_scr: Script = _load_global_class("SkirmishBalance")
	var reach_scr: Script = _load_global_class("IndirectReach")
	# A menu backdrop is not an RTS match. Quote the standard lobby rules
	# during this synchronous read and restore the native state before returning.
	var saved_skirmish: bool = bool(sb_scr.get("on")) if sb_scr != null else false
	if lobby_preview and sb_scr != null:
		sb_scr.set("on", bool(sb_scr.get("allowed")))
	var saved_reach: float = float(reach_scr.get("k")) if reach_scr != null else 1.0
	if lobby_preview and reach_scr != null:
		reach_scr.call(&"skirmish_on", true)
	var ammo_scr: Script = _load_script("res://scripts/vehicles/hull_ammo.gd")
	var bay_scr: Script = _load_script("res://scripts/vehicles/troop_bay.gd")
	var apc_scr: Script = _load_script("res://scripts/vehicles/apc_guns.gd")
	var mrap_scr: Script = _load_script("res://scripts/vehicles/mrap_hull.gd")
	var bmp_scr: Script = _load_script("res://scripts/vehicles/bmp3_guns.gd")
	var sam_scr: Script = _load_script("res://scripts/vehicles/sam_hull.gd")
	var flak_scr: Script = _load_script("res://scripts/vehicles/flak_guns.gd")
	var heli_scr: Script = _load_script("res://scripts/vehicles/helicopter.gd")
	var af_scr: Script = _load_script("res://scripts/vehicles/heli_airframe.gd")
	var door_scr: Script = _load_script("res://scripts/vehicles/door_gun.gd")
	var grad_scr: Script = _load_script("res://scripts/vehicles/grad_launcher.gd")
	var tos_scr: Script = _load_script("res://scripts/vehicles/tos_launcher.gd")
	var heavy_scr: Script = _load_script("res://scripts/vehicles/heavy_artillery_launcher.gd")
	var howi_scr: Script = _load_script("res://scripts/vehicles/howitzer_launcher.gd")
	var bm13_scr: Script = _load_script("res://scripts/vehicles/bm13_launcher.gd")
	var scud_scr: Script = _load_script("res://scripts/vehicles/scud_launcher.gd")
	var smiss_scr: Script = _load_script("res://scripts/weapons/scud_missile.gd")
	var zu_scr: Script = _load_script("res://scripts/vehicles/zu_mount.gd")
	var era_scr: Script = _load_script("res://scripts/vehicles/reactive_armour.gd")
	var smoke_scr: Script = _load_script("res://scripts/vehicles/smoke_dischargers.gd")

	# Load sibling community mod scripts.
	var lan_scr: Script = _load_script(mods_dir.path_join("defilade_lan/main.gd"))
	var cn_veh_scr: Script = _load_script(mods_dir.path_join("china_armor_preview/china_vehicle.gd"))
	var cn_main_scr: Script = _load_script(mods_dir.path_join("china_armor_preview/main.gd"))
	var cn_howi_scr: Script = _load_script(mods_dir.path_join("china_armor_preview/tracked_howitzer.gd"))
	var bmpt_scr: Script = _load_script(mods_dir.path_join("russian_armor/bmpt.gd"))
	var support_scr: Script = _load_script(mods_dir.path_join("russian_armor/support_vehicle.gd"))
	var aa_scr: Script = _load_script(mods_dir.path_join("aa_scud_intercept/main.gd"))

	var stamp_m: Dictionary = _cmap(stamp_scr)
	var lan_m: Dictionary = _cmap(lan_scr)
	var veh_m: Dictionary = _cmap(veh_scr)
	var cmd_m: Dictionary = _cmap(cmd_scr)
	var inf_m: Dictionary = _cmap(inf_scr)
	var ammo_m: Dictionary = _cmap(ammo_scr)
	var bay_m: Dictionary = _cmap(bay_scr)
	var apc_m: Dictionary = _cmap(apc_scr)
	var mrap_m: Dictionary = _cmap(mrap_scr)
	var bmp_m: Dictionary = _cmap(bmp_scr)
	var sam_m: Dictionary = _cmap(sam_scr)
	var flak_m: Dictionary = _cmap(flak_scr)
	var heli_m: Dictionary = _cmap(heli_scr)
	var af_m: Dictionary = _cmap(af_scr)
	var door_m: Dictionary = _cmap(door_scr)
	var grad_m: Dictionary = _cmap(grad_scr)
	var tos_m: Dictionary = _cmap(tos_scr)
	var heavy_m: Dictionary = _cmap(heavy_scr)
	var howi_m: Dictionary = _cmap(howi_scr)
	var bm13_m: Dictionary = _cmap(bm13_scr)
	var scud_m: Dictionary = _cmap(scud_scr)
	var smiss_m: Dictionary = _cmap(smiss_scr)
	var zu_m: Dictionary = _cmap(zu_scr)
	var era_m: Dictionary = _cmap(era_scr)
	var smoke_m: Dictionary = _cmap(smoke_scr)
	var cn_veh_m: Dictionary = _cmap(cn_veh_scr)
	var cn_main_m: Dictionary = _cmap(cn_main_scr)
	var cn_howi_m: Dictionary = _cmap(cn_howi_scr)
	var bmpt_m: Dictionary = _cmap(bmpt_scr)
	var aa_m: Dictionary = _cmap(aa_scr)

	var kinds: Dictionary = _cdict(veh_m, "Kind")
	var tools: Dictionary = _cdict(cmd_m, "Tool")
	var tool_costs: Array = _carr(cmd_m, "TOOL_COST")
	var cn_catalog: Dictionary = _cdict(cn_veh_m, "CATALOG")
	var cn_titles: Dictionary = _cdict(cn_main_m, "TITLES")
	var cn_card_tools: Dictionary = _cdict(cn_main_m, "CARD_TOOLS")

	var game_ver: String = "%s (%s)" % [str(stamp_m.get("VERSION", "?")), str(stamp_m.get("STAMP", "?"))]
	var bundle_ver: String = str(lan_m.get("BUNDLE_VERSION", "1.0.0-EA.3.8"))
	var armour_k: float = _cfloat(inf_m, "ARMOUR_K", 2.0)
	var skirmish_on: bool = true
	if sb_scr != null and _has_script_method(sb_scr, "economy_on"):
		skirmish_on = bool(sb_scr.call(&"economy_on"))

	# Live SupplyNet pricing query across all 4 factions (BLUE, RED, REBEL, CHINA)!
	var query_tools: Array[int] = []
	for tname: String in ["LEOPARD", "BRADLEY", "STRYKER", "APC", "MAXXPRO", "SAM", "ARTILLERY", "HIND", "BLACKHAWK",
			"TANK", "T90", "T72", "BMP", "BTR", "KOZAK", "GRAD", "TOS", "TECHNICAL", "JEEP", "UGV", "BM13", "SCUD", "TRUCK","AMMO_TRUCK","RADAR","BRIDGE_TANK","EXCAVATOR",
			"RIFLEMAN","GUNNER","MEDIC","MARKSMAN","DRONE","ROCKET","ENGINEER","MORTAR","ATGM","MANPADS","RECON","MEDEVAC"] + tools.keys().filter(func(t):return str(t).begins_with("SQ_")):
		if tools.has(tname):
			var tid: int = int(tools[tname])
			if not (tid in query_tools):
				query_tools.append(tid)
	var live_prices: Dictionary = _query_supply_prices(supply_scr, game_scr, cmd_scr, cn_catalog, cn_card_tools, tools, query_tools)

	# Global live weapon & defense parameters from vehicle.gd
	var face_front: float = _cfloat(veh_m, "FACE_FRONT", 0.55)
	var face_side: float = _cfloat(veh_m, "FACE_SIDE", 1.0)
	var face_rear: float = _cfloat(veh_m, "FACE_REAR", 1.65)
	var ric_fatigue: float = _cfloat(veh_m, "RICOCHET_FATIGUE", 0.8)
	var coax_range: float = _cfloat(veh_m, "COAX_RANGE", 87.5)
	var mg_range: float = _cfloat(veh_m, "MG_RANGE", 77.5)
	var mg_dmg: float = _cfloat(veh_m, "MG_DAMAGE", 21.0)
	var tech_mg_range: float = _cfloat(veh_m, "TECH_MG_RANGE", 97.5)
	var tech_mg_dmg: float = _cfloat(veh_m, "TECH_MG_DAMAGE", 27.0)
	var tech_aa_range: float = _cfloat(veh_m, "TECH_AA_RANGE", 140.0) * (1.10 if ZuMount.enabled else 1.0)
	var tank_main_reach: float = _cfloat(veh_m, "GUN_RANGE", 131.25)
	var tank_vs_hull: float = _cfloat(veh_m, "HULL_RANGE", 200.0)
	if veh_scr != null:
		var tmp_t: Node = veh_scr.new() as Node
		if tmp_t != null:
			tmp_t.set("kind", int(kinds.get("LEOPARD", 7)))
			if tmp_t.has_method(&"hull_reach"):
				tank_vs_hull = float(tmp_t.call(&"hull_reach"))
			tmp_t.free()
	var tow_reach: float = _call_f(veh_scr, &"tow_reach", [], _cfloat(veh_m, "TOW_REACH", 202.5))
	var tow_armour: float = _cfloat(veh_m, "TOW_ARMOUR", 200.0)
	var tow_reload: float = _cfloat(veh_m, "TOW_RELOAD", 32.0)
	var ifv_range: float = _cfloat(veh_m, "IFV_RANGE", 120.0)
	var ifv_mag: int = _cint(veh_m, "IFV_MAG", 30)
	var ifv_burst: Array = _carr(veh_m, "IFV_BURST")
	var ifv_rate: float = _cfloat(veh_m, "IFV_RATE", 0.2262)
	var ifv_reload: float = _cfloat(veh_m, "IFV_RELOAD", 8.0)
	var tank_reload_stock: float = _cfloat(veh_m, "RELOAD", 8.0)
	var tank_dmg: float = _cfloat(veh_m, "SHELL_DAMAGE", 238.0)
	var era_blocks: Dictionary = _cdict(era_m, "BLOCKS")
	var era_generic: Array = _carr(era_m, "GENERIC")
	var smoke_cap: int = _cint(smoke_m, "CHARGES", _cint(smoke_m, "SALVOS", 2))

	var ammo_shells: Dictionary = _cdict(ammo_m, "SHELLS")
	var ammo_belts: Dictionary = _cdict(ammo_m, "BELTS")
	var ammo_missiles: Dictionary = _cdict(ammo_m, "MISSILES")
	var ammo_cost: Dictionary = _cdict(ammo_m, "COST")
	var ammo_time: Dictionary = _cdict(ammo_m, "TIME")

	var bay_cap: int = _cint(bay_m, "CAPACITY", 10)
	var bay_hind: int = _cint(bay_m, "HIND_CAPACITY", 12)
	var bay_seats: Dictionary = _cdict(bay_m, "SEATS")
	var mrap_seats: Dictionary = _cdict(mrap_m, "SEATS")
	var mrap_guns: Dictionary = _cdict(mrap_m, "GUN")
	var apc_specs: Dictionary = _cdict(apc_m, "SPEC")
	var apc_pkt_reach: float = _cfloat(apc_m, "PKT_REACH", 72.5)
	var apc_pkt_belt: int = _cint(apc_m, "PKT_BELT", 250)
	var apc_pkt_belts: int = _cint(apc_m, "PKT_BELTS", 8)
	var bmp_main_reach: float = _cfloat(bmp_m, "MAIN_REACH", 156.25)
	var bmp_main_reload: float = _cfloat(bmp_m, "MAIN_RELOAD", 7.5)
	var bmp_pkt_reach: float = _cfloat(bmp_m, "PKT_REACH", 72.5)

	var sam_specs: Dictionary = _cdict(sam_m, "SPEC")
	var gepard_spec: Dictionary = sam_specs.get("gepard", {}) as Dictionary
	var kub_spec: Dictionary = sam_specs.get("kub", {}) as Dictionary
	var flak_ground_reach: float = _cfloat(flak_m, "GROUND_REACH", 150.0)

	# Anti-SCUD live intercept values from mods/aa_scud_intercept/main.gd
	var aa_sam_range: float = _cfloat(aa_m, "SAM_RANGE", 360.0)
	var aa_sam_hit: float = _cfloat(aa_m, "SAM_HIT_CHANCE", 0.50)
	var aa_sam_shots: int = _cint(aa_m, "SAM_MAX_SHOTS_PER_SCUD", 1)
	var aa_flak_range: float = _cfloat(aa_m, "FLAK_RANGE", 240.0)
	var aa_flak_hit: float = _cfloat(aa_m, "FLAK_HIT_CHANCE", 0.35)
	var aa_flak_shots: int = _cint(aa_m, "FLAK_MAX_SHOTS_PER_SCUD", 1)
	var aa_flak_cost: int = _cint(aa_m, "FLAK_ROUNDS_COST", 24)

	# Live indirect fire ranges directly from launcher instances (captures weapon_balance splices!)
	var grad_r: Vector2 = _read_launcher_reach(grad_scr, veh_scr, int(kinds.get("GRAD", 3)), _cfloat(grad_m, "MIN_RANGE", 45.0), 220.0)
	var grad_min: float = grad_r.x
	var grad_max: float = grad_r.y
	var grad_rounds: int = _cint(grad_m, "ROUNDS", 30)
	var grad_cadence: float = _cfloat(grad_m, "CADENCE", 0.5)
	var grad_rearm_t: float = _cfloat(grad_m, "REARM_TIME", 30.0)
	var grad_rearm_c: float = _cfloat(grad_m, "REARM_CRATES", 6.0)
	var grad_sheaf_min: float = _cfloat(grad_m, "GRAD_SHEAF_MIN", 33.0)

	var tos_r: Vector2 = _read_launcher_reach(tos_scr, veh_scr, int(kinds.get("TOS", 18)), grad_min * _cfloat(tos_m, "MIN_K", 1.12), grad_max * _cfloat(tos_m, "REACH_K", 0.65))
	var tos_min: float = tos_r.x
	var tos_max: float = tos_r.y
	var tos_rounds: int = _cint(tos_m, "TOS_ROUNDS", 24)
	var tos_cadence: float = _cfloat(tos_m, "TOS_CADENCE", 0.32)
	var tos_rearm_t: float = _cfloat(tos_m, "TOS_REARM_TIME", 45.0)
	var tos_rearm_c: float = _cfloat(tos_m, "TOS_REARM_CRATES", 10.0)

	var bm13_r: Vector2 = _read_launcher_reach(bm13_scr, veh_scr, int(kinds.get("BM13", 28)), grad_min * _cfloat(bm13_m, "BM_MIN_K", 0.85), grad_max * _cfloat(bm13_m, "BM_REACH_K", 0.8))
	var bm13_min: float = bm13_r.x
	var bm13_max: float = bm13_r.y
	var bm13_rounds: int = _cint(bm13_m, "BM_ROUNDS", 7)
	var bm13_cadence: float = _cfloat(bm13_m, "BM_CADENCE", 0.45)
	var bm13_rearm_t: float = _cfloat(bm13_m, "BM_REARM_TIME", 12.0)
	var bm13_rearm_c: float = _cfloat(bm13_m, "BM_REARM_CRATES", 2.0)

	var arty_r: Vector2 = _read_launcher_reach(heavy_scr, veh_scr, int(kinds.get("ARTILLERY", 5)), _cfloat(heavy_m, "HEAVY_MIN_RANGE", 72.0), _cfloat(heavy_m, "HEAVY_MAX_RANGE", 260.0))
	var arty_min: float = arty_r.x
	var arty_max: float = arty_r.y
	var m119_rounds: int = _cint(howi_m, "M119_ROUNDS", 12)
	var m119_reload: float = _cfloat(howi_m, "M119_RELOAD", 11.0)
	var m119_cal: float = _cfloat(howi_m, "M119_CALIBRE", 0.72)
	var heavy_rearm_t: float = _cfloat(heavy_m, "REARM_TIME_HEAVY", 58.0)
	var heavy_rearm_c: float = _cfloat(heavy_m, "REARM_CRATES_HEAVY", 10.0)
	var heavy_sheaf_min: float = _cfloat(heavy_m, "HEAVY_SHEAF_MIN", 48.0)

	var plz_mission: int = _cint(cn_howi_m, "MISSION_LIMIT", 3)
	var plz_rounds: int = 24
	var plz_gap: float = _cfloat(cn_howi_m, "RELOAD_SECONDS", 9.0)
	var plz_aim: float = _cfloat(cn_howi_m, "AIM_SECONDS", 12.0)
	var plz_sheaf: float = 36.0
	var plz_max: float = arty_max
	if cn_howi_scr != null:
		var tmp_plz: Node = cn_howi_scr.new() as Node
		if tmp_plz != null:
			plz_rounds = int(tmp_plz.call(&"full_rounds"))
			plz_gap = float(tmp_plz.call(&"round_gap"))
			plz_sheaf = float(tmp_plz.call(&"min_sheaf"))
			plz_max = float(tmp_plz.call(&"reach_max"))
			tmp_plz.free()

	var scud_blast: float = _cfloat(smiss_m, "BLAST", 40.0)
	var scud_r: Vector2 = _read_launcher_reach(scud_scr, veh_scr, int(kinds.get("SCUD", 26)), _cfloat(scud_m, "SCUD_LEAST", scud_blast + 12.0), arty_max * 0.7)
	var scud_min: float = scud_r.x
	var scud_max: float = scud_r.y
	var df11_max: float = _read_launcher_reach(scud_scr, veh_scr, int(kinds.get("SCUD", 26)), scud_min, scud_max, "scud").y
	var scud_rearm_t: float = _sfloat(scud_scr, "REARM_TIME_SCUD", 120.0)
	var scud_rearm_c: float = _sfloat(scud_scr, "REARM_CRATES_SCUD", 20.0)
	var scud_prep: float = _cfloat(scud_m, "JACK_TIME", 5.5) + _cfloat(scud_m, "ERECT_TIME", 26.0) + _cfloat(scud_m, "HOLD_TIME", 8.0) + _cfloat(scud_m, "LAUNCH_TIME", 4.5)

	# Helicopter live specs directly from helicopter.gd + heli_airframe.gd SPEC
	var af_specs: Dictionary = _cdict(af_m, "SPEC")
	var apache_spec: Dictionary = af_specs.get(int(kinds.get("APACHE", 15)), {}) as Dictionary
	var bh_spec: Dictionary = af_specs.get(int(kinds.get("BLACKHAWK", 16)), {}) as Dictionary
	var door_range: float = _cfloat(door_m, "RANGE", 88.0)
	var door_rate: float = _cfloat(door_m, "RATE", 0.056)
	var door_belt: int = _cint(door_m, "BELT", 900)
	var hind_cannon_r: float = _cfloat(heli_m, "CANNON_RANGE", 96.0)
	var hind_cannon_dmg: float = _cfloat(heli_m, "CANNON_ARMOUR", 30.0)
	var hind_cannon_rate: float = _cfloat(heli_m, "CANNON_RATE", 0.24)
	var hind_rocket_r: float = _cfloat(heli_m, "ROCKET_MAX", 145.0)
	var hind_rockets: int = _cint(heli_m, "ROCKETS", 16)
	var hind_top_spd: float = _cfloat(heli_m, "TOP_SPEED", 24.0)
	var apache_cannon_r: float = float(apache_spec.get("cannon_range", 125.0))
	var apache_cannon_dmg: float = float(apache_spec.get("cannon_armour", 22.0))
	var apache_cannon_rate: float = float(apache_spec.get("cannon_rate", 0.096))
	var apache_rocket_r: float = float(apache_spec.get("rocket_max", 160.0))
	var apache_rockets: int = int(apache_spec.get("rockets", 38))
	var apache_missiles: int = int(apache_spec.get("hellfires", 8))
	var apache_top_spd: float = float(apache_spec.get("top_speed", 23.0))
	var bh_top_spd: float = float(bh_spec.get("top_speed", 23.0))
	var bh_cap: int = int(bh_spec.get("capacity", 12))
	var hellfire_r: float = _cfloat(heli_m, "HF_MAX", 235.0)
	var hind_missiles: int = 4  # v2.81 weapon_balance adds 4 ATGMs to Mi-24 Hind

	# BMPT live constants from mods/russian_armor/bmpt.gd
	var bmpt_mag: int = _cint(bmpt_m, "CANNON_MAGAZINE", 60)
	var bmpt_bmin: int = _cint(bmpt_m, "CANNON_BURST_MIN", 12)
	var bmpt_bmax: int = _cint(bmpt_m, "CANNON_BURST_MAX", 18)
	var bmpt_rfac: float = _cfloat(bmpt_m, "CANNON_RELOAD_FACTOR", 0.75)
	var bmpt_interval: float = ifv_rate * _cfloat(bmpt_m, "CANNON_INTERVAL_FACTOR", 0.85)
	var bmpt_volley: int = _cint(bmpt_m, "ATGM_VOLLEY", 2)
	var bmpt_atgm: int = _cint(bmpt_m, "ATGM_STOCK", 4)
	var bmpt_gstock: int = _cint(bmpt_m, "GRENADE_STOCK", 60)
	var bmpt_gmin: float = _cfloat(bmpt_m, "GRENADE_MIN_RANGE", 12.0)
	var bmpt_gmax: float = _cfloat(bmpt_m, "GRENADE_MAX_RANGE", 65.0)
	if bmpt_scr != null:
		var bmpt: Node = bmpt_scr.new() as Node
		bmpt_gmax = float(bmpt.call(&"grenade_range"))
		bmpt.free()
	var himars_max: float = grad_max
	if support_scr != null:
		var himars: Node = support_scr.new() as Node
		himars_max = float(himars.call(&"himars_reach"))
		himars.free()
	var bmpt_gpairs: int = _cint(bmpt_m, "GRENADE_PAIRS", 3)
	var bmpt_gpap: float = _cfloat(bmpt_m, "GRENADE_PAIR_GAP", 0.23)
	var bmpt_gbgap: float = _cfloat(bmpt_m, "GRENADE_BURST_GAP", 1.35)

	# APS constants from mods/china_armor_preview/main.gd
	var aps_cap: int = _cint(cn_main_m, "APS_CAPACITY", 4)
	var aps_range: float = _cfloat(cn_main_m, "APS_RANGE", 18.0)

	# Preload China & BMPT card textures
	var mod_icons: Dictionary = {}
	for key: String in ["himars","pantsir","d30","t64"]:
		mod_icons[key] = _load_file_texture(mods_dir.path_join("russian_armor/%s-card.png" % key))
	mod_icons["bmpt"] = _load_file_texture(mods_dir.path_join("russian_armor/bmpt-card.png"))
	for cn_key: Variant in cn_catalog.keys():
		var ks: String = str(cn_key)
		mod_icons[ks] = _load_file_texture(mods_dir.path_join("china_armor_preview/assets/cards/%s.png" % ks))

	var roster_specs: Array[Dictionary] = [
		# --- BLUE (乌军 9) ---
		{"id":"blue_t64","faction":"blue","fidx":0,"role":"mbt","kind":"T72","tool":"T72","zh":"T-64 主战坦克","en":"T-64 MBT"},
		{"id": "blue_leopard", "faction": "blue", "fidx": 0, "role": "mbt", "kind": "LEOPARD", "tool": "LEOPARD", "zh": "豹式主战坦克", "en": "Leopard MBT"},
		{"id": "blue_bradley", "faction": "blue", "fidx": 0, "role": "ifv", "kind": "BRADLEY", "tool": "BRADLEY", "zh": "布雷德利步战车", "en": "M2 Bradley IFV"},
		{"id": "blue_stryker", "faction": "blue", "fidx": 0, "role": "ifv", "kind": "STRYKER", "tool": "STRYKER", "zh": "斯特赖克装甲车", "en": "Stryker ICV"},
		{"id": "blue_apc", "faction": "blue", "fidx": 0, "role": "ifv", "kind": "APC", "tool": "APC", "zh": "M113 装甲运兵车", "en": "M113 APC"},
		{"id": "blue_maxxpro", "faction": "blue", "fidx": 0, "role": "light", "kind": "MAXXPRO", "tool": "MAXXPRO", "zh": "MaxxPro 防雷车", "en": "MaxxPro MRAP"},
		{"id": "blue_gepard", "faction": "blue", "fidx": 0, "role": "aa", "kind": "SAM", "tool": "SAM", "zh": "猎豹自行高炮", "en": "Gepard SPAAG", "sam_variant": "gepard"},
		{"id":"blue_himars","faction":"blue","fidx":0,"role":"artillery","kind":"GRAD","tool":"GRAD","zh":"M142 海马斯","en":"M142 HIMARS"},
		{"id": "blue_m119", "faction": "blue", "fidx": 0, "role": "artillery", "kind": "ARTILLERY", "tool": "ARTILLERY", "zh": "M119 牵引榴弹炮", "en": "M119 Howitzer", "arty_variant": "m119"},
		{"id": "blue_apache", "faction": "blue", "fidx": 0, "role": "heli", "kind": "APACHE", "tool": "HIND", "zh": "AH-64 阿帕奇", "en": "AH-64 Apache"},
		{"id": "blue_blackhawk", "faction": "blue", "fidx": 0, "role": "heli", "kind": "BLACKHAWK", "tool": "BLACKHAWK", "zh": "UH-60 黑鹰", "en": "UH-60 Black Hawk"},

		# --- RED (俄军 10) ---
		{"id": "red_t90", "faction": "red", "fidx": 1, "role": "mbt", "kind": "T90", "tool": "T90", "zh": "T-90 主战坦克", "en": "T-90 MBT"},
		{"id": "red_bmpt", "faction": "red", "fidx": 1, "role": "ifv", "kind": "BRADLEY", "tool": "BRADLEY", "zh": "BMPT 终结者", "en": "BMPT Terminator", "is_bmpt": true},
		{"id": "red_bmp3", "faction": "red", "fidx": 1, "role": "ifv", "kind": "BMP", "tool": "BMP", "zh": "BMP-3 步战车", "en": "BMP-3 IFV"},
		{"id": "red_btr80", "faction": "red", "fidx": 1, "role": "ifv", "kind": "BTR", "tool": "BTR", "zh": "BTR-80 装甲车", "en": "BTR-80 APC"},
		{"id": "red_mtlb", "faction": "red", "fidx": 1, "role": "ifv", "kind": "MTLB", "tool": "APC", "zh": "MT-LB 装甲车", "en": "MT-LB APC"},
		{"id": "red_kozak", "faction": "red", "fidx": 1, "role": "light", "kind": "KOZAK", "tool": "KOZAK", "zh": "哥萨克-5 装甲车", "en": "Kozak-5 MRAP"},
		{"id":"red_d30","faction":"red","fidx":1,"role":"artillery","kind":"ARTILLERY","tool":"ARTILLERY","zh":"D-30 牵引榴弹炮","en":"D-30 Towed Howitzer","arty_variant":"m119"},
		{"id":"red_pantsir","faction":"red","fidx":1,"role":"aa","kind":"SAM","tool":"LEOPARD","zh":"铠甲-S1 弹炮防空车","en":"Pantsir-S1","sam_variant":"kub"},
		{"id": "red_kub", "faction": "red", "fidx": 1, "role": "aa", "kind": "SAM", "tool": "SAM", "zh": "立方体防空导弹车", "en": "2K12 Kub SAM", "sam_variant": "kub"},
		{"id": "red_grad", "faction": "red", "fidx": 1, "role": "artillery", "kind": "GRAD", "tool": "GRAD", "zh": "BM-21 冰雹火箭炮", "en": "BM-21 Grad MLRS"},
		{"id": "red_tos", "faction": "red", "fidx": 1, "role": "artillery", "kind": "TOS", "tool": "TOS", "zh": "TOS-1A 喷火坦克", "en": "TOS-1A Solntsepyok"},
		{"id": "red_hind", "faction": "red", "fidx": 1, "role": "heli", "kind": "HIND", "tool": "HIND", "zh": "Mi-24 雌鹿武直", "en": "Mi-24 Hind"},

		# --- REBEL (叛军 6) ---
		{"id": "rebel_t72", "faction": "rebel", "fidx": 2, "role": "mbt", "kind": "T72", "tool": "T72", "zh": "T-72 主战坦克", "en": "T-72 MBT"},
		{"id": "rebel_tech", "faction": "rebel", "fidx": 2, "role": "light", "kind": "TECHNICAL", "tool": "TECHNICAL", "zh": "ZU-23 武装皮卡", "en": "ZU-23 Technical"},
		{"id": "rebel_jeep", "faction": "rebel", "fidx": 2, "role": "light", "kind": "JEEP", "tool": "JEEP", "zh": "武装吉普", "en": "Armed Jeep"},
		{"id": "rebel_ugv", "faction": "rebel", "fidx": 2, "role": "light", "kind": "UGV", "tool": "UGV", "zh": "无人作战车 UGV", "en": "Combat UGV"},
		{"id": "rebel_bm13", "faction": "rebel", "fidx": 2, "role": "artillery", "kind": "BM13", "tool": "BM13", "zh": "BM-13 喀秋莎", "en": "BM-13 Katyusha"},
		{"id": "rebel_scud", "faction": "rebel", "fidx": 2, "role": "artillery", "kind": "SCUD", "tool": "SCUD", "zh": "飞毛腿战术导弹", "en": "SCUD-B TEL"},

		# --- CHINA (中国 9) ---
		{"id": "cn_99a", "faction": "china", "fidx": 1, "role": "mbt", "kind": "T90", "tool": "T90", "china_key": "99ag", "zh": "99A式主战坦克", "en": "ZTZ-99A"},
		{"id": "cn_ztz20", "faction": "china", "fidx": 1, "role": "mbt", "kind": "T72", "tool": "T72", "china_key": "ztz20", "zh": "百式坦克", "en": "Type 100"},
		{"id": "cn_zbl08", "faction": "china", "fidx": 1, "role": "ifv", "kind": "BMP", "tool": "BMP", "china_key": "zbl08ag", "zh": "08式步战车", "en": "ZBL-08"},
		{"id": "cn_ms2017", "faction": "china", "fidx": 1, "role": "light", "kind": "KOZAK", "tool": "KOZAK", "china_key": "ms2017", "zh": "猛士 2017", "en": "Mengshi 2017"},
		{"id": "cn_pgz09", "faction": "china", "fidx": 1, "role": "aa", "kind": "SAM", "tool": "SAM", "china_key": "pgz09ag", "zh": "09式自行高炮", "en": "PGZ-09", "sam_variant": "gepard"},
		{"id": "cn_plz05", "faction": "china", "fidx": 1, "role": "artillery", "kind": "ARTILLERY", "tool": "ARTILLERY", "china_key": "plz05ag", "zh": "05式自行榴弹炮", "en": "PLZ-05", "arty_variant": "plz05"},
		{"id": "cn_df11", "faction": "china", "fidx": 1, "role": "artillery", "kind": "SCUD", "tool": "SCUD", "china_key": "scud", "zh": "东风-11战术导弹", "en": "DF-11"},
		{"id": "cn_z10", "faction": "china", "fidx": 1, "role": "heli", "kind": "APACHE", "tool": "HIND", "china_key": "z10ag", "zh": "直-10武装直升机", "en": "Z-10"},
		{"id": "cn_z20", "faction": "china", "fidx": 1, "role": "heli", "kind": "BLACKHAWK", "tool": "BLACKHAWK", "china_key": "z20", "zh": "直-20运输直升机", "en": "Z-20"},
	]

	var entries: Array[Dictionary] = []
	for support in [["TRUCK","TRUCK","运输卡车","Transport truck"],["AMMO","AMMO_TRUCK","弹药补给车","Ammo truck"],
			["RADAR","RADAR","雷达车","Radar truck"],["BRIDGE","BRIDGE_TANK","架桥车","Bridge layer"],
			["EXCAVATOR","EXCAVATOR","工程挖掘机","Excavator"],["TANK","TANK","通用坦克","Standard tank"]]:
		roster_specs.append({"id":"shared_"+support[0],"faction":"shared","fidx":0,"role":"support" if support[0]!="TANK" else "mbt",
			"kind":support[0],"tool":support[1],"zh":support[2],"en":support[3]})
	for spec: Dictionary in roster_specs:
		var fk: String = str(spec["faction"])
		var fidx: int = int(spec["fidx"])
		var kind_name: String = str(spec.get("kind", ""))
		var tool_name: String = str(spec.get("tool", kind_name))
		var kind_id: int = int(kinds.get(kind_name, -1))
		var tool_id: int = int(tools.get(tool_name, -1))
		var cn_key: String = str(spec.get("china_key", ""))
		var is_cn: bool = not cn_key.is_empty()
		var is_bmpt: bool = bool(spec.get("is_bmpt", false))
		var cn_spec: Dictionary = cn_catalog.get(cn_key, {}) as Dictionary if is_cn else {}

		# Live display title
		var zh_name: String = str(spec.get("zh", ""))
		var en_name: String = str(spec.get("en", ""))
		if is_cn and cn_titles.has(cn_key):
			var pair: Array = cn_titles[cn_key] as Array
			if pair.size() >= 2:
				zh_name = str(pair[0])
				en_name = str(pair[1])

		# Live HP directly from Vehicle.max_hp() / BMPT.max_hp()
		var is_t64: bool = str(spec.id)=="blue_t64"
		var hp: float = 260.0 if is_t64 else _read_live_hp(veh_scr, bmpt_scr, kind_id, is_bmpt)

		# Live Speed
		var fwd_speed: float = _sarr_float(veh_scr, "TOP_SPEED", kind_id, 0.0)
		var rev_speed: float = _sarr_float(veh_scr, "REVERSE_SPEED", kind_id, 0.0)
		if is_t64:
			fwd_speed *= 0.75
		if kind_name == "APACHE":
			fwd_speed = apache_top_spd
		elif kind_name == "BLACKHAWK":
			fwd_speed = bh_top_spd
		elif kind_name == "HIND":
			fwd_speed = hind_top_spd
		if is_cn and cn_spec.has("forward_scale"):
			fwd_speed *= float(cn_spec["forward_scale"])
		if is_cn and cn_spec.has("reverse_scale"):
			rev_speed *= float(cn_spec["reverse_scale"])
		if not is_t64 and not is_cn and (kind_name == "T90" or kind_name == "T72"):
			rev_speed = 1.0

		# Live Ricochet & Armor multipliers
		var ricochet: float = _sarr_float(veh_scr, "RICOCHET_CHANCE", kind_id, 0.0)
		var profile_query: Callable = Engine.get_meta("community_tank_profile", Callable())
		var tank_profile: Vector3 = profile_query.call(kind_id, "t64" if is_t64 else cn_key) if profile_query.is_valid() else Vector3.ZERO
		if tank_profile != Vector3.ZERO:
			ricochet = tank_profile.z
		if is_bmpt:
			var t72_id: int = int(kinds.get("T72", kind_id))
			ricochet = _sarr_float(veh_scr, "RICOCHET_CHANCE", t72_id, ricochet)
		var armor_front: float = face_front
		var armor_side: float = face_side
		var armor_rear: float = face_rear
		if kind_name == "KOZAK" or kind_name == "MAXXPRO":
			armor_front = _cfloat(mrap_m, "PLATE_FRONT", 1.0)
			armor_side = _cfloat(mrap_m, "PLATE_SIDE", 1.25)
			armor_rear = _cfloat(mrap_m, "PLATE_REAR", 1.6)
		elif kind_name in ["APACHE", "HIND", "BLACKHAWK"]:
			armor_front = 1.0
			armor_side = 1.0
			armor_rear = 1.0

		var impact_k := 1.22 if cn_key == "zbl08ag" else (1.06 if str(spec.id) == "red_bmp3" else 1.0)
		armor_front *= impact_k
		armor_side *= impact_k
		armor_rear *= impact_k
		# ERA / APS / Smoke
		var has_era: bool = false
		var era_count: int = 0
		if era_blocks.has(kind_id):
			has_era = true
			era_count = (era_blocks[kind_id] as Array).size()
		elif kind_id in era_generic and kind_name in ["T90", "T72", "LEOPARD", "BMP", "BRADLEY", "TOS"]:
			has_era = true
		if is_bmpt:
			has_era = true
		var aps_charges: int = aps_cap if cn_key == "ztz20" else 0
		var has_smoke: bool = kind_name in ["LEOPARD", "T90", "T72", "BRADLEY", "BMP", "STRYKER", "BTR", "TOS"]

		# Passenger capacity
		var seats_inside: int = 0
		var seats_deck: int = 0
		if kind_name in ["KOZAK", "MAXXPRO"]:
			seats_inside = int(mrap_seats.get(kind_id, 8 if kind_name == "KOZAK" else 7))
		elif kind_name == "HIND":
			seats_inside = bay_hind
		elif kind_name == "BLACKHAWK":
			seats_inside = bh_cap
		elif kind_name in ["APC", "MTLB", "BMP", "BRADLEY", "STRYKER", "BTR"]:
			seats_inside = bay_cap if not is_bmpt else 0
		if bay_seats.has(kind_id) and not is_bmpt:
			seats_deck = (bay_seats[kind_id] as Array).size()

		# Live Pricing directly from SupplyNet.unit_price() + Command.TOOL_COST!
		var raw_cost_f: float = 390.0 if is_t64 else float(tool_costs[tool_id]) if (tool_id >= 0 and tool_id < tool_costs.size()) else 0.0
		if is_cn and cn_spec.has("price"):
			raw_cost_f = float(cn_spec["price"])
		var market := "blue" if fk=="shared" else fk
		var live_fmap: Dictionary = live_prices.get(market, {}) as Dictionary
		var live_price_f: float = float(live_fmap.get(tool_id, raw_cost_f))
		var offered: Dictionary = live_prices.recruitable.get(market, {})
		var base_price_i: int = roundi(raw_cost_f)
		var skirmish_price_i: int = roundi(live_price_f)
		var formula: String = "底层基价 %d" % base_price_i
		if skirmish_price_i != base_price_i and base_price_i > 0:
			var ratio: float = float(skirmish_price_i) / float(base_price_i)
			formula = "基价 %d · 实时倍率 ×%s -> %d" % [base_price_i, _fmt_num(ratio, 2), skirmish_price_i]
		var factory_discount: bool = (kind_name != "SCUD")

		# Weapons & live ranges
		var weapons: Array[Dictionary] = []
		var specials: Array[String] = []
		var ammo_lines: Array[String] = []
		var max_range: float = 0.0

		if kind_name in ["TANK", "LEOPARD", "T90", "T72"]:
			var reload_s: float = tank_reload_stock
			if cn_key == "99ag":
				reload_s = 7.3
			elif cn_key == "ztz20":
				reload_s = 5.9
			elif kind_name == "LEOPARD":
				reload_s = 6.7
			elif not is_cn and kind_name in ["T90", "T72"]:
				reload_s = 7.6
			var impact := float(cn_catalog.get(cn_key, {}).get("main_gun_impact", 0.0))
			if tank_profile != Vector3.ZERO:
				reload_s = tank_profile.x
				impact = tank_profile.y
			var main_detail := "直击伤害 %s · 高爆破片溅射%s" % [_fmt_num(tank_dmg), " · 跨地形越野加强" if (kind_name == "LEOPARD" or is_cn) else ""]
			if impact > 0.0:
				main_detail = "载具直击基础伤害 %s · 保留高爆破片溅射" % _fmt_num(impact) if zh else "Base damage on direct vehicle hit %s · HE fragment splash" % _fmt_num(impact)
			weapons.append({
				"name": "主炮 (120/125mm)" if cn_key != "ztz20" else "主炮 (105mm 高速装填)",
				"range": "对人 %s m / 对载具 %s m" % [_fmt_num(tank_main_reach), _fmt_num(tank_vs_hull)],
				"rate": "装填 %s s" % _fmt_num(reload_s),
				"detail": main_detail,
			})
			weapons.append({
				"name": "同轴机枪",
				"range": "%s m" % _fmt_num(coax_range),
				"rate": "单发 %s 伤 · 自动点射" % _fmt_num(mg_dmg),
				"detail": "反步兵压制辅助火力",
			})
			max_range = maxf(tank_main_reach, tank_vs_hull)
			var sh: int = int(ammo_shells.get(kind_id, 24))
			var bl: int = int(ammo_belts.get(kind_id, 4))
			ammo_lines.append("主炮备弹：%d 发 · 机枪弹链：%d 条" % [sh, bl])
			ammo_lines.append("补给消耗：%s 补给箱 · 基地补弹 %s s" % [_fmt_num(float(ammo_cost.get(kind_id, 2.0))), _fmt_num(float(ammo_time.get(kind_id, 40.0)) * 0.8)])
			if cn_key == "ztz20":
				specials.append("主动防御系统 (APS)：%d 次拦截充能，%s m 半径拦截来袭反坦克火箭/导弹" % [aps_charges, _fmt_num(aps_range)])
				specials.append("高速倒车与越野加强（倒车极速 %s m/s，装填仅 %s s）" % [_fmt_num(rev_speed, 2), _fmt_num(reload_s)])
			elif cn_key == "99ag":
				specials.append("越野机动加强 · 连续方向减伤" if zh else "Improved mobility and continuous armor scaling")
			elif kind_name == "LEOPARD":
				specials.append("快速装填（%s s）+ 优秀越野机动与倒车（%s m/s）" % [_fmt_num(reload_s), _fmt_num(rev_speed)])
			else:
				specials.append("俄系低矮底盘 + 爆反防护（倒车速度限速 %s m/s）" % _fmt_num(rev_speed))

		elif is_bmpt:
			var bmpt_reload: float = ifv_reload * bmpt_rfac
			weapons.append({
				"name": "双联 30mm 机炮",
				"range": "%s m" % _fmt_num(ifv_range),
				"rate": "每轮 %d–%d 发 · 齐射间隔 %s s · 换匣 %s s" % [bmpt_bmin, bmpt_bmax, _fmt_num(bmpt_interval, 2), _fmt_num(bmpt_reload)],
				"detail": "弹匣 %d 发 · 双管齐射高密度压制步兵与轻甲" % bmpt_mag,
			})
			weapons.append({
				"name": "双联 30mm 自动榴弹发射器",
				"range": "%s–%s m" % [_fmt_num(bmpt_gmin), _fmt_num(bmpt_gmax)],
				"rate": "%d×2 齐射（间隔 %s s，轮间 %s s）" % [bmpt_gpairs, _fmt_num(bmpt_gpap, 2), _fmt_num(bmpt_gbgap, 2)],
				"detail": "曲射抛物线越障轰击掩体与战壕步兵，备弹 %d 发" % bmpt_gstock,
			})
			weapons.append({
				"name": "反坦克导弹" if zh else "Anti-tank guided missiles",
				"range": "%s m" % _fmt_num(tow_reach),
				"rate": "每轮齐射 %d 枚 · 备弹 %d 枚 · 单发破甲 %s · 装填 %s s" % [bmpt_volley, bmpt_atgm, _fmt_num(tow_armour), _fmt_num(tow_reload)],
				"detail": "远距离反重甲主力",
			})
			max_range = maxf(ifv_range, tow_reach)
			ammo_lines.append("机炮弹匣：%d 发（×%d 弹箱） · 榴弹：%d 发 · ATGM：4 枚" % [bmpt_mag, int(ammo_belts.get(kind_id, 9)), bmpt_gstock])
			ammo_lines.append("补给消耗：%s 补给箱 · 装填耗时 %s s" % [_fmt_num(float(ammo_cost.get(kind_id, 2.0))), _fmt_num(float(ammo_time.get(kind_id, 36.0)))])
			specials.append("重装甲 · 无步兵载员舱" if zh else "Heavy armor, no passenger seats")
			specials.append("支持切换交火优先级（默认 / 优先反步 / 优先反载具）")

		elif kind_name == "BRADLEY":
			var bmin: int = int(ifv_burst[0]) if ifv_burst.size() >= 2 else 3
			var bmax: int = int(ifv_burst[1]) if ifv_burst.size() >= 2 else 6
			weapons.append({
				"name": "25mm M242 链炮",
				"range": "%s m" % _fmt_num(ifv_range),
				"rate": "每轮 %d–%d 发 · 射速 %s RPM · 弹匣 %d · 换匣 %s s" % [bmin, bmax, _fmt_num(60.0 / maxf(ifv_rate, 0.01), 0), ifv_mag, _fmt_num(ifv_reload)],
				"detail": "反步兵与轻型装甲主力机炮",
			})
			weapons.append({
				"name": "TOW 反坦克导弹",
				"range": "%s m" % _fmt_num(tow_reach),
				"rate": "%d 枚备弹 · 破甲伤害 %s · 装填 %s s" % [int(ammo_missiles.get(kind_id, 4)), _fmt_num(tow_armour), _fmt_num(tow_reload)],
				"detail": "远距离穿透主战坦克装甲",
			})
			max_range = maxf(ifv_range, tow_reach)
			ammo_lines.append("机炮：%d 弹链（每匣 %d 发） · TOW：%d 枚" % [int(ammo_belts.get(kind_id, 9)), ifv_mag, int(ammo_missiles.get(kind_id, 4))])
			ammo_lines.append("补给消耗：%s 补给箱 · 装填耗时 %s s" % [_fmt_num(float(ammo_cost.get(kind_id, 2.0))), _fmt_num(float(ammo_time.get(kind_id, 36.0)))])
			specials.append("支持切换交火优先级（默认 / 优先反步 / 优先反载具）")

		elif kind_name == "BMP":
			var bmin2: int = int(ifv_burst[0]) if ifv_burst.size() >= 2 else 3
			var bmax2: int = int(ifv_burst[1]) if ifv_burst.size() >= 2 else 6
			if cn_key == "zbl08ag":
				var zbl_reload: float = ifv_reload * 0.5
				weapons.append({
					"name": "30mm 机关炮（强化连射）",
					"range": "%s m" % _fmt_num(ifv_range),
					"rate": "每轮 %d–%d 发（双倍连射）· 换匣 %s s" % [bmin2 * 2, bmax2 * 2, _fmt_num(zbl_reload)],
					"detail": "取消 100mm 炮换取高射速 30mm 持续压制（换匣减半）",
				})
				weapons.append({
					"name": "炮塔外置反坦克导弹 (HJ-73)",
					"range": "%s m" % _fmt_num(tow_reach),
					"rate": "%d 枚备弹 · 破甲伤害 %s" % [int(ammo_missiles.get(kind_id, 4)), _fmt_num(tow_armour)],
					"detail": "外置导轨发射，专职反重甲目标",
				})
				weapons.append({
					"name": "并列机枪",
					"range": "%s m" % _fmt_num(bmp_pkt_reach),
					"rate": "弹链 %d × %d" % [_cint(bmp_m, "PKT_BELT", 250), _cint(bmp_m, "PKT_BELTS", 8)],
					"detail": "近距反步兵辅助火力",
				})
				max_range = maxf(ifv_range, tow_reach)
				ammo_lines.append("30mm：%d 弹箱（每匣 %d 发） · 外置 ATGM：%d 枚（无 100mm 炮弹）" % [int(ammo_belts.get(kind_id, 7)), ifv_mag, int(ammo_missiles.get(kind_id, 4))])
				specials.append("轮式高速机动（前进极速 %s m/s），取消 100mm 低压炮" % _fmt_num(fwd_speed, 2))
				specials.append("支持切换交火优先级（默认 / 优先反步 / 优先反载具）")
			else:
				weapons.append({
					"name": "30mm 2A72 机炮",
					"range": "%s m" % _fmt_num(ifv_range),
					"rate": "每轮 %d–%d 发 · 弹匣 %d · 换匣 %s s" % [bmin2, bmax2, ifv_mag, _fmt_num(ifv_reload)],
					"detail": "反步兵与轻甲快射主炮",
				})
				weapons.append({
					"name": "100mm 低压线膛炮",
					"range": "%s m" % _fmt_num(bmp_main_reach),
					"rate": "装填 %s s · 备弹 %d 发" % [_fmt_num(bmp_main_reload), int(ammo_shells.get(kind_id, 12))],
					"detail": "高爆弹轰击步兵集群、工事墙体与轻型装甲",
				})
				weapons.append({
					"name": "炮射反坦克导弹",
					"range": "%s m" % _fmt_num(tow_reach),
					"rate": "%d 枚备弹 · 破甲伤害 %s" % [int(ammo_missiles.get(kind_id, 4)), _fmt_num(tow_armour)],
					"detail": "远距离反主战坦克",
				})
				weapons.append({
					"name": "并列 PKT 机枪",
					"range": "%s m" % _fmt_num(bmp_pkt_reach),
					"rate": "弹链 %d × %d" % [_cint(bmp_m, "PKT_BELT", 250), _cint(bmp_m, "PKT_BELTS", 8)],
					"detail": "近距离补刀与压制",
				})
				max_range = maxf(bmp_main_reach, tow_reach)
				ammo_lines.append("100mm：%d 发 · 30mm：%d 弹箱 · 炮射导弹：%d 枚" % [int(ammo_shells.get(kind_id, 12)), int(ammo_belts.get(kind_id, 7)), int(ammo_missiles.get(kind_id, 4))])
				specials.append("三联武器平台（100mm 炮 + 30mm 机炮 + 炮射导弹），支持交火优先级")
			ammo_lines.append("补给消耗：%s 补给箱 · 装填耗时 %s s" % [_fmt_num(float(ammo_cost.get(kind_id, 2.0))), _fmt_num(float(ammo_time.get(kind_id, 36.0)))])

		elif kind_name in ["STRYKER", "BTR"]:
			var sp: Dictionary = apc_specs.get(kind_id, {}) as Dictionary
			var r: float = float(sp.get("reach", 115.0 if kind_name == "STRYKER" else 122.5))
			var dmg: float = float(sp.get("damage", 40.0 if kind_name == "STRYKER" else 62.0))
			var itv: float = float(sp.get("interval", 0.109 if kind_name == "STRYKER" else 0.1))
			var belt: int = int(sp.get("belt", 200 if kind_name == "STRYKER" else 150))
			var rld: float = float(sp.get("reload", 8.2 if kind_name == "STRYKER" else 7.6))
			var h_rd: float = float(sp.get("hull_round", 2.0 if kind_name == "STRYKER" else 4.0))
			var w_title: String = "遥控重机枪武器站 (12.7mm)" if kind_name == "STRYKER" else "14.5mm KPVT 重机炮塔"
			weapons.append({
				"name": w_title,
				"range": "%s m" % _fmt_num(r),
				"rate": "射速 %s RPM · 弹链 %d · 换匣 %s s" % [_fmt_num(60.0 / maxf(itv, 0.01), 0), belt, _fmt_num(rld)],
				"detail": "对步兵 %s 伤 · 对载具单发 %s 伤（%s）" % [_fmt_num(dmg), _fmt_num(h_rd), "可击伤轻型装甲车" if kind_name == "BTR" else "可击伤无甲/轻型车"],
			})
			if kind_name == "BTR":
				weapons.append({
					"name": "并列 PKT 机枪",
					"range": "%s m" % _fmt_num(apc_pkt_reach),
					"rate": "弹链 %d × %d" % [apc_pkt_belt, apc_pkt_belts],
					"detail": "近距压制步兵",
				})
			max_range = r
			ammo_lines.append("主武器：%d 条弹链（每条 %d 发）" % [int(ammo_belts.get(kind_id, 5)), belt])
			ammo_lines.append("补给消耗：%s 补给箱 · 装填耗时 %s s" % [_fmt_num(float(ammo_cost.get(kind_id, 1.0))), _fmt_num(float(ammo_time.get(kind_id, 24.0)))])
			specials.append("高速轮式运兵车，可载满编步兵班与车顶搭乘")

		elif kind_name in ["APC", "MTLB"]:
			weapons.append({
				"name": "车顶通用机枪",
				"range": "%s m" % _fmt_num(mg_range),
				"rate": "单发 %s 伤 · 弹链 %d 发" % [_fmt_num(mg_dmg), _cint(veh_m, "MG_BELT", 150)],
				"detail": "轻型自卫反步兵火力",
			})
			max_range = mg_range
			ammo_lines.append("机枪弹链：%d 条 · 补给 %s 箱 / %s s" % [int(ammo_belts.get(kind_id, 4)), _fmt_num(float(ammo_cost.get(kind_id, 1.0))), _fmt_num(float(ammo_time.get(kind_id, 24.0)))])
			specials.append("廉价履带运兵平台，适合前线快速投送反坦克/机枪班")

		elif kind_name in ["MAXXPRO", "KOZAK"]:
			var mg_spec: Dictionary = mrap_guns.get(kind_id, {}) as Dictionary
			var ap_spec: Dictionary = apc_specs.get(kind_id, {}) as Dictionary
			var r: float = float(ap_spec.get("reach", _cfloat(mrap_m, "GUN_RANGE", 105.0)))
			var dmg: float = float(mg_spec.get("damage", 40.0 if kind_name == "MAXXPRO" else 36.0))
			var itv: float = float(mg_spec.get("interval", 0.109 if kind_name == "MAXXPRO" else 0.092))
			var belt: int = _cint(mrap_m, "GUN_BELT", 200)
			var rld: float = _cfloat(mrap_m, "GUN_RELOAD", 6.6)
			weapons.append({
				"name": "车载重机枪炮塔",
				"range": "%s m" % _fmt_num(r),
				"rate": "射速 %s RPM · 弹链 %d · 换匣 %s s" % [_fmt_num(60.0 / maxf(itv, 0.01), 0), belt, _fmt_num(rld)],
				"detail": "对步兵 %s 伤 · 对无甲/轻型车单发 %s 伤" % [_fmt_num(dmg), _fmt_num(float(ap_spec.get("hull_round", 2.0)))],
			})
			max_range = r
			ammo_lines.append("机枪弹链：%d 条（每条 %d 发） · 补给 %s 箱 / %s s" % [int(ammo_belts.get(kind_id, 4)), belt, _fmt_num(float(ammo_cost.get(kind_id, 1.0))), _fmt_num(float(ammo_time.get(kind_id, 22.0)))])
			specials.append("高机动防雷轻甲突击车（v2.82 轻型运输车造价下调 25%），适合侧翼偷家与快运")

		elif kind_name == "TECHNICAL":
			var zu_rpm: float = _cfloat(zu_m, "RPM", 940.0)
			weapons.append({
				"name": "ZU-23-2 双联 23mm 高炮",
				"range": "对地 %s m / 对空 %s m" % [_fmt_num(tech_mg_range), _fmt_num(tech_aa_range)],
				"rate": "射速 %s RPM · 单发 %s 伤 · 弹链 %d 发" % [_fmt_num(zu_rpm, 0), _fmt_num(tech_mg_dmg), _cint(veh_m, "TECH_MG_BELT", 120)],
				"detail": "平射压制步兵与轻甲，高射拦截敌方直升机（整合包对空/对地伤害 ×1.8）",
			})
			max_range = maxf(tech_mg_range, tech_aa_range)
			ammo_lines.append("弹箱：%d 条 · 补给 %s 箱 / %s s" % [int(ammo_belts.get(kind_id, 2)), _fmt_num(float(ammo_cost.get(kind_id, 1.0))), _fmt_num(float(ammo_time.get(kind_id, 20.0)))])
			specials.append("廉价高速防空/反步皮卡，敞篷炮手无重甲防护")

		elif kind_name == "JEEP":
			weapons.append({
				"name": "车顶通用机枪",
				"range": "%s m" % _fmt_num(mg_range),
				"rate": "单发 %s 伤 · 快速点射" % _fmt_num(mg_dmg),
				"detail": "高机动侦察与偷袭步兵火力",
			})
			max_range = mg_range
			ammo_lines.append("自带轻武器弹药")
			specials.append("极低造价、高速灵活（v2.82 降价 25%），可载 3 名步兵快速绕后夺点")

		elif kind_name == "UGV":
			weapons.append({
				"name": "遥控轻武器站",
				"range": "%s m" % _fmt_num(mg_range),
				"rate": "单发 %s 伤 · 全自动点射" % _fmt_num(mg_dmg),
				"detail": "低矮无人履带车，隐蔽骚扰步兵阵地",
			})
			max_range = mg_range
			ammo_lines.append("自带遥控弹链")
			specials.append("无人作战平台，不消耗步兵乘员，轮廓极低")

		elif kind_name == "SAM":
			var sam_v: String = str(spec.get("sam_variant", "gepard"))
			if sam_v == "gepard":
				var air_r: float = float(gepard_spec.get("reach", 287.5))
				var rpm: float = float(gepard_spec.get("rpm", 550.0))
				var rds: int = int(gepard_spec.get("rounds", 640))
				var rld_t: float = float(gepard_spec.get("reload_time", 36.0))
				var rld_c: float = float(gepard_spec.get("reload_crates", 8.0))
				weapons.append({
					"name": "双联 35mm 雷达防空机炮",
					"range": "对空 %s m / 对地 %s m" % [_fmt_num(air_r), _fmt_num(flak_ground_reach)],
					"rate": "单管 %s RPM（双管齐射）· 锁定 %s s" % [_fmt_num(rpm, 0), _fmt_num(float(gepard_spec.get("lock", 1.0)))],
					"detail": "对空拦截直升机/火箭/炮弹，对地强力扫射步兵与轻甲（整合包伤害 ×1.8）",
				})
				max_range = air_r
				specials.append("对飞机自动索敌上限 220 m" if zh else "Automatic aircraft acquisition up to 220 m")
				ammo_lines.append("总备弹：%d 发 · 补给消耗 %s 箱 / %s s" % [rds, _fmt_num(rld_c), _fmt_num(rld_t)])
				specials.append("自动反导拦截：对飞毛腿/东风-11 拦截射程 %s m，单轮拦截率 %d%%（每枚导弹至多拦截 %d 次，消耗 %d 发）" % [
					_fmt_num(aa_flak_range), roundi(aa_flak_hit * 100.0), aa_flak_shots, aa_flak_cost])
				specials.append("支持切换「优先对地」开火模式")
			else:
				var air_r: float = float(kub_spec.get("reach", 325.0))
				var min_r: float = float(kub_spec.get("min_range", 44.0))
				var rds: int = int(kub_spec.get("rounds", 3))
				var rld_t: float = float(kub_spec.get("reload_time", 30.0))
				var rld_c: float = float(kub_spec.get("reload_crates", 6.0))
				weapons.append({
					"name": "3M9 地空导弹三联装",
					"range": "%s–%s m（仅对空/反导）" % [_fmt_num(min_r), _fmt_num(air_r)],
					"rate": "锁定 %s s · 齐射间隔 %s s" % [_fmt_num(float(kub_spec.get("lock", 1.6))), _fmt_num(float(kub_spec.get("salvo_gap", 2.6)))],
					"detail": "超远程高毁伤防空导弹，一击重创或击落武装直升机",
				})
				max_range = air_r
				specials.append("对飞机自动索敌上限 220 m" if zh else "Automatic aircraft acquisition up to 220 m")
				ammo_lines.append("待发导弹：%d 枚 · 补给消耗 %s 箱 / %s s" % [rds, _fmt_num(rld_c), _fmt_num(rld_t)])
				specials.append("自动反导拦截：对飞毛腿/东风-11 拦截射程 %s m，单枚拦截率 %d%%（每枚导弹至多拦截 %d 次）" % [
					_fmt_num(aa_sam_range), roundi(aa_sam_hit * 100.0), aa_sam_shots])
				specials.append("无对地武器，需部署在后排掩护下运作")

		elif kind_name == "GRAD":
			weapons.append({
				"name": "122mm 30 管多管火箭炮",
				"range": "%s–%s m" % [_fmt_num(grad_min), _fmt_num(grad_max)],
				"rate": "连射间隔 %s s · 最小散布半径 %s m" % [_fmt_num(grad_cadence, 2), _fmt_num(grad_sheaf_min)],
				"detail": "大面积饱和覆盖轰炸，压制与清扫步兵集群与阵地（支持烟幕齐射）",
			})
			max_range = grad_max
			ammo_lines.append("满装弹：%d 枚 · 补给消耗 %s 箱 / %s s" % [grad_rounds, _fmt_num(grad_rearm_c), _fmt_num(grad_rearm_t)])
			specials.append("远程曲射面杀伤主力，实时最大射程 %s m" % _fmt_num(grad_max))

		elif kind_name == "TOS":
			weapons.append({
				"name": "220mm 24 管温压火箭炮",
				"range": "%s–%s m" % [_fmt_num(tos_min), _fmt_num(tos_max)],
				"rate": "连射间隔 %s s · 支持多点规划" % _fmt_num(tos_cadence, 2),
				"detail": "极高毁伤温压弹，瞬间摧毁战壕、建筑内步兵与重型工事",
			})
			max_range = tos_max
			ammo_lines.append("满装弹：%d 枚 · 补给消耗 %s 箱 / %s s" % [tos_rounds, _fmt_num(tos_rearm_c), _fmt_num(tos_rearm_t)])
			specials.append("坦克底盘高防护重装曲射车，射程较短需前压部署")

		elif kind_name == "BM13":
			weapons.append({
				"name": "132mm 7 管火箭轨",
				"range": "%s–%s m" % [_fmt_num(bm13_min), _fmt_num(bm13_max)],
				"rate": "连射间隔 %s s" % _fmt_num(bm13_cadence, 2),
				"detail": "低成本轻型火箭炮，快速补给反复骚扰",
			})
			max_range = bm13_max
			ammo_lines.append("满装弹：%d 枚 · 补给消耗 %s 箱 / %s s" % [bm13_rounds, _fmt_num(bm13_rearm_c), _fmt_num(bm13_rearm_t)])
			specials.append("极低补给成本（仅 %s 箱 / %s s），适合游击火力支援" % [_fmt_num(bm13_rearm_c), _fmt_num(bm13_rearm_t)])

		elif kind_name == "ARTILLERY":
			if str(spec.get("arty_variant", "")) == "plz05":
				weapons.append({
					"name": "155mm 履带自行加榴炮",
					"range": "%s–%s m" % [_fmt_num(arty_min), _fmt_num(plz_max)],
					"rate": "瞄准 %s s · 装填 %s s · 每轮最多 %d 发 · 散布下限 %s m" % [_fmt_num(plz_aim), _fmt_num(plz_gap), plz_mission, _fmt_num(plz_sheaf)],
					"detail": "1.12 倍口径重炮，支持普通高爆与「空爆引信」两种射击模式",
				})
				max_range = plz_max
				ammo_lines.append("总备弹：%d 发（每轮最多 %d 发） · 补给消耗 %s 箱 / %s s" % [plz_rounds, plz_mission, _fmt_num(heavy_rearm_c), _fmt_num(heavy_rearm_t)])
				specials.append("全装甲履带炮塔底盘：无需驻锄，3 倍速展收、随时打完即走")
				specials.append("支持空爆引信（对开阔地与战壕步兵毁伤极高）与自动校射")
			else:
				weapons.append({
					"name": "105mm M119 牵引榴弹炮",
					"range": "%s–%s m" % [_fmt_num(arty_min), _fmt_num(arty_max)],
					"rate": "瞄准 10 s · 装填 %s s · 口径系数 %s · 散布下限 %s m" % [_fmt_num(m119_reload), _fmt_num(m119_cal, 2), _fmt_num(heavy_sheaf_min)],
					"detail": "高精度榴弹炮，支持普通高爆、持续炮击与「空爆引信」射击",
				})
				max_range = arty_max
				ammo_lines.append("总备弹：%d 发 · 补给消耗 %s 箱 / %s s" % [m119_rounds, _fmt_num(heavy_rearm_c), _fmt_num(heavy_rearm_t)])
				specials.append("支持空爆引信与单目标校射，展开/收起需炮班操作")

		elif kind_name == "SCUD":
			var m_name: String = "东风-11 短程弹道导弹" if cn_key == "scud" else "R-17 飞毛腿战术导弹"
			weapons.append({
				"name": m_name,
				"range": "%s–%s m" % [_fmt_num(scud_min), _fmt_num(df11_max if cn_key == "scud" else scud_max)],
				"rate": "单发 · 展开起竖发射耗时约 %s s" % _fmt_num(scud_prep, 0),
				"detail": "超大爆炸半径 %s m 毁灭性打击，摧毁基地建筑群与集群装甲" % _fmt_num(scud_blast),
			})
			max_range = df11_max if cn_key == "scud" else scud_max
			ammo_lines.append("待发导弹：1 枚 · 补给消耗 %s 箱 / %s s" % [_fmt_num(8.0 if cn_key == "scud" else scud_rearm_c), _fmt_num(60.0 if cn_key == "scud" else scud_rearm_t)])
			specials.append("可被敌方立方体导弹（%d%%）与自行高炮（%d%%）中途拦截" % [roundi(aa_sam_hit * 100.0), roundi(aa_flak_hit * 100.0)])
			specials.append("战略武器不享受兵营/工厂产能折扣")

		elif kind_name == "APACHE":
			var gun_title: String = "23mm 航炮" if cn_key == "z10ag" else "30mm M230 链炮"
			var msl_title: String = "AKD-10 反坦克导弹" if cn_key == "z10ag" else "AGM-114 地狱火导弹"
			weapons.append({
				"name": gun_title,
				"range": "%s m" % _fmt_num(apache_cannon_r),
				"rate": "射速 %s RPM · 穿甲 %s 伤" % [_fmt_num(60.0 / maxf(apache_cannon_rate, 0.01), 0), _fmt_num(apache_cannon_dmg)],
				"detail": "俯冲扫射地面步兵与轻型装甲",
			})
			weapons.append({
				"name": "航空火箭巢",
				"range": "%s m" % _fmt_num(apache_rocket_r),
				"rate": "%d 枚齐射" % apache_rockets,
				"detail": "高密度面杀伤覆盖步兵与工事",
			})
			weapons.append({
				"name": msl_title,
				"range": "%s m" % _fmt_num(hellfire_r),
				"rate": "%d 枚备弹" % apache_missiles,
				"detail": "超视距精准点杀主战坦克与防空车",
			})
			max_range = hellfire_r
			ammo_lines.append("导弹 %d 枚 · 火箭弹 %d 枚 · 航炮弹药（需返航停机坪补给）" % [apache_missiles, apache_rockets])
			specials.append("顶级反装甲空中猎手，配备长弓探测雷达，需避开防空火力网")

		elif kind_name == "HIND":
			weapons.append({
				"name": "机首航炮",
				"range": "%s m" % _fmt_num(hind_cannon_r),
				"rate": "射速 %s RPM · 穿甲 %s 伤" % [_fmt_num(60.0 / maxf(hind_cannon_rate, 0.01), 0), _fmt_num(hind_cannon_dmg)],
				"detail": "近距压制地面步兵与轻甲",
			})
			weapons.append({
				"name": "S-8 航空火箭巢",
				"range": "%s m" % _fmt_num(hind_rocket_r),
				"rate": "%d 枚齐射" % hind_rockets,
				"detail": "火箭覆盖轰击步兵阵地",
			})
			weapons.append({
				"name": "9M114 突击反坦克导弹" if zh else "9M114 Shturm ATGM",
				"range": "%s m" % _fmt_num(hellfire_r),
				"rate": "%d 枚备弹（v2.81 新增）" % hind_missiles,
				"detail": "直射制导，无攻顶弹道" if zh else "Direct flight without a lofted approach",
			})
			max_range = hellfire_r
			ammo_lines.append("ATGM %d 枚 · 火箭弹 %d 枚 · 航炮弹药（返航停机坪补给）" % [hind_missiles, hind_rockets])
			specials.append("兼具重火力突击与 %d 人机降运兵能力" % seats_inside)

		elif kind_name == "BLACKHAWK":
			weapons.append({
				"name": "双侧舱门加特林机枪",
				"range": "%s m" % _fmt_num(door_range),
				"rate": "射速 %s RPM · 弹链 %d 发" % [_fmt_num(60.0 / maxf(door_rate, 0.01), 0), door_belt],
				"detail": "机降与低空盘旋时向两侧提供密集反步兵火力压制",
			})
			max_range = door_range
			ammo_lines.append("双侧机门机枪各 %d 发弹链" % door_belt)
			specials.append("高速战术运输直升机，可搭载 %d 名步兵进行敌后索降突袭" % seats_inside)

		if str(spec.id) == "blue_himars":
			max_range = himars_max
			ammo_lines = ["满载 6 枚 · 每轮 3 枚 · 补给 6 箱" if zh else "6 rockets · 3 per salvo · 6 crates"]
			weapons = [{"name":"M142 空爆 / 高爆" if zh else "M142 Airburst / HE","range":"%s–%s m" % [_fmt_num(grad_min),_fmt_num(max_range)],"rate":"瞄准 12 秒 · 最小散布 28 m" if zh else "12 s aim · 28 m min spread","detail":"空爆 310 / 192 · 高爆按标准榴弹炮结算" if zh else "Airburst 310 / 192 · HE uses standard howitzer damage"}]
			specials.clear()
			specials.append("需完成海马斯研究" if zh else "Research HIMARS first")
		elif str(spec.id) == "red_d30":
			weapons[0]["name"] = "D-30 牵引榴弹炮" if zh else "D-30 towed howitzer"
			specials.append("由牵引车运送，炮班展开后提供曲射支援。游戏性能和价格与乌军 M119 相同。" if zh else "Towed to position and deployed by its crew. Matches the Ukrainian M119 in game performance and price.")
		elif str(spec.id) == "red_pantsir":
			specials.clear()
			max_range = float(kub_spec.get("reach",325.0)) * 1.6
			weapons[0]["name"] = "防空导弹" if zh else "Surface-to-air missiles"
			specials.append("对飞机自动索敌上限 · 导弹 255 m / 机炮 220 m" if zh else "Automatic aircraft acquisition · missiles 255 m / guns 220 m")
			weapons[0]["range"] = "%s–%s m" % [_fmt_num(float(kub_spec.get("min_range",44.0))),_fmt_num(max_range)]
			weapons.append({"name":"双联防空机炮" if zh else "Twin AA cannons","range":"%s m" % _fmt_num(float(gepard_spec.get("reach",230.0))),"rate":"%s RPM × 2" % _fmt_num(1.5*float(gepard_spec.get("rpm",550.0)),0),"detail":"每轮连射弹数 ×2 · 对空伤害 ×1.5" if zh else "Double burst size · aircraft damage ×1.5"})
		# Resolve real in-game card texture for ALL 34 vehicles!
		var plate:int=0
		if Engine.has_meta("grade296") and str(spec.id)!="red_pantsir":
			plate=int(Engine.get_meta("grade296").call(kind_name,"bmpt" if is_bmpt else ("t64" if is_t64 else cn_key)))
		if plate>0:
			ricochet=0.0
			armor_front=impact_k*float(Engine.get_meta("factor296").call(plate,150.0,1.0))
			armor_side=impact_k*float(Engine.get_meta("factor296").call(plate,150.0,0.0))
			armor_rear=impact_k*float(Engine.get_meta("factor296").call(plate,150.0,-1.0))
		var icon_tex: Texture2D = null
		if is_t64:
			icon_tex=mod_icons["t64"] as Texture2D
			specials=["越野极速降低 25%，道路极速降低 35%" if zh else "Off-road speed −25%, road speed −35%", "经济型主战坦克 · 需完成 T-64 研究" if zh else "Budget tank · research T-64 first"]
		elif str(spec.id) == "red_d30":
			icon_tex = mod_icons["d30"] as Texture2D
		elif str(spec.id) in ["blue_himars","red_pantsir"]:
			icon_tex = mod_icons["himars" if str(spec.id) == "blue_himars" else "pantsir"] as Texture2D
		elif is_bmpt:
			icon_tex = mod_icons.get("bmpt") as Texture2D
		elif is_cn:
			icon_tex = mod_icons.get(cn_key) as Texture2D
		else:
			icon_tex = _load_vanilla_card(sidebar_scr, tool_id, fidx, kind_id)

		entries.append({
			"id": str(spec["id"]),
			"faction": fk,
			"role": str(spec["role"]),
			"kind_name": kind_name,
			"kind_id": kind_id,
			"tool_name": tool_name,
			"tool_id": tool_id,
			"china_key": cn_key,
			"name_zh": zh_name,
			"name_en": en_name,
			"display_name": zh_name if zh else en_name,
			"sub_name": en_name if zh else zh_name,
			"recruitable": offered.has(tool_id),
			"has_adjusted_price": skirmish_price_i != base_price_i,
			"price_skirmish": skirmish_price_i,
			"price_base": base_price_i,
			"price_formula": formula,
			"factory_discount": factory_discount,
			"hp": hp,
			"fwd_speed": fwd_speed,
			"rev_speed": rev_speed,
			"plate296":plate,
			"ricochet": ricochet,
			"ricochet_fatigue": ric_fatigue,
			"armor_front": armor_front,
			"armor_side": armor_side,
			"armor_rear": armor_rear,
			"has_era": has_era,
			"era_count": era_count,
			"aps_charges": aps_charges,
			"has_smoke": has_smoke,
			"smoke_charges": smoke_cap if has_smoke else 0,
			"seats_inside": seats_inside,
			"seats_deck": seats_deck,
			"max_range": max_range,
			"weapons": weapons,
			"ammo_lines": ammo_lines,
			"specials": specials,
			"icon": icon_tex,
			"preview": _load_file_texture(mods_dir.path_join("russian_armor/t64-preview.png")) if is_t64 else icon_tex,
		})

	_append_troops(entries,zh,tools,tool_costs,live_prices,sidebar_scr)
	var notes: Array[String] = [
		"步兵反坦克导弹组自动搜索上限 400 m，实际受视线和武器射程限制。" if zh else "Infantry ATGM scan cap 400 m, subject to sight and effective range.",
		"所有数值均在打开图鉴时直接读取当前运行中的引擎（SupplyNet / Vehicle / Launcher）与整合包脚本，随版本更新自动同步。",
		"遭遇战实装价为 0 座产房无折扣状态；每多 1 座兵营/工厂享 -2%% 折扣（上限 -20%%），飞毛腿与东风-11 不享产能折扣。",
		"反导拦截规则：每枚战术导弹至多承受立方体防空导弹（%d%%，%s m）与自行高炮（%d%%，%s m）各 1 次拦截。" % [
			roundi(aa_sam_hit * 100.0), _fmt_num(aa_sam_range), roundi(aa_flak_hit * 100.0), _fmt_num(aa_flak_range)],
	]

	if lobby_preview and sb_scr != null:
		sb_scr.set("on", saved_skirmish)
	if lobby_preview and reach_scr != null:
		reach_scr.set("k", saved_reach)
	return {
		"zh": zh,
		"bundle_version": bundle_ver,
		"game_version": game_ver,
		"armour_k": armour_k,
		"skirmish_economy": skirmish_on,
		"entries": entries,
		"notes": notes,
	}


static func _append_troops(entries: Array[Dictionary], zh: bool, tools: Dictionary, costs: Array, prices: Dictionary, sidebar: Script) -> void:
	var soldier := _cmap(_load_script("res://scripts/units/soldier.gd"))
	var classes := _load_script("res://scripts/units/soldier_class.gd")
	var kinds := _cmap(classes)
	var cards := _load_script("res://scripts/logistics/squad_cards.gd")
	var names := ["步枪兵","机枪手","精确射手","医护兵","支援兵","火箭筒手","无人机操作员","迫击炮手","迫击炮弹药手","救护兵","工程兵","车组成员","搬运兵","单兵防空兵","反坦克导弹手","反坦克弹药手","狙击手","观察员"]
	var card_names := ["步枪班","机枪组","反坦克班","侦察班","工兵班","防空组","迫击炮组","狙击组","反坦克导弹组","支援班","特战班"]
	var aliases := {"LMG":"GUNNER","SNIPER":"RECON"}
	var base_hp := float(soldier.MAX_HP)
	for i in kinds.NAME.size() + card_names.size():
		var squad: bool = i >= kinds.NAME.size()
		var idx: int = i-kinds.NAME.size() if squad else i
		var key: String = str(_cmap(cards).CARDS[idx]) if squad else str(kinds.Kind.find_key(idx))
		var tid := int(cards.call("tool_of",idx)) if squad else int(tools.get(aliases.get(key,key),-1))
		var title := str(card_names[idx] if squad else names[idx])
		var en := key.capitalize()+" squad" if squad else str(kinds.NAME[idx]).capitalize()
		var facts := []
		var hp := base_hp
		var speed := 0.0
		var reach := 0.0
		var base := int(costs[tid]) if tid>=0 and tid<costs.size() else 0
		if squad:
			var members: PackedInt32Array = cards.call("book_men",idx)
			var counts := {}
			for man in members:
				var word := str(names[man] if zh else kinds.NAME[man])
				counts[word] = int(counts.get(word,0))+1
			hp *= members.size()
			base = int(cards.call("book_price",idx))
			facts.append(["编制人数" if zh else "Personnel",members.size()])
			for word in counts:
				facts.append([word,"× %d"%counts[word]])
		else:
			var cls: Object = classes.call("make",idx)
			speed = float(soldier.RUN_SPEED)*float(cls.move_scale)
			reach = float(soldier.MUZZLE_RANGE)
			facts = [["生命值" if zh else "Health",hp],["奔跑速度" if zh else "Sprint","%.2f m/s"%speed],
				["基础视野" if zh else "Sight","%.1f m"%cls.sight_range],["基础伤害" if zh else "Damage",cls.damage],
				["弹匣容量" if zh else "Magazine",cls.mag_size],["换弹时间" if zh else "Reload","%.2f s"%cls.reload_time]]
		var price := roundi(float(prices.blue.get(tid,base)))
		var key_name := ("班组编制" if zh else "Formation") if squad else ("单兵数据" if zh else "Infantry")
		var icon := _load_vanilla_card(sidebar,tid,0,-1) if tid>=0 else null
		entries.append({"id":("sq_" if squad else "inf_")+key,"faction":"shared","role":"squad" if squad else "infantry",
			"kind_name":key_name,"display_name":title if zh else en,"sub_name":en if zh else title,"name_zh":title,"name_en":en,
			"tool_id":tid,"tool_name":key,"recruitable":prices.recruitable.blue.has(tid),"has_adjusted_price":base!=price,
			"price_base":base,"price_skirmish":price,"price_formula":"通用参考价" if zh else "Reference price",
			"hp":hp,"fwd_speed":speed,"max_range":reach,"facts":facts,"icon":icon,"preview":icon,
			"specials":facts.map(func(pair):return str(pair[0])+" · "+str(pair[1])),"weapons":[],"ammo_lines":[]})

	var medical := [["编制人数","4 名医护兵"],["前置建筑","兵营、医疗帐篷"],["自动救援","35 米内优先友军，可切换对象或暂停"],["施救","5 秒恢复至 60 血，阵营不变"],["连续救援","20 米内继续，完成后归队"]] if zh else [["Personnel","4 medics"],["Requires","Barracks and medical tent"],["Automatic aid","35 m, allies first, adjustable or off"],["Treatment","5 seconds to 60 HP, allegiance unchanged"],["Follow-up","20 m, then return to formation"]]
	var doc := int(tools.get("MEDIC",-1))
	var card := _load_vanilla_card(sidebar,doc,0,-1) if doc>=0 else null
	entries.append({"id":"sq_MEDICAL","faction":"shared","role":"squad","kind_name":"班组编制" if zh else "Formation",
		"display_name":"医疗班" if zh else "Medical squad","sub_name":"Medical squad" if zh else "医疗班","name_zh":"医疗班","name_en":"Medical squad",
		"tool_id":doc,"tool_name":"MEDICAL","recruitable":true,"has_adjusted_price":false,"price_base":150,"price_skirmish":150,
		"price_formula":"固定补给" if zh else "Fixed supply","hp":base_hp*4,"fwd_speed":0.0,"max_range":0.0,"facts":medical,"icon":card,"preview":card,
		"specials":medical.map(func(pair):return str(pair[0])+" · "+str(pair[1])),"weapons":[],"ammo_lines":[]})
