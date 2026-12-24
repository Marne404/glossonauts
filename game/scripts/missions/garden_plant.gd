extends "res://scripts/missions/mission_fx.gd"
## „Θέλω να φυτέψω λουλούδια“: Das Samentütchen kippt über der Erde, Körner rieseln in die Furchen, kleine Erdhäufchen
## schließen sich darüber. Nach dem Gießen wird die Erde dunkel, und im Zeitraffer kommen Keime, Stiele, Blätter und Knospen,
## die eine nach der anderen aufspringen. Die Σοφία geht mit ans Beet, hockt sich hin, staunt und jubelt.
## Alles Bewegte hängt an diesem Node; an den Pflanzen des Raums (_parts) wird nur Größe und Neigung verstellt, end() stellt sie zurück.

const Room := preload("res://scripts/room.gd")

## Höhe der gepflügten Erde an den acht Plätzen (gemessen: mal Furche, mal Kamm); ohne das BloxBits-Modell ist sie glatt
const GROUND := [0.15, 0.168, 0.113, 0.17, 0.172, 0.118, 0.15, 0.177]
const GROUND_FLAT := 0.18
## Säen: Anflug, Abstand von Häufchen zu Häufchen, Fallzeit, Rückflug (s)
const FLY := 0.45
const SOW := 0.15
const FALL := 0.3
const HOME := 0.75
const SEEDS := 4
const POUR_Y := 0.43
## über dem Beet ist die Tüte etwas größer als in der Hand (dort ist sie ganz nah vor den Augen)
const BIG := 1.35
const TIP := 1.95
## Wachsen: Abstand von Blume zu Blume, Aufspringen der Knospe, fertig (s nach Beginn der einzelnen Blume)
const NEXT := 0.23
const POP := 1.55
const GROWN := 2.6
## Tonleiter, wenn die Knospen aufspringen
const SCALE := [1.0, 1.125, 1.25, 1.5, 1.667, 2.0, 2.25, 2.5]
## mittlere Farbe der gepflügten Erde (ihr Bild wird mit der Farbe des Materials malgenommen)
const SOIL_MEAN := Color(0.35, 0.19, 0.1)
const WET := Color(0.5, 0.48, 0.5)   # wie in room._soil_look
const GREEN := Color(0.27, 0.6, 0.12)
## Platz der Σοφία hinter dem Beet, mit dem Gesicht zu den Blumen und zum Haus
## Die Gießkanne beider Beete (gehört zu garden_water.gd); fehlt sie, gilt das einfache Gießen aus house.gd
const CAN := "res://scripts/missions/garden_can.gd"
const PLACE := Vector3(-4.35, 0, 4.22)

## Teile der beiden Blumenmodelle (einmal zerlegt, dann für alle da): Name -> {"stem": Mesh, "leaves": [Mesh], "petals": [...] …}
static var _kits := {}

var grown: Array = []
var sprouts: Array = []
var seeds: Array = []
var spots: Array = []            # Raumpunkte auf der Erde, wo gesät wird
var heaps: Array = []
var heap_mats: Array = []
var can: Node3D
var side := -1.0                 # es geht von links nach rechts, vom Säenden aus: -1 = vom Haus her, 1 = von der Zaunseite
var crumb: Mesh
var pollen: Mesh
var rain: MultiMeshInstance3D    # die fallenden Körner
var drop_from := PackedVector3Array()
var rigs: Array = []             # je Blume die Teile, solange sie wächst
var bag_t := -1.0
var bag_from := Transform3D()
var bag_h := 0.2
var bag_s := 1.0                 # Größe, mit der sie losfliegt (in der Hand ist sie kleiner)
var sown := false                # Schritt „säen“ ist wirklich erledigt
var sow_t := -1.0                # Zeit, seit die Tüte über dem Beet ist
var grow_t := -1.0
var watered := false
var done := {}                   # was schon einmal geklungen oder gestaubt hat
var poses := {}
var arrive_t := -1.0
var fly: Node3D
var wings: Array = []
var fly_t := 0.0
var look_scale := Vector3.ONE


func begin() -> void:
	grown = room._parts["grown"]
	sprouts = room._parts["sprouts"]
	seeds = room._parts["seeds"]
	poses = npc["motion"].poses
	look_scale = (k.source_looks["sporoi"] as Node3D).scale
	for s in seeds:
		(s as Node3D).scale = Vector3.ONE * 0.001
	for i in grown.size():
		var p: Vector3 = (grown[i] as Node3D).position
		spots.append(Vector3(p.x, GROUND[i] if grown.size() == GROUND.size() else GROUND_FLAT, p.z))
		# die Margeriten schauen zum Haus: von dort kommt, wer sät und gießt
		if i % 2 == 0 and cos((grown[i] as Node3D).rotation.y) > 0.0:
			(grown[i] as Node3D).rotation.y += PI
	_build()
	if ResourceLoader.exists(CAN):
		can = load(CAN).new()
		can.setup(self)
	match int(room.shown.get("soil", 0)):
		1:   # mitten im Auftrag dazugekommen
			sow_t = 100.0
			sown = true
		2:
			sow_t = 100.0
			sown = true
			grow_t = 100.0
			watered = true


func step_done(i: int, _who: int, _item: String) -> void:
	match i:
		0:
			_go_to_bed()
		1:
			sown = true
			if bag_t < 0.0 and sow_t < 0.0:
				_start_bag(Transform3D(Basis(), room.to_global(Room.SOIL_AT + Vector3(0.9, 0.9, -0.5))))
		4:
			if grow_t < 0.0:
				grow_t = 0.0
				sow_t = maxf(sow_t, 50.0)
				_stop_bag()
				for f in sprouts + grown:
					(f as Node3D).scale = Vector3.ONE * 0.001
				for j in grown.size():
					_kill("gr%d" % j)
					_kill("sp%d" % j)


func act(what: String, seconds: float) -> bool:
	if what == "water" and sown:
		watered = true
		quiet()
		if can == null:
			room._soil_look("soil_earth", true, 0.9)
	var shown: bool = can.act(what, seconds, "soil") if can != null else false
	if what == "water":
		# es wächst in der Reihenfolge, in der gegossen wird
		for uid in k.items:
			if k.items[uid]["id"] == "potistiri" and k.items[uid]["holder"] != 0:
				side = 1.0 if room.to_local(k._player_pos(k.items[uid]["holder"])).z > Room.SOIL_AT.z else -1.0
	return shown


func finish() -> void:
	quiet()


## Gefeiert wird, wenn alle Blumen offen sind
func party_delay() -> float:
	return 0.0 if _all_open() else 1.0


func end() -> void:
	if is_instance_valid(can):
		can.release()
	npc["motion"].poses = poses
	_stop_bag()
	for i in seeds.size():
		# bleibt der Auftrag nach dem Säen liegen, liegen die Körner dort auf der Erde, wo sie hingefallen sind
		(seeds[i] as Node3D).scale = Vector3.ONE * 0.6
		(seeds[i] as Node3D).position = spots[i % spots.size()] + Vector3(0.05 if i < spots.size() else -0.05, 0.012, 0)
	var v := int(room.shown.get("soil", 0))
	for j in grown.size():
		_kill("gr%d" % j)
		_kill("sp%d" % j)
	for f in grown + sprouts:
		(f as Node3D).visible = v == 2
		(f as Node3D).scale = Vector3.ONE
		(f as Node3D).rotation.x = 0.0
		(f as Node3D).rotation.z = 0.0
	room._soil_look("soil_earth", v == 2, 0.0)


func _kill(tween: String) -> void:
	if room._tw.has(tween) and (room._tw[tween] as Tween).is_valid():
		(room._tw[tween] as Tween).kill()


# ---------------------------------------------------------------- Ablauf

func tick(delta: float) -> void:
	_bag(delta)
	_sow(delta)
	var earth := room._parts["soil_earth"] as BaseMaterial3D
	var tone := SOIL_MEAN if earth.albedo_texture != null else Color.WHITE
	for i in heap_mats.size():
		# jedes Häufchen wird dunkel, wenn das Wasser bei ihm ankommt
		var on: bool = watered and (grow_t >= 0.0 or not is_instance_valid(can) or can.reached(room.to_global(spots[i])))
		var to := earth.albedo_color * tone
		if on:
			to = WET * tone if earth.albedo_texture != null else Room.SOIL.darkened(0.35)
		var m := heap_mats[i] as StandardMaterial3D
		if not m.albedo_color.is_equal_approx(to):
			m.albedo_color = m.albedo_color.lerp(to, 1.0 - exp(-6.0 * delta))
	if grow_t >= 0.0:
		grow_t += delta
		for i in grown.size():
			_grow(i, grow_t - 0.1 - NEXT * _rank(i))
		_butterfly(delta)
	_sofia(delta)


## Alles aufgeblüht?
func _all_open() -> bool:
	return grow_t > 0.1 + NEXT * (grown.size() - 1) + POP + 0.45


# ---------------------------------------------------------------- Säen

func _start_bag(from: Transform3D, size := 1.0) -> void:
	bag_t = 0.0
	bag_s = size
	bag_from = from
	side = 1.0 if room.to_local(from.origin).z > Room.SOIL_AT.z else -1.0
	take_prop("sporoi")
	prop_auto = false
	bag_h = Items.bounds(prop, Transform3D()).size.y
	prop.global_transform = Transform3D(from.basis.orthonormalized().scaled(Vector3.ONE * bag_s), from.origin)
	(k.source_looks["sporoi"] as Node3D).scale = Vector3.ONE * 0.001


func _stop_bag() -> void:
	bag_t = -1.0
	if prop != null:
		drop_prop()
	(k.source_looks["sporoi"] as Node3D).scale = look_scale


## Öffnung der Tüte (Raumkoordinaten) zur Zeit s über dem Beet: von links nach rechts, in leichten Bögen zu jedem Platz
func _mouth(s: float) -> Vector3:
	var n := spots.size()
	var a := clampf(s / SOW, 0.0, float(n - 1))
	var x := lerpf(spots[_rank(0)].x, spots[_rank(n - 1)].x, a / (n - 1))
	return Vector3(x - 0.03 * side, POUR_Y + sin(a * PI) * 0.012, Room.SOIL_AT.z - 0.04 + cos(a * PI) * (0.09 if side < 0.0 else -0.09))


func _bag_pose(s: float) -> Transform3D:
	var shake := sin(s * 27.0) * 0.13 * smoothstep(-0.05, 0.1, s)
	var tip := TIP + shake
	var b := Basis(Vector3.BACK, -tip * side)
	return room.global_transform * Transform3D(b.scaled(Vector3.ONE * BIG), _mouth(s) - b.y * bag_h * BIG * 0.95)


func _bag(delta: float) -> void:
	if bag_t < 0.0:
		if sow_t < 0.0:
			# Die Tüte ist gerade losgeflogen: ab hier fliegt unsere, gleich mit Schwung in die Kippe
			for uid in k.items:
				var it: Dictionary = k.items[uid]
				if it["id"] == "sporoi" and it["busy"] and it["holder"] == 0 and given("sporoi"):
					_start_bag((it["node"] as Node3D).global_transform, (it["visual"] as Node3D).scale.x)
					break
		return
	bag_t += delta
	var pour := SOW * spots.size() + 0.12
	if not sown and bag_t > FLY + 0.6:
		# doch nicht gesät (abgebrochen)
		_stop_bag()
		sow_t = -1.0
		return
	if bag_t < FLY:
		var w := smoothstep(0.0, 1.0, bag_t / FLY)
		var to := _bag_pose(0.0)
		var from_q := bag_from.basis.get_rotation_quaternion()
		# erst aufrecht hinüber, das Kippen kommt am Ende
		var turn := smoothstep(0.45, 1.0, bag_t / FLY)
		prop.global_transform = Transform3D(Basis(from_q.slerp(to.basis.get_rotation_quaternion(), turn)).scaled(Vector3.ONE * lerpf(bag_s, BIG, w)),
			bag_from.origin.lerp(to.origin, w) + Vector3(0, sin(w * PI) * 0.18, 0))
	elif bag_t < FLY + pour:
		if sow_t < 0.0:
			sow_t = 0.0
			k.sfx.play("shake", prop.global_position, 0.05, -5.0)
		prop.global_transform = _bag_pose(bag_t - FLY)
	else:
		# aufrichten und zurück auf den Tisch
		var u := (bag_t - FLY - pour) / HOME
		if u >= 1.0:
			k.sfx.play("put", prop.global_position, 0.06, -6.0)
			_stop_bag()
			return
		var from := _bag_pose(pour)
		var home := k.source_looks["sporoi"] as Node3D
		var w := smoothstep(0.12, 1.0, u)
		prop.global_transform = Transform3D(Basis(from.basis.get_rotation_quaternion().slerp(home.global_basis.get_rotation_quaternion(), smoothstep(0.0, 0.4, u))).scaled(Vector3.ONE * lerpf(BIG, 1.0, w)),
			from.origin.lerp(home.global_position, w) + Vector3(0, sin(w * PI) * 0.7 + smoothstep(0.0, 0.3, u) * 0.12 * (1.0 - w), 0))


## Die wievielte ist Pflanze i? (und umgekehrt)
func _rank(i: int) -> int:
	return i if side > 0.0 else spots.size() - 1 - i


## Wann das j-te Korn für Platz i aus der Tüte fällt
func _release(i: int, j: int) -> float:
	return SOW * _rank(i) + j * SOW * 0.24


func _sow(delta: float) -> void:
	if sow_t < 0.0:
		return
	var before := sow_t
	sow_t += delta
	var n := spots.size()
	if before > SOW * n + FALL + 0.7:
		if rain.visible:
			rain.visible = false
		if grow_t < 0.0:
			for i in n:
				_heap(i, 1.0)
		return
	rain.visible = true
	for i in n:
		for j in SEEDS:
			var at := i * SEEDS + j
			var u := (sow_t - _release(i, j)) / FALL
			var xf := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -1, 0))
			var close := (sow_t - _release(i, SEEDS - 1) - FALL - 0.04) / 0.36
			if u >= 0.0 and close < 0.75:
				if drop_from[at] == Vector3.ZERO:
					drop_from[at] = _mouth(sow_t) + Vector3(0, -0.01, 0.012 * (j - 1))
				var a := at * 2.4
				var to: Vector3 = spots[i] + Vector3(cos(a) * 0.035, 0.008, sin(a) * 0.035)
				var v := minf(u, 1.0)
				var p := drop_from[at].lerp(to, v)
				p.y = lerpf(drop_from[at].y, to.y, v * v)
				# ein kleiner Hüpfer beim Aufkommen
				p.y += maxf(sin(clampf((u - 1.0) / 0.35, 0.0, 1.0) * PI), 0.0) * 0.022
				xf = Transform3D(Basis.from_euler(Vector3(a + minf(u, 1.3) * 7.0, a, 0)), p)
			rain.multimesh.set_instance_transform(at, xf)
		var c := (sow_t - _release(i, SEEDS - 1) - FALL - 0.04) / 0.36
		if c > 0.0:
			_heap(i, minf(c, 1.0))
			if _once("heap%d" % i):
				burst(room.to_global(spots[i] + Vector3(0, 0.02, 0)), Color.WHITE, {"mesh": crumb, "amount": 7, "speed": 0.75, "life": 0.4, "radius": 0.06, "spread": 60.0})
				k.sfx.play("plop", room.to_global(spots[i]), 0.12, -7.0)


## Erdhäufchen i: schiebt sich flach von außen zusammen und wölbt sich über den Körnern (c = 0…1)
func _heap(i: int, c: float) -> void:
	var h := heaps[i] as Node3D
	h.visible = true
	var up := _back(c, 2.4)
	var wide := lerpf(1.35, 1.0, smoothstep(0.0, 1.0, c))
	h.scale = Vector3(wide, maxf(up, 0.02), wide)
	h.position = spots[i] + Vector3(0, -0.012, 0)


# ---------------------------------------------------------------- Wachsen

## Blume i, u Sekunden nachdem sie dran ist: Die Erde hebt sich, Keim, Stiel, Blätter, Knospe – und auf.
func _grow(i: int, u: float) -> void:
	var f := grown[i] as Node3D
	var h := heaps[i] as Node3D
	if u > GROWN:
		if not f.visible or f.scale.x < 0.5 or h.visible:
			f.visible = true
			f.scale = Vector3.ONE
			h.visible = false
			if not sprouts.is_empty():
				(sprouts[i] as Node3D).scale = Vector3.ONE
			(rigs[i]["node"] as Node3D).visible = false
		# leise im Wind
		var s := smoothstep(GROWN, GROWN + 1.5, u)
		f.rotation.z = sin(t * 1.5 + i * 0.7) * 0.035 * s
		f.rotation.x = sin(t * 1.1 + i * 1.3) * 0.02 * s
		return
	if u < 0.0:
		_heap(i, 1.0)
		return
	# Häufchen: hebt sich, reißt auf, sackt weg
	var lift := sin(clampf(u / 0.3, 0.0, 1.0) * PI) * 0.45
	var sink := smoothstep(0.25, 1.3, u)
	h.visible = sink < 1.0
	h.scale = Vector3(1.0 + sink * 0.25, 1.0 + lift - sink * 0.75, 1.0 + sink * 0.25)
	h.position = spots[i] + Vector3(0, -0.012 - sink * 0.06, 0)
	if u > 0.14 and _once("sprout%d" % i):
		burst(room.to_global(spots[i] + Vector3(0, 0.03, 0)), Color.WHITE, {"mesh": crumb, "amount": 8, "speed": 1.1, "life": 0.5, "radius": 0.03, "spread": 50.0})
		k.sfx.play("plop", room.to_global(spots[i]), 0.1, -8.0)
	if not sprouts.is_empty():
		(sprouts[i] as Node3D).scale = Vector3.ONE * maxf(_back((u - 0.1) / 0.45, 1.8), 0.001)
	var rig: Dictionary = rigs[i]
	var node := rig["node"] as Node3D
	node.visible = u > 0.12
	# sucht kreisend das Licht, federt beim Aufspringen nach
	var search := (1.0 - smoothstep(0.7, 1.5, u)) * smoothstep(0.1, 0.5, u) * 0.2
	var kick := exp(-maxf(u - POP, 0.0) * 4.5) * sin(maxf(u - POP, 0.0) * 15.0) * 0.13
	node.rotation = Vector3(sin(u * 7.0 + i) * search + kick, f.rotation.y, cos(u * 7.0 + i) * search)
	# Stiel: kurz ducken vor dem Aufspringen
	var hold := sin(clampf((u - POP + 0.22) / 0.22, 0.0, 1.0) * PI) * 0.07
	var tall := maxf(_back((u - 0.14) / 1.05, 1.1), 0.02) - hold + kick * 0.45
	var thick := lerpf(0.35, 1.0, smoothstep(0.1, 1.2, u))
	if rig["head"] == null:
		# ohne die zerlegbaren Modelle: die ganze Blume streckt sich
		node.visible = false
		f.visible = true
		f.scale = Vector3(thick, tall, thick) * minf(u * 5.0, 1.0)
		if u > POP and _once("open%d" % i):
			_chime(i, f.global_position + Vector3(0, 0.4, 0))
		return
	(rig["stem"] as Node3D).scale = Vector3(thick, thick, tall)
	for j in (rig["leaves"] as Array).size():
		var leaf := rig["leaves"][j] as Node3D
		var o := _back((u - 0.3 - j * 0.13) / 0.6, 1.9)
		leaf.visible = o > 0.01
		# erst eng am Stiel nach oben, dann auseinander
		leaf.scale = Vector3(maxf(o, 0.01), maxf(o, 0.01), maxf(lerpf(1.5, 1.0, clampf(o, 0.0, 1.1)) * minf(o * 2.0, 1.0), 0.01))
	var tip: Vector3 = rig["tip"]
	var head := rig["head"] as Node3D
	head.position = Vector3(tip.x * thick, tip.y * thick, tip.z * tall)
	# Knospe
	var bud := rig["bud"] as Node3D
	var b := _back((u - 0.55) / 0.6, 1.4)
	var burst_w := smoothstep(POP, POP + 0.1, u)
	bud.visible = b > 0.01 and burst_w < 1.0
	if bud.visible:
		var swell := smoothstep(POP - 0.4, POP, u) * 0.28 - hold * 2.2
		bud.scale = Vector3(b + swell, b + swell, b - swell * 0.4 + hold) * (1.0 - burst_w * 0.6)
	var open := u - POP + 0.03
	(rig["bloom"] as Node3D).visible = open > 0.0
	if open > 0.0:
		var big := _back(open / 0.5, 2.6)
		(rig["bloom"] as Node3D).scale = Vector3.ONE * lerpf(0.45, 1.0, big)
		for p in rig["petals"]:
			var o := _back((open - 0.02 - float(p[4])) / 0.6, 2.2)
			var turn := Basis(p[2] as Vector3, float(p[3]) * (1.0 - o))
			(p[0] as Node3D).transform = Transform3D(turn, (p[1] as Vector3) - turn * (p[1] as Vector3))
		if _once("open%d" % i):
			_chime(i, head.global_position)


func _chime(i: int, at: Vector3) -> void:
	burst(at, Color.WHITE, {"mesh": pollen, "amount": 9, "speed": 0.9, "life": 0.75, "gravity": -1.4, "radius": 0.05, "spread": 80.0})
	var sfx: Node = k.sfx
	if not sfx.enabled or not sfx._streams.has("plop"):
		return
	sfx.play("plop", at, 0.0, 5.0)
	# der gerade gestartete Klang, auf die Tonleiter gestimmt
	(sfx._voices[posmod(sfx._next - 1, sfx.VOICES)] as AudioStreamPlayer).pitch_scale = 0.9 * SCALE[_rank(i) % SCALE.size()]


## Rein mit Schwung über das Ziel hinaus: 0 → 1
static func _back(x: float, s := 1.7) -> float:
	var v := clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + v * v * ((s + 1.0) * v + s)


func _once(what: String) -> bool:
	if done.has(what):
		return false
	done[what] = true
	return true


# ---------------------------------------------------------------- Schmetterling

func _butterfly(delta: float) -> void:
	if grow_t > 90.0 or not _all_open():
		return
	fly_t += delta
	fly.visible = true
	# fliegt über den Zaun herein, setzt sich, wechselt alle paar Sekunden die Blume
	var stay := 5.0
	var leg := int(fly_t / stay)
	var u := fmod(fly_t, stay)
	var stops := [5, 1, 3, 7]
	var from: Vector3 = Room.SOIL_AT + Vector3(2.6, 1.9, 2.4) if leg == 0 else _perch(stops[(leg - 1) % 4])
	var to := _perch(stops[leg % 4])
	var trip := 2.2 if leg == 0 else 1.5
	var w := smoothstep(0.0, trip, u)
	var air := sin(w * PI)
	var p := from.lerp(to, w) + Vector3(sin(fly_t * 5.0) * 0.1, 0.22 + sin(fly_t * 9.0) * 0.06, cos(fly_t * 4.0) * 0.1) * air
	var dir := to - from
	fly.position = p
	fly.rotation.y = lerp_angle(fly.rotation.y, atan2(-dir.x, -dir.z) if w < 0.95 else 0.5, 1.0 - exp(-5.0 * delta))
	var flap := 0.35 + sin(fly_t * 34.0) * 0.95 if w < 0.99 else 0.85 + sin(fly_t * 3.2) * 0.5
	(wings[0] as Node3D).rotation.z = -flap
	(wings[1] as Node3D).rotation.z = flap


## Oben auf Tulpe i
func _perch(i: int) -> Vector3:
	var f := grown[i % grown.size()] as Node3D
	return f.position + f.transform.basis * Vector3(0.02, 0.525 if rigs[i % rigs.size()]["head"] != null else 0.6, 0.0)


# ---------------------------------------------------------------- Σοφία

func _go_to_bed() -> void:
	var p := poses.duplicate()
	p["stand"] = [PLACE, 0.0, "stand", {"turns": true}]
	npc["motion"].poses = p


func _crouching() -> bool:
	return grow_t >= 0.15 and grow_t < 90.0 and not _all_open() and posture() == "stand" and settled() and _at_bed()


func _at_bed() -> bool:
	return Vector2(npc["node"].position.x - PLACE.x, npc["node"].position.z - PLACE.z).length() < 0.4


func _sofia(delta: float) -> void:
	if not _at_bed() or not settled():
		return
	if arrive_t < 0.0:
		arrive_t = 0.0
	arrive_t += delta
	if bag_t >= 0.0 and bag_t < FLY + SOW * spots.size() + 0.4:
		look_to(prop.global_position + Vector3(0, -0.15, 0))
		face_for({"eyes": "dot", "mouth": "open", "open": 0.35, "brow_r": 0.6}, 0.2)
	elif not sown and arrive_t < 1.9:
		look_to(room.to_global(Room.SOIL_AT + Vector3(0, 0.2, 0)))
	elif act_name == "water":
		look_to(room.to_global(Room.SOIL_AT + Vector3(0, 0.3, 0)))
		face_for({"eyes": "happy", "mouth": "smile"}, 0.2)
	elif grow_t >= 0.0 and grow_t < 90.0:
		var now := (grow_t - 0.1 - POP * 0.75) / NEXT
		if not _all_open():
			# der Blick wandert mit von Blume zu Blume
			var i := _rank(clampi(int(now), 0, spots.size() - 1))
			look_to(room.to_global(spots[i] + Vector3(0, 0.8, -0.3)))
			face_for({"eyes": "star" if now > 0.8 else "wide", "mouth": "open", "open": 0.4 if now < 0.8 else 0.8, "brow_r": 0.9, "brow_a": 0.0, "blush": 0.5}, 0.2)
		elif _once("cheer"):
			face_for({}, 0.0)
			scout.play_emote("cheer")
		elif fly_t > 2.6 and scout.emote_playing() == "" and fmod(fly_t, 9.0) < 5.5:
			look_to(fly.global_position)


func hands(_delta: float) -> bool:
	if _crouching():
		scout.pose = Scout.Pose.CROUCH
		# Hände an die Wangen
		var w := smoothstep(0.3, 0.8, grow_t)
		for i in 2:
			hand(i, body_point(Vector3(-0.2 + 0.4 * i, 1.1, -0.28), "head"), w, true)
		return true
	if not sown and bag_t < 0.0 and arrive_t > 0.2 and arrive_t < 1.9 and settled() and _at_bed():
		# „Hierher!“ – zeigt auf die Erde
		hand(1, scout.to_global(Vector3(0.14, 0.72 + sin(arrive_t * 8.0) * 0.03, -0.45)), bell(arrive_t - 0.2, 1.7), true)
		return true
	return false


# ---------------------------------------------------------------- Bauen (einmal je Auftrag)

func _build() -> void:
	# Erde: lockere Häufchen in der Farbe des Beets (die Farbe geht beim Gießen mit, siehe tick)
	if not _kits.has("heaps"):
		_kits["heaps"] = [_heap_mesh(1), _heap_mesh(2), _heap_mesh(3)]
	for p in spots:
		var h := Node3D.new()
		h.visible = false
		h.position = p
		h.rotation.y = p.x * 7.0
		add_child(h)
		var mat := Items.mat((room._parts["soil_earth"] as BaseMaterial3D).albedo_color * (SOIL_MEAN if grown.size() == GROUND.size() else Color.WHITE))
		mat.roughness = 0.95
		heap_mats.append(mat)
		_piece(h, _kits["heaps"][heaps.size() % 3], mat).scale = Vector3(1.15, 1.5, 1.15)
		heaps.append(h)
	crumb = Mesh3.blob(Vector3(0.012, 0.009, 0.011), 2.6, 4, 7)
	crumb.surface_set_material(0, Items.mat(Color(0.3, 0.16, 0.09)))
	pollen = Mesh3.blob(Vector3.ONE * 0.009, 2.0, 4, 6)
	pollen.surface_set_material(0, Items.mat(Color(1.0, 0.82, 0.25)))
	# Körner
	rain = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Mesh3.blob(Vector3(0.015, 0.011, 0.022), 2.0, 6, 9)
	mm.instance_count = spots.size() * SEEDS
	rain.multimesh = mm
	rain.material_override = Items.mat(Color(0.98, 0.8, 0.42))
	rain.visible = false
	rain.custom_aabb = AABB(Room.SOIL_AT + Vector3(-1.5, 0, -1), Vector3(3, 1.5, 2))
	add_child(rain)
	drop_from.resize(mm.instance_count)
	for i in grown.size():
		rigs.append(_rig(i))
	_build_butterfly()


## Erdhäufchen: flache Kuppe mit Beulen, ringsum kleine Brocken
static func _heap_mesh(rseed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = rseed
	var st := SurfaceTool.new()
	st.append_from(Mesh3.blob(Vector3(0.1, 0.05, 0.095), 1.7, 8, 14), 0, Transform3D(Basis(), Vector3(0, 0.012, 0)))
	for i in 15:
		var a := i * 2.4 + rng.randf() * 0.5
		var d := rng.randf_range(0.02, 0.07) if i < 6 else rng.randf_range(0.075, 0.115)
		var size := rng.randf_range(0.032, 0.046) if i < 6 else rng.randf_range(0.012, 0.024)
		var y := 0.036 - d * 0.32 if i < 6 else 0.022
		var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)).scaled(Vector3(1.0, 0.8, 1.0))
		st.append_from(Mesh3.blob(Vector3(size, size * 0.75, size * 0.9), 2.7, 5, 8), 0, Transform3D(b, Vector3(cos(a) * d, y, sin(a) * d)))
	return st.commit()


static func _kit(path: String) -> Dictionary:
	if not _kits.has(path):
		_kits[path] = {"parts": Items.parts(path)}
	return _kits[path]


## Mehrere Teile zu einem Mesh
static func _join(parts: Array, which: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	for i in which:
		st.append_from(parts[i]["mesh"], 0, Transform3D())
	return st.commit()


static func _centre(part: Dictionary) -> Vector3:
	return (part["aabb"] as AABB).get_center()


## Die Teile von Blume i an Gelenken: Stiel, Blätter, Blüte mit Blütenblättern, Knospe (Maße des Modells: z ist oben)
func _rig(i: int) -> Dictionary:
	var f := grown[i] as Node3D
	var node := Node3D.new()
	node.position = f.position
	node.rotation.y = f.rotation.y
	node.visible = false
	add_child(node)
	var out := {"node": node, "head": null}
	var tulip := i % 2 == 1
	var path := Items.pick("nature/flower_tulip_red" if tulip else "nature/flower_daisy_a", "")
	if path == "":
		return out
	var kit := _kit(path)
	var parts: Array = kit["parts"]
	if parts.size() != (10 if tulip else 26):
		return out
	if not kit.has("stem"):
		kit["stem"] = _join(parts, [0])
		kit["leaves"] = [_join(parts, [7]), _join(parts, [8]), _join(parts, [9])] if tulip else [_join(parts, [22, 23, 24, 25]), _join(parts, [19, 20, 21])]
		kit["core"] = _join(parts, [1, 2, 3] if tulip else [1, 18])
		var tip := Vector3(0.019, 0.011, 0.318) if tulip else Vector3(0.036, -0.022, 0.215)
		var n := (_centre(parts[1]) - tip).normalized()
		if not tulip:
			# die Margerite schaut schräg: Senkrechte auf den Kranz ihrer Blütenblätter
			n = Vector3.ZERO
			for j in 9:
				n += (_centre(parts[9 + j]) - _centre(parts[18])).cross(_centre(parts[9 + (j + 1) % 9]) - _centre(parts[18]))
			n = (n if n.z > 0.0 else -n).normalized()
		kit["tip"] = tip
		kit["n"] = n
		var petals: Array = []
		for j in ([4, 5, 6] if tulip else range(2, 18)):
			var d := _centre(parts[j]) - (tip + n * 0.03)
			d = (d - n * d.dot(n)).normalized()
			# [Mesh, Gelenk, Achse, Winkel geschlossen, Verzögerung]
			petals.append([parts[j]["mesh"], n * 0.03 + d * (0.03 if tulip else 0.045), d.cross(n).normalized(), 0.3 if tulip else 1.3, (j % 3) * 0.03])
		kit["petals"] = petals
	var mesh_node := f.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mat := mesh_node.get_active_material(0)
	var model := Node3D.new()
	var xf := mesh_node.transform
	var up := mesh_node.get_parent()
	while up != f:
		xf = (up as Node3D).transform * xf
		up = up.get_parent()
	model.transform = xf
	node.add_child(model)
	out["stem"] = _piece(model, kit["stem"], mat)
	out["leaves"] = (kit["leaves"] as Array).map(func(m): return _piece(model, m, mat))
	var tip: Vector3 = kit["tip"]
	var head := Node3D.new()
	head.position = tip
	model.add_child(head)
	out["head"] = head
	out["tip"] = tip
	var bloom := Node3D.new()
	head.add_child(bloom)
	out["bloom"] = bloom
	_piece(bloom, kit["core"], mat).position = -tip
	out["petals"] = []
	for p in kit["petals"]:
		var pivot := Node3D.new()
		bloom.add_child(pivot)
		var m := _piece(pivot, p[0], mat)
		m.position = -tip
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out["petals"].append([pivot, p[1], p[2], p[3], p[4]])
	# Knospe: grüne Hülle, oben schaut schon die Farbe heraus
	if not _kits.has("bud"):
		_kits["bud"] = [Mesh3.blob(Vector3(0.05, 0.05, 0.068), 2.0, 10, 14), Mesh3.blob(Vector3(0.034, 0.034, 0.05), 2.0, 8, 12),
			Items.mat(GREEN), Items.mat(Color(0.9, 0.07, 0.05)), Items.mat(Color(0.97, 0.96, 0.92))]
	var kb: Array = _kits["bud"]
	var bud := Node3D.new()
	head.add_child(bud)
	bud.basis = Basis(Quaternion(Vector3.BACK, (kit["n"] as Vector3).lerp(Vector3.BACK, 0.4).normalized()))
	var turned := Node3D.new()   # die Größe der Knospe wird in bud verstellt, die Neigung bleibt hier
	turned.basis = bud.basis
	bud.basis = Basis()
	bud.add_child(turned)
	_piece(turned, kb[0], kb[2]).position = Vector3(0, 0, 0.05)
	_piece(turned, kb[1], kb[3 if tulip else 4]).position = Vector3(0, 0, 0.088)
	out["bud"] = bud
	return out


func _piece(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	parent.add_child(m)
	return m


func _build_butterfly() -> void:
	fly = Node3D.new()
	fly.visible = false
	fly.scale = Vector3.ONE * 1.5
	add_child(fly)
	Items.mesh(fly, Mesh3.blob(Vector3(0.008, 0.008, 0.034), 2.0, 6, 8), Vector3(0, 0.012, 0), Color(0.2, 0.13, 0.1))
	var big := Mesh3.blob(Vector3(0.042, 0.0025, 0.034), 2.4, 6, 14)
	var small := Mesh3.blob(Vector3(0.03, 0.0025, 0.025), 2.2, 6, 14)
	var dot := Mesh3.blob(Vector3(0.012, 0.0032, 0.011), 2.0, 5, 10)
	for s in [-1.0, 1.0]:
		var w := Node3D.new()
		w.position = Vector3(s * 0.005, 0.014, 0)
		fly.add_child(w)
		Items.mesh(w, big, Vector3(s * 0.043, 0, -0.018), Color(1.0, 0.55, 0.12)).rotation.y = s * 0.45
		Items.mesh(w, small, Vector3(s * 0.032, 0, 0.024), Color(1.0, 0.74, 0.2)).rotation.y = -s * 0.5
		Items.mesh(w, dot, Vector3(s * 0.058, 0, -0.024), Color(1.0, 0.95, 0.85))
		wings.append(w)
	fly.position = Room.SOIL_AT + Vector3(2.6, 1.9, 2.4)
