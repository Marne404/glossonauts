extends CanvasLayer
## Touch-Steuerung für Tablet/Handy (Web).
## Geräte mit Touchscreen UND Tastatur/Maus/Gamepad (z. B. ROG Ally, Laptops mit Touch):
## Die Knöpfe erscheinen erst, wenn wirklich der Bildschirm berührt wird, und verschwinden wieder,
## sobald Tastatur, Maus oder Gamepad benutzt werden. Tastatur und Maus funktionieren immer.
##   Linke Bildschirmhälfte: Joystick (gehen)
##   Rechte Bildschirmhälfte: ziehen = umschauen, kurz tippen = Aktion (wie Linksklick)
##   Buttons: Ablegen (wie Rechtsklick), Winken, Nochmal (nur Host)

signal interact            # kurzes Tippen / Aktions-Button (Linksklick)
signal put_down            # Ablegen (Rechtsklick)
signal wave
signal restart
signal mode_changed(touch: bool)   # Touch-Knöpfe ein-/ausgeblendet

const INK := Color(0.12, 0.17, 0.32)
const BLUE := Color(0.05, 0.34, 0.69)
const CREAM := Color(1.0, 0.97, 0.9)
const UI := preload("res://scripts/ui_theme.gd")
const STICK_RADIUS := 90.0
const LOOK_SENS := 0.005
const TAP_MAX_TIME := 0.25
const TAP_MAX_MOVE := 14.0

## Bewegung (x = rechts, y = zurück), Länge 0..1
var move := Vector2.ZERO
## Umschauen seit dem letzten Abholen (Pixel)
var look_delta := Vector2.ZERO
## Andere Bedienelemente (z. B. Pfeile der Rezeptkarte): Berührungen dort sind kein Gehen/Umschauen
var blockers: Array[Control] = []
## Das Gerät hat einen Touchscreen und das Spiel läuft (Menü zu)
var enabled := false:
	set(v):
		enabled = v
		_update_visible()
## Zuletzt wurde der Bildschirm berührt (nicht Tastatur/Maus/Gamepad)
var shown := false:
	set(v):
		if v == shown:
			return
		shown = v
		_update_visible()
		mode_changed.emit(v)
## Auch vor dem Spielstart mitzählen: womit wurde zuletzt bedient?
var last_was_touch := false
var _last_touch_ms := -100000

var _root: Control
var _stick_base: Panel
var _stick_knob: Panel
var _restart_button: Button
var _stick_id := -1
var _stick_origin := Vector2.ZERO
var _look_id := -1
var _look_last := Vector2.ZERO
var _look_start := Vector2.ZERO
var _look_moved := 0.0
var _look_time := 0.0


static func is_touch_device() -> bool:
	if DisplayServer.is_touchscreen_available():
		return true
	if OS.has_feature("web"):
		var v = JavaScriptBridge.eval("(('ontouchstart' in window) || navigator.maxTouchPoints > 0) ? 1 : 0", true)
		return int(v) == 1
	return false


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_stick_base = _circle(STICK_RADIUS * 2.0, Color(CREAM, 0.35), Color(BLUE, 0.7))
	_stick_knob = _circle(STICK_RADIUS, Color(BLUE, 0.6), Color(CREAM, 0.9))
	_stick_base.visible = false
	_stick_knob.visible = false
	_root.add_child(_stick_base)
	_root.add_child(_stick_knob)

	# Buttons unten rechts
	var put := _round_button("Αφήνω", 150.0, func(): put_down.emit())
	_place(put, Vector2(1, 1), Vector2(-190, -190))
	var act := _round_button("Αγγίζω", 150.0, func(): interact.emit(), true)
	_place(act, Vector2(1, 1), Vector2(-360, -170))
	var hi := _round_button("👋", 90.0, func(): wave.emit())
	_place(hi, Vector2(1, 1), Vector2(-120, -330))
	_restart_button = _round_button("↻", 90.0, func(): restart.emit())
	_place(_restart_button, Vector2(1, 1), Vector2(-230, -330))
	_root.visible = false


## Touch-Steuerung gerade in Benutzung?
func active() -> bool:
	return enabled and shown


func _update_visible() -> void:
	if _root:
		_root.visible = enabled and shown
	if not (enabled and shown):
		_reset()


func set_restart_visible(v: bool) -> void:
	_restart_button.visible = v


func take_look() -> Vector2:
	var d := look_delta
	look_delta = Vector2.ZERO
	return d * LOOK_SENS


func _input(event: InputEvent) -> void:
	var touching := event is InputEventScreenTouch or event is InputEventScreenDrag
	if touching:
		last_was_touch = true
		_last_touch_ms = Time.get_ticks_msec()
	elif _is_other_device(event):
		last_was_touch = false
		if shown:
			shown = false
		return
	if not enabled:
		return
	if touching and not shown:
		shown = true
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touch_down(t.index, t.position)
		else:
			_touch_up(t.index, t.position)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_touch_drag(d.index, d.position, d.relative)


## Tastatur, echte Maus oder Gamepad (Maus-Ereignisse, die Godot aus Berührungen nachbildet, zählen nicht).
func _is_other_device(event: InputEvent) -> bool:
	if event is InputEventKey:
		return (event as InputEventKey).pressed
	if event is InputEventJoypadButton:
		return (event as InputEventJoypadButton).pressed
	if event is InputEventJoypadMotion:
		return absf((event as InputEventJoypadMotion).axis_value) > 0.5
	if event is InputEventMouse:
		if event.device == InputEvent.DEVICE_ID_EMULATION or Time.get_ticks_msec() - _last_touch_ms < 700:
			return false
		if event is InputEventMouseMotion:
			return (event as InputEventMouseMotion).relative.length() > 3.0
		return (event as InputEventMouseButton).pressed
	return false


func _process(delta: float) -> void:
	if _look_id != -1:
		_look_time += delta


func _touch_down(index: int, pos: Vector2) -> void:
	if _over_button(pos):
		return
	var half := get_viewport().get_visible_rect().size.x * 0.5
	if pos.x < half and _stick_id == -1:
		_stick_id = index
		_stick_origin = pos
		_stick_base.position = pos - _stick_base.size / 2.0
		_stick_knob.position = pos - _stick_knob.size / 2.0
		_stick_base.visible = true
		_stick_knob.visible = true
	elif pos.x >= half and _look_id == -1:
		_look_id = index
		_look_start = pos
		_look_last = pos
		_look_moved = 0.0
		_look_time = 0.0


func _touch_up(index: int, pos: Vector2) -> void:
	if index == _stick_id:
		_stick_id = -1
		move = Vector2.ZERO
		_stick_base.visible = false
		_stick_knob.visible = false
	elif index == _look_id:
		if _look_time <= TAP_MAX_TIME and _look_moved <= TAP_MAX_MOVE:
			interact.emit()
		_look_id = -1


func _touch_drag(index: int, pos: Vector2, rel: Vector2) -> void:
	if index == _stick_id:
		var off := (pos - _stick_origin).limit_length(STICK_RADIUS)
		_stick_knob.position = _stick_origin + off - _stick_knob.size / 2.0
		move = off / STICK_RADIUS
		if move.length() < 0.15:
			move = Vector2.ZERO
	elif index == _look_id:
		_look_moved = maxf(_look_moved, pos.distance_to(_look_start))
		# Delta aus eigener Fingerposition statt event.relative (robust bei Multi-Touch)
		var step := pos - _look_last
		_look_last = pos
		if step.length() < 200.0:
			look_delta += step


func _reset() -> void:
	move = Vector2.ZERO
	look_delta = Vector2.ZERO
	_stick_id = -1
	_look_id = -1
	if _stick_base:
		_stick_base.visible = false
		_stick_knob.visible = false


func _over_button(pos: Vector2) -> bool:
	for child in _root.get_children():
		if child is Button and child.visible and child.get_global_rect().has_point(pos):
			return true
	for c in blockers:
		if c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			return true
	return false


# ---------------------------------------------------------------- Bausteine

func _place(c: Control, anchor: Vector2, offset: Vector2) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.position = Vector2.ZERO
	c.offset_left = offset.x
	c.offset_top = offset.y
	c.offset_right = offset.x + c.custom_minimum_size.x
	c.offset_bottom = offset.y + c.custom_minimum_size.y


func _circle(diameter: float, fill: Color, border: Color) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(diameter, diameter)
	p.size = Vector2(diameter, diameter)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(int(diameter / 2.0))
	sb.set_border_width_all(4)
	sb.border_color = border
	p.add_theme_stylebox_override("panel", sb)
	return p


func _round_button(text: String, diameter: float, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(diameter, diameter)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UI.title_font())
	b.add_theme_font_size_override("font_size", 20 if diameter > 100.0 else 36)
	var text_color := UI.WHITE if primary else UI.BLUE
	for c in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color"]:
		b.add_theme_color_override(c, text_color)
	var fill := Color(UI.BLUE, 0.82) if primary else Color(UI.WHITE, 0.78)
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := UI.box(fill.darkened(0.15) if state == "pressed" else fill, int(diameter / 2.0))
		sb.border_width_bottom = 2 if state == "pressed" else 6
		sb.border_color = Color(UI.BLUE_DARK if primary else Color("b9c3d6"), 0.9)
		sb.shadow_color = Color(0.05, 0.1, 0.25, 0.2)
		sb.shadow_size = 8
		b.add_theme_stylebox_override(state, sb)
	b.pressed.connect(action)
	_root.add_child(b)
	return b
