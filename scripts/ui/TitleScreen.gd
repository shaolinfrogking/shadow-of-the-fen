class_name TitleScreen
extends CanvasLayer
## Title screen over the Watch at the Moonlit Bridge artwork. Start Campaign, Enter Password,
## Credits and Quit (Quit is hidden on the web build). Calm menu music plays underneath.

var main: Node
var root: Control
var pw: PasswordDialog
var credits: CreditsDialog
var _warm_keys: PackedStringArray = PackedStringArray()
var _warm_i := 0

func _init() -> void:
	name = "TitleScreen"
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS

func setup(m: Node) -> void:
	main = m
	_build()
	if DisplayServer.get_name() == "headless":
		MusicManager.play_menu()
	else:
		# Let the title art paint first, then start the menu music (decoding the track takes a moment)
		_start_menu_music()

func _start_menu_music() -> void:
	await get_tree().create_timer(0.35, true, false, true).timeout
	if is_inside_tree() and main != null and main.title == self:
		MusicManager.play_menu()
		# Gently warm procedural terrain and prop textures one per frame while the player is on the title screen
		_warm_keys = PackedStringArray(["grass", "forest_floor", "cobble", "dirt", "mire", "riverbed", "planks", "shingles", "thatch", "stone_bricks", "bark", "needles", "rock", "cloth", "metal", "mire_skin", "crystal", "skin", "hide"])
		_warm_i = 0

func _process(_delta: float) -> void:
	if _warm_i < _warm_keys.size():
		PixelTextureFactory.texture(_warm_keys[_warm_i])
		_warm_i += 1

func _build() -> void:
	root = Control.new()
	root.name = "TitleRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = HUD.make_theme()
	add_child(root)
	var bg := TextureRect.new()
	bg.name = "TitleArt"
	bg.texture = load("res://assets/ui/title_bg.png")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var p := PanelContainer.new()
	p.name = "TitleMenu"
	p.anchor_left = 1.0
	p.anchor_right = 1.0
	p.anchor_top = 1.0
	p.anchor_bottom = 1.0
	p.offset_left = -420
	p.offset_right = -70
	p.offset_top = -496
	p.offset_bottom = -80
	p.add_theme_stylebox_override("panel", HUD.iron_box(Color(0.04, 0.035, 0.065, 0.86), DuskPalette.AMBER.darkened(0.45)))
	root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var sub := HUD.mk_label("The Lantern Wardens Campaign", 17, DuskPalette.AMBER)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	_btn(v, "Start Campaign", "StartButton", _start).add_theme_font_size_override("font_size", 20)
	var pwb := _btn(v, "Enter Password", "PasswordButton", open_password)
	pwb.add_theme_color_override("font_color", DuskPalette.AMBER)
	_btn(v, "Credits", "CreditsButton", open_credits)
	var gb := _btn(v, "Graphics  " + Graphics.level_name(), "GraphicsButton", func(): Graphics.cycle_level())
	gb.tooltip_text = "Low runs best on older laptops. Medium and High add more lantern light and glow."
	Graphics.changed.connect(func():
		if is_instance_valid(gb):
			gb.text = "Graphics  " + Graphics.level_name()
			HUD.apply_text_shadows(root))
	var q := _btn(v, "Quit", "QuitButton", func(): MusicManager.quit_clean(0))
	q.visible = not OS.has_feature("web")
	var foot := HUD.mk_label("Prototype build  ·  Godot 4.3", 13, Color(0.75, 0.7, 0.8, 0.8))
	foot.anchor_top = 1.0
	foot.anchor_bottom = 1.0
	foot.offset_left = 18
	foot.offset_top = -30
	root.add_child(foot)

func _btn(v: VBoxContainer, text: String, node_name: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(0, 54)
	b.pressed.connect(func(): MusicManager.play_sfx("ui_click"))
	b.pressed.connect(cb)
	v.add_child(b)
	return b

func _start() -> void:
	main.restart_mission(1)

func open_password() -> void:
	if pw != null or credits != null:
		return
	pw = PasswordDialog.new()
	pw.resolved.connect(func(n: int):
		CampaignManager.unlocked = maxi(CampaignManager.unlocked, n)
		main.restart_mission(n))
	pw.closed.connect(func(): pw = null)
	root.add_child(pw)

func open_credits() -> void:
	if pw != null or credits != null:
		return
	credits = CreditsDialog.new()
	credits.closed.connect(func(): credits = null)
	root.add_child(credits)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		if pw != null:
			pw.close()
		elif credits != null:
			credits.close()
		get_viewport().set_input_as_handled()
