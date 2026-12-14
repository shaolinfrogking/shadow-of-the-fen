extends Node
## Drives Shadow of the Fen through its real menus with Godot input events (mouse clicks, drags,
## right clicks and key presses go through Input.parse_input_event exactly like hardware input).
## Run windowed under xvfb with  -- --uitest

var fails := 0
var checks := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run()

func _scene():
	return get_tree().current_scene

func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func check(label: String, ok: bool, extra: String = "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("UITEST %s  %s  %s" % ["ok  " if ok else "FAIL", label, extra])

func _find(n: String) -> Node:
	return get_tree().root.find_child(n, true, false)

func _move(p: Vector2, mask: int = 0) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.button_mask = mask
	Input.parse_input_event(e)

func _button(p: Vector2, idx: MouseButton, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = p
	e.global_position = p
	e.button_index = idx
	e.pressed = pressed
	if pressed:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if idx == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	Input.parse_input_event(e)

func click(p: Vector2, idx: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	_move(p)
	await _frames(2)
	_button(p, idx, true)
	await _frames(2)
	_button(p, idx, false)
	await _frames(4)

func click_node(n: String) -> bool:
	var c := _find(n) as Control
	if c == null or not c.is_visible_in_tree():
		check("button %s is on screen" % n, false)
		return false
	await click(c.get_global_rect().get_center())
	return true

func drag(a: Vector2, b: Vector2) -> void:
	_move(a)
	await _frames(2)
	_button(a, MOUSE_BUTTON_LEFT, true)
	await _frames(2)
	for i in range(1, 13):
		_move(a.lerp(b, i / 12.0), MOUSE_BUTTON_MASK_LEFT)
		await _frames(1)
	_button(b, MOUSE_BUTTON_LEFT, false)
	await _frames(4)

func key_down(kc: Key, ch: String = "") -> void:
	var e := InputEventKey.new()
	e.keycode = kc
	e.physical_keycode = kc
	e.pressed = true
	if ch != "":
		e.unicode = ch.unicode_at(0)
	Input.parse_input_event(e)

func key_up(kc: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = kc
	e.physical_keycode = kc
	e.pressed = false
	Input.parse_input_event(e)

func key(kc: Key, ch: String = "") -> void:
	key_down(kc, ch)
	await _frames(2)
	key_up(kc)
	await _frames(2)

func type_text(s: String) -> void:
	for ch in s:
		await key(OS.find_keycode_from_string(ch.to_upper()), ch)

var _old_id := 0

func mark_scene() -> void:
	_old_id = _scene().get_instance_id()

func wait_scene(_unused = null) -> void:
	for i in 600:
		await _frames(1)
		var cs = _scene()
		if cs != null and cs.get_instance_id() != _old_id and cs.is_node_ready():
			break
	await _frames(15)

func screen(p: Vector3) -> Vector2:
	return _scene().rig.cam.unproject_position(p)

func on_screen(p: Vector2) -> bool:
	return p.x > 20 and p.x < 1580 and p.y > 80 and p.y < 640

func hold_w_moves_camera() -> bool:
	var rig = _scene().rig
	var before: Vector3 = rig.focus
	key_down(KEY_W)
	await _wait(0.5)
	key_up(KEY_W)
	await _frames(3)
	return rig.focus.distance_to(before) > 0.5

func _run() -> void:
	await _wait(2.0)
	print("UITEST start")
	# ------------------------------------------------ title screen
	var m = _scene()
	check("game launches onto the title screen", m.title != null and m.hud == null)
	check("title plays the calm menu music", MusicManager.state == "menu", MusicManager.current_track())
	await click_node("CreditsButton")
	check("Credits button opens the Credits panel", _find("CreditsPanel") != null)
	await click_node("CloseCredits")
	await _frames(3)
	check("Close button shuts the Credits panel", _find("CreditsPanel") == null)
	await click_node("CreditsButton")
	await key(KEY_ESCAPE)
	await _frames(3)
	check("Esc also shuts the Credits panel", _find("CreditsPanel") == null)
	await click_node("PasswordButton")
	check("Enter Password opens the password dialog on the title", _find("PasswordDialog") != null)
	await key(KEY_ESCAPE)
	await _frames(3)
	check("Esc shuts the title password dialog", _find("PasswordDialog") == null)
	mark_scene()
	await click_node("StartButton")
	await wait_scene()
	m = _scene()
	check("Start Campaign loads Mission 1", m.hud != null and int(m.mission.get("id", 0)) == 1)
	check("Mission 1 briefing is shown and the game waits", m.hud.briefing != null and get_tree().paused)
	await click_node("BeginButton")
	check("Light the lanterns starts the mission", m.hud.briefing == null and not get_tree().paused)
	await _wait(0.5)
	# ------------------------------------------------ box select
	var wardens: Array = m._player_units("warden")
	var r := Rect2(screen(wardens[0].position), Vector2.ZERO)
	for w in wardens:
		r = r.expand(screen(w.position + Vector3(0, 0.6, 0)))
		r = r.expand(screen(w.position))
	r = r.grow(22)
	await drag(r.position, r.end)
	var sel: Array = m.controller.selected
	var all_in := true
	for w in wardens:
		if not sel.has(w):
			all_in = false
	check("left drag box selects the Wardens", all_in and sel.size() >= wardens.size(), "%d selected from a %dx%d box" % [sel.size(), int(r.size.x), int(r.size.y)])
	check("selection card crest shows art", m.hud.crest_tex.texture != null, String(m.hud.crest_tex.texture.resource_path) if m.hud.crest_tex.texture else "")
	# ------------------------------------------------ right click move
	var centre := Vector2.ZERO
	for w in wardens:
		centre += screen(w.position)
	centre /= wardens.size()
	var dest := centre + Vector2(170, 70)
	var starts: Array = []
	for w in wardens:
		starts.append(w.position)
	await click(dest, MOUSE_BUTTON_RIGHT)
	var moving := true
	for w in wardens:
		if w.order != "move":
			moving = false
	check("right click gives the Wardens a move order", moving, String(wardens[0].order))
	await _wait(2.5)
	var moved := 0
	for i in wardens.size():
		if wardens[i].position.distance_to(starts[i]) > 1.5:
			moved += 1
	check("Wardens actually walk to the clicked ground", moved == wardens.size(), "%d of %d moved" % [moved, wardens.size()])
	# ------------------------------------------------ gather orders
	var vills: Array = m._player_units("villager")
	var v = vills[0]
	await click(screen(v.position + Vector3(0, 0.7, 0)))
	sel = m.controller.selected
	check("left click selects a single Villager", sel.size() == 1 and sel[0] is Villager, "%d selected" % sel.size())
	if sel.size() == 1 and sel[0] is Villager:
		v = sel[0]
	var best := Vector2i(-1, -1)
	var bd := INF
	for t in m.world.trees.keys():
		var sp := screen(m.world.tile_center(t) + Vector3(0, 1.0, 0))
		var d: float = m.world.tile_center(t).distance_to(v.position)
		if on_screen(sp) and d < bd:
			bd = d
			best = t
	if best.x >= 0:
		await click(screen(m.world.tile_center(best) + Vector3(0, 2.4, 0)), MOUSE_BUTTON_RIGHT)
		check("right click high on a pine canopy sends the Villager to fell timber", v.order == "gather" and v.res_kind == "timber", "%s %s" % [v.order, v.res_kind])
		v.command_stop()
		await _frames(3)
		await click(screen(m.world.tile_center(best)), MOUSE_BUTTON_RIGHT)
		check("right click on a pine sends the Villager to fell timber", v.order == "gather" and v.res_kind == "timber", "%s %s" % [v.order, v.res_kind])
	else:
		check("a pine is on screen for the gather test", false)
	var mine = m.world.mines[0] if m.world.mines.size() > 0 else null
	var v2 = vills[1]
	if mine and on_screen(screen(mine.center())):
		m.controller.select([])
		await click(screen(v2.position + Vector3(0, 0.7, 0)))
		if m.controller.selected.size() == 1 and m.controller.selected[0] is Villager:
			v2 = m.controller.selected[0]
		await click(screen(mine.center() + Vector3(0, 1.9, 0)), MOUSE_BUTTON_RIGHT)
		check("right click high on the Moonstone Vein crystals sends a Villager to mine gold", v2.order == "gather" and v2.res_kind == "gold", "%s %s" % [v2.order, v2.res_kind])
		v2.command_stop()
		await _frames(3)
		await click(screen(mine.center()), MOUSE_BUTTON_RIGHT)
		check("right click on the Moonstone Vein sends a Villager to mine gold", v2.order == "gather" and v2.res_kind == "gold", "%s %s" % [v2.order, v2.res_kind])
	else:
		check("the Moonstone Vein is on screen for the gold order tests", false)
	# ------------------------------------------------ right click attack
	var wt: Vector2i = m.world.world_to_tile(wardens[0].position)
	var spawn_t: Vector2i = m.world.nearest_walkable(wt + Vector2i(6, 2), wt)
	var raider = m.world.spawn_unit("raider", 1, spawn_t)
	print("UITEST note  a test raider was spawned 6 tiles from the Wardens for the attack order")
	await _wait(0.6)
	r = Rect2(screen(wardens[0].position), Vector2.ZERO)
	for w in wardens:
		if w.alive:
			r = r.expand(screen(w.position + Vector3(0, 0.6, 0)))
			r = r.expand(screen(w.position))
	await drag(r.grow(22).position, r.grow(22).end)
	await click(screen(raider.position + Vector3(0, 0.7, 0)), MOUSE_BUTTON_RIGHT)
	var attacking := 0
	for w in wardens:
		if w.alive and w.target == raider:
			attacking += 1
	check("right click on a raider orders the attack", attacking >= 1, "%d Wardens targeting it" % attacking)
	for i in 30:
		if not raider.alive:
			break
		await _wait(0.5)
	check("the Wardens cut the raider down", not raider.alive)
	# ------------------------------------------------ camera keys work in play (control check)
	check("holding W pans the camera during play", await hold_w_moves_camera())
	# ------------------------------------------------ password by keyboard
	var rig = m.rig
	var focus_before: Vector3 = rig.focus
	var muted_before: bool = MusicManager.muted
	var eye_before: bool = rig.eye_mode
	await key(KEY_P, "p")
	check("P opens the password panel", m.hud.pw_panel != null)
	await type_text("wasdvm")
	check("typing W A S D V M into the box only types letters", m.hud.pw_edit.text == "WASDVM", m.hud.pw_edit.text)
	check("typing did not pan the camera, toggle sound or switch view", rig.focus.distance_to(focus_before) < 0.01 and MusicManager.muted == muted_before and rig.eye_mode == eye_before)
	for i in 6:
		await key(KEY_BACKSPACE)
	await type_text("VESPER")
	mark_scene()
	await key(KEY_ENTER)
	await wait_scene()
	m = _scene()
	check("VESPER and Enter load Mission 2", m.hud != null and int(m.mission.get("id", 0)) == 2, String(m.mission.get("title", "")))
	await key(KEY_P, "p")
	await type_text("NOPE")
	await key(KEY_ENTER)
	var err := String(m.hud.pw_error.text) if m.hud.pw_error else ""
	check("a wrong password shows the inline error and keeps the panel open", err.begins_with("Unknown rune password") and m.hud.pw_panel != null, err)
	await key(KEY_ESCAPE)
	check("Esc closes the password panel", m.hud.pw_panel == null)
	check("the briefing is still waiting underneath", m.hud.briefing != null and get_tree().paused)
	await click_node("BeginButton")
	await _wait(0.3)
	# ------------------------------------------------ pause menu
	await key(KEY_ESCAPE)
	check("Esc opens the Pause menu and pauses the game", m.hud.pause_panel != null and get_tree().paused)
	var t0: float = m.world.elapsed
	check("holding W does not pan the camera while paused", not await hold_w_moves_camera())
	check("the simulation is frozen while paused", is_equal_approx(m.world.elapsed, t0))
	var ms := _find("MusicSlider") as HSlider
	var ss := _find("SfxSlider") as HSlider
	var mr := ms.get_global_rect()
	await click(Vector2(mr.position.x + mr.size.x * 0.3, mr.get_center().y))
	var sr := ss.get_global_rect()
	await click(Vector2(sr.position.x + sr.size.x * 0.7, sr.get_center().y))
	check("music slider sets music volume near 30%", absf(MusicManager.music_volume - 0.3) < 0.06, "%d%%" % int(MusicManager.music_volume * 100))
	check("effects slider sets effects volume near 70%", absf(MusicManager.sfx_volume - 0.7) < 0.06, "%d%%" % int(MusicManager.sfx_volume * 100))
	var cf := ConfigFile.new()
	var loaded := cf.load("user://audio_settings.cfg") == OK
	check("volumes are saved to user://audio_settings.cfg", loaded and absf(float(cf.get_value("audio", "music", -1)) - MusicManager.music_volume) < 0.001 and absf(float(cf.get_value("audio", "sfx", -1)) - MusicManager.sfx_volume) < 0.001)
	await click_node("PausePasswordButton")
	check("Enter Password in the Pause menu opens the password panel", m.hud.pw_panel != null)
	await key(KEY_ESCAPE)
	check("Esc closes the password panel first and leaves the Pause menu open", m.hud.pw_panel == null and m.hud.pause_panel != null and get_tree().paused)
	await click_node("ResumeButton")
	check("Resume closes the Pause menu and the game runs again", m.hud.pause_panel == null and not get_tree().paused)
	await _wait(0.5)
	check("the simulation runs after Resume", m.world.elapsed > t0)
	await key(KEY_ESCAPE)
	check("Esc opens the Pause menu again", m.hud.pause_panel != null)
	await key(KEY_ESCAPE)
	check("Esc closes the Pause menu again", m.hud.pause_panel == null and not get_tree().paused)
	await key(KEY_ESCAPE)
	mark_scene()
	await click_node("TitleButton")
	await wait_scene()
	m = _scene()
	check("Return to Title goes back to the title screen", m.title != null and m.hud == null)
	check("menu music replaces the mission music", MusicManager.state == "menu", MusicManager.current_track())
	check("the game is not left paused", not get_tree().paused)
	MusicManager.set_music_volume(0.8)
	MusicManager.set_sfx_volume(0.9)
	print("UITEST RESULT %d of %d checks passed" % [checks - fails, checks])
	await _wait(0.3)
	await click_node("QuitButton")
