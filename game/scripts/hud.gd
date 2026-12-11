extends CanvasLayer
## Alles auf dem Bildschirm: Rezeptkarte, Meldungen, Erfolg, Hinweise, Startmenü und Code-Tastatur.
## Alle Texte sind Griechisch. Aussehen siehe ui_theme.gd.

signal play_solo
signal host_room
signal join_room(code: String)
signal recipe_pick(index: int)

const Ing := preload("res://scripts/ingredients.gd")
const UI := preload("res://scripts/ui_theme.gd")
const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

var recipe: Dictionary = {}
var recipe_index := 0
var checklist_rows := {}
var progress: ProgressBar
var progress_label: Label
var recipe_title: Label
var recipe_count: Label
var recipe_icon: TextureRect
var recipe_rows: VBoxContainer
var arrows: Array[Button] = []
var next_button: Button
var feedback: Label
var feedback_sub: Label
var feedback_panel: PanelContainer
var feedback_tween: Tween
var celebrate_panel: PanelContainer
var celebrate_text: Label
var celebrate_sub: Label
var celebrate_icon: TextureRect
var celebrate_tween: Tween
var start_panel: PanelContainer
var menu: Control
var menu_status: Label
var code_edit: LineEdit
var keypad: PanelContainer
var keypad_display: Label
var room_panel: PanelContainer
var room_code_label: Label
var room_players: Label
var hints_panel: Control
var held_panel: PanelContainer
var held_icon: TextureRect
var held_name: Label
var _held_id := ""
var cross_dot: Panel
var cross_ring: Panel
var touch_mode := false
var is_host := true
## Bedienelemente, die Touch-Steuerung nicht als Umschauen/Gehen werten darf
var touch_blockers: Array[Control] = []
var _keypad_opened := 0
var _done_before := {}
var _aim := false
var _t := 0.0


func _ready() -> void:
	_build_hud()
	_build_menu()
	_build_keypad()


func _process(delta: float) -> void:
	_t += delta
	start_panel.visible = not touch_mode and not menu.visible and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	if start_panel.visible:
		start_panel.pivot_offset = start_panel.size / 2.0
		start_panel.scale = Vector2.ONE * (1.0 + sin(_t * 3.0) * 0.025)
	# Zielpunkt: wird zum Ring, wenn man etwas anfassen kann
	var ring_goal := 1.0 if _aim else 0.0
	cross_ring.modulate.a = lerpf(cross_ring.modulate.a, ring_goal, 1.0 - exp(-14.0 * delta))
	cross_ring.scale = Vector2.ONE * lerpf(0.6, 1.0, cross_ring.modulate.a)
	cross_dot.modulate.a = 1.0 - cross_ring.modulate.a * 0.6


## Das Codefeld lässt sich per Touch nicht bedienen (keine Bildschirmtastatur im Browser),
## deshalb öffnet ein Tippen darauf unsere eigene Tastatur.
func _input(event: InputEvent) -> void:
	var t := event as InputEventScreenTouch
	if t == null or not t.pressed or not menu.visible or keypad.visible:
		return
	if code_edit.get_global_rect().grow(8).has_point(t.position):
		_open_keypad()
		get_viewport().set_input_as_handled()


## Was ich in der Hand halte (id aus ingredients.gd, "" = nichts).
func set_held(id: String, word: String) -> void:
	if id == _held_id:
		return
	_held_id = id
	var tw := held_panel.create_tween()
	if id == "":
		tw.tween_property(held_panel, "modulate:a", 0.0, 0.2)
		return
	held_icon.texture = UI.icon(id)
	held_name.text = word
	held_panel.offset_left = held_panel.offset_right   # wächst von rechts nach links
	held_panel.reset_size()
	held_panel.modulate.a = 0.0
	tw.tween_property(held_panel, "modulate:a", 1.0, 0.15)
	UI.pop(held_panel, 1.08, 0.3)


## Schaut man gerade auf etwas, das man anfassen kann?
func set_aim(on: bool) -> void:
	_aim = on


# ---------------------------------------------------------------- Rezeptkarte

func _build_hud() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	# Kopf: blaues Band mit Bild des Gerichts, Name und Pfeilen
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.add_child(_arrow("‹", -1))
	recipe_icon = TextureRect.new()
	recipe_icon.custom_minimum_size = Vector2(58, 58)
	recipe_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	recipe_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(recipe_icon)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	titles.add_theme_constant_override("separation", 2)
	recipe_title = UI.label("", 21, UI.WHITE, UI.title_font())
	recipe_title.autowrap_mode = TextServer.AUTOWRAP_WORD
	titles.add_child(recipe_title)
	recipe_count = UI.label("", 13, Color(1, 1, 1, 0.75), UI.title_font())
	titles.add_child(recipe_count)
	head.add_child(titles)
	head.add_child(_arrow("›", 1))
	var head_style := UI.box(UI.BLUE, 22, 10)
	head_style.corner_radius_bottom_left = 0
	head_style.corner_radius_bottom_right = 0
	col.add_child(UI.panel(head, head_style))

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	var prog_row := HBoxContainer.new()
	prog_row.add_theme_constant_override("separation", 10)
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(0, 12)
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress.add_theme_stylebox_override("background", UI.box(UI.PAPER, 6))
	progress.add_theme_stylebox_override("fill", UI.box(UI.GREEN, 6))
	prog_row.add_child(progress)
	progress_label = UI.label("", 15, UI.INK_SOFT, UI.title_font())
	prog_row.add_child(progress_label)
	body.add_child(prog_row)
	recipe_rows = VBoxContainer.new()
	recipe_rows.add_theme_constant_override("separation", 3)
	body.add_child(recipe_rows)
	next_button = UI.button("Επόμενη συνταγή", UI.GREEN, UI.WHITE, 18)
	next_button.pressed.connect(func(): recipe_pick.emit(_next_index(1)))
	next_button.visible = false
	touch_blockers.append(next_button)
	body.add_child(next_button)
	var body_style := UI.box(UI.CREAM, 22, 12)
	body_style.corner_radius_top_left = 0
	body_style.corner_radius_top_right = 0
	col.add_child(UI.panel(body, body_style))
	var card := UI.panel(col, UI.card(Color.TRANSPARENT, 22, 0))
	card.position = Vector2(16, 16)
	card.custom_minimum_size = Vector2(318, 0)
	add_child(card)

	# Zielpunkt in der Bildmitte: Punkt, beim Anvisieren ein Ring
	cross_dot = _circle(10.0, UI.WHITE, UI.INK, 2)
	cross_ring = _circle(30.0, Color(1, 1, 1, 0.12), UI.WHITE, 3)
	cross_ring.modulate.a = 0.0
	for c in [cross_ring, cross_dot]:
		c.set_anchors_preset(Control.PRESET_CENTER)
		var r: float = c.custom_minimum_size.x / 2.0
		c.offset_left = -r
		c.offset_top = -r
		c.offset_right = r
		c.offset_bottom = r
		c.pivot_offset = Vector2(r, r)
		add_child(c)

	# Meldung unten: weiße Sprechblase
	var fb := VBoxContainer.new()
	fb.add_theme_constant_override("separation", 2)
	feedback = UI.label("", 27, UI.BLUE, UI.title_font())
	feedback_sub = UI.label("", 20, UI.INK)
	for l in [feedback, feedback_sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fb.add_child(l)
	var fb_style := UI.card(UI.WHITE, 26, 0)
	fb_style.content_margin_left = 28
	fb_style.content_margin_right = 28
	fb_style.content_margin_top = 12
	fb_style.content_margin_bottom = 14
	feedback_panel = UI.panel(fb, fb_style)
	feedback_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	feedback_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	feedback_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	feedback_panel.offset_bottom = -78
	feedback_panel.modulate.a = 0.0
	feedback_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(feedback_panel)

	# Fertiges Gericht: goldenes Band oben in der Mitte
	var cb := HBoxContainer.new()
	cb.add_theme_constant_override("separation", 14)
	celebrate_icon = TextureRect.new()
	celebrate_icon.custom_minimum_size = Vector2(84, 84)
	celebrate_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	celebrate_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cb.add_child(celebrate_icon)
	var ct := VBoxContainer.new()
	ct.alignment = BoxContainer.ALIGNMENT_CENTER
	celebrate_text = UI.label("", 25, UI.INK, UI.title_font())
	celebrate_text.autowrap_mode = TextServer.AUTOWRAP_WORD
	celebrate_text.custom_minimum_size = Vector2(500, 0)
	celebrate_sub = UI.label("", 21, UI.INK_SOFT)
	ct.add_child(celebrate_text)
	ct.add_child(celebrate_sub)
	cb.add_child(ct)
	var cs := UI.card(UI.GOLD.lightened(0.55), 28, 0)
	cs.content_margin_left = 18
	cs.content_margin_right = 30
	cs.content_margin_top = 10
	cs.content_margin_bottom = 10
	cs.border_color = UI.GOLD
	cs.set_border_width_all(4)
	celebrate_panel = UI.panel(cb, cs)
	celebrate_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	celebrate_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	celebrate_panel.offset_top = 28
	celebrate_panel.modulate.a = 0.0
	celebrate_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(celebrate_panel)

	# Was ich gerade in der Hand habe: „Κρατάω: …“ mit Bild, über der Tastenhilfe
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.add_child(UI.label("Κρατάω:", 17, UI.INK_SOFT, UI.title_font()))
	held_icon = TextureRect.new()
	held_icon.custom_minimum_size = Vector2(34, 34)
	held_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	held_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(held_icon)
	held_name = UI.label("", 21, UI.INK)
	hb.add_child(held_name)
	var hs := UI.card(UI.CREAM, 20, 0)
	hs.content_margin_left = 16
	hs.content_margin_right = 18
	hs.content_margin_top = 4
	hs.content_margin_bottom = 4
	held_panel = UI.panel(hb, hs)
	held_panel.anchor_left = 1.0
	held_panel.anchor_right = 1.0
	held_panel.anchor_top = 1.0
	held_panel.anchor_bottom = 1.0
	held_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	held_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	held_panel.offset_right = -20
	held_panel.offset_bottom = -62
	held_panel.modulate.a = 0.0
	held_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(held_panel)

	# Tastenhilfe unten: kleine Tasten mit dem griechischen Verb daneben
	var hints := HBoxContainer.new()
	hints.add_theme_constant_override("separation", 16)
	for h in [["Κλικ", "παίρνω · ανοίγω · κόβω · βάζω"], ["Δεξί κλικ", "αφήνω"], ["W A S D", "περπατάω"],
			["1–6", "συνταγή"], ["F", "γεια!"], ["R", "ξανά"], ["Esc", "ποντίκι"]]:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		var cap_style := UI.box(UI.WHITE, 7)
		cap_style.content_margin_left = 7
		cap_style.content_margin_right = 7
		cap_style.content_margin_top = 1
		cap_style.content_margin_bottom = 2
		cap_style.border_width_bottom = 3
		cap_style.border_color = Color("b9c3d6")
		item.add_child(UI.panel(UI.label(h[0], 13, UI.INK, UI.title_font()), cap_style))
		item.add_child(UI.label(h[1], 16, UI.WHITE))
		hints.add_child(item)
	var hint_style := UI.box(Color(0.08, 0.12, 0.24, 0.62), 18)
	hint_style.content_margin_left = 18
	hint_style.content_margin_right = 18
	hint_style.content_margin_top = 7
	hint_style.content_margin_bottom = 7
	hints_panel = UI.panel(hints, hint_style)
	hints_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hints_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hints_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hints_panel.offset_bottom = -12
	hints_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hints_panel)

	var sp := UI.card(UI.BLUE, 30, 0)
	sp.content_margin_left = 30
	sp.content_margin_right = 30
	sp.content_margin_top = 14
	sp.content_margin_bottom = 16
	sp.border_width_bottom = 5
	sp.border_color = UI.BLUE_DARK
	start_panel = UI.panel(UI.label("Κάνε κλικ για να παίξεις!", 28, UI.WHITE, UI.title_font()), sp)
	start_panel.set_anchors_preset(Control.PRESET_CENTER)
	start_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	start_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	start_panel.offset_top = 70
	start_panel.offset_bottom = 70
	start_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(start_panel)

	var room := VBoxContainer.new()
	room.add_theme_constant_override("separation", 0)
	room.add_child(UI.label("Κωδικός τάξης", 13, UI.INK_SOFT, UI.title_font()))
	room_code_label = UI.label("", 30, UI.BLUE, UI.title_font())
	room.add_child(room_code_label)
	room_players = UI.label("", 15, UI.INK)
	room.add_child(room_players)
	for l in room.get_children():
		(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_panel = UI.panel(room, UI.card(UI.CREAM, 20, 12))
	room_panel.anchor_left = 1.0
	room_panel.anchor_right = 1.0
	room_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	room_panel.offset_right = -16
	room_panel.offset_top = 16
	room_panel.custom_minimum_size = Vector2(190, 0)
	room_panel.visible = false
	add_child(room_panel)


func _arrow(text: String, step: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(38, 38)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UI.title_font())
	b.add_theme_font_size_override("font_size", 28)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, UI.WHITE)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := UI.box(Color(1, 1, 1, 0.28 if state == "hover" else (0.08 if state == "pressed" else 0.16)), 19)
		sb.content_margin_bottom = 6
		b.add_theme_stylebox_override(state, sb)
	b.pressed.connect(func(): recipe_pick.emit(_next_index(step)))
	arrows.append(b)
	touch_blockers.append(b)
	return b


func _circle(d: float, fill: Color, border: Color, width: int) -> Panel:
	var p := Panel.new()
	var sb := UI.box(fill, int(d / 2.0))
	sb.set_border_width_all(width)
	sb.border_color = border
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(d, d)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _next_index(step: int) -> int:
	return posmod(recipe_index + step, Ing.RECIPES.size())


## Neue Rezeptkarte: Bild, Name, Nummer und die Zutaten (mit Bild und Artikel).
func set_recipe(index: int, r: Dictionary) -> void:
	recipe = r
	recipe_index = index
	recipe_title.text = r["name"]
	recipe_count.text = "Συνταγή %d / %d" % [index + 1, Ing.RECIPES.size()]
	recipe_icon.texture = UI.icon("dish_" + str(r.get("key", "")))
	for row in recipe_rows.get_children():
		row.queue_free()
	checklist_rows.clear()
	_done_before.clear()
	for id in r["items"]:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		line.add_child(UI.icon_bubble(UI.icon(id), 36, UI.WHITE))
		var gr := UI.label(Ing.card_name(r, id), 19, UI.INK)
		gr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(gr)
		# Häkchen-Kreis: leer, beim Erledigen grün mit weißem Haken (gezeichnet, die Schriften haben kein ✓)
		var check := _circle(24.0, UI.WHITE, Color("c9cfdb"), 3)
		check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var mark := Control.new()
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tick := Line2D.new()
		tick.points = PackedVector2Array([Vector2(6.5, 12.5), Vector2(10.5, 16.5), Vector2(17.5, 8)])
		tick.width = 3.2
		tick.default_color = UI.WHITE
		tick.joint_mode = Line2D.LINE_JOINT_ROUND
		tick.begin_cap_mode = Line2D.LINE_CAP_ROUND
		tick.end_cap_mode = Line2D.LINE_CAP_ROUND
		mark.add_child(tick)
		check.add_child(mark)
		line.add_child(check)
		var row_style := UI.box(Color.TRANSPARENT, 14)
		row_style.content_margin_left = 4
		row_style.content_margin_right = 6
		row_style.content_margin_top = 2
		row_style.content_margin_bottom = 2
		var row := UI.panel(line, row_style)
		recipe_rows.add_child(row)
		checklist_rows[id] = {"row": row, "mark": mark, "gr": gr, "check": check, "style": row_style}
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
		(r["gr"] as Label).add_theme_color_override("font_color", UI.GREEN.darkened(0.15) if is_done else UI.INK)
		var cs := (r["check"] as Panel).get_theme_stylebox("panel") as StyleBoxFlat
		cs.bg_color = UI.GREEN if is_done else UI.WHITE
		cs.border_color = UI.GREEN if is_done else Color("c9cfdb")
		(r["style"] as StyleBoxFlat).bg_color = UI.GREEN_SOFT if is_done else Color.TRANSPARENT
		if is_done and not _done_before.has(id):
			UI.pop(r["check"], 1.45, 0.45)
			UI.pop(r["row"], 1.04, 0.35)
	_done_before = done.duplicate()
	var tw := create_tween()
	tw.tween_property(progress, "value", float(done.size()), 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	progress_label.text = "%d / %d" % [done.size(), int(progress.max_value)]
	next_button.set_meta("done", not recipe.is_empty() and done.size() == recipe["items"].size())
	refresh_next()


func refresh_next() -> void:
	var show: bool = is_host and next_button.get_meta("done", false)
	if show and not next_button.visible:
		next_button.visible = true
		UI.pop(next_button, 1.08, 0.4)
	next_button.visible = show
	next_button.text = "Επόμενη συνταγή" if touch_mode else "Επόμενη συνταγή  (Tab)"


func set_touch_mode(on: bool) -> void:
	touch_mode = on
	hints_panel.visible = not on
	held_panel.offset_bottom = -345 if on else -62
	# über den Touch-Knöpfen, damit nichts verdeckt wird
	feedback_panel.offset_bottom = -270 if on else -78
	refresh_next()


func show_room(code: String, players: int) -> void:
	room_panel.visible = code != ""
	room_code_label.text = " ".join(PackedStringArray(Array(code.split("")).filter(func(s): return s != "")))
	room_players.text = "1 παίκτης" if players == 1 else "%d παίκτες" % players


## Meldung unten: springt sanft herein, bleibt kurz und blendet aus.
func say(text: String, sub := "") -> void:
	feedback.text = text
	feedback_sub.text = sub
	feedback_sub.visible = sub != ""
	feedback_panel.reset_size()
	feedback_panel.offset_left = -feedback_panel.size.x / 2.0
	feedback_panel.offset_right = feedback_panel.size.x / 2.0
	feedback_panel.pivot_offset = Vector2(feedback_panel.size.x / 2.0, feedback_panel.size.y)
	if feedback_tween and feedback_tween.is_valid():
		feedback_tween.kill()
	feedback_tween = create_tween()
	feedback_tween.set_parallel()
	feedback_tween.tween_property(feedback_panel, "modulate:a", 1.0, 0.12)
	feedback_panel.scale = Vector2(0.86, 0.86)
	feedback_tween.tween_property(feedback_panel, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	feedback_tween.chain().tween_interval(3.6)
	feedback_tween.chain().tween_property(feedback_panel, "modulate:a", 0.0, 0.5)


## Gericht fertig: goldenes Band mit Bild, springt herein und wackelt kurz.
func celebrate(text: String, sub: String, key: String) -> void:
	# dieselbe Meldung nicht noch einmal unten zeigen
	if feedback_tween and feedback_tween.is_valid():
		feedback_tween.kill()
	feedback_panel.modulate.a = 0.0
	celebrate_text.text = text
	celebrate_sub.text = sub
	celebrate_icon.texture = UI.icon("dish_" + key)
	celebrate_panel.reset_size()
	# mittig über dem freien Bereich rechts neben der Rezeptkarte
	var shift := 170.0
	celebrate_panel.offset_left = shift - celebrate_panel.size.x / 2.0
	celebrate_panel.offset_right = shift + celebrate_panel.size.x / 2.0
	celebrate_panel.pivot_offset = celebrate_panel.size / 2.0
	if celebrate_tween and celebrate_tween.is_valid():
		celebrate_tween.kill()
	celebrate_panel.scale = Vector2(0.4, 0.4)
	celebrate_panel.rotation = 0.0
	celebrate_tween = create_tween()
	celebrate_tween.set_parallel()
	celebrate_tween.tween_property(celebrate_panel, "modulate:a", 1.0, 0.15)
	celebrate_tween.tween_property(celebrate_panel, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	celebrate_tween.chain().tween_property(celebrate_panel, "rotation", 0.035, 0.12)
	celebrate_tween.chain().tween_property(celebrate_panel, "rotation", -0.035, 0.18)
	celebrate_tween.chain().tween_property(celebrate_panel, "rotation", 0.0, 0.12)
	celebrate_tween.chain().tween_interval(3.4)
	celebrate_tween.chain().tween_property(celebrate_panel, "modulate:a", 0.0, 0.6)


# ---------------------------------------------------------------- Startmenü

func _build_menu() -> void:
	menu = Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(menu)
	# Küche dahinter abdunkeln
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.12, 0.26, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(dim)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size = Vector2(440, 0)
	# die sechs Gerichte als Bildreihe
	var dishes := HBoxContainer.new()
	dishes.alignment = BoxContainer.ALIGNMENT_CENTER
	dishes.add_theme_constant_override("separation", 4)
	for r in Ing.RECIPES:
		var t := TextureRect.new()
		t.texture = UI.icon("dish_" + str(r["key"]))
		t.custom_minimum_size = Vector2(62, 62)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		dishes.add_child(t)
	box.add_child(dishes)
	var title := UI.label("Η κουζίνα", 50, UI.BLUE, UI.title_font())
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := UI.label("Μαγειρεύουμε και μαθαίνουμε ελληνικά!", 20, UI.INK_SOFT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	box.add_child(_gap(6))
	var solo := UI.button("Παίζω μόνος / μόνη", UI.BLUE, UI.WHITE, 21)
	solo.pressed.connect(func(): play_solo.emit())
	box.add_child(solo)
	var host := UI.button("Ανοίγω τάξη (εκπαιδευτικός)", UI.WHITE, UI.BLUE, 19, Color("c5d6ef"))
	host.pressed.connect(func(): host_room.emit())
	box.add_child(host)
	box.add_child(_gap(4))
	var join_title := UI.label("Έχεις κωδικό τάξης;", 16, UI.INK_SOFT, UI.title_font())
	join_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(join_title)
	var join := HBoxContainer.new()
	join.add_theme_constant_override("separation", 10)
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "ΚΩΔΙΚΟΣ"
	code_edit.max_length = 6
	code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_edit.add_theme_font_override("font", UI.title_font())
	code_edit.add_theme_font_size_override("font_size", 24)
	code_edit.add_theme_color_override("font_color", UI.INK)
	code_edit.add_theme_color_override("font_placeholder_color", Color("aab3c5"))
	for st in ["normal", "focus"]:
		var es := UI.box(UI.WHITE, 16, 10)
		es.set_border_width_all(3)
		es.border_color = UI.BLUE if st == "focus" else Color("c5d6ef")
		code_edit.add_theme_stylebox_override(st, es)
	code_edit.text_submitted.connect(func(_t): _join())
	join.add_child(code_edit)
	var jb := UI.button("Μπαίνω", UI.GREEN, UI.WHITE, 20)
	jb.custom_minimum_size = Vector2(130, 0)
	jb.pressed.connect(_join)
	join.add_child(jb)
	box.add_child(join)
	menu_status = UI.label("", 16, UI.INK)
	menu_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(menu_status)
	var card := UI.panel(box, UI.card(UI.CREAM, 30, 34))
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	menu.add_child(card)


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _join() -> void:
	keypad.visible = false
	join_room.emit(code_edit.text.strip_edges().to_upper())


## Große Tasten für Tablets: nur die Zeichen, die in Codes vorkommen.
func _build_keypad() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	keypad_display = UI.label("", 36, UI.BLUE, UI.title_font())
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
	var go := UI.button("Μπαίνω", UI.GREEN, UI.WHITE, 20)
	go.custom_minimum_size = Vector2(150, 58)
	go.pressed.connect(_join)
	row.add_child(go)
	box.add_child(row)
	keypad = UI.panel(box, UI.card(UI.CREAM, 26, 22))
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
	var b := UI.button(text, UI.WHITE, UI.BLUE, 24 if text.length() == 1 else 19, Color("c5d6ef"))
	b.custom_minimum_size = size
	return b
