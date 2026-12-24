extends Control
## Papier und Einband des Grammatikbuchs (grammar_book.gd), alles direkt gezeichnet: so ist eine Seite ein einziges Control
## und sieht als ruhende Seite und als Textur des bewegten Blatts genau gleich aus.
##   "page"   eine Seite: links Person und Form, rechts die Beispielsätze auf denselben Zeilen
##   "board"  eine Hälfte des Einbands mit dem Seitenstapel darauf (Ursprung = Buchrücken, Mitte)
##   "cover"  der Buchdeckel von außen

const UI := preload("res://scripts/ui_theme.gd")
const Rooms := preload("res://scripts/rooms.gd")
const PAGE := Vector2(544, 594)
## So weit steht der Einband über
const EDGE := 13.0
const HALF := Vector2(PAGE.x + EDGE, PAGE.y + EDGE * 2.0)
const LEATHER := Color("a3603f")
const LEATHER_DARK := Color("7d432b")
const TOP := 104.0
const LINE := 74.0

var kind := "page"
var side := 1                     # −1 = links vom Buchrücken, 1 = rechts
var flat := false                 # in der Textur: Einband ohne Schatten
var index := -1
static var _dark: GradientTexture2D


func _init(k: String, s: int) -> void:
	kind = k
	side = s
	size = PAGE if k == "page" else HALF
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Doppelseite i zeigen (-1 = keine)
func fill(i: int) -> void:
	visible = i >= 0
	if i != index:
		index = i
		queue_redraw()


func _draw() -> void:
	match kind:
		"page":
			if index >= 0:
				_draw_page()
		"board":
			_draw_board()
		"cover":
			_draw_cover()


func _outer(sb: StyleBoxFlat) -> StyleBoxFlat:
	# am Buchrücken gerade und ohne Rand
	if side > 0:
		sb.corner_radius_top_left = 0
		sb.corner_radius_bottom_left = 0
		sb.border_width_left = 0
	else:
		sb.corner_radius_top_right = 0
		sb.corner_radius_bottom_right = 0
		sb.border_width_right = 0
	return sb


func _draw_board() -> void:
	draw_style_box(_outer(UI.inked(LEATHER, 20, 0 if flat else 8, 3)), Rect2(0.0 if side > 0 else -HALF.x, -HALF.y / 2.0, HALF.x, HALF.y))
	var sheet := UI.box(UI.PAPER_3, 14)
	sheet.border_color = Color(UI.INK, 0.35)
	sheet.set_border_width_all(1)
	_outer(sheet)
	for i: float in [6.0, 3.0]:
		draw_style_box(sheet, Rect2(0.0 if side > 0 else -PAGE.x - i, -PAGE.y / 2.0 + i * 0.6, PAGE.x + i, PAGE.y))


func _draw_cover() -> void:
	var sb := UI.inked(LEATHER, 20, 0, 3)
	sb.corner_radius_top_left = 8
	sb.corner_radius_bottom_left = 8
	draw_style_box(sb, Rect2(Vector2.ZERO, HALF))
	draw_style_box(UI.box(LEATHER_DARK, 6), Rect2(3, 3, 36, HALF.y - 6))
	draw_line(Vector2(39, 3), Vector2(39, HALF.y - 3), Color(UI.INK, 0.6), 2.0)
	var frame := UI.box(Color.TRANSPARENT, 18)
	frame.draw_center = false
	frame.border_color = UI.SUN
	frame.set_border_width_all(4)
	draw_style_box(frame, Rect2(64, 28, HALF.x - 92, HALF.y - 56))
	var mid := 64.0 + (HALF.x - 92) / 2.0
	draw_style_box(UI.inked(UI.PAPER_2, 34, 6, 3), Rect2(mid - 122, 122, 244, 178))
	var font := UI.display_font()
	var fs := _fit(font, "Γραμματική", 62, HALF.x - 150)
	_sticker("Γραμματική", Vector2(mid - _width(font, "Γραμματική", fs) / 2.0, 414), fs)
	# auf dem Schild die ersten Buchstaben, bunt wie der Titel im Menü
	var x := mid - _width(font, "αβγ", 92) / 2.0 - 4.0
	for i in 3:
		_sticker("αβγ"[i], Vector2(x, 240), 92, [UI.CORAL, UI.SKY, Color("8cc152")][i])
		x += _width(font, "αβγ"[i], 92) + 4.0


func _draw_page() -> void:
	var paper := UI.box(UI.PAPER, 14)
	paper.border_color = Color(UI.INK, 0.55)
	paper.set_border_width_all(2)
	draw_style_box(_outer(paper), Rect2(Vector2.ZERO, PAGE))
	var g: Dictionary = Rooms.GRAMMAR[index]
	var rows: Array = g["rows"]
	var left := side < 0
	# Zeilen: jede zweite getönt; die Tönung läuft über den Falz, so findet das Auge den Satz zur Form
	var x0 := 22.0 if left else 0.0
	for i in rows.size():
		if i % 2 == 0:
			var band := _outer(UI.box(Color(UI.PAPER_2, 0.85), 14))
			draw_style_box(band, Rect2(x0, TOP + i * LINE, PAGE.x - 22.0, LINE))
	# zum Falz hin wölbt sich die Seite weg vom Licht
	if _dark == null:
		var grad := Gradient.new()
		grad.set_color(0, Color(0.28, 0.2, 0.08, 0.3))
		grad.set_color(1, Color(0.28, 0.2, 0.08, 0.0))
		grad.add_point(0.35, Color(0.28, 0.2, 0.08, 0.09))
		_dark = GradientTexture2D.new()
		_dark.gradient = grad
		_dark.width = 128
		_dark.height = 2
	if left:
		draw_set_transform(Vector2(PAGE.x, 0), 0.0, Vector2(-1, 1))
	draw_texture_rect(_dark, Rect2(0, 2, 90, PAGE.y - 4), false)
	draw_set_transform(Vector2.ZERO)
	var title := UI.title_font()
	var text := UI.display_font()
	if left:
		_sticker(g["title"], Vector2(44, 70), 50)
	else:
		draw_string(title, Vector2(PAGE.x - 44 - _width(title, "Γραμματική", 19), 60), "Γραμματική", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, UI.INK_SOFT)
	for i in rows.size():
		var y := TOP + i * LINE + LINE * 0.5
		if left:
			draw_string(title, Vector2(42, y + 9), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, _fit(title, rows[i][0], 23, 236), UI.INK_SOFT)
			_sticker(rows[i][1], Vector2(300, y + 11), _fit(text, rows[i][1], 31, PAGE.x - 300 - 22))
		else:
			_example(rows[i][2], rows[i][1], Vector2(38, y + 9), PAGE.x - 38 - 34)
	var num := str(index * 2 + (1 if left else 2))
	draw_string(title, Vector2(44.0 if left else PAGE.x - 44 - _width(title, num, 16), PAGE.y - 18), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UI.INK_SOFT)
	# Eselsohr: hier geht es weiter
	if (left and index > 0) or (not left and index < Rooms.GRAMMAR.size() - 1):
		_dog_ear()


## Beispielsatz; die Form, um die es geht, ist mit dem Textmarker angestrichen
func _example(line: String, forms: String, at: Vector2, room: float) -> void:
	var font := UI.title_font()
	var fs := _fit(font, line, 25, room)
	var low := line.to_lower()
	for form in forms.split(" / "):
		var i := low.find(form.to_lower())
		if i >= 0:
			var a := _width(font, line.left(i), fs)
			var w := _width(font, line.substr(i, form.length()), fs)
			draw_style_box(UI.box(UI.SUN_LIGHT, 9), Rect2(at.x + a - 4, at.y - fs * 0.93, w + 7, fs * 1.28))
			break
	draw_string(font, at, line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.INK)


func _dog_ear() -> void:
	const E := 40.0
	var c := Vector2(PAGE.x if side > 0 else 0.0, PAGE.y)
	var d := float(-side)
	# wo die Ecke fehlt, sieht man das nächste Blatt; die umgeknickte Ecke wirft einen kleinen Schatten auf die Seite
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -E - 1), c + Vector2(d * (E + 1), 0), c]), UI.PAPER_3.darkened(0.1))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -E - 7), c + Vector2(d * (E + 7), 0), c + Vector2(d * (E - 2), -E + 2)]), Color(0.28, 0.2, 0.08, 0.18))
	var tip := c + Vector2(d * (E - 5), -E + 5)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -E), c + Vector2(d * E, 0), tip]), UI.PAPER_2.darkened(0.04))
	draw_polyline(PackedVector2Array([c + Vector2(0, -E), tip, c + Vector2(d * E, 0)]), Color(UI.INK, 0.3), 1.5, true)
	draw_line(c + Vector2(0, -E), c + Vector2(d * E, 0), Color(UI.INK, 0.55), 2.0, true)


## Schrift wie UI.sticker: Tintenrand und harter Schatten
func _sticker(text: String, at: Vector2, fs: int, color := UI.SUN) -> void:
	var font := UI.display_font()
	var edge := maxi(fs / 5, 6)
	draw_string_outline(font, at + Vector2(0, maxi(fs / 12, 3)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, edge, UI.INK)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, edge, UI.INK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)


static func _width(font: Font, text: String, fs: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## So groß wie gewünscht, aber nie breiter als der Platz
static func _fit(font: Font, text: String, fs: int, room: float) -> int:
	return mini(fs, int(fs * room / maxf(_width(font, text, fs), 1.0)))
