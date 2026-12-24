extends "res://scripts/missions/mission_fx.gd"
## „Θέλω να παίξω μπάλα.“ Sofia hüpft mit offenen Armen auf den Zehen und zeigt auf den Ball; hält ihn jemand, folgt sie ihm mit den
## Augen. Fliegt er in ihre Nähe, springt sie hin und fängt ihn, sonst läuft sie hinterher und hebt ihn auf. Dann wirft sie ihn hoch,
## fängt ihn und wirft ihn zurück. Der Hund freut sich mit. Geht beliebig oft, auch wenn der Auftrag schon geschafft ist.
##
## Der Ball selbst fliegt überall im Spiel gleich (scripts/ball.gd). Hier ist nur, was Sofia damit tut: Solange sie ihn hat, liegt das
## echte Ding schon dort, wo er am Ende hinkommt (unsichtbar, take_prop), und ihr Wurf endet genau an dieser Stelle.

const Ball := preload("res://scripts/ball.gd")
const Rooms := preload("res://scripts/rooms.gd")
const ID := "bala"
## So weit vor ihr liegt der Ball beim Aufheben, und so weit geht sie danach zurück, um ihn zuzuwerfen (m)
const PICK := 0.4
const BACK := 1.3
## Hochwerfen: Dauer, und Zurückwerfen: bis der Ball die Hände verlässt (s)
const UP_FOR := 0.88
const SWING := 0.42

## wait, watch, catch, chase, lift, hold, carry, up, throw, after
var mode := ""
var mt := 0.0
var r := 0.13
var fly: Ball                     # zuletzt gesehener Wurf
var back: Ball                    # ihr eigener Wurf
var ball := Vector3.ZERO          # Mittelpunkt des Balls, wo er zu sehen ist
var turn := Quaternion.IDENTITY   # seine Drehung, solange sie ihn hat
var goal := Vector3.ZERO          # hier liegt er am Ende
var from := Vector3.ZERO
var jump_from := Vector3.ZERO
var jump_to := Vector3.ZERO
var catch_t := 0.0
var step_back := Vector3.INF
var delay := 0.0
var shaped := Transform3D()
var low_put := false
var hop_v := 0.0
var hop := 0.0
var _face := ""
var _beat := -1
var _rest_poses := {}

var dog: Node3D
var dog_rest := Transform3D()
var dog_yaw := 0.0
var dog_fun := 0.0
var dog_t := 0.0
var bark: Label3D
var bark_in := 1.2
var bark_t := 9.0
var tail: Tail


## Der Schwanz wedelt über der laufenden Animation des Hundes.
class Tail extends SkeletonModifier3D:
	var bones: Array[int] = []
	var angle := 0.0

	func _process_modification() -> void:
		var sk := get_skeleton()
		for i in bones.size():
			var b := bones[i]
			var g := sk.get_bone_global_pose(b)
			var up := g.basis.inverse() * Vector3.UP
			sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b) * Quaternion(up.normalized(), angle * (1.0 + 0.4 * i)))


func begin() -> void:
	quiet()
	_rest_poses = npc["motion"].poses
	npc["motion"].poses = {"stand": (_rest_poses["stand"] as Array).duplicate()}
	r = float(Ing.ITEMS[ID]["size"]) * 0.5
	dog = room._parts["dog"]
	dog_rest = dog.transform
	for s in dog.find_children("*", "Skeleton3D", true, false):
		tail = Tail.new()
		for b in ["Tail1", "Tail2", "Tail3"]:
			var i: int = (s as Skeleton3D).find_bone(b)
			if i >= 0:
				tail.bones.append(i)
		s.add_child(tail)
	bark = house.label(self, "Γαβ!", Vector3.ZERO, 0.0032)
	bark.modulate = Color(1.0, 0.93, 0.75)
	bark.visible = false
	_to("wait")


## Gefeiert wird, wenn sie den Ball hat
func party_delay() -> float:
	return 0.0 if mode in ["hold", "carry", "up", "throw", "after"] else 1.0


func end() -> void:
	npc["motion"].poses = _rest_poses
	scout.hop = 0.0
	scout.toes = 0.0
	npc["motion"].haste = 1.0
	if is_instance_valid(dog):
		dog.transform = dog_rest
	if is_instance_valid(tail):
		tail.queue_free()


# ---------------------------------------------------------------- Ablauf

func _to(what: String) -> void:
	mode = what
	mt = 0.0


func _item() -> Dictionary:
	for uid in k.items:
		if k.items[uid]["id"] == ID:
			return k.items[uid]
	return {}


func tick(delta: float) -> void:
	mt += delta
	var it := _item()
	var held: bool = not it.is_empty() and int(it["holder"]) != 0
	if it.is_empty():
		fly = null
		if mode != "wait":
			_drop()
			_to("wait")
	elif held:
		if not mode in ["wait"]:
			_drop()
			_to("wait")
	elif it.has("fly") and it["fly"] != fly:
		fly = it["fly"]
		_thrown()
	if prop == null and back == null:
		if it.is_empty():
			ball = (k.source_looks[ID] as Node3D).global_position + Vector3(0, r, 0)
		else:
			ball = (it["node"] as Node3D).global_position + Vector3(0, r, 0)
	match mode:
		"wait":
			_wait(held)
		"watch":
			_watch()
		"catch":
			_catch(it)
		"chase":
			_chase(it)
		"lift":
			_lift()
		"hold", "carry":
			_hold(delta)
		"up":
			_up()
		"throw":
			_throw_back(delta)
		"after":
			if mt > 1.6:
				_to("wait")
	hop_v -= 9.0 * delta
	hop = maxf(hop + hop_v * delta, 0.0)
	if hop <= 0.0:
		hop_v = 0.0
	scout.hop = hop
	_dog(delta, held, it.is_empty())


func _drop() -> void:
	drop_prop()
	prop_auto = true
	back = null
	step_back = Vector3.INF
	npc["motion"].haste = 1.0
	_stay()


func _jump(height: float) -> void:
	hop_v = sqrt(2.0 * 9.0 * height)
	hop = maxf(hop, 0.001)


## Gesicht nur setzen, wenn es sich ändert
func _look(face: String) -> void:
	if face == _face and fmod(t, 4.0) > 0.1:
		return
	_face = face
	face_for({
		"glad": {"eyes": "dot", "mouth": "open", "open": 0.65, "brow_r": 0.6},
		"ask": {"eyes": "dot", "mouth": "smile", "brow_r": 0.5},
		"wide": {"eyes": "wide", "mouth": "open", "open": 0.8, "brow_r": 0.8},
		"oh": {"eyes": "wide", "mouth": "o", "brow_r": 0.9, "brow_a": -0.4},
		"joy": {"eyes": "happy", "mouth": "grin", "brow_r": 0.6, "blush": 0.5},
		"star": {"eyes": "star", "mouth": "grin", "brow_r": 0.8, "blush": 0.4},
	}[face], 6.0)


# ---------------------------------------------------------------- Gehen und Drehen

func _node() -> Node3D:
	return npc["node"]


func _here() -> Vector3:
	var p := _node().position
	return Vector3(p.x, 0, p.z)


func _yaw_to(p: Vector3) -> float:
	var d := room.to_local(p) - _node().position
	return atan2(-d.x, -d.z)


func _go(at: Vector3, yaw: float) -> void:
	var pose: Array = npc["motion"].poses["stand"]
	pose[0] = Vector3(at.x, 0, at.z)
	pose[1] = yaw
	if npc["motion"].move == "walk":
		npc["motion"].move = ""


func _stay() -> void:
	if _here().distance_to((npc["motion"].poses["stand"] as Array)[0]) > 0.03 or moving() == "walk":
		_go(_here(), _node().rotation.y)


## Sich zu einem Punkt drehen, wenn er nicht mehr halbwegs vor ihr ist
func _face_to(p: Vector3, slack := 0.5) -> void:
	var yaw := _yaw_to(p)
	var pose: Array = npc["motion"].poses["stand"]
	if settled() and absf(angle_difference(_node().rotation.y, yaw)) > slack:
		pose[1] = yaw


## Die nächste Person (Augen); INF = niemand im Garten
func _someone() -> Vector3:
	var best := Vector3.INF
	var near := 12.0
	for who in [k.my_id] + k.peers.keys():
		var p: Vector3 = k._player_pos(who)
		var d := p.distance_to(_node().global_position)
		if d < near and Rooms.room_at(p) == key:
			near = d
			best = p + Vector3(0, 1.45, 0)
	return best


## Kann sie dort stehen?
func _free(p: Vector3, edge := 0.35) -> bool:
	var half: Vector2 = (Rooms.ROOMS[key]["rect"] as Rect2).size * 0.5 - Vector2(edge, edge)
	if absf(p.x) > half.x or absf(p.z) > half.y:
		return false
	for q in npc["motion"]._obstacles():
		if (q as Rect2).has_point(Vector2(p.x, p.z)):
			return false
	return true


## Platz im Abstand far vom Ball, möglichst auf der Seite weg von der Person (dann schaut sie über den Ball zu ihr)
func _beside(p: Vector3, away: Vector3, far: float, most: float) -> Vector3:
	for i in 13:
		var a := ceilf(i / 2.0) * (PI / 6.0) * (1.0 if i % 2 else -1.0)
		if absf(a) > most:
			break
		var q := p + away.rotated(Vector3.UP, a) * far
		# beim Zuwerfen nicht in den Büschen am Zaun stehen
		if _free(q, 0.35 if far < 1.0 else 0.95) and (far < 1.0 or npc["motion"]._clear(_here(), q, [])):
			return q
	return Vector3.INF


# ---------------------------------------------------------------- Der Ball fliegt

func _thrown() -> void:
	_drop()
	goal = fly.rest()
	delay = 0.3
	# über den Zaun: erst wenn er zurückkommt, läuft sie los
	for i in fly.segs.size():
		if int(fly.segs[i][3]) == Ball.STILL and fly.segs[i][2] > 0.1:
			delay = fly.end_of(i) + 0.2
	if fly.grab >= 0:
		catch_t = fly.end_of(fly.grab)
		var at := room.to_local(fly.at_time(catch_t - 0.001))
		var v := room.to_local(fly.at_time(catch_t - 0.12)) - at
		v.y = 0.0
		v = v.normalized() if v.length() > 0.02 else Vector3(sin(_node().rotation.y), 0, cos(_node().rotation.y)) * -1.0
		jump_from = _here()
		jump_to = Vector3(at.x, 0, at.z) - v * 0.38
		if not _free(jump_to):
			jump_to = jump_from
		_to("catch")
		return
	if Rooms.room_at(goal) != key or goal.y > 1.0:
		_to("watch")
		return
	_to("chase")


func _catch(it: Dictionary) -> void:
	var left := catch_t - fly.t
	look_to(ball)
	_look("wide")
	# erst drehen, dann im letzten Moment hinspringen
	var len := clampf(jump_from.distance_to(jump_to) * 0.55, 0.22, 0.45)
	var w := smoothstep(len, 0.0, left)
	var p := jump_from.lerp(jump_to, w)
	var pose: Array = npc["motion"].poses["stand"]
	_node().position.x = p.x
	_node().position.z = p.z
	pose[0] = p
	if left > 0.12 and moving() == "":
		pose[1] = _yaw_to(ball)
		_node().rotation.y = lerp_angle(_node().rotation.y, pose[1], 0.16)
	if left < len and hop <= 0.0 and jump_from.distance_to(jump_to) > 0.12:
		_jump(0.1)
	if left <= 0.0:
		var was: Transform3D = (it["visual"] as Node3D).global_transform if it.has("fly") else Transform3D(Basis(), ball - Vector3(0, r, 0))
		_take(fly.at_time(catch_t - 0.001), was.basis.get_rotation_quaternion())
		k.sfx.play("plop", ball, 0.05, 3.0)
		scout.bubble("sparkle", 1.1, 0.5)
		_jump(0.05)
		step_back = Vector3.INF
		low_put = false
		_to("hold")


func _take(at: Vector3, q: Quaternion) -> void:
	take_prop(ID)
	prop_auto = false
	ball = at
	from = at
	turn = q
	_show(ball)


func _show(p: Vector3, n := Vector3.UP, press := 0.0) -> void:
	ball = p
	if prop != null:
		prop.global_transform = Ball.shape(p, turn, r, n, press)


func _chase(it: Dictionary) -> void:
	look_to(ball)
	if delay > 0.6 and fly.t < delay:
		_look("oh" if fly.t > 0.5 else "wide")
		_face_to(ball)
		return
	_look("glad")
	if mt < 0.3:
		_face_to(ball)
		return
	if delay > 0.0:
		delay = 0.0
		var me := _someone()
		var g := room.to_local(goal)
		g.y = 0.0
		var away := g - (room.to_local(me) if me != Vector3.INF else _here() * -1.0)
		away.y = 0.0
		away = away.normalized() if away.length() > 0.1 else Vector3.FORWARD
		var spot := _beside(g, away, PICK, PI)
		if spot == Vector3.INF:
			_to("watch")
			return
		var d := g - spot
		npc["motion"].haste = 1.7
		_go(spot, atan2(-d.x, -d.z))
		step_back = _beside(g, away, BACK, 1.8)
		return
	var close := _here().distance_to((npc["motion"].poses["stand"] as Array)[0]) < 0.08
	if close and settled() and not it.has("fly") and not it["busy"]:
		goal = (it["node"] as Node3D).global_position + Vector3(0, r, 0)
		_to("lift")
	elif mt > 12.0:
		_stay()
		_to("wait")


func _watch() -> void:
	look_to(ball)
	_face_to(ball)
	_look("oh" if mt > 0.4 and mt < 2.0 else "glad")
	if mt > 2.6 and fly.t >= fly.dur:
		_to("wait")


# ---------------------------------------------------------------- Sie hat den Ball

func _lift() -> void:
	look_to(ball)
	_look("glad")
	if mt > 0.34 and prop == null:
		_take(goal, Quaternion(Vector3.UP, _node().rotation.y).normalized())
		turn = (_item()["node"] as Node3D).global_basis.get_rotation_quaternion()
		k.sfx.play("pick", ball)
	if prop != null:
		var w := smoothstep(0.34, 0.8, mt)
		_show(goal.lerp(_chest(), w))
		if w >= 1.0:
			from = ball
			low_put = step_back == Vector3.INF
			if step_back != Vector3.INF:
				var d := room.to_local(goal) - step_back
				npc["motion"].haste = 1.3
				_go(step_back, atan2(-d.x, -d.z))
				_to("carry")
			else:
				_to("hold")


func _chest() -> Vector3:
	return body_point(Vector3(0, 0.89, -0.40))


## Im Arm: kommt von da, wo sie ihn gefangen hat, weich vor die Brust
func _hold(delta: float) -> void:
	var w := smoothstep(0.0, 0.22, mt)
	_show(from.lerp(_chest(), w), (_node().global_basis.z * -1.0), 0.16 * bell(mt, 0.3, 0.12) if mode == "hold" else 0.0)
	_look("joy")
	var me := _someone()
	if mode == "carry":
		if mt > 6.0 or settled() and mt > 0.15 and _here().distance_to((npc["motion"].poses["stand"] as Array)[0]) < 0.08:
			_to("up")
		return
	if me != Vector3.INF:
		look_to(me)
	if mt > 0.5:
		_to("up")


## Hoch in die Luft, hinterherspringen, wieder fangen
func _up() -> void:
	var hand := _chest()
	var g := Ball.G * 1.15
	var dip := 0.2
	if mt < dip:
		_show(hand + Vector3(0, -0.12 * sin(mt / dip * PI * 0.5), 0))
		_look("joy")
		from = ball
	elif mt < dip + UP_FOR:
		var u := mt - dip
		var y := g * 0.5 * u * (UP_FOR - u)
		_show(from.lerp(hand, smoothstep(0.0, UP_FOR, u)) + Vector3(0, y, -0.0) + _node().global_basis.z * -0.06 * sin(u / UP_FOR * PI))
		turn = Quaternion(_node().global_basis.x.normalized(), 9.0 * get_process_delta_time()) * turn
		look_to(ball)
		_look("star" if u > 0.2 else "joy")
		if u > 0.05 and _beat != 1:
			_beat = 1
			k.sfx.play("throw", ball, 0.05, -3.0)
			_jump(0.13)
	else:
		if _beat == 1:
			_beat = 0
			k.sfx.play("plop", ball, 0.05, 0.0)
			_jump(0.03)
		_show(hand, Vector3.UP, 0.15 * bell(mt - dip - UP_FOR, 0.24, 0.1))
		_look("joy")
		_face_to(goal, 0.15)
		if mt > dip + UP_FOR + 0.25 and settled():
			_to("throw")


func _throw_back(delta: float) -> void:
	_look("glad")
	if back == null:
		# ausholen nach unten, dann mit beiden Händen nach vorn oben
		var a := smoothstep(0.0, SWING * 0.55, mt)
		var b := smoothstep(SWING * 0.55, SWING, mt)
		var low := body_point(Vector3(0, 0.72, -0.34))
		var out := body_point(Vector3(0, 1.08, -0.44))
		_show(_chest().lerp(low, a).lerp(out, b))
		var me := _someone()
		look_to(me if me != Vector3.INF else goal)
		if mt >= SWING:
			back = Ball.new()
			var far := Vector2(goal.x - ball.x, goal.z - ball.z).length()
			back.toss(ball, goal, ball.y + (0.12 if low_put else 0.35 + 0.18 * far), r)
			back.turn_from = turn
			k.sfx.play("throw", ball)
			_jump(0.07)
			mt = SWING
		return
	var going := back.step(delta)
	ball = back.pos
	look_to(ball)
	if prop != null:
		var it := _item()
		var base := (it["node"] as Node3D).global_basis.get_rotation_quaternion() if not it.is_empty() else Quaternion.IDENTITY
		prop.global_transform = back.look(base)
	if back.bump > 0.7:
		k.sfx.play("plop", ball, 0.12, clampf(back.bump - 6.0, -9.0, 0.0))
	if not going:
		_drop()
		scout.play_emote("clap")
		_look("joy")
		_to("after")


# ---------------------------------------------------------------- Warten

func _wait(held: bool) -> void:
	var me := _someone()
	# 4,6 s: hüpfen und die Arme öffnen, dann auf den Ball zeigen
	var c := fmod(mt, 4.6)
	var show_it := not held and c > 2.7
	if moving() == "":
		if me != Vector3.INF:
			_face_to(me, 0.45)
	if held or show_it:
		look_to(ball)
	elif me != Vector3.INF:
		look_to(me)
	_look("glad" if held or not show_it else "ask")
	# wippen auf den Zehen; hält jemand den Ball, wird es höher und schneller
	if moving() == "":
		if held:
			if hop <= 0.0 and fmod(mt, 1.5) < 0.95:
				_jump(0.13)
		elif not show_it and hop <= 0.0 and c < 2.2:
			_jump(0.095)


func hands(_delta: float) -> bool:
	# Gesicht und Körper macht dieser Auftrag selbst
	scout.mood = Scout.Mood.NORMAL
	scout._next_fidget = 9.0
	var side := _node().global_basis.x.normalized()
	var toes := 0.0
	match mode:
		"wait":
			if moving() != "":
				scout.toes = 0.0
				return false
			var it := _item()
			var held: bool = not it.is_empty() and int(it["holder"]) != 0
			var c := fmod(mt, 4.6)
			var b := hop * 1.2
			toes = 0.35 if hop <= 0.0 else 0.0
			var grab := 0.0 if held else sin(t * 7.0) * 0.012
			var point := smoothstep(2.6, 2.95, c) * (1.0 - smoothstep(4.3, 4.6, c)) if not held else 0.0
			var wide := 0.36 if held else 0.4
			# die Hand auf der Seite des Balls zeigt (höchstens zur Seite, nicht hinter den Rücken), die andere ruht
			var to := _node().to_local(ball)
			var a := clampf(atan2(to.x, -to.z), -1.75, 1.75)
			var right := a > 0.0
			var way := Vector3(sin(a), clampf((to.y - 0.9) / maxf(to.length(), 0.5), -0.6, 0.3), -cos(a)).normalized() * 0.41
			for i in 2:
				var m := -1.0 if i == 0 else 1.0
				var open := body_point(Vector3(m * wide, 1.0 + b + grab, -0.27))
				var mine := right == (i == 1)
				if point > 0.0:
					open = open.lerp(body_point(Vector3(m * 0.205, 0.965, 0.0) + way) if mine else body_point(Vector3(m * 0.25, 0.72, -0.14)), point)
				hand(i, open, 1.0, point < 0.5 or not mine)
		"catch":
			# die Hände gehen dem Ball entgegen
			var left := catch_t - fly.t
			var w := smoothstep(0.55, 0.12, left)
			var at := fly.at_time(minf(fly.t, catch_t - 0.001)).lerp(fly.at_time(catch_t - 0.001), 0.7)
			for i in 2:
				var m := -1.0 if i == 0 else 1.0
				hand(i, body_point(Vector3(m * 0.29, 1.0, -0.3)).lerp(at + side * m * (r + 0.03), w), 1.0, left > 0.05)
		"chase":
			if moving() == "" and mt > 0.6 and delay <= 0.0:
				# schon da, bevor er ausgerollt ist: bereit, ihn zu greifen
				for i in 2:
					hand(i, body_point(Vector3((-1.0 if i == 0 else 1.0) * 0.2, 0.68, -0.34)), 1.0, true)
			elif delay > 0.6 and fly.t > 0.4:
				# oh nein, über den Zaun
				for i in 2:
					hand(i, body_point(Vector3((-1.0 if i == 0 else 1.0) * 0.2, 1.2, -0.26), "head"), 1.0, true)
			else:
				scout.toes = 0.0
				return false
		"lift":
			scout.pose = Scout.Pose.CROUCH if mt < 0.5 else Scout.Pose.STAND
			var w := smoothstep(0.0, 0.3, mt)
			for i in 2:
				var m := -1.0 if i == 0 else 1.0
				hand(i, body_point(Vector3(m * 0.22, 0.7, -0.34)).lerp(ball + side * m * (r + 0.012), w), 1.0, false)
		"hold", "carry":
			for i in 2:
				hand(i, ball + side * (-1.0 if i == 0 else 1.0) * (r + 0.005) + Vector3(0, -0.02, 0), 1.0, false)
		"up":
			var u := (mt - 0.2) / UP_FOR
			var apart := bell(u, 1.0, 0.18)
			for i in 2:
				var m := -1.0 if i == 0 else 1.0
				var near := ball if apart < 0.01 else _chest()
				hand(i, (near + side * m * (r + 0.005) + Vector3(0, -0.02, 0)).lerp(body_point(Vector3(m * 0.3, 1.22, -0.2)), apart), 1.0, apart > 0.4)
		"throw":
			for i in 2:
				var m := -1.0 if i == 0 else 1.0
				if back == null:
					hand(i, ball + side * m * (r + 0.004) + Vector3(0, -0.02, 0), 1.0, false)
				else:
					# nachschwingen, dann die Arme wieder öffnen
					var w := smoothstep(0.12, 0.6, back.t)
					hand(i, body_point(Vector3(m * 0.14, 1.12, -0.42)).lerp(body_point(Vector3(m * 0.28, 0.95, -0.28)), w), 1.0, true)
		_:
			return false
	scout.toes = toes
	return true


# ---------------------------------------------------------------- Der Hund

func _dog(delta: float, held: bool, home: bool) -> void:
	var play := fly != null and fly.t < fly.dur or mode in ["catch", "chase", "lift", "hold", "carry", "up", "throw"]
	var want := 1.0 if play else (0.7 if held or mode == "after" else 0.35)
	dog_fun = move_toward(dog_fun, want, delta * 2.5)
	dog_t += delta
	# er dreht sich zum Ball, ein Stück weit
	var d := room.to_local(ball) - dog_rest.origin
	var to := 0.0
	if not home and d.length() > 0.3:
		to = clampf(angle_difference(dog_rest.basis.get_euler().y, atan2(d.x, d.z)), -0.9, 0.9)
	dog_yaw = lerp_angle(dog_yaw, to, 1.0 - exp(-5.0 * delta))
	# Freudensprünge in Schüben, dazwischen steht er
	var c := fmod(dog_t, 1.7)
	var jump := absf(sin(c / 0.42 * PI)) if c < 0.84 and dog_fun > 0.5 else 0.0
	var wag := sin(dog_t * lerpf(9.0, 19.0, dog_fun))
	if tail != null:
		tail.angle = wag * lerpf(0.2, 0.55, dog_fun)
	var b := Basis(Vector3.UP, dog_yaw + wag * 0.035 * dog_fun) * dog_rest.basis
	b = b * Basis(Vector3.RIGHT, -0.16 * jump * dog_fun)
	dog.transform = Transform3D(b, dog_rest.origin + Vector3(0, 0.2 * jump * dog_fun, 0))
	# bellen
	bark_in -= delta
	bark_t += delta
	if bark_in <= 0.0 and dog_fun > 0.6:
		bark_in = randf_range(1.5, 2.6)
		bark_t = 0.0
		bark.position = dog.transform * Vector3.ZERO + Vector3(-0.2, 1.05, 0)
	bark.visible = bark_t < 0.7
	if bark.visible:
		bark.scale = Vector3.ONE * (ease(clampf(bark_t / 0.12, 0.0, 1.0), 0.4) * (1.0 - smoothstep(0.55, 0.7, bark_t)) + 0.01)
		bark.position.y = 1.05 + 0.12 * bark_t
