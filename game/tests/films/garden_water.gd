extends RefCounted
## Der Auftrag „Blumen gießen“ so, wie ein Kind ihn spielt: zum Hahn gehen, zum Beet, Σοφία zusehen.
## RUNS="near far tap bed npc" tools/film.sh garden_water   (mehrere Durchgänge hintereinander, je etwa 15 s)
##   near/far = Augen des Spielers, dicht dran oder mit Abstand; south = von der anderen Seite des Beets;
##   tap/bed/npc = freie Kamera neben dem Hahn, dem Beet, bei Σοφία

const Rooms := preload("res://scripts/rooms.gd")


func run(f) -> void:
	var runs := OS.get_environment("RUNS") if OS.has_environment("RUNS") else "near"
	f.k.player.global_position = Rooms.center("garden")
	await f.wait(0.6)
	var first := true
	for r in runs.split(" "):
		f.h.pick_mission("garden", 1)
		f.k.player.global_position = Rooms.center("garden") + Vector3(3, 0, 3)
		await f.hold("")
		await f.wait(0.3)
		f.h.pick_mission("garden", 0)
		await f.wait(1.5)
		if first:
			f.start()
		first = false
		await _once(f, r)


func _once(f, r: String) -> void:
	var c := Rooms.center("garden")
	var far := r == "far"
	var south := r == "south"
	var bed: Vector3 = c + (Vector3(-4.7, 0, 1.75) if south else (Vector3(-4.6, 0, -2.3) if far else Vector3(-4.6, 0, -1.15)))
	f.player(bed, c + Vector3(-4.25, 0.25, 0.3))
	_view(f, r, ["bed", "npc"], c + Vector3(-2.7, 0.95, -0.9), c + Vector3(-4.2, 0.4, 0.3))
	f.mark(r + " welk")
	await f.wait(0.8)
	f.player(c + (Vector3(-5.0, 0, -2.7) if far else Vector3(-5.3, 0, -4.05)), c + Vector3(-5.5, 0.6 if far else 0.95, -5.0))
	_view(f, r, ["tap"], c + Vector3(-4.3, 1.5, -4.1), c + Vector3(-5.5, 0.95, -4.75))
	f.mark(r + " nehmen")
	await f.hold("potistiri")
	await f.wait(0.8)
	f.mark(r + " fuellen")
	await f.use("garden", "hose")
	await f.wait(1.9)
	f.player(bed, c + Vector3(-4.25, 0.3, 0.3))
	_view(f, r, ["bed", "npc"], c + Vector3(-2.6, 1.1, -1.1), c + Vector3(-4.35, 0.45, 0.1))
	f.mark(r + " giessen")
	await f.wait(1.3)
	await f.use("garden", "flowers")
	await f.wait(2.4)
	f.mark(r + " fertig")
	f.player(bed, c + Vector3(-3.95, 0.7, 0.9))
	_view(f, r, ["npc"], c + Vector3(-3.0, 0.95, -0.35), c + Vector3(-3.9, 0.75, 0.75))
	await f.wait(6.5)


func _view(f, r: String, which: Array, at: Vector3, look: Vector3) -> void:
	if which.has(r):
		f.cam(at, look, 50.0)
	else:
		f.player_view()
