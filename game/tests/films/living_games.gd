extends RefCounted
## „Videospiele“ mit den Blicken, die der Auftragsfilm nicht zeigt: Konsole und Fernseher aus der Nähe, dann eine ganze Runde.
## PART=tv: nur der Bildschirm (zuletzt: Konsole aus, an, Filme), sonst Figur (VIEW=player|close|side); PART=mess, wild: was alles dazwischenkommen kann

var f


func run(film) -> void:
	f = film
	var c: Vector3 = f.Rooms.center("living")
	var part := OS.get_environment("PART")
	var i: int = f.Rooms.missions("living").map(func(m): return m["key"]).find("games")
	f.h.pick_mission("living", i)
	f.player(c + Vector3(-2.3, 0, -1.9), c + Vector3(-2.2, 0.9, -3.6))
	f.player_view()
	await f.wait(1.0)
	if f.view == "close":
		f.cam(c + Vector3(-0.75, 1.45, -2.6), c + Vector3(0.3, 0.95, -0.75), 42.0)
	f.start()
	f.mark("Konsole")
	await f.wait(0.5)
	await f.use("living", "console", 3.0)
	f.mark("Controller nehmen")
	await f.hold("xeiristirio")
	await f.wait(0.7)
	f.player(c + Vector3(-0.9, 0, -2.3), c + Vector3(0.35, 0.95, -0.75))
	await f.wait(2.0)
	if part == "wild":
		await _wild(c)
		return
	f.mark("Sofa")
	await f.use("living", "sofa", 0.0)
	await f.wait(1.0 if f.view != "close" else 1.9)
	if part == "tv":
		f.cam(c + Vector3(-1.3, 1.2, -2.0), f.h.rooms["living"].to_global(f.h.rooms["living"].spots["tv"]))
	elif f.view == "side":
		f.cam(c + Vector3(-3.3, 1.35, 0.9), c + Vector3(-1.3, 0.9, -0.9), 60.0)
	elif f.view == "close":
		f.cam(c + Vector3(-0.85, 1.25, -1.15), c + Vector3(-1.3, 0.95, 0.35), 45.0)
	else:
		f.player(c + Vector3(-0.35, 0, -1.4), c + Vector3(-1.3, 0.85, 0.35))
	if part not in ["mess", "tv"]:
		await f.wait(23.0)
		return
	await f.wait(6.0)
	f.mark("Konsole aus")
	await f.use("living", "console", 2.5)
	f.mark("Konsole an")
	await f.use("living", "console", 4.0)
	f.mark("Fernseher an")
	await f.hold("tilekontrol")
	await f.use("living", "tv", 2.0)
	f.mark("Fernseher aus")
	await f.use("living", "tv", 3.5)
	f.mark("anderer Auftrag")
	f.h.pick_mission("living", i + 1)
	await f.wait(4.0)
	f.mark("wieder dieser")
	f.h.pick_mission("living", i)
	await f.wait(2.0)


## Werfen, falsches Ding, doppelt klicken, mittendrin den Raum verlassen
func _wild(c: Vector3) -> void:
	f.mark("werfen")
	f.req("throw", [0.3, 0.1, 1.0])
	await f.wait(2.0)
	f.mark("aufheben, auf den Tisch legen")
	await _pick()
	f.player(c + Vector3(-0.9, 0, -2.3), c + Vector3(0.35, 0.95, -0.75))
	await f.wait(1.0)
	f.req("place", [c.x - 1.0, 0.47, c.z - 1.4])
	await f.wait(1.5)
	f.mark("Kissen aufs Sofa")
	await f.hold("maxilari")
	await f.use("living", "sofa", 1.5)
	f.mark("Controller, zweimal aufs Sofa")
	await _pick()
	f.player(c + Vector3(-0.9, 0, -2.3), c + Vector3(0.35, 0.95, -0.75))
	await f.wait(0.6)
	f.req("use", "living/sofa")
	f.req("use", "living/sofa")
	await f.wait(0.25)
	f.req("use", "living/sofa")
	await f.wait(1.2)
	f.player(c + Vector3(-0.35, 0, -1.4), c + Vector3(-1.3, 0.85, 0.35))
	await f.wait(6.0)
	f.mark("weg")
	f.player(Vector3.ZERO, Vector3(0, 1, -2))
	await f.wait(1.5)
	f.mark("zurück")
	f.player(c + Vector3(-0.35, 0, -1.4), c + Vector3(-1.3, 0.85, 0.35))
	await f.wait(3.0)
	if not f.h.fx_hides.is_empty():
		print("FILM_ERROR bleibt unsichtbar: ", f.h.fx_hides)


## Den herumliegenden Controller aufheben
func _pick() -> void:
	for uid in f.k.items:
		if f.k.items[uid]["id"] == "xeiristirio":
			f.k.player.global_position = f.k.items[uid]["node"].global_position * Vector3(1, 0, 1) + Vector3(0, 0, -0.9)
			f.req("pick", uid)
			break
	await f.wait(0.5)
	if f.held() != "xeiristirio":
		print("FILM_ERROR nicht aufgehoben: ", f.k.hud.feedback.text)
