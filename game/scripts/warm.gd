extends RefCounted
## Übersetzt im Hintergrund alle Shader, die erst mitten im Spiel gebraucht werden (Pfanne, Seifenblasen, Pyjama …), einen je Bild, solange
## das Menü offen ist. Sonst bleibt das Bild im Browser genau im schönsten Moment 0,2–1 s stehen. Aufruf: house.gd _warm_up.
## Die Materialien bleiben in `keep`: Gibt es zu einer Art Material keines mehr, wirft Godot den Shader weg und übersetzt ihn beim nächsten Mal neu.
## Neuer Shader oder neue Art Material in einer Animation: hier eine Zeile dazu.

## Küche zuerst, dort beginnt man
const SHADERS := ["cooking", "cook_clock", "pizza", "hot_oil", "yogurt", "wet_soil", "bedding", "cloth", "pants", "duvet", "towel_wrap", "foam",
	"soap_bubble", "shower_water", "shower_film", "shower_cloth", "page", "page_shadow"]
const LIVING := ["ribbon", "puzzle_piece", "puzzle_shadow", "res://scripts/missions/living_nap_pillow.gdshader"]   # nur im Wohnzimmer
## Arten von StandardMaterial3D, die erst mit einer Animation auftauchen (Eigenschaften, die vom Üblichen abweichen); MANY für Teilchen und MultiMesh
const PLAIN: Array[Dictionary] = [{"shading_mode": 0}, {"shading_mode": 0, "transparency": 1}, {"shading_mode": 0, "cull_mode": 2}, {"transparency": 1},
	{"shading_mode": 0, "cull_mode": 2, "vertex_color_use_as_albedo": true}, {"shading_mode": 0, "transparency": 1, "blend_mode": 1, "cull_mode": 2},
	{"vertex_color_use_as_albedo": true, "vertex_color_is_srgb": true, "cull_mode": 2, "emission_enabled": true}]
const MANY: Array[Dictionary] = [{}, {"cull_mode": 2}, {"shading_mode": 0}, {"transparency": 1}, {"vertex_color_use_as_albedo": true},
	{"shading_mode": 0, "vertex_color_use_as_albedo": true}, {"shading_mode": 0, "transparency": 1}, {"shading_mode": 0, "transparency": 1, "blend_mode": 1},
	{"vertex_color_use_as_albedo": true, "cull_mode": 2}, {"vertex_color_use_as_albedo": true, "vertex_color_is_srgb": true},
	{"vertex_color_use_as_albedo": true, "vertex_color_is_srgb": true, "cull_mode": 2},
	{"vertex_color_use_as_albedo": true, "vertex_color_is_srgb": true, "emission_enabled": true},
	{"shading_mode": 0, "transparency": 1, "billboard_mode": 3, "billboard_keep_scale": true},
	{"shading_mode": 0, "transparency": 1, "billboard_mode": 3, "billboard_keep_scale": true, "vertex_color_use_as_albedo": true}]

const Rooms := preload("res://scripts/rooms.gd")
const Dish := preload("res://scripts/dish.gd")
const Ing := preload("res://scripts/ingredients.gd")

static var keep: Array[Material] = []


static func run(house: Node3D, view: SubViewport, cam: Camera3D) -> void:
	if not keep.is_empty():
		return
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.004
	var box := AABB(Vector3.ONE * -0.5, Vector3.ONE)   # manche Shader verschieben die Punkte weit
	var one := MeshInstance3D.new()
	one.mesh = quad
	one.custom_aabb = box
	var many := MultiMeshInstance3D.new()
	many.multimesh = MultiMesh.new()
	many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	many.multimesh.use_colors = true
	many.multimesh.mesh = quad
	many.multimesh.instance_count = 1
	many.multimesh.set_instance_transform(0, Transform3D())
	many.custom_aabb = box
	var tray := Node3D.new()
	tray.add_child(one)
	tray.add_child(many)
	house.add_child(tray)
	# Welche Fassung eines Shaders gebraucht wird, hängt an den Lichtern: Im Wohnzimmer scheint ein Spot (Mond), sonst nirgends
	for name: String in SHADERS + LIVING:
		var s := ShaderMaterial.new()
		s.shader = load(name if name.begins_with("res://") else "res://shaders/%s.gdshader" % name)
		await _show(house, view, cam, tray, one, s, "living" if name in LIVING else "bedroom")
	for key in ["bedroom", "living"]:
		for list in [PLAIN, MANY]:
			for p: Dictionary in list:
				var m := StandardMaterial3D.new()
				for what in p:
					m.set(what, p[what])
				await _show(house, view, cam, tray, one if list == PLAIN else many, m, key)
	tray.queue_free()
	# Gerichte einmal fertig bauen: Ihre Formen werden ausgerechnet und behalten (die Pizza brauchte sonst beim Belegen 0,4 s)
	for rec: Dictionary in Ing.RECIPES:
		for turned in [false, true]:
			var list: Array = (rec["items"] as Array).duplicate()
			if turned:
				list.reverse()
			var done := {}
			for id in list:
				done[id] = 1
			for finished in [false, true]:
				await _calm(house, view)
				Dish.build(rec, done, finished).free()
				await house.get_tree().process_frame


static func _show(house: Node3D, view: SubViewport, cam: Camera3D, tray: Node3D, look: GeometryInstance3D, m: Material, key: String) -> void:
	keep.append(m)
	await _calm(house, view)
	for n: GeometryInstance3D in tray.get_children():
		n.visible = n == look
	look.material_override = m
	tray.position = Rooms.center(key) + (Vector3(3.6, 2.7, 3.6) if key == "living" else Vector3(3.6, 2.7, 0.0))
	cam.global_transform = Transform3D(Basis(), tray.position + Vector3(0, 0, 0.6))
	house._warming = key
	await house.get_tree().process_frame
	await house.get_tree().process_frame
	house._warming = ""


## Wer schon spielt, soll davon nichts merken: dann nur weitermachen, wenn er gerade still steht und nirgends hinschaut.
static func _calm(house: Node3D, view: SubViewport) -> void:
	var tree := house.get_tree()
	var since := 0.0
	var last := Transform3D()
	var hud: Node = house.k.hud
	while not hud.menu.visible and since < 0.8:
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		await tree.create_timer(0.1).timeout
		var now: Transform3D = house.k.player.camera.global_transform
		since = since + 0.1 if now.is_equal_approx(last) else 0.0
		last = now
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
