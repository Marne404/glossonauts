extends RefCounted
## Dinge in den Händen – eigene (player.gd) und die der anderen (Scout). kitchen.gd ruft jedes Bild move() je Ding
## und danach hands() auf. Wie ein Ding gehalten wird, steht in grip.gd.
##
## Das Ding führt, die Hand folgt: Wo immer ein Ding gerade ist (vor dem Bauch, unter dem Wasser, auf dem Weg zum Tisch),
## sitzt die Hand an seinem Griffpunkt. Von selbst geschieht das
##  - solange jemand es hält,
##  - solange es in Arbeit ist (busy) und noch jemandem gehört (holder),
##  - kurz nach dem Loslassen (LET_GO), solange es sich noch bewegt: die Hand bringt es auf den Weg.
## Alles andere (Messer, Türgriff, eine Flasche, die allein weitergießt): guide().

const Grip := preload("res://scripts/grip.gd")

## Hinlangen, zum Körper holen, nach dem Loslassen mitgehen (Sekunden)
const TOUCH := 0.13
const BRING := 0.3
const LET_GO := 0.4
## Ausholen beim Werfen, bis das Ding die Hand verlässt
const WIND := 0.19
const SWING := 0.5
## Weiter reicht kein Arm: Entferntes kommt der Hand das letzte Stück entgegen
const ARM := 1.15
const ARM_SCOUT := 0.4
## So weit weg lässt die Hand auch ein Ding los, an dem noch gearbeitet wird
const AWAY := 1.9
## Bewegung beim Werfen relativ zur Haltung (Blickrichtung = -Z): ausholen, loslassen, ausschwingen
const SWING_PATH := [[0.0, Vector3.ZERO], [0.1, Vector3(0.05, 0.12, 0.13)], [WIND, Vector3(-0.06, 0.2, -0.2)],
	[0.31, Vector3(-0.13, 0.02, -0.2)], [SWING, Vector3(-0.1, -0.3, -0.02)]]

var k: Node3D
## Wer führt gerade was: "wer:hand" -> {node, at, grip, left, pose}
var guides := {}
## Wer wirft gerade: wer -> {t, grip}
var swings := {}


# ---------------------------------------------------------------- für alle Handgriffe

## Die Hand von `who` hält `node` fest (auch wenn er sich bewegt oder kippt), bis `seconds` um sind.
## opts: hand (1 = rechts, 0 = links), grip (Name aus grip.gd, z. B. "maxairi"), at (Griffpunkt im Node),
##       pose ("grip" = wie beim Halten, "over" = von oben gefasst; ohne Angabe passend zum Griff),
##       step (so weit darf eine andere Figur dafür herantreten, Meter); guides[..]["aim"] = Ort, zu dem sie herantritt
func guide(who: int, node: Node3D, seconds: float, opts := {}) -> void:
	var grip: Dictionary = Grip.HANDLE
	if opts.has("grip"):
		grip = Grip.of(opts["grip"]) if opts["grip"] is String else opts["grip"]
	guides["%d:%d" % [who, int(opts.get("hand", 1))]] = {"node": node, "at": opts.get("at", Vector3.INF), "grip": grip, "left": seconds,
		"pose": str(opts.get("pose", "")), "step": float(opts.get("step", 0.33))}


## Wie guide(), für ein Ding aus k.items.
func guide_item(who: int, uid: int, seconds: float, opts := {}) -> void:
	if not k.items.has(uid):
		return
	var it: Dictionary = k.items[uid]
	opts = opts.duplicate()
	opts["grip"] = opts.get("grip", _grip(it))
	guide(who, it["node"], seconds, opts)
	if opts["grip"]["kind"] == "two":
		opts["hand"] = 0
		guide(who, it["node"], seconds, opts)


## Führt `who` gerade etwas (gießen, schneiden, streuen …)? Türgriffe und Schalter zählen nicht.
func at_work(who: int) -> bool:
	for h in 2:
		var g: Dictionary = guides.get("%d:%d" % [who, h], {})
		if not g.is_empty() and g["grip"] != Grip.HANDLE:
			return true
	return false


## Loslassen (geht auch von selbst nach der Zeit)
func release(who: int, hand := -1) -> void:
	for h in 2:
		if hand in [-1, h]:
			guides.erase("%d:%d" % [who, h])


## Tür, Schublade, Schalter, Hahn: die freie Hand greift an den Griff und geht ein Stück mit.
func open_door(who: int, i: int) -> void:
	var d: Dictionary = k.world.doors[i]
	var free := 0 if k.held_by(who) else 1
	var spot := _handle(d, k._player_pos(who))
	if d["name"] == "η βρύση" and free == 1:
		# zwei Hebel: jede Hand nimmt den auf ihrer Seite und greift nicht durch den Strahl
		spot = [d["nodes"][1]["node"], Vector3(0.09, 0.1, 0.02)]
	guide(who, spot[0], k.doors_fx.hold(i) if k.doors_fx.moves(i) else (0.4 if d["type"] != "knob" else 0.32), {"hand": free, "at": spot[1]})
	k.doors_fx.touched(who, i)


## Werfen: ausholen und ausschwingen (bei allen).
func swing(who: int, uid := 0) -> void:
	swings[who] = {"t": 0.0, "grip": _grip(k.items[uid]) if k.items.has(uid) else Grip.of("milo")}


## Von wo aus ein Wurf gerechnet wird: die Hand in Ruhe, nicht der Schwung. So trifft und zerbricht alles wie erwartet,
## egal wie weit die Bewegung ausholt.
func throw_from(who: int, g: Dictionary) -> Vector3:
	return hold_xf(who, g).origin


# ---------------------------------------------------------------- jedes Bild

## Ein Ding: gehalten (dann hierher bewegt), in Arbeit oder losgelassen.
func move(uid: int, it: Dictionary, delta: float) -> void:
	var node: Node3D = it["node"]
	var g := _grip(it)
	var who: int = it["holder"]
	var held: bool = who != 0 and not it["busy"]
	# below: bleibt von unten gehalten, auch in Arbeit (Waschen)
	var ground := 1.0 if g["stand"] or it.has("below") else 0.0
	var scale := 1.0
	if it.get("wind", 0) != 0:
		# ausholen: noch in der Hand
		who = it["wind"]
		scale = _scale(who, g)
		it["hand"] = who
		it["m"] = 1.0
		node.global_transform = hold_xf(who, g, _path(float(swings[who]["t"])) if swings.has(who) else Vector3.ZERO)
	elif held:
		if not it["was_held"] or it.get("shown_holder", 0) != who:
			# gerade genommen: gehört schon der Hand, die Bewegung holt nach
			it["grab_from"] = node.global_transform
			it["grab_t"] = TOUCH if it.get("hand", 0) == who else 0.0
			# war schon in dieser Hand (Handgriff am Tisch zu Ende): von genau dort zurück, auch wenn es weit weg ist
			it["grab_near"] = it["grab_t"] == 0.0
			it["grab"] = 0.0
			if it.get("hand", 0) != who:
				it["m"] = ground
			it["hand"] = who
			it["landed"] = false
			it["oven"] = k.ofen.holds(node)
		scale = _scale(who, g)
		var goal := hold_xf(who, g)
		if it["grab"] < 1.0:
			it["grab_t"] += delta
			var from: Transform3D = it["grab_from"]
			var shoulder := _shoulder(who)
			var meet := from.origin
			if it.get("grab_near", true):
				meet = shoulder + (from.origin - shoulder).limit_length(ARM if _own(who) else ARM_SCOUT)
			var t := float(it["grab_t"]) / TOUCH
			if t < 1.0 and it["oven"]:
				goal = from
				scale = it.get("vs", 1.0)
			elif t < 1.0:
				goal = Transform3D(from.basis, from.origin.lerp(meet, t * t * t))
				scale = it.get("vs", 1.0)
			else:
				it["grab"] = clampf((float(it["grab_t"]) - TOUCH) / BRING, 0.0, 1.0)
				var b: float = it["grab"]
				var e := b * b * (3.0 - 2.0 * b)
				if it["oven"]:
					# aus dem Ofen: erst gerade heraus, dann hoch
					it["grab"] = clampf((float(it["grab_t"]) - TOUCH) / k.Ofen.OUT, 0.0, 1.0)
					b = it["grab"]
					goal = k.ofen.pull(from, goal, b)
				else:
					goal = Transform3D(Basis(from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), e)),
						meet.lerp(goal.origin, e) + Vector3(0, sin(e * PI) * 0.045, 0))
				it["m"] = maxf(float(it["m"]), smoothstep(0.0, 0.8, b))
				if b > 0.8 and not it["landed"]:
					# kommt an: gibt mit seinem Gewicht kurz nach
					it["landed"] = true
					if _own(who):
						k.player.kick(Vector3(0.0, -0.32, 0.12) * (1.0 + float(g["heavy"])))
		node.global_transform = goal
	elif it["busy"] and (who != 0 or float(it.get("let_go", 0.0)) > 0.0):
		it["m"] = move_toward(float(it.get("m", ground)), ground, delta * 5.0)
		scale = it.get("grow", 1.0)
	if held or it.get("wind", 0) != 0 or (it["busy"] and who != 0):
		it["let_go"] = LET_GO
	else:
		it["let_go"] = float(it.get("let_go", 0.0)) - delta if it["busy"] else 0.0
		if it["let_go"] <= 0.0:
			it["hand"] = 0
	_show_size(it, scale, delta)


## Große Dinge sind in der eigenen Hand etwas kleiner und wachsen beim Hinlegen auf ihre echte Größe.
func _show_size(it: Dictionary, goal: float, delta: float) -> void:
	var now: float = it.get("vs", 1.0)
	if now == 1.0 and goal == 1.0:
		return
	now = move_toward(now, goal, delta * 2.2)
	it["vs"] = now
	if is_instance_valid(it["visual"]):
		(it["visual"] as Node3D).scale = Vector3.ONE * now


## Alle Hände ausrichten, nachdem alle Dinge ihren Platz haben.
func hands(delta: float) -> void:
	for key in guides.keys():
		var gd: Dictionary = guides[key]
		gd["left"] -= delta
		if gd["left"] <= 0.0 or not is_instance_valid(gd["node"]):
			guides.erase(key)
	for who in swings.keys():
		swings[who]["t"] += delta
		if swings[who]["t"] > SWING:
			swings.erase(who)
	_pose(k.my_id, delta)
	for id in k.peers:
		_pose(id, delta)


## Dinge, die ein Tween bewegt, stehen erst nach _process an ihrem Platz: die eigenen Hände noch einmal nachziehen.
func refresh() -> void:
	if k.player.touching:
		_pose(k.my_id, 0.0)
		k.player.flush()


func _pose(who: int, delta: float) -> void:
	var own := _own(who)
	var goals := [{}, {}]
	for h in 2:
		var gd: Dictionary = guides.get("%d:%d" % [who, h], {})
		if not gd.is_empty() and is_instance_valid(gd["node"]):
			goals[h] = _guided(who, h, gd)
		# zwischen zwei Spielern (geben, Tauziehen) und eigene Emotes: kitchen_fx/geben.gd
		var between: Dictionary = k.geben.hand(who, h)
		if not between.is_empty():
			between["between"] = true
			goals[h] = between
	var uid := _in_hand(who)
	if uid:
		var it: Dictionary = k.items[uid]
		var g := _grip(it)
		var node: Node3D = it["node"]
		var s: float = it.get("vs", 1.0)
		var m: float = it.get("m", 1.0)
		var xf := node.global_transform
		var list := [1, 0] if g["kind"] == "two" else [1]
		if g["kind"] != "two" and not goals[1].is_empty() and not goals[1].has("between") and goals[1]["key"] != node.get_instance_id():
			# rechts ist schon etwas anderes (das Messer): links hält das Ding fest
			list = [0]
		for h in list:
			if goals[h].is_empty():
				goals[h] = _on_item(who, h, xf, g, s, m)
				goals[h]["key"] = uid
				goals[h]["away"] = it["busy"] and it.get("wind", 0) == 0
				goals[h]["fast"] = it.get("grab_t", 1.0) < TOUCH
				goals[h]["keep"] = true
	if swings.has(who) and not uid and goals[1].is_empty():
		var sw: Dictionary = swings[who]
		var g: Dictionary = sw["grip"]
		# nach dem Loslassen weicht die Hand sofort nach hinten unten, damit das Ding nicht durch sie hindurchfliegt
		var xf := hold_xf(who, g, _path(sw["t"]) + Vector3(0, -0.09, 0.09) * smoothstep(WIND - 0.03, WIND + 0.03, sw["t"]))
		for h in ([1, 0] if g["kind"] == "two" else [1]):
			goals[h] = _on_item(who, h, xf, g, _scale(who, g), 1.0)
			goals[h]["key"] = "swing"
			goals[h]["secs"] = 0.05
			goals[h]["away"] = false
			goals[h]["bend"] = minf(g["bend"], 0.35)
	if own:
		k.player.pose(goals, delta)
		return
	var p: Dictionary = k.peers[who]
	var scout: Scout = p["scout"]
	if goals[1].is_empty() and p["reach_time"] > 0.0:
		goals[1] = {"touch": p["reach"], "open": true}
	# Was der kurze Arm nicht erreicht (Spüle, Tischmitte): einen kleinen Schritt hin, den Rest beugt sich die Figur vor
	var step := Vector3.ZERO
	for h in 2:
		if not goals[h].is_empty() and goals[h].get("away", true) and h == (1 if not goals[1].is_empty() else 0):
			var base: Vector3 = p["pos"] + Basis(Vector3.UP, p["yaw"]) * Vector3(0.2 if h == 1 else -0.2, 0, 0)
			var to: Vector3 = (goals[h].get("aim", goals[h]["touch"]) - base) * Vector3(1, 0, 1)
			step = to.normalized() * clampf(to.length() - 0.4, 0.0, goals[h].get("step", 0.33))
			if uid and k.items[uid].has("below"):
				# an die Spüle: ganz heran, bis der Bauch an der Platte ist
				step = to.normalized() * clampf(to.length() - 0.4, 0.0, 1.2)
				step.z = maxf(step.z, k.World.COUNTER_FRONT + 0.09 - p["pos"].z)
	p["step"] = (p.get("step", Vector3.ZERO) as Vector3).lerp(step, 1.0 - exp(-9.0 * delta))
	for h in 2:
		scout.hand_goal[h] = {"pos": goals[h]["touch"], "w": 1.0, "open": goals[h].get("open", false),
			"keep": goals[h].get("keep", false), "tight": k.geben.tight(who)} if not goals[h].is_empty() else {}


## Welches Ding hat `who` gerade in der Hand (gehalten, in Arbeit oder eben losgelassen)?
func _in_hand(who: int) -> int:
	var best := 0
	for uid in k.items:
		var it: Dictionary = k.items[uid]
		if it["holder"] == who or it.get("wind", 0) == who:
			if it["busy"] and it.get("wind", 0) == 0 and (it["node"] as Node3D).global_position.distance_to(_shoulder(who)) > AWAY:
				continue   # mitten in der Arbeit weggegangen: kein meterlanger Arm
			return uid
		if it.get("hand", 0) == who and it["busy"]:
			# weiter weg, als der Arm reicht: loslassen
			var far: float = (it["node"] as Node3D).global_position.distance_to(_shoulder(who))
			if far < (ARM + 0.1 if _own(who) else ARM_SCOUT + 0.5):
				best = uid
			else:
				it["hand"] = 0
	return best


func _guided(who: int, h: int, gd: Dictionary) -> Dictionary:
	var node: Node3D = gd["node"]
	var g: Dictionary = gd["grip"]
	var out: Dictionary
	if (gd["at"] as Vector3).is_finite():
		out = _over(who, h, node.global_transform * (gd["at"] as Vector3), 0.012, 1.5)
	elif g["kind"] == "handle":
		out = _over(who, h, node.global_position, 0.012, 1.5)
	else:
		var m := 1.0 if gd["pose"] == "grip" or (gd["pose"] == "" and (g["stand"] or g["kind"] == "fist")) else 0.0
		out = _on_item(who, h, node.global_transform.orthonormalized(), g, 1.0, m)
	out["key"] = node.get_instance_id()
	out["step"] = gd["step"]
	if gd.has("aim"):
		out["aim"] = gd["aim"]
	return out


# ---------------------------------------------------------------- Rechnen

func _own(who: int) -> bool:
	return who == k.my_id or not k.peers.has(who)


func _grip(it: Dictionary) -> Dictionary:
	if not it.has("grip") or it["grip_cut"] != it["cut"]:
		var size: Vector3 = k.Items.bounds(it["visual"], Transform3D()).size / maxf((it["visual"] as Node3D).scale.x, 0.01)
		it["grip"] = Grip.of(it["id"], it["cut"], size)
		it["grip_cut"] = it["cut"]
	return it["grip"]


func _scale(who: int, g: Dictionary) -> float:
	return g["s"] if _own(who) else 1.0


func _shoulder(who: int, h := 1) -> Vector3:
	if _own(who):
		return k.player.shoulder(h)
	return (k.peers[who]["scout"] as Scout).to_global(Vector3(0.2 if h == 1 else -0.2, 0.96, 0.0))


## Drehung des Körpers (ohne Neigung des Kopfs): danach richten sich gehaltene Dinge, damit sie aufrecht bleiben
func _frame(who: int) -> Basis:
	return k.player.hold_frame() if _own(who) else (k.peers[who]["scout"] as Scout).global_basis.orthonormalized()


## Wo das Ding hängt, wenn `who` es einfach hält
func hold_xf(who: int, g: Dictionary, shift := Vector3.ZERO) -> Transform3D:
	var basis: Basis = _frame(who) * (g["item"] as Basis)
	var at: Vector3
	if _own(who):
		at = k.player.hold_point(g, shift)
	else:
		var scout: Scout = k.peers[who]["scout"]
		at = scout.to_global((Vector3(0.0, 0.86, -0.37) if g["kind"] == "two" else Vector3(0.2, 0.9, -0.34)) + shift * Vector3(1, 1.6, 0.6))
		# die Figur wippt und schwingt nach: das Ding bleibt an ihrer Hand
		var arms: Array = scout._arms
		var palm: Vector3 = (arms[1][2] as Node3D).global_transform * Vector3(0, -0.05, 0)
		if g["kind"] == "two":
			palm = (palm + (arms[0][2] as Node3D).global_transform * Vector3(0, -0.05, 0)) * 0.5
		elif g["kind"] == "palm":
			palm += Vector3(0, 0.05, 0)
		at = at.lerp(palm, 0.85) if at.distance_to(palm) < 0.3 else at
	return Transform3D(basis, at - basis * ((g["at"] as Vector3) * _scale(who, g)))


## Hand h an einem Ding, das bei xf ist (s = Größe). m: 1 = wie beim Halten, 0 = von oben gefasst.
func _on_item(who: int, h: int, xf: Transform3D, g: Dictionary, s: float, m: float) -> Dictionary:
	var sd := 1.0 if h == 1 else -1.0
	var size: Vector3 = g["size"]
	var out := {}
	var side := Vector3.ZERO
	if g["kind"] == "two":
		side = xf.basis.inverse() * (_frame(who) * Vector3(sd, 0, 0))
		side = Vector3(side.x, 0, side.z).normalized() * float(g["w"])
	var touch := xf * (((g["at"] as Vector3) + side) * s)
	if _own(who):
		if m > 0.0:
			var frame := _frame(who)
			var hb: Basis = g["hand_basis"]
			if h == 0:
				hb = Basis(Quaternion(hb.get_rotation_quaternion().x, -hb.get_rotation_quaternion().y, -hb.get_rotation_quaternion().z, hb.get_rotation_quaternion().w))
			var turned: Basis
			if g["rigid"]:
				turned = xf.basis * (g["item"] as Basis).inverse() * hb
			else:
				# rund um die Achse des Dings ist jeder Griff gleich: der, der zum Arm passt
				var a0 := (frame * ((g["item"] as Basis) * (g["axis"] as Vector3))).normalized()
				var a1 := (xf.basis * (g["axis"] as Vector3)).normalized()
				turned = Basis(Quaternion(a0, a1)) * frame * hb if a0.dot(a1) > -0.999 else frame * hb
			var r: float = float(g["r"]) * s if g["kind"] != "two" else 0.0
			out = {"xf": Transform3D(turned, touch - turned * Vector3(0, -k.player.PALM - r, -0.066)), "bend": g["bend"]}
		if m < 1.0:
			# von oben: auf die Seite, die der Schulter zugewandt ist
			var centre := xf * (Vector3(0, size.y * 0.5, 0) * s + side * s)
			var to := (_shoulder(who, h) - centre).normalized()
			var n := (to * 0.55 + Vector3.UP).normalized()
			var ln := xf.basis.inverse() * n
			var deep := 0.5 * s * minf(minf(size.y / maxf(absf(ln.y), 0.01), size.x / maxf(absf(ln.x), 0.01)), size.z / maxf(absf(ln.z), 0.01))
			if g["kind"] == "two":
				deep = size.y * 0.5 * s
			var over := _over(who, h, centre + n * deep * 0.9, 0.0, clampf(0.12 / (deep + 0.05), 0.4, 1.4))
			if m > 0.0:
				var a: Transform3D = out["xf"]
				var b: Transform3D = over["xf"]
				out["xf"] = Transform3D(Basis(b.basis.get_rotation_quaternion().slerp(a.basis.get_rotation_quaternion(), m)), b.origin.lerp(a.origin, m))
				out["bend"] = lerpf(over["bend"], out["bend"], m)
			else:
				out = over
		return out
	# Figur: der Fäustling an den Griffpunkt, bei Flachem darunter
	if g["kind"] == "palm":
		touch += Vector3(0, lerpf(size.y + 0.02, -0.05, m), 0)
	return {"touch": touch, "open": g["kind"] == "palm"}


## Hand von oben und vorn an einen Punkt der Welt
func _over(who: int, h: int, point: Vector3, r: float, bend: float) -> Dictionary:
	if not _own(who):
		return {"touch": point, "open": false}
	return {"xf": k.player.over(h, point, r), "bend": bend}


func _path(t: float) -> Vector3:
	for i in range(1, SWING_PATH.size()):
		if t <= float(SWING_PATH[i][0]):
			var a: Array = SWING_PATH[i - 1]
			var b: Array = SWING_PATH[i]
			var before: Vector3 = SWING_PATH[maxi(i - 2, 0)][1]
			var after: Vector3 = SWING_PATH[mini(i + 1, SWING_PATH.size() - 1)][1]
			return (a[1] as Vector3).cubic_interpolate(b[1], before, after, inverse_lerp(a[0], b[0], t))
	return SWING_PATH[-1][1]


## Griff einer Tür: [Node, Punkt darin]. `eye` = wo der Spieler steht (Zimmertüren haben auf beiden Seiten einen).
func _handle(d: Dictionary, eye: Vector3) -> Array:
	var own: Array = k.doors_fx.grip(k.world.doors.find(d), eye)
	if not own.is_empty():
		return own
	var node: Node3D = d["nodes"][0]["node"]
	match str(d["type"]):
		"drawer":
			return [node, Vector3(0, 0, 0.52)]
		"flap":
			return [node, Vector3(0, k.Ofen.RAIL_Y + 0.01, 0.08)]
		"knob":
			return [node, Vector3(0, 0, 0.045)]
	if d["name"] == "η βρύση":
		return [node, Vector3(-0.09, 0.1, 0.02)]
	for c in node.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is SphereMesh:
			return [node, c.position + Vector3(0, 0, 0.02)]
	return [node, Vector3.ZERO]
