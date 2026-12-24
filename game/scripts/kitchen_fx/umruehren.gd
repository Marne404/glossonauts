extends RefCounted
## Umrühren mit dem Löffel (Obstsalat, Tzatziki). kitchen.gd: begin() auf jedem Gerät (Ereignis "mix"), tick() jedes Bild,
## cancel() bei neuem Rezept und „von vorn“. Solange der Löffel hier geführt wird, hat er it["led"].
## Der Host erfährt über k._mixed / k._mix_over, wann der Schritt getan und der Löffel wieder frei ist.
## Ablauf: Löffel schräg eintauchen, linke Hand an den Schüsselrand, rühren (Weg und Essen: ruehrbahn.gd), herausheben,
## am Rand abstreifen, einmal antippen (leises „Kling“), zurück in die Hand.

const Bahn := preload("res://scripts/kitchen_fx/ruehrbahn.gd")
const Dish := preload("res://scripts/dish.gd")
const Items := preload("res://scripts/items.gd")
const Shapes := preload("res://scripts/shapes.gd")
const Grip := preload("res://scripts/grip.gd")
const Mesh3 := preload("res://scripts/scout/mesh3.gd")

## Abstreifen von … bis, Antippen, Löffel frei (Sekunden seit dem Klick)
const WIPE := 1.54
const WIPED := 1.68
const TAP := 1.77
const FREE := 1.86
## In der Hand ist der Löffel klein; zum Rühren wächst er etwas, sonst verdeckt die Faust die ganze Schüssel
const GROW := 1.4
## Laffe und Griffstelle auf dem Löffel (x)
const SCOOP_X := -0.068
const GRIP_X := 0.072
## Oberkante des Schüsselrands (ab Schüsselboden)
const RIM := Vector2(0.169, 0.104)
## So weit beugt man sich vor
const LEAN := 0.34

var k: Node3D
var t := -1.0
var uid := 0
var who := 0
var _node: Node3D
var _from := Transform3D()
var _near := Vector3.BACK       # von der Schüssel zum Spieler
var _reach := 0.0               # so weit weg stand er
var _held := false              # der Löffel gehört noch uns
var _stage: Node3D              # das Essen in Bewegung (statt bowl_contents)
var _groups: Array[Dictionary] = []   # {mm, first, from: Array[Transform3D]}
var _what := ""
var _cream: ShaderMaterial
var _smear: MeshInstance3D      # am Rand abgestreift
var _blob: MeshInstance3D       # auf dem Löffel
var _heard := 0
var _marked := false

static var _pieces := {}
static var _drop: ArrayMesh


func running() -> bool:
	return t >= 0.0


# ---------------------------------------------------------------- Anfang und Ende

func begin(by: int, id: int) -> void:
	cancel()
	if not k.items.has(id):
		return
	who = by
	uid = id
	t = 0.0
	_heard = 0
	_marked = false
	_held = true
	k.items[uid]["busy"] = true
	k.items[uid]["led"] = true
	_node = k.items[uid]["node"]
	_from = _node.global_transform
	var to: Vector3 = (k._player_pos(who) - k.bowl_contents.global_position) * Vector3(1, 0, 1)
	_near = to.normalized() if to.length() > 0.1 else Vector3.BACK
	_reach = to.length()
	_clean()
	_build()
	_take_hold()


## Alles weg (neues Rezept, von vorn). Der Löffel gehört wieder dem, der ihn hält.
func cancel() -> void:
	if running() and _held:
		_give_back()
	t = -1.0
	_end_stage()
	_clean()


func _end_stage() -> void:
	if is_instance_valid(_stage):
		_stage.queue_free()
	_stage = null
	_groups.clear()
	if is_instance_valid(k.bowl_contents):
		k.bowl_contents.visible = true
	_rock(0.0)


## Joghurt am Löffel und am Rand wegputzen
func _clean() -> void:
	for m in [_smear, _blob]:
		if is_instance_valid(m):
			m.queue_free()
	_smear = null
	_blob = null


func _let_go() -> void:
	_held = false
	k.holding.release(who)
	if k.items.has(uid):
		k.items[uid].erase("led")
	if is_instance_valid(_node):
		_grow(1.0)
	if who == k.my_id:
		k.player.lean = Vector3.ZERO


func _give_back() -> void:
	_let_go()
	if k.online_role != "client":
		k._mix_over(uid)


# ---------------------------------------------------------------- jedes Bild

func tick(delta: float) -> void:
	if t < 0.0:
		return
	t += delta
	if _held:
		if not k.items.has(uid) or not is_instance_valid(_node) or not k.items[uid]["busy"]:
			_let_go()
		elif t >= FREE or _too_far() or (who != k.my_id and not k.peers.has(who)):
			_give_back()
		else:
			_move_spoon()
	if not _marked and t >= TAP:
		_marked = true
		if k.online_role != "client":
			k._mixed(who)
			if t < 0.0:
				return
	if t < Bahn.STILL or _held:
		_move_food()
		_sounds()
	else:
		t = -1.0
		_end_stage()


## Wer mitten im Rühren weggeht, bekommt seinen Löffel mit; in der Schüssel läuft es noch aus.
func _too_far() -> bool:
	var away: Vector3 = (k._player_pos(who) - k.bowl_contents.global_position) * Vector3(1, 0, 1)
	return away.length() > maxf(_reach + 0.35, 1.5)


func _move_spoon() -> void:
	var home: Transform3D = k.bowl_contents.global_transform.orthonormalized()
	home.basis = Basis()
	var xf := home * _path(t)
	var w := smoothstep(0.0, Bahn.DIP * 0.92, t)
	if w < 1.0:
		# aus der Hand in weitem Bogen über den Rand
		var mid := _from.origin.lerp(xf.origin, w) + Vector3(0, sin(w * PI) * 0.1, 0)
		xf = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(xf.basis.get_rotation_quaternion(), w)), mid)
	_node.global_transform = xf
	_grow(lerpf(1.0, GROW, w) if t < TAP else lerpf(GROW, 1.0, smoothstep(TAP, FREE, t)))
	if who == k.my_id:
		var into: Vector3 = k.player.global_basis.inverse() * -_near
		var looks := clampf(-into.z * 2.0 - 0.6, 0.0, 1.0)
		k.player.lean = (into * LEAN + Vector3(0, -0.06, 0)) * smoothstep(0.0, 0.42, t) * (1.0 - smoothstep(TAP - 0.05, FREE + 0.02, t)) * looks


func _grow(s: float) -> void:
	var v: Node3D = k.items[uid]["visual"] if k.items.has(uid) else null
	if is_instance_valid(v):
		v.scale = Vector3.ONE * s


## Lage des Löffels über der Schüssel zur Zeit time (ab Eintauchen)
func _path(time: float) -> Transform3D:
	var right := Vector3.UP.cross(_near)
	var c := Bahn.scoop(clampf(time, Bahn.DIP, Bahn.OUT))
	var b := Bahn.lean(c, _near)
	if time < Bahn.DIP:
		c.y += (Bahn.DIP - time) * 0.9
	elif time > Bahn.OUT:
		# heraus, von innen über den Rand ziehen, absetzen, einmal antippen
		var side := (right * 0.93 + _near * 0.37).normalized()
		var edge := side * RIM.x + Vector3(0, RIM.y + 0.012, 0)
		var up := Vector3(c.x, 0.12, c.z) + side * 0.03
		var inside := edge - side * 0.045 + Vector3(0, 0.004, 0)
		var outside := edge + side * 0.012
		var ready := edge - side * 0.004 + Vector3(0, 0.026, 0)
		var hit := edge - side * 0.004 + Vector3(0, -0.002, 0)
		var a := smoothstep(Bahn.OUT, Bahn.OUT + 0.07, time)
		c = c.lerp(up, a).lerp(inside, smoothstep(Bahn.OUT + 0.04, WIPE, time)).lerp(outside, smoothstep(WIPE, WIPED, time))
		c = c.lerp(ready, smoothstep(WIPED, WIPED + 0.05, time)).lerp(hit, pow(clampf((time - WIPED - 0.05) / (TAP - WIPED - 0.05), 0.0, 1.0), 2.0))
		c.y += sin(clampf((time - TAP) / 0.09, 0.0, 1.0) * PI * 0.5) * 0.03
		# dabei liegt der Löffel flacher, der Stiel zeigt nach außen
		var x := (side * 0.8 + Vector3.UP * 0.5 + _near * 0.12).normalized()
		var z := x.cross(Vector3.UP).normalized()
		var flat := Basis(x, z.cross(x), z)
		b = Basis(b.get_rotation_quaternion().slerp(flat.get_rotation_quaternion(), smoothstep(Bahn.OUT, WIPE, time)))
	else:
		# unter dem Druck dreht er sich ein wenig um seinen Stiel
		b = b * Basis(Vector3.RIGHT, 0.4 * sin(Bahn.progress(time) * Bahn.TURNS * TAU))
	return Transform3D(b, c - b * Vector3(SCOOP_X * GROW, 0.004, 0))


## Rechte Hand oben am Stiel, linke am Schüsselrand
func _take_hold() -> void:
	var mean := Bahn.lean(Vector3(0, 0.03, 0), _near)
	var frame: Basis = k.holding._frame(who)
	var g: Dictionary = Grip.of("koutali").duplicate()
	g["at"] = Vector3(GRIP_X * GROW, 0.006, 0)
	g["item"] = frame.inverse() * mean
	# Daumen den Stiel hinunter, Handgelenk zum Körper
	var z := (_near - mean.x * _near.dot(mean.x)).normalized()
	g["hand_basis"] = frame.inverse() * Basis(mean.x, z.cross(mean.x), z)
	k.holding.guide(who, _node, FREE + 0.1, {"grip": g, "pose": "grip"})
	var bowl: Node3D = k.world.dishes["bowl"]["node"]
	var right := Vector3.UP.cross(_near)
	var spot: Vector3 = k.bowl_contents.global_position + (right * -0.9 + _near * 0.42).normalized() * (RIM.x + 0.004) + Vector3(0, RIM.y, 0)
	k.holding.guide(who, bowl, TAP + 0.05, {"hand": 0, "at": bowl.to_local(spot)})


# ---------------------------------------------------------------- das Essen

## Statt des fertigen Gerichts einzelne Stücke hinstellen, genau dort, wo sie gerade liegen.
func _build() -> void:
	_what = str(k.recipe()["key"])
	_stage = Node3D.new()
	_stage.transform = k.bowl_contents.transform
	k.add_child(_stage)
	var pile := Node3D.new()
	var n := 0
	if _what == "fruit":
		_stage.scale = Vector3.ONE * Dish.FILL
		Dish._fruit(pile, k.done)
		var by_mesh := {}
		for piece: Node3D in pile.get_children():
			var key: Variant = _key(piece)
			if not by_mesh.has(key):
				by_mesh[key] = {"mesh": _single(piece, key), "of": [], "from": []}
			by_mesh[key]["of"].append(n)
			by_mesh[key]["from"].append(piece.transform)
			n += 1
		for key in by_mesh:
			var e: Dictionary = by_mesh[key]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = e["mesh"]
			mm.instance_count = e["of"].size()
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			_stage.add_child(mi)
			_groups.append({"mm": mm, "of": e["of"], "from": e["from"]})
	elif _what == "tzatziki":
		if _cream == null:
			_cream = Bahn.cream_material()
		Bahn.show_stirred(_cream, 0.0)
		_stage.add_child(Bahn.cream(_cream))
		Dish._tzatziki(pile, k.done, false)
		for c in pile.get_children():
			if c is MultiMeshInstance3D:
				var mm := (c as MultiMeshInstance3D).multimesh
				var of := []
				var from := []
				for i in mm.instance_count:
					of.append(n)
					from.append(mm.get_instance_transform(i))
					n += 1
				pile.remove_child(c)
				_stage.add_child(c)
				_groups.append({"mm": mm, "of": of, "from": from})
	pile.free()
	k.bowl_contents.visible = false
	_move_food()


func _move_food() -> void:
	if not is_instance_valid(_stage):
		return
	var fruit := _what == "fruit"
	var known := Bahn.count("fruit" if fruit else "yogurt")
	# anfangs liegen die Stücke noch, wo dish.gd sie hingelegt hat; der eintauchende Löffel bringt sie in Gang
	var w := smoothstep(Bahn.DIP - 0.03, Bahn.DIP + 0.2, t)
	for g in _groups:
		var mm: MultiMesh = g["mm"]
		for i in mm.instance_count:
			var n: int = g["of"][i]
			var from: Transform3D = g["from"][i]
			if n >= known or t < Bahn.DIP - 0.03:
				mm.set_instance_transform(i, from)
			elif fruit:
				var to := Bahn.fruit_at(n, t)
				mm.set_instance_transform(i, to if w >= 1.0 else Transform3D(
					Basis(from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), w)).scaled(Vector3.ONE * Bahn.plump(t)), from.origin.lerp(to.origin, w)))
			else:
				mm.set_instance_transform(i, Bahn.speck_now(n, from, t))
	if not fruit:
		Bahn.show_stirred(_cream, t)
		_yogurt_on_spoon()
	var stir := smoothstep(Bahn.DIP, Bahn.DIP + 0.2, t) * (1.0 - smoothstep(Bahn.OUT - 0.1, Bahn.OUT + 0.1, t))
	_rock(stir)


## Die Schüssel gibt dem Druck des Löffels ein klein wenig nach.
func _rock(w: float) -> void:
	var bowl: Node3D = k.world.dishes["bowl"]["node"]
	var push := Bahn.scoop(maxf(t, 0.0)) if w > 0.0 else Vector3.ZERO
	bowl.rotation = Vector3(push.z, 0, -push.x) * 0.22 * w
	if is_instance_valid(_stage):
		_stage.rotation = bowl.rotation


## Beim Herausziehen bleibt ein Klecks auf der Laffe, am Rand streift man ihn ab (dort bleibt er kleben).
func _yogurt_on_spoon() -> void:
	if t < Bahn.OUT - 0.1:
		return
	if _blob == null and _held:
		if _drop == null:
			_drop = Mesh3.blob(Vector3(0.027, 0.011, 0.018), 2.0, 10, 18)
		_blob = Items.mesh(k.items[uid]["visual"], _drop, Vector3(SCOOP_X, 0.0085, 0), Color(0.975, 0.98, 0.935))
		_smear = Items.mesh(k, _drop, Vector3.ZERO, Color(0.975, 0.98, 0.935))
		var right := Vector3.UP.cross(_near)
		var side := (right * 0.93 + _near * 0.37).normalized()
		_smear.position = k.bowl_contents.position + side * (RIM.x - 0.004) + Vector3(0, RIM.y + 0.001, 0)
		_smear.basis = Basis(side, Vector3.UP, side.cross(Vector3.UP)) * Basis(Vector3.BACK, 0.35)
	var off := smoothstep(WIPE, WIPED, t)
	if is_instance_valid(_blob):
		_blob.scale = Vector3(lerpf(1.0, 0.5, off), lerpf(1.0, 0.3, off), lerpf(1.0, 0.6, off))
	if is_instance_valid(_smear):
		_smear.visible = off > 0.05
		_smear.scale = Vector3(0.5, 0.5, 0.85) * maxf(off, 0.05)


# ---------------------------------------------------------------- Klang

func _sounds() -> void:
	var at: Vector3 = k.bowl_contents.global_position
	var soft := _what == "tzatziki"
	# [Zeit, Klang, leiser um, Tonhöhe]
	var list := [[Bahn.DIP, "plop", 0.0, 0.8]]
	for i in 4:
		list.append([Bahn.DIP + 0.24 + i * 0.24, "plop" if soft else "put", -9.0, 0.62 + 0.05 * (i % 2) if soft else 1.5 + 0.12 * (i % 2)])
	list.append([TAP, "emote", -9.0, 2.6])
	while _heard < list.size() and t >= float(list[_heard][0]):
		var s: Array = list[_heard]
		_heard += 1
		k.sfx.play(s[1], at, 0.05, s[2], s[3])


# ---------------------------------------------------------------- Hilfen

## Ein Obststück als ein einziges Mesh (je Sorte nur einmal gebaut)
static func _single(piece: Node3D, key: Variant) -> Mesh:
	if not _pieces.has(key):
		var one := Items.bake(piece, true)
		_pieces[key] = (one.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	return _pieces[key]


static func _key(piece: Node3D) -> Variant:
	return (piece.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
