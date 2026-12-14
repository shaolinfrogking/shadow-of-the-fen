class_name PasswordDialog
extends ColorRect
## Stand alone rune password dialog used on the title screen. Emits resolved with the mission
## number when the player types a known password, or closed when they cancel.

signal resolved(n: int)
signal closed

var edit: LineEdit
var error_label: Label

func _init() -> void:
	name = "PasswordDialog"
	color = Color(0.01, 0.0, 0.03, 0.66)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var p := PanelContainer.new()
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -260
	p.offset_right = 260
	p.offset_top = -165
	p.offset_bottom = 165
	p.add_theme_stylebox_override("panel", HUD.iron_box(Color(0.05, 0.04, 0.08, 0.97), DuskPalette.AMBER.darkened(0.35)))
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(HUD.mk_label("PASSWORD", 15, DuskPalette.AMBER))
	v.add_child(HUD.mk_label("Speak the rune word", 28, Color("f2e2ff")))
	var info := HUD.mk_label("Type the password for any mission to jump straight to it. Capital letters do not matter.", 15, DuskPalette.UI_TEXT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(480, 0)
	v.add_child(info)
	edit = LineEdit.new()
	edit.name = "PasswordEdit"
	edit.placeholder_text = "Type a rune password"
	edit.max_length = 16
	edit.custom_minimum_size = Vector2(0, 48)
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.add_theme_font_size_override("font_size", 26)
	edit.text_changed.connect(_changed)
	edit.text_submitted.connect(func(_t): try_submit())
	v.add_child(edit)
	error_label = HUD.mk_label("", 16, DuskPalette.UI_WARN)
	error_label.name = "PasswordError"
	error_label.custom_minimum_size = Vector2(0, 24)
	error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(error_label)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var go := Button.new()
	go.name = "LoadMissionButton"
	go.text = "Load Mission"
	go.custom_minimum_size = Vector2(0, 46)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.pressed.connect(try_submit)
	row.add_child(go)
	var cancel := Button.new()
	cancel.name = "CancelPasswordButton"
	cancel.text = "Cancel  (Esc)"
	cancel.custom_minimum_size = Vector2(160, 46)
	cancel.pressed.connect(func():
		MusicManager.play_sfx("ui_click")
		close())
	row.add_child(cancel)

func _ready() -> void:
	edit.grab_focus.call_deferred()

func _changed(t: String) -> void:
	var up := t.to_upper()
	if up != t:
		var c := edit.caret_column
		edit.text = up
		edit.caret_column = c
	error_label.text = ""

func try_submit() -> void:
	var n := CampaignManager.resolve_password(edit.text)
	if n < 0:
		error_label.text = "Unknown rune password, check the spelling and try again"
		edit.grab_focus.call_deferred()
		edit.select_all.call_deferred()
		return
	MusicManager.play_sfx("ui_click")
	resolved.emit(n)

func close() -> void:
	closed.emit()
	queue_free()
