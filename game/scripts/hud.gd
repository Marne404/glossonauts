extends CanvasLayer
## Alles auf dem Bildschirm: Rezeptkarte, Meldungen, Erfolg, Hinweise, Startmenü und Code-Tastatur.
## Alle Texte sind Griechisch. Aussehen siehe ui_theme.gd.

signal play_solo
signal host_room
signal join_room(code: String)
## Vor (1) oder zurück (−1) blättern: Rezept bzw. Auftrag
signal recipe_pick(step: int)
signal hide_pick
signal mode_pick(competitive: bool)
signal emote_pick(id: String)
signal open_wardrobe
signal sound_toggle

const Ing := preload("res://scripts/ingredients.gd")
const UI := preload("res://scripts/ui_theme.gd")
const People := preload("res://scripts/people.gd")
const Rooms := preload("res://scripts/rooms.gd")
const Motion := preload("res://scripts/ui_motion.gd")
const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

var recipe: Dictionary = {}
var recipe_index := 0
## Schlüssel eines Schritts bzw. einer Zutat darin ("2:patata", "5") -> {"mark", "gr", "check", "who", "row"}
var checklist_rows := {}
## Je Schritt des Rezepts: {"row", "style", "text", "badge", "num", "mark", "count", "who", "items", "keys"}
var step_rows: Array = []
var progress: ProgressBar
var progress_label: Label
var recipe_title: Label
const TITLE_WIDTH := 150.0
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
var _celebrate_slot: PanelContainer
var _celebrating := false
var _glide: Tween
var _glide_to := Vector2.ZERO
## Häkchen vor der Meldung: Dieser Handgriff hat einen Schritt geschafft
var _pill_tick: Panel
var _pill_mark: Control
var _said_ms := -10000
var _praise_ms := -10000
## meine Spieler-Nummer (nur eigene Schritte bekommen das Häkchen in der Meldung)
var me := 1
## Wann die Karte zuletzt gewechselt hat: was dann schon erledigt ist, steht einfach da
var _card_ms := -10000
var _progress_tween: Tween
var start_panel: PanelContainer
## Nur der Schalter „Menü offen?“ – was man sieht (menu_look), kommt und geht dazu von selbst (_move_menu)
var menu: Control
var menu_look: Control
var _menu_shade: TextureRect
var _menu_title: Array[Label] = []
var _menu_sub: Label
var _menu_card: PanelContainer
var _menu_keys: Array[Control] = []
var _menu_at := -1
var _menu_ring: Panel
var _menu_shown := false
## Bilder abwarten, bis das Laden vorbei ist: sonst verschluckt der erste Ruckler die Bewegung
var _menu_wait := 4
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
var recipe_card: PanelContainer
var cross_ring: Panel
var touch_mode := false
var is_host := true
## Wettkampf: Umschalter (Μαζί / Αγώνας) und Punktestand auf der Rezeptkarte
var mode_buttons: Array[Button] = []
var score_label: Label
var competitive := false
var emote_bar: PanelContainer
var wardrobe_button: Button
var sound_button: Button
var top_bar: HBoxContainer
## Bedienelemente, die Touch-Steuerung nicht als Umschauen/Gehen werten darf
var touch_blockers: Array[Control] = []
## Ein Fenster liegt über dem Spiel (Garderobe): kein „Klick zum Spielen“ darunter
var overlay := false
## Karte zeigt gerade ein Rezept (Küche) oder einen Auftrag (andere Räume)
var is_mission := false
var mode_row: HBoxContainer
## Ohne Maus: andere Tastenhilfe, und der Ring sitzt auf dem ausgewählten Ding (INF = Bildmitte)
var key_mode := false
var hint_rows: Array[HBoxContainer] = []
var _ring_at := Vector2.INF
## Suchspiel: Frage und Hinweis oben in der Mitte
var hide_button: Button
var hide_panel: PanelContainer
var hide_ask: Label
var hide_hint: Label
var hide_score: Label
## Tauziehen
var tug_panel: PanelContainer
var tug_bar: ProgressBar
var tug_name: Label
var _keypad_opened := 0
var _keypad_on := false
var _done_before := {}
## Pause (Maus frei): 0..1, weich ein- und ausgeblendet
var _pause := 0.0
var _pause_dim: ColorRect
var _emotes_on := false
var _hud_up := false
## Die Karte, die gerade weggezogen wird (Rezept oder Raum gewechselt)
var _old_card: Control
var _aim := false
var _t := 0.0


func _ready() -> void:
	_build_hud()
	_build_menu()
	_build_keypad()


func _process(delta: float) -> void:
	_t += delta
	var paused := not touch_mode and not key_mode and not menu.visible and not overlay and not _emotes_on \
		and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	# beim Schließen eines Fensters ist die Maus kurz frei: erst nach einem Augenblick zeigen
	_pause = move_toward(_pause, 1.0 if paused else -0.6, delta / (0.26 if paused else 0.16)) if paused or _pause > -0.6 else -0.6
	var shown := smoothstep(0.0, 1.0, _pause)
	start_panel.visible = shown > 0.0
	start_panel.modulate.a = shown
	_pause_dim.visible = shown > 0.0
	_pause_dim.modulate.a = shown
	_move_menu()
	# im Startmenü nur das Menü zeigen
	var playing := not menu.visible
	# unter einem Fenster (Buch, Puzzle, Garderobe) räumt die Oberfläche das Feld: nichts schaut dahinter hervor
	var up := playing and not overlay
	if up != _hud_up:
		_hud_up = up
		if up:
			# beim Spielstart kommen Karte und Knöpfe herein, während die Kamera noch fliegt
			var wait := 0.4 if menu_look.visible else 0.05
			Motion.arrive(recipe_card, Vector2(-400, 0), wait, 1.0, -0.06)
			recipe_card.modulate.a = 1.0
			Motion.arrive(top_bar, Vector2(0, -80), wait + 0.08, 1.0)
			Motion.arrive(hints_panel, Vector2(0, 50), wait + 0.14, 1.0)
		else:
			Motion.leave(recipe_card, Vector2(-400, 0))
			Motion.leave(top_bar, Vector2(0, -80))
			Motion.leave(hints_panel, Vector2(0, 50))
	# die Karte schrumpft mit, wenn der nächste Schritt oder Auftrag kürzer ist
	recipe_card.size.y = recipe_card.get_combined_minimum_size().y
	if touch_mode:
		hints_panel.visible = false
	elif _hud_up:
		hints_panel.visible = true
	# schmale Fenster (4:3): die Tastenhilfe schrumpft, statt rechts abgeschnitten zu werden
	var room_x := get_viewport().get_visible_rect().size.x - 28.0
	hints_panel.pivot_offset = Vector2(hints_panel.size.x / 2.0, hints_panel.size.y)
	hints_panel.scale = Vector2.ONE * minf(1.0, room_x / maxf(hints_panel.size.x, 1.0))
	hide_panel.visible = playing and hide_ask.text != "" and not overlay
	hide_panel.modulate.a = 1.0 - celebrate_panel.modulate.a
	if not playing and _emotes_on:
		close_emotes()
	cross_dot.visible = _hud_up
	cross_ring.visible = _hud_up
	room_panel.modulate.a = move_toward(room_panel.modulate.a, 1.0 if _hud_up else 0.0, delta * 5.0)
	held_panel.offset_transform_enabled = true
	held_panel.offset_transform_position.y = lerpf(held_panel.offset_transform_position.y, 0.0 if _hud_up else 150.0, 1.0 - exp(-14.0 * delta))
	if feedback_panel.modulate.a > 0.0:
		_place_feedback()
	if start_panel.visible:
		start_panel.pivot_offset = start_panel.size / 2.0
		start_panel.scale = Vector2.ONE * (lerpf(0.94, 1.0, shown) + sin(_t * 3.0) * 0.02)
	# Zielpunkt: wird zum Ring, wenn man etwas anfassen kann
	var ring_goal := 1.0 if _aim else 0.0
	cross_ring.modulate.a = lerpf(cross_ring.modulate.a, ring_goal, 1.0 - exp(-14.0 * delta))
	cross_ring.scale = Vector2.ONE * lerpf(0.6, 1.0, cross_ring.modulate.a)
	cross_dot.modulate.a = 0.0 if key_mode else 1.0 - cross_ring.modulate.a * 0.6
	var mid := get_viewport().get_visible_rect().size / 2.0
	var goal := _ring_at if _ring_at.is_finite() else mid
	var at := cross_ring.position + cross_ring.pivot_offset
	at = at.lerp(goal, 1.0 - exp(-20.0 * delta)) if key_mode else goal
	cross_ring.position = at - cross_ring.pivot_offset


## Das Codefeld lässt sich per Touch nicht bedienen (keine Bildschirmtastatur im Browser),
## deshalb öffnet ein Tippen darauf unsere eigene Tastatur.
func _input(event: InputEvent) -> void:
	var t := event as InputEventScreenTouch
	if t == null or not t.pressed or not menu.visible or overlay or keypad.visible:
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


## Tastenhilfe passend zur Steuerung.
func set_key_mode(on: bool) -> void:
	if on == key_mode:
		return
	key_mode = on
	hint_rows[0].visible = not on
	hint_rows[1].visible = on
	_fit_mid(hints_panel)


## Auf den Inhalt schrumpfen und waagerecht wieder in die Mitte
func _fit_mid(p: Control) -> void:
	p.size = p.get_combined_minimum_size()
	p.position.x = (get_viewport().get_visible_rect().size.x - p.size.x) / 2.0


func aim_at(at: Vector2) -> void:
	_ring_at = at


## v: −1 (die andere Figur hat es) … 1 (ich habe es); INF = kein Tauziehen
func set_tug(v: float, them: String) -> void:
	if not is_finite(v):
		tug_panel.visible = false
		return
	if not tug_panel.visible:
		tug_panel.visible = true
		# oben: in der Mitte ziehen beide sichtbar am Ding
		tug_panel.position.y = hide_panel.position.y + hide_panel.size.y + 8.0 if hide_panel.visible else 58.0
		_fit_mid(tug_panel)
		tug_bar.value = v
		UI.pop(tug_panel, 1.1, 0.3)
	tug_name.text = them
	tug_bar.value = lerpf(tug_bar.value, v, 0.3)


## text: [Frage, Hinweis] oder [] (aus)
func set_hide(text: Array, scores: String, host: bool) -> void:
	hide_button.visible = host
	hide_button.text = "Βρες το αρκουδάκι!" if text.is_empty() else "Τέλος παιχνιδιού"
	var ask: String = "" if text.is_empty() else text[0]
	var hint: String = "" if text.is_empty() else text[1]
	var fresh := hint != hide_hint.text and hint != ""
	hide_ask.text = ask
	hide_hint.text = hint
	hide_score.text = scores
	hide_score.visible = scores != ""
	_fit_mid(hide_panel)
	if fresh:
		UI.pop(hide_panel, 1.05, 0.3)


## Schaut man gerade auf etwas, das man anfassen kann?
func set_aim(on: bool) -> void:
	_aim = on


# ---------------------------------------------------------------- Rezeptkarte

func _build_hud() -> void:
	_pause_dim = ColorRect.new()
	_pause_dim.color = Color(UI.INK, 0.3)
	_pause_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_dim.visible = false
	add_child(_pause_dim)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	# Kopf: Bild des Gerichts im Fach, Name als Aufkleber, Pfeile
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(_arrow("‹", -1))
	var dish_slot := PanelContainer.new()
	dish_slot.add_theme_stylebox_override("panel", UI.inked(UI.CREAM, 16, 0, 2, Vector4(3, 3, 3, 3)))
	dish_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dish_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	recipe_icon = TextureRect.new()
	recipe_icon.custom_minimum_size = Vector2(56, 56)
	recipe_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	recipe_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	dish_slot.add_child(recipe_icon)
	head.add_child(dish_slot)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	titles.add_theme_constant_override("separation", 0)
	recipe_count = UI.label("", 13, UI.INK_SOFT, UI.title_font())
	titles.add_child(recipe_count)
	recipe_title = UI.sticker("", 24, UI.SUN)
	recipe_title.autowrap_mode = TextServer.AUTOWRAP_WORD
	titles.add_child(recipe_title)
	head.add_child(titles)
	head.add_child(_arrow("›", 1))
	col.add_child(head)

	var prog_row := HBoxContainer.new()
	prog_row.add_theme_constant_override("separation", 10)
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(0, 16)
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress.add_theme_stylebox_override("background", UI.inked(UI.PAPER_3, 8, 0, 2, Vector4.ZERO))
	progress.add_theme_stylebox_override("fill", UI.inked(UI.LEAF, 8, 0, 2, Vector4.ZERO))
	prog_row.add_child(progress)
	progress_label = UI.label("", 16, UI.INK, UI.display_font())
	prog_row.add_child(progress_label)
	col.add_child(prog_row)
	# Gemeinsam kochen oder Wettkampf (nur der Host schaltet um, alle sehen es)
	mode_row = HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 6)
	for i in 2:
		var b := Button.new()
		b.text = ["Μαζί", "Αγώνας"][i]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", UI.display_font())
		b.add_theme_font_size_override("font_size", 16)
		var on := i == 1
		b.pressed.connect(func(): mode_pick.emit(on))
		mode_buttons.append(b)
		touch_blockers.append(b)
		mode_row.add_child(b)
	col.add_child(mode_row)
	score_label = UI.label("", 15, UI.INK, UI.title_font())
	score_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.visible = false
	col.add_child(score_label)
	_style_mode()
	recipe_rows = VBoxContainer.new()
	recipe_rows.add_theme_constant_override("separation", 2)
	col.add_child(recipe_rows)
	next_button = UI.button("Επόμενη συνταγή", true, 18)
	next_button.pressed.connect(func(): recipe_pick.emit(1))
	next_button.visible = false
	touch_blockers.append(next_button)
	col.add_child(next_button)
	recipe_card = UI.panel(col, UI.card(UI.PAPER, 24, 16))
	recipe_card.position = Vector2(18, 16)
	recipe_card.custom_minimum_size = Vector2(350, 0)
	recipe_card.visible = false
	add_child(recipe_card)

	# Zielpunkt in der Bildmitte: heller Punkt mit Tintenrand, beim Anvisieren ein Ring
	cross_dot = _circle(10.0, UI.CREAM, Color(UI.INK, 0.8), 2)
	cross_ring = _circle(32.0, Color(1, 1, 1, 0.1), UI.CREAM, 3)
	var ring_style := cross_ring.get_theme_stylebox("panel") as StyleBoxFlat
	ring_style.shadow_color = Color(UI.INK, 0.55)
	ring_style.shadow_size = 2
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

	# Meldung unten: dunkle, durchscheinende Pille mit heller Schrift
	var fb := VBoxContainer.new()
	fb.add_theme_constant_override("separation", 0)
	feedback = UI.label("", 28, UI.CREAM, UI.display_font())
	feedback_sub = UI.label("", 19, Color(UI.SUN_LIGHT, 0.95), UI.title_font())
	for l in [feedback, feedback_sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fb.add_child(l)
	var fb_style := UI.pill(26)
	fb_style.content_margin_left = 30
	fb_style.content_margin_right = 30
	fb_style.content_margin_top = 8
	fb_style.content_margin_bottom = 11
	var fb_row := HBoxContainer.new()
	fb_row.add_theme_constant_override("separation", 14)
	_pill_tick = _circle(34.0, UI.LEAF, UI.CREAM, 2)
	_pill_tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pill_mark = _tick(34.0)
	_pill_tick.add_child(_pill_mark)
	_pill_tick.visible = false
	fb_row.add_child(_pill_tick)
	fb_row.add_child(fb)
	feedback_panel = UI.panel(fb_row, fb_style)
	feedback_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	feedback_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	feedback_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	feedback_panel.offset_bottom = -84
	feedback_panel.modulate.a = 0.0
	feedback_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(feedback_panel)

	# Fertiges Gericht: Papierkarte oben in der Mitte, „Μπράβο!“-Aufkleber darüber
	var cb := HBoxContainer.new()
	cb.add_theme_constant_override("separation", 14)
	var ci := PanelContainer.new()
	ci.add_theme_stylebox_override("panel", UI.inked(UI.CREAM, 20, 0, 2, Vector4(4, 4, 4, 4)))
	_celebrate_slot = ci
	celebrate_icon = TextureRect.new()
	celebrate_icon.custom_minimum_size = Vector2(84, 84)
	celebrate_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	celebrate_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ci.add_child(celebrate_icon)
	ci.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cb.add_child(ci)
	var ct := VBoxContainer.new()
	ct.alignment = BoxContainer.ALIGNMENT_CENTER
	ct.add_theme_constant_override("separation", 2)
	celebrate_text = UI.label("", 25, UI.INK, UI.display_font())
	celebrate_text.autowrap_mode = TextServer.AUTOWRAP_WORD
	celebrate_text.custom_minimum_size = Vector2(470, 0)
	celebrate_sub = UI.sticker("", 24, UI.SUN)
	ct.add_child(celebrate_text)
	ct.add_child(celebrate_sub)
	cb.add_child(ct)
	var cs := UI.inked(UI.PAPER, 26, 8, 3, Vector4(16, 14, 28, 14))
	celebrate_panel = UI.panel(cb, cs)
	celebrate_panel.modulate.a = 0.0
	# nie im Weg: man kann hindurchtippen
	for c in [celebrate_panel, cb, ci, celebrate_icon, ct]:
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(celebrate_panel)

	# Was ich gerade in der Hand habe: „Κρατάω: …“ mit Bild im Fach, unten rechts
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	var ht := UI.hud_label("Κρατάω:", 18, UI.title_font())
	ht.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(ht)
	var hslot := PanelContainer.new()
	hslot.add_theme_stylebox_override("panel", UI.inked(UI.CREAM, 14, 3, 2, Vector4(4, 4, 4, 4)))
	held_icon = TextureRect.new()
	held_icon.custom_minimum_size = Vector2(44, 44)
	held_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	held_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hslot.add_child(held_icon)
	hb.add_child(hslot)
	held_name = UI.hud_label("", 24, UI.display_font())
	held_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(held_name)
	held_panel = UI.panel(hb, StyleBoxEmpty.new())
	held_panel.anchor_left = 1.0
	held_panel.anchor_right = 1.0
	held_panel.anchor_top = 1.0
	held_panel.anchor_bottom = 1.0
	held_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	held_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	held_panel.offset_right = -24
	held_panel.offset_bottom = -56
	held_panel.modulate.a = 0.0
	held_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(held_panel)

	# Tastenhilfe unten: kleine Tasten mit dem griechischen Verb daneben, direkt über dem Bild
	# (zwei Reihen: mit Maus oder nur mit der Tastatur)
	var hints := VBoxContainer.new()
	for set_of in [
			[["Κλικ", "παίρνω · πλένω · κόβω · βάζω"], ["Δεξί κλικ", "αφήνω"], ["Q", "πετάω"], ["W A S D", "περπατάω"],
				["E", "γεια · μπράβο"], ["R", "ξανά"], ["Esc", "ποντίκι"], ["← ↑ ↓ →", "χωρίς ποντίκι"]],
			[["↑ ↓", "περπατάω"], ["← →", "γυρίζω"], ["Space", "παίρνω · ανοίγω · βάζω"], ["X", "το διπλανό"], ["Enter", "αφήνω"],
				["Q", "πετάω"], ["E", "γεια · μπράβο"], ["R", "ξανά"]]]:
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 18)
		for h in set_of:
			var item := HBoxContainer.new()
			item.add_theme_constant_override("separation", 6)
			var cap := UI.keycap(h[0], 13)
			cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			item.add_child(cap)
			item.add_child(UI.hud_label(h[1], 16, UI.title_font()))
			line.add_child(item)
		line.visible = hint_rows.is_empty()
		hint_rows.append(line)
		hints.add_child(line)
	hints_panel = UI.panel(hints, StyleBoxEmpty.new())
	hints_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hints_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hints_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hints_panel.offset_bottom = -14
	hints_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hints_panel.visible = false
	add_child(hints_panel)

	var sp := UI.inked(UI.SUN, 30, 6, 3, Vector4(34, 12, 34, 14))
	start_panel = UI.panel(UI.label("Κάνε κλικ για να παίξεις!", 28, UI.INK, UI.display_font()), sp)
	start_panel.set_anchors_preset(Control.PRESET_CENTER)
	start_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	start_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	start_panel.offset_top = 70
	start_panel.offset_bottom = 70
	start_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(start_panel)

	# Eigene Figur einstellen (oben rechts)
	# daneben: Ton an/aus (im Unterricht läuft oft ein Videoanruf nebenher)
	top_bar = HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	top_bar.anchor_left = 1.0
	top_bar.anchor_right = 1.0
	top_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top_bar.offset_right = -18
	top_bar.offset_top = 16
	top_bar.visible = false
	add_child(top_bar)
	hide_button = UI.button("Βρες το αρκουδάκι!", false, 16)
	hide_button.pressed.connect(func(): hide_pick.emit())
	touch_blockers.append(hide_button)
	top_bar.add_child(hide_button)
	sound_button = UI.button("Ήχος: ναι", false, 16)
	sound_button.pressed.connect(func(): sound_toggle.emit())
	touch_blockers.append(sound_button)
	top_bar.add_child(sound_button)
	wardrobe_button = UI.button("Ο χαρακτήρας μου", false, 16)
	wardrobe_button.pressed.connect(func(): open_wardrobe.emit())
	touch_blockers.append(wardrobe_button)
	top_bar.add_child(wardrobe_button)

	# Emotes: Sätze zum Anklicken, die Figur macht die Bewegung dazu
	var eb := HBoxContainer.new()
	eb.add_theme_constant_override("separation", 8)
	for e in People.EMOTES:
		var b := UI.button("%d. %s" % [eb.get_child_count() + 1, e[1]], false, 19)
		var id: String = e[0]
		b.pressed.connect(func():
			close_emotes()
			emote_pick.emit(id))
		touch_blockers.append(b)
		eb.add_child(b)
	emote_bar = UI.panel(eb, UI.card(UI.PAPER, 22, 12))
	emote_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	emote_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	emote_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	emote_bar.offset_bottom = -150
	emote_bar.visible = false
	add_child(emote_bar)

	# Suchspiel: „Πού είναι το αρκουδάκι;“ und wo man suchen soll
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	hide_ask = UI.sticker("", 24, UI.SUN)
	hide_hint = UI.label("", 19, UI.INK, UI.title_font())
	hide_score = UI.label("", 15, UI.INK_SOFT, UI.title_font())
	for l in [hide_ask, hide_hint, hide_score]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hv.add_child(l)
	hide_panel = UI.panel(hv, UI.card(UI.PAPER, 22, 10))
	hide_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hide_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hide_panel.offset_top = 70
	hide_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide_panel.visible = false
	add_child(hide_panel)

	# Tauziehen: Balken oben – rechts gewinne ich, links die andere Figur
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	var tt := UI.sticker("Τράβα!", 40, UI.SUN)
	tt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(tt)
	tug_bar = ProgressBar.new()
	tug_bar.show_percentage = false
	tug_bar.min_value = -1.0
	tug_bar.max_value = 1.0
	tug_bar.step = 0.0
	tug_bar.custom_minimum_size = Vector2(320, 26)
	tug_bar.add_theme_stylebox_override("background", UI.inked(UI.CORAL, 12, 0, 3, Vector4.ZERO))
	tug_bar.add_theme_stylebox_override("fill", UI.inked(UI.LEAF, 12, 0, 3, Vector4.ZERO))
	tv.add_child(tug_bar)
	var tr := HBoxContainer.new()
	var mine := UI.label("Εγώ", 18, UI.INK, UI.display_font())
	mine.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.add_child(mine)
	tug_name = UI.label("", 18, UI.INK, UI.display_font())
	tr.add_child(tug_name)
	tv.add_child(tr)
	tug_panel = UI.panel(tv, UI.card(UI.PAPER, 24, 14))
	tug_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tug_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tug_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tug_panel.visible = false
	add_child(tug_panel)

	var room := VBoxContainer.new()
	room.add_theme_constant_override("separation", 0)
	room.add_child(UI.label("Κωδικός τάξης", 14, UI.INK_SOFT, UI.title_font()))
	room_code_label = UI.sticker("", 32, UI.SUN)
	room.add_child(room_code_label)
	room_players = UI.label("", 16, UI.INK, UI.title_font())
	room.add_child(room_players)
	for l in room.get_children():
		(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_panel = UI.panel(room, UI.card(UI.PAPER, 22, 12))
	room_panel.anchor_left = 1.0
	room_panel.anchor_right = 1.0
	room_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	room_panel.offset_right = -18
	room_panel.offset_top = 78
	room_panel.custom_minimum_size = Vector2(200, 0)
	room_panel.visible = false
	add_child(room_panel)


func _arrow(text: String, step: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(36, 36)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UI.display_font())
	b.add_theme_font_size_override("font_size", 24)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, UI.INK)
	b.add_theme_stylebox_override("normal", UI.inked(UI.CREAM, 18, 3, 2, Vector4(0, 0, 0, 4)))
	b.add_theme_stylebox_override("focus", UI.inked(UI.CREAM, 18, 3, 2, Vector4(0, 0, 0, 4)))
	b.add_theme_stylebox_override("hover", UI.inked(UI.SUN_LIGHT, 18, 4, 2, Vector4(0, 0, 0, 5)))
	b.add_theme_stylebox_override("pressed", UI.inked(UI.PAPER_2, 18, 1, 2, Vector4(0, 2, 0, 2)))
	b.add_theme_stylebox_override("disabled", UI.inked(UI.CREAM, 18, 3, 2, Vector4(0, 0, 0, 4)))
	b.pressed.connect(func(): recipe_pick.emit(step))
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


## Neue Rezeptkarte: Bild, Name, Nummer und die Zutaten (mit Bild und Artikel).
func set_recipe(index: int, r: Dictionary) -> void:
	is_mission = false
	_set_card(index, r, "Συνταγή %d / %d" % [index + 1, Ing.RECIPES.size()], "dish_" + str(r.get("key", "")))


## Karte in den anderen Räumen: was die Figur braucht, und die Schritte dazu.
func set_mission(index: int, m: Dictionary, count: int) -> void:
	is_mission = true
	_set_card(index, m, "Αποστολή %d / %d" % [index + 1, count], str(m.get("icon", "")))


## Neues Rezept, neuer Auftrag, anderer Raum: Die Karten liegen wie auf einem Stapel. Vorwärts wird die alte nach links
## weggezogen und die neue liegt darunter; rückwärts schiebt sich die vorige wieder darüber.
func _swap_card(back: bool) -> void:
	if _old_card != null and is_instance_valid(_old_card):
		_old_card.free()
	_old_card = null
	if not recipe_card.is_visible_in_tree() or recipe_card.modulate.a < 0.5:
		return
	var old := recipe_card.duplicate(0) as Control
	_old_card = old
	old.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	if old.has_meta("motion"):
		old.remove_meta("motion")
	add_child(old)
	move_child(old, recipe_card.get_index() + (0 if back else 1))
	old.offset_transform_enabled = true
	old.offset_transform_pivot_ratio = Vector2(0.0, 1.0)
	var tw := old.create_tween().set_parallel()
	if back:
		tw.tween_property(old, "modulate:a", 0.0, 0.16).set_delay(0.16)
		recipe_card.modulate.a = 0.0
		Motion.arrive(recipe_card, Vector2(-400, 10), 0.0, 1.0, -0.1)
		recipe_card.modulate.a = 1.0   # kommt von außerhalb des Bildes, muss nicht durchscheinen
	else:
		tw.tween_property(old, "offset_transform_position", Vector2(-430, 16), 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(old, "offset_transform_rotation", -0.13, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		Motion.stop(recipe_card)
		recipe_card.modulate.a = 1.0
		recipe_card.offset_transform_enabled = true
		recipe_card.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
		recipe_card.offset_transform_position = Vector2(0, 7)
		recipe_card.offset_transform_rotation = 0.0
		recipe_card.offset_transform_scale = Vector2.ONE * 0.97
		var up := recipe_card.create_tween().set_parallel()
		recipe_card.set_meta("motion", up)
		up.tween_property(recipe_card, "offset_transform_position", Vector2.ZERO, 0.3).set_trans(Tween.TRANS_SINE).set_delay(0.08)
		up.tween_property(recipe_card, "offset_transform_scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_SINE).set_delay(0.08)
	tw.chain().tween_callback(old.queue_free)


func _set_card(index: int, r: Dictionary, count_text: String, icon: String) -> void:
	if not recipe.is_empty() and recipe != r:
		var step := index - recipe_index
		# einen zurück, oder vom ersten zum letzten
		_swap_card(step == -1 or step > 2)
	recipe = r
	recipe_index = index
	recipe_title.text = r["name"]
	# ein langes Wort (Φρουτοσαλάτα) bricht nicht um: kleiner, damit es nicht unter den Pfeil läuft
	var big := 20 if is_mission else 24
	for word in str(r["name"]).split(" "):
		while big > 15 and UI.display_font().get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > TITLE_WIDTH:
			big -= 1
	recipe_title.add_theme_font_size_override("font_size", big)
	recipe_count.text = count_text
	recipe_icon.texture = UI.icon(icon)
	for row in recipe_rows.get_children():
		recipe_rows.remove_child(row)   # sofort heraus: sonst ist die neue Karte ein Bild lang noch so hoch wie die alte
		row.queue_free()
	_card_ms = Time.get_ticks_msec()
	checklist_rows.clear()
	step_rows.clear()
	_done_before.clear()
	var all: Array = r["steps"]
	for i in all.size():
		var step: Dictionary = all[i]
		var keys := Ing.step_keys(r, i)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		# Nummer im Kreis; erledigt: grün mit Haken
		var badge := _circle(24.0, UI.CREAM, UI.INK, 2)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var num := UI.label(str(i + 1), 13, UI.INK, UI.display_font())
		num.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.add_child(num)
		var mark := _tick(24.0)
		badge.add_child(mark)
		head.add_child(badge)
		var text := UI.label(step["text"], 16, UI.INK, UI.title_font())
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size = Vector2(200, 0)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(text)
		# „2/3“, solange der Schritt zugeklappt und noch nicht fertig ist
		var count := UI.label("", 14, UI.INK_SOFT, UI.display_font())
		count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(count)
		var who := UI.sticker("", 14, UI.SUN)
		who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		who.visible = false
		head.add_child(who)
		box.add_child(head)
		# Die Dinge dieses Schritts (nur beim Schritt, der gerade dran ist, aufgeklappt)
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 1)
		list.visible = false
		var fold := Control.new()
		if step.has("items"):
			for id in step["items"]:
				var line := HBoxContainer.new()
				line.add_theme_constant_override("separation", 8)
				var pad := Control.new()
				pad.custom_minimum_size = Vector2(24, 0)
				line.add_child(pad)
				line.add_child(UI.slot(UI.icon(id), 30))
				var gr := UI.label(Ing.card_name(r, id), 17, UI.INK, UI.title_font())
				gr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				line.add_child(gr)
				# Wettkampf: wer das gemacht hat (Name in der Farbe der Figur)
				var item_who := UI.sticker("", 14, UI.SUN)
				item_who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				item_who.visible = false
				line.add_child(item_who)
				var check := _circle(22.0, UI.CREAM, UI.INK, 2)
				check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				var item_mark := _tick(22.0)
				check.add_child(item_mark)
				line.add_child(check)
				list.add_child(line)
				checklist_rows["%d:%s" % [i, id]] = {"row": line, "mark": item_mark, "gr": gr, "check": check, "who": item_who}
			# klappt weich auf und zu (_fold)
			fold.clip_contents = true
			fold.visible = false
			fold.add_child(list)
			list.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
			box.add_child(fold)
		else:
			checklist_rows[str(i)] = {"row": head, "mark": mark, "gr": text, "check": badge, "who": who}
		var row_style := UI.box(Color.TRANSPARENT, 14)
		row_style.content_margin_left = 6
		row_style.content_margin_right = 6
		row_style.content_margin_top = 3
		row_style.content_margin_bottom = 3
		var row := UI.panel(box, row_style)
		recipe_rows.add_child(row)
		step_rows.append({"row": row, "style": row_style, "text": text, "badge": badge, "num": num, "mark": mark,
			"count": count, "who": who, "items": list if step.has("items") else null, "fold": fold if step.has("items") else null, "keys": keys, "open": false})
		if not step.has("items"):
			fold.free()
			list.free()
	progress.max_value = Ing.all_keys(r).size()
	refresh({}, {}, competitive)
	# neue Karte: das Bild federt, die Schritte erscheinen kurz nacheinander von oben nach unten
	UI.pop(recipe_icon.get_parent(), 1.12, 0.4)
	for i in step_rows.size():
		var row := step_rows[i]["row"] as Control
		row.modulate.a = 0.0
		var tw := row.create_tween()
		tw.tween_interval(0.03 * i)
		tw.tween_property(row, "modulate:a", 1.0, 0.16)


## Gezeichneter Haken für einen Kreis mit Durchmesser d.
func _tick(d: float) -> Control:
	var mark := Control.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k := d / 26.0
	var tick := Line2D.new()
	tick.points = PackedVector2Array([Vector2(7, 13.5) * k, Vector2(11.5, 18) * k, Vector2(19, 8.5) * k])
	tick.width = 3.6 * k
	tick.default_color = UI.CREAM
	tick.joint_mode = Line2D.LINE_JOINT_ROUND
	tick.begin_cap_mode = Line2D.LINE_CAP_ROUND
	tick.end_cap_mode = Line2D.LINE_CAP_ROUND
	mark.add_child(tick)
	return mark


## Nur wer die Küche leitet, kann das Rezept wechseln.
func set_host(on: bool) -> void:
	is_host = on
	for b in arrows:
		b.modulate.a = 1.0 if on else 0.0
		b.disabled = not on
	_style_mode()
	refresh_next()


## done: erledigte Schritte (Schlüssel -> wer es getan hat); people: Spieler -> {"name", "color"}; comp: Wettkampf an?
func refresh(done: Dictionary, people := {}, comp := false, scores := "") -> void:
	if comp != competitive:
		competitive = comp
		_style_mode()
	# frisch aufgeschlagen oder von vorn: alles steht gleich richtig da, sonst wird jedes neue Häkchen gefeiert
	var fresh := done.is_empty() or Time.get_ticks_msec() - _card_ms < 150
	# Der erste Schritt, der noch nicht fertig ist, ist dran: hervorgehoben und aufgeklappt
	var current := -1
	for i in step_rows.size():
		var got := 0
		for key in step_rows[i]["keys"]:
			got += int(done.has(key))
		step_rows[i]["got"] = got
		if current < 0 and got < step_rows[i]["keys"].size():
			current = i
	for i in step_rows.size():
		var sr: Dictionary = step_rows[i]
		var total: int = sr["keys"].size()
		var is_done: bool = sr["got"] == total
		var now := i == current
		(sr["mark"] as Control).visible = is_done
		(sr["num"] as Label).visible = not is_done
		var bs := (sr["badge"] as Panel).get_theme_stylebox("panel") as StyleBoxFlat
		bs.bg_color = UI.LEAF if is_done else (UI.SUN if now else UI.CREAM)
		(sr["text"] as Label).add_theme_color_override("font_color", UI.LEAF_DARK if is_done else UI.INK)
		(sr["text"] as Label).modulate.a = 1.0 if is_done or now else 0.62
		(sr["style"] as StyleBoxFlat).bg_color = UI.PAPER_2 if now else Color.TRANSPARENT
		_fold(sr, now, fresh)
		var count := sr["count"] as Label
		count.visible = total > 1 and not is_done and not now
		count.text = "%d/%d" % [sr["got"], total]
		if is_done and not _done_before.has("step%d" % i) and not fresh:
			# nach dem Häkchen am letzten Ding, damit man eins nach dem anderen sieht
			_tick_off(sr["badge"], sr["mark"], 0.22 if sr["fold"] != null else 0.0, true)
			if sr["keys"].any(func(key): return not _done_before.has(key) and int(done.get(key, 0)) == me):
				_praise()
		if is_done:
			_done_before["step%d" % i] = true
	for key in checklist_rows:
		var r: Dictionary = checklist_rows[key]
		var is_done: bool = done.has(key)
		var who_label := r["who"] as Label
		who_label.visible = comp and is_done
		if who_label.visible:
			var p: Dictionary = people.get(done[key], {"name": "?", "color": UI.PAPER_3})
			who_label.text = p["name"]
			who_label.add_theme_color_override("font_color", p["color"])
		if not key.contains(":"):
			continue
		(r["mark"] as Control).visible = is_done
		(r["gr"] as Label).add_theme_color_override("font_color", UI.LEAF_DARK if is_done else UI.INK)
		var cs := (r["check"] as Panel).get_theme_stylebox("panel") as StyleBoxFlat
		cs.bg_color = UI.LEAF if is_done else UI.CREAM
		if is_done and not _done_before.has(key) and not fresh:
			_tick_off(r["check"], r["mark"], 0.0, false)
		if is_done:
			_done_before[key] = true
	for key in _done_before.keys():
		if not key.begins_with("step") and not done.has(key):
			_done_before.erase(key)
	if done.is_empty():
		_done_before.clear()
	# Punktestand: wer am meisten gemacht hat, zuerst
	score_label.visible = comp
	score_label.text = scores if scores != "" else ("Ποιος κάνει τα περισσότερα βήματα;" if is_mission else "Ποιος βάζει τα περισσότερα υλικά;")
	if _progress_tween and _progress_tween.is_valid():
		_progress_tween.kill()
	_progress_tween = create_tween()
	_progress_tween.tween_property(progress, "value", float(done.size()), 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	progress_label.text = "%d / %d" % [done.size(), int(progress.max_value)]
	next_button.set_meta("done", not recipe.is_empty() and done.size() >= int(progress.max_value) and progress.max_value > 0)
	refresh_next()


## Dinge eines Schritts auf- oder zuklappen. Ist er gerade fertig geworden, bleibt er noch einen Augenblick offen: Man sieht das letzte
## Häkchen, dann klappt er zu, während der nächste aufgeht.
func _fold(sr: Dictionary, open: bool, at_once: bool) -> void:
	var fold := sr["fold"] as Control
	if fold == null:
		return
	var list := sr["items"] as Control
	var full := list.get_combined_minimum_size()
	fold.custom_minimum_size.x = full.x
	if sr["open"] == open and not at_once:
		return
	sr["open"] = open
	var old: Tween = sr.get("tween")
	if old and old.is_valid():
		old.kill()
	if at_once:
		list.visible = open
		fold.visible = open
		fold.custom_minimum_size.y = full.y if open else 0.0
		return
	var tw := fold.create_tween()
	sr["tween"] = tw
	tw.tween_interval(0.5)
	if open:
		tw.tween_callback(func():
			list.visible = true
			fold.visible = true)
	tw.tween_property(fold, "custom_minimum_size:y", full.y if open else 0.0, 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if not open:
		tw.tween_callback(func():
			list.visible = false
			fold.visible = false)


## Neues Häkchen: Der Kreis federt, der Haken springt hinein, beim ganzen Schritt läuft ein Ring nach außen.
func _tick_off(circle: Panel, mark: Control, wait: float, ring: bool) -> void:
	var d := circle.custom_minimum_size.x
	mark.pivot_offset = Vector2(d, d) / 2.0
	mark.scale = Vector2.ONE * 0.01
	mark.rotation = -0.5
	var tw := circle.create_tween()
	tw.tween_interval(wait + 0.01)
	tw.tween_callback(func():
		UI.pop(circle, 1.35, 0.45)
		if ring:
			_ring(circle, d))
	tw.tween_property(mark, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mark, "rotation", 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _ring(on: Control, d: float) -> void:
	var r := _circle(d, Color.TRANSPARENT, UI.LEAF, 3)
	r.size = Vector2(d, d)
	r.pivot_offset = Vector2(d, d) / 2.0
	on.add_child(r)
	var tw := r.create_tween().set_parallel()
	tw.tween_property(r, "scale", Vector2.ONE * 2.1, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(r, "modulate:a", 0.0, 0.5)
	tw.chain().tween_callback(r.queue_free)


## Ich habe einen ganzen Schritt geschafft: Die Meldung dazu (gleich oder eben gesagt) bekommt ein grünes Häkchen.
func _praise() -> void:
	_praise_ms = Time.get_ticks_msec()
	if _praise_ms - _said_ms < 700 and feedback_panel.modulate.a > 0.0:
		_show_pill_tick()
		feedback_panel.reset_size()
		_place_feedback()


func _show_pill_tick() -> void:
	_pill_tick.visible = true
	_tick_off(_pill_tick, _pill_mark, 0.08, false)


func refresh_next() -> void:
	var show: bool = is_host and next_button.get_meta("done", false)
	if show and not next_button.visible:
		next_button.visible = true
		UI.pop(next_button, 1.08, 0.4)
	next_button.visible = show
	next_button.text = ("Επόμενη αποστολή" if is_mission else "Επόμενη συνταγή") + ("" if touch_mode else "  (Tab)")
	hide_button.visible = is_host
	wardrobe_button.text = "Ο χαρακτήρας μου" if touch_mode else "Ο χαρακτήρας μου  (C)"


func set_touch_mode(on: bool) -> void:
	touch_mode = on
	held_panel.visible = not on   # auf Touch zeigt der Ablegen-Knopf, was man hält
	# über den Touch-Knöpfen, damit nichts verdeckt wird
	feedback_panel.offset_bottom = -270 if on else -84
	# Touch: rechts über dem Emote-Knopf, sonst mittig über der Tastenhilfe
	if on:
		emote_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		emote_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		emote_bar.offset_right = -24
		emote_bar.offset_bottom = -410
	else:
		emote_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		emote_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
		emote_bar.offset_bottom = -150
	refresh_next()


func set_sound(on: bool) -> void:
	sound_button.text = "Ήχος: ναι" if on else "Ήχος: όχι"


func show_room(code: String, players: int) -> void:
	room_panel.visible = code != ""
	room_code_label.text = " ".join(PackedStringArray(Array(code.split("")).filter(func(s): return s != "")))
	room_players.text = "1 παίκτης" if players == 1 else "%d παίκτες" % players


## Meldung unten: springt sanft herein, bleibt kurz und blendet aus.
func say(text: String, sub := "") -> void:
	feedback.text = text
	feedback_sub.text = sub
	feedback_sub.visible = sub != ""
	_said_ms = Time.get_ticks_msec()
	_pill_tick.visible = false
	if _said_ms - _praise_ms < 200:
		_show_pill_tick()
	feedback_panel.reset_size()
	_place_feedback()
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


## Meldung unten in der Mitte – reicht die Rezeptkarte bis dorthin (viele Schritte, schmaler Bildschirm),
## rückt sie nach rechts neben die Karte.
func _place_feedback() -> void:
	var view := get_viewport().get_visible_rect().size
	var w := feedback_panel.size.x
	var top := view.y + feedback_panel.offset_bottom - feedback_panel.size.y
	var card_right := recipe_card.position.x + recipe_card.size.x + 12.0
	var shift := 0.0
	if recipe_card.visible and recipe_card.position.y + recipe_card.size.y > top - 6.0 and view.x / 2.0 - w / 2.0 < card_right:
		shift = clampf(card_right + w / 2.0 - view.x / 2.0, 0.0, maxf(view.x / 2.0 - w / 2.0 - 8.0, 0.0))
	feedback_panel.offset_left = shift - w / 2.0
	feedback_panel.offset_right = shift + w / 2.0
	# neben der Karte läge sie auf „Κρατάω: …“ – dann ein Stück höher
	var bottom := -270.0 if touch_mode else -132.0 if shift > 0.0 and held_panel.visible else -84.0
	feedback_panel.offset_top = bottom - feedback_panel.size.y
	feedback_panel.offset_bottom = bottom


## Geschafft: Karte mit Bild und Lob, springt sanft herein und geht von selbst. faces = wo auf dem Bildschirm gerade Gesichter sind
## (Array[Rect2]): dorthin kommt sie nicht.
func celebrate(text: String, sub: String, key: String, faces: Array = []) -> void:
	# dieselbe Meldung nicht noch einmal unten zeigen
	if feedback_tween and feedback_tween.is_valid():
		feedback_tween.kill()
	feedback_panel.modulate.a = 0.0
	celebrate_text.text = text
	celebrate_sub.text = sub
	celebrate_icon.texture = UI.icon(key)
	_celebrating = true
	# breit, wenn Platz ist (Klassen-Code daneben: der Text bricht früher um); sonst schmal neben dem Gesicht
	var free := _free_span()
	var wide := clampf(free.y - free.x - 190.0, 280.0, 470.0)
	var at := Vector2.INF
	for width in [wide, 280.0]:
		celebrate_text.custom_minimum_size.x = width
		celebrate_panel.reset_size()
		at = _celebrate_spot(faces, width != wide)
		if at.is_finite():
			break
	if not at.is_finite():
		celebrate_text.custom_minimum_size.x = wide
		celebrate_panel.reset_size()
		at = _celebrate_low()
	if _glide and _glide.is_valid():
		_glide.kill()
	_glide_to = at
	celebrate_panel.position = at
	celebrate_panel.pivot_offset = celebrate_panel.size / 2.0
	celebrate_panel.scale = Vector2(0.84, 0.84)
	celebrate_panel.modulate.a = 0.0
	if celebrate_tween and celebrate_tween.is_valid():
		celebrate_tween.kill()
	celebrate_tween = create_tween()
	celebrate_tween.set_parallel()
	celebrate_tween.tween_property(celebrate_panel, "modulate:a", 1.0, 0.16)
	celebrate_tween.tween_property(celebrate_panel, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	celebrate_tween.tween_callback(UI.pop.bind(_celebrate_slot, 1.12, 0.45)).set_delay(0.28)
	celebrate_tween.tween_callback(UI.pop.bind(celebrate_sub, 1.07, 0.45)).set_delay(0.5)
	celebrate_tween.chain().tween_interval(3.5)
	celebrate_tween.chain().tween_callback(func(): _celebrating = false)
	celebrate_tween.tween_property(celebrate_panel, "modulate:a", 0.0, 0.4)
	celebrate_tween.tween_property(celebrate_panel, "scale", Vector2(0.96, 0.96), 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


func celebrating() -> bool:
	return _celebrating


## Es geht schon weiter: Karte sofort weg.
func end_celebrate() -> void:
	if not _celebrating:
		return
	_celebrating = false
	if celebrate_tween and celebrate_tween.is_valid():
		celebrate_tween.kill()
	celebrate_tween = create_tween()
	celebrate_tween.tween_property(celebrate_panel, "modulate:a", 0.0, 0.15)


## Ein Gesicht ist (weil man sich umschaut oder die Figur geht) unter die Karte geraten: sie gleitet zur Seite.
func keep_clear(faces: Array) -> void:
	var card := Rect2(_glide_to, celebrate_panel.size)
	if not faces.any(func(face: Rect2): return card.intersects(face)):
		return
	var to := _celebrate_spot(faces, true)
	if not to.is_finite():
		to = _celebrate_low()
	if to.distance_to(_glide_to) < 4.0:
		return
	_glide_to = to
	if _glide and _glide.is_valid():
		_glide.kill()
	_glide = create_tween()
	_glide.tween_property(celebrate_panel, "position", to, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Freier Bereich rechts neben der Rezeptkarte und links vom Klassen-Code: x von, x bis
func _free_span() -> Vector2:
	var width := get_viewport().get_visible_rect().size.x
	return Vector2(recipe_card.position.x + recipe_card.size.x + 18.0,
		width - 18.0 - (room_panel.size.x + 14.0 if room_panel.visible else 0.0))


## Platz oben, unter den Knöpfen: in der Mitte, sonst (sides) rechts oder links außen. INF = überall wäre das Gesicht verdeckt
func _celebrate_spot(faces: Array, sides: bool) -> Vector2:
	var free := _free_span()
	var s := celebrate_panel.size
	var spots := [(free.x + free.y - s.x) / 2.0]
	if sides:
		spots.append_array([free.y - s.x, free.x])
	for x in spots:
		var card := Rect2(x, 76.0, s.x, s.y)
		if not faces.any(func(face: Rect2): return card.intersects(face.grow(30.0))):
			return Vector2(x, 76.0)
	return Vector2.INF


## Platz unten, wo sonst die Meldungen stehen
func _celebrate_low() -> Vector2:
	var view := get_viewport().get_visible_rect().size
	var free := _free_span()
	return Vector2((free.x + free.y - celebrate_panel.size.x) / 2.0, view.y - (270.0 if touch_mode else 84.0) - celebrate_panel.size.y)


# ---------------------------------------------------------------- Startmenü

func _build_menu() -> void:
	menu = Control.new()
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(menu)
	menu_look = Control.new()
	menu_look.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_look.visible = false
	add_child(menu_look)
	# links leicht abdunkeln, damit Titel und Karte gut lesbar sind; rechts bleibt die Küche hell
	var shade := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(UI.INK, 0.42))
	grad.set_color(1, Color(UI.INK, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 256
	gt.height = 4
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.anchor_bottom = 1.0
	shade.anchor_right = 0.62
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_look.add_child(shade)
	_menu_shade = shade

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.anchor_top = 0.5
	left.anchor_bottom = 0.5
	left.grow_vertical = Control.GROW_DIRECTION_BOTH
	left.offset_left = 64
	left.offset_right = 64 + 470
	menu_look.add_child(left)
	# Titel: jeder Buchstabe ein Aufkleber in einer eigenen Farbe
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", -2)
	var colors := [UI.SUN, UI.ORANGE, Color("8cc152"), UI.SKY, UI.CORAL, UI.SUN, UI.ORANGE]
	var word := "ΤΟ ΣΠΙΤΙ"
	for i in word.length():
		var l := UI.sticker(word[i], 76, colors[i % colors.size()])
		title.add_child(l)
		_menu_title.append(l)
	left.add_child(title)
	var sub := UI.hud_label("Παίζουμε και μαθαίνουμε ελληνικά!", 22, UI.display_font())
	left.add_child(sub)
	_menu_sub = sub
	left.add_child(_gap(4))

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	# die sechs Gerichte als Reihe von Fächern
	var dishes := HBoxContainer.new()
	dishes.alignment = BoxContainer.ALIGNMENT_CENTER
	dishes.add_theme_constant_override("separation", 6)
	for r in Ing.RECIPES:
		dishes.add_child(UI.slot(UI.icon("dish_" + str(r["key"])), 60))
	box.add_child(dishes)
	var missions := 0
	for key in Rooms.MISSIONS:
		missions += Rooms.MISSIONS[key].size()
	var count := UI.label("%d συνταγές · %d αποστολές σε όλο το σπίτι" % [Ing.RECIPES.size(), missions], 15, UI.INK_SOFT, UI.title_font())
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(count)
	var solo := UI.button("Παίζω μόνος / μόνη", true, 21)
	solo.pressed.connect(func(): play_solo.emit())
	box.add_child(solo)
	var me := UI.button("Ο χαρακτήρας μου", false, 18)
	me.pressed.connect(func(): open_wardrobe.emit())
	box.add_child(me)
	var host := UI.button("Ανοίγω τάξη (εκπαιδευτικός)", false, 18)
	host.pressed.connect(func(): host_room.emit())
	box.add_child(host)
	var sep := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = Color(UI.INK, 0.18)
	line.thickness = 2
	sep.add_theme_stylebox_override("separator", line)
	box.add_child(sep)
	var join_title := UI.label("Έχεις κωδικό τάξης;", 16, UI.INK, UI.title_font())
	box.add_child(join_title)
	var join := HBoxContainer.new()
	join.add_theme_constant_override("separation", 10)
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "ΚΩΔΙΚΟΣ"
	code_edit.max_length = 6
	code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_edit.add_theme_font_override("font", UI.display_font())
	code_edit.add_theme_font_size_override("font_size", 24)
	code_edit.add_theme_color_override("font_color", UI.INK)
	code_edit.add_theme_color_override("font_placeholder_color", Color(UI.INK_SOFT, 0.5))
	code_edit.add_theme_color_override("caret_color", UI.INK)
	code_edit.add_theme_color_override("selection_color", Color(UI.SUN, 0.6))
	code_edit.add_theme_stylebox_override("normal", UI.inked(UI.CREAM, 16, 0, 3, Vector4(14, 6, 14, 6)))
	var focus := UI.inked(UI.CREAM, 16, 0, 3, Vector4(14, 6, 14, 6))
	focus.border_color = UI.ORANGE
	code_edit.add_theme_stylebox_override("focus", focus)
	code_edit.text_submitted.connect(func(_t): _join())
	join.add_child(code_edit)
	var jb := UI.button("Μπαίνω", true, 20)
	jb.custom_minimum_size = Vector2(130, 0)
	jb.pressed.connect(_join)
	join.add_child(jb)
	box.add_child(join)
	menu_status = UI.label("", 16, UI.INK, UI.title_font())
	menu_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(menu_status)
	var card := UI.panel(box, UI.card(UI.PAPER, 26, 26))
	left.add_child(card)
	_menu_card = card
	# Ohne Maus: Pfeiltasten wählen, Enter oder Leertaste drückt; der Ring zeigt, wo man ist
	_menu_keys = [solo, me, host, code_edit, jb]
	_menu_ring = Panel.new()
	var rs := UI.box(Color.TRANSPARENT, 27)
	rs.draw_center = false
	rs.border_color = UI.ORANGE
	rs.set_border_width_all(4)
	_menu_ring.add_theme_stylebox_override("panel", rs)
	_menu_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_ring.visible = false
	menu_look.add_child(_menu_ring)


## Leichte Drehung der Titelbuchstaben (wie von Hand geklebt)
const TILT := [-0.06, 0.04, 0.0, 0.05, -0.05, 0.03, -0.04, 0.05]


## Menü auf oder zu? Buchstaben fallen nacheinander an ihren Platz, die Karte gleitet herein; zu: alles gleitet nach links weg.
func _move_menu() -> void:
	if menu.visible == _menu_shown:
		if _menu_ring.visible:
			_menu_ring.modulate.a = menu_look.modulate.a * _menu_card.modulate.a
			if _menu_at >= 0:
				var r := _menu_keys[_menu_at].get_global_rect().grow_individual(5, 5, 5, 10)
				_menu_ring.global_position = _menu_ring.global_position.lerp(r.position, 0.35)
				_menu_ring.size = _menu_ring.size.lerp(r.size, 0.35)
		return
	if menu.visible and _menu_wait > 0:
		_menu_wait -= 1
		return
	_menu_shown = menu.visible
	if _menu_shown:
		menu_look.visible = true
		menu_look.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
		_menu_shade.modulate.a = 0.0
		Motion.fade(_menu_shade, 1.0, 0.5)
		for i in _menu_title.size():
			var l := _menu_title[i]
			Motion.stop(l)
			l.offset_transform_enabled = true
			l.offset_transform_pivot_ratio = Vector2(0.5, 0.6)
			l.offset_transform_position = Vector2(0, -170)
			l.offset_transform_rotation = TILT[i] * -5.0
			l.modulate.a = 0.0
			var tw := l.create_tween().set_parallel()
			l.set_meta("motion", tw)
			var wait := 0.1 + i * 0.05
			tw.tween_property(l, "modulate:a", 1.0, 0.12).set_delay(wait)
			tw.tween_property(l, "offset_transform_position", Vector2.ZERO, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(wait)
			tw.tween_property(l, "offset_transform_rotation", TILT[i], 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(wait)
		_menu_sub.modulate.a = 0.0
		Motion.arrive(_menu_sub, Vector2(-40, 0), 0.45, 1.0)
		_menu_card.modulate.a = 0.0
		Motion.arrive(_menu_card, Vector2(-70, 0), 0.2, 1.0)
	else:
		_menu_at = -1
		_menu_ring.visible = false
		keypad_close()
		code_edit.release_focus()
		menu_look.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		Motion.fade(_menu_shade, 0.0, 0.5)
		Motion.leave(_menu_card, Vector2(-150, 0))
		Motion.leave(_menu_sub, Vector2(-120, 0), Callable(), 0.05)
		for i in _menu_title.size():
			var l := _menu_title[i]
			Motion.stop(l)
			var tw := l.create_tween().set_parallel()
			l.set_meta("motion", tw)
			tw.tween_property(l, "modulate:a", 0.0, 0.2).set_delay(0.03 * i)
			tw.tween_property(l, "offset_transform_position", Vector2(0, -90), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN).set_delay(0.03 * i)
		menu_look.create_tween().tween_callback(func():
			if not menu.visible:
				menu_look.visible = false).set_delay(0.55)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not menu.visible or overlay:
		return
	var code := key.physical_keycode
	if keypad.visible and code == KEY_ESCAPE:
		keypad_close()
	elif code in [KEY_UP, KEY_DOWN, KEY_TAB]:
		_menu_pick(0 if _menu_at < 0 else posmod(_menu_at + (-1 if code == KEY_UP or key.shift_pressed else 1), _menu_keys.size()))
	elif code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and not key.echo:
		# der erste Druck zeigt nur, wo man ist: so startet nichts aus Versehen
		if _menu_at < 0:
			_menu_pick(0)
		elif _menu_keys[_menu_at] is Button:
			(_menu_keys[_menu_at] as Button).pressed.emit()
	else:
		return
	get_viewport().set_input_as_handled()


func _menu_pick(i: int) -> void:
	_menu_at = i
	var c := _menu_keys[i]
	if c == code_edit:
		code_edit.grab_focus()
	else:
		code_edit.release_focus()
	if not _menu_ring.visible:
		_menu_ring.visible = true
		_menu_ring.global_position = c.get_global_rect().position
		_menu_ring.size = c.size


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _join() -> void:
	keypad_close()
	join_room.emit(code_edit.text.strip_edges().to_upper())


## Große Tasten für Tablets: nur die Zeichen, die in Codes vorkommen.
func _build_keypad() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	keypad_display = UI.sticker("", 38, UI.SUN)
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
	close.pressed.connect(keypad_close)
	row.add_child(close)
	var go := UI.button("Μπαίνω", true, 20)
	go.custom_minimum_size = Vector2(150, 58)
	go.pressed.connect(_join)
	row.add_child(go)
	box.add_child(row)
	keypad = UI.panel(box, UI.card(UI.PAPER, 26, 22))
	keypad.set_anchors_preset(Control.PRESET_CENTER)
	keypad.grow_horizontal = Control.GROW_DIRECTION_BOTH
	keypad.grow_vertical = Control.GROW_DIRECTION_BOTH
	keypad.visible = false
	add_child(keypad)


func _open_keypad() -> void:
	_keypad_opened = Time.get_ticks_msec()
	code_edit.release_focus()
	_update_display()
	_keypad_on = true
	Motion.arrive(keypad)


func keypad_close() -> void:
	if _keypad_on:
		_keypad_on = false
		Motion.leave(keypad)


func _update_display() -> void:
	var shown := code_edit.text + "_".repeat(6 - code_edit.text.length())
	var chars := PackedStringArray()
	for ch in shown:
		chars.append(ch)
	keypad_display.text = " ".join(chars)


func _key(text: String, size: Vector2) -> Button:
	var b := UI.button(text, false, 24 if text.length() == 1 else 19)
	b.custom_minimum_size = size
	return b


# ---------------------------------------------------------------- Wettkampf, Emotes

## Umschalter Μαζί / Αγώνας: der aktive Teil sonnengelb. Nur der Host kann drücken.
func _style_mode() -> void:
	for i in mode_buttons.size():
		var b := mode_buttons[i]
		var on := (i == 1) == competitive
		var base := UI.SUN if on else UI.CREAM
		for state in ["normal", "hover", "focus", "disabled"]:
			b.add_theme_stylebox_override(state, UI.inked(base, 16, 3 if on else 2, 2, Vector4(10, 4, 10, 5)))
		b.add_theme_stylebox_override("pressed", UI.inked(base.darkened(0.1), 16, 1, 2, Vector4(10, 6, 10, 3)))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
			b.add_theme_color_override(c, UI.INK if on else UI.INK_SOFT)
		b.disabled = not is_host
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if is_host else Control.CURSOR_ARROW


func toggle_emotes() -> void:
	if _emotes_on or menu.visible:
		close_emotes()
	else:
		_emotes_on = true
		Motion.arrive(emote_bar)


func emotes_open() -> bool:
	return _emotes_on


func close_emotes() -> void:
	if _emotes_on:
		_emotes_on = false
		Motion.leave(emote_bar)
