class_name CreditsDialog
extends ColorRect
## Credits for Shadow of the Fen, including the legally required CC BY 4.0 music credit.

signal closed

const LINES := [
	["h", "Music"],
	["b", "\"Darkness March\" by Alexandr Zhelanov (https://opengameart.org/content/darkness-march), Creative Commons Attribution 4.0 (https://creativecommons.org/licenses/by/4.0/). Resampled and trimmed for looping."],
	["d", "With thanks, released into the public domain under CC0"],
	["b", "\"Cathedral in the Forest\" and \"Ancient Caverns\" by congusbongus, OpenGameArt.org"],
	["b", "\"Medieval Victory Theme\" and \"Medieval Defeat Theme\" by RandomMind, OpenGameArt.org"],
	["h", "Sound Effects"],
	["b", "Original sound effects made for Shadow of the Fen"],
	["h", "Game, Code and Art"],
	["b", "Original game design, code, low poly models, pixel textures and crest art made for Shadow of the Fen"],
	["b", "Title artwork Watch at the Moonlit Bridge"],
	["h", "Engine"],
	["b", "Made with the Godot Engine (godotengine.org), MIT licence, copyright Juan Linietsky, Ariel Manzur and contributors"],
]

func _init() -> void:
	name = "CreditsPanel"
	color = Color(0.01, 0.0, 0.03, 0.7)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var p := PanelContainer.new()
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -400
	p.offset_right = 400
	p.offset_top = -330
	p.offset_bottom = 330
	p.add_theme_stylebox_override("panel", HUD.iron_box(Color(0.05, 0.04, 0.08, 0.97), DuskPalette.AMBER.darkened(0.35)))
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	v.add_child(HUD.mk_label("SHADOW OF THE FEN", 15, DuskPalette.AMBER))
	v.add_child(HUD.mk_label("Credits", 32, Color("f2e2ff")))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	for ln in LINES:
		var kind: String = ln[0]
		var l: Label
		if kind == "h":
			l = HUD.mk_label(String(ln[1]), 20, DuskPalette.AMBER)
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, 6)
			body.add_child(gap)
		elif kind == "d":
			l = HUD.mk_label(String(ln[1]), 15, DuskPalette.UI_TEXT_DIM)
		else:
			l = HUD.mk_label(String(ln[1]), 16, DuskPalette.UI_TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(740, 0)
		body.add_child(l)
	var close_btn := Button.new()
	close_btn.name = "CloseCredits"
	close_btn.text = "Close  (Esc)"
	close_btn.custom_minimum_size = Vector2(0, 46)
	close_btn.pressed.connect(func():
		MusicManager.play_sfx("ui_click")
		close())
	v.add_child(close_btn)

func close() -> void:
	closed.emit()
	queue_free()
