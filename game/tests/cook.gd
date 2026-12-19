extends RefCounted
## Kocht für die Tests ein Rezept Schritt für Schritt durch (wie ein Spieler, nur ohne Maus):
## nehmen, waschen, schneiden, in Pfanne/Blech oder ins Gefäß, auf den Herd bzw. in den Ofen, anschalten,
## warten, anrichten, umrühren. Ergebnis: Liste dessen, was nicht geklappt hat (leer = alles gut).

const Ing := preload("res://scripts/ingredients.gd")
const World := preload("res://scripts/world.gd")

const AT_TABLE := Vector3(0, 0, 2.2)
const AT_SINK := Vector3(1.1, 0, -2.4)
const AT_STOVE := Vector3(3.0, 0, -2.3)
## freie Stelle auf der Arbeitsplatte (links neben dem Brett) für Pfanne/Blech, solange sie gefüllt werden
const COUNTER_SPOT := Vector3(-0.55, 0.92, -3.3)


static func wait(k: Node, seconds: float) -> void:
	await k.get_tree().create_timer(seconds).timeout


static func act(k: Node, action: String, value: Variant = null, seconds := 0.3) -> void:
	k.request(action, value)
	await wait(k, seconds)


static func find(k: Node, id: String) -> int:
	for uid in k.items:
		if k.items[uid]["id"] == id:
			return uid
	return 0


static func door(k: Node, word: String) -> int:
	for i in k.world.doors.size():
		if k.world.doors[i]["name"] == word:
			return i
	return -1


static func set_door(k: Node, i: int, open: bool) -> void:
	if k.world.doors[i]["is_open"] != open:
		await act(k, "door", i, 0.5)


## Pfanne/Blech in die Hand: aus dem Schrank oder von dort, wo es steht.
static func grab(k: Node, id: String) -> void:
	var uid := find(k, id)
	if uid == 0:
		await act(k, "take", id, 0.2)
	elif k.held_by(k.my_id) != uid:
		await act(k, "pick", uid, 0.4)


## Eine Zutat holen, wenn nötig waschen und schneiden, und in `target` ("dish" oder Pfanne/Blech) geben.
static func add(k: Node, id: String, target: String) -> void:
	var rec: Dictionary = k.recipe()
	await act(k, "take", id, 0.15)
	if Ing.wash_needed(rec, id):
		await set_door(k, door(k, "η βρύση"), true)
		await act(k, "wash", null, 1.9)
	if Ing.needs_cut(id):
		await act(k, "cut", null, 1.6)
	var long := 2.4 if Ing.style(id) != "" else 0.9
	if target == "dish":
		await act(k, "bowl", null, long)
	else:
		await act(k, "into", find(k, target), long)


static func play(k: Node, upto := 999) -> Array:
	var bad: Array = []
	var rec: Dictionary = k.recipe()
	var all: Array = rec["steps"]
	for i in mini(all.size(), upto):
		var step: Dictionary = all[i]
		var tool: String = step.get("tool", "")
		match step["do"]:
			"wash", "cut":
				# passiert beim Hineingeben der Zutat (add) – wie im Spiel: eine Zutat nach der anderen
				continue
			"put":
				var target: String = step["to"]
				if target != "dish" and find(k, target) == 0:
					# Blech/Pfanne erst herausholen und auf die Arbeitsplatte stellen
					k.player.position = Vector3(COUNTER_SPOT.x, 0, -2.3)
					await grab(k, target)
					await act(k, "place", [COUNTER_SPOT.x, COUNTER_SPOT.y, COUNTER_SPOT.z], 1.0)
				for id in step["items"]:
					await add(k, id, target)
			"set":
				k.player.position = AT_STOVE
				await grab(k, tool)
				var spot: Vector3 = World.BURNERS[0]
				if step["at"] == "oven":
					await set_door(k, k.world.oven_flap, true)
					spot = World.OVEN_SPOT
				await act(k, "place", [spot.x, spot.y, spot.z], 1.2)
				if step["at"] == "oven":
					await set_door(k, k.world.oven_flap, false)
			"cook":
				await set_door(k, k.world.switches[step["at"]], true)
				await wait(k, float(k.cook_seconds[step["at"]]) + 0.6)
				await set_door(k, k.world.switches[step["at"]], false)
			"serve":
				k.player.position = AT_STOVE
				if World.station_at(k.items[find(k, tool)]["node"].global_position) == "oven":
					await set_door(k, k.world.oven_flap, true)
				await grab(k, tool)
				await set_door(k, k.world.oven_flap, false)
				k.player.position = AT_TABLE
				await act(k, "bowl", null, 1.6)
				await act(k, "place", [0.6, 0.0, 2.6], 0.9)
			"mix":
				await act(k, "take", "koutali", 0.15)
				await act(k, "bowl", null, 2.3)
				await act(k, "place", [-0.6, 0.0, 2.6], 0.9)
		k.player.position = AT_TABLE
		if not k._step_done(i):
			bad.append("Schritt %d (%s) nicht erledigt – zuletzt: %s" % [i + 1, step["text"], k.hud.feedback.text])
	await set_door(k, door(k, "η βρύση"), false)
	return bad
