extends Node
## 联机流畅度优化组件：
## 1. 房主高负载（大兵力/多人混战）时自适应平滑快照节奏，降低压缩 CPU 与上行带宽抖动；
## 2. 房主爆发大量纯表现事件（音效/血迹）时限流，避免阻塞 ENet 可靠控制通道导致指令卡顿；
## 3. 联机中定期清理 1 分钟以上已退场尸体，减少 _scan 与客户端渲染负担；
## 4. 客户端加速 NetSmooth 抖动延迟回落，避免加速器/网络偶发波动后长时间拖慢。

const EV_SOUND := 8
const EV_BLOOD_MIN := 208
const EV_BLOOD_MAX := 210
const PENDING_TRIM_OVER := 64
const MAX_SOUNDS_PER_FLUSH := 10
const MAX_BLOOD_PER_FLUSH := 12
const CORPSE_RETIRE_AGE_S := 42.0
const CORPSE_TRIM_THRESHOLD := 40
const CLIENT_EXTRA_FORGET_US := 45000.0
const CLIENT_MAX_DELAY_US := 320000

var _net: Script
var _last_snap_ms := 0
var _corpse_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 在 NetGame._process 之前执行，便于在 flush/snapshot 前做限流与节拍控制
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
		_tick_client(ng, delta)


func _tick_host(game: Node, ng: Node, delta: float) -> void:
	if not bool(ng.call(&"is_live")):
		return

	# 1. 可靠通道纯表现事件限流（绝不丢弃指令、生成、死亡、爆炸、开火等核心事件）
	var pending: Variant = ng.get("_pending")
	if pending is Array and (pending as Array).size() > PENDING_TRIM_OVER:
		_trim_pending(pending as Array)

	# 2. 大规模对局自适应快照节拍（仅在没有待发事件时微调快照间隔，保证指令零延迟）
	if bool(ng.get("_snap_due")):
		var soldiers: Variant = game.get("soldiers")
		var vehicles: Variant = game.get("vehicles")
		var unit_count: int = (soldiers.size() if soldiers is Array else 0) + (vehicles.size() if vehicles is Array else 0)
		var min_gap_ms := 0
		if unit_count > 380:
			min_gap_ms = 80
		elif unit_count > 220:
			min_gap_ms = 66
		if min_gap_ms > 0:
			var now_ms := Time.get_ticks_msec()
			if _last_snap_ms > 0 and now_ms - _last_snap_ms < min_gap_ms:
				ng.set("_snap_due", false)
			else:
				_last_snap_ms = now_ms
		else:
			_last_snap_ms = Time.get_ticks_msec()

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


func _tick_client(ng: Node, delta: float) -> void:
	var smooth: RefCounted = ng.get("smooth")
	if smooth == null:
		return
	var late_hi: float = float(smooth.get("_late_hi"))
	if late_hi > 40000.0:
		smooth.set("_late_hi", maxf(40000.0, late_hi - CLIENT_EXTRA_FORGET_US * delta))
	var session: Node = _net.get("session")
	var rtt_ms: float = float(session.get("rtt_ms")) if is_instance_valid(session) else 0.0
	var cap_us := CLIENT_MAX_DELAY_US if rtt_ms < 220.0 else 480000
	var cur_delay: int = int(smooth.get("delay_us"))
	if cur_delay > cap_us:
		smooth.set("delay_us", cap_us)
