extends "res://tests/house_test.gd"
## Was darf nach einer Unterbrechung nicht zurückbleiben? Gezielte Fälle: Ding hingelegt statt übergeben, mitten im Handgriff ein
## anderer Auftrag, hinausgehen und wiederkommen, während jemand anderes weitermacht, Klasse weg beim Umrühren.
## Der Zufall sucht daneben in chaos_test.gd weiter.   tools/test.sh spuren_test

const PAL := 50


func _init() -> void:
	k = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	await process_frame
	await process_frame
	h = k.house
	k._start_playing()
	h.open_all = true
	for r in Rooms.ROOMS:
		h.unlocked[r] = true
	await laid_down()
	await rubber_arms()
	await next_mission()
	await long_frames()
	await kitchen()
	await gone_and_back()
	print("RESULT: ", "OK" if failed == 0 else "%d FAIL" % failed)
	quit(1 if failed else 0)


func start(key: String, mission: String) -> Node:
	for i in Rooms.missions(key).size():
		if Rooms.missions(key)[i]["key"] == mission:
			k.request("mission", [key, i])
	k.player.global_position = Rooms.center(key)
	await wait(0.4)
	return h.fx[key]


## Hingelegt ist nicht übergeben
func laid_down() -> void:
	for c in [["bedroom", "sleepy", "pitzames", func(f): return f.outfit.playing], ["bedroom", "dress", "roucha_kitrina", func(f): return f._s >= 0.0],
			["bedroom", "change", "roucha_prasina", func(f): return f._u >= 0.0], ["living", "nap", "maxilari", func(f): return f.phase == "fly"],
			["garden", "plant", "sporoi", func(f): return f.bag_t >= 0.0], ["bathroom", "comb", "xtena", func(f): return f._phase == "fly"],
			["bathroom", "shower", "sapouni", func(f): return f.prop != null]]:
		await hold("")
		var f := await start(c[0], c[1])
		if c[1] in ["dress", "change"]:
			await use(c[0], "wardrobe", 1.5)
		if c[1] == "shower":
			await use(c[0], "shower", 0.5)
		await wait(2.5)
		await hold(c[2])
		await wait(0.6)
		var at: Vector3 = k.player.global_position + Vector3(0.3, 0.02, 0.3)
		k.request("place", [at.x, at.y, at.z])
		var fooled := false
		for n in 40:
			await process_frame
			fooled = fooled or c[3].call(f)
		check("%s/%s: %s hingelegt, niemand hält es für übergeben" % [c[0], c[1], c[2]], not fooled and held() == "")
		await wait(1.5)
		# … und wirklich übergeben: dann geht es gleich los
		for uid in k.items:
			if k.items[uid]["id"] == c[2]:
				k.request("pick", uid)
		await wait(0.6)
		var step: Dictionary = h.current(c[0])["steps"][h._current_step(c[0])]
		await use(c[0], Rooms.step_things(step)[0], 0.0)
		var seen := false
		for n in 20:
			await process_frame
			seen = seen or c[3].call(f)
		check("%s/%s: %s übergeben, die Animation beginnt" % [c[0], c[1], c[2]], seen)
		await wait(4.0)


func rubber_arms() -> void:
	var f := await start("bathroom", "comb")
	var sc: Scout = f.scout
	var rest: Array = sc._arms.map(func(a): return [a[0].position, a[1].position, a[2].position])
	var t := 0.0
	while maxf(f._w[0], f._w[1]) < 0.9 and t < 20.0:
		await process_frame
		t += root.get_process_delta_time()
	await start("bathroom", "teeth")
	check("Kämmen abgebrochen: die Arme sind wieder normal lang", t < 20.0 and range(2).all(func(i): return range(3).all(func(j): return sc._arms[i][j].position.is_equal_approx(rest[i][j]))))


## Ein paar sehr lange Bilder (iPad): keine Feder darf sich aufschaukeln
func long_frames() -> void:
	var f := await start("living", "games")
	f._weight_v = -1.1
	for n in 40:
		f._catch(0.133)
	check("lange Bilder: der Controller federt aus (%.2f)" % f._weight, absf(f._weight) < 0.1)


func next_mission() -> void:
	await hold("")
	var i := Rooms.missions("bathroom").find_custom(func(m): return m["key"] == "hands")
	await start("bathroom", "hands")
	for s in Rooms.missions("bathroom")[i]["steps"]:
		if s.get("act", "") != "":
			await hold(Rooms.step_items(s)[0] if not Rooms.step_items(s).is_empty() else "")
			await use("bathroom", Rooms.step_things(s)[0], 0.7)
			break
		elif s["do"] == "set":
			await use("bathroom", s["thing"], 0.5)
		elif s["do"] == "take":
			await hold(Rooms.step_items(s)[0])
			await wait(0.3)
	check("Hände waschen: der Handgriff läuft", not h._acts.is_empty())
	k.request("mission", ["bathroom", posmod(i + 1, Rooms.missions("bathroom").size())])
	await process_frame
	await process_frame
	check("anderer Auftrag: der alte Handgriff ist zu Ende", h._acts.is_empty())
	await hold("")


func kitchen() -> void:
	k.player.global_position = Vector3(0.6, 0, -2.3)
	k.request("recipe", 0)
	await wait(0.3)
	k.request("take", "milo")
	await wait(0.4)
	k.request("cut")
	await wait(2.0)
	if not k.world.water_running():
		k.request("door", k.world.doors.find_custom(func(d): return d["name"] == "η βρύση"))
	await wait(0.6)
	k.request("wash")
	await wait(0.6)
	var it: Dictionary = k.items[k.held_by(k.my_id)]
	check("schon Geschnittenes lässt sich waschen", it["cut"] and k.wash_fx.jobs.size() == 1 and it.has("wet_mat"))
	await wait(2.5)
	await hold("")
	# --- mit Tasten anvisiert, dann verschwindet das Ding
	k.player.key_mode = true
	await wait(0.3)
	k.player.key_mode = false
	await wait(0.3)
	check("ohne Tasten bleibt kein altes Ziel", k._key_hit.is_empty())
	# --- Umrühren, die Klasse ist weg
	k.request("recipe", 3)
	k.online_role = "client"
	k.my_id = 3
	k.looks[3] = k.my_look
	k.player.global_position = Vector3(0, 0, 1.6)
	k.player.rotation.y = 0.0
	k._create_item(900, "koutali", false)
	k._hold(3, 900)
	for id in k.recipe()["items"]:
		k.done[id] = 3
	k._refresh_bowl()
	k._event("mix", Vector3.ZERO, "3|900")
	await wait(0.8)
	var bent: bool = k.player.lean != Vector3.ZERO
	k._on_net_failed("host left")
	k._start_playing()
	await wait(0.6)
	check("Klasse weg beim Umrühren: der Blick richtet sich wieder auf (%s)" % k.player.lean, bent and k.player.lean.length() < 0.001)
	for r in Rooms.ROOMS:
		h.unlocked[r] = true
	# --- Verbeugung, gleich danach winken
	k.player.nod = 0.0
	k.request("emote", "bow")
	await wait(0.7)
	k.request("emote", "wave")
	await wait(0.7)
	check("Winken nach der Verbeugung: der Blick ist wieder oben (%.2f)" % k.player.nod, absf(k.player.nod) < 0.05)
	await wait(1.5)


# ---------------------------------------------------------------- hinaus und wieder herein, jemand anderes macht weiter

func gone_and_back() -> void:
	k._peer(PAL)
	for c in [["bathroom", "shower", [1.6, 3.4, 5.0, 7.0, 8.5, 10.0]], ["bathroom", "teeth", [2.0, 3.0, 4.5]], ["bathroom", "face", [1.5, 2.5, 3.5]], ["bathroom", "comb", [2.0, 3.0, 4.5]],
			["bedroom", "makebed", [0.5]], ["bedroom", "sleepy", [0.6]], ["living", "cold", [1.0]]]:
		for after: float in c[2]:
			await with_pal(c[0], c[1], after)


func with_pal(key: String, mission: String, leave_at: float) -> void:
	k._remove_item(k.held_by(k.my_id)) if k.held_by(k.my_id) else null
	var f := await start(key, mission)
	var m: Dictionary = h.current(key)
	var t := 0.0
	var next := 0.8
	while not h.finished[key] and t < 40.0:
		await process_frame
		var d := root.get_process_delta_time()
		t += d
		if t > leave_at and h.here == key:
			k.player.global_position = Vector3(0, 0, 2.2)
		if t > next:
			next = t + 0.8
			_pal(key, m)
	k.player.global_position = Vector3(0, 0, 2.2)
	await wait(9.0)
	var what := "%s/%s, hinaus nach %.1f s" % [key, mission, leave_at]
	check(what + ": der andere hat es geschafft", h.finished[key])
	if key == "living":
		check(what + ": kein Windrauschen in der Küche", f._hiss == null or not f._hiss.playing)
	k.player.global_position = Rooms.center(key)
	var replay := false
	for n in 90:
		await process_frame
		match mission:
			"makebed": replay = replay or f._hers_t >= 0.0
			"sleepy": replay = replay or f.outfit.playing
	await wait(3.0)
	match mission:
		"shower":
			check(what + ": kein Schaum, keine Blasen, nichts schwebt", not f._bubbles[0].emitting and not f._bubbles[1].emitting and not f._suds.emitting and not f._blob.visible and f.prop == null)
			check(what + ": die Haare sind trocken", f.hair == null or f.hair._wet_goal < 0.05)
		"teeth":
			check(what + ": kein Schaum am Mund, steht gerade", not f._foam.visible and not f._bubbles.emitting and f.scout.bow.length() < 0.01)
		"face":
			check(what + ": kein Wasser in der Hand", not f._pool.visible)
		"comb":
			check(what + ": gekämmt", f.hair == null or f.hair.locks.all(func(l): return absf(float(l["goal"])) < 0.05))
		"makebed", "sleepy":
			check(what + ": nichts läuft noch einmal ab", not replay)


func _pal(key: String, m: Dictionary) -> void:
	var i: int = h._current_step(key)
	if i < 0 or h._acts.any(func(a): return a["room"] == key):
		return
	var s: Dictionary = m["steps"][i]
	var uid: int = k.held_by(PAL)
	if uid and k.items[uid]["busy"]:
		return
	var got: String = k.items[uid]["id"] if uid else ""
	var want := Rooms.step_items(s)
	if s.has("items"):
		want = want.filter(func(id): return not h.steps[key].has("%d:%s" % [i, id]))
	if not want.is_empty() and not want.has(got):
		if uid:
			k._remove_item(uid)
		k.perform(PAL, "take", want[0])
		return
	var things := Rooms.step_things(s)
	if things.is_empty():
		return
	if Ing.ITEMS.has(things[0]):
		k.perform(PAL, "take", things[0])
		return
	var at: Vector3 = h._place_of(key, things[0])
	k.peers[PAL]["pos"] = Rooms.clamp_to_room(Vector3(at.x, 0, at.z).move_toward(Rooms.center(key), 1.0), key, 0.4)
	k.perform(PAL, "use", key + "/" + things[0])
