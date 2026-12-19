extends SceneTree
## Screenshots zum Anschauen (nicht headless starten):
## godot --path . -s res://tests/shots.gd -- /pfad/zum/ordner/

var k
var svp: SubViewport
var out := ""


func look(pos: Vector3, at: Vector3) -> void:
	k.player.position = pos
	var d := at - (pos + Vector3(0, 1.6, 0))
	k.player.rotation.y = atan2(-d.x, -d.z)
	k.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	k.player.camera.rotation.x = k.player.pitch


func snap(name: String, wait := 0.6) -> void:
	await create_timer(wait).timeout
	# „Κάνε κλικ για να παίξεις!“ gehört nicht aufs Bild (im Test ist die Maus nie gefangen)
	k.hud.start_panel.modulate.a = 0.0
	await process_frame
	svp.get_texture().get_image().save_png(out + name + ".png")


const Cook := preload("res://tests/cook.gd")
const World := preload("res://scripts/world.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "user://"
	var only := args[1] if args.size() > 1 else ""
	await process_frame
	# Eigener Viewport mit fester Größe (das Fenster kann vom Fenstermanager anders groß gemacht werden)
	svp = SubViewport.new()
	svp.size = Vector2i(1280, 720)
	# GLOSSO_SHOT_SIZE=960x720: Tablet im Querformat (4:3)
	if OS.has_environment("GLOSSO_SHOT_SIZE"):
		var wh := OS.get_environment("GLOSSO_SHOT_SIZE").split("x")
		svp.size = Vector2i(int(wh[0]), int(wh[1]))
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(svp)
	k = load("res://scenes/kitchen.tscn").instantiate()
	svp.add_child(k)
	await create_timer(0.5).timeout
	k.hud.menu.visible = false
	if only in ["", "hands"]:
		k.hud.visible = false
		look(Vector3(0, 0, 1.7), Vector3(0, 0.8, 0.5))
		await snap("hands_empty")
		look(Vector3(0, 0, 2.2), Vector3(0, 1.3, -1.0))
		await snap("hands_level")
		k.request("take", "ntomata")
		await snap("hands_tomato")
		_drop()
		k.request("take", "ladi")
		await snap("hands_ladi")
		_drop()
		k.request("door", 0)
		look(Vector3(-2.7, 0, -1.6), Vector3(-2.7, 1.0, -3.35))
		await snap("hands_reach", 0.15)
		_drop()
		k.hud.visible = true
	if only in ["", "fridge"]:
		for i in k.world.doors.size():
			k.world.set_door(i, false, true)
		for i in k.world.doors.size():
			if k.world.doors[i]["name"] == "το ψυγείο":
				k.world.set_door(i, true, true)
		look(Vector3(-2.6, 0, -1.6), Vector3(-2.7, 1.0, -3.35))
		await snap("fridge_open")
		var fcam := Camera3D.new()
		k.add_child(fcam)
		k.hud.visible = false
		look(Vector3(0, 0, 3.0), Vector3(0, 3.0, 3.5))
		for v in [["fridge_cam_mid", Vector3(-2.7, 1.05, -1.75), Vector3(-2.7, 0.7, -3.6)],
				["fridge_cam_low", Vector3(-2.75, 0.55, -1.9), Vector3(-2.7, 0.35, -3.6)],
				["fridge_cam_door", Vector3(-2.2, 1.0, -1.9), Vector3(-1.6, 0.55, -2.5)],
				# Türfächer der offenen Tür (Milch, Saft, Eier, Ketchup), von vor dem Kühlschrank zur Seite
				["fridge_cam_bins", Vector3(-2.15, 1.0, -2.05), Vector3(-3.5, 0.7, -2.2)]]:
			fcam.position = v[1]
			fcam.look_at(v[2])
			fcam.fov = 60
			fcam.current = true
			await snap(v[0], 0.4)
		k.player.camera.current = true
		k.hud.visible = true
		for i in k.world.doors.size():
			k.world.set_door(i, false, true)
	if only in ["", "crates"]:
		# Ablegen an den Kisten: im Spalt dazwischen, auf den Rändern, in den Kisten
		var mid: float = (World.FRUIT_CRATE.z + World.VEG_CRATE.z) / 2.0
		var what := OS.get_environment("GLOSSO_CRATE_ITEM") if OS.has_environment("GLOSSO_CRATE_ITEM") else "karpouzi"
		var spots := [Vector3(3.62, 0.79, mid)]
		if OS.has_environment("GLOSSO_CRATE_Z"):
			spots = []
			for z in OS.get_environment("GLOSSO_CRATE_Z").split(","):
				spots.append(Vector3(3.62, 0.79, mid + float(z)))
		for at in spots:
			await put(what, Vector3(2.55, 0, at.z), at)
		for u in k.items:
			if k.items[u]["holder"] == 0:
				print("CRATES %s liegt bei %s" % [k.items[u]["id"], k.items[u]["node"].global_position])
		var ccam := Camera3D.new()
		k.add_child(ccam)
		k.hud.visible = false
		look(Vector3(0, 0, 3.0), Vector3(0, 3.0, 3.5))
		for v in [["crates_front", Vector3(2.5, 1.25, mid), Vector3(3.62, 0.85, mid)],
				["crates_top", Vector3(3.6, 2.2, mid), Vector3(3.62, 0.8, mid)],
				["crates_side", Vector3(2.9, 1.0, mid - 1.5), Vector3(3.62, 0.85, mid)]]:
			ccam.position = v[1]
			ccam.look_at(v[2], Vector3.UP if v[0] != "crates_top" else Vector3(1, 0, 0))
			ccam.fov = 55
			ccam.current = true
			await snap(v[0], 0.4)
		k.player.camera.current = true
		k.hud.visible = true
		_drop()
	if only in ["", "ui"]:
		k.hud.visible = true
		k.hud.menu.visible = true
		look(Vector3(1.8, 0, 2.6), Vector3(-0.6, 1.2, -3.0))
		await snap("ui_menu", 0.6)
		k.hud.menu.visible = false
		look(Vector3(0.5, 0, 2.2), Vector3(-0.5, 1.0, -3.0))
		k.request("take", "ntomata")
		await create_timer(0.3).timeout
		k.hud.say("Παίρνω την ντομάτα.", "η ντομάτα")
		await snap("ui_game", 0.6)
		k.hud.celebrate("Μπράβο! Η πίτσα σου είναι έτοιμη!", "Καλή όρεξη!", "pizza")
		await snap("ui_done", 1.2)
		_drop()
		k.touch.enabled = true
		k.touch.shown = true
		k.request("take", "ladi")
		await snap("ui_touch", 0.8)
		k.touch.shown = false
		_drop()
	if only in ["", "room"]:
		k.hud.visible = only == "room"
		for v in [["room_counter", Vector3(1.5, 0, 2.8), Vector3(-0.8, 1.0, -3.5)],
				["room_left", Vector3(2.5, 0, 1.5), Vector3(-4.0, 1.2, -1.0)],
				["room_right", Vector3(-2.0, 0, 2.0), Vector3(4.0, 1.0, -1.2)],
				["room_back", Vector3(0.5, 0, -2.2), Vector3(-0.5, 1.0, 4.0)]]:
			look(v[1], v[2])
			await snap(v[0], 0.5)
		for i in k.world.doors.size():
			if k.world.doors[i]["name"] == "το ψυγείο":
				k.world.set_door(i, true, true)
		look(Vector3(-1.2, 0, -1.5), Vector3(-3.6, 1.0, -3.2))
		await snap("room_fridge_side", 0.5)
		look(Vector3(0.6, 0, 0.6), Vector3(-3.6, 1.0, -2.6))
		await snap("room_fridge_far", 0.3)
		for i in k.world.doors.size():
			k.world.set_door(i, false, true)
		k.hud.visible = true
	if only in ["", "props"]:
		# Abgelegtes liegt auf den echten Flächen: Stuhl, Kühlschrankfächer, Schublade, Schrank
		for i in k.world.doors.size():
			k.world.set_door(i, true, true)
		await physics_frame
		await put("milo", Vector3(-1.05, 0, -0.9), Vector3(-1.0, 0.33, 0.5))
		await put("ntomata", Vector3(-2.3, 0, -1.9), k.World.FRIDGE_POS + Vector3(0.1, 0.29, 0.2))
		await put("portokali", Vector3(-2.3, 0, -1.9), k.World.FRIDGE_POS + Vector3(0.45, 0.93, -0.3))
		await put("kerasi", Vector3(-2.3, 0, -1.9), k.World.FRIDGE_POS + Vector3(-0.1, 0.55, 0.15))
		await put("fraoula", Vector3(2.2, 0, -2.0), k.world.drawers[3].global_position + Vector3(0.2, -0.08, 0.1))
		await put("milo", Vector3(-2.2, 0, 2.6), Vector3(-3.62, 0.64, 2.85))
		await put("banana", Vector3(-1.38, 0, -2.2), Vector3(-1.38, 1.0, -3.72))
		look(Vector3(-1.2, 0, -1.2), Vector3(-1.0, 0.4, 0.5))
		await snap("props_chair")
		look(Vector3(-2.3, 0, -1.7), Vector3(-2.6, 0.7, -3.35))
		await snap("props_fridge")
		look(Vector3(2.2, 0, -2.0), k.world.drawers[3].global_position + Vector3(0.2, -0.08, 0.1))
		await snap("props_drawer")
		look(Vector3(-2.4, 0, 2.2), Vector3(-3.62, 0.64, 2.95))
		await snap("props_dresser")
		look(Vector3(-1.2, 0, -2.2), Vector3(-1.38, 1.0, -3.72))
		await snap("props_toaster")
		k.reset()
	if only in ["", "dishes"] or only.begins_with("r"):
		var list := range(6) if not only.begins_with("r") else [int(only.substr(1))]
		var cam := Camera3D.new()
		k.add_child(cam)
		k.cook_seconds = {"hob": 1.0, "oven": 1.2}
		for r in list:
			k.reset()
			k.request("recipe", r)
			var bad: Array = await Cook.play(k)
			if not bad.is_empty():
				print("SHOTS Rezept %d: %s" % [r, bad])
			await closeup(cam, "dish%d_done" % r)
			look(Vector3(0.9, 0, 2.3), Vector3(0, 0.9, 0.5))
			await snap("dish%d_card" % r, 0.3)
		k.player.camera.current = true
	if only in ["", "steps"]:
		await steps_shots()
	quit()


## Der neue Ablauf: Schränke, Waschen, Pfanne auf dem Herd, Blech im Ofen, Rezeptkarte.
func steps_shots() -> void:
	var cam := Camera3D.new()
	k.add_child(cam)
	cam.fov = 45
	k.reset()
	k.cook_seconds = {"hob": 4.0, "oven": 4.0}
	k.request("recipe", 4)
	# 1 Karte am Anfang, Blick auf die Theke
	look(Vector3(1.2, 0, -0.6), Vector3(1.4, 0.9, -3.5))
	await snap("steps_card_start", 0.4)
	# 2 Pfanne und Blech in den offenen Unterschränken
	for i in k.world.doors.size():
		if k.world.doors[i]["name"] == "το ντουλάπι" and k.world.doors[i]["nodes"][0]["node"].global_position.y < 1.0:
			k.world.set_door(i, true, true)
	look(Vector3(0.3, 0, -1.3), Vector3(0.0, 0.1, -3.3))
	await snap("steps_cupboard_pan", 0.4)
	look(Vector3(2.0, 0, -1.3), Vector3(2.2, 0.1, -3.3))
	await snap("steps_cupboard_tray", 0.4)
	# 3 Waschen
	var tap := Cook.door(k, "η βρύση")
	k.request("door", tap)
	k.request("take", "patata")
	look(Vector3(1.1, 0, -2.3), Vector3(1.1, 0.95, -3.6))
	await create_timer(0.3).timeout
	k.request("wash")
	await snap("steps_washing", 0.9)
	await create_timer(1.3).timeout
	await snap("steps_washed_in_hand", 0.2)
	k.request("door", tap)
	k.request("cut")
	await create_timer(1.7).timeout
	k.request("place", [0.6, 0.92, -3.3])
	await create_timer(0.9).timeout
	var potato: int = Cook.find(k, "patata")
	# 4 Pfanne aufs Kochfeld, Öl, Kartoffeln, Herd an
	k.player.position = Cook.AT_STOVE
	k.request("take", "tigani")
	look(Cook.AT_STOVE, World.BURNERS[0])
	await snap("steps_pan_in_hand", 0.4)
	k.request("place", [World.BURNERS[0].x, World.BURNERS[0].y, World.BURNERS[0].z])
	await snap("steps_pan_on_hob", 1.2)
	var pan: int = Cook.find(k, "tigani")
	k.request("take", "ladi")
	await create_timer(0.2).timeout
	k.request("into", pan)
	await snap("steps_pan_pour_oil", 1.0)
	await create_timer(1.8).timeout
	k.request("pick", potato)
	await create_timer(0.4).timeout
	k.request("into", pan)
	await create_timer(1.1).timeout
	await pan_close(cam, "steps_pan_raw")
	k.request("door", k.world.switches["hob"])
	look(Cook.AT_STOVE, World.BURNERS[0])
	await snap("steps_pan_cooking", 1.6)
	await pan_close(cam, "steps_pan_cooking_close")
	await create_timer(2.6).timeout
	await snap("steps_pan_ready", 0.3)
	await pan_close(cam, "steps_pan_cooked_close")
	k.request("door", k.world.switches["hob"])
	k.request("pick", pan)
	k.player.position = Cook.AT_TABLE
	look(Vector3(0, 0, 1.6), Vector3(0, 0.8, 0.5))
	await create_timer(0.4).timeout
	k.request("bowl")
	await snap("steps_serving", 0.75)
	await create_timer(1.2).timeout
	await snap("steps_served", 0.3)
	# 5 Pizza: Blech belegen, in den Ofen, backen
	k.reset()
	k.request("recipe", 2)
	k.player.position = Vector3(Cook.COUNTER_SPOT.x, 0, -2.3)
	k.request("take", "tapsi")
	await create_timer(0.3).timeout
	k.request("place", [Cook.COUNTER_SPOT.x, Cook.COUNTER_SPOT.y, Cook.COUNTER_SPOT.z])
	await create_timer(1.0).timeout
	for id in ["zymi", "saltsa", "tyri", "salami", "elies"]:
		await Cook.add(k, id, "tapsi")
	look(Vector3(-0.3, 0, -2.2), Cook.COUNTER_SPOT)
	await snap("steps_tray_topped", 0.4)
	k.hud.visible = false
	look(Vector3(0, 0, 3.0), Vector3(0, 3.0, 3.5))
	cam.position = Cook.COUNTER_SPOT + Vector3(0.25, 0.4, 0.5)
	cam.look_at(Cook.COUNTER_SPOT)
	cam.current = true
	await snap("steps_tray_close", 0.3)
	k.player.camera.current = true
	k.hud.visible = true
	k.player.position = Cook.AT_STOVE
	await Cook.grab(k, "tapsi")
	await Cook.set_door(k, k.world.oven_flap, true)
	look(Vector3(3.0, 0, -1.9), World.OVEN_SPOT)
	await snap("steps_oven_open", 0.5)
	k.request("place", [World.OVEN_SPOT.x, World.OVEN_SPOT.y, World.OVEN_SPOT.z])
	await snap("steps_tray_in_oven", 1.3)
	await Cook.set_door(k, k.world.oven_flap, false)
	k.request("door", k.world.switches["oven"])
	look(Vector3(2.7, 0, -1.7), Vector3(3.32, 0.6, -3.1))
	await snap("steps_oven_baking", 1.5)
	await create_timer(3.2).timeout
	await snap("steps_oven_ready", 0.3)
	k.request("door", k.world.switches["oven"])
	await Cook.set_door(k, k.world.oven_flap, true)
	look(Vector3(3.0, 0, -1.9), World.OVEN_SPOT)
	await snap("steps_oven_baked_open", 0.6)
	# 6 Touch-Ansicht mit Karte (Tzatziki: Umrühren)
	k.reset()
	k.request("recipe", 5)
	k.cook_seconds = {"hob": 1.0, "oven": 1.2}
	await Cook.play(k, 5)
	k.request("take", "koutali")
	look(Vector3(0, 0, 1.6), Vector3(0, 0.8, 0.5))
	k.touch.enabled = true
	k.touch.shown = true
	k.hud.set_touch_mode(true)
	await snap("steps_touch_mix", 0.5)
	k.request("bowl")
	await snap("steps_mixing", 0.9)
	await snap("steps_done", 2.2)
	k.player.camera.current = true


func pan_close(cam: Camera3D, name: String) -> void:
	k.hud.visible = false
	var at: Vector3 = World.BURNERS[0]
	cam.position = at + Vector3(-0.25, 0.42, 0.5)
	cam.look_at(at)
	cam.current = true
	await snap(name, 0.25)
	k.player.camera.current = true
	k.hud.visible = true


## Nah von schräg oben auf das Gefäß schauen, ohne HUD.
func closeup(cam: Camera3D, name: String) -> void:
	k.hud.visible = false
	k.world.dish_label.visible = false
	look(Vector3(0, 0, 3.0), Vector3(0, 3.0, 3.5))
	cam.position = Vector3(0.0, 1.15, 0.85)
	cam.look_at(Vector3(0, 0.79, 0.5))
	cam.fov = 38
	cam.current = true
	await snap(name, 0.3)
	k.player.camera.current = true
	k.hud.visible = true
	k.world.dish_label.visible = true


func put(id: String, from: Vector3, at: Vector3) -> void:
	_drop()
	k.request("take", id)
	look(from, at)
	await physics_frame
	await physics_frame
	var hit: Dictionary = k.player.look_hit()
	if not hit.is_empty():
		k._put_down_at(hit)
	await create_timer(0.6).timeout


func _drop() -> void:
	var uid: int = k.held_by(k.my_id)
	if uid:
		k._remove_item(uid)
