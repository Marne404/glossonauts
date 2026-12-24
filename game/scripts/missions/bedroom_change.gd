extends "res://scripts/missions/mission_fx.gd"
## „Θέλω να αλλάξω ρούχα.“ Die Ελένη mag ihr rotes Oberteil nicht mehr: sie sieht an sich herunter, zieht daran, zuckt mit den
## Schultern. Ist die Ντουλάπα offen, zeigt sie hin; hält jemand Kleidung hoch, beugt sie sich vor, überlegt und nickt (oder schüttelt
## den Kopf). Dann der Wechsel: das Rote geht über den Kopf, fliegt zur Ντουλάπα und hängt sich auf seinen Bügel, das neue
## entfaltet sich über ihr und rutscht über Arme und Kopf; eine Drehung, sie bewundert sich.
##
## Das Oberteil ist hier echter Stoff über der Figur (Tee, shaders/cloth.gdshader), darunter trägt sie so lange ein weißes Hemdchen.
## Die Hose bekommt ihre neue Farbe von oben nach unten (shaders/pants.gdshader). Schrank mit Kleiderstange: closet.gd.

const Rooms := preload("res://scripts/rooms.gd")
const CLOTH := preload("res://shaders/cloth.gdshader")
const PANTS := preload("res://shaders/pants.gdshader")
const Closet := preload("res://scripts/missions/closet.gd")

const OLD := "roucha_kokkina"
const NEW := ["roucha_prasina", "roucha_kitrina"]
const WHITE := Color(1.0, 0.99, 0.97)
const VEST := {"outfit_rgb": WHITE, "pants_rgb": WHITE, "sash_rgb": WHITE, "pocket_rgb": WHITE, "hat": 0}

## Der Wechsel (s seit dem Loslassen in der Hand des Spielers): greifen, über den Kopf, Wurf, das neue fällt, sitzt, Drehung, bewundern, Pose
const T_GRAB := 0.16
const T_PULL := 0.24
const T_THROW := 0.68
const T_OPEN := 0.8
const T_FALL := 1.04
const T_ON := 1.42
const T_SPIN := 1.55
const T_SPUN := 2.6
const T_ADMIRE := 2.8
const T_POSE := 4.5
const T_END := 6.6
## Flug des alten Oberteils in die Ντουλάπα (s ab T_THROW)
const FLY := 1.35
## danach bewundert sie sich immer wieder einmal
const AGAIN := 9.0
## So lang ist die Runde, in der sie unzufrieden ist
const ROUND := 9.4
## Ab dieser Entfernung (m) bemerkt sie, was jemand hochhält
const SEE := 3.0

const SH := Vector3(0.205, 0.965, 0.0)
const HEM := Vector3(0.19, 0.585, -0.135)


## Ein loses Oberteil: Rumpf und zwei Ärmel. Getragen hängen sie an Brust und Schultern der Figur, sonst an diesem Knoten
## (Ursprung = Mitte des Rumpfs, PIVOT in den Ruhekoordinaten der Figur).
class Tee extends Node3D:
	const PIVOT := Vector3(0, 0.83, 0)
	var sc: Scout
	var body: MeshInstance3D
	var sleeves: Array[MeshInstance3D] = []
	var mats: Array[ShaderMaterial] = []
	var worn := false

	func setup(scout_in: Scout, body_mesh: Mesh, sleeve_mesh: Mesh, color: Color) -> void:
		sc = scout_in
		for i in 3:
			var m := ShaderMaterial.new()
			m.shader = CLOTH
			mats.append(m)
			var mi := MeshInstance3D.new()
			mi.mesh = body_mesh if i == 0 else sleeve_mesh
			mi.material_override = m
			add_child(mi)
			if i == 0:
				body = mi
				mi.position = -PIVOT
			else:
				sleeves.append(mi)
		mats[0].set_shader_parameter("bib", 1.0)
		paint(color)

	func paint(color: Color) -> void:
		for m in mats:
			m.set_shader_parameter("color", color)

	func param(what: String, v: Variant, sleeves_too := false) -> void:
		mats[0].set_shader_parameter(what, v)
		if sleeves_too:
			mats[1].set_shader_parameter(what, v)
			mats[2].set_shader_parameter(what, v)

	func _home(n: Node3D, to: Node, xf: Transform3D) -> void:
		if n.get_parent() != to:
			n.get_parent().remove_child(n)
			to.add_child(n)
		n.transform = xf

	func wear() -> void:
		worn = true
		visible = true
		_home(body, sc.chest.get_child(0), Transform3D())
		for i in 2:
			_home(sleeves[i], sc._arms[i][0], Transform3D())
			mats[i + 1].set_shader_parameter("head", Vector3(0, 50, 0))

	func loose() -> void:
		worn = false
		_home(body, self, Transform3D(Basis(), -PIVOT))
		for i in 2:
			_home(sleeves[i], self, Transform3D())

	## Wo der Knoten stehen muss, damit das Oberteil genau am Körper sitzt
	func on_body() -> Transform3D:
		return (sc.chest.get_child(0) as Node3D).global_transform * Transform3D(Basis(), PIVOT)

	## Ärmel eines losen Oberteils: fold 1 = vor der Brust zusammengelegt, arms 1 = folgen den Armen
	func pose_sleeves(fold: float, arms: float, spread := 0.75) -> void:
		for i in 2:
			var sd := -1.0 if i == 0 else 1.0
			var out := lerpf(spread, -1.25, fold) * sd
			var xf := Transform3D(Basis(Vector3(0, 0, 1), out), Vector3(0.2 * sd, 0.955, -0.02 - 0.05 * fold) - PIVOT)
			if arms > 0.0:
				xf = xf.interpolate_with(global_transform.affine_inverse() * (sc._arms[i][0] as Node3D).global_transform, arms)
			sleeves[i].transform = xf

	## Dem Kopf ausweichen (r = 0: kein Kopf in der Nähe)
	func mind_head(r: float) -> void:
		var c := sc.body_point(Scout.HEAD_C, "head")
		for i in 3:
			if i > 0 and worn:
				continue
			var n: Node3D = body if i == 0 else sleeves[i - 1]
			mats[i].set_shader_parameter("head", n.global_transform.affine_inverse() * c if r > 0.0 else Vector3(0, 50, 0))
			mats[i].set_shader_parameter("head_r", maxf(r, 0.01))

	func drop() -> void:
		for n in [body] + sleeves:
			if is_instance_valid(n):
				n.queue_free()
		queue_free()


var _old: Tee
var _new: Tee
var _packs := {}               # Ding -> zusammengelegt (zum Fliegen)
var _gown: Node3D              # das Rote, wie es am Bügel hängt
var _closet: Closet
var _pants: Array[MeshInstance3D] = []
var _pants_mat: ShaderMaterial
var _on_top := false           # die Ντουλάπα war zu: das Rote liegt gefaltet obendrauf
var _u := -1.0                 # Zeit des Wechsels, −1 = noch nicht
var _id := ""                  # die neuen Kleider
var _sure := false             # der Stand sagt: angezogen
var _from := Vector3.ZERO
var _from_yaw := 0.0
var _wish_t := 0.0
var _open_t := 0.0
var _show_id := ""             # was jemand hochhält
var _show_t := 0.0
var _last := 0.0
var _once := {}
var _grip := [0.0, 0.0]        # wie fest die Hände den Stoff halten
var _grab := [Vector3.ZERO, Vector3.ZERO]
var _pull := [Vector3.ZERO, Vector3.ZERO]
var _lift := 0.0               # so weit ist das alte Oberteil schon hochgezogen
var _throw_xf := Transform3D()
var _slot := Transform3D()
var _wob := Vector2.ZERO       # Nachschwingen des Saums (Weg, Tempo)


# ---------------------------------------------------------------- Ablauf

func begin() -> void:
	var body := _body_mesh()
	var sleeve := Mesh3.lathe([Vector2(0.084, -0.142), Vector2(0.1, -0.15), Vector2(0.109, -0.146), Vector2(0.112, -0.132), Vector2(0.109, -0.1),
		Vector2(0.104, -0.05), Vector2(0.097, 0.02), Vector2(0.076, 0.075), Vector2(0.04, 0.1), Vector2(0.0, 0.106)], 22)
	_old = Tee.new()
	_new = Tee.new()
	for t in [_old, _new]:
		add_child(t)
		t.setup(scout, body, sleeve, Ing.ITEMS[OLD if t == _old else NEW[0]]["color"])
	_new.visible = false
	_old.wear()
	for id in [OLD] + NEW:
		var p := Items.visual(id, false)
		p.visible = false
		add_child(p)
		_packs[id] = p
	_gown = Closet.cloth(OLD)
	_gown.visible = false
	add_child(_gown)
	_make_pants()
	scout.set_wear(VEST)
	_closet = Closet.new()
	add_child(_closet)
	_closet.setup(house, k, room, key, Rooms.WEAR.find(OLD))


## Hose knapp über der Hose der Figur (dieselben Formen wie in scout.gd)
func _make_pants() -> void:
	_pants_mat = ShaderMaterial.new()
	_pants_mat.shader = PANTS
	_pants_mat.set_shader_parameter("color_old", (Ing.ITEMS[OLD]["color"] as Color).darkened(0.12))
	var shorts := Mesh3.lathe([Vector2(0.0, 0.52), Vector2(0.095, 0.522), Vector2(0.161, 0.54), Vector2(0.2, 0.582), Vector2(0.214, 0.625)], 30, Scout.TORSO_DZ + 0.04)
	var leg := Mesh3.lathe([Vector2(0.078, -0.148), Vector2(0.1, -0.154), Vector2(0.115, -0.146), Vector2(0.118, -0.13), Vector2(0.114, -0.09), Vector2(0.106, 0.01), Vector2(0.08, 0.075)], 22)
	var shin := Mesh3.capsule(0.088, 0.084, Scout.SHIN)
	var where := [[scout.hips.get_child(0), shorts]]
	for i in 2:
		where.append([scout._legs[i][0], leg])
		where.append([scout._legs[i][1], shin])
	for w in where:
		var mi := MeshInstance3D.new()
		mi.mesh = w[1]
		mi.material_override = _pants_mat
		(w[0] as Node3D).add_child(mi)
		_pants.append(mi)


## Gefeiert wird, wenn sie sich im neuen Oberteil dreht
func party_delay() -> float:
	return T_SPIN + 0.1 - _u if _u >= 0.0 else 1.0


func end() -> void:
	_old.drop()
	_new.drop()
	for mi in _pants:
		if is_instance_valid(mi):
			mi.queue_free()
	for id in NEW:
		house.fx_hides.erase(id)
	_closet.put_back()
	# mitten in der Drehung: die Figur dreht sich von dort weiter
	(npc["node"] as Node3D).rotation.y += scout.rotation.y
	scout.rotation.y = 0.0
	scout.turn_rate = 0.0
	npc["worn"] = -1
	house._dress(int(house.state[key]["wear"]))


func step_done(i: int, _who: int, _item: String) -> void:
	if i != 2:
		return
	_sure = true
	var id: String = Rooms.WEAR[clampi(int(house.state[key]["wear"]), 0, Rooms.WEAR.size() - 1)]
	if not NEW.has(id):
		id = NEW[0]
	if t <= 0.0 or not room.visible:
		_start(id, at_scout(Vector3(0, 0.9, -0.5)))
		_jump_to_end()
	elif _u < 0.0:
		_start(id, at_scout(Vector3(0, 0.9, -0.9)))


func hands(delta: float) -> bool:
	# war der Raum eine Weile nicht zu sehen, ist der Wechsel inzwischen vorbei
	if _u >= 0.0 and t - _last > 0.4:
		_jump_to_end()
	_last = t
	scout._fidget = ""
	scout._next_fidget = 5.0
	_grip = [0.0, 0.0]
	_wob.y += (-_wob.x * 160.0 - _wob.y * 9.0) * minf(delta, 0.04)
	_wob.x += _wob.y * minf(delta, 0.04)
	if _u < 0.0:
		_watch_gift()
	# solange das Rote unterwegs ist, bleibt auch der Platz des neuen leer
	_closet.tick(delta, "" if _u < 0.0 else (_id if _closet.worn == Rooms.WEAR.find(OLD) else (OLD if _on_top else "")), _u < 0.0 and house._current_step(key) == 1)
	if _on_top and _once.has("lies") and _closet.is_open():
		_on_top = false
		(_packs[OLD] as Node3D).visible = false
	if _u >= 0.0:
		_u += delta
		if not _sure and _u > 1.3:
			_undo()
		else:
			_change(delta)
			if _sure and _u > 1.3:
				# das Gereichte ist längst weggeräumt: nimmt jemand es wieder aus dem Schrank und legt es hin, sieht man es
				house.fx_hides.erase(_id)
	elif settled():
		_before(delta)
	_cloth(delta)
	return true


## Fliegt gerade neue Kleidung zu ihr? Dann beginnt der Wechsel sofort und nicht erst, wenn sie ankommt.
func _watch_gift() -> void:
	if house.finished[key] or house._current_step(key) != 2:
		return
	for uid in k.items:
		var it: Dictionary = k.items[uid]
		if it["busy"] and int(it["holder"]) == 0 and NEW.has(it["id"]) and given(it["id"]):
			_start(it["id"], (it["node"] as Node3D).global_position)
			return


func _start(id: String, from: Vector3) -> void:
	_id = id
	_u = 0.0
	_from = from
	_from_yaw = (k.player as Node3D).global_rotation.y
	_once = {}
	_lift = 0.0
	_show_id = ""
	_on_top = false
	house.fx_hides[id] = true
	# das weiße Hemdchen bleibt, die neue Farbe zeigt der Stoff
	npc["worn"] = Rooms.WEAR.find(id)
	scout.set_wear(VEST)
	scout.stop_emote()
	_new.paint(Ing.ITEMS[id]["color"])
	_new.loose()
	_new.visible = false
	_pants_mat.set_shader_parameter("color", (Ing.ITEMS[id]["color"] as Color).darkened(0.12))


## Der Wechsel wurde doch nicht bestätigt (Verbindung weg): alles zurück.
func _undo() -> void:
	house.fx_hides.erase(_id)
	_closet.wearing(Rooms.WEAR.find(OLD))
	_pants_mat.set_shader_parameter("edge", 50.0)
	_gown.visible = false
	for p in _packs.values():
		p.visible = false
	_new.visible = false
	_old.wear()
	scout.rotation.y = 0.0
	npc["worn"] = -1
	_u = -1.0


func _jump_to_end() -> void:
	_u = T_END
	_last = t
	for p in _packs.values():
		p.visible = false
	_old.loose()
	_old.visible = false
	_new.wear()
	_gown.visible = false
	_once["lies"] = true
	_on_top = false
	_pants_mat.set_shader_parameter("edge", -50.0)
	_closet.wearing(Rooms.WEAR.find(_id))
	scout.rotation.y = 0.0
	scout.turn_rate = 0.0


func _first(name: String, when: float) -> bool:
	if _u < when or _once.has(name):
		return false
	_once[name] = true
	return true


# ---------------------------------------------------------------- vor dem Wechsel

func _before(delta: float) -> void:
	var g := _gift()
	var id: String = g[0]
	if id != _show_id:
		_show_id = id
		_show_t = 0.0
		if id != "":
			scout.stop_emote()
			_wish_t = 0.0
	if id != "":
		_show_t += delta
		_react(g[1], g[2], delta)
	elif int(house.state[key]["wardrobe"]) == 1:
		_open_t += delta
		_eager(delta)
	else:
		_open_t = 0.0
		# erst grüßen, dann weiter unzufrieden sein
		if scout._wave_t <= 0.0:
			_wish_t += delta
			_unhappy(fmod(_wish_t, ROUND), delta)


## [Ding, wo, Abstand] der Kleidung, die jemand in ihrer Nähe in der Hand hat
func _gift() -> Array:
	var best := ["", Vector3.ZERO, SEE + (0.5 if _show_id != "" else 0.0)]
	for uid in k.items:
		var it: Dictionary = k.items[uid]
		if int(it["holder"]) == 0 or it["busy"] or Ing.ITEMS[it["id"]]["model"] != "clothes":
			continue
		var p: Vector3 = k._player_pos(it["holder"])
		var d := Vector2(p.x - scout.global_position.x, p.z - scout.global_position.z).length()
		if d < best[2]:
			best = [it["id"], (it["node"] as Node3D).global_position, d]
	return best


func _unhappy(c: float, delta: float) -> void:
	if scout.emote_playing() == "":
		_face({"eyes": "sclera", "mouth": "wavy" if c > 5.0 else "flat", "brow_a": -0.6, "brow_r": 0.1, "lid": 0.15})
	# 1. an sich heruntersehen und vorn am Stoff ziehen, zweimal, dann loslassen
	var tug := _bump(c, 0.7, 3.5, 0.35)
	if tug > 0.0:
		_look_down(tug)
		# erst nach vorn und unten, dann in die Breite
		var p := _bump(c, 1.2, 2.05, 0.3)
		var q := _bump(c, 2.1, 3.25, 0.35)
		for i in 2:
			var sd := -1.0 if i == 0 else 1.0
			_hold(i, Vector3(0.085 * sd, 0.755, -0.256), Vector3(0.0, -0.045, -0.095) * p + Vector3(0.14 * sd, -0.01 + 0.01 * sin(c * 17.0), -0.05) * q, tug, c > 1.05 and c < 3.2)
		_add("nx", 0.02 * tug, 70.0, delta)
		_add("nz", 0.1 * sin(c * 2.6) * tug, 70.0, delta)
		_add("cx", (-0.05 + 0.07 * (p + q)) * tug, 90.0, delta)
		_face({"eyes": "sclera", "mouth": "wavy", "brow_a": -0.8, "brow_r": 0.2, "lid": 0.25})
		if _pass(c, 1.25, delta) or _pass(c, 2.1, delta):
			k.sfx.play("step", scout.global_position + Vector3(0, 0.8, 0), 0.2, 6.0)
	if _pass(c, 3.2, delta):
		_wob = Vector2(0.03, 1.6)
	# 2. zu den Spielenden sehen und mit den Schultern zucken
	if _pass(c, 3.9, delta) and scout.emote_playing() == "":
		scout.play_emote("shrug")
	# 3. am Kragen zupfen: kratzt und drückt, Kopf schütteln
	var s := _bump(c, 6.0, 8.5, 0.35)
	if s > 0.0:
		var itch := _bump(c, 6.45, 8.1, 0.25)
		_hold(1, Vector3(0.05, 1.0, -0.2), Vector3(0.05 + 0.025 * sin(c * 12.0), -0.03, -0.1) * itch, s, c > 6.35 and c < 8.1)
		var no := _bump(c, 7.0, 8.2, 0.2)
		_add("ny", (0.1 + 0.34 * sin(c * 13.0) * no) * s, 60.0, delta)
		_add("nx", 0.12 * s, 70.0, delta)
		_add("nz", 0.16 * s, 70.0, delta)
		_add("cz", 0.05 * sin(c * 12.0) * itch, 120.0, delta)
		_face({"eyes": "sclera" if no < 0.4 else "squeeze", "mouth": "wavy", "brow_a": -0.6, "lid": 0.2})


## Die Ντουλάπα ist offen: hinsehen, hinzeigen, erwartungsvoll wippen.
func _eager(delta: float) -> void:
	var ward: Vector3 = room.to_global(Closet.RAIL + Vector3(0, -0.3, 0.2))
	var c := fmod(_open_t, 6.0)
	var there := _bump(c, 0.0, 2.8, 0.3)
	if there > 0.0:
		look_to(ward, 0.2, 1.0)
	if _pass(_open_t, 0.12, delta):
		scout.bubble("exclaim", 1.2, 0.4)
	var to := scout.to_local(ward)
	var side := 1 if to.x > 0.0 else 0
	var sd := 1.0 if side == 1 else -1.0
	var point := _bump(c, 0.35, 2.4, 0.3)
	if point > 0.0:
		# liegt sie hinter ihr, zeigt der Arm zur Seite
		var dir := Vector3(to.x, 0, minf(to.z, absf(to.x) * 0.25)).normalized()
		var poke := 0.02 * sin(c * 11.0)
		scout.hand_goal[side] = {"pos": body_point(Vector3(SH.x * sd, 0.98, 0) + dir * (0.39 + poke)), "w": point, "open": false}
		_add("cy", -0.16 * sd * point, 120.0, delta)
		_add("cz", -0.05 * sd * point, 120.0, delta)
		_face({"eyes": "wide" if c < 0.9 else "sclera", "mouth": "o" if c < 0.9 else "smile", "brow_r": 0.7, "brow_a": 0.0})
	else:
		# Hände vor dem Bauch, wippt voller Erwartung
		var w := _bump(c, 2.7, 5.9, 0.35)
		for i in 2:
			scout.hand_goal[i] = {"pos": body_point(Vector3(-0.05 + 0.1 * i, 0.8 + 0.012 * sin(c * 9.0), -0.31)), "w": w, "open": false}
		_add("cz", 0.06 * sin(c * 4.5) * w, 120.0, delta)
		_add("nz", -0.12 * sin(c * 4.5 - 0.5) * w, 70.0, delta)
		_face({"eyes": "sclera", "mouth": "smile", "brow_r": 0.6})


## Jemand hält Kleidung hoch: vorbeugen, überlegen, nicken – oder den Kopf schütteln.
func _react(at: Vector3, d: float, delta: float) -> void:
	var c := _show_t
	look_to(at + Vector3(0, 0.05, 0), 0.2, 1.0)
	if not NEW.has(_show_id):
		# das Rote hat sie ja an, und ein Pyjama ist nichts für den Tag
		if _pass(c, 0.35, delta):
			scout.play_emote("no")
		if c < 0.35:
			_face({"eyes": "sclera", "mouth": "flat", "brow_r": 0.3})
		elif c > 2.0:
			# lieber etwas anderes von dort drüben
			_open_t = maxf(_open_t, 0.2) + delta
			_eager(delta)
		return
	var yellow := _show_id == NEW[1]
	var think := _bump(c, 0.65, 1.65, 0.22)
	var lean := smoothstep(0.0, 0.35, c) * (1.0 - 0.6 * smoothstep(1.5, 1.8, c))
	_add("cx", -0.2 * lean, 90.0, delta)
	_add("hx", -0.14 * lean, 110.0, delta)
	_add("nx", 0.1 * lean, 70.0, delta)
	if think > 0.0:
		scout.hand_goal[1] = {"pos": body_point(Vector3(0.05, 1.05, -0.35)), "w": think, "open": false}
		scout.hand_goal[0] = {"pos": body_point(Vector3(0.03, 0.83, -0.28)), "w": think, "open": false}
		var tilt := sin((c - 0.65) * 7.0) * 0.26 if yellow else -0.24
		_add("nz", tilt * think, 70.0, delta)
	var nod := _bump(c, 1.65, 2.6, 0.12)
	if nod > 0.0:
		_add("nx", -0.42 * absf(sin((c - 1.65) * 6.6)) * nod, 70.0, delta)
	if _pass(c, 1.7, delta):
		scout.bubble("heart" if yellow else "sparkle", 1.2, 0.45)
		k.sfx.play("emote", scout.global_position + Vector3(0, 1.2, 0), 0.05, -4.0)
	if c < 0.65:
		_face({"eyes": "wide", "mouth": "o", "brow_r": 0.8})
	elif c < 1.6:
		_face({"eyes": "sclera", "mouth": "pout", "brow_r": 0.3, "brow_a": -0.2, "lid": 0.2})
	elif c < 2.7:
		_face({"eyes": "star" if yellow else "happy", "mouth": "grin", "brow_r": 0.5, "blush": 0.5})
	else:
		# her damit: beide Hände offen hingestreckt
		var near := smoothstep(SEE, 2.2, d) * smoothstep(2.6, 2.9, c)
		for i in 2:
			var sd := -1.0 if i == 0 else 1.0
			scout.hand_goal[i] = {"pos": body_point(Vector3(0.14 * sd, 0.86 + 0.02 * sin(c * 6.0 + i), -0.37)), "w": near, "open": true}
		_add("cx", -0.05 * sin(c * 3.0) * near, 90.0, delta)
		_face({"eyes": "sclera", "mouth": "smile", "brow_r": 0.6, "blush": 0.4})


# ---------------------------------------------------------------- der Wechsel

func _change(delta: float) -> void:
	# die eigenen Bewegungen statt Winken, Jubel und Hüpfen (die Freude kommt danach)
	if _u < T_POSE:
		scout.stop_emote()
	if _u < T_END:
		scout.mood_w = 0.0
	_old_flies(delta)
	_new_comes(delta)
	_body(delta)


## Das alte Oberteil: mit beiden Händen am Saum über den Kopf, zur Seite weg, in die Ντουλάπα auf den Bügel (ist sie zu: gefaltet obendrauf).
func _old_flies(_delta: float) -> void:
	if _u < T_THROW:
		if _u < T_PULL:
			return
		if _old.worn:
			_old.loose()
			k.sfx.play("throw", scout.global_position + Vector3(0, 1, 0), 0.05, -2.0)
		# es kommt so weit hoch, wie die Hände sind
		var to_chest := (scout.chest.get_child(0) as Node3D).global_transform.affine_inverse()
		var y := ((to_chest * _palm(0)).y + (to_chest * _palm(1)).y) * 0.5
		_lift = maxf(_lift, clampf(y - HEM.y, 0.0, 0.8))
		_old.global_transform = _old.on_body().translated_local(Vector3(0, _lift, 0))
		_old.pose_sleeves(0.0, 1.0 - smoothstep(T_PULL, T_PULL + 0.2, _u))
		_old.mind_head(0.315)
		_old.param("flare", 0.16 * _bump(_u, T_PULL - 0.05, T_THROW, 0.1))
		return
	if _once.has("lies"):
		return
	if not _once.has("away"):
		_once["away"] = true
		if _old.worn:
			_old.loose()
		_throw_xf = _old.global_transform.orthonormalized()
		_slot = _slot_xf()
		k.sfx.play("throw", _throw_xf.origin, 0.05, 0.0)
	var f := _u - T_THROW
	var x := clampf(f / FLY, 0.0, 1.0)
	# weg von ihr zu der Seite, auf der die Ντουλάπα steht
	var right := scout.global_basis.x.normalized() * (1.0 if scout.to_local(_slot.origin).x > 0.0 else -1.0)
	# erst hoch und zur Seite, dann im Bogen vor das Fach und hinein
	var p1 := _throw_xf.origin + Vector3(0, 0.78, 0) + right * 0.6
	var p2 := _slot.origin + Vector3(0, 1.0 if _on_top else 0.55, 1.5)
	var p3 := _slot.origin + Vector3(0, 0.1, 0.75)
	var e := lerpf(x, 1.0 - (1.0 - x) * (1.0 - x), 0.5)
	var at := _throw_xf.origin.bezier_interpolate(p1, p2, p3, minf(e / 0.86, 1.0))
	if e > 0.86:
		at = p3.lerp(_slot.origin, smoothstep(0.86, 1.0, e))
	var spin := Basis(Vector3.UP, (1.0 - x) * (1.0 - x) * f * 3.0 * smoothstep(0.1, 0.3, f))
	var tilt := Basis(Vector3(0, 0, 1), -0.5 * sin(f * 6.0) * smoothstep(0.08, 0.3, f) * (1.0 - smoothstep(0.5, 0.9, x)))
	var pack := _packs[OLD] as Node3D
	if f < 0.46:
		_old.global_transform = Transform3D(spin * _throw_xf.basis * tilt, at)
		if _on_top:
			_folded(_old, smoothstep(0.2, 0.46, f))
		else:
			_old.global_transform = _old.global_transform * Transform3D(Basis().scaled(Vector3(1, 1, lerpf(1.0, 0.66, smoothstep(0.25, 0.46, f)))), Vector3.ZERO)
			_old.pose_sleeves(0.0, 0.0, lerpf(0.75, 0.16, smoothstep(0.2, 0.46, f)))
		_old.mind_head(0.315 if f < 0.22 else 0.0)
	elif _on_top:
		if not pack.visible:
			pack.visible = true
			_old.visible = false
			k.sfx.play("pick", at)
		# von „hängt“ nach „liegt“
		var stand := spin * _throw_xf.basis * Basis(Vector3.RIGHT, -PI / 2.0)
		var q := stand.get_rotation_quaternion().slerp(_slot.basis.get_rotation_quaternion(), smoothstep(0.5, 1.15, f))
		var pop := 1.0 + 0.18 * sin(clampf((f - 0.46) / 0.22, 0.0, 1.0) * PI)
		pack.global_transform = Transform3D(Basis(q).scaled(Vector3.ONE * pop), at)
	else:
		# dasselbe Stück, wie es am Bügel hängt: die Hose rollt sich aus, unterwegs wird es so klein wie der Schrank
		_old.visible = false
		_gown.visible = true
		var g := smoothstep(0.55, 0.95, x)
		var from_q := (spin * _throw_xf.basis * tilt).get_rotation_quaternion()
		var q := from_q.slerp(_slot.basis.get_rotation_quaternion(), g)
		var size := lerpf(1.0, Closet.SMALL, smoothstep(0.35, 0.9, x))
		var roll := _spring_in(clampf((f - 0.46) / 0.3, 0.0, 1.0))
		var b := Basis(q).scaled(Vector3.ONE * size) * Basis().scaled(Vector3(1, lerpf(0.62, 1.0, roll), 1))
		# at ist die Mitte des Rumpfs, der Ursprung des Kleids der Halsausschnitt
		_gown.global_transform = Transform3D(b, at + b.y * 0.22 * (1.0 - g))
	if x >= 1.0:
		_once["lies"] = true
		_closet.wearing(Rooms.WEAR.find(_id))
		if _on_top:
			k.sfx.play("put", _slot.origin)
			pack.global_transform = _slot
		else:
			_gown.visible = false
			k.sfx.play("tap", _slot.origin)
			# hängt wieder am Bügel und schaukelt aus
			_closet.hung[OLD]["size"] = 1.0
			(_closet.hung[OLD]["cloth"] as Node3D).visible = true
			(_closet.hung[OLD]["cloth"] as Node3D).scale = Vector3.ONE
			_closet.hung[OLD]["v"] += 3.2


## Wohin das alte gehört: auf seinen Bügel; ist die Ντουλάπα zu, gefaltet oben drauf.
func _slot_xf() -> Transform3D:
	_on_top = int(house.state[key]["wardrobe"]) != 1
	return Transform3D(room.global_basis, room.to_global(Vector3(-1.05, 2.31, -3.55))) if _on_top else _closet.place_of(OLD).orthonormalized()


## Das neue Oberteil: fliegt gefaltet heran, entfaltet sich über ihr und rutscht über Arme und Kopf.
func _new_comes(_delta: float) -> void:
	if _new.worn:
		# die Farbe läuft weiter bis in die Hosenbeine
		_pants_mat.set_shader_parameter("edge", scout.global_position.y + lerpf(0.75, 0.0, clampf((_u - T_ON) / 0.3, 0.0, 1.0)))
		return
	var pack := _packs[_id] as Node3D
	var over := _new.on_body()
	var up := over.translated(Vector3(0, 1.02, 0))
	if _u < T_OPEN:
		var x := clampf(_u / (T_OPEN + 0.12), 0.0, 1.0)
		var e := smoothstep(0.0, 1.0, x) * 0.6 + x * 0.4
		var mid := (_from + up.origin) * 0.5 + Vector3(0, 0.45, 0)
		var at := _from.lerp(mid, e).lerp(mid.lerp(up.origin, e), e)
		var flat := Basis(Vector3.UP, _from_yaw).get_rotation_quaternion()
		var stand := (over.basis.orthonormalized() * Basis(Vector3.RIGHT, -PI / 2.0)).get_rotation_quaternion()
		pack.visible = true
		pack.global_transform = Transform3D(Basis(flat.slerp(stand, smoothstep(0.25, 0.9, x))), at)
		_once["open_at"] = at
		return
	if not _once.has("open"):
		_once["open"] = true
		pack.visible = false
		_new.visible = true
		k.sfx.play("shake", up.origin, 0.1, -10.0)
	var o := _u - T_OPEN
	# aufspringen, kurz hängen, fallen
	var fall := clampf((_u - T_FALL) / (T_ON - T_FALL), 0.0, 1.0)
	var y := 1.02 * (1.0 - fall * fall * (1.6 - 0.6 * fall))
	var xf := over.translated_local(Vector3(0, y, 0))
	var arrive := smoothstep(0.0, 0.22, o)
	xf.origin = (_once["open_at"] as Vector3).lerp(xf.origin, arrive)
	xf.basis = xf.basis * Basis(Vector3.RIGHT, 0.25 * (1.0 - fall) * sin(o * 9.0) * exp(-o * 3.0))
	_new.global_transform = xf
	_folded(_new, 1.0 - _spring_in(clampf(o / 0.34, 0.0, 1.0)), smoothstep(0.55, 1.0, fall))
	_new.mind_head(0.325)
	_new.param("flare", 0.12 * sin(clampf(o * 4.0, 0.0, PI)) + 0.16 * sin(fall * PI))
	if fall >= 1.0:
		_new.wear()
		_wob = Vector2(0.1, -1.5)
		scout._kick("land", 0.9)
		k.sfx.play("plop", scout.global_position + Vector3(0, 1, 0))
		var c: Color = Ing.ITEMS[_id]["color"]
		burst(body_point(Vector3(0, 0.7, 0)), c.lightened(0.25), {"amount": 10, "life": 0.6, "speed": 1.1, "spread": 80.0, "gravity": -2.0, "radius": 0.24, "size": 0.014})


## Loses Oberteil zusammenlegen: f 0 = offen, 1 = so groß wie das gefaltete Ding
func _folded(tee: Tee, f: float, arms := 0.0) -> void:
	var s := Vector3(lerpf(1.0, 0.72, f), lerpf(1.0, 0.7, f), lerpf(1.0, 0.16, f))
	tee.global_transform = tee.global_transform * Transform3D(Basis().scaled(s), Vector3.ZERO)
	tee.pose_sleeves(f, arms)


## Wie sich ihr Körper dabei bewegt.
func _body(delta: float) -> void:
	var u := _u
	# greifen und hochziehen
	if u < T_ON:
		var grab := smoothstep(0.0, T_GRAB, u)
		var up := smoothstep(T_PULL - 0.04, T_THROW - 0.12, u)
		var down := smoothstep(T_FALL + 0.12, T_ON + 0.02, u)
		var y := lerpf(HEM.y, 1.37, up)
		for i in 2:
			var sd := -1.0 if i == 0 else 1.0
			var p := Vector3(sd * (HEM.x + 0.15 * sin(clampf((y - 0.62) / 0.75, 0.0, 1.0) * PI * 0.8)), y, lerpf(HEM.z - 0.02, -0.05, up))
			# nach dem Wurf warten die Arme oben auf das neue, dann schlüpfen sie hindurch
			p = p.lerp(Vector3(sd * 0.36, 0.72, -0.12), down)
			scout.hand_goal[i] = {"pos": body_point(p), "w": grab, "open": u > T_THROW}
			if u < T_THROW:
				_grip[i] = smoothstep(T_GRAB * 0.6, T_PULL, u)
				_grab[i] = Vector3(sd * HEM.x, HEM.y, HEM.z)
		_add("cx", -0.22 * _bump(u, 0.0, 0.42, 0.15) + 0.14 * _bump(u, 0.45, T_ON, 0.2), 90.0, delta)
		_add("hx", -0.12 * _bump(u, 0.0, 0.42, 0.15), 110.0, delta)
		_add("nx", -0.2 * _bump(u, 0.05, 0.6, 0.15) + 0.3 * _bump(u, 0.7, T_FALL + 0.02, 0.15) - 0.15 * _bump(u, T_FALL + 0.1, T_ON + 0.1, 0.1), 70.0, delta)
		_add("land", 0.1 * _bump(u, 0.0, 0.4, 0.14), 120.0, delta)
		if u > T_FALL - 0.1:
			look_to(at_scout(Vector3(0, 1.3, -3.0)), 0.1, 0.0)
		elif u > T_THROW:
			look_to(_new.global_position, 0.1, 0.8)
		else:
			look_to(body_point(Vector3(0, 0.7, -0.6)), 0.1, 1.0)
		_face({"eyes": "happy", "mouth": "grin", "blush": 0.4} if u < 0.2 else ({"eyes": "squeeze", "mouth": "wavy"} if u < T_THROW or u > T_FALL + 0.08
			else {"eyes": "wide", "mouth": "open", "open": 0.7, "brow_r": 0.8}))
		return
	# einmal um sich selbst, Arme ausgebreitet
	if u < T_ADMIRE:
		var x := clampf((u - T_SPIN) / (T_SPUN - T_SPIN), 0.0, 1.0)
		var e := x * x * (3.0 - 2.0 * x)
		scout.rotation.y = TAU * e if x < 1.0 else 0.0
		scout.turn_rate = TAU * 6.0 * x * (1.0 - x) / (T_SPUN - T_SPIN)
		var out := _bump(u, T_ON, T_SPUN + 0.15, 0.2)
		for i in 2:
			var sd := -1.0 if i == 0 else 1.0
			scout.hand_goal[i] = {"pos": body_point(Vector3(sd * 0.5, 0.84 + 0.05 * sd * sin(u * 5.0), -0.03)), "w": out, "open": true}
		look_to(at_scout(Vector3(0, 1.3, -3.0)), 0.1, 0.0)
		_add("cz", 0.09 * _bump(u, T_SPIN, T_SPUN, 0.3), 120.0, delta)
		_add("nx", 0.12 * out, 70.0, delta)
		_face({"eyes": "happy", "mouth": "open", "open": 0.8, "brow_r": 0.6, "blush": 0.5})
		if _first("whirl", T_SPIN):
			k.sfx.play("throw", scout.global_position + Vector3(0, 0.8, 0), 0.05, -3.0)
		return
	if u < T_POSE:
		_admire(u - T_ADMIRE, T_POSE - T_ADMIRE, delta)
		return
	if _first("pose", T_POSE):
		k.sfx.play("emote", scout.global_position + Vector3(0, 1.2, 0))
		scout.play_emote("aww")
	if u > T_END:
		# sie freut sich weiter und sieht immer wieder einmal an sich herunter
		var c := fmod(u - T_END, AGAIN) - (AGAIN - 2.9)
		if c > 0.0:
			var w := _bump(c, 0.0, 2.9, 0.4)
			scout.mood_w = minf(scout.mood_w, 1.0 - w)
			_admire(c, 2.9, delta)


## Sich bewundern: den Saum mit beiden Händen fassen, hin und her drehen und an sich heruntersehen.
func _admire(c: float, dur: float, delta: float) -> void:
	var w := _bump(c, 0.0, dur, 0.3)
	var s := sin(c * TAU / dur * 2.0)
	_look_down(0.75 * w * (1.0 - _bump(c, dur * 0.42, dur * 0.62, 0.12)))
	for i in 2:
		var sd := -1.0 if i == 0 else 1.0
		_hold(i, Vector3(sd * 0.205, 0.63, -0.11), Vector3(sd * 0.09, 0.05 + 0.03 * s * sd, -0.01), w, w > 0.75)
	_add("hy", 0.34 * s * w, 160.0, delta)
	_add("cy", 0.16 * s * w, 120.0, delta)
	_add("nz", 0.12 * s * w, 70.0, delta)
	_add("nx", 0.06 * w, 70.0, delta)
	_face({"eyes": "happy" if fmod(c, dur) > dur * 0.4 else "sclera", "mouth": "grin", "brow_r": 0.6, "blush": 0.7})


# ---------------------------------------------------------------- Stoff und Körper

## Der Stoff folgt den Händen, die ihn halten; losgelassen schwingt er nach.
func _cloth(delta: float) -> void:
	var tee := _old if _u < T_THROW else _new
	var inv := tee.body.global_transform.affine_inverse()
	for i in 2:
		if float(_grip[i]) > 0.0:
			var want: Vector3 = (inv * _palm(i) - _grab[i]).limit_length(0.24)
			# nie nach hinten in den Körper
			want.z = minf(want.z, 0.0)
			_pull[i] = (_pull[i] as Vector3).lerp(want * float(_grip[i]), 1.0 - exp(-40.0 * delta))
			tee.param("grab%d" % i, Vector4(_grab[i].x, _grab[i].y, _grab[i].z, 0.12))
		else:
			_pull[i] = (_pull[i] as Vector3).lerp(Vector3.ZERO, 1.0 - exp(-14.0 * delta))
		tee.param("pull%d" % i, _pull[i])
	if tee.worn:
		var turning := absf(scout.turn_rate) if _u > T_ON else 0.0
		tee.param("flare", clampf(_wob.x + turning * 0.035, -0.06, 0.4))
		tee.param("wave", clampf(turning * 0.006, 0.0, 0.05))
		tee.param("phase", t * 9.0)
		tee.param("twist", clampf(-scout.turn_rate * 0.05, -0.4, 0.4) if _u > T_ON else 0.0)
		tee.mind_head(0.297)


## Hand i fasst den Stoff bei grab (Ruhekoordinaten) und zieht ihn um pull
func _hold(i: int, grab: Vector3, pull: Vector3, w: float, tight: bool) -> void:
	scout.hand_goal[i] = {"pos": body_point(grab + pull + Vector3(0, 0, -0.012)), "w": w, "open": false}
	_grip[i] = 1.0 if tight else 0.0
	_grab[i] = grab


## Mitte des Fäustlings
func _palm(i: int) -> Vector3:
	return hand_xf(i) * Vector3(0, -0.05, 0)


func _look_down(w: float) -> void:
	look_to(body_point(Vector3(0, 0.62, -0.42)), 0.2, w)


func _face(f: Dictionary) -> void:
	face_for(f, 0.12)


## Zusätzliche Neigung über die Federn der Figur (nx, cx, hx … = Kopf, Brust, Hüfte; stiff = Federhärte aus scout.gd)
func _add(what: String, angle: float, stiff: float, delta: float) -> void:
	scout._kick(what, angle * stiff * minf(delta, 0.05))


## 0→1→0 zwischen a und b
static func _bump(x: float, a: float, b: float, fade: float) -> float:
	return smoothstep(a, a + fade, x) * (1.0 - smoothstep(b - fade, b, x))


## Ist die Zeit x in diesem Bild an a vorbeigekommen?
static func _pass(x: float, a: float, delta: float) -> bool:
	return x >= a and x - delta < a


## 0→1 mit einem kleinen Überschwinger
static func _spring_in(x: float) -> float:
	return 1.0 - exp(-6.0 * x) * cos(x * 8.0) * (1.0 - x)


## Rumpf des Oberteils: vorn weiter als hinten, unten ein Saum mit leichten Falten, oben ein Bündchen.
static func _body_mesh() -> ArrayMesh:
	# Höhe, seitlich, vorn, hinten, Helligkeit
	var rows := [
		[0.545, 0.226, 0.246, 0.204, 0.7], [0.519, 0.234, 0.256, 0.212, 0.8], [0.515, 0.242, 0.266, 0.22, 0.86], [0.525, 0.248, 0.271, 0.225, 0.86],
		[0.547, 0.248, 0.271, 0.225, 0.86], [0.553, 0.245, 0.269, 0.222, 1.0], [0.61, 0.239, 0.266, 0.217, 1.0], [0.67, 0.234, 0.263, 0.213, 1.0], [0.74, 0.233, 0.258, 0.207, 1.0],
		[0.81, 0.231, 0.25, 0.2, 1.0], [0.87, 0.228, 0.243, 0.195, 1.0], [0.925, 0.224, 0.235, 0.19, 1.0], [0.97, 0.216, 0.225, 0.184, 1.0],
		[1.012, 0.204, 0.211, 0.178, 1.0], [1.044, 0.193, 0.198, 0.173, 1.0], [1.052, 0.192, 0.197, 0.173, 0.84], [1.08, 0.185, 0.186, 0.17, 0.84],
		[1.1, 0.176, 0.177, 0.164, 0.84], [1.107, 0.164, 0.165, 0.154, 0.8],
		# nach innen bis an den Hals, sonst sieht man von oben ins Hemdchen
		[1.106, 0.14, 0.14, 0.13, 0.76], [1.104, 0.1, 0.1, 0.09, 0.7], [1.1, 0.06, 0.06, 0.05, 0.65]]
	var cols := 41
	var verts := PackedVector3Array()
	var shade := PackedColorArray()
	for r in rows:
		var low: float = clampf((0.9 - r[0]) / 0.3, 0.0, 1.0)
		for j in cols:
			var th := TAU * j / (cols - 1)
			var c := cos(th)
			var ripple := 1.0 + 0.012 * low * sin(th * 7.0) + 0.008 * low * sin(th * 4.0 + 1.0)
			var z: float = lerpf(r[3], r[2], smoothstep(-0.7, 0.7, c))
			verts.append(Vector3(r[1] * sin(th), r[0], -z * c) * Vector3(ripple, 1, ripple))
			# grün 0: weicht dem Kopf nicht aus (die Kante im Hals steckt in ihm und dichtet ab)
			shade.append(Color(r[4], 0.0 if r[4] < 0.73 and r[0] > 1.0 else 1.0, r[4]))
	var norms := PackedVector3Array()
	var n := rows.size()
	for i in n:
		for j in cols:
			var a := verts[mini(i + 1, n - 1) * cols + j] - verts[maxi(i - 1, 0) * cols + j]
			var b := verts[i * cols + (j + 1) % (cols - 1)] - verts[i * cols + (j - 1 + cols - 1) % (cols - 1)]
			norms.append(a.cross(b).normalized())
	var plain := Mesh3.grid(verts, norms, n, cols)
	var arr := plain.surface_get_arrays(0)
	arr[Mesh.ARRAY_COLOR] = shade
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out
