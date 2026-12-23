extends RefCounted
## Schlafzimmer/Anziehen aus den Augen eines Kindes: zu Ελένη, zum Schrank, Kleidung holen, zurück und übergeben.
## Umgebung: COLOR=kokkina|prasina|kitrina  CAM=player|close|ward|front (feste Kamera auf Figur bzw. Schrank)
## PLAY=wild: wie ein unachtsames Kind (falsche Dinge, doppelt klicken, Schrank zu, Raum verlassen, Auftrag wechseln)

const Rooms := preload("res://scripts/rooms.gd")
const KEY := "bedroom"
const EYE := Vector3(0, 1.6, 0)

var f
var c: Vector3
var _at: Vector3
var _look: Vector3


func _walk(to: Vector3, look: Vector3, seconds: float) -> void:
	var a := _at
	var la := _look
	var t := 0.0
	while t < seconds:
		await f.process_frame
		t += 1.0 / 30.0
		var w := smoothstep(0.0, 1.0, t / seconds)
		f.player(c + a.lerp(to, w), c + la.lerp(look, w))
	_at = to
	_look = look


func run(film) -> void:
	f = film
	c = Rooms.center(KEY)
	var color := OS.get_environment("COLOR") if OS.has_environment("COLOR") else "kokkina"
	var cam := OS.get_environment("CAM") if OS.has_environment("CAM") else "player"
	_at = Vector3(2.3, 0, 1.7)
	_look = Vector3(0.7, 1.0, -0.3)
	f.player(c + _at, c + _look)
	await f.wait(0.6)
	f.h.pick_mission(KEY, 1)
	match cam:
		"close": f.cam(c + Vector3(1.0, 1.35, 0) + Vector3(-0.35, 0, -2.0), c + Vector3(1.0, 0.95, 0), 45.0)
		"front": f.cam(c + Vector3(2.2, 1.3, 1.5), c + Vector3(1.0, 0.95, 0), 48.0)
		"ward": f.cam(c + Vector3(-0.9, 1.45, -1.45), c + Vector3(-1.05, 1.05, -3.6), 52.0)
	f.start()
	if OS.get_environment("PLAY") == "wild":
		await _wild(color)
		return
	f.mark("Wunsch")
	await f.wait(4.5)
	f.mark("zum Schrank")
	await _walk(Vector3(0.6, 0, 1.3), Vector3(-0.9, 1.1, -3.6), 0.7)
	await _walk(Vector3(-0.75, 0, -1.55), Vector3(-1.05, 1.0, -3.6), 1.4)
	await f.use(KEY, "wardrobe", 2.6)
	f.mark("nehmen")
	await f.hold("roucha_" + color)
	await f.wait(0.8)
	f.mark("zurück")
	await _walk(Vector3(-0.35, 0, -1.25), Vector3(1.0, 0.95, 0.0), 1.0)
	await f.wait(0.3)
	f.mark("geben")
	await f.use(KEY, "npc", 0.1)
	await f.wait(8.0)
	if not f.h.finished[KEY]:
		print("FILM_ERROR nicht fertig: ", f.k.hud.feedback.text)


func _wild(color: String) -> void:
	_at = Vector3(-0.2, 0, -1.5)
	_look = Vector3(1.0, 1.0, 0.0)
	f.player(c + _at, c + _look)
	f.mark("falsches Ding")
	await f.hold("maxilari_y")
	await f.use(KEY, "npc", 0.8)
	f.mark("Kleid vor dem Öffnen")
	await f.hold("roucha_" + color)
	await f.use(KEY, "npc", 0.8)
	f.mark("Schrank auf, zu, auf")
	for i in 3:
		await f.use(KEY, "wardrobe", 0.3)
	await f.wait(0.6)
	f.mark("doppelt geben, Schrank zu")
	await f.use(KEY, "npc", 0.05)
	await f.use(KEY, "npc", 0.1)
	await f.use(KEY, "wardrobe", 1.6)
	f.mark("anderer Auftrag")
	f.h.pick_mission(KEY, 2)
	await f.wait(1.5)
	f.mark("wieder anziehen, mitten im Wirbel weg")
	f.h.pick_mission(KEY, 1)
	await f.wait(1.0)
	await f.use(KEY, "wardrobe", 0.8)
	await f.hold("roucha_kitrina")
	await f.wait(0.4)
	await f.use(KEY, "npc", 0.75)
	f.mark("mittendrin von vorn")
	f.h.pick_mission(KEY, 1)
	await f.wait(1.5)
	await f.use(KEY, "wardrobe", 0.8)
	await f.hold("roucha_prasina")
	await f.wait(0.3)
	await f.use(KEY, "npc", 0.3)
	f.mark("Raum verlassen und zurück")
	f.k.player.global_position = Vector3.ZERO
	await f.wait(1.2)
	f.player(c + _at, c + _look)
	await f.wait(3.0)
	f.mark("anderer Auftrag bei offenem Schrank")
	f.h.pick_mission(KEY, 2)
	await f.wait(2.0)
