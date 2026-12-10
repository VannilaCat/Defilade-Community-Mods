extends "res://scripts/fx/battle_shouts.gd"

const CHINA_VOICE := "community_china"
var bank_script: Script
var china_line := false
var current_take := -1

func _init(world: Node = null) -> void:
	super(world)

func _ready() -> void:
	super()
	bank_script = load(OS.get_executable_path().get_base_dir().path_join("mods/china_armor_preview/voice_bank.gd"))
	bank_script.warm()
	if bank_script.ready_bank and _bank.has("voices"):
		_bank.voices[CHINA_VOICE] = {"takes":bank_script.shout_takes}
		_by_line[CHINA_VOICE] = bank_script.shout_slots

func _localized(who, event: StringName, words: String, delay: float, own: bool) -> bool:
	if not enabled or _gone or not bank_script.chinese(who) or not (who is Soldier) or not _by_line.has(CHINA_VOICE):
		return false
	var line: String = bank_script.shout_event(event, words)
	if line.is_empty():
		return false
	china_line = true
	_ask(who, PackedStringArray([line]), delay, own)
	china_line = false
	return true

func talk(who, event: StringName, words: String) -> bool:
	return _localized(who, event, words, 0.0, false) or super(who, event, words)

func said(who, event: StringName, words: String, delay := 0.0) -> bool:
	return _localized(who, event, words, delay, true) or super(who, event, words, delay)

func _voice_of(who) -> String:
	return CHINA_VOICE if china_line else super(who)

func _start(who, line: String, priority: int, then: String) -> void:
	china_line = line.begins_with("cn_")
	super(who, line, priority, then)
	china_line = false

func _deal(who, voice: String, line: String) -> int:
	if voice != CHINA_VOICE:
		return super(who, voice, line)
	var choices: Array = bank_script.shout_slots[line]
	current_take = choices[bank_script.pick(line, choices.size())]
	return current_take

func _stream(voice: String, layer: String) -> AudioStream:
	if voice == CHINA_VOICE:
		if layer.begins_with("dry_") and current_take >= 0:
			return bank_script.shout_streams[current_take]
		return null
	return super(voice, layer)
