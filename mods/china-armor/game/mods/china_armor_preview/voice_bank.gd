extends RefCounted

# All peers read their local copy once. Visual/audio choices never consume the simulation RNG.
static var ready_bank := false
static var slots := {}
static var shout_takes: Array = []
static var shout_slots := {}
static var shout_streams: Array[AudioStreamWAV] = []
static var rng := RandomNumberGenerator.new()
static var previous := {}

static func warm() -> void:
	if ready_bank:
		return
	var dir := OS.get_executable_path().get_base_dir().path_join("mods/china_armor_preview/assets/voices")
	var entries: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("manifest.json")))
	if not entries is Array or entries.size() != 83:
		push_error("Invalid China voice manifest")
		return
	var groups := {}
	var takes: Array = []
	var lines := {}
	var clips: Array[AudioStreamWAV] = []
	for entry: Dictionary in entries:
		var role := str(entry.role)
		var act := str(entry.act)
		var filename := "%s/%s_%s_%02d.wav" % [role, role, act, int(entry.idx)]
		if filename != entry.relWav or not role.is_valid_identifier() or not act.is_valid_identifier():
			push_error("Invalid China voice filename")
			return
		var clip := AudioStreamWAV.load_from_file(dir.path_join(filename))
		if clip == null or clip.get_length() <= 0.0 or clip.mix_rate != 24000 or clip.stereo or clip.format != AudioStreamWAV.FORMAT_16_BITS:
			push_error("Invalid China voice audio: " + filename)
			return
		clip.resource_name = filename
		var key := role + "/" + act
		if not groups.has(key):
			groups[key] = []
		groups[key].append(clip)
		if role == "shouts":
			var line := "cn_" + act
			if not lines.has(line):
				lines[line] = []
			lines[line].append(takes.size())
			takes.append({"line":line, "at":0.0, "len":clip.get_length(), "ring":clip.get_length(), "heard":entry.cleanText, "take":entry.idx})
			clips.append(clip)
	slots = groups
	shout_slots = lines
	shout_takes = takes
	shout_streams = clips
	rng.randomize()
	ready_bank = true

static func chinese(unit: Object) -> bool:
	return is_instance_valid(unit) and Engine.get_meta("community_china_teams", PackedByteArray()).has(int(unit.get("team")))

static func pick(key: String, count: int) -> int:
	var index := rng.randi_range(0, count - 1)
	if count > 1 and previous.has(key):
		index = (int(previous[key]) + 1 + rng.randi_range(0, count - 2)) % count
	previous[key] = index
	return index

static func shout_event(bank: StringName, words: String) -> String:
	match bank:
		&"kill", &"kill_reply": return "cn_kill"
		&"recover", &"buddy_dead", &"handup", &"medic_treat": return "cn_casualty"
		&"cmd_armour", &"spot_armour": return "cn_spot_armour"
		&"dive_nade", &"dive_drone", &"sniper", &"pinned_reply", &"under_fire": return "cn_under_fire"
	var upper := words.to_upper()
	if bank in [&"contact", &"contact_more", &"contact_close", &"contact_where", &"bumped"] and ("TANK" in upper or "ARMOUR" in upper or "ARMOR" in upper or "BMP" in upper or "IFV" in upper):
		return "cn_spot_armour"
	if "TAKING FIRE" in upper or "UNDER FIRE" in upper or "INCOMING" in upper:
		return "cn_under_fire"
	return ""
