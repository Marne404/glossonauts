extends RefCounted
## Gemeinsames Aussehen der Oberfläche, im Stil von „Fern“: Papierkarten mit dunkler Tintenkante und hartem
## Schatten, sonnengelbe Pillen-Knöpfe, die beim Drücken einsinken, Überschriften als „Aufkleber“
## (dicke Schrift mit Tintenrand). Im Spiel helle Schrift mit dunklem Rand direkt über dem Bild.
## Schrift: M PLUS Rounded 1c (rund und kindgerecht, mit Griechisch; OFL), auf Latein und Griechisch gekürzt.

const INK := Color("22301f")
const INK_SOFT := Color("4d5b46")
const PAPER := Color("fbf4e3")
const PAPER_2 := Color("f3e6c8")
const PAPER_3 := Color("eadab4")
const CREAM := Color("fffaf0")
const SUN := Color("f2c230")
const SUN_LIGHT := Color("f8d96a")
const SUN_DARK := Color("e0ae1c")
const LEAF := Color("5b8a4c")
const LEAF_LIGHT := Color("dcebc9")
const LEAF_DARK := Color("36602e")
const ORANGE := Color("ec8a34")
const SKY := Color("4a9be0")
const CORAL := Color("ef6f5e")
const WHITE := Color.WHITE

const _BLACK := preload("res://fonts/MPLUSRounded1c-Black.ttf")
const _EXTRA := preload("res://fonts/MPLUSRounded1c-ExtraBold.ttf")
const _BOLD := preload("res://fonts/MPLUSRounded1c-Bold.ttf")


## Dickste Schrift für Aufkleber-Überschriften und Wörter in der Küche.
static func display_font() -> Font:
	return _BLACK


## Für Knöpfe und kleine Überschriften.
static func title_font() -> Font:
	return _EXTRA


## Für Lernwörter und Text.
static func text_font() -> Font:
	return _BOLD


static func label(text: String, size: int, color: Color, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font else text_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Aufkleber: dicke Schrift mit Tintenrand und hartem Schatten nach unten.
static func sticker(text: String, size: int, color := SUN) -> Label:
	var l := label(text, size, color, _BLACK)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", maxi(size / 5, 6))
	l.add_theme_color_override("font_shadow_color", INK)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", maxi(size / 12, 3))
	l.add_theme_constant_override("shadow_outline_size", maxi(size / 5, 6))
	return l


## Helle Schrift mit dunklem Rand, direkt über dem Spielbild (wie die Anzeigen in Fern).
static func hud_label(text: String, size: int, font: Font = null) -> Label:
	var l := label(text, size, Color(1, 0.99, 0.95, 0.97), font)
	l.add_theme_color_override("font_outline_color", Color(INK, 0.75))
	l.add_theme_constant_override("outline_size", maxi(size / 4, 5))
	return l


static func box(color: Color, radius: int, margin := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 10
	sb.anti_aliasing = true
	if margin > 0:
		sb.set_content_margin_all(margin)
	return sb


## Kasten mit Tintenkante und hartem Schatten (shadow = Versatz nach unten in Pixeln).
static func inked(color: Color, radius := 18, shadow := 0, width := 3, margin := Vector4(20, 10, 20, 10)) -> StyleBoxFlat:
	var sb := box(color, radius)
	sb.border_color = INK
	sb.set_border_width_all(width)
	if shadow != 0:
		sb.shadow_color = INK
		sb.shadow_size = 1
		sb.shadow_offset = Vector2(0, shadow)
	sb.content_margin_left = margin.x
	sb.content_margin_top = margin.y
	sb.content_margin_right = margin.z
	sb.content_margin_bottom = margin.w
	return sb


## Papierkarte: cremefarben, Tintenkante, harter Schatten.
static func card(color := PAPER, radius := 24, margin := 18) -> StyleBoxFlat:
	return inked(color, radius, 7, 3, Vector4(margin, margin, margin, margin))


## Dunkle, durchscheinende Pille für Meldungen im Spiel.
static func pill(radius := 22) -> StyleBoxFlat:
	var sb := box(Color(INK, 0.8), radius)
	sb.border_color = Color(1, 1, 1, 0.2)
	sb.set_border_width_all(2)
	return sb


static func panel(content: Control, style: StyleBox) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style)
	p.add_child(content)
	return p


## Pillen-Knopf mit Tintenkante und hartem Schatten, der beim Drücken einsinkt.
## primary: sonnengelb, sonst cremefarben.
static func button(text: String, primary := true, size := 20) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", _BLACK)
	b.add_theme_font_size_override("font_size", size)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, INK)
	b.add_theme_color_override("font_disabled_color", Color(INK, 0.4))
	var base := SUN if primary else CREAM
	var hover := SUN_LIGHT if primary else Color("fff4d2")
	var down := SUN_DARK if primary else PAPER_2
	b.add_theme_stylebox_override("normal", inked(base, 22, 5, 3, Vector4(24, 8, 24, 10)))
	b.add_theme_stylebox_override("hover", inked(hover, 22, 7, 3, Vector4(24, 6, 24, 12)))
	b.add_theme_stylebox_override("pressed", inked(down, 22, 1, 3, Vector4(24, 12, 24, 6)))
	b.add_theme_stylebox_override("focus", inked(base, 22, 5, 3, Vector4(24, 8, 24, 10)))
	b.add_theme_stylebox_override("disabled", inked(PAPER_3, 22, 3, 3, Vector4(24, 8, 24, 10)))
	return b


## Bild in einem Fach wie im Rucksack von Fern (abgerundetes Quadrat mit Tintenkante).
static func slot(tex: Texture2D, side: float, bg := CREAM) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := inked(bg, int(side * 0.28), 0, 2, Vector4.ONE * side * 0.08)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(side, side)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(t)
	return p


## Kleine Taste (Tastenhilfe): cremefarben mit Tintenkante.
static func keycap(text: String, size := 14) -> PanelContainer:
	var sb := inked(CREAM, 7, 2, 2, Vector4(7, 0, 7, 1))
	return panel(label(text, size, INK, _BLACK), sb)


static func icon(id: String) -> Texture2D:
	var path := "res://assets/icons/%s.png" % id
	return load(path) if ResourceLoader.exists(path) else null


## Kurz größer werden und zurückfedern.
static func pop(c: Control, amount := 1.18, seconds := 0.35) -> void:
	c.pivot_offset = c.size / 2.0
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE * amount, seconds * 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2.ONE, seconds * 0.65).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
