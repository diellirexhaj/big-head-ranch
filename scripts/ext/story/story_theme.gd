class_name StoryTheme
extends RefCounted
## The look of everything the story seat puts on screen, in ONE place: colours, sizes, spacing, fonts.
## Re-skinning the objective line, the journal, the talk card and the small cards means changing this
## file only (the other story files never write a colour or a size themselves).
## Today's style: the play screen is cream words on a thin dark see-through backing with ONE gold accent;
## cards are the ranch journal's cream paper with brown ink - the game's menu kit (scripts/ui/ui_kit.gd):
## its colours, its panel, its buttons and its key chip, so the story's cards match every other menu.

const UiKit := preload("res://scripts/ui/ui_kit.gd")

# ---------------------------------------------------------------- colours
const INK := UiKit.INK          ## words on paper
const PAPER := UiKit.PAPER        ## card paper
const PAPER2 := UiKit.PAPER2       ## buttons, tabs, list rows on paper
const PAPER_NOTE := Color("#fbf5e6")   ## a letter or a note lying on the journal page
const DIM := UiKit.INK2          ## small words on paper
const GOLD := UiKit.GOLD         ## the one accent on paper
const GOLD_HUD := Color("#f2b44a")     ## the one accent on the play screen
const CREAM := UiKit.CREAM        ## words on the play screen
const HUD_DARK := Color(0.11, 0.08, 0.06)
const HUD_BACK_ALPHA := 0.58
const GOOD := UiKit.GOOD         ## a tick on paper
const RULE := Color(0.23, 0.16, 0.12, 0.22)   ## thin lines on paper

# ---------------------------------------------------------------- the objective line (top left, under the clock)
const OBJ_LEFT := 16.0
const OBJ_TOP := 78.0
const OBJ_MAX_W := 500.0               ## the line wraps past this
const OBJ_TAG_SIZE := 14
const OBJ_LINE_SIZE := 22              ## the biggest words on the play screen
const OBJ_WHY_SIZE := 15
const OBJ_CHECK_SIZE := 15
const OBJ_RADIUS := 12
const OBJ_PAD_X := 14
const OBJ_PAD_Y := 9
const OBJ_UNDERLINE_SEC := 2.0         ## the gold line under a new objective

# ---------------------------------------------------------------- hint line, what-now card, friend card
const HINT_BOTTOM := 172.0             ## px above the screen bottom (the E prompt sits at 104)
const HINT_SIZE := 17
const HINT_SEC := 6.0
const NOW_W := 430.0
const NOW_SEC := 5.0
const SOFAR_W := 560.0

# ---------------------------------------------------------------- journal
const JOURNAL_W := 1010.0
const JOURNAL_BODY_H := 470.0
const JOURNAL_LEFT_W := 400.0
const TITLE_SIZE := 40
const HEAD_SIZE := 30
const HAND_SIZE := 23                  ## Grandpa's handwriting
const BODY_SIZE := 18
const SMALL_SIZE := 15
const TAB_H := 40.0
const ROW_H := 40.0
const GAP := 10

# ---------------------------------------------------------------- talk card (bottom centre)
const TALK_W := 760.0
const TALK_BOTTOM := 170.0
const TALK_NAME_SIZE := 30
const TALK_LINE_SIZE := 21

const FONT_BODY := "res://assets/fonts/nunito/Nunito-Medium-Static.ttf"
const FONT_BOLD := "res://assets/fonts/nunito/Nunito-ExtraBold-Static.ttf"
const FONT_HAND := "res://assets/fonts/patrickhand/PatrickHand-Regular.ttf"

static var _fonts: Dictionary = {}


static func font(path: String) -> Font:
	if not _fonts.has(path):
		_fonts[path] = load(path) as Font if ResourceLoader.exists(path) else ThemeDB.fallback_font
	return _fonts[path]


static func body() -> Font:
	return font(FONT_BODY)


static func bold() -> Font:
	return font(FONT_BOLD)


static func hand() -> Font:
	return font(FONT_HAND)


## A label on paper.
static func label(text: String, size: int = BODY_SIZE, col: Color = INK, f: Font = null, wrap_w: float = 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", f if f else body())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap_w > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = wrap_w
	return l


## A label on the play screen: cream with a dark outline, readable on snow and at night.
static func hud_label(text: String, size: int, col: Color = CREAM, outline: int = 5) -> Label:
	var l := label(text, size, col, bold())
	l.add_theme_color_override("font_outline_color", Color(HUD_DARK, 0.9))
	l.add_theme_constant_override("outline_size", outline)
	return l


## The thin dark backing of play-screen bits.
static func hud_back(radius: int = OBJ_RADIUS, pad_x: int = OBJ_PAD_X, pad_y: int = OBJ_PAD_Y) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(HUD_DARK, HUD_BACK_ALPHA)
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 6
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y + 1
	return sb


## Cream paper with an ink edge: the kit's one panel (2 px ink edge, soft shadow), at the story's sizes.
static func paper(radius: int = 10, margin: int = 20, bg: Color = PAPER) -> StyleBoxFlat:
	var sb := UiKit.panel_box()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 8
	sb.set_content_margin_all(margin)
	return sb


## A flat box on paper (rows, tabs, notes).
static func box(bg: Color, radius: int = 9, border: int = 0, border_col: Color = INK, margin: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = border_col
	sb.set_content_margin_all(margin)
	return sb


## The kit's button ("primary" gold = the one thing to press, else paper), kept compact for list rows.
static func button(text: String, cb: Callable, gold: bool = false, size: int = 16) -> Button:
	var b: Button = UiKit.button(text, cb, "primary" if gold else "secondary")
	b.custom_minimum_size = Vector2(0, 34)
	b.add_theme_font_size_override("font_size", size)
	for s: String in ["normal", "hover", "pressed", "disabled"]:
		var sb := b.get_theme_stylebox(s).duplicate() as StyleBoxFlat
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 3
		sb.content_margin_bottom = 4
		b.add_theme_stylebox_override(s, sb)
	return b


## The kit's key chip ("J", "H", "E").
static func key(text: String) -> PanelContainer:
	return UiKit.key(text)


## A journal tab: flat, with a gold line under the open one.
static func tab(text: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	b.custom_minimum_size = Vector2(0, TAB_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", bold())
	b.add_theme_font_size_override("font_size", 18)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, INK if on else DIM)
	var base := box(PAPER2 if on else Color(PAPER2, 0.0), 8, 0, INK, 6)
	base.border_width_bottom = 3
	base.border_color = GOLD if on else Color(INK, 0.18)
	var hov := base.duplicate() as StyleBoxFlat
	hov.bg_color = PAPER2
	b.add_theme_stylebox_override("normal", base)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.add_theme_stylebox_override("focus", hov)
	return b


## A thin line on paper.
static func rule(col: Color = RULE, h: float = 2.0) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.custom_minimum_size = Vector2(0, h)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## The small box in front of a checklist line: empty, or gold with a tick.
class Tick extends Control:
	var on := false
	var on_paper := false
	func _init(is_on: bool = false, paper_look: bool = false, px: float = 16.0) -> void:
		on = is_on
		on_paper = paper_look
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var s := minf(size.x, size.y)
		var r := Rect2((size - Vector2(s, s)) * 0.5 + Vector2(1, 1), Vector2(s - 2.0, s - 2.0))
		var edge := StoryTheme.INK if on_paper else StoryTheme.CREAM
		if on:
			draw_rect(r, StoryTheme.GOLD if on_paper else StoryTheme.GOLD_HUD)
			var a := r.position + r.size * Vector2(0.2, 0.55)
			var b := r.position + r.size * Vector2(0.42, 0.78)
			var c := r.position + r.size * Vector2(0.82, 0.24)
			draw_polyline(PackedVector2Array([a, b, c]), StoryTheme.INK if on_paper else StoryTheme.HUD_DARK, 2.4, true)
		else:
			draw_rect(r, Color(edge, 0.12))
		draw_rect(r, Color(edge, 0.85), false, 1.6)
