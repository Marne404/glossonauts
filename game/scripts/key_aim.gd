extends RefCounted
## Spielen ohne Maus: sucht aus, was die Leertaste gerade anfassen würde – das nächste passende Ding vor einem.
## Mit X geht es zum nächsten Ding (z. B. im Kühlschrank, wo vieles dicht beieinander steht).
## Ergebnis sieht aus wie ein Treffer von player.look_hit(): {collider, position, normal, rid}.

const World := preload("res://scripts/world.gd")
const REACH := 2.9
## So weit links und rechts vom Blick wird noch gesucht (rad)
const CONE := 0.62
## So viele Dinge erreicht man mit X
const MOST := 14

var current: Node3D = null
## Mit X gewählt: bleibt, bis man sich weiterdreht oder weggeht
var _locked := false
var _lock_yaw := 0.0
var _lock_pos := Vector3.ZERO


func clear() -> void:
	current = null
	_locked = false


## fits: Callable(body) -> bool: Ist das gerade sinnvoll (mit dem, was man in der Hand hat)?
func pick(player: Node3D, fits: Callable) -> Dictionary:
	# mit X gewählt: genauso weit suchen wie beim Weiterschalten, sonst springt die Wahl zurück, sobald sie nicht unter den nächsten sechs ist
	var list := _candidates(player, fits, MOST if _locked else 6)
	if _locked:
		var turned := absf(angle_difference(_lock_yaw, player.rotation.y)) > 0.16
		if turned or _lock_pos.distance_to(player.global_position) > 0.45 or not is_instance_valid(current):
			_locked = false
	var best := {}
	for c in list:
		if _locked and c["body"] == current:
			best = c
			break
		if not _locked and (best.is_empty() or c["score"] < best["score"]):
			best = c
	if best.is_empty():
		clear()
		return {}
	current = best["body"]
	return {"collider": current, "position": best["at"], "normal": Vector3.UP, "rid": (current as CollisionObject3D).get_rid()}


## Zum nächsten Ding weiterschalten (von links nach rechts, von oben nach unten).
func next(player: Node3D, fits: Callable) -> void:
	var list := _candidates(player, fits, MOST)
	if list.is_empty():
		return
	list.sort_custom(func(a, b): return a["order"] < b["order"])
	var i := -1
	for j in list.size():
		if list[j]["body"] == current:
			i = j
	current = list[(i + 1) % list.size()]["body"]
	_locked = true
	_lock_yaw = player.rotation.y
	_lock_pos = player.global_position


func _candidates(player: Node3D, fits: Callable, most: int) -> Array:
	var cam: Camera3D = player.camera
	var eye := cam.global_position
	var fwd: Vector3 = -player.global_basis.z
	var found: Array = []
	for n in player.get_tree().get_nodes_in_group("aim"):
		var body := n as CollisionObject3D
		if body == null or body.collision_layer == 0:
			continue
		if body.global_position.distance_to(eye) > REACH + 1.6 and not body.has_meta("wide"):
			continue
		if not fits.call(body):
			continue
		var at := _point(body, eye, fwd)
		var d := at - eye
		var flat := Vector2(d.x, d.z).length()
		if d.length() > REACH or flat < 0.05:
			continue
		var side := fwd.signed_angle_to(Vector3(d.x, 0, d.z), Vector3.UP)
		if absf(side) > CONE:
			continue
		var score := absf(side) * 2.2 + d.length() * 0.35 + absf(atan2(d.y, flat) + 0.35) * 0.25
		# was schon ausgewählt ist, bleibt es bei fast gleichem Abstand (kein Flackern)
		if body == current:
			score -= 0.14
		found.append({"body": body, "at": at, "score": score, "order": -side + d.y * -0.01})
	found.sort_custom(func(a, b): return a["score"] < b["score"])
	# nur was man wirklich sieht (nichts hinter Türen oder Wänden)
	var out: Array = []
	for c in found:
		if _visible(player, eye, c["body"], c["at"]):
			out.append(c)
			if out.size() >= most:
				break
	return out


## Punkt auf dem Ding, der dem Blick am nächsten liegt (bei breiten Türen nicht stur die Mitte).
func _point(body: CollisionObject3D, eye: Vector3, fwd: Vector3) -> Vector3:
	for c in body.get_children():
		var cs := c as CollisionShape3D
		if cs == null:
			continue
		if cs.shape is BoxShape3D:
			var half: Vector3 = (cs.shape as BoxShape3D).size * 0.5
			var mid := cs.global_position
			var ahead := eye + fwd * Vector2(mid.x - eye.x, mid.z - eye.z).length()
			ahead.y = mid.y
			var local := cs.global_transform.affine_inverse() * ahead
			return cs.global_transform * local.clamp(-half * 0.75, half * 0.75)
		if cs.shape is CapsuleShape3D:
			return cs.global_position + Vector3(0, 0.25, 0)
		if cs.shape is ConcavePolygonShape3D:
			var box := AABB()
			var first := true
			for v in (cs.shape as ConcavePolygonShape3D).get_faces():
				if first:
					box = AABB(v, Vector3.ZERO)
					first = false
				else:
					box = box.expand(v)
			return cs.global_transform * box.get_center()
	return body.global_position


func _visible(player: Node3D, eye: Vector3, body: CollisionObject3D, at: Vector3) -> bool:
	var space := player.get_world_3d().direct_space_state
	var exclude: Array[RID] = [(player as CollisionObject3D).get_rid()]
	var to := at + (at - eye).normalized() * 0.06
	for i in 5:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, to, World.RAY_LOOK, exclude))
		if hit.is_empty() or hit.collider == body:
			return true
		if hit.collider.has_meta("glass") or (str(body.get_meta("kind", "")) == "loose" and player.lets_through(hit.collider)) or (hit.position as Vector3).distance_to(at) < 0.09:
			exclude.append(hit.rid)
			continue
		return false
	return false
