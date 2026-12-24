extends RefCounted
## Alles zwischen den Spielern, nur fürs Auge und auf jedem Gerät gleich: geben (von Hand zu Hand), Tauziehen, Sieg, Emotes mit
## den eigenen Händen, und die anderen Figuren selbst: gleichmäßig gehen, drehen, schauen, Namen und Sätze über dem Kopf.
## Wer was hat, entscheidet kitchen.gd (Host) sofort; hier holt das Bild es nach und lässt sich jederzeit abbrechen
## (Ding in Arbeit, abgelegt, Spieler weg): Dann gilt von selbst wieder holding.gd.
##
## kitchen.gd ruft auf: people() vor den Dingen, item() nach holding.move(), event(), emote(); holding.gd fragt hand().

const World := preload("res://scripts/world.gd")
const UIIcons := preload("res://scripts/ui_theme.gd")

## So weit hinter der letzten Meldung wird gezeigt (s): zwischen zwei Meldungen ist so immer etwas zum Dazwischenrechnen
const DELAY := 0.13
## Geben: hinstrecken (nah … weit weg), beide halten es, zum Körper holen (s)
const REACH := [0.32, 0.44]
const BOTH := 0.24
const FETCH := 0.36
## Sieg: hochreißen, oben zeigen, in die Haltung zurück (s)
const WIN_UP := 0.24
const WIN_END := 1.25
## Abstand Körper – Hand in Hüfthöhe: Figur; ich selbst (bequem, gestreckt)
const ARM := 0.43
const OWN_NEAR := 0.74
const OWN_FAR := 0.98
## So viel wandert das Ding beim Tauziehen hin und her (m)
const TRAVEL := 0.5

const NONE := {}
const GLAD := {"eyes": "happy", "mouth": "grin", "brow_r": 0.5, "blush": 0.4}
const PULLING := {"eyes": "squeeze", "mouth": "teeth", "brow_a": 0.8, "blush": 1.0, "sweat": 1.0}
const HOLDING := {"eyes": "sclera", "mouth": "teeth", "brow_a": 0.6, "blush": 0.7, "sweat": 0.6}
const SLIPPING := {"eyes": "wide", "mouth": "wavy", "brow_a": -0.6, "brow_r": 0.8, "sweat": 1.0, "blush": 0.5}
const UPSET := {"eyes": "wide", "mouth": "o", "brow_r": 1.0}

var k: Node3D
var _now := 0.0
## uid -> {from, to, t, reach, off (Ding gegen den Gebenden), rot, done}
var gives := {}
## Das laufende Tauziehen, wie man es sieht: {} oder {uid, taker, holder, t, x (−1 … 1, federt), v, force [zieht, hält], seen}
var tug := {}
## uid -> {win, lose, t, off, rot}
var wins := {}
## Eigene Emotes
var _own := ""
var _own_t := 0.0
var _own_len := 0.0
## Hinderungsgründe (Möbel, Wände) für einen Schritt aufeinander zu: "wer" -> Meter
var _room := {}


# ================================================================ Einstiegspunkte

## Meldungen von kitchen._event(): extra = „wer|wem|uid“
func event(what: String, extra: String) -> void:
	var p := extra.split("|")
	if p.size() < 3 or not k.items.has(int(p[2])):
		return
	var a := int(p[0])
	var b := int(p[1])
	var uid := int(p[2])
	if not k._present(a) or not k._present(b):
		return
	var it: Dictionary = k.items[uid]
	var node: Node3D = it["node"]
	if what == "give":
		wins.erase(uid)
		var d := _flat(base(b) - base(a)).length()
		gives[uid] = {"from": a, "to": b, "t": 0.0, "reach": lerpf(REACH[0], REACH[1], clampf((d - 1.2) / 1.3, 0.0, 1.0)),
			"off": node.global_position - _body(a), "rot": node.global_basis.get_rotation_quaternion(), "done": false}
		_measure(a, b)
		_measure(b, a)
	elif what == "tugwin":
		gives.erase(uid)
		wins[uid] = {"win": a, "lose": b, "t": 0.0, "off": node.global_position - _body(a), "rot": node.global_basis.get_rotation_quaternion(),
			"glad": false, "laugh": false}
		tug = {}
		k.sfx.play("throw", node.global_position)
		if a == k.my_id:
			k.sfx.play("good")
		for who in [a, b]:
			var s := scout(who)
			if s != null:
				s.stop_emote()
		var s := scout(b)
		if s != null:
			s.bubble("drop", 1.0, 0.5, 0.8)
		if b == k.my_id:
			k.player._dip_v -= 0.35


## Jedes Bild zuerst: Wo stehen die anderen, wohin schauen sie, und was tun sie gerade miteinander?
func people(delta: float) -> void:
	_now += delta
	_own_t += delta
	if _own != "" and _own_t > _own_len:
		_own = ""
	if not _own in ["bow", "laugh"]:
		# anderes Emote mitten in der Verbeugung: der Blick richtet sich weich wieder auf
		k.player.nod = move_toward(k.player.nod, 0.0, delta * 1.6)
	for id in k.peers:
		_walk(k.peers[id], delta)
	_tick_gives(delta)
	_tick_tug(delta)
	_tick_wins(delta)
	for id in k.peers:
		_show(id, k.peers[id], delta)


## Nach holding.move(): das Ding ist an seinem gewöhnlichen Platz; ist es gerade zwischen zwei Leuten, kommt es dorthin.
func item(uid: int, it: Dictionary) -> void:
	var node: Node3D = it["node"]
	if gives.has(uid):
		_move_give(gives[uid], it, node)
	elif not tug.is_empty() and tug["uid"] == uid:
		_move_tug(it, node)
	elif wins.has(uid):
		_move_win(wins[uid], it, node)


## Wohin fasst Hand h von `who`? {} = holding.gd entscheidet wie sonst.
func hand(who: int, h: int) -> Dictionary:
	for uid in gives:
		var g: Dictionary = gives[uid]
		if who == g["to"] or who == g["from"]:
			var out := _give_hand(g, uid, who, h)
			if not out.is_empty():
				return out
	if not tug.is_empty() and (who == tug["taker"] or who == tug["holder"]):
		return _tug_hand(who, h)
	for uid in wins:
		var w: Dictionary = wins[uid]
		if who == w["lose"] and w["t"] < 0.3 and k.items.has(uid):
			# eben noch festgehalten: die Hände greifen kurz ins Leere
			return _grab(who, h, _body(who) + _dir(who, w["win"]) * (0.5 if _own_body(who) else 0.36) + Vector3(0, _height(who, w["win"]) + 0.05, 0),
				_dir(w["win"], who), "tug", 0.1, 0.05)
	if who == k.my_id and _own != "":
		return _own_hand(h)
	return NONE


## Emote: bei den anderen macht es die Figur, ich sehe meine eigenen Hände.
func emote(who: int, id: String, phrase: String) -> void:
	if who == k.my_id:
		_own = id
		_own_t = 0.0
		_own_len = {"wave": 1.5, "clap": 1.8, "thumbs": 1.4, "laugh": 1.8, "bow": 1.5, "hungry": 1.9}.get(id, 1.2)
		return
	var p: Dictionary = k.peers[who]
	(p["scout"] as Scout).play_emote(id)
	p["said"] = 0.0
	var l: Label3D = p["say"]
	l.text = phrase
	l.modulate = UIIcons.SUN_LIGHT
	l.outline_modulate = UIIcons.INK


## Jemand grüßt `whom`: seine Figur schaut her und nickt freundlich.
func greeted(whom: int, by: int) -> void:
	if k.peers.has(whom):
		var p: Dictionary = k.peers[whom]
		p["glad"] = 1.2
		p["to"] = by
		p["to_t"] = 1.6


## Neue Figur: Namensschild und Sprechtext, beide immer im Bild (siehe _signs)
func add_person(id: int, name: String) -> void:
	var p: Dictionary = k.peers[id]
	var s: Scout = p["scout"]
	var tag := World.label(s, name, Vector3(0, 2.05, 0), 0.0022)
	tag.name = "NameTag"
	var say := World.label(s, "", Vector3(0, 2.3, 0), 0.0031)
	say.visible = false
	for l: Label3D in [tag, say]:
		l.top_level = true
		l.no_depth_test = false
	s.tidy_feet = true
	p.merge({"tag": tag, "say": say, "said": 10.0, "way": [], "at": p["pos"], "at_yaw": p["yaw"], "at_pitch": 0.0, "pitch": 0.0,
		"lunge": Vector3.ZERO, "lunge_v": Vector3.ZERO, "want": Vector3.ZERO, "face": 0.0, "to": 0, "to_t": 0.0, "lean": 0.0, "lean_goal": 0.0,
		"glad": 0.0, "look": {}, "extra": {"rig": Vector3.ZERO, "hip": Vector3.ZERO, "chest": Vector3.ZERO, "head": Vector3.ZERO}, "down": 0.0, "tight": 0.0, "tight_goal": 0.0,
		"nod": 0.0, "fresh": true})
	s.extra = p["extra"]


# ================================================================ Die anderen: gehen, drehen, schauen

## Aus zehn Meldungen in der Sekunde wird ein gleichmäßiger Weg: gezeigt wird, was kurz vorher war, dazwischen eine glatte Kurve.
func _walk(p: Dictionary, delta: float) -> void:
	var way: Array = p["way"]
	var pos: Vector3 = p["pos"]
	var last: Array = way[-1] if not way.is_empty() else []
	if last.is_empty() or pos.distance_to(last[1]) > 1.5:
		# neu da oder weit versetzt: gleich dort
		way.clear()
		way.append([_now, pos, p["yaw"], p["pitch"]])
		p["at"] = pos
		p["at_yaw"] = p["yaw"]
		p["at_pitch"] = p["pitch"]
	elif pos != last[1] or p["yaw"] != last[2] or p["pitch"] != last[3]:
		var gap: float = _now - float(last[0])
		var at := _now
		if gap > 0.25:
			# stand bisher (dann kommt keine Meldung): die Bewegung beginnt erst eine Meldung vor dieser
			way.append([_now - 0.1, last[1], last[2], last[3]])
		else:
			# die Laufzeit im Netz schwankt, abgeschickt wird im Takt
			at = maxf(float(last[0]) + 0.1 + (gap - 0.1) * 0.35, float(last[0]) + 0.03)
		way.append([at, pos, p["yaw"], p["pitch"]])
	var t := _now - DELAY
	while way.size() > 3 and float(way[2][0]) <= t:
		way.pop_front()
	var goal: Vector3 = way[-1][1]
	var yaw: float = way[-1][2]
	var pitch: float = way[-1][3]
	for i in range(way.size() - 1, 0, -1):
		if t < float(way[i][0]):
			var a: Array = way[i - 1]
			var b: Array = way[i]
			var span := maxf(float(b[0]) - float(a[0]), 0.001)
			var u := clampf((t - float(a[0])) / span, 0.0, 1.0)
			var before: Array = way[i - 2] if i > 1 else a
			var after: Array = way[i + 1] if i + 1 < way.size() else b
			goal = (a[1] as Vector3).cubic_interpolate_in_time(b[1], before[1], after[1], u, span,
				minf(float(before[0]) - float(a[0]), -0.001), maxf(float(after[0]) - float(a[0]), span + 0.001)) if i > 1 and i + 1 < way.size() \
				else (a[1] as Vector3).lerp(b[1], u)
			yaw = lerp_angle(a[2], b[2], u)
			pitch = lerpf(a[3], b[3], u)
	var e := 1.0 - exp(-22.0 * delta)
	p["at"] = (p["at"] as Vector3).lerp(goal, e)
	p["at_yaw"] = lerp_angle(p["at_yaw"], yaw, 1.0 - exp(-16.0 * delta))
	p["at_pitch"] = lerpf(p["at_pitch"], pitch, 1.0 - exp(-12.0 * delta))
	p["want"] = Vector3.ZERO
	p["lean_goal"] = 0.0
	p["look"] = NONE
	p["to_t"] = float(p["to_t"]) - delta
	p["tight"] = move_toward(p["tight"], p["tight_goal"], delta * 5.0)
	p["tight_goal"] = 0.0


func _show(id: int, p: Dictionary, delta: float) -> void:
	var s: Scout = p["scout"]
	# Schritt aufeinander zu oder zurück: gedämpfte Feder, läuft weich an und kommt weich an
	var left := minf(delta, 0.1)
	while left > 0.0:
		var d := minf(left, 1.0 / 60.0)
		left -= d
		p["lunge_v"] += ((p["want"] - p["lunge"]) * 150.0 - p["lunge_v"] * 23.0) * d
		p["lunge"] += p["lunge_v"] * d
	var before := s.position
	var yaw_before := s.rotation.y
	s.position = p["at"] + p["lunge"] + p.get("step", Vector3.ZERO)
	var facing: bool = p["to_t"] > 0.0 and k._present(p["to"])
	p["face"] = lerpf(p["face"], 1.0 if facing else 0.0, 1.0 - exp(-9.0 * delta))
	var yaw: float = p["at_yaw"]
	if float(p["face"]) > 0.01 and k._present(p["to"]):
		var d := _flat(base(p["to"]) - base(id))
		if d.length() > 0.1:
			yaw = lerp_angle(yaw, atan2(-d.x, -d.z), p["face"])
	s.rotation.y = yaw
	if delta > 0.0:
		s.speed = before.distance_to(s.position) / delta if not p["fresh"] else 0.0
		s.turn_rate = lerpf(s.turn_rate, clampf(angle_difference(yaw_before, yaw) / delta, -6.0, 6.0) if not p["fresh"] else 0.0, 1.0 - exp(-10.0 * delta))
	p["fresh"] = false
	# Blick: beim Miteinander zum anderen, sonst dorthin, wohin er schaut
	s.look_target = _eyes(p["to"]) if facing else Vector3.INF
	p["lean"] = lerpf(p["lean"], p["lean_goal"], 1.0 - exp(-13.0 * delta))
	p["glad"] = maxf(float(p["glad"]) - delta, 0.0)
	p["nod"] = maxf(float(p["nod"]) - delta, 0.0)
	var lean: float = p["lean"]
	var x: Dictionary = p["extra"]
	var nod := sin(float(p["nod"]) * TAU / 0.42) * 0.2 * smoothstep(0.0, 0.3, p["nod"])
	x["hip"] = Vector3(lean * 0.5, 0, 0)
	x["chest"] = Vector3(lean * 0.45, 0, 0)
	x["head"] = Vector3(-lean * 0.5 + nod + (0.0 if facing else clampf(float(p["at_pitch"]) * 0.65, -0.5, 0.45)), 0, 0)
	x["rig"] = Vector3(0, -absf(lean) * 0.1, lean * 0.16)
	var look: Dictionary = p["look"]
	if look.is_empty() and float(p["glad"]) > 0.0:
		look = GLAD
	s.face_override = look
	_signs(p, s, delta)


## Name und Satz über dem Kopf. Steht man so nah, dass sie oben aus dem Bild fielen, rutschen sie auf den Hut herunter.
func _signs(p: Dictionary, s: Scout, delta: float) -> void:
	var tag: Label3D = p["tag"]
	var say: Label3D = p["say"]
	p["said"] = float(p["said"]) + delta
	var said: float = p["said"]
	var talks := said < 2.6
	tag.visible = s.visible
	say.visible = s.visible and talks
	if not s.visible:
		return
	var cam: Camera3D = k.get_viewport().get_camera_3d()
	if cam == null:
		return
	var head := s.position + Vector3(0, 2.08, 0)
	var way := (cam.global_position - head) * Vector3(1, 0, 1)
	# von nahem vor dem Hut, sonst steckte die Schrift darin, wenn sie herunterrutscht
	head += way.normalized() * minf(0.36, way.length() * 0.4) * (1.0 - smoothstep(2.4, 3.4, way.length()))
	# in der Ferne wächst sie mit, damit man sie auch quer durch den Raum liest
	var local := cam.to_local(head)
	var deep := maxf(-local.z, 0.3)
	var far := clampf(deep / 3.2, 0.34, 2.4)
	var line := 0.21 * far
	var top := local.y + (line * 1.5 if talks else 0.08 * far)
	var down := clampf(top - 0.83 * deep * tan(deg_to_rad(cam.fov) * 0.5), 0.0, 0.7)
	p["down"] = lerpf(p["down"], down, 1.0 - exp(-9.0 * delta)) if delta > 0.0 else down
	var at := head - cam.global_basis.y * float(p["down"])
	tag.global_position = at
	tag.scale = Vector3.ONE * far
	if talks:
		# springt auf, bleibt, schrumpft weg
		var pop := ScoutBubbles._ease_back(clampf(said / 0.24, 0.0, 1.0)) * (1.0 - smoothstep(2.3, 2.6, said))
		say.scale = Vector3.ONE * far * maxf(pop, 0.02)
		say.global_position = at + cam.global_basis.y * (line + 0.012 * sin(said * 5.0))


## 0 … 1: so fest sitzt die Hand einer Figur am Ding (sonst schwingt der Arm mit seinen Federn nach und das Ding schwebt voraus)
func tight(who: int) -> float:
	return k.peers[who]["tight"]


# ================================================================ Geben

func _tick_gives(delta: float) -> void:
	for uid in gives.keys():
		var g: Dictionary = gives[uid]
		g["t"] += delta
		var t: float = g["t"]
		var a: int = g["from"]
		var b: int = g["to"]
		var ok: bool = k.items.has(uid) and k._present(a) and k._present(b)
		if ok:
			var it: Dictionary = k.items[uid]
			# (auf den anderen Geräten kommt der neue Besitzer etwas später an als die Meldung)
			ok = not it["busy"] and (it["holder"] == b or (it["holder"] == a and t < 0.6))
		if not ok or t > float(g["reach"]) + BOTH + FETCH:
			gives.erase(uid)
			continue
		_turn_to(a, b, 0.5)
		_tight(a)
		_tight(b)
		_turn_to(b, a, 0.5)
		if t < float(g["reach"]) + BOTH:
			var m := _meet(a, b)
			_step(a, m[2])
			_step(b, m[3])
			_lean(a, -0.12)
			_lean(b, -0.1)
		elif not g["done"]:
			g["done"] = true
			_nod(a)
			_nod(b, 0.12)
		if t > float(g["reach"]):
			_glad(a, 0.9)
			_glad(b, 0.9)
		elif k.peers.has(a):
			k.peers[a]["look"] = GLAD


## Wo treffen sich zwei? [Ort bei a, Ort bei b, Schritt von a, Schritt von b] – die Orte sind gleich, wenn die Arme reichen.
func _meet(a: int, b: int) -> Array:
	var pa := base(a)
	var pb := base(b)
	var dir := _dir(a, b)
	var d := _flat(pb - pa).length()
	var ra := OWN_NEAR if _own_body(a) else ARM
	var rb := OWN_NEAR if _own_body(b) else ARM
	var need := d - ra - rb
	if need > 0.0:
		var more := minf(need * 0.5, OWN_FAR - OWN_NEAR)
		if _own_body(a):
			ra += more
			need -= more
		if _own_body(b):
			rb += more
			need -= more
	var sa := 0.0
	var sb := 0.0
	if _own_body(a):
		sb = _may(b, need)
	elif _own_body(b):
		sa = _may(a, need)
	else:
		sa = _may(a, need * 0.5)
		sb = _may(b, need - sa)
		sa = _may(a, need - sb)
	var y := _height(a, b)
	var qa := pa + dir * (sa + ra) + Vector3(0, y, 0)
	var qb := pb - dir * (sb + rb) + Vector3(0, y, 0)
	return [qa, qb, sa, sb]


func _move_give(g: Dictionary, it: Dictionary, node: Node3D) -> void:
	var t: float = g["t"]
	var r: float = g["reach"]
	it["landed"] = true
	var a: int = g["from"]
	var home := node.global_transform
	var m := _meet(a, g["to"])
	var up := Vector3(0, float(it["h"]) * 0.5 * float(it.get("vs", 1.0)), 0)
	var qa: Vector3 = m[0] - up
	var qb: Vector3 = m[1] - up
	var gap := qa.distance_to(qb)
	var at: Vector3
	var rot: Quaternion = g["rot"]
	var upright := _upright(rot)
	if t < r:
		# hinstrecken: kurz ausholen, dann weich zum anderen
		var e := smoothstep(0.0, 1.0, t / r)
		at = (_body(a) + (g["off"] as Vector3)).lerp(qa, e) + Vector3(0, sin(e * PI) * 0.05, 0)
		rot = rot.slerp(upright, e)
	elif t < r + BOTH:
		# beide halten es: das Gewicht wechselt die Hand; reichen die Arme nicht, fliegt es das letzte Stück
		var u := (t - r) / BOTH
		at = qa.lerp(qb, smoothstep(0.15, 0.85, u)) + Vector3(0, sin(u * PI) * (gap * 0.35 - 0.022 * (1.0 - clampf(gap * 5.0, 0.0, 1.0))), 0)
		rot = upright
	else:
		var u := clampf((t - r - BOTH) / FETCH, 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		at = qb.lerp(home.origin, e) + Vector3(0, sin(e * PI) * 0.04, 0)
		rot = upright.slerp(home.basis.get_rotation_quaternion(), e)
	node.global_transform = Transform3D(Basis(rot), at)


func _give_hand(g: Dictionary, uid: int, who: int, h: int) -> Dictionary:
	if not k.items.has(uid):
		return {}
	var it: Dictionary = k.items[uid]
	var grip: Dictionary = k.holding._grip(it)
	var two: bool = grip["kind"] == "two"
	if h == 0 and not two:
		return {}
	var t: float = g["t"]
	var r: float = g["reach"]
	var node: Node3D = it["node"]
	if who == g["from"]:
		if t > r + BOTH * 0.8:
			return {}
		var out: Dictionary = k.holding._on_item(who, h, node.global_transform, grip, it.get("vs", 1.0), 1.0)
		out["key"] = uid
		out["away"] = false
		out["keep"] = true
		return out
	# wer bekommt: Hand schon unterwegs, fasst von seiner Seite zu und behält es dann wie sonst
	if t > r + BOTH:
		return {}
	if t < 0.06:
		return {}
	var s: float = it.get("vs", 1.0)
	var m := _meet(g["from"], who)
	var mid := node.global_transform * Vector3(0, float(it["h"]) * 0.5 * s, 0)
	var at := (m[1] as Vector3).lerp(mid, smoothstep(r * 0.5, r, t))
	if at.distance_to(m[1]) > 0.3:
		at = m[1]
	var back := _dir(g["from"], who)
	return _grab(who, h, at, back, "give%d" % uid, _half(it, back) * 0.8, float(it["w"]) * 0.4 if two else 0.0)


# ================================================================ Tauziehen

func _tick_tug(delta: float) -> void:
	var now: Dictionary = k.tug
	if now.is_empty() or not k.items.has(now["uid"]) or not k._present(now["taker"]) or not k._present(now["holder"]) or wins.has(now["uid"]) \
			or k.items[now["uid"]]["busy"]:
		tug = {}
		return
	var a: int = now["taker"]
	var b: int = now["holder"]
	var counts: Array = now.get("n", [0, 0])
	if tug.is_empty() or tug["uid"] != now["uid"] or tug["taker"] != a:
		var node: Node3D = k.items[now["uid"]]["node"]
		gives.erase(now["uid"])
		tug = {"uid": now["uid"], "taker": a, "holder": b, "t": 0.0, "x": -0.7, "v": 0.0, "force": [0.0, 0.0], "seen": counts.duplicate(),
			"start": node.global_transform, "turned": false, "measure": 0.0}
		var s := scout(b)
		if s != null:
			s.stop_emote()
			s.bubble("exclaim", 0.9, 0.5)
	tug["t"] += delta
	tug["measure"] -= delta
	if tug["measure"] <= 0.0:
		tug["measure"] = 0.4
		_measure(a, b)
		_measure(b, a)
	# jeder Zug ist ein Ruck: das Ding springt, der Körper legt sich hinein
	for i in 2:
		var fresh: int = int(counts[i]) - int(tug["seen"][i])
		if fresh > 0:
			tug["force"][i] = 1.0
			tug["v"] += (9.0 if i == 0 else -9.0) * minf(fresh, 2)
			tug["seen"][i] = counts[i]
			k.sfx.play("step", k.items[tug["uid"]]["node"].global_position, 0.2)
		tug["force"][i] = maxf(float(tug["force"][i]) - delta * 2.6, 0.0)
	var left := minf(delta, 0.1)
	while left > 0.0:
		var d := minf(left, 1.0 / 60.0)
		left -= d
		tug["v"] += ((float(now["v"]) - float(tug["x"])) * 110.0 - float(tug["v"]) * 11.0) * d
		tug["x"] = clampf(float(tug["x"]) + float(tug["v"]) * d, -1.25, 1.25)
	var m := _tug_spot()
	_step(a, m[1])
	_step(b, m[2])
	for i in 2:
		var who: int = a if i == 0 else b
		_turn_to(who, b if i == 0 else a, 0.3)
		_tight(who)
		var good: float = tug["x"] * (1.0 if i == 0 else -1.0)
		var f: float = tug["force"][i]
		# hinten hineinhängen, beim Zug noch mehr; wer verliert, wird nach vorn gezogen
		_lean(who, 0.3 + 0.32 * f + 0.12 * good)
		if k.peers.has(who):
			k.peers[who]["look"] = UPSET if i == 1 and tug["t"] < 0.3 else (PULLING if f > 0.35 else (SLIPPING if good < -0.3 else HOLDING))
	_look_there(delta)


## Wo ist das Ding gerade? [Mitte, Schritt des Ziehenden, Schritt des Haltenden]
func _tug_spot() -> Array:
	var a: int = tug["taker"]
	var b: int = tug["holder"]
	var pb := base(b)
	var dir := _dir(b, a)
	var d := _flat(base(a) - pb).length()
	var x: float = tug["x"] * TRAVEL * 0.5
	# von b aus gemessen
	var c := d * 0.5
	if _own_body(b):
		c = 0.8
	elif _own_body(a):
		c = d - 0.8
	c += x
	var half: float = tug.get("half", 0.05)
	var sa := 0.0
	var sb := 0.0
	# zurückgelehnt sind die Schultern weiter hinten: die Füße stehen näher dran
	if not _own_body(a):
		sa = _may(a, d - c - half - 0.27)
	if not _own_body(b):
		sb = _may(b, c - half - 0.27)
	var free_a := d - c - half - sa
	var free_b := c - half - sb
	# Tisch dazwischen: das Ding bleibt bei dem, der es hat
	if not _own_body(b) and free_b > 0.45:
		c -= free_b - 0.45
	elif _own_body(b) and free_a > 0.6:
		c += minf(free_a - 0.6, 0.15)
	return [pb + dir * c + Vector3(0, _height(a, b) + 0.02, 0), sa, sb]


func _move_tug(it: Dictionary, node: Node3D) -> void:
	it["landed"] = true
	var m := _tug_spot()
	var dir := _dir(tug["holder"], tug["taker"])
	var s: float = it.get("vs", 1.0)
	var size: Vector3 = k.holding._grip(it)["size"]
	# der Länge nach zwischen beiden: jeder hat ein Ende
	var from: Transform3D = tug["start"]
	var longest := maxf(size.x, size.z)
	var tall := size.y > longest * 1.5
	var l := from.basis.y if tall else (from.basis.x if size.x >= size.z else from.basis.z)
	var along := dir * (1.0 if l.dot(dir) >= 0.0 else -1.0)
	if tall or longest > maxf(minf(size.x, size.z), size.y) * 1.6:
		# mir nicht mit dem Ende ins Gesicht: das ferne Ende zeigt nach oben, so erkennt man es
		var mine := _own_body(tug["holder"])
		if mine or _own_body(tug["taker"]):
			along = ((dir if mine else -dir) * 0.6 + Vector3.UP * (0.85 if tall else 0.4)).normalized()
		elif tall:
			along = (along * 0.86 + Vector3.UP * 0.5).normalized()
	var side := along.cross(dir.cross(Vector3.UP)).normalized()
	if side.y < 0.0:
		side = -side
	var b: Basis
	if tall:
		b = Basis(side, along, side.cross(along))
	elif size.x >= size.z:
		b = Basis(along, side, along.cross(side))
	else:
		b = Basis(side.cross(along), side, along)
	var t: float = tug["t"]
	var strain: float = float(tug["force"][0]) + float(tug["force"][1])
	var wob := Basis(dir, sin(t * 19.0) * 0.07 * (0.4 + strain)) * Basis(dir.cross(Vector3.UP).normalized(), sin(t * 13.0) * 0.05 - float(tug["v"]) * 0.03)
	b = wob * b
	tug["half"] = _half_of(size, b, dir) * s
	var mid: Vector3 = m[0] + Vector3(0, sin(t * 23.0) * 0.006 * (0.5 + strain), 0)
	var goal := Transform3D(b, mid - b * Vector3(0, size.y * 0.5 * s, 0))
	var e := smoothstep(0.0, 0.26, t)
	node.global_transform = Transform3D(Basis(from.basis.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), e)), from.origin.lerp(goal.origin, e))
	tug["mid"] = node.global_transform * Vector3(0, size.y * 0.5 * s, 0)


func _tug_hand(who: int, h: int) -> Dictionary:
	if not tug.has("mid") or not k.items.has(tug["uid"]):
		return {}
	var mine := _dir(tug["holder"], tug["taker"]) * (1.0 if who == tug["taker"] else -1.0)
	var wide: float = clampf(float(k.items[tug["uid"]]["w"]) * 0.25, 0.03, 0.09)
	if _own_body(who):
		# von beiden Seiten, damit man selbst sieht, worum man zieht
		return _grab(who, h, tug["mid"] + Vector3(0, -0.025, 0), mine, "tug", float(tug["half"]) * 0.7, _half(k.items[tug["uid"]], mine.cross(Vector3.UP)) + 0.028)
	return _grab(who, h, tug["mid"], mine, "tug", float(tug["half"]) * 0.8, wide)


## Wen man von der Seite oder von hinten zieht, der dreht sich einmal sanft dorthin: sonst merkt er nur den Balken.
func _look_there(delta: float) -> void:
	if tug["turned"] or not (_own_body(tug["taker"]) or _own_body(tug["holder"])):
		return
	var other: int = tug["holder"] if _own_body(tug["taker"]) else tug["taker"]
	var d := _flat(base(other) - base(k.my_id))
	var off := angle_difference(k.player.rotation.y, atan2(-d.x, -d.z))
	var nod := -0.3 - float(k.player.pitch)
	if (absf(off) < 0.3 and absf(nod) < 0.4) or tug["t"] > 1.0:
		tug["turned"] = true
		return
	var e := 1.0 - exp(-6.5 * delta)
	if absf(off) > 0.12:
		k.player.rotate_y(off * e)
	if absf(nod) > 0.25:
		k.player.pitch += nod * e
		k.player.camera.rotation.x = k.player.pitch


# ================================================================ Gewonnen

func _tick_wins(delta: float) -> void:
	for uid in wins.keys():
		var w: Dictionary = wins[uid]
		w["t"] += delta
		var t: float = w["t"]
		var a: int = w["win"]
		var b: int = w["lose"]
		if t > 3.0 or not k._present(a) or not k._present(b) or not k.items.has(uid):
			wins.erase(uid)
			continue
		var it: Dictionary = k.items[uid]
		if it["busy"] or not (it["holder"] == a or (it["holder"] == b and t < 0.6)):
			w["t"] = maxf(t, WIN_END)
		_turn_to(b, a, 0.3)
		if t < WIN_END:
			_tight(a)
			_turn_to(a, b, 0.3)
		# der Verlierer purzelt einen Schritt zurück und lacht dann
		if t < 0.5:
			_step(b, _may(b, -0.34))
			_lean(b, 0.55 * (1.0 - smoothstep(0.12, 0.42, t)))
			if k.peers.has(b):
				k.peers[b]["look"] = UPSET
		_step(a, _may(a, -0.12) if t < 0.4 else 0.0)
		if t > 0.12 and not w["glad"]:
			w["glad"] = true
			var s := scout(a)
			if s != null:
				s.play_emote("cheer")
		if t > 0.55 and not w["laugh"]:
			w["laugh"] = true
			var s := scout(b)
			if s != null and s.emote_playing() == "":
				s.play_emote("laugh" if (uid + b) % 2 == 0 else "clap")


func _move_win(w: Dictionary, it: Dictionary, node: Node3D) -> void:
	var t: float = w["t"]
	if t >= WIN_END:
		return
	it["landed"] = true
	var who: int = w["win"]
	var home := node.global_transform
	var top: Vector3
	var s: float = it.get("vs", 1.0)
	if _own_body(who):
		# hoch ins Bild, einmal stolz schütteln
		top = home.origin + k.player.global_basis * Vector3(-0.07, 0.15 + sin(t * 15.0) * 0.022, -0.05)
	else:
		var sc := scout(who)
		var hold: Dictionary = k.holding._grip(it)
		# am Rumpf festgemacht: hüpft und schwankt mit
		top = sc.body_point(Vector3(0, 1.05, -0.42) if hold["kind"] == "two" else Vector3(0.36, 1.3, -0.06)) \
			+ Vector3(0, -float((hold["at"] as Vector3).y) * s + (0.04 if hold["kind"] == "palm" else 0.0), 0)
	var from: Vector3 = _body(who) + (w["off"] as Vector3)
	var at: Vector3
	var rot := (w["rot"] as Quaternion).slerp(home.basis.get_rotation_quaternion(), smoothstep(0.0, 0.3, t))
	if t < WIN_UP:
		var u := t / WIN_UP
		at = from.lerp(top, 1.0 - pow(1.0 - u, 2.2)) + Vector3(0, sin(u * PI) * 0.06, 0)
	else:
		at = top.lerp(home.origin, smoothstep(0.85, WIN_END, t))
	node.global_transform = Transform3D(Basis(rot), at)


# ================================================================ Eigene Emotes (vor der Kamera)

func _own_hand(h: int) -> Dictionary:
	var p = k.player
	var busy: bool = k.held_by(k.my_id) != 0
	var two: bool = busy and k.holding._grip(k.items[k.held_by(k.my_id)])["kind"] == "two"
	if two or (busy and h == 1):
		return {}
	# eine Hand genügt: die rechte, oder die linke, wenn rechts etwas ist
	var one := 0 if busy else 1
	var t := _own_t
	var rot: Basis
	var at: Vector3
	var bend := 0.15
	var thumb := false
	match _own:
		"wave":
			if h != one:
				return {}
			rot = Basis.from_euler(Vector3(1.35, 0.0, 0.1 + sin(t * 12.0) * 0.4))
			at = Vector3(0.24, -0.13 + 0.02 * absf(sin(t * 12.0)), -0.5)
		"clap":
			var c := 0.5 + 0.5 * cos(t * 17.0)
			rot = Basis(Vector3.UP, 1.35 - c * 0.35) * Basis(Vector3.RIGHT, 0.85)
			at = Vector3(0.06 + c * 0.1, -0.22, -0.42)
		"thumbs":
			if h != one:
				return {}
			var pop := ScoutBubbles._ease_back(clampf(t / 0.3, 0.0, 1.0))
			rot = Basis(Vector3.UP, 0.75) * Basis(Vector3.BACK, -PI / 2.0 + 0.15) * Basis(Vector3.RIGHT, 0.1)
			at = Vector3(0.17, -0.3 + 0.13 * pop, -0.46)
			bend = 2.3
			thumb = true
		"laugh":
			# hält sich den Bauch
			rot = Basis.from_euler(Vector3(0.5, 0.95, -0.55))
			at = Vector3(0.17, -0.3 + absf(sin(t * 14.0)) * 0.022, -0.4)
			bend = 0.5
			p.nod = 0.05 * absf(sin(t * 14.0)) * (1.0 - smoothstep(_own_len - 0.3, _own_len, t))
		"bow":
			var down := smoothstep(0.1, 0.5, t) * (1.0 - smoothstep(_own_len - 0.5, _own_len, t))
			p.nod = -0.42 * down
			if h != one:
				return {}
			rot = Basis.from_euler(Vector3(0.75, 1.2, -0.3))
			at = Vector3(0.13, -0.23, -0.38)
			bend = 0.3
		"hungry":
			var a := t * 7.0
			rot = Basis.from_euler(Vector3(0.35, 1.05, -0.5))
			at = Vector3(0.15 + cos(a) * 0.035, -0.29 + sin(a) * 0.025 * (1.0 if h == 1 else -1.0), -0.4)
			bend = 0.35
		_:
			return {}
	at.x *= p._narrow()
	if h == 0:
		at.x = -at.x
		var q := rot.get_rotation_quaternion()
		rot = Basis(Quaternion(q.x, -q.y, -q.z, q.w))
	return {"xf": p.camera.global_transform * Transform3D(rot, at), "bend": bend, "key": "emote_" + _own, "secs": 0.2, "thumb": thumb}


# ================================================================ Hilfen

func scout(who: int) -> Scout:
	return k.peers[who]["scout"] if k.peers.has(who) else null


func _own_body(who: int) -> bool:
	return not k.peers.has(who)


## Wo jemand steht (ohne den Schritt, den die Figur gerade zum anderen macht)
func base(who: int) -> Vector3:
	return k.peers[who]["at"] if k.peers.has(who) else k.player.global_position


func _body(who: int) -> Vector3:
	return scout(who).position if k.peers.has(who) else k.player.global_position


func _eyes(who: int) -> Vector3:
	return scout(who).position + Vector3(0, 1.3, 0) if k.peers.has(who) else k.player.camera.global_position


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func _dir(a: int, b: int) -> Vector3:
	var d := _flat(base(b) - base(a))
	return d.normalized() if d.length() > 0.05 else -k.player.global_basis.z


## Höhe der Hände: mit mir so hoch, dass ich es gut sehe
func _height(a: int, b: int) -> float:
	return 1.17 if _own_body(a) or _own_body(b) else 0.9


func _step(who: int, metres: float) -> void:
	if k.peers.has(who):
		var p: Dictionary = k.peers[who]
		p["want"] = _dir(who, p["to"]) * metres


func _turn_to(who: int, other: int, seconds: float) -> void:
	if k.peers.has(who):
		k.peers[who]["to"] = other
		k.peers[who]["to_t"] = seconds


func _tight(who: int) -> void:
	if k.peers.has(who):
		k.peers[who]["tight_goal"] = 1.0


func _lean(who: int, back: float) -> void:
	if k.peers.has(who):
		k.peers[who]["lean_goal"] = back


func _glad(who: int, seconds: float) -> void:
	if k.peers.has(who):
		k.peers[who]["glad"] = maxf(k.peers[who]["glad"], seconds)


func _nod(who: int, later := 0.0) -> void:
	if k.peers.has(who):
		k.peers[who]["nod"] = 0.84 + later


## Wie weit darf die Figur auf den anderen zugehen, ohne in einem Möbel zu stehen?
func _measure(who: int, to: int) -> void:
	if not k.peers.has(who):
		return
	var dir := _dir(who, to)
	var free := [1.3, 0.4]
	for i in 2:
		var from := base(who) + Vector3(0, 0.45, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * (1.6 if i == 0 else -0.7), World.L_SOLID | World.L_PLAYER)
		q.exclude = [k.player.get_rid()]
		var hit: Dictionary = k.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			free[i] = clampf(from.distance_to(hit["position"]) - 0.26, 0.0, free[i])
	_room[who] = free


func _may(who: int, metres: float) -> float:
	var free: Array = _room.get(who, [0.5, 0.2])
	return clampf(metres, -float(free[1]), float(free[0]))


func _upright(q: Quaternion) -> Quaternion:
	var y := Basis(q).y
	return Quaternion(y, Vector3.UP) * q if y.dot(Vector3.UP) > -0.99 else Quaternion()


## Halbe Dicke eines Dings in Richtung dir
func _half(it: Dictionary, dir: Vector3) -> float:
	return _half_of(k.holding._grip(it)["size"], (it["node"] as Node3D).global_basis.orthonormalized(), dir) * float(it.get("vs", 1.0))


func _half_of(size: Vector3, b: Basis, dir: Vector3) -> float:
	var l := Vector3(absf(b.x.dot(dir)), absf(b.y.dot(dir)), absf(b.z.dot(dir)))
	return 0.5 * minf(minf(size.x / maxf(l.x, 0.01), size.y / maxf(l.y, 0.01)), size.z / maxf(l.z, 0.01))


## Hand h von `who` fasst ein Ding mit der Mitte `at` von seiner Seite (back zeigt vom Ding zu ihm), wide = halber Abstand der Hände
func _grab(who: int, h: int, at: Vector3, back: Vector3, key: String, half: float, wide: float) -> Dictionary:
	# rechts von `who`, der zum Ding schaut
	var side := (-back).cross(Vector3.UP) * (1.0 if h == 1 else -1.0)
	var p := at + back * half + side * wide
	if not _own_body(who):
		return {"touch": p + back * 0.025, "open": false, "away": false, "key": key}
	var from: Vector3 = k.player.shoulder(h)
	p = from + (p - from).limit_length(1.05)
	return {"xf": k.player.over(h, p, 0.012), "bend": 1.3, "key": key, "secs": 0.16}
