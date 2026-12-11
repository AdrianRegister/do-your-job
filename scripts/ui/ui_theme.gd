class_name UiTheme
extends RefCounted
## The look of the whole game: one Theme (light and dark palettes, soft neutral colours, generous spacing and rounded corners) that every
## screen inherits from the window, plus the few helpers the screens use for text roles, cards and sizes. Purely cosmetic.
##
## Colours are never hard-coded in a screen: a label asks for a ROLE ("muted", "accent", "good", "bad", "warn", "text") and a Control
## draws with UiTheme.col(role). Switching between light and dark rebuilds the theme in place, so every open screen follows at once.

const SCALE_FONT := 1.18         # every size written in a screen is scaled by this
const PAD_H := 0.85              # every box's side padding is scaled by this (tighter = less scrolling)
const PAD_V := 0.7               # ... and its top and bottom padding
const SCALE_SPACE := 1.2         # every separation and margin written in a screen is scaled by this
const BASE_FONT := 18
const RADIUS := 12
const RADIUS_SMALL := 8
const PREF_PATH := "user://ui.cfg"

const PALETTES: Dictionary = {
	"light": {
		"bg": Color("#f2f0eb"), "surface": Color("#fbfaf7"), "surface2": Color("#ebe8e1"), "surface3": Color("#e1ddd4"), "border": Color("#d9d4c9"),
		"text": Color("#2a2d33"), "muted": Color("#6c717c"), "faint": Color("#9ba0aa"),
		"primary": Color("#4f6f9f"), "primary_hover": Color("#5f80b1"), "primary_text": Color("#ffffff"), "primary_soft": Color("#dfe7f2"),
		"accent": Color("#3f5f8f"), "good": Color("#3d8458"), "bad": Color("#be4e4a"), "warn": Color("#a97420"),
		"field": Color("#e8f0e4"), "line": Color("#cfc9bc"), "shadow": Color(0.2, 0.18, 0.12, 0.10), "dim": Color(0.16, 0.15, 0.12, 0.45),
	},
	"dark": {
		"bg": Color("#16181c"), "surface": Color("#1f2227"), "surface2": Color("#282c33"), "surface3": Color("#323740"), "border": Color("#343942"),
		"text": Color("#e6e8ec"), "muted": Color("#9aa1ad"), "faint": Color("#6b727e"),
		"primary": Color("#8fb0e0"), "primary_hover": Color("#a3c0ea"), "primary_text": Color("#141a24"), "primary_soft": Color("#2a3648"),
		"accent": Color("#9bb9e6"), "good": Color("#7ec795"), "bad": Color("#e88b86"), "warn": Color("#e2b862"),
		"field": Color("#243326"), "line": Color("#3a4049"), "shadow": Color(0, 0, 0, 0.30), "dim": Color(0, 0, 0, 0.60),
	},
}

## Series colours for charts (soft, distinguishable, tuned for both palettes).
const SERIES: Dictionary = {
	"light": [Color("#4f6f9f"), Color("#c0773a"), Color("#4d9170"), Color("#a65d8c"), Color("#8a8f3a"), Color("#c25a5a")],
	"dark": [Color("#8fb0e0"), Color("#e3a46a"), Color("#7fcaa3"), Color("#d596c0"), Color("#c8cd72"), Color("#ee9a9a")],
}

static var mode: String = "light"
static var _theme: Theme = null
static var _loaded: bool = false


# ------------------------------------------------------------------ preference

static func load_pref() -> void:
	if _loaded:
		return
	_loaded = true
	var cf := ConfigFile.new()
	if cf.load(PREF_PATH) == OK:
		var m: String = String(cf.get_value("ui", "mode", "light"))
		mode = m if PALETTES.has(m) else "light"


static func set_mode(m: String) -> void:
	if not PALETTES.has(m) or m == mode:
		return
	mode = m
	var cf := ConfigFile.new()
	cf.set_value("ui", "mode", mode)
	cf.save(PREF_PATH)
	_fill(theme())


static func toggle() -> void:
	set_mode("dark" if mode == "light" else "light")


static func is_dark() -> bool:
	return mode == "dark"


# ------------------------------------------------------------------- helpers

static func col(role: String) -> Color:
	var p: Dictionary = PALETTES[mode]
	return p[role] if p.has(role) else p["text"]


static func hex(role: String) -> String:
	return "#" + col(role).to_html(false)


static func series(i: int) -> Color:
	var l: Array = SERIES[mode]
	return l[i % l.size()]


## A font size written in a screen, scaled.
static func fs(n: int) -> int:
	return int(round(float(n) * SCALE_FONT))


## A separation or margin written in a screen, scaled.
static func sp(n: int) -> int:
	return int(round(float(n) * SCALE_SPACE))


const ROLE_VARIATION: Dictionary = {"muted": "LabelMuted", "accent": "LabelAccent", "good": "LabelGood", "bad": "LabelBad", "warn": "LabelWarn", "faint": "LabelFaint", "primary": "LabelAccent"}


## Gives a Label (or RichTextLabel) the colour of a role; follows the light/dark switch by itself.
static func role(c: Control, name: String) -> void:
	if ROLE_VARIATION.has(name):
		c.theme_type_variation = ROLE_VARIATION[name]
	else:
		c.theme_type_variation = &""


## The old dark-screen colours written in BBCode strings, swapped for the current palette (so rich text follows the theme).
const BB_MAP: Dictionary = {
	"#9aa7b8": "muted", "#ffd54a": "accent", "#ffd54d": "accent", "#7fa6d6": "accent", "#6ddf7a": "good", "#9ad0a0": "good",
	"#ff9a9a": "bad", "#ff6b6b": "bad", "#ff9d80": "bad", "#e07070": "bad", "#c9d3e0": "text", "#cfe3ff": "accent",
}


static func bb(s: String) -> String:
	if not s.contains("#"):
		return s
	for k in BB_MAP:
		if s.contains(k):
			s = s.replace(k, hex(BB_MAP[k]))
	return s


## A label with a role colour (text, muted, accent, good, bad, warn, faint).
static func label(text: String, size: int = 14, role_name: String = "text", wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs(size))
	role(l, role_name)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	return l


## A rounded panel: `kind` is "card" (raised surface), "soft" (sunken, for groups inside a card), "hero" (the main call to action) or "nav".
static func card(kind: String = "card") -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = &"Card" if kind == "card" else StringName("Card" + kind.capitalize())
	return p


static func button(text: String, kind: String = "") -> Button:
	var b := Button.new()
	b.text = text
	if kind != "":
		b.theme_type_variation = StringName("Button" + kind.capitalize())
	return b


## The full-window background panel every screen starts with.
static func background() -> Panel:
	var p := Panel.new()
	p.theme_type_variation = &"AppBg"
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func theme() -> Theme:
	load_pref()
	if _theme == null:
		_theme = Theme.new()
		_fill(_theme)
	return _theme


# ------------------------------------------------------------------ theme build

static func _box(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = RADIUS, margin_h: int = 20, margin_v: int = 12, border_w: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w if border.a > 0.0 else 0)
	s.set_corner_radius_all(radius)
	s.content_margin_left = int(round(margin_h * PAD_H))
	s.content_margin_right = int(round(margin_h * PAD_H))
	s.content_margin_top = int(round(margin_v * PAD_V))
	s.content_margin_bottom = int(round(margin_v * PAD_V))
	s.anti_aliasing = true
	return s


static func _fill(t: Theme) -> void:
	t.clear()
	var c: Dictionary = PALETTES[mode]
	var text: Color = c["text"]
	var muted: Color = c["muted"]
	# ---- fonts
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI", "Inter", "SF Pro Text", "Helvetica Neue", "Roboto", "Arial", "Noto Sans"])
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	t.default_font = font
	t.default_font_size = BASE_FONT
	# ---- labels
	t.set_color("font_color", "Label", text)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0))
	t.set_constant("line_spacing", "Label", 4)
	for pair in [["LabelMuted", "muted"], ["LabelAccent", "accent"], ["LabelGood", "good"], ["LabelBad", "bad"], ["LabelWarn", "warn"], ["LabelFaint", "faint"]]:
		t.set_type_variation(pair[0], "Label")
		t.set_color("font_color", pair[0], c[pair[1]])
	t.set_type_variation("LabelTitle", "Label")
	t.set_font_size("font_size", "LabelTitle", 34)
	t.set_color("font_color", "LabelTitle", text)
	t.set_type_variation("LabelHeading", "Label")
	t.set_font_size("font_size", "LabelHeading", 24)
	t.set_color("font_color", "LabelHeading", text)
	t.set_type_variation("LabelSection", "Label")           # small caps-like section titles
	t.set_font_size("font_size", "LabelSection", 14)
	t.set_color("font_color", "LabelSection", muted)
	t.set_color("default_color", "RichTextLabel", text)
	t.set_color("selection_color", "RichTextLabel", c["primary_soft"])
	t.set_font_size("normal_font_size", "RichTextLabel", BASE_FONT)
	t.set_font_size("bold_font_size", "RichTextLabel", BASE_FONT)
	t.set_font_size("italics_font_size", "RichTextLabel", BASE_FONT)
	t.set_font_size("bold_italics_font_size", "RichTextLabel", BASE_FONT)
	t.set_font_size("mono_font_size", "RichTextLabel", BASE_FONT)
	t.set_constant("line_separation", "RichTextLabel", 5)
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_stylebox("focus", "RichTextLabel", StyleBoxEmpty.new())
	t.set_type_variation("RichMuted", "RichTextLabel")
	t.set_color("default_color", "RichMuted", muted)
	# ---- panels and cards
	t.set_stylebox("panel", "Panel", _box(c["surface"], c["border"], RADIUS, 0, 0))
	t.set_type_variation("AppBg", "Panel")
	t.set_stylebox("panel", "AppBg", _box(c["bg"], Color(0, 0, 0, 0), 0, 0, 0))
	t.set_stylebox("panel", "PanelContainer", _box(c["surface"], c["border"], RADIUS, 22, 18))
	t.set_type_variation("Card", "PanelContainer")
	var card_box: StyleBoxFlat = _box(c["surface"], c["border"], RADIUS + 4, 24, 20)
	card_box.shadow_color = c["shadow"]
	card_box.shadow_size = 8
	card_box.shadow_offset = Vector2(0, 2)
	t.set_stylebox("panel", "Card", card_box)
	t.set_type_variation("CardSoft", "PanelContainer")
	t.set_stylebox("panel", "CardSoft", _box(c["surface2"], Color(0, 0, 0, 0), RADIUS, 18, 14))
	t.set_type_variation("CardHero", "PanelContainer")
	t.set_stylebox("panel", "CardHero", _box(c["primary_soft"], c["primary"], RADIUS + 4, 24, 20))
	t.set_type_variation("CardNav", "PanelContainer")
	t.set_stylebox("panel", "CardNav", _box(c["surface"], c["border"], 0, 18, 22, 1))
	t.set_type_variation("CardMine", "PanelContainer")
	t.set_stylebox("panel", "CardMine", _box(c["primary_soft"], c["primary"], RADIUS, 22, 16, 2))
	t.set_type_variation("CardField", "PanelContainer")
	t.set_stylebox("panel", "CardField", _box(c["field"], c["border"], RADIUS + 4, 8, 8))
	t.set_stylebox("panel", "TooltipPanel", _box(c["surface3"], c["border"], RADIUS_SMALL, 12, 8))
	t.set_color("font_color", "TooltipLabel", text)
	t.set_font_size("font_size", "TooltipLabel", 16)
	# ---- buttons
	var btn_n: StyleBoxFlat = _box(c["surface"], c["border"], RADIUS, 22, 12)
	var btn_h: StyleBoxFlat = _box(c["surface2"], c["line"], RADIUS, 22, 12)
	var btn_p: StyleBoxFlat = _box(c["primary_soft"], c["primary"], RADIUS, 22, 12)
	var btn_d: StyleBoxFlat = _box(c["surface2"], Color(0, 0, 0, 0), RADIUS, 22, 12)
	var btn_f: StyleBoxFlat = _box(Color(0, 0, 0, 0), c["primary"], RADIUS, 22, 12, 2)
	for ty in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", ty, btn_n)
		t.set_stylebox("hover", ty, btn_h)
		t.set_stylebox("pressed", ty, btn_p)
		t.set_stylebox("hover_pressed", ty, btn_p)
		t.set_stylebox("disabled", ty, btn_d)
		t.set_stylebox("focus", ty, btn_f)
		t.set_color("font_color", ty, text)
		t.set_color("font_hover_color", ty, text)
		t.set_color("font_focus_color", ty, text)
		t.set_color("font_pressed_color", ty, c["accent"])
		t.set_color("font_hover_pressed_color", ty, c["accent"])
		t.set_color("font_disabled_color", ty, c["faint"])
		t.set_color("icon_normal_color", ty, text)
		t.set_color("icon_disabled_color", ty, c["faint"])
		t.set_constant("h_separation", ty, 10)
		t.set_font_size("font_size", ty, BASE_FONT)
	t.set_constant("arrow_margin", "OptionButton", 12)
	t.set_color("font_color", "OptionButton", text)
	# primary: the one filled button of a screen
	t.set_type_variation("ButtonPrimary", "Button")
	t.set_stylebox("normal", "ButtonPrimary", _box(c["primary"], Color(0, 0, 0, 0), RADIUS, 28, 14))
	t.set_stylebox("hover", "ButtonPrimary", _box(c["primary_hover"], Color(0, 0, 0, 0), RADIUS, 28, 14))
	t.set_stylebox("pressed", "ButtonPrimary", _box(c["primary_hover"], Color(0, 0, 0, 0), RADIUS, 28, 14))
	t.set_stylebox("hover_pressed", "ButtonPrimary", _box(c["primary_hover"], Color(0, 0, 0, 0), RADIUS, 28, 14))
	t.set_stylebox("disabled", "ButtonPrimary", _box(c["surface3"], Color(0, 0, 0, 0), RADIUS, 28, 14))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(k, "ButtonPrimary", c["primary_text"])
	t.set_font_size("font_size", "ButtonPrimary", 20)
	# quiet: no frame until hovered (secondary actions, back links)
	t.set_type_variation("ButtonQuiet", "Button")
	t.set_stylebox("normal", "ButtonQuiet", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), RADIUS, 16, 10))
	t.set_stylebox("hover", "ButtonQuiet", _box(c["surface2"], Color(0, 0, 0, 0), RADIUS, 16, 10))
	t.set_color("font_color", "ButtonQuiet", muted)
	t.set_color("font_hover_color", "ButtonQuiet", text)
	# danger: an outlined, red action
	t.set_type_variation("ButtonDanger", "Button")
	t.set_stylebox("normal", "ButtonDanger", _box(c["surface"], c["bad"], RADIUS, 22, 12))
	t.set_stylebox("hover", "ButtonDanger", _box(c["surface2"], c["bad"], RADIUS, 22, 12))
	t.set_color("font_color", "ButtonDanger", c["bad"])
	t.set_color("font_hover_color", "ButtonDanger", c["bad"])
	t.set_color("font_disabled_color", "ButtonDanger", c["faint"])
	# nav: the sidebar rows (a toggle shows where you are)
	t.set_type_variation("ButtonNav", "Button")
	t.set_stylebox("normal", "ButtonNav", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), RADIUS_SMALL, 16, 9))
	t.set_stylebox("hover", "ButtonNav", _box(c["surface2"], Color(0, 0, 0, 0), RADIUS_SMALL, 16, 9))
	t.set_stylebox("pressed", "ButtonNav", _box(c["primary_soft"], Color(0, 0, 0, 0), RADIUS_SMALL, 16, 9))
	t.set_stylebox("hover_pressed", "ButtonNav", _box(c["primary_soft"], Color(0, 0, 0, 0), RADIUS_SMALL, 16, 9))
	t.set_stylebox("disabled", "ButtonNav", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), RADIUS_SMALL, 16, 9))
	t.set_stylebox("focus", "ButtonNav", _box(Color(0, 0, 0, 0), c["primary"], RADIUS_SMALL, 16, 9, 2))
	# choice: a big selectable tile (practice options, play calls)
	t.set_type_variation("ButtonChoice", "Button")
	t.set_stylebox("normal", "ButtonChoice", _box(c["surface"], c["border"], RADIUS, 22, 14))
	t.set_stylebox("hover", "ButtonChoice", _box(c["surface2"], c["line"], RADIUS, 22, 14))
	t.set_stylebox("pressed", "ButtonChoice", _box(c["primary_soft"], c["primary"], RADIUS, 22, 14, 2))
	t.set_stylebox("hover_pressed", "ButtonChoice", _box(c["primary_soft"], c["primary"], RADIUS, 22, 14, 2))
	t.set_stylebox("disabled", "ButtonChoice", _box(c["surface2"], Color(0, 0, 0, 0), RADIUS, 22, 14))
	# check boxes
	for ty2 in ["CheckBox", "CheckButton"]:
		t.set_color("font_color", ty2, text)
		t.set_color("font_hover_color", ty2, text)
		t.set_color("font_pressed_color", ty2, text)
		t.set_color("font_hover_pressed_color", ty2, text)
		t.set_color("font_disabled_color", ty2, c["faint"])
		t.set_constant("h_separation", ty2, 12)
		t.set_font_size("font_size", ty2, BASE_FONT)
		for st in ["normal", "pressed", "hover", "hover_pressed", "disabled", "focus"]:
			t.set_stylebox(st, ty2, StyleBoxEmpty.new())
	# ---- text input
	t.set_stylebox("normal", "LineEdit", _box(c["surface"], c["border"], RADIUS, 16, 12))
	t.set_stylebox("focus", "LineEdit", _box(c["surface"], c["primary"], RADIUS, 16, 12, 2))
	t.set_stylebox("read_only", "LineEdit", _box(c["surface2"], c["border"], RADIUS, 16, 12))
	t.set_color("font_color", "LineEdit", text)
	t.set_color("font_placeholder_color", "LineEdit", c["faint"])
	t.set_color("caret_color", "LineEdit", c["primary"])
	t.set_color("selection_color", "LineEdit", c["primary_soft"])
	t.set_font_size("font_size", "LineEdit", BASE_FONT)
	t.set_stylebox("normal", "TextEdit", _box(c["surface"], c["border"], RADIUS, 14, 12))
	t.set_stylebox("focus", "TextEdit", _box(c["surface"], c["primary"], RADIUS, 14, 12, 2))
	t.set_color("font_color", "TextEdit", text)
	t.set_color("caret_color", "TextEdit", c["primary"])
	t.set_color("selection_color", "TextEdit", c["primary_soft"])
	# ---- spin boxes and sliders
	t.set_stylebox("slider", "HSlider", _box(c["surface3"], Color(0, 0, 0, 0), 6, 0, 3))
	t.set_stylebox("grabber_area", "HSlider", _box(c["primary"], Color(0, 0, 0, 0), 6, 0, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(c["primary_hover"], Color(0, 0, 0, 0), 6, 0, 3))
	# ---- progress bars: a thin rounded bar
	t.set_stylebox("background", "ProgressBar", _box(c["surface3"], Color(0, 0, 0, 0), 99, 0, 0))
	t.set_stylebox("fill", "ProgressBar", _box(c["primary"], Color(0, 0, 0, 0), 99, 0, 0))
	t.set_color("font_color", "ProgressBar", text)
	t.set_font_size("font_size", "ProgressBar", 13)
	for pair2 in [["BarGood", "good"], ["BarBad", "bad"], ["BarWarn", "warn"]]:
		t.set_type_variation(pair2[0], "ProgressBar")
		t.set_stylebox("fill", pair2[0], _box(c[pair2[1]], Color(0, 0, 0, 0), 99, 0, 0))
	# ---- separators and scroll bars
	t.set_stylebox("separator", "HSeparator", _line(c["border"], true))
	t.set_stylebox("separator", "VSeparator", _line(c["border"], false))
	t.set_constant("separation", "HSeparator", 18)
	t.set_constant("separation", "VSeparator", 18)
	for ty3 in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", ty3, _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 99, 3, 3))
		t.set_stylebox("grabber", ty3, _box(c["surface3"], Color(0, 0, 0, 0), 99, 4, 4))
		t.set_stylebox("grabber_highlight", ty3, _box(c["line"], Color(0, 0, 0, 0), 99, 4, 4))
		t.set_stylebox("grabber_pressed", ty3, _box(c["primary"], Color(0, 0, 0, 0), 99, 4, 4))
	# ---- boxes
	t.set_constant("separation", "VBoxContainer", sp(8))
	t.set_constant("separation", "HBoxContainer", sp(8))
	t.set_constant("h_separation", "GridContainer", sp(14))
	t.set_constant("v_separation", "GridContainer", sp(8))
	t.set_constant("h_separation", "FlowContainer", sp(8))
	t.set_constant("v_separation", "FlowContainer", sp(8))
	t.set_constant("h_separation", "HFlowContainer", sp(8))
	t.set_constant("v_separation", "HFlowContainer", sp(8))
	# ---- tabs
	t.set_stylebox("tab_selected", "TabContainer", _box(c["surface"], c["border"], RADIUS, 26, 12))
	t.set_stylebox("tab_hovered", "TabContainer", _box(c["surface2"], Color(0, 0, 0, 0), RADIUS, 26, 12))
	t.set_stylebox("tab_unselected", "TabContainer", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), RADIUS, 26, 12))
	t.set_stylebox("tab_disabled", "TabContainer", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), RADIUS, 26, 12))
	t.set_stylebox("tab_focus", "TabContainer", _box(Color(0, 0, 0, 0), c["primary"], RADIUS, 26, 12, 2))
	t.set_stylebox("panel", "TabContainer", _box(c["surface"], c["border"], RADIUS, 22, 18))
	t.set_color("font_selected_color", "TabContainer", c["accent"])
	t.set_color("font_unselected_color", "TabContainer", muted)
	t.set_color("font_hovered_color", "TabContainer", text)
	t.set_font_size("font_size", "TabContainer", BASE_FONT)
	t.set_constant("side_margin", "TabContainer", 0)
	t.set_stylebox("tab_selected", "TabBar", _box(c["primary_soft"], Color(0, 0, 0, 0), RADIUS, 24, 11))
	t.set_stylebox("tab_hovered", "TabBar", _box(c["surface2"], Color(0, 0, 0, 0), RADIUS, 24, 11))
	t.set_stylebox("tab_unselected", "TabBar", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), RADIUS, 24, 11))
	t.set_color("font_selected_color", "TabBar", c["accent"])
	t.set_color("font_unselected_color", "TabBar", muted)
	t.set_color("font_hovered_color", "TabBar", text)
	# ---- tables (Tree) and lists
	t.set_stylebox("panel", "Tree", _box(c["surface"], c["border"], RADIUS, 8, 8))
	t.set_stylebox("focus", "Tree", StyleBoxEmpty.new())
	t.set_stylebox("selected", "Tree", _box(c["primary_soft"], Color(0, 0, 0, 0), 6, 6, 3))
	t.set_stylebox("selected_focus", "Tree", _box(c["primary_soft"], Color(0, 0, 0, 0), 6, 6, 3))
	t.set_stylebox("cursor", "Tree", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 6, 6, 3))
	t.set_stylebox("cursor_unfocused", "Tree", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 6, 6, 3))
	t.set_stylebox("title_button_normal", "Tree", _box(c["surface2"], Color(0, 0, 0, 0), 0, 10, 8))
	t.set_stylebox("title_button_hover", "Tree", _box(c["surface3"], Color(0, 0, 0, 0), 0, 10, 8))
	t.set_stylebox("title_button_pressed", "Tree", _box(c["primary_soft"], Color(0, 0, 0, 0), 0, 10, 8))
	t.set_color("title_button_color", "Tree", muted)
	t.set_color("font_color", "Tree", text)
	t.set_color("font_selected_color", "Tree", text)
	t.set_color("guide_color", "Tree", Color(0, 0, 0, 0))
	t.set_color("relationship_line_color", "Tree", c["border"])
	t.set_color("drop_position_color", "Tree", c["primary"])
	t.set_constant("v_separation", "Tree", 4)
	t.set_constant("h_separation", "Tree", 10)
	t.set_constant("inner_item_margin_left", "Tree", 8)
	t.set_constant("inner_item_margin_right", "Tree", 8)
	t.set_constant("inner_item_margin_top", "Tree", 3)
	t.set_constant("inner_item_margin_bottom", "Tree", 3)
	t.set_font_size("font_size", "Tree", 17)
	t.set_font_size("title_button_font_size", "Tree", 15)
	t.set_stylebox("panel", "ItemList", _box(c["surface"], c["border"], RADIUS, 8, 8))
	t.set_stylebox("selected", "ItemList", _box(c["primary_soft"], Color(0, 0, 0, 0), 6, 8, 4))
	t.set_stylebox("selected_focus", "ItemList", _box(c["primary_soft"], Color(0, 0, 0, 0), 6, 8, 4))
	t.set_color("font_color", "ItemList", text)
	t.set_color("font_selected_color", "ItemList", text)
	t.set_constant("v_separation", "ItemList", 6)
	# ---- popup menus (option lists, context menus)
	t.set_stylebox("panel", "PopupMenu", _box(c["surface"], c["border"], RADIUS, 8, 8))
	t.set_stylebox("hover", "PopupMenu", _box(c["primary_soft"], Color(0, 0, 0, 0), RADIUS_SMALL, 10, 6))
	t.set_stylebox("separator", "PopupMenu", _line(c["border"], true))
	t.set_color("font_color", "PopupMenu", text)
	t.set_color("font_hover_color", "PopupMenu", text)
	t.set_color("font_disabled_color", "PopupMenu", c["faint"])
	t.set_color("font_separator_color", "PopupMenu", muted)
	t.set_constant("v_separation", "PopupMenu", 10)
	t.set_constant("item_start_padding", "PopupMenu", 14)
	t.set_constant("item_end_padding", "PopupMenu", 14)
	t.set_font_size("font_size", "PopupMenu", BASE_FONT)
	# ---- dialogs (windows)
	for ty4 in ["AcceptDialog", "ConfirmationDialog", "Window"]:
		t.set_stylebox("panel", ty4, _box(c["surface"], c["border"], RADIUS + 4, 26, 22))
	t.set_stylebox("embedded_border", "Window", _box(c["surface"], c["border"], RADIUS + 4, 14, 14))
	t.set_stylebox("embedded_unfocused_border", "Window", _box(c["surface"], c["border"], RADIUS + 4, 14, 14))
	t.set_color("title_color", "Window", text)
	t.set_font_size("title_font_size", "Window", 20)
	t.set_constant("title_height", "Window", 44)
	t.set_constant("buttons_separation", "AcceptDialog", 14)
	# ---- scroll containers
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())


static func _line(color: Color, horizontal: bool) -> StyleBoxLine:
	var s := StyleBoxLine.new()
	s.color = color
	s.thickness = 1
	s.vertical = not horizontal
	return s
