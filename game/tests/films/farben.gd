extends RefCounted
## Farben der Figuren nebeneinander: die vier im Haus, zwei eigene Looks in der Küche und dieselben in der Garderobe (je 1 s), danach
## Ελένη in jeder Kleidung neben demselben Kleidungsstück. Aufruf: FPS=1 tools/film.sh farben

const Items := preload("res://scripts/items.gd")
const LOOKS := [{"skin": 10, "outfit": 2, "pants": 1, "hat": 1, "extra": 3, "face": 1}, {"skin": 7, "outfit": 6, "pants": 5, "hat": 6, "extra": 0, "face": 3}]

func run(f) -> void:
	f.start()
	for key in ["living", "bedroom", "bathroom", "garden"]:
		var p: Array = f.h.POSES[key]["stand"]
		var c: Vector3 = f.Rooms.center(key) + p[0]
		var fwd := Vector3(-sin(p[1]), 0, -cos(p[1]))
		f.player(f.Rooms.clamp_to_room(c + fwd * 2.4, key, 0.4), c)
		f.h.npcs[key]["at"] = "stand"
		f.h.npcs[key]["mood"] = ""
		f.h.npcs[key]["motion"].quiet = true
		f.h.npcs[key]["motion"].snap()
		f.cam(c + fwd * 1.9 + Vector3(fwd.z, 0, -fwd.x) * 0.7 + Vector3(0, 1.25, 0), c + Vector3(0, 0.92, 0), 45.0)
		f.mark(key)
		await f.wait(1.0)
	var own: Array = []
	for i in 2:
		var s := Scout.new(LOOKS[i])
		f.k.add_child(s)
		s.position = Vector3(-0.5 + i, 0, 1.9)
		s.rotation.y = PI
		own.append(s)
	f.player(Vector3(3, 0, 3.4), Vector3(0, 1, 0))
	f.cam(Vector3(0.4, 1.35, 3.8), Vector3(0, 0.85, 1.9), 48.0)
	f.mark("eigene Looks, Küche")
	await f.wait(1.0)
	for s in own:
		s.queue_free()
	for i in 2:
		var look: Dictionary = Scout.DEFAULT_LOOK.duplicate()
		look.merge(LOOKS[i], true)
		look["name"] = i
		f.k.wardrobe.open(look)
		f.mark("Garderobe %d" % i)
		await f.wait(1.0)
		f.k.wardrobe.close()
	var n: Dictionary = f.h.npcs["bedroom"]
	var at: Vector3 = f.Rooms.center("bedroom") + f.h.POSES["bedroom"]["stand"][0]
	f.player(at + Vector3(1.4, 0, 1.6), at)
	for v in [1, 2, 3, 4]:
		f.h._dress(v)
		var item := Items.visual(f.Rooms.WEAR[v], false)
		f.k.add_child(item)
		item.global_position = at + Vector3(0.75, 0.75, 0.0)
		f.cam(at + Vector3(1.3, 1.3, 1.9), at + Vector3(0.25, 0.85, 0), 45.0)
		f.mark("Kleidung %d" % v)
		await f.wait(1.0)
		item.queue_free()
