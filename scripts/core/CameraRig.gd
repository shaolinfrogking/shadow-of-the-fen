class_name CameraRig
extends Node3D
## Dual camera. The default low angle tilted RTS view keeps the starry purple sky and horizon
## lanterns in frame while you command the settlement. Press V for the eye level exploration view
## to walk your own streets among cottages, pines and glowing lamps.
##   RTS view   WASD or arrows pan  mouse wheel zoom  Q and E rotate  R and F tilt
##   Eye level  WASD walk  Q and E turn  hold right mouse to look  Shift to hurry

signal mode_changed(eye: bool)

var world: GameWorld
var cam: Camera3D
var eye_mode := false
var focus := Vector3(40, 0, 60)
var yaw := deg_to_rad(20.0)
var dist := 30.0
var tilt := deg_to_rad(30.0)
var look_lift := deg_to_rad(11.0)
var eye_pos := Vector3.ZERO
var eye_yaw := 0.0
var eye_pitch := 0.02
var _look_drag := false
var input_enabled := true
var env: Environment
var base_fog := 0.011
## Smooth blend between the command view and the eye level view (seconds of real time)
const BLEND_TIME := 0.85
var _blend := 1.0
var _from_xf := Transform3D.IDENTITY
var _from_fov := 55.0
var _target_fov := 55.0

func _ready() -> void:
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.fov = 55.0
	cam.near = 0.1
	cam.far = 600.0
	add_child(cam)
	cam.current = true

func setup(w: GameWorld, start: Vector3) -> void:
	world = w
	var we := w.get_parent().get_node_or_null("DuskEnvironment")
	if we:
		env = (we as WorldEnvironment).environment
		base_fog = env.fog_density
	focus = start
	apply()

func set_eye_mode(on: bool, instant: bool = false) -> void:
	if on == eye_mode:
		return
	_from_xf = cam.global_transform
	_from_fov = cam.fov
	_blend = 1.0 if instant else 0.0
	eye_mode = on
	if on:
		eye_pos = focus
		eye_yaw = yaw
		eye_pitch = 0.04
		_target_fov = 70.0
	else:
		focus = Vector3(eye_pos.x, 0, eye_pos.z)
		yaw = eye_yaw
		_target_fov = 55.0
	apply()
	mode_changed.emit(eye_mode)

func toggle_eye() -> void:
	set_eye_mode(not eye_mode)

func blending() -> bool:
	return _blend < 1.0

func _process(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.001)
	if _blend < 1.0:
		_blend = minf(1.0, _blend + minf(real_dt, 0.05) / BLEND_TIME)
	if input_enabled:
		_poll_keys(real_dt)
	apply()

func _poll_keys(dt: float) -> void:
	var mv := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		mv.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		mv.y += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		mv.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		mv.x += 1
	var turn := 0.0
	if Input.is_key_pressed(KEY_Q):
		turn += 1
	if Input.is_key_pressed(KEY_E):
		turn -= 1
	if eye_mode:
		eye_yaw += turn * dt * 1.8
		var speed := 9.0 if Input.is_key_pressed(KEY_SHIFT) else 4.5
		var fwd := Vector3(-sin(eye_yaw), 0, -cos(eye_yaw))
		var right := Vector3(cos(eye_yaw), 0, -sin(eye_yaw))
		eye_pos += (fwd * -mv.y + right * mv.x) * speed * dt
	else:
		yaw += turn * dt * 1.6
		if Input.is_key_pressed(KEY_R):
			tilt = clampf(tilt + dt * 0.8, deg_to_rad(18.0), deg_to_rad(62.0))
		if Input.is_key_pressed(KEY_F):
			tilt = clampf(tilt - dt * 0.8, deg_to_rad(18.0), deg_to_rad(62.0))
		var fwd2 := Vector3(-sin(yaw), 0, -cos(yaw))
		var right2 := Vector3(cos(yaw), 0, -sin(yaw))
		focus += (fwd2 * -mv.y + right2 * mv.x) * (12.0 + dist * 0.9) * dt

func apply() -> void:
	if world == null or cam == null:
		return
	var ws := world.world_size()
	if eye_mode:
		eye_pos.x = clampf(eye_pos.x, 1.0, ws.x - 1.0)
		eye_pos.z = clampf(eye_pos.z, 1.0, ws.y - 1.0)
		eye_pos.y = world.height_at(eye_pos.x, eye_pos.z) + 1.65
		cam.global_transform = Transform3D(Basis.from_euler(Vector3(eye_pitch, eye_yaw, 0)), eye_pos)
	else:
		focus.x = clampf(focus.x, 0.0, ws.x)
		focus.z = clampf(focus.z, 0.0, ws.y)
		focus.y = world.height_at(focus.x, focus.z)
		var back := Vector3(sin(yaw) * cos(tilt), sin(tilt), cos(yaw) * cos(tilt))
		var pos := focus + back * dist
		pos.y = maxf(pos.y, world.height_at(pos.x, pos.z) + 2.0)
		var pitch := -(tilt - look_lift)
		cam.global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0)), pos)
	var target_xf := cam.global_transform
	if _blend < 1.0:
		# Ease in and out, with a gentle lift mid flight so the camera glides over rooftops
		var k := _blend * _blend * (3.0 - 2.0 * _blend)
		var xf := _from_xf.interpolate_with(target_xf, k)
		var lifted := xf.origin + Vector3(0, sin(k * PI) * 3.0, 0)
		lifted.y = maxf(lifted.y, world.height_at(lifted.x, lifted.z) + 1.4)
		cam.global_transform = Transform3D(xf.basis.orthonormalized(), lifted)
		cam.fov = lerpf(_from_fov, _target_fov, k)
	else:
		cam.fov = _target_fov
	if env:
		# Thin the night mist as the command camera pulls back so the map stays readable
		env.fog_density = base_fog if eye_mode else base_fog * clampf(32.0 / dist, 0.25, 1.0)

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		toggle_eye()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if eye_mode and mb.button_index == MOUSE_BUTTON_RIGHT:
			_look_drag = mb.pressed
		elif not eye_mode and mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist = clampf(dist - 2.5, 10.0, 70.0)
		elif not eye_mode and mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist = clampf(dist + 2.5, 10.0, 70.0)
	elif event is InputEventMouseMotion and eye_mode and _look_drag:
		var mm := event as InputEventMouseMotion
		eye_yaw -= mm.relative.x * 0.005
		eye_pitch = clampf(eye_pitch - mm.relative.y * 0.004, -1.2, 1.0)

func ground_point(screen: Vector2):
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	var t := 0.0
	# Start the march where the ray drops below the highest point of the map instead of at the camera
	var top := world.top_height() + 0.5
	if d.y < -0.0001 and o.y > top:
		t = maxf(0.0, (o.y - top) / -d.y - 0.5)
	var prev := o
	while t < 500.0:
		var p := o + d * t
		if p.y <= world.height_at(p.x, p.z):
			var lo := t - 0.5
			var hi := t
			for i in 8:
				var mid := (lo + hi) * 0.5
				var q := o + d * mid
				if q.y <= world.height_at(q.x, q.z):
					hi = mid
				else:
					lo = mid
			return o + d * hi
		prev = p
		t += 0.5
	return null
