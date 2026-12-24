extends RefCounted
## Ganze Rezepte von Anfang bis Ende aus den Augen des Spielers, um die Übergänge zwischen den Handgriffen anzusehen.
## PART="salad toast pizza fruit fries tzatziki" (Auswahl), ORDER="tyri,salami,…" (Reihenfolge beim Hineingeben).
## Geholt, gewaschen und geschnitten wird nur, wenn WASH=1; sonst ist alles gleich fertig in der Hand.

const AT_TABLE := Vector3(0, 0, 1.3)
const SPOT := Vector3(-0.55, 0.92, -3.3)
var f
var k
var Ing
var World


func act(action: String, value: Variant, note: String, seconds: float) -> void:
	f.mark(note)
	k.request(action, value)
	await f.wait(seconds)


func find(id: String) -> int:
	for uid in k.items:
		if k.items[uid]["id"] == id:
			return uid
	return 0


func look(at: Vector3, z := 0.95) -> void:
	f.player(Vector3(at.x, 0, at.z + z), at)


func door(word: String, open: bool) -> void:
	var i: int = k.world.doors.find_custom(func(d): return d["name"] == word)
	if k.world.doors[i]["is_open"] != open:
		k.request("door", i)


func turn(i: int, open: bool) -> void:
	if k.world.doors[i]["is_open"] != open:
		k.request("door", i)


func run(film) -> void:
	f = film
	k = f.k
	Ing = f.Ing
	World = f.World
	f.player_view()
	var parts := OS.get_environment("PART").split(" ", false)
	if parts.is_empty():
		parts = PackedStringArray(["salad", "toast", "pizza", "fruit", "fries", "tzatziki"])
	f.start()
	for part in parts:
		k.reset()
		k._set_recipe(Ing.RECIPES.find_custom(func(r): return r["key"] == part))
		await cook()


func cook() -> void:
	var rec: Dictionary = k.recipe()
	var all: Array = rec["steps"]
	for i in all.size():
		var step: Dictionary = all[i]
		var tool: String = step.get("tool", "")
		var vessel := 0
		match str(step["do"]):
			"put":
				var to: String = step["to"]
				if to != "dish":
					vessel = find(to)
					if not vessel:
						look(SPOT)
						await act("take", to, "holen", 0.5)
						await act("place", [SPOT.x, SPOT.y, SPOT.z], "abstellen", 0.8)
						vessel = find(to)
					look(k.items[vessel]["node"].global_position)
				else:
					f.player(AT_TABLE, World.BOWL_POS)
				var list: Array = step["items"]
				if OS.has_environment("ORDER"):
					list = Array(OS.get_environment("ORDER").split(",")).filter(func(id): return step["items"].has(id))
				for id in list:
					k.request("take", id)
					var uid: int = k.held_by(1)
					k.items[uid]["washed"] = true
					if Ing.needs_cut(id):
						k._set_cut(k.items[uid], true)
					await f.wait(0.4)
					await act("into" if vessel else "bowl", vessel if vessel else null, id, 1.6 if Ing.style(id) == "" else 2.6)
					if not (k.items[vessel]["in"] if vessel else k.done).has(id):
						print("FILM_ERROR fehlt: ", id, " – ", k.hud.feedback.text)
			"set":
				var spot: Vector3 = World.BURNERS[0] if step["at"] == "hob" else World.OVEN_SPOT
				if step["at"] == "oven":
					turn(k.world.oven_flap, true)
				look(spot if step["at"] == "hob" else spot + Vector3(0, 0.3, 0), 0.95 if step["at"] == "hob" else 1.4)
				await act("pick" if find(tool) else "take", find(tool) if find(tool) else tool, "nehmen", 0.7)
				await act("place", [spot.x, spot.y, spot.z], "hinstellen", 1.2)
				if step["at"] == "oven":
					turn(k.world.oven_flap, false)
					await f.wait(0.6)
			"cook":
				f.mark("garen")
				turn(k.world.switches[step["at"]], true)
				await f.wait(float(k.cook_seconds[step["at"]]) + 1.2)
				turn(k.world.switches[step["at"]], false)
			"serve":
				if step["tool"] == "tapsi":
					turn(k.world.oven_flap, true)
					await f.wait(0.7)
				await act("pick", find(tool), "nehmen", 0.8)
				f.player(AT_TABLE, World.BOWL_POS)
				await act("bowl", null, "anrichten", 2.6)
				await act("place", [0.6, 0.8, 0.9], "weg", 0.4)
			"mix":
				f.player(AT_TABLE, World.BOWL_POS)
				await act("take", "koutali", "Loeffel", 0.4)
				await act("bowl", null, "ruehren", 2.6)
				await act("place", [0.5, 0.8, 0.9], "weg", 0.6)
			"wash", "cut":
				continue
		if not k._step_done(i):
			print("FILM_ERROR Schritt nicht fertig: ", step["text"], " – ", k.hud.feedback.text)
	f.mark("fertig")
	f.player(AT_TABLE, World.BOWL_POS)
	await f.wait(1.5)
