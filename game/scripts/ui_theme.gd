extends RefCounted
## Gemeinsames Aussehen der Oberfläche: Farben, Schriften, Kästen, Knöpfe.
## Schriften: Comfortaa (rund, für Überschriften und Knöpfe) und Didact Gothic
## (Schulschrift mit gut lesbaren griechischen Buchstaben, für die Wörter zum Lernen). Beide OFL.

const INK := Color("1f2a44")
const INK_SOFT := Color("56607a")
const BLUE := Color("1d63c4")
const BLUE_DARK := Color("154a96")
const SKY := Color("e6f0fc")
const CREAM := Color("fffaf0")
const PAPER := Color("f3e9d6")
const GREEN := Color("2f9e55")
const GREEN_SOFT := Color("e3f5e8")
const GOLD := Color("f5b532")
const WHITE := Color.WHITE

const _COMFORTAA := preload("res://fonts/Comfortaa-Variable.ttf")
const _DIDACT := preload("res://fonts/DidactGothic-Regular.ttf")

static var _cache := {}


## Runde Schrift, fett (Überschriften, Knöpfe, Wörter in der Küche).
static func title_font() -> Font:
	if not _cache.has("title"):
		var f := FontVariation.new()
		f.base_font = _COMFORTAA
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
		_cache["title"] = f
	return _cache["title"]


## Schulschrift für Lernwörter, etwas kräftiger gemacht.
static func text_font() -> Font:
	if not _cache.has("text"):
		var f := FontVariation.new()
		f.base_font = _DIDACT
		f.variation_embolden = 0.55
		_cache["text"] = f
	return _cache["text"]


static func label(text: String, size: int, color: Color, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font else text_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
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


## Karte mit weichem Schatten.
static func card(color := CREAM, radius := 22, margin := 16) -> StyleBoxFlat:
	var sb := box(color, radius, margin)
	sb.shadow_color = Color(0.05, 0.1, 0.25, 0.22)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 5)
	return sb


static func panel(content: Control, style: StyleBox) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style)
	p.add_child(content)
	return p


## Knopf mit „Kante“ unten, der beim Drücken einsinkt.
static func button(text: String, color: Color, text_color: Color, size: int, border := Color.TRANSPARENT) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", title_font())
	b.add_theme_font_size_override("font_size", size)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, text_color)
	b.add_theme_color_override("font_disabled_color", Color(text_color, 0.4))
	var edge := color.darkened(0.22) if border == Color.TRANSPARENT else border
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := box(color.lightened(0.08) if state == "hover" else (color.darkened(0.06) if state == "pressed" else color), 16)
		sb.content_margin_left = 18
		sb.content_margin_right = 18
		sb.content_margin_top = 10 if state != "pressed" else 13
		sb.content_margin_bottom = 12 if state != "pressed" else 9
		sb.border_color = edge
		sb.border_width_bottom = 5 if state != "pressed" else 2
		if border != Color.TRANSPARENT:
			sb.border_width_left = 3
			sb.border_width_right = 3
			sb.border_width_top = 3
		b.add_theme_stylebox_override(state, sb)
	return b


## Bild in einem runden, hellen Kreis (für Zutaten und Gerichte).
static func icon_bubble(tex: Texture2D, diameter: float, bg := WHITE) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := box(bg, int(diameter / 2.0))
	sb.set_content_margin_all(diameter * 0.08)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(diameter, diameter)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(t)
	return p


static func icon(id: String) -> Texture2D:
	var path := "res://assets/icons/%s.png" % id
	return load(path) if ResourceLoader.exists(path) else null


## Kurz größer werden und zurückfedern.
static func pop(c: Control, amount := 1.18, seconds := 0.35) -> void:
	c.pivot_offset = c.size / 2.0
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE * amount, seconds * 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2.ONE, seconds * 0.65).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
