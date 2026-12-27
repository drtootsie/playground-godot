extends Node

signal camera_status_changed(connected: bool)

const JOINT_NAMES := ["head", "left_hand", "right_hand", "left_foot", "right_foot"]
const CAMERA_TIMEOUT_SEC := 1.5

var _udp := PacketPeerUDP.new()
var _video_udp := PacketPeerUDP.new()
var _bound: bool = false
var _video_bound: bool = false
var _last_packet_time: float = -10.0
var _last_video_time: float = -10.0
var camera_connected: bool = false
var low_light_warning: bool = false
var has_video_feed: bool = false
var demo_mode: bool = false
var pose_hz: int = 0
var video_hz: int = 0
var _pose_pkt_count: int = 0
var _video_pkt_count: int = 0
var _hz_timer: float = 0.0
var _demo_time: float = 0.0
var camera_texture: ImageTexture = null
var _video_image := Image.new()

# Normalized (0..1) player joints + target poses for 60Hz interpolation
var players: Array[Dictionary] = []
var _target_players: Array[Dictionary] = []

# Fallback state for mouse / gamepad testing
var _mouse_norm := Vector2(0.5, 0.5)
var _prev_mouse_norm := Vector2(0.5, 0.5)
var _mouse_vel_norm := Vector2.ZERO
var _joy_positions: Array[Vector2] = [Vector2(0.35, 0.55), Vector2(0.65, 0.55)]
var _joy_velocities: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _using_joypad: Array[bool] = [false, false]
var _remote_pos := Vector2(0.5, 0.72)
var _remote_vel := Vector2.ZERO
var _using_remote: bool = false


func _ready() -> void:
	bind_port(GameState.udp_port)
	bind_video_port(GameState.video_port)
	if "--demo" in OS.get_cmdline_user_args():
		demo_mode = true
		GameState.player_count = 2


func bind_port(port: int) -> void:
	if _bound:
		_udp.close()
		_bound = false
	var err := _udp.bind(port, "*")
	_bound = (err == OK)
	if not _bound:
		push_warning("MotionBridge: Failed to bind UDP port %d (err=%d)" % [port, err])


func bind_video_port(port: int) -> void:
	if _video_bound:
		_video_udp.close()
		_video_bound = false
	var err := _video_udp.bind(port, "*")
	_video_bound = (err == OK)
	if not _video_bound:
		push_warning("MotionBridge: Failed to bind Video UDP port %d (err=%d)" % [port, err])


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var dt := maxf(delta, 0.001)

	_poll_udp(now, dt)
	_poll_video(now)
	_interpolate_players(dt)
	if demo_mode:
		_update_demo(dt)
	else:
		_update_fallback(dt)

	has_video_feed = (now - _last_video_time) <= CAMERA_TIMEOUT_SEC
	var is_cam := demo_mode or ((now - _last_packet_time) <= CAMERA_TIMEOUT_SEC)
	_hz_timer += dt
	if _hz_timer >= 1.0:
		pose_hz = roundi(float(_pose_pkt_count) / _hz_timer)
		video_hz = roundi(float(_video_pkt_count) / _hz_timer)
		_pose_pkt_count = 0
		_video_pkt_count = 0
		_hz_timer = 0.0
	if is_cam != camera_connected:
		camera_connected = is_cam
		camera_status_changed.emit(camera_connected)


func _poll_udp(now: float, dt: float) -> void:
	if not _bound:
		return
	var latest_packet: Dictionary = {}
	var got_any := false
	while _udp.get_available_packet_count() > 0:
		var raw := _udp.get_packet().get_string_from_utf8()
		var parsed: Variant = JSON.parse_string(raw)
		if typeof(parsed) == TYPE_DICTIONARY and parsed.has("players"):
			latest_packet = parsed
			got_any = true

	if not got_any:
		return

	_last_packet_time = now
	_pose_pkt_count += 1
	low_light_warning = bool(latest_packet.get("low_light", false))
	var incoming: Array = latest_packet.get("players", [])
	var next_players: Array[Dictionary] = []

	for i in range(mini(incoming.size(), 2)):
		var raw_p: Variant = incoming[i]
		if typeof(raw_p) != TYPE_DICTIONARY:
			continue
		var prev_p: Dictionary = players[i] if i < players.size() else {}
		var entry: Dictionary = {"id": i}
		for joint in JOINT_NAMES:
			var pt_arr: Variant = raw_p.get(joint, null)
			if typeof(pt_arr) == TYPE_ARRAY and pt_arr.size() >= 2:
				var pos := Vector2(clampf(float(pt_arr[0]), 0.0, 1.0), clampf(float(pt_arr[1]), 0.0, 1.0))
				entry[joint] = pos
				var vel_key: String = str(joint) + "_vel"
				if prev_p.has(joint) and prev_p[joint] != null:
					entry[vel_key] = (pos - (prev_p[joint] as Vector2)) / dt
				else:
					entry[vel_key] = Vector2.ZERO
			else:
				entry[joint] = null
				entry[joint + "_vel"] = Vector2.ZERO
		next_players.append(entry)

	_target_players = next_players
	if players.is_empty():
		players = next_players.duplicate(true)


func _interpolate_players(dt: float) -> void:
	if demo_mode or _target_players.is_empty():
		return
	var blend := 1.0 - exp(-18.0 * dt)
	while players.size() < _target_players.size():
		players.append(_target_players[players.size()].duplicate(true))
	if players.size() > _target_players.size():
		players.resize(_target_players.size())
	for i in range(_target_players.size()):
		var tgt: Dictionary = _target_players[i]
		var cur: Dictionary = players[i]
		cur["id"] = tgt["id"]
		for joint in JOINT_NAMES:
			var tpt: Variant = tgt.get(joint, null)
			var cpt: Variant = cur.get(joint, null)
			if tpt is Vector2 and cpt is Vector2:
				var diff: Vector2 = (tpt as Vector2) - (cpt as Vector2)
				if diff.length() > 0.002:
					cur[joint] = (cpt as Vector2).lerp(tpt as Vector2, blend)
			else:
				cur[joint] = tpt
			var cur_vel: Vector2 = cur.get(joint + "_vel", Vector2.ZERO)
			var tgt_vel: Vector2 = tgt.get(joint + "_vel", Vector2.ZERO)
			cur[joint + "_vel"] = cur_vel.lerp(tgt_vel, blend)


func _poll_video(now: float) -> void:
	if not _video_bound or not GameState.show_camera_feed:
		return
	var latest_bytes := PackedByteArray()
	while _video_udp.get_available_packet_count() > 0:
		latest_bytes = _video_udp.get_packet()
	if latest_bytes.is_empty():
		return
	# Cap JPEG decode rate on low-power TVs (max ~20Hz)
	if (now - _last_video_time) < 0.048:
		return
	var err := _video_image.load_jpg_from_buffer(latest_bytes)
	if err == OK:
		if camera_texture == null or camera_texture.get_size() != Vector2(_video_image.get_size()):
			camera_texture = ImageTexture.create_from_image(_video_image)
		else:
			camera_texture.update(_video_image)
		_last_video_time = now
		_video_pkt_count += 1


func _update_demo(dt: float) -> void:
	_demo_time += dt
	var next_players: Array[Dictionary] = []
	var count := GameState.player_count
	for i in range(count):
		var base_x := 0.30 if (count == 2 and i == 0) else (0.70 if count == 2 else 0.50)
		var ph := _demo_time * (2.4 + float(i) * 0.5) + float(i) * 1.7
		var head := Vector2(base_x + sin(ph * 0.6) * 0.14, 0.30 + sin(ph * 1.3) * 0.04)
		var lh := Vector2(clampf(head.x - 0.14 + sin(ph * 2.1) * 0.16, 0.05, 0.95), clampf(0.48 + cos(ph * 2.5) * 0.24, 0.12, 0.88))
		var rh := Vector2(clampf(head.x + 0.14 + cos(ph * 2.3) * 0.16, 0.05, 0.95), clampf(0.46 + sin(ph * 2.7) * 0.24, 0.12, 0.88))
		var lf := Vector2(clampf(head.x - 0.06, 0.05, 0.95), 0.80 - maxf(0.0, sin(ph * 1.8)) * 0.18)
		var rf := Vector2(clampf(head.x + 0.06, 0.05, 0.95), 0.80 - maxf(0.0, cos(ph * 1.8)) * 0.18)
		var prev_p: Dictionary = players[i] if i < players.size() else {}
		var entry: Dictionary = {
			"id": i,
			"head": head,
			"left_hand": lh,
			"right_hand": rh,
			"left_foot": lf,
			"right_foot": rf,
		}
		for joint in JOINT_NAMES:
			var vel_key: String = str(joint) + "_vel"
			if prev_p.has(joint) and prev_p[joint] != null:
				entry[vel_key] = ((entry[joint] as Vector2) - (prev_p[joint] as Vector2)) / dt
			else:
				entry[vel_key] = Vector2.ZERO
		next_players.append(entry)
	players = next_players


func _update_fallback(dt: float) -> void:
	var vp := get_viewport()
	if vp != null:
		var vp_size := vp.get_visible_rect().size
		if vp_size.x > 1.0 and vp_size.y > 1.0:
			var m := vp.get_mouse_position()
			var next_m := Vector2(clampf(m.x / vp_size.x, 0.0, 1.0), clampf(m.y / vp_size.y, 0.0, 1.0))
			_mouse_vel_norm = (next_m - _prev_mouse_norm) / dt
			_prev_mouse_norm = next_m
			_mouse_norm = next_m

	var dpad := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if dpad.length() > 0.1 or Input.is_action_pressed("ui_accept"):
		_using_remote = true
		var move := dpad * 0.90 * dt
		if Input.is_action_pressed("ui_accept"):
			move.y -= 1.15 * dt
		_remote_pos = (_remote_pos + move).clamp(Vector2(0.05, 0.12), Vector2(0.95, 0.88))
		_remote_vel = dpad * 0.90
	else:
		_remote_vel = Vector2.ZERO

	for idx in range(2):
		var ax := Input.get_joy_axis(idx, JOY_AXIS_LEFT_X)
		var ay := Input.get_joy_axis(idx, JOY_AXIS_LEFT_Y)
		var stick := Vector2(ax, ay)
		if stick.length() > 0.22:
			_using_joypad[idx] = true
			var move := stick * 0.95 * dt
			_joy_positions[idx] = (_joy_positions[idx] + move).clamp(Vector2(0.03, 0.05), Vector2(0.97, 0.95))
			_joy_velocities[idx] = stick * 0.95
		else:
			_joy_velocities[idx] = Vector2.ZERO


func get_player_count_detected() -> int:
	return players.size() if camera_connected else GameState.player_count


func needs_step_back() -> bool:
	if not camera_connected or players.is_empty():
		return false
	for p in players:
		var head: Variant = p.get("head", null)
		if head is Vector2 and (head as Vector2).y < 0.10:
			return true
	return false


func get_hand_pointers(viewport_size: Vector2, predict_sec: float = 0.0) -> Array[Dictionary]:
	"""Returns [{player_id, pos, vel, label}] in viewport pixel coordinates."""
	var out: Array[Dictionary] = []
	if camera_connected and not players.is_empty():
		var limit := mini(players.size(), GameState.player_count)
		for i in range(limit):
			var p := players[i]
			for joint in ["left_hand", "right_hand"]:
				var pt: Variant = p.get(joint, null)
				if pt is Vector2:
					var vel_norm: Vector2 = p.get(joint + "_vel", Vector2.ZERO)
					var px_pos := Vector2(pt.x * viewport_size.x, pt.y * viewport_size.y)
					var px_vel := Vector2(vel_norm.x * viewport_size.x, vel_norm.y * viewport_size.y)
					if predict_sec > 0.0:
						px_pos += px_vel.limit_length(1800.0) * predict_sec
					out.append({
						"player_id": i,
						"joint": joint,
						"pos": px_pos,
						"vel": px_vel,
					})
		return out

	# Fallback: Mouse / Gamepad / TV Remote D-Pad pointers
	var p0_pos := _remote_pos if _using_remote else (_joy_positions[0] if _using_joypad[0] else _mouse_norm)
	var p0_vel := _remote_vel if _using_remote else (_joy_velocities[0] if _using_joypad[0] else _mouse_vel_norm)
	out.append({
		"player_id": 0,
		"joint": "right_hand",
		"pos": Vector2(p0_pos.x * viewport_size.x, p0_pos.y * viewport_size.y),
		"vel": Vector2(p0_vel.x * viewport_size.x, p0_vel.y * viewport_size.y),
	})
	if GameState.player_count >= 2:
		var p1_pos := _joy_positions[1]
		var p1_vel := _joy_velocities[1]
		out.append({
			"player_id": 1,
			"joint": "right_hand",
			"pos": Vector2(p1_pos.x * viewport_size.x, p1_pos.y * viewport_size.y),
			"vel": Vector2(p1_vel.x * viewport_size.x, p1_vel.y * viewport_size.y),
		})
	return out


func get_body_colliders(viewport_size: Vector2) -> Array[Dictionary]:
	"""Returns all tracked body points (hands, head, feet) for Keepy Uppy / Star Catcher."""
	var out: Array[Dictionary] = []
	if camera_connected and not players.is_empty():
		var limit := mini(players.size(), GameState.player_count)
		for i in range(limit):
			var p := players[i]
			for joint in JOINT_NAMES:
				var pt: Variant = p.get(joint, null)
				if pt is Vector2:
					var vel_norm: Vector2 = p.get(joint + "_vel", Vector2.ZERO)
					var radius := 36.0 if joint == "head" else 30.0
					out.append({
						"player_id": i,
						"joint": joint,
						"radius": radius,
						"pos": Vector2(pt.x * viewport_size.x, pt.y * viewport_size.y),
						"vel": Vector2(vel_norm.x * viewport_size.x, vel_norm.y * viewport_size.y),
					})
		return out

	# Fallback: hands + virtual head slightly below pointer for easy solo testing
	for hand in get_hand_pointers(viewport_size):
		out.append({
			"player_id": hand["player_id"],
			"joint": "right_hand",
			"radius": 34.0,
			"pos": hand["pos"],
			"vel": hand["vel"],
		})
	return out
