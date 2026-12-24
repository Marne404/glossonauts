extends RefCounted
## „Ζεσταίνομαι!“ so, wie man es spielt: bei Nikos stehen, zum Fenster gehen, öffnen, sich zu ihm umdrehen.
## CAM=play (Augen des Spielers) | window (nur das Fenster: auf, zu, auf) | nikos (nah bei ihm) | wide (Totale) | garden (von draußen)
## | wild (zu schnell, mehrmals, wieder zu, anderer Auftrag mitten im Luftzug)

const Rooms := preload("res://scripts/rooms.gd")

var f
var c := Vector3.ZERO


## Weich von einem Blick zum nächsten (Raumkoordinaten, Fußpunkt und Blickpunkt)
func go(a: Array, b: Array, s: float) -> void:
	var t := 0.0
	while t < s:
		await f.k.get_tree().process_frame
		t += 1.0 / 30.0
		var w := smoothstep(0.0, 1.0, t / s)
		f.player(c + (a[0] as Vector3).lerp(b[0], w), c + (a[1] as Vector3).lerp(b[1], w))


func run(film) -> void:
	f = film
	c = Rooms.center("living")
	var what := OS.get_environment("CAM") if OS.has_environment("CAM") else "play"
	var i := -1
	for j in Rooms.missions("living").size():
		if Rooms.missions("living")[j]["key"] == "hot":
			i = j
	var near := [Vector3(1.75, 0, 0.35), Vector3(0.35, 1.05, -0.75)]
	var win := [Vector3(-1.5, 0, 1.95), Vector3(-2.0, 1.75, 4.1)]
	var back := [Vector3(-1.2, 0, 2.3), Vector3(0.35, 1.1, -0.75)]
	f.player(c + near[0], c + near[1])
	f.player_view()
	await f.wait(0.5)
	f.h.pick_mission("living", i)
	match what:
		"window":
			f.player(c + win[0], c + win[1])
			await f.wait(0.6)
			f.start()
			for v in 3:
				f.mark(["auf", "zu", "auf"][v])
				await f.wait(0.4)
				await f.use("living", "window", 2.4)
		"garden":
			f.player(c + win[0], c + win[1])
			f.cam(c + Vector3(-0.6, 1.7, 7.4), c + Vector3(-2.0, 1.9, 4.3))
			await f.wait(0.6)
			f.start()
			await f.use("living", "window", 2.5)
			await f.use("living", "window", 1.5)
		"wild":
			f.player(c + win[0], c + win[1])
			f.cam(c + Vector3(3.4, 2.2, -2.9), c + Vector3(-0.9, 1.2, 1.8), 55.0)
			await f.wait(0.6)
			f.start()
			f.mark("dreimal schnell")
			for v in 3:
				await f.use("living", "window", 0.3)
			await f.wait(3.0)
			f.mark("wieder zu")
			await f.use("living", "window", 2.5)
			f.mark("wieder auf")
			await f.use("living", "window", 2.0)
			f.mark("anderer Auftrag")
			f.h.pick_mission("living", 0)
			await f.wait(1.5)
			f.mark("noch einmal heiß")
			f.h.pick_mission("living", i)
			await f.wait(2.0)
			await f.use("living", "window", 0.6)
			f.mark("von vorn beim Einstecken")
			f.h.pick_mission("living", i)
			await f.wait(2.0)
		"nikos", "wide":
			f.player(c + win[0], c + win[1])
			if what == "nikos":
				f.cam(c + Vector3(-0.75, 1.45, 0.75), c + Vector3(0.35, 0.95, -0.75))
			else:
				f.cam(c + Vector3(3.4, 2.2, -2.9), c + Vector3(-0.9, 1.2, 1.8), 55.0)
			await f.wait(0.6)
			f.start()
			f.mark("heiß")
			await f.wait(7.0)
			f.mark("Fenster auf")
			await f.use("living", "window", 9.0)
		_:
			await f.wait(0.6)
			f.start()
			f.mark("bei Nikos")
			await f.wait(4.0)
			f.mark("zum Fenster")
			await go(near, win, 1.6)
			await f.wait(0.3)
			f.mark("öffnen")
			await f.use("living", "window", 1.7)
			f.mark("umdrehen")
			await go(win, back, 0.9)
			await f.wait(5.5)
			f.mark("nah heran")
			await go(back, [Vector3(-0.35, 0, 1.6), back[1]], 1.5)
			await f.wait(2.5)
