extends RefCounted
## Bilder aller Küchenmodelle (für den prüfenden Blick), als ganze PNGs statt Bilderbogen.
## Aufruf: SHOW="items dishes room" SHOTS=/pfad/ziel tools/film.sh kitchen_models
##   items  – jedes Ding der Küche ganz und geschnitten nebeneinander, nah
##   dishes – jedes Gericht Zutat für Zutat, dazu Pfanne und Blech (roh und fertig)
##   room   – die Küche aus den Augen des Spielers, dazu Zeichenaufrufe und Dreiecke
##   compare – je Ding links das Paketmodell, rechts das selbst gebaute, gleiches Licht, gleiche Größe
##   paths  – beliebige Modelle: PATHS="res://a.glb res://b.scn"

const Items := preload("res://scripts/items.gd")
const Ing := preload("res://scripts/ingredients.gd")
const Dish := preload("res://scripts/dish.gd")
const World := preload("res://scripts/world.gd")
const AT := Vector3(0.0, 1.2, 1.9)

var f: SceneTree
var out := ""
var stage: Node3D


func run(film) -> void:
	f = film
	out = OS.get_environment("SHOTS")
	# sonst schaltet die automatische Qualität mitten im Film herunter, und die Zahlen sind nicht vergleichbar
	for n in f.root.find_children("AutoQuality", "Node", true, false):
		n.set_process(false)
	DirAccess.make_dir_recursive_absolute(out)
	var show := OS.get_environment("SHOW").split(" ", false)
	for s in show if not show.is_empty() else PackedStringArray(["items", "dishes", "room"]):
		await call("_" + s)


func _shot(name: String) -> void:
	await f.wait(0.15)
	await RenderingServer.frame_post_draw
	f.root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func _stage(cols: int, rows: int, step: float) -> void:
	if stage:
		stage.free()
	stage = Node3D.new()
	stage.position = AT
	f.k.add_child(stage)
	Items.box(stage, Vector3(cols * step + 0.06, 0.02, rows * step + 0.06), Vector3(0, -0.01, 0), Color(0.8, 0.74, 0.64))
	f.k.world.dish_label.visible = false
	var w := cols * step
	f.cam(AT + Vector3(0, maxf(w * 0.42, rows * step * 0.86), maxf(w * 0.6, rows * step * 0.8)), AT + Vector3(0, 0.02, 0.01), 45.0)


func _put(node: Node3D, i: int, cols: int, rows: int, step: float, text: String) -> void:
	node.position = Vector3((i % cols - (cols - 1) / 2.0) * step, 0, (i / cols - (rows - 1) / 2.0) * step)
	stage.add_child(node)
	if text != "":
		var l := World.label(stage, text, node.position + Vector3(0, 0.004, step * 0.45), step * 0.0011)
		l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		l.rotation.x = -PI / 2.0


func _grid(name: String, nodes: Array, cols: int, step: float) -> void:
	var rows := ceili(nodes.size() / float(cols))
	_stage(cols, rows, step)
	for i in nodes.size():
		_put(nodes[i][1], i, cols, rows, step, nodes[i][0])
	await _shot(name)


func _paths() -> void:
	var nodes := []
	for p in OS.get_environment("PATHS").split(" ", false):
		var h := Node3D.new()
		Items.fit(h, p, 0.17)
		nodes.append([p.get_file().get_basename().replace("food_ingredient_", ""), h])
	await _grid("paths", nodes, 6, 0.24)


## [Name im Bild, Größe, Paket, was gezeigt wird: Dinge (id oder id geschnitten = "id/")]
const COMPARE := [
	["Zwiebel", "KayKit", "kremmydi", 0.17], ["Kartoffel", "KayKit", "patata", 0.17], ["Ketchup", "KayKit", "ketsap", 0.2], ["Joghurt", "KayKit", "giaourti", 0.15],
	["Oregano", "KayKit", "rigani", 0.16], ["Olivenöl", "Kenney", "ladi", 0.24], ["Essig", "Kenney", "ksidi", 0.24], ["Tomatensoße", "Kenney", "saltsa", 0.16],
	["Salz", "Kenney", "alati", 0.15], ["Pfeffer", "Kenney", "piperi", 0.15], ["Orange", "Kenney", "portokali", 0.16], ["Wassermelone", "Kenney", "karpouzi", 0.2],
	["Erdbeere", "Kenney", "fraoula", 0.15], ["Kirschen", "Kenney", "kerasi", 0.16], ["Paprika", "Kenney", "piperia", 0.18], ["Salami", "Kenney", "salami", 0.22],
	["Löffel", "Kenney", "koutali", 0.22], ["Gabel", "Kenney", "pirouni", 0.22], ["Knoblauch", "Poly by Google", "skordo", 0.15], ["Gurke", "Quaternius", "angouri", 0.22],
	["Zwiebel geschn.", "KayKit", "kremmydi/", 0.19], ["Kartoffel geschn.", "KayKit", "patata/", 0.17], ["Tomate geschn.", "KayKit", "ntomata/", 0.2], ["Käse geschn.", "KayKit", "tyri/", 0.17],
	["Melone geschn.", "Kenney", "karpouzi/", 0.21], ["Paprika geschn.", "Kenney", "piperia/", 0.2]]


func _compare() -> void:
	const COLS := 3   # Paare je Zeile
	const PER := 6    # Paare je Bild
	var k: Node3D = f.k
	k.world.visible = true
	for page in ceili(COMPARE.size() / float(PER)):
		if stage:
			stage.free()
		stage = Node3D.new()
		stage.position = AT + Vector3(0, 0.0, 0)
		k.add_child(stage)
		k.world.dish_label.visible = false
		Items.box(stage, Vector3(3.4, 0.02, 3.4), Vector3(0, -0.01, -0.5), Color(0.86, 0.82, 0.74))
		for i in PER:
			var n := page * PER + i
			if n >= COMPARE.size():
				break
			var c: Array = COMPARE[n]
			var at := Vector3((i % COLS - 1) * 0.7, 0, (i / COLS - 0.5) * 0.56)
			Items.box(stage, Vector3(0.68, 0.004, 0.54), at + Vector3(0, 0.0, 0.0), Color(0.97, 0.95, 0.9) if (i + i / COLS) % 2 else Color(0.92, 0.89, 0.82))
			for side in 2:
				Items.own_now = side == 1
				var id: String = c[2]
				var v := Items.visual(id.trim_suffix("/"), id.ends_with("/"))
				Items.own_now = Items.OWN
				var b := Items.bounds(v, Transform3D())
				var fit: float = c[3] / b.get_longest_axis_size()
				v.scale = Vector3.ONE * fit
				v.position = at + Vector3(-0.17 if side == 0 else 0.17, 0.003, 0.02) - Vector3(b.get_center().x, 0, b.get_center().z) * fit
				stage.add_child(v)
				_text("Paket: " + str(c[1]) if side == 0 else "selbst gebaut", at + Vector3(-0.17 if side == 0 else 0.17, 0.006, 0.235), 0.0006)
			_text(c[0], at + Vector3(0, 0.006, 0.16), 0.00095)
		# ohne Fluchtung: überall gleich groß, Schrift gerade
		f.cam(AT + Vector3(0, 1.4, 1.2), AT + Vector3(0, 0.04, 0.0), 36.0)
		f._cam.set_orthogonal(1.2, 0.03, 20.0)
		await _shot("compare_%d" % (page + 1))
		f._cam.set_perspective(45.0, 0.03, 1000.0)


func _text(t: String, at: Vector3, px: float) -> void:
	var l := World.label(stage, t, at, px)
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.rotation.x = -PI / 2.0


func _items() -> void:
	var groups := {
		"fruit": ["milo", "karpouzi", "fraoula", "banana", "kerasi", "portokali"],
		"veg": ["ntomata", "angouri", "kremmydi", "patata", "skordo", "piperia"],
		"fridge": ["feta", "elies", "salami", "tyri", "zymi", "giaourti"],
		"door": ["gala", "chymos", "avgo", "ketsap", "psomi", "saltsa"],
		"spice": ["ladi", "ksidi", "alati", "piperi", "rigani"],
		"tools": ["maxairi", "koutali", "pirouni", "piato", "bol", "tigani", "tapsi"]}
	for g in groups:
		var ids: Array = groups[g]
		var nodes := []
		for id in ids:
			nodes.append([id, Items.visual(id, false)])
		for id in ids:
			nodes.append(["", Items.visual(id, true) if Ing.needs_cut(id) else Node3D.new()])
		await _grid("items_" + g, nodes, ids.size(), 0.42 if g == "tools" else 0.32)


func _dishes() -> void:
	var only := OS.get_environment("DISH").split(" ", false)
	for rec in Ing.RECIPES:
		if not only.is_empty() and not only.has(rec["key"]):
			continue
		var nodes := []
		var done := {}
		for id in rec["items"]:
			done[id] = 1
			nodes.append(["+" + id, _dish(rec, done.duplicate(), false)])
		nodes.append(["fertig", _dish(rec, done, true)])
		for v in ["tigani", "tapsi"]:
			var inside := {}
			for s in rec["steps"]:
				if s["do"] == "put" and s["to"] == v:
					for id in s["items"]:
						inside[id] = 1
						nodes.append(["+" + id, _vessel(v, inside.duplicate(), false)])
			if not inside.is_empty():
				nodes.append(["gar", _vessel(v, inside, true)])
		await _grid("dish_" + rec["key"], nodes, 4 if nodes.size() > 6 else 3, 0.46)
		# das fertige Gericht am Tisch, aus der Augenhöhe des Spielers
		f.k.world.set_dish(rec["dish"])
		stage.free()
		stage = null
		var d := Dish.build(rec, done, true)
		d.position = World.BOWL_POS + Vector3(0, -0.037 if rec["dish"] == "plate" else -0.03, 0)
		f.k.add_child(d)
		f.cam(World.BOWL_POS + Vector3(0.0, 0.3, 0.3), World.BOWL_POS - Vector3(0, 0.02, 0), 48.0)
		await _shot("table_" + rec["key"])
		d.free()


func _dish(rec: Dictionary, done: Dictionary, finished: bool) -> Node3D:
	# wie auf dem Tisch: gleiche Schüssel, gleicher Abstand (siehe world._build_table, kitchen._refresh_bowl)
	var h := Node3D.new()
	var plate: bool = rec["dish"] == "plate"
	var d: Node3D = f.k.world.dishes[rec["dish"]]["node"].duplicate(0)
	d.position = Vector3.ZERO
	d.visible = true
	h.add_child(d)
	var food := Dish.build(rec, done, finished)
	food.position.y = World.BOWL_POS.y - World.TABLE_TOP_Y - (0.037 if plate else 0.03)
	h.add_child(food)
	return h


func _vessel(v: String, inside: Dictionary, cooked: bool) -> Node3D:
	var h := Items.visual(v, false)
	var food := Dish.in_vessel(v, inside, cooked)
	food.position.y = 0.013 if v == "tigani" else 0.004
	h.add_child(food)
	return h


const VIEWS := {
	"start": [Vector3(0.0, 0, 2.6), Vector3(0.0, 1.1, -3.6), 70.0],
	"counter_l": [Vector3(-0.9, 0, -1.9), Vector3(-0.9, 1.2, -3.8), 70.0],
	"counter_r": [Vector3(1.5, 0, -1.9), Vector3(1.6, 1.15, -3.8), 70.0],
	"stove": [Vector3(3.0, 0, -1.9), Vector3(3.3, 1.0, -3.7), 70.0],
	"crates": [Vector3(2.4, 0, -0.85), Vector3(3.7, 0.85, -0.85), 70.0],
	"right": [Vector3(-1.5, 0, 0.6), Vector3(4.0, 1.2, 0.9), 75.0],
	"left": [Vector3(1.5, 0, 1.2), Vector3(-4.0, 1.2, 0.2), 75.0],
	"front": [Vector3(0.5, 0, -1.6), Vector3(0.0, 1.2, 4.0), 75.0],
	"corner_l": [Vector3(-1.9, 0, 1.6), Vector3(-3.7, 0.7, 3.3), 70.0],
	"table": [Vector3(0.0, 0, 2.1), Vector3(0.0, 0.75, 0.5), 70.0],
	"drawer_l": [Vector3(-0.9, 0, -2.75), Vector3(-0.6, 0.6, -3.2), 60.0],
	"drawer_r": [Vector3(0.9, 0, -2.75), Vector3(0.6, 0.6, -3.2), 60.0],
	"rack": [Vector3(0.5, -0.15, -2.95), Vector3(0.5, 1.0, -3.7), 45.0],
	"fridge_in": [Vector3(-2.5, -0.25, -2.0), Vector3(-2.6, 0.75, -3.3), 55.0],
	"fridge_door": [Vector3(-2.6, -0.3, -2.0), Vector3(-3.6, 0.7, -2.2), 65.0],
	"photo": [Vector3(-1.8, 0, 1.8), Vector3(-2.7, 1.5, 4.0), 65.0],
	"fridge": [Vector3(-2.3, 0, -1.7), Vector3(-2.6, 1.0, -3.4), 75.0],
}


func _room() -> void:
	if stage:
		stage.free()
		stage = null
	f.k.world.set_dish("bowl")
	f.k.player.visible = false
	var only := OS.get_environment("VIEWS").split(" ", false)
	for pass_open in [false, true]:
		for v in VIEWS:
			if not only.is_empty() and not only.has(v):
				continue
			if pass_open and not (v.begins_with("fridge") or v.begins_with("counter") or v.begins_with("drawer")):
				continue
			for i in f.k.world.doors.size():
				if f.k.world.doors[i]["type"] in ["hinge", "drawer"] and f.k.world.doors[i]["name"] != "η βρύση":
					f.k.world.set_door(i, pass_open and v.begins_with("fridge") == (f.k.world.doors[i]["name"] == "το ψυγείο"), true)
			var p: Array = VIEWS[v]
			var back := Vector3(0, 0, 0.6) if pass_open and v in ["fridge", "counter_l", "counter_r"] else Vector3.ZERO
			f.cam(p[0] + Vector3(0, 1.6, 0) + back, p[1], p[2])
			await _shot("room_" + v + ("_open" if pass_open else ""))
			print("FILM_STATS %s%s draws=%d prims=%d objects=%d" % [v, "_open" if pass_open else "",
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
