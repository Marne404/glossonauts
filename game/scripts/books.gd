extends CanvasLayer
## Zwei Fenster aus dem Wohnzimmer: das Grammatikbuch (είμαι, έχω; grammar_book.gd) und das Puzzle mit Bildern aus Griechenland
## (Nahansicht in puzzle_view.gd mit eigener Ebene, die Teile selbst in puzzle_board.gd).
## Ohne Maus: Pfeiltasten und Leertaste, Esc schließt.

signal closed
signal sound(id: String, gain: float)

const UI := preload("res://scripts/ui_theme.gd")
const Motion := preload("res://scripts/ui_motion.gd")
const GrammarBook := preload("res://scripts/grammar_book.gd")
const PuzzleView := preload("res://scripts/puzzle_view.gd")

## Offen? (das Zuklappen und der Rückflug vom Puzzle laufen danach noch zu Ende, halten aber niemanden mehr auf)
var is_open := false
var puzzle: PuzzleView
var _dim: ColorRect
var _book: GrammarBook


func _ready() -> void:
	layer = 9
	visible = false
	_dim = ColorRect.new()
	_dim.color = Color(UI.INK, 0.5)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_book = GrammarBook.new()
	_book.gone.connect(_on_gone)
	_book.close_pressed.connect(close)
	_book.sound.connect(func(id: String, gain: float): sound.emit(id, gain))
	add_child(_book)
	puzzle = PuzzleView.new()
	puzzle.close_asked.connect(close)
	add_child(puzzle)


func close() -> void:
	if not is_open:
		return
	is_open = false
	if puzzle.open:
		puzzle.hide_view()
	else:
		_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Motion.fade(_dim, 0.0, 0.3)
		_book.close()
	closed.emit()


func _on_gone() -> void:
	if not is_open:
		visible = false


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	# das Puzzle hört selbst auf die Tasten
	if not is_open or puzzle.open or key == null or not key.pressed:
		return
	var code := key.physical_keycode
	if code in [KEY_ESCAPE, KEY_ENTER]:
		close()
	elif not key.echo:
		_book.key(code)
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- Grammatik

func open_grammar() -> void:
	puzzle.hide_view()
	is_open = true
	if not visible:
		_dim.modulate.a = 0.0
	visible = true
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	Motion.fade(_dim, 1.0)
	_book.open()


# ---------------------------------------------------------------- Puzzle

## Der Stand kommt aus house.gd (bei jeder Änderung, auch wenn die Ansicht zu ist).
func show_puzzle(s: Dictionary) -> void:
	puzzle.show_state(s)


## Kein Abdunkeln: Die Kamera fliegt an den Tisch.
func open_puzzle(s: Dictionary) -> void:
	is_open = true
	if _book.visible:
		_book.hide_now()
	visible = false
	puzzle.show_state(s)
	puzzle.show_view()
