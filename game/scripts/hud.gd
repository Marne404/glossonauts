extends CanvasLayer
## Alles auf dem Bildschirm: Rezeptkarte, Meldungen, Hinweise und das Startmenü.

signal play_solo
signal host_room
signal join_room(code: String)
signal recipe_selected(index: int)

const Ing := preload("res://scripts/ingredients.gd")
const FONT_TITLE := preload("res://fonts/LuckiestGuy.ttf")
const FONT_GREEK := preload("res://fonts/ComicRelief-Bold.ttf")
const INK := Color(0.12, 0.17, 0.32)
const BLUE := Color(0.05, 0.34, 0.69)
const CREAM := Color(1.0, 0.97, 0.9)
const GREEN := Color(0.09, 0.48, 0.2)

var recipe: Array = []
var recipes: Array = []
var recipe_name := "Χωριάτικη σαλάτα"
var recipe_picker: OptionButton
var recipe_box: VBoxContainer
var recipe_title: Label
var next_recipe_button: Button
var checklist_rows := {}
var progress: ProgressBar
var font_en: FontVariation
var feedback: Label
var feedback_en: Label
var feedback_panel: PanelContainer
var feedback_tween: Tween
var start_panel: PanelContainer
var menu: PanelContainer
var menu_status: Label
var code_edit: LineEdit
var room_panel: PanelContainer
var room_label: Label
var hints_panel: PanelContainer
var touch_mode := false


func _ready() -> void:
	font_en = FontVariation.new()
	font_en.base_font = FONT_TITLE
	font_en.fallbacks = [FONT_GREEK]
	_build_hud()
	_build_menu()


func _process(_delta: float) -> void:
	start_panel.visible = not menu.visible and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED


func _build_hud() -> void:

	# Rezeptkarte
	var box := VBoxContainer.new()
	recipe_box = box
	box.add_theme_constant_override("separation", 6)
	recipe_title = _ui_label(recipe_name, 26, BLUE, FONT_GREEK)
	box.add_child(recipe_title)
	if not recipes.is_empty():
		recipe_picker = OptionButton.new()
		recipe_picker.add_theme_font_override("font", FONT_GREEK)
		recipe_picker.add_theme_font_size_override("font_size", 17)
		for entry in recipes:
			recipe_picker.add_item(str(entry["name"]))
		recipe_picker.item_selected.connect(func(index: int): recipe_selected.emit(index))
		box.add_child(recipe_picker)
	progress = ProgressBar.new()
	progress.max_value = recipe.size()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(0, 8)
	progress.add_theme_stylebox_override("background", _style(Color(0.86, 0.82, 0.72), 8))
	progress.add_theme_stylebox_override("fill", _style(GREEN, 8))
	box.add_child(progress)
	for id in recipe:
		_add_recipe_row(str(id))
	next_recipe_button = _button("Επόμενη συνταγή", func(): recipe_selected.emit((recipe_picker.selected + 1) % recipes.size()))
	next_recipe_button.custom_minimum_size = Vector2(260, 46)
	next_recipe_button.visible = false
	box.add_child(next_recipe_button)
	var checklist := _make_panel(box)
	checklist.position = Vector2(16, 16)
	add_child(checklist)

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
	feedback = _ui_label("", 28, BLUE, FONT_GREEK)
	feedback_en = _ui_label("", 22, INK)
	for l in [feedback, feedback_en]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fb.add_child(l)
	feedback_panel = _make_panel(fb)
	feedback_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	feedback_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	feedback_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	feedback_panel.offset_bottom = -90
	feedback_panel.modulate.a = 0.0
	add_child(feedback_panel)

	var hints := _make_panel(_ui_label("Κλικ: πάρε · κόψε · πρόσθεσε    Δεξί κλικ: άφησε    WASD: κίνηση    F: χαιρέτησε    R: ξανά", 16, INK, FONT_GREEK))
	hints.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hints.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hints.offset_bottom = -12
	hints_panel = hints
	add_child(hints)

	start_panel = _make_panel(_ui_label("Άγγιξε ή κάνε κλικ για να παίξεις!", 30, BLUE, FONT_GREEK))
	start_panel.set_anchors_preset(Control.PRESET_CENTER)
	start_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	start_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	start_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(start_panel.get_child(0) as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(start_panel)

	room_label = _ui_label("", 24, BLUE, FONT_GREEK)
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


func _build_menu() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(420, 0)
	var title := _ui_label("Η κουζίνα", 44, BLUE, FONT_GREEK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _ui_label("Μαγειρεύουμε και μαθαίνουμε ελληνικά!", 18, INK.lightened(0.35))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	box.add_child(HSeparator.new())
	box.add_child(_button("Παίξε μόνος", func(): play_solo.emit()))
	box.add_child(_button("Άνοιξε τάξη", func(): host_room.emit(), true))
	box.add_child(HSeparator.new())
	var join := HBoxContainer.new()
	join.add_theme_constant_override("separation", 10)
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "ΚΩΔΙΚΟΣ"
	code_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	code_edit.context_menu_enabled = true
	code_edit.focus_mode = Control.FOCUS_ALL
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
	join.add_child(code_edit)
	var jb := _button("Μπες", func(): join_room.emit(code_edit.text.strip_edges().to_upper()))
	jb.custom_minimum_size = Vector2(120, 52)
	join.add_child(jb)
	box.add_child(join)
	menu_status = _ui_label("", 16, INK, FONT_GREEK)
	menu_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(menu_status)
	menu = _make_panel(box)
	(menu.get_theme_stylebox("panel") as StyleBoxFlat).set_content_margin_all(32)
	menu.set_anchors_preset(Control.PRESET_CENTER)
	menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(menu)


func _button(text: String, action: Callable, secondary := false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(380, 52)
	if secondary:
		button.add_theme_color_override("font_color", BLUE)
		button.add_theme_color_override("font_hover_color", BLUE)
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := _style(Color.WHITE if st != "hover" else CREAM.darkened(0.05), 14)
			sb.set_border_width_all(3)
			sb.border_color = BLUE
			button.add_theme_stylebox_override(st, sb)
		button.add_theme_font_override("font", FONT_GREEK)
		button.add_theme_font_size_override("font_size", 22)
		button.pressed.connect(action)
		return button
	button.add_theme_font_override("font", FONT_GREEK)
	button.add_theme_font_size_override("font_size", 22)
	for state in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, _style(BLUE.lightened(0.2) if state == "hover" else BLUE, 14))
	button.pressed.connect(action)
	return button


func set_touch_mode(on: bool) -> void:
	touch_mode = on
	hints_panel.visible = not on


func show_room(code: String, players: int) -> void:
	room_panel.visible = code != ""
	room_label.text = "Κωδικός: %s   (%d παίκτες)" % [code, players]
	room_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	room_panel.reset_size()
	room_panel.offset_right = -16
	room_panel.offset_left = -16 - room_panel.size.x


func _add_recipe_row(id: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var dot := PanelContainer.new()
	dot.custom_minimum_size = Vector2(22, 22)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var dot_style := _style(Ing.ITEMS[id]["color"], 12)
	dot_style.set_border_width_all(2)
	dot_style.border_color = INK
	dot.add_theme_stylebox_override("panel", dot_style)
	var mark := Control.new()
	for style in [[7.0, INK], [3.0, Color.WHITE]]:
		var line := Line2D.new()
		line.points = PackedVector2Array([Vector2(6, 12), Vector2(10, 17), Vector2(18, 7)])
		line.width = style[0]
		line.default_color = style[1]
		mark.add_child(line)
	dot.add_child(mark)
	row.add_child(dot)
	var gr := _ui_label(str(Ing.ITEMS[id]["gr"]), 19, INK, FONT_GREEK)
	row.add_child(gr)
	recipe_box.add_child(row)
	checklist_rows[id] = {"row": row, "mark": mark, "gr": gr}


func rebuild_recipe() -> void:
	for entry in checklist_rows.values():
		var row: Control = entry["row"]
		if is_instance_valid(row):
			row.queue_free()
	checklist_rows.clear()
	recipe_title.text = recipe_name
	progress.max_value = recipe.size()
	for id in recipe:
		_add_recipe_row(str(id))
	recipe_picker.select(recipe_picker.get_item_index(recipe_picker.get_item_id(recipe_picker.selected)))
	next_recipe_button.visible = false


func show_recipe_success() -> void:
	next_recipe_button.visible = true


func refresh(done: Dictionary) -> void:
	for id in recipe:
		var r: Dictionary = checklist_rows[id]
		var is_done: bool = done.has(id)
		(r["mark"] as Control).visible = is_done
		(r["gr"] as Label).add_theme_color_override("font_color", GREEN if is_done else INK)
	progress.value = done.size()
	if done.size() < recipe.size():
		next_recipe_button.visible = false


func say(greek: String, _english: String = "") -> void:
	feedback.text = greek
	feedback_en.text = ""
	feedback_panel.reset_size()
	feedback_panel.modulate.a = 1.0
	if feedback_tween and feedback_tween.is_valid():
		feedback_tween.kill()
	feedback_tween = create_tween()
	feedback_tween.tween_interval(4.0)
	feedback_tween.tween_property(feedback_panel, "modulate:a", 0.0, 0.6)


func _ui_label(text: String, size: int, color: Color, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font else font_en)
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
