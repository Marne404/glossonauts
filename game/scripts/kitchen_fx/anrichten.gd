extends RefCounted
## Anrichten (kitchen.gd: _serve): Pfanne oder Blech kippt über dem Rand des Geschirrs, das Essen rutscht über die Kante
## und landet, das leere Gefäß kommt zurück in die Hand, das Essen dampft noch eine Weile.
##
## Läuft auf jedem Gerät für sich ab (Ereignis "serve" → begin(), jedes Bild tick()) und führt solange das Gefäß; leads()
## sagt, dass der Abgleich es in Ruhe lassen soll. Nur der Host ändert den Spielstand: beim Landen ruft er kitchen._served().
## Bis das Essen liegt, ist das echte Gericht (bowl_contents) versteckt; es erscheint genau dort, wo das fliegende ankam.
##
## Gerechnet wird in einer Ebene fast quer zum Blick dessen, der anrichtet: x = nach rechts, y = hoch, Mitte des Geschirrs = 0.
## Gekippt wird nach links und ein wenig zu ihm hin (SKEW), so sieht man in die Pfanne hinein. Andere Figuren haben kurze Arme:
## bei ihnen steht das Gefäß auf ihrer Seite des Geschirrs und kippt von ihnen weg (SKEW_SCOUT). „Kante“ = die linke Kante des Gefäßes, um sie dreht es sich.

const Items := preload("res://scripts/items.gd")
const Shapes := preload("res://scripts/shapes.gd")
const Dish := preload("res://scripts/dish.gd")
const World := preload("res://scripts/world.gd")

## Hinüber zum Tisch (s)
const OVER := 0.34
## So lange dampft es auf dem Tisch
const STEAM := 9.0
const GRAVITY := 9.8
const SKEW := 0.42
const SKEW_SCOUT := -0.85
const NEAR_SCOUT := 0.12
## radius, rim = Gefäß: Halbmesser und Höhe des Rands, floor = Höhe des Bodens; turn = Drehung (Griff) zum Spieler
## edge = Ort der Kante über dem Gericht, tilt = so weit kippt es
## leave = so lange nach dem Leeren wird das Gefäß noch weggeführt, danach holt es die Hand
## half = halbe Breite des Essens, push = rutscht so viel schneller als von selbst, grow/lift = Maße im Gefäß → auf dem Teller
const KINDS := {
	"toast": {"radius": 0.131, "rim": 0.06, "floor": 0.013, "turn": 0.2, "edge": Vector2(0.04, 0.05), "tilt": 1.08, "leave": 0.15,
		"half": 0.08, "push": 1.0, "grow": 1.087, "lift": 0.0043, "hop": 0.55},
	"pizza": {"radius": 0.17, "rim": 0.028, "floor": 0.004, "turn": 0.0, "edge": Vector2(0.0, 0.05), "tilt": 0.66, "leave": 0.15,
		"half": 0.135, "push": 1.5, "grow": 1.0, "lift": 0.002, "hop": 0.0},
	"fries": {"radius": 0.131, "rim": 0.06, "floor": 0.013, "turn": 0.2, "edge": Vector2(0.055, 0.17), "tilt": 1.12, "leave": 0.25},
}
## Pommes: erstes und letztes rutscht über die Kante, Weg in der Pfanne, Flug
const FRIES_FROM := 0.5
const FRIES_TO := 1.02
const FRIES_SLIDE := 0.26
const FRIES_FLY := 0.24
const FRIES_HOP := 0.13

var k: Node3D
## Blickrichtung, aus der angerichtet wurde: so liegt das Gericht dann auch
var yaw := 0.0
var _on := false
var _t := 0.0
var _kind := {}
var _name := ""
var _who := 0
var _uid := 0
var _it := {}
var _step := ""
var _own := true             # ist es die eigene Figur?
var _skew := 0.0
var _turn := 0.0             # Drehung des Gefäßes in der Ebene
var _base := Transform3D()   # Ebene des Kippens: Mitte des Geschirrs am Tisch, x rechts, z zum Spieler
var _floor := 0.0            # Höhe, auf der das Gericht liegt
var _from := Transform3D()
var _food: Node3D
var _slide := 0.0
var _slide_v := 0.0
var _phase := 0              # 0 in der Pfanne, 1 Vorderkante steht auf, 2 liegt
var _p := Vector2.ZERO       # Vorderkante (unten links) des Essens
var _p0 := 0.0
var _angle := 0.0
var _angle_v := 0.0
var _hop := 0.0
var _hop_v := 0.0
var _touch_t := 0.0
var _empty_t := INF          # wann das Gefäß leer war
var _landed_t := INF
var _told := false
## Pommes: je Stäbchen Lage in der Pfanne, Ziel, Startzeit, Startlage im Flug
var _sticks: MultiMeshInstance3D
var _in: Array[Transform3D] = []
var _to: Array[Transform3D] = []
var _go := PackedFloat32Array()
var _air: Array[Transform3D] = []
var _state := PackedByteArray()
var _oil: StandardMaterial3D
var _steam: CPUParticles3D
var _steam_left := 0.0
var _label := 1.0


func active() -> bool:
	return _on


## Führt gerade dieses Ding (dann bewegt es niemand sonst)?
func leads(uid: int) -> bool:
	return _on and uid == _uid


## Bei allen: `who` richtet aus dem Gefäß `uid` an.
func begin(who: int, uid: int) -> void:
	cancel()
	if not k.items.has(uid):
		return
	_it = k.items[uid]
	_uid = uid
	_who = who
	_name = "pizza" if _it["id"] == "tapsi" else ("fries" if _it["in"].has("patata") else "toast")
	_kind = KINDS[_name]
	_step = str(k.Ing.find_step(k.recipe(), "serve", "", _it["id"]))
	var node: Node3D = _it["node"]
	_it["busy"] = true
	_from = node.global_transform.orthonormalized()
	_own = who == k.my_id or not k.peers.has(who)
	_skew = SKEW if _own else SKEW_SCOUT
	_turn = float(_kind["turn"]) if _own else 0.1 - SKEW_SCOUT
	var centre := Vector3(World.BOWL_POS.x, 0.0, World.BOWL_POS.z)
	var to: Vector3 = (k._player_pos(who) - centre) * Vector3(1, 0, 1)
	yaw = atan2(to.x, to.z) if to.length() > 0.05 else 0.0
	_base = Transform3D(Basis(Vector3.UP, yaw + _skew), centre)
	k.bowl_contents.rotation.y = yaw
	k.bowl_contents.visible = false
	_floor = k.bowl_contents.position.y
	_t = 0.0
	_slide = 0.0
	_slide_v = 0.0
	_phase = 0
	_hop = 0.0
	_hop_v = 0.0
	_empty_t = INF
	_landed_t = INF
	_told = false
	_oil = null
	_on = true
	var inside: Node3D = (_it["visual"] as Node3D).get_node_or_null("inside")
	if _it["id"] == "tigani":
		k.herd.let_go()
	if _name == "fries":
		_fill_sticks(inside)
	elif inside != null:
		_food = inside
		inside.get_parent().remove_child(inside)
		k.add_child(inside)
	_keep_rest()
	_move_vessel()
	_move_food(0.0)


## Abbrechen (anderes Rezept, von vorn, Ding weg): alles sofort aufräumen, das Gefäß kehrt in die Hand zurück.
func cancel() -> void:
	_steam_left = 0.0
	if _steam != null:
		_steam.emitting = false
	if not _on:
		return
	_end()
	if k.items.has(_uid) and k.online_role != "client":
		_release()
	_it = {}
	yaw = 0.0
	k.bowl_contents.rotation.y = 0.0


func tick(delta: float) -> void:
	_fade_label(delta)
	if _steam_left > 0.0:
		_steam_left -= delta
		if _steam_left <= 0.0 or (not _on and k.done.is_empty()):
			_steam_left = 0.0
			_steam.emitting = false
	if not _on:
		return
	if not k.items.has(_uid) or not is_instance_valid(_it["node"]):
		cancel()
		return
	# in kleinen Schritten, damit es bei jeder Bildrate gleich abläuft
	var left := minf(delta, 0.1)
	while left > 0.0:
		var d := minf(left, 1.0 / 90.0)
		left -= d
		_t += d
		if _name != "fries":
			_step_food(d)
	_keep_rest()
	if _it["busy"]:
		_move_vessel()
	_move_food(delta)
	if _landed_t < INF and not _told:
		_told = true
		if k.online_role != "client":
			k._served(_who, _uid)
	if _empty_t < INF and _t > _empty_t + float(_kind["leave"]) and _it["busy"] and k.online_role != "client":
		_release()
	# Das echte Gericht übernimmt, sobald alles liegt (bei Mitspielenden: sobald der Host es gemeldet hat)
	if _landed_t < INF and _t > _landed_t + 0.45 and (k.steps.has(_step) or _t > _landed_t + 2.5) and not _it["busy"]:
		_end()


func _release() -> void:
	# zurück in die Hand (holding.gd holt es weich); ist der Spieler inzwischen weg, bleibt das Gefäß auf dem Tisch
	_it["busy"] = false
	if _it["holder"] == 0:
		k._settle(_uid, (_it["node"] as Node3D).global_position)


func _end() -> void:
	_on = false
	if is_instance_valid(_food):
		_food.queue_free()
	_food = null
	if _sticks != null:
		_sticks.visible = false
	k.bowl_contents.visible = true


# ---------------------------------------------------------------- Gefäß

## Lage des Gefäßes zur Zeit _t in der Ebene: [Kante, Kippwinkel]
func _pose() -> Array:
	var edge: Vector2 = _kind["edge"] + Vector2(0, _floor)
	if not _own:
		edge.x += NEAR_SCOUT
	var full: float = _kind["tilt"]
	var tilt := 0.0
	if _name == "fries":
		# erst langsam, damit eins nach dem anderen rutscht, am Ende zweimal nachrütteln
		tilt = full * (0.62 * smoothstep(OVER * 0.7, FRIES_FROM + 0.06, _t) + 0.38 * smoothstep(FRIES_FROM + 0.05, FRIES_TO, _t))
		var shake := sin(clampf((_t - FRIES_TO + 0.2) / 0.24, 0.0, 1.0) * TAU * 2.0)
		tilt += shake * 0.07
		edge.y += absf(shake) * 0.012
	else:
		tilt = full * smoothstep(OVER * 0.75, OVER + 0.24, _t)
	# Schwung holen: auf dem Weg neigt es sich ein wenig zurück
	tilt -= 0.1 * sin(clampf(_t / (OVER * 0.95), 0.0, 1.0) * PI)
	if _phase >= 1 or _empty_t < INF:
		# leer: nach rechts oben wegziehen
		var w := smoothstep(0.0, 0.34, _t - (_touch_t if _name != "fries" else _empty_t))
		edge += Vector2(0.24, 0.11) * w if _name != "fries" else Vector2(0.1, 0.07) * w
		tilt = lerpf(tilt, 0.12, w)
	return [edge, tilt]


func _vessel_xf(edge: Vector2, tilt: float) -> Transform3D:
	var c := cos(tilt)
	var s := sin(tilt)
	var r: float = _kind["radius"]
	var h: float = _kind["rim"]
	# Boden-Mitte so, dass die Kante (−radius, rim) an ihrem Ort bleibt
	var at := edge - Vector2(-r * c - h * s, -r * s + h * c)
	return _base * Transform3D(Basis(Vector3.BACK, tilt) * Basis(Vector3.UP, _turn), Vector3(at.x, at.y, 0.0))


func _move_vessel() -> void:
	var p := _pose()
	var goal := _vessel_xf(p[0], p[1])
	var w := smoothstep(0.0, 1.0, _t / OVER)
	var at := _from.origin.lerp(goal.origin, w) + Vector3(0, sin(w * PI) * 0.07, 0)
	(_it["node"] as Node3D).global_transform = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), w)), at)
	if not _own:
		# ganz hinten am Griff bzw. vorn am Rand, so weit reicht der Arm
		var pan := _name != "pizza"
		k.holding.guide(_who, _it["node"], 0.12, {"at": Vector3(0, 0.066, 0.27) if pan else Vector3(0.1, 0.02, 0.135)})
		if not pan:
			k.holding.guide(_who, _it["node"], 0.12, {"hand": 0, "at": Vector3(-0.1, 0.02, 0.135)})
	elif _name == "pizza":
		# links unter der Kante rutscht die Pizza hinaus: diese Hand fasst solange vorn an
		k.holding.guide(_who, _it["node"], 0.12, {"hand": 0, "at": Vector3(0.0, 0.02, 0.168)})


## Was im Gefäß bleibt: ein Hauch Öl und ein paar Krümel (verschwindet, sobald es neu gefüllt wird)
func _keep_rest() -> void:
	var visual: Node3D = _it["visual"]
	if _name == "fries" and _oil != null:
		# mit den Pommes läuft auch das meiste Öl ab
		_oil.albedo_color.a = lerpf(Dish.OIL.a, 0.17, smoothstep(FRIES_FROM, FRIES_TO, _t))
	if not is_instance_valid(visual) or visual.has_node("rest"):
		return
	var rest := Node3D.new()
	rest.name = "rest"
	visual.add_child(rest)
	var y: float = _kind["floor"]
	match _name:
		"fries":
			var oil := Items.disc(rest, 0.096, 0.004, Vector3(0, y + 0.003, 0), Color(Dish.OIL, _oil.albedo_color.a if _oil != null else Dish.OIL.a))
			oil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			Items.gloss(oil, 0.05)
			_oil = oil.material_override
			Items.specks(rest, 4, 0.075, y + 0.005, Shapes.FRIED.darkened(0.25), Vector3(0.008, 0.004, 0.005), 21)
		"toast":
			Items.specks(rest, 9, 0.08, y + 0.003, Shapes.CRUST, Vector3(0.0055, 0.003, 0.0045), 22)
		"pizza":
			Items.specks(rest, 9, 0.12, y + 0.005, Shapes.CRUST, Vector3(0.007, 0.003, 0.005), 23)


# ---------------------------------------------------------------- Toast und Pizza: rutschen als Ganzes

## Das Essen von der Seite gesehen ist ein Strich: im Gefäß liegt sein hinteres Ende auf dem Boden, vorn schiebt es sich
## über den Rand; dann steht die Vorderkante auf dem Teller, hinten trägt es noch der Rand, bis der weggezogen ist.
func _step_food(d: float) -> void:
	var p := _pose()
	var edge: Vector2 = p[0]
	var tilt: float = p[1]
	var half: float = _kind["half"]
	var wide := half * 2.0
	match _phase:
		0:
			if _t < OVER * 0.9:
				return
			_slide_v = maxf(_slide_v + GRAVITY * (sin(tilt) - 0.32 * cos(tilt)) * float(_kind["push"]) * d, 0.0)
			_slide += _slide_v * d
			var line := _line(edge, tilt)
			_angle = line[1]
			_p = line[0]
			if _p.y <= _floor:
				_phase = 1
				_touch_t = _t
				_p.y = _floor
				_p0 = _p.x
				_angle_v = 0.0
				k.sfx.play("put", _world(_p), 0.06, -9.0)
		1:
			# die Vorderkante schiebt sich bis an ihren Platz
			var u := clampf((_t - _touch_t) / 0.2, 0.0, 1.0)
			_p.x = lerpf(_p0, -half, 1.0 - (1.0 - u) * (1.0 - u))
			_angle_v += 1.5 * GRAVITY * cos(_angle) / wide * d
			var held := atan2(edge.y - _floor, maxf(edge.x - _p.x, 0.001))
			var under := (edge - _p).length() < wide and edge.x > _p.x
			var fall := _angle - _angle_v * d
			if under and held > fall:
				# liegt noch auf dem Rand auf
				fall = minf(held, _angle)
				_angle_v = minf(_angle_v, 1.5)
			_angle = fall
			if _angle <= 0.0:
				_angle = 0.0
				_phase = 2
				_landed_t = _t
				_empty_t = _t - 0.12
				_hop_v = _kind["hop"]
				_angle_v = -1.9 if float(_kind["hop"]) > 0.0 else 0.0
				k.sfx.play("put", _world(Vector2(0, _floor)), 0.06, -1.0)
				if _name == "toast":
					k._bits(_world(Vector2(0.03, _floor + 0.02)), Shapes.CRUST, 6, 0.7)
				_start_steam()
		2:
			var u := clampf((_t - _touch_t) / 0.2, 0.0, 1.0)
			_p.x = lerpf(_p0, -half, 1.0 - (1.0 - u) * (1.0 - u))
			# kleiner Hüpfer, dabei klappt das hintere Ende noch einmal nach
			_hop_v -= GRAVITY * d
			_hop += _hop_v * d
			if _hop <= 0.0:
				_hop = 0.0
				_hop_v = -_hop_v * 0.35 if _hop_v < -0.25 else 0.0
			_angle_v += 40.0 * d
			_angle -= _angle_v * d
			if _angle <= 0.0:
				_angle = 0.0
				_angle_v = -_angle_v * 0.35 if _angle_v > 0.7 else 0.0


## Im Gefäß, um _slide nach links gerutscht: [Vorderkante, Winkel]
func _line(edge: Vector2, tilt: float) -> Array:
	var half: float = _kind["half"]
	var r: float = _kind["radius"]
	var y: float = _kind["floor"]
	var back := half - _slide
	# über den Rand: die Schräge der Wand hebt die Vorderkante an
	var lead := -half - _slide
	var up := smoothstep(-r + 0.045, -r, lead)
	var over := atan2(float(_kind["rim"]) - y, maxf(back + r, 0.02)) * up
	var axis := Vector2(cos(tilt), sin(tilt))
	var normal := Vector2(-axis.y, axis.x)
	var centre := edge + axis * r - normal * float(_kind["rim"])
	var a := tilt - over
	var tail := centre + axis * back + normal * y
	return [tail - Vector2(cos(a), sin(a)) * half * 2.0, a]


func _world(p: Vector2) -> Vector3:
	return _base * Vector3(p.x, p.y, 0.0)


func _move_food(delta: float) -> void:
	if _name == "fries":
		_move_sticks()
		return
	if not is_instance_valid(_food):
		return
	var half: float = _kind["half"]
	if _phase == 0 and _slide <= 0.0:
		# liegt noch fest im Gefäß
		_food.global_transform = (_it["visual"] as Node3D).global_transform * Transform3D(Basis(), Vector3(0, _kind["floor"], 0))
		_angle = 0.0
		return
	var done := clampf(_slide / (half * 1.2), 0.0, 1.0) if _phase == 0 else 1.0
	var size := lerpf(1.0, _kind["grow"], done)
	var b := Basis(Vector3.BACK, _angle) * Basis(Vector3.UP, lerpf(_turn, -_skew, smoothstep(0.0, 1.0, done)))
	var mid := _p + Vector2(cos(_angle), sin(_angle)) * half + Vector2(-sin(_angle), cos(_angle)) * float(_kind["lift"]) * done
	# beim Aufkommen gibt es kurz nach
	var soft := 1.0
	if _phase == 2:
		var s := _t - _landed_t
		soft = 1.0 - 0.22 * exp(-s * 11.0) * cos(s * 34.0)
	_food.global_transform = _base * Transform3D(b.scaled_local(Vector3(size, size * soft, size)), Vector3(mid.x, mid.y + _hop, 0.0))
	if _steam_left > 0.0:
		_steam.global_position = _food.global_position + Vector3(0, 0.03, 0)


# ---------------------------------------------------------------- Pommes: purzeln eins nach dem anderen

## Aus dem Haufen in der Pfanne werden einzelne Stäbchen (alle in einem MultiMesh, einmal angelegt).
func _fill_sticks(inside: Node3D) -> void:
	if inside != null:
		inside.get_parent().remove_child(inside)
		inside.queue_free()
	var n := Dish.FRIES
	if _sticks == null:
		var b := Shapes.Build.new()
		b.stick(Vector3.ONE, Transform3D(), Shapes.FRIED, Dish.FRIED_TIP)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = b.done()
		mm.instance_count = n
		_sticks = MultiMeshInstance3D.new()
		_sticks.multimesh = mm
		_sticks.material_override = Shapes.material()
		# die Stäbchen wandern weit: immer zeichnen
		_sticks.custom_aabb = AABB(Vector3(-4, 0, -4), Vector3(8, 3, 8))
		k.add_child(_sticks)
		_in.resize(n)
		_to.resize(n)
		_air.resize(n)
		_go.resize(n)
		_state.resize(n)
		for i in n:
			var c := Dish.fry_colour(i, false)
			var f := Shapes.FRIED
			mm.set_instance_color(i, Color(c.r / f.r, c.g / f.g, c.b / f.b))
	_sticks.visible = true
	# Wer nah an der Kante und oben liegt, rutscht zuerst – und kommt im Geschirr zuunterst
	var order := range(n)
	var turn := Basis(Vector3.UP, _turn)
	var near := PackedFloat32Array()
	for i in n:
		var at: Vector3 = turn * Dish.fry_at(i).origin
		near.append(at.x - at.y * 1.6)
	order.sort_custom(func(a, b): return near[a] < near[b])
	var bowl := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * Dish.FILL), k.bowl_contents.position)
	var pan := Transform3D(Basis.from_scale(Dish.PAN_HEAP), Vector3(0, _kind["floor"], 0))
	for i in n:
		_in[i] = pan * Dish.fry_at(order[i])
		_to[i] = bowl * Dish.fry_at(i)
		var u := float(i) / (n - 1)
		_go[i] = lerpf(FRIES_FROM, FRIES_TO, pow(u, 0.85)) + 0.03 * sin(i * 2.7)
		_state[i] = 0


func _move_sticks() -> void:
	var mm := _sticks.multimesh
	var vessel: Transform3D = (_it["visual"] as Node3D).global_transform
	var tilt: float = _pose()[1]
	var turn := Basis(Vector3.UP, -_turn)
	var flat := Basis(Vector3.UP, _turn)
	var r: float = _kind["radius"]
	# der ganze Haufen sackt beim Kippen schon etwas zur Kante
	var sag := 0.022 * smoothstep(0.25, 0.9, tilt)
	var last := 0
	for i in _in.size():
		if _state[i] == 2:
			last += 1
			continue
		var t := _t - _go[i]
		if t < 0.0:
			var a: Transform3D = _in[i]
			var at := flat * a.origin
			at.x -= sag * clampf((at.x + r) / r, 0.0, 1.0)
			var u := clampf(t / FRIES_SLIDE + 1.0, 0.0, 1.0)
			if u > 0.0:
				# bis über die Kante; dabei rückt es zur Mitte
				var e := u * u
				at = at.lerp(Vector3(-r - 0.004, float(_kind["rim"]) + 0.008, at.z * 0.55), e)
				at.y += sin(u * PI) * 0.006
				a.basis = Basis(Vector3.UP, sin(i * 4.1) * 0.7 * e) * a.basis
			a.origin = turn * at
			_air[i] = vessel * a
			mm.set_instance_transform(i, _air[i])
			continue
		if _state[i] == 0:
			_state[i] = 1
			if i % 9 == 4:
				k.sfx.play("plop", _to[i].origin, 0.25, -5.0)
		var to: Transform3D = _to[i]
		if t >= FRIES_FLY + FRIES_HOP:
			_state[i] = 2
			mm.set_instance_transform(i, to)
			continue
		var from: Transform3D = _air[i]
		var u := minf(t / FRIES_FLY, 1.0)
		var at := from.origin.lerp(to.origin, u)
		# Wurfbahn: erst fast waagrecht über die Kante, dann immer schneller
		at.y = lerpf(from.origin.y, to.origin.y, u * u) + 0.02 * sin(u * PI)
		var qa := from.basis.get_rotation_quaternion()
		var qb := to.basis.get_rotation_quaternion()
		var q := Quaternion(_base.basis.z, (1.0 - u) * u * 2.6 * (1.0 + 0.6 * sin(i * 1.3))) * qa.slerp(qb, u)
		if t > FRIES_FLY:
			# kleiner Hüpfer beim Auftreffen
			var h := (t - FRIES_FLY) / FRIES_HOP
			at.y += 4.0 * h * (1.0 - h) * (0.007 + 0.006 * absf(sin(i * 2.2)))
			q = Quaternion(_base.basis.x, 0.3 * sin(h * PI) * sin(i * 3.3)) * qb
		mm.set_instance_transform(i, Transform3D(Basis(q).scaled_local(from.basis.get_scale().lerp(to.basis.get_scale(), u)), at))
	if last > 12 and _steam_left <= 0.0:
		_start_steam()
	# gezählt ist es, sobald der größte Teil in der Schüssel liegt; der Rest purzelt hinterher
	if last > _in.size() * 0.45 and _landed_t == INF:
		_landed_t = _t
	if _t > FRIES_TO + 0.06 and _empty_t == INF:
		_empty_t = _t
	if _landed_t < INF and last < _in.size():
		_landed_t = _t if _told else _landed_t


# ---------------------------------------------------------------- Dampf und Schild

func _start_steam() -> void:
	if _steam == null:
		_steam = CPUParticles3D.new()
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 1))
		grad.set_color(1, Color(1, 1, 1, 0))
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.width = 64
		tex.height = 64
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		mat.vertex_color_use_as_albedo = true
		var quad := QuadMesh.new()
		quad.size = Vector2(0.12, 0.17)
		quad.material = mat
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.45))
		grow.add_point(Vector2(1, 1.5))
		grow.max_value = 1.5
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 0))
		fade.set_color(1, Color(1, 1, 1, 0))
		fade.add_point(0.25, Color(1, 1, 1, 0.5))
		fade.add_point(0.6, Color(1, 1, 1, 0.28))
		_steam.mesh = quad
		_steam.scale_amount_curve = grow
		_steam.color_ramp = fade
		_steam.amount = 9
		_steam.lifetime = 1.9
		_steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_steam.emission_sphere_radius = 0.08
		_steam.direction = Vector3.UP
		_steam.spread = 20.0
		_steam.initial_velocity_min = 0.09
		_steam.initial_velocity_max = 0.17
		_steam.gravity = Vector3(0.01, 0.05, 0)
		_steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_steam.emitting = false
		k.add_child(_steam)
	_steam.global_position = Vector3(_base.origin.x, _floor + (0.07 if _name == "fries" else 0.03), _base.origin.z)
	_steam.emitting = true
	_steam_left = STEAM


## Das Schild „το μπολ / το πιάτο“ steht genau im Weg: solange blendet es aus.
func _fade_label(delta: float) -> void:
	var goal := 0.0 if _on else 1.0
	if _label == goal:
		return
	_label = move_toward(_label, goal, delta * 5.0)
	var l: Label3D = k.world.dish_label
	l.modulate.a = _label
	l.outline_modulate.a = _label
