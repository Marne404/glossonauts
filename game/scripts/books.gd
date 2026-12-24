extends CanvasLayer
## Zwei Fenster aus dem Wohnzimmer: das Grammatikbuch (είμαι, έχω) und das Puzzle mit Bildern aus Griechenland
## (Nahansicht in puzzle_view.gd, die Teile selbst in puzzle_board.gd). visible = eins davon ist offen.
## Ohne Maus: Pfeiltasten und Leertaste, Esc schließt.

signal closed

const UI := preload("res://scripts/ui_theme.gd")
const Rooms := preload("res://scripts/rooms.gd")
const PuzzleView := preload("res://scripts/puzzle_view.gd")

var page := 0
var puzzle: PuzzleView
var _dim: ColorRect
var _mid: CenterContainer
var _book: PanelContainer
var _book_body: VBoxContainer
var _tabs: Array[Button] = []


func _ready() -> void:
	layer = 9
	visible = false
	_dim = ColorRect.new()
	_dim.color = Color(UI.INK, 0.5)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_mid = CenterContainer.new()
	_mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mid)
	_build_book()
	puzzle = PuzzleView.new()
	puzzle.close_asked.connect(close)
	add_child(puzzle)


func close() -> void:
	if visible:
		visible = false
		puzzle.hide_view()
		closed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not visible or puzzle.open or key == null or not key.pressed:
		return
	var code := key.physical_keycode
	if code == KEY_ESCAPE or code == KEY_ENTER:
		close()
	elif code in [KEY_LEFT, KEY_RIGHT, KEY_SPACE, KEY_TAB]:
		_show_page(posmod(page + (-1 if code == KEY_LEFT else 1), Rooms.GRAMMAR.size()))
	get_viewport().set_input_as_handled()


func _window(content: Control) -> PanelContainer:
	var p := UI.panel(content, UI.card(UI.PAPER, 28, 22))
	p.visible = false
	_mid.add_child(p)
	return p


func _head(title: Label) -> HBoxContainer:
	var head := HBoxContainer.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var x := UI.button("Κλείνω", false, 19)
	x.pressed.connect(close)
	head.add_child(x)
	return head


# ---------------------------------------------------------------- Grammatik

func _build_book() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.add_child(_head(UI.sticker("Γραμματική", 36, UI.SUN)))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	for i in Rooms.GRAMMAR.size():
		var b := UI.button(Rooms.GRAMMAR[i]["title"], i == 0, 24)
		b.custom_minimum_size = Vector2(150, 0)
		b.pressed.connect(_show_page.bind(i))
		_tabs.append(b)
		tabs.add_child(b)
	col.add_child(tabs)
	_book_body = VBoxContainer.new()
	_book_body.add_theme_constant_override("separation", 6)
	_book_body.custom_minimum_size = Vector2(820, 0)
	col.add_child(_book_body)
	_book = _window(col)


func open_grammar() -> void:
	visible = true
	_dim.visible = true
	_book.visible = true
	_show_page(page)
	UI.pop(_book, 1.03, 0.3)


func _show_page(i: int) -> void:
	page = i
	for j in _tabs.size():
		_tabs[j].modulate = Color.WHITE if j == i else Color(1, 1, 1, 0.55)
	for c in _book_body.get_children():
		_book_body.remove_child(c)
		c.queue_free()
	for r in Rooms.GRAMMAR[i]["rows"]:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 16)
		var who := UI.label(r[0], 22, UI.INK_SOFT, UI.title_font())
		who.custom_minimum_size = Vector2(250, 0)
		var form := UI.sticker(r[1], 28, UI.SUN)
		form.custom_minimum_size = Vector2(230, 0)
		var example := UI.label(r[2], 21, UI.INK, UI.title_font())
		example.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for l in [who, form, example]:
			(l as Label).size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(l)
		_book_body.add_child(UI.panel(line, UI.inked(UI.CREAM, 14, 0, 2, Vector4(16, 5, 16, 6))))


# ---------------------------------------------------------------- Puzzle

## Der Stand kommt aus house.gd (bei jeder Änderung, auch wenn die Ansicht zu ist).
func show_puzzle(s: Dictionary) -> void:
	puzzle.show_state(s)


func open_puzzle(s: Dictionary) -> void:
	visible = true
	_dim.visible = false
	_book.visible = false
	puzzle.show_state(s)
	puzzle.show_view()
