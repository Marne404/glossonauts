extends "res://scripts/missions/mission_fx.gd"
## Θέλω να στρώσω το κρεβάτι. Das Bett ist zerwühlt (gestreifte Matratze, verrutschtes Laken, Ελένης Kissen ist hinter das Bett gefallen).
## Decke: fliegt zusammengelegt über das Bett, entfaltet sich, bläht sich auf und sinkt herab; Ελένη zieht an der Kante, schlägt den Rand
## um und streicht die Falten glatt. Kissen: plumpst hin, wird platt und federt zurück; Ελένη hebt ihr eigenes auf und wirft es daneben.
## Beides geht in jeder Reihenfolge und auch gleichzeitig (zwei Uhren: _cover_t und _pillow_t/_hers_t).
##
## Das Tuch rechnet shaders/bedding.gdshader; hier laufen nur die Uhren und die Hände. Alle Maße „im Bett“ sind Modellmaße (siehe _bed_xf):
## Matratze ±1.5, oben 0.5, Kopfende −z; Ελένη steht bei +x.

const COVER := "kouverta_y"
const PILLOW := "maxilari_y"
const BK := 2.5 / 3.1
## So lange dauert die Decke vom Entfalten bis glatt, danach liegt wieder das Modell da
const COVER_TIME := 2.45
## Bis dahin hat Ελένη mit der Decke zu tun
const COVER_HANDS := 2.3
const HOVER := Vector3(0, 1.35, 0.6)
## Kissen im Modell: Mitte der Unterseite (0 = das eigene, 1 = ihres)
const REST := [Vector3(-0.675, 0.496, -0.7), Vector3(0.675, 0.496, -0.7)]
## ihr Kissen, bevor das Bett gemacht ist: hochkant hinter dem Bett (Mitte)
const FALLEN := Vector3(1.59, 0.375, -0.9)
const TOSS := 0.62          # hebt es auf …
const FLY := 0.36           # … und wirft es
const HERS_TIME := 1.85

var _bed_xf := Node3D.new()
var _cover: Array = []
var _pillows: Array = []
var _matt: MeshInstance3D
var _matt_look: Material
var _sheet: MeshInstance3D
var _sheet_mat: ShaderMaterial
var _cloth: MeshInstance3D
var _cloth_mat: ShaderMaterial
var _pack: Node3D
var _pack_h := 0.1
var _feather: ArrayMesh

var _has_cover := false
var _has_pillow := false
var _cover_t := -1.0         # Zeit seit dem Entfalten
var _pillow_t := -1.0        # … seit das Kissen ankam
var _hers_t := -1.0          # … seit sie nach ihrem greift
var _hers_wait := 0.0
var _from := Transform3D()   # wo das Kissen beim Ankommen war
var _mess := Vector2.ONE
var _flying := {}            # Ding -> Zeit, seit es fliegt
var _said := {}              # einmalige Klänge und Gesten je Ablauf
var _hand_w := [0.0, 0.0]
var _hand_p := [Vector3.ZERO, Vector3.ZERO]
var _proud_t := -1.0
var _idle_t := 0.0
var _hop_t := -1.0
var _asleep := -1.0          # sie liegt noch im Bett (Νυστάζω! war dran): erst wenn sie aufsteht, wird es zerwühlt


# ---------------------------------------------------------------- Anfang und Ende

func begin() -> void:
	# die Teile des Betts übernehmen: show_state() schaltet sie sonst mitten in der Animation ein
	_cover = room._parts["cover"]
	_pillows = room._parts["pillows"]
	room._parts["cover"] = []
	room._parts["pillows"] = []
	var bed := (_pillows[0] as Node3D).get_parent() as Node3D
	_bed_xf.transform = bed.transform
	add_child(_bed_xf)
	# links im Bild (+x) ihres, rechts das eigene
	if (_pillows[0] as MeshInstance3D).get_aabb().get_center().x > 0.0:
		_pillows = [_pillows[1], _pillows[0]]
	for c in bed.get_children():
		if c is MeshInstance3D and (c as Node3D).scale.x < 0.99:
			_matt = c
	var base := (_cover[0] as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
	var shader: Shader = preload("res://shaders/bedding.gdshader")
	var looks: Array = []
	for i in 3:
		var s := ShaderMaterial.new()
		s.shader = shader
		s.set_shader_parameter("mode", i)
		s.set_shader_parameter("palette", base.albedo_texture)
		looks.append(s)
	_cloth_mat = looks[0]
	_sheet_mat = looks[1]
	if _matt != null:
		_matt_look = _matt.material_override
		_matt.material_override = looks[2]
	_sheet = _cloth_node(_steps([[-1.9, -1.55, 5], [-1.55, -1.42, 4], [-1.42, 1.42, 38], [1.42, 1.55, 4], [1.55, 1.9, 5]]),
		_steps([[-1.6, -1.25, 4], [-1.25, -1.1, 4], [-1.1, 1.4, 34], [1.4, 1.55, 4], [1.55, 1.9, 5]]), false, _sheet_mat)
	_cloth = _cloth_node(_steps([[-1.9, -1.55, 5], [-1.55, -1.42, 5], [-1.42, 1.42, 30], [1.42, 1.55, 5], [1.55, 1.9, 5]]),
		_steps([[-0.5, -0.4, 5], [-0.4, -0.1, 5], [-0.1, 0.0, 5], [0.0, 1.72, 22], [1.72, 1.86, 5], [1.86, 2.2, 5]]), true, _cloth_mat)
	_cloth.visible = false
	_pack = Items.visual(COVER, false)
	_pack.visible = false
	add_child(_pack)
	_feather = _feather_mesh()
	var v := int(room.shown.get("bed", 0))
	_has_cover = v & 1 != 0
	_has_pillow = v & 2 != 0
	if _has_pillow:
		_said["hers"] = true   # dazugekommen: ihres liegt auch schon
	_mess = Vector2(0.0 if _has_cover else 1.0, 0.0 if _has_cover or _has_pillow else 1.0)
	if v == 0 and posture() != "stand":
		_asleep = 0.0
		_mess = Vector2.ZERO
	_place()


func end() -> void:
	for id in [COVER, PILLOW]:
		house.fx_hides.erase(id)
	if _matt != null:
		_matt.material_override = _matt_look
	for p in _pillows:
		(p as Node3D).transform = Transform3D()
	room._parts["cover"] = _cover
	room._parts["pillows"] = _pillows
	var v := int(room.shown.get("bed", 0))
	for m in _cover:
		(m as Node3D).visible = v & 1 != 0
	for m in _pillows:
		(m as Node3D).visible = v & 2 != 0


## Stand zeigen, wenn gerade nichts läuft
func _place() -> void:
	for m in _cover:
		(m as Node3D).visible = _has_cover and _cover_t < 0.0
	_sheet.visible = not _has_cover or _cover_t >= 0.0
	_sheet_mat.set_shader_parameter("mess", _mess)
	(_pillows[0] as Node3D).visible = _has_pillow
	(_pillows[1] as Node3D).visible = true
	for i in 2:
		(_pillows[i] as Node3D).transform = Transform3D()
	if not _has_pillow:
		_put_pillow(1, _fallen())


func step_done(_i: int, _who: int, item: String) -> void:
	var seen: bool = (room as Node3D).visible
	match item:
		COVER:
			if _has_cover:
				return
			_has_cover = true
			_land(COVER)
			if seen:
				_cover_t = 0.0
				_cloth_mat.set_shader_parameter("t", 0.0)
				_cloth.visible = true
				k.sfx.play("throw", _w(HOVER), 0.06, 3.0)
			else:
				_mess = Vector2.ZERO
				_place()
		PILLOW:
			if _has_pillow:
				return
			_has_pillow = true
			if seen:
				_from = _pillow_xf(0)
				if not _flying.has(PILLOW):
					_from = Transform3D(Basis(), REST[0] + Vector3(0, 0.7, 0))
				_pillow_t = 0.0
				(_pillows[0] as Node3D).visible = true
			else:
				_mess.y = 0.0
				_said["hers"] = true
				_place()
			_land(PILLOW)


## Gefeiert wird, wenn sie fertig gestrichen und geklopft hat und selbst jubelt
func party_delay() -> float:
	return 0.15 - _proud_t


func finish() -> void:
	_proud_t = 0.0 if (room as Node3D).visible else 99.0


# ---------------------------------------------------------------- jedes Bild

func tick(delta: float) -> void:
	_watch_flights(delta)
	_run_cover(delta)
	_run_pillows(delta)
	_get_out(delta)
	_run_mess(delta)
	_mood(delta)


## Fliegt gerade eins der beiden Dinge auf das Bett zu? Dann zeigen wir es selbst: höher, und das Kissen gleich zum Kopfende.
func _watch_flights(delta: float) -> void:
	for id in [COVER, PILLOW]:
		var node: Node3D = null
		if not (_has_cover if id == COVER else _has_pillow):
			for uid in k.items:
				var it: Dictionary = k.items[uid]
				if it["id"] == id and it["busy"] and int(it["holder"]) == 0:
					node = it["node"]
		if node == null:
			if _flying.has(id):
				# doch nicht (von vorn, oder es liegt woanders)
				_land(id)
				if id == PILLOW and not _has_pillow:
					(_pillows[0] as Node3D).visible = false
			continue
		_flying[id] = float(_flying.get(id, 0.0)) + delta
		house.fx_hides[id] = true
		var p := _bed_xf.to_local(node.global_position)
		var centre := _bed_xf.to_local((room.things["bed"] as Node3D).global_position)
		var near := 1.0 - smoothstep(0.0, 2.0, Vector2(p.x - centre.x, p.z - centre.z).length())
		var goal: Vector3 = HOVER if id == COVER else REST[0] + Vector3(0, 0.62 + _over(), 0)
		p += (goal - centre) * near
		if id == COVER:
			_pack.visible = true
			_pack.global_transform = Transform3D(_bed_xf.global_basis.orthonormalized() * Basis.from_euler(Vector3(0.35 * sin(near * PI), lerpf(0.5, 0.0, near), 0.0)), _bed_xf.to_global(p))
		else:
			(_pillows[0] as Node3D).visible = true
			var b := Basis.from_euler(Vector3(-0.5 * sin(near * PI), lerpf(0.4, 0.0, near), 0.25 * sin(near * PI))).scaled_local(Vector3.ONE * lerpf(0.42, 1.0, near))
			_put_pillow(0, Transform3D(b, p))


## Sinkt gerade die Decke, fliegt das Kissen über sie hinweg statt hindurch
func _over() -> float:
	return bell(_cover_t + 0.3, 1.5, 0.3) * 0.75 if _cover_t >= 0.0 else 0.0


func _land(id: String) -> void:
	_flying.erase(id)
	house.fx_hides.erase(id)
	if id == COVER:
		_pack.visible = false


func _run_cover(delta: float) -> void:
	if _cover_t < 0.0:
		return
	_cover_t += delta
	_cloth_mat.set_shader_parameter("t", _cover_t)
	_cloth_mat.set_shader_parameter("tug", bell(_cover_t - 0.95, 0.5, 0.2) * _hand_w[0])
	if _once("cover_down", _cover_t > 0.8):
		k.sfx.play("put", _w(Vector3(0, 0.5, 0.6)), 0.08, -3.0)
	if _once("cover_flap", _cover_t > 1.4):
		k.sfx.play("throw", _w(Vector3(0, 0.6, -0.2)), 0.1, -5.0)
	if _cover_t > COVER_TIME:
		_cover_t = -1.0
		_cloth.visible = false
		_mess = Vector2.ZERO
		for m in _cover:
			(m as Node3D).visible = true
		_sheet.visible = false


func _run_pillows(delta: float) -> void:
	if _pillow_t >= 0.0:
		_pillow_t += delta
		_drop(0, _pillow_t, clampf(0.32 * sqrt(maxf(_from.origin.y - REST[0].y, 0.0)), 0.16, 0.36), _from)
		if _pillow_t > 1.5:
			_pillow_t = -1.0
			_put_pillow(0, Transform3D(Basis(), REST[0]))
	# ihres: sobald sie die Hände frei hat und am Bett steht (kommt sie nicht, hüpft es von selbst)
	if _has_pillow and _hers_t < 0.0 and not _said.has("hers"):
		_hers_wait += delta
		if _hers_wait > 0.25 and (_cover_t < 0.0 or _cover_t > COVER_HANDS) and (settled() or _hers_wait > 2.6):
			_said["hers"] = true
			_hers_t = 0.0
	if _hers_t >= 0.0:
		_hers_t += delta
		if _hers_t < TOSS:
			_put_pillow(1, _carried(_hers_t))
		else:
			_drop(1, _hers_t - TOSS, FLY, _carried(TOSS))
		if _hers_t > HERS_TIME:
			_hers_t = -1.0
			_put_pillow(1, Transform3D(Basis(), REST[1]))
	if _hop_t >= 0.0:
		_hop_t += delta
		for i in 2:
			var x := _hop_t - i * 0.12
			if x > 0.0:
				_put_pillow(i, Transform3D(_squash(0.86 + 0.14 * cos(x * 16.0) * exp(-3.5 * x) + 0.14 * (1.0 - exp(-3.5 * x))), REST[i]))
		if _hop_t > 1.5:
			_hop_t = -1.0
			for i in 2:
				_put_pillow(i, Transform3D(Basis(), REST[i]))


## Kissen i fällt in `fly` Sekunden an seinen Platz, wird platt und federt zurück
func _drop(i: int, x: float, fly: float, from: Transform3D) -> void:
	var rest: Vector3 = REST[i]
	if x < fly:
		var u := x / fly
		var p := from.origin.lerp(rest, u)
		p.y = lerpf(from.origin.y, rest.y, u * u) + (0.45 * sin(u * PI) if i == 1 else 0.0)
		var q := from.basis.get_rotation_quaternion().slerp(Quaternion.IDENTITY, smoothstep(0.0, 1.0, u))
		_put_pillow(i, Transform3D(Basis(q).scaled_local(from.basis.get_scale().lerp(Vector3.ONE, u) * Vector3(0.97, 1.08, 0.97)), p))
		return
	var s := x - fly
	_put_pillow(i, Transform3D(_squash(1.0 - 0.52 * exp(-5.5 * s) * cos(15.0 * s) * smoothstep(-0.03, 0.03, s)), rest))
	if _once("plop%d" % i, true):
		k.sfx.play("plop", _w(rest), 0.08, 5.0)
		k.sfx.play("put", _w(rest), 0.1, -7.0)
		_feathers(rest + Vector3(0, 0.2, 0.1), 7 if i == 0 else 5)


static func _squash(y: float) -> Basis:
	var w := 1.0 + (1.0 - y) * 0.32
	return Basis.from_scale(Vector3(w, y, w))


## Sie steht aus dem Bett auf: das Kissen unter ihrem Kopf verschwindet erst, wenn er oben ist, das Laken zerknautscht hinter ihr
func _get_out(delta: float) -> void:
	if _asleep < 0.0:
		return
	if _has_cover or _has_pillow or _flying.has(PILLOW):
		_asleep = -1.0
		return
	if posture() != "lie" or moving() == "sit_up" and npc["motion"].move_t > 0.5:
		_asleep += delta
	var u := smoothstep(0.0, 0.3, _asleep)
	(_pillows[0] as Node3D).visible = u < 0.98
	_put_pillow(0, Transform3D(Basis.from_scale(Vector3.ONE * maxf(1.0 - u, 0.02)), REST[0]))
	if posture() == "stand":
		_mess = _mess.move_toward(Vector2.ONE, delta * 2.2)
		_sheet_mat.set_shader_parameter("mess", _mess)
		if _mess == Vector2.ONE:
			_asleep = -1.0


## Das Laken: wird unter der sinkenden Decke glatt; ein Kissen allein ordnet nur das Kopfende
func _run_mess(delta: float) -> void:
	var goal := _mess
	if _has_cover and _cover_t > 0.35:
		goal = Vector2.ZERO
	elif _has_pillow:
		goal.y = 0.0
	if goal == _mess:
		return
	_mess = Vector2(move_toward(_mess.x, goal.x, delta * 2.6), move_toward(_mess.y, goal.y, delta * 6.0))
	_sheet_mat.set_shader_parameter("mess", _mess)


# ---------------------------------------------------------------- die Figur

## Gesicht, Blick, Gesten
func _mood(delta: float) -> void:
	var busy := _cover_t >= 0.0 and _cover_t < COVER_HANDS or _hers_t >= 0.0 or not _flying.is_empty() or _pillow_t >= 0.0 and _pillow_t < 0.6
	quiet(busy or _proud_t >= 0.0)
	if busy:
		var at := Vector3(0, 0.5, 0.4)
		if _hers_t >= 0.0:
			at = _pillow_xf(1).origin
		elif _cover_t >= 0.0:
			at = Vector3(0.2, lerpf(1.6, 0.5, smoothstep(0.4, 1.0, _cover_t)), lerpf(0.5, -0.1, smoothstep(1.0, 1.3, _cover_t)))
		elif _pillow_t >= 0.0:
			at = REST[0]
		elif _flying.has(PILLOW):
			at = _pillow_xf(0).origin
		elif _pack.visible:
			at = _bed_xf.to_local(_pack.global_position)
		look_to(_w(at), 0.25)
		scout.stop_emote()
		if _cover_t >= 0.0 and _cover_t < 0.9 or not _flying.is_empty():
			face_for({"eyes": "wide", "mouth": "open", "open": 0.6, "brow_r": 0.7}, 0.2)
		else:
			face_for({"mouth": "grin", "brow_r": 0.3}, 0.2)
		_idle_t = 0.0
		return
	if _proud_t >= 0.0:
		_proud(delta)
		return
	if not settled():
		return
	# wartet: schaut auf das Durcheinander, dann hinüber zu Decke und Kissen
	_idle_t += delta
	var x := fmod(_idle_t, 7.0)
	if x < 2.6:
		look_to(_w(Vector3(-0.1, 0.5, 0.5)), 0.2)
		if not _has_cover and not _has_pillow:
			face_for({"mouth": "wavy", "brow_a": -0.6, "brow_r": 0.4}, 0.2)
	if _once("idle%d" % int(_idle_t / 7.0), x > 1.0 and _idle_t < 7.0 * 3.0) and not _has_cover and not _has_pillow:
		scout.play_emote("shrug")


## Stolz: Hände in die Hüften, dann klopft sie zufrieden auf die Decke, immer wieder
func _proud(delta: float) -> void:
	if _proud_t > 90.0 or not settled():
		return
	_proud_t += delta
	var x := _proud_t
	if _once("hop", x > 0.15):
		_hop_t = 0.0
		scout.play_emote("cheer")
	if _once("hero", x > 2.2):
		scout.play_emote("hero")
	if x > 1.9:
		face_for({"eyes": "happy", "mouth": "grin", "blush": 0.6}, 0.2)
		# mal das Bett bewundern, mal zu dem hinübersehen, der geholfen hat
		look_to(_w(Vector3(-0.2, 0.5, 0.1)) if x < 4.2 or x > 7.0 else k.player.global_position + Vector3(0, 1.45, 0), 0.2, 0.8)
	if _once("heart", x > 5.6):
		scout.bubble("heart", 1.6, 0.4)
	if x > 11.0:
		_proud_t = 4.4
		_said.erase("heart")


func hands(delta: float) -> bool:
	var goal: Array = [Vector3.INF, Vector3.INF]
	var open := true
	var c := _cover_t
	if not settled():
		pass
	elif _hers_t >= 0.0 and _hers_t < TOSS + 0.3:
		# beidhändig: greifen, hochheben, werfen
		var xf := _carried(minf(_hers_t, TOSS))
		var reach := smoothstep(0.0, 0.12, _hers_t - TOSS)
		for i in 2:
			goal[i] = _w(xf * Vector3(0.3 if i == 0 else -0.1, 0.06, 0.26 if i == 0 else 0.3) + Vector3(-0.3, 0.15, -0.1) * reach)
		open = reach > 0.3
	elif _hers_t > TOSS + 0.5 and _hers_t < HERS_TIME:
		# auf ihr Kissen klopfen
		goal[1] = _w(Vector3(1.22, 0.62 + 0.13 * absf(cos((_hers_t - 1.12) * 9.0)), -0.42))
	elif c >= 0.0 and c < 0.62:
		# staunt mit ausgestreckten Armen, wie sich die Decke öffnet
		for i in 2:
			goal[i] = at_scout(Vector3(-0.2 + 0.4 * i, 1.12 + 0.12 * smoothstep(0.0, 0.4, c), -0.36))
	elif c >= 0.0 and c < 1.12:
		# fängt die Kante und zieht sie zu sich herunter
		var u := smoothstep(0.62, 0.92, c)
		var pull := bell(c - 0.95, 0.5, 0.2)
		for i in 2:
			goal[i] = _w(Vector3(1.52 + 0.14 * pull, lerpf(1.1, 0.47 - 0.05 * pull, u), 0.45 - 0.55 * i))
		open = false
	elif c >= 0.0 and c < 1.5:
		# schlägt den Rand um
		var u := clampf((c - 1.12) / 0.3, 0.0, 1.0)
		var th := 1.5 * (1.0 - u * u)
		goal[1] = _w(Vector3(1.4, 0.54 + 0.36 * sin(th), -0.3 + 0.36 * cos(th)))
		goal[0] = _w(Vector3(1.4, 0.54, 0.5))
	elif c >= 0.0 and c < COVER_HANDS:
		# streicht glatt: beide Hände von sich weg und zur Seite
		var u := smoothstep(1.5, 2.1, c)
		for i in 2:
			goal[i] = _w(Vector3(1.42 - 0.3 * sin(u * PI * 0.5), 0.54 + 0.05 * (1.0 - smoothstep(0.0, 0.1, u)), (0.2 + 0.42 * u) if i == 0 else (0.02 - 0.34 * u)))
	elif _proud_t > 7.4 and _proud_t < 9.0:
		# klopft zufrieden auf die Decke
		goal[1] = _w(Vector3(1.3, 0.56 + 0.12 * absf(cos((_proud_t - 7.4) * 7.9)), 0.05))
	var any := false
	for i in 2:
		var on: bool = goal[i] != Vector3.INF
		_hand_w[i] = move_toward(_hand_w[i], 1.0 if on else 0.0, delta * 7.0)
		if on:
			_hand_p[i] = goal[i] if _hand_w[i] < 0.3 else (_hand_p[i] as Vector3).lerp(goal[i], 1.0 - exp(-24.0 * delta))
		if _hand_w[i] > 0.01:
			hand(i, _hand_p[i], smoothstep(0.0, 1.0, _hand_w[i]), open)
			any = true
	return any


# ---------------------------------------------------------------- Kissen

## Kissen i mit der Mitte seiner Unterseite an xf (im Bett; das Modell selbst steckt schon an seinem Platz im Netz)
func _put_pillow(i: int, xf: Transform3D) -> void:
	(_pillows[i] as Node3D).transform = xf * Transform3D(Basis(), -REST[i])


func _pillow_xf(i: int) -> Transform3D:
	return (_pillows[i] as Node3D).transform * Transform3D(Basis(), REST[i])


## hochkant an der Bettseite (+x), die lange Seite am Boden entlang
func _fallen() -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, 0.1) * Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP), FALLEN)


## ihr Kissen in den Händen: erst liegen lassen, bis sie es hat, dann hochheben
func _carried(x: float) -> Transform3D:
	var a := _fallen()
	var u := smoothstep(0.2, TOSS, x)
	var b := Basis.from_euler(Vector3(0.35, 0.5, 0.25))
	var up := Transform3D(b, Vector3(1.5, 0.98, -0.62))
	return Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(up.basis.get_rotation_quaternion(), u)),
		a.origin.lerp(up.origin, u) + Vector3(0.0, 0.2 * sin(u * PI), 0.0))


# ---------------------------------------------------------------- Werkzeug

## vom Bett in die Welt
func _w(p: Vector3) -> Vector3:
	return _bed_xf.to_global(p)


func _once(what: String, when: bool) -> bool:
	if not when or _said.has(what):
		return false
	_said[what] = true
	return true


func _feathers(at: Vector3, count: int) -> void:
	var p := burst(_w(at), Color.WHITE, {"mesh": _feather, "amount": count, "life": 2.4, "speed": 1.1, "spread": 65.0, "gravity": -0.75, "radius": 0.25,
		"scale_min": 0.7, "scale_max": 1.25, "explosive": 0.95})
	p.damping_min = 0.8
	p.damping_max = 1.3
	p.particle_flag_rotate_y = true
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -160.0
	p.angular_velocity_max = 160.0


## Kleine gewölbte Daunenfeder
func _feather_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	for i in 7:
		var u := i / 6.0
		var w := 0.017 * pow(sin(PI * clampf(u * 0.92 + 0.04, 0.0, 1.0)), 0.7)
		for s in [-1.0, 0.0, 1.0]:
			v.append(Vector3(s * w, 0.012 * sin(u * PI) - absf(s) * 0.004, (u - 0.5) * 0.075))
			n.append(Vector3(s * 0.3, 1, 0).normalized())
	var m := Mesh3.grid(v, n, 7, 3)
	var mat := Items.mat(Color(0.99, 0.98, 0.95))
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(0, mat)
	return m


## Stützstellen: [von, bis, Schritte] hintereinander
static func _steps(parts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array([parts[0][0]])
	for p in parts:
		for i in int(p[2]):
			out.append(lerpf(p[0], p[1], (i + 1.0) / float(p[2])))
	return out


## Stoffgitter: UV2 = Stoffmaß, UV = Farbe aus der Farbtafel des Modells (oben heller, an den Seiten nach unten dunkler)
func _cloth_node(xs: PackedFloat32Array, ys: PackedFloat32Array, blue: bool, look: Material) -> MeshInstance3D:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for y in ys:
		for x in xs:
			v.append(Vector3(x, 0.5, y))
			n.append(Vector3.UP)
			uv2.append(Vector2(x, y))
			var down := maxf(absf(x) - 1.5, 0.0)
			if blue:
				down = maxf(down, y - 1.8)
			else:
				down = maxf(down, maxf(y - 1.5, -1.2 - y))
			var d := clampf(down / 0.4, 0.0, 1.0)
			var side := smoothstep(0.0, 0.1, d)
			if blue:
				uv.append(Vector2(0.323, lerpf(0.303 if y < 0.0 else 0.313, lerpf(0.343, 0.43, d), side)))
			else:
				uv.append(Vector2(0.703, lerpf(0.285, lerpf(0.31, 0.42, d), side)))
	var w := xs.size()
	for r in ys.size() - 1:
		for c in w - 1:
			var a := r * w + c
			idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = look
	mi.custom_aabb = AABB(Vector3(-2.2, 0, -1.8), Vector3(4.4, 2.6, 4.2))
	_bed_xf.add_child(mi)
	return mi
