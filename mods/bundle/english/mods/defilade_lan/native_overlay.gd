extends RefCounted

const TOKENIZER_VERSION := 101
const GDC_HEADER := 12
const TOKEN_BYTES := 8
static var _east_archive := ""


static func mount(folder: String, map_only: bool = false, city_only: bool = false) -> String:
	if map_only and not _east_archive.is_empty():
		return _east_archive
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("native_overlay.json")))
	if not manifest is Array or manifest.is_empty():
		return ""
	var files := {}
	for patch: Dictionary in manifest:
		var relative: String = patch.file
		# The soldier floor-recovery patch must be applied before the unit script is loaded.
		var early: bool = relative == "scripts/world/east_towns.gdc" or bool(patch.get("early", false))
		if city_only != bool(patch.get("city", false)) or map_only != early:
			continue
		var path := "res://" + relative
		var digest := FileAccess.get_sha256(path)
		var selected := patch
		for variant: Dictionary in patch.get("variants", []):
			if variant.sha256 == digest:
				selected = variant
				break
		if ResourceLoader.has_cached(path.get_basename() + ".gd") or digest != selected.sha256:
			push_warning("[LAN Lobby] Stock script does not match the patch: " + relative)
			if bool(patch.get("optional", false)):
				continue
			return ""
		var data := _patch(FileAccess.get_file_as_bytes(path), selected)
		if data.is_empty():
			if bool(patch.get("optional", false)):
				push_warning("[LAN Lobby] Optional patch could not be applied:" + relative)
				continue
			return ""
		files[relative] = data
	if files.is_empty():
		return ""
	if city_only:
		var source := FileAccess.get_file_as_bytes(folder.path_join("central_city.gd"))
		if source.is_empty():
			return ""
		files["scripts/world/defilade_central_city.gd"] = source
	var kind := "city" if city_only else ("east" if map_only else "lobby")
	var archive := "user://defilade_%s_%d.zip" % [kind, OS.get_process_id()]
	var zip := ZIPPacker.new()
	if zip.open(archive) != OK:
		return ""
	for relative: String in files:
		if zip.start_file(relative) != OK or zip.write_file(files[relative]) != OK or zip.close_file() != OK:
			zip.close()
			DirAccess.remove_absolute(archive)
			return ""
	if zip.close() == OK and ProjectSettings.load_resource_pack(archive, true):
		if map_only:
			_east_archive = archive
		return archive
	DirAccess.remove_absolute(archive)
	return ""


static func _patch(source: PackedByteArray, entry: Dictionary) -> PackedByteArray:
	if source.size() < GDC_HEADER or source.slice(0, 4).get_string_from_ascii() != "GDSC" or source.decode_u32(4) != TOKENIZER_VERSION:
		return PackedByteArray()
	var size := source.decode_u32(8)
	if size < 16 or size > 3 * 1024 * 1024:
		return PackedByteArray()
	var body := source.slice(GDC_HEADER).decompress(size, FileAccess.COMPRESSION_ZSTD)
	if body.size() != size:
		return PackedByteArray()
	var map_pairs := body.decode_u32(8) * 2
	var token_count := body.decode_u32(12)
	var ids_end := int(entry.ids_end)
	var constants_end := size - TOKEN_BYTES * (token_count + map_pairs)
	var token_start := constants_end + TOKEN_BYTES * map_pairs
	if ids_end < 16 or ids_end > constants_end or token_start >= size:
		return PackedByteArray()
	for fix: Array in entry.edits:
		var offset := token_start + int(fix[0]) * TOKEN_BYTES
		if offset < token_start or offset >= size or body.decode_u32(offset) != int(fix[1]):
			return PackedByteArray()
		body.encode_u32(offset, int(fix[2]))
	var inserts: Array = entry.inserts
	var added := 0
	var previous := -1
	for item: Array in inserts:
		var index := int(item[0])
		var bytes := String(item[1]).hex_decode()
		if index <= previous or index < 0 or index >= token_count or bytes.is_empty() or bytes.size() % TOKEN_BYTES != 0:
			return PackedByteArray()
		previous = index
		added += bytes.size() / TOKEN_BYTES
	for pair in map_pairs:
		var at := constants_end + pair * TOKEN_BYTES
		var index := body.decode_u32(at)
		var shift := 0
		for item: Array in inserts:
			# An insertion at a mapped token becomes the start of that same line.
			if index <= int(item[0]):
				break
			shift += String(item[1]).length() / (2 * TOKEN_BYTES)
		body.encode_u32(at, index + shift)
	body.encode_u32(0, body.decode_u32(0) + int(entry.ids_count))
	body.encode_u32(4, body.decode_u32(4) + int(entry.constants_count))
	body.encode_u32(12, token_count + added)
	var result := source.slice(0, GDC_HEADER)
	result.encode_u32(8, 0)
	result.append_array(body.slice(0, ids_end))
	result.append_array(String(entry.ids).hex_decode())
	result.append_array(body.slice(ids_end, constants_end))
	result.append_array(String(entry.constants).hex_decode())
	var cursor := constants_end
	for item: Array in inserts:
		var offset := token_start + int(item[0]) * TOKEN_BYTES
		result.append_array(body.slice(cursor, offset))
		result.append_array(String(item[1]).hex_decode())
		cursor = offset
	result.append_array(body.slice(cursor))
	return result
