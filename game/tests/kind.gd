extends RefCounted
## Spielt wie ein Kind: schaut, geht und klickt nur über echte Eingaben (Maus, Tasten oder Finger), nie über request().
## Aus dem Spielstand liest es bloß, was auf der Karte steht und wo ein Ding liegt. Alles Auffällige schreibt es als Zeile „KIND …“.
## Benutzt von tests/films/fluss.gd (Aufruf steht dort).
##   mode  "mouse" | "touch" | "keys"
##   turn  so schnell dreht es sich (rad/s), think = Denkpause vor jedem Klick (s), twice = klickt alles doppelt

const Ing := preload("res://scripts/ingredients.gd")
const Rooms := preload("res://scripts/rooms.gd")
const World := preload("res://scripts/world.gd")
const CELL := 0.15
const SENS := 0.002

var tree: SceneTree
var k: Node3D
var h: Node3D
var p: Node3D
var mode := "mouse"
var turn := 5.0
var think := 0.12
var twice := false
var clicks := 0
var shots := ""             # Ordner für Bilder von Auffälligem
var on_shot := Callable()

var _down := {}             # gedrückte Tasten
var _grid := {}
var _finger := Vector2.INF
var _shape := CapsuleShape3D.new()
var _seen := {}
var _shot_n := 0
var _stuck_n := 0
var _press_ms := 0
# Wächter
var _pos := Vector3.INF
var _yaw := 0.0
var _own_turn := 0.0
var _inside := {}
var _talk := ""
var _watching := false


func _init(kitchen: Node3D) -> void:
	k = kitchen
	h = k.house
	p = k.player
	tree = k.get_tree()
	_shape.radius = 0.31
	_shape.height = 1.7


## Spielzeit in Sekunden (nicht die Uhr: die läuft bei Aufnahmen anders)
func now() -> float:
	return Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)


func note(kind: String, text: String, shot := false) -> void:
	print("KIND %7.2f %-10s %s" % [now(), kind, text])
	if shot:
		snap(kind)


func snap(kind: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless" or _shot_n > 150:
		return
	_shot_n += 1
	k.get_viewport().get_texture().get_image().save_jpg("%s/%s_%06.1f_%s.jpg" % [shots, mode, now(), kind.replace("/", "_")], 0.8)


func frame() -> void:
	await tree.process_frame


func wait(s: float) -> void:
	var t := now()
	while now() - t < s:
		await frame()


## bis die Bedingung stimmt; Ergebnis: Sekunden (oder -1)
func until(ok: Callable, most: float) -> float:
	var t := now()
	while not ok.call():
		if now() - t > most:
			return -1.0
		await frame()
	return now() - t


# ---------------------------------------------------------------- Eingaben

func key(code: Key, on: bool) -> void:
	if bool(_down.get(code, false)) == on:
		return
	_down[code] = on
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = on
	Input.parse_input_event(e)


func tap_key(code: Key) -> void:
	key(code, true)
	await frame()
	await frame()
	key(code, false)
	await frame()


func _mid() -> Vector2:
	return k.get_viewport().get_visible_rect().size / 2.0


func mouse(button: MouseButton, at := Vector2.INF) -> void:
	for on in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = on
		e.position = k.get_window().get_final_transform() * (at if at.is_finite() else _mid())
		e.global_position = e.position
		Input.parse_input_event(e)
		await frame()


## Auf einen Knopf der Oberfläche klicken oder tippen
func press(c: Control, what: String) -> void:
	if c == null or not c.is_visible_in_tree():
		note("FEHLT", "Knopf nicht da: " + what, true)
		return
	var at := c.get_global_rect().get_center()
	await wait(think)
	if mode == "touch":
		await finger(3, at, true)
		await finger(3, at, false)
	else:
		var m := InputEventMouseMotion.new()
		m.position = k.get_window().get_final_transform() * at
		m.global_position = m.position
		m.relative = Vector2(1, 0)
		Input.parse_input_event(m)
		await frame()
		await mouse(MOUSE_BUTTON_LEFT, at)


func press_at(at: Vector2) -> void:
	await wait(think)
	if mode == "touch":
		await finger(3, at, true)
		await finger(3, at, false)
	else:
		var m := InputEventMouseMotion.new()
		m.position = k.get_window().get_final_transform() * at
		m.global_position = m.position
		Input.parse_input_event(m)
		await frame()
		await mouse(MOUSE_BUTTON_LEFT, at)


func finger(i: int, at: Vector2, on: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = k.get_window().get_final_transform() * at
	e.pressed = on
	Input.parse_input_event(e)
	if i == 3 and not Input.emulate_mouse_from_touch:
		# Knöpfe hören auf die nachgebildete Maus
		var m := InputEventMouseButton.new()
		m.device = InputEvent.DEVICE_ID_EMULATION
		m.button_index = MOUSE_BUTTON_LEFT
		m.pressed = on
		m.position = e.position
		m.global_position = e.position
		Input.parse_input_event(m)
	await frame()


func drag(i: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = k.get_window().get_final_transform() * at
	Input.parse_input_event(e)


## Blick um so viel drehen (Bogenmaß), über Maus oder wischenden Finger
func _turn_by(yaw: float, pitch: float) -> void:
	_own_turn += absf(yaw)
	if mode == "touch":
		if not _finger.is_finite():
			_finger = Vector2(840, 330)
			finger(1, _finger, true)
			return
		_finger += Vector2(-yaw, -pitch) / 0.0042
		drag(1, _finger)
	else:
		var e := InputEventMouseMotion.new()
		e.relative = Vector2(-yaw, -pitch) / SENS
		e.position = _mid()
		e.global_position = e.position
		Input.parse_input_event(e)


func _lift_finger() -> void:
	if _finger.is_finite():
		await wait(0.27)   # kürzer wäre es ein Tippen
		finger(1, _finger, false)
		_finger = Vector2.INF
		await frame()


func _walk(on: bool) -> void:
	if mode == "touch":
		if on and not _down.has("joy"):
			_down["joy"] = true
			finger(0, Vector2(330, 560), true)
		elif on:
			drag(0, Vector2(330, 480))
		elif _down.has("joy"):
			_down.erase("joy")
			finger(0, Vector2(330, 480), false)
	else:
		key(KEY_UP if mode == "keys" else KEY_W, on)


# ---------------------------------------------------------------- Umschauen

func _errors(at: Vector3) -> Vector2:
	var d: Vector3 = at - p.camera.global_position
	return Vector2(angle_difference(p.rotation.y, atan2(-d.x, -d.z)), atan2(d.y, Vector2(d.x, d.z).length()) - p.pitch)


## Ein Bild lang in Richtung des Punkts drehen. Ergebnis: Abweichung (rad)
func _aim_step(at: Vector3, level := false) -> float:
	var e := _errors(at)
	if level:
		e.y = -0.25 - p.pitch
	var dt: float = tree.root.get_process_delta_time()
	if mode == "keys":
		key(KEY_LEFT, e.x > 0.05)
		key(KEY_RIGHT, e.x < -0.05)
		return absf(e.x)
	var step := e * minf(1.0, 1.0 - exp(-14.0 * dt))
	step = step.limit_length(turn * dt)
	if mode == "touch" and step.length() / 0.0042 < 0.5:
		step = e
	if e.length() > 0.002:
		_turn_by(step.x, step.y)
	return Vector2(e.x, 0.0 if level else e.y).length()


func look(at: Vector3, tol := 0.012, most := 4.0) -> void:
	var t := now()
	if mode == "keys":
		tol = 0.07
	while _aim_step(at) > tol and now() - t < most:
		await frame()
	key(KEY_LEFT, false)
	key(KEY_RIGHT, false)
	await frame()


# ---------------------------------------------------------------- Gehen

func _free(c: Vector2i) -> bool:
	if _grid.has(c):
		return _grid[c]
	var at := Vector3(c.x * CELL, 0.95, c.y * CELL)
	var ok := Rooms.inside(at)
	if ok:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = _shape
		q.collision_mask = 1 | 8
		q.transform.origin = at
		q.exclude = [p.get_rid()]
		ok = p.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()
	_grid[c] = ok
	return ok


func _cell(at: Vector3) -> Vector2i:
	return Vector2i(roundi(at.x / CELL), roundi(at.z / CELL))


## Weg über freie Zellen bis zur ersten, die passt. Ergebnis: Punkte (leer = keiner)
func _path(good: Callable, most := 9000) -> Array:
	_grid.clear()
	var from := _cell(p.global_position)
	if not _free(from):
		# steht dicht an einem Möbel: die nächste freie Zelle
		for r in 4:
			for dx in range(-r, r + 1):
				for dz in range(-r, r + 1):
					var c := from + Vector2i(dx, dz)
					if not _grid.get(from, false) and _free(c):
						from = c
	var came := {from: from}
	var rings: Array = [[from]]
	var cost := {from: 0}
	var i := 0
	var n := 0
	while i < rings.size():
		var ring: Array = rings[i]
		for c: Vector2i in ring:
			if cost[c] != i:
				continue
			n += 1
			if n > most:
				return []
			if n % 1500 == 0:
				await frame()
			if good.call(Vector3(c.x * CELL, 0, c.y * CELL)):
				var out: Array = []
				while c != from:
					out.push_front(Vector3(c.x * CELL, 0, c.y * CELL))
					c = came[c]
				return out if not out.is_empty() else [p.global_position]
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
				var to: Vector2i = c + d
				var diag: bool = d.x != 0 and d.y != 0
				var w := i + (14 if diag else 10)
				if int(cost.get(to, 1 << 30)) <= w or not _free(to):
					continue
				if diag and not (_free(c + Vector2i(d.x, 0)) and _free(c + Vector2i(0, d.y))):
					continue
				cost[to] = w
				came[to] = c
				while rings.size() <= w:
					rings.append([])
				rings[w].append(to)
		i += 1
	return []


func _clear_line(a: Vector3, b: Vector3) -> bool:
	var n := ceili(a.distance_to(b) / 0.08)
	for i in n + 1:
		if not _free(_cell(a.lerp(b, i / float(maxi(n, 1))))):
			return false
	return true


func follow(path: Array) -> bool:
	var i := 0
	var stuck := 0.0
	var last: Vector3 = p.global_position
	while i < path.size():
		# Ecken abkürzen: der weiteste Punkt, den man geradeaus erreicht
		while i + 1 < path.size() and _clear_line(p.global_position, path[mini(i + 1, path.size() - 1)]):
			i += 1
		var to: Vector3 = path[i]
		var d := Vector2(to.x - p.global_position.x, to.z - p.global_position.z).length()
		if d < (0.12 if i == path.size() - 1 else 0.2):
			i += 1
			continue
		var err := _aim_step(to + Vector3(0, 1.2, 0), true)
		_walk(err < (0.35 if d > 0.6 else 0.16))
		await frame()
		if p.global_position.distance_to(last) < 0.008:
			stuck += tree.root.get_process_delta_time()
			if stuck > 1.6:
				_walk(false)
				_stuck_n += 1
				if _stuck_n > 25:
					note("ENDE", "steckt fest")
					tree.quit(1)
					return false
				note("STECKT", "kommt nicht weiter bei %s (will nach %s)" % [p.global_position, to], true)
				key(KEY_LEFT, false)
				key(KEY_RIGHT, false)
				return false
		else:
			stuck = 0.0
			last = p.global_position
	_walk(false)
	key(KEY_LEFT, false)
	key(KEY_RIGHT, false)
	return true


## Zu einem Ort gehen (auch in einen anderen Raum: durch die Türen)
func go(at: Vector3, near := 0.2) -> bool:
	await go_room(Rooms.room_at(at))
	for attempt in 3:
		var path := await _path(func(c: Vector3): return Vector2(c.x - at.x, c.z - at.z).length() < near + attempt * 0.25)
		if path.is_empty():
			continue
		if await follow(path):
			return true
	note("KEIN WEG", "nach %s von %s" % [at, p.global_position], true)
	return false


func go_room(to: String) -> void:
	for hop in 6:
		var here := Rooms.room_at(p.global_position)
		if here == to:
			return
		# nächste Tür auf dem Weg
		var via := {}
		var queue := [here]
		var from := {here: ""}
		while not queue.is_empty():
			var r = queue.pop_front()
			for l in h._links:
				var other: String = l[1] if l[0] == r else (l[0] if l[1] == r else "")
				if other != "" and not from.has(other):
					from[other] = r
					via[other] = l[2]
					queue.append(other)
		var next := to
		while from.get(next, "") != here and from.get(next, "") != "":
			next = from[next]
		var door: int = via[next]
		var hinge: Node3D = k.world.doors[door]["nodes"][0]["node"]
		var mid: Vector3 = hinge.global_position + Vector3(0.8, 0, 0).rotated(Vector3.UP, float(k.world.doors[door]["nodes"][0]["closed"]))
		if not k.world.doors[door]["is_open"]:
			var ok := await click({"door": door}, "Tür " + next, func(): return k.world.doors[door]["is_open"])
			if not ok:
				return
		var into := Rooms.center(next)
		var n := Vector3(0, 0, signf(into.z - mid.z)) if absf(fmod(absf(float(k.world.doors[door]["nodes"][0]["closed"])), PI)) < 0.1 or absf(absf(float(k.world.doors[door]["nodes"][0]["closed"])) - PI) < 0.1 else Vector3(signf(into.x - mid.x), 0, 0)
		var beyond := mid + n * 0.95
		var t := now()
		var path := []
		while path.is_empty() and now() - t < 4.0:
			path = await _path(func(c: Vector3): return Vector2(c.x - beyond.x, c.z - beyond.z).length() < 0.25)
			if path.is_empty():
				await wait(0.1)
		if path.is_empty():
			note("TÜR ZU", "kein Weg durch die Tür nach " + next, true)
			return
		if now() - t > 0.6:
			note("WARTEN", "%.1f s, bis man durch die Tür nach %s kann" % [now() - t, next])
		await follow(path)


# ---------------------------------------------------------------- Zielen und Klicken
## Ein Ziel: {"take": id}  {"use": "raum/ding"}  {"door": nummer}  {"kind": "sink|cutboard|bowl|station"}  {"loose": uid}  {"point": Vector3}

func _is(hit: Dictionary, goal: Dictionary) -> bool:
	if hit.is_empty():
		return false
	var b: Object = hit.collider
	var kind := str(b.get_meta("kind", ""))
	if goal.has("take"):
		var id: String = goal["take"]
		if kind == "source":
			return str(b.get_meta("id", "")) == id
		return kind == "loose" and k.items.has(int(b.get_meta("uid", 0))) and k.items[int(b.get_meta("uid", 0))]["id"] == id \
			and not (goal.has("uid") and int(b.get_meta("uid", 0)) != goal["uid"])
	if goal.has("use"):
		return kind == "use" and "%s/%s" % [b.get_meta("room", ""), b.get_meta("id", "")] == goal["use"]
	if goal.has("door"):
		return kind == "door" and int(b.get_meta("door", -1)) == goal["door"]
	if goal.has("kind"):
		return kind == goal["kind"] and (not goal.has("at") or (goal["at"] == "hob") == ((b as Node3D).global_position.y > 0.7))
	if goal.has("loose"):
		return kind == "loose" and int(b.get_meta("uid", 0)) == goal["loose"]
	if goal.has("point"):
		return (hit.position as Vector3).distance_to(goal["point"]) < 0.13
	return false


## Körper, die zu diesem Ziel gehören
func _bodies(goal: Dictionary) -> Array:
	var out := []
	if goal.has("take"):
		for uid in k.items:
			var it: Dictionary = k.items[uid]
			if it["id"] == goal["take"] and it["holder"] == 0 and not (goal.has("uid") and uid != goal["uid"]):
				out.append(it["node"])
		if goal.has("uid"):
			return out
		if k.sources.has(goal["take"]) and (k.sources[goal["take"]] as CollisionObject3D).collision_layer != 0:
			out.append(k.sources[goal["take"]])
		if k.source_grabs.has(goal["take"]) and (k.source_grabs[goal["take"]] as CollisionObject3D).collision_layer != 0:
			out.append(k.source_grabs[goal["take"]])
		return out
	if goal.has("loose"):
		return [k.items[goal["loose"]]["node"]] if k.items.has(goal["loose"]) else []
	for n in tree.get_nodes_in_group("aim"):
		var b := n as CollisionObject3D
		if b != null and b.collision_layer != 0 and _is({"collider": b, "position": Vector3.ZERO}, goal):
			out.append(b)
	return out


## Punkte auf dem Ding: erst die Mitte, dann (edge) überall sonst auf dem Klickbereich
func _points(goal: Dictionary, edge: bool) -> Array:
	if goal.has("point"):
		return [goal["point"]]
	var out := []
	for b in _bodies(goal):
		for c in (b as Node).get_children():
			var cs := c as CollisionShape3D
			if cs == null:
				continue
			var half := Vector3.ONE * 0.05
			var mid := Vector3.ZERO
			if cs.shape is BoxShape3D:
				half = (cs.shape as BoxShape3D).size * 0.5
			elif cs.shape is ConcavePolygonShape3D:
				var box := AABB()
				for v in (cs.shape as ConcavePolygonShape3D).get_faces():
					box = AABB(v, Vector3.ZERO) if box == AABB() else box.expand(v)
				mid = box.get_center()
				half = box.size * 0.35
			if not edge:
				out.append(cs.global_transform * mid)
			else:
				for x in [-0.8, 0.0, 0.8]:
					for y in [0.8, 0.0, -0.8]:
						for z in [-0.8, 0.0, 0.8]:
							out.append(cs.global_transform * (mid + half * Vector3(x, y, z)))
	return out


## Was träfe man von hier (Augen) auf dem Weg zu diesem Punkt? Wie player.look_hit().
func _ray(eye: Vector3, at: Vector3, reach := 3.0) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(eye, eye + (at - eye).normalized() * reach, World.RAY_LOOK)
	var ex: Array[RID] = [p.get_rid()]
	q.exclude = ex
	var space := p.get_world_3d().direct_space_state
	var first := space.intersect_ray(q)
	var hit := first
	for i in 4:
		if hit.is_empty() or not hit.collider.has_meta("glass"):
			break
		ex.append(hit.rid)
		q.exclude = ex
		hit = space.intersect_ray(q)
	return hit if not hit.is_empty() and str(hit.collider.get_meta("kind", "")) != "" else first


func _name_of(hit: Dictionary) -> String:
	if hit.is_empty():
		return "nichts"
	var b: Object = hit.collider
	return "%s:%s%s %s" % [b.get_meta("kind", "Möbel/Wand"), b.get_meta("room", ""), str(b.get_meta("id", b.get_meta("door", ""))), b.get_meta("label", "")]


func goal_name(goal: Dictionary) -> String:
	return str(goal.values()[0])


## Hingehen, bis man das Ziel sieht und erreicht, und darauf zielen. false = geht nicht.
func approach(goal: Dictionary) -> bool:
	var where := _points(goal, false)
	if where.is_empty():
		note("FEHLT", "%s gibt es gerade nicht" % goal_name(goal), true)
		return false
	if not goal.has("door"):   # (die Zimmertür steht zwischen zwei Räumen)
		await go_room(Rooms.room_at(where[0]))
	for attempt in 6:
		for edge in [false, true]:
			var pts := _points(goal, edge)
			if pts.is_empty():
				return false
			var found := [Vector3.INF]
			var shut := {}          # Tür oder Schrank davor
			var blocks := {}
			var reach := (2.35 if not edge else 2.8) - (0.12 * attempt + 0.3 if mode == "keys" else 0.0)
			# schon von hier aus?
			var good := func(c: Vector3) -> bool:
				var eye := Vector3(c.x, 1.6, c.z)
				for at: Vector3 in pts:
					if eye.distance_to(at) > reach:
						continue
					var hit := _ray(eye, at)
					if _is(hit, goal):
						# nicht haarscharf an etwas vorbei: so genau zielt kein Kind
						var side := (at - eye).cross(Vector3.UP).normalized() * 0.03
						if edge or goal.has("point") or _is(_ray(eye, at + side), goal) and _is(_ray(eye, at - side), goal):
							found[0] = at
							return true
					if hit.is_empty():
						continue
					var b: Object = hit.collider
					if str(b.get_meta("kind", "")) == "door" and not goal.has("door"):
						var i := int(b.get_meta("door", -1))
						if not k.world.doors[i]["is_open"] and not k.world.doors[i].has("switch") and not k.world.doors[i].has("room") \
								and not (Ing.is_vessel(str(goal.get("take", ""))) and k.world.doors[i]["type"] == "drawer"):   # Pfannen liegen nie in Schubladen
							shut[i] = int(shut.get(i, 0)) + 1
					elif str(b.get_meta("id", "")) == "wardrobe" and int(h.state["bedroom"]["wardrobe"]) == 0:
						shut["wardrobe"] = 1
					var n := _name_of(hit)
					blocks[n] = int(blocks.get(n, 0)) + 1
				return false
			var path := []
			if good.call(p.global_position):
				path = [p.global_position]
			else:
				path = await _path(good, 5000)
			if path.is_empty():
				if not shut.is_empty():
					var most = shut.keys()[0]
					for i in shut:
						if shut[i] > shut[most]:
							most = i
					note("öffnet", str(k.world.doors[most]["name"]) if most is int else "die ντουλάπα")
					if most is int:
						if not await click({"door": most}, "Schrank", func(): return k.world.doors[most]["is_open"]):
							return false
					else:
						await click({"use": "bedroom/wardrobe"}, "Schrank", func(): return int(h.state["bedroom"]["wardrobe"]) == 1)
					await wait(0.35)
					break
				var over := _open_drawer(pts[0], goal)
				if over >= 0:
					note("schließt", "die Schublade davor (%s)" % goal_name(goal))
					await click({"door": over}, "Schublade zu", func(): return not k.world.doors[over]["is_open"])
					await wait(0.5)
					break
				if edge:
					note("UNERREICHBAR", "%s – davor: %s" % [goal_name(goal), blocks], true)
					return false
				note("VERDECKT", "Mitte von %s von nirgends zu sehen – davor: %s" % [goal_name(goal), blocks])
				continue
			if edge and not goal.has("door"):
				note("NUR RAND", "%s nur am Rand zu treffen" % goal_name(goal), true)
			if not await follow(path):
				break
			var at: Vector3 = found[0]
			if mode == "keys":
				if await _key_aim(goal, at):
					return true
				break
			await look(at)
			# das Ding kann sich bewegt haben (Figur, Tür): noch einmal hinsehen
			if _is(p.look_hit(), goal):
				return true
			var other := _name_of(p.look_hit())
			await wait(0.15)
			if _is(p.look_hit(), goal):
				return true
			note("DANEBEN", "%s angepeilt, getroffen: %s" % [goal_name(goal), other], attempt > 1)
			break
	return false


## Offene Schublade über dem Fach, in das man schauen will (-1 = keine)
func _open_drawer(at: Vector3, goal: Dictionary) -> int:
	for i in k.world.doors.size():
		var d: Dictionary = k.world.doors[i]
		var n: Vector3 = (d["nodes"][0]["node"] as Node3D).global_position
		if d["type"] == "drawer" and d["is_open"] and goal.get("door", -1) != i and absf(n.x - at.x) < 0.6 and at.y < n.y and at.z < -2.8:
			return i
	return -1


## Ohne Maus: hindrehen, dann mit X weiterschalten, bis das Richtige gewählt ist
func _key_aim(goal: Dictionary, at: Vector3) -> bool:
	if not p.key_mode:
		await tap_key(KEY_LEFT)
	await look(at)
	await wait(0.08)
	if goal.has("point"):
		return true
	if _is(k._key_hit, goal):
		return true
	var tried := []
	for n in 14:
		tried.append(_name_of(k._key_hit))
		await tap_key(KEY_X)
		await wait(0.05)
		if _is(k._key_hit, goal):
			if n > 1:
				note("X-TASTE", "%s erst nach %d × X (davor: %s)" % [goal_name(goal), n + 1, tried])
			return true
	var offers := {}
	for t in tried:
		offers[t] = true
	note("TASTEN", "%s mit der Tastatur nicht wählbar von %s aus (Ziel %s, Drehung daneben %.2f); angeboten: %s" % [goal_name(goal), p.global_position, at, _errors(at).x, offers.keys()], true)
	# ein Schritt zur Seite oder näher heran hilft vielleicht
	var side := Vector3(at.x - p.global_position.x, 0, at.z - p.global_position.z).rotated(Vector3.UP, 0.9 if randf() < 0.5 else -0.9)
	await go(p.global_position + side * 0.35, 0.2)
	return false


## Hingehen, zielen, klicken – und noch einmal, wenn nichts geschieht. done = woran man sieht, dass es geklappt hat.
## before = schon erledigt, gar nicht erst klicken (sonst gilt done)
func click(goal: Dictionary, what: String, done: Callable, right := false, patience := 0.5, before := Callable()) -> bool:
	for attempt in 6:
		if (before if before.is_valid() and attempt == 0 else done).call():
			return true
		if not await approach(goal):
			if done.call():
				return true
			await wait(0.4)
			continue
		await wait(think)
		_covered(goal, what)
		if mode == "mouse" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			note("MAUS FREI", "vor dem Klick auf %s war die Maus nicht gefangen" % what, true)
		var said: String = k.hud.feedback.text
		clicks += 1
		await _press(right)
		if twice and not right:
			await wait(0.13)
			await _press(right)
		if await until(done, patience) >= 0.0:
			return true
		var now_said: String = k.hud.feedback.text
		note("GESCHLUCKT", "Klick auf %s ohne Wirkung (Ziel %s) – Meldung: %s" % [what, goal_name(goal), now_said + " / " + k.hud.feedback_sub.text if now_said != said else "keine"], true)
		await wait(0.25)
	note("GEHT NICHT", what, true)
	return false


func _press(right: bool) -> void:
	while DisplayServer.get_name() == "headless" and Time.get_ticks_msec() - _press_ms < 320 and not twice:
		await frame()   # (ohne Bild läuft das Spiel schneller als die Uhr: sonst gälte alles als Doppelklick)
	_press_ms = Time.get_ticks_msec()
	match mode:
		"touch":
			await _lift_finger()
			var at: Vector2 = k.touch._put_at() if right else k.touch._act_at()
			await finger(2, at, true)
			await finger(2, at, false)
		"keys":
			await tap_key(KEY_ENTER if right else KEY_SPACE)
		_:
			await mouse(MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT)


## Liegt gerade eine Karte, eine Meldung oder das Schild einer Figur über dem, worauf man zielt?
func _covered(goal: Dictionary, what: String) -> void:
	var mid := _mid()
	for c: Control in [k.hud.celebrate_panel, k.hud.feedback_panel, k.hud.recipe_card, k.hud.hide_panel]:
		if c.is_visible_in_tree() and c.modulate.a > 0.3 and c.get_global_rect().has_point(mid):
			note("VERDECKT", "Oberfläche liegt über dem Ziel %s: %s" % [what, c.get_class()], true)
	var room: String = h.here
	if h.npcs.has(room):
		var cam: Camera3D = p.camera
		for l: Label3D in [h.npcs[room]["wish"], h.npcs[room]["tag"]]:
			if l.text == "" or not l.is_visible_in_tree() or cam.is_position_behind(l.global_position):
				continue
			var box := l.get_aabb()
			var r := Rect2(cam.unproject_position(l.global_position), Vector2.ZERO)
			for cx in [box.position.x, box.end.x]:
				for cy in [box.position.y, box.end.y]:
					r = r.expand(cam.unproject_position(l.global_position + cam.global_basis * Vector3(cx, cy, 0) * l.global_basis.get_scale().x))
			if r.has_point(mid) and not str(goal.get("use", "")).ends_with("/npc"):
				note("SCHILD", "„%s“ steht über dem Ziel %s" % [l.text, what], true)


# ---------------------------------------------------------------- Handgriffe

func held() -> String:
	var uid: int = k.held_by(k.my_id)
	return k.items[uid]["id"] if uid else ""


func take(id: String) -> bool:
	if held() == id:
		return true
	if held() != "":
		await put_down()
	return await click({"take": id}, "nehmen " + id, func(): return held() == id)


## Weglegen, wohin man gerade gut schauen kann: auf den Boden vor sich
func put_down(at := Vector3.INF) -> bool:
	if held() == "":
		return true
	var what := held()
	var uid: int = k.held_by(k.my_id)
	await until(func(): return not k.items.has(uid) or not k.items[uid]["busy"], 6.0)
	if held() == "":
		return true
	if at.is_finite():
		return await click({"point": at}, "ablegen " + what, func(): return held() == "", true)
	for turn_by in [0.0, 0.7, -0.7, 1.6, -1.6, 2.6]:
		var to: Vector3 = p.global_position + Vector3(0, 0, -1.0).rotated(Vector3.UP, p.rotation.y + turn_by) * 1.0
		if mode != "keys":
			await look(to)
		elif turn_by != 0.0:
			await look(to)
		await wait(think)
		await _press(true)
		if await until(func(): return held() == "", 0.4) >= 0.0:
			return true
	note("GEHT NICHT", "ablegen " + what, true)
	return false


# ---------------------------------------------------------------- Wächter (läuft nebenher)

func watch() -> void:
	_watching = true
	var last := now()
	while _watching:
		await tree.physics_frame
		var dt := now() - last
		last = now()
		var at: Vector3 = p.global_position
		if _pos.is_finite() and at.distance_to(_pos) > 2.4 * maxf(dt, 1.0 / 60.0) * 1.6 + 0.02:
			note("SPRUNG", "Spieler %.2f m in %.3f s bei %s" % [at.distance_to(_pos), dt, at], true)
		_pos = at
		if absf(p.lean.length() if "lean" in p else 0.0) > 0.6:
			note("SPRUNG", "Blick stark vorgebeugt")
		# Figuren im Spieler
		for r in h.npcs:
			var n: Node3D = h.npcs[r]["node"]
			var d := Vector2(n.global_position.x - at.x, n.global_position.z - at.z).length()
			var close: bool = r == h.here and d < 0.36
			if close and not _inside.get(r, false):
				note("IN MIR", "%s steckt im Spieler (%.2f m), sie: %s" % [r, d, h.npcs[r]["at"]], true)
			if d > 0.5 or not close and d > 0.42:
				_inside[r] = false
			elif close:
				_inside[r] = true
		var said: String = k.hud.feedback.text + " / " + k.hud.feedback_sub.text
		if said != _talk:
			_talk = said
			note("sagt", said)


func stop() -> void:
	_watching = false
	_walk(false)


# ---------------------------------------------------------------- Aufträge

## Den laufenden Auftrag Schritt für Schritt erledigen. Ergebnis: [Sekunden, Zeiten je Schritt]
func mission(room: String) -> Array:
	var m: Dictionary = h.current(room)
	var i0: int = h.mission[room]
	var t0 := now()
	var per := []
	for n in 24:
		if h.finished[room] or h.mission[room] != i0:
			break
		var si: int = h._current_step(room)
		if si < 0:
			break
		var t := now()
		await step(room, m["steps"][si], si)
		per.append("%d:%.1f" % [si + 1, now() - t])
	var secs := now() - t0
	if not h.finished[room]:
		note("OFFEN", "Auftrag %s/%s nicht geschafft, Schritt %d" % [room, m["key"], h._current_step(room) + 1], true)
	note("AUFTRAG", "%s/%s %.2f %s" % [room, m["key"], secs, " ".join(per)])
	return [secs, per]


func step(room: String, s: Dictionary, si: int) -> void:
	var over := func() -> bool: return h._current_step(room) != si or h.finished[room]
	var secs := float(s.get("seconds", 0.0))
	match str(s["do"]):
		"take":
			await take(Rooms.step_items(s)[0])
			await until(over, 1.0)
		"throw":
			await take(s["item"])
			if mode != "keys":
				await look(p.camera.global_position + Vector3(-2, 0.4, 0.5))
			await wait(think)
			if mode == "touch":
				await _lift_finger()
				await finger(2, k.touch._throw_at(), true)
				await finger(2, k.touch._throw_at(), false)
			else:
				await tap_key(KEY_Q)
			await until(over, 1.5)
		"set":
			var th := str(s["thing"])
			if th == "tv":
				await take("tilekontrol")
				if int(h.state[room]["tv"]) == 0:
					await click({"use": "living/tv"}, "Fernseher", func(): return int(h.state[room]["tv"]) != 0)
				if not over.call():
					await click({"use": "living/movie2"}, "Film", over)
			elif th == "apples":
				await take("kalathi")
				while not over.call() and int(h.state[room]["apples"]) < 3:
					var n: int = h.state[room]["apples"]
					if not await click({"use": "garden/tree"}, "Apfel", func(): return int(h.state[room]["apples"]) > n):
						break
				var w := await until(over, 5.0)
				if w > 0.3:
					note("WARTEN", "%.1f s nach dem dritten Apfel" % w)
			else:
				while not over.call():
					var v: int = h.state[room][th]
					if not await click({"use": "%s/%s" % [room, th]}, th, func(): return int(h.state[room][th]) != v or over.call()):
						break
					await until(over, 0.1)
		"use":
			var want := Rooms.step_items(s)
			var things := Rooms.step_things(s)
			if s.has("items"):
				for id in s["items"]:
					if h.steps[room].has("%d:%s" % [si, id]):
						continue
					await take(id)
					await click({"use": "%s/%s" % [room, things[0]]}, "%s → %s" % [id, things[0]], func(): return held() != id or over.call())
					var w := await until(func(): return h.steps[room].has("%d:%s" % [si, id]) or over.call(), 4.0)
					if w > 0.7:
						note("WARTEN", "%.1f s, bis %s zählt" % [w, id])
				return
			if not want.is_empty():
				await take(want[0])
			elif held() != "" and s.get("act", "") != "":
				await put_down()
			var goal := {"take": things[0]} if Ing.ITEMS.has(things[0]) else {"use": "%s/%s" % [room, _nearest(room, things)]}
			var uid: int = k.held_by(k.my_id)
			var going := func() -> bool: return over.call() or _busy(room) or (uid != 0 and (not k.items.has(uid) or k.items[uid]["busy"]))
			await click(goal, "%s → %s" % [want[0] if not want.is_empty() else "Hand", things[0]], going, false, 0.5, over)
			var w := await until(over, secs + 5.0)
			if w < 0.0:
				note("GESCHLUCKT", "Schritt %d zählt nicht: %s" % [si + 1, s["text"]], true)
			elif w > secs + 0.9:
				note("WARTEN", "%.1f s, bis Schritt %d zählt (gedacht %.1f): %s" % [w, si + 1, secs, s["text"]])


func _busy(room: String) -> bool:
	return h._acts.any(func(a): return a["room"] == room)


func _nearest(room: String, things: Array) -> String:
	return "npc" if mode == "keys" and things.has("npc") else str(things[0])


## Nach dem Lob: die Figur anklicken, damit der nächste Auftrag kommt (so sagt es die Karte)
func talk(room: String) -> bool:
	var i: int = h.mission[room]
	var t := now()
	var ms := Time.get_ticks_msec()
	var card := await until(func(): return k.hud.celebrate_panel.modulate.a > 0.5, 9.0)
	note("LOB", "Karte %.1f s nach dem letzten Schritt" % card)
	snap("Lob")
	await wait(0.5)
	while Time.get_ticks_msec() - ms < 1500 and DisplayServer.get_name() == "headless":
		await frame()   # (ohne Bild läuft das Spiel schneller als die Uhr)
	var ok := await click({"use": room + "/npc"}, "Figur ansprechen", func(): return h.mission[room] != i or not h.finished[room])
	note("WEITER", "%.1f s vom letzten Schritt bis zum neuen Auftrag" % (now() - t))
	return ok


# ---------------------------------------------------------------- Küche

func _mine() -> Dictionary:
	var uid: int = k.held_by(k.my_id)
	return k.items[uid] if uid else {}


## Ein Ding in die Hand: ein schon vorbereitetes, das herumliegt, vor einem neuen
func fetch(id: String) -> bool:
	if held() == id:
		return true
	if held() != "":
		await park()
	for uid in k.items:
		var it: Dictionary = k.items[uid]
		if it["id"] == id and it["holder"] == 0 and not it["busy"]:
			return await click({"take": id, "uid": uid}, "nehmen " + id, func(): return held() == id)
	return await click({"take": id}, "nehmen " + id, func(): return held() == id)


## Freier Platz auf der Arbeitsplatte oder dem Tisch
func park() -> void:
	var it := _mine()
	if it.is_empty():
		return
	await until(func(): return it.is_empty() or not it["busy"], 8.0)
	if held() == "":
		return
	var spots := [Vector3(-0.62, 0.9, -3.25), Vector3(-0.95, 0.9, -3.1), Vector3(0.62, 0.9, -3.1), Vector3(-1.25, 0.9, -3.1), Vector3(1.95, 0.9, -3.2),
		Vector3(0.3, 0.75, 0.95), Vector3(-0.35, 0.75, 0.95), Vector3(0.0, 0.75, 1.1), Vector3(0.35, 0.75, 0.05), Vector3(-0.35, 0.75, 0.05)]
	if Ing.is_vessel(held()):
		spots = [Vector3(-0.72, 0.9, -3.2)]
	for s: Vector3 in spots:
		if k.items.values().any(func(o): return o["holder"] == 0 and (o["node"] as Node3D).global_position.distance_to(s) < 0.24):
			continue
		if mode == "keys":
			await go(Vector3(s.x, 0, s.z + 0.9 if s.z < -1 else s.z + 0.8), 0.25)
			await look(s)
			await put_down()
			return
		await put_down(s)
		return
	await put_down()


func dish(card_order := true) -> void:
	var rec: Dictionary = k.recipe()
	var t0 := now()
	var name0: String = rec["key"]
	var rounds := 0
	while k._current_step() >= 0 and rounds < 40:
		rounds += 1
		var i: int = k._current_step()
		var s: Dictionary = rec["steps"][i]
		var t := now()
		match str(s["do"]):
			"wash", "cut":
				for id in s["items"]:
					if not k.steps.has("%d:%s" % [i, id]):
						await prepare(id, s["do"])
			"put":
				for id in s["items"]:
					if not k.steps.has("%d:%s" % [i, id]):
						await put_in(id, s["to"], i)
			"set":
				await fetch(s["tool"])
				var at: Vector3 = World.STOVE_POS + Vector3(-0.2, 0.9, 0.2)
				if s["at"] == "oven":
					if not k.world.doors[k.world.oven_flap]["is_open"]:
						await click({"door": k.world.oven_flap}, "Ofenklappe auf", func(): return k.world.doors[k.world.oven_flap]["is_open"])
						await wait(0.3)
				await click({"kind": "station", "at": s["at"]}, "%s auf den Herd / in den Ofen" % s["tool"], func(): return held() == "")
				var w := await until(func(): return k._step_done(i), 5.0)
				if w > 1.0 or w < 0.0:
					note("WARTEN", "%.1f s, bis es auf dem Herd / im Ofen zählt" % w)
			"cook":
				if s["at"] == "oven" and k.world.doors[k.world.oven_flap]["is_open"]:
					await click({"door": k.world.oven_flap}, "Ofenklappe zu", func(): return not k.world.doors[k.world.oven_flap]["is_open"])
				var sw: int = k.world.switches[s["at"]]
				await click({"door": sw}, "Schalter an", func(): return k.world.doors[sw]["is_open"])
				var w := await until(func(): return k._step_done(i), 20.0)
				note("WARTEN", "%.1f s Kochzeit" % w)
				snap("gar")
				await click({"door": sw}, "Schalter aus", func(): return not k.world.doors[sw]["is_open"])
			"serve":
				if k.world.station_at(k.items[_uid(s["tool"])]["node"].global_position) == "oven" and not k.world.doors[k.world.oven_flap]["is_open"]:
					await click({"door": k.world.oven_flap}, "Ofenklappe auf", func(): return k.world.doors[k.world.oven_flap]["is_open"])
					await wait(0.3)
				await fetch(s["tool"])
				await click({"kind": "bowl"}, "anrichten", func(): return _mine().get("busy", false) or k._step_done(i))
				var w := await until(func(): return k._step_done(i), 8.0)
				note("WARTEN", "%.1f s Anrichten" % w)
			"mix":
				await fetch("koutali")
				await click({"kind": "bowl"}, "umrühren", func(): return _mine().get("busy", false) or k._step_done(i))
				var w := await until(func(): return k._step_done(i), 8.0)
				note("WARTEN", "%.1f s Umrühren" % w)
		note("SCHRITT", "%s %d %s %.1f s %s" % [name0, i + 1, s["do"], now() - t, "" if k._step_done(i) else "NICHT ERLEDIGT"])
	note("REZEPT", "%s %.1f %s" % [name0, now() - t0, "fertig" if k._current_step() < 0 else "NICHT FERTIG"])


func _uid(id: String) -> int:
	for uid in k.items:
		if k.items[uid]["id"] == id:
			return uid
	return 0


func prepare(id: String, what: String) -> void:
	var rec: Dictionary = k.recipe()
	if what == "cut" and Ing.wash_needed(rec, id) and not k.items.values().any(func(it): return it["id"] == id and it["washed"]):
		await prepare(id, "wash")
	await fetch(id)
	if held() != id:
		return
	var it := _mine()
	if what == "wash":
		if not k.world.water_running():
			for i in k.world.doors.size():
				if k.world.doors[i]["name"] == "η βρύση":
					await click({"door": i}, "Hahn", func(): return k.world.water_running())
		await click({"kind": "sink"}, "waschen " + id, func(): return it["busy"] or it["washed"])
		var w := await until(func(): return it["washed"], 6.0)
		if w > 2.5 or w < 0.0:
			note("WARTEN", "%.1f s Waschen %s" % [w, id])
	else:
		await click({"kind": "cutboard"}, "schneiden " + id, func(): return it["busy"] or it["cut"])
		var w := await until(func(): return it["cut"] and not it["busy"], 6.0)
		if w > 2.5 or w < 0.0:
			note("WARTEN", "%.1f s Schneiden %s" % [w, id])


func put_in(id: String, to: String, i: int) -> void:
	if to != "dish":
		# Pfanne oder Blech muss draußen stehen
		if _uid(to) == 0:
			await fetch(to)
			await park()
	if Ing.needs_cut(id) and not k.items.values().any(func(it): return it["id"] == id and it["cut"]):
		await prepare(id, "cut")
	elif Ing.wash_needed(k.recipe(), id) and not k.items.values().any(func(it): return it["id"] == id and it["washed"]):
		await prepare(id, "wash")
	else:
		await fetch(id)
	var goal := {"kind": "bowl"} if to == "dish" else {"loose": _uid(to)}
	var key_of := "%d:%s" % [i, id]
	await click(goal, "%s → %s" % [id, to], func(): return k.steps.has(key_of) or held() != id or _mine().get("busy", false))
	var w := await until(func(): return k.steps.has(key_of), 6.0)
	if w > 1.6 or w < 0.0:
		note("WARTEN", "%.1f s, bis %s im Gefäß zählt" % [w, id])
