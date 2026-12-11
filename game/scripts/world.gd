extends Node3D
## Der Raum: Wände, Möbel und alles, was sich öffnen lässt.
## Kollisionsebenen: 1 = fest (blockiert Spieler und Blick), 2 = Zutaten, 4 = Türen (anklickbar),
## 8 = blockiert nur den Spieler (offene Türen und Schubladen, damit man nicht hindurchläuft).

const Items := preload("res://scripts/items.gd")
const UI := preload("res://scripts/ui_theme.gd")
const R := "res://assets/restaurant/"
const K := "res://assets/kenney/"
const F := "res://assets/furniture/"
const KF := "res://assets/kfurn/"

const FRIDGE_POS := Vector3(-2.7, 0.0, -3.35)
const FRIDGE_SCALE := 0.9
const COUNTER_Y := 0.9
const BOARD_POS := Vector3(0.1, 0.94, -3.3)
const TABLE_POS := Vector3(0.0, 0.0, 0.5)
const TABLE_TOP_Y := 0.75
const BOWL_POS := Vector3(0.0, 0.8, 0.5)
## Obst- und Gemüsekisten an der rechten Wand (Mitte der Kiste, Höhe = Kistenboden)
const FRUIT_CRATE := Vector3(3.6, 0.81, -1.3)
const VEG_CRATE := Vector3(3.6, 0.81, -0.38)
const DOOR_LAYERS := 4 | 8

const WHITE := Color(0.96, 0.95, 0.92)
const INSIDE := Color(0.78, 0.72, 0.62)
const ORANGE := Color(0.88, 0.45, 0.2)
const RED := Color(0.75, 0.1, 0.14)
const METAL := Color(0.55, 0.58, 0.62)

## {"type": "hinge"|"drawer"|"flap", "name": "το ντουλάπι", "acc": "το ντουλάπι",
##  "nodes": [{"node", "closed", "open"}], "show": [Node3D, die nur offen sichtbar sind], "is_open": bool}
var doors: Array[Dictionary] = []
var knife: Node3D
## Schubladen (Node3D, bewegt sich beim Öffnen mit), von links nach rechts
var drawers: Array[Node3D] = []
var dishes := {}   # "bowl"/"plate" -> {"node": Node3D, "body": StaticBody3D}
var dish_label: Label3D
var _water: MeshInstance3D
var _time := 0.0


func _ready() -> void:
	get_tree().root.add_child.call_deferred(_make_auto_quality())
	_build_room()
	_build_fridge()
	_build_counter()
	_build_table()
	_build_market()


func _process(delta: float) -> void:
	# fließendes Wasser: der Strahl zittert leicht
	if _water and _water.visible:
		_time += delta
		_water.scale = Vector3(1.0 + sin(_time * 37.0) * 0.12, 1.0, 1.0 + cos(_time * 29.0) * 0.12)


func set_door(index: int, open: bool, instant := false) -> void:
	var d: Dictionary = doors[index]
	d["is_open"] = open
	for node in d.get("show", []):
		node.visible = open
	for entry in d["nodes"]:
		var node: Node3D = entry["node"]
		var prop: String = {"hinge": "rotation:y", "drawer": "position:z", "flap": "rotation:x"}[d["type"]]
		var value: float = entry["open"] if open else entry["closed"]
		if instant:
			node.set_indexed(prop, value)
		else:
			create_tween().tween_property(node, prop, value, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Satz, der beim Öffnen/Schließen erscheint, z. B. „Ανοίγω το ψυγείο“.
func phrase(index: int) -> String:
	var d: Dictionary = doors[index]
	return ("Ανοίγω " if d["is_open"] else "Κλείνω ") + str(d["acc"])


func _add_door(type: String, label: String, acc: String, entries: Array, show: Array = [], bodies: Array = []) -> int:
	var index := doors.size()
	doors.append({"type": type, "name": label, "acc": acc, "nodes": entries, "show": show, "is_open": false})
	for entry in entries:
		bodies.append_array((entry["node"] as Node3D).find_children("*", "StaticBody3D", true, false))
	for body in bodies:
		if body.get_meta("kind", "") == "door":
			body.set_meta("door", index)
			if not body.has_meta("label"):
				body.set_meta("label", label)
	for node in show:
		node.visible = false
	return index


func _build_room() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.42, 0.66, 0.92)
	sky_mat.sky_horizon_color = Color(0.86, 0.9, 0.95)
	sky_mat.ground_horizon_color = Color(0.86, 0.9, 0.95)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 0.6
	e.ambient_light_color = Color(1.0, 0.93, 0.84)
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.05
	e.glow_enabled = true
	e.glow_intensity = 0.4
	e.glow_bloom = 0.05
	e.ssao_enabled = true
	e.ssao_radius = 0.6
	e.ssao_intensity = 1.4
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.08
	e.adjustment_contrast = 1.04
	env.environment = e
	add_child(env)
	# warmes Licht aus der Hängelampe über dem Tisch, mit weichen Schatten
	var lamp := OmniLight3D.new()
	lamp.position = TABLE_POS + Vector3(0, 2.25, 0)
	lamp.omni_range = 9.0
	lamp.light_energy = 0.6
	lamp.light_color = Color(1.0, 0.86, 0.68)
	lamp.shadow_enabled = true
	lamp.shadow_blur = 2.0
	add_child(lamp)
	# Sonne durchs Fenster: warm, weiche Schatten
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 0.9
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.light_angular_distance = 1.5
	sun.directional_shadow_max_distance = 25.0
	add_child(sun)
	# Der Browser-Renderer (Compatibility) leuchtet heller und kennt kein SSAO
	# (GLOSSO_WEB_LOOK=1 zeigt diese Einstellung auch am Rechner, für Screenshots)
	if OS.has_feature("web") or OS.has_environment("GLOSSO_WEB_LOOK"):
		e.ambient_light_energy = 0.45
		lamp.light_energy = 0.3
		lamp.shadow_enabled = false
		sun.light_energy = 0.5

	solid(self, Vector3(8, 0.2, 8), Vector3(0, -0.1, 0))
	for side in [-1.0, 1.0]:
		solid(self, Vector3(8, 4, 0.2), Vector3(0, 2, side * 4.1))
		solid(self, Vector3(0.2, 4, 8), Vector3(side * 4.1, 2, 0))
	for x in [-2.0, 2.0]:
		for z in [-2.0, 2.0]:
			_model(R + "floor_kitchen.gltf", Vector3(x, -0.5, z))
		_model(R + "wall.gltf", Vector3(x, 0, -4.25))
		_model(R + "wall.gltf", Vector3(x, 0, 4.25), PI)
		_model(R + ("wall_window_open.gltf" if x < 0 else "wall.gltf"), Vector3(-4.25, 0, x), PI / 2.0)
		_model(R + ("wall_window_open.gltf" if x > 0 else "wall.gltf"), Vector3(4.25, 0, x), -PI / 2.0)
	for x in [-4.25, 4.25]:
		for z in [-4.25, 4.25]:
			Items.box(self, Vector3(0.5, 4.0, 0.5), Vector3(x, 2.0, z), Color(0.1, 0.5, 0.4))
	_model(F + "rug_oval_A.gltf", TABLE_POS + Vector3(0, 0.005, 0), 0.0, Vector3(1.0, 0.3, 1.0))
	_model(F + "cactus_medium_A.gltf", Vector3(-3.5, 0, 3.5), 0.6, Vector3.ONE * 0.9)
	_build_ceiling()
	_model(F + "pictureframe_large_A.gltf", Vector3(-3.98, 1.8, 0.2), PI / 2.0, Vector3.ONE * 0.8)
	_model(F + "pictureframe_medium.gltf", Vector3(3.98, 1.8, 0.95), -PI / 2.0)
	_model(F + "shelf_B_large_decorated.gltf", Vector3(-1.45, 1.75, -3.95), 0.0, Vector3.ONE * 0.55)


## Decke (die Wände sind 4 m hoch, die Küche wirkt mit 3 m gemütlicher), Abschlussleiste
## und eine Hängelampe über dem Tisch. Die Decke wirft keinen Schatten, damit die Sonne weiter hereinscheint.
const CEILING_Y := 3.0
func _build_ceiling() -> void:
	var ceiling := Items.box(self, Vector3(8.0, 0.08, 8.0), Vector3(0, CEILING_Y + 0.04, 0), Color(0.97, 0.94, 0.88))
	ceiling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# bekommt nur Umgebungslicht: etwas Eigenleuchten, sonst wirkt sie bräunlich
	var cm := ceiling.material_override as StandardMaterial3D
	cm.emission_enabled = true
	cm.emission = Color(1.0, 0.96, 0.9)
	cm.emission_energy_multiplier = 0.25
	for side in [-1.0, 1.0]:
		for strip in [Items.box(self, Vector3(8.0, 0.1, 0.07), Vector3(0, CEILING_Y - 0.05, side * 3.965), WHITE),
				Items.box(self, Vector3(0.07, 0.1, 8.0), Vector3(side * 3.965, CEILING_Y - 0.05, 0), WHITE)]:
			strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Hängelampe: Kabel, Schirm (Kenney Furniture Kit), Schirm leuchtet warm
	var cord := Items.disc(self, 0.008, CEILING_Y - 2.55, TABLE_POS + Vector3(0, (CEILING_Y + 2.55) / 2.0, 0), Color(0.15, 0.15, 0.17))
	cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var holder := Node3D.new()
	holder.position = TABLE_POS + Vector3(0, 2.3, 0)
	add_child(holder)
	var shade := Items.fit(holder, KF + "lampSquareCeiling.glb", 0.5)
	for m in shade.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			var mat := (src.duplicate() if src else StandardMaterial3D.new()) as BaseMaterial3D
			mat.albedo_color = Color(1.0, 0.93, 0.78)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.82, 0.55)
			mat.emission_energy_multiplier = 0.7
			mi.set_surface_override_material(i, mat)
	# Pflanzen in den leeren Ecken
	_model(KF + "pottedPlant.glb", Vector3(3.55, 0, 3.55), 0.4, Vector3.ONE * 1.6)
	var sill := Node3D.new()
	sill.position = Vector3(3.55, 0, 2.95)
	add_child(sill)
	Items.fit(sill, KF + "plantSmall2.glb", 0.55)


func _build_fridge() -> void:
	var fridge := _model(R + "fridge_A.gltf", FRIDGE_POS, 0.0, Vector3.ONE * FRIDGE_SCALE)
	var fx := FRIDGE_POS.x
	var fz := FRIDGE_POS.z
	solid(self, Vector3(1.8, 2.25, 0.2), Vector3(fx, 1.12, fz - 0.8))
	for side in [-1.0, 1.0]:
		solid(self, Vector3(0.1, 2.25, 1.2), Vector3(fx + side * 0.85, 1.12, fz - 0.2))
	_build_fridge_inside()
	for door_mesh in fridge.find_children("*door*", "MeshInstance3D", true, false):
		# Im Modell hängt die Tür rechts. Gespiegelt an ein Scharnier links setzen: sie öffnet nach links.
		var mesh := door_mesh as MeshInstance3D
		var door := Node3D.new()
		door.name = str(mesh.name) + "_hinge"
		var t := mesh.transform
		door.transform = Transform3D(Basis(), Vector3(-t.origin.x, t.origin.y, t.origin.z))
		var parent := mesh.get_parent()
		parent.add_child(door)
		parent.remove_child(mesh)
		door.add_child(mesh)
		mesh.transform = Transform3D(Basis.from_scale(Vector3(-1, 1, 1)) * t.basis, Vector3.ZERO)
		var aabb: AABB = mesh.get_aabb()
		var center := aabb.get_center()
		solid(door, aabb.size, Vector3(-center.x, center.y, center.z), "door", DOOR_LAYERS)
		var top := str(mesh.name).contains("top")
		# gedämpftes Innenlicht
		var light := OmniLight3D.new()
		light.position = _fridge_pt(Vector3(0, 2.05 if top else 1.3, 0.15))
		light.omni_range = 0.8 if top else 1.0
		light.light_energy = 0.12 if top else 0.16
		light.light_color = Color(0.92, 0.96, 1.0)
		add_child(light)
		_door_bins(door, top)
		_add_door("hinge", "το ψυγείο", "το ψυγείο", [{"node": door, "closed": 0.0, "open": -1.9}], [light])
	label(self, "το ψυγείο", Vector3(fx, 2.5, fz + 0.5), 0.003)


## Punkt im Kühlschrank: Modellkoordinaten von fridge_A (Innenraum x ±0.74, z -0.89…0.5,
## unteres Fach y 0.26…1.45, Gefrierfach y 1.55…2.24) → Welt.
func _fridge_pt(m: Vector3) -> Vector3:
	return FRIDGE_POS + m * FRIDGE_SCALE


func _fridge_box(a: Vector3, b: Vector3, color: Color) -> MeshInstance3D:
	return Items.box(self, (b - a) * FRIDGE_SCALE, _fridge_pt((a + b) / 2.0), color)


## Innen: helle Wände (das Modell ist innen grau mit Gitter), Glasböden, Gemüsefach.
func _build_fridge_inside() -> void:
	# eher dunkel gewählt: im Kasten gibt es kaum Umgebungsverdeckung, sonst wirkt alles grell weiß
	var liner := Color(0.5, 0.58, 0.63)
	var frost := Color(0.46, 0.56, 0.64)
	for part in [[0.265, 1.445, liner], [1.555, 2.235, frost]]:
		var y0: float = part[0]
		var y1: float = part[1]
		var c: Color = part[2]
		_fridge_box(Vector3(-0.735, y0, -0.68), Vector3(0.735, y1, -0.665), c.darkened(0.15))   # Rückwand (davor liegt im Modell noch eine Fläche)
		_fridge_box(Vector3(-0.735, y0, -0.885), Vector3(-0.72, y1, 0.49), c)        # links
		_fridge_box(Vector3(0.72, y0, -0.885), Vector3(0.735, y1, 0.49), c)          # rechts
		# Boden: etwas dicker, damit die Stufen im Modell verschwinden
		_fridge_box(Vector3(-0.735, y0, -0.885), Vector3(0.735, y0 + (0.11 if y0 > 1.0 else 0.05), 0.49), c)
		_fridge_box(Vector3(-0.735, y1 - 0.012, -0.885), Vector3(0.735, y1, 0.49), c)  # Decke
	# Oberer Boden (deckt das Gitter des Modells ab) und ein Glasboden darunter, je mit Chromleiste
	var glass := Color(0.82, 0.93, 0.98, 0.45)
	var trim := METAL.lightened(0.2)
	_fridge_box(Vector3(-0.72, 0.895, -0.87), Vector3(0.72, 1.005, 0.32), Color(0.56, 0.64, 0.69))
	_fridge_box(Vector3(-0.72, 0.895, 0.32), Vector3(0.72, 1.005, 0.34), trim)
	_fridge_box(Vector3(-0.72, 0.585, -0.87), Vector3(0.72, 0.6, 0.32), glass)
	_fridge_box(Vector3(-0.72, 0.575, 0.32), Vector3(0.72, 0.605, 0.34), trim)
	# Gemüsefach unten rechts: durchsichtige Schublade mit Salat und Karotten
	var crisper := Color(0.78, 0.92, 0.85, 0.35)
	_fridge_box(Vector3(0.02, 0.315, -0.65), Vector3(0.7, 0.325, 0.3), crisper)
	_fridge_box(Vector3(0.02, 0.325, 0.28), Vector3(0.7, 0.53, 0.3), crisper)
	_fridge_box(Vector3(0.02, 0.325, -0.65), Vector3(0.035, 0.53, 0.3), crisper)
	_fridge_box(Vector3(0.02, 0.51, 0.27), Vector3(0.7, 0.53, 0.31), trim)
	_stock(R + "food_ingredient_lettuce.gltf", _fridge_pt(Vector3(0.38, 0.325, -0.3)), 0.2, "το μαρούλι")
	_stock(R + "food_ingredient_carrot.gltf", _fridge_pt(Vector3(0.4, 0.325, 0.1)), 0.13, "το καρότο")
	# Gefrierfach: Eis
	for i in 2:
		_stock(K + "ice-cream-cup.glb", _fridge_pt(Vector3(-0.35 + i * 0.25, 1.665, -0.1 + i * 0.1)), 0.11, "το παγωτό")


## Türfächer innen an der Kühlschranktür, mit Milch, Saft und Eiern. Bewegen sich mit der Tür.
func _door_bins(door: Node3D, top: bool) -> void:
	# In Weltmaßen arbeiten: die Tür sitzt im mit 0.9 skalierten Modell, Ursprung am Scharnier (links),
	# die Tür reicht nach +x.
	var inner := Node3D.new()
	inner.scale = Vector3.ONE / FRIDGE_SCALE
	door.add_child(inner)
	var plastic := Color(0.6, 0.72, 0.8, 0.4)
	# Innenverkleidung der Tür
	var y0 := -0.3 if top else -0.66
	var y1 := 0.48 if top else 0.58
	Items.box(inner, Vector3(1.42, y1 - y0, 0.01), Vector3(0.78, (y0 + y1) / 2.0, -0.006), Color(0.52, 0.6, 0.65))
	var ys: Array = [-0.05] if top else [-0.5, -0.05, 0.38]
	for y in ys:
		var yw: float = y * FRIDGE_SCALE
		Items.box(inner, Vector3(1.36, 0.015, 0.13), Vector3(0.77, yw, -0.075), plastic)
		Items.box(inner, Vector3(1.36, 0.1, 0.012), Vector3(0.77, yw + 0.05, -0.14), plastic)
	if top:
		return
	_stock(K + "carton.glb", Vector3(1.2, -0.5 * FRIDGE_SCALE + 0.008, -0.07), 0.22, "το γάλα", inner, "door")
	_stock(K + "soda-bottle.glb", Vector3(0.92, -0.5 * FRIDGE_SCALE + 0.008, -0.07), 0.26, "ο χυμός", inner, "door")
	_stock(K + "carton-small.glb", Vector3(0.6, -0.5 * FRIDGE_SCALE + 0.008, -0.07), 0.15, "ο χυμός", inner, "door")
	for i in 5:
		_stock(K + "egg.glb", Vector3(1.25 - i * 0.1, -0.05 * FRIDGE_SCALE + 0.008, -0.07), 0.065, "τα αυγά", inner, "door")
	_stock(K + "bottle-ketchup.glb", Vector3(0.45, -0.05 * FRIDGE_SCALE + 0.008, -0.07), 0.17, "η κέτσαπ", inner, "door")


func _build_counter() -> void:
	var z := -3.54
	# Unterschränke: Schublade oben, Tür unten
	for i in 4:
		var x := -1.1 + i * 1.1
		_carcass(Vector3(x, 0.0, z), Vector3(1.08, 0.82, 0.86))
		_drawer(Vector3(x, 0.66, z))
		_cupboard_door(Vector3(x, 0.27, z + 0.45), Vector2(1.04, 0.46), -1.0 if i % 2 == 0 else 1.0)
	_stock(R + "pot_A.gltf", Vector3(-1.1, 0.06, z), 0.4, "η κατσαρόλα")
	_stock(R + "pan_A.gltf", Vector3(0.0, 0.06, z), 0.55, "το τηγάνι")
	_stock(R + "jar_B_medium.gltf", Vector3(1.1, 0.06, z), 0.3, "το βάζο")
	_stock(R + "pot_A.gltf", Vector3(2.2, 0.06, z), 0.4, "η κατσαρόλα")

	# Arbeitsplatte
	Items.box(self, Vector3(4.44, 0.08, 0.96), Vector3(0.55, COUNTER_Y - 0.04, z), ORANGE)
	Items.box(self, Vector3(4.44, 0.18, 0.08), Vector3(0.55, COUNTER_Y + 0.09, -3.96), ORANGE)
	solid(self, Vector3(4.44, 0.08, 0.96), Vector3(0.55, COUNTER_Y - 0.04, z))
	solid(self, Vector3(4.44, 0.8, 0.5), Vector3(0.55, 0.4, -3.8))
	# Spüle
	Items.box(self, Vector3(0.66, 0.01, 0.46), Vector3(1.1, COUNTER_Y + 0.004, z), METAL)
	Items.box(self, Vector3(0.56, 0.012, 0.36), Vector3(1.1, COUNTER_Y + 0.006, z), METAL.darkened(0.45))
	_build_tap(Vector3(1.1, COUNTER_Y, -3.85))

	_build_stove(Vector3(3.32, 0.0, z))

	# Oberschränke mit zwei Türen
	for x in [0.0, 2.2]:
		_carcass(Vector3(x, 1.55, -3.78), Vector3(1.08, 0.9, 0.42))
		for side in [-1.0, 1.0]:
			_cupboard_door(Vector3(x + side * 0.265, 2.0, -3.55), Vector2(0.51, 0.88), side)

	var board := _model(R + "cuttingboard.gltf", Vector3(BOARD_POS.x, COUNTER_Y, BOARD_POS.z), 0.0, Vector3.ONE * 0.42)
	solid(board, Vector3(1.5, 0.15, 1.0), Vector3(0, 0.075, 0), "cutboard").set_meta("label", "η σανίδα κοπής")
	knife = Node3D.new()
	knife.position = Vector3(0.5, COUNTER_Y + 0.025, -3.3)
	add_child(knife)
	var blade: Node3D = (load(R + "knife.gltf") as PackedScene).instantiate()
	blade.scale = Vector3.ONE * 0.28
	blade.rotation.x = -PI / 2.0
	knife.add_child(blade)
	label(self, "η σανίδα κοπής", Vector3(BOARD_POS.x, COUNTER_Y + 0.42, -3.5), 0.002)
	_model(R + "jar_B_medium.gltf", Vector3(-1.4, COUNTER_Y, -3.7), 0.0, Vector3.ONE * 0.4)
	_model(R + "jar_C_large.gltf", Vector3(-1.05, COUNTER_Y, -3.7), 0.0, Vector3.ONE * 0.4)
	_model(F + "cactus_small_B.gltf", Vector3(-0.6, COUNTER_Y, -3.8), 0.0, Vector3.ONE * 0.5)


## Offener Korpus ohne Vorderseite. pos = Mitte der Unterkante.
func _carcass(pos: Vector3, size: Vector3) -> void:
	var t := 0.04
	for side in [-1.0, 1.0]:
		Items.box(self, Vector3(t, size.y, size.z), pos + Vector3(side * (size.x - t) / 2.0, size.y / 2.0, 0), WHITE)
	Items.box(self, Vector3(size.x, t, size.z), pos + Vector3(0, t / 2.0, 0), WHITE)
	Items.box(self, Vector3(size.x, t, size.z), pos + Vector3(0, size.y - t / 2.0, 0), WHITE)
	Items.box(self, Vector3(size.x - t, size.y - t, t), pos + Vector3(0, size.y / 2.0, -(size.z - t) / 2.0), INSIDE)


## side: an welcher Kante das Scharnier sitzt (-1 links, 1 rechts). pos = Mitte der Tür.
func _cupboard_door(pos: Vector3, size: Vector2, side: float) -> void:
	var pivot := Node3D.new()
	pivot.position = pos + Vector3(side * size.x / 2.0, 0, 0)
	add_child(pivot)
	var center := Vector3(-side * size.x / 2.0, 0, 0)
	Items.box(pivot, Vector3(size.x, size.y, 0.04), center, WHITE)
	var knob := SphereMesh.new()
	knob.radius = 0.028
	knob.height = 0.056
	Items.mesh(pivot, knob, Vector3(-side * (size.x - 0.09), 0, 0.045), ORANGE)
	solid(pivot, Vector3(size.x, size.y, 0.05), center, "door", DOOR_LAYERS)
	_add_door("hinge", "το ντουλάπι", "το ντουλάπι", [{"node": pivot, "closed": 0.0, "open": side * (1.35 if size.x < 0.8 else 1.1)}])


func _drawer(pos: Vector3) -> void:
	var node := Node3D.new()
	node.position = Vector3(pos.x, pos.y, pos.z)
	add_child(node)
	Items.box(node, Vector3(1.04, 0.26, 0.04), Vector3(0, 0, 0.45), WHITE)
	Items.box(node, Vector3(0.24, 0.035, 0.04), Vector3(0, 0, 0.49), ORANGE)
	Items.box(node, Vector3(0.96, 0.02, 0.8), Vector3(0, -0.1, 0.04), INSIDE)
	for side in [-1.0, 1.0]:
		Items.box(node, Vector3(0.02, 0.14, 0.8), Vector3(side * 0.48, -0.04, 0.04), INSIDE)
	Items.box(node, Vector3(0.96, 0.14, 0.02), Vector3(0, -0.04, -0.36), INSIDE)
	solid(node, Vector3(1.04, 0.26, 0.06), Vector3(0, 0, 0.45), "door", DOOR_LAYERS)
	# Der Kasten selbst: nur für den Spieler fest, Blick und Klick gehen hindurch
	solid(node, Vector3(1.0, 0.24, 0.84), Vector3(0, -0.01, 0.03), "", 8)
	drawers.append(node)
	_add_door("drawer", "το συρτάρι", "το συρτάρι", [{"node": node, "closed": pos.z, "open": pos.z + 0.5}])


func _build_stove(pos: Vector3) -> void:
	_carcass_color(pos, Vector3(1.08, 0.86, 0.9), RED)
	Items.box(self, Vector3(1.08, 0.05, 0.96), pos + Vector3(0, 0.885, 0), METAL)
	solid(self, Vector3(1.08, 0.9, 0.9), pos + Vector3(0, 0.45, -0.1))
	for x in [-0.26, 0.26]:
		for z in [-0.22, 0.22]:
			Items.disc(self, 0.15, 0.02, pos + Vector3(x, 0.92, z), Color(0.15, 0.15, 0.17))
			Items.disc(self, 0.07, 0.024, pos + Vector3(x, 0.922, z), RED)
	for i in 4:
		Items.disc(self, 0.035, 0.04, pos + Vector3(-0.3 + i * 0.2, 0.78, 0.47), METAL.darkened(0.4)).rotation.x = PI / 2.0
	var flap := Node3D.new()
	flap.position = pos + Vector3(0, 0.08, 0.47)
	add_child(flap)
	Items.box(flap, Vector3(0.98, 0.6, 0.05), Vector3(0, 0.3, 0), RED.lightened(0.08))
	Items.box(flap, Vector3(0.6, 0.3, 0.02), Vector3(0, 0.3, 0.03), Color(0.12, 0.14, 0.2))
	Items.box(flap, Vector3(0.7, 0.035, 0.04), Vector3(0, 0.52, 0.06), METAL.lightened(0.3))
	solid(flap, Vector3(0.98, 0.6, 0.07), Vector3(0, 0.3, 0), "door", DOOR_LAYERS)
	var glow := OmniLight3D.new()
	glow.position = pos + Vector3(0, 0.35, 0.1)
	glow.omni_range = 0.8
	glow.light_energy = 1.2
	glow.light_color = Color(1.0, 0.6, 0.3)
	add_child(glow)
	_add_door("flap", "ο φούρνος", "τον φούρνο", [{"node": flap, "closed": 0.0, "open": 1.5}], [glow])
	_stock(R + "pot_A.gltf", pos + Vector3(0, 0.06, 0), 0.4, "η κατσαρόλα")
	_model(R + "pot_A_stew.gltf", pos + Vector3(-0.26, 0.93, -0.22), 0.0, Vector3.ONE * 0.3)


func _carcass_color(pos: Vector3, size: Vector3, color: Color) -> void:
	for side in [-1.0, 1.0]:
		Items.box(self, Vector3(0.05, size.y, size.z), pos + Vector3(side * (size.x - 0.05) / 2.0, size.y / 2.0, 0), color)
	Items.box(self, Vector3(size.x, 0.08, size.z), pos + Vector3(0, 0.04, 0), color)
	Items.box(self, Vector3(size.x, 0.18, size.z), pos + Vector3(0, size.y - 0.09, 0), color)
	Items.box(self, Vector3(size.x, size.y, 0.05), pos + Vector3(0, size.y / 2.0, -size.z / 2.0), color.darkened(0.5))


## Etwas im Schrank (nicht nehmbar, aber mit Wort beim Anschauen).
func _stock(path: String, pos: Vector3, size: float, word: String, parent: Node3D = self, kind := "thing") -> void:
	var holder := Node3D.new()
	holder.position = pos
	parent.add_child(holder)
	Items.fit(holder, path, size)
	var h := Items.bounds(holder.get_child(0), Transform3D()).size.y
	solid(holder, Vector3(size, maxf(h, 0.12), size * 0.8), Vector3(0, maxf(h, 0.12) / 2.0, 0), kind, 2).set_meta("label", word)


func _build_table() -> void:
	_model(R + "table_round_B.gltf", TABLE_POS, 0.0, Vector3(0.55, TABLE_TOP_Y, 0.55))
	var top := StaticBody3D.new()
	top.position = TABLE_POS + Vector3(0, TABLE_TOP_Y / 2.0, 0)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.8
	cyl.height = TABLE_TOP_Y
	cs.shape = cyl
	top.add_child(cs)
	add_child(top)
	for side in [-1.0, 1.0]:
		var pos := TABLE_POS + Vector3(side * 1.05, 0, 0)
		_model(R + "chair_A.gltf", pos, -side * PI / 2.0, Vector3.ONE * 0.7)
		solid(self, Vector3(0.5, 0.8, 0.5), pos + Vector3(0, 0.4, 0))
		var deco := _model(R + "plate.gltf", TABLE_POS + Vector3(side * 0.52, TABLE_TOP_Y, 0), 0.0, Vector3.ONE * 0.3)
		solid(deco, Vector3(0.95, 0.1, 0.95), Vector3(0, 0.05, 0))   # Dinge liegen auf dem Teller, nicht darin
	var bowl := _model(R + "bowl.gltf", TABLE_POS + Vector3(0, TABLE_TOP_Y, 0), 0.0, Vector3.ONE * 0.38)
	# Klickbereich so groß wie die Schüssel (abgelegte Dinge schweben sonst über ihr)
	var bowl_body := solid(bowl, Vector3(1.0, 0.32, 1.0), Vector3(0, 0.16, 0), "bowl")
	bowl_body.set_meta("label", "το μπολ")
	dishes["bowl"] = {"node": bowl, "body": bowl_body}
	var plate := _model(R + "plate.gltf", TABLE_POS + Vector3(0, TABLE_TOP_Y, 0), 0.0, Vector3(0.4, 0.4, 0.4))
	var plate_body := solid(plate, Vector3(1.0, 0.14, 1.0), Vector3(0, 0.07, 0), "bowl")
	plate_body.set_meta("label", "το πιάτο")
	dishes["plate"] = {"node": plate, "body": plate_body}
	dish_label = label(self, "το μπολ", BOWL_POS + Vector3(0, 0.24, 0), 0.0016)
	set_dish("bowl")


## Auf dem Tisch steht entweder το μπολ oder το πιάτο.
func set_dish(kind: String) -> void:
	for k in dishes:
		var on: bool = k == kind
		dishes[k]["node"].visible = on
		dishes[k]["body"].collision_layer = 1 if on else 0
	dish_label.text = dishes[kind]["body"].get_meta("label")
	dish_label.position.y = BOWL_POS.y + (0.24 if kind == "bowl" else 0.18)


## Η βρύση: Hebel dreht sich, Wasser läuft.
func _build_tap(base: Vector3) -> void:
	var chrome := METAL.lightened(0.3)
	Items.disc(self, 0.025, 0.28, base + Vector3(0, 0.14, 0), chrome)
	Items.box(self, Vector3(0.04, 0.04, 0.22), base + Vector3(0, 0.28, 0.09), chrome)
	var lever := Node3D.new()
	lever.position = base + Vector3(0, 0.3, 0)
	add_child(lever)
	Items.disc(lever, 0.03, 0.03, Vector3.ZERO, chrome)
	Items.box(lever, Vector3(0.024, 0.024, 0.13), Vector3(0, 0.03, -0.06), chrome).rotation.x = -0.35
	Items.mesh(lever, _ball(0.022), Vector3(0, 0.055, -0.12), Color(0.2, 0.45, 0.85))
	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.55, 0.8, 1.0, 0.6)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.emission_enabled = true
	water_mat.emission = Color(0.3, 0.55, 0.8)
	water_mat.emission_energy_multiplier = 0.4
	var stream := CylinderMesh.new()
	stream.top_radius = 0.011
	stream.bottom_radius = 0.016
	stream.height = 0.25
	_water = MeshInstance3D.new()
	_water.mesh = stream
	_water.material_override = water_mat
	_water.position = base + Vector3(0, 0.135, 0.19)
	add_child(_water)
	var splash := CPUParticles3D.new()
	var drop := SphereMesh.new()
	drop.radius = 0.008
	drop.height = 0.016
	drop.material = water_mat
	splash.mesh = drop
	splash.amount = 24
	splash.lifetime = 0.35
	splash.direction = Vector3.UP
	splash.spread = 70.0
	splash.initial_velocity_min = 0.4
	splash.initial_velocity_max = 0.8
	splash.gravity = Vector3(0, -6, 0)
	splash.position = base + Vector3(0, 0.01, 0.19)
	add_child(splash)
	var body := solid(self, Vector3(0.16, 0.36, 0.34), base + Vector3(0, 0.18, 0.08), "door", 4)
	_add_door("hinge", "η βρύση", "τη βρύση", [{"node": lever, "closed": 0.0, "open": 0.9}], [_water, splash], [body])


## Φρούτα und Λαχανικά: niedriges Regal an der rechten Wand mit zwei Kisten.
func _build_market() -> void:
	var center := Vector3(3.62, 0.0, (FRUIT_CRATE.z + VEG_CRATE.z) / 2.0)
	var length := 1.95
	Items.box(self, Vector3(0.72, 0.72, length), center + Vector3(0, 0.36, 0), WHITE)
	Items.box(self, Vector3(0.78, 0.06, length + 0.06), center + Vector3(0, 0.75, 0), ORANGE)
	solid(self, Vector3(0.78, 0.78, length + 0.06), center + Vector3(0, 0.39, 0))
	for c in [[FRUIT_CRATE, "Φρούτα"], [VEG_CRATE, "Λαχανικά"]]:
		var p: Vector3 = c[0]
		var crate := Node3D.new()
		crate.position = Vector3(p.x, COUNTER_Y - 0.12, p.z)
		add_child(crate)
		Items.fit(crate, R + "crate.gltf", 0.86)
		crate.scale.y = 0.42   # flache Obstkiste, damit man hineinsieht
		# Schild an der Wand
		Items.box(self, Vector3(0.03, 0.28, 0.8), Vector3(3.97, 1.42, p.z), Color(0.55, 0.36, 0.2))
		var sign_label := label(self, c[1], Vector3(3.94, 1.42, p.z), 0.0028)
		sign_label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		sign_label.rotation.y = -PI / 2.0


static func _ball(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	return m


func _model(path: String, pos: Vector3, yaw := 0.0, scl := Vector3.ONE) -> Node3D:
	var node: Node3D = (load(path) as PackedScene).instantiate()
	node.position = pos
	node.rotation.y = yaw
	node.scale = scl
	add_child(node)
	return node


static func solid(parent: Node, size: Vector3, pos: Vector3, kind := "", layer := 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = layer
	body.collision_mask = 0
	if kind != "":
		body.set_meta("kind", kind)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)
	return body


static func label(parent: Node, text: String, pos: Vector3, px: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.pixel_size = px
	l.font = UI.title_font()
	l.font_size = 56
	l.outline_size = 16
	l.outline_modulate = Color(0.12, 0.17, 0.32)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(l)
	return l


## Automatische Grafikqualität: misst die Bildrate und schaltet bei Bedarf schrittweise herunter
## (Stufe 3 = volle Qualität, 0 = schlank). Wirkt nur nach unten, damit nichts hin- und herspringt.
func _make_auto_quality() -> Node:
	var n := Node.new()
	n.name = "AutoQuality"
	n.set_script(AutoQuality)
	n.set("env", get_node_or_null("WorldEnvironment"))
	return n

const AutoQuality := preload("res://scripts/auto_quality.gd")
