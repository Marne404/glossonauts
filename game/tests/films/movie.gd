extends RefCounted
## Fernseher und Νίκος bei allen drei Filmen: tools/film.sh movie   PART=tv (Bild aus der Nähe) | film (Film N=1..3: PLAY=2 und Νίκος)
## | schalten (aus, ein, wechseln, ohne Auftrag)

const Rooms := preload("res://scripts/rooms.gd")
var f


func run(film) -> void:
	f = film
	var c := Rooms.center("living")
	var tv: Vector3 = f.h.rooms["living"].to_global(f.h.rooms["living"].spots["tv"])
	var n := OS.get_environment("PLAY") if OS.has_environment("PLAY") else "2"
	f.player(c + Vector3(-1.3, 0, -1.9), tv)
	f.player_view()
	f.h.pick_mission("living", 0)
	await f.wait(1.0)
	match OS.get_environment("PART"):
		"schalten":
			f.h.pick_mission("living", 3)
			await f.hold("tilekontrol")
			await f.wait(0.5)
			f.start()
			for i in 3:
				f.mark("ein")
				await f.use("living", "tv", 1.6)
				f.mark("Film %d" % (i + 1))
				await f.use("living", "movie%d" % (i + 1), 2.0)
				f.mark("aus")
				await f.use("living", "tv", 1.0)
		"film":
			await f.hold("tilekontrol")
			await f.wait(0.4)
			f.start()
			f.mark("ein")
			await f.use("living", "tv", 1.6)
			f.mark("Film " + n)
			await f.use("living", "movie" + n, 0.2)
			var side := OS.get_environment("SIDE") == "1"
			if side:
				f.cam(c + Vector3(-3.4, 1.7, 1.6), c + Vector3(-1.0, 0.95, -1.4), 62.0)
			else:
				f.player(c + Vector3(-0.35, 0, -1.7), c + Vector3(-1.3, 0.95, 0.4))
			await f.wait(14.0)
			f.mark("aus")
			await f.use("living", "tv", 3.2)
			f.mark("wieder ein")
			await f.use("living", "tv", 1.5)
			await f.use("living", "movie" + str(int(n) % 3 + 1), 3.0)
		_:
			await f.hold("tilekontrol")
			await f.wait(0.4)
			f.start()
			f.mark("ein")
			await f.use("living", "tv", 1.8)
			f.mark("Film " + n)
			await f.use("living", "movie" + n, 0.1)
			await f.wait(11.0)
