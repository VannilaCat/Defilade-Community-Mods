extends HeavyArtilleryLauncher

const MISSION_LIMIT := 3
const AIM_SECONDS := 12.0
const RELOAD_SECONDS := 9.0
var air_mission := false

func mission_rounds() -> int:
	return mini(rounds, MISSION_LIMIT)

func fire_air_mission(at: Vector3, radius: float) -> bool:
	if not HowitzerFuze.on():
		return false
	var accepted := fire_mission(at, radius)
	if accepted:
		ShellAirburst.warm(game)
		air_mission = true
	return accepted

func fire_mission(at: Vector3, radius: float, count := 0, _standing := false) -> bool:
	var accepted := super.fire_mission(at, radius, clampi(count if count > 0 else MISSION_LIMIT, 1, MISSION_LIMIT), false)
	if accepted:
		set_meta(&"community_aim_ready", float(game.sim_time) + AIM_SECONDS)
		air_mission = false
	return accepted

func restand(_at: Vector3, _radius: float) -> void:
	clear_mission()

func _auto_target_heavy() -> Vector3:
	# A new salvo requires a new fire order, even when a target remains in range.
	return Vector3.INF

func _end_heavy_mission() -> void:
	clear_mission()
	air_mission = false
	super._end_heavy_mission()

var turret: Node3D
var barrel: Node3D

func _build_turret_rig() -> void:
	pass

func _build_stabilisers() -> void:
	pass

func _tick_deployment(delta: float) -> void:
	super._tick_deployment(delta * 3.0)

func cease() -> bool:
	var was_deployed := deployed_or_deploying()
	var accepted := super.cease()
	air_mission = false
	_redeploy_at = Vector3.INF
	if was_deployed:
		_begin_pack()
	return accepted or was_deployed


func _begin_pack() -> void:
	super._begin_pack()
	# The tracked mount has no outriggers. Clear the motion lock in the same
	# physics step and preserve the pending drive order.
	_stance = Stance.PACKED
	_recover_t = 0.0
	_deploy_f = 0.0
	_set_deployment(0.0)
	if state == State.STOWING:
		state = State.IDLE


func _physics_process(delta: float) -> void:
	if is_instance_valid(veh) and not veh.net_puppet and not veh.dead and veh.has_orders():
		var leaving_reload := state == State.REARM_LOAD or (
			state == State.REARM_DRIVE and veh.order_point().distance_to(_depot) > 4.0
		)
		if leaving_reload:
			var depot := _nearest_fob()
			if depot != null:
				depot.leave_reload_line(self)
			_end_topup()
			_heavy_load_started = false
			_redeploy_at = Vector3.INF
			_return_to = Vector3.INF
			state = State.IDLE
	super._physics_process(delta)


func _tick_heavy_idle(delta: float) -> void:
	if veh.has_orders() and not _own_drive():
		return
	super._tick_heavy_idle(delta)

func _set_deployment(value: float) -> void:
	# NetVehicles has already applied the interpolated authoritative gun angles.
	if is_instance_valid(veh) and veh.net_puppet:
		_apply_lay()
		return
	_yaw = _cur_heavy_yaw
	_elev = lerpf(0.0, _want_heavy_elev, value)
	_apply_lay()

func _apply_lay() -> void:
	if is_instance_valid(turret):
		turret.rotation.y = _yaw
	if is_instance_valid(barrel):
		barrel.rotation.x = -_elev

func round_gap() -> float:
	return RELOAD_SECONDS

func _fire_heavy() -> bool:
	if not super._fire_heavy():
		return false
	_reload_left = round_gap()
	return true

func _steer_round(shell: HeavyArtilleryShell) -> void:
	super._steer_round(shell)
	shell.calibre = 1.12
	if air_mission and HowitzerFuze.on():
		shell.howitzer = true
		shell.air = true
		shell.air_take = ShellAirburst.next_take()

func full_rounds() -> int:
	return 24

func min_sheaf() -> float:
	return 36.0

