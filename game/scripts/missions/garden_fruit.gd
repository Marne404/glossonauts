extends "res://scripts/missions/mission_fx.gd"
## Σοφία will Äpfel: Sie steht am Baum, zeigt auf Korb und Äpfel, verfolgt jeden Apfel bis in den Korb und zählt mit
## (Faust hoch und nicken bei jeder Landung). Am Ende jubelt sie, zählt im Korb noch einmal nach und klatscht.
## Baum, Flug und Korb macht garden_tree.gd.

const SHOULDER := Vector3(0.2, 0.96, -0.02)
const REACH := 0.36
## Nachzählen am Ende: Zeitpunkte nach dem Jubel
const AGAIN := [2.7, 3.45, 4.2]

var tree: Node3D
var taken := false
var _loop := 0.0          # Runde aus Hinschauen und Zeigen
var _count := 0           # so viel hat sie schon gezählt
var _beat := 9.0          # Zeit seit dem letzten Mitzählen
var _done := -1.0         # Zeit seit dem Schluss
var _told := 0
var _clap := false
var _w: Array[float] = [0.0, 0.0]
var _pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _aim := Vector3.ZERO
var _aim_for := 0.0       # so lange zeigt sie noch
var _no := 0.0            # Rütteln ohne Korb: zeigt auf den Korb


func begin() -> void:
	tree = house.tree
	_count = tree.count
	_signs(true)


## Name und Wunsch stehen halb in der Baumkrone: vor den Blättern zeichnen (nur solange man selbst im Garten ist)
func _signs(on: bool) -> void:
	for l: Label3D in [npc["tag"], npc["wish"]]:
		l.no_depth_test = on


func step_done(i: int, _who: int, _item: String) -> void:
	if i == 0:
		taken = true
		_loop = 0.0
		_aim_for = 0.0
		face_for({"eyes": "happy", "mouth": "grin", "blush": 0.4}, 1.4)


func finish() -> void:
	_done = 0.0
	quiet()


## Jemand rüttelt am Baum (garden_tree.gd): ohne Korb zeigt sie, was fehlt
func shaken(why: String) -> void:
	if _done >= 0.0 or not settled():
		return
	if why == "basket":
		_aim = tree.basket_place()
		_aim_for = 1.7
		_no = 1.7
		face_for({"mouth": "o", "brow_r": 0.6}, 0.7)


func tick(delta: float) -> void:
	if (npc["wish"] as Label3D).no_depth_test != (house.here == "garden"):
		_signs(house.here == "garden")
	_beat += delta
	_aim_for -= delta
	_no -= delta
	if tree.count > _count:
		_count = tree.count
		_beat = 0.0
		_aim_for = 0.0
		face_for({"eyes": "star" if _count == 3 else "happy", "mouth": "open", "open": 0.6, "brow_r": 0.7, "blush": 0.5}, 0.75)
	elif tree.count < _count:
		_count = tree.count
	if not settled():
		return
	if _done >= 0.0:
		_after(delta)
		return
	if tree.busy():
		# mit den Augen am Apfel
		_look(tree.target())
		_loop = 0.0
		return
	if _beat < 0.8:
		# nickt beim Zählen zum Korb hin
		look_to(tree.basket_place() + Vector3(0, -0.9 * sin(clampf(_beat / 0.5, 0.0, 1.0) * PI), 0), 0.25)
		return
	if _no > 0.0:
		look_to(_aim, 0.25)
		return
	_loop += delta
	if _loop > 6.5:
		_loop = 0.0
	var want: Vector3 = tree.target() if taken or _loop < 2.4 else tree.basket_place()
	if _loop > 0.5 and _loop < 2.2 or not taken and _loop > 2.7 and _loop < 4.4:
		_look(want)
		_aim = want
		_aim_for = 0.1


## Hinschauen, aber den Kopf nicht verrenken, wenn der Apfel fast über ihr hängt
func _look(p: Vector3) -> void:
	var eye := at_scout(Vector3(0, 1.25, 0))
	var flat := ((p - eye) * Vector3(1, 0, 1)).length()
	look_to(Vector3(p.x, minf(p.y, eye.y + flat * 0.55), p.z), 0.25)


## Der Schluss: jubeln, im Korb nachzählen, klatschen, zufrieden bleiben
func _after(delta: float) -> void:
	var before := _done
	_done += delta
	if before == 0.0:
		scout.play_emote("cheer")
	for i in AGAIN.size():
		if before < float(AGAIN[i]) and _done >= float(AGAIN[i]):
			tree.tell(i)
			_told = i + 1
			_beat = 0.0
			face_for({"eyes": "happy", "mouth": "open", "open": 0.6, "brow_r": 0.6, "blush": 0.5}, 0.45)
	if _done > 2.0 and _done < 5.0:
		look_to(tree.basket_place() + Vector3(0, -0.7 * sin(clampf(_beat / 0.5, 0.0, 1.0) * PI), 0), 0.25)
	if _done > 5.0 and not _clap:
		_clap = true
		scout.play_emote("clap")
	if _done > 7.6:
		quiet(false)
		if fmod(_done, 7.0) < 1.6:
			look_to(tree.basket_place(), 0.25)
	if _done > 2.0:
		face_for({"eyes": "happy", "mouth": "smile", "blush": 0.5}, 0.2)


func hands(delta: float) -> bool:
	if tree == null:
		return false
	var goal: Array[float] = [0.0, 0.0]
	var to: Array[Vector3] = _pos.duplicate()
	if settled() and scout.emote_playing() == "":
		if _beat < 0.95:
			# Zahl für Zahl höher: Faust schnellt vor der Schulter hoch (nicht in die Hutkrempe), federt nach (bei drei beide)
			var n := _told if _done >= 0.0 else _count
			var up := sin(clampf(_beat / 0.32, 0.0, 1.0) * PI) * 0.1
			for i in 2:
				if i == 1 or n == 3:
					goal[i] = 1.0
					to[i] = Vector3((-0.31 if i == 0 else 0.31), 0.93 + 0.045 * n + up, -0.3)
		elif _aim_for > 0.0:
			var p := scout.to_local(_aim)
			var i := 1 if p.x > 0.0 else 0
			var s := Vector3(SHOULDER.x * (-1.0 if i == 0 else 1.0), SHOULDER.y, SHOULDER.z)
			# beim Zeigen leicht nachtippen
			goal[i] = 1.0
			to[i] = s + (p - s).normalized() * (REACH - 0.035 * maxf(sin(t * 9.0), 0.0))
	for i in 2:
		if goal[i] > 0.0:
			_pos[i] = to[i] if _w[i] < 0.02 else _pos[i].lerp(to[i], 1.0 - exp(-20.0 * delta))
		_w[i] = move_toward(_w[i], goal[i], delta * (6.0 if goal[i] > 0.0 else 3.5))
		if _w[i] > 0.0:
			hand(i, at_scout(_pos[i]), smoothstep(0.0, 1.0, _w[i]))
	return true


func end() -> void:
	_signs(false)
	if scout.emote_playing() in ["cheer", "clap"]:
		scout.stop_emote()
