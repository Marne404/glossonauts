extends SceneTree
## Rendert kleine Bilder aller Zutaten und fertigen Gerichte für die Rezeptkarte (assets/icons/*.png).
## Aufruf (nicht headless): godot --path . -s res://tools/make_icons.gd
## Nur einzelne neu rendern:  godot --path . -s res://tools/make_icons.gd -- tigani tapsi dish_fries
const Ing := preload("res://scripts/ingredients.gd")
const Items := preload("res://scripts/items.gd")
const Dish := preload("res://scripts/dish.gd")
const SIZE := 192


func _init() -> void:
	await process_frame
	var svp := SubViewport.new()
	svp.size = Vector2i(SIZE, SIZE)
	svp.transparent_bg = true
	svp.msaa_3d = Viewport.MSAA_8X
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(svp)
	var w := Node3D.new()
	svp.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1.0, 0.97, 0.92)
	e.ambient_light_energy = 0.75
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.12
	env.environment = e
	w.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-50, -35, 0)
	key.light_energy = 1.1
	w.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 150, 0)
	rim.light_energy = 0.5
	w.add_child(rim)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	w.add_child(cam)
	var jobs := []
	for id in Ing.ITEMS:
		jobs.append([id, Items.visual(id, false)])
	for r in Ing.RECIPES:
		var all := {}
		for id in r["items"]:
			all[id] = true
		var holder := Node3D.new()
		var plate := Items.fit(Node3D.new(), "res://assets/restaurant/%s.gltf" % ("bowl" if r["dish"] == "bowl" else "plate"), 0.36)
		holder.add_child(plate.get_parent())
		var food: Node3D = Dish.build(r, all, true)
		food.position.y = 0.0 if r["dish"] == "plate" else 0.006
		holder.add_child(food)
		jobs.append(["dish_" + str(r["key"]), holder])
	var only := OS.get_cmdline_user_args()
	if not only.is_empty():
		jobs = jobs.filter(func(job): return only.has(str(job[0])))
	for job in jobs:
		var node: Node3D = job[1]
		w.add_child(node)
		var b := Items.bounds(node, Transform3D())
		var c := b.get_center()
		var r := b.size.length() * 0.5
		cam.size = r * (1.75 if str(job[0]).begins_with("dish_") else 2.05)
		# flache Dinge (Besteck, Teller) und Gerichte eher von oben, damit man sie erkennt
		var steep: bool = job[0] in ["maxairi", "pirouni", "koutali", "piato", "bol", "tigani", "tapsi"] or str(job[0]).begins_with("dish_")
		var dir := Vector3(0.25, 1.0, 0.45) if steep else Vector3(0, 0.62, 0.78)
		cam.position = c + dir.normalized() * 3.0
		cam.look_at(c)
		cam.current = true
		for i in 4:
			await process_frame
		svp.get_texture().get_image().save_png("res://assets/icons/%s.png" % job[0])
		node.queue_free()
		await process_frame
	print("icons: ", jobs.size())
	quit()
