extends Node3D
## Der Wecker im Schlafzimmer: großes Zifferblatt, zwei Zeiger, die wirklich gehen, darüber die Uhrzeit.
## Vorn = −z, Ursprung = Standfläche. show_hour() stellt die Stunde (immer volle Stunden): Der große Zeiger läuft einmal
## herum, der kleine rückt dabei eine Zahl weiter – beide hängen an derselben Zeit und können nie auseinanderlaufen.
## Das Läuten (pose_ring) zeigt der Auftrag „Θέλω να ξυπνήσω στις επτά“.

const Items := preload("res://scripts/items.gd")
const Mesh3 := preload("res://scripts/scout/mesh3.gd")
const World := preload("res://scripts/world.gd")
const UI := preload("res://scripts/ui_theme.gd")

const RED := Color(0.91, 0.27, 0.23)
const GOLD := Color(1.0, 0.77, 0.27)
const FACE := Color(1.0, 0.99, 0.94)
const INK := Color(0.13, 0.17, 0.27)
const BLUE := Color(0.13, 0.36, 0.72)
const R := 0.17                 # Gehäuse
const DIAL := 0.148             # Zifferblatt
const CENTRE := 0.215           # Höhe der Achse
const FRONT := -0.05            # Ebene des Zifferblatts
const KNOB := Vector3(-0.2, 0.2, -0.005)   # Rädchen zum Stellen, von vorn gesehen rechts
const BIG := 1.4               # so groß steht er im Schlafzimmer: die Zahlen sollen von weitem lesbar sein
## Feder der Zeiger: gut eine halbe Sekunde je Stunde, am Ende ein winziges Nachfedern
const PULL := 13.0
const DAMP := 0.8

var hour := 0                   # gestellte Stunde (1–12)
var turning := false

var _now := 0.0                 # gezeigte Zeit in Stunden
var _goal := 0.0
var _v := 0.0
var _pop := 0.0
var _body: Node3D               # alles außer der Schrift: hüpft und wackelt beim Läuten
var _bells: Array[Node3D] = []
var _hammer: Node3D
var _short: Node3D
var _long: Node3D
var _label: Label3D
var _knob: Node3D


func _init() -> void:
	_body = Node3D.new()
	add_child(_body)
	_build_case()
	_short = _hand(0.07, 0.013, RED.darkened(0.12), FRONT - 0.006)
	_long = _hand(0.097, 0.008, BLUE, FRONT - 0.012)
	var cap := Items.mesh(_body, Mesh3.blob(Vector3(0.014, 0.014, 0.008), 2.0, 6, 12), Vector3(0, CENTRE, FRONT - 0.014), GOLD)
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side in [1.0, -1.0]:
		var bell := Node3D.new()
		bell.position = Vector3(0, CENTRE, 0)
		bell.rotation.z = side * 0.6
		_body.add_child(bell)
		var dome := Items.mesh(bell, Mesh3.lathe([Vector2(0, 0.0), Vector2(0.05, 0.0), Vector2(0.064, -0.004), Vector2(0.066, 0.004),
			Vector2(0.06, 0.022), Vector2(0.044, 0.042), Vector2(0.022, 0.053), Vector2(0.0, 0.056)], 18), Vector3(0, R + 0.018, 0), GOLD)
		Items.gloss(dome, 0.4)
		_bells.append(bell)
	_knob = Node3D.new()
	_knob.position = KNOB
	_body.add_child(_knob)
	# geriffelt, damit man es drehen sieht
	Items.mesh(_knob, _ribbed(0.03, 0.026), Vector3.ZERO, GOLD)
	_hammer = Node3D.new()
	_hammer.position = Vector3(0, CENTRE + R - 0.01, 0)
	_body.add_child(_hammer)
	Items.mesh(_hammer, Mesh3.tube([Vector3.ZERO, Vector3(0, 0.05, 0)], 0.006, 8), Vector3.ZERO, INK)
	Items.mesh(_hammer, Mesh3.blob(Vector3(0.02, 0.016, 0.016), 2.6, 6, 10), Vector3(0, 0.055, 0), INK)
	_label = World.label(self, "", Vector3(0, CENTRE + R + 0.255, 0), 0.0026)   # darunter bleibt Platz für das Wort beim Ansehen
	_label.modulate = UI.SUN_LIGHT
	show_hour(12, true)


## Gehäuse, Füße, Zifferblatt, Striche und Zahlen: ein einziges Mesh
func _build_case() -> void:
	var case := Node3D.new()
	_body.add_child(case)
	var front := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, CENTRE, 0))   # Drehachse nach vorn
	var shell := Items.mesh(case, Mesh3.lathe([Vector2(0, -0.055), Vector2(0.1, -0.055), Vector2(0.145, -0.045), Vector2(R - 0.004, -0.02),
		Vector2(R, 0.01), Vector2(R, 0.04), Vector2(R - 0.004, 0.056), Vector2(R - 0.012, 0.06), Vector2(DIAL + 0.002, 0.058),
		Vector2(DIAL, 0.048)], 36), Vector3.ZERO, RED)
	shell.transform = front
	var dial := Items.mesh(case, Mesh3.lathe([Vector2(DIAL + 0.002, -FRONT), Vector2(0.0, -FRONT)], 36), Vector3.ZERO, FACE)
	dial.transform = front
	for side in [-1.0, 1.0]:
		Items.mesh(case, Mesh3.tube([Vector3(side * 0.08, CENTRE - R + 0.035, 0), Vector3(side * 0.112, 0.018, 0)], 0.018, 10), Vector3.ZERO, GOLD)
		Items.mesh(case, Mesh3.tube([Vector3.ZERO, Vector3(-side * sin(0.6) * 0.03, cos(0.6) * 0.03, 0)], 0.012, 8),
			Vector3(-side * sin(0.6) * (R - 0.006), CENTRE + cos(0.6) * (R - 0.006), 0), RED)
	Items.mesh(case, Mesh3.tube([Vector3(-R + 0.01, KNOB.y, KNOB.z), Vector3(KNOB.x, KNOB.y, KNOB.z)], 0.009, 8), Vector3.ZERO, RED)
	for n in range(1, 13):
		var a := TAU * n / 12.0
		var out := Vector3(-sin(a), cos(a), 0)      # von vorn gesehen im Uhrzeigersinn
		var big := n % 3 == 0
		var tick := Items.box(case, Vector3(0.008 if big else 0.005, 0.012, 0.002), Vector3(0, CENTRE, FRONT - 0.001) + out * (DIAL - 0.009), INK)
		tick.rotation.z = a
		var text := TextMesh.new()
		text.text = str(n)
		text.font = UI.display_font()
		text.font_size = 32
		text.pixel_size = 0.00132 if big else 0.00116
		text.depth = 0.0
		text.curve_step = 2.0
		var num := Items.mesh(case, text, Vector3(0, CENTRE, FRONT - 0.002) + out * (DIAL - 0.036), INK)
		num.rotation.y = PI
	Items.bake(case)


## Rädchen mit Rillen, Achse x
func _ribbed(r: float, wide: float) -> ArrayMesh:
	var pts := PackedVector3Array()
	var nor := PackedVector3Array()
	for i in 4:
		var x: float = [-wide * 0.5, -wide * 0.5, wide * 0.5, wide * 0.5][i]
		for j in 49:
			var a := TAU * j / 48.0
			var q: float = (0.0 if i in [0, 3] else r * (1.0 + 0.09 * cos(a * 8.0)))
			pts.append(Vector3(x, cos(a) * q, sin(a) * q))
			nor.append(Vector3(-0.8 if i < 2 else 0.8, cos(a) * 0.6, sin(a) * 0.6).normalized())
	return Mesh3.grid(pts, nor, 4, 49)


func _hand(length: float, half: float, color: Color, z: float) -> Node3D:
	var h := Node3D.new()
	h.position = Vector3(0, CENTRE, z)
	_body.add_child(h)
	var tail := 0.018
	var m := Items.mesh(h, Mesh3.blob(Vector3(half, (length + tail) * 0.5, 0.0028), 3.4, 10, 12), Vector3(0, (length - tail) * 0.5, 0), color)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return h


func show_hour(v: int, instant := false) -> void:
	v = clampi(v, 1, 12)
	if v == hour and not instant:
		return
	# vorwärts, wie man es stellt; nur beim Zurückstellen (neuer Auftrag) der kürzere Weg rückwärts
	var step := posmod(v - hour, 12)
	_goal += float(step if step <= 6 else step - 12)
	hour = v
	_label.text = "%d:00" % v
	if instant:
		_goal = float(v)
		_now = _goal
		_v = 0.0
		_pop = 0.0
	else:
		_pop = 1.0
	turning = not instant
	set_process(turning)
	_apply()


func _process(delta: float) -> void:
	var left := minf(delta, 0.25)
	while left > 0.0:
		var d := minf(left, 1.0 / 120.0)
		left -= d
		_v += ((_goal - _now) * PULL * PULL - _v * 2.0 * DAMP * PULL) * d
		_now += _v * d
	_pop = maxf(_pop - delta * 3.2, 0.0)
	if absf(_goal - _now) < 0.0015 and absf(_v) < 0.02:
		_v = 0.0
		_goal = float(hour)
		_now = _goal
		turning = false
		if _pop <= 0.0:
			set_process(false)
	_apply()


func _apply() -> void:
	_short.rotation.z = fposmod(_now, 12.0) * TAU / 12.0
	_long.rotation.z = fposmod(_now, 1.0) * TAU
	_knob.rotation.x = -_now * TAU / 3.0
	_label.scale = Vector3.ONE * (1.0 + 0.28 * sin(PI * pow(_pop, 1.6)))


## Läuten zur Zeit t (Sekunden), w = 0..1 wie stark. w = 0: Ruhe.
func pose_ring(t: float, w: float) -> void:
	# Klöppel zwischen den Glocken; die Glocke, die er trifft, zuckt weg
	var s := sin(t * TAU * 7.4)
	_hammer.rotation.z = s * 0.62 * w
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		var hit := maxf(s * side, 0.0)
		_bells[i].rotation.z = side * (0.6 + 0.05 * hit * hit * w)
	# kleine Hüpfer, mal auf dem linken, mal auf dem rechten Fuß, unten weich gestaucht
	var hop := absf(sin(t * TAU * 1.7))
	var lean := signf(sin(t * TAU * 1.7))
	_body.position.y = 0.032 * hop * w
	_body.rotation.z = (0.075 * lean * hop + 0.012 * sin(t * TAU * 11.0)) * w
	var sq := (1.0 - hop) * 0.05 * w
	_body.scale = Vector3(1.0 + sq * 0.6, 1.0 - sq, 1.0 + sq * 0.6)


## Weltpunkt in der Mitte des Zifferblatts
func dial() -> Vector3:
	return to_global(Vector3(0, CENTRE, FRONT))
