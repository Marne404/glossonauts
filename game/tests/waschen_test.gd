extends SceneTree
## Waschen, wie es ein unvorsichtiges Kind tut: alle Dinge, doppelt klicken, weglaufen, Hahn zu, mitten drin von vorn,
## Rezept wechseln, Mitspielerin geht, zwei zugleich, als Gast. Aufruf: tools/test.sh waschen_test

const Ing := preload("res://scripts/ingredients.gd")
const World := preload("res://scripts/world.gd")
const AT := Vector3(1.1, 0, -2.6)

var k: Node3D
var failed := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func wait(s: float) -> void:
	await create_timer(s).timeout


func take(who: int, id: String) -> int:
	var old: int = k.held_by(who)
	if old:
		k._remove_item(old)
	k.perform(who, "take", id)
	return k.held_by(who)


func clean() -> bool:
	return k.wash_fx.jobs.is_empty() and k.wash_fx._strands.all(func(s): return not s["node"].visible)


func _init() -> void:
	await process_frame
	k = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	await wait(0.4)
	k._start_playing()
	var me: int = k.my_id
	var tap: int = k.world.doors.find_custom(func(d): return d["name"] == "η βρύση")
	k.player.position = AT
	k.perform(me, "door", tap)
	await wait(0.6)

	for id in Ing.WASHABLE:
		var uid := take(me, id)
		await wait(0.1)
		k.perform(me, "wash", null)
		await wait(0.9)
		var it: Dictionary = k.items[uid]
		var at: Vector3 = it["node"].global_position
		check("%s: unter dem Strahl, noch nicht fertig" % id, it["busy"] and not it["washed"] and k.world.stream_stop > World.COUNTER_Y
			and Vector2(at.x - World.SPOUT_POS.x, at.z - World.SPOUT_POS.z).length() < 0.16 and at.y > World.COUNTER_Y - World.SINK_DEPTH)
		await wait(1.0)
		check("%s: gewaschen, wieder in der Hand, glänzt nass" % id, it["washed"] and not it["busy"] and it["holder"] == me and it["wet"] > 0.8
			and not it.has("below") and k.wash_fx.jobs.is_empty())

	var uid := take(me, "ntomata")
	k.perform(me, "wash", null)
	await wait(0.4)
	k.perform(me, "wash", null)
	k.perform(me, "cut", null)
	k.perform(me, "place", [0.7, 0.9, -3.3])
	k.perform(me, "throw", [0.0, 0.2, -1.0])
	k.perform(me, "bowl", null)
	await wait(1.6)
	check("mittendrin geklickt, geschnitten, abgelegt, geworfen: bleibt beim Waschen", k.held_by(me) == uid and k.items[uid]["washed"] and not k.items[uid]["busy"])
	k.perform(me, "throw", [0.0, 0.2, -1.0])
	await wait(1.5)
	check("danach lässt es sich werfen", k.held_by(me) == 0)

	uid = take(me, "milo")
	k.perform(me, "wash", null)
	await wait(0.5)
	k.player.position = Vector3(0, 0, 1.0)
	await wait(0.1)
	check("weggelaufen: es kommt gleich mit", k.held_by(me) == uid and not k.items[uid]["busy"] and k.items[uid]["washed"])
	await wait(0.6)
	check("und ist beim Spieler", k.items[uid]["node"].global_position.distance_to(k.player.camera.global_position) < 1.2)
	k.player.position = AT

	uid = take(me, "ntomata")
	k.perform(me, "wash", null)
	await wait(0.6)
	k.perform(me, "door", tap)
	await wait(1.5)
	check("Hahn mittendrin zu: fertig, kein Wasser bleibt", not k.items[uid]["busy"] and clean() and not k.world.tap._jet.visible)
	k.perform(me, "door", tap)
	await wait(0.5)

	take(me, "ntomata")
	k.perform(me, "wash", null)
	await wait(0.6)
	k.perform(me, "recipe", 3)
	await wait(1.6)
	check("Rezept gewechselt", k.items[k.held_by(me)]["washed"] and clean())
	take(me, "ntomata")
	k.perform(me, "wash", null)
	await wait(0.6)
	k.reset()
	await wait(0.8)
	check("von vorn mittendrin: alles weg", k.items.is_empty() and clean() and not k.wash_fx._dripper.emitting)
	k.perform(me, "door", tap)
	await wait(0.6)

	k._peer(7)
	k.peers[7]["pos"] = AT + Vector3(0.4, 0, 0)
	var mine := take(me, "kerasi")
	var hers := take(7, "karpouzi")
	await wait(0.2)
	k.perform(me, "wash", null)
	k.perform(7, "wash", null)
	await wait(0.8)
	check("zwei zugleich: nebeneinander", k.items[mine]["node"].global_position.distance_to(k.items[hers]["node"].global_position) > 0.05)
	k._drop_items_of(7)
	k._remove_peer(7)
	await wait(1.6)
	check("sie ist gegangen: ihr Ding bleibt liegen, meins ist fertig", k.items[hers]["holder"] == 0 and not k.items[hers]["busy"]
		and k.items[mine]["washed"] and k.items[hers]["node"].global_position.y < 1.1 and clean())

	# Schneiden: der nasse Glanz geht mit den Scheiben und verschwindet
	uid = take(me, "ntomata")
	k.perform(me, "wash", null)
	await wait(2.0)
	k.perform(me, "cut", null)
	await wait(2.0)
	check("geschnitten: noch nass", k.items[uid]["cut"] and k.items[uid].has("wet_mat"))
	k.items[uid]["wet"] = 0.02
	await wait(0.5)
	check("getrocknet: Schicht wieder weg", not k.items[uid].has("wet_mat"))

	# Als Gast: Ereignis und Abgleich kommen vom Host
	uid = take(me, "ntomata")
	await wait(0.3)
	k.online_role = "client"
	k._event("wash", World.WASH_POS, "%d|%d" % [me, uid])
	await wait(0.7)
	var snap: Dictionary = k._snapshot()
	for e in snap["i"]:
		if e[0] == uid:
			e[5] = 0.0
	k._apply_snapshot(snap)
	await wait(0.2)
	check("Gast: bewegt es selbst, der Abgleich zerrt nicht", absf(k.items[uid]["node"].global_position.x - World.SPOUT_POS.x) < 0.1 and not k.items[uid]["washed"])
	snap = k._snapshot()
	for e in snap["i"]:
		if e[0] == uid:
			e[4] = false
			e[11] = 1
	k._apply_snapshot(snap)
	await wait(0.4)
	check("Gast: Host sagt fertig", k.items[uid]["washed"] and clean() and k.items[uid]["wet"] > 0.5)
	k._event("wash", World.WASH_POS, "9|99999")
	k._event("wash", World.WASH_POS, "")
	await wait(0.1)
	check("unbekanntes Ding: nichts geschieht", k.wash_fx.jobs.is_empty())
	print("Fehler: ", failed)
	quit(1 if failed else 0)
