extends CanvasLayer
## Zwei Fenster aus dem Wohnzimmer: das Grammatikbuch (είμαι, έχω) und das Puzzle mit Bildern aus Griechenland.
## Das Puzzle lösen alle zusammen: Zwei Teile antippen tauscht sie, der Stand kommt aus house.gd.
## Ohne Maus: Pfeiltasten und Leertaste, Esc schließt.

signal closed
signal swap(a: int, b: int)
signal pick(i: int)
signal sound(id: String, gain: float)

const UI := preload("res://scripts/ui_theme.gd")
const Rooms := preload("res://scripts/rooms.gd")
const Motion := preload("res://scripts/ui_motion.gd")
const GrammarBook := preload("res://scripts/grammar_book.gd")
const COLS := 4
const ROWS := 3
const PIECE := Vector2(150, 112.5)

## Offen? (das Zuklappen läuft danach noch zu Ende, hält aber niemanden mehr auf)
var is_open := false
var state := {}
var _dim: ColorRect
var _mid: CenterContainer
var _book: GrammarBook
var _box: PanelContainer
var _grid: Control
var _pieces: Array[Button] = []
var _title: Label
var _sub: Label
var _thumbs: Array[Button] = []
var _chosen := -1
var _cursor := -1
var _again: Button
var _credit: Label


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
	_book = GrammarBook.new()
	_book.gone.connect(_on_gone)
	_book.close_pressed.connect(close)
	_book.sound.connect(func(id: String, gain: float): sound.emit(id, gain))
	add_child(_book)
	_build_puzzle()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_chosen = -1
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Motion.fade(_dim, 0.0, 0.3)
	if _book.visible:
		_book.close()
	else:
		Motion.leave(_box, Vector2(0, 18), _on_gone)
	closed.emit()


## Eins der beiden Fenster kommt: abdunkeln, das andere ist weg
func _show(what: Control) -> void:
	is_open = true
	if what != _book and _book.visible:
		_book.hide_now()
	if what != _box:
		_box.visible = false
	if not visible:
		_dim.modulate.a = 0.0
	visible = true
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	Motion.fade(_dim, 1.0)


func _on_gone() -> void:
	if not is_open:
		visible = false


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not is_open or key == null or not key.pressed:
		return
	var code := key.physical_keycode
	if code == KEY_ESCAPE or (code == KEY_ENTER and _book.visible):
		close()
	elif _book.visible:
		if not key.echo:
			_book.key(code)
	else:
		var step: int = {KEY_LEFT: -1, KEY_RIGHT: 1, KEY_UP: -COLS, KEY_DOWN: COLS}.get(code, 0)
		if step != 0:
			_cursor = posmod(maxi(_cursor, 0) + step, COLS * ROWS) if _cursor >= 0 else 0
			_style_pieces()
		elif code in [KEY_SPACE, KEY_ENTER] and _cursor >= 0:
			_tap(_cursor)
		elif code == KEY_TAB and not key.echo:
			pick.emit(posmod(int(state.get("pic", 0)) + 1, Rooms.PUZZLES.size()))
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

func open_grammar() -> void:
	_show(_book)
	_book.open()


# ---------------------------------------------------------------- Puzzle

func _build_puzzle() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_title = UI.sticker("", 34, UI.SUN)
	col.add_child(_head(_title))
	_sub = UI.label("", 20, UI.INK, UI.title_font())
	col.add_child(_sub)
	_grid = Control.new()
	_grid.custom_minimum_size = Vector2(PIECE.x * COLS, PIECE.y * ROWS)
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for i in COLS * ROWS:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(i % COLS, i / COLS) * PIECE
		b.size = PIECE
		var tex := TextureRect.new()
		tex.set_anchors_preset(Control.PRESET_FULL_RECT)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tex)
		var frame := Panel.new()
		frame.set_anchors_preset(Control.PRESET_FULL_RECT)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(frame)
		b.pressed.connect(_tap.bind(i))
		_pieces.append(b)
		_grid.add_child(b)
	col.add_child(_grid)
	_credit = UI.label("", 12, UI.INK_SOFT)
	_credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_credit)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	for i in Rooms.PUZZLES.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(96, 72)
		b.icon = _load(i)
		b.expand_icon = true
		b.pressed.connect(func(): pick.emit(i))
		_thumbs.append(b)
		row.add_child(b)
	_again = UI.button("Ξανά!", true, 20)
	_again.pressed.connect(func(): pick.emit(int(state.get("pic", 0))))
	row.add_child(_again)
	col.add_child(row)
	_box = _window(col)


static func _load(i: int) -> Texture2D:
	var path := "res://assets/puzzle/%s.jpg" % Rooms.PUZZLES[i]["key"]
	return load(path) if ResourceLoader.exists(path) else null


## Das fertige Bild für den Tisch im Wohnzimmer.
func picture(s: Dictionary) -> Texture2D:
	return _load(int(s["pic"]))


func open_puzzle(s: Dictionary) -> void:
	_show(_box)
	Motion.arrive(_box)
	_chosen = -1
	_cursor = -1
	show_puzzle(s)


func show_puzzle(s: Dictionary) -> void:
	state = s
	if not visible or not _box.visible:
		return
	var p: Dictionary = Rooms.PUZZLES[s["pic"]]
	_title.text = "Μπράβο! Είναι %s!" % p["gr"] if s["solved"] else "Το παζλ"
	_sub.text = p["where"] if s["solved"] else "Βάλε τα κομμάτια στη σωστή θέση."
	_again.visible = s["solved"]
	_credit.text = "Φωτογραφία: %s (Wikimedia Commons)" % p["photo"]
	var tex := _load(s["pic"])
	for i in _pieces.size():
		var rect := _pieces[i].get_child(0) as TextureRect
		var a := AtlasTexture.new()
		a.atlas = tex
		if tex != null:
			var size := tex.get_size() / Vector2(COLS, ROWS)
			var from: int = s["order"][i]
			a.region = Rect2(Vector2(from % COLS, from / COLS) * size, size)
		rect.texture = a
	if s["solved"]:
		_chosen = -1
		_cursor = -1
	_style_pieces()


func _tap(i: int) -> void:
	if state.get("solved", false):
		return
	if _chosen < 0:
		_chosen = i
	elif _chosen == i:
		_chosen = -1
	else:
		var a := _chosen
		_chosen = -1
		swap.emit(a, i)
	_style_pieces()


## Rahmen: gewähltes Teil gelb, richtig liegende grün, fertiges Bild ohne Fugen.
func _style_pieces() -> void:
	for i in _pieces.size():
		var frame := _pieces[i].get_child(1) as Panel
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		var right: bool = state["order"][i] == i
		sb.border_color = UI.SUN if i == _chosen else (Color.WHITE if i == _cursor else (UI.LEAF if right else UI.INK))
		sb.set_border_width_all(0 if state["solved"] else (6 if i in [_chosen, _cursor] else 2))
		frame.add_theme_stylebox_override("panel", sb)
	for i in _thumbs.size():
		var on: bool = i == int(state["pic"])
		for s in ["normal", "hover", "pressed"]:
			_thumbs[i].add_theme_stylebox_override(s, UI.inked(UI.SUN if on else UI.CREAM, 12, 2, 2, Vector4(5, 5, 5, 5)))
