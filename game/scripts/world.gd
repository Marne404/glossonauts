extends Node3D
## Der Raum: Wände, Möbel und alles, was sich öffnen lässt.
## Kollisionsebenen: 1 = fest (blockiert Spieler), 2 = Zutaten, 4 = Interaktion (Türen/Objekte).

const Items := preload("res://scripts/items.gd")
const FONT := preload("res://fonts/ComicRelief-Bold.ttf")
const R := "res://assets/restaurant/"
const F := "res://assets/furniture/"

const FRIDGE_POS := Vector3(-2.7, 0.0, -3.35)
const COUNTER_Y := 0.9
const BOARD_POS := Vector3(0.1, 0.94, -3.3)
const TABLE_POS := Vector3(0.0, 0.0, 0.5)
const TABLE_TOP_Y := 0.75
const BOWL_POS := Vector3(0.0, 0.8, 0.5)

const WHITE := Color(0.96, 0.95, 0.92)
const INSIDE := Color(0.78, 0.72, 0.62)
const ORANGE := Color(0.88, 0.45, 0.2)
const RED := Color(0.75, 0.1, 0.14)
const METAL := Color(0.55, 0.58, 0.62)

## {"nodes": [Node3D], "type": "hinge"|"drawer"|"flap", "open": float, "name": String}
var doors: Array[Dictionary] = []
var knife: Node3D


var fixtures := {}


func _ready() -> void:
	get_tree().root.add_child.call_deferred(_make_auto_quality())
	_build_room()
	_build_fridge()
	_build_counter()
	_build_table()


func set_door(index: int, open: bool, instant := false) -> void:
	var d: Dictionary = doors[index]
	d["is_open"] = open
	for entry in d["nodes"]:
		var node: Node3D = entry["node"]
		var prop: String = {"hinge": "rotation:y", "drawer": "position:z", "flap": "rotation:x"}[d["type"]]
		var value: float = entry["open"] if open else entry["closed"]
		if instant:
			node.set_indexed(prop, value)
		else:
			create_tween().tween_property(node, prop, value, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var blocker: StaticBody3D = entry.get("blocker")
		if blocker:
			# The ray-pick target stays on interaction layer 3; a separate body
			# on physics layer 4 blocks the player only while the panel is open.
			blocker.collision_layer = 4
			blocker.collision_mask = 0
		var physical_blocker: StaticBody3D = entry.get("physical_blocker")
		if physical_blocker:
			physical_blocker.collision_layer = 8 if open else 0
			physical_blocker.collision_mask = 0


func _add_door(type: String, label: String, entries: Array) -> int:
	var index := doors.size()
	doors.append({"type": type, "name": label, "nodes": entries, "is_open": false})
	for entry in entries:
		for body in (entry["node"] as Node3D).find_children("*", "StaticBody3D", true, false):
			body.set_meta("door", index)
			body.set_meta("label", label)
		var blocker: StaticBody3D = entry.get("blocker")
		if blocker:
			var physical_blocker := StaticBody3D.new()
			physical_blocker.position = blocker.position
			physical_blocker.collision_layer = 0
			physical_blocker.collision_mask = 0
			for child in blocker.get_children():
				if child is CollisionShape3D:
					var physical_shape := (child as CollisionShape3D).duplicate() as CollisionShape3D
					physical_blocker.add_child(physical_shape)
			blocker.get_parent().add_child(physical_blocker)
			entry["physical_blocker"] = physical_blocker
			physical_blocker.set_meta("kind", "door_blocker")
			physical_blocker.set_meta("door", index)
	return index


func toggle_door(index: int, who: int) -> void:
	if index < 0 or index >= doors.size():
		return
	set_door(index, not doors[index]["is_open"])
	var verb := "Κλείνω" if doors[index]["is_open"] else "Ανοίγω"
	if kitchen_owner:
		kitchen_owner._tell(who, "%s %s." % [verb, doors[index]["name"]], "")


func toggle_fixture(id: String, who: int) -> void:
	if id == "tap":
		fixtures["tap"]["on"] = not fixtures["tap"]["on"]
		fixtures["tap"]["water"].visible = fixtures["tap"]["on"]
		var phrase := "Ανοίγω τη βρύση." if fixtures["tap"]["on"] else "Κλείνω τη βρύση."
		if kitchen_owner:
			kitchen_owner._tell(who, phrase, "")
	elif id == "oven":
		toggle_door(doors.size() - 1, who)
	elif id == "fridge":
		toggle_door(0, who)


var kitchen_owner: Node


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
	# warmes Deckenlicht mit weichen Schatten
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.8, -0.5)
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
	if OS.has_feature("web"):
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
	_model(F + "cactus_medium_A.gltf", Vector3(-3.5, 0, -1.6), 0.0, Vector3.ONE * 0.9)
	_model(F + "pictureframe_large_A.gltf", Vector3(-3.98, 1.8, 0.2), PI / 2.0, Vector3.ONE * 0.8)
	_model(F + "pictureframe_medium.gltf", Vector3(3.98, 1.8, -0.4), -PI / 2.0)
	_model(F + "shelf_B_large_decorated.gltf", Vector3(-1.45, 1.75, -3.95), 0.0, Vector3.ONE * 0.55)


func _build_fridge() -> void:
	var fridge := _model(R + "fridge_A.gltf", FRIDGE_POS, 0.0, Vector3.ONE * 0.9)
	var fx := FRIDGE_POS.x
	var fz := FRIDGE_POS.z
	solid(self, Vector3(1.8, 2.25, 0.2), Vector3(fx, 1.12, fz - 0.8))
	for side in [-1.0, 1.0]:
		solid(self, Vector3(0.1, 2.25, 1.2), Vector3(fx + side * 0.85, 1.12, fz - 0.2))
	for door in fridge.find_children("*door*", "MeshInstance3D", true, false):
		var aabb: AABB = (door as MeshInstance3D).get_aabb()
		var blocker := solid(door, aabb.size, aabb.get_center(), "door", 4)
		_add_door("hinge", "το ψυγείο", [{"node": door, "closed": 0.0, "open": 1.9, "blocker": blocker}])
	label(self, "το ψυγείο", Vector3(fx, 2.5, fz + 0.5), 0.003)


func _build_counter() -> void:
	var z := -3.54
	# Unterschränke: Schublade oben, Tür unten
	for i in 4:
		var x := -1.1 + i * 1.1
		_carcass(Vector3(x, 0.0, z), Vector3(1.08, 0.82, 0.86))
		_drawer(Vector3(x, 0.66, z))
		_cupboard_door(Vector3(x, 0.27, z + 0.45), Vector2(1.04, 0.46), -1.0 if i % 2 == 0 else 1.0)
	_stock(R + "pot_A.gltf", Vector3(-1.1, 0.06, z), 0.4, "κατσαρόλα")
	_stock(R + "plate.gltf", Vector3(0.0, 0.06, z), 0.4, "πιάτο")
	_stock(R + "jar_B_medium.gltf", Vector3(1.1, 0.06, z), 0.3, "βάζο")
	_stock(R + "pan_A.gltf", Vector3(2.2, 0.06, z), 0.55, "τηγάνι")

	# Arbeitsplatte
	Items.box(self, Vector3(4.44, 0.08, 0.96), Vector3(0.55, COUNTER_Y - 0.04, z), ORANGE)
	Items.box(self, Vector3(4.44, 0.18, 0.08), Vector3(0.55, COUNTER_Y + 0.09, -3.96), ORANGE)
	solid(self, Vector3(4.44, 0.08, 0.96), Vector3(0.55, COUNTER_Y - 0.04, z))
	solid(self, Vector3(4.44, 0.8, 0.5), Vector3(0.55, 0.4, -3.8))
	# Spüle
	Items.box(self, Vector3(0.66, 0.01, 0.46), Vector3(1.1, COUNTER_Y + 0.004, z), METAL)
	Items.box(self, Vector3(0.56, 0.012, 0.36), Vector3(1.1, COUNTER_Y + 0.006, z), METAL.darkened(0.45))
	Items.disc(self, 0.025, 0.28, Vector3(1.1, COUNTER_Y + 0.14, -3.85), METAL.lightened(0.3))
	Items.box(self, Vector3(0.04, 0.04, 0.22), Vector3(1.1, COUNTER_Y + 0.28, -3.76), METAL.lightened(0.3))
	var faucet_hit := solid(self, Vector3(0.24, 0.48, 0.24), Vector3(1.1, COUNTER_Y + 0.25, -3.76), "fixture", 4)
	faucet_hit.set_meta("fixture", "tap")
	faucet_hit.set_meta("label", "η βρύση")
	fixtures["tap"] = {"water": Items.box(self, Vector3(0.035, 0.2, 0.035), Vector3(1.1, COUNTER_Y + 0.05, -3.76), Color(0.1, 0.6, 0.95)), "on": false}
	fixtures["tap"]["water"].visible = false
	var oven_hit := solid(self, Vector3(1.0, 0.62, 0.15), Vector3(3.32, 0.36, -3.0), "fixture", 0)
	oven_hit.set_meta("fixture", "oven")
	oven_hit.set_meta("label", "ο φούρνος")
	var fridge_hit := solid(self, Vector3(0.45, 1.5, 0.4), Vector3(-2.7, 1.1, -2.45), "fixture", 0)
	fridge_hit.set_meta("fixture", "fridge")
	fridge_hit.set_meta("label", "το ψυγείο")

	_build_stove(Vector3(3.32, 0.0, z))

	# Oberschränke mit zwei Türen
	for x in [0.0, 2.2]:
		_carcass(Vector3(x, 1.55, -3.78), Vector3(1.08, 0.9, 0.42))
		for side in [-1.0, 1.0]:
			_cupboard_door(Vector3(x + side * 0.265, 2.0, -3.55), Vector2(0.51, 0.88), side)
		_stock(R + "bowl.gltf", Vector3(x - 0.22, 1.61, -3.76), 0.3, "μπολ")
		_stock(R + "jar_C_large.gltf", Vector3(x + 0.22, 1.61, -3.76), 0.24, "βάζο")

	var board := _model(R + "cuttingboard.gltf", Vector3(BOARD_POS.x, COUNTER_Y, BOARD_POS.z), 0.0, Vector3.ONE * 0.42)
	solid(board, Vector3(1.5, 0.15, 1.0), Vector3(0, 0.075, 0), "cutboard", 4).set_meta("label", "σανίδα κοπής")
	knife = Node3D.new()
	knife.position = Vector3(0.5, COUNTER_Y + 0.025, -3.3)
	add_child(knife)
	var blade: Node3D = (load(R + "knife.gltf") as PackedScene).instantiate()
	blade.scale = Vector3.ONE * 0.28
	blade.rotation.x = -PI / 2.0
	knife.add_child(blade)
	label(self, "σανίδα κοπής", Vector3(BOARD_POS.x, COUNTER_Y + 0.42, -3.5), 0.002)
	_model(R + "jar_B_medium.gltf", Vector3(-1.4, COUNTER_Y, -3.7), 0.0, Vector3.ONE * 0.4)
	_model(R + "jar_C_large.gltf", Vector3(-1.05, COUNTER_Y, -3.7), 0.0, Vector3.ONE * 0.4)
	_model(F + "cactus_small_B.gltf", Vector3(1.6, COUNTER_Y, -3.8), 0.0, Vector3.ONE * 0.5)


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
	var blocker := solid(pivot, Vector3(size.x, size.y, 0.05), center, "door", 4)
	_add_door("hinge", "το ντουλάπι", [{"node": pivot, "closed": 0.0, "open": side * (1.35 if size.x < 0.8 else 1.1), "blocker": blocker}])


func _drawer(pos: Vector3) -> void:
	var node := Node3D.new()
	node.position = Vector3(pos.x, pos.y, pos.z)
	add_child(node)
	Items.box(node, Vector3(1.04, 0.26, 0.04), Vector3(0, 0, 0.45), WHITE)
	Items.box(node, Vector3(0.24, 0.035, 0.04), Vector3(0, 0, 0.49), ORANGE)
	Items.box(node, Vector3(0.96, 0.02, 0.8), Vector3(0, -0.1, 0.04), INSIDE)
	for side in [-1.0, 1.0]:
		Items.box(node, Vector3(0.02, 0.14, 0.8), Vector3(side * 0.48, -0.04, 0.04), INSIDE)
	for i in 3:
		var tool := Items.fit(node, R + "knife.gltf", 0.3)
		tool.position += Vector3(-0.2 + i * 0.2, -0.08, 0.12)
		tool.rotation.x = -PI / 2.0
	var blocker := solid(node, Vector3(1.04, 0.26, 0.06), Vector3(0, 0, 0.45), "door", 4)
	_add_door("drawer", "το συρτάρι", [{"node": node, "closed": pos.z, "open": pos.z + 0.5, "blocker": blocker}])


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
	var blocker := solid(flap, Vector3(0.98, 0.6, 0.07), Vector3(0, 0.3, 0), "door", 4)
	_add_door("flap", "ο φούρνος", [{"node": flap, "closed": 0.0, "open": 1.5, "blocker": blocker}])
	_stock(R + "pot_A.gltf", pos + Vector3(0, 0.06, 0), 0.4, "κατσαρόλα")
	_model(R + "pot_A_stew.gltf", pos + Vector3(-0.26, 0.93, -0.22), 0.0, Vector3.ONE * 0.3)


func _carcass_color(pos: Vector3, size: Vector3, color: Color) -> void:
	for side in [-1.0, 1.0]:
		Items.box(self, Vector3(0.05, size.y, size.z), pos + Vector3(side * (size.x - 0.05) / 2.0, size.y / 2.0, 0), color)
	Items.box(self, Vector3(size.x, 0.08, size.z), pos + Vector3(0, 0.04, 0), color)
	Items.box(self, Vector3(size.x, 0.18, size.z), pos + Vector3(0, size.y - 0.09, 0), color)
	Items.box(self, Vector3(size.x, size.y, 0.05), pos + Vector3(0, size.y / 2.0, -size.z / 2.0), color.darkened(0.5))


## Etwas im Schrank (nicht nehmbar, aber mit Wort beim Anschauen).
func _stock(path: String, pos: Vector3, size: float, word: String) -> void:
	var holder := Node3D.new()
	holder.position = pos
	add_child(holder)
	Items.fit(holder, path, size)
	var h := Items.bounds(holder.get_child(0), Transform3D()).size.y
	solid(holder, Vector3(size, maxf(h, 0.12), size * 0.8), Vector3(0, maxf(h, 0.12) / 2.0, 0), "thing", 2).set_meta("label", word)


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
		_model(R + "plate.gltf", TABLE_POS + Vector3(side * 0.52, TABLE_TOP_Y, 0), 0.0, Vector3.ONE * 0.3)
	var bowl := _model(R + "bowl.gltf", TABLE_POS + Vector3(0, TABLE_TOP_Y, 0), 0.0, Vector3.ONE * 0.6)
	solid(bowl, Vector3(0.6, 0.25, 0.6), Vector3(0, 0.12, 0), "bowl", 4).set_meta("label", "σαλατιέρα")
	label(self, "σαλατιέρα", BOWL_POS + Vector3(0, 0.34, 0), 0.0016)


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
	l.font = FONT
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
