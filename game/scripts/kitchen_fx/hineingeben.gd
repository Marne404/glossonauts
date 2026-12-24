extends Node
## Festes hineingeben (Schüssel, Teller, Pfanne, Blech): Die Hand trägt die Zutat darüber und kippt, die Stücke rutschen
## nacheinander heraus, fallen, hüpfen einmal und bleiben genau da liegen, wo sie im Gericht liegen (Dish.loose).
##
## Läuft auf jedem Gerät für sich (Ereignis "put", siehe kitchen.gd); den Spielstand ändert nur der Host, wenn das
## erste Stück ankommt. Solange Stücke unterwegs sind, zeigt das gebaute Gericht diese Zutat noch nicht: shown().
## Danach ersetzt sie das fertig gebaute Gericht, ohne dass man es sieht. Abbrechen geht jederzeit: cancel().

const Ing := preload("res://scripts/ingredients.gd")
const Items := preload("res://scripts/items.gd")
const Dish := preload("res://scripts/dish.gd")
const World := preload("res://scripts/world.gd")

## Tragen, bis das erste Stück rutscht, und wie lange eins fällt (Sekunden)
const CARRY := 0.32
const FIRST := 0.32
const FALL := 0.24
const SETTLE := 0.2
const BACK := 0.3
const TILT := 1.05
## So viele Stücke hört man höchstens
const HEARD := 4
## Je Zutat, wenn es anders ist: gap = Abstand zwischen zwei Stücken, all = alle zusammen, hop = Hüpfer (m), spin = Drall,
## apart = in so viele Häufchen zerfällt Geriebenes, sound = Klang
const LOOK := {
	"psomi": {"gap": 0.2, "hop": 0.007, "spin": 0.0, "sound": "put"},
	"tyri": {"hop": 0.005, "spin": 0.0, "apart": 14, "all": 0.45},
	"feta": {"hop": 0.007, "spin": 0.0},
	"zymi": {"hop": 0.0, "spin": 0.0, "sound": "put"},
	"skordo": {"apart": 9},
	"angouri": {"apart": 12},
	"patata": {"all": 0.45, "spin": 0.8},
	"kerasi": {"gap": 0.1}, "fraoula": {"gap": 0.06},
}
## Der Teig: wann er auseinandergeht (nach dem Aufkommen) und wie lange, in drei sanften Schüben
const SPREAD := 0.9
const LID := 0.34

var k: Node3D
var flights: Array[Flight] = []
## Das Gericht wird gerade nur ausgetauscht (kein Hüpfer, kein Plumps in _refresh_bowl)
var quiet := false


class Piece:
	var node: Node3D
	var goal: Transform3D       # im Gericht
	var src: Transform3D        # im gehaltenen Ding
	var hidden := false         # kommt erst beim Herausrutschen zum Vorschein
	var off := 0.0              # wann es rutscht
	var from: Transform3D       # wo es losging (im Gericht)
	var lip: Vector3
	var land: Transform3D
	var spin: Vector3
	var state := 0              # 0 in der Hand, 1 fällt, 2 setzt sich, 3 liegt


class Flight:
	var who := 0
	var uid := 0
	var id := ""
	var item: Node3D            # das Ding in der Hand
	var vessel: Node3D          # Pfanne/Blech oder null (Tisch)
	var root: Node3D            # hier liegen die Stücke, gleich ausgerichtet wie der Inhalt des Gefäßes
	var base: Vector3
	var t := 0.0
	var grab: Transform3D
	var back: Vector3           # zum Spieler hin (waagerecht)
	var down: Vector3           # dorthin kippt es: nach links und etwas zum Spieler, so sieht man, was herausrutscht
	var half := 0.07
	var carry := CARRY
	var first := FIRST
	var high := 0.0
	var pieces: Array[Piece] = []
	var rest: Array = []        # [MeshInstance3D, Lage, Mitte]: was in der Hand weniger wird
	var shrink := 1.0           # so groß sind die Stücke im Gericht, verglichen mit denen in der Hand
	var keeps := false          # Teller oder Schüssel bleibt in der Hand
	var last := 0.0
	var landed := 0
	var landed_at := -1.0
	var calm_at := -1.0         # alles liegt
	var told := false
	var gone := false           # das Ding ist weg
	var seen := false           # der Spielstand kennt es schon
	var lost := false           # weg, bevor etwas ankam, oder das Gericht ist wieder leer (von vorn): alles wegräumen
	var lid: Node3D
	var lid_open: Transform3D
	var lid_shut: Transform3D
	var lift_from := 0.0        # Brot kommt zuletzt: was schon da liegt, hüpft hoch
	var lifts := false
	var dough: Node3D
	var ball: Node3D
	var pat: Node3D
	var wob := Vector2.ZERO
	var wob_v := Vector2.ZERO


# ---------------------------------------------------------------- was kitchen.gd wissen muss

## Was das gebaute Gericht zeigen soll: alles bis auf das, was noch fällt. vessel = Node von Pfanne/Blech oder null.
func shown(vessel: Node3D, inside: Dictionary) -> Dictionary:
	if flights.is_empty():
		return inside
	var out := inside
	for f in flights:
		if f.vessel == vessel and (inside.has(f.id) or f.lid != null):
			if out == inside:
				out = inside.duplicate()
			out.erase(f.id)
			if f.lid != null:
				out["no_lid"] = 0
	return out


func falling(vessel: Node3D, id := "") -> bool:
	return flights.any(func(f): return f.vessel == vessel and (id == "" or f.id == id))


## Muss Pfanne/Blech neu gebaut werden, wenn sein Inhalt von `old` zu `now` wird? (nicht, solange das Neue noch fällt)
func differs(vessel: Node3D, old: Dictionary, now: Dictionary) -> bool:
	return shown(vessel, old).keys() != shown(vessel, now).keys()


## Alles abbrechen (anderes Rezept, von vorn): nichts bleibt liegen.
func cancel() -> void:
	for f in flights:
		_clear(f)
		if k.online_role != "client" and k.items.has(f.uid):
			k._remove_item(f.uid)
	flights.clear()


# ---------------------------------------------------------------- Anfang

func start(who: int, uid: int, vuid: int, id: String) -> void:
	if not k.items.has(uid) or (vuid != 0 and not k.items.has(vuid)):
		return
	var it: Dictionary = k.items[uid]
	var f := Flight.new()
	f.who = who
	f.uid = uid
	f.id = id
	f.item = it["node"]
	f.vessel = k.items[vuid]["node"] if vuid else null
	it["holder"] = 0
	it["busy"] = true
	it["put"] = true
	f.grab = f.item.global_transform
	# was dann alles darin ist: Fertiges, was andere gerade hineingeben, und dies
	var inside: Dictionary = (k.items[vuid]["in"] if vuid else k.done).duplicate()
	for other in flights:
		if other.vessel == f.vessel:
			inside[other.id] = other.who
	inside[id] = who
	f.root = Node3D.new()
	f.root.set_meta("put_root", true)
	if f.vessel != null:
		f.vessel.add_child(f.root)
		f.root.position.y = 0.013 if k.items[vuid]["id"] == "tigani" else 0.004
	else:
		k.pantry.add_child(f.root)
		f.root.position = k.bowl_contents.position
	f.base = f.root.position
	var eye: Vector3 = k._player_pos(who)
	f.back = (eye - f.root.global_position) * Vector3(1, 0, 1)
	f.back = f.back.normalized() if f.back.length() > 0.05 else Vector3.BACK
	f.down = (f.back.cross(Vector3.UP) + f.back * 0.42).normalized()
	if who != k.my_id:
		# Figuren haben kurze Arme: das Ding bleibt auf ihrer Seite, sie kippen es von sich weg
		f.down = (f.back.cross(Vector3.UP) * 0.35 - f.back).normalized()
		f.carry = CARRY + 0.16
		f.first = FIRST + 0.1
		f.high = -0.05
	var vname: String = k.items[vuid]["id"] if vuid else ""
	_make_pieces(f, it, Dish.loose(k.recipe(), vname, inside, id))
	if vname == "tigani" and inside.has("psomi"):
		_make_lid(f, vname, inside)
	flights.append(f)
	if f.lid != null:
		k._restyle(k.items[vuid])
	k.holding.guide_item(who, uid, f.last + 0.12 + (BACK if f.keeps else 0.0), {"pose": "grip"})
	set_process(true)


func _make_pieces(f: Flight, it: Dictionary, list: Array) -> void:
	var look: Dictionary = LOOK.get(f.id, {})
	# das Ding in der Hand aus einzelnen Teilen statt aus einem Guss
	var old: Node3D = it["visual"]
	var d: Dictionary = Ing.ITEMS[f.id]
	var vis := Items.model(d["cut_model"] if it["cut"] else d["model"], d["size"])
	vis.scale = old.scale
	f.item.add_child(vis)
	it["visual"] = vis
	old.queue_free()
	f.half = clampf(float(it["w"]) * 0.5, 0.04, 0.1)
	var have: Array = []
	for m in vis.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).mesh != null:
			have.append([m, _within(m, vis)])
	have.sort_custom(func(a, b): return (a[1] as Transform3D).origin.y > (b[1] as Transform3D).origin.y)
	if f.id == "zymi":
		_make_dough(f, have, list)
	var nodes: Array = []
	for n in list:
		if n is MultiMeshInstance3D:
			nodes.append_array(_clumps(n, int(look.get("apart", 10)) / (1 if list.size() == 1 else 2)))
		else:
			nodes.append(n)
	# Stücke, die es in der Hand schon gibt, fangen genau dort an; die übrigen kommen dahinter hervor
	var used: Array = []
	var fresh: Array[Piece] = []
	var ready: Array[Piece] = []
	for i in nodes.size():
		var p := Piece.new()
		p.node = nodes[i]
		p.goal = p.node.transform
		var mi: Node = p.node if p.node is MeshInstance3D else null
		if mi == null:
			for m in p.node.find_children("*", "MeshInstance3D", true, false):
				mi = m
				break
		var from := {}
		if mi != null:
			for h in have:
				if not h[0] in used and (h[0] as MeshInstance3D).mesh == (mi as MeshInstance3D).mesh:
					from = {"m": h[0], "xf": h[1]}
					break
		if not from.is_empty():
			used.append(from["m"])
			(from["m"] as MeshInstance3D).visible = false
			p.src = (from["xf"] as Transform3D) * _within(mi, p.node).affine_inverse()
			f.shrink = p.goal.basis.get_scale().y / p.src.basis.get_scale().y
			ready.append(p)
		else:
			p.hidden = true
			p.node.visible = false
			var spot := Vector3(sin(i * 2.4) * 0.4, 0.3, cos(i * 1.7) * 0.4) * float(it["w"])
			p.src = Transform3D(p.goal.basis.scaled(Vector3.ONE * 0.35), Vector3(spot.x * 0.6, float(it["h"]) * 0.35, spot.z * 0.6))
			fresh.append(p)
		p.node.set_meta("of", null)
		f.root.add_child(p.node)
	for h in have:
		if h[0] in used or h[0] == f.ball:
			continue
		if f.id in ["feta", "zymi"]:
			f.keeps = true
		else:
			var mi: MeshInstance3D = h[0]
			f.rest.append([mi, mi.transform, mi.get_aabb().get_center()])
	f.pieces.append_array(fresh)
	f.pieces.append_array(ready)
	var n := f.pieces.size()
	var gap: float = look.get("gap", clampf(float(look.get("all", 0.36)) / maxf(n, 1), 0.012, 0.085))
	for i in n:
		var p := f.pieces[i]
		p.off = f.first + gap * i
		p.spin = Vector3(sin(i * 3.1), 0.4 * sin(i * 1.3), cos(i * 2.3)) * float(look.get("spin", 2.2))
		_carry_piece(f, p, vis)
	f.last = f.first + gap * maxi(n - 1, 0)


## Lage eines Nodes in einem seiner Eltern
func _within(node: Node3D, top: Node3D) -> Transform3D:
	var xf := Transform3D()
	var n: Node = node
	while n != top:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## Geriebenes und Krümel (ein MultiMesh) in Häufchen zerlegen, die nacheinander fallen
func _clumps(all: MultiMeshInstance3D, count: int) -> Array:
	var mm := all.multimesh
	var groups := []
	for g in count:
		groups.append([])
	for i in mm.instance_count:
		var at := mm.get_instance_transform(i).origin
		var ring := 0 if Vector2(at.x, at.z).length() < 0.055 else 1
		var inner := count / 3
		var turn := fposmod(atan2(at.z, at.x) / TAU, 1.0)
		var g := int(turn * inner) if ring == 0 else inner + int(turn * (count - inner))
		groups[mini(g, count - 1)].append(i)
	var out := []
	for g in groups:
		if g.is_empty():
			continue
		var mid := Vector3.ZERO
		for i in g:
			mid += mm.get_instance_transform(i).origin / g.size()
		var part := MultiMesh.new()
		part.transform_format = MultiMesh.TRANSFORM_3D
		part.mesh = mm.mesh
		part.instance_count = g.size()
		for j in g.size():
			var xf := mm.get_instance_transform(g[j])
			xf.origin -= mid
			part.set_instance_transform(j, xf)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = part
		mi.material_override = all.material_override
		mi.cast_shadow = all.cast_shadow
		mi.transform = all.transform * Transform3D(Basis(), mid)
		out.append(mi)
	all.free()
	return out


## Toast: Das Brot sind zwei Scheiben. Liegt schon Belag da, hüpft er hoch und eine Scheibe rutscht darunter;
## kommt der Belag zuletzt, klappt der Deckel zu.
func _make_lid(f: Flight, vname: String, inside: Dictionary) -> void:
	var lid: Node3D = Dish.loose(k.recipe(), vname, inside, "lid")[0]
	if f.id == "psomi":
		# die zweite Scheibe aus der Hand
		var p := Piece.new()
		p.node = lid
		p.goal = lid.transform
		var first := f.pieces[0]
		for m in f.rest:
			var mesh: Node = lid.find_children("*", "MeshInstance3D", true, false)[0]
			(m[0] as MeshInstance3D).visible = false
			p.src = _within(m[0], k.items[f.uid]["visual"]) * _within(mesh, lid).affine_inverse()
		f.rest.clear()
		p.off = first.off + 0.2
		f.pieces.append(p)
		f.last = p.off
		f.root.add_child(lid)
		_carry_piece(f, p, k.items[f.uid]["visual"])
		f.lifts = inside.size() > 1
	elif inside.has("salami") and inside.has("tyri"):
		f.lid = lid
		f.lid_shut = lid.transform
		f.root.add_child(lid)
		var before := inside.duplicate()
		before.erase(f.id)
		var open: Node3D = Dish.loose(k.recipe(), vname, before, "lid")[0]
		f.lid_open = open.transform
		open.free()
		lid.transform = f.lid_open


## Teig: Die Kugel fällt aufs Blech, wird flach gedrückt und geht rund auseinander.
func _make_dough(f: Flight, have: Array, list: Array) -> void:
	f.dough = list.pop_back()
	f.root.add_child(f.dough)
	f.dough.visible = false
	for h in have:
		if (h[0] as MeshInstance3D).mesh == Items.form("dough").mesh:
			f.ball = h[0]
	var p := Piece.new()
	p.node = MeshInstance3D.new()
	(p.node as MeshInstance3D).mesh = (f.ball as MeshInstance3D).mesh
	p.src = _within(f.ball, k.items[f.uid]["visual"])
	p.goal = Transform3D(p.src.basis, Vector3(0, 0.049, 0))
	f.ball.visible = false
	p.off = f.first
	f.root.add_child(p.node)
	f.pieces.append(p)
	f.pat = Node3D.new()
	f.root.add_child(f.pat)


# ---------------------------------------------------------------- jedes Bild

func _process(delta: float) -> void:
	for i in range(flights.size() - 1, -1, -1):
		var f := flights[i]
		if not is_instance_valid(f.root) or (f.vessel != null and not is_instance_valid(f.vessel)):
			_clear(f)
			flights.remove_at(i)
			continue
		_tick(f, delta)
		if _inside(f).has(f.id):
			f.seen = true
		elif f.seen:
			f.lost = true
		# beim Mitspieler kommt der Spielstand etwas später an
		if f.lost or (f.calm_at >= 0.0 and f.gone and (f.seen or f.t > f.calm_at + 1.5)):
			_finish(f, i)
	if flights.is_empty():
		set_process(false)


func _inside(f: Flight) -> Dictionary:
	if f.vessel == null:
		return k.done
	var uid: int = f.vessel.get_meta("uid")
	return k.items[uid]["in"] if k.items.has(uid) else {}


func _tick(f: Flight, delta: float) -> void:
	f.t += delta
	var vis: Node3D = null
	if not f.gone:
		if is_instance_valid(f.item) and k.items.has(f.uid):
			_move_item(f)
			vis = k.items[f.uid]["visual"] if not f.gone else null
		else:
			f.gone = true
			f.lost = not f.told or not _inside(f).has(f.id)
	var out := 0
	for p in f.pieces:
		if p.state == 0:
			if f.t >= p.off or vis == null:
				_let_go(f, p, vis)
			else:
				_carry_piece(f, p, vis)
		if p.state > 0:
			out += 1
			_fall(f, p)
	if vis != null and not f.rest.is_empty():
		# was in der Hand liegt, wird mit jedem Stück weniger und rutscht zur Kante
		var s := maxf(1.0 - smoothstep(f.first - 0.02, f.last + 0.03, f.t), 0.001)
		for r in f.rest:
			var mi: MeshInstance3D = r[0]
			mi.visible = s > 0.02
			mi.transform = (r[1] as Transform3D) * Transform3D(Basis.from_scale(Vector3.ONE * sqrt(s)), (r[2] as Vector3) * (1.0 - sqrt(s)))
	if f.lifts:
		_lift(f)
	var busy := out < f.pieces.size() or f.pieces.any(func(p): return p.state < 3)
	if f.dough != null and f.landed_at >= 0.0:
		busy = _spread(f) or busy
	if f.lid != null and f.landed >= f.pieces.size():
		busy = _shut_lid(f) or busy
	_wobble(f, delta)
	if not busy and f.calm_at < 0.0:
		f.calm_at = f.t


## Das Ding: hinübertragen, kippen, mit leerer Hand (oder leerem Teller) zurück
func _move_item(f: Flight) -> void:
	var right := f.back.cross(Vector3.UP) * -1.0
	var a := smoothstep(f.first - 0.15, f.first + 0.06, f.t) * TILT + smoothstep(f.first, f.last + 0.1, f.t) * 0.25
	var home := f.last + 0.1
	var tip := f.root.global_position - f.down * (0.045 + f.half * 0.62) + f.back * 0.03 + Vector3(0, _height(f) + f.high + f.half * 0.8, 0)
	var axis := Vector3.UP.cross(f.down)
	var turn := Basis(axis, a)
	var b := Basis(f.grab.basis.get_rotation_quaternion())
	if f.t < home:
		var u := clampf(f.t / f.carry, 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		var jog := sin((f.t - f.first) * 34.0) * 0.004 if f.t > f.first and f.t < f.last else 0.0
		f.item.global_transform = Transform3D(turn * b, f.grab.origin.lerp(tip, e) + Vector3(0, sin(u * PI) * 0.05 + jog, 0))
		return
	var w := (f.t - home) / BACK
	if w >= 1.0 or not f.keeps:
		f.gone = true
		f.item.visible = false
		if k.online_role != "client":
			k._remove_item(f.uid)
		return
	var e := w * w * (3.0 - 2.0 * w)
	var to := tip + f.back * 0.3 + right * 0.12 - Vector3(0, 0.12, 0)
	if f.who == k.my_id:
		# der leere Teller verschwindet mit der Hand unten aus dem Bild
		to = k.player.camera.to_global(Vector3(0.3, -0.62, -0.4))
	f.item.global_transform = Transform3D(Basis(axis, a * (1.0 - e)) * b, tip.lerp(to, e))
	(k.items[f.uid]["visual"] as Node3D).scale = Vector3.ONE * maxf(1.0 - smoothstep(0.6, 1.0, w), 0.01)


## Kante, über die es rutscht: so hoch über dem Boden des Gefäßes
func _height(f: Flight) -> float:
	if f.vessel != null:
		return 0.13
	return 0.17 if k.recipe()["dish"] == "bowl" else 0.12


func _carry_piece(f: Flight, p: Piece, vis: Node3D) -> void:
	if p.hidden:
		return
	var src := p.src
	if f.shrink < 1.0:
		# eine große Frucht wird zu mehreren kleinen: sie schrumpft, während die anderen aus ihr kommen
		var s := lerpf(1.0, f.shrink, smoothstep(f.first - 0.05, f.last, f.t))
		src = Transform3D(src.basis * s, src.origin)
	p.node.global_transform = vis.global_transform * src


func _let_go(f: Flight, p: Piece, vis: Node3D) -> void:
	var inv := f.root.global_transform.affine_inverse()
	if vis != null:
		if p.hidden:
			p.node.global_transform = vis.global_transform * p.src
			p.node.visible = true
		else:
			_carry_piece(f, p, vis)
	p.hidden = false
	p.from = p.node.transform
	p.state = 1
	p.off = f.t
	var left := inv.basis * f.down
	# über die Kante und dann fast senkrecht hinunter
	p.lip = p.from.origin + left * 0.05 + Vector3(0, -0.012, 0)
	var to := p.goal.origin
	var under := Vector3(p.lip.x, to.y, p.lip.z)
	var slip := 0.0 if p.spin == Vector3.ZERO else 0.3
	p.land = Transform3D(p.goal.basis, to.lerp(under, slip) + Vector3(0, 0.004, 0))
	if slip > 0.0:
		p.land.basis = Basis.from_euler(p.spin * 0.12) * p.goal.basis


func _fall(f: Flight, p: Piece) -> void:
	if p.state == 3:
		return
	var u := (f.t - p.off) / FALL
	if p.state == 1:
		if u < 1.0:
			var e := u * (0.45 + 0.55 * u)
			var at := p.from.origin.lerp(p.lip, e).lerp(p.lip.lerp(p.land.origin, e), e)
			p.node.transform = _mix(p.from, p.land, minf(u * 1.15, 1.0), at, p.spin * sin(u * PI))
			return
		p.state = 2
		p.off += FALL
		_landed(f, p)
	var s := (f.t - p.off) / SETTLE
	if s >= 1.0:
		p.state = 3
		p.node.transform = p.goal
		return
	var hop: float = LOOK.get(f.id, {}).get("hop", 0.014)
	var e2 := 1.0 - (1.0 - s) * (1.0 - s)
	p.node.transform = _mix(p.land, p.goal, e2, p.land.origin.lerp(p.goal.origin, e2) + Vector3(0, sin(s * PI) * hop, 0), Vector3.ZERO)


func _mix(a: Transform3D, b: Transform3D, t: float, at: Vector3, spin: Vector3) -> Transform3D:
	var q := a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), t)
	var turn := Basis(q)
	if spin != Vector3.ZERO:
		turn = Basis.from_euler(spin) * turn
	return Transform3D(turn * Basis.from_scale(a.basis.get_scale().lerp(b.basis.get_scale(), t)), at)


func _landed(f: Flight, p: Piece) -> void:
	var n := f.pieces.size()
	var nth := f.landed
	f.landed += 1
	if f.landed_at < 0.0:
		f.landed_at = f.t
	var at := p.node.global_position
	if nth % maxi(ceili(float(n) / HEARD), 1) == 0:
		k.sfx.play(LOOK.get(f.id, {}).get("sound", "plop"), at, 0.16, -3.0 if nth == 0 else -7.0)
	# das Gefäß gibt dort nach, wo es trifft
	var weight := 0.55 / sqrt(n)
	f.wob_v += Vector2(p.goal.origin.x, p.goal.origin.z).limit_length(0.08) * 16.0 * weight + Vector2(0.12, 0.0) * weight
	if not f.told:
		f.told = true
		if k.online_role != "client":
			if f.vessel == null:
				k._added(f.who, f.id)
			else:
				k._added_to_vessel(f.who, f.vessel.get_meta("uid"), f.id)


## Schüssel oder Pfanne wackelt ganz leicht nach
func _wobble(f: Flight, delta: float) -> void:
	f.wob_v += (-f.wob * 420.0 - f.wob_v * 13.0) * minf(delta, 0.033)
	f.wob += f.wob_v * minf(delta, 0.033)
	_lean(f, f.wob.limit_length(0.05))


func _lean(f: Flight, v: Vector2) -> void:
	var rot := Vector3(v.y, 0, -v.x)
	f.root.rotation = rot
	if f.vessel == null:
		k.bowl_contents.rotation = Vector3(rot.x, k.bowl_contents.rotation.y, rot.z)
		(k.world.dishes[k.recipe()["dish"]]["node"] as Node3D).rotation = rot
	else:
		var uid: int = f.vessel.get_meta("uid")
		if k.items.has(uid) and is_instance_valid(k.items[uid]["visual"]):
			(k.items[uid]["visual"] as Node3D).rotation = rot


# ---------------------------------------------------------------- Besonderes

## Brot zuletzt: der Belag hüpft hoch, die Scheibe rutscht darunter
func _lift(f: Flight) -> void:
	var first := f.pieces[0]
	var t0 := f.first - 0.02
	var up := Dish.TOAST_BREAD * 0.92
	var u := clampf((f.t - t0) / (FALL + 0.16), 0.0, 1.0)
	var y := up * smoothstep(0.0, 0.5, u) + sin(u * PI) * 0.07
	if first.state >= 2 and u >= 1.0:
		y = up
	var uid: int = f.vessel.get_meta("uid")
	if k.items.has(uid):
		var inner: Node3D = (k.items[uid]["visual"] as Node3D).get_node_or_null("inside")
		if inner != null:
			inner.position.y = f.base.y + y
	for other in flights:
		if other != f and other.vessel == f.vessel:
			other.root.position.y = other.base.y + y


func _shut_lid(f: Flight) -> bool:
	if f.lid_shut == f.lid.transform:
		return false
	if f.calm_at < 0.0 and f.lift_from == 0.0:
		f.lift_from = f.t
	var u := clampf((f.t - f.lift_from) / LID, 0.0, 1.0)
	if u >= 1.0:
		f.lid.transform = f.lid_shut
		k.sfx.play("put", f.lid.global_position, 0.1, -5.0)
		f.wob_v += Vector2(0.3, -0.3)
		return true
	var e := u * u * (1.6 - 0.6 * u)
	var at := f.lid_open.origin.lerp(f.lid_shut.origin, e) + Vector3(0, sin(u * PI) * 0.045, 0)
	f.lid.transform = _mix(f.lid_open, f.lid_shut, e, at, Vector3.ZERO)
	return true


func _spread(f: Flight) -> bool:
	var u := clampf((f.t - f.landed_at) / SPREAD, 0.0, 1.0)
	var ball := f.pieces[0]
	if u >= 1.0:
		f.dough.transform.basis = Basis()
		ball.node.visible = false
		return false
	if f.pat.position == Vector3.ZERO:
		f.pat.position = Vector3(0, 0.1, 0)
		k.holding.guide(f.who, f.pat, SPREAD - 0.06, {"hand": 0, "at": Vector3.ZERO})
	# drei Schübe: drücken, etwas nachgeben
	var n := minf(floorf(u * 3.0), 2.0)
	var v := u * 3.0 - n
	var push := (n + 1.0 - pow(1.0 - minf(v * 1.7, 1.0), 2.0) * 1.0) / 3.0
	# Die Kugel sinkt zum Fladen zusammen; der runde Boden wächst in ihr und kommt mit seinem Rand hervor
	var wide := lerpf(0.35, 1.0, pow(push, 1.3)) * (1.0 + 0.025 * sin(minf(v * 1.7, 1.0) * PI))
	f.dough.visible = true
	f.dough.transform.basis = Basis.from_scale(Vector3(wide, lerpf(1.6, 1.0, push), wide))
	var g := ball.goal.basis.get_scale()
	var low := lerpf(1.0, 0.04, pow(push, 0.7))
	var fat := lerpf(1.0, 1.8, push)
	ball.node.visible = true
	ball.node.transform = Transform3D(Basis.from_scale(Vector3(g.x * fat, g.y * low, g.z * fat)), Vector3(0, 0.004 + 0.045 * low, 0))
	var top := 0.012 + 0.092 * low
	f.pat.position = Vector3(cos(n * 2.1 + 2.0) * 0.045 * n, top + 0.045 * pow(absf(v * 2.0 - 0.8), 2.0), sin(n * 2.1 + 2.0) * 0.045 * n)
	return true


# ---------------------------------------------------------------- Ende

func _finish(f: Flight, i: int) -> void:
	flights.remove_at(i)
	var lift := f.lifts
	var vessel := f.vessel
	_clear(f)
	if lift:
		for other in flights:
			if other.vessel == vessel:
				other.base.y += Dish.TOAST_BREAD * 0.92
	quiet = true
	if vessel == null:
		k._refresh_bowl()
	elif k.items.has(int(vessel.get_meta("uid"))):
		k._restyle(k.items[int(vessel.get_meta("uid"))])
	quiet = false


func _clear(f: Flight) -> void:
	if is_instance_valid(f.root):
		if f.vessel == null or is_instance_valid(f.vessel):
			_lean(f, Vector2.ZERO)
		f.root.queue_free()
		f.root.visible = false
