class_name HUD
extends CanvasLayer
## Minimal weathered dark iron HUD for Shadow of the Fen.
## Top resource bar, objectives, bottom left minimap, bottom centre selection card,
## bottom right build and train commands plus the eye level camera toggle, briefing and end screens.

var main: Node
var world: GameWorld
var controller: RTSController
var rig: CameraRig
var tracker: ObjectiveTracker
var ai: MirekinAI
var mission: Dictionary = {}

var root: Control
var lbl_gold: Label
var lbl_timber: Label
var lbl_supply: Label
var lbl_title: Label
var lbl_obj_short: Label
var lbl_raid: Label
var obj_box: VBoxContainer
var minimap: TextureRect
var mini_img: Image
var mini_tex: ImageTexture
var mini_marker: Control
var card_title: Label
var card_hp: Label
var card_status: Label
var card_bar: ProgressBar
var card_crest: Panel
var cmd_grid: GridContainer
var eye_btn: Button
var sound_btn: Button
var pw_btn: Button
var menu_btn: Button
var pause_panel: Control
var music_slider: HSlider
var sfx_slider: HSlider
var _pause_was_paused := false
var _pause_rig_input := true
var crest_tex: TextureRect
var _crest_cache: Dictionary = {}
var pw_panel: Control
var pw_edit: LineEdit
var pw_error: Label
var _pw_was_paused := false
var _pw_rig_input := true
var lbl_game: Label
var msg_label: Label
var msg_t := 0.0
var briefing: Control
var end_panel: Control
var overlay: Control
var _t := 0.0
var _cmd_buttons: Array = []

const FONT_COL := DuskPalette.UI_TEXT

func _init() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS

func setup(m: Node) -> void:
	main = m
	world = m.world
	controller = m.controller
	rig = m.rig
	tracker = m.tracker
	ai = m.ai
	mission = m.mission
	_build()
	controller.selection_changed.connect(_rebuild_commands)
	tracker.changed.connect(_refresh_objectives)
	world.message.connect(show_message)
	rig.mode_changed.connect(func(_e): _refresh_eye_btn())
	MusicManager.mute_changed.connect(func(_m): _refresh_sound_btn())
	_rebuild_commands()
	_refresh_objectives()
	_refresh_top()
	_update_minimap()
	Graphics.changed.connect(func(): HUD.apply_text_shadows(self))

# ------------------------------------------------------------------ styling
static func iron_box(bg: Color = DuskPalette.UI_BG, border: Color = DuskPalette.UI_BORDER) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(3)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	s.shadow_color = Color(0, 0, 0, 0.55)
	s.shadow_size = 6
	return s

func _theme() -> Theme:
	return make_theme()

## Shared dark iron and amber theme, used by the HUD, title screen and dialogs
static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	t.set_color("font_color", "Label", FONT_COL)
	t.set_color("font_color", "Button", FONT_COL)
	t.set_color("font_hover_color", "Button", Color(1, 0.92, 0.7))
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.42, 0.42))
	t.set_stylebox("panel", "PanelContainer", iron_box())
	t.set_stylebox("normal", "Button", iron_box(Color(0.11, 0.1, 0.14, 0.95), Color(0.3, 0.27, 0.33)))
	t.set_stylebox("hover", "Button", iron_box(Color(0.18, 0.15, 0.22, 0.95), DuskPalette.AMBER.darkened(0.3)))
	t.set_stylebox("pressed", "Button", iron_box(Color(0.25, 0.18, 0.12, 0.95), DuskPalette.AMBER))
	t.set_stylebox("disabled", "Button", iron_box(Color(0.07, 0.07, 0.09, 0.9), Color(0.18, 0.17, 0.2)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("normal", "LineEdit", iron_box(Color(0.03, 0.025, 0.05, 0.98), Color(0.34, 0.31, 0.38)))
	t.set_stylebox("focus", "LineEdit", iron_box(Color(0.04, 0.03, 0.06, 0.98), DuskPalette.AMBER))
	t.set_color("font_color", "LineEdit", DuskPalette.AMBER)
	t.set_color("font_placeholder_color", "LineEdit", Color(0.5, 0.45, 0.42))
	t.set_color("caret_color", "LineEdit", DuskPalette.AMBER)
	t.set_color("selection_color", "LineEdit", Color(0.4, 0.28, 0.1, 0.7))
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.04, 0.07)
	bg.set_corner_radius_all(2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = DuskPalette.AMBER.darkened(0.15)
	fill.set_corner_radius_all(2)
	t.set_stylebox("background", "ProgressBar", bg)
	t.set_stylebox("fill", "ProgressBar", fill)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.05, 0.04, 0.07)
	track.border_color = Color(0.3, 0.27, 0.33)
	track.set_border_width_all(1)
	track.set_corner_radius_all(2)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var trackfill := track.duplicate()
	trackfill.bg_color = DuskPalette.AMBER.darkened(0.25)
	trackfill.border_color = DuskPalette.AMBER.darkened(0.45)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", trackfill)
	t.set_stylebox("grabber_area_highlight", "HSlider", trackfill)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	return t

## Text drop shadows double the 2D draw calls (each shadowed glyph breaks the batch), so on the Low
## graphics level the HUD text is drawn without them. The dark panels keep it readable.
static func text_shadows_on() -> bool:
	return Graphics.tier >= 3

## Puts the drop shadows on or off for every HUD style label under node (after a quality change)
static func apply_text_shadows(node: Node) -> void:
	var on := text_shadows_on()
	for n in node.find_children("*", "Label", true, false):
		if n.has_meta("hud_shadow"):
			if on:
				(n as Label).add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
			else:
				(n as Label).remove_theme_color_override("font_shadow_color")

## Label with the HUD drop shadow, usable from any screen
static func mk_label(text: String, size: int = 16, col: Color = FONT_COL) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.set_meta("hud_shadow", true)
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	if text_shadows_on():
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	return l

func _panel(rect_pos: Vector2, rect_size: Vector2, anchor: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.anchor_left = anchor.x
	p.anchor_right = anchor.x
	p.anchor_top = anchor.y
	p.anchor_bottom = anchor.y
	p.offset_left = rect_pos.x
	p.offset_top = rect_pos.y
	p.offset_right = rect_pos.x + rect_size.x
	p.offset_bottom = rect_pos.y + rect_size.y
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(p)
	return p

func _label(text: String, size: int = 16, col: Color = FONT_COL) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.set_meta("hud_shadow", true)
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	if text_shadows_on():
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	return l

func _gem(col: Color) -> ColorRect:
	var c := ColorRect.new()
	c.color = col
	c.custom_minimum_size = Vector2(10, 10)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return c

# ------------------------------------------------------------------ layout
func _build() -> void:
	root = Control.new()
	root.name = "HUDRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)

	overlay = HealthOverlay.new()
	overlay.hud = self
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(overlay)

	# Top bar
	var top := PanelContainer.new()
	top.anchor_right = 1.0
	top.offset_left = 8
	top.offset_right = -8
	top.offset_top = 6
	top.offset_bottom = 58
	top.add_theme_stylebox_override("panel", _top_bar_style())
	root.add_child(top)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(hb)
	hb.add_child(_gem(DuskPalette.GOLD))
	lbl_gold = _label("Gold 0", 18, DuskPalette.GOLD)
	hb.add_child(lbl_gold)
	hb.add_child(_gem(Color("8a6a46")))
	lbl_timber = _label("Timber 0", 18, Color("e0b98a"))
	hb.add_child(lbl_timber)
	hb.add_child(_gem(DuskPalette.TEAM_PLAYER))
	lbl_supply = _label("Supply 0 of 0", 18, Color("b8ccff"))
	hb.add_child(lbl_supply)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp)
	# Centre header  game title in amber small caps over the mission name
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", -2)
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(hv)
	lbl_game = _label("S H A D O W   O F   T H E   F E N", 12, DuskPalette.AMBER)
	lbl_game.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hv.add_child(lbl_game)
	lbl_title = _label("%s  ·  %s" % [mission.get("number_text", "Mission 1"), mission.get("title", "")], 19, Color("e9d6ff"))
	lbl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hv.add_child(lbl_title)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp2)
	lbl_raid = _label("", 16, DuskPalette.NEON_GREEN.lerp(Color.WHITE, 0.3))
	hb.add_child(lbl_raid)
	lbl_obj_short = _label("", 16, DuskPalette.UI_GOOD)
	hb.add_child(lbl_obj_short)
	menu_btn = Button.new()
	menu_btn.name = "MenuButton"
	menu_btn.text = "Menu  (Esc)"
	menu_btn.custom_minimum_size = Vector2(118, 0)
	menu_btn.tooltip_text = "Pause the game, change volume or return to the title screen"
	menu_btn.pressed.connect(func():
		MusicManager.play_sfx("ui_click")
		open_pause())
	hb.add_child(menu_btn)
	pw_btn = Button.new()
	pw_btn.name = "PasswordTopButton"
	pw_btn.text = "Password  (P)"
	pw_btn.custom_minimum_size = Vector2(130, 0)
	pw_btn.tooltip_text = "Enter a mission password to jump to that mission"
	pw_btn.add_theme_color_override("font_color", DuskPalette.AMBER)
	pw_btn.pressed.connect(func():
		MusicManager.play_sfx("ui_click")
		open_password())
	hb.add_child(pw_btn)

	# Objectives (top right)
	var op := _panel(Vector2(-372, 66), Vector2(364, 10), Vector2(1, 0))
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 4)
	op.add_child(ov)
	ov.add_child(_label("Objectives", 17, Color("e9d6ff")))
	obj_box = VBoxContainer.new()
	ov.add_child(obj_box)

	# Message line
	msg_label = _label("", 20, FONT_COL)
	msg_label.anchor_left = 0.5
	msg_label.anchor_right = 0.5
	msg_label.offset_left = -400
	msg_label.offset_right = 400
	msg_label.offset_top = 70
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(msg_label)

	# Minimap (bottom left)
	var mp := _panel(Vector2(8, -236), Vector2(228, 228), Vector2(0, 1))
	minimap = MinimapRect.new()
	minimap.hud = self
	minimap.custom_minimum_size = Vector2(208, 208)
	minimap.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	minimap.stretch_mode = TextureRect.STRETCH_SCALE
	minimap.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mp.add_child(minimap)
	mini_img = Image.create_empty(world.w, world.h, false, Image.FORMAT_RGBA8)
	mini_tex = ImageTexture.create_from_image(mini_img)
	minimap.texture = mini_tex
	mini_marker = MinimapMarker.new()
	mini_marker.hud = self
	mini_marker.set_anchors_preset(Control.PRESET_FULL_RECT)
	mini_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.add_child(mini_marker)

	# Selection card (bottom centre)
	var cp := _panel(Vector2(-280, -156), Vector2(560, 148), Vector2(0.5, 1))
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 14)
	cp.add_child(ch)
	card_crest = Panel.new()
	card_crest.custom_minimum_size = Vector2(96, 120)
	ch.add_child(card_crest)
	crest_tex = TextureRect.new()
	crest_tex.name = "CrestArt"
	crest_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	crest_tex.offset_left = 4
	crest_tex.offset_top = 4
	crest_tex.offset_right = -4
	crest_tex.offset_bottom = -4
	crest_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	crest_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_crest.add_child(crest_tex)
	var cv := VBoxContainer.new()
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.add_theme_constant_override("separation", 6)
	ch.add_child(cv)
	card_title = _label("Nothing selected", 21, Color("f2e2ff"))
	cv.add_child(card_title)
	card_hp = _label("", 16, DuskPalette.UI_GOOD)
	cv.add_child(card_hp)
	card_status = _label("Drag to select Villagers and Wardens", 15, DuskPalette.UI_TEXT_DIM)
	card_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(card_status)
	card_bar = ProgressBar.new()
	card_bar.custom_minimum_size = Vector2(0, 12)
	card_bar.show_percentage = false
	card_bar.max_value = 1.0
	card_bar.visible = false
	cv.add_child(card_bar)

	# Commands (bottom right)
	var kp := _panel(Vector2(-468, -186), Vector2(460, 178), Vector2(1, 1))
	var kv := VBoxContainer.new()
	kv.add_theme_constant_override("separation", 6)
	kp.add_child(kv)
	cmd_grid = GridContainer.new()
	cmd_grid.columns = 3
	cmd_grid.add_theme_constant_override("h_separation", 6)
	cmd_grid.add_theme_constant_override("v_separation", 6)
	cmd_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	kv.add_child(cmd_grid)
	var view_row := HBoxContainer.new()
	view_row.add_theme_constant_override("separation", 6)
	kv.add_child(view_row)
	eye_btn = Button.new()
	eye_btn.custom_minimum_size = Vector2(0, 38)
	eye_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eye_btn.pressed.connect(func():
		MusicManager.play_sfx("ui_click")
		rig.toggle_eye())
	view_row.add_child(eye_btn)
	sound_btn = Button.new()
	sound_btn.custom_minimum_size = Vector2(150, 38)
	sound_btn.tooltip_text = "Mute or unmute music and sound effects"
	sound_btn.pressed.connect(_toggle_sound)
	view_row.add_child(sound_btn)
	_refresh_eye_btn()
	_refresh_sound_btn()

func _top_bar_style() -> StyleBoxFlat:
	var s := iron_box(Color(0.045, 0.04, 0.07, 0.94), Color(0.36, 0.31, 0.42))
	s.border_width_bottom = 3
	s.border_color = DuskPalette.AMBER.darkened(0.55)
	return s

func _toggle_sound() -> void:
	var was_muted: bool = MusicManager.muted
	if was_muted:
		MusicManager.toggle_mute()
		MusicManager.play_sfx("ui_click")
	else:
		MusicManager.play_sfx("ui_click")
		MusicManager.toggle_mute()
	show_message("Sound off" if MusicManager.muted else "Sound on", FONT_COL)

func _refresh_sound_btn() -> void:
	if sound_btn == null:
		return
	sound_btn.text = "Sound Off  (M)" if MusicManager.muted else "Sound On  (M)"
	sound_btn.add_theme_color_override("font_color", DuskPalette.UI_TEXT_DIM if MusicManager.muted else DuskPalette.AMBER)

## Esc closes the topmost panel first (Password, then Pause), cancels building placement,
## and otherwise opens the Pause menu. Handled here before the camera or unit controls see it.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE):
		return
	if pw_panel != null:
		close_password()
	elif pause_panel != null:
		close_pause()
	elif controller.place_kind != "":
		controller.cancel_place()
	elif briefing != null or end_panel != null:
		return
	else:
		open_pause()
	get_viewport().set_input_as_handled()

func _unhandled_key_input(event: InputEvent) -> void:
	if pw_panel != null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_M:
			_toggle_sound()
			get_viewport().set_input_as_handled()
		elif kc == KEY_P:
			open_password()
			get_viewport().set_input_as_handled()

func _refresh_eye_btn() -> void:
	eye_btn.text = "Command View  (V)" if rig.eye_mode else "Eye Level View  (V)"

# ------------------------------------------------------------------ commands
func _cmd(text: String, cb: Callable, cost: Dictionary = {}, tip: String = "") -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(128, 56)
	b.tooltip_text = tip
	b.set_meta("cost", cost)
	b.disabled = not cost.is_empty() and not world.can_afford(0, cost)
	b.pressed.connect(func(): MusicManager.play_sfx("ui_click"))
	b.pressed.connect(cb)
	cmd_grid.add_child(b)
	_cmd_buttons.append(b)

func _rebuild_commands() -> void:
	for c in cmd_grid.get_children():
		c.queue_free()
	_cmd_buttons.clear()
	var units := controller.own_units()
	var has_vill := false
	for u in units:
		if u is Villager:
			has_vill = true
	var b := controller.selected_building()
	if has_vill:
		for kind in ["homestead", "watchhouse"]:
			var d: Dictionary = Defs.BUILDINGS[kind]
			var key := "1" if kind == "homestead" else "2"
			var place_cb := func(): controller.begin_place(kind)
			_cmd("%s (%s)\n%s" % [d["name"], key, Defs.cost_text(d)], place_cb, d, String(d["blurb"]))
	if b and b.team == Defs.TEAM_PLAYER and b.complete:
		for k in b.stats.get("trains", []):
			var ud: Dictionary = Defs.UNITS[k]
			var train_cb := func(): _train(b, k)
			_cmd("Train %s (T)\n%s" % [ud["name"], Defs.cost_text(ud)], train_cb, ud, String(ud["blurb"]))
		if not b.queue.is_empty():
			var cancel_cb := func(): _cancel(b)
			_cmd("Cancel last", cancel_cb)
	if not units.is_empty():
		var stop_cb := func(): _stop_all()
		_cmd("Stop (X)", stop_cb)
	_update_card()

func _train(b: Building, k: String) -> void:
	var err: String = b.queue_unit(k)
	if err != "":
		show_message(err, DuskPalette.UI_WARN)
	_rebuild_commands()

func _cancel(b: Building) -> void:
	b.cancel_last()
	_rebuild_commands()

func _stop_all() -> void:
	for u in controller.own_units():
		u.command_stop()

func _refresh_affordability() -> void:
	for b in _cmd_buttons:
		if is_instance_valid(b):
			var cost: Dictionary = b.get_meta("cost", {})
			b.disabled = not cost.is_empty() and not world.can_afford(0, cost)

# ------------------------------------------------------------------ refresh
func _process(delta: float) -> void:
	if msg_t > 0.0:
		msg_t -= delta / maxf(Engine.time_scale, 0.001)
		msg_label.modulate.a = clampf(msg_t, 0.0, 1.0)
	_t += delta
	if _t >= 0.25:
		_t = 0.0
		_refresh_top()
		_update_card()
		_update_minimap()
		_refresh_affordability()
	# Health bars and the camera marker only repaint when there is something to show or something moved
	_bars_t += delta
	if _bars_t >= 0.1:
		_bars_t = 0.0
		_bars_needed = _any_bar_needed()
	if _bars_needed or overlay.had_content or controller.dragging or not controller.selected.is_empty():
		overlay.queue_redraw()
	var mk_pos: Vector3 = rig.eye_pos if rig.eye_mode else rig.focus
	var mk_yaw: float = rig.eye_yaw if rig.eye_mode else rig.yaw
	var mk_sig := Vector3(mk_pos.x + (1000.0 if rig.eye_mode else 0.0), mk_pos.z, mk_yaw)
	if mk_sig != _marker_sig:
		_marker_sig = mk_sig
		mini_marker.queue_redraw()

var _bars_t := 0.0
var _bars_needed := true
var _marker_sig := Vector3(INF, 0, 0)
var _mini_base := PackedByteArray()
var _mini_rgb := PackedFloat32Array()
var _mini_fb := PackedInt32Array()
var _mini_trees := -1

func _any_bar_needed() -> bool:
	for u in world.units:
		if u.alive and (u.hp < u.max_hp or u.captive):
			return true
	for b in world.buildings:
		if b.alive and (b.hp < b.max_hp or not b.complete):
			return true
	return false

func _refresh_top() -> void:
	lbl_gold.text = "Gold %d" % int(world.res[0]["gold"])
	lbl_timber.text = "Timber %d" % int(world.res[0]["timber"])
	lbl_supply.text = "Supply %d of %d" % [world.supply_used(0), world.supply_cap(0)]
	var raid := ai.time_to_next_raid() if ai else -1.0
	if raid >= 0.0 and raid < 60.0:
		lbl_raid.text = "Raiders stir  %d s" % int(raid)
	else:
		lbl_raid.text = ""
	var parts: Array = []
	for o in tracker.objectives:
		if o.has("short"):
			parts.append("%s %d of %d" % [o["short"], int(o["progress"]), int(o["count"])])
	lbl_obj_short.text = "   ".join(parts)

func _refresh_objectives() -> void:
	for c in obj_box.get_children():
		c.queue_free()
	for o in tracker.objectives:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var done: bool = o["done"]
		row.add_child(_gem(DuskPalette.UI_GOOD if done else (DuskPalette.AMBER if o["required"] else Color("9b7ad8"))))
		var txt := String(o["text"])
		if int(o["count"]) > 1:
			txt += "  %d of %d" % [int(o["progress"]), int(o["count"])]
		if not o["required"]:
			txt = "Bonus  " + txt
		var l := _label(txt, 15, DuskPalette.UI_GOOD if done else FONT_COL)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(310, 0)
		row.add_child(l)
		obj_box.add_child(row)
	_refresh_top()

## Only swaps the crest frame style when it actually changes. Setting a theme override every refresh made
## the whole card relayout four times a second.
var _crest_style_key := ""

func _set_crest_style(key: String, s: StyleBoxFlat) -> void:
	if key == _crest_style_key:
		return
	_crest_style_key = key
	card_crest.add_theme_stylebox_override("panel", s)

func _update_card() -> void:
	var sel: Array = controller.selected
	var crest_style := iron_box(Color(0.08, 0.07, 0.11), DuskPalette.UI_BORDER)
	card_bar.visible = false
	if sel.is_empty():
		card_title.text = "Nothing selected"
		card_hp.text = ""
		card_status.text = "Drag a box to select your people. Right click to move, mine, fell pine, build or attack."
		_set_crest_style("none", crest_style)
		crest_tex.texture = _crest("none")
		return
	if sel.size() == 1:
		var e = sel[0]
		if not is_instance_valid(e):
			return
		card_title.text = e.display_name()
		card_hp.text = "Health %d of %d" % [int(e.hp), int(e.max_hp)]
		card_status.text = e.status()
		var tc := DuskPalette.team_color(e.team)
		crest_style.bg_color = tc.darkened(0.7)
		crest_style.border_color = tc
		_set_crest_style("team%d" % e.team, crest_style)
		crest_tex.texture = _crest(String(e.kind))
		if e is Building:
			if not e.complete:
				card_bar.visible = true
				card_bar.value = e.progress
			elif not e.queue.is_empty():
				card_bar.visible = true
				card_bar.value = e.train_fraction()
		return
	var counts := {}
	for e in sel:
		if is_instance_valid(e):
			counts[e.display_name()] = int(counts.get(e.display_name(), 0)) + 1
	var parts: Array = []
	for k in counts.keys():
		parts.append("%d %s" % [counts[k], k])
	card_title.text = "%d selected" % sel.size()
	card_hp.text = ""
	card_status.text = " and ".join(parts) if parts.size() <= 2 else "  ".join(parts)
	crest_style.border_color = DuskPalette.TEAM_PLAYER
	_set_crest_style("group", crest_style)
	var kinds := {}
	for e in sel:
		if is_instance_valid(e):
			kinds[String(e.kind)] = true
	crest_tex.texture = _crest(kinds.keys()[0] if kinds.size() == 1 else "group")

## Pixel crest art for the selection card, one per unit and building kind
func _crest(key: String) -> Texture2D:
	if _crest_cache.has(key):
		return _crest_cache[key]
	var path := "res://assets/ui/crests/%s.png" % key
	if not ResourceLoader.exists(path):
		path = "res://assets/ui/crests/none.png"
	var tex: Texture2D = load(path)
	_crest_cache[key] = tex
	return tex

const MINI_COLS := {
	Defs.Tile.GRASS: Color("2c4a3a"), Defs.Tile.ROAD: Color("7a7890"), Defs.Tile.FOREST: Color("10281c"),
	Defs.Tile.WATER: Color("2a8ab8"), Defs.Tile.MINE: Color("3dff9a"), Defs.Tile.BUILDING: Color("555555"),
	Defs.Tile.BRIDGE: Color("8a6a46"), Defs.Tile.MIRE: Color("2c3a1c"), Defs.Tile.DIRT: Color("4a3a2e")}

func _update_minimap() -> void:
	# The terrain layer is cached as raw bytes. Per tile colours are rebuilt only when a tree is felled and a
	# tile is only repainted when its shroud value changed, so a refresh mostly copies bytes and then stamps
	# the buildings and units on top.
	var n := world.w * world.h
	if _mini_trees != world.trees.size() or _mini_rgb.size() != n * 3:
		_mini_trees = world.trees.size()
		_mini_rgb.resize(n * 3)
		for y in world.h:
			for x in world.w:
				var i0 := y * world.w + x
				var c: Color = MINI_COLS.get(world.tiles[i0], Color.BLACK)
				if world.tiles[i0] == Defs.Tile.FOREST and not world.trees.has(Vector2i(x, y)):
					c = Color("1f3326")
				_mini_rgb[i0 * 3] = c.r
				_mini_rgb[i0 * 3 + 1] = c.g
				_mini_rgb[i0 * 3 + 2] = c.b
		_mini_fb.resize(n)
		_mini_fb.fill(-1)
		_mini_base.resize(n * 4)
	var use_fog := world.fog != null and world.fog.enabled
	var fbytes: PackedByteArray = world.fog.bytes if use_fog else PackedByteArray()
	for i in n:
		var fb := fbytes[i] if use_fog else 255
		if fb == _mini_fb[i]:
			continue
		_mini_fb[i] = fb
		var f := minf(float(fb) / 255.0 * 1.2, 1.0)
		var o := i * 4
		var o3 := i * 3
		_mini_base[o] = int((0.02 + (_mini_rgb[o3] - 0.02) * f) * 255.0 + 0.5)
		_mini_base[o + 1] = int((0.015 + (_mini_rgb[o3 + 1] - 0.015) * f) * 255.0 + 0.5)
		_mini_base[o + 2] = int((0.05 + (_mini_rgb[o3 + 2] - 0.05) * f) * 255.0 + 0.5)
		_mini_base[o + 3] = 255
	mini_img.set_data(world.w, world.h, false, Image.FORMAT_RGBA8, _mini_base)
	for b in world.buildings:
		if not b.alive or not b.visible:
			continue
		var bc := DuskPalette.TEAM_PLAYER if b.team == 0 else DuskPalette.TEAM_ENEMY
		for y in b.size:
			for x in b.size:
				mini_img.set_pixel(b.origin.x + x, b.origin.y + y, bc)
	for u in world.units:
		if not u.alive or not u.visible:
			continue
		var t := world.world_to_tile(u.position)
		if world.in_bounds(t):
			var uc := Color(0.7, 0.9, 1.0) if u.team == 0 else DuskPalette.NEON_GREEN
			if u.selected:
				uc = Color.WHITE
			mini_img.set_pixel(t.x, t.y, uc)
	mini_tex.update(mini_img)

func show_message(text: String, col: Color = FONT_COL) -> void:
	msg_label.text = text
	msg_label.add_theme_color_override("font_color", col)
	msg_t = 4.0
	msg_label.modulate.a = 1.0

# ------------------------------------------------------------------ briefing and end
func _modal(w: float, h: float) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.0, 0.03, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	var p := PanelContainer.new()
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -w / 2
	p.offset_right = w / 2
	p.offset_top = -h / 2
	p.offset_bottom = h / 2
	p.add_theme_stylebox_override("panel", iron_box(Color(0.05, 0.04, 0.08, 0.97), DuskPalette.AMBER.darkened(0.35)))
	dim.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	return v

# ------------------------------------------------------------------ pause menu
func open_pause() -> void:
	if pause_panel != null or briefing != null or end_panel != null:
		return
	if controller.place_kind != "":
		controller.cancel_place()
	_pause_was_paused = get_tree().paused
	_pause_rig_input = rig.input_enabled
	get_tree().paused = true
	rig.input_enabled = false
	var v := _modal(480, 500)
	pause_panel = v.get_parent().get_parent()
	pause_panel.name = "PauseMenu"
	v.add_child(_label("SHADOW OF THE FEN", 14, DuskPalette.AMBER))
	v.add_child(_label("Paused", 30, Color("f2e2ff")))
	var resume := _menu_button("Resume", "ResumeButton")
	resume.pressed.connect(close_pause)
	v.add_child(resume)
	music_slider = _volume_row(v, "Music Volume", "MusicSlider", MusicManager.music_volume, func(x: float): MusicManager.set_music_volume(x))
	sfx_slider = _volume_row(v, "Sound Effects Volume", "SfxSlider", MusicManager.sfx_volume, func(x: float):
		MusicManager.set_sfx_volume(x)
		MusicManager.play_sfx("ui_click"))
	var gfx := _menu_button("Graphics  " + Graphics.level_name(), "PauseGraphicsButton")
	gfx.pressed.connect(func():
		Graphics.cycle_level()
		gfx.text = "Graphics  " + Graphics.level_name())
	v.add_child(gfx)
	var pwb := _menu_button("Enter Password", "PausePasswordButton")
	pwb.add_theme_color_override("font_color", DuskPalette.AMBER)
	pwb.pressed.connect(open_password)
	v.add_child(pwb)
	var tut := _menu_button("Show Tutorial  (H)", "TutorialButton")
	tut.pressed.connect(func():
		close_pause()
		if main.tutorial:
			main.tutorial.start())
	v.add_child(tut)
	var tb := _menu_button("Return to Title", "TitleButton")
	tb.pressed.connect(func(): main.return_to_title())
	v.add_child(tb)

func _menu_button(text: String, node_name: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(func(): MusicManager.play_sfx("ui_click"))
	return b

func _volume_row(v: VBoxContainer, text: String, node_name: String, value: float, cb: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var l := _label(text, 16, FONT_COL)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var pct := _label("%d%%" % int(round(value * 100.0)), 16, DuskPalette.AMBER)
	pct.custom_minimum_size = Vector2(52, 0)
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(pct)
	var s := HSlider.new()
	s.name = node_name
	s.min_value = 0
	s.max_value = 100
	s.step = 1
	s.value = round(value * 100.0)
	s.custom_minimum_size = Vector2(0, 26)
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(func(x: float):
		pct.text = "%d%%" % int(x)
		cb.call(x / 100.0))
	v.add_child(s)
	return s

func close_pause() -> void:
	if pause_panel == null:
		return
	if pw_panel != null:
		close_password()
	pause_panel.queue_free()
	pause_panel = null
	music_slider = null
	sfx_slider = null
	get_tree().paused = _pause_was_paused
	rig.input_enabled = _pause_rig_input

# ------------------------------------------------------------------ password entry
func open_password() -> void:
	if pw_panel != null:
		return
	_pw_was_paused = get_tree().paused
	_pw_rig_input = rig.input_enabled
	get_tree().paused = true
	rig.input_enabled = false
	var v := _modal(520, 330)
	pw_panel = v.get_parent().get_parent()
	v.add_child(_label("PASSWORD", 15, DuskPalette.AMBER))
	v.add_child(_label("Speak the rune word", 28, Color("f2e2ff")))
	var info := _label("Type the password for any mission to jump straight to it. Capital letters do not matter.", 15, DuskPalette.UI_TEXT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(480, 0)
	v.add_child(info)
	pw_edit = LineEdit.new()
	pw_edit.placeholder_text = "Type a rune password"
	pw_edit.max_length = 16
	pw_edit.custom_minimum_size = Vector2(0, 48)
	pw_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	pw_edit.add_theme_font_size_override("font_size", 26)
	pw_edit.text_changed.connect(_pw_changed)
	pw_edit.text_submitted.connect(func(_t): pw_try())
	pw_edit.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventKey and ev.pressed and (ev as InputEventKey).keycode == KEY_ESCAPE:
			pw_edit.accept_event()
			close_password())
	v.add_child(pw_edit)
	pw_error = _label("", 16, DuskPalette.UI_WARN)
	pw_error.custom_minimum_size = Vector2(0, 24)
	pw_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pw_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(pw_error)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var go := Button.new()
	go.text = "Load Mission"
	go.custom_minimum_size = Vector2(0, 46)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.pressed.connect(pw_try)
	row.add_child(go)
	var cancel := Button.new()
	cancel.text = "Cancel  (Esc)"
	cancel.custom_minimum_size = Vector2(160, 46)
	cancel.pressed.connect(func():
		MusicManager.play_sfx("ui_click")
		close_password())
	row.add_child(cancel)
	pw_edit.grab_focus.call_deferred()

func _pw_changed(t: String) -> void:
	var up := t.to_upper()
	if up != t:
		var c := pw_edit.caret_column
		pw_edit.text = up
		pw_edit.caret_column = c
	pw_error.text = ""

func pw_try() -> void:
	if pw_edit == null:
		return
	var n := CampaignManager.resolve_password(pw_edit.text)
	if n < 0:
		pw_error.text = "Unknown rune password, check the spelling and try again"
		pw_edit.grab_focus.call_deferred()
		pw_edit.select_all.call_deferred()
		return
	MusicManager.play_sfx("ui_click")
	var code := pw_edit.text
	close_password(false)
	main.load_password(code)

func close_password(restore: bool = true) -> void:
	if pw_panel == null:
		return
	pw_panel.queue_free()
	pw_panel = null
	pw_edit = null
	pw_error = null
	if restore:
		get_tree().paused = _pw_was_paused
		rig.input_enabled = _pw_rig_input

func show_briefing() -> void:
	var v := _modal(760, 560)
	briefing = v.get_parent().get_parent()
	v.add_child(_label(String(CampaignManager.campaign.get("title", "Shadow of the Fen")).to_upper(), 15, DuskPalette.AMBER))
	v.add_child(_label("%s  %s" % [mission.get("number_text", ""), mission.get("title", "")], 28, Color("f2e2ff")))
	v.add_child(_label(String(mission.get("act", "")), 16, Color("b9a2e8")))
	for para in mission.get("briefing", []):
		var l := _label(String(para), 16, FONT_COL)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(720, 0)
		v.add_child(l)
	v.add_child(_label("Objectives", 18, DuskPalette.UI_GOOD))
	for o in tracker.objectives:
		v.add_child(_label(("     " if o["required"] else "     Bonus  ") + String(o["text"]), 16, FONT_COL))
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 10)
	v.add_child(brow)
	var go := Button.new()
	go.name = "BeginButton"
	go.text = "Light the lanterns"
	go.custom_minimum_size = Vector2(0, 48)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.pressed.connect(func(): MusicManager.play_sfx("ui_click"))
	go.pressed.connect(_begin)
	brow.add_child(go)
	var have_pw := Button.new()
	have_pw.text = "Have a password?"
	have_pw.custom_minimum_size = Vector2(200, 48)
	have_pw.add_theme_color_override("font_color", DuskPalette.AMBER)
	have_pw.pressed.connect(func():
		MusicManager.play_sfx("ui_click")
		open_password())
	brow.add_child(have_pw)

func _begin() -> void:
	if briefing:
		briefing.queue_free()
		briefing = null
	get_tree().paused = false

func show_end(won: bool, reason: String) -> void:
	if won:
		_show_mission_complete()
	else:
		_show_end_panel(false, reason)

## Shows the Mission Complete screen with the level-relevant illustration (loaded on demand so boot stays fast)
## before transitioning to the Victory Password screen.
func _show_mission_complete() -> void:
	if end_panel and is_instance_valid(end_panel):
		end_panel.queue_free()
	var mid := int(mission.get("id", 1))
	var v := _modal(660, 520)
	end_panel = v.get_parent().get_parent()
	(end_panel as ColorRect).color = Color(0.01, 0.0, 0.03, 0.56)
	var hdr := _label("Mission %d Complete" % mid, 34, DuskPalette.AMBER)
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hdr)
	var mtitle := _label(String(mission.get("title", "")), 20, DuskPalette.UI_TEXT)
	mtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(mtitle)
	var img_path := "res://assets/ui/victory/mission_%02d.jpg" % clampi(mid, 1, 12)
	var tex: Texture2D = ResourceLoader.load(img_path) as Texture2D
	if tex:
		var frame := PanelContainer.new()
		frame.add_theme_stylebox_override("panel", iron_box(Color(0.03, 0.025, 0.05, 0.98), DuskPalette.AMBER))
		v.add_child(frame)
		var tr := TextureRect.new()
		tr.name = "MissionCompleteImage"
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(580, 290)
		frame.add_child(tr)
	var l := _label(String(mission.get("victory_text", "")), 16, FONT_COL)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(600, 0)
	v.add_child(l)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(hb)
	var cont := Button.new()
	cont.name = "ContinueVictoryButton"
	cont.text = "Continue"
	cont.custom_minimum_size = Vector2(220, 44)
	cont.add_theme_color_override("font_color", DuskPalette.AMBER)
	cont.pressed.connect(func():
		MusicManager.play_sfx("ui_click")
		_show_end_panel(true, ""))
	hb.add_child(cont)
	cont.grab_focus()

func _show_end_panel(won: bool, reason: String) -> void:
	if end_panel and is_instance_valid(end_panel):
		end_panel.queue_free()
	var mid := int(mission.get("id", 1))
	var last := mid >= CampaignManager.mission_count()
	var v := _modal(640, (340 if last else 400) if won else 300)
	end_panel = v.get_parent().get_parent()
	# a lighter veil on the end screen so the battlefield stays visible behind the result
	(end_panel as ColorRect).color = Color(0.01, 0.0, 0.03, 0.36)
	v.add_child(_label("Victory" if won else "Defeat", 40, DuskPalette.UI_GOOD if won else DuskPalette.UI_WARN))
	var l := _label(String(mission.get("victory_text", "")) if won else reason, 17, FONT_COL)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(600, 0)
	v.add_child(l)
	if won and not last:
		var nxt_pw := CampaignManager.get_password_for_mission(mid + 1)
		var tag := _label("Next Mission Password", 16, DuskPalette.UI_TEXT_DIM)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(tag)
		var plate := PanelContainer.new()
		plate.add_theme_stylebox_override("panel", iron_box(Color(0.03, 0.025, 0.05, 0.98), DuskPalette.AMBER))
		v.add_child(plate)
		var code := _label(nxt_pw, 46, DuskPalette.AMBER)
		code.name = "NextPassword"
		code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		code.add_theme_color_override("font_shadow_color", Color(1.0, 0.55, 0.1, 0.55))
		code.add_theme_constant_override("shadow_offset_x", 0)
		code.add_theme_constant_override("shadow_offset_y", 0)
		code.add_theme_constant_override("outline_size", 2)
		code.add_theme_color_override("font_outline_color", Color(0.45, 0.22, 0.02))
		plate.add_child(code)
		var note := _label("Write this down to resume from Mission %d next time" % (mid + 1), 15, DuskPalette.UI_TEXT)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(note)
	elif won and last:
		var fin := _label("The Black Mire Citadel has fallen and the Fenmarch sleeps beneath the lantern light. Campaign complete.", 18, DuskPalette.AMBER)
		fin.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fin.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fin.custom_minimum_size = Vector2(600, 0)
		v.add_child(fin)
		var note2 := _label("All 12 mission passwords work at any time, so enter one with the Password button to replay any chapter", 15, DuskPalette.UI_TEXT)
		note2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note2.custom_minimum_size = Vector2(600, 0)
		v.add_child(note2)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	v.add_child(hb)
	var retry := Button.new()
	retry.text = "Play again"
	retry.custom_minimum_size = Vector2(150, 44)
	retry.pressed.connect(func():
		MusicManager.play_sfx("ui_click")
		main.restart_mission(int(mission.get("id", 1))))
	hb.add_child(retry)
	var pwb := Button.new()
	pwb.text = "Password"
	pwb.custom_minimum_size = Vector2(150, 44)
	pwb.add_theme_color_override("font_color", DuskPalette.AMBER)
	pwb.pressed.connect(func():
		MusicManager.play_sfx("ui_click")
		open_password())
	hb.add_child(pwb)
	var ttl := Button.new()
	ttl.text = "Title"
	ttl.custom_minimum_size = Vector2(100, 44)
	ttl.pressed.connect(func():
		MusicManager.play_sfx("ui_click")
		main.return_to_title())
	hb.add_child(ttl)
	if won and int(mission.get("id", 1)) < CampaignManager.mission_count():
		var nxt := Button.new()
		nxt.text = "Next mission"
		nxt.custom_minimum_size = Vector2(160, 44)
		nxt.pressed.connect(func():
			MusicManager.play_sfx("ui_click")
			main.restart_mission(int(mission.get("id", 1)) + 1))
		hb.add_child(nxt)

# ------------------------------------------------------------------ inner controls
class HealthOverlay:
	extends Control
	var hud
	var had_content := false

	func _draw() -> void:
		had_content = false
		if hud == null or hud.rig.eye_mode:
			return
		var cam: Camera3D = hud.rig.cam
		var world: GameWorld = hud.world
		for u in world.units:
			if not u.alive or not u.visible:
				continue
			if not u.selected and u.hp >= u.max_hp and not u.captive:
				continue
			var p: Vector3 = u.position + Vector3(0, 2.0, 0)
			if cam.is_position_behind(p):
				continue
			var s := cam.unproject_position(p)
			_bar(s, 36.0, u.hp / u.max_hp, u.team)
		for b in world.buildings:
			if not b.alive or not b.visible:
				continue
			if not b.selected and b.hp >= b.max_hp and b.complete:
				continue
			var p2: Vector3 = b.position + Vector3(0, 5.5, 0)
			if cam.is_position_behind(p2):
				continue
			var s2 := cam.unproject_position(p2)
			_bar(s2, 70.0, b.hp / b.max_hp, b.team)
			if not b.complete:
				draw_rect(Rect2(s2 + Vector2(-35, 8), Vector2(70.0 * b.progress, 4)), DuskPalette.AMBER)
		var c = hud.controller
		if c.dragging:
			had_content = true
			var r := Rect2(c.drag_start, c.drag_now - c.drag_start).abs()
			draw_rect(r, Color(0.45, 0.95, 1.0, 0.08), true)
			draw_rect(r, Color(0.45, 0.95, 1.0, 0.8), false, 1.5)

	func _bar(s: Vector2, w: float, f: float, team: int) -> void:
		had_content = true
		var r := Rect2(s + Vector2(-w / 2, 0), Vector2(w, 6))
		draw_rect(r.grow(1), Color(0, 0, 0, 0.85))
		var col := Color(0.35, 0.95, 0.55) if team == 0 else Color(0.95, 0.3, 0.25)
		if f < 0.35:
			col = Color(1.0, 0.5, 0.2)
		draw_rect(Rect2(r.position, Vector2(w * clampf(f, 0, 1), 6)), col)

class MinimapRect:
	extends TextureRect
	var hud

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_jump(event.position)
		elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_jump(event.position)

	func _jump(p: Vector2) -> void:
		var ws: Vector2 = hud.world.world_size()
		var f := p / size
		if hud.rig.eye_mode:
			hud.rig.eye_pos = Vector3(f.x * ws.x, 0, f.y * ws.y)
		else:
			hud.rig.focus = Vector3(f.x * ws.x, 0, f.y * ws.y)

class MinimapMarker:
	extends Control
	var hud

	func _draw() -> void:
		if hud == null:
			return
		var ws: Vector2 = hud.world.world_size()
		var rig = hud.rig
		var pos: Vector3 = rig.eye_pos if rig.eye_mode else rig.focus
		var yaw: float = rig.eye_yaw if rig.eye_mode else rig.yaw
		var p := Vector2(pos.x / ws.x, pos.z / ws.y) * size
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var side := Vector2(fwd.y, -fwd.x)
		var reach := 26.0
		draw_line(p, p + (fwd + side * 0.6) * reach, Color(1, 1, 1, 0.55), 1.0)
		draw_line(p, p + (fwd - side * 0.6) * reach, Color(1, 1, 1, 0.55), 1.0)
		draw_circle(p, 3.0, Color(1, 0.85, 0.5))
