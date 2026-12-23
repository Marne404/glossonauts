extends RefCounted
## Rundblick durch die vier Räume (aus den Ecken und auf Augenhöhe) und Messung: Zeichenaufrufe und Dreiecke je Blick.
##   ROOMS="living garden" COLS=3 W=640 FPS=2 tools/film.sh haus_raeume

const Rooms := preload("res://scripts/rooms.gd")


func run(f) -> void:
	var only := OS.get_environment("ROOMS").split(" ", false)
	var first := true
	for key in ["living", "bedroom", "bathroom", "garden"]:
		if not only.is_empty() and not only.has(key):
			continue
		var c := Rooms.center(key)
		var half: Vector2 = (Rooms.ROOMS[key]["rect"] as Rect2).size * 0.5
		f.k.player.global_position = c + Vector3(0.9 if key != "garden" else 2.2, 0, half.y - 1.2 if key != "garden" else -3.6)
		await f.wait(0.8)
		var views := []
		for s in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			views.append([c + Vector3(s[0] * (half.x - 0.35), 2.35, s[1] * (half.y - 0.35)), c + Vector3(-s[0] * half.x * 0.35, 0.3, -s[1] * half.y * 0.35), 70.0])
		for a in 4:
			var d := Vector3(sin(a * PI / 2), 0, cos(a * PI / 2))
			views.append([c - d * 0.8 + Vector3(0, 1.6, 0), c + d * 3.0 + Vector3(0, 0.95, 0), 75.0])
		var most := [0, 0]
		for i in views.size():
			f.cam(views[i][0], views[i][1], views[i][2])
			f.mark("%s %d" % [key, i])
			if first:
				first = false
				f.start()
			await f.wait(0.5)
			var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			var pr := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			most = [maxi(most[0], dc), maxi(most[1], pr)]
			print("FILM_MESS %s %d: %d Aufrufe, %d Dreiecke" % [key, i, dc, pr])
		print("FILM_MESS %s MAX: %d Aufrufe, %d Dreiecke, Texturen %.1f MB" % [key, most[0], most[1], Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1e6])
