extends RefCounted
## Gartenfenster bei Nacht (Licht aus): zu, auf, wieder hell.
const Rooms := preload("res://scripts/rooms.gd")


func run(f) -> void:
	var c := Rooms.center("living")
	f.player(c + Vector3(-1.2, 0, 1.2), c + Vector3(-2.0, 1.5, 4.1))
	f.player_view()
	await f.wait(0.5)
	f.h._put("living", "light", 0, 0)
	await f.wait(1.5)
	f.start()
	f.mark("dunkel, zu")
	await f.wait(1.0)
	f.mark("auf")
	f.h._put("living", "window", 1, 0)
	await f.wait(2.0)
	f.mark("hell")
	f.h._put("living", "light", 1, 0)
	await f.wait(1.5)
	f.mark("zu")
	f.h._put("living", "window", 0, 0)
	await f.wait(1.5)
