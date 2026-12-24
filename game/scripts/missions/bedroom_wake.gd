extends "res://scripts/missions/mission_fx.gd"
## „Θέλω να ξυπνήσω στις επτά.“ – Die Ελένη geht zum Nachttisch, zeigt auf den Wecker und sieht zu, wie die Zeiger wandern
## (die Zeiger selbst: scripts/alarm_clock.gd). Auf der Sieben läutet er zweimal kurz: Glocken zittern, er hüpft, weiche
## Ringe laufen davon; sie schreckt lustig auf, streckt sich, nickt.

const AlarmClock := preload("res://scripts/alarm_clock.gd")
const UI := preload("res://scripts/ui_theme.gd")

## So lange laufen die Zeiger noch bis zur Sieben; dann zwei Läuten [Anfang, Dauer]
const WAIT := 0.5
const RINGS := [[0.0, 0.95], [1.3, 0.95]]
const RING_ALL := 3.1
const WAVES := 4

var clock: AlarmClock
var _waves: Array[MeshInstance3D] = []
var _was_turning := false
var _hour := 0
var _point := -1.0          # Zeit seit Beginn des Zeigens (< 0: noch nicht)
var _side := 0
var _ring_at := INF         # f.t, ab dem es läutet
var _rung := 0              # wie viele Läuten schon zu hören waren
var _calm := true
## Es läutet gerade: so lange lässt sich der Wecker nicht weiterstellen (house.gd), sonst klickt man eilig über die Sieben hinaus
var ringing: bool:
	get:
		return _ring_at != INF and t - _ring_at < RING_ALL
var _girl := -1.0           # Zeit in ihrer Szene nach dem Läuten
var _girl_step := 0
var _beams := false


func begin() -> void:
	clock = room._parts["clock"]
	_hour = clock.hour
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 6
	for i in WAVES:
		var w := MeshInstance3D.new()
		w.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = UI.SUN_LIGHT
		w.material_override = mat
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.visible = false
		add_child(w)
		# um das Gehäuse herum, knapp davor (der Lampenschirm soll die Ringe nicht anschneiden)
		w.global_transform = clock.global_transform * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, AlarmClock.CENTRE, -0.065))
		_waves.append(w)


func finish() -> void:
	quiet()
	_ring_at = t + WAIT
	_point = 9.0


## Gefeiert wird, wenn sie ausgeschlafen strahlt
func party_delay() -> float:
	return 0.0 if _beams else 1.0


func end() -> void:
	if is_instance_valid(clock):
		clock.pose_ring(0.0, 0.0)


func tick(delta: float) -> void:
	_watch(delta)
	if _ring_at == INF:
		return
	var r := t - _ring_at
	_ring(r)
	_wake_up(r, delta)


## Sie sieht beim Stellen zu: Blick auf die Uhr, bei jeder Stunde ein bisschen gespannter
func _watch(delta: float) -> void:
	if clock.hour != _hour:
		_hour = clock.hour
		if _ring_at == INF:
			look_to(clock.dial(), 1.3)
			if _hour == 6:
				face_for({"eyes": "wide", "mouth": "open", "open": 0.4, "brow_r": 0.8}, 1.3)
	if _was_turning and not clock.turning:
		# die Zeiger rasten ein
		k.sfx.play("ui", clock.dial(), 0.03, -5.0)
	_was_turning = clock.turning
	if _point < 0.0:
		if settled() and t > 0.4:
			_point = 0.0
			_side = 0 if scout.to_local(clock.dial()).x < 0.0 else 1
	else:
		_point += delta
		if _point < 1.6:
			look_to(clock.dial(), 0.2)


func hands(_delta: float) -> bool:
	if _ring_at != INF and _girl_step < 4:
		# solange die eigene Szene läuft, nicht nebenbei vor Freude hüpfen (die Stimmung setzt npc_motion jedes Bild neu)
		scout.mood = Scout.Mood.NORMAL
	if _point < 0.0 or _point >= 2.0 or not settled():
		return false
	# „der da!“: der ausgestreckte Arm weist zum Wecker und tippt zweimal in die Luft
	var w := bell(_point, 2.0, 0.4)
	var from := body_point(Vector3(0.2 * (1 if _side == 1 else -1), 0.96, 0.0))
	# etwas vor den Wecker, damit die Hand am Lampenschirm vorbeikommt
	var dir := (clock.dial() + room.global_basis * Vector3(0, 0, -0.32) - from).normalized()
	var tap := 0.03 * sin(clampf(_point - 0.4, 0.0, 1.0) * TAU * 2.0)
	hand(_side, from + dir * (0.35 + tap), w)
	return true


func _ring(r: float) -> void:
	# weitergestellt? Dann ist Ruhe.
	var on := r >= 0.0 and r < RING_ALL and clock.hour == 7
	if not on:
		if not _calm:
			_calm = true
			clock.pose_ring(0.0, 0.0)
			for w in _waves:
				w.visible = false
		return
	_calm = false
	var power := 0.0
	for i in RINGS.size():
		var x: float = r - RINGS[i][0]
		var dur: float = RINGS[i][1]
		if x >= 0.0 and _rung <= i:
			_rung = i + 1
			if x < 0.3:
				k.sfx.play("ring", clock.dial(), 0.0)
		power = maxf(power, smoothstep(0.0, 0.07, x) * (1.0 - smoothstep(dur - 0.25, dur + 0.15, x)))
	clock.pose_ring(r, power)
	for j in WAVES:
		# je Läuten zwei Ringe
		var x: float = r - RINGS[j / 2][0] - 0.08 - 0.34 * (j % 2)
		var u := clampf(x / 0.85, 0.0, 1.0)
		var w := _waves[j]
		w.visible = u > 0.0 and u < 1.0
		if w.visible:
			w.scale = Vector3.ONE * AlarmClock.BIG * lerpf(0.195, 0.4, 1.0 - pow(1.0 - u, 2.0))
			(w.material_override as StandardMaterial3D).albedo_color.a = 0.9 * smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.35, 1.0, u))


## Aufschrecken, strecken, nicken (wartet, bis sie am Nachttisch angekommen ist)
func _wake_up(r: float, delta: float) -> void:
	if r < 0.0 or _girl_step > 3:
		return
	if _girl < 0.0:
		if not settled():
			return
		if r > RING_ALL:
			# hat längst geklingelt, während man draußen war
			_girl_step = 4
			_beams = true
			quiet(false)
			return
		_girl = 0.0
	_girl += delta
	match _girl_step:
		0:
			_girl_step = 1
			look_to(clock.dial(), 0.9, 0.7)
			scout.react("flinch", Vector3.ZERO, true)
		1:
			if _girl > 0.95:
				_girl_step = 2
				scout.play_emote("yawn")
		2:
			if _girl > 2.85 and not _beams:
				_beams = true
				face_for({"eyes": "happy", "mouth": "grin", "blush": 0.4}, 2.5)
			if _girl > 3.1:
				_girl_step = 3
				scout.play_emote("yes")
				scout.bubble("note", 1.5, 0.35)
				look_to(_eyes(), 1.6)
		3:
			if _girl > 4.7:
				_girl_step = 4
				quiet(false)


func _eyes() -> Vector3:
	return k.player.camera.global_position
