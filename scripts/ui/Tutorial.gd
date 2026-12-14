class_name Tutorial
extends CanvasLayer
## First mission guide. Short tips are shown one at a time near the top of the screen and each one moves on
## by itself as soon as the player does what it says. Skip tutorial hides it. H or Show Tutorial in the pause
## menu starts it again. Finishing or skipping is remembered in user://tutorial.cfg so it only appears once.

const SAVE := "user://tutorial.cfg"

var main: Node
var world: GameWorld
var controller: RTSController
var rig: CameraRig
var hud
var steps: Array = []
var i := -1
var waiting_start := false
var panel: PanelContainer
var lbl_count: Label
var lbl_text: Label
var btn_next: Button
var btn_skip: Button
var _t := 0.0
var _cam0 := Vector3.ZERO
var _dist0 := 0.0
var _yaw0 := 0.0
var _homes0 := 0
var _vills0 := 0

static func is_done() -> bool:
	var c := ConfigFile.new()
	if c.load(SAVE) != OK:
		return false
	return bool(c.get_value("tutorial", "done", false))

static func set_done(v: bool) -> void:
	var c := ConfigFile.new()
	c.load(SAVE)
	c.set_value("tutorial", "done", v)
	c.save(SAVE)

func _init() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "Tutorial"

func setup(m: Node, auto_start: bool) -> void:
	main = m
	world = m.world
	controller = m.controller
	rig = m.rig
	hud = m.hud
	_build_steps(int(m.mission.get("id", 1)))
	_build_ui()
	waiting_start = auto_start

func is_running() -> bool:
	return i >= 0

# ------------------------------------------------------------------ the steps
func _build_steps(mission_id: int) -> void:
	steps = [
		{"text": "Welcome to Thornwatch! Here are a few quick tips. Each tip goes away when you do what it says.", "button": "Next"},
		{"text": "Move the camera with the W A S D keys or the arrow keys. Roll the mouse wheel to zoom in and out.", "check": _moved_camera},
		{"text": "Left click on one of your villagers to pick them. A blue ring shows who you picked.", "check": _picked_one_villager},
		{"text": "Now hold down the left mouse button and drag a box around all your people. Let go to pick them all.", "check": _picked_many},
		{"text": "Right click on the ground to make them walk there.", "check": _ordered_move},
		{"text": "Gold comes from the glowing Moonstone Vein. Pick a villager and right click the vein to dig for gold.", "check": _gathering.bind("gold")},
		{"text": "Timber comes from the pine trees. Pick another villager and right click a pine tree to chop it.", "check": _gathering.bind("timber")},
		{"text": "Time to build a home. Pick a villager and press 1 or click the Homestead button. Then left click on open ground to place it.", "check": _placed_homestead},
		{"text": "Each Homestead gives you room for more people. Click your Keep, the big stone castle. Then press T or click Train Villager to make a new villager.", "check": _training},
		{"text": "Raiders with glowing green eyes will come out of the pines. Pick your Lantern Wardens and right click a raider to fight it.", "button": "Next"},
	]
	if mission_id == 1:
		steps.append({"text": "To win, build 6 Homesteads and a Watchhouse. Pick a villager and press 2 to build the Watchhouse. Press H any time to see these tips again. Good luck!", "button": "Let's play"})
	else:
		steps.append({"text": "Your goals are in the Objectives box at the top right. Press H any time to see these tips again. Good luck!", "button": "Let's play"})

func _moved_camera() -> bool:
	if rig.eye_mode:
		return true
	return rig.focus.distance_to(_cam0) > 3.0 or absf(rig.dist - _dist0) > 1.5 or absf(rig.yaw - _yaw0) > 0.3

func _picked_one_villager() -> bool:
	var s: Array = controller.selected
	return s.size() == 1 and s[0] is Villager and s[0].team == Defs.TEAM_PLAYER

func _picked_many() -> bool:
	return controller.own_units().size() >= 2

func _ordered_move() -> bool:
	for u in controller.own_units():
		if u.order == "move" or u.order == "gather" or u.order == "build" or u.order == "attack":
			return true
	return false

func _gathering(kind: String) -> bool:
	for u in world.units:
		if u is Villager and u.alive and u.team == Defs.TEAM_PLAYER and u.order == "gather" and u.res_kind == kind:
			return true
	return false

func _homesteads() -> int:
	var n := 0
	for b in world.buildings:
		if b.alive and b.team == Defs.TEAM_PLAYER and b.kind == "homestead":
			n += 1
	return n

func _villagers() -> int:
	var n := 0
	for u in world.units:
		if u is Villager and u.alive and u.team == Defs.TEAM_PLAYER and not u.captive:
			n += 1
	return n

func _placed_homestead() -> bool:
	return _homesteads() > _homes0

func _training() -> bool:
	if _villagers() > _vills0:
		return true
	for b in world.buildings:
		if b.alive and b.team == Defs.TEAM_PLAYER and not b.queue.is_empty():
			return true
	return false

# ------------------------------------------------------------------ flow
func start() -> void:
	waiting_start = false
	i = 0
	_enter()

func _enter() -> void:
	var s: Dictionary = steps[i]
	lbl_count.text = "Tip %d of %d" % [i + 1, steps.size()]
	lbl_text.text = String(s["text"])
	btn_next.visible = s.has("button")
	btn_next.text = String(s.get("button", "Next"))
	btn_skip.text = "Skip tutorial" if i < steps.size() - 1 else "Close"
	_cam0 = rig.focus
	_dist0 = rig.dist
	_yaw0 = rig.yaw
	_homes0 = _homesteads()
	_vills0 = _villagers()
	_t = 0.0
	panel.visible = true

func advance() -> void:
	if i < 0:
		return
	MusicManager.play_sfx("ui_click")
	i += 1
	if i >= steps.size():
		finish()
	else:
		_enter()

func finish() -> void:
	i = -1
	waiting_start = false
	panel.visible = false
	set_done(true)

func _process(delta: float) -> void:
	if waiting_start:
		if not get_tree().paused and hud.briefing == null and hud.end_panel == null:
			start()
		return
	if i < 0:
		return
	panel.visible = not get_tree().paused
	if get_tree().paused:
		return
	_t += delta
	if _t < 0.15:
		return
	_t = 0.0
	var s: Dictionary = steps[i]
	if s.has("check") and (s["check"] as Callable).call():
		advance()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_H:
		if hud.pause_panel == null and hud.briefing == null and hud.end_panel == null and hud.pw_panel == null:
			start()
			get_viewport().set_input_as_handled()

# ------------------------------------------------------------------ panel
func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = HUD.make_theme()
	add_child(root)
	panel = PanelContainer.new()
	panel.name = "TutorialPanel"
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -300
	panel.offset_right = 300
	panel.offset_top = 64
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", HUD.iron_box(Color(0.05, 0.04, 0.08, 0.94), DuskPalette.AMBER.darkened(0.2)))
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	lbl_count = Label.new()
	lbl_count.add_theme_font_size_override("font_size", 14)
	lbl_count.add_theme_color_override("font_color", DuskPalette.AMBER)
	v.add_child(lbl_count)
	lbl_text = Label.new()
	lbl_text.add_theme_font_size_override("font_size", 20)
	lbl_text.add_theme_color_override("font_color", Color("f2e2ff"))
	lbl_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_text.custom_minimum_size = Vector2(560, 0)
	v.add_child(lbl_text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	btn_skip = Button.new()
	btn_skip.name = "SkipTutorialButton"
	btn_skip.text = "Skip tutorial"
	btn_skip.focus_mode = Control.FOCUS_NONE
	btn_skip.custom_minimum_size = Vector2(140, 36)
	btn_skip.pressed.connect(func():
		MusicManager.play_sfx("ui_click")
		finish())
	row.add_child(btn_skip)
	btn_next = Button.new()
	btn_next.name = "TutorialNextButton"
	btn_next.focus_mode = Control.FOCUS_NONE
	btn_next.custom_minimum_size = Vector2(140, 36)
	btn_next.add_theme_color_override("font_color", DuskPalette.AMBER)
	btn_next.pressed.connect(advance)
	row.add_child(btn_next)
	panel.visible = false
