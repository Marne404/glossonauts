extends RefCounted
## Alle Verstecke des Teddys in den vier Räumen, aus Augenhöhe gesehen (steckt er irgendwo drin? sieht man ihn?).
##   COLS=4 W=480 FPS=1 tools/film.sh haus_teddy

const Rooms := preload("res://scripts/rooms.gd")


func run(f) -> void:
	var first := true
	for key in ["kitchen", "living", "bedroom", "bathroom", "garden"]:
		var c := Rooms.center(key)
		f.k.player.global_position = c + Vector3(0, -3.0, 0)
		f.k.player.set_physics_process(false)
		if f.h.npcs.has(key): (f.h.npcs[key]["node"] as Node3D).scale = Vector3.ONE * 0.001
		if key == "bedroom":
			f.h.state[key]["wardrobe"] = 1
			f.h._show(key, "wardrobe", true)
		await f.wait(0.4)
		for i in Rooms.HIDES[key].size():
			f.h.hide_game = {"room": key, "i": i, "found": {}, "t": 0.0, "hint": false}
			f.h._show_bear()
			var at: Vector3 = Rooms.HIDES[key][i][0]
			var yaw: float = Rooms.HIDES[key][i][1]
			var side := Vector3(sin(yaw + 0.5), 0, cos(yaw + 0.5)) * 1.9
			var from := Rooms.clamp_to_room(c + at + side, key, 0.2)
			f.cam(Vector3(from.x, 1.45, from.z), c + at + Vector3(0, 0.12, 0), 50.0)
			f.mark("%s %d" % [key, i])
			if first:
				first = false
				f.start()
			await f.wait(1.0)
