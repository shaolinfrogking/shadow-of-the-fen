class_name PerfGovernor
extends Node
## Keeps the frame rate smooth on modest hardware, working with the Graphics autoload.
## Every half second it hands the lantern light budget to the lights nearest the camera (lights outside the
## budget are kept but light nothing, so they cost no extra drawing passes). Every few seconds it checks the
## real frame time. If the average is slower than about 30 frames a second it steps the quality tier down
## (lower 3D resolution, fewer lights). If it stays above about 45 frames a second for a while it steps back
## up, never higher than the level the player picked. Gameplay is never touched, only the picture.

const SLOW_FRAME := 0.0335
const FAST_FRAME := 0.022
const DOWN_WINDOW := 2.5
const UP_WINDOW := 8.0
const ALL_LAYERS := 0xFFFFF

var world: GameWorld
var env: Environment
var level := 0
var verbose := false
var _acc := 0.0
var _frames := 0
var _fast_time := 0.0
var _grace := 4.0
var _budget_t := 0.0
var _probe_t := 0.0
var _probe_frames := 0
var probe := false

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func setup(w: GameWorld, v: bool = false) -> void:
	world = w
	verbose = v
	var we := get_parent().get_node_or_null("DuskEnvironment") as WorldEnvironment
	if we:
		env = we.environment
		Graphics.apply_environment(env)
	if v:
		_grace = 1.0
	probe = WebProbe.enabled
	Graphics.changed.connect(_on_quality_changed)
	_update_budget()

func _on_quality_changed() -> void:
	_acc = 0.0
	_frames = 0
	_fast_time = 0.0
	_grace = 2.0
	_update_budget()

## Hands the light budget to the lanterns nearest the point the camera looks at
func _update_budget() -> void:
	if world == null or not is_instance_valid(world):
		return
	var budget := Graphics.light_budget()
	var cam := get_viewport().get_camera_3d()
	var focus := Vector3.ZERO
	var rig := get_parent().get_node_or_null("CameraRig")
	if rig != null:
		focus = rig.eye_pos if rig.eye_mode else rig.focus
	elif cam:
		focus = cam.global_position
	var cands: Array = []
	for n in get_tree().get_nodes_in_group("dusk_lanterns"):
		var l := n as OmniLight3D
		if l == null or not l.is_inside_tree():
			continue
		if not l.is_visible_in_tree():
			l.light_cull_mask = ALL_LAYERS
			continue
		var p := l.global_position
		cands.append([Vector2(p.x - focus.x, p.z - focus.z).length_squared(), l])
	if cands.size() > budget:
		cands.sort_custom(func(a, b): return a[0] < b[0])
	for i in cands.size():
		var light: OmniLight3D = cands[i][1]
		light.light_cull_mask = ALL_LAYERS if i < budget else 0

func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.001)
	_budget_t += real
	if _budget_t >= 0.5:
		_budget_t = 0.0
		_update_budget()
	if probe:
		_probe_t += real
		_probe_frames += 1
		if _probe_t >= 2.0:
			print("PROBE fps=%.1f tier=%d level=%s scale=%.2f draws=%d objects=%d" % [_probe_frames / _probe_t, Graphics.tier, Graphics.level_name(), Graphics.render_scale(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
			_probe_t = 0.0
			_probe_frames = 0
	if get_tree().paused:
		_acc = 0.0
		_frames = 0
		return
	if _grace > 0.0:
		_grace -= real
		return
	if real > 0.5:
		return
	_acc += real
	_frames += 1
	if _acc < DOWN_WINDOW:
		return
	var avg := _acc / float(_frames)
	if verbose:
		print("GOVERNOR tier %d average frame %.1f ms" % [Graphics.tier, avg * 1000.0])
	if avg > SLOW_FRAME:
		_fast_time = 0.0
		if Graphics.tier > 0:
			print("PerfGovernor stepping down to tier ", Graphics.tier - 1)
			Graphics.set_tier(Graphics.tier - 1)
	elif avg < FAST_FRAME:
		_fast_time += _acc
		if _fast_time >= UP_WINDOW and Graphics.tier < Graphics.cap():
			print("PerfGovernor stepping up to tier ", Graphics.tier + 1)
			Graphics.set_tier(Graphics.tier + 1)
	else:
		_fast_time = 0.0
	level = Graphics.tier
	_acc = 0.0
	_frames = 0
