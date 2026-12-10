extends Node
## Leave scan, reliable events and snapshot delivery on the same native clock.
## Smooth playback on the guest using the observed packet spacing and jitter.
const EV_SOUND := 8
const EV_BLOOD_MIN := 208
const EV_BLOOD_MAX := 210
const PENDING_TRIM_OVER := 32
const MAX_SOUNDS_PER_FLUSH := 10
const MAX_BLOOD_PER_FLUSH := 12
const CORPSE_RETIRE_AGE_S := 42.0
const CORPSE_TRIM_THRESHOLD := 40

var _net: Script
var _smooth_id := 0
var _snap_count := 0
var _last_arrival := 0
var _gap_us := 50000.0
var _jitter_us := 0.0
var _corpse_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 在 NetGame._process 刷新表现事件前执行。
	process_priority = -20
	_net = load("res://scripts/core/net.gd") as Script


func _process(delta: float) -> void:
	if _net == null:
		return
	var role: int = int(_net.get("role"))
	if role == 0:
		return
	var game := get_tree().current_scene
	if not is_instance_valid(game) or game.get("arena") == null or bool(game.get("_menu_backdrop")):
		return
	var ng := game.get("net_game") as Node
	if not is_instance_valid(ng):
		return

	if bool(_net.call(&"is_host")):
		_tick_host(game, ng, delta)
	elif bool(_net.call(&"is_client")):
		_tick_client(ng)


func _tick_host(game: Node, ng: Node, delta: float) -> void:
	if not bool(ng.call(&"is_live")):
		return

	# 1. 可靠通道纯表现事件限流（绝不丢弃指令、生成、死亡、爆炸、开火等核心事件）
	var pending: Variant = ng.get("_pending")
	if pending is Array and (pending as Array).size() > PENDING_TRIM_OVER:
		_trim_pending(pending as Array)

	# 3. 联机对局中尸体过多时，主动触发原版下沉清理（自动通过 Ev.SINK 同步到全部客户端）
	_corpse_t += delta
	if _corpse_t >= 1.0:
		_corpse_t = 0.0
		var retired: Variant = game.get("retired")
		var retired_at: Variant = game.get("_retired_at")
		var sinking: Variant = game.get("_sinking")
		if retired is Array and retired_at is Dictionary and (retired as Array).size() > CORPSE_TRIM_THRESHOLD:
			var round_t: float = float(game.get("_round_t"))
			var started := 0
			for s in (retired as Array):
				if started >= 6:
					break
				if not is_instance_valid(s) or not (retired_at as Dictionary).has(s):
					continue
				if sinking is Array and (sinking as Array).has(s):
					continue
				if round_t - float(retired_at[s]) >= CORPSE_RETIRE_AGE_S:
					retired_at.erase(s)
					game.call(&"_sink_and_free", s, 1.2, 3.5)
					started += 1


func _trim_pending(pending: Array) -> void:
	var kept: Array = []
	var sounds := 0
	var bloods := 0
	for item in pending:
		if not (item is Array) or (item as Array).size() < 2:
			kept.append(item)
			continue
		var ev: Variant = item[1]
		if not (ev is Array) or (ev as Array).is_empty():
			kept.append(item)
			continue
		var code: int = int(ev[0])
		if code == EV_SOUND:
			sounds += 1
			if sounds > MAX_SOUNDS_PER_FLUSH:
				continue
		elif code >= EV_BLOOD_MIN and code <= EV_BLOOD_MAX:
			bloods += 1
			if bloods > MAX_BLOOD_PER_FLUSH:
				continue
		kept.append(item)
	if kept.size() < pending.size():
		pending.clear()
		pending.append_array(kept)


func _tick_client(ng: Node) -> void:
	var smooth := ng.get("smooth") as RefCounted
	if smooth == null:
		return
	var count := int(ng.get("snaps_read"))
	if smooth.get_instance_id() != _smooth_id or count < _snap_count:
		_smooth_id = smooth.get_instance_id()
		_snap_count = count
		_last_arrival = 0
		_gap_us = 50000.0
		_jitter_us = 0.0
	if count == _snap_count:
		return
	var now := Time.get_ticks_usec()
	if _last_arrival > 0:
		var elapsed := now - _last_arrival
		# Delivery batches share a render frame. Keep their inter-frame wait in
		# the jitter estimate, and divide only for the underlying cadence.
		var gap := clampf(float(elapsed) / float(count - _snap_count), 15000.0, 300000.0)
		_gap_us = lerpf(_gap_us, gap, 0.16)
		var deviation := minf(absf(float(elapsed) - _gap_us), 200000.0)
		_jitter_us = lerpf(_jitter_us, deviation, 0.18)
		# NetSmooth adds its own margin and caps the final display delay.
		# Its decay handles recovery without truncating genuine network lateness.
		var floor_us := clampf(2.0 * _gap_us - 62000.0 + 1.5 * _jitter_us, 0.0, 270000.0)
		if floor_us > float(smooth.get("_late_hi")):
			smooth.set("_late_hi", floor_us)
	_snap_count = count
	_last_arrival = now
