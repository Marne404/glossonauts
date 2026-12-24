extends Node3D
## Streuen (Salz, Pfeffer, Ρίγανη) und Schütten aus dem Glas (Joghurt, Oliven) in Schüssel, Pfanne oder Blech.
## Läuft auf jedem Gerät für sich (Ereignis "sprinkle", siehe _sprinkle in kitchen.gd): Streuer oder Glas wird herangeführt,
## umgedreht, aus dem Handgelenk geschüttelt, wieder aufgerichtet und kehrt an seinen Platz zurück. Die linke Hand hält so
## lange den Deckel. Jedes Korn und jede Olive fällt genau auf den Platz, an dem das Gericht sie danach zeigt
## (Dish.sprinkle, Dish.olive_spots) – beim Ankommen springt also nichts.
## Der Spielstand hängt nicht hieran: Ankommen (ARRIVE) und Wegräumen (GONE) zählt allein der Host.

const Ing := preload("res://scripts/ingredients.gd")
const Items := preload("res://scripts/items.gd")
const Dish := preload("res://scripts/dish.gd")
const Shapes := preload("res://scripts/shapes.gd")
const Grip := preload("res://scripts/grip.gd")

## Zeiten in Sekunden ab dem Klick: ist im Gericht, ist zurück am Platz
const ARRIVE := {"alati": 1.55, "piperi": 1.55, "rigani": 1.66, "giaourti": 1.62, "elies": 1.62}
const GONE := 2.35
const TRAVEL := 0.42
## Die vier Schläge liegen auf denen der Aufnahme shake.ogg
const SOUND_AT := 0.5
const HITS := [0.56, 0.86, 1.05, 1.31]
## Kippen: anfangen, ganz gekippt, aufrichten, wieder aufrecht
const TILT_TIMES := {"shake": [0.3, 0.52, 1.4, 1.62], "scoop": [0.36, 0.58, 1.34, 1.58]}
const TILT := {"alati": 2.0, "piperi": 2.0, "rigani": 2.05, "giaourti": 1.95, "elies": 1.95}
## Wo die Öffnung über dem Gericht steht (x rechts, y hoch, z zum Spieler): rechts vorn, damit der Arm nichts verdeckt
const MOUTH := {"shake": Vector3(0.105, 0.19, 0.05), "scoop": Vector3(0.09, 0.19, 0.045)}
## Salz- und Pfefferstreuer sind winzig: beim Streuen etwas größer, sonst verschwinden sie in der Hand
const BIG := {"alati": 1.4, "piperi": 1.4}
## Hier treffen sich Glas und Deckel wieder: vor dem Gericht, damit die Arme es nicht verdecken
const MEET := Vector3(0.12, 0.17, 0.4)
const LEAN := Vector3(-0.9, 0.0, -0.44)
## Deckel: abheben, wieder drauf
const LID := [0.05, 0.34, 1.5, 1.7]
## Ab wann es zurückgeht (ohne und mit Deckel)
const HOME := [1.6, 1.72]
const BLOBS := [0.6, 0.83, 1.06]
const BLOB_TO := [Vector3(-0.03, 0, -0.02), Vector3(0.035, 0, 0.02), Vector3(-0.01, 0, 0.03)]
const BLOB_R := 0.043
const CREAM := Color("fffdf6")

static var _open := {}
static var _meshes := {}
## Wer gerade das Schild über dem Gericht ausblendet (die Hand ist genau davor)
static var _covering := {}

var k: Node3D
var who := 0
var uid := 0
var vuid := 0
var id := ""
var style := ""
var node: Node3D
var t := 0.0
var recipe_i := 0
var h := 0.1
var grip_y := 0.04
var grip := {}
var size := 1.0
var leave := 1.6
var frame := Basis()
var centre := Vector3.ZERO
## Losgelassen: rückt um das Gericht herum zur Seite und macht dem Nächsten Platz (0 bis 1)
var aside := 0.0
var start := Transform3D()
var start_c := Vector3.ZERO
var home := Vector3.ZERO
var home_scale := 1.0
var back := Transform3D()
var going_home := false
var hand := true
var sounds := 0
var rng := RandomNumberGenerator.new()

var lid: MeshInstance3D
var lid_at := Vector3.ZERO
## Was fällt, im Raum des Gerichts
var dish: Node3D
var mm: MultiMesh
var goal: Array[Transform3D] = []
var born := PackedFloat32Array()
var from := PackedVector3Array()
var state := PackedByteArray()
var left := 0
## Oliven im Glas
var jar: MultiMesh
var jar_shift := 0.0
var out_n := 0
var cream: MeshInstance3D
var blobs: Array[MeshInstance3D] = []
var strand: MeshInstance3D
var _hide := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.ZERO)


## Beginnt die Animation auf diesem Gerät. extra = "wer|Ding|Zutat|Blickrichtung|Gefäß (0 = auf dem Tisch)"
static func play(kitchen: Node3D, at: Vector3, extra: String) -> void:
	var p := extra.split("|")
	if p.size() != 5 or int(p[4]) != 0 and not kitchen.items.has(int(p[4])) or not kitchen.items.has(int(p[1])) or not ARRIVE.has(p[2]):
		return
	var fx := new()
	fx.k = kitchen
	fx.who = int(p[0])
	fx.uid = int(p[1])
	fx.id = p[2]
	fx.vuid = int(p[4])
	fx.frame = Basis(Vector3.UP, float(p[3]))
	fx.centre = at
	# vor kitchen.gd: hat jemand etwas Neues in der Hand, ist das Alte losgelassen, bevor dort die Hände gerechnet werden
	fx.process_priority = -1
	kitchen.add_child(fx)


func _ready() -> void:
	var it: Dictionary = k.items[uid]
	node = it["node"]
	style = Ing.style(id)
	h = it["h"]
	recipe_i = k.recipe_i
	rng.seed = uid
	it["busy"] = true
	it["holder"] = 0
	# bewegt wird das Ding von hier, nicht vom Zustand des Hosts (kitchen.gd: _apply_snapshot)
	it["led"] = true
	grip_y = h * 0.32
	start = node.global_transform.orthonormalized()
	start_c = start * Vector3(0, grip_y, 0)
	home = start.origin
	if k.sources.has(id):
		home = (k.sources[id] as Node3D).global_position - Vector3(0, h * 0.5, 0)
		if k.source_looks.has(id):
			home_scale = (k.source_looks[id] as Node3D).scale.x
			home.y = (k.source_looks[id] as Node3D).global_position.y
	_unscrew(it)
	leave = HOME[1 if lid else 0]
	grip = (k.holding._grip(it) as Dictionary).duplicate()
	grip["thick"] = grip["r"]
	grip["at"] = Vector3(0, grip_y, 0)
	k.holding.guide_item(who, uid, leave + 0.14, {"grip": grip})
	if lid:
		k.holding.guide(who, lid, LID[3] + 0.08, {"hand": 0, "at": Vector3(0, 0.012, 0)})
		k.sfx.play("pick", start_c)
	dish = Node3D.new()
	add_child(dish)
	_prepare()
	_process(0.0)


func _exit_tree() -> void:
	_let_go()
	_cover(false)


# ---------------------------------------------------------------- jedes Bild

func _process(delta: float) -> void:
	t += delta
	if not k.items.has(uid) or not is_instance_valid(node) or node.is_queued_for_deletion():
		# weggeräumt: am Ende, oder mittendrin (von vorn)
		queue_free()
		return
	visible = k.house.sees(centre)
	if hand and (k.held_by(who) != 0 or (who != k.my_id and not k.peers.has(who)) or _too_far()):
		# hat schon etwas Neues, ist weg oder zu weit: das Ding macht allein weiter
		_let_go()
	if dish and (recipe_i != k.recipe_i or not _follow_dish()):
		# anderes Rezept, oder das Blech ist weg: nichts mehr hineinschütten
		_drop_dish()
		if not going_home:
			t = maxf(t, TILT_TIMES[style][2])
	elif dish and _arrived():
		# jetzt zeigt das Gericht dasselbe an derselben Stelle
		_drop_dish()
	if not hand and t < TILT_TIMES[style][2]:
		aside = move_toward(aside, 1.0, delta * 3.0)
	_move_item()
	if lid:
		_move_lid()
	if jar:
		_move_jar()
	if dish:
		if mm:
			if style == "shake":
				_grains()
			else:
				_olives()
		elif cream:
			_yogurt()
	if style == "shake" and sounds == 0 and t >= SOUND_AT:
		sounds = 1
		k.sfx.play("shake", centre, 0.04)
	_cover(vuid == 0 and t < leave + 0.1, delta)


func _s(a: float, b: float) -> float:
	return smoothstep(a, b, t)


## Schlag aus dem Handgelenk: schnell hinunter, weich zurück; 1 = genau auf dem Schlag
func _flick() -> float:
	if style != "shake":
		return 0.0
	var f := 0.0
	for hit: float in HITS:
		var d := t - hit
		if d > -0.13 and d < 0.17:
			f = maxf(f, smoothstep(-0.13, 0.0, d) if d < 0.0 else 1.0 - smoothstep(0.0, 0.17, d))
	return f


func _move_item() -> void:
	var to_home: float = leave
	if t >= to_home:
		if not going_home:
			going_home = true
			back = node.global_transform
		var u := clampf((t - to_home) / (GONE - 0.1 - to_home), 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		node.global_transform = Transform3D(Basis(back.basis.get_rotation_quaternion().slerp(Quaternion.IDENTITY, minf(e * 1.6, 1.0))),
			back.origin.lerp(home, e) + Vector3(0, sin(e * PI) * 0.22, 0))
		_resize(lerpf(BIG.get(id, 1.0), home_scale, e))
		return
	_resize(lerpf(1.0, BIG.get(id, 1.0), _s(0.0, TRAVEL)))
	var tt: Array = TILT_TIMES[style]
	var full: float = TILT[id]
	var w := _s(tt[0], tt[1]) * (1.0 - _s(tt[2], tt[3]))
	var mouth: Vector3 = MOUTH[style]
	var extra := 0.0
	var dip := 0.0
	if style == "shake":
		# kleiner Kreis über dem Gericht, dazu die Schläge
		var a := _circle()
		mouth += Vector3(cos(a) * 0.04, 0.0, -sin(a) * 0.035) * w
		var f := _flick()
		extra = (f * 0.55 - 0.2) * w
		dip = f * 0.02 * w
	else:
		# sanft rütteln, damit es nachrutscht
		extra = sin(t * 21.0) * 0.07 * w * (1.0 - _s(1.15, 1.35))
		dip = absf(sin(t * 21.0)) * 0.006 * w
	# kurz ausholen, bevor es kippt
	extra -= 0.16 * _s(0.12, 0.3) * (1.0 - _s(0.3, 0.46))
	var from_side := Basis(Vector3.UP, smoothstep(0.0, 1.0, aside) * 2.2) * frame
	var axis := Vector3.UP.cross((from_side * LEAN).normalized()).normalized()
	var c := centre + from_side * mouth - Basis(axis, full) * Vector3(0, (h - grip_y) * size, 0) - Vector3(0, dip, 0)
	if lid:
		c = c.lerp(centre + frame * MEET, _s(tt[2] - 0.05, LID[3]))
	var go := _s(0.0, TRAVEL)
	var upright := Basis(start.basis.get_rotation_quaternion().slerp(frame.get_rotation_quaternion(), go))
	var turned := Basis(axis, full * w + extra) * upright
	c = start_c.lerp(c, go) + Vector3(0, sin(go * PI) * 0.07, 0)
	if hand and not k.holding._own(who):
		# eine Figur hat kurze Arme: das Ding kommt nur so weit, wie sie sich schon hingebeugt hat
		var arm: Vector3 = k.holding._shoulder(who)
		c = arm + (c - arm).limit_length(lerpf(0.48, 0.66, _s(0.1, 0.7)))
	node.global_transform = Transform3D(turned, c - turned * Vector3(0, grip_y * size, 0))


## Größe des Dings; die Hand schließt sich entsprechend
func _resize(s: float) -> void:
	if s == size:
		return
	size = s
	(k.items[uid]["visual"] as Node3D).scale = Vector3.ONE * s
	grip["at"] = Vector3(0, grip_y * s, 0)
	grip["r"] = float(grip["thick"]) * s


## Winkel des kleinen Kreises: beim Schlag i mitten im Viertel i
func _circle() -> float:
	for i in HITS.size():
		if t < HITS[i]:
			var before: float = HITS[i - 1] if i > 0 else HITS[0] - 0.2
			return (i - 0.5 + clampf((t - before) / (HITS[i] - before), 0.0, 1.0)) * TAU / 4.0
	return 3.5 * TAU / 4.0


func _mouth() -> Vector3:
	return node.global_transform * Vector3(0, h * 0.97 * size, 0)


# ---------------------------------------------------------------- Hände

func _too_far() -> bool:
	return t > TRAVEL and node.global_position.distance_to(k.holding._shoulder(who)) > (1.5 if k.holding._own(who) else 1.3)


func _let_go() -> void:
	if not hand or k == null:
		return
	hand = false
	for i in 2:
		var gd: Dictionary = k.holding.guides.get("%d:%d" % [who, i], {})
		if not gd.is_empty() and is_same(gd["node"], node if i == 1 else lid):
			k.holding.release(who, i)


## Das Schild „το μπολ“ hängt genau dort, wo geschüttelt wird: solange unsichtbar.
func _cover(on: bool, delta := 1.0) -> void:
	if on:
		_covering[get_instance_id()] = k
	else:
		_covering.erase(get_instance_id())
	if k == null or not is_instance_valid(k.world) or not is_instance_valid(k.world.dish_label):
		return
	var label: Label3D = k.world.dish_label
	var a := move_toward(label.modulate.a, 0.0 if _covering.values().has(k) else 1.0, delta * 5.0)
	if a != label.modulate.a:
		label.modulate.a = a
		label.outline_modulate.a = a


# ---------------------------------------------------------------- Deckel

## Zerlegt das Aussehen in Gefäß und Deckel (einmal je Zutat, danach fertig zur Hand).
func _unscrew(it: Dictionary) -> void:
	var visual: Node3D = it["visual"]
	if not id in ["rigani", "giaourti", "elies"]:
		return
	if not _open.has(id):
		_open[id] = _take_apart(visual)
	var parts: Dictionary = _open[id]
	if parts.is_empty():
		return
	for m: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if id != "elies" or m.mesh.get_surface_count() > 1:
			m.visible = false
	if parts["body"]:
		var body := MeshInstance3D.new()
		body.mesh = parts["body"]
		visual.add_child(body)
		var fill := MeshInstance3D.new()
		fill.mesh = _ball()
		fill.material_override = _colour("cream", CREAM) if id == "giaourti" else _colour("herb", Color("6f8430"))
		fill.scale = parts["fill"]
		fill.position.y = parts["rim"]
		visual.add_child(fill)
		if id == "giaourti":
			# ein weicher Gipfel darauf
			var peak := fill.duplicate() as MeshInstance3D
			peak.scale *= Vector3(0.45, 1.3, 0.45)
			peak.position += Vector3(0.008, 0.003, 0.004)
			visual.add_child(peak)
	else:
		_fill_jar(visual)
	lid = MeshInstance3D.new()
	lid.mesh = parts["lid"]
	lid_at = parts["lid_at"]
	add_child(lid)


func _take_apart(visual: Node3D) -> Dictionary:
	for m: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if id == "elies":
			# Glas ist ein eigenes Teil; im anderen sind Deckel und Oliven je eine Fläche
			if m.mesh.get_surface_count() > 1:
				var a := _part(m.mesh, 0, Transform3D(), -INF, INF)
				return {"body": null, "lid": a[0], "lid_at": a[1]}
			continue
		var xf := m.transform
		var up := m.get_parent()
		while up != visual:
			xf = (up as Node3D).transform * xf
			up = up.get_parent()
		# Höhe der Fuge als Anteil: angeglichenes Paketmodell bzw. eigene Form
		var packed := ResourceLoader.exists(Items.PACKED + ("yogurt" if id == "giaourti" else "oregano") + ".res") \
			and not Items.own("yogurt" if id == "giaourti" else "oregano")
		var cut := h * ((0.765 if packed else 0.905) if id == "giaourti" else (0.728 if packed else 0.8))
		var top := _part(m.mesh, 0, xf, cut, INF)
		var r := float(it_width()) * 0.5
		return {"body": _part(m.mesh, 0, xf, -INF, cut, false)[0], "lid": top[0], "lid_at": top[1], "rim": cut - h * 0.035,
			"fill": Vector3(r * 0.86, h * 0.05, r * 0.86) if id == "giaourti" else Vector3(r * 0.7, h * 0.04, r * 0.7)}
	return {}


func it_width() -> float:
	return k.items[uid]["w"]


## Die Dreiecke zwischen zwei Höhen als eigenes Mesh. Ergebnis: [Mesh, Ort]; der Ursprung liegt in der Mitte unten (moved).
static func _part(mesh: Mesh, surface: int, xf: Transform3D, low: float, high: float, moved := true) -> Array:
	var src := mesh.surface_get_arrays(surface)
	var vs: PackedVector3Array = xf * (src[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var idx: PackedInt32Array = src[Mesh.ARRAY_INDEX] if src[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
	var keep := PackedInt32Array()
	var box := AABB()
	for i in range(0, idx.size(), 3):
		var y := (vs[idx[i]].y + vs[idx[i + 1]].y + vs[idx[i + 2]].y) / 3.0
		if y < low or y >= high:
			continue
		for j in 3:
			box = AABB(vs[idx[i]], Vector3.ZERO) if keep.is_empty() else box.expand(vs[idx[i + j]])
			keep.append(idx[i + j])
	var at := Vector3(box.get_center().x, box.position.y, box.get_center().z) if moved else Vector3.ZERO
	for i in vs.size():
		vs[i] -= at
	src[Mesh.ARRAY_VERTEX] = vs
	src[Mesh.ARRAY_INDEX] = keep
	var out := ArrayMesh.new()
	if not keep.is_empty():
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src)
		out.surface_set_material(0, mesh.surface_get_material(surface))
	return [out, at]


## Die linke Hand hebt den Deckel ab, hält ihn daneben und setzt ihn wieder auf.
func _move_lid() -> void:
	var on := node.global_transform * Transform3D(Basis(), lid_at * size)
	var w := _s(LID[0], LID[1]) * (1.0 - _s(LID[2], LID[3]))
	if w <= 0.0:
		if t >= LID[3] and sounds < 2:
			sounds = 2
			k.sfx.play("put", node.global_position, 0.05, -9.0)
		lid.global_transform = on
		lid.scale = (k.items[uid]["visual"] as Node3D).scale
		return
	var side: Vector3
	var turn := frame
	if hand and k.holding._own(who):
		side = k.player.camera.to_global(Vector3(-0.17 * k.player._narrow(), -0.2, -0.52))
	elif hand:
		side = (k.peers[who]["scout"] as Scout).to_global(Vector3(-0.24, 0.92, -0.38))
	else:
		side = centre + frame * Vector3(-0.05, 0.1, 0.34)
	turn = turn * Basis(Vector3.UP, 1.3 * w) * Basis(Vector3.RIGHT, 0.35 * w)
	lid.global_transform = Transform3D(Basis(on.basis.get_rotation_quaternion().slerp(turn.get_rotation_quaternion(), w)),
		on.origin.lerp(side, w) + on.basis.y * sin(minf(w * 2.0, 1.0) * PI) * 0.035 + Vector3(0, sin(w * PI) * 0.04, 0))


# ---------------------------------------------------------------- das Gericht

## Das Gefäß (und was darin liegt) kann inzwischen bewegt werden: mitgehen. Falsch: es ist nicht mehr da.
func _follow_dish() -> bool:
	if vuid == 0:
		dish.global_transform = Transform3D(Basis(), k.bowl_contents.global_position)
		return true
	if not k.items.has(vuid) or not is_instance_valid(k.items[vuid]["node"]):
		return false
	var v: Dictionary = k.items[vuid]
	dish.global_transform = (v["node"] as Node3D).global_transform.orthonormalized() \
		* Transform3D(Basis(), Vector3(0, 0.013 if v["id"] == "tigani" else 0.006, 0))
	return true


func _arrived() -> bool:
	return k.done.has(id) if vuid == 0 else k.items.has(vuid) and (k.items[vuid]["in"] as Dictionary).has(id)


func _drop_dish() -> void:
	dish.queue_free()
	dish = null
	mm = null
	cream = null
	strand = null
	blobs.clear()


## Alles, was fallen wird, einmal anlegen (noch unsichtbar)
func _prepare() -> void:
	_follow_dish()
	var key: String = k.recipe()["key"]
	var already: Dictionary = k.done if vuid == 0 else k.items[vuid]["in"]
	if id == "giaourti":
		cream = Shapes.node("cream")
		cream.visible = false
		dish.add_child(cream)
		for i in BLOBS.size():
			blobs.append(_white(_ball()))
		strand = _white(_stick())
		return
	var fill := Dish.FILL if key in ["salad", "fries"] else 1.0
	var mesh: Mesh
	var material: Material = null
	if style == "shake":
		var tmp := Node3D.new()
		Dish.sprinkle(tmp, key, id, already)
		for m: MultiMeshInstance3D in tmp.get_children():
			mesh = m.multimesh.mesh
			material = m.material_override
			for i in m.multimesh.instance_count:
				goal.append(m.multimesh.get_instance_transform(i))
		tmp.free()
	else:
		goal = Dish.olive_spots(key, already)
		var one := Items.form("olive" if key == "salad" else "olive_ring")
		mesh = one.mesh
		material = one.material_override
		one.free()
	if goal.is_empty():
		return
	var n := goal.size()
	for i in n:
		goal[i] = Transform3D(Basis.from_scale(Vector3.ONE * fill)) * goal[i]
	born.resize(n)
	from.resize(n)
	state.resize(n)
	left = n
	for i in n:
		if style == "shake":
			# es fällt dort, wo der Streuer beim Kreisen gerade ist
			var p := frame.inverse() * goal[i].origin
			var q := int(fposmod(atan2(-p.z, p.x), TAU) / TAU * 4.0) % 4
			if rng.randf() < 0.35:
				q = rng.randi() % 4
			born[i] = HITS[q] - 0.03 + rng.randf() * 0.09
		else:
			born[i] = 0.55 + 0.68 * i / n + rng.randf() * 0.03
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, _hide)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = material
	mi.custom_aabb = AABB(Vector3(-0.35, -0.1, -0.35), Vector3(0.7, 0.7, 0.7))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dish.add_child(mi)


## Körner: fallen, hüpfen einmal kurz und bleiben liegen. Kräuter schaukeln langsamer herunter.
func _grains() -> void:
	if left == 0:
		return
	var herb := id == "rigani"
	var fall := 0.4 if herb else 0.25
	var mouth := Vector3.INF
	for i in goal.size():
		if state[i] == 2 or t < born[i]:
			continue
		if state[i] == 0:
			state[i] = 1
			if mouth == Vector3.INF:
				mouth = dish.global_transform.affine_inverse() * _mouth()
			var spread := 0.026 if herb else 0.014
			from[i] = mouth + Vector3(rng.randf_range(-spread, spread), rng.randf_range(-0.01, 0.01), rng.randf_range(-spread, spread))
		var g := goal[i]
		var u := (t - born[i]) / fall
		if u < 1.0:
			var y := u * (0.35 + 0.65 * u) if not herb else u
			var p := from[i].lerp(g.origin, u)
			p.y = lerpf(from[i].y, g.origin.y + 0.002, y)
			if herb:
				var sway := sin(u * 9.0 + i) * 0.016 * sin(u * PI)
				p += Vector3(sway, 0, sway * 0.6)
			var big := lerpf(1.6 if herb else 2.2, 1.0, u * u)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3(0.6, 0.0, 0.8), (1.0 - u) * (7.0 + i % 5)) * g.basis * Basis.from_scale(Vector3.ONE * big), p))
		elif u < 1.35 and not herb:
			var v := (u - 1.0) / 0.35
			mm.set_instance_transform(i, Transform3D(g.basis, g.origin + Vector3(0, sin(v * PI) * 0.007, 0)))
		else:
			state[i] = 2
			left -= 1
			mm.set_instance_transform(i, g)


# ---------------------------------------------------------------- Oliven

## Die 19 Oliven im Glas, einzeln beweglich (gleiche Plätze wie in items.gd, "olive_jar")
func _fill_jar(visual: Node3D) -> void:
	var one := Items.form("olive")
	jar = MultiMesh.new()
	jar.transform_format = MultiMesh.TRANSFORM_3D
	jar.mesh = one.mesh
	jar.instance_count = 19
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = jar
	mi.material_override = one.material_override
	one.free()
	mi.custom_aabb = AABB(Vector3(-0.08, 0, -0.08), Vector3(0.16, 0.16, 0.16))
	visual.add_child(mi)


## Gekippt rutschen sie zur Öffnung und auf die untere Seite; jede, die herausrollt, macht der nächsten Platz.
func _move_jar() -> void:
	if going_home and out_n < 0:
		return
	var w := _s(0.42, 0.62) * (1.0 - _s(1.36, 1.6))
	jar_shift = lerpf(jar_shift, float(maxi(out_n, 0)), 0.35)
	var low := (node.global_basis.inverse() * Vector3.DOWN) * Vector3(1, 0, 1)
	var a0 := atan2(low.z, low.x) if low.length() > 0.05 else 0.0
	for i in 19:
		if i < out_n:
			jar.set_instance_transform(i, _hide)
			continue
		# aufrecht: von unten aufgefüllt (die letzten liegen zuunterst)
		var j := 18 - i
		var a := TAU * (j % 6) / 6.0 + (j / 6) * 0.5
		var r := 0.0 if j == 18 else 0.031
		var p := Vector3(cos(a) * r, 0.014 + (j / 6) * 0.022, sin(a) * r)
		if w > 0.0:
			var s := maxf(i - jar_shift, 0.0)
			var row := floorf(s / 3.0)
			# dicht, aber nicht in Reih und Glied
			var b := a0 + (fposmod(s, 3.0) - 1.0) * 0.75 + 0.2 * sin(i * 2.6)
			var r2 := 0.033 - 0.009 * absf(sin(i * 1.7))
			var q := Vector3(cos(b) * r2, 0.118 - row * 0.02 + 0.006 * sin(i * 4.1), sin(b) * r2)
			p = p.lerp(q, w)
		jar.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(j + w * 2.0, j * 2.0, w * 3.0)) * Basis.from_scale(Vector3.ONE * Dish.OLIVE_R),
			p + Vector3(0, Dish.OLIVE_R, 0)))
	if going_home:
		out_n = -1


## Eine nach der anderen kullert heraus, hüpft zweimal und bleibt liegen.
func _olives() -> void:
	if left == 0:
		return
	for i in goal.size():
		if state[i] == 2 or t < born[i]:
			continue
		var g := goal[i]
		if state[i] == 0:
			state[i] = 1
			from[i] = dish.global_transform.affine_inverse() * _mouth()
			out_n = i + 1
		var s := t - born[i]
		var land := g.origin.lerp(from[i], 0.22)
		land.y = g.origin.y
		var second := g.origin.lerp(land, 0.3)
		var p: Vector3
		if s < 0.2:
			var u := s / 0.2
			p = from[i].lerp(land, u)
			p.y = lerpf(from[i].y, land.y, u * (0.15 + 0.85 * u))
		elif s < 0.35:
			var u := (s - 0.2) / 0.15
			if state[i] == 1:
				state[i] = 3
				if i % 2 == 0:
					k.sfx.play("plop", centre, 0.12, -5.0)
			p = land.lerp(second, u) + Vector3(0, sin(u * PI) * 0.026, 0)
		elif s < 0.46:
			var u := (s - 0.35) / 0.11
			p = second.lerp(g.origin, u) + Vector3(0, sin(u * PI) * 0.008, 0)
		else:
			state[i] = 2
			left -= 1
			mm.set_instance_transform(i, g)
			continue
		var way := (g.origin - from[i]) * Vector3(1, 0, 1)
		var spin := Vector3.UP.cross(way).normalized() if way.length() > 0.01 else Vector3.RIGHT
		# Ringe (Pizza) sind klein: im Flug etwas größer
		var big := lerpf(1.6, 1.0, minf(s / 0.35, 1.0)) if vuid else 1.0
		mm.set_instance_transform(i, Transform3D(Basis(spin, (s / 0.46 - 1.0) * 7.0) * g.basis * Basis.from_scale(Vector3.ONE * big), p))


# ---------------------------------------------------------------- Joghurt

## Dicke Kleckse: quellen aus dem Becher, ziehen einen Faden, plumpsen, laufen breit und werden zur glatten Fläche.
func _yogurt() -> void:
	var inv := dish.global_transform.affine_inverse()
	var mouth := inv * (_mouth() - Vector3(0, 0.01, 0))
	var axis_down := (inv.basis * node.global_basis.y).normalized()
	var spread := 0.0
	var tall := 0.0
	strand.visible = false
	for i in blobs.size():
		var b := blobs[i]
		var s: float = t - BLOBS[i]
		if s <= 0.0:
			b.visible = false
			continue
		b.visible = true
		var to: Vector3 = frame * (BLOB_TO[i] as Vector3)
		to.y = 0.022 + 0.008 * i
		var hang := mouth + axis_down * 0.012 + Vector3(0, -0.03, 0)
		if s < 0.2:
			var u := s / 0.2
			var e := u * u * (3.0 - 2.0 * u)
			b.position = (mouth - axis_down * 0.015).lerp(hang, e)
			b.scale = Vector3(1.0, lerpf(0.7, 1.25, e), 1.0) * BLOB_R * lerpf(0.35, 0.92, e)
		elif s < 0.35:
			var u := (s - 0.2) / 0.15
			b.position = hang.lerp(to, u)
			b.position.y = lerpf(hang.y, to.y + BLOB_R * 0.4, u * (0.4 + 0.6 * u))
			b.scale = Vector3(0.88, 1.35, 0.88) * BLOB_R
			# der Faden zum Becher wird dünner und reißt
			strand.visible = u < 0.85
			var top := mouth + Vector3(0, 0.005, 0)
			var mid := (top + b.position) * 0.5
			var line := b.position - top
			strand.transform = Transform3D(Basis(Quaternion(Vector3.UP, line.normalized())) * Basis.from_scale(Vector3(0.011 * (1.0 - u), line.length(), 0.011 * (1.0 - u))), mid)
		else:
			var v := s - 0.35
			if sounds <= i + 2 and b.get_meta("fell", false) == false:
				b.set_meta("fell", true)
				k.sfx.play("plop", centre, 0.1, -1.0)
			# platt, federt nach, sinkt ein
			var wob := exp(-v * 9.0) * cos(v * 24.0)
			var flat := 0.42 - 0.17 * wob - 0.12 * smoothstep(0.1, 0.5, v)
			b.scale = Vector3(1.32 + 0.22 * wob, flat, 1.32 + 0.22 * wob) * BLOB_R
			b.position = to + Vector3(0, BLOB_R * flat * 0.3, 0)
			var k1 := 1.0 - exp(-v * 11.0) * cos(v * 15.0)
			spread += k1 * [0.62, 0.22, 0.16][i]
			tall += k1 * [0.5, 0.28, 0.22][i]
	cream.visible = spread > 0.02
	if cream.visible:
		var end := _s(1.4, 1.58)
		cream.scale = Vector3(lerpf(spread, 1.0, end), maxf(lerpf(tall, 1.0, end), 0.05), lerpf(spread, 1.0, end))


# ---------------------------------------------------------------- Meshes und Materialien (einmal, dann wiederverwendet)

func _white(mesh: Mesh) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _colour("cream", CREAM)
	m.visible = false
	dish.add_child(m)
	return m


static func _ball() -> Mesh:
	if not _meshes.has("ball"):
		var s := SphereMesh.new()
		s.radius = 1.0
		s.height = 2.0
		s.radial_segments = 18
		s.rings = 10
		_meshes["ball"] = s
	return _meshes["ball"]


static func _stick() -> Mesh:
	if not _meshes.has("stick"):
		var c := CylinderMesh.new()
		c.top_radius = 1.0
		c.bottom_radius = 1.0
		c.height = 1.0
		c.radial_segments = 8
		c.rings = 1
		_meshes["stick"] = c
	return _meshes["stick"]


static func _colour(name_: String, c: Color) -> Material:
	if not _meshes.has(name_):
		_meshes[name_] = Items.mat(c)
	return _meshes[name_]
