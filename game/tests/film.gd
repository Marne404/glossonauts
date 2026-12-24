extends SceneTree
## Filmt eine Aufgabe unsichtbar und macht daraus einen Bilderbogen (und ein mp4). Aufruf: tools/film.sh (dort steht, wie).
## Aufgabe „raum/auftrag“ (living/movie): spielt den Auftrag wie house_test.gd.
## Sonst tests/films/<name>.gd mit  func run(f) – f = dieses Skript: f.k, f.h, await f.wait(s), f.req("take", "milo"),
##   f.player(ort, blickpunkt), f.cam(ort, blickpunkt), f.player_view(), f.mark("Text"), f.hold(id), f.use(raum, ding)

const Ing := preload("res://scripts/ingredients.gd")
const Rooms := preload("res://scripts/rooms.gd")
const World := preload("res://scripts/world.gd")
const Cook := preload("res://tests/cook.gd")

var k: Node3D
var h: Node3D
var what := ""
var view := "player"
var _cam: Camera3D
var _note: Label
var _frame0 := 0
var _marks := []


func _init() -> void:
	go()


func go() -> void:
	await process_frame
	what = OS.get_environment("FILM")
	view = OS.get_environment("VIEW") if OS.has_environment("VIEW") else "player"
	k = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	h = k.house
	_cam = Camera3D.new()
	_cam.fov = 45.0
	_cam.near = 0.03
	k.add_child(_cam)
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	_note = Label.new()
	_note.add_theme_font_size_override("font_size", 26)
	_note.add_theme_color_override("font_outline_color", Color.BLACK)
	_note.add_theme_constant_override("outline_size", 8)
	_note.position = Vector2(12, 680)
	layer.add_child(_note)
	# MENU=1: wie beim ersten Besuch, mit Startmenü und verschlossenen Türen
	var fresh := OS.get_environment("MENU") == "1"
	if not fresh:
		h.open_all = true
		for key in Rooms.ROOMS:
			h.unlocked[key] = true
	await wait(0.4)
	if not fresh:
		k._start_playing()
		k.player.camera.current = true   # ohne den Kameraflug aus dem Menü
	k.hud.visible = OS.get_environment("HUD") == "1"
	if k.touch:
		k.touch.visible = k.hud.visible
	if what.contains("/"):
		var p := what.split("/")
		var i := -1
		for j in Rooms.missions(p[0]).size():
			if Rooms.missions(p[0])[j]["key"] == p[1]:
				i = j
		await play(p[0], i)
	else:
		await load("res://tests/films/%s.gd" % what).new().run(self)
	print("FILM_START ", _frame0)
	print("FILM_MARKS ", JSON.stringify(_marks))
	quit()


## Ab hier zählt das Bild (vorher: Laden, Hinstellen)
func start() -> void:
	_frame0 = Engine.get_frames_drawn()


func mark(text: String) -> void:
	_note.text = text
	_marks.append([Engine.get_frames_drawn(), text])


func wait(s: float) -> void:
	await create_timer(s).timeout


func req(action: String, value: Variant = null) -> void:
	k.request(action, value)


func held() -> String:
	var uid: int = k.held_by(k.my_id)
	return k.items[uid]["id"] if uid else ""


func hold(id: String) -> void:
	var uid: int = k.held_by(k.my_id)
	if uid and held() != id:
		k._remove_item(uid)
	if id != "" and held() != id:
		req("take", id)
		await wait(0.1)
		if held() != id:
			print("FILM_ERROR nicht in der Hand: ", id, " – ", k.hud.feedback.text)


## Spielfigur hinstellen (ort am Boden) und zu einem Punkt schauen lassen
func player(at: Vector3, look: Vector3) -> void:
	k.player.global_position = Vector3(at.x, at.y, at.z)
	var d: Vector3 = look - (k.player.global_position + Vector3(0, 1.6, 0))
	k.player.rotation.y = atan2(-d.x, -d.z)
	k.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	k.player.camera.rotation.x = k.player.pitch


## Freie Kamera (Weltkoordinaten); player_view() schaltet zurück auf die Augen des Spielers
func cam(at: Vector3, look: Vector3, fov := 45.0) -> void:
	_cam.fov = fov
	_cam.global_position = at
	_cam.look_at(look)
	_cam.current = true


func player_view() -> void:
	k.player.camera.current = true


func use(key: String, thing: String, seconds := 0.1) -> void:
	# zu weit weg zum Anfassen: nur für den Klick näher heran, das Bild bleibt, wie es ist
	var back: Vector3 = k.player.global_position
	var to: Vector3 = h._place_of(key, thing) if h.rooms[key].things.has(thing) or thing == "npc" else back
	if back.distance_to(to) > 4.5:
		k.player.global_position = to.move_toward(back, 3.0)
	req("use", key + "/" + thing)
	k.player.global_position = back
	await wait(seconds)


## Blick auf die Figur: player = Augen des Spielers, close = nah von schräg vorn, side = Seite
func _frame(key: String) -> void:
	var n: Dictionary = h.npcs[key]
	var p: Array = h.POSES[key].get(n["at"], h.POSES[key]["stand"])
	var c := Rooms.center(key)
	var spot: Vector3 = c + p[0]
	var fwd := Vector3(-sin(p[1]), 0, -cos(p[1]))
	var side := Vector3(fwd.z, 0, -fwd.x)
	var low: float = {"stand": 0.95, "sit": 0.55, "lie": 0.3, "bed": 0.3}[p[2]]
	var target := spot + Vector3(0, low, 0)
	var from := spot + fwd * 1.55 + side * 0.9
	if n["at"] in ["sink", "shower"]:
		# vor der Figur ist die Wand: von schräg hinten zusehen
		from = spot + side * (1.25 if n["at"] == "sink" else -0.9) + fwd * (0.1 if n["at"] == "sink" else 1.6)
	if n["at"] == "makebed":
		# über das Bett hinweg, wie jemand, der Decke und Kissen bringt
		from = spot + Vector3(3.2, 0, -2.3)
		target = spot + Vector3(1.0, 0.45, 0.1)
	from = Rooms.clamp_to_room(Vector3(from.x, 0, from.z), key, 0.4)
	if view == "player":
		player(from, target)
		player_view()
	elif view == "side":
		cam(Rooms.clamp_to_room(target + side * 2.2 + Vector3(0, 0.35, 0), key, 0.15), target)
	else:
		cam(Rooms.clamp_to_room(target + fwd * 1.3 + side * 0.7 + Vector3(0, 0.3, 0), key, 0.15), target)


func play(key: String, i: int) -> void:
	var m: Dictionary = Rooms.missions(key)[i]
	k.player.global_position = Rooms.center(key) + Vector3(0.8, 0, 0.8)
	await wait(0.6)
	h.pick_mission(key, i)
	_frame(key)
	start()
	mark("0 Wunsch")
	await wait(2.0)
	for si in m["steps"].size():
		var s: Dictionary = m["steps"][si]
		mark("%d %s %s%s" % [si + 1, s["do"], s.get("thing", ""), s.get("item", "")])
		if h._current_step(key) != si:
			print("FILM_ERROR Schritt ", si, " ist nicht dran, sondern ", h._current_step(key))
		match str(s["do"]):
			"take":
				await hold(Rooms.step_items(s)[0])
			"throw":
				await hold(s["item"])
				req("throw", [0.0, 0.2, -1.0])
			"set":
				if s["thing"] == "tv":
					await hold("tilekontrol")
					await use(key, "tv" if si == 1 else "movie2")
				elif s["thing"] == "apples":
					for n in 3:
						await use(key, "tree", 0.8)
				else:
					for n in 12:
						if not (s["is"] as Array).has(int(h.state[key][s["thing"]])):
							await use(key, s["thing"], 0.35)
			"use":
				var th: String = Rooms.step_things(s)[0]
				if s.has("items"):
					for id in s["items"]:
						await hold(id)
						await use(key, th, 1.4)
				elif Ing.ITEMS.has(th):
					req("take", th)
				else:
					var want := Rooms.step_items(s)
					await hold(want[0] if not want.is_empty() else "")
					await use(key, th)
		await wait(float(s.get("seconds", 0.0)) + (2.4 if s.has("npc") else 1.6))
		if not h.finished[key] and si + 1 < m["steps"].size():
			_frame(key)
	_frame(key)
	mark("fertig")
	if not h.finished[key]:
		print("FILM_ERROR Auftrag nicht fertig: ", k.hud.feedback.text)
	await wait(3.0)
