extends CanvasLayer
## „Ο χαρακτήρας μου“: die eigene Figur einstellen wie im Editor von „Fern“.
## Links die Figur (mit dem Finger oder der Maus drehen), rechts Name, Farben, Hut, Accessoires und Gesicht.
## Die Figur dreht sich mit Schwung weiter, wendet sich bei jedem neuen Stück nach vorn und freut sich darüber.
## Ohne Maus: ↑ ↓ wählt die Zeile, ← → ändert sie, Leertaste = Τυχαία, Enter oder Esc = fertig.
## Alle Wörter auf Griechisch mit Artikel. Gespeichert wird beim Schließen (People.save_mine über kitchen.gd).

signal saved(look: Dictionary)
signal closed

const UI := preload("res://scripts/ui_theme.gd")
const People := preload("res://scripts/people.gd")
const Motion := preload("res://scripts/ui_motion.gd")
const SWATCH := 31.0
## Womit sich die Figur über ein neues Stück freut (abwechselnd, siehe Scout.EMOTES)
const JOY := {
	"skin": ["wave", "yes"], "outfit": ["hero", "flex"], "pants": ["starjump", "yes"], "hat": ["thumbs", "salute"],
	"hat_color": ["thumbs", "yes"], "extra": ["peekaboo", "thumbs"], "scarf": ["heart", "clap"], "face": ["laugh", "yes"],
	"name": ["wave", "bow"],
}
## Licht der Vorschau im Browser
const WEB_AMBIENT := 0.42
const WEB_SUN := 0.62

## Offen? (beim Schließen läuft die Bewegung noch kurz weiter, das Spiel aber schon auch)
var is_open := false
var look := {}
var _scout: Scout
var _pivot: Node3D
var _yaw := 0.0
var _spin_t := 0.0
var _dragging := false
var _spin := 0.0                  # Schwung nach dem Loslassen (rad/s)
var _rest := 0.0                  # so lange bleibt sie stehen, wie man sie gedreht hat
var _hop := 0.0                   # kleiner Hüpfer beim Umziehen
var _hop_v := 0.0
var _joy_n := 0
var _joy_wait := 0.0
var _puff: CPUParticles3D
var _dim: ColorRect
var _panes: Array[Control] = []
## Zeilen in der Reihenfolge auf der Karte: [Schlüssel, Zeile]; _line = ausgewählt (ohne Maus)
var _lines: Array = []
var _line := -1
var _mark: Panel
## Schlüssel -> {"swatches": Array[Button]} oder {"word": Label}
var _pop: Tween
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
	_dim = dim

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.set_anchors_preset(Control.PRESET_CENTER)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(row)

	# Vorschau: eigene kleine Welt mit Licht, die Figur steht auf einem runden Teppich
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(326, 546)
	svc.mouse_filter = Control.MOUSE_FILTER_STOP
	svc.gui_input.connect(_on_preview_input)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	svc.add_child(_viewport)
	_build_stage()
	var preview := UI.panel(svc, UI.inked(UI.PAPER_2, 26, 7, 3, Vector4(13, 13, 13, 13)))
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
	var card := UI.panel(col, UI.card(UI.PAPER, 26, 22))
	row.add_child(card)
	_panes = [preview, card]
	_mark = Panel.new()
	var ms := UI.box(Color(UI.SUN_LIGHT, 0.45), 16)
	_mark.add_theme_stylebox_override("panel", ms)
	_mark.show_behind_parent = true
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.visible = false
	(_lines[0][1] as Node).get_child(0).add_child(_mark)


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
	cyl.top_radius = 0.62
	cyl.bottom_radius = 0.64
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
	# beim Umziehen: ein paar weiche Tupfer in der neuen Farbe
	_puff = CPUParticles3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.03
	ball.height = 0.06
	ball.radial_segments = 10
	ball.rings = 5
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball.material = bm
	_puff.mesh = ball
	_puff.amount = 18
	_puff.one_shot = true
	_puff.emitting = false
	_puff.explosiveness = 0.95
	_puff.lifetime = 0.75
	_puff.direction = Vector3.UP
	_puff.spread = 180.0
	_puff.flatness = 0.25
	_puff.initial_velocity_min = 0.7
	_puff.initial_velocity_max = 1.5
	_puff.damping_min = 1.6
	_puff.damping_max = 2.4
	_puff.gravity = Vector3(0, -0.9, 0)
	_puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_puff.emission_sphere_radius = 0.22
	_puff.scale_amount_min = 0.5
	_puff.scale_amount_max = 1.2
	var small := Curve.new()
	small.add_point(Vector2(0, 0.6))
	small.add_point(Vector2(0.2, 1.0))
	small.add_point(Vector2(1, 0.0))
	_puff.scale_amount_curve = small
	_viewport.add_child(_puff)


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
	w.custom_minimum_size = Vector2(290, 0)   # auch das längste Wort schiebt den Pfeil nicht weg
	w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(w)
	line.add_child(_arrow("›", key, 1))
	col.add_child(line)
	_lines.append([key, line])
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
	_lines.append([key, line])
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
	b.pressed.connect(_step.bind(key, step))
	return b


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func open(current: Dictionary) -> void:
	look = current.duplicate()
	is_open = true
	if _scout and is_instance_valid(_scout):
		_scout.queue_free()
	_scout = Scout.new(look)
	_scout.rotation.y = 0.0
	_pivot.add_child(_scout)
	_yaw = -0.9
	_spin_t = 0.0
	_spin = 0.0
	_rest = 0.0
	_hop = 0.0
	_hop_v = 0.0
	_joy_wait = 0.9
	_dragging = false
	_line = -1
	_mark.visible = false
	_refresh()
	if not visible:
		_dim.modulate.a = 0.0
	visible = true
	Motion.fade(_dim, 1.0)
	Motion.arrive(_panes[0], Vector2(-60, 0))
	Motion.arrive(_panes[1], Vector2(60, 0), 0.05)
	_scout.play_emote("wave")


func close() -> void:
	if not is_open:
		return
	is_open = false
	_dragging = false
	Motion.fade(_dim, 0.0)
	Motion.leave(_panes[0], Vector2(-40, 0))
	Motion.leave(_panes[1], Vector2(40, 0), func():
		if not is_open:
			visible = false
			if is_instance_valid(_scout):
				_scout.queue_free()
			_scout = null)
	saved.emit(look.duplicate())
	closed.emit()


## Wort vor oder zurück: das neue rutscht aus der Richtung des Pfeils herein
func _step(key: String, step: int) -> void:
	_pick(key, posmod(int(look.get(key, 0)) + step, _words(key).size()))
	var w: Label = _name_label if key == "name" else _rows[key]["word"]
	w.modulate.a = 0.0
	Motion.arrive(w, Vector2(26 * step, 0), 0.0, 1.0)


func _pick(key: String, value: int) -> void:
	if not is_open:
		return
	look[key] = value
	# eine Farbe für das Tuch, aber keins an: dann bindet sie es um (sonst sähe man nichts)
	if key == "scarf" and not int(look.get("extra", 0)) in [3, 4]:
		look["extra"] = 4 if int(look.get("extra", 0)) == 1 else 3
	_scout.set_look_data(look)
	_scout.apply_look()
	if _pop != null and _pop.is_valid():
		_pop.kill()      # sonst wächst die vorige Farbe zu Ende und zwei sehen gewählt aus
	_refresh()
	if _rows.has(key) and _rows[key].has("swatches"):
		var b: Button = _rows[key]["swatches"][value]
		b.scale = Vector2.ONE * 0.85
		_pop = b.create_tween()
		_pop.tween_property(b, "scale", Vector2.ONE * 1.12, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_enjoy(key)


## Sie dreht sich zu uns, hüpft kurz und freut sich – bei schnellem Durchklicken nicht jedes Mal von vorn.
func _enjoy(key: String) -> void:
	_spin = 0.0
	_rest = 0.0
	_spin_t = 0.0
	_hop_v = 1.5
	var colors := _colors(key) if _rows.has(key) and _rows[key].has("swatches") else [UI.SUN]
	_puff.color = colors[int(look.get(key, 0)) % colors.size()]
	_puff.position = Vector3(0, {"pants": 0.5, "outfit": 0.85, "scarf": 1.0, "hat": 1.6, "hat_color": 1.6}.get(key, 1.2), 0.25)
	_puff.restart()
	if _joy_wait > 0.0 and key != "":
		return
	_joy_wait = 0.7
	_joy_n += 1
	_scout.play_emote("cheer" if key == "" else JOY[key][_joy_n % JOY[key].size()])


func _randomize() -> void:
	if not is_open:
		return
	var r := Scout.random_look()
	for k in r:
		if look.has(k):
			look[k] = r[k]
	look["name"] = randi() % People.NAMES.size()
	_scout.set_look_data(look)
	_scout.apply_look()
	_refresh()
	_enjoy("")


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
	delta = minf(delta, 0.05)
	_spin_t += delta
	_joy_wait -= delta
	if _dragging:
		_spin = lerpf(_spin, 0.0, 1.0 - exp(-8.0 * delta))
	elif absf(_spin) > 0.05:
		# mit Schwung losgelassen: dreht sich aus
		_yaw += _spin * delta
		_spin *= exp(-2.6 * delta)
	elif _rest > 0.0:
		_rest -= delta
	else:
		# sanft hin und her, damit man die Figur von allen Seiten sieht
		_yaw = lerp_angle(_yaw, sin(_spin_t * 0.5) * 0.5, 1.0 - exp(-3.2 * delta))
	_hop_v += (-_hop * 210.0 - _hop_v * 13.0) * delta
	_hop += _hop_v * delta
	_pivot.rotation.y = PI + _yaw   # die Figur schaut nach -Z, die Kamera steht bei +Z
	_pivot.position.y = maxf(_hop, 0.0) * 0.6
	_pivot.scale = Vector3(1.0 - _hop * 0.45, 1.0 + _hop * 0.7, 1.0 - _hop * 0.45)


func _turn(dx: float) -> void:
	_yaw += dx * 0.012
	_spin = lerpf(_spin, clampf(dx * 0.012 / maxf(get_process_delta_time(), 0.008), -9.0, 9.0), 0.4)
	_rest = 2.5


func _on_preview_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_hold(e.pressed)
	elif e is InputEventMouseMotion and _dragging:
		_turn(e.relative.x)
	elif e is InputEventScreenTouch and e.index == 0:
		_hold(e.pressed)
	elif e is InputEventScreenDrag and e.index == 0 and _dragging:
		_turn(e.relative.x)


func _hold(on: bool) -> void:
	_dragging = on
	if on:
		_spin = 0.0


func _unhandled_input(e: InputEvent) -> void:
	if not is_open:
		return
	var key := e as InputEventKey
	if key != null and key.pressed:
		match key.physical_keycode:
			KEY_UP, KEY_DOWN:
				_choose(posmod(_line + (1 if key.physical_keycode == KEY_DOWN else -1), _lines.size()) if _line >= 0 else 0)
			KEY_LEFT, KEY_RIGHT:
				var step := 1 if key.physical_keycode == KEY_RIGHT else -1
				if _line < 0:
					_choose(0)
				var id: String = _lines[_line][0]
				if id == "name" or _rows[id].has("word"):
					_step(id, step)
				else:
					_pick(id, posmod(int(look.get(id, 0)) + step, _colors(id).size()))
			KEY_SPACE:
				if not key.echo:
					_randomize()
			KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_C:
				close()
			_:
				return
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## Zeile auswählen (ohne Maus): ein heller Streifen dahinter
func _choose(i: int) -> void:
	_line = i
	var line: Control = _lines[i][1]
	# hängt an der Überschrift der Zeile, so bringt es deren Anordnung nicht durcheinander
	var title := line.get_child(0) as Control
	_mark.reparent(title, false)
	_mark.visible = true
	_mark.position = Vector2(-10, -3 - title.position.y)
	_mark.size = line.size + Vector2(20, 6)
