extends RefCounted
## „Θέλω να φυτέψω λουλούδια“ so, wie man es spielt: hingehen, säen, Kanne holen, füllen, gießen, zusehen.
##   VIEW=player|close|side|front tools/film.sh garden_plant [ordner]     PART=grow: gleich ab dem Gießen,
##   PART=quatsch: falsches Ding, Doppelklick, Auftrag mittendrin gewechselt, weggelaufen

const Rooms := preload("res://scripts/rooms.gd")

var f
var c: Vector3


func run(film) -> void:
	f = film
	c = Rooms.center("garden")
	if OS.get_environment("PART") == "quatsch":
		await _nonsense()
		return
	var fast := OS.get_environment("PART") == "grow"
	f.player(c + Vector3(0.3, 0, 0.6), c + Vector3(0.9, 0.95, -1.3))
	await f.wait(0.6)
	f.h.pick_mission("garden", 1)
	_view("weg")
	if not fast:
		f.start()
	f.mark("0 Wunsch")
	await f.wait(0.3 if fast else 1.6)
	await walk(Vector3(-2.0, 0, -2.9), Vector3(-2.2, 0.8, -4.15), 0.3 if fast else 1.2)
	f.mark("1 Samen nehmen")
	await f.hold("sporoi")
	await f.wait(0.6)
	await walk(Vector3(-4.0, 0, 1.55), Vector3(-4.3, 0.25, 3.2), 0.3 if fast else 2.2)
	_view("beet")
	await f.wait(0.3)
	f.mark("2 Saeen")
	await f.use("garden", "soil")
	await f.wait(3.6)
	_view("weg")
	await walk(Vector3(-4.6, 0, -3.4), Vector3(-4.9, 0.6, -5.0), 0.3 if fast else 1.6)
	f.mark("3 Kanne nehmen")
	await f.hold("potistiri")
	await f.wait(0.8)
	f.mark("4 Fuellen")
	await f.use("garden", "hose")
	await f.wait(1.8)
	await walk(Vector3(-4.0, 0, 1.55), Vector3(-4.3, 0.25, 3.2), 0.3 if fast else 1.7)
	_view("beet")
	if fast:
		f.start()
	f.mark("5 Giessen")
	await f.use("garden", "soil")
	await f.wait(1.9)
	f.mark("fertig %s" % f.h.finished["garden"])
	await f.wait(1.2)
	# einen Schritt zurück und hochsehen
	await walk(Vector3(-3.9, 0, 1.1), Vector3(-4.3, 0.55, 3.5), 0.8)
	await f.wait(5.0)


func _nonsense() -> void:
	f.player(c + Vector3(-4.0, 0, 1.45), c + Vector3(-4.3, 0.4, 3.4))
	await f.wait(0.5)
	f.h.pick_mission("garden", 1)
	f.start()
	f.mark("leere Kanne zuerst")
	await f.hold("potistiri")
	await f.use("garden", "soil", 0.5)
	f.mark("Doppelklick, dann anderer Auftrag")
	await f.hold("sporoi")
	await f.use("garden", "soil", 0.1)
	await f.use("garden", "soil", 1.1)
	f.h.pick_mission("garden", 2)
	await f.wait(0.8)
	f.mark("von vorn, saeen und weglaufen")
	f.h.pick_mission("garden", 1)
	await f.wait(0.3)
	await f.hold("sporoi")
	await f.use("garden", "soil", 0.9)
	var here: Vector3 = f.k.player.global_position
	f.k.player.global_position = Vector3(0, 0, 0)
	await f.wait(0.8)
	f.k.player.global_position = here
	f.mark("wieder da")
	await f.wait(1.0)
	await f.hold("potistiri")
	await f.use("garden", "hose", 1.6)
	f.mark("giessen, mitten im Wachsen wechseln")
	await f.use("garden", "soil", 0.1)
	await f.use("garden", "soil", 3.6)
	f.h.pick_mission("garden", 2)
	await f.wait(0.8)
	f.mark("noch einmal von vorn: Beet leer")
	f.h.pick_mission("garden", 1)
	await f.wait(1.0)


## Kamera: unterwegs immer die Augen des Spielers, am Beet je nach VIEW
func _view(where: String) -> void:
	if where == "weg" or f.view == "player":
		f.player_view()
		return
	var at: Array = {"close": [Vector3(-3.3, 1.0, 2.0), Vector3(-4.35, 0.2, 3.15)], "side": [Vector3(-2.1, 1.1, 2.2), Vector3(-4.3, 0.4, 3.5)],
		"front": [Vector3(-4.3, 1.5, 0.9), Vector3(-4.3, 0.35, 3.4)]}[f.view]
	f.cam(c + at[0], c + at[1])


## Hingehen: Ort und Blick wandern gleichmäßig
func walk(to: Vector3, look: Vector3, seconds: float) -> void:
	var from: Vector3 = f.k.player.global_position
	var yaw: float = f.k.player.rotation.y
	var pitch: float = f.k.player.pitch
	f.player(c + to, c + look)
	var yaw2: float = f.k.player.rotation.y
	var pitch2: float = f.k.player.pitch
	var t := 0.0
	while t < seconds:
		var w := smoothstep(0.0, seconds, t)
		f.k.player.global_position = from.lerp(c + to, w)
		f.k.player.rotation.y = lerp_angle(yaw, yaw2, w)
		f.k.player.pitch = lerpf(pitch, pitch2, w)
		f.k.player.camera.rotation.x = f.k.player.pitch
		await f.process_frame
		t += 1.0 / 30.0
	f.player(c + to, c + look)
