extends RefCounted

# The release ships only token edits. The original scripts are read from the
# running game's resource pack and patched in a temporary resource overlay.
const TOKENIZER_VERSION := 101
const TOKEN_HEADER_BYTES := 12
const MAX_BUFFER_BYTES := 2 * 1024 * 1024


static func mount(folder: String) -> String:
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("weapon_balance.json")))
	if not manifest is Array or manifest.is_empty():
		return ""
	var files := {}
	for patch: Dictionary in manifest:
		var path: String = patch.get("file", "")
		if not path.begins_with("scripts/") or not path.ends_with(".gdc") or ".." in path:
			return ""
		var resource := "res://" + path
		if ResourceLoader.has_cached(resource.get_basename() + ".gd") or FileAccess.get_sha256(resource) != patch.sha256:
			push_warning("[Weapon Balance] Stock files or load order do not match: " + path)
			return ""
		var data := _build(FileAccess.get_file_as_bytes(resource), patch)
		if data.is_empty():
			return ""
		files[path] = data
	var archive := "user://defilade_weapon_balance_%d.zip" % OS.get_process_id()
	if _write_overlay(archive, files) and ProjectSettings.load_resource_pack(archive, true):
		print("[Weapon Balance] Loaded vehicle and emplacement balance (%d stock scripts)." % files.size())
		return archive
	DirAccess.remove_absolute(archive)
	return ""


static func _build(source: PackedByteArray, patch: Dictionary) -> PackedByteArray:
	if source.size() <= TOKEN_HEADER_BYTES or source.slice(0, 4).get_string_from_ascii() != "GDSC" or source.decode_u32(4) != TOKENIZER_VERSION:
		return PackedByteArray()
	var size := source.decode_u32(8)
	if size < 16 or size > MAX_BUFFER_BYTES:
		return PackedByteArray()
	var tokens := source.slice(TOKEN_HEADER_BYTES).decompress(size, FileAccess.COMPRESSION_ZSTD)
	var literals_end := int(patch.literals_end)
	var line_pairs := tokens.decode_u32(8) * 2
	var token_start := literals_end + line_pairs * 8
	if tokens.size() != size or literals_end < 16 or token_start >= tokens.size():
		return PackedByteArray()
	for edit: Array in patch.edits:
		var offset := int(edit[0])
		if offset < token_start or offset + 4 > tokens.size() or tokens.decode_u32(offset) != int(edit[1]):
			return PackedByteArray()
		tokens.encode_u32(offset, int(edit[2]))
	tokens.encode_u32(4, tokens.decode_u32(4) + int(patch.literals_count))
	var splices: Array = patch.get("splices", [])
	if not splices.is_empty():
		var added := 0
		var previous_index := -1
		var previous_position := token_start - 1
		for splice: Array in splices:
			var index := int(splice[0])
			var position := int(splice[1])
			var count := int(splice[2])
			if index <= previous_index or position <= previous_position or position >= tokens.size() or count <= 0 or count * 16 != String(splice[3]).length():
				return PackedByteArray()
			previous_index = index
			previous_position = position
			added += count
		# Both source maps reference token indices. Each inserted expression stays on its existing line.
		for pair in line_pairs:
			var offset := literals_end + pair * 8
			var original := tokens.decode_u32(offset)
			var shift := 0
			for splice: Array in splices:
				if original < int(splice[0]) or (original == int(splice[0]) and splice.size() > 4 and bool(splice[4])):
					break
				shift += int(splice[2])
			if shift > 0:
				tokens.encode_u32(offset, original + shift)
		tokens.encode_u32(12, tokens.decode_u32(12) + added)
	var output := source.slice(0, TOKEN_HEADER_BYTES)
	output.encode_u32(8, 0) # Mount an uncompressed Godot token buffer.
	var names: PackedByteArray = String(patch.get("names", "")).hex_decode()
	if not names.is_empty():
		var names_end := int(patch.names_end)
		if names_end < 16 or names_end > literals_end:
			return PackedByteArray()
		tokens.encode_u32(0, tokens.decode_u32(0) + int(patch.names_count))
		output.append_array(tokens.slice(0, names_end))
		output.append_array(names)
		output.append_array(tokens.slice(names_end, literals_end))
	else:
		output.append_array(tokens.slice(0, literals_end))
	output.append_array(String(patch.literals).hex_decode())
	var cursor := literals_end
	for splice: Array in splices:
		var position := int(splice[1])
		output.append_array(tokens.slice(cursor, position))
		output.append_array(String(splice[3]).hex_decode())
		cursor = position
	output.append_array(tokens.slice(cursor))
	return output


static func _write_overlay(path: String, files: Dictionary) -> bool:
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return false
	for file: String in files:
		if zip.start_file(file) != OK:
			zip.close()
			return false
		var wrote := zip.write_file(files[file]) == OK
		if zip.close_file() != OK or not wrote:
			zip.close()
			return false
	return zip.close() == OK
