extends CanvasLayer
## Alles auf dem Bildschirm: Rezeptkarte, Meldungen, Hinweise, Startmenü und Code-Tastatur.
## Alle Texte sind Griechisch.

signal play_solo
signal host_room
signal join_room(code: String)
signal recipe_pick(index: int)

const Ing := preload("res://scripts/ingredients.gd")
const FONT_TITLE := preload("res://fonts/LuckiestGuy.ttf")
const FONT_GREEK := preload("res://fonts/ComicRelief-Bold.ttf")
const INK := Color(0.12, 0.17, 0.32)
const BLUE := Color(0.05, 0.34, 0.69)
const CREAM := Color(1.0, 0.97, 0.9)
const GREEN := Color(0.09, 0.48, 0.2)
const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

var recipe: Dictionary = {}
var recipe_index := 0
var checklist_rows := {}
var progress: ProgressBar
var recipe_title: Label
var recipe_count: Label
var recipe_rows: VBoxContainer
var arrows: Array[Button] = []
var next_button: Button
var feedback: Label
var feedback_sub: Label
var feedback_panel: PanelContainer
var feedback_tween: Tween
var start_panel: PanelContainer
var menu: PanelContainer
var menu_status: Label
var code_edit: LineEdit
var keypad: PanelContainer
var keypad_display: Label
var room_panel: PanelContainer
var room_label: Label
var hints_panel: PanelContainer
var touch_mode := false
var is_host := true
## Bedienelemente, die Touch-Steuerung nicht als Umschauen/Gehen werten darf
var touch_blockers: Array[Control] = []
var _keypad_opened := 0


func _ready() -> void:
	_build_hud()
	_build_menu()
	_build_keypad()


func _process(_delta: float) -> void:
	start_panel.visible = not touch_mode and not menu.visible and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED


## Das Codefeld lässt sich per Touch nicht bedienen (keine Bildschirmtastatur im Browser),
## deshalb öffnet ein Tippen darauf unsere eigene Tastatur.
func _input(event: InputEvent) -> void:
	var t := event as InputEventScreenTouch
	if t == null or not t.pressed or not menu.visible or keypad.visible:
		return
	if code_edit.get_global_rect().grow(8).has_point(t.position):
		_open_keypad()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- Rezeptkarte

func _build_hud() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	var prev := _arrow("<", -1)
	head.add_child(prev)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	recipe_title = _ui_label("", 26, BLUE)
	recipe_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titles.add_child(recipe_title)
	recipe_count = _ui_label("", 15, INK.lightened(0.35))
	recipe_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titles.add_child(recipe_count)
	head.add_child(titles)
	head.add_child(_arrow(">", 1))
	box.add_child(head)
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(0, 8)
	progress.add_theme_stylebox_override("background", _style(Color(0.86, 0.82, 0.72), 8))
	progress.add_theme_stylebox_override("fill", _style(GREEN, 8))
	box.add_child(progress)
	recipe_rows = VBoxContainer.new()
	recipe_rows.add_theme_constant_override("separation", 6)
	box.add_child(recipe_rows)
	next_button = _button("Επόμενη συνταγή", func(): recipe_pick.emit(_next_index(1)))
	next_button.custom_minimum_size = Vector2(0, 44)
	next_button.focus_mode = Control.FOCUS_NONE
	next_button.visible = false
	touch_blockers.append(next_button)
	box.add_child(next_button)
	var card := _make_panel(box)
	card.position = Vector2(16, 16)
	card.custom_minimum_size = Vector2(290, 0)
	add_child(card)

	var cross := Panel.new()
	var cross_style := _style(Color.WHITE, 8)
	cross_style.set_border_width_all(3)
	cross_style.border_color = INK
	cross.add_theme_stylebox_override("panel", cross_style)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.offset_left = -8
	cross.offset_top = -8
	cross.offset_right = 8
	cross.offset_bottom = 8
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cross)

	var fb := VBoxContainer.new()
	feedback = _ui_label("", 30, BLUE)
	feedback_sub = _ui_label("", 20, INK)
	for l in [feedback, feedback_sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fb.add_child(l)
	feedback_panel = _make_panel(fb)
	feedback_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	feedback_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	feedback_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	feedback_panel.offset_bottom = -90
	feedback_panel.modulate.a = 0.0
	feedback_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(feedback_panel)

	var hints := _make_panel(_ui_label("Κλικ: παίρνω · ανοίγω · κόβω · βάζω    Δεξί κλικ: αφήνω    WASD: περπατάω    1–6: συνταγή    F: γεια!    R: ξανά    Esc: ποντίκι", 16, INK))
	hints.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hints.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hints.offset_bottom = -12
	hints_panel = hints
	add_child(hints)

	start_panel = _make_panel(_ui_label("Κάνε κλικ για να παίξεις!", 30, BLUE))
	start_panel.set_anchors_preset(Control.PRESET_CENTER)
	start_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	start_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	start_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(start_panel.get_child(0) as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(start_panel)

	room_label = _ui_label("", 24, BLUE)
	room_panel = _make_panel(room_label)
	room_panel.anchor_left = 1.0
	room_panel.anchor_right = 1.0
	room_panel.anchor_top = 0.0
	room_panel.anchor_bottom = 0.0
	room_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	room_panel.grow_vertical = Control.GROW_DIRECTION_END
	room_panel.offset_right = -16
	room_panel.offset_top = 16
	room_panel.custom_minimum_size = Vector2(260, 0)
	room_panel.visible = false
	add_child(room_panel)


func _arrow(text: String, step: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(44, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", FONT_TITLE)
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, _style(BLUE.lightened(0.2) if state == "hover" else BLUE, 22))
	b.pressed.connect(func(): recipe_pick.emit(_next_index(step)))
	arrows.append(b)
	touch_blockers.append(b)
	return b


func _next_index(step: int) -> int:
	return posmod(recipe_index + step, Ing.RECIPES.size())


## Neue Rezeptkarte: Name, Nummer und die Zutaten (mit Artikel).
func set_recipe(index: int, r: Dictionary) -> void:
	recipe = r
	recipe_index = index
	recipe_title.text = r["name"]
	recipe_count.text = "Συνταγή %d / %d" % [index + 1, Ing.RECIPES.size()]
	for row in recipe_rows.get_children():
		row.queue_free()
	checklist_rows.clear()
	for id in r["items"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		# Farbpunkt als Bildhilfe, Häkchen zusätzlich (nicht nur Farbe)
		var dot := PanelContainer.new()
		dot.custom_minimum_size = Vector2(22, 22)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dot_style := _style(Ing.ITEMS[id]["color"], 12)
		dot_style.set_border_width_all(2)
		dot_style.border_color = INK
		dot.add_theme_stylebox_override("panel", dot_style)
		# Häkchen gezeichnet: die Schriften haben kein ✓-Zeichen
		var mark := Control.new()
		for style in [[7.0, INK], [3.0, Color.WHITE]]:
			var line := Line2D.new()
			line.points = PackedVector2Array([Vector2(6, 12), Vector2(10, 17), Vector2(18, 7)])
			line.width = style[0]
			line.default_color = style[1]
			mark.add_child(line)
		dot.add_child(mark)
		row.add_child(dot)
		var gr := _ui_label(Ing.card_name(r, id), 19, INK)
		row.add_child(gr)
		recipe_rows.add_child(row)
		checklist_rows[id] = {"row": row, "mark": mark, "gr": gr}
	progress.max_value = r["items"].size()
	refresh({})


## Nur wer die Küche leitet, kann das Rezept wechseln.
func set_host(on: bool) -> void:
	is_host = on
	for b in arrows:
		b.modulate.a = 1.0 if on else 0.0
		b.disabled = not on
	refresh_next()


func refresh(done: Dictionary) -> void:
	for id in checklist_rows:
		var r: Dictionary = checklist_rows[id]
		var is_done: bool = done.has(id)
		(r["mark"] as Control).visible = is_done
		(r["gr"] as Label).add_theme_color_override("font_color", GREEN if is_done else INK)
	progress.value = done.size()
	next_button.set_meta("done", not recipe.is_empty() and done.size() == recipe["items"].size())
	refresh_next()


func refresh_next() -> void:
	next_button.visible = is_host and next_button.get_meta("done", false)
	next_button.text = "Επόμενη συνταγή" if touch_mode else "Επόμενη συνταγή (Tab)"


func set_touch_mode(on: bool) -> void:
	touch_mode = on
	hints_panel.visible = not on
	# über den Touch-Knöpfen, damit nichts verdeckt wird
	feedback_panel.offset_bottom = -270 if on else -90
	refresh_next()


func show_room(code: String, players: int) -> void:
	room_panel.visible = code != ""
	room_label.text = "Κωδικός: %s   (%d)" % [code, players]
	room_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	room_panel.reset_size()
	room_panel.offset_right = -16
	room_panel.offset_left = -16 - room_panel.size.x


func say(text: String, sub := "") -> void:
	feedback.text = text
	feedback_sub.text = sub
	feedback_sub.visible = sub != ""
	feedback_panel.reset_size()
	feedback_panel.modulate.a = 1.0
	if feedback_tween and feedback_tween.is_valid():
		feedback_tween.kill()
	feedback_tween = create_tween()
	feedback_tween.tween_interval(4.0)
	feedback_tween.tween_property(feedback_panel, "modulate:a", 0.0, 0.6)


# ---------------------------------------------------------------- Startmenü

func _build_menu() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(420, 0)
	var title := _ui_label("Η κουζίνα", 44, BLUE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _ui_label("Μαγειρεύουμε και μαθαίνουμε ελληνικά!", 18, INK.lightened(0.35))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	box.add_child(HSeparator.new())
	box.add_child(_button("Παίζω μόνος / μόνη", func(): play_solo.emit()))
	box.add_child(_button("Ανοίγω τάξη (εκπαιδευτικός)", func(): host_room.emit(), true))
	box.add_child(HSeparator.new())
	var join := HBoxContainer.new()
	join.add_theme_constant_override("separation", 10)
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "ΚΩΔΙΚΟΣ"
	code_edit.max_length = 6
	code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_edit.add_theme_font_override("font", FONT_GREEK)
	code_edit.add_theme_font_size_override("font_size", 24)
	var edit_style := _style(Color.WHITE, 12)
	edit_style.set_border_width_all(2)
	edit_style.border_color = BLUE
	edit_style.set_content_margin_all(10)
	code_edit.add_theme_stylebox_override("normal", edit_style)
	code_edit.add_theme_stylebox_override("focus", edit_style)
	code_edit.text_submitted.connect(func(_t): _join())
	join.add_child(code_edit)
	var jb := _button("Μπαίνω", _join)
	jb.custom_minimum_size = Vector2(120, 52)
	join.add_child(jb)
	box.add_child(join)
	menu_status = _ui_label("", 16, INK)
	menu_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(menu_status)
	menu = _make_panel(box)
	(menu.get_theme_stylebox("panel") as StyleBoxFlat).set_content_margin_all(32)
	menu.set_anchors_preset(Control.PRESET_CENTER)
	menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(menu)


func _join() -> void:
	keypad.visible = false
	join_room.emit(code_edit.text.strip_edges().to_upper())


## Große Tasten für Tablets: nur die Zeichen, die in Codes vorkommen.
func _build_keypad() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	keypad_display = _ui_label("", 36, BLUE)
	keypad_display.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(keypad_display)
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for ch in CODE_CHARS:
		var k := _key(ch, Vector2(58, 58))
		k.pressed.connect(func():
			if Time.get_ticks_msec() - _keypad_opened > 350 and code_edit.text.length() < 6:
				code_edit.text += ch
				_update_display())
		grid.add_child(k)
	box.add_child(grid)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var back := _key("Σβήνω", Vector2(150, 58))
	back.pressed.connect(func():
		code_edit.text = code_edit.text.left(-1)
		_update_display())
	row.add_child(back)
	var close := _key("Κλείνω", Vector2(150, 58))
	close.pressed.connect(func(): keypad.visible = false)
	row.add_child(close)
	var go := _button("Μπαίνω", _join)
	go.custom_minimum_size = Vector2(150, 58)
	row.add_child(go)
	box.add_child(row)
	keypad = _make_panel(box)
	keypad.set_anchors_preset(Control.PRESET_CENTER)
	keypad.grow_horizontal = Control.GROW_DIRECTION_BOTH
	keypad.grow_vertical = Control.GROW_DIRECTION_BOTH
	keypad.visible = false
	add_child(keypad)


func _open_keypad() -> void:
	_keypad_opened = Time.get_ticks_msec()
	code_edit.release_focus()
	_update_display()
	keypad.visible = true


func _update_display() -> void:
	var shown := code_edit.text + "_".repeat(6 - code_edit.text.length())
	var chars := PackedStringArray()
	for ch in shown:
		chars.append(ch)
	keypad_display.text = " ".join(chars)


func _key(text: String, size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", FONT_GREEK)
	b.add_theme_font_size_override("font_size", 26 if text.length() == 1 else 20)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, BLUE)
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := _style(Color.WHITE if state != "pressed" else CREAM.darkened(0.12), 12)
		sb.set_border_width_all(2)
		sb.border_color = BLUE
		b.add_theme_stylebox_override(state, sb)
	return b


# ---------------------------------------------------------------- Bausteine

func _button(text: String, action: Callable, secondary := false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(380, 52)
	button.add_theme_font_override("font", FONT_GREEK)
	button.add_theme_font_size_override("font_size", 22)
	if secondary:
		for c in ["font_color", "font_hover_color", "font_pressed_color"]:
			button.add_theme_color_override(c, BLUE)
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := _style(Color.WHITE if st != "hover" else CREAM.darkened(0.05), 14)
			sb.set_border_width_all(3)
			sb.border_color = BLUE
			button.add_theme_stylebox_override(st, sb)
	else:
		for state in ["normal", "hover", "pressed", "focus"]:
			button.add_theme_stylebox_override(state, _style(BLUE.lightened(0.2) if state == "hover" else BLUE, 14))
	button.pressed.connect(action)
	return button


func _ui_label(text: String, size: int, color: Color, font: Font = FONT_GREEK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _style(color: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	return sb


func _make_panel(content: Control) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _style(CREAM, 20)
	sb.set_content_margin_all(14)
	sb.set_border_width_all(4)
	sb.border_color = BLUE
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 6
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(content)
	return p
