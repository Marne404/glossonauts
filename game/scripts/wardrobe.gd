extends CanvasLayer
## „Ο χαρακτήρας μου“: die eigene Figur einstellen wie im Editor von „Fern“.
## Links die Figur (mit dem Finger oder der Maus drehen), rechts Name, Farben, Hut, Accessoires und Gesicht.
## Alle Wörter auf Griechisch mit Artikel. Gespeichert wird beim Schließen (People.save_mine über kitchen.gd).

signal saved(look: Dictionary)
signal closed

const UI := preload("res://scripts/ui_theme.gd")
const People := preload("res://scripts/people.gd")
const SWATCH := 30.0
## Licht der Vorschau im Browser
const WEB_AMBIENT := 0.42
const WEB_SUN := 0.62

var look := {}
var _scout: Scout
var _pivot: Node3D
var _yaw := 0.0
var _spin_t := 0.0
var _dragging := false
## Schlüssel -> {"swatches": Array[Button]} oder {"word": Label}
var _rows := {}
var _name_label: Label
var _viewport: SubViewport


func _ready() -> void:
	layer = 10
	visible = false
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(UI.INK, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.set_anchors_preset(Control.PRESET_CENTER)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(row)

	# Vorschau: eigene kleine Welt mit Licht, die Figur steht auf einem runden Teppich
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(340, 560)
	svc.mouse_filter = Control.MOUSE_FILTER_STOP
	svc.gui_input.connect(_on_preview_input)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	svc.add_child(_viewport)
	_build_stage()
	var preview := UI.panel(svc, UI.inked(UI.PAPER_2, 26, 7, 3, Vector4(6, 6, 6, 6)))
	row.add_child(preview)

	# Einstellungen
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.add_child(UI.sticker("Ο χαρακτήρας μου", 34, UI.SUN))
	_name_label = _cycle_row(col, "Το όνομά μου", "name")
	for part in People.PARTS:
		if part[2] == "colors":
			_color_row(col, part[1], part[0])
		else:
			_rows[part[0]] = {"word": _cycle_row(col, part[1], part[0])}
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	var rnd := UI.button("Τυχαία", false, 19)
	rnd.pressed.connect(_randomize)
	buttons.add_child(rnd)
	var ok := UI.button("Έτοιμο!", true, 22)
	ok.custom_minimum_size = Vector2(170, 0)
	ok.pressed.connect(close)
	buttons.add_child(ok)
	col.add_child(_gap(4))
	col.add_child(buttons)
	row.add_child(UI.panel(col, UI.card(UI.PAPER, 26, 22)))


func _build_stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = UI.PAPER_2
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1.0, 0.96, 0.9)
	e.ambient_light_energy = 0.75
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	_viewport.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.5, 0)
	sun.light_energy = 1.1
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.shadow_enabled = true
	_viewport.add_child(sun)
	# Im Browser (Compatibility-Renderer) wird es sonst überbelichtet: weniger Licht, wie in der Küche
	if OS.has_feature("web") or OS.has_environment("GLOSSO_WEB_LOOK"):
		e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		e.ambient_light_energy = WEB_AMBIENT
		sun.light_energy = WEB_SUN
	var cam := Camera3D.new()
	var eye := Vector3(0, 1.1, 4.6)
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, 0.9, 0) - eye), eye)
	cam.fov = 30
	_viewport.add_child(cam)
	var rug := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.8
	cyl.bottom_radius = 0.82
	cyl.height = 0.04
	rug.mesh = cyl
	var m := StandardMaterial3D.new()
	m.albedo_color = UI.SKY.lightened(0.25)
	m.roughness = 0.9
	rug.material_override = m
	rug.position.y = -0.02
	_viewport.add_child(rug)
	_pivot = Node3D.new()
	_viewport.add_child(_pivot)


## Zeile zum Durchblättern: Überschrift, ‹ Wort ›
func _cycle_row(col: VBoxContainer, title: String, key: String) -> Label:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	var t := UI.label(title, 17, UI.INK_SOFT, UI.title_font())
	t.custom_minimum_size = Vector2(200, 0)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(t)
	line.add_child(_arrow("‹", key, -1))
	var w := UI.label("", 20, UI.INK, UI.display_font())
	w.custom_minimum_size = Vector2(250, 0)
	w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(w)
	line.add_child(_arrow("›", key, 1))
	col.add_child(line)
	return w


## Zeile mit Farbfeldern
func _color_row(col: VBoxContainer, title: String, key: String) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	var t := UI.label(title, 17, UI.INK_SOFT, UI.title_font())
	t.custom_minimum_size = Vector2(200, 0)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(t)
	var sw := HBoxContainer.new()
	sw.add_theme_constant_override("separation", 5)
	var list: Array = _colors(key)
	var buttons: Array[Button] = []
	for i in list.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(SWATCH, SWATCH)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var idx := i
		b.pressed.connect(func(): _pick(key, idx))
		b.set_meta("color", list[i])
		sw.add_child(b)
		buttons.append(b)
	line.add_child(sw)
	col.add_child(line)
	_rows[key] = {"swatches": buttons}


func _colors(key: String) -> Array:
	match key:
		"skin":
			return Scout.SKIN_COLORS
		"outfit":
			return Scout.OUTFIT_COLORS
		"pants":
			return Scout.PANTS_COLORS
	return Scout.ACCENT_COLORS


func _words(key: String) -> Array:
	match key:
		"name":
			return People.NAMES.map(func(n): return n[0])
		"hat":
			return People.HAT_WORDS
		"extra":
			return People.EXTRA_WORDS
		"face":
			return People.FACE_WORDS
	return []


func _arrow(text: String, key: String, step: int) -> Button:
	var b := UI.button(text, false, 22)
	b.custom_minimum_size = Vector2(44, 40)
	b.pressed.connect(func(): _pick(key, posmod(int(look.get(key, 0)) + step, _words(key).size())))
	return b


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func open(current: Dictionary) -> void:
	look = current.duplicate()
	if _scout:
		_scout.queue_free()
	_scout = Scout.new(look)
	_scout.rotation.y = 0.0
	_pivot.add_child(_scout)
	_yaw = 0.0
	_spin_t = 0.0
	_refresh()
	visible = true


func close() -> void:
	if not visible:
		return
	visible = false
	saved.emit(look.duplicate())
	closed.emit()


func _pick(key: String, value: int) -> void:
	look[key] = value
	_scout.set_look_data(look)
	_scout.apply_look()
	if key in ["hat", "extra", "face"]:
		_scout.play_emote("thumbs" if key != "face" else "yes")
	_refresh()


func _randomize() -> void:
	var r := Scout.random_look()
	for k in r:
		if look.has(k):
			look[k] = r[k]
	look["name"] = randi() % People.NAMES.size()
	_scout.set_look_data(look)
	_scout.apply_look()
	_scout.play_emote("cheer")
	_refresh()


func _refresh() -> void:
	_name_label.text = People.word(int(look.get("name", 0)))
	for key in _rows:
		var r: Dictionary = _rows[key]
		if r.has("word"):
			(r["word"] as Label).text = str(_words(key)[int(look.get(key, 0)) % _words(key).size()])
		else:
			for i in r["swatches"].size():
				var b: Button = r["swatches"][i]
				var on: bool = i == int(look.get(key, 0))
				var c: Color = b.get_meta("color")
				for state in ["normal", "hover", "pressed", "focus"]:
					var sb := UI.box(c.lightened(0.1) if state == "hover" else c, int(SWATCH / 2.0))
					sb.set_border_width_all(4 if on else 2)
					sb.border_color = UI.INK if on else Color(UI.INK, 0.35)
					b.add_theme_stylebox_override(state, sb)
				b.scale = Vector2.ONE * (1.12 if on else 1.0)
				b.pivot_offset = Vector2(SWATCH, SWATCH) / 2.0


func _process(delta: float) -> void:
	if not visible or _scout == null:
		return
	_spin_t += delta
	if not _dragging:
		# sanft hin und her, damit man die Figur von allen Seiten sieht
		_yaw = lerp_angle(_yaw, sin(_spin_t * 0.5) * 0.6, 1.0 - exp(-2.0 * delta))
	_pivot.rotation.y = PI + _yaw   # die Figur schaut nach -Z, die Kamera steht bei +Z


func _on_preview_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_dragging = e.pressed
	elif e is InputEventMouseMotion and _dragging:
		_yaw += e.relative.x * 0.012
	elif e is InputEventScreenTouch:
		_dragging = e.pressed
	elif e is InputEventScreenDrag:
		_yaw += e.relative.x * 0.012


func _unhandled_input(e: InputEvent) -> void:
	if visible and e.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
