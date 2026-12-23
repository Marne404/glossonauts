extends "res://scripts/missions/mission_fx.gd"
## Blumen gießen: Die Köpfe hängen, Σοφία schaut besorgt. Kanne füllen, gießen (garden_can.gd); wo das Wasser ankommt, richtet sich eine
## Blume nach der anderen auf (flower_bed.gd). Dann kommen zwei Schmetterlinge, und Σοφία riecht an einer Tulpe.

const GardenCan := preload("res://scripts/missions/garden_can.gd")
## An dieser Tulpe riecht sie (Platz „flowers“ in house.gd steht davor)
const SMELL := 5

var can: Node3D
var bed: Node
var _flies: Array = []
var _woken := {}
var _done_t := -1.0
var _smell := 0.0            # 0..1 vorgebeugt
var _cycle := -1.0           # Zeit im Ablauf „freuen, riechen, seufzen“
var _once := {}
var _sad := 1.5


func begin() -> void:
	bed = room._parts["flowers"]
	can = GardenCan.new()
	can.setup(self)
	for i in 2:
		_flies.append(_butterfly([Color(0.36, 0.56, 0.98), Color(1.0, 0.72, 0.2)][i], i))


func act(name: String, seconds: float) -> bool:
	if name.begins_with("water") and name != "water_soil":
		_woken.clear()
		quiet()
	return can.act(name, seconds, "flowers")


func tick(delta: float) -> void:
	if can._bed == "flowers" and can.pouring():
		_wake()
		look_to(can.spot if can.spot != Vector3.ZERO else room.to_global(room.spots["flowers"]))
		face_for({"eyes": "wide", "mouth": "open", "open": 0.45, "brow_r": 0.7}, 0.25)
	elif not house.finished[key] and int(house.state[key]["flowers"]) == 0:
		_worry(delta)
	if house.finished[key]:
		if _done_t < 0.0:
			_done_t = 0.0
		_done_t += delta
		_enjoy(delta)
	for f in _flies:
		_fly(f, delta)


func end() -> void:
	if is_instance_valid(can):
		can.release()
	bed.nod(SMELL, Vector3.ZERO, 0.0)
	scout.bow = Vector3.ZERO
	# mitten im Gießen abgebrochen: was schon wach war, richtet sich wieder nach dem Stand
	if int(house.state[key]["flowers"]) == 0:
		bed.show_all(false)


## Eine Blume nach der anderen, sobald das Wasser bei ihr ist
func _wake() -> void:
	for i in bed.plants.size():
		if not _woken.has(i) and can.reached(bed.foot(i)):
			_woken[i] = true
			bed.perk(i)
			if i % 2 == 0:
				k.sfx.play("plop", bed.foot(i), 0.25, -5.0)


## Vorher: Immer wieder ein trauriger Blick zu den welken Blumen
func _worry(delta: float) -> void:
	_sad -= delta
	if _sad < 0.0 and scout.emote_playing() == "" and not scout.waving:
		look_to(room.to_global(room.spots["flowers"]))
		face_for({"eyes": "dot", "mouth": "frown", "brow_a": -0.8, "brow_r": 0.3}, 0.3)
		if _sad < -2.2:
			_sad = randf_range(3.0, 4.5)


# ---------------------------------------------------------------- Σοφία freut sich

func _enjoy(delta: float) -> void:
	var want := 0.0
	if _cycle < 0.0:
		if settled() and posture() == "stand" and npc["at"] == "flowers":
			_cycle = 0.0
			_once.clear()
	else:
		_cycle += delta
		var c := _cycle
		quiet(c < 9.0)
		if c < 1.9:
			if _first("jubel"):
				scout.play_emote("cheer")
		elif c < 5.2:
			if _first("ruhe"):
				scout.stop_emote()
			want = 1.0 if c < 4.9 else 0.0
			# Nase an die Blüte, aber das Gesicht bleibt zu sehen
			look_to(scout.to_global(Vector3(0, 0.45, -1.3)))
			# tief einatmen, Augen zu, Bäckchen
			face_for({"eyes": "closed", "mouth": "smile", "blush": 0.8, "brow_r": 0.5} if c > 2.5 else {"eyes": "happy", "mouth": "smile"}, 0.3)
			if c > 3.2 and _first("duft"):
				_scent()
			if c > 4.1 and _first("duft2"):
				_scent()
		elif c > 5.5 and _first("aww"):
			scout.play_emote("aww")
		if c > 19.0:
			_cycle = 1.9
			_once = {"jubel": true}
	if npc["at"] != "flowers" or moving() != "":
		want = 0.0
		if _cycle >= 0.0 and moving() != "":
			_cycle = -1.0
	_smell = move_toward(_smell, want, delta * 2.4)
	bed.nod(SMELL, scout.global_position, 0.4 * smoothstep(0.3, 1.0, _smell))


func _first(what: String) -> bool:
	if _once.has(what):
		return false
	_once[what] = true
	return true


## Beide Hände um die Blüte, der Oberkörper beugt sich vor
func hands(_delta: float) -> bool:
	if _smell <= 0.0:
		scout.bow = Vector3.ZERO
		return false
	var w := smoothstep(0.0, 1.0, _smell)
	scout.bow = Vector3(-(0.66 + 0.05 * sin(_cycle * 5.0)) * w, 0, 0)
	var head: Vector3 = bed.head(SMELL)
	var to_me := ((scout.global_position - head) * Vector3(1, 0, 1)).normalized()
	var side := to_me.cross(Vector3.UP)
	for i in 2:
		var p := head + to_me * 0.12 + side * (0.075 if i == 0 else -0.075) - Vector3(0, 0.07, 0)
		scout.hand_goal[i] = {"pos": p, "w": w, "open": true}
	return true


## Ein paar Duftpünktchen steigen von der Blüte auf
func _scent() -> void:
	burst(bed.head(SMELL) + Vector3(0, 0.06, 0), Color(1.0, 0.75, 0.8), {"amount": 5, "life": 1.1, "speed": 0.25, "gravity": 0.15,
		"spread": 40.0, "size": 0.009, "radius": 0.05, "explosive": 0.3})


# ---------------------------------------------------------------- Schmetterlinge

func _butterfly(color: Color, i: int) -> Dictionary:
	var node := Node3D.new()
	node.scale = Vector3.ONE * 1.7
	add_child(node)
	var wings: Array = []
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		node.add_child(pivot)
		var parts := Node3D.new()
		pivot.add_child(parts)
		# vorn der große, hinten der kleine Flügel, je mit hellem Fleck (x = außen, −z = vorn)
		for w in [[Vector3(0.036, 0.003, 0.03), Vector3(0.038, 0, -0.016), 0.5, color], [Vector3(0.026, 0.003, 0.022), Vector3(0.029, 0, 0.022), -0.6, color.darkened(0.15)],
				[Vector3(0.017, 0.0036, 0.013), Vector3(0.044, 0, -0.02), 0.5, color.lightened(0.6)]]:
			var m := Items.mesh(parts, Mesh3.blob(w[0], 2.0, 6, 14), (w[1] as Vector3) * Vector3(side, 1, 1), w[3])
			m.rotation.y = float(w[2]) * side
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wings.append(pivot)
	Items.mesh(node, Mesh3.blob(Vector3(0.006, 0.006, 0.034), 2.0, 6, 10), Vector3.ZERO, Color(0.2, 0.15, 0.17)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	return {"node": node, "wings": wings, "i": i, "p": Vector3.ZERO, "v": Vector3.ZERO, "sit": -1, "for": 0.0, "goal": 0, "yaw": 0.0, "flap": 0.0, "wait": 0.7 + i * 1.3}


func _fly(f: Dictionary, delta: float) -> void:
	var node := f["node"] as Node3D
	if _done_t < 0.0:
		return
	if not node.visible:
		if _done_t < float(f["wait"]):
			return
		node.visible = true
		f["p"] = room.to_global(Vector3(-6.6 if f["i"] == 0 else -1.6, 1.9, 1.5 if f["i"] == 0 else -0.6))
		f["goal"] = 2 if f["i"] == 0 else 6
	var flap: float
	if int(f["sit"]) >= 0:
		# sitzt auf der Blüte und klappt langsam
		f["for"] = float(f["for"]) - delta
		f["p"] = (f["p"] as Vector3).lerp(bed.head(f["sit"]) + Vector3(0, 0.06, 0.02), 1.0 - exp(-9.0 * delta))
		f["flap"] = float(f["flap"]) + delta * 3.2
		flap = 0.75 + 0.45 * sin(float(f["flap"]))
		if float(f["for"]) < 0.0 or _smell > 0.0 and int(f["sit"]) == SMELL:
			f["sit"] = -1
			f["v"] = Vector3(0, 0.9, 0)
			# zu einer anderen Blüte, manchmal erst an Σοφίας Kopf vorbei
			var next: int = randi() % bed.plants.size()
			while next == SMELL or next == int(f["goal"]) or _flies.any(func(o): return o["goal"] == next):
				next = randi() % bed.plants.size()
			f["goal"] = next
			f["for"] = 1.6 if randf() < 0.5 and npc["at"] == "flowers" else 0.0
	else:
		f["for"] = float(f["for"]) - delta
		var to: Vector3 = bed.head(f["goal"]) + Vector3(0, 0.06, 0.02)
		if float(f["for"]) > 0.0:
			to = scout.to_global(Vector3(0.45 * sin(t * 2.2 + f["i"]), 1.55, -0.55))
		var away := to - (f["p"] as Vector3)
		var d := away.length()
		var wob := Vector3(sin(t * 5.1 + f["i"] * 2.0), sin(t * 7.3 + f["i"]) * 0.9 + 0.35, cos(t * 4.3 + f["i"])) * minf(d, 0.5) * 1.5
		var v := away.normalized() * minf(1.15, d * 2.6 + 0.12) + wob
		f["v"] = (f["v"] as Vector3).lerp(v, 1.0 - exp(-4.5 * delta))
		f["p"] = (f["p"] as Vector3) + (f["v"] as Vector3) * delta
		f["flap"] = float(f["flap"]) + delta * 34.0
		flap = 0.25 + 0.95 * sin(float(f["flap"]))
		var flat := (f["v"] as Vector3) * Vector3(1, 0, 1)
		if flat.length() > 0.08:
			f["yaw"] = lerp_angle(f["yaw"], atan2(-flat.x, -flat.z), 1.0 - exp(-7.0 * delta))
		if d < 0.05 and float(f["for"]) <= 0.0:
			f["sit"] = f["goal"]
			f["for"] = randf_range(2.5, 4.5)
			bed.nudge(f["goal"], -0.5)
	node.global_position = f["p"]
	node.rotation = Vector3(0.25, f["yaw"], 0)
	for s in 2:
		(f["wings"][s] as Node3D).rotation.z = flap * (-1.0 if s == 0 else 1.0)
