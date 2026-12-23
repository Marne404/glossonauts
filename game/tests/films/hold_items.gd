extends RefCounted
## Alle Dinge nacheinander in der eigenen Hand (je 1 s). Aufruf: FPS=1 tools/film.sh hold_items
## ONLY=maxilari,bala nur diese. SPOT=table|sofa|counter|floor: wohin man dabei schaut.

func run(f) -> void:
	var spots := {"table": [Vector3(0, 0, 1.75), Vector3(0, 0.8, 0.5)], "counter": [Vector3(0.3, 0, -2.4), Vector3(0.3, 0.95, -3.3)],
		"far": [Vector3(0, 0, 2.6), Vector3(0, 1.2, -3)], "floor": [Vector3(-1.5, 0, 1.6), Vector3(-1.5, 0, 0.7)]}
	var spot: Array = spots[OS.get_environment("SPOT") if OS.has_environment("SPOT") else "table"]
	f.player(spot[0], spot[1])
	f.player_view()
	var ids: Array = f.Ing.ITEMS.keys()
	if OS.has_environment("ONLY"):
		ids = OS.get_environment("ONLY").split(",")
	await f.wait(0.5)
	f.start()
	for i in ids.size():
		var uid: int = f.k.held_by(f.k.my_id)
		if uid:
			f.k._remove_item(uid)
		f.req("take", ids[i])
		f.mark(ids[i])
		while Engine.get_frames_drawn() - f._frame0 < (i + 1) * 30:
			await f.process_frame
