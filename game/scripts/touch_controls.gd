extends CanvasLayer
## Touch-Steuerung für Tablets und Handys (Web), nach dem Vorbild von xppvp:
##   Links: Joystick genau dort, wo der Daumen landet; zieht man weiter, wandert er mit.
##   Rechts: wischen = umschauen, kurz tippen = anfassen (wie Linksklick).
##   Großer Knopf unten rechts: anfassen. Er zeigt, was passiert (Bild + Verb: παίρνω, κόβω, βάζω, δίνω …),
##     und man kann vom Knopf aus weiterwischen und sich dabei umschauen.
##   Knopf mit dem Bild des Gehaltenen: ablegen (nur, wenn man etwas hält); darüber: werfen.
##   Kleine Knöpfe: Emotes, von vorn (nur Host).
## Alles halbtransparent, damit die Küche sichtbar bleibt. Die Größen wachsen mit der Bildschirmhöhe.
## Geräte mit Touchscreen UND Tastatur/Maus/Gamepad (z. B. ROG Ally, Laptops mit Touch): Die Knöpfe erscheinen
## erst, wenn wirklich der Bildschirm berührt wird, und verschwinden wieder bei Tastatur, Maus oder Gamepad.

signal interact            # Tippen / großer Knopf (Linksklick)
signal put_down            # Ablegen (Rechtsklick)
signal throw               # Werfen (Q)
signal emotes              # Emote-Leiste auf und zu
signal restart
signal mode_changed(touch: bool)   # Touch-Knöpfe ein-/ausgeblendet

const UI := preload("res://scripts/ui_theme.gd")
const LOOK_SENS := 0.0042
const TAP_MAX_TIME := 0.25
const TAP_MAX_MOVE := 14.0

## Bewegung (x = rechts, y = zurück), Länge 0..1
var move := Vector2.ZERO
## Umschauen seit dem letzten Abholen (Pixel)
var look_delta := Vector2.ZERO
## Andere Bedienelemente (z. B. Pfeile der Rezeptkarte): Berührungen dort sind kein Gehen/Umschauen
var blockers: Array[Control] = []
## Die Rezeptkarte: der Joystick-Hinweis wird daneben gezeichnet, nicht darunter
var avoid: Control = null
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
## Ein Fenster liegt darüber (Garderobe, Menü): nichts annehmen
var paused := false:
	set(v):
		if v == paused:
			return
		paused = v
		if v:
			_reset()
		if _root:
			_root.visible = enabled and shown and not v
## Auch vor dem Spielstart mitzählen: womit wurde zuletzt bedient?
var last_was_touch := false
var _last_touch_ms := -100000

var _root: Control
var _restart_visible := true
## Was der große Knopf gerade tut: {"icon": Texture2D, "verb": String}
var _context := {}
var _held_icon: Texture2D = null
## Finger -> Rolle ("joy", "look", "act", "put", "throw", "emo", "again")
var _role := {}
var _at := {}
var _start := {}
var _moved := {}
var _time := {}
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO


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
	_root.draw.connect(_draw_controls)
	add_child(_root)
	_root.visible = false


## Touch-Steuerung gerade in Benutzung?
func active() -> bool:
	return enabled and shown


func _update_visible() -> void:
	if _root:
		_root.visible = enabled and shown and not paused
	if not (enabled and shown):
		_reset()


func set_restart_visible(v: bool) -> void:
	_restart_visible = v
	_root.queue_redraw()


## Was man anschaut (kitchen.gd, jedes Bild): Bild und Verb für den großen Knopf.
func set_context(c: Dictionary) -> void:
	if c.get("verb", "") != _context.get("verb", "") or c.get("icon") != _context.get("icon"):
		_context = c
		_root.queue_redraw()


## Was man hält (null = nichts): zeigt den Ablegen-Knopf mit diesem Bild.
func set_held(icon: Texture2D) -> void:
	if icon != _held_icon:
		_held_icon = icon
		_root.queue_redraw()


func take_look() -> Vector2:
	var d := look_delta
	look_delta = Vector2.ZERO
	return d * LOOK_SENS


# ---------------------------------------------------------------- Lage der Knöpfe

## Eine Einheit: 1 bei 720 Pixel Höhe (wächst auf großen Tablets mit)
func _u() -> float:
	return clampf(_root.size.y / 720.0, 0.8, 1.6)


func _act_at() -> Vector2:
	return _root.size - Vector2(150, 175) * _u()


func _act_r() -> float:
	return 74.0 * _u()


func _put_at() -> Vector2:
	return _root.size - Vector2(318, 118) * _u()


func _put_r() -> float:
	return 52.0 * _u()


func _throw_at() -> Vector2:
	return _root.size - Vector2(306, 252) * _u()


func _throw_r() -> float:
	return 42.0 * _u()


func _emo_at() -> Vector2:
	return _root.size - Vector2(78, 338) * _u()


func _again_at() -> Vector2:
	return _root.size - Vector2(180, 350) * _u()


func _small_r() -> float:
	return 36.0 * _u()


func _stick_r() -> float:
	return 70.0 * _u()


func _ghost_at() -> Vector2:
	var at := Vector2(150 * _u(), _root.size.y - 150 * _u())
	if avoid and avoid.is_visible_in_tree():
		var r := avoid.get_global_rect()
		if r.end.y > at.y - _stick_r():
			at.x = maxf(at.x, r.end.x + _stick_r() + 40 * _u())
	return at


# ---------------------------------------------------------------- Eingabe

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
	if not enabled or paused:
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
		_touch_drag(d.index, d.position)


## Tastatur, echte Maus oder Gamepad (Maus-Ereignisse, die Godot oder der Browser aus Berührungen nachbilden, zählen nicht).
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
	# weich erscheinen (nach dem Menü, nach einem Fenster), ohne die Eingabe aufzuhalten
	_root.modulate.a = minf(_root.modulate.a + delta * 4.0, 1.0) if _root.visible else 0.0
	for i in _time:
		_time[i] += delta


func _touch_down(index: int, pos: Vector2) -> void:
	if _over_blocker(pos):
		return
	if _role.get(index) == "joy":
		# das Loslassen kam nie an (iPad, Geste vom Rand): sonst liefe man ewig weiter
		move = Vector2.ZERO
		_role.erase(index)
	var role := "look"
	if pos.distance_to(_act_at()) < _act_r() * 1.2:
		role = "act"
		interact.emit()
	elif _held_icon != null and pos.distance_to(_put_at()) < _put_r() * 1.25:
		role = "put"
		put_down.emit()
	elif _held_icon != null and pos.distance_to(_throw_at()) < _throw_r() * 1.2:
		role = "throw"
		throw.emit()
	elif pos.distance_to(_emo_at()) < _small_r() * 1.3:
		role = "emo"
		emotes.emit()
	elif _restart_visible and pos.distance_to(_again_at()) < _small_r() * 1.3:
		role = "again"
		restart.emit()
	elif pos.x < _root.size.x * 0.45 and not "joy" in _role.values():
		role = "joy"
		_origin = pos
		_knob = pos
	_role[index] = role
	_at[index] = pos
	_start[index] = pos
	_moved[index] = 0.0
	_time[index] = 0.0
	_root.queue_redraw()


func _touch_up(index: int, _pos: Vector2) -> void:
	if not _role.has(index):
		return
	match _role[index]:
		"joy":
			move = Vector2.ZERO
		"look":
			if _time[index] <= TAP_MAX_TIME and _moved[index] <= TAP_MAX_MOVE:
				interact.emit()
	for d in [_role, _at, _start, _moved, _time]:
		d.erase(index)
	_root.queue_redraw()


func _touch_drag(index: int, pos: Vector2) -> void:
	if not _role.has(index):
		return
	_moved[index] = maxf(_moved[index], pos.distance_to(_start[index]))
	match _role[index]:
		"joy":
			_knob = pos
			var d := _knob - _origin
			var r := _stick_r()
			if d.length() > r:
				# der Joystick wandert mit dem Daumen mit
				_origin = _knob - d.normalized() * r
				d = _knob - _origin
			move = d / r if d.length() > r * 0.12 else Vector2.ZERO
			_root.queue_redraw()
		"look", "act", "put", "throw":
			# Delta aus der eigenen Fingerposition statt event.relative (im Browser verwechselt Godot
			# dort die Finger, sobald zwei auf dem Bildschirm sind)
			var step: Vector2 = pos - _at[index]
			_at[index] = pos
			if step.length() < 200.0:
				look_delta += step


func _reset() -> void:
	move = Vector2.ZERO
	look_delta = Vector2.ZERO
	for d in [_role, _at, _start, _moved, _time]:
		d.clear()
	if _root:
		_root.queue_redraw()


func _over_blocker(pos: Vector2) -> bool:
	for c in blockers:
		if c.is_visible_in_tree() and c.get_global_rect().grow(6).has_point(pos):
			return true
	return false


# ---------------------------------------------------------------- Zeichnen

const DARK := Color(0.1, 0.12, 0.09, 0.5)
const LIGHT := Color(1, 0.98, 0.92, 0.6)
const RIM := Color(1, 0.98, 0.92, 0.8)
const WHITE := Color(1, 1, 1, 0.95)


func _draw_controls() -> void:
	var u := _u()
	# Joystick (sonst ein blasser Hinweis, wo man ihn findet)
	if "joy" in _role.values():
		_root.draw_circle(_origin, _stick_r(), Color(0, 0, 0, 0.16))
		_root.draw_arc(_origin, _stick_r(), 0, TAU, 48, Color(1, 1, 1, 0.35), 2.0 * u, true)
		var knob := _origin + (_knob - _origin).limit_length(_stick_r())
		_root.draw_circle(knob, _stick_r() * 0.5, Color(UI.SUN, 0.75))
		_root.draw_arc(knob, _stick_r() * 0.5, 0, TAU, 40, Color(UI.INK, 0.6), 2.5 * u, true)
	else:
		var g := _ghost_at()
		_root.draw_arc(g, _stick_r(), 0, TAU, 48, Color(1, 1, 1, 0.28), 2.0 * u, true)
		_root.draw_circle(g, _stick_r() * 0.5, Color(0.1, 0.1, 0.1, 0.3))
		_root.draw_arc(g, _stick_r() * 0.5, 0, TAU, 40, Color(1, 1, 1, 0.4), 2.0 * u, true)
	# Großer Knopf: was man anschaut (Bild) oder eine Hand, darunter das Verb
	var a := _act_at()
	_button(a, _act_r(), "act" in _role.values(), true)
	var icon: Texture2D = _context.get("icon")
	if icon:
		_icon(icon, a, _act_r() * 1.05)
	else:
		_hand(a + Vector2(0, _act_r() * 0.04), _act_r() * 0.8)
	_word(str(_context.get("verb", "")), a + Vector2(0, _act_r() + 24 * u), 22)
	# Ablegen: Bild des Gehaltenen
	if _held_icon:
		var p := _put_at()
		_button(p, _put_r(), "put" in _role.values(), false)
		_icon(_held_icon, p + Vector2(0, -4 * u), _put_r() * 0.95)
		_arrow_down(p + Vector2(_put_r() * 0.55, _put_r() * 0.5), _put_r() * 0.32)
		_word("αφήνω", p + Vector2(0, _put_r() + 20 * u), 18)
		# Werfen: dasselbe Bild, im Bogen unterwegs
		var t := _throw_at()
		_button(t, _throw_r(), "throw" in _role.values(), false)
		_icon(_held_icon, t + Vector2(-_throw_r() * 0.2, _throw_r() * 0.16), _throw_r() * 0.95)
		_arc_arrow(t + Vector2(_throw_r() * 0.1, _throw_r() * 0.35), _throw_r() * 0.78)
		_word("πετάω", t + Vector2(0, -_throw_r() - 22 * u), 18)
	# Emotes: Gesicht
	var e := _emo_at()
	_button(e, _small_r(), "emo" in _role.values(), false)
	_smiley(e, _small_r() * 0.55)
	# Von vorn (nur Host)
	if _restart_visible:
		var r := _again_at()
		_button(r, _small_r(), "again" in _role.values(), false)
		_again(r, _small_r() * 0.48)


func _button(c: Vector2, r: float, pressed: bool, primary: bool) -> void:
	if not primary:
		_root.draw_circle(c, r, LIGHT if pressed else DARK)
		_root.draw_arc(c, r, 0, TAU, 64, RIM, 2.5 * _u(), true)
		return
	# Der große gelbe Knopf: weicher Schatten, kräftiges Gelb mit hellerer Mitte, heller Glanzbogen oben
	var u := _u()
	_root.draw_circle(c + Vector2(0, 4 * u), r + 2 * u, Color(UI.INK, 0.22))
	_root.draw_circle(c, r, Color(UI.SUN.darkened(0.12), 0.9) if not pressed else Color(UI.SUN.darkened(0.3), 0.95))
	_root.draw_circle(c - Vector2(0, r * 0.06), r * 0.86, Color(UI.SUN.lightened(0.18), 0.55 if not pressed else 0.2))
	_root.draw_arc(c, r * 0.9, PI * 1.12, PI * 1.88, 28, Color(1, 1, 1, 0.5), 3.0 * u, true)
	_root.draw_arc(c, r, 0, TAU, 72, Color(UI.INK, 0.85), 3.0 * u, true)


## Bild mit dunklem Rand ringsum: so heben sich auch weiße Dinge (Teller, Salz, Feta) vom Knopf ab.
func _icon(tex: Texture2D, c: Vector2, side: float) -> void:
	var rect := Rect2(c - Vector2(side, side) / 2.0, Vector2(side, side))
	var edge := maxf(side * 0.028, 1.5)
	for i in 12:
		var off := Vector2.from_angle(TAU * i / 12.0) * edge
		_root.draw_texture_rect(tex, Rect2(rect.position + off, rect.size), false, Color(UI.INK.r, UI.INK.g, UI.INK.b, 0.85))
	_root.draw_texture_rect(tex, rect, false)


func _word(text: String, at: Vector2, size: int) -> void:
	if text == "":
		return
	var font := UI.display_font()
	var fs := int(size * _u())
	var w := 260.0 * _u()
	var pos := at + Vector2(-w / 2.0, fs * 0.35)
	_root.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, int(6 * _u()), Color(UI.INK, 0.9))
	_root.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, UI.CREAM)


## Offene Hand (vier Finger, Daumen, Handballen) mit dunklem Rand: liest sich auch klein und auf Gelb.
func _hand(c: Vector2, s: float) -> void:
	var o := c + Vector2(s * 0.04, s * 0.06)
	# [von, bis, halbe Breite] in Einheiten von s
	var bones := [
		[Vector2(0.0, 0.14), Vector2(0.0, 0.4), 0.37],           # Handballen
		[Vector2(-0.27, 0.05), Vector2(-0.33, -0.5), 0.105],     # kleiner Finger … Zeigefinger
		[Vector2(-0.09, 0.0), Vector2(-0.11, -0.7), 0.11],
		[Vector2(0.09, 0.0), Vector2(0.1, -0.76), 0.11],
		[Vector2(0.27, 0.05), Vector2(0.31, -0.62), 0.108],
		[Vector2(0.3, 0.32), Vector2(0.64, 0.0), 0.125],         # Daumen
	]
	for pass_i in 2:
		var grow := s * 0.07 if pass_i == 0 else 0.0
		var color := Color(UI.INK, 0.9) if pass_i == 0 else WHITE
		for b in bones:
			_capsule(o + b[0] * s, o + b[1] * s, b[2] * s + grow, color)
	# feine Linien zwischen den Fingern
	var line := Color(UI.INK, 0.3)
	for x in [-0.18, 0.0, 0.18]:
		_root.draw_line(o + Vector2(x, 0.12) * s, o + Vector2(x * 1.12, -0.2) * s, line, s * 0.035, true)


func _capsule(a: Vector2, b: Vector2, r: float, color: Color) -> void:
	_root.draw_line(a, b, color, r * 2.0, true)
	_root.draw_circle(a, r, color)
	_root.draw_circle(b, r, color)


## Wurfbogen mit Pfeilspitze (von links unten nach rechts oben und wieder hinunter)
func _arc_arrow(c: Vector2, s: float) -> void:
	_root.draw_arc(c, s, PI * 1.15, PI * 1.9, 20, WHITE, s * 0.16, true)
	var tip := c + Vector2(cos(PI * 1.9), sin(PI * 1.9)) * s
	_root.draw_colored_polygon(PackedVector2Array([tip + Vector2(-s * 0.3, -s * 0.06), tip + Vector2(s * 0.22, -s * 0.14),
		tip + Vector2(s * 0.06, s * 0.36)]), WHITE)


func _arrow_down(c: Vector2, s: float) -> void:
	_root.draw_circle(c, s * 1.15, Color(UI.INK, 0.8))
	_root.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.7, -s * 0.05), c + Vector2(s * 0.7, -s * 0.05),
		c + Vector2(0, s * 0.75)]), WHITE)
	_root.draw_rect(Rect2(c + Vector2(-s * 0.25, -s * 0.75), Vector2(s * 0.5, s * 0.75)), WHITE)


func _smiley(c: Vector2, s: float) -> void:
	_root.draw_arc(c, s, 0, TAU, 40, WHITE, s * 0.18, true)
	_root.draw_circle(c + Vector2(-s * 0.36, -s * 0.25), s * 0.14, WHITE)
	_root.draw_circle(c + Vector2(s * 0.36, -s * 0.25), s * 0.14, WHITE)
	_root.draw_arc(c + Vector2(0, s * 0.02), s * 0.5, 0.35, PI - 0.35, 20, WHITE, s * 0.16, true)


func _again(c: Vector2, s: float) -> void:
	_root.draw_arc(c, s, -PI * 0.35, PI * 1.25, 32, WHITE, s * 0.26, true)
	var tip := c + Vector2(cos(-PI * 0.35), sin(-PI * 0.35)) * s
	_root.draw_colored_polygon(PackedVector2Array([tip + Vector2(-s * 0.5, -s * 0.2), tip + Vector2(s * 0.35, -s * 0.45),
		tip + Vector2(s * 0.15, s * 0.45)]), WHITE)
