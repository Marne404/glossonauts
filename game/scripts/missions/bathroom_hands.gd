extends "res://scripts/missions/mission_fx.gd"
## Γιάννης wäscht sich die Hände: schmutzige Hände zeigen → Wasser läuft → mit der Seife einschäumen → unter dem Strahl abspülen →
## Hahn zu, Hände ausschütteln → im Handtuch abtrocknen → saubere Hände zeigen. Das Wasser selbst gehört dem Raum (tap_water.gd).
##
## Alles hängt an der Zahl der erledigten Schritte (stage) und am laufenden Handgriff; dazwischen gibt es je eine ruhige Haltung,
## in der die Figur wartet, bis es weitergeht.

const MUD := Color(0.42, 0.27, 0.15)
## Wo sich die Hände treffen: über dem Beckenrand (Figur) und unter dem Strahl (Raum)
const OVER := Vector3(0.0, 0.98, -0.38)
const UNDER := Vector3(0.0, 0.862, -2.715)
const DRAIN := Vector3(0.0, 0.79, -2.775)

var stage := 0
var _since := 0.0            # seit dem letzten Schritt
var _p: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # Hände, weich nachgeführt (Welt)
var _w := 0.0
var _lean := 0.0
var _side := 0.0             # auf welcher Seite man selbst steht (−1 links, 1 rechts): dorthin dreht er sich etwas, sonst verdeckt der Kopf alles
var _twist := 0.0
var _tip := 0.0
var _beat := 0               # Takt der Reib- und Schüttelgeräusche
var _foam := 0.0             # Schaum auf den Händen 0..1
var _foam_to := 0.0
var _mud := 1.0
var _suds := 0.0             # Schaum im Becken
var _suds_run := 0.0
var _foams: Array = []       # je Hand vier Schichten, die nacheinander aufquellen
var _muds: Array[MeshInstance3D] = []
var _island: MeshInstance3D
var _bubbles: CPUParticles3D
var _flakes: CPUParticles3D
var _drips: CPUParticles3D
var _stars: Array[CPUParticles3D] = []
var _towel: MeshInstance3D
var _warm: Node3D
var _from := Transform3D()   # so kam das Ding an
var _back := -1.0            # Übergabe zurück an das fliegende Original
var _swing := 0.0
var _swing_v := 0.0
var _last := Vector3.ZERO
var _shine := 0.0


func begin() -> void:
	process_priority = 20      # nach der Figur: Schaum und Handtuch sitzen ohne Nachlauf an den Händen
	var foam_mat := Items.mat(Color(0.93, 0.965, 1.0))
	foam_mat.roughness = 0.45
	foam_mat.emission_enabled = true
	foam_mat.emission = Color(0.62, 0.8, 1.0)
	foam_mat.emission_energy_multiplier = 0.22
	var mud_mat := Items.mat(MUD)
	for i in 2:
		_foams.append([_mesh(_lumps(20, 0.022, 0.036, 11 + i, 0), foam_mat), _mesh(_lumps(20, 0.026, 0.04, 12 + i, 1), foam_mat),
			_mesh(_lumps(20, 0.022, 0.038, 13 + i, 2), foam_mat), _mesh(_lumps(20, 0.022, 0.032, 14 + i, 3), foam_mat)])
		_muds.append(_mesh(_stains(5 + i), mud_mat))
	_island = _mesh(_lumps(12, 0.024, 0.04, 77, -1), foam_mat)
	_bubbles = _bubble_fx()
	_flakes = _fall_fx(foam_mat, 0.011, 14, 0.42)
	_drips = _fall_fx(Items.mat(Color(0.58, 0.84, 1.0, 0.95)), 0.0085, 5, 0.3)
	for i in 2:
		_stars.append(_star_fx())
	_towel = _mesh(_cloth(), _cloth_mat())
	# einmal winzig mitzeichnen, solange noch nichts passiert: Der Browser übersetzt die Shader dann nicht erst mitten im Schaum
	_warm = Node3D.new()
	_warm.position = Vector3(0, 0.7, -2.72)   # im Sockel des Waschbeckens
	_warm.scale = Vector3.ONE * 0.1
	add_child(_warm)
	for m in [_bubbles.mesh, _stars[0].mesh, _drips.mesh, _towel.mesh]:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		if m == _towel.mesh:
			mi.material_override = _towel.material_override
		_warm.add_child(mi)


func step_done(i: int, _who: int, _item: String) -> void:
	stage = maxi(stage, i + 1)
	_since = 0.0
	_beat = 0
	match i:
		1: _foam_to = 1.0
		2: _foam_to = 0.0


func act(what: String, _seconds: float) -> bool:
	_beat = 0
	match what:
		"foam":
			_catch("sapouni")
			return true
		"rinse":
			k.sfx.play("pour", room.to_global(UNDER), 0.1, -3.0)
			return true
		"dry":
			_catch("petseta")
			return true
	return false


## Das ankommende Ding übernehmen, genau dort, wo es gerade ist.
func _catch(id: String) -> void:
	var node := _original(id)
	_from = node.global_transform if node != null else Transform3D(Basis(), (_palm(0) + _palm(1)) * 0.5)
	take_prop(id)
	prop_auto = false
	prop.global_transform = _from
	_back = -1.0


func _original(id: String) -> Node3D:
	for uid in k.items:
		var it: Dictionary = k.items[uid]
		if it["id"] == id and int(it["holder"]) == 0 and is_instance_valid(it["node"]):
			return it["node"]
	return null


## Fliegt das Ding gerade zur Figur? Dann hält sie schon die Hände hin.
func _coming(id: String) -> bool:
	for uid in k.items:
		var it: Dictionary = k.items[uid]
		if it["id"] == id and it["busy"] and int(it["holder"]) == 0:
			return true
	return false


# ---------------------------------------------------------------- Ablauf

func tick(delta: float) -> void:
	_since += delta
	if stage > 0 and _warm != null:
		_warm.queue_free()
		_warm = null
	if act_name == "" and prop_id != "" and _back < 0.0:
		_back = 0.0
	var goal := _foam_to
	if act_name == "foam":
		goal = smoothstep(0.3, act_for * 0.85, act_t)
	elif act_name == "rinse":
		goal = 1.0 - smoothstep(0.35, act_for * 0.9, act_t)
	_foam = move_toward(_foam, goal, delta * 1.6)
	if stage >= 3 or act_name == "rinse" and act_t > act_for * 0.5:
		_mud = 0.0
	elif act_name == "foam":
		_mud = 1.0 - 0.8 * smoothstep(0.4, act_for, act_t)


func hands(delta: float) -> bool:
	var sc := scout.global_transform
	var rm := room.global_transform
	var goal: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var osc: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var w := 1.0
	var lean := 0.0
	var open := false
	var quick := 9.0
	var turn := 0.45
	var me: Vector3 = room.to_local(k.player.global_position)
	_side = move_toward(_side, clampf((me.x - (npc["node"] as Node3D).position.x) / 0.5, -1.0, 1.0), delta * 1.6)
	var face := {}
	var look := Vector3.INF
	var tip := 0.13
	var aside := Basis(Vector3.UP, -_side * turn)
	var mid := scout.to_global(aside * OVER)
	if act_name == "foam":
		look = mid
		face = {"eyes": "happy", "mouth": "smile", "blush": 0.4} if act_t > 0.5 else {"mouth": "smile"}
		var rub := smoothstep(0.25, 0.45, act_t)
		var give := smoothstep(act_for - 0.55, act_for - 0.25, act_t)
		var a := act_t * 9.5
		for i in 2:
			var sd := -1.0 if i == 0 else 1.0
			goal[i] = OVER + Vector3(sd * lerpf(0.095, 0.072, rub), 0, 0)
			osc[i] = Vector3(0, sin(a) * 0.022, cos(a) * 0.045) * sd * rub * (1.0 - give)
		# die Seife zum Schluss wieder hinhalten
		goal[1] = goal[1].lerp(OVER + Vector3(0.17, 0.05, 0.05), give)
		_sound_beat(a / PI, "shake", -13.0, OVER)
	elif act_name == "rinse":
		var under := smoothstep(0.0, 0.3, act_t) * (1.0 - smoothstep(act_for - 0.25, act_for, act_t))
		lean = -0.36 * under
		turn = lerpf(0.45, 0.12, under)
		tip = lerpf(0.13, 0.24, under)
		look = room.to_global(UNDER)
		face = {"mouth": "smile", "eyes": "happy" if act_t > 0.9 else "dot"}
		quick = 13.0
		var a := act_t * 8.5
		for i in 2:
			var sd := -1.0 if i == 0 else 1.0
			goal[i] = (sc * (aside * (OVER + Vector3(sd * 0.08, 0, 0)))).lerp(rm * (UNDER + Vector3(sd * 0.05, 0, 0)), under)
			osc[i] = rm.basis * (Vector3(0, sin(a) * 0.014, cos(a) * 0.036) * sd * under)
	elif act_name == "dry":
		_dry(goal, osc)
		look = to_global_mid()
		face = {"eyes": "happy", "mouth": "smile", "blush": 0.4}
		quick = 14.0
	elif stage == 0:
		# die schmutzigen Hände ansehen, sinken lassen, wieder ansehen
		var c := fposmod(t, 7.0)
		w = smoothstep(0.4, 0.9, c) * (1.0 - smoothstep(4.4, 5.0, c)) if settled() else 0.0
		for i in 2:
			var sd := -1.0 if i == 0 else 1.0
			goal[i] = Vector3(sd * 0.125, 1.0 + 0.012 * sin(t * 2.2 + i), -0.37)
			osc[i] = Vector3(0, sin(t * 17.0 + i * 1.3) * 0.02 * bell(c - 2.2, 0.8, 0.2), 0)
		open = true
		if w > 0.3:
			face = {"mouth": "wavy", "brow_a": -0.5, "brow_r": 0.2}
			if c < 3.4:
				look = scout.to_global(Vector3(sin(c * 2.0) * 0.1, 0.98, -0.4))
	elif stage == 1:
		var near := 1.0 if _coming("sapouni") else 0.0
		for i in 2:
			var sd := -1.0 if i == 0 else 1.0
			goal[i] = OVER + Vector3(sd * lerpf(0.1, 0.12, near), -0.05 + 0.008 * sin(t * 2.4 + i * 1.5), 0.075 - 0.05 * near)   # näher am Körper: der Strahl bleibt zu sehen
		open = true
		if _since < 2.0:
			look = room.to_global(Vector3(0, 0.88, -2.72))
			face = {"mouth": "smile", "brow_r": 0.4}
	elif stage == 2:
		# weiter einschäumen, zwischendurch die weißen Hände zeigen
		var c := fposmod(_since, 4.6)
		var show_it := smoothstep(2.4, 2.8, c) * (1.0 - smoothstep(4.1, 4.5, c))
		var a := t * 7.0
		for i in 2:
			var sd := -1.0 if i == 0 else 1.0
			goal[i] = OVER + Vector3(sd * lerpf(0.06, 0.125, show_it), 0.03 * show_it, 0.0)
			osc[i] = Vector3(0, sin(a) * 0.018, cos(a) * 0.036) * sd * (1.0 - show_it)
		open = show_it > 0.5
		look = mid
		face = {"mouth": "smile", "eyes": "happy" if show_it > 0.5 else "dot"}
		if show_it < 0.5:
			_sound_beat(a / PI, "shake", -20.0, OVER)
	elif stage == 3:
		for i in 2:
			var sd := -1.0 if i == 0 else 1.0
			goal[i] = OVER + Vector3(sd * 0.1, -0.03 + 0.006 * sin(t * 2.4 + i * 1.5), 0.03)
		if fposmod(_since, 4.0) < 2.2:
			look = room.to_global(Vector3(0, 0.93, -2.75)) if _since > 1.0 else mid
		face = {"mouth": "smile", "brow_r": 0.3}
	elif stage == 4:
		_shaken(goal, osc)
		var shake := 1.0 - smoothstep(0.75, 1.1, _since)
		quick = 16.0
		open = shake < 0.5
		if _since < 1.6:
			look = to_global_mid()
			face = {"mouth": "smile", "eyes": "squeeze" if _since > 0.15 and _since < 0.8 else "dot"}
	else:
		_proud(goal, osc)
		var c := _since - 1.7
		w = smoothstep(0.0, 0.3, c) * (1.0 - smoothstep(6.0, 6.6, c))
		open = true
		if w > 0.2:
			face = {"eyes": "happy", "mouth": "grin", "blush": 0.6}
			if c < 1.9:
				face["eyes"] = "star" if c > 0.5 else "happy"
				look = _palm(0 if c < 1.0 else 1)
	if stage >= 5:
		turn = 0.0
		tip = 0.0
		aside = Basis()
	if act_name != "rinse":
		for i in 2:
			goal[i] = sc * (aside * goal[i])
			osc[i] = sc.basis * (aside * osc[i])
	if not settled():
		w = 0.0
		lean = 0.0
		tip = 0.0
	# weich nachführen; aus der Ruhe heraus beginnt der Weg dort, wo die Hand gerade ist
	for i in 2:
		if _w < 0.02:
			_p[i] = hand_xf(i) * Vector3(0, -0.05, 0)
		_p[i] = _p[i].lerp(goal[i], 1.0 - exp(-quick * delta))
	_w = move_toward(_w, w, delta * 4.0)
	_lean = lerpf(_lean, lean, 1.0 - exp(-6.0 * delta))
	_twist = lerpf(_twist, -_side * turn if settled() else 0.0, 1.0 - exp(-5.0 * delta))
	_tip = lerpf(_tip, _side * tip, 1.0 - exp(-5.0 * delta))
	scout.bow = Vector3(_lean, _twist, _tip)
	for i in 2:
		hand(i, _p[i] + osc[i], _w, open)
	if look != Vector3.INF and settled():
		# nur etwas hinunter: sonst schiebt sich der große Kopf vor die Hände
		look_to(look + Vector3(0, 0.12, 0) - scout.global_basis.z * 0.2, 0.25, 0.6)
	if face.is_empty() and stage < 5:
		face = {"mouth": "wavy", "brow_a": -0.35} if stage == 0 else {"mouth": "smile"}
	if not face.is_empty() and settled():
		face["lid"] = 0.0
		face_for(face, 0.2)
	return true


## Mitte zwischen den Händen
func to_global_mid() -> Vector3:
	return (_palm(0) + _palm(1)) * 0.5


## Handtuch: es liegt über der linken Hand, die rechte rubbelt darüber; dann tauschen sie.
func _dry(goal: Array[Vector3], osc: Array[Vector3]) -> void:
	var u := act_t / maxf(act_for, 0.1)
	var swap := smoothstep(0.5, 0.64, u)
	var over := sin(swap * PI)
	var close := smoothstep(0.08, 0.2, u)
	var a := act_t * 12.0
	var low := Vector3(0.0, 0.985, -0.36)
	var top := Vector3(0.0, 1.068, -0.36)
	# am Anfang und am Ende liegt es gefaltet auf beiden Händen
	close *= 1.0 - smoothstep(0.8, 0.9, u)
	var flat := Vector3(0.0, 0.99, -0.36)
	goal[0] = flat.lerp(low.lerp(top, swap), close) + Vector3(-lerpf(0.085, 0.022, close) - over * 0.09, 0, 0)
	goal[1] = flat.lerp(top.lerp(low, swap), close) + Vector3(lerpf(0.085, 0.022, close) + over * 0.09, 0, 0)
	var rub := close * (1.0 - over)
	var upper := 1 if swap < 0.5 else 0
	osc[upper] = Vector3(0.012 * sin(a * 0.5), 0.008 * absf(cos(a)), 0.055 * sin(a)) * rub
	osc[1 - upper] = Vector3(0, 0, -0.03 * sin(a)) * rub
	_sound_beat(a / PI, "throw", -9.0, OVER)


## Nach dem Zudrehen: dreimal abschütteln, dann die nassen Hände vor sich halten.
func _shaken(goal: Array[Vector3], osc: Array[Vector3]) -> void:
	var s := smoothstep(0.75, 1.1, _since)
	var a := (_since - 0.12) / 0.62 * PI * 3.0
	var on := _since > 0.12 and _since < 0.74
	for i in 2:
		var sd := -1.0 if i == 0 else 1.0
		goal[i] = (OVER + Vector3(sd * 0.085, 0.02, 0.0)).lerp(Vector3(sd * 0.125, 0.97 + 0.008 * sin(t * 2.4 + i), -0.37), s)
		if on:
			osc[i] = Vector3(0, -0.075 * absf(sin(a)), 0)
	if on and int(a / PI) >= _beat and fposmod(a, PI) > PI * 0.4:
		_beat = int(a / PI) + 1
		burst(to_global_mid() + Vector3(0, -0.03, 0), Color(0.6, 0.86, 1.0, 0.95), {"mesh": _drips.mesh, "amount": 9, "life": 0.45, "speed": 0.9,
			"spread": 60.0, "gravity": -7.0, "radius": 0.08, "scale_min": 0.9, "scale_max": 1.7, "dir": Vector3(0, -0.4, -1)})
		k.sfx.play("shake", to_global_mid(), 0.1, -9.0)


## Zum Schluss: beide Hände hochhalten, mal die eine, mal die andere nach vorn.
func _proud(goal: Array[Vector3], osc: Array[Vector3]) -> void:
	var c := _since - 1.7
	for i in 2:
		var sd := -1.0 if i == 0 else 1.0
		var fwd := 0.5 + 0.5 * sin(c * 3.1 + (0.0 if i == 0 else PI))
		goal[i] = Vector3(sd * 0.29, 1.08 + 0.05 * fwd, -0.2 - 0.09 * fwd)
		osc[i] = Vector3(sin(c * 9.0 + i) * 0.012, 0, 0)


## Bei jedem ganzen Takt ein leises Geräusch
func _sound_beat(beat: float, sound: String, db: float, at: Vector3) -> void:
	if int(beat) > _beat:
		_beat = int(beat)
		k.sfx.play(sound, scout.to_global(at), 0.15, db)


# ---------------------------------------------------------------- an den Händen (nach der Figur)

func _palm(i: int) -> Vector3:
	return hand_xf(i) * Vector3(0, -0.05, 0)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or scout == null:
		return
	var c := [_palm(0), _palm(1)]
	var mid: Vector3 = (c[0] + c[1]) * 0.5
	for i in 2:
		var xf := hand_xf(i).orthonormalized() * Transform3D(Basis(), Vector3(0, -0.05, 0))
		for layer in 4:
			# eine Flocke nach der anderen quillt aus der Hand heraus und wabert etwas
			var f: float = clampf(_foam * 2.2 - layer * 0.4, 0.0, 1.0)
			var mi: MeshInstance3D = _foams[i][layer]
			mi.visible = f > 0.02
			if mi.visible:
				var s := lerpf(0.5, 1.0, f * (2.0 - f))
				var wob := Vector3(1.0 + 0.03 * sin(t * 5.0 + layer * 2.0 + i), 1.0 + 0.03 * sin(t * 6.1 + i * 2.0), 1.0 + 0.03 * cos(t * 5.3 + layer))
				mi.global_transform = xf * Transform3D(Basis().scaled(wob * s), Vector3.ZERO)
		_muds[i].visible = _mud > 0.05
		if _muds[i].visible:
			_muds[i].global_transform = xf * Transform3D(Basis().scaled(Vector3.ONE * lerpf(0.86, 1.0, _mud)), Vector3.ZERO)
	_basin(c, mid, delta)
	_things(c, mid, delta)
	_bubbles.global_position = mid + Vector3(0, 0.05, 0)
	_bubbles.emitting = act_name == "foam" and act_t > 0.5 or stage == 2 and act_name == "" and settled()
	_drips.global_position = mid + Vector3(0, -0.06, 0)
	_drips.emitting = settled() and (stage == 3 and act_name == "" and _since < 6.0 or stage == 4 and act_name == "" and _since > 1.0 and _since < 5.0)
	_shine = _since if stage >= 5 else 0.0
	for i in 2:
		_stars[i].global_position = c[i]
		_stars[i].emitting = _shine > 0.15 and _shine < 7.6


## Was unter dem Strahl passiert: Er endet auf den Händen, der Schaum fällt ins Becken und läuft zum Abfluss.
func _basin(c: Array, mid: Vector3, delta: float) -> void:
	var tap: Node3D = room.water
	var top := -INF
	for p in c:
		var off := Vector2(p.x - tap.global_position.x, p.z - tap.global_position.z).length()
		if off < 0.085 and p.y < tap.global_position.y:
			top = maxf(top, p.y + 0.045)
	if top > -INF:
		tap.hit(top)
	var washing: bool = act_name == "rinse" and top > -INF and tap.running()
	_flakes.global_position = mid + Vector3(0, -0.02, 0)
	_flakes.emitting = washing and _foam > 0.08 and _foam < 0.99 or stage == 2 and act_name == "" and settled() and fposmod(_since, 2.3) < 0.25
	if washing and _foam > 0.05:
		_suds = move_toward(_suds, 1.0, delta * 2.0)
		_suds_run = 0.0
	elif _suds > 0.0 and not washing:
		_suds_run += delta * 0.7
		if _suds_run >= 1.0:
			_suds = 0.0
	_island.visible = _suds > 0.02
	if _island.visible:
		var go := smoothstep(0.0, 1.0, _suds_run)
		_island.position = Vector3(0.0, 0.79, -2.66).lerp(DRAIN, go)
		_island.rotation.y = t * 0.6 + go * 5.0
		var s := smoothstep(0.0, 1.0, _suds) * (1.0 - go)
		_island.scale = Vector3(1.5, 0.35, 1.0) * maxf(s, 0.01)


## Seife und Handtuch in den Händen
func _things(c: Array, mid: Vector3, delta: float) -> void:
	_towel.visible = false
	if prop == null:
		return
	if _back >= 0.0:
		# loslassen: gleitet aus der Hand in den Flug des Originals, das den Rest des Weges macht
		_back += delta
		var node := _original(prop_id)
		if node == null or _back > 0.3:
			prop_auto = true
			_back = -1.0
			drop_prop()
			return
		prop.visible = true
		prop.global_transform = _from.interpolate_with(node.global_transform, smoothstep(0.0, 0.3, _back))
		return
	var goal := Transform3D()
	if prop_id == "sapouni":
		# hochkant zwischen den Handflächen, zum Schluss flach auf der rechten
		var give := smoothstep(act_for - 0.55, act_for - 0.3, act_t)
		var stand := Basis(Vector3(0, 0, 1), PI / 2.0) * Basis(Vector3(0, 1, 0), sin(act_t * 9.5) * 0.25)
		goal = Transform3D(stand, mid + stand * Vector3(0, -0.022, 0) + Vector3(0, 0.025, 0))
		goal = goal.interpolate_with(Transform3D(Basis(), c[1] + Vector3(0, 0.045, -0.01)), give)
	else:
		var u := act_t / maxf(act_for, 0.1)
		var fold := maxf(1.0 - smoothstep(0.1, 0.24, u), smoothstep(0.82, 0.92, u))
		goal = Transform3D(scout.global_basis.orthonormalized(), mid + Vector3(0, 0.0, 0))
		var swap := smoothstep(0.52, 0.62, u)
		var under: Vector3 = (c[0] as Vector3).lerp(c[1], swap)
		# hängt über der unteren Hand und schwingt beim Rubbeln nach
		var v := (under - _last) / maxf(delta, 0.001)
		_last = under
		_swing_v += (-_swing * 160.0 - _swing_v * 9.0 - clampf(v.dot(scout.global_basis.z), -1.5, 1.5) * 22.0) * minf(delta, 0.05)
		_swing = clampf(_swing + _swing_v * minf(delta, 0.05), -0.6, 0.6)
		var b := scout.global_basis.orthonormalized() * Basis(Vector3.RIGHT, _swing * 0.6) * Basis(Vector3.UP, 0.12 * sin(act_t * 6.0))
		var s := 1.0 - fold
		_towel.visible = s > 0.02
		_towel.global_transform = Transform3D(b.scaled_local(Vector3(lerpf(0.7, 1.0, s), lerpf(0.25, 1.0, s), lerpf(0.55, 1.0, s))), under + Vector3(0, 0.068, 0))
		goal.origin = under.lerp(mid, fold) + Vector3(0, 0.05, 0)
		prop.visible = fold > 0.55
		_towel.visible = not prop.visible
	prop.global_transform = _from.interpolate_with(goal, smoothstep(0.0, 0.22, act_t)) if act_t < 0.22 else goal
	if act_t > 0.22:
		_from = prop.global_transform


# ---------------------------------------------------------------- Formen (einmal in begin)

func _mesh(m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


## Schaum: Kugeln rund um den Fäustling (halbe Maße 0.06 × 0.066 × 0.052), gleichmäßig verteilt. turn 0..3: nur jede vierte davon,
## die letzte Schicht mit einer Haut, die die Lücken schließt. −1: alle
func _lumps(n: int, small: float, big: float, rseed: int, turn: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = rseed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if turn == 3:
		st.append_from(Mesh3.blob(Vector3(0.067, 0.073, 0.059), 2.1, 9, 14), 0, Transform3D())
	for i in n:
		if turn >= 0 and i % 4 != turn:
			continue
		var y := 1.0 - 2.0 * (i + 0.5) / n
		var a := i * 2.4
		var d := Vector3(sqrt(1.0 - y * y) * cos(a), y, sqrt(1.0 - y * y) * sin(a))
		var r := rng.randf_range(small, big)
		st.append_from(Mesh3.blob(Vector3(r, r * 0.92, r), 2.0, 7, 11), 0, Transform3D(Basis(), d * Vector3(0.062, 0.068, 0.055)))
	return st.commit()


## Schmutz: flache Kleckse auf dem Fäustling
func _stains(rseed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = rseed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var y := 1.0 - 2.0 * (i + 0.5) / 8.0
		var a := i * 2.4 + rseed
		var d := Vector3(sqrt(1.0 - y * y) * cos(a), y, sqrt(1.0 - y * y) * sin(a))
		var at := d * Vector3(0.0585, 0.0645, 0.0505)
		var n := (d / Vector3(0.06, 0.066, 0.052)).normalized()
		var side := n.cross(Vector3(0.3, 1, 0.2)).normalized()
		var b := Basis(side, n, side.cross(n)) * Basis(Vector3.UP, rng.randf() * TAU)
		var r := rng.randf_range(0.015, 0.026)
		st.append_from(Mesh3.blob(Vector3(r, 0.006, r * rng.randf_range(0.6, 0.95)), 2.0, 5, 10), 0, Transform3D(b, at))
	return st.commit()


func _dots(radius: float, mat: Material) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 8
	s.rings = 4
	s.material = mat
	return s


## Tropfen oder Schaumflocken, die von den Händen fallen
func _fall_fx(mat: Material, radius: float, amount: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _dots(radius, mat)
	p.amount = amount
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.09, 0.005, 0.04)
	p.direction = Vector3.DOWN
	p.spread = 25.0
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.2
	p.gravity = Vector3(0, -3.2, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.25
	p.emitting = false
	add_child(p)
	return p


func _quad_fx(tex: Texture2D, size: float, amount: int, life: float) -> CPUParticles3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true      # sonst zählen Größe und Kurve nicht, und erloschene Teilchen bleiben stehen
	m.albedo_texture = tex
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = m
	var p := CPUParticles3D.new()
	p.mesh = q
	p.amount = amount
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emitting = false
	add_child(p)
	return p


## Seifenblasen: steigen langsam, treiben auseinander und zerplatzen
func _bubble_fx() -> CPUParticles3D:
	var p := _quad_fx(_bubble_tex(), 0.115, 14, 2.3)
	p.emission_sphere_radius = 0.12
	p.direction = Vector3(0, 1, 0)
	p.spread = 55.0
	p.initial_velocity_min = 0.08
	p.initial_velocity_max = 0.26
	p.gravity = Vector3(0, 0.05, 0)
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.15
	var c := Curve.new()
	for q in [Vector2(0, 0), Vector2(0.18, 0.9), Vector2(0.9, 1.0), Vector2(0.96, 1.2), Vector2(1, 0)]:
		c.add_point(q)
	p.scale_amount_curve = c
	return p


func _star_fx() -> CPUParticles3D:
	var p := _quad_fx(_star_tex(), 0.16, 4, 0.9)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE   # rund um die Hand, nicht darin
	p.emission_sphere_radius = 0.12
	p.local_coords = true         # das Funkeln bleibt an der Hand
	p.gravity = Vector3(0, 0.05, 0)
	p.initial_velocity_max = 0.05
	p.angle_min = -20.0
	p.angle_max = 20.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.1
	var c := Curve.new()
	for q in [Vector2(0, 0), Vector2(0.35, 1.0), Vector2(0.55, 0.9), Vector2(1, 0)]:
		c.add_point(q)
	p.scale_amount_curve = c
	return p


## Seifenblase: heller, schillernder Rand, oben links ein Glanzlicht
func _bubble_tex() -> ImageTexture:
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p := Vector2(x - 31.5, y - 31.5) / 30.0
			var r := p.length()
			var rim := smoothstep(0.62, 0.93, r) * (1.0 - smoothstep(0.95, 1.0, r))
			var hue := Color(0.72, 0.9, 1.0).lerp(Color(1.0, 0.78, 0.94), 0.5 + 0.5 * sin(p.angle() * 2.0 + 0.6))
			var glint := 1.0 - smoothstep(0.1, 0.2, (p - Vector2(-0.42, -0.45)).length())
			var a := clampf(0.13 * (1.0 - smoothstep(0.96, 1.0, r)) + rim * 0.8 + glint * 0.95, 0.0, 1.0)
			img.set_pixel(x, y, Color(hue.lerp(Color.WHITE, clampf(glint + 0.25, 0.0, 1.0)), a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Funkeln: weicher Stern mit vier Zacken
func _star_tex() -> ImageTexture:
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p := Vector2(absf(x - 31.5), absf(y - 31.5)) / 31.0
			var star := pow(p.x, 0.55) + pow(p.y, 0.55)
			var a := 1.0 - smoothstep(0.84, 1.0, star)
			img.set_pixel(x, y, Color(Color(1.0, 0.86, 0.35).lerp(Color(1.0, 1.0, 0.94), 1.0 - smoothstep(0.35, 0.8, star)), a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Handtuch: liegt über einer Hand (Rücken oben in der Mitte) und fällt links und rechts in Falten herab
func _cloth() -> ArrayMesh:
	var across := 23
	var along := 19
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var at := func(s: float, q: float) -> Vector3:
		# s −1..1 quer über die Hand, q −1..1 der Länge nach (z)
		var side := absf(s)
		var x := signf(s) * minf(side / 0.36, 1.0) * 0.074
		var y := 0.0
		var bend := clampf(side / 0.36, 0.0, 1.0)
		y -= 0.03 * bend * bend
		var hang := maxf(side - 0.36, 0.0) / 0.64
		y -= hang * 0.12
		x += signf(s) * (0.012 * sin(hang * 2.2) + hang * (0.012 + 0.016 * sin(q * 7.5 + s * 1.5)))
		return Vector3(x, y - 0.012 * absf(q) * absf(q), q * (0.155 + 0.012 * hang) + 0.006 * sin(hang * 5.0 + s))
	for i in across:
		for j in along:
			var s := i / float(across - 1) * 2.0 - 1.0
			var q := j / float(along - 1) * 2.0 - 1.0
			verts.append(at.call(s, q))
			var n: Vector3 = ((at.call(s, q + 0.02) as Vector3) - (at.call(s, q - 0.02) as Vector3)).cross((at.call(s + 0.02, q) as Vector3) - (at.call(s - 0.02, q) as Vector3))
			norms.append(n.normalized() * (1.0 if n.y > 0.0 or signf(n.x) == signf(s) else -1.0))
			uvs.append(Vector2(q * 0.5 + 0.5, s * 0.5 + 0.5))
			if i < across - 1 and j < along - 1:
				var a := i * along + j
				idx.append_array([a, a + 1, a + along, a + 1, a + along + 1, a + along])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _cloth_mat() -> StandardMaterial3D:
	# Streifen wie auf dem gefalteten Handtuch
	var img := Image.create(64, 8, false, Image.FORMAT_RGBA8)
	for x in 64:
		var c := Color(0.1, 0.62, 0.79) if fposmod(x / 64.0 * 2.5, 1.0) < 0.5 else Color(1.0, 1.0, 1.0)
		for y in 8:
			img.set_pixel(x, y, c)
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.95
	return m
