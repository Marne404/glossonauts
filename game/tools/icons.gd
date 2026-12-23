extends SceneTree
## Bilder der Dinge für die Karten (assets/icons/*.png) direkt mit Godot, ohne Web-Build und ohne Fenster:
##   ICONS="bala kalathi" [OUT=/ordner] tools/hidden.sh godot --path . --display-driver wayland \
##     --rendering-method gl_compatibility --audio-driver Dummy -s res://tools/icons.gd
## Gleiches Licht und gleicher Blick wie tools/icons.cjs. Danach: godot --headless --path . --import
## ITEM_ART=1: großes Bild (512) für die Kontrolle

const Ing := preload("res://scripts/ingredients.gd")
const Items := preload("res://scripts/items.gd")
const Dish := preload("res://scripts/dish.gd")


func _init() -> void:
	go()


func go() -> void:
	await process_frame
	var out := OS.get_environment("OUT") if OS.has_environment("OUT") else ProjectSettings.globalize_path("res://assets/icons")
	for id in OS.get_environment("ICONS").split(" ", false):
		var img: Image = await shot(id)
		print(id, " ", error_string(img.save_png(out + "/" + id + ".png")))
	quit()


func extra(id: String) -> Node3D:
	var h := Node3D.new()
	match id:
		"radio":
			Items.fit(h, "res://assets/kfurn/radio.glb", 0.3)
		"alarm":
			Items.fit(h, "res://assets/house/ksypnitiri.glb", 0.3)
		"light":
			Items.fit(h, "res://assets/furniture/lamp_table.gltf", 0.3)
		"window":
			var white := Color(0.97, 0.97, 0.95)
			Items.box(h, Vector3(0.3, 0.34, 0.012), Vector3(0, 0.17, -0.01), Color(0.45, 0.75, 0.95))
			for x in [-0.15, 0.0, 0.15]:
				Items.box(h, Vector3(0.03, 0.37, 0.03), Vector3(x, 0.17, 0), white)
			for y in [0.0, 0.17, 0.34]:
				Items.box(h, Vector3(0.33, 0.03, 0.03), Vector3(0, y, 0), white)
			Items.box(h, Vector3(0.4, 0.025, 0.08), Vector3(0, -0.025, 0.02), white)
	return h

func shot(id: String) -> Image:
	var svp := SubViewport.new()
	svp.size = Vector2i.ONE * (512 if OS.has_environment("ITEM_ART") else 192)
	svp.own_world_3d = true
	svp.transparent_bg = true
	svp.msaa_3d = Viewport.MSAA_4X
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(svp)
	var w := Node3D.new()
	svp.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1.0, 0.97, 0.92)
	e.ambient_light_energy = 0.62
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.12
	env.environment = e
	w.add_child(env)
	for l in [[Vector3(-50, -35, 0), 0.75], [Vector3(-20, 150, 0), 0.3]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		w.add_child(d)
	var node: Node3D
	if id.begins_with("dish_"):
		for r in Ing.RECIPES:
			if "dish_" + str(r["key"]) == id:
				var all := {}
				for i in r["items"]:
					all[i] = true
				node = Node3D.new()
				node.add_child(Items.fit(Node3D.new(), "res://assets/restaurant/%s.gltf" % ("bowl" if r["dish"] == "bowl" else "plate"), 0.36).get_parent())
				var food: Node3D = Dish.build(r, all, true)
				food.position.y = 0.0 if r["dish"] == "plate" else 0.006
				node.add_child(food)
	elif Ing.ITEMS.has(id):
		node = Items.visual(id, false)
	else:
		node = extra(id)
	w.add_child(node)
	var b := Items.bounds(node, Transform3D())
	var c := b.get_center()
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = b.size.length() * 0.5 * (1.75 if id.begins_with("dish_") else 2.05)
	var steep: bool = id in ["maxairi", "pirouni", "koutali", "piato", "bol", "tigani", "tapsi", "tilekontrol", "xeiristirio", "xtena", "odontovourtsa", "vivlio", "pitzames", "roucha_kokkina", "roucha_prasina", "roucha_kitrina"] or id.begins_with("dish_")
	if id == "vivlio":
		steep = false
		node.rotation.y = -0.7 if Items.pick("school/book", "") != "" else 0.5 + PI
	var dir := Vector3(0.25, 1.0, 0.45) if steep else Vector3(0.12, 0.5, 0.85)
	w.add_child(cam)
	cam.position = c + dir.normalized() * 3.0
	cam.look_at(c)
	cam.current = true
	for i in 6:
		await process_frame
	var img := svp.get_texture().get_image()
	svp.queue_free()
	return img
