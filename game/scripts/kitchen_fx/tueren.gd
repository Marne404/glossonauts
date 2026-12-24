extends Node
## Bewegung aller Türen: Kühlschrank, Schubladen, Schränke und Zimmertüren (Ofenklappe, Schalter und Hahn: world.gd).
## Der Zustand (doors[i]["is_open"]) gilt sofort und kommt vom Host; hier läuft auf jedem Gerät nur das Aussehen:
## Federn statt fester Kurven, so kann man jederzeit umkehren (doppelt geklickt, von vorn) und nichts springt.
##  - Niemand wird geschoben: Das Blatt hält vor jeder Figur an und wartet. Wer selbst klickt, macht weich Platz
##    (nur am eigenen Gerät); steht jemand anderes lange im Weg, tut er es auch.
##  - Zimmertüren gehen zu der Seite auf, auf der niemand steht (pick_side, entscheidet der Host).
##  - Verschlossen: goldenes Schloss an der Stange. Frisch aufgeschlossen: Schlüssel, Schloss fällt, Tür steht einladend
##    einen Spalt offen und winkt ab und zu.

const World := preload("res://scripts/world.gd")
const Items := preload("res://scripts/items.gd")
const Shapes := preload("res://scripts/shapes.gd")
const Rooms := preload("res://scripts/rooms.gd")

## Je Art: w = Tempo der Feder, z = Dämpfung (1 = kein Überschwingen), wait = bis das Blatt losgeht (die Hand ist dann am Griff),
## ramp = weiches Anfahren, past = so weit zieht es beim Zumachen über die Null hinaus (es kommt mit Schwung an), back = Abprallen
const MOVES := {
	"fridge": {"open": {"w": 8.6, "z": 0.8, "wait": 0.19, "ramp": 0.12}, "close": {"w": 7.6, "z": 0.95, "wait": 0.1, "ramp": 0.22, "past": 0.1, "back": 0.0}},
	"drawer": {"open": {"w": 11.0, "z": 0.82, "wait": 0.1, "ramp": 0.12}, "close": {"w": 10.5, "z": 1.0, "wait": 0.09, "ramp": 0.12, "past": 0.035, "back": 0.0}},
	"cupboard": {"open": {"w": 10.5, "z": 0.56, "wait": 0.09, "ramp": 0.12}, "close": {"w": 9.5, "z": 0.85, "wait": 0.08, "ramp": 0.14, "past": 0.16, "back": 0.3}},
	"room": {"open": {"w": 8.2, "z": 0.78, "wait": 0.12, "ramp": 0.16}, "close": {"w": 7.6, "z": 0.92, "wait": 0.1, "ramp": 0.2, "past": 0.1, "back": 0.0}},
}
## Halbe Breite einer Figur und Abstand, den das Blatt hält
const BODY := 0.3
const GAP := 0.05
## So lange wartet eine Tür auf jemand anderen, bis auch der Platz macht, und so lange höchstens (dann geht sie durch)
const PATIENCE := 0.9
const GIVE_UP := 2.6
## Spalt einer frisch aufgeschlossenen Tür (Anteil der ganzen Öffnung)
const PEEK := 0.13
const GOLD := Color("ffc02a")
const GOLD_DARK := Color("d98a10")

class Leaf:
	var i := 0
	var kind := ""
	var node: Node3D
	var frame: Node3D            # Bezug (Elternknoten)
	var home := Vector3.ZERO     # Schublade: Lage zu
	var closed := 0.0
	var span := 0.0
	var arm := Vector3.RIGHT     # Richtung vom Scharnier zum freien Rand (im Node)
	var length := 1.0            # ab Scharnier, Weltmaß
	var front := 0.05            # Dicke auf der Seite nach +z bzw. -z des Blatts
	var rear := 0.05
	var bodies: Array[StaticBody3D] = []
	var lights: Array[OmniLight3D] = []
	var light_max: Array[float] = []
	var bars: Array[MeshInstance3D] = []   # Druckstangen der Zimmertür: [Seite +z, Seite -z]
	var handle: Array = []                 # was beim Ansehen leuchtet
	var press := 0.0
	var press_side := 0
	var loose: Array[Node3D] = []          # was darin wackelt
	var loose_at: Array[Transform3D] = []
	var x := 0.0                 # 0 = zu, 1 = offen
	var v := 0.0
	var goal := 0.0
	var open := false
	var t := 9.0                 # seit dem letzten Klick
	var busy := false
	var said := true             # Geräusch dieser Bewegung schon gespielt
	var stopped := true          # hat den Anschlag beim Öffnen schon gespürt
	var there := true            # angekommen (es wackelt höchstens noch etwas nach): weicht niemandem mehr
	var by := 0
	var stuck := 0.0
	var ghost := false           # geht durch (niemand macht Platz)
	var wob := 0.0               # Wackeln des Inhalts
	var wob_v := 0.0
	var shake := 9.0             # seit dem letzten Rütteln

var k: Node3D
var leaves: Array[Leaf] = []
var _by_door := {}
## Raum -> {"node", "bow", "key", "leaf", "side", "state", "t", "swing", "swing_v"}
var locks := {}
var _was_synced := false
var _mist: CPUParticles3D
var _glitter: CPUParticles3D
var _step := Vector3.ZERO        # wie man gerade Platz macht
var _excepted: Leaf = null
var _shape := BoxShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()


func setup(kitchen: Node3D) -> void:
	k = kitchen
	name = "Tueren"
	# vor den Dingen (kitchen.gd) und Händen: beide folgen der Tür noch im selben Bild
	process_priority = -2
	for i in k.world.doors.size():
		_add(i)
	k.world.mover = self
	_mist = _make_mist()
	add_child(_mist)
	_glitter = _make_glitter()
	add_child(_glitter)
	for key in k.house.room_door:
		_add_lock(key)


func _add(i: int) -> void:
	var d: Dictionary = k.world.doors[i]
	var entry: Dictionary = d["nodes"][0]
	var l := Leaf.new()
	l.i = i
	l.node = entry["node"]
	l.frame = l.node.get_parent()
	l.closed = entry["closed"]
	l.span = float(entry["open"]) - l.closed
	if d["type"] == "drawer":
		l.kind = "drawer"
	elif d.has("room"):
		l.kind = "room"
	elif d["name"] == "το ψυγείο":
		l.kind = "fridge"
	elif d["name"] == "το ντουλάπι":
		l.kind = "cupboard"
	else:
		return
	l.home = l.node.position
	for c in l.node.get_children():
		if c is StaticBody3D and c.get_meta("kind", "") == "door":
			l.bodies.append(c)
	var box := _box_of(l.bodies[0])
	var s := l.node.global_basis.get_scale().x
	if l.kind != "drawer":
		l.arm = Vector3(signf(box.get_center().x), 0, 0)
		l.length = maxf(absf(box.position.x), absf(box.end.x)) * s
		l.front = maxf(box.end.z, 0.0) * s
		l.rear = maxf(-box.position.z, 0.0) * s
	if l.kind == "fridge":
		# Angeklickt wird auch der Griff, anstoßen kann man nur am Blatt selbst (0,5 dick, davor ragt der Griff heraus)
		l.front = 0.5 * s
		l.bodies[0].collision_layer = World.L_DOOR
		var wall := World.solid(l.node, Vector3(box.size.x, box.size.y, 0.5), Vector3(box.get_center().x, box.get_center().y, 0.25), "", World.L_PLAYER)
		l.bodies.append(wall)
	for n in d["show"]:
		if n is OmniLight3D:
			l.lights.append(n)
			l.light_max.append((n as OmniLight3D).light_energy * 1.7)
	match l.kind:
		"room":
			_split_bars(l)
			l.handle = l.bars.duplicate()
		"cupboard":
			l.handle = l.node.get_children().filter(func(c): return c is MeshInstance3D and c.mesh is SphereMesh)
		"drawer":
			l.handle = [l.node.get_child(1)]
	leaves.append(l)
	_by_door[i] = l


func _box_of(body: StaticBody3D) -> AABB:
	for c in body.get_children():
		if c is CollisionShape3D and c.shape is BoxShape3D:
			var size: Vector3 = (c.shape as BoxShape3D).size
			return AABB(body.position + c.position - size * 0.5, size)
	return AABB()


## Die Zimmertür ist ein Guss: die beiden Druckstangen herauslösen, damit sie sich eindrücken lassen.
static var _door_parts := {}
func _split_bars(l: Leaf) -> void:
	var look: Node3D = null
	for m in l.node.find_children("*", "MeshInstance3D", true, false):
		look = m
	if look == null:
		return
	if _door_parts.is_empty():
		var tools := {"leaf": SurfaceTool.new(), "front": SurfaceTool.new(), "back": SurfaceTool.new()}
		var mats := {}
		for p in Items.parts(World.R + "door_A.gltf"):
			var c: Vector3 = (p["aabb"] as AABB).get_center()
			var part := "leaf" if absf(c.z) < 0.05 else ("front" if c.z > 0.0 else "back")
			(tools[part] as SurfaceTool).append_from(p["mesh"], 0, Transform3D())
			mats[part] = (p["mesh"] as ArrayMesh).surface_get_material(0)
		for part in tools:
			(tools[part] as SurfaceTool).index()
			var m: ArrayMesh = (tools[part] as SurfaceTool).commit()
			m.surface_set_material(0, mats[part])
			_door_parts[part] = m
	(look as MeshInstance3D).mesh = _door_parts["leaf"]
	for part in ["front", "back"]:
		var bar := MeshInstance3D.new()
		bar.mesh = _door_parts[part]
		look.add_child(bar)
		l.bars.append(bar)


## Was in Kühlschranktür und Schubladen steht, wackelt mit (kitchen.gd ruft es auf, sobald die Vorräte da sind)
func stock(looks: Dictionary) -> void:
	for l in leaves:
		l.loose.clear()
		l.loose_at.clear()
		for id in looks:
			var look: Node3D = looks[id]
			if l.node.is_ancestor_of(look):
				l.loose.append(look)
				l.loose_at.append(look.transform)


# ---------------------------------------------------------------- Anstoßen (world.gd, holding.gd, kitchen.gd)

func moves(i: int) -> bool:
	return _by_door.has(i)


## Ist diese Tür (noch) einen Spalt offen? Dann bleibt der Raum dahinter sichtbar (house.gd).
func ajar(i: int) -> bool:
	return _by_door.has(i) and (_by_door[i] as Leaf).x > 0.004


## Wo man anfasst: [Node, Punkt darin] oder [] (dann weiß es holding.gd selbst)
func grip(i: int, eye: Vector3) -> Array:
	if not _by_door.has(i):
		return []
	var l: Leaf = _by_door[i]
	var here := l.node.to_local(eye)
	if l.x > 0.5 and l.kind in ["fridge", "cupboard"]:
		# offen: man fasst das Blatt am freien Rand, auf der Seite, die man sieht
		var box := _box_of(l.bodies[-1])
		var y := clampf(l.node.to_local(Vector3(0, 1.15, 0)).y, box.position.y + box.size.y * 0.3, box.end.y - 0.06)
		return [l.node, Vector3((box.end.x - 0.07) if l.arm.x > 0.0 else (box.position.x + 0.07), y,
			box.end.z + 0.01 if here.z > box.get_center().z else box.position.z - 0.01)]
	if l.kind == "fridge":
		return [l.node, Vector3(1.3, 0.45 if l.node.global_position.y < 1.2 else -0.15, 0.7)]
	if l.kind == "room" and l.bars.size() == 2:
		# die Stange auf der Seite, auf der man steht (sie drückt sich unter der Hand ein)
		var s := 1 if here.z > 0.0 else -1
		return [l.bars[0 if s > 0 else 1], Vector3(1.12, 1.03, 0.37 * s)]
	return []


## So lange bleibt die Hand am Griff (dann schwingt das Blatt allein weiter; länger, und sie ginge durch es hindurch)
func hold(i: int) -> float:
	var l: Leaf = _by_door[i]
	if _locked(i):
		return 0.62
	return {"fridge": 0.5, "drawer": 0.5, "cupboard": 0.32 if l.x < 0.5 else 0.45, "room": 0.42}[l.kind]


## Was beim Ansehen sanft leuchtet: [Meshes, Stärke]. Am besten nur der Griff: der zeigt, wo man anfasst.
func shine(i: int) -> Array:
	if not _by_door.has(i):
		return []
	var l: Leaf = _by_door[i]
	if l.handle.is_empty():
		for m in l.node.find_children("*", "MeshInstance3D", false, false):
			l.handle.append(m)
	return [l.handle, 0.045 if l.kind == "fridge" else (0.16 if l.kind == "room" else 0.3)]


## `who` greift an die Tür: der eigene Klick sofort, die anderen, wenn es vom Host kommt.
func touched(who: int, i: int) -> void:
	if not _by_door.has(i):
		return
	var l: Leaf = _by_door[i]
	l.by = who
	l.press_side = 1 if l.node.to_local(k._player_pos(who)).z > 0.0 else -1
	if who == k.my_id and k.online_role == "client" and _locked(i):
		# nicht erst auf die Antwort des Hosts warten
		rattle(i, who)


## Bewegen (world.set_door)
func start(i: int, open: bool, instant: bool) -> void:
	var l: Leaf = _by_door[i]
	if instant:
		l.open = open
		l.goal = 1.0 if open else 0.0
		l.x = l.goal
		l.v = 0.0
		l.t = 9.0
		l.busy = false
		l.said = true
		l.stopped = true
		l.wob = 0.0
		l.wob_v = 0.0
		l.ghost = false
		_place(l)
		_settle(l)
		_lights(l)
		return
	if open and l.kind == "room":
		_free_lock(str(k.world.doors[i]["room"]))
	if open == l.open:
		return
	l.open = open
	l.goal = 1.0 if open else 0.0
	# mitten in der Bewegung umgekehrt: nicht noch einmal am Griff warten
	l.t = 0.0 if not l.busy or l.x < 0.02 or l.x > 0.98 else float(MOVES[l.kind]["open" if open else "close"]["wait"])
	l.busy = true
	l.there = false
	l.said = false
	l.stopped = false
	l.stuck = 0.0
	l.ghost = false
	_lights(l)


## Zu welcher Seite soll die Zimmertür aufgehen? Weg von dem, der sie öffnet, und dorthin, wo weder Möbel noch Leute stehen.
## Nur der Host fragt; das Ergebnis (±1) geht mit dem Stand an alle.
func pick_side(who: int, i: int) -> void:
	if not _by_door.has(i):
		return
	var l: Leaf = _by_door[i]
	if l.kind != "room" or l.x > 0.02:
		return
	var away := float(_side_of(l, k._player_pos(who)))
	var best := away
	var least := INF
	for side in [away, -away]:
		var cost := 0.0 if side == away else 0.4
		for p in _people(l):
			var rel: Vector3 = p - l.node.global_position
			rel.y = 0.0
			var a: float = _shut_dir(l).signed_angle_to(rel, Vector3.UP) * side
			if rel.length() < l.length + BODY and a > -0.1 and a < absf(l.span) + 0.25:
				cost += 1.0
		if _furniture(l, side):
			cost += 5.0
		if cost < least:
			least = cost
			best = side
	set_side(i, int(best))


func side(i: int) -> int:
	return 1 if not _by_door.has(i) or (_by_door[i] as Leaf).span > 0.0 else -1


func set_side(i: int, to: int) -> void:
	if not _by_door.has(i) or to == 0:
		return
	var l: Leaf = _by_door[i]
	if l.kind != "room" or signf(l.span) == signf(to):
		return
	l.span = absf(l.span) * signf(to)
	k.world.doors[i]["nodes"][0]["open"] = l.closed + l.span


## Nummern der Zimmertüren mit ihrer Seite (für den Stand, den der Host verschickt)
func sides() -> Array:
	var out := []
	for l in leaves:
		if l.kind == "room":
			out.append(side(l.i))
	return out


func set_sides(list: Array) -> void:
	var n := 0
	for l in leaves:
		if l.kind == "room" and n < list.size():
			set_side(l.i, int(list[n]))
			n += 1


## Verschlossen: kurz an der Stange rütteln (bei allen)
func rattle(i: int, who: int) -> void:
	if not _by_door.has(i):
		return
	var l: Leaf = _by_door[i]
	if l.shake < 0.25:
		return
	l.shake = 0.0
	l.said = true
	l.press_side = _side_of(l, k._player_pos(who))
	var at := l.node.global_transform * Vector3(0.9, 1.0, 0)
	for beat in [[0.13, 0.0], [0.27, -5.0]]:
		get_tree().create_timer(beat[0]).timeout.connect(func():
			k.sfx.play("door_close", at, 0.05, -7.0 + beat[1], 1.5)
			k.sfx.play("pick", at, 0.05, -2.0 + beat[1], 1.35))
	var key := str(k.world.doors[i].get("room", ""))
	if locks.has(key):
		locks[key]["swing_v"] += 5.0


# ---------------------------------------------------------------- jedes Bild

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	for l in leaves:
		if l.busy or l.shake < 1.2 or l.press > 0.0:
			_move(l, dt)
	_tick_locks(dt)


func _move(l: Leaf, dt: float) -> void:
	l.t += dt
	l.shake += dt
	var m: Dictionary = MOVES[l.kind]["open" if l.goal > 0.0 else "close"]
	var to := l.goal
	var up := l.goal > 0.0
	var limit := INF if up else -INF
	if l.busy and not l.ghost and not l.there:
		# anhalten, aber nie zurückweichen: sonst könnte man eine Schublade durch Dagegenlaufen wieder zuschieben
		limit = maxf(_limit(l, up), l.x) if up else minf(_limit(l, up), l.x)
	if not up:
		to = -float(m["past"])
	var held := (up and limit < l.goal - 0.01) or (not up and limit > 0.01)
	if held:
		to = minf(to, limit) if up else maxf(to, limit)
	if l.busy:
		var push := smoothstep(0.0, m["ramp"], l.t - float(m["wait"]))
		var before := l.v
		var left := dt
		while left > 0.0:
			var h := minf(left, 1.0 / 120.0)
			left -= h
			if l.t < float(m["wait"]):
				# Griff in der Hand: der Kühlschrank klebt noch an seiner Dichtung und gibt nur wenig nach
				l.v = (0.012 * smoothstep(0.08, 0.19, l.t) - l.x) * 20.0 if l.kind == "fridge" and up and l.x < 0.013 else l.v * exp(-30.0 * h)
			else:
				var w: float = m["w"]
				var z: float = 1.0 if held else m["z"]
				l.v += ((to - l.x) * w * w * push - l.v * 2.0 * z * w) * h
			l.x += l.v * h
			if not up and l.x <= 0.0 and not held:
				_landed(l)
				l.x = 0.0
				l.v = -l.v * float(m["back"]) if l.v < -0.4 else 0.0
			elif held and ((up and l.x > limit and l.v > 0.0) or (not up and l.x < limit and l.v < 0.0)):
				l.v = 0.0
		if not l.said and l.t >= float(m["wait"]) and up:
			l.said = true
			_opening(l)
		if up and not l.stopped and l.x > 0.95:
			l.stopped = true
			_reached(l)
		# was darin steht, bleibt beim Anfahren zurück und schwingt beim Anhalten nach
		if not l.loose.is_empty():
			l.wob_v -= clampf(l.v - before, -0.6, 0.6) * (0.22 if l.kind == "drawer" else 0.7)
		l.stuck = l.stuck + dt if held and absf(l.x - to) < 0.04 else maxf(l.stuck - dt * 2.0, 0.0)
		if l.stuck > GIVE_UP:
			l.ghost = true
		if absf(l.x - l.goal) < 0.012 and absf(l.v) < 0.25:
			l.there = true
		if not held and absf(l.x - l.goal) < 0.0015 and absf(l.v) < 0.02 and l.t > float(m["wait"]) + 0.1:
			l.x = l.goal
			l.v = 0.0
	if l.loose.size() > 0:
		l.wob_v += (-l.wob * 420.0 - l.wob_v * 7.0) * dt
		l.wob += l.wob_v * dt
		_wobble(l)
	# Stange: drückt sich unter der Hand ein und federt zurück
	var want := 0.0
	if l.kind == "room":
		if l.shake < 0.45:
			want = 1.0 if fmod(l.shake, 0.17) < 0.1 and l.shake > 0.06 else 0.25
		elif l.busy and l.by != 0 and l.t > 0.03 and l.t < 0.36:
			want = 1.0
		l.press = move_toward(l.press, want, dt * (14.0 if want > l.press else 6.0))
	_place(l)
	_lights(l)
	if l.busy and l.x == l.goal and l.v == 0.0 and absf(l.wob) < 0.002 and absf(l.wob_v) < 0.05:
		l.busy = false
		l.ghost = false
		l.stuck = 0.0
		_settle(l)


## Rütteln: kleiner Ausschlag gegen das Schloss, klingt schnell ab
func _place(l: Leaf) -> void:
	if l.kind == "drawer":
		l.node.position.z = l.closed + l.span * l.x
		return
	var extra := 0.0
	if l.shake < 0.7 and l.shake > 0.08:
		var s := l.shake - 0.08
		extra = sin(s * 42.0) * 0.021 * exp(-s * 6.5) * (1.0 if l.span > 0.0 else -1.0)
	l.node.rotation.y = l.closed + l.span * l.x + extra
	for n in l.bars.size():
		var into := 0.05 * l.press if (n == 0) == (l.press_side > 0) else 0.0
		l.bars[n].position.z = -into if n == 0 else into


func _wobble(l: Leaf) -> void:
	for n in l.loose.size():
		if not is_instance_valid(l.loose[n]):
			continue
		var at := l.loose_at[n]
		var own := 1.0 - 0.17 * (n % 3)
		if l.kind == "drawer":
			# Besteck rutscht ein Stück nach und dreht sich leicht
			var s := clampf(l.wob * own, -0.035, 0.035)
			l.loose[n].transform = Transform3D(Basis(Vector3.UP, s * 1.6) * at.basis, at.origin + Vector3(0, 0, s))
		else:
			var a: float = clampf(l.wob * own * 0.9, -0.15, 0.15)
			l.loose[n].transform = Transform3D(Basis(Vector3.BACK, a) * Basis(Vector3.RIGHT, a * 0.35) * at.basis, at.origin)


func _settle(l: Leaf) -> void:
	for n in l.loose.size():
		if is_instance_valid(l.loose[n]):
			l.loose[n].transform = l.loose_at[n]


## Kaltes Licht: geht mit dem ersten Spalt weich an, aus erst, wenn die Tür zu ist
func _lights(l: Leaf) -> void:
	for n in l.lights.size():
		l.lights[n].visible = l.open or l.x > 0.01
		l.lights[n].light_energy = l.light_max[n] * (smoothstep(0.02, 0.3, l.x) if not l.open or l.busy else 1.0)


func _opening(l: Leaf) -> void:
	var at := l.node.global_position
	match l.kind:
		"fridge":
			# die Dichtung löst sich
			k.sfx.play("plop", at, 0.04, 1.0, 0.62)
			k.sfx.play("door_open", at, 0.04, -5.0, 0.85)
			_puff(l)
		"drawer":
			k.sfx.play("drawer_open", at)
		"room":
			k.sfx.play("tap", at, 0.04, -7.0, 0.75)
			k.sfx.play("door_open", at, 0.05, 0.0, 0.9)
		_:
			k.sfx.play("door_open", at, 0.08, -2.0, 1.12)


## am Anschlag beim Öffnen
func _reached(l: Leaf) -> void:
	var at := l.node.global_position
	if l.kind == "drawer" and not l.loose.is_empty():
		_clink(at, 0.0)
	elif l.kind == "fridge" and not l.loose.is_empty():
		k.sfx.play("put", at, 0.1, -12.0, 1.7)


func _landed(l: Leaf) -> void:
	if l.said:
		return
	l.said = true
	var at := l.node.global_position
	match l.kind:
		"fridge":
			k.sfx.play("door_close", at, 0.04, 0.0, 0.72)
			if not l.loose.is_empty():
				k.sfx.play("put", at, 0.1, -10.0, 1.5)
				l.wob_v += 2.2
		"drawer":
			k.sfx.play("drawer_close", at)
			if not l.loose.is_empty():
				_clink(at, -3.0)
		"room":
			k.sfx.play("door_close", at, 0.04, 1.0, 0.85)
			k.sfx.play("tap", at, 0.04, -9.0, 0.7)
		_:
			k.sfx.play("door_close", at, 0.08, -1.0, 1.1)


## Besteck klimpert
func _clink(at: Vector3, gain: float) -> void:
	k.sfx.play("pick", at, 0.12, gain - 3.0, 1.9)
	get_tree().create_timer(0.07).timeout.connect(func(): k.sfx.play("pick", at, 0.12, gain - 7.0, 2.3))
	get_tree().create_timer(0.15).timeout.connect(func(): k.sfx.play("pick", at, 0.12, gain - 11.0, 2.1))


# ---------------------------------------------------------------- Wer steht im Weg?

func _shut_dir(l: Leaf) -> Vector3:
	return (l.frame.global_basis.orthonormalized() * Basis(Vector3.UP, l.closed) * l.arm).normalized()


## Auf welcher Seite des geschlossenen Blatts ist dieser Punkt? (+1 = Seite nach +z)
func _side_of(l: Leaf, at: Vector3) -> int:
	var n := l.frame.global_basis.orthonormalized() * Basis(Vector3.UP, l.closed) * Vector3.BACK
	return 1 if n.dot(at - l.node.global_position) >= 0.0 else -1


var _crowd: Array[Vector3] = []
## Alle Figuren in der Nähe; [0] ist man selbst
func _people(l: Leaf) -> Array[Vector3]:
	_crowd.clear()
	_crowd.append(k.player.global_position)
	for id in k.peers:
		_crowd.append((k.peers[id]["scout"] as Node3D).global_position)
	if l.kind == "room":
		for key in k.house.npcs:
			_crowd.append((k.house.npcs[key]["node"] as Node3D).global_position)
	return _crowd


## So weit darf das Blatt gerade (Öffnen: höchstens, Schließen: mindestens; ±INF = frei)
func _limit(l: Leaf, up: bool) -> float:
	var out := INF if up else -INF
	if l.kind == "cupboard" and l.node.global_position.y > 1.4:
		return out   # Oberschränke: über der Arbeitsplatte steht niemand
	for p in _people(l):
		var one := _limit_for(l, p, BODY + GAP, up)
		out = minf(out, one) if up else maxf(out, one)
	return out


func _limit_for(l: Leaf, at: Vector3, r: float, up: bool) -> float:
	var free := INF if up else -INF
	if l.kind == "drawer":
		if not up:
			return free
		var rel := at - (l.frame.global_transform * l.home)
		if absf(rel.x) > 0.52 + r * 0.85 or rel.z < 0.0 or rel.z > 2.0:
			return free
		return maxf((rel.z - r - 0.51) / l.span, 0.0)
	var rel := at - l.node.global_position
	rel.y = 0.0
	var d := rel.length()
	if d < 0.02 or d > l.length + 1.5:
		return free
	var turn := signf(l.span)
	var phi := _shut_dir(l).signed_angle_to(rel, Vector3.UP) * turn
	# Dicke auf der Seite, mit der das Blatt vorangeht (dreht es sich im Uhrzeigersinn, ist das die Seite +z)
	var lead := l.front if (l.span * l.arm.x < 0.0) == up else l.rear
	var tip := Vector2(l.length, lead).length()
	if d >= tip + r:
		return free
	var half: float
	var along := sqrt(maxf(d * d - (lead + r) * (lead + r), 0.0))
	if along <= l.length:
		half = asin(minf((lead + r) / d, 1.0))
	else:
		half = atan2(lead, l.length) + acos(clampf((tip * tip + d * d - r * r) / (2.0 * tip * d), -1.0, 1.0))
	var theta := l.x * absf(l.span)
	if up:
		if phi < theta - 0.02:
			return free   # steht dahinter
		return (phi - half) / absf(l.span)
	if phi > theta + 0.02 or phi < -half:
		return free
	return (phi + half) / absf(l.span)


## Wer klickt, geht dem Blatt weich aus dem Weg – nie geschoben, sondern wie ein kleiner Schritt zur Seite oder zurück.
func _physics_process(delta: float) -> void:
	var goal := Vector3.ZERO
	var me: Vector3 = k.player.global_position
	for l in leaves:
		if not l.busy or l.ghost or l.there or not (l.by == k.my_id or l.stuck > PATIENCE):
			continue
		if l.kind == "cupboard" and l.node.global_position.y > 1.4:
			continue
		var up := l.open
		var one := _limit_for(l, me, BODY + GAP, up)
		if (up and one > l.goal - 0.01) or (not up and one < 0.01):
			continue
		var way := Vector3.ZERO
		if l.kind == "drawer":
			var rel := me - (l.frame.global_transform * l.home)
			way = Vector3(0, 0, l.span + 0.51 + BODY + GAP + 0.02 - rel.z)
		else:
			var rel := me - l.node.global_position
			rel.y = 0.0
			var lead := maxf(l.front, l.rear) if l.kind != "fridge" else l.front
			way = rel.normalized() * maxf(Vector2(l.length, lead).length() + BODY + GAP + 0.02 - rel.length(), 0.0)
		if way.length() > goal.length():
			goal = way
	var want := goal * 7.0
	_step = _step.move_toward(want.limit_length(1.9), (11.0 if want.length() > _step.length() else 16.0) * delta)
	if _step.length_squared() > 0.0001:
		var hit: KinematicCollision3D = k.player.move_and_collide(_step * delta)
		if hit != null:
			k.player.move_and_collide(hit.get_remainder().slide(hit.get_normal()))
	_except(me)


## Niemand macht Platz: dann geht das Blatt durch einen hindurch, ohne zu schieben, bis man heraus ist.
func _except(me: Vector3) -> void:
	if _excepted == null:
		for l in leaves:
			if l.ghost and _limit_for(l, me, BODY, l.open) not in [INF, -INF]:
				_excepted = l
				for b in l.bodies:
					k.player.add_collision_exception_with(b)
				return
	elif not _excepted.busy and not _overlaps(_excepted, me):
		for b in _excepted.bodies:
			k.player.remove_collision_exception_with(b)
		_excepted = null


func _overlaps(l: Leaf, me: Vector3) -> bool:
	var at := l.node.to_local(me)
	var box := _box_of(l.bodies[-1])
	var s := BODY / l.node.global_basis.get_scale().x
	return at.x > box.position.x - s and at.x < box.end.x + s and at.z > box.position.z - s and at.z < box.end.z + s


func _furniture(l: Leaf, to: float) -> bool:
	var space := k.get_world_3d().direct_space_state
	_shape.size = Vector3(1.0, 2.3, 0.05)
	_query.shape = _shape
	_query.collision_mask = World.L_SOLID | World.L_PLAYER
	var out: Array[RID] = []
	for b in l.bodies:
		out.append(b.get_rid())
	_query.exclude = out
	for part: float in [0.4, 0.7, 1.0]:
		var turned := l.frame.global_transform * Transform3D(Basis(Vector3.UP, l.closed + absf(l.span) * to * part), l.home)
		_query.transform = turned * Transform3D(Basis(), Vector3(1.0 * l.arm.x, 1.4, 0))
		if not space.intersect_shape(_query, 1).is_empty():
			return true
	return false


# ---------------------------------------------------------------- Schlösser

func _locked(i: int) -> bool:
	return k.world.doors[i].has("room") and not k.house.unlocked.has(k.world.doors[i]["room"])


func _add_lock(key: String) -> void:
	var l: Leaf = _by_door[k.house.room_door[key]]
	var from: String = Rooms.ROOMS[key].get("from", "kitchen")
	# auf der Seite, von der man kommt (alle Zimmer liegen am Wohnzimmer oder an der Küche)
	for link in k.house._links:
		if link[2] == l.i:
			from = link[0]
	var facing := 1.0
	for s in [1.0, -1.0]:
		if Rooms.room_at(l.node.global_transform * Vector3(0.8, 0, s * 1.2)) == from:
			facing = s
	# geht in das neue Zimmer hinein auf, weg von dem, der davorsteht
	set_side(l.i, int(facing))
	var node := Node3D.new()
	l.node.add_child(node)
	var body := MeshInstance3D.new()
	body.mesh = _lock_mesh()
	node.add_child(body)
	var bow := MeshInstance3D.new()
	bow.mesh = _bow_mesh()
	node.add_child(bow)
	var turn := Node3D.new()
	turn.position = Vector3(0, -0.185, 0.05)
	node.add_child(turn)
	Items.fit(turn, Items.BB + "rpg/key_common.scn", 0.17, Vector3(PI / 2.0, 0, 0))
	Items.tint(turn, GOLD, true)
	turn.visible = false
	# danach hängt der Schlüssel an einem Ring an der Stange, bis das erste Mal jemand hindurchgeht
	var tag := Node3D.new()
	l.node.add_child(tag)
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh()
	tag.add_child(ring)
	var on := Items.fit(tag, Items.BB + "rpg/key_common.scn", 0.24, Vector3(0, PI / 2.0, 0))
	on.position.y -= 0.31
	Items.tint(on, GOLD, true)
	tag.visible = false
	locks[key] = {"node": node, "bow": bow, "key": turn, "tag": tag, "leaf": l, "side": facing, "home": Transform3D(Basis(Vector3.UP, 0.0 if facing > 0.0 else PI), Vector3(0.8, 1.0, facing * 0.262)).scaled_local(Vector3.ONE * 1.25),
		"state": "gone", "t": 0.0, "swing": 0.0, "swing_v": 0.0, "v": Vector3.ZERO, "wink": 0.0, "winks": 0}
	node.visible = false
	node.transform = locks[key]["home"]
	tag.transform = locks[key]["home"]


static var _lock_made := {}
static func _lock_mesh() -> ArrayMesh:
	if not _lock_made.has("body"):
		var b := Shapes.Build.new()
		var outline := func(a: float) -> float: return Shapes._box_shape(a, 0.115, 0.095, 5.0)
		var up := Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, -0.175, -0.04))
		b.slice([0.74, 1.0], func(band, _i): return GOLD.lightened(0.12) if band == 0 else GOLD, GOLD_DARK, 0.085, 32, outline, up)
		# Schlüsselloch
		b.slice([0.024], func(_b, _i): return Color("3a2410"), Color("3a2410"), 0.004, 14, Callable(), Transform3D(up.basis, Vector3(0, -0.165, 0.0445)), false)
		b.stick(Vector3(0.018, 0.05, 0.004), Transform3D(Basis(), Vector3(0, -0.19, 0.0465)), Color("3a2410"), Color("3a2410"))
		var m := b.done()
		m.surface_set_material(0, Shapes.material(0.38))
		_lock_made["body"] = m
	return _lock_made["body"]


static func _ring_mesh() -> ArrayMesh:
	if not _lock_made.has("ring"):
		var b := Shapes.Build.new()
		var pts := []
		for n in 19:
			pts.append(Vector3(sin(TAU * n / 18.0) * 0.02, cos(TAU * n / 18.0) * 0.074 - 0.01, sin(TAU * n / 18.0) * 0.074))
		b.tube(pts, 0.0075, 0.0075, Color("d8322a"), 8)
		var m := b.done()
		m.surface_set_material(0, Shapes.material(0.38))
		_lock_made["ring"] = m
	return _lock_made["ring"]


## Bügel: liegt um die Stange (Ursprung = Mitte der Stange)
static func _bow_mesh() -> ArrayMesh:
	if not _lock_made.has("bow"):
		var b := Shapes.Build.new()
		var pts := [Vector3(-0.066, -0.115, 0), Vector3(-0.066, -0.03, 0)]
		for n in 9:
			var a := PI - PI * n / 8.0
			pts.append(Vector3(cos(a) * 0.066, sin(a) * 0.06 + 0.012, 0))
		pts.append_array([Vector3(0.066, -0.03, 0), Vector3(0.066, -0.115, 0)])
		b.tube(pts, 0.017, 0.017, Shapes.STEEL, 10)
		var m := b.done()
		m.surface_set_material(0, Shapes.material(0.38))
		_lock_made["bow"] = m
	return _lock_made["bow"]


func _tick_locks(dt: float) -> void:
	var fresh: bool = k.house._synced != _was_synced
	_was_synced = k.house._synced
	for key in locks:
		var lk: Dictionary = locks[key]
		var free: bool = k.house.unlocked.has(key)
		if not free and lk["state"] != "shut":
			_hang(lk)
		elif free and lk["state"] == "shut":
			if fresh or k.house.open_all or k.hud.menu.visible:
				# war schon offen, als man dazukam
				lk["state"] = "gone"
				(lk["node"] as Node3D).visible = false
			else:
				lk["state"] = "ready"
				lk["t"] = 0.0
		if lk["state"] == "gone" and (lk["tag"] as Node3D).visible:
			(lk["tag"] as Node3D).visible = false
		match lk["state"]:
			"shut", "ready":
				_swing(lk, dt)
				if lk["state"] == "ready":
					lk["t"] += dt
					# erst, wenn man hinsieht (oder nach einer Weile): sonst verpasst man es
					if (lk["t"] > 0.4 and _watching(lk)) or lk["t"] > 9.0:
						lk["state"] = "turn"
						lk["t"] = 0.0
			"turn":
				_turn_key(lk, dt)
			"fall":
				_fall(lk, dt)
			"wink":
				_wink(lk, dt)


func _hang(lk: Dictionary) -> void:
	var node: Node3D = lk["node"]
	var l: Leaf = lk["leaf"]
	if not l.open and l.goal > 0.0:
		# stand einladend einen Spalt offen und ist nun wieder verschlossen
		l.goal = 0.0
		l.t = 0.0
		l.busy = true
		l.there = false
	if node.get_parent() != l.node:
		node.reparent(l.node, false)
	node.transform = lk["home"]
	node.visible = true
	(lk["tag"] as Node3D).visible = false
	(lk["key"] as Node3D).visible = false
	(lk["bow"] as Node3D).transform = Transform3D()
	lk["state"] = "shut"
	lk["swing"] = 0.0
	lk["swing_v"] = 0.0


func _swing(lk: Dictionary, dt: float) -> void:
	if lk["swing"] == 0.0 and lk["swing_v"] == 0.0:
		return
	lk["swing_v"] += (-float(lk["swing"]) * 130.0 - float(lk["swing_v"]) * 4.5) * dt
	lk["swing"] += float(lk["swing_v"]) * dt
	if absf(lk["swing"]) < 0.001 and absf(lk["swing_v"]) < 0.01:
		lk["swing"] = 0.0
		lk["swing_v"] = 0.0
	var home: Transform3D = lk["home"]
	(lk["tag" if lk["state"] == "wink" else "node"] as Node3D).transform = home * Transform3D(Basis(Vector3.BACK, lk["swing"]), Vector3.ZERO)


func _watching(lk: Dictionary) -> bool:
	var at: Vector3 = (lk["node"] as Node3D).global_position
	var cam: Camera3D = k.player.camera
	return not k._blocked() and (lk["node"] as Node3D).is_visible_in_tree() and cam.global_position.distance_to(at) < 8.0 \
		and (-cam.global_basis.z).dot((at - cam.global_position).normalized()) > 0.8


## Schlüssel fliegt herbei, dreht sich, der Bügel springt auf
func _turn_key(lk: Dictionary, dt: float) -> void:
	lk["t"] += dt
	_swing(lk, dt)
	var t: float = lk["t"]
	var key: Node3D = lk["key"]
	key.visible = true
	var come := smoothstep(0.0, 0.32, t)
	var into := smoothstep(0.36, 0.56, t)
	key.position = Vector3(0, -0.185, 0.0) + Vector3(0.1 * (1.0 - come), 0.16 * (1.0 - come), 0.3 - 0.13 * come - 0.075 * into)
	key.scale = Vector3.ONE * lerpf(0.3, 1.0, smoothstep(0.0, 0.2, t))
	key.rotation.z = -PI / 2.0 * smoothstep(0.62, 0.84, t)
	if t >= 0.56 and t - dt < 0.56:
		lk["swing_v"] += 1.2
		k.sfx.play("pick", key.global_position, 0.02, 0.0, 1.5)
	if t >= 0.8 and t - dt < 0.8:
		k.sfx.play("tap", key.global_position, 0.02, -1.0, 1.25)
	var open := smoothstep(0.84, 0.94, t)
	(lk["bow"] as Node3D).transform = Transform3D(Basis(Vector3.UP, 0.0), Vector3(0, 0.03 * open, 0))
	if t > 1.05:
		_drop_lock(lk)


## Das Schloss löst sich und fällt zu Boden, die Tür springt einen Spalt auf
func _drop_lock(lk: Dictionary) -> void:
	var node: Node3D = lk["node"]
	var at := node.global_transform
	node.reparent(k, false)
	node.global_transform = at
	lk["state"] = "fall"
	lk["t"] = 0.0
	(lk["key"] as Node3D).visible = false
	lk["v"] = at.basis.z.normalized() * 0.55 + Vector3(0, 0.7, 0)
	(lk["bow"] as Node3D).position = Vector3(0, 0.03, 0)
	_glitter.global_position = at.origin + Vector3(0, -0.05, 0) + at.basis.z.normalized() * 0.1
	_glitter.restart()
	k.sfx.play("good", at.origin, 0.0, 2.0)
	var l: Leaf = lk["leaf"]
	if not l.open:
		_peek(l, PEEK)


func _peek(l: Leaf, x: float) -> void:
	if l.open or l.busy and l.t < 0.4:
		return
	l.goal = x
	l.by = 0
	l.t = 0.05
	l.busy = true
	l.there = false
	l.said = true
	l.stopped = true


## jemand macht auf, bevor die Tür gewinkt hat: Schloss sofort weg
func _free_lock(key: String) -> void:
	if not locks.has(key):
		return
	var lk: Dictionary = locks[key]
	if lk["state"] in ["shut", "ready", "turn"] and k.house.unlocked.has(key):
		_drop_lock(lk)
	elif lk["state"] == "wink":
		lk["state"] = "gone"


func _fall(lk: Dictionary, dt: float) -> void:
	lk["t"] += dt
	var node: Node3D = lk["node"]
	var v: Vector3 = lk["v"]
	v.y -= 9.0 * dt
	node.global_position += v * dt
	node.rotate_object_local(Vector3.RIGHT, 2.6 * dt * (1.0 if v.length() > 0.3 else 0.0))
	if node.global_position.y < 0.12 and v.y < 0.0:
		node.global_position.y = 0.12
		if v.y < -1.0:
			k.sfx.play("put", node.global_position, 0.05, -3.0, 1.4)
		v = Vector3(v.x * 0.5, -v.y * 0.28 if v.y < -0.8 else 0.0, v.z * 0.5)
	lk["v"] = v
	var t: float = lk["t"]
	if t > 1.3:
		node.scale = Vector3.ONE * 1.25 * maxf(1.0 - smoothstep(1.3, 1.65, t), 0.001)
	if t > 1.66:
		node.visible = false
		node.reparent((lk["leaf"] as Leaf).node, false)
		node.transform = lk["home"]
		lk["state"] = "gone" if (lk["leaf"] as Leaf).open else "wink"
		(lk["tag"] as Node3D).visible = lk["state"] == "wink"
		lk["swing_v"] = 3.0
		lk["wink"] = 2.6
		lk["winks"] = 0


## Tür winkt: atmet ab und zu ein Stück auf und wieder zurück, bis das erste Mal jemand hindurchgeht
func _wink(lk: Dictionary, dt: float) -> void:
	var l: Leaf = lk["leaf"]
	if l.open:
		lk["state"] = "gone"
		return
	_swing(lk, dt)
	lk["wink"] -= dt
	if lk["wink"] > 0.0 or not l.node.is_visible_in_tree():
		return
	if l.goal > PEEK * 1.2:
		_peek(l, PEEK)
		lk["wink"] = 4.2
		return
	lk["winks"] += 1
	_peek(l, PEEK * 3.0)
	lk["wink"] = 0.5
	lk["swing_v"] += 4.0
	if int(lk["winks"]) < 6:
		_glitter.global_position = l.node.to_global((lk["home"] as Transform3D) * Vector3(0, -0.15, 0.05))
		_glitter.restart()
		k.sfx.play("door_open", l.node.global_position, 0.05, -9.0, 1.25)


# ---------------------------------------------------------------- Nebel und Funkeln

func _puff(l: Leaf) -> void:
	if k.world.visible == false:
		return
	_mist.global_position = World.FRIDGE_POS + (Vector3(0.0, 0.3, 0.42) if l.node.global_position.y < 1.2 else Vector3(0.0, 1.45, 0.42))
	_mist.restart()


static func soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.5, Color(1, 1, 1, 0.42))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex


## Kalter Hauch: quillt unten heraus und sinkt zu Boden
func _make_mist() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.78, 0.78)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true   # sonst stehen noch nicht gestartete Teilchen als schwarzer Fleck da
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft_dot()
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	p.one_shot = true
	p.amount = 16
	p.lifetime = 1.5
	p.explosiveness = 0.55
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.55, 0.06, 0.05)
	p.direction = Vector3(0, 0.05, 1)
	p.spread = 14.0
	p.initial_velocity_min = 0.35
	p.initial_velocity_max = 0.75
	p.damping_min = 0.35
	p.damping_max = 0.6
	p.gravity = Vector3(0, -0.28, 0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var c := Curve.new()
	c.add_point(Vector2(0, 0.35))
	c.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = c
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.86, 0.95, 1.0, 0.0))
	ramp.set_color(1, Color(0.86, 0.95, 1.0, 0.0))
	ramp.add_point(0.2, Color(0.88, 0.96, 1.0, 0.42))
	p.color_ramp = ramp
	return p


func _make_glitter() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var s := SphereMesh.new()
	s.radius = 0.011
	s.height = 0.022
	s.radial_segments = 8
	s.rings = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = GOLD.lightened(0.35)
	s.material = m
	p.mesh = s
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	p.one_shot = true
	p.amount = 18
	p.lifetime = 0.9
	p.explosiveness = 0.95
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.2
	p.damping_min = 0.8
	p.damping_max = 1.2
	p.gravity = Vector3(0, -1.2, 0)
	var c := Curve.new()
	c.add_point(Vector2(0, 1.0))
	c.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = c
	return p
